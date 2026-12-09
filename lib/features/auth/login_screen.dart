import '../../core/animations.dart';
import '../../core/design.dart';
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
        body: Backdrop(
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
                        padding: EdgeInsets.fromLTRB(24, 22, 24, 30),
                        child: _Brand(),
                      ),
              ),
              // Feuille blanche
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: BE.bg,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(Rd.xl + 8)),
                  ),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(Rd.xl + 8)),
                    child: SingleChildScrollView(
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                          24, 28, 24, 24 + MediaQuery.of(context).padding.bottom),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('Bienvenue', 'Welcome'), style: BeText.h1.copyWith(fontSize: 30)),
                        const SizedBox(height: 6),
                        Text(tr('Connectez-vous avec votre numéro de téléphone', 'Sign in with your phone number'),
                            style: BeText.caption.copyWith(fontSize: 14.5)),
                        if (app.api.isDemo) ...[
                          const SizedBox(height: 22),
                          Row(children: [
                            Expanded(
                              child: Text(tr('Choisissez un profil', 'Choose a profile'), style: BeText.title),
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
                            const SizedBox(height: 8),
                          ],
                        ],
                        SizedBox(height: app.api.isDemo ? 16 : 28),
                        _Field(
                          label: tr('Numéro de téléphone', 'Phone number'),
                          child: Row(children: [
                            Container(
                              height: 56,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: Colors.white,
                                  border: Border.all(color: BE.border),
                                  borderRadius: BorderRadius.circular(Rd.md)),
                              child: const Row(children: [
                                _GuineaFlag(),
                                SizedBox(width: 8),
                                Text('+224',
                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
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
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1.2),
                                decoration: const InputDecoration(hintText: '622 45 •• ••'),
                              ),
                            ),
                          ]),
                        ),
                        if (_codeSent) ...[
                          const SizedBox(height: 16),
                          _Field(
                            label: tr('Code reçu par SMS', 'Code received by SMS'),
                            child: _CodeBoxes(_code, length: app.api.codeLength),
                          ),
                        ],
                        const SizedBox(height: 22),
                        FilledButton(
                          onPressed: _busy ? null : _continue,
                          child: _busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2.5, color: Colors.white))
                              : Row(mainAxisSize: MainAxisSize.min, children: [
                                  Flexible(child: Text(_codeSent ? tr('Continuer', 'Continue') : tr('Recevoir le code', 'Get the code'), overflow: TextOverflow.ellipsis)),
                                  const SizedBox(width: 8),
                                  const Icon(Icons.arrow_forward_rounded, size: 20),
                                ]),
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
                        Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(Icons.lock_outline, size: 14, color: BE.faint),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              tr('Un numéro de téléphone ouvre un seul espace : client, livreur ou vendeur', 'One phone number opens a single space: customer, driver or seller'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: BE.faint, fontSize: 12.5, height: 1.4),
                            ),
                          ),
                        ]),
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
  Widget build(BuildContext context) => Row(children: [
        Rise(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: [BoxShadow(color: Colors.black.withAlpha(50), blurRadius: 18, offset: const Offset(0, 8))],
            ),
            child: const BlueSymbol(size: 60, bg: Colors.white, fg: BE.blue),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Rise(
            order: 1,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text.rich(TextSpan(children: [
                TextSpan(text: 'blue ', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1)),
                TextSpan(text: 'energy', style: TextStyle(fontSize: 17, color: Colors.white70, fontWeight: FontWeight.w500)),
              ]), style: TextStyle(color: Colors.white, height: 1.1)),
              Text(tr('Livré. Pesé. Sécurisé.', 'Delivered. Weighed. Secured.'),
                  style: serif(20, color: const Color(0xFFC7D6F3))),
            ]),
          ),
        ),
      ]);
}

/// Code SMS en cases ; un champ transparent posé dessus reçoit la saisie.
class _CodeBoxes extends StatelessWidget {
  const _CodeBoxes(this.controller, {required this.length});
  final TextEditingController controller;
  final int length;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 62,
        child: Stack(children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, v, _) => Row(children: [
              for (var i = 0; i < length; i++) ...[
                if (i > 0) SizedBox(width: length > 4 ? 6 : 10),
                Expanded(
                  child: AnimatedContainer(
                    duration: motion(context, 180),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: i == v.text.length ? BE.blue : BE.border, width: 1.5),
                        boxShadow: BE.shadow),
                    child: Text(i < v.text.length ? v.text[i] : '•',
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: i < v.text.length ? BE.ink : BE.faint)),
                  ),
                ),
              ],
            ]),
          ),
          Positioned.fill(
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              expands: true,
              maxLines: null,
              showCursor: false,
              enableInteractiveSelection: false,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(length),
              ],
              style: const TextStyle(color: Colors.transparent),
              decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none),
            ),
          ),
        ]),
      );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: BE.text, fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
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
          duration: motion(context, 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFF3F7FE) : Colors.white,
            borderRadius: BorderRadius.circular(Rd.md + 2),
            border: Border.all(color: selected ? BE.blue : BE.border, width: selected ? 1.8 : 1),
            boxShadow: selected ? const [] : BE.shadowSm,
          ),
          child: Row(children: [
            IconBubble(profile.icon,
                size: 40,
                bg: selected ? BE.blue : BE.blueLight,
                fg: selected ? Colors.white : BE.blue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(profile.role, style: BeText.title),
                const SizedBox(height: 1),
                Text(profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BeText.caption),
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
