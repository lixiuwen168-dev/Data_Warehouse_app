import 'package:flutter/material.dart';

import '../../../core/app_preferences.dart';
import '../../../core/app_theme.dart';
import '../../../core/glass_widgets.dart';

class OverviewMetric {
  final String label;
  final num numericValue;
  final String? formattedValue;
  final IconData icon;
  final Color color;
  final bool loading;
  final VoidCallback? onTap;

  const OverviewMetric({
    required this.label,
    required this.numericValue,
    this.formattedValue,
    required this.icon,
    required this.color,
    this.loading = false,
    this.onTap,
  });
}

class HomeOverviewGrid extends StatelessWidget {
  final List<OverviewMetric> metrics;

  const HomeOverviewGrid({super.key, required this.metrics});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = width >= 920
              ? 4
              : width >= 540
                  ? 2
                  : 2;
          return GridView.count(
            crossAxisCount: columns,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: width < 400 ? 1.25 : 1.48,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < metrics.length; i++)
                AnimatedEntry(index: i, child: _KpiGlassCard(metrics[i])),
            ],
          );
        },
      );
}

class _KpiGlassCard extends StatelessWidget {
  final OverviewMetric metric;

  const _KpiGlassCard(this.metric);

  @override
  Widget build(BuildContext context) {
    final isDecimal = metric.numericValue is double &&
        metric.numericValue != metric.numericValue.roundToDouble();

    return GlassCard(
      onTap: metric.onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: metric.color.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: metric.color.withValues(alpha: 0.40),
                  ),
                ),
                child: Icon(metric.icon, color: metric.color, size: 22),
              ),
              const Spacer(),
              if (metric.onTap != null)
                Icon(
                  Icons.arrow_outward_rounded,
                  size: 16,
                  color: AppTheme.textMuted(context),
                ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (metric.loading)
                Text(
                  '—',
                  style: TextStyle(
                    fontSize: 26,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary(context),
                  ),
                )
              else
                TweenAnimationBuilder<double>(
                  key: ValueKey(metric.numericValue),
                  tween: Tween(
                    begin: 0,
                    end: metric.numericValue.toDouble(),
                  ),
                  duration: const Duration(milliseconds: 650),
                  curve: Curves.easeOutCubic,
                  builder: (context, animated, _) {
                    final text = metric.formattedValue != null &&
                            animated == metric.numericValue.toDouble()
                        ? metric.formattedValue!
                        : isDecimal
                            ? animated.toStringAsFixed(2)
                            : '${animated.round()}';
                    return Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 26,
                        height: 1.05,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary(context),
                      ),
                    );
                  },
                ),
              const SizedBox(height: 6),
              Text(
                AppPreferences.text(metric.label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
