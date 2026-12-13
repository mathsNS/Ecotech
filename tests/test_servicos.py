import pytest
from datetime import datetime
from unittest.mock import Mock

from ecotech.application.factories import EstadoFactory
from ecotech.application.services import ServicoDescarte, ServicoRelatorio
from ecotech.domain.usuarios import Cidadao, Empresa, Administrador
from ecotech.domain.relatorio import RelatorioAmbiental
from ecotech.domain.descarte import SolicitacaoDescarte, ItemDescarte
from ecotech.domain.estados import Solicitado, Coletado, Reciclado, Reutilizado, Descartado, Cancelado
from ecotech.application.factories import DispositivoFactory


# ---- EstadoFactory ----

class TestEstadoFactory:

    def test_solicitado(self):
        estado = EstadoFactory.criar_do_banco('SOLICITADO')
        assert isinstance(estado, Solicitado)

    def test_coletado(self):
        assert isinstance(EstadoFactory.criar_do_banco('COLETADO'), Coletado)

    def test_reciclado(self):
        assert isinstance(EstadoFactory.criar_do_banco('RECICLADO'), Reciclado)

    def test_reutilizado(self):
        assert isinstance(EstadoFactory.criar_do_banco('REUTILIZADO'), Reutilizado)

    def test_descartado(self):
        assert isinstance(EstadoFactory.criar_do_banco('DESCARTADO'), Descartado)

    def test_cancelado(self):
        assert isinstance(EstadoFactory.criar_do_banco('CANCELADO'), Cancelado)

    def test_estado_desconhecido_retorna_solicitado(self):
        estado = EstadoFactory.criar_do_banco('ESTADO_INEXISTENTE')
        assert isinstance(estado, Solicitado)

    def test_cada_chamada_retorna_nova_instancia(self):
        e1 = EstadoFactory.criar_do_banco('RECICLADO')
        e2 = EstadoFactory.criar_do_banco('RECICLADO')
        assert e1 is not e2


# ---- Guard criar_solicitacao ----

class TestGuardCriarSolicitacao:

    def test_cidadao_ativo_pode_criar(self):
        servico = ServicoDescarte()
        cidadao = Cidadao("1", "João", "joao@test.com", "12345678909")
        sol = servico.criar_solicitacao(cidadao)
        assert sol is not None

    def test_empresa_ativa_pode_criar(self):
        servico = ServicoDescarte()
        empresa = Empresa("2", "Recicla", "r@test.com", "11222333000181", "Recicla Ltda")
        sol = servico.criar_solicitacao(empresa)
        assert sol is not None

    def test_usuario_inativo_levanta_valueerror(self):
        servico = ServicoDescarte()
        cidadao = Cidadao("3", "Inativo", "i@test.com", "12345678909")
        cidadao.desativar()
        with pytest.raises(ValueError, match="nao pode realizar descarte"):
            servico.criar_solicitacao(cidadao)

    def test_empresa_com_limite_excedido_levanta_valueerror(self):
        servico = ServicoDescarte()
        empresa = Empresa("4", "Cheia", "c@test.com", "11222333000181", "Cheia Ltda")
        # preenche o limite completamente
        empresa.registrar_descarte(empresa.limite_mensal)
        with pytest.raises(ValueError, match="nao pode realizar descarte"):
            servico.criar_solicitacao(empresa)

    def test_solicitacao_adicionada_ao_cache(self):
        servico = ServicoDescarte()
        cidadao = Cidadao("5", "Maria", "m@test.com", "12345678909")
        sol = servico.criar_solicitacao(cidadao)
        assert servico.obter_solicitacao(sol.id) is sol


# ---- Filtro por data em gerar_relatorio_periodo ----

def _criar_solicitacao_com_data(data_str: str) -> SolicitacaoDescarte:
    cidadao = Cidadao("x", "Teste", "t@test.com", "12345678909")
    sol = SolicitacaoDescarte("sol-" + data_str, cidadao, None)
    sol._data_criacao = datetime.strptime(data_str, "%d/%m/%Y %H:%M")
    return sol


class TestServicoRelatorioFiltroData:

    def setup_method(self):
        self.servico = ServicoRelatorio()
        self.sol_jan = _criar_solicitacao_com_data("10/01/2025 10:00")
        self.sol_mar = _criar_solicitacao_com_data("15/03/2025 10:00")
        self.sol_jun = _criar_solicitacao_com_data("20/06/2025 10:00")
        self.todas = [self.sol_jan, self.sol_mar, self.sol_jun]

    def test_sem_filtro_inclui_todas(self):
        rel = self.servico.gerar_relatorio_periodo("geral", self.todas)
        assert rel.gerar_relatorio()["total_solicitacoes"] == 3

    def test_data_inicio_exclui_anteriores(self):
        inicio = datetime(2025, 2, 1)
        rel = self.servico.gerar_relatorio_periodo("periodo", self.todas, data_inicio=inicio)
        assert rel.gerar_relatorio()["total_solicitacoes"] == 2

    def test_data_fim_exclui_posteriores(self):
        fim = datetime(2025, 4, 1)
        rel = self.servico.gerar_relatorio_periodo("periodo", self.todas, data_fim=fim)
        assert rel.gerar_relatorio()["total_solicitacoes"] == 2

    def test_intervalo_exato(self):
        inicio = datetime(2025, 2, 1)
        fim = datetime(2025, 5, 1)
        rel = self.servico.gerar_relatorio_periodo("periodo", self.todas, data_inicio=inicio, data_fim=fim)
        assert rel.gerar_relatorio()["total_solicitacoes"] == 1

    def test_intervalo_sem_resultados(self):
        inicio = datetime(2025, 8, 1)
        rel = self.servico.gerar_relatorio_periodo("vazio", self.todas, data_inicio=inicio)
        assert rel.gerar_relatorio()["total_solicitacoes"] == 0


# ---- calcular_eficiencia_reciclagem ----

def _sol_com_estado(estado, peso_kg: float) -> SolicitacaoDescarte:
    cidadao = Cidadao("u", "Usr", "u@t.com", "12345678909")
    celular = DispositivoFactory.criar_celular("d", "Dev", peso_kg)
    sol = SolicitacaoDescarte("s-" + str(id(estado)), cidadao, None)
    sol._estado = estado
    item = ItemDescarte(celular, 1, "")
    sol._itens.append(item)
    return sol


class TestCalcularEficienciaReciclagem:

    def test_sem_solicitacoes_retorna_zero(self):
        rel = RelatorioAmbiental("vazio")
        assert rel.calcular_eficiencia_reciclagem() == 0.0

    def test_cem_porcento_reciclado(self):
        rel = RelatorioAmbiental("r")
        rel.adicionar_solicitacao(_sol_com_estado(Reciclado(), 2.0))
        rel.adicionar_solicitacao(_sol_com_estado(Reciclado(), 3.0))
        assert rel.calcular_eficiencia_reciclagem() == 100.0

    def test_cem_porcento_reutilizado(self):
        rel = RelatorioAmbiental("r")
        rel.adicionar_solicitacao(_sol_com_estado(Reutilizado(), 5.0))
        assert rel.calcular_eficiencia_reciclagem() == 100.0

    def test_cinquenta_porcento(self):
        rel = RelatorioAmbiental("r")
        rel.adicionar_solicitacao(_sol_com_estado(Reciclado(), 1.0))
        rel.adicionar_solicitacao(_sol_com_estado(Descartado(), 1.0))
        assert rel.calcular_eficiencia_reciclagem() == 50.0

    def test_solicitacoes_nao_finalizadas_nao_contam(self):
        # Solicitado e Coletado não entram no denominador
        rel = RelatorioAmbiental("r")
        rel.adicionar_solicitacao(_sol_com_estado(Solicitado(), 10.0))
        rel.adicionar_solicitacao(_sol_com_estado(Coletado(), 10.0))
        assert rel.calcular_eficiencia_reciclagem() == 0.0

    def test_misto_reciclado_reutilizado_descartado(self):
        rel = RelatorioAmbiental("r")
        rel.adicionar_solicitacao(_sol_com_estado(Reciclado(), 2.0))
        rel.adicionar_solicitacao(_sol_com_estado(Reutilizado(), 2.0))
        rel.adicionar_solicitacao(_sol_com_estado(Descartado(), 1.0))
        # (2+2) / 5 = 80%
        assert rel.calcular_eficiencia_reciclagem() == 80.0

    def test_resultado_incluido_no_gerar_relatorio(self):
        rel = RelatorioAmbiental("r")
        rel.adicionar_solicitacao(_sol_com_estado(Reciclado(), 1.0))
        dados = rel.gerar_relatorio()
        assert "eficiencia_reciclagem_pct" in dados
        assert dados["eficiencia_reciclagem_pct"] == 100.0


class TestSincronizacaoMultiWorker:

    def test_autenticar_e_pontos_sincronizam_entre_workers(self, tmp_path, monkeypatch):
        import sqlite3
        from ecotech.application.services import ServicoPontoColeta, ServicoUsuario
        from ecotech.infrastructure.persistence.dados import Dados

        db_path = str(tmp_path / "multiworker.db")
        orig_connect = sqlite3.connect
        monkeypatch.setattr(
            "ecotech.infrastructure.persistence.dados.sqlite3.connect",
            lambda path, **kwargs: orig_connect(db_path, **kwargs),
        )

        dados_a = Dados()
        dados_b = Dados()
        usr_a = ServicoUsuario(dados_a)
        usr_b = ServicoUsuario(dados_b)
        pto_a = ServicoPontoColeta(dados_a)
        pto_b = ServicoPontoColeta(dados_b)

        usr_a.criar_usuario(
            "cidadao",
            {"nome": "Worker A", "email": "wa@ecotech.local", "cpf": "52998224725"},
            senha="SenhaWorker123!",
        )
        emp = usr_a.criar_usuario(
            "empresa",
            {
                "nome": "Eco Worker",
                "razao_social": "Eco Worker LTDA",
                "email": "empw@ecotech.local",
                "cnpj": "11222333000181",
            },
            senha="SenhaEmp123!",
        )

        autenticado = usr_b.autenticar("cidadao", "52998224725", "SenhaWorker123!")
        assert autenticado is not None
        assert autenticado.nome == "Worker A"
        assert usr_b.autenticar("administrador", autenticado.email, "SenhaWorker123!") is None
        dados_a.atualizar_pontos_cidadao(autenticado.id, 350)
        assert usr_b.buscar_usuario(autenticado.id).pontos == 350
        assert {u.id for u in usr_b.listar_usuarios()} == {autenticado.id, emp.id}

        descartes_a = ServicoDescarte(dados_a, usr_a, pto_a)
        descartes_b = ServicoDescarte(dados_b, usr_b, pto_b)
        sol = descartes_a.criar_solicitacao(autenticado)
        with dados_a.conn:
            dados_a.conn.execute(
                "UPDATE solicitacao_descarte SET nome_contato = 'Antes', peso_confirmado_kg = 4 WHERE id = ?",
                (sol.id,),
            )
        primeira = descartes_b.obter_solicitacao(sol.id)
        with dados_a.conn:
            dados_a.conn.execute(
                "UPDATE solicitacao_descarte SET nome_contato = NULL, peso_confirmado_kg = NULL WHERE id = ?",
                (sol.id,),
            )
        segunda = descartes_b.obter_solicitacao(sol.id)
        assert primeira.peso_confirmado_kg == 4
        assert segunda.peso_confirmado_kg is None
        assert not segunda._nome_contato

        ponto = pto_a.criar_para_empresa(
            emp.id, "Ponto Worker A", "Av Central, 100", -7.21, -39.31, 400.0
        )
        ids_b = [p.id for p in pto_b.listar_pontos() if p.ativo]
        assert ponto.id in ids_b
        assert pto_b.buscar_ponto(ponto.id).nome == "Ponto Worker A"

        pto_a.atualizar_da_empresa(
            emp.id, ponto.id, "Ponto Worker Atualizado", "Av Central, 200", -7.21, -39.31, 600.0
        )
        assert pto_b.buscar_ponto(ponto.id).nome == "Ponto Worker Atualizado"

        pto_a.definir_atividade_da_empresa(emp.id, ponto.id, False)
        ids_b_pos = [p.id for p in pto_b.listar_pontos() if p.ativo]
        assert ponto.id not in ids_b_pos
        assert pto_b.buscar_ponto(ponto.id).ativo is False
