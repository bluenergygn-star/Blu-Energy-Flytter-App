import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'i18n.dart';
import 'widgets.dart';

/// Numéro du service client / dispatch, lu à la compilation (`SUPPORT_PHONE` dans env.json).
/// Vide : les boutons d'appel ne sont pas affichés.
const supportPhone = String.fromEnvironment('SUPPORT_PHONE');

bool get canCallSupport => supportPhone.isNotEmpty;

/// Page de la politique de confidentialité (`PRIVACY_URL` dans env.json).
/// Vide : le lien n'est pas affiché.
const privacyUrl = String.fromEnvironment('PRIVACY_URL');

Future<void> openPrivacyPolicy(BuildContext context) => _open(
    context,
    Uri.parse(privacyUrl),
    tr('Impossible d\'ouvrir la page', 'Could not open the page'));

/// Ouvre le téléphone sur le numéro du service client.
Future<void> callSupport(BuildContext context) => _open(
    context,
    Uri(scheme: 'tel', path: supportPhone),
    tr('Impossible de lancer l\'appel au $supportPhone', 'Could not call $supportPhone'));

/// Ouvre l'itinéraire vers un point dans l'application de cartes du téléphone.
Future<void> openDirections(BuildContext context, double lat, double lng) => _open(
    context,
    Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': '$lat,$lng'}),
    tr('Impossible d\'ouvrir la carte', 'Could not open the map'));

Future<void> _open(BuildContext context, Uri uri, String error) async {
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) toast(context, error, error: true);
}
