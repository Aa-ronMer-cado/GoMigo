import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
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
  final _focus = FocusNode();
  final _map = MapController();
  final _mapKey = GlobalKey();
  bool _missingLandmark = false;

  void _selectPoint(LatLng point) => setState(() => _point = point);

  void _movePin(PointerMoveEvent event) {
    final map = _mapKey.currentContext?.findRenderObject() as RenderBox?;
    if (map == null) return;
    final next = _map.camera.latLngToScreenOffset(_point!) + event.delta;
    if ((Offset.zero & map.size).contains(next)) {
      _selectPoint(_map.camera.screenOffsetToLatLng(next));
    }
  }

  void _save() {
    final point = _point;
    if (point == null) return;
    final label = _label.text.trim();
    if (label.isEmpty) {
      setState(() => _missingLandmark = true);
      _focus.requestFocus();
      return;
    }
    Navigator.of(context).pop((point: point, label: label));
  }

  @override
  void dispose() {
    _label.dispose();
    _focus.dispose();
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: travelerHeader('Meeting point'),
    backgroundColor: travelerCream,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Choose a map pin and add a landmark to save your meetup location.',
            ),
            const SizedBox(height: 6),
            Text(
              _point == null
                  ? 'Tap the map to place the pin.'
                  : 'Tap the map or drag the pin to adjust its location.',
            ),
            const SizedBox(height: 12),
            SizedBox(
              key: _mapKey,
              height: (constraints.maxHeight - 200).clamp(200, 500),
              child: MeetupMap(
                controller: _map,
                center:
                    widget.initial?.point ?? const LatLng(14.5995, 120.9842),
                markers: [
                  if (_point case final point?)
                    Marker(
                      point: point,
                      width: 44,
                      height: 48,
                      alignment: Alignment.topCenter,
                      child: RawGestureDetector(
                        behavior: HitTestBehavior.opaque,
                        gestures: {
                          EagerGestureRecognizer:
                              GestureRecognizerFactoryWithHandlers<
                                EagerGestureRecognizer
                              >(EagerGestureRecognizer.new, (_) {}),
                        },
                        child: Listener(
                          onPointerMove: _movePin,
                          child: const Tooltip(
                            message: 'Meetup pin',
                            child: Icon(
                              Icons.location_on,
                              size: 44,
                              color: travelerRust,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
                onPointSelected: _selectPoint,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _label,
              focusNode: _focus,
              enabled: _point != null,
              maxLength: 160,
              textInputAction: TextInputAction.done,
              decoration:
                  travelerField(
                    'Meetup landmark (required)',
                    hint: 'Main entrance beside the pharmacy',
                  ).copyWith(
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintMaxLines: 2,
                    errorMaxLines: 3,
                    errorText: _missingLandmark
                        ? 'Enter a landmark so your Amigo can find you.'
                        : null,
                  ),
              onChanged: (value) {
                if (_missingLandmark && value.trim().isNotEmpty) {
                  setState(() => _missingLandmark = false);
                }
              },
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 8),
            TravelerButton('Save location', _point == null ? null : _save),
          ],
        ),
      ),
    ),
  );
}
