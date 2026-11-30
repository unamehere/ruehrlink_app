import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/l10n.dart';
import '../../ui/layout.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/big_button.dart';
import '../../ui/widgets/hint_card.dart';
import '../rezepte/bibliothek_sicherung.dart';
import '../rezepte/recipe_library.dart';

/// Datei teilen (austauschbar für Tests).
final sicherungTeilenProvider = Provider<Future<void> Function(String name, Uint8List bytes)>(
  (ref) => (name, bytes) async {
    final dir = await Directory('${(await getTemporaryDirectory()).path}/sicherung').create(recursive: true);
    for (final f in dir.listSync().whereType<File>()) {
      try {
        f.deleteSync();
      } on FileSystemException {
        // egal
      }
    }
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: sicherungMime)], subject: name));
  },
);

/// Datei wählen (austauschbar für Tests): Bytes oder `null` (abgebrochen).
final sicherungWaehlenProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    final f = await openFile(); // ohne Filter – Android kennt die Endung nicht
    if (f == null) return null;
    if (await f.length() > sicherungMaxBytes) throw const SicherungException(SicherungFehler.zuGross);
    return f.readAsBytes();
  },
);

/// Mehr → „Rezepte sichern“: ganze Bibliothek als Datei sichern und wieder einspielen (bf-002).
class SicherungPage extends ConsumerStatefulWidget {
  const SicherungPage({super.key});

  @override
  ConsumerState<SicherungPage> createState() => _SicherungPageState();
}

class _SicherungPageState extends ConsumerState<SicherungPage> {
  bool _laeuft = false;

  Future<void> _sichern() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _laeuft = true);
    try {
      final lib = ref.read(recipeLibraryProvider);
      final s = await erzeugeSicherung(
        lib.sorted,
        (sha) => ref.read(recipePhotoProvider(sha).future).catchError((Object _) => null),
      );
      await ref.read(sicherungTeilenProvider)(sicherungDateiName(DateTime.now()), s.bytes);
      if (s.fehlendeFotos > 0) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.backupMissingPhotos(s.fehlendeFotos))));
      }
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.backupFailed)));
    } finally {
      if (mounted) setState(() => _laeuft = false);
    }
  }

  Future<void> _einspielen() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final GeleseneSicherung s;
    try {
      final bytes = await ref.read(sicherungWaehlenProvider)();
      if (bytes == null) return;
      s = leseSicherung(bytes);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.backupUnreadable)));
      return;
    }
    if (!mounted) return;
    await ref.read(recipeLibraryProvider.notifier).sync();
    final (neu, vorhanden) = s.vergleiche(ref.read(recipeLibraryProvider).recipes.keys);
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.backupImportTitle),
        content: Text(
          [
            l10n.backupImportNew(neu),
            if (vorhanden > 0) l10n.backupImportExisting(vorhanden),
            if (s.uebersprungen > 0) l10n.backupImportBroken(s.uebersprungen),
          ].join('\n'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          FilledButton(
            onPressed: neu == 0 ? null : () => Navigator.pop(context, true),
            child: Text(l10n.backupImportConfirm),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _laeuft = true);
    try {
      final e = await ref.read(recipeLibraryProvider.notifier).uebernehmeAlle(s.rezepte, fotos: s.fotos);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            [
              l10n.libTakenOver(e.angelegt),
              if (e.vorhanden > 0) l10n.libAlreadyThere(e.vorhanden),
              if (e.ohneFoto > 0) l10n.libWithoutPhoto(e.ohneFoto),
        if (e.abgelehnt > 0) l10n.libRejected(e.abgelehnt),
              if (e.rest.isNotEmpty) l10n.libRestLater(e.rest.length),
            ].join(' · '),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _laeuft = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final anzahl = ref.watch(recipeLibraryProvider).recipes.length;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.backupTitle)),
      body: AdaptivePage(
        primary: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HintCard(icon: Icons.inventory_2_outlined, text: l10n.backupIntro, detail: l10n.backupIntroDetail),
            const SizedBox(height: Tokens.l),
            BigButton(
              label: l10n.backupCreate(anzahl),
              icon: Icons.ios_share_rounded,
              onPressed: _laeuft || anzahl == 0 ? null : _sichern,
            ),
            const SizedBox(height: Tokens.m),
            BigButton(
              label: l10n.backupImport,
              icon: Icons.file_open_outlined,
              kind: BigButtonKind.secondary,
              onPressed: _laeuft ? null : _einspielen,
            ),
            if (_laeuft) ...[
              const SizedBox(height: Tokens.l),
              const Center(child: CircularProgressIndicator()),
            ],
          ],
        ),
      ),
    );
  }
}
