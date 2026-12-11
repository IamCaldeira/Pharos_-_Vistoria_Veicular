// Capturas do aplicativo para o README, com dados fictícios. Não roda com `flutter test` (fica fora de test/).
//
// Uso (na pasta app):
//   flutter test tool/capturas_readme_test.dart --dart-define=CAPTURAS=<pasta>
// A pasta precisa ter dados.json (resposta de /api/app/dados de um servidor de demonstração),
// alvo.txt (id e placa do veículo a vistoriar) e fotos/<etapa>.jpg. As PNGs são gravadas em <pasta>/saida.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:app/app_estado.dart';
import 'package:app/dados/repositorio.dart';
import 'package:app/dominio/modelos.dart';
import 'package:app/rede/api.dart';
import 'package:app/rede/pareamento.dart';
import 'package:app/servicos/fotos.dart';
import 'package:app/sessao/autenticacao.dart';
import 'package:app/ui/tema.dart';
import 'package:app/ui/telas/lista.dart';
import 'package:app/ui/telas/envio.dart';
import 'package:app/ui/telas/login_tela.dart';
import 'package:app/ui/telas/progresso.dart';
import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/autenticacao_test.dart' show CofreNaMemoria;
import '../test/telas_apoio.dart';

const pastaCapturas = String.fromEnvironment('CAPTURAS');
const carlos = Usuario(
  nome: 'Carlos Mendes',
  matricula: '2001',
  perfil: 'vistoriador',
  modulos: ['vistoria', 'relatorios'],
);

/// A câmera devolve as fotos reais, na ordem do roteiro.
class CameraDeDemonstracao extends AparelhoFalso {
  CameraDeDemonstracao(super.pasta, this.fila);
  final List<String> fila;

  @override
  Future<File?> tirarFoto() async {
    final origem = File('$pastaCapturas/fotos/${fila.removeAt(0)}.jpg');
    return origem.copy('${pasta.path}/camera${fotosTiradas++}.jpg');
  }
}

final chaveTela = GlobalKey();

Future<void> carregarFontes() async {
  final inter = FontLoader('Inter');
  for (final peso in ['Regular', 'SemiBold', 'ExtraBold']) {
    inter.addFont(
      Future.value(
        ByteData.sublistView(
          File('assets/fontes/Inter-$peso.ttf').readAsBytesSync(),
        ),
      ),
    );
  }
  await inter.load();
  // flutter_tester fica em <flutter>/bin/cache/artifacts/engine/...
  final cache = Platform.resolvedExecutable
      .split(RegExp(r'[\\/]artifacts[\\/]'))
      .first;
  final icones = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(
        ByteData.sublistView(
          File(
            '$cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytesSync(),
        ),
      ),
    );
  await icones.load();
}

Future<void> fotografar(WidgetTester tester, String nome) async {
  await tester.pump(const Duration(milliseconds: 300));
  await tester.runAsync(() async {
    // imagens de arquivo terminam de decodificar fora do relógio do teste
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pump(const Duration(milliseconds: 300));
  await tester.runAsync(() async {
    final limite =
        chaveTela.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final imagem = await limite.toImage(pixelRatio: 3);
    final png = await imagem.toByteData(format: ui.ImageByteFormat.png);
    final saida = File('$pastaCapturas/saida/$nome.png');
    await saida.parent.create(recursive: true);
    await saida.writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Textos visíveis, para depurar o caminho pelas telas.
void mostrarTextos(String onde) {
  final textos = [
    for (final e in find.byType(Text).evaluate())
      if ((e.widget as Text).data != null) (e.widget as Text).data!,
  ];
  // ignore: avoid_print
  print('[$onde] ${textos.join(' | ')}');
}

void main() {
  sqfliteFfiInit();

  testWidgets('capturas do aplicativo', (tester) async {
    expect(
      pastaCapturas,
      isNotEmpty,
      reason: 'informe --dart-define=CAPTURAS=<pasta>',
    );
    tester.view.physicalSize = const Size(1236, 2676); // 412 x 892 dp
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(carregarFontes);

    final alvo = File('$pastaCapturas/alvo.txt').readAsLinesSync();
    final idAlvo = int.parse(alvo[0]);
    final dados =
        (jsonDecode(File('$pastaCapturas/dados.json').readAsStringSync())
                as Map)
            .cast<String, Object?>();
    final etapas = [
      for (final e in dados['etapas'] as List) '${(e as Map)['id']}',
    ];

    late AppEstado estado;
    late Directory pasta;
    await tester.runAsync(() async {
      pasta = await Directory.systemTemp.createTemp('capturas');
      final repo = await Repositorio.abrir(
        databaseFactoryFfiNoIsolate,
        '${pasta.path}/s.db',
        Directory('${pasta.path}/fotos'),
      );
      final cofre = CofreNaMemoria();
      final auth = Autenticacao(
        cofre,
        (m, s) async => Sessao('t', carlos),
        iteracoes: 10,
      );
      estado = AppEstado(
        repo: repo,
        fila: FilaDeFotos(repo),
        cofre: cofre,
        aparelho: CameraDeDemonstracao(pasta, [
          ...etapas.where((e) => e != 'avarias'),
          'pneus',
        ]),
        autenticacao: auth,
      );
      await estado.salvarPareamento(
        Pareamento(
          enderecos: ['https://192.168.137.1:8444'],
          http: ['http://192.168.137.1:8000'],
          digital: Pareamento.digitalDe(certificadoDeTeste),
          pem: certificadoDeTeste,
        ),
      );
      await repo.salvarDownload(dados);
      await File('../web/brasao.png').copy(estado.brasao.path);
      await estado.carregar();
    });
    addTearDown(
      () => tester.runAsync(() async {
        await estado.repo.fechar();
        pasta.deleteSync(recursive: true);
      }),
    );

    Widget app(Widget tela) => RepaintBoundary(
      key: chaveTela,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: temaPharos(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: tela,
      ),
    );

    // 1. entrada
    await tester.pumpWidget(app(TelaLogin(estado)));
    await assentar(tester);
    await tester.enterText(find.byType(TextField).first, '2001');
    await fotografar(tester, '01-entrada');

    // 2. lista de veículos e 3. menu
    await tester.runAsync(() => estado.auth.entrar('2001', 'demo1234'));
    await tester.pumpWidget(app(TelaLista(estado)));
    await assentar(tester);
    mostrarTextos('lista');
    await fotografar(tester, '02-lista');
    await tocar(tester, find.byTooltip('Abrir menu'));
    await assentar(tester);
    await fotografar(tester, '03-menu');

    // 4. dados do veículo
    await tester.pumpWidget(app(TelaVistoria(estado, idAlvo)));
    await assentar(tester);
    Future<void> escolher(String campo, String opcao) =>
        tocar(tester, find.byKey(Key('$campo:$opcao')));
    await escolher('situacao', 'Em uso');
    await escolher('categoria', 'Veículo');
    await escolher('plotado', 'Sim (Prefeitura)');
    await escolher('placa_legivel', 'Sim');
    await escolher('parabrisa_quebrado', 'Não');
    await escolher('farois_funcionando', 'Sim');
    for (final item in ['estepe', 'triangulo', 'macaco', 'chave_roda']) {
      await tocar(tester, find.byKey(Key('item-$item-sim')));
    }
    Future<void> digitar(String campo, String texto) async {
      final alvo = find.descendant(
        of: find.byKey(ValueKey(campo)),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(alvo);
      await tester.enterText(alvo, texto);
      await tester.pump();
    }

    await digitar('odometro', '48250');
    await digitar('local_visto', 'Garagem da Secretaria de Educação');
    await digitar('uso_local', 'Transporte da equipe pedagógica');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 4000));
    await assentar(tester);
    await fotografar(tester, '04-dados');

    await tocar(tester, find.text('Iniciar fotos'));
    await assentar(tester);
    mostrarTextos('etapa 1');
    await fotografar(tester, '05-etapa');
    for (var passo = 0; passo < 14; passo++) {
      if (find.textContaining('Revisão').evaluate().isNotEmpty) break;
      if (find.text('Salvar e concluir etapa').evaluate().isNotEmpty) {
        // pneus: a foto aparece grande, com a legenda
        await tester.enterText(
          find.byType(TextField).first,
          'Dianteiro esquerdo, bom estado',
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await fotografar(tester, '06-foto');
        await tocar(tester, find.text('Salvar e concluir etapa'));
      } else if (find.text('Tirar foto da avaria').evaluate().isNotEmpty) {
        await tocar(tester, find.text('Sem avarias visíveis'));
      } else if (find.text('Tirar foto').evaluate().isNotEmpty) {
        await tocar(tester, find.text('Tirar foto'));
      } else {
        break;
      }
      await assentar(tester);
    }
    mostrarTextos('revisão');
    await fotografar(tester, '07-revisao');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await assentar(tester);
    await fotografar(tester, '07b-revisao');

    // 8. assinatura do vistoriador, desenhada com o dedo
    await tocar(tester, find.text('Concluir vistoria'));
    await assentar(tester);
    final quadro = find
        .descendant(
          of: find.byKey(const Key('assinatura:vistoriador')),
          matching: find.byType(CustomPaint),
        )
        .last;
    await tester.ensureVisible(quadro);
    await tester.pump();
    final caixa = tester.getRect(quadro);
    Offset ponto(double x, double y) =>
        caixa.topLeft + Offset(caixa.width * x, caixa.height * y);
    for (final traco in [
      [
        for (var i = 0; i <= 40; i++)
          (
            0.12 + i * 0.006,
            0.55 - 0.25 * math.sin(i / 40 * math.pi * 3) * (1 - i / 60),
          ),
      ],
      [
        for (var i = 0; i <= 50; i++)
          (0.38 + i * 0.009, 0.5 + 0.18 * math.sin(i / 50 * math.pi * 5)),
      ],
      [for (var i = 0; i <= 20; i++) (0.3 + i * 0.03, 0.78 - i * 0.004)],
    ]) {
      final gesto = await tester.startGesture(
        ponto(traco.first.$1, traco.first.$2),
      );
      for (final (x, y) in traco.skip(1)) {
        await gesto.moveTo(ponto(x, y));
      }
      await gesto.up();
      await tester.pump();
    }
    await tocar(tester, find.byKey(const Key('sem_responsavel')));
    await tester.enterText(
      find.byKey(const Key('motivo_sem_responsavel')),
      'Servidor em férias',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.ensureVisible(quadro);
    await assentar(tester);
    await fotografar(tester, '08-assinatura');
    await tocar(tester, find.text('Assinar e concluir'));
    await assentar(tester);
    await fotografar(tester, '09-concluida');

    // 10. progresso e 11. envio
    await tester.pumpWidget(app(TelaProgresso(estado)));
    await assentar(tester);
    await fotografar(tester, '10-progresso');
    await tester.pumpWidget(app(TelaEnvio(estado)));
    await assentar(tester);
    mostrarTextos('envio');
    await fotografar(tester, '11-envio');
  });
}
