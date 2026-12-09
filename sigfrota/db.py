"""Banco SQLite: conexão por thread, transações aninháveis e o esquema (com migração por colunas)."""
import secrets
import sqlite3
import threading
from contextlib import contextmanager

from .definicoes import COLUNAS_VISTORIA
from .util import agora, chave_mat


class Banco:
    def __init__(self, caminho):
        self.caminho = str(caminho)
        self._local = threading.local()
        self._abertas = []
        self._trava = threading.Lock()
        migrar(self)

    @property
    def db(self):
        c = getattr(self._local, "c", None)
        if c is None:
            c = sqlite3.connect(self.caminho, timeout=30, isolation_level=None, check_same_thread=False)
            c.row_factory = sqlite3.Row
            c.execute("PRAGMA journal_mode=WAL")
            c.execute("PRAGMA foreign_keys=OFF")
            self._local.c = c
            self._local.nivel = 0
            with self._trava:
                self._abertas.append(c)
        return c

    def um(self, sql, *args):
        r = self.db.execute(sql, args).fetchone()
        return dict(r) if r else None

    def todos(self, sql, *args):
        return [dict(r) for r in self.db.execute(sql, args).fetchall()]

    def rodar(self, sql, *args):
        return self.db.execute(sql, args)

    def inserir(self, tabela, dados):
        cols = list(dados)
        cur = self.db.execute(f"INSERT INTO {tabela}({','.join(cols)}) VALUES({','.join('?' * len(cols))})",
                              [dados[c] for c in cols])
        return cur.lastrowid

    def atualizar(self, tabela, sets, id_):
        if not sets:
            return
        cols = list(sets)
        self.db.execute(f"UPDATE {tabela} SET {', '.join(c + '=?' for c in cols)} WHERE id=?",
                        [sets[c] for c in cols] + [id_])

    def colunas(self, tabela):
        return {r[1] for r in self.db.execute(f"PRAGMA table_info({tabela})")}

    @contextmanager
    def tx(self):
        """Transação; dentro de outra, apenas participa dela."""
        c = self.db
        if self._local.nivel > 0:
            self._local.nivel += 1
            try:
                yield
            finally:
                self._local.nivel -= 1
            return
        c.execute("BEGIN IMMEDIATE")
        self._local.nivel = 1
        try:
            yield
            c.execute("COMMIT")
        except BaseException:
            c.execute("ROLLBACK")
            raise
        finally:
            self._local.nivel = 0

    def fechar_thread(self):
        c = getattr(self._local, "c", None)
        if c is not None:
            try:
                c.close()
            finally:
                self._local.c = None
                with self._trava:
                    if c in self._abertas:
                        self._abertas.remove(c)

    def fechar(self):
        with self._trava:
            for c in self._abertas:
                try:
                    c.close()
                except sqlite3.Error:
                    pass
            self._abertas.clear()
        self._local.c = None


def _garantir(banco, tabela, colunas):
    existentes = banco.colunas(tabela)
    for nome, tipo in colunas:
        if nome not in existentes:
            banco.db.execute(f"ALTER TABLE {tabela} ADD COLUMN {nome} {tipo}")


def migrar(banco):
    c = banco.db
    c.executescript("""
    CREATE TABLE IF NOT EXISTS usuarios(
        id INTEGER PRIMARY KEY, nome TEXT NOT NULL, matricula TEXT NOT NULL UNIQUE);
    CREATE TABLE IF NOT EXISTS sessoes(
        token TEXT PRIMARY KEY, nome TEXT, matricula TEXT, criado TEXT);
    CREATE TABLE IF NOT EXISTS veiculos(
        id INTEGER PRIMARY KEY, chave TEXT NOT NULL UNIQUE,
        patrimonio TEXT, placa TEXT, tipo TEXT, marca_modelo TEXT, ano TEXT,
        chassi TEXT, renavam TEXT, secretaria TEXT, local_cadastro TEXT,
        responsavel TEXT, situacao_cadastro TEXT,
        origem TEXT DEFAULT 'importado', criado_em TEXT,
        status TEXT DEFAULT 'pendente', situacao TEXT, odometro TEXT,
        local_visto TEXT, obs TEXT, vistoriador_nome TEXT,
        vistoriador_matricula TEXT, inicio TEXT, fim TEXT,
        lat REAL, lon REAL, acc REAL,
        puladas TEXT DEFAULT '[]', sem_avarias INTEGER DEFAULT 0);
    CREATE TABLE IF NOT EXISTS fotos(
        id INTEGER PRIMARY KEY, veiculo_id INTEGER NOT NULL, etapa TEXT,
        seq INTEGER DEFAULT 1, arquivo TEXT, legenda TEXT,
        lat REAL, lon REAL, acc REAL, criado_em TEXT, usuario TEXT);
    CREATE TABLE IF NOT EXISTS relatorios(
        id INTEGER PRIMARY KEY, numero TEXT UNIQUE, tipo TEXT, referencia TEXT,
        arquivo TEXT, sha256 TEXT, codigo TEXT, gerado_em TEXT,
        usuario_nome TEXT, usuario_matricula TEXT);
    """)
    texto = lambda *nomes: [(n, "TEXT") for n in nomes]
    _garantir(banco, "veiculos", texto(
        "uso_local", "motorista", "plotado", "itens", "placa_legivel", "parabrisa_quebrado",
        "farois_funcionando", "farois_problema", "categoria", "placa_patrimonial", "motor",
        "pendencia_grave", "pendencia_grave_motivo", "carroceria", "observacoes_gerais", "posse",
        "cedente", "cessionario", "manutencao_cessionario", "tipo_vistoria", "motorista_matricula",
        "tipo_detalhe", "alerta_hodometro", "conferencia", "conferencia_por", "conferencia_em",
        "conferencia_motivo", "conferencia_etapas", "assinaturas", "roteiro",
        "placa_patrimonial_nova", "placa_patrimonial_anterior", "versao", "vistoria_uuid", "ident"))
    # a pergunta da placa patrimonial vale só para máquinas
    c.execute("UPDATE veiculos SET placa_patrimonial='' WHERE categoria='Veículo' AND placa_patrimonial<>''")
    _garantir(banco, "usuarios", [("senha_hash", "TEXT"), ("salt", "TEXT"),
                                  ("perfil", "TEXT DEFAULT 'vistoriador'"), ("ativo", "INTEGER DEFAULT 1"),
                                  ("matricula_chave", "TEXT"), ("modulos", "TEXT"), ("secretaria", "TEXT")])
    for u in banco.todos("SELECT id, matricula FROM usuarios WHERE matricula_chave IS NULL"):
        c.execute("UPDATE usuarios SET matricula_chave=? WHERE id=?", (chave_mat(u["matricula"]), u["id"]))
    try:
        c.execute("CREATE UNIQUE INDEX IF NOT EXISTS ux_usuarios_matchave ON usuarios(matricula_chave)")
    except sqlite3.IntegrityError:
        print("  [!] Há usuários com matrículas equivalentes (ex.: '12.345' e '12345'); ajuste pelo painel.")
    c.executescript("""
    CREATE TABLE IF NOT EXISTS meta(chave TEXT PRIMARY KEY, valor TEXT);
    CREATE TABLE IF NOT EXISTS vistorias(
        uuid TEXT PRIMARY KEY, estado TEXT NOT NULL, motivo TEXT, manifesto TEXT NOT NULL,
        veiculo_id INTEGER, veiculo_ident TEXT, chave TEXT, versao_aplicada TEXT, enviado_por TEXT,
        enviado_nome TEXT, origem TEXT, criado_em TEXT, atualizado_em TEXT);
    CREATE TABLE IF NOT EXISTS secretarias(id INTEGER PRIMARY KEY, sigla TEXT, nome TEXT NOT NULL, chave TEXT UNIQUE);
    CREATE TABLE IF NOT EXISTS transferencias(
        id INTEGER PRIMARY KEY, tipo TEXT NOT NULL, alvo_id INTEGER NOT NULL, alvo_nome TEXT, origem TEXT,
        destino TEXT, data TEXT, motivo TEXT, arquivo TEXT, nome_original TEXT, registrado_em TEXT,
        registrado_por TEXT);
    CREATE TABLE IF NOT EXISTS auditoria(
        id INTEGER PRIMARY KEY, em TEXT NOT NULL, matricula TEXT, usuario TEXT, perfil TEXT, ip TEXT,
        origem TEXT, modulo TEXT, acao TEXT, alvo TEXT, detalhe TEXT, metodo TEXT, rota TEXT,
        status INTEGER, resultado TEXT, erro TEXT);
    CREATE INDEX IF NOT EXISTS ix_auditoria_em ON auditoria(em);
    CREATE INDEX IF NOT EXISTS ix_auditoria_matricula ON auditoria(matricula);
    CREATE TABLE IF NOT EXISTS historico(
        id INTEGER PRIMARY KEY, veiculo_id INTEGER, veiculo_ident TEXT, chave TEXT, pasta TEXT NOT NULL UNIQUE,
        em TEXT, motivo TEXT, justificativa TEXT, por TEXT, fim TEXT, vistoria_uuid TEXT, registro TEXT NOT NULL);
    CREATE INDEX IF NOT EXISTS ix_historico_veiculo ON historico(veiculo_ident);
    CREATE TABLE IF NOT EXISTS providencias(
        id INTEGER PRIMARY KEY, veiculo_id INTEGER, veiculo_ident TEXT, chave TEXT, descricao TEXT,
        criada_em TEXT, origem TEXT, estado TEXT NOT NULL, os_id INTEGER, baixada_por TEXT, baixada_em TEXT,
        baixa_texto TEXT);
    """)
    _garantir(banco, "transferencias", [("correcao", "INTEGER DEFAULT 0")])
    # vazio = pendência grave; "placa" = trocar a placa no sistema patrimonial
    _garantir(banco, "providencias", [("tipo", "TEXT DEFAULT ''"), ("placa_nova", "TEXT")])

    # gatilhos: qualquer rota que mexa na vistoria muda a versão do veículo
    nova = "UPDATE veiculos SET versao=lower(hex(randomblob(16))) WHERE id="
    mudou = " OR ".join(f"COALESCE(OLD.{k},'') IS NOT COALESCE(NEW.{k},'')" for k in COLUNAS_VISTORIA)
    c.execute("DROP TRIGGER IF EXISTS tg_versao_veiculo")
    c.execute(f"CREATE TRIGGER tg_versao_veiculo AFTER UPDATE OF {', '.join(COLUNAS_VISTORIA)} ON veiculos "
              f"WHEN {mudou} BEGIN {nova}NEW.id; END")
    for evento, linha in (("INSERT", "NEW"), ("UPDATE", "NEW"), ("DELETE", "OLD")):
        c.execute(f"CREATE TRIGGER IF NOT EXISTS tg_versao_foto_{evento.lower()} AFTER {evento} ON fotos "
                  f"BEGIN {nova}{linha}.veiculo_id; END")
    # o SQLite reaproveita ids de veículos excluídos; "ident" nunca se repete
    c.execute("CREATE TRIGGER IF NOT EXISTS tg_ident AFTER INSERT ON veiculos WHEN NEW.ident IS NULL "
              "BEGIN UPDATE veiculos SET ident=lower(hex(randomblob(16))) WHERE id=NEW.id; END")
    c.execute("UPDATE veiculos SET ident=lower(hex(randomblob(16))) WHERE ident IS NULL")
    c.execute("INSERT OR IGNORE INTO meta VALUES('base_id', ?)", (secrets.token_hex(16),))


def base_id(banco):
    return banco.um("SELECT valor FROM meta WHERE chave='base_id'")["valor"]


def nova_base(banco):
    """Chamado quando o banco é zerado: ids antigos deixam de valer para os celulares."""
    banco.rodar("UPDATE meta SET valor=? WHERE chave='base_id'", secrets.token_hex(16))
    return base_id(banco)
