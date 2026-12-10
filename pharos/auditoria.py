"""Auditoria: quem fez o quê, quando e de onde. O registro é gravado no despacho das requisições,
para cobrir todas as funções. Nunca guarda o corpo do pedido (senhas, documentos): só o que está no
endereço e o que a rota informa."""
import re

from .util import agora, txt

MODULOS = ["Acesso", "Usuários", "Veículos", "Vistorias", "Secretarias", "Relatórios", "Sistema"]


def _um(app, sql, id_):
    try:
        return app.banco.um(sql, int(id_))
    except (TypeError, ValueError):
        return None


def _veiculo(app, id_):
    r = _um(app, "SELECT chave AS t FROM veiculos WHERE id=?", id_)
    return r and r["t"]


def _usuario(app, id_):
    u = _um(app, "SELECT nome, matricula FROM usuarios WHERE id=?", id_)
    return u and f"{u['nome']} (Mat. {u['matricula']})"


def _secretaria(app, id_):
    r = _um(app, "SELECT nome AS t FROM secretarias WHERE id=?", id_)
    return r and r["t"]


def _transferencia(app, id_):
    r = _um(app, "SELECT alvo_nome AS t FROM transferencias WHERE id=?", id_)
    return r and r["t"]


def _foto(app, id_):
    f = _um(app, "SELECT v.chave, f.etapa FROM fotos f JOIN veiculos v ON v.id=f.veiculo_id WHERE f.id=?", id_)
    return f and f"{f['chave']} ({f['etapa']})"


ALVOS = {"veiculo": _veiculo, "usuario": _usuario, "secretaria": _secretaria,
         "transferencia": _transferencia, "foto": _foto}


def g(entidade, n=1):
    return lambda app, m, q: ALVOS[entidade](app, m[n])


def q_(entidade, nome="id"):
    return lambda app, m, q: ALVOS[entidade](app, q.get(nome))


def _tipo_alvo(app, m, q):
    f = ALVOS.get(q.get("tipo"))
    return f(app, q.get("id")) if f else None


def _arquivo_relatorio(app, m, q):
    r = app.banco.um("SELECT numero FROM relatorios WHERE arquivo=? ORDER BY id DESC", m[1])
    return f"{r['numero']} ({m[1]})" if r else m[1]


VEICULO = {
    "salvar": "Alterou o cadastro ou a vistoria do veículo",
    "iniciar": "Iniciou a vistoria do veículo",
    "pular": "Pulou uma etapa de fotos",
    "sem_avarias": "Marcou o veículo sem avarias",
    "refazer_etapa": "Refez uma etapa de fotos",
    "concluir": "Concluiu a vistoria do veículo",
    "reiniciar": "Reiniciou a vistoria do veículo",
    "conferencia": "Conferiu a vistoria do veículo",
    "excluir": "Excluiu o veículo",
    "pdf": "Gerou o relatório do veículo",
}
USUARIO = {"senha": "Redefiniu a senha do usuário", "perfil": "Alterou o perfil do usuário",
           "acesso": "Alterou o acesso do usuário", "ativo": "Ativou ou desativou o usuário",
           "nome": "Alterou o nome do usuário"}
FOTO = {"apagar": "Apagou uma foto da vistoria", "legenda": "Alterou a legenda de uma foto"}


def re_(padrao):
    return re.compile(padrao)


# (método, rota, módulo, ação, de onde tirar o item). A primeira que servir ganha.
REGRAS = [
    ("POST", "/api/login", "Acesso", "Entrou no sistema", None),
    ("POST", "/api/app/login", "Acesso", "Entrou pelo aplicativo", None),
    ("POST", "/api/setup", "Acesso", "Criou o primeiro administrador", None),
    ("POST", "/api/logout", "Acesso", "Saiu do sistema", None),
    ("POST", "/api/minha_senha", "Acesso", "Alterou a própria senha", None),
    ("GET", "/ca.crt", "Acesso", "Baixou o certificado de segurança", None),
    ("POST", "/api/usuarios", "Usuários", "Cadastrou usuário", None),
    ("POST", re_(r"/api/usuarios/(\d+)/(\w+)"), "Usuários",
     lambda m: USUARIO.get(m[2], f'Ação "{m[2]}" no usuário'), g("usuario")),
    ("POST", "/api/veiculos", "Veículos", "Cadastrou veículo", None),
    ("POST", re_(r"/api/veiculos/(\d+)/(\w+)"), "Veículos",
     lambda m: VEICULO.get(m[2], f'Ação "{m[2]}" no veículo'), g("veiculo")),
    ("POST", "/api/importar", "Veículos", "Importou planilha de veículos", None),
    ("GET", "/api/exportar.csv", "Veículos", "Exportou a lista de veículos (CSV)", None),
    ("POST", "/api/foto", "Vistorias", "Enviou foto da vistoria", q_("veiculo")),
    ("POST", re_(r"/api/foto/(\d+)/(apagar|legenda)"), "Vistorias",
     lambda m: FOTO.get(m[2], "Ação"), g("foto")),
    ("POST", "/api/app/vistorias", "Vistorias", "Enviou vistoria do celular", None),
    ("POST", re_(r"/api/app/vistorias/([^/]+)/finalizar"), "Vistorias",
     "Concluiu o envio da vistoria do celular", None),
    ("POST", re_(r"/api/app/revisoes/([^/]+)"), "Vistorias", "Decidiu sobre a vistoria enviada pelo celular", None),
    ("POST", "/api/app/importar", "Vistorias", "Importou o arquivo de vistorias do celular", None),
    ("POST", "/api/secretarias", "Secretarias", "Cadastrou secretaria", None),
    ("POST", re_(r"/api/secretarias/(\d+)"), "Secretarias", "Alterou a secretaria", g("secretaria")),
    ("POST", re_(r"/api/secretarias/(\d+)/juntar"), "Secretarias", "Juntou secretarias", g("secretaria")),
    ("POST", "/api/transferencias", "Secretarias", "Transferiu de secretaria (com termo)", _tipo_alvo),
    ("POST", "/api/correcoes", "Secretarias", "Corrigiu a secretaria do cadastro", None),
    ("GET", re_(r"/api/transferencias/(\d+)/termo"), "Secretarias", "Baixou termo de transferência",
     g("transferencia")),
    ("POST", "/api/relatorio_geral", "Relatórios", "Gerou o relatório consolidado da frota", None),
    ("POST", "/api/relatorio_secretaria", "Relatórios", "Gerou relatório da frota por secretaria", None),
    ("POST", "/api/relatorio_pendencias", "Relatórios", "Gerou relatório de pendências de vistoria", None),
    ("GET", re_(r"/relatorios/(.+)"), "Relatórios", "Abriu relatório em PDF", _arquivo_relatorio),
    ("POST", "/api/zerar_banco", "Sistema", "Zerou o banco de veículos", None),
    ("GET", "/api/auditoria.csv", "Sistema", "Exportou o registro de auditoria", None),
    ("POST", re_(r"/api/historico/(\d+)/comparativo"), "Relatórios", "Gerou um comparativo de vistorias", None),
    ("POST", re_(r"/api/providencias/(\d+)/baixar"), "Veículos", "Deu baixa em uma providência", None),
    ("POST", re_(r"/api/historico/(\d+)/pdf"), "Relatórios", "Reemitiu o relatório de uma vistoria anterior", None),
]
# cada foto de uma vistoria já enviada não precisa de linha própria
IGNORADAS = [("POST", re_(r"/api/app/vistorias/([^/]+)/fotos/([^/]+)"))]


def descrever(app, p):
    """O que registrar para esta requisição, ou None quando não é auditada."""
    for metodo, rota, modulo, acao, alvo in REGRAS:
        if metodo != p.metodo:
            continue
        if isinstance(rota, str):
            m = (p.caminho,) if rota == p.caminho else None
        else:
            achou = rota.fullmatch(p.caminho)
            m = (p.caminho, *achou.groups()) if achou else None
        if not m:
            continue
        item = ""
        try:
            item = (alvo(app, m, p.parametros) if alvo else "") or ""
        except Exception:  # noqa: BLE001
            item = ""
        return {"modulo": modulo, "acao": acao(m) if callable(acao) else acao, "alvo": item}
    return None


ENTRADAS = {"/api/login", "/api/app/login", "/api/setup"}


def registrar(app, p, previa, erro=""):
    """Grava a linha da requisição atendida. Nunca atrapalha o atendimento."""
    try:
        status = p.status
        extra = p.auditoria
        usuario = p.usuario or extra.get("usuario")
        matricula = (usuario or {}).get("matricula") or extra.get("matricula", "")
        negado = status in (401, 403, 429)
        linha = previa
        if not linha:
            if status not in (403, 429) or (not usuario and not matricula):
                return
            linha = {"modulo": "Acesso", "alvo": "",
                     "acao": "Bloqueado por excesso de tentativas" if status == 429 else "Tentativa sem permissão"}
        if not usuario and not matricula and status == 401 and p.caminho not in ENTRADAS:
            return
        entrada = p.caminho in ENTRADAS
        app.banco.inserir("auditoria", {
            "em": agora(), "matricula": txt(matricula), "usuario": txt((usuario or {}).get("nome")),
            "perfil": txt((usuario or {}).get("perfil")), "ip": (p.h.client_address[0] or "").replace("::ffff:", ""),
            "origem": "Aplicativo" if p.h.headers.get("Authorization") else "Navegador" if usuario or matricula else "Público",
            "modulo": linha["modulo"], "acao": linha["acao"], "alvo": txt(extra.get("alvo", linha["alvo"])),
            "detalhe": txt(extra.get("detalhe")), "metodo": p.metodo, "rota": p.caminho, "status": status,
            "resultado": "ok" if status < 400 else "negado" if negado or (entrada and status >= 400) else "erro",
            "erro": txt(erro) if status >= 400 else ""})
    except Exception as e:  # noqa: BLE001
        app.log(f"  [!] Falha ao gravar a auditoria: {e}")


def _curinga(s):
    return "%" + re.sub(r"([\\%_])", r"\\\1", str(s)) + "%"


def _filtros(p):
    onde, args = [], []
    de, ate = txt(p.q("de")), txt(p.q("ate"))
    if re.fullmatch(r"\d{4}-\d{2}-\d{2}", de):
        onde.append("em >= ?")
        args.append(f"{de} 00:00:00")
    if re.fullmatch(r"\d{4}-\d{2}-\d{2}", ate):
        onde.append("em <= ?")
        args.append(f"{ate} 23:59:59")
    for campo in ("usuario", "modulo", "resultado"):
        if p.q(campo):
            onde.append(("matricula" if campo == "usuario" else campo) + " = ?")
            args.append(p.q(campo))
    busca = txt(p.q("q"))
    if busca:
        campos = ["acao", "alvo", "detalhe", "usuario", "matricula", "rota", "ip", "erro"]
        onde.append("(" + " OR ".join(f"{c} LIKE ? ESCAPE '\\'" for c in campos) + ")")
        args.extend(_curinga(busca) for _ in campos)
    return ("WHERE " + " AND ".join(onde) if onde else ""), args


def consultar(p):
    banco = p.app.banco
    onde, args = _filtros(p)
    try:
        limite = min(200, max(1, int(p.q("limite", "50"))))
    except ValueError:
        limite = 50
    total = banco.um(f"SELECT COUNT(*) AS n FROM auditoria {onde}", *args)["n"]
    paginas = max(1, -(-total // limite))
    try:
        pagina = min(paginas, max(1, int(p.q("pagina", "1"))))
    except ValueError:
        pagina = 1
    registros = banco.todos(f"SELECT * FROM auditoria {onde} ORDER BY id DESC LIMIT ? OFFSET ?",
                            *args, limite, (pagina - 1) * limite)
    usuarios = banco.todos("SELECT matricula, MAX(usuario) AS nome FROM auditoria WHERE matricula<>'' "
                           "GROUP BY matricula ORDER BY nome COLLATE NOCASE")
    return {"registros": registros, "total": total, "pagina": pagina, "paginas": paginas,
            "usuarios": usuarios, "modulos": MODULOS}


def para_exportar(p):
    onde, args = _filtros(p)
    return p.app.banco.todos(f"SELECT * FROM auditoria {onde} ORDER BY id DESC LIMIT 100000", *args)
