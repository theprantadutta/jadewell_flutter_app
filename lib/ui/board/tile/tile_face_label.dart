import 'package:flutter/widgets.dart';

import '../../l10n/generated/app_localizations.dart';
import 'tile_face_spec.dart';

/// Screen-reader name of a face ("3 of Bamboo", "East Wind"), with ", blocked"
/// when [blocked]. Faces follow the engine's id order (suits 0–26, winds
/// E S W N, dragons R G W, flowers, seasons). Without [AppLocalizations]
/// in the tree (isolated widget tests) the English name from the face data
/// is used.
String tileFaceSemantics(BuildContext context, TileFaceSpec face, {required bool blocked}) {
  final l = Localizations.of<AppLocalizations>(context, AppLocalizations);
  if (l == null) return blocked ? '${face.name}, blocked' : face.name;
  final name = tileFaceName(l, face);
  return blocked ? l.tileBlockedSemantics(name) : name;
}

/// Localized name of [face].
String tileFaceName(AppLocalizations l, TileFaceSpec face) {
  final rank = face.rank;
  return switch (face.kind) {
    TileKind.circles when rank != null => l.tileFaceCircles(rank),
    TileKind.bamboo when rank != null => l.tileFaceBamboo(rank),
    TileKind.characters when rank != null => l.tileFaceCharacters(rank),
    _ => switch (face.id) {
        27 => l.tileFaceEastWind,
        28 => l.tileFaceSouthWind,
        29 => l.tileFaceWestWind,
        30 => l.tileFaceNorthWind,
        31 => l.tileFaceRedDragon,
        32 => l.tileFaceGreenDragon,
        33 => l.tileFaceWhiteDragon,
        34 => l.tileFacePlum,
        35 => l.tileFaceOrchid,
        36 => l.tileFaceChrysanthemum,
        37 => l.tileFaceBambooFlower,
        38 => l.tileFaceSpring,
        39 => l.tileFaceSummer,
        40 => l.tileFaceAutumn,
        41 => l.tileFaceWinter,
        _ => face.name,
      },
  };
}
