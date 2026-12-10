// Roda DENTRO do aparelho ou emulador, com os componentes reais (SQLite, cofre, TLS,
// ZIP, espaço livre). Só a câmera é simulada.
//
//   node servidor-js/testes/servidor_para_app.js 10.0.2.2      (deixe rodando)
//   flutter test integration_test -d emulator-5554 --dart-define=PAREAMENTO_B64=<linha em base64>
import 'dart:convert';
import 'dart:io';

import 'package:app/app_estado.dart';
import 'package:app/dados/repositorio.dart';
import 'package:app/main.dart';
import 'package:app/rede/exportador.dart';
import 'package:app/rede/pareamento.dart';
import 'package:app/rede/sincronizador.dart';
import 'package:app/servicos/aparelho.dart';
import 'package:app/servicos/fotos.dart';
import 'package:app/sessao/autenticacao.dart';
import 'package:app/ui/telas/lista.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:sqflite/sqflite.dart';

const _qr = String.fromEnvironment('PAREAMENTO_B64');

class CameraSimulada extends AparelhoReal {
  CameraSimulada(this.pasta);
  final Directory pasta;

  @override
  Future<File?> tirarFoto() async {
    final foto = img.Image(width: 4000, height: 3000);
    img.fill(foto, color: img.ColorRgb8(90, 120, 150));
    return File('${pasta.path}/camera.jpg')
      ..writeAsBytesSync(img.encodeJpg(foto));
  }

  @override
  Future<void> iniciarGps() async {}
  @override
  Posicao? get posicao => const Posicao(-19.50, -43.00, 9);
}

Future<void> esperar(WidgetTester tester, Finder alvo) async {
  for (var i = 0; i < 600 && alvo.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(alvo, findsWidgets);
}

Future<void> tocar(WidgetTester tester, Finder alvo) async {
  await esperar(tester, alvo);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.ensureVisible(alvo.first);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(alvo.first);
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'um dia de trabalho no aparelho: entrar, vistoriar, exportar e enviar',
    (tester) async {
      final servidor = (jsonDecode(utf8.decode(base64.decode(_qr))) as Map)
          .cast<String, Object?>();
      final pasta = Directory(
        '${(await getApplicationDocumentsDirectory()).path}/teste',
      );
      if (pasta.existsSync()) pasta.deleteSync(recursive: true);
      pasta.createSync(recursive: true);
      final repo = await Repositorio.abrir(
        databaseFactory,
        '${pasta.path}/t.db',
        Directory('${pasta.path}/fotos'),
      );
      const cofre = CofreSeguro();
      await cofre.apagar('pareamento');
      await cofre.apagar('atual');
      final aparelho = CameraSimulada(pasta);
      final estado = AppEstado(
        repo: repo,
        fila: FilaDeFotos(repo),
        cofre: cofre,
        aparelho: aparelho,
      );

      expect(await aparelho.bytesLivres(), greaterThan(0)); // canal nativo
      await estado.salvarPareamento(
        await Pareamento.lerQr(servidor['pareamento'] as String).confirmar(),
      );
      await estado.carregar();
      await tester.pumpWidget(AppPharos(estado));

      await esperar(tester, find.widgetWithText(TextField, 'Matrícula'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Matrícula'),
        servidor['matricula'] as String,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Senha'),
        servidor['senha'] as String,
      );
      await tocar(tester, find.text('Entrar'));
      await tocar(tester, find.text('ABC1D23'));

      await tocar(tester, find.byKey(const Key('situacao:Em uso')));
      debugPrint('TELA vistoria');
      await tester.pump(const Duration(seconds: 6));
      await tocar(tester, find.byKey(const Key('item-na')));
      await tocar(tester, find.text('Iniciar fotos'));
      await tocar(tester, find.text('Tirar foto'));
      await esperar(tester, find.textContaining('Etapa 2 de 11'));
      for (var etapa = 2; etapa <= 11; etapa++) {
        await esperar(tester, find.textContaining('Etapa $etapa de 11'));
        if (find.text('Sem avarias visíveis').evaluate().isNotEmpty) {
          await tocar(tester, find.text('Sem avarias visíveis'));
          continue;
        }
        await tocar(tester, find.text('Não se aplica / pular'));
        await tocar(tester, find.text('Pular'));
      }
      await tocar(tester, find.text('Concluir vistoria'));
      await esperar(tester, find.text('Vistoria concluída!'));

      await estado.fila.processarPendentes();
      final foto = (await repo.pendentesDeEnvio()).single.fotos.single;
      expect(foto.pronta, isTrue);
      final guardada = img.decodeJpg(repo.arquivoDe(foto).readAsBytesSync())!;
      expect((guardada.width, guardada.height), (4000, 3000));

      final arquivo = await Exportador(
        repo,
        estado.fila,
      ).exportar(Directory('${pasta.path}/envios'));
      expect(arquivo.lengthSync(), greaterThan(foto.tamanho));

      final api = await estado.apiDoUsuario();
      final resultados = await Sincronizador(
        repo,
        estado.fila,
        api,
      ).enviarTudo().toList();
      expect(resultados.last.resultado, ResultadoEnvio.aplicada);
      expect(await repo.pendentesDeEnvio(), isEmpty);
      expect(estado.brasao.existsSync(), isTrue);
      final veiculo = (await repo.listar(
        filtro: 'concluido',
      )).map((i) => i.chave);
      expect(veiculo, contains('ABC1D23'));
      api.fechar();

      // menu lateral -> relatório gerado pelo computador, aberto no leitor do aparelho
      List<FileSystemEntity> copias() {
        final p = Directory('${Directory.systemTemp.path}/relatorio_aberto');
        return p.existsSync() ? p.listSync() : [];
      }

      await tester.pumpWidget(MaterialApp(home: TelaLista(estado)));
      await tocar(tester, find.byTooltip('Abrir menu'));
      debugPrint('TELA menu');
      await tester.pump(const Duration(seconds: 6));
      await tocar(tester, find.widgetWithText(ListTile, 'Relatórios'));
      await tocar(tester, find.text('ABC1D23'));
      await esperar(tester, find.byType(PdfViewPinch));
      final visor = tester.widget<PdfViewPinch>(find.byType(PdfViewPinch));
      for (var i = 0; i < 300 && visor.controller.pagesCount == null; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(visor.controller.pagesCount, greaterThan(0));
      expect(copias(), hasLength(1));
      await tester.pump(const Duration(seconds: 3));
      debugPrint('TELA visor');
      await tester.pump(const Duration(seconds: 6));
      await tester.pageBack();
      for (var i = 0; i < 100 && copias().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(copias(), isEmpty);
      await repo.fechar();
      debugPrint('DISPOSITIVO ok');
    },
  );
}
