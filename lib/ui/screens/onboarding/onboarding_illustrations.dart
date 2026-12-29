import 'package:flutter/widgets.dart';

import '../../board/tile/tile_face_spec.dart';
import '../../board/tile/tile_widget.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/widgets.dart';

// Faces used in the lessons (indices into tile-faces.json).
const _east = 27, _south = 28, _red = 31, _green = 32, _plum = 34;

/// A lesson tile, about 74 wide.
class _LessonTile extends StatelessWidget {
  const _LessonTile(this.face, {this.turns = 0, this.blocked = false});

  final TileFaceSpec face;
  final double turns;
  final bool blocked;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: turns,
    child: TileWidget(
      face: face,
      scale: 74 / TileWidget.footprintFor(1, TileFaceSize.medium).width,
      state: blocked ? TileVisualState.blocked : TileVisualState.playable,
      reduceMotion: true,
    ),
  );
}

/// Lesson 1: two tiles with the same face, leaning together.
class MatchIllustration extends StatelessWidget {
  const MatchIllustration({super.key, required this.faces});

  final List<TileFaceSpec> faces;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _LessonTile(faces[_red], turns: -0.14),
      const SizedBox(width: 10),
      _LessonTile(faces[_red], turns: 0.14),
    ],
  );
}

/// Lesson 2: a row of three; the middle one is blocked on both sides
/// (faded and crossed, so it doesn't rest on colour alone).
class FreeRuleIllustration extends StatelessWidget {
  const FreeRuleIllustration({super.key, required this.faces});

  final List<TileFaceSpec> faces;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    Widget tile(int face, {bool isBlocked = false}) => SizedBox(
      width: 84,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _LessonTile(faces[face], blocked: isBlocked),
          const SizedBox(height: 14),
          JwIcon(isBlocked ? JwIcons.x : JwIcons.check, size: 18, color: jw.textPrimary),
        ],
      ),
    );
    return Row(mainAxisSize: MainAxisSize.min, children: [tile(_east), tile(_green, isBlocked: true), tile(_south)]);
  }
}

/// Lesson 3: the last tile between two blossoms.
class SolvableIllustration extends StatelessWidget {
  const SolvableIllustration({super.key, required this.faces});

  final List<TileFaceSpec> faces;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const KoiBloom(),
      const SizedBox(width: 10),
      _LessonTile(faces[_plum], turns: -0.12),
      const SizedBox(width: 10),
      const KoiBloom(),
    ],
  );
}
