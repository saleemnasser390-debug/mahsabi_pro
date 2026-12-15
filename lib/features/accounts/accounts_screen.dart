import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  List<AccountModel> _accounts = [];
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await DatabaseService.instance.getAccounts();
    setState(() => _accounts = list);
  }

  List<AccountModel> get _filtered =>
      _filter == 'all' ? _accounts : _accounts.where((a) => a.type == _filter).toList();

  Future<void> _showAddAccountDialog() async {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    final openCtrl = TextEditingController(text: '0');
    String type = 'customer';
    bool isDebit = true;

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          title: const Text('إضافة حساب جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم الحساب (عميل / مورد / بنك)')),
                const SizedBox(height: 8),
                TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'رمز الحساب (اختياري)')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'نوع الحساب'),
                  items: const [
                    DropdownMenuItem(value: 'customer', child: Text('عميل (مدين لك)')),
                    DropdownMenuItem(value: 'supplier', child: Text('مورد (دائن لك)')),
                    DropdownMenuItem(value: 'bank', child: Text('حساب بنكي / محفظة')),
                    DropdownMenuItem(value: 'main_cash', child: Text('صندوق رئيسي')),
                  ],
                  onChanged: (v) => setD(() {
                    type = v!;
                    if (type == 'supplier') isDebit = false;
                    if (type == 'customer' || type == 'bank' || type == 'main_cash') isDebit = true;
                  }),
                ),
                const SizedBox(height: 8),
                TextField(controller: openCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الرصيد الافتتاحي')),
                Row(
                  children: [
                    Expanded(
                      child: RadioListTile<bool>(
                        title: const Text('مدين (له)'),
                        value: true,
                        groupValue: isDebit,
                        onChanged: (v) => setD(() => isDebit = v!),
                      ),
                    ),
                    Expanded(
                      child: RadioListTile<bool>(
                        title: const Text('دائن (عليه)'),
                        value: false,
                        groupValue: isDebit,
                        onChanged: (v) => setD(() => isDebit = v!),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await DatabaseService.instance.createAccount(
                  name: nameCtrl.text.trim(),
                  code: codeCtrl.text.trim(),
                  type: type,
                  openingBalance: double.tryParse(openCtrl.text) ?? 0.0,
                  openingIsDebit: isDebit,
                );
                if (!mounted) return;
                Navigator.pop(context);
                await _load();
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showVoucherDialog(AccountModel party, {required bool isReceipt}) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final cashAccounts = _accounts.where((a) => a.type == 'daily_cash' || a.type == 'main_cash' || a.type == 'bank').toList();
    if (cashAccounts.isEmpty || party.id == null) return;
    int selectedCashId = cashAccounts.first.id!;

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          title: Text(isReceipt ? 'سند قبض من: ${party.name}' : 'سند صرف إلى: ${party.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                value: selectedCashId,
                decoration: const InputDecoration(labelText: 'الصندوق / البنك'),
                items: cashAccounts.map((c) => DropdownMenuItem(value: c.id!, child: Text(c.name))).toList(),
                onChanged: (v) => setD(() => selectedCashId = v!),
              ),
              const SizedBox(height: 8),
              TextField(controller: amountCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المبلغ')),
              const SizedBox(height: 8),
              TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'بيان السند')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () async {
                final amt = double.tryParse(amountCtrl.text) ?? 0.0;
                if (amt <= 0) return;
                final ref = '${isReceipt ? "RCV" : "PAY"}-${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}';
                // سند قبض من عميل: مدين الصندوق، دائن العميل (يقلل المديونية الموجبة)
                // سند صرف لمورد: مدين المورد (يقلل الدائنية السالبة)، دائن الصندوق
                if (isReceipt) {
                  await DatabaseService.instance.postDoubleEntry(
                    debitAccountId: selectedCashId,
                    creditAccountId: party.id!,
                    amount: amt,
                    referenceType: 'receipt',
                    referenceId: ref,
                    description: noteCtrl.text.trim().isEmpty ? 'سند قبض من ${party.name}' : noteCtrl.text.trim(),
                  );
                } else {
                  await DatabaseService.instance.postDoubleEntry(
                    debitAccountId: party.id!,
                    creditAccountId: selectedCashId,
                    amount: amt,
                    referenceType: 'payment',
                    referenceId: ref,
                    description: noteCtrl.text.trim().isEmpty ? 'سند صرف إلى ${party.name}' : noteCtrl.text.trim(),
                  );
                }
                if (!mounted) return;
                Navigator.pop(context);
                await _load();
              },
              child: const Text('اعتماد السند'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openLedger(AccountModel acc) async {
    if (acc.id == null) return;
    final entries = await DatabaseService.instance.getAccountLedger(acc.id!);
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, ctrl) => ListView.builder(
          controller: ctrl,
          padding: const EdgeInsets.all(16),
          itemCount: entries.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('كشف حساب: ${acc.name} • الرصيد: ${acc.currentBalance.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              );
            }
            final e = entries[i - 1];
            return Card(
              child: ListTile(
                title: Text(e.description),
                subtitle: Text('${e.referenceId} • ${e.createdAt.substring(0, 10)}'),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (e.debit > 0) Text('مدين: ${e.debit.toStringAsFixed(0)}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                    if (e.credit > 0) Text('دائن: ${e.credit.toStringAsFixed(0)}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الحسابات وكشوفات الذمم'),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync_alt),
            tooltip: 'ترحيل اليومية للرئيسي',
            onPressed: () async {
              final moved = await DatabaseService.instance.transferDailyToMainCash();
              if (!mounted) return;
              await _load();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(moved > 0 ? 'تم ترحيل ${moved.toStringAsFixed(2)} إلى الصندوق الرئيسي' : 'صندوق اليومية صفر')),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddAccountDialog,
        icon: const Icon(Icons.add),
        label: const Text('حساب جديد'),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                ('all', 'الكل'),
                ('customer', 'العملاء'),
                ('supplier', 'الموردون'),
                ('daily_cash', 'صندوق اليومية'),
                ('main_cash', 'الصندوق الرئيسي'),
                ('bank', 'البنوك'),
              ].map((item) {
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ChoiceChip(
                    label: Text(item.$2),
                    selected: _filter == item.$1,
                    onSelected: (_) => setState(() => _filter = item.$1),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filtered.length,
              itemBuilder: (context, i) {
                final a = _filtered[i];
                final isDebit = a.currentBalance >= 0;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    onTap: () => _openLedger(a),
                    title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(isDebit ? 'مدين (لك)' : 'دائن (عليك)'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${a.currentBalance.abs().toStringAsFixed(0)} ر.ي',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: isDebit ? Colors.teal : Colors.redAccent,
                          ),
                        ),
                        if (a.type == 'customer')
                          IconButton(
                            icon: const Icon(Icons.call_received, color: Colors.green),
                            tooltip: 'سند قبض',
                            onPressed: () => _showVoucherDialog(a, isReceipt: true),
                          ),
                        if (a.type == 'supplier')
                          IconButton(
                            icon: const Icon(Icons.call_made, color: Colors.orange),
                            tooltip: 'سند صرف',
                            onPressed: () => _showVoucherDialog(a, isReceipt: false),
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
