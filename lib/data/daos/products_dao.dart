import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/customer_code.dart';
import '../../core/ids.dart';
import '../db/database.dart';

/// Relation of a customer to a product.
abstract final class ProductRelation {
  static const interest = 'interest';
  static const owned = 'owned';
}

/// Product codes: P-0001 …
const productCodePrefix = 'P-';
const productCodeDigits = 4;

/// Search + category filter for the products list.
class ProductFilter {
  const ProductFilter({this.search = '', this.categoryId, this.activeOnly = false});

  final String search;

  /// null = all categories.
  final String? categoryId;

  /// Only products offered now (customer product picker).
  final bool activeOnly;

  ProductFilter copyWith({String? search, String? Function()? categoryId}) =>
      ProductFilter(
        search: search ?? this.search,
        categoryId: categoryId != null ? categoryId() : this.categoryId,
        activeOnly: activeOnly,
      );
}

/// Fields typed on the product form.
class ProductDraft {
  const ProductDraft({
    required this.name,
    this.nameAlt,
    this.categoryId,
    this.brand,
    this.model,
    this.priceSdg,
    this.priceUsd,
    this.stockQty,
    this.notes,
    this.active = true,
  });

  final String name;
  final String? nameAlt;
  final String? categoryId;
  final String? brand;
  final String? model;
  final double? priceSdg;
  final double? priceUsd;
  final double? stockQty;
  final String? notes;
  final bool active;
}

/// A product row with its category name and how many customers use it.
class ProductListItem {
  const ProductListItem({
    required this.product,
    this.categoryEn,
    this.categoryAr,
    this.interestedCount = 0,
    this.ownedCount = 0,
  });

  final Product product;
  final String? categoryEn;
  final String? categoryAr;

  /// Customers interested in it.
  final int interestedCount;

  /// Units owned by customers (sum of quantities).
  final double ownedCount;
}

/// A product linked to a customer, for the customer's Products section.
class CustomerProductItem {
  const CustomerProductItem({
    required this.link,
    required this.product,
    this.categoryEn,
    this.categoryAr,
  });

  final CustomerProduct link;
  final Product product;
  final String? categoryEn;
  final String? categoryAr;
}

/// A customer linked to a product, for the product's Customers section.
class ProductCustomerItem {
  const ProductCustomerItem({
    required this.link,
    required this.customerName,
    required this.customerCode,
  });

  final CustomerProduct link;
  final String customerName;
  final String customerCode;
}

String? _blankToNull(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

class ProductsDao {
  ProductsDao(this.db);
  final AppDatabase db;

  static const _escape = r"ESCAPE '\'";

  Stream<List<ProductListItem>> watchList(ProductFilter filter) {
    final where = <String>['p.deleted_at IS NULL'];
    final vars = <Variable<Object>>[];
    final q = filter.search.trim().toLowerCase();
    if (q.isNotEmpty) {
      final like = '%${escapeLike(q)}%';
      final cols = [
        'LOWER(p.name)',
        "LOWER(IFNULL(p.name_alt, ''))",
        'LOWER(p.code)',
        "LOWER(IFNULL(p.brand, ''))",
        "LOWER(IFNULL(p.model, ''))",
      ];
      where.add('(${cols.map((c) => '$c LIKE ? $_escape').join(' OR ')})');
      for (var i = 0; i < cols.length; i++) {
        vars.add(Variable.withString(like));
      }
    }
    if (filter.categoryId != null) {
      where.add('p.category_id = ?');
      vars.add(Variable.withString(filter.categoryId!));
    }
    if (filter.activeOnly) where.add('p.active = 1');

    final sql = '''
SELECT p.*, l.label_en AS cat_en, l.label_ar AS cat_ar,
  (SELECT COUNT(DISTINCT cp.customer_id) FROM customer_products cp
     JOIN customers c ON c.id = cp.customer_id AND c.deleted_at IS NULL
   WHERE cp.product_id = p.id AND cp.deleted_at IS NULL
     AND cp.relation = 'interest') AS n_interest,
  (SELECT IFNULL(SUM(cp.qty), 0) FROM customer_products cp
     JOIN customers c ON c.id = cp.customer_id AND c.deleted_at IS NULL
   WHERE cp.product_id = p.id AND cp.deleted_at IS NULL
     AND cp.relation = 'owned') AS n_owned
FROM products p
LEFT JOIN lookups l ON l.id = p.category_id
WHERE ${where.join(' AND ')}
ORDER BY p.active DESC, l.sort, LOWER(p.name)
''';
    return db
        .customSelect(sql,
            variables: vars,
            readsFrom: {db.products, db.lookups, db.customerProducts, db.customers})
        .watch()
        .map((rows) => [
              for (final r in rows)
                ProductListItem(
                  product: db.products.map(r.data),
                  categoryEn: r.readNullable<String>('cat_en'),
                  categoryAr: r.readNullable<String>('cat_ar'),
                  interestedCount: r.read<int>('n_interest'),
                  ownedCount: r.read<double>('n_owned'),
                ),
            ]);
  }

  /// Every product (deleted ones excluded), for Excel export.
  Future<List<ProductListItem>> list(ProductFilter filter) =>
      watchList(filter).first;

  Future<Product?> getById(String id) =>
      (db.select(db.products)..where((p) => p.id.equals(id))).getSingleOrNull();

  ProductsCompanion _companion(ProductDraft d) => ProductsCompanion(
        name: Value(d.name.trim()),
        nameAlt: Value(_blankToNull(d.nameAlt)),
        categoryId: Value(d.categoryId),
        brand: Value(_blankToNull(d.brand)),
        model: Value(_blankToNull(d.model)),
        priceSdg: Value(d.priceSdg),
        priceUsd: Value(d.priceUsd),
        stockQty: Value(d.stockQty),
        notes: Value(_blankToNull(d.notes)),
        active: Value(d.active),
      );

  /// Creates a product with the next code (P-0001 …). Codes of deleted
  /// products are never reused.
  Future<Product> insert(ProductDraft d) {
    return db.transaction(() async {
      final existing = await db
          .customSelect('SELECT code FROM products WHERE code LIKE ? $_escape',
              variables: [
                Variable.withString('${escapeLike(productCodePrefix)}%')
              ])
          .map((r) => r.read<String>('code'))
          .get();
      final code = formatCustomerCode(
          productCodePrefix,
          nextCustomerSequence(existing, productCodePrefix),
          productCodeDigits);
      final id = newId();
      await db.into(db.products).insert(
          _companion(d).copyWith(id: Value(id), code: Value(code)));
      return (await getById(id))!;
    });
  }

  Future<void> update(String id, ProductDraft d) =>
      (db.update(db.products)..where((p) => p.id.equals(id))).write(
        _companion(d).copyWith(
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  Future<void> softDelete(String id) =>
      (db.update(db.products)..where((p) => p.id.equals(id))).write(
        ProductsCompanion(
          deletedAt: Value(nowUtcIso()),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  Future<void> restore(String id) =>
      (db.update(db.products)..where((p) => p.id.equals(id))).write(
        ProductsCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  // ---- Customer ⇄ product links ----

  /// Products of one customer (interested first, then owned), deleted
  /// products included so the history stays visible.
  Stream<List<CustomerProductItem>> watchForCustomer(String customerId) {
    final q = db.select(db.customerProducts).join([
      innerJoin(db.products, db.products.id.equalsExp(db.customerProducts.productId)),
      leftOuterJoin(db.lookups, db.lookups.id.equalsExp(db.products.categoryId)),
    ])
      ..where(db.customerProducts.customerId.equals(customerId) &
          db.customerProducts.deletedAt.isNull())
      ..orderBy([
        OrderingTerm.desc(db.customerProducts.relation),
        OrderingTerm.asc(db.customerProducts.createdAt),
      ]);
    return q.watch().map((rows) => [
          for (final r in rows)
            CustomerProductItem(
              link: r.readTable(db.customerProducts),
              product: r.readTable(db.products),
              categoryEn: r.readTableOrNull(db.lookups)?.labelEn,
              categoryAr: r.readTableOrNull(db.lookups)?.labelAr,
            ),
        ]);
  }

  /// Customers linked to one product.
  Stream<List<ProductCustomerItem>> watchForProduct(String productId) {
    final q = db.select(db.customerProducts).join([
      innerJoin(db.customers, db.customers.id.equalsExp(db.customerProducts.customerId)),
    ])
      ..where(db.customerProducts.productId.equals(productId) &
          db.customerProducts.deletedAt.isNull() &
          db.customers.deletedAt.isNull())
      ..orderBy([
        OrderingTerm.asc(db.customerProducts.relation),
        OrderingTerm.asc(db.customers.name),
      ]);
    return q.watch().map((rows) => [
          for (final r in rows)
            ProductCustomerItem(
              link: r.readTable(db.customerProducts),
              customerName: r.readTable(db.customers).name,
              customerCode: r.readTable(db.customers).code,
            ),
        ]);
  }

  /// Every customer ⇄ product link of customers that are not deleted
  /// (Excel workbook export), as (link, product, customer code, name).
  Future<List<(CustomerProduct, Product, String, String)>> allLinks() async {
    final q = db.select(db.customerProducts).join([
      innerJoin(db.products, db.products.id.equalsExp(db.customerProducts.productId)),
      innerJoin(db.customers, db.customers.id.equalsExp(db.customerProducts.customerId)),
    ])
      ..where(db.customerProducts.deletedAt.isNull() &
          db.customers.deletedAt.isNull())
      ..orderBy([
        OrderingTerm.asc(db.customers.code),
        OrderingTerm.desc(db.customerProducts.relation),
        OrderingTerm.asc(db.products.code),
      ]);
    return [
      for (final r in await q.get())
        (
          r.readTable(db.customerProducts),
          r.readTable(db.products),
          r.readTable(db.customers).code,
          r.readTable(db.customers).name,
        ),
    ];
  }

  Future<String> addLink({
    required String customerId,
    required String productId,
    required String relation,
    double qty = 1,
    String? serialNo,
    String? purchaseDate,
    String? notes,
  }) async {
    final id = newId();
    await db.into(db.customerProducts).insert(CustomerProductsCompanion.insert(
          id: Value(id),
          customerId: customerId,
          productId: productId,
          relation: relation,
          qty: Value(qty),
          serialNo: Value(_blankToNull(serialNo)),
          purchaseDate: Value(_blankToNull(purchaseDate)),
          notes: Value(_blankToNull(notes)),
        ));
    return id;
  }

  Future<CustomerProduct?> getLink(String id) =>
      (db.select(db.customerProducts)..where((x) => x.id.equals(id)))
          .getSingleOrNull();

  Future<void> updateLink(
    String id, {
    required String relation,
    required double qty,
    String? serialNo,
    String? purchaseDate,
    String? notes,
  }) =>
      (db.update(db.customerProducts)..where((x) => x.id.equals(id))).write(
        CustomerProductsCompanion(
          relation: Value(relation),
          qty: Value(qty),
          serialNo: Value(_blankToNull(serialNo)),
          purchaseDate: Value(_blankToNull(purchaseDate)),
          notes: Value(_blankToNull(notes)),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  Future<void> removeLink(String id) =>
      (db.update(db.customerProducts)..where((x) => x.id.equals(id))).write(
        CustomerProductsCompanion(
          deletedAt: Value(nowUtcIso()),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  Future<void> restoreLink(String id) =>
      (db.update(db.customerProducts)..where((x) => x.id.equals(id))).write(
        CustomerProductsCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );
}
