/// Entrega as vistorias concluídas ao computador. Pode ser repetido à vontade.
library;

import 'dart:io';

import '../dados/repositorio.dart';
import '../dominio/modelos.dart';
import '../dominio/regras.dart';
import '../servicos/fotos.dart';
import 'api.dart';

enum ResultadoEnvio { aplicada, emRevisao, falhou }

class Progresso {
  Progresso(
    this.atual,
    this.total,
    this.chave, {
    this.resultado,
    this.mensagem,
  });
  final int atual, total;
  final String chave;
  final ResultadoEnvio? resultado; // null enquanto envia
  final String? mensagem;
}

class Sincronizador {
  Sincronizador(this._repo, this._fila, this._api, {this.aoBaixar});

  /// Chamado com o que o computador mandou junto da lista (usuário e acesso).
  final Future<void> Function(Map<String, Object?> dados)? aoBaixar;

  final Repositorio _repo;
  final FilaDeFotos _fila;
  final Api _api;

  /// Sem conexão ou sessão expirada interrompem tudo, sem marcar falha em nenhuma vistoria.
  Stream<Progresso> enviarTudo() async* {
    await _fila.processarPendentes();
    final pendentes = await _repo.pendentesDeEnvio();
    var n = 0;
    for (final v in pendentes) {
      n++;
      yield Progresso(n, pendentes.length, v.chave);
      try {
        final estado = await _enviar(v.uuid);
        if (estado == null) {
          yield Progresso(
            n,
            pendentes.length,
            v.chave,
            resultado: ResultadoEnvio.falhou,
            mensagem:
                'Foi alterada durante o envio ou há fotos sendo preparadas. Envie de novo.',
          );
          continue;
        }
        yield Progresso(
          n,
          pendentes.length,
          v.chave,
          resultado: estado == 'aplicada'
              ? ResultadoEnvio.aplicada
              : ResultadoEnvio.emRevisao,
        );
      } on ErroServidor catch (e) {
        yield await _falha(v, n, pendentes.length, e.mensagem);
      } on FileSystemException {
        yield await _falha(
          v,
          n,
          pendentes.length,
          'Uma foto desta vistoria não foi encontrada no celular.',
        );
      } on RegraVioladaErro catch (e) {
        yield await _falha(v, n, pendentes.length, e.mensagem);
      }
    }
    await atualizarLista();
  }

  Future<Progresso> _falha(
    Vistoria v,
    int n,
    int total,
    String mensagem,
  ) async {
    await _repo.registrarErro(v.uuid, mensagem);
    return Progresso(
      n,
      total,
      v.chave,
      resultado: ResultadoEnvio.falhou,
      mensagem: mensagem,
    );
  }

  /// Quantas pendentes vieram de uma lista que não é a deste computador (ou de antes de zerar).
  Future<int> deOutroBanco() async {
    final pendentes = await _repo.pendentesDeEnvio();
    if (pendentes.isEmpty) return 0;
    final base = (await _api.dados())['base_id'];
    return pendentes.where((v) => v.baseId != base).length;
  }

  /// Devolve o estado final no computador; null se ela deixou de poder ser enviada.
  Future<String?> _enviar(String uuid) async {
    final v = await _repo.reservarParaEnvio(uuid);
    if (v == null) return null;
    final dados = manifesto(v);

    var r = await _api.registrar(dados);
    if (r['estado'] == 'recebendo') {
      await _enviarFotos(v, r['faltam'] as List);
      try {
        r = await _api.finalizar(uuid);
      } on ErroServidor catch (e) {
        if (e.codigo != 400) rethrow;
        // falta alguma foto (repete uma vez) ou os dados foram recusados?
        r = await _api.registrar(dados);
        if (r['estado'] == 'recebendo') {
          final faltam = r['faltam'] as List;
          if (faltam.isEmpty) rethrow;
          await _enviarFotos(v, faltam);
          r = await _api.finalizar(uuid);
        }
      }
    }
    final estado = '${r['estado']}';
    await _repo.marcarEntregue(
      uuid,
      estado: estado,
      veiculoId: r['veiculo_id'] as int?,
      versao: r['versao'] as String?,
    );
    return estado;
  }

  Future<void> _enviarFotos(Vistoria v, List<Object?> faltam) async {
    for (final foto in v.fotos.where((f) => faltam.contains(f.uuid))) {
      await _api.enviarFoto(v.uuid, foto.uuid, _repo.arquivoDe(foto));
    }
  }

  Future<void> atualizarLista() async {
    final dados = await _api.dados();
    await _repo.salvarDownload(dados);
    await aoBaixar?.call(dados);
    await _repo.limparFotosAntigas(DateTime.now());
  }
}
