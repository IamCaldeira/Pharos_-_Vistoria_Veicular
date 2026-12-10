import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../componentes.dart';
import '../tema.dart';
import 'pareamento_tela.dart';

class TelaLogin extends StatefulWidget {
  const TelaLogin(this.estado, {super.key});
  final AppEstado estado;

  @override
  State<TelaLogin> createState() => _TelaLoginState();
}

class _TelaLoginState extends State<TelaLogin> {
  final _matricula = TextEditingController(), _senha = TextEditingController();
  String? _erro;
  bool _ocupado = false;

  @override
  void dispose() {
    _matricula.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await widget.estado.entrar(_matricula.text, _senha.text);
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = widget.estado;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Entrada(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/logo.png'),
                  const SizedBox(height: 28),
                  if (estado.brasao.existsSync())
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Image.file(estado.brasao, height: 96),
                    ),
                  Text(
                    estado.config?.organizacao ?? 'Vistoria da frota',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: corMarca,
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _matricula,
                    decoration: const InputDecoration(
                      labelText: 'Matrícula',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _senha,
                    decoration: const InputDecoration(
                      labelText: 'Senha',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    obscureText: true,
                    onSubmitted: (_) => _entrar(),
                  ),
                  const SizedBox(height: 8),
                  if (_erro != null) Aviso(_erro!, tom: Tom.erro),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _ocupado ? null : _entrar,
                    child: Text(_ocupado ? 'Entrando...' : 'Entrar'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      rota(context, TelaPareamento(estado, trocando: true)),
                    ),
                    child: const Text('Conectar a outro computador'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
