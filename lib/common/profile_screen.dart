import '../core/i18n.dart';
import 'language_switch.dart';
import 'package:flutter/material.dart';

import '../core/contact.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'client_profile_name_editor.dart';

/// Profil commun aux trois espaces : compte, synchronisation, déconnexion.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.extra = const []});
  final List<Widget> extra;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Future<void> _deleteAccount(BuildContext context, AppState app) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Supprimer mon compte ?', 'Delete my account?')),
        content: Text(tr(
            'Votre demande sera envoyée au service client, qui supprimera votre compte et vos données. Vous serez déconnecté.',
            'Your request will be sent to customer support, who will delete your account and data. You will be logged out.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('Annuler', 'Cancel'))),
          TextButton(
              style: TextButton.styleFrom(foregroundColor: BE.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Envoyer la demande', 'Send request'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await app.requestAccountDeletion();
    } catch (_) {
      if (context.mounted) {
        toast(
            context,
            tr('Demande non envoyée. Vérifiez la connexion et réessayez.',
                'Request not sent. Check your connection and try again.'),
            error: true);
      }
      return;
    }
    if (context.mounted) {
      toast(context, tr('Demande de suppression envoyée', 'Deletion request sent'));
    }
    await app.logout();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.session;
    if (s == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(
          title: Text(tr('Mon compte', 'My account')),
          automaticallyImplyLeading: false),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        BeCard(
          child: Row(children: [
            Avatar(s.name, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w500)),
                    Text('+224 ${s.phone}',
                        style: const TextStyle(color: BE.muted)),
                    const SizedBox(height: 6),
                    StatusChip(
                      s.role == Role.vendor
                          ? tr('Vendeur · ${app.site.name}',
                              'Seller · ${app.site.name}')
                          : s.role.label,
                    ),
                  ]),
            ),
          ]),
        ),
        if (s.role == Role.client)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: BeCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Nom complet', 'Full name')),
                subtitle: Text(s.name),
                trailing: TextButton.icon(
                  onPressed: () => editClientProfileName(context, app),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(tr('Modifier', 'Edit')),
                ),
              ),
            ),
          ),
        if (s.role == Role.client && clientNeedsProfileName(s.name))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
                tr('Complétez votre profil avec votre vrai nom.',
                    'Complete your profile with your name.'),
                style: const TextStyle(color: BE.muted)),
          ),
        ...widget.extra,
        SectionTitle(tr('Langue', 'Language')),
        const Center(child: LanguageSwitch()),
        SectionTitle(tr('Synchronisation', 'Sync')),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            KeyValue(
                tr('Réseau', 'Network'),
                app.online
                    ? tr('En ligne', 'Online')
                    : tr('Hors ligne', 'Offline'),
                vColor: app.online ? BE.green : BE.orange),
            KeyValue(tr('En attente d\'envoi', 'Waiting to be sent'),
                '${app.pendingCount}'),
            KeyValue(tr('Dernier envoi', 'Last sent'),
                app.lastSync == null ? '—' : hhmm(app.lastSync!)),
            // Outil d'essai : jamais proposé avec le vrai serveur.
            if (app.api.isDemo) ...[
              const Divider(height: 8),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Simuler une coupure de réseau',
                      'Simulate a network outage')),
                  subtitle: Text(tr('Pour tester le mode hors ligne',
                      'To test offline mode')),
                  value: app.simulateOffline,
                  onChanged: app.setSimulateOffline,
                ),
              ),
            ],
            if (app.online && app.pendingCount > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  onPressed: app.flush,
                  icon: const Icon(Icons.sync),
                  label: Text(tr('Envoyer maintenant', 'Send now')),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 22),
        OutlinedButton.icon(
          onPressed: () async {
            if (app.pendingCount > 0) {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(tr('Envois en attente', 'Pending items')),
                  content: Text(tr(
                      '${app.pendingCount} envoi(s) ne sont pas encore partis. Ils restent sur le téléphone et partiront à la prochaine connexion.',
                      '${app.pendingCount} item(s) have not been sent yet. They stay on the phone and will be sent at the next connection.')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(tr('Annuler', 'Cancel'))),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(tr('Se déconnecter', 'Log out'))),
                  ],
                ),
              );
              if (ok != true) return;
            }
            await app.logout();
          },
          icon: const Icon(Icons.logout),
          label: Text(tr('Se déconnecter', 'Log out')),
        ),
        if (app.api.isDemo)
          TextButton(
            onPressed: app.resetDemo,
            child: Text(tr('Réinitialiser la démonstration', 'Reset the demo'),
                style: const TextStyle(color: BE.muted)),
          ),
        if (privacyUrl.isNotEmpty)
          TextButton(
            onPressed: () => openPrivacyPolicy(context),
            child: Text(tr('Politique de confidentialité', 'Privacy policy')),
          ),
        if (s.role == Role.client)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: BE.red),
            onPressed: () => _deleteAccount(context, app),
            child: Text(tr('Supprimer mon compte', 'Delete my account')),
          ),
        const SizedBox(height: 12),
        const Center(
          child: Text('blue energy · v1.0.0 · Blue Energy SARL',
              style: TextStyle(color: BE.faint, fontSize: 12)),
        ),
      ]),
    );
  }
}
