import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class AccountRepository {
  AccountRepository(this.client);

  final SupabaseClient client;

  Future<bool> authenticate({
    required String email,
    required String password,
    String? name,
    String? phone,
  }) async {
    if (name == null) {
      await client.auth.signInWithPassword(email: email, password: password);
      return true;
    }
    final response = await client.auth.signUp(
      email: email,
      password: password,
      data: {
        'display_name': name,
        if (phone != null && phone.isNotEmpty) 'contact_phone': phone,
      },
    );
    return response.session != null;
  }

  Future<Map<String, dynamic>> profile() => client
      .from('profiles')
      .select()
      .eq('id', client.auth.currentUser!.id)
      .single();

  Future<String> updateName(String name) async {
    final saved = await client
        .from('profiles')
        .update({'display_name': name})
        .eq('id', client.auth.currentUser!.id)
        .select('display_name')
        .single();
    return saved['display_name'] as String;
  }

  StorageFileApi get _photos => client.storage.from('traveler-photos');
  String get _photoPath => '${client.auth.currentUser!.id}/avatar';

  Future<Uint8List?> profilePhoto() async {
    try {
      return await _photos.download(_photoPath);
    } on StorageException catch (error) {
      if (error.statusCode == '404' ||
          error.error == 'not_found' ||
          error.error == 'NoSuchKey')
        return null;
      rethrow;
    }
  }

  Future<void> updatePhoto(Uint8List bytes, String mime) async {
    await _photos.uploadBinary(
      _photoPath,
      bytes,
      fileOptions: FileOptions(
        contentType: mime,
        upsert: true,
        cacheControl: '0',
      ),
      retryAttempts: 0,
    );
  }

  Future<void> logout() => client.auth.signOut();
}
