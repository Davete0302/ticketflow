import 'dart:math' as math;
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import 'package:flutter/material.dart';
import '../../core/services/report_service.dart';
import '../../core/formatting/display_format.dart';

abstract final class Analytics {
  static const colors = [
    Color(0xFF3675D4),
    Color(0xFF805AD5),
    Color(0xFFD19625),
    Color(0xFF239573),
    Color(0xFF718096),
    Color(0xFFD14B5A),
  ];
  static Color color(String key, int index) => switch (key) {
    'open' => colors[0],
    'in_progress' => colors[1],
    'pending' => colors[2],
    'high' => AppColors.priority(TicketPriority.high),
    'medium' => AppColors.priority(TicketPriority.medium),
    'resolved' => colors[3],
    'low' => AppColors.priority(TicketPriority.low),
    'closed' => colors[4],
    'cancelled' => colors[5],
    'critical' => AppColors.priority(TicketPriority.critical),
    _ => colors[index % colors.length],
  };
  static Color categoryColor(String label, {bool dark = false}) {
    var hash = 0;
    for (final code in label.codeUnits) { hash = (hash * 31 + code) & 0x7fffffff; }
    return HSLColor.fromAHSL(1, (hash % 360).toDouble(), .62, dark ? .68 : .43).toColor();
  }
  static String label(String value) {
    final composite = RegExp(
      r'^(.*) \((internal_it|customer_support)\)$',
    ).firstMatch(value);
    if (composite != null)
      return '${composite[1]} · ${Display.label(composite[2])}';
    return const {
          'open',
          'in_progress',
          'pending',
          'resolved',
          'closed',
          'cancelled',
          'low',
          'medium',
          'high',
          'critical',
          'internal_it',
          'customer_support',
          'unassigned',
        }.contains(value)
        ? Display.label(value)
        : value;
  }
}

class AnalyticsGrid extends StatelessWidget {
  const AnalyticsGrid({super.key, required this.children, this.minimum = 360});
  final List<Widget> children;
  final double minimum;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final columns = math.min(
        math.max(1, children.length),
        math.max(1, (c.maxWidth / (minimum + 16)).floor()),
      );

      return Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          for (final (index, child) in children.indexed)
            SizedBox(
              width:
                  (c.maxWidth -
                      16 *
                          (math.min(
                                columns,
                                children.length - (index ~/ columns) * columns,
                              ) -
                              1)) /
                  math.min(
                    columns,
                    children.length - (index ~/ columns) * columns,
                  ),
              child: child,
            ),
        ],
      );
    },
  );
}

class KpiCard extends StatelessWidget {
  const KpiCard(
    this.title,
    this.value, {
    super.key,
    required this.icon,
    required this.color,
    this.note,
    this.onTap,
  });
  final String title, value;
  final IconData icon;
  final Color color;
  final String? note;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        constraints: const BoxConstraints(minHeight: 148),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: color, width: 3)), color: color.withValues(alpha: .04)),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                Icon(icon, color: color, size: 21),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (note != null)
              Text(note!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    ),
  );
}

class ChartPanel extends StatelessWidget {
  const ChartPanel(this.title, {super.key, required this.child, this.note});
  final String title;
  final Widget child;
  final String? note;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(note!, style: Theme.of(context).textTheme.bodySmall),
            ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    ),
  );
}

class DistributionChart extends StatelessWidget {
  const DistributionChart(
    this.title,
    this.groups, {
    super.key,
    this.donut = false,
  });
  final String title;
  final List<GroupCount> groups;
  final bool donut;
  @override
  Widget build(BuildContext context) {
    final priority = title.toLowerCase().contains('priority');
    final category = title.toLowerCase().contains('categor');
    final rows = priority ? [for (final key in ['critical', 'high', 'medium', 'low']) GroupCount(key, groups.where((g) => g.label == key).fold<int>(0, (sum, g) => sum + g.count))] : groups;
    Color tint(String key, int index) => category
        ? Analytics.categoryColor(key, dark: Theme.of(context).brightness == Brightness.dark)
        : Analytics.color(key, index);
    final total = rows.fold<int>(0, (s, g) => s + g.count),
        maximum = rows.fold<int>(1, (s, g) => math.max(s, g.count));
    return ChartPanel(
      title,
      child: total == 0 && !priority
          ? const SizedBox(
              height: 180,
              child: Center(child: Text('No tickets in this distribution.')),
            )
          : Column(
              children: [
                if (donut)
                  SizedBox(
                    height: 160,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.square(
                          dimension: 150,
                          child: CustomPaint(painter: _Donut(rows)),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              Display.number(total),
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const Text('Tickets'),
                          ],
                        ),
                      ],
                    ),
                  ),
                for (final (i, g) in rows.indexed)
                  Tooltip(
                    message:
                        '${Analytics.label(g.label)}: ${Display.number(g.count)} · ${Display.percent((total == 0 ? 0 : g.count / total * 100))} of this distribution',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: tint(g.label, i),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  Analytics.label(g.label),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(Display.number(g.count)),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 60,
                                child: Text(
                                  Display.percent(total == 0 ? 0 : g.count / total * 100),
                                  textAlign: TextAlign.end,
                                  style: Theme.of(context).textTheme.labelMedium,
                                ),
                              ),
                            ],
                          ),
                          if (!donut)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: g.count / maximum,
                                  child: Container(
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color: tint(g.label, i),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (!donut)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Count · 0–${Display.number(maximum)}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
              ],
            ),
    );
  }
}

class _Donut extends CustomPainter {
  _Donut(this.groups);
  final List<GroupCount> groups;
  @override
  void paint(Canvas c, Size size) {
    final total = groups.fold<int>(0, (s, g) => s + g.count);
    if (total == 0) return;
    var start = -math.pi / 2;
    final rect = Offset.zero & size;
    for (final (i, g) in groups.indexed) {
      final sweep = g.count / total * math.pi * 2;
      c.drawArc(
        rect.deflate(14),
        start,
        sweep,
        false,
        Paint()
          ..color = Analytics.color(g.label, i)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 22,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _Donut old) => old.groups != groups;
}

class TicketTrend extends StatelessWidget {
  const TicketTrend(this.created, this.resolved, {super.key, this.periodLabel});
  final String? periodLabel;
  final List<GroupCount> created, resolved;
  @override
  Widget build(BuildContext context) {
    final labels = {
      ...created.map((g) => g.label),
      ...resolved.map((g) => g.label),
    }.toList()..sort();
    return ChartPanel(
      periodLabel == null
          ? 'Created vs. Resolved'
          : 'Created vs. Resolved · $periodLabel',
      note:
          'Created tickets and distinct resolved tickets per period; resolution dates may include earlier creation cohorts.',
      child: labels.isEmpty
          ? const SizedBox(
              height: 180,
              child: Center(child: Text('No trend data for this period.')),
            )
          : Column(
              children: [
                SizedBox(
                  height: 180,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _Trend(
                      labels,
                      created,
                      resolved,
                      Theme.of(context).colorScheme.outlineVariant,
                      Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Row(
                  children: [
                    const Icon(
                      Icons.circle,
                      size: 10,
                      color: Color(0xFF3675D4),
                    ),
                    const SizedBox(width: 5),
                    const Text('Created'),
                    const SizedBox(width: 20),
                    const Icon(
                      Icons.circle,
                      size: 10,
                      color: Color(0xFF239573),
                    ),
                    const SizedBox(width: 5),
                    const Text('Resolved'),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  children: [
                    for (final key in {
                      labels.first,
                      labels[labels.length ~/ 2],
                      labels.last,
                    })
                      Tooltip(
                        message:
                            '$key · Created ${created.where((g) => g.label == key).fold<int>(0, (s, g) => s + g.count)} · Resolved ${resolved.where((g) => g.label == key).fold<int>(0, (s, g) => s + g.count)}',
                        child: Text(
                          key,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _Trend extends CustomPainter {
  _Trend(this.labels, this.a, this.b, this.grid, this.axis);
  final List<String> labels;
  final List<GroupCount> a, b;
  final Color grid, axis;
  @override
  void paint(Canvas c, Size s) {
    final max = [...a, ...b].fold<int>(1, (m, g) => math.max(m, g.count));
    for (var i = 0; i <= 4; i++) {
      final y = 12 + (s.height - 30) * i / 4;
      c.drawLine(Offset(35, y), Offset(s.width, y), Paint()..color = grid);
      final t = TextPainter(
        text: TextSpan(
          text: (max * (4 - i) / 4).toStringAsFixed(1),
          style: TextStyle(fontSize: 10, color: axis),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(c, Offset(0, y - 6));
    }
    for (final (series, color) in [
      (a, Analytics.colors[0]),
      (b, Analytics.colors[3]),
    ]) {
      final path = Path();
      for (var i = 0; i < labels.length; i++) {
        final v = series
            .where((g) => g.label == labels[i])
            .fold<int>(0, (sum, g) => sum + g.count);
        final p = Offset(
          35 +
              (s.width - 45) *
                  (labels.length == 1 ? .5 : i / (labels.length - 1)),
          s.height - 18 - v / max * (s.height - 30),
        );
        if (i == 0)
          path.moveTo(p.dx, p.dy);
        else
          path.lineTo(p.dx, p.dy);
        c.drawCircle(p, 3, Paint()..color = color);
      }
      c.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Trend old) => true;
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.value, {super.key});
  final String value;
  @override
  Widget build(BuildContext context) {
    final base = Analytics.color(value, 0);
    final color = Theme.of(context).brightness == Brightness.dark
        ? Color.lerp(base, Colors.white, .35)!
        : base;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: base.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        Display.label(value),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
