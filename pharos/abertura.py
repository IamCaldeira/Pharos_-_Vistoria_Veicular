"""Marca Pharos no terminal: símbolo em meio-bloco, nome em letras de bloco e slogan, com animação curta.

O símbolo é a grade da logo (web/pharos.svg) reduzida a 28 x 30 pixels: "a" azul, "m" âmbar.
Cada linha do terminal mostra dois pixels na vertical (caracteres ▀ ▄ █).
"""
import os
import shutil
import sys
import time

SIMBOLO = (
    "aaaaaaaaaaaaaaaaaaaa",
    "aaaaaaaaaaaaaaaaaaaaaa",
    "aa.................aaaaa..m",
    "aa...................aaa.mmm",
    "aa..aaaaaaaaaaaaaaa.....mmm",
    "aa..aaaaaaaaaaaaaaaaa..mmm",
    "aa..aa.............aa.mmm",
    "aa..aa...............mmm..a",
    "aa..aa..............mmm..aa",
    "aa..aa.............mmm...aa",
    "aa..aa............mmmm...aa",
    "aa..aa....m......mmmm.a..aa",
    "aa..aa...mmm....mmmm.aa..aa",
    "aa..aa....mmm..mmmm..aa..aa",
    "aa..aa.....mmmmmmm..aa..aaa",
    "aa..aa..aa..mmmmm..aa...aa",
    "aa..aa..aaa..mmm..aa...aaa",
    "aa..aa........m.......aaa",
    "aa..aa..............aaaa",
    "aa..aaaaaaaaaa.aaaaaaaa",
    "aa..aaaaaaaaaaaaaaaaa",
    "aa..aa",
    "aa..aa",
    "aa..aa",
    "aa..aa",
    "aa..aa",
    "aa..aa",
    "aa..aa",
    "aa..aa",
    "aa..aa",
)

# Letras de 12 pixels de altura; as linhas 3 e 9 se repetem para chegar a 14 (altura do nome na logo).
LETRAS = {
    "P": ("#########.", "##########", "###....###", "###....###", "###....###", "##########",
          "#########.", "###.......", "###.......", "###.......", "###.......", "###......."),
    "H": ("###....###",) * 5 + ("##########",) * 2 + ("###....###",) * 5,
    "A": ("....####....", "....####....", "...######...", "...##..##...", "..###..###..", "..###..###..",
          ".###....###.", ".##########.", ".##########.", "###......###", "###......###", "###......###"),
    "R": ("#########.", "##########", "###....###", "###....###", "###....###", "##########",
          "########..", "###..###..", "###...###.", "###...###.", "###....###", "###....###"),
    "O": ("..#######..", ".#########.") + ("###.....###",) * 8 + (".#########.", "..#######.."),
    "S": (".#########", "##########", "###.......", "###.......", "###.......", "#########.",
          ".#########", ".......###", ".......###", ".......###", "##########", "#########."),
}
NOME = "PHAROS"
SLOGAN = "O FAROL DO PATRIMÔNIO PÚBLICO"
LEMA = "Vigiar, registrar, comprovar."
CORES = {"a": (66, 135, 210), "m": (249, 168, 37), "b": (255, 228, 150)}  # azul clareado para fundo escuro
COL_NOME, LIN_NOME, LIN_SLOGAN = 36, 4, 11  # coluna e linha de pixel do nome; linha de texto do slogan
LARGURA = COL_NOME + sum(len(LETRAS[c][0]) for c in NOME) + 2 * (len(NOME) - 1)


def _pixels():
    """Pixels da marca: {(coluna, linha): (cor, instante em que aparece)}."""
    px = {}
    ambar = [(c, l) for l, lin in enumerate(SIMBOLO) for c, v in enumerate(lin) if v == "m"]
    c0, c1 = min(c for c, _ in ambar), max(c for c, _ in ambar)
    for l, lin in enumerate(SIMBOLO):
        for c, v in enumerate(lin):
            if v == "a":
                px[c, l] = ("a", 0.40 * (len(SIMBOLO) - l) / len(SIMBOLO))  # sobe do pé do P
            elif v == "m":
                px[c, l] = ("m", 0.42 + 0.25 * (c - c0) / (c1 - c0))       # o visto risca da esquerda
    x = COL_NOME
    for letra in NOME:
        g = LETRAS[letra]
        g = g[:3] + g[3:4] + g[3:9] + g[9:10] + g[9:]
        for l, lin in enumerate(g):
            for c, v in enumerate(lin):
                if v == "#":
                    px[x + c, LIN_NOME + l] = ("a", 0.70 + 0.40 * (x + c - COL_NOME) / (LARGURA - COL_NOME))
        x += len(g[0]) + 2
    return px


PIXELS = _pixels()
ALTURA = len(SIMBOLO) // 2
FIM = 1.95


def _cor(rgb, fundo=False):
    return f"\x1b[{48 if fundo else 38};2;{rgb[0]};{rgb[1]};{rgb[2]}m"


def _ambar(t):
    """O visto dá uma piscada mais clara antes de assentar, como o lampejo de um farol."""
    return "b" if 1.72 <= t < 1.85 else "m"


def linhas(t=FIM, cor=True, largura=LARGURA):
    """As linhas da marca no instante t da animação (t=FIM: completa)."""
    def ver(c, l):
        p = PIXELS.get((c, l))
        if not p or p[1] > t:
            return None
        return _ambar(t) if p[0] == "m" else p[0]

    saida = []
    for lin in range(ALTURA):
        s, atual = "", None
        for c in range(largura):
            cima, baixo = ver(c, 2 * lin), ver(c, 2 * lin + 1)
            if cima is None and baixo is None:
                ch, estilo = " ", None
            elif cima == baixo:
                ch, estilo = "█", (cima, None)
            elif baixo is None:
                ch, estilo = "▀", (cima, None)
            elif cima is None:
                ch, estilo = "▄", (baixo, None)
            else:
                ch, estilo = "▀", (cima, baixo)
            if cor and estilo and estilo != atual:
                s += "\x1b[0m" + _cor(CORES[estilo[0]]) + (_cor(CORES[estilo[1]], True) if estilo[1] else "")
                atual = estilo
            s += ch
        if lin in (LIN_SLOGAN, LIN_SLOGAN + 2):
            texto = SLOGAN if lin == LIN_SLOGAN else LEMA
            inicio = 1.10 if lin == LIN_SLOGAN else 1.40
            n = max(0, min(len(texto), int((t - inicio) / 0.012)))
            s = s.rstrip(" ")
            estilo_texto = ("\x1b[0m\x1b[1m" if lin == LIN_SLOGAN else "\x1b[0m\x1b[2m") if cor else ""
            s += " " * max(0, COL_NOME - _visivel(s)) + estilo_texto + texto[:n]
        s = "  " + s.rstrip(" ")
        saida.append(s + "\x1b[0m" if cor else s)
    return saida


def _visivel(s):
    """Largura visível de uma linha com códigos de cor."""
    n, i = 0, 0
    while i < len(s):
        if s[i] == "\x1b":
            i = s.index("m", i) + 1
        else:
            n, i = n + 1, i + 1
    return n


def _ativar_cores():
    """Liga as sequências de cor no console do Windows (Windows 10 em diante)."""
    if os.name != "nt":
        return True
    try:
        import ctypes
        k = ctypes.windll.kernel32
        h = k.GetStdHandle(-11)
        modo = ctypes.c_uint32()
        return bool(k.GetConsoleMode(h, ctypes.byref(modo)) and k.SetConsoleMode(h, modo.value | 0x0004))
    except Exception:  # noqa: BLE001
        return False


def mostrar(saida=None):
    """Exibe a marca: animada no console; estática se não houver cor, largura ou se PHAROS_SEM_ANIMACAO."""
    saida = saida or sys.stdout
    try:
        "█▀▄ÔÚ".encode(saida.encoding or "ascii")
    except (UnicodeEncodeError, LookupError):
        print(f"  PHAROS - {SLOGAN.capitalize()}\n  {LEMA}", file=saida)
        return
    tty = hasattr(saida, "isatty") and saida.isatty()
    cabe = shutil.get_terminal_size((120, 30)).columns >= LARGURA + 3
    if not cabe:
        print(f"  PHAROS - {SLOGAN.capitalize()}\n  {LEMA}", file=saida)
        return
    cor = tty and _ativar_cores()
    if not cor or os.environ.get("PHAROS_SEM_ANIMACAO"):
        print("\n" + "\n".join(linhas(cor=cor)) + "\n", file=saida)
        return
    saida.write("\n\x1b[?25l")
    try:
        t, passo, primeiro = 0.0, 1 / 40, True
        while True:
            quadro = linhas(min(t, FIM))
            saida.write(("" if primeiro else f"\x1b[{ALTURA}A") + "\n".join(f"\r{q}\x1b[K" for q in quadro) + "\n")
            saida.flush()
            primeiro = False
            if t >= FIM:
                break
            time.sleep(passo)
            t += passo
    finally:
        saida.write("\x1b[0m\x1b[?25h\n")
        saida.flush()
