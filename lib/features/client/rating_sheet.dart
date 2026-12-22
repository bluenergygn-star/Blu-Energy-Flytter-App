import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Invitation à noter la dernière livraison.
class RatingCard extends StatelessWidget {
  const RatingCard({super.key, required this.order});
  final GasOrder order;

  @override
  Widget build(BuildContext context) => BeCard(
        child: Row(children: [
          const Icon(Icons.star_rounded, color: BE.orange),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Comment s’est passée la livraison ?', 'How was the delivery?'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(order.ref, style: const TextStyle(color: BE.muted, fontSize: 12.5)),
            ]),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => RatingSheet.open(context, order),
            child: Text(tr('Noter', 'Rate')),
          ),
        ]),
      );
}

/// Note de 1 à 5 étoiles avec un court commentaire facultatif.
class RatingSheet extends StatefulWidget {
  const RatingSheet({super.key, required this.order});
  final GasOrder order;

  static Future<void> open(BuildContext context, GasOrder order) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => RatingSheet(order: order),
      );

  @override
  State<RatingSheet> createState() => _RatingSheetState();
}

class _RatingSheetState extends State<RatingSheet> {
  final _comment = TextEditingController();
  int _stars = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final app = AppScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await app.rateOrder(widget.order, _stars, _comment.text);
      if (!mounted) return;
      toast(context, tr('Merci pour votre avis !', 'Thank you for your feedback!'));
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      // Dans la feuille : une bannière en bas d'écran serait cachée derrière elle.
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Noter la livraison ${widget.order.ref}', 'Rate delivery ${widget.order.ref}'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  key: Key('star$i'),
                  tooltip: tr('$i sur 5', '$i out of 5'),
                  iconSize: 38,
                  color: BE.orange,
                  onPressed: () => setState(() => _stars = i),
                  icon: Icon(i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded),
                ),
            ]),
            const SizedBox(height: 8),
            TextField(
              controller: _comment,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: tr('Un commentaire (facultatif)', 'A comment (optional)')),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: BE.red)),
              ),
            FilledButton(
              onPressed: _stars == 0 || _busy ? null : _send,
              child: Text(tr('Envoyer', 'Send')),
            ),
          ]),
        ),
      );
}
