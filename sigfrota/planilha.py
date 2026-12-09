"""Importação e exportação de planilhas (CSV e XLSX)."""
import csv
import io
import re

from .definicoes import ALIASES, CAD, CONTEM
from .erros import RotaErro
from .posse import posse_da_planilha
from .secretarias import troca_de_secretaria
from .util import agora, calcular_chave, norm, txt

MARCA = "PREENCHA ABAIXO"


def ler_planilha(nome, dados):
    """Lista de linhas (listas de textos) a partir de CSV ou XLSX."""
    if re.search(r"\.xls[xm]$", nome, re.I):
        try:
            import openpyxl
        except ImportError:
            raise RotaErro("Para ler .xlsx instale o openpyxl (pip install openpyxl) ou salve como CSV.")
        try:
            wb = openpyxl.load_workbook(io.BytesIO(dados), data_only=True, read_only=True)
            ws = wb.worksheets[0]
            return [["" if x is None else str(x) for x in row] for row in ws.iter_rows(values_only=True)]
        except Exception:  # noqa: BLE001
            raise RotaErro("Não consegui ler a planilha. Salve-a de novo como .xlsx ou CSV.")
    try:
        texto = dados.decode("utf-8-sig")
    except UnicodeDecodeError:
        texto = dados.decode("cp1252", errors="replace")
    primeira = texto.splitlines()[0] if texto.strip() else ""
    delim = max([";", ",", "\t"], key=primeira.count)
    return list(csv.reader(io.StringIO(texto), delimiter=delim))


def posicao_do_cabecalho(linhas):
    """Posição do cabeçalho que vale: o que vem depois da marca do modelo ou, sem ela, a primeira linha."""
    def vazia(l):
        return not any(txt(x) for x in l)
    marca = next((i for i, l in enumerate(linhas) if l and norm(l[0]).startswith(norm(MARCA))), -1)
    topo = marca + 1
    while marca >= 0 and topo < len(linhas) and vazia(linhas[topo]):
        topo += 1
    if marca >= 0 and all(vazia(l) for l in linhas[topo + 1:]):
        raise RotaErro(f'Não há linhas preenchidas abaixo de "{MARCA}". As linhas de exemplo não são importadas.')
    if len(linhas) - topo < 2:
        raise RotaErro("A planilha está vazia ou só tem o cabeçalho.")
    return topo


def csv_bytes(cabecalho, linhas):
    """CSV com BOM, ";" e aspas só quando preciso (abre direto no Excel)."""
    def campo(v):
        s = "" if v is None else str(v)
        return '"' + s.replace('"', '""') + '"' if re.search(r'[;"\r\n]', s) else s
    texto = "".join(";".join(campo(c) for c in l) + "\r\n" for l in [cabecalho, *linhas])
    return ("﻿" + texto).encode("utf-8")


def modelo_csv(cabecalho, exemplos):
    """Arquivo do modelo: exemplos, a marca e o cabeçalho a preencher."""
    return csv_bytes(["EXEMPLOS - só para consulta: o sistema NÃO importa estas linhas"],
                     [cabecalho, *exemplos, [], [f"{MARCA} - o sistema importa a partir daqui"], cabecalho])


def importar(app, linhas):
    """Grava as linhas lidas. Deve rodar dentro de uma transação."""
    banco = app.banco
    topo = posicao_do_cabecalho(linhas)
    cabecalho = linhas[topo]
    mapa = {}
    for i, cab in enumerate(cabecalho):
        n = norm(cab)
        for campo, nomes in ALIASES.items():
            if n in nomes and campo not in mapa:
                mapa[campo] = i
                break
    usadas = set(mapa.values())
    for i, cab in enumerate(cabecalho):
        if i in usadas or not txt(cab):
            continue
        n = norm(cab)
        for busca, campo in CONTEM:
            if campo == "motor" and ("motorista" in n or "motoriz" in n):
                continue
            if busca in n and campo not in mapa:
                mapa[campo] = i
                usadas.add(i)
                break
    reconhecidas = {txt(cabecalho[i]): campo.lstrip("_") for campo, i in mapa.items()}
    ignoradas = [txt(c) for i, c in enumerate(cabecalho) if i not in usadas and txt(c)]
    if "placa" not in mapa and "patrimonio" not in mapa:
        raise RotaErro("Não encontrei coluna de Placa nem de Patrimônio no cabeçalho. "
                       "Baixe o modelo de planilha para ver os nomes esperados.")
    ins = atu = com_chassi = com_renavam = 0
    erros, mantidas, avisos = [], [], []
    for n in range(topo + 1, len(linhas)):
        lin = linhas[n]
        if not any(txt(x) for x in lin):
            continue
        reg = {}
        for campo, i in mapa.items():
            valor = txt(lin[i]) if i < len(lin) else ""
            reg[campo] = valor[:-2] if re.fullmatch(r"\d+\.0", valor) else valor  # números vindos do Excel
        if reg.get("renavam", "").isdigit() and len(reg["renavam"]) < 11:
            reg["renavam"] = reg["renavam"].zfill(11)  # o Excel come o zero à esquerda
        com_chassi += bool(reg.get("chassi"))
        com_renavam += bool(reg.get("renavam"))
        if not reg.get("marca_modelo"):
            reg["marca_modelo"] = " ".join(x for x in (reg.get("_marca"), reg.get("_modelo")) if x)
        chave = calcular_chave(reg.get("placa"), reg.get("patrimonio"))
        if not chave:
            erros.append(f"Linha {n + 1}: sem placa e sem patrimônio.")
            continue
        campos = {k: reg[k] for k in CAD if reg.get(k)}
        existente = banco.um("SELECT * FROM veiculos WHERE chave=?", chave)
        aviso = posse_da_planilha(campos, existente)
        if aviso:
            avisos.append(f"Linha {n + 1}: {aviso}")
        if existente:
            if campos.get("secretaria") and troca_de_secretaria(existente["secretaria"], campos["secretaria"]):
                campos.pop("secretaria")
                mantidas.append(existente["chave"])
            banco.atualizar("veiculos", campos, existente["id"])
            atu += 1
        else:
            banco.inserir("veiculos", {"chave": chave, "criado_em": agora(), "origem": "importado", **campos})
            ins += 1
    return {"inseridos": ins, "atualizados": atu, "erros": erros[:30], "n_erros": len(erros),
            "com_chassi": com_chassi, "com_renavam": com_renavam, "reconhecidas": reconhecidas,
            "ignoradas": ignoradas, "secretaria_mantida": mantidas, "avisos": avisos[:30]}
