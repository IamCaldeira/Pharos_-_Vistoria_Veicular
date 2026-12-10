import 'package:app/dominio/modelos.dart';
import 'package:app/dominio/regras.dart';
import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';
import 'telas_apoio.dart';

void main() {
  testWidgets('vistoria devolvida: fotografa só o que foi pedido', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.runAsync(
      () => a.repo.salvarDownload(
        dadosDoServidor(
          veiculos: [
            {
              ...veiculoDoServidor(status: 'concluido'),
              'situacao': 'Em uso',
              'odometro': '100',
              'conferencia': 'devolvida',
              'conferencia_motivo': 'Foto tremida',
              'conferencia_etapas': '["traseira","motor"]',
            },
          ],
        ),
      ),
    );
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);
    expect(find.textContaining('Foto tremida'), findsOneWidget);

    await tocar(tester, find.text('Refazer o que foi pedido'));
    expect(find.text('Etapa traseira'), findsOneWidget);
    await tocar(tester, find.text('Tirar foto'));
    expect(find.text('Compartimento do motor'), findsOneWidget);
    await tocar(tester, find.text('Tirar foto'));
    expect(find.text('Revisão · ABC1D23'), findsOneWidget);
    await assinarEConcluir(tester);
    expect(find.text('Vistoria concluída!'), findsOneWidget);

    final v = (await tester.runAsync<Vistoria?>(() => a.repo.aberta(12)))!;
    final envio = manifesto(v);
    expect(envio['complemento'], ['traseira', 'motor']);
    expect((envio['dados'] as Map)['odometro'], '100');
    expect((envio['fotos'] as List).length, 2);
    final assinaturas = envio['assinaturas'] as Map;
    expect(assinaturas['sem_responsavel'], 'Setor fechado');
    expect(assinaturas['vistoriador'], startsWith('iVBOR'));
  });
}
