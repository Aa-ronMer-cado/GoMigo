import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:traveler/features/authentication/account_repository.dart';
import 'package:traveler/features/profile/profile_screen.dart';

void main() {
  testWidgets('avatar saves a photo and the Name row saves a name separately', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const picker = MethodChannel('plugins.flutter.io/image_picker');
    final messenger = tester.binding.defaultBinaryMessenger;
    final file = File(
      'assets/figma/location_travelers_mystery_map_icon_png1.png',
    ).absolute;
    var chosePhoto = false;
    messenger.setMockMethodCallHandler(picker, (call) async {
      expect(call.method, 'pickImage');
      chosePhoto = true;
      return file.path;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(picker, null));
    final account = _Account();
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(account: account, onWalkthrough: () {}),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Edited Traveler');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Save'));
    await tester.pumpAndSettle();
    await tester.pump();
    expect(account.name, 'Edited Traveler');
    expect(find.text('Edited Traveler'), findsOneWidget);
    expect(chosePhoto, isFalse);

    await tester.runAsync(() async {
      final avatar = find
          .ancestor(of: find.text('E'), matching: find.byType(InkWell))
          .first;
      await tester.tap(avatar);
      await tester.pumpAndSettle();
      final preview = find.byWidgetPredicate(
        (widget) =>
            widget is Image && widget.semanticLabel == 'Selected profile photo',
      );
      for (var attempt = 0; attempt < 25 && !tester.any(preview); attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pumpAndSettle();
      }
      expect(preview, findsOneWidget);
      await precacheImage(
        tester.widget<Image>(preview).image,
        tester.element(preview),
      );
      await tester.pumpAndSettle();
      expect(find.text('Edit profile photo'), findsOneWidget);
      expect(find.text('Edit name'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Save photo'));
      await tester.pumpAndSettle();
    });
    await tester.pumpAndSettle();
    expect(chosePhoto, isTrue);
    expect(account.photo, isNotEmpty);
    expect(account.name, 'Edited Traveler');
    expect(find.text('Edit profile photo'), findsNothing);
    expect(find.byType(Image), findsOneWidget);
  });
}

class _Account extends Fake implements AccountRepository {
  @override
  final client = _Client();
  String name = 'Traveler Account';
  Uint8List? photo;

  @override
  Future<Map<String, dynamic>> profile() async => {'display_name': name};

  @override
  Future<Uint8List?> profilePhoto() async => photo;

  @override
  Future<String> updateName(String name) async => this.name = name;

  @override
  Future<void> updatePhoto(Uint8List bytes, String mime) async {
    expect(mime, 'image/png');
    photo = bytes;
  }
}

class _Client extends Fake implements SupabaseClient {
  @override
  final auth = _Auth();
}

class _Auth extends Fake implements GoTrueClient {
  @override
  final currentUser = const User(
    id: 'test-traveler',
    appMetadata: {},
    userMetadata: null,
    aud: 'authenticated',
    createdAt: '',
  );
}
