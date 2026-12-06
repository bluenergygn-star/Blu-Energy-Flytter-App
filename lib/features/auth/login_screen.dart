import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_state.dart';

/// Connexion par numéro de téléphone et code SMS. Pas d'email, pas de mot de passe.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final app = AppScope.read(context);
    final phone = _phone.text.replaceAll(' ', '');
    if (phone.length < 9) {
      toast(context, 'Entrez votre numéro à 9 chiffres', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (!_codeSent) {
        await app.requestOtp(phone);
        if (!mounted) return;
        setState(() => _codeSent = true);
        toast(context, 'Code envoyé par SMS au +224 $phone');
      } else {
        await app.verifyOtp(phone, _code.text);
      }
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _demo(String phone) {
    setState(() {
      _phone.text = phone;
      _codeSent = true;
      _code.text = '482716';
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      backgroundColor: BE.blue,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: Column(children: [
                const SizedBox(height: 48),
                const BlueSymbol(size: 96, bg: Colors.white, fg: BE.blue),
                const SizedBox(height: 18),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('blue',
                        style: TextStyle(
                            color: Colors.white, fontSize: 40, fontWeight: FontWeight.w500, height: 1)),
                    SizedBox(width: 8),
                    Text('energy', style: TextStyle(color: Colors.white70, fontSize: 20)),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Livré. Pesé. Sécurisé.',
                    style: TextStyle(color: Color(0xFFC7D6F3), fontSize: 15)),
                const SizedBox(height: 40),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                      color: Colors.white, borderRadius: BorderRadius.circular(22)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Connexion',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 4),
                    const Text('Votre numéro de téléphone, sans email ni mot de passe',
                        style: TextStyle(color: BE.muted, fontSize: 13)),
                    const SizedBox(height: 14),
                    Row(children: [
                      Container(
                        height: 52,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            border: Border.all(color: BE.border),
                            borderRadius: BorderRadius.circular(14)),
                        child: const Text('🇬🇳 +224', style: TextStyle(fontSize: 16)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(9),
                          ],
                          style: const TextStyle(fontSize: 17, letterSpacing: 1),
                          decoration: const InputDecoration(hintText: '622 45 •• ••'),
                        ),
                      ),
                    ]),
                    if (_codeSent) ...[
                      const SizedBox(height: 14),
                      const Text('Code reçu par SMS',
                          style: TextStyle(color: BE.muted, fontSize: 13)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _code,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        style: const TextStyle(fontSize: 26, letterSpacing: 14),
                        decoration: const InputDecoration(hintText: '• • • • • •'),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy ? null : _continue,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                          : Text(_codeSent ? 'Continuer' : 'Recevoir le code'),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Le même compte ouvre l\'espace client, livreur ou vendeur',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFC7D6F3), fontSize: 13),
                ),
                if (app.api.isDemo) ...[
                  const SizedBox(height: 22),
                  const Text('Mode démonstration · choisir un compte',
                      style: TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    _DemoChip('Client', () => _demo('622450000')),
                    _DemoChip('Livreur', () => _demo('661170000')),
                    _DemoChip('Vendeur', () => _demo('651230000')),
                  ]),
                ],
                const SizedBox(height: 24),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

class _DemoChip extends StatelessWidget {
  const _DemoChip(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ActionChip(
        label: Text(label),
        onPressed: onTap,
        backgroundColor: Colors.white.withAlpha(30),
        side: const BorderSide(color: Colors.white38),
        labelStyle: const TextStyle(color: Colors.white),
      );
}
