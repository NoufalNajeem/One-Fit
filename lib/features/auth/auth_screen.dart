import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/cloud_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/cloud_config.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/undo_snack_bar.dart';

/// Opens sign-in as a page (from Profile, for people using the app as a
/// guest). Closes itself once signed in.
Future<void> showAuthPage(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => const AuthScreen(asPage: true),
    fullscreenDialog: true,
  ),
);

enum _Mode { signIn, create }

/// Sign in, create an account, or continue without one. Shown before setup
/// on a new install when cloud backup is built in.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.asPage = false});

  /// Opened from Profile: has a close button, no "continue without".
  final bool asPage;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  _Mode _mode = _Mode.signIn;
  bool _usePhone = false;
  bool _codeSent = false;
  bool _showPassword = false;
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  AuthService? get _auth => ref.read(authServiceProvider);

  Future<AuthResult?> _go(
    Future<AuthResult> Function(AuthService a) run,
  ) async {
    final auth = _auth;
    if (auth == null) return null;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final r = await run(auth);
    if (!mounted) return r;
    setState(() {
      _busy = false;
      _error = r.needsConfirmation ? null : r.error;
      if (r.needsConfirmation) {
        // Stays here if the popup is closed: the line under the form.
        _info =
            'Check your inbox: tap the link or enter the code we sent, '
            'then sign in.';
        _mode = _Mode.signIn;
      }
    });
    if (r.needsConfirmation) {
      await showEmailCodeDialog(context, email: _email.text, signup: true);
    }
    return r;
  }

  /// Sign in without the password: a link (and, with codes on, a code) by
  /// email.
  Future<void> _emailCode() async {
    final e = AuthInput.email(_email.text);
    if (e != null) {
      setState(() => _error = 'Enter your email above, then tap this again');
      return;
    }
    final r = await _go((a) => a.sendEmailCode(_email.text));
    if (!mounted || r == null || !r.ok) return;
    await showEmailCodeDialog(context, email: _email.text, signup: false);
  }

  void _submitEmail() {
    final e = AuthInput.email(_email.text);
    final p = AuthInput.password(
      _password.text,
      creating: _mode == _Mode.create,
    );
    if (e != null || p != null) {
      setState(() => _error = e ?? p);
      return;
    }
    _go(
      (a) => _mode == _Mode.signIn
          ? a.signInWithEmail(_email.text, _password.text)
          : a.signUpWithEmail(_email.text, _password.text),
    );
  }

  Future<void> _forgot() async {
    final e = AuthInput.email(_email.text);
    if (e != null) {
      setState(() => _error = 'Enter your email above, then tap this again');
      return;
    }
    await _go((a) => a.resetPassword(_email.text));
    if (mounted && _error == null) {
      setState(
        () => _info =
            'We sent a link to reset your password. Open it on '
            'this phone.',
      );
    }
  }

  Future<void> _phoneStep() async {
    final phone = AuthInput.normalizePhone(_phone.text);
    if (phone == null) {
      setState(() => _error = 'Enter a mobile number, e.g. 98765 43210');
      return;
    }
    if (!_codeSent) {
      await _go((a) => a.sendPhoneCode(phone));
      if (mounted && _error == null) {
        setState(() {
          _codeSent = true;
          _info = 'We sent a 6-digit code to $phone.';
        });
      }
      return;
    }
    if (_code.text.trim().length < 6) {
      setState(() => _error = 'Enter the 6-digit code');
      return;
    }
    await _go((a) => a.verifyPhoneCode(phone, _code.text));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final fit = context.fit;
    // Signed in while this page is open: close it.
    ref.listen(cloudProvider.select((c) => c.signedIn), (was, now) {
      if (widget.asPage && now && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });

    final form = _usePhone ? _phoneForm(context) : _emailForm(context);
    return Scaffold(
      appBar: widget.asPage
          ? AppBar(
              leading: IconButton(
                tooltip: 'Close',
                icon: const Icon(LucideIcons.x),
                onPressed: () => Navigator.of(context).pop(),
              ),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.xl,
                Gap.lg,
                Gap.lg,
              ),
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: Radii.inputBorder,
                      ),
                      child: Icon(
                        LucideIcons.activity,
                        color: colors.onPrimary,
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Text('Fit One', style: text.titleLarge),
                  ],
                ),
                const SizedBox(height: Gap.xl),
                Text(
                  _mode == _Mode.create && !_usePhone
                      ? 'Create your account'
                      : 'Keep your progress safe',
                  style: text.headlineMedium,
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  'Sign in to back up your food, water, workouts and body '
                  'numbers, and pick up on any phone.',
                  style: text.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Gap.lg),
                if (CloudConfig.phoneLogin) ...[
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Email'),
                        icon: Icon(LucideIcons.mail),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Phone'),
                        icon: Icon(LucideIcons.smartphone),
                      ),
                    ],
                    selected: {_usePhone},
                    onSelectionChanged: (s) => setState(() {
                      _usePhone = s.first;
                      _error = null;
                      _info = null;
                    }),
                  ),
                  const SizedBox(height: Gap.md),
                ],
                form,
                if (_error != null || _info != null) ...[
                  const SizedBox(height: Gap.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _error != null
                            ? LucideIcons.circleAlert
                            : LucideIcons.mailCheck,
                        size: 18,
                        color: _error != null ? colors.error : fit.accentText,
                      ),
                      const SizedBox(width: Gap.xs),
                      Expanded(
                        child: Text(
                          _error ?? _info!,
                          style: text.bodyMedium?.copyWith(
                            color: _error != null
                                ? colors.error
                                : colors.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (CloudConfig.googleLogin) ...[
                  const SizedBox(height: Gap.lg),
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
                        child: Text(
                          'or',
                          style: text.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: Gap.lg),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _go((a) => a.signInWithGoogle()),
                    icon: const Icon(LucideIcons.globe),
                    label: const Text('Continue with Google'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                ],
                if (!widget.asPage) ...[
                  const SizedBox(height: Gap.xl),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => ref
                              .read(cloudProvider.notifier)
                              .continueAsGuest(),
                    child: const Text('Continue without an account'),
                  ),
                  Text(
                    'Everything stays on this phone. You can sign in later '
                    'from Profile.',
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _primary(String label, VoidCallback onPressed) => FilledButton(
    onPressed: _busy ? null : onPressed,
    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
    child: _busy
        ? SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: context.colors.onPrimary,
            ),
          )
        : Text(label),
  );

  Widget _emailForm(BuildContext context) {
    final creating = _mode == _Mode.create;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<_Mode>(
          segments: const [
            ButtonSegment(value: _Mode.signIn, label: Text('Sign in')),
            ButtonSegment(value: _Mode.create, label: Text('Create account')),
          ],
          selected: {_mode},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() {
            _mode = s.first;
            _error = null;
            _info = null;
          }),
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Email',
            prefixIcon: Icon(LucideIcons.mail),
          ),
        ),
        const SizedBox(height: Gap.sm),
        TextField(
          controller: _password,
          obscureText: !_showPassword,
          autofillHints: [
            creating ? AutofillHints.newPassword : AutofillHints.password,
          ],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitEmail(),
          decoration: InputDecoration(
            labelText: 'Password',
            helperText: creating ? 'At least 8 characters' : null,
            prefixIcon: const Icon(LucideIcons.lock),
            suffixIcon: IconButton(
              tooltip: _showPassword ? 'Hide password' : 'Show password',
              icon: Icon(_showPassword ? LucideIcons.eyeOff : LucideIcons.eye),
              onPressed: () => setState(() => _showPassword = !_showPassword),
            ),
          ),
        ),
        if (!creating)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: _busy ? null : _emailCode,
                child: Text(
                  CloudConfig.emailCodes
                      ? 'Email me a code'
                      : 'Email me a sign-in link',
                ),
              ),
              TextButton(
                onPressed: _busy ? null : _forgot,
                child: const Text('Forgot password?'),
              ),
            ],
          )
        else
          const SizedBox(height: Gap.md),
        _primary(creating ? 'Create account' : 'Sign in', _submitEmail),
      ],
    );
  }

  Widget _phoneForm(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _phone,
          enabled: !_codeSent,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          decoration: const InputDecoration(
            labelText: 'Mobile number',
            hintText: '98765 43210 or +971...',
            prefixIcon: Icon(LucideIcons.smartphone),
          ),
        ),
        if (_codeSent) ...[
          const SizedBox(height: Gap.sm),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: 6,
            decoration: const InputDecoration(
              labelText: '6-digit code',
              prefixIcon: Icon(LucideIcons.keyRound),
              counterText: '',
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _codeSent = false;
                      _code.clear();
                      _info = null;
                    }),
              child: const Text('Change number'),
            ),
          ),
        ] else
          const SizedBox(height: Gap.md),
        _primary(_codeSent ? 'Verify and sign in' : 'Send code', _phoneStep),
      ],
    );
  }
}

/// The popup after sign-up (or "Email me a code"): says clearly to check
/// the inbox, and takes the code from the email. Tapping the link in the
/// email also works: the popup closes by itself once signed in. Returns
/// true when signed in.
Future<bool> showEmailCodeDialog(
  BuildContext context, {
  required String email,
  required bool signup,
  bool codes = CloudConfig.emailCodes,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _EmailCodeDialog(email: email.trim(), signup: signup, codes: codes),
  );
  return ok ?? false;
}

class _EmailCodeDialog extends ConsumerStatefulWidget {
  const _EmailCodeDialog({
    required this.email,
    required this.signup,
    required this.codes,
  });

  final String email;
  final bool signup;

  /// The email carries a code to type (custom SMTP set up); otherwise the
  /// link is the only way, and there is no code box.
  final bool codes;

  @override
  ConsumerState<_EmailCodeDialog> createState() => _EmailCodeDialogState();
}

class _EmailCodeDialogState extends ConsumerState<_EmailCodeDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _note;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final bad = AuthInput.code(_code.text);
    if (bad != null) {
      setState(() => _error = bad);
      return;
    }
    final auth = ref.read(authServiceProvider);
    if (auth == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await auth.verifyEmailCode(
      widget.email,
      _code.text.replaceAll(RegExp(r'\s'), ''),
      signup: widget.signup,
    );
    if (!mounted) return;
    if (r.ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = r.error;
    });
  }

  Future<void> _resend() async {
    final auth = ref.read(authServiceProvider);
    if (auth == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _note = null;
    });
    final r = widget.signup
        ? await auth.resendConfirmation(widget.email)
        : await auth.sendEmailCode(widget.email);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = r.error;
      _note = r.ok ? 'Sent again. Check spam too.' : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    // The link in the email was tapped: signed in, close.
    ref.listen(cloudProvider.select((c) => c.signedIn), (was, now) {
      if (now && mounted) Navigator.of(context).pop(true);
    });
    return AlertDialog(
      icon: Icon(LucideIcons.mailCheck, size: 40, color: colors.primary),
      title: Text(widget.signup ? 'Confirm your email' : 'Check your email'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'We sent an email to '),
                  TextSpan(
                    text: widget.email,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: !widget.codes
                        ? (widget.signup
                              ? '. Open it on this phone and tap "Confirm email address". Fit One opens and signs you in.'
                              : '. Open it on this phone and tap the link. Fit One opens and signs you in.')
                        : widget.signup
                        ? '. Tap the link in it on this phone, or enter the code from the email below.'
                        : '. Enter the code from the email below, or tap the link in it on this phone.',
                  ),
                ],
              ),
              style: text.bodyMedium,
            ),
            if (widget.codes) ...[
              const SizedBox(height: Gap.md),
              TextField(
                controller: _code,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                maxLength: 10,
                textAlign: TextAlign.center,
                style: text.headlineSmall?.copyWith(letterSpacing: 6),
                onSubmitted: (_) => _verify(),
                decoration: InputDecoration(
                  hintText: 'Code',
                  hintStyle: text.titleMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    letterSpacing: 0,
                  ),
                  counterText: '',
                  errorText: _error,
                ),
              ),
            ] else if (_error != null) ...[
              const SizedBox(height: Gap.sm),
              Text(
                _error!,
                style: text.bodyMedium?.copyWith(color: colors.error),
              ),
            ],
            if (_note != null) ...[
              const SizedBox(height: Gap.xs),
              Text(
                _note!,
                style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: Gap.xs),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'No email? Check the spam folder.',
                    style: text.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _busy ? null : _resend,
                  child: const Text('Send again'),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(widget.codes ? 'Later' : 'Close'),
        ),
        if (widget.codes)
          FilledButton(
            onPressed: _busy ? null : _verify,
            child: _busy
                ? SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.onPrimary,
                    ),
                  )
                : const Text('Verify'),
          ),
      ],
    );
  }
}

/// Asks for a new password after a reset link opened the app.
Future<void> showNewPasswordDialog(BuildContext context, WidgetRef ref) async {
  final controller = TextEditingController();
  String? error;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dlg) => StatefulBuilder(
      builder: (dlg, setState) => AlertDialog(
        title: const Text('Set a new password'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'New password',
            helperText: 'At least 8 characters',
            errorText: error,
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              final bad = AuthInput.password(controller.text, creating: true);
              if (bad != null) {
                setState(() => error = bad);
                return;
              }
              final r = await ref
                  .read(cloudProvider.notifier)
                  .setNewPassword(controller.text);
              if (!dlg.mounted) return;
              if (r.ok) {
                Navigator.of(dlg).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  fitSnackBar(content: const Text('Password changed')),
                );
              } else {
                setState(() => error = r.error);
              }
            },
            child: const Text('Save password'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
}
