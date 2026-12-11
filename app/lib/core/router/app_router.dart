import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/core/router/routes.dart';
import 'package:scamshield/core/storage/pref_keys.dart';
import 'package:scamshield/features/auth/presentation/auth_screen.dart';
import 'package:scamshield/features/emergency/presentation/screens/emergency_screen.dart';
import 'package:scamshield/features/family_guard/presentation/screens/family_guard_screen.dart';
import 'package:scamshield/features/home/presentation/screens/home_screen.dart';
import 'package:scamshield/features/pay_check/presentation/pay_check_screen.dart';
import 'package:scamshield/features/scan/presentation/screens/result_screen.dart';
import 'package:scamshield/features/scan/presentation/screens/scan_screen.dart';
import 'package:scamshield/features/settings/presentation/screens/settings_screen.dart';
import 'package:scamshield/features/simulator/presentation/screens/simulator_screen.dart';
import 'package:scamshield/features/welcome/presentation/age_screen.dart';
import 'package:scamshield/features/welcome/presentation/welcome_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:scamshield/core/router/routes.dart';

part 'app_router.g.dart';

@Riverpod(keepAlive: true)
GoRouter router(Ref ref) {
  return GoRouter(
    initialLocation: Routes.home,
    // First launch: log in / sign up (birth date sets the look) -> welcome
    // guide -> Home. The age question only shows for an account without a
    // birth date.
    redirect: (context, state) {
      final prefs = getIt<SharedPreferences>();
      final loc = state.matchedLocation;
      final signedIn = prefs.getString(PrefKeys.authSession) != null;
      if (!signedIn) return loc == Routes.auth ? null : Routes.auth;
      if (loc == Routes.auth) return Routes.home;
      if (prefs.getInt(PrefKeys.age) == null) return loc == Routes.age ? null : Routes.age;
      final seen = prefs.getBool(PrefKeys.seenWelcome) ?? false;
      return (!seen && loc == Routes.home) ? Routes.welcome : null;
    },
    routes: [
      _route(Routes.home, (_) => const HomeScreen()),
      _route(Routes.scan, (state) => ScanScreen(initialText: state.extra as String?)),
      _route(Routes.checkCall, (_) => const ScanScreen(forCall: true)),
      _route(Routes.result, (_) => const ResultScreen()),
      _route(Routes.simulator, (_) => const SimulatorScreen()),
      _route(Routes.emergency, (_) => const EmergencyScreen()),
      _route(Routes.family, (_) => const FamilyGuardScreen()),
      _route(Routes.settings, (_) => const SettingsScreen()),
      _route(Routes.payCheck, (_) => const PayCheckScreen()),
      _route(Routes.welcome, (_) => const WelcomeScreen()),
      _route(Routes.age, (_) => const AgeScreen()),
      _route(Routes.auth, (_) => const AuthScreen()),
    ],
  );
}

/// Calm fade-and-rise transition; instant when the phone asks for reduced motion.
GoRoute _route(String path, Widget Function(GoRouterState state) build) {
  return GoRoute(
    path: path,
    pageBuilder: (context, state) => CustomTransitionPage<void>(
      key: state.pageKey,
      child: build(state),
      transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 320),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}