/// Assinaturas na tela, com o dedo ou caneta, antes de concluir.
library;

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../../dominio/modelos.dart';
import '../componentes.dart';
import '../tema.dart';

const _tamanho = Size(600, 200); // da imagem que vai para o relatório

/// Os traços de um quadro, em proporção (0 a 1) da área desenhada.
class Tracos extends ChangeNotifier {
  final linhas = <List<Offset>>[];

  /// Um toque sem arrastar não é assinatura.
  bool get vazio => !linhas.any((l) => l.length > 1);

  void comecar(Offset p) {
    linhas.add([p]);
    notifyListeners();
  }

  void seguir(Offset p) {
    linhas.last.add(p);
    notifyListeners();
  }

  void limpar() {
    linhas.clear();
    notifyListeners();
  }

  void pintar(Canvas canvas, Size area) {
    final tinta = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = area.width / 170
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final linha in linhas) {
      if (linha.isEmpty) continue;
      Offset real(Offset p) => Offset(p.dx * area.width, p.dy * area.height);
      final primeiro = real(linha.first);
      final caminho = Path()..moveTo(primeiro.dx, primeiro.dy);
      for (final p in linha.skip(1)) {
        final r = real(p);
        caminho.lineTo(r.dx, r.dy);
      }
      canvas.drawPath(caminho, tinta);
    }
  }

  /// PNG com fundo branco, em base64.
  Future<String> imagem() async {
    final gravador = ui.PictureRecorder();
    final canvas = Canvas(gravador);
    canvas.drawRect(Offset.zero & _tamanho, Paint()..color = Colors.white);
    pintar(canvas, _tamanho);
    final desenho = gravador.endRecording();
    final img = await desenho.toImage(
      _tamanho.width.toInt(),
      _tamanho.height.toInt(),
    );
    final dados = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    desenho.dispose();
    return base64Encode(dados!.buffer.asUint8List());
  }
}

class _Pintor extends CustomPainter {
  _Pintor(this.tracos) : super(repaint: tracos);
  final Tracos tracos;

  @override
  void paint(Canvas canvas, Size size) => tracos.pintar(canvas, size);

  @override
  bool shouldRepaint(_Pintor antigo) => antigo.tracos != tracos;
}

class QuadroAssinatura extends StatelessWidget {
  const QuadroAssinatura({
    super.key,
    required this.tracos,
    required this.rotulo,
  });
  final Tracos tracos;
  final String rotulo;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              rotulo,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          TextButton(onPressed: tracos.limpar, child: const Text('Limpar')),
        ],
      ),
      AspectRatio(
        aspectRatio: _tamanho.width / _tamanho.height,
        child: LayoutBuilder(
          builder: (context, c) {
            Offset proporcao(Offset p) => Offset(
              (p.dx / c.maxWidth).clamp(0, 1),
              (p.dy / c.maxHeight).clamp(0, 1),
            );
            // o dedo no quadro desenha, não rola a tela
            return RawGestureDetector(
              gestures: {
                EagerGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      EagerGestureRecognizer
                    >(EagerGestureRecognizer.new, (_) {}),
              },
              child: Listener(
                onPointerDown: (e) =>
                    tracos.comecar(proporcao(e.localPosition)),
                onPointerMove: (e) => tracos.seguir(proporcao(e.localPosition)),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: corBorda, width: 2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: CustomPaint(painter: _Pintor(tracos)),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}

class PassoAssinatura extends StatefulWidget {
  const PassoAssinatura({
    super.key,
    required this.estado,
    required this.vistoria,
    required this.aoMudar,
    required this.aoConcluir,
    required this.aoVoltar,
  });

  final AppEstado estado;
  final Vistoria vistoria;
  final void Function(Vistoria) aoMudar;
  final VoidCallback aoConcluir, aoVoltar;

  @override
  State<PassoAssinatura> createState() => _PassoAssinaturaState();
}

class _PassoAssinaturaState extends State<PassoAssinatura> {
  final _vistoriador = Tracos();
  final _responsavel = Tracos();
  late String _nome, _matricula;
  String _motivo = '';
  bool _ausente = false;
  bool _ocupado = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    final d = widget.vistoria.dados;
    final doMotorista = const {
      'entrega',
      'devolucao',
    }.contains(d['tipo_vistoria']);
    _nome = doMotorista ? d['motorista'] ?? '' : '';
    _matricula = doMotorista ? d['motorista_matricula'] ?? '' : '';
  }

  @override
  void dispose() {
    _vistoriador.dispose();
    _responsavel.dispose();
    super.dispose();
  }

  String? _falta() {
    if (_vistoriador.vazio) return 'Falta a sua assinatura.';
    if (_ausente) {
      return _motivo.trim().isEmpty ? 'Diga por que não há quem assine.' : null;
    }
    if (_nome.trim().isEmpty) return 'Informe o nome de quem acompanhou.';
    if (_responsavel.vazio) return 'Falta a assinatura de quem acompanhou.';
    return null;
  }

  Future<void> _concluir() async {
    final falta = _falta();
    if (falta != null) {
      setState(() => _erro = falta);
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final assinaturas = <String, Object?>{
        'vistoriador': await _vistoriador.imagem(),
        'responsavel': _ausente
            ? null
            : {
                'nome': _nome.trim(),
                'matricula': _matricula.trim(),
                'imagem': await _responsavel.imagem(),
              },
        'sem_responsavel': _ausente ? _motivo.trim() : '',
      };
      widget.aoMudar(
        await widget.estado.repo.concluir(
          widget.vistoria.uuid,
          assinaturas: assinaturas,
        ),
      );
      await widget.estado.atualizar();
      widget.estado.processarFotos();
      widget.aoConcluir();
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => Rolagem(
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: widget.aoVoltar,
          icon: const Icon(Icons.arrow_back),
          label: const Text('Voltar à revisão'),
        ),
      ),
      Text(
        'Assinaturas · ${widget.vistoria.chave}',
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      const Text(
        'Assine com o dedo ou com a caneta de toque.',
        style: TextStyle(color: corTextoSuave),
      ),
      const SizedBox(height: 16),
      QuadroAssinatura(
        key: const Key('assinatura:vistoriador'),
        tracos: _vistoriador,
        rotulo: 'Vistoriador: ${widget.vistoria.vistoriadorNome}',
      ),
      const SizedBox(height: 16),
      SwitchListTile(
        key: const Key('sem_responsavel'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Não há quem acompanhe para assinar'),
        value: _ausente,
        onChanged: (m) => setState(() => _ausente = m),
      ),
      if (_ausente)
        TextFormField(
          key: const Key('motivo_sem_responsavel'),
          initialValue: _motivo,
          decoration: const InputDecoration(
            labelText: 'Por quê? *',
            hintText: 'ex.: setor fechado',
          ),
          onChanged: (v) => _motivo = v,
        )
      else ...[
        TextFormField(
          key: const Key('nome_responsavel'),
          initialValue: _nome,
          decoration: const InputDecoration(
            labelText: 'Responsável do setor ou motorista *',
          ),
          onChanged: (v) => _nome = v,
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const Key('matricula_responsavel'),
          initialValue: _matricula,
          decoration: const InputDecoration(labelText: 'Matrícula'),
          onChanged: (v) => _matricula = v,
        ),
        const SizedBox(height: 12),
        QuadroAssinatura(
          key: const Key('assinatura:responsavel'),
          tracos: _responsavel,
          rotulo: 'Quem acompanhou',
        ),
      ],
      if (_erro != null) Aviso(_erro!, tom: Tom.erro),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _ocupado ? null : _concluir,
        icon: const Icon(Icons.draw_outlined),
        label: const Text('Assinar e concluir'),
      ),
    ],
  );
}
