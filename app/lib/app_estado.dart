/// Estado compartilhado pelas telas.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'dados/repositorio.dart';
import 'dominio/modelos.dart';
import 'rede/api.dart';
import 'rede/pareamento.dart';
import 'servicos/aparelho.dart';
import 'servicos/fotos.dart';
import 'sessao/autenticacao.dart';

/// Abaixo disso a câmera não abre; abaixo do aviso, o app alerta.
const espacoMinimo = 200 * 1024 * 1024;
const espacoDeAviso = 2 * 1024 * 1024 * 1024;

class AppEstado extends ChangeNotifier {
  AppEstado({
    required this.repo,
    required this.fila,
    required this.cofre,
    required this.aparelho,
    Autenticacao? autenticacao,
  }) {
    auth =
        autenticacao ?? Autenticacao(cofre, (m, s) => criarApi().login(m, s));
  }

  final Repositorio repo;
  final FilaDeFotos fila;
  final Cofre cofre;
  final Aparelho aparelho;
  late final Autenticacao auth;

  Pareamento? pareamento;
  Config? config;
  int pendentes = 0;

  Usuario? get usuario => auth.atual;

  File get brasao => File('${repo.pastaFotos.parent.path}/brasao.png');

  Api criarApi({String? token}) {
    final par = pareamento;
    if (par == null) throw SemConexao();
    return Api(par, token: token);
  }

  /// Conexão com o token do usuário atual.
  Future<Api> apiDoUsuario() async {
    final u = usuario;
    final token = u == null ? null : await auth.token(u);
    if (token == null) throw SessaoExpirada();
    return criarApi(token: token);
  }

  Future<void> carregar() async {
    final texto = await cofre.ler('pareamento');
    try {
      pareamento = texto == null
          ? null
          : Pareamento.fromJson(
              (jsonDecode(texto) as Map).cast<String, Object?>(),
            );
    } catch (_) {
      pareamento = null; // salvo estragado ou inseguro: ler o QR Code de novo
    }
    await auth.carregar();
    await atualizar();
  }

  /// Relê o que mudou no banco e redesenha as telas.
  Future<void> atualizar() async {
    config = await repo.config();
    pendentes = await repo.totalPendentes();
    notifyListeners();
  }

  Future<void> salvarPareamento(Pareamento novo) async {
    pareamento = novo;
    await cofre.gravar('pareamento', jsonEncode(novo.toJson()));
    notifyListeners();
  }

  Future<void> entrar(String matricula, String senha) async {
    await auth.entrar(matricula, senha);
    try {
      await atualizarLista();
    } catch (_) {
      // sem computador por perto, vale a lista que já está no celular
    }
    await atualizar();
  }

  Future<void> sair() async {
    await auth.sair();
    notifyListeners();
  }

  /// Baixa a lista de veículos e o brasão. Lança os erros da conexão.
  Future<void> atualizarLista() async {
    final api = await apiDoUsuario();
    try {
      final dados = await api.dados();
      await repo.salvarDownload(dados);
      await auth.atualizarAcesso(dados['usuario']);
      final rota = (dados['organizacao'] as Map?)?['brasao_url'];
      if (rota is String) {
        try {
          await brasao.writeAsBytes(await api.baixar(rota), flush: true);
        } catch (_) {
          // o brasão é só enfeite
        }
      }
    } finally {
      api.fechar();
      await atualizar();
    }
  }

  /// Preenchido quando uma foto não pôde ser guardada.
  String? avisoFoto;

  /// Abre a câmera e guarda a foto na etapa. Null se o usuário cancelar.
  /// [camera] substitui a do celular (a do app, com guia).
  Future<Vistoria?> tirarFoto(
    String vistoria,
    String etapa, {
    Future<File?> Function()? camera,
  }) async {
    final contexto = {'vistoria': vistoria, 'etapa': etapa};
    final arquivo = await _fotografar(contexto, camera);
    if (arquivo == null) return null;
    final v = await _guardarFoto(arquivo, vistoria, etapa);
    await cofre.apagar('camera');
    return v;
  }

  Future<File?> _fotografar(
    Map<String, String> contexto, [
    Future<File?> Function()? camera,
  ]) async {
    await recuperarFotoPerdida(); // uma anterior que não coube não pode ser esquecida
    final livres = await aparelho.bytesLivres();
    if (livres != null && livres < espacoMinimo) {
      throw RegraVioladaErro(
        'Pouco espaço no celular. Libere espaço antes de tirar mais fotos.',
      );
    }
    // se o Android encerrar o app com a câmera aberta, é assim que a foto volta ao lugar
    await cofre.gravar('camera', jsonEncode(contexto));
    final arquivo = await (camera ?? aparelho.tirarFoto)();
    if (arquivo == null) {
      await cofre.apagar('camera');
      return null;
    }
    // o caminho fica anotado até a foto estar guardada
    await cofre.gravar(
      'camera',
      jsonEncode({...contexto, 'arquivo': arquivo.path}),
    );
    return arquivo;
  }

  Future<void> _apagarDaCamera(File arquivo) async {
    try {
      await arquivo.delete(); // a cópia da câmera já está guardada
    } on FileSystemException {
      // fica no cache do sistema
    }
  }

  Future<Vistoria> _guardarFoto(
    File arquivo,
    String vistoria,
    String etapa,
  ) async {
    final gps = aparelho.posicao;
    final v = await fila.receber(
      arquivo,
      vistoria: vistoria,
      etapa: etapa,
      lat: gps?.lat,
      lon: gps?.lon,
      acc: gps?.acc,
    );
    await _apagarDaCamera(arquivo);
    processarFotos();
    return v;
  }

  Future<void> recuperarFotoPerdida() async {
    final texto = await cofre.ler('camera');
    if (texto == null) return;
    final contexto = (jsonDecode(texto) as Map).cast<String, Object?>();
    final anotado = contexto['arquivo'] as String?;
    File? arquivo = anotado != null && File(anotado).existsSync()
        ? File(anotado)
        : null;
    try {
      arquivo ??= await aparelho.recuperarFoto();
      if (arquivo != null) {
        await cofre.gravar(
          'camera',
          jsonEncode({...contexto, 'arquivo': arquivo.path}),
        );
        await _guardarFoto(
          arquivo,
          '${contexto['vistoria']}',
          '${contexto['etapa']}',
        );
      }
      avisoFoto = null;
      await cofre.apagar('camera');
    } on RegraVioladaErro catch (e) {
      // a vistoria não existe mais ou já foi enviada: não há onde colocar
      avisoFoto = 'Uma foto não pôde ser guardada: ${e.mensagem}';
      await cofre.apagar('camera');
    } catch (e) {
      debugPrint('Foto não recuperada: $e');
      avisoFoto =
          'Uma foto ainda não pôde ser guardada. Libere espaço no celular e abra o aplicativo de novo.';
    }
    notifyListeners();
  }

  /// Prepara as fotos para o envio sem segurar a tela.
  Future<void> processarFotos() async {
    try {
      await fila.processarPendentes();
    } catch (e) {
      debugPrint('Fotos pendentes: $e');
    }
  }
}
