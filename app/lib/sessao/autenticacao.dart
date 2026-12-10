/// Login com o computador por perto e, depois, sem ele.
///
/// O celular guarda só a verificação de senha (PBKDF2) de quem já entrou nele.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../dominio/modelos.dart';
import '../dominio/regras.dart';
import '../rede/api.dart';

class LoginRecusado implements Exception {
  LoginRecusado(this.mensagem);
  final String mensagem;
  @override
  String toString() => mensagem;
}

/// Armazenamento protegido do aparelho.
abstract class Cofre {
  Future<String?> ler(String chave);
  Future<void> gravar(String chave, String valor);
  Future<void> apagar(String chave);
}

class CofreSeguro implements Cofre {
  const CofreSeguro([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;

  @override
  Future<String?> ler(String chave) => _storage.read(key: chave);
  @override
  Future<void> gravar(String chave, String valor) =>
      _storage.write(key: chave, value: valor);
  @override
  Future<void> apagar(String chave) => _storage.delete(key: chave);
}

Future<String> _derivar(String senha, List<int> sal, int iteracoes) =>
    Isolate.run(() async {
      final chave = await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iteracoes,
        bits: 256,
      ).deriveKey(secretKey: SecretKey(utf8.encode(senha)), nonce: sal);
      return base64.encode(await chave.extractBytes());
    });

class Autenticacao {
  Autenticacao(
    this._cofre,
    this._loginOnline, {
    DateTime Function()? agora,
    this.iteracoes = 200000,
  }) : _agora = agora ?? DateTime.now;

  final Cofre _cofre;
  final Future<Sessao> Function(String matricula, String senha) _loginOnline;
  final DateTime Function() _agora;
  final int iteracoes;
  Usuario? _atual;

  Usuario? get atual => _atual;

  String _conta(String matricula) => 'conta:${chaveMatricula(matricula)}';
  String _erros(String matricula) => 'erros:${chaveMatricula(matricula)}';

  Future<Map<String, Object?>?> _ler(String chave) async {
    final texto = await _cofre.ler(chave);
    return texto == null
        ? null
        : (jsonDecode(texto) as Map).cast<String, Object?>();
  }

  Usuario _usuarioDe(Map<String, Object?> c) => Usuario.fromJson(c);

  Future<void> carregar() async {
    final matricula = await _cofre.ler('atual');
    final conta = matricula == null ? null : await _ler(_conta(matricula));
    _atual = conta == null ? null : _usuarioDe(conta);
  }

  Future<void> _guardar(Usuario u, String senha, String? token) async {
    final sorteio = Random.secure();
    final sal = [for (var i = 0; i < 16; i++) sorteio.nextInt(256)];
    await _cofre.gravar(
      _conta(u.matricula),
      jsonEncode({
        'nome': u.nome,
        'matricula': u.matricula,
        'perfil': u.perfil,
        'modulos': u.modulos,
        'token': token,
        'sal': base64.encode(sal),
        'iteracoes': iteracoes,
        'verificador': await _derivar(senha, sal, iteracoes),
      }),
    );
    await _cofre.apagar(_erros(u.matricula));
  }

  Future<Usuario> _definirAtual(Usuario u) async {
    await _cofre.gravar('atual', u.matricula);
    return _atual = u;
  }

  Future<Usuario> entrar(String matricula, String senha) async {
    if (chaveMatricula(matricula).isEmpty || senha.isEmpty) {
      throw LoginRecusado('Informe a matrícula e a senha.');
    }
    try {
      final sessao = await _loginOnline(matricula, senha);
      await _guardar(sessao.usuario, senha, sessao.token);
      return _definirAtual(sessao.usuario);
    } on ErroServidor catch (e) {
      // o computador recusou a senha ou o usuário: o acesso sem conexão deixa de valer
      if (e.codigo == 400) await _cofre.apagar(_conta(matricula));
      throw LoginRecusado(e.mensagem);
    } on SemConexao {
      return _entrarSemConexao(matricula, senha);
    } on CertificadoNaoConfere {
      // outra rede com o mesmo endereço: nada foi enviado
      return _entrarSemConexao(matricula, senha);
    }
  }

  Future<Usuario> _entrarSemConexao(String matricula, String senha) async {
    final conta = await _verificar(matricula, senha);
    return _definirAtual(_usuarioDe(conta));
  }

  /// Confere a senha com o que o celular guardou, bloqueando após 5 erros.
  Future<Map<String, Object?>> _verificar(
    String matricula,
    String senha,
  ) async {
    final conta = await _ler(_conta(matricula));
    if (conta == null) {
      throw LoginRecusado(
        'Sem conexão. Na primeira vez neste celular, entre com o computador por perto.',
      );
    }
    final tentativas = await _ler(_erros(matricula));
    final ate = DateTime.tryParse('${tentativas?['ate'] ?? ''}');
    if (ate != null && ate.isAfter(_agora())) {
      throw LoginRecusado(
        'Muitas tentativas erradas. Aguarde ${ate.difference(_agora()).inMinutes + 1} minuto(s).',
      );
    }
    final calculado = await _derivar(
      senha,
      base64.decode(conta['sal'] as String),
      conta['iteracoes'] as int,
    );
    if (calculado != conta['verificador']) {
      final n = ate != null ? 1 : ((tentativas?['n'] as int?) ?? 0) + 1;
      await _cofre.gravar(
        _erros(matricula),
        jsonEncode({
          'n': n,
          if (n >= 5)
            'ate': _agora().add(const Duration(minutes: 5)).toIso8601String(),
        }),
      );
      throw LoginRecusado('Matrícula ou senha incorretos.');
    }
    await _cofre.apagar(_erros(matricula));
    return conta;
  }

  /// O computador informa o acesso atual junto com a lista de veículos.
  Future<void> atualizarAcesso(Object? informado) async {
    final u = _atual;
    if (u == null || informado is! Map || informado['modulos'] is! List) return;
    if (chaveMatricula('${informado['matricula']}') !=
        chaveMatricula(u.matricula)) {
      return;
    }
    final conta = await _ler(_conta(u.matricula));
    if (conta == null) return;
    for (final c in ['nome', 'perfil', 'modulos']) {
      conta[c] = informado[c];
    }
    await _cofre.gravar(_conta(u.matricula), jsonEncode(conta));
    _atual = _usuarioDe(conta);
  }

  Future<String?> token(Usuario u) async =>
      (await _ler(_conta(u.matricula)))?['token'] as String?;

  Future<void> sair() async {
    await _cofre.apagar('atual');
    _atual = null;
  }

  /// O computador não reconhece mais a sessão (usuário desativado ou senha redefinida).
  Future<void> sessaoRecusada(Usuario u) async {
    await _cofre.apagar(_conta(u.matricula));
    await sair();
  }

  Future<void> senhaTrocada(Usuario u, String nova) async =>
      _guardar(u, nova, await token(u));
}
