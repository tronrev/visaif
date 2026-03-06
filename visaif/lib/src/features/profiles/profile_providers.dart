import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:Visaif/src/features/profiles/profile.dart';
import 'package:Visaif/src/features/profiles/profile_repository.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError();
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return SharedPrefsProfileRepository(prefs);
});

final profilesProvider =
    StateNotifierProvider<ProfilesController, List<PassportProfile>>((ref) {
  final repo = ref.read(profileRepositoryProvider);
  return ProfilesController(repo);
});

final activeProfileIdProvider = StateProvider<String?>((ref) {
  final profiles = ref.read(profileRepositoryProvider).list();
  return profiles.isNotEmpty ? profiles.first.id : null;
});

class ProfilesController extends StateNotifier<List<PassportProfile>> {
  ProfilesController(this._repo) : super(_repo.list());

  final ProfileRepository _repo;

  Future<void> add(PassportProfile profile) async {
    await _repo.add(profile);
    state = _repo.list();
  }

  Future<void> addPhoneNumber(String id, String phoneNumber) async {
    await _repo.addPhoneNumber(id, phoneNumber);
    state = _repo.list();
  }

  Future<void> remove(String id) async {
    await _repo.delete(id);
    state = _repo.list();
  }
}
