import 'package:flutter/widgets.dart';

import '../../../data/db/database.dart';

bool isArabic(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'ar';

/// A lookup's label in the current language.
String lookupLabel(BuildContext context, Lookup l) =>
    isArabic(context) ? l.labelAr : l.labelEn;

/// Picks the Arabic or English text of a joined label pair.
String? pickLabel(BuildContext context, String? en, String? ar) =>
    isArabic(context) ? (ar ?? en) : (en ?? ar);
