/// Senha, computador, lista e saída.
library;

import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../componentes.dart';
import 'pareamento_tela.dart';
import 'vistoria.dart';

class TelaAjustes extends StatefulWidget {
  const TelaAjustes(this.estado, {super.key});
  final AppEstado estado;

  @override
  State<TelaAjustes> createState() => _TelaAjustesState();
}

class _TelaAjustesState extends State<TelaAjustes> {
  final _atual = TextEditingController(),
      _nova = TextEditingController(),
      _repetida = TextEditingController();
  String? _mensagem;
  Tom _tom = Tom.ok;
  bool _ocupado = false;

  AppEstado get estado => widget.estado;

  @override
  void dispose() {
    _atual.dispose();
    _nova.dispose();
    _repetida.dispose();
    super.dispose();
  }

  Future<void> _executar(Future<String> Function() acao) async {
    setState(() {
      _ocupado = true;
      _mensagem = null;
    });
    try {
      final ok = await acao();
      _tom = Tom.ok;
      _mensagem = ok;
    } catch (e) {
      _tom = Tom.erro;
      _mensagem = '$e';
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _trocarSenha() => _executar(() async {
    if (_nova.text.length < 4) {
      throw 'A nova senha precisa ter pelo menos 4 caracteres.';
    }
    if (_nova.text != _repetida.text) throw 'As senhas novas não conferem.';
    final api = await estado.apiDoUsuario();
    try {
      await api.trocarSenha(_atual.text, _nova.text);
    } finally {
      api.fechar();
    }
    await estado.auth.senhaTrocada(estado.usuario!, _nova.text);
    _atual.clear();
    _nova.clear();
    _repetida.clear();
    return 'Senha alterada.';
  });

  Future<void> _atualizarLista() => _executar(() async {
    await estado.atualizarLista();
    return 'Lista atualizada.';
  });

  Future<void> _outroComputador() async {
    await estado.atualizar();
    if (!mounted) return;
    final n = estado.pendentes;
    if (n > 0 &&
        !await confirmar(
          context,
          'Há $n vistoria(s) ainda não enviada(s). Elas devem ir para o computador de onde veio a lista. '
              'Envie antes de conectar a outro. Continuar mesmo assim?',
          'Continuar',
        )) {
      return;
    }
    if (mounted) {
      await Navigator.of(
        context,
      ).push(rota(context, TelaPareamento(estado, trocando: true)));
    }
  }

  Future<void> _sair() async {
    await estado.atualizar();
    if (!mounted) return;
    final n = estado.pendentes;
    final pergunta = n == 0
        ? 'Sair?'
        : 'Há $n vistoria(s) para enviar. Elas continuam salvas no celular. Sair?';
    if (!await confirmar(context, pergunta, 'Sair')) return;
    await estado.sair();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget _senha(TextEditingController c, String rotulo) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: c,
      obscureText: true,
      decoration: InputDecoration(labelText: rotulo),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ajustes')),
    body: SafeArea(
      child: Rolagem(
        children: [
          Text(
            '${estado.usuario?.nome ?? ''} · Mat. ${estado.usuario?.matricula ?? ''}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          if (_mensagem != null) Aviso(_mensagem!, tom: _tom),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _ocupado ? null : _atualizarLista,
            icon: const Icon(Icons.refresh),
            label: const Text('Atualizar lista de veículos'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _outroComputador,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Ler outro QR Code'),
          ),
          const SizedBox(height: 20),
          const Text(
            'Alterar minha senha (precisa do computador)',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _senha(_atual, 'Senha atual'),
          _senha(_nova, 'Nova senha'),
          _senha(_repetida, 'Repita a nova senha'),
          FilledButton(
            onPressed: _ocupado ? null : _trocarSenha,
            child: const Text('Salvar nova senha'),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: _sair,
            icon: const Icon(Icons.logout),
            label: const Text('Sair'),
          ),
        ],
      ),
    ),
  );
}
