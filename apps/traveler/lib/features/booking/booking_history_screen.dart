import 'package:flutter/material.dart';
import 'package:gomigo_shared_widgets/booking_chat_presence.dart';
import 'package:gomigo_shared_widgets/booking_lifecycle.dart';

import '../../navigation/traveler_ui.dart';
import '../chat/chat_screen.dart';
import '../discovery/amigo_photo.dart';
import 'booking_detail_screen.dart';
import 'booking_repository.dart';

class BookingHistoryScreen extends StatefulWidget {
  const BookingHistoryScreen({
    super.key,
    required this.repository,
    this.messages = false,
    this.routeNavigation,
    this.onFindAmigo,
  }) : _updates = false;

  const BookingHistoryScreen.updates({
    super.key,
    required this.repository,
    this.routeNavigation,
    this.onFindAmigo,
  }) : messages = false,
       _updates = true;

  final BookingRepository repository;
  final bool messages;
  final bool _updates;
  final Widget Function(int)? routeNavigation;
  final VoidCallback? onFindAmigo;

  @override
  State<BookingHistoryScreen> createState() => _BookingHistoryScreenState();
}

class _BookingHistoryScreenState extends State<BookingHistoryScreen> {
  late Stream<List<BookingRow>> _history;
  late Future<List<BookingRow>> _amigos;
  late Future<bool> _demo;
  late Future<Map<String, double>> _ratings;
  String? _status;
  bool _openingUpdate = false;
  bool get _isHistory => !widget.messages && !widget._updates;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _history = widget.repository.history();
    _amigos = widget.repository.amigos();
    _demo = widget.repository.demoEnabled().catchError((_) => false);
    if (!widget.messages) _ratings = widget.repository.amigoRatings();
  }

  Future<void> _open(BookingRow booking, BookingRow amigo) async {
    var current = booking;
    if (widget._updates) {
      if (_openingUpdate) return;
      _openingUpdate = true;
      try {
        final result = await widget.repository.findBooking(
          booking['id'] as String,
        );
        if (!mounted) return;
        if (result == null) {
          notifyTraveler(context, 'This booking is unavailable.');
          return;
        }
        current = result;
      } catch (_) {
        if (mounted)
          notifyTraveler(context, 'Could not open this booking. Try again.');
        return;
      } finally {
        _openingUpdate = false;
      }
    }
    final demo = widget.messages ? await _demo : false;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => widget.messages
            ? ChatScreen(
                repository: widget.repository,
                booking: booking,
                amigo: amigo,
                demoEnabled: demo && amigo['is_test'] == true,
                bottomNavigationBar: widget.routeNavigation?.call(3),
              )
            : BookingDetailScreen(
                routeNavigation: widget.routeNavigation,
                onFindAmigo: widget.onFindAmigo,
                repository: widget.repository,
                booking: current,
                amigo: amigo,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: widget.messages ? null : const Color(0xFFFAEFE5),
    appBar: travelerHeader(
      widget.messages
          ? 'Messages'
          : widget._updates
          ? 'Booking updates'
          : 'Booking History',
    ),
    body: !_isHistory
        ? _results()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: Text('Keep track of your traveler bookings.'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: BookingHistoryFilters(
                  selected: _status,
                  onSelected: (status) => setState(() => _status = status),
                ),
              ),
              Expanded(child: _results()),
            ],
          ),
  );

  Widget _results() => FutureBuilder(
    future: _amigos,
    builder: (context, amigoSnapshot) {
      if (amigoSnapshot.hasError)
        return TravelerError(
          'Could not load booking details.',
          onRetry: () => setState(_load),
        );
      if (!amigoSnapshot.hasData)
        return const Center(child: CircularProgressIndicator());
      final catalog = {
        for (final amigo in amigoSnapshot.data!) amigo['id']: amigo,
      };
      return StreamBuilder(
        stream: _history,
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return TravelerError(
              'Could not load bookings.',
              onRetry: () => setState(_load),
            );
          final rows = snapshot.data;
          if (rows == null)
            return const Center(child: CircularProgressIndicator());
          final visible = rows.where((row) {
            final status = bookingLifecycleStatus(row);
            if (widget._updates) return true;
            return widget.messages
                ? (isOpenBookingSession(status) || status == 'completed')
                : matchesBookingHistory(status, _status);
          }).toList();
          Widget list(Set<String> online) => RefreshIndicator(
            onRefresh: () async => setState(_load),
            child: ListView(
              key: _isHistory ? ValueKey(_status) : null,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              children: [
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Text(
                      widget.messages
                          ? 'Messages appear after an Amigo accepts a booking.'
                          : widget._updates
                          ? 'No booking updates.'
                          : _status == null
                          ? 'No bookings to show.'
                          : 'No $_status bookings.',
                    ),
                  ),
                for (final booking in visible)
                  if (widget.messages)
                    _message(
                      booking,
                      catalog[booking['amigo_id']] ?? {'display_name': 'Amigo'},
                      online.contains(booking['id']),
                    )
                  else
                    FutureBuilder(
                      future: _ratings,
                      builder: (context, ratings) {
                        final amigo =
                            catalog[booking['amigo_id']] ??
                            {'display_name': 'Amigo'};
                        return _BookingCard(
                          booking: booking,
                          amigo: amigo,
                          rating: ratings.data?[booking['amigo_id']],
                          onTap: () => _open(booking, amigo),
                        );
                      },
                    ),
              ],
            ),
          );
          if (!widget.messages) return list(const {});
          return BookingChatPresence(
            client: widget.repository.client,
            bookingIds: {
              for (final booking in visible) booking['id'] as String,
            },
            builder: (_, online) => list(online),
          );
        },
      );
    },
  );

  Widget _message(BookingRow booking, BookingRow amigo, bool online) {
    final date = philippineWallTime(
      DateTime.parse(booking['starts_at'] as String),
    );
    final dateLabel = MaterialLocalizations.of(context).formatMediumDate(date);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TravelerCard(
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: ListTile(
            leading: ChatPresenceAvatar(
              online: online,
              child: AmigoPhoto(amigo, width: 46, height: 46, radius: 24),
            ),
            title: Text(
              amigo['display_name'] as String,
              style: const TextStyle(
                color: travelerInk,
                fontWeight: FontWeight.w900,
              ),
            ),
            subtitle: Text(
              '$dateLabel · ${TimeOfDay.fromDateTime(date).format(context)} PHT\n${booking['meeting_label']}',
            ),
            isThreeLine: true,
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  statusLabel(bookingLifecycleStatus(booking)),
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
            onTap: () => _open(booking, amigo),
          ),
        ),
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({
    required this.booking,
    required this.amigo,
    required this.rating,
    required this.onTap,
  });
  final BookingRow booking;
  final BookingRow amigo;
  final double? rating;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = bookingLifecycleStatus(booking);
    final (badge, statusColor) = switch (status) {
      'accepted' ||
      'active' ||
      'completed' => (const Color(0xFF6B8F71), const Color(0xFF36563A)),
      'declined' ||
      'cancelled' => (const Color(0xFFDA7770), const Color(0xFF9A342A)),
      _ => (travelerRust, travelerInk),
    };
    final name = amigo['display_name'] as String;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.characters.first.toUpperCase())
        .join();
    final start = philippineWallTime(
      DateTime.parse(booking['starts_at'] as String),
    );
    final end = philippineWallTime(
      DateTime.parse(booking['ends_at'] as String),
    );
    final dates = MaterialLocalizations.of(context);
    final startDay = dates.formatMediumDate(start);
    final endDay = dates.formatMediumDate(end);
    final range =
        '$startDay · ${TimeOfDay.fromDateTime(start).format(context)} – '
        '${endDay == startDay ? '' : '$endDay · '}${TimeOfDay.fromDateTime(end).format(context)} PHT';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 3),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (amigo['photo_url'] != null ||
                            amigo['storage_photo_url'] != null)
                          AmigoPhoto(amigo, width: 50, height: 50, radius: 25)
                        else
                          CircleAvatar(
                            radius: 25,
                            backgroundColor: const Color(0xFFE8D9CC),
                            child: Text(
                              initials,
                              style: const TextStyle(color: travelerInk),
                            ),
                          ),
                        const SizedBox(width: 11),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  color: travelerInk,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              if (rating case final value?)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 16,
                                      color: Color(0xFFC18E4F),
                                    ),
                                    Text(value.toStringAsFixed(1)),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Text(
                      statusLabel(status),
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 5, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            range,
                            style: const TextStyle(color: travelerInk),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 16,
                                color: travelerRust,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(booking['meeting_label'] as String),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    constraints: const BoxConstraints(
                      minWidth: 94,
                      minHeight: 65,
                    ),
                    padding: const EdgeInsets.fromLTRB(13, 15, 10, 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: badge,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.elliptical(66, 49),
                      ),
                    ),
                    child: Text(
                      pesos(booking['total_centavos']),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        shadows: [
                          Shadow(color: Color(0x99000000), blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
