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
          Container(
            width: 1,
            height: compact ? 32 : 42,
            color: Color(0xFF29415F),
          ),
          SizedBox(width: compact ? 8 : 16),
          Image.asset(
            'assets/images/jolitec-icon.webp',
            width: compact ? 30 : 40,
            height: compact ? 30 : 40,
            fit: BoxFit.contain,
            semanticLabel: 'Símbolo da JoliTec',
          ),
          const SizedBox(width: 7),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              RichText(
                maxLines: 1,
                text: const TextSpan(
                  style: TextStyle(
                    fontSize: 18,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.45,
                    decoration: TextDecoration.none,
                  ),
                  children: [
                    TextSpan(
                      text: 'Joli',
                      style: TextStyle(
                        color: Color(0xFFF2F4F8),
                        decoration: TextDecoration.none,
                      ),
                    ),
                    TextSpan(
                      text: 'Tec',
                      style: TextStyle(
                        color: Color(0xFF29A9F5),
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
              if (!compact) ...[
                const SizedBox(height: 3),
                const Text(
                  'DIGITAL PRODUCTS &',
                  style: TextStyle(
                    color: Color(0xFFB6C1D0),
                    fontSize: 6,
                    letterSpacing: 0.4,
                    decoration: TextDecoration.none,
                  ),
                ),
                const Text(
                  'TECHNOLOGY',
                  style: TextStyle(
                    color: Color(0xFFB6C1D0),
                    fontSize: 6,
                    letterSpacing: 0.6,
                    decoration: TextDecoration.none,
                  ),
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
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28),
      child: SizedBox(
        width: size,
        height: size,
        child: Transform.scale(
          // A arte original mostra o Alfred de corpo inteiro.
          // O zoom e o alinhamento recortam somente a cabeça para o cabeçalho.
          scale: 3.2,
          alignment: const Alignment(0, -0.72),
          child: Image.asset(
            'assets/images/alfred_splash.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.72),
            errorBuilder: (context, error, stackTrace) => SizedBox(
              width: size,
              height: size,
              child: const Icon(
                Icons.smart_toy_rounded,
                color: Color(0xFF29A9F5),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
