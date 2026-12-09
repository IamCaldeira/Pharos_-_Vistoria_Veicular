"""Cadastro, ficha, conferência, planilhas, resumo e configuração."""
import re
import shutil
import sqlite3
import time

from .. import conferencia as conf
from ..arquivos import apagar_arquivo_foto, pasta_fotos, pdf_path
from ..assinaturas import apagar_imagens, assinaturas_de
from ..coleta import (alerta_hodometro, conferir_hodometro, conferir_tipo, nome_tipo_vistoria)
from ..db import nova_base
from ..definicoes import CAD, GPS_RUIM, ITENS, SITUACOES, TIPOS, TIPOS_VISTORIA, VIST
from ..erros import RotaErro
from ..historico import arquivar
from ..implementos import ETAPAS_IMPLEMENTO, IMPLEMENTO, ler_roteiro, problemas_do_roteiro
from ..permissoes import exigir_visivel, visivel
from ..planilha import csv_bytes, importar, ler_planilha, modelo_csv
from ..posse import CEDIDO, EMPRESTADO, conferir_posse, limpar_partes
from ..providencias import (atualizar_descricao, providencias_de, registrar_providencia,
                            registrar_troca_de_placa)
from ..regras import (achar, conferir_placa_nova, fotos_do_veiculo, gravar_cadastro, limpar_itens,
                      nome_secretaria, resumo_geral, todos_veiculos, validar_defeitos, veiculo_dict)
from ..definicoes import ETAPAS
from ..secretarias import TROCA_SO_POR_TRANSFERENCIA, troca_de_secretaria
from ..util import agora, calcular_chave, carimbo, norm, txt

CSV = "text/csv; charset=utf-8"


def _anexo(nome):
    return {"Content-Disposition": f'attachment; filename="{nome}"'}


def config(p, _):
    app = p.app
    esquema = "https" if app.https_ativo else "http"
    porta = app.porta_https if app.https_ativo else app.porta_http
    urls = [{"ip": ip, "painel": f"http://{ip}:{app.porta_http}",
             "certificado": f"http://{ip}:{app.porta_http}/certificado",
             "app": f"https://{ip}:{app.porta_app}" if app.app_ativo else ""} for ip in app.ips_locais()]
    p.json({"ok": True, "etapas": ETAPAS, "implemento": {**IMPLEMENTO, "etapas": ETAPAS_IMPLEMENTO},
            "situacoes": SITUACOES, "tipos": TIPOS, "itens": [{"id": i, "titulo": t} for i, t in ITENS],
            "tipos_vistoria": [{"id": i, "titulo": t} for i, t in TIPOS_VISTORIA], "https_ativo": app.https_ativo,
            "app_ativo": app.app_ativo, "urls": urls, "pdf_ok": app.gerar_pdf_veiculo is not None,
            "qr_ok": True, "gps_ruim": GPS_RUIM, "esquema": esquema, "porta": porta,
            "ca_ok": (app.cert_dir / "ca.pem").exists()})


def listar(p, _):
    q, filtro, secretaria = norm(p.q("q")), p.q("filtro", "todos"), p.q("secretaria")
    try:
        limite = int(p.q("limite", "0") or 0)
    except ValueError:
        limite = 0
    campos = ["chave", "patrimonio", "placa", "marca_modelo", "secretaria", "tipo", "carroceria",
              "cedente", "cessionario"]
    com_prov = {l["veiculo_ident"] for l in p.app.banco.todos(
        "SELECT veiculo_ident FROM providencias WHERE estado='aberta'")}

    def passa(v):
        if not visivel(p.usuario, v):
            return False
        if secretaria and nome_secretaria(v) != secretaria:
            return False
        if q and q not in norm(" ".join(txt(v.get(k)) for k in campos)):
            return False
        if filtro in ("pendente", "em_andamento", "concluido") and v["status"] != filtro:
            return False
        if filtro in ("nao_localizado", "campo", "avarias", "puladas", "pendencia_grave", "hodometro", "devolvida") \
                and filtro not in v["alertas"]:
            return False
        if filtro == "aguardando_conferencia" and v.get("conferencia") != "aguardando":
            return False
        if filtro == "devolvidas" and v.get("conferencia") != "devolvida":
            return False
        if filtro == "providencia" and v["ident"] not in com_prov:
            return False
        if filtro == "cedidos" and v.get("posse") != CEDIDO:
            return False
        if filtro == "emprestados" and v.get("posse") != EMPRESTADO:
            return False
        if filtro == "itens" and "itens_faltando" not in v["alertas"]:
            return False
        if filtro == "gps" and not ({"sem_gps", "gps_impreciso"} & set(v["alertas"])):
            return False
        return True
    lista = [v for v in todos_veiculos(p.app, p.q("completo") == "1") if passa(v)]
    p.json({"ok": True, "veiculos": lista[:limite] if limite else lista})


def ficha(p, m):
    from .secretarias import historico_de
    v = achar(p.app, int(m[1]))
    exigir_visivel(p.usuario, v)
    p.json({"ok": True, "veiculo": veiculo_dict(p.app, v, True), "pode_conferir": conf.pode_conferir(p.usuario),
            "providencias": providencias_de(p.app, v["ident"]), "assinatura": _assinatura(p.app, v),
            **historico_de(p.app, p.usuario, "veiculo", v["id"])})


def _assinatura(app, v):
    a = assinaturas_de(v, fotos_do_veiculo(app, v["id"]), pasta_fotos(app, v["chave"]))
    if not a:
        return None
    base, r = f"/api/veiculos/{v['id']}/assinatura/", a["responsavel"]
    return {"em": a.get("em"), "integridade": a["integridade"], "intacta": a["intacta"],
            "sem_responsavel": a.get("sem_responsavel") or "", "vistoriador": base + "vistoriador",
            "responsavel": r and {"nome": r["nome"], "matricula": r["matricula"], "url": base + "responsavel"}}


def assinatura_imagem(p, m):
    v = achar(p.app, int(m[1]))
    exigir_visivel(p.usuario, v)
    a = assinaturas_de(v, fotos_do_veiculo(p.app, v["id"]), pasta_fotos(p.app, v["chave"]))
    caminho = a and (a["vistoriador"] if m[2] == "vistoriador" else a["responsavel"] and a["responsavel"]["arquivo"])
    if not caminho:
        raise RotaErro("Assinatura não encontrada", 404)
    p.arquivo(caminho, extra={"Cache-Control": "private, no-store"})


def resumo(p, _):
    p.json({"ok": True, **resumo_geral(p.app, lambda v: visivel(p.usuario, v))[0]})


def criar_veiculo(p, _):
    d = p.corpo_json()
    origem = "campo" if d.get("origem") == "campo" else "painel"
    if origem == "campo":
        p.exigir_modulo("vistoria")
    else:
        p.exigir_admin()
    chave = calcular_chave(d.get("placa"), d.get("patrimonio"))
    if not chave:
        raise RotaErro("Informe a placa ou o número de patrimônio.")
    campos = {k: txt(d[k]) for k in CAD if txt(d.get(k))}
    conferir_posse(campos)
    limpar_partes(campos)
    banco = p.app.banco
    with banco.tx():
        if banco.um("SELECT 1 FROM veiculos WHERE chave=?", chave):
            raise RotaErro(f"Já existe um veículo com a identificação {chave}.")
        id_ = banco.inserir("veiculos", {"chave": chave, "criado_em": agora(), "origem": origem, **campos})
    p.auditoria["alvo"] = chave
    p.json({"ok": True, "id": id_, "chave": chave})


def _texto_do_roteiro(d):
    r = ler_roteiro(d)
    import json
    return json.dumps(r, ensure_ascii=False) if r else ""


def _salvar(app, v, d, u):
    if "secretaria" in d and troca_de_secretaria(v["secretaria"], txt(d["secretaria"])):
        raise RotaErro(TROCA_SO_POR_TRANSFERENCIA)
    conferir_posse(d, v)
    gravar_cadastro(app, v, d)
    sets = {k: txt(d[k]) for k in VIST if k in d}
    validar_defeitos(sets, v)
    conferir_placa_nova(sets, v)
    if any(k in d for k in ("tipo_vistoria", "motorista_matricula", "tipo_detalhe")):
        conferir_tipo(app, sets, v)
    conferir_hodometro(sets, v)
    if "itens" in d:
        sets["itens"] = limpar_itens(d["itens"])
    if "roteiro" in d:
        sets["roteiro"] = _texto_do_roteiro(d["roteiro"])
    if v["status"] == "concluido" and ("odometro" in sets or "categoria" in sets):
        sets["alerta_hodometro"] = alerta_hodometro(app, {**v, **sets})
    app.banco.atualizar("veiculos", sets, v["id"])
    depois = achar(app, v["id"])
    if v.get("pendencia_grave") != "Sim":
        registrar_providencia(app, depois, "Ficha do veículo")
    else:
        atualizar_descricao(app, depois)
    registrar_troca_de_placa(app, depois, "Ficha do veículo")


def _reiniciar(app, v, d, u):
    motivo = txt(d.get("motivo"))[:500]
    if not motivo:
        raise RotaErro("Informe o motivo.")
    arquivar(app, v, "Reiniciada", motivo, u["nome"])
    for f in fotos_do_veiculo(app, v["id"]):
        apagar_arquivo_foto(app, v["chave"], f["arquivo"])
    app.banco.rodar("DELETE FROM fotos WHERE veiculo_id=?", v["id"])
    apagar_imagens(pasta_fotos(app, v["chave"]))
    nulos = ["tipo_vistoria", "motorista_matricula", "tipo_detalhe", "alerta_hodometro", "situacao", "odometro",
             "local_visto", "uso_local", "motorista", "plotado", "placa_legivel", "parabrisa_quebrado",
             "farois_funcionando", "farois_problema", "categoria", "placa_patrimonial",
             "placa_patrimonial_nova", "placa_patrimonial_anterior", "itens", "roteiro", "obs",
             "vistoriador_nome", "vistoriador_matricula", "inicio", "fim", "lat", "lon", "acc",
             "pendencia_grave", "pendencia_grave_motivo"]
    app.banco.atualizar("veiculos", {"status": "pendente", "puladas": "[]", "sem_avarias": 0,
                                     **conf.SEM_CONFERENCIA, "assinaturas": "", **{k: None for k in nulos}}, v["id"])
    pdf_path(app, v["chave"]).unlink(missing_ok=True)


def _excluir(app, v, d, u):
    from .secretarias import descartar_transferencias
    pasta = pasta_fotos(app, v["chave"])
    if pasta.exists():
        destino = app.excl_dir / f"{v['chave']}_{int(time.time())}"
        while destino.exists():
            destino = destino.with_name(destino.name + "_")
        shutil.move(str(pasta), str(destino))
    app.banco.rodar("DELETE FROM fotos WHERE veiculo_id=?", v["id"])
    descartar_transferencias(app, v["id"])
    app.banco.rodar("DELETE FROM veiculos WHERE id=?", v["id"])


ACOES = {"salvar": _salvar, "reiniciar": _reiniciar, "excluir": _excluir,
         "conferencia": lambda app, v, d, u: conf.conferir(app, v, d, u)}


def acao_veiculo(p, m):
    app, u, vid, acao = p.app, p.usuario, int(m[1]), m[2]
    d = p.corpo_json() if p.corpo else {}
    if acao in ("salvar", "excluir"):
        p.exigir_admin()
    elif acao == "conferencia":
        if not conf.pode_conferir(u):
            raise RotaErro("Seu usuário não confere vistorias.", 403)
        atual = app.banco.um("SELECT roteiro FROM veiculos WHERE id=?", vid) or {}
        etapas = ", ".join(conf.nomes_das_etapas(atual, d["etapas"])) if isinstance(d.get("etapas"), list) else ""
        p.auditoria["detalhe"] = " · ".join(x for x in (txt(d.get("decisao")), etapas, txt(d.get("motivo"))) if x)[:500]
    elif acao in ACOES or acao == "pdf":
        p.exigir_modulo("relatorios" if acao == "pdf" else "vistoria")
    if acao == "reiniciar":
        p.exigir_admin()
        p.auditoria["detalhe"] = txt(d.get("motivo"))[:500]
    exigir_visivel(u, achar(app, vid))

    def url_pdf():
        return f"/relatorios/{achar(app, vid)['chave']}_relatorio.pdf"
    if acao == "pdf":
        if not app.gerar_pdf_veiculo:
            raise RotaErro("Gerador de PDF indisponível (instale: reportlab e pillow).")
        app.gerar_pdf_veiculo(vid, u)
        return p.json({"ok": True, "url": f"{url_pdf()}?t={int(time.time())}"})
    if acao not in ACOES:
        raise RotaErro("Ação inválida.", 404)
    with app.banco.tx():
        ACOES[acao](app, achar(app, vid), d, u)
    if acao == "excluir":
        return p.json({"ok": True})
    if acao == "conferencia" and app.gerar_pdf_veiculo:
        try:  # o relatório passa a mostrar a decisão
            app.gerar_pdf_veiculo(vid, u)
        except Exception as e:  # noqa: BLE001
            app.log(f"  [!] PDF não gerado: {e}")
    p.json({"ok": True, "veiculo": veiculo_dict(app, achar(app, vid), True)})


def importar_planilha(p, _):
    p.exigir_admin()
    linhas = ler_planilha(p.q("nome", "planilha.csv"), p.corpo)
    with p.app.banco.tx():
        r = importar(p.app, linhas)
    p.auditoria["detalhe"] = f"{r['inseridos']} novo(s), {r['atualizados']} atualizado(s), {r['n_erros']} linha(s) com erro"
    p.json({"ok": True, **r})


_CAB_MODELO = ["Patrimonio", "Placa", "Tipo", "Marca/Modelo", "Carroceria", "Ano", "Chassi/Serie", "Motor",
               "Renavam", "Secretaria", "Posse", "Cedido por", "Cedido para",
               "Manutenção por conta do cessionário", "Local", "Responsavel", "Situacao"]
# dados inventados, só para mostrar como preencher
_EXEMPLOS = [
    ["10001", "ABC1D23", "Automóvel", "Fiat Uno 1.0", "Hatch", "2020/2021", "EXEMPLOCHASSI0001", "EXEMPLOMOTOR01",
     "01234567890", "Secretaria de Saúde", "Próprio", "", "", "", "Garagem central", "João Exemplo", "Em uso"],
    ["10002", "", "Trator", "Massey Ferguson 4275", "", "2018", "EXEMPLOSERIE0002", "", "",
     "Secretaria de Agricultura", "Próprio cedido a terceiros", "", "Associação Exemplo", "Sim", "Zona rural",
     "Maria Exemplo", "Em uso"],
    ["10003", "", "Implemento / Reboque", "Grade aradora 14 discos", "", "2015", "", "", "",
     "Secretaria de Agricultura", "Cedido por terceiros", "Órgão Exemplo", "", "", "Pátio de máquinas", "", "Parado"],
]


def modelo(p, _):
    p.enviar(modelo_csv(_CAB_MODELO, _EXEMPLOS), CSV, 200, _anexo("modelo_importacao.csv"))


def _decimal(x):
    if x is None:
        return ""
    n = round(x, 7)
    return (f"{n:.1f}" if float(n).is_integer() else str(n)).replace(".", ",")


def _item(v, k):
    o = v.get("itens_obj")
    return "" if not o else "N/A" if o.get("na") else "Sim" if o.get(k) else "Não"


def exportar(p, _):
    colunas = ["identificacao", "patrimonio", "placa", "tipo", "marca_modelo", "carroceria", "ano", "chassi", "motor",
               "renavam", "secretaria", "posse", "cedente", "cessionario", "manutencao_cessionario",
               "local_cadastro", "responsavel", "situacao_cadastro", "status", "situacao_aparente",
               "hodometro_horimetro", "local_verificado", "onde_utilizado", "motorista", "plotado", "placa_legivel",
               "parabrisa_quebrado", "farois_funcionando", "problema_farois", "categoria",
               "placa_patrimonial_colada", "estepe", "triangulo", "macaco", "chave_de_roda", "observacoes",
               "vistoriador", "matricula", "inicio", "fim", "latitude", "longitude", "precisao_m", "n_fotos",
               "etapas_puladas", "alertas", "origem", "pendencia_grave", "pendencia_grave_motivo", "tipo_vistoria",
               "matricula_motorista", "detalhe_tipo_vistoria", "alerta_hodometro", "tipo_implemento",
               "conservacao_implemento", "problemas_implemento"]
    linhas = []
    for v in todos_veiculos(p.app):
        if not visivel(p.usuario, v):
            continue
        r = v.get("roteiro_obj") or {}
        g = lambda k: v.get(k) or ""  # noqa: E731
        linhas.append([v["chave"], g("patrimonio"), g("placa"), g("tipo"), g("marca_modelo"), g("carroceria"),
                       g("ano"), g("chassi"), g("motor"), g("renavam"), g("secretaria"), g("posse"), g("cedente"),
                       g("cessionario"), g("manutencao_cessionario"), g("local_cadastro"), g("responsavel"),
                       g("situacao_cadastro"), v["status"], g("situacao"), g("odometro"), g("local_visto"),
                       g("uso_local"), g("motorista"), g("plotado"), g("placa_legivel"), g("parabrisa_quebrado"),
                       g("farois_funcionando"), g("farois_problema"), g("categoria"), g("placa_patrimonial"),
                       _item(v, "estepe"), _item(v, "triangulo"), _item(v, "macaco"), _item(v, "chave_roda"),
                       g("obs"), g("vistoriador_nome"), g("vistoriador_matricula"), g("inicio"), g("fim"),
                       _decimal(v.get("lat")), _decimal(v.get("lon")), _decimal(v.get("acc")), v["n_fotos"],
                       ",".join(v["puladas_lista"]), "; ".join(v["alertas_texto"]), g("origem"),
                       g("pendencia_grave"), g("pendencia_grave_motivo"),
                       "" if v["status"] == "pendente" else nome_tipo_vistoria(v.get("tipo_vistoria")),
                       g("motorista_matricula"), g("tipo_detalhe"), g("alerta_hodometro"), r.get("tipo", ""),
                       r.get("conservacao", ""), "; ".join(i for i, _ in problemas_do_roteiro(v.get("roteiro_obj")))])
    p.enviar(csv_bytes(colunas, linhas), CSV, 200, _anexo(f"frota_{carimbo(False)}.csv"))


def zerar_banco(app):
    """Apaga veículos e fotos. Antes, guarda cópia do banco e move fotos e PDFs."""
    from .secretarias import descartar_transferencias
    ts = carimbo()
    copias = app.dados / "backups"
    copias.mkdir(parents=True, exist_ok=True)
    copia = copias / f"frota_{ts}.db"
    while copia.exists():
        copia = copia.with_name(copia.stem + "_.db")
    destino = sqlite3.connect(copia)
    app.banco.db.backup(destino)
    destino.close()
    with app.banco.tx():
        n = app.banco.um("SELECT COUNT(*) AS n FROM veiculos")["n"]
        for t in ("fotos", "historico", "providencias", "vistorias"):
            app.banco.rodar(f"DELETE FROM {t}")
        descartar_transferencias(app)
        app.banco.rodar("DELETE FROM veiculos")
        nova_base(app.banco)
    guardados = app.excl_dir / f"zerado_{ts}"
    for origem in (app.fotos_dir, app.rel_dir, app.arquivo_dir, app.recebidos_dir):
        if origem.exists() and any(origem.iterdir()):
            guardados.mkdir(parents=True, exist_ok=True)
            shutil.move(str(origem), str(guardados / origem.name))
        origem.mkdir(parents=True, exist_ok=True)
    for mini in app.mini_dir.glob("*"):
        mini.unlink(missing_ok=True)
    app.log(f"[!] Banco zerado ({n} veículos). Cópia em {copia}")
    return {"apagados": n, "copia": str(copia)}


def zerar(p, _):
    p.exigir_admin()
    if p.corpo_json().get("confirmacao") != "ZERAR":
        raise RotaErro("Confirmação incorreta.")
    r = zerar_banco(p.app)
    p.auditoria["detalhe"] = f"{r['apagados']} veículo(s) apagado(s). Cópia em {r['copia']}"
    p.json({"ok": True, **r})


PUBLICAS = [("GET", "/api/config", config)]
PROTEGIDAS = [
    ("GET", "/api/resumo", resumo),
    ("GET", "/api/veiculos", listar),
    ("GET", re.compile(r"/api/veiculos/(\d+)/assinatura/(vistoriador|responsavel)"), assinatura_imagem),
    ("GET", re.compile(r"/api/veiculos/(\d+)"), ficha),
    ("GET", "/api/modelo.csv", modelo),
    ("GET", "/api/exportar.csv", exportar),
    ("POST", "/api/veiculos", criar_veiculo),
    ("POST", re.compile(r"/api/veiculos/(\d+)/(\w+)"), acao_veiculo),
    ("POST", "/api/importar", importar_planilha),
    ("POST", "/api/zerar_banco", zerar),
]
