<p align="center">
  <img src="assets/readme/cabecalho.svg" alt="Pharos: o farol do patrimônio público. Vigiar, registrar, comprovar." width="100%">
</p>

# Pharos

**Vigiar, registrar, comprovar.** Levantamento da Frota Municipal da Prefeitura de Caldeira de Minas.

Sistema para **automatizar a vistoria visual dos veículos e máquinas** da frota municipal da Prefeitura de Caldeira de Minas. O objetivo é tornar o levantamento mais **rápido**, **padronizado** e **organizado**: cada vistoria segue o mesmo roteiro, os dados e as fotos vão direto do celular para o notebook, e os relatórios saem prontos.

![Painel do Pharos com os cartões de andamento, o progresso por secretaria e o QR Code para conectar o aplicativo](assets/capturas/02-painel.png)

> As capturas usam dados fictícios, criados só para demonstração: placas, patrimônios e pessoas não existem. As fotos são de um Fiat Cronos real, publicadas no Wikimedia Commons, com a placa verdadeira coberta por uma placa fictícia (veja os [créditos](#créditos-das-fotos)).

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/secao-01.svg" height="34" align="top" alt="01"> Por que ele existe

A vistoria visual da frota envolve muitos veículos, muitas fotos e muita conferência de cadastro. Com o sistema:

- **Ganho de tempo:** o vistoriador segue um roteiro de fotos no celular, sem precisar anotar em papel nem renomear fotos depois. As fotos já ficam salvas por placa, com data, hora e GPS.
- **Padronização:** todos os veículos são fotografados nos mesmos ângulos (frente, traseira, laterais, placa, chassi, painel, interior, pneus, avarias e motor) e respondem às mesmas perguntas.
- **Organização:** um único banco de dados reúne o cadastro do patrimônio, as vistorias, as fotos e os relatórios. Nada se perde entre pastas, planilhas e mensagens.
- **Acompanhamento em tempo real:** o painel mostra o que já foi feito, o que falta e as divergências (não localizados, veículos fora da lista, avarias, itens de segurança ausentes...).
- **Relatórios prontos e verificáveis:** o PDF de cada veículo é gerado ao concluir a vistoria, e todos os relatórios têm número de controle e código de autenticidade.
- **Funciona no pátio:** o notebook faz o papel de servidor (sem internet) e o celular continua vistoriando mesmo fora do alcance do hotspot, enviando tudo quando a conexão volta.

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/secao-02.svg" height="34" align="top" alt="02"> Como funciona

<img src="assets/readme/rota.svg" alt="Rota da vistoria: pareie o celular, vistorie no pátio, confira e emita o relatório" width="100%">

```
  Aplicativo (celular)  ──Wi-Fi do hotspot──▶  Notebook (servidor.py)
    fotos, GPS, dados        HTTPS :8444         banco SQLite, fotos, PDFs
                                                 painel em http://localhost:8000
```

O servidor local, feito em Python, cria duas autoridades certificadoras: uma para o navegador (porta 8443) e outra exclusiva do aplicativo (porta 8444). O aplicativo só confia na impressão digital do certificado lida no QR Code de pareamento, então não é preciso instalar certificado no celular. Não é preciso internet durante o uso (só o fundo do mapa depende dela).

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/secao-03.svg" height="34" align="top" alt="03"> Recursos

<img src="assets/readme/legenda.svg" alt="Legenda: recursos do Pharos, detalhados na tabela abaixo" width="100%">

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

## <img src="assets/readme/secao-04.svg" height="34" align="top" alt="04"> Telas do sistema

### Entrada

Cada pessoa entra com a matrícula e a senha. No primeiro uso, a mesma tela cria o administrador.

![Tela de entrada com a logo do Pharos, o brasão e os campos de matrícula e senha](assets/capturas/01-login.png)

### Ficha do veículo

Fotos de cada etapa do roteiro, com hora e GPS, seguidas da conferência, das providências, das assinaturas e do histórico.

![Ficha de um Fiat Cronos com as dez fotos do roteiro, abaixo da barra do topo](assets/capturas/03-veiculo.jpg)

### Painel completo

Cartões de andamento, progresso por secretaria, pendências e, no fim, a lista de veículos e máquinas com busca, filtro por secretaria, importação da planilha e relatórios.

![Página inteira do painel, da barra do topo até a lista de veículos com status, situação, etapas, vistoriador e PDF](assets/capturas/05-lista.png)

### Relatório em PDF

Dados do cadastro e da vistoria, conferência e registro fotográfico, com número de controle e código de autenticidade no rodapé.

![Páginas 1 e 2 do relatório fotográfico de um veículo](assets/capturas/04-relatorio.jpg)

### Verificação do relatório

Qualquer pessoa confere em `/verificar` se o PDF é autêntico, digitando o número e o código.

![Página de verificação confirmando um relatório autêntico](assets/capturas/06-verificacao.png)

### Aplicativo no celular

O vistoriador faz a vistoria no aplicativo Android, que funciona sem internet. Ele traz a lista de veículos, guia o roteiro de fotos com hora e GPS, pede as assinaturas na tela e guarda tudo no celular. Ao voltar ao alcance do notebook, envia as vistorias. Sem Wi-Fi, gera um arquivo que o administrador importa no painel.

<table>
  <tr>
    <td align="center" width="33%"><img src="assets/capturas/app/01-entrada.png" width="230" alt="Tela de entrada do aplicativo com a logo do Pharos, o brasão e os campos de matrícula e senha"><br><sub><b>Entrada</b> com matrícula e senha</sub></td>
    <td align="center" width="33%"><img src="assets/capturas/app/02-lista.png" width="230" alt="Lista de veículos pendentes com busca e filtros"><br><sub><b>Lista</b> com busca e filtros</sub></td>
    <td align="center" width="33%"><img src="assets/capturas/app/03-menu.png" width="230" alt="Menu lateral com a logo do Pharos, os módulos e o envio das vistorias"><br><sub><b>Menu</b> com os módulos liberados</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="assets/capturas/app/04-dados.png" width="230" alt="Dados de um Fiat Cronos: patrimônio, placa, tipo de vistoria, situação aparente e categoria"><br><sub><b>Dados do veículo</b> e situação</sub></td>
    <td align="center"><img src="assets/capturas/app/05-foto.png" width="230" alt="Etapa Pneus com a foto do pneu e a legenda"><br><sub><b>Roteiro de fotos</b>, com legenda</sub></td>
    <td align="center"><img src="assets/capturas/app/06-revisao.png" width="230" alt="Revisão da vistoria com o resumo dos dados e as fotos de cada etapa"><br><sub><b>Revisão</b> antes de concluir</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="assets/capturas/app/07-assinatura.png" width="230" alt="Assinatura do vistoriador feita com o dedo na tela"><br><sub><b>Assinatura</b> com o dedo</sub></td>
    <td align="center"><img src="assets/capturas/app/08-progresso.png" width="230" alt="Progresso do levantamento: percentual, vistorias do dia e andamento por secretaria"><br><sub><b>Progresso</b> por secretaria</sub></td>
    <td align="center"><img src="assets/capturas/app/09-envio.png" width="230" alt="Envio das vistorias ao computador ou exportação de arquivo sem Wi-Fi"><br><sub><b>Envio</b> pela rede ou por arquivo</sub></td>
  </tr>
</table>

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/secao-05.svg" height="34" align="top" alt="05"> Instalação

- Notebook com Windows e **Python 3** instalado (marque *Add Python to PATH* na instalação).
- Celular Android com o aplicativo de vistoria.
- Internet na instalação. No uso diário, só o fundo do mapa precisa dela.

Depois, uma única vez e com internet:

Dois cliques em **`instalar.bat`**. Ele instala as bibliotecas (PDF, QR Code, certificado, Excel e fotos HEIC), baixa os ícones (Font Awesome) e cria o certificado local.

Se o download dos ícones falhar, conecte o notebook à internet e rode `python servidor.py --preparar`.

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/secao-06.svg" height="34" align="top" alt="06"> Uso diário

1. Ligue o **Hotspot móvel** do Windows e conecte o celular a ele.
2. Dois cliques em **`iniciar.bat`**. A janela do servidor mostra a marca do Pharos animada e o painel abre sozinho (`http://localhost:8000`).
   Para abrir sem a animação, defina a variável `PHAROS_SEM_ANIMACAO=1`; para não abrir o navegador, `PHAROS_SEM_NAVEGADOR=1`.
3. **Primeiro uso:** crie o usuário **administrador** (nome, matrícula e senha).
4. Em **Usuários**, o administrador cria os vistoriadores (matrícula + senha inicial). Cada um pode trocar a própria senha em **Alterar senha**.

### Aplicativo no celular (uma vez por aparelho)

1. Instale o aplicativo **Pharos** no Android. O APK é gerado a partir da pasta `app/` (veja o [LEIA-ME do aplicativo](app/README.md)).
2. No painel, o quadro **Conectar o aplicativo** mostra o QR Code de pareamento. Na primeira abertura, o aplicativo pede para ler esse QR Code.
3. Entre com matrícula e senha. O aplicativo baixa a lista de veículos e passa a funcionar offline.
4. Se o IP do notebook mudar, leia o QR Code de novo.
5. Ao voltar ao alcance do notebook, as vistorias são enviadas com as fotos e o PDF é gerado.
6. Sem Wi-Fi, use **Exportar arquivo** no aplicativo, copie o arquivo `.pharos` para o notebook e importe em **Envios do app**, no painel.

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

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/secao-07.svg" height="34" align="top" alt="07"> Onde ficam os arquivos (pasta `dados`)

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

## <img src="assets/readme/secao-08.svg" height="34" align="top" alt="08"> Personalizar o cabeçalho do PDF

Edite a lista `CABECALHO` em `pharos/relatorio/base.py`. O brasão é `web\brasao.png`.

Caldeira de Minas é uma cidade fictícia, usada para demonstração. O brasão dela, também fictício, fica em `marca/` (SVG, PNG e o gerador `gerar-brasoes.mjs`). Para usar o de outro órgão, troque `web\brasao.png` e os textos de `CABECALHO`.

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/secao-09.svg" height="34" align="top" alt="09"> Atualizando de uma versão antiga

Esta versão usa um banco novo: comece com a pasta `dados` vazia (guarde a antiga se precisar consultar).

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/secao-10.svg" height="34" align="top" alt="10"> Estrutura do projeto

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
├── marca/               brasão fictício de Caldeira de Minas (SVG, PNG e gerador)
├── app/                 aplicativo Android (Flutter): lib/, test/ e tool/ (capturas do README)
├── testes/              python -m unittest discover -s testes -t .
├── assets/readme/       imagens deste README
├── assets/capturas/     capturas de tela com dados fictícios (app/: as do aplicativo)
├── docs/superpowers/specs/  o desenho aprovado
├── instalar.bat, iniciar.bat, LEIA-ME.txt
└── dados/               criada no primeiro uso (banco, fotos, relatórios, certificados)
```

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/secao-11.svg" height="34" align="top" alt="11"> Tecnologias

- **Python** (biblioteca padrão: `http.server`, `sqlite3`), **reportlab** (PDF), **Pillow** (miniaturas), **segno** (QR Code), **cryptography** (certificado local), **openpyxl** (Excel), **pillow-heif** (fotos HEIC).
- **HTML, CSS e JavaScript** puros no painel, sem frameworks.
- **Flutter (Dart)** no aplicativo Android, com **SQLite** no celular, câmera, GPS e leitura de QR Code. A conexão com o notebook só confia no certificado lido no pareamento.
- Mapa com fundo do **OpenStreetMap**.

<img src="assets/readme/divisor.svg" alt="" width="100%">

## <img src="assets/readme/secao-12.svg" height="34" align="top" alt="12"> Créditos

- [Font Awesome Free](https://fontawesome.com/license/free): ícones do painel sob CC BY 4.0, fontes sob SIL OFL 1.1 e código sob MIT.
- Mapa: © colaboradores do [OpenStreetMap](https://www.openstreetmap.org/copyright).

### Créditos das fotos

As fotos do veículo nas capturas de tela são do Wikimedia Commons, todas de **Just a Man**, sob a licença [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Alterações: a placa verdadeira foi coberta por uma placa fictícia, as imagens foram reduzidas e recortadas (placa e painel), a lateral direita é a lateral esquerda espelhada e o sistema aplicou a marca d'água.

- [2022 Fiat Cronos 1.3 Drive GSE (front view)](https://commons.wikimedia.org/wiki/File:2022_Fiat_Cronos_1.3_Drive_GSE_(front_view).jpg) (frente), de Just a Man, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0)
- [2022 Fiat Cronos 1.3 Drive GSE (rear view)](https://commons.wikimedia.org/wiki/File:2022_Fiat_Cronos_1.3_Drive_GSE_(rear_view).jpg) (traseira e placa), de Just a Man, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0)
- [2022 Fiat Cronos 1.3 Drive GSE (side view)](https://commons.wikimedia.org/wiki/File:2022_Fiat_Cronos_1.3_Drive_GSE_(side_view).jpg) (laterais), de Just a Man, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0)
- [2024 Fiat Cronos 1.3 GSE S-Design (driver door)](https://commons.wikimedia.org/wiki/File:2024_Fiat_Cronos_1.3_GSE_S-Design_(driver_door).jpg) (chassi), de Just a Man, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0)
- [2024 Fiat Cronos Precision interior](https://commons.wikimedia.org/wiki/File:2024_Fiat_Cronos_Precision_interior.jpg) (painel), de Just a Man, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0)
- [2025 Fiat Cronos interior](https://commons.wikimedia.org/wiki/File:2025_Fiat_Cronos_interior.jpg) (interior), de Just a Man, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0)
- [Fate Sentiva Sport 185-65 R15 on a Fiat Cronos](https://commons.wikimedia.org/wiki/File:Fate_Sentiva_Sport_185-65_R15_on_a_Fiat_Cronos.jpg) (pneus), de Just a Man, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0)
- [2025 Fiat Cronos 1.3 Firefly engine](https://commons.wikimedia.org/wiki/File:2025_Fiat_Cronos_1.3_Firefly_engine.jpg) (motor), de Just a Man, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0)
