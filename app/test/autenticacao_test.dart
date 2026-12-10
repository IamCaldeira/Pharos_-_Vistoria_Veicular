import 'package:app/dominio/modelos.dart';
import 'package:app/rede/api.dart';
import 'package:app/sessao/autenticacao.dart';
import 'package:flutter_test/flutter_test.dart';

class CofreNaMemoria implements Cofre {
  final dados = <String, String>{};
  @override
  Future<String?> ler(String chave) async => dados[chave];
  @override
  Future<void> gravar(String chave, String valor) async => dados[chave] = valor;
  @override
  Future<void> apagar(String chave) async => dados.remove(chave);
}

void main() {
  const vitor = Usuario(
    nome: 'Vitor',
    matricula: '22.222-2',
    perfil: 'vistoriador',
  );
  late CofreNaMemoria cofre;
  late DateTime agora;
  Object? falha; // o que o computador responde; null = aceita "certa123"

  Autenticacao criar() => Autenticacao(
    cofre,
    (matricula, senha) async {
      if (falha != null) throw falha!;
      if (senha != 'certa123') {
        throw ErroServidor(400, 'Matrícula ou senha incorretos.');
      }
      return Sessao('token-abc', vitor);
    },
    agora: () => agora,
    iteracoes: 1000,
  );

  setUp(() {
    cofre = CofreNaMemoria();
    agora = DateTime(2026, 11, 27, 8);
    falha = null;
  });

  Future<void> entrarOnlineUmaVez() async {
    await criar().entrar('222222', 'certa123');
    falha = SemConexao();
  }

  test('primeiro acesso sem conexão explica o que fazer', () async {
    falha = SemConexao();
    await expectLater(
      criar().entrar('222222', 'certa123'),
      throwsA(
        isA<LoginRecusado>().having(
          (e) => e.mensagem,
          'mensagem',
          contains('com o computador'),
        ),
      ),
    );
  });

  test(
    'depois de entrar conectado, entra sem conexão e continua logado',
    () async {
      await entrarOnlineUmaVez();
      final auth = criar();
      final u = await auth.entrar('22.222-2', 'certa123');
      expect(
        (u.nome, u.perfil, auth.atual?.matricula),
        ('Vitor', 'vistoriador', '22.222-2'),
      );
      expect(await auth.token(u), 'token-abc');

      final reaberto = criar();
      await reaberto.carregar();
      expect(reaberto.atual?.nome, 'Vitor');
      await reaberto.sair();
      expect(reaberto.atual, isNull);
      await criar().entrar(
        '222222',
        'certa123',
      ); // sair não apaga o acesso sem conexão
    },
  );

  test(
    'certificado diferente (outra rede) também permite entrar sem conexão',
    () async {
      await entrarOnlineUmaVez();
      falha = CertificadoNaoConfere();
      expect((await criar().entrar('222222', 'certa123')).nome, 'Vitor');
    },
  );

  test(
    'cinco senhas erradas sem conexão bloqueiam por 5 minutos, mesmo reabrindo',
    () async {
      await entrarOnlineUmaVez();
      for (var i = 0; i < 5; i++) {
        await expectLater(
          criar().entrar('222222', 'errada'),
          throwsA(isA<LoginRecusado>()),
        );
      }
      await expectLater(
        criar().entrar('222222', 'certa123'),
        throwsA(
          isA<LoginRecusado>().having(
            (e) => e.mensagem,
            'mensagem',
            contains('Aguarde'),
          ),
        ),
      );
      agora = agora.add(const Duration(minutes: 5, seconds: 1));
      expect((await criar().entrar('222222', 'certa123')).nome, 'Vitor');
    },
  );

  test('recusa do computador apaga o acesso sem conexão', () async {
    await entrarOnlineUmaVez();
    falha = ErroServidor(400, 'Matrícula ou senha incorretos.');
    await expectLater(
      criar().entrar('222222', 'certa123'),
      throwsA(isA<LoginRecusado>()),
    );
    falha = SemConexao();
    await expectLater(
      criar().entrar('222222', 'certa123'),
      throwsA(isA<LoginRecusado>()),
    );
  });

  test('bloqueio do computador (429) não apaga o acesso sem conexão', () async {
    await entrarOnlineUmaVez();
    falha = ErroServidor(429, 'Muitas tentativas erradas.');
    await expectLater(
      criar().entrar('222222', 'certa123'),
      throwsA(isA<LoginRecusado>()),
    );
    falha = SemConexao();
    await criar().entrar('222222', 'certa123');
  });

  test(
    'sessão recusada pelo computador exige entrar conectado de novo',
    () async {
      final auth = criar();
      final u = await auth.entrar('222222', 'certa123');
      await auth.sessaoRecusada(u);
      expect(auth.atual, isNull);
      expect(await auth.token(u), isNull);
      falha = SemConexao();
      await expectLater(
        criar().entrar('222222', 'certa123'),
        throwsA(isA<LoginRecusado>()),
      );
    },
  );

  test('a senha não é guardada e a troca vale sem conexão', () async {
    final auth = criar();
    final u = await auth.entrar('222222', 'certa123');
    expect(cofre.dados.values.join(), isNot(contains('certa123')));
    await auth.senhaTrocada(u, 'nova456');
    expect(cofre.dados.values.join(), isNot(contains('nova456')));
    falha = SemConexao();
    await expectLater(
      criar().entrar('222222', 'certa123'),
      throwsA(isA<LoginRecusado>()),
    );
    await criar().entrar('222222', 'nova456');
  });
}
