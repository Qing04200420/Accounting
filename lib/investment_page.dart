import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'investment_models.dart';
import 'models.dart';
import 'twse_price_service.dart';

class InvestmentPage extends StatefulWidget {
  const InvestmentPage({
    super.key,
    required this.data,
    required this.onChanged,
    this.priceService,
  });

  final AppData data;
  final VoidCallback onChanged;
  final TwsePriceService? priceService;

  @override
  State<InvestmentPage> createState() => _InvestmentPageState();
}

class _InvestmentPageState extends State<InvestmentPage> {
  String? _selectedAccountId;
  late final TwsePriceService _priceService;
  late final bool _ownsPriceService;
  bool _updatingPrices = false;

  @override
  void initState() {
    super.initState();
    _ownsPriceService = widget.priceService == null;
    _priceService = widget.priceService ??
        TwsePriceService(
          endpoint: kIsWeb
              ? TwsePriceService.localWebProxyEndpoint
              : TwsePriceService.officialEndpoint,
        );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _autoUpdatePricesIfNeeded();
    });
  }

  @override
  void dispose() {
    if (_ownsPriceService) _priceService.close();
    super.dispose();
  }

  AppData get data => widget.data;

  Account? _cashAccount(String id) {
    for (final account in data.accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  InvestmentAccount? _investmentAccount(String id) {
    for (final account in data.investmentAccounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  SecurityItem? _security(String id) {
    for (final security in data.securities) {
      if (security.id == id) return security;
    }
    return null;
  }

  void _changed() {
    setState(() {});
    widget.onChanged();
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  List<SecurityItem> get _twseSecurities => data.securities
      .where((item) =>
          item.type == SecurityType.taiwanStock ||
          item.type == SecurityType.taiwanEtf)
      .toList();

  void _autoUpdatePricesIfNeeded() {
    if (_twseSecurities.isEmpty || _updatingPrices) return;
    final lastUpdated = data.twsePriceUpdatedAt;
    if (lastUpdated == null ||
        DateTime.now().difference(lastUpdated) >= const Duration(hours: 6)) {
      _updateTwseClosingPrices(automatic: true);
    }
  }

  Future<void> _updateTwseClosingPrices({bool automatic = false}) async {
    final targets = _twseSecurities;
    if (targets.isEmpty) {
      if (!automatic) _message('尚未建立台股或台灣 ETF 標的');
      return;
    }
    if (_updatingPrices) return;
    setState(() => _updatingPrices = true);

    try {
      final result = await _priceService.fetchClosingPrices();
      if (!mounted) return;
      var matched = 0;
      var changed = 0;
      final missing = <String>[];
      for (var index = 0; index < data.securities.length; index++) {
        final security = data.securities[index];
        if (security.type == SecurityType.foreignStock) continue;
        final price = result.pricesCents[normalizeTwseSymbol(security.symbol)];
        if (price == null) {
          missing.add(security.symbol);
          continue;
        }
        matched++;
        if (security.currentPriceCents != price) {
          changed++;
          data.securities[index] = security.copyWith(currentPriceCents: price);
        }
      }
      data.twsePriceUpdatedAt = DateTime.now();
      data.twsePriceTradeDate = result.tradeDate;
      _changed();

      final dateText = result.tradeDate == null
          ? ''
          : '（${_formatDate(result.tradeDate!)} 收盤）';
      final missingText = missing.isEmpty
          ? ''
          : '；${missing.length} 檔查無上市資料：${missing.take(3).join('、')}${missing.length > 3 ? '…' : ''}';
      _message('已同步 $matched 檔$dateText，$changed 檔價格有變動$missingText');
    } on TwsePriceException catch (error) {
      if (!mounted) return;
      const webHint = kIsWeb ? '；Chrome 版請用 tool\\run_web.ps1 啟動' : '';
      _message('${error.message}$webHint');
    } finally {
      if (mounted) setState(() => _updatingPrices = false);
    }
  }

  String _formatDate(DateTime date) =>
      '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

  List<PositionSummary> get _positions {
    final result = <PositionSummary>[];
    for (final account in data.investmentAccounts) {
      if (_selectedAccountId != null && account.id != _selectedAccountId) {
        continue;
      }
      for (final security in data.securities) {
        final hasActivity = data.investmentActivities.any((item) =>
            item.investmentAccountId == account.id &&
            item.securityId == security.id);
        if (!hasActivity) continue;
        final position = calculatePosition(
          investmentAccountId: account.id,
          security: security,
          activities: data.investmentActivities,
        );
        if (position.quantityUnits != 0 ||
            position.realizedPnlCents != 0 ||
            position.dividendIncomeCents != 0) {
          result.add(position);
        }
      }
    }
    result.sort((a, b) => b.marketValueCents.compareTo(a.marketValueCents));
    return result;
  }

  Future<void> _showInvestmentAccountDialog({
    InvestmentAccount? existing,
  }) async {
    final available = data.accounts
        .where((item) =>
            item.type == AccountType.bank || item.type == AccountType.cash)
        .toList();
    if (available.isEmpty) {
      _message('請先建立銀行或現金交割帳戶');
      return;
    }
    final formKey = GlobalKey<FormState>();
    var name = existing?.name ?? '';
    var settlementAccountId =
        existing?.settlementAccountId ?? available.first.id;
    var commissionPercent = existing == null
        ? '0.1425'
        : (existing.commissionRatePpm / 10000).toString();
    var minimumFee = formatMoney(existing?.minimumCommissionCents ?? 2000);
    final result = await showDialog<InvestmentAccount>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(existing == null ? '新增證券戶' : '編輯證券戶'),
        content: SizedBox(
          width: 450,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: name,
                  decoration: const InputDecoration(labelText: '證券戶名稱'),
                  onChanged: (value) => name = value,
                  validator: (value) =>
                      (value?.trim().isEmpty ?? true) ? '請輸入證券戶名稱' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: settlementAccountId,
                  decoration: const InputDecoration(labelText: '綁定交割帳戶'),
                  items: available
                      .map((item) => DropdownMenuItem(
                            value: item.id,
                            child: Text(item.name),
                          ))
                      .toList(),
                  onChanged: (value) =>
                      settlementAccountId = value ?? settlementAccountId,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: commissionPercent,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: '手續費率（%）',
                          helperText: '預設 0.1425%',
                        ),
                        onChanged: (value) => commissionPercent = value,
                        validator: (value) {
                          final number = double.tryParse(value ?? '');
                          return number == null || number < 0
                              ? '請輸入有效費率'
                              : null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        initialValue: minimumFee,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(labelText: '最低手續費'),
                        onChanged: (value) => minimumFee = value,
                        validator: (value) =>
                            parseMoneyToCents(value ?? '') == null
                                ? '請輸入有效金額'
                                : null,
                      ),
                    ),
                  ],
                ),
              ],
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
              final percent = double.parse(commissionPercent);
              Navigator.pop(
                dialogContext,
                InvestmentAccount(
                  id: existing?.id ?? newId('broker'),
                  name: name.trim(),
                  settlementAccountId: settlementAccountId,
                  commissionRatePpm: (percent * 10000).round(),
                  minimumCommissionCents: parseMoneyToCents(minimumFee)!,
                ),
              );
            },
            child: const Text('儲存'),
          ),
        ],
      ),
    );
    if (result == null) return;
    final index =
        data.investmentAccounts.indexWhere((item) => item.id == result.id);
    if (index < 0) {
      data.investmentAccounts.add(result);
    } else {
      data.investmentAccounts[index] = result;
    }
    _selectedAccountId ??= result.id;
    _changed();
  }

  Future<void> _showSecurityDialog({SecurityItem? existing}) async {
    final formKey = GlobalKey<FormState>();
    var symbol = existing?.symbol ?? '';
    var name = existing?.name ?? '';
    var type = existing?.type ?? SecurityType.taiwanStock;
    var currentPrice =
        existing == null ? '' : formatMoney(existing.currentPriceCents);
    final result = await showDialog<SecurityItem>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? '新增投資標的' : '編輯投資標的'),
          content: SizedBox(
            width: 430,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: symbol,
                          decoration: const InputDecoration(labelText: '代號'),
                          onChanged: (value) => symbol = value,
                          validator: (value) =>
                              (value?.trim().isEmpty ?? true) ? '請輸入代號' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          initialValue: name,
                          decoration: const InputDecoration(labelText: '名稱'),
                          onChanged: (value) => name = value,
                          validator: (value) =>
                              (value?.trim().isEmpty ?? true) ? '請輸入名稱' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<SecurityType>(
                    value: type,
                    decoration: const InputDecoration(labelText: '標的類型'),
                    items: SecurityType.values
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
                    initialValue: currentPrice,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: '目前市價',
                      helperText: '第一版由使用者手動更新',
                    ),
                    onChanged: (value) => currentPrice = value,
                    validator: (value) {
                      final cents = parseMoneyToCents(value ?? '');
                      return cents == null || cents < 0 ? '請輸入有效市價' : null;
                    },
                  ),
                ],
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
                final normalizedSymbol = symbol.trim().toUpperCase();
                final duplicate = data.securities.any((item) =>
                    item.id != existing?.id && item.symbol == normalizedSymbol);
                if (duplicate) {
                  _message('標的代號不可重複');
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  SecurityItem(
                    id: existing?.id ?? newId('security'),
                    symbol: normalizedSymbol,
                    name: name.trim(),
                    type: type,
                    currentPriceCents: parseMoneyToCents(currentPrice)!,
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
    final index = data.securities.indexWhere((item) => item.id == result.id);
    if (index < 0) {
      data.securities.add(result);
    } else {
      data.securities[index] = result;
    }
    _changed();
  }

  Future<void> _showActivityDialog({InvestmentActivity? existing}) async {
    if (data.investmentAccounts.isEmpty) {
      _message('請先建立證券戶');
      return;
    }
    if (data.securities.isEmpty) {
      _message('請先建立投資標的');
      return;
    }
    final formKey = GlobalKey<FormState>();
    var type = existing?.type ?? InvestmentActivityType.buy;
    var accountId = existing?.investmentAccountId ??
        _selectedAccountId ??
        data.investmentAccounts.first.id;
    var securityId = existing?.securityId ?? data.securities.first.id;
    var date = existing?.occurredAt ?? DateTime.now();
    var settlementDate =
        existing?.settlementAt ?? date.add(const Duration(days: 2));
    var quantityText =
        existing == null ? '' : formatShares(existing.quantityUnits);
    var priceText = existing == null ? '' : formatMoney(existing.priceCents);
    var commissionText =
        existing == null ? '' : formatMoney(existing.commissionCents);
    var taxText = existing == null ? '' : formatMoney(existing.taxCents);
    var cashText =
        existing == null ? '' : formatMoney(existing.cashAmountCents);
    var affectCash = existing?.affectSettlementBalance ?? true;
    var note = existing?.note ?? '';
    var dayTrade = false;

    final result = await showDialog<InvestmentActivity>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final account = _investmentAccount(accountId)!;
          final security = _security(securityId)!;
          final isTrade = type == InvestmentActivityType.buy ||
              type == InvestmentActivityType.sell;
          final usesQuantity =
              isTrade || type == InvestmentActivityType.stockDividend;
          return AlertDialog(
            title: Text(existing == null ? '新增投資活動' : '編輯投資活動'),
            content: SizedBox(
              width: 500,
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<InvestmentActivityType>(
                        value: type,
                        decoration: const InputDecoration(labelText: '活動類型'),
                        items: InvestmentActivityType.values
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
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: accountId,
                              decoration:
                                  const InputDecoration(labelText: '證券戶'),
                              items: data.investmentAccounts
                                  .map((item) => DropdownMenuItem(
                                        value: item.id,
                                        child: Text(item.name),
                                      ))
                                  .toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  setDialogState(() => accountId = value);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: securityId,
                              decoration:
                                  const InputDecoration(labelText: '投資標的'),
                              items: data.securities
                                  .map((item) => DropdownMenuItem(
                                        value: item.id,
                                        child:
                                            Text('${item.symbol} ${item.name}'),
                                      ))
                                  .toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  setDialogState(() => securityId = value);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      if (usesQuantity) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: quantityText,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(labelText: '股數'),
                          onChanged: (value) => quantityText = value,
                          validator: (value) {
                            final units = sharesToUnits(value ?? '');
                            if (units <= 0) return '請輸入大於 0 的股數';
                            if (type == InvestmentActivityType.sell) {
                              final available = calculatePosition(
                                investmentAccountId: accountId,
                                security: security,
                                activities: data.investmentActivities
                                    .where((item) => item.id != existing?.id),
                              ).quantityUnits;
                              if (units > available) {
                                return '賣出股數超過庫存 ${formatShares(available)} 股';
                              }
                            }
                            return null;
                          },
                        ),
                      ],
                      if (isTrade) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: priceText,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(labelText: '成交單價'),
                          onChanged: (value) => priceText = value,
                          validator: (value) {
                            final cents = parseMoneyToCents(value ?? '');
                            return cents == null || cents <= 0
                                ? '請輸入成交價'
                                : null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: commissionText,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: '實際手續費（可留空估算）',
                          ),
                          onChanged: (value) => commissionText = value,
                          validator: (value) => value != null &&
                                  value.trim().isNotEmpty &&
                                  parseMoneyToCents(value) == null
                              ? '請輸入有效金額'
                              : null,
                        ),
                      ],
                      if (type == InvestmentActivityType.sell) ...[
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('現股當沖優惠稅率'),
                          value: dayTrade,
                          onChanged: (value) =>
                              setDialogState(() => dayTrade = value),
                        ),
                        TextFormField(
                          initialValue: taxText,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: '實際交易稅（可留空估算）',
                          ),
                          onChanged: (value) => taxText = value,
                          validator: (value) => value != null &&
                                  value.trim().isNotEmpty &&
                                  parseMoneyToCents(value) == null
                              ? '請輸入有效金額'
                              : null,
                        ),
                      ],
                      if (type == InvestmentActivityType.cashDividend ||
                          type == InvestmentActivityType.fee) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: cashText,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText:
                                type == InvestmentActivityType.cashDividend
                                    ? '稅前股利總額'
                                    : '費用金額',
                          ),
                          onChanged: (value) => cashText = value,
                          validator: (value) {
                            final cents = parseMoneyToCents(value ?? '');
                            return cents == null || cents <= 0 ? '請輸入金額' : null;
                          },
                        ),
                      ],
                      if (type == InvestmentActivityType.cashDividend) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: taxText,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration:
                              const InputDecoration(labelText: '扣繳稅費（選填）'),
                          onChanged: (value) => taxText = value,
                        ),
                      ],
                      const SizedBox(height: 12),
                      ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          side: BorderSide(
                              color: Theme.of(context).colorScheme.outline),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        title: const Text('成交／發放日'),
                        subtitle:
                            Text('${date.year}/${date.month}/${date.day}'),
                        trailing: const Icon(Icons.calendar_month),
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: date,
                            firstDate: DateTime(1990),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setDialogState(() {
                              date = picked;
                              if (isTrade) {
                                settlementDate =
                                    picked.add(const Duration(days: 2));
                              }
                            });
                          }
                        },
                      ),
                      if (isTrade) ...[
                        const SizedBox(height: 12),
                        ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            side: BorderSide(
                                color: Theme.of(context).colorScheme.outline),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          title: const Text('交割日'),
                          subtitle: Text(
                            '${settlementDate.year}/${settlementDate.month}/${settlementDate.day}',
                          ),
                          trailing: const Icon(Icons.event_available_outlined),
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: settlementDate,
                              firstDate: date,
                              lastDate: DateTime(2100),
                            );
                            if (picked != null) {
                              setDialogState(() => settlementDate = picked);
                            }
                          },
                        ),
                      ],
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                            '同步影響交割帳戶：${_cashAccount(account.settlementAccountId)?.name ?? '-'}'),
                        subtitle: const Text('取消可用於匯入舊資料，避免重複計算現金'),
                        value: affectCash,
                        onChanged: (value) =>
                            setDialogState(() => affectCash = value),
                      ),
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
                  final quantity =
                      usesQuantity ? sharesToUnits(quantityText) : 0;
                  final price = isTrade ? parseMoneyToCents(priceText)! : 0;
                  final gross = ((price * quantity) / 10000).round();
                  final commission = isTrade && commissionText.trim().isEmpty
                      ? estimateCommissionCents(
                          grossAmountCents: gross,
                          account: account,
                        )
                      : parseMoneyToCents(commissionText) ?? 0;
                  final tax = type == InvestmentActivityType.sell &&
                          taxText.trim().isEmpty
                      ? estimateSellTaxCents(
                          grossAmountCents: gross,
                          security: security,
                          dayTrade: dayTrade,
                        )
                      : parseMoneyToCents(taxText) ?? 0;
                  Navigator.pop(
                    dialogContext,
                    InvestmentActivity(
                      id: existing?.id ?? newId('activity'),
                      investmentAccountId: accountId,
                      securityId: securityId,
                      type: type,
                      occurredAt: date,
                      settlementAt: isTrade ? settlementDate : null,
                      quantityUnits: quantity,
                      priceCents: price,
                      commissionCents: commission,
                      taxCents: tax,
                      cashAmountCents: parseMoneyToCents(cashText) ?? 0,
                      affectSettlementBalance: affectCash,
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
    final index =
        data.investmentActivities.indexWhere((item) => item.id == result.id);
    if (index < 0) {
      data.investmentActivities.add(result);
    } else {
      data.investmentActivities[index] = result;
    }
    _changed();
  }

  Future<void> _showAccountsManager() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('證券戶管理'),
          content: SizedBox(
            width: 500,
            child: data.investmentAccounts.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('尚未建立證券戶'),
                  )
                : ListView(
                    shrinkWrap: true,
                    children: data.investmentAccounts.map((account) {
                      final used = data.investmentActivities.any(
                          (item) => item.investmentAccountId == account.id);
                      return ListTile(
                        leading: const Icon(Icons.account_balance),
                        title: Text(account.name),
                        subtitle: Text(
                          '交割：${_cashAccount(account.settlementAccountId)?.name ?? '已刪除'} • 手續費 ${(account.commissionRatePpm / 10000)}%',
                        ),
                        onTap: () async {
                          await _showInvestmentAccountDialog(existing: account);
                          if (dialogContext.mounted) setDialogState(() {});
                        },
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: used
                              ? null
                              : () {
                                  data.investmentAccounts.removeWhere(
                                      (item) => item.id == account.id);
                                  if (_selectedAccountId == account.id) {
                                    _selectedAccountId = null;
                                  }
                                  _changed();
                                  setDialogState(() {});
                                },
                        ),
                      );
                    }).toList(),
                  ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                await _showInvestmentAccountDialog();
                if (dialogContext.mounted) setDialogState(() {});
              },
              icon: const Icon(Icons.add),
              label: const Text('新增證券戶'),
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

  Future<void> _showSecuritiesManager() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('投資標的管理'),
          content: SizedBox(
            width: 500,
            child: data.securities.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('尚未建立投資標的'),
                  )
                : ListView(
                    shrinkWrap: true,
                    children: data.securities.map((security) {
                      final used = data.investmentActivities
                          .any((item) => item.securityId == security.id);
                      return ListTile(
                        title: Text('${security.symbol} ${security.name}'),
                        subtitle: Text(security.type.label),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                                '${formatMoney(security.currentPriceCents)} 元'),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: used
                                  ? null
                                  : () {
                                      data.securities.removeWhere(
                                          (item) => item.id == security.id);
                                      _changed();
                                      setDialogState(() {});
                                    },
                            ),
                          ],
                        ),
                        onTap: () async {
                          await _showSecurityDialog(existing: security);
                          if (dialogContext.mounted) setDialogState(() {});
                        },
                      );
                    }).toList(),
                  ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                await _showSecurityDialog();
                if (dialogContext.mounted) setDialogState(() {});
              },
              icon: const Icon(Icons.add),
              label: const Text('新增標的'),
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

  Widget _metric(String label, int cents, {Color? color}) {
    return SizedBox(
      width: 190,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 4),
              Text(
                '${formatMoney(cents)} 元',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final positions = _positions;
    final marketValue =
        positions.fold(0, (sum, item) => sum + item.marketValueCents);
    final cost = positions.fold(0, (sum, item) => sum + item.costCents);
    final unrealized =
        positions.fold(0, (sum, item) => sum + item.unrealizedPnlCents);
    final realizedAndIncome = positions.fold(
      0,
      (sum, item) =>
          sum +
          item.realizedPnlCents +
          item.dividendIncomeCents -
          item.otherFeesCents,
    );
    final activities = data.investmentActivities.where((item) {
      return _selectedAccountId == null ||
          item.investmentAccountId == _selectedAccountId;
    }).toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('投資總覽', style: Theme.of(context).textTheme.titleLarge),
        if (data.twsePriceTradeDate != null) ...[
          const SizedBox(height: 4),
          Text(
            '上市標的收盤價：${_formatDate(data.twsePriceTradeDate!)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _showAccountsManager,
              icon: const Icon(Icons.account_balance_outlined),
              label: const Text('證券戶'),
            ),
            OutlinedButton.icon(
              onPressed: _showSecuritiesManager,
              icon: const Icon(Icons.list_alt),
              label: const Text('標的'),
            ),
            OutlinedButton.icon(
              onPressed: _updatingPrices ? null : _updateTwseClosingPrices,
              icon: _updatingPrices
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync),
              label: Text(_updatingPrices ? '更新中' : '更新收盤價'),
            ),
            FilledButton.icon(
              onPressed: _showActivityDialog,
              icon: const Icon(Icons.add),
              label: const Text('記錄買賣／股利'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (data.investmentAccounts.isNotEmpty)
          DropdownButtonFormField<String?>(
            value: _selectedAccountId,
            decoration: const InputDecoration(labelText: '證券戶篩選'),
            items: [
              const DropdownMenuItem<String?>(
                  value: null, child: Text('全部證券戶')),
              ...data.investmentAccounts
                  .map((item) => DropdownMenuItem<String?>(
                        value: item.id,
                        child: Text(item.name),
                      )),
            ],
            onChanged: (value) => setState(() => _selectedAccountId = value),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _metric('持倉市值', marketValue),
            _metric('持倉成本', cost),
            _metric(
              '未實現損益',
              unrealized,
              color: unrealized >= 0 ? Colors.red : Colors.green,
            ),
            _metric(
              '已實現＋股利',
              realizedAndIncome,
              color: realizedAndIncome >= 0 ? Colors.red : Colors.green,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('目前持倉', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (positions.where((item) => item.quantityUnits > 0).isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('尚無持倉，請先建立證券戶、標的並記錄買進')),
                  )
                else
                  ...positions
                      .where((item) => item.quantityUnits > 0)
                      .map((position) {
                    final security = _security(position.securityId)!;
                    final account =
                        _investmentAccount(position.investmentAccountId)!;
                    final pnl = position.unrealizedPnlCents;
                    final returnRate = position.costCents == 0
                        ? 0.0
                        : pnl / position.costCents * 100;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${security.symbol} ${security.name}'),
                      subtitle: Text(
                        '${account.name} • ${formatShares(position.quantityUnits)} 股 • 均價 ${formatMoney(position.averageCostCentsPerShare)} • 市價 ${formatMoney(security.currentPriceCents)}',
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${formatMoney(position.marketValueCents)} 元'),
                          Text(
                            '${pnl >= 0 ? '+' : ''}${formatMoney(pnl)} (${returnRate.toStringAsFixed(2)}%)',
                            style: TextStyle(
                              color: pnl >= 0 ? Colors.red : Colors.green,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      onTap: () => _showSecurityDialog(existing: security),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('最近投資活動', style: Theme.of(context).textTheme.titleMedium),
                if (activities.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('尚無買賣或股利紀錄')),
                  )
                else
                  ...activities.take(30).map((activity) {
                    final security = _security(activity.securityId);
                    final account =
                        _investmentAccount(activity.investmentAccountId);
                    final amount =
                        activity.type == InvestmentActivityType.cashDividend ||
                                activity.type == InvestmentActivityType.fee
                            ? activity.cashAmountCents
                            : activity.grossAmountCents;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        child: Icon(activity.type == InvestmentActivityType.buy
                            ? Icons.add_shopping_cart
                            : activity.type == InvestmentActivityType.sell
                                ? Icons.sell_outlined
                                : Icons.payments_outlined),
                      ),
                      title: Text(
                          '${activity.type.label} • ${security?.symbol ?? '-'}'),
                      subtitle: Text(
                        '${activity.occurredAt.year}/${activity.occurredAt.month}/${activity.occurredAt.day} • ${account?.name ?? '-'}${activity.quantityUnits > 0 ? ' • ${formatShares(activity.quantityUnits)} 股' : ''}${activity.settlementAt == null ? '' : ' • 交割 ${activity.settlementAt!.month}/${activity.settlementAt!.day}'}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${formatMoney(amount)} 元'),
                          PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'edit') {
                                _showActivityDialog(existing: activity);
                              } else if (value == 'delete') {
                                data.investmentActivities.removeWhere(
                                    (item) => item.id == activity.id);
                                _changed();
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('編輯')),
                              PopupMenuItem(value: 'delete', child: Text('刪除')),
                            ],
                          ),
                        ],
                      ),
                      onTap: () => _showActivityDialog(existing: activity),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          '說明：市價、手續費與稅費均為試算，請以券商交割單及官方公告為準。當前採移動加權平均成本計算。',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }
}
