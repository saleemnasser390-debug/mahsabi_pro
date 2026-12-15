import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';
import '../../core/theme/app_theme.dart';

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  List<Map<String, dynamic>> _tickets = [];
  StoreSettingsModel? _settings;
  String _kindFilter = 'all'; // all | hardware | software

  static const statuses = {
    'checking': 'قيد الفحص',
    'waiting_part': 'بانتظار قطعة غيار',
    'repairing': 'قيد الصيانة',
    'done': 'جاهز للتسليم',
    'delivered': 'تم التسليم',
  };

  static const serviceKinds = {
    'hardware': 'صيانة هاردوير',
    'software': 'برمجة وسوفتوير',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await DatabaseService.instance.getRepairs();
    final st = await DatabaseService.instance.getStoreSettings();
    if (!mounted) return;
    setState(() {
      _tickets = rows;
      _settings = st;
    });
  }

  String _formatDate(String iso) {
    if (iso.length >= 16) {
      return '${iso.substring(0, 10)} ${iso.substring(11, 16)}';
    }
    return iso;
  }

  Future<String> _buildTicketReceiptText(Map<String, dynamic> t) async {
    final s = _settings ?? await DatabaseService.instance.getStoreSettings();
    final parts = ((t['partsCost'] as num?) ?? 0).toDouble();
    final labor = ((t['laborCost'] as num?) ?? 0).toDouble();
    final discount = ((t['discount'] as num?) ?? 0).toDouble();
    final netTotal = (parts + labor - discount).clamp(0.0, double.infinity);
    final deposit = ((t['paidDeposit'] as num?) ?? 0).toDouble();
    final remaining = (netTotal - deposit).clamp(0.0, double.infinity);
    final stKey = t['status'] as String? ?? 'checking';
    final statusLabel = statuses[stKey] ?? stKey;
    final kindKey = t['serviceKind'] as String? ?? 'hardware';
    final kindLabel = serviceKinds[kindKey] ?? kindKey;

    final buf = StringBuffer();
    buf.writeln(s.shopName);
    if (s.phone.isNotEmpty) {
      buf.writeln(s.phone2.isNotEmpty ? 'جوال: ${s.phone} / ${s.phone2}' : 'جوال: ${s.phone}');
    }
    if (s.address.isNotEmpty) buf.writeln('العنوان: ${s.address}');
    buf.writeln('--------------------------------');
    buf.writeln('إشعار تذكرة $kindLabel');
    buf.writeln('رقم التذكرة: ${t['ticketCode']}');
    buf.writeln('التاريخ: ${_formatDate(t['createdAt'] as String? ?? '')}');
    buf.writeln('العميل: ${t['customerName'] ?? ''}');
    if ((t['customerPhone'] as String? ?? '').isNotEmpty) {
      buf.writeln('هاتف العميل: ${t['customerPhone']}');
    }
    buf.writeln('الجهاز: ${t['deviceInfo'] ?? ''}');
    buf.writeln('العطل / المطلوب: ${t['issue'] ?? ''}');
    if ((t['diagnosis'] as String? ?? '').isNotEmpty) {
      buf.writeln('التشخيص: ${t['diagnosis']}');
    }
    if ((t['technicianName'] as String? ?? '').isNotEmpty) {
      buf.writeln('الفني: ${t['technicianName']}');
    }
    buf.writeln('الحالة: $statusLabel');
    buf.writeln('--------------------------------');
    buf.writeln('التكلفة التقديرية / الصافية: ${netTotal.toStringAsFixed(0)} ر.ي');
    buf.writeln('العربون / المدفوع: ${deposit.toStringAsFixed(0)} ر.ي');
    buf.writeln('المتبقي: ${remaining.toStringAsFixed(0)} ر.ي');
    if (s.receiptFooter.isNotEmpty) {
      buf.writeln('--------------------------------');
      buf.writeln(s.receiptFooter);
    }
    return buf.toString().trim();
  }

  Future<void> _openEditTicketDialog(Map<String, dynamic> t) async {
    String selectedStatus = statuses.containsKey(t['status']) ? t['status'] as String : 'checking';
    final techCtrl = TextEditingController(text: (t['technicianName'] as String?) ?? '');
    final diagCtrl = TextEditingController(text: (t['diagnosis'] as String?) ?? '');
    final partsCtrl = TextEditingController(text: (((t['partsCost'] as num?) ?? 0).toDouble()).toStringAsFixed(0));
    final laborCtrl = TextEditingController(text: (((t['laborCost'] as num?) ?? 0).toDouble()).toStringAsFixed(0));
    final discCtrl = TextEditingController(text: (((t['discount'] as num?) ?? 0).toDouble()).toStringAsFixed(0));
    bool collectRemaining = (t['status'] as String? ?? '') != 'delivered';

    final deposit = ((t['paidDeposit'] as num?) ?? 0).toDouble();

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setD) {
          final pVal = double.tryParse(partsCtrl.text) ?? 0.0;
          final lVal = double.tryParse(laborCtrl.text) ?? 0.0;
          final dVal = double.tryParse(discCtrl.text) ?? 0.0;
          final netVal = (pVal + lVal - dVal).clamp(0.0, double.infinity);
          final remVal = (netVal - deposit).clamp(0.0, double.infinity);

          return AlertDialog(
            backgroundColor: AppTheme.cardDark,
            title: Text('تحديث تذكرة ${t['ticketCode']}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    value: selectedStatus,
                    items: statuses.entries
                        .map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value)))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setD(() => selectedStatus = v);
                    },
                    decoration: const InputDecoration(labelText: 'حالة التذكرة'),
                  ),
                  const SizedBox(height: 8),
                  TextField(controller: techCtrl, decoration: const InputDecoration(labelText: 'اسم الفني')),
                  const SizedBox(height: 8),
                  TextField(controller: diagCtrl, decoration: const InputDecoration(labelText: 'التشخيص / ملاحظات العمل')),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: partsCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setD(() {}),
                          decoration: const InputDecoration(labelText: 'تكلفة القطع'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: laborCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setD(() {}),
                          decoration: const InputDecoration(labelText: 'أجور اليد'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: discCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setD(() {}),
                    decoration: const InputDecoration(labelText: 'خصم'),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'الصافي: ${netVal.toStringAsFixed(0)} | عربون: ${deposit.toStringAsFixed(0)} | متبقي: ${remVal.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 12.5, color: AppTheme.goldPrimary, fontWeight: FontWeight.bold),
                  ),
                  if (selectedStatus == 'delivered' && (t['status'] as String? ?? '') != 'delivered' && remVal > 0)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('تحصيل المتبقي (${remVal.toStringAsFixed(0)} ر.ي) في صندوق اليومية عند التسليم',
                          style: const TextStyle(fontSize: 12.5)),
                      value: collectRemaining,
                      onChanged: (v) => setD(() => collectRemaining = v ?? false),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.maintenanceAmber, foregroundColor: Colors.black),
                onPressed: () async {
                  await DatabaseService.instance.updateRepairDetails(
                    id: t['id'] as int,
                    status: selectedStatus,
                    technicianName: techCtrl.text.trim(),
                    partsCost: double.tryParse(partsCtrl.text) ?? 0.0,
                    laborCost: double.tryParse(laborCtrl.text) ?? 0.0,
                    discount: double.tryParse(discCtrl.text) ?? 0.0,
                    diagnosis: diagCtrl.text.trim(),
                    collectRemainingOnDelivery: collectRemaining,
                  );
                  if (!mounted) return;
                  Navigator.pop(context);
                  await _load();
                },
                child: const Text('حفظ التحديث', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openTicketReceiptSheet(Map<String, dynamic> t) async {
    final parts = ((t['partsCost'] as num?) ?? 0).toDouble();
    final labor = ((t['laborCost'] as num?) ?? 0).toDouble();
    final discount = ((t['discount'] as num?) ?? 0).toDouble();
    final netTotal = (parts + labor - discount).clamp(0.0, double.infinity);
    final deposit = ((t['paidDeposit'] as num?) ?? 0).toDouble();
    final remaining = (netTotal - deposit).clamp(0.0, double.infinity);
    final stKey = t['status'] as String? ?? 'checking';
    final kindKey = t['serviceKind'] as String? ?? 'hardware';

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
                  '${serviceKinds[kindKey] ?? "صيانة"} • ${t['ticketCode']}',
                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit, color: AppTheme.maintenanceAmber),
                      tooltip: 'تعديل وتحصيل المتبقي',
                      onPressed: () {
                        Navigator.pop(context);
                        _openEditTicketDialog(t);
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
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
                  Text('العميل: ${t['customerName']} (${t['customerPhone'] ?? ''})',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text('الجهاز: ${t['deviceInfo']} • الحالة: ${statuses[stKey] ?? stKey}',
                      style: const TextStyle(color: AppTheme.maintenanceAmber, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text('التاريخ: ${_formatDate(t['createdAt'] as String? ?? '')}',
                      style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  const Divider(color: Colors.white12, height: 18),
                  Text('العطل / المطلوب: ${t['issue']}', style: const TextStyle(color: Colors.white)),
                  if ((t['diagnosis'] as String? ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('التشخيص: ${t['diagnosis']}', style: const TextStyle(color: Colors.white70)),
                  ],
                  if ((t['technicianName'] as String? ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('الفني: ${t['technicianName']}', style: const TextStyle(color: Colors.white70)),
                  ],
                  const Divider(color: Colors.white12, height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('الإجمالي الصافي:', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text('${netTotal.toStringAsFixed(0)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('العربون / المدفوع:', style: TextStyle(color: Colors.white70)),
                      Text('${deposit.toStringAsFixed(0)} ر.ي', style: const TextStyle(color: AppTheme.salesEmerald)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('المتبقي:', style: TextStyle(color: Colors.white70)),
                      Text('${remaining.toStringAsFixed(0)} ر.ي', style: const TextStyle(color: AppTheme.paymentCrimson)),
                    ],
                  ),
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
                      final text = await _buildTicketReceiptText(t);
                      await Clipboard.setData(ClipboardData(text: text));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ إشعار التذكرة للحافظة')),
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
                      backgroundColor: AppTheme.maintenanceAmber,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () async {
                      final text = await _buildTicketReceiptText(t);
                      await Share.share(text);
                    },
                    icon: const Icon(Icons.share, size: 18),
                    label: const Text('مشاركة الإشعار', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _newTicketDialog() async {
    String kind = 'hardware';
    final custCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final devCtrl = TextEditingController();
    final issueCtrl = TextEditingController();
    final partsCtrl = TextEditingController(text: '0');
    final laborCtrl = TextEditingController(text: '0');
    final depCtrl = TextEditingController(text: '0');

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: const Text('استلام جهاز للصيانة أو البرمجة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: kind,
                  items: serviceKinds.entries
                      .map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setD(() => kind = v);
                  },
                  decoration: const InputDecoration(labelText: 'نوع الخدمة'),
                ),
                const SizedBox(height: 8),
                TextField(controller: custCtrl, decoration: const InputDecoration(labelText: 'اسم العميل')),
                const SizedBox(height: 8),
                TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الجوال')),
                const SizedBox(height: 8),
                TextField(controller: devCtrl, decoration: const InputDecoration(labelText: 'نوع وموديل الجهاز')),
                const SizedBox(height: 8),
                TextField(controller: issueCtrl, decoration: const InputDecoration(labelText: 'العطل أو البرمجة المطلوبة')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: partsCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تكلفة القطع'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: laborCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'أجور اليد'))),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(controller: depCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عربون مستلم في اليومية')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.maintenanceAmber, foregroundColor: Colors.black),
              onPressed: () async {
                if (custCtrl.text.trim().isEmpty || devCtrl.text.trim().isEmpty) return;
                final code = DatabaseService.generateUniqueCode(kind == 'software' ? 'SW' : 'REP');
                await DatabaseService.instance.createRepairTicket(
                  ticketCode: code,
                  serviceKind: kind,
                  customerName: custCtrl.text.trim(),
                  customerPhone: phoneCtrl.text.trim(),
                  deviceInfo: devCtrl.text.trim(),
                  issue: issueCtrl.text.trim(),
                  partsCost: double.tryParse(partsCtrl.text) ?? 0.0,
                  laborCost: double.tryParse(laborCtrl.text) ?? 0.0,
                  paidDeposit: double.tryParse(depCtrl.text) ?? 0.0,
                );
                if (!mounted) return;
                Navigator.pop(context);
                await _load();
              },
              child: const Text('حفظ التذكرة', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleTickets = _tickets.where((t) {
      if (_kindFilter == 'all') return true;
      return (t['serviceKind'] as String? ?? 'hardware') == _kindFilter;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF78350F),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.build_circle, color: AppTheme.maintenanceAmber, size: 20),
            SizedBox(width: 8),
            Text('مركز صيانة وبرمجة الجوالات'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.maintenanceAmber,
        foregroundColor: Colors.black,
        onPressed: _newTicketDialog,
        icon: const Icon(Icons.build),
        label: const Text('استلام جهاز', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: Text('الكل (${_tickets.length})'),
                    selected: _kindFilter == 'all',
                    onSelected: (_) => setState(() => _kindFilter = 'all'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('هاردوير'),
                    selected: _kindFilter == 'hardware',
                    onSelected: (_) => setState(() => _kindFilter = 'hardware'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('برمجة'),
                    selected: _kindFilter == 'software',
                    onSelected: (_) => setState(() => _kindFilter = 'software'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: visibleTickets.isEmpty
                ? const Center(child: Text('لا توجد تذاكر صيانة أو برمجة حالياً'))
                : ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: visibleTickets.length,
                    itemBuilder: (context, i) {
                      final t = visibleTickets[i];
                      final kindKey = t['serviceKind'] as String? ?? 'hardware';
                      final totalEst = ((t['partsCost'] as num?) ?? 0).toDouble() +
                          ((t['laborCost'] as num?) ?? 0).toDouble();
                      final deposit = ((t['paidDeposit'] as num?) ?? 0).toDouble();
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          onTap: () => _openTicketReceiptSheet(t),
                          title: Text(
                            '${t['ticketCode']} • ${t['deviceInfo']} (${serviceKinds[kindKey] ?? "صيانة"})',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${t['customerName']} — ${t['issue']}
تقديري: ${totalEst.toStringAsFixed(0)} | عربون: ${deposit.toStringAsFixed(0)}',
                          ),
                          isThreeLine: true,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              DropdownButton<String>(
                                value: statuses.containsKey(t['status']) ? t['status'] as String : 'checking',
                                items: statuses.entries
                                    .map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value)))
                                    .toList(),
                                onChanged: (v) async {
                                  if (v == null) return;
                                  if (v == 'delivered') {
                                    await _openEditTicketDialog({...t, 'status': 'delivered'});
                                    return;
                                  }
                                  await DatabaseService.instance.updateRepairStatus(t['id'] as int, v);
                                  await _load();
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_note, color: AppTheme.maintenanceAmber, size: 22),
                                tooltip: 'تعديل وتحصيل المتبقي',
                                onPressed: () => _openEditTicketDialog(t),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
