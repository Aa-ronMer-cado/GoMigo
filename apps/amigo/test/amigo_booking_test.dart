import 'package:amigo/features/booking/amigo_booking_detail_screen.dart';
import 'package:amigo/features/booking/amigo_booking_history_screen.dart';
import 'package:amigo/features/booking/amigo_booking_repository.dart';
import 'package:amigo/features/earnings/amigo_earnings_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gomigo_design_system/gomigo_design_system.dart';

void main() {
  test('withdrawal amounts are parsed exactly in centavos', () {
    expect(parseWithdrawalCentavos(' 1,234.56 '), 123456);
    expect(parseWithdrawalCentavos('5.7'), 570);
    expect(parseWithdrawalCentavos('0.01'), 1);
    expect(parseWithdrawalCentavos('21474836.47'), 2147483647);
    for (final invalid in [
      '',
      '0.00',
      '-1',
      '1.001',
      '1,23',
      '1e3',
      '21474836.48',
    ]) {
      expect(parseWithdrawalCentavos(invalid), isNull, reason: invalid);
    }
  });

  testWidgets('accepts an incoming request and exposes booking actions', (
    tester,
  ) async {
    _setPhoneViewport(tester);
    final repository = _BookingRepository([_sample('pending')]);
    AmigoBooking? openedChat;
    await tester.pumpWidget(
      _app(
        AmigoBookingDetailScreen(
          repository: repository,
          booking: repository.bookings.first,
          onOpenChat: (booking) => openedChat = booking,
          onOpenMap: (_) {},
          onOpenSession: (_) {},
          onOpenReview: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Accept booking'), 140);
    final totalRight = tester.getTopRight(find.text('₱100.00').last).dx;
    expect(tester.getTopRight(find.text('₱0.00')).dx, closeTo(totalRight, .1));
    expect(tester.getTopRight(find.text('Total')).dx, lessThan(totalRight));
    await tester.tap(find.text('Accept booking'));
    await tester.pumpAndSettle();
    expect(repository.bookings.first.status, 'accepted');
    await tester.scrollUntilVisible(find.text('Open chat').hitTestable(), 140);
    await tester.tap(find.text('Open chat'));
    expect(openedChat?.status, 'accepted');
    expect(tester.takeException(), isNull);
  });

  testWidgets('filters history and opens saved trip routes', (tester) async {
    _setPhoneViewport(tester);
    final savedRating = find.bySemanticsLabel(
      RegExp('Traveler rating 4 out of 5'),
    );
    final repository = _BookingRepository([
      _sample('cancelled'),
      _sample('declined'),
      _sample('completed', travelerRating: 4),
    ]);
    AmigoBooking? openedRoute;
    AmigoBooking? openedBooking;
    await tester.pumpWidget(
      _app(
        AmigoBookingHistoryScreen(
          repository: repository,
          onOpenBooking: (booking) => openedBooking = booking,
          onOpenMap: (booking) => openedRoute = booking,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, 'Declined'), findsNothing);
    expect(find.text('Declined'), findsOneWidget);
    expect(find.textContaining('Nov 27, 2029'), findsWidgets);
    await tester.tap(find.widgetWithText(TextButton, 'Cancelled'));
    await tester.pumpAndSettle();
    expect(find.text('View Route'), findsNothing);
    expect(savedRating, findsNothing);
    await tester.tap(find.text('View Details'));
    expect(openedBooking?.status, 'cancelled');
    await tester.tap(find.widgetWithText(TextButton, 'Completed'));
    await tester.pumpAndSettle();
    expect(find.text('View Details'), findsNothing);
    expect(savedRating, findsWidgets);
    await tester.tap(find.text('View Route'));
    expect(openedRoute?.status, 'completed');
    repository.bookings.removeWhere((booking) => booking.status == 'completed');
    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text('No completed bookings.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _app(Widget screen) => MaterialApp(
  theme: goMigoTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(1.25)),
    child: child!,
  ),
  home: screen,
);

AmigoBooking _sample(String status, {int? travelerRating}) => AmigoBooking(
  {
    'id': 'booking-$status',
    'traveler_id': 'traveler',
    'status': status,
    'payment_status': 'unpaid',
    'meeting_label': 'Market entrance',
    'notes': 'Try a local snack.',
    'starts_at': '2029-11-27T02:00:00Z',
    'ends_at': '2029-11-27T03:00:00Z',
    'subtotal_centavos': 10000,
    'fee_centavos': 0,
    'total_centavos': 10000,
  },
  travelerName: 'Demo Traveler',
  travelerVerified: true,
  travelerRating: travelerRating,
);

class _BookingRepository extends Fake implements AmigoBookingRepository {
  _BookingRepository(this.bookings);

  final List<AmigoBooking> bookings;

  @override
  Stream<List<AmigoBooking>> history({bool includeTravelerRatings = false}) =>
      Stream.value(bookings);

  @override
  Stream<AmigoBooking?> watch(AmigoBooking initial) => Stream.value(
    bookings.where((booking) => booking.id == initial.id).firstOrNull,
  );

  @override
  Future<AmigoBooking> respond(
    AmigoBooking booking, {
    required bool accept,
    String? reason,
  }) async {
    final index = bookings.indexWhere((item) => item.id == booking.id);
    return bookings[index] = booking.withRow({
      ...booking.row,
      'status': accept ? 'accepted' : 'declined',
      'decline_reason': reason,
    });
  }
}
