import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../booking_lifecycle.dart';
import 'meetup_repository.dart';

String meetupArrivalLabel(
  Map<String, dynamic> booking,
  Map<String, dynamic>? position,
  DateTime now,
) {
  if (!isMeetupSharingWindow(booking, now)) return 'Live location unavailable';

  final updatedAt = DateTime.tryParse(position?['updated_at'] as String? ?? '');
  final fix = position == null ? null : meetupCoordinates(position);
  final meeting = meetupCoordinates(
    booking,
    latitude: 'meeting_lat',
    longitude: 'meeting_lng',
  );
  if (fix == null ||
      meeting == null ||
      updatedAt == null ||
      now.difference(updatedAt) >= livePositionLifetime) {
    return 'Waiting for live location';
  }

  final meters = const Distance().as(LengthUnit.Meter, fix, meeting);
  if (meters <= 50) return 'Near the meeting point';
  // shortcut: Straight-line walking estimate until routed directions are available.
  final minutes = (meters / 75).ceil();
  return 'About $minutes min away on foot';
}

class OngoingBookingTracker extends StatefulWidget {
  const OngoingBookingTracker({
    super.key,
    required this.client,
    required this.booking,
    required this.onOpenMap,
    this.amigoView = false,
  });

  final SupabaseClient client;
  final Map<String, dynamic> booking;
  final VoidCallback onOpenMap;
  final bool amigoView;

  @override
  State<OngoingBookingTracker> createState() => _OngoingBookingTrackerState();
}

class _OngoingBookingTrackerState extends State<OngoingBookingTracker>
    with WidgetsBindingObserver {
  late final _repository = MeetupRepository(
    widget.client,
    widget.booking['id'] as String,
  );
  late final Timer _timer;
  Map<String, dynamic>? _position;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 12), (_) => _refresh());
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    _timer.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (_refreshing ||
        lifecycle != null && lifecycle != AppLifecycleState.resumed)
      return;
    if (!isMeetupSharingWindow(widget.booking, DateTime.now())) {
      setState(() => _position = null);
      return;
    }
    _refreshing = true;
    try {
      final companionId =
          widget.booking[widget.amigoView ? 'traveler_id' : 'amigo_id'];
      final positions = await _repository.locations().timeout(
        const Duration(seconds: 8),
      );
      if (mounted) {
        setState(
          () => _position = positions
              .where((position) => position['participant_id'] == companionId)
              .firstOrNull,
        );
      }
    } catch (_) {
      // Age out the last fix even if a refresh fails.
      if (mounted) setState(() {});
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = bookingLifecycleStatus(widget.booking) == 'active';
    final meeting = widget.booking['meeting_label'] as String? ?? 'Meetup map';
    final arrival = meetupArrivalLabel(
      widget.booking,
      _position,
      DateTime.now(),
    );
    const ink = Color(0xFF4A2E26);
    const muted = Color(0xFF78655B);
    const rust = Color(0xFFA84B32);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: Color(0xFFD9C7B6)),
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Material(
        color: const Color(0xFFFFF8F0),
        shape: shape,
        elevation: 3,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onOpenMap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
            child: Row(
              spacing: 10,
              children: [
                const CircleAvatar(
                  radius: 19,
                  backgroundColor: Color(0xFFF3E6DA),
                  child: Icon(
                    Icons.location_on_outlined,
                    color: rust,
                    size: 21,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        active ? 'Session active' : 'Meetup accepted',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                      Text(
                        meeting,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: ink, fontSize: 13),
                      ),
                      Text(
                        arrival,
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Tooltip(
                  message: 'Open live meetup map',
                  child: Icon(Icons.chevron_right, color: rust),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
