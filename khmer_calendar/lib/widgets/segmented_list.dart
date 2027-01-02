import 'package:flutter/material.dart';

import '../theme.dart';

export 'sheet_kit.dart' show SectionLabel;

class SegmentedGroup extends StatelessWidget {
  const SegmentedGroup({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Center(
      child: ConstrainedBox(
        constraints: listBoxConstraints(),
        child: Padding(
          padding: padding,
          child: Column(
            children: [
              for (final child in children) Material(type: MaterialType.transparency, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class SegmentedTile extends StatelessWidget {
  const SegmentedTile({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.selected = false,
    this.dim = false,
  });

  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final bool selected;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final titleColor = (danger ? cs.error : cs.onSurface).withValues(alpha: dim ? 0.38 : 1);
    final subColor = Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      minVerticalPadding: 8,
      leading: leading == null ? null : (dim ? Opacity(opacity: 0.45, child: leading!) : leading),
      selected: selected,
      title: Text(
        title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: titleColor, fontSize: 16, fontWeight: FontWeight.w500),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: subColor),
            ),
      trailing: trailing == null ? null : (dim ? Opacity(opacity: 0.45, child: trailing!) : trailing),
      onTap: onTap,
    );
  }
}

class SegmentedSwitch extends StatelessWidget {
  const SegmentedSwitch({
    super.key,
    this.icon,
    this.leading,
    this.iconColor,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.compact = false,
  });

  final IconData? icon;
  final Widget? leading;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      dense: compact,
      contentPadding: compact
          ? const EdgeInsets.fromLTRB(16, 4, 12, 4)
          : const EdgeInsets.fromLTRB(20, 8, 16, 8),
      secondary: leading ?? (icon == null ? null : Icon(icon, size: 24, color: iconColor)),
      title: Text(
        title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: compact ? 15 : 16,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black,
              ),
            ),
      value: value,
      onChanged: onChanged,
    );
  }
}

