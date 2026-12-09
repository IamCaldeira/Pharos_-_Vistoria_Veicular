<p align="center">
  <img src="assets/readme/cabecalho.svg" alt="Pharos: o farol do patrimônio público" width="100%">
</p>

# Pharos

**Vigiar, registrar, comprovar.** Levantamento da Frota Municipal da Prefeitura de Caldeira de Minas.

Sistema para **automatizar a vistoria visual dos veículos e máquinas** da frota municipal da Prefeitura de Caldeira de Minas. O objetivo é tornar o levantamento mais **rápido**, **padronizado** e **organizado**: cada vistoria segue o mesmo roteiro, os dados e as fotos vão direto do celular para o notebook, e os relatórios saem prontos.

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-olho.svg" width="32" height="32" align="top" alt=""> Por que ele existe

A vistoria visual da frota envolve muitos veículos, muitas fotos e muita conferência de cadastro. Com o sistema:

- **Ganho de tempo:** o vistoriador segue um roteiro de fotos no celular, sem precisar anotar em papel nem renomear fotos depois. As fotos já ficam salvas por placa, com data, hora e GPS.
- **Padronização:** todos os veículos são fotografados nos mesmos ângulos (frente, traseira, laterais, placa, chassi, painel, interior, pneus, avarias e motor) e respondem às mesmas perguntas.
- **Organização:** um único banco de dados reúne o cadastro do patrimônio, as vistorias, as fotos e os relatórios. Nada se perde entre pastas, planilhas e mensagens.
- **Acompanhamento em tempo real:** o painel mostra o que já foi feito, o que falta e as divergências (não localizados, veículos fora da lista, avarias, itens de segurança ausentes...).
- **Relatórios prontos e verificáveis:** o PDF de cada veículo é gerado ao concluir a vistoria, e todos os relatórios têm número de controle e código de autenticidade.
- **Funciona no pátio:** o notebook faz o papel de servidor (sem internet) e o celular continua vistoriando mesmo fora do alcance do hotspot, enviando tudo quando a conexão volta.

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-rota.svg" width="32" height="32" align="top" alt=""> Como funciona

<img src="assets/readme/fluxo.svg" alt="Pareie o celular, vistorie no pátio, confira e emita o relatório" width="100%">

```
  Aplicativo (celular)  ──Wi-Fi do hotspot──▶  Notebook (servidor.py)
    fotos, GPS, dados        HTTPS :8444         banco SQLite, fotos, PDFs
                                                 painel em http://localhost:8000
```

O servidor local, feito em Python, cria duas autoridades certificadoras: uma para o navegador (porta 8443) e outra exclusiva do aplicativo (porta 8444). O aplicativo só confia na impressão digital do certificado lida no QR Code de pareamento, então não é preciso instalar certificado no celular. Não é preciso internet durante o uso (só o fundo do mapa depende dela).

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-estrela.svg" width="32" height="32" align="top" alt=""> Recursos

<img src="assets/readme/recursos.svg" alt="Recursos do Pharos, detalhados na tabela abaixo" width="100%">

<details>
<summary>Ver todas as funções do painel e do aplicativo</summary>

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

</details>

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-instalar.svg" width="32" height="32" align="top" alt=""> Instalação

- Notebook com Windows e **Python 3** instalado (marque *Add Python to PATH* na instalação).
- Celular Android com o aplicativo de vistoria.
- Internet na instalação. No uso diário, só o fundo do mapa precisa dela.

Depois, uma única vez e com internet:

Dois cliques em **`instalar.bat`**. Ele instala as bibliotecas (PDF, QR Code, certificado, Excel e fotos HEIC), baixa os ícones (Font Awesome) e cria o certificado local.

Se o download dos ícones falhar, conecte o notebook à internet e rode `python servidor.py --preparar`.

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-calendario.svg" width="32" height="32" align="top" alt=""> Uso diário

1. Ligue o **Hotspot móvel** do Windows e conecte o celular a ele.
2. Dois cliques em **`iniciar.bat`**. A janela do servidor mostra a marca do Pharos animada e o painel abre sozinho (`http://localhost:8000`).
   Para abrir sem a animação, defina a variável `PHAROS_SEM_ANIMACAO=1`; para não abrir o navegador, `PHAROS_SEM_NAVEGADOR=1`.
3. **Primeiro uso:** crie o usuário **administrador** (nome, matrícula e senha).
4. Em **Usuários**, o administrador cria os vistoriadores (matrícula + senha inicial). Cada um pode trocar a própria senha em **Alterar senha**.

### <img src="assets/readme/icone-celular.svg" width="26" height="26" align="top" alt=""> Aplicativo no celular (uma vez por aparelho)

1. Instale o aplicativo de vistoria no Android.
2. No painel, o quadro **Conectar o aplicativo** mostra o QR Code de pareamento. No aplicativo, escolha *Conectar ao servidor* e leia o QR Code.
3. Entre com matrícula e senha. O aplicativo baixa a lista de veículos e passa a funcionar offline.
4. Se o IP do notebook mudar, leia o QR Code de novo.
5. Ao voltar ao alcance do notebook, as vistorias são enviadas com as fotos e o PDF é gerado.

### <img src="assets/readme/icone-perfis.svg" width="26" height="26" align="top" alt=""> Perfis

- **Administrador:** tudo (importar, editar, excluir, zerar banco, usuários, secretarias, auditoria).
- **Vistoriador:** vistoria no aplicativo, consulta no painel e relatórios.
- **Gestor da Secretaria:** vê, confere e emite relatórios só da sua secretaria.
- **Consulta:** relatórios.
- 5 senhas erradas seguidas bloqueiam a matrícula por 5 minutos.

### <img src="assets/readme/icone-relatorio.svg" width="26" height="26" align="top" alt=""> Relatórios

- Botão **Relatórios** no painel: geral da frota, por secretaria e pendências (todas ou por secretaria, com campo de ciência do chefe do setor).
- O relatório de cada veículo é gerado ao concluir a vistoria.
- Todo PDF tem **número de controle** e **código de autenticidade** no rodapé (sem QR Code). A verificação é feita em `/verificar` ou no painel (*Relatórios › Verificar*), digitando os dois.

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-pasta.svg" width="32" height="32" align="top" alt=""> Onde ficam os arquivos (pasta `dados`)

| Pasta | Conteúdo |
|---|---|
| `dados\fotos\PLACA\` | fotos de cada veículo |
| `dados\relatorios\` | relatórios em PDF |
| `dados\frota.db` | banco de dados (inclui usuários e números de controle) |
| `dados\certificado\` | certificados (**não** compartilhe `ca-chave.pem` nem `chave.pem`) |
| `dados\backups\` | cópias do banco feitas pelo botão *Zerar banco* |
| `dados\excluidos\` | fotos excluídas (e fotos e PDFs guardados ao zerar o banco) |

> **Faça backup copiando a pasta `dados` todos os dias.**

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-ajustes.svg" width="32" height="32" align="top" alt=""> Personalizar o cabeçalho do PDF

Edite a lista `CABECALHO` em `pharos/relatorio/base.py`. O brasão é `web\brasao.png`.

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-atualizar.svg" width="32" height="32" align="top" alt=""> Atualizando de uma versão antiga

Esta versão usa um banco novo: comece com a pasta `dados` vazia (guarde a antiga se precisar consultar).

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-camadas.svg" width="32" height="32" align="top" alt=""> Estrutura do projeto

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
├── web/                 painel.html, painel-extra.js, comum.js, estilo.css, fa/, brasao.png, pharos.svg e pharos-negativo.svg (logo)
├── testes/              python -m unittest discover -s testes -t .
├── assets/readme/       imagens deste README
├── docs/superpowers/specs/  o desenho aprovado
├── instalar.bat, iniciar.bat, LEIA-ME.txt
└── dados/               criada no primeiro uso (banco, fotos, relatórios, certificados)
```

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-codigo.svg" width="32" height="32" align="top" alt=""> Tecnologias

- **Python** (biblioteca padrão: `http.server`, `sqlite3`), **reportlab** (PDF), **Pillow** (miniaturas), **segno** (QR Code), **cryptography** (certificado local), **openpyxl** (Excel), **pillow-heif** (fotos HEIC).
- **HTML, CSS e JavaScript** puros no painel, sem frameworks. O aplicativo Android (Flutter) é um projeto à parte.
- Mapa com fundo do **OpenStreetMap**.

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/icone-creditos.svg" width="32" height="32" align="top" alt=""> Créditos

- [Font Awesome Free](https://fontawesome.com/license/free): ícones do painel sob CC BY 4.0, fontes sob SIL OFL 1.1 e código sob MIT.
- Mapa: © colaboradores do [OpenStreetMap](https://www.openstreetmap.org/copyright).
