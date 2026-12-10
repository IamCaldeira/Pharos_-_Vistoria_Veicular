/// Tela inicial de quem não faz vistoria (gestores, consulta).
library;

import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../componentes.dart';
import '../menu.dart';
import '../tema.dart';
import 'ajustes.dart';
import 'vistoria.dart' show confirmar;

class TelaInicio extends StatefulWidget {
  const TelaInicio(this.estado, {super.key});
  final AppEstado estado;

  @override
  State<TelaInicio> createState() => _TelaInicioState();
}

class _TelaInicioState extends State<TelaInicio> {
  String? _erro;
  bool _ocupado = false;

  AppEstado get estado => widget.estado;

  void _abrir(Widget tela) => Navigator.of(context).push(rota(context, tela));

  Future<void> _sair() async {
    if (await confirmar(context, 'Sair?', 'Sair')) await estado.sair();
  }

  Future<void> _atualizar() async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await estado.atualizarLista();
    } catch (_) {
      _erro = 'Não foi possível falar com o computador. Confira o Wi-Fi.';
    }
    if (mounted) setState(() => _ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    final u = estado.usuario;
    return Scaffold(
      drawer: MenuLateral(
        estado: estado,
        aoAbrir: _abrir,
        aoEnviar: () {},
        aoAjustar: () => _abrir(TelaAjustes(estado)),
        aoSair: _sair,
      ),
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            tooltip: 'Abrir menu',
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: const Text('Pharos'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Icon(Icons.lock_outline, size: 56, color: corMarca),
          const SizedBox(height: 16),
          const Text(
            'Seu usuário não tem módulos para usar no celular. Use o painel no computador.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 8),
          Text(
            '${u?.nome ?? ''} · Mat. ${u?.matricula ?? ''}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: corTextoSuave),
          ),
          const SizedBox(height: 24),
          if (estado.pendentes > 0)
            Aviso(
              'Há ${estado.pendentes} vistoria(s) guardada(s) neste celular. '
              'Quem tem acesso à vistoria precisa entrar para enviar.',
            ),
          if (_erro != null) Aviso(_erro!, tom: Tom.erro),
          OutlinedButton.icon(
            onPressed: _ocupado ? null : _atualizar,
            icon: const Icon(Icons.refresh),
            label: const Text('Atualizar meu acesso'),
          ),
        ],
      ),
    );
  }
}
