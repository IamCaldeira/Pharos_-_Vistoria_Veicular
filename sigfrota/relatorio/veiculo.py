"""Relatório fotográfico de um veículo, máquina ou implemento."""
import json
from datetime import datetime
from pathlib import Path
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.units import cm
from reportlab.platypus import KeepTogether, PageBreak, Paragraph, Spacer, Table, TableStyle

from ..coleta import nome_tipo_vistoria
from ..implementos import nome_resposta, problemas_do_roteiro, texto_do_item, itens_do_roteiro
from .base import (A4, LARGURA, ST, VERMELHO, fmt_data, fmt_gps, imagem, imagem_png, montar, par,
                   tabela_campos)


def _itens_seguranca(v):
    if v.get("situacao") == "Não localizado" or v.get("roteiro_obj"):
        return []
    o = v.get("itens_obj")
    if not o:
        return [("Itens de segurança", "Não verificado", True)]
    if o.get("na"):
        return [("Itens de segurança", "Não se aplica a este veículo/máquina", True)]
    f = lambda k: "Sim" if o.get(k) else "NÃO POSSUI"  # noqa: E731
    return [("Estepe", f("estepe"), False), ("Triângulo", f("triangulo"), False),
            ("Macaco", f("macaco"), False), ("Chave de roda", f("chave_roda"), False)]


def _linhas_roteiro(r):
    if not r:
        return []
    linhas = [("Tipo de implemento", r.get("tipo"), False), ("Acoplamento", r.get("acoplamento"), False),
              ("Acionamento", r.get("acionamento"), False), ("Conservação", r.get("conservacao"), False)]
    for i in itens_do_roteiro(r):
        linhas.append((i["titulo"], texto_do_item(r, i["id"]) or "Não respondido", False))
    return linhas


def _hodometro(v):
    maquina = v.get("categoria") == "Máquina"
    valor = v.get("odometro")
    unidade = "h" if maquina else "km"
    return f"{valor} {unidade}" if valor else ""


def _ficha(v, etapas):
    maquina = v.get("categoria") == "Máquina"
    implemento = bool(v.get("roteiro_obj"))
    itens = [
        ("Tipo de vistoria", nome_tipo_vistoria(v.get("tipo_vistoria")), False),
        ("Situação aparente", v.get("situacao"), False),
        *([("Detalhe", v.get("tipo_detalhe"), True)] if v.get("tipo_detalhe") else []),
        *([("Motorista", f"{v.get('motorista') or ''}  (matrícula {v.get('motorista_matricula') or '—'})", True)]
          if v.get("tipo_vistoria") in ("entrega", "devolucao") else
          [("Nome do motorista", v.get("motorista"), True)]),
        ("Horímetro" if maquina else "Hodômetro", _hodometro(v), False),
        ("Plotado", v.get("plotado"), False),
        *([("Atenção ao hodômetro", v["alerta_hodometro"], True, True)] if v.get("alerta_hodometro") else []),
        *([("Placa legível", v.get("placa_legivel"), False),
           ("Para-brisa quebrado", v.get("parabrisa_quebrado"), False),
           ("Faróis/lanternas funcionando", v.get("farois_funcionando"), False)] if not implemento else []),
        *([("Problema nos faróis/lanternas", v.get("farois_problema"), True)]
          if v.get("farois_funcionando") == "Não" else []),
        ("Categoria", v.get("categoria"), not maquina),
        *([("Placa patrimonial colada", v.get("placa_patrimonial"), False)] if maquina and not implemento else []),
        *([("Nova placa patrimonial", v.get("placa_patrimonial_nova"), False),
           ("Placa anterior", v.get("placa_patrimonial_anterior"), False)] if v.get("placa_patrimonial_nova") else []),
        ("Local verificado", v.get("local_visto"), True),
        ("Onde é utilizado", v.get("uso_local"), True),
        *_linhas_roteiro(v.get("roteiro_obj")),
        *_itens_seguranca(v),
        ("Início", fmt_data(v.get("inicio")), False),
        ("Término", fmt_data(v.get("fim")), False),
        ("Localização (GPS)", fmt_gps(v.get("lat"), v.get("lon"), v.get("acc")), True),
        ("Vistoriador", v.get("vistoriador_nome"), False),
        ("Matrícula", v.get("vistoriador_matricula"), False),
    ]
    if v.get("origem") == "campo":
        itens.append(("Observação do cadastro",
                      "Não constava na lista do patrimônio; cadastrado em campo.", True))
    itens.append(("Observações", v.get("obs"), True))
    return itens


def _pendencias(v, providencias):
    """Pendência grave e problemas do roteiro, com o andamento das providências."""
    linhas = []
    if v.get("pendencia_grave") == "Sim":
        linhas.append(f"<b>Pendência grave:</b> {escape(v.get('pendencia_grave_motivo') or 'sem descrição')}")
    for item, detalhe in problemas_do_roteiro(v.get("roteiro_obj")):
        linhas.append(f"{escape(item)}{' — ' + escape(detalhe) if detalhe else ''}")
    for p in providencias:
        if p.get("estado") == "baixada":
            linhas.append(f"Providência <b>baixada</b> em {escape(fmt_data(p.get('baixada_em')))} por "
                          f"{escape(p.get('baixada_por') or '')}: {escape(p.get('baixa_texto') or '')}")
        else:
            linhas.append(f"Providência <b>aberta</b> desde {escape(fmt_data(p.get('criada_em')))}: "
                          f"{escape(p.get('descricao') or '')}")
    return linhas


def _conferencia(v):
    c = v.get("conferencia")
    if not c:
        return None
    if c == "aguardando":
        return "Aguardando conferência."
    texto = f"{'Aprovada' if c == 'aprovada' else 'Devolvida para complemento'} por " \
            f"{v.get('conferencia_por') or ''} em {fmt_data(v.get('conferencia_em'))}."
    if c == "devolvida" and v.get("conferencia_motivo"):
        texto += f" Motivo: {v['conferencia_motivo']}"
    return texto


def _assinaturas(v, assin):
    larg = (LARGURA - 1.2 * cm) / 2
    if assin:
        quem = assin.get("responsavel")
        vist = _celula_assinatura(assin["vistoriador"], v.get("vistoriador_nome"),
                                  f"Matrícula: {v.get('vistoriador_matricula') or '—'}", "Vistoriador", larg)
        if quem:
            resp = _celula_assinatura(quem["arquivo"], quem["nome"], f"Matrícula: {quem.get('matricula') or '—'}",
                                      "Responsável pelo setor (acompanhou a vistoria)", larg)
        else:
            resp = [Spacer(1, 1.6 * cm), Paragraph(
                f"<b>Sem responsável.</b> {escape(assin.get('sem_responsavel') or '')}", ST["cel"])]
        celulas = [vist, "", resp]
    else:  # vistoria sem assinatura digital: campos em branco para assinar à mão
        celulas = [[Spacer(1, 1.6 * cm), Paragraph(
            f"<b>{escape(v.get('vistoriador_nome') or '')}</b><br/>Matrícula: "
            f"{escape(v.get('vistoriador_matricula') or '')}<br/>Responsável pela vistoria", ST["cel"])], "",
            [Spacer(1, 1.6 * cm), Paragraph("Nome / Matrícula<br/>Responsável do setor", ST["cel"])]]
    t = Table([celulas], colWidths=[larg, 1.2 * cm, larg])
    t.setStyle(TableStyle([("LINEBELOW", (0, 0), (0, 0), 0, colors.white), ("VALIGN", (0, 0), (-1, -1), "TOP"),
                           ("LEFTPADDING", (0, 0), (-1, -1), 2)]))
    return t


def _celula_assinatura(arquivo, nome, matricula, papel, larg):
    try:
        img = imagem_png(arquivo, larg - 0.4 * cm, 2.2 * cm)
    except Exception:
        img = Paragraph("[assinatura não pôde ser exibida]", ST["peq"])
    linha = Table([[""]], colWidths=[larg], rowHeights=[1])
    linha.setStyle(TableStyle([("LINEABOVE", (0, 0), (-1, 0), 0.6, colors.black)]))
    return [img, linha, Paragraph(f"<b>{escape(nome or '')}</b><br/>{escape(matricula)}<br/>{escape(papel)}",
                                  ST["cel"])]


def gerar_relatorio_veiculo(v, fotos, etapas, pasta_fotos, destino, controle=None, assinaturas=None,
                            providencias=()):
    """v: veículo com os campos calculados (veiculo_dict); assinaturas: de assinaturas_de()."""
    st = ST
    historia = [
        Paragraph("RELATÓRIO FOTOGRÁFICO DE " + ("IMPLEMENTO" if v.get("roteiro_obj") else "VEÍCULO / MÁQUINA"),
                  st["titulo"]),
        Paragraph(f"Identificação: <b>{escape(v['chave'])}</b>", st["sub"]),
        Paragraph("DADOS DO CADASTRO PATRIMONIAL", st["secao"]),
        tabela_campos([
            ("Placa", v.get("placa"), False), ("Patrimônio", v.get("patrimonio"), False),
            ("Tipo", v.get("tipo"), False), ("Ano", v.get("ano"), False),
            ("Marca / Modelo", v.get("marca_modelo"), True),
            ("Carroceria", v.get("carroceria"), False), ("Motor", v.get("motor"), False),
            ("Chassi / Série", v.get("chassi"), False), ("Renavam", v.get("renavam"), False),
            ("Secretaria", v.get("secretaria"), True),
            ("Local cadastrado", v.get("local_cadastro"), False), ("Responsável", v.get("responsavel"), False),
            ("Posse", v.get("posse") or "Próprio", False),
            *([("Cedente", v.get("cedente"), False)] if v.get("cedente") else []),
            *([("Cedido a", v.get("cessionario"), False),
               ("Manutenção pelo cessionário", v.get("manutencao_cessionario") or "Não", False)]
              if v.get("cessionario") else []),
        ]),
        Paragraph("DADOS DA VISTORIA", st["secao"]),
        tabela_campos(_ficha(v, etapas)),
    ]
    por_id = {e["id"]: e for e in etapas}
    puladas = [por_id[e]["titulo"] for e in v.get("puladas_lista", []) if e in por_id]
    resumo = []
    if v.get("situacao") == "Não localizado":
        resumo.append("<b>Não localizado</b> durante a vistoria; não há registro fotográfico.")
    if puladas:
        resumo.append("Fotos não realizadas: " + escape("; ".join(puladas)) + ".")
    if v.get("sem_avarias"):
        resumo.append("Avarias: o vistoriador registrou que não há avarias visíveis.")
    pend = _pendencias(v, providencias)
    if pend:
        historia.append(Paragraph("PENDÊNCIAS E PROVIDÊNCIAS", st["secao"]))
        historia += [Paragraph(f"<font color='#b3261e'>×</font> {t}", st["corpo"]) for t in pend]
    conf = _conferencia(v)
    if conf:
        historia += [Paragraph("CONFERÊNCIA", st["secao"]), Paragraph(escape(conf), st["corpo"])]
    if resumo:
        historia.append(Spacer(1, 6))
        historia += [Paragraph(l, st["corpo"]) for l in resumo]

    if fotos:
        historia += [PageBreak(), Paragraph("REGISTRO FOTOGRÁFICO", st["secao"])]
        ordem = {e["id"]: i for i, e in enumerate(etapas)}
        fotos = sorted(fotos, key=lambda f: (ordem.get(f["etapa"], 99), f.get("seq", 1)))
        total = {}
        for f in fotos:
            total[f["etapa"]] = total.get(f["etapa"], 0) + 1
        celulas, largura = [], LARGURA / 2
        for n, f in enumerate(fotos, 1):
            try:
                img = imagem(Path(pasta_fotos) / f["arquivo"], largura - 0.5 * cm, 6.3 * cm)
            except Exception:
                img = Paragraph(f"[Imagem não pôde ser exibida: {escape(f['arquivo'])}]", st["peq"])
            titulo = por_id.get(f["etapa"], {}).get("titulo", f["etapa"])
            if total[f["etapa"]] > 1:
                titulo += f" ({f.get('seq', 1)}/{total[f['etapa']]})"
            legenda = f"<b>{n}. {escape(titulo)}</b>"
            if f.get("legenda"):
                legenda += f" — {escape(f['legenda'])}"
            detalhe = fmt_data(f.get("criado_em"))
            gps = fmt_gps(f.get("lat"), f.get("lon"), f.get("acc"))
            if gps:
                detalhe += f" · GPS {gps}"
            legenda += f"<br/><font size='6.5' color='#555555'>{escape(detalhe)}</font>"
            celulas.append([img, Spacer(1, 2), Paragraph(legenda, st["cel"])])
        if len(celulas) % 2:
            celulas.append("")
        t = Table([celulas[i:i + 2] for i in range(0, len(celulas), 2)], colWidths=[largura, largura])
        t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("BOTTOMPADDING", (0, 0), (-1, -1), 10),
                               ("LEFTPADDING", (0, 0), (-1, -1), 0), ("RIGHTPADDING", (0, 0), (-1, -1), 6)]))
        historia.append(t)

    bloco = [Paragraph("ASSINATURAS", st["secao"]), _assinaturas(v, assinaturas)]
    if assinaturas:
        estado = ("intacta: nada foi alterado depois da assinatura" if assinaturas.get("intacta")
                  else "<font color='#b3261e'><b>ALTERADA depois da assinatura</b></font>")
        bloco += [Spacer(1, 4), Paragraph(
            f"Assinado em {escape(fmt_data(assinaturas.get('em')))}. Vistoria {estado}.<br/>"
            f"Código de integridade: <font size='6.5'>{escape(assinaturas.get('integridade') or '')}</font>",
            st["peq"])]
    historia += [Spacer(1, 14), KeepTogether(bloco)]

    emitido = "Relatório emitido em " + datetime.now().strftime("%d/%m/%Y %H:%M")
    if v.get("vistoriador_nome"):
        emitido += f" · Vistoriador: {v['vistoriador_nome']} (Mat. {v.get('vistoriador_matricula') or '-'})"
    return montar(destino, historia, f"Relatório fotográfico {v['chave']}", emitido, controle)
