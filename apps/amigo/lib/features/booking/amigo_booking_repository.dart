import 'package:gomigo_shared_widgets/booking_lifecycle.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AmigoBooking {
  const AmigoBooking(
    this.row, {
    required this.travelerName,
    required this.travelerVerified,
    this.travelerRating,
  });

  final Map<String, dynamic> row;
  final String travelerName;
  final bool travelerVerified;
  final int? travelerRating;

  String get id => row['id'] as String;
  String get travelerId => row['traveler_id'] as String;
  String get status => bookingLifecycleStatus(row);
  String get paymentStatus => row['payment_status'] as String;
  String get meetingPoint => row['meeting_label'] as String;
  String get notes => row['notes'] as String;
  String? get declineReason => row['decline_reason'] as String?;
  DateTime get startsAt => DateTime.parse(row['starts_at'] as String);
  DateTime get endsAt => DateTime.parse(row['ends_at'] as String);
  int get subtotalCentavos => row['subtotal_centavos'] as int;
  int get feeCentavos => row['fee_centavos'] as int;
  int get totalCentavos => row['total_centavos'] as int;

  bool get hasConversation =>
      isOpenBookingSession(status) || status == 'completed';

  AmigoBooking withRow(Map<String, dynamic> updated) => AmigoBooking(
    updated,
    travelerName: travelerName,
    travelerVerified: travelerVerified,
    travelerRating: travelerRating,
  );
}

class AmigoBookingRepository {
  AmigoBookingRepository(this.client, this.amigoId);

  final SupabaseClient client;
  final String amigoId;

  Stream<List<AmigoBooking>> history({bool includeTravelerRatings = false}) =>
      client
          .from('bookings')
          .stream(primaryKey: ['id'])
          .eq('amigo_id', amigoId)
          .order('created_at', ascending: false)
          .asyncMap((rows) => _includeTravelers(rows, includeTravelerRatings));

  Stream<AmigoBooking?> watch(AmigoBooking initial) => client
      .from('bookings')
      .stream(primaryKey: ['id'])
      .eq('id', initial.id)
      .map((rows) => rows.isEmpty ? null : initial.withRow(rows.first));

  Future<List<AmigoBooking>> _includeTravelers(
    List<Map<String, dynamic>> bookings,
    bool includeTravelerRatings,
  ) async {
    if (bookings.isEmpty) return [];
    final travelers = await client.rpc<List<dynamic>>(
      'get_amigo_booking_travelers',
      params: {'p_booking_ids': bookings.map((row) => row['id']).toList()},
    );
    final byBooking = {
      for (final traveler in travelers)
        (traveler as Map<String, dynamic>)['booking_id']: traveler,
    };
    final ratings =
        includeTravelerRatings &&
            bookings.any((booking) => booking['status'] == 'completed')
        ? await _travelerRatings()
        : const <String, int>{};
    return [
      for (final booking in bookings)
        AmigoBooking(
          booking,
          travelerName:
              byBooking[booking['id']]?['display_name'] as String? ??
              'Traveler',
          travelerVerified: byBooking[booking['id']]?['verified'] == true,
          travelerRating: ratings[booking['id']],
        ),
    ];
  }

  Future<Map<String, int>> _travelerRatings() async {
    try {
      final reviews = await client
          .from('reviews')
          .select('booking_id,rating')
          .eq('amigo_id', amigoId)
          .eq('author_role', 'amigo');
      return {
        for (final review in reviews)
          review['booking_id'] as String: review['rating'] as int,
      };
    } on Exception {
      // A review lookup failure should not hide booking history.
      return {};
    }
  }

  Future<AmigoBooking> respond(
    AmigoBooking booking, {
    required bool accept,
    String? reason,
  }) async {
    final updated = await client.rpc<Map<String, dynamic>>(
      'respond_to_booking',
      params: {
        'p_booking_id': booking.id,
        'p_decision': accept ? 'accepted' : 'declined',
        'p_reason': reason,
      },
    );
    return booking.withRow(updated);
  }

  Future<Map<String, dynamic>?> availability() => client
      .from('amigo_profiles')
      .select('available,area')
      .eq('id', amigoId)
      .maybeSingle();

  Future<AmigoBooking> cancel(AmigoBooking booking) async => booking.withRow(
    await client.rpc<Map<String, dynamic>>(
      'cancel_booking',
      params: {'p_booking_id': booking.id},
    ),
  );

  Future<bool> setAvailable(bool available) => client.rpc<bool>(
    'set_amigo_availability',
    params: {'p_available': available},
  );
}
