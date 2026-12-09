# Servidor Python compatível com o aplicativo Android (somente vistoria veicular)

## Intenção
O aplicativo Flutter (projeto à parte) vai substituir a página web do celular (PWA), cujo modo offline
funcionava mal. Este servidor Python precisa atender o APK (pareamento por QR Code, importação da lista de
veículos, envio de vistorias com fotos, relatórios) e trazer para o painel os recursos de vistoria do APK,
mantendo a identidade visual atual do painel (pode emprestar detalhes de estilo do APK; nada de logo do outro projeto).

## Objetivos
- API `/api/app/*` equivalente à do servidor Node, para o APK funcionar sem alterações:
  `login`, `dados`, `vistorias` (+ `finalizar`, fotos), `relatorios`, `envios`, `revisoes`, pareamento.
- Recursos: tipos de vistoria (periódica, entrega, devolução, cessão, sinistro) e hodômetro validado/"suspeito";
  roteiros por tipo de bem (máquinas, implementos agrícolas com peças, carroceria, posse/cessão);
  assinaturas do vistoriador e do responsável com código de integridade; conferência (aprovar/devolver);
  pendência grave vira providência; histórico e comparativo; auditoria (admin); secretarias e transferência.
- Painel em HTML/CSS/JS puros com as telas novas.

## Não-objetivos
Oficina, ordens de serviço, motoristas (cadastro), CRLV, notificações, React/Flutter neste repositório.
Módulos informados ao app: apenas `vistoria` e `relatorios`.

## Anti-objetivos
Usar ou gerar logo do outro projeto. QR Code nos relatórios PDF (retirar; manter número de controle e
código de autenticidade em texto). Quebrar a compatibilidade com o APK.

## Restrições
Python stdlib `http.server` + SQLite + reportlab/pillow/cryptography já usados; funcionar offline após instalar.
Banco atual pode ser descartado (sem migração). Commits sem co-authored, em etapas.

## Abordagens consideradas
1. Pacote Python modular espelhando o Node — **escolhida pelo usuário**.
2. Crescer `servidor.py` num arquivo só (menor mudança, arquivo ilegível).
3. Reescrita total do zero (descarta o que funciona).

## Estrutura (decisão: pacote `pharos/`)
`servidor.py` (entrada) · `pharos/`: `db`, `definicoes`, `regras`, `permissoes`, `sync`, `assinaturas`,
`conferencia`, `providencias`, `historico`, `auditoria`, `secretarias`, `relatorio/` (veículo, comparativo,
geral), `rotas/` e `web/` (painel). Referência de comportamento: `servidor-js/src/*` e `app/lib/*` do APK.

## Etapas / commits previstos
1 estrutura do pacote + banco novo · 2 definições e regras (tipos, hodômetro, roteiros) · 3 login e permissões
· 4 API do APK (dados, vistorias, fotos, finalizar) e pareamento por QR · 5 assinaturas e integridade
· 6 conferência, providências, histórico, comparativo · 7 PDFs (sem QR) · 8 painel: telas novas
· 9 auditoria, secretarias e transferência · 10 retirada do celular.html, docs e testes finais.

## Decisões minhas (conferir)
Painel sem React; `/m` removido só no fim; verificação de autenticidade mantida por número+código (sem QR);
entrega/devolução com nome e matrícula do motorista em texto livre; testes em `unittest` por etapa.

## Fica para o construtor
Formato exato do texto de pareamento e do arquivo de exportação do aplicativo, limites de tamanho, campos do manifesto da vistoria:
portar de `servidor-js/src/{sync,regras,coleta,assinaturas}.js` e `rotas/paginas.js`.
