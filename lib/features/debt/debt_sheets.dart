import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_icons.dart';
import '../../../core/widgets/app_pill.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_toggle.dart';
import '../../../core/widgets/field_label.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/premium_sheet.dart';
import '../../../core/widgets/segmented_control.dart';
import '../../../data/models/loan.dart';
import '../../../data/repositories/i_loan_repository.dart';
import '../../../data/services/loan_engine.dart';
import 'debt_widgets.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Log payment
// ═══════════════════════════════════════════════════════════════════════════

Future<void> showLogPaymentSheet(
  BuildContext context,
  String loanId, {
  LoanPaymentKind kind = LoanPaymentKind.emi,
  LoanPayment? paymentToEdit,
  int? editIndex,
}) {
  return showAppSheet<void>(
    context,
    (_) => _LogPaymentSheet(
      loanId: loanId,
      initialKind: kind,
      edit: paymentToEdit,
      editIndex: editIndex,
    ),
  );
}

class _LogPaymentSheet extends ConsumerStatefulWidget {
  const _LogPaymentSheet({
    required this.loanId,
    required this.initialKind,
    this.edit,
    this.editIndex,
  });

  final String loanId;
  final LoanPaymentKind initialKind;
  final LoanPayment? edit;
  final int? editIndex;

  @override
  ConsumerState<_LogPaymentSheet> createState() => _LogPaymentSheetState();
}

class _LogPaymentSheetState extends ConsumerState<_LogPaymentSheet> {
  late LoanPaymentKind _kind;
  late final TextEditingController _amount;
  late final TextEditingController _customInterest;
  late DateTime _date;
  String? _accountId;
  int _catchUp = 1;
  bool _splitOpen = false;
  bool _customSplit = false;
  bool _saving = false;
  bool get _isEdit => widget.edit != null;

  Loan? get _loan => ref.read(financeSnapshotProvider).loanById(widget.loanId);

  @override
  void initState() {
    super.initState();
    final snapshot = ref.read(financeSnapshotProvider);
    final loan = snapshot.loanById(widget.loanId);
    final edit = widget.edit;
    _kind = edit?.kind ?? widget.initialKind;
    _date = edit?.date ?? DateTime.now();
    _amount = TextEditingController(
      text: (edit?.amount ?? loan?.emi ?? 0).round().toString(),
    );
    _customInterest = TextEditingController(
      text: (edit?.interest ?? 0).round().toString(),
    );
    _customSplit = edit != null;
    final sourceIds = [
      ...snapshot.accounts.map((a) => a.id),
      ...snapshot.cards.map((c) => c.id),
    ];
    final ledgerTxId = edit?.ledgerTxId;
    final existing = ledgerTxId == null
        ? null
        : snapshot.transactions.where((t) => t.id == ledgerTxId).firstOrNull;
    final preferred = existing?.cardId ?? existing?.accountId;
    if (preferred != null && sourceIds.contains(preferred)) {
      _accountId = preferred;
    } else if (sourceIds.isNotEmpty) {
      _accountId = sourceIds.first;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _customInterest.dispose();
    super.dispose();
  }

  double get _entered => double.tryParse(_amount.text) ?? 0;

  double get _customInterestValue => double.tryParse(_customInterest.text) ?? 0;

  LoanPayment? get _editPayment => widget.edit;

  /// The engine split for the current inputs, excluding the edited payment.
  PaymentSplit _splitFor(Loan loan) {
    final exclude = _isEdit ? _editPayment?.ledgerTxId : null;
    return LoanEngine.split(
      loan: loan,
      amount: _entered,
      date: _date,
      kind: _kind,
      interestOverride: _customSplit ? _customInterestValue : null,
      excludeTxId: exclude,
    );
  }

  bool get _catchUpPossible =>
      !_isEdit &&
      _kind == LoanPaymentKind.emi &&
      (_loan != null);
  List<DateTime> get _catchUpDates {
    final loan = _loan;
    if (loan == null || _catchUp <= 1) return const [];
    return LoanEngine.unpaidEmiDatesBefore(loan, _date, count: _catchUp);
  }

  Future<void> _save() async {
    final loan = _loan;
    if (loan == null || _saving) return;
    if (_entered <= 0) {
      _toast('Enter an amount greater than zero');
      return;
    }
    final accountId = _accountId ?? '';
    if (accountId.isEmpty) {
      _toast('Add an account or card first to record where the money came from');
      return;
    }
    _saving = true;
    final repo = ref.read(loanRepositoryProvider);
    try {
      if (_isEdit) {
        await repo.editLoanPayment(
          loanId: loan.id,
          index: widget.editIndex!,
          amount: _entered,
          date: _date,
          kind: _kind,
          interestOverride: _customSplit ? _customInterestValue : null,
          accountId: accountId,
        );
      } else {
        await repo.recordLoanPayment(
          LoanPaymentRequest(
            loanId: loan.id,
            amount: _entered,
            date: _date,
            kind: _kind,
            accountId: accountId,
            interestOverride: _customSplit ? _customInterestValue : null,
            catchUpCount: _catchUp,
          ),
        );
      }
    } catch (_) {
      _saving = false;
      _toast('Could not save the payment. Try again.');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show(
      _isEdit
          ? 'Payment updated'
          : _catchUp > 1
          ? '$_catchUp EMIs recorded'
          : 'Payment recorded',
    );
  }

  void _toast(String message) {
    ref.read(toastProvider.notifier).show(message);
  }

  void _setKind(LoanPaymentKind kind) {
    setState(() {
      _kind = kind;
      _catchUp = 1;
      final loan = _loan;
      if (loan != null) {
        _amount.text = switch (kind) {
          LoanPaymentKind.emi => loan.emi.round().toString(),
          LoanPaymentKind.partial => '',
          LoanPaymentKind.prepayment => '',
        };
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(financeSnapshotProvider);
    final loan = snapshot.loanById(widget.loanId);
    if (loan == null) return const SizedBox.shrink();
    final state = LoanEngine.state(loan);
    final split = _splitFor(loan);
    final catchUpDates = _catchUpDates;
    final accounts = snapshot.accounts;
    final cards = snapshot.cards;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumSheetHeader(
          icon: 'loan',
          title: _isEdit ? 'Edit payment' : 'Log payment',
          subtitle: '${loan.name} · ${money(state.currentBalance)} outstanding',
          accent: loan.type.color,
        ),
        const SizedBox(height: 16),
        if (!_isEdit)
          SegmentedControl<LoanPaymentKind>(
            margin: EdgeInsets.zero,
            options: const [
              SegmentedOption(LoanPaymentKind.emi, 'EMI'),
              SegmentedOption(LoanPaymentKind.partial, 'Part payment'),
              SegmentedOption(LoanPaymentKind.prepayment, 'Prepayment'),
            ],
            selected: _kind,
            onChanged: _setKind,
          ),
        if (_isEdit)
          PremiumNotice(
            text:
                'Editing re-splits interest and principal from your history, '
                'so the balance stays exact.',
          ),
        const SizedBox(height: 12),
        if (_catchUpPossible && state.nextEmi != null && state.nextEmi!.missed > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _CatchUpPicker(
              missed: state.nextEmi!.missed,
              value: _catchUp,
              onChanged: (value) => setState(() {
                _catchUp = value;
                _amount.text = (loan.emi * value).round().toString();
              }),
            ),
          ),
        _BigAmountField(
          controller: _amount,
          accent: loan.type.color,
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: _catchUp > 1 ? 'Payment date (catch-up ends on)' : 'Payment date',
          child: _DateButton(
            date: _date,
            onTap: () async {
              final picked = await _pickDate(context, _date);
              if (picked != null) setState(() => _date = picked);
            },
          ),
        ),
        const SizedBox(height: 14),
        if (accounts.isNotEmpty || cards.isNotEmpty)
          LabeledField(
            label: 'Paid from',
            child: AppSelect<String>(
              value: _accountId,
              options: [
                for (final account in accounts)
                  AppSelectOption(account.id, account.name),
                for (final card in cards)
                  AppSelectOption(
                    card.id,
                    card.last4.isEmpty
                        ? card.name
                        : '${card.name} ••${card.last4}',
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                _accountId = value;
                setState(() {});
              },
            ),
          )
        else
          const PremiumNotice(
            text: 'No accounts or cards yet — the payment will still reduce the '
                'balance, but it won\'t show in the ledger.',
          ),
        const SizedBox(height: 16),
        _SplitPreview(
          loan: loan,
          split: split,
          catchUpDates: catchUpDates,
          catchUpTotal: _entered,
          customSplit: _customSplit,
          customInterest: _customInterest,
          onToggleCustom: loan.rate > 0
              ? () => setState(() {
                  _customSplit = !_customSplit;
                  if (_customSplit) {
                    _customInterest.text =
                        split.interest.round().toString();
                  }
                })
              : null,
          onCustomChanged: () => setState(() {}),
          splitOpen: _splitOpen,
          onSplitToggle: () => setState(() => _splitOpen = !_splitOpen),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: _isEdit
              ? 'Save changes'
              : _catchUp > 1
              ? 'Record $_catchUp EMIs'
              : 'Record payment',
          onTap: _save,
        ),
      ],
    );
  }
}

class _CatchUpPicker extends StatelessWidget {
  const _CatchUpPicker({
    required this.missed,
    required this.value,
    required this.onChanged,
  });

  final int missed;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.co.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.co.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SpendIcon('info', size: 14, color: c.co),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$missed EMI${missed == 1 ? '' : 's'} overdue — catching up?',
                  style: AppTypography.sans(
                    size: 12,
                    color: c.tx,
                    weight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              AppPill(
                label: 'Just 1',
                active: value == 1,
                onTap: () => onChanged(1),
              ),
              for (var n = 2; n <= missed.clamp(1, 6); n++)
                AppPill(
                  label: '$n EMIs',
                  active: value == n,
                  onTap: () => onChanged(n),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BigAmountField extends StatefulWidget {
  const _BigAmountField({
    required this.controller,
    required this.onChanged,
    required this.accent,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;
  final Color accent;

  @override
  State<_BigAmountField> createState() => _BigAmountFieldState();
}

class _BigAmountFieldState extends State<_BigAmountField> {
  final _focus = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focused != _focus.hasFocus) {
        setState(() => _focused = _focus.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: c.c2,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _focused ? widget.accent.withValues(alpha: 0.55) : c.ln,
          width: _focused ? 1.3 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow('Amount'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6, top: 4),
                child: Text(
                  '₹',
                  style: AppTypography.serif(size: 34, color: c.mu),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => widget.onChanged(),
                  style: AppTypography.serif(
                    size: 40,
                    color: c.tx,
                    letterSpacing: -1,
                    height: 1.05,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    hintText: '0',
                    hintStyle: AppTypography.serif(size: 40, color: c.mu),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SplitPreview extends StatelessWidget {
  const _SplitPreview({
    required this.loan,
    required this.split,
    required this.catchUpDates,
    required this.catchUpTotal,
    required this.customSplit,
    required this.customInterest,
    required this.onToggleCustom,
    required this.onCustomChanged,
    required this.splitOpen,
    required this.onSplitToggle,
  });

  final Loan loan;
  final PaymentSplit split;
  final List<DateTime> catchUpDates;
  final double catchUpTotal;
  final bool customSplit;
  final TextEditingController customInterest;
  final VoidCallback? onToggleCustom;
  final VoidCallback onCustomChanged;
  final bool splitOpen;
  final VoidCallback onSplitToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final interestFree = LoanEngine.isInterestFree(loan);
    final catchUp = catchUpDates.length > 1;
    final after = split.balanceBefore - split.principal;
    final clamped = _isCapped(
      split.interest,
      split.principal,
      catchUp ? catchUpTotal : split.interest + split.principal,
    );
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
          Row(
            children: [
              Expanded(child: Eyebrow(catchUp ? 'Result after catch-up' : 'This payment')),
              if (interestFree)
                Text(
                  'Interest-free',
                  style: AppTypography.sans(size: 11, color: c.mu),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _SplitCell(
                  label: 'Interest',
                  value: interestFree ? '—' : rupee(split.interest),
                  color: c.co,
                ),
              ),
              Container(width: 1, height: 30, color: c.ln),
              Expanded(
                child: _SplitCell(
                  label: 'Principal',
                  value: rupee(
                    catchUp ? catchUpTotal - split.interest : split.principal,
                  ),
                  color: c.ac,
                ),
              ),
              Container(width: 1, height: 30, color: c.ln),
              Expanded(
                child: _SplitCell(
                  label: catchUp ? 'Balance' : 'Balance after',
                  value: money(after),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SplitBar(
            leadingShare: split.interest + split.principal <= 0
                ? 0
                : split.interest / (split.interest + split.principal),
            leadingColor: c.co,
            trailingColor: c.ac,
            height: 6,
          ),
          if (catchUp) ...[
            const SizedBox(height: 10),
            Text(
              '${catchUpDates.length} EMIs, one per due date: '
              '${catchUpDates.map((d) => dayMonth(d)).join(' · ')}. '
              'Each is split against the balance at that date.',
              style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
            ),
          ],
          if (interestFree) ...[
            const SizedBox(height: 10),
            Text(
              'This loan has a 0% rate — the full payment reduces principal.',
              style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
            ),
          ],
          if (clamped) ...[
            const SizedBox(height: 8),
            Text(
              'The amount is more than what is owed — it is capped at the '
              'balance (₹${formatNumber(split.balanceBefore)}).',
              style: AppTypography.sans(size: 11, color: c.co, height: 1.4),
            ),
          ],
          if (onToggleCustom != null) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: c.ln),
            Pressable(
              onTap: onToggleCustom,
              haptic: false,
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    SpendIcon(
                      splitOpen ? 'chevronDown' : 'chevronRight',
                      size: 13,
                      color: c.mu,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'The bank split it differently?',
                        style: AppTypography.sans(size: 12, color: c.mu),
                      ),
                    ),
                    if (customSplit)
                      Text(
                        rupee(customInterestValue(customInterest)),
                        style: AppTypography.sans(
                          size: 12,
                          color: c.tx,
                          weight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (splitOpen)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Interest portion on the bank statement',
                        style: AppTypography.sans(size: 11, color: c.mu),
                      ),
                    ),
                    SizedBox(
                      width: 120,
                      child: PremiumField(
                        controller: customInterest,
                        hint: 'Interest',
                        number: true,
                        onChanged: (_) => onCustomChanged(),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

double customInterestValue(TextEditingController controller) =>
    double.tryParse(controller.text) ?? 0;

/// True when the engine had to cap the payment below what was entered.
bool _isCapped(double interest, double principal, double entered) =>
    interest + principal < entered - 0.5;

class _SplitCell extends StatelessWidget {
  const _SplitCell({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.sans(size: 11, color: c.mu)),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.sans(
              size: 15,
              color: color ?? c.tx,
              weight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Add / edit loan
// ═══════════════════════════════════════════════════════════════════════════

Future<void> showLoanFormSheet(BuildContext context, {Loan? loan}) {
  return showAppSheet<void>(context, (_) => _LoanFormSheet(loan: loan));
}

enum _EmiSource { tenure, tenureFromEmi, custom }

class _LoanFormSheet extends ConsumerStatefulWidget {
  const _LoanFormSheet({this.loan});

  final Loan? loan;

  @override
  ConsumerState<_LoanFormSheet> createState() => _LoanFormSheetState();
}

class _LoanFormSheetState extends ConsumerState<_LoanFormSheet> {
  final _name = TextEditingController();
  final _lender = TextEditingController();
  final _original = TextEditingController();
  final _rate = TextEditingController(text: '9');
  final _emi = TextEditingController();
  final _years = TextEditingController();
  final _months = TextEditingController();
  final _balance = TextEditingController();
  LoanType _type = LoanType.personal;
  _EmiSource _source = _EmiSource.tenure;
  DateTime _start = DateTime.now();
  DateTime _firstEmi = DateTime(DateTime.now().year, DateTime.now().month + 1, 5);
  DateTime _balanceDate = DateTime.now();
  String? _accountId;
  bool _interestFree = false;
  bool _balanceTouched = false;
  DateTime? _nextDueOverride;
  bool _saving = false;

  Loan? get _editing => widget.loan;
  bool get _isEdit => _editing != null;

  double get _originalValue => double.tryParse(_original.text) ?? 0;
  double get _rateValue => _interestFree ? 0 : (double.tryParse(_rate.text) ?? 0);
  int get _monthsValue =>
      (int.tryParse(_years.text) ?? 0) * 12 + (int.tryParse(_months.text) ?? 0);
  double get _emiValue => double.tryParse(_emi.text) ?? 0;
  double get _balanceValue => double.tryParse(_balance.text) ?? 0;

  /// The EMI the app would quote for the entered terms.
  double get _computedEmi => LoanEngine.roundedEmi(
    _originalValue,
    _rateValue,
    _monthsValue,
  );

  /// The tenure implied by the entered EMI.
  int get _derivedMonths => LoanEngine.tenureFor(
    _originalValue,
    _rateValue,
    _emiValue,
  );

  @override
  void initState() {
    super.initState();
    final loan = _editing;
    if (loan != null) {
      _name.text = loan.name;
      _lender.text = loan.lender;
      _original.text = loan.original.round().toString();
      _rate.text = loan.rate.toString();
      _interestFree = LoanEngine.isInterestFree(loan);
      _emi.text = loan.emi.round().toString();
      _balance.text = loan.outstanding.round().toString();
      _balanceTouched = true;
      _type = loan.type;
      _start = loan.startDate;
      _firstEmi = loan.firstEmiDate ??
          LoanEngine.emiDateFor(loan, 0);
      _balanceDate = loan.balanceDate ?? DateTime.now();
      _nextDueOverride = loan.nextDueOverride;
      final tenure = loan.tenureMonths ?? 0;
      _years.text = (tenure ~/ 12).toString();
      _months.text = (tenure % 12).toString();
      _source = loan.customEmi ? _EmiSource.custom : _EmiSource.tenure;
      if (tenure == 0) _source = _EmiSource.tenureFromEmi;
    } else {
      _years.text = '5';
      _months.text = '0';
      final snapshot = ref.read(financeSnapshotProvider);
      if (snapshot.accounts.isNotEmpty) {
        _accountId = snapshot.accounts.first.id;
      } else if (snapshot.cards.isNotEmpty) {
        _accountId = snapshot.cards.first.id;
      }
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _lender,
      _original,
      _rate,
      _emi,
      _years,
      _months,
      _balance,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncEmi({bool force = false}) {
    if (_source == _EmiSource.custom && !force) return;
    if (_source == _EmiSource.tenureFromEmi) return;
    final months = _monthsValue;
    if (_originalValue <= 0 || months <= 0) return;
    final emi = _computedEmi;
    if (emi > 0) _emi.text = emi.round().toString();
  }

  void _resetToComputed() {
    setState(() {
      _source = _EmiSource.tenure;
      _syncEmi(force: true);
    });
  }

  /// A live preview loan with the current inputs, used for every projection.
  Loan? get _preview {
    if (_originalValue <= 0) return null;
    final months = _source == _EmiSource.tenureFromEmi ? _derivedMonths : _monthsValue;
    final emi = _source == _EmiSource.tenureFromEmi ? _emiValue : _computedEmi;
    if (emi <= 0) return null;
    return Loan(
      id: 'preview',
      name: _name.text.isEmpty ? 'Loan' : _name.text,
      lender: _lender.text,
      type: _type,
      outstanding: _originalValue,
      original: _originalValue,
      rate: _rateValue,
      emi: emi,
      emiDay: _firstEmi.day,
      tenureMonths: months > 0 ? months : null,
      startDate: _start,
      firstEmiDate: _firstEmi,
    );
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _originalValue > 0 &&
      (_rateValue >= 0) &&
      (_source == _EmiSource.tenureFromEmi ? _emiValue > 0 : _computedEmi > 0) &&
      (_source != _EmiSource.tenure || _monthsValue > 0);

  Future<void> _save() async {
    if (!_valid || _saving) {
      ref.read(toastProvider.notifier).show(
        'Fill in the name, amount and EMI or tenure',
      );
      return;
    }
    _saving = true;
    final repo = ref.read(loanRepositoryProvider);
    final preview = _preview!;
    final balance = _balanceValue > 0 ? _balanceValue : _originalValue;
    try {
      if (_isEdit) {
        final existing = _editing!;
        var updated = existing.copyWith(
          name: _name.text.trim(),
          lender: _lender.text.trim(),
          type: _type,
          original: _originalValue,
          rate: _rateValue,
          emi: preview.emi,
          emiDay: _firstEmi.day,
          customEmi: _source == _EmiSource.custom,
          tenureMonths: preview.tenureMonths,
          startDate: _start,
          firstEmiDate: _firstEmi,
          nextDueOverride: _nextDueOverride,
          clearNextDueOverride: _nextDueOverride == null,
        );
        // Only move the anchor when the user actually changed the balance.
        final anchorChanged = _balanceTouched &&
            balance.round() != existing.outstanding.round();
        if (anchorChanged) {
          updated = LoanEngine.reconcile(
            updated,
            balance: balance,
            date: _balanceDate,
          );
        }
        await repo.updateLoan(updated);
      } else {
        var loan = preview.copyWith(
          name: _name.text.trim(),
          lender: _lender.text.trim(),
          type: _type,
          original: _originalValue,
          customEmi: _source == _EmiSource.custom,
        );
        loan = LoanEngine.anchored(loan, balance: balance, date: _balanceDate);
        await repo.addLoan(loan);
      }
    } catch (error) {
      _saving = false;
      ref
          .read(toastProvider.notifier)
          .show(
            _isEdit
                ? 'Could not update the loan: ${_shortError(error)}'
                : 'Could not add the loan: ${_shortError(error)}',
          );
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show(
      _isEdit ? 'Loan updated' : 'Loan added — it\'s ready to track',
    );
  }

  /// A compact, readable error for the toast (first line, trimmed).
  String _shortError(Object error) {
    final text = error.toString().replaceFirst('Exception: ', '');
    final line = text.split('\n').first.trim();
    return line.length > 90 ? '${line.substring(0, 90)}…' : line;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final preview = _preview;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumSheetHeader(
          icon: 'loan',
          title: _isEdit ? 'Edit loan' : 'Add a loan',
          subtitle: _isEdit
              ? 'Update the terms. Your payment log stays untouched.'
              : 'Tell us what you\'re paying — we\'ll do the maths.',
          accent: _type.color,
        ),
        const SizedBox(height: 16),
        PremiumLabel('Loan type'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in LoanType.values)
              AppPill(
                label: type.label.replaceAll(' loan', ''),
                active: _type == type,
                color: type.color,
                onTap: () => setState(() => _type = type),
              ),
          ],
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Name',
          required: true,
          child: PremiumField(
            controller: _name,
            hint: 'e.g. Home loan',
            icon: 'loan',
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Lender',
          child: PremiumField(
            controller: _lender,
            hint: 'e.g. HDFC Bank',
            capitalization: TextCapitalization.words,
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Original loan amount',
          required: true,
          child: PremiumField(
            controller: _original,
            hint: '₹ amount sanctioned',
            number: true,
            prefix: '₹ ',
            onChanged: (_) {
              setState(() {
                _syncEmi();
                if (!_balanceTouched) {
                  _balance.text = _original.text;
                }
              });
            },
          ),
        ),
        const SizedBox(height: 12),
        if (!_interestFree) ...[
          LabeledField(
            label: 'Interest rate (p.a.)',
            child: PremiumField(
              controller: _rate,
              hint: 'e.g. 9.5',
              number: true,
              suffix: '%',
              onChanged: (_) => setState(_syncEmi),
            ),
          ),
          const SizedBox(height: 12),
        ],
        LabeledField(
          label: 'How do you know the EMI?',
          child: SegmentedControl<_EmiSource>(
            margin: EdgeInsets.zero,
            options: const [
              SegmentedOption(_EmiSource.tenure, 'By tenure'),
              SegmentedOption(_EmiSource.tenureFromEmi, 'By EMI'),
              SegmentedOption(_EmiSource.custom, 'Custom'),
            ],
            selected: _source,
            onChanged: (value) => setState(() {
              _source = value;
              if (value == _EmiSource.tenureFromEmi &&
                  _emiValue <= 0) {
                _emi.text = _computedEmi.round().toString();
              }
              _syncEmi();
            }),
          ),
        ),
        if (_source == _EmiSource.tenure) ...[
          Row(
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Tenure · years',
                  child: PremiumField(
                    controller: _years,
                    hint: '0',
                    number: true,
                    onChanged: (_) => setState(_syncEmi),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LabeledField(
                  label: 'months',
                  child: PremiumField(
                    controller: _months,
                    hint: '0',
                    number: true,
                    onChanged: (_) => setState(_syncEmi),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LabeledField(
            label: 'Monthly EMI',
            child: _ReadOnlyValue(
              value: '₹${formatNumber(_computedEmi)}',
              caption: _computedEmi > 0
                  ? 'Computed from amount, rate and tenure'
                  : 'Enter the amount and tenure',
            ),
          ),
        ] else if (_source == _EmiSource.tenureFromEmi) ...[
          LabeledField(
            label: 'Monthly EMI',
            child: PremiumField(
              controller: _emi,
              hint: 'EMI you pay',
              number: true,
              prefix: '₹ ',
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 12),
          LabeledField(
            label: 'Tenure',
            child: _ReadOnlyValue(
              value: _derivedMonths > 0
                  ? '${monthsLabel(_derivedMonths)} · $_derivedMonths EMIs'
                  : 'EMI too low to clear the loan',
            ),
          ),
        ] else ...[
          LabeledField(
            label: 'Monthly EMI',
            child: PremiumField(
              controller: _emi,
              hint: 'EMI you pay',
              number: true,
              prefix: '₹ ',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Tenure · years (optional)',
                  child: PremiumField(
                    controller: _years,
                    hint: '0',
                    number: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LabeledField(
                  label: 'months',
                  child: PremiumField(
                    controller: _months,
                    hint: '0',
                    number: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AppPill(
            label: 'Reset to computed EMI',
            color: c.mu,
            onTap: _resetToComputed,
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: LabeledField(
                label: 'Loan started',
                child: _DateButton(
                  date: _start,
                  onTap: () async {
                    final picked = await _pickDate(context, _start);
                    if (picked != null) setState(() => _start = picked);
                  },
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LabeledField(
                label: 'First EMI',
                child: _DateButton(
                  date: _firstEmi,
                  onTap: () async {
                    final picked = await _pickDate(context, _firstEmi);
                    if (picked != null) setState(() => _firstEmi = picked);
                  },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: LabeledField(
                label: _isEdit ? 'Balance now' : 'Current balance',
                child: PremiumField(
                  controller: _balance,
                  hint: 'Amount outstanding',
                  number: true,
                  prefix: '₹ ',
                  onChanged: (_) {
                    _balanceTouched = true;
                    setState(() {});
                  },
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LabeledField(
                label: 'As of',
                child: _DateButton(
                  date: _balanceDate,
                  onTap: () async {
                    final picked = await _pickDate(context, _balanceDate);
                    if (picked != null) {
                      setState(() {
                        _balanceDate = picked;
                        _balanceTouched = true;
                      });
                    }
                  },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _isEdit
              ? 'Only change this if your lender shows a different balance.'
              : 'Leave it at the full amount for a new loan, or enter what you '
                  'actually owe today if you\'re already paying it.',
          style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
        ),
        if (snapshot.accounts.isNotEmpty || snapshot.cards.isNotEmpty) ...[
          const SizedBox(height: 12),
          LabeledField(
            label: 'Pay EMIs from',
            child: AppSelect<String>(
              value: _accountId,
              options: [
                for (final account in snapshot.accounts)
                  AppSelectOption(account.id, account.name),
                for (final card in snapshot.cards)
                  AppSelectOption(
                    card.id,
                    card.last4.isEmpty
                        ? card.name
                        : '${card.name} ••${card.last4}',
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _accountId = value);
              },
            ),
          ),
        ],
        if (_isEdit) ...[
          const SizedBox(height: 14),
          _NextDueOverride(
            value: _nextDueOverride,
            onChanged: (value) => setState(() => _nextDueOverride = value),
            onPick: () async {
              final picked = await _pickDate(
                context,
                _nextDueOverride ?? DateTime.now(),
              );
              if (picked != null) setState(() => _nextDueOverride = picked);
            },
          ),
        ],
        const SizedBox(height: 16),
        if (preview != null) _PreviewCard(loan: preview),
        const SizedBox(height: 16),
        PrimaryButton(
          label: _isEdit ? 'Save changes' : 'Add loan',
          onTap: _save,
        ),
      ],
    );
  }
}

/// The live projection shown at the bottom of the add/edit sheet.
class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.loan});

  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final schedule = LoanEngine.project(
      balance: loan.outstanding > 0 ? loan.outstanding : loan.original,
      annualRate: loan.rate,
      emi: loan.emi,
      emiDay: loan.firstEmiDate?.day ?? loan.emiDay,
      from: loan.startDate,
    );
    final c = context.spend;
    final firstInterest = schedule.entries.isEmpty
        ? 0.0
        : schedule.entries.first.interest;
    final total = loan.outstanding + schedule.totalInterest;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [loan.type.color.withValues(alpha: 0.12), c.c1],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: loan.type.color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow('What this looks like', color: loan.type.color),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _PreviewMetric(
                  label: 'Monthly EMI',
                  value: rupee(loan.emi),
                ),
              ),
              Expanded(
                child: _PreviewMetric(
                  label: schedule.stalled ? 'Payoff' : 'Loan ends',
                  value: schedule.stalled
                      ? 'Never at this EMI'
                      : monthLabel(schedule.endDate ?? loan.startDate),
                  danger: schedule.stalled,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _PreviewMetric(
                  label: 'Total interest',
                  value: rupee(schedule.totalInterest),
                ),
              ),
              Expanded(
                child: _PreviewMetric(
                  label: 'Total to pay',
                  value: money(total),
                ),
              ),
            ],
          ),
          if (firstInterest > 0) ...[
            const SizedBox(height: 10),
            Text(
              'Of each EMI, ₹${formatNumber(firstInterest)} is interest in the '
              'first month — it shrinks as the balance falls.',
              style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _PreviewMetric extends StatelessWidget {
  const _PreviewMetric({
    required this.label,
    required this.value,
    this.danger = false,
  });

  final String label;
  final String value;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.sans(size: 11, color: c.mu)),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.sans(
            size: 15,
            color: danger ? c.co : c.tx,
            weight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _NextDueOverride extends StatelessWidget {
  const _NextDueOverride({
    required this.value,
    required this.onChanged,
    required this.onPick,
  });

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.c2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.ln),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Next EMI date',
                      style: AppTypography.sans(size: 13, color: c.tx),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value == null
                          ? 'Inferred from your payments'
                          : 'Overridden to ${fullDate(value!)}',
                      style: AppTypography.sans(size: 11, color: c.mu),
                    ),
                  ],
                ),
              ),
              AppToggle(
                value: value != null,
                onChanged: (on) => onChanged(
                  on ? (value ?? DateTime.now().add(const Duration(days: 30))) : null,
                ),
              ),
            ],
          ),
          if (value != null) ...[
            const SizedBox(height: 10),
            Pressable(
              onTap: onPick,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: c.c1,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.ln),
                ),
                child: Row(
                  children: [
                    SpendIcon('calendar', size: 14, color: c.mu),
                    const SizedBox(width: 8),
                    Text(
                      fullDate(value!),
                      style: AppTypography.sans(size: 13, color: c.tx),
                    ),
                    const Spacer(),
                    SpendIcon('chevronRight', size: 13, color: c.mu),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Use this after a moratorium or a payment holiday: the app will '
              'not flag any EMI as missed until then.',
              style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReadOnlyValue extends StatelessWidget {
  const _ReadOnlyValue({required this.value, this.caption});

  final String value;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.c2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.ln),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              value,
              style: AppTypography.serif(size: 22, color: c.tx),
            ),
          ),
          if (caption != null)
            Flexible(
              child: Text(
                caption!,
                textAlign: TextAlign.right,
                style: AppTypography.sans(size: 10, color: c.mu),
              ),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Reconcile
// ═══════════════════════════════════════════════════════════════════════════

Future<void> showReconcileSheet(BuildContext context, String loanId) {
  return showAppSheet<void>(context, (_) => _ReconcileSheet(loanId: loanId));
}

class _ReconcileSheet extends ConsumerStatefulWidget {
  const _ReconcileSheet({required this.loanId});

  final String loanId;

  @override
  ConsumerState<_ReconcileSheet> createState() => _ReconcileSheetState();
}

class _ReconcileSheetState extends ConsumerState<_ReconcileSheet> {
  late final TextEditingController _balance;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final loan = ref.read(financeSnapshotProvider).loanById(widget.loanId);
    _balance = TextEditingController(
      text: (loan?.outstanding ?? 0).round().toString(),
    );
  }

  @override
  void dispose() {
    _balance.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = double.tryParse(_balance.text) ?? -1;
    if (value < 0 || _saving) {
      ref.read(toastProvider.notifier).show('Enter the bank\'s balance');
      return;
    }
    _saving = true;
    try {
      await ref.read(loanRepositoryProvider).reconcileLoan(
        loanId: widget.loanId,
        balance: value,
        date: _date,
      );
    } catch (_) {
      _saving = false;
      ref.read(toastProvider.notifier).show('Could not update the balance');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('Balance reconciled');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final loan = ref.watch(financeSnapshotProvider).loanById(widget.loanId);
    if (loan == null) return const SizedBox.shrink();
    final state = LoanEngine.state(loan);
    final entered = double.tryParse(_balance.text) ?? 0;
    final diff = entered - state.currentBalance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PremiumSheetHeader(
          icon: 'refresh',
          title: 'Reconcile balance',
          subtitle: 'Match the app to what your lender says.',
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.c2,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.ln),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow('App balance now'),
                    const SizedBox(height: 2),
                    Text(
                      rupee(state.currentBalance),
                      style: AppTypography.serif(size: 24, color: c.tx),
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 36, color: c.ln),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow('Difference'),
                    const SizedBox(height: 2),
                    Text(
                      entered == state.currentBalance
                          ? 'None'
                          : '${diff < 0 ? '−' : '+'}${rupee(diff.abs())}',
                      style: AppTypography.serif(
                        size: 24,
                        color: diff.abs() < 1 ? c.tx : c.co,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: 'Bank says the balance is',
          child: PremiumField(
            controller: _balance,
            hint: 'Amount',
            number: true,
            prefix: '₹ ',
            large: true,
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'As of',
          child: _DateButton(
            date: _date,
            onTap: () async {
              final picked = await _pickDate(context, _date);
              if (picked != null) setState(() => _date = picked);
            },
          ),
        ),
        const SizedBox(height: 10),
        PremiumNotice(
          text: 'This becomes the new anchor. Your payments from this date '
              'on still apply, so every balance after it is the bank\'s own '
              'number plus your logged payments.',
        ),
        const SizedBox(height: 12),
        PrimaryButton(label: 'Reconcile', onTap: _save),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Shared controls
// ═══════════════════════════════════════════════════════════════════════════

class _DateButton extends StatelessWidget {
  const _DateButton({required this.date, required this.onTap});

  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: c.c2,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.ln),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                fullDate(date),
                style: AppTypography.sans(size: 14, color: c.tx),
              ),
            ),
            SpendIcon('calendar', size: 15, color: c.mu),
          ],
        ),
      ),
    );
  }
}

Future<DateTime?> _pickDate(BuildContext context, DateTime initial) async {
  final c = context.spend;
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(1990),
    lastDate: DateTime.now().add(const Duration(days: 365 * 40)),
    builder: (context, child) => Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(context).colorScheme.copyWith(
          primary: c.ac,
          surface: c.c1,
          onSurface: c.tx,
        ),
      ),
      child: child!,
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════════════
// Payment detail (tap a payment)
// ═══════════════════════════════════════════════════════════════════════════

Future<void> showPaymentDetailSheet(
  BuildContext context, {
  required String loanId,
  required int index,
}) {
  return showAppSheet<void>(
    context,
    (_) => _PaymentDetailSheet(loanId: loanId, index: index),
  );
}

class _PaymentDetailSheet extends ConsumerWidget {
  const _PaymentDetailSheet({required this.loanId, required this.index});

  final String loanId;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.spend;
    final loan = ref.watch(financeSnapshotProvider).loanById(loanId);
    if (loan == null || index >= loan.payments.length) {
      return const SizedBox.shrink();
    }
    final payment = loan.payments[index];
    final balanceAfter = LoanEngine.normalized(
      loan.copyWith(payments: loan.payments.take(index + 1).toList()),
    ).outstanding;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumSheetHeader(
          icon: 'receipt',
          title: payment.kind.label,
          subtitle: '${fullDate(payment.date)} · ${loan.name}',
          accent: loan.type.color,
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            children: [
              DetailRow(
                label: 'Amount paid',
                value: rupee(payment.amount),
                bold: true,
              ),
              DetailRow(
                label: 'Interest',
                value: rupee(payment.interest),
                valueColor: c.co,
              ),
              DetailRow(
                label: 'Principal',
                value: rupee(payment.principal),
                valueColor: c.ac,
              ),
              DetailRow(label: 'Balance after', value: rupee(balanceAfter)),
            ],
          ),
        ),
        if (payment.imported || payment.ledgerTxId == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: PremiumNotice(
              text: 'This entry was imported, so it has no linked ledger '
                  'transaction. Deleting it updates the balance only.',
            ),
          ),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Edit',
                centered: true,
                onTap: () {
                  Navigator.of(context).pop();
                  showLogPaymentSheet(
                    context,
                    loanId,
                    paymentToEdit: payment,
                    editIndex: index,
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                label: 'Delete',
                color: c.co,
                centered: true,
                onTap: () async {
                  final confirmed = await _confirmDelete(context);
                  if (!confirmed || !context.mounted) return;
                  try {
                    await ref
                        .read(loanRepositoryProvider)
                        .deleteLoanPayment(loanId, index);
                  } catch (_) {
                    ref.read(toastProvider.notifier).show('Could not delete');
                    return;
                  }
                  if (!context.mounted) return;
                  Navigator.of(context).pop();
                  ref
                      .read(toastProvider.notifier)
                      .show('Payment deleted — balance restored');
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Future<bool> _confirmDelete(BuildContext context) async {
  final c = context.spend;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: c.c1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text('Delete this payment?', style: AppTypography.serif(size: 22, color: c.tx)),
      content: Text(
        'The ledger transaction is removed too and the principal it paid is '
        'added back to the balance.',
        style: AppTypography.sans(size: 13, color: c.mu, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text('Cancel', style: AppTypography.sans(size: 14, color: c.mu)),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(
            'Delete',
            style: AppTypography.sans(
              size: 14,
              color: c.co,
              weight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}
