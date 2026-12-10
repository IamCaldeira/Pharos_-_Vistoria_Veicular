import 'package:app/dominio/regras.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('o hodômetro aceita só números, como no computador', () {
    expect(normalizarHodometro('48.250'), '48250');
    expect(normalizarHodometro('51893 km'), '51893');
    expect(normalizarHodometro('1234.5 h'), '1234,5');
    expect(normalizarHodometro(''), '');
    for (final ruim in ['abc', '12 mil', '48-250', '1.23.4']) {
      expect(normalizarHodometro(ruim), isNull, reason: ruim);
    }
  });

  test('avisa quando diminui ou salta em relação à vistoria anterior', () {
    String? aviso(String atual, {String categoria = 'Veículo'}) =>
        avisoHodometro(
          anterior: '10500',
          anteriorEm: '2026-11-02 09:00:00',
          atual: atual,
          categoria: categoria,
          agora: DateTime(2026, 11, 3, 9),
        );
    expect(aviso('10900'), isNull);
    expect(aviso(''), isNull);
    expect(aviso('900'), contains('Menor que o anterior (10500'));
    expect(aviso('90000'), contains('Aumento muito grande'));
    expect(aviso('10900', categoria: 'Máquina'), contains('400 h'));
  });

  test('cada tipo de vistoria pede o que precisa', () {
    expect(faltaNoTipo({'tipo_vistoria': ''}), isNull);
    expect(
      faltaNoTipo({'tipo_vistoria': 'entrega', 'motorista': 'Maria'}),
      'Informe o nome e a matrícula do motorista.',
    );
    expect(
      faltaNoTipo({
        'tipo_vistoria': 'devolucao',
        'motorista': 'Maria',
        'motorista_matricula': '55',
      }),
      isNull,
    );
    expect(faltaNoTipo({'tipo_vistoria': 'cessao'}), isNotNull);
    expect(faltaNoTipo({'tipo_vistoria': 'sinistro'}), isNotNull);
  });
}
