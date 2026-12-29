import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../platform/analytics/analytics_service.dart';
import '../../../platform/audio/audio_service.dart';
import '../../../state/entitlement_providers.dart' show purchaseServiceProvider;
import '../../../state/platform_providers.dart';
import '../../../state/plus_trial.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/jw_tablet_scale.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/widgets.dart';
import '../legal/legal_screen.dart';
import '../settings/screen_chrome.dart';
import 'store_controller.dart';

/// Remove ads & Plus: two one-time purchases.
///
/// Leads with the outcome and keeps the choice simple and honest: one calm
/// headline, then exactly two selectable offers (Plus pre-selected, "Best
/// value"), each saying what it includes, with the store's own localized
/// price. One full-width button at the bottom follows the choice and repeats
/// its price; "Not now" and back close it. "One-time purchase. No
/// subscription, nothing renews.", Restore purchase, and the Terms, Privacy
/// and Refund links are always there. No countdowns, no invented reviews, no
/// made-up "was" prices.
///
/// With no billing or neither product in the store yet, a calm "Not
/// available yet" note replaces the choice. Owning Remove ads turns Plus into
/// an upgrade at its full store price; owning Plus shows a thank-you.
class StoreScreen extends ConsumerStatefulWidget {
  const StoreScreen({super.key, this.source = 'direct'});

  /// Where the player came from (`iap_view` / `iap_dismiss` `source`):
  /// `settings`, `cleared`, `reward_sheet`, … `direct` when unknown.
  final String source;

  @override
  ConsumerState<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends ConsumerState<StoreScreen> {
  /// Bumped on a fresh purchase: replays the hero's celebration bounce.
  int _celebrations = 0;

  /// The card the player picked; null = the default (Plus when offered).
  String? _picked;

  late final AnalyticsService _analytics;
  bool _viewLogged = false;
  bool _boughtHere = false;
  StoreState? _last;

  @override
  void initState() {
    super.initState();
    _analytics = ref.read(analyticsProvider);
    _maybeLogView(ref.read(storeControllerProvider));
  }

  @override
  void dispose() {
    // `iap_dismiss`: left without buying (×, Not now, system back).
    final last = _last;
    if (!_boughtHere && last != null && last.view != StoreView.thanks) {
      if (!_viewLogged) _logView(last);
      unawaited(
        _analytics.log(AnalyticsEvents.iapDismiss, {
          'source': widget.source,
          'selected': _selectedOf(last) == null ? 'none' : ProductIds.stripPrefix(_selectedOf(last)!),
        }),
      );
    }
    super.dispose();
  }

  /// `iap_view` once the store has answered (`state` ready / unavailable /
  /// owned), so the funnel shows what the player could actually buy.
  void _maybeLogView(StoreState s) {
    if (_viewLogged || s.view == StoreView.loading) return;
    _logView(s);
  }

  void _logView(StoreState s) {
    _viewLogged = true;
    unawaited(_analytics.log(AnalyticsEvents.iapView, {'source': widget.source, 'state': s.analyticsState}));
  }

  String? _selectedOf(StoreState s) {
    if (s.offers.isEmpty) return null;
    if (_picked != null && s.offer(_picked!) != null) return _picked;
    return (s.offer(ProductIds.plus) ?? s.offers.first).id;
  }

  void _celebrate(String productId) {
    _boughtHere = true;
    ref.read(hapticsProvider).success();
    ref.read(audioProvider).play(Sfx.unlock);
    setState(() => _celebrations++);
    final l = AppLocalizations.of(context);
    showJwToast(context, productId == ProductIds.plus ? l.storeThanksPlus : l.storeThanks, icon: JwIcons.check);
  }

  Future<void> _restore() async {
    final l = AppLocalizations.of(context);
    final outcome = await ref.read(storeControllerProvider.notifier).restore();
    if (!mounted) return;
    showJwToast(context, switch (outcome) {
      RestoreOutcome.restored => l.storeRestored,
      RestoreOutcome.nothingToRestore => l.storeNothingToRestore,
      RestoreOutcome.unavailable => l.storeRestoreUnavailable,
      RestoreOutcome.failed => l.storeFailed,
    });
  }

  void _close() => JwPage.defaultBack(context);

  bool _trialBusy = false;

  /// "Try Plus free for 3 days" (docs/IAP.md, "Plus trial"). On iOS this opens the
  /// App Store sheet for the free trial product first.
  Future<void> _startTrial() async {
    if (_trialBusy) return;
    setState(() => _trialBusy = true);
    final result = await ref.read(plusTrialProvider.notifier).start();
    if (!mounted) return;
    setState(() => _trialBusy = false);
    if (result != PlusTrialStartResult.started) return;
    _boughtHere = true; // not a dismissal
    ref.read(hapticsProvider).success();
    ref.read(audioProvider).play(Sfx.unlock);
    showJwToast(context, AppLocalizations.of(context).plusTrialStarted, icon: JwIcons.check);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final store = ref.watch(storeControllerProvider);
    _last = store;
    final haptic = ref.watch(hapticsProvider).selection;

    ref.listen<StoreState>(storeControllerProvider, (prev, next) {
      _maybeLogView(next);
      final id = next.purchasedId;
      if (id == null || next.restoredOnly || prev == null) return;
      final wasInFlight = prev.purchasingId == id || prev.verifyingId == id || (prev.offer(id)?.pending ?? false);
      if (wasInFlight) _celebrate(id);
    });

    final selected = _selectedOf(store);
    final trial = ref.watch(plusTrialProvider);
    final trialActive = ref.watch(plusTrialActiveProvider);
    final offersPlus = store.offer(ProductIds.plus) != null;
    final canTrial =
        offersPlus &&
        ref
            .read(plusTrialProvider.notifier)
            .canStart(ownsPlus: store.ownsPlus, storeHasTrial: ref.read(purchaseServiceProvider).plusTrialAvailable);
    final thanks = store.view == StoreView.thanks;

    return JwPage(
      // Plus only names the page while it is there to buy or owned.
      title: store.ownsPlus || store.view == StoreView.loading || store.offer(ProductIds.plus) != null
          ? l.storePlusName
          : l.storeRemoveAdsName,
      backKey: const ValueKey('store-close'),
      onBack: _close,
      onHaptic: haptic,
      decor: PondDecor.pageTop,
      bottom: Padding(
        padding: EdgeInsets.fromLTRB(22, 8, 22, 8 + MediaQuery.paddingOf(context).bottom),
        child: _BottomBar(
          store: store,
          selected: selected,
          onHaptic: haptic,
          onBuy: (id) => unawaited(ref.read(storeControllerProvider.notifier).buy(id)),
          onClose: _close,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) => JwScrollFade(
          bottom: 24,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The koi give way to the offers on short screens.
                Center(
                  child: KoiScene(
                    width: thanks && JwTabletScale.isTablet(context)
                        ? 465
                        : (box.maxHeight * (JwTabletScale.isTablet(context) ? 0.35 : 0.4)).clamp(130.0, 342.0),
                  ),
                ),
                thanks
                    ? _Thanks(plus: store.ownsPlus, celebrations: _celebrations)
                    : JwPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                              header: true,
                              child: JwTabletScale.isTablet(context)
                                  // One line on a tablet, so the links below stay in view.
                                  ? FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(l.storeTitle, maxLines: 1, style: context.jw.text.h1),
                                    )
                                  : Text(l.storeTitle, textAlign: TextAlign.center, style: context.jw.text.h1),
                            ),
                            const SizedBox(height: 10),
                            JwNote(l.storeSubtitle),
                            if (store.view == StoreView.notAvailable) ...[
                              const SizedBox(height: 18),
                              _Notice(
                                title: l.storeNotAvailableTitle,
                                body: l.storeNotAvailableBody,
                                icon: JwIcons.info,
                              ),
                            ],
                          ],
                        ),
                      ),
                if (store.view == StoreView.choose)
                  for (final offer in store.offers) ...[
                    const SizedBox(height: 10),
                    _Offer(
                      offer: offer,
                      selected: offer.id == selected,
                      onHaptic: haptic,
                      onTap: store.busy ? null : () => setState(() => _picked = offer.id),
                    ),
                  ],
                // The free trial: a quiet choice under the two offers.
                if (trialActive && !store.ownsPlus) ...[
                  const SizedBox(height: 10),
                  _Notice(
                    title: l.plusTrialActiveTitle,
                    body: l.plusTrialActiveBody(trial.daysLeft(DateTime.now().toUtc())),
                    icon: JwIcons.sparkle,
                  ),
                ] else if (canTrial && store.view == StoreView.choose) ...[
                  const SizedBox(height: 14),
                  JwButton.secondary(
                    key: const ValueKey('store-try-plus'),
                    label: l.plusTrialButton,
                    icon: JwIcons.sparkle,
                    expand: true,
                    onHaptic: haptic,
                    onPressed: store.busy || _trialBusy ? null : () => unawaited(_startTrial()),
                  ),
                  const SizedBox(height: 8),
                  JwNote(l.plusTrialNote),
                ],
                const SizedBox(height: 8),
                // Plus owned: nothing more to restore.
                if (!store.ownsPlus)
                  Center(
                    child: JwLink(
                      label: l.storeRestore,
                      onPressed: store.busy
                          ? null
                          : () {
                              haptic();
                              unawaited(_restore());
                            },
                    ),
                  ),
                LegalLinks(docs: const [LegalDoc.terms, LegalDoc.privacy, LegalDoc.refund], onHaptic: haptic),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the player owns, with one bloom of the blossom after buying.
///
/// Motion: the blossom opens first, driven by the purchase landing, and
/// settles past full size once (600 ms). Reduce motion: already open.
class _Thanks extends StatelessWidget {
  const _Thanks({required this.plus, required this.celebrations});

  final bool plus;
  final int celebrations;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final still = celebrations == 0 || JwReduceMotion.of(context);
    return JwPanel(
      child: Column(
        children: [
          TweenAnimationBuilder<double>(
            key: ValueKey(celebrations),
            tween: Tween(begin: still ? 1 : 0.6, end: 1),
            duration: JwMotion.slow,
            curve: JwMotion.springSoft,
            builder: (context, t, child) => Transform.scale(scale: t, child: child),
            child: const KoiBloom(),
          ),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text(
              plus ? l.storePlusOnTitle : l.storePurchasedTitle,
              textAlign: TextAlign.center,
              style: jw.text.brand,
            ),
          ),
          const SizedBox(height: 10),
          JwNote(plus ? l.storePlusOnSubtitle : l.storePurchasedSubtitle),
          const SizedBox(height: 14),
          _Included(l.storeIncludesNoAds),
          if (plus) _Included(l.storeIncludesPerks),
        ],
      ),
    );
  }
}

/// A ticked line of what a purchase includes.
class _Included extends StatelessWidget {
  const _Included(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: JwIcon(JwIcons.check, size: 16, color: jw.accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: jw.text.callout.copyWith(color: jw.textMuted)),
          ),
        ],
      ),
    );
  }
}

/// One product as a selectable panel: name, badge, price and what it
/// includes.
///
/// Motion: the ring fills first (180 ms) and the tick is drawn into it
/// (280 ms) as the button below takes the new price. Reduce motion: they
/// switch at once.
class _Offer extends StatelessWidget {
  const _Offer({required this.offer, required this.selected, required this.onTap, this.onHaptic});

  final StoreOffer offer;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final duration = JwReduceMotion.of(context) ? Duration.zero : JwMotion.quick;
    final name = offer.isPlus ? l.storePlusName : l.storeRemoveAdsName;
    final badge = offer.pending
        ? l.storePendingTitle
        : offer.upgrade
        ? l.storeUpgradeBadge
        : offer.isPlus
        ? l.storeBestValue
        : null;
    final includes = offer.isPlus
        ? [if (offer.upgrade) l.storeIncludesRemoveAds else l.storeIncludesNoAds, l.storeIncludesPerks]
        : [l.storeIncludesNoAds, l.storeIncludesVideos];

    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: [l.storeChooseSemantics(name, offer.product.price), ?badge, ...includes].join('. '),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: ValueKey('store-offer-${ProductIds.stripPrefix(offer.id)}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null || selected
            ? null
            : () {
                onHaptic?.call();
                onTap!();
              },
        child: DecoratedBox(
          decoration: jw.panelBox(),
          child: AnimatedContainer(
            duration: duration,
            curve: JwMotion.standard,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(JwRadius.xl),
              border: Border.all(color: selected ? jw.accent : JwBase.transparent, width: 2),
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    AnimatedContainer(
                      duration: duration,
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? jw.accent : JwBase.transparent,
                        border: Border.all(color: selected ? jw.accent : jw.textMuted, width: 2),
                      ),
                      child: Center(
                        child: JwDrawnCheck(on: selected, size: 13, color: jw.onAccent),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: jw.text.title),
                          if (badge != null) Text(badge, style: jw.text.callout.copyWith(color: jw.accent)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(offer.product.price, style: jw.text.numL.copyWith(fontSize: 20)),
                  ],
                ),
                const SizedBox(height: 4),
                for (final line in includes) _Included(line),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The bottom: the one primary action for the current state, the
/// no-renewal line and "Not now".
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.store,
    required this.selected,
    required this.onBuy,
    required this.onClose,
    this.onHaptic,
  });

  final StoreState store;
  final String? selected;
  final ValueChanged<String> onBuy;
  final VoidCallback onClose;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final notNow = JwButton.tertiary(
      key: const ValueKey('store-not-now'),
      label: l.storeNotNow,
      expand: true,
      small: true,
      onHaptic: onHaptic,
      onPressed: onClose,
    );
    Widget cta({required String label, bool busy = false, VoidCallback? onPressed, String? semanticLabel}) =>
        JwButton.primary(
          key: const ValueKey('store-cta'),
          label: label,
          expand: true,
          busy: busy,
          semanticLabel: semanticLabel,
          onHaptic: onHaptic,
          onPressed: onPressed,
        );
    Widget stack(Widget action, {String? error}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JwReveal(
          child: error == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      textAlign: TextAlign.center,
                      style: jw.text.callout.copyWith(color: jw.danger),
                    ),
                  ),
                ),
        ),
        action,
        const SizedBox(height: 8),
        Text(
          l.storeFootnote,
          textAlign: TextAlign.center,
          style: jw.text.caption.copyWith(color: jw.textMuted),
        ),
        notNow,
      ],
    );

    switch (store.view) {
      case StoreView.thanks:
        return JwButton.primary(label: l.storeDone, expand: true, onHaptic: onHaptic, onPressed: onClose);
      case StoreView.notAvailable:
        return notNow;
      case StoreView.loading:
        return stack(cta(label: l.storeLoadingPrice, busy: true));
      case StoreView.choose:
        break;
    }

    final id = selected!;
    final offer = store.offer(id)!;
    final label = offer.isPlus ? l.storeGetPlus : l.storeBuy;
    final price = offer.product.price;
    if (store.verifyingId == id) return stack(cta(label: l.storeVerifying, busy: true));
    if (store.purchasingId == id) return stack(cta(label: label, busy: true));
    if (offer.pending) {
      return stack(_Notice(title: l.storePendingTitle, body: l.storePendingBody, icon: JwIcons.clock));
    }
    final error = store.errorProductId == id && store.purchasingId == null && store.verifyingId == null;
    final action = error ? l.storeRetry : label;
    return stack(
      cta(
        label: '$action · $price',
        semanticLabel: '$action, $price',
        // Another product's sheet is up: wait for it.
        onPressed: store.busy ? null : () => onBuy(id),
      ),
      error: error ? l.storeErrorBody : null,
    );
  }
}

/// A quiet note: "Not available yet", "Payment pending".
class _Notice extends StatelessWidget {
  const _Notice({required this.title, required this.body, required this.icon});

  final String title;
  final String body;
  final String icon;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: JwListGroup(
      children: [JwListRow(icon: icon, title: title, subtitle: body)],
    ),
  );
}
