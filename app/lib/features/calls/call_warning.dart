import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/config/app_config.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Incoming-call warning (Android 10+, beta).
///
/// ScamShield asks to become the phone's "Caller ID & spam" app. For each
/// incoming call, Android gives the number to ScamShieldCallScreeningService
/// (Kotlin), which lets the call ring as normal, looks the number up on the
/// backend, and shows a warning notification if 3+ different people reported
/// it. It never blocks, rejects or records a call.
abstract final class CallWarning {
  static const _channel = MethodChannel('scamshield/calls');

  // Read by the Kotlin service from FlutterSharedPreferences ("flutter." + key).
  static const enabledKey = 'calls.enabled';
  static const apiUrlKey = 'calls.apiUrl';

  static bool get platformSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<({bool supported, bool held})> status() async {
    if (!platformSupported) return (supported: false, held: false);
    try {
      final m = await _channel.invokeMapMethod<String, bool>('status') ?? const {};
      return (supported: m['supported'] ?? false, held: m['enabled'] ?? false);
    } catch (_) {
      return (supported: false, held: false);
    }
  }

  /// The backend address the Kotlin service calls (same as the app's API_URL).
  static Future<void> syncConfig() =>
      getIt<SharedPreferences>().setString(apiUrlKey, getIt<AppConfig>().baseUrl);

  /// Asks Android for the call screening role (and notification permission).
  static Future<bool> enable() async {
    await syncConfig();
    var held = false;
    try {
      final m = await _channel.invokeMapMethod<String, bool>('enable') ?? const {};
      held = m['enabled'] ?? false;
    } catch (_) {}
    await getIt<SharedPreferences>().setBool(enabledKey, held);
    return held;
  }

  static Future<void> disable() => getIt<SharedPreferences>().setBool(enabledKey, false);
}

/// Settings tile: "Warn me when a reported number calls". Android only.
class CallWarningTile extends HookConsumerWidget {
  const CallWarningTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bn = ref.watch(settingsControllerProvider).languageCode == 'bn';
    final text = Theme.of(context).textTheme;
    final on = useState(false);
    final supported = useState(true);

    useEffect(() {
      if (!CallWarning.platformSupported) return null;
      CallWarning.status().then((s) {
        if (!context.mounted) return;
        supported.value = s.supported;
        on.value = s.held && (getIt<SharedPreferences>().getBool(CallWarning.enabledKey) ?? false);
        if (on.value) CallWarning.syncConfig();
      });
      return null;
    }, const []);

    if (!CallWarning.platformSupported) return const SizedBox.shrink();

    Future<void> toggle(bool value) async {
      final messenger = ScaffoldMessenger.of(context);
      if (!value) {
        await CallWarning.disable();
        on.value = false;
        return;
      }
      final held = await CallWarning.enable();
      if (!context.mounted) return;
      on.value = held;
      if (!held) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(bn
                ? '\u099A\u09BE\u09B2\u09C1 \u09B9\u09AF\u09BC\u09A8\u09BF\u0964 \u09AB\u09CB\u09A8\u09C7\u09B0 \u09B8\u09C7\u099F\u09BF\u0982\u09B8\u09C7 ScamShield-\u0995\u09C7 "\u0995\u09B2\u09BE\u09B0 \u0986\u0987\u09A1\u09BF \u0993 \u09B8\u09CD\u09AA\u09CD\u09AF\u09BE\u09AE" \u0985\u09CD\u09AF\u09BE\u09AA \u09B9\u09BF\u09B8\u09C7\u09AC\u09C7 \u09AC\u09C7\u099B\u09C7 \u09A8\u09BF\u09A8\u0964'
                : 'Not turned on. In phone settings, choose ScamShield as the "Caller ID & spam" app.'),
          ),
        );
      }
    }

    return Material(
      color: AppColors.paper,
      borderRadius: BorderRadius.circular(20),
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        secondary: Icon(Icons.phone_callback_rounded, size: 34, color: AppColors.neel),
        title: Text(
          bn ? '\u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09BE \u09A8\u09AE\u09CD\u09AC\u09B0 \u0995\u09B2 \u09A6\u09BF\u09B2\u09C7 \u09B8\u09A4\u09B0\u09CD\u0995 \u0995\u09B0\u09C1\u09A8 (\u09AC\u09BF\u099F\u09BE)' : 'Warn me when a reported number calls (beta)',
          style: text.titleMedium,
        ),
        subtitle: Text(
          supported.value
              ? (bn
                  ? '\u0985\u09CD\u09AF\u09BE\u09A8\u09CD\u09A1\u09CD\u09B0\u09AF\u09BC\u09C7\u09A1 \u09E7\u09E6+\u0964 \u0995\u09B2 \u0995\u0996\u09A8\u09CB \u09AC\u09CD\u09B2\u0995 \u09AC\u09BE \u09B0\u09C7\u0995\u09B0\u09CD\u09A1 \u0995\u09B0\u09BE \u09B9\u09AF\u09BC \u09A8\u09BE; \u09B6\u09C1\u09A7\u09C1 \u09A8\u09CB\u099F\u09BF\u09AB\u09BF\u0995\u09C7\u09B6\u09A8 \u09A6\u09C7\u0996\u09BE\u09AF\u09BC\u0964'
                  : 'Android 10+. Calls are never blocked or recorded; you only get a notification.')
              : (bn ? '\u098F\u0987 \u09AB\u09CB\u09A8\u09C7 \u099A\u09BE\u09B2\u09C1 \u0995\u09B0\u09BE \u09AF\u09BE\u09AC\u09C7 \u09A8\u09BE (\u0985\u09CD\u09AF\u09BE\u09A8\u09CD\u09A1\u09CD\u09B0\u09AF\u09BC\u09C7\u09A1 \u09E7\u09E6 \u09AC\u09BE \u09A8\u09A4\u09C1\u09A8 \u09B2\u09BE\u0997\u09AC\u09C7)\u0964' : 'Not available on this phone (needs Android 10 or newer).'),
          style: text.bodySmall,
        ),
        value: on.value,
        onChanged: supported.value ? toggle : null,
      ),
    );
  }
}