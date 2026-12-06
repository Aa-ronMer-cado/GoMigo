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
    expect(find.text('Meeting place'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Museum entrance');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.byType(FlutterMap));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Use this meeting point'));
    await tester.pumpAndSettle();
    expect(find.text('Museum entrance'), findsOneWidget);
    await tester.tap(find.text('Let’s Go Migo!'));
    await tester.pumpAndSettle();
    expect(result?['meeting_label'], 'Museum entrance');
    expect(find.text('Book'), findsOneWidget);
  });
}
