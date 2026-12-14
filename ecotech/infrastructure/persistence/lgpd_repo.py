"""Repositório LGPD: documentos legais versionados, consentimento e anonimização segura."""

from datetime import datetime

VERSAO_TERMOS_ATUAL = '2026.1'
VERSAO_PRIVACIDADE_ATUAL = '2026.1'

AVISO_LIMPEZA_DADOS_DISPOSITIVO = (
    'Antes de entregar seu equipamento eletrônico, faça backup, remova contas '
    '(Google/iCloud), retire cartões SIM/SD e execute a restauração de fábrica '
    'para proteger seus dados pessoais.'
)

TEXTO_TERMOS_USO = (
    'Termos de Uso EcoTech (v2026.1): A plataforma conecta cidadãos e empresas '
    'recicladoras licenciadas para logística reversa de resíduos eletroeletrônicos '
    'em conformidade com a Lei 12.305/2010 (PNRS). O cidadão declara que os '
    'equipamentos entregues são de origem lícita e assume o compromisso de '
    'remover previamente dados pessoais dos dispositivos. Empresas parceiras '
    'comprometem-se a cumprir pisos mínimos, aferição transparente de peso e '
    'destinação ambientalmente adequada com emissão formal de MTR.'
)

TEXTO_POLITICA_PRIVACIDADE = (
    'Política de Privacidade EcoTech (v2026.1 — LGPD, Lei 13.709/2018): '
    'Coletamos apenas os dados estritamente necessários para operação de coleta, '
    'repasse financeiro via Pix e obrigações legais ambientais (MTR/SINIR). '
    'Metadados EXIF/GPS de fotos enviadas são removidos automaticamente. '
    'Você pode solicitar a exclusão e anonimização de sua conta a qualquer momento '
    'no Perfil; registros fiscais e Manifestos de Transporte de Resíduos (MTR) já '
    'emitidos são preservados de forma anonimizada para cumprimento legal.'
)


def documentos_legais_atuais() -> dict:
    return {
        'termos_versao': VERSAO_TERMOS_ATUAL,
        'privacidade_versao': VERSAO_PRIVACIDADE_ATUAL,
        'termos_texto': TEXTO_TERMOS_USO,
        'privacidade_texto': TEXTO_POLITICA_PRIVACIDADE,
        'aviso_limpeza_dados': AVISO_LIMPEZA_DADOS_DISPOSITIVO,
    }


class LgpdRepoMixin:
    """Mixin do Dados para consentimento LGPD e anonimização preservando MTRs."""

    def registrar_consentimento_lgpd(
        self,
        usuario_id: str,
        termo_versao: str = VERSAO_TERMOS_ATUAL,
        privacidade_versao: str = VERSAO_PRIVACIDADE_ATUAL,
    ) -> dict:
        agora = datetime.now().isoformat(timespec='seconds')
        with self.conn:
            self.conn.execute(
                """
                UPDATE usuario
                SET termo_versao = ?, termo_aceito_em = ?,
                    privacidade_versao = ?, privacidade_aceita_em = ?
                WHERE id = ?
                """,
                (termo_versao, agora, privacidade_versao, agora, usuario_id),
            )
        return {
            'usuario_id': usuario_id,
            'termo_versao': termo_versao,
            'termo_aceito_em': agora,
            'privacidade_versao': privacidade_versao,
            'privacidade_aceita_em': agora,
        }

    def buscar_consentimento_lgpd(self, usuario_id: str) -> dict:
        row = self.conn.execute(
            """
            SELECT termo_versao, termo_aceito_em, privacidade_versao,
                   privacidade_aceita_em, anonimizado_em
            FROM usuario WHERE id = ?
            """,
            (usuario_id,),
        ).fetchone()
        if not row:
            return {}
        return dict(row)

    def anonimizar_conta_usuario(self, usuario_id: str, motivo: str = '') -> dict:
        row = self.conn.execute(
            "SELECT id, tipo, ativo, anonimizado_em FROM usuario WHERE id = ?",
            (usuario_id,),
        ).fetchone()
        if not row:
            raise LookupError('Usuario nao encontrado')
        if row['anonimizado_em']:
            return {'usuario_id': usuario_id, 'anonimizado_em': row['anonimizado_em']}

        agora = datetime.now().isoformat(timespec='seconds')
        sufixo = usuario_id.replace('-', '')[:10]
        nome_anon = f'Usuario Anonimizado #{sufixo}'
        email_anon = f'anon_{sufixo}@ecotech.invalid'
        cpf_anon = f'ANON{sufixo}'[:11]
        cnpj_anon = f'ANON{sufixo}'[:14]

        with self.conn:
            self.conn.execute(
                """
                UPDATE usuario
                SET nome = ?, email = ?, password_hash = '', ativo = 0,
                    token_version = COALESCE(token_version, 1) + 1,
                    anonimizado_em = ?
                WHERE id = ?
                """,
                (nome_anon, email_anon, agora, usuario_id),
            )
            self.conn.execute(
                "UPDATE cidadao SET cpf = ? WHERE id_usuario = ?",
                (cpf_anon, usuario_id),
            )
            self.conn.execute(
                "UPDATE empresa SET cnpj = ?, razao_social = ? WHERE id_usuario = ?",
                (cnpj_anon, nome_anon, usuario_id),
            )
            self.conn.execute(
                "UPDATE refresh_token SET revogado_em = ? WHERE usuario_id = ? AND revogado_em IS NULL",
                (agora, usuario_id),
            )
            self.conn.execute(
                "DELETE FROM reset_senha_token WHERE usuario_id = ?", (usuario_id,)
            )
            self.conn.execute(
                "DELETE FROM historico_pontos_base WHERE usuario_id = ?", (usuario_id,)
            )
            # Mascara contato pessoal em solicitacoes mantendo solicitacao e MTR intactos para auditoria PNRS
            self.conn.execute(
                """
                UPDATE solicitacao_descarte
                SET nome_contato = ?, latitude_coleta = NULL, longitude_coleta = NULL,
                    localizacao_obtida_em = NULL, origem_localizacao = NULL,
                    entrega_token_qr = NULL, entrega_codigo_contingencia = NULL,
                    endereco_coleta = CASE
                    WHEN COALESCE(endereco_coleta, '') != '' THEN '[ENDERECO ANONIMIZADO - LGPD]'
                    ELSE endereco_coleta END
                WHERE id_usuario = ?
                """,
                (nome_anon, usuario_id),
            )
            self.conn.execute(
                "UPDATE saque SET titular = ?, chave_pix = '[ANONIMIZADO]' WHERE id_usuario = ?",
                (nome_anon, usuario_id),
            )

        mtrs_preservados = self.conn.execute(
            "SELECT COUNT(*) FROM solicitacao_descarte WHERE id_usuario = ?",
            (usuario_id,),
        ).fetchone()[0]
        return {
            'usuario_id': usuario_id,
            'anonimizado_em': agora,
            'solicitacoes_preservadas': int(mtrs_preservados),
            'motivo': motivo.strip(),
        }
