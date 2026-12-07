import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../services/app_info.dart';
import '../services/local_prefs.dart';
import '../state/auth_service.dart';
import '../state/browsing_mode_service.dart';
import '../state/locale_service.dart';
import '../state/permission_service.dart';
import '../state/profile_service.dart';
import '../state/simulator_service.dart';
import '../state/store_config_service.dart';
import '../state/theme_service.dart';
import 'sessions_screen.dart';
import '../widgets/dev_tool_cards.dart';
import '../widgets/server_connection_panel.dart';
import '../widgets/settings_group.dart';
import '../widgets/my_avatar.dart';
import '../widgets/version_tap_unlock.dart';
import '../widgets/waha_bottom_nav.dart';

/// Version, build and session details as plain text, for the Settings
/// developer section and for pasting into a bug report.
String sessionInfoText() {
  final username = authService.username ?? '—';
  final storeSlug = storeConfigService.storeSlug ?? '—';
  final host = AppConfig.apiBaseUrlLabel;
  final mode = browsingModeService.mode.name;
  final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
  final screen = view == null
      ? '—'
      : '${view.physicalSize.width.round()}x${view.physicalSize.height.round()} px '
          '@ ${view.devicePixelRatio.toStringAsFixed(2)}x = '
          '${(view.physicalSize.width / view.devicePixelRatio).round()}x'
          '${(view.physicalSize.height / view.devicePixelRatio).round()} dp';
  return 'user:    $username\n'
      'store:   $storeSlug\n'
      'host:    $host\n'
      'mode:    $mode\n'
      'screen:  $screen\n'
      'version: ${AppInfo.version}\n'
      'build:   ${AppInfo.buildNumber}\n'
      'built:   ${AppInfo.buildTime}';
}

Future<void> showSessionInfoDialog(BuildContext context) async {
  final text = sessionInfoText();
  var copied = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: const Text('Session info'),
        content: SingleChildScrollView(
          child: SelectableText(
            text,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              setDialogState(() => copied = true);
            },
            child: Text(copied ? 'Copied' : 'Copy'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
  );
}

/// Settings for the customer: account, preferences, notifications, privacy
/// and help, in two columns on a wide screen. Developer options follow at the
/// end once unlocked from the version line.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    profileService.load(context.read<ApiClient>(), refresh: true);
  }

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    final api = context.read<ApiClient>();
    final navigator = Navigator.of(context);
    await authService.logout(api);
    authService.resolveDefaultStore(api); // fire-and-forget
    navigator.pushNamedAndRemoveUntil(Routes.landing, (r) => false);
  }

  void _open(String route) => Navigator.of(context).pushNamed(route);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    context.watch<AuthService>();
    final developer = context.watch<PermissionService>().canOpenDevTools;
    // Shopping mode offers no account screens (see the route guard).
    final account =
        context.watch<BrowsingModeService>().mode != BrowsingMode.shopping;
    final loggedIn = authService.isLoggedIn;
    final locale = context.watch<LocaleService>().locale;
    final themeMode = context.watch<ThemeService>().mode;
    final shipping = LocalPrefs.defaultShippingMethod ?? 'PICKUP';

    SettingsRow soon(IconData icon, String label) => SettingsRow(
        icon: icon, label: label, onTap: () => showNotImplemented(context));
    SettingsRow toggle(IconData icon, String label) => SettingsRow(
          icon: icon,
          label: label,
          onTap: () => showNotImplemented(context),
          control: Switch(
              value: false, onChanged: (_) => showNotImplemented(context)),
        );

    final groups = <Widget>[
      if (account)
        SettingsGroup(title: l10n.settingsAccount, children: [
          if (loggedIn) ...[
            SettingsRow(
                icon: Icons.location_on_outlined,
                label: l10n.addressesTitle,
                onTap: () => _open(Routes.addresses)),
            SettingsRow(
                icon: Icons.receipt_long_outlined,
                label: l10n.navOrders,
                onTap: () => _open(Routes.orders)),
            soon(Icons.credit_card_outlined, l10n.settingsPaymentMethods),
            SettingsRow(
                icon: Icons.devices_outlined,
                label: l10n.sessionsTitle,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const SessionsScreen()))),
          ],
          SettingsRow(
              icon: Icons.storefront_outlined,
              label: l10n.profileChangeStore,
              onTap: () => _open(Routes.storePicker)),
        ]),
      SettingsGroup(title: l10n.settingsPreferences, children: [
        SettingsRow(
          icon: Icons.language_outlined,
          label: l10n.settingsLanguage,
          control: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'en', label: Text('English')),
              ButtonSegment(value: 'ar', label: Text('العربية')),
            ],
            selected: {locale.languageCode},
            onSelectionChanged: (s) => localeService.setLocale(Locale(s.first)),
          ),
        ),
        SettingsRow(
          icon: Icons.contrast,
          label: l10n.settingsAppearance,
          control: SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                  value: ThemeMode.light,
                  icon: const Icon(Icons.light_mode_outlined),
                  tooltip: l10n.themeLight),
              ButtonSegment(
                  value: ThemeMode.system, label: Text(l10n.themeAuto)),
              ButtonSegment(
                  value: ThemeMode.dark,
                  icon: const Icon(Icons.dark_mode_outlined),
                  tooltip: l10n.themeDark),
            ],
            selected: {themeMode},
            onSelectionChanged: (s) => themeService.setMode(s.first),
          ),
        ),
        if (account)
          SettingsRow(
            icon: Icons.local_shipping_outlined,
            label: l10n.settingsDefaultMethod,
            control: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: 'PICKUP', label: Text(l10n.shipPickup)),
                ButtonSegment(
                    value: 'FREE_SHIPPING',
                    label: Text(l10n.settingsDelivery)),
              ],
              selected: {shipping},
              onSelectionChanged: (s) async {
                await LocalPrefs.setDefaultShippingMethod(s.first);
                if (mounted) setState(() {});
              },
            ),
          ),
      ]),
      SettingsGroup(title: l10n.settingsNotifications, children: [
        toggle(Icons.inventory_2_outlined, l10n.notifyOrders),
        toggle(Icons.local_offer_outlined, l10n.notifyOffers),
        toggle(Icons.shopping_bag_outlined, l10n.notifyCart),
      ]),
      if (account && loggedIn)
        SettingsGroup(title: l10n.settingsPrivacy, children: [
          toggle(Icons.fingerprint, l10n.settingsBiometric),
          soon(Icons.download_outlined, l10n.settingsDownloadData),
          SettingsRow(
              icon: Icons.delete_outline,
              label: l10n.settingsDeleteAccount,
              destructive: true,
              onTap: () => showNotImplemented(context)),
        ]),
      SettingsGroup(title: l10n.settingsHelp, children: [
        soon(Icons.support_agent_outlined, l10n.settingsSupport),
        soon(Icons.help_outline, l10n.settingsFaq),
        soon(Icons.star_outline, l10n.rateApp),
        if (account)
          SettingsRow(
              icon: Icons.info_outline,
              label: l10n.aboutTitle,
              onTap: () => _open(Routes.about)),
      ]),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navSettings)),
      // Shopping mode reaches Settings from the dev tools, without tabs.
      bottomNavigationBar: account
          ? const WahaBottomNav(current: BottomNavTab.account)
          : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 900;
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 1040 : 640),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (account) ...[
                      _profileCard(l10n, loggedIn, account),
                      const SizedBox(height: 12),
                    ],
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var column = 0; column < 2; column++) ...[
                            if (column == 1) const SizedBox(width: 12),
                            Expanded(
                              child: Column(children: [
                                for (var i = column; i < groups.length; i += 2)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: groups[i],
                                  ),
                              ]),
                            ),
                          ],
                        ],
                      )
                    else
                      for (final group in groups) ...[
                        group,
                        const SizedBox(height: 12),
                      ],
                    if (loggedIn && account)
                      Center(
                        child: OutlinedButton(
                          onPressed: _loggingOut ? null : _logout,
                          child: Text(l10n.profileLogout),
                        ),
                      ),
                    const SizedBox(height: 8),
                    const VersionTapUnlock(),
                    if (developer) const _DeveloperSection(),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _profileCard(AppLocalizations l10n, bool loggedIn, bool account) {
    final name = context.watch<ProfileService>().profile?.fullName;
    final title = loggedIn
        ? (name ?? authService.username ?? '')
        : l10n.profileGuestMessage;
    return Card(
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: const MyAvatar(),
        title: Text(title,
            style: loggedIn
                ? const TextStyle(fontWeight: FontWeight.w700)
                : const TextStyle(fontSize: 13)),
        subtitle: loggedIn && name != null && authService.username != null
            ? Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(authService.username!,
                    textDirection: TextDirection.ltr),
              )
            : null,
        onTap: loggedIn && account ? () => _open(Routes.profile) : null,
        trailing: loggedIn
            ? (account ? const Icon(Icons.chevron_right) : null)
            : FilledButton(
                onPressed: () => _open(Routes.login),
                child: Text(l10n.profileLogin),
              ),
      ),
    );
  }
}

/// Everything that used to be the whole Settings screen. English only, like
/// the rest of the developer tools.
class _DeveloperSection extends StatelessWidget {
  const _DeveloperSection();

  Future<void> _turnOff(BuildContext context) async {
    final sim = context.read<SimulatorService>();
    final permissions = context.read<PermissionService>();
    sim.hideDevTools();
    sim.saveFooterVisibility(false);
    await permissions.setDevToolsUnlocked(false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 32),
        Text('Developer options',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        SettingsGroup(children: [
          SettingsRow(
              icon: Icons.error_outline,
              label: 'Session info',
              onTap: () => showSessionInfoDialog(context)),
        ]),
        const SizedBox(height: 12),
        const ServerConnectionPanel(),
        const SizedBox(height: 12),
        const DeveloperToolsCard(),
        const SizedBox(height: 12),
        const SimulatorsCard(),
        const SizedBox(height: 12),
        const ScanOptionsCard(),
        const SizedBox(height: 12),
        const LandingPagesCard(),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => _turnOff(context),
          child: const Text('Turn off developer options'),
        ),
      ],
    );
  }
}
