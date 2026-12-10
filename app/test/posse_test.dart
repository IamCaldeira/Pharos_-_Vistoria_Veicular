import 'package:app/dados/repositorio.dart';
import 'package:app/ui/telas/novo_veiculo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'telas_apoio.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('cada cessão exige a outra parte e guarda só o que vale', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.runAsync(() async {
      await expectLater(
        a.repo.novoVeiculo({
          'placa': 'CED0A00',
          'posse': 'Cedido por terceiros',
        }, vitor),
        throwsA(isA<RegraVioladaErro>()),
      );
      await expectLater(
        a.repo.novoVeiculo({
          'placa': 'CED0A00',
          'posse': 'Próprio cedido a terceiros',
        }, vitor),
        throwsA(isA<RegraVioladaErro>()),
      );
      final v = await a.repo.novoVeiculo({
        'placa': 'CED0A00',
        'posse': 'Cedido por terceiros',
        'cedente': 'Governo do Estado',
        'cessionario': 'sobra',
        'manutencao_cessionario': 'Sim',
      }, vitor);
      expect(v.cadastro['cedente'], 'Governo do Estado');
      expect(v.cadastro['cessionario'], '');
      expect(v.cadastro['manutencao_cessionario'], '');

      await expectLater(
        a.repo.salvarFormulario(
          v.uuid,
          dados: {'situacao': 'Em uso'},
          cadastro: {'posse': 'Próprio cedido a terceiros'},
        ),
        throwsA(isA<RegraVioladaErro>()),
      );
    });
  });

  testWidgets('veículo fora da lista: próprio cedido a terceiros', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaNovo(a.estado)));
    await assentar(tester);
    expect(find.text('Cedido para (quem recebe)'), findsNothing);

    await tocar(tester, find.byKey(const Key('posse')));
    await tocar(tester, find.text('Próprio cedido a terceiros').last);
    expect(find.text('Cedido para (quem recebe)'), findsOneWidget);
    expect(find.text('Cedido por (quem está cedendo)'), findsNothing);
    expect(
      find.text('Todas as manutenções são por conta do cessionário'),
      findsOneWidget,
    );
  });
}
