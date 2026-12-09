from typing import List, Optional, Dict
from datetime import datetime, time
import unicodedata
import uuid

from werkzeug.security import generate_password_hash, check_password_hash


def _validar_cpf(cpf: str) -> bool:
    """Valida CPF pelo algoritmo dos dígitos verificadores. Recebe apenas dígitos."""
    cpf = cpf.strip()
    if len(cpf) != 11 or not cpf.isdigit() or cpf == cpf[0] * 11:
        return False
    for i in range(2):
        peso = range(10 + i, 1, -1)
        soma = sum(int(d) * p for d, p in zip(cpf, peso))
        digito = (soma * 10 % 11) % 10
        if digito != int(cpf[9 + i]):
            return False
    return True


def _validar_cnpj(cnpj: str) -> bool:
    """Valida CNPJ numérico ou alfanumérico (padrão RFB 2026)."""
    cnpj = cnpj.strip().upper()
    if len(cnpj) != 14 or cnpj == cnpj[0] * 14:
        return False
    base, dv = cnpj[:12], cnpj[12:]
    if not all(('0' <= ch <= '9') or ('A' <= ch <= 'Z') for ch in base):
        return False
    if not dv.isdigit():
        return False
    pesos1 = [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]
    pesos2 = [6] + pesos1
    for pesos, pos in ((pesos1, 12), (pesos2, 13)):
        soma = sum((ord(cnpj[i]) - 48) * pesos[i] for i in range(len(pesos)))
        resto = soma % 11
        digito = 0 if resto < 2 else 11 - resto
        if digito != int(cnpj[pos]):
            return False
    return True

from ..domain.usuarios import Usuario, Cidadao, Empresa, Administrador
from ..domain.dispositivos import DispositivoEletronico
from ..domain.descarte import (
    SolicitacaoDescarte, 
    ItemDescarte, 
    PontoColeta
)
from ..domain.tratamento import MetodoTratamento
from ..domain.relatorio import RelatorioAmbiental
from ..domain.repositorio import RepositorioBase
from ..domain.logistica import BaseOperacional, JanelaAtendimento


class ServicoDescarte:
    """Gerencia solicitações de descarte e coordena os objetos de domínio."""

    _TIERS = [
        (0,    'Bronze',  300,  'Prata'),
        (300,  'Prata',   600,  'Ouro'),
        (600,  'Ouro',    1200, 'Platina'),
        (1200, 'Platina', None, None),
    ]

    def __init__(self, dados: Optional[RepositorioBase] = None, servico_usuario=None, servico_ponto=None):
        self._dados = dados
        self._servico_usuario = servico_usuario
        self._servico_ponto = servico_ponto
        self._solicitacoes: Dict[str, SolicitacaoDescarte] = {}
    
    def set_servicos(self, servico_usuario, servico_ponto):
        """Define os servicos auxiliares (para resolver dependencias circulares)."""
        self._servico_usuario = servico_usuario
        self._servico_ponto = servico_ponto
    
    def _carregar_solicitacoes_do_banco(self):
        """Carrega todas as solicitacoes do banco de dados."""
        if not self._servico_usuario or not self._servico_ponto or not self._dados:
            return  # precisa dos servicos pra reconstruir
        
        from .factories import (
            DispositivoFactory,
            EstadoFactory,
            MetodoTratamentoFactory,
        )

        solicitacoes_db = self._dados.buscar_todas_solicitacoes()
        
        for row in solicitacoes_db:
            try:
                # busca usuario e ponto  
                usuario = self._servico_usuario.buscar_usuario(row['id_usuario'])
                ponto = self._servico_ponto.buscar_ponto(row['id_ponto_coleta']) if row['id_ponto_coleta'] else None
                
                if not usuario:
                    continue
                
                # reconstroi a solicitacao
                solicitacao = SolicitacaoDescarte(row['id'], usuario, ponto)
                if 'empresa_responsavel_id' in row.keys():
                    solicitacao._empresa_responsavel_id = row['empresa_responsavel_id']
                    solicitacao._base_operacional_id = row['base_operacional_id']
                    if row['atribuida_em']:
                        solicitacao._atribuida_em = datetime.fromisoformat(row['atribuida_em'])
                    solicitacao._endereco_coleta = row['endereco_coleta']
                    solicitacao._nome_contato = row['nome_contato']
                    if 'peso_confirmado_kg' in row.keys() and row['peso_confirmado_kg'] is not None:
                        solicitacao._peso_confirmado_kg = float(row['peso_confirmado_kg'])
                
                # reconstroi o estado correto do banco
                estado = EstadoFactory.criar_do_banco(row['estado'])
                solicitacao._estado = estado
                
                # carrega data_criacao do banco 
                if row['data_criacao']:
                    try:
                        solicitacao._data_criacao = datetime.strptime(row['data_criacao'], "%d/%m/%Y %H:%M")
                    except (ValueError, TypeError):
                        pass  # mantém data padrão se o formato for inválido
                
                # reconstrói o método concreto de tratamento salvo no banco
                if row['metodo_tratamento']:
                    nome_metodo = row['metodo_tratamento'].strip().lower()
                    mapa_metodos = {
                        'reciclagem': 'reciclagem',
                        'reuso': 'reuso',
                        'descarte controlado': 'descarte',
                    }
                    tipo_metodo = mapa_metodos.get(nome_metodo)
                    if tipo_metodo:
                        solicitacao.metodo_tratamento = (
                            MetodoTratamentoFactory.criar_metodo(tipo_metodo)
                        )
                    solicitacao.metodo_tratamento_str = row['metodo_tratamento']

                if row['data_agendamento']:
                    for formato in ('%Y-%m-%d %H:%M', '%Y-%m-%d', '%d/%m/%Y %H:%M'):
                        try:
                            solicitacao._data_agendamento = datetime.strptime(
                                row['data_agendamento'], formato
                            )
                            break
                        except (ValueError, TypeError):
                            continue
                
                # busca e adiciona os itens
                itens_db = self._dados.buscar_itens_solicitacao(row['id'])
                for item_row in itens_db:
                    # cria dispositivo com o tipo correto
                    tipo_dispositivo = (item_row['tipo'] or 'celular').lower()
                    if tipo_dispositivo == 'computador':
                        dispositivo = DispositivoFactory.criar_computador(
                            item_row['id_dispositivo'],
                            item_row['nome'],
                            item_row['peso_kg'],
                            subcategoria=item_row['subcategoria'] or ''
                        )
                    elif tipo_dispositivo == 'eletrodomestico':
                        dispositivo = DispositivoFactory.criar_eletrodomestico(
                            item_row['id_dispositivo'],
                            item_row['nome'],
                            item_row['peso_kg'],
                            subcategoria=item_row['subcategoria'] or ''
                        )
                    else:
                        dispositivo = DispositivoFactory.criar_celular(
                            item_row['id_dispositivo'],
                            item_row['nome'],
                            item_row['peso_kg'],
                            subcategoria=item_row['subcategoria'] or ''
                        )
                    item = ItemDescarte(dispositivo, item_row['quantidade'], item_row['observacoes'] or '')
                    solicitacao._itens.append(item)
                
                # calcula impacto evitado após os itens estarem carregados
                solicitacao.impacto_evitado_db = solicitacao.calcular_impacto_total()
                
                # adiciona ao cache
                self._solicitacoes[row['id']] = solicitacao
                
            except (KeyError, ValueError, TypeError) as e:
                continue

    def criar_solicitacao(
        self,
        usuario: Usuario,
        ponto_coleta: Optional[PontoColeta] = None
    ) -> SolicitacaoDescarte:
        """Cria uma nova solicitação com ID único."""
        if not usuario.pode_solicitar_descarte():
            raise ValueError("usuario nao pode realizar descarte no momento")
        id_solicitacao = str(uuid.uuid4())
        solicitacao = SolicitacaoDescarte(id_solicitacao, usuario, ponto_coleta)
        self._solicitacoes[id_solicitacao] = solicitacao
        
        if self._dados:
            self._dados.salvar_solicitacao(solicitacao)
        
        return solicitacao

    def adicionar_item_solicitacao(
        self,
        solicitacao: SolicitacaoDescarte,
        dispositivo: DispositivoEletronico,
        quantidade: int = 1,
        observacoes: str = ""
    ) -> ItemDescarte:
        """Adiciona um dispositivo à solicitação."""
        item = ItemDescarte(dispositivo, quantidade, observacoes)
        solicitacao.adicionar_item(item)
        
        if self._dados:
            self._dados.salvar_dispositivo(dispositivo)
            self._dados.salvar_itens_descarte(solicitacao.id, item)
        
        return item

    def definir_ponto_coleta(
        self,
        solicitacao: SolicitacaoDescarte,
        ponto_coleta: PontoColeta
    ):
        """Define onde será entregue e verifica capacidade."""
        peso_total = solicitacao.calcular_peso_total()
        
        if not ponto_coleta.pode_receber(peso_total):
            raise ValueError(
                f"ponto de coleta {ponto_coleta.nome} nao tem capacidade"
            )
            
        solicitacao.ponto_coleta = ponto_coleta
        ponto_coleta.adicionar_ocupacao(peso_total)
        
        if self._dados:
            self._dados.salvar_solicitacao(solicitacao)

    def definir_metodo_tratamento(
        self,
        solicitacao: SolicitacaoDescarte,
        metodo: MetodoTratamento
    ):
        """Define qual método de tratamento será usado."""
        solicitacao.metodo_tratamento = metodo
        if self._dados:
            estado = solicitacao.estado.obter_nome().upper().replace(' ', '_')
            self._dados.atualizar_solicitacao(solicitacao.id, estado, metodo.obter_nome())

    def avancar_estado_solicitacao(self, solicitacao: SolicitacaoDescarte):
        """Avança para o próximo estado (padrão State)."""
        solicitacao.avancar_estado()
        if self._dados:
            estado = solicitacao.estado.obter_nome().upper().replace(' ', '_')
            self._dados.atualizar_solicitacao(solicitacao.id, estado)
            # crédito de pontos é feito pela camada web após calcular valor_final × 10%

    def cancelar_solicitacao(self, solicitacao: SolicitacaoDescarte, motivo: str = ""):
        """Cancela uma solicitação com motivo opcional."""
        solicitacao.cancelar(motivo)
        if self._dados:
            estado = solicitacao.estado.obter_nome().upper().replace(' ', '_')
            self._dados.atualizar_solicitacao(solicitacao.id, estado)

    def _sincronizar_solicitacoes_com_banco(self) -> None:
        """Sincroniza novas solicitacoes e mudancas externas do banco para o cache."""
        if not (self._dados and self._servico_usuario and self._servico_ponto):
            return
        if not hasattr(self._dados, 'buscar_todas_solicitacoes'):
            return
        from .factories import EstadoFactory

        rows = self._dados.buscar_todas_solicitacoes()
        faltantes = False
        for row in rows:
            sol = self._solicitacoes.get(row['id'])
            if sol is None:
                faltantes = True
                continue
            chaves = set(row.keys())
            estado_db = EstadoFactory.criar_do_banco(row['estado'])
            if sol.estado.obter_nome() != estado_db.obter_nome():
                sol._estado = estado_db
            if 'empresa_responsavel_id' in chaves:
                sol._empresa_responsavel_id = row['empresa_responsavel_id']
                sol._base_operacional_id = row['base_operacional_id']
                if row['atribuida_em']:
                    try:
                        sol._atribuida_em = datetime.fromisoformat(row['atribuida_em'])
                    except (ValueError, TypeError):
                        pass
                if row['endereco_coleta'] is not None:
                    sol._endereco_coleta = row['endereco_coleta']
                if row['nome_contato'] is not None:
                    sol._nome_contato = row['nome_contato']
                if 'peso_confirmado_kg' in chaves and row['peso_confirmado_kg'] is not None:
                    sol._peso_confirmado_kg = float(row['peso_confirmado_kg'])
            if 'id_usuario' in chaves:
                usuario_cache = self._servico_usuario.buscar_usuario(row['id_usuario'])
                if usuario_cache is not None:
                    sol._usuario = usuario_cache
        if faltantes:
            self._carregar_solicitacoes_do_banco()

    def listar_solicitacoes(self) -> List[SolicitacaoDescarte]:
        """Retorna todas as solicitações, sincronizando com o banco quando configurado."""
        if self._dados and self._servico_usuario and self._servico_ponto:
            if not self._solicitacoes:
                self._carregar_solicitacoes_do_banco()
            else:
                self._sincronizar_solicitacoes_com_banco()
        return list(self._solicitacoes.values())

    def obter_solicitacao(self, id: str) -> Optional[SolicitacaoDescarte]:
        """Busca uma solicitação pelo ID, sincronizando mudanças do banco."""
        if self._dados and self._servico_usuario and self._servico_ponto:
            self._sincronizar_solicitacoes_com_banco()
        return self._solicitacoes.get(id)

    _MAPA_SUBCATEGORIAS = {
        'smartphone_basico': 'smartphone_basico',
        'smartphone basico': 'smartphone_basico',
        'celular basico': 'smartphone_basico',
        'smartphone_medio': 'smartphone_medio',
        'smartphone medio': 'smartphone_medio',
        'smartphone intermediario': 'smartphone_medio',
        'smartphone': 'smartphone_medio',
        'celular': 'smartphone_medio',
        'telefone': 'smartphone_medio',
        'smartphone_premium': 'smartphone_premium',
        'smartphone premium': 'smartphone_premium',
        'iphone': 'iphone',
        'notebook_basico': 'notebook_basico',
        'notebook basico': 'notebook_basico',
        'notebook': 'notebook_basico',
        'laptop': 'notebook_basico',
        'tablet': 'notebook_basico',
        'notebook_gamer': 'notebook_gamer',
        'notebook gamer': 'notebook_gamer',
        'desktop': 'desktop',
        'computador': 'desktop',
        'pc': 'desktop',
        'geladeira': 'geladeira',
        'refrigerador': 'geladeira',
        'freezer': 'geladeira',
        'lavadora': 'lavadora',
        'maquina de lavar': 'lavadora',
        'ar_condicionado': 'ar_condicionado',
        'ar condicionado': 'ar_condicionado',
        'ar-condicionado': 'ar_condicionado',
        'micro_ondas': 'micro_ondas',
        'micro-ondas': 'micro_ondas',
        'microondas': 'micro_ondas',
        'tv': 'tv',
        'televisor': 'tv',
        'televisao': 'tv',
        'monitor': 'tv',
    }
    _SUBCATEGORIA_PADRAO_POR_TIPO = {
        'celular': 'smartphone_medio',
        'computador': 'notebook_basico',
        'eletrodomestico': 'geladeira',
    }

    @classmethod
    def normalizar_subcategoria(
        cls, subcategoria: str, tipo_dispositivo: str = ''
    ) -> str:
        """Normaliza rotulos humanos/mobile para chaves canonicas de tabela_precos."""
        bruto = str(subcategoria or '').strip()
        if not bruto:
            return cls._SUBCATEGORIA_PADRAO_POR_TIPO.get(
                str(tipo_dispositivo or '').strip().lower(), ''
            )
        sem_acento = ''.join(
            ch for ch in unicodedata.normalize('NFKD', bruto)
            if not unicodedata.combining(ch)
        ).lower().strip()
        chave_espaco = ' '.join(sem_acento.replace('_', ' ').split())
        if sem_acento in cls._MAPA_SUBCATEGORIAS:
            return cls._MAPA_SUBCATEGORIAS[sem_acento]
        if chave_espaco in cls._MAPA_SUBCATEGORIAS:
            return cls._MAPA_SUBCATEGORIAS[chave_espaco]
        return bruto

    @staticmethod
    def calcular_co2_evitado(solicitacoes: List[SolicitacaoDescarte]) -> float:
        """Formula unica de CO2 evitado (kg) alinhada ao dominio e relatorios."""
        return round(sum(s.calcular_impacto_total() for s in solicitacoes), 2)

    @staticmethod
    def calcular_metricas(solicitacoes: List[SolicitacaoDescarte]) -> dict:
        """Retorna peso_total, impacto_total, pontos e total_processadas para a lista dada."""
        _finais = {'Reciclado', 'Reutilizado', 'Descartado'}
        peso_total = sum(s.calcular_peso_total() for s in solicitacoes)
        return {
            'peso_total': peso_total,
            'impacto_total': sum(s.calcular_impacto_total() for s in solicitacoes),
            'pontos': int(peso_total * 10),
            'total_processadas': sum(1 for s in solicitacoes if s.estado.obter_nome() in _finais),
        }

    MULTIPLICADORES_ESTADO = {
        'funcionando':   1.00,
        'defeito_leve':  0.40,
        'defeito_grave': 0.15,
    }
    OVERRIDE_CAP_FACTOR = 1.50
    # comissao EcoTech por plano (o restante fica para a empresa)
    TAXAS_ECOTECH = {'free': 0.08, 'professional': 0.05, 'enterprise': 0.02}

    @staticmethod
    def calcular_valor_avaliado(
        estado_produto: str,
        valor_base: float,
        valor_minimo_sucata: float,
        valor_proposto: float = None
    ) -> float:
        if valor_proposto is not None:
            return round(valor_proposto, 2)
        if estado_produto == 'sucata':
            return round(valor_minimo_sucata, 2)
        mult = ServicoDescarte.MULTIPLICADORES_ESTADO.get(estado_produto, 1.00)
        return round(valor_base * mult, 2)

    @staticmethod
    def validar_override(
        valor_proposto: float,
        valor_base: float,
        valor_minimo_sucata: float
    ) -> dict:
        cap = round(valor_base * ServicoDescarte.OVERRIDE_CAP_FACTOR, 2)
        if valor_proposto < valor_minimo_sucata:
            return {
                'status': 'invalido',
                'motivo': f'abaixo do mínimo de sucata (R$ {valor_minimo_sucata:.2f})',
                'valor_aplicado': valor_minimo_sucata,
            }
        if valor_proposto > cap:
            return {
                'status': 'pendente_doc',
                'motivo': f'acima de 150% do valor base — exige comprovante (cap R$ {cap:.2f})',
                'valor_aplicado': cap,
            }
        return {'status': 'aprovado', 'motivo': '', 'valor_aplicado': round(valor_proposto, 2)}

    @staticmethod
    def calcular_progresso(solicitacoes: List[SolicitacaoDescarte],
                           meta_missao: int = 15, meta_tier: int = 1200) -> dict:
        """Retorna progresso_missao e progresso_tier como inteiros 0–100."""
        pontos = int(sum(s.calcular_peso_total() for s in solicitacoes) * 10)
        return {
            'progresso_missao': min(round((len(solicitacoes) / meta_missao) * 100), 100),
            'progresso_tier': min(round((pontos / meta_tier) * 100), 100),
        }

    @staticmethod
    def filtrar_por_estado(solicitacoes: List[SolicitacaoDescarte], estado: str = '') -> List[SolicitacaoDescarte]:
        """Filtra a lista pelo nome do estado (case-insensitive, substring). Sem filtro devolve tudo."""
        if not estado:
            return solicitacoes
        return [s for s in solicitacoes if estado.lower() in s.estado.obter_nome().lower()]

    @staticmethod
    def calcular_stats_estados(solicitacoes: List[SolicitacaoDescarte]) -> dict:
        """Conta solicitações por grupo de estado."""
        _finais = {'Reciclado', 'Reutilizado', 'Descartado'}
        return {
            'pendentes':   sum(1 for s in solicitacoes if s.estado.obter_nome() == 'Solicitado'),
            'em_coleta':   sum(1 for s in solicitacoes if s.estado.obter_nome() == 'Coletado'),
            'processando': sum(1 for s in solicitacoes if s.estado.obter_nome() == 'Em Processamento'),
            'finalizadas': sum(1 for s in solicitacoes if s.estado.obter_nome() in _finais),
        }

    @staticmethod
    def calcular_info_tier(pontos: int) -> dict:
        """Retorna nome, meta, proximo_nome e progresso_pct do tier atual."""
        for minimo, nome, meta, proximo in reversed(ServicoDescarte._TIERS):
            if pontos >= minimo:
                progresso_pct = min(round((pontos / meta) * 100), 100) if meta else 100
                return {
                    'nome': nome,
                    'meta': meta,
                    'proximo_nome': proximo or '-',
                    'progresso_pct': progresso_pct,
                }
        return {'nome': 'Bronze', 'meta': 300, 'proximo_nome': 'Prata', 'progresso_pct': 0}


class ServicoRelatorio:
    """Gera relatórios ambientais a partir das solicitações de descarte."""
    
    def gerar_relatorio_periodo(
        self,
        titulo: str,
        solicitacoes: List[SolicitacaoDescarte],
        data_inicio: Optional[datetime] = None,
        data_fim: Optional[datetime] = None
    ) -> RelatorioAmbiental:
        """Cria relatório consolidando as solicitações do período."""
        relatorio = RelatorioAmbiental(titulo)

        for solicitacao in solicitacoes:
            data_ref = (
                getattr(solicitacao, '_data_referencia_relatorio', None)
                or solicitacao._data_criacao
            )
            if data_inicio and data_ref < data_inicio:
                continue
            if data_fim and data_ref > data_fim:
                continue
            relatorio.adicionar_solicitacao(solicitacao)

        return relatorio


class ServicoSaque:
    """Gerencia o saldo de pontos do usuário e solicitações de saque."""

    TAXA_PONTOS_POR_KG = 10       # pontos ganhos por kg descartado
    TAXA_REAIS_POR_PONTO = 0.01   # R$ por ponto (100 pts = R$ 1,00)

    def __init__(self, dados: Optional[RepositorioBase] = None):
        self._dados = dados

    def calcular_pontos(self, solicitacoes: List[SolicitacaoDescarte], id_usuario: str) -> int:
        """Retorna os pontos acumulados com base no peso total descartado."""
        peso_total = sum(
            s.calcular_peso_total()
            for s in solicitacoes
            if s.usuario.id == id_usuario
        )
        return int(peso_total * self.TAXA_PONTOS_POR_KG)

    def calcular_saldo_disponivel(
        self,
        solicitacoes: List[SolicitacaoDescarte],
        id_usuario: str
    ) -> float:
        """
        Calcula o saldo disponível em R$ para saque.

        Fórmula: (pontos_acumulados × 0,01) − total_já_sacado
        """
        pontos = self.calcular_pontos(solicitacoes, id_usuario)
        saldo_bruto = round(pontos * self.TAXA_REAIS_POR_PONTO, 2)

        total_sacado = 0.0
        if self._dados:
            total_sacado = self._dados.buscar_total_sacado_usuario(id_usuario)

        return max(0.0, round(saldo_bruto - total_sacado, 2))

    def solicitar_saque(
        self,
        id_usuario: str,
        valor: float,
        metodo: str,
        saldo_disponivel: float,
        chave_idempotencia: Optional[str] = None,
        titular: str = '',
    ) -> Dict:
        """
        Registra uma solicitação de saque de forma atomica quando ha banco configurado.

        Raises:
            ValueError: Se o valor for inválido ou exceder o saldo disponível.
        """
        chave = str(chave_idempotencia or '').strip()
        if len(chave) > 100:
            raise ValueError("A chave de idempotencia deve ter no maximo 100 caracteres.")

        if valor <= 0:
            raise ValueError("O valor do saque deve ser positivo.")

        id_saque = (
            str(uuid.uuid5(uuid.NAMESPACE_URL, f'ecotech:saque:{id_usuario}:{chave}'))[:12]
            if chave else str(uuid.uuid4())[:12]
        )
        agora = datetime.now()
        data = agora.strftime('%d %b %Y')
        hora = agora.strftime('%H:%M')
        criado_em = agora.isoformat(timespec='seconds')

        if self._dados and hasattr(self._dados, 'registrar_saque_atomico'):
            return self._dados.registrar_saque_atomico(
                id_saque=id_saque,
                id_usuario=id_usuario,
                valor=valor,
                metodo=metodo,
                data=data,
                hora=hora,
                status='pendente',
                taxa_reais_por_ponto=self.TAXA_REAIS_POR_PONTO,
                titular=titular,
                criado_em=criado_em,
                saldo_disponivel_externo=saldo_disponivel,
            )

        if chave and self._dados:
            existente = next(
                (
                    dict(item) for item in self._dados.buscar_saques_usuario(id_usuario)
                    if item['id'] == id_saque
                ),
                None,
            )
            if existente:
                if (
                    round(float(existente['valor']), 2) != round(float(valor), 2)
                    or existente['metodo'] != metodo
                ):
                    raise ValueError(
                        "A chave de idempotencia ja foi usada com outros dados."
                    )
                existente['repetido'] = True
                return existente

        if valor > saldo_disponivel:
            raise ValueError(
                f"Saldo insuficiente. Disponível: R$ {saldo_disponivel:.2f}"
            )

        if self._dados:
            self._dados.salvar_saque(
                id_saque, id_usuario, valor, metodo, data, hora, 'pendente'
            )

        return {
            'id': id_saque,
            'valor': valor,
            'metodo': metodo,
            'data': data,
            'hora': hora,
            'status': 'pendente',
            'titular': titular,
            'criado_em': criado_em,
        }

    def listar_saques(self, id_usuario: str) -> List[Dict]:
        """Retorna o histórico de saques do usuário."""
        if not self._dados:
            return []
        rows = self._dados.buscar_saques_usuario(id_usuario)
        resultado = []
        for r in rows:
            chaves = set(r.keys()) if hasattr(r, 'keys') else set()
            resultado.append({
                'id': r['id'],
                'valor': r['valor'],
                'metodo': r['metodo'],
                'data': r['data'],
                'hora': r['hora'],
                'status': r['status'],
                'titular': r['titular'] if 'titular' in chaves else '',
                'criado_em': r['criado_em'] if 'criado_em' in chaves else None,
                'chave_pix': r['chave_pix'] if 'chave_pix' in chaves else '',
                'comprovante_protocolo': r['comprovante_protocolo'] if 'comprovante_protocolo' in chaves else None,
                'motivo_rejeicao': r['motivo_rejeicao'] if 'motivo_rejeicao' in chaves else None,
            })
        return resultado


class ServicoAutenticacao:
    """Gerencia autenticação e ciclo de vida seguro da sessão."""

    TIPOS_VALIDOS = ('cidadao', 'empresa', 'administrador')

    _TIPO_NORMALIZACAO = {
        'cidadão': 'cidadao',
        'empresa': 'empresa',
        'administrador': 'administrador',
    }

    def __init__(self, servico_usuario: 'ServicoUsuario'):
        self._servico_usuario = servico_usuario

    def autenticar(self, tipo: str, credencial: str, senha: str) -> Optional[Usuario]:
        """
        Valida credencial e senha. Retorna o objeto Usuario ou None.

        Args:
            tipo: 'cidadao', 'empresa' ou 'administrador'.
            credencial: CPF (cidadao), CNPJ (empresa) ou e-mail (administrador).
            senha: Senha em texto claro (comparada ao hash armazenado).
        """
        if tipo not in self.TIPOS_VALIDOS:
            return None
        return self._servico_usuario.autenticar(tipo, credencial, senha)

    def criar_dados_sessao(self, usuario: Usuario) -> Dict:
        """Gera o dicionário de dados a serem gravados na sessão Flask."""
        tipo_raw = usuario.obter_tipo().split()[0].lower()
        tipo_normalizado = self._TIPO_NORMALIZACAO.get(tipo_raw, tipo_raw)
        return {
            'user_id': usuario.id,
            'user_nome': usuario.nome,
            'user_tipo': tipo_normalizado,
        }


class ServicoPontoColeta:
    """Gerencia pontos de coleta, com cache em memória e persistência no banco."""
    
    def __init__(self, dados: Optional[RepositorioBase] = None):
        self._dados = dados
        self._pontos: Dict[str, PontoColeta] = {}
        if self._dados:
            self._carregar_pontos()
    
    def _carregar_pontos(self):
        """Carrega pontos ativos do banco para o cache e sincroniza desativacoes."""
        pontos_db = self._dados.buscar_todos_pontos_coleta()
        ids_ativos = set()
        for p in pontos_db:
            ids_ativos.add(p['id'])
            ponto = PontoColeta(
                p['id'],
                p['nome'],
                p['endereco'],
                p['latitude'],
                p['longitude'],
                p['capacidade_kg']
            )
            ponto.ocupacao_atual_kg = p['ocupacao_atual_kg']
            ponto._ativo = True
            self._pontos[p['id']] = ponto
        for pid, ponto_cache in self._pontos.items():
            if pid not in ids_ativos:
                ponto_cache._ativo = False

    def criar_ponto_coleta(
        self,
        nome: str,
        endereco: str,
        latitude: float,
        longitude: float,
        capacidade_kg: float = 1000.0
    ) -> PontoColeta:
        """Cria e persiste um novo ponto de coleta."""
        id_ponto = str(uuid.uuid4())
        ponto = PontoColeta(id_ponto, nome, endereco, latitude, longitude, capacidade_kg)
        self._pontos[id_ponto] = ponto
        
        if self._dados:
            self._dados.salvar_ponto(ponto)
        
        return ponto
    
    def adicionar_ponto(self, ponto: PontoColeta):
        """Adiciona um ponto de coleta ao cache."""
        self._pontos[ponto.id] = ponto
    
    def listar_pontos(self) -> List[PontoColeta]:
        """Retorna todos os pontos de coleta, sincronizando com o banco."""
        if self._dados:
            self._carregar_pontos()
        return list(self._pontos.values())
    
    def buscar_ponto(self, id: str) -> Optional[PontoColeta]:
        """Busca um ponto de coleta pelo ID, sincronizando do banco se necessário."""
        if self._dados and hasattr(self._dados, 'buscar_ponto_coleta'):
            row = self._dados.buscar_ponto_coleta(id)
            if not row:
                self._pontos.pop(id, None)
                return None
            ponto = PontoColeta(
                row['id'],
                row['nome'],
                row['endereco'],
                row['latitude'],
                row['longitude'],
                row['capacidade_kg'],
            )
            ponto.ocupacao_atual_kg = float(row['ocupacao_atual_kg'] or 0.0)
            ponto._ativo = bool(row['ativo'])
            self._pontos[id] = ponto
            return ponto
        return self._pontos.get(id)

    def criar_para_empresa(
        self, empresa_id: str, nome: str, endereco: str,
        latitude: float, longitude: float, capacidade_kg: float,
    ) -> PontoColeta:
        if not empresa_id:
            raise ValueError("empresa e obrigatoria")
        if not nome or not nome.strip():
            raise ValueError("nome do ponto e obrigatorio")
        if not endereco or not endereco.strip():
            raise ValueError("endereco do ponto e obrigatorio")
        capacidade = float(capacidade_kg)
        if capacidade <= 0:
            raise ValueError("capacidade deve ser positiva")
        ponto = self.criar_ponto_coleta(
            nome.strip(), endereco.strip(), float(latitude), float(longitude),
            capacidade,
        )
        self._dados.vincular_empresa_a_ponto(ponto.id, empresa_id)
        return ponto

    def atualizar_da_empresa(
        self, empresa_id: str, id_ponto: str, nome: str, endereco: str,
        latitude: float, longitude: float, capacidade_kg: float,
    ) -> PontoColeta:
        row = self._dados.buscar_ponto_coleta(id_ponto)
        if not row or row['id_empresa'] != empresa_id:
            raise PermissionError("ponto de coleta nao pertence a empresa")
        if not nome or not nome.strip():
            raise ValueError("nome do ponto e obrigatorio")
        if not endereco or not endereco.strip():
            raise ValueError("endereco do ponto e obrigatorio")
        capacidade = float(capacidade_kg)
        ponto = PontoColeta(
            id_ponto, nome.strip(), endereco.strip(), float(latitude),
            float(longitude), capacidade,
        )
        ponto.ocupacao_atual_kg = float(row['ocupacao_atual_kg'])
        self._dados.atualizar_ponto_empresa(
            id_ponto, empresa_id, ponto.nome, ponto.endereco,
            ponto.latitude, ponto.longitude, ponto.capacidade_kg,
        )
        ponto._ativo = bool(row['ativo'])
        self._pontos[id_ponto] = ponto
        return ponto

    def definir_atividade_da_empresa(
        self, empresa_id: str, id_ponto: str, ativo: bool,
    ) -> None:
        row = self._dados.buscar_ponto_coleta(id_ponto)
        if not row or row['id_empresa'] != empresa_id:
            raise PermissionError("ponto de coleta nao pertence a empresa")
        self._dados.definir_atividade_ponto_empresa(
            id_ponto, empresa_id, ativo
        )
        ponto = self._pontos.get(id_ponto)
        if ponto:
            ponto._ativo = bool(ativo)


class ServicoBaseOperacional:
    """Gerencia bases operacionais pertencentes às empresas."""

    def __init__(self, dados: RepositorioBase):
        self._dados = dados

    @staticmethod
    def _de_row(row) -> BaseOperacional:
        chaves = set(row.keys())
        categorias = (row['categorias'] or '*').split(',') if 'categorias' in chaves else ('*',)
        janelas = []
        if 'janelas' in chaves and row['janelas']:
            for janela in row['janelas'].split(','):
                dia, inicio, fim = janela.split('@')
                janelas.append(JanelaAtendimento(
                    int(dia), time.fromisoformat(inicio), time.fromisoformat(fim)
                ))
        indisponivel_ate = None
        if 'indisponivel_ate' in chaves and row['indisponivel_ate']:
            indisponivel_ate = datetime.fromisoformat(row['indisponivel_ate'])
        return BaseOperacional(
            id=row['id'], empresa_id=row['empresa_id'], nome=row['nome'],
            endereco=row['endereco'], latitude=row['latitude'],
            longitude=row['longitude'],
            raio_atendimento_km=row['raio_atendimento_km'],
            raio_coleta_domiciliar_km=(
                row['raio_coleta_domiciliar_km']
                if 'raio_coleta_domiciliar_km' in chaves
                else None
            ),
            capacidade_kg=row['capacidade_kg'],
            ocupacao_atual_kg=row['ocupacao_atual_kg'],
            realiza_coleta_domiciliar=bool(row['realiza_coleta_domiciliar']),
            ativa=bool(row['ativa']), ponto_coleta_id=row['ponto_coleta_id'],
            categorias_atendidas=categorias,
            disponibilidade=tuple(janelas),
            indisponivel_ate=indisponivel_ate,
            empresa_ativa=bool(row['empresa_ativa']) if 'empresa_ativa' in chaves else True,
            carga_operacional=row['carga_operacional'] if 'carga_operacional' in chaves else 0,
            capacidade_comprometida_kg=(
                row['capacidade_comprometida_kg']
                if 'capacidade_comprometida_kg' in chaves else 0
            ),
            penalidade_ranking=(
                row['penalidade_ranking']
                if 'penalidade_ranking' in chaves and row['penalidade_ranking'] is not None else 0.0
            ),
        )

    def criar(self, empresa_id: str, dados_base: Dict) -> BaseOperacional:
        base = BaseOperacional(
            id=dados_base.get('id') or str(uuid.uuid4()),
            empresa_id=empresa_id, nome=dados_base['nome'],
            endereco=dados_base['endereco'],
            latitude=float(dados_base['latitude']),
            longitude=float(dados_base['longitude']),
            raio_atendimento_km=float(dados_base['raio_atendimento_km']),
            raio_coleta_domiciliar_km=(
                float(dados_base['raio_coleta_domiciliar_km'])
                if dados_base.get('raio_coleta_domiciliar_km') not in (None, '')
                else None
            ),
            capacidade_kg=float(dados_base['capacidade_kg']),
            realiza_coleta_domiciliar=bool(
                dados_base.get('realiza_coleta_domiciliar', True)
            ),
        )
        self._dados.salvar_base_operacional(base)
        return base

    def listar_empresa(self, empresa_id: str) -> List[BaseOperacional]:
        return [
            self._de_row(row)
            for row in self._dados.buscar_bases_empresa(empresa_id)
        ]

    def buscar(self, id_base: str) -> Optional[BaseOperacional]:
        row = self._dados.buscar_base_operacional(id_base)
        return self._de_row(row) if row else None

    def atualizar(
        self, empresa_id: str, id_base: str, dados_base: Dict
    ) -> BaseOperacional:
        atual = self.buscar(id_base)
        if not atual or not atual.pertence_a(empresa_id):
            raise PermissionError("base operacional não pertence à empresa")
        base = BaseOperacional(
            id=id_base, empresa_id=empresa_id,
            nome=dados_base['nome'], endereco=dados_base['endereco'],
            latitude=float(dados_base['latitude']),
            longitude=float(dados_base['longitude']),
            raio_atendimento_km=float(dados_base['raio_atendimento_km']),
            raio_coleta_domiciliar_km=(
                float(dados_base['raio_coleta_domiciliar_km'])
                if dados_base.get('raio_coleta_domiciliar_km') not in (None, '')
                else None
            ),
            capacidade_kg=float(dados_base['capacidade_kg']),
            ocupacao_atual_kg=atual.ocupacao_atual_kg,
            realiza_coleta_domiciliar=bool(
                dados_base.get('realiza_coleta_domiciliar', False)
            ),
            ativa=atual.ativa, ponto_coleta_id=atual.ponto_coleta_id,
        )
        self._dados.atualizar_base_operacional(base)
        return base

    def definir_atividade(
        self, empresa_id: str, id_base: str, ativa: bool
    ) -> None:
        atual = self.buscar(id_base)
        if not atual or not atual.pertence_a(empresa_id):
            raise PermissionError("base operacional não pertence à empresa")
        self._dados.definir_atividade_base(id_base, empresa_id, ativa)

    def listar_candidatas(self) -> List[BaseOperacional]:
        return [self._de_row(row) for row in self._dados.buscar_bases_candidatas()]

    def configurar_categorias(
        self, empresa_id: str, id_base: str, categorias: List[str]
    ) -> None:
        self._dados.configurar_categorias_base(id_base, empresa_id, categorias)

    def configurar_disponibilidade(
        self, empresa_id: str, id_base: str, janelas: List[JanelaAtendimento]
    ) -> None:
        self._dados.configurar_disponibilidade_base(id_base, empresa_id, janelas)

    def definir_indisponibilidade(
        self, empresa_id: str, id_base: str, indisponivel_ate
    ) -> None:
        self._dados.definir_indisponibilidade_base(
            id_base, empresa_id, indisponivel_ate
        )


class ServicoUsuario:
    """Gerencia cadastro, autenticação e consulta de usuários."""
    
    def __init__(self, dados: Optional[RepositorioBase] = None):
        self._dados = dados
        self._usuarios: Dict[str, Usuario] = {}
        if self._dados:
            self._carregar_usuarios()
    
    def _carregar_usuarios(self):
        """Carrega usuários do banco para o cache."""
        usuarios_db = self._dados.buscar_todos_usuarios()
        for u in usuarios_db:
            try:
                if u['tipo'] == 'cidadao':
                    dados_cidadao = self._dados.buscar_cidadao(u['id'])
                    if dados_cidadao:
                        usuario = Cidadao(
                            dados_cidadao['id'],
                            dados_cidadao['nome'],
                            dados_cidadao['email'],
                            dados_cidadao['cpf']
                        )
                        if not u['ativo']:
                            usuario.desativar()
                        self._usuarios[u['id']] = usuario
                elif u['tipo'] == 'empresa':
                    dados_empresa = self._dados.buscar_empresa(u['id'])
                    if dados_empresa:
                        usuario = Empresa(
                            dados_empresa['id'],
                            dados_empresa['nome'],
                            dados_empresa['email'],
                            dados_empresa['cnpj'],
                            dados_empresa['razao_social']
                        )
                        if not u['ativo']:
                            usuario.desativar()
                        self._usuarios[u['id']] = usuario
                elif u['tipo'] == 'administrador':
                    usuario = Administrador(
                        u['id'],
                        u['nome'],
                        u['email']
                    )
                    if not u['ativo']:
                        usuario.desativar()
                    self._usuarios[u['id']] = usuario
            except (ValueError, KeyError):
                pass
    
    def criar_usuario(self, tipo: str, dados: Dict, senha: str = "") -> Usuario:
        """Cria e persiste um usuário. Gera hash da senha se fornecida."""
        from .factories import UsuarioFactory

        if 'id' not in dados:
            dados['id'] = str(uuid.uuid4())

        if tipo == 'cidadao':
            cpf = dados.get('cpf', '').replace('.', '').replace('-', '').strip()
            dados['cpf'] = cpf
            if not _validar_cpf(cpf):
                raise ValueError('CPF inválido.')
        elif tipo == 'empresa':
            cnpj = dados.get('cnpj', '').replace('.', '').replace('-', '').replace('/', '').strip().upper()
            dados['cnpj'] = cnpj
            if not _validar_cnpj(cnpj):
                raise ValueError('CNPJ inválido.')
        
        usuario = UsuarioFactory.criar_usuario(tipo, dados)
        self._usuarios[usuario.id] = usuario
        
        password_hash = generate_password_hash(senha) if senha else ""
        
        if self._dados:
            if tipo == 'cidadao':
                self._dados.salvar_cidadao(usuario, password_hash)
            elif tipo == 'empresa':
                self._dados.salvar_empresa(usuario, password_hash)
            elif tipo == 'administrador':
                self._dados.salvar_administrador(usuario, password_hash)
        
        return usuario
    
    def sincronizar_usuario(self, id: str) -> Optional[Usuario]:
        """Atualiza ou carrega um usuario do banco para manter o cache coerente."""
        if not self._dados:
            return self._usuarios.get(id)
        row = self._dados.buscar_usuario(id)
        if not row:
            self._usuarios.pop(id, None)
            return None
        existente = self._usuarios.get(id)
        if existente is not None:
            existente._nome = row['nome']
            existente._email = row['email']
            existente._ativo = bool(row['ativo'])
            return existente
        try:
            if row['tipo'] == 'cidadao':
                det = self._dados.buscar_cidadao(id)
                if det:
                    usuario = Cidadao(det['id'], det['nome'], det['email'], det['cpf'])
                    if not row['ativo']:
                        usuario.desativar()
                    self._usuarios[id] = usuario
            elif row['tipo'] == 'empresa':
                det = self._dados.buscar_empresa(id)
                if det:
                    usuario = Empresa(
                        det['id'], det['nome'], det['email'],
                        det['cnpj'], det['razao_social'],
                    )
                    if not row['ativo']:
                        usuario.desativar()
                    self._usuarios[id] = usuario
            elif row['tipo'] == 'administrador':
                usuario = Administrador(row['id'], row['nome'], row['email'])
                if not row['ativo']:
                    usuario.desativar()
                self._usuarios[id] = usuario
        except (ValueError, KeyError):
            pass
        return self._usuarios.get(id)

    def desativar_no_cache(self, id: str) -> None:
        """Reflete desativacao imediata no cache em memoria."""
        usuario = self._usuarios.get(id)
        if usuario is not None:
            usuario.desativar()

    def buscar_usuario(self, id: str) -> Optional[Usuario]:
        """Busca um usuário pelo ID."""
        if id not in self._usuarios and self._dados:
            return self.sincronizar_usuario(id)
        return self._usuarios.get(id)

    def autenticar(self, tipo: str, credencial: str, senha: str) -> Optional[Usuario]:
        """Verifica credencial (CPF/CNPJ/email) e senha. Retorna o usuário ou None."""
        if not self._dados:
            return None

        if tipo == 'cidadao':
            if not _validar_cpf(credencial):
                return None
            row = self._dados.buscar_usuario_por_cpf(credencial)
        elif tipo == 'empresa':
            if not _validar_cnpj(credencial):
                return None
            row = self._dados.buscar_usuario_por_cnpj(credencial)
        elif tipo == 'administrador':
            row = self._dados.buscar_usuario_por_email(credencial)
        else:
            return None

        if not row:
            return None

        hash_armazenado = row['password_hash'] or ""
        if not hash_armazenado or not check_password_hash(hash_armazenado, senha):
            return None

        return self.sincronizar_usuario(row['id'])
    
    def listar_usuarios(self) -> List[Usuario]:
        """Retorna todos os usuários cadastrados."""
        return list(self._usuarios.values())

