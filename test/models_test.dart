import 'package:expense_tracker/models.dart';
import 'package:expense_tracker/investment_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('金額以整數分儲存並正確格式化', () {
    expect(parseMoneyToCents('1,234.56'), 123456);
    expect(parseMoneyToCents('-1000'), -100000);
    expect(parseMoneyToCents('12.345'), isNull);
    expect(formatMoney(123456), '1,234.56');
  });

  test('CSV 備份可完整還原', () {
    final data = AppData();
    data.twsePriceUpdatedAt = DateTime(2026, 7, 16, 17, 30);
    data.twsePriceTradeDate = DateTime(2026, 7, 15);
    const account = Account(
      id: 'account_1',
      name: '主帳戶',
      type: AccountType.bank,
      openingBalanceCents: 100000,
    );
    data.accounts.add(account);
    data.entries.add(LedgerEntry(
      id: 'entry_1',
      title: '午餐, 咖啡',
      type: EntryType.expense,
      amountCents: 15000,
      occurredAt: DateTime(2026, 7, 16),
      categoryId: 'expense_food',
      fromAccountId: account.id,
      note: '含逗號的備註, 測試',
    ));
    data.investmentAccounts.add(const InvestmentAccount(
      id: 'broker_1',
      name: '測試證券',
      settlementAccountId: 'account_1',
    ));
    data.securities.add(const SecurityItem(
      id: 'security_1',
      symbol: '0050',
      name: '台灣50',
      type: SecurityType.taiwanEtf,
      currentPriceCents: 5200,
    ));
    data.investmentActivities.add(InvestmentActivity(
      id: 'activity_1',
      investmentAccountId: 'broker_1',
      securityId: 'security_1',
      type: InvestmentActivityType.buy,
      occurredAt: DateTime(2026, 7, 16),
      quantityUnits: 100 * 10000,
      priceCents: 5000,
      commissionCents: 2000,
    ));

    final restored = AppData.fromCsv(data.toCsv());

    expect(restored.accounts.single.name, '主帳戶');
    expect(restored.entries.single.title, '午餐, 咖啡');
    expect(restored.entries.single.note, '含逗號的備註, 測試');
    expect(restored.entries.single.amountCents, 15000);
    expect(restored.investmentAccounts.single.name, '測試證券');
    expect(restored.securities.single.symbol, '0050');
    expect(restored.investmentActivities.single.quantityUnits, 1000000);
    expect(restored.twsePriceUpdatedAt, DateTime(2026, 7, 16, 17, 30));
    expect(restored.twsePriceTradeDate, DateTime(2026, 7, 15));
  });

  test('JSON 可保留證交所同步時間', () {
    final data = AppData(
      twsePriceUpdatedAt: DateTime(2026, 7, 16, 17, 30),
      twsePriceTradeDate: DateTime(2026, 7, 15),
    );

    final restored = AppData.decode(data.encode());

    expect(restored.twsePriceUpdatedAt, DateTime(2026, 7, 16, 17, 30));
    expect(restored.twsePriceTradeDate, DateTime(2026, 7, 15));
  });
}
