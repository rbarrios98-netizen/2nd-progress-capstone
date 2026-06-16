import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/title.dart';
import '../services/api_service.dart';
import 'providers.dart';

class TitlesNotifier extends StateNotifier<List<TitleModel>> {
  final ApiService _api;
  final String? studentId;

  TitlesNotifier(this._api, this.studentId) : super([]) {
    if (studentId != null) fetchTitles();
  }

  Future<void> fetchTitles() async {
    try {
      final list = await _api.fetchTitlesByStudent(studentId);
      state = list;
    } catch (e) {
      // ignore errors for now; UI can show empty state
    }
  }

  Future<TitleModel?> createTitle(String titleName) async {
    try {
      final uid = studentId;
      if (uid == null) return null;
      final created = await _api.createTitle(titleName: titleName, studentId: uid);
      state = [created, ...state];
      return created;
    } catch (e) {
      return null;
    }
  }
}

final titlesNotifierProvider = StateNotifierProvider.family<TitlesNotifier, List<TitleModel>, String?>((ref, uid) {
  final api = ref.read(apiServiceProvider);
  return TitlesNotifier(api, uid);
});
