import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';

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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.editProfile),
      body: ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [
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
