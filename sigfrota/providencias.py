"""Providências: o que uma pendência grave ou uma troca de placa exige. Só alguém dando baixa encerra."""
from .util import agora, txt


def _aberta(app, ident, tipo=""):
    return app.banco.um("SELECT * FROM providencias WHERE veiculo_ident=? AND estado='aberta' "
                        "AND IFNULL(tipo,'')=?", ident, tipo)


def _nova(app, v, campos):
    return app.banco.inserir("providencias", {
        "veiculo_id": v["id"], "veiculo_ident": v["ident"], "chave": v["chave"], "criada_em": agora(),
        "estado": "aberta", **campos})


def registrar_troca_de_placa(app, v, origem):
    """Máquina que recebeu placa nova: o setor de patrimônio precisa trocar o número lá."""
    numero = txt(v.get("placa_patrimonial_nova"))
    if not numero:
        return
    antiga = txt(v.get("placa_patrimonial_anterior"))
    descricao = ("Trocar a placa deste item no sistema patrimonial: " +
                 (f"de {antiga} para {numero}" if antiga else f"para {numero} (não havia número anterior)"))
    campos = {"descricao": descricao, "placa_nova": numero}
    atual = _aberta(app, v["ident"], "placa")
    if atual:
        return app.banco.atualizar("providencias", campos, atual["id"])
    # a mesma placa que já teve baixa não volta a alertar
    if app.banco.um("SELECT 1 FROM providencias WHERE veiculo_ident=? AND tipo='placa' AND placa_nova=?",
                    v["ident"], numero):
        return
    _nova(app, v, {**campos, "origem": origem, "tipo": "placa"})


def registrar_providencia(app, v, origem):
    """Chamado quando o veículo passa a constar com pendência grave. Nunca há duas abertas."""
    if v.get("pendencia_grave") != "Sim":
        return
    descricao = txt(v.get("pendencia_grave_motivo"))
    atual = _aberta(app, v["ident"])
    if atual:
        return app.banco.atualizar("providencias", {"descricao": descricao}, atual["id"])
    _nova(app, v, {"descricao": descricao, "origem": origem})


def atualizar_descricao(app, v):
    """Mudou só o texto: acompanha a que está aberta, sem reabrir uma já resolvida."""
    atual = _aberta(app, v["ident"])
    if atual and v.get("pendencia_grave") == "Sim":
        app.banco.atualizar("providencias", {"descricao": txt(v.get("pendencia_grave_motivo"))}, atual["id"])


def providencias_de(app, ident):
    return app.banco.todos("SELECT * FROM providencias WHERE veiculo_ident=? ORDER BY id DESC", ident)


def iniciar_providencias(app):
    """Uma vez por banco: quem já estava com pendência grave antes de existirem as providências."""
    with app.banco.tx():
        if app.banco.um("SELECT 1 FROM meta WHERE chave='providencias'"):
            return
        for v in app.banco.todos("SELECT * FROM veiculos WHERE pendencia_grave='Sim'"):
            registrar_providencia(app, v, "Pendência já existente")
        app.banco.rodar("INSERT INTO meta VALUES('providencias', ?)", agora())
