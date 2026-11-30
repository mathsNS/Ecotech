"""Orquestração de exceções operacionais: cancelamento, desistência com redespacho e no-show."""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from .despacho import ServicoDespacho
from .elegibilidade import DemandaColeta
from .services import ServicoDescarte
from ..domain.logistica import Coordenadas


class ServicoExcecoesOperacionais:
    """Regras operacionais da etapa 0.5a (cancelamento, desistência e no-show)."""

    LIMITE_REDESPACHOS = 2

    def __init__(
        self,
        dados,
        servico_descarte: Optional[ServicoDescarte] = None,
        servico_despacho: Optional[ServicoDespacho] = None,
    ):
        self._dados = dados
        self._servico_descarte = servico_descarte
        self._servico_despacho = servico_despacho or ServicoDespacho(dados)

    @staticmethod
    def _iso(agora: Optional[datetime]) -> str:
        return (agora or datetime.now()).isoformat(timespec="seconds")

    def cancelar(
        self,
        solicitacao_id: str,
        autor_id: str,
        autor_tipo: str,
        motivo: str = "",
        agora: Optional[datetime] = None,
    ) -> dict:
        resultado = self._dados.cancelar_solicitacao_atomico(
            solicitacao_id=solicitacao_id,
            autor_id=autor_id,
            autor_tipo=autor_tipo,
            motivo=motivo,
            agora=self._iso(agora),
        )
        self._sincronizar_cache()
        return resultado

    def desistir_empresa(
        self,
        solicitacao_id: str,
        empresa_id: str,
        motivo: str,
        agora: Optional[datetime] = None,
    ) -> dict:
        agora_dt = agora or datetime.now()
        agora_iso = self._iso(agora_dt)
        resultado = self._dados.desistir_coleta_empresa_atomico(
            solicitacao_id=solicitacao_id,
            empresa_id=empresa_id,
            motivo=motivo,
            agora=agora_iso,
            limite_redespachos=self.LIMITE_REDESPACHOS,
        )
        if resultado.get("deve_redespachar"):
            demanda = self._montar_demanda_redespacho(solicitacao_id, agora_dt)
            ofertas = []
            if demanda is not None:
                ofertas = self._servico_despacho.criar_ofertas(
                    solicitacao_id=solicitacao_id,
                    demanda=demanda,
                    agora=agora_dt,
                    empresas_excluidas=set(resultado.get("empresas_desistentes") or []),
                    redespacho=True,
                )
            resultado["ofertas_ativas_redespacho"] = len(ofertas)
            if ofertas:
                self._dados.registrar_ocorrencia_solicitacao(
                    solicitacao_id=solicitacao_id,
                    tipo="REDESPACHO_AUTO",
                    autor_id=empresa_id,
                    autor_tipo="sistema",
                    motivo=f"Redespacho automático #{resultado['redespachos_count']}",
                    detalhes={
                        "ofertas_ativas": len(ofertas),
                        "tentativa": resultado["redespachos_count"],
                    },
                    agora=agora_iso,
                )
                resultado["status_redespacho"] = "redespachado"
            else:
                self._dados.registrar_esgotamento_redespacho(
                    solicitacao_id=solicitacao_id,
                    autor_id=empresa_id,
                    motivo="Nenhuma outra empresa elegível disponível após desistência.",
                    tentativa=resultado["redespachos_count"],
                    agora=agora_iso,
                )
                resultado["status_redespacho"] = "esgotado"
        self._sincronizar_cache()
        return resultado

    def registrar_noshow(
        self,
        solicitacao_id: str,
        autor_id: str,
        autor_tipo: str,
        motivo: str,
        agora: Optional[datetime] = None,
    ) -> dict:
        resultado = self._dados.registrar_noshow_atomico(
            solicitacao_id=solicitacao_id,
            autor_id=autor_id,
            autor_tipo=autor_tipo,
            motivo=motivo,
            agora=self._iso(agora),
        )
        self._sincronizar_cache()
        return resultado

    def listar_ocorrencias(self, solicitacao_id: str) -> list[dict]:
        return [
            dict(row)
            for row in self._dados.buscar_ocorrencias_solicitacao(solicitacao_id)
        ]

    def _montar_demanda_redespacho(
        self, solicitacao_id: str, agora: datetime
    ) -> Optional[DemandaColeta]:
        row = self._dados.buscar_solicitacao(solicitacao_id)
        if not row:
            return None
        lat = row["latitude_coleta"]
        lon = row["longitude_coleta"]
        if lat is None or lon is None:
            return None
        itens = self._dados.buscar_itens_solicitacao(solicitacao_id)
        categorias = {
            str(item["tipo"] or "").strip().lower()
            for item in itens
            if item["tipo"]
        } or {"eletronicos"}
        peso = sum(
            float(item["peso_kg"] or 0.0) * int(item["quantidade"] or 1)
            for item in itens
        )
        if peso <= 0:
            peso = float(row["peso_estimado_kg"] or 1.0)
        agendada_para = agora
        raw_data = row["data_agendamento"]
        if raw_data:
            try:
                agendada_para = datetime.fromisoformat(str(raw_data))
            except (ValueError, TypeError):
                agendada_para = agora
        return DemandaColeta(
            coordenadas=Coordenadas(latitude=float(lat), longitude=float(lon)),
            categorias=frozenset(categorias),
            peso_kg=max(0.1, round(peso, 3)),
            agendada_para=agendada_para,
            regiao=str(row["endereco_coleta"] or "")[:120],
        )

    def _sincronizar_cache(self) -> None:
        if self._servico_descarte is not None and hasattr(
            self._servico_descarte, "_sincronizar_solicitacoes_com_banco"
        ):
            self._servico_descarte._sincronizar_solicitacoes_com_banco()
