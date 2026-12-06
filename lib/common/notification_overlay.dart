import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'notifications_screen.dart';

/// Affiche chaque nouvelle notification :
///  - application ouverte : bannière qui descend du haut de l'écran (touchez pour ouvrir, glissez vers le haut pour fermer) ;
///  - application en arrière-plan : notification du système dans la barre d'état.
class NotificationOverlay extends StatefulWidget {
  const NotificationOverlay({super.key, required this.navigatorKey, required this.child});
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<NotificationOverlay> createState() => _NotificationOverlayState();
}

class _NotificationOverlayState extends State<NotificationOverlay> with WidgetsBindingObserver {
  AppState? _app;
  StreamSubscription<AppNotification>? _sub;
  Timer? _hideTimer;
  AppNotification? _current;
  bool _visible = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.read(context);
    if (!identical(app, _app)) {
      _sub?.cancel();
      _app = app;
      _sub = app.notificationStream.listen(_onNew);
      app.push.onOpen = _openCenter;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _hideTimer?.cancel();
    super.dispose();
  }

  void _onNew(AppNotification n) {
    if (!_foreground) {
      _app?.push.show(n);
      return;
    }
    HapticFeedback.lightImpact();
    _hideTimer?.cancel();
    setState(() {
      _current = n;
      _visible = true;
    });
    _hideTimer = Timer(const Duration(seconds: 5), _hide);
  }

  void _hide() {
    _hideTimer?.cancel();
    if (mounted) setState(() => _visible = false);
  }

  void _openCenter() {
    _hide();
    final nav = widget.navigatorKey.currentState;
    if (nav == null) return;
    final n = _current;
    if (n != null) _app?.markRead(n);
    nav.push(MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final n = _current;
    return Stack(children: [
      widget.child,
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: IgnorePointer(
          ignoring: !_visible,
          child: AnimatedSlide(
            offset: _visible ? Offset.zero : const Offset(0, -1.5),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              child: n == null
                  ? const SizedBox.shrink()
                  : ExcludeSemantics(
                      excluding: !_visible,
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          child: _Banner(n: n, onTap: _openCenter, onDismiss: _hide),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.n, required this.onTap, required this.onDismiss});
  final AppNotification n;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final st = notifStyle(n.kind);
    return GestureDetector(
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -150) onDismiss();
      },
      child: Material(
        color: BE.dark,
        elevation: 8,
        shadowColor: Colors.black54,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: st.bg, shape: BoxShape.circle),
                child: Icon(st.icon, size: 20, color: st.fg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(n.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w600)),
                  if (n.body.isNotEmpty)
                    Text(n.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xFFC9D0DA), fontSize: 12.5, height: 1.3)),
                ]),
              ),
              const SizedBox(width: 8),
              const Text('maintenant', style: TextStyle(color: Color(0xFF8C95A3), fontSize: 11)),
            ]),
          ),
        ),
      ),
    );
  }
}
