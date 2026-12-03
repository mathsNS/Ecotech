"""Abstrações de localização e cálculo de distância."""

from abc import ABC, abstractmethod
import json
from math import asin, cos, radians, sin, sqrt
import re
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from ..domain.logistica import Coordenadas


# Centróides de contingência por UF (usados apenas se BrasilAPI e Nominatim não retornarem lat/lon)
UF_CENTROIDES: dict[str, tuple[float, float]] = {
    "AC": (-9.9754, -67.8249), "AL": (-9.6498, -35.7089), "AM": (-3.1190, -60.0217),
    "AP": (0.0349, -51.0694), "BA": (-12.9714, -38.5014), "CE": (-3.7172, -38.5433),
    "DF": (-15.7939, -47.8828), "ES": (-20.3155, -40.3128), "GO": (-16.6869, -49.2648),
    "MA": (-2.5307, -44.3068), "MG": (-19.9167, -43.9345), "MS": (-20.4697, -54.6201),
    "MT": (-15.6010, -56.0974), "PA": (-1.4558, -48.5044), "PB": (-7.1195, -34.8450),
    "PE": (-8.0476, -34.8770), "PI": (-5.0892, -42.8019), "PR": (-25.4284, -49.2733),
    "RJ": (-22.9068, -43.1729), "RN": (-5.7945, -35.2110), "RO": (-8.7612, -63.9004),
    "RR": (2.8235, -60.6758), "RS": (-30.0346, -51.2177), "SC": (-27.5954, -48.5480),
    "SE": (-10.9472, -37.0731), "SP": (-23.5505, -46.6333), "TO": (-10.2491, -48.3243),
}


class Geolocalizador(ABC):
    @abstractmethod
    def localizar(self, endereco: str, latitude=None, longitude=None) -> Coordenadas:
        """Obtém coordenadas para um endereço."""


class GeolocalizadorCoordenadasInformadas(Geolocalizador):
    """MVP: valida coordenadas fornecidas pelo navegador ou formulário."""

    def localizar(self, endereco: str, latitude=None, longitude=None) -> Coordenadas:
        if not endereco or not endereco.strip():
            raise ValueError("endereço de coleta é obrigatório")
        if latitude in (None, '') or longitude in (None, ''):
            raise ValueError(
                "não foi possível obter a localização; informe latitude e longitude"
            )
        try:
            return Coordenadas(float(latitude), float(longitude))
        except (TypeError, ValueError) as exc:
            raise ValueError("coordenadas de coleta inválidas") from exc


class GeolocalizadorPorCep(GeolocalizadorCoordenadasInformadas):
    """Resolve endereço e coordenadas a partir de um CEP brasileiro com fallback resiliente."""

    URL = "https://brasilapi.com.br/api/cep/v2/{cep}"
    URL_VIACEP = "https://viacep.com.br/ws/{cep}/json/"
    URL_NOMINATIM = "https://nominatim.openstreetmap.org/search"

    def _get_json(self, url: str, timeout: int = 5):
        requisicao = Request(url, headers={"User-Agent": "EcoTech/1.0 (contato@ecotech.local)"})
        with urlopen(requisicao, timeout=timeout) as resposta:
            return json.loads(resposta.read().decode("utf-8"))

    def _buscar_viacep(self, cep_limpo: str) -> dict | None:
        try:
            bruto = self._get_json(self.URL_VIACEP.format(cep=cep_limpo), timeout=5)
        except (HTTPError, URLError, TimeoutError, json.JSONDecodeError, OSError):
            return None
        if not isinstance(bruto, dict) or bruto.get("erro"):
            return None
        return {
            "cep": cep_limpo,
            "street": str(bruto.get("logradouro") or "").strip(),
            "neighborhood": str(bruto.get("bairro") or "").strip(),
            "city": str(bruto.get("localidade") or "").strip(),
            "state": str(bruto.get("uf") or "").strip().upper(),
        }

    def _resolver_coordenadas_fallback(self, cidade: str, uf: str, logradouro: str = "") -> tuple[float, float] | None:
        if cidade and uf:
            params = urlencode({
                "format": "json",
                "limit": 1,
                "country": "Brazil",
                "city": cidade,
                "state": uf,
                **({"street": logradouro} if logradouro else {}),
            })
            try:
                lista = self._get_json(f"{self.URL_NOMINATIM}?{params}", timeout=4)
                if isinstance(lista, list) and lista:
                    return float(lista[0]["lat"]), float(lista[0]["lon"])
            except (HTTPError, URLError, TimeoutError, json.JSONDecodeError, KeyError, TypeError, ValueError, OSError):
                pass
        if uf and uf.upper() in UF_CENTROIDES:
            return UF_CENTROIDES[uf.upper()]
        return None

    def consultar_cep(self, cep: str) -> dict:
        cep_limpo = re.sub(r"\D", "", cep or "")
        if len(cep_limpo) != 8:
            raise ValueError("informe um CEP válido com 8 dígitos")
        dados = None
        try:
            dados = self._get_json(self.URL.format(cep=cep_limpo), timeout=5)
        except (HTTPError, URLError, TimeoutError, json.JSONDecodeError, OSError):
            dados = None

        if not isinstance(dados, dict) or not (dados.get("city") or dados.get("state") or dados.get("street")):
            dados = self._buscar_viacep(cep_limpo)

        if not dados:
            raise ValueError(
                "não foi possível consultar o CEP agora; verifique o número ou preencha o endereço manualmente"
            )

        street = str(dados.get("street") or dados.get("logradouro") or "").strip()
        neighborhood = str(dados.get("neighborhood") or dados.get("bairro") or "").strip()
        city = str(dados.get("city") or dados.get("cidade") or dados.get("localidade") or "").strip()
        state = str(dados.get("state") or dados.get("uf") or "").strip().upper()
        dados.update({
            "cep": cep_limpo,
            "street": street,
            "neighborhood": neighborhood,
            "city": city,
            "state": state,
            "logradouro": street,
            "bairro": neighborhood,
            "cidade": city,
            "uf": state,
        })

        coordenadas = (dados.get("location") or {}).get("coordinates") or {}
        try:
            dados["latitude"] = float(coordenadas["latitude"])
            dados["longitude"] = float(coordenadas["longitude"])
            dados["coordenadas_aproximadas"] = False
        except (KeyError, TypeError, ValueError):
            fallback = self._resolver_coordenadas_fallback(city, state, street)
            if fallback is None:
                raise ValueError(
                    "o CEP foi encontrado, mas ainda não possui localização disponível"
                )
            dados["latitude"], dados["longitude"] = fallback
            dados["coordenadas_aproximadas"] = True
        return dados

    def localizar(self, endereco: str, latitude=None, longitude=None,
                  cep: str = "") -> Coordenadas:
        if latitude not in (None, "") and longitude not in (None, ""):
            return super().localizar(endereco, latitude, longitude)
        dados = self.consultar_cep(cep)
        return Coordenadas(dados["latitude"], dados["longitude"])


class CalculadorDistancia(ABC):
    @abstractmethod
    def calcular_km(self, origem: Coordenadas, destino: Coordenadas) -> float:
        """Calcula a distância em quilômetros entre dois pontos."""


class DistanciaHaversine(CalculadorDistancia):
    RAIO_TERRA_KM = 6371.0088

    def calcular_km(self, origem: Coordenadas, destino: Coordenadas) -> float:
        lat1, lon1 = radians(origem.latitude), radians(origem.longitude)
        lat2, lon2 = radians(destino.latitude), radians(destino.longitude)
        delta_lat = lat2 - lat1
        delta_lon = lon2 - lon1
        a = (
            sin(delta_lat / 2) ** 2
            + cos(lat1) * cos(lat2) * sin(delta_lon / 2) ** 2
        )
        return round(2 * self.RAIO_TERRA_KM * asin(sqrt(a)), 6)
