import 'package:app/dominio/implemento.dart';
import 'package:app/dominio/regras.dart';
import 'package:app/ui/guia.dart';
import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';
import 'telas_apoio.dart';

Map<String, Object?> _dados() {
  final veiculo = veiculoDoServidor(chave: 'PAT10', marcaModelo: 'Grade 14');
  veiculo['tipo'] = 'Implemento / Reboque';
  return {
    ...dadosDoServidor(veiculos: [veiculo]),
    'implemento': {
      'tipo_cadastro': 'Implemento / Reboque',
      'tipos': ['Grade', 'Outro'],
      'acoplamentos': ['Arrasto', 'Três pontos'],
      'acionamentos': ['Nenhum', 'Cardan'],
      'conservacao': ['Bom', 'Ruim'],
      'respostas': [
        {'id': 'ok', 'titulo': 'OK'},
        {'id': 'defeito', 'titulo': 'Com defeito'},
        {'id': 'falta', 'titulo': 'Faltando'},
        {'id': 'na', 'titulo': 'Não se aplica'},
      ],
      'itens': [
        {'id': 'engate', 'titulo': 'Engate e pinos', 'conta': false},
      ],
      'por_tipo': {
        'Grade': [
          {'id': 'discos', 'titulo': 'Discos', 'conta': true},
        ],
        'Outro': [],
      },
      'etapas': [
        {'id': 'frente', 'titulo': 'Frente (engate)'},
        {'id': 'pecas', 'titulo': 'Peças de trabalho', 'multi': true},
        {
          'id': 'avarias',
          'titulo': 'Avarias visíveis',
          'multi': true,
          'avarias': true,
        },
      ],
    },
  };
}

void main() {
  testWidgets('implemento: perguntas próprias, etapas próprias e envio', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.runAsync(() => a.repo.salvarDownload(_dados()));
    await tester.runAsync(a.estado.atualizar);
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);

    expect(find.byKey(const Key('categoria:Máquina')), findsNothing);
    expect(find.byKey(const Key('item-na')), findsNothing);
    await tocar(tester, find.byKey(const Key('situacao:Em uso')));
    await tocar(tester, find.byKey(const Key('tipo:Grade')));
    await tocar(tester, find.text('Iniciar fotos'));
    expect(find.text('Informe o estado de conservação.'), findsOneWidget);

    await tocar(tester, find.byKey(const Key('conservacao:Bom')));
    await tocar(tester, find.byKey(const Key('engate:OK')));
    await tocar(tester, find.byKey(const Key('discos:Faltando')));
    await tester.enterText(find.byKey(const Key('discos:total')), '24');
    await tester.enterText(find.byKey(const Key('discos:faltando')), '2');
    await tocar(tester, find.text('Iniciar fotos'));
    expect(find.textContaining('Etapa 1 de 3'), findsOneWidget);

    final v = (await tester.runAsync(() => a.repo.aberta(12)))!;
    final cfg = a.estado.config!;
    final m = manifesto(v);
    expect((m['roteiro'] as Map)['contagens'], {
      'discos': {'total': '24', 'faltando': '2'},
    });
    expect((m['itens'] as Map)['na'], isTrue);
    expect(
      [for (final e in cfg.etapasDe(v)) e.id],
      ['frente', 'pecas', 'avarias'],
    );
    expect(problemasDoRoteiro(cfg.implemento!, v.roteiro!), [
      'Discos: faltando, 2 de 24 faltando',
    ]);
    expect(erroParaConcluir(cfg, v), startsWith('Faltam etapas:'));
  });

  test('instrução da câmera muda no implemento', () {
    expect(instrucaoDe('lateral_esquerda'), contains('motorista'));
    expect(
      instrucaoDe('lateral_esquerda', implemento: true),
      contains('engate'),
    );
    expect(instrucaoDe('pecas', implemento: true), isNotEmpty);
  });
}
