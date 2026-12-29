import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../golden_helpers.dart';

/// The Koi Garden parts one by one, in both themes.
void main() {
  setUpAll(loadJwFonts);

  final cases = <String, (Widget, double)>{
    'buttons': (
      Column(
        children: [
          JwButton.primary(label: 'Play daily', expand: true, onPressed: () {}),
          const SizedBox(height: 12),
          const JwButton.primary(label: 'Disabled', expand: true),
          const SizedBox(height: 12),
          JwButton.primary(label: 'Delete', danger: true, expand: true, onPressed: () {}),
          const SizedBox(height: 12),
          JwButton.secondary(label: 'Try again', icon: JwIcons.replay, expand: true, onPressed: () {}),
          JwButton.tertiary(label: 'Not now', onPressed: () {}),
        ],
      ),
      380,
    ),
    'koi_scene': (const Center(child: KoiScene(width: 342)), 250),
    'koi_bloom': (const Center(child: KoiBloom(size: 132)), 170),
    'dialog': (
      JwDialog(
        title: 'Leave this board?',
        body: 'Your place is saved.',
        actions: [
          JwButton.primary(label: 'Keep playing', expand: true, onPressed: () {}),
          JwButton.tertiary(label: 'Leave', expand: true, onPressed: () {}),
        ],
      ),
      400,
    ),
    'list_group': (
      JwListGroup(
        children: [
          JwListRow(
            icon: JwIcons.music,
            title: 'Music',
            trailing: JwToggle(value: true, semanticLabel: 'Music', onChanged: (_) {}),
          ),
          const JwListRow(icon: JwIcons.tile, title: 'Tile face size', value: 'Medium', chevron: true),
          const JwListRow(icon: JwIcons.trash, title: 'Reset progress', destructive: true),
        ],
      ),
      220,
    ),
  };

  for (final MapEntry(key: name, value: (widget, height)) in cases.entries) {
    for (final b in Brightness.values) {
      testWidgets('$name ${b.name}', (tester) async {
        await expectGolden(
          tester,
          goldenFrame(brightness: b, child: widget),
          'goldens/${name}_${b.name}.png',
          surface: Size(420, height),
        );
      });
    }
  }
}
