import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../play/domain/answer_payload.dart';
import '../../play/engine/choice_matcher.dart';
import '../../play/inputs/discrete_inputs.dart';
import '../../play/renderers/globe_quiz_board.dart';
import '../../play/renderers/picture_click_board.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../domain/match_models.dart';
import 'party/party_format.dart' show matchMediaUrl, matchPreload;

/// Whether [item] is answered in a text box, where what is there is not an
/// answer until it is sent; everywhere else a tap says it all.
bool takesText(MatchItem item, {required bool typing}) => switch (item.item.input.kind) {
  InputKind.typed || InputKind.handwriting || InputKind.voice => true,
  InputKind.mcq => typing && typableChoices(item.item),
  _ => false,
};

/// The answer control of one live item, by its `input.kind`.
///
/// On its own it sends as soon as the player commits (a tap on an option, the
/// send key). With [onDraft] it only reports what the player has so far and
/// the caller sends it, which is how a party sends the answer and the value
/// together.
class LiveAnswerInput extends StatefulWidget {
  const LiveAnswerInput({
    required this.item,
    required this.answered,
    required this.onAnswer,
    super.key,
    this.onDraft,
    this.onSubmitDraft,
    this.hint,
    this.matchId,
    this.onPending,
    this.typing = false,
    this.initial,
  });

  final MatchItem item;
  final bool answered;

  /// The match has its answers typed: a choice question of words takes text, and sends the
  /// choice that text names.
  final bool typing;
  final Future<void> Function(AnswerPayload) onAnswer;

  /// The answer as it stands, null while there is none.
  final ValueChanged<AnswerPayload?>? onDraft;

  /// The keyboard's send key in draft mode.
  final VoidCallback? onSubmitDraft;

  /// Without [onDraft]: what is typed or set and not sent yet, null when
  /// there is nothing. It goes out as the answer if time runs out first.
  final ValueChanged<AnswerPayload?>? onPending;

  /// Placeholder of the typed field.
  final String? hint;

  /// The match this item belongs to. Every item gets a new input; with the
  /// match known, the globe opens where the player left it on the last
  /// question of the same map.
  final String? matchId;

  /// In draft mode: the answer the control opens with (what the player had
  /// chosen before a reconnect, or a teammate's answer they took up).
  final AnswerPayload? initial;

  @override
  State<LiveAnswerInput> createState() => _LiveAnswerInputState();
}

class _LiveAnswerInputState extends State<LiveAnswerInput> {
  final _text = TextEditingController();
  late final bool _typesChoice = widget.typing && typableChoices(widget.item.item);
  late final ChoiceMatcher _choices = ChoiceMatcher({
    for (final o in widget.item.item.input.options ?? const <Option>[]) o.id: o.text ?? '',
  });
  String? _picked;
  final Map<String, String> _buckets = {};
  List<String>? _order;

  bool get _drafting => widget.onDraft != null;

  @override
  void initState() {
    super.initState();
    switch (widget.initial) {
      case OptionAnswer(:final optionId):
        _picked = optionId;
        if (_typesChoice) {
          for (final o in widget.item.item.input.options ?? const <Option>[]) {
            if (o.id == optionId) _text.text = o.text ?? '';
          }
        }
      case RegionAnswer(:final regionId):
        _picked = regionId;
      case TrueFalseAnswer(:final value):
        _picked = '$value';
      case EmojiAnswer(:final emoji):
        _picked = emoji;
      case TextAnswer(:final text):
        _text.text = text;
      case OrderAnswer(:final order):
        _order = order;
      case SliderAnswer() || BucketsAnswer() || PointAnswer() || null:
        break;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _commit(AnswerPayload payload) {
    final draft = widget.onDraft;
    if (draft != null) {
      draft(payload);
    } else {
      widget.onAnswer(payload);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final input = widget.item.item.input;
    final answered = widget.answered;
    // A draft is changed freely until the caller sends it, so it shows as chosen, not as sent.
    final state = answered ? PickState.pending : (_drafting ? PickState.selected : PickState.none);
    switch (input.kind) {
      case InputKind.mcq when !_typesChoice:
        return McqOptions(
          options: input.options ?? const [],
          picked: _picked,
          pickState: state,
          canRepick: _drafting && !answered,
          mediaUrl: (id) => matchMediaUrl(widget.item, id),
          onPick: (o) {
            setState(() => _picked = o.id);
            _commit(OptionAnswer(o.id));
          },
        );
      case InputKind.trueFalse:
        return TrueFalseInput(
          picked: _picked == null ? null : _picked == 'true',
          pickState: state,
          canRepick: _drafting && !answered,
          onPick: (v) {
            setState(() => _picked = '$v');
            _commit(TrueFalseAnswer(v));
          },
        );
      case InputKind.emoji:
        return EmojiInput(
          options: input.emojiOptions ?? const [],
          picked: _picked,
          pickState: state,
          canRepick: _drafting && !answered,
          onPick: (e) {
            setState(() => _picked = e);
            _commit(EmojiAnswer(e));
          },
        );
      case InputKind.slider:
        return SliderInput(
          range: input.range ?? const SliderRange(min: 0, max: 100),
          answered: answered,
          onSubmit: (v) => _commit(SliderAnswer(v)),
          onChanged: _drafting ? null : (v) => widget.onPending?.call(SliderAnswer(v)),
        );
      case InputKind.tapRegion:
        final chips =
            widget.item.pool ??
            widget.item.regions
                ?.map((r) => Option(id: r.id, text: r.label ?? r.svgId ?? r.id))
                .toList() ??
            const <Option>[];
        Widget chipWrap(BuildContext _) => Wrap(
          spacing: LammaSpace.sm,
          runSpacing: LammaSpace.sm,
          children: [
            for (final o in chips)
              ChoiceChip(
                label: Text(o.text ?? o.id),
                selected: _picked == o.id,
                onSelected: answered
                    ? null
                    : (_) {
                        setState(() => _picked = o.id);
                        _commit(RegionAnswer(o.id));
                      },
              ),
          ],
        );
        // A diagram or a photo to tap: its picture is the question. Without a link to it the
        // names of its parts are what is left.
        final base = widget.item.image;
        final picture = matchMediaUrl(widget.item, base?.mediaId);
        final spots = widget.item.regions ?? const <Region>[];
        if (base != null && picture != null && spots.any((r) => r.shape != null)) {
          return PictureTapArea(
            link: picture,
            image: base,
            regions: spots,
            picked: _picked,
            credit: matchPreload(widget.item, base.mediaId)?.attribution,
            onPick: answered
                ? null
                : (id) {
                    setState(() => _picked = id);
                    _commit(RegionAnswer(id));
                  },
          );
        }
        final mapId = widget.item.mapAssetId;
        if (mapId == null || widget.item.pool != null) return chipWrap(context);
        // The question body scrolls, so the globe takes a fixed share of the screen.
        return SizedBox(
          height: (MediaQuery.sizeOf(context).height * 0.55).clamp(260.0, 420.0),
          child: GlobeQuizBoard(
            mapAssetId: mapId,
            regions: widget.item.regions ?? const <Region>[],
            cameraKey: widget.matchId,
            answered: {?_picked: null},
            enabled: !answered,
            onRegionTap: (id) {
              setState(() => _picked = id);
              _commit(RegionAnswer(id));
            },
            fallback: chipWrap,
          ),
        );
      case InputKind.dragOrder:
        final items = widget.item.pool ?? const <Option>[];
        _order ??= items.map((o) => o.id).toList();
        return Column(
          children: [
            for (final id in _order!)
              ListTile(
                dense: true,
                title: Text(
                  items
                          .firstWhere(
                            (o) => o.id == id,
                            orElse: () => Option(id: id, text: id),
                          )
                          .text ??
                      id,
                ),
              ),
            LammaButton(
              label: l10n.confirmAnswer,
              icon: const Icon(LammaIcons.check),
              size: LammaButtonSize.md,
              onPressed: answered ? null : () => _commit(OrderAnswer(_order!)),
            ),
          ],
        );
      case InputKind.dragBucket:
        return LammaButton(
          label: l10n.confirmAnswer,
          icon: const Icon(LammaIcons.check),
          size: LammaButtonSize.md,
          onPressed: answered ? null : () => _commit(BucketsAnswer(_buckets)),
        );
      case InputKind.mcq:
      case InputKind.typed:
      case InputKind.handwriting:
      case InputKind.voice:
        return TextField(
          controller: _text,
          autofocus: !_drafting,
          enabled: !answered,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.send,
          style: LammaType.titleLg.copyWith(color: c.textPrimary),
          decoration: InputDecoration(
            hintText: _typesChoice ? l10n.typeChoiceHint : widget.hint ?? '…',
            suffixIcon: _drafting
                ? null
                : IconButton(
                    icon: const Icon(LammaIcons.send),
                    onPressed: answered ? null : _sendText,
                  ),
          ),
          onChanged: _drafting ? _draftText : _pendingText,
          onSubmitted: (_) => _drafting ? widget.onSubmitDraft?.call() : _sendText(),
        );
      default:
        return InputComingSoon(label: input.kind.wire);
    }
  }

  void _draftText(String value) {
    final t = value.trim();
    widget.onDraft?.call(t.isEmpty ? null : _payloadOf(t));
  }

  void _pendingText(String value) {
    final t = value.trim();
    widget.onPending?.call(t.isEmpty ? null : _payloadOf(t));
  }

  void _sendText() {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    widget.onAnswer(_payloadOf(t));
  }

  /// What [text] sends. The keys of a live match stay on the server, so a typed choice is
  /// only turned into the choice it names; text that names none goes as it is and is wrong.
  AnswerPayload _payloadOf(String text) {
    final id = _typesChoice ? _choices.match(text, words: true) : null;
    return id == null ? TextAnswer(text) : OptionAnswer(id);
  }
}
