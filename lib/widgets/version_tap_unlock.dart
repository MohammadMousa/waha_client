import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../services/app_info.dart';
import '../state/permission_service.dart';

/// The version line. Tapping it 7 times turns developer options on.
class VersionTapUnlock extends StatefulWidget {
  const VersionTapUnlock({super.key});

  @override
  State<VersionTapUnlock> createState() => _VersionTapUnlockState();
}

class _VersionTapUnlockState extends State<VersionTapUnlock> {
  static const _needed = 7;
  int _taps = 0;
  DateTime? _last;

  void _onTap() {
    final permissions = context.read<PermissionService>();
    if (permissions.canOpenDevTools) return;
    final now = DateTime.now();
    if (_last == null || now.difference(_last!) > const Duration(seconds: 3)) {
      _taps = 0;
    }
    _last = now;
    _taps++;
    final left = _needed - _taps;
    if (left > 3) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(left > 0 ? l10n.devTapsLeft(left) : l10n.devEnabled),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ));
    if (left <= 0) {
      _taps = 0;
      permissions.setDevToolsUnlocked(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: _onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            '${AppLocalizations.of(context)!.versionLabel(AppInfo.version)} (${AppInfo.buildNumber})',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
