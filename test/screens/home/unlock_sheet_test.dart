import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/catalogue.dart';
import 'package:jadewell_flutter_app/data/repositories/asset_catalogue_repository.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/entitlement_providers.dart' show plusPriceProvider;
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/ui/screens/home/unlock_sheet.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../meta_checks.dart';
import 'screen_harness.dart';

late Catalogue _catalogue;

/// The "Unlock … now?" sheet (video and Plus variants, with the Get Plus
/// link) in every locale, size, text scale and theme.
void main() {
  setUpAll(() async {
    await loadJwFonts();
    _catalogue = await AssetCatalogueRepository().load();
  });

  for (final c in overflowCases()) {
    testWidgets('unlock sheet · ${c.tag}: no overflow', (tester) async {
      applyCase(tester, c);
      final l = caseL10n(c);
      for (final plus in const [false, true]) {
        await resetApp(tester);
        await pumpScreen(
          tester,
          initial: '/home',
          size: c.size,
          screens: {
            '/home': (_) => Scaffold(
              body: Consumer(
                builder: (context, ref, _) => Center(
                  child: TextButton(
                    onPressed: () => showUnlockLayoutSheet(context, ref, _catalogue.layout('butterfly')),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          },
          overrides: [
            catalogueRepositoryProvider.overrideWithValue(FakeCatalogueRepository(_catalogue)),
            progressRepositoryProvider.overrideWithValue(MemoryProgressRepository()),
            analyticsProvider.overrideWithValue(RecordingAnalytics()),
            adServiceProvider.overrideWithValue(InstantAdService(plus: plus)),
            plusPriceProvider.overrideWithValue(r'R$ 19,90'),
          ],
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text(l.unlockSheetTitle(l.layoutNameButterfly)), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
