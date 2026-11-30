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
import '../../core/widgets/app_toggle.dart';
import '../../core/widgets/app_icons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/field_label.dart';
import '../../core/widgets/premium_sheet.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/segmented_control.dart';
import '../../data/models/loan.dart';
import '../../data/services/finance_calculator.dart';

Future<void> showRecordLoanPaymentSheet(
  BuildContext context,
  String loanId, {
  bool prepayment = false,
  double? amount,
}) {
  return showAppSheet<void>(
    context,
    (_) => _RecordPaymentSheet(
      loanId: loanId,
      prepayment: prepayment,
      initialAmount: amount,
    ),
  );
}

class _RecordPaymentSheet extends ConsumerStatefulWidget {
  const _RecordPaymentSheet({
    required this.loanId,
    this.prepayment = false,
    this.initialAmount,
  });

  final String loanId;
  final bool prepayment;
  final double? initialAmount;

  @override
  ConsumerState<_RecordPaymentSheet> createState() =>
      _RecordPaymentSheetState();
}

class _RecordPaymentSheetState extends ConsumerState<_RecordPaymentSheet> {
  late LoanPaymentType _type;
  late final TextEditingController _amount;
  late DateTime _date;
  String? _accountId;
  int _emisToRecord = 1;
  bool _splitOpen = false;
  late final TextEditingController _interest;

  @override
  void initState() {
    super.initState();
    final snapshot = ref.read(financeSnapshotProvider);
    final loan = snapshot.loanById(widget.loanId);
    _type = widget.prepayment
        ? LoanPaymentType.prepayment
        : LoanPaymentType.emi;
    _amount = TextEditingController(
      text: (widget.initialAmount ?? loan?.emi ?? 0).round().toString(),
    );
    _date = DateTime.now();
    _accountId = snapshot.accounts.isEmpty ? null : snapshot.accounts.first.id;
    _interest = TextEditingController();
    _resetSplit();
  }

  @override
  void dispose() {
    _amount.dispose();
    _interest.dispose();
    super.dispose();
  }

  void _resetSplit() {
    final snapshot = ref.read(financeSnapshotProvider);
    final loan = snapshot.loanById(widget.loanId);
    final outstanding = loan?.outstanding ?? 0;
    final rate = loan?.rate ?? 0;
    final amount = double.tryParse(_amount.text) ?? 0;
    final interest = _type == LoanPaymentType.emi
        ? double.parse(
            (outstanding * rate / 1200).toStringAsFixed(2),
          ).clamp(0.0, amount)
        : 0.0;
    _interest.text = interest.round().toString();
  }

  List<DateTime> _catchUpDates(Loan loan) =>
      FinanceCalculator.recentEmiDates(loan, _emisToRecord, now: _date);

  Future<void> _save() async {
    final total = double.tryParse(_amount.text) ?? 0;
    if (total <= 0) {
      ref.read(toastProvider.notifier).show('Enter an amount');
      return;
    }
    final snapshot = ref.read(financeSnapshotProvider);
    final loan = snapshot.loanById(widget.loanId);
    if (loan == null) return;

    if (_type == LoanPaymentType.emi && _emisToRecord > 1) {
      // Catch-up: one entry per EMI, each on its real due date, so the
      // schedule stays truthful.
      final perEmi = total / _emisToRecord;
      final dates = _catchUpDates(loan);
      for (final dueDate in dates) {
        await ref
            .read(loanRepositoryProvider)
            .recordLoanPayment(
              loanId: widget.loanId,
              amount: perEmi,
              type: LoanPaymentType.emi,
              date: DateTime(dueDate.year, dueDate.month, dueDate.day, 12),
              accountId: _accountId ?? snapshot.accounts.first.id,
            );
      }
    } else {
      final interest = double.tryParse(_interest.text);
      await ref
          .read(loanRepositoryProvider)
          .recordLoanPayment(
            loanId: widget.loanId,
            amount: total,
            type: _type,
            date: DateTime(_date.year, _date.month, _date.day, 12),
            accountId: _accountId ?? snapshot.accounts.first.id,
            interestOverride: interest,
          );
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ref
        .read(toastProvider.notifier)
        .show(
          loan.outstanding <= total
              ? 'Loan fully repaid'
              : _emisToRecord > 1
              ? '$_emisToRecord EMIs recorded'
              : 'Payment recorded',
        );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final loan = snapshot.loanById(widget.loanId);
    if (loan == null) return const SizedBox.shrink();

    final catchUp = _type == LoanPaymentType.emi && _emisToRecord > 1;
    final dates = catchUp ? _catchUpDates(loan) : <DateTime>[_date];
    final amount = double.tryParse(_amount.text) ?? 0;
    final interest = double.tryParse(_interest.text) ?? 0;
    final principal = (amount - interest).clamp(0.0, double.infinity);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('Record payment'),
        Text(loan.name, style: AppTypography.sans(size: 12, color: c.mu)),
        const SizedBox(height: 8),
        LabeledField(
          label: 'Payment type',
          child: SegmentedControl<LoanPaymentType>(
            margin: EdgeInsets.zero,
            options: const [
              SegmentedOption(LoanPaymentType.emi, 'EMI'),
              SegmentedOption(LoanPaymentType.prepayment, 'Prepayment'),
            ],
            selected: _type,
            onChanged: (value) {
              setState(() {
                _type = value;
                _emisToRecord = 1;
                _amount.text =
                    (value == LoanPaymentType.emi ? loan.emi : loan.outstanding)
                        .round()
                        .toString();
                _resetSplit();
              });
            },
          ),
        ),
        const SizedBox(height: 10),
        if (_type == LoanPaymentType.emi)
          LabeledField(
            label: 'EMIs to record (catch up missed ones)',
            child: Row(
              children: [
                _StepperButton(
                  icon: '−',
                  onTap: _emisToRecord > 1
                      ? () => setState(() {
                          _emisToRecord--;
                          _amount.text = (loan.emi * _emisToRecord)
                              .round()
                              .toString();
                          _resetSplit();
                        })
                      : null,
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '$_emisToRecord EMI${_emisToRecord == 1 ? '' : 's'}',
                      style: AppTypography.sans(size: 14, color: c.tx),
                    ),
                  ),
                ),
                _StepperButton(
                  icon: '+',
                  onTap: _emisToRecord < 12
                      ? () => setState(() {
                          _emisToRecord++;
                          _amount.text = (loan.emi * _emisToRecord)
                              .round()
                              .toString();
                          _resetSplit();
                        })
                      : null,
                ),
              ],
            ),
          ),
        LabeledField(
          label: catchUp ? 'Total amount' : 'Amount',
          child: _LoanField(
            controller: _amount,
            hint: 'Amount',
            number: true,
            onChanged: () => setState(_resetSplit),
          ),
        ),
        if (!catchUp)
          LabeledField(
            label: 'Payment date',
            child: GestureDetector(
              onTap: () async {
                final picked = await _pickDate(context, _date);
                if (picked != null) setState(() => _date = picked);
              },
              child: Container(
                height: 48,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: BoxDecoration(
                  color: c.c2,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.centerLeft,
                child: Text(
                  isoDate(_date),
                  style: AppTypography.sans(size: 13, color: c.tx),
                ),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Recorded on their due dates: ${dates.map(isoDate).join(' · ')}',
              style: AppTypography.sans(size: 12, color: c.mu),
            ),
          ),
        LabeledField(
          label: 'Paid from',
          child: AppSelect<String>(
            value: _accountId,
            options: [
              for (final account in snapshot.accounts)
                AppSelectOption(account.id, account.name),
            ],
            onChanged: (value) => setState(() => _accountId = value),
          ),
        ),
        Pressable(
          onTap: () => setState(() => _splitOpen = !_splitOpen),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                SpendIcon(
                  _splitOpen ? 'chevronDown' : 'chevronRight',
                  size: 14,
                  color: c.mu,
                ),
                const SizedBox(width: 6),
                Text(
                  'Split (interest vs principal)',
                  style: AppTypography.sans(size: 12, color: c.mu),
                ),
                const Spacer(),
                Text(
                  '${rupee(interest)} + ${rupee(principal)}',
                  style: AppTypography.sans(size: 12, color: c.tx),
                ),
              ],
            ),
          ),
        ),
        if (_splitOpen && !catchUp)
          LabeledField(
            label: 'Interest portion (principal = amount − interest)',
            child: _LoanField(
              controller: _interest,
              hint: 'Interest',
              number: true,
              onChanged: () => setState(() {}),
            ),
          )
        else if (_splitOpen)
          Text(
            'Catch-up EMIs are split automatically as the balance declines.',
            style: AppTypography.sans(size: 12, color: c.mu),
          ),
        Text(
          'Interest is split out automatically and the balance updates.',
          style: AppTypography.sans(size: 12, color: c.mu),
        ),
        PrimaryButton(label: 'Save payment', onTap: _save),
      ],
    );
  }
}

Future<DateTime?> _pickDate(BuildContext context, DateTime initial) async {
  final c = context.spend;
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000),
    lastDate: DateTime.now().add(const Duration(days: 365)),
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

class _StepperButton extends StatelessWidget {
  const _StepperButton({required this.icon, this.onTap});

  final String icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: c.c2,
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: Text(
          icon,
          style: AppTypography.sans(size: 18, color: onTap == null ? c.mu : c.tx),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- add loan ---

Future<void> showAddLoanSheet(BuildContext context) {
  return showAppSheet<void>(context, (_) => const _AddLoanSheet());
}

enum _AddMode { trackExisting, newLoan }

class _AddLoanSheet extends ConsumerStatefulWidget {
  const _AddLoanSheet();

  @override
  ConsumerState<_AddLoanSheet> createState() => _AddLoanSheetState();
}

class _AddLoanSheetState extends ConsumerState<_AddLoanSheet> {
  final _name = TextEditingController();
  final _lender = TextEditingController();
  final _outstanding = TextEditingController();
  final _existingEmi = TextEditingController();
  final _existingRate = TextEditingController();
  final _existingEmiDay = TextEditingController(text: '5');
  final _origPrincipal = TextEditingController();
  final _emisPaid = TextEditingController();
  final _principal = TextEditingController();
  final _rate = TextEditingController(text: '9');
  final _years = TextEditingController(text: '5');
  final _months = TextEditingController(text: '0');
  final _emiDay = TextEditingController(text: '5');
  final _customEmi = TextEditingController();
  _AddMode _mode = _AddMode.trackExisting;
  LoanType _type = LoanType.personal;
  DateTime _existingStart = DateTime.now();
  DateTime _newStart = DateTime.now();
  bool _useCustomEmi = false;
  bool _outstandingTouched = false;

  @override
  void initState() {
    super.initState();
    // Default the type by what the user is most likely adding: existing loans
    // are usually mid-tenure bank loans; new loans default to home.
    _type = _mode == _AddMode.newLoan ? LoanType.home : LoanType.personal;
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _lender,
      _outstanding,
      _existingEmi,
      _existingRate,
      _existingEmiDay,
      _origPrincipal,
      _emisPaid,
      _principal,
      _rate,
      _years,
      _months,
      _emiDay,
      _customEmi,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  double get _outstandingValue => double.tryParse(_outstanding.text) ?? 0;
  double get _existingEmiValue => double.tryParse(_existingEmi.text) ?? 0;
  double get _existingRateValue => double.tryParse(_existingRate.text) ?? 0;
  double get _origPrincipalValue =>
      double.tryParse(_origPrincipal.text) ?? 0;
  int get _emisPaidValue => int.tryParse(_emisPaid.text) ?? 0;
  double get _principalValue => double.tryParse(_principal.text) ?? 0;
  double get _rateValue => double.tryParse(_rate.text) ?? 0;
  int get _yearsValue => int.tryParse(_years.text) ?? 0;
  int get _monthsValue => int.tryParse(_months.text) ?? 0;
  int get _emiDayValue => (int.tryParse(_emiDay.text) ?? 5).clamp(1, 31);
  int get _newMonths => _yearsValue * 12 + _monthsValue;

  bool get _trackValid =>
      _name.text.trim().isNotEmpty &&
      _outstandingValue > 0 &&
      _existingEmiValue > 0;

  bool get _newValid =>
      _name.text.trim().isNotEmpty &&
      _principalValue > 0 &&
      _newMonths > 0 &&
      (_rateValue >= 0 || _rateValue == 0);

  // ---- track-existing preview ----

  int get _existingMonthsLeft => FinanceCalculator.solveTenureMonths(
    _outstandingValue,
    _existingRateValue,
    _existingEmiValue,
  );

  double get _existingInterestLeft {
    if (_existingMonthsLeft <= 0) return 0;
    return FinanceCalculator.amortize(
      balance: _outstandingValue,
      annualRate: _existingRateValue,
      emi: _existingEmiValue,
      firstDue: _existingStart,
    ).interest;
  }

  /// Outstanding implied by the original principal and how many EMIs are
  /// already behind you — lets the app fill the balance for you.
  double? get _derivedOutstanding {
    final original = _origPrincipalValue;
    final paid = _emisPaidValue;
    if (original <= 0 || paid <= 0 || _existingEmiValue <= 0) return null;
    final schedule = FinanceCalculator.amortize(
      balance: original,
      annualRate: _existingRateValue,
      emi: _existingEmiValue,
      firstDue: _existingStart,
    );
    if (schedule.entries.isEmpty) return null;
    final index =
        (paid < schedule.entries.length ? paid : schedule.entries.length) - 1;
    return schedule.entries[index].balance;
  }

  void _tryDeriveOutstanding() {
    final derived = _derivedOutstanding;
    if (derived != null && derived > 0 && !_outstandingTouched) {
      _outstanding.text = derived.round().toString();
    }
  }

  /// Synthetic payment history for the EMIs already paid before tracking
  /// started, marked `imported` so they are excluded from ledger linking.
  List<LoanPayment> _backfillPayments() {
    final paid = _emisPaidValue;
    if (paid <= 0 || _existingEmiValue <= 0) return const [];
    final tempLoan = Loan(
      id: '',
      name: '',
      lender: '',
      type: _type,
      outstanding: 0,
      original: 0,
      rate: _existingRateValue,
      emi: _existingEmiValue,
      emiDay: _emiDayValue,
      tenureMonths: null,
      startDate: _existingStart,
    );
    final dates = FinanceCalculator.recentEmiDates(
      tempLoan,
      paid,
      now: DateTime.now(),
    );
    if (dates.isEmpty) return const [];
    // Split each backfilled EMI from an amortization anchored where the
    // backfill begins (or at the original principal when known).
    final base = _origPrincipalValue > 0
        ? _origPrincipalValue
        : _outstandingValue;
    final schedule = FinanceCalculator.amortize(
      balance: base,
      annualRate: _existingRateValue,
      emi: _existingEmiValue,
      firstDue: dates.first,
    );
    return [
      for (var i = 0; i < dates.length; i++)
        LoanPayment(
          date: dates[i],
          amount: _existingEmiValue,
          type: LoanPaymentType.emi,
          interest: i < schedule.entries.length
              ? schedule.entries[i].interest
              : 0,
          principal: i < schedule.entries.length
              ? schedule.entries[i].principal
              : _existingEmiValue,
          imported: true,
        ),
    ];
  }

  // ---- new-loan preview ----

  double get _previewEmi {
    if (_useCustomEmi) return double.tryParse(_customEmi.text) ?? 0;
    if (_principalValue <= 0 || _newMonths <= 0) return 0;
    return FinanceCalculator.emiFor(_principalValue, _rateValue, _newMonths);
  }

  int get _effectiveNewMonths {
    if (!_useCustomEmi) return _newMonths;
    final emi = double.tryParse(_customEmi.text) ?? 0;
    if (emi <= 0) return 0;
    return FinanceCalculator.solveTenureMonths(
      _principalValue,
      _rateValue,
      emi,
    );
  }

  double get _newTotalInterest {
    final months = _effectiveNewMonths;
    if (months <= 0) return 0;
    return (_previewEmi * months - _principalValue).clamp(0, double.infinity);
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      ref.read(toastProvider.notifier).show('Name the loan');
      return;
    }
    final repo = ref.read(loanRepositoryProvider);

    if (_mode == _AddMode.trackExisting) {
      if (_outstandingValue <= 0) {
        ref.read(toastProvider.notifier).show('Enter what you still owe');
        return;
      }
      if (_existingEmiValue <= 0) {
        ref.read(toastProvider.notifier).show('Enter your monthly EMI');
        return;
      }
      await repo.addLoan(
        Loan(
          id: '',
          name: name,
          lender: _lender.text.trim(),
          type: _type,
          outstanding: _outstandingValue,
          original: _origPrincipalValue > 0
              ? _origPrincipalValue
              : _outstandingValue,
          rate: _existingRateValue,
          emi: _existingEmiValue,
          emiDay: _emiDayValue,
          tenureMonths: null,
          startDate: _existingStart,
          customEmi: true,
          payments: _backfillPayments(),
        ),
      );
    } else {
      if (_principalValue <= 0) {
        ref.read(toastProvider.notifier).show('Enter the principal');
        return;
      }
      if (_newMonths <= 0) {
        ref.read(toastProvider.notifier).show('Enter the tenure');
        return;
      }
      final emi = _previewEmi;
      if (emi <= 0) {
        ref.read(toastProvider.notifier).show('EMI must be positive');
        return;
      }
      await repo.addLoan(
        Loan(
          id: '',
          name: name,
          lender: _lender.text.trim(),
          type: _type,
          outstanding: _principalValue,
          original: _principalValue,
          rate: _rateValue,
          emi: emi.roundToDouble(),
          emiDay: _emiDayValue,
          tenureMonths: _effectiveNewMonths > 0 ? _effectiveNewMonths : _newMonths,
          startDate: _newStart,
          customEmi: _useCustomEmi,
        ),
      );
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('Loan added');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PremiumSheetHeader(
          icon: 'debt',
          title: 'Add debt',
          subtitle: 'Track an existing loan in seconds, or plan a new one.',
        ),
        const SizedBox(height: 16),
        SegmentedControl<_AddMode>(
          options: const [
            SegmentedOption(_AddMode.trackExisting, 'Track existing'),
            SegmentedOption(_AddMode.newLoan, 'New loan'),
          ],
          selected: _mode,
          onChanged: (value) => setState(() {
            _mode = value;
            _type = value == _AddMode.newLoan
                ? LoanType.home
                : LoanType.personal;
          }),
        ),
        const SizedBox(height: 16),
        const PremiumLabel('Name', requiredField: true),
        PremiumField(
          controller: _name,
          hint: _mode == _AddMode.newLoan ? 'e.g. Home loan' : 'e.g. Car loan',
          icon: 'debt',
          capitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('Lender'),
                  PremiumField(
                    controller: _lender,
                    hint: 'HDFC Bank',
                    capitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PremiumLabel('EMI day'),
                  PremiumField(
                    controller: _mode == _AddMode.newLoan
                        ? _emiDay
                        : _existingEmiDay,
                    hint: '1–31',
                    number: true,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const PremiumLabel('Type'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in LoanType.values)
              AppPill(
                label: type.label,
                active: _type == type,
                onTap: () => setState(() => _type = type),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (_mode == _AddMode.trackExisting) ...[
          const PremiumLabel('Still owed (outstanding)', requiredField: true),
          PremiumField(
            controller: _outstanding,
            hint: '0',
            number: true,
            large: true,
            prefix: '₹ ',
            onChanged: (_) => setState(() => _outstandingTouched = true),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PremiumLabel('Original amount (optional)'),
                    PremiumField(
                      controller: _origPrincipal,
                      hint: 'Enables auto-fill',
                      number: true,
                      prefix: '₹ ',
                      onChanged: (_) => setState(_tryDeriveOutstanding),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PremiumLabel('EMIs already paid (optional)'),
                    PremiumField(
                      controller: _emisPaid,
                      hint: 'e.g. 21',
                      number: true,
                      onChanged: (_) => setState(_tryDeriveOutstanding),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_derivedOutstanding != null && !_outstandingTouched)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Balance auto-filled from $_emisPaidValue paid EMIs — correct it if your statement differs.',
                style: AppTypography.sans(size: 11, color: c.mu),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PremiumLabel('Monthly EMI', requiredField: true),
                    PremiumField(
                      controller: _existingEmi,
                      hint: '0',
                      number: true,
                      prefix: '₹ ',
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PremiumLabel('Rate % p.a. (optional)'),
                    PremiumField(
                      controller: _existingRate,
                      hint: '0 = interest-free',
                      number: true,
                      suffix: '%',
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _DateField(
            label: 'Loan start date',
            value: _existingStart,
            caption: _emisPaidValue > 0
                ? 'When the loan began — $_emisPaidValue paid EMIs are backfilled from here.'
                : 'When the loan began. With "EMIs already paid" set, history is backfilled automatically.',
            onTap: () async {
              final picked = await _pickDate(context, _existingStart);
              if (picked != null) {
                setState(() {
                  _existingStart = picked;
                  _tryDeriveOutstanding();
                });
              }
            },
          ),
          const SizedBox(height: 14),
          _PayoffPreviewCard(
            emi: _existingEmiValue,
            months: _existingMonthsLeft,
            interest: _existingInterestLeft,
            balance: _outstandingValue,
          ),
        ] else ...[
          const PremiumLabel('Principal', requiredField: true),
          PremiumField(
            controller: _principal,
            hint: '0',
            number: true,
            large: true,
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
                    const PremiumLabel('Rate % p.a.', requiredField: true),
                    PremiumField(
                      controller: _rate,
                      hint: '9.0',
                      number: true,
                      suffix: '%',
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PremiumLabel('Tenure', requiredField: true),
                    Row(
                      children: [
                        Expanded(
                          child: PremiumField(
                            controller: _years,
                            hint: 'yr',
                            number: true,
                            suffix: 'yr',
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: PremiumField(
                            controller: _months,
                            hint: 'mo',
                            number: true,
                            suffix: 'mo',
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _DateField(
            label: 'Start date',
            value: _newStart,
            caption: 'When the loan begins. Change it to backdate the plan.',
            onTap: () async {
              final picked = await _pickDate(context, _newStart);
              if (picked != null) setState(() => _newStart = picked);
            },
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Custom EMI (overrides the computed one)',
                  style: AppTypography.sans(size: 13, color: c.tx),
                ),
              ),
              AppToggle(
                value: _useCustomEmi,
                onChanged: (value) => setState(() {
                  _useCustomEmi = value;
                  if (value) {
                    _customEmi.text = _previewEmi.round().toString();
                  }
                }),
              ),
            ],
          ),
          if (_useCustomEmi)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: PremiumField(
                controller: _customEmi,
                hint: 'Monthly EMI',
                number: true,
                prefix: '₹ ',
                onChanged: (_) => setState(() {}),
              ),
            ),
          const SizedBox(height: 14),
          PremiumSummaryCard(
            icon: 'debt',
            eyebrow: _useCustomEmi ? 'Payoff at this EMI' : 'Estimated EMI',
            value: '${rupee(_previewEmi)} /mo',
            caption: _effectiveNewMonths <= 0
                ? 'Check the rate and tenure'
                : '${FinanceCalculator.resultLabel(_effectiveNewMonths)} · ${rupee(_newTotalInterest)} total interest',
            accent: c.ac,
          ),
        ],
        const SizedBox(height: 18),
        PrimaryButton(
          label: 'Add loan',
          onTap: _mode == _AddMode.trackExisting
              ? (_trackValid ? _add : null)
              : (_newValid ? _add : null),
        ),
      ],
    );
  }
}

class _PayoffPreviewCard extends StatelessWidget {
  const _PayoffPreviewCard({
    required this.emi,
    required this.months,
    required this.interest,
    required this.balance,
  });

  final double emi;
  final int months;
  final double interest;
  final double balance;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    if (emi <= 0 || balance <= 0) {
      return const SizedBox.shrink();
    }
    final stalled = months <= 0;
    return PremiumSummaryCard(
      icon: 'debt',
      eyebrow: 'Payoff preview',
      value: stalled ? 'EMI too small' : FinanceCalculator.resultLabel(months),
      caption: stalled
          ? 'This EMI does not cover the monthly interest — the balance will grow.'
          : '${rupee(interest)} interest left · free by ${FinanceCalculator.resultLabel(months)}',
      accent: stalled ? c.co : c.ac,
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.caption,
    required this.onTap,
  });

  final String label;
  final DateTime value;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PremiumLabel(label),
        Pressable(
          onTap: onTap,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              color: c.c2,
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.centerLeft,
            child: Text(
              isoDate(value),
              style: AppTypography.sans(size: 14, color: c.tx),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(caption, style: AppTypography.sans(size: 11, color: c.mu)),
      ],
    );
  }
}

// --------------------------------------------------------------- edit loan ---

Future<void> showEditLoanSheet(BuildContext context, String loanId) {
  return showAppSheet<void>(context, (_) => _EditLoanSheet(loanId: loanId));
}

class _EditLoanSheet extends ConsumerStatefulWidget {
  const _EditLoanSheet({required this.loanId});

  final String loanId;

  @override
  ConsumerState<_EditLoanSheet> createState() => _EditLoanSheetState();
}

class _EditLoanSheetState extends ConsumerState<_EditLoanSheet> {
  late final TextEditingController _name;
  late final TextEditingController _lender;
  late final TextEditingController _outstanding;
  late final TextEditingController _original;
  late final TextEditingController _rate;
  late final TextEditingController _emi;
  late final TextEditingController _emiDay;
  late final TextEditingController _tenureMonths;
  late LoanType _type;
  late DateTime _startDate;
  late bool _customEmi;

  @override
  void initState() {
    super.initState();
    final loan = ref.read(financeSnapshotProvider).loanById(widget.loanId);
    _name = TextEditingController(text: loan?.name ?? '');
    _lender = TextEditingController(text: loan?.lender ?? '');
    _outstanding = TextEditingController(
      text: loan?.outstanding.round().toString() ?? '',
    );
    _original = TextEditingController(
      text: loan?.original.round().toString() ?? '',
    );
    _rate = TextEditingController(text: loan?.rate.toString() ?? '');
    _emi = TextEditingController(text: loan?.emi.round().toString() ?? '');
    _emiDay = TextEditingController(text: loan?.emiDay.toString() ?? '');
    _tenureMonths = TextEditingController(
      text: loan?.tenureMonths?.toString() ?? '',
    );
    _type = loan?.type ?? LoanType.other;
    _startDate = loan?.startDate ?? DateTime.now();
    _customEmi = loan?.customEmi ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _lender.dispose();
    _outstanding.dispose();
    _original.dispose();
    _rate.dispose();
    _emi.dispose();
    _emiDay.dispose();
    _tenureMonths.dispose();
    super.dispose();
  }

  double get _outstandingValue => double.tryParse(_outstanding.text) ?? 0;
  double get _originalValue => double.tryParse(_original.text) ?? 0;
  double get _rateValue => double.tryParse(_rate.text) ?? 0;
  double get _emiValue => double.tryParse(_emi.text) ?? 0;
  int get _emiDayValue => (int.tryParse(_emiDay.text) ?? 1).clamp(1, 31);
  int? get _tenureValue => int.tryParse(_tenureMonths.text);

  ({int months, double interest}) get _preview {
    final months = FinanceCalculator.solveTenureMonths(
      _outstandingValue,
      _rateValue,
      _emiValue,
    );
    final interest = months <= 0
        ? 0.0
        : FinanceCalculator.amortize(
            balance: _outstandingValue,
            annualRate: _rateValue,
            emi: _emiValue,
            firstDue: _startDate,
          ).interest;
    return (months: months, interest: interest);
  }

  Future<void> _save() async {
    final loan = ref.read(financeSnapshotProvider).loanById(widget.loanId);
    if (loan == null) return;
    final updated = loan.copyWith(
      name: _name.text.trim().isEmpty ? loan.name : _name.text.trim(),
      lender: _lender.text.trim(),
      type: _type,
      outstanding: double.tryParse(_outstanding.text) ?? loan.outstanding,
      original: double.tryParse(_original.text) ?? loan.original,
      rate: double.tryParse(_rate.text) ?? loan.rate,
      emi: double.tryParse(_emi.text) ?? loan.emi,
      emiDay: _emiDayValue,
      tenureMonths: int.tryParse(_tenureMonths.text) ?? loan.tenureMonths,
      startDate: _startDate,
      customEmi: _customEmi,
    );
    await ref.read(loanRepositoryProvider).updateLoan(updated);
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('Loan updated');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final loan = ref.watch(financeSnapshotProvider).loanById(widget.loanId);
    final preview = _preview;
    final recorded = loan?.payments.length ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('Edit loan'),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Loan name',
          child: _LoanField(controller: _name, hint: 'Name'),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LabeledField(
                label: 'Lender',
                child: _LoanField(controller: _lender, hint: 'Lender'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: LabeledField(
                label: 'Loan type',
                child: AppSelect<LoanType>(
                  value: _type,
                  options: [
                    for (final type in LoanType.values)
                      AppSelectOption(type, type.label),
                  ],
                  onChanged: (value) =>
                      setState(() => _type = value ?? LoanType.other),
                ),
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LabeledField(
                label: 'Outstanding',
                child: _LoanField(
                  controller: _outstanding,
                  hint: 'Outstanding',
                  number: true,
                  onChanged: () => setState(() {}),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: LabeledField(
                label: 'Original principal',
                child: _LoanField(
                  controller: _original,
                  hint: 'Original',
                  number: true,
                  onChanged: () => setState(() {}),
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '$recorded payments recorded — record or delete payments to change '
            'history; this field sets today\'s balance.',
            style: AppTypography.sans(size: 11, color: c.mu),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LabeledField(
                label: 'Rate · % p.a.',
                child: _LoanField(
                  controller: _rate,
                  hint: 'Rate % p.a.',
                  number: true,
                  onChanged: () => setState(() {}),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: LabeledField(
                label: 'Monthly EMI',
                child: _LoanField(
                  controller: _emi,
                  hint: 'EMI',
                  number: true,
                  onChanged: () => setState(() => _customEmi = true),
                ),
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LabeledField(
                label: 'Tenure in months (optional)',
                child: _LoanField(
                  controller: _tenureMonths,
                  hint: 'e.g. 60',
                  number: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: LabeledField(
                label: 'EMI day (1–31)',
                child: _LoanField(
                  controller: _emiDay,
                  hint: 'EMI day',
                  number: true,
                ),
              ),
            ),
          ],
        ),
        LabeledField(
          label: 'Start date',
          child: GestureDetector(
            onTap: () async {
              final picked = await _pickDate(context, _startDate);
              if (picked != null) setState(() => _startDate = picked);
            },
            child: Container(
              height: 48,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: c.c2,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.centerLeft,
              child: Text(
                isoDate(_startDate),
                style: AppTypography.sans(size: 13, color: c.tx),
              ),
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'EMI was set by hand',
                style: AppTypography.sans(size: 12, color: c.mu),
              ),
            ),
            if (_customEmi && _originalValue > 0 && (_tenureValue ?? 0) > 0)
              Pressable(
                onTap: () => setState(() {
                  _emi.text = FinanceCalculator.emiFor(
                    _originalValue,
                    _rateValue,
                    _tenureValue!,
                  ).round().toString();
                  _customEmi = false;
                }),
                child: Text(
                  'Reset to computed',
                  style: AppTypography.sans(size: 12, color: c.ac),
                ),
              ),
            const SizedBox(width: 8),
            AppToggle(
              value: _customEmi,
              onChanged: (value) => setState(() => _customEmi = value),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_emiValue > 0 && _outstandingValue > 0)
          _PayoffPreviewCard(
            emi: _emiValue,
            months: preview.months,
            interest: preview.interest,
            balance: _outstandingValue,
          ),
        PrimaryButton(label: 'Save changes', onTap: _save),
      ],
    );
  }
}

class _LoanField extends StatelessWidget {
  const _LoanField({
    required this.controller,
    required this.hint,
    this.number = false,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final bool number;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      height: 48,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: c.c2,
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.centerLeft,
      child: TextField(
        controller: controller,
        textAlignVertical: TextAlignVertical.center,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        onChanged: onChanged == null ? null : (_) => onChanged!(),
        style: AppTypography.sans(size: 13, color: c.tx),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.zero,
          border: InputBorder.none,
          hintText: hint,
          hintStyle: AppTypography.sans(size: 13, color: c.mu),
        ),
      ),
    );
  }
}
