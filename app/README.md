# App Pharos

Aplicativo de vistoria da frota (Flutter), que conversa com o servidor Pharos deste repositório.
Veio do aplicativo SIGFrota, sem os módulos da oficina.

- Gerar o APK de teste: `flutter build apk --profile`
- Testes: `flutter test` (os de integração sobem o servidor Pharos com `python -m testes.servidor_para_app`,
  a partir da raiz do repositório)
- Ícones: `dart run flutter_launcher_icons`
- Capturas do README: `flutter test tool/capturas_readme_test.dart --dart-define=CAPTURAS=<pasta>`, com
  `dados.json` (de `/api/app/dados` de um servidor de demonstração), `alvo.txt` e `fotos/<etapa>.jpg` na pasta
