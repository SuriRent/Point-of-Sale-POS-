import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

class Product {
  final String id;
  final String name;
  final double price;
  final String? barcode;
  Product(this.id, this.name, this.price, [this.barcode]);
}

class CartLine {
  final Product product;
  int qty;
  CartLine(this.product, this.qty);
  double get total => product.price * qty;
}

class Db {
  static final Db instance = Db._();
  Db._();
  late Database _db;

  Future<void> init() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'pos.db'),
      version: 2,
      onCreate: (db, _) async {
        await db.execute(
            'CREATE TABLE products(id TEXT PRIMARY KEY, name TEXT NOT NULL, price REAL NOT NULL, barcode TEXT)');
        await db.execute('''CREATE TABLE sales(
          id TEXT PRIMARY KEY, total REAL NOT NULL, currency TEXT NOT NULL,
          sold_at TEXT NOT NULL, payload TEXT NOT NULL, synced INTEGER NOT NULL DEFAULT 0)''');
      },
      onUpgrade: (db, oldV, _) async {
        if (oldV < 2) await db.execute('ALTER TABLE products ADD COLUMN barcode TEXT');
      },
    );
  }

  Future<List<Product>> products() async {
    final rows = await _db.query('products', orderBy: 'name');
    return rows
        .map((r) => Product(r['id'] as String, r['name'] as String,
            (r['price'] as num).toDouble(), r['barcode'] as String?))
        .toList();
  }

  Future<void> addProduct(String name, double price, [String? barcode]) => _db.insert(
      'products', {'id': const Uuid().v4(), 'name': name, 'price': price, 'barcode': barcode});

  Future<void> deleteProduct(String id) =>
      _db.delete('products', where: 'id = ?', whereArgs: [id]);

  /// Slaat een verkoop lokaal op; de sync-wachtrij pakt hem later op.
  Future<void> saveSale(List<CartLine> lines, {String currency = 'SRD'}) async {
    final total = lines.fold<double>(0, (s, l) => s + l.total);
    final payload = jsonEncode(lines
        .map((l) => {
              'productId': l.product.id,
              'name': l.product.name,
              'price': l.product.price,
              'qty': l.qty,
            })
        .toList());
    await _db.insert('sales', {
      'id': const Uuid().v4(),
      'total': total,
      'currency': currency,
      'sold_at': DateTime.now().toUtc().toIso8601String(),
      'payload': payload,
      'synced': 0,
    });
  }

  Future<List<Map<String, Object?>>> unsyncedSales({int limit = 200}) =>
      _db.query('sales', where: 'synced = 0', orderBy: 'sold_at', limit: limit);

  Future<void> markSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    final marks = List.filled(ids.length, '?').join(',');
    await _db.rawUpdate('UPDATE sales SET synced = 1 WHERE id IN ($marks)', ids);
  }

  Future<int> unsyncedCount() async =>
      Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM sales WHERE synced = 0')) ?? 0;

  Future<double> todayTotal() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).toUtc().toIso8601String();
    final r = await _db.rawQuery('SELECT COALESCE(SUM(total),0) AS t FROM sales WHERE sold_at >= ?', [start]);
    return (r.first['t'] as num).toDouble();
  }
}
