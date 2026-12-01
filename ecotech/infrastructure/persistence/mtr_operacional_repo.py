"""Repositório de cadastro operacional ambiental, prontidão de MTR e protocolo SINIR."""

import json
from datetime import date, datetime

ESTADOS_FINALIZADOS_MTR = frozenset({
    'finalizada', 'reciclado', 'reutilizado', 'descartado',
})


def _limpar_lista_dicts(itens, campos) -> list[dict]:
    if not isinstance(itens, list):
        return []
    resultado = []
    for item in itens:
        if not isinstance(item, dict):
            continue
        limpo = {c: str(item.get(c, '') or '').strip() for c in campos}
        if any(limpo.values()):
            resultado.append(limpo)
    return resultado


class CadastroOperacionalMtrRepoMixin:
    """Mixin do Dados para dossiê operacional da empresa, MTR formal e SINIR."""

    def buscar_cadastro_operacional(self, empresa_id: str) -> dict:
        row = self.conn.execute(
            "SELECT * FROM empresa_cadastro_operacional WHERE empresa_id = ?",
            (empresa_id,),
        ).fetchone()
        if not row:
            return {
                'empresa_id': empresa_id,
                'responsavel_tecnico': '',
                'cargo_responsavel': '',
                'telefone_operacional': '',
                'licenca_ambiental_numero': '',
                'licenca_ambiental_validade': None,
                'frota': [],
                'motoristas': [],
                'destinador_nome': '',
                'destinador_cnpj': '',
                'destinador_licenca': '',
                'homologado_admin': False,
                'atualizado_em': None,
            }
        try:
            frota = json.loads(row['frota_json'] or '[]')
        except (TypeError, ValueError):
            frota = []
        try:
            motoristas = json.loads(row['motoristas_json'] or '[]')
        except (TypeError, ValueError):
            motoristas = []
        return {
            'empresa_id': row['empresa_id'],
            'responsavel_tecnico': row['responsavel_tecnico'] or '',
            'cargo_responsavel': row['cargo_responsavel'] or '',
            'telefone_operacional': row['telefone_operacional'] or '',
            'licenca_ambiental_numero': row['licenca_ambiental_numero'] or '',
            'licenca_ambiental_validade': row['licenca_ambiental_validade'],
            'frota': frota if isinstance(frota, list) else [],
            'motoristas': motoristas if isinstance(motoristas, list) else [],
            'destinador_nome': row['destinador_nome'] or '',
            'destinador_cnpj': row['destinador_cnpj'] or '',
            'destinador_licenca': row['destinador_licenca'] or '',
            'homologado_admin': bool(row['homologado_admin']),
            'atualizado_em': row['atualizado_em'],
        }

    def salvar_cadastro_operacional(
        self,
        empresa_id: str,
        payload: dict,
        homologado_admin: bool | None = None,
    ) -> dict:
        existe = self.conn.execute(
            "SELECT id_usuario FROM empresa WHERE id_usuario = ?",
            (empresa_id,),
        ).fetchone()
        if not existe:
            raise LookupError('Empresa nao encontrada')

        atual = self.buscar_cadastro_operacional(empresa_id)
        validade = payload.get('licenca_ambiental_validade')
        if validade is not None:
            validade = str(validade).strip() or None
            if validade:
                try:
                    date.fromisoformat(validade[:10])
                    validade = validade[:10]
                except ValueError as exc:
                    raise ValueError(
                        'Validade da licenca ambiental deve estar no formato AAAA-MM-DD'
                    ) from exc
        else:
            validade = atual['licenca_ambiental_validade']

        frota = (
            _limpar_lista_dicts(payload['frota'], ('placa', 'modelo'))
            if 'frota' in payload
            else atual['frota']
        )
        motoristas = (
            _limpar_lista_dicts(payload['motoristas'], ('nome', 'cpf'))
            if 'motoristas' in payload
            else atual['motoristas']
        )

        def _campo(chave):
            if chave in payload:
                return str(payload.get(chave) or '').strip()
            return atual[chave]

        homolog = (
            int(bool(homologado_admin))
            if homologado_admin is not None
            else int(bool(atual['homologado_admin']))
        )
        agora = datetime.now().isoformat(timespec='seconds')
        with self.conn:
            self.conn.execute(
                """
                INSERT INTO empresa_cadastro_operacional(
                    empresa_id, responsavel_tecnico, cargo_responsavel,
                    telefone_operacional, licenca_ambiental_numero,
                    licenca_ambiental_validade, frota_json, motoristas_json,
                    destinador_nome, destinador_cnpj, destinador_licenca,
                    homologado_admin, atualizado_em
                ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)
                ON CONFLICT(empresa_id) DO UPDATE SET
                    responsavel_tecnico=excluded.responsavel_tecnico,
                    cargo_responsavel=excluded.cargo_responsavel,
                    telefone_operacional=excluded.telefone_operacional,
                    licenca_ambiental_numero=excluded.licenca_ambiental_numero,
                    licenca_ambiental_validade=excluded.licenca_ambiental_validade,
                    frota_json=excluded.frota_json,
                    motoristas_json=excluded.motoristas_json,
                    destinador_nome=excluded.destinador_nome,
                    destinador_cnpj=excluded.destinador_cnpj,
                    destinador_licenca=excluded.destinador_licenca,
                    homologado_admin=excluded.homologado_admin,
                    atualizado_em=excluded.atualizado_em
                """,
                (
                    empresa_id,
                    _campo('responsavel_tecnico'),
                    _campo('cargo_responsavel'),
                    _campo('telefone_operacional'),
                    _campo('licenca_ambiental_numero'),
                    validade,
                    json.dumps(frota, ensure_ascii=False),
                    json.dumps(motoristas, ensure_ascii=False),
                    _campo('destinador_nome'),
                    _campo('destinador_cnpj'),
                    _campo('destinador_licenca'),
                    homolog,
                    agora,
                ),
            )
        return self.avaliar_prontidao_mtr(empresa_id)

    def avaliar_prontidao_mtr(
        self, empresa_id: str, referencia: date | None = None
    ) -> dict:
        cadastro = self.buscar_cadastro_operacional(empresa_id)
        hoje = referencia or date.today()
        pendencias: list[str] = []
        licenca_vencida = False

        if not cadastro['responsavel_tecnico']:
            pendencias.append('Responsavel tecnico nao informado')
        if not cadastro['telefone_operacional']:
            pendencias.append('Telefone operacional nao informado')
        if not cadastro['licenca_ambiental_numero']:
            pendencias.append('Numero da licenca ambiental nao informado')
        if not cadastro['licenca_ambiental_validade']:
            pendencias.append('Validade da licenca ambiental nao informada')
        else:
            try:
                dt_val = date.fromisoformat(cadastro['licenca_ambiental_validade'][:10])
                if dt_val < hoje:
                    licenca_vencida = True
                    pendencias.append(
                        f'Licenca ambiental vencida em {dt_val.strftime("%d/%m/%Y")}'
                    )
            except ValueError:
                pendencias.append('Validade da licenca ambiental invalida')

        placas = [v.get('placa', '').strip() for v in cadastro['frota'] if v.get('placa', '').strip()]
        if not placas:
            pendencias.append('Nenhum veiculo/placa cadastrado na frota')

        motoristas = [m.get('nome', '').strip() for m in cadastro['motoristas'] if m.get('nome', '').strip()]
        if not motoristas:
            pendencias.append('Nenhum motorista cadastrado')

        if not cadastro['destinador_nome'] or not cadastro['destinador_licenca']:
            pendencias.append('Dados do destinador final incompletos')

        pronto = len(pendencias) == 0
        return {
            'pronto': pronto,
            'status': 'pronto' if pronto else 'rascunho',
            'licenca_vencida': licenca_vencida,
            'pendencias': pendencias,
            'cadastro': cadastro,
        }

    def registrar_protocolo_sinir(
        self,
        solicitacao_id: str,
        protocolo: str,
        empresa_id: str | None = None,
        is_admin: bool = False,
    ) -> dict:
        proto = str(protocolo or '').strip()
        if len(proto) < 4:
            raise ValueError('Informe um protocolo SINIR valido (minimo 4 caracteres)')
        row = self.conn.execute(
            """
            SELECT s.id, s.estado, s.empresa_responsavel_id, p.id_empresa AS ponto_empresa_id
            FROM solicitacao_descarte s
            LEFT JOIN ponto_coleta p ON p.id = s.id_ponto_coleta
            WHERE s.id = ?
            """,
            (solicitacao_id,),
        ).fetchone()
        if not row:
            raise LookupError('Solicitacao nao encontrada')
        dona = row['empresa_responsavel_id'] or row['ponto_empresa_id']
        if not is_admin and empresa_id and dona != empresa_id:
            raise PermissionError('Acesso negado a esta operacao')
        if str(row['estado'] or '').strip().lower() not in ESTADOS_FINALIZADOS_MTR:
            raise ValueError(
                'Protocolo SINIR so pode ser registrado apos a finalizacao da coleta'
            )
        with self.conn:
            self.conn.execute(
                """
                UPDATE solicitacao_descarte
                SET mtr_protocolo_sinir = ?, mtr_status = 'emitido_sinir'
                WHERE id = ?
                """,
                (proto, solicitacao_id),
            )
        return {
            'solicitacao_id': solicitacao_id,
            'mtr_protocolo_sinir': proto,
            'mtr_status': 'emitido_sinir',
        }

    def marcar_concluida_em(
        self, solicitacao_id: str, quando: str | None = None, mtr_status: str | None = None
    ) -> None:
        agora = quando or datetime.now().isoformat(timespec='seconds')
        with self.conn:
            if mtr_status:
                self.conn.execute(
                    """
                    UPDATE solicitacao_descarte
                    SET concluida_em = COALESCE(concluida_em, ?),
                        mtr_status = CASE WHEN mtr_status = 'emitido_sinir' THEN mtr_status ELSE ? END
                    WHERE id = ?
                    """,
                    (agora, mtr_status, solicitacao_id),
                )
            else:
                self.conn.execute(
                    "UPDATE solicitacao_descarte SET concluida_em = COALESCE(concluida_em, ?) WHERE id = ?",
                    (agora, solicitacao_id),
                )

    def contar_pontos_ativos_empresa(self, empresa_id: str) -> int:
        row = self.conn.execute(
            "SELECT COUNT(*) FROM ponto_coleta WHERE id_empresa = ? AND ativo = 1",
            (empresa_id,),
        ).fetchone()
        return int(row[0]) if row else 0
