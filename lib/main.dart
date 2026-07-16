import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_repository.dart';
import 'investment_models.dart';
import 'investment_page.dart';
import 'models.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.repository});

  final AppRepository? repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '安心記帳',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      home: ExpenseTrackerPage(repository: repository),
    );
  }
}

class ExpenseTrackerPage extends StatefulWidget {
  const ExpenseTrackerPage({super.key, this.repository});

  final AppRepository? repository;

  @override
  State<ExpenseTrackerPage> createState() => _ExpenseTrackerPageState();
}

class _ExpenseTrackerPageState extends State<ExpenseTrackerPage> {
  late final AppRepository _repository;
  AppData _data = AppData();
  bool _loading = true;
  int _selectedIndex = 0;
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppRepository();
    unawaited(_load());
  }

  Future<void> _load() async {
    final data = await _repository.load();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  Future<void> _save() => _repository.save(_data);

  void _commit(VoidCallback mutation) {
    setState(mutation);
    unawaited(_save());
  }

  Account? _account(String? id) {
    for (final account in _data.accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  FinanceCategory? _category(String? id) {
    for (final category in _data.categories) {
      if (category.id == id) return category;
    }
    return null;
  }

  int _accountBalance(Account account) {
    var balance = account.openingBalanceCents;
    for (final entry in _data.entries) {
      if (entry.fromAccountId == account.id) balance -= entry.amountCents;
      if (entry.toAccountId == account.id) balance += entry.amountCents;
    }
    final linkedInvestmentIds = _data.investmentAccounts
        .where((item) => item.settlementAccountId == account.id)
        .map((item) => item.id)
        .toSet();
    for (final activity in _data.investmentActivities) {
      if (activity.affectSettlementBalance &&
          linkedInvestmentIds.contains(activity.investmentAccountId)) {
        balance += activity.settlementCashFlowCents;
      }
    }
    return balance;
  }

  int get _portfolioMarketValue {
    var total = 0;
    for (final investmentAccount in _data.investmentAccounts) {
      for (final security in _data.securities) {
        final hasActivity = _data.investmentActivities.any((item) =>
            item.investmentAccountId == investmentAccount.id &&
            item.securityId == security.id);
        if (!hasActivity) continue;
        total += calculatePosition(
          investmentAccountId: investmentAccount.id,
          security: security,
          activities: _data.investmentActivities,
        ).marketValueCents;
      }
    }
    return total;
  }

  int get _netWorth =>
      _data.accounts
          .fold(0, (total, account) => total + _accountBalance(account)) +
      _portfolioMarketValue;

  List<LedgerEntry> get _monthEntries {
    final result = _data.entries.where((entry) {
      return entry.occurredAt.year == _selectedMonth.year &&
          entry.occurredAt.month == _selectedMonth.month;
    }).toList();
    result.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return result;
  }

  int get _monthIncome => _monthEntries
      .where((entry) => entry.type == EntryType.income)
      .fold(0, (total, entry) => total + entry.amountCents);

  int get _monthExpense => _monthEntries.fold(0, (total, entry) {
        if (entry.type == EntryType.expense) return total + entry.amountCents;
        if (entry.type == EntryType.refund) return total - entry.amountCents;
        return total;
      });

  int _categoryExpense(String categoryId) =>
      _monthEntries.fold(0, (total, entry) {
        if (entry.categoryId != categoryId) return total;
        if (entry.type == EntryType.expense) return total + entry.amountCents;
        if (entry.type == EntryType.refund) return total - entry.amountCents;
        return total;
      });

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth =
          DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    });
  }

  String _monthTitle(DateTime value) => '${value.year} 年 ${value.month} 月';

  IconData _accountIcon(AccountType type) => switch (type) {
        AccountType.cash => Icons.payments_outlined,
        AccountType.bank => Icons.account_balance_outlined,
        AccountType.creditCard => Icons.credit_card,
        AccountType.eWallet => Icons.phone_android,
      };

  Future<void> _showAccountDialog({Account? existing}) async {
    final formKey = GlobalKey<FormState>();
    var name = existing?.name ?? '';
    var type = existing?.type ?? AccountType.bank;
    var openingText = formatMoney(existing?.openingBalanceCents ?? 0);
    var statementDay = existing?.statementDay ?? 15;
    var dueDay = existing?.dueDay ?? 5;

    final result = await showDialog<Account>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? '新增帳戶' : '編輯帳戶'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      initialValue: name,
                      decoration: const InputDecoration(labelText: '帳戶名稱'),
                      onChanged: (value) => name = value,
                      validator: (value) {
                        final text = value?.trim() ?? '';
                        if (text.isEmpty) return '請輸入帳戶名稱';
                        final duplicated = _data.accounts.any(
                          (item) =>
                              item.id != existing?.id &&
                              item.name.toLowerCase() == text.toLowerCase(),
                        );
                        return duplicated ? '帳戶名稱不可重複' : null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<AccountType>(
                      value: type,
                      decoration: const InputDecoration(labelText: '帳戶類型'),
                      items: AccountType.values
                          .map((item) => DropdownMenuItem(
                                value: item,
                                child: Text(item.label),
                              ))
                          .toList(),
                      onChanged: (value) {
                        if (value != null) setDialogState(() => type = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: openingText,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: InputDecoration(
                        labelText: '期初餘額',
                        helperText: type == AccountType.creditCard
                            ? '已有欠款請輸入負數'
                            : '輸入當前帳戶餘額',
                      ),
                      onChanged: (value) => openingText = value,
                      validator: (value) =>
                          parseMoneyToCents(value ?? '') == null
                              ? '請輸入有效金額'
                              : null,
                    ),
                    if (type == AccountType.creditCard) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              value: statementDay,
                              decoration:
                                  const InputDecoration(labelText: '每月結帳日'),
                              items: List.generate(
                                28,
                                (index) => DropdownMenuItem(
                                  value: index + 1,
                                  child: Text('${index + 1} 日'),
                                ),
                              ),
                              onChanged: (value) =>
                                  statementDay = value ?? statementDay,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              value: dueDay,
                              decoration:
                                  const InputDecoration(labelText: '每月繳款日'),
                              items: List.generate(
                                28,
                                (index) => DropdownMenuItem(
                                  value: index + 1,
                                  child: Text('${index + 1} 日'),
                                ),
                              ),
                              onChanged: (value) => dueDay = value ?? dueDay,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (!(formKey.currentState?.validate() ?? false)) return;
                Navigator.pop(
                  dialogContext,
                  Account(
                    id: existing?.id ?? newId('account'),
                    name: name.trim(),
                    type: type,
                    openingBalanceCents: parseMoneyToCents(openingText)!,
                    statementDay:
                        type == AccountType.creditCard ? statementDay : null,
                    dueDay: type == AccountType.creditCard ? dueDay : null,
                  ),
                );
              },
              child: const Text('儲存'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    _commit(() {
      final index = _data.accounts.indexWhere((item) => item.id == result.id);
      if (index < 0) {
        _data.accounts.add(result);
      } else {
        _data.accounts[index] = result;
      }
    });
  }

  Future<void> _showAccountsManager() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('帳戶管理'),
          content: SizedBox(
            width: 500,
            child: _data.accounts.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('尚未建立帳戶'),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: _data.accounts.length,
                    itemBuilder: (context, index) {
                      final account = _data.accounts[index];
                      return ListTile(
                        leading: Icon(_accountIcon(account.type)),
                        title: Text(account.name),
                        subtitle: Text(
                          '${account.type.label} • ${formatMoney(_accountBalance(account))} 元',
                        ),
                        onTap: () async {
                          await _showAccountDialog(existing: account);
                          if (dialogContext.mounted) setDialogState(() {});
                        },
                        trailing: IconButton(
                          tooltip: '刪除',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            final used = _data.entries.any((entry) =>
                                entry.fromAccountId == account.id ||
                                entry.toAccountId == account.id);
                            if (used) {
                              _message('此帳戶已有交易，無法刪除');
                              return;
                            }
                            _commit(() {
                              _data.accounts
                                  .removeWhere((item) => item.id == account.id);
                              _data.bills.removeWhere((item) =>
                                  item.accountId == account.id ||
                                  item.toAccountId == account.id);
                            });
                            setDialogState(() {});
                          },
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                await _showAccountDialog();
                if (dialogContext.mounted) setDialogState(() {});
              },
              icon: const Icon(Icons.add),
              label: const Text('新增帳戶'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCategoryDialog({FinanceCategory? existing}) async {
    final formKey = GlobalKey<FormState>();
    var name = existing?.name ?? '';
    var kind = existing?.kind ?? CategoryKind.expense;
    final result = await showDialog<FinanceCategory>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? '新增分類' : '編輯分類'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: name,
                  decoration: const InputDecoration(labelText: '分類名稱'),
                  onChanged: (value) => name = value,
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return '請輸入分類名稱';
                    return _data.categories.any((item) =>
                            item.id != existing?.id &&
                            item.name.toLowerCase() == text.toLowerCase())
                        ? '分類名稱不可重複'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<CategoryKind>(
                  value: kind,
                  decoration: const InputDecoration(labelText: '分類類型'),
                  items: CategoryKind.values
                      .map((item) => DropdownMenuItem(
                            value: item,
                            child: Text(item.label),
                          ))
                      .toList(),
                  onChanged: existing == null
                      ? (value) {
                          if (value != null) setDialogState(() => kind = value);
                        }
                      : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (!(formKey.currentState?.validate() ?? false)) return;
                Navigator.pop(
                  dialogContext,
                  FinanceCategory(
                    id: existing?.id ?? newId('category'),
                    name: name.trim(),
                    kind: kind,
                  ),
                );
              },
              child: const Text('儲存'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    _commit(() {
      final index = _data.categories.indexWhere((item) => item.id == result.id);
      if (index < 0) {
        _data.categories.add(result);
      } else {
        _data.categories[index] = result;
      }
    });
  }

  Future<void> _showCategoriesManager() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('分類管理'),
          content: SizedBox(
            width: 480,
            child: ListView(
              shrinkWrap: true,
              children: CategoryKind.values.expand((kind) {
                final items =
                    _data.categories.where((item) => item.kind == kind);
                return [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(kind.label,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  ...items.map((category) => ListTile(
                        title: Text(category.name),
                        onTap: () async {
                          await _showCategoryDialog(existing: category);
                          if (dialogContext.mounted) setDialogState(() {});
                        },
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () {
                            final used = _data.entries.any(
                                    (item) => item.categoryId == category.id) ||
                                _data.budgets.any(
                                    (item) => item.categoryId == category.id) ||
                                _data.bills.any(
                                    (item) => item.categoryId == category.id);
                            if (used) {
                              _message('此分類已被使用，無法刪除');
                              return;
                            }
                            _commit(() => _data.categories
                                .removeWhere((item) => item.id == category.id));
                            setDialogState(() {});
                          },
                        ),
                      )),
                ];
              }).toList(),
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                await _showCategoryDialog();
                if (dialogContext.mounted) setDialogState(() {});
              },
              icon: const Icon(Icons.add),
              label: const Text('新增分類'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEntryDialog({LedgerEntry? existing}) async {
    if (_data.accounts.isEmpty) {
      _message('請先建立至少一個帳戶');
      await _showAccountDialog();
      if (!mounted) return;
      if (_data.accounts.isEmpty) return;
    }
    final formKey = GlobalKey<FormState>();
    var type = existing?.type ?? EntryType.expense;
    var title = existing?.title ?? '';
    var amountText = existing == null ? '' : formatMoney(existing.amountCents);
    var date = existing?.occurredAt ?? DateTime.now();
    var note = existing?.note ?? '';
    String? categoryId = existing?.categoryId;
    String? fromAccountId = existing?.fromAccountId;
    String? toAccountId = existing?.toAccountId;

    void normalize() {
      final categories = _data.categories.where((category) {
        final expected = type == EntryType.income
            ? CategoryKind.income
            : CategoryKind.expense;
        return category.kind == expected;
      }).toList();
      if (type != EntryType.transfer &&
          !categories.any((item) => item.id == categoryId)) {
        categoryId = categories.isEmpty ? null : categories.first.id;
      }
      if (type == EntryType.expense) {
        fromAccountId ??= _data.accounts.first.id;
        toAccountId = null;
      } else if (type == EntryType.income || type == EntryType.refund) {
        toAccountId ??= _data.accounts.first.id;
        fromAccountId = null;
      } else {
        categoryId = null;
        fromAccountId ??= _data.accounts.first.id;
        final alternatives =
            _data.accounts.where((item) => item.id != fromAccountId).toList();
        if (!alternatives.any((item) => item.id == toAccountId)) {
          toAccountId = alternatives.isEmpty ? null : alternatives.first.id;
        }
      }
    }

    normalize();
    final result = await showDialog<LedgerEntry>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final categories = _data.categories.where((category) {
            final expected = type == EntryType.income
                ? CategoryKind.income
                : CategoryKind.expense;
            return category.kind == expected;
          }).toList();
          return AlertDialog(
            title: Text(existing == null ? '新增交易' : '編輯交易'),
            content: SizedBox(
              width: 480,
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SegmentedButton<EntryType>(
                        segments: EntryType.values
                            .map((item) => ButtonSegment(
                                  value: item,
                                  label: Text(item.label),
                                ))
                            .toList(),
                        selected: {type},
                        onSelectionChanged: (selection) {
                          setDialogState(() {
                            type = selection.first;
                            fromAccountId = null;
                            toAccountId = null;
                            categoryId = null;
                            normalize();
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        initialValue: title,
                        decoration: const InputDecoration(labelText: '項目名稱'),
                        textInputAction: TextInputAction.next,
                        onChanged: (value) => title = value,
                        validator: (value) =>
                            (value?.trim().isEmpty ?? true) ? '請輸入項目名稱' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: amountText,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(labelText: '金額'),
                        onChanged: (value) => amountText = value,
                        validator: (value) {
                          final cents = parseMoneyToCents(value ?? '');
                          return cents == null || cents <= 0
                              ? '請輸入大於 0 的金額'
                              : null;
                        },
                      ),
                      if (type != EntryType.transfer) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: categories.any((item) => item.id == categoryId)
                              ? categoryId
                              : null,
                          decoration: const InputDecoration(labelText: '分類'),
                          items: categories
                              .map((item) => DropdownMenuItem(
                                    value: item.id,
                                    child: Text(item.name),
                                  ))
                              .toList(),
                          onChanged: (value) => categoryId = value,
                          validator: (value) => value == null ? '請選擇分類' : null,
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (type == EntryType.expense)
                        _accountDropdown(
                          label: '付款帳戶',
                          value: fromAccountId,
                          onChanged: (value) => fromAccountId = value,
                        )
                      else if (type == EntryType.income ||
                          type == EntryType.refund)
                        _accountDropdown(
                          label: type == EntryType.refund ? '退回帳戶' : '入帳帳戶',
                          value: toAccountId,
                          onChanged: (value) => toAccountId = value,
                        )
                      else ...[
                        _accountDropdown(
                          label: '轉出帳戶',
                          value: fromAccountId,
                          onChanged: (value) {
                            setDialogState(() {
                              fromAccountId = value;
                              if (toAccountId == value) toAccountId = null;
                              normalize();
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: _data.accounts.any((item) =>
                                  item.id == toAccountId &&
                                  item.id != fromAccountId)
                              ? toAccountId
                              : null,
                          decoration: const InputDecoration(labelText: '轉入帳戶'),
                          items: _data.accounts
                              .where((item) => item.id != fromAccountId)
                              .map((item) => DropdownMenuItem(
                                    value: item.id,
                                    child: Text(item.name),
                                  ))
                              .toList(),
                          onChanged: (value) => toAccountId = value,
                          validator: (value) =>
                              value == null ? '請選擇轉入帳戶' : null,
                        ),
                      ],
                      const SizedBox(height: 12),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          side: BorderSide(
                              color: Theme.of(context).colorScheme.outline),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        title: const Text('交易日期'),
                        subtitle:
                            Text('${date.year}/${date.month}/${date.day}'),
                        trailing: const Icon(Icons.calendar_month),
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: date,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setDialogState(() => date = picked);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: note,
                        maxLines: 2,
                        decoration: const InputDecoration(labelText: '備註（選填）'),
                        onChanged: (value) => note = value,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () {
                  if (!(formKey.currentState?.validate() ?? false)) return;
                  Navigator.pop(
                    dialogContext,
                    LedgerEntry(
                      id: existing?.id ?? newId('entry'),
                      title: title.trim(),
                      type: type,
                      amountCents: parseMoneyToCents(amountText)!,
                      occurredAt: date,
                      categoryId:
                          type == EntryType.transfer ? null : categoryId,
                      fromAccountId: fromAccountId,
                      toAccountId: toAccountId,
                      note: note.trim(),
                    ),
                  );
                },
                child: const Text('儲存'),
              ),
            ],
          );
        },
      ),
    );
    if (result == null) return;
    _commit(() {
      final index = _data.entries.indexWhere((item) => item.id == result.id);
      if (index < 0) {
        _data.entries.add(result);
      } else {
        _data.entries[index] = result;
      }
    });
  }

  DropdownButtonFormField<String> _accountDropdown({
    required String label,
    required String? value,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      value: _data.accounts.any((item) => item.id == value) ? value : null,
      decoration: InputDecoration(labelText: label),
      items: _data.accounts
          .map((item) => DropdownMenuItem(
                value: item.id,
                child: Text(item.name),
              ))
          .toList(),
      onChanged: onChanged,
      validator: (value) => value == null ? '請選擇帳戶' : null,
    );
  }

  Future<void> _deleteEntry(LedgerEntry entry) async {
    final confirmed = await _confirm('刪除交易', '確定要刪除「${entry.title}」嗎？');
    if (!confirmed) return;
    _commit(() => _data.entries.removeWhere((item) => item.id == entry.id));
  }

  Future<void> _showBudgetDialog({BudgetPlan? existing}) async {
    final availableCategories = _data.categories
        .where((category) =>
            category.kind == CategoryKind.expense &&
            (existing?.categoryId == category.id ||
                !_data.budgets
                    .any((budget) => budget.categoryId == category.id)))
        .toList();
    if (availableCategories.isEmpty) {
      _message('所有支出分類都已設定預算');
      return;
    }
    final formKey = GlobalKey<FormState>();
    var categoryId = existing?.categoryId ?? availableCategories.first.id;
    var limitText =
        existing == null ? '' : formatMoney(existing.monthlyLimitCents);
    final result = await showDialog<BudgetPlan>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(existing == null ? '新增預算' : '編輯預算'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: categoryId,
                decoration: const InputDecoration(labelText: '支出分類'),
                items: availableCategories
                    .map((item) => DropdownMenuItem(
                          value: item.id,
                          child: Text(item.name),
                        ))
                    .toList(),
                onChanged: (value) => categoryId = value ?? categoryId,
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: limitText,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '每月預算'),
                onChanged: (value) => limitText = value,
                validator: (value) {
                  final cents = parseMoneyToCents(value ?? '');
                  return cents == null || cents <= 0 ? '請輸入大於 0 的金額' : null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              if (!(formKey.currentState?.validate() ?? false)) return;
              Navigator.pop(
                dialogContext,
                BudgetPlan(
                  id: existing?.id ?? newId('budget'),
                  categoryId: categoryId,
                  monthlyLimitCents: parseMoneyToCents(limitText)!,
                ),
              );
            },
            child: const Text('儲存'),
          ),
        ],
      ),
    );
    if (result == null) return;
    _commit(() {
      final index = _data.budgets.indexWhere((item) => item.id == result.id);
      if (index < 0) {
        _data.budgets.add(result);
      } else {
        _data.budgets[index] = result;
      }
    });
  }

  Future<void> _showBillDialog({RecurringBill? existing}) async {
    if (_data.accounts.isEmpty) {
      _message('請先建立帳戶');
      return;
    }
    final expenseCategories = _data.categories
        .where((item) => item.kind == CategoryKind.expense)
        .toList();
    final creditCards = _data.accounts
        .where((item) => item.type == AccountType.creditCard)
        .toList();
    final formKey = GlobalKey<FormState>();
    var title = existing?.title ?? '';
    var amountText = existing == null ? '' : formatMoney(existing.amountCents);
    var dueDay = existing?.dueDay ?? 5;
    var accountId = existing?.accountId ?? _data.accounts.first.id;
    var billType = existing?.type ?? BillType.expense;
    String? categoryId = existing?.categoryId ??
        (expenseCategories.isEmpty ? null : expenseCategories.first.id);
    String? toAccountId = existing?.toAccountId ??
        (creditCards.isEmpty ? null : creditCards.first.id);
    var autopay = existing?.autopay ?? false;
    final result = await showDialog<RecurringBill>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? '新增定期帳單' : '編輯定期帳單'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<BillType>(
                      value: billType,
                      decoration: const InputDecoration(labelText: '帳單類型'),
                      items: BillType.values
                          .map((item) => DropdownMenuItem(
                                value: item,
                                child: Text(item.label),
                              ))
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => billType = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: title,
                      decoration: const InputDecoration(labelText: '帳單名稱'),
                      onChanged: (value) => title = value,
                      validator: (value) =>
                          (value?.trim().isEmpty ?? true) ? '請輸入帳單名稱' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: amountText,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: '預計金額'),
                      onChanged: (value) => amountText = value,
                      validator: (value) {
                        final cents = parseMoneyToCents(value ?? '');
                        return cents == null || cents <= 0
                            ? '請輸入大於 0 的金額'
                            : null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: dueDay,
                      decoration: const InputDecoration(labelText: '每月到期日'),
                      items: List.generate(
                        28,
                        (index) => DropdownMenuItem(
                          value: index + 1,
                          child: Text('${index + 1} 日'),
                        ),
                      ),
                      onChanged: (value) => dueDay = value ?? dueDay,
                    ),
                    const SizedBox(height: 12),
                    _accountDropdown(
                      label: billType == BillType.expense ? '付款帳戶' : '繳款銀行帳戶',
                      value: accountId,
                      onChanged: (value) => accountId = value ?? accountId,
                    ),
                    if (billType == BillType.expense) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: categoryId,
                        decoration: const InputDecoration(labelText: '支出分類'),
                        items: expenseCategories
                            .map((item) => DropdownMenuItem(
                                  value: item.id,
                                  child: Text(item.name),
                                ))
                            .toList(),
                        onChanged: (value) => categoryId = value,
                        validator: (value) => value == null ? '請選擇分類' : null,
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: creditCards.any((item) => item.id == toAccountId)
                            ? toAccountId
                            : null,
                        decoration: const InputDecoration(labelText: '繳款信用卡'),
                        items: creditCards
                            .map((item) => DropdownMenuItem(
                                  value: item.id,
                                  child: Text(item.name),
                                ))
                            .toList(),
                        onChanged: (value) => toAccountId = value,
                        validator: (value) => value == null ? '請選擇信用卡帳戶' : null,
                      ),
                    ],
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('已設定自動扣繳'),
                      value: autopay,
                      onChanged: (value) =>
                          setDialogState(() => autopay = value),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (!(formKey.currentState?.validate() ?? false)) return;
                Navigator.pop(
                  dialogContext,
                  RecurringBill(
                    id: existing?.id ?? newId('bill'),
                    title: title.trim(),
                    amountCents: parseMoneyToCents(amountText)!,
                    dueDay: dueDay,
                    accountId: accountId,
                    type: billType,
                    categoryId:
                        billType == BillType.expense ? categoryId : null,
                    toAccountId:
                        billType == BillType.cardPayment ? toAccountId : null,
                    autopay: autopay,
                    paidCycles: existing?.paidCycles ?? {},
                  ),
                );
              },
              child: const Text('儲存'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    _commit(() {
      final index = _data.bills.indexWhere((item) => item.id == result.id);
      if (index < 0) {
        _data.bills.add(result);
      } else {
        _data.bills[index] = result;
      }
    });
  }

  Future<void> _markBillPaid(RecurringBill bill) async {
    if (bill.isPaid(_selectedMonth)) return;
    final dueDate = safeDateForMonth(
      _selectedMonth.year,
      _selectedMonth.month,
      bill.dueDay,
    );
    _commit(() {
      final index = _data.bills.indexWhere((item) => item.id == bill.id);
      _data.bills[index] = bill.markPaid(_selectedMonth);
      _data.entries.add(LedgerEntry(
        id: newId('entry'),
        title: bill.title,
        type: bill.type == BillType.cardPayment
            ? EntryType.transfer
            : EntryType.expense,
        amountCents: bill.amountCents,
        occurredAt: dueDate,
        categoryId: bill.categoryId,
        fromAccountId: bill.accountId,
        toAccountId: bill.toAccountId,
        note: '由定期帳單產生',
      ));
    });
    _message('已標記繳付並建立交易');
  }

  Future<void> _showDataManager() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('資料與備份'),
        content: const Text('資料會自動儲存在此裝置。建議定期複製 CSV 到安全位置。'),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _data.toCsv()));
              if (mounted) _message('已複製 CSV 備份');
            },
            child: const Text('複製 CSV'),
          ),
          TextButton(
            onPressed: () async {
              final raw = await showDialog<String>(
                context: context,
                builder: (_) => const _ImportCsvDialog(),
              );
              if (raw == null || raw.trim().isEmpty) return;
              try {
                final imported = AppData.fromCsv(raw);
                _commit(() => _data = imported);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                _message('備份還原完成');
              } on Object catch (error) {
                _message('無法還原：$error');
              }
            },
            child: const Text('還原 CSV'),
          ),
          TextButton(
            onPressed: () async {
              final confirmed = await _confirm(
                '清除全部資料',
                '此操作無法復原，請先備份 CSV。',
              );
              if (!confirmed) return;
              _commit(() => _data = AppData());
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('清除資料'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('完成'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirm(String title, String message) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('確定'),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _monthSwitcher() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: '上個月',
          onPressed: () => _changeMonth(-1),
          icon: const Icon(Icons.chevron_left),
        ),
        SizedBox(
          width: 130,
          child: Text(
            _monthTitle(_selectedMonth),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        IconButton(
          tooltip: '下個月',
          onPressed: () => _changeMonth(1),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  Widget _overviewPage() {
    final now = DateTime.now();
    final unpaidBills = _data.bills.where((bill) => !bill.isPaid(now)).toList()
      ..sort((a, b) => a.dueDay.compareTo(b.dueDay));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _MetricCard(
              title: '淨資產',
              amountCents: _netWorth,
              icon: Icons.account_balance_wallet_outlined,
            ),
            _MetricCard(
              title: '本月收入',
              amountCents: _monthIncome,
              icon: Icons.south_west,
              color: Colors.green,
            ),
            _MetricCard(
              title: '本月支出',
              amountCents: _monthExpense,
              icon: Icons.north_east,
              color: Colors.red,
            ),
          ],
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: '帳戶',
          action: TextButton.icon(
            onPressed: _showAccountsManager,
            icon: const Icon(Icons.settings_outlined),
            label: const Text('管理'),
          ),
          child: _data.accounts.isEmpty
              ? _EmptyState(
                  icon: Icons.account_balance_wallet_outlined,
                  title: '先建立第一個帳戶',
                  message: '帳戶是餘額、轉帳與信用卡管理的基礎。',
                  buttonText: '新增帳戶',
                  onPressed: _showAccountDialog,
                )
              : Column(
                  children: _data.accounts.map((account) {
                    final balance = _accountBalance(account);
                    return ListTile(
                      leading: CircleAvatar(
                        child: Icon(_accountIcon(account.type)),
                      ),
                      title: Text(account.name),
                      subtitle: Text(
                        account.type == AccountType.creditCard
                            ? '${account.type.label} • 結帳 ${account.statementDay} 日 • 繳款 ${account.dueDay} 日'
                            : account.type.label,
                      ),
                      trailing: Text(
                        '${formatMoney(balance)} 元',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: balance < 0 ? Colors.red : null,
                        ),
                      ),
                    );
                  }).toList(),
                ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: '待繳帳單',
          action: TextButton(
            onPressed: () => setState(() => _selectedIndex = 3),
            child: const Text('全部帳單'),
          ),
          child: unpaidBills.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: Text('本月沒有待繳帳單')),
                )
              : Column(
                  children: unpaidBills.take(3).map((bill) {
                    final due =
                        safeDateForMonth(now.year, now.month, bill.dueDay);
                    final overdue =
                        due.isBefore(DateTime(now.year, now.month, now.day));
                    return ListTile(
                      leading: Icon(
                        overdue ? Icons.warning_amber : Icons.event_outlined,
                        color: overdue ? Colors.red : null,
                      ),
                      title: Text(bill.title),
                      subtitle: Text(
                        overdue ? '已逾期' : '${bill.dueDay} 日到期',
                        style: TextStyle(color: overdue ? Colors.red : null),
                      ),
                      trailing: Text('${formatMoney(bill.amountCents)} 元'),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  Widget _entriesPage() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _monthSwitcher(),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _SmallMetric(
                    label: '收入', cents: _monthIncome, color: Colors.green),
                _SmallMetric(
                    label: '支出', cents: _monthExpense, color: Colors.red),
                _SmallMetric(label: '結餘', cents: _monthIncome - _monthExpense),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_monthEntries.isEmpty)
          _EmptyState(
            icon: Icons.receipt_long_outlined,
            title: '這個月還沒有交易',
            message: '記錄第一筆收入、支出或轉帳。',
            buttonText: '新增交易',
            onPressed: _showEntryDialog,
          )
        else
          ..._monthEntries.map(_entryTile),
      ],
    );
  }

  Widget _entryTile(LedgerEntry entry) {
    final category = _category(entry.categoryId)?.name;
    final from = _account(entry.fromAccountId)?.name;
    final to = _account(entry.toAccountId)?.name;
    final accountText = entry.type == EntryType.transfer
        ? '$from → $to'
        : entry.type == EntryType.expense
            ? from
            : to;
    final positive =
        entry.type == EntryType.income || entry.type == EntryType.refund;
    final color = entry.type == EntryType.transfer
        ? Colors.blue
        : positive
            ? Colors.green
            : Colors.red;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(.12),
          child: Icon(
            entry.type == EntryType.transfer
                ? Icons.swap_horiz
                : positive
                    ? Icons.south_west
                    : Icons.north_east,
            color: color,
          ),
        ),
        title: Text(entry.title),
        subtitle: Text(
          [
            '${entry.occurredAt.month}/${entry.occurredAt.day}',
            entry.type.label,
            if (category != null) category,
            if (accountText != null) accountText,
          ].join(' • '),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${entry.type == EntryType.expense ? '-' : entry.type == EntryType.transfer ? '' : '+'}${formatMoney(entry.amountCents)}',
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') _showEntryDialog(existing: entry);
                if (value == 'delete') _deleteEntry(entry);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('編輯')),
                PopupMenuItem(value: 'delete', child: Text('刪除')),
              ],
            ),
          ],
        ),
        onTap: () => _showEntryDialog(existing: entry),
      ),
    );
  }

  Widget _budgetsPage() {
    final spending = _data.categories
        .where((item) => item.kind == CategoryKind.expense)
        .map((category) => MapEntry(category, _categoryExpense(category.id)))
        .where((item) => item.value != 0)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _monthSwitcher(),
        const SizedBox(height: 8),
        _SectionCard(
          title: '分類預算',
          action: TextButton.icon(
            onPressed: _showBudgetDialog,
            icon: const Icon(Icons.add),
            label: const Text('新增'),
          ),
          child: _data.budgets.isEmpty
              ? _EmptyState(
                  icon: Icons.savings_outlined,
                  title: '尚未設定預算',
                  message: '為飲食、交通等分類設定每月上限。',
                  buttonText: '新增預算',
                  onPressed: _showBudgetDialog,
                )
              : Column(
                  children: _data.budgets.map((budget) {
                    final category = _category(budget.categoryId);
                    final spent =
                        math.max(0, _categoryExpense(budget.categoryId));
                    final ratio = spent / budget.monthlyLimitCents;
                    final warningColor = ratio >= 1
                        ? Colors.red
                        : ratio >= .8
                            ? Colors.orange
                            : Colors.teal;
                    return InkWell(
                      onTap: () => _showBudgetDialog(existing: budget),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                    child: Text(category?.name ?? '已刪除分類')),
                                Text(
                                  '${formatMoney(spent)} / ${formatMoney(budget.monthlyLimitCents)} 元',
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.delete_outline,
                                      size: 20),
                                  onPressed: () => _commit(() => _data.budgets
                                      .removeWhere(
                                          (item) => item.id == budget.id)),
                                ),
                              ],
                            ),
                            LinearProgressIndicator(
                              value: ratio.clamp(0, 1).toDouble(),
                              color: warningColor,
                              minHeight: 8,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ratio >= 1
                                  ? '已超支 ${formatMoney(spent - budget.monthlyLimitCents)} 元'
                                  : '還可使用 ${formatMoney(budget.monthlyLimitCents - spent)} 元',
                              style:
                                  TextStyle(fontSize: 12, color: warningColor),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: '本月支出分析',
          child: spending.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('尚無分類支出')),
                )
              : Column(
                  children: spending.map((item) {
                    final ratio =
                        _monthExpense <= 0 ? 0.0 : item.value / _monthExpense;
                    return ListTile(
                      title: Text(item.key.name),
                      subtitle: LinearProgressIndicator(
                        value: ratio.clamp(0, 1).toDouble(),
                      ),
                      trailing: Text(
                        '${formatMoney(item.value)} 元\n${(ratio * 100).toStringAsFixed(0)}%',
                        textAlign: TextAlign.right,
                      ),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  Widget _billsPage() {
    final bills = [..._data.bills]
      ..sort((a, b) => a.dueDay.compareTo(b.dueDay));
    final today = DateTime.now();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _monthSwitcher(),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                '定期帳單與信用卡繳款',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            FilledButton.icon(
              onPressed: _showBillDialog,
              icon: const Icon(Icons.add),
              label: const Text('新增帳單'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (bills.isEmpty)
          _EmptyState(
            icon: Icons.event_repeat_outlined,
            title: '尚未建立定期帳單',
            message: '設定房租、水電、訂閱或信用卡繳款。',
            buttonText: '新增帳單',
            onPressed: _showBillDialog,
          )
        else
          ...bills.map((bill) {
            final paid = bill.isPaid(_selectedMonth);
            final dueDate = safeDateForMonth(
              _selectedMonth.year,
              _selectedMonth.month,
              bill.dueDay,
            );
            final overdue = !paid &&
                dueDate.isBefore(DateTime(today.year, today.month, today.day));
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: paid
                      ? Colors.green.withOpacity(.12)
                      : overdue
                          ? Colors.red.withOpacity(.12)
                          : null,
                  child: Icon(
                    paid
                        ? Icons.check
                        : bill.type == BillType.cardPayment
                            ? Icons.credit_card
                            : Icons.receipt_long_outlined,
                    color: paid
                        ? Colors.green
                        : overdue
                            ? Colors.red
                            : null,
                  ),
                ),
                title: Text(bill.title),
                subtitle: Text(
                  '${bill.dueDay} 日到期 • ${bill.autopay ? '自動扣繳' : bill.type.label} • ${paid ? '已繳' : overdue ? '已逾期' : '待繳'}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${formatMoney(bill.amountCents)} 元'),
                    if (!paid)
                      TextButton(
                        onPressed: () => _markBillPaid(bill),
                        child: const Text('標記已繳'),
                      ),
                    PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'edit') _showBillDialog(existing: bill);
                        if (value == 'delete') {
                          _commit(() => _data.bills
                              .removeWhere((item) => item.id == bill.id));
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('編輯')),
                        PopupMenuItem(value: 'delete', child: Text('刪除')),
                      ],
                    ),
                  ],
                ),
                onTap: () => _showBillDialog(existing: bill),
              ),
            );
          }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final pages = [
      _overviewPage(),
      _entriesPage(),
      _budgetsPage(),
      _billsPage(),
      InvestmentPage(
        data: _data,
        onChanged: () => _commit(() {}),
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('安心記帳'),
        actions: [
          PopupMenuButton<String>(
            tooltip: '設定',
            onSelected: (value) {
              if (value == 'accounts') _showAccountsManager();
              if (value == 'categories') _showCategoriesManager();
              if (value == 'data') _showDataManager();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'accounts', child: Text('帳戶管理')),
              PopupMenuItem(value: 'categories', child: Text('分類管理')),
              PopupMenuItem(value: 'data', child: Text('資料與備份')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: pages[_selectedIndex],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (value) =>
            setState(() => _selectedIndex = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: '總覽'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined), label: '明細'),
          NavigationDestination(
              icon: Icon(Icons.savings_outlined), label: '預算'),
          NavigationDestination(
              icon: Icon(Icons.event_repeat_outlined), label: '帳單'),
          NavigationDestination(icon: Icon(Icons.show_chart), label: '投資'),
        ],
      ),
      floatingActionButton: _selectedIndex == 4
          ? null
          : FloatingActionButton.extended(
              onPressed: _showEntryDialog,
              icon: const Icon(Icons.add),
              label: const Text('新增交易'),
            ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.amountCents,
    required this.icon,
    this.color,
  });

  final String title;
  final int amountCents;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 250,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(child: Icon(icon, color: color)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(
                      '${formatMoney(amountCents)} 元',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: color,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallMetric extends StatelessWidget {
  const _SmallMetric({required this.label, required this.cents, this.color});

  final String label;
  final int cents;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label),
        const SizedBox(height: 4),
        Text(
          '${formatMoney(cents)} 元',
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child, this.action});

  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                if (action != null) action!,
              ],
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    required this.buttonText,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String message;
  final String buttonText;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Center(
        child: Column(
          children: [
            Icon(icon, size: 44, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            FilledButton(onPressed: onPressed, child: Text(buttonText)),
          ],
        ),
      ),
    );
  }
}

class _ImportCsvDialog extends StatefulWidget {
  const _ImportCsvDialog();

  @override
  State<_ImportCsvDialog> createState() => _ImportCsvDialogState();
}

class _ImportCsvDialogState extends State<_ImportCsvDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('還原 CSV'),
      content: SizedBox(
        width: 560,
        child: TextField(
          controller: _controller,
          minLines: 8,
          maxLines: 16,
          decoration: const InputDecoration(
            labelText: '貼上 CSV 備份內容',
            alignLabelWithHint: true,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final data = await Clipboard.getData(Clipboard.kTextPlain);
            if (data?.text != null) _controller.text = data!.text!;
          },
          child: const Text('從剪貼簿貼上'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('還原'),
        ),
      ],
    );
  }
}
