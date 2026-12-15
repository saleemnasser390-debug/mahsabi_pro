import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';
import '../../core/theme/app_theme.dart';

class InvoicesHistoryScreen extends StatefulWidget {
  const InvoicesHistoryScreen({super.key});

  @override
  State<InvoicesHistoryScreen> createState() => _InvoicesHistoryScreenState();
}

class _InvoicesHistoryScreenState extends State<InvoicesHistoryScreen> {
  String _filterType = 'all'; // all | sale | purchase
  String _search = '';
  bool _loading = true;

  List<Map<String, dynamic>> _invoices = [];
  Map<int, AccountModel> _accountById = {};
  StoreSettingsModel? _settings;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final invs = await DatabaseService.instance.getInvoices();
    final accs = await DatabaseService.instance.getAccounts();
    final settings = await DatabaseService.instance.getStoreSettings();
    if (!mounted) return;
    setState(() {
      _invoices = invs;
      _accountById = {for (final a in accs) if (a.id != null) a.id!: a};
      _settings = settings;
      _loading = false;
    });
  }

  String _paymentLabel(String mode) {
    switch (mode) {
      case 'credit':
        return 'آجل';
      case 'partial':
        return 'جزئي';
      default:
        return 'نقدي';
    }
  }

  String _formatDate(String iso) {
    if (iso.length >= 16) {
      return '${iso.substring(0, 10)} ${iso.substring(11, 16)}';
    }
    return iso;
  }

  Future<String> _buildReceiptText(Map<String, dynamic> inv, List<Map<String, dynamic>> items) async {
    final s = _settings ?? await DatabaseService.instance.getStoreSettings();
    final isSale = (inv['invoiceType'] as String? ?? 'sale') == 'sale';
    final partyId = inv['partyAccountId'] as int?;
    final partyName = partyId != null && _accountById[partyId] != null
        ? _accountById[partyId]!.name
        : (isSale ? 'عميل نقدي عام' : 'مورد نقدي عام');

    final subtotal = ((inv['subtotal'] as num?) ?? 0).toDouble();
    final discount = ((inv['discount'] as num?) ?? 0).toDouble();
    final total = ((inv['total'] as num?) ?? 0).toDouble();
    final paid = ((inv['paidAmount'] as num?) ?? 0).toDouble();
    final remaining = (total - paid).clamp(0.0, double.infinity);

    final buf = StringBuffer();
    buf.writeln(s.shopName);
    if (s.phone.isNotEmpty) {
      buf.writeln(s.phone2.isNotEmpty ? 'جوال: ${s.phone} / ${s.phone2}' : 'جوال: ${s.phone}');
    }
    if (s.address.isNotEmpty) buf.writeln('العنوان: ${s.address}');
    buf.writeln('--------------------------------');
    buf.writeln(isSale ? 'إشعار فاتورة مبيعات' : 'إشعار فاتورة مشتريات');
    buf.writeln('رقم الفاتورة: ${inv['invoiceNumber']}');
    buf.writeln('التاريخ: ${_formatDate(inv['createdAt'] as String? ?? '')}');
    buf.writeln(isSale ? 'العميل: $partyName' : 'المورد: $partyName');
    buf.writeln('طريقة الدفع: ${_paymentLabel(inv['paymentMode'] as String? ?? 'cash')}');
    buf.writeln('--------------------------------');
    for (final it in items) {
      final name = it['productName'] as String? ?? '';
      final qty = it['qty'] ?? 0;
      final unit = ((it['unitPrice'] as num?) ?? 0).toDouble();
      final line = ((it['lineTotal'] as num?) ?? 0).toDouble();
      buf.writeln('• $name ($qty × ${unit.toStringAsFixed(0)}) = ${line.toStringAsFixed(0)} ر.ي');
    }
    buf.writeln('--------------------------------');
    buf.writeln('المجموع الفرعي: ${subtotal.toStringAsFixed(0)} ر.ي');
    if (discount > 0) buf.writeln('الخصم: ${discount.toStringAsFixed(0)} ر.ي');
    buf.writeln('الإجمالي النهائي: ${total.toStringAsFixed(0)} ر.ي');
    buf.writeln('المدفوع: ${paid.toStringAsFixed(0)} ر.ي');
    if (remaining > 0) buf.writeln('المتبقي: ${remaining.toStringAsFixed(0)} ر.ي');
    if (s.receiptFooter.isNotEmpty) {
      buf.writeln('--------------------------------');
      buf.writeln(s.receiptFooter);
    }
    return buf.toString().trim();
  }

  Future<void> _openInvoiceDetails(Map<String, dynamic> inv) async {
    final invId = inv['id'] as int;
    final items = await DatabaseService.instance.getInvoiceItems(invId);
    if (!mounted) return;

    final isSale = (inv['invoiceType'] as String? ?? 'sale') == 'sale';
    final partyId = inv['partyAccountId'] as int?;
    final partyName = partyId != null && _accountById[partyId] != null
        ? _accountById[partyId]!.name
        : (isSale ? 'عميل نقدي عام' : 'مورد نقدي عام');
    final total = ((inv['total'] as num?) ?? 0).toDouble();
    final paid = ((inv['paidAmount'] as num?) ?? 0).toDouble();
    final remaining = (total - paid).clamp(0.0, double.infinity);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.bgDark,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${isSale ? "فاتورة مبيعات" : "فاتورة مشتريات"} • ${inv['invoiceNumber']}',
                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.panelDark,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${isSale ? "العميل" : "المورد"}: $partyName', style: const TextStyle(color: Colors.white)),
                  const SizedBox(height: 4),
                  Text(
                    'التاريخ: ${_formatDate(inv['createdAt'] as String? ?? '')} • الدفع: ${_paymentLabel(inv['paymentMode'] as String? ?? 'cash')}',
                    style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                  ),
                  const Divider(color: Colors.white12, height: 20),
                  ...items.map(
                    (it) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${it['productName']} (×${it['qty']})',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            '${((it['lineTotal'] as num?) ?? 0).toStringAsFixed(0)} ر.ي',
                            style: const TextStyle(color: AppTheme.goldPrimary, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(color: Colors.white12, height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('الإجمالي النهائي:', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text('${total.toStringAsFixed(0)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('المدفوع:', style: TextStyle(color: Colors.white70)),
                      Text('${paid.toStringAsFixed(0)} ر.ي', style: const TextStyle(color: AppTheme.salesEmerald)),
                    ],
                  ),
                  if (remaining > 0) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('المتبقي:', style: TextStyle(color: Colors.white70)),
                        Text('${remaining.toStringAsFixed(0)} ر.ي', style: const TextStyle(color: AppTheme.paymentCrimson)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.goldPrimary,
                      side: BorderSide(color: AppTheme.goldPrimary.withOpacity(0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () async {
                      final text = await _buildReceiptText(inv, items);
                      await Clipboard.setData(ClipboardData(text: text));
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ نص الإشعار للحافظة')),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('نسخ الإشعار'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: isSale ? AppTheme.salesEmerald : AppTheme.purchasesBlue,
                      foregroundColor: isSale ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () async {
                      final text = await _buildReceiptText(inv, items);
                      await Share.share(text);
                    },
                    icon: const Icon(Icons.share, size: 18),
                    label: const Text('مشاركة الإشعار', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
            if ((inv['invoiceType'] as String? ?? '') == 'sale' ||
                (inv['invoiceType'] as String? ?? '') == 'purchase') ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.paymentCrimson,
                    side: BorderSide(color: AppTheme.paymentCrimson.withOpacity(0.6)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        backgroundColor: AppTheme.cardDark,
                        title: const Text('تأكيد مرتجع الفاتورة'),
                        content: Text('هل تريد تسجيل مرتجع للفاتورة ${inv['invoiceNumber']} وتحديث المخزون والقيود؟'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('إلغاء')),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: AppTheme.paymentCrimson),
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: const Text('تأكيد المرتجع'),
                          ),
                        ],
                      ),
                    );
                    if (confirm != true) return;
                    try {
                      await DatabaseService.instance.returnInvoice(invoiceId: invId);
                      if (!mounted) return;
                      Navigator.pop(context);
                      await _load();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم تسجيل المرتجع وتحديث المخزون والحسابات')),
                      );
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
                      );
                    }
                  },
                  icon: const Icon(Icons.assignment_return, size: 18),
                  label: const Text('مرتجع فاتورة'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _invoices.where((inv) {
      final type = inv['invoiceType'] as String? ?? 'sale';
      if (_filterType != 'all' && type != _filterType) return false;
      final q = _search.trim().toLowerCase();
      if (q.isEmpty) return true;
      final numStr = (inv['invoiceNumber'] as String? ?? '').toLowerCase();
      final partyId = inv['partyAccountId'] as int?;
      final partyName = (partyId != null ? _accountById[partyId]?.name ?? '' : '').toLowerCase();
      return numStr.contains(q) || partyName.contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long, color: AppTheme.goldPrimary, size: 20),
            SizedBox(width: 8),
            Text('سجل الفواتير والإشعارات'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.goldPrimary))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Row(
                    children: [
                      _FilterChipButton(
                        label: 'الكل (${_invoices.length})',
                        selected: _filterType == 'all',
                        onTap: () => setState(() => _filterType = 'all'),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipButton(
                        label: 'مبيعات',
                        selected: _filterType == 'sale',
                        onTap: () => setState(() => _filterType = 'sale'),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipButton(
                        label: 'مشتريات',
                        selected: _filterType == 'purchase',
                        onTap: () => setState(() => _filterType = 'purchase'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: const InputDecoration(
                      hintText: 'بحث برقم الفاتورة أو اسم العميل / المورد...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(
                        child: Text('لا توجد فواتير مطابقة', style: TextStyle(color: Colors.white54)),
                      ),
                    )
                  else
                    ...filtered.map((inv) {
                      final isSale = (inv['invoiceType'] as String? ?? 'sale') == 'sale';
                      final accent = isSale ? AppTheme.salesEmerald : const Color(0xFF93C5FD);
                      final partyId = inv['partyAccountId'] as int?;
                      final partyName = partyId != null && _accountById[partyId] != null
                          ? _accountById[partyId]!.name
                          : (isSale ? 'عميل نقدي عام' : 'مورد نقدي عام');
                      final total = ((inv['total'] as num?) ?? 0).toDouble();

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          onTap: () => _openInvoiceDetails(inv),
                          leading: CircleAvatar(
                            backgroundColor: accent.withOpacity(0.16),
                            child: Icon(
                              isSale ? Icons.point_of_sale : Icons.shopping_bag,
                              color: accent,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            '${inv['invoiceNumber']} • $partyName',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${_formatDate(inv['createdAt'] as String? ?? '')} • ${_paymentLabel(inv['paymentMode'] as String? ?? 'cash')}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${total.toStringAsFixed(0)} ر.ي',
                                style: TextStyle(color: accent, fontWeight: FontWeight.w900, fontSize: 15),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_left, color: Colors.white54),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipButton({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: selected ? AppTheme.goldPrimary : AppTheme.cardDark,
            border: Border.all(color: selected ? Colors.transparent : Colors.white12),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? Colors.black : Colors.white70,
              fontWeight: FontWeight.w800,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    );
  }
}
