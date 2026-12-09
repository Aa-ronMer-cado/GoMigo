import 'package:flutter/material.dart';

String bookingLifecycleStatus(Map<String, dynamic> booking) {
  final status = booking['status'] as String;
  return status == 'accepted' && booking['session_started_at'] != null
      ? 'active'
      : status;
}

bool isOpenBookingSession(String status) =>
    status == 'accepted' || status == 'active';

bool canRequestBookingCancellation(String status) =>
    status == 'pending' || status == 'accepted';

const openBookingMessage =
    'Finish or cancel your ongoing booking before requesting another.';

bool blocksNewBooking(String status) =>
    status == 'pending' || isOpenBookingSession(status);

Map<String, dynamic>? bookingToTrack(Iterable<Map<String, dynamic>> bookings) {
  final sessions = bookings.where(
    (booking) => isOpenBookingSession(bookingLifecycleStatus(booking)),
  );
  final active = sessions.where(
    (booking) => bookingLifecycleStatus(booking) == 'active',
  );
  if (active.firstOrNull case final booking?) return booking;

  final now = DateTime.now();
  final upcoming =
      sessions
          .where(
            (booking) =>
                DateTime.parse(booking['ends_at'] as String).isAfter(now),
          )
          .toList()
        ..sort(
          (a, b) => DateTime.parse(
            a['starts_at'] as String,
          ).compareTo(DateTime.parse(b['starts_at'] as String)),
        );
  return upcoming.firstOrNull ?? sessions.firstOrNull;
}

String? bookingCancellationBlock(String paymentStatus) =>
    switch (paymentStatus) {
      'paid' =>
        'Contact GoMigo support for a refund decision before cancelling.',
      'pending' =>
        'The Traveler needs to close the open test checkout before cancelling.',
      _ => null,
    };

Future<bool?> confirmBookingCancellation(BuildContext context) =>
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this booking?'),
        content: const Text(
          'Both participants will see the booking as cancelled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel Booking'),
          ),
        ],
      ),
    );

bool matchesBookingHistory(String status, String? filter) =>
    (status == 'completed' || status == 'cancelled') &&
    (filter == null || status == filter);

class BookingHistoryFilters extends StatelessWidget {
  const BookingHistoryFilters({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) => Align(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 324),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        children: [
          for (final (label, status) in const [
            ('All', null),
            ('Completed', 'completed'),
            ('Cancelled', 'cancelled'),
          ])
            Semantics(
              selected: selected == status,
              child: TextButton(
                onPressed: () => onSelected(status),
                style: TextButton.styleFrom(
                  foregroundColor: selected == status
                      ? Colors.white
                      : const Color(0xFF78655B),
                  backgroundColor: selected == status
                      ? const Color(0xFFA84B32)
                      : Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(96, 34),
                  tapTargetSize: MaterialTapTargetSize.padded,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                  side: BorderSide(
                    color: selected == status
                        ? const Color(0xFFA84B32)
                        : const Color(0xFFD9C7B6),
                  ),
                ),
                child: Text(label, textAlign: TextAlign.center),
              ),
            ),
        ],
      ),
    ),
  );
}
