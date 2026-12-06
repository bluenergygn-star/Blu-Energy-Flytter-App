import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/app_state.dart';

/// Profil commun aux trois espaces : compte, synchronisation, déconnexion.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.extra = const []});
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.session!;
    return Scaffold(
      appBar: AppBar(title: const Text('Mon compte'), automaticallyImplyLeading: false),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        BeCard(
          child: Row(children: [
            Avatar(s.name, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                Text('+224 ${s.phone}', style: const TextStyle(color: BE.muted)),
                const SizedBox(height: 6),
                StatusChip(
                  s.role == Role.vendor ? 'Vendeur · ${app.site.name}' : s.role.label,
                ),
              ]),
            ),
          ]),
        ),
        ...extra,
        const SectionTitle('Synchronisation'),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            KeyValue('Réseau', app.online ? 'En ligne' : 'Hors ligne',
                vColor: app.online ? BE.green : BE.orange),
            KeyValue('En attente d\'envoi', '${app.pendingCount}'),
            KeyValue('Dernier envoi', app.lastSync == null ? '—' : hhmm(app.lastSync!)),
            const Divider(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Simuler une coupure de réseau'),
              subtitle: const Text('Pour tester le mode hors ligne'),
              value: app.simulateOffline,
              onChanged: app.setSimulateOffline,
            ),
            if (app.online && app.pendingCount > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  onPressed: app.flush,
                  icon: const Icon(Icons.sync),
                  label: const Text('Envoyer maintenant'),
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
                  title: const Text('Envois en attente'),
                  content: Text(
                      '${app.pendingCount} envoi(s) ne sont pas encore partis. Ils restent sur le téléphone et partiront à la prochaine connexion.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Se déconnecter')),
                  ],
                ),
              );
              if (ok != true) return;
            }
            await app.logout();
          },
          icon: const Icon(Icons.logout),
          label: const Text('Se déconnecter'),
        ),
        if (app.api.isDemo)
          TextButton(
            onPressed: app.resetDemo,
            child: const Text('Réinitialiser la démonstration', style: TextStyle(color: BE.muted)),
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
