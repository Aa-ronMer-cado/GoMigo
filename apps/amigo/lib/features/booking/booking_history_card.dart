import 'package:flutter/material.dart';

import 'amigo_booking_repository.dart';
import 'booking_widgets.dart';

class BookingHistoryCard extends StatelessWidget {
  const BookingHistoryCard({
    super.key,
    required this.booking,
    required this.onOpen,
    this.onOpenMap,
  });

  final AmigoBooking booking;
  final VoidCallback onOpen;
  final VoidCallback? onOpenMap;

  static const _text = Color(0xFF2F2F2F);
  static const _negative = Color(0xFFAD4842);

  @override
  Widget build(BuildContext context) {
    final rating = booking.travelerRating;
    final cancelled =
        booking.status == 'cancelled' || booking.status == 'declined';
    final statusColor = cancelled
        ? _negative
        : booking.hasConversation
        ? bookingGreen
        : bookingMuted;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(21, 14, 18, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: SizedBox.square(
                      dimension: 51,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          bookingAsset('history_avatar'),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                bookingInitials(booking.travelerName),
                                style: const TextStyle(
                                  color: _text,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            booking.travelerName,
                            style: const TextStyle(
                              color: _text,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (rating != null && rating >= 1 && rating <= 5)
                            Semantics(
                              label: 'Traveler rating $rating out of 5',
                              child: Wrap(
                                children: [
                                  for (var star = 0; star < rating; star++)
                                    bookingAsset('history_star'),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: 10,
                        right: cancelled ? 4 : 9,
                      ),
                      child: Align(
                        alignment: Alignment.topRight,
                        child: Text(
                          bookingStatus(booking.status),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 3),
                child: Semantics(
                  label: 'Philippine time',
                  child: Text(
                    _schedule(context),
                    style: const TextStyle(
                      color: _text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: ColorFiltered(
                            colorFilter: const ColorFilter.mode(
                              bookingMuted,
                              BlendMode.srcIn,
                            ),
                            child: bookingAsset('area_pin'),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            booking.meetingPoint,
                            style: const TextStyle(
                              color: bookingMuted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: onOpenMap ?? onOpen,
                    style: TextButton.styleFrom(
                      backgroundColor: cancelled
                          ? const Color(0xFFDA7770)
                          : const Color(0xFFC6D5AF),
                      foregroundColor: _text,
                      padding: const EdgeInsets.fromLTRB(8, 2, 6, 2),
                      minimumSize: const Size(81, 24),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontFamily: 'Nunito Sans',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(onOpenMap == null ? 'View Details' : 'View Route'),
                        bookingAsset('chevron_forward'),
                      ],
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

  String _schedule(BuildContext context) {
    final format = MaterialLocalizations.of(context);
    final starts = bookingPhilippineTime(booking.startsAt);
    final ends = bookingPhilippineTime(booking.endsAt);
    String date(DateTime day) =>
        [format.formatShortMonthDay(day), format.formatYear(day)].join(', ');
    return [
      date(starts),
      '  •  ',
      bookingTime(context, booking.startsAt),
      ' – ',
      if (!DateUtils.isSameDay(starts, ends)) ...[date(ends), '  •  '],
      bookingTime(context, booking.endsAt),
    ].join();
  }
}
