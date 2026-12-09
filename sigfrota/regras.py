"""Regras de dados do veículo e da vistoria."""
import json

from .arquivos import apagar_arquivo_foto, pasta_fotos, pdf_path
from .definicoes import CAD, GPS_RUIM, ITENS, ROTULO_FLAGS, SITUACOES
from .erros import RotaErro
from .implementos import IMPLEMENTO, etapas_de, roteiro_de
from .posse import limpar_partes
from .secretarias import troca_de_secretaria
from .util import calcular_chave, txt


def fotos_do_veiculo(app, vid):
    return app.banco.todos("SELECT * FROM fotos WHERE veiculo_id=? ORDER BY id", vid)


def puladas(v):
    return json.loads(v.get("puladas") or "[]")


def status_etapas(v, fotos):
    pul = set(puladas(v))
    res = []
    for e in etapas_de(v):
        n = sum(1 for f in fotos if f["etapa"] == e["id"])
        if n:
            s = "ok"
        elif e.get("avarias") and v.get("sem_avarias"):
            s = "sem_avarias"
        elif e["id"] in pul:
            s = "pulada"
        else:
            s = "pendente"
        res.append({"id": e["id"], "titulo": e["titulo"], "status": s, "n": n, "multi": bool(e.get("multi")),
                    "avarias": bool(e.get("avarias")), "dica": e.get("dica", "")})
    return res


def limpar_itens(d):
    """Valida o dicionário de itens de segurança e devolve JSON (ou None)."""
    if not isinstance(d, dict):
        return None
    r = {k: bool(d.get(k)) for k, _ in ITENS}
    r["na"] = bool(d.get("na"))
    return json.dumps(r)


def calcular_flags(v, n_avarias):
    f = []
    if v.get("pendencia_grave") == "Sim":
        f.append("pendencia_grave")
    if v.get("situacao") == "Não localizado":
        f.append("nao_localizado")
    if v.get("origem") == "campo":
        f.append("campo")
    if v.get("status") != "pendente" and v.get("situacao") != "Não localizado" and v.get("lat") is None:
        f.append("sem_gps")
    if v.get("acc") is not None and v["acc"] > GPS_RUIM:
        f.append("gps_impreciso")
    if puladas(v):
        f.append("puladas")
    if n_avarias:
        f.append("avarias")
    if v.get("conferencia") == "devolvida":
        f.append("devolvida")
    if v.get("alerta_hodometro"):
        f.append("hodometro")
    if v.get("placa_legivel") == "Não":
        f.append("placa_ilegivel")
    if v.get("parabrisa_quebrado") == "Sim":
        f.append("parabrisa_quebrado")
    if v.get("farois_funcionando") == "Não":
        f.append("farois_defeito")
    if v.get("placa_patrimonial") == "Não":
        f.append("sem_placa_patr")
    if v.get("itens") and v.get("situacao") != "Não localizado":
        o = json.loads(v["itens"])
        if not o.get("na") and not all(o.get(k) for k, _ in ITENS):
            f.append("itens_faltando")
    return f


def veiculo_dict_de(v, fotos):
    """Veículo com os campos calculados a partir das fotos recebidas."""
    d = dict(v)
    d["puladas_lista"] = puladas(d)
    d["itens_obj"] = json.loads(d["itens"]) if d.get("itens") else None
    d["roteiro_obj"] = roteiro_de(d)
    d["n_fotos"] = len(fotos)
    d["n_avarias"] = sum(1 for f in fotos if f["etapa"] == "avarias")
    etapas = status_etapas(v, fotos)
    d["etapas_feitas"] = sum(1 for e in etapas if e["status"] != "pendente")
    d["etapas_total"] = len(etapas)
    d["alertas"] = calcular_flags(v, d["n_avarias"])
    d["alertas_texto"] = [ROTULO_FLAGS[a] for a in d["alertas"]]
    return d


def veiculo_dict(app, v, completo=False):
    fotos = fotos_do_veiculo(app, v["id"])
    d = veiculo_dict_de(v, fotos)
    d["pdf"] = pdf_path(app, v["chave"]).exists()
    if completo:
        d["etapas"] = status_etapas(v, fotos)
        d["fotos"] = [{**f, "url": f"/fotos/{v['chave']}/{f['arquivo']}"} for f in fotos]
    return d


def achar(app, vid):
    v = app.banco.um("SELECT * FROM veiculos WHERE id=?", vid)
    if not v:
        raise RotaErro("Veículo não encontrado", 404)
    return v


def todos_veiculos(app, completo=False):
    return [veiculo_dict(app, v, completo) for v in app.banco.todos("SELECT * FROM veiculos ORDER BY chave")]


def apagar_fotos_etapa(app, v, etapa):
    for f in app.banco.todos("SELECT * FROM fotos WHERE veiculo_id=? AND etapa=?", v["id"], etapa):
        apagar_arquivo_foto(app, v["chave"], f["arquivo"])
    app.banco.rodar("DELETE FROM fotos WHERE veiculo_id=? AND etapa=?", v["id"], etapa)


def gravar_cadastro(app, v, dados):
    """Atualiza campos do cadastro. Renomeia a chave/pasta se a placa mudar."""
    novos = {k: txt(dados[k]) for k in CAD if k in dados}
    if troca_de_secretaria(v.get("secretaria"), novos.get("secretaria")):
        novos.pop("secretaria", None)
    limpar_partes(novos, v)
    chave = calcular_chave(novos.get("placa", v.get("placa")), novos.get("patrimonio", v.get("patrimonio")))
    if not chave:
        raise RotaErro("Informe a placa ou o número de patrimônio.")
    if chave != v["chave"]:
        if app.banco.um("SELECT 1 FROM veiculos WHERE chave=? AND id<>?", chave, v["id"]):
            raise RotaErro(f"Já existe outro veículo com a identificação {chave}.")
        antiga, nova = pasta_fotos(app, v["chave"]), pasta_fotos(app, chave)
        if antiga.exists() and not nova.exists():
            antiga.rename(nova)
        pdf_path(app, v["chave"]).unlink(missing_ok=True)
        novos["chave"] = chave
    app.banco.atualizar("veiculos", novos, v["id"])


def validar_defeitos(sets, v):
    """Defeitos que exigem descrição; sem o defeito, o texto é limpo. Ajusta "sets"."""
    def campo(k):
        return sets[k] if k in sets else v.get(k)
    farois = campo("farois_funcionando")
    if farois == "Não" and not txt(campo("farois_problema")):
        raise RotaErro("Descreva o problema dos faróis/lanternas.")
    if farois != "Não":
        sets["farois_problema"] = ""
    grave = campo("pendencia_grave")
    if grave == "Sim" and not txt(campo("pendencia_grave_motivo")):
        raise RotaErro("Descreva a pendência grave.")
    if grave != "Sim":
        sets["pendencia_grave_motivo"] = ""
    # a pergunta da placa patrimonial vale para máquinas e implementos
    implemento = v.get("tipo") == IMPLEMENTO["tipo_cadastro"] or bool(campo("roteiro"))
    if campo("categoria") != "Máquina" and not implemento:
        sets["placa_patrimonial"] = ""
    if campo("placa_patrimonial") != "Não":
        sets["placa_patrimonial_nova"] = ""


def conferir_placa_nova(sets, v):
    """Guarda, junto com a placa nova, o número que o cadastro tinha antes dela."""
    if "placa_patrimonial_nova" not in sets:
        return
    nova = txt(sets["placa_patrimonial_nova"])[:30]
    sets["placa_patrimonial_nova"] = nova
    if nova and nova == v.get("placa_patrimonial_nova"):
        return
    anterior = txt(v.get("patrimonio"))
    sets["placa_patrimonial_anterior"] = anterior if nova and anterior != nova else ""


def nome_secretaria(v):
    return txt(v.get("secretaria")) or "(sem secretaria)"


def resumo_geral(app, filtro=lambda v: True):
    vs = [v for v in todos_veiculos(app) if filtro(v)]

    def conta(cond):
        return sum(1 for v in vs if cond(v))

    def com(alerta):
        return conta(lambda v: alerta in v["alertas"])
    r = {"total": len(vs), "total_fotos": sum(v["n_fotos"] for v in vs)}
    for s in ("pendente", "em_andamento", "concluido"):
        r[s] = conta(lambda v, s=s: v["status"] == s)
    r.update(nao_localizado=com("nao_localizado"), campo=com("campo"), avarias=com("avarias"),
             puladas=com("puladas"), pendencia_grave=com("pendencia_grave"), itens=com("itens_faltando"),
             placa_ilegivel=com("placa_ilegivel"), parabrisa=com("parabrisa_quebrado"),
             farois=com("farois_defeito"), sem_placa_patr=com("sem_placa_patr"),
             hodometro=com("hodometro"), devolvida=com("devolvida"),
             veiculos=conta(lambda v: v.get("categoria") == "Veículo"),
             maquinas=conta(lambda v: v.get("categoria") == "Máquina"),
             gps=conta(lambda v: "sem_gps" in v["alertas"] or "gps_impreciso" in v["alertas"]))
    secs = {}
    for v in vs:
        nome = nome_secretaria(v)
        s = secs.setdefault(nome, {"nome": nome, "total": 0, "pendente": 0, "em_andamento": 0,
                                   "concluido": 0, "nao_localizado": 0})
        s["total"] += 1
        s[v["status"]] += 1
        if "nao_localizado" in v["alertas"]:
            s["nao_localizado"] += 1
    r["por_secretaria"] = sorted(secs.values(), key=lambda s: -s["total"])
    r["por_situacao"] = [{"nome": n, "n": conta(lambda v, n=n: v.get("situacao") == n)} for n in SITUACOES]
    r["plotado_sim"] = conta(lambda v: (v.get("plotado") or "").startswith("Sim"))
    r["plotado_prefeitura"] = conta(lambda v: v.get("plotado") == "Sim (Prefeitura)")
    r["plotado_convenio"] = conta(lambda v: v.get("plotado") == "Sim (Convênio)")
    r["plotado_nao"] = conta(lambda v: v.get("plotado") == "Não")
    return r, vs
