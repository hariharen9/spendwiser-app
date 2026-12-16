part of '../subscriptions_screen.dart';

class _AddRecurringSheet extends ConsumerStatefulWidget {
  const _AddRecurringSheet();

  @override
  ConsumerState<_AddRecurringSheet> createState() => _AddRecurringSheetState();
}

class _AddRecurringSheetState extends ConsumerState<_AddRecurringSheet> {
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  RecurringFrequency _frequency = RecurringFrequency.monthly;
  bool _isIncome = false;
  String _category = 'Bills';
  DateTime _startDate = DateTime.now();
  String? _accountId;

  static const _incomeCategories = [
    'Salary',
    'Freelance',
    'Investments',
    'Rental',
    'Other',
  ];

  static const _expenseCategories = [
    'Rent',
    'Bills',
    'SIP',
    'EMI',
    'Insurance',
    'Utilities',
    'Other',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  double get _enteredAmount => double.tryParse(_amountController.text) ?? 0;
  double get _monthlyImpact => _enteredAmount * _frequency.monthlyFactor;

  Future<void> _pickStartDate(BuildContext context) async {
    final c = context.spend;
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 3650)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.dark(
            primary: c.ac,
            onPrimary: c.aci,
            surface: c.c1,
            onSurface: c.tx,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _startDate = picked);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ref.read(toastProvider.notifier).show('Enter a name');
      return;
    }
    if (_enteredAmount <= 0) {
      ref.read(toastProvider.notifier).show('Enter a valid amount');
      return;
    }

    await ref.read(subscriptionRepositoryProvider).addRecurring(
          name: name,
          amount: _enteredAmount,
          frequency: _frequency,
          isIncome: _isIncome,
          category: _category,
          startDate: _startDate,
          accountId: _accountId,
          note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
        );

    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('Recurring rule added');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final accounts = snapshot.accounts;
    final cards = snapshot.cards;
    final categories = _isIncome ? _incomeCategories : _expenseCategories;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PremiumSheetHeader(
            icon: 'refresh',
            title: 'New recurring rule',
            subtitle: 'Schedule predictable cash flows to forecast your runway.',
          ),
          const SizedBox(height: 16),

          // Income vs Expense Segment
          SegmentedControl<bool>(
            options: const [
              SegmentedOption(false, 'Expense / Outflow'),
              SegmentedOption(true, 'Income / Inflow'),
            ],
            selected: _isIncome,
            onChanged: (val) {
              setState(() {
                _isIncome = val;
                _category = val ? _incomeCategories.first : _expenseCategories.first;
              });
            },
          ),
          const SizedBox(height: 14),

          // Name
          const PremiumLabel('Name / Source', requiredField: true),
          PremiumField(
            controller: _nameController,
            hint: _isIncome ? 'e.g. Monthly Salary, Freelance Retainer' : 'e.g. House Rent, Home Loan EMI, SIP',
            icon: 'refresh',
            capitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),

          // Amount
          const PremiumLabel('Amount', requiredField: true),
          PremiumField(
            controller: _amountController,
            hint: '0',
            number: true,
            large: true,
            prefix: '₹ ',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),

          // Frequency
          const PremiumLabel('Frequency'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in RecurringFrequency.values)
                AppPill(
                  label: f.label,
                  active: _frequency == f,
                  onTap: () => setState(() => _frequency = f),
                ),
            ],
          ),
          const SizedBox(height: 14),

          // Start Date
          const PremiumLabel('First due date'),
          GestureDetector(
            onTap: () => _pickStartDate(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: c.c2,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.ln),
              ),
              child: Row(
                children: [
                  SpendIcon('calendar', size: 18, color: c.ac),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      shortDate(_startDate),
                      style: AppTypography.sans(
                        size: 14,
                        weight: FontWeight.w600,
                        color: c.tx,
                      ),
                    ),
                  ),
                  Text('Change', style: AppTypography.sans(size: 11, color: c.ac)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Category
          const PremiumLabel('Category'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final cat in categories)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: AppPill(
                      label: cat,
                      active: _category == cat,
                      onTap: () => setState(() => _category = cat),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Source selector (optional)
          if (accounts.isNotEmpty || cards.isNotEmpty) ...[
            const PremiumLabel('Linked account or card (optional)'),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  AppPill(
                    label: 'Default',
                    active: _accountId == null,
                    onTap: () => setState(() => _accountId = null),
                  ),
                  for (final acc in accounts)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: AppPill(
                        label: acc.name,
                        active: _accountId == acc.id,
                        onTap: () => setState(() => _accountId = acc.id),
                      ),
                    ),
                  for (final card in cards)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: AppPill(
                        label: card.last4.isEmpty
                            ? card.name
                            : '${card.name} ••${card.last4}',
                        active: _accountId == card.id,
                        onTap: () => setState(() => _accountId = card.id),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Note
          const PremiumLabel('Notes (optional)'),
          PremiumField(
            controller: _noteController,
            hint: 'e.g. Landlord account, Portfolio reference',
            icon: 'notes',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),

          // Impact summary
          PremiumSummaryCard(
            icon: 'refresh',
            eyebrow: _isIncome ? 'Projected income' : 'Projected recurring cost',
            value: rupee(_monthlyImpact),
            caption: '${_frequency.label} · ${rupee(_enteredAmount)} per execution',
            accent: _isIncome ? _inGreen : c.ac,
          ),
          const SizedBox(height: 18),
          PrimaryButton(label: 'Add recurring rule', onTap: _save),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Rebuilt Edit Recurring Sheet
// ---------------------------------------------------------------------------

class _EditRecurringSheet extends ConsumerStatefulWidget {
  const _EditRecurringSheet({required this.recurring});

  final RecurringTransaction recurring;

  @override
  ConsumerState<_EditRecurringSheet> createState() =>
      _EditRecurringSheetState();
}

class _EditRecurringSheetState extends ConsumerState<_EditRecurringSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;

  late RecurringFrequency _frequency;
  late bool _isIncome;
  late String _category;
  late bool _active;
  String? _accountId;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.recurring.name);
    _amountController = TextEditingController(
      text: widget.recurring.amount.abs().round().toString(),
    );
    _noteController = TextEditingController(text: widget.recurring.note ?? '');
    _frequency = widget.recurring.frequency;
    _isIncome = widget.recurring.isIncome;
    _category = widget.recurring.category;
    _active = widget.recurring.active;
    _accountId = widget.recurring.accountId;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ref.read(toastProvider.notifier).show('Enter a name');
      return;
    }
    final amount = double.tryParse(_amountController.text) ?? widget.recurring.amount.abs();

    await ref.read(subscriptionRepositoryProvider).updateRecurring(
          widget.recurring.copyWith(
            name: name,
            amount: _isIncome ? amount : -amount,
            frequency: _frequency,
            isIncome: _isIncome,
            category: _category,
            note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
            active: _active,
            accountId: _accountId,
            clearAccountId: _accountId == null,
          ),
        );

    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('Recurring rule updated');
  }

  Future<void> _delete() async {
    await ref
        .read(subscriptionRepositoryProvider)
        .removeRecurring(widget.recurring.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.read(toastProvider.notifier).show('Recurring rule removed');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final accounts = snapshot.accounts;
    final cards = snapshot.cards;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              MerchantAvatar(
                merchant: widget.recurring.name,
                category: _isIncome ? 'Income' : _category,
                size: 38,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Edit ${widget.recurring.name}',
                  style: AppTypography.serif(size: 24, color: c.tx),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: SpendIcon('closeSmall', size: 18, color: c.mu),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Active / Paused switch
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: c.c2,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.ln),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _active ? 'Active rule' : 'Rule paused',
                      style: AppTypography.sans(
                        size: 13,
                        weight: FontWeight.w600,
                        color: _active ? c.tx : c.mu,
                      ),
                    ),
                    Text(
                      _active ? 'Applied to recurring forecasts' : 'Ignored in forecasts',
                      style: AppTypography.sans(size: 11, color: c.mu),
                    ),
                  ],
                ),
                AppToggle(
                  value: _active,
                  onChanged: (val) => setState(() => _active = val),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Name
          const PremiumLabel('Name', requiredField: true),
          PremiumField(
            controller: _nameController,
            hint: 'Name',
            icon: 'refresh',
            capitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),

          // Amount
          const PremiumLabel('Amount', requiredField: true),
          PremiumField(
            controller: _amountController,
            hint: '0',
            number: true,
            large: true,
            prefix: '₹ ',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),

          // Frequency
          const PremiumLabel('Frequency'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in RecurringFrequency.values)
                AppPill(
                  label: f.label,
                  active: _frequency == f,
                  onTap: () => setState(() => _frequency = f),
                ),
            ],
          ),
          const SizedBox(height: 14),

          // Type
          const PremiumLabel('Type'),
          SegmentedControl<bool>(
            options: const [
              SegmentedOption(false, 'Expense'),
              SegmentedOption(true, 'Income'),
            ],
            selected: _isIncome,
            onChanged: (val) => setState(() => _isIncome = val),
          ),
          const SizedBox(height: 14),

          // Source selector (optional)
          if (accounts.isNotEmpty || cards.isNotEmpty) ...[
            const PremiumLabel('Linked account or card (optional)'),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  AppPill(
                    label: 'Default',
                    active: _accountId == null,
                    onTap: () => setState(() => _accountId = null),
                  ),
                  for (final acc in accounts)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: AppPill(
                        label: acc.name,
                        active: _accountId == acc.id,
                        onTap: () => setState(() => _accountId = acc.id),
                      ),
                    ),
                  for (final card in cards)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: AppPill(
                        label: card.last4.isEmpty
                            ? card.name
                            : '${card.name} ••${card.last4}',
                        active: _accountId == card.id,
                        onTap: () => setState(() => _accountId = card.id),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Note
          const PremiumLabel('Notes'),
          PremiumField(
            controller: _noteController,
            hint: 'Notes',
            icon: 'notes',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),

          PrimaryButton(label: 'Save changes', onTap: _save),
          const SizedBox(height: 8),
          AppButton(
            label: 'Delete recurring rule',
            color: c.co,
            centered: true,
            onTap: _delete,
          ),
        ],
      ),
    );
  }
}
