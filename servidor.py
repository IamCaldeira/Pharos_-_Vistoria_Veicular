"""Levantamento da Frota Municipal - Prefeitura de Caldeira de Minas.

Uso:        python servidor.py
Preparação: python servidor.py --preparar   (baixa os ícones e cria os certificados)

O código está no pacote sigfrota/. Este arquivo só dá a partida.
"""
from sigfrota.principal import principal

if __name__ == "__main__":
    principal()
