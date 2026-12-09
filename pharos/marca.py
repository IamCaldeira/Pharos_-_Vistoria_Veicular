"""Marca d'água (selo) das fotos salvas no computador: nome do sistema, data e hora.
Só a cópia da pasta de fotos é marcada, sem reduzir a resolução; o original fica ao lado.
O selo é só texto (sem logotipo)."""
import io

from .arquivos import tipo_imagem

QUALIDADE = 95
_FONTES = ["C:/Windows/Fonts/arialbd.ttf", "C:/Windows/Fonts/arial.ttf",
           "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "DejaVuSans-Bold.ttf", "arial.ttf"]


def _fonte(tamanho):
    from PIL import ImageFont
    for f in _FONTES:
        try:
            return ImageFont.truetype(f, tamanho)
        except OSError:
            continue
    try:
        return ImageFont.load_default(size=tamanho)
    except TypeError:
        return ImageFont.load_default()


def texto_data(quando):
    data, hora = quando.split(" ")
    a, m, d = data.split("-")
    return f"{d}/{m}/{a}  {hora}"


def _selo(largura, altura, quando):
    """Imagem RGBA do selo. Medidas proporcionais ao menor lado da foto."""
    from PIL import Image, ImageDraw
    u = min(largura, altura) / 1000
    t_nome, t_data = max(8, int(27 * u)), max(8, int(25 * u))
    f_nome, f_data = _fonte(t_nome), _fonte(t_data)
    texto = texto_data(quando)
    nome = "Frota Caldeira de Minas"
    medida = ImageDraw.Draw(Image.new("RGB", (1, 1)))
    l_nome = medida.textlength(nome, font=f_nome)
    l_data = medida.textlength(texto, font=f_data)
    pad = 20 * u
    w = int(min(largura, max(l_nome, l_data) + 2 * pad))
    h = int(min(altura, 94 * u))
    img = Image.new("RGBA", (max(w, 1), max(h, 1)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=int(16 * u), fill=(15, 61, 122, 216))
    d.text((pad, 14 * u), nome, font=f_nome, fill=(255, 255, 255, 255))
    d.text((pad, 52 * u), texto, font=f_data, fill=(232, 238, 248, 255))
    return img


def aplicar_marca(dados, quando, avisar=print):
    """Devolve (imagem marcada, extensão). Se não der para marcar, devolve a original: foto nunca se perde."""
    try:
        from PIL import Image, ImageOps
        try:
            import pillow_heif
            pillow_heif.register_heif_opener()
        except Exception:  # noqa: BLE001
            pass
        with Image.open(io.BytesIO(dados)) as im:
            exif = im.getexif()
            im = ImageOps.exif_transpose(im).convert("RGB")
            if exif:
                exif[274] = 1  # a foto já foi girada: a orientação não vale mais
        selo = _selo(im.width, im.height, quando)
        margem = int(28 * min(im.width, im.height) / 1000)
        base = im.convert("RGBA")
        base.alpha_composite(selo, (max(0, im.width - margem - selo.width), max(0, im.height - margem - selo.height)))
        saida = io.BytesIO()
        base.convert("RGB").save(saida, "JPEG", quality=QUALIDADE, exif=exif.tobytes() if exif else b"")
        return saida.getvalue(), "jpg"
    except Exception as e:  # noqa: BLE001
        avisar(f"  [!] Não foi possível aplicar a marca d'água: {e}")
        return dados, tipo_imagem(dados)
