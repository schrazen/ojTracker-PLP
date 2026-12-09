import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Subtle tactile press feedback (`scale(0.98)`) with no decorative motion.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    required this.onTap,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (!widget.enabled || widget.onTap == null) return;
    if (_pressed != next) {
      setState(() => _pressed = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: widget.enabled ? widget.onTap : null,
      child: AnimatedScale(
        scale: _pressed ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Minimalist bordered container with `28px` radius backed by [AppPalette].
class MinimalCard extends StatelessWidget {
  const MinimalCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius = 28,
    this.backgroundColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final container = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? p.background,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: p.border, width: 1),
      ),
      child: child,
    );

    if (onTap == null) return container;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(borderRadius),
        onTap: onTap,
        child: container,
      ),
    );
  }
}

/// Uppercase tracking-widest `10px` card label.
class MinimalCardLabel extends StatelessWidget {
  const MinimalCardLabel(
    this.text, {
    super.key,
    this.color,
  });

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
        color: color ?? p.textTertiary,
      ),
    );
  }
}

/// Custom minimalist pill toggle (`40px` wide) matching the design spec.
class MinimalToggle extends StatelessWidget {
  const MinimalToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 40,
        height: 22,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: value ? p.accent : p.border,
          borderRadius: BorderRadius.circular(9999),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: value
                  ? p.onAccent
                  : (p.brightness == Brightness.dark
                      ? p.primaryText
                      : Colors.white),
              shape: BoxShape.circle,
              border: Border.all(
                color: value ? p.accent : p.border,
                width: 0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Primary accent / disabled action button (`80px` default height, `32px` radius).
class MinimalActionButton extends StatelessWidget {
  const MinimalActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.isPrimaryActive = true,
    this.height = 80,
    this.borderRadius = 32,
    this.fontSize = 20,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool isPrimaryActive;
  final double height;
  final double borderRadius;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bgColor = isPrimaryActive ? p.accent : p.surfaceSecondary;
    final fgColor = isPrimaryActive ? p.onAccent : p.textSecondary;

    final box = Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: isPrimaryActive
            ? null
            : Border.all(color: p.border, width: 1),
        boxShadow: isPrimaryActive
            ? <BoxShadow>[
                BoxShadow(
                  color: p.accentShadow,
                  blurRadius: 25,
                  offset: const Offset(0, 10),
                  spreadRadius: -5,
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, color: fgColor, size: fontSize + 2),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                color: fgColor,
              ),
            ),
          ),
        ],
      ),
    );

    return PressableScale(
      enabled: onTap != null,
      onTap: onTap,
      child: box,
    );
  }
}

/// Calm uppercase page header used across screens.
class MinimalPageHeader extends StatelessWidget {
  const MinimalPageHeader({
    super.key,
    required this.topLabel,
    this.title,
    this.trailing,
  });

  final String topLabel;
  final String? title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  topLabel.toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.1,
                    color: p.textSecondary,
                  ),
                ),
                if (title != null) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    title!,
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: p.primaryText,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Centered subtle drag handle for modal bottom sheets.
class MinimalSheetHandle extends StatelessWidget {
  const MinimalSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: p.border,
          borderRadius: BorderRadius.circular(9999),
        ),
      ),
    );
  }
}

/// Consistent page header featuring an inline bordered dropdown pill and
/// optional right-aligned badge/trailing widget.
class MinimalDropdownHeader<T> extends StatelessWidget {
  const MinimalDropdownHeader({
    super.key,
    required this.topLabel,
    required this.value,
    required this.items,
    required this.onChanged,
    this.trailing,
  });

  final String topLabel;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  topLabel.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.1,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.surfaceSecondary,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<T>(
                      value: value,
                      dropdownColor: p.background,
                      isDense: true,
                      isExpanded: true,
                      icon: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: p.primaryText,
                        size: 20,
                      ),
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: p.primaryText,
                      ),
                      items: items,
                      onChanged: onChanged,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 10),
            Flexible(flex: 2, child: trailing!),
          ],
        ],
      ),
    );
  }
}
