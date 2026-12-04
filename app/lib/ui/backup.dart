import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../engine/android_core.dart';
import '../engine/core_api.dart';
import '../engine/core_controller.dart';
import '../engine/models.dart';
import '../l10n/app_localizations.dart';
import 'widgets.dart';

/// A backup file: the core's data folder (accounts and settings) as a zip
/// file, encrypted by the core with a passphrase the user chooses (POST
/// /api/backup/export): it holds the accounts' sign-in, so it is never saved
/// readable. Older backups, plain zip files, are still taken in (POST
/// /api/backup/inspect and /import); the app only saves and opens the file.
const _backupFiles = XTypeGroup(
  label: 'ArshiaVPN backup',
  extensions: ['avpnbackup', 'zip'],
  mimeTypes: [
    'application/octet-stream',
    'application/zip',
    'application/x-zip-compressed',
  ],
);

/// The shortest passphrase the core takes (backupcrypt.go).
const _minPassphrase = 8;

/// The words of the passphrase dialogs, in Persian or English.
String _t(BuildContext context, String en, String fa) =>
    Localizations.localeOf(context).languageCode == 'fa' ? fa : en;

/// The accounts page's "more" button, beside Add account: save a backup,
/// or add the accounts of one.
class BackupMenuButton extends StatelessWidget {
  const BackupMenuButton({super.key, required this.core});

  final CoreController core;

  Future<void> _export(BuildContext context) async {
    final api = core.api;
    if (api == null) return;
    final l = AppLocalizations.of(context);
    final passphrase = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _PassphraseDialog(confirm: true),
    );
    if (passphrase == null || !context.mounted) return;
    String? saved;
    await runShowingErrors(context, () async {
      final file = await api.exportBackup(passphrase);
      saved = await _save(file.name, file.bytes);
    });
    if (saved != null && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.backupSaved(saved!))));
    }
  }

  Future<void> _import(BuildContext context) async {
    final api = core.api;
    if (api == null) return;
    final l = AppLocalizations.of(context);
    Uint8List? zip;
    await runShowingErrors(context, () async {
      zip = await _open();
    });
    if (zip == null || !context.mounted) return;
    // An encrypted backup needs its passphrase; asked again when wrong.
    var passphrase = '';
    BackupContents? contents;
    String? wrong;
    while (contents == null) {
      if (CoreApi.isEncryptedBackup(zip!)) {
        final typed = await showDialog<String>(
          context: context,
          builder: (context) =>
              _PassphraseDialog(confirm: false, error: wrong),
        );
        if (typed == null || !context.mounted) return;
        passphrase = typed;
      }
      var retry = false;
      final ok = await runShowingErrors(context, () async {
        try {
          contents = await api.inspectBackup(zip!, passphrase: passphrase);
        } on CoreApiException catch (e) {
          if (e.statusCode != CoreApi.backupPassphraseStatus ||
              !CoreApi.isEncryptedBackup(zip!)) {
            rethrow;
          }
          wrong = e.message;
          retry = true;
        }
      });
      if (!context.mounted) return;
      if (retry) continue;
      if (!ok || contents == null) return;
    }
    if (!context.mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => _ImportDialog(contents: contents!),
    );
    if (go != true || !context.mounted) return;
    BackupImported? done;
    await runShowingErrors(context, () async {
      done = await api.importBackup(zip!, passphrase: passphrase);
      await core.refresh(accountsToo: true);
    });
    if (done != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.backupImported(done!.added + done!.updated))),
      );
    }
  }

  /// Saves the file where the user picks; its name, or null when the
  /// user backed out.
  static Future<String?> _save(String name, Uint8List bytes) async {
    try {
      if (Platform.isAndroid) {
        return await AndroidCore.saveFile(
          name,
          bytes,
          mime: 'application/octet-stream',
        );
      }
      final location = await getSaveLocation(
        suggestedName: name,
        acceptedTypeGroups: const [_backupFiles],
      );
      if (location == null) return null;
      await File(location.path).writeAsBytes(bytes, flush: true);
      return location.path.split(Platform.pathSeparator).last;
    } on FileSystemException catch (e) {
      throw CoreApiException(0, e.message);
    }
  }

  /// The file the user picks, or null when the user backed out.
  static Future<Uint8List?> _open() async {
    // Android's own: file_selector reads as many bytes as the provider says
    // the file has, which is 0 for a file saved through it.
    if (Platform.isAndroid) {
      try {
        return await AndroidCore.openFile();
      } on PlatformException catch (e) {
        throw CoreApiException(0, e.message ?? e.code);
      }
    }
    final file = await openFile(acceptedTypeGroups: const [_backupFiles]);
    try {
      return await file?.readAsBytes();
    } on FileSystemException catch (e) {
      throw CoreApiException(0, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // The tooltip is Flutter's own "Show menu", in the app's language.
    return PopupMenuButton<bool>(
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (export) => export ? _export(context) : _import(context),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: true,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.save_alt_rounded),
            title: Text(l.backupExport),
          ),
        ),
        PopupMenuItem(
          value: false,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.file_open_outlined),
            title: Text(l.backupImport),
          ),
        ),
      ],
    );
  }
}

/// The accounts of a backup file, before they are added.
class _ImportDialog extends StatelessWidget {
  const _ImportDialog({required this.contents});

  final BackupContents contents;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l.backupImportTitle),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final a in contents.accounts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.account_circle_outlined),
                  // An email reads left to right in every language.
                  title: Text(a.email, textDirection: TextDirection.ltr),
                  subtitle: a.exists
                      ? Text(
                          l.backupAccountExists,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : null,
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l.backupImportAction),
        ),
      ],
    );
  }
}

/// Asks for a backup's passphrase. Saving ([confirm]) asks for it twice,
/// with a warning of what the file holds; opening asks once, with [error]
/// shown after a wrong one.
class _PassphraseDialog extends StatefulWidget {
  const _PassphraseDialog({required this.confirm, this.error});

  final bool confirm;
  final String? error;

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  bool _hidden = true;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _problem = widget.error;
  }

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _done() {
    final text = _first.text;
    if (widget.confirm) {
      if (text.runes.length < _minPassphrase) {
        setState(
          () => _problem = _t(
            context,
            'Use at least $_minPassphrase characters.',
            'دست‌کم $_minPassphrase نویسه بنویسید.',
          ),
        );
        return;
      }
      if (text != _second.text) {
        setState(
          () => _problem = _t(
            context,
            'The two passphrases differ.',
            'دو رمز یکی نیستند.',
          ),
        );
        return;
      }
    } else if (text.isEmpty) {
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    InputDecoration field(String label) => InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      suffixIcon: IconButton(
        icon: Icon(
          _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
        onPressed: () => setState(() => _hidden = !_hidden),
      ),
    );
    return AlertDialog(
      icon: Icon(widget.confirm ? Icons.lock_outline : Icons.lock_open_outlined),
      title: Text(
        widget.confirm
            ? _t(context, 'Encrypt the backup', 'رمزگذاری پشتیبان')
            : _t(context, 'Encrypted backup', 'پشتیبان رمزگذاری‌شده'),
      ),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.confirm) ...[
                Text(
                  _t(
                    context,
                    'This file signs in to your Mozilla accounts. Anyone who has it and its passphrase can use them. Choose a passphrase, keep the file private, and do not send the passphrase with it. Without the passphrase the backup cannot be opened, not even by you.',
                    'این فایل با حساب‌های موزیلای شما وارد می‌شود. هر کس فایل و رمز آن را داشته باشد می‌تواند از حساب‌ها استفاده کند. یک رمز انتخاب کنید، فایل را خصوصی نگه دارید و رمز را همراه آن نفرستید. بدون رمز، پشتیبان باز نمی‌شود؛ حتی برای خود شما.',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
                const SizedBox(height: 16),
              ] else ...[
                Text(
                  _t(
                    context,
                    'Enter the passphrase this backup was saved with.',
                    'رمزی را که پشتیبان با آن ذخیره شد وارد کنید.',
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: _first,
                autofocus: true,
                obscureText: _hidden,
                autocorrect: false,
                enableSuggestions: false,
                textDirection: TextDirection.ltr,
                decoration: field(_t(context, 'Passphrase', 'رمز')),
                onSubmitted: (_) {
                  if (!widget.confirm) _done();
                },
              ),
              if (widget.confirm) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _second,
                  obscureText: _hidden,
                  autocorrect: false,
                  enableSuggestions: false,
                  textDirection: TextDirection.ltr,
                  decoration: field(
                    _t(context, 'Passphrase again', 'تکرار رمز'),
                  ),
                  onSubmitted: (_) => _done(),
                ),
              ],
              if (_problem != null) ...[
                const SizedBox(height: 12),
                Text(
                  _problem!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: _done,
          child: Text(
            widget.confirm
                ? l.backupExport
                : _t(context, 'Open', 'باز کردن'),
          ),
        ),
      ],
    );
  }
}
