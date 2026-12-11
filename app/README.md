# App Pharos

Aplicativo de vistoria da frota (Flutter), que conversa com o servidor Pharos deste repositório.
Veio do aplicativo SIGFrota, sem os módulos da oficina.

- Gerar o APK de teste: `flutter build apk --profile`
  - O APK de perfil grava no `libapp.so` o caminho completo das pastas onde foi gerado. Para não levar
    nomes de pastas pessoais, gere a partir de uma cópia da pasta `app/` num caminho neutro.
  - O APK fica fora do Git, em `app/entrega/`. O atual é `Pharos-teste-2026-12-11.apk` (perfil, 98 MB,
    pacote `br.com.pharos.app`, versão 1.0.0). O nome do órgão e o brasão vêm do servidor ao conectar.
- Testes: `flutter test` (os de integração sobem o servidor Pharos com `python -m testes.servidor_para_app`,
  a partir da raiz do repositório)
- Ícones: `dart run flutter_launcher_icons`
- Capturas do README: `flutter test tool/capturas_readme_test.dart --dart-define=CAPTURAS=<pasta>`, com
  `dados.json` (de `/api/app/dados` de um servidor de demonstração), `alvo.txt` e `fotos/<etapa>.jpg` na pasta
