import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:gomigo_shared_widgets/password_settings.dart';
import 'package:gomigo_shared_widgets/profile_editing.dart';

import '../../navigation/traveler_ui.dart';
import '../authentication/account_repository.dart';
import '../verification/verification_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.account,
    required this.onWalkthrough,
  });
  final AccountRepository account;
  final VoidCallback onWalkthrough;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<(Map<String, dynamic>, Uint8List?)> _profile;
  bool _signingOut = false;
  bool _pickingPhoto = false;

  @override
  void initState() {
    super.initState();
    _profile = _load();
  }

  Future<(Map<String, dynamic>, Uint8List?)> _load() =>
      (widget.account.profile(), widget.account.profilePhoto()).wait;

  void _open(Widget Function() page) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => page()));

  Future<void> _edit(String name) async {
    final result = await editProfileName(
      context,
      name,
      decoration: travelerField('Name'),
    );
    if (!mounted || result == null || result == name) return;
    try {
      final saved = await widget.account.updateName(result);
      if (mounted) {
        setState(() {
          _profile = _profile.then(
            (latest) => ({...latest.$1, 'display_name': saved}, latest.$2),
          );
        });
      }
    } catch (_) {
      if (mounted)
        notifyTraveler(context, 'Could not save your name. Try again.');
    }
  }

  Future<void> _changePhoto() async {
    if (_pickingPhoto) return;
    setState(() => _pickingPhoto = true);
    try {
      final photo = await pickProfilePhoto();
      if (!mounted || photo == null) return;
      final saved = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(
          builder: (_) => ProfilePhotoEditor<Uint8List>(
            photo: photo,
            visibility: 'Your profile photo is visible only to you.',
            header: (saving) => AppBar(
              title: const Text('Edit profile photo'),
              automaticallyImplyLeading: !saving,
              backgroundColor: travelerSage,
              foregroundColor: travelerInk,
            ),
            upload: () => widget.account.updatePhoto(photo.bytes, photo.mime),
            save: () async => photo.bytes,
          ),
        ),
      );
      if (mounted && saved != null) {
        setState(() {
          _profile = _profile.then((latest) => (latest.$1, saved));
        });
      }
    } on FormatException catch (error) {
      if (mounted) notifyTraveler(context, error.message);
    } catch (_) {
      if (mounted)
        notifyTraveler(context, 'Could not open your photos. Try again.');
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Future<void> _logout() async {
    setState(() => _signingOut = true);
    try {
      await widget.account.logout();
    } catch (_) {
      if (mounted) notifyTraveler(context, 'Could not log out. Try again.');
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Widget _profileCard({required Widget child}) => Material(
    color: travelerCream,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: travelerBorder),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );

  Widget _tile(
    String asset,
    String title,
    VoidCallback? onTap, {
    bool chevron = true,
  }) => ListTile(
    leading: TravelerAsset(
      asset,
      size: 21,
      color: asset == 'profile_logout' ? travelerRust : const Color(0xFF557753),
    ),
    title: Text(title),
    trailing: chevron ? const TravelerAsset('profile_chevron', size: 10) : null,
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: travelerHeader('Profile'),
    body: FutureBuilder(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return TravelerError(
            'Could not load your profile.',
            onRetry: () => setState(() {
              _profile = _load();
            }),
          );
        final profile = snapshot.data;
        if (profile == null)
          return const Center(child: CircularProgressIndicator());
        final (info, photo) = profile;
        final user = widget.account.client.auth.currentUser!;
        final name = info['display_name'] as String;
        final phone = user.userMetadata?['contact_phone'] as String?;
        final choosePhoto = _pickingPhoto ? null : _changePhoto;
        final initial = Center(
          child: Text(
            name.characters.firstOrNull?.toUpperCase() ?? 'T',
            style: const TextStyle(
              color: travelerInk,
              fontSize: 52,
              fontWeight: FontWeight.w800,
            ),
          ),
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  Semantics(
                    label: 'Choose profile photo',
                    button: true,
                    enabled: choosePhoto != null,
                    child: Material(
                      color: travelerSage,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: choosePhoto,
                        child: SizedBox.square(
                          dimension: 152,
                          child: photo == null
                              ? initial
                              : Image.memory(
                                  photo,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => initial,
                                ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit profile photo',
                    onPressed: choosePhoto,
                    icon: const TravelerAsset('profile_edit'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Center(child: Text('Traveler account')),
            const SizedBox(height: 18),
            const Text('Personal information'),
            const SizedBox(height: 8),
            _profileCard(
              child: Column(
                children: [
                  ListTile(
                    title: Text(name),
                    subtitle: const Text('Name'),
                    leading: const TravelerAsset('profile_id'),
                    trailing: const TravelerAsset('profile_chevron', size: 10),
                    onTap: () => _edit(name),
                  ),
                  if (user.email != null)
                    ListTile(
                      title: Text(user.email!),
                      subtitle: const Text('Email address'),
                      leading: const Icon(Icons.email_outlined),
                    ),
                  if (phone != null && phone.isNotEmpty)
                    ListTile(
                      title: Text(phone),
                      subtitle: const Text('Mobile number'),
                      leading: const Icon(Icons.phone_outlined),
                    ),
                  _tile(
                    'profile_id',
                    'ID verification',
                    () => _open(
                      () => VerificationScreen(client: widget.account.client),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _profileCard(
              child: ListTile(
                leading: const TravelerAsset('profile_card', size: 21),
                title: const Text('Manage Payment Methods'),
                trailing: const TravelerAsset('profile_add', size: 16),
                onTap: () => _open(() => const _PaymentMethods()),
              ),
            ),
            const SizedBox(height: 15),
            const Text('Account settings'),
            const SizedBox(height: 8),
            _profileCard(
              child: Column(
                children: [
                  _tile(
                    'profile_help',
                    'Help & Support',
                    () => _open(() => const _SupportScreen()),
                  ),
                  _tile(
                    'profile_settings',
                    'Settings',
                    () => _open(
                      () => _SettingsScreen(
                        account: widget.account,
                        onWalkthrough: widget.onWalkthrough,
                      ),
                    ),
                  ),
                  _tile(
                    'profile_logout',
                    _signingOut ? 'Logging out…' : 'Log Out',
                    _signingOut ? null : _logout,
                    chevron: false,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _SettingsScreen extends StatelessWidget {
  const _SettingsScreen({required this.account, required this.onWalkthrough});
  final AccountRepository account;
  final VoidCallback onWalkthrough;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: travelerHeader('Settings'),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TravelerCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Material(
                type: MaterialType.transparency,
                child: PasswordSettingsTile(auth: account.client.auth),
              ),
              ListTile(
                title: const Text('Location permission'),
                subtitle: const Text(
                  'You choose when to share or record your location on the meetup map.',
                ),
                trailing: const TravelerAsset('profile_chevron', size: 10),
                onTap: () async {
                  var opened = false;
                  if (!kIsWeb) {
                    try {
                      opened = await Geolocator.openAppSettings();
                    } catch (_) {}
                  }
                  if (!opened && context.mounted) {
                    notifyTraveler(
                      context,
                      'Manage location permission in your device or browser settings.',
                    );
                  }
                },
              ),
              ListTile(
                title: const Text('Replay walkthrough'),
                onTap: () {
                  Navigator.pop(context);
                  onWalkthrough();
                },
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _SupportScreen extends StatelessWidget {
  const _SupportScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: travelerHeader('Help & Support'),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        TravelerCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ExpansionTile(
                title: Text('How do I get verified?'),
                children: [
                  ListTile(
                    title: Text(
                      'Open Profile, choose ID verification, and submit both sides of a fictional or authorized test ID. Check that screen for the reviewer’s decision.',
                    ),
                  ),
                ],
              ),
              ExpansionTile(
                title: Text('How do I cancel a booking?'),
                children: [
                  ListTile(
                    title: Text(
                      'Open the booking from History. Cancel an open test checkout before cancelling the booking. Paid demo bookings cannot be cancelled from the app.',
                    ),
                  ),
                ],
              ),
              ExpansionTile(
                title: Text('Who can see my location?'),
                children: [
                  ListTile(
                    title: Text(
                      'Only the participants of your booking can see a shared location. Turn it off in the meetup map at any time.',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _PaymentMethods extends StatelessWidget {
  const _PaymentMethods();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: travelerHeader('Manage Payment Methods'),
    body: ListView(
      padding: const EdgeInsets.all(28),
      children: [
        Text('Test payments', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 10),
        const Text(
          'Open an accepted booking to try a payment in Xendit Test Mode.',
        ),
        const SizedBox(height: 18),
        const TravelerCard(
          child: ListTile(
            leading: TravelerAsset('profile_card'),
            title: Text('Test card'),
            subtitle: Text(
              'Enter test card details directly on the hosted checkout page.',
            ),
          ),
        ),
      ],
    ),
  );
}
