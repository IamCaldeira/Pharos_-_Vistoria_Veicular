"""Perfis, módulos e o recorte por secretaria. É o servidor que decide; as telas só acompanham."""
from .erros import RotaErro
from .util import norm

MODULOS = [{"id": "vistoria", "nome": "Vistoria da frota"}, {"id": "relatorios", "nome": "Relatórios"}]
TODOS = [m["id"] for m in MODULOS]

# secretaria: "obrigatoria", "opcional" (vazia = todas) ou "" (o perfil não usa)
PERFIS_INFO = [
    {"id": "admin", "nome": "Administrador", "modulos": TODOS, "secretaria": ""},
    {"id": "gestor_secretaria", "nome": "Gestor da Secretaria", "modulos": ["relatorios"],
     "secretaria": "obrigatoria"},
    {"id": "consulta", "nome": "Consulta", "modulos": ["relatorios"], "secretaria": "opcional"},
    {"id": "vistoriador", "nome": "Vistoriador", "modulos": ["vistoria", "relatorios"], "secretaria": ""},
]
PERFIS = [p["id"] for p in PERFIS_INFO]


def _info(perfil):
    return next((p for p in PERFIS_INFO if p["id"] == perfil), None)


def modulos_de(perfil, gravado):
    """Módulos de um usuário. Sem nada gravado (usuário antigo), valem os do perfil."""
    if perfil == "admin":
        return list(TODOS)
    if gravado is None:
        return list((_info(perfil) or {}).get("modulos", []))
    lista = gravado.split(",")
    return [m for m in TODOS if m in lista]


def publico(u):
    return {"nome": u["nome"], "matricula": u["matricula"], "perfil": u["perfil"],
            "modulos": modulos_de(u["perfil"], u.get("modulos")), "secretaria": u.get("secretaria") or ""}


def colunas_de_acesso(perfil, modulos=None, secretaria=""):
    p = _info(perfil)
    if not p:
        raise RotaErro("Perfil inválido.")
    if modulos is not None and (not isinstance(modulos, list) or any(m not in TODOS for m in modulos)):
        raise RotaErro("Módulo inválido.")
    sec = (secretaria or "").strip() if p["secretaria"] else ""
    if p["secretaria"] == "obrigatoria" and not sec:
        raise RotaErro("Escolha a secretaria deste usuário.")
    lista = [m for m in TODOS if m in modulos] if isinstance(modulos, list) and perfil != "admin" else None
    return {"perfil": perfil, "modulos": ",".join(lista) if lista is not None else None, "secretaria": sec}


NEGADO = {"vistoria": "Seu usuário não tem acesso à vistoria.",
          "relatorios": "Seu usuário não tem acesso aos relatórios."}


def exigir_modulo(usuario, modulo):
    if modulo not in usuario["modulos"]:
        raise RotaErro(NEGADO.get(modulo, "Seu usuário não tem acesso a isso."), 403)


def recorte(usuario):
    """Secretaria à qual o usuário está preso; None = vê toda a frota."""
    regra = (_info(usuario["perfil"]) or {}).get("secretaria")
    if regra == "obrigatoria":
        return usuario.get("secretaria") or ""
    return usuario["secretaria"] if regra == "opcional" and usuario.get("secretaria") else None


def mesma_secretaria(usuario, secretaria):
    alvo = recorte(usuario)
    return alvo is None or (bool(alvo) and norm(alvo) == norm(secretaria or "(sem secretaria)"))


def visivel(usuario, veiculo):
    return mesma_secretaria(usuario, veiculo.get("secretaria"))


def exigir_visivel(usuario, veiculo):
    """404, para não revelar que o veículo de outra secretaria existe."""
    if not veiculo or not visivel(usuario, veiculo):
        raise RotaErro("Veículo não encontrado", 404)


POR_SECRETARIA = ["Relatório da frota por secretaria", "Pendências de vistoria"]


def relatorio_visivel(app, usuario, r):
    if recorte(usuario) is None:
        return True
    if not r:
        return False
    if r["tipo"] in POR_SECRETARIA:
        return mesma_secretaria(usuario, r["referencia"])
    v = app.banco.um("SELECT secretaria FROM veiculos WHERE chave=?", r["referencia"])
    return bool(v) and visivel(usuario, v)
