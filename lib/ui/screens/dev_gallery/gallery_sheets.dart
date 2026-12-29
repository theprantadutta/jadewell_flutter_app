import 'package:flutter/widgets.dart';

import '../../board/tile/tile_face_spec.dart';
import '../../board/tile/tile_widget.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/widgets.dart';

/// Section heading in eyebrow style.
class GalleryEyebrow extends StatelessWidget {
  const GalleryEyebrow(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 12),
    child: Text(text.toUpperCase(), style: context.jw.text.eyebrow),
  );
}

/// A small fallback silhouette (used when no layout asset is available).
final List<SilhouetteTile> kDemoSilhouette = [
  for (var x = 0; x < 20; x += 2) ...[SilhouetteTile(x, 0, 0), SilhouetteTile(x, 14, 0)],
  for (var y = 2; y < 14; y += 2) ...[SilhouetteTile(0, y, 0), SilhouetteTile(18, y, 0)],
  for (var x = 4; x < 16; x += 2) ...[SilhouetteTile(x, 4, 0), SilhouetteTile(x, 10, 0)],
  for (var y = 6; y < 10; y += 2) ...[SilhouetteTile(4, y, 0), SilhouetteTile(14, y, 0)],
  for (var x = 6; x < 14; x += 2) SilhouetteTile(x, 7, 1),
];

/// Every shared component in one column. Stateful so the controls work in
/// the gallery; goldens render it as is.
class GalleryComponentsSheet extends StatefulWidget {
  const GalleryComponentsSheet({super.key, this.silhouette, this.onHaptic});

  final List<SilhouetteTile>? silhouette;
  final VoidCallback? onHaptic;

  @override
  State<GalleryComponentsSheet> createState() => _GalleryComponentsSheetState();
}

class _GalleryComponentsSheetState extends State<GalleryComponentsSheet> {
  bool _on = true;
  bool _off = false;
  String _theme = 'system';

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final h = widget.onHaptic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: KoiScene(width: 300)),
        const GalleryEyebrow('Buttons'),
        JwButton.primary(label: 'Primary', expand: true, onPressed: () {}, onHaptic: h),
        const SizedBox(height: 10),
        const JwButton.primary(label: 'Busy', expand: true, busy: true),
        const SizedBox(height: 10),
        JwButton.primary(label: 'Delete', expand: true, danger: true, onPressed: () {}, onHaptic: h),
        const SizedBox(height: 10),
        JwButton.secondary(label: 'Secondary', icon: JwIcons.replay, expand: true, onPressed: () {}, onHaptic: h),
        JwButton.tertiary(label: 'Tertiary', onPressed: () {}, onHaptic: h),
        Row(
          children: [
            JwButton.primary(label: 'Small', small: true, onPressed: () {}, onHaptic: h),
            const SizedBox(width: 10),
            JwButton.secondary(label: 'Small', small: true, onPressed: () {}, onHaptic: h),
            JwIconButton(icon: JwIcons.back, semanticLabel: 'Back', onPressed: () {}, onHaptic: h),
            JwIconButton(icon: JwIcons.gear, semanticLabel: 'Settings', onPressed: () {}, onHaptic: h),
          ],
        ),
        const GalleryEyebrow('Metrics · progress'),
        const JwMetrics(
          items: [
            (value: '26', label: 'Played', child: null),
            (value: '18', label: 'Cleared', child: null),
            (value: '1,944', label: 'Matched', child: null),
          ],
        ),
        const SizedBox(height: 14),
        const JwProgressTrack(value: 0.62, semanticLabel: 'Chapter progress'),
        const SizedBox(height: 10),
        const JwSegmentedProgress(segments: 4, filled: 3, semanticLabel: 'Daily streak'),
        const GalleryEyebrow('Toggles · segmented'),
        Row(
          children: [
            JwToggle(value: _on, onChanged: (v) => setState(() => _on = v), onHaptic: h, semanticLabel: 'Sound'),
            const SizedBox(width: 18),
            JwToggle(value: _off, onChanged: (v) => setState(() => _off = v), onHaptic: h, semanticLabel: 'Example'),
          ],
        ),
        const SizedBox(height: 10),
        JwSegmented<String>(
          segments: const {'light': 'Light', 'dark': 'Dark', 'system': 'System'},
          selected: _theme,
          onChanged: (v) => setState(() => _theme = v),
          onHaptic: h,
        ),
        const GalleryEyebrow('Panel · silhouette · stars'),
        JwPanel(
          child: Column(
            children: [
              const JwTag('Daily puzzle'),
              const SizedBox(height: 12),
              SizedBox(height: 96, child: JwSilhouette(tiles: widget.silhouette ?? kDemoSilhouette)),
              const SizedBox(height: 10),
              Text('Lotus', style: jw.text.display),
              const StarRow(earned: 2, size: 18),
            ],
          ),
        ),
        const GalleryEyebrow('List group'),
        JwListGroup(
          children: [
            JwListRow(
              icon: JwIcons.sound,
              title: 'Sound',
              trailing: JwToggle(
                value: _on,
                onChanged: (v) => setState(() => _on = v),
                onHaptic: h,
                semanticLabel: 'Sound',
              ),
            ),
            JwListRow(icon: JwIcons.tile, title: 'Tile size', value: 'Large', chevron: true, onTap: () {}, onHaptic: h),
            JwListRow(
              icon: JwIcons.clock,
              title: 'Daily reminder',
              subtitle: 'A nudge when the new board is ready',
              chevron: true,
              onTap: () {},
            ),
            JwListRow(icon: JwIcons.trash, title: 'Reset progress', destructive: true, onTap: () {}, onHaptic: h),
          ],
        ),
        const GalleryEyebrow('Dialog'),
        JwDialog(
          title: 'Shuffle the board?',
          body: 'The remaining tiles move to new places.',
          actions: [
            JwButton.primary(label: 'Shuffle', expand: true, onPressed: () {}, onHaptic: h),
            JwButton.tertiary(label: 'Cancel', expand: true, onPressed: () {}, onHaptic: h),
          ],
        ),
        const GalleryEyebrow('Toast · avatars · fills'),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: JwToast(message: 'This pair is ready', icon: JwIcons.hint),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            const JwAvatar(name: 'Mei'),
            for (final f in JwFill.all) JwDisc(icon: JwIcons.star, fill: f),
          ],
        ),
      ],
    );
  }
}

/// One tile per visual state: playable, blocked, selected, hinted, blocker,
/// face-down.
class GalleryTileRow extends StatelessWidget {
  const GalleryTileRow({super.key, required this.face, this.scale = 1.6});

  final TileFaceSpec face;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return Wrap(
      spacing: 14,
      runSpacing: 10,
      children: [
        for (final s in TileVisualState.values)
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 12 * scale, bottom: 8 * scale),
                child: TileWidget(face: face, state: s, scale: scale, reduceMotion: true),
              ),
              Text(s.name, style: jw.text.caption),
            ],
          ),
      ],
    );
  }
}

/// All 42 faces as playable tiles, at 2.5× and at real size.
class GalleryTileFacesSheet extends StatelessWidget {
  const GalleryTileFacesSheet({super.key, required this.faces, this.bigScale = 2.0});

  final List<TileFaceSpec> faces;
  final double bigScale;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    const rows = <String, List<int>>{
      'Circles': [0, 9],
      'Bamboo': [9, 18],
      'Characters': [18, 27],
      'Winds': [27, 31],
      'Dragons': [31, 34],
      'Flowers': [34, 38],
      'Seasons': [38, 42],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in rows.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 6),
            child: Text(r.key, style: jw.text.h3.copyWith(fontSize: 16)),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 14,
            children: [
              for (var i = r.value[0]; i < r.value[1]; i++)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 10),
                  child: TileWidget(face: faces[i], scale: bigScale),
                ),
            ],
          ),
          Wrap(
            spacing: 2,
            children: [
              for (var i = r.value[0]; i < r.value[1]; i++)
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 6),
                  child: TileWidget(face: faces[i]),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Every face in every [TileVisualState] (one row per state), plus a
/// playable/blocked pair at the S/M/L face sizes.
class GalleryTileStatesSheet extends StatelessWidget {
  const GalleryTileStatesSheet({super.key, required this.faces, this.faceIds, this.scale = 1});

  final List<TileFaceSpec> faces;

  /// Restrict to these faces (all 42 when null).
  final List<int>? faceIds;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final ids = faceIds ?? [for (var i = 0; i < faces.length; i++) i];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in TileVisualState.values) ...[
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 4),
            child: Text(s.name, style: jw.text.callout.copyWith(color: jw.textMuted)),
          ),
          Wrap(
            spacing: 4 * scale,
            runSpacing: 12 * scale,
            children: [
              for (final i in ids)
                Padding(
                  padding: EdgeInsets.only(top: 8 * scale, bottom: 6 * scale),
                  child: TileWidget(face: faces[i], state: s, scale: scale, reduceMotion: true),
                ),
            ],
          ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 4),
          child: Text('face size S · M · L', style: jw.text.callout.copyWith(color: jw.textMuted)),
        ),
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            for (final size in TileFaceSize.values) ...[
              TileWidget(face: faces[4], faceSize: size, scale: scale),
              TileWidget(face: faces[4], faceSize: size, scale: scale, state: TileVisualState.blocked),
            ],
          ],
        ),
      ],
    );
  }
}
