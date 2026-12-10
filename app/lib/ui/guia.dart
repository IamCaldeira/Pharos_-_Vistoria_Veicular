/// Enquadramento de cada etapa, para as fotos saírem comparáveis: quatro cantos,
/// a linha do chão nas fotos de corpo inteiro e o aviso de celular torto.
library;

import 'dart:math';

import 'package:flutter/material.dart';

/// Proporção (largura/altura) do quadro, a instrução e se há linha do chão.
/// Etapa fora daqui não tem guia.
const guias = <String, (double, String, bool)>{
  'frente': (1.25, 'De frente, com o veículo inteiro entre os cantos', true),
  'traseira': (1.25, 'De trás, com o veículo inteiro entre os cantos', true),
  'lateral_esquerda': (
    2.2,
    'Lado do motorista, frente do veículo à esquerda',
    true,
  ),
  'lateral_direita': (
    2.2,
    'Lado do passageiro, frente do veículo à direita',
    true,
  ),
  'placa_patrimonio': (3.0, 'Placa ou plaqueta preenchendo o quadro', false),
  'chassi_serie': (4.0, 'Número legível entre os cantos', false),
  'painel': (2.0, 'Painel com o hodômetro aparecendo', false),
  'interior': (1.3, 'Pela porta do motorista: volante e bancos', false),
  'pneus': (1.0, 'Roda inteira entre os cantos', false),
  'motor': (1.5, 'Capô aberto, motor inteiro no quadro', false),
  'pecas': (1.5, 'Discos, facas ou bicos bem de perto', false),
};

// no implemento não há motorista nem hodômetro: a referência é o engate
const _doImplemento = {
  'frente': 'Pelo lado do engate, inteiro entre os cantos',
  'traseira': 'Por trás, inteiro entre os cantos',
  'lateral_esquerda': 'Lado esquerdo, com o engate à esquerda',
  'lateral_direita': 'Lado direito, com o engate à direita',
  'placa_patrimonio': 'Plaqueta preenchendo o quadro',
};

String instrucaoDe(String etapa, {bool implemento = false}) =>
    (implemento ? _doImplemento[etapa] : null) ?? guias[etapa]?.$2 ?? '';

/// Quantos graus o celular está torto, em pé ou deitado. Null quando está
/// apontado para cima ou para baixo, onde não dá para dizer.
double? inclinacao(double x, double y, double z) {
  if (sqrt(x * x + y * y) < 5) return null;
  final angulo = atan2(x, y) * 180 / pi;
  return angulo - (angulo / 90).round() * 90;
}

const tortoAPartirDe = 4.0;

class GuiaEtapa extends StatelessWidget {
  const GuiaEtapa(this.etapa, {super.key, this.gravidade});
  final String etapa;

  /// Leituras do acelerômetro. Sem elas, o nível não aparece.
  final Stream<(double, double, double)>? gravidade;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      CustomPaint(painter: PintorGuia(etapa), size: Size.infinite),
      if (gravidade != null)
        Align(
          // em pé o botão invade o fim da imagem; deitado ele fica ao lado
          alignment: Alignment(
            0,
            MediaQuery.orientationOf(context) == Orientation.landscape
                ? 0.97
                : 0.88,
          ),
          child: StreamBuilder<(double, double, double)>(
            stream: gravidade,
            builder: (context, leitura) {
              final g = leitura.data;
              final graus = g == null ? null : inclinacao(g.$1, g.$2, g.$3);
              return graus == null ? const SizedBox() : Nivel(graus);
            },
          ),
        ),
    ],
  );
}

class Nivel extends StatelessWidget {
  const Nivel(this.graus, {super.key});
  final double graus;

  @override
  Widget build(BuildContext context) {
    final reto = graus.abs() <= tortoAPartirDe;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xB3000000),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.circle,
            size: 12,
            color: reto ? const Color(0xFF22C55E) : const Color(0xFFFFB454),
          ),
          const SizedBox(width: 8),
          Text(
            reto ? 'Nivelado' : 'Endireite o celular (${graus.abs().round()}°)',
            style: const TextStyle(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class PintorGuia extends CustomPainter {
  PintorGuia(this.etapa);
  final String etapa;

  /// Maior retângulo na proporção da etapa, centrado e com folga.
  static Rect quadro(Size area, double proporcao) {
    var largura = area.width * 0.9;
    var altura = largura / proporcao;
    if (altura > area.height * 0.7) {
      altura = area.height * 0.7;
      largura = altura * proporcao;
    }
    return Rect.fromCenter(
      center: area.center(Offset.zero),
      width: largura,
      height: altura,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final guia = guias[etapa];
    if (guia == null) return;
    final q = quadro(size, guia.$1);
    final braco = q.shortestSide * 0.18;
    final cantos = Path();
    for (final (canto, dx, dy) in [
      (q.topLeft, 1.0, 1.0),
      (q.topRight, -1.0, 1.0),
      (q.bottomRight, -1.0, -1.0),
      (q.bottomLeft, 1.0, -1.0),
    ]) {
      cantos
        ..moveTo(canto.dx, canto.dy + dy * braco)
        ..lineTo(canto.dx, canto.dy)
        ..lineTo(canto.dx + dx * braco, canto.dy);
    }
    _tracar(canvas, cantos, Colors.white);
    if (!guia.$3) return;

    final chao = q.bottom - braco * 0.35;
    final linha = Path();
    for (var x = size.width * 0.03; x < size.width * 0.97; x += 18) {
      linha
        ..moveTo(x, chao)
        ..lineTo(min(x + 10, size.width * 0.97), chao);
    }
    _tracar(canvas, linha, const Color(0xFFFFB454));
    final rotulo = TextPainter(
      text: const TextSpan(
        text: 'chão nesta linha',
        style: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          shadows: [Shadow(blurRadius: 3)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    rotulo.paint(canvas, Offset((size.width - rotulo.width) / 2, chao + 6));
    rotulo.dispose();
  }

  // traço escuro por baixo para aparecer em fundo claro
  void _tracar(Canvas canvas, Path desenho, Color cor) {
    for (final (c, espessura) in [(const Color(0x99000000), 6.0), (cor, 3.0)]) {
      canvas.drawPath(
        desenho,
        Paint()
          ..color = c
          ..strokeWidth = espessura
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(PintorGuia antigo) => antigo.etapa != etapa;
}
