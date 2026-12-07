import 'package:flutter/material.dart';

import '../../navigation/traveler_ui.dart';
import 'booking_repository.dart';

class BookingPriceCard extends StatelessWidget {
  const BookingPriceCard({
    super.key,
    required this.booking,
    required this.title,
  });

  final BookingRow? booking;
  final String title;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: TravelerCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: const Color(0xFFECDED2),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              child: Text(
                title,
                style: const TextStyle(
                  color: travelerInk,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 9, 14, 11),
            child: Column(
              children: [
                _amount('Amigo time', booking?['subtotal_centavos']),
                _amount('Service fee', booking?['fee_centavos']),
                const Divider(color: travelerBorder),
                _amount('Total', booking?['total_centavos'], total: true),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _amount(String label, Object? cents, {bool total = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontWeight: total ? FontWeight.w900 : null),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Text(
              cents == null && booking == null ? '—' : pesos(cents),
              textAlign: TextAlign.end,
              style: TextStyle(
                color: travelerInk,
                fontSize: total ? 18 : 15,
                fontWeight: total ? FontWeight.w900 : FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
