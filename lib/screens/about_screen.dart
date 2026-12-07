import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';
import '../widgets/settings_group.dart';
import '../widgets/version_tap_unlock.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    Widget value(IconData icon, String label) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                children: [
                  Icon(icon, color: scheme.primary),
                  const SizedBox(height: 6),
                  Text(label,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 12)),
                ],
              ),
            ),
          ),
        );

    Widget link(IconData icon, String label) => SettingsRow(
        icon: icon, label: label, onTap: () => showNotImplemented(context));

    return Scaffold(
      appBar: AppBar(title: Text(l10n.aboutTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Image.asset('assets/images/logo.png',
                        width: 128, height: 128),
                  ),
                ),
                const SizedBox(height: 12),
                Text(l10n.appTitle,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(l10n.aboutDescription,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 18),
                Row(children: [
                  value(Icons.eco_outlined, l10n.aboutFresh),
                  const SizedBox(width: 8),
                  value(Icons.bolt_outlined, l10n.aboutFast),
                  const SizedBox(width: 8),
                  value(Icons.lock_outline, l10n.aboutSecure),
                ]),
                const SizedBox(height: 12),
                SettingsGroup(children: [
                  link(Icons.description_outlined, l10n.aboutTerms),
                  link(Icons.privacy_tip_outlined, l10n.aboutPrivacy),
                  link(Icons.star_outline, l10n.rateApp),
                  link(Icons.mail_outline, l10n.aboutContact),
                ]),
                const SizedBox(height: 12),
                const VersionTapUnlock(),
                Text('© ${DateTime.now().year} Waha',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 11, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
