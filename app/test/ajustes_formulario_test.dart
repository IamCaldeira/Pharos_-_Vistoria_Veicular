import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'telas_apoio.dart';

void main() {
  testWidgets('o rótulo do primeiro campo do cadastro não fica cortado', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);
    await tocar(tester, find.text('Corrigir dados do cadastro'));

    // o rótulo flutua sobre a borda de cima do campo: precisa de folga abaixo do título
    final titulo = tester.getRect(
      find.widgetWithText(ListTile, 'Corrigir dados do cadastro'),
    );
    final campo = tester.getRect(
      find.widgetWithText(TextFormField, 'Nº de patrimônio').first,
    );
    expect(campo.top - titulo.bottom, greaterThanOrEqualTo(8));
  });
}
