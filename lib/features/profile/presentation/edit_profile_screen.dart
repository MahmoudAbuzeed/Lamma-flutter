import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../media/data/media_repository.dart';
import '../data/photo_picker.dart';
import 'avatar_crop_screen.dart';

enum _PhotoChoice { library, camera, remove }

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  late final TextEditingController _name;
  late final TextEditingController _username;
  late final TextEditingController _bio;
  late final TextEditingController _country;
  bool _busy = false;

  /// The picture just chosen, shown at once instead of waiting for its link.
  ImageProvider? _preview;
  bool _photoBusy = false;
  double _photoSent = 0;

  @override
  void initState() {
    super.initState();
    final u = ref.read(authControllerProvider).user;
    _name = TextEditingController(text: u?.name ?? '');
    _username = TextEditingController(text: u?.username ?? '');
    _bio = TextEditingController(text: u?.bio ?? '');
    _country = TextEditingController(text: u?.country ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    _country.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final u = ref.read(authControllerProvider).user;
      final patch = <String, dynamic>{
        if (_name.text.trim() != u?.name) 'name': _name.text.trim(),
        if (_username.text.trim().isNotEmpty && _username.text.trim() != u?.username)
          'username': _username.text.trim(),
        if (_bio.text.trim() != (u?.bio ?? '')) 'bio': _bio.text.trim(),
        if (_country.text.trim().isNotEmpty && _country.text.trim().toUpperCase() != u?.country)
          'country': _country.text.trim().toUpperCase(),
      };
      if (patch.isNotEmpty) await ref.read(authControllerProvider.notifier).updateProfile(patch);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _hasPhoto =>
      _preview != null || (ref.read(authControllerProvider).user?.avatarUrl ?? '').isNotEmpty;

  /// The photo is its own change: it applies as soon as it is chosen, not on Save.
  Future<void> _changePhoto() async {
    if (_photoBusy) return;
    final l10n = context.l10n;
    final picker = ref.read(photoPickerProvider);
    final choice = await showModalBottomSheet<_PhotoChoice>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(LammaIcons.image),
              title: Text(l10n.photoFromLibrary),
              onTap: () => Navigator.pop(ctx, _PhotoChoice.library),
            ),
            if (picker.cameraAvailable)
              ListTile(
                leading: const Icon(LammaIcons.camera),
                title: Text(l10n.takePhoto),
                onTap: () => Navigator.pop(ctx, _PhotoChoice.camera),
              ),
            if (_hasPhoto)
              ListTile(
                leading: const Icon(LammaIcons.delete),
                title: Text(l10n.removePhoto),
                onTap: () => Navigator.pop(ctx, _PhotoChoice.remove),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == _PhotoChoice.remove) return await _removePhoto();
    try {
      final source = await picker.pick(camera: choice == _PhotoChoice.camera);
      if (source == null || !mounted) return;
      final square = await showAvatarCrop(context, source);
      if (square == null || !mounted) return;
      setState(() {
        _photoBusy = true;
        _photoSent = 0;
        _preview = MemoryImage(square);
      });
      final asset = await ref
          .read(mediaRepositoryProvider)
          .upload(
            bytes: square,
            mime: 'image/png',
            kind: 'IMAGE',
            onProgress: (sent) {
              if (mounted) setState(() => _photoSent = sent);
            },
          );
      await ref.read(authControllerProvider.notifier).updateProfile({
        'avatarMediaId': asset['id'] as String? ?? asset['assetId'] as String,
      });
      if (mounted) showToast(context, l10n.photoUpdated);
    } on PhotoAccessDenied {
      if (mounted) showToast(context, l10n.photoAccessDenied);
    } catch (e) {
      if (mounted) {
        // Back to the picture the account really has.
        setState(() => _preview = null);
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _removePhoto() async {
    final l10n = context.l10n;
    setState(() => _photoBusy = true);
    try {
      await ref.read(authControllerProvider.notifier).updateProfile({'avatarMediaId': null});
      if (mounted) {
        setState(() => _preview = null);
        showToast(context, l10n.photoRemoved);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final user = ref.watch(authControllerProvider.select((s) => s.user));
    final hasPhoto = _preview != null || (user?.avatarUrl ?? '').isNotEmpty;
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.editProfile),
      body: ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [
          Center(
            child: _PhotoButton(
              name: user?.displayName ?? '',
              imageUrl: user?.avatarUrl,
              preview: _preview,
              busy: _photoBusy,
              sent: _photoSent,
              label: hasPhoto ? l10n.changePhoto : l10n.addPhoto,
              onTap: _changePhoto,
            ),
          ),
          const SizedBox(height: LammaSpace.lg),
          LammaTextField(label: l10n.name, controller: _name),
          const SizedBox(height: LammaSpace.md),
          LammaTextField(
            label: l10n.username,
            controller: _username,
            textDirection: TextDirection.ltr,
          ),
          const SizedBox(height: LammaSpace.md),
          LammaTextField(label: l10n.bio, controller: _bio),
          const SizedBox(height: LammaSpace.md),
          LammaTextField(
            label: l10n.country,
            controller: _country,
            textDirection: TextDirection.ltr,
            maxLength: 2,
          ),
          const SizedBox(height: LammaSpace.xl),
          LammaButton(label: l10n.save, loading: _busy, onPressed: _busy ? null : _save),
        ],
      ),
    );
  }
}

/// The avatar as the way to change it: a camera badge, and the upload's
/// progress around the picture while it travels.
class _PhotoButton extends StatelessWidget {
  const _PhotoButton({
    required this.name,
    required this.imageUrl,
    required this.preview,
    required this.busy,
    required this.sent,
    required this.label,
    required this.onTap,
  });

  final String name;
  final String? imageUrl;
  final ImageProvider? preview;
  final bool busy;
  final double sent;
  final String label;
  final VoidCallback onTap;

  static const double _size = 96;
  static const double _badge = 32;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: busy ? null : onTap,
            behavior: HitTestBehavior.opaque,
            child: SizedBox.square(
              dimension: _size + LammaSpace.sm,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (busy)
                    SizedBox.square(
                      dimension: _size + LammaSpace.sm,
                      // The bytes are sent well before the server has finished
                      // with them, so the ring turns freely once they are.
                      child: CircularProgressIndicator(
                        value: sent > 0 && sent < 1 ? sent : null,
                        strokeWidth: 3,
                        color: c.saffron,
                      ),
                    ),
                  Opacity(
                    opacity: busy ? 0.6 : 1,
                    child: UserAvatar(name: name, imageUrl: imageUrl, image: preview, size: _size),
                  ),
                  PositionedDirectional(
                    end: 0,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: c.saffron,
                        shape: CircleBorder(side: BorderSide(color: c.surface, width: 2)),
                      ),
                      child: SizedBox.square(
                        dimension: _badge,
                        child: Icon(LammaIcons.camera, size: LammaIconSize.sm, color: c.onSaffron),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        TextButton(
          onPressed: busy ? null : onTap,
          child: Text(label, style: LammaType.labelLg.copyWith(color: c.saffronText)),
        ),
      ],
    );
  }
}
