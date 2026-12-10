import 'dart:io';

import 'package:app/dados/repositorio.dart';
import 'package:app/rede/api.dart';
import 'package:app/rede/pareamento.dart';
import 'package:app/rede/sincronizador.dart';
import 'package:app/servicos/fotos.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'servidor.dart';

/// Um celular completo (banco, fotos, conexão) para os testes contra o servidor real.
class Celular {
  Celular._(this.pasta, this.repo, this.fila, this.api, this.sessao);

  final Directory pasta;
  final Repositorio repo;
  final FilaDeFotos fila;
  final Api api;
  final Sessao sessao;

  static Future<Celular> conectar(ServidorDeTeste servidor) async {
    final pasta = await Directory.systemTemp.createTemp('celular');
    final repo = await Repositorio.abrir(
      databaseFactoryFfi,
      '${pasta.path}/s.db',
      Directory('${pasta.path}/fotos'),
    );
    final api = Api(await Pareamento.lerQr(servidor.pareamento).confirmar());
    final sessao = await api.login(servidor.matricula, servidor.senha);
    await repo.salvarDownload(await api.dados());
    final fila = FilaDeFotos(repo);
    return Celular._(pasta, repo, fila, api, sessao);
  }

  Sincronizador sincronizadorCom(Api outra) => Sincronizador(repo, fila, outra);
  Sincronizador get sincronizador => sincronizadorCom(api);

  Future<String> _fotografar(String uuid, List<String> etapas) async {
    final cfg = (await repo.config())!;
    for (var i = 0; i < etapas.length; i++) {
      final im = img.Image(width: 160, height: 120);
      img.fill(im, color: img.ColorRgb8(30 + i * 20, 100, 120));
      final arquivo = File('${pasta.path}/camera.jpg')
        ..writeAsBytesSync(img.encodeJpg(im));
      await fila.receber(arquivo, vistoria: uuid, etapa: etapas[i]);
    }
    for (final e in cfg.etapas) {
      if (!etapas.contains(e.id)) await repo.pularEtapa(uuid, e.id);
    }
    return uuid;
  }

  Future<String> _concluir(
    String uuid,
    String situacao,
    List<String> etapas,
  ) async {
    await repo.salvarFormulario(uuid, dados: {'situacao': situacao});
    await _fotografar(uuid, etapas);
    return (await repo.concluir(uuid)).uuid;
  }

  Future<String> vistoriar(
    String chave, {
    String situacao = 'Em uso',
    List<String> etapas = const ['frente', 'traseira'],
  }) async {
    final item = (await repo.listar(busca: chave)).single;
    final v = await repo.iniciarOuAbrir(item.idLocal, sessao.usuario);
    return _concluir(v.uuid, situacao, etapas);
  }

  Future<String> vistoriarNovo(Map<String, String> campos) async {
    final v = await repo.novoVeiculo(campos, sessao.usuario);
    return _concluir(v.uuid, 'Em uso', const ['frente']);
  }

  Future<void> desligar() async {
    api.fechar();
    await repo.fechar();
    await pasta.delete(recursive: true);
  }
}
