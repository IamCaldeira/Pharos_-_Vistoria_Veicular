/// Peças de tela com o estilo do painel web (subida suave, itens em sequência).
library;

import 'package:flutter/material.dart';

import 'tema.dart';

/// Aparece subindo e clareando; sem movimento se o sistema pedir.
class Entrada extends StatelessWidget {
  const Entrada({super.key, required this.child, this.ordem = 0});
  final Widget child;
  final int ordem;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final espera = 50 * ordem.clamp(0, 6);
    final total = 400 + espera;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(espera / total, 1, curve: Curves.easeOut),
      builder: (context, t, filho) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: filho,
        ),
      ),
      child: child,
    );
  }
}

Route<T> rota<T>(BuildContext context, Widget tela) {
  final duracao = MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 300);
  return PageRouteBuilder<T>(
    transitionDuration: duracao,
    reverseTransitionDuration: duracao,
    pageBuilder: (_, _, _) => tela,
    transitionsBuilder: (_, animacao, _, filho) {
      final curva = CurvedAnimation(parent: animacao, curve: Curves.easeOut);
      return FadeTransition(
        opacity: curva,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curva),
          child: filho,
        ),
      );
    },
  );
}

enum Tom { info, atencao, erro, ok }

class Aviso extends StatelessWidget {
  const Aviso(
    this.texto, {
    super.key,
    this.tom = Tom.atencao,
    this.icone,
    this.acao,
  });
  final String texto;
  final Tom tom;
  final IconData? icone;
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    final (fundo, cor) = switch (tom) {
      Tom.info => (corMarcaSuave, corMarca),
      Tom.atencao => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
      Tom.erro => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
      Tom.ok => (const Color(0xFFD1FAE5), const Color(0xFF047857)),
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icone ?? (tom == Tom.ok ? Icons.check_circle : Icons.info_outline),
            color: cor,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  texto,
                  style: TextStyle(color: cor, fontWeight: FontWeight.w600),
                ),
                ?acao,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const rotulosStatus = {
  'pendente': 'Pendente',
  'em_andamento': 'Em andamento',
  'concluido': 'Concluído',
};

class Selo extends StatelessWidget {
  const Selo(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (fundo, cor) = switch (status) {
      'concluido' => (const Color(0xFFD1FAE5), const Color(0xFF047857)),
      'em_andamento' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
      _ => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        rotulosStatus[status] ?? status,
        style: TextStyle(color: cor, fontSize: 12, fontWeight: FontWeight.w800),
      ),
    );
  }
}

const iconesAlerta = <String, (IconData, String)>{
  'pendencia_grave': (Icons.block, 'Pendência grave'),
  'nao_localizado': (Icons.help_outline, 'Não localizado'),
  'campo': (Icons.add_circle_outline, 'Cadastrado em campo'),
  'sem_gps': (Icons.gps_off, 'Sem GPS'),
  'gps_impreciso': (Icons.location_searching, 'GPS impreciso'),
  'puladas': (Icons.skip_next, 'Fotos puladas'),
  'avarias': (Icons.car_crash_outlined, 'Com avarias'),
  'sem_placa_patr': (Icons.sell_outlined, 'Sem placa patrimonial'),
  'parabrisa_quebrado': (Icons.broken_image_outlined, 'Para-brisa quebrado'),
  'farois_defeito': (Icons.lightbulb_outline, 'Faróis/lanternas com defeito'),
  'placa_ilegivel': (Icons.visibility_off_outlined, 'Placa ilegível'),
  'itens_faltando': (Icons.build_outlined, 'Item de segurança ausente'),
};

/// Rolagem que monta a tela inteira: campos fora da vista não perdem o estado.
class Rolagem extends StatelessWidget {
  const Rolagem({super.key, required this.children, this.margem = 16});
  final List<Widget> children;
  final double margem;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.all(margem),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}
