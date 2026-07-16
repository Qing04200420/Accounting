enum SecurityType { taiwanStock, taiwanEtf, foreignStock }

extension SecurityTypeText on SecurityType {
  String get label => switch (this) {
        SecurityType.taiwanStock => '台股',
        SecurityType.taiwanEtf => '台灣 ETF',
        SecurityType.foreignStock => '海外股票／ETF',
      };

  int get defaultSellTaxPpm => switch (this) {
        SecurityType.taiwanStock => 3000,
        SecurityType.taiwanEtf => 1000,
        SecurityType.foreignStock => 0,
      };
}

enum InvestmentActivityType { buy, sell, cashDividend, stockDividend, fee }

extension InvestmentActivityTypeText on InvestmentActivityType {
  String get label => switch (this) {
        InvestmentActivityType.buy => '買進',
        InvestmentActivityType.sell => '賣出',
        InvestmentActivityType.cashDividend => '現金股利',
        InvestmentActivityType.stockDividend => '股票股利／配股',
        InvestmentActivityType.fee => '其他費用',
      };
}

class InvestmentAccount {
  const InvestmentAccount({
    required this.id,
    required this.name,
    required this.settlementAccountId,
    this.commissionRatePpm = 1425,
    this.minimumCommissionCents = 2000,
  });

  final String id;
  final String name;
  final String settlementAccountId;
  final int commissionRatePpm;
  final int minimumCommissionCents;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'settlementAccountId': settlementAccountId,
        'commissionRatePpm': commissionRatePpm,
        'minimumCommissionCents': minimumCommissionCents,
      };

  factory InvestmentAccount.fromJson(Map<String, Object?> json) =>
      InvestmentAccount(
        id: json['id']! as String,
        name: json['name']! as String,
        settlementAccountId: json['settlementAccountId']! as String,
        commissionRatePpm: json['commissionRatePpm'] as int? ?? 1425,
        minimumCommissionCents: json['minimumCommissionCents'] as int? ?? 2000,
      );
}

class SecurityItem {
  const SecurityItem({
    required this.id,
    required this.symbol,
    required this.name,
    required this.type,
    required this.currentPriceCents,
  });

  final String id;
  final String symbol;
  final String name;
  final SecurityType type;
  final int currentPriceCents;

  SecurityItem copyWith({int? currentPriceCents}) => SecurityItem(
        id: id,
        symbol: symbol,
        name: name,
        type: type,
        currentPriceCents: currentPriceCents ?? this.currentPriceCents,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'symbol': symbol,
        'name': name,
        'type': type.name,
        'currentPriceCents': currentPriceCents,
      };

  factory SecurityItem.fromJson(Map<String, Object?> json) => SecurityItem(
        id: json['id']! as String,
        symbol: json['symbol']! as String,
        name: json['name']! as String,
        type: SecurityType.values.byName(json['type']! as String),
        currentPriceCents: json['currentPriceCents'] as int? ?? 0,
      );
}

class InvestmentActivity {
  const InvestmentActivity({
    required this.id,
    required this.investmentAccountId,
    required this.securityId,
    required this.type,
    required this.occurredAt,
    this.settlementAt,
    this.quantityUnits = 0,
    this.priceCents = 0,
    this.commissionCents = 0,
    this.taxCents = 0,
    this.cashAmountCents = 0,
    this.affectSettlementBalance = true,
    this.note = '',
  });

  /// One share is represented by 10,000 units to support fractional holdings.
  final int quantityUnits;
  final String id;
  final String investmentAccountId;
  final String securityId;
  final InvestmentActivityType type;
  final DateTime occurredAt;
  final DateTime? settlementAt;
  final int priceCents;
  final int commissionCents;
  final int taxCents;
  final int cashAmountCents;
  final bool affectSettlementBalance;
  final String note;

  int get grossAmountCents => ((priceCents * quantityUnits) / 10000).round();

  int get settlementCashFlowCents => switch (type) {
        InvestmentActivityType.buy =>
          -(grossAmountCents + commissionCents + taxCents),
        InvestmentActivityType.sell =>
          grossAmountCents - commissionCents - taxCents,
        InvestmentActivityType.cashDividend =>
          cashAmountCents - commissionCents - taxCents,
        InvestmentActivityType.stockDividend => 0,
        InvestmentActivityType.fee => -cashAmountCents.abs(),
      };

  Map<String, Object?> toJson() => {
        'id': id,
        'investmentAccountId': investmentAccountId,
        'securityId': securityId,
        'type': type.name,
        'occurredAt': occurredAt.toIso8601String(),
        'settlementAt': settlementAt?.toIso8601String(),
        'quantityUnits': quantityUnits,
        'priceCents': priceCents,
        'commissionCents': commissionCents,
        'taxCents': taxCents,
        'cashAmountCents': cashAmountCents,
        'affectSettlementBalance': affectSettlementBalance,
        'note': note,
      };

  factory InvestmentActivity.fromJson(Map<String, Object?> json) =>
      InvestmentActivity(
        id: json['id']! as String,
        investmentAccountId: json['investmentAccountId']! as String,
        securityId: json['securityId']! as String,
        type: InvestmentActivityType.values.byName(json['type']! as String),
        occurredAt: DateTime.parse(json['occurredAt']! as String),
        settlementAt: json['settlementAt'] == null
            ? null
            : DateTime.parse(json['settlementAt']! as String),
        quantityUnits: json['quantityUnits'] as int? ?? 0,
        priceCents: json['priceCents'] as int? ?? 0,
        commissionCents: json['commissionCents'] as int? ?? 0,
        taxCents: json['taxCents'] as int? ?? 0,
        cashAmountCents: json['cashAmountCents'] as int? ?? 0,
        affectSettlementBalance:
            json['affectSettlementBalance'] as bool? ?? true,
        note: json['note'] as String? ?? '',
      );
}

class PositionSummary {
  const PositionSummary({
    required this.investmentAccountId,
    required this.securityId,
    required this.quantityUnits,
    required this.costCents,
    required this.marketValueCents,
    required this.realizedPnlCents,
    required this.dividendIncomeCents,
    required this.otherFeesCents,
  });

  final String investmentAccountId;
  final String securityId;
  final int quantityUnits;
  final int costCents;
  final int marketValueCents;
  final int realizedPnlCents;
  final int dividendIncomeCents;
  final int otherFeesCents;

  int get averageCostCentsPerShare =>
      quantityUnits == 0 ? 0 : ((costCents * 10000) / quantityUnits).round();
  int get unrealizedPnlCents => marketValueCents - costCents;
  int get totalReturnCents =>
      realizedPnlCents +
      unrealizedPnlCents +
      dividendIncomeCents -
      otherFeesCents;
}

int sharesToUnits(String value) {
  final normalized = value.trim().replaceAll(',', '');
  final parsed = double.tryParse(normalized);
  if (parsed == null || !parsed.isFinite) return -1;
  return (parsed * 10000).round();
}

String formatShares(int units) {
  final value = units / 10000;
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '');
}

int estimateCommissionCents({
  required int grossAmountCents,
  required InvestmentAccount account,
}) {
  if (grossAmountCents <= 0) return 0;
  final estimated =
      ((grossAmountCents * account.commissionRatePpm) / 1000000).round();
  return estimated < account.minimumCommissionCents
      ? account.minimumCommissionCents
      : estimated;
}

int estimateSellTaxCents({
  required int grossAmountCents,
  required SecurityItem security,
  bool dayTrade = false,
}) {
  final ppm = dayTrade && security.type == SecurityType.taiwanStock
      ? 1500
      : security.type.defaultSellTaxPpm;
  return ((grossAmountCents * ppm) / 1000000).round();
}

PositionSummary calculatePosition({
  required String investmentAccountId,
  required SecurityItem security,
  required Iterable<InvestmentActivity> activities,
}) {
  final relevant = activities
      .where((item) =>
          item.investmentAccountId == investmentAccountId &&
          item.securityId == security.id)
      .toList()
    ..sort((a, b) {
      final date = a.occurredAt.compareTo(b.occurredAt);
      return date == 0 ? a.id.compareTo(b.id) : date;
    });
  var quantity = 0;
  var cost = 0;
  var realized = 0;
  var dividends = 0;
  var otherFees = 0;
  for (final activity in relevant) {
    switch (activity.type) {
      case InvestmentActivityType.buy:
        quantity += activity.quantityUnits;
        cost += activity.grossAmountCents +
            activity.commissionCents +
            activity.taxCents;
      case InvestmentActivityType.sell:
        if (activity.quantityUnits > quantity) {
          throw StateError('賣出股數超過庫存');
        }
        final allocatedCost = quantity == 0
            ? 0
            : ((cost * activity.quantityUnits) / quantity).round();
        realized += activity.grossAmountCents -
            activity.commissionCents -
            activity.taxCents -
            allocatedCost;
        quantity -= activity.quantityUnits;
        cost -= allocatedCost;
      case InvestmentActivityType.cashDividend:
        dividends += activity.cashAmountCents -
            activity.commissionCents -
            activity.taxCents;
      case InvestmentActivityType.stockDividend:
        quantity += activity.quantityUnits;
      case InvestmentActivityType.fee:
        otherFees += activity.cashAmountCents.abs();
    }
  }
  final marketValue = ((security.currentPriceCents * quantity) / 10000).round();
  return PositionSummary(
    investmentAccountId: investmentAccountId,
    securityId: security.id,
    quantityUnits: quantity,
    costCents: cost,
    marketValueCents: marketValue,
    realizedPnlCents: realized,
    dividendIncomeCents: dividends,
    otherFeesCents: otherFees,
  );
}
