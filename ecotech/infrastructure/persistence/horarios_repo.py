"""Mixin SQLite para configuração de horários e categorias de pontos de coleta."""

from __future__ import annotations

import json


class HorariosPontoRepoMixin:
    """Persistência de horário de funcionamento e categorias aceitas em ponto_coleta."""

    def atualizar_config_ponto_empresa(
        self,
        id_ponto: str,
        id_empresa: str,
        horario_funcionamento: list[dict] | None = None,
        categorias_aceitas: list[str] | None = None,
        destaque_busca: bool | None = None,
    ) -> None:
        campos = []
        valores = []
        if horario_funcionamento is not None:
            campos.append("horario_funcionamento_json = ?")
            valores.append(json.dumps(horario_funcionamento, sort_keys=True))
        if categorias_aceitas is not None:
            campos.append("categorias_aceitas_json = ?")
            valores.append(json.dumps(categorias_aceitas))
        if destaque_busca is not None:
            campos.append("destaque_busca = ?")
            valores.append(1 if destaque_busca else 0)
        if not campos:
            return
        valores.extend([id_ponto, id_empresa])
        with self.conn:
            cursor = self.conn.execute(
                f"UPDATE ponto_coleta SET {', '.join(campos)} "
                f"WHERE id = ? AND id_empresa = ?",
                tuple(valores),
            )
        if cursor.rowcount != 1:
            raise PermissionError("ponto de coleta nao pertence a empresa")

    def buscar_config_ponto(self, id_ponto: str) -> dict:
        row = self.conn.execute(
            "SELECT horario_funcionamento_json, categorias_aceitas_json, destaque_busca "
            "FROM ponto_coleta WHERE id = ?",
            (id_ponto,),
        ).fetchone()
        if not row:
            return {
                "horario_funcionamento": [],
                "categorias_aceitas": ["*"],
                "destaque_busca": True,
            }
        try:
            horarios = (
                json.loads(row["horario_funcionamento_json"])
                if row["horario_funcionamento_json"]
                else []
            )
        except (ValueError, TypeError):
            horarios = []
        try:
            categorias = (
                json.loads(row["categorias_aceitas_json"])
                if row["categorias_aceitas_json"]
                else ["*"]
            )
        except (ValueError, TypeError):
            categorias = ["*"]
        destaque = True if row["destaque_busca"] is None else bool(row["destaque_busca"])
        return {
            "horario_funcionamento": horarios if isinstance(horarios, list) else [],
            "categorias_aceitas": categorias if isinstance(categorias, list) and categorias else ["*"],
            "destaque_busca": destaque,
        }
