import '../core/i18n.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../core/contact.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/app_state.dart';

/// Discussion (service client ou livreur). Les numéros restent masqués.
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.initial,
    this.quickReplies = const [],
    this.notice,
    this.isSupport = false,
    this.embedded = false,
    this.thread,
  });

  final String title;
  final String subtitle;
  final List<ChatMessage> initial;
  final List<String> quickReplies;
  final String? notice;
  final bool isSupport;

  /// Affiché dans un onglet (sans bouton retour).
  final bool embedded;

  /// Discussion sur le serveur : `support` ou `order:<référence>`.
  /// Sans serveur (démonstration) ou sans fil, la discussion reste locale.
  final String? thread;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late List<ChatMessage> _messages = List.of(widget.initial);
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _poll;
  bool _loaded = false;
  int _seq = 0;
  String? _error;

  bool get _live =>
      widget.thread != null && !AppScope.of(context).api.isDemo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    if (_live) {
      _messages = [];
      _refresh();
      _poll = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });

  Future<void> _refresh() async {
    try {
      final list = await AppScope.of(context).api.fetchChat(widget.thread!);
      if (!mounted || list == null) return;
      final grew = list.length > _messages.length;
      setState(() {
        _messages = list;
        _error = null;
      });
      if (grew) _toEnd();
    } catch (_) {
      if (mounted && _messages.isEmpty) {
        setState(() => _error = tr('Discussion indisponible pour le moment',
            'Chat unavailable right now'));
      }
    }
  }

  Future<void> _send(String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    _ctrl.clear();
    setState(() =>
        _messages = [..._messages, ChatMessage(t, mine: true, time: hhmm(DateTime.now()))]);
    _toEnd();
    if (!_live) return;
    try {
      await AppScope.of(context).api.sendChat(widget.thread!, t,
          '${DateTime.now().microsecondsSinceEpoch}-${_seq++}');
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      toast(context, tr('Message non envoyé. Réessayez.', 'Message not sent. Try again.'));
      _ctrl.text = t;
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        centerTitle: false,
        titleSpacing: widget.embedded ? 16 : 0,
        title: Row(children: [
          widget.isSupport ? const BlueSymbol(size: 38) : Avatar(widget.title, size: 38, online: true),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              Text(widget.subtitle, style: const TextStyle(fontSize: 12, color: BE.green)),
            ]),
          ),
        ]),
        actions: [
          // Seul le service client a un numéro public : le livreur reste joignable par message.
          if (canCallSupport && widget.thread == 'support')
            IconButton(
              onPressed: () => callSupport(context),
              icon: const Icon(Icons.call_outlined, color: BE.blue),
            ),
        ],
      ),
      body: Column(children: [
        if (widget.notice != null)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: BE.blueLight, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Icon(Icons.shield_outlined, size: 16, color: BE.blue),
              const SizedBox(width: 8),
              Expanded(child: Text(widget.notice!, style: const TextStyle(color: BE.blue, fontSize: 12.5))),
            ]),
          ),
        Expanded(
          child: ListView(controller: _scroll, padding: const EdgeInsets.all(16), children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!, style: const TextStyle(color: BE.muted), textAlign: TextAlign.center),
              ),
            for (final m in _messages) _bubble(m),
            if (widget.quickReplies.isNotEmpty)
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final q in widget.quickReplies)
                  ActionChip(
                    label: Text(q,
                        style: TextStyle(color: q.contains('fuite') || q.contains('problème') || q.contains('leak') || q.contains('problem') ? BE.red : BE.blue)),
                    onPressed: () => _send(q),
                    backgroundColor: Colors.white,
                    side: BorderSide(
                        color: q.contains('fuite') || q.contains('problème') || q.contains('leak') || q.contains('problem') ? BE.red : BE.blue),
                  ),
              ]),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  onSubmitted: _send,
                  decoration: InputDecoration(
                    hintText: tr('Écrire un message', 'Write a message'),
                    prefixIcon: const Icon(Icons.attach_file, color: BE.muted),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(30)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(30), borderSide: const BorderSide(color: BE.border)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: BE.blue,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _send(_ctrl.text),
                  child: const SizedBox(width: 50, height: 50, child: Icon(Icons.send, color: Colors.white)),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _bubble(ChatMessage m) => Align(
        alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .75),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          decoration: BoxDecoration(
            color: m.mine ? BE.blue : Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.text, style: TextStyle(color: m.mine ? Colors.white : BE.text, fontSize: 15)),
            const SizedBox(height: 4),
            Text(m.author == null ? m.time : '${m.time} · ${m.author}',
                style: TextStyle(color: m.mine ? Colors.white70 : BE.muted, fontSize: 11)),
          ]),
        ),
      );
}
