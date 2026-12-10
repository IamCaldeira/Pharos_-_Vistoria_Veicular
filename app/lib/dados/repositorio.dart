/// Armazenamento no celular: cada ação é gravada na hora, numa transação.
library;

import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../dominio/modelos.dart';
import '../dominio/regras.dart';

/// Ação recusada por uma regra; a mensagem é mostrada ao usuário.
class RegraVioladaErro implements Exception {
  RegraVioladaErro(this.mensagem);
  final String mensagem;
  @override
  String toString() => mensagem;
}

/// Uma linha da lista de veículos.
class ItemLista {
  ItemLista({
    required this.idLocal,
    required this.chave,
    required this.marcaModelo,
    required this.secretaria,
    required this.localCadastro,
    required this.status,
    required this.alertas,
    this.veiculo,
    this.vistoria,
  });

  final int idLocal;
  final String chave, marcaModelo, secretaria, localCadastro, status;
  final List<String> alertas;
  final Veiculo? veiculo;
  final Vistoria? vistoria; // ainda não entregue
}

String dataHora(DateTime d) {
  String n(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${n(d.month)}-${n(d.day)} ${n(d.hour)}:${n(d.minute)}:${n(d.second)}';
}

String _normalizar(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüç', para = 'aaaaaeeeeiiiiooooouuuuc';
  var t = s.toLowerCase();
  for (var i = 0; i < de.length; i++) {
    t = t.replaceAll(de[i], para[i]);
  }
  return t.replaceAll(RegExp('[^a-z0-9]'), '');
}

class ResumoSecretaria {
  ResumoSecretaria(this.nome);
  final String nome;
  int total = 0, feitos = 0;
}

/// Números do andamento, para a tela de progresso.
class Resumo {
  int total = 0, concluidos = 0, emAndamento = 0, pendentes = 0;
  int aguardandoEnvio = 0, feitasHoje = 0, graves = 0;
  List<ResumoSecretaria> porSecretaria = [];
}

class Repositorio {
  Repositorio._(this._db, this.pastaFotos, this._agora);

  static Future<Repositorio> abrir(
    DatabaseFactory fabrica,
    String caminho,
    Directory pastaFotos, {
    DateTime Function()? agora,
  }) async {
    await pastaFotos.create(recursive: true);
    final db = await fabrica.openDatabase(
      caminho,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE kv(chave TEXT PRIMARY KEY, valor TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE veiculos(id INTEGER PRIMARY KEY, dados TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE vistorias(uuid TEXT PRIMARY KEY, id_local INTEGER NOT NULL, '
            'veiculo_id INTEGER, estado TEXT NOT NULL, ordem INTEGER NOT NULL, dados TEXT NOT NULL)',
          );
        },
      ),
    );
    return Repositorio._(db, pastaFotos, agora ?? DateTime.now);
  }

  final Database _db;
  final Directory pastaFotos;
  final DateTime Function() _agora;
  static const _uuid = Uuid();

  Future<void> fechar() => _db.close();

  File arquivoDe(Foto f) => File('${pastaFotos.path}/${f.arquivo}');

  // ------------------------------------------------------------- download --
  Future<void> salvarDownload(Map<String, Object?> dados) async {
    final config = Map.of(dados)..remove('veiculos');
    await _db.transaction((t) async {
      await t.insert('kv', {
        'chave': 'config',
        'valor': jsonEncode(config),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await t.delete('veiculos');
      for (final v in dados['veiculos'] as List) {
        await t.insert('veiculos', {'id': v['id'], 'dados': jsonEncode(v)});
      }
    });
  }

  Future<Config?> config() => _config(_db);

  Future<Config?> _config(DatabaseExecutor t) async {
    final r = await t.query('kv', where: "chave='config'");
    if (r.isEmpty) return null;
    return Config.fromServidor(
      (jsonDecode(r.first['valor'] as String) as Map).cast<String, Object?>(),
    );
  }

  Future<Config> _configObrigatoria(DatabaseExecutor t) async =>
      await _config(t) ??
      (throw RegraVioladaErro(
        'Conecte ao computador para baixar a lista de veículos.',
      ));

  // ---------------------------------------------------------------- leitura --
  Veiculo _veiculoDe(Map<String, Object?> linha) => Veiculo(
    (jsonDecode(linha['dados'] as String) as Map).cast<String, Object?>(),
  );

  Vistoria _vistoriaDe(Map<String, Object?> linha) => Vistoria.fromJson(
    (jsonDecode(linha['dados'] as String) as Map).cast<String, Object?>(),
  );

  Future<List<Vistoria>> _vistorias(
    DatabaseExecutor t, {
    String? onde,
    List<Object?>? args,
  }) async => [
    for (final l in await t.query(
      'vistorias',
      where: onde,
      whereArgs: args,
      orderBy: 'ordem',
    ))
      _vistoriaDe(l),
  ];

  Future<Veiculo?> veiculo(int id) async {
    final r = await _db.query('veiculos', where: 'id=?', whereArgs: [id]);
    return r.isEmpty ? null : _veiculoDe(r.first);
  }

  Future<Vistoria?> vistoria(String uuid) async {
    final r = await _vistorias(_db, onde: 'uuid=?', args: [uuid]);
    return r.isEmpty ? null : r.first;
  }

  /// Vistoria deste veículo ainda não entregue.
  Future<Vistoria?> aberta(int idLocal) => _aberta(_db, idLocal);

  Future<Vistoria?> _aberta(DatabaseExecutor t, int idLocal) async {
    final r = await _vistorias(
      t,
      onde: "id_local=? AND estado<>'entregue'",
      args: [idLocal],
    );
    return r.isEmpty ? null : r.last;
  }

  Future<List<Vistoria>> pendentesDeEnvio() =>
      _vistorias(_db, onde: "estado='concluida'");

  Future<int> totalPendentes() async => (await pendentesDeEnvio()).length;

  Future<List<ItemLista>> listar({
    String filtro = 'todos',
    String busca = '',
  }) async {
    final cfg = await config();
    if (cfg == null) return [];
    final abertas = {
      for (final v in await _vistorias(_db, onde: "estado<>'entregue'"))
        v.idLocal: v,
    };
    final itens = <ItemLista>[];
    ItemLista montar(int idLocal, Veiculo? veiculo, Vistoria? v) {
      String campo(String c) => v?.cadastro[c] ?? veiculo?.campo(c) ?? '';
      return ItemLista(
        idLocal: idLocal,
        chave: v?.chave ?? veiculo!.chave,
        marcaModelo: [
          campo('marca_modelo'),
          campo('carroceria'),
        ].where((t) => t.isNotEmpty).join(' · '),
        secretaria: campo('secretaria'),
        localCadastro: campo('local_cadastro'),
        status: v == null
            ? veiculo!.status
            : (v.estado == EstadoVistoria.concluida
                  ? 'concluido'
                  : 'em_andamento'),
        alertas: v == null
            ? [
                for (final a
                    in (veiculo!.dados['alertas'] as List?) ?? const [])
                  '$a',
              ]
            : alertasDe(cfg, v),
        veiculo: veiculo,
        vistoria: v,
      );
    }

    for (final linha in await _db.query('veiculos')) {
      final veiculo = _veiculoDe(linha);
      itens.add(montar(veiculo.id, veiculo, abertas.remove(veiculo.id)));
    }
    // cadastrados em campo (ou excluídos no computador) que ainda precisam ser enviados
    itens.addAll([for (final v in abertas.values) montar(v.idLocal, null, v)]);

    final q = _normalizar(busca);
    bool corresponde(ItemLista i) {
      if (filtro != 'todos' && i.status != filtro) return false;
      if (q.isEmpty) return true;
      final texto = [
        i.chave,
        i.marcaModelo,
        i.secretaria,
        i.veiculo?.campo('patrimonio') ??
            i.vistoria?.cadastro['patrimonio'] ??
            '',
        i.veiculo?.campo('placa') ?? i.vistoria?.cadastro['placa'] ?? '',
        i.veiculo?.campo('tipo') ?? i.vistoria?.cadastro['tipo'] ?? '',
      ].join(' ');
      return _normalizar(texto).contains(q);
    }

    return itens.where(corresponde).toList()
      ..sort((a, b) => a.chave.compareTo(b.chave));
  }

  // ---------------------------------------------------------------- criação --
  Future<void> _gravar(
    DatabaseExecutor t,
    Vistoria v, {
    int? ordem,
    int? veiculoId,
  }) async {
    ordem ??=
        (await t.query(
              'vistorias',
              columns: ['ordem'],
              where: 'uuid=?',
              whereArgs: [v.uuid],
            )).firstOrNull?['ordem']
            as int? ??
        await _proximaOrdem(t);
    await t.insert('vistorias', {
      'uuid': v.uuid,
      'id_local': v.idLocal,
      'veiculo_id': veiculoId ?? v.veiculoId,
      'estado': v.estado.name,
      'ordem': ordem,
      'dados': jsonEncode(v.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> _proximaOrdem(DatabaseExecutor t) async =>
      ((await t.rawQuery(
            'SELECT COALESCE(MAX(ordem), 0) + 1 AS n FROM vistorias',
          )).first['n']
          as int);

  /// Última vistoria deste veículo que este celular tentou entregar.
  Future<String?> _anterior(
    DatabaseExecutor t, {
    int? veiculoId,
    String? chave,
  }) async {
    final todas = await _vistorias(
      t,
      onde: veiculoId == null ? null : 'veiculo_id=? OR id_local=?',
      args: veiculoId == null ? null : [veiculoId, veiculoId],
    );
    for (final v in todas.reversed) {
      final mesma =
          veiculoId != null || (v.veiculoId == null && v.chave == chave);
      if (mesma && (v.tentada || v.estado == EstadoVistoria.entregue)) {
        return v.uuid;
      }
    }
    return null;
  }

  /// Com [complemento], refaz só o que a conferência devolveu, partindo dos dados atuais.
  Future<Vistoria> iniciarOuAbrir(
    int idLocal,
    Usuario u, {
    bool complemento = false,
  }) => _db.transaction((t) async {
    final existente = await _aberta(t, idLocal);
    if (existente != null) return existente;
    final cfg = await _configObrigatoria(t);
    final linhas = await t.query(
      'veiculos',
      where: 'id=?',
      whereArgs: [idLocal],
    );
    if (linhas.isEmpty) {
      throw RegraVioladaErro('Veículo não encontrado no celular.');
    }
    final veiculo = _veiculoDe(linhas.first);
    final v = Vistoria(
      uuid: _uuid.v4(),
      idLocal: veiculo.id,
      veiculoId: veiculo.id,
      ident: veiculo.ident,
      chave: veiculo.chave,
      baseId: cfg.baseId,
      baseVersao: veiculo.versao,
      anterior: await _anterior(t, veiculoId: veiculo.id),
      cadastroOriginal: veiculo.cadastro,
      cadastro: veiculo.cadastro,
      vistoriadorNome: u.nome,
      vistoriadorMatricula: u.matricula,
    )..inicio = dataHora(_agora());
    if (complemento) {
      v.complemento.addAll(veiculo.devolvidas);
      v.dados.addAll({for (final c in camposVistoria) c: veiculo.campo(c)});
      final itens = veiculo.dados['itens_obj'] as Map?;
      if (itens != null) {
        v.itens = {for (final e in itens.entries) '${e.key}': e.value == true};
      }
      v.roteiro = (veiculo.dados['roteiro_obj'] as Map?)
          ?.cast<String, Object?>();
    }
    await _gravar(t, v);
    return v;
  });

  Future<Vistoria> novoVeiculo(Map<String, String> campos, Usuario u) =>
      _db.transaction((t) async {
        final cfg = await _configObrigatoria(t);
        final falta = faltaNaPosse(campos);
        if (falta != null) throw RegraVioladaErro(falta);
        limparPosse(campos);
        final chave = calcularChave(
          campos['placa'] ?? '',
          campos['patrimonio'] ?? '',
        );
        if (chave.isEmpty) {
          throw RegraVioladaErro('Informe a placa ou o nº de patrimônio.');
        }
        final naLista = [
          for (final l in await t.query('veiculos')) _veiculoDe(l).chave,
        ];
        final pendentes = [
          for (final v in await _vistorias(t, onde: "estado<>'entregue'"))
            v.chave,
        ];
        if (naLista.contains(chave) || pendentes.contains(chave)) {
          throw RegraVioladaErro(
            'Já existe um veículo com a identificação $chave.',
          );
        }
        final v = Vistoria(
          uuid: _uuid.v4(),
          idLocal: -_agora().microsecondsSinceEpoch,
          chave: chave,
          baseId: cfg.baseId,
          anterior: await _anterior(t, chave: chave),
          cadastroOriginal: {},
          cadastro: {for (final e in campos.entries) e.key: e.value.trim()},
          vistoriadorNome: u.nome,
          vistoriadorMatricula: u.matricula,
        )..inicio = dataHora(_agora());
        await _gravar(t, v);
        return v;
      });

  // -------------------------------------------------------------- alterações --
  /// Aplica a mudança sobre o registro atual (nunca sobre uma cópia antiga da tela).
  /// Depois de uma tentativa de envio, a vistoria alterada ganha um uuid novo: o computador
  /// pode já ter a antiga, e a mudança não pode sumir.
  Future<Vistoria> _mudar(
    String uuid,
    void Function(Vistoria v) mudanca,
  ) async {
    final apagar = <String>[];
    final resultado = await _db.transaction((t) async {
      final r = await _vistorias(t, onde: 'uuid=?', args: [uuid]);
      if (r.isEmpty) {
        throw RegraVioladaErro(
          'Vistoria não encontrada. Volte à lista e abra de novo.',
        );
      }
      var v = r.first;
      if (v.estado == EstadoVistoria.entregue) {
        throw RegraVioladaErro('Esta vistoria já foi enviada ao computador.');
      }
      if (v.tentada) {
        final antiga = v.uuid;
        final copia = v.toJson()
          ..['uuid'] = _uuid.v4()
          ..['anterior'] = antiga
          ..['tentada'] = false
          ..['erro'] = null
          ..['fotos'] = [
            for (final f in v.fotos) f.toJson()..['uuid'] = _uuid.v4(),
          ];
        v = Vistoria.fromJson(
          (jsonDecode(jsonEncode(copia)) as Map).cast<String, Object?>(),
        );
        await t.delete('vistorias', where: 'uuid=?', whereArgs: [antiga]);
      }
      final antes = {for (final f in v.fotos) f.arquivo};
      mudanca(v);
      apagar.addAll(antes.difference({for (final f in v.fotos) f.arquivo}));
      await _gravar(t, v);
      return v;
    });
    await _apagarSemUso(apagar);
    return resultado;
  }

  Future<int> _apagarSemUso(Iterable<String> nomes) async {
    if (nomes.isEmpty) return 0;
    final emUso = {
      for (final v in await _vistorias(_db))
        for (final f in v.fotos) f.arquivo,
    };
    var apagados = 0;
    for (final nome in nomes) {
      final arquivo = File('${pastaFotos.path}/$nome');
      if (!emUso.contains(nome) && arquivo.existsSync()) {
        arquivo.deleteSync();
        apagados++;
      }
    }
    return apagados;
  }

  Future<Vistoria> salvarFormulario(
    String uuid, {
    Map<String, String>? dados,
    Map<String, bool>? itens,
    Map<String, Object?>? roteiro,
    Map<String, String>? cadastro,
    double? lat,
    double? lon,
    double? acc,
  }) async {
    final cfg = await _configObrigatoria(_db);
    return _mudar(uuid, (v) {
      if (dados != null) {
        v.dados.addAll(dados);
        // o formulário completo diz também se há roteiro de implemento
        v.roteiro = roteiro;
        final ids = {for (final e in cfg.etapasDe(v)) e.id};
        if (v.fotos.any((f) => !ids.contains(f.etapa))) {
          throw RegraVioladaErro(
            'Há fotos de etapas que este tipo não tem. Descarte a vistoria e comece de novo.',
          );
        }
        v.puladas.removeWhere((e) => !ids.contains(e));
      }
      if (itens != null) v.itens = itens;
      if (cadastro != null) {
        v.cadastro.addAll(cadastro);
        final falta = faltaNaPosse(v.cadastro);
        if (falta != null) throw RegraVioladaErro(falta);
        limparPosse(v.cadastro);
        final chave = calcularChave(
          v.cadastro['placa'] ?? '',
          v.cadastro['patrimonio'] ?? '',
        );
        if (chave.isNotEmpty) v.chave = chave;
      }
      if (lat != null) {
        v.lat = lat;
        v.lon = lon;
        v.acc = acc;
      }
      // uma vistoria concluída só volta a ficar em andamento se a correção a deixar incompleta
      if (v.estado != EstadoVistoria.concluida ||
          erroParaConcluir(cfg, v) != null) {
        v.estado = EstadoVistoria.andamento;
      }
    });
  }

  Future<Vistoria> adicionarFoto(
    String uuid, {
    required String etapa,
    required String arquivo,
    String legenda = '',
    String? quando,
    double? lat,
    double? lon,
    double? acc,
  }) async {
    final cfg = await _configObrigatoria(_db);
    return _mudar(uuid, (v) {
      final definicao = cfg.etapasDe(v).firstWhere((e) => e.id == etapa);
      if (!definicao.multi) v.fotos.removeWhere((f) => f.etapa == etapa);
      final seq =
          v.fotos
              .where((f) => f.etapa == etapa)
              .fold(0, (m, f) => f.seq > m ? f.seq : m) +
          1;
      v.fotos.add(
        Foto(
          uuid: _uuid.v4(),
          etapa: etapa,
          seq: seq,
          arquivo: arquivo,
          legenda: legenda,
          quando: quando ?? dataHora(_agora()),
          lat: lat,
          lon: lon,
          acc: acc,
        ),
      );
      v.puladas.remove(etapa);
      if (definicao.avarias) v.semAvarias = false;
      v.estado = EstadoVistoria.andamento;
    });
  }

  /// A foto é identificada pela posição: o uuid muda se a vistoria for recriada.
  Future<Vistoria> apagarFoto(
    String uuid, {
    required String etapa,
    required int seq,
  }) => _mudar(uuid, (v) {
    v.fotos.removeWhere((f) => f.etapa == etapa && f.seq == seq);
    v.estado = EstadoVistoria.andamento;
  });

  Future<Vistoria> legendar(
    String uuid, {
    required String etapa,
    required int seq,
    required String legenda,
  }) => _mudar(uuid, (v) {
    for (final f in v.fotos) {
      if (f.etapa == etapa && f.seq == seq) f.legenda = legenda;
    }
  });

  Future<Vistoria> pularEtapa(String uuid, String etapa) => _mudar(uuid, (v) {
    v.puladas.add(etapa);
    v.estado = EstadoVistoria.andamento;
  });

  Future<Vistoria> semAvarias(String uuid) => _mudar(uuid, (v) {
    if (v.fotos.any((f) => f.etapa == 'avarias')) {
      throw RegraVioladaErro('Já existem fotos de avarias para este veículo.');
    }
    v.semAvarias = true;
    v.estado = EstadoVistoria.andamento;
  });

  Future<Vistoria> refazerEtapa(String uuid, String etapa) => _mudar(uuid, (v) {
    v.fotos.removeWhere((f) => f.etapa == etapa);
    v.puladas.remove(etapa);
    if (etapa == 'avarias') v.semAvarias = false;
    v.estado = EstadoVistoria.andamento;
  });

  Future<Vistoria> concluir(
    String uuid, {
    Map<String, Object?>? assinaturas,
  }) async {
    final cfg = await _configObrigatoria(_db);
    final atual = await vistoria(uuid);
    if (atual != null && atual.estado == EstadoVistoria.concluida) return atual;
    return _mudar(uuid, (v) {
      final erro = erroParaConcluir(cfg, v);
      if (erro != null) throw RegraVioladaErro(erro);
      v.estado = EstadoVistoria.concluida;
      v.fim = dataHora(_agora());
      v.assinaturas = assinaturas;
    });
  }

  Future<Vistoria> refazerTudo(String uuid) => _mudar(uuid, (v) {
    v.fotos.clear();
    v.dados.clear();
    v.itens = null;
    v.roteiro = null;
    v.puladas.clear();
    v.complemento.clear();
    v.assinaturas = null;
    v.semAvarias = false;
    v.inicio = dataHora(_agora());
    v.fim = v.lat = v.lon = v.acc = null;
    v.estado = EstadoVistoria.andamento;
  });

  /// Desiste de uma vistoria ainda não entregue: apaga dados e fotos deste celular.
  Future<void> descartar(String uuid) async {
    final apagar = <String>[];
    await _db.transaction((t) async {
      final r = await _vistorias(t, onde: 'uuid=?', args: [uuid]);
      if (r.isEmpty) return;
      final v = r.first;
      if (v.estado == EstadoVistoria.entregue) {
        throw RegraVioladaErro('Esta vistoria já foi enviada ao computador.');
      }
      apagar.addAll([for (final f in v.fotos) f.arquivo]);
      if (v.tentada) {
        // o computador pode tê-la recebido: fica o vínculo para a próxima não virar conflito
        v
          ..fotos.clear()
          ..estado = EstadoVistoria.entregue
          ..resultado = 'descartada'
          ..entregueEm = dataHora(_agora());
        await _gravar(t, v);
      } else {
        await t.delete('vistorias', where: 'uuid=?', whereArgs: [uuid]);
      }
    });
    await _apagarSemUso(apagar);
  }

  Future<Resumo> resumo(DateTime hoje) async {
    final r = Resumo();
    final secretarias = <String, ResumoSecretaria>{};
    for (final item in await listar()) {
      r.total++;
      final nome = item.secretaria.isEmpty
          ? '(sem secretaria)'
          : item.secretaria;
      final s = secretarias.putIfAbsent(nome, () => ResumoSecretaria(nome));
      s.total++;
      if (item.status == 'concluido') {
        r.concluidos++;
        s.feitos++;
      } else if (item.status == 'em_andamento') {
        r.emAndamento++;
      } else {
        r.pendentes++;
      }
      if (item.alertas.contains('pendencia_grave')) r.graves++;
    }
    final dia = dataHora(hoje).substring(0, 10);
    for (final v in await _vistorias(_db)) {
      if (v.estado == EstadoVistoria.concluida) r.aguardandoEnvio++;
      if (v.estado != EstadoVistoria.andamento &&
          v.resultado != 'descartada' &&
          (v.fim ?? '').startsWith(dia)) {
        r.feitasHoje++;
      }
    }
    r.porSecretaria = secretarias.values.toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    return r;
  }

  // ------------------------------------------------------------------ fotos --
  Future<List<Foto>> fotosPorPreparar() async => [
    for (final v in await _vistorias(_db, onde: "estado<>'entregue'"))
      for (final f in v.fotos)
        if (!f.pronta) f,
  ];

  /// Devolve false se a foto não existe mais (foi apagada ou refeita).
  Future<bool> atualizarFoto(String fotoUuid, void Function(Foto f) mudanca) =>
      _db.transaction((t) async {
        for (final v in await _vistorias(t)) {
          for (final f in v.fotos) {
            if (f.uuid == fotoUuid) {
              mudanca(f);
              await _gravar(t, v);
              return true;
            }
          }
        }
        return false;
      });

  // ------------------------------------------------------------------ envio --
  Future<void> _atualizar(String uuid, void Function(Vistoria v) mudanca) =>
      _db.transaction((t) async {
        final r = await _vistorias(t, onde: 'uuid=?', args: [uuid]);
        if (r.isEmpty) return;
        mudanca(r.first);
        await _gravar(t, r.first);
      });

  Future<void> marcarTentativa(String uuid) =>
      _atualizar(uuid, (v) => v.tentada = true);

  /// Numa só transação: confere que continua concluída e com as fotos prontas, marca a
  /// tentativa e devolve o que será entregue. Edições posteriores ganham uuid novo.
  Future<Vistoria?> reservarParaEnvio(String uuid) => _db.transaction((
    t,
  ) async {
    final r = await _vistorias(t, onde: 'uuid=?', args: [uuid]);
    if (r.isEmpty) return null;
    final v = r.first;
    if (v.estado != EstadoVistoria.concluida || v.fotos.any((f) => !f.pronta)) {
      return null;
    }
    v.tentada = true;
    await _gravar(t, v);
    return v;
  });

  Future<void> registrarErro(String uuid, String mensagem) =>
      _atualizar(uuid, (v) => v.erro = mensagem);

  Future<void> marcarEntregue(
    String uuid, {
    required String estado,
    int? veiculoId,
    String? versao,
  }) => _db.transaction((t) async {
    final r = await _vistorias(t, onde: 'uuid=?', args: [uuid]);
    if (r.isEmpty) return;
    final v = r.first
      ..estado = EstadoVistoria.entregue
      ..tentada = true
      ..resultado = estado
      ..erro = null
      ..entregueEm = dataHora(_agora());
    await _gravar(t, v, veiculoId: veiculoId);
    final id = veiculoId ?? v.veiculoId;
    if (estado != 'aplicada' || id == null) return;
    // reflete na lista até o próximo download
    final linhas = await t.query('veiculos', where: 'id=?', whereArgs: [id]);
    final dados = linhas.isEmpty
        ? <String, Object?>{'id': id, ...v.cadastro, 'origem': 'campo'}
        : _veiculoDe(linhas.first).dados;
    dados.addAll({'chave': v.chave, 'status': 'concluido', 'versao': versao});
    await t.insert('veiculos', {
      'id': id,
      'dados': jsonEncode(dados),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  });

  /// Apaga as fotos de vistorias entregues há mais de 7 dias. Devolve quantos arquivos.
  Future<int> limparFotosAntigas(DateTime agora) async {
    final limite = dataHora(agora.subtract(const Duration(days: 7)));
    final apagar = <String>[];
    await _db.transaction((t) async {
      for (final v in await _vistorias(t, onde: "estado='entregue'")) {
        if (v.fotos.isEmpty || (v.entregueEm ?? '').compareTo(limite) >= 0) {
          continue;
        }
        apagar.addAll([for (final f in v.fotos) f.arquivo]);
        v.fotos.clear();
        await _gravar(t, v);
      }
    });
    return _apagarSemUso(apagar);
  }
}
