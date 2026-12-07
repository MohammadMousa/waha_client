import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config/app_config.dart';

/// The person's picture, or their initial when there is none.
class UserAvatar extends StatelessWidget {
  final int? resourceId;
  final String? name;
  final double radius;

  const UserAvatar(
      {super.key, required this.resourceId, this.name, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = name?.trim() ?? '';
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      foregroundImage: resourceId == null
          ? null
          : CachedNetworkImageProvider(
              '${AppConfig.apiBaseUrl}/api/resources/$resourceId'),
      child: initial.isEmpty
          ? Icon(Icons.person_outline, size: radius)
          : Text(initial.characters.first.toUpperCase(),
              style: TextStyle(fontSize: radius * 0.8)),
    );
  }
}
