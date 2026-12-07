import 'package:flutter/foundation.dart';

/// Langue de l'application : français (par défaut) ou anglais.
final appLanguage = ValueNotifier<String>('fr');

bool get isEnglish => appLanguage.value == 'en';

/// Texte dans la langue choisie.
String tr(String fr, String en) => isEnglish ? en : fr;

/// Nombre décimal : virgule en français, point en anglais.
String dec(String number) => isEnglish ? number : number.replaceAll('.', ',');

/// Traduit à l'affichage une valeur enregistrée ou envoyée au serveur en français
/// (créneau, matériel, motif, repère…). Un texte inconnu est rendu tel quel.
String trv(String value) => isEnglish ? _values[value] ?? value : value;

const _values = {
  // Créneaux, matériel, contrôles
  'Au plus tôt': 'As soon as possible',
  'Détendeur': 'Regulator',
  'Détendeurs': 'Regulators',
  'Tuyau': 'Hose',
  'Tuyau 1,5 m': 'Hose 1.5 m',
  'Tuyaux 1,5 m': 'Hoses 1.5 m',
  'Joint': 'Seal',
  'Joints': 'Seals',
  'Balance de pesée': 'Weighing scale',
  'Extincteur': 'Fire extinguisher',
  'Présentoir et cage': 'Display stand and cage',
  'étalonnée le 10/10/2026': 'calibrated on 10/10/2026',
  'contrôle avant 01/2027': 'inspection due before 01/2027',
  'cadenas posé': 'padlock fitted',
  'seuil : 4': 'threshold: 4',
  'seuil : 5': 'threshold: 5',
  'paquet de 10 · seuil : 20': 'pack of 10 · threshold: 20',
  // Signalements et motifs d'échec
  'Poids incorrect': 'Wrong weight',
  'Fuite ou odeur de gaz': 'Leak or smell of gas',
  'Collerette rompue ou absente': 'Collar broken or missing',
  'Bouteille abîmée': 'Damaged bottle',
  'Retard important': 'Long delay',
  'Comportement du livreur': 'Driver behaviour',
  'Client absent': 'Customer absent',
  'Adresse introuvable': 'Address not found',
  'Client injoignable': 'Customer unreachable',
  'Refus du client': 'Refused by customer',
  'Autre': 'Other',
  // Adresses et repères
  'Kipé · domicile': 'Kipé · home',
  'Taouyah · sœur': 'Taouyah · sister',
  'Près de la pharmacie Aïcha, portail vert': 'Near the Aïcha pharmacy, green gate',
  'Près de la pharmacie Aïcha · portail vert, deuxième maison à droite':
      'Near the Aïcha pharmacy · green gate, second house on the right',
  'Après la mosquée, portail bleu': 'After the mosque, blue gate',
  'Après la mosquée, maison bleue': 'After the mosque, blue house',
  'Derrière la boulangerie, portail noir': 'Behind the bakery, black gate',
  'Rue KA-014, entrée de service': 'Street KA-014, service entrance',
  'Marché de Matoto, boutique de tissus': 'Matoto market, fabric shop',
  'Carrefour, boutique Le Soleil': 'Crossroads, Le Soleil shop',
  'Face à l\'école, portail bleu': 'Opposite the school, blue gate',
  'Au point de vente': 'At the point of sale',
  'À retirer au point de vente': 'To be picked up at the point of sale',
  'Kipé, près du rond-point': 'Kipé, near the roundabout',
  'Taouyah, après la mosquée': 'Taouyah, after the mosque',
  'Rue KA-020, face à la station': 'Street KA-020, opposite the filling station',
  'Lambanyi, carrefour': 'Lambanyi, crossroads',
  'Matoto marché': 'Matoto market',
  // Données de démonstration
  'Merci d\'appeler en arrivant, la sonnette ne marche pas.': 'Please call on arrival, the doorbell does not work.',
  'Livrer par l\'arrière, 3 bouteilles.': 'Deliver at the back, 3 bottles.',
  'Son ancien détendeur fuit : reprendre la pièce usée.': 'The old regulator is leaking: take back the worn part.',
  '8 mois': '8 months',
  '5 mois': '5 months',
  '3 mois': '3 months',
  '1 an': '1 year',
  '2 nov.': '2 Nov',
  '31 oct.': '31 Oct',
  '30 oct.': '30 Oct',
  'Livrée chez vous · 12,5 kg': 'Delivered to you · 12.5 kg',
  'Remplissage': 'Filling',
  'Contrôle dépôt': 'Depot inspection',
  'MERCI': 'THANK YOU',
};
