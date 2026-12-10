import 'dart:async';

import 'package:app/ui/guia.dart';
import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'telas_apoio.dart';

void main() {
  test(
    'nível: reto em pé ou deitado, torto fora disso, mudo apontando para o chão',
    () {
      expect(inclinacao(0, 9.8, 0), closeTo(0, 0.1));
      expect(inclinacao(9.8, 0, 0), closeTo(0, 0.1)); // deitado
      expect(
        inclinacao(-9.8, 0, 0),
        closeTo(0, 0.1),
      ); // deitado para o outro lado
      expect(inclinacao(1.7, 9.65, 0)!.abs(), closeTo(10, 0.5));
      expect(inclinacao(9.65, -1.7, 0)!.abs(), closeTo(10, 0.5));
      expect(inclinacao(0.5, 1, 9.7), isNull);
    },
  );

  testWidgets('o aviso de torto acompanha o acelerômetro', (tester) async {
    final leituras = StreamController<(double, double, double)>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: GuiaEtapa('frente', gravidade: leituras.stream)),
      ),
    );
    expect(find.byType(Nivel), findsNothing);
    leituras.add((0, 9.8, 0));
    await tester.pump();
    await tester.pump();
    expect(find.text('Nivelado'), findsOneWidget);
    leituras.add((1.7, 9.65, 0));
    await tester.pump();
    await tester.pump();
    expect(find.text('Endireite o celular (10°)'), findsOneWidget);
    await leituras.close();
  });

  testWidgets('cada etapa com guia desenha o contorno dentro da tela', (
    tester,
  ) async {
    for (final etapa in guias.keys) {
      await tester.pumpWidget(
        MaterialApp(home: SizedBox.expand(child: GuiaEtapa(etapa))),
      );
      expect(tester.takeException(), isNull, reason: etapa);
      for (final area in const [Size(360, 640), Size(640, 360)]) {
        final q = PintorGuia.quadro(area, guias[etapa]!.$1);
        expect((Offset.zero & area).intersect(q), q, reason: '$etapa em $area');
      }
    }
    expect(guias.containsKey('avarias'), isFalse);
  });

  testWidgets('sem a câmera do app, cai na câmera do celular', (tester) async {
    final a = await Ambiente.criar(tester);
    a.aparelho.cameraComGuia = true; // no teste o plugin de câmera não existe
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);
    await tocar(tester, find.byKey(const Key('situacao:Em uso')));
    await tocar(tester, find.byKey(const Key('item-na')));
    await tocar(tester, find.text('Iniciar fotos'));
    await tocar(tester, find.text('Tirar foto'));
    await assentar(tester);
    expect(a.aparelho.fotosTiradas, 1);
    expect(find.textContaining('Etapa 2 de 11'), findsOneWidget);
  });
}
