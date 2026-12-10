import 'dart:io';
import 'dart:typed_data';

import 'package:app/rede/api.dart';
import 'package:app/ui/telas/lista.dart';
import 'package:app/ui/telas/relatorios.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'celular.dart';
import 'servidor.dart';
import 'telas_apoio.dart';

RelatorioDisponivel relatorio(
  String referencia, {
  String tipo = 'Relatório fotográfico',
}) => RelatorioDisponivel(
  tipo: tipo,
  referencia: referencia,
  numero: '2026/00001',
  geradoEm: '2026-11-28 10:00:00',
  url: '/relatorios/${referencia}_relatorio.pdf',
  marcaModelo: 'Fiat Argo',
  secretaria: 'Obras',
);

void main() {
  sqfliteFfiInit();

  group('contra o computador', () {
    // os testes de tela trocam a rede por uma falsa; aqui é o computador de verdade
    setUp(() => HttpOverrides.global = null);
    test('lista e baixa os relatórios gerados pelo computador', () async {
      final servidor = await ServidorDeTeste.iniciar();
      addTearDown(servidor.parar);
      final celular = await Celular.conectar(servidor);
      addTearDown(celular.desligar);
      expect(await celular.api.relatorios(), isEmpty);
      await celular.vistoriar('ABC1D23');
      await celular.sincronizador.enviarTudo().toList();
      final lista = await celular.api.relatorios();
      expect(lista.single.referencia, 'ABC1D23');
      expect(lista.single.marcaModelo, 'VW Gol');
      final pdf = await celular.api.baixar(lista.single.url);
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    });
  });

  test('o PDF aberto vira uma única cópia temporária, que é apagada', () async {
    final base = await Directory.systemTemp.createTemp('rel');
    addTearDown(() => base.delete(recursive: true));
    List<File> copias() =>
        base.listSync(recursive: true).whereType<File>().toList();
    await PdfTemporario.criar(
      Uint8List.fromList([1]),
      base: base,
    ); // sobra de antes
    final pdf = await PdfTemporario.criar(
      Uint8List.fromList([2, 3]),
      base: base,
    );
    expect(
      copias().single.uri.pathSegments.last,
      pdf.arquivo.uri.pathSegments.last,
    );
    expect(await pdf.arquivo.readAsBytes(), [2, 3]);
    await pdf.apagar();
    expect(copias(), isEmpty);
  });

  testWidgets('o menu lateral tem a logo e leva aos relatórios', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaLista(a.estado)));
    await assentar(tester);
    await tocar(tester, find.byTooltip('Abrir menu'));
    expect(
      find.byWidgetPredicate(
        (w) => w is Image && '${w.image}'.contains('logo_clara.png'),
      ),
      findsOneWidget,
    );
    for (final item in [
      'Vistoria da frota',
      'Relatórios',
      'Progresso',
      'Enviar vistorias',
      'Ajustes',
      'Sair',
    ]) {
      expect(find.widgetWithText(ListTile, item), findsOneWidget, reason: item);
    }
    await tocar(tester, find.widgetWithText(ListTile, 'Progresso'));
    expect(find.textContaining('veículos vistoriados'), findsOneWidget);
  });

  testWidgets('relatórios: busca e abre o PDF baixado do computador', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    final pedidos = <String>[];
    Uint8List? aberto;
    await tester.pumpWidget(
      a.envolver(
        TelaRelatorios(
          a.estado,
          listar: () async => [relatorio('ABC1D23'), relatorio('XYZ9A88')],
          baixar: (url) async {
            pedidos.add(url);
            return Uint8List.fromList('%PDF-x'.codeUnits);
          },
          abrir: (context, titulo, pdf) async => aberto = pdf,
        ),
      ),
    );
    await assentar(tester);
    await tester.enterText(find.byType(TextField), 'xyz');
    await assentar(tester);
    expect(find.text('ABC1D23'), findsNothing);
    await tocar(tester, find.text('XYZ9A88'));
    expect(pedidos, ['/relatorios/XYZ9A88_relatorio.pdf']);
    expect(aberto, isNotNull);
  });

  testWidgets('sem o computador por perto, explica e permite tentar de novo', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    var ligado = false;
    await tester.pumpWidget(
      a.envolver(
        TelaRelatorios(
          a.estado,
          listar: () async {
            if (!ligado) throw SemConexao();
            return [relatorio('ABC1D23')];
          },
        ),
      ),
    );
    await assentar(tester);
    expect(find.textContaining('Sem conexão com o computador'), findsOneWidget);
    ligado = true;
    await tocar(tester, find.text('Tentar novamente'));
    expect(find.text('ABC1D23'), findsOneWidget);
  });
}
