import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/contact.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api_client.dart';
import '../../state/app_state.dart';

/// Premier passage d'un client, après le code email : nom et numéro de contact.
/// Le numéro sert au livreur pour appeler, jamais à se connecter.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;
  bool _done = false;

  /// Numéro déjà connu : seul le personnel peut rattacher le compte.
  bool _askSupport = false;
  late final AppState _app;

  @override
  void initState() {
    super.initState();
    _app = AppScope.read(context);
  }

  @override
  void dispose() {
    // Retour sans inscription : la connexion ouverte par le code est fermée.
    if (!_done) _app.abandonSignUp();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    var digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 12 && digits.startsWith('224')) digits = digits.substring(3);
    if (name.length < 2) {
      toast(context, tr('Entrez votre nom', 'Enter your name'), error: true);
      return;
    }
    if (digits.length != 9 || !digits.startsWith('6')) {
      toast(context, tr('Numéro à 9 chiffres commençant par 6', '9-digit number starting with 6'), error: true);
      return;
    }
    setState(() {
      _busy = true;
      _askSupport = false;
    });
    try {
      await _app.completeSignUp(name, digits);
      _done = true;
      if (mounted) Navigator.of(context).pop();
    } on SignUpRefused catch (e) {
      if (!mounted) return;
      toast(context, e.message, error: true);
      if (e.code == 'account_exists') {
        Navigator.of(context).pop();
      } else if (e.code == 'phone_known') {
        setState(() => _askSupport = true);
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Créer mon compte', 'Create my account'))),
        body: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
          Text(tr('Encore deux informations pour vos livraisons.', 'Two more details for your deliveries.'),
              style: BeText.caption.copyWith(fontSize: 14.5)),
          const SizedBox(height: 22),
          TextField(
            key: const Key('signUpName'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            inputFormatters: [LengthLimitingTextInputFormatter(80)],
            decoration: InputDecoration(labelText: tr('Nom et prénom', 'Full name')),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('signUpPhone'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [LengthLimitingTextInputFormatter(20)],
            decoration: InputDecoration(
              labelText: tr('Téléphone', 'Phone'),
              hintText: '6XX XX XX XX',
              helperText: tr('Pour que le livreur puisse vous appeler', 'So the driver can call you'),
            ),
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(tr('Continuer', 'Continue')),
          ),
          if (privacyUrl.isNotEmpty)
            TextButton(
              onPressed: () => openPrivacyPolicy(context),
              child: Text(tr('Politique de confidentialité', 'Privacy policy')),
            ),
          if (_askSupport && canCallSupport) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => callSupport(context),
              icon: const Icon(Icons.call_outlined),
              label: Text(tr('Appeler le service client', 'Call customer support')),
            ),
          ],
        ]),
      );
}
