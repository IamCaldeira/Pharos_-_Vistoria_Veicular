"""PDFs do sistema (reportlab). Nenhum deles traz QR Code: a conferência é por número e código."""
from datetime import datetime
from pathlib import Path

from ..arquivos import caminho_original, original_da_pasta, pasta_fotos, pdf_path
from ..assinaturas import assinaturas_de
from ..implementos import etapas_de
from ..regras import achar, fotos_do_veiculo, veiculo_dict, veiculo_dict_de
from ..util import norm, txt
from . import controle
from .comparativo import gerar_comparativo
from .consolidados import gerar_pendencias, gerar_relatorio_geral, gerar_relatorio_secretaria
from .veiculo import gerar_relatorio_veiculo


def _nome_url(app, caminho, ctrl):
    return {"url": f"/relatorios/{Path(caminho).name}", "numero": ctrl["numero"], "codigo": ctrl["codigo"]}


def _fotos_originais(fotos, pasta):
    """No PDF vai a foto limpa: a legenda já traz data, hora e GPS."""
    return [{**f, "arquivo": str(original_da_pasta(pasta, f["arquivo"]))} for f in fotos]


def gerar_pdf_veiculo(app, vid, usuario):
    v = achar(app, vid)
    dados = veiculo_dict(app, v)
    pasta = pasta_fotos(app, v["chave"])
    fotos = _fotos_originais(fotos_do_veiculo(app, vid), pasta)
    provs = app.banco.todos("SELECT * FROM providencias WHERE veiculo_ident=? ORDER BY id", v["ident"])
    assin = assinaturas_de(v, fotos_do_veiculo(app, vid), pasta)
    destino = pdf_path(app, v["chave"])
    controle.emitir(app, "Relatório fotográfico", v["chave"], usuario, destino, lambda ctrl:
                    gerar_relatorio_veiculo(dados, fotos, etapas_de(dados), pasta, destino, ctrl, assin, provs))
    return destino


def gerar_pdf_historico(app, h, usuario):
    """Reemite o relatório de uma vistoria guardada, com as fotos daquela época."""
    dados = veiculo_dict_de(h["veiculo"], h["fotos"])
    fotos = _fotos_originais(h["fotos"], h["pasta_fotos"])
    provs = app.banco.todos("SELECT * FROM providencias WHERE veiculo_ident=? ORDER BY id", h["veiculo_ident"])
    assin = assinaturas_de(h["veiculo"], h["fotos"], h["pasta_fotos"])
    destino = app.rel_dir / f"{dados['chave']}_vistoria_{h['id']}.pdf"
    ctrl = controle.emitir(app, "Relatório de vistoria anterior", dados["chave"], usuario, destino, lambda c:
                           gerar_relatorio_veiculo(dados, fotos, etapas_de(dados), h["pasta_fotos"], destino,
                                                   c, assin, provs))
    return _nome_url(app, destino, ctrl)


def _lado_historico(h):
    return {"v": veiculo_dict_de(h["veiculo"], h["fotos"]), "fotos": _fotos_originais(h["fotos"], h["pasta_fotos"]),
            "pasta": h["pasta_fotos"]}


def _lado_atual(app, v):
    fotos = fotos_do_veiculo(app, v["id"])
    pasta = pasta_fotos(app, v["chave"])
    return {"v": veiculo_dict_de(v, fotos), "fotos": _fotos_originais(fotos, pasta), "pasta": pasta}


def relatorio_comparativo(app, anterior, atual, v, usuario):
    """Antes e depois. "atual" é outra vistoria guardada ou, sem ela, a do veículo hoje."""
    lado_atual = _lado_historico(atual) if atual else _lado_atual(app, v)
    lado_antes = _lado_historico(anterior)
    ref = f"{v['chave']} (vistoria {anterior['id']} × {atual['id'] if atual else 'atual'})"
    nome = f"{v['chave']}_comparativo_{anterior['id']}_{atual['id'] if atual else 'atual'}.pdf"
    destino = app.rel_dir / nome
    ctrl = controle.emitir(app, "Comparativo de vistorias", ref, usuario, destino,
                           lambda c: gerar_comparativo(lado_antes, lado_atual, destino, c, usuario))
    return _nome_url(app, destino, ctrl)


def relatorio_consolidado(app, tipo, usuario, secretaria="", veiculos=None, resumo=None):
    """tipo: geral | secretaria | pendencias. Quem chama já recortou a lista pela secretaria permitida."""
    from ..erros import RotaErro
    from ..regras import nome_secretaria
    ts = datetime.now().strftime("%Y%m%d_%H%M")
    if tipo == "geral":
        nome, rotulo, ref = f"CONSOLIDADO_{ts}.pdf", "Relatório consolidado da frota", "geral"
    elif tipo == "secretaria":
        veiculos = [v for v in veiculos if nome_secretaria(v) == secretaria]
        if not veiculos:
            raise RotaErro("Escolha uma secretaria com veículos cadastrados.")
        nome = f"SECRETARIA_{(norm(secretaria) or 'sem')[:30]}_{ts}.pdf"
        rotulo, ref = "Relatório da frota por secretaria", secretaria
    else:
        grupos = {}
        for v in veiculos:
            if v["status"] != "concluido" and (not secretaria or nome_secretaria(v) == secretaria):
                grupos.setdefault(nome_secretaria(v), []).append(v)
        if not grupos:
            raise RotaErro("Não há veículos pendentes" + (" nessa secretaria." if secretaria else "."))
        nome = f"PENDENCIAS_{(norm(secretaria) or 'todas')[:30]}_{ts}.pdf"
        rotulo, ref = "Pendências de vistoria", secretaria or "todas as secretarias"
    destino = app.rel_dir / nome

    def gerar(c):
        if tipo == "geral":
            gerar_relatorio_geral(resumo, veiculos, usuario, destino, c)
        elif tipo == "secretaria":
            gerar_relatorio_secretaria(secretaria, veiculos, usuario, destino, c)
        else:
            gerar_pendencias(sorted(grupos.items()), usuario, destino, c)
    ctrl = controle.emitir(app, rotulo, ref, usuario, destino, gerar)
    return _nome_url(app, destino, ctrl)


def instalar(app):
    """Liga o gerador de PDF do veículo ao contexto."""
    app.gerar_pdf_veiculo = lambda vid, usuario: gerar_pdf_veiculo(app, vid, usuario)
