import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Full-screen animated gradient mesh with 4 slowly drifting soft orbs.
class AnimatedGlassBackground extends StatefulWidget {
  final Widget child;

  const AnimatedGlassBackground({super.key, required this.child});

  @override
  State<AnimatedGlassBackground> createState() =>
      _AnimatedGlassBackgroundState();
}

class _AnimatedGlassBackgroundState extends State<AnimatedGlassBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;
              final wave1 = math.sin(t * math.pi * 2);
              final wave2 = math.cos(t * math.pi * 2);

              return Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(-0.9 + 0.25 * wave1, -1.0),
                        end: Alignment(0.9 - 0.25 * wave2, 1.0),
                        colors: dark
                            ? const [
                                AppTheme.meshIndigo,
                                AppTheme.meshViolet,
                                AppTheme.meshTeal,
                              ]
                            : const [
                                AppTheme.lightMeshIndigo,
                                AppTheme.lightMeshViolet,
                                AppTheme.lightMeshTeal,
                              ],
                        stops: const [0.0, 0.52, 1.0],
                      ),
                    ),
                  ),
                  // Subtle contrast scrim so white/white70 text remains WCAG AA
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppTheme.glassTintLayer(context),
                    ),
                  ),
                  Positioned(
                    top: -90 + 35 * wave1,
                    left: -70 + 30 * wave2,
                    child: _SoftOrb(
                      size: 320,
                      color: (dark
                              ? const Color(0xFF3949AB)
                              : const Color(0xFF818CF8))
                          .withValues(alpha: dark ? 0.45 : 0.35),
                    ),
                  ),
                  Positioned(
                    top: 120 + 40 * wave2,
                    right: -80 + 32 * wave1,
                    child: _SoftOrb(
                      size: 290,
                      color: (dark
                              ? AppTheme.infoTeal
                              : const Color(0xFF22D3EE))
                          .withValues(alpha: dark ? 0.32 : 0.30),
                    ),
                  ),
                  Positioned(
                    bottom: -110 + 28 * wave1,
                    left: 40 + 45 * wave2,
                    child: _SoftOrb(
                      size: 340,
                      color: (dark
                              ? const Color(0xFF7E57C2)
                              : const Color(0xFFC084FC))
                          .withValues(alpha: dark ? 0.36 : 0.28),
                    ),
                  ),
                  Positioned(
                    bottom: 80 - 30 * wave2,
                    right: 40 - 35 * wave1,
                    child: _SoftOrb(
                      size: 220,
                      color: AppTheme.primaryAmber
                          .withValues(alpha: dark ? 0.16 : 0.18),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _SoftOrb extends StatelessWidget {
  final double size;
  final Color color;

  const _SoftOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
            ),
          ),
        ),
      );
}

/// Frosted glass container with 24px radius, 1px white border, highlight, and hover/press scale.
class GlassCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final double blurSigma;
  final double opacity;
  final bool enableBlur;
  final Color? borderColor;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = AppTheme.radiusCard,
    this.blurSigma = AppTheme.blurSigma,
    this.opacity = 0.15,
    this.enableBlur = true,
    this.borderColor,
    this.onTap,
  });

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.borderRadius);
    final dark = AppTheme.isDark(context);
    final scale = _pressed ? 0.97 : 1.0;

    final box = Container(
      padding: widget.padding,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: AppTheme.glassHighlightGradient(
          context,
          opacity: _hovered ? widget.opacity + 0.04 : widget.opacity,
        ),
        border: Border.all(
          color: widget.borderColor ??
              (dark
                  ? Colors.white.withValues(alpha: _hovered ? 0.34 : 0.25)
                  : Colors.white.withValues(alpha: _hovered ? 0.92 : 0.78)),
          width: 1,
        ),
      ),
      child: widget.child,
    );

    final inner = ClipRRect(
      borderRadius: radius,
      child: widget.enableBlur
          ? BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: widget.blurSigma,
                sigmaY: widget.blurSigma,
              ),
              child: box,
            )
          : box,
    );

    Widget card = RepaintBoundary(
      child: Container(
        margin: widget.margin,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: AppTheme.glassShadow(context),
        ),
        child: widget.onTap == null
            ? inner
            : Material(
                color: Colors.transparent,
                borderRadius: radius,
                child: InkWell(
                  borderRadius: radius,
                  onTap: widget.onTap,
                  onHover: (v) => setState(() => _hovered = v),
                  onHighlightChanged: (v) => setState(() => _pressed = v),
                  child: inner,
                ),
              ),
      ),
    );

    if (widget.onTap != null) {
      card = AnimatedScale(
        scale: scale,
        duration: AppTheme.motionDuration,
        curve: AppTheme.motionCurve,
        child: card,
      );
    }

    return card;
  }
}

/// Interactive button with hover/press scale (1.0 -> 0.97) and optional amber gradient.
class GlassButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final bool loading;
  final bool secondary;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  const GlassButton({
    super.key,
    required this.child,
    this.onPressed,
    this.loading = false,
    this.secondary = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    this.borderRadius = AppTheme.radiusInput,
  });

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.loading;
    final dark = AppTheme.isDark(context);
    final radius = BorderRadius.circular(widget.borderRadius);

    return AnimatedScale(
      scale: _pressed && enabled ? 0.97 : 1.0,
      duration: AppTheme.motionDuration,
      curve: AppTheme.motionCurve,
      child: AnimatedOpacity(
        opacity: enabled ? 1.0 : 0.55,
        duration: AppTheme.motionDuration,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: widget.secondary
                ? AppTheme.glassHighlightGradient(
                    context,
                    opacity: _hovered ? 0.22 : 0.14,
                  )
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: _hovered
                        ? const [Color(0xFFFFCA28), AppTheme.primaryAmber]
                        : const [
                            AppTheme.primaryAmber,
                            AppTheme.primaryAmberDeep
                          ],
                  ),
            border: Border.all(
              color: widget.secondary
                  ? AppTheme.glassBorder(context)
                  : Colors.white.withValues(alpha: 0.35),
            ),
            boxShadow: widget.secondary
                ? null
                : [
                    BoxShadow(
                      color: AppTheme.primaryAmber.withValues(alpha: 0.32),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: enabled ? widget.onPressed : null,
              onHover: (v) => setState(() => _hovered = v),
              onHighlightChanged: (v) => setState(() => _pressed = v),
              child: Padding(
                padding: widget.padding,
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: widget.secondary
                        ? (dark ? Colors.white : const Color(0xFF0F172A))
                        : const Color(0xFF1A1400),
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                  child: IconTheme.merge(
                    data: IconThemeData(
                      color: widget.secondary
                          ? (dark ? Colors.white : const Color(0xFF0F172A))
                          : const Color(0xFF1A1400),
                      size: 19,
                    ),
                    child: Center(
                      child: widget.loading
                          ? SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: widget.secondary
                                    ? AppTheme.textPrimary(context)
                                    : const Color(0xFF1A1400),
                              ),
                            )
                          : widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass-styled TextField with floating label and inline helper/error support.
class GlassTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String label;
  final String? hint;
  final String? helperText;
  final String? errorText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final bool obscureText;
  final bool readOnly;
  final bool enabled;
  final int minLines;
  final int maxLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;

  const GlassTextField({
    super.key,
    this.controller,
    required this.label,
    this.hint,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.readOnly = false,
    this.enabled = true,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      readOnly: readOnly,
      enabled: enabled,
      minLines: minLines,
      maxLines: obscureText ? 1 : maxLines,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onTap: onTap,
      style: TextStyle(color: AppTheme.textPrimary(context)),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helperText,
        errorText: errorText,
        alignLabelWithHint: maxLines > 1,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
        suffixIcon: suffixIcon,
      ),
    );
  }
}

/// Glass-styled DropdownButtonFormField.
class GlassDropdown<T> extends StatelessWidget {
  final T? value;
  final String label;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? errorText;

  const GlassDropdown({
    super.key,
    required this.value,
    required this.label,
    required this.items,
    this.onChanged,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return DropdownButtonFormField<T>(
      initialValue: value,
      items: items,
      onChanged: onChanged,
      dropdownColor: dark
          ? const Color(0xFF1D274E).withValues(alpha: 0.96)
          : Colors.white.withValues(alpha: 0.96),
      style: TextStyle(
        color: AppTheme.textPrimary(context),
        fontSize: 15,
      ),
      iconEnabledColor: AppTheme.textSecondary(context),
      decoration: InputDecoration(
        labelText: label,
        errorText: errorText,
      ),
    );
  }
}

/// Searchable dropdown modal selector for foreign-key fields in forms.
class GlassSearchableDropdown<T> extends StatelessWidget {
  final T? value;
  final String label;
  final Map<T, String> options;
  final ValueChanged<T?>? onChanged;
  final bool allowNull;
  final String? errorText;

  const GlassSearchableDropdown({
    super.key,
    required this.value,
    required this.label,
    required this.options,
    this.onChanged,
    this.allowNull = false,
    this.errorText,
  });

  Future<void> _openPicker(BuildContext context) async {
    final searchController = TextEditingController();
    final selected = await showDialog<MapEntry<bool, T?>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setModalState) {
          final query = searchController.text.trim().toLowerCase();
          final entries = options.entries
              .where((e) =>
                  query.isEmpty || e.value.toLowerCase().contains(query))
              .toList();
          return GlassDialog(
            title: label,
            content: SizedBox(
              width: 420,
              height: 360,
              child: Column(
                children: [
                  GlassTextField(
                    controller: searchController,
                    label: 'Search $label',
                    prefixIcon: Icons.search_rounded,
                    onChanged: (_) => setModalState(() {}),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: entries.isEmpty && !allowNull
                        ? Center(
                            child: Text(
                              'No matching options',
                              style: TextStyle(
                                color: AppTheme.textSecondary(context),
                              ),
                            ),
                          )
                        : ListView(
                            children: [
                              if (allowNull)
                                ListTile(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  title: const Text('— None —'),
                                  selected: value == null,
                                  onTap: () => Navigator.pop(
                                    dialogContext,
                                    const MapEntry(true, null),
                                  ),
                                ),
                              for (final entry in entries)
                                ListTile(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  title: Text(entry.value),
                                  trailing: entry.key == value
                                      ? const Icon(
                                          Icons.check_circle_rounded,
                                          color: AppTheme.primaryAmber,
                                        )
                                      : null,
                                  selected: entry.key == value,
                                  onTap: () => Navigator.pop(
                                    dialogContext,
                                    MapEntry(true, entry.key),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
    searchController.dispose();
    if (selected != null && selected.key) {
      onChanged?.call(selected.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayText =
        value == null ? '' : (options[value] ?? '${value ?? ''}');
    final enabled = onChanged != null;

    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.radiusInput),
      onTap: enabled ? () => _openPicker(context) : null,
      child: InputDecorator(
        isEmpty: displayText.isEmpty,
        decoration: InputDecoration(
          labelText: label,
          errorText: errorText,
          enabled: enabled,
          suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
        ),
        child: Text(
          displayText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: enabled
                ? AppTheme.textPrimary(context)
                : AppTheme.textMuted(context),
            fontSize: 15,
          ),
        ),
      ),
    );
  }
}

/// Frosted glass AppBar with BackdropFilter blur.
class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? title;
  final List<Widget>? actions;
  final Widget? leading;

  const GlassAppBar({
    super.key,
    this.title,
    this.actions,
    this.leading,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return RepaintBoundary(
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: AppTheme.blurSigma,
            sigmaY: AppTheme.blurSigma,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: dark
                  ? Colors.white.withValues(alpha: 0.09)
                  : Colors.white.withValues(alpha: 0.62),
              border: Border(
                bottom: BorderSide(color: AppTheme.glassBorder(context)),
              ),
            ),
            child: AppBar(
              title: title,
              actions: actions,
              leading: leading,
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted glass dialog shell.
class GlassDialog extends StatelessWidget {
  final String title;
  final Widget? content;
  final List<Widget> actions;
  final IconData? icon;
  final Color? iconColor;

  const GlassDialog({
    super.key,
    required this.title,
    this.content,
    required this.actions,
    this.icon,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: GlassCard(
          blurSigma: 22,
          opacity: 0.22,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (icon != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (iconColor ?? AppTheme.primaryAmber)
                            .withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        icon,
                        color: iconColor ?? AppTheme.primaryAmber,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              if (content != null) ...[
                const SizedBox(height: 16),
                DefaultTextStyle.merge(
                  style: TextStyle(color: AppTheme.textSecondary(context)),
                  child: content!,
                ),
              ],
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    actions[i],
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable glass confirm-delete / destructive action dialog.
Future<bool> showGlassConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'Continue',
  String cancelLabel = 'Cancel',
  bool destructive = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => GlassDialog(
      title: title,
      icon: destructive
          ? Icons.warning_amber_rounded
          : Icons.help_outline_rounded,
      iconColor: destructive ? AppTheme.errorCoral : AppTheme.infoTeal,
      content: message == null ? null : Text(message),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: AppTheme.errorCoral,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}

/// Colored status badge / filter chip in glass style.
class GlassChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  const GlassChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final radius = BorderRadius.circular(AppTheme.radiusChip);
    final fg = dark
        ? Color.lerp(color, Colors.white, 0.25)!
        : Color.lerp(color, Colors.black, 0.25)!;

    final chip = AnimatedContainer(
      duration: AppTheme.motionDuration,
      curve: AppTheme.motionCurve,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: color.withValues(
          alpha: selected ? (dark ? 0.34 : 0.24) : (dark ? 0.18 : 0.14),
        ),
        border: Border.all(
          color: color.withValues(alpha: selected ? 0.85 : 0.42),
          width: selected ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return chip;
    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: chip,
      ),
    );
  }
}

/// Frosted bottom navigation bar for phone viewports (< 600px).
class GlassBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<({IconData icon, String label})> items;

  const GlassBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: RepaintBoundary(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                height: 66,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: dark
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.white.withValues(alpha: 0.78),
                  border: Border.all(color: AppTheme.glassBorder(context)),
                  boxShadow: AppTheme.glassShadow(context),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: InkWell(
                          onTap: () => onTap(i),
                          borderRadius: BorderRadius.circular(20),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedContainer(
                                duration: AppTheme.motionDuration,
                                curve: AppTheme.motionCurve,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  color: i == currentIndex
                                      ? AppTheme.primaryAmber
                                          .withValues(alpha: 0.25)
                                      : Colors.transparent,
                                ),
                                child: Icon(
                                  items[i].icon,
                                  size: 22,
                                  color: i == currentIndex
                                      ? (dark
                                          ? AppTheme.primaryAmber
                                          : AppTheme.meshIndigo)
                                      : AppTheme.textSecondary(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                items[i].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: i == currentIndex
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: i == currentIndex
                                      ? AppTheme.textPrimary(context)
                                      : AppTheme.textSecondary(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted left sidebar navigation for tablet/desktop viewports (>= 600px).
class GlassSidebar extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<({IconData icon, String label, String? badge, VoidCallback onTap})>
      items;
  final int selectedIndex;
  final Widget? footer;

  const GlassSidebar({
    super.key,
    required this.title,
    required this.subtitle,
    required this.items,
    this.selectedIndex = 0,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
      child: SizedBox(
        width: 248,
        child: GlassCard(
          blurSigma: 22,
          opacity: 0.14,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          AppTheme.primaryAmber,
                          AppTheme.primaryAmberDeep
                        ],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.inventory_2_rounded,
                      color: Color(0xFF1A1400),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final active = index == selectedIndex;
                    return Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: item.onTap,
                        child: AnimatedContainer(
                          duration: AppTheme.motionDuration,
                          curve: AppTheme.motionCurve,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: active
                                ? AppTheme.primaryAmber.withValues(
                                    alpha: dark ? 0.22 : 0.24,
                                  )
                                : Colors.transparent,
                            border: Border.all(
                              color: active
                                  ? AppTheme.primaryAmber.withValues(alpha: 0.45)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                item.icon,
                                size: 20,
                                color: active
                                    ? (dark
                                        ? AppTheme.primaryAmber
                                        : AppTheme.meshIndigo)
                                    : AppTheme.textSecondary(context),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  item.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: active
                                        ? AppTheme.textPrimary(context)
                                        : AppTheme.textSecondary(context),
                                  ),
                                ),
                              ),
                              if (item.badge != null)
                                GlassChip(
                                  label: item.badge!,
                                  color: AppTheme.primaryAmber,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (footer != null) ...[
                const Divider(height: 16),
                footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Standard page scaffold with animated mesh backdrop, frosted app bar, and fade+slide entry.
class GlassPageScaffold extends StatefulWidget {
  final Widget? title;
  final String? titleText;
  final List<Widget>? actions;
  final Widget? leading;
  final Widget body;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;

  const GlassPageScaffold({
    super.key,
    this.title,
    this.titleText,
    this.actions,
    this.leading,
    required this.body,
    this.floatingActionButton,
    this.bottomNavigationBar,
  });

  @override
  State<GlassPageScaffold> createState() => _GlassPageScaffoldState();
}

class _GlassPageScaffoldState extends State<GlassPageScaffold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entry = AnimationController(
    vsync: this,
    duration: AppTheme.motionDuration,
  )..forward();

  late final Animation<double> _fade = CurvedAnimation(
    parent: _entry,
    curve: AppTheme.motionCurve,
  );

  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 0.02),
    end: Offset.zero,
  ).animate(_fade);

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final resolvedTitle = widget.title ??
        (widget.titleText != null
            ? Text(
                widget.titleText!,
                style: const TextStyle(fontWeight: FontWeight.w800),
              )
            : null);

    return AnimatedGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        extendBody: true,
        appBar: resolvedTitle == null &&
                widget.actions == null &&
                widget.leading == null
            ? null
            : GlassAppBar(
                title: resolvedTitle,
                actions: widget.actions,
                leading: widget.leading,
              ),
        floatingActionButton: widget.floatingActionButton,
        bottomNavigationBar: widget.bottomNavigationBar,
        body: SafeArea(
          bottom: false,
          child: FadeTransition(
            opacity: _fade,
            child: SlideTransition(
              position: _slide,
              child: widget.body,
            ),
          ),
        ),
      ),
    );
  }
}

/// Staggered entry animation wrapper for list/grid items.
class AnimatedEntry extends StatefulWidget {
  final int index;
  final Widget child;

  const AnimatedEntry({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  State<AnimatedEntry> createState() => _AnimatedEntryState();
}

class _AnimatedEntryState extends State<AnimatedEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppTheme.motionDuration,
  );

  late final Animation<double> _opacity = CurvedAnimation(
    parent: _controller,
    curve: AppTheme.motionCurve,
  );

  late final Animation<Offset> _offset = Tween<Offset>(
    begin: const Offset(0, 0.04),
    end: Offset.zero,
  ).animate(_opacity);

  @override
  void initState() {
    super.initState();
    final delayMs = (widget.index.clamp(0, 10)) * 35;
    Future.delayed(Duration(milliseconds: delayMs), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _opacity,
        child: SlideTransition(
          position: _offset,
          child: widget.child,
        ),
      );
}

/// Shimmer loading skeleton card.
class GlassSkeletonCard extends StatefulWidget {
  final double height;

  const GlassSkeletonCard({super.key, this.height = 112});

  @override
  State<GlassSkeletonCard> createState() => _GlassSkeletonCardState();
}

class _GlassSkeletonCardState extends State<GlassSkeletonCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return AnimatedBuilder(
      animation: _shimmer,
      builder: (context, _) {
        final alpha = 0.08 + (_shimmer.value * 0.12);
        final barColor = dark
            ? Colors.white.withValues(alpha: alpha)
            : Colors.black.withValues(alpha: alpha * 0.7);
        return GlassCard(
          enableBlur: false,
          padding: const EdgeInsets.all(18),
          child: SizedBox(
            height: widget.height,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 120,
                      height: 16,
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 68,
                      height: 22,
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ],
                ),
                Container(
                  width: 210,
                  height: 13,
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                Container(
                  width: 160,
                  height: 13,
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Friendly empty state card with icon illustration and subtitle.
class GlassEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const GlassEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 34),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.infoTeal.withValues(alpha: 0.18),
                    border: Border.all(
                      color: AppTheme.infoTeal.withValues(alpha: 0.40),
                    ),
                  ),
                  child: Icon(icon, size: 38, color: AppTheme.infoTeal),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    subtitle!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.textSecondary(context)),
                  ),
                ],
                if (action != null) ...[
                  const SizedBox(height: 18),
                  action!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Progress bar for received / ordered quantities per purchase order line.
class GlassProgressBar extends StatelessWidget {
  final num current;
  final num total;
  final String label;
  final Color? color;

  const GlassProgressBar({
    super.key,
    required this.current,
    required this.total,
    required this.label,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = total <= 0 ? 0.0 : (current / total).clamp(0.0, 1.0);
    final barColor = color ??
        (ratio >= 1.0 ? AppTheme.successGreen : AppTheme.infoTeal);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary(context),
              ),
            ),
            Text(
              '$current / $total',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 8,
            backgroundColor: AppTheme.isDark(context)
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.08),
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        ),
      ],
    );
  }
}

/// Stock capacity gauge (stock_qty / capacity): amber above 80%, red at 100%.
class StockCapacityGauge extends StatelessWidget {
  final num stockQty;
  final num capacity;
  final String title;

  const StockCapacityGauge({
    super.key,
    required this.stockQty,
    required this.capacity,
    this.title = 'Warehouse capacity',
  });

  @override
  Widget build(BuildContext context) {
    final ratio = capacity <= 0 ? 0.0 : (stockQty / capacity).clamp(0.0, 1.0);
    final percent = (ratio * 100).round();
    final Color gaugeColor;
    if (capacity > 0 && stockQty >= capacity) {
      gaugeColor = AppTheme.dangerRed;
    } else if (ratio > 0.80) {
      gaugeColor = AppTheme.primaryAmber;
    } else {
      gaugeColor = AppTheme.successGreen;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary(context),
              ),
            ),
            Text(
              '$stockQty / $capacity ($percent%)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: gaugeColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 8,
            backgroundColor: AppTheme.isDark(context)
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.08),
            valueColor: AlwaysStoppedAnimation<Color>(gaugeColor),
          ),
        ),
      ],
    );
  }
}
