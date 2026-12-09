"""Comparativo entre duas vistorias do mesmo veículo: o que mudou e as fotos lado a lado."""
from datetime import datetime
from pathlib import Path
from xml.sax.saxutils import escape

from reportlab.lib.units import cm
from reportlab.platypus import PageBreak, Paragraph, Spacer, Table, TableStyle

from ..coleta import nome_tipo_vistoria, normalizar_hodometro
from ..definicoes import ITENS
from ..implementos import etapas_de, itens_do_roteiro, texto_do_item
from ..util import norm, txt
from .base import (AMBAR_F, CINZA, LARGURA, ST, VERMELHO_F, BORDA, emitido_por, fmt_data, imagem, montar, par)

CONDICOES = [  # campo, rótulo, resposta boa
    ("placa_legivel", "Placa legível", "Sim"), ("parabrisa_quebrado", "Para-brisa quebrado", "Não"),
    ("farois_funcionando", "Faróis/lanternas funcionando", "Sim"),
    ("placa_patrimonial", "Placa patrimonial colada", "Sim"),
]


def _avarias(lado):
    return [f for f in lado["fotos"] if f["etapa"] == "avarias"]


def _sem_par(fotos, outras):
    """Foto sem par do outro lado: pelo mesmo arquivo (etapa mantida) ou pela legenda."""
    arquivos = {Path(f["arquivo"]).stem for f in outras}
    textos = {norm(f.get("legenda")) for f in outras if norm(f.get("legenda"))}
    return [f for f in fotos if Path(f["arquivo"]).stem not in arquivos
            and (not outras or (f.get("legenda") and norm(f["legenda"]) not in textos))]


def _leitura(v):
    n = normalizar_hodometro(v.get("odometro"))
    return float(str(n).replace(",", ".")) if n else None


def _item(v, id_):
    o = v.get("itens_obj")
    return "" if not o else "Não se aplica" if o.get("na") else "Possui" if o.get(id_) else "Não possui"


def comparar(antes, depois):
    """Linhas [rótulo, antes, depois, piorou] e os destaques em texto."""
    a, d = antes["v"], depois["v"]
    destaques = []
    linhas = [
        ["Data", fmt_data(a.get("fim") or a.get("inicio")), fmt_data(d.get("fim") or d.get("inicio")), False],
        ["Tipo de vistoria", nome_tipo_vistoria(a.get("tipo_vistoria")), nome_tipo_vistoria(d.get("tipo_vistoria")), False],
        ["Vistoriador", a.get("vistoriador_nome"), d.get("vistoriador_nome"), False],
        ["Motorista", a.get("motorista"), d.get("motorista"), False],
        ["Situação aparente", a.get("situacao"), d.get("situacao"), False],
    ]
    ra, rd = a.get("roteiro_obj"), d.get("roteiro_obj")
    implemento = ra or rd
    maquina = d.get("categoria") == "Máquina"
    na, nd = _leitura(a), _leitura(d)
    dif = None if na is None or nd is None else round((nd - na) * 10) / 10
    if not implemento:
        unidade = "h" if maquina else "km"
        extra = "" if dif is None else f" ({'+' if dif >= 0 else ''}{dif:g} {unidade})"
        linhas.append(["Horímetro" if maquina else "Hodômetro", txt(a.get("odometro")),
                       txt(d.get("odometro")) + extra, dif is not None and dif < 0])
    if dif is not None and dif < 0 and not implemento:
        destaques.append(f"O {'horímetro' if maquina else 'hodômetro'} diminuiu")
    if implemento:
        _roteiro(ra, rd, linhas, destaques)
    else:
        for id_, nome in ITENS:
            sumiu = _item(a, id_) == "Possui" and _item(d, id_) == "Não possui"
            linhas.append([nome, _item(a, id_), _item(d, id_), sumiu])
            if sumiu:
                destaques.append(f"Item que sumiu: {nome}")
    for campo, nome, bom in CONDICOES:
        if not a.get(campo) and not d.get(campo):
            continue
        piorou = bool(d.get(campo)) and d[campo] != bom and a.get(campo) != d[campo]
        linhas.append([nome, a.get(campo), d.get(campo), piorou])
        if piorou:
            destaques.append(f'{nome}: passou a "{d[campo]}"')
    grave = lambda v: (txt(v.get("pendencia_grave_motivo")) or "Sim") if v.get("pendencia_grave") == "Sim" else "Não"  # noqa: E731
    nova_grave = d.get("pendencia_grave") == "Sim" and a.get("pendencia_grave") != "Sim"
    linhas.append(["Pendência grave", grave(a), grave(d), nova_grave])
    if nova_grave:
        destaques.append(f"Pendência grave nova: {grave(d)}")
    novas = _sem_par(_avarias(depois), _avarias(antes))
    ausentes = _sem_par(_avarias(antes), _avarias(depois))
    destaques += [f"Avaria nova: {f.get('legenda') or 'ver foto (sem legenda)'}" for f in novas]
    destaques += [f"Não registrada agora: {f.get('legenda') or 'avaria sem legenda'}" for f in ausentes]
    return linhas, destaques, {f["arquivo"] for f in novas}


def _roteiro(a, d, linhas, destaques):
    piora = {"ok": 0, "na": 0, "defeito": 1, "falta": 2}
    linhas.append(["Conservação", (a or {}).get("conservacao"), (d or {}).get("conservacao"), False])
    itens = {i["id"]: i for i in [*itens_do_roteiro(a), *itens_do_roteiro(d)]}
    for id_, i in itens.items():
        ia, idd = ((a or {}).get("itens") or {}).get(id_), ((d or {}).get("itens") or {}).get(id_)
        if not ia and not idd:
            continue
        ca, cd = ((a or {}).get("contagens") or {}).get(id_), ((d or {}).get("contagens") or {}).get(id_)
        menos = (ca["total"] - ca["faltando"] - (cd["total"] - cd["faltando"])) if ca and cd else 0
        piorou = bool(ia) and piora.get(idd, 0) > piora.get(ia, 0)
        linhas.append([i["titulo"], texto_do_item(a, id_), texto_do_item(d, id_), piorou or menos > 0])
        if menos > 0:
            destaques.append(f"Peças a menos em {i['titulo']}: {menos}")
        elif piorou:
            destaques.append(f'{i["titulo"]}: passou a "{texto_do_item(d, id_)}"')


def responsabilidade(a, d):
    """Entrega seguida de devolução: quem estava com o bem no período."""
    if a.get("tipo_vistoria") != "entrega" or d.get("tipo_vistoria") != "devolucao":
        return None
    quem = lambda v: f"{v.get('motorista')} (matrícula {v.get('motorista_matricula')})"  # noqa: E731
    dia = lambda v: fmt_data(v.get("fim") or v.get("inicio"))[:10]  # noqa: E731
    texto = (f"O bem foi entregue a {quem(a)} em {dia(a)} e devolvido em {dia(d)}. "
             "O que aparece como novo ou ausente neste comparativo surgiu nesse período.")
    if norm(a.get("motorista_matricula")) != norm(d.get("motorista_matricula")):
        texto += f" Atenção: a devolução foi registrada em nome de {quem(d)}."
    return texto


def _tabela(linhas):
    larg = [LARGURA * 0.26, LARGURA * 0.37, LARGURA * 0.37]
    dados = [[par("", "cel"), par("Anterior", "rotulo"), par("Atual", "rotulo")]]
    cmds = [("GRID", (0, 0), (-1, -1), 0.4, BORDA), ("BACKGROUND", (0, 0), (-1, 0), CINZA),
            ("VALIGN", (0, 0), (-1, -1), "TOP")]
    for i, (rotulo, antes, depois, piorou) in enumerate(linhas, 1):
        mudou = txt(antes) != txt(depois) and rotulo not in ("Data", "Vistoriador")
        if piorou:
            cmds.append(("BACKGROUND", (0, i), (-1, i), VERMELHO_F))
        elif mudou:
            cmds.append(("BACKGROUND", (0, i), (-1, i), AMBAR_F))
        dados.append([par(rotulo, "rotulo"), par(antes, "cel"), par(depois, "cel")])
    t = Table(dados, colWidths=larg, repeatRows=1)
    t.setStyle(TableStyle(cmds))
    return t


def _celula(lado, f, largura, nova):
    if not f:
        return par("Sem foto", "peq")
    try:
        img = imagem(Path(lado["pasta"]) / f["arquivo"], largura - 0.2 * cm, 6 * cm)
    except Exception:
        img = par("[Foto não pôde ser exibida]", "peq")
    rotulo = "<font color='#b3261e'><b>AVARIA NOVA</b></font>  " if nova else ""
    texto = " · ".join(x for x in [escape(txt(f.get("legenda"))), fmt_data(f.get("criado_em"))] if x)
    return [img, Spacer(1, 2), Paragraph(rotulo + texto, ST["cel"])]


def _fotos(antes, depois, novas):
    largura = (LARGURA - 14) / 2
    blocos = []
    etapas = {e["id"]: e for e in [*etapas_de(antes["v"]), *etapas_de(depois["v"])]}
    for etapa in etapas.values():
        doe = lambda lado: sorted((f for f in lado["fotos"] if f["etapa"] == etapa["id"]),  # noqa: E731
                                  key=lambda f: f.get("seq", 1))
        a, d = doe(antes), doe(depois)
        linhas = []
        for i in range(max(len(a), len(d))):
            esq = _celula(antes, a[i] if i < len(a) else None, largura, False)
            dir_ = _celula(depois, d[i] if i < len(d) else None, largura,
                           bool(i < len(d) and d[i]["arquivo"] in novas))
            if i == 0:
                esq = [par(f"{etapa['titulo']} · anterior", "rotulo"), esq]
                dir_ = [par("atual", "rotulo"), dir_]
            linhas.append([esq, "", dir_])
        if linhas:
            t = Table(linhas, colWidths=[largura, 14, largura])
            t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LEFTPADDING", (0, 0), (-1, -1), 0),
                                   ("RIGHTPADDING", (0, 0), (-1, -1), 0), ("BOTTOMPADDING", (0, 0), (-1, -1), 8)]))
            blocos.append(t)
    return blocos


def gerar_comparativo(antes, depois, destino, controle, usuario):
    """antes e depois: {"v": veículo daquela vistoria, "fotos": [...], "pasta": Path}."""
    chave = depois["v"]["chave"]
    linhas, destaques, novas = comparar(antes, depois)
    historia = [
        Paragraph("COMPARATIVO DE VISTORIAS", ST["titulo"]),
        Paragraph(escape(f"{chave}  ·  {depois['v'].get('marca_modelo') or ''}  ·  "
                         f"{depois['v'].get('secretaria') or ''}"), ST["sub"]),
        Paragraph("O QUE MUDOU", ST["secao"]),
        *([Paragraph(f"<font color='#b3261e'>×</font> {escape(t)}", ST["corpo"]) for t in destaques]
          or [Paragraph("Nenhuma piora, item ausente ou avaria nova registrada.", ST["corpo"])]),
    ]
    texto = responsabilidade(antes["v"], depois["v"])
    if texto:
        historia += [Paragraph("RESPONSABILIDADE NO PERÍODO", ST["secao"]), Paragraph(escape(texto), ST["corpo"])]
    historia += [Spacer(1, 8), _tabela(linhas), Spacer(1, 4),
                 Paragraph("As avarias são comparadas pela legenda: confira as fotos antes de atribuir "
                           "responsabilidade.", ST["peq"]), PageBreak(), *_fotos(antes, depois, novas)]
    return montar(destino, historia, f"Comparativo de vistorias {chave}", emitido_por(usuario), controle)
