import 'package:flutter/material.dart';

/// Cabeçalho institucional compartilhado do Alfred.
/// Alfred permanece como marca principal; JoliTec aparece como assinatura.
class AlfredBrandHeader extends StatelessWidget {
  const AlfredBrandHeader({super.key, this.contextLabel});

  final String? contextLabel;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 520;

    return SizedBox(
      height: 58,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: compact ? 40 : 52,
              height: compact ? 40 : 52,
              child: Image.asset(
                'assets/images/alfred_splash.png',
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.92),
              ),
            ),
          ),
          SizedBox(width: compact ? 6 : 10),
          Flexible(
            flex: 3,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Alfred',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFFF1F5FB),
                    fontSize: compact ? 17 : 20,
                    height: 1.05,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.45,
                  ),
                ),
                if (!compact)
                  const Text(
                    'SEU ORGANIZADOR PESSOAL',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Color(0xFFAAB7CA),
                      fontSize: 7,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (contextLabel != null)
                  Text(
                    contextLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: const Color(0xFF9AAAC0),
                      fontSize: compact ? 9 : 10,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: compact ? 7 : 14),
          Container(
            width: 1,
            height: compact ? 30 : 40,
            color: const Color(0xFF29415F),
          ),
          SizedBox(width: compact ? 7 : 14),
          Image.asset(
            'assets/images/jolitec-icon.webp',
            width: compact ? 30 : 40,
            height: compact ? 30 : 40,
            fit: BoxFit.contain,
          ),
          SizedBox(width: compact ? 4 : 8),
          Flexible(
            flex: 2,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: compact ? 14 : 18,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                    children: const [
                      TextSpan(
                        text: 'Joli',
                        style: TextStyle(color: Color(0xFFF2F4F8)),
                      ),
                      TextSpan(
                        text: 'Tec',
                        style: TextStyle(color: Color(0xFF29A9F5)),
                      ),
                    ],
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(height: 3),
                  const Text(
                    'DIGITAL PRODUCTS &',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Color(0xFFB6C1D0),
                      fontSize: 6,
                      letterSpacing: 0.45,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Text(
                    'TECHNOLOGY',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Color(0xFFB6C1D0),
                      fontSize: 6,
                      letterSpacing: 0.65,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
