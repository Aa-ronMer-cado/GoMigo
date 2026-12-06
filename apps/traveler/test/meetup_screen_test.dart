import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:gomigo_design_system/gomigo_design_system.dart';
import 'package:gomigo_shared_widgets/meetup.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:traveler/features/meetup/meetup_screen.dart';

void main() {
  late Directory cache;
  late BuiltInMapCachingProvider provider;
  setUpAll(() async {
    cache = await Directory.systemTemp.createTemp('gomigo_meetup_test_');
    provider = BuiltInMapCachingProvider.getOrCreateInstance(
      cacheDirectory: cache.path,
      maxCacheSize: null,
      readOnly: true,
    );
  });
  tearDownAll(() async {
    await provider.destroy(deleteCache: true);
    await cache.delete();
  });
  for (final (size, scale) in [
    (const Size(402, 874), 1.0),
    (const Size(320, 640), 1.6),
  ]) {
    testWidgets(
      'meetup details and opt-ins at ${size.width} and ${scale}x text',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final now = DateTime.now().toUtc();
        const location = MethodChannel('flutter.baseflow.com/geolocator');
        const updates = MethodChannel(
          'flutter.baseflow.com/geolocator_updates',
        );
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          location,
          (call) async => switch (call.method) {
            'isLocationServiceEnabled' => true,
            'checkPermission' => LocationPermission.whileInUse.index,
            'getCurrentPosition' => {'latitude': 10.32, 'longitude': 123.89},
            _ => throw UnsupportedError(call.method),
          },
        );
        messenger.setMockMethodCallHandler(updates, (_) async => null);
        addTearDown(() {
          messenger.setMockMethodCallHandler(location, null);
          messenger.setMockMethodCallHandler(updates, null);
        });
        final booking = {
          'id': 'test-booking',
          'amigo_id': 'test-amigo',
          'traveler_id': 'test-traveler',
          'status': 'accepted',
          'meeting_lat': 10.32,
          'meeting_lng': 123.89,
          'meeting_label': 'Town plaza',
          'starts_at': now.toIso8601String(),
          'ends_at': now.add(const Duration(minutes: 30)).toIso8601String(),
          'total_centavos': 30000,
        };
        final writes = <String>[];
        final client = (await tester.runAsync(
          () async => SupabaseClient(
            'https://gomigo.example',
            'test-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
            httpClient: MockClient((request) async {
              if (request.method != 'GET') {
                writes.add(request.url.pathSegments.last);
                return http.Response('', 204, request: request);
              }
              final data = switch (request.url.pathSegments.last) {
                'bookings' => [booking],
                'booking_sessions' => [
                  {'started_at': now.toIso8601String(), 'ended_at': null},
                ],
                _ => [],
              };
              return http.Response(
                jsonEncode(data),
                200,
                request: request,
                headers: {'Content-Type': 'application/json'},
              );
            }),
          ),
        ))!;
        await tester.pumpWidget(
          MaterialApp(
            theme: goMigoTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: BookingLocationScope(
              client: client,
              child: MeetupScreen(
                client: client,
                booking: booking,
                amigo: const {'display_name': 'Ana Santos'},
                routeNavigation: (_) => const SizedBox(height: 76),
              ),
            ),
          ),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('Here comes Ana!'), findsOneWidget);
        expect(find.text('Meet at Town plaza'), findsOneWidget);
        expect(find.text('Say hi to Ana'), findsOneWidget);
        final shortcut = find.byTooltip('Location and trip route');
        await tester.ensureVisible(shortcut);
        await tester.pump();
        await tester.tap(shortcut);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final switches = tester.widgetList<SwitchListTile>(
          find.byType(SwitchListTile),
        );
        expect(switches.length, 2);
        expect(
          switches.every((tile) => !tile.value && tile.onChanged != null),
          isTrue,
        );
        expect(writes, isEmpty);
        if (scale == 1) {
          final share = find.text('Share my location');
          await tester.ensureVisible(share);
          await tester.tap(share);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.text('Live location sharing is on'), findsOneWidget);
          final route = find.text('Trip route');
          await tester.ensureVisible(route);
          await tester.tap(route);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(
            tester
                .widgetList<SwitchListTile>(find.byType(SwitchListTile))
                .every((tile) => tile.value),
            isTrue,
          );
          expect(writes, contains('set_route_recording'));
          await tester.tap(route);
          await tester.pump();
          expect(find.text('Live location sharing is on'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(client.dispose);
        await tester.pump(const Duration(seconds: 12));
      },
    );
  }
}
