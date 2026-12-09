import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:amigo/features/session/session_controls.dart';
import 'package:amigo/features/session/session_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:gomigo_shared_widgets/meetup.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets(
    'tracker estimates from the companion position and opens the map',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final now = DateTime.now().toUtc();
      final booking = {
        'id': 'booking',
        'status': 'accepted',
        'session_started_at': now.toIso8601String(),
        'amigo_id': 'amigo',
        'traveler_id': 'traveler',
        'starts_at': now.toIso8601String(),
        'ends_at': now.add(const Duration(hours: 1)).toIso8601String(),
        'meeting_lat': 0,
        'meeting_lng': 0,
        'meeting_label': 'Town plaza',
      };
      Map<String, dynamic> fix(String participant, double lat) => {
        'participant_id': participant,
        'latitude': lat,
        'longitude': 0,
        'updated_at': now.toIso8601String(),
      };
      final client = (await tester.runAsync(
        () async => _MapClient(
          MockClient((request) async {
            expect(request.url.pathSegments.last, 'booking_locations');
            expect(request.url.queryParameters['booking_id'], 'eq.booking');
            return http.Response(
              jsonEncode([fix('amigo', 0), fix('traveler', .0033)]),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      ))!;
      expect(
        meetupArrivalLabel(booking, fix('traveler', .0033), now),
        'About 5 min away on foot',
      );
      addTearDown(client.dispose);
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: OngoingBookingTracker(
              client: client,
              booking: booking,
              amigoView: true,
              onOpenMap: () => opened = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Town plaza'), findsOneWidget);
      expect(find.text('Session active'), findsOneWidget);
      expect(find.text('About 5 min away on foot'), findsOneWidget);
      expect(
        meetupArrivalLabel(
          booking,
          fix('traveler', .0033),
          now.add(livePositionLifetime),
        ),
        'Waiting for live location',
      );
      await tester.tap(find.byTooltip('Open live meetup map'));
      expect(opened, isTrue);
    },
  );

  for (final role in ['traveler', 'amigo']) {
    final amigoView = role == 'amigo';
    testWidgets(
      '$role publishes automatically after acceptance and clears on pause',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final previousPlatform = GeolocatorPlatform.instance;
        final location = _Location();
        GeolocatorPlatform.instance = location;
        addTearDown(() async {
          GeolocatorPlatform.instance = previousPlatform;
          await location.fixes.close();
        });
        final now = DateTime.now().toUtc();
        final booking = {
          'id': 'meetup',
          'status': 'pending',
          'starts_at': now.toIso8601String(),
          'ends_at': now.add(const Duration(hours: 1)).toIso8601String(),
        };
        final writes = <Map<String, dynamic>>[];
        final client = (await tester.runAsync(
          () async => SupabaseClient(
            'https://gomigo.example',
            'test-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
            httpClient: MockClient((request) async {
              switch (request.url.pathSegments.last) {
                case 'bookings':
                  expect(request.url.queryParameters['status'], 'eq.accepted');
                  expect(
                    request.url.queryParameters['traveler_id'],
                    amigoView ? 'neq.amigo' : 'eq.traveler',
                  );
                  return http.Response(
                    jsonEncode(
                      booking['status'] == 'accepted' ? [booking] : [],
                    ),
                    200,
                    request: request,
                    headers: {'content-type': 'application/json'},
                  );
                case 'set_booking_location':
                  writes.add(jsonDecode(request.body) as Map<String, dynamic>);
                  return http.Response('', 204, request: request);
                default:
                  throw StateError('Unexpected request: ${request.url.path}');
              }
            }),
          ),
        ))!;
        final payload = base64Url.encode(
          utf8.encode(
            jsonEncode({
              'sub': role,
              'exp': now.millisecondsSinceEpoch ~/ 1000 + 3600,
            }),
          ),
        );
        await client.auth.recoverSession(
          jsonEncode({
            'access_token': 'eyJhbGciOiJub25lIn0.$payload.test',
            'refresh_token': 'test-refresh',
            'token_type': 'bearer',
            'user': {'id': role},
          }),
        );
        await tester.pumpWidget(
          MaterialApp(
            builder: (_, child) => BookingLocationScope(
              client: client,
              amigoView: amigoView,
              child: child!,
            ),
            home: const Scaffold(),
          ),
        );
        await tester.pump();
        expect(location.fixes.hasListener, isFalse);
        expect(writes, isEmpty);

        booking['status'] = 'accepted';
        await tester.pump(const Duration(seconds: 12));
        expect(location.fixes.hasListener, isTrue);
        location.fixes.add(_fix());
        await tester.pump();
        expect(writes, [
          {'p_booking_id': 'meetup', 'p_latitude': 10.3, 'p_longitude': 123.9},
        ]);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(location.fixes.hasListener, isFalse);
        expect(writes.last, {
          'p_booking_id': 'meetup',
          'p_latitude': null,
          'p_longitude': null,
        });

        booking['status'] = 'completed';
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(location.fixes.hasListener, isFalse);
        expect(writes, hasLength(2));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(client.dispose);
      },
    );
  }

  for (final (size, scale) in [
    (const Size(402, 874), 1.0),
    (const Size(320, 640), 1.4),
  ]) {
    testWidgets('Migo can start a session from the map at ${size.width}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const cache = MethodChannel('plugins.flutter.io/path_provider');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        cache,
        (_) async => Directory.systemTemp.path,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          cache,
          null,
        ),
      );
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final previousPlatform = GeolocatorPlatform.instance;
      final location = _Location(
        permission: scale == 1.0
            ? LocationPermission.whileInUse
            : LocationPermission.denied,
      );
      GeolocatorPlatform.instance = location;
      addTearDown(() async {
        GeolocatorPlatform.instance = previousPlatform;
        await location.fixes.close();
      });
      final now = DateTime.now().toUtc();
      final booking = {
        'id': 'meetup',
        'traveler_id': 'traveler',
        'amigo_id': 'amigo',
        'status': 'accepted',
        'payment_status': 'paid',
        'starts_at': now.add(const Duration(minutes: 2)).toIso8601String(),
        'ends_at': now.add(const Duration(hours: 1)).toIso8601String(),
        'meeting_lat': 10.3,
        'meeting_lng': 123.9,
        'meeting_label': 'Main entrance',
        'total_centavos': 150000,
      };
      Map<String, String>? trip;
      final client = (await tester.runAsync(
        () async => _MapClient(
          MockClient((request) async {
            final table = request.url.pathSegments.last;
            if (table == 'start_booking_session') {
              trip = {'started_at': now.toIso8601String()};
            }
            final body = switch (table) {
              'bookings' => [booking],
              'booking_sessions' => [?trip],
              _ => [],
            };
            return http.Response(
              jsonEncode(body),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      ))!;
      final session = AmigoSessionRepository(client, 'meetup');
      await tester.pumpWidget(
        MaterialApp(
          home: BookingMeetupScreen(
            client: client,
            booking: booking,
            companionName: 'Maya Alvarez',
            avatar: const CircleAvatar(),
            header: (title) => AppBar(title: Text(title)),
            amigoView: true,
            navigation: const SizedBox(
              height: 60,
              child: Text('Migo navigation'),
            ),
            onChat: () {},
            tripControls: (row, trip, refresh) => AmigoSessionControls(
              repository: session,
              booking: row,
              session: trip,
              compact: true,
              onReview: () {},
              onChanged: refresh,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final start = find.widgetWithText(FilledButton, 'Start session');
      expect(start.hitTestable(), findsOneWidget);
      expect(
        tester.getBottomLeft(start).dy,
        lessThan(tester.getTopLeft(find.text('Migo navigation')).dy),
      );
      if (scale == 1.0) {
        expect(find.text('₱1,500.00').hitTestable(), findsOneWidget);
        expect(
          find.byTooltip('Recenter on your current location').hitTestable(),
          findsOneWidget,
        );
      }
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(trip, isNotNull);
      expect(find.text('Start session'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(client.dispose);
    });
  }
}

class _Location extends GeolocatorPlatform {
  _Location({this.permission = LocationPermission.whileInUse});

  final fixes = StreamController<Position>.broadcast();
  final LocationPermission permission;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => _fix();

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      fixes.stream;
}

Position _fix() => Position(
  latitude: 10.3,
  longitude: 123.9,
  timestamp: DateTime.now(),
  accuracy: 8,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class _MapClient extends SupabaseClient {
  _MapClient(http.Client httpClient)
    : super('https://gomigo.example', 'test-key', httpClient: httpClient);

  @override
  RealtimeChannel channel(
    String name, {
    RealtimeChannelConfig opts = const RealtimeChannelConfig(),
  }) => _OfflineChannel();

  @override
  Future<String> removeChannel(RealtimeChannel channel) async => 'ok';
}

class _OfflineChannel extends Fake implements RealtimeChannel {
  @override
  RealtimeChannel onPostgresChanges({
    required PostgresChangeEvent event,
    String? schema,
    String? table,
    PostgresChangeFilter? filter,
    List<PostgresChangeFilter>? filters,
    List<String>? select,
    required void Function(PostgresChangePayload) callback,
  }) => this;

  @override
  RealtimeChannel subscribe([
    void Function(RealtimeSubscribeStatus, Object?)? callback,
    Duration? timeout,
  ]) => this;
}
