"""Sincronização com o app: recebe vistorias feitas offline sem duplicar nem sobrescrever.
Cada vistoria é aplicada numa transação, uma por vez."""
import hashlib
import json
import os
import re
import secrets
import shutil
from pathlib import Path

from .arquivos import apagar_arquivo_foto, guardar_foto_marcada, pasta_fotos, pdf_path, tipo_imagem
from .assinaturas import gravar_imagens, integridade, ler_assinaturas, registro_de_assinaturas
from .coleta import alerta_hodometro, conferir_tipo, normalizar_hodometro
from .conferencia import AGUARDANDO
from .db import base_id
from .definicoes import CAD, ETAPAS, GPS_RUIM, ITENS, ORGANIZACAO, SITUACOES, TIPOS, TIPOS_VISTORIA, VIST
from .erros import RotaErro
from .historico import arquivar
from .implementos import ETAPAS_IMPLEMENTO, IMPLEMENTO, TODAS_ETAPAS, exigir_roteiro, ler_roteiro
from .marca import aplicar_marca
from .permissoes import visivel
from .providencias import registrar_providencia, registrar_troca_de_placa
from .regras import (achar, conferir_placa_nova, fotos_do_veiculo, gravar_cadastro, limpar_itens, puladas,
                     todos_veiculos, validar_defeitos, veiculo_dict)
from .util import agora, calcular_chave, eh_objeto, num, quando_valido, txt

LIMITE_FOTO = 60 * 1024 * 1024
UUID_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
SHA_RE = re.compile(r"^[0-9a-f]{64}$")


def sha256(dados):
    return hashlib.sha256(dados).hexdigest()


def tem_chaves(v):
    return eh_objeto(v) and bool(v)


def dados_app(app, usuario):
    """Tudo o que o celular precisa para trabalhar sem o computador."""
    return {"base_id": base_id(app.banco), "gerado_em": agora(), "organizacao": ORGANIZACAO, "etapas": ETAPAS,
            "implemento": {**IMPLEMENTO, "etapas": ETAPAS_IMPLEMENTO}, "situacoes": SITUACOES, "tipos": TIPOS,
            "itens": [{"id": i, "titulo": t} for i, t in ITENS],
            "tipos_vistoria": [{"id": i, "titulo": t} for i, t in TIPOS_VISTORIA], "gps_ruim": GPS_RUIM,
            "usuario": usuario, "veiculos": [v for v in todos_veiculos(app) if visivel(usuario, v)]}


# ------------------------------------------------------------- recebimento
def conferir_uuid(valor):
    if not isinstance(valor, str) or not UUID_RE.match(valor):
        raise RotaErro("Identificador inválido.")
    return valor


def caminho_recebido(app, vuuid, fuuid):
    return app.recebidos_dir / conferir_uuid(vuuid) / f"{conferir_uuid(fuuid)}.jpg"


def conferir_formato(m):
    """Recusa manifestos que o servidor não conseguiria processar depois."""
    if not eh_objeto(m):
        raise RotaErro("Vistoria inválida.")
    conferir_uuid(m.get("uuid"))
    if m.get("anterior") is not None:
        conferir_uuid(m["anterior"])
    for chave in ("veiculo", "dados", "vistoriador"):
        if not eh_objeto(m.get(chave)):
            raise RotaErro(f"Vistoria incompleta: falta '{chave}'.")
    if m["veiculo"].get("id") is None and not eh_objeto(m.get("novo")):
        raise RotaErro("Vistoria sem veículo.")
    if not isinstance(m.get("fotos"), list):
        raise RotaErro("Vistoria incompleta: falta 'fotos'.")
    etapas, vistos = {e["id"] for e in TODAS_ETAPAS}, set()
    for f in m["fotos"]:
        if not eh_objeto(f) or f.get("etapa") not in etapas:
            raise RotaErro("Etapa inválida.")
        if conferir_uuid(f.get("uuid")) in vistos:
            raise RotaErro("Foto repetida na vistoria.")
        vistos.add(f["uuid"])
        if not isinstance(f.get("seq"), int) or isinstance(f.get("seq"), bool) or not SHA_RE.match(str(f.get("sha256"))):
            raise RotaErro("Dados da foto inválidos.")


def _faltam(app, m):
    saida = []
    for f in m["fotos"]:
        arq = caminho_recebido(app, m["uuid"], f["uuid"])
        if not arq.is_file() or sha256(arq.read_bytes()) != f["sha256"]:
            saida.append(f["uuid"])
    return saida


def _situacao(linha):
    r = {"estado": linha["estado"], "faltam": []}
    for campo, chave in (("motivo", "motivo"), ("veiculo_id", "veiculo_id"), ("chave", "chave"),
                         ("versao_aplicada", "versao")):
        if linha.get(campo) is not None:
            r[chave] = linha[campo]
    return r


def _buscar(app, vuuid):
    return app.banco.um("SELECT * FROM vistorias WHERE uuid=?", vuuid)


def registrar(app, manifesto, usuario, origem="rede"):
    """Guarda o manifesto e informa o que falta enviar. Repetir é inofensivo."""
    conferir_formato(manifesto)
    with app.banco.tx():
        linha = _buscar(app, manifesto["uuid"])
        if linha and linha["estado"] != "recebendo":
            return _situacao(linha)
        quando = agora()
        app.banco.rodar(
            "INSERT INTO vistorias(uuid, estado, manifesto, chave, enviado_por, enviado_nome, origem, criado_em, "
            "atualizado_em) VALUES(?, 'recebendo', ?, ?, ?, ?, ?, ?, ?) "
            "ON CONFLICT(uuid) DO UPDATE SET manifesto=excluded.manifesto, enviado_por=excluded.enviado_por, "
            "enviado_nome=excluded.enviado_nome, origem=excluded.origem, atualizado_em=excluded.atualizado_em",
            manifesto["uuid"], json.dumps(manifesto, ensure_ascii=False), txt(manifesto["veiculo"].get("chave")),
            usuario["matricula"], usuario["nome"], origem, quando, quando)
        return {"estado": "recebendo", "faltam": _faltam(app, manifesto)}


def guardar_foto(app, vuuid, fuuid, dados):
    linha = _buscar(app, conferir_uuid(vuuid))
    if not linha:
        raise RotaErro("Vistoria não encontrada", 404)
    if linha["estado"] != "recebendo":
        return
    meta = next((f for f in json.loads(linha["manifesto"])["fotos"] if f["uuid"] == fuuid), None)
    if not meta:
        raise RotaErro("Foto não pertence a esta vistoria", 404)
    if sha256(dados) != meta["sha256"]:
        raise RotaErro("A foto chegou incompleta ou alterada. Envie novamente.")
    destino = caminho_recebido(app, vuuid, fuuid)
    destino.parent.mkdir(parents=True, exist_ok=True)
    temp = destino.with_name(f"{destino.name}.{secrets.token_hex(4)}.parte")
    temp.write_bytes(dados)
    os.replace(temp, destino)


# --------------------------------------------------------------- aplicação
def _complemento(m):
    """As etapas de um envio parcial, ou None se a vistoria veio inteira."""
    if not isinstance(m.get("complemento"), list):
        return None
    ids = [e["id"] for e in TODAS_ETAPAS if e["id"] in m["complemento"]]
    return ids or None


def validar(m):
    """Mesmas regras da conclusão feita na tela."""
    dados = m["dados"]
    situacao = txt(dados.get("situacao"))
    if situacao not in SITUACOES:
        raise RotaErro("Informe a situação aparente do veículo.")
    if dados.get("farois_funcionando") == "Não" and not txt(dados.get("farois_problema")):
        raise RotaErro("Descreva o problema dos faróis/lanternas.")
    if dados.get("pendencia_grave") == "Sim" and not txt(dados.get("pendencia_grave_motivo")):
        raise RotaErro("Descreva a pendência grave.")
    if not txt(m["vistoriador"].get("nome")) or not txt(m["vistoriador"].get("matricula")):
        raise RotaErro("Vistoria sem vistoriador.")
    ler_assinaturas(m)
    roteiro = ler_roteiro(m.get("roteiro"))
    exigir_roteiro(roteiro, situacao)
    etapas_do_roteiro = ETAPAS_IMPLEMENTO if roteiro else ETAPAS
    aceitas = {e["id"] for e in etapas_do_roteiro}
    if any(f["etapa"] not in aceitas for f in m["fotos"]):
        raise RotaErro("Etapa inválida.")
    puladas_m = m.get("puladas") or []
    pedidas = _complemento(m)  # complemento de uma vistoria devolvida: só as etapas pedidas
    if pedidas and any(f["etapa"] not in pedidas for f in m["fotos"]):
        raise RotaErro("Há fotos fora das etapas pedidas na devolução.")
    sem_foto = []
    for e in etapas_do_roteiro:
        if pedidas and e["id"] not in pedidas:
            continue
        n = sum(1 for f in m["fotos"] if f["etapa"] == e["id"])
        if n > 1 and not e.get("multi"):
            raise RotaErro(f"A etapa '{e['titulo']}' aceita uma foto só.")
        if not n and e["id"] not in puladas_m and not (e.get("avarias") and m.get("sem_avarias")):
            sem_foto.append(e["titulo"])
    if sem_foto and situacao != "Não localizado":
        raise RotaErro("Faltam etapas: " + "; ".join(sem_foto))


def _chave_corrigida(m, v):
    mudou = m.get("cadastro_alterado") or {}
    return calcular_chave(mudou["placa"] if "placa" in mudou else v.get("placa"),
                          mudou["patrimonio"] if "patrimonio" in mudou else v.get("patrimonio"))


def _veiculo_alvo(app, m):
    """(id, ident) do veículo desta vistoria; id None se for um cadastro novo feito em campo."""
    vid, ident = m["veiculo"].get("id"), m["veiculo"].get("ident")
    if vid is None and m.get("anterior"):
        anterior = _buscar(app, m["anterior"])
        if anterior and anterior["estado"] == "aplicada":
            vid, ident = anterior["veiculo_id"], anterior["veiculo_ident"]
    return vid, ident


def _por_chave(app, chave):
    return app.banco.um("SELECT * FROM veiculos WHERE chave=?", chave)


def _conflito(app, m):
    """Devolve (motivo ou None, veículo ou None)."""
    if m.get("base_id") != base_id(app.banco):
        return "banco_zerado", None
    vid, ident = _veiculo_alvo(app, m)
    if vid is None:
        novo = m.get("novo") or {}
        chave = calcular_chave(novo.get("placa"), novo.get("patrimonio"))
        if not chave:
            raise RotaErro("Informe a placa ou o número de patrimônio.")
        existente = _por_chave(app, chave)
        return ("ja_existe", existente) if existente else (None, None)
    v = app.banco.um("SELECT * FROM veiculos WHERE id=?", vid)
    if not v or v["ident"] != ident:
        return "excluido", None
    if v["versao"] != m["veiculo"].get("base_versao"):
        # o celular pode não ter recebido a resposta do próprio envio anterior
        anterior = _buscar(app, m["anterior"]) if m.get("anterior") else None
        if not (anterior and anterior["versao_aplicada"] == v["versao"]):
            return "vistoria_mais_recente", v
    outro = _por_chave(app, _chave_corrigida(m, v))
    if outro and outro["id"] != v["id"]:
        return "identificacao_duplicada", v
    return None, v


def _cadastro_do_celular(m):
    dados = m["novo"] if tem_chaves(m.get("novo")) else {**(m.get("cadastro") or {}), **(m.get("cadastro_alterado") or {})}
    campos = {k: txt(dados.get(k)) for k in CAD if txt(dados.get(k))}
    if not calcular_chave(campos.get("placa"), campos.get("patrimonio")):
        campos["placa"] = txt(m["veiculo"].get("chave"))
    return campos


def _criar_veiculo(app, m):
    campos = _cadastro_do_celular(m)
    chave = calcular_chave(campos.get("placa"), campos.get("patrimonio"))
    if not chave:
        raise RotaErro("Informe a placa ou o número de patrimônio.")
    return app.banco.inserir("veiculos", {"chave": chave, "criado_em": agora(), "origem": "campo", **campos})


def _gravar_vistoria(app, m, v, marcadas):
    pasta = pasta_fotos(app, v["chave"])
    pasta.mkdir(parents=True, exist_ok=True)
    roteiro = ler_roteiro(m.get("roteiro"))
    indices = {e["id"]: i for i, e in enumerate(ETAPAS_IMPLEMENTO if roteiro else ETAPAS)}
    linhas = []
    for f in m["fotos"]:
        dados = caminho_recebido(app, m["uuid"], f["uuid"]).read_bytes()
        marcada = marcadas.get(f["uuid"])
        if not marcada:
            raise RotaErro("Ainda faltam fotos desta vistoria. Envie novamente.")
        base = f"{indices[f['etapa']] + 1:02d}_{f['etapa']}_{f['seq']:02d}_{f['uuid'][:8]}"
        # a salva leva a marca; o original fica ao lado, para o PDF
        nome = guardar_foto_marcada(app, v["chave"], base, dados, marcada[0], marcada[1])
        linhas.append({"veiculo_id": v["id"], "etapa": f["etapa"], "seq": f["seq"], "arquivo": nome,
                       "legenda": txt(f.get("legenda")), "lat": num(f.get("lat")), "lon": num(f.get("lon")),
                       "acc": num(f.get("acc")), "criado_em": quando_valido(f.get("quando")),
                       "usuario": txt(m["vistoriador"].get("nome"))})
    novos = {l["arquivo"] for l in linhas}
    pedidas = _complemento(m)
    substituidas = [f for f in fotos_do_veiculo(app, v["id"]) if not pedidas or f["etapa"] in pedidas]
    antigos = [f["arquivo"] for f in substituidas if f["arquivo"] not in novos]
    for f in substituidas:
        app.banco.rodar("DELETE FROM fotos WHERE id=?", f["id"])
    for l in linhas:
        app.banco.inserir("fotos", l)

    sets = {k: txt(m["dados"].get(k)) for k in VIST}
    validar_defeitos(sets, {"tipo": v.get("tipo"), "roteiro": "1" if roteiro else "", "farois_funcionando": "",
                            "farois_problema": "", "categoria": "", "pendencia_grave": "",
                            "pendencia_grave_motivo": ""})
    conferir_placa_nova(sets, v)
    conferir_tipo(app, sets)
    # o aplicativo antigo aceitava texto: não trava o envio, só fica o aviso
    n = normalizar_hodometro(sets.get("odometro"))
    sets["odometro"] = n if n is not None else sets.get("odometro")
    com_foto = {f["etapa"] for f in m["fotos"]}
    gps = m.get("gps") or {}
    mantidas = [e for e in puladas(v) if e not in pedidas] if pedidas else []
    novas_puladas = [e for e in (m.get("puladas") or []) if e in indices and e not in com_foto]
    if pedidas and "avarias" not in pedidas:
        sem_avarias = v.get("sem_avarias")
    else:
        sem_avarias = 1 if m.get("sem_avarias") and "avarias" not in com_foto else 0
    sets.update(AGUARDANDO)
    sets.update({
        "itens": limpar_itens(m.get("itens")),
        # reenvio parcial pelo aplicativo antigo não apaga o roteiro que já havia
        "roteiro": json.dumps(roteiro, ensure_ascii=False) if roteiro else (v.get("roteiro") if pedidas else ""),
        "puladas": json.dumps(sorted(set(mantidas) | set(novas_puladas))), "sem_avarias": sem_avarias,
        "status": "concluido", "vistoriador_nome": txt(m["vistoriador"].get("nome")),
        "vistoriador_matricula": txt(m["vistoriador"].get("matricula")), "inicio": quando_valido(m.get("inicio")),
        "fim": quando_valido(m.get("fim")), "lat": num(gps.get("lat")), "lon": num(gps.get("lon")),
        "acc": num(gps.get("acc")), "vistoria_uuid": m["uuid"]})
    sets["alerta_hodometro"] = alerta_hodometro(app, {**v, **sets})
    app.banco.atualizar("veiculos", sets, v["id"])
    assinadas = ler_assinaturas(m)
    salvo = achar(app, v["id"])
    registro = (registro_de_assinaturas(assinadas, m["uuid"], sets["fim"],
                                        integridade(salvo, fotos_do_veiculo(app, v["id"]), pasta))
                if assinadas else "")
    app.banco.atualizar("veiculos", {"assinaturas": registro}, v["id"])
    registrar_providencia(app, {**v, **sets}, "Vistoria enviada pelo celular")
    registrar_troca_de_placa(app, {**v, **sets}, "Vistoria enviada pelo celular")
    return antigos


def _aplicar(app, m, veiculo, marcadas):
    """Grava a vistoria no veículo (dentro de uma transação)."""
    renomeada = None
    if not veiculo:
        vid = _criar_veiculo(app, m)
    else:
        vid = veiculo["id"]
        arquivar(app, veiculo, "Substituída por nova vistoria", por=txt(m["vistoriador"].get("nome")))
        mudou = {k: v for k, v in (m.get("cadastro_alterado") or {}).items() if k in CAD}
        if mudou:
            gravar_cadastro(app, veiculo, mudou)
    v = achar(app, vid)
    if veiculo and v["chave"] != veiculo["chave"]:
        renomeada = (pasta_fotos(app, v["chave"]), pasta_fotos(app, veiculo["chave"]))
    try:
        antigos = _gravar_vistoria(app, m, v, marcadas)
        return vid, achar(app, vid)["versao"], antigos
    except BaseException:
        if renomeada and renomeada[0].exists() and not renomeada[1].exists():
            renomeada[0].rename(renomeada[1])  # o banco vai desfazer; a pasta volta junto
        raise


def _concluir_aplicacao(app, m, veiculo, marcadas):
    """Aplica e marca como aplicada. Devolve o que fazer depois do commit."""
    vid, versao, antigos = _aplicar(app, m, veiculo, marcadas)
    v = achar(app, vid)
    app.banco.rodar("UPDATE vistorias SET estado='aplicada', veiculo_id=?, veiculo_ident=?, chave=?, "
                    "versao_aplicada=?, atualizado_em=? WHERE uuid=?", vid, v["ident"], v["chave"], versao, agora(),
                    m["uuid"])

    def depois():
        gravar_imagens(pasta_fotos(app, v["chave"]), m["uuid"], ler_assinaturas(m))
        for arquivo in antigos:
            apagar_arquivo_foto(app, v["chave"], arquivo)
        # a cópia de recebimento já está nas fotos do veículo
        shutil.rmtree(app.recebidos_dir / m["uuid"], ignore_errors=True)
    return depois


def _preparar_marcas(app, vuuid):
    """Marca as fotos recebidas antes da transação: é a parte demorada."""
    marcadas = {}
    linha = _buscar(app, vuuid)
    if not linha or linha["estado"] == "aplicada":
        return marcadas
    for f in json.loads(linha["manifesto"])["fotos"]:
        try:
            dados = caminho_recebido(app, vuuid, f["uuid"]).read_bytes()
        except OSError:
            continue  # ainda não chegou, ou outro envio acabou de aplicar
        marcadas[f["uuid"]] = aplicar_marca(dados, quando_valido(f.get("quando")), app.log)
    return marcadas


def _com_pdf(app, vuuid, usuario):
    """Resposta final de uma vistoria aplicada, gerando o PDF."""
    r = _situacao(_buscar(app, vuuid))
    try:
        if not app.gerar_pdf_veiculo:
            raise RotaErro("Gerador de PDF indisponível.")
        app.gerar_pdf_veiculo(r["veiculo_id"], usuario)
        r["pdf"] = True
    except Exception as e:  # noqa: BLE001  o recebimento continua valendo
        app.log(f"  [!] PDF não gerado ({r.get('chave')}): {e}")
        r["pdf"] = False
        r["pdf_erro"] = str(e)
    return r


def finalizar(app, vuuid, usuario):
    """Confere, aplica tudo de uma vez ou manda para revisão. Repetir é inofensivo."""
    conferir_uuid(vuuid)
    marcadas = _preparar_marcas(app, vuuid)
    depois = None
    pronto = None
    with app.banco.tx():
        linha = _buscar(app, vuuid)
        if not linha:
            raise RotaErro("Vistoria não encontrada", 404)
        if linha["estado"] != "recebendo":
            pronto = {**_situacao(linha), "pdf": linha["estado"] == "aplicada" and pdf_path(app, linha["chave"]).exists()}
        else:
            m = json.loads(linha["manifesto"])
            if _faltam(app, m):
                raise RotaErro("Ainda faltam fotos desta vistoria. Envie novamente.")
            validar(m)
            if _complemento(m) and m["veiculo"].get("id") is None:
                raise RotaErro("Complemento sem veículo.")
            motivo, veiculo = _conflito(app, m)
            if motivo:
                app.banco.rodar(
                    "UPDATE vistorias SET estado='revisao', motivo=?, veiculo_id=?, veiculo_ident=?, chave=?, "
                    "atualizado_em=? WHERE uuid=?", motivo, veiculo["id"] if veiculo else m["veiculo"].get("id"),
                    veiculo["ident"] if veiculo else None, veiculo["chave"] if veiculo else linha["chave"], agora(),
                    vuuid)
                pronto = {**_situacao(_buscar(app, vuuid)), "pdf": False}
            else:
                depois = _concluir_aplicacao(app, m, veiculo, marcadas)
    if pronto:
        return pronto
    depois()
    return _com_pdf(app, vuuid, usuario)


# ----------------------------------------------------------------- revisão
def envios(app):
    return [{"uuid": r["uuid"], "estado": r["estado"], "motivo": r["motivo"], "chave": r["chave"],
             "vistoriador": json.loads(r["manifesto"])["vistoriador"].get("nome"), "enviado_nome": r["enviado_nome"],
             "origem": r["origem"], "criado_em": r["criado_em"], "atualizado_em": r["atualizado_em"]}
            for r in app.banco.todos("SELECT * FROM vistorias ORDER BY criado_em DESC, rowid DESC")]


def _veiculo_da_revisao(app, linha):
    """O mesmo veículo de quando a vistoria foi para revisão, se ainda existir.
    O id sozinho não basta: o SQLite o reaproveita depois de exclusão ou de zerar o banco."""
    if not linha["veiculo_ident"]:
        return None
    return app.banco.um("SELECT * FROM veiculos WHERE id=? AND ident=?", linha["veiculo_id"], linha["veiculo_ident"])


def revisoes(app):
    """Vistorias que esperam decisão: a recebida ao lado da atual."""
    saida = []
    for r in app.banco.todos("SELECT * FROM vistorias WHERE estado='revisao' ORDER BY criado_em, rowid"):
        m = json.loads(r["manifesto"])
        v = _veiculo_da_revisao(app, r)
        recebida = {k: m.get(k) for k in ("dados", "itens", "roteiro", "vistoriador", "inicio", "fim", "gps",
                                          "cadastro_alterado", "novo", "puladas", "sem_avarias")}
        recebida["chave"] = r["chave"]
        recebida["fotos"] = [{**f, "url": f"/api/app/vistorias/{r['uuid']}/fotos/{f['uuid']}"} for f in m["fotos"]]
        saida.append({"uuid": r["uuid"], "motivo": r["motivo"], "enviado_nome": r["enviado_nome"],
                      "criado_em": r["criado_em"], "recebida": recebida,
                      "atual": veiculo_dict(app, v, True) if v else None})
    return saida


def _veiculo_para_usar(app, linha, m):
    v = _veiculo_da_revisao(app, linha)
    if v:
        return v
    campos = _cadastro_do_celular(m)
    return _por_chave(app, txt(m["veiculo"].get("chave"))) or _por_chave(
        app, calcular_chave(campos.get("placa"), campos.get("patrimonio")))


def decidir(app, vuuid, decisao, usuario):
    conferir_uuid(vuuid)
    if decisao not in ("usar", "manter"):
        raise RotaErro("Decisão inválida.")
    marcadas = _preparar_marcas(app, vuuid) if decisao == "usar" else None
    depois = None
    with app.banco.tx():
        linha = _buscar(app, vuuid)
        if not linha or linha["estado"] != "revisao":
            raise RotaErro("Esta vistoria não está aguardando decisão.")
        if decisao == "manter":
            app.banco.rodar("UPDATE vistorias SET estado='arquivada', atualizado_em=? WHERE uuid=?", agora(), vuuid)
        else:
            m = json.loads(linha["manifesto"])
            if _faltam(app, m):
                raise RotaErro("As fotos recebidas desta vistoria não estão mais completas.")
            veiculo = _veiculo_para_usar(app, linha, m)
            if not veiculo and _complemento(m):
                raise RotaErro("O veículo desta vistoria não existe mais, e o envio traz só parte das fotos.")
            if veiculo:
                outro = _por_chave(app, _chave_corrigida(m, veiculo))
                if outro and outro["id"] != veiculo["id"]:  # a correção de placa colidiria: não aplica
                    m["cadastro_alterado"] = {k: x for k, x in (m.get("cadastro_alterado") or {}).items()
                                              if k not in ("placa", "patrimonio")}
            depois = _concluir_aplicacao(app, m, veiculo, marcadas)
    if decisao == "manter":
        return {"estado": "arquivada"}
    depois()
    return _com_pdf(app, vuuid, usuario)


def relatorios_disponiveis(app):
    """Relatórios que o computador já gerou: o mais novo de cada arquivo."""
    vistos, lista = set(), []
    for r in app.banco.todos("SELECT * FROM relatorios WHERE arquivo IS NOT NULL ORDER BY id DESC"):
        if r["arquivo"] in vistos or not (app.rel_dir / r["arquivo"]).exists():
            continue
        vistos.add(r["arquivo"])
        v = app.banco.um("SELECT marca_modelo, secretaria FROM veiculos WHERE chave=?", r["referencia"]) or {}
        lista.append({"tipo": r["tipo"], "referencia": r["referencia"], "numero": r["numero"],
                      "gerado_em": r["gerado_em"], "url": f"/relatorios/{r['arquivo']}",
                      "marca_modelo": v.get("marca_modelo") or "", "secretaria": v.get("secretaria") or ""})
    return lista
