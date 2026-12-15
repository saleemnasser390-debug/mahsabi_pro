import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';

class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  List<AccountModel> _suppliers = [];
  List<AccountModel> _cashAccounts = [];
  int? _selectedSupplierId;
  int? _selectedCashAccountId;
  String _paymentMode = 'cash';

  final _nameCtrl = TextEditingController();
  final _skuCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController(text: 'جوالات');
  final _qtyCtrl = TextEditingController(text: '1');
  final _buyPriceCtrl = TextEditingController(text: '0');
  final _sellPriceCtrl = TextEditingController(text: '0');
  final _paidCtrl = TextEditingController(text: '0');
  final List<Map<String, dynamic>> _lines = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sups = await DatabaseService.instance.getAccounts(type: 'supplier');
    final daily = await DatabaseService.instance.getAccounts(type: 'daily_cash');
    final mainCash = await DatabaseService.instance.getAccounts(type: 'main_cash');
    final banks = await DatabaseService.instance.getAccounts(type: 'bank');
    final cashList = [...daily, ...mainCash, ...banks];
    setState(() {
      _suppliers = sups;
      _cashAccounts = cashList;
      if (_cashAccounts.isNotEmpty) _selectedCashAccountId ??= _cashAccounts.first.id;
    });
  }

  void _addLine() {
    final name = _nameCtrl.text.trim();
    final qty = int.tryParse(_qtyCtrl.text) ?? 0;
    final buy = double.tryParse(_buyPriceCtrl.text) ?? 0;
    final sell = double.tryParse(_sellPriceCtrl.text) ?? 0;
    if (name.isEmpty || qty <= 0 || buy <= 0) return;
    setState(() {
      _lines.add({
        'sku': _skuCtrl.text.trim(),
        'productName': name,
        'category': _categoryCtrl.text.trim().isEmpty ? 'عام' : _categoryCtrl.text.trim(),
        'qty': qty,
        'buyPrice': buy,
        'sellPrice': sell,
      });
      _nameCtrl.clear();
      _skuCtrl.clear();
      _qtyCtrl.text = '1';
      _buyPriceCtrl.text = '0';
      _sellPriceCtrl.text = '0';
    });
  }

  double get _total => _lines.fold(
        0.0,
        (s, l) => s + (l['qty'] as int) * (l['buyPrice'] as double),
      );

  Future<void> _saveInvoice() async {
    if (_lines.isEmpty || _selectedCashAccountId == null) return;
    final exp = await DatabaseService.instance.getAccountByType('expense');
    if (exp?.id == null) return;

    setState(() => _saving = true);
    try {
      final purNum = 'PUR-${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}';
      await DatabaseService.instance.recordPurchaseInvoice(
        invoiceNumber: purNum,
        supplierAccountId: _selectedSupplierId,
        cashAccountId: _selectedCashAccountId!,
        expenseAccountId: exp!.id!,
        paymentMode: _paymentMode,
        discount: 0,
        paidAmount: double.tryParse(_paidCtrl.text) ?? 0.0,
        items: _lines,
      );
      if (!mounted) return;
      setState(() {
        _lines.clear();
        _paidCtrl.text = '0';
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ فاتورة الشراء $purNum وتحديث المخزون والحسابات')),
      );
    } catch (e) {
      setState(() => _saving = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فواتير المشتريات وتوريد المخزون')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'اسم الصنف (مثال: شاشة iPhone 13 / سماعة بلوتوث)')),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: _categoryCtrl, decoration: const InputDecoration(labelText: 'القسم'))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: _skuCtrl, decoration: const InputDecoration(labelText: 'كود الصنف (SKU)'))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: _qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية'))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: _buyPriceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الشراء'))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: _sellPriceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر البيع'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _addLine,
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة الصنف للفاتورة'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ..._lines.asMap().entries.map((e) {
            final l = e.value;
            return Card(
              child: ListTile(
                title: Text('${l['productName']} (${l['category']})'),
                subtitle: Text('الكمية: ${l['qty']} × تكلفة: ${l['buyPrice']}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => _lines.removeAt(e.key)),
                ),
              ),
            );
          }),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          value: _selectedSupplierId,
                          decoration: const InputDecoration(labelText: 'المورد'),
                          items: [
                            const DropdownMenuItem<int?>(value: null, child: Text('مورد نقدي عام')),
                            ..._suppliers.map((s) => DropdownMenuItem<int?>(value: s.id, child: Text(s.name))),
                          ],
                          onChanged: (v) => setState(() => _selectedSupplierId = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _paymentMode,
                          decoration: const InputDecoration(labelText: 'الدفع'),
                          items: const [
                            DropdownMenuItem(value: 'cash', child: Text('نقدي / تحويل')),
                            DropdownMenuItem(value: 'credit', child: Text('آجل للمورد')),
                            DropdownMenuItem(value: 'partial', child: Text('دفعة جزئية')),
                          ],
                          onChanged: (v) => setState(() => _paymentMode = v!),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_paymentMode != 'credit')
                    DropdownButtonFormField<int>(
                      value: _selectedCashAccountId,
                      decoration: const InputDecoration(labelText: 'حساب الدفع'),
                      items: _cashAccounts.map((a) => DropdownMenuItem<int>(value: a.id!, child: Text(a.name))).toList(),
                      onChanged: (v) => setState(() => _selectedCashAccountId = v),
                    ),
                  if (_paymentMode == 'partial') ...[
                    const SizedBox(height: 8),
                    TextField(controller: _paidCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المبلغ المدفوع الآن')),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('إجمالي الفاتورة:', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text('${_total.toStringAsFixed(2)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: FilledButton(
                      onPressed: _saving ? null : _saveInvoice,
                      child: Text(_saving ? 'جاري الحفظ...' : 'اعتماد فاتورة المشتريات'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
