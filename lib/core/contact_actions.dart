import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/gen/app_localizations.dart';
import 'phone.dart';

/// `tel:` link for a stored phone (E.164, e.g. `+249912345678`).
/// Opens the dialer with the number filled in; the user presses call.
Uri? callUri(String? e164) {
  final d = digitsOnly(e164 ?? '');
  if (d.isEmpty) return null;
  return Uri(scheme: 'tel', path: '+$d');
}

/// WhatsApp chat link (`https://wa.me/249912345678`). Opens WhatsApp or
/// WhatsApp Business; falls back to the browser when neither is installed.
Uri? whatsAppUri(String? e164) {
  final d = digitsOnly(e164 ?? '');
  if (d.isEmpty) return null;
  return Uri.https('wa.me', '/$d');
}

Future<void> _open(BuildContext context, Uri? uri) async {
  if (uri == null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final message = AppLocalizations.of(context).cannotOpenApp;
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok) messenger?.showSnackBar(SnackBar(content: Text(message)));
}

Future<void> callPhone(BuildContext context, String? e164) =>
    _open(context, callUri(e164));

Future<void> openWhatsApp(BuildContext context, String? e164) =>
    _open(context, whatsAppUri(e164));

/// Two compact icon buttons: Call and WhatsApp. Nothing when there is no phone.
/// WhatsApp uses [whatsapp] when set, else [phone].
class ContactButtons extends StatelessWidget {
  const ContactButtons({super.key, required this.phone, this.whatsapp});

  final String? phone;
  final String? whatsapp;

  @override
  Widget build(BuildContext context) {
    final wa = (whatsapp?.isNotEmpty ?? false) ? whatsapp : phone;
    if ((phone == null || phone!.isEmpty) && wa == null) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context);
    final color = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (phone != null && phone!.isNotEmpty)
          IconButton(
            tooltip: l.callAction,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.call_outlined, color: color),
            onPressed: () => callPhone(context, phone),
          ),
        if (wa != null)
          IconButton(
            tooltip: l.whatsAppAction,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.chat_outlined, color: color),
            onPressed: () => openWhatsApp(context, wa),
          ),
      ],
    );
  }
}
