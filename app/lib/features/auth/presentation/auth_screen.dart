import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/l10n/l10n.dart';
import 'package:scamshield/core/router/app_router.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/big_button.dart';
import 'package:scamshield/core/widgets/language_toggle.dart';
import 'package:scamshield/core/widgets/shield_mark.dart';
import 'package:scamshield/features/auth/application/auth_controller.dart';
import 'package:scamshield/features/auth/data/google_auth.dart';
import 'package:scamshield/features/auth/data/google_button.dart';
import 'package:scamshield/features/auth/presentation/widgets/google_sign_in_button.dart';

/// Log in / Sign up on one screen, switched by the pill at the top.
class AuthScreen extends HookConsumerWidget {
  const AuthScreen({super.key});

  static String _issueText(AuthIssue issue, bool bn) => switch (issue) {
        AuthIssue.nameMissing => bn ? '\u0986\u09AA\u09A8\u09BE\u09B0 \u09A8\u09BE\u09AE \u09B2\u09BF\u0996\u09C1\u09A8\u0964' : 'Enter your name.',
        AuthIssue.badPhone =>
          bn ? '\u09B8\u09A0\u09BF\u0995 \u09AE\u09CB\u09AC\u09BE\u0987\u09B2 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09A6\u09BF\u09A8, \u09AF\u09C7\u09AE\u09A8 017XXXXXXXX\u0964' : 'Enter a valid mobile number, like 017XXXXXXXX.',
        AuthIssue.badBirthDate => bn ? '\u0986\u09AA\u09A8\u09BE\u09B0 \u099C\u09A8\u09CD\u09AE\u09A4\u09BE\u09B0\u09BF\u0996 \u09AC\u09C7\u099B\u09C7 \u09A8\u09BF\u09A8\u0964' : 'Choose your date of birth.',
        AuthIssue.shortPassword =>
          bn ? '\u09AA\u09BE\u09B8\u0993\u09AF\u09BC\u09BE\u09B0\u09CD\u09A1 \u0995\u09AE\u09AA\u0995\u09CD\u09B7\u09C7 \u09EC \u0985\u0995\u09CD\u09B7\u09B0\u09C7\u09B0 \u09B9\u09A4\u09C7 \u09B9\u09AC\u09C7\u0964' : 'Password must be at least 6 characters.',
        AuthIssue.phoneTaken =>
          bn ? '\u098F\u0987 \u09A8\u09AE\u09CD\u09AC\u09B0\u09C7 \u0986\u0997\u09C7\u0987 \u0985\u09CD\u09AF\u09BE\u0995\u09BE\u0989\u09A8\u09CD\u099F \u0986\u099B\u09C7\u0964 \u09B2\u0997 \u0987\u09A8 \u0995\u09B0\u09C1\u09A8\u0964' : 'This number already has an account. Log in instead.',
        AuthIssue.noAccount =>
          bn ? '\u098F\u0987 \u09A8\u09AE\u09CD\u09AC\u09B0\u09C7 \u0995\u09CB\u09A8\u09CB \u0985\u09CD\u09AF\u09BE\u0995\u09BE\u0989\u09A8\u09CD\u099F \u09A8\u09C7\u0987\u0964 \u0986\u0997\u09C7 \u09B8\u09BE\u0987\u09A8 \u0986\u09AA \u0995\u09B0\u09C1\u09A8\u0964' : 'No account with this number. Sign up first.',
        AuthIssue.googleNotSetUp => bn
            ? '\u098F\u0987 \u0985\u09CD\u09AF\u09BE\u09AA\u09C7 Google \u09B8\u09BE\u0987\u09A8 \u0987\u09A8 \u099A\u09BE\u09B2\u09C1 \u0995\u09B0\u09BE \u09B9\u09AF\u09BC\u09A8\u09BF\u0964 \u09AE\u09CB\u09AC\u09BE\u0987\u09B2 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09A6\u09BF\u09AF\u09BC\u09C7 \u099A\u09C7\u09B7\u09CD\u099F\u09BE \u0995\u09B0\u09C1\u09A8\u0964'
            : "Google sign-in isn't set up in this app. Use your mobile number.",
        AuthIssue.googleUnavailable => bn
            ? '\u098F\u0987 \u09AB\u09CB\u09A8\u09C7 Google \u09B8\u09BE\u0987\u09A8 \u0987\u09A8 \u09AA\u09BE\u0993\u09AF\u09BC\u09BE \u09AF\u09BE\u099A\u09CD\u099B\u09C7 \u09A8\u09BE\u0964 \u09AE\u09CB\u09AC\u09BE\u0987\u09B2 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09A6\u09BF\u09AF\u09BC\u09C7 \u099A\u09C7\u09B7\u09CD\u099F\u09BE \u0995\u09B0\u09C1\u09A8\u0964'
            : "Google sign-in isn't available on this phone. Use your mobile number.",
        AuthIssue.googleFailed => bn
            ? 'Google \u09B8\u09BE\u0987\u09A8 \u0987\u09A8 \u09B9\u09AF\u09BC\u09A8\u09BF\u0964 \u0986\u09AC\u09BE\u09B0 \u099A\u09C7\u09B7\u09CD\u099F\u09BE \u0995\u09B0\u09C1\u09A8, \u0985\u09A5\u09AC\u09BE \u09AE\u09CB\u09AC\u09BE\u0987\u09B2 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09AC\u09CD\u09AF\u09AC\u09B9\u09BE\u09B0 \u0995\u09B0\u09C1\u09A8\u0964'
            : "Google sign-in didn't work. Try again, or use your mobile number.",
        AuthIssue.wrongPassword => bn ? '\u09AA\u09BE\u09B8\u0993\u09AF\u09BC\u09BE\u09B0\u09CD\u09A1 \u09AE\u09C7\u09B2\u09C7\u09A8\u09BF\u0964 \u0986\u09AC\u09BE\u09B0 \u099A\u09C7\u09B7\u09CD\u099F\u09BE \u0995\u09B0\u09C1\u09A8\u0964' : 'Wrong password. Try again.',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final bn = ref.watch(settingsControllerProvider).languageCode == 'bn';
    final auth = ref.watch(authProvider);
    final notifier = ref.read(authProvider.notifier);

    final signUp = useState(false);
    final hide = useState(true);
    final name = useTextEditingController();
    final phone = useTextEditingController();
    final password = useTextEditingController();
    final birthDate = useState<DateTime?>(null);
    final google = GoogleAuth.instance;
    final googleStep = useState(false); // new Google user: choose a birth date

    void afterGoogle(GoogleOutcome outcome) {
      if (!context.mounted) return;
      switch (outcome) {
        case GoogleOutcome.signedIn:
          ref.read(routerProvider).go(Routes.home);
        case GoogleOutcome.needsBirthDate:
          birthDate.value = null;
          googleStep.value = true;
        case GoogleOutcome.canceled:
        case GoogleOutcome.failed:
          break; // the issue (if any) is shown below the form
      }
    }

    // Web: Google's rendered button reports sign-ins on a stream.
    final webReady = useMemoized<Future<void>?>(
      () => google.configured && google.usesRenderedButton ? google.ensureReady() : null,
    );
    final webInit = useFuture(webReady);
    useEffect(() {
      if (webReady == null) return null;
      final subs = <StreamSubscription<Object>>[
        google.webSignIns.listen((p) async => afterGoogle(await notifier.useGoogleProfile(p))),
        google.webErrors.listen((e) => afterGoogle(notifier.googleFailed(e))),
      ];
      return () {
        for (final s in subs) {
          s.cancel();
        }
      };
    }, [webReady]);

    Future<void> pickBirthDate() async {
      final now = DateTime.now();
      final picked = await showDatePicker(
        context: context,
        initialDate: birthDate.value ?? DateTime(now.year - 30),
        firstDate: DateTime(now.year - 120),
        lastDate: now,
        initialDatePickerMode: DatePickerMode.year,
        helpText: bn ? '\u099C\u09A8\u09CD\u09AE\u09A4\u09BE\u09B0\u09BF\u0996' : 'Date of birth',
      );
      if (picked != null) {
        birthDate.value = picked;
        notifier.clearIssue();
      }
    }

    final d = birthDate.value;
    final birthLabel = d == null
        ? null
        : localDigits(
            '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}',
            bn ? 'bn' : 'en',
          );

    Future<void> continueWithGoogle() async {
      FocusScope.of(context).unfocus();
      afterGoogle(await notifier.signInWithGoogle());
    }

    Future<void> finishGoogle() async {
      final router = ref.read(routerProvider);
      if (await notifier.finishGoogleSignUp(birthDate.value)) router.go(Routes.home);
    }

    Future<void> submit() async {
      FocusScope.of(context).unfocus();
      final router = ref.read(routerProvider);
      final ok = signUp.value
          ? await notifier.signUp(name: name.text, phone: phone.text, password: password.text, birthDate: birthDate.value)
          : await notifier.logIn(phone: phone.text, password: password.text);
      if (ok) router.go(Routes.home);
    }

    void switchTo(bool toSignUp) {
      if (signUp.value == toSignUp) return;
      HapticFeedback.selectionClick();
      signUp.value = toSignUp;
      notifier.clearIssue();
    }

    Widget tab(String label, bool value) {
      final on = signUp.value == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => switchTo(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? AppColors.neel : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(label, style: text.titleMedium?.copyWith(color: on ? Colors.white : AppColors.neel)),
            ),
          ),
        ),
      );
    }

    Widget birthField({String? helper}) => InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: pickBirthDate,
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: bn ? '\u099C\u09A8\u09CD\u09AE\u09A4\u09BE\u09B0\u09BF\u0996' : 'Date of birth',
              helperText: helper ??
                  (bn
                  ? '\u09B6\u09C1\u09A7\u09C1 \u0986\u09AA\u09A8\u09BE\u09B0 \u09AC\u09AF\u09BC\u09B8 \u0985\u09A8\u09C1\u09AF\u09BE\u09AF\u09BC\u09C0 \u0985\u09CD\u09AF\u09BE\u09AA \u09B8\u09BE\u099C\u09BE\u09A4\u09C7; \u098F\u0987 \u09AB\u09CB\u09A8\u09C7\u0987 \u09A5\u09BE\u0995\u09C7\u0964'
                  : 'Only used to set up the app for your age; stays on this phone.'),
              helperMaxLines: 2,
              prefixIcon: const Icon(Icons.cake_rounded),
              suffixIcon: const Icon(Icons.calendar_month_rounded),
            ),
            child: Text(
              birthLabel ?? (bn ? '\u09A4\u09BE\u09B0\u09BF\u0996 \u09AC\u09C7\u099B\u09C7 \u09A8\u09BF\u09A8' : 'Choose a date'),
              style: text.bodyLarge?.copyWith(color: birthLabel == null ? AppColors.muted : AppColors.ink),
            ),
          ),
        );

    Widget issueRow() => Semantics(
          liveRegion: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline_rounded, color: AppColors.danger),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _issueText(auth.issue!, bn),
                  style: text.bodyMedium?.copyWith(color: AppColors.dangerDeep),
                ),
              ),
            ],
          ),
        );

    // New Google user: one more step (birth date), then the account is made.
    List<Widget> googleStepView() {
      final p = notifier.pendingGoogle;
      return [
        const SizedBox(height: 32),
        Text(bn ? '\u0986\u09B0 \u098F\u0995\u099F\u09BF \u09A7\u09BE\u09AA' : 'One more step', style: text.headlineMedium),
        const SizedBox(height: 6),
        Text(
          bn ? '\u09B6\u09C7\u09B7 \u0995\u09B0\u09A4\u09C7 \u0986\u09AA\u09A8\u09BE\u09B0 \u099C\u09A8\u09CD\u09AE\u09A4\u09BE\u09B0\u09BF\u0996 \u09AC\u09C7\u099B\u09C7 \u09A8\u09BF\u09A8\u0964' : 'Choose your date of birth to finish.',
          style: text.bodySmall,
        ),
        if (p != null) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              Icon(Icons.account_circle_rounded, size: 40, color: AppColors.neel),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(p.email, style: text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        birthField(
          helper: bn
              ? '\u0986\u09AA\u09A8\u09BE\u09B0 \u09AC\u09AF\u09BC\u09B8 \u0985\u09A8\u09C1\u09AF\u09BE\u09AF\u09BC\u09C0 \u0985\u09CD\u09AF\u09BE\u09AA \u09B8\u09BE\u099C\u09BE\u09A4\u09C7\u0964 Google \u0985\u09CD\u09AF\u09BE\u0995\u09BE\u0989\u09A8\u09CD\u099F\u09C7\u09B0 \u09B8\u09BE\u09A5\u09C7 \u09B8\u0982\u09B0\u0995\u09CD\u09B7\u09BF\u09A4 \u09A5\u09BE\u0995\u09C7, \u09AF\u09BE\u09A4\u09C7 \u09A8\u09A4\u09C1\u09A8 \u09AB\u09CB\u09A8\u09C7\u0993 \u09AA\u09BE\u09A8\u0964'
              : 'Sets up the app for your age. Saved with your Google account, so a new phone gets it too.',
        ),
        if (auth.issue != null) ...[const SizedBox(height: 16), issueRow()],
        const SizedBox(height: 24),
        BigButton(
          label: bn ? '\u099A\u09BE\u09B2\u09BF\u09AF\u09BC\u09C7 \u09AF\u09BE\u09A8' : 'Continue',
          icon: Icons.check_rounded,
          busy: auth.busy,
          onPressed: finishGoogle,
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () async {
            await notifier.cancelGoogleSignUp();
            googleStep.value = false;
          },
          child: Text(bn ? '\u09AC\u09BE\u09A4\u09BF\u09B2' : 'Cancel'),
        ),
      ];
    }

    // Judges/testers: one tap into the app, no typing.
    Future<void> tryDemo(bool older) async {
      FocusScope.of(context).unfocus();
      final router = ref.read(routerProvider);
      await notifier.tryDemo(older: older);
      router.go(Routes.home);
    }

    List<Widget> demoSection() => [
          const SizedBox(height: 24),
          Text(bn ? '\u09B6\u09C1\u09A7\u09C1 \u09A6\u09C7\u0996\u09A4\u09C7 \u099A\u09BE\u09A8?' : 'Just looking?',
              style: text.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: auth.busy ? null : () => tryDemo(true),
            icon: const Icon(Icons.elderly_rounded),
            label: Text(bn ? '\u09A1\u09C7\u09AE\u09CB: \u09AC\u09AF\u09BC\u09B8\u09CD\u0995 \u09AC\u09CD\u09AF\u09AC\u09B9\u09BE\u09B0\u0995\u09BE\u09B0\u09C0 (\u09EC\u09EB)' : 'Demo: older user (65)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: auth.busy ? null : () => tryDemo(false),
            icon: const Icon(Icons.person_rounded),
            label: Text(bn ? '\u09A1\u09C7\u09AE\u09CB: \u09A4\u09B0\u09C1\u09A3 \u09AC\u09CD\u09AF\u09AC\u09B9\u09BE\u09B0\u0995\u09BE\u09B0\u09C0 (\u09E8\u09EB)' : 'Demo: younger user (25)'),
          ),
        ];

    // "or Continue with Google", shown only when the build has a client ID.
    List<Widget> googleSection() {
      if (!google.configured) return const [];
      final Widget button;
      if (google.usesRenderedButton) {
        // Web: only Google's own button may start the sign-in.
        button = webInit.hasError
            ? Text(_issueText(AuthIssue.googleNotSetUp, bn), style: text.bodySmall, textAlign: TextAlign.center)
            : webInit.connectionState == ConnectionState.done
                ? LayoutBuilder(
                    builder: (context, c) => Center(child: googleRenderedButton(bangla: bn, width: c.maxWidth)),
                  )
                : const SizedBox(height: 44);
      } else {
        button = GoogleSignInButton(
          label: bn ? 'Google \u09A6\u09BF\u09AF\u09BC\u09C7 \u099A\u09BE\u09B2\u09BF\u09AF\u09BC\u09C7 \u09AF\u09BE\u09A8' : 'Continue with Google',
          busy: auth.busy,
          onPressed: continueWithGoogle,
        );
      }
      return [
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(bn ? '\u0985\u09A5\u09AC\u09BE' : 'or', style: text.bodySmall),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 20),
        button,
        const SizedBox(height: 8),
        Text(
          bn
              ? '\u0986\u09AA\u09A8\u09BE\u09B0 \u09A8\u09BE\u09AE \u0993 \u0987\u09AE\u09C7\u0987\u09B2 \u098F\u0987 \u09AB\u09CB\u09A8\u09C7\u0987 \u09A5\u09BE\u0995\u09C7\u0964 \u09A8\u09A4\u09C1\u09A8 \u09AB\u09CB\u09A8\u09C7 \u09B8\u09BE\u0987\u09A8 \u0987\u09A8\u09C7\u09B0 \u099C\u09A8\u09CD\u09AF \u0986\u09AE\u09BE\u09A6\u09C7\u09B0 \u09B8\u09BE\u09B0\u09CD\u09AD\u09BE\u09B0\u09C7 \u09B6\u09C1\u09A7\u09C1 \u0986\u09AA\u09A8\u09BE\u09B0 \u099C\u09A8\u09CD\u09AE\u09A4\u09BE\u09B0\u09BF\u0996 \u09B0\u09BE\u0996\u09BE \u09B9\u09AF\u09BC\u0964'
              : 'Your name and email stay on this phone. Our server keeps only your date of birth, so you can sign in on a new phone.',
          style: text.bodySmall,
          textAlign: TextAlign.center,
        ),
      ];
    }

    return Scaffold(
      body: SafeArea(
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              const Row(children: [ShieldMark(), Spacer(), LanguageToggle()]),
              if (googleStep.value)
                ...googleStepView()
              else ...[
              const SizedBox(height: 32),
              Text(
                signUp.value ? (bn ? '\u09A8\u09A4\u09C1\u09A8 \u0985\u09CD\u09AF\u09BE\u0995\u09BE\u0989\u09A8\u09CD\u099F \u0996\u09C1\u09B2\u09C1\u09A8' : 'Create your account') : (bn ? '\u0986\u09AC\u09BE\u09B0 \u09B8\u09CD\u09AC\u09BE\u0997\u09A4\u09AE' : 'Welcome back'),
                style: text.headlineMedium,
              ),
              const SizedBox(height: 6),
              Text(
                bn ? '\u0985\u09CD\u09AF\u09BE\u0995\u09BE\u0989\u09A8\u09CD\u099F\u099F\u09BF \u09B6\u09C1\u09A7\u09C1 \u098F\u0987 \u09AB\u09CB\u09A8\u09C7 \u09B8\u0982\u09B0\u0995\u09CD\u09B7\u09BF\u09A4 \u09A5\u09BE\u0995\u09C7\u0964' : 'Your account is saved on this phone only.',
                style: text.bodySmall,
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.paper,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.neel, width: 2),
                ),
                child: Row(children: [tab(bn ? '\u09B2\u0997 \u0987\u09A8' : 'Log in', false), tab(bn ? '\u09B8\u09BE\u0987\u09A8 \u0986\u09AA' : 'Sign up', true)]),
              ),
              const SizedBox(height: 24),
              if (signUp.value) ...[
                TextField(
                  controller: name,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  onChanged: (_) => notifier.clearIssue(),
                  decoration: InputDecoration(
                    labelText: bn ? '\u0986\u09AA\u09A8\u09BE\u09B0 \u09A8\u09BE\u09AE' : 'Your name',
                    prefixIcon: const Icon(Icons.person_rounded),
                  ),
                ),
                const SizedBox(height: 16),
                birthField(),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumber],
                onChanged: (_) => notifier.clearIssue(),
                decoration: InputDecoration(
                  labelText: bn ? '\u09AE\u09CB\u09AC\u09BE\u0987\u09B2 \u09A8\u09AE\u09CD\u09AC\u09B0' : 'Mobile number',
                  hintText: '01XXXXXXXXX',
                  prefixIcon: const Icon(Icons.phone_rounded),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: password,
                obscureText: hide.value,
                textInputAction: TextInputAction.done,
                autofillHints: [signUp.value ? AutofillHints.newPassword : AutofillHints.password],
                onChanged: (_) => notifier.clearIssue(),
                onSubmitted: (_) => submit(),
                decoration: InputDecoration(
                  labelText: bn ? '\u09AA\u09BE\u09B8\u0993\u09AF\u09BC\u09BE\u09B0\u09CD\u09A1' : 'Password',
                  helperText: signUp.value ? (bn ? '\u0995\u09AE\u09AA\u0995\u09CD\u09B7\u09C7 \u09EC \u0985\u0995\u09CD\u09B7\u09B0' : 'At least 6 characters') : null,
                  prefixIcon: const Icon(Icons.lock_rounded),
                  suffixIcon: IconButton(
                    tooltip: hide.value ? (bn ? '\u09AA\u09BE\u09B8\u0993\u09AF\u09BC\u09BE\u09B0\u09CD\u09A1 \u09A6\u09C7\u0996\u09C1\u09A8' : 'Show password') : (bn ? '\u09AA\u09BE\u09B8\u0993\u09AF\u09BC\u09BE\u09B0\u09CD\u09A1 \u09B2\u09C1\u0995\u09BE\u09A8' : 'Hide password'),
                    onPressed: () => hide.value = !hide.value,
                    icon: Icon(hide.value ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                  ),
                ),
              ),
              if (auth.issue != null) ...[const SizedBox(height: 16), issueRow()],
              const SizedBox(height: 24),
              BigButton(
                label: signUp.value ? (bn ? '\u0985\u09CD\u09AF\u09BE\u0995\u09BE\u0989\u09A8\u09CD\u099F \u0996\u09C1\u09B2\u09C1\u09A8' : 'Create account') : (bn ? '\u09B2\u0997 \u0987\u09A8 \u0995\u09B0\u09C1\u09A8' : 'Log in'),
                icon: signUp.value ? Icons.person_add_rounded : Icons.login_rounded,
                busy: auth.busy,
                onPressed: submit,
              ),
              ...googleSection(),
              ...demoSection(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}