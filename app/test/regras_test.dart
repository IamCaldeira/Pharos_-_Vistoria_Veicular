import 'package:app/dominio/regras.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

void main() {
  final cfg = configDeTeste();

  test('chave do veículo igual à do servidor', () {
    expect(calcularChave('abc-1d23', ''), 'ABC1D23');
    expect(calcularChave('sem placa', '12.3'), 'PAT123');
    expect(calcularChave('', ''), '');
    expect(chaveMatricula('22.222-2'), '222222');
  });

  test('status das etapas', () {
    final v = vistoria(fotos: ['frente'])
      ..puladas.add('traseira')
      ..semAvarias = true;
    final s = {for (final e in statusEtapas(cfg, v)) e.etapa.id: e.status};
    expect(s['frente'], StatusEtapa.ok);
    expect(s['traseira'], StatusEtapa.pulada);
    expect(s['avarias'], StatusEtapa.semAvarias);
    expect(s['motor'], StatusEtapa.pendente);
  });

  test('validação para concluir', () {
    expect(erroParaConcluir(cfg, vistoria()), isNull);
    expect(erroParaConcluir(cfg, vistoria(situacao: '')), contains('situação'));
    expect(erroParaConcluir(cfg, vistoria(farois: 'Não')), contains('faróis'));
    expect(
      erroParaConcluir(cfg, vistoria(farois: 'Não', problema: 'lanterna')),
      isNull,
    );
    expect(
      erroParaConcluir(cfg, vistoria(fotos: ['frente'])),
      contains('Faltam etapas'),
    );
    expect(
      erroParaConcluir(cfg, vistoria(situacao: 'Não localizado', fotos: [])),
      isNull,
    );
  });

  test('placa patrimonial nova só vai de máquina sem placa colada', () {
    Object? enviada(String categoria, String colada) {
      final v = vistoria()
        ..dados['categoria'] = categoria
        ..dados['placa_patrimonial'] = colada
        ..dados['placa_patrimonial_nova'] = '9001';
      return (manifesto(v)['dados'] as Map)['placa_patrimonial_nova'];
    }

    expect(enviada('Máquina', 'Não'), '9001');
    expect(enviada('Máquina', 'Sim'), '');
    expect(enviada('Veículo', 'Não'), '');

    // implemento não tem categoria, mas tem o roteiro próprio
    final implemento = vistoria()
      ..roteiro = {'tipo': 'Grade'}
      ..dados['categoria'] = ''
      ..dados['placa_patrimonial'] = 'Não'
      ..dados['placa_patrimonial_nova'] = '9100';
    final dados = manifesto(implemento)['dados'] as Map;
    expect(dados['placa_patrimonial'], 'Não');
    expect(dados['placa_patrimonial_nova'], '9100');
  });

  test('só o cadastro alterado é enviado', () {
    expect(
      cadastroAlterado(
        {'placa': 'A', 'secretaria': 'S'},
        {'placa': 'A', 'secretaria': 'Obras'},
      ),
      {'secretaria': 'Obras'},
    );
    expect(
      cadastroAlterado({'placa': 'A'}, {'placa': 'A', 'ano': ''}),
      isEmpty,
    );
  });

  test('manifesto de veículo da lista', () {
    final m = manifesto(
      vistoria(placaPatrimonial: 'Sim', categoria: 'Veículo'),
    );
    expect(m['veiculo'], {
      'id': 12,
      'ident': 'aa',
      'chave': 'ABC1D23',
      'base_versao': null,
    });
    expect(m['base_id'], 'base1');
    expect(m['novo'], isNull);
    expect(m['cadastro'], {'placa': 'ABC1D23', 'secretaria': 'Saúde'});
    expect(m['cadastro_alterado'], isEmpty);
    expect((m['dados'] as Map)['placa_patrimonial'], '');
    expect((m['fotos'] as List).length, 11);
    expect((m['fotos'] as List).first, containsPair('sha256', 'a' * 64));
    expect(m['vistoriador'], {'nome': 'Vitor', 'matricula': '2'});
  });

  test('manifesto de máquina e de veículo cadastrado em campo', () {
    final m = manifesto(
      vistoria(
        categoria: 'Máquina',
        placaPatrimonial: 'Sim',
        veiculoId: null,
        cadastro: {'placa': 'NEW1A11', 'ano': ''},
      ),
    );
    expect((m['dados'] as Map)['placa_patrimonial'], 'Sim');
    expect((m['veiculo'] as Map)['id'], isNull);
    expect(m['novo'], {'placa': 'NEW1A11'});
  });

  test('texto de farol é limpo quando os faróis funcionam', () {
    final m = manifesto(vistoria(farois: 'Sim', problema: 'antigo'));
    expect((m['dados'] as Map)['farois_problema'], '');
  });
}
