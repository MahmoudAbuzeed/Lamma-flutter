import 'package:flutter/material.dart';

import '../../quiz/domain/quiz_enums.dart';
import '../engine/play_session_state.dart';
import 'classic_list.dart';
import 'clickable_pool.dart';
import 'grid_board.dart';
import 'map_board.dart';
import 'order_up_list.dart';
import 'paged_renderer.dart';
import 'picture_box_grid.dart';
import 'picture_click_board.dart';
import 'pin_board.dart';
import 'sortable_buckets.dart';

export 'classic_list.dart';
export 'clickable_pool.dart';
export 'grid_board.dart';
export 'map_board.dart';
export 'order_up_list.dart';
export 'paged_renderer.dart';
export 'picture_box_grid.dart';
export 'picture_click_board.dart';
export 'pin_board.dart';
export 'sortable_buckets.dart';

/// Picks the renderer for a format; [paged] turns a CLASSIC quiz of questions, or a
/// PICTURE_BOX of choices, into pages.
class FormatRenderer extends StatelessWidget {
  const FormatRenderer({
    required this.format,
    required this.args,
    super.key,
    this.paged = false,
    this.pins = false,
  });

  final QuizFormat format;
  final PlayArgs args;
  final bool paged;

  /// Every question is a photo to pin on the globe.
  final bool pins;

  @override
  Widget build(BuildContext context) => switch (format) {
    QuizFormat.classic || QuizFormat.pictureBox when paged => PagedRenderer(args: args),
    QuizFormat.classic => ClassicList(args: args),
    QuizFormat.multipleChoice || QuizFormat.slideshow => PagedRenderer(args: args),
    QuizFormat.clickable => ClickablePool(args: args),
    QuizFormat.pictureClick => PictureClickBoard(args: args),
    QuizFormat.map when pins => PinBoard(args: args),
    QuizFormat.map => MapBoard(args: args),
    QuizFormat.grid => GridBoard(args: args),
    QuizFormat.orderUp => OrderUpList(args: args),
    QuizFormat.sortable => SortableBuckets(args: args),
    QuizFormat.pictureBox => PictureBoxGrid(args: args),
    QuizFormat.unknown => const SizedBox.shrink(),
  };
}
