import '../../core/animations.dart';
import '../../core/design.dart';
import '../../common/language_switch.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'sign_up_screen.dart';

/// Profils de démonstration proposés quand l'application n'est pas reliée au serveur.
class _DemoProfile {
  const _DemoProfile(this.email, this.role, this.name, this.hint, this.icon);
  final String email;
  final String role;
  final String name;
  final String hint;
  final IconData icon;

  /// Adresse qui ouvre cet espace en démonstration sur l'application reliée au serveur.
  String get reviewEmail => switch (email.split('@').first) {
        'mamadou' => 'driver@review.blue-energy.gn',
        'saran' => 'seller@review.blue-energy.gn',
        _ => 'client@review.blue-energy.gn',
      };
}

List<_DemoProfile> get _demoProfiles => [
  _DemoProfile('aissatou@demo.blue-energy.gn', tr('Client', 'Customer'), 'Aïssatou Bah', tr('Commander et suivre ma livraison', 'Order and track my delivery'),
      Icons.shopping_bag_outlined),
  _DemoProfile('mamadou@demo.blue-energy.gn', tr('Livreur', 'Driver'), 'Mamadou Diallo', tr('Mes courses et mes livraisons', 'My runs and deliveries'),
      Icons.local_shipping_outlined),
  _DemoProfile('saran@demo.blue-energy.gn', tr('Vendeur', 'Seller'), 'Saran Keïta · Relais Taouyah', tr('Ventes, stock et caisse', 'Sales, stock and cash'),
      Icons.storefront_outlined),
];

/// Connexion par adresse email et code à usage unique.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Garde le profil de démonstration sélectionné aligné sur l'email saisi.
    _email.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final app = AppScope.read(context);
    final email = _email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      toast(context, tr('Entrez une adresse email valide', 'Enter a valid email address'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (!_codeSent) {
        await app.requestOtp(email);
        if (!mounted) return;
        setState(() => _codeSent = true);
        toast(context, tr('Code envoyé par email à $email', 'Code sent by email to $email'));
      } else {
        await app.verifyOtp(email, _code.text,
            chooseRole: _chooseRole, confirmLeaveDeliveries: _confirmLeaveDeliveries);
        // Choix annulé : le code est consommé, on repart de l'email.
        if (mounted && app.session == null) {
          setState(() {
            _codeSent = false;
            _code.clear();
          });
        }
      }
    } on ProfileNeeded {
      if (!mounted) return;
      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SignUpScreen()));
      // Retour sans inscription : le code est consommé, on repart de l'email.
      if (mounted && app.session == null) {
        setState(() {
          _codeSent = false;
          _code.clear();
        });
      }
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Vrai pour passer en client malgré les livraisons en cours. Fermer la fenêtre
  /// garde l'espace livreur.
  Future<bool> _confirmLeaveDeliveries(int count) async {
    if (!mounted) return false;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Livraisons en cours', 'Open deliveries')),
        content: Text(tr(
            'Vous avez encore $count livraison(s) à terminer. Dans l\'espace client, '
                'vous ne pourrez pas les mettre à jour.',
            'You still have $count open delivery(ies). As a customer you will not be '
                'able to update them.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(tr('Passer en client', 'Switch to customer')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr('Rester livreur', 'Stay as driver')),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  /// Livreur ou vendeur confirmé : choisit l'espace à ouvrir.
  Future<Role?> _chooseRole(List<Role> choices) async {
    FocusScope.of(context).unfocus();
    return showModalBottomSheet<Role>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BE.bg,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Se connecter en tant que', 'Sign in as'), style: BeText.h1),
            const SizedBox(height: 16),
            for (final r in choices) ...[
              _ProfileTile(
                profile: _DemoProfile(
                    '',
                    r.label,
                    switch (r) {
                      Role.client => tr('Commander et suivre ma livraison', 'Order and track my delivery'),
                      Role.driver => tr('Mes courses et mes livraisons', 'My runs and deliveries'),
                      Role.vendor => tr('Ventes, stock et caisse', 'Sales, stock and cash'),
                    },
                    '',
                    switch (r) {
                      Role.client => Icons.shopping_bag_outlined,
                      Role.driver => Icons.local_shipping_outlined,
                      Role.vendor => Icons.storefront_outlined,
                    }),
                selected: false,
                onTap: () => Navigator.of(context).pop(r),
              ),
              const SizedBox(height: 8),
            ],
          ]),
        ),
      ),
    );
  }

  /// Démonstration depuis l'application reliée au serveur : on choisit un espace et on y
  /// entre avec des données d'essai, sans email ni code. Les vrais comptes gardent le rôle
  /// fixé par le serveur.
  Future<void> _tryDemo() async {
    final app = AppScope.read(context);
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<_DemoProfile>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BE.bg,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Essayer la démo', 'Try the demo'), style: BeText.h1),
            const SizedBox(height: 6),
            Text(
                tr('Choisissez un espace. Données d’essai uniquement, rien n’est envoyé.',
                    'Choose a space. Sample data only, nothing is sent.'),
                style: BeText.caption),
            const SizedBox(height: 16),
            for (final p in _demoProfiles) ...[
              _ProfileTile(
                profile: p,
                selected: false,
                onTap: () => Navigator.of(context).pop(p),
              ),
              const SizedBox(height: 8),
            ],
          ]),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await app.verifyOtp(picked.reviewEmail, ApiClient.reviewCode);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _pick(_DemoProfile p) {
    setState(() {
      _email.text = p.email;
      _codeSent = true;
      _code.text = '4827';
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final selected = _demoProfiles
        .where((p) => p.email == _email.text.trim().toLowerCase())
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
                        Text(tr('Connectez-vous avec votre adresse email', 'Sign in with your email address'),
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
                              selected: p.email == selected?.email,
                              onTap: () => _pick(p),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                        SizedBox(height: app.api.isDemo ? 16 : 28),
                        _Field(
                          label: tr('Adresse email', 'Email address'),
                          child: TextField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                            decoration: const InputDecoration(hintText: 'nom@exemple.com'),
                          ),
                        ),
                        if (_codeSent) ...[
                          const SizedBox(height: 16),
                          _Field(
                            label: tr('Code reçu par email', 'Code received by email'),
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
                              child: Text(tr('Changer d’adresse email', 'Change email address')),
                            ),
                          ),
                        if (!app.api.isDemo && !_codeSent) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _tryDemo,
                            icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
                            label: Text(tr('Essayer la démo', 'Try the demo')),
                          ),
                        ],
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
                              tr('Votre email ouvre l’espace associé à votre compte : client, livreur ou vendeur', 'Your email opens the space assigned to your account: customer, driver or seller'),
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

/// Code email en cases ; un champ transparent posé dessus reçoit la saisie.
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
