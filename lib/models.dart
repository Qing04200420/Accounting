import 'dart:convert';

import 'investment_models.dart';

enum AccountType { cash, bank, creditCard, eWallet }

extension AccountTypeText on AccountType {
  String get label => switch (this) {
        AccountType.cash => '現金',
        AccountType.bank => '銀行帳戶',
        AccountType.creditCard => '信用卡',
        AccountType.eWallet => '電子支付',
      };

  IconKind get iconKind => switch (this) {
        AccountType.cash => IconKind.wallet,
        AccountType.bank => IconKind.bank,
        AccountType.creditCard => IconKind.card,
        AccountType.eWallet => IconKind.phone,
      };
}

enum IconKind { wallet, bank, card, phone }

enum EntryType { expense, income, transfer, refund }

extension EntryTypeText on EntryType {
  String get label => switch (this) {
        EntryType.expense => '支出',
        EntryType.income => '收入',
        EntryType.transfer => '轉帳',
        EntryType.refund => '退款',
      };

  bool get usesExpenseCategory =>
      this == EntryType.expense || this == EntryType.refund;
}

enum CategoryKind { expense, income }

extension CategoryKindText on CategoryKind {
  String get label => this == CategoryKind.expense ? '支出' : '收入';
}

enum BillType { expense, cardPayment }

extension BillTypeText on BillType {
  String get label => this == BillType.expense ? '一般帳單' : '信用卡繳款';
}

String newId([String prefix = 'id']) =>
    '${prefix}_${DateTime.now().microsecondsSinceEpoch}';

int? parseMoneyToCents(String input) {
  final normalized = input.trim().replaceAll(',', '');
  final match = RegExp(r'^(-?)(\d+)(?:\.(\d{1,2}))?$').firstMatch(normalized);
  if (match == null) return null;
  final sign = match.group(1) == '-' ? -1 : 1;
  final units = int.parse(match.group(2)!);
  final decimals = (match.group(3) ?? '').padRight(2, '0');
  return sign * (units * 100 + (decimals.isEmpty ? 0 : int.parse(decimals)));
}

String formatMoney(int cents) {
  final negative = cents < 0;
  final absolute = cents.abs();
  final units = absolute ~/ 100;
  final decimals = absolute % 100;
  final grouped = units.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
  final suffix = decimals == 0 ? '' : '.${decimals.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}$grouped$suffix';
}

String monthKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}';

DateTime safeDateForMonth(int year, int month, int day) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day.clamp(1, lastDay));
}

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.type,
    required this.openingBalanceCents,
    this.statementDay,
    this.dueDay,
  });

  final String id;
  final String name;
  final AccountType type;
  final int openingBalanceCents;
  final int? statementDay;
  final int? dueDay;

  Account copyWith({
    String? name,
    AccountType? type,
    int? openingBalanceCents,
    int? statementDay,
    int? dueDay,
    bool clearCardDays = false,
  }) {
    return Account(
      id: id,
      name: name ?? this.name,
      type: type ?? this.type,
      openingBalanceCents: openingBalanceCents ?? this.openingBalanceCents,
      statementDay: clearCardDays ? null : statementDay ?? this.statementDay,
      dueDay: clearCardDays ? null : dueDay ?? this.dueDay,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'openingBalanceCents': openingBalanceCents,
        'statementDay': statementDay,
        'dueDay': dueDay,
      };

  factory Account.fromJson(Map<String, Object?> json) => Account(
        id: json['id']! as String,
        name: json['name']! as String,
        type: AccountType.values.byName(json['type']! as String),
        openingBalanceCents: json['openingBalanceCents']! as int,
        statementDay: json['statementDay'] as int?,
        dueDay: json['dueDay'] as int?,
      );
}

class FinanceCategory {
  const FinanceCategory({
    required this.id,
    required this.name,
    required this.kind,
  });

  final String id;
  final String name;
  final CategoryKind kind;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
      };

  factory FinanceCategory.fromJson(Map<String, Object?> json) =>
      FinanceCategory(
        id: json['id']! as String,
        name: json['name']! as String,
        kind: CategoryKind.values.byName(json['kind']! as String),
      );
}

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.title,
    required this.type,
    required this.amountCents,
    required this.occurredAt,
    this.categoryId,
    this.fromAccountId,
    this.toAccountId,
    this.note = '',
  });

  final String id;
  final String title;
  final EntryType type;
  final int amountCents;
  final DateTime occurredAt;
  final String? categoryId;
  final String? fromAccountId;
  final String? toAccountId;
  final String note;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'type': type.name,
        'amountCents': amountCents,
        'occurredAt': occurredAt.toIso8601String(),
        'categoryId': categoryId,
        'fromAccountId': fromAccountId,
        'toAccountId': toAccountId,
        'note': note,
      };

  factory LedgerEntry.fromJson(Map<String, Object?> json) => LedgerEntry(
        id: json['id']! as String,
        title: json['title']! as String,
        type: EntryType.values.byName(json['type']! as String),
        amountCents: json['amountCents']! as int,
        occurredAt: DateTime.parse(json['occurredAt']! as String),
        categoryId: json['categoryId'] as String?,
        fromAccountId: json['fromAccountId'] as String?,
        toAccountId: json['toAccountId'] as String?,
        note: json['note'] as String? ?? '',
      );
}

class BudgetPlan {
  const BudgetPlan({
    required this.id,
    required this.categoryId,
    required this.monthlyLimitCents,
  });

  final String id;
  final String categoryId;
  final int monthlyLimitCents;

  Map<String, Object?> toJson() => {
        'id': id,
        'categoryId': categoryId,
        'monthlyLimitCents': monthlyLimitCents,
      };

  factory BudgetPlan.fromJson(Map<String, Object?> json) => BudgetPlan(
        id: json['id']! as String,
        categoryId: json['categoryId']! as String,
        monthlyLimitCents: json['monthlyLimitCents']! as int,
      );
}

class RecurringBill {
  const RecurringBill({
    required this.id,
    required this.title,
    required this.amountCents,
    required this.dueDay,
    required this.accountId,
    required this.autopay,
    this.type = BillType.expense,
    this.categoryId,
    this.toAccountId,
    this.paidCycles = const <String>{},
  });

  final String id;
  final String title;
  final int amountCents;
  final int dueDay;
  final String accountId;
  final BillType type;
  final String? categoryId;
  final String? toAccountId;
  final bool autopay;
  final Set<String> paidCycles;

  bool isPaid(DateTime month) => paidCycles.contains(monthKey(month));

  RecurringBill markPaid(DateTime month) => RecurringBill(
        id: id,
        title: title,
        amountCents: amountCents,
        dueDay: dueDay,
        accountId: accountId,
        type: type,
        categoryId: categoryId,
        toAccountId: toAccountId,
        autopay: autopay,
        paidCycles: {...paidCycles, monthKey(month)},
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'amountCents': amountCents,
        'dueDay': dueDay,
        'accountId': accountId,
        'billType': type.name,
        'categoryId': categoryId,
        'toAccountId': toAccountId,
        'autopay': autopay,
        'paidCycles': paidCycles.toList()..sort(),
      };

  factory RecurringBill.fromJson(Map<String, Object?> json) => RecurringBill(
        id: json['id']! as String,
        title: json['title']! as String,
        amountCents: json['amountCents']! as int,
        dueDay: json['dueDay']! as int,
        accountId: json['accountId']! as String,
        type: BillType.values.byName(json['billType'] as String? ?? 'expense'),
        categoryId: json['categoryId'] as String?,
        toAccountId: json['toAccountId'] as String?,
        autopay: json['autopay'] as bool? ?? false,
        paidCycles: Set<String>.from(json['paidCycles'] as List? ?? const []),
      );
}

class AppData {
  AppData({
    List<Account>? accounts,
    List<FinanceCategory>? categories,
    List<LedgerEntry>? entries,
    List<BudgetPlan>? budgets,
    List<RecurringBill>? bills,
    List<InvestmentAccount>? investmentAccounts,
    List<SecurityItem>? securities,
    List<InvestmentActivity>? investmentActivities,
    this.twsePriceUpdatedAt,
    this.twsePriceTradeDate,
  })  : accounts = accounts?.toList() ?? [],
        categories = categories?.toList() ?? defaultCategories().toList(),
        entries = entries?.toList() ?? [],
        budgets = budgets?.toList() ?? [],
        bills = bills?.toList() ?? [],
        investmentAccounts = investmentAccounts?.toList() ?? [],
        securities = securities?.toList() ?? [],
        investmentActivities = investmentActivities?.toList() ?? [];

  static const schemaVersion = 3;

  final List<Account> accounts;
  final List<FinanceCategory> categories;
  final List<LedgerEntry> entries;
  final List<BudgetPlan> budgets;
  final List<RecurringBill> bills;
  final List<InvestmentAccount> investmentAccounts;
  final List<SecurityItem> securities;
  final List<InvestmentActivity> investmentActivities;
  DateTime? twsePriceUpdatedAt;
  DateTime? twsePriceTradeDate;

  static List<FinanceCategory> defaultCategories() => const [
        FinanceCategory(
            id: 'expense_food', name: '飲食', kind: CategoryKind.expense),
        FinanceCategory(
            id: 'expense_transport', name: '交通', kind: CategoryKind.expense),
        FinanceCategory(
            id: 'expense_home', name: '居家', kind: CategoryKind.expense),
        FinanceCategory(
            id: 'expense_fun', name: '娛樂', kind: CategoryKind.expense),
        FinanceCategory(
            id: 'expense_health', name: '醫療', kind: CategoryKind.expense),
        FinanceCategory(
            id: 'expense_other', name: '其他支出', kind: CategoryKind.expense),
        FinanceCategory(
            id: 'income_salary', name: '薪資', kind: CategoryKind.income),
        FinanceCategory(
            id: 'income_bonus', name: '獎金', kind: CategoryKind.income),
        FinanceCategory(
            id: 'income_other', name: '其他收入', kind: CategoryKind.income),
      ];

  Map<String, Object?> toJson() => {
        'schemaVersion': schemaVersion,
        'accounts': accounts.map((item) => item.toJson()).toList(),
        'categories': categories.map((item) => item.toJson()).toList(),
        'entries': entries.map((item) => item.toJson()).toList(),
        'budgets': budgets.map((item) => item.toJson()).toList(),
        'bills': bills.map((item) => item.toJson()).toList(),
        'investmentAccounts':
            investmentAccounts.map((item) => item.toJson()).toList(),
        'securities': securities.map((item) => item.toJson()).toList(),
        'investmentActivities':
            investmentActivities.map((item) => item.toJson()).toList(),
        'twsePriceUpdatedAt': twsePriceUpdatedAt?.toIso8601String(),
        'twsePriceTradeDate': twsePriceTradeDate?.toIso8601String(),
      };

  String encode() => jsonEncode(toJson());

  factory AppData.decode(String raw) {
    final json = jsonDecode(raw) as Map<String, Object?>;
    return AppData(
      accounts: (json['accounts'] as List? ?? const [])
          .map((item) =>
              Account.fromJson(Map<String, Object?>.from(item as Map)))
          .toList(),
      categories: (json['categories'] as List? ?? const [])
          .map((item) =>
              FinanceCategory.fromJson(Map<String, Object?>.from(item as Map)))
          .toList(),
      entries: (json['entries'] as List? ?? const [])
          .map((item) =>
              LedgerEntry.fromJson(Map<String, Object?>.from(item as Map)))
          .toList(),
      budgets: (json['budgets'] as List? ?? const [])
          .map((item) =>
              BudgetPlan.fromJson(Map<String, Object?>.from(item as Map)))
          .toList(),
      bills: (json['bills'] as List? ?? const [])
          .map((item) =>
              RecurringBill.fromJson(Map<String, Object?>.from(item as Map)))
          .toList(),
      investmentAccounts: (json['investmentAccounts'] as List? ?? const [])
          .map((item) => InvestmentAccount.fromJson(
              Map<String, Object?>.from(item as Map)))
          .toList(),
      securities: (json['securities'] as List? ?? const [])
          .map((item) =>
              SecurityItem.fromJson(Map<String, Object?>.from(item as Map)))
          .toList(),
      investmentActivities: (json['investmentActivities'] as List? ?? const [])
          .map((item) => InvestmentActivity.fromJson(
              Map<String, Object?>.from(item as Map)))
          .toList(),
      twsePriceUpdatedAt: json['twsePriceUpdatedAt'] == null
          ? null
          : DateTime.parse(json['twsePriceUpdatedAt']! as String),
      twsePriceTradeDate: json['twsePriceTradeDate'] == null
          ? null
          : DateTime.parse(json['twsePriceTradeDate']! as String),
    );
  }

  String toCsv() {
    const headers = [
      'entity',
      'id',
      'name',
      'type',
      'amountCents',
      'date',
      'categoryId',
      'fromAccountId',
      'toAccountId',
      'note',
      'openingBalanceCents',
      'statementDay',
      'dueDay',
      'monthlyLimitCents',
      'accountId',
      'autopay',
      'paidCycles',
      'billType',
      'settlementAccountId',
      'commissionRatePpm',
      'minimumCommissionCents',
      'symbol',
      'securityType',
      'currentPriceCents',
      'investmentAccountId',
      'securityId',
      'quantityUnits',
      'priceCents',
      'commissionCents',
      'taxCents',
      'cashAmountCents',
      'affectSettlementBalance',
      'settlementDate',
      'twsePriceUpdatedAt',
      'twsePriceTradeDate'
    ];
    final rows = <List<Object?>>[headers];
    void addRow(Map<String, Object?> values) {
      rows.add(headers.map((header) => values[header]).toList());
    }

    if (twsePriceUpdatedAt != null || twsePriceTradeDate != null) {
      addRow({
        'entity': 'metadata',
        'twsePriceUpdatedAt': twsePriceUpdatedAt?.toIso8601String(),
        'twsePriceTradeDate': twsePriceTradeDate?.toIso8601String(),
      });
    }

    for (final item in accounts) {
      addRow({
        'entity': 'account',
        'id': item.id,
        'name': item.name,
        'type': item.type.name,
        'openingBalanceCents': item.openingBalanceCents,
        'statementDay': item.statementDay,
        'dueDay': item.dueDay,
      });
    }
    for (final item in categories) {
      addRow({
        'entity': 'category',
        'id': item.id,
        'name': item.name,
        'type': item.kind.name,
      });
    }
    for (final item in entries) {
      addRow({
        'entity': 'entry',
        'id': item.id,
        'name': item.title,
        'type': item.type.name,
        'amountCents': item.amountCents,
        'date': item.occurredAt.toIso8601String(),
        'categoryId': item.categoryId,
        'fromAccountId': item.fromAccountId,
        'toAccountId': item.toAccountId,
        'note': item.note,
      });
    }
    for (final item in budgets) {
      addRow({
        'entity': 'budget',
        'id': item.id,
        'categoryId': item.categoryId,
        'monthlyLimitCents': item.monthlyLimitCents,
      });
    }
    for (final item in bills) {
      addRow({
        'entity': 'bill',
        'id': item.id,
        'name': item.title,
        'amountCents': item.amountCents,
        'categoryId': item.categoryId,
        'toAccountId': item.toAccountId,
        'dueDay': item.dueDay,
        'accountId': item.accountId,
        'autopay': item.autopay,
        'paidCycles': item.paidCycles.join('|'),
        'billType': item.type.name,
      });
    }
    for (final item in investmentAccounts) {
      addRow({
        'entity': 'investmentAccount',
        'id': item.id,
        'name': item.name,
        'settlementAccountId': item.settlementAccountId,
        'commissionRatePpm': item.commissionRatePpm,
        'minimumCommissionCents': item.minimumCommissionCents,
      });
    }
    for (final item in securities) {
      addRow({
        'entity': 'security',
        'id': item.id,
        'name': item.name,
        'symbol': item.symbol,
        'securityType': item.type.name,
        'currentPriceCents': item.currentPriceCents,
      });
    }
    for (final item in investmentActivities) {
      addRow({
        'entity': 'investmentActivity',
        'id': item.id,
        'type': item.type.name,
        'date': item.occurredAt.toIso8601String(),
        'settlementDate': item.settlementAt?.toIso8601String(),
        'note': item.note,
        'investmentAccountId': item.investmentAccountId,
        'securityId': item.securityId,
        'quantityUnits': item.quantityUnits,
        'priceCents': item.priceCents,
        'commissionCents': item.commissionCents,
        'taxCents': item.taxCents,
        'cashAmountCents': item.cashAmountCents,
        'affectSettlementBalance': item.affectSettlementBalance,
      });
    }
    return rows.map((row) {
      final padded = [
        ...row,
        ...List<Object?>.filled(headers.length - row.length, null)
      ];
      return padded.map(_csvCell).join(',');
    }).join('\r\n');
  }

  factory AppData.fromCsv(String raw) {
    final rows = _parseCsv(raw);
    if (rows.length < 2) throw const FormatException('備份沒有資料');
    final headers = rows.first;
    final index = <String, int>{
      for (var i = 0; i < headers.length; i++) headers[i]: i
    };
    String value(List<String> row, String key) {
      final position = index[key];
      return position == null || position >= row.length ? '' : row[position];
    }

    final data = AppData(categories: []);
    for (final row in rows.skip(1)) {
      final entity = value(row, 'entity');
      if (entity.isEmpty) continue;
      switch (entity) {
        case 'metadata':
          data.twsePriceUpdatedAt = value(row, 'twsePriceUpdatedAt').isEmpty
              ? null
              : DateTime.parse(value(row, 'twsePriceUpdatedAt'));
          data.twsePriceTradeDate = value(row, 'twsePriceTradeDate').isEmpty
              ? null
              : DateTime.parse(value(row, 'twsePriceTradeDate'));
        case 'account':
          data.accounts.add(Account(
            id: value(row, 'id'),
            name: value(row, 'name'),
            type: AccountType.values.byName(value(row, 'type')),
            openingBalanceCents: int.parse(value(row, 'openingBalanceCents')),
            statementDay: int.tryParse(value(row, 'statementDay')),
            dueDay: int.tryParse(value(row, 'dueDay')),
          ));
        case 'category':
          data.categories.add(FinanceCategory(
            id: value(row, 'id'),
            name: value(row, 'name'),
            kind: CategoryKind.values.byName(value(row, 'type')),
          ));
        case 'entry':
          data.entries.add(LedgerEntry(
            id: value(row, 'id'),
            title: value(row, 'name'),
            type: EntryType.values.byName(value(row, 'type')),
            amountCents: int.parse(value(row, 'amountCents')),
            occurredAt: DateTime.parse(value(row, 'date')),
            categoryId: _emptyToNull(value(row, 'categoryId')),
            fromAccountId: _emptyToNull(value(row, 'fromAccountId')),
            toAccountId: _emptyToNull(value(row, 'toAccountId')),
            note: value(row, 'note'),
          ));
        case 'budget':
          data.budgets.add(BudgetPlan(
            id: value(row, 'id'),
            categoryId: value(row, 'categoryId'),
            monthlyLimitCents: int.parse(value(row, 'monthlyLimitCents')),
          ));
        case 'bill':
          data.bills.add(RecurringBill(
            id: value(row, 'id'),
            title: value(row, 'name'),
            amountCents: int.parse(value(row, 'amountCents')),
            dueDay: int.parse(value(row, 'dueDay')),
            accountId: value(row, 'accountId'),
            type: BillType.values.byName(
              value(row, 'billType').isEmpty
                  ? 'expense'
                  : value(row, 'billType'),
            ),
            categoryId: _emptyToNull(value(row, 'categoryId')),
            toAccountId: _emptyToNull(value(row, 'toAccountId')),
            autopay: value(row, 'autopay') == 'true',
            paidCycles: value(row, 'paidCycles').isEmpty
                ? {}
                : value(row, 'paidCycles').split('|').toSet(),
          ));
        case 'investmentAccount':
          data.investmentAccounts.add(InvestmentAccount(
            id: value(row, 'id'),
            name: value(row, 'name'),
            settlementAccountId: value(row, 'settlementAccountId'),
            commissionRatePpm: int.parse(value(row, 'commissionRatePpm')),
            minimumCommissionCents:
                int.parse(value(row, 'minimumCommissionCents')),
          ));
        case 'security':
          data.securities.add(SecurityItem(
            id: value(row, 'id'),
            symbol: value(row, 'symbol'),
            name: value(row, 'name'),
            type: SecurityType.values.byName(value(row, 'securityType')),
            currentPriceCents: int.parse(value(row, 'currentPriceCents')),
          ));
        case 'investmentActivity':
          data.investmentActivities.add(InvestmentActivity(
            id: value(row, 'id'),
            investmentAccountId: value(row, 'investmentAccountId'),
            securityId: value(row, 'securityId'),
            type: InvestmentActivityType.values.byName(value(row, 'type')),
            occurredAt: DateTime.parse(value(row, 'date')),
            settlementAt: value(row, 'settlementDate').isEmpty
                ? null
                : DateTime.parse(value(row, 'settlementDate')),
            quantityUnits: int.parse(value(row, 'quantityUnits')),
            priceCents: int.parse(value(row, 'priceCents')),
            commissionCents: int.parse(value(row, 'commissionCents')),
            taxCents: int.parse(value(row, 'taxCents')),
            cashAmountCents: int.parse(value(row, 'cashAmountCents')),
            affectSettlementBalance:
                value(row, 'affectSettlementBalance') != 'false',
            note: value(row, 'note'),
          ));
      }
    }
    if (data.categories.isEmpty) data.categories.addAll(defaultCategories());
    return data;
  }
}

String? _emptyToNull(String value) => value.isEmpty ? null : value;

String _csvCell(Object? value) {
  final text = value?.toString() ?? '';
  if (!text.contains(RegExp('[,"\r\n]'))) return text;
  return '"${text.replaceAll('"', '""')}"';
}

List<List<String>> _parseCsv(String input) {
  final rows = <List<String>>[];
  var row = <String>[];
  var field = StringBuffer();
  var quoted = false;
  for (var i = 0; i < input.length; i++) {
    final char = input[i];
    if (quoted) {
      if (char == '"') {
        if (i + 1 < input.length && input[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(char);
      }
    } else if (char == '"') {
      quoted = true;
    } else if (char == ',') {
      row.add(field.toString());
      field = StringBuffer();
    } else if (char == '\n') {
      row.add(field.toString());
      rows.add(row);
      row = <String>[];
      field = StringBuffer();
    } else if (char != '\r') {
      field.write(char);
    }
  }
  row.add(field.toString());
  if (row.any((item) => item.isNotEmpty)) rows.add(row);
  if (quoted) throw const FormatException('CSV 引號不完整');
  return rows;
}
