import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/models.dart';
import '../../l10n/l10n.dart';
import '../../ui/layout.dart';
import '../../ui/theme.dart';
import '../../ui/zutat_icons.dart';
import '../waage/menge_erfassen.dart';
import 'recipe_library.dart';

/// „Ich habe nur 350 g Mehl“: Zutat eines Rezepts mit der vorhandenen Menge.
class Ausgangsmenge {
  const Ausgangsmenge(this.zutat, this.menge);

  /// Zutat mit der Menge aus dem Rezept (> 0).
  final Ingredient zutat;

  /// Vorhandene Menge in der Einheit der Zutat.
  final double menge;

  /// Faktor für alle Mengen des Rezepts.
  double get faktor => menge / zutat.amount;

  /// „350 g Mehl“ – genau wie eingegeben, nicht gerundet wie [ingredientText].
  String text(AppLocalizations l10n) => [
    NumberFormat('0.###', l10n.localeName).format(menge),
    if (zutat.unit.isNotEmpty) einheitText(l10n, zutat.unit),
    zutat.name,
  ].join(' ');
}

/// Zutat wählen, dann ihre Menge wiegen oder eintippen. Schließt sich mit der [Ausgangsmenge].
class AusgangsmengePage extends StatefulWidget {
  const AusgangsmengePage({super.key, required this.zutaten});

  final List<Ingredient> zutaten;

  @override
  State<AusgangsmengePage> createState() => _AusgangsmengePageState();
}

class _AusgangsmengePageState extends State<AusgangsmengePage> {
  Ingredient? _zutat;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final z = _zutat;
    return PopScope(
      canPop: z == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _zutat = null);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.recipeByIngredient)),
        body: z == null ? _auswahl(context) : _menge(context, z),
      ),
    );
  }

  Widget _auswahl(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return AdaptivePage(
      primary: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.recipeByIngredientQuestion,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: Tokens.s),
          Text(
            l10n.recipeByIngredientHint,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Tokens.m),
          for (final i in widget.zutaten)
            if (i.amount > 0)
              Card(
                child: ListTile(
                  leading: ZutatIcon(i.name),
                  title: Text(
                    ingredientText(l10n, i, 1),
                    style: theme.textTheme.titleMedium,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => setState(() => _zutat = i),
                ),
              ),
        ],
      ),
    );
  }

  Widget _menge(BuildContext context, Ingredient z) {
    final l10n = context.l10n;
    final gramm = z.grams;
    return MengeErfassenSeite(
      titel: l10n.recipeByIngredientAmount(z.name),
      detail: l10n.recipeByIngredientWeigh,
      einheit: einheitText(l10n, z.unit),
      grammJeEinheit: gramm == null ? null : gramm / z.amount,
      // Ein Zwanzigstel bis zum Zwanzigfachen des Rezepts – fängt Vertipper ab.
      min: z.amount / 20,
      max: z.amount * 20,
      onFertig: (m, {required gewogen}) {
        // canPop ist hier false (Zurück führt zur Auswahl), `pop` mit Ergebnis geht trotzdem.
        Navigator.of(context).pop(Ausgangsmenge(z, m));
      },
    );
  }
}
