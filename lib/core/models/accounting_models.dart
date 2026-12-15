class AccountModel {
  final int? id;
  final String name;
  final String code;
  final String type; // daily_cash, main_cash, bank, customer, supplier, expense, revenue
  final double openingBalance;
  final bool openingIsDebit; // true = مدين (له/أصل), false = دائن (عليه/التزام)
  final double currentBalance; // موجب = مدين لك، سالب = دائن لك

  AccountModel({
    this.id,
    required this.name,
    required this.code,
    required this.type,
    this.openingBalance = 0,
    this.openingIsDebit = true,
    this.currentBalance = 0,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'code': code,
        'type': type,
        'openingBalance': openingBalance,
        'openingIsDebit': openingIsDebit ? 1 : 0,
        'currentBalance': currentBalance,
      };

  factory AccountModel.fromMap(Map<String, dynamic> m) => AccountModel(
        id: m['id'] as int?,
        name: m['name'] as String,
        code: m['code'] as String? ?? '',
        type: m['type'] as String,
        openingBalance: (m['openingBalance'] as num?)?.toDouble() ?? 0.0,
        openingIsDebit: ((m['openingIsDebit'] as int?) ?? 1) == 1,
        currentBalance: (m['currentBalance'] as num?)?.toDouble() ?? 0.0,
      );
}

class LedgerEntryModel {
  final int? id;
  final int accountId;
  final String referenceType; // sale, purchase, receipt, payment, transfer, repair, adjustment
  final String referenceId;
  final String description;
  final double debit;
  final double credit;
  final String createdAt;

  LedgerEntryModel({
    this.id,
    required this.accountId,
    required this.referenceType,
    required this.referenceId,
    required this.description,
    this.debit = 0,
    this.credit = 0,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'accountId': accountId,
        'referenceType': referenceType,
        'referenceId': referenceId,
        'description': description,
        'debit': debit,
        'credit': credit,
        'createdAt': createdAt,
      };

  factory LedgerEntryModel.fromMap(Map<String, dynamic> m) => LedgerEntryModel(
        id: m['id'] as int?,
        accountId: m['accountId'] as int,
        referenceType: m['referenceType'] as String,
        referenceId: m['referenceId'] as String,
        description: m['description'] as String,
        debit: (m['debit'] as num?)?.toDouble() ?? 0.0,
        credit: (m['credit'] as num?)?.toDouble() ?? 0.0,
        createdAt: m['createdAt'] as String,
      );
}

class ProductModel {
  final int? id;
  final String sku;
  final String name;
  final String category;
  final String barcode;
  final double buyPrice;
  final double sellPrice;
  final int stock;
  final int minStock;

  ProductModel({
    this.id,
    required this.sku,
    required this.name,
    required this.category,
    this.barcode = '',
    required this.buyPrice,
    required this.sellPrice,
    required this.stock,
    this.minStock = 3,
  });

  bool get isLowStock => stock <= minStock;

  Map<String, dynamic> toMap() => {
        'id': id,
        'sku': sku,
        'name': name,
        'category': category,
        'barcode': barcode,
        'buyPrice': buyPrice,
        'sellPrice': sellPrice,
        'stock': stock,
        'minStock': minStock,
      };

  factory ProductModel.fromMap(Map<String, dynamic> m) => ProductModel(
        id: m['id'] as int?,
        sku: m['sku'] as String? ?? '',
        name: m['name'] as String,
        category: m['category'] as String? ?? 'عام',
        barcode: m['barcode'] as String? ?? '',
        buyPrice: (m['buyPrice'] as num?)?.toDouble() ?? 0.0,
        sellPrice: (m['sellPrice'] as num?)?.toDouble() ?? 0.0,
        stock: (m['stock'] as int?) ?? 0,
        minStock: (m['minStock'] as int?) ?? 3,
      );
}
