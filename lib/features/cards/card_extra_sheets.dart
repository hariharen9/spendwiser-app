import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/premium_sheet.dart';
import '../../core/widgets/section_caption.dart';
import '../../data/models/credit_card.dart';
import '../../data/models/loan.dart';
import '../../data/models/transaction.dart';
import '../../data/services/card_engine.dart';
import '../../data/services/loan_engine.dart';
import '../debt/debt_widgets.dart';
import 'card_sheets.dart' show showPayCardSheet;

// ═══════════════════════════════════════════════════════════════════════════
// Add card now lives in card_add_sheet.dart (live, customisable mock).
// ═══════════════════════════════════════════════════════════════════════════
export 'card_add_sheet.dart' show showAddCardSheet;

// ═══════════════════════════════════════════════════════════════════════════
// Convert a card balance to EMI (creates a real, tracked loan)
// ═══════════════════════════════════════════════════════════════════════════

Future<void> showEmiSheet(BuildContext context, String cardId) {
  return showAppSheet<void>(context, (_) => _EmiSheet(cardId: cardId));
}

class _EmiSheet extends ConsumerStatefulWidget {
  const _EmiSheet({required this.cardId});

  final String cardId;

  @override
  ConsumerState<_EmiSheet> createState() => _EmiSheetState();
}

class _EmiSheetState extends ConsumerState<_EmiSheet> {
  static const _rate = 13.0;
  int _months = 6;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final card = snapshot.cardById(widget.cardId);
    if (card == null) return const SizedBox.shrink();
    final state = CardEngine.state(card, snapshot.transactions);
    final amount = state.balance;
    final emi = LoanEngine.roundedEmi(amount, _rate, _months);
    final interest = emi * _months - amount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PremiumSheetHeader(
          icon: 'cards',
          title: 'Convert to EMI',
          subtitle: 'Spread the card balance over fixed monthly EMIs.',
          accent: Color(0xFFFF9F43),
        ),
        const SizedBox(height: 14),
        Text(
          'Balance ${rupee(amount)} · $_rate% p.a.',
          style: AppTypography.sans(size: 13, color: c.mu),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final months in const [3, 6, 9, 12])
              AppPill(
                label: '$months mo',
                active: _months == months,
                onTap: () => setState(() => _months = months),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          rupee(emi),
          style: AppTypography.serif(size: 44, color: c.tx, height: 1.1),
        ),
        Text(
          '/month for $_months months · total interest ${rupee(interest)}',
          style: AppTypography.sans(size: 12, color: c.mu),
        ),
        const SizedBox(height: 14),
        const PremiumNotice(
          text: 'This creates a real EMI plan: a tracked loan with a monthly '
              'EMI and the card balance marked as paid off.',
        ),
        PrimaryButton(
          label: amount <= 0 ? 'Nothing to convert' : 'Create EMI plan',
          onTap: amount <= 0 ? null : _create,
        ),
      ],
    );
  }

  Future<void> _create() async {
    if (_saving) return;
    final snapshot = ref.read(financeSnapshotProvider);
    final card = snapshot.cardById(widget.cardId);
    if (card == null) return;
    final state = CardEngine.state(card, snapshot.transactions);
    if (state.balance <= 0) return;
    _saving = true;
    try {
      final now = DateTime.now();
      final amount = state.balance;
      final emi = LoanEngine.roundedEmi(amount, _rate, _months);
      var loan = Loan(
        id: '',
        name: '${card.name} EMI',
        lender: card.name,
        type: LoanType.other,
        outstanding: amount,
        original: amount,
        rate: _rate,
        emi: emi,
        emiDay: now.day.clamp(1, 28),
        tenureMonths: _months,
        startDate: now,
        firstEmiDate: DateTime(now.year, now.month + 1, now.day.clamp(1, 28)),
      );
      loan = LoanEngine.anchored(loan, balance: amount, date: now);
      await ref.read(loanRepositoryProvider).addLoan(loan);
    } catch (error) {
      _saving = false;
      ref.read(toastProvider.notifier).show('Could not create the EMI: $error');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('EMI plan created — see Debt');
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Statement detail
// ═══════════════════════════════════════════════════════════════════════════

Future<void> showStatementDetailSheet(
  BuildContext context,
  String cardId, {
  int? statementIndex,
  bool openCycle = false,
}) {
  return showAppSheet<void>(
    context,
    (_) => _StatementDetailSheet(
      cardId: cardId,
      statementIndex: statementIndex,
      openCycle: openCycle,
    ),
  );
}

class _StatementDetailSheet extends ConsumerWidget {
  const _StatementDetailSheet({
    required this.cardId,
    this.statementIndex,
    this.openCycle = false,
  });

  final String cardId;
  final int? statementIndex;
  final bool openCycle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final card = snapshot.cardById(cardId);
    if (card == null) return const SizedBox.shrink();
    if (!openCycle && statementIndex == null) return const SizedBox.shrink();
    final statement = openCycle ? null : card.statements[statementIndex!];
    final cycle = card.openCycle;
    final rangeStart = openCycle ? cycle?.start : statement?.start;
    final rangeEnd = openCycle ? cycle?.end : statement?.end;
    if (rangeStart == null || rangeEnd == null) return const SizedBox.shrink();
    final tx =
        snapshot
            .forCard(cardId)
            .where(
              (t) => t.amount < 0 && _inRange(t.date, rangeStart, rangeEnd),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final categories = <String, double>{};
    for (final t in tx) {
      categories[t.category] = (categories[t.category] ?? 0) - t.amount;
    }
    final maxCategory = categories.values.isEmpty
        ? 1.0
        : categories.values.reduce((a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(card.name, style: AppTypography.sans(size: 14, color: c.mu)),
        Text(
          openCycle ? 'Open cycle' : 'Statement',
          style: AppTypography.serif(size: 30, color: c.tx),
        ),
        Text(
          '${shortDate(rangeStart)} – ${shortDate(rangeEnd)}',
          style: AppTypography.sans(size: 12, color: c.mu),
        ),
        const SizedBox(height: 12),
        MetricGrid(
          children: [
            MetricTile(
              label: openCycle ? 'Unbilled' : 'Billed',
              amount: openCycle ? (cycle?.amount ?? 0) : (statement?.amount ?? 0),
            ),
            MetricTile(
              label: openCycle ? 'Closes' : 'Due date',
              value: openCycle
                  ? dayMonth(rangeEnd)
                  : dayMonth(statement!.dueDate),
            ),
          ],
        ),
        if (!openCycle) ...[
          const SizedBox(height: 10),
          AppCard(
            child: Column(
              children: [
                DetailRow(label: 'Status', value: statement!.status.label),
                DetailRow(label: 'Paid', value: rupee(statement.paid)),
                DetailRow(
                  label: 'Remaining',
                  value: rupee(statement.remaining),
                  bold: true,
                  border: false,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        Text(
          '${tx.length} transactions totalling ${rupee(tx.fold<double>(0, (sum, t) => sum - t.amount))}',
          style: AppTypography.sans(size: 12, color: c.mu),
        ),
        const SizedBox(height: 10),
        for (final entry
            in categories.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value)))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.key,
                        style: AppTypography.sans(size: 12, color: c.tx),
                      ),
                    ),
                    MoneyText(
                      rupee(entry.value),
                      style: AppTypography.sans(size: 12, color: c.mu),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: entry.value / maxCategory,
                    minHeight: 4,
                    backgroundColor: c.c2,
                    valueColor: AlwaysStoppedAnimation(
                      AppColors.category(entry.key),
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SectionCaption(
          'Transactions',
          margin: EdgeInsets.only(top: 10, bottom: 6),
        ),
        for (var i = 0; i < tx.length; i++)
          _MiniTransaction(tx: tx[i], showDivider: i < tx.length - 1),
        if (!openCycle && statement!.remaining > 0)
          PrimaryButton(
            label: 'Pay ${rupee(statement.remaining)}',
            onTap: () {
              Navigator.of(context).pop();
              showPayCardSheet(
                context,
                cardId,
                initialAmount: statement.remaining,
                toward: statement.end,
              );
            },
          ),
        AppButton(
          label: 'Export statement',
          centered: true,
          margin: const EdgeInsets.only(top: 8),
          onTap: () {
            _showExport(
              context,
              card,
              rangeStart,
              rangeEnd,
              statement?.amount ?? cycle?.amount ?? 0,
            );
          },
        ),
      ],
    );
  }

  static bool _inRange(DateTime date, DateTime start, DateTime end) {
    final d = DateTime(date.year, date.month, date.day);
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    return !d.isBefore(s) && !d.isAfter(e);
  }

  void _showExport(
    BuildContext context,
    CreditCard card,
    DateTime start,
    DateTime end,
    double total,
  ) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final c = context.spend;
        return AlertDialog(
          backgroundColor: c.c1,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Export statement',
            style: AppTypography.serif(size: 22, color: c.tx),
          ),
          content: Text(
            '${card.name}\n${shortDate(start)} – ${shortDate(end)}\n'
            'Amount ${rupee(total)}\n\n'
            'Statement export is coming soon. For now, Settings → Export '
            'saves your full ledger as PDF or Excel.',
            style: AppTypography.sans(size: 13, color: c.mu, height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                'OK',
                style: AppTypography.sans(size: 14, color: c.ac),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MiniTransaction extends StatelessWidget {
  const _MiniTransaction({required this.tx, required this.showDivider});

  final Transaction tx;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: showDivider ? Border(bottom: BorderSide(color: c.ln)) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx.merchant,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sans(size: 13, color: c.tx),
                ),
                Text(
                  dayLabel(tx.date),
                  style: AppTypography.sans(size: 10, color: c.mu),
                ),
              ],
            ),
          ),
          Text(
            rupee(tx.amount.abs()),
            style: AppTypography.sans(size: 13, color: c.tx),
          ),
        ],
      ),
    );
  }
}
