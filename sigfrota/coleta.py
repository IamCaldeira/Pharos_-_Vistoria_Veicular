"""Qualidade do que a vistoria coleta: tipo de vistoria e hodômetro."""
import json
import math
import re
from datetime import datetime

from .definicoes import TIPOS_VISTORIA
from .erros import RotaErro
from .util import txt


def nome_tipo_vistoria(id_):
    id_ = id_ or "periodica"
    return next((n for t, n in TIPOS_VISTORIA if t == id_), id_)


COM_MOTORISTA = ("entrega", "devolucao")
COM_DETALHE = {"cessao": "Informe a quem o veículo está sendo cedido.", "sinistro": "Descreva o sinistro."}


def conferir_tipo(app, sets, v=None):
    """Exige o que o tipo de vistoria pede e limpa o que ele não usa. Ajusta "sets"."""
    v = v or {}

    def campo(k):
        return txt(sets[k] if k in sets else v.get(k))
    tipo = campo("tipo_vistoria")
    if tipo and not any(t == tipo for t, _ in TIPOS_VISTORIA):
        raise RotaErro("Tipo de vistoria inválido.")
    if tipo == "periodica":
        sets["tipo_vistoria"] = ""
    if tipo in COM_MOTORISTA:
        if not campo("motorista_matricula"):
            raise RotaErro("Informe a matrícula do motorista.")
        if not campo("motorista"):
            raise RotaErro("Informe o nome do motorista.")
    else:
        sets["motorista_matricula"] = ""
    if tipo not in COM_DETALHE:
        sets["tipo_detalhe"] = ""
    elif not campo("tipo_detalhe"):
        raise RotaErro(COM_DETALHE[tipo])


def normalizar_hodometro(valor):
    """"48.250 km" -> "48250"; "" continua vazio; o que não for número devolve None."""
    s = re.sub(r"\s*(km|hs?|horas)\.?$", "", txt(valor), flags=re.I).strip()
    if not s:
        return ""
    if re.fullmatch(r"\d{1,3}(\.\d{3})+(,\d+)?", s):
        s = s.replace(".", "")
    if not re.fullmatch(r"\d+([.,]\d+)?", s):
        return None
    s = s.replace(".", ",")
    return re.sub(r"^0+(?=\d)", "", s)


def _numero(valor):
    n = normalizar_hodometro(valor)
    return float(n.replace(",", ".")) if n else None


HODOMETRO_INVALIDO = "Hodômetro/horímetro: digite apenas números."


def conferir_hodometro(sets, v):
    """Nas telas: normaliza o que foi digitado. O valor antigo, sem alteração, é aceito como está."""
    if "odometro" not in sets or sets["odometro"] == txt(v.get("odometro")):
        return
    n = normalizar_hodometro(sets["odometro"])
    if n is None:
        raise RotaErro(HODOMETRO_INVALIDO)
    sets["odometro"] = n


def _dia(s):
    return "/".join(reversed(txt(s)[:10].split("-")))


def _fmt(x):
    return str(int(x)) if float(x).is_integer() else str(x)


def _leitura_anterior(app, v):
    linhas = app.banco.todos(
        "SELECT fim, registro FROM historico WHERE veiculo_ident=? AND NOT (fim IS ? AND vistoria_uuid IS ?) "
        "ORDER BY fim DESC, id DESC", v.get("ident"), v.get("fim"), v.get("vistoria_uuid"))
    for l in linhas:
        n = _numero(json.loads(l["registro"])["veiculo"].get("odometro"))
        if n is not None:
            return {"n": n, "em": l["fim"]}
    return None


def _ts(s):
    try:
        return datetime.strptime(txt(s), "%Y-%m-%d %H:%M:%S").timestamp()
    except ValueError:
        return None


def alerta_hodometro(app, v):
    """Aviso (não impede a vistoria) sobre a leitura de "v", já com os valores novos."""
    if not txt(v.get("odometro")):
        return ""
    n = _numero(v["odometro"])
    if n is None:
        return "O valor informado não é um número."
    antes = _leitura_anterior(app, v)
    if not antes:
        return ""
    if n < antes["n"]:
        return f"Menor que o da vistoria anterior ({_fmt(antes['n'])} em {_dia(antes['em'])})."
    a, b = _ts(v.get("fim")), _ts(antes["em"])
    seg = (a - b) if a is not None and b is not None else 0
    dias = math.ceil(seg / 86400) if seg > 0 else 0
    maquina = v.get("categoria") == "Máquina"
    limite = 100 + 24 * dias if maquina else 1000 + 500 * dias
    salto = round((n - antes["n"]) * 10) / 10
    if salto <= limite:
        return ""
    return f"Aumento muito grande desde {_dia(antes['em'])}: {_fmt(salto)} {'h' if maquina else 'km'}."
