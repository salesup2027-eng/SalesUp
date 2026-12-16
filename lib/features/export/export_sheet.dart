import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../../data/repositories/settings_repository.dart';
import '../../l10n/gen/app_localizations.dart';

const xlsxMime =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Writes [bytes] to the app's cache folder and opens the Android share
/// sheet (WhatsApp, Gmail, Drive …). Nothing leaves the phone until the
/// user picks an app.
Future<void> shareXlsx({
  required Uint8List bytes,
  required String fileName,
  required String subject,
  Rect? origin,
}) async {
  final dir = await getTemporaryDirectory();
  final file = File(p.join(dir.path, fileName));
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(file.path, mimeType: xlsxMime, name: fileName)],
    fileNameOverrides: [fileName],
    subject: subject,
    sharePositionOrigin: origin,
  ));
}

/// Bottom sheet: header language, how many rows, Share button.
Future<void> showExportSheet(
  BuildContext context, {
  required String title,
  required String summary,
  required String fileName,
  required Future<Uint8List> Function(bool arabic) build,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _ExportSheet(
      title: title,
      summary: summary,
      fileName: fileName,
      build: build,
    ),
  );
}

class _ExportSheet extends ConsumerStatefulWidget {
  const _ExportSheet({
    required this.title,
    required this.summary,
    required this.fileName,
    required this.build,
  });

  final String title;
  final String summary;
  final String fileName;
  final Future<Uint8List> Function(bool arabic) build;

  @override
  ConsumerState<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<_ExportSheet> {
  String? _language;
  bool _busy = false;

  Future<void> _share(String language) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final box = context.findRenderObject() as RenderBox?;
    setState(() => _busy = true);
    try {
      await ref
          .read(settingsRepositoryProvider)
          .set(SettingKeys.exportLanguage, language);
      final bytes = await widget.build(language == 'ar');
      await shareXlsx(
        bytes: bytes,
        fileName: widget.fileName,
        subject: widget.fileName,
        origin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
      navigator.pop();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.exportFailed('$e'))));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider).value;
    final language = _language ?? settings?.exportLanguage ?? 'en';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
            Space.lg, 0, Space.lg, Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const MintIconTile(icon: Icons.table_view_outlined, size: 40),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(widget.title, style: theme.textTheme.titleLarge),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            Text(widget.summary, style: theme.textTheme.bodyMedium),
            const SizedBox(height: Space.lg),
            Text(l.exportHeaders, style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.sm),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'en', label: Text(l.english)),
                ButtonSegment(value: 'ar', label: Text(l.arabic)),
              ],
              selected: {language},
              onSelectionChanged: (v) => setState(() => _language = v.first),
            ),
            const SizedBox(height: Space.lg),
            Text(
              l.exportShareHint,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: Space.md),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _share(language),
                icon: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.share_outlined),
                label: Text(l.exportShare),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
