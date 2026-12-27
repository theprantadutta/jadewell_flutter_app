import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/repositories/asset_catalogue_repository.dart';
import 'package:jadewell_flutter_app/engine/engine.dart';

/// The warm-up boards (index.json `starter`): Seedling first, then Sprout.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the warm-up is Seedling then Sprout, outside the chapters', () async {
    final c = await AssetCatalogueRepository().load();
    expect(c.starter!.layoutIds, ['seedling', 'sprout']);
    expect(c.starterLayout!.id, 'seedling');
    expect(c.isStarter('seedling') && c.isStarter('sprout'), isTrue);
    expect(c.chapterLayouts.any((l) => c.isStarter(l.id)), isFalse);
    expect(c.layout('seedling').tileCount, 16);
  });

  test('starterAfter walks the warm-up, then stops', () async {
    final c = await AssetCatalogueRepository().load();
    expect(c.starterAfter('seedling')!.id, 'sprout');
    expect(c.starterAfter('sprout'), isNull);
    expect(c.starterAfter('pyramid'), isNull);
  });

  test('currentStarter is the first uncleared warm-up board, else the last', () async {
    final c = await AssetCatalogueRepository().load();
    expect(c.currentStarter((_) => false)!.id, 'seedling');
    expect(c.currentStarter((id) => id == 'seedling')!.id, 'sprout');
    expect(c.currentStarter((_) => true)!.id, 'sprout');
  });

  test('Seedling is flat and every tile is free from the start', () {
    final layout = Layout.parse(File('assets/layouts/seedling.json').readAsStringSync());
    expect(layout.length, 16);
    final all = TileSet.full(layout.length);
    expect(layout.freeTiles(all).length, 16);
    // Any deal is playable to the end.
    final g = GameState.newGame(layout, 7);
    expect(g.freeTiles.length, 16);
  });
}
