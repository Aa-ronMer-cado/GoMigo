import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../navigation/traveler_ui.dart';
import '../booking/booking_repository.dart';
import '../discovery/amigo_photo.dart';
import 'chat_repository.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.repository,
    required this.booking,
    required this.amigo,
    required this.demoEnabled,
    this.bottomNavigationBar,
  });

  final BookingRepository repository;
  final BookingRow booking;
  final BookingRow amigo;
  final bool demoEnabled;
  final Widget? bottomNavigationBar;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _composer = TextEditingController();
  late final _userId = widget.repository.userId;
  late final _bookingId = widget.booking['id'] as String;
  late Stream<List<BookingRow>> _bookingUpdates;
  late Stream<List<BookingRow>> _messages;
  ({String id, String body})? _unsent;
  bool _sending = false;
  bool _simulating = false;

  @override
  void initState() {
    super.initState();
    _bookingUpdates = widget.repository.watch(_bookingId);
    _messages = widget.repository.messages(_bookingId);
  }

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _composer.text.trim();
    if (body.isEmpty || _sending) return;

    final message = _unsent?.body == body
        ? _unsent!
        : (id: const Uuid().v4(), body: body);
    setState(() {
      _sending = true;
      _unsent = message;
    });
    try {
      await widget.repository.sendMessage(_bookingId, message.id, message.body);
      if (!mounted) return;
      _composer.clear();
      _unsent = null;
    } catch (_) {
      if (mounted)
        notifyTraveler(context, 'Could not send your message. Try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _simulateReply() async {
    setState(() => _simulating = true);
    try {
      await widget.repository.action('simulate_amigo_message', _bookingId, {
        'p_body': 'I’ll meet you at the pinned meeting point.',
      });
    } catch (_) {
      if (mounted)
        notifyTraveler(context, 'Could not send the simulated reply.');
    } finally {
      if (mounted) setState(() => _simulating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final amigo = widget.amigo;
    final demo = widget.demoEnabled && amigo['is_test'] == true;
    final available = amigo['available'] == true;
    return Scaffold(
      backgroundColor: const Color(0xFFFDF9F6),
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom == 0
          ? widget.bottomNavigationBar
          : null,
      appBar: AppBar(
        toolbarHeight: 80.4,
        leadingWidth: 54,
        titleSpacing: 0,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: const Color(0xFFEBDDD2),
        foregroundColor: travelerInk,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const TravelerAsset('finding_chevron_backward', size: 29),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Row(
          children: [
            Stack(
              children: [
                AmigoPhoto(amigo, width: 63, height: 63, radius: 40),
                if (available)
                  const Positioned(
                    right: 0,
                    bottom: 8,
                    child: TravelerAsset(
                      'chat_available',
                      size: 16,
                      height: 15,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    amigo['display_name'] as String? ?? 'Amigo',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Nunito Sans',
                      fontSize: 18.09,
                      color: travelerInk,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    demo
                        ? 'Demo booking chat'
                        : available
                        ? 'Available'
                        : 'Booking chat',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Nunito Sans',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w200,
                      color: travelerInk,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: StreamBuilder<List<BookingRow>>(
          stream: _bookingUpdates,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TravelerError(
                'Could not load the booking.',
                onRetry: () {
                  setState(
                    () => _bookingUpdates = widget.repository.watch(_bookingId),
                  );
                },
              );
            }
            final rows = snapshot.data;
            if (rows == null)
              return const Center(child: CircularProgressIndicator());
            final status = rows.isEmpty ? null : rows.first['status'];
            if (status != 'accepted' && status != 'completed') {
              return const TravelerError(
                'Chat is available for accepted and completed bookings.',
              );
            }
            final canSend = status == 'accepted';
            return Column(
              children: [
                Expanded(
                  child: StreamBuilder<List<BookingRow>>(
                    stream: _messages,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return TravelerError(
                          'Could not load messages.',
                          onRetry: () {
                            setState(
                              () => _messages = widget.repository.messages(
                                _bookingId,
                              ),
                            );
                          },
                        );
                      }
                      final messages = snapshot.data;
                      if (messages == null)
                        return const Center(child: CircularProgressIndicator());
                      if (messages.isEmpty) {
                        return Center(
                          child: Text(
                            canSend
                                ? 'Start the conversation.'
                                : 'No messages for this trip.',
                          ),
                        );
                      }
                      return ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                        itemCount: messages.length,
                        itemBuilder: (context, index) =>
                            _message(messages[index]),
                      );
                    },
                  ),
                ),
                if (canSend) ...[
                  if (demo)
                    TextButton(
                      onPressed: _simulating ? null : _simulateReply,
                      child: Text(
                        _simulating ? 'Simulating…' : 'Simulate Amigo reply',
                      ),
                    ),
                  _buildComposer(),
                ] else
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'This trip is complete. You can still read your messages.',
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildComposer() => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      8,
      24,
      MediaQuery.viewInsetsOf(context).bottom > 0 ? 8 : 41,
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: travelerBorder.withValues(alpha: .7)),
        borderRadius: BorderRadius.circular(22),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 62),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Add meeting point to message',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
              padding: EdgeInsets.zero,
              icon: const TravelerAsset('chat_plus', size: 20),
              onPressed:
                  _sending ||
                      (widget.booking['meeting_label'] as String? ?? '')
                          .trim()
                          .isEmpty
                  ? null
                  : _addMeetingPoint,
            ),
            Expanded(
              child: TextField(
                controller: _composer,
                enabled: !_sending,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(
                  fontSize: 13,
                  fontFamily: 'Nunito Sans',
                  color: travelerInk,
                ),
                decoration: const InputDecoration(
                  hintText: 'Type a message…',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                  hintStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF2F2F2F),
                  ),
                  counterText: '',
                ),
              ),
            ),
            ListenableBuilder(
              listenable: _composer,
              builder: (context, _) => IconButton(
                tooltip: 'Send message',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
                padding: EdgeInsets.zero,
                icon: _sending
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const TravelerAsset('chat_send', size: 20),
                onPressed: _sending || _composer.text.trim().isEmpty
                    ? null
                    : _send,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  void _addMeetingPoint() {
    final text = (widget.booking['meeting_label'] as String).trim();
    final current = _composer.text;
    final draft = current.trim().isEmpty ? text : '$current $text';
    if (draft.characters.length > 2000) {
      notifyTraveler(
        context,
        'Your message can contain up to 2,000 characters.',
      );
      return;
    }
    _composer.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
  }

  Widget _message(BookingRow row) {
    final mine = row['sender_id'] == _userId;
    final sender = mine
        ? 'You'
        : widget.amigo['display_name'] as String? ?? 'Amigo';
    final time = DateTime.tryParse(row['created_at'] as String? ?? '');
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: .85,
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
            decoration: BoxDecoration(
              color: mine ? travelerSage : Colors.white,
              border: Border.all(color: travelerBorder),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row['body'] as String,
                  style: const TextStyle(color: travelerInk),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (row['is_test'] == true) 'Simulated reply' else sender,
                    if (time != null)
                      TimeOfDay.fromDateTime(time.toLocal()).format(context),
                  ].join(' · '),
                  style: const TextStyle(color: travelerInk, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
