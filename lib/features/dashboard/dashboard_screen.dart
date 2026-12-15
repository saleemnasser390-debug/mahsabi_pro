import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../main.dart';
import '../../core/models/accounting_models.dart';
import '../../core/services/export_service.dart';
import '../../core/theme/app_theme.dart';
import '../pos_sales/pos_sales_screen.dart';
import '../purchases/purchases_screen.dart';
import '../accounts/accounts_screen.dart';
import '../maintenance/maintenance_screen.dart';
import '../inventory/inventory_screen.dart';
import '../invoices/invoices_history_screen.dart';
import '../settings/settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<AccountModel> _accounts = [];
  List<ProductModel> _products = [];
  StoreSettingsModel? _settings;
  int _openTickets = 0;
  double _todaySales = 0;
  double _todayPurchases = 0;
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
    final invs = await DatabaseService.instance.getInvoices();
    final st = await DatabaseService.instance.getStoreSettings();
    final todayPrefix = DateTime.now().toIso8601String().substring(0, 10);
    double salesSum = 0;
    double purchSum = 0;
    for (final inv in invs) {
      final dt = (inv['createdAt'] as String? ?? '');
      if (dt.startsWith(todayPrefix)) {
        final tot = ((inv['total'] as num?) ?? 0).toDouble();
        if ((inv['invoiceType'] as String? ?? '') == 'sale') {
          salesSum += tot;
        } else if ((inv['invoiceType'] as String? ?? '') == 'purchase') {
          purchSum += tot;
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _accounts = accs;
      _products = prods;
      _settings = st;
      _openTickets = reps.where((r) => r['status'] != 'delivered').length;
      _todaySales = salesSum;
      _todayPurchases = purchSum;
      _loading = false;
    });
  }

  double get _dailyCash =>
      _accounts.where((a) => a.type == 'daily_cash').fold(0.0, (s, a) => s + a.currentBalance);

  double get _receivables =>
      _accounts.where((a) => a.type == 'customer' && a.currentBalance > 0).fold(0.0, (s, a) => s + a.currentBalance);

  double get _payables =>
      _accounts.where((a) => a.type == 'supplier' && a.currentBalance < 0).fold(0.0, (s, a) => s + a.currentBalance.abs());

  bool _canAccess(List<String> roles) {
    final loginRequired = _settings?.requireLogin ?? false;
    return DatabaseService.hasAnyRole(roles, enforceWhenNoUser: loginRequired);
  }

  void _showDenied(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openGuarded(Widget page, List<String> allowedRoles, String label) async {
    if (!_canAccess(allowedRoles)) {
      _showDenied('صلاحيتك الحالية لا تسمح بالدخول إلى: $label');
      return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    await _refresh();
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final titleText = (_settings?.shopName.isNotEmpty ?? false)
        ? _settings!.shopName
        : 'محاسبي برو • الجوالات والصيانة';

    return Scaffold(
      appBar: AppBar(
        title: Text(titleText),
        actions: [
          if ((_settings?.requireLogin ?? false) || DatabaseService.currentUser != null)
            IconButton(
              icon: const Icon(Icons.logout, color: AppTheme.paymentCrimson),
              tooltip: 'تسجيل الخروج',
              onPressed: () async {
                DatabaseService.logout();
                if (!context.mounted) return;
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const MahsabiProApp()),
                  (route) => false,
                );
              },
            ),
          IconButton(
            icon: const Icon(Icons.settings, color: AppTheme.goldPrimary),
            tooltip: 'الإعدادات والمستخدمون',
            onPressed: () => _openGuarded(const SettingsScreen(), ['admin'], 'الإعدادات والمستخدمون'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.goldPrimary))
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1F1C14), Color(0xFF141417)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      border: Border.all(color: AppTheme.goldPrimary.withOpacity(0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('رصيد صندوق اليومية الفعلي', style: TextStyle(color: Colors.white70, fontSize: 13)),
                        const SizedBox(height: 6),
                        Text(
                          '${_dailyCash.toStringAsFixed(0)} ر.ي',
                          style: const TextStyle(color: AppTheme.goldPrimary, fontSize: 30, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _KpiTile(
                                label: 'مدين (لك عند العملاء)',
                                value: _receivables.toStringAsFixed(0),
                                color: AppTheme.salesEmerald,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _KpiTile(
                                label: 'دائن (عليك للموردين)',
                                value: _payables.toStringAsFixed(0),
                                color: AppTheme.paymentCrimson,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _KpiTile(
                                label: 'أجهزة الصيانة',
                                value: '$_openTickets',
                                color: AppTheme.maintenanceAmber,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _KpiTile(
                                label: 'مبيعات اليوم',
                                value: _todaySales.toStringAsFixed(0),
                                color: AppTheme.salesEmerald,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _KpiTile(
                                label: 'مشتريات اليوم',
                                value: _todayPurchases.toStringAsFixed(0),
                                color: const Color(0xFF93C5FD),
                              ),
                            ),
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
                    childAspectRatio: 1.22,
                    children: [
                      _SectionCard(
                        title: 'نقطة البيع',
                        subtitle: 'فواتير بيع • دخل للمحل',
                        icon: Icons.point_of_sale,
                        accent: AppTheme.salesEmerald,
                        onTap: () => _openGuarded(const PosSalesScreen(), ['admin', 'cashier'], 'نقطة البيع'),
                      ),
                      _SectionCard(
                        title: 'المشتريات',
                        subtitle: 'فواتير شراء ومرتجعات',
                        icon: Icons.shopping_bag,
                        accent: AppTheme.purchasesBlue,
                        onTap: () => _openGuarded(const PurchasesScreen(), ['admin', 'cashier'], 'المشتريات'),
                      ),
                      _SectionCard(
                        title: 'المخزون والجرد',
                        subtitle: 'أصناف وتسوية (${_products.length})',
                        icon: Icons.inventory_2,
                        accent: AppTheme.inventoryViolet,
                        onTap: () => _openGuarded(const InventoryScreen(), ['admin', 'cashier', 'technician'], 'المخزون والجرد'),
                      ),
                      _SectionCard(
                        title: 'الصيانة والبرمجة',
                        subtitle: 'تذاكر الزبائن والتسليم',
                        icon: Icons.build_circle,
                        accent: AppTheme.maintenanceAmber,
                        onTap: () => _openGuarded(const MaintenanceScreen(), ['admin', 'technician', 'cashier'], 'الصيانة والبرمجة'),
                      ),
                      _SectionCard(
                        title: 'الحسابات والذمم',
                        subtitle: 'صناديق • سندات • ترحيل',
                        icon: Icons.account_balance,
                        accent: AppTheme.goldPrimary,
                        onTap: () => _openGuarded(const AccountsScreen(), ['admin', 'cashier'], 'الحسابات والذمم'),
                      ),
                      _SectionCard(
                        title: 'الإعدادات والمستخدمون',
                        subtitle: 'بيانات المحل وكلمات المرور',
                        icon: Icons.settings,
                        accent: const Color(0xFF38BDF8),
                        onTap: () => _openGuarded(const SettingsScreen(), ['admin'], 'الإعدادات والمستخدمون'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () => _open(const InvoicesHistoryScreen()),
                      icon: const Icon(Icons.receipt_long, size: 18, color: AppTheme.goldPrimary),
                      label: const Text('سجل الفواتير ومشاركة الإشعارات'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () {
                            if (!_canAccess(['admin', 'cashier'])) {
                              _showDenied('صلاحيتك الحالية لا تسمح بتصدير تقارير الحسابات');
                              return;
                            }
                            ExportService.exportAccountsCsv();
                          },
                          icon: const Icon(Icons.table_chart, size: 18),
                          label: const Text('تصدير CSV'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.goldPrimary,
                            side: BorderSide(color: AppTheme.goldPrimary.withOpacity(0.5)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () {
                            if (!_canAccess(['admin'])) {
                              _showDenied('تصدير النسخة الاحتياطية متاح للمدير فقط');
                              return;
                            }
                            ExportService.exportFullJsonBackup();
                          },
                          icon: const Icon(Icons.backup, size: 18),
                          label: const Text('نسخة احتياطية JSON'),
                        ),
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
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withOpacity(0.45), width: 1.2),
          gradient: LinearGradient(
            colors: [accent.withOpacity(0.16), AppTheme.cardDark],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 26, color: accent),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: Colors.white)),
                const SizedBox(height: 3),
                Text(subtitle, style: TextStyle(fontSize: 11.5, color: accent.withOpacity(0.95))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
