import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/gen/app_localizations.dart';

/// `tel:` link for a stored E.164 phone (`+249912345678`).
Uri? callUri(String? e164) {
  if (e164 == null || e164.isEmpty) return null;
  return Uri(scheme: 'tel', path: e164);
}

/// WhatsApp chat link (`https://wa.me/249912345678`). Opens the WhatsApp app
/// when installed, otherwise the browser.
Uri? whatsAppUri(String? e164) {
  if (e164 == null || e164.isEmpty) return null;
  final digits = e164.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;
  return Uri.https('wa.me', '/$digits');
}

Future<void> _open(BuildContext context, Uri? uri, String appName) async {
  if (uri == null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final message = AppLocalizations.of(context).couldNotOpenApp(appName);
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok) {
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Opens the phone dialler (no CALL_PHONE permission needed).
Future<void> callCustomer(BuildContext context, String? e164) =>
    _open(context, callUri(e164), AppLocalizations.of(context).call);

Future<void> whatsAppCustomer(BuildContext context, String? e164) =>
    _open(context, whatsAppUri(e164), AppLocalizations.of(context).whatsApp);

/// Two compact round buttons (48 dp touch targets) for list rows.
class ContactActionButtons extends StatelessWidget {
  const ContactActionButtons({super.key, required this.phone});

  final String phone;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const ValueKey('action-call'),
          tooltip: l.call,
          icon: Icon(Icons.call, color: scheme.primary),
          onPressed: () => callCustomer(context, phone),
        ),
        IconButton(
          key: const ValueKey('action-whatsapp'),
          tooltip: l.whatsApp,
          icon: Icon(Icons.chat_outlined, color: scheme.primary),
          onPressed: () => whatsAppCustomer(context, phone),
        ),
      ],
    );
  }
}
