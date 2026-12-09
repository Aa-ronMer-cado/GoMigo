import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gomigo_shared_widgets/device_location.dart';
import 'package:latlong2/latlong.dart';

import '../../navigation/traveler_ui.dart';
import 'amigo_photo.dart';
import 'amigo_profile_screen.dart';
import 'discovery_repository.dart';
import 'nearby_amigos.dart';

class FindingMigoScreen extends StatefulWidget {
  const FindingMigoScreen({
    super.key,
    required this.repository,
    required this.request,
    required this.onBack,
  });
  final DiscoveryRepository repository;
  final void Function(BuildContext, Map<String, dynamic>) request;
  final VoidCallback onBack;

  @override
  State<FindingMigoScreen> createState() => _FindingMigoScreenState();
}

class _FindingMigoScreenState extends State<FindingMigoScreen>
    with WidgetsBindingObserver {
  DiscoveryRepository get _repository => widget.repository;
  late Future<List<Map<String, dynamic>>> _loading;
  Set<String> _favorites = {};
  final _updating = <String>{};
  List<Map<String, dynamic>> _reviews = [];
  bool _locating = false;
  LatLng? _origin;
  String? _locationMessage;
  DeviceLocationSettings? _settings;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loading = _load();
    unawaited(_findLocation());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_findLocation());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _findLocation({bool requestPermission = false}) async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _origin = null;
      _locationMessage = null;
    });
    try {
      await requireDeviceLocation(requestPermission: requestPermission);
      final position = await readDevicePosition();
      if (mounted) {
        setState(() {
          _origin = LatLng(position.latitude, position.longitude);
          _settings = null;
        });
      }
    } on DeviceLocationException catch (error) {
      if (mounted) {
        setState(() {
          _locationMessage = error.message;
          _settings = error.settings ?? (requestPermission ? null : _settings);
        });
      }
    } catch (_) {
      if (mounted)
        setState(
          () => _locationMessage = 'Could not get your location. Try again.',
        );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _openSettings(DeviceLocationSettings settings) async {
    if (await openDeviceLocationSettings(settings) || !mounted) return;
    setState(
      () => _locationMessage =
          'Enable location in your device or browser settings.',
    );
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final (amigos, favorites, reviews) = await (
      _repository.amigos(),
      _repository.favorites(),
      _repository.reviews(),
    ).wait;
    _favorites = favorites;
    _reviews = reviews;
    return amigos;
  }

  Future<void> _favorite(String id, bool value) async {
    if (_updating.contains(id)) return;
    setState(() => _updating.add(id));
    try {
      await _repository.setFavorite(id, value);
      if (mounted)
        setState(() => value ? _favorites.add(id) : _favorites.remove(id));
    } finally {
      if (mounted) setState(() => _updating.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: travelerHeader('Find a Migo', onBack: widget.onBack),
    body: FutureBuilder(
      future: _loading,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return TravelerError(
            'Could not load Amigos.',
            onRetry: () => setState(() {
              _loading = _load();
            }),
          );
        final all = snapshot.data;
        if (all == null)
          return const Center(child: CircularProgressIndicator());
        final nearby = discoveryResults(all, origin: _origin);
        return RefreshIndicator(
          onRefresh: () async {
            setState(() {
              _loading = _load();
            });
            try {
              await _loading;
            } catch (_) {
              /* FutureBuilder shows the failure. */
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(14),
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  'What do you want to do today?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: travelerInk,
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _locationControl(),
              const SizedBox(height: 12),
              if (nearby.isEmpty && _origin != null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'No available Amigos within $discoveryRadiusKm km.',
                  ),
                ),
              for (final result in nearby) _card(result.profile, result.meters),
            ],
          ),
        );
      },
    ),
  );

  Widget _locationControl() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: travelerRust,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: _locating
            ? null
            : () => _findLocation(requestPermission: true),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Within $discoveryRadiusKm km',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              _locating
                  ? 'Finding your location…'
                  : _origin == null
                  ? 'Check location'
                  : 'Update location',
            ),
          ],
        ),
      ),
      if (_locating)
        const LinearProgressIndicator(semanticsLabel: 'Finding your location'),
      if (_locationMessage case final message?)
        Semantics(liveRegion: true, child: Text(message)),
      if (_settings case final settings?)
        TextButton(
          onPressed: _locating ? null : () => _openSettings(settings),
          child: Text(settings.label),
        ),
    ],
  );

  Widget _card(Map<String, dynamic> amigo, double meters) {
    final id = amigo['id'] as String;
    final rating = _reviews
        .where((review) => review['amigo_id'] == id)
        .toList();
    final stars = rating.isEmpty
        ? 'No reviews yet'
        : '${(rating.fold<int>(0, (sum, review) => sum + (review['rating'] as int)) / rating.length).toStringAsFixed(1)} (${rating.length})';
    final saved = _favorites.contains(id);
    final interests = (amigo['interests'] as List? ?? []).join(' • ');
    final languages = (amigo['languages'] as List? ?? []).join(', ');
    final rate = pesos(
      amigo['rate_centavos'],
    ).replaceFirst(RegExp(r'\.00$'), '');
    const metadata = TextStyle(color: travelerInk, fontSize: 11, height: 1.25);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TravelerCard(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        color: const Color(0xFFFDF6EF),
        radius: 25,
        child: Row(
          spacing: 12,
          children: [
            Flexible(
              flex: 3,
              child: AmigoPhoto(amigo, width: 122, height: 117),
            ),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Text(
                              amigo['display_name'] as String,
                              style: const TextStyle(
                                color: travelerInk,
                                fontSize: 18,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Row(
                              spacing: 4,
                              children: [
                                const TravelerAsset(
                                  'finding_star_filled',
                                  size: 16,
                                ),
                                Expanded(
                                  child: Text(
                                    stars,
                                    style: metadata.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (interests.isNotEmpty)
                              Text(
                                interests,
                                style: metadata,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            if (languages.isNotEmpty)
                              Row(
                                spacing: 4,
                                children: [
                                  const TravelerAsset(
                                    'finding_language',
                                    size: 13,
                                  ),
                                  Expanded(
                                    child: Text(
                                      languages,
                                      style: metadata,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 44,
                          height: 44,
                        ),
                        tooltip: saved
                            ? 'Remove from favorites'
                            : 'Save to favorites',
                        onPressed: _updating.contains(id)
                            ? null
                            : () async {
                                try {
                                  await _favorite(id, !saved);
                                } catch (_) {
                                  if (mounted)
                                    notifyTraveler(
                                      context,
                                      'Could not update favorites. Try again.',
                                    );
                                }
                              },
                        icon: saved
                            ? const Icon(
                                Icons.favorite,
                                color: travelerRust,
                                size: 22,
                              )
                            : const TravelerAsset('finding_heart', size: 22),
                      ),
                    ],
                  ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        '$rate/hr${amigo['is_test'] == true ? ' · Demo' : ''}',
                        style: const TextStyle(
                          color: travelerInk,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFA84B32),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(74, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          tapTargetSize: MaterialTapTargetSize.padded,
                          textStyle: const TextStyle(
                            fontFamily: 'Nunito Sans',
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (profileContext) => AmigoProfileScreen(
                              amigo: amigo,
                              repository: _repository,
                              favorite: saved,
                              onFavorite: (value) => _favorite(id, value),
                              onRequest: () =>
                                  widget.request(profileContext, amigo),
                            ),
                          ),
                        ),
                        child: const Text('View Profile'),
                      ),
                    ],
                  ),
                  Text(
                    'About ${(meters / 1000).toStringAsFixed(1)} km away',
                    style: metadata,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
