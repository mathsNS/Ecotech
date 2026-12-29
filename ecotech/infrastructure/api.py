"""Camada de API JSON do EcoTech, usada pelo app mobile (prefixo /api/v1).

As rotas aqui apenas traduzem HTTP <-> services existentes em
`ecotech/application/`. Nenhuma regra de negocio deve ser reimplementada
neste modulo, ela ja existe nos services e no dominio.
"""

import csv
import hmac
import io
import json
import math
import os
import sqlite3
import uuid
from datetime import datetime, time, timedelta, timezone
from functools import wraps

import jwt
from flask import Blueprint, Response, current_app, jsonify, request
from werkzeug.security import check_password_hash, generate_password_hash

from ..application.agendamento import (
    avaliar_status_funcionamento,
    categoria_aceita_no_ponto,
    normalizar_categorias_aceitas,
    normalizar_horario_funcionamento,
    resumo_horario_funcionamento,
)
from ..application.authorization import (
    listar_solicitacoes_visiveis_empresa,
    usuario_pode_operar_solicitacao,
    usuario_pode_visualizar_solicitacao,
)
from ..application.catalogo import montar_catalogo_produtos
from ..application.elegibilidade import DemandaColeta
from ..application.excecoes_operacionais import ServicoExcecoesOperacionais
from ..application.factories import DispositivoFactory, MetodoTratamentoFactory
from ..application.gamificacao import ServicoGamificacao
from ..application.planos import (
    buscar_plano,
    listar_planos,
    nivel_destaque_plano,
    recursos_do_plano,
    selo_destaque_plano,
)
from ..domain.dispositivos import EstadoProduto
from ..domain.estados import BuscandoEmpresa, Solicitado
from ..domain.logistica import Coordenadas, JanelaAtendimento
from ..application.services import (
    ServicoAutenticacao,
    ServicoDescarte,
    ServicoRelatorio,
    ServicoSaque,
    ServicoUsuario,
)
from .notificacoes_externas import DespachanteNotificacoesExternas
from .pagamentos import criar_gateway_pagamento_padrao
from .pdf import gerar_cdf, gerar_mtr, gerar_relatorio_pnrs_pdf
from .persistence.lgpd_repo import (
    VERSAO_PRIVACIDADE_ATUAL,
    VERSAO_TERMOS_ATUAL,
    documentos_legais_atuais,
)
from .uploads import MAX_FOTOS_POR_SOLICITACAO, ler_foto_validada

ALGORITMO_JWT = 'HS256'
EXPIRACAO_TOKEN_HORAS = 8


def _expiracao_token_horas() -> int:
    try:
        configurada = int(
            current_app.config.get('JWT_EXPIRACAO_HORAS', EXPIRACAO_TOKEN_HORAS)
        )
    except (TypeError, ValueError):
        configurada = EXPIRACAO_TOKEN_HORAS
    return min(168, max(1, configurada))


def _chave_jwt() -> str:
    """Chave usada para assinar o token, propria para nao acoplar ao cookie de sessao."""
    return (
        os.environ.get('ECOTECH_JWT_SECRET')
        or current_app.config.get('JWT_SECRET')
        or current_app.secret_key
    )


def gerar_token(
    usuario_id: str, nome: str, tipo: str, token_version: int = 1
) -> str:
    """Gera o token de acesso do usuario autenticado."""
    agora = datetime.now(timezone.utc)
    payload = {
        'sub': usuario_id,
        'nome': nome,
        'tipo': tipo,
        'tv': int(token_version or 1),
        'iat': agora,
        'exp': agora + timedelta(hours=_expiracao_token_horas()),
    }
    return jwt.encode(payload, _chave_jwt(), algorithm=ALGORITMO_JWT)


def decodificar_token(token: str):
    """Retorna o payload do token ou None se invalido ou expirado."""
    try:
        return jwt.decode(token, _chave_jwt(), algorithms=[ALGORITMO_JWT])
    except jwt.PyJWTError:
        return None


def usuario_autenticado_por_token():
    """Le o header Authorization e devolve o payload do token, se houver."""
    cabecalho = request.headers.get('Authorization', '')
    if not cabecalho.startswith('Bearer '):
        return None
    token = cabecalho[len('Bearer '):].strip()
    return decodificar_token(token)


def requer_autenticacao_api(funcao):
    """Bloqueia a rota se nao vier um Bearer token valido."""
    @wraps(funcao)
    def wrapper(*args, **kwargs):
        payload = usuario_autenticado_por_token()
        if payload is None:
            return jsonify({'erro': 'Nao autenticado'}), 401
        request.usuario_token = payload
        return funcao(*args, **kwargs)
    return wrapper


def criar_blueprint_api_v1(
    servico_autenticacao: ServicoAutenticacao,
    servico_usuario: ServicoUsuario,
    servico_descarte: ServicoDescarte,
    servico_saque: ServicoSaque,
    servico_relatorio: ServicoRelatorio,
    dados,
    servico_ponto,
    geolocalizador,
    servico_agendamento,
    servico_chat,
    servico_despacho,
    servico_base,
) -> Blueprint:
    """Monta o blueprint /api/v1 reaproveitando os services ja existentes."""
    bp = Blueprint('api_v1', __name__, url_prefix='/api/v1')
    estados_finais = {'Reciclado', 'Reutilizado', 'Descartado'}
    servico_excecoes = ServicoExcecoesOperacionais(
        dados,
        servico_descarte=servico_descarte,
        servico_despacho=servico_despacho,
    )
    notificador_externo = DespachanteNotificacoesExternas()

    def _obter_gateway_pagamento():
        ext = current_app.extensions.get('gateway_pagamento')
        return ext if ext is not None else criar_gateway_pagamento_padrao()

    @bp.errorhandler(413)
    def corpo_excedido(_erro):
        return jsonify({'erro': 'O conteúdo enviado excede o limite permitido.'}), 413

    @bp.errorhandler(sqlite3.IntegrityError)
    def conflito_de_dados(_erro):
        return jsonify({'erro': 'Dados inválidos ou já cadastrados.'}), 400

    @bp.after_request
    def proteger_respostas_privadas(response):
        response.headers['Cache-Control'] = 'private, no-store'
        response.headers['X-Content-Type-Options'] = 'nosniff'
        return response

    @bp.before_request
    def validar_entrada():
        if 'pagina' in request.args:
            pagina = request.args.get('pagina', type=int)
            if pagina is None or pagina > 2_147_483_647:
                return jsonify({'erro': 'Página inválida.'}), 400
        if not request.is_json or request.content_length == 0:
            return None
        if request.content_length and request.content_length > 256 * 1024:
            return corpo_excedido(None)
        try:
            corpo = request.get_json(silent=True)
        except RecursionError:
            corpo = None
        if not isinstance(corpo, dict):
            return jsonify({'erro': 'Envie um objeto JSON válido.'}), 400
        textos = {
            'tipo', 'credencial', 'email', 'nome', 'cpf', 'cnpj', 'razao_social',
            'senha', 'senha_atual', 'nova_senha', 'senha_confirmacao', 'confirma_senha',
            'nova_senha_confirmacao', 'refresh_token', 'titular', 'chave_pix',
            'id_cliente', 'foto_id', 'empresa_id', 'metodo', 'justificativa',
        }
        numeros = {
            'valor', 'doacao_valor', 'peso_kg', 'peso_final_kg', 'valor_proposto',
            'valor_base', 'valor_minimo', 'capacidade_kg', 'raio_atendimento_km',
            'piso_reais_por_kg', 'taxa_fixa_reais', 'latitude', 'longitude',
        }
        for campo, valor in corpo.items():
            if valor is None:
                continue
            if campo in textos and (not isinstance(valor, str) or len(valor) > 1024):
                return jsonify({'erro': 'Campo de texto inválido.'}), 400
            if campo in ('ativo', 'ativa', 'lembrar_me', 'homologado_admin') and type(valor) is not bool:
                return jsonify({'erro': 'Informe um valor booleano.'}), 400
            if campo in numeros and valor != '':
                try:
                    numero = float(str(valor).replace(',', '.'))
                except (ValueError, OverflowError):
                    return jsonify({'erro': 'Informe um número válido.'}), 400
                if not math.isfinite(numero) or abs(numero) >= 1e16:
                    return jsonify({'erro': 'Número fora do intervalo permitido.'}), 400
        return None

    @bp.before_request
    def _verificar_usuario_ativo_api():
        payload = usuario_autenticado_por_token()
        if payload is None:
            return None
        row = dados.buscar_usuario(payload.get('sub'))
        if not row or not row['ativo'] or row['tipo'] != payload.get('tipo'):
            return jsonify({'erro': 'Usuario inativo ou nao autenticado'}), 401
        if payload.get('tv') != int(row['token_version'] or 1):
            return jsonify({'erro': 'Sessão revogada. Faça login novamente.'}), 401
        return None

    def _solicitacoes_do_usuario(usuario_id: str, tipo: str):
        solicitacoes = servico_descarte.listar_solicitacoes()
        if tipo == 'administrador':
            return solicitacoes
        if tipo == 'empresa':
            return listar_solicitacoes_visiveis_empresa(
                usuario_id, solicitacoes, dados
            )
        return [s for s in solicitacoes if s.usuario.id == usuario_id]

    def _resumo_solicitacao(solicitacao):
        registro = dados.buscar_solicitacao(solicitacao.id)
        base = (
            dados.buscar_base_operacional(registro['base_operacional_id'])
            if registro and registro['base_operacional_id'] else None
        )
        return {
            'id': solicitacao.id,
            'cidadao': solicitacao.usuario.nome,
            'estado': solicitacao.estado.obter_nome(),
            'peso_kg': round(solicitacao.calcular_peso_total(), 3),
            'data_criacao': solicitacao.data_criacao.isoformat(),
            'ponto_coleta': (
                solicitacao.ponto_coleta.nome
                if solicitacao.ponto_coleta else None
            ),
            'base_operacional': base['nome'] if base else None,
        }

    def _perfil_completo(usuario_id: str, tipo: str):
        usuario = dados.buscar_usuario(usuario_id)
        if usuario is None:
            return None
        perfil = {
            'id': usuario['id'],
            'nome': usuario['nome'],
            'email': usuario['email'],
            'tipo': tipo,
            'data_cadastro': usuario['data_cadastro'],
        }
        if tipo == 'cidadao':
            cidadao = dados.buscar_cidadao(usuario_id)
            perfil['cpf'] = cidadao['cpf'] if cidadao else None
        elif tipo == 'empresa':
            empresa = dados.buscar_empresa(usuario_id)
            perfil['cnpj'] = empresa['cnpj'] if empresa else None
            perfil['razao_social'] = empresa['razao_social'] if empresa else None
        return perfil

    def _dashboard_cidadao(usuario_id: str, solicitacoes):
        saldo = dados.obter_resumo_ledger_cidadao(usuario_id)['saldo_disponivel']
        painel_gamif = ServicoGamificacao(dados, servico_descarte).obter_painel(
            usuario_id
        )
        tier_gamif = painel_gamif['tier']
        total_dispositivos = sum(
            item.quantidade
            for solicitacao in solicitacoes
            for item in solicitacao.itens
        )
        ativas = [
            s for s in solicitacoes
            if s.estado.obter_nome() not in estados_finais | {'Cancelado'}
        ]
        entregas = [
            {
                'id': entrega['id'],
                'valor': float(entrega['valor']),
                'empresa': entrega['empresa'],
                'data': entrega['data'],
                'hora': entrega['hora'],
                'status': entrega['status'],
            }
            for entrega in dados.buscar_entregas_usuario(usuario_id)
        ]
        return {
            'metricas': {
                'saldo': saldo,
                'pontos': painel_gamif['resumo']['saldo_ecopoints'],
                'ecopoints_acumulados': painel_gamif['resumo']['ecopoints_acumulados'],
                'tier': tier_gamif['nome'],
                'multiplicador_tier': tier_gamif['multiplicador'],
                'missoes_prontas': painel_gamif['resumo']['missoes_prontas'],
                'dispositivos': total_dispositivos,
            },
            'missao': {
                'titulo': 'Recicle 15 aparelhos',
                'atual': min(total_dispositivos, 15),
                'meta': 15,
                'recompensa_pontos': 250,
            },
            'proximo_tier': {
                'nome': tier_gamif['proximo_nome'] or '-',
                'meta': tier_gamif['proximo_meta'],
                'progresso_percentual': tier_gamif['progresso_pct'],
            },
            'total_entregas_concluidas': sum(
                1 for entrega in entregas
                if str(entrega['status']).lower() == 'finalizado'
            ),
            'entregas_recentes': entregas[:6],
            'solicitacoes_ativas': [
                _resumo_solicitacao(s)
                for s in sorted(ativas, key=lambda s: s.data_criacao, reverse=True)[:5]
            ],
        }

    def _dashboard_empresa(usuario_id: str, solicitacoes):
        finais = [s for s in solicitacoes if s.estado.obter_nome() in estados_finais]
        recicladas = [s for s in finais if s.estado.obter_nome() == 'Reciclado']
        peso_processado = round(sum(s.calcular_peso_total() for s in finais), 2)
        ativas = [
            s for s in solicitacoes
            if s.estado.obter_nome() not in estados_finais | {'Cancelado'}
        ]
        em_processamento = [
            s for s in solicitacoes
            if s.estado.obter_nome() == 'Em Processamento'
        ]

        categorias = {}
        mapa_categoria = {
            'Celular': 'Celulares',
            'Computador': 'Computadores',
            'Eletrodomestico': 'Eletrodomesticos',
        }
        for solicitacao in finais:
            for item in solicitacao.itens:
                categoria = mapa_categoria.get(
                    type(item.dispositivo).__name__,
                    type(item.dispositivo).__name__,
                )
                categorias[categoria] = round(
                    categorias.get(categoria, 0.0) + item.calcular_peso_total(), 2
                )

        agora = datetime.now()
        meses = []
        ano, mes = agora.year, agora.month
        for _ in range(6):
            peso_mes = sum(
                s.calcular_peso_total()
                for s in finais
                if s.data_criacao.year == ano and s.data_criacao.month == mes
            )
            meses.append({
                'mes': f'{mes:02d}/{str(ano)[2:]}',
                'peso_kg': round(peso_mes, 2),
            })
            mes -= 1
            if mes == 0:
                mes, ano = 12, ano - 1
        meses.reverse()

        comparativo = None
        if meses[-1]['peso_kg'] and meses[-2]['peso_kg']:
            comparativo = round(
                (meses[-1]['peso_kg'] - meses[-2]['peso_kg'])
                / meses[-2]['peso_kg'] * 100,
                1,
            )
        return {
            'metricas': {
                'finalizadas': len(finais),
                'ativas': len(ativas),
                'peso_processado_kg': peso_processado,
                'saldo': round(dados.buscar_saldo_empresa(usuario_id), 2),
                'co2_evitado_kg': ServicoDescarte.calcular_co2_evitado(finais),
                'taxa_reciclagem_percentual': (
                    round(len(recicladas) / len(finais) * 100, 1)
                    if finais else 0.0
                ),
            },
            'comparativo_mensal_percentual': comparativo,
            'meses': meses,
            'categorias': [
                {'nome': nome, 'peso_kg': peso}
                for nome, peso in sorted(categorias.items())
            ],
            'total_em_processamento': len(em_processamento),
            'em_processamento': [
                _resumo_solicitacao(s)
                for s in sorted(
                    em_processamento,
                    key=lambda s: s.data_criacao,
                    reverse=True,
                )[:5]
            ],
        }

    def _dashboard_admin(solicitacoes):
        metricas = servico_descarte.calcular_metricas(solicitacoes)
        ativas = [
            s for s in solicitacoes
            if s.estado.obter_nome() not in estados_finais | {'Cancelado'}
        ]
        return {
            'metricas': {
                'peso_total_kg': round(metricas['peso_total'], 2),
                'solicitacoes': len(solicitacoes),
                'ativas': len(ativas),
                'finalizadas': metricas['total_processadas'],
                'impacto_evitado_kg': round(metricas['impacto_total'], 2),
                'receita': round(dados.buscar_receita_total_ecotech(), 2),
            },
            'solicitacoes_recentes': [
                _resumo_solicitacao(s)
                for s in sorted(
                    solicitacoes,
                    key=lambda s: s.data_criacao,
                    reverse=True,
                )[:10]
            ],
        }

    def _usuario_token_dict():
        payload = request.usuario_token
        return {
            'id': payload['sub'],
            'tipo': payload['tipo'],
            'nome': payload.get('nome', ''),
        }

    def _exigir_cidadao():
        if request.usuario_token['tipo'] != 'cidadao':
            return jsonify({'erro': 'Recurso exclusivo para cidadaos'}), 403
        return None

    def _exigir_empresa():
        if request.usuario_token['tipo'] != 'empresa':
            return jsonify({'erro': 'Recurso exclusivo para empresas'}), 403
        return None

    def _exigir_operador():
        if request.usuario_token['tipo'] not in ('empresa', 'administrador'):
            return jsonify({'erro': 'Recurso exclusivo para operadores'}), 403
        return None

    def _exigir_admin():
        if request.usuario_token['tipo'] != 'administrador':
            return jsonify({'erro': 'Recurso exclusivo para administradores'}), 403
        return None

    def _endereco_operacional(payload):
        campos = {
            chave: str(payload.get(chave, '') or '')
            for chave in (
                'cep', 'logradouro', 'numero', 'complemento', 'bairro',
                'cidade', 'uf', 'referencia',
            )
        }
        endereco, cep = _montar_endereco(campos)
        localizado = geolocalizador.consultar_cep(cep)
        return endereco, localizado['latitude'], localizado['longitude']

    def _base_json(base):
        return {
            'id': base.id,
            'nome': base.nome,
            'endereco': base.endereco,
            'raio_atendimento_km': base.raio_atendimento_km,
            'raio_coleta_domiciliar_km': base.raio_coleta_domiciliar_km,
            'capacidade_kg': base.capacidade_kg,
            'ocupacao_kg': base.ocupacao_atual_kg,
            'capacidade_disponivel_kg': base.capacidade_disponivel_kg,
            'realiza_coleta_domiciliar': base.realiza_coleta_domiciliar,
            'ativa': base.ativa,
            'ponto_coleta_id': base.ponto_coleta_id,
            'categorias_atendidas': sorted(base.categorias_atendidas),
            'disponibilidade': [
                {
                    'dia_semana': j.dia_semana,
                    'inicio': j.inicio.strftime('%H:%M'),
                    'fim': j.fim.strftime('%H:%M'),
                }
                for j in base.disponibilidade
            ],
            'indisponivel_ate': (
                base.indisponivel_ate.isoformat(timespec='seconds')
                if base.indisponivel_ate else None
            ),
        }

    def _aplicar_config_base(empresa_id: str, id_base: str, payload: dict) -> None:
        if 'categorias_atendidas' in payload:
            cats = normalizar_categorias_aceitas(payload.get('categorias_atendidas'))
            servico_base.configurar_categorias(empresa_id, id_base, cats)
        if 'disponibilidade' in payload:
            brutas = normalizar_horario_funcionamento(payload.get('disponibilidade'))
            janelas = [
                JanelaAtendimento(
                    dia_semana=int(j['dia_semana']),
                    inicio=time.fromisoformat(f"{j['inicio']}:00"),
                    fim=time.fromisoformat(f"{j['fim']}:00"),
                )
                for j in brutas
            ]
            servico_base.configurar_disponibilidade(empresa_id, id_base, janelas)
        if 'indisponivel_ate' in payload:
            raw_ind = payload.get('indisponivel_ate')
            ind_dt = (
                datetime.fromisoformat(str(raw_ind))
                if raw_ind and str(raw_ind).strip() else None
            )
            servico_base.definir_indisponibilidade(empresa_id, id_base, ind_dt)

    def _nome_empresa_solicitacao(solicitacao, raw=None):
        raw = raw or dados.buscar_solicitacao(solicitacao.id)
        empresa_id = raw['empresa_responsavel_id'] if raw else None
        if not empresa_id and solicitacao.ponto_coleta:
            ponto = dados.buscar_ponto_coleta(solicitacao.ponto_coleta.id)
            empresa_id = ponto['id_empresa'] if ponto else None
        empresa = dados.buscar_usuario(empresa_id) if empresa_id else None
        return empresa['nome'] if empresa else None

    def _resumo_operacao(solicitacao):
        raw = dados.buscar_solicitacao(solicitacao.id)
        confirmado = raw['peso_confirmado_kg'] if raw else None
        estimado = raw['peso_estimado_kg'] if raw else None
        return {
            **_resumo_solicitacao(solicitacao),
            'empresa': _nome_empresa_solicitacao(solicitacao, raw),
            'tipo_coleta': raw['tipo_coleta'] if raw else None,
            'peso_estimado_kg': estimado,
            'peso_confirmado_kg': confirmado,
            'peso_origem': 'aferido' if confirmado is not None else 'estimado',
            'quantidade_itens': sum(item.quantidade for item in solicitacao.itens),
        }

    def _detalhes_operacao(solicitacao):
        raw = dados.buscar_solicitacao(solicitacao.id)
        itens = [dict(item) for item in dados.buscar_itens_solicitacao(solicitacao.id)]
        dispositivos = {
            item.dispositivo.id: item.dispositivo
            for item in solicitacao.itens
        }
        for item in itens:
            preco = dados.buscar_preco_subcategoria(
                item.get('subcategoria') or 'smartphone_medio'
            )
            dispositivo = dispositivos.get(item['id_dispositivo'])
            valor_base = (
                float(preco['valor_base_funcionando']) if preco
                else dispositivo.calcular_valor_revenda() if dispositivo else 0.0
            )
            valor_sucata = float(preco['valor_minimo_sucata']) if preco else 0.0
            item['precos'] = {
                'funcionando': round(valor_base, 2),
                'defeito_leve': round(valor_base * 0.4, 2),
                'defeito_grave': round(valor_base * 0.15, 2),
                'sucata': round(valor_sucata, 2),
            }
        fotos = [
            {
                **dict(foto),
                'url': f'/api/v1/solicitacoes/{solicitacao.id}/fotos/{foto["id"]}',
            }
            for foto in dados.listar_fotos_solicitacao(solicitacao.id)
        ]
        historico = [
            dict(item) for item in dados.buscar_historico_solicitacao(solicitacao.id)
        ]
        agendamento = dados.buscar_agendamento(solicitacao.id)
        avaliacao = dados.buscar_avaliacao_solicitacao(solicitacao.id)
        base = (
            dados.buscar_base_operacional(raw['base_operacional_id'])
            if raw and raw['base_operacional_id'] else None
        )
        responsavel_peso = (
            dados.buscar_usuario(raw['peso_confirmado_por'])
            if raw and raw['peso_confirmado_por'] else None
        )
        estimado = float(raw['peso_estimado_kg'] or 0)
        confirmado = raw['peso_confirmado_kg']
        diferenca = None
        if confirmado is not None and estimado > 0:
            diferenca = round((float(confirmado) - estimado) / estimado * 100, 1)
        ocorrencias = servico_excecoes.listar_ocorrencias(solicitacao.id)
        historico_pesagem = [
            {
                **dict(item),
                'divergencia_relevante': bool(item['divergencia_relevante']),
                'foto_url': (
                    f'/api/v1/solicitacoes/{solicitacao.id}/fotos/{item["foto_id"]}'
                    if item['foto_id'] else None
                ),
            }
            for item in dados.listar_historico_pesagem(solicitacao.id)
        ]
        status_peso = str(raw['status_peso'] or 'estimado')
        estado_nome = solicitacao.estado.obter_nome()
        usuario_atual = getattr(request, 'usuario_token', None) or {}
        tipo_atual = usuario_atual.get('tipo')
        uid_atual = usuario_atual.get('sub')
        pode_responder_peso = (
            tipo_atual == 'cidadao'
            and solicitacao.usuario.id == uid_atual
            and confirmado is not None
            and status_peso == 'pendente_aprovacao'
        )
        tem_empresa = bool(
            raw['empresa_responsavel_id'] or solicitacao.ponto_coleta is not None
        )
        pode_gerar_qr = (
            tipo_atual == 'cidadao'
            and solicitacao.usuario.id == uid_atual
            and estado_nome == 'Solicitado'
            and tem_empresa
        )
        pode_confirmar_entrega_qr = (
            tipo_atual == 'empresa'
            and estado_nome == 'Solicitado'
            and usuario_pode_operar_solicitacao(_usuario_token_dict(), solicitacao, dados)
        )
        emp_mtr_id = raw['empresa_responsavel_id']
        if not emp_mtr_id and raw['id_ponto_coleta']:
            p_mtr = dados.buscar_ponto_coleta(raw['id_ponto_coleta'])
            emp_mtr_id = p_mtr['id_empresa'] if p_mtr else None
        pront_mtr = dados.avaliar_prontidao_mtr(emp_mtr_id) if emp_mtr_id else None
        plano_mtr = dados.buscar_plano_empresa(emp_mtr_id) if emp_mtr_id else 'free'
        mtr_disponivel = (
            estado_nome in estados_finais
            and (tipo_atual == 'administrador' or plano_mtr in ('professional', 'enterprise'))
        )
        pode_registrar_sinir = (
            mtr_disponivel
            and tipo_atual in ('empresa', 'administrador')
        )
        pode_cancelar = (
            (tipo_atual == 'cidadao' and solicitacao.usuario.id == uid_atual
             and estado_nome in ('Solicitado', 'Buscando Empresa'))
            or (tipo_atual == 'administrador'
                and estado_nome not in estados_finais | {'Cancelado'})
        )
        pode_desistir = (
            tipo_atual == 'empresa'
            and estado_nome == 'Solicitado'
            and usuario_pode_operar_solicitacao(_usuario_token_dict(), solicitacao, dados)
        )
        pode_noshow = (
            estado_nome == 'Solicitado'
            and (
                (tipo_atual == 'cidadao' and solicitacao.usuario.id == uid_atual)
                or (tipo_atual in ('empresa', 'administrador')
                    and usuario_pode_operar_solicitacao(_usuario_token_dict(), solicitacao, dados))
            )
        )
        return {
            **_resumo_operacao(solicitacao),
            'endereco_coleta': raw['endereco_coleta'],
            'nome_contato': raw['nome_contato'],
            'data_agendamento': raw['data_agendamento'],
            'metodo_tratamento': raw['metodo_tratamento'],
            'peso_informado_cidadao': bool(raw['peso_informado_cidadao']),
            'peso_confirmado_em': raw['peso_confirmado_em'],
            'peso_confirmado_por': (
                responsavel_peso['nome'] if responsavel_peso else None
            ),
            'diferenca_peso_percentual': diferenca,
            'diferenca_peso_relevante': (
                diferenca is not None and abs(diferenca) >= 20
            ),
            'status_peso': status_peso,
            'peso_prazo_aprovacao_em': raw['peso_prazo_aprovacao_em'],
            'peso_contestacao_motivo': raw['peso_contestacao_motivo'],
            'peso_resolucao_justificativa': raw['peso_resolucao_justificativa'],
            'historico_pesagem': historico_pesagem,
            'aguardando_aprovacao_peso': dados.tem_pesagem_divergente_pendente(
                solicitacao.id
            ),
            'confirmado_cidadao': bool(raw['confirmado_cidadao']),
            'confirmado_empresa': bool(raw['confirmado_empresa']),
            'foto_entrega_url': (
                f'/api/v1/solicitacoes/{solicitacao.id}/fotos/{raw["foto_entrega_id"]}'
                if raw['foto_entrega_id'] else None
            ),
            'alerta_subfaturamento': bool(raw['alerta_subfaturamento']),
            'motivo_subfaturamento': raw['motivo_subfaturamento'],
            'avaliacao_empresa': dados.buscar_avaliacao_empresa_solicitacao(
                solicitacao.id
            ),
            'pode_avaliar_empresa': bool(
                solicitacao.estado.obter_nome() in estados_finais
                and (
                    raw['empresa_responsavel_id']
                    or (
                        raw['id_ponto_coleta']
                        and dados.buscar_ponto_coleta(raw['id_ponto_coleta'])
                    )
                )
                and dados.buscar_avaliacao_empresa_solicitacao(solicitacao.id)
                is None
            ),
            'valor_proposta_aceita_reais': (
                round(int(raw['valor_proposta_aceita_centavos']) / 100.0, 2)
                if raw['valor_proposta_aceita_centavos'] is not None else None
            ),
            'taxa_fixa_snapshot_reais': (
                round(int(raw['taxa_fixa_snapshot_centavos']) / 100.0, 2)
                if raw['taxa_fixa_snapshot_centavos'] is not None else None
            ),
            'mtr_status': raw['mtr_status'] or 'pendente',
            'mtr_protocolo_sinir': raw['mtr_protocolo_sinir'],
            'mtr_pronto': bool(pront_mtr['pronto']) if pront_mtr else False,
            'mtr_licenca_vencida': bool(pront_mtr['licenca_vencida']) if pront_mtr else False,
            'mtr_pendencias': pront_mtr['pendencias'] if pront_mtr else [],
            'mtr_disponivel': mtr_disponivel,
            'concluida_em': raw['concluida_em'],
            'motivo_cancelamento': raw['motivo_cancelamento'],
            'redespachos_count': int(raw['redespachos_count'] or 0),
            'noshow_count': int(raw['noshow_count'] or 0),
            'ultimo_noshow_em': raw['ultimo_noshow_em'],
            'ultimo_noshow_motivo': raw['ultimo_noshow_motivo'],
            'base': _base_json(servico_base.buscar(raw['base_operacional_id']))
            if base else None,
            'atribuida_em': raw['atribuida_em'],
            'itens': itens,
            'fotos': fotos,
            'historico': historico,
            'ocorrencias': ocorrencias,
            'agendamento': dict(agendamento) if agendamento else None,
            'avaliacao': dict(avaliacao) if avaliacao else None,
            'acoes': {
                'pode_avancar': solicitacao.estado.pode_avancar(),
                'exige_peso': (
                    estado_nome == 'Solicitado'
                    and confirmado is None
                ),
                'exige_avaliacao': (
                    estado_nome == 'Em Processamento'
                ),
                'pode_cancelar': pode_cancelar,
                'pode_desistir': pode_desistir,
                'pode_registrar_noshow': pode_noshow,
                'pode_responder_peso': pode_responder_peso,
                'em_disputa_peso': status_peso == 'em_disputa',
                'pode_gerar_qr': pode_gerar_qr,
                'pode_confirmar_entrega_qr': pode_confirmar_entrega_qr,
                'pode_baixar_mtr': mtr_disponivel,
                'pode_registrar_sinir': pode_registrar_sinir,
                'agenda': estado_nome not in estados_finais | {'Cancelado'},
                'chat': estado_nome not in {'Buscando Empresa', 'Cancelado'},
            },
        }

    def _buscar_operacao_autorizada(solicitacao_id):
        solicitacao = servico_descarte.obter_solicitacao(solicitacao_id)
        if solicitacao is None:
            return None, (jsonify({'erro': 'Operacao nao encontrada'}), 404)
        usuario = _usuario_token_dict()
        if not usuario_pode_operar_solicitacao(usuario, solicitacao, dados):
            return None, (jsonify({'erro': 'Acesso nao autorizado a operacao'}), 403)
        return solicitacao, None

    def _buscar_solicitacao_visivel(solicitacao_id):
        solicitacao = servico_descarte.obter_solicitacao(solicitacao_id)
        if solicitacao is None:
            return None, (jsonify({'erro': 'Solicitacao nao encontrada'}), 404)
        if not usuario_pode_visualizar_solicitacao(
            _usuario_token_dict(), solicitacao, dados
        ):
            return None, (jsonify({'erro': 'Acesso nao autorizado'}), 403)
        return solicitacao, None

    def _agenda_json(solicitacao, agenda=None):
        agenda = agenda or dados.buscar_agendamento(solicitacao.id)
        historico = [
            dict(item)
            for item in dados.buscar_historico_agendamento(solicitacao.id)
        ]
        usuario_id = request.usuario_token['sub']
        usuario_tipo = request.usuario_token['tipo']
        proposta_por = agenda['proposta_por'] if agenda else None
        autor = dados.buscar_usuario(proposta_por) if proposta_por else None
        return {
            'solicitacao': _resumo_operacao(solicitacao),
            'agenda': dict(agenda) if agenda else None,
            'proposta_autor': {
                'id': autor['id'], 'nome': autor['nome'], 'tipo': autor['tipo'],
            } if autor else None,
            'historico': historico,
            'acoes': {
                'pode_propor': bool(
                    agenda and agenda['status'] != 'AGENDADO'
                    and usuario_tipo != 'administrador'
                ),
                'pode_aceitar': bool(
                    agenda and agenda['status'] != 'AGENDADO'
                    and (
                        (
                            agenda['status'] == 'PROPOSTA_PENDENTE'
                            and proposta_por != usuario_id
                        )
                        or (
                            agenda['status'] == 'AGUARDANDO_AGENDAMENTO'
                            and usuario_tipo == 'empresa'
                        )
                    )
                ),
                'pode_rejeitar': bool(
                    agenda and agenda['status'] == 'PROPOSTA_PENDENTE'
                    and proposta_por != usuario_id
                    and usuario_tipo != 'administrador'
                ),
            },
        }

    def _evento_chat_texto(tipo, payload):
        textos = {
            'SISTEMA': 'Atualizacao do sistema',
            'PROPOSTA_HORARIO': 'Novo horario proposto para a coleta',
            'HORARIO_ACEITO': 'Horario da coleta confirmado',
            'HORARIO_RECUSADO': 'Proposta de horario recusada',
            'COLETA_CONFIRMADA': 'Coleta confirmada',
        }
        texto = textos.get(tipo, 'Atualizacao da coleta')
        inicio = payload.get('inicio') if isinstance(payload, dict) else None
        return f'{texto}: {inicio}' if inicio else texto

    def _mensagem_json(row, usuario_id):
        item = dict(row)
        try:
            payload = json.loads(item.get('payload') or '{}')
        except (TypeError, json.JSONDecodeError):
            payload = {}
        tipo = item.get('tipo') or 'MENSAGEM'
        return {
            'id': item['id'],
            'tipo': tipo,
            'texto': item.get('texto') or _evento_chat_texto(tipo, payload),
            'payload': payload,
            'criado_em': item['criado_em'],
            'lida_em': item.get('lida_em'),
            'propria': item.get('remetente_id') == usuario_id,
            'remetente': {
                'id': item.get('remetente_id'),
                'nome': item.get('remetente_nome') or 'EcoTech',
                'tipo': item.get('remetente_tipo') or 'sistema',
            },
        }

    def _destino_notificacao(notificacao, tipo):
        chave = notificacao['chave_idempotencia'] or ''
        usuario_tipo = request.usuario_token['tipo']
        if chave.startswith('oferta:'):
            return '/empresa/oportunidades'
        if chave.startswith('agenda:'):
            solicitacao_id = chave.split(':', 2)[1]
            return f'/solicitacoes/{solicitacao_id}/agenda'
        if chave.startswith('coleta:') or chave.startswith('estado:') or chave.startswith('mtr:'):
            solicitacao_id = chave.split(':', 2)[1]
            prefixo = '/empresa/operacoes' if usuario_tipo == 'empresa' else '/solicitacoes'
            return f'{prefixo}/{solicitacao_id}'
        if chave.startswith('ponto_entrega:'):
            solicitacao_id = chave.split(':', 1)[1]
            return f'/empresa/operacoes/{solicitacao_id}'
        if chave.startswith('solicitacao:'):
            solicitacao_id = chave.split(':', 2)[1]
            return f'/solicitacoes/{solicitacao_id}'
        if chave.startswith('override:'):
            solicitacao_id = chave.split(':', 2)[1]
            return f'/empresa/operacoes/{solicitacao_id}'
        if chave.startswith('chat:'):
            mensagem_id = chave.split(':', 1)[1]
            row = dados.buscar_solicitacao_mensagem(mensagem_id)
            if row:
                return f'/conversas/{row["solicitacao_id"]}'
        destinos = {
            'mensagem': '/conversas',
            'oportunidade': '/empresa/oportunidades',
            'pagamento': '/carteira',
            'agenda': '/conversas',
            'mtr': '/empresa/operacoes',
        }
        return destinos.get(tipo, '/notificacoes')

    def _notificacao_json(row):
        item = dict(row)
        mensagem = item['mensagem']
        normalizada = mensagem.lower()
        chave = item.get('chave_idempotencia') or ''
        if chave.startswith('oferta:') or 'oportunidade' in normalizada:
            tipo = 'oportunidade'
        elif chave.startswith('chat:') or 'mensagem' in normalizada:
            tipo = 'mensagem'
        elif chave.startswith('agenda:') or any(
            termo in normalizada for termo in ('horario', 'horário', 'proposta')
        ):
            tipo = 'agenda'
        elif chave.startswith('mtr:') or 'mtr' in normalizada:
            tipo = 'mtr'
        elif chave.startswith('override:'):
            tipo = 'estado'
        elif any(
            termo in normalizada
            for termo in ('credito', 'crédito', 'pagamento', 'saque', 'r$')
        ):
            tipo = 'pagamento'
        elif any(
            termo in normalizada for termo in ('estado', 'atualizada', 'processamento')
        ):
            tipo = 'estado'
        else:
            tipo = 'coleta'
        return {
            'id': item['id'],
            'titulo': mensagem[:70] + ('...' if len(mensagem) > 70 else ''),
            'mensagem': mensagem,
            'tipo': tipo,
            'criada_em': item['timestamp'],
            'lida': bool(item.get('lida_em')),
            'lida_em': item.get('lida_em'),
            'destino': _destino_notificacao(item, tipo),
        }

    def _carteira_json(usuario_id):
        cidadao = dados.buscar_cidadao(usuario_id)
        usuario = dados.buscar_usuario(usuario_id)
        pontos = int(cidadao['pontos'] or 0) if cidadao else 0
        saques = [dict(item) for item in servico_saque.listar_saques(usuario_id)]
        total_doado = dados.buscar_total_doado_usuario(usuario_id)
        ledger = dados.obter_resumo_ledger_cidadao(usuario_id)
        saldo = ledger['saldo_disponivel']
        extrato = dados.listar_extrato_carteira_cidadao(usuario_id)
        def data_hora_iso(item):
            if item.get('criado_em'):
                return item['criado_em']
            try:
                return datetime.strptime(
                    f'{item["data"]} {item["hora"]}', '%d %b %Y %H:%M'
                ).isoformat()
            except (TypeError, ValueError):
                return f'{item["data"]} {item["hora"]}'.strip()

        ecopoints_disponiveis, _, _ = dados.saldos_ecopoints(usuario_id)
        return {
            'saldo': saldo,
            'saldo_disponivel': saldo,
            'saldo_pendente': ledger['saldo_pendente'],
            'saldo_reservado': ledger['saldo_reservado'],
            'total_doado': total_doado,
            'doacoes': dados.listar_doacoes_usuario(usuario_id, limite=20),
            'pontos': pontos,
            'ecopoints': ecopoints_disponiveis,
            'conversao': {
                'pontos_por_real': int(
                    round(1 / servico_saque.TAXA_REAIS_POR_PONTO)
                ),
                'reais_por_ponto': servico_saque.TAXA_REAIS_POR_PONTO,
            },
            'metodos': [
                {'id': 'Pix', 'nome': 'Pix'},
                {'id': 'Transferencia', 'nome': 'Transferencia bancaria'},
            ],
            'titular': {
                'nome': usuario['nome'] if usuario else '',
                'cpf': cidadao['cpf'] if cidadao else '',
                'email': usuario['email'] if usuario else '',
            },
            'extrato_pendente': extrato['extrato_pendente'],
            'extrato_disponivel': extrato['extrato_disponivel'],
            'saques': [
                {
                    'id': item['id'],
                    'valor': float(item['valor']),
                    'metodo': item['metodo'],
                    'data': item['data'],
                    'hora': item['hora'],
                    'data_hora': data_hora_iso(item),
                    'status': item['status'],
                    'titular': item.get('titular') or '',
                    'chave_pix': item.get('chave_pix') or '',
                    'comprovante_protocolo': item.get('comprovante_protocolo'),
                    'motivo_rejeicao': item.get('motivo_rejeicao'),
                }
                for item in saques
            ],
        }

    def _periodo_relatorio():
        inicio_texto = str(request.args.get('data_inicio', '')).strip()
        fim_texto = str(request.args.get('data_fim', '')).strip()
        try:
            inicio = (
                datetime.strptime(inicio_texto, '%Y-%m-%d')
                if inicio_texto else None
            )
            fim = (
                datetime.strptime(fim_texto, '%Y-%m-%d').replace(
                    hour=23, minute=59, second=59, microsecond=999999
                )
                if fim_texto else None
            )
        except ValueError as exc:
            raise ValueError('Use datas validas no formato AAAA-MM-DD') from exc
        if inicio and fim and inicio > fim:
            raise ValueError('A data inicial deve ser anterior a data final')
        return inicio_texto, fim_texto, inicio, fim

    def _dados_relatorio():
        usuario = _usuario_token_dict()
        if usuario['tipo'] not in ('empresa', 'administrador'):
            raise PermissionError(
                'Relatorios estao disponiveis para empresas e administradores'
            )
        inicio_texto, fim_texto, inicio, fim = _periodo_relatorio()
        solicitacoes = _solicitacoes_do_usuario(usuario['id'], usuario['tipo'])
        concluidas_map = {}
        if solicitacoes:
            placeholders = ','.join('?' for _ in solicitacoes)
            for r_c in dados.conn.execute(
                f"SELECT id, concluida_em FROM solicitacao_descarte WHERE id IN ({placeholders})",
                [s.id for s in solicitacoes],
            ).fetchall():
                if r_c['concluida_em']:
                    try:
                        concluidas_map[r_c['id']] = datetime.fromisoformat(
                            str(r_c['concluida_em'])[:19]
                        )
                    except ValueError:
                        pass
        for s_item in solicitacoes:
            s_item._data_referencia_relatorio = (
                concluidas_map.get(s_item.id) or s_item.data_criacao
            )
        titulo = (
            'Relatorio Geral do Sistema'
            if usuario['tipo'] == 'administrador'
            else f'Relatorio de {usuario["nome"]}'
        )
        relatorio = servico_relatorio.gerar_relatorio_periodo(
            titulo, solicitacoes, data_inicio=inicio, data_fim=fim
        )
        metricas = relatorio.gerar_relatorio()
        filtradas = [
            item for item in solicitacoes
            if (inicio is None or item._data_referencia_relatorio >= inicio)
            and (fim is None or item._data_referencia_relatorio <= fim)
        ]
        finalizadas = [
            item for item in filtradas
            if item.estado.obter_nome() in estados_finais
        ]
        plano = (
            dados.buscar_plano_empresa(usuario['id'])
            if usuario['tipo'] == 'empresa' else None
        )
        pode_exportar = usuario['tipo'] == 'administrador' or plano in (
            'professional', 'enterprise'
        )
        return {
            'usuario': usuario,
            'periodo': {
                'data_inicio': inicio_texto or None,
                'data_fim': fim_texto or None,
            },
            'metricas': metricas,
            'finalizadas': finalizadas,
            'plano': plano,
            'pode_exportar': pode_exportar,
        }

    def _mascarar_email(email):
        usuario, separador, dominio = str(email or '').partition('@')
        if not separador:
            return '-'
        visivel = usuario[:2] if len(usuario) > 1 else usuario[:1]
        return f'{visivel}***@{dominio}'

    def _mascarar_documento(documento, tipo):
        digitos = ''.join(c for c in str(documento or '') if c.isdigit())
        if tipo == 'cidadao' and len(digitos) == 11:
            return f'***.***.***-{digitos[-2:]}'
        if tipo == 'empresa' and len(digitos) == 14:
            return f'**.***.***/****-{digitos[-2:]}'
        return '-'

    def _usuario_admin_json(item, tipo):
        documento = item.get('cpf') if tipo == 'cidadao' else item.get('cnpj')
        return {
            'id': item['id'],
            'nome': item['nome'],
            'email': _mascarar_email(item.get('email')),
            'documento': _mascarar_documento(documento, tipo),
            'tipo': tipo,
            'ativo': bool(item.get('ativo')),
            'data_cadastro': item.get('data_cadastro'),
            'pontos': int(item.get('pontos') or 0) if tipo == 'cidadao' else None,
            'descartado_mes_kg': (
                float(item.get('descartado_mes') or 0)
                if tipo == 'empresa' else None
            ),
            'plano': item.get('plano') if tipo == 'empresa' else None,
        }

    def _empresa_id_solicitacao(solicitacao_id):
        raw = dados.buscar_solicitacao(solicitacao_id)
        if not raw:
            return None
        empresa_id = raw['empresa_responsavel_id']
        if not empresa_id and raw['id_ponto_coleta']:
            ponto = dados.buscar_ponto_coleta(raw['id_ponto_coleta'])
            empresa_id = ponto['id_empresa'] if ponto else None
        return empresa_id

    def _valores_override(solicitacao_id, estado_produto=None):
        avaliacao = dados.buscar_avaliacao_solicitacao(solicitacao_id)
        if not avaliacao:
            raise LookupError('Avaliacao nao encontrada')
        estado = estado_produto or avaliacao['estado_produto'] or 'funcionando'
        valor_base = 0.0
        valor_minimo = 0.0
        valor_recalculado = 0.0
        for item in dados.buscar_itens_solicitacao(solicitacao_id):
            preco = dados.buscar_preco_subcategoria(
                item['subcategoria'] or 'smartphone_medio'
            )
            if not preco:
                continue
            quantidade = int(item['quantidade'] or 1)
            base = float(preco['valor_base_funcionando'])
            minimo = float(preco['valor_minimo_sucata'])
            valor_base += base * quantidade
            valor_minimo += minimo * quantidade
            valor_recalculado += (
                ServicoDescarte.calcular_valor_avaliado(estado, base, minimo)
                * quantidade
            )
        return {
            'valor_base': round(valor_base, 2),
            'valor_minimo': round(valor_minimo, 2),
            'limite_override': round(valor_base * 1.5, 2),
            'valor_recalculado': round(valor_recalculado, 2),
        }

    def _registrar_avaliacao(solicitacao, payload):
        metodo_chave = str(payload.get('metodo', '')).strip().lower()
        metodos = {
            'reciclagem': MetodoTratamentoFactory.criar_reciclagem,
            'reuso': MetodoTratamentoFactory.criar_reuso,
            'descarte': MetodoTratamentoFactory.criar_descarte_controlado,
            'descarte_controlado': MetodoTratamentoFactory.criar_descarte_controlado,
        }
        if metodo_chave not in metodos:
            raise ValueError('Informe um metodo de tratamento valido')
        estado_chave = str(payload.get('estado_produto', '')).strip().lower()
        try:
            estado_produto = EstadoProduto(estado_chave)
        except ValueError as exc:
            raise ValueError('Informe o estado de conservacao do produto') from exc

        valor_informado = payload.get('valor_proposto')
        valor_proposto = None
        if valor_informado not in (None, ''):
            valor_proposto = float(str(valor_informado).replace(',', '.'))
            if valor_proposto < 0:
                raise ValueError('O valor proposto nao pode ser negativo')
        justificativa = str(payload.get('justificativa', '')).strip()

        valor_total = 0.0
        status_override = 'nenhum'
        prioridade_status = {'nenhum': 0, 'aprovado': 1, 'pendente_doc': 2, 'invalido': 3}
        for item in solicitacao.itens:
            preco = dados.buscar_preco_subcategoria(
                item.dispositivo.subcategoria or 'smartphone_medio'
            )
            if preco:
                valor_base = float(preco['valor_base_funcionando'])
                valor_sucata = float(preco['valor_minimo_sucata'])
            else:
                valor_base = item.dispositivo.calcular_valor_revenda()
                valor_sucata = 0.0
            if valor_proposto is None:
                valor_item = item.dispositivo.calcular_valor_avaliado(
                    estado_produto, valor_base, valor_sucata
                )
                status_item = 'nenhum'
            else:
                resultado = ServicoDescarte.validar_override(
                    valor_proposto, valor_base, valor_sucata
                )
                valor_item = resultado['valor_aplicado']
                status_item = resultado['status']
            valor_total += valor_item * item.quantidade
            if prioridade_status[status_item] > prioridade_status[status_override]:
                status_override = status_item

        if status_override in ('pendente_doc', 'invalido') and not justificativa:
            raise ValueError('Informe a justificativa para o valor proposto')
        servico_descarte.definir_metodo_tratamento(
            solicitacao, metodos[metodo_chave]()
        )
        dados.atualizar_avaliacao_solicitacao(
            solicitacao.id, estado_chave, round(valor_total, 2),
            justificativa, status_override,
        )

    def _finalizar_solicitacao_atomica(solicitacao, operador, estado_anterior):
        novo_estado = solicitacao.estado.obter_nome()
        estado_db = novo_estado.upper().replace(' ', '_')
        mensagem_historico = f'Operacao avancou de {estado_anterior} para {novo_estado}'

        is_cidadao = 'cidad' in solicitacao.usuario.obter_tipo().lower()
        empresa_id = _empresa_id_solicitacao(solicitacao.id)
        if not empresa_id and operador['tipo'] == 'empresa':
            empresa_id = operador['id']
        empresa_row = dados.buscar_usuario(empresa_id) if empresa_id else None
        nome_empresa = empresa_row['nome'] if empresa_row else 'EcoTech'
        plano = dados.buscar_plano_empresa(empresa_id) if empresa_id else 'free'
        taxa = ServicoDescarte.TAXAS_ECOTECH.get(plano, 0.08)

        credito = 0.0
        pontos = 0
        bonus = 0
        valor_empresa = 0.0
        valor_ecotech = 0.0
        if is_cidadao:
            avaliacao = dados.buscar_avaliacao_solicitacao(solicitacao.id)
            valor_total = (
                float(avaliacao['valor_proposto'])
                if avaliacao and avaliacao['valor_proposto'] is not None
                else sum(
                    item.dispositivo.calcular_valor_revenda() * item.quantidade
                    for item in solicitacao.itens
                )
            )
            credito = round(valor_total * 0.1, 2)
            pontos = int(credito / servico_saque.TAXA_REAIS_POR_PONTO) if credito > 0 else 0
            if empresa_id:
                valor_empresa = round(valor_total * (1 - 0.10 - taxa), 2)
                if plano == 'enterprise':
                    bonus = int(solicitacao.calcular_peso_total() * 10 * 0.5)
            valor_ecotech = round(valor_total * taxa, 2)

        entrega_criada = dados.registrar_finalizacao_atomica(
            id_sol=solicitacao.id,
            estado_db=estado_db,
            id_usuario_cidadao=solicitacao.usuario.id if is_cidadao else None,
            credito=credito,
            nome_empresa=nome_empresa,
            pontos_credito=pontos,
            empresa_id=empresa_id,
            valor_empresa=valor_empresa,
            valor_ecotech=valor_ecotech,
            bonus_pontos=bonus,
            mensagem_historico=mensagem_historico,
            valor_avaliado=valor_total if is_cidadao else 0,
            peso_kg=solicitacao.calcular_peso_total(),
        )
        if entrega_criada and is_cidadao and (pontos + bonus) > 0:
            solicitacao.usuario.adicionar_pontos(pontos + bonus)
        if entrega_criada and is_cidadao and empresa_id and valor_total > 0:
            dados.avaliar_subfaturamento_e_penalizar(
                solicitacao_id=solicitacao.id,
                empresa_id=empresa_id,
                valor_final_reais=valor_total,
            )
        status_mtr_fin = (
            dados.avaliar_prontidao_mtr(empresa_id)['status']
            if empresa_id else 'rascunho'
        )
        dados.marcar_concluida_em(solicitacao.id, mtr_status=status_mtr_fin)
        return empresa_id, plano

    def _foto_recebimento():
        arquivos = request.files.getlist('foto') + request.files.getlist('fotos')
        if len(arquivos) > 1:
            raise ValueError('Envie apenas uma foto por aferição.')
        return ler_foto_validada(arquivos[0]) if arquivos else None

    def _validar_fotos(arquivos):
        fotos = []
        validos = [a for a in arquivos if a and a.filename]
        if len(validos) > MAX_FOTOS_POR_SOLICITACAO:
            raise ValueError(
                f'Envie no maximo {MAX_FOTOS_POR_SOLICITACAO} fotos por solicitacao'
            )
        for arquivo in validos:
            fotos.append(ler_foto_validada(arquivo))
        return fotos

    def _montar_endereco(formulario):
        obrigatorios = ('cep', 'logradouro', 'numero', 'bairro', 'cidade', 'uf')
        ausentes = [campo for campo in obrigatorios if not formulario.get(campo, '').strip()]
        if ausentes:
            raise ValueError('Preencha todos os campos obrigatorios do endereco')
        cep = ''.join(c for c in formulario['cep'] if c.isdigit())
        if len(cep) != 8:
            raise ValueError('Informe um CEP valido com 8 digitos')
        endereco = f'{formulario["logradouro"].strip()}, {formulario["numero"].strip()}'
        complemento = formulario.get('complemento', '').strip()
        if complemento:
            endereco += f', {complemento}'
        endereco += (
            f' - {formulario["bairro"].strip()}, {formulario["cidade"].strip()}'
            f' - {formulario["uf"].strip().upper()}, CEP {cep[:5]}-{cep[5:]}'
        )
        referencia = formulario.get('referencia', '').strip()
        if referencia:
            endereco += f'. Referencia: {referencia}'
        return endereco, cep

    def _resposta_autenticada(usuario, lembrar_me: bool = False):
        dados_sessao = servico_autenticacao.criar_dados_sessao(usuario)
        versao = dados.obter_token_version(dados_sessao['user_id'])
        token = gerar_token(
            dados_sessao['user_id'],
            dados_sessao['user_nome'],
            dados_sessao['user_tipo'],
            token_version=versao,
        )
        resposta = {
            'access_token': token,
            'token_type': 'Bearer',
            'expires_in': _expiracao_token_horas() * 3600,
            'lembrar_me': bool(lembrar_me),
            'usuario': {
                'id': dados_sessao['user_id'],
                'nome': dados_sessao['user_nome'],
                'tipo': dados_sessao['user_tipo'],
            },
        }
        if lembrar_me:
            rt = dados.criar_refresh_token(dados_sessao['user_id'])
            resposta['refresh_token'] = rt['refresh_token']
            resposta['refresh_expires_in'] = dados.REFRESH_TOKEN_DIAS * 86400
        return jsonify(resposta)

    @bp.route('/auth/login', methods=['POST'])
    def login_api():
        corpo = request.get_json(silent=True) or {}
        tipo = (corpo.get('tipo') or '').strip()
        credencial = (corpo.get('credencial') or '').strip()
        senha = corpo.get('senha') or ''
        lembrar_me = bool(corpo.get('lembrar_me', False))

        if tipo in ('cidadao', 'empresa'):
            credencial = (
                credencial.replace('.', '').replace('-', '')
                .replace('/', '').replace(' ', '')
            )
            if tipo == 'empresa':
                credencial = credencial.upper()

        ip = request.remote_addr or 'local'
        chave_rl = f'login:{ip}:{tipo}:{credencial.lower()}'
        if not dados.consumir_tentativa_rate_limit(chave_rl, limite=5, janela_segundos=300):
            return jsonify({
                'erro': 'Muitas tentativas de login. Aguarde alguns minutos e tente novamente.'
            }), 429

        usuario = servico_autenticacao.autenticar(tipo, credencial, senha)
        if usuario is None:
            return jsonify({'erro': 'Credencial ou senha inválidos'}), 401

        dados.limpar_tentativas_rate_limit(chave_rl)
        return _resposta_autenticada(usuario, lembrar_me=lembrar_me)

    @bp.route('/auth/refresh', methods=['POST'])
    def refresh_token_api():
        corpo = request.get_json(silent=True) or {}
        refresh_raw = str(corpo.get('refresh_token') or '').strip()
        try:
            rot = dados.rotacionar_refresh_token(refresh_raw)
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 401
        token = gerar_token(
            rot['usuario_id'],
            rot['nome'],
            rot['tipo'],
            token_version=rot['token_version'],
        )
        return jsonify({
            'access_token': token,
            'refresh_token': rot['refresh_token'],
            'token_type': 'Bearer',
            'expires_in': _expiracao_token_horas() * 3600,
            'refresh_expires_in': dados.REFRESH_TOKEN_DIAS * 86400,
            'lembrar_me': True,
            'usuario': {
                'id': rot['usuario_id'],
                'nome': rot['nome'],
                'tipo': rot['tipo'],
            },
        })

    @bp.route('/auth/logout', methods=['POST'])
    def logout_api():
        corpo = request.get_json(silent=True) or {}
        refresh_raw = str(corpo.get('refresh_token') or '').strip()
        if refresh_raw:
            dados.revogar_refresh_token(refresh_raw)
        payload = usuario_autenticado_por_token()
        if payload and payload.get('sub'):
            dados.revogar_sessoes_usuario(payload['sub'])
        return jsonify({'ok': True})

    @bp.route('/auth/esqueci-senha', methods=['POST'])
    def esqueci_senha_api():
        corpo = request.get_json(silent=True) or {}
        email = str(corpo.get('email') or '').strip().lower()
        if not email or '@' not in email:
            return jsonify({'erro': 'Informe um e-mail válido'}), 400
        ip = request.remote_addr or 'local'
        chave_rl = f'reset:{ip}:{email}'
        if not dados.consumir_tentativa_rate_limit(chave_rl, limite=5, janela_segundos=600):
            return jsonify({
                'erro': 'Muitas solicitações de recuperação. Tente novamente em alguns minutos.'
            }), 429
        emitido = dados.criar_token_reset_senha(email)
        if emitido:
            enviado_smtp = notificador_externo.notificar_recuperacao_senha(
                email, emitido['token']
            )
            em_producao = current_app.config.get(
                'ECOTECH_ENV', 'development'
            ) in ('production', 'producao', 'prod')
            if not enviado_smtp and not em_producao:
                current_app.logger.warning(
                    '[DEV] Código de recuperação (6 dígitos) para %s: %s',
                    email,
                    emitido['token'],
                )
        resposta = {
            'ok': True,
            'mensagem': (
                'Se o e-mail estiver cadastrado, enviaremos as instruções '
                'para redefinição de senha.'
            ),
        }
        em_dev = current_app.config.get('ECOTECH_ENV', 'development') not in (
            'production', 'producao', 'prod',
        )
        if emitido and (current_app.testing or current_app.debug or em_dev):
            resposta['reset_token_dev'] = emitido['token']
            resposta['expira_em'] = emitido['expira_em']
        return jsonify(resposta)

    @bp.route('/auth/redefinir-senha', methods=['POST'])
    def redefinir_senha_api():
        corpo = request.get_json(silent=True) or {}
        token = str(corpo.get('token') or corpo.get('codigo') or '').strip()
        nova_senha = str(corpo.get('nova_senha') or '')
        confirmacao = str(
            corpo.get('nova_senha_confirmacao')
            or corpo.get('confirma_senha')
            or ''
        )
        if not token:
            return jsonify({'erro': 'Informe o código de recuperação'}), 400
        if len(nova_senha) < 6:
            return jsonify({'erro': 'A nova senha deve ter pelo menos 6 caracteres'}), 400
        if nova_senha != confirmacao:
            return jsonify({'erro': 'As senhas não coincidem'}), 400
        ip = request.remote_addr or 'local'
        chave_rl = f'reset_verify:{ip}'
        if not dados.consumir_tentativa_rate_limit(chave_rl, limite=5, janela_segundos=600):
            return jsonify({
                'erro': 'Muitas tentativas de código incorreto. Solicite um novo código ou aguarde alguns minutos.'
            }), 429
        try:
            dados.consumir_token_reset_senha(
                token, generate_password_hash(nova_senha)
            )
            dados.limpar_tentativas_rate_limit(chave_rl)
            return jsonify({'ok': True, 'mensagem': 'Senha redefinida com sucesso.'})
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/auth/registrar', methods=['POST'])
    def registrar_api():
        corpo = request.get_json(silent=True) or {}
        tipo = (corpo.get('tipo') or 'cidadao').strip()
        nome = (corpo.get('nome') or '').strip()
        if tipo not in ('cidadao', 'empresa'):
            return jsonify({'erro': 'Perfil inválido para cadastro público.'}), 400
        email = (corpo.get('email') or '').strip().lower()
        senha = corpo.get('senha') or ''
        senha_confirmacao = corpo.get('senha_confirmacao') or ''

        if not nome or not email or not senha:
            return jsonify({'erro': 'Preencha todos os campos obrigatorios'}), 400
        if senha != senha_confirmacao:
            return jsonify({'erro': 'As senhas nao coincidem'}), 400
        if len(senha) < 6:
            return jsonify({'erro': 'A senha deve ter pelo menos 6 caracteres'}), 400
        if (corpo.get('aceite_termos') is not True
                or corpo.get('termos_versao', VERSAO_TERMOS_ATUAL) != VERSAO_TERMOS_ATUAL
                or corpo.get('privacidade_versao', VERSAO_PRIVACIDADE_ATUAL) != VERSAO_PRIVACIDADE_ATUAL):
            return jsonify({
                'erro': 'E necessario aceitar os Termos de Uso e a Politica de Privacidade'
            }), 400

        dados_novo = {'nome': nome, 'email': email}
        if tipo == 'cidadao':
            dados_novo['cpf'] = (corpo.get('cpf') or '').strip()
        elif tipo == 'empresa':
            dados_novo['cnpj'] = (corpo.get('cnpj') or '').strip()
            dados_novo['razao_social'] = (corpo.get('razao_social') or '').strip()

        try:
            usuario = servico_usuario.criar_usuario(tipo, dados_novo, senha)
            dados.registrar_consentimento_lgpd(usuario.id)
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

        return _resposta_autenticada(usuario)

    @bp.route('/legal/documentos', methods=['GET'])
    def documentos_legais_api():
        return jsonify(documentos_legais_atuais())

    @bp.route('/perfil/excluir-conta', methods=['POST'])
    @requer_autenticacao_api
    def excluir_conta_lgpd_api():
        from werkzeug.security import check_password_hash

        payload_jwt = request.usuario_token
        uid = payload_jwt['sub']
        corpo = request.get_json(silent=True) or {}
        senha_atual = str(corpo.get('senha_atual') or '')
        if not senha_atual:
            return jsonify({'erro': 'Confirme sua senha atual para excluir a conta'}), 400
        row = dados.buscar_usuario(uid)
        if not row or not row['password_hash'] or not check_password_hash(
            row['password_hash'], senha_atual
        ):
            return jsonify({'erro': 'Senha atual incorreta'}), 400
        res = dados.anonimizar_conta_usuario(
            uid, motivo=str(corpo.get('motivo') or '')
        )
        servico_usuario.desativar_no_cache(uid)
        return jsonify({
            'ok': True,
            'mensagem': 'Conta anonimizada conforme LGPD. Registros legais de MTR foram preservados.',
            **res,
        })

    @bp.route('/auth/me', methods=['GET'])
    @requer_autenticacao_api
    def perfil_api():
        payload = request.usuario_token
        usuario = servico_usuario.sincronizar_usuario(payload['sub'])
        if usuario is None:
            return jsonify({'erro': 'Usuario nao encontrado'}), 404

        return jsonify({
            'id': usuario.id,
            'nome': usuario.nome,
            'email': usuario.email,
            'tipo': payload['tipo'],
        })

    @bp.route('/dashboard', methods=['GET'])
    @requer_autenticacao_api
    def dashboard_api():
        payload = request.usuario_token
        usuario_id, tipo = payload['sub'], payload['tipo']
        perfil = _perfil_completo(usuario_id, tipo)
        if perfil is None:
            return jsonify({'erro': 'Usuario nao encontrado'}), 404

        solicitacoes = _solicitacoes_do_usuario(usuario_id, tipo)
        if tipo == 'cidadao':
            dashboard = _dashboard_cidadao(usuario_id, solicitacoes)
        elif tipo == 'empresa':
            dashboard = _dashboard_empresa(usuario_id, solicitacoes)
        elif tipo == 'administrador':
            dashboard = _dashboard_admin(solicitacoes)
        else:
            return jsonify({'erro': 'Tipo de usuario invalido'}), 403
        return jsonify({'tipo': tipo, 'usuario': perfil, **dashboard})

    @bp.route('/perfil', methods=['GET', 'PATCH'])
    @requer_autenticacao_api
    def perfil_detalhado_api():
        payload = request.usuario_token
        usuario_id, tipo = payload['sub'], payload['tipo']
        perfil = _perfil_completo(usuario_id, tipo)
        if perfil is None:
            return jsonify({'erro': 'Usuario nao encontrado'}), 404

        if request.method == 'PATCH':
            corpo = request.get_json(silent=True) or {}
            nome = (corpo.get('nome') or perfil['nome']).strip()
            email = (corpo.get('email') or perfil['email']).strip().lower()
            senha_atual = corpo.get('senha_atual') or ''
            nova_senha = corpo.get('nova_senha') or ''
            confirma_senha = corpo.get('confirma_senha') or ''

            if len(nome) < 3 or '@' not in email or '.' not in email.split('@')[-1]:
                return jsonify({'erro': 'Nome e e-mail sao obrigatorios'}), 400
            usuario_email = dados.buscar_usuario_por_email(email)
            if usuario_email and usuario_email['id'] != usuario_id:
                return jsonify({'erro': 'Este e-mail ja esta em uso'}), 400

            password_hash = None
            if nova_senha:
                row = dados.buscar_usuario(usuario_id)
                if not check_password_hash(row['password_hash'] or '', senha_atual):
                    return jsonify({'erro': 'Senha atual incorreta'}), 400
                if nova_senha != confirma_senha:
                    return jsonify({'erro': 'As novas senhas nao coincidem'}), 400
                if len(nova_senha) < 6:
                    return jsonify({
                        'erro': 'A nova senha deve ter pelo menos 6 caracteres'
                    }), 400
                password_hash = generate_password_hash(nova_senha)

            try:
                dados.atualizar_usuario(
                    usuario_id, nome, email, password_hash, versao_esperada=payload['tv'],
                )
            except ValueError as exc:
                return jsonify({'erro': str(exc)}), 400
            except PermissionError as exc:
                return jsonify({'erro': str(exc)}), 401
            servico_usuario.sincronizar_usuario(usuario_id)
            perfil = _perfil_completo(usuario_id, tipo)

        solicitacoes = _solicitacoes_do_usuario(usuario_id, tipo)
        metricas = servico_descarte.calcular_metricas(solicitacoes)
        resumo = {
            'total_solicitacoes': len(solicitacoes),
            'peso_total_kg': round(metricas['peso_total'], 2),
            'finalizadas': metricas['total_processadas'],
        }
        if tipo == 'cidadao':
            resumo.update({
                **ServicoGamificacao(dados, servico_descarte).resumo_perfil(usuario_id),
                'conquistas': [
                    {
                        'meta': meta,
                        'titulo': titulo,
                        'conquistada': len(solicitacoes) >= meta,
                    }
                    for meta, titulo in (
                        (1, 'Primeiro descarte'),
                        (5, '5 descartes'),
                        (10, '10 descartes'),
                        (20, '20 descartes'),
                    )
                ],
            })
        return jsonify({'usuario': perfil, 'resumo': resumo})

    def _distancia_haversine_km(
        lat1: float, lng1: float, lat2: float, lng2: float
    ) -> float:
        r = 6371.0
        d_lat = math.radians(lat2 - lat1)
        d_lng = math.radians(lng2 - lng1)
        a = (
            math.sin(d_lat / 2) ** 2
            + math.cos(math.radians(lat1))
            * math.cos(math.radians(lat2))
            * math.sin(d_lng / 2) ** 2
        )
        return round(2 * r * math.asin(min(1.0, math.sqrt(a))), 2)

    @bp.route('/pontos-coleta', methods=['GET'])
    @requer_autenticacao_api
    def pontos_coleta_api():
        lat_param = request.args.get('lat', type=float)
        lng_param = request.args.get('lng', type=float)
        raio_param = request.args.get('raio_km', type=float)
        apenas_abertos = str(
            request.args.get('apenas_abertos', '')
        ).strip().lower() in ('1', 'true', 'sim')
        tem_coords_usuario = (
            lat_param is not None
            and lng_param is not None
            and -90.0 <= lat_param <= 90.0
            and -180.0 <= lng_param <= 180.0
        )
        raio_ativo = (
            raio_param
            if (tem_coords_usuario and raio_param is not None and raio_param > 0)
            else None
        )

        todos_pontos = []
        avaliacoes_cache = {}
        planos_cache = {}

        for ponto in servico_ponto.listar_pontos():
            if not ponto.ativo:
                continue
            raw = dados.buscar_ponto_coleta(ponto.id)
            empresa_id = raw['id_empresa'] if raw and raw['id_empresa'] else None
            empresa = dados.buscar_usuario(empresa_id) if empresa_id else None
            if empresa_id:
                if empresa_id not in planos_cache:
                    planos_cache[empresa_id] = dados.buscar_plano_empresa(empresa_id)
                if empresa_id not in avaliacoes_cache:
                    avaliacoes_cache[empresa_id] = dados.resumo_avaliacoes_empresa(empresa_id)
            plano_id = planos_cache.get(empresa_id, 'free')
            aval = avaliacoes_cache.get(empresa_id, {'total': 0, 'media': 0.0})
            cfg_ponto = dados.buscar_config_ponto(ponto.id)
            status_h = avaliar_status_funcionamento(cfg_ponto['horario_funcionamento'])
            tem_capacidade = (
                ponto.capacidade_kg > 0
                and ponto.ocupacao_atual_kg < ponto.capacidade_kg
            )
            aberto_agora = bool(status_h['aberto_agora'])
            if not aberto_agora:
                status_func = 'fechado'
            elif not tem_capacidade:
                status_func = 'lotado'
            else:
                status_func = 'aberto'

            lat_p = float(raw['latitude']) if raw and raw['latitude'] is not None else float(ponto.latitude)
            lng_p = float(raw['longitude']) if raw and raw['longitude'] is not None else float(ponto.longitude)
            distancia_km = (
                _distancia_haversine_km(lat_param, lng_param, lat_p, lng_p)
                if tem_coords_usuario
                else None
            )

            nivel_plano = nivel_destaque_plano(plano_id)
            destaque_optin = bool(cfg_ponto.get('destaque_busca', True))
            destaque_ativo = destaque_optin and nivel_plano > 0
            destaque_nivel = nivel_plano if destaque_ativo else 0
            destaque_selo = selo_destaque_plano(plano_id) if destaque_ativo else None

            todos_pontos.append({
                'id': ponto.id,
                'nome': ponto.nome,
                'empresa': empresa['nome'] if empresa else '',
                'endereco': ponto.endereco,
                'latitude': lat_p,
                'longitude': lng_p,
                'capacidade_kg': ponto.capacidade_kg,
                'ocupacao_kg': ponto.ocupacao_atual_kg,
                'disponibilidade_percentual': ponto.calcular_disponibilidade_percentual(),
                'horario_funcionamento': cfg_ponto['horario_funcionamento'],
                'horario_resumo': resumo_horario_funcionamento(
                    cfg_ponto['horario_funcionamento']
                ),
                'categorias_aceitas': cfg_ponto['categorias_aceitas'],
                'aberto_agora': aberto_agora,
                'status_funcionamento': status_func,
                'status_texto': status_h['status_texto'],
                'proximo_horario': status_h['proximo_horario'],
                'distancia_km': distancia_km,
                'plano_empresa': plano_id,
                'destaque_busca': destaque_optin,
                'destaque_ativo': destaque_ativo,
                'destaque_nivel': destaque_nivel,
                'destaque_selo': destaque_selo,
                'nota_media': aval['media'],
                'total_avaliacoes': aval['total'],
            })

        total_geral = len(todos_pontos)
        filtrados = todos_pontos
        if raio_ativo is not None:
            filtrados = [
                p for p in filtrados
                if p['distancia_km'] is not None and p['distancia_km'] <= raio_ativo
            ]
        total_fora_do_raio = total_geral - len(filtrados)
        if apenas_abertos:
            filtrados = [p for p in filtrados if p['aberto_agora']]

        if tem_coords_usuario:
            pontos_proximos = sorted(
                filtrados,
                key=lambda p: (
                    not p['aberto_agora'],
                    p['distancia_km'] if p['distancia_km'] is not None else 999999.0,
                    -p['destaque_nivel'],
                    p['nome'].lower(),
                ),
            )
        else:
            pontos_proximos = sorted(
                filtrados,
                key=lambda p: (
                    not p['aberto_agora'],
                    -p['destaque_nivel'],
                ),
            )

        recomendados = sorted(
            (p for p in filtrados if p['destaque_ativo']),
            key=lambda p: (
                not p['aberto_agora'],
                -p['destaque_nivel'],
                p['distancia_km'] if p['distancia_km'] is not None else 999999.0,
                -p['nota_media'],
                p['nome'].lower(),
            ),
        )

        return jsonify({
            'pontos': pontos_proximos,
            'recomendados': recomendados,
            'raio_km': raio_ativo,
            'total_geral': total_geral,
            'total_fora_do_raio': total_fora_do_raio,
        })

    @bp.route('/cep/<cep>', methods=['GET'])
    @requer_autenticacao_api
    def consultar_cep_api(cep):
        try:
            resultado = geolocalizador.consultar_cep(cep)
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400
        return jsonify({
            'cep': ''.join(c for c in cep if c.isdigit()),
            'logradouro': resultado.get('street') or resultado.get('logradouro') or '',
            'bairro': resultado.get('neighborhood') or resultado.get('bairro') or '',
            'cidade': resultado.get('city') or resultado.get('cidade') or '',
            'uf': resultado.get('state') or resultado.get('uf') or '',
            'latitude': resultado.get('latitude'),
            'longitude': resultado.get('longitude'),
            'coordenadas_aproximadas': bool(resultado.get('coordenadas_aproximadas', False)),
        })

    @bp.route('/solicitacoes', methods=['GET', 'POST'])
    @requer_autenticacao_api
    def solicitacoes_api():
        payload = request.usuario_token
        if request.method == 'GET':
            solicitacoes = _solicitacoes_do_usuario(payload['sub'], payload['tipo'])
            estatisticas = servico_descarte.calcular_stats_estados(solicitacoes)
            estado = request.args.get('estado', '').strip().lower()
            if estado == 'finalizadas':
                solicitacoes = [
                    s for s in solicitacoes
                    if s.estado.obter_nome().lower() in {'reciclado', 'reutilizado', 'descartado'}
                ]
            elif estado:
                solicitacoes = [
                    s for s in solicitacoes
                    if estado in s.estado.obter_nome().lower()
                ]
            solicitacoes.sort(key=lambda s: s.data_criacao, reverse=True)
            pagina = max(request.args.get('pagina', 1, type=int), 1)
            limite = min(max(request.args.get('limite', 20, type=int), 1), 100)
            inicio = (pagina - 1) * limite
            return jsonify({
                'itens': [
                    _resumo_operacao(s)
                    for s in solicitacoes[inicio:inicio + limite]
                ],
                'pagina': pagina,
                'limite': limite,
                'total': len(solicitacoes),
                'total_paginas': max((len(solicitacoes) + limite - 1) // limite, 1),
                'estatisticas': estatisticas,
            })

        bloqueio = _exigir_cidadao()
        if bloqueio:
            return bloqueio
        try:
            form = request.form
            fotos = _validar_fotos(request.files.getlist('fotos'))
            tipo = form.get('tipo_dispositivo', '').strip().lower()
            if tipo not in {'celular', 'computador', 'eletrodomestico'}:
                raise ValueError('Selecione um tipo de dispositivo valido')
            nome = form.get('nome', '').strip()
            subcategoria = ServicoDescarte.normalizar_subcategoria(
                form.get('subcategoria', '').strip(), tipo
            )
            if not nome or not subcategoria:
                raise ValueError('Informe a categoria e o modelo do produto')
            quantidade = int(form.get('quantidade', '1'))
            if quantidade < 1 or quantidade > 100:
                raise ValueError('A quantidade deve estar entre 1 e 100')
            ano = int(form.get('ano_fabricacao', str(datetime.now().year)))
            if ano < 1950 or ano > datetime.now().year:
                raise ValueError('Informe um ano de fabricacao valido')

            peso_texto = form.get('peso_kg', '').strip().replace(',', '.')
            peso_informado = bool(peso_texto)
            pesos_estimados = {
                'celular': 0.2,
                'computador': 5.0,
                'eletrodomestico': 15.0,
            }
            peso_unitario = float(peso_texto) if peso_informado else pesos_estimados[tipo]
            if not math.isfinite(peso_unitario) or not 0 < peso_unitario < 1e12:
                raise ValueError('O peso deve ser maior que zero')

            tipo_coleta = form.get('tipo_coleta', 'domiciliar').strip()
            if tipo_coleta not in {'domiciliar', 'entrega_ponto'}:
                raise ValueError('Selecione uma forma de entrega valida')
            ponto = None
            endereco = ''
            coordenadas = None
            cfg_ponto_selecionado = None
            if tipo_coleta == 'entrega_ponto':
                ponto_id = form.get('ponto_id', '').strip()
                ponto = servico_ponto.buscar_ponto(ponto_id)
                if ponto is None:
                    raise ValueError('Selecione um ponto de coleta valido')
                if not ponto.pode_receber(peso_unitario * quantidade):
                    raise ValueError('O ponto selecionado nao possui capacidade disponivel')
                cfg_ponto_selecionado = dados.buscar_config_ponto(ponto.id)
                if not categoria_aceita_no_ponto(
                    tipo, cfg_ponto_selecionado['categorias_aceitas']
                ):
                    raise ValueError(
                        'O ponto selecionado nao aceita esta categoria de dispositivo'
                    )
            else:
                endereco, cep = _montar_endereco(form)
                dados_cep = geolocalizador.consultar_cep(cep)
                coordenadas = Coordenadas(
                    dados_cep['latitude'], dados_cep['longitude']
                )
                cidade_reg = form.get('cidade', '').strip() or dados_cep.get('cidade', '')
                uf_reg = form.get('estado', '').strip().upper() or dados_cep.get('uf', '')
                regiao = f'{cidade_reg}/{uf_reg}'.strip('/')

            data_coleta = form.get('data_coleta', '').strip()
            hora_inicio = form.get('horario_inicio', '').strip()
            hora_fim = form.get('horario_fim', '').strip()
            if not data_coleta or not hora_inicio or not hora_fim:
                raise ValueError('Informe a data e a janela de atendimento')
            inicio = datetime.strptime(
                f'{data_coleta} {hora_inicio}', '%Y-%m-%d %H:%M'
            )
            fim = datetime.strptime(
                f'{data_coleta} {hora_fim}', '%Y-%m-%d %H:%M'
            )
            servico_agendamento.validar(
                inicio,
                fim,
                tipo_coleta=tipo_coleta,
                horario_funcionamento=(
                    cfg_ponto_selecionado['horario_funcionamento']
                    if cfg_ponto_selecionado else None
                ),
            )

            usuario = servico_usuario.buscar_usuario(payload['sub'])
            if usuario is None:
                return jsonify({'erro': 'Usuario nao encontrado'}), 404
            solicitacao = servico_descarte.criar_solicitacao(usuario, ponto)
            dispositivo = DispositivoFactory.criar_dispositivo(tipo, {
                'id': str(uuid.uuid4()),
                'nome': nome,
                'peso_kg': peso_unitario,
                'subcategoria': subcategoria,
            })
            dispositivo._modelo = nome
            dispositivo.ano_fabricacao = ano
            servico_descarte.adicionar_item_solicitacao(
                solicitacao,
                dispositivo,
                quantidade,
                form.get('observacoes', '').strip(),
            )
            dados.atualizar_detalhes_coleta(
                solicitacao.id,
                tipo_coleta,
                endereco,
                form.get('nome_contato', '').strip() or usuario.nome,
                inicio.strftime('%Y-%m-%d %H:%M'),
            )
            dados.registrar_peso_estimado(
                solicitacao.id, peso_unitario * quantidade, peso_informado
            )
            dados.salvar_historico_rastreamento(
                solicitacao.id, 'Solicitação criada pelo cidadão'
            )
            for nome_arquivo, mime_type, conteudo in fotos:
                dados.salvar_foto_solicitacao(
                    str(uuid.uuid4()), solicitacao.id, nome_arquivo,
                    mime_type, conteudo, datetime.now().isoformat(),
                )

            servico_agendamento.solicitar(
                solicitacao.id, payload['sub'], inicio, fim
            )

            if tipo_coleta == 'domiciliar':
                dados.atualizar_localizacao_coleta(
                    solicitacao.id,
                    coordenadas.latitude,
                    coordenadas.longitude,
                    'cep',
                )
                servico_despacho.criar_ofertas(
                    solicitacao.id,
                    DemandaColeta(
                        coordenadas=coordenadas,
                        categorias=frozenset({tipo}),
                        peso_kg=peso_unitario * quantidade,
                        agendada_para=inicio,
                        regiao=regiao,
                    ),
                )
                solicitacao._estado = BuscandoEmpresa()
                dados.atualizar_solicitacao(
                    solicitacao.id, 'BUSCANDO_EMPRESA'
                )
            else:
                ponto_raw = dados.buscar_ponto_coleta(ponto.id)
                if ponto_raw and ponto_raw['id_empresa']:
                    peso_total = round(peso_unitario * quantidade, 2)
                    dados.salvar_notificacao(
                        ponto_raw['id_empresa'],
                        f'Nova entrega no ponto "{ponto.nome}" de {usuario.nome}: '
                        f'{nome} ({peso_total:g} kg) para {inicio.strftime("%d/%m/%Y %H:%M")}.',
                        chave_idempotencia=f'ponto_entrega:{solicitacao.id}',
                    )
            dados.salvar_notificacao(
                payload['sub'],
                f'Sua solicitacao de descarte do {nome} foi recebida.',
                chave_idempotencia=f'solicitacao:{solicitacao.id}:criada',
            )
            return jsonify(_detalhes_operacao(solicitacao)), 201
        except (ValueError, TypeError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/solicitacoes/<solicitacao_id>', methods=['GET'])
    @requer_autenticacao_api
    def detalhes_solicitacao_api(solicitacao_id):
        solicitacao = servico_descarte.obter_solicitacao(solicitacao_id)
        if solicitacao is None:
            return jsonify({'erro': 'Solicitacao nao encontrada'}), 404
        if not usuario_pode_visualizar_solicitacao(
            _usuario_token_dict(), solicitacao, dados
        ):
            return jsonify({'erro': 'Acesso nao autorizado'}), 403
        return jsonify(_detalhes_operacao(solicitacao))

    @bp.route('/solicitacoes/<solicitacao_id>/avaliacao', methods=['GET', 'POST'])
    @requer_autenticacao_api
    def avaliacao_solicitacao_api(solicitacao_id):
        solicitacao = servico_descarte.obter_solicitacao(solicitacao_id)
        if solicitacao is None:
            return jsonify({'erro': 'Solicitação não encontrada'}), 404
        if not usuario_pode_visualizar_solicitacao(
            _usuario_token_dict(), solicitacao, dados
        ):
            return jsonify({'erro': 'Acesso não autorizado'}), 403
        raw = dados.buscar_solicitacao(solicitacao.id)
        empresa_id_aval = raw['empresa_responsavel_id'] if raw else None
        if not empresa_id_aval and raw and raw['id_ponto_coleta']:
            ponto_aval = dados.buscar_ponto_coleta(raw['id_ponto_coleta'])
            empresa_id_aval = ponto_aval['id_empresa'] if ponto_aval else None
        existente = dados.buscar_avaliacao_empresa_solicitacao(solicitacao.id)
        estado_nome = solicitacao.estado.obter_nome()
        pode_avaliar = bool(
            request.usuario_token['tipo'] == 'cidadao'
            and solicitacao.usuario.id == request.usuario_token['sub']
            and estado_nome in estados_finais
            and empresa_id_aval
            and existente is None
        )
        if request.method == 'GET':
            return jsonify({
                'avaliacao': existente,
                'pode_avaliar': pode_avaliar,
                'tipo_coleta': (
                    raw['tipo_coleta'] if raw and raw['tipo_coleta'] else 'domiciliar'
                ),
            })

        if (
            request.usuario_token['tipo'] != 'cidadao'
            or solicitacao.usuario.id != request.usuario_token['sub']
        ):
            return jsonify({
                'erro': 'Apenas o cidadão solicitante pode avaliar o atendimento'
            }), 403
        if estado_nome not in estados_finais:
            return jsonify({
                'erro': 'A avaliação é liberada após a finalização da solicitação'
            }), 400
        if not empresa_id_aval:
            return jsonify({
                'erro': 'Nenhuma empresa vinculada para avaliação'
            }), 400
        if existente is not None:
            return jsonify({'erro': 'Esta solicitação já foi avaliada'}), 409

        payload = request.get_json(silent=True) or {}
        try:
            nota = int(payload.get('nota'))
        except (TypeError, ValueError):
            return jsonify({'erro': 'Informe uma nota entre 1 e 5'}), 400
        criterios = payload.get('criterios')
        if criterios is not None and not isinstance(criterios, dict):
            criterios = {}
        comentario = str(payload.get('comentario') or '')
        tipo_coleta = (
            raw['tipo_coleta'] if raw and raw['tipo_coleta'] else 'domiciliar'
        )
        try:
            avaliacao = dados.registrar_avaliacao_empresa(
                solicitacao_id=solicitacao.id,
                cidadao_id=request.usuario_token['sub'],
                empresa_id=empresa_id_aval,
                tipo_coleta=tipo_coleta,
                nota=nota,
                criterios=criterios,
                comentario=comentario,
            )
            return jsonify({'avaliacao': avaliacao}), 201
        except FileExistsError as exc:
            return jsonify({'erro': str(exc)}), 409
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/solicitacoes/<solicitacao_id>/cancelar', methods=['POST'])
    @requer_autenticacao_api
    def cancelar_solicitacao_api(solicitacao_id):
        payload = request.get_json(silent=True) or {}
        motivo = str(payload.get('motivo') or '').strip()
        try:
            resultado = servico_excecoes.cancelar(
                solicitacao_id=solicitacao_id,
                autor_id=request.usuario_token['sub'],
                autor_tipo=request.usuario_token['tipo'],
                motivo=motivo,
            )
            return jsonify(resultado)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/solicitacoes/<solicitacao_id>/desistir', methods=['POST'])
    @requer_autenticacao_api
    def desistir_solicitacao_api(solicitacao_id):
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        payload = request.get_json(silent=True) or {}
        motivo = str(payload.get('motivo') or '').strip()
        try:
            resultado = servico_excecoes.desistir_empresa(
                solicitacao_id=solicitacao_id,
                empresa_id=request.usuario_token['sub'],
                motivo=motivo,
            )
            return jsonify(resultado)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/solicitacoes/<solicitacao_id>/noshow', methods=['POST'])
    @requer_autenticacao_api
    def noshow_solicitacao_api(solicitacao_id):
        payload = request.get_json(silent=True) or {}
        motivo = str(payload.get('motivo') or '').strip()
        try:
            resultado = servico_excecoes.registrar_noshow(
                solicitacao_id=solicitacao_id,
                autor_id=request.usuario_token['sub'],
                autor_tipo=request.usuario_token['tipo'],
                motivo=motivo,
            )
            return jsonify(resultado)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/solicitacoes/<solicitacao_id>/ocorrencias', methods=['GET'])
    @requer_autenticacao_api
    def ocorrencias_solicitacao_api(solicitacao_id):
        solicitacao, erro = _buscar_solicitacao_visivel(solicitacao_id)
        if erro:
            return erro
        return jsonify({
            'itens': servico_excecoes.listar_ocorrencias(solicitacao.id),
        })

    @bp.route('/solicitacoes/<solicitacao_id>/comprovante-entrega', methods=['GET'])
    @requer_autenticacao_api
    def comprovante_entrega_api(solicitacao_id):
        solicitacao = servico_descarte.obter_solicitacao(solicitacao_id)
        if solicitacao is None:
            return jsonify({'erro': 'Solicitacao nao encontrada'}), 404
        tipo = request.usuario_token['tipo']
        uid = request.usuario_token['sub']
        if tipo == 'empresa':
            return jsonify({
                'erro': 'Apenas o cidadao titular pode consultar o QR Code de entrega'
            }), 403
        if tipo == 'cidadao' and solicitacao.usuario.id != uid:
            return jsonify({'erro': 'Acesso nao autorizado'}), 403
        try:
            comp = dados.obter_ou_gerar_comprovante_entrega(
                solicitacao.id,
                segredo=str(_chave_jwt() or 'ecotech-entrega-default'),
            )
            if comp.get('foto_entrega_id'):
                comp['foto_entrega_url'] = (
                    f'/api/v1/solicitacoes/{solicitacao.id}/fotos/{comp["foto_entrega_id"]}'
                )
            return jsonify(comp)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/operacoes/<solicitacao_id>/confirmar-entrega', methods=['POST'])
    @requer_autenticacao_api
    def confirmar_entrega_antifraude_api(solicitacao_id):
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        solicitacao, erro = _buscar_operacao_autorizada(solicitacao_id)
        if erro:
            return erro
        try:
            agora = datetime.now().isoformat(timespec='seconds')
            foto = _foto_recebimento()
            if request.content_type and 'multipart/form-data' in request.content_type:
                codigo = str(request.form.get('codigo') or '').strip()
                peso_raw = str(request.form.get('peso_kg') or '').strip().replace(',', '.')
                justificativa = str(request.form.get('justificativa') or '').strip()
                foto_id = str(uuid.uuid4()) if foto else request.form.get('foto_id') or None
            else:
                payload = request.get_json(silent=True) or {}
                codigo = str(payload.get('codigo') or '').strip()
                peso_raw = str(payload.get('peso_kg') or '').strip().replace(',', '.')
                justificativa = str(payload.get('justificativa') or '').strip()
                foto_id = payload.get('foto_id') or None

            peso_val = float(peso_raw) if peso_raw else None
            with dados.transacao_imediata():
                if foto:
                    dados.salvar_foto_solicitacao(foto_id, solicitacao.id, *foto, agora)
                res = dados.confirmar_entrega_antifraude(
                    solicitacao_id=solicitacao.id,
                    empresa_id=request.usuario_token['sub'],
                    codigo_informado=codigo,
                    foto_entrega_id=foto_id,
                    peso_aferido_kg=peso_val,
                    justificativa_peso=justificativa,
                    agora=agora,
                )
            u_cid = dados.buscar_usuario(solicitacao.usuario.id)
            if u_cid and u_cid['email']:
                notificador_externo.notificar_coleta_confirmada(
                    u_cid['email'], solicitacao.id, peso_val
                )
            notificador_externo.notificar_usuario_push(
                dados,
                solicitacao.usuario.id,
                'Coleta confirmada',
                f'Entrega #{solicitacao.id[:8]} confirmada ({peso_val:.2f} kg).',
                {'tipo': 'coleta_confirmada', 'solicitacao_id': solicitacao.id},
            )
            return jsonify(res)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except (TypeError, ValueError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/solicitacoes/<solicitacao_id>/fotos/<foto_id>', methods=['GET'])
    @requer_autenticacao_api
    def foto_solicitacao_api(solicitacao_id, foto_id):
        solicitacao = servico_descarte.obter_solicitacao(solicitacao_id)
        foto = dados.buscar_foto_solicitacao(foto_id)
        if solicitacao is None or foto is None or foto['solicitacao_id'] != solicitacao_id:
            return jsonify({'erro': 'Foto nao encontrada'}), 404
        if not usuario_pode_visualizar_solicitacao(
            _usuario_token_dict(), solicitacao, dados
        ):
            return jsonify({'erro': 'Acesso nao autorizado'}), 403
        return Response(
            foto['conteudo'], mimetype=foto['mime_type'],
            headers={
                'Content-Disposition': f'inline; filename="{foto["nome_arquivo"]}"'
            },
        )

    @bp.route('/entregas', methods=['GET'])
    @requer_autenticacao_api
    def entregas_api():
        bloqueio = _exigir_cidadao()
        if bloqueio:
            return bloqueio
        entregas = [
            dict(entrega)
            for entrega in dados.buscar_entregas_usuario(request.usuario_token['sub'])
        ]
        return jsonify({'entregas': entregas})

    def _ponto_empresa_json(row):
        solicitacoes = []
        for registro in dados.buscar_solicitacoes_ponto(row['id']):
            solicitacao = servico_descarte.obter_solicitacao(registro['id'])
            if solicitacao is None:
                continue
            confirmacoes = dados.buscar_confirmacoes_solicitacao(registro['id'])
            peso = (
                registro['peso_confirmado_kg']
                if registro['peso_confirmado_kg'] is not None
                else registro['peso_estimado_kg']
            )
            if peso is None:
                peso = solicitacao.calcular_peso_total()
            solicitacoes.append({
                'id': registro['id'],
                'cidadao': registro['nome_usuario'],
                'estado': solicitacao.estado.obter_nome(),
                'data_agendamento': registro['data_agendamento'],
                'peso_kg': round(float(peso), 3),
                'peso_informado_cidadao': bool(
                    registro['peso_informado_cidadao']
                ),
                'peso_confirmado_kg': registro['peso_confirmado_kg'],
                'confirmado_empresa': bool(
                    confirmacoes['confirmado_empresa']
                ),
                'pode_confirmar': (
                    registro['estado'] == 'SOLICITADO'
                    and not confirmacoes['confirmado_empresa']
                ),
            })
        cfg_ponto = dados.buscar_config_ponto(row['id'])
        plano_id = (
            dados.buscar_plano_empresa(row['id_empresa'])
            if row['id_empresa'] else 'free'
        )
        nivel_plano = nivel_destaque_plano(plano_id)
        permite_destaque = nivel_plano > 0
        destaque_optin = bool(cfg_ponto.get('destaque_busca', True))
        destaque_ativo = permite_destaque and destaque_optin
        status_h = avaliar_status_funcionamento(cfg_ponto['horario_funcionamento'])
        return {
            'id': row['id'],
            'nome': row['nome'],
            'endereco': row['endereco'],
            'latitude': row['latitude'],
            'longitude': row['longitude'],
            'capacidade_kg': row['capacidade_kg'],
            'ocupacao_kg': row['ocupacao_atual_kg'],
            'ativa': bool(row['ativo']),
            'horario_funcionamento': cfg_ponto['horario_funcionamento'],
            'horario_resumo': resumo_horario_funcionamento(
                cfg_ponto['horario_funcionamento']
            ),
            'categorias_aceitas': cfg_ponto['categorias_aceitas'],
            'aberto_agora': status_h['aberto_agora'],
            'status_funcionamento': status_h['status_funcionamento'],
            'status_texto': status_h['status_texto'],
            'plano_empresa': plano_id,
            'permite_destaque': permite_destaque,
            'destaque_busca': destaque_optin,
            'destaque_ativo': destaque_ativo,
            'destaque_nivel': nivel_plano if destaque_ativo else 0,
            'destaque_selo': selo_destaque_plano(plano_id) if destaque_ativo else None,
            'solicitacoes': solicitacoes,
        }

    def _aplicar_config_ponto(empresa_id: str, id_ponto: str, payload: dict) -> None:
        horarios = (
            normalizar_horario_funcionamento(payload.get('horario_funcionamento'))
            if 'horario_funcionamento' in payload else None
        )
        categorias = (
            normalizar_categorias_aceitas(payload.get('categorias_aceitas'))
            if 'categorias_aceitas' in payload else None
        )
        destaque = (
            bool(payload.get('destaque_busca'))
            if 'destaque_busca' in payload else None
        )
        if destaque is True:
            plano_emp = buscar_plano(dados.buscar_plano_empresa(empresa_id)) or {}
            if not plano_emp.get('feature_flags', {}).get('destaque_mapa', False):
                raise PermissionError(
                    'Destaque no mapa e nas buscas esta disponivel nos planos Professional e Enterprise.'
                )
        if horarios is not None or categorias is not None or destaque is not None:
            dados.atualizar_config_ponto_empresa(
                id_ponto, empresa_id, horarios, categorias, destaque
            )

    @bp.route('/empresa/pontos', methods=['GET', 'POST'])
    @requer_autenticacao_api
    def pontos_empresa_api():
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        empresa_id = request.usuario_token['sub']
        if request.method == 'GET':
            return jsonify({
                'pontos': [
                    _ponto_empresa_json(row)
                    for row in dados.buscar_todos_pontos_empresa(empresa_id)
                ]
            })
        try:
            plano_emp = buscar_plano(dados.buscar_plano_empresa(empresa_id)) or {}
            permite_multi = bool(
                plano_emp.get('feature_flags', {}).get('multiplos_pontos', False)
            )
            if not permite_multi and dados.contar_pontos_ativos_empresa(empresa_id) >= 1:
                return jsonify({
                    'erro': 'Multiplos pontos de coleta estao disponiveis no plano Enterprise.',
                    'upgrade': True,
                }), 403
            payload = request.get_json(silent=True) or {}
            endereco, latitude, longitude = _endereco_operacional(payload)
            ponto = servico_ponto.criar_para_empresa(
                empresa_id,
                str(payload.get('nome', '')),
                endereco,
                latitude,
                longitude,
                float(payload.get('capacidade_kg', 0)),
            )
            _aplicar_config_ponto(empresa_id, ponto.id, payload)
            return jsonify(_ponto_empresa_json(
                dados.buscar_ponto_coleta(ponto.id)
            )), 201
        except PermissionError as exc:
            msg = str(exc)
            corpo_erro = {'erro': msg}
            if 'planos Professional e Enterprise' in msg:
                corpo_erro['upgrade'] = True
            return jsonify(corpo_erro), 403
        except (ValueError, TypeError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/empresa/pontos/<id_ponto>', methods=['PATCH', 'DELETE'])
    @requer_autenticacao_api
    def ponto_empresa_api(id_ponto):
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        empresa_id = request.usuario_token['sub']
        try:
            if request.method == 'DELETE':
                servico_ponto.definir_atividade_da_empresa(
                    empresa_id, id_ponto, False
                )
            else:
                payload = request.get_json(silent=True) or {}
                if set(payload) == {'ativo'}:
                    if bool(payload['ativo']):
                        p_atual = dados.buscar_ponto_coleta(id_ponto)
                        if p_atual and not p_atual['ativo']:
                            plano_emp = buscar_plano(dados.buscar_plano_empresa(empresa_id)) or {}
                            if (
                                not plano_emp.get('feature_flags', {}).get('multiplos_pontos', False)
                                and dados.contar_pontos_ativos_empresa(empresa_id) >= 1
                            ):
                                return jsonify({
                                    'erro': 'Multiplos pontos de coleta estao disponiveis no plano Enterprise.',
                                    'upgrade': True,
                                }), 403
                    servico_ponto.definir_atividade_da_empresa(
                        empresa_id, id_ponto, bool(payload['ativo'])
                    )
                else:
                    atual = dados.buscar_ponto_coleta(id_ponto)
                    if atual is None or atual['id_empresa'] != empresa_id:
                        raise PermissionError(
                            'ponto de coleta nao pertence a empresa'
                        )
                    if str(payload.get('cep', '')).strip():
                        endereco, latitude, longitude = _endereco_operacional(
                            payload
                        )
                    else:
                        endereco = atual['endereco']
                        latitude = atual['latitude']
                        longitude = atual['longitude']
                    if 'nome' in payload or 'capacidade_kg' in payload or 'cep' in payload:
                        servico_ponto.atualizar_da_empresa(
                            empresa_id, id_ponto,
                            str(payload.get('nome', atual['nome'])),
                            endereco, latitude, longitude,
                            float(payload.get('capacidade_kg', atual['capacidade_kg'])),
                        )
                    _aplicar_config_ponto(empresa_id, id_ponto, payload)
            return jsonify(_ponto_empresa_json(
                dados.buscar_ponto_coleta(id_ponto)
            ))
        except PermissionError as exc:
            msg = str(exc)
            corpo_erro = {'erro': msg}
            if 'planos Professional e Enterprise' in msg:
                corpo_erro['upgrade'] = True
            return jsonify(corpo_erro), 403
        except (ValueError, TypeError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route(
        '/empresa/pontos/<id_ponto>/solicitacoes/<solicitacao_id>/confirmar',
        methods=['POST'],
    )
    @requer_autenticacao_api
    def confirmar_entrega_ponto_api(id_ponto, solicitacao_id):
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        empresa_id = request.usuario_token['sub']
        ponto_row = dados.buscar_ponto_coleta(id_ponto)
        solicitacao = servico_descarte.obter_solicitacao(solicitacao_id)
        if ponto_row is None or solicitacao is None:
            return jsonify({'erro': 'Entrega nao encontrada'}), 404
        if ponto_row['id_empresa'] != empresa_id:
            return jsonify({'erro': 'Ponto nao pertence a empresa'}), 403
        raw = dados.buscar_solicitacao(solicitacao_id)
        if raw['id_ponto_coleta'] != id_ponto or not usuario_pode_operar_solicitacao(
            _usuario_token_dict(), solicitacao, dados
        ):
            return jsonify({'erro': 'Acesso nao autorizado a entrega'}), 403
        if solicitacao.estado.obter_nome() != 'Solicitado':
            return jsonify({'erro': 'Entrega nao aguarda recebimento'}), 409
        try:
            payload = request.get_json(silent=True) or {}
            peso = float(str(payload.get('peso_kg', '')).replace(',', '.'))
            if peso <= 0:
                raise ValueError('Informe o peso aferido no recebimento')
            ponto = servico_ponto.buscar_ponto(id_ponto)
            if ponto is None or not ponto.pode_receber(peso):
                raise ValueError('O ponto nao possui capacidade para este peso')
            agora = datetime.now().isoformat(timespec='seconds')
            with dados.transacao_imediata():
                peso = dados.confirmar_peso_solicitacao(solicitacao_id, peso, empresa_id, agora)
                solicitacao.confirmar_peso(peso)
                dados.confirmar_solicitacao(solicitacao_id, 'empresa')
                servico_descarte.avancar_estado_solicitacao(solicitacao)
                dados.ocupar_ponto(id_ponto, peso)
            dados.salvar_historico_rastreamento(
                solicitacao_id, 'Recebimento e peso confirmados pela empresa'
            )
            dados.salvar_notificacao(
                solicitacao.usuario.id,
                f'O ponto de coleta confirmou o recebimento de {peso:g} kg.',
            )
            return jsonify({
                'ok': True,
                'novo_estado': solicitacao.estado.obter_nome(),
                'peso_confirmado_kg': peso,
            })
        except (ValueError, TypeError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/empresa/bases', methods=['GET', 'POST'])
    @requer_autenticacao_api
    def bases_empresa_api():
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        empresa_id = request.usuario_token['sub']
        if request.method == 'GET':
            return jsonify({
                'bases': [
                    _base_json(base)
                    for base in servico_base.listar_empresa(empresa_id)
                ]
            })
        try:
            payload = request.get_json(silent=True) or {}
            endereco, latitude, longitude = _endereco_operacional(payload)
            base = servico_base.criar(empresa_id, {
                'nome': str(payload.get('nome', '')),
                'endereco': endereco,
                'latitude': latitude,
                'longitude': longitude,
                'raio_atendimento_km': payload.get('raio_atendimento_km', 0),
                'raio_coleta_domiciliar_km': payload.get('raio_coleta_domiciliar_km'),
                'capacidade_kg': payload.get('capacidade_kg', 0),
                'realiza_coleta_domiciliar': bool(
                    payload.get('realiza_coleta_domiciliar', True)
                ),
            })
            _aplicar_config_base(empresa_id, base.id, payload)
            base = servico_base.buscar(base.id) or base
            return jsonify(_base_json(base)), 201
        except (ValueError, TypeError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/empresa/bases/<id_base>', methods=['PATCH', 'DELETE'])
    @requer_autenticacao_api
    def base_empresa_api(id_base):
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        empresa_id = request.usuario_token['sub']
        try:
            if request.method == 'DELETE':
                servico_base.definir_atividade(empresa_id, id_base, False)
                base = servico_base.buscar(id_base)
            else:
                payload = request.get_json(silent=True) or {}
                atual = servico_base.buscar(id_base)
                if atual is None or not atual.pertence_a(empresa_id):
                    raise PermissionError(
                        'base operacional nao pertence a empresa'
                    )
                if str(payload.get('cep', '')).strip():
                    endereco, latitude, longitude = _endereco_operacional(
                        payload
                    )
                else:
                    endereco = atual.endereco
                    latitude = atual.latitude
                    longitude = atual.longitude
                if any(
                    k in payload for k in (
                        'nome', 'cep', 'raio_atendimento_km',
                        'raio_coleta_domiciliar_km', 'capacidade_kg',
                        'realiza_coleta_domiciliar',
                    )
                ):
                    realiza_dom = bool(
                        payload.get(
                            'realiza_coleta_domiciliar',
                            atual.realiza_coleta_domiciliar,
                        )
                    )
                    base = servico_base.atualizar(empresa_id, id_base, {
                        'nome': str(payload.get('nome', atual.nome)),
                        'endereco': endereco,
                        'latitude': latitude,
                        'longitude': longitude,
                        'raio_atendimento_km': payload.get(
                            'raio_atendimento_km', atual.raio_atendimento_km
                        ),
                        'raio_coleta_domiciliar_km': (
                            payload.get(
                                'raio_coleta_domiciliar_km',
                                atual.raio_coleta_domiciliar_km,
                            )
                            if realiza_dom
                            else None
                        ),
                        'capacidade_kg': payload.get(
                            'capacidade_kg', atual.capacidade_kg
                        ),
                        'realiza_coleta_domiciliar': realiza_dom,
                    })
                _aplicar_config_base(empresa_id, id_base, payload)
                base = servico_base.buscar(id_base) or atual
            return jsonify(_base_json(base))
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except (ValueError, TypeError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/empresa/bases/<id_base>/atividade', methods=['POST'])
    @requer_autenticacao_api
    def atividade_base_empresa_api(id_base):
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        try:
            payload = request.get_json(silent=True) or {}
            servico_base.definir_atividade(
                request.usuario_token['sub'], id_base, bool(payload.get('ativa'))
            )
            return jsonify(_base_json(servico_base.buscar(id_base)))
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/empresa/oportunidades', methods=['GET'])
    @requer_autenticacao_api
    def oportunidades_empresa_api():
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        empresa_id = request.usuario_token['sub']
        servico_despacho.processar_ofertas_expiradas()
        ofertas = servico_despacho.listar_ofertas_ativas(empresa_id)
        itens = []
        plano_emp = dados.buscar_plano_empresa(empresa_id)
        for oferta in ofertas:
            base = servico_base.buscar(oferta['base_operacional_id'])
            calc = dados.calcular_piso_e_taxa_solicitacao(
                oferta['solicitacao_id'], plano=plano_emp
            )
            itens.append({
                **oferta,
                'base_nome': base.nome if base else '',
                'classe_preco': calc['classe'],
                'piso_minimo_reais': calc['piso_minimo_reais'],
                'taxa_fixa_reais': calc['taxa_fixa_reais'],
            })
        return jsonify({'oportunidades': itens, 'total': len(itens)})

    @bp.route(
        '/empresa/oportunidades/<oferta_id>/aceitar', methods=['POST']
    )
    @requer_autenticacao_api
    def aceitar_oportunidade_empresa_api(oferta_id):
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        try:
            payload = request.get_json(silent=True) or {}
            proposta_res = None
            if payload.get('valor_proposto') not in (None, ''):
                proposta_val = float(
                    str(payload.get('valor_proposto')).replace(',', '.')
                )
                proposta_res = dados.registrar_proposta_oferta(
                    oferta_id, request.usuario_token['sub'], proposta_val
                )
            aceita = servico_despacho.aceitar(
                oferta_id, request.usuario_token['sub']
            )
            solicitacao = servico_descarte.obter_solicitacao(
                aceita['solicitacao_id']
            )
            if solicitacao:
                solicitacao._empresa_responsavel_id = request.usuario_token['sub']
                solicitacao._base_operacional_id = aceita['base_operacional_id']
                solicitacao._atribuida_em = datetime.fromisoformat(
                    aceita['respondida_em']
                )
                solicitacao._estado = Solicitado()
                solicitacao._endereco_coleta = aceita['endereco_coleta']
                solicitacao._nome_contato = aceita['nome_contato']
            return jsonify({
                'ok': True,
                'solicitacao_id': aceita['solicitacao_id'],
                'endereco_coleta': aceita['endereco_coleta'],
                'nome_contato': aceita['nome_contato'],
                'data_agendamento': aceita['data_agendamento'],
                'proposta': proposta_res,
            })
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except TimeoutError as exc:
            return jsonify({'erro': str(exc)}), 410
        except (TypeError, ValueError) as exc:
            return jsonify({'erro': str(exc)}), 400
        except RuntimeError as exc:
            return jsonify({'erro': str(exc)}), 409

    @bp.route(
        '/empresa/oportunidades/<oferta_id>/recusar', methods=['POST']
    )
    @requer_autenticacao_api
    def recusar_oportunidade_empresa_api(oferta_id):
        bloqueio = _exigir_empresa()
        if bloqueio:
            return bloqueio
        try:
            payload = request.get_json(silent=True) or {}
            servico_despacho.recusar(
                oferta_id, request.usuario_token['sub'],
                str(payload.get('motivo', '')),
            )
            return jsonify({'ok': True})
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 409

    @bp.route('/solicitacoes/<solicitacao_id>/agendamento', methods=['GET'])
    @requer_autenticacao_api
    def agendamento_api(solicitacao_id):
        solicitacao, erro = _buscar_solicitacao_visivel(solicitacao_id)
        if erro:
            return erro
        return jsonify(_agenda_json(solicitacao))

    def _instantes_agendamento():
        payload = request.get_json(silent=True) or {}
        try:
            inicio = datetime.fromisoformat(str(payload.get('inicio', '')))
            fim = datetime.fromisoformat(str(payload.get('fim', '')))
        except ValueError as exc:
            raise ValueError('Informe inicio e fim validos') from exc
        return inicio, fim

    @bp.route(
        '/solicitacoes/<solicitacao_id>/agendamento/propor', methods=['POST']
    )
    @requer_autenticacao_api
    def propor_agendamento_api(solicitacao_id):
        solicitacao, erro = _buscar_solicitacao_visivel(solicitacao_id)
        if erro:
            return erro
        if request.usuario_token['tipo'] == 'administrador':
            return jsonify({'erro': 'Administrador nao participa da negociacao'}), 403
        try:
            inicio, fim = _instantes_agendamento()
            row = servico_agendamento.propor(
                solicitacao_id, request.usuario_token['sub'], inicio, fim
            )
            servico_chat.criar_para_atribuicao(solicitacao_id)
            servico_chat.evento(solicitacao_id, 'PROPOSTA_HORARIO', {
                'inicio': row['proposta_inicio'],
                'fim': row['proposta_fim'],
                'autor_id': request.usuario_token['sub'],
            })
            return jsonify(_agenda_json(solicitacao, row))
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except (TypeError, ValueError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route(
        '/solicitacoes/<solicitacao_id>/agendamento/aceitar', methods=['POST']
    )
    @requer_autenticacao_api
    def aceitar_agendamento_api(solicitacao_id):
        solicitacao, erro = _buscar_solicitacao_visivel(solicitacao_id)
        if erro:
            return erro
        if request.usuario_token['tipo'] == 'administrador':
            return jsonify({'erro': 'Administrador nao participa da negociacao'}), 403
        try:
            row = servico_agendamento.aceitar(
                solicitacao_id, request.usuario_token['sub']
            )
            servico_chat.criar_para_atribuicao(solicitacao_id)
            servico_chat.evento(solicitacao_id, 'HORARIO_ACEITO', {
                'inicio': row['inicio_confirmado'],
                'fim': row['fim_confirmado'],
            })
            return jsonify(_agenda_json(solicitacao, row))
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route(
        '/solicitacoes/<solicitacao_id>/agendamento/rejeitar', methods=['POST']
    )
    @requer_autenticacao_api
    def rejeitar_agendamento_api(solicitacao_id):
        solicitacao, erro = _buscar_solicitacao_visivel(solicitacao_id)
        if erro:
            return erro
        if request.usuario_token['tipo'] == 'administrador':
            return jsonify({'erro': 'Administrador nao participa da negociacao'}), 403
        try:
            row = servico_agendamento.rejeitar(
                solicitacao_id, request.usuario_token['sub']
            )
            servico_chat.criar_para_atribuicao(solicitacao_id)
            servico_chat.evento(solicitacao_id, 'HORARIO_RECUSADO', {
                'autor_id': request.usuario_token['sub'],
            })
            return jsonify(_agenda_json(solicitacao, row))
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/conversas', methods=['GET'])
    @requer_autenticacao_api
    def conversas_api():
        usuario = _usuario_token_dict()
        if usuario['tipo'] == 'administrador':
            return jsonify({'conversas': [], 'total_nao_lidas': 0})
        for solicitacao in _solicitacoes_do_usuario(usuario['id'], usuario['tipo']):
            try:
                servico_chat.criar_para_atribuicao(solicitacao.id)
            except ValueError:
                pass
        conversas = []
        for row in dados.listar_conversas_usuario(usuario['id']):
            item = dict(row)
            ultima = item.get('ultima_mensagem')
            if not ultima and item.get('ultima_mensagem_tipo'):
                ultima = _evento_chat_texto(item['ultima_mensagem_tipo'], {})
            conversas.append({
                'id': item['id'],
                'solicitacao_id': item['solicitacao_id'],
                'contato_nome': item['contato_nome'],
                'contato_tipo': (
                    'cidadao' if item['empresa_id'] == usuario['id'] else 'empresa'
                ),
                'estado': item['estado'].replace('_', ' ').title(),
                'criada_em': item['criada_em'],
                'encerrada_em': item['encerrada_em'],
                'ultima_mensagem': ultima or 'Conversa iniciada',
                'ultima_mensagem_em': (
                    item['ultima_mensagem_em'] or item['criada_em']
                ),
                'nao_lidas': int(item['nao_lidas']),
            })
        return jsonify({
            'conversas': conversas,
            'total_nao_lidas': sum(item['nao_lidas'] for item in conversas),
        })

    @bp.route('/conversas/<solicitacao_id>/mensagens', methods=['GET', 'POST'])
    @requer_autenticacao_api
    def mensagens_conversa_api(solicitacao_id):
        solicitacao, erro = _buscar_solicitacao_visivel(solicitacao_id)
        if erro:
            return erro
        usuario = _usuario_token_dict()
        try:
            servico_chat.criar_para_atribuicao(solicitacao_id)
            if request.method == 'POST':
                payload = request.get_json(silent=True) or {}
                row = servico_chat.enviar(
                    solicitacao_id,
                    usuario['id'],
                    payload.get('texto'),
                    chave_idempotencia=payload.get('id_cliente'),
                )
                row_completo = next(
                    item for item in servico_chat.listar_recentes(
                        solicitacao_id, usuario['id'], 1, 100
                    ) if item['id'] == row['id']
                )
                return jsonify(_mensagem_json(row_completo, usuario['id'])), 201
            try:
                pagina = max(1, int(request.args.get('pagina', 1)))
                limite = min(100, max(1, int(request.args.get('limite', 50))))
            except (TypeError, ValueError):
                return jsonify({'erro': 'Paginacao invalida'}), 400
            mensagens = servico_chat.listar_recentes(
                solicitacao_id, usuario['id'], pagina, limite
            )
            return jsonify({
                'solicitacao': _resumo_operacao(solicitacao),
                'mensagens': [
                    _mensagem_json(item, usuario['id']) for item in mensagens
                ],
                'pagina': pagina,
                'limite': limite,
                'tem_mais': len(mensagens) == limite,
            })
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/conversas/<solicitacao_id>/leitura', methods=['POST'])
    @requer_autenticacao_api
    def leitura_conversa_api(solicitacao_id):
        solicitacao, erro = _buscar_solicitacao_visivel(solicitacao_id)
        if erro:
            return erro
        try:
            total = servico_chat.marcar_lidas(
                solicitacao.id, request.usuario_token['sub']
            )
            return jsonify({'ok': True, 'marcadas': total})
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404

    @bp.route('/notificacoes', methods=['GET'])
    @requer_autenticacao_api
    def notificacoes_api():
        try:
            pagina = max(1, int(request.args.get('pagina', 1)))
            limite = min(50, max(1, int(request.args.get('limite', 20))))
        except (TypeError, ValueError):
            return jsonify({'erro': 'Paginacao invalida'}), 400
        todas = dados.buscar_notificacoes_usuario(request.usuario_token['sub'])
        inicio = (pagina - 1) * limite
        itens = todas[inicio:inicio + limite]
        return jsonify({
            'notificacoes': [_notificacao_json(item) for item in itens],
            'pagina': pagina,
            'total': len(todas),
            'tem_mais': inicio + limite < len(todas),
            'nao_lidas': dados.contar_notificacoes_nao_lidas(
                request.usuario_token['sub']
            ),
        })

    @bp.route('/notificacoes/leitura', methods=['POST'])
    @requer_autenticacao_api
    def leitura_notificacoes_api():
        payload = request.get_json(silent=True) or {}
        usuario_id = request.usuario_token['sub']
        notificacao_id = payload.get('id')
        if notificacao_id is None:
            total = dados.marcar_notificacoes_lidas(usuario_id)
        else:
            try:
                total = dados.marcar_notificacao_lida(
                    usuario_id, int(notificacao_id)
                )
            except (TypeError, ValueError):
                return jsonify({'erro': 'Notificacao invalida'}), 400
            if total == 0:
                return jsonify({'erro': 'Notificacao nao encontrada'}), 404
        return jsonify({'ok': True, 'marcadas': total})

    @bp.route('/badges', methods=['GET'])
    @requer_autenticacao_api
    def badges_api():
        usuario_id = request.usuario_token['sub']
        oportunidades = (
            dados.contar_ofertas_ativas_empresa(usuario_id)
            if request.usuario_token['tipo'] == 'empresa' else 0
        )
        mensagens = dados.contar_mensagens_nao_lidas(usuario_id)
        notificacoes = dados.contar_notificacoes_nao_lidas(usuario_id)
        return jsonify({
            'notificacoes': notificacoes,
            'mensagens': mensagens,
            'oportunidades': oportunidades,
            'total': notificacoes + mensagens + oportunidades,
        })

    @bp.route('/carteira', methods=['GET'])
    @requer_autenticacao_api
    def carteira_api():
        if request.usuario_token['tipo'] != 'cidadao':
            return jsonify({
                'erro': 'A carteira esta disponivel apenas para cidadaos'
            }), 403
        return jsonify(_carteira_json(request.usuario_token['sub']))

    @bp.route('/saques', methods=['POST'])
    @requer_autenticacao_api
    def solicitar_saque_api():
        if request.usuario_token['tipo'] != 'cidadao':
            return jsonify({
                'erro': 'Saques estao disponiveis apenas para cidadaos'
            }), 403
        payload = request.get_json(silent=True) or {}
        metodo = str(payload.get('metodo', '')).strip()
        metodos = {'Pix', 'Transferencia'}
        if metodo not in metodos:
            return jsonify({'erro': 'Selecione um metodo de saque valido'}), 400
        titular = str(payload.get('titular', '')).strip()
        if len(titular) < 3:
            return jsonify({'erro': 'Informe o nome completo do titular'}), 400
        try:
            valor = float(str(payload.get('valor', '')).replace(',', '.'))
            chave_pix = str(payload.get('chave_pix', '') or '').strip()
            raw_doacao = payload.get('doacao_valor')
            doacao_valor = (
                float(str(raw_doacao).replace(',', '.'))
                if raw_doacao not in (None, '', 0, '0')
                else 0.0
            )
            doacao_causa = str(payload.get('doacao_causa', '') or '').strip()
            if doacao_valor < 0:
                return jsonify({'erro': 'Valor de doacao invalido'}), 400
            if doacao_valor > 0 and not doacao_causa:
                return jsonify({'erro': 'Selecione uma causa para a doacao'}), 400
            resultado = servico_saque.solicitar_saque(
                request.usuario_token['sub'],
                valor,
                metodo,
                chave_idempotencia=payload.get('id_cliente'),
                titular=titular,
                chave_pix=chave_pix,
                doacao_valor=doacao_valor,
                doacao_causa=doacao_causa,
            )
            doacao_registrada = resultado.get('doacao')
            if not resultado.get('repetido'):
                dados.salvar_notificacao(
                    request.usuario_token['sub'],
                    f'Saque de R$ {valor:.2f} solicitado com sucesso.',
                    chave_idempotencia=f'saque:{resultado["id"]}',
                )
            carteira_atual = _carteira_json(request.usuario_token['sub'])
            resposta = {
                'saque': {
                    'id': resultado['id'],
                    'valor': float(resultado['valor']),
                    'metodo': resultado['metodo'],
                    'data': resultado['data'],
                    'hora': resultado['hora'],
                    'data_hora': next(
                        item['data_hora']
                        for item in carteira_atual['saques']
                        if item['id'] == resultado['id']
                    ),
                    'status': resultado['status'],
                    'titular': resultado.get('titular') or titular,
                },
                'repetido': bool(resultado.get('repetido')),
                'carteira': carteira_atual,
            }
            if doacao_registrada is not None:
                resposta['doacao'] = doacao_registrada
            return jsonify(resposta), 200 if resultado.get('repetido') else 201
        except (TypeError, ValueError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/relatorios', methods=['GET'])
    @requer_autenticacao_api
    def relatorios_api():
        try:
            resultado = _dados_relatorio()
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400
        metricas = resultado['metricas']
        total = round(
            metricas['peso_reciclado_kg']
            + metricas['peso_reutilizado_kg']
            + metricas['peso_descartado_kg'],
            2,
        )
        taxa_reciclagem = round(
            metricas['peso_reciclado_kg'] / total * 100
            if total else 0.0,
            2,
        )
        destinacao_adequada = round(
            (
                metricas['peso_reciclado_kg']
                + metricas['peso_reutilizado_kg']
            ) / total * 100 if total else 0.0,
            2,
        )
        return jsonify({
            'titulo': metricas['titulo'],
            'gerado_em': metricas['data_geracao'],
            'periodo': resultado['periodo'],
            'metricas': {
                **metricas,
                'peso_total_kg': total,
                'taxa_reciclagem_pct': taxa_reciclagem,
            },
            'finalizadas': [
                {
                    'id': item.id,
                    'cidadao': item.usuario.nome,
                    'peso_kg': round(item.calcular_peso_total(), 2),
                    'impacto_kg': round(item.calcular_impacto_total(), 2),
                    'metodo': (
                        item.metodo_tratamento.obter_nome()
                        if item.metodo_tratamento else None
                    ),
                    'estado': item.estado.obter_nome(),
                    'data': item.data_criacao.isoformat(),
                }
                for item in sorted(
                    resultado['finalizadas'],
                    key=lambda item: item.data_criacao,
                    reverse=True,
                )
            ],
            'pnrs': {
                'disponivel': resultado['pode_exportar'],
                'destinacao_adequada_pct': destinacao_adequada,
                'peso_total_gerenciado_kg': total,
                'solicitacoes_atendidas': len(resultado['finalizadas']),
            },
            'plano': resultado['plano'],
            'pode_exportar': resultado['pode_exportar'],
        })

    @bp.route('/relatorios/exportar.csv', methods=['GET'])
    @requer_autenticacao_api
    def exportar_relatorio_api():
        try:
            resultado = _dados_relatorio()
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400
        if not resultado['pode_exportar']:
            return jsonify({
                'erro': 'Exportacao disponivel nos planos Professional e Enterprise',
                'upgrade': True,
            }), 403
        output = io.StringIO()
        writer = csv.writer(output)
        writer.writerow([
            'ID', 'Cidadao', 'Peso (kg)', 'Impacto CO2 (kg)',
            'Metodo', 'Estado', 'Data',
        ])
        for item in sorted(
            resultado['finalizadas'], key=lambda sol: sol.data_criacao,
            reverse=True,
        ):
            writer.writerow([
                item.id,
                item.usuario.nome,
                f'{item.calcular_peso_total():.2f}',
                f'{item.calcular_impacto_total():.2f}',
                item.metodo_tratamento.obter_nome()
                if item.metodo_tratamento else '',
                item.estado.obter_nome(),
                item.data_criacao.strftime('%d/%m/%Y'),
            ])
        conteudo = '\ufeff' + output.getvalue()
        return Response(
            conteudo,
            mimetype='text/csv; charset=utf-8',
            headers={
                'Content-Disposition': 'attachment; filename=relatorio_ecotech.csv'
            },
        )

    @bp.route('/relatorios/pdf', methods=['GET'])
    @requer_autenticacao_api
    def exportar_relatorio_pdf_api():
        try:
            resultado = _dados_relatorio()
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400
        if not resultado['pode_exportar']:
            return jsonify({
                'erro': 'Exportacao disponivel nos planos Professional e Enterprise',
                'upgrade': True,
            }), 403
        payload_tok = request.usuario_token
        empresa_nome = 'EcoTech · Consolidado Geral'
        empresa_cnpj = None
        if payload_tok['tipo'] == 'empresa':
            emp = dados.buscar_empresa(payload_tok['sub'])
            if emp:
                empresa_nome = emp['razao_social'] or emp['nome']
                empresa_cnpj = emp['cnpj']
        metricas = resultado['metricas']
        peso_total = round(
            metricas['peso_reciclado_kg']
            + metricas['peso_reutilizado_kg']
            + metricas['peso_descartado_kg'],
            2,
        )
        finalizadas = sorted(
            resultado['finalizadas'],
            key=lambda sol: sol.data_criacao,
            reverse=True,
        )
        cats_map: dict[str, dict] = {}
        ops_pdf = []
        for sol in finalizadas:
            raw = dados.buscar_solicitacao(sol.id)
            ops_pdf.append({
                'id': sol.id,
                'cidadao': sol.usuario.nome,
                'peso_kg': round(sol.calcular_peso_total(), 2),
                'estado': sol.estado.obter_nome(),
                'metodo_tratamento': (
                    sol.metodo_tratamento.obter_nome()
                    if sol.metodo_tratamento else None
                ),
                'data_criacao': sol.data_criacao.isoformat(),
                'concluida_em': raw['concluida_em'] if raw else None,
                'mtr_protocolo_sinir': raw['mtr_protocolo_sinir'] if raw else None,
            })
            for item in sol.itens:
                cat_nome = (
                    getattr(item.dispositivo, 'categoria', None)
                    or getattr(item.dispositivo, 'tipo', None)
                    or item.dispositivo.nome
                )
                bucket = cats_map.setdefault(
                    str(cat_nome),
                    {'categoria': str(cat_nome), 'peso_kg': 0.0, 'quantidade': 0},
                )
                bucket['peso_kg'] += float(item.calcular_peso_total())
                bucket['quantidade'] += int(item.quantidade)
        categorias = sorted(
            cats_map.values(), key=lambda c: c['peso_kg'], reverse=True
        )
        pdf_bytes = gerar_relatorio_pnrs_pdf(
            empresa_nome=empresa_nome,
            empresa_cnpj=empresa_cnpj,
            periodo_inicio=resultado['periodo'].get('inicio'),
            periodo_fim=resultado['periodo'].get('fim'),
            resumo={
                'peso_total_kg': peso_total,
                'impacto_evitado_kg': float(metricas.get('impacto_evitado_kg', 0) or 0),
                'total_operacoes': int(metricas.get('total_solicitacoes', len(finalizadas)) or len(finalizadas)),
                'finalizadas': len(finalizadas),
            },
            operacoes=ops_pdf,
            categorias=categorias,
        )
        return Response(
            pdf_bytes,
            mimetype='application/pdf',
            headers={
                'Content-Disposition': 'attachment; filename=relatorio_pnrs_ecotech.pdf'
            },
        )

    @bp.route('/admin/usuarios', methods=['GET', 'POST'])
    @requer_autenticacao_api
    def usuarios_admin_api():
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        if request.method == 'POST':
            payload = request.get_json(silent=True) or {}
            tipo = str(payload.get('tipo', '')).strip()
            nome = str(payload.get('nome', '')).strip()
            email = str(payload.get('email', '')).strip().lower()
            senha = str(payload.get('senha', ''))
            if tipo not in ('cidadao', 'empresa'):
                return jsonify({'erro': 'Selecione cidadao ou empresa'}), 400
            if len(nome) < 3 or '@' not in email:
                return jsonify({'erro': 'Informe nome e e-mail validos'}), 400
            if len(senha) < 6:
                return jsonify({
                    'erro': 'A senha deve ter pelo menos 6 caracteres'
                }), 400
            if any(
                str(item['email']).lower() == email
                for item in dados.buscar_todos_usuarios()
            ):
                return jsonify({'erro': 'Este e-mail ja esta em uso'}), 409
            novo = {'nome': nome, 'email': email}
            if tipo == 'cidadao':
                documento = str(payload.get('cpf', '')).strip()
                if any(
                    ''.join(c for c in str(item.get('cpf') or '') if c.isdigit())
                    == ''.join(c for c in documento if c.isdigit())
                    for item in dados.buscar_todos_cidadaos_admin()
                ):
                    return jsonify({'erro': 'Este CPF ja esta cadastrado'}), 409
                novo['cpf'] = documento
            else:
                documento = str(payload.get('cnpj', '')).strip()
                if any(
                    ''.join(c for c in str(item.get('cnpj') or '') if c.isdigit())
                    == ''.join(c for c in documento if c.isdigit())
                    for item in dados.buscar_todos_empresas_admin()
                ):
                    return jsonify({'erro': 'Este CNPJ ja esta cadastrado'}), 409
                novo['cnpj'] = documento
                novo['razao_social'] = str(
                    payload.get('razao_social', '')
                ).strip()
            try:
                usuario = servico_usuario.criar_usuario(tipo, novo, senha)
            except ValueError as exc:
                return jsonify({'erro': str(exc)}), 400
            except Exception:
                return jsonify({'erro': 'Nao foi possivel cadastrar o usuario'}), 400
            row = (
                dados.buscar_cidadao(usuario.id)
                if tipo == 'cidadao' else dados.buscar_empresa(usuario.id)
            )
            return jsonify(_usuario_admin_json(dict(row), tipo)), 201

        tipo = str(request.args.get('tipo', 'todos')).strip().lower()
        busca = str(request.args.get('busca', '')).strip().lower()
        if tipo not in ('todos', 'cidadao', 'empresa'):
            return jsonify({'erro': 'Tipo de usuario invalido'}), 400
        try:
            pagina = max(1, int(request.args.get('pagina', 1)))
            por_pagina = min(50, max(1, int(request.args.get('por_pagina', 20))))
        except (TypeError, ValueError):
            return jsonify({'erro': 'Paginacao invalida'}), 400
        cidadaos = [dict(item) for item in dados.buscar_todos_cidadaos_admin()]
        empresas = [dict(item) for item in dados.buscar_todos_empresas_admin()]
        busca_digitos = ''.join(c for c in busca if c.isdigit())
        busca_parece_documento = bool(busca_digitos) and all(
            c.isdigit() or c in '.-/ ' for c in busca
        )

        def _combina_busca(raw_item, tipo_item):
            if not busca:
                return True
            doc_raw = str(raw_item.get('cpf' if tipo_item == 'cidadao' else 'cnpj') or '')
            doc_digitos = ''.join(c for c in doc_raw if c.isdigit())
            campos = (
                str(raw_item.get('nome') or '').lower(),
                str(raw_item.get('email') or '').lower(),
                str(raw_item.get('razao_social') or '').lower(),
                doc_raw.lower(),
            )
            if any(busca in campo for campo in campos):
                return True
            if busca_parece_documento and busca_digitos in doc_digitos:
                return True
            return False

        itens = []
        if tipo in ('todos', 'cidadao'):
            itens.extend(
                _usuario_admin_json(item, 'cidadao')
                for item in cidadaos if _combina_busca(item, 'cidadao')
            )
        if tipo in ('todos', 'empresa'):
            itens.extend(
                _usuario_admin_json(item, 'empresa')
                for item in empresas if _combina_busca(item, 'empresa')
            )
        itens.sort(key=lambda item: (not item['ativo'], item['nome'].lower()))
        total = len(itens)
        inicio = (pagina - 1) * por_pagina
        return jsonify({
            'usuarios': itens[inicio:inicio + por_pagina],
            'metricas': {
                'total': len(cidadaos) + len(empresas),
                'cidadaos': len(cidadaos),
                'empresas': len(empresas),
                'ativos': sum(
                    bool(item.get('ativo')) for item in cidadaos + empresas
                ),
                'inativos': sum(
                    not bool(item.get('ativo')) for item in cidadaos + empresas
                ),
            },
            'paginacao': {
                'pagina': pagina,
                'por_pagina': por_pagina,
                'total': total,
                'total_paginas': max(1, (total + por_pagina - 1) // por_pagina),
            },
        })

    @bp.route('/admin/usuarios/<usuario_id>/desativar', methods=['POST'])
    @requer_autenticacao_api
    def desativar_usuario_admin_api(usuario_id):
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        if usuario_id == request.usuario_token['sub']:
            return jsonify({'erro': 'Voce nao pode desativar a propria conta'}), 409
        usuario = dados.buscar_usuario(usuario_id)
        if not usuario:
            return jsonify({'erro': 'Usuario nao encontrado'}), 404
        if usuario['tipo'] == 'administrador':
            return jsonify({'erro': 'Administradores nao podem ser desativados aqui'}), 403
        alterado = dados.desativar_usuario(usuario_id)
        servico_usuario.desativar_no_cache(usuario_id)
        return jsonify({
            'ok': True,
            'ativo': False,
            'repetido': not alterado,
        })

    @bp.route('/admin/despacho', methods=['GET'])
    @requer_autenticacao_api
    def despacho_admin_api():
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        diagnostico = dados.buscar_diagnostico_despacho()
        metricas = dict(diagnostico['metricas'] or {})
        eventos = dict(diagnostico['eventos'] or {})
        tempo = dict(diagnostico['tempo_agendamento'] or {})
        atribuicoes = []
        for row in diagnostico['atribuicoes']:
            item = dict(row)
            empresa = dados.buscar_usuario(item['empresa_responsavel_id'])
            item['empresa_nome'] = empresa['nome'] if empresa else 'Nao identificada'
            atribuicoes.append(item)
        return jsonify({
            'somente_leitura': True,
            'acionavel': True,
            'metricas': {
                **{chave: valor or 0 for chave, valor in metricas.items()},
                'conflitos': eventos.get('conflitos') or 0,
                'sem_empresa': eventos.get('sem_empresa') or 0,
                'falhas_geocodificacao': eventos.get('falhas_geocodificacao') or 0,
                'minutos_atribuicao_ate_agendamento': (
                    tempo.get('minutos_atribuicao_ate_agendamento') or 0
                ),
            },
            'resumo': [dict(item) for item in diagnostico['resumo']],
            'pendentes': [dict(item) for item in diagnostico['pendentes']],
            'destinatarios': [
                dict(item) for item in diagnostico['destinatarios']
            ],
            'atribuicoes': atribuicoes,
            'inconsistencias': dados.buscar_central_inconsistencias(),
        })

    @bp.route('/admin/inconsistencias', methods=['GET'])
    @requer_autenticacao_api
    def admin_inconsistencias_api():
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        return jsonify(dados.buscar_central_inconsistencias())

    @bp.route('/admin/subfaturamento/<alerta_id>/resolver', methods=['POST'])
    @requer_autenticacao_api
    def admin_resolver_subfaturamento_api(alerta_id):
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        payload = request.get_json(silent=True) or {}
        try:
            res = dados.resolver_alerta_subfaturamento(
                alerta_id=alerta_id,
                admin_id=request.usuario_token['sub'],
                nota=str(payload.get('nota', '')),
            )
            return jsonify(res)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404

    @bp.route('/operacoes/<solicitacao_id>/liquidar-repasse', methods=['POST'])
    @requer_autenticacao_api
    def liquidar_repasse_api(solicitacao_id):
        bloqueio = _exigir_operador()
        if bloqueio:
            return bloqueio
        solicitacao, erro = _buscar_operacao_autorizada(solicitacao_id)
        if erro:
            return erro
        try:
            res = dados.liquidar_repasse_coleta(
                solicitacao.id, request.usuario_token['sub']
            )
            return jsonify(res)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/admin/pisos-classe', methods=['GET'])
    @requer_autenticacao_api
    def admin_pisos_classe_api():
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        return jsonify({'classes': dados.listar_pisos_classe()})

    @bp.route('/admin/pisos-classe/<classe>', methods=['PATCH'])
    @requer_autenticacao_api
    def admin_atualizar_piso_classe_api(classe):
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        payload = request.get_json(silent=True) or {}
        try:
            res = dados.atualizar_piso_classe(
                classe=classe,
                piso_reais_por_kg=float(str(payload.get('piso_reais_por_kg', '')).replace(',', '.')),
                taxa_fixa_reais=float(str(payload.get('taxa_fixa_reais', '')).replace(',', '.')),
            )
            return jsonify(res)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except (TypeError, ValueError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/admin/subfaturamento', methods=['GET'])
    @requer_autenticacao_api
    def admin_subfaturamento_api():
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        apenas_abertos = request.args.get('todos', '0') != '1'
        rows = dados.listar_alertas_subfaturamento(apenas_abertos=apenas_abertos)
        return jsonify({
            'alertas': [
                {
                    'id': r['id'],
                    'solicitacao_id': r['solicitacao_id'],
                    'empresa_id': r['empresa_id'],
                    'empresa_nome': r['empresa_nome'],
                    'classe': r['classe'],
                    'valor_proposto_reais': round(int(r['valor_proposto_centavos']) / 100.0, 2),
                    'valor_final_reais': round(int(r['valor_final_centavos']) / 100.0, 2),
                    'mediana_classe_reais': round(int(r['mediana_classe_centavos']) / 100.0, 2),
                    'motivo': r['motivo'],
                    'resolvido': bool(r['resolvido']),
                    'criado_em': r['criado_em'],
                }
                for r in rows
            ],
            'total': len(rows),
        })

    @bp.route('/admin/saques', methods=['GET'])
    @requer_autenticacao_api
    def admin_saques_api():
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        status = str(request.args.get('status') or '').strip() or None
        rows = dados.listar_saques_admin(status=status)
        return jsonify({
            'saques': [
                {
                    'id': r['id'],
                    'usuario_id': r['id_usuario'],
                    'usuario_nome': r['usuario_nome'],
                    'usuario_email': r['usuario_email'],
                    'valor': float(r['valor']),
                    'metodo': r['metodo'],
                    'titular': r['titular'] or '',
                    'chave_pix': r['chave_pix'] or '',
                    'status': r['status'],
                    'data': r['data'],
                    'hora': r['hora'],
                    'criado_em': r['criado_em'],
                    'comprovante_protocolo': r['comprovante_protocolo'],
                    'motivo_rejeicao': r['motivo_rejeicao'],
                }
                for r in rows
            ],
            'total': len(rows),
        })

    @bp.route('/admin/saques/<saque_id>/decisao', methods=['POST'])
    @requer_autenticacao_api
    def admin_decisao_saque_api(saque_id):
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        payload = request.get_json(silent=True) or {}
        try:
            res = dados.atualizar_status_saque_admin(
                saque_id=saque_id,
                admin_id=request.usuario_token['sub'],
                acao=str(payload.get('acao') or ''),
                protocolo=str(payload.get('protocolo') or ''),
                motivo=str(payload.get('motivo') or ''),
            )
            if res.get('status') == 'pago':
                s_row = dados.conn.execute(
                    "SELECT id_usuario, valor FROM saque WHERE id = ?",
                    (saque_id,),
                ).fetchone()
                u_row = dados.buscar_usuario(s_row['id_usuario']) if s_row else None
                if u_row and u_row['email']:
                    notificador_externo.notificar_saque_pago(
                        u_row['email'],
                        float(s_row['valor'] or 0),
                        str(res.get('comprovante_protocolo') or ''),
                    )
                if s_row:
                    notificador_externo.notificar_usuario_push(
                        dados,
                        s_row['id_usuario'],
                        'Saque Pix confirmado',
                        f"Seu saque de R$ {float(s_row['valor'] or 0):.2f} foi pago!",
                        {'tipo': 'saque_pago', 'saque_id': saque_id},
                    )
            return jsonify(res)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/admin/overrides', methods=['GET'])
    @requer_autenticacao_api
    def overrides_admin_api():
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        pendentes = []
        for row in dados.buscar_overrides_pendentes():
            item = dict(row)
            valores = _valores_override(item['id'], item['estado_produto'])
            empresa_id = _empresa_id_solicitacao(item['id'])
            empresa = dados.buscar_usuario(empresa_id) if empresa_id else None
            pendentes.append({
                'solicitacao_id': item['id'],
                'data_criacao': item['data_criacao'],
                'cidadao': item['nome_usuario'],
                'empresa': empresa['nome'] if empresa else 'Nao atribuida',
                'estado_produto': item['estado_produto'],
                'valor_proposto': float(item['valor_proposto'] or 0),
                'justificativa': item['justificativa_valor'] or '',
                **valores,
            })
        return jsonify({'overrides': pendentes, 'total': len(pendentes)})

    @bp.route('/admin/overrides/<solicitacao_id>/decisao', methods=['POST'])
    @requer_autenticacao_api
    def decidir_override_admin_api(solicitacao_id):
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        payload = request.get_json(silent=True) or {}
        decisao = str(payload.get('decisao', '')).strip().lower()
        if decisao not in ('aprovar', 'rejeitar'):
            return jsonify({'erro': 'Decisao deve ser aprovar ou rejeitar'}), 400
        avaliacao = dados.buscar_avaliacao_solicitacao(solicitacao_id)
        if not avaliacao:
            return jsonify({'erro': 'Avaliacao nao encontrada'}), 404
        status_destino = 'aprovado' if decisao == 'aprovar' else 'rejeitado'
        if avaliacao['status_override'] == status_destino:
            return jsonify({
                'ok': True, 'status': status_destino, 'repetido': True,
                'valor': float(avaliacao['valor_proposto'] or 0),
            })
        if avaliacao['status_override'] != 'pendente_doc':
            return jsonify({'erro': 'Override ja possui outra decisao'}), 409
        valores = _valores_override(solicitacao_id, avaliacao['estado_produto'])
        if decisao == 'aprovar':
            alterado = dados.aprovar_override(solicitacao_id)
            valor = float(avaliacao['valor_proposto'] or 0)
        else:
            valor = valores['valor_recalculado']
            alterado = dados.rejeitar_override(solicitacao_id, valor)
        if not alterado:
            return jsonify({'erro': 'Override foi decidido por outro administrador'}), 409
        empresa_id = _empresa_id_solicitacao(solicitacao_id)
        if decisao == 'rejeitar':
            plano = dados.buscar_plano_empresa(empresa_id) if empresa_id else 'free'
            taxa = ServicoDescarte.TAXAS_ECOTECH.get(plano, 0.08)
            dados.reconciliar_override_financeiro(
                solicitacao_id,
                valor,
                taxa,
                servico_saque.TAXA_REAIS_POR_PONTO,
                empresa_id,
            )
        if empresa_id:
            dados.salvar_notificacao(
                empresa_id,
                f'Override da operacao {solicitacao_id[:8]} foi {status_destino}.',
                chave_idempotencia=f'override:{solicitacao_id}:{status_destino}',
            )
        return jsonify({
            'ok': True,
            'status': status_destino,
            'repetido': False,
            'valor': valor,
        })

    @bp.route('/admin/precos', methods=['GET', 'PATCH'])
    @requer_autenticacao_api
    def precos_admin_api():
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        if request.method == 'PATCH':
            payload = request.get_json(silent=True) or {}
            subcategoria = str(payload.get('subcategoria', '')).strip()
            atual = dados.buscar_preco_subcategoria(subcategoria)
            if not atual:
                return jsonify({'erro': 'Subcategoria nao encontrada'}), 404
            try:
                valor_base = float(str(payload.get('valor_base', '')).replace(',', '.'))
                valor_minimo = float(
                    str(payload.get('valor_minimo', '')).replace(',', '.')
                )
            except (TypeError, ValueError):
                return jsonify({'erro': 'Informe valores numericos validos'}), 400
            if valor_base <= 0 or valor_minimo < 0:
                return jsonify({
                    'erro': 'Valor base deve ser positivo e minimo nao pode ser negativo'
                }), 400
            if valor_minimo >= valor_base:
                return jsonify({
                    'erro': 'Valor minimo deve ser menor que o valor base'
                }), 400
            dados.atualizar_preco_subcategoria(
                subcategoria, valor_base, valor_minimo
            )
        precos = []
        for row in dados.buscar_tabela_precos():
            item = dict(row)
            base = float(item['valor_base_funcionando'])
            precos.append({
                'subcategoria': item['subcategoria'],
                'categoria': item['categoria'],
                'valor_base': base,
                'valor_minimo': float(item['valor_minimo_sucata']),
                'limite_override': round(base * 1.5, 2),
            })
        return jsonify({'precos': precos})

    @bp.route('/planos', methods=['GET'])
    @requer_autenticacao_api
    def planos_api():
        payload = request.usuario_token
        if payload['tipo'] != 'empresa':
            return jsonify({'erro': 'Planos estao disponiveis apenas para empresas'}), 403
        gw = _obter_gateway_pagamento()
        plano_atual = dados.buscar_plano_empresa(payload['sub'])
        return jsonify({
            'plano_atual': plano_atual,
            'feature_flags': recursos_do_plano(plano_atual),
            'planos': listar_planos(),
            'ambiente_demonstracao': not gw.configurado,
            'gateway_ativo': gw.configurado,
            'gateway_provedor': gw.provedor if gw.configurado else None,
            'gateway_ambiente': gw.ambiente,
            'assinatura_atual': dados.buscar_assinatura_atual_empresa(payload['sub']),
        })

    @bp.route('/planos/alterar', methods=['POST'])
    @requer_autenticacao_api
    def alterar_plano_api():
        payload = request.usuario_token
        if payload['tipo'] != 'empresa':
            return jsonify({'erro': 'Planos estao disponiveis apenas para empresas'}), 403
        corpo = request.get_json(silent=True) or {}
        plano_id = str(corpo.get('plano', '')).strip().lower()
        plano_obj = buscar_plano(plano_id)
        if plano_obj is None:
            return jsonify({'erro': 'Plano invalido'}), 400
        gw = _obter_gateway_pagamento()
        if plano_id != 'free' and gw.configurado:
            return jsonify({
                'erro': 'Este plano exige assinatura pelo checkout de pagamento.',
                'requer_checkout': True,
            }), 402
        plano_anterior = dados.buscar_plano_empresa(payload['sub'])
        repetido = plano_anterior == plano_id
        if plano_id == 'free' and gw.configurado:
            assinatura = dados.buscar_assinatura_atual_empresa(payload['sub'])
            if assinatura and assinatura.get('psp_subscription_id') and assinatura.get('status') in ('ativa', 'pendente'):
                try:
                    gw.cancelar_assinatura(assinatura['psp_subscription_id'])
                except Exception:
                    pass
                dados.atualizar_assinatura_por_webhook(
                    psp_subscription_id=assinatura['psp_subscription_id'],
                    novo_status='cancelada',
                    rebaixar_para_free=True,
                )
        if not repetido:
            dados.atualizar_plano_empresa(payload['sub'], plano_id)
        return jsonify({
            'ok': True,
            'plano_anterior': plano_anterior,
            'plano_atual': plano_id,
            'repetido': repetido,
            'feature_flags': recursos_do_plano(plano_id),
            'planos': listar_planos(),
            'ambiente_demonstracao': not gw.configurado,
            'gateway_ativo': gw.configurado,
            'assinatura_atual': dados.buscar_assinatura_atual_empresa(payload['sub']),
        })

    @bp.route('/planos/checkout', methods=['POST'])
    @requer_autenticacao_api
    def checkout_plano_api():
        payload = request.usuario_token
        if payload['tipo'] != 'empresa':
            return jsonify({'erro': 'Planos estao disponiveis apenas para empresas'}), 403
        gw = _obter_gateway_pagamento()
        if not gw.configurado:
            return jsonify({
                'erro': 'Gateway de pagamentos nao configurado neste ambiente.'
            }), 503
        corpo = request.get_json(silent=True) or {}
        plano_id = str(corpo.get('plano', '')).strip().lower()
        plano_obj = buscar_plano(plano_id)
        if plano_obj is None or float(plano_obj.get('preco_mensal') or 0) <= 0:
            return jsonify({'erro': 'Selecione um plano pago valido (professional ou enterprise).'}), 400
        billing_type = str(corpo.get('forma_pagamento') or 'PIX').strip().upper()
        empresa_row = dados.buscar_empresa(payload['sub'])
        usuario_row = dados.buscar_usuario(payload['sub'])
        if not empresa_row or not usuario_row:
            return jsonify({'erro': 'Empresa nao encontrada'}), 404
        try:
            customer_existente = dados.buscar_psp_customer_empresa(payload['sub'], gw.provedor)
            customer_id = gw.garantir_cliente(
                empresa_id=payload['sub'],
                nome=empresa_row['razao_social'] or usuario_row['nome'],
                email=usuario_row['email'],
                cnpj=empresa_row['cnpj'],
                customer_id_existente=customer_existente,
            )
            checkout = gw.criar_assinatura_plano(
                customer_id=customer_id,
                plano_id=plano_id,
                nome_plano=plano_obj['nome'],
                valor_mensal=float(plano_obj['preco_mensal']),
                external_reference=f"plano:{payload['sub']}:{plano_id}",
                billing_type=billing_type,
            )
            assinatura = dados.registrar_assinatura_checkout(
                empresa_id=payload['sub'],
                plano_id=plano_id,
                valor_mensal_centavos=int(round(float(plano_obj['preco_mensal']) * 100)),
                provedor=gw.provedor,
                psp_customer_id=checkout['psp_customer_id'],
                psp_subscription_id=checkout['psp_subscription_id'],
                psp_payment_id=checkout.get('psp_payment_id'),
                invoice_url=checkout.get('invoice_url'),
                pix_copia_cola=checkout.get('pix_copia_cola'),
                status=checkout.get('status') or 'pendente',
            )
        except (ValueError, RuntimeError) as exc:
            return jsonify({'erro': str(exc)}), 400
        return jsonify({
            'ok': True,
            'checkout': {
                **checkout,
                'plano_id': plano_id,
                'plano_nome': plano_obj['nome'],
                'valor_mensal': float(plano_obj['preco_mensal']),
            },
            'assinatura': assinatura,
        }), 201

    @bp.route('/admin/saques/<saque_id>/disparar-pix', methods=['POST'])
    @requer_autenticacao_api
    def admin_disparar_pix_saque_api(saque_id):
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        gw = _obter_gateway_pagamento()
        if not gw.configurado:
            return jsonify({'erro': 'Gateway Pix Asaas nao configurado neste ambiente.'}), 503
        saque_row = dados.buscar_saque_por_id(saque_id)
        if not saque_row:
            return jsonify({'erro': 'Saque nao encontrado.'}), 404
        status_atual = str(saque_row.get('status') or '').lower()
        if status_atual not in ('pendente', 'em_analise'):
            return jsonify({'erro': f'Saque em status "{status_atual}" nao pode ser enviado ao Pix.'}), 409
        if saque_row.get('psp_transfer_id'):
            return jsonify({'erro': 'Transferencia Pix ja foi disparada para este saque.'}), 409
        chave_pix = str(saque_row.get('chave_pix') or '').strip()
        if not chave_pix:
            return jsonify({'erro': 'Saque sem chave Pix cadastrada.'}), 400
        valor_reais = round(int(saque_row.get('valor_centavos') or 0) / 100.0, 2) or float(saque_row.get('valor') or 0)
        try:
            if status_atual == 'pendente':
                dados.atualizar_status_saque_admin(
                    saque_id=saque_id,
                    admin_id=request.usuario_token['sub'],
                    acao='analisar',
                )
            transfer = gw.transferir_pix(
                valor_reais=valor_reais,
                chave_pix=chave_pix,
                descricao=f'EcoTech Saque #{saque_id[:8]}',
                external_reference=f'saque:{saque_id}',
            )
            dados.vincular_transferencia_pix_saque(
                saque_id,
                provedor=gw.provedor,
                psp_transfer_id=transfer['transfer_id'],
                psp_status=transfer['status'],
            )
            resultado_ledger = None
            if transfer['status'] == 'DONE':
                resultado_ledger = dados.atualizar_status_saque_admin(
                    saque_id=saque_id,
                    admin_id=request.usuario_token['sub'],
                    acao='pagar',
                    protocolo=transfer['protocolo'],
                )
                u_row = dados.buscar_usuario(saque_row['id_usuario'])
                if u_row and u_row['email']:
                    notificador_externo.notificar_saque_pago(
                        u_row['email'], valor_reais, transfer['protocolo']
                    )
                notificador_externo.notificar_usuario_push(
                    dados,
                    saque_row['id_usuario'],
                    'Saque Pix confirmado',
                    f'Seu saque de R$ {valor_reais:.2f} foi pago!',
                    {'tipo': 'saque_pago', 'saque_id': saque_id},
                )
        except (ValueError, RuntimeError) as exc:
            return jsonify({'erro': str(exc)}), 400
        return jsonify({
            'ok': True,
            'saque_id': saque_id,
            'transferencia': transfer,
            'ledger': resultado_ledger,
        }), 200

    @bp.route('/webhooks/asaas', methods=['POST'])
    def webhook_asaas_api():
        gw = _obter_gateway_pagamento()
        token_recebido = (
            request.headers.get('asaas-access-token')
            or request.headers.get('Asaas-Access-Token')
            or ''
        )
        if not gw.validar_webhook(token_recebido):
            return jsonify({'erro': 'Token de webhook invalido'}), 401
        corpo = request.get_json(silent=True) or {}
        tipo_evento = str(corpo.get('event') or '').strip().upper()
        if not tipo_evento:
            return jsonify({'erro': 'Evento de webhook ausente'}), 400

        pagamento = corpo.get('payment') or {}
        assinatura_ev = corpo.get('subscription') or {}
        transferencia = corpo.get('transfer') or {}
        entidade_id = (
            corpo.get('id')
            or pagamento.get('id')
            or transferencia.get('id')
            or assinatura_ev.get('id')
            or 'sem_id'
        )
        evento_id = f"{tipo_evento}:{entidade_id}"
        ref_externa = (
            pagamento.get('externalReference')
            or transferencia.get('externalReference')
            or assinatura_ev.get('externalReference')
            or ''
        )

        novo = dados.registrar_webhook_idempotente(
            evento_id=evento_id,
            provedor='asaas',
            tipo_evento=tipo_evento,
            referencia_externa=str(ref_externa or ''),
            payload=corpo,
        )
        if not novo:
            return jsonify({'ok': True, 'repetido': True}), 200

        acao_executada = 'ignorado'
        if tipo_evento in ('PAYMENT_CONFIRMED', 'PAYMENT_RECEIVED'):
            sub_id = str(pagamento.get('subscription') or '').strip() or None
            pay_id = str(pagamento.get('id') or '').strip() or None
            atualizada = dados.atualizar_assinatura_por_webhook(
                psp_subscription_id=sub_id,
                psp_payment_id=pay_id,
                novo_status='ativa',
                ativar_plano=True,
            )
            if atualizada:
                acao_executada = f"plano_ativado:{atualizada['plano_id']}"
                dados.salvar_notificacao(
                    atualizada['empresa_id'],
                    f"Assinatura do plano {atualizada['plano_id'].title()} confirmada com sucesso!",
                    chave_idempotencia=f'webhook:{evento_id}',
                )
        elif tipo_evento in ('PAYMENT_OVERDUE', 'SUBSCRIPTION_DELETED', 'SUBSCRIPTION_INACTIVATED'):
            sub_id = str(pagamento.get('subscription') or assinatura_ev.get('id') or '').strip() or None
            pay_id = str(pagamento.get('id') or '').strip() or None
            rebaixar = tipo_evento != 'PAYMENT_OVERDUE'
            atualizada = dados.atualizar_assinatura_por_webhook(
                psp_subscription_id=sub_id,
                psp_payment_id=pay_id,
                novo_status='inadimplente' if tipo_evento == 'PAYMENT_OVERDUE' else 'cancelada',
                rebaixar_para_free=rebaixar,
            )
            if atualizada:
                acao_executada = 'plano_rebaixado_free' if rebaixar else 'assinatura_inadimplente'
        elif tipo_evento == 'TRANSFER_DONE':
            tid = str(transferencia.get('id') or '').strip()
            saque_row = dados.buscar_saque_por_psp_transfer(tid) if tid else None
            if saque_row and str(saque_row.get('status') or '').lower() in ('pendente', 'em_analise'):
                protocolo = str(transferencia.get('endToEndIdentifier') or tid)
                dados.vincular_transferencia_pix_saque(
                    saque_row['id'], provedor='asaas', psp_transfer_id=tid, psp_status='DONE'
                )
                dados.atualizar_status_saque_admin(
                    saque_id=saque_row['id'],
                    admin_id='webhook:asaas',
                    acao='pagar',
                    protocolo=protocolo,
                )
                valor_r = round(int(saque_row.get('valor_centavos') or 0) / 100.0, 2) or float(saque_row.get('valor') or 0)
                u_row = dados.buscar_usuario(saque_row['id_usuario'])
                if u_row and u_row['email']:
                    notificador_externo.notificar_saque_pago(u_row['email'], valor_r, protocolo)
                notificador_externo.notificar_usuario_push(
                    dados,
                    saque_row['id_usuario'],
                    'Saque Pix confirmado',
                    f'Seu saque de R$ {valor_r:.2f} foi pago!',
                    {'tipo': 'saque_pago', 'saque_id': saque_row['id']},
                )
                acao_executada = f"saque_pago:{saque_row['id']}"
        elif tipo_evento in ('TRANSFER_FAILED', 'TRANSFER_CANCELLED'):
            tid = str(transferencia.get('id') or '').strip()
            saque_row = dados.buscar_saque_por_psp_transfer(tid) if tid else None
            if saque_row and str(saque_row.get('status') or '').lower() in ('pendente', 'em_analise'):
                motivo = str(transferencia.get('failReason') or 'Transferencia Pix rejeitada pelo PSP.')
                dados.vincular_transferencia_pix_saque(
                    saque_row['id'], provedor='asaas', psp_transfer_id=tid, psp_status=tipo_evento
                )
                dados.atualizar_status_saque_admin(
                    saque_id=saque_row['id'],
                    admin_id='webhook:asaas',
                    acao='estornar',
                    motivo=motivo,
                )
                acao_executada = f"saque_estornado:{saque_row['id']}"

        return jsonify({'ok': True, 'repetido': False, 'acao': acao_executada}), 200

    @bp.route('/operacoes', methods=['GET'])
    @requer_autenticacao_api
    def operacoes_api():
        bloqueio = _exigir_operador()
        if bloqueio:
            return bloqueio
        solicitacoes = _solicitacoes_do_usuario(
            request.usuario_token['sub'], request.usuario_token['tipo']
        )
        estatisticas = servico_descarte.calcular_stats_estados(solicitacoes)
        estado = str(request.args.get('estado', '')).strip().lower()
        busca = str(request.args.get('busca', '')).strip().lower()
        if estado == 'finalizadas':
            solicitacoes = [
                item for item in solicitacoes
                if item.estado.obter_nome().lower() in {'reciclado', 'reutilizado', 'descartado'}
            ]
        elif estado:
            solicitacoes = [
                item for item in solicitacoes
                if item.estado.obter_nome().lower() == estado
            ]
        if busca:
            solicitacoes = [
                item for item in solicitacoes
                if busca in item.id.lower()
                or busca in item.usuario.nome.lower()
                or busca in (_nome_empresa_solicitacao(item) or '').lower()
                or busca in (item.ponto_coleta.nome if item.ponto_coleta else '').lower()
            ]
        solicitacoes.sort(key=lambda item: item.data_criacao, reverse=True)
        try:
            pagina = max(1, int(request.args.get('pagina', 1)))
            por_pagina = min(50, max(1, int(request.args.get('por_pagina', 20))))
        except (TypeError, ValueError):
            return jsonify({'erro': 'Paginacao invalida'}), 400
        total = len(solicitacoes)
        inicio = (pagina - 1) * por_pagina
        return jsonify({
            'operacoes': [
                _resumo_operacao(item)
                for item in solicitacoes[inicio:inicio + por_pagina]
            ],
            'estatisticas': estatisticas,
            'paginacao': {
                'pagina': pagina,
                'por_pagina': por_pagina,
                'total': total,
                'total_paginas': max(1, (total + por_pagina - 1) // por_pagina),
            },
        })

    @bp.route('/operacoes/<solicitacao_id>', methods=['GET'])
    @requer_autenticacao_api
    def operacao_api(solicitacao_id):
        bloqueio = _exigir_operador()
        if bloqueio:
            return bloqueio
        solicitacao, erro = _buscar_operacao_autorizada(solicitacao_id)
        if erro:
            return erro
        return jsonify(_detalhes_operacao(solicitacao))

    @bp.route('/operacoes/<solicitacao_id>/peso', methods=['POST'])
    @requer_autenticacao_api
    def peso_operacao_api(solicitacao_id):
        bloqueio = _exigir_operador()
        if bloqueio:
            return bloqueio
        solicitacao, erro = _buscar_operacao_autorizada(solicitacao_id)
        if erro:
            return erro
        if solicitacao.estado.obter_nome() != 'Solicitado':
            return jsonify({
                'erro': 'O peso deve ser aferido no recebimento da solicitacao'
            }), 409
        try:
            agora = datetime.now().isoformat(timespec='seconds')
            foto = _foto_recebimento()
            if request.content_type and 'multipart/form-data' in request.content_type:
                peso_raw = request.form.get('peso_kg', '')
                justificativa = request.form.get('justificativa', '')
                foto_id = str(uuid.uuid4()) if foto else request.form.get('foto_id') or None
            else:
                payload = request.get_json(silent=True) or {}
                peso_raw = payload.get('peso_kg', '')
                justificativa = str(payload.get('justificativa', '') or '')
                foto_id = payload.get('foto_id') or None

            with dados.transacao_imediata():
                if foto:
                    dados.salvar_foto_solicitacao(foto_id, solicitacao.id, *foto, agora)
                res = dados.registrar_pesagem_auditada(
                    solicitacao_id=solicitacao.id,
                    peso_aferido_kg=float(str(peso_raw).replace(',', '.')),
                    autor_id=request.usuario_token['sub'],
                    autor_tipo=request.usuario_token['tipo'],
                    justificativa=justificativa,
                    foto_id=foto_id,
                    agora=agora,
                )
            solicitacao.confirmar_peso(res['peso_confirmado_kg'])
            return jsonify(res)
        except (TypeError, ValueError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/solicitacoes/<solicitacao_id>/peso/responder', methods=['POST'])
    @requer_autenticacao_api
    def responder_pesagem_api(solicitacao_id):
        bloqueio = _exigir_cidadao()
        if bloqueio:
            return bloqueio
        payload = request.get_json(silent=True) or {}
        try:
            res = dados.responder_pesagem_cidadao(
                solicitacao_id=solicitacao_id,
                cidadao_id=request.usuario_token['sub'],
                decisao=str(payload.get('decisao') or ''),
                motivo=str(payload.get('motivo') or ''),
            )
            if res.get('status_peso') == 'em_disputa':
                s_raw = dados.buscar_solicitacao(solicitacao_id)
                emp_id = s_raw['empresa_responsavel_id'] if s_raw else None
                if not emp_id and s_raw and s_raw['id_ponto_coleta']:
                    p_row = dados.buscar_ponto_coleta(s_raw['id_ponto_coleta'])
                    emp_id = p_row['id_empresa'] if p_row else None
                u_emp = dados.buscar_usuario(emp_id) if emp_id else None
                if u_emp and u_emp['email']:
                    notificador_externo.notificar_disputa_peso(
                        u_emp['email'],
                        solicitacao_id,
                        str(payload.get('motivo') or ''),
                    )
                if emp_id:
                    notificador_externo.notificar_usuario_push(
                        dados,
                        emp_id,
                        'Disputa de peso aberta',
                        f'Operação #{solicitacao_id[:8]} pausada para análise de pesagem.',
                        {'tipo': 'disputa_peso', 'solicitacao_id': solicitacao_id},
                    )
            return jsonify(res)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/admin/disputas-peso/<solicitacao_id>/resolver', methods=['POST'])
    @requer_autenticacao_api
    def resolver_disputa_peso_api(solicitacao_id):
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        payload = request.get_json(silent=True) or {}
        try:
            peso_final = float(str(payload.get('peso_final_kg', '')).replace(',', '.'))
            res = dados.resolver_disputa_peso_admin(
                solicitacao_id=solicitacao_id,
                admin_id=request.usuario_token['sub'],
                peso_final_kg=peso_final,
                justificativa=str(payload.get('justificativa') or ''),
            )
            solicitacao = servico_descarte.obter_solicitacao(solicitacao_id)
            if solicitacao is not None:
                solicitacao.confirmar_peso(res['peso_confirmado_kg'])
            return jsonify(res)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except (TypeError, ValueError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/operacoes/<solicitacao_id>/avancar', methods=['POST'])
    @requer_autenticacao_api
    def avancar_operacao_api(solicitacao_id):
        bloqueio = _exigir_operador()
        if bloqueio:
            return bloqueio
        solicitacao, erro = _buscar_operacao_autorizada(solicitacao_id)
        if erro:
            return erro
        if not solicitacao.estado.pode_avancar():
            return jsonify({'erro': 'A operacao ja esta em estado final'}), 409
        raw_disputa = dados.buscar_solicitacao(solicitacao.id)
        if solicitacao.estado.obter_nome() == 'Solicitado' and raw_disputa['entrega_token_qr']:
            return jsonify({'erro': 'Confirme a entrega com o QR Code ou código de contingência.'}), 409
        if solicitacao.estado.obter_nome() == 'Em Processamento' and raw_disputa:
            status_peso_atual = str(raw_disputa['status_peso'] or '').lower()
            if status_peso_atual == 'em_disputa':
                return jsonify({
                    'erro': 'Operação pausada por disputa de peso aguardando decisão administrativa.'
                }), 409
            if dados.tem_pesagem_divergente_pendente(solicitacao.id):
                return jsonify({
                    'erro': (
                        'Aguardando aprovação ou contestação de peso pelo cidadão '
                        '(divergência >= 20%).'
                    )
                }), 409
        operador = _usuario_token_dict()
        if operador['tipo'] == 'empresa' and dados.buscar_plano_empresa(
            operador['id']
        ) == 'free':
            agora = datetime.now()
            processadas = sum(
                1 for item in _solicitacoes_do_usuario(
                    operador['id'], operador['tipo']
                )
                if item.estado.obter_nome() not in ('Solicitado', 'Buscando Empresa', 'Cancelado')
                and item.data_criacao.year == agora.year
                and item.data_criacao.month == agora.month
            )
            if processadas >= 30:
                return jsonify({
                    'erro': 'Limite mensal do plano atingido',
                    'upgrade': True,
                }), 403
        payload = request.get_json(silent=True) or {}
        estado_anterior = solicitacao.estado.obter_nome()
        try:
            if estado_anterior == 'Solicitado' and solicitacao.peso_confirmado_kg is None:
                peso = dados.confirmar_peso_solicitacao(
                    solicitacao.id,
                    str(payload.get('peso_kg', '')).replace(',', '.'),
                    operador['id'], datetime.now().isoformat(timespec='seconds'),
                )
                solicitacao.confirmar_peso(peso)
                dados.salvar_historico_rastreamento(
                    solicitacao.id, f'Peso aferido no recebimento: {peso:g} kg'
                )
            if estado_anterior == 'Em Processamento':
                _registrar_avaliacao(solicitacao, payload)
            if estado_anterior == 'Em Processamento':
                estado_previo = solicitacao._estado
                try:
                    solicitacao.avancar_estado()
                    empresa_id, plano_emp = _finalizar_solicitacao_atomica(
                        solicitacao, operador, estado_anterior
                    )
                except Exception:
                    solicitacao._estado = estado_previo
                    raise
            else:
                servico_descarte.avancar_estado_solicitacao(solicitacao)
                empresa_id, plano_emp = None, None
        except (TypeError, ValueError) as exc:
            return jsonify({'erro': str(exc)}), 400

        novo_estado = solicitacao.estado.obter_nome()
        if estado_anterior != 'Em Processamento':
            dados.salvar_historico_rastreamento(
                solicitacao.id,
                f'Operação avançou de {estado_anterior} para {novo_estado}',
            )
        dados.salvar_notificacao(
            solicitacao.usuario.id,
            f'Sua solicitacao foi atualizada para: {novo_estado}.',
            chave_idempotencia=f'estado:{solicitacao.id}:{novo_estado}',
        )
        if novo_estado in estados_finais and empresa_id and plano_emp in ('professional', 'enterprise'):
            dados.salvar_notificacao(
                empresa_id,
                f'MTR disponivel para a operacao {solicitacao.id[:8]}.',
                chave_idempotencia=f'mtr:{solicitacao.id}:disponivel',
            )
        return jsonify({
            'novo_estado': novo_estado,
            'pode_avancar': solicitacao.estado.pode_avancar(),
            'operacao': _detalhes_operacao(solicitacao),
        })

    @bp.route('/empresa/cadastro-operacional', methods=['GET', 'PUT'])
    @requer_autenticacao_api
    def cadastro_operacional_empresa_api():
        bloqueio = _exigir_operador()
        if bloqueio:
            return bloqueio
        operador = _usuario_token_dict()
        if operador['tipo'] == 'empresa':
            empresa_id = operador['id']
        else:
            payload_tmp = request.get_json(silent=True) or {}
            empresa_id = (
                request.args.get('empresa_id')
                or payload_tmp.get('empresa_id')
                or ''
            ).strip()
            if not empresa_id:
                return jsonify({'erro': 'Informe empresa_id'}), 400
        if request.method == 'GET':
            return jsonify(dados.avaliar_prontidao_mtr(empresa_id))
        payload = request.get_json(silent=True) or {}
        homologado = (
            bool(payload['homologado_admin'])
            if operador['tipo'] == 'administrador' and 'homologado_admin' in payload
            else None
        )
        try:
            res = dados.salvar_cadastro_operacional(
                empresa_id, payload, homologado_admin=homologado
            )
            return jsonify(res)
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except (TypeError, ValueError) as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/operacoes/<solicitacao_id>/mtr/sinir', methods=['POST'])
    @requer_autenticacao_api
    def registrar_sinir_operacao_api(solicitacao_id):
        bloqueio = _exigir_operador()
        if bloqueio:
            return bloqueio
        operador = _usuario_token_dict()
        if operador['tipo'] == 'empresa' and dados.buscar_plano_empresa(
            operador['id']
        ) == 'free':
            return jsonify({
                'erro': 'MTR e protocolo SINIR disponiveis nos planos Professional e Enterprise',
                'upgrade': True,
            }), 403
        solicitacao, erro = _buscar_operacao_autorizada(solicitacao_id)
        if erro:
            return erro
        payload = request.get_json(silent=True) or {}
        try:
            res = dados.registrar_protocolo_sinir(
                solicitacao.id,
                str(payload.get('protocolo_sinir', '') or payload.get('protocolo', '')),
                empresa_id=operador['id'] if operador['tipo'] == 'empresa' else None,
                is_admin=operador['tipo'] == 'administrador',
            )
            return jsonify({
                **res,
                'operacao': _detalhes_operacao(solicitacao),
            })
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except PermissionError as exc:
            return jsonify({'erro': str(exc)}), 403
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400

    @bp.route('/operacoes/<solicitacao_id>/mtr', methods=['GET'])
    @requer_autenticacao_api
    def mtr_operacao_api(solicitacao_id):
        bloqueio = _exigir_operador()
        if bloqueio:
            return bloqueio
        operador = _usuario_token_dict()
        if operador['tipo'] == 'empresa' and dados.buscar_plano_empresa(
            operador['id']
        ) == 'free':
            return jsonify({
                'erro': 'MTR disponivel nos planos Professional e Enterprise'
            }), 403
        solicitacao, erro = _buscar_operacao_autorizada(solicitacao_id)
        if erro:
            return erro
        if solicitacao.estado.obter_nome() not in estados_finais:
            return jsonify({
                'erro': 'MTR disponivel apenas apos a finalizacao da operacao'
            }), 400
        raw = dados.buscar_solicitacao(solicitacao.id)
        empresa_id = raw['empresa_responsavel_id']
        if not empresa_id and raw['id_ponto_coleta']:
            ponto = dados.buscar_ponto_coleta(raw['id_ponto_coleta'])
            empresa_id = ponto['id_empresa'] if ponto else None
        empresa = dados.buscar_empresa(empresa_id) if empresa_id else None
        base = (
            dados.buscar_base_operacional(raw['base_operacional_id'])
            if raw['base_operacional_id'] else None
        )
        pront = dados.avaliar_prontidao_mtr(empresa_id) if empresa_id else None
        proto_sinir = raw['mtr_protocolo_sinir']
        solicitacao._mtr_registro = dict(raw)
        solicitacao._mtr_empresa = dict(empresa) if empresa else {}
        solicitacao._mtr_base = dict(base) if base else {}
        mtr_status_hdr = (
            'emitido_sinir'
            if proto_sinir
            else (pront['status'] if pront else 'rascunho')
        )
        numero = f'MTR-{solicitacao.id[:8].upper()}'
        return Response(
            gerar_mtr(
                solicitacao,
                cadastro_operacional=pront['cadastro'] if pront else None,
                prontidao_mtr=pront,
                protocolo_sinir=proto_sinir,
            ),
            mimetype='application/pdf',
            headers={
                'Content-Disposition': f'attachment; filename={numero}.pdf',
                'X-MTR-Status': mtr_status_hdr,
            },
        )

    @bp.route('/solicitacoes/<solicitacao_id>/cdf', methods=['GET'])
    @requer_autenticacao_api
    def cdf_solicitacao_api(solicitacao_id):
        usuario = _usuario_token_dict()
        solicitacao = servico_descarte.obter_solicitacao(solicitacao_id)
        if not solicitacao:
            return jsonify({'erro': 'Solicitacao nao encontrada'}), 404
        raw = dados.buscar_solicitacao(solicitacao.id)
        if not usuario_pode_visualizar_solicitacao(usuario, solicitacao, dados):
            return jsonify({'erro': 'Sem permissao para visualizar este certificado'}), 403
        if solicitacao.estado.obter_nome() not in estados_finais:
            return jsonify({
                'erro': 'Certificado de Destinacao Final disponivel apenas apos a conclusao da operacao'
            }), 400
        empresa_id = raw['empresa_responsavel_id'] if raw else None
        if not empresa_id and raw and raw['id_ponto_coleta']:
            ponto = dados.buscar_ponto_coleta(raw['id_ponto_coleta'])
            empresa_id = ponto['id_empresa'] if ponto else None
        empresa = dados.buscar_empresa(empresa_id) if empresa_id else None
        base = (
            dados.buscar_base_operacional(raw['base_operacional_id'])
            if raw and raw['base_operacional_id'] else None
        )
        pront = dados.avaliar_prontidao_mtr(empresa_id) if empresa_id else None
        proto_sinir = raw['mtr_protocolo_sinir'] if raw else None
        solicitacao._mtr_registro = dict(raw) if raw else {}
        solicitacao._mtr_empresa = dict(empresa) if empresa else {}
        solicitacao._mtr_base = dict(base) if base else {}
        numero = f'CDF-{solicitacao.id[:8].upper()}'
        return Response(
            gerar_cdf(
                solicitacao,
                cadastro_operacional=pront['cadastro'] if pront else None,
                protocolo_sinir=proto_sinir,
            ),
            mimetype='application/pdf',
            headers={
                'Content-Disposition': f'attachment; filename={numero}.pdf',
            },
        )

    @bp.route('/catalogo', methods=['GET'])
    @requer_autenticacao_api
    def obter_catalogo_api():
        busca = (request.args.get('q') or '').strip()
        categoria = (request.args.get('categoria') or '').strip()
        return jsonify(
            montar_catalogo_produtos(
                dados,
                busca=busca,
                categoria=categoria,
            )
        ), 200

    servico_gamificacao = ServicoGamificacao(dados, servico_descarte)

    @bp.route('/gamificacao', methods=['GET'])
    @requer_autenticacao_api
    def obter_gamificacao_api():
        bloqueio = _exigir_cidadao()
        if bloqueio:
            return bloqueio
        usuario = _usuario_token_dict()
        return jsonify(servico_gamificacao.obter_painel(usuario['id'])), 200

    @bp.route('/gamificacao/checkin', methods=['POST'])
    @requer_autenticacao_api
    def checkin_gamificacao_api():
        bloqueio = _exigir_cidadao()
        if bloqueio:
            return bloqueio
        usuario = _usuario_token_dict()
        try:
            resultado = servico_gamificacao.realizar_checkin(usuario['id'])
        except FileExistsError as exc:
            return jsonify({'erro': str(exc)}), 409
        return jsonify(resultado), 200

    @bp.route('/gamificacao/missoes/<codigo_missao>/resgatar', methods=['POST'])
    @requer_autenticacao_api
    def resgatar_missao_gamificacao_api(codigo_missao):
        bloqueio = _exigir_cidadao()
        if bloqueio:
            return bloqueio
        usuario = _usuario_token_dict()
        try:
            resultado = servico_gamificacao.resgatar_missao(
                usuario['id'], codigo_missao
            )
        except KeyError as exc:
            return jsonify({'erro': str(exc).strip("'")}), 404
        except FileExistsError as exc:
            return jsonify({'erro': str(exc)}), 409
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400
        return jsonify(resultado), 200

    @bp.route('/gamificacao/recompensas/<codigo_recompensa>/resgatar', methods=['POST'])
    @requer_autenticacao_api
    def resgatar_recompensa_gamificacao_api(codigo_recompensa):
        bloqueio = _exigir_cidadao()
        if bloqueio:
            return bloqueio
        usuario = _usuario_token_dict()
        try:
            payload = request.get_json(silent=True) or {}
            resultado = servico_gamificacao.resgatar_recompensa(
                usuario['id'], codigo_recompensa, payload.get('id_cliente', '')
            )
        except KeyError as exc:
            return jsonify({'erro': str(exc).strip("'")}), 404
        except FileExistsError as exc:
            return jsonify({'erro': str(exc)}), 409
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400
        return jsonify(resultado), 200 if resultado['resgate'].get('repetido') else 201

    @bp.route('/doacoes', methods=['GET', 'POST'])
    @requer_autenticacao_api
    def doacoes_api():
        bloqueio = _exigir_cidadao()
        if bloqueio:
            return bloqueio
        usuario = _usuario_token_dict()
        if request.method == 'GET':
            carteira = _carteira_json(usuario['id'])
            painel = dados.obter_painel_doacoes_cidadao(usuario['id'])
            painel['saldo_disponivel'] = carteira['saldo']
            return jsonify(painel), 200

        payload = request.get_json(silent=True) or {}
        causa = str(payload.get('causa', '') or payload.get('causa_codigo', '')).strip()
        id_cliente = payload.get('id_cliente')
        try:
            valor = float(str(payload.get('valor', '')).replace(',', '.'))
            doacao = dados.registrar_doacao_atomica(
                usuario_id=usuario['id'],
                causa_codigo=causa,
                valor_reais=valor,
                origem='carteira',
                id_cliente=id_cliente,
            )
        except (TypeError, ValueError) as exc:
            return jsonify({'erro': str(exc)}), 400
        carteira = _carteira_json(usuario['id'])
        painel = dados.obter_painel_doacoes_cidadao(usuario['id'])
        painel['saldo_disponivel'] = carteira['saldo']
        return jsonify({
            'doacao': doacao,
            'repetido': bool(doacao.get('repetido')),
            'mensagem': (
                f"Doação de R$ {doacao['valor']:.2f} confirmada para {doacao['causa_titulo']}! "
                f"+{doacao['ecopoints_bonus']} EcoPoints creditados."
            ),
            'carteira': carteira,
            'painel': painel,
        }), 200 if doacao.get('repetido') else 201

    @bp.route('/admin/doacoes', methods=['GET'])
    @requer_autenticacao_api
    def admin_doacoes_api():
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        return jsonify(dados.listar_doacoes_admin()), 200

    @bp.route('/admin/doacoes/<doacao_id>/repassar', methods=['POST'])
    @requer_autenticacao_api
    def admin_repassar_doacao_api(doacao_id):
        bloqueio = _exigir_admin()
        if bloqueio:
            return bloqueio
        admin = _usuario_token_dict()
        try:
            doacao = dados.marcar_doacao_repassada_admin(doacao_id, admin['id'])
        except LookupError as exc:
            return jsonify({'erro': str(exc)}), 404
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 409
        return jsonify({
            'doacao': doacao,
            'repetido': bool(doacao.get('repetido')),
        }), 200

    @bp.route('/dispositivos/push-token', methods=['POST', 'DELETE'])
    @requer_autenticacao_api
    def dispositivo_push_token_api():
        payload = request.get_json(silent=True) or {}
        uid = request.usuario_token['sub']
        token = str(payload.get('token') or '').strip()
        if request.method == 'DELETE':
            removido = dados.desativar_push_token(uid, token)
            return jsonify({'ok': True, 'removido': removido}), 200
        plataforma = str(payload.get('plataforma') or 'android').strip().lower()
        try:
            registro = dados.registrar_push_token(uid, token, plataforma=plataforma)
        except ValueError as exc:
            return jsonify({'erro': str(exc)}), 400
        return jsonify({'ok': True, 'dispositivo': registro}), 201

    @bp.route('/interno/processar-ofertas', methods=['POST'])
    def interno_processar_ofertas_api():
        esperado = os.environ.get('ECOTECH_CRON_SECRET', '').strip()
        if len(esperado) < 16:
            return jsonify({'erro': 'ECOTECH_CRON_SECRET nao configurado.'}), 503
        recebido = request.headers.get('X-Cron-Secret', '').strip()
        if not recebido or not hmac.compare_digest(recebido, esperado):
            return jsonify({'erro': 'Nao autorizado.'}), 401
        ativadas = servico_despacho.processar_ofertas_expiradas(datetime.now())
        return jsonify({'ok': True, 'ativadas': len(ativadas)}), 200

    return bp

