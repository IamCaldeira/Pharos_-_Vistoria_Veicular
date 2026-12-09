"""Utilidades de texto, número e data."""
import re
import unicodedata
from datetime import datetime

from .erros import RotaErro


def agora(d=None):
    """'AAAA-MM-DD HH:MM:SS', hora local."""
    return (d or datetime.now()).strftime("%Y-%m-%d %H:%M:%S")


def carimbo(segundos=True, d=None):
    return (d or datetime.now()).strftime("%Y%m%d_%H%M%S" if segundos else "%Y%m%d_%H%M")


def txt(v):
    return "" if v is None else str(v).strip()


def num(v):
    if isinstance(v, bool):
        return None
    if isinstance(v, (int, float)):
        return float(v) if v == v and abs(v) != float("inf") else None
    if not isinstance(v, str) or not v.strip():
        return None
    try:
        n = float(v)
    except ValueError:
        return None
    return n if n == n and abs(n) != float("inf") else None


def norm(v):
    s = unicodedata.normalize("NFKD", str(v or ""))
    s = "".join(c for c in s if not unicodedata.combining(c))
    return re.sub(r"[^a-z0-9]", "", s.lower())


def limpar_chave(v):
    return re.sub(r"[^A-Z0-9]", "", str(v or "").upper())[:20]


def chave_mat(m):
    """Matrícula só com letras e números: '22.222-2' e '222222' são a mesma."""
    return re.sub(r"[^A-Z0-9]", "", str(m or "").upper())


def calcular_chave(placa, patrimonio):
    p = limpar_chave(placa)
    if p in ("", "SEMPLACA", "SP", "NA", "NAO", "NT", "SPLACA"):
        p = ""
    if p:
        return p
    pat = limpar_chave(patrimonio)
    return "PAT" + pat if pat else ""


def nome_limpo(v):
    return " ".join(txt(v).split())


_QUANDO = re.compile(r"^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d$")


def quando_valido(v):
    """Hora informada pelo celular (vistoria feita offline); senão, a do servidor."""
    s = txt(v)
    return s if _QUANDO.match(s) else agora()


def objeto(v):
    if not isinstance(v, dict):
        raise RotaErro("Dados inválidos.")
    return v


def eh_objeto(v):
    return isinstance(v, dict)
