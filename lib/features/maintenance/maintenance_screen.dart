import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  List<Map<String, dynamic>> _tickets = [];
  static const statuses = {
    'checking': 'قيد الفحص',
    'waiting_part': 'بانتظار قطعة غيار',
    'repairing': 'قيد الصيانة',
    'done': 'جاهز للتسليم',
    'delivered': 'تم التسليم',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await DatabaseService.instance.getRepairs();
    if (!mounted) return;
    setState(() => _tickets = rows);
  }

  Future<void> _newTicketDialog() async {
    final custCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final devCtrl = TextEditingController();
    final issueCtrl = TextEditingController();
    final partsCtrl = TextEditingController(text: '0');
    final laborCtrl = TextEditingController(text: '0');
    final depCtrl = TextEditingController(text: '0');

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('استلام جهاز للصيانة'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: custCtrl,
                decoration: const InputDecoration(labelText: 'اسم العميل'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'رقم الجوال'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: devCtrl,
                decoration: const InputDecoration(labelText: 'نوع وموديل الجهاز'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: issueCtrl,
                decoration: const InputDecoration(labelText: 'العطل المطلوب إصلاحه'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: partsCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'تكلفة القطع'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: laborCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'أجور اليد'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: depCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'عربون مستلم في اليومية'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              if (custCtrl.text.trim().isEmpty || devCtrl.text.trim().isEmpty) {
                return;
              }
              final code =
                  'REP-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
              await DatabaseService.instance.createRepairTicket(
                ticketCode: code,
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
            child: const Text('حفظ التذكرة'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مركز صيانة الجوالات')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newTicketDialog,
        icon: const Icon(Icons.build),
        label: const Text('استلام جهاز'),
      ),
      body: _tickets.isEmpty
          ? const Center(child: Text('لا توجد تذاكر صيانة حالياً'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _tickets.length,
              itemBuilder: (context, i) {
                final t = _tickets[i];
                final totalEst = ((t['partsCost'] as num?) ?? 0).toDouble() +
                    ((t['laborCost'] as num?) ?? 0).toDouble();
                final deposit = ((t['paidDeposit'] as num?) ?? 0).toDouble();
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text('${t['ticketCode']} • ${t['deviceInfo']}'),
                    subtitle: Text(
                      '${t['customerName']} — ${t['issue']}\nتقديري: ${totalEst.toStringAsFixed(0)} | عربون: ${deposit.toStringAsFixed(0)}',
                    ),
                    isThreeLine: true,
                    trailing: DropdownButton<String>(
                      value: statuses.containsKey(t['status'])
                          ? t['status'] as String
                          : 'checking',
                      items: statuses.entries
                          .map(
                            (e) => DropdownMenuItem<String>(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: (v) async {
                        if (v == null) return;
                        await DatabaseService.instance
                            .updateRepairStatus(t['id'] as int, v);
                        await _load();
                      },
                    ),
                  ),
                );
              },
            ),
    );
  }
}
