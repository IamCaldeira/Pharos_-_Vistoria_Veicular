"""Secretarias: o nome é a ligação com veículos, usuários e o histórico."""
from .util import norm, txt

TROCA_SO_POR_TRANSFERENCIA = "Para mudar a secretaria, use Transferir."


def troca_de_secretaria(atual, nova):
    """Verdadeiro quando já há secretaria e o novo valor é outra (ou vazio)."""
    return bool(txt(atual)) and nova is not None and norm(nova) != norm(atual)


def sincronizar(banco):
    """Põe na lista os nomes que já aparecem nos dados (planilha, cadastro antigo)."""
    conhecidas = {s["chave"] for s in banco.todos("SELECT chave FROM secretarias")}
    for r in banco.todos("SELECT secretaria FROM veiculos UNION SELECT secretaria FROM usuarios"):
        chave = norm(r["secretaria"])
        if not chave or chave in conhecidas:
            continue
        conhecidas.add(chave)
        banco.inserir("secretarias", {"sigla": "", "nome": txt(r["secretaria"]), "chave": chave})


def por_nome(banco):
    return banco.todos("SELECT * FROM secretarias ORDER BY nome COLLATE NOCASE")


_COLUNAS = [("veiculos", "secretaria"), ("usuarios", "secretaria"), ("transferencias", "origem"),
            ("transferencias", "destino")]
_RELATORIOS = ["Relatório da frota por secretaria", "Pendências de vistoria"]


def levar_nome(banco, antigo, novo):
    """Troca o nome em todos os registros. Deve rodar dentro de uma transação."""
    chave = norm(antigo)

    def trocar(tabela, coluna, filtro="", args=()):
        for r in banco.todos(f"SELECT rowid AS linha, {coluna} AS valor FROM {tabela} {filtro}", *args):
            if norm(r["valor"]) == chave and r["valor"] != novo:
                banco.rodar(f"UPDATE {tabela} SET {coluna}=? WHERE rowid=?", novo, r["linha"])
    for tabela, coluna in _COLUNAS:
        trocar(tabela, coluna)
    trocar("relatorios", "referencia", f"WHERE tipo IN ({','.join('?' * len(_RELATORIOS))})", _RELATORIOS)
