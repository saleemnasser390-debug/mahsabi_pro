import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../database/database_service.dart';

class ExportService {
  static Future<void> exportFullJsonBackup() async {
    final db = await DatabaseService.instance.database;
    final payload = {
      'app': 'mahsabi_pro',
      'version': 3,
      'exportedAt': DateTime.now().toIso8601String(),
      'store_settings': await db.query('store_settings'),
      'app_users': await db.query('app_users'),
      'accounts': await db.query('accounts'),
      'ledger_entries': await db.query('ledger_entries'),
      'products': await db.query('products'),
      'invoices': await db.query('invoices'),
      'invoice_items': await db.query('invoice_items'),
      'repairs': await db.query('repairs'),
    };
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/mahsabi_backup_${DateTime.now().millisecondsSinceEpoch}.json');
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(payload), flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'نسخة احتياطية كاملة لنظام محاسبي برو');
  }

  static Future<void> restoreJsonBackupString(String jsonContent) async {
    final decoded = jsonDecode(jsonContent);
    if (decoded is! Map) {
      throw Exception('تنسيق ملف النسخة الاحتياطية غير صالح');
    }
    await DatabaseService.instance.restoreFromBackupMap(Map<String, dynamic>.from(decoded));
  }

  static Future<void> exportAccountsCsv() async {
    final settings = await DatabaseService.instance.getStoreSettings();
    final accounts = await DatabaseService.instance.getAccounts();
    final buffer = StringBuffer();
    buffer.write('﻿');
    buffer.writeln('"المتجر: ${settings.shopName}","الجوال: ${settings.phone}","العنوان: ${settings.address}"');
    buffer.writeln('رقم الحساب,اسم الحساب,النوع,الرصيد الصافي,الحالة');
    for (final a in accounts) {
      final status = a.currentBalance >= 0 ? 'مدين (لك)' : 'دائن (عليك)';
      buffer.writeln('"${a.code}","${a.name}","${a.type}",${a.currentBalance.abs().toStringAsFixed(2)},"$status"');
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/accounts_report_${DateTime.now().millisecondsSinceEpoch}.csv');
    await file.writeAsString(buffer.toString(), flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'تقرير الحسابات والأرصدة (CSV)');
  }
}
