import 'package:flutter/material.dart';
import 'package:gomigo_shared_widgets/booking_lifecycle.dart';
import 'package:gomigo_shared_widgets/meetup.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../navigation/traveler_ui.dart';
import '../booking/booking_repository.dart';
import '../chat/chat_screen.dart';
import '../discovery/amigo_photo.dart';

export 'meetup_map.dart' show pickMeetingPoint;

class MeetupScreen extends StatelessWidget {
  const MeetupScreen({
    super.key,
    required this.client,
    required this.booking,
    required this.amigo,
    this.routeNavigation,
  });

  final SupabaseClient client;
  final BookingRow booking;
  final BookingRow amigo;
  final Widget Function(int)? routeNavigation;

  Future<void> _chat(BuildContext context, BookingRow current) async {
    final repository = BookingRepository(client);
    final demo =
        amigo['is_test'] == true &&
        await repository.demoEnabled().catchError((_) => false);
    if (!context.mounted || ModalRoute.isCurrentOf(context) == false) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          repository: repository,
          booking: current,
          amigo: amigo,
          demoEnabled: demo,
          bottomNavigationBar: routeNavigation?.call(3),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = (amigo['display_name'] as String?)?.trim();
    final companion = name == null || name.isEmpty ? 'Amigo' : name;
    final first = companion.split(RegExp(r'\s+')).first;
    final avatar = AmigoPhoto(amigo, width: 46, height: 46, radius: 23);
    return BookingMeetupScreen(
      client: client,
      booking: booking,
      companionName: companion,
      avatar: avatar,
      navigation: routeNavigation?.call(1),
      header: (title) => travelerHeader(
        title == 'Meetup map' ? '' : title,
        onBack: () => Navigator.maybePop(context),
      ),
      arrivalLayout: (current, map, height, stopRecording, openTracking) {
        final intro = _MapCard(
          radius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Here comes $first!',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: travelerInk,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'A good time is just a short stroll away.',
                style: TextStyle(fontSize: 14, height: 20 / 14),
              ),
            ],
          ),
        );
        final details = _ArrivalDetails(
          booking: current,
          companion: companion,
          avatar: avatar,
          openTracking: openTracking,
          onChat: () {
            stopRecording();
            _chat(context, current);
          },
        );
        const inset = 12.0;
        final overlay =
            MediaQuery.sizeOf(context).width >= 360 &&
            MediaQuery.textScalerOf(context).scale(20) <= 24 &&
            height >= 520;
        return Padding(
          padding: const EdgeInsets.fromLTRB(inset, 10, inset, 0),
          child: overlay
              ? SizedBox(
                  height: height - 14,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      map,
                      Positioned(top: 14, left: 8, right: 8, child: intro),
                      Positioned(bottom: 26, left: 8, right: 8, child: details),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    intro,
                    const SizedBox(height: 8),
                    SizedBox(height: 320, child: map),
                    const SizedBox(height: 8),
                    details,
                  ],
                ),
        );
      },
    );
  }
}

class _MapCard extends StatelessWidget {
  const _MapCard({
    required this.child,
    this.radius = 16,
    required this.padding,
  });
  final Widget child;
  final double radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: travelerBorder.withValues(alpha: .7)),
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14173F42),
          blurRadius: 16,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: child,
  );
}

class _ArrivalDetails extends StatelessWidget {
  const _ArrivalDetails({
    required this.booking,
    required this.companion,
    required this.avatar,
    required this.openTracking,
    required this.onChat,
  });
  final BookingRow booking;
  final String companion;
  final Widget avatar;
  final VoidCallback openTracking;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final start = DateTime.parse(booking['starts_at'] as String);
    final end = DateTime.parse(booking['ends_at'] as String);
    final duration = end.difference(start).inMinutes;
    final cost = pesos(
      booking['total_centavos'],
    ).replaceFirst(RegExp(r'\.00$'), '');
    return _MapCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            children: [
              avatar,
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      companion,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: travelerInk,
                      ),
                    ),
                    Row(
                      children: [
                        const TravelerAsset('meetup_status', size: 6),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              statusLabel(bookingLifecycleStatus(booking)),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Location and trip route',
                onPressed: openTracking,
                icon: const Icon(Icons.tune, color: travelerInk),
              ),
            ],
          ),
          Row(
            children: [
              const TravelerAsset('meetup_pin', size: 15),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Meet at ${booking['meeting_label']}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          FilledButton(
            onPressed: onChat,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              backgroundColor: const Color(0xFFA84B32),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            child: Text('Say hi to ${companion.split(RegExp(r'\s+')).first}'),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: travelerCream,
              border: Border.all(color: travelerBorder),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Session cost',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                Text(
                  '$cost · $duration min',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: travelerInk,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
