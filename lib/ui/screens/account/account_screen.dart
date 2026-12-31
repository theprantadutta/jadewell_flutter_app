import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/api/api_result.dart';
import '../../../data/api/auth_api.dart';
import '../../../platform/analytics/analytics_service.dart';
import '../../../platform/auth/auth_service.dart';
import '../../../platform/crash/crash_reporter.dart';
import '../../../state/app_providers.dart';
import '../../../state/platform_providers.dart';
import '../../../state/session_controller.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/locale_text.dart';
import '../../router.dart';
import '../../theme/jw_tablet_scale.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/widgets.dart';
import '../legal/legal_screen.dart';
import '../settings/screen_chrome.dart';
import 'email_sheet.dart';

/// Which sign-in method a button runs.
enum AccountMethod { google, apple, email }

/// Display-name rule shared with the backend (ProfileRules): 3–20 chars of
/// letters, digits, `_ . -` and single inner spaces.
abstract final class DisplayNames {
  static const minLength = 3;
  static const maxLength = 20;
  static final _pattern = RegExp(r'^[\p{L}\p{N}_.\-]+( [\p{L}\p{N}_.\-]+)*$', unicode: true);

  static bool isValid(String name) {
    final n = name.trim();
    return n.length >= minLength && n.length <= maxLength && _pattern.hasMatch(n);
  }
}

/// Client-side mirror of the backend's username rule (ProfileRules).
abstract final class Usernames {
  static const minLength = 3;
  static const maxLength = 20;
  static final _pattern = RegExp(r'^[A-Za-z][A-Za-z0-9_]{2,19}$');

  static bool isValid(String name) => _pattern.hasMatch(name.trim());
}

/// Friendly copy for an [AuthErrorKind]; null when nothing should be shown
/// (the player cancelled).
/// `account_link_failed`: linking ([flow] `link`) or switching to an
/// existing account ([flow] `sign_in`) with [provider] (`google`, `apple`,
/// `email`) failed with [kind] (`cancelled` included: a funnel step too).
void logAccountLinkFailed(AnalyticsService analytics, String provider, AuthErrorKind kind, {required String flow}) =>
    unawaited(
      analytics.log(AnalyticsEvents.accountLinkFailed, {'provider': provider, 'kind': kind.name, 'flow': flow}),
    );

String? authErrorMessage(AppLocalizations l, AuthErrorKind kind) => switch (kind) {
  AuthErrorKind.cancelled => null,
  AuthErrorKind.credentialInUse => l.authErrorCredentialInUse,
  AuthErrorKind.emailInUse => l.authErrorEmailInUse,
  AuthErrorKind.invalidCredentials => l.authErrorInvalidCredentials,
  AuthErrorKind.weakPassword => l.authErrorWeakPassword,
  AuthErrorKind.invalidEmail => l.authErrorInvalidEmail,
  AuthErrorKind.network => l.authErrorNetwork,
  AuthErrorKind.unsupported => l.authErrorUnsupported,
  AuthErrorKind.unknown => l.authErrorUnknown,
};

/// The kind of anything an account action can throw; whatever isn't an
/// [AuthException] is a bug or a plugin error, and is reported.
AuthErrorKind authErrorKind(CrashReporter crash, Object e, StackTrace st) {
  if (e is AuthException) return e.kind;
  crash.recordNonFatal(e, st, reason: 'account_action');
  return AuthErrorKind.unknown;
}

/// Human label for a Firebase provider id.
String providerLabel(AppLocalizations l, String provider) => switch (provider) {
  'google.com' => l.accountProviderGoogle,
  'apple.com' => l.accountProviderApple,
  'password' => l.accountProviderEmail,
  _ => provider,
};

/// Account: profile (avatar, name, username, friend code) and either the
/// guest link options or the linked providers with Sign out.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  AccountMethod? _busy;
  bool _signingOut = false;
  bool _deleting = false;
  bool _retrying = false;

  /// Shown until the session's profile catches up after a rename.
  String? _nameOverride;

  bool get _showApple => defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final haptic = ref.watch(hapticsProvider).selection;
    final sessionAsync = ref.watch(sessionProvider);
    final session = sessionAsync.value;
    final identity = session?.identity;
    final user = session?.user;
    final isGuest = identity?.isAnonymous ?? true;

    if (user != null && _nameOverride == user.displayName) _nameOverride = null;

    final providers = identity?.providers ?? const <String>[];
    return JwPage(
      title: l.accountTitle,
      onHaptic: haptic,
      child: ListView(
        padding: EdgeInsets.fromLTRB(JwPage.listSide(context), 20, JwPage.listSide(context), 28 + MediaQuery.paddingOf(context).bottom),
        children: [
          _ProfileCard(
            user: user,
            displayName: _nameOverride ?? user?.displayName,
            loading: sessionAsync.isLoading && session == null,
            onRetry: _retry,
            retrying: _retrying,
            offline: user == null && (sessionAsync.hasError || session?.lastFailure != null),
            onHaptic: haptic,
            // Without the sign-in rows a tablet has room for a bigger flower.
            large: !isGuest && JwTabletScale.isTablet(context),
          ),
          if (isGuest) ...[
            JwSectionTitle(l.accountKeepProgress),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
              child: Text(l.accountGuestExplainer, style: jw.text.body.copyWith(color: jw.textMuted)),
            ),
            JwListGroup(
              children: [
                _method(AccountMethod.google, l.accountContinueGoogle, haptic, () => _link(AccountMethod.google)),
                if (_showApple)
                  _method(AccountMethod.apple, l.accountContinueApple, haptic, () => _link(AccountMethod.apple)),
                _method(AccountMethod.email, l.accountContinueEmail, haptic, _openEmail),
              ],
            ),
            const SizedBox(height: 4),
            JwButton.tertiary(
              label: l.emailHaveAccount,
              expand: true,
              onHaptic: haptic,
              onPressed: _busy == null ? () => _openEmail(signIn: true) : null,
            ),
          ],
          const SizedBox(height: 16),
          JwListGroup(
            children: [
              if (user != null)
                JwListRow(
                  key: const ValueKey('account-edit'),
                  icon: JwIcons.user,
                  title: l.accountEditProfile,
                  chevron: true,
                  onHaptic: haptic,
                  onTap: () => _editName(user),
                ),
              JwListRow(
                icon: JwIcons.heart,
                title: l.settingsFriends,
                chevron: true,
                onHaptic: haptic,
                onTap: () => context.push(AppRoutes.friends),
              ),
              if (!isGuest)
                for (final p in providers)
                  JwListRow(
                    icon: p == 'password' ? JwIcons.mail : JwIcons.check,
                    title: l.accountSignedInWith,
                    subtitle: identity!.email,
                    value: providerLabel(l, p),
                  ),
            ],
          ),
          const SizedBox(height: 16),
          JwListGroup(
            children: [
              if (!isGuest)
                JwListRow(
                  key: const ValueKey('account-signout'),
                  icon: JwIcons.door,
                  title: l.accountSignOut,
                  chevron: !_signingOut,
                  trailing: _signingOut ? const JwSpinner() : null,
                  onHaptic: haptic,
                  onTap: _signingOut ? null : _signOut,
                ),
              JwListRow(
                key: const ValueKey('account-delete'),
                icon: JwIcons.trash,
                title: l.accountDelete,
                destructive: true,
                chevron: true,
                onHaptic: haptic,
                onTap: _deleting ? null : () => _deleteAccount(isGuest: isGuest),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LegalLinks(docs: const [LegalDoc.privacy], onHaptic: haptic),
        ],
      ),
    );
  }

  Widget _method(AccountMethod method, String label, VoidCallback haptic, VoidCallback onTap) {
    final busy = _busy == method;
    return JwListRow(
      key: ValueKey('account-${method.name}'),
      icon: method == AccountMethod.email ? JwIcons.mail : null,
      // The provider's initial: their logos have their own rules.
      leading: method == AccountMethod.email
          ? null
          : JwDisc(
              child: Text(
                method == AccountMethod.google ? 'G' : 'A',
                textScaler: TextScaler.noScaling,
                style: context.jw.text.title.copyWith(height: 1),
              ),
            ),
      title: label,
      chevron: !busy,
      trailing: busy ? const JwSpinner() : null,
      onHaptic: haptic,
      onTap: _busy == null ? onTap : null,
    );
  }

  // ---- actions ----

  bool get _online => ref.read(sessionProvider).value?.isOnline ?? false;

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    await ref.read(sessionProvider.notifier).ensureBackendSession(force: true);
    if (!mounted) return;
    setState(() => _retrying = false);
    if (_online) return;
    final l = AppLocalizations.of(context);
    final s = ref.read(sessionProvider);
    final offline = switch (s.value?.lastFailure) {
      ApiFailure.offlineOrTransport || ApiFailure.timeout => true,
      null => s.error is AuthException && (s.error! as AuthException).kind == AuthErrorKind.network,
      _ => false,
    };
    showJwToast(context, offline ? l.commonOffline : l.authErrorUnknown, icon: JwIcons.info);
  }

  /// Signed in with Firebase; says so only once the profile is there too.
  void _signedIn(AppLocalizations l) => _online
      ? showJwToast(context, l.accountSignedInToast)
      : showJwToast(context, l.accountOffline, icon: JwIcons.info);

  Future<void> _link(AccountMethod method) async {
    final l = AppLocalizations.of(context);
    final session = ref.read(sessionProvider.notifier);
    final analytics = ref.read(analyticsProvider);
    final crash = ref.read(crashReporterProvider);
    setState(() => _busy = method);
    try {
      await switch (method) {
        AccountMethod.google => session.linkGoogle(),
        AccountMethod.apple => session.linkApple(),
        AccountMethod.email => throw StateError('email links via the sheet'),
      };
      _linked(method);
    } on Object catch (e, st) {
      final kind = authErrorKind(crash, e, st);
      logAccountLinkFailed(analytics, method.name, kind, flow: 'link');
      if (!mounted) return;
      if (kind == AuthErrorKind.credentialInUse) {
        setState(() => _busy = null);
        await _offerSignIn(method);
        return;
      }
      final message = authErrorMessage(l, kind);
      if (message != null) showJwToast(context, message, icon: JwIcons.info);
    } finally {
      if (mounted && _busy == method) setState(() => _busy = null);
    }
  }

  void _linked(AccountMethod method) {
    unawaited(ref.read(analyticsProvider).log(AnalyticsEvents.accountLinked, {'provider': method.name}));
    ref.read(hapticsProvider).success();
    if (mounted) showJwToast(context, AppLocalizations.of(context).accountLinkedToast);
  }

  /// The credential belongs to another Jadewell account: offer to switch to
  /// it, explaining this guest's progress stays behind.
  Future<void> _offerSignIn(AccountMethod method) async {
    final l = AppLocalizations.of(context);
    final ok = await showJwConfirm(
      context,
      title: l.accountInUseTitle,
      body: l.accountInUseBody,
      confirmLabel: l.accountSignInInstead,
      cancelLabel: l.commonCancel,
    );
    if (!ok || !mounted) return;
    final session = ref.read(sessionProvider.notifier);
    final analytics = ref.read(analyticsProvider);
    final crash = ref.read(crashReporterProvider);
    setState(() => _busy = method);
    try {
      await switch (method) {
        AccountMethod.google => session.signInWithGoogle(),
        AccountMethod.apple => session.signInWithApple(),
        AccountMethod.email => throw StateError('email signs in via the sheet'),
      };
      if (mounted) _signedIn(l);
    } on Object catch (e, st) {
      final kind = authErrorKind(crash, e, st);
      logAccountLinkFailed(analytics, method.name, kind, flow: 'sign_in');
      final message = authErrorMessage(l, kind);
      if (mounted && message != null) showJwToast(context, message, icon: JwIcons.info);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _openEmail({bool signIn = false}) async {
    final outcome = await showJwModal<EmailSheetOutcome>(context, builder: (_) => EmailSheet(signIn: signIn));
    if (!mounted || outcome == null) return;
    final l = AppLocalizations.of(context);
    switch (outcome) {
      case EmailSheetOutcome.linked:
        _linked(AccountMethod.email);
      case EmailSheetOutcome.signedIn:
        _signedIn(l);
    }
  }

  Future<void> _signOut() async {
    final l = AppLocalizations.of(context);
    final ok = await showJwConfirm(
      context,
      title: l.accountSignOutTitle,
      body: l.accountSignOutBody,
      confirmLabel: l.accountSignOut,
      cancelLabel: l.commonCancel,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _signingOut = true);
    final analytics = ref.read(analyticsProvider);
    final crash = ref.read(crashReporterProvider);
    try {
      await ref.read(sessionProvider.notifier).signOut();
      unawaited(analytics.log(AnalyticsEvents.signOut));
      if (mounted && !_online) showJwToast(context, l.accountOffline, icon: JwIcons.info);
    } on Object catch (e, st) {
      final message = authErrorMessage(l, authErrorKind(crash, e, st));
      if (mounted && message != null) showJwToast(context, message, icon: JwIcons.info);
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  /// Settings > Account > Delete account (PRIVACY.md §9): confirm, delete
  /// on the server, then the device is wiped and a fresh guest starts.
  Future<void> _deleteAccount({required bool isGuest}) async {
    final l = AppLocalizations.of(context);
    final ok = await showDeleteAccountConfirm(context, signedIn: !isGuest);
    if (!ok || !mounted) return;
    setState(() => _deleting = true);
    final navigator = Navigator.of(context, rootNavigator: true);
    unawaited(
      showJwModal<void>(
        context,
        dismissible: false,
        builder: (ctx) => PopScope(
          canPop: false,
          child: JwDialog(
            leading: JwSpinner(size: 40, color: ctx.jw.danger),
            title: l.accountDeleting,
          ),
        ),
      ),
    );
    DeleteAccountOutcome outcome;
    try {
      outcome = await ref.read(sessionProvider.notifier).deleteAccount();
    } on Object {
      outcome = DeleteAccountOutcome.failed;
    }
    navigator.pop();
    if (!mounted) return;
    setState(() => _deleting = false);
    switch (outcome) {
      case DeleteAccountOutcome.deleted:
        unawaited(ref.read(analyticsProvider).log(AnalyticsEvents.accountDeleted));
        ref.read(hapticsProvider).success();
        context.go(AppRoutes.home);
        showJwToast(context, l.accountDeletedToast);
      case DeleteAccountOutcome.cancelled:
        break;
      case DeleteAccountOutcome.offline:
        showJwToast(context, l.commonOffline, icon: JwIcons.info);
      case DeleteAccountOutcome.failed:
        showJwToast(context, l.accountDeleteFailed, icon: JwIcons.info);
    }
  }

  Future<void> _editName(BackendUser user) async {
    final saved = await showJwModal<BackendUser>(
      context,
      builder: (_) => _EditProfileSheet(user: user, initialName: _nameOverride ?? user.displayName),
    );
    if (saved == null || !mounted) return;
    setState(() => _nameOverride = saved.displayName);
    showJwToast(context, AppLocalizations.of(context).accountNameSaved);
    // Re-read the profile so the session (and everything showing the name)
    // picks the new name up.
    unawaited(ref.read(sessionProvider.notifier).refreshProfile());
  }
}

/// "Delete your account?"; true only on Delete.
/// [signedIn] adds the note that Remove ads comes back with Restore.
Future<bool> showDeleteAccountConfirm(BuildContext context, {required bool signedIn}) {
  final l = AppLocalizations.of(context);
  return showJwConfirm(
    context,
    title: l.accountDeleteTitle,
    body: signedIn ? '${l.accountDeleteBody}\n\n${l.accountDeleteRestoreNote}' : l.accountDeleteBody,
    confirmLabel: l.accountDeleteConfirm,
    cancelLabel: l.commonCancel,
    destructive: true,
  );
}

// ---- profile card ----

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.user,
    required this.displayName,
    required this.loading,
    required this.offline,
    required this.onRetry,
    required this.retrying,
    this.onHaptic,
    this.large = false,
  });

  final bool large;
  final BackendUser? user;
  final String? displayName;
  final bool loading;
  final bool offline;
  final VoidCallback onRetry;
  final bool retrying;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final code = user?.friendCode;
    return JwPanel(
      child: Column(
        children: [
          if (large) const SizedBox(height: 14),
          KoiBloom(size: large ? 116 : 66),
          SizedBox(height: large ? 18 : 10),
          // Generated names are up to ~20 chars; shrink rather than cut.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(displayName ?? l.accountGuest, maxLines: 1, style: jw.text.brand),
          ),
          const SizedBox(height: 2),
          Text(
            user == null ? (offline ? l.accountOffline : l.accountConnecting) : handleFor(context, user!.username),
            textAlign: TextAlign.center,
            style: jw.text.body,
          ),
          if (code != null) ...[
            const SizedBox(height: 8),
            FriendCodeRow(code: code, onHaptic: onHaptic, small: true),
          ] else if (offline && !loading) ...[
            const SizedBox(height: 14),
            JwButton.secondary(
              label: l.commonRetry,
              icon: JwIcons.replay,
              small: true,
              busy: retrying,
              onHaptic: onHaptic,
              onPressed: onRetry,
            ),
          ],
          if (large) const SizedBox(height: 14),
        ],
      ),
    );
  }
}

/// The player's friend code with a Copy button beside it.
///
/// Motion: the check draws itself where "Copy" was and the button swells once,
/// driven by the copy landing; the label comes back after 1.6 s. Reduce
/// motion: they swap at once.
class FriendCodeRow extends StatefulWidget {
  const FriendCodeRow({super.key, required this.code, this.onHaptic, this.small = false});

  final String code;
  final VoidCallback? onHaptic;
  final bool small;

  @override
  State<FriendCodeRow> createState() => _FriendCodeRowState();
}

class _FriendCodeRowState extends State<FriendCodeRow> {
  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final FriendCodeRow(:code, :small, :onHaptic) = widget;
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    Future<void> copy() async {
      await Clipboard.setData(ClipboardData(text: code));
      if (!context.mounted) return;
      showJwToast(context, l.friendCodeCopied);
      setState(() => _copied = true);
      _reset?.cancel();
      _reset = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => _copied = false);
      });
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: '${l.friendCodeLabel}, ${l.friendCodeSemantics(code.split('').join(' '))}',
            excludeSemantics: true,
            child: Text(
              code,
              style: small ? jw.text.eyebrow.copyWith(fontSize: 14) : jw.text.brand.copyWith(letterSpacing: 0),
            ),
          ),
          const SizedBox(width: 14),
          JwPulse(
            on: _copied,
            child: JwButton.secondary(
              label: l.commonCopy,
              small: true,
              done: _copied,
              onHaptic: onHaptic,
              onPressed: copy,
            ),
          ),
        ],
      ),
    );
  }
}

// ---- edit profile (display name + username) ----

class _EditProfileSheet extends ConsumerStatefulWidget {
  const _EditProfileSheet({required this.user, required this.initialName});

  final BackendUser user;
  final String initialName;

  @override
  ConsumerState<_EditProfileSheet> createState() => _EditProfileSheetState();
}

enum _UsernameState { unchanged, checking, available, taken, reserved, invalid, unknown }

class _EditProfileSheetState extends ConsumerState<_EditProfileSheet> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _username = TextEditingController(text: widget.user.username);
  String? _nameError;
  String? _usernameError;
  _UsernameState _uState = _UsernameState.unchanged;
  Timer? _debounce;
  int _checkSeq = 0;
  bool _saving = false;

  /// Null when the username may be changed now.
  DateTime? get _lockedUntil {
    final at = widget.user.usernameChangeAvailableAt;
    return (at != null && at.isAfter(DateTime.now())) ? at : null;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  void _onUsernameChanged(String value) {
    _debounce?.cancel();
    _checkSeq++; // a late answer about the old text says nothing about this one
    final v = value.trim();
    setState(() => _usernameError = null);
    if (v == widget.user.username) {
      setState(() => _uState = _UsernameState.unchanged);
      return;
    }
    if (!Usernames.isValid(v)) {
      setState(() => _uState = _UsernameState.invalid);
      return;
    }
    setState(() => _uState = _UsernameState.checking);
    _debounce = Timer(const Duration(milliseconds: 400), () => _check(v));
  }

  Future<void> _check(String v) async {
    final seq = ++_checkSeq;
    final r = await ref.read(authApiProvider).checkUsername(v);
    if (!mounted || seq != _checkSeq) return;
    setState(() {
      _uState = !r.isSuccess
          ? _UsernameState.unknown
          : r.value!.available
          ? _UsernameState.available
          : switch (r.value!.reason) {
              'taken' => _UsernameState.taken,
              'reserved' => _UsernameState.reserved,
              _ => _UsernameState.invalid,
            };
    });
  }

  String? _statusText(AppLocalizations l) => switch (_uState) {
    _UsernameState.unchanged || _UsernameState.unknown => null,
    _UsernameState.checking => l.accountUsernameChecking,
    _UsernameState.available => l.accountUsernameAvailable,
    _UsernameState.taken => l.accountUsernameTaken,
    _UsernameState.reserved => l.accountUsernameReserved,
    _UsernameState.invalid => l.accountUsernameRule,
  };

  /// The backend's English 422 text, in the player's language.
  String _validationText(AppLocalizations l, String? message, {required bool username}) {
    if (!username) return l.accountNameRule;
    final m = message ?? '';
    if (m.contains('reserved')) return l.accountUsernameReserved;
    final at = RegExp(r'(\d{4}-\d{2}-\d{2}) (\d{2}:\d{2}) UTC').firstMatch(m);
    final until = at == null ? null : DateTime.tryParse('${at[1]}T${at[2]}:00Z');
    return until == null ? l.accountUsernameRule : _lockedText(l, until);
  }

  String _lockedText(AppLocalizations l, DateTime until) =>
      l.accountUsernameLocked(latinDigits(MaterialLocalizations.of(context).formatMediumDate(until.toLocal())));

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final name = _name.text.trim();
    final username = _username.text.trim();
    final nameChanged = name != widget.initialName;
    final usernameChanged = username != widget.user.username;
    if (!DisplayNames.isValid(name)) {
      setState(() => _nameError = l.accountNameRule);
      return;
    }
    if (usernameChanged && !Usernames.isValid(username)) {
      setState(() => _usernameError = l.accountUsernameRule);
      return;
    }
    if (usernameChanged && (_uState == _UsernameState.taken || _uState == _UsernameState.reserved)) {
      setState(() => _usernameError = _statusText(l));
      return;
    }
    if (!nameChanged && !usernameChanged) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = true;
      _nameError = null;
      _usernameError = null;
    });
    final r = await ref
        .read(authApiProvider)
        .updateProfile(displayName: nameChanged ? name : null, username: usernameChanged ? username : null);
    if (!mounted) return;
    if (r.isSuccess) {
      Navigator.of(context).pop(r.value);
      return;
    }
    setState(() {
      _saving = false;
      final message = switch (r.failure!) {
        ApiFailure.validation when r.statusCode == 409 => l.accountUsernameTaken,
        ApiFailure.validation => _validationText(l, r.message, username: usernameChanged),
        ApiFailure.offlineOrTransport || ApiFailure.timeout => l.commonOffline,
        _ => l.authErrorUnknown,
      };
      if (usernameChanged) {
        _usernameError = message;
      } else {
        _nameError = message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final locked = _lockedUntil;
    final status = _statusText(l);
    final good = _uState == _UsernameState.available;
    final hint = jw.text.callout.copyWith(color: jw.textMuted);
    return JwDialog(
      title: l.accountEditProfile,
      actions: [
        JwButton.primary(
          label: l.commonSave,
          expand: true,
          busy: _saving,
          onPressed: _uState == _UsernameState.checking ? null : _save,
        ),
        JwButton.tertiary(
          label: l.commonCancel,
          expand: true,
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          JwTextField(
            controller: _name,
            label: l.accountNamePlaceholder,
            hint: l.accountNamePlaceholder,
            maxLength: DisplayNames.maxLength,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            errorText: _nameError,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: 6),
          Text(l.accountNameHint, style: hint),
          const SizedBox(height: 17),
          if (locked != null) ...[
            JwTextField(
              controller: _username,
              label: l.accountUsernameLabel,
              hint: l.accountUsernameLabel,
              enabled: false,
            ),
            const SizedBox(height: 6),
            Text(_lockedText(l, locked), style: hint),
          ] else ...[
            JwTextField(
              controller: _username,
              label: l.accountUsernameLabel,
              hint: l.accountUsernameLabel,
              maxLength: Usernames.maxLength,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9_]'))],
              errorText: _usernameError,
              onChanged: _onUsernameChanged,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 6),
            Text(status ?? l.accountUsernameHint, style: hint.copyWith(color: good ? jw.success : null)),
          ],
        ],
      ),
    );
  }
}
