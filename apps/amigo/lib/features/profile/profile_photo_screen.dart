import 'package:flutter/material.dart';
import 'package:gomigo_shared_widgets/profile_editing.dart';

import '../../navigation/amigo_ui.dart';
import 'profile_fields.dart';
import 'profile_repository.dart';

typedef AmigoProfilePhoto = ProfilePhoto;

Future<AmigoProfilePhoto?> pickAmigoProfilePhoto() => pickProfilePhoto();

class AmigoProfilePhotoScreen extends StatefulWidget {
  const AmigoProfilePhotoScreen({
    super.key,
    required this.repository,
    required this.photo,
  });

  final AmigoProfileRepository repository;
  final AmigoProfilePhoto photo;

  @override
  State<AmigoProfilePhotoScreen> createState() =>
      _AmigoProfilePhotoScreenState();
}

class _AmigoProfilePhotoScreenState extends State<AmigoProfilePhotoScreen> {
  late final _path = widget.repository.newPhotoPath(widget.photo.mime);

  @override
  Widget build(BuildContext context) =>
      ProfilePhotoEditor<Map<String, dynamic>>(
        photo: widget.photo,
        visibility: 'Travelers can see your profile photo.',
        header: (saving) => amigoHeader(
          'Edit profile photo',
          leading: saving ? const SizedBox.shrink() : const AmigoBackButton(),
        ),
        saveStyle: profileSaveStyle(),
        upload: () => widget.repository.uploadPhoto(
          _path,
          widget.photo.bytes,
          widget.photo.mime,
        ),
        save: () => widget.repository.update({'photo_path': _path}),
      );
}
