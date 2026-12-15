import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';
import '../../core/theme/app_theme.dart';

class PosSalesScreen extends StatefulWidget {
  const PosSalesScreen({super.key});

  @override
  State<PosSalesScreen> createState() => _PosSalesScreenState();
}

class _PosSalesScreenState extends State<PosSalesScreen> {
  List<ProductModel> _products = [];
  List<AccountModel> _customers = [];
  List<AccountModel> _cashAccounts = [];
  final List<Map<String, dynamic>> _cart = [];

  int? _selectedCustomerId;
  int? _selectedCashAccountId;
  String _paymentMode = 'cash';
  final _discountCtrl = TextEditingController(text: '0');
  final _paidCtrl = TextEditingController(text: '0');
  String _search = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prods = await DatabaseService.instance.getProducts();
    final custs = await DatabaseService.instance.getAccounts(type: 'customer');
    final daily = await DatabaseService.instance.getAccounts(type: 'daily_cash');
    final banks = await DatabaseService.instance.getAccounts(type: 'bank');
    final cashList = [...daily, ...banks];
    if (!mounted) return;
    setState(() {
      _products = prods;
      _customers = custs;
      _cashAccounts = cashList;
      if (_cashAccounts.isNotEmpty) {
        _selectedCashAccountId ??= _cashAccounts.first.id;
      }
    });
  }

  double get _subtotal => _cart.fold(
        0.0,
        (s, item) => s + (item['qty'] as int) * (item['unitPrice'] as double),
      );

  double get _discount => double.tryParse(_discountCtrl.text) ?? 0.0;
  double get _total => (_subtotal - _discount).clamp(0.0, double.infinity);

  void _addToCart(ProductModel p) {
    if (p.stock <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('الصنف "${p.name}" نفد من المخزون')),
      );
      return;
    }
    final idx = _cart.indexWhere((x) => x['productId'] == p.id);
    setState(() {
      if (idx >= 0) {
        final currentQty = _cart[idx]['qty'] as int;
        if (currentQty < p.stock) {
          _cart[idx]['qty'] = currentQty + 1;
        }
      } else {
        _cart.add({
          'productId': p.id,
          'productName': p.name,
          'qty': 1,
          'unitPrice': p.sellPrice,
        });
      }
    });
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty || _selectedCashAccountId == null) return;
    final rev = await DatabaseService.instance.getAccountByType('revenue');
    if (rev?.id == null) return;

    setState(() => _saving = true);
    try {
      final invNum = 'INV-${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}';
      await DatabaseService.instance.recordSaleInvoice(
        invoiceNumber: invNum,
        customerAccountId: _selectedCustomerId,
        cashAccountId: _selectedCashAccountId!,
        revenueAccountId: rev!.id!,
        paymentMode: _paymentMode,
        subtotal: _subtotal,
        discount: _discount,
        paidAmount: double.tryParse(_paidCtrl.text) ?? 0.0,
        items: _cart,
      );
      if (!mounted) return;
      setState(() {
        _cart.clear();
        _discountCtrl.text = '0';
        _paidCtrl.text = '0';
        _saving = false;
      });
      await _loadData();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.salesEmeraldDark,
          content: Text('تم إصدار فاتورة البيع $invNum وترحيلها بنجاح'),
        ),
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
    final filtered = _products
        .where((p) =>
            p.name.toLowerCase().contains(_search.toLowerCase()) ||
            p.sku.toLowerCase().contains(_search.toLowerCase()) ||
            p.barcode.contains(_search))
        .toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppTheme.salesEmeraldDark,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.point_of_sale, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text('فاتورة مبيعات (POS)'),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: AppTheme.salesEmerald.withOpacity(0.15),
            child: const Text(
              'قسم المبيعات • يزيد الصندوق أو رصيد العميل (مدين لك) ويخصم من المخزون',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.salesEmerald, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: 'بحث بالاسم، الكود، أو الباركود...',
                prefixIcon: const Icon(Icons.search, color: AppTheme.salesEmerald),
                filled: true,
                fillColor: AppTheme.cardDark,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: filtered.isEmpty
                ? const Center(child: Text('لا توجد أصناف متوفرة في المخزون'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final p = filtered[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('${p.category} • المتبقي: ${p.stock}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('${p.sellPrice.toStringAsFixed(0)} ر.ي',
                                  style: const TextStyle(color: AppTheme.salesEmerald, fontWeight: FontWeight.w800)),
                              const SizedBox(width: 8),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.salesEmerald,
                                  foregroundColor: Colors.black,
                                ),
                                onPressed: () => _addToCart(p),
                                child: const Text('إضافة', style: TextStyle(fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Expanded(
            flex: 6,
            child: Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.panelDark,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.salesEmerald.withOpacity(0.5)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('سلة المبيعات (${_cart.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(
                        'الإجمالي: ${_total.toStringAsFixed(0)} ر.ي',
                        style: const TextStyle(color: AppTheme.salesEmerald, fontWeight: FontWeight.w900, fontSize: 17),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _cart.length,
                      itemBuilder: (context, idx) {
                        final it = _cart[idx];
                        return ListTile(
                          dense: true,
                          title: Text('${it['productName']} (×${it['qty']})'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(((it['qty'] as int) * (it['unitPrice'] as double)).toStringAsFixed(0)),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 19, color: Colors.redAccent),
                                onPressed: () => setState(() => _cart.removeAt(idx)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _paymentMode,
                          decoration: const InputDecoration(labelText: 'الدفع', isDense: true),
                          items: const [
                            DropdownMenuItem(value: 'cash', child: Text('نقدي / تحويل')),
                            DropdownMenuItem(value: 'credit', child: Text('آجل على العميل')),
                            DropdownMenuItem(value: 'partial', child: Text('دفعة جزئية')),
                          ],
                          onChanged: (v) => setState(() => _paymentMode = v!),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          value: _selectedCustomerId,
                          decoration: const InputDecoration(labelText: 'العميل', isDense: true),
                          items: [
                            const DropdownMenuItem<int?>(value: null, child: Text('عميل نقدي عام')),
                            ..._customers.map((c) => DropdownMenuItem<int?>(value: c.id, child: Text(c.name))),
                          ],
                          onChanged: (v) => setState(() => _selectedCustomerId = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (_paymentMode != 'credit')
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: _selectedCashAccountId,
                            decoration: const InputDecoration(labelText: 'حساب الاستلام', isDense: true),
                            items: _cashAccounts
                                .map((a) => DropdownMenuItem<int>(value: a.id!, child: Text(a.name)))
                                .toList(),
                            onChanged: (v) => setState(() => _selectedCashAccountId = v),
                          ),
                        ),
                      if (_paymentMode != 'credit') const SizedBox(width: 8),
                      if (_paymentMode == 'partial')
                        Expanded(
                          child: TextField(
                            controller: _paidCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'المدفوع', isDense: true),
                          ),
                        ),
                      if (_paymentMode == 'partial') const SizedBox(width: 8),
                      SizedBox(
                        width: 85,
                        child: TextField(
                          controller: _discountCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: 'خصم', isDense: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.salesEmerald,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: _saving ? null : _checkout,
                      icon: const Icon(Icons.check_circle),
                      label: Text(
                        _saving ? 'جاري الترحيل...' : 'حفظ فاتورة البيع',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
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
