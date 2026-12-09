import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BookingPresencePublisher extends StatefulWidget {
  const BookingPresencePublisher({
    super.key,
    required this.client,
    required this.child,
  });

  final SupabaseClient client;
  final Widget child;

  @override
  State<BookingPresencePublisher> createState() =>
      _BookingPresencePublisherState();
}

class _BookingPresencePublisherState extends State<BookingPresencePublisher>
    with WidgetsBindingObserver {
  Timer? _heartbeat;
  bool _publishing = false;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    didChangeAppLifecycleState(
      binding.lifecycleState ?? AppLifecycleState.resumed,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _heartbeat?.cancel();
    if (state != AppLifecycleState.resumed) return;
    unawaited(_publish());
    _heartbeat = Timer.periodic(const Duration(seconds: 10), (_) => _publish());
  }

  Future<void> _publish() async {
    if (_publishing) return;
    _publishing = true;
    try {
      await widget.client
          .rpc('publish_booking_chat_presence')
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Retry on the next heartbeat. Unreachable clients age out on the server.
    } finally {
      _publishing = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _heartbeat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class BookingChatPresence extends StatefulWidget {
  const BookingChatPresence({
    super.key,
    required this.client,
    required this.bookingIds,
    required this.builder,
  });

  final SupabaseClient client;
  final Set<String> bookingIds;
  final Widget Function(BuildContext context, Set<String> online) builder;

  @override
  State<BookingChatPresence> createState() => _BookingChatPresenceState();
}

class _BookingChatPresenceState extends State<BookingChatPresence> {
  Timer? _timer;
  Set<String> _online = {};
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _observe();
  }

  @override
  void didUpdateWidget(BookingChatPresence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client ||
        !setEquals(oldWidget.bookingIds, widget.bookingIds)) {
      _online = {};
      _observe();
    }
  }

  void _observe() {
    _timer?.cancel();
    _request++;
    if (widget.bookingIds.isEmpty) return;
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.isCurrentOf(context) != false) {
        unawaited(_refresh());
      }
    });
  }

  Future<void> _refresh() async {
    final request = ++_request;
    Set<String> online;
    try {
      final ids = await widget.client
          .rpc<List<dynamic>>(
            'online_booking_chat_peers',
            params: {'p_booking_ids': widget.bookingIds.toList()},
          )
          .timeout(const Duration(seconds: 8));
      online = ids.whereType<String>().toSet();
    } catch (_) {
      online = {};
    }
    if (mounted && request == _request && !setEquals(online, _online)) {
      setState(() => _online = online);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _online);
}

class ChatPresenceAvatar extends StatelessWidget {
  const ChatPresenceAvatar({
    super.key,
    required this.online,
    required this.child,
  });

  final bool online;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      child,
      Positioned(
        right: 0,
        bottom: 1,
        child: Semantics(
          label: online ? 'Online' : 'Offline',
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: online ? const Color(0xFF3B8050) : const Color(0xFF767676),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ),
      ),
    ],
  );
}

class BookingChatHeader extends StatelessWidget {
  const BookingChatHeader({
    super.key,
    required this.client,
    required this.bookingId,
    required this.name,
    required this.avatar,
    required this.backButton,
    required this.background,
    required this.foreground,
    this.demo = false,
  });

  final SupabaseClient client;
  final String bookingId;
  final String name;
  final Widget avatar;
  final Widget backButton;
  final Color background;
  final Color foreground;
  final bool demo;

  @override
  Widget build(BuildContext context) => Material(
    color: background,
    child: SafeArea(
      bottom: false,
      child: BookingChatPresence(
        client: client,
        bookingIds: {bookingId},
        builder: (context, online) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
          child: Row(
            children: [
              backButton,
              ChatPresenceAvatar(
                online: online.contains(bookingId),
                child: avatar,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: foreground,
                      ),
                    ),
                    Text(
                      demo
                          ? 'Demo booking chat'
                          : online.contains(bookingId)
                          ? 'Active now'
                          : 'Offline',
                      style: TextStyle(fontSize: 12, color: foreground),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
