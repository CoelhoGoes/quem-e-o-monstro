import 'package:flutter/material.dart';

import 'jogo.dart';

const _rgb = [Color(0xFFE57373), Color(0xFF64B5F6), Color(0xFF81C784), Color(0xFFBA68C8)];

class MonstroCard extends StatelessWidget {
  final Monstro m;
  final bool abaixado;
  final VoidCallback? onTap;
  const MonstroCard(this.m, {super.key, this.abaixado = false, this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Opacity(
      opacity: abaixado ? 0.2 : 1,
      child: Column(
        children: [
          Expanded(
            child: CustomPaint(painter: _Pintor(m), size: Size.infinite),
          ),
          Text(m.nome, style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis),
        ],
      ),
    ),
  );
}

class _Pintor extends CustomPainter {
  final Monstro m;
  _Pintor(this.m);

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final corpo = Paint()..color = _rgb[m.cor];
    final preto = Paint()..color = Colors.black87;
    final traco = Paint()
      ..color = Colors.black87
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .04;

    if (m.chifres) {
      for (final x in [.25, .75]) {
        c.drawPath(
          Path()
            ..moveTo(w * (x - .1), h * .35)
            ..lineTo(w * x, h * .08)
            ..lineTo(w * (x + .1), h * .35)
            ..close(),
          Paint()..color = Colors.amber.shade200,
        );
      }
    }
    c.drawOval(Rect.fromLTWH(w * .1, h * .2, w * .8, h * .78), corpo);
    if (m.chapeu) {
      c.drawRect(Rect.fromLTWH(w * .25, h * .2, w * .5, h * .06), preto);
      c.drawRect(Rect.fromLTWH(w * .35, h * .02, w * .3, h * .2), preto);
    }

    const xs = {
      1: [.5],
      2: [.36, .64],
      3: [.28, .5, .72],
    };
    for (final x in xs[m.olhos]!) {
      final o = Offset(w * x, h * .5);
      c.drawCircle(o, w * .09, Paint()..color = Colors.white);
      c.drawCircle(o, w * .04, preto);
      if (m.oculos) c.drawCircle(o, w * .12, traco);
    }

    final boca = Rect.fromCenter(center: Offset(w * .5, h * .74), width: w * .36, height: h * .16);
    c.drawArc(boca, m.sorrindo ? 0 : 3.1416, 3.1416, false, traco);
  }

  @override
  bool shouldRepaint(_Pintor old) => old.m != m;
}
