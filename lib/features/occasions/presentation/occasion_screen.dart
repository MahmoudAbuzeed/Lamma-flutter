import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/error_codes.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../media/data/media_repository.dart';
import '../../monetization/data/purchase_controller.dart';
import '../../monetization/data/subscription_repository.dart';
import '../../monetization/presentation/paywall.dart' show purchaseStatusLine;
import '../../profile/data/photo_picker.dart';
import '../../profile/presentation/avatar_crop_screen.dart';
import '../data/occasions_repository.dart';
import '../domain/occasion.dart';
import 'occasion_look.dart';

/// «طقم المناسبة» on one of my packs: whose day it is, which day, and their picture. What the
/// room will look like is at the top as it is filled in.
class OccasionScreen extends ConsumerWidget {
  const OccasionScreen({required this.quizId, super.key});

  final String quizId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kits = ref.watch(occasionKitsProvider);
    final value = kits.value;
    if (value != null) return _Form(quizId: quizId, kits: value);
    return LammaScaffold(
      appBar: LammaAppBar(title: context.l10n.occasionKit),
      body: Center(
        child: switch (kits) {
          AsyncError(:final error) => EmptyState(
            mood: MascotMood.sad,
            title: describeError(context, error),
            actionLabel: context.l10n.retry,
            onAction: () => ref.invalidate(occasionKitsProvider),
          ),
          _ => const Mascot(size: 120, mood: MascotMood.thinking),
        },
      ),
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.quizId, required this.kits});

  final String quizId;
  final OccasionKits kits;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  late final Occasion? _was = widget.kits.of(widget.quizId);
  late final _name = TextEditingController(text: _was?.name ?? '');
  late OccasionKind _kind = _was?.occasion ?? OccasionKind.birthday;

  /// A picture chosen here and already sent, waiting for Save.
  ImageProvider? _preview;
  String? _photoId;
  bool _dropped = false;
  bool _photoBusy = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _hasPhoto => _preview != null || (!_dropped && (_was?.photoUrl ?? '').isNotEmpty);

  Future<void> _pickPhoto() async {
    if (_photoBusy) return;
    final l10n = context.l10n;
    final before = _preview;
    try {
      final source = await ref.read(photoPickerProvider).pick(camera: false);
      if (source == null || !mounted) return;
      final square = await showAvatarCrop(context, source);
      if (square == null || !mounted) return;
      setState(() {
        _photoBusy = true;
        _preview = MemoryImage(square);
      });
      final asset = await ref
          .read(mediaRepositoryProvider)
          .upload(bytes: square, mime: 'image/png', kind: 'IMAGE');
      _photoId = asset['id'] as String? ?? asset['assetId'] as String;
      _dropped = false;
    } on PhotoAccessDenied {
      if (mounted) showToast(context, l10n.photoAccessDenied);
    } catch (e) {
      if (!mounted) return;
      setState(() => _preview = before);
      showError(context, e);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  void _dropPhoto() => setState(() {
    _preview = null;
    _photoId = null;
    _dropped = true;
  });

  Future<void> _save() async {
    final l10n = context.l10n;
    final name = _name.text.trim();
    if (name.isEmpty) return showToast(context, l10n.occasionNameNeeded);
    setState(() => _busy = true);
    try {
      await ref
          .read(occasionsRepositoryProvider)
          .dress(widget.quizId, kind: _kind, name: name, photoId: _photoId, dropPhoto: _dropped);
      ref.invalidate(occasionKitsProvider);
      if (!mounted) return;
      showToast(context, l10n.occasionSaved);
      context.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      // Used on another phone since this was opened: what is left to buy shows again.
      if (e is ApiException && e.code == ErrorCodes.occasionKitNeeded) {
        ref.invalidate(occasionKitsProvider);
      }
      showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final dressed = _was != null;
    final ready = dressed || widget.kits.available > 0;
    return LammaScaffold(
      accent: c.coral,
      appBar: LammaAppBar(title: l10n.occasionKit),
      body: ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [
          ListenableBuilder(
            listenable: _name,
            builder: (context, _) => OccasionBanner(
              photo: _preview,
              occasion: Occasion(
                quizId: widget.quizId,
                occasion: _kind,
                name: _name.text,
                photoUrl: _dropped ? null : _was?.photoUrl,
              ),
            ),
          ),
          const SizedBox(height: LammaSpace.md),
          Text(l10n.occasionKitBody, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
          const SizedBox(height: LammaSpace.xl),
          SectionHeader(title: l10n.occasionWhich, padding: EdgeInsets.zero),
          const SizedBox(height: LammaSpace.sm),
          Wrap(
            spacing: LammaSpace.sm,
            runSpacing: LammaSpace.sm,
            children: [
              for (final k in OccasionKind.values)
                _KindChip(kind: k, selected: k == _kind, onTap: () => setState(() => _kind = k)),
            ],
          ),
          const SizedBox(height: LammaSpace.xl),
          SectionHeader(title: l10n.occasionWho, padding: EdgeInsets.zero),
          const SizedBox(height: LammaSpace.sm),
          LammaTextField(
            key: const ValueKey('occasion-name'),
            label: l10n.occasionNameLabel,
            controller: _name,
            hint: l10n.occasionNameHint,
            maxLength: Occasion.maxName,
          ),
          const SizedBox(height: LammaSpace.lg),
          Row(
            children: [
              Expanded(
                child: LammaButton(
                  key: const ValueKey('occasion-photo'),
                  label: _hasPhoto ? l10n.occasionPhotoChange : l10n.occasionPhotoAdd,
                  icon: const Icon(LammaIcons.image),
                  kind: LammaButtonKind.secondary,
                  size: LammaButtonSize.md,
                  loading: _photoBusy,
                  onPressed: _photoBusy || _busy ? null : _pickPhoto,
                ),
              ),
              if (_hasPhoto)
                IconButton(
                  tooltip: l10n.removePhoto,
                  onPressed: _photoBusy || _busy ? null : _dropPhoto,
                  icon: Icon(LammaIcons.delete, color: c.textSecondary),
                ),
            ],
          ),
          const SizedBox(height: LammaSpace.sm),
          Text(l10n.occasionPhotoNote, style: LammaType.bodySm.copyWith(color: c.textSecondary)),
        ],
      ),
      bottom: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            LammaSpace.sm,
            LammaSpace.gutter,
            LammaSpace.sm,
          ),
          child: ready
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LammaButton(
                      key: const ValueKey('occasion-save'),
                      label: dressed ? l10n.save : l10n.occasionDress,
                      loading: _busy,
                      onPressed: _busy || _photoBusy ? null : _save,
                    ),
                    if (!dressed) ...[
                      const SizedBox(height: LammaSpace.xs),
                      Text(
                        l10n.occasionUsesKit(widget.kits.available),
                        style: LammaType.labelMd.copyWith(color: c.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                )
              : const _BuyKit(),
        ),
      ),
    );
  }
}

/// The way to a kit for a player who has none: the store's own price, or that there is none
/// to buy here.
class _BuyKit extends ConsumerWidget {
  const _BuyKit();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final open = ref.watch(storeOpenProvider);
    final kit = open ? ref.watch(catalogueProvider).value?.kits.firstOrNull : null;
    final products = open ? ref.watch(storeProductsProvider).value : null;
    final product = products?[kit?.productId];
    final purchase = ref.watch(purchaseControllerProvider);
    final status = purchaseStatusLine(l10n, purchase.phase, kit: true);
    final id = kit?.productId;
    if (id == null || product == null) {
      return Text(
        l10n.occasionNoKit,
        key: const ValueKey('occasion-none'),
        style: LammaType.titleMd.copyWith(color: c.textSecondary),
        textAlign: TextAlign.center,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LammaButton(
          key: const ValueKey('occasion-buy'),
          label: l10n.occasionBuy(product.priceText),
          loading: purchase.busy,
          onPressed: purchase.busy
              ? null
              : () async {
                  if (!await ensureAccount(context, ref, AccountAction.subscribe)) return;
                  unawaited(ref.read(purchaseControllerProvider.notifier).buyKit(id));
                },
        ),
        const SizedBox(height: LammaSpace.xs),
        Text(
          status ?? l10n.occasionBuyNote,
          style: LammaType.labelMd.copyWith(
            color: purchase.phase == PurchasePhase.failed ? c.wrong : c.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({required this.kind, required this.selected, required this.onTap});

  final OccasionKind kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: GlowCard(
        key: ValueKey('occasion-${kind.name}'),
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
        borderSide: selected ? BorderSide(color: c.saffron, width: 2) : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LammaEmoji(kind.emoji, size: 24),
            const SizedBox(width: LammaSpace.sm),
            Text(kind.label(context.l10n), style: LammaType.titleMd.copyWith(color: c.textPrimary)),
          ],
        ),
      ),
    );
  }
}

/// On «باكدجاتي»: what a kit is, and the way to put one on a pack. [packs] are those that can
/// be dressed (my drafts and private packs).
class OccasionEntry extends ConsumerWidget {
  const OccasionEntry({required this.packs, super.key});

  final List<({String id, String title})> packs;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    if (packs.isEmpty) {
      showToast(context, context.l10n.occasionPackFirst);
      unawaited(context.push(Routes.packNew));
      return;
    }
    if (packs.length == 1) {
      unawaited(context.push(Routes.occasion(packs.first.id)));
      return;
    }
    final id = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.7),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(
              LammaSpace.gutter,
              0,
              LammaSpace.gutter,
              LammaSpace.lg,
            ),
            children: [
              SectionHeader(title: sheet.l10n.occasionPickPack, padding: EdgeInsets.zero),
              const SizedBox(height: LammaSpace.sm),
              for (final p in packs)
                LammaListRow(
                  icon: LammaIcons.confetti,
                  title: p.title,
                  onTap: () => Navigator.pop(sheet, p.id),
                ),
            ],
          ),
        ),
      ),
    );
    if (id != null && context.mounted) unawaited(context.push(Routes.occasion(id)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      key: const ValueKey('occasion-entry'),
      onTap: () => unawaited(_open(context, ref)),
      child: Row(
        children: [
          const LammaEmoji('🎂', size: 44),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.occasionKit, style: LammaType.titleLg.copyWith(color: c.textPrimary)),
                Text(
                  l10n.occasionEntryLine,
                  style: LammaType.bodySm.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
          Icon(LammaIcons.chevronEnd, size: LammaIconSize.md, color: c.textMuted),
        ],
      ),
    );
  }
}
