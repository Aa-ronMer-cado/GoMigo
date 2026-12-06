import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../navigation/traveler_ui.dart';
import '../discovery/amigo_photo.dart';
import '../discovery/discovery_repository.dart';
import '../meetup/meetup_map.dart';
import 'booking_repository.dart';

class BookingFormScreen extends StatefulWidget {
  const BookingFormScreen({
    super.key,
    required this.repository,
    required this.amigo,
    this.bottomNavigationBar,
  });
  final BookingRepository repository;
  final BookingRow amigo;
  final Widget? bottomNavigationBar;

  @override
  State<BookingFormScreen> createState() => _BookingFormScreenState();
}

class _BookingFormScreenState extends State<BookingFormScreen> {
  late final Future<List<BookingRow>> _reviews;
  final _notes = TextEditingController();
  DateTime? _date;
  TimeOfDay? _start;
  TimeOfDay? _end;
  MeetingPointSelection? _meeting;
  BookingRow? _quote;
  String _requestId = const Uuid().v4();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reviews = DiscoveryRepository(
      widget.repository.client,
    ).reviews(widget.amigo['id'] as String);
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _change(VoidCallback edit, {bool reprice = true}) {
    setState(() {
      edit();
      if (reprice) _quote = null;
      _error = null;
      _requestId = const Uuid().v4();
    });
  }

  Future<void> _datePicker() async {
    final now = philippineWallTime(DateTime.now());
    final date = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: now,
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (date != null && mounted) _change(() => _date = date);
  }

  Future<void> _timePicker(bool isStart) async {
    final time = await showTimePicker(
      context: context,
      initialTime:
          (isStart ? _start : _end) ??
          TimeOfDay(hour: isStart ? 9 : 10, minute: 0),
    );
    if (time == null || !mounted) return;
    _change(() {
      if (isStart) {
        _start = time;
      } else {
        _end = time;
      }
    });
  }

  Future<void> _pickPin() async {
    final chosen = await pickMeetingPoint(context, _meeting);
    if (chosen != null && mounted)
      _change(() => _meeting = chosen, reprice: false);
  }

  Future<void> _save() async {
    if (_busy) return;
    final date = _date;
    final start = _start;
    final end = _end;
    if (date == null || start == null || end == null) {
      setState(() => _error = 'Choose the trip date and both times.');
      return;
    }
    final startsAt = philippineBookingTime(date, start.hour, start.minute);
    final endsAt = philippineBookingTime(date, end.hour, end.minute);
    if (!startsAt.isAfter(DateTime.now()) || !endsAt.isAfter(startsAt)) {
      setState(
        () => _error = 'Choose a future start and an end time after it.',
      );
      return;
    }

    final meeting = _meeting;
    if (_quote != null && meeting == null) {
      setState(
        () => _error = 'Add a meeting place name and pin it on the map.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final amigo = widget.amigo['id'] as String;
      if (_quote == null) {
        final quote = await widget.repository.quote(amigo, startsAt, endsAt);
        if (mounted) setState(() => _quote = quote);
      } else {
        final booking = await widget.repository.create(
          amigo: amigo,
          start: startsAt,
          end: endsAt,
          label: meeting!.label,
          pin: meeting.point,
          notes: _notes.text.trim(),
          requestId: _requestId,
        );
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context, booking);
        }
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Could not reach GoMigo. Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _choice(
    IconData icon,
    String title,
    String? detail,
    VoidCallback action, {
    bool compact = false,
  }) => Material(
    color: const Color(0xFFFFFCFA),
    borderRadius: BorderRadius.circular(14),
    elevation: 3,
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _busy ? null : action,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            children: [
              Icon(icon, size: 25, color: travelerInk),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w300,
                      ),
                    ),
                    if (detail != null)
                      Text(
                        detail,
                        style: TextStyle(
                          fontSize: compact ? 12 : 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              const TravelerAsset(
                'finding_chevron_down',
                size: 16,
                color: travelerInk,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _profile() => Padding(
    padding: const EdgeInsets.only(left: 8, right: 20),
    child: Material(
      color: const Color(0xFFFAEFE5),
      elevation: 3,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(27, 8, 14, 8),
        child: Row(
          children: [
            AmigoPhoto(widget.amigo, width: 91, height: 91, radius: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.amigo['display_name'] as String,
                    style: const TextStyle(
                      color: travelerInk,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  FutureBuilder(
                    future: _reviews,
                    builder: (context, snapshot) {
                      final reviews = snapshot.data;
                      if (reviews == null) {
                        return Text(
                          snapshot.hasError
                              ? 'Ratings unavailable'
                              : 'Loading ratings…',
                          style: const TextStyle(fontSize: 11),
                        );
                      }
                      if (reviews.isEmpty)
                        return const Text(
                          'No reviews yet',
                          style: TextStyle(fontSize: 11),
                        );
                      final total = reviews.fold<int>(
                        0,
                        (sum, row) => sum + (row['rating'] as int),
                      );
                      return Wrap(
                        spacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const TravelerAsset('finding_star_filled', size: 15),
                          Text(
                            (total / reviews.length).toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '(${reviews.length} ${reviews.length == 1 ? 'review' : 'reviews'})',
                            style: const TextStyle(fontSize: 10),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 5),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: pesos(widget.amigo['rate_centavos']),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const TextSpan(text: ' / hr'),
                      ],
                    ),
                    style: const TextStyle(fontSize: 15),
                  ),
                  if (widget.amigo['is_test'] == true)
                    const Text('Demo profile', style: TextStyle(fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _estimate() => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: travelerBorder),
      borderRadius: BorderRadius.circular(15),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFECDED2),
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Text(
            'Estimated Price',
            style: TextStyle(
              color: travelerInk,
              fontSize: 19.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(13, 10, 13, 15),
          child: Column(
            children: [
              _amount('Amigo time', _quote?['subtotal_centavos']),
              _amount('Service fee', _quote?['fee_centavos']),
              const Divider(height: 15),
              _amount('Total', _quote?['total_centavos'], total: true),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _amount(String label, Object? cents, {bool total = false}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            fontSize: total ? 19 : 18,
            fontWeight: total ? FontWeight.w800 : FontWeight.w400,
          ),
        ),
      ),
      Text(
        cents == null ? '—' : pesos(cents),
        style: TextStyle(
          fontSize: total ? 19 : 18,
          fontWeight: total ? FontWeight.w800 : FontWeight.w700,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: const Color(0xFFFAEFE5),
        appBar: AppBar(
          toolbarHeight: 53,
          leadingWidth: 48,
          titleSpacing: 2,
          backgroundColor: travelerSage,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.maybePop(context),
            icon: const TravelerAsset('finding_chevron_backward', size: 29),
          ),
          title: const Text(
            'Booking Request',
            style: TextStyle(
              fontFamily: 'Nunito Sans',
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: travelerInk,
            ),
          ),
        ),
        bottomNavigationBar: widget.bottomNavigationBar == null
            ? null
            : ExcludeFocus(
                excluding: _busy,
                child: IgnorePointer(
                  ignoring: _busy,
                  child: widget.bottomNavigationBar,
                ),
              ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(24, 21, 24, 22),
                children: [
                  _profile(),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.only(left: 20, right: 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _choice(
                          Icons.calendar_today_outlined,
                          'Trip date · Philippine time',
                          _date == null
                              ? 'Choose date'
                              : material.formatMediumDate(_date!),
                          _datePicker,
                        ),
                        const SizedBox(height: 11),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final start = _choice(
                              Icons.schedule,
                              'Start time',
                              _start?.format(context) ?? 'Choose time',
                              () => _timePicker(true),
                              compact: true,
                            );
                            final end = _choice(
                              Icons.schedule,
                              'End time',
                              _end?.format(context) ?? 'Choose time',
                              () => _timePicker(false),
                              compact: true,
                            );
                            if (constraints.maxWidth < 255 ||
                                MediaQuery.textScalerOf(context).scale(12) >
                                    18) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  start,
                                  const SizedBox(height: 10),
                                  end,
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: start),
                                const SizedBox(width: 14),
                                Expanded(child: end),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        _choice(
                          Icons.location_on_outlined,
                          'Pin Location',
                          _meeting?.label,
                          _pickPin,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 17),
                  const Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Trip preferences/ Itinerary ',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(text: '(optional)'),
                      ],
                    ),
                    style: TextStyle(fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: travelerCream,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: travelerBorder),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 15, 14, 11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          TextField(
                            controller: _notes,
                            enabled: !_busy,
                            minLines: 3,
                            maxLines: 5,
                            maxLength: 350,
                            style: const TextStyle(fontSize: 12),
                            onChanged: (_) => _change(() {}, reprice: false),
                            decoration: const InputDecoration(
                              hintText: 'Share what you would like to do.',
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                              border: InputBorder.none,
                              counterText: '',
                            ),
                          ),
                          Text(
                            '${_notes.text.characters.length} / 350',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 23),
                  _estimate(),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: const TextStyle(color: travelerRust),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.only(left: 25, right: 38),
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFA84B32),
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: 'Nunito Sans',
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onPressed: _busy ? null : _save,
                      child: Text(
                        _busy
                            ? 'Please wait…'
                            : _quote == null
                            ? 'Get price'
                            : 'Let’s Go Migo!',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
