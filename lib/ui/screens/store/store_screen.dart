import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../platform/analytics/analytics_service.dart';
import '../../../platform/audio/audio_service.dart';
import '../../../state/entitlement_providers.dart' show purchaseServiceProvider;
import '../../../state/platform_providers.dart';
import '../../../state/plus_trial.dart';
import '../../components/components.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/clay.dart';
import '../../theme/jw_background.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/widgets.dart';
import '../legal/legal_screen.dart';
import '../settings/screen_chrome.dart';
import 'store_controller.dart';

/// Remove ads & Plus (screen 16): two one-time purchases.
///
/// Built to lead with value and keep the choice simple and honest: a calm
/// payoff headline and three short benefits, then exactly two selectable
/// cards (Plus pre-selected, "Best value"), each saying what it includes,
/// with the store's own localized price. One high-contrast CTA at the
/// bottom follows the selection; "Not now" and the × close it. "One-time
/// purchase. No subscription, nothing renews.", Restore purchase, and the
/// Terms, Privacy and Refund links are always on screen. No countdowns, no
/// fake social proof, no pre-checked extras.
///
/// With no billing or neither product in the store yet, a calm "Not
/// available yet" card replaces the choice. Owning Remove ads turns the
/// Plus card into an upgrade; owning Plus shows a thank-you.
class StoreScreen extends ConsumerStatefulWidget {
  const StoreScreen({super.key, this.source = 'direct'});

  /// Where the player came from (`iap_view` / `iap_dismiss` `source`):
  /// `settings`, `cleared`, `reward_sheet`, … `direct` when unknown.
  final String source;

  /// Screen 16 blobs: yellow and pink below the hero.
  static const blobs = [
    PopBlob(JwFill.yellow, Offset(0.0, 0.7), 0.11),
    PopBlob(JwFill.pink, Offset(1.0, 0.76), 0.1),
  ];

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
      unawaited(_analytics.log(AnalyticsEvents.iapDismiss, {
        'source': widget.source,
        'selected': _selectedOf(last) == null ? 'none' : ProductIds.stripPrefix(_selectedOf(last)!),
      }));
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
    showJwToast(context, productId == ProductIds.plus ? l.storeThanksPlus : l.storeThanks, beadColor: context.jw.jade);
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
    setState(() => _celebrations++);
    showJwToast(context, AppLocalizations.of(context).plusTrialStarted, beadColor: context.jw.jade);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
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
    final canTrial = offersPlus &&
        ref.read(plusTrialProvider.notifier).canStart(
              ownsPlus: store.ownsPlus,
              storeHasTrial: ref.read(purchaseServiceProvider).plusTrialAvailable,
            );
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final top = MediaQuery.viewPaddingOf(context).top;

    final (title, subtitle) = switch (store.view) {
      StoreView.thanks when store.ownsPlus => (l.storePlusOnTitle, l.storePlusOnSubtitle),
      StoreView.thanks => (l.storePurchasedTitle, l.storePurchasedSubtitle),
      _ => (l.storeTitle, l.storeSubtitle),
    };

    final body = <Widget>[
      _Hero(
        top: top,
        title: title,
        subtitle: subtitle,
        celebrations: _celebrations,
        onClose: _close,
        onRestore: store.ownsPlus ? null : _restore,
        restoreEnabled: !store.busy,
        onHaptic: haptic,
      ),
      const SizedBox(height: 16),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: switch (store.view) {
          StoreView.thanks => _ThanksList(plus: store.ownsPlus),
          _ => const _Benefits(),
        },
      ),
      const SizedBox(height: 14),
      if (store.view == StoreView.choose)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, offer) in store.offers.indexed) ...[
                if (i > 0) const SizedBox(height: 12),
                _OfferCard(
                  offer: offer,
                  selected: offer.id == selected,
                  onHaptic: haptic,
                  onTap: store.busy ? null : () => setState(() => _picked = offer.id),
                ),
              ],
              if (trialActive && !store.ownsPlus) ...[
                const SizedBox(height: 14),
                _NoticeCard(
                  title: l.plusTrialActiveTitle,
                  body: l.plusTrialActiveBody(trial.daysLeft(DateTime.now().toUtc())),
                  icon: JwIcons.sparkle,
                  fill: JwFill.purple,
                ),
              ] else if (canTrial) ...[
                const SizedBox(height: 14),
                JwButton.secondary(
                  key: const ValueKey('store-try-plus'),
                  label: l.plusTrialButton,
                  icon: JwIcons.sparkle,
                  expand: true,
                  onHaptic: haptic,
                  onPressed: store.busy || _trialBusy ? null : () => unawaited(_startTrial()),
                ),
                const SizedBox(height: 6),
                Text(
                  l.plusTrialNote,
                  textAlign: TextAlign.center,
                  style: jw.text.caption.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ],
            ],
          ),
        )
      else if (store.view == StoreView.notAvailable)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _NoticeCard(title: l.storeNotAvailableTitle, body: l.storeNotAvailableBody, icon: JwIcons.info, fill: JwFill.sky),
        ),
      const SizedBox(height: 16),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: LegalLinks(docs: const [LegalDoc.terms, LegalDoc.privacy, LegalDoc.refund], onHaptic: haptic),
      ),
      const SizedBox(height: 12),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // White status icons over the purple hero.
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: jw.surface,
        body: JwBackground(
          blobs: StoreScreen.blobs,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: JwScrollFade(
                  bottom: 24,
                  child: SingleChildScrollView(
                    // Up 40 pt: the hero's top corners bleed off the screen
                    // (the 40 pt freed at the end pads the last link).
                    child: Transform.translate(
                      offset: const Offset(0, -40),
                      child: JwContentBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body)),
                    ),
                  ),
                ),
              ),
              JwContentBox(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + bottom),
                  child: _BottomBar(
                    store: store,
                    selected: selected,
                    onHaptic: haptic,
                    onBuy: (id) => unawaited(ref.read(storeControllerProvider.notifier).buy(id)),
                    onClose: _close,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Caps the content width on tablets (the cards read badly at 600+ wide).
class JwContentBox extends StatelessWidget {
  const JwContentBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: child),
      );
}

/// The purple hero: × and Restore purchase on top, the mark, the headline.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.top,
    required this.title,
    required this.subtitle,
    required this.celebrations,
    required this.onClose,
    required this.onRestore,
    required this.restoreEnabled,
    this.onHaptic,
  });

  final double top;
  final String title;
  final String subtitle;
  final int celebrations;
  final VoidCallback onClose;

  /// Null hides Restore (Plus owned: nothing more to restore).
  final VoidCallback? onRestore;
  final bool restoreEnabled;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final on = JwFill.purple.on;
    final close = MaterialLocalizations.of(context).closeButtonTooltip;
    // Full-bleed: the screen pulls the whole page up 40 pt, so the top
    // corners sit above the screen edge.
    return HeroCard(
          radius: 40,
          confetti: true,
          confettiCount: 5,
          confettiSeed: 1,
          padding: EdgeInsets.fromLTRB(16, 40 + top + 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _HeroIconButton(semanticLabel: close, onHaptic: onHaptic, onPressed: onClose),
                  const SizedBox(width: 12),
                  if (onRestore != null)
                    Expanded(
                      child: _HeroTextButton(
                        label: l.storeRestore,
                        onHaptic: onHaptic,
                        onPressed: restoreEnabled ? onRestore : null,
                      ),
                    ),
                ],
              ),
              Center(child: _CelebratingHero(key: ValueKey(celebrations), celebrate: celebrations > 0)),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: jw.text.h1.copyWith(fontSize: 26, color: on),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: jw.text.body.copyWith(fontSize: 15.5, fontWeight: FontWeight.w600, color: on),
              ),
            ],
          ),
    );
  }
}

/// The hero's close button: a translucent white circle with a white ×.
class _HeroIconButton extends StatelessWidget {
  const _HeroIconButton({required this.semanticLabel, required this.onPressed, this.onHaptic});

  final String semanticLabel;
  final VoidCallback onPressed;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final on = JwFill.purple.on;
    final deco = jw.clay(ClayLevel.flat, color: on.withValues(alpha: 0.18));
    return ClayPressable(
      key: const ValueKey('store-close'),
      decoration: deco,
      pressedDecoration: jw.clay(ClayLevel.flat, color: on.withValues(alpha: 0.28)),
      onTap: onPressed,
      onHaptic: onHaptic,
      semanticLabel: semanticLabel,
      width: 46,
      height: 46,
      child: Center(child: JwIcon(JwIcons.x, size: 22, color: on)),
    );
  }
}

/// "Restore purchase" in white on the hero.
class _HeroTextButton extends StatelessWidget {
  const _HeroTextButton({required this.label, required this.onPressed, this.onHaptic});

  final String label;
  final VoidCallback? onPressed;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final on = JwFill.purple.on;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onPressed == null
            ? null
            : () {
                onHaptic?.call();
                onPressed!();
              },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46, minWidth: 64),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            widthFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: jw.text.button.copyWith(fontSize: 16, color: on.withValues(alpha: onPressed == null ? 0.6 : 1)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Three short benefits, icon first.
class _Benefits extends StatelessWidget {
  const _Benefits();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Benefit(icon: JwIcons.check, fill: JwFill.mint, text: l.storeBenefitNoAds),
        _Benefit(icon: JwIcons.sparkle, fill: JwFill.yellow, text: l.storeBenefitRewarded),
        _Benefit(icon: JwIcons.heart, fill: JwFill.pink, text: l.storeBenefitIndie),
      ],
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({required this.icon, required this.fill, required this.text});

  final String icon;
  final JwFill fill;
  final String text;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      child: Row(
        children: [
          IconBadge(icon: icon, fill: fill, size: 30),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: jw.text.body.copyWith(fontSize: 15.5, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

/// What the player owns, after the thank-you headline.
class _ThanksList extends StatelessWidget {
  const _ThanksList({required this.plus});

  final bool plus;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: _PurchasedChip(label: plus ? l.storePlusName : l.storeRemoveAdsName)),
        const SizedBox(height: 14),
        _Benefit(icon: JwIcons.check, fill: JwFill.mint, text: l.storeIncludesNoAds),
        if (plus) _Benefit(icon: JwIcons.sparkle, fill: JwFill.yellow, text: l.storeIncludesPerks),
      ],
    );
  }
}

/// One product as a selectable card: radio, name, badge, price, and what
/// it includes.
class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, required this.selected, required this.onTap, this.onHaptic});

  final StoreOffer offer;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onHaptic;

  static const double _radius = 24;
  static const double _ring = 2.5;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final reduce = JwReduceMotion.of(context);
    final duration = reduce ? Duration.zero : JwMotion.quick;
    final name = offer.isPlus ? l.storePlusName : l.storeRemoveAdsName;
    final (String? badge, JwFill badgeFill) = offer.pending
        ? (l.storePendingTitle, JwFill.sky)
        : offer.upgrade
            ? (l.storeUpgradeBadge, JwFill.mint)
            : offer.isPlus
                ? (l.storeBestValue, JwFill.yellow)
                : (null, JwFill.yellow);
    final includes = offer.isPlus
        ? [
            if (offer.upgrade) l.storeIncludesRemoveAds else l.storeIncludesNoAds,
            l.storeIncludesPerks,
          ]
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
          decoration: jw.clay(selected ? ClayLevel.raised : ClayLevel.chip, radius: _radius),
          child: AnimatedContainer(
            duration: duration,
            curve: JwMotion.standard,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(_radius),
              border: Border.all(color: selected ? jw.tileSelected : JwBase.transparent, width: _ring),
            ),
            padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _Radio(selected: selected, duration: duration),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(name, style: jw.text.h3.copyWith(fontSize: 18)),
                          if (badge != null) _Badge(label: badge, fill: badgeFill),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      offer.product.price,
                      style: jw.text.numM.copyWith(fontSize: 19, fontWeight: FontWeight.w700, color: jw.textPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final line in includes)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 2, top: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: JwIcon(JwIcons.check, size: 16, color: jw.jade, strokeWidth: JwIcon.badgeStroke),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(line, style: jw.text.body.copyWith(fontSize: 14.5, color: jw.textMuted)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected, required this.duration});

  final bool selected;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return AnimatedContainer(
      duration: duration,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? jw.accent : JwBase.transparent,
        border: Border.all(color: selected ? jw.accent : jw.textMuted, width: 2),
      ),
      child: selected ? Center(child: JwIcon(JwIcons.check, size: 14, color: jw.onAccent, strokeWidth: JwIcon.badgeStroke)) : null,
    );
  }
}

/// "Best value" / "Upgrade" / "Payment pending" pill.
class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.fill});

  final String label;
  final JwFill fill;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return DecoratedBox(
      decoration: jw.fillFlat(fill, radius: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        child: Text(label, style: jw.text.caption.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700, color: fill.on)),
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
    final footnote = Text(
      l.storeFootnote,
      textAlign: TextAlign.center,
      style: jw.text.caption.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
    );

    switch (store.view) {
      case StoreView.thanks:
        return JwButton.primary(label: l.storeDone, expand: true, onHaptic: onHaptic, onPressed: onClose);
      case StoreView.notAvailable:
        return notNow;
      case StoreView.loading:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PriceButton(label: l.storeGetPlus, busyLabel: l.storeLoadingPrice, busy: true, onPressed: () {}),
            const SizedBox(height: 8),
            footnote,
            notNow,
          ],
        );
      case StoreView.choose:
        break;
    }

    final id = selected!;
    final offer = store.offer(id)!;
    final label = offer.isPlus ? l.storeGetPlus : l.storeBuy;
    final error = store.errorProductId == id && store.purchasingId == null && store.verifyingId == null;
    final Widget action;
    if (store.verifyingId == id) {
      action = _PriceButton(label: l.storeVerifying, busy: true, onPressed: () {});
    } else if (store.purchasingId == id) {
      action = _PriceButton(label: label, price: offer.product.price, busy: true, onPressed: () {});
    } else if (offer.pending) {
      action = _NoticeCard(title: l.storePendingTitle, body: l.storePendingBody, icon: JwIcons.clock, fill: JwFill.yellow);
    } else {
      action = _PriceButton(
        label: error ? l.storeRetry : label,
        price: offer.product.price,
        // Another product's sheet is up: wait for it.
        enabled: !store.busy,
        onHaptic: onHaptic,
        onPressed: () => onBuy(id),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              l.storeErrorBody,
              textAlign: TextAlign.center,
              style: jw.text.body.copyWith(fontSize: 14.5, color: jw.danger),
            ),
          ),
          const SizedBox(height: 8),
        ],
        action,
        const SizedBox(height: 8),
        footnote,
        notNow,
      ],
    );
  }
}

/// Mint "✓ Remove ads" / "✓ Jadewell Plus" chip (mint = success).
class _PurchasedChip extends StatelessWidget {
  const _PurchasedChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    const fill = JwFill.mint;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: jw.fillFlat(fill, radius: 22, extraShadows: jw.clay(ClayLevel.chip).resolvedShadows.where((s) => !s.inset).toList()),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                JwIcon(JwIcons.check, size: 18, color: fill.on, strokeWidth: JwIcon.badgeStroke),
                const SizedBox(width: 8),
                Flexible(child: Text(label, style: jw.text.button.copyWith(fontSize: 16, color: fill.on))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A quiet sunken card: "Not available yet", "Payment pending".
class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.title, required this.body, required this.icon, required this.fill});

  final String title;
  final String body;
  final String icon;
  final JwFill fill;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: jw.clay(ClayLevel.sunken, radius: 24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.translate(offset: const Offset(0, -1.5), child: IconBadge(icon: icon, fill: fill, size: 30)),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(title, style: jw.text.h3.copyWith(fontSize: 18), textAlign: TextAlign.center),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                body,
                textAlign: TextAlign.center,
                style: jw.text.body.copyWith(fontSize: 15, color: jw.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Get Plus · $2.99" with the price in mono; a spinner while busy. The
/// screen's one primary action (64 pt purple, white text).
class _PriceButton extends StatelessWidget {
  const _PriceButton({
    required this.label,
    required this.onPressed,
    this.price,
    this.busy = false,
    this.enabled = true,
    this.busyLabel,
    this.onHaptic,
  });

  final String label;
  final String? price;
  final VoidCallback onPressed;
  final bool busy;
  final bool enabled;

  /// Semantic label while busy (e.g. "Checking the store").
  final String? busyLabel;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final fg = JwFill.purple.on;
    final textStyle = jw.text.button.copyWith(color: fg, fontSize: 17.5);
    final spinner = SizedBox.square(
      dimension: 20,
      child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
    );
    final price = this.price;
    return FillPressable(
      key: const ValueKey('store-cta'),
      fill: JwFill.purple,
      radius: 32,
      onTap: busy || !enabled ? null : onPressed,
      onHaptic: onHaptic,
      semanticLabel: busy ? (busyLabel ?? label) : (price == null ? label : '$label, $price'),
      dimWhenDisabled: !busy,
      height: 64,
      width: double.infinity,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (busy && price == null && busyLabel != null)
                  spinner
                else ...[
                  Text(label, style: textStyle),
                  if (busy) ...[
                    const SizedBox(width: 12),
                    spinner,
                  ] else if (price != null) ...[
                    Text(' · ', style: textStyle),
                    Text(price, style: jw.text.numM.copyWith(color: fg, fontSize: 20, fontWeight: FontWeight.w700)),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The hero, with a one-shot bounce when [celebrate] (fresh purchase).
class _CelebratingHero extends StatelessWidget {
  const _CelebratingHero({super.key, this.celebrate = false});

  final bool celebrate;

  @override
  Widget build(BuildContext context) {
    if (!celebrate || JwReduceMotion.of(context)) return const _StoreMark();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Transform.scale(scale: 0.85 + 0.15 * t, child: child),
      child: const _StoreMark(),
    );
  }
}

/// The hero mark: the tiles-only logo (two white tiles with mint beads)
/// floating on the purple hero.
class _StoreMark extends StatelessWidget {
  const _StoreMark();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Image.asset(
          'assets/brand/mark_tiles_only_512.png',
          width: 72,
          height: 72,
          filterQuality: FilterQuality.medium,
          cacheWidth: 216,
        ),
      );
}
