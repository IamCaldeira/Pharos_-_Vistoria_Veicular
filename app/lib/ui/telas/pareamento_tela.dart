import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../app_estado.dart';
import '../../rede/pareamento.dart';
import '../componentes.dart';

class TelaPareamento extends StatefulWidget {
  const TelaPareamento(this.estado, {super.key, this.trocando = false});
  final AppEstado estado;
  final bool trocando; // aberta a partir dos ajustes

  @override
  State<TelaPareamento> createState() => _TelaPareamentoState();
}

class _TelaPareamentoState extends State<TelaPareamento> {
  String? _erro;
  bool _ocupado = false;

  Future<void> _ler() async {
    final texto = await Navigator.of(
      context,
    ).push<String>(rota(context, const _Leitor()));
    if (texto == null || !mounted) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final par = await Pareamento.lerQr(texto).confirmar();
      await widget.estado.salvarPareamento(par);
      if (mounted && widget.trocando) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.trocando
          ? AppBar(title: const Text('Outro computador'))
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Entrada(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/logo.png'),
                  const SizedBox(height: 32),
                  Text(
                    'Conectar ao computador',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'No computador, abra a tela "Conectar celular" do painel e leia o QR Code. '
                    'O celular precisa estar na mesma rede.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (_erro != null) Aviso(_erro!, tom: Tom.erro),
                  FilledButton.icon(
                    onPressed: _ocupado ? null : _ler,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(_ocupado ? 'Conectando...' : 'Ler QR Code'),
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

class _Leitor extends StatefulWidget {
  const _Leitor();

  @override
  State<_Leitor> createState() => _LeitorState();
}

class _LeitorState extends State<_Leitor> {
  bool _lido = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Aponte para o QR Code')),
      body: MobileScanner(
        onDetect: (captura) {
          final texto = captura.barcodes.firstOrNull?.rawValue;
          if (_lido || texto == null) return;
          _lido = true;
          Navigator.of(context).pop(texto);
        },
        errorBuilder: (context, erro) => const Padding(
          padding: EdgeInsets.all(24),
          child: Aviso(
            'Não foi possível abrir a câmera. Permita o acesso nas configurações do celular.',
            tom: Tom.erro,
          ),
        ),
      ),
    );
  }
}
