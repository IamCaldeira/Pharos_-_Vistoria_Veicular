"""Histórico de vistorias: cópia (dados e fotos) de cada vistoria que deixa de ser a atual."""
import json
import secrets
import shutil

from .arquivos import pasta_fotos
from .util import agora, carimbo, txt


def _fotos_de(app, vid):
    return app.banco.todos("SELECT * FROM fotos WHERE veiculo_id=? ORDER BY id", vid)


def _inserir(app, pasta, reg):
    v = reg["veiculo"]
    return app.banco.inserir("historico", {
        "veiculo_id": v["id"], "veiculo_ident": v.get("ident"), "chave": v["chave"], "pasta": pasta,
        "em": reg["em"], "motivo": reg["motivo"], "justificativa": reg["justificativa"], "por": reg["por"],
        "fim": v.get("fim"), "vistoria_uuid": v.get("vistoria_uuid"),
        "registro": json.dumps({"veiculo": v, "fotos": reg["fotos"]}, ensure_ascii=False)})


def arquivar(app, v, motivo, justificativa="", por=""):
    """Guarda a vistoria atual do veículo. Sem nada vistoriado, não há o que guardar."""
    fotos = _fotos_de(app, v["id"])
    if v.get("status") == "pendente" and not fotos:
        return None
    pasta = f"{v['chave']}_{carimbo()}_{secrets.token_hex(4)}"
    destino = app.arquivo_dir / pasta
    destino.mkdir(parents=True, exist_ok=True)
    origem = pasta_fotos(app, v["chave"])
    if origem.exists():
        shutil.copytree(origem, destino / "fotos", dirs_exist_ok=True)
    reg = {"veiculo": v, "fotos": fotos, "motivo": motivo, "justificativa": justificativa, "por": por, "em": agora()}
    (destino / "registro.json").write_text(json.dumps(reg, ensure_ascii=False, indent=1, default=str), encoding="utf-8")
    return _inserir(app, pasta, reg)


def preservar(app, v, motivo, por=""):
    """Antes de mexer numa vistoria já concluída: guarda a original (uma vez só)."""
    if v.get("status") != "concluido":
        return
    guardada = app.banco.um("SELECT 1 FROM historico WHERE veiculo_ident=? AND fim IS ? AND vistoria_uuid IS ?",
                            v.get("ident"), v.get("fim"), v.get("vistoria_uuid"))
    if not guardada:
        arquivar(app, v, motivo, por=por)


def abrir(app, id_):
    """Linha do histórico já com o veículo e as fotos daquela época."""
    linha = app.banco.um("SELECT * FROM historico WHERE id=?", int(id_))
    if not linha:
        return None
    reg = json.loads(linha["registro"])
    return {**linha, "veiculo": reg["veiculo"], "fotos": reg["fotos"],
            "pasta_fotos": app.arquivo_dir / linha["pasta"] / "fotos"}


def do_veiculo(app, ident):
    return [abrir(app, l["id"]) for l in app.banco.todos(
        "SELECT id FROM historico WHERE veiculo_ident=? ORDER BY em DESC, id DESC", ident)]


def resumo(h):
    """O que a lista do painel mostra."""
    v = h["veiculo"]
    return {"id": h["id"], "em": h["em"], "motivo": h["motivo"], "justificativa": txt(h["justificativa"]),
            "por": txt(h["por"]), "tipo": txt(v.get("tipo_vistoria")), "situacao": txt(v.get("situacao")),
            "odometro": txt(v.get("odometro")), "vistoriador": txt(v.get("vistoriador_nome")),
            "motorista": txt(v.get("motorista")), "fim": txt(v.get("fim") or v.get("inicio")),
            "n_fotos": len(h["fotos"])}
