import 'package:expense_tracker/investment_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const account = InvestmentAccount(
    id: 'broker_1',
    name: '測試證券',
    settlementAccountId: 'bank_1',
  );
  const security = SecurityItem(
    id: 'security_1',
    symbol: '2330',
    name: '台積電',
    type: SecurityType.taiwanStock,
    currentPriceCents: 5500,
  );

  test('估算手續費、股票交易稅與當沖稅', () {
    expect(
      estimateCommissionCents(
        grossAmountCents: 5000000,
        account: account,
      ),
      7125,
    );
    expect(
      estimateSellTaxCents(
        grossAmountCents: 2400000,
        security: security,
      ),
      7200,
    );
    expect(
      estimateSellTaxCents(
        grossAmountCents: 2400000,
        security: security,
        dayTrade: true,
      ),
      3600,
    );
  });

  test('部分賣出後正確計算庫存成本與已實現損益', () {
    final activities = [
      InvestmentActivity(
        id: '1',
        investmentAccountId: account.id,
        securityId: security.id,
        type: InvestmentActivityType.buy,
        occurredAt: DateTime(2026, 1, 1),
        quantityUnits: 1000 * 10000,
        priceCents: 5000,
        commissionCents: 7125,
      ),
      InvestmentActivity(
        id: '2',
        investmentAccountId: account.id,
        securityId: security.id,
        type: InvestmentActivityType.sell,
        occurredAt: DateTime(2026, 2, 1),
        quantityUnits: 400 * 10000,
        priceCents: 6000,
        commissionCents: 3420,
        taxCents: 7200,
      ),
      InvestmentActivity(
        id: '3',
        investmentAccountId: account.id,
        securityId: security.id,
        type: InvestmentActivityType.cashDividend,
        occurredAt: DateTime(2026, 3, 1),
        cashAmountCents: 200000,
      ),
    ];

    final position = calculatePosition(
      investmentAccountId: account.id,
      security: security,
      activities: activities,
    );

    expect(position.quantityUnits, 600 * 10000);
    expect(position.costCents, 3004275);
    expect(position.averageCostCentsPerShare, 5007);
    expect(position.marketValueCents, 3300000);
    expect(position.realizedPnlCents, 386530);
    expect(position.unrealizedPnlCents, 295725);
    expect(position.dividendIncomeCents, 200000);
    expect(position.totalReturnCents, 882255);
  });

  test('賣出股數超過庫存時拒絕計算', () {
    final activities = [
      InvestmentActivity(
        id: '1',
        investmentAccountId: account.id,
        securityId: security.id,
        type: InvestmentActivityType.sell,
        occurredAt: DateTime(2026),
        quantityUnits: 1 * 10000,
        priceCents: 5000,
      ),
    ];

    expect(
      () => calculatePosition(
        investmentAccountId: account.id,
        security: security,
        activities: activities,
      ),
      throwsStateError,
    );
  });

  test('買賣與股利現金流正確影響交割戶', () {
    final buy = InvestmentActivity(
      id: 'buy',
      investmentAccountId: account.id,
      securityId: security.id,
      type: InvestmentActivityType.buy,
      occurredAt: DateTime(2026),
      quantityUnits: 100 * 10000,
      priceCents: 5000,
      commissionCents: 2000,
    );
    final dividend = InvestmentActivity(
      id: 'dividend',
      investmentAccountId: account.id,
      securityId: security.id,
      type: InvestmentActivityType.cashDividend,
      occurredAt: DateTime(2026),
      cashAmountCents: 100000,
      taxCents: 10000,
    );

    expect(buy.settlementCashFlowCents, -502000);
    expect(dividend.settlementCashFlowCents, 90000);
  });
}
