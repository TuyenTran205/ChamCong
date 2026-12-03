import 'dart:math' as math;

import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';
import 'package:flutter/material.dart';

class ExpenseDonutChartCard extends StatelessWidget {
  final List<CashTransaction> transactions;
  final Map<String, CategoryItem> categoriesById;

  const ExpenseDonutChartCard({
    super.key,
    required this.transactions,
    required this.categoriesById,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final palette = [
      glass.primary,
      const Color(0xFF0EA5E9),
      const Color(0xFF8B5CF6),
      glass.success,
      const Color(0xFFF59E0B),
      glass.neutral,
    ];
    final expenseByCat = <String, int>{};
    var totalExpense = 0;

    for (final tx in transactions) {
      if (tx.type == TransactionType.expense) {
        expenseByCat[tx.categoryId] = (expenseByCat[tx.categoryId] ?? 0) + tx.amount;
        totalExpense += tx.amount;
      }
    }

    final sorted = expenseByCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final slices = <({String label, int amount, Color color})>[];
    var otherSum = 0;
    for (var i = 0; i < sorted.length; i++) {
      final entry = sorted[i];
      if (i < 5) {
        slices.add((
          label: categoriesById[entry.key]?.name ?? 'Khác',
          amount: entry.value,
          color: palette[i],
        ));
      } else {
        otherSum += entry.value;
      }
    }
    if (otherSum > 0) {
      slices.add((label: 'Khác', amount: otherSum, color: palette[5]));
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tỷ trọng chi tiêu tháng',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: glass.foreground,
            ),
          ),
          const SizedBox(height: 12),
          if (totalExpense <= 0 || slices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Chưa có khoản chi nào trong tháng để hiển thị biểu đồ',
                  style: TextStyle(fontSize: 13, color: glass.muted),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (ctx, constraints) {
                final wide = constraints.maxWidth >= 340;
                final donut = SizedBox(
                  width: 132,
                  height: 132,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(132, 132),
                        painter: _DonutPainter(
                          slices: slices,
                          total: totalExpense,
                          trackColor: glass.foreground.withValues(alpha: 0.06),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Tổng chi',
                            style: TextStyle(fontSize: 12, color: glass.muted),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _compactVnd(totalExpense),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: glass.foreground,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );

                final legend = Column(
                  children: slices.map((s) {
                    final pct = ((s.amount / totalExpense) * 100).round();
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: s.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: glass.foreground),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            AppFormatters.formatVnd(s.amount),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: glass.foreground,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          SizedBox(
                            width: 34,
                            child: Text(
                              '$pct%',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 11,
                                color: glass.muted,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );

                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      donut,
                      const SizedBox(width: 16),
                      Expanded(child: legend),
                    ],
                  );
                }
                return Column(
                  children: [
                    Center(child: donut),
                    const SizedBox(height: 14),
                    legend,
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  static String _compactVnd(int amount) {
    if (amount >= 1000000) {
      final m = amount / 1000000;
      final str = m.toStringAsFixed(m % 1 == 0 ? 0 : 1).replaceAll('.', ',');
      return '$str tr';
    }
    if (amount >= 1000) {
      return '${(amount / 1000).round()}k';
    }
    return '$amount đ';
  }
}

class _DonutPainter extends CustomPainter {
  final List<({String label, int amount, Color color})> slices;
  final int total;
  final Color trackColor;

  _DonutPainter({
    required this.slices,
    required this.total,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 20) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    if (total <= 0) return;

    var startAngle = -math.pi / 2;
    const gap = 0.04;
    for (final slice in slices) {
      final sweep = (slice.amount / total) * math.pi * 2;
      final drawSweep = math.max(0.05, sweep - (slices.length > 1 ? gap : 0));
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.butt
        ..color = slice.color;
      canvas.drawArc(rect, startAngle, drawSweep, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.total != total || oldDelegate.slices != slices;
  }
}

class MonthlyTrendBarChartCard extends StatelessWidget {
  final List<MonthlyCashflowPoint> points;

  const MonthlyTrendBarChartCard({super.key, required this.points});

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    var maxVal = 0;
    for (final p in points) {
      maxVal = math.max(maxVal, math.max(p.totalIncome, math.max(p.totalExpense, p.totalSavings)));
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Thu – Chi qua các tháng',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: glass.foreground,
                  ),
                ),
              ),
              _ChartLegendDot(color: glass.success, label: 'Thu'),
              const SizedBox(width: 8),
              _ChartLegendDot(color: glass.primary, label: 'Chi'),
              const SizedBox(width: 8),
              _ChartLegendDot(color: glass.warning, label: 'Để dành'),
            ],
          ),
          const SizedBox(height: 14),
          if (maxVal <= 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text(
                  'Chưa có số liệu thu chi qua các tháng',
                  style: TextStyle(fontSize: 13, color: glass.muted),
                ),
              ),
            )
          else
            SizedBox(
              height: 144,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: points.map((p) {
                  return Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _shortCompact(math.max(p.totalIncome, p.totalExpense)),
                            style: TextStyle(
                              fontSize: 11,
                              color: glass.muted,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              _SingleBar(
                                value: p.totalIncome,
                                maxValue: maxVal,
                                color: glass.success,
                              ),
                              const SizedBox(width: 3),
                              _SingleBar(
                                value: p.totalExpense,
                                maxValue: maxVal,
                                color: glass.primary,
                              ),
                              const SizedBox(width: 3),
                              _SingleBar(
                                value: p.totalSavings,
                                maxValue: maxVal,
                                color: glass.warning,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: glass.muted,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  static String _shortCompact(int amount) {
    if (amount <= 0) return '0';
    if (amount >= 1000000) {
      final m = amount / 1000000;
      return '${m.toStringAsFixed(m % 1 == 0 ? 0 : 1)}tr';
    }
    if (amount >= 1000) return '${(amount / 1000).round()}k';
    return '$amount';
  }
}

class _SingleBar extends StatelessWidget {
  final int value;
  final int maxValue;
  final Color color;

  const _SingleBar({
    required this.value,
    required this.maxValue,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = maxValue <= 0 ? 0.0 : (value / maxValue).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (ctx, c) {
        final h = value <= 0 ? 2.0 : math.max(4.0, c.maxHeight * ratio);
        return Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: 8,
            height: h,
            decoration: BoxDecoration(
              color: value <= 0 ? color.withValues(alpha: 0.16) : color,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            ),
          ),
        );
      },
    );
  }
}

class _ChartLegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _ChartLegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 12, color: glass.muted)),
      ],
    );
  }
}
