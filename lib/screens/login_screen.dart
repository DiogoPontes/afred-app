import 'dart:html' as html;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/supabase_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _loading = false;

  Future<void> _signInWithGoogle() async {
    setState(() => _loading = true);
    try {
      final browserHref = html.window.location.href;
      final browserOrigin = html.window.location.origin;
      final dartBase = Uri.base.toString();
      final redirectTarget = Uri.base.origin;
      debugPrint('[ALFRED OAUTH DIAGNOSTIC] browserHref=$browserHref');
      debugPrint('[ALFRED OAUTH DIAGNOSTIC] browserOrigin=$browserOrigin');
      debugPrint('[ALFRED OAUTH DIAGNOSTIC] dartUriBase=$dartBase');
      debugPrint('[ALFRED OAUTH DIAGNOSTIC] redirectTo=$redirectTarget');
      await SupabaseService.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: redirectTarget,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível entrar com Google: $e')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _brandSignature() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset('assets/images/jolitec-icon.webp', width: 25, height: 25, fit: BoxFit.contain),
      const SizedBox(width: 8),
      const Text('Desenvolvido por JoliTec',
        style: TextStyle(color: Color(0xFF9AA9C2), fontSize: 12)),
    ],
  );

  Widget _loginPanel() => Container(
    constraints: const BoxConstraints(maxWidth: 420),
    padding: const EdgeInsets.all(30),
    decoration: BoxDecoration(
      color: const Color(0xFF17233D),
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: Colors.white.withOpacity(0.08)),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.18), blurRadius: 36, offset: const Offset(0, 18))],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Bem-vindo de volta!',
          style: TextStyle(color: Colors.white, fontSize: 27, height: 1.15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        const Text('Entre para continuar organizando sua rotina, seus projetos e suas conquistas.',
          style: TextStyle(color: Color(0xFFB7C4D9), fontSize: 14, height: 1.55)),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton(
            onPressed: _loading ? null : _signInWithGoogle,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF3978F6),
              foregroundColor: Colors.white,
              disabledBackgroundColor: const Color(0xFF3978F6).withOpacity(0.55),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: _loading
              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.g_mobiledata_rounded, size: 28),
                    SizedBox(width: 9),
                    Text('Continuar com Google', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    Spacer(),
                    Icon(Icons.arrow_forward_rounded, size: 19),
                  ],
                ),
          ),
        ),
        const SizedBox(height: 18),
        const Center(child: Text('SEU ESPAÇO PESSOAL, EM UM SÓ LUGAR',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF7789A8), fontSize: 9, letterSpacing: 1.25, fontWeight: FontWeight.w600))),
      ],
    ),
  );

  Widget _mascotPanel({required bool compact}) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: compact ? double.infinity : null,
        height: compact ? 270 : 490,
        child: compact
            ? ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Image.asset(
                  'assets/images/alfred_splash.png',
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.8),
                ),
              )
            : Image.asset(
                'assets/images/alfred_splash.png',
                fit: BoxFit.contain,
                alignment: Alignment.center,
              ),
      ),
      const SizedBox(height: 4),
      const Text('Sua vida organizada. Suas decisões mais inteligentes.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white, fontSize: 15, height: 1.4, fontWeight: FontWeight.w600)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    const background = Color(0xFF0B1324);
    return Scaffold(
      backgroundColor: background,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-0.65, -0.55),
            radius: 1.25,
            colors: [Color(0xFF1A3157), Color(0xFF101D35), background],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final desktop = constraints.maxWidth >= 820;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(desktop ? 28 : 22, desktop ? 18 : 10, desktop ? 28 : 22, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (desktop)
                          SizedBox(
                            height: constraints.maxHeight - 70,
                            child: Row(
                              children: [
                                Expanded(flex: 6, child: Padding(
                                  padding: const EdgeInsets.fromLTRB(18, 8, 28, 8),
                                  child: _mascotPanel(compact: false),
                                )),
                                Expanded(flex: 5, child: Center(child: _loginPanel())),
                              ],
                            ),
                          )
                        else ...[
                          _mascotPanel(compact: true),
                          const SizedBox(height: 22),
                          _loginPanel(),
                        ],
                        const SizedBox(height: 20),
                        _brandSignature(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
