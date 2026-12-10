/// Veículo que não está na lista do patrimônio.
library;

import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../componentes.dart';
import '../posse.dart';
import 'vistoria.dart';

class TelaNovo extends StatefulWidget {
  const TelaNovo(this.estado, {super.key});
  final AppEstado estado;

  @override
  State<TelaNovo> createState() => _TelaNovoState();
}

class _TelaNovoState extends State<TelaNovo> {
  final _campos = <String, String>{};
  String? _erro;
  bool _ocupado = false;

  Future<void> _cadastrar() async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final v = await widget.estado.repo.novoVeiculo(
        Map.of(_campos),
        widget.estado.usuario!,
      );
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacement(rota(context, TelaVistoria(widget.estado, v.idLocal)));
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = '$e';
          _ocupado = false;
        });
      }
    }
  }

  Widget _texto(String campo, String rotulo) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      decoration: InputDecoration(labelText: rotulo),
      textCapitalization: campo == 'placa'
          ? TextCapitalization.characters
          : TextCapitalization.none,
      onChanged: (t) => _campos[campo] = t,
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Veículo fora da lista')),
    body: SafeArea(
      child: Rolagem(
        children: [
          const Text(
            'Será marcado como "cadastrado em campo" para conferência do patrimônio. '
            'Informe a placa ou, se não houver, o nº de patrimônio ou série.',
          ),
          const SizedBox(height: 16),
          _texto('placa', 'Placa'),
          _texto('patrimonio', 'Nº de patrimônio'),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              key: const Key('tipo'),
              initialValue: '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: [
                for (final t in ['', ...?widget.estado.config?.tipos])
                  DropdownMenuItem(value: t, child: Text(t)),
              ],
              onChanged: (t) => _campos['tipo'] = t ?? '',
            ),
          ),
          _texto('marca_modelo', 'Marca / Modelo'),
          _texto('carroceria', 'Carroceria'),
          _texto('ano', 'Ano'),
          _texto('chassi', 'Chassi / Nº de série'),
          _texto('motor', 'Nº do motor'),
          _texto('secretaria', 'Secretaria'),
          CamposPosse(dados: _campos, aoMudar: () => setState(() {})),
          _texto('local_cadastro', 'Local'),
          if (_erro != null) Aviso(_erro!, tom: Tom.erro),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _ocupado ? null : _cadastrar,
            icon: const Icon(Icons.check),
            label: const Text('Cadastrar e vistoriar'),
          ),
        ],
      ),
    ),
  );
}
