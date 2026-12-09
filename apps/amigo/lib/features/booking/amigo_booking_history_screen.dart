import 'package:flutter/material.dart';
import 'package:gomigo_shared_widgets/booking_chat_presence.dart';
import 'package:gomigo_shared_widgets/booking_lifecycle.dart';

import 'amigo_booking_repository.dart';
import 'booking_history_card.dart';
import 'booking_widgets.dart';

class AmigoBookingHistoryScreen extends StatefulWidget {
  const AmigoBookingHistoryScreen({
    super.key,
    required this.repository,
    required this.onOpenBooking,
    this.onOpenMap,
    this.messagesOnly = false,
    this.pendingOnly = false,
  });

  final AmigoBookingRepository repository;
  final ValueChanged<AmigoBooking> onOpenBooking;
  final ValueChanged<AmigoBooking>? onOpenMap;
  final bool messagesOnly;
  final bool pendingOnly;

  @override
  State<AmigoBookingHistoryScreen> createState() =>
      _AmigoBookingHistoryScreenState();
}

class _AmigoBookingHistoryScreenState extends State<AmigoBookingHistoryScreen> {
  late Stream<List<AmigoBooking>> _bookings = _loadBookings();
  String? _filter;

  bool get _isHistory => !widget.messagesOnly && !widget.pendingOnly;

  Stream<List<AmigoBooking>> _loadBookings() =>
      widget.repository.history(includeTravelerRatings: _isHistory);

  void _retry() => setState(() => _bookings = _loadBookings());

  @override
  Widget build(BuildContext context) {
    final title = widget.messagesOnly
        ? 'Messages'
        : widget.pendingOnly
        ? 'Booking Requests'
        : 'Booking History';
    return Scaffold(
      appBar: _isHistory
          ? AppBar(
              backgroundColor: bookingSage,
              foregroundColor: bookingInk,
              elevation: 0,
              centerTitle: false,
              toolbarHeight: 49,
              titleSpacing: 11,
              titleTextStyle: const TextStyle(
                color: bookingInk,
                fontFamily: 'Nunito Sans',
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
              title: Text(title),
            )
          : bookingHeader(context, title),
      body: _isHistory
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 20, 24, 7),
                  child: Text(
                    'Keep track of your traveler bookings.',
                    style: TextStyle(color: bookingMuted, fontSize: 15),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: BookingHistoryFilters(
                    selected: _filter,
                    onSelected: (status) => setState(() => _filter = status),
                  ),
                ),
                Expanded(child: _results()),
              ],
            )
          : _results(),
    );
  }

  Widget _results() => StreamBuilder(
    stream: _bookings,
    builder: (context, snapshot) {
      if (snapshot.hasError && !snapshot.hasData) {
        return Center(
          child: BookingRetry('Could not load bookings.', onRetry: _retry),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final visible = snapshot.data!.where((booking) {
        if (widget.messagesOnly) return booking.hasConversation;
        if (widget.pendingOnly) return booking.status == 'pending';
        return matchesBookingHistory(booking.status, _filter);
      }).toList();
      Widget list(Set<String> online) => RefreshIndicator(
        onRefresh: () async => _retry(),
        child: ListView(
          key: _isHistory ? ValueKey(_filter) : null,
          padding: _isHistory
              ? const EdgeInsets.fromLTRB(23, 15, 17, 20)
              : const EdgeInsets.fromLTRB(22, 18, 16, 20),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (snapshot.hasError)
              BookingRetry('Live updates are unavailable.', onRetry: _retry),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  widget.messagesOnly
                      ? 'You can message a Traveler once you accept their booking.'
                      : widget.pendingOnly
                      ? 'No new booking requests.'
                      : switch (_filter) {
                          'completed' => 'No completed bookings.',
                          'cancelled' => 'No cancelled bookings.',
                          _ => 'No bookings to show.',
                        },
                ),
              ),
            for (final booking in visible)
              Padding(
                key: ValueKey(booking.id),
                padding: const EdgeInsets.only(bottom: 10),
                child: _isHistory
                    ? BookingHistoryCard(
                        booking: booking,
                        onOpen: () => widget.onOpenBooking(booking),
                        onOpenMap:
                            booking.status == 'completed' &&
                                widget.onOpenMap != null
                            ? () => widget.onOpenMap!(booking)
                            : null,
                      )
                    : _BookingListCard(
                        booking: booking,
                        online: widget.messagesOnly
                            ? online.contains(booking.id)
                            : null,
                        action: widget.messagesOnly
                            ? 'Open chat'
                            : 'View details',
                        onOpen: () => widget.onOpenBooking(booking),
                      ),
              ),
          ],
        ),
      );
      if (!widget.messagesOnly) return list(const {});
      return BookingChatPresence(
        client: widget.repository.client,
        bookingIds: {for (final booking in visible) booking.id},
        builder: (_, online) => list(online),
      );
    },
  );
}

class _BookingListCard extends StatelessWidget {
  const _BookingListCard({
    required this.booking,
    required this.action,
    required this.online,

    required this.onOpen,
  });

  final AmigoBooking booking;
  final String action;
  final bool? online;

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final positive = booking.hasConversation;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (online case final active?)
                    ChatPresenceAvatar(
                      online: active,
                      child: BookingAvatar(booking.travelerName),
                    )
                  else
                    BookingAvatar(booking.travelerName),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      booking.travelerName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      bookingStatus(booking.status),
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: positive ? bookingGreen : bookingRust,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                bookingSchedule(context, booking),
                style: const TextStyle(fontSize: 13),
              ),
              Row(
                children: [
                  bookingAsset('area_pin'),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      booking.meetingPoint,
                      style: const TextStyle(color: bookingMuted, fontSize: 12),
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onOpen,
                  style: TextButton.styleFrom(
                    backgroundColor: bookingSage,
                    foregroundColor: bookingInk,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(48, 34),
                    shape: const StadiumBorder(),
                  ),
                  label: Text(
                    action,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: bookingAsset('chevron_forward'),
                  iconAlignment: IconAlignment.end,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
