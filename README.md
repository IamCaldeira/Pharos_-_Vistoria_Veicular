<p align="center"><img src="web/pharos-animada.svg" alt="Pharos: o farol do patrimônio público" width="560"></p>
<p align="center"><em>Vigiar, registrar, comprovar.</em></p>

# Pharos — Levantamento da Frota Municipal de Caldeira de Minas

Sistema para **automatizar a vistoria visual dos veículos e máquinas** da frota municipal da Prefeitura de Caldeira de Minas. O objetivo é tornar o levantamento mais **rápido**, **padronizado** e **organizado**: cada vistoria segue o mesmo roteiro, os dados e as fotos vão direto do celular para o notebook, e os relatórios saem prontos.

## Por que ele existe

A vistoria visual da frota envolve muitos veículos, muitas fotos e muita conferência de cadastro. Com o sistema:

- **Ganho de tempo:** o vistoriador segue um roteiro de fotos no celular, sem precisar anotar em papel nem renomear fotos depois. As fotos já ficam salvas por placa, com data, hora e GPS.
- **Padronização:** todos os veículos são fotografados nos mesmos ângulos (frente, traseira, laterais, placa, chassi, painel, interior, pneus, avarias e motor) e respondem às mesmas perguntas.
- **Organização:** um único banco de dados reúne o cadastro do patrimônio, as vistorias, as fotos e os relatórios. Nada se perde entre pastas, planilhas e mensagens.
- **Acompanhamento em tempo real:** o painel mostra o que já foi feito, o que falta e as divergências (não localizados, veículos fora da lista, avarias, itens de segurança ausentes...).
- **Relatórios prontos e verificáveis:** o PDF de cada veículo é gerado ao concluir a vistoria, e todos os relatórios têm número de controle e código de autenticidade.
- **Funciona no pátio:** o notebook faz o papel de servidor (sem internet) e o celular continua vistoriando mesmo fora do alcance do hotspot, enviando tudo quando a conexão volta.

## Principais funções

| Painel (notebook) | Aplicativo de vistoria (Android) |
|---|---|
| Importa a planilha do patrimônio (CSV ou Excel) | Lista de veículos e máquinas, funciona offline |
| Cartões, progresso geral e andamento por secretaria | Tipo de vistoria, hodômetro/horímetro com validação |
| Conferência: aprova ou devolve a vistoria | Roteiros por tipo de bem (veículo, máquina, implemento) |
| Providências (pendência grave, placa patrimonial nova) | Posse: própria, cedida ou cedida a terceiros |
| Histórico e comparativo entre vistorias | Fotos com data, hora e GPS |
| Envios do app e decisão de conflitos | Assinaturas do vistoriador e do responsável |
| Relatórios PDF (sem QR Code) e verificação por número e código | Pareamento pelo QR Code do painel |
| Secretarias e transferência com termo | |
| Auditoria, usuários e perfis (admin, vistoriador, gestor da secretaria, consulta) | |

## Como funciona

```
  Aplicativo (celular)  ──Wi-Fi do hotspot──▶  Notebook (servidor.py)
    fotos, GPS, dados        HTTPS :8444         banco SQLite, fotos, PDFs
                                                 painel em http://localhost:8000
```

O servidor local, feito em Python, cria duas autoridades certificadoras: uma para o navegador (porta 8443) e outra exclusiva do aplicativo (porta 8444). O aplicativo só confia na impressão digital do certificado lida no QR Code de pareamento, então não é preciso instalar certificado no celular. Não é preciso internet durante o uso (só o fundo do mapa depende dela).

## Requisitos

- Notebook com Windows e **Python 3** instalado (marque *Add Python to PATH* na instalação).
- Celular Android com o aplicativo de vistoria.
- Internet na instalação. No uso diário, só o fundo do mapa precisa dela.

## Instalação (uma única vez, com internet)

Dois cliques em **`instalar.bat`**. Ele instala as bibliotecas (PDF, QR Code, certificado, Excel e fotos HEIC), baixa os ícones (Font Awesome) e cria o certificado local.

Se o download dos ícones falhar, conecte o notebook à internet e rode `python servidor.py --preparar`.

## Uso diário

1. Ligue o **Hotspot móvel** do Windows e conecte o celular a ele.
2. Dois cliques em **`iniciar.bat`**. A janela do servidor mostra a marca do Pharos animada e o painel abre sozinho (`http://localhost:8000`).
   Para abrir sem a animação, defina a variável `PHAROS_SEM_ANIMACAO=1`; para não abrir o navegador, `PHAROS_SEM_NAVEGADOR=1`.
3. **Primeiro uso:** crie o usuário **administrador** (nome, matrícula e senha).
4. Em **Usuários**, o administrador cria os vistoriadores (matrícula + senha inicial). Cada um pode trocar a própria senha em **Alterar senha**.

### Aplicativo no celular (uma vez por aparelho)

1. Instale o aplicativo de vistoria no Android.
2. No painel, o quadro **Conectar o aplicativo** mostra o QR Code de pareamento. No aplicativo, escolha *Conectar ao servidor* e leia o QR Code.
3. Entre com matrícula e senha. O aplicativo baixa a lista de veículos e passa a funcionar offline.
4. Se o IP do notebook mudar, leia o QR Code de novo.
5. Ao voltar ao alcance do notebook, as vistorias são enviadas com as fotos e o PDF é gerado.

### Perfis

- **Administrador:** tudo (importar, editar, excluir, zerar banco, usuários, secretarias, auditoria).
- **Vistoriador:** vistoria no aplicativo, consulta no painel e relatórios.
- **Gestor da Secretaria:** vê, confere e emite relatórios só da sua secretaria.
- **Consulta:** relatórios.
- 5 senhas erradas seguidas bloqueiam a matrícula por 5 minutos.

### Relatórios

- Botão **Relatórios** no painel: geral da frota, por secretaria e pendências (todas ou por secretaria, com campo de ciência do chefe do setor).
- O relatório de cada veículo é gerado ao concluir a vistoria.
- Todo PDF tem **número de controle** e **código de autenticidade** no rodapé (sem QR Code). A verificação é feita em `/verificar` ou no painel (*Relatórios › Verificar*), digitando os dois.

## Onde ficam os arquivos (pasta `dados`)

| Pasta | Conteúdo |
|---|---|
| `dados\fotos\PLACA\` | fotos de cada veículo |
| `dados\relatorios\` | relatórios em PDF |
| `dados\frota.db` | banco de dados (inclui usuários e números de controle) |
| `dados\certificado\` | certificados (**não** compartilhe `ca-chave.pem` nem `chave.pem`) |
| `dados\backups\` | cópias do banco feitas pelo botão *Zerar banco* |
| `dados\excluidos\` | fotos excluídas (e fotos e PDFs guardados ao zerar o banco) |

> **Faça backup copiando a pasta `dados` todos os dias.**

## Personalizar o cabeçalho do PDF

Edite a lista `CABECALHO` em `pharos/relatorio/base.py`. O brasão é `web\brasao.png`.

## Atualizando de uma versão antiga

Esta versão usa um banco novo: comece com a pasta `dados` vazia (guarde a antiga se precisar consultar).

## Estrutura do projeto

```
sistema_vistorias/
├── servidor.py          ponto de entrada (só chama pharos.principal)
├── pharos/              pacote do servidor
│   ├── principal.py     inicialização: ícones, certificados, HTTP, HTTPS e HTTPS do app
│   ├── abertura.py      marca do Pharos animada na janela do servidor
│   ├── pedido.py        servidor HTTP, rotas e permissões por pedido
│   ├── db.py            banco SQLite e gatilhos
│   ├── definicoes.py    etapas, tipos de vistoria e campos
│   ├── sync.py          recebimento das vistorias do aplicativo
│   ├── rotas/           uma rota por assunto (app, veículos, vistorias, relatórios...)
│   └── relatorio/       PDFs: veículo, comparativo, consolidados, controle
├── web/                 painel.html, painel-extra.js, comum.js, estilo.css, fa/, brasao.png, pharos.svg (logo) e pharos-animada.svg (README)
├── testes/              python -m unittest discover -s testes -t .
├── docs/superpowers/specs/  o desenho aprovado
├── instalar.bat, iniciar.bat, LEIA-ME.txt
└── dados/               criada no primeiro uso (banco, fotos, relatórios, certificados)
```

## Tecnologias

- **Python** (biblioteca padrão: `http.server`, `sqlite3`), **reportlab** (PDF), **Pillow** (miniaturas), **segno** (QR Code), **cryptography** (certificado local), **openpyxl** (Excel), **pillow-heif** (fotos HEIC).
- **HTML, CSS e JavaScript** puros no painel, sem frameworks. O aplicativo Android (Flutter) é um projeto à parte.
- Mapa com fundo do **OpenStreetMap**.
