import 'dart:convert';

import 'package:amigo/features/booking/amigo_booking_detail_screen.dart';
import 'package:amigo/features/booking/amigo_booking_history_screen.dart';
import 'package:amigo/features/booking/amigo_booking_repository.dart';
import 'package:amigo/features/earnings/amigo_earnings_repository.dart';
import 'package:amigo/features/earnings/amigo_earnings_screen.dart';
import 'package:amigo/features/home/amigo_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gomigo_design_system/gomigo_design_system.dart';
import 'package:gomigo_shared_widgets/booking_chat_presence.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets(
    'recent chat changes presence only when the peer heartbeat changes',
    (tester) async {
      _setPhoneViewport(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var peerOnline = false;
      var lookedUp = 0;
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://gomigo.example',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            expect(request.url.path, '/rest/v1/rpc/online_booking_chat_peers');
            expect(jsonDecode(request.body), {
              'p_booking_ids': ['booking-accepted'],
            });
            lookedUp++;
            return http.Response(
              jsonEncode(peerOnline ? ['booking-accepted'] : <String>[]),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      ))!;
      addTearDown(() => tester.runAsync(client.dispose));
      final repository = _BookingRepository([
        _sample('accepted'),
      ], client: client);
      AmigoBooking? opened;
      await tester.pumpWidget(
        _app(
          AmigoBookingHistoryScreen(
            repository: repository,
            messagesOnly: true,
            onOpenBooking: (booking) => opened = booking,
          ),
        ),
      );
      await tester.pumpAndSettle();
      ChatPresenceAvatar avatar() =>
          tester.widget<ChatPresenceAvatar>(find.byType(ChatPresenceAvatar));
      expect(avatar().online, isFalse);
      await tester.tap(find.text('Open chat'));
      expect(opened?.id, 'booking-accepted');
      expect(avatar().online, isFalse);

      peerOnline = true;
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(avatar().online, isTrue);
      peerOnline = false;
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(avatar().online, isFalse);
      expect(lookedUp, 3);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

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

  testWidgets(
    'earnings and withdrawal amounts share the card’s trailing edge',
    (tester) async {
      _setPhoneViewport(tester);
      const date = '2026-12-08T01:00:00Z';
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://gomigo.example',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            expect(request.url.path, '/rest/v1/rpc/get_demo_amigo_earnings');
            return http.Response(
              jsonEncode({
                'available_centavos': 2500,
                'earnings': [
                  {
                    'booking_id': 'booking-id',
                    'completed_at': date,
                    'amount_centavos': 12500,
                    'status': 'simulated',
                  },
                ],
                'withdrawals': [
                  {
                    'id': 'withdrawal-id',
                    'created_at': date,
                    'amount_centavos': 10000,
                    'status': 'simulated',
                  },
                ],
              }),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      ))!;
      addTearDown(() => tester.runAsync(client.dispose));
      await tester.pumpWidget(_app(AmigoEarningsScreen(client: client)));
      await tester.pumpAndSettle();
      expect(find.text('Transaction history'), findsOneWidget);

      for (final title in ['Trip earnings', 'Withdrawal']) {
        final card = find.ancestor(
          of: find.text(title),
          matching: find.byType(Card),
        );
        final amount = find.descendant(
          of: card,
          matching: find.textContaining('₱'),
        );
        expect(tester.getTopRight(amount).dx, tester.getTopRight(card).dx - 12);
      }
      expect(tester.takeException(), isNull);
    },
  );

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
      _sample('pending'),
      _sample('accepted'),
      _sample('active'),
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
    for (final status in ['Pending', 'Accepted', 'Active', 'Declined']) {
      expect(find.text(status), findsNothing);
    }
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

  testWidgets('Amigo can cancel an accepted booking', (tester) async {
    _setPhoneViewport(tester);
    final repository = _BookingRepository([_sample('accepted')]);
    await tester.pumpWidget(
      _app(
        AmigoBookingDetailScreen(
          repository: repository,
          booking: repository.bookings.single,
          onOpenChat: (_) {},
          onOpenMap: (_) {},
          onOpenSession: (_) {},
          onOpenReview: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cancel = find.widgetWithText(OutlinedButton, 'Cancel Booking');
    await tester.scrollUntilVisible(cancel, 140);
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel Booking'));
    await tester.pumpAndSettle();
    expect(repository.bookings.single.status, 'cancelled');
    expect(cancel, findsNothing);
  });

  testWidgets('Amigo Home shows only open sessions above requests', (
    tester,
  ) async {
    _setPhoneViewport(tester);
    final repository = _BookingRepository([
      _sample('accepted'),
      _sample('active'),
      _sample('completed'),
      _sample('cancelled'),
    ]);
    AmigoBooking? opened;
    AmigoBooking? mapped;
    await tester.pumpWidget(
      _app(
        AmigoHomeScreen(
          repository: repository,
          amigoName: 'Demo Amigo',
          onOpenBooking: (booking) => opened = booking,
          onOpenMap: (booking) => mapped = booking,
          onViewAll: () {},
          onOpenEarnings: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Upcoming and active sessions'), findsOneWidget);
    expect(find.text('Accepted'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Completed'), findsNothing);
    expect(find.text('Cancelled'), findsNothing);
    final active = find.text('Active').hitTestable();
    await tester.scrollUntilVisible(active, 120);
    await tester.tap(active);
    expect(opened?.status, 'active');
    await tester.tap(find.byTooltip('Open live meetup map'));
    expect(mapped?.status, 'active');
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
    'status': status == 'active' ? 'accepted' : status,
    'payment_status': status == 'active' ? 'paid' : 'unpaid',
    if (status == 'active') 'session_started_at': '2029-11-27T02:01:00Z',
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
  _BookingRepository(this.bookings, {SupabaseClient? client})
    : client = client ?? _BookingClient();

  final List<AmigoBooking> bookings;

  @override
  final SupabaseClient client;

  @override
  Future<Map<String, dynamic>?> availability() async => {'available': true};

  @override
  Stream<List<AmigoBooking>> history({bool includeTravelerRatings = false}) =>
      Stream.value(bookings);

  @override
  Stream<AmigoBooking?> watch(AmigoBooking initial) => Stream.value(
    bookings.where((booking) => booking.id == initial.id).firstOrNull,
  );

  @override
  Future<AmigoBooking> cancel(AmigoBooking booking) async {
    final cancelled = booking.withRow({...booking.row, 'status': 'cancelled'});
    bookings[bookings.indexWhere((row) => row.id == booking.id)] = cancelled;
    return cancelled;
  }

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

class _BookingClient extends Fake implements SupabaseClient {}
