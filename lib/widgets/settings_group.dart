import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';

/// "Not implemented yet", for rows whose feature does not exist so far.
void showNotImplemented(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(AppLocalizations.of(context)!.notImplemented),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
}

/// A card of rows with an optional heading.
class SettingsGroup extends StatelessWidget {
  final String? title;
  final List<Widget> children;
  const SettingsGroup({super.key, this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 4),
                child: Text(title!,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// One row: tinted icon, label, and either a chevron or a [control]. A wide
/// control drops under the label on a narrow card.
class SettingsRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Widget? control;
  final bool destructive;

  const SettingsRow({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.control,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = destructive ? scheme.error : null;
    final head = Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon,
              size: 19, color: color ?? scheme.onPrimaryContainer),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: TextStyle(color: color))),
      ],
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: LayoutBuilder(
          builder: (context, box) {
            if (control == null) {
              return Row(children: [
                Expanded(child: head),
                if (onTap != null && !destructive)
                  Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
              ]);
            }
            if (box.maxWidth < 380 && control is! Switch) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  head,
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.only(start: 48, top: 6),
                    child: control,
                  ),
                ],
              );
            }
            return Row(children: [Expanded(child: head), control!]);
          },
        ),
      ),
    );
  }
}
