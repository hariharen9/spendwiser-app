import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/app_select.dart';
import '../../core/widgets/app_icons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/field_label.dart';
import '../../core/widgets/premium_sheet.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/section_caption.dart';
import '../../data/models/credit_card.dart';
import '../../data/models/finance_snapshot.dart';
import '../../data/repositories/i_card_repository.dart';
import '../../data/services/card_engine.dart';
import '../debt/debt_widgets.dart';
import 'card_add_sheet.dart';

/// Full card figures for the selected card (engine-backed).
CardState _cardState(FinanceSnapshot snapshot, String cardId) {
  final card = snapshot.cardById(cardId)!;
  return CardEngine.state(card, snapshot.transactions);
}

// ═══════════════════════════════════════════════════════════════════════════
// Pay a card
// ═══════════════════════════════════════════════════════════════════════════

Future<void> showPayCardSheet(
  BuildContext context,
  String cardId, {
  double? initialAmount,
  DateTime? toward,
}) {
  return showAppSheet<void>(
    context,
    (_) => _PayCardSheet(
      cardId: cardId,
      initialAmount: initialAmount,
      toward: toward,
    ),
  );
}

class _PayCardSheet extends ConsumerStatefulWidget {
  const _PayCardSheet({
    required this.cardId,
    this.initialAmount,
    this.toward,
  });

  final String cardId;
  final double? initialAmount;
  final DateTime? toward;

  @override
  ConsumerState<_PayCardSheet> createState() => _PayCardSheetState();
}

class _PayCardSheetState extends ConsumerState<_PayCardSheet> {
  late final TextEditingController _input;
  DateTime? _target;
  String? _accountId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final snapshot = ref.read(financeSnapshotProvider);
    final state = _cardState(snapshot, widget.cardId);
    final next = state.nextPayment?.remaining ?? 0;
    final initial = widget.initialAmount ??
        ((next > 0) ? next : state.balance);
    _input = TextEditingController(text: initial.round().toString());
    _target = widget.toward;
    final accounts = snapshot.accounts;
    if (accounts.isNotEmpty) _accountId = accounts.first.id;
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  double get _amount => double.tryParse(_input.text) ?? 0;

  Future<void> _pay() async {
    if (_saving) return;
    if (_amount <= 0) {
      ref.read(toastProvider.notifier).show('Enter an amount');
      return;
    }
    final snapshot = ref.read(financeSnapshotProvider);
    final accountId = _accountId ?? snapshot.accounts.first.id;
    _saving = true;
    try {
      await ref
          .read(cardRepositoryProvider)
          .payCardBill(
            CardPaymentRequest(
              cardId: widget.cardId,
              amount: _amount,
              accountId: accountId,
              toward: _target,
            ),
          );
    } catch (error) {
      _saving = false;
      ref
          .read(toastProvider.notifier)
          .show('Could not record the payment: ${_short(error)}');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('Paid ${rupee(_amount)}');
  }

  String _short(Object error) {
    final line = error.toString().replaceFirst('Exception: ', '').split('\n').first;
    return line.length > 80 ? '${line.substring(0, 80)}…' : line;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final card = snapshot.cardById(widget.cardId);
    if (card == null) return const SizedBox.shrink();
    final state = _cardState(snapshot, widget.cardId);
    final plan = CardEngine.planPayment(
      card,
      snapshot.transactions,
      _amount,
      toward: _target,
    );
    final settled = plan
        .where((p) => p.end.year != 1970)
        .fold<double>(0, (s, p) => s + p.amount);
    final intoCredit = plan
        .where((p) => p.end.year == 1970)
        .fold<double>(0, (s, p) => s + p.amount);
    final afterDue = (state.totalDue - settled).clamp(0.0, double.infinity);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumSheetHeader(
          icon: 'cards',
          title: 'Pay ${card.name}',
          subtitle: state.totalDue > 0
              ? '${rupee(state.totalDue)} due · min ${rupee(state.minimumDue)}'
              : 'No statement due — any payment becomes credit',
          accent: c.ac,
        ),
        const SizedBox(height: 16),
        _AmountCard(
          controller: _input,
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (state.totalDue > 0)
              _quick(
                'Total due ${rupee(state.totalDue)}',
                state.totalDue,
                clearTarget: true,
              ),
            if (state.minimumDue > 0)
              _quick(
                'Minimum ${rupee(state.minimumDue)}',
                state.minimumDue,
                clearTarget: true,
              ),
            if (state.balance > 0)
              _quick(
                'Full balance ${rupee(state.balance)}',
                state.balance,
                clearTarget: true,
              ),
          ],
        ),
        if (state.statements.where((s) => s.remaining > 0).length > 1) ...[
          const SizedBox(height: 10),
          AppSelect<String>(
            value: _target == null ? 'auto' : _target!.toIso8601String(),
            options: [
              const AppSelectOption('auto', 'Auto · oldest unpaid first'),
              for (final s in state.statements.where((s) => s.remaining > 0))
                AppSelectOption(
                  s.end.toIso8601String(),
                  'Statement ${dayMonth(s.start)} – ${dayMonth(s.end)} · '
                      '${rupee(s.remaining)} left',
                ),
            ],
            onChanged: (value) => setState(() {
              _target = value == null || value == 'auto'
                  ? null
                  : DateTime.parse(value);
            }),
          ),
        ],
        const SizedBox(height: 10),
        LabeledField(
          label: 'Pay from',
          child: AppSelect<String>(
            value: _accountId,
            options: [
              for (final account in snapshot.accounts)
                AppSelectOption(
                  account.id,
                  '${account.name} · ${rupee(account.balance)}',
                ),
            ],
            onChanged: (value) => setState(() => _accountId = value),
          ),
        ),
        const SizedBox(height: 14),
        _PlanPreview(
          plan: plan,
          settled: settled,
          intoCredit: intoCredit,
          afterDue: afterDue,
          statements: state.statements,
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: _amount <= 0 ? 'Enter an amount' : 'Pay ${rupee(_amount)}',
          onTap: _amount <= 0 ? null : _pay,
        ),
      ],
    );
  }

  Widget _quick(String label, double value, {bool clearTarget = false}) =>
      AppPill(
        label: label,
        onTap: () => setState(() {
          _input.text = value.round().toString();
          if (clearTarget) _target = null;
        }),
      );
}

class _AmountCard extends StatelessWidget {
  const _AmountCard({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      decoration: BoxDecoration(
        color: c.c2,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.ln),
      ),
      child: Row(
        children: [
          Text('₹', style: AppTypography.serif(size: 34, color: c.mu)),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => onChanged(),
              style: AppTypography.serif(
                size: 38,
                color: c.tx,
                letterSpacing: -0.8,
                height: 1.05,
              ),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                hintText: '0',
                hintStyle: AppTypography.serif(size: 38, color: c.mu),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanPreview extends StatelessWidget {
  const _PlanPreview({
    required this.plan,
    required this.settled,
    required this.intoCredit,
    required this.afterDue,
    required this.statements,
  });

  final List<({DateTime end, double amount})> plan;
  final double settled;
  final double intoCredit;
  final double afterDue;
  final List<CardCycleInfo> statements;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final rows = <Widget>[];
    for (final part in plan) {
      if (part.end.year == 1970) continue;
      CardCycleInfo? match;
      for (final s in statements) {
        if (s.end.isAtSameMomentAs(part.end)) match = s;
      }
      rows.add(
        DetailRow(
          label: match == null
              ? 'Statement'
              : 'Statement ${dayMonth(match.start)} – ${dayMonth(match.end)}',
          value: rupee(part.amount),
          sub: match?.status == StatementStatus.overdue ? 'clears overdue' : null,
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.c1,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.ln),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PremiumLabel('What this will settle'),
          if (rows.isEmpty)
            Text(
              'No open statements — the whole amount becomes a credit on the card.',
              style: AppTypography.sans(size: 12, color: c.mu),
            )
          else
            ...rows,
          if (intoCredit > 0) ...[
            const SizedBox(height: 6),
            Text(
              '${rupee(intoCredit)} stays as a credit balance on the card.',
              style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
            ),
          ],
          if (settled > 0) ...[
            const SizedBox(height: 8),
            Text(
              afterDue > 0
                  ? '${rupee(afterDue)} will remain due after this payment.'
                  : 'This clears everything you owe on the card.',
              style: AppTypography.sans(
                size: 11,
                color: afterDue > 0 ? c.mu : c.ac,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Payment history
// ═══════════════════════════════════════════════════════════════════════════

Future<void> showCardPaymentsSheet(BuildContext context, String cardId) {
  return showAppSheet<void>(
    context,
    (_) => _CardPaymentsSheet(cardId: cardId),
  );
}

class _CardPaymentsSheet extends ConsumerWidget {
  const _CardPaymentsSheet({required this.cardId});

  final String cardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final card = snapshot.cardById(cardId);
    if (card == null) return const SizedBox.shrink();
    final entries = card.payments.indexed.toList()
      ..sort((a, b) => b.$2.date.compareTo(a.$2.date));
    final total = card.payments.fold<double>(0, (s, p) => s + p.amount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumSheetHeader(
          icon: 'receipt',
          title: 'Payments',
          subtitle: '${card.name} · ${rupee(total)} paid in total',
          accent: c.ac,
        ),
        const SizedBox(height: 12),
        if (entries.isEmpty)
          Text(
            'No payments recorded yet.',
            style: AppTypography.sans(size: 13, color: c.mu),
          )
        else
          for (final entry in entries)
            _PaymentTile(
              payment: entry.$2,
              accountName:
                  snapshot.accountById(entry.$2.accountId)?.name ?? 'Account',
              onTap: () => _openActions(
                context,
                ref,
                card: card,
                index: entry.$1,
                payment: entry.$2,
              ),
            ),
      ],
    );
  }

  Future<void> _openActions(
    BuildContext context,
    WidgetRef ref, {
    required CreditCard card,
    required int index,
    required CardPayment payment,
  }) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _PaymentActionSheet(payment: payment),
    );
    if (action == null || !context.mounted) return;
    final repo = ref.read(cardRepositoryProvider);
    try {
      if (action == 'edit') {
        Navigator.of(context).pop();
        showPayCardSheet(
          context,
          card.id,
          initialAmount: payment.amount,
        );
        return;
      }
      if (action == 'delete') {
        await repo.deleteCardPayment(card.id, index);
        if (!context.mounted) return;
        Navigator.of(context).pop();
        ref.read(toastProvider.notifier).show('Payment removed');
      }
    } catch (_) {
      ref.read(toastProvider.notifier).show('Could not update the payment');
    }
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({
    required this.payment,
    required this.accountName,
    required this.onTap,
  });

  final CardPayment payment;
  final String accountName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.ln))),
        child: Row(
          children: [
            SpendIcon('arrowRight', size: 16, color: c.ac),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(dayLabel(payment.date),
                      style: AppTypography.sans(size: 13, color: c.tx)),
                  Text(
                    'from $accountName'
                    '${payment.statementEnd != null ? ' · settles ${dayMonth(payment.statementEnd!)}' : ' · credit'}',
                    style: AppTypography.sans(size: 11, color: c.mu),
                  ),
                ],
              ),
            ),
            Text(
              rupee(payment.amount),
              style: AppTypography.sans(
                size: 14,
                color: c.tx,
                weight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentActionSheet extends StatelessWidget {
  const _PaymentActionSheet({required this.payment});

  final CardPayment payment;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.c1,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: c.ln),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    '${rupee(payment.amount)} · ${dayLabel(payment.date)}',
                    style: AppTypography.sans(size: 14, color: c.tx),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            ListTile(
              leading: SpendIcon('trash', size: 18, color: c.co),
              title: Text(
                'Delete payment',
                style: AppTypography.sans(size: 14, color: c.co),
              ),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
            ListTile(
              leading: SpendIcon('refresh', size: 18, color: c.tx),
              title: Text(
                'Correct amount',
                style: AppTypography.sans(size: 14, color: c.tx),
              ),
              onTap: () => Navigator.of(context).pop('edit'),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Manage card
// ═══════════════════════════════════════════════════════════════════════════

Future<void> showManageCardSheet(BuildContext context, String cardId) {
  return showAppSheet<void>(context, (_) => _ManageCardSheet(cardId: cardId));
}

class _ManageCardSheet extends ConsumerStatefulWidget {
  const _ManageCardSheet({required this.cardId});

  final String cardId;

  @override
  ConsumerState<_ManageCardSheet> createState() => _ManageCardSheetState();
}

class _ManageCardSheetState extends ConsumerState<_ManageCardSheet> {
  late final TextEditingController _name;
  late final TextEditingController _holder;
  late final TextEditingController _limit;
  late final TextEditingController _statementDay;
  late final TextEditingController _dueDay;
  late final TextEditingController _opening;
  late final TextEditingController _rewardRate;

  @override
  void initState() {
    super.initState();
    final card = ref.read(financeSnapshotProvider).cardById(widget.cardId);
    _name = TextEditingController(text: card?.name ?? '');
    _holder = TextEditingController(text: card?.cardHolder ?? '');
    _limit = TextEditingController(text: card?.limit.round().toString() ?? '');
    _statementDay = TextEditingController(
      text: (card?.statementDay ?? 20).toString(),
    );
    _dueDay = TextEditingController(text: (card?.dueDay ?? 10).toString());
    _opening = TextEditingController(
      text: (card?.openingOutstanding ?? 0).round().toString(),
    );
    _rewardRate = TextEditingController(text: '${card?.rewardRate ?? 0}');
  }

  @override
  void dispose() {
    _name.dispose();
    _holder.dispose();
    _limit.dispose();
    _statementDay.dispose();
    _dueDay.dispose();
    _opening.dispose();
    _rewardRate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final snapshot = ref.read(financeSnapshotProvider);
    final card = snapshot.cardById(widget.cardId);
    if (card == null) return;
    final sd = int.tryParse(_statementDay.text) ?? card.statementDay;
    final dd = int.tryParse(_dueDay.text) ?? card.dueDay;
    if (sd < 1 || sd > 28 || dd < 1 || dd > 28) {
      ref.read(toastProvider.notifier).show('Billing days must be 1–28');
      return;
    }
    final updated = card.copyWith(
      name: _name.text.trim().isEmpty ? card.name : _name.text.trim(),
      cardHolder: _holder.text.trim(),
      limit: double.tryParse(_limit.text) ?? card.limit,
      statementDay: sd,
      dueDay: dd,
      openingOutstanding: double.tryParse(_opening.text) ?? card.openingOutstanding,
      rewardRate: int.tryParse(_rewardRate.text) ?? card.rewardRate,
    );
    await ref.read(cardRepositoryProvider).updateCard(updated);
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('Card updated');
  }

  Future<void> _remove() async {
    final keep = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: context.spend.c1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          'Remove this card?',
          style: AppTypography.serif(size: 22, color: context.spend.tx),
        ),
        content: Text(
          'Your spending stays in the ledger but is no longer tied to the '
          'card.',
          style: AppTypography.sans(
            size: 13,
            color: context.spend.mu,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('Cancel',
                style: AppTypography.sans(size: 14, color: context.spend.mu)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Remove',
              style: AppTypography.sans(
                size: 14,
                color: context.spend.co,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (keep != true) return;
    await ref.read(cardRepositoryProvider).removeCard(widget.cardId);
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('Card removed');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final card = snapshot.cardById(widget.cardId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PremiumSheetHeader(
          icon: 'cards',
          title: 'Manage card',
          subtitle: 'Billing setup and what you currently owe.',
        ),
        const SizedBox(height: 12),
        AppButton(
          label: 'Customise how this card looks',
          centered: true,
          leading: const SpendIcon('image', size: 15),
          onTap: () {
            final card = ref.read(financeSnapshotProvider).cardById(widget.cardId);
            if (card == null) return;
            Navigator.of(context).pop();
            showEditCardSheet(context, card);
          },
        ),
        const SizedBox(height: 16),
        const PremiumLabel('Card name'),
        PremiumField(controller: _name, hint: 'Card name'),
        const SizedBox(height: 12),
        const PremiumLabel('Cardholder name'),
        PremiumField(controller: _holder, hint: 'Cardholder name'),
        const SizedBox(height: 12),
        const PremiumLabel('Credit limit'),
        PremiumField(
          controller: _limit,
          hint: 'Credit limit',
          number: true,
          prefix: '₹ ',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('Statement day'),
                  PremiumField(
                    controller: _statementDay,
                    hint: '1–28',
                    number: true,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('Due day'),
                  PremiumField(
                    controller: _dueDay,
                    hint: '1–28',
                    number: true,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const PremiumLabel('Balance owed today'),
        PremiumField(
          controller: _opening,
          hint: '0',
          number: true,
          prefix: '₹ ',
        ),
        const SizedBox(height: 6),
        Text(
          'Set this to what your bank shows now if it differs — payments '
          'after today are tracked on top.',
          style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
        ),
        const SizedBox(height: 12),
        const PremiumLabel('Reward points per ₹1,000 spent'),
        PremiumField(
          controller: _rewardRate,
          hint: '0',
          number: true,
        ),
        const SizedBox(height: 6),
        if (card != null)
          _StatementsPreview(statements: _cardState(snapshot, widget.cardId).statements),
        const SizedBox(height: 8),
        PrimaryButton(label: 'Save changes', onTap: _save),
        AppButton(
          label: 'Remove card',
          color: c.co,
          centered: true,
          onTap: _remove,
        ),
      ],
    );
  }
}

/// Real statement history, replacing the old hard-coded demo rows.
class _StatementsPreview extends StatelessWidget {
  const _StatementsPreview({required this.statements});

  final List<CardCycleInfo> statements;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    if (statements.isEmpty) {
      return Text(
        'No statements yet — spending will appear here once the first cycle '
        'closes.',
        style: AppTypography.sans(size: 12, color: c.mu),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionCaption(
          'Statement history',
          margin: EdgeInsets.only(top: 10, bottom: 6),
        ),
        for (final s in statements)
          KeyValueRow(
            label: '${shortDate(s.end)} · closes',
            value: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MoneyText(
                  rupee(s.charged),
                  style: AppTypography.sans(size: 14, color: c.tx),
                ),
                const SizedBox(width: 10),
                AppPill(
                  label: s.status.label,
                  textColor: s.status.color(c),
                  background: c.c1,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
