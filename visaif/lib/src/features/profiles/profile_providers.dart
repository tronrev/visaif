import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:visaif/src/features/profiles/profile.dart';
import 'package:visaif/src/features/profiles/profile_repository.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return InMemoryProfileRepository();
});

final profilesProvider = StateNotifierProvider<ProfilesController, List<PassportProfile>>((ref) {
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

  void add(PassportProfile profile) {
    _repo.add(profile);
    state = _repo.list();
  }

  void addPhoneNumber(String id, String phoneNumber) {
    _repo.addPhoneNumber(id, phoneNumber);
    state = _repo.list();
  }

  void remove(String id) {
    _repo.delete(id);
    state = _repo.list();
  }
}
