import 'package:intl/intl.dart';

import '../../../core/widgets.dart';
import '../../../data/daos/products_dao.dart';
import '../../../data/db/database.dart';

final _amount = NumberFormat('#,##0.##', 'en');

/// `1,250,000` (Western digits, kept left-to-right inside Arabic text).
String formatQty(double v) => ltr(_amount.format(v));

/// "1,250,000 SDG · 1,000 USD", or '' when no price is set.
String formatPrices(Product p) => [
      if (p.priceSdg != null) ltr('${_amount.format(p.priceSdg)} SDG'),
      if (p.priceUsd != null) ltr('${_amount.format(p.priceUsd)} USD'),
    ].join(' · ');

/// "Perkins · 100 kVA" (brand and model), or ''.
String brandModel(Product p) =>
    [?p.brand, ?p.model].where((s) => s.isNotEmpty).join(' · ');

String? categoryLabel(ProductListItem x, {required bool arabic}) =>
    arabic ? x.categoryAr : x.categoryEn;
