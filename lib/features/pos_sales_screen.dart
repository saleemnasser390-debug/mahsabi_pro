import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';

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
  String _paymentMode = 'cash'; // cash, credit, partial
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
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('وصلت للحد الأقصى للكمية المتوفرة')),
          );
        }
      } else {
        _cart.add({
          'productId': p.id,
          'productName': p.name,
          'qty': 1,
          'unitPrice': p.sellPrice,
          'maxStock': p.stock,
        });
      }
    });
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف صنفاً واحداً على الأقل إلى السلة')),
      );
      return;
    }
    if (_selectedCashAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر صندوق أو بنك الاستلام')),
      );
      return;
    }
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ الفاتورة $invNum وترحيل القيود والمخزون بنجاح')),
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
      appBar: AppBar(title: const Text('نقطة بيع الجوالات والإكسسوارات')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: 'بحث بالاسم، كود الصنف، أو الباركود...',
                prefixIcon: const Icon(Icons.qr_code_scanner),
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: filtered.isEmpty
                ? const Center(child: Text('لا توجد أصناف في المخزون. أضف أصنافاً من شاشة المشتريات.'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final p = filtered[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('${p.category} • متوفر: ${p.stock}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('${p.sellPrice.toStringAsFixed(0)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w800)),
                              const SizedBox(width: 8),
                              FilledButton.tonal(
                                onPressed: () => _addToCart(p),
                                child: const Text('إضافة'),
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
            child: Card(
              margin: const EdgeInsets.all(12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('السلة (${_cart.length} أصناف)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        Text('الإجمالي: ${_total.toStringAsFixed(2)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                      ],
                    ),
                    const SizedBox(height: 8),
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
                                Text('${((it['qty'] as int) * (it['unitPrice'] as double)).toStringAsFixed(0)}'),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 20),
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
                            decoration: const InputDecoration(labelText: 'طريقة الدفع', isDense: true),
                            items: const [
                              DropdownMenuItem(value: 'cash', child: Text('نقدي / تحويل')),
                              DropdownMenuItem(value: 'credit', child: Text('آجل (ذمم)')),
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
                              decoration: const InputDecoration(labelText: 'المدفوع الآن', isDense: true),
                            ),
                          ),
                        if (_paymentMode == 'partial') const SizedBox(width: 8),
                        SizedBox(
                          width: 95,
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
                        onPressed: _saving ? null : _checkout,
                        icon: const Icon(Icons.check_circle),
                        label: Text(_saving ? 'جاري الترحيل...' : 'إصدار الفاتورة وترحيل القيد'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
