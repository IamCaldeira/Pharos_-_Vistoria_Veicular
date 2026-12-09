"""Relatório geral da frota, por secretaria e de pendências."""
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.units import cm
from reportlab.platypus import KeepTogether, PageBreak, Paragraph, Spacer, Table, TableStyle

from .base import LARGURA, ST, emitido_por, montar, par, tabela_campos, tabela_quadro

STATUS = {"pendente": "Pendente", "em_andamento": "Em andamento", "concluido": "Concluído"}


def _quadro(veiculos):
    cab = ["Identificação", "Patrimônio", "Tipo", "Marca / Modelo", "Secretaria", "Situação", "Status", "Alertas"]
    cw = [2.4 * cm, 1.7 * cm, 1.9 * cm, 3.1 * cm, 2.9 * cm, 1.9 * cm, 1.7 * cm]
    cw.append(LARGURA - sum(cw))
    linhas = [[v["chave"], v["patrimonio"], v["tipo"], v["marca_modelo"], v["secretaria"], v["situacao"],
               STATUS.get(v["status"], v["status"]), "; ".join(v.get("alertas_texto", []))] for v in veiculos]
    return tabela_quadro(cab, cw, linhas)


def gerar_relatorio_geral(resumo, veiculos, usuario, destino, controle=None):
    st = ST
    historia = [
        Paragraph("RELATÓRIO CONSOLIDADO DO LEVANTAMENTO DA FROTA", st["titulo"]),
        Paragraph("Veículos e máquinas de propriedade do Município", st["sub"]),
        Paragraph("RESUMO GERAL", st["secao"]),
        tabela_campos([
            ("Total", resumo["total"], False), ("Fotos registradas", resumo["total_fotos"], False),
            ("Concluídos", resumo["concluido"], False), ("Em andamento", resumo["em_andamento"], False),
            ("Pendentes", resumo["pendente"], False), ("Não localizados", resumo["nao_localizado"], False),
            ("Cadastrados em campo", resumo["campo"], False), ("Com fotos puladas", resumo["puladas"], False),
            ("Com avarias registradas", resumo["avarias"], False),
            ("Com pendência grave", resumo["pendencia_grave"], False),
            ("Itens de segurança ausentes", resumo["itens"], False),
            ("Placa ilegível", resumo["placa_ilegivel"], False),
            ("Para-brisa quebrado", resumo["parabrisa"], False),
            ("Faróis/lanternas com defeito", resumo["farois"], False),
            ("Hodômetro suspeito", resumo["hodometro"], False),
            ("Veículos / Máquinas", f"{resumo['veiculos']} / {resumo['maquinas']}", False),
            ("Máquinas sem placa patrimonial", resumo["sem_placa_patr"], False),
            ("Plotados / Não plotados", f"{resumo['plotado_sim']} / {resumo['plotado_nao']}", False),
            ("Sem GPS / GPS impreciso", resumo["gps"], False),
        ]),
        Paragraph("POR SECRETARIA", st["secao"]),
    ]
    linhas = [[s["nome"], s["total"], s["concluido"], s["em_andamento"], s["pendente"], s["nao_localizado"]]
              for s in resumo["por_secretaria"]]
    historia.append(tabela_quadro(["Secretaria", "Total", "Concluídos", "Em and.", "Pendentes", "Não loc."],
                                  [LARGURA - 5 * 2.2 * cm] + [2.2 * cm] * 5, linhas))
    historia += [PageBreak(), Paragraph("QUADRO GERAL DA FROTA", st["secao"]), _quadro(veiculos)]
    return montar(destino, historia, "Relatório consolidado da frota", emitido_por(usuario), controle)


def gerar_relatorio_secretaria(nome, veiculos, usuario, destino, controle=None):
    n = lambda f: sum(1 for v in veiculos if f(v))  # noqa: E731
    historia = [
        Paragraph("RELATÓRIO DA FROTA POR SECRETARIA", ST["titulo"]),
        Paragraph(f"<b>{escape(nome)}</b>", ST["sub"]),
        Paragraph("RESUMO", ST["secao"]),
        tabela_campos([
            ("Total", len(veiculos), False),
            ("Concluídos", n(lambda v: v["status"] == "concluido"), False),
            ("Em andamento", n(lambda v: v["status"] == "em_andamento"), False),
            ("Pendentes", n(lambda v: v["status"] == "pendente"), False),
            ("Não localizados", n(lambda v: "nao_localizado" in v["alertas"]), False),
            ("Em uso", n(lambda v: v["situacao"] == "Em uso"), False),
            ("Parados", n(lambda v: v["situacao"] == "Parado"), False),
            ("Em oficina", n(lambda v: v["situacao"] == "Em oficina"), False),
            ("Com avarias registradas", n(lambda v: "avarias" in v["alertas"]), False),
            ("Com pendência grave", n(lambda v: "pendencia_grave" in v["alertas"]), False),
            ("Itens de segurança ausentes", n(lambda v: "itens_faltando" in v["alertas"]), False),
            ("Hodômetro suspeito", n(lambda v: "hodometro" in v["alertas"]), False),
        ]),
        Paragraph("VEÍCULOS E MÁQUINAS DA SECRETARIA", ST["secao"]),
        _quadro(veiculos),
    ]
    return montar(destino, historia, f"Frota - {nome}", emitido_por(usuario), controle)


def gerar_pendencias(grupos, usuario, destino, controle=None):
    """grupos: [(secretaria, [veículos])]. Uma seção por secretaria, com campo de ciência."""
    historia = []
    for k, (nome, vs) in enumerate(grupos):
        if k:
            historia.append(PageBreak())
        historia += [
            Paragraph("PENDÊNCIAS DE VISTORIA", ST["titulo"]),
            Paragraph(f"<b>{escape(nome)}</b> · {len(vs)} bem(ns) a vistoriar", ST["sub"]),
            Paragraph("Relação dos bens ainda sem vistoria concluída. Favor disponibilizar os veículos e "
                      "máquinas listados para o levantamento fotográfico.", ST["corpo"]),
        ]
        cw = [2.4 * cm, 1.8 * cm, 2.2 * cm, 3.4 * cm, 3.0 * cm, 2.6 * cm]
        cw.append(LARGURA - sum(cw))
        linhas = [[v["chave"], v["patrimonio"], v["tipo"], v["marca_modelo"], v["local_cadastro"],
                   v["responsavel"], STATUS.get(v["status"], "")] for v in vs]
        historia.append(tabela_quadro(["Identificação", "Patrimônio", "Tipo", "Marca / Modelo",
                                       "Local cadastrado", "Responsável", "Status"], cw, linhas))
        ciente = Table([["", ""], [Paragraph("Ciente do chefe do setor (nome e matrícula)", ST["cel"]),
                                   Paragraph("Data: ____/____/________", ST["cel"])]],
                       colWidths=[LARGURA * 0.62, LARGURA * 0.38], rowHeights=[1.6 * cm, None])
        ciente.setStyle(TableStyle([("LINEABOVE", (0, 1), (0, 1), 0.6, colors.black),
                                    ("LEFTPADDING", (0, 0), (-1, -1), 2), ("VALIGN", (0, 0), (-1, -1), "TOP")]))
        historia += [Spacer(1, 16), KeepTogether([ciente])]
    return montar(destino, historia, "Pendências de vistoria", emitido_por(usuario), controle)
