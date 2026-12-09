import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gomigo_design_system/gomigo_design_system.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:traveler/features/booking/booking_detail_screen.dart';
import 'package:traveler/features/booking/booking_repository.dart';
import 'package:gomigo_shared_widgets/booking_result_mark.dart';

class _StatusRepository extends BookingRepository {
  _StatusRepository()
    : super(
        SupabaseClient(
          'https://gomigo.example',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  final updates = StreamController<List<BookingRow>>.broadcast();
  BookingRow? cancelledBooking;
  String? cancelledId;

  @override
  Stream<List<BookingRow>> watch(String id) => updates.stream;

  @override
  Future<BookingRow> cancel(String id) async {
    cancelledId = id;
    return cancelledBooking!;
  }
}

const pendingBooking = {
  'id': 'booking',
  'amigo_id': 'amigo',
  'status': 'pending',
  'payment_status': 'unpaid',
  'starts_at': '2026-12-15T01:00:00Z',
  'ends_at': '2026-12-15T03:00:00Z',
  'meeting_label': 'Town plaza',
};

void main() {
  late _StatusRepository repo;
  setUp(() => repo = _StatusRepository());
  tearDown(() => repo.client.dispose());
  tearDown(() => repo.updates.close());
  testWidgets(
    'a live decline replaces the waiting view and offers another Amigo',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);
      var openedDiscovery = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: goMigoTheme(),
          home: BookingDetailScreen(
            repository: repo,
            booking: pendingBooking,
            amigo: const {'display_name': 'Lia'},
            onFindAmigo: () => openedDiscovery = true,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Waiting for confirmation'), findsOneWidget);
      await tester.ensureVisible(find.text('Booking details'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Booking details'));
      await tester.pumpAndSettle();
      expect(find.text('Town plaza'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Cancel Booking'), 120);
      expect(find.text('Cancel Booking'), findsOneWidget);
      repo.updates.add([
        {
          ...pendingBooking,
          'status': 'declined',
          'decline_reason': 'Unavailable on this date',
        },
      ]);
      await tester.pump();
      await tester.pump();
      expect(find.text('Waiting for confirmation'), findsNothing);
      expect(find.text('Booking Declined'), findsOneWidget);
      final mark = find.byType(BookingResultMark);
      expect(tester.widget<BookingResultMark>(mark).declined, isTrue);
      final fade = find.descendant(of: mark, matching: find.byType(Opacity));
      expect(tester.widget<Opacity>(fade).opacity, lessThan(1));
      await tester.pump(const Duration(milliseconds: 680));
      expect(tester.widget<Opacity>(fade).opacity, 1);
      expect(find.text('Unavailable on this date'), findsOneWidget);
      expect(find.text('Town plaza'), findsOneWidget);
      expect(find.text('Cancel Booking'), findsNothing);
      await tester.ensureVisible(find.text('Find Another Amigo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Find Another Amigo'));
      expect(openedDiscovery, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Traveler can cancel while waiting for acceptance', (
    tester,
  ) async {
    repo.cancelledBooking = {...pendingBooking, 'status': 'cancelled'};
    await tester.pumpWidget(
      MaterialApp(
        home: BookingDetailScreen(
          repository: repo,
          booking: pendingBooking,
          amigo: const {'display_name': 'Lia'},
        ),
      ),
    );
    final cancel = find.text('Cancel Booking');
    await tester.scrollUntilVisible(cancel, 120);
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    await tester.tap(cancel.last);
    await tester.pumpAndSettle();
    expect(repo.cancelledId, 'booking');
    expect(find.text('Cancelled'), findsOneWidget);
    expect(cancel, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
