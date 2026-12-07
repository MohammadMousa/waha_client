import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_client.dart';
import '../state/auth_service.dart';
import '../state/profile_service.dart';
import 'user_avatar.dart';

/// The current user's avatar; a person icon for a visitor.
class MyAvatar extends StatelessWidget {
  final double radius;
  const MyAvatar({super.key, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    context.watch<AuthService>(); // login and logout
    final api = context.read<ApiClient>();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => profileService.load(api));
    return ListenableBuilder(
      listenable: profileService,
      builder: (_, __) => UserAvatar(
        radius: radius,
        resourceId: profileService.profile?.avatarResourceId,
        name: authService.isLoggedIn ? profileService.initialSource : null,
      ),
    );
  }
}
