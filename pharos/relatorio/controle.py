"""Número de controle e código de autenticidade dos relatórios (sem QR Code)."""
import hashlib
import hmac
import secrets
from datetime import datetime
from html import escape
from pathlib import Path

from ..util import agora


def segredo(app):
    f = app.dados / "segredo.key"
    if not f.exists():
        f.write_text(secrets.token_hex(32))
    return f.read_text().strip().encode()


def codigo(app, numero, tipo, ref, quando):
    c = hmac.new(segredo(app), f"{numero}|{tipo}|{ref}|{quando}".encode("utf-8"), hashlib.sha256)
    c = c.hexdigest()[:10].upper()
    return f"{c[:5]}-{c[5:]}"


def registrar(app, tipo, ref, usuario):
    """Reserva o número do relatório."""
    t = agora()
    rid = app.banco.inserir("relatorios", {"tipo": tipo, "referencia": ref, "gerado_em": t,
                                           "usuario_nome": usuario["nome"],
                                           "usuario_matricula": usuario["matricula"]})
    numero = f"{datetime.now().year}/{rid:05d}"
    cod = codigo(app, numero, tipo, ref, t)
    app.banco.atualizar("relatorios", {"numero": numero, "codigo": cod}, rid)
    return {"id": rid, "numero": numero, "codigo": cod}


def finalizar(app, ctrl, destino):
    sha = hashlib.sha256(Path(destino).read_bytes()).hexdigest()
    app.banco.atualizar("relatorios", {"arquivo": Path(destino).name, "sha256": sha}, ctrl["id"])


def emitir(app, tipo, ref, usuario, destino, gerar):
    """Reserva o número, gera e registra o arquivo. Se falhar, o número não fica solto."""
    ctrl = registrar(app, tipo, ref, usuario)
    try:
        gerar(ctrl)
    except Exception:
        app.banco.rodar("DELETE FROM relatorios WHERE id=?", ctrl["id"])
        raise
    finalizar(app, ctrl, destino)
    return ctrl


ESTILO = ("body{font-family:Segoe UI,Arial,sans-serif;background:#eef1f4;margin:0}"
          ".c{max-width:560px;margin:24px auto;background:#fff;border-radius:14px;padding:24px;text-align:center}"
          "img{width:80px}h1{font-size:19px;color:#0b3d6b;margin:6px 0}"
          ".ok{color:#2e7d32;font-size:22px;font-weight:700}.no{color:#c62828;font-size:22px;font-weight:700}"
          "td{padding:5px 8px;text-align:left;border-top:1px solid #e5e9ee}td:first-child{color:#5f6b76}"
          "input{padding:9px;font-size:16px;margin:4px;width:70%}button{padding:10px 18px;font-size:16px}")


def pagina_verificacao(app, n, cod):
    e = lambda s: escape(str(s or ""))  # noqa: E731
    corpo = ('<img src="/web/brasao.png" alt=""><h1>Prefeitura Municipal de Caldeira de Minas</h1>'
             '<div>Departamento de Patrimônio · Verificação de relatório</div><hr>')
    if n:
        r = app.banco.um("SELECT * FROM relatorios WHERE numero=?", n)
        cod = (cod or "").upper().strip()
        valido = bool(r and r["codigo"] and r["codigo"] == cod and hmac.compare_digest(
            codigo(app, r["numero"], r["tipo"], r["referencia"], r["gerado_em"]), cod))
        if valido:
            arq = ""
            arquivo = app.rel_dir / r["arquivo"] if r["arquivo"] else None
            if arquivo and arquivo.exists():
                igual = hashlib.sha256(arquivo.read_bytes()).hexdigest() == r["sha256"]
                arq = ("O arquivo PDF arquivado confere com o original." if igual else
                       "Atenção: o arquivo PDF arquivado é diferente deste (foi substituído por uma "
                       "emissão mais recente ou alterado).")
            elif arquivo:
                arq = "O arquivo PDF não está mais na pasta de relatórios."
            corpo += ('<div class="ok">✔ Relatório autêntico</div><table style="width:100%;margin-top:12px">'
                      f'<tr><td>Número de controle</td><td><b>{e(r["numero"])}</b></td></tr>'
                      f'<tr><td>Tipo</td><td>{e(r["tipo"])}</td></tr>'
                      f'<tr><td>Referência</td><td>{e(r["referencia"])}</td></tr>'
                      f'<tr><td>Emitido em</td><td>{e(r["gerado_em"])}</td></tr>'
                      f'<tr><td>Emitido por</td><td>{e(r["usuario_nome"])} (Mat. {e(r["usuario_matricula"])})</td></tr>'
                      f'</table><p>{e(arq)}</p>')
        else:
            corpo += '<div class="no">✖ Relatório não encontrado ou código inválido</div>'
        corpo += "<hr>"
    corpo += ('<form method="get" action="/verificar"><div>Verificar outro relatório</div>'
              f'<input name="n" placeholder="Nº (ex.: 2026/00012)" value="{e(n)}"><br>'
              f'<input name="c" placeholder="Código (ex.: 1A2B3-C4D5E)" value="{e(cod)}"><br>'
              '<button>Verificar</button></form>')
    return (f'<!doctype html><html lang="pt-br"><meta charset="utf-8"><meta name="viewport" '
            f'content="width=device-width,initial-scale=1"><title>Verificação</title><style>{ESTILO}</style>'
            f'<div class="c">{corpo}</div></html>')
