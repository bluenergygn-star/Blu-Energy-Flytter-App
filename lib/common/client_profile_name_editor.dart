import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/app_state.dart';

bool clientNeedsProfileName(String? name) =>
    name == null ||
    name.trim().isEmpty ||
    const {'client', 'customer'}.contains(name.trim().toLowerCase());

Future<void> editClientProfileName(BuildContext context, AppState app) async {
  final session = app.session;
  if (session == null || session.role != Role.client) return;
  final controller = TextEditingController(
    text: clientNeedsProfileName(session.name) ? '' : session.name,
  );
  final formKey = GlobalKey<FormState>();
  final name = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(tr('Votre nom', 'Your name')),
      content: Form(
        key: formKey,
        child: TextFormField(
          controller: controller,
          autofocus: true,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          decoration:
              InputDecoration(labelText: tr('Nom complet', 'Full name')),
          validator: (value) {
            final length = value?.trim().length ?? 0;
            if (length < 2)
              return tr('Entrez au moins 2 caractères',
                  'Enter at least 2 characters');
            if (length > 80)
              return tr('80 caractères maximum', 'Maximum 80 characters');
            return null;
          },
          onFieldSubmitted: (_) {
            if (formKey.currentState?.validate() == true) {
              Navigator.pop(dialogContext, controller.text.trim());
            }
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(tr('Plus tard', 'Later')),
        ),
        FilledButton(
          onPressed: () {
            if (formKey.currentState?.validate() == true) {
              Navigator.pop(dialogContext, controller.text.trim());
            }
          },
          child: Text(tr('Enregistrer', 'Save')),
        ),
      ],
    ),
  );
  controller.dispose();
  if (name == null || !context.mounted) return;
  try {
    await app.updateClientProfileName(name);
    if (context.mounted) toast(context, tr('Nom mis à jour', 'Name updated'));
  } catch (error) {
    if (context.mounted) toast(context, error.toString(), error: true);
  }
}
