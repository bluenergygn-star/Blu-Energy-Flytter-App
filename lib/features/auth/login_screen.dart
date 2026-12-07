import '../../common/language_switch.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_state.dart';

/// Profils de démonstration proposés quand l'application n'est pas reliée au serveur.
class _DemoProfile {
  const _DemoProfile(this.phone, this.role, this.name, this.hint, this.icon);
  final String phone;
  final String role;
  final String name;
  final String hint;
  final IconData icon;
}

List<_DemoProfile> get _demoProfiles => [
  _DemoProfile('622450000', tr('Client', 'Customer'), 'Aïssatou Bah', tr('Commander et suivre ma livraison', 'Order and track my delivery'),
      Icons.shopping_bag_outlined),
  _DemoProfile('661170000', tr('Livreur', 'Driver'), 'Mamadou Diallo', tr('Mes courses et mes livraisons', 'My runs and deliveries'),
      Icons.local_shipping_outlined),
  _DemoProfile('651230000', tr('Vendeur', 'Seller'), 'Saran Keïta · Relais Taouyah', tr('Ventes, stock et caisse', 'Sales, stock and cash'),
      Icons.storefront_outlined),
];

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
  void initState() {
    super.initState();
    // Garde la sélection du profil de démonstration alignée sur le numéro saisi.
    _phone.addListener(() => setState(() {}));
  }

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
      toast(context, tr('Entrez votre numéro à 9 chiffres', 'Enter your 9-digit number'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (!_codeSent) {
        await app.requestOtp(phone);
        if (!mounted) return;
        setState(() => _codeSent = true);
        toast(context, tr('Code envoyé par SMS au +224 $phone', 'Code sent by SMS to +224 $phone'));
      } else {
        await app.verifyOtp(phone, _code.text);
      }
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _pick(_DemoProfile p) {
    setState(() {
      _phone.text = p.phone;
      _codeSent = true;
      _code.text = '4827';
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final selected = _demoProfiles
        .where((p) => p.phone == _phone.text.replaceAll(' ', ''))
        .firstOrNull;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: BE.blue,
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [BE.blue, BE.blueDeep],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Column(children: [
              // En-tête : se réduit quand le clavier est ouvert
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                child: keyboardOpen
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: BlueLogo(size: 34, light: true),
                      )
                    : const Padding(
                        padding: EdgeInsets.fromLTRB(24, 26, 24, 26),
                        child: _Brand(),
                      ),
              ),
              // Feuille blanche
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: BE.bg,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                  ),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                    child: SingleChildScrollView(
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                          22, 26, 22, 24 + MediaQuery.of(context).padding.bottom),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('Bienvenue', 'Welcome'),
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(tr('Connectez-vous avec votre numéro de téléphone', 'Sign in with your phone number'),
                            style: const TextStyle(color: BE.muted, fontSize: 14)),
                        if (app.api.isDemo) ...[
                          const SizedBox(height: 22),
                          Row(children: [
                            Expanded(
                              child: Text(tr('Choisissez un profil', 'Choose a profile'),
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                            ),
                            StatusChip(tr('Démo', 'Demo'), tone: ChipTone.orange),
                          ]),
                          const SizedBox(height: 10),
                          for (final p in _demoProfiles) ...[
                            _ProfileTile(
                              profile: p,
                              selected: p.phone == selected?.phone,
                              onTap: () => _pick(p),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                        const SizedBox(height: 14),
                        _Field(
                          label: tr('Numéro de téléphone', 'Phone number'),
                          child: Row(children: [
                            Container(
                              height: 54,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: Colors.white,
                                  border: Border.all(color: BE.border),
                                  borderRadius: BorderRadius.circular(14)),
                              child: const Row(children: [
                                _GuineaFlag(),
                                SizedBox(width: 8),
                                Text('+224',
                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                              ]),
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
                        ),
                        if (_codeSent) ...[
                          const SizedBox(height: 14),
                          _Field(
                            label: tr('Code reçu par SMS', 'Code received by SMS'),
                            child: TextField(
                              controller: _code,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(4),
                              ],
                              style: const TextStyle(fontSize: 26, letterSpacing: 22),
                              decoration: const InputDecoration(hintText: '• • • •'),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _busy ? null : _continue,
                          child: _busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2.5, color: Colors.white))
                              : Text(_codeSent ? tr('Continuer', 'Continue') : tr('Recevoir le code', 'Get the code')),
                        ),
                        if (_codeSent && !_busy)
                          Center(
                            child: TextButton(
                              onPressed: () => setState(() {
                                _codeSent = false;
                                _code.clear();
                              }),
                              child: Text(tr('Changer de numéro', 'Change number')),
                            ),
                          ),
                        const SizedBox(height: 10),
                        const Center(child: LanguageSwitch()),
                        const SizedBox(height: 10),
                        Center(
                          child: Text(
                            tr('Un numéro de téléphone ouvre un seul espace : client, livreur ou vendeur', 'One phone number opens a single space: customer, driver or seller'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: BE.faint, fontSize: 12.5),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => Column(children: [
        const BlueSymbol(size: 72, bg: Colors.white, fg: BE.blue),
        const SizedBox(height: 14),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('blue',
                style: TextStyle(
                    color: Colors.white, fontSize: 34, fontWeight: FontWeight.w500, height: 1)),
            SizedBox(width: 7),
            Padding(
              padding: EdgeInsets.only(bottom: 3),
              child: Text('energy', style: TextStyle(color: Colors.white70, fontSize: 17, height: 1)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(tr('Livré. Pesé. Sécurisé.', 'Delivered. Weighed. Secured.'), style: const TextStyle(color: Color(0xFFC7D6F3), fontSize: 14)),
      ]);
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: BE.muted, fontSize: 13, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        child,
      ]);
}

/// Carte de choix de profil : icône, rôle, nom, et coche quand elle est sélectionnée.
class _ProfileTile extends StatelessWidget {
  const _ProfileTile({required this.profile, required this.selected, required this.onTap});
  final _DemoProfile profile;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? BE.blueLight : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? BE.blue : BE.border, width: selected ? 1.5 : 1),
          ),
          child: Row(children: [
            IconBubble(profile.icon,
                size: 44,
                bg: selected ? BE.blue : BE.blueLight,
                fg: selected ? Colors.white : BE.blue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(profile.role,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: BE.text)),
                Text(profile.hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: BE.muted)),
              ]),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? BE.blue : Colors.transparent,
                border: Border.all(color: selected ? BE.blue : const Color(0xFFC9D1DD), width: 1.5),
              ),
              child: selected ? const Icon(Icons.check, size: 15, color: Colors.white) : null,
            ),
          ]),
        ),
      ),
    );
  }
}

/// Drapeau de la Guinée (rouge, jaune, vert), dessiné pour ne pas dépendre des emojis.
class _GuineaFlag extends StatelessWidget {
  const _GuineaFlag();
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: const Row(children: [
          SizedBox(width: 7, height: 16, child: ColoredBox(color: Color(0xFFCE1126))),
          SizedBox(width: 7, height: 16, child: ColoredBox(color: Color(0xFFFCD116))),
          SizedBox(width: 7, height: 16, child: ColoredBox(color: Color(0xFF009460))),
        ]),
      );
}
