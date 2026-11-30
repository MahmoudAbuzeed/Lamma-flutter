import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/errors/error_presenter.dart';
import '../../core/l10n/l10n.dart';
import '../../core/providers/core_providers.dart';
import '../../core/theme/theme.dart';
import '../../features/auth/domain/auth_validators.dart';
import 'lamma_button.dart';
import 'lamma_text_field.dart';
import 'mascot.dart';

/// The longest name a guest picks here: room rows and score tables show it whole.
const int guestNameMaxLength = 24;

final _defaultGuestName = RegExp(r'^(Guest|ضيف)( \d{4})?$');

/// The name the server gives a guest who did not choose one ("Guest", or "Guest 4821" /
/// "ضيف 4821" from contracts 0.21.0).
bool isDefaultGuestName(String name) {
  final n = name.trim();
  return n.isEmpty || _defaultGuestName.hasMatch(n);
}

/// The words under a name box for what [checkName] found, or null.
String? guestNameError(BuildContext context, String? value) {
  final l10n = context.l10n;
  return switch (checkName(value)) {
    null => null,
    AuthFieldProblem.nameShort => l10n.errNameShort,
    _ => l10n.errRequired,
  };
}

/// Asks for a name. Answers the trimmed name, or null when the sheet is closed.
Future<String?> askGuestName(BuildContext context, {String? initial}) =>
    showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => GuestNameSheet(initial: initial),
    );

/// Before a guest plays with others (hosting or joining a room): a guest still on the
/// default name is asked for one, so a table of guests is not a table of "Guest". Answers
/// whether to go on.
Future<bool> ensureGuestName(BuildContext context, WidgetRef ref) async {
  final user = ref.read(authControllerProvider).user;
  if (user == null || !user.isGuest || !isDefaultGuestName(user.name)) return true;
  final name = await askGuestName(context);
  if (name == null || !context.mounted) return false;
  try {
    await ref.read(authControllerProvider.notifier).updateProfile({'name': name});
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

/// Lets a guest change the name the others see.
Future<void> renameGuest(BuildContext context, WidgetRef ref) async {
  final user = ref.read(authControllerProvider).user;
  if (user == null) return;
  final name = await askGuestName(
    context,
    initial: isDefaultGuestName(user.name) ? null : user.name,
  );
  if (name == null || name == user.name || !context.mounted) return;
  try {
    await ref.read(authControllerProvider.notifier).updateProfile({'name': name});
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// A name box with the rule guests and members share: two characters at least.
class GuestNameField extends StatelessWidget {
  const GuestNameField({
    required this.controller,
    super.key,
    this.autofocus = false,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => LammaTextField(
    label: context.l10n.name,
    helper: context.l10n.guestNameRule,
    controller: controller,
    autofocus: autofocus,
    maxLength: guestNameMaxLength,
    showCounter: true,
    textInputAction: TextInputAction.done,
    autofillHints: const [AutofillHints.givenName],
    validator: (v) => guestNameError(context, v),
    onSubmitted: onSubmitted,
  );
}

class GuestNameSheet extends StatefulWidget {
  const GuestNameSheet({super.key, this.initial});

  final String? initial;

  @override
  State<GuestNameSheet> createState() => _GuestNameSheetState();
}

class _GuestNameSheetState extends State<GuestNameSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial ?? '');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    if (_form.currentState?.validate() != true) return;
    Navigator.of(context).pop(_name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(LammaSpace.xl, 0, LammaSpace.xl, LammaSpace.xl),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Mascot(size: 72, mood: MascotMood.happy),
                const SizedBox(height: LammaSpace.md),
                Text(
                  l10n.guestNameTitle,
                  style: LammaType.displayMd.copyWith(color: c.textPrimary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: LammaSpace.xs),
                Text(
                  l10n.guestNameBody,
                  style: LammaType.bodyLg.copyWith(color: c.textSecondary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: LammaSpace.lg),
                GuestNameField(controller: _name, autofocus: true, onSubmitted: (_) => _done()),
                const SizedBox(height: LammaSpace.md),
                LammaButton(label: l10n.ok, onPressed: _done),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
