"""Peças comuns dos PDFs: cabeçalho, rodapé (sem QR Code), estilos e tabelas."""
import io
from datetime import datetime
from pathlib import Path
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import cm
from reportlab.lib.utils import ImageReader
from reportlab.platypus import BaseDocTemplate, Frame, Image, PageTemplate, Paragraph, Table, TableStyle

try:
    from PIL import Image as PILImage, ImageOps
except ImportError:  # pragma: no cover
    PILImage = None
try:
    import pillow_heif
    pillow_heif.register_heif_opener()
except Exception:  # opcional
    pass

BRASAO = Path(__file__).resolve().parents[2] / "web" / "brasao.png"
CABECALHO = [  # (texto, tamanho, negrito)
    ("PREFEITURA MUNICIPAL DE CALDEIRA DE MINAS", 13, True),
    ("Secretaria de Administração e Desenvolvimento Econômico", 11, True),
    ("Departamento de Patrimônio", 11, False),
]
RODAPE = "Levantamento visual e fotográfico, sem avaliação técnica mecânica."

AZUL = colors.HexColor("#0b3d6b")
CINZA = colors.HexColor("#e8edf2")
BORDA = colors.HexColor("#aab4be")
VERMELHO = colors.HexColor("#b3261e")
VERMELHO_F = colors.HexColor("#fbe3e1")
AMBAR_F = colors.HexColor("#fff3d6")
LARGURA = A4[0] - 3 * cm

ST = {
    "titulo": ParagraphStyle("titulo", fontName="Helvetica-Bold", fontSize=14, alignment=TA_CENTER,
                             textColor=AZUL, spaceAfter=4),
    "sub": ParagraphStyle("sub", fontName="Helvetica", fontSize=10, alignment=TA_CENTER, spaceAfter=10),
    "secao": ParagraphStyle("secao", fontName="Helvetica-Bold", fontSize=10.5, textColor=colors.white,
                            backColor=AZUL, borderPadding=(3, 4, 3, 4), spaceBefore=10, spaceAfter=7),
    "rotulo": ParagraphStyle("rotulo", fontName="Helvetica-Bold", fontSize=8.5, leading=10.5),
    "valor": ParagraphStyle("valor", fontName="Helvetica", fontSize=9, leading=11),
    "peq": ParagraphStyle("peq", fontName="Helvetica", fontSize=7.5, leading=9.5),
    "cel": ParagraphStyle("cel", fontName="Helvetica", fontSize=7.5, leading=9),
    "corpo": ParagraphStyle("corpo", fontName="Helvetica", fontSize=9.5, leading=12.5, spaceAfter=4),
}


def fmt_data(s):
    if not s:
        return ""
    try:
        return datetime.strptime(s, "%Y-%m-%d %H:%M:%S").strftime("%d/%m/%Y %H:%M")
    except ValueError:
        return str(s)


def fmt_gps(lat, lon, acc):
    if lat is None or lon is None:
        return ""
    s = f"{lat:.6f}, {lon:.6f}"
    return s + (f" (precisão ±{acc:.0f} m)" if acc is not None else "")


def par(texto, estilo="valor"):
    texto = "" if texto is None else str(texto)
    return Paragraph(escape(texto) if texto.strip() else "—", ST[estilo])


def _decorar(c, doc):
    w, h = A4
    c.saveState()
    if BRASAO.exists():
        iw, ih = ImageReader(str(BRASAO)).getSize()
        alt = 2.5 * cm
        c.drawImage(str(BRASAO), 1.5 * cm, h - 3.95 * cm, width=alt * iw / ih, height=alt, mask="auto")
    y = h - 1.9 * cm
    for texto, tam, neg in CABECALHO:
        c.setFont("Helvetica-Bold" if neg else "Helvetica", tam)
        c.setFillColor(AZUL if neg else colors.black)
        c.drawCentredString(w / 2 + 0.8 * cm, y, texto)
        y -= tam + 5
    c.setStrokeColor(AZUL)
    c.setLineWidth(1.2)
    c.line(1.5 * cm, h - 4.1 * cm, w - 1.5 * cm, h - 4.1 * cm)
    c.setStrokeColor(BORDA)
    c.setLineWidth(0.5)
    c.line(1.5 * cm, 1.6 * cm, w - 1.5 * cm, 1.6 * cm)
    c.setFont("Helvetica", 7.5)
    c.setFillColor(colors.HexColor("#444444"))
    c.drawString(1.5 * cm, 1.15 * cm, RODAPE)
    c.drawRightString(w - 1.5 * cm, 1.15 * cm, f"Página {doc.page}")
    c.drawString(1.5 * cm, 0.8 * cm, getattr(doc, "emitido", ""))
    ctrl = getattr(doc, "controle", None)
    if ctrl:
        c.setFont("Helvetica-Bold", 7)
        c.drawString(1.5 * cm, 0.45 * cm,
                     f"Controle nº {ctrl['numero']}  ·  Código de autenticidade: {ctrl['codigo']}")
        c.setFont("Helvetica", 6)
        c.drawRightString(w - 1.5 * cm, 0.45 * cm, "Confira em /verificar com o número e o código")
    c.restoreState()


def montar(destino, historia, titulo, emitido, controle=None):
    doc = BaseDocTemplate(str(destino), pagesize=A4, leftMargin=1.5 * cm, rightMargin=1.5 * cm,
                          topMargin=4.4 * cm, bottomMargin=2.0 * cm, title=titulo,
                          author="Prefeitura Municipal de Caldeira de Minas")
    doc.emitido, doc.controle = emitido, controle
    quadro = Frame(doc.leftMargin, doc.bottomMargin, doc.width, doc.height,
                   leftPadding=0, rightPadding=0, topPadding=0, bottomPadding=0)
    doc.addPageTemplates([PageTemplate(id="p", frames=[quadro], onPage=_decorar)])
    doc.build(historia)
    return destino


def emitido_por(usuario):
    return (f"Relatório emitido em {datetime.now():%d/%m/%Y %H:%M}"
            f" por {usuario['nome']} (Mat. {usuario['matricula']})")


def tabela_campos(itens, fundos=None):
    """itens: (rótulo, valor, largo). Quatro colunas; 'largo' ocupa a linha toda."""
    cw = [3.1 * cm, LARGURA / 2 - 3.1 * cm, 3.1 * cm, LARGURA / 2 - 3.1 * cm]
    linhas, cmds, pend = [], [("GRID", (0, 0), (-1, -1), 0.4, BORDA), ("VALIGN", (0, 0), (-1, -1), "TOP"),
                              ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3)], None

    def add(cels, largo=False, alerta=False):
        linhas.append(cels)
        r = len(linhas) - 1
        cmds.append(("BACKGROUND", (0, r), (0, r), CINZA))
        if alerta:
            cmds.append(("BACKGROUND", (1, r), (-1, r), VERMELHO_F))
        if largo:
            cmds.append(("SPAN", (1, r), (3, r)))
        elif cels[2] != "":
            cmds.append(("BACKGROUND", (2, r), (2, r), CINZA))

    for item in itens:
        rot, val, largo = item[:3]
        alerta = len(item) > 3 and item[3]
        cels = [par(rot, "rotulo"), par(val)]
        if largo or alerta:
            if pend:
                add(pend + ["", ""])
                pend = None
            add(cels + ["", ""], largo=True, alerta=alerta)
        elif pend is None:
            pend = cels
        else:
            add(pend + cels)
            pend = None
    if pend:
        add(pend + ["", ""])
    t = Table(linhas, colWidths=cw)
    t.setStyle(TableStyle(cmds))
    return t


def imagem(caminho, larg_max, alt_max):
    if PILImage is None:
        raise RuntimeError("Pillow não instalado")
    with PILImage.open(caminho) as im:
        im = ImageOps.exif_transpose(im).convert("RGB")
    im.thumbnail((1100, 1100))
    buf = io.BytesIO()
    im.save(buf, "JPEG", quality=80)
    buf.seek(0)
    w, h = im.size
    esc = min(larg_max / w, alt_max / h)
    return Image(buf, width=w * esc, height=h * esc)


def imagem_png(caminho, larg_max, alt_max):
    """Assinatura: PNG com fundo transparente vira branco."""
    with PILImage.open(caminho) as im:
        im = im.convert("RGBA")
        fundo = PILImage.new("RGBA", im.size, "white")
        fundo.alpha_composite(im)
        im = fundo.convert("RGB")
    buf = io.BytesIO()
    im.save(buf, "PNG")
    buf.seek(0)
    w, h = im.size
    esc = min(larg_max / w, alt_max / h)
    return Image(buf, width=w * esc, height=h * esc)


def tabela_quadro(colunas, larguras, linhas, fundos=None):
    """colunas: títulos; linhas: listas de textos."""
    dados = [[par(c, "rotulo") for c in colunas]] + [[par(x, "cel") for x in l] for l in linhas]
    t = Table(dados, colWidths=larguras, repeatRows=1)
    cmds = [("GRID", (0, 0), (-1, -1), 0.4, BORDA), ("BACKGROUND", (0, 0), (-1, 0), CINZA),
            ("VALIGN", (0, 0), (-1, -1), "TOP"), ("TOPPADDING", (0, 0), (-1, -1), 2),
            ("BOTTOMPADDING", (0, 0), (-1, -1), 2), ("LEFTPADDING", (0, 0), (-1, -1), 3),
            ("RIGHTPADDING", (0, 0), (-1, -1), 3)]
    for ini, fim, cor in fundos or []:
        cmds.append(("BACKGROUND", ini, fim, cor))
    t.setStyle(TableStyle(cmds))
    return t
