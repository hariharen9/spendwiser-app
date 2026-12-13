part of '../home_screen.dart';

class _NetWorthHero extends ConsumerWidget {
  const _NetWorthHero({required this.snapshot, required this.onInsights});

  final FinanceSnapshot snapshot;
  final VoidCallback onInsights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.spend;
    final flow = snapshot.flow(monthStart(DateTime.now()));
    final hideBalances = ref.watch(
      settingsProvider.select((s) => s.hideBalances),
    );
    final excluded = ref
        .watch(settingsProvider.select((s) => s.excludedBalanceAccountIds))
        .toSet();
    final balanceAccounts = snapshot.accounts
        .where(
          (account) =>
              (account.type == AccountType.savings ||
                  account.type == AccountType.cash) &&
              !excluded.contains(account.id),
        )
        .toList();
    final balance = balanceAccounts.fold<double>(
      0,
      (sum, account) => sum + account.balance,
    );

    final isNetPositive = flow.saved >= 0;
    const incomeGreen = Color(0xFF22C55E);
    const expenseRed = Color(0xFFEF4444);
    final trendColor = isNetPositive ? incomeGreen : expenseRed;

    final s = context.skin;
    final heroInk = s.isNeobrutalism ? s.bentoInk : c.tx;
    final heroMuted = s.isNeobrutalism
        ? s.bentoInk.withValues(alpha: 0.72)
        : c.mu;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlowCard(
          color: s.isNeobrutalism ? s.primary : null,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          glowStrength: 0.3,
          child: Stack(
            children: [
              if (!s.isNeobrutalism)
                Positioned.fill(
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: _BalanceTrendSparkline(
                        snapshot: snapshot,
                        currentBalance: balance,
                        excludedIds: excluded,
                        color: trendColor,
                      ),
                    ),
                  ),
                ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: s.isNeobrutalism ? s.bentoInk : trendColor,
                          shape: BoxShape.circle,
                          boxShadow: s.isNeobrutalism
                              ? null
                              : [
                                  BoxShadow(
                                    color: trendColor.withValues(alpha: 0.45),
                                    blurRadius: 8,
                                  ),
                                ],
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'CURRENT BALANCE',
                        style: AppTypography.sans(
                          size: 11,
                          color: heroMuted,
                          letterSpacing: 1.32,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: s.isNeobrutalism
                                ? Colors.white.withValues(alpha: 0.75)
                                : trendColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: s.isNeobrutalism
                                ? Border.all(color: s.bentoInk, width: 1.5)
                                : null,
                          ),
                          child: Text(
                            '${isNetPositive ? '+' : ''}${formatINR(flow.saved)} this mo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.sans(
                              size: 10,
                              weight: FontWeight.w600,
                              color: s.isNeobrutalism ? s.bentoInk : trendColor,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Pressable(
                        onTap: () {
                          Haptics.selection();
                          ref
                              .read(settingsProvider.notifier)
                              .patch(hideBalances: !hideBalances);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Semantics(
                            button: true,
                            label: hideBalances
                                ? 'Show balances'
                                : 'Hide balances',
                            child: SpendIcon(
                              hideBalances ? 'eyeOff' : 'eye',
                              size: 15,
                              color: heroMuted,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Pressable(
                        onTap: onInsights,
                        child: Text(
                          'Insights →',
                          style: AppTypography.sans(
                            size: 12,
                            color: s.isNeobrutalism ? s.bentoInk : c.ac,
                            weight: s.isNeobrutalism
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                  AnimatedAmount(
                    value: balance,
                    formatter: (value) => formatINR(value),
                    style:
                        AppTypography.serif(
                          size: 50,
                          color: heroInk,
                          letterSpacing: -1,
                          height: 1.05,
                        ).copyWith(
                          shadows: context.skin.useGradients
                              ? [
                                  Shadow(
                                    color: trendColor.withValues(
                                      alpha: c.dark ? 0.22 : 0.12,
                                    ),
                                    blurRadius: 20,
                                  ),
                                ]
                              : null,
                        ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      SpendIcon('accounts', size: 12, color: heroMuted),
                      const SizedBox(width: 5),
                      Text(
                        balanceAccounts.isEmpty
                            ? 'Bank + cash · no accounts yet'
                            : 'Bank + cash · ${balanceAccounts.length} account${balanceAccounts.length == 1 ? '' : 's'}',
                        style: AppTypography.sans(size: 11, color: heroMuted),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        _Trio(flow: flow),
      ],
    );
  }
}

class _BalanceTrendSparkline extends StatelessWidget {
  const _BalanceTrendSparkline({
    required this.snapshot,
    required this.currentBalance,
    required this.color,
    this.excludedIds = const <String>{},
  });

  final FinanceSnapshot snapshot;
  final double currentBalance;
  final Color color;

  /// Account IDs excluded from the hero balance; their transactions are also
  /// left out of the 30-day trend so the curve matches the displayed number.
  final Set<String> excludedIds;

  List<double> _buildHistory() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    const days = 30;

    final liquidIds = <String>{
      for (final a in snapshot.accounts)
        if ((a.type == AccountType.savings || a.type == AccountType.cash) &&
            !excludedIds.contains(a.id))
          a.id,
    };

    final deltas = <int, double>{};
    for (final t in snapshot.transactions) {
      if (t.cardId != null && t.cardId!.isNotEmpty) continue;
      if (t.accountId != null && !liquidIds.contains(t.accountId)) continue;

      final diff = today
          .difference(DateTime(t.date.year, t.date.month, t.date.day))
          .inDays;
      if (diff >= 0 && diff < days) {
        deltas[diff] = (deltas[diff] ?? 0.0) + t.amount;
      }
    }

    final history = List<double>.filled(days, 0.0);
    var running = currentBalance;
    history[days - 1] = running;
    for (var i = 0; i < days - 1; i++) {
      running -= deltas[i] ?? 0.0;
      history[days - 2 - i] = running;
    }
    return history;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final history = _buildHistory();
    return CustomPaint(
      painter: _BalanceTrendPainter(
        history: history,
        color: color,
        dark: c.dark,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _BalanceTrendPainter extends CustomPainter {
  const _BalanceTrendPainter({
    required this.history,
    required this.color,
    required this.dark,
  });

  final List<double> history;
  final Color color;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (history.isEmpty) return;

    final w = size.width;
    final h = size.height;

    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(28)),
    );

    var minVal = history.reduce(math.min);
    var maxVal = history.reduce(math.max);
    if (maxVal == minVal) {
      minVal -= 1;
      maxVal += 1;
    }
    final range = maxVal - minVal;

    final topY = h * 0.40;
    final bottomY = h * 0.90;
    final chartHeight = bottomY - topY;

    final points = <Offset>[];
    final step = w / math.max(1, history.length - 1);
    for (var i = 0; i < history.length; i++) {
      final x = i * step;
      final normalized = ((history[i] - minVal) / range).clamp(0.0, 1.0);
      final y = bottomY - normalized * chartHeight;
      points.add(Offset(x, y));
    }

    final path = Path();
    path.moveTo(points[0].dx, points[0].dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final cx = (p0.dx + p1.dx) / 2;
      path.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(path)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: dark ? 0.16 : 0.10),
          color.withValues(alpha: dark ? 0.04 : 0.02),
          color.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.65, 1.0],
      ).createShader(Rect.fromLTWH(0, topY, w, h - topY));

    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = color.withValues(alpha: dark ? 0.42 : 0.30)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, linePaint);

    final endPoint = points.last;
    canvas.drawCircle(
      endPoint,
      4.5,
      Paint()..color = color.withValues(alpha: 0.22),
    );
    canvas.drawCircle(
      endPoint,
      2.2,
      Paint()..color = color.withValues(alpha: 0.9),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BalanceTrendPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.dark != dark ||
        oldDelegate.history != history;
  }
}

class _Trio extends StatelessWidget {
  const _Trio({required this.flow});

  final MonthFlow flow;

  @override
  Widget build(BuildContext context) {
    final s = context.skin;
    return Row(
      children: [
        Expanded(
          child: MetricTile(
            label: 'Income',
            amount: flow.income,
            formatter: compactINR,
            backgroundColor: s.isNeobrutalism ? s.bentoColor(2) : null,
            labelColor: s.isNeobrutalism ? s.bentoInk.withValues(alpha: 0.75) : null,
            valueColor: s.isNeobrutalism ? s.bentoInk : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: MetricTile(
            label: 'Spent',
            amount: flow.expense,
            formatter: compactINR,
            backgroundColor: s.isNeobrutalism ? s.bentoColor(1) : null,
            labelColor: s.isNeobrutalism ? s.bentoInk.withValues(alpha: 0.75) : null,
            valueColor: s.isNeobrutalism ? s.bentoInk : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: MetricTile(
            label: 'Saved',
            amount: flow.savingsRate.toDouble(),
            formatter: (value) => '${value.round()}%',
            backgroundColor: s.isNeobrutalism ? s.bentoColor(3) : null,
            labelColor: s.isNeobrutalism ? s.bentoInk.withValues(alpha: 0.75) : null,
            valueColor: s.isNeobrutalism ? s.bentoInk : context.spend.ac,
          ),
        ),
      ],
    );
  }
}

