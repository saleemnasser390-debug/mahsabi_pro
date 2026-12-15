import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';
import '../../core/services/export_service.dart';
import '../pos_sales/pos_sales_screen.dart';
import '../purchases/purchases_screen.dart';
import '../accounts/accounts_screen.dart';
import '../maintenance/maintenance_screen.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDark;
  const DashboardScreen({super.key, required this.onToggleTheme, required this.isDark});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<AccountModel> _accounts = [];
  List<ProductModel> _products = [];
  int _openTickets = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final accs = await DatabaseService.instance.getAccounts();
    final prods = await DatabaseService.instance.getProducts();
    final reps = await DatabaseService.instance.getRepairs();
    setState(() {
      _accounts = accs;
      _products = prods;
      _openTickets = reps.where((r) => r['status'] != 'delivered').length;
      _loading = false;
    });
  }

  double get _dailyCash =>
      _accounts.where((a) => a.type == 'daily_cash').fold(0.0, (s, a) => s + a.currentBalance);

  double get _receivables =>
      _accounts.where((a) => a.type == 'customer' && a.currentBalance > 0).fold(0.0, (s, a) => s + a.currentBalance);

  double get _payables =>
      _accounts.where((a) => a.type == 'supplier' && a.currentBalance < 0).fold(0.0, (s, a) => s + a.currentBalance.abs());

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('محاسبي برو • الجوالات والصيانة'),
        actions: [
          IconButton(
            icon: Icon(widget.isDark ? Icons.light_mode : Icons.dark_mode),
            onPressed: widget.onToggleTheme,
          ),
          IconButton(
            icon: const Icon(Icons.backup),
            tooltip: 'نسخة احتياطية JSON',
            onPressed: () => ExportService.exportFullJsonBackup(),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0F766E), Color(0xFF115E59), Color(0xFF0D1B2A)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('رصيد صندوق اليومية الفعلي', style: TextStyle(color: Colors.white70, fontSize: 14)),
                        const SizedBox(height: 6),
                        Text(
                          '${_dailyCash.toStringAsFixed(2)} ر.ي',
                          style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(child: _KpiTile(label: 'ذمم للعملاء', value: _receivables.toStringAsFixed(0), color: const Color(0xFF5EEAD4))),
                            const SizedBox(width: 10),
                            Expanded(child: _KpiTile(label: 'مستحقات للموردين', value: _payables.toStringAsFixed(0), color: const Color(0xFFFCA5A5))),
                            const SizedBox(width: 10),
                            Expanded(child: _KpiTile(label: 'أجهزة قيد الصيانة', value: '$_openTickets', color: const Color(0xFFFCD34D))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 1.25,
                    children: [
                      _NavCard(
                        title: 'نقطة البيع',
                        subtitle: 'جوالات وإكسسوارات',
                        icon: Icons.point_of_sale,
                        onTap: () => _open(const PosSalesScreen()),
                      ),
                      _NavCard(
                        title: 'المشتريات',
                        subtitle: 'توريد المخزون (${_products.length} صنف)',
                        icon: Icons.inventory_2,
                        onTap: () => _open(const PurchasesScreen()),
                      ),
                      _NavCard(
                        title: 'الصيانة',
                        subtitle: 'تذاكر وعرابين الأجهزة',
                        icon: Icons.build_circle,
                        onTap: () => _open(const MaintenanceScreen()),
                      ),
                      _NavCard(
                        title: 'الحسابات والذمم',
                        subtitle: 'كشوفات وسندات وترحيل',
                        icon: Icons.account_balance_wallet,
                        onTap: () => _open(const AccountsScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.table_chart, size: 18),
                        label: const Text('تصدير الحسابات CSV'),
                        onPressed: () => ExportService.exportAccountsCsv(),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.backup, size: 18),
                        label: const Text('نسخة احتياطية كاملة JSON'),
                        onPressed: () => ExportService.exportFullJsonBackup(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _KpiTile({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ],
      ),
    );
  }
}

class _NavCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  const _NavCard({required this.title, required this.subtitle, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, size: 28, color: Theme.of(context).colorScheme.primary),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
