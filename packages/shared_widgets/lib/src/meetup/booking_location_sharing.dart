import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../device_location.dart';
import 'meetup_repository.dart';

/// Shares location across the signed-in app while it is in the foreground.
class BookingLocationScope extends StatefulWidget {
  const BookingLocationScope({
    super.key,
    required this.client,
    required this.child,
    this.amigoView = false,
  });
  final SupabaseClient client;
  final Widget child;
  final bool amigoView;

  @override
  State<BookingLocationScope> createState() => _BookingLocationScopeState();
}

class _BookingLocationScopeState extends State<BookingLocationScope> {
  late final _BookingLocationSharing _sharing;

  @override
  void initState() {
    super.initState();
    _sharing = _BookingLocationSharing(widget.client, widget.amigoView);
  }

  @override
  void dispose() {
    _sharing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _SharingState(notifier: _sharing, child: widget.child);
}

class _SharingState extends InheritedNotifier<_BookingLocationSharing> {
  const _SharingState({required super.notifier, required super.child});
}

class _LocationUpdate {
  _LocationUpdate(this.repository);

  final MeetupRepository repository;
  DateTime? lastSent;
  Future<void>? write;
  DateTime? publishedAt;
  bool writeFailed = false;
  bool needsClear = false;
  bool clearing = false;
}

class _BookingLocationSharing extends ChangeNotifier
    with WidgetsBindingObserver {
  _BookingLocationSharing(this.client, this.amigoView)
    : _user = client.auth.currentUser?.id {
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(_interval, (_) => unawaited(_sync()));
    unawaited(_sync());
  }

  static const _interval = Duration(seconds: 12);
  final SupabaseClient client;
  final bool amigoView;
  final String? _user;
  final _updates = <String, _LocationUpdate>{};
  List<Map<String, dynamic>> _bookings = [];
  late final Timer _timer;
  StreamSubscription<Position>? _positions;
  DeviceLocationException? _locationError;
  bool _busy = false;
  bool _connectionError = false;
  bool _foreground =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool _disposed = false;

  bool get _canShare =>
      !_disposed &&
      _foreground &&
      _user != null &&
      client.auth.currentUser?.id == _user;

  Future<void> _sync() async {
    if (!_canShare || _busy) return;
    _busy = true;
    try {
      final now = DateTime.now().toUtc();
      try {
        final query = client
            .from('bookings')
            .select('id,status,starts_at,ends_at')
            .eq('status', 'accepted')
            .lte(
              'starts_at',
              now.add(const Duration(hours: 2)).toIso8601String(),
            )
            .gte(
              'ends_at',
              now.subtract(const Duration(hours: 1)).toIso8601String(),
            );
        // RLS restricts these rows to the participant. Filter to this app's role.
        final bookings =
            await (amigoView
                    ? query.neq('traveler_id', _user!)
                    : query.eq('traveler_id', _user!))
                .timeout(const Duration(seconds: 8));
        if (!_canShare) return;
        _bookings = bookings;
        _connectionError = false;
      } catch (_) {
        // The location RPC checks authorization and the sharing window on every write.
        _connectionError = true;
      }
      if (!_canShare) return;
      final eligible = _eligible(DateTime.now()).toSet();
      for (final id in _updates.keys.toList()) {
        if (!eligible.contains(id) || _updates[id]!.needsClear) {
          unawaited(_clear(id));
        }
      }
      if (eligible.isEmpty) {
        _locationError = null;
        await _stopPositions();
        return;
      }
      try {
        await requireDeviceLocation(requestPermission: false);
        if (!_canShare) return;
        _locationError = null;
        _positions ??= Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
          ),
        ).listen(_publish, onError: (Object _) => _locationUnavailable());
      } on DeviceLocationException catch (error) {
        _locationUnavailable(error);
      } catch (_) {
        _locationUnavailable();
      }
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Iterable<String> _eligible(DateTime now) => _bookings
      .where((row) => isMeetupSharingWindow(row, now))
      .map((row) => row['id'] as String);

  void _locationUnavailable([DeviceLocationException? error]) {
    _locationError =
        error ??
        const DeviceLocationException(
          'Location is unavailable. Check your device settings.',
          settings: DeviceLocationSettings.app,
        );
    _stopSharing();
    if (!_disposed) notifyListeners();
  }

  void _publish(Position position) {
    if (!_canShare || _positions == null) return;
    final now = DateTime.now();
    if (!position.accuracy.isFinite ||
        position.accuracy > 100 ||
        position.timestamp.difference(now).abs() >
            const Duration(seconds: 30)) {
      return;
    }
    for (final id in _eligible(now)) {
      final update = _updates.putIfAbsent(
        id,
        () => _LocationUpdate(MeetupRepository(client, id)),
      );
      if (update.needsClear ||
          update.write != null ||
          (update.lastSent != null &&
              now.difference(update.lastSent!) < const Duration(seconds: 10))) {
        continue;
      }
      update.lastSent = now;
      update.write = _send(
        update,
        LatLng(position.latitude, position.longitude),
      );
    }
  }

  Future<void> _send(_LocationUpdate update, LatLng point) async {
    try {
      await update.repository.setLocation(point);
      update.publishedAt = DateTime.now();
      update.writeFailed = false;
    } catch (_) {
      update.writeFailed = true;
    } finally {
      update.write = null;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _clear(String id) async {
    final update = _updates[id]!;
    if (update.clearing) return;
    update.needsClear = true;
    update.clearing = true;
    try {
      await update.write;
      if (_user == client.auth.currentUser?.id) {
        await update.repository.setLocation(null);
      }
      _updates.remove(id);
    } catch (_) {
      // Retry after reconnecting. Other clients expire stale markers.
      update.publishedAt = null;
      update.clearing = false;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> _stopPositions() async {
    final positions = _positions;
    _positions = null;
    await positions?.cancel();
  }

  void _stopSharing() {
    unawaited(_stopPositions());
    for (final id in _updates.keys.toList()) {
      unawaited(_clear(id));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      unawaited(_sync());
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _foreground = false;
      _bookings = [];
      _stopSharing();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    _stopSharing();
    super.dispose();
  }
}

class BookingLocationStatus extends StatelessWidget {
  const BookingLocationStatus({
    super.key,
    required this.booking,
    this.amigoView = false,
  });
  final Map<String, dynamic> booking;
  final bool amigoView;

  static const description =
      'GoMigo shares your location with your meetup partner while the app is '
      'open near the time of an accepted booking.';

  @override
  Widget build(BuildContext context) {
    final status = booking['status'];
    if (status != 'pending' && status != 'accepted') {
      return const SizedBox.shrink();
    }
    final sharing = context
        .dependOnInheritedWidgetOfExactType<_SharingState>()
        ?.notifier;
    final now = DateTime.now();
    final withinWindow = isMeetupSharingWindow(booking, now);
    final update = sharing?._updates[booking['id']];
    final publishedAt = update?.publishedAt;
    final error = withinWindow ? sharing?._locationError : null;
    final partner = amigoView ? 'Traveler' : 'Amigo';
    final message = switch (status) {
      _ when error != null => error.message,
      _
          when withinWindow &&
              (sharing?._connectionError == true ||
                  update?.writeFailed == true) =>
        'Location could not be updated. GoMigo will retry.',
      _
          when withinWindow &&
              publishedAt != null &&
              now.difference(publishedAt) < livePositionLifetime &&
              update?.needsClear == false &&
              sharing?._positions != null =>
        'Your live location is visible to your $partner.',
      _ when withinWindow => 'Waiting for a location update…',
      _ => description,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(liveRegion: true, child: Text(message)),
        if (error?.settings case final settings?)
          TextButton(
            onPressed: () => unawaited(openDeviceLocationSettings(settings)),
            child: Text(settings.label),
          ),
      ],
    );
  }
}
