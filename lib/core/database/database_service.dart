import 'dart:convert';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/accounting_models.dart';

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  static Database? _db;
  static AppUserModel? currentUser;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  static String hashPassword(String plain) {
    final bytes = utf8.encode(plain.trim());
    int h1 = 0x811c9dc5;
    int h2 = 0x01000193;
    for (final b in bytes) {
      h1 ^= b;
      h1 = (h1 * 0x01000193) & 0xffffffff;
      h2 = ((h2 << 5) + h2 + b) & 0xffffffff;
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final fullPath = join(dbPath, 'mahsabi_pro_v2.db');
    return openDatabase(
      fullPath,
      version: 3,
      onCreate: (db, version) async {
        await _createTables(db);
        await _seedInitialData(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _ensureV2Tables(db);
        }
        if (oldVersion < 3) {
          await _ensureV3Tables(db);
        }
      },
    );
  }

  Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        code TEXT DEFAULT '',
        type TEXT NOT NULL,
        openingBalance REAL NOT NULL DEFAULT 0,
        openingIsDebit INTEGER NOT NULL DEFAULT 1,
        currentBalance REAL NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE ledger_entries (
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
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sku TEXT DEFAULT '',
        name TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'عام',
        barcode TEXT DEFAULT '',
        buyPrice REAL NOT NULL DEFAULT 0,
        wholesalePrice REAL NOT NULL DEFAULT 0,
        sellPrice REAL NOT NULL DEFAULT 0,
        stock INTEGER NOT NULL DEFAULT 0,
        minStock INTEGER NOT NULL DEFAULT 3
      )
    ''');

    await db.execute('''
      CREATE TABLE invoices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoiceNumber TEXT NOT NULL,
        invoiceType TEXT NOT NULL,
        partyAccountId INTEGER,
        paymentMode TEXT NOT NULL,
        subtotal REAL NOT NULL DEFAULT 0,
        discount REAL NOT NULL DEFAULT 0,
        total REAL NOT NULL DEFAULT 0,
        paidAmount REAL NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE invoice_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoiceId INTEGER NOT NULL,
        productId INTEGER,
        productName TEXT NOT NULL,
        qty INTEGER NOT NULL,
        unitPrice REAL NOT NULL,
        lineTotal REAL NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE repairs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ticketCode TEXT NOT NULL,
        serviceKind TEXT NOT NULL DEFAULT 'hardware',
        customerName TEXT NOT NULL,
        customerPhone TEXT DEFAULT '',
        deviceInfo TEXT NOT NULL,
        passcode TEXT DEFAULT '',
        issue TEXT NOT NULL,
        diagnosis TEXT DEFAULT '',
        technicianName TEXT DEFAULT '',
        partsCost REAL NOT NULL DEFAULT 0,
        laborCost REAL NOT NULL DEFAULT 0,
        discount REAL NOT NULL DEFAULT 0,
        paidDeposit REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'checking',
        createdAt TEXT NOT NULL
      )
    ''');

    await _ensureV3Tables(db);
  }

  Future<void> _ensureV2Tables(Database db) async {
    await _ensureV3Tables(db);
  }

  Future<void> _ensureV3Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS store_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        shopName TEXT NOT NULL,
        phone TEXT NOT NULL,
        phone2 TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL,
        receiptFooter TEXT NOT NULL DEFAULT '',
        sarRate REAL NOT NULL DEFAULT 1.0,
        usdRate REAL NOT NULL DEFAULT 1.0,
        requireLogin INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        fullName TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'cashier',
        passwordHash TEXT NOT NULL,
        isActive INTEGER NOT NULL DEFAULT 1
      )
    ''');

    final settingsRows = await db.query('store_settings', where: 'id = 1');
    if (settingsRows.isEmpty) {
      await db.insert('store_settings', {
        'id': 1,
        'shopName': 'محاسبي برو للجوالات والصيانة',
        'phone': '770000000',
        'phone2': '',
        'address': 'المركز التجاري - الشارع الرئيسي',
        'receiptFooter': 'شكراً لتعاملكم معنا • يرجى الاحتفاظ بالسند للمراجعة',
        'sarRate': 1.0,
        'usdRate': 1.0,
        'requireLogin': 0,
      });
    }

    final usersRows = await db.query('app_users');
    if (usersRows.isEmpty) {
      await db.insert('app_users', {
        'username': 'admin',
        'fullName': 'مدير النظام',
        'role': 'admin',
        'passwordHash': hashPassword('1234'),
        'isActive': 1,
      });
    }
  }

  Future<void> _seedInitialData(Database db) async {
    final now = DateTime.now().toIso8601String();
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

    await db.insert('products', {
      'sku': 'IP13-128',
      'name': 'iPhone 13 128GB',
      'category': 'هواتف ذكية',
      'barcode': '100013128',
      'buyPrice': 140000,
      'wholesalePrice': 152000,
      'sellPrice': 160000,
      'stock': 4,
      'minStock': 2,
    });

    await db.insert('repairs', {
      'ticketCode': 'REP-101',
      'serviceKind': 'hardware',
      'customerName': 'عميل اختبار',
      'customerPhone': '771234567',
      'deviceInfo': 'Samsung A15',
      'passcode': '',
      'issue': 'تغيير شاشة',
      'diagnosis': '',
      'technicianName': '',
      'partsCost': 15000,
      'laborCost': 5000,
      'discount': 0,
      'paidDeposit': 5000,
      'status': 'checking',
      'createdAt': now,
    });
  }

  Future<StoreSettingsModel> getStoreSettings() async {
    final db = await database;
    await _ensureV3Tables(db);
    final rows = await db.query('store_settings', where: 'id = 1');
    return StoreSettingsModel.fromMap(rows.first);
  }

  Future<void> saveStoreSettings({
    required String shopName,
    required String phone,
    required String phone2,
    required String address,
    required String receiptFooter,
    required double sarRate,
    required double usdRate,
    required bool requireLogin,
  }) async {
    final db = await database;
    await _ensureV3Tables(db);
    await db.update(
      'store_settings',
      {
        'shopName': shopName.trim(),
        'phone': phone.trim(),
        'phone2': phone2.trim(),
        'address': address.trim(),
        'receiptFooter': receiptFooter.trim(),
        'sarRate': sarRate,
        'usdRate': usdRate,
        'requireLogin': requireLogin ? 1 : 0,
      },
      where: 'id = 1',
    );
  }

  Future<List<AppUserModel>> getUsers() async {
    final db = await database;
    await _ensureV3Tables(db);
    final rows = await db.query('app_users', orderBy: 'id ASC');
    return rows.map(AppUserModel.fromMap).toList();
  }

  Future<void> addUser({
    required String username,
    required String fullName,
    required String role,
    required String password,
  }) async {
    assertRole(['admin'], 'إضافة مستخدم جديد');
    final db = await database;
    await _ensureV3Tables(db);
    await db.insert('app_users', {
      'username': username.trim(),
      'fullName': fullName.trim(),
      'role': role,
      'passwordHash': hashPassword(password),
      'isActive': 1,
    });
  }

  Future<void> updateUserPassword(int userId, String newPassword) async {
    final db = await database;
    await db.update(
      'app_users',
      {'passwordHash': hashPassword(newPassword)},
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  Future<void> deleteUser(int userId) async {
    assertRole(['admin'], 'حذف مستخدم');
    final db = await database;
    final all = await db.query('app_users');
    if (all.length <= 1) {
      throw Exception('يجب الإبقاء على مستخدم واحد على الأقل في النظام');
    }
    await db.delete('app_users', where: 'id = ?', whereArgs: [userId]);
  }

  static void logout() {
    currentUser = null;
  }

  static String get currentRole => currentUser?.role ?? 'admin';

  static bool hasAnyRole(List<String> allowedRoles, {bool enforceWhenNoUser = false}) {
    final user = currentUser;
    if (user == null) {
      return !enforceWhenNoUser;
    }
    return allowedRoles.contains(user.role);
  }

  static void assertRole(List<String> allowedRoles, String actionLabel, {bool enforceWhenNoUser = false}) {
    if (!hasAnyRole(allowedRoles, enforceWhenNoUser: enforceWhenNoUser)) {
      throw Exception('عذراً، صلاحيتك الحالية لا تسمح بتنفيذ: $actionLabel');
    }
  }

  Future<AppUserModel?> verifyLogin(String username, String password) async {
    final db = await database;
    await _ensureV3Tables(db);
    final rows = await db.query(
      'app_users',
      where: 'username = ? AND passwordHash = ? AND isActive = 1',
      whereArgs: [username.trim(), hashPassword(password)],
    );
    if (rows.isEmpty) return null;
    final user = AppUserModel.fromMap(rows.first);
    currentUser = user;
    return user;
  }

  Future<List<AccountModel>> getAccounts({String? type}) async {
    final db = await database;
    final rows = type == null
        ? await db.query('accounts', orderBy: 'id ASC')
        : await db.query('accounts', where: 'type = ?', whereArgs: [type], orderBy: 'id ASC');
    return rows.map(AccountModel.fromMap).toList();
  }

  Future<AccountModel?> getAccountByType(String type) async {
    final list = await getAccounts(type: type);
    return list.isNotEmpty ? list.first : null;
  }

  Future<int> createAccount({
    required String name,
    required String code,
    required String type,
    double openingBalance = 0,
    bool openingIsDebit = true,
  }) async {
    final db = await database;
    final signedOpening = openingBalance == 0
        ? 0.0
        : (openingIsDebit ? openingBalance.abs() : -openingBalance.abs());

    return db.transaction((txn) async {
      final id = await txn.insert('accounts', {
        'name': name,
        'code': code,
        'type': type,
        'openingBalance': openingBalance.abs(),
        'openingIsDebit': openingIsDebit ? 1 : 0,
        'currentBalance': signedOpening,
      });

      if (openingBalance.abs() > 0) {
        await txn.insert('ledger_entries', {
          'accountId': id,
          'referenceType': 'opening',
          'referenceId': 'OPN-$id',
          'description': 'رصيد افتتاحي (${openingIsDebit ? "مدين (لك)" : "دائن (عليك)"})',
          'debit': openingIsDebit ? openingBalance.abs() : 0.0,
          'credit': openingIsDebit ? 0.0 : openingBalance.abs(),
          'createdAt': DateTime.now().toIso8601String(),
        });
      }
      return id;
    });
  }

  Future<void> postDoubleEntry({
    required int debitAccountId,
    required int creditAccountId,
    required double amount,
    required String referenceType,
    required String referenceId,
    required String description,
    String? customDate,
  }) async {
    if (amount <= 0) return;
    final db = await database;
    final now = customDate ?? DateTime.now().toIso8601String();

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

  Future<double> transferDailyToMainCash() async {
    assertRole(['admin', 'cashier'], 'ترحيل صندوق اليومية إلى الصندوق الرئيسي');
    final daily = await getAccountByType('daily_cash');
    final mainCash = await getAccountByType('main_cash');
    if (daily?.id == null || mainCash?.id == null) return 0.0;
    if (daily!.currentBalance <= 0) return 0.0;

    final amount = daily.currentBalance;
    await postDoubleEntry(
      debitAccountId: mainCash!.id!,
      creditAccountId: daily.id!,
      amount: amount,
      referenceType: 'transfer',
      referenceId: 'TRF-${DateTime.now().millisecondsSinceEpoch}',
      description: 'إغلاق وترحيل صندوق اليومية إلى الصندوق الرئيسي',
    );
    return amount;
  }

  Future<List<ProductModel>> getProducts() async {
    final db = await database;
    final rows = await db.query('products', orderBy: 'id DESC');
    return rows.map(ProductModel.fromMap).toList();
  }

  Future<void> upsertProduct({
    required String sku,
    required String name,
    required String category,
    required String barcode,
    required double buyPrice,
    required double wholesalePrice,
    required double sellPrice,
    required int stock,
    int minStock = 3,
  }) async {
    final db = await database;
    final existing = await db.query('products', where: 'name = ?', whereArgs: [name]);
    if (existing.isNotEmpty) {
      final id = existing.first['id'] as int;
      final oldStock = (existing.first['stock'] as int?) ?? 0;
      await db.update(
        'products',
        {
          'sku': sku.isEmpty ? (existing.first['sku'] ?? '') : sku,
          'category': category,
          'barcode': barcode.isEmpty ? (existing.first['barcode'] ?? '') : barcode,
          'buyPrice': buyPrice > 0 ? buyPrice : existing.first['buyPrice'],
          'wholesalePrice': wholesalePrice > 0 ? wholesalePrice : (existing.first['wholesalePrice'] ?? sellPrice),
          'sellPrice': sellPrice > 0 ? sellPrice : existing.first['sellPrice'],
          'stock': oldStock + stock,
          'minStock': minStock,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    } else {
      await db.insert('products', {
        'sku': sku,
        'name': name,
        'category': category,
        'barcode': barcode,
        'buyPrice': buyPrice,
        'wholesalePrice': wholesalePrice > 0 ? wholesalePrice : sellPrice,
        'sellPrice': sellPrice,
        'stock': stock,
        'minStock': minStock,
      });
    }
  }

  Future<void> adjustProductStock({
    required int productId,
    required int newStock,
    required String reason,
  }) async {
    final db = await database;
    final rows = await db.query('products', where: 'id = ?', whereArgs: [productId]);
    if (rows.isEmpty) return;
    final oldStock = (rows.first['stock'] as int?) ?? 0;
    final diff = newStock - oldStock;
    final buyPrice = ((rows.first['buyPrice'] as num?) ?? 0).toDouble();

    await db.update('products', {'stock': newStock}, where: 'id = ?', whereArgs: [productId]);

    if (diff != 0 && buyPrice > 0) {
      final expAcc = await getAccountByType('expense');
      final revAcc = await getAccountByType('revenue');
      final value = diff.abs() * buyPrice;
      final ref = 'ADJ-${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}';
      if (diff < 0 && expAcc?.id != null && revAcc?.id != null) {
        await postDoubleEntry(
          debitAccountId: expAcc!.id!,
          creditAccountId: revAcc!.id!,
          amount: value,
          referenceType: 'inventory_adj',
          referenceId: ref,
          description: 'تسوية جرد مخزون ($reason) للكمية ${diff.abs()}',
        );
      } else if (diff > 0 && expAcc?.id != null && revAcc?.id != null) {
        await postDoubleEntry(
          debitAccountId: revAcc!.id!,
          creditAccountId: expAcc!.id!,
          amount: value,
          referenceType: 'inventory_adj',
          referenceId: ref,
          description: 'زيادة جرد مخزون ($reason) للكمية $diff',
        );
      }
    }
  }

  Future<void> recordSaleInvoice({
    required String invoiceNumber,
    int? customerAccountId,
    required int cashAccountId,
    required int revenueAccountId,
    required String paymentMode,
    required double subtotal,
    required double discount,
    required double paidAmount,
    required List<Map<String, dynamic>> items,
  }) async {
    final total = (subtotal - discount).clamp(0.0, double.infinity);
    final effectivePaid = paymentMode == 'cash'
        ? total
        : (paymentMode == 'credit' ? 0.0 : paidAmount.clamp(0.0, total));
    final creditRemaining = (total - effectivePaid).clamp(0.0, double.infinity);

    if (creditRemaining > 0 && customerAccountId == null) {
      throw Exception('يرجى اختيار عميل مسجل عند البيع الآجل أو الجزئي');
    }

    final db = await database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final invId = await txn.insert('invoices', {
        'invoiceNumber': invoiceNumber,
        'invoiceType': 'sale',
        'partyAccountId': customerAccountId,
        'paymentMode': paymentMode,
        'subtotal': subtotal,
        'discount': discount,
        'total': total,
        'paidAmount': effectivePaid,
        'createdAt': now,
      });

      for (final item in items) {
        final pid = item['productId'] as int?;
        final qty = item['qty'] as int;
        final unitPrice = (item['unitPrice'] as num).toDouble();
        await txn.insert('invoice_items', {
          'invoiceId': invId,
          'productId': pid,
          'productName': item['productName'],
          'qty': qty,
          'unitPrice': unitPrice,
          'lineTotal': qty * unitPrice,
        });
        if (pid != null) {
          await txn.rawUpdate(
            'UPDATE products SET stock = CASE WHEN stock - ? < 0 THEN 0 ELSE stock - ? END WHERE id = ?',
            [qty, qty, pid],
          );
        }
      }
    });

    if (effectivePaid > 0) {
      await postDoubleEntry(
        debitAccountId: cashAccountId,
        creditAccountId: revenueAccountId,
        amount: effectivePaid,
        referenceType: 'sale',
        referenceId: invoiceNumber,
        description: 'فاتورة مبيعات نقدية رقم $invoiceNumber',
        customDate: now,
      );
    }

    if (creditRemaining > 0 && customerAccountId != null) {
      await postDoubleEntry(
        debitAccountId: customerAccountId,
        creditAccountId: revenueAccountId,
        amount: creditRemaining,
        referenceType: 'sale_credit',
        referenceId: invoiceNumber,
        description: 'ذمم بيع آجل على العميل • فاتورة $invoiceNumber',
        customDate: now,
      );
    }
  }

  Future<void> recordPurchaseInvoice({
    required String invoiceNumber,
    int? supplierAccountId,
    required int cashAccountId,
    required int expenseAccountId,
    required String paymentMode,
    required double discount,
    required double paidAmount,
    required List<Map<String, dynamic>> items,
  }) async {
    double subtotal = 0;
    for (final item in items) {
      subtotal += (item['qty'] as int) * (item['buyPrice'] as num).toDouble();
    }
    final total = (subtotal - discount).clamp(0.0, double.infinity);
    final effectivePaid = paymentMode == 'cash'
        ? total
        : (paymentMode == 'credit' ? 0.0 : paidAmount.clamp(0.0, total));
    final creditRemaining = (total - effectivePaid).clamp(0.0, double.infinity);

    if (creditRemaining > 0 && supplierAccountId == null) {
      throw Exception('يرجى اختيار مورد مسجل عند الشراء الآجل أو الجزئي');
    }

    final db = await database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final invId = await txn.insert('invoices', {
        'invoiceNumber': invoiceNumber,
        'invoiceType': 'purchase',
        'partyAccountId': supplierAccountId,
        'paymentMode': paymentMode,
        'subtotal': subtotal,
        'discount': discount,
        'total': total,
        'paidAmount': effectivePaid,
        'createdAt': now,
      });

      for (final item in items) {
        final qty = item['qty'] as int;
        final buyPrice = (item['buyPrice'] as num).toDouble();
        final sellPrice = ((item['sellPrice'] as num?) ?? buyPrice).toDouble();
        final wholesalePrice = ((item['wholesalePrice'] as num?) ?? sellPrice).toDouble();
        await txn.insert('invoice_items', {
          'invoiceId': invId,
          'productId': null,
          'productName': item['productName'],
          'qty': qty,
          'unitPrice': buyPrice,
          'lineTotal': qty * buyPrice,
        });

        final existing = await txn.query('products', where: 'name = ?', whereArgs: [item['productName']]);
        if (existing.isNotEmpty) {
          final pid = existing.first['id'] as int;
          await txn.rawUpdate(
            'UPDATE products SET stock = stock + ?, buyPrice = ?, wholesalePrice = ?, sellPrice = ? WHERE id = ?',
            [qty, buyPrice, wholesalePrice, sellPrice, pid],
          );
        } else {
          await txn.insert('products', {
            'sku': item['sku'] ?? '',
            'name': item['productName'],
            'category': item['category'] ?? 'عام',
            'barcode': item['barcode'] ?? '',
            'buyPrice': buyPrice,
            'wholesalePrice': wholesalePrice,
            'sellPrice': sellPrice,
            'stock': qty,
            'minStock': 3,
          });
        }
      }
    });

    if (effectivePaid > 0) {
      await postDoubleEntry(
        debitAccountId: expenseAccountId,
        creditAccountId: cashAccountId,
        amount: effectivePaid,
        referenceType: 'purchase',
        referenceId: invoiceNumber,
        description: 'فاتورة مشتريات نقدية رقم $invoiceNumber',
        customDate: now,
      );
    }

    if (creditRemaining > 0 && supplierAccountId != null) {
      await postDoubleEntry(
        debitAccountId: expenseAccountId,
        creditAccountId: supplierAccountId,
        amount: creditRemaining,
        referenceType: 'purchase_credit',
        referenceId: invoiceNumber,
        description: 'ذمم شراء آجل للمورد • فاتورة $invoiceNumber',
        customDate: now,
      );
    }
  }

  Future<List<Map<String, dynamic>>> getInvoices({String? type}) async {
    final db = await database;
    if (type == null) {
      return db.query('invoices', orderBy: 'id DESC');
    }
    return db.query('invoices', where: 'invoiceType = ?', whereArgs: [type], orderBy: 'id DESC');
  }

  Future<List<Map<String, dynamic>>> getInvoiceItems(int invoiceId) async {
    final db = await database;
    return db.query('invoice_items', where: 'invoiceId = ?', whereArgs: [invoiceId], orderBy: 'id ASC');
  }

  Future<void> recordVoucher({
    required String voucherType, // 'receipt' (قبض من عميل) | 'payment' (صرف لمورد)
    required int partyAccountId,
    required int cashAccountId,
    required double amount,
    required String note,
  }) async {
    assertRole(['admin', 'cashier'], voucherType == 'receipt' ? 'إصدار سند قبض' : 'إصدار سند صرف');
    if (amount <= 0) {
      throw Exception('يرجى إدخال مبلغ صحيح أكبر من صفر');
    }
    final code = generateUniqueCode(voucherType == 'receipt' ? 'RCV' : 'PAY');
    final cleanNote = note.trim().isEmpty
        ? (voucherType == 'receipt' ? 'سند قبض من حساب' : 'سند صرف لحساب')
        : note.trim();

    if (voucherType == 'receipt') {
      // استلام نقدي في الصندوق وتخفيض رصيد العميل المدين (دائن للعميل)
      await postDoubleEntry(
        debitAccountId: cashAccountId,
        creditAccountId: partyAccountId,
        amount: amount,
        referenceType: 'receipt_voucher',
        referenceId: code,
        description: 'سند قبض ($code): $cleanNote',
      );
    } else {
      // صرف نقدي من الصندوق وتخفيض رصيد المورد الدائن (مدين للمورد)
      await postDoubleEntry(
        debitAccountId: partyAccountId,
        creditAccountId: cashAccountId,
        amount: amount,
        referenceType: 'payment_voucher',
        referenceId: code,
        description: 'سند صرف ($code): $cleanNote',
      );
    }
  }

  Future<void> returnInvoice({
    required int invoiceId,
    int? cashAccountId,
  }) async {
    assertRole(['admin', 'cashier'], 'مرتجع فاتورة');
    final db = await database;
    final invRows = await db.query('invoices', where: 'id = ?', whereArgs: [invoiceId]);
    if (invRows.isEmpty) {
      throw Exception('الفاتورة غير موجودة');
    }
    final inv = invRows.first;
    final invType = inv['invoiceType'] as String? ?? 'sale';
    final origCode = inv['invoiceNumber'] as String? ?? '$invoiceId';
    if (origCode.startsWith('RET-')) {
      throw Exception('هذه الفاتورة مسجلة مسبقاً كمرتجع');
    }

    final partyId = inv['partyAccountId'] as int?;
    final total = ((inv['total'] as num?) ?? 0).toDouble();
    final paidAmount = ((inv['paidAmount'] as num?) ?? 0).toDouble();
    final creditRemaining = (total - paidAmount).clamp(0.0, double.infinity);
    final items = await getInvoiceItems(invoiceId);
    final retCode = generateUniqueCode('RET');
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final retInvId = await txn.insert('invoices', {
        'invoiceNumber': retCode,
        'invoiceType': 'return_$invType',
        'partyAccountId': partyId,
        'paymentMode': 'return',
        'subtotal': total,
        'discount': 0,
        'total': total,
        'paidAmount': paidAmount,
        'createdAt': now,
      });

      for (final item in items) {
        final pid = item['productId'] as int?;
        final qty = (item['qty'] as int?) ?? 0;
        final unitPrice = ((item['unitPrice'] as num?) ?? 0).toDouble();
        await txn.insert('invoice_items', {
          'invoiceId': retInvId,
          'productId': pid,
          'productName': item['productName'],
          'qty': qty,
          'unitPrice': unitPrice,
          'lineTotal': qty * unitPrice,
        });

        if (qty > 0) {
          if (invType == 'sale') {
            if (pid != null) {
              await txn.rawUpdate(
                'UPDATE products SET stock = stock + ? WHERE id = ?',
                [qty, pid],
              );
            } else if ((item['productName'] as String? ?? '').isNotEmpty) {
              await txn.rawUpdate(
                'UPDATE products SET stock = stock + ? WHERE name = ?',
                [qty, item['productName']],
              );
            }
          } else if (invType == 'purchase') {
            if (pid != null) {
              await txn.rawUpdate(
                'UPDATE products SET stock = CASE WHEN stock - ? < 0 THEN 0 ELSE stock - ? END WHERE id = ?',
                [qty, qty, pid],
              );
            } else if ((item['productName'] as String? ?? '').isNotEmpty) {
              await txn.rawUpdate(
                'UPDATE products SET stock = CASE WHEN stock - ? < 0 THEN 0 ELSE stock - ? END WHERE name = ?',
                [qty, qty, item['productName']],
              );
            }
          }
        }
      }
    });

    final daily = await getAccountByType('daily_cash');
    final effectiveCashId = cashAccountId ?? daily?.id;
    final revAcc = await getAccountByType('revenue');
    final expAcc = await getAccountByType('expense');

    if (invType == 'sale') {
      if (paidAmount > 0 && effectiveCashId != null && revAcc?.id != null) {
        await postDoubleEntry(
          debitAccountId: revAcc!.id!,
          creditAccountId: effectiveCashId,
          amount: paidAmount,
          referenceType: 'sale_return',
          referenceId: retCode,
          description: 'مرتجع مبيعات نقدي ($retCode) عن الفاتورة $origCode',
          customDate: now,
        );
      }
      if (creditRemaining > 0 && partyId != null && revAcc?.id != null) {
        await postDoubleEntry(
          debitAccountId: revAcc!.id!,
          creditAccountId: partyId,
          amount: creditRemaining,
          referenceType: 'sale_return_credit',
          referenceId: retCode,
          description: 'تسوية ذمم مرتجع بيع آجل ($retCode) عن الفاتورة $origCode',
          customDate: now,
        );
      }
    } else if (invType == 'purchase') {
      if (paidAmount > 0 && effectiveCashId != null && expAcc?.id != null) {
        await postDoubleEntry(
          debitAccountId: effectiveCashId,
          creditAccountId: expAcc!.id!,
          amount: paidAmount,
          referenceType: 'purchase_return',
          referenceId: retCode,
          description: 'مرتجع مشتريات نقدي ($retCode) عن الفاتورة $origCode',
          customDate: now,
        );
      }
      if (creditRemaining > 0 && partyId != null && expAcc?.id != null) {
        await postDoubleEntry(
          debitAccountId: partyId,
          creditAccountId: expAcc!.id!,
          amount: creditRemaining,
          referenceType: 'purchase_return_credit',
          referenceId: retCode,
          description: 'تسوية ذمم مرتجع شراء آجل ($retCode) عن الفاتورة $origCode',
          customDate: now,
        );
      }
    }
  }

  static String generateUniqueCode(String prefix) {
    final now = DateTime.now();
    final micro = now.microsecondsSinceEpoch.toRadixString(36).toUpperCase();
    final tail = micro.length > 6 ? micro.substring(micro.length - 6) : micro;
    return '$prefix-$tail';
  }

  Future<List<Map<String, dynamic>>> getRepairs() async {
    final db = await database;
    return db.query('repairs', orderBy: 'id DESC');
  }

  Future<void> restoreFromBackupMap(Map<String, dynamic> payload) async {
    assertRole(['admin'], 'استعادة النسخة الاحتياطية');
    final db = await database;
    await _ensureV3Tables(db);

    const tables = [
      'store_settings',
      'app_users',
      'accounts',
      'ledger_entries',
      'products',
      'invoices',
      'invoice_items',
      'repairs',
    ];

    for (final t in tables) {
      if (!payload.containsKey(t) || payload[t] is! List) {
        throw Exception('ملف النسخة الاحتياطية يفتقد جدول "$t"');
      }
    }

    await db.transaction((txn) async {
      for (final t in [
        'invoice_items',
        'invoices',
        'ledger_entries',
        'repairs',
        'products',
        'accounts',
        'app_users',
        'store_settings',
      ]) {
        await txn.delete(t);
      }

      for (final t in tables) {
        final rows = payload[t] as List;
        for (final raw in rows) {
          if (raw is Map<String, dynamic>) {
            await txn.insert(t, raw);
          } else if (raw is Map) {
            await txn.insert(t, Map<String, dynamic>.from(raw));
          }
        }
      }
    });

    await _ensureV3Tables(db);
    currentUser = null;
  }

  Future<void> createRepairTicket({
    required String ticketCode,
    String serviceKind = 'hardware',
    required String customerName,
    required String customerPhone,
    required String deviceInfo,
    String passcode = '',
    required String issue,
    String technicianName = '',
    required double partsCost,
    required double laborCost,
    double discount = 0,
    required double paidDeposit,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    await db.insert('repairs', {
      'ticketCode': ticketCode,
      'serviceKind': serviceKind,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'deviceInfo': deviceInfo,
      'passcode': passcode,
      'issue': issue,
      'diagnosis': '',
      'technicianName': technicianName,
      'partsCost': partsCost,
      'laborCost': laborCost,
      'discount': discount,
      'paidDeposit': paidDeposit,
      'status': 'checking',
      'createdAt': now,
    });

    if (paidDeposit > 0) {
      final daily = await getAccountByType('daily_cash');
      final rev = await getAccountByType('revenue');
      if (daily?.id != null && rev?.id != null) {
        await postDoubleEntry(
          debitAccountId: daily!.id!,
          creditAccountId: rev!.id!,
          amount: paidDeposit,
          referenceType: 'repair_deposit',
          referenceId: ticketCode,
          description: 'عربون صيانة ($deviceInfo - $customerName) • $ticketCode',
          customDate: now,
        );
      }
    }
  }

  Future<void> updateRepairDetails({
    required int id,
    required String status,
    required String technicianName,
    required double partsCost,
    required double laborCost,
    required double discount,
    required String diagnosis,
    bool collectRemainingOnDelivery = false,
  }) async {
    final db = await database;
    final rows = await db.query('repairs', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return;
    final t = rows.first;
    final prevStatus = t['status'] as String? ?? 'checking';
    final paidDeposit = ((t['paidDeposit'] as num?) ?? 0).toDouble();
    final netTotal = (partsCost + laborCost - discount).clamp(0.0, double.infinity);
    final remaining = (netTotal - paidDeposit).clamp(0.0, double.infinity);

    await db.update(
      'repairs',
      {
        'status': status,
        'technicianName': technicianName,
        'partsCost': partsCost,
        'laborCost': laborCost,
        'discount': discount,
        'diagnosis': diagnosis,
      },
      where: 'id = ?',
      whereArgs: [id],
    );

    if (status == 'delivered' && prevStatus != 'delivered' && collectRemainingOnDelivery && remaining > 0) {
      final daily = await getAccountByType('daily_cash');
      final rev = await getAccountByType('revenue');
      if (daily?.id != null && rev?.id != null) {
        await postDoubleEntry(
          debitAccountId: daily!.id!,
          creditAccountId: rev!.id!,
          amount: remaining,
          referenceType: 'repair_delivery',
          referenceId: t['ticketCode'] as String,
          description: 'تحصيل باقي أجور صيانة (${t['deviceInfo']} - ${t['customerName']}) • ${t['ticketCode']}',
        );
      }
    }
  }

  Future<void> updateRepairStatus(int id, String status) async {
    final db = await database;
    await db.update('repairs', {'status': status}, where: 'id = ?', whereArgs: [id]);
  }
}
