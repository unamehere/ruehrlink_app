import 'package:material_ui/material_ui.dart';

import '../../core/models/models.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme.dart';
import '../../ui/zutat_icons.dart';
import 'recipe_library.dart';
import 'weigh_step_slot.dart';

/// Waage für alle Wiegezutaten eines Schritts, eine nach der anderen: „Zutat 2 von 4“, die Waage
/// für die gezeigte Zutat (Key = Index → eigene Tara) und eine kleine Liste mit Haken. Weiter
/// geht es über den Hauptknopf der Seite; Antippen in der Liste springt zu einer Zutat.
class WiegeSequenz extends StatelessWidget {
  const WiegeSequenz({
    super.key,
    required this.ingredients,
    required this.current,
    required this.done,
    required this.onReached,
    this.onSettled,
    required this.onSelect,
    required this.onToggle,
  });

  final List<Ingredient> ingredients;
  final int current;
  final Set<int> done;
  final ValueChanged<int> onReached;
  final ValueChanged<int>? onSettled;
  final ValueChanged<int> onSelect;

  /// Haken von Hand setzen/wegnehmen (z. B. ohne Waage abgewogen).
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final n = ingredients.length;
    final alle = List.generate(n, done.contains).every((d) => d);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (n > 1)
          // ‹ Zutat 2 von 4 › – vor und zurück, auch zu schon gewogenen Zutaten.
          Padding(
            padding: const EdgeInsets.only(bottom: Tokens.s),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: l10n.cookWeighPrev,
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: current > 0 ? () => onSelect(current - 1) : null,
                ),
                Flexible(
                  child: Text(
                    l10n.cookWeighProgress(current + 1, n),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: l10n.cookWeighNext,
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: current < n - 1
                      ? () => onSelect(current + 1)
                      : null,
                ),
              ],
            ),
          ),
        if (ingredients[current].grams != null)
          WeighStepSlot(
            key: ValueKey(current),
            ingredient: ingredients[current],
            onReached: () => onReached(current),
            onSettled: onSettled == null ? null : () => onSettled!(current),
          )
        else
          _AddCard(
            key: ValueKey(current),
            ingredient: ingredients[current],
            done: done.contains(current),
          ),
        if (n > 1) ...[
          const SizedBox(height: Tokens.s),
          for (final (i, z) in ingredients.indexed)
            InkWell(
              borderRadius: BorderRadius.circular(Tokens.radius),
              onTap: i == current ? null : () => onSelect(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                child: Row(
                  children: [
                    // Antippen = abhaken / wieder offen (eigene, große Tippfläche).
                    Semantics(
                      checked: done.contains(i),
                      child: InkResponse(
                        radius: 24,
                        onTap: () => onToggle(i),
                        child: Tooltip(
                          message: done.contains(i)
                              ? l10n.cookWeighUntick
                              : l10n.cookWeighTick,
                          child: SizedBox.square(
                            dimension: 40,
                            child: Icon(
                              done.contains(i)
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 26,
                              color: done.contains(i)
                                  ? const Color(0xFF2E7D32)
                                  : i == current
                                  ? Tokens.glow
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: Tokens.s),
                    Expanded(
                      child: Text(
                        weighText(context.l10n, z),
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: i == current ? FontWeight.w600 : null,
                          color: i == current ? null : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (alle) ...[
            const SizedBox(height: Tokens.s),
            Text(
              l10n.cookWeighAllDone,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
          ],
        ],
      ],
    );
  }
}

/// Zutat ohne Waage („2 Eier“, „1 Prise Salz“): groß anzeigen, abgehakt wird mit dem Hauptknopf
/// oder dem Kreis in der Liste.
class _AddCard extends StatelessWidget {
  const _AddCard({super.key, required this.ingredient, required this.done});

  final Ingredient ingredient;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Tokens.l),
        child: Column(
          children: [
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                if (ZutatIcons.forName(ingredient.name) != null)
                  ZutatIcon(ingredient.name, size: 96)
                else
                  Icon(
                    Icons.add_circle_outline_rounded,
                    size: 80,
                    color: scheme.onSurfaceVariant,
                  ),
                if (done)
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 36,
                    color: Color(0xFF2E7D32),
                  ),
              ],
            ),
            const SizedBox(height: Tokens.m),
            Text(
              l10n.cookAddTarget(ingredientText(context.l10n, ingredient, 1)),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: Tokens.s),
            Text(
              l10n.cookAddHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
