import 'package:flutter/material.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '簡易記帳',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const ExpenseTrackerPage(),
    );
  }
}

class ExpenseTrackerPage extends StatefulWidget {
  const ExpenseTrackerPage({super.key});

  @override
  State<ExpenseTrackerPage> createState() => _ExpenseTrackerPageState();
}

class _ExpenseTrackerPageState extends State<ExpenseTrackerPage> {
  int _selectedIndex = 0;

  final List<ExpenseRecord> _records = [
    // ExpenseRecord(
    //   title: '午餐',
    //   amount: 120,
    //   isExpense: true,
    //   icon: Icons.fastfood,
    //   date: DateTime.now(),
    //   paymentMethod: '現金',
    // ),
    // ExpenseRecord(
    //   title: '薪水',
    //   amount: 30000,
    //   isExpense: false,
    //   icon: Icons.account_balance_wallet,
    //   date: DateTime.now(),
    //   paymentMethod: '匯款',
    //   accountName: 'A銀行帳戶',
    // ),
  ];

  final List<AccountItem> _accounts = [];

  String _selectedRange = '月';
  DateTime? _selectedDate;
  String? _selectedAccountFilter;

  static const List<String> _paymentMethods = ['現金', '信用卡', '匯款', '電子支付'];

  Future<void> _showAccountDialog({AccountItem? account, String? initialCategory}) async {
    final nameController = TextEditingController(text: account?.name ?? '');
    final balanceController = TextEditingController(
      text: account == null ? '0' : account.initialBalance.toStringAsFixed(0),
    );
    String selectedCategory = account?.category ?? initialCategory ?? '銀行帳戶';
    final oldName = account?.name;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(account == null ? '新增帳戶' : '編輯帳戶'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedCategory,
                  decoration: const InputDecoration(labelText: '帳戶類型'),
                  items: const [
                    DropdownMenuItem(value: '現金', child: Text('現金')),
                    DropdownMenuItem(value: '銀行帳戶', child: Text('銀行帳戶')),
                    DropdownMenuItem(value: '信用卡', child: Text('信用卡')),
                    DropdownMenuItem(value: '電子支付', child: Text('電子支付')),
                    DropdownMenuItem(value: '悠遊卡', child: Text('悠遊卡')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      selectedCategory = value;
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: '帳戶名稱'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: balanceController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '初始餘額'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                final balance = double.tryParse(balanceController.text) ?? 0;
                if (name.isEmpty) {
                  return;
                }
                setState(() {
                  if (account == null) {
                    _accounts.add(
                      AccountItem(name: name, initialBalance: balance, category: selectedCategory),
                    );
                  } else {
                    final index = _accounts.indexOf(account);
                    if (index >= 0) {
                      _accounts[index] = AccountItem(
                        name: name,
                        initialBalance: balance,
                        category: selectedCategory,
                      );
                      for (final record in _records) {
                        if (record.accountName == oldName) {
                          record.accountName = name;
                        }
                      }
                    }
                  }
                  if (_selectedAccountFilter != null && _selectedAccountFilter == oldName) {
                    _selectedAccountFilter = name;
                  }
                });
                Navigator.of(dialogContext).pop();
              },
              child: Text(account == null ? '新增帳戶' : '儲存帳戶'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteAccount(AccountItem account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('刪除帳戶'),
          content: Text('確定要刪除帳戶「${account.name}」嗎？相關交易將解除帳戶連結。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('刪除'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    setState(() {
      _accounts.remove(account);
      for (final record in _records) {
        if (record.accountName == account.name) {
          record.accountName = null;
        }
      }
      if (_selectedAccountFilter == account.name) {
        _selectedAccountFilter = null;
      }
    });
  }

  Future<void> _showAccountTransactionsDialog(AccountItem account) async {
    final relatedRecords = _getRecordsForAccount(account);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('帳戶交易：${account.name}'),
          content: SizedBox(
            width: 320,
            child: relatedRecords.isEmpty
                ? const Text('目前沒有此帳戶相關交易')
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: relatedRecords.length,
                    itemBuilder: (context, index) {
                      final record = relatedRecords[index];
                      return ListTile(
                        title: Text(record.title),
                        subtitle: Text(
                          '${record.isExpense ? '支出' : '收入'} • ${record.amount.toStringAsFixed(0)} 元',
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('關閉'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showRecordDialog({ExpenseRecord? record, required int? index}) async {
    final titleController = TextEditingController(text: record?.title ?? '');
    final amountController = TextEditingController(
      text: record == null ? '' : record.amount.toStringAsFixed(0),
    );
    bool isExpense = record?.isExpense ?? true;
    IconData selectedIcon = record?.icon ?? Icons.attach_money;
    DateTime selectedDate = record?.date ?? DateTime.now();
    String selectedPaymentMethod = record?.paymentMethod ?? '現金';
    String? selectedAccountName = record?.accountName;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(record == null ? '新增記帳' : '編輯記帳'),
          content: StatefulBuilder(
            builder: (context, setDialogState) {
              final relevantAccounts = _getAccountsForPayment(selectedPaymentMethod);
              if (selectedAccountName != null &&
                  !relevantAccounts.any((account) => account.name == selectedAccountName)) {
                selectedAccountName = null;
              }
              if (selectedAccountName == null && relevantAccounts.isNotEmpty) {
                selectedAccountName = relevantAccounts.first.name;
              }

              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(labelText: '項目名稱'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: '金額'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<bool>(
                      value: isExpense,
                      decoration: const InputDecoration(labelText: '類型'),
                      items: const [
                        DropdownMenuItem(value: true, child: Text('支出')),
                        DropdownMenuItem(value: false, child: Text('收入')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            isExpense = value;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedPaymentMethod,
                      decoration: const InputDecoration(labelText: '付款方式'),
                      items: _paymentMethods.map((method) {
                        return DropdownMenuItem(value: method, child: Text(method));
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            selectedPaymentMethod = value;
                            if (value == '現金') {
                              selectedAccountName = null;
                            } else {
                              final available = _getAccountsForPayment(value);
                              selectedAccountName = available.isNotEmpty ? available.first.name : null;
                            }
                          });
                        }
                      },
                    ),
                    if (relevantAccounts.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      if (relevantAccounts.isEmpty)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('目前沒有可用帳戶，請先新增'),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: () {
                                Navigator.of(dialogContext).pop();
                                _showAccountDialog(initialCategory: selectedPaymentMethod == '信用卡'
                                    ? '信用卡'
                                    : selectedPaymentMethod == '匯款'
                                        ? '銀行帳戶'
                                        : selectedPaymentMethod == '現金'
                                            ? '現金'
                                            : '電子支付');
                              },
                              icon: const Icon(Icons.add),
                              label: const Text('新增帳戶'),
                            ),
                          ],
                        )
                      else
                        Column(
                          children: [
                            DropdownButtonFormField<String>(
                              value: selectedAccountName,
                              decoration: InputDecoration(
                                labelText: selectedPaymentMethod == '信用卡'
                                    ? '信用卡'
                                    : selectedPaymentMethod == '匯款'
                                        ? '匯出帳戶'
                                        : '電子支付帳戶',
                              ),
                              items: relevantAccounts.map((account) {
                                return DropdownMenuItem(value: account.name, child: Text(account.name));
                              }).toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  setDialogState(() {
                                    selectedAccountName = value;
                                  });
                                }
                              },
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: () {
                                Navigator.of(dialogContext).pop();
                                _showAccountDialog(initialCategory: selectedPaymentMethod == '信用卡'
                                    ? '信用卡'
                                    : selectedPaymentMethod == '匯款'
                                        ? '銀行帳戶'
                                        : selectedPaymentMethod == '現金'
                                            ? '現金'
                                            : '電子支付');
                              },
                              icon: const Icon(Icons.add),
                              label: const Text('新增帳戶'),
                            ),
                          ],
                        ),
                    ],
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setDialogState(() {
                            selectedDate = picked;
                          });
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(labelText: '日期'),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('${selectedDate.year}/${selectedDate.month}/${selectedDate.day}'),
                            const Icon(Icons.calendar_today),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text('圖示'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        Icons.fastfood,
                        Icons.house,
                        Icons.water_drop,
                        Icons.router,
                        Icons.movie,
                        Icons.shopping_bag,
                        Icons.local_taxi,
                        Icons.school,
                        Icons.sports_esports,
                        Icons.flight,
                      ].map((icon) {
                        final isSelected = icon == selectedIcon;
                        return GestureDetector(
                          onTap: () {
                            setDialogState(() {
                              selectedIcon = icon;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.teal : Colors.grey[200],
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(icon, color: isSelected ? Colors.white : Colors.black),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final title = titleController.text.trim();
                final amount = double.tryParse(amountController.text) ?? 0;
                if (title.isEmpty) {
                  return;
                }

                setState(() {
                  final newRecord = ExpenseRecord(
                    title: title,
                    amount: amount,
                    isExpense: isExpense,
                    icon: selectedIcon,
                    date: selectedDate,
                    paymentMethod: selectedPaymentMethod,
                    accountName: selectedAccountName,
                  );
                  if (record == null) {
                    _records.add(newRecord);
                  } else if (index != null) {
                    _records[index] = newRecord;
                  }
                });
                Navigator.of(dialogContext).pop();
              },
              child: Text(record == null ? '新增' : '儲存'),
            ),
          ],
        );
      },
    );
  }

  List<AccountItem> _getAccountsForPayment(String paymentMethod) {
    switch (paymentMethod) {
      case '現金':
        return _accounts.where((account) => account.category == '現金').toList();
      case '信用卡':
        return _accounts.where((account) => account.category == '信用卡').toList();
      case '匯款':
        return _accounts.where((account) => account.category == '銀行帳戶').toList();
      case '電子支付':
        return _accounts.where((account) => account.category == '電子支付' || account.category == '悠遊卡').toList();
      default:
        return [];
    }
  }

  double _getAccountChange(AccountItem account) {
    return _records.where((record) {
      return record.accountName == account.name;
    }).fold<double>(0, (sum, record) {
      return record.isExpense ? sum - record.amount : sum + record.amount;
    });
  }

  double _getAccountBalance(AccountItem account) {
    return account.initialBalance + _getAccountChange(account);
  }

  List<ExpenseRecord> _getRecordsForAccount(AccountItem account) {
    return _records.where((record) => record.accountName == account.name).toList();
  }

  double _getTotalAccountBalance() {
    return _accounts.fold<double>(0, (sum, account) => sum + _getAccountBalance(account));
  }

  @override
  Widget build(BuildContext context) {
    final totalExpense = _records
        .where((record) => record.isExpense)
        .fold<double>(0, (sum, record) => sum + record.amount);
    final totalIncome = _records
        .where((record) => !record.isExpense)
        .fold<double>(0, (sum, record) => sum + record.amount);
    final totalAssets = _getTotalAccountBalance();
    final totalAccountBalance = _getTotalAccountBalance();

    final filteredRecords = _records.where((record) {
      if (_selectedAccountFilter != null && _selectedAccountFilter != '全部帳戶') {
        return record.accountName == _selectedAccountFilter;
      }
      final now = DateTime.now();
      if (_selectedDate != null) {
        return record.date.year == _selectedDate!.year &&
            record.date.month == _selectedDate!.month &&
            record.date.day == _selectedDate!.day;
      }

      switch (_selectedRange) {
        case '年':
          return record.date.year == now.year;
        case '週':
          final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
          final endOfWeek = startOfWeek.add(const Duration(days: 6));
          return record.date.isAfter(startOfWeek.subtract(const Duration(days: 1))) &&
              record.date.isBefore(endOfWeek.add(const Duration(days: 1)));
        case '日':
          return record.date.year == now.year &&
              record.date.month == now.month &&
              record.date.day == now.day;
        case '月':
        default:
          return record.date.year == now.year && record.date.month == now.month;
      }
    }).toList();

    final reportExpense = filteredRecords
        .where((record) => record.isExpense)
        .fold<double>(0, (sum, record) => sum + record.amount);
    final reportIncome = filteredRecords
        .where((record) => !record.isExpense)
        .fold<double>(0, (sum, record) => sum + record.amount);
    final reportRecords = filteredRecords;
    final overviewRecords = _records.where((record) {
      if (_selectedDate == null) {
        return true;
      }
      return record.date.year == _selectedDate!.year &&
          record.date.month == _selectedDate!.month &&
          record.date.day == _selectedDate!.day;
    }).toList();

    final pages = [
      Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '目前總資產',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${totalAssets.toStringAsFixed(0)} 元',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _SummaryTile(label: '支出', value: totalExpense),
                        _SummaryTile(label: '收入', value: totalIncome),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 8),
                    Text('帳戶總額', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    ..._accounts.map((account) {
                      final balance = _getAccountBalance(account);
                      final change = _getAccountChange(account);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(account.name),
                                  Text(
                                    '初始餘額 ${account.initialBalance.toStringAsFixed(0)} + 交易變動 ${change.toStringAsFixed(0)}',
                                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit, size: 18),
                                  onPressed: () => _showAccountDialog(account: account),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete, size: 18),
                                  onPressed: () => _deleteAccount(account),
                                ),
                              ],
                            ),
                            const SizedBox(width: 8),
                            Text('${balance.toStringAsFixed(0)} 元'),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('全帳戶加總'),
                        Text('${totalAccountBalance.toStringAsFixed(0)} 元',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: _selectedAccountFilter ?? '全部帳戶',
                      decoration: const InputDecoration(labelText: '付款帳戶來源'),
                      items: [
                        const DropdownMenuItem(value: '全部帳戶', child: Text('全部帳戶')),
                        ..._accounts.map((account) {
                          return DropdownMenuItem(value: account.name, child: Text(account.name));
                        }),
                      ],
                      onChanged: (value) {
                        setState(() {
                          _selectedAccountFilter = value == '全部帳戶' ? null : value;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: _accounts.map((account) {
                        return ActionChip(
                          label: Text(account.name),
                          avatar: const Icon(Icons.account_balance_wallet, size: 18),
                          onPressed: () {
                            _showAccountTransactionsDialog(account);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton.icon(
                            onPressed: () => _showAccountDialog(),
                            icon: const Icon(Icons.add),
                            label: const Text('新增帳戶'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('日期查詢'),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _selectedDate ?? DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setState(() {
                            _selectedDate = picked;
                          });
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(labelText: '選擇日期'),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_selectedDate == null
                                ? '全部日期'
                                : '${_selectedDate!.year}/${_selectedDate!.month}/${_selectedDate!.day}'),
                            const Icon(Icons.calendar_today),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _selectedDate = null;
                        });
                      },
                      child: const Text('清除日期查詢'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (overviewRecords.isEmpty)
              Center(
                child: Text(_selectedDate == null
                    ? '目前沒有記錄'
                    : '目前沒有符合此日期的記錄'),
              )
            else
              SizedBox(
                height: 320,
                child: ListView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: overviewRecords.length,
                  itemBuilder: (context, index) {
                    final record = overviewRecords[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: record.isExpense ? Colors.red[100] : Colors.green[100],
                          child: Icon(
                            record.icon,
                            color: record.isExpense ? Colors.red : Colors.green,
                          ),
                        ),
                        title: Text(record.title),
                        subtitle: Text(
                          '${record.isExpense ? '支出' : '收入'} • ${record.paymentMethod} • ${record.date.year}/${record.date.month}/${record.date.day}',
                        ),
                        trailing: Text(
                          '${record.amount.toStringAsFixed(0)} 元',
                          style: TextStyle(
                            color: record.isExpense ? Colors.red : Colors.green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onTap: () {
                          final actualIndex = _records.indexOf(record);
                          _showRecordDialog(record: record, index: actualIndex);
                        },
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('報表篩選'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: ['年', '月', '週', '日'].map((range) {
                        final selected = _selectedRange == range;
                        return ChoiceChip(
                          label: Text(range),
                          selected: selected,
                          onSelected: (_) {
                            setState(() {
                              _selectedRange = range;
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _SummaryTile(label: '本期支出', value: reportExpense),
                        _SummaryTile(label: '本期收入', value: reportIncome),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (reportRecords.isEmpty)
              const Center(child: Text('目前沒有符合此期間的記錄'))
            else
              SizedBox(
                height: 320,
                child: ListView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: reportRecords.length,
                  itemBuilder: (context, index) {
                    final record = reportRecords[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: record.isExpense ? Colors.red[100] : Colors.green[100],
                          child: Icon(
                            record.icon,
                            color: record.isExpense ? Colors.red : Colors.green,
                          ),
                        ),
                        title: Text(record.title),
                        subtitle: Text(
                          '${record.isExpense ? '支出' : '收入'} • ${record.paymentMethod} • ${record.date.year}/${record.date.month}/${record.date.day}',
                        ),
                        trailing: Text(
                          '${record.amount.toStringAsFixed(0)} 元',
                          style: TextStyle(
                            color: record.isExpense ? Colors.red : Colors.green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('簡易記帳'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.wallet), label: '消費總覽'),
          NavigationDestination(icon: Icon(Icons.bar_chart), label: '報表'),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showRecordDialog(index: null),
        icon: const Icon(Icons.add),
        label: const Text('新增'),
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 14)),
        const SizedBox(height: 4),
        Text(
          '${value.toStringAsFixed(0)} 元',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}

class AccountItem {
  AccountItem({required this.name, required this.initialBalance, required this.category});

  final String name;
  final double initialBalance;
  final String category;
}

class ExpenseRecord {
  ExpenseRecord({
    required this.title,
    required this.amount,
    required this.isExpense,
    required this.icon,
    required this.date,
    required this.paymentMethod,
    this.accountName,
  });

  final String title;
  final double amount;
  final bool isExpense;
  final IconData icon;
  final DateTime date;
  final String paymentMethod;
  String? accountName;
}
