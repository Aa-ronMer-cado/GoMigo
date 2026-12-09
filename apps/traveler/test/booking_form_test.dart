import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gomigo_design_system/gomigo_design_system.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:traveler/features/booking/booking_form_screen.dart';
import 'package:traveler/features/booking/booking_repository.dart';

class _Client extends Fake implements SupabaseClient {}

class _Bookings extends BookingRepository {
  _Bookings() : super(_Client());

  final estimate = Completer<BookingRow>();
  @override
  Future<BookingRow> quote(String amigo, DateTime start, DateTime end) =>
      estimate.future;

  @override
  Future<BookingRow> create({
    required String amigo,
    required DateTime start,
    required DateTime end,
    required String label,
    required LatLng pin,
    required String notes,
    required String requestId,
  }) async => {'id': 'booking', 'meeting_label': label, 'notes': notes};
}

void main() {
  testWidgets('request fields stay aligned above a narrow phone keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: goMigoTheme(),
        home: BookingFormScreen(
          repository: _Bookings(),
          amigo: const {
            'id': 'amigo',
            'display_name': 'Local companion with a longer name',
            'rate_centavos': 25000,
          },
          bottomNavigationBar: const SizedBox(
            height: 50,
            child: Text('App navigation'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final date = find.text('Trip date · Philippine time');
    final pin = find.text('Pin Location');
    expect(tester.getTopLeft(date).dx, tester.getTopLeft(pin).dx);
    final notes = find.byType(TextField);
    await tester.ensureVisible(notes);
    await tester.tap(notes);
    tester.view.viewInsets = const FakeViewPadding(bottom: 270);
    await tester.pumpAndSettle();
    expect(find.text('App navigation'), findsNothing);
    await tester.enterText(notes, 'Coffee near the plaza.');
    await tester.pumpAndSettle();
    expect(notes.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Traveler can request a priced trip without location consent', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final font = FontLoader('Nunito Sans')
      ..addFont(rootBundle.load('assets/fonts/NunitoSans.ttf'));
    await font.load();
    final bookings = _Bookings();
    BookingRow? result;
    var navigated = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: goMigoTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<BookingRow>(
                  MaterialPageRoute(
                    builder: (_) => BookingFormScreen(
                      repository: bookings,
                      amigo: const {
                        'id': 'amigo',
                        'display_name': 'Local companion',
                        'rate_centavos': 25000,
                      },
                      bottomNavigationBar: TextButton(
                        onPressed: () => navigated = true,
                        child: const Text('History'),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Book'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Book'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get price'));
    await tester.pumpAndSettle();
    expect(find.text('Choose the trip date and both times.'), findsOneWidget);
    await tester.tap(find.text('Choose date'));
    await tester.pumpAndSettle();
    Navigator.of(
      tester.element(find.byType(DatePickerDialog)),
    ).pop(DateTime.now().add(const Duration(days: 7)));
    await tester.pumpAndSettle();
    for (final (label, hour) in [('Start time', 9), ('End time', 10)]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      Navigator.of(
        tester.element(find.byType(TimePickerDialog)),
      ).pop(TimeOfDay(hour: hour, minute: 0));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Get price'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'), warnIfMissed: false);
    expect(navigated, isFalse);
    bookings.estimate.complete({
      'subtotal_centavos': 25000,
      'fee_centavos': 0,
      'total_centavos': 25000,
    });
    await tester.pumpAndSettle();
    expect(find.text('₱250.00'), findsNWidgets(2));
    expect(find.byType(Switch), findsNothing);
    await tester.tap(find.text('Let’s Go Migo!'));
    await tester.pumpAndSettle();
    expect(
      find.text('Add a meeting place name and pin it on the map.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Pin Location'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final landmark = find.widgetWithText(
      TextField,
      'Meetup landmark (required)',
    );
    expect(tester.widget<TextField>(landmark).enabled, isFalse);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Save location'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byType(FlutterMap));
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.widget<TextField>(landmark).enabled, isTrue);
    LatLng markerPoint() => tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .first
        .point;
    final originalPin = markerPoint();
    await tester.timedDrag(
      find.byTooltip('Meetup pin'),
      const Offset(55, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pump();
    final selectedPin = markerPoint();
    expect(selectedPin.longitude, greaterThan(originalPin.longitude));
    await tester.enterText(landmark, '   ');
    final save = find.text('Save location');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump();
    expect(
      find.text('Enter a landmark so your Amigo can find you.'),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(landmark).focusNode!.hasFocus, isTrue);
    expect(find.byTooltip('Meetup pin'), findsOneWidget);
    expect(markerPoint(), selectedPin);
    await tester.enterText(landmark, '  Museum entrance  ');
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Museum entrance'), findsOneWidget);
    await tester.tap(find.text('Let’s Go Migo!'));
    await tester.pumpAndSettle();
    expect(result?['meeting_label'], 'Museum entrance');
    expect(tester.takeException(), isNull);
    expect(find.text('Book'), findsOneWidget);
  });
}
