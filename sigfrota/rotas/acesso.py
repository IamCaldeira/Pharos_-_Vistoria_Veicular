"""Login, primeiro administrador, senhas e usuários."""
import re
import secrets
import time

from ..erros import RotaErro
from ..permissoes import MODULOS, PERFIS_INFO, colunas_de_acesso, publico
from ..senha import confere_senha, hash_senha
from ..util import agora, chave_mat, nome_limpo, norm, txt


def admins_ativos(banco, excluir_id=0):
    return banco.um("SELECT COUNT(*) AS n FROM usuarios WHERE perfil='admin' AND ativo=1 "
                    "AND senha_hash IS NOT NULL AND id<>?", excluir_id)["n"]


def tem_admin(banco):
    return admins_ativos(banco) > 0


def autenticar(app, matricula, senha_informada):
    """Confere matrícula e senha (5 erros seguidos bloqueiam por 5 minutos)."""
    mat = chave_mat(matricula)
    senha = str(senha_informada or "")
    t = app.tentativas.get(mat)
    if t and t["ate"] > time.time():
        raise RotaErro(f"Muitas tentativas erradas. Aguarde {int((t['ate'] - time.time()) // 60) + 1} minuto(s).",
                       429)
    u = app.banco.um("SELECT * FROM usuarios WHERE matricula_chave=?", mat)
    if u and u["ativo"] and not u["senha_hash"]:
        raise RotaErro("Este usuário ainda não tem senha. Peça ao administrador para definir uma.")
    if not u or not u["ativo"] or not confere_senha(senha, u["senha_hash"], u["salt"]):
        n = (t["n"] if t else 0) + 1
        app.tentativas[mat] = {"n": n, "ate": time.time() + 300 if n >= 5 else 0}
        raise RotaErro("Matrícula ou senha incorretos.")
    app.tentativas.pop(mat, None)
    return u


def criar_sessao(banco, nome, matricula):
    token = secrets.token_hex(24)
    banco.rodar("INSERT INTO sessoes VALUES(?,?,?,?)", token, nome, matricula, agora())
    return token


def cookie(token):
    return {"Set-Cookie": f"sid={token}; Path=/; Max-Age=31536000; HttpOnly; SameSite=Lax"}


def _tentativa(p, d):
    p.auditoria["matricula"] = txt(d.get("matricula"))[:40]
    p.auditoria["detalhe"] = f"Matrícula informada: {p.auditoria['matricula']}"


def login(p, _):
    d = p.corpo_json()
    _tentativa(p, d)
    u = autenticar(p.app, d.get("matricula"), d.get("senha"))
    p.auditoria["usuario"] = publico(u)
    p.auditoria["detalhe"] = ""  # só a tentativa que falha guarda a matrícula digitada
    token = criar_sessao(p.app.banco, u["nome"], u["matricula"])
    p.json({"ok": True, "usuario": publico(u)}, 200, cookie(token))


def login_app(p, _):
    d = p.corpo_json()
    _tentativa(p, d)
    u = autenticar(p.app, d.get("matricula"), d.get("senha"))
    p.auditoria["usuario"] = publico(u)
    p.auditoria["detalhe"] = ""
    p.json({"ok": True, "token": criar_sessao(p.app.banco, u["nome"], u["matricula"]), "usuario": publico(u)})


def setup(p, _):
    d = p.corpo_json()
    nome, mat, senha = nome_limpo(d.get("nome")), txt(d.get("matricula")), str(d.get("senha") or "")
    banco = p.app.banco
    if tem_admin(banco):
        raise RotaErro("O sistema já tem administrador. Entre com sua matrícula e senha.", 403)
    if len(nome) < 3 or not chave_mat(mat) or len(senha) < 4:
        raise RotaErro("Informe nome completo, matrícula e uma senha de pelo menos 4 caracteres.")
    h, salt = hash_senha(senha)
    with banco.tx():
        if tem_admin(banco):
            raise RotaErro("O sistema já tem administrador. Entre com sua matrícula e senha.", 403)
        ex = banco.um("SELECT id FROM usuarios WHERE matricula_chave=?", chave_mat(mat))
        campos = {"nome": nome, "matricula": mat, "senha_hash": h, "salt": salt, "perfil": "admin", "ativo": 1}
        if ex:
            banco.atualizar("usuarios", campos, ex["id"])
        else:
            banco.inserir("usuarios", {**campos, "matricula_chave": chave_mat(mat)})
        banco.rodar("DELETE FROM sessoes")
        token = criar_sessao(banco, nome, mat)
    pub = publico({"nome": nome, "matricula": mat, "perfil": "admin"})
    p.auditoria["usuario"] = pub
    p.json({"ok": True, "usuario": pub}, 200, cookie(token))


def logout(p, _):
    sid = p.cookie_sid()
    if sid:
        p.app.banco.rodar("DELETE FROM sessoes WHERE token=?", sid)
    p.json({"ok": True})


def minha_senha(p, _):
    d = p.corpo_json()
    atual, nova = str(d.get("atual") or ""), str(d.get("nova") or "")
    if len(nova) < 4:
        raise RotaErro("A nova senha precisa ter pelo menos 4 caracteres.")
    r = p.app.banco.um("SELECT * FROM usuarios WHERE matricula=?", p.usuario["matricula"])
    if not confere_senha(atual, r["senha_hash"], r["salt"]):
        raise RotaErro("A senha atual está incorreta.")
    h, salt = hash_senha(nova)
    p.app.banco.atualizar("usuarios", {"senha_hash": h, "salt": salt}, r["id"])
    p.json({"ok": True})


def _secretarias(banco):
    nomes = {}
    for r in banco.todos("SELECT DISTINCT secretaria FROM veiculos WHERE secretaria<>''"):
        nomes.setdefault(norm(r["secretaria"]), txt(r["secretaria"]))
    for r in banco.todos("SELECT nome FROM secretarias"):
        nomes.setdefault(norm(r["nome"]), r["nome"])
    return sorted(nomes.values(), key=str.casefold)


def listar_usuarios(p, _):
    p.exigir_admin()
    usuarios = [{**u, **publico(u)} for u in p.app.banco.todos(
        "SELECT id, nome, matricula, perfil, ativo, modulos, secretaria, (senha_hash IS NOT NULL) AS tem_senha "
        "FROM usuarios ORDER BY nome")]
    p.json({"ok": True, "usuarios": usuarios, "perfis": PERFIS_INFO, "modulos": MODULOS,
            "secretarias": _secretarias(p.app.banco)})


def criar_usuario(p, _):
    p.exigir_admin()
    d = p.corpo_json()
    nome, mat = nome_limpo(d.get("nome")), txt(d.get("matricula"))
    perfil, senha = txt(d.get("perfil")) or "vistoriador", str(d.get("senha") or "")
    if len(nome) < 3 or not chave_mat(mat):
        raise RotaErro("Informe nome completo e matrícula.")
    acesso = colunas_de_acesso(perfil, d.get("modulos"), d.get("secretaria"))
    if len(senha) < 4:
        raise RotaErro("A senha precisa ter pelo menos 4 caracteres.")
    h, salt = hash_senha(senha)
    banco = p.app.banco
    with banco.tx():
        if banco.um("SELECT 1 FROM usuarios WHERE matricula_chave=?", chave_mat(mat)):
            raise RotaErro("Já existe um usuário com essa matrícula (use 'Redefinir senha').")
        p.auditoria["alvo"] = f"{nome} (Mat. {mat})"
        banco.inserir("usuarios", {"nome": nome, "matricula": mat, "matricula_chave": chave_mat(mat),
                                   "senha_hash": h, "salt": salt, "ativo": 1, **acesso})
    p.json({"ok": True})


def acao_usuario(p, m):
    eu = p.exigir_admin()
    uid, acao = int(m[1]), m[2]
    d = p.corpo_json()
    banco = p.app.banco
    if not banco.um("SELECT 1 FROM usuarios WHERE id=?", uid):
        raise RotaErro("Usuário não encontrado", 404)
    nova = None
    if acao == "senha":
        s = str(d.get("senha") or "")
        if len(s) < 4:
            raise RotaErro("A senha precisa ter pelo menos 4 caracteres.")
        nova = hash_senha(s)
    with banco.tx():
        alvo = banco.um("SELECT * FROM usuarios WHERE id=?", uid)
        proprio = alvo["matricula"] == eu["matricula"]
        if acao in ("perfil", "acesso"):
            p.auditoria["detalhe"] = f"Perfil: {alvo['perfil']} → {txt(d.get('perfil'))}"
        if acao == "ativo":
            p.auditoria["detalhe"] = "Ativado" if d.get("ativo") else "Desativado"
        if acao == "senha":
            banco.atualizar("usuarios", {"senha_hash": nova[0], "salt": nova[1]}, uid)
            if not proprio:
                banco.rodar("DELETE FROM sessoes WHERE matricula=?", alvo["matricula"])
        elif acao in ("perfil", "acesso"):
            perfil = txt(d.get("perfil"))
            if acao == "acesso":
                colunas = colunas_de_acesso(perfil, d.get("modulos"), d.get("secretaria"))
            else:
                colunas = colunas_de_acesso(perfil, None, alvo.get("secretaria") or "")
            if proprio:
                raise RotaErro("Você não pode alterar o seu próprio perfil.")
            if alvo["perfil"] == "admin" and perfil != "admin" and admins_ativos(banco, uid) == 0:
                raise RotaErro("O sistema precisa de pelo menos um administrador.")
            banco.atualizar("usuarios", colunas, uid)
        elif acao == "ativo":
            ativo = 1 if d.get("ativo") else 0
            if proprio:
                raise RotaErro("Você não pode desativar o seu próprio usuário.")
            if not ativo and alvo["perfil"] == "admin" and admins_ativos(banco, uid) == 0:
                raise RotaErro("O sistema precisa de pelo menos um administrador ativo.")
            banco.atualizar("usuarios", {"ativo": ativo}, uid)
            if not ativo:
                banco.rodar("DELETE FROM sessoes WHERE matricula=?", alvo["matricula"])
        elif acao == "nome":
            nome = nome_limpo(d.get("nome"))
            if len(nome) < 3:
                raise RotaErro("Informe o nome completo.")
            banco.atualizar("usuarios", {"nome": nome}, uid)
        else:
            raise RotaErro("Ação inválida.", 404)
    p.json({"ok": True})


PUBLICAS = [
    ("GET", "/api/login_info", lambda p, _: p.json({"ok": True, "precisa_admin": not tem_admin(p.app.banco)})),
    ("GET", "/api/eu", lambda p, _: p.json({"ok": True, "usuario": p.exigir()})),
    ("POST", "/api/login", login),
    ("POST", "/api/setup", setup),
    ("POST", "/api/app/login", login_app),
    ("POST", "/api/logout", logout),
]
PROTEGIDAS = [
    ("POST", "/api/minha_senha", minha_senha),
    ("GET", "/api/usuarios", listar_usuarios),
    ("POST", "/api/usuarios", criar_usuario),
    ("POST", re.compile(r"/api/usuarios/(\d+)/(\w+)"), acao_usuario),
]
