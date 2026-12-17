import 'package:flutter/material.dart';

/// Barra institucional persistente do Alfred e da JoliTec.
class AlfredBrandHeader extends StatelessWidget {
  const AlfredBrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 520;

    return Container(
      height: compact ? 58 : 68,
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF101D33), Color(0xFF071326)],
        ),
        border: Border(
          bottom: BorderSide(color: Color(0xFF203D60), width: 1),
        ),
      ),
      child: Row(
        children: [
          AlfredRobotHeadIcon(size: compact ? 42 : 50),
          SizedBox(width: compact ? 8 : 12),
          const Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Alfred',
                  maxLines: 1,
                  style: TextStyle(
                    color: Color(0xFFF1F5FB),
                    fontSize: 20,
                    height: 1.05,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    decoration: TextDecoration.none,
                  ),
                ),
                Text(
                  'SEU ORGANIZADOR PESSOAL',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFFAAB7CA),
                    fontSize: 7,
                    letterSpacing: 0.75,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: compact ? 8 : 18),
          Container(width: 1, height: compact ? 32 : 42, color: Color(0xFF29415F)),
          SizedBox(width: compact ? 8 : 16),
          Image.asset(
            'assets/images/jolitec-icon.webp',
            width: compact ? 29 : 38,
            height: compact ? 29 : 38,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 6),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              RichText(
                maxLines: 1,
                text: const TextSpan(
                  style: TextStyle(
                    fontSize: 17,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    decoration: TextDecoration.none,
                  ),
                  children: [
                    TextSpan(text: 'Joli', style: TextStyle(color: Color(0xFFF2F4F8), decoration: TextDecoration.none)),
                    TextSpan(text: 'Tec', style: TextStyle(color: Color(0xFF29A9F5), decoration: TextDecoration.none)),
                  ],
                ),
              ),
              if (!compact) ...[
                const SizedBox(height: 3),
                const Text(
                  'DIGITAL PRODUCTS &',
                  style: TextStyle(color: Color(0xFFB6C1D0), fontSize: 6, letterSpacing: 0.4, decoration: TextDecoration.none),
                ),
                const Text(
                  'TECHNOLOGY',
                  style: TextStyle(color: Color(0xFFB6C1D0), fontSize: 6, letterSpacing: 0.6, decoration: TextDecoration.none),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class AlfredRobotHeadIcon extends StatelessWidget {
  const AlfredRobotHeadIcon({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _AlfredRobotHeadPainter(),
      );
}

class _AlfredRobotHeadPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h * 0.56);

    final glow = Paint()
      ..color = const Color(0xFF168BFF).withOpacity(0.22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawCircle(center, w * 0.48, glow);

    final earPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF263E5D), Color(0xFF071326)],
      ).createShader(Rect.fromLTWH(0, h * .42, w, h * .4));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .02, h * .43, w * .22, h * .34),
        Radius.circular(w * .09),
      ),
      earPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .76, h * .43, w * .22, h * .34),
        Radius.circular(w * .09),
      ),
      earPaint,
    );

    final shell = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFFFFF), Color(0xFFB8C7D9), Color(0xFF71849B)],
      ).createShader(Rect.fromLTWH(w * .12, h * .16, w * .76, h * .78));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .12, h * .20, w * .76, h * .72),
        Radius.circular(w * .22),
      ),
      shell,
    );

    final visor = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF152D4A), Color(0xFF020B19)],
      ).createShader(Rect.fromLTWH(w * .20, h * .34, w * .60, h * .47));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .20, h * .34, w * .60, h * .47),
        Radius.circular(w * .15),
      ),
      visor,
    );

    final eye = Paint()
      ..color = const Color(0xFF29E4FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .055
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
    final leftEye = Path()
      ..moveTo(w * .32, h * .61)
      ..quadraticBezierTo(w * .40, h * .48, w * .47, h * .61);
    final rightEye = Path()
      ..moveTo(w * .53, h * .61)
      ..quadraticBezierTo(w * .60, h * .48, w * .68, h * .61);
    canvas.drawPath(leftEye, eye);
    canvas.drawPath(rightEye, eye);

    final antenna = Paint()
      ..color = const Color(0xFF90A9C5)
      ..strokeWidth = w * .045
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * .5, h * .20), Offset(w * .5, h * .08), antenna);
    final bulb = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFFB8F8FF), Color(0xFF16B9F5), Color(0xFF1264C6)],
      ).createShader(Rect.fromCircle(center: Offset(w * .5, h * .065), radius: w * .07));
    canvas.drawCircle(Offset(w * .5, h * .065), w * .07, bulb);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
