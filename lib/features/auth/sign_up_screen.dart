import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/contact.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Premier passage, après le code email : rôle, nom et numéro de contact.
/// Un client entre tout de suite ; un livreur ou un vendeur envoie une demande que
/// l'administrateur doit confirmer. Le numéro ne sert jamais à se connecter.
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
  Role _role = Role.client;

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
      if (_role == Role.client) {
        await _app.completeSignUp(name, digits);
        _done = true;
      } else {
        await _app.requestStaffRole(name, digits, _role);
        _done = true;
        if (mounted) await _requestSent();
      }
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

  Future<void> _requestSent() => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(tr('Demande envoyée', 'Request sent')),
          content: Text(tr(
              'blue energy doit confirmer votre compte. Reconnectez-vous ensuite avec la même adresse email.',
              'blue energy has to confirm your account. Then sign in again with the same email address.')),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK')),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Créer mon compte', 'Create my account'))),
        body: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
          if (_app.api.requestRejected) ...[
            Card(
              key: const Key('requestRejected'),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                    tr(
                        'Votre demande précédente n\'a pas été acceptée. Vous pouvez en envoyer '
                            'une nouvelle ou vous inscrire comme client.',
                        'Your previous request was not approved. You can send a new one or '
                            'sign up as a customer.'),
                    style: BeText.caption.copyWith(fontSize: 14.5)),
              ),
            ),
            const SizedBox(height: 16),
          ],
          Text(tr('Je suis…', 'I am a…'), style: BeText.title),
          const SizedBox(height: 10),
          SegmentedButton<Role>(
            showSelectedIcon: false,
            segments: [
              for (final r in Role.values) ButtonSegment(value: r, label: Text(r.label)),
            ],
            selected: {_role},
            onSelectionChanged: _busy ? null : (s) => setState(() => _role = s.first),
          ),
          const SizedBox(height: 12),
          Text(
              _role == Role.client
                  ? tr('Encore deux informations pour vos livraisons.', 'Two more details for your deliveries.')
                  : tr('blue energy confirmera votre compte avant le premier accès.',
                      'blue energy will confirm your account before you get access.'),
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
              helperText: _role == Role.client
                  ? tr('Pour que le livreur puisse vous appeler', 'So the driver can call you')
                  : null,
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
                : Text(_role == Role.client
                    ? tr('Continuer', 'Continue')
                    : tr('Envoyer la demande', 'Send request')),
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
