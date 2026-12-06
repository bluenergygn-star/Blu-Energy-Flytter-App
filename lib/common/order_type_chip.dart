import 'package:flutter/material.dart';

import '../core/widgets.dart';
import '../data/models.dart';

/// Pastille « Livraison de gaz », « Achat de gaz », « Livraison de matériel », « Achat de matériel ».
/// Le client, le vendeur et le livreur voient le même libellé pour une même commande.
class OrderTypeChip extends StatelessWidget {
  const OrderTypeChip(this.type, {super.key});
  final OrderType type;

  @override
  Widget build(BuildContext context) => StatusChip(
        type.label,
        tone: type.isPurchase ? ChipTone.orange : ChipTone.lightBlue,
        icon: type.isEquipment
            ? Icons.build_outlined
            : (type.isPurchase ? Icons.storefront_outlined : Icons.local_shipping_outlined),
      );
}
