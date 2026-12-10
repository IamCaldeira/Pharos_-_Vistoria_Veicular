/// Recebe fotos da câmera sem risco de perdê-las.
///
/// O celular não altera a foto: o selo é gravado pelo computador, só na cópia que ele guarda.
library;

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../dados/repositorio.dart';
import '../dominio/modelos.dart';

class FilaDeFotos {
  FilaDeFotos(this._repo);

  final Repositorio _repo;
  Future<void>? _rodando;

  File _na(String nome) => File('${_repo.pastaFotos.path}/$nome');

  /// Copia a foto para a área do app e registra na vistoria.
  Future<Vistoria> receber(
    File original, {
    required String vistoria,
    required String etapa,
    String legenda = '',
    DateTime? quando,
    double? lat,
    double? lon,
    double? acc,
  }) async {
    final nome = '${const Uuid().v4()}.jpg';
    final parte = await original.copy('${_repo.pastaFotos.path}/$nome.parte');
    await parte.rename(_na(nome).path);
    try {
      return await _repo.adicionarFoto(
        vistoria,
        etapa: etapa,
        arquivo: nome,
        legenda: legenda,
        quando: quando == null ? null : dataHora(quando),
        lat: lat,
        lon: lon,
        acc: acc,
      );
    } catch (_) {
      if (_na(nome).existsSync()) _na(nome).deleteSync();
      rethrow;
    }
  }

  /// Calcula hash e tamanho do que ainda falta; o computador confere o envio com eles.
  Future<void> processarPendentes() =>
      _rodando ??= _processar().whenComplete(() => _rodando = null);

  Future<void> _processar() async {
    final tentadas = <String>{};
    while (true) {
      final pendentes = (await _repo.fotosPorPreparar()).where(
        (f) => !tentadas.contains(f.uuid),
      );
      if (pendentes.isEmpty) return;
      final foto = pendentes.first;
      tentadas.add(foto.uuid);
      try {
        final bytes = await _na(foto.arquivo).readAsBytes();
        await _repo.atualizarFoto(foto.uuid, (f) {
          f.sha256 = sha256.convert(bytes).toString();
          f.tamanho = bytes.length;
          f.pronta = true;
        });
      } on FileSystemException {
        // arquivo ausente: continua pendente
      }
    }
  }
}
