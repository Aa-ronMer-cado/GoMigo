import 'package:flutter/material.dart';
import 'package:gomigo_shared_widgets/meetup.dart';
import 'package:latlong2/latlong.dart';

import '../../navigation/traveler_ui.dart';

typedef MeetingPointSelection = ({LatLng point, String label});

Future<MeetingPointSelection?> pickMeetingPoint(
  BuildContext context,
  MeetingPointSelection? initial,
) {
  return Navigator.of(context).push<MeetingPointSelection>(
    MaterialPageRoute(builder: (_) => _MeetingPointPicker(initial: initial)),
  );
}

class _MeetingPointPicker extends StatefulWidget {
  const _MeetingPointPicker({required this.initial});

  final MeetingPointSelection? initial;

  @override
  State<_MeetingPointPicker> createState() => _MeetingPointPickerState();
}

class _MeetingPointPickerState extends State<_MeetingPointPicker> {
  late LatLng? _point = widget.initial?.point;
  late final _label = TextEditingController(text: widget.initial?.label);

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: travelerHeader('Meeting point'),
    backgroundColor: travelerCream,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _label,
              maxLength: 160,
              textInputAction: TextInputAction.done,
              decoration: travelerField(
                'Meeting place',
                hint: 'Landmark or entrance',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const Text('Tap the map to place the meeting pin.'),
            const SizedBox(height: 12),
            Expanded(
              child: MeetupMap(
                center:
                    widget.initial?.point ?? const LatLng(14.5995, 120.9842),
                markers: [
                  if (_point case final point?)
                    meetupMarker(
                      point,
                      Icons.location_on,
                      travelerRust,
                      'Meeting point',
                    ),
                ],
                onPointSelected: (point) => setState(() => _point = point),
              ),
            ),
            const SizedBox(height: 12),
            TravelerButton(
              'Use this meeting point',
              _point == null || _label.text.trim().isEmpty
                  ? null
                  : () => Navigator.of(
                      context,
                    ).pop((point: _point!, label: _label.text.trim())),
            ),
          ],
        ),
      ),
    ),
  );
}
