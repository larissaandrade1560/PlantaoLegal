import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Logotipo do Plantão Legal: escudo azul com bateria/pulso e alerta.
class ShieldLogo extends StatelessWidget {
  const ShieldLogo({super.key, this.size = 140});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Escudo do Plantão Legal',
    child: SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _ShieldPainter()),
    ),
  );
}

class _ShieldPainter extends CustomPainter {
  const _ShieldPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final height = size.height;
    final shield = Path()
      ..moveTo(width * 0.5, height * 0.06)
      ..cubicTo(
        width * 0.63,
        height * 0.13,
        width * 0.79,
        height * 0.18,
        width * 0.9,
        height * 0.24,
      )
      ..lineTo(width * 0.86, height * 0.57)
      ..cubicTo(
        width * 0.83,
        height * 0.76,
        width * 0.67,
        height * 0.9,
        width * 0.5,
        height * 0.97,
      )
      ..cubicTo(
        width * 0.33,
        height * 0.9,
        width * 0.17,
        height * 0.76,
        width * 0.14,
        height * 0.57,
      )
      ..lineTo(width * 0.1, height * 0.24)
      ..cubicTo(
        width * 0.21,
        height * 0.18,
        width * 0.37,
        height * 0.13,
        width * 0.5,
        height * 0.06,
      )
      ..close();
    final shadowPaint = Paint()
      ..color = const Color(0x66000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 0.035);
    canvas.drawPath(shield.shift(Offset(0, height * 0.025)), shadowPaint);
    canvas.drawPath(
      shield,
      Paint()
        ..color = const Color(0xFF111A35)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      shield,
      Paint()
        ..color = const Color(0xFF4263FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 0.065
        ..strokeJoin = StrokeJoin.round,
    );

    final deviceBody = RRect.fromRectAndRadius(
      Rect.fromLTRB(width * 0.32, height * 0.26, width * 0.68, height * 0.75),
      Radius.circular(width * 0.045),
    );
    canvas.drawRRect(deviceBody, Paint()..color = const Color(0xFFDCE4F3));
    final deviceScreen = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        width * 0.355,
        height * 0.315,
        width * 0.645,
        height * 0.715,
      ),
      Radius.circular(width * 0.025),
    );
    canvas.drawRRect(deviceScreen, Paint()..color = const Color(0xFF172A72));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(width * 0.42, height * 0.22, width * 0.58, height * 0.29),
        Radius.circular(width * 0.025),
      ),
      Paint()..color = const Color(0xFFDCE4F3),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(width * 0.37, height * 0.37, width * 0.63, height * 0.47),
        Radius.circular(width * 0.018),
      ),
      Paint()..color = const Color(0xFF36A4F5),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(width * 0.37, height * 0.56, width * 0.63, height * 0.65),
        Radius.circular(width * 0.018),
      ),
      Paint()..color = const Color(0xFF435BEB),
    );
    final pulse = Path()
      ..moveTo(width * 0.37, height * 0.525)
      ..lineTo(width * 0.43, height * 0.525)
      ..lineTo(width * 0.46, height * 0.49)
      ..lineTo(width * 0.49, height * 0.56)
      ..lineTo(width * 0.52, height * 0.51)
      ..lineTo(width * 0.55, height * 0.525)
      ..lineTo(width * 0.63, height * 0.525);
    canvas.drawPath(
      pulse,
      Paint()
        ..color = const Color(0xFFE9F1FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 0.018
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final badgeCenter = Offset(width * 0.265, height * 0.34);
    canvas.drawCircle(
      badgeCenter,
      width * 0.105,
      Paint()..color = const Color(0xFFE93448),
    );
    final exclamation = TextPainter(
      text: TextSpan(
        text: '!',
        style: TextStyle(
          color: Colors.white,
          fontSize: width * 0.13,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    exclamation.paint(
      canvas,
      Offset(
        badgeCenter.dx - exclamation.width / 2,
        badgeCenter.dy - exclamation.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _ShieldPainter oldDelegate) => false;
}
