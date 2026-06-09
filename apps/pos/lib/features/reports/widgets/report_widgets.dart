import 'package:flutter/material.dart';
import '../../../shared/theme/app_theme.dart';
import '../services/report_query_service.dart';

// ── Date range picker ─────────────────────────────────────────────────────────

class DateRangePicker extends StatelessWidget {
  final DateRange range;
  final void Function(DateRange) onChanged;

  const DateRangePicker({
    super.key,
    required this.range,
    required this.onChanged,
  });

  static final _presets = [
    ('Today',       DateRange.today()),
    ('Last 7 days', DateRange.last7Days()),
    ('This month',  DateRange.thisMonth()),
    ('Last 30 days',DateRange.last30Days()),
  ];

  Future<void> _pickCustom(BuildContext context) async {
    final picked = await showDateRangePicker(
      context:       context,
      firstDate:     DateTime(2020),
      lastDate:      DateTime.now(),
      initialDateRange: DateTimeRange(start: range.from, end: range.to),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.light(primary: AppTheme.primary),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      onChanged(DateRange(from: picked.start, to: picked.end));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.date_range_outlined, size: 18, color: AppTheme.textSecond),
            const SizedBox(width: 10),
            const Text('Period:', style: AppText.small),
            const SizedBox(width: 10),
            // Preset chips
            ..._presets.map((p) {
              final (label, preset) = p;
              final active = range.fromMs == preset.fromMs;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(label, style: const TextStyle(fontSize: 12)),
                  selected: active,
                  onSelected: (_) => onChanged(preset),
                  selectedColor: AppTheme.primary.withOpacity(0.12),
                  labelStyle: TextStyle(
                    color: active ? AppTheme.primary : AppTheme.textSecond,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                  side: BorderSide(
                    color: active ? AppTheme.primary : AppTheme.border),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              );
            }),
            // Custom range button
            OutlinedButton.icon(
              onPressed: () => _pickCustom(context),
              icon: const Icon(Icons.tune, size: 14),
              label: Text(
                range.fromMs == DateRange.today().fromMs ||
                    range.fromMs == DateRange.last7Days().fromMs ||
                    range.fromMs == DateRange.thisMonth().fromMs ||
                    range.fromMs == DateRange.last30Days().fromMs
                    ? 'Custom'
                    : '${_fmt(range.from)} → ${_fmt(range.to)}',
                style: const TextStyle(fontSize: 12),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(DateTime d) => '${d.day}/${d.month}/${d.year}';
}

// ── Stat card ─────────────────────────────────────────────────────────────────

class ReportStatCard extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  final IconData icon;
  final Color? iconColor;

  const ReportStatCard({
    super.key,
    required this.label,
    required this.value,
    this.sub,
    required this.icon,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final color = iconColor ?? AppTheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color:        color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    )),
                  Text(label, style: AppText.small),
                  if (sub != null)
                    Text(sub!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecond,
                      )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Section header ────────────────────────────────────────────────────────────

class ReportSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const ReportSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.h3),
                if (subtitle != null)
                  Text(subtitle!, style: AppText.small),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

// ── Bar chart (pure Flutter — no library needed for simple bars) ──────────────

class SimpleBarChart extends StatelessWidget {
  final List<BarData> bars;
  final String? yLabel;
  final double height;
  final Color barColor;

  const SimpleBarChart({
    super.key,
    required this.bars,
    this.yLabel,
    this.height = 160,
    this.barColor = AppTheme.primary,
  });

  @override
  Widget build(BuildContext context) {
    if (bars.isEmpty) {
      return SizedBox(
        height: height,
        child: const Center(child: Text('No data', style: TextStyle(color: AppTheme.textSecond))),
      );
    }

    final maxVal = bars.map((b) => b.value).reduce((a, b) => a > b ? a : b);
    if (maxVal == 0) {
      return SizedBox(
        height: height,
        child: const Center(child: Text('No data', style: TextStyle(color: AppTheme.textSecond))),
      );
    }

    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: bars.map((bar) {
          final frac = bar.value / maxVal;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // Value label on top of bar (only for tallest or if few bars)
                  if (bars.length <= 14 && bar.value > 0)
                    Text(
                      bar.valueLabel ?? _shortNum(bar.value),
                      style: const TextStyle(fontSize: 9, color: AppTheme.textSecond),
                    ),
                  const SizedBox(height: 2),
                  // Bar
                  FractionallySizedBox(
                    heightFactor: frac.clamp(0.02, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color:        bar.highlighted ? AppTheme.success : barColor,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  // X label
                  Text(
                    bar.label,
                    style: const TextStyle(fontSize: 9, color: AppTheme.textSecond),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  String _shortNum(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000)    return '${(n / 1000).toStringAsFixed(0)}K';
    return '$n';
  }
}

class BarData {
  final String label;
  final int value;
  final String? valueLabel;
  final bool highlighted;

  const BarData({
    required this.label,
    required this.value,
    this.valueLabel,
    this.highlighted = false,
  });
}

// ── Horizontal bar (for rankings like top products) ───────────────────────────

class HorizontalRankBar extends StatelessWidget {
  final int rank;
  final String label;
  final String primaryValue;
  final String? secondaryValue;
  final double fraction;   // 0.0–1.0 relative to top item
  final Color color;

  const HorizontalRankBar({
    super.key,
    required this.rank,
    required this.label,
    required this.primaryValue,
    this.secondaryValue,
    required this.fraction,
    this.color = AppTheme.primary,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          // Rank number
          SizedBox(
            width: 24,
            child: Text(
              '$rank',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: rank <= 3 ? color : AppTheme.textSecond,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: 8),
          // Name
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: AppText.body.copyWith(fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
          const SizedBox(width: 8),
          // Bar fill
          Expanded(
            flex: 4,
            child: Stack(
              children: [
                Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: AppTheme.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: fraction.clamp(0.02, 1.0),
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Value
          SizedBox(
            width: 80,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(primaryValue,
                  style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
                if (secondaryValue != null)
                  Text(secondaryValue!,
                    style: const TextStyle(fontSize: 10, color: AppTheme.textSecond)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Plan gate (locks Pro/Enterprise sections) ─────────────────────────────────

class PlanGate extends StatelessWidget {
  final String featureName;
  final String requiredPlan;

  const PlanGate({
    super.key,
    required this.featureName,
    this.requiredPlan = 'Pro',
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const Icon(Icons.lock_outline, size: 40, color: AppTheme.border),
            const SizedBox(height: 12),
            Text('$featureName requires $requiredPlan plan',
              style: AppText.h3, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              'Contact your administrator to upgrade your license.',
              style: AppText.small, textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Loading card ──────────────────────────────────────────────────────────────

class ReportLoadingCard extends StatelessWidget {
  const ReportLoadingCard({super.key});

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

// ── Empty card ────────────────────────────────────────────────────────────────

class ReportEmptyCard extends StatelessWidget {
  final String message;
  const ReportEmptyCard({super.key, this.message = 'No data for this period'});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(message,
            style: const TextStyle(color: AppTheme.textSecond)),
        ),
      ),
    );
  }
}
