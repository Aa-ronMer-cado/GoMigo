import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:gomigo_shared_widgets/booking_result_mark.dart';

import '../../navigation/traveler_ui.dart';
import '../discovery/amigo_photo.dart';
import '../discovery/discovery_repository.dart';
import 'booking_repository.dart';

class BookingStatusView extends StatelessWidget {
  const BookingStatusView({
    super.key,
    required this.booking,
    required this.amigo,
    required this.repository,
    required this.details,
    required this.onFindAmigo,
    this.trailingAction,
    this.onRetry,
  });

  final BookingRow booking;
  final BookingRow amigo;
  final BookingRepository repository;
  final List<Widget> details;
  final VoidCallback onFindAmigo;
  final Widget? trailingAction;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final pending = booking['status'] == 'pending';
    return Scaffold(
      backgroundColor: const Color(0xFFFAEFE5),
      body: SafeArea(
        child: Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) => ListView(
                key: ValueKey(booking['status']),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  if (onRetry != null)
                    TravelerError(
                      'Live updates are unavailable.',
                      onRetry: onRetry,
                    ),
                  if (pending)
                    _WaitingForConfirmation(
                      name: amigo['display_name'] as String? ?? 'Your Amigo',
                      height: constraints.maxHeight,
                    )
                  else
                    _DeclinedRequest(
                      booking: booking,
                      amigo: amigo,
                      repository: repository,
                      onFindAmigo: onFindAmigo,
                    ),
                  ExpansionTile(
                    key: ValueKey(pending),
                    title: const Text('Booking details'),
                    childrenPadding: const EdgeInsets.only(bottom: 16),
                    children: details,
                  ),
                  if (trailingAction case final action?) action,
                ],
              ),
            ),
            if (Navigator.of(context).canPop())
              const Align(
                alignment: Alignment.topLeft,
                child: BackButton(color: travelerInk),
              ),
          ],
        ),
      ),
    );
  }
}

class _WaitingForConfirmation extends StatelessWidget {
  const _WaitingForConfirmation({required this.name, required this.height});
  final String name;
  final double height;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(height: math.min(height * .152, 133)),
      Image.asset(
        'assets/figma/booking_pending.png',
        width: 283,
        height: math.min(258, height * .3),
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
      const SizedBox(height: 26),
      const Text(
        'Holding your spot...',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          color: travelerInk,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Hang tight! $name will be\nconfirming your booking.',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 16, height: 1.5, color: travelerInk),
      ),
      const SizedBox(height: 50),
      Container(
        constraints: const BoxConstraints(minHeight: 70),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF3E6DA),
          border: Border.all(color: travelerBorder.withValues(alpha: .7)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          children: [
            TravelerAsset('booking_pending_clock', size: 22.52),
            SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Waiting for confirmation',
                    style: TextStyle(
                      fontSize: 15.76,
                      color: travelerInk,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Your spot is being held while we confirm.',
                    style: TextStyle(fontSize: 13.5, color: Color(0xFF2F2F2F)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      SizedBox(height: math.min(height * .14, 124)),
    ],
  );
}

class _DeclinedRequest extends StatefulWidget {
  const _DeclinedRequest({
    required this.booking,
    required this.amigo,
    required this.repository,
    required this.onFindAmigo,
  });
  final BookingRow booking;
  final BookingRow amigo;
  final BookingRepository repository;
  final VoidCallback onFindAmigo;

  @override
  State<_DeclinedRequest> createState() => _DeclinedRequestState();
}

class _DeclinedRequestState extends State<_DeclinedRequest> {
  late final _reviews = DiscoveryRepository(
    widget.repository.client,
  ).reviews(widget.booking['amigo_id'] as String);

  Widget _card(Widget child, {double radius = 16}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xFFF3E6DA)),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: child,
  );

  Widget _detail(Widget icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        icon,
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final reason = (booking['decline_reason'] as String? ?? '').trim();
    final start = philippineWallTime(
      DateTime.parse(booking['starts_at'] as String),
    );
    final end = philippineWallTime(
      DateTime.parse(booking['ends_at'] as String),
    );
    final material = MaterialLocalizations.of(context);
    String time(DateTime date) => TimeOfDay.fromDateTime(date).format(context);
    final endDay = DateUtils.isSameDay(start, end)
        ? ''
        : '${material.formatShortDate(end)} ';
    return DefaultTextStyle.merge(
      style: const TextStyle(fontFamily: 'Nunito Sans', color: travelerInk),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const BookingResultMark(
            asset: 'assets/figma/booking_declined.png',
            declined: true,
          ),
          const Text(
            'Booking Declined',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20.36,
              fontWeight: FontWeight.w800,
              color: Color(0xFF2F2F2F),
            ),
          ),
          const Text(
            'Unfortunately, your booking request was declined by our Migo.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10.6, color: Color(0xFF8B776B)),
          ),
          const SizedBox(height: 20),
          _card(
            Row(
              children: [
                AmigoPhoto(widget.amigo, width: 77, height: 77, radius: 40),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.amigo['display_name'] as String? ?? 'Amigo',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      FutureBuilder(
                        future: _reviews,
                        builder: (context, snapshot) {
                          final ratings = snapshot.data
                              ?.map((row) => row['rating'])
                              .whereType<num>()
                              .toList();
                          if (ratings == null || ratings.isEmpty)
                            return const SizedBox.shrink();
                          final mean =
                              ratings.reduce((a, b) => a + b) / ratings.length;
                          return Text(
                            '★ ${mean.toStringAsFixed(1)}  (${ratings.length} ${ratings.length == 1 ? 'review' : 'reviews'})',
                            style: const TextStyle(
                              fontSize: 11.54,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFD6A35C),
                            ),
                          );
                        },
                      ),
                      const Text(
                        'Declined your request',
                        style: TextStyle(
                          fontSize: 17.6,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFB94B3B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            radius: 18,
          ),
          const SizedBox(height: 21),
          const Text(
            'Your Booking Request',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Color(0xFF2F2F2F),
            ),
          ),
          _card(
            Column(
              children: [
                _detail(
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 18,
                    color: travelerInk,
                  ),
                  'Trip date',
                  '${material.formatMediumDate(start)}, ${start.year}',
                ),
                _detail(
                  const Icon(Icons.access_time, size: 18, color: travelerInk),
                  'Time',
                  '${time(start)} – $endDay${time(end)}',
                ),
                _detail(
                  const TravelerAsset('booking_meeting_pin', size: 18),
                  'Meeting point',
                  booking['meeting_label'] as String,
                ),
              ],
            ),
          ),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 38),
            Container(
              constraints: const BoxConstraints(minHeight: 86),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF9E9E4),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Reason provided',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB94B3B),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    reason,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF2F2F2F),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Text(
            'You can send a request to another available Amigo for your preferred schedule.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Color(0xFF8B776B)),
          ),
          const SizedBox(height: 24),
          Center(
            child: SizedBox(
              width: 291,
              child: TravelerButton('Find Another Amigo', widget.onFindAmigo),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
