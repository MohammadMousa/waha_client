import 'package:flutter/foundation.dart';

import '../models/user_profile.dart';
import '../services/api_client.dart';
import 'auth_service.dart';

/// The signed-in person's name and picture, shared by the header, the account
/// sheet and Settings so a change shows everywhere at once.
class ProfileService extends ChangeNotifier {
  UserProfile? _profile;
  String? _token; // whose profile is held or being loaded

  /// Null when signed out or not loaded yet.
  UserProfile? get profile => _token == authService.token ? _profile : null;

  /// Full name, else a username that reads as a name (not a phone number).
  String? get initialSource {
    final user = authService.username ?? '';
    return profile?.fullName ??
        (RegExp(r'^[^0-9+]').hasMatch(user) ? user : null);
  }

  /// Loads once per login; cheap to call from build. [refresh] asks again.
  Future<void> load(ApiClient api, {bool refresh = false}) async {
    final token = authService.token;
    if (token == null || (token == _token && !refresh)) return;
    if (token != _token) _profile = null;
    _token = token;
    try {
      final loaded = await api.getProfile(token);
      if (token == authService.token) apply(loaded);
    } catch (_) {
      // Try again the next time it is asked for.
      if (_token == token && _profile == null) _token = null;
    }
  }

  void apply(UserProfile profile) {
    _token = authService.token;
    _profile = profile;
    notifyListeners();
  }
}

final profileService = ProfileService();
