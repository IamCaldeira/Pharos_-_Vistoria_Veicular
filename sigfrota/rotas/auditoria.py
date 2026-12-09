"""Consulta e exportação do registro de auditoria: só o administrador."""
from ..auditoria import consultar, para_exportar
from ..planilha import csv_bytes
from ..util import carimbo

CABECALHO = ["Data e hora", "Usuário", "Matrícula", "Perfil", "Ação", "Módulo", "Item", "Detalhe", "Resultado",
             "Origem", "Endereço (IP)", "Método", "Rota", "Status", "Erro"]
CAMPOS = ["em", "usuario", "matricula", "perfil", "acao", "modulo", "alvo", "detalhe", "resultado", "origem",
          "ip", "metodo", "rota", "status", "erro"]


def listar(p, _):
    p.exigir_admin()
    p.json({"ok": True, **consultar(p)})


def exportar(p, _):
    p.exigir_admin()
    linhas = [[r[c] for c in CAMPOS] for r in para_exportar(p)]
    p.enviar(csv_bytes(CABECALHO, linhas), "text/csv; charset=utf-8", 200,
             {"Content-Disposition": f'attachment; filename="auditoria_{carimbo(False)}.csv"'})


PUBLICAS = []
PROTEGIDAS = [("GET", "/api/auditoria", listar), ("GET", "/api/auditoria.csv", exportar)]
