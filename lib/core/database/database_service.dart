import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/accounting_models.dart';

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();
  static Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _init();
    return _db!;
  }

  Future<Database> _init() async {
    final path = join(await getDatabasesPath(), 'mahsabi_pro_v2.db');
    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE accounts(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            code TEXT,
            type TEXT NOT NULL,
            openingBalance REAL NOT NULL DEFAULT 0,
            openingIsDebit INTEGER NOT NULL DEFAULT 1,
            currentBalance REAL NOT NULL DEFAULT 0
          )
        ''');

        await db.execute('''
          CREATE TABLE ledger_entries(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            accountId INTEGER NOT NULL,
            referenceType TEXT NOT NULL,
            referenceId TEXT NOT NULL,
            description TEXT NOT NULL,
            debit REAL NOT NULL DEFAULT 0,
            credit REAL NOT NULL DEFAULT 0,
            createdAt TEXT NOT NULL,
            FOREIGN KEY (accountId) REFERENCES accounts(id)
          )
        ''');

        await db.execute('''
          CREATE TABLE products(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            sku TEXT,
            name TEXT NOT NULL,
            category TEXT,
            barcode TEXT,
            buyPrice REAL NOT NULL DEFAULT 0,
            sellPrice REAL NOT NULL DEFAULT 0,
            stock INTEGER NOT NULL DEFAULT 0,
            minStock INTEGER NOT NULL DEFAULT 3
          )
        ''');

        await db.execute('''
          CREATE TABLE invoices(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            invoiceNumber TEXT NOT NULL,
            kind TEXT NOT NULL, -- sale, purchase
            partyAccountId INTEGER,
            cashAccountId INTEGER,
            paymentMode TEXT NOT NULL, -- cash, credit, partial
            subtotal REAL NOT NULL DEFAULT 0,
            discount REAL NOT NULL DEFAULT 0,
            paidAmount REAL NOT NULL DEFAULT 0,
            total REAL NOT NULL DEFAULT 0,
            createdAt TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE invoice_items(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            invoiceId INTEGER NOT NULL,
            productId INTEGER,
            productName TEXT NOT NULL,
            qty INTEGER NOT NULL,
            unitPrice REAL NOT NULL,
            lineTotal REAL NOT NULL,
            FOREIGN KEY (invoiceId) REFERENCES invoices(id)
          )
        ''');

        await db.execute('''
          CREATE TABLE repairs(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            ticketCode TEXT NOT NULL,
            customerName TEXT NOT NULL,
            customerPhone TEXT,
            deviceInfo TEXT NOT NULL,
            issue TEXT NOT NULL,
            status TEXT NOT NULL,
            partsCost REAL NOT NULL DEFAULT 0,
            laborCost REAL NOT NULL DEFAULT 0,
            paidDeposit REAL NOT NULL DEFAULT 0,
            createdAt TEXT NOT NULL
          )
        ''');

        await db.insert('accounts', {
          'name': 'صندوق اليومية',
          'code': '101',
          'type': 'daily_cash',
          'openingBalance': 0,
          'openingIsDebit': 1,
          'currentBalance': 0,
        });
        await db.insert('accounts', {
          'name': 'الصندوق الرئيسي',
          'code': '102',
          'type': 'main_cash',
          'openingBalance': 0,
          'openingIsDebit': 1,
          'currentBalance': 0,
        });
        await db.insert('accounts', {
          'name': 'إيرادات المبيعات والصيانة',
          'code': '401',
          'type': 'revenue',
          'openingBalance': 0,
          'openingIsDebit': 0,
          'currentBalance': 0,
        });
        await db.insert('accounts', {
          'name': 'المشتريات والمصروفات',
          'code': '501',
          'type': 'expense',
          'openingBalance': 0,
          'openingIsDebit': 1,
          'currentBalance': 0,
        });
      },
    );
  }

  /// تسجيل قيد مزدوج داخل معاملة واحدة (Transaction) لضمان توازن الأرصدة
  Future<void> postDoubleEntry({
    required int debitAccountId,
    required int creditAccountId,
    required double amount,
    required String referenceType,
    required String referenceId,
    required String description,
  }) async {
    if (amount <= 0) return;
    final db = await database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      await txn.insert('ledger_entries', {
        'accountId': debitAccountId,
        'referenceType': referenceType,
        'referenceId': referenceId,
        'description': description,
        'debit': amount,
        'credit': 0.0,
        'createdAt': now,
      });
      await txn.rawUpdate(
        'UPDATE accounts SET currentBalance = currentBalance + ? WHERE id = ?',
        [amount, debitAccountId],
      );

      await txn.insert('ledger_entries', {
        'accountId': creditAccountId,
        'referenceType': referenceType,
        'referenceId': referenceId,
        'description': description,
        'debit': 0.0,
        'credit': amount,
        'createdAt': now,
      });
      await txn.rawUpdate(
        'UPDATE accounts SET currentBalance = currentBalance - ? WHERE id = ?',
        [amount, creditAccountId],
      );
    });
  }

  Future<AccountModel?> getAccountByType(String type) async {
    final db = await database;
    final rows = await db.query('accounts', where: 'type = ?', whereArgs: [type], limit: 1);
    if (rows.isEmpty) return null;
    return AccountModel.fromMap(rows.first);
  }

  Future<List<AccountModel>> getAccounts({String? type}) async {
    final db = await database;
    final rows = type == null
        ? await db.query('accounts', orderBy: 'id ASC')
        : await db.query('accounts', where: 'type = ?', whereArgs: [type], orderBy: 'id ASC');
    return rows.map(AccountModel.fromMap).toList();
  }

  Future<int> createAccount({
    required String name,
    required String code,
    required String type,
    required double openingBalance,
    required bool openingIsDebit,
  }) async {
    final db = await database;
    final signedOpening = openingIsDebit ? openingBalance : -openingBalance;
    final id = await db.insert('accounts', {
      'name': name,
      'code': code,
      'type': type,
      'openingBalance': openingBalance,
      'openingIsDebit': openingIsDebit ? 1 : 0,
      'currentBalance': signedOpening,
    });
    if (openingBalance > 0) {
      await db.insert('ledger_entries', {
        'accountId': id,
        'referenceType': 'opening',
        'referenceId': 'OP-$id',
        'description': 'رصيد افتتاحي (${openingIsDebit ? "مدين" : "دائن"})',
        'debit': openingIsDebit ? openingBalance : 0.0,
        'credit': openingIsDebit ? 0.0 : openingBalance,
        'createdAt': DateTime.now().toIso8601String(),
      });
    }
    return id;
  }

  Future<List<LedgerEntryModel>> getAccountLedger(int accountId) async {
    final db = await database;
    final rows = await db.query(
      'ledger_entries',
      where: 'accountId = ?',
      whereArgs: [accountId],
      orderBy: 'id DESC',
    );
    return rows.map(LedgerEntryModel.fromMap).toList();
  }

  Future<List<ProductModel>> getProducts() async {
    final db = await database;
    final rows = await db.query('products', orderBy: 'id DESC');
    return rows.map(ProductModel.fromMap).toList();
  }

  Future<void> upsertProduct(ProductModel p) async {
    final db = await database;
    if (p.id == null) {
      await db.insert('products', p.toMap()..remove('id'));
    } else {
      await db.update('products', p.toMap(), where: 'id = ?', whereArgs: [p.id]);
    }
  }

  /// تنفيذ فاتورة بيع (نقدي أو آجل أو جزئي) مع خصم المخزون وتوليد القيود المحاسبية
  Future<void> recordSaleInvoice({
    required String invoiceNumber,
    required int? customerAccountId,
    required int cashAccountId,
    required int revenueAccountId,
    required String paymentMode, // cash, credit, partial
    required double subtotal,
    required double discount,
    required double paidAmount,
    required List<Map<String, dynamic>> items, // productId, productName, qty, unitPrice
  }) async {
    final total = (subtotal - discount).clamp(0.0, double.infinity);
    final effectivePaid = paymentMode == 'cash'
        ? total
        : paymentMode == 'credit'
            ? 0.0
            : paidAmount.clamp(0.0, total);
    final remainingCredit = (total - effectivePaid).clamp(0.0, double.infinity);

    if (remainingCredit > 0 && customerAccountId == null) {
      throw Exception('يجب اختيار حساب عميل للفواتير الآجلة أو الجزئية');
    }

    final db = await database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final invId = await txn.insert('invoices', {
        'invoiceNumber': invoiceNumber,
        'kind': 'sale',
        'partyAccountId': customerAccountId,
        'cashAccountId': cashAccountId,
        'paymentMode': paymentMode,
        'subtotal': subtotal,
        'discount': discount,
        'paidAmount': effectivePaid,
        'total': total,
        'createdAt': now,
      });

      for (final it in items) {
        final qty = it['qty'] as int;
        final unitPrice = (it['unitPrice'] as num).toDouble();
        final lineTotal = qty * unitPrice;
        final productId = it['productId'] as int?;

        await txn.insert('invoice_items', {
          'invoiceId': invId,
          'productId': productId,
          'productName': it['productName'],
          'qty': qty,
          'unitPrice': unitPrice,
          'lineTotal': lineTotal,
        });

        if (productId != null) {
          await txn.rawUpdate(
            'UPDATE products SET stock = stock - ? WHERE id = ?',
            [qty, productId],
          );
        }
      }

      // قيد الإيراد: دائن لحساب الإيرادات
      if (total > 0) {
        await txn.insert('ledger_entries', {
          'accountId': revenueAccountId,
          'referenceType': 'sale',
          'referenceId': invoiceNumber,
          'description': 'فاتورة مبيعات رقم $invoiceNumber',
          'debit': 0.0,
          'credit': total,
          'createdAt': now,
        });
        await txn.rawUpdate(
          'UPDATE accounts SET currentBalance = currentBalance - ? WHERE id = ?',
          [total, revenueAccountId],
        );
      }

      // الجزء المدفوع نقداً / بنكياً: مدين لحساب الصندوق أو البنك
      if (effectivePaid > 0) {
        await txn.insert('ledger_entries', {
          'accountId': cashAccountId,
          'referenceType': 'sale',
          'referenceId': invoiceNumber,
          'description': 'مقبوضات فاتورة بيع $invoiceNumber',
          'debit': effectivePaid,
          'credit': 0.0,
          'createdAt': now,
        });
        await txn.rawUpdate(
          'UPDATE accounts SET currentBalance = currentBalance + ? WHERE id = ?',
          [effectivePaid, cashAccountId],
        );
      }

      // الجزء الآجل: مدين لحساب العميل (يزيد رصيد المدين = فلوس لك عند العميل)
      if (remainingCredit > 0 && customerAccountId != null) {
        await txn.insert('ledger_entries', {
          'accountId': customerAccountId,
          'referenceType': 'sale',
          'referenceId': invoiceNumber,
          'description': 'آجل فاتورة بيع $invoiceNumber',
          'debit': remainingCredit,
          'credit': 0.0,
          'createdAt': now,
        });
        await txn.rawUpdate(
          'UPDATE accounts SET currentBalance = currentBalance + ? WHERE id = ?',
          [remainingCredit, customerAccountId],
        );
      }
    });
  }

  /// تنفيذ فاتورة مشتريات (إضافة أو تحديث صنف في المخزون + تحديث تكلفة الشراء + قيود مزدوجة)
  Future<void> recordPurchaseInvoice({
    required String invoiceNumber,
    required int? supplierAccountId,
    required int cashAccountId,
    required int expenseAccountId,
    required String paymentMode, // cash, credit, partial
    required double discount,
    required double paidAmount,
    required List<Map<String, dynamic>> items, // sku, productName, category, barcode, buyPrice, sellPrice, qty
  }) async {
    double subtotal = 0;
    for (final it in items) {
      subtotal += (it['qty'] as int) * (it['buyPrice'] as num).toDouble();
    }
    final total = (subtotal - discount).clamp(0.0, double.infinity);
    final effectivePaid = paymentMode == 'cash'
        ? total
        : paymentMode == 'credit'
            ? 0.0
            : paidAmount.clamp(0.0, total);
    final remainingCredit = (total - effectivePaid).clamp(0.0, double.infinity);

    if (remainingCredit > 0 && supplierAccountId == null) {
      throw Exception('يجب اختيار حساب مورد لفواتير الشراء الآجلة أو الجزئية');
    }

    final db = await database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final invId = await txn.insert('invoices', {
        'invoiceNumber': invoiceNumber,
        'kind': 'purchase',
        'partyAccountId': supplierAccountId,
        'cashAccountId': cashAccountId,
        'paymentMode': paymentMode,
        'subtotal': subtotal,
        'discount': discount,
        'paidAmount': effectivePaid,
        'total': total,
        'createdAt': now,
      });

      for (final it in items) {
        final name = it['productName'].toString();
        final sku = (it['sku'] ?? '').toString();
        final category = (it['category'] ?? 'إكسسوارات').toString();
        final barcode = (it['barcode'] ?? '').toString();
        final qty = it['qty'] as int;
        final buyPrice = (it['buyPrice'] as num).toDouble();
        final sellPrice = (it['sellPrice'] as num).toDouble();

        final existing = await txn.query('products', where: 'name = ?', whereArgs: [name], limit: 1);
        int productId;
        if (existing.isNotEmpty) {
          productId = existing.first['id'] as int;
          final currentStock = (existing.first['stock'] as int?) ?? 0;
          await txn.update(
            'products',
            {
              'stock': currentStock + qty,
              'buyPrice': buyPrice,
              if (sellPrice > 0) 'sellPrice': sellPrice,
              if (sku.isNotEmpty) 'sku': sku,
              if (barcode.isNotEmpty) 'barcode': barcode,
            },
            where: 'id = ?',
            whereArgs: [productId],
          );
        } else {
          productId = await txn.insert('products', {
            'sku': sku,
            'name': name,
            'category': category,
            'barcode': barcode,
            'buyPrice': buyPrice,
            'sellPrice': sellPrice > 0 ? sellPrice : buyPrice * 1.25,
            'stock': qty,
            'minStock': 3,
          });
        }

        await txn.insert('invoice_items', {
          'invoiceId': invId,
          'productId': productId,
          'productName': name,
          'qty': qty,
          'unitPrice': buyPrice,
          'lineTotal': qty * buyPrice,
        });
      }

      // مدين لحساب المشتريات/المصروفات
      if (total > 0) {
        await txn.insert('ledger_entries', {
          'accountId': expenseAccountId,
          'referenceType': 'purchase',
          'referenceId': invoiceNumber,
          'description': 'فاتورة مشتريات رقم $invoiceNumber',
          'debit': total,
          'credit': 0.0,
          'createdAt': now,
        });
        await txn.rawUpdate(
          'UPDATE accounts SET currentBalance = currentBalance + ? WHERE id = ?',
          [total, expenseAccountId],
        );
      }

      // المدفوع نقداً/بنكياً: دائن للصندوق أو البنك (ينقص رصيده)
      if (effectivePaid > 0) {
        await txn.insert('ledger_entries', {
          'accountId': cashAccountId,
          'referenceType': 'purchase',
          'referenceId': invoiceNumber,
          'description': 'سداد فاتورة شراء $invoiceNumber',
          'debit': 0.0,
          'credit': effectivePaid,
          'createdAt': now,
        });
        await txn.rawUpdate(
          'UPDATE accounts SET currentBalance = currentBalance - ? WHERE id = ?',
          [effectivePaid, cashAccountId],
        );
      }

      // الجزء الآجل: دائن للمورد (يزيد الالتزام السالب = فلوس عليك للمورد)
      if (remainingCredit > 0 && supplierAccountId != null) {
        await txn.insert('ledger_entries', {
          'accountId': supplierAccountId,
          'referenceType': 'purchase',
          'referenceId': invoiceNumber,
          'description': 'آجل فاتورة شراء $invoiceNumber',
          'debit': 0.0,
          'credit': remainingCredit,
          'createdAt': now,
        });
        await txn.rawUpdate(
          'UPDATE accounts SET currentBalance = currentBalance - ? WHERE id = ?',
          [remainingCredit, supplierAccountId],
        );
      }
    });
  }

  /// ترحيل صندوق اليومية بالكامل إلى الصندوق الرئيسي بقيد مزدوج
  Future<double> transferDailyToMainCash() async {
    final daily = await getAccountByType('daily_cash');
    final mainCash = await getAccountByType('main_cash');
    if (daily == null || mainCash == null || daily.id == null || mainCash.id == null) {
      throw Exception('حسابات الصندوق غير متوفرة');
    }
    final amount = daily.currentBalance;
    if (amount <= 0) return 0;

    final db = await database;
    final now = DateTime.now().toIso8601String();
    final ref = 'TR-${DateTime.now().millisecondsSinceEpoch}';

    await db.transaction((txn) async {
      await txn.insert('ledger_entries', {
        'accountId': mainCash.id!,
        'referenceType': 'transfer',
        'referenceId': ref,
        'description': 'ترحيل رصيد صندوق اليومية إلى الصندوق الرئيسي',
        'debit': amount,
        'credit': 0.0,
        'createdAt': now,
      });
      await txn.rawUpdate(
        'UPDATE accounts SET currentBalance = currentBalance + ? WHERE id = ?',
        [amount, mainCash.id!],
      );

      await txn.insert('ledger_entries', {
        'accountId': daily.id!,
        'referenceType': 'transfer',
        'referenceId': ref,
        'description': 'ترحيل إلى الصندوق الرئيسي وتصفير اليومية',
        'debit': 0.0,
        'credit': amount,
        'createdAt': now,
      });
      await txn.rawUpdate(
        'UPDATE accounts SET currentBalance = currentBalance - ? WHERE id = ?',
        [amount, daily.id!],
      );
    });
    return amount;
  }

  /// إضافة تذكرة صيانة مع تسجيل عربون أولي في صندوق اليومية إن وُجد
  Future<void> createRepairTicket({
    required String ticketCode,
    required String customerName,
    required String customerPhone,
    required String deviceInfo,
    required String issue,
    required double partsCost,
    required double laborCost,
    required double paidDeposit,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final daily = await getAccountByType('daily_cash');
    final revenue = await getAccountByType('revenue');

    await db.transaction((txn) async {
      await txn.insert('repairs', {
        'ticketCode': ticketCode,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'deviceInfo': deviceInfo,
        'issue': issue,
        'status': 'checking',
        'partsCost': partsCost,
        'laborCost': laborCost,
        'paidDeposit': paidDeposit,
        'createdAt': now,
      });

      if (paidDeposit > 0 && daily?.id != null && revenue?.id != null) {
        await txn.insert('ledger_entries', {
          'accountId': daily!.id!,
          'referenceType': 'repair',
          'referenceId': ticketCode,
          'description': 'عربون صيانة $ticketCode - $deviceInfo',
          'debit': paidDeposit,
          'credit': 0.0,
          'createdAt': now,
        });
        await txn.rawUpdate(
          'UPDATE accounts SET currentBalance = currentBalance + ? WHERE id = ?',
          [paidDeposit, daily.id!],
        );

        await txn.insert('ledger_entries', {
          'accountId': revenue!.id!,
          'referenceType': 'repair',
          'referenceId': ticketCode,
          'description': 'عربون صيانة $ticketCode - $customerName',
          'debit': 0.0,
          'credit': paidDeposit,
          'createdAt': now,
        });
        await txn.rawUpdate(
          'UPDATE accounts SET currentBalance = currentBalance - ? WHERE id = ?',
          [paidDeposit, revenue.id!],
        );
      }
    });
  }

  Future<List<Map<String, dynamic>>> getRepairs() async {
    final db = await database;
    return db.query('repairs', orderBy: 'id DESC');
  }

  Future<void> updateRepairStatus(int id, String status) async {
    final db = await database;
    await db.update('repairs', {'status': status}, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getRecentInvoices() async {
    final db = await database;
    return db.query('invoices', orderBy: 'id DESC', limit: 30);
  }
}
