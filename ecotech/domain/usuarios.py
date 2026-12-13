"""
Módulo de Usuários

Responsável por gerenciar os diferentes tipos de usuários do sistema EcoTech,
incluindo cidadãos, empresas e administradores.
"""

from __future__ import annotations
from abc import ABC, abstractmethod
from datetime import datetime
from typing import List, Dict
import re
from .mixins import NotificavelMixin

class Usuario(ABC, NotificavelMixin):
    """
    Classe abstrata base para todos os usuários do sistema.

    Esta classe define a interface comum, validações e comportamentos
    compartilhados entre cidadãos, empresas e administradores.

    Herda de NotificavelMixin para prover um sistema de notificações
    consistente com o restante do domínio.
    """

    def __init__(self, id, nome, email) -> None:
        """
        Inicializa um novo usuário.
        """

        self.__init_notificacoes__()

        self._validar_nome(nome)
        self._validar_email(email)

        self._id: str = id
        self._nome: str = nome
        self._email: str = email
        self._data_cadastro: datetime = datetime.now()
        self._ativo: bool = True

        # Sistema de histórico
        self._historico_acoes: List[Dict] = []

        self._registrar_acao("Usuário criado")

    # -------------------
    # PROPERTIES
    # -------------------

    @property
    def id(self) -> str:
        """Retorna o ID do usuário."""
        return self._id

    @property
    def nome(self) -> str:
        """Retorna o nome do usuário."""
        return self._nome

    @nome.setter
    def nome(self, valor: str) -> None:
        """Define o nome do usuário com validação."""
        self._validar_nome(valor)
        self._nome = valor
        self._registrar_acao("Nome atualizado")

    @property
    def email(self) -> str:
        """Retorna o email do usuário."""
        return self._email

    @email.setter
    def email(self, valor: str) -> None:
        """Define o email do usuário com validação."""
        self._validar_email(valor)
        self._email = valor
        self._registrar_acao("Email atualizado")

    @property
    def ativo(self) -> bool:
        """Retorna o status do usuário."""
        return self._ativo

    @property
    def data_cadastro(self) -> datetime:
        """Retorna a data de cadastro."""
        return self._data_cadastro

    @property
    def notificacoes(self) -> List[str]:
        """Retorna todas as notificações como strings formatadas."""
        return [
            f"[{n['timestamp']}] {n['mensagem']}"
            for n in self._fila_notificacoes
        ]

    @property
    def historico_acoes(self) -> List[Dict]:
        """Retorna o histórico de ações."""
        return self._historico_acoes.copy()

    # -------------------
    # CONTROLE DE STATUS
    # -------------------

    def ativar(self) -> None:
        """Ativa o usuário."""
        self._ativo = True
        self._registrar_acao("Usuário ativado")

    def desativar(self) -> None:
        """Desativa o usuário."""
        self._ativo = False
        self._registrar_acao("Usuário desativado")

    # ------------------------
    # SISTEMA DE NOTIFICAÇÕES
    # ------------------------

    def adicionar_notificacao(self, mensagem: str) -> None:
        """
        Adiciona uma nova notificação ao usuário.

        Delega para NotificavelMixin.emitir_notificacao, garantindo
        consistência de formato com o restante do domínio.
        """
        self.emitir_notificacao("Notificação", mensagem)
        self._registrar_acao("Notificação recebida")

    def limpar_notificacoes(self) -> None:
        """Remove todas as notificações."""
        self.marcar_todas_como_lidas()
        self.limpar_notificacoes_lidas()
        self._registrar_acao("Notificações limpas")

    # ------------
    # HISTÓRICO
    # ------------

    def _registrar_acao(self, descricao: str) -> None:
        """
        Registra uma ação no histórico.
        """

        self._historico_acoes.append(
            {
                "descricao": descricao,
                "data": datetime.now(),
            }
        )

    # ------------
    # VALIDAÇÕES
    # ------------

    @staticmethod
    def _validar_nome(nome: str) -> None:
        """Valida o nome."""
        if not nome or len(nome.strip()) < 3:
            raise ValueError("O nome deve ter pelo menos 3 caracteres.")

    @staticmethod
    def _validar_email(email: str) -> None:
        """Valida o email."""
        padrao = r"^[\w\.-]+@[\w\.-]+\.\w+$"

        if not re.match(padrao, email):
            raise ValueError("Email inválido.")

    # ------------------
    # MÉTODOS ABSTRATOS
    # ------------------

    @abstractmethod
    def pode_solicitar_descarte(self) -> bool:
        """Define se o usuário pode solicitar descarte."""
        pass

    @abstractmethod
    def obter_tipo(self) -> str:
        """Retorna o tipo do usuário."""
        pass

    # ---------------
    # REPRESENTAÇÃO
    # ---------------

    def __str__(self) -> str:
        return f"{self.obter_tipo()} - {self.nome} ({self.email})"

# ---------
# CIDADÃO
# ---------

class UsuarioAnonimizado(Usuario):
    """Representação inativa para leitura do histórico após exclusão da conta."""

    def __init__(self, id, nome, email, tipo):
        super().__init__(id, nome, email)
        self._tipo = tipo
        self.desativar()

    def pode_solicitar_descarte(self):
        return False

    def obter_tipo(self):
        return self._tipo


class Cidadao(Usuario):
    """
    Representa um cidadão no sistema.

    Possui limite de solicitações ativas e sistema de pontuação.
    """

    MAX_SOLICITACOES_ATIVAS = 5

    def __init__(self, id, nome, email, cpf) -> None:
        super().__init__(id, nome, email)

        self._validar_cpf(cpf)

        self._cpf: str = cpf
        self._solicitacoes_ativas: int = 0
        self._pontos: int = 0

        self._registrar_acao("Cidadão criado")

    @property
    def cpf(self) -> str:
        return self._cpf

    @staticmethod
    def _validar_cpf(cpf: str) -> None:
        """
        Valida o CPF, incluindo os dígitos verificadores.

        Raises:
            ValueError: Se o CPF não tiver 11 dígitos, for uma sequência
                repetida ou tiver dígito verificador inválido.
        """
        padrao = r"^\d{11}$"
        if not re.match(padrao, cpf):
            raise ValueError("CPF deve conter 11 números.")
        if len(set(cpf)) == 1:
            raise ValueError("CPF inválido.")

        pesos_1 = range(10, 1, -1)
        soma = sum(int(cpf[i]) * pesos_1[i] for i in range(9))
        resto = soma % 11
        digito1 = 0 if resto < 2 else 11 - resto
        if int(cpf[9]) != digito1:
            raise ValueError("CPF inválido.")

        pesos_2 = range(11, 1, -1)
        soma = sum(int(cpf[i]) * pesos_2[i] for i in range(10))
        resto = soma % 11
        digito2 = 0 if resto < 2 else 11 - resto
        if int(cpf[10]) != digito2:
            raise ValueError("CPF inválido.")

    @property
    def pontos(self) -> int:
        return self._pontos

    def adicionar_pontos(self, pontos: int) -> None:
        if pontos <= 0:
            raise ValueError("Pontos devem ser positivos.")

        self._pontos += pontos
        self._registrar_acao(f"{pontos} pontos adicionados")

    def incrementar_solicitacoes(self) -> None:
        if not self.pode_solicitar_descarte():
            raise Exception("Limite de solicitações atingido.")

        self._solicitacoes_ativas += 1
        self._registrar_acao("Solicitação criada")

    def decrementar_solicitacoes(self) -> None:
        if self._solicitacoes_ativas > 0:
            self._solicitacoes_ativas -= 1
            self._registrar_acao("Solicitação finalizada")

    def pode_solicitar_descarte(self) -> bool:
        return (
            self.ativo
            and self._solicitacoes_ativas < self.MAX_SOLICITACOES_ATIVAS
        )

    def obter_tipo(self) -> str:
        return "Cidadão"

# ---------
# EMPRESA
# ---------

class Empresa(Usuario):
    """
    Representa uma empresa no sistema.

    Possui limite mensal de descarte em kg.
    """

    def __init__(self, id, nome, email, cnpj, razao_social) -> None:

        super().__init__(id, nome, email)

        self._validar_cnpj(cnpj)

        self._cnpj: str = cnpj.strip().upper()
        self._razao_social: str = razao_social

        self._limite_mensal: float = 1000.0
        self._descartado_mes: float = 0.0

        self._registrar_acao("Empresa criada")

    @property
    def cnpj(self) -> str:
        return self._cnpj
    
    @property
    def razao_social(self) -> str:
        return self._razao_social

    @property
    def limite_mensal(self) -> float:
        return self._limite_mensal

    @property
    def descartado_mes(self) -> float:
        return self._descartado_mes

    @staticmethod
    def _validar_cnpj(cnpj: str) -> None:
        """
        Valida o CNPJ numérico ou alfanumérico (padrão RFB 2026), incluindo dígitos verificadores.

        Raises:
            ValueError: Se o CNPJ não tiver 14 caracteres válidos, for sequência
                repetida ou tiver dígito verificador inválido.
        """
        cnpj = (cnpj or "").strip().upper()
        padrao = r"^[0-9A-Z]{12}\d{2}$"
        if not re.match(padrao, cnpj):
            raise ValueError("CNPJ deve conter 14 caracteres válidos (12 alfanuméricos e 2 dígitos).")
        if len(set(cnpj)) == 1:
            raise ValueError("CNPJ inválido.")

        pesos_1 = [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]
        soma = sum((ord(cnpj[i]) - 48) * pesos_1[i] for i in range(12))
        resto = soma % 11
        digito1 = 0 if resto < 2 else 11 - resto
        if int(cnpj[12]) != digito1:
            raise ValueError("CNPJ inválido.")

        pesos_2 = [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]
        soma = sum((ord(cnpj[i]) - 48) * pesos_2[i] for i in range(13))
        resto = soma % 11
        digito2 = 0 if resto < 2 else 11 - resto
        if int(cnpj[13]) != digito2:
            raise ValueError("CNPJ inválido.")

    def registrar_descarte(self, peso: float) -> None:

        if peso <= 0:
            raise ValueError("Peso inválido.")

        if self._descartado_mes + peso > self._limite_mensal:
            raise Exception("Limite mensal excedido.")

        self._descartado_mes += peso

        self._registrar_acao(f"Descarte registrado: {peso} kg")

    def resetar_mes(self) -> None:
        self._descartado_mes = 0
        self._registrar_acao("Contador mensal resetado")

    def pode_solicitar_descarte(self) -> bool:
        return self.ativo and self._descartado_mes < self._limite_mensal

    def obter_tipo(self) -> str:
        return "Empresa"


# --------------
# ADMINISTRADOR
# --------------


class Administrador(Usuario):
    """
    Representa um administrador do sistema.

    Possui níveis de acesso:

    1 - Básico
    2 - Intermediário
    3 - Total
    """

    def __init__(self, id, nome, email, nivel: int = 1) -> None:

        super().__init__(id, nome, email)

        if nivel not in (1, 2, 3):
            raise ValueError("Nível deve ser 1, 2 ou 3.")

        self._nivel: int = nivel

        self._registrar_acao(f"Administrador nível {nivel} criado")

    @property
    def nivel(self) -> int:
        return self._nivel

    def pode_gerenciar_usuarios(self) -> bool:
        return self._nivel >= 2

    def pode_solicitar_descarte(self) -> bool:
        return False

    def obter_tipo(self) -> str:
        return f"Administrador (Nível {self._nivel})"
