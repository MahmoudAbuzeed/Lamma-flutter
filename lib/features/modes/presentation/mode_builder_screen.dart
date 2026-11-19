import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/mode.dart';
import '../../quiz/presentation/format_label.dart';
import '../../quiz/presentation/quiz_detail_screen.dart';
import '../../studio/presentation/studio_tab.dart' show FormatGrid;

/// My modes: list, create, edit, publish.
class ModesScreen extends ConsumerStatefulWidget {
  const ModesScreen({super.key});

  @override
  ConsumerState<ModesScreen> createState() => _ModesScreenState();
}

class _ModesScreenState extends ConsumerState<ModesScreen> {
  late Future<List<Mode>> _mine = ref.read(modesRepositoryProvider).mine();

  void _refresh() => setState(() => _mine = ref.read(modesRepositoryProvider).mine());

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LammaScaffold(
      accent: c.lilac,
      appBar: LammaAppBar(title: context.l10n.modes),
      body: FutureBuilder<List<Mode>>(
        future: _mine,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text(describeError(context, snap.error!)));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            children: [
              LammaButton(
                label: context.l10n.modesSubtitle,
                icon: const Icon(LammaIcons.add),
                onPressed: () async {
                  await context.push(Routes.modeBuilder());
                  _refresh();
                },
              ),
              const SizedBox(height: LammaSpace.lg),
              for (final (i, m) in list.indexed)
                StaggerIn(
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                    child: GlowCard(
                      padding: const EdgeInsets.all(LammaSpace.md),
                      onTap: () async {
                        await context.push(Routes.modeBuilder(m.id));
                        _refresh();
                      },
                      child: Row(
                        children: [
                          _ArtTile(emoji: m.emoji, size: 44),
                          const SizedBox(width: LammaSpace.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.name,
                                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                EmojiText(
                                  m.ruleTagLine,
                                  style: LammaType.labelSm.copyWith(color: c.textSecondary),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: LammaSpace.sm),
                          Text(switch (m.status) {
                            'DRAFT' => context.l10n.versionDraft,
                            'PUBLISHED' => context.l10n.statusPublished,
                            'REMOVED' => context.l10n.statusRemoved,
                            _ => '',
                          }, style: LammaType.labelSm.copyWith(color: c.textMuted)),
                          const SizedBox(width: LammaSpace.xs),
                          Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textMuted),
                        ],
                      ),
                    ),
                  ),
                ),
              if (list.isEmpty) EmptyState(mood: MascotMood.thinking, title: context.l10n.noData),
            ],
          );
        },
      ),
    );
  }
}

/// Builds a ruleset against `mode-rules.schema.json`, previews the chips and
/// shows the server's combination errors before saving.
class ModeBuilderScreen extends ConsumerStatefulWidget {
  const ModeBuilderScreen({super.key, this.modeId});

  final String? modeId;

  @override
  ConsumerState<ModeBuilderScreen> createState() => _ModeBuilderScreenState();
}

class _ModeBuilderScreenState extends ConsumerState<ModeBuilderScreen> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  Map<String, dynamic> _rules = {};
  Set<String> _formats = {'CLASSIC', 'MULTIPLE_CHOICE'};
  bool _busy = false;
  bool _loaded = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    if (widget.modeId != null) {
      ref
          .read(modesRepositoryProvider)
          .get(widget.modeId!)
          .then((m) {
            if (!mounted) return;
            setState(() {
              _name.text = m.name;
              _description.text = m.description ?? '';
              _rules = Map<String, dynamic>.from(m.rules);
              _formats = m.applicableFormats.toSet();
              _status = m.status;
              _loaded = true;
            });
          })
          .catchError((Object e) {
            if (mounted) showError(context, e);
          });
    } else {
      _loaded = true;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  ModeRules get _parsed => ModeRules.fromJson(_rules);

  void _set(String path, dynamic value) {
    setState(() {
      final parts = path.split('.');
      Map<String, dynamic> cur = _rules;
      for (final p in parts.take(parts.length - 1)) {
        cur = (cur[p] as Map<String, dynamic>?) ?? (cur[p] = <String, dynamic>{});
      }
      cur[parts.last] = value;
    });
  }

  Future<void> _save({bool publish = false}) async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(modesRepositoryProvider);
      final body = {
        'name': _name.text.trim(),
        if (_description.text.trim().isNotEmpty) 'description': _description.text.trim(),
        'rules': _parsed.toJson(),
        'applicableFormats': _formats.toList(),
      };
      final mode = widget.modeId == null
          ? await repo.create(body)
          : await repo.update(widget.modeId!, body);
      if (publish) await repo.publish(mode.id);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    if (!_loaded) return const LammaScaffold(body: Center(child: CircularProgressIndicator()));
    final r = _parsed;
    final errors = r.validateCombination(_formats);
    final preview = Mode(id: 'preview', name: _name.text.isEmpty ? '…' : _name.text, rules: _rules);
    return LammaScaffold(
      accent: c.lilac,
      appBar: LammaAppBar(
        title: switch (_status) {
          null => l10n.modes,
          'DRAFT' => '${l10n.modes} · ${l10n.versionDraft}',
          _ => '${l10n.modes} · ${l10n.published}',
        },
      ),
      body: ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [
          Center(
            child: ModeChip(mode: preview, selected: true, onTap: () {}),
          ),
          const SizedBox(height: LammaSpace.md),
          LammaTextField(label: l10n.name, controller: _name),
          const SizedBox(height: LammaSpace.sm),
          LammaTextField(label: l10n.bio, controller: _description),
          const SizedBox(height: LammaSpace.lg),
          _Section(
            emoji: '⏱',
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'quiz', label: Text('quiz')),
                  ButtonSegment(value: 'perItem', label: Text('item')),
                  ButtonSegment(value: 'none', label: Text('∞')),
                ],
                selected: {r.timer.kind.name},
                onSelectionChanged: (s) => _set('timer.kind', s.first),
              ),
              Slider(
                value: r.timer.seconds.toDouble().clamp(3, 600),
                min: 3,
                max: 600,
                divisions: 597,
                label: '${r.timer.seconds}s',
                onChanged: (v) => _set('timer.seconds', v.round()),
              ),
            ],
          ),
          _Section(
            emoji: '🔢',
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'free', label: Text('free')),
                  ButtonSegment(
                    value: 'forced',
                    label: LammaEmoji('🔢', size: LammaIconSize.md),
                  ),
                  ButtonSegment(
                    value: 'random',
                    label: LammaEmoji('🔀', size: LammaIconSize.md),
                  ),
                ],
                selected: {r.order.name},
                onSelectionChanged: (s) => _set('order', s.first),
              ),
            ],
          ),
          _Section(
            emoji: '💡',
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'always', label: Text('always')),
                  ButtonSegment(value: 'afterSeconds', label: Text('after')),
                  ButtonSegment(value: 'never', label: Text('never')),
                ],
                selected: {r.hints.name},
                onSelectionChanged: (s) => _set('hints', s.first),
              ),
              if (r.hints == HintsKind.afterSeconds)
                Slider(
                  value: r.hintDelaySec.toDouble(),
                  min: 0,
                  max: 120,
                  divisions: 120,
                  label: '${r.hintDelaySec}s',
                  onChanged: (v) => _set('hintDelaySec', v.round()),
                ),
            ],
          ),
          RowGroup(
            children: [
              _Toggle(
                emoji: '💣',
                label: 'minefield',
                value: r.minefield.enabled,
                onChanged: (v) => _set('minefield.enabled', v),
              ),
              if (r.minefield.enabled)
                Slider(
                  value: r.minefield.lives.toDouble(),
                  min: 1,
                  max: 10,
                  divisions: 9,
                  label: '${r.minefield.lives}',
                  onChanged: (v) => _set('minefield.lives', v.round()),
                ),
              _Toggle(
                emoji: '💀',
                label: 'sudden death',
                value: r.suddenDeath,
                onChanged: (v) => _set('suddenDeath', v),
              ),
              _Toggle(
                emoji: '🎰',
                label: 'wager',
                value: r.wager.enabled,
                onChanged: (v) {
                  _set('wager.enabled', v);
                  if (v && r.wager.min < 1) _set('wager.min', 100);
                },
              ),
              _Toggle(
                emoji: '🔔',
                label: 'buzzer',
                value: r.buzzer.enabled,
                onChanged: (v) => _set('buzzer.enabled', v),
              ),
              _Toggle(
                emoji: '👥',
                label: 'teams',
                value: r.team.enabled,
                onChanged: (v) => _set('team.enabled', v),
              ),
              _Toggle(
                emoji: '🎱',
                label: 'bingo',
                value: r.bingo.enabled,
                onChanged: (v) => _set('bingo.enabled', v),
              ),
              _Toggle(
                emoji: '🟥',
                label: 'show wrong in red',
                value: r.showWrongInRed,
                onChanged: (v) => _set('showWrongInRed', v),
              ),
              _Toggle(
                emoji: '🏳',
                label: 'give up allowed',
                value: r.giveUpAllowed,
                onChanged: (v) => _set('giveUpAllowed', v),
              ),
              _Toggle(
                emoji: '🎯',
                label: 'reveal at end',
                value: r.revealAtEnd,
                onChanged: (v) => _set('revealAtEnd', v),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.lg),
          Text(l10n.chooseFormat, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
          const SizedBox(height: LammaSpace.sm),
          FormatGrid(
            isSelected: (f) => _formats.contains(f.wire),
            onTap: (f) => setState(
              () => _formats.contains(f.wire) ? _formats.remove(f.wire) : _formats.add(f.wire),
            ),
          ),
          if (errors.isNotEmpty) ...[
            const SizedBox(height: LammaSpace.md),
            for (final e in errors) Text('• $e', style: LammaType.labelMd.copyWith(color: c.wrong)),
          ],
          const SizedBox(height: LammaSpace.xl),
          Row(
            children: [
              Expanded(
                child: LammaButton(
                  label: l10n.save,
                  kind: LammaButtonKind.secondary,
                  loading: _busy,
                  onPressed: _busy || errors.isNotEmpty || _name.text.trim().isEmpty
                      ? null
                      : () => _save(),
                ),
              ),
              const SizedBox(width: LammaSpace.sm),
              Expanded(
                child: _ArtButton(
                  emoji: '🚀',
                  loading: _busy,
                  onPressed: _busy || errors.isNotEmpty || _name.text.trim().isEmpty
                      ? null
                      : () => _save(publish: true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A button whose face is a picture, for the actions that have no wording yet.
class _ArtButton extends StatelessWidget {
  const _ArtButton({required this.emoji, required this.onPressed, this.loading = false});

  final String emoji;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => Semantics(
    label: emoji,
    child: LammaButton(
      label: '',
      // LammaButton keeps a gap between icon and label; the same inset before the picture
      // centres it on the face.
      icon: Padding(
        padding: const EdgeInsetsDirectional.only(start: 10),
        child: LammaEmoji(emoji, size: LammaIconSize.lg),
      ),
      loading: loading,
      onPressed: onPressed,
    ),
  );
}

/// A picture in a tinted tile, the leading mark of a row.
class _ArtTile extends StatelessWidget {
  const _ArtTile({required this.emoji, this.size = 36});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: ShapeDecoration(
      color: context.colors.surfaceGlass,
      shape: LammaShape.squircle(LammaRadius.sm),
    ),
    child: LammaEmoji(emoji, size: size * 0.62),
  );
}

/// One group of rule controls on paper, headed by its picture.
class _Section extends StatelessWidget {
  const _Section({required this.emoji, required this.children});

  final String emoji;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.md),
      child: GlowCard(
        padding: const EdgeInsets.all(LammaSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _ArtTile(emoji: emoji),
            ),
            const SizedBox(height: LammaSpace.sm),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// A rule switch: its picture, its name, and the switch. Tapping the row flips it.
class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.emoji,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String emoji;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.sm),
            child: Row(
              children: [
                _ArtTile(emoji: emoji),
                const SizedBox(width: LammaSpace.md),
                Expanded(
                  child: Text(label, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
                ),
                const SizedBox(width: LammaSpace.sm),
                Switch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
