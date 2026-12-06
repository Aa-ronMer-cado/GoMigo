import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'src/verification/id_verification_repository.dart';

const _maxPhotoBytes = 8 * 1024 * 1024;

typedef ProfilePhoto = ({Uint8List bytes, String mime});

Future<ProfilePhoto?> pickProfilePhoto() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1600,
    imageQuality: 88,
  );
  if (file == null) return null;
  if (await file.length() > _maxPhotoBytes) {
    throw const FormatException(
      'Choose a JPG, PNG, or WebP photo of up to 8 MB.',
    );
  }
  final bytes = await file.readAsBytes();
  final mime =
      IdVerificationRepository.imageType(bytes) ??
      (bytes.length >= 12 &&
              String.fromCharCodes(bytes, 0, 4) == 'RIFF' &&
              String.fromCharCodes(bytes, 8, 12) == 'WEBP'
          ? 'image/webp'
          : null);
  if (mime == null) {
    throw const FormatException('Choose a JPG, PNG, or WebP photo.');
  }
  return (bytes: bytes, mime: mime);
}

class ProfilePhotoEditor<T extends Object> extends StatefulWidget {
  const ProfilePhotoEditor({
    super.key,
    required this.upload,
    required this.save,
    required this.header,
    required this.visibility,
    this.saveStyle,
    required this.photo,
  });

  final Future<void> Function() upload;
  final Future<T> Function() save;
  final PreferredSizeWidget Function(bool saving) header;
  final String visibility;
  final ButtonStyle? saveStyle;
  final ProfilePhoto photo;

  @override
  State<ProfilePhotoEditor<T>> createState() => _ProfilePhotoEditorState<T>();
}

class _ProfilePhotoEditorState<T extends Object>
    extends State<ProfilePhotoEditor<T>> {
  bool _uploaded = false;
  bool _saving = false;
  bool _previewReady = false;
  bool _previewFailed = false;
  String? _error;

  Future<void> _save() async {
    if (_saving || !_previewReady || _previewFailed) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (!_uploaded) {
        await widget.upload();
        _uploaded = true;
      }
      final updated = await widget.save();
      if (mounted) Navigator.of(context).pop(updated);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _uploaded
            ? 'The photo uploaded, but the profile could not be saved. Try again.'
            : 'Could not upload your photo. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: widget.header(_saving),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Center(
            child: ClipOval(
              child: Image.memory(
                widget.photo.bytes,
                width: 146,
                height: 146,
                fit: BoxFit.cover,
                semanticLabel: 'Selected profile photo',
                frameBuilder: (context, child, frame, sync) {
                  if (!_previewReady && (frame != null || sync)) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && !_previewReady) {
                        setState(() => _previewReady = true);
                      }
                    });
                  }
                  return child;
                },
                errorBuilder: (context, error, stackTrace) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !_previewFailed) {
                      setState(() => _previewFailed = true);
                    }
                  });
                  return CircleAvatar(
                    radius: 73,
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.secondaryContainer,
                    foregroundColor: Theme.of(
                      context,
                    ).colorScheme.onSecondaryContainer,
                    child: const Icon(Icons.broken_image_outlined, size: 36),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(widget.visibility, textAlign: TextAlign.center),
          const SizedBox(height: 18),
          if (_saving) const LinearProgressIndicator(),
          if (_previewFailed || _error != null)
            Semantics(
              liveRegion: true,
              child: Text(
                _previewFailed
                    ? 'Could not open this photo. Choose another image.'
                    : _error!,
              ),
            ),
          FilledButton(
            style: widget.saveStyle,
            onPressed: _saving || !_previewReady || _previewFailed
                ? null
                : _save,
            child: Text(_saving ? 'Saving…' : 'Save photo'),
          ),
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    ),
  );
}

Future<String?> editProfileName(
  BuildContext context,
  String name, {
  InputDecoration decoration = const InputDecoration(labelText: 'Name'),
}) => showDialog<String>(
  context: context,
  builder: (_) => _EditName(name, decoration),
);

class _EditName extends StatefulWidget {
  const _EditName(this.name, this.decoration);
  final String name;
  final InputDecoration decoration;
  @override
  State<_EditName> createState() => _EditNameState();
}

class _EditNameState extends State<_EditName> {
  late final _controller = TextEditingController(text: widget.name);
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit name'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 80,
      onChanged: (_) => setState(() {}),
      decoration: widget.decoration,
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: _controller.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('Save'),
      ),
    ],
  );
}
