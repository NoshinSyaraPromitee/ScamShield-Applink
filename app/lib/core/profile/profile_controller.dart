import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/core/storage/pref_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The age the user typed on first launch (null until answered).
/// It decides the look: see lookForAge in app_colors.dart.
final profileProvider = NotifierProvider<ProfileController, int?>(ProfileController.new);

class ProfileController extends Notifier<int?> {
  SharedPreferences get _prefs => getIt<SharedPreferences>();

  @override
  int? build() => _prefs.getInt(PrefKeys.age);

  Future<void> setAge(int age) async {
    await _prefs.setInt(PrefKeys.age, age);
    state = age;
  }
}