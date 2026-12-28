import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/bridge_api.dart';
import '../../core/api/bridge_providers.dart';
import '../../core/models/models.dart';
import '../../l10n/l10n.dart';
import '../../ui/layout.dart';
import '../../ui/theme.dart';
import '../../ui/werkzeug.dart';
import '../../ui/widgets/big_button.dart';
import '../../ui/zutat_icons.dart';
import '../kochen/programs.dart';
import 'ausgangsmenge.dart';
import 'recipe_library.dart';
import 'recipe_widgets.dart';
import 'rezept_teilen.dart';

/// Rezeptseite: Foto, Portionen −/+, Zutaten (skaliert), Schritte, „Jetzt kochen“.
/// Breit (Tablet quer): Zutaten links, Schritte rechts.
class RecipePage extends ConsumerStatefulWidget {
  const RecipePage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<RecipePage> createState() => _RecipePageState();
}

class _RecipePageState extends ConsumerState<RecipePage> {
  int? _servings;

  /// Nach einer vorhandenen Zutat umgerechnet; geht vor [_servings].
  Ausgangsmenge? _ausgang;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final recipe = ref.watch(recipeProvider(widget.id));
    if (recipe == null) return _RecipeMissing(id: widget.id);
    final base = recipe.servings < 1 ? 1 : recipe.servings;
    final servings = _servings ?? base;
    final factor = _ausgang?.faktor ?? servings / base;
    final caps = ref.watch(bridgeInfoProvider).value?.readyCaps;
    final programs = ref.watch(bridgeProgramsProvider).value ?? const [];
    final mitIcons = ZutatIcon.irgendeins(
      recipe.ingredients.map((i) => i.name),
    );

    final primary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (recipe.photo != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(Tokens.radius),
            child: RecipeImage(recipe: recipe, aspectRatio: 16 / 10),
          ),
          const SizedBox(height: Tokens.m),
        ],
        Text(recipe.title, style: theme.textTheme.headlineMedium),
        const SizedBox(height: Tokens.s / 2),
        const Align(
          alignment: Alignment.centerLeft,
          child: RecipeSyncBadge(withText: true),
        ),
        if (recipe.tags.isNotEmpty) ...[
          const SizedBox(height: Tokens.s),
          Wrap(
            spacing: Tokens.s,
            runSpacing: Tokens.s,
            children: [
              for (final t in recipe.tags)
                Chip(label: Text(t), labelStyle: theme.textTheme.labelMedium),
            ],
          ),
        ],
        const SizedBox(height: Tokens.l),
        if (_ausgang case final a?)
          _AusgangKarte(
            text: a.text(l10n),
            portionen: portionenText(l10n, base, factor),
            onZurueck: () => setState(() => _ausgang = null),
          )
        else
          _ServingsStepper(
            servings: servings,
            onChanged: (v) => setState(() => _servings = v),
          ),
        if (recipe.ingredients.any((i) => i.amount > 0))
          TextButton.icon(
            onPressed: () => _umrechnen(recipe),
            icon: const Icon(Icons.scale_rounded),
            label: Text(l10n.recipeByIngredient),
          ),
        const SizedBox(height: Tokens.l),
        Text(l10n.recipeIngredients, style: theme.textTheme.headlineSmall),
        const SizedBox(height: Tokens.s),
        for (final i in recipe.ingredients)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                if (mitIcons) ...[
                  ZutatIcon(i.name, size: 36),
                  const SizedBox(width: Tokens.m),
                ],
                Expanded(
                  child: Text(
                    ingredientText(context.l10n, i, factor),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    final secondary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.recipeSteps, style: theme.textTheme.headlineSmall),
        const SizedBox(height: Tokens.s),
        for (final (n, s) in recipe.steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: Tokens.m),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  child: Text('${n + 1}', style: theme.textTheme.labelMedium),
                ),
                const SizedBox(width: Tokens.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (s.tool case final t?
                          when t != werkzeugVor(recipe.steps, n))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              WerkzeugBild(
                                t,
                                size: 30,
                                background: theme.scaffoldBackgroundColor,
                              ),
                              const SizedBox(width: Tokens.s),
                              Expanded(
                                child: Text(
                                  l10n.toolInsert(werkzeugName(l10n, t)),
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      Text(s.text, style: theme.textTheme.bodyLarge),
                      if (s.ingredients.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            [
                              for (final i in s.ingredients)
                                ingredientText(context.l10n, i, factor),
                            ].join(' · '),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (stepSummary(
                            context,
                            s,
                            factor: factor,
                            caps: caps,
                            programs: programs,
                          )
                          case final summary?)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.blender_rounded,
                                size: 22,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: Tokens.s),
                              Expanded(
                                child: Text(
                                  summary,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (s.machine != null)
                        if (werkzeugIn(recipe.steps, n) case final w?)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: WerkzeugMarke(w),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        actions: [
          Builder(
            builder: (context) => IconButton(
              tooltip: l10n.recipeFileShare,
              icon: const Icon(Icons.share_rounded),
              onPressed: () => _share(context, recipe),
            ),
          ),
          IconButton(
            tooltip: l10n.recipeEdit,
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => context.go('/rezepte/${recipe.id}/bearbeiten'),
          ),
          IconButton(
            tooltip: l10n.recipeDelete,
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _delete(recipe),
          ),
        ],
      ),
      body: AdaptivePage(
        primary: primary,
        secondary: secondary,
        bottom: recipe.steps.isEmpty
            ? null
            : BigButton(
                label: l10n.recipeCook,
                icon: Icons.play_arrow_rounded,
                onPressed: () => context.go(
                  '/rezepte/${recipe.id}/kochen?'
                  '${_ausgang == null ? 'portionen=$servings' : 'faktor=$factor'}',
                ),
              ),
      ),
    );
  }

  Future<void> _umrechnen(Recipe recipe) async {
    final a = await Navigator.of(context).push(
      MaterialPageRoute<Ausgangsmenge>(
        builder: (_) => AusgangsmengePage(zutaten: recipe.ingredients),
      ),
    );
    if (a != null && mounted) setState(() => _ausgang = a);
  }

  Future<void> _share(BuildContext button, Recipe recipe) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final box = button.findRenderObject() as RenderBox?;
    try {
      await teileRezept(
        ref,
        recipe,
        origin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } on Object {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.recipeFileShareFailed)),
      );
    }
  }

  Future<void> _delete(Recipe recipe) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final ok = await _confirm(
      l10n.recipeDeleteTitle,
      l10n.recipeDeleteText(recipe.title),
      l10n.recipeDelete,
    );
    if (ok != true) return;
    final library = ref.read(recipeLibraryProvider.notifier);
    try {
      var result = await library.delete(recipe);
      if (result is RecipeConflict && !result.deleted) {
        if (!mounted) return;
        final again = await _confirm(
          l10n.conflictTitle,
          l10n.conflictDeleteText,
          l10n.conflictDeleteConfirm,
        );
        if (again != true) return;
        result = await library.delete(recipe.copyWith(rev: result.currentRev));
      }
      if (result is RecipeWritten || (result as RecipeConflict).deleted) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.recipeDeleted)));
        router.go('/rezepte');
      }
    } on BridgeException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.bridgeUnreachable)));
    }
  }

  Future<bool?> _confirm(String title, String text, String action) =>
      showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(action),
            ),
          ],
        ),
      );
}

/// „Gerechnet für 350 g Mehl · ≈ 3 Portionen“ mit ✕ zurück zu den Portionen.
class _AusgangKarte extends StatelessWidget {
  const _AusgangKarte({
    required this.text,
    required this.portionen,
    required this.onZurueck,
  });

  final String text;
  final String portionen;
  final VoidCallback onZurueck;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.recipeByIngredientActive(text),
                style: theme.textTheme.titleLarge,
              ),
              Text(
                portionen,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        IconButton.filledTonal(
          tooltip: l10n.recipeByIngredientReset,
          onPressed: onZurueck,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }
}

/// Große −/+ Knöpfe für die Portionen (auch mit nassen Händen gut zu treffen).
class _ServingsStepper extends StatelessWidget {
  const _ServingsStepper({required this.servings, required this.onChanged});

  final int servings;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton.filledTonal(
          tooltip: l10n.recipeLess,
          onPressed: servings > 1 ? () => onChanged(servings - 1) : null,
          icon: const Icon(Icons.remove_rounded),
        ),
        Expanded(
          child: Text(
            l10n.recipeServings(servings),
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
        ),
        IconButton.filledTonal(
          tooltip: l10n.recipeMore,
          onPressed: servings < 99 ? () => onChanged(servings + 1) : null,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }
}

/// Rezept (noch) nicht in der Kopie (F20): erst den laufenden Abgleich abwarten, dann einmal direkt
/// bei der Brücke nachfragen – „gibt es nicht mehr“ erst, wenn auch die es nicht kennt.
class _RecipeMissing extends ConsumerStatefulWidget {
  const _RecipeMissing({required this.id});

  final String id;

  @override
  ConsumerState<_RecipeMissing> createState() => _RecipeMissingState();
}

class _RecipeMissingState extends ConsumerState<_RecipeMissing> {
  /// null = noch nicht gefragt, sonst läuft bzw. fertig.
  Future<void>? _asked;
  bool _unreachable = false;

  Future<void> _ask() async {
    try {
      await ref.read(recipeLibraryProvider.notifier).fetch(widget.id);
    } on BridgeException {
      if (mounted) setState(() => _unreachable = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final busy = ref.watch(
      recipeLibraryProvider.select((s) => s.loading || s.syncing),
    );
    if (!busy) _asked ??= _ask();
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<void>(
        future: _asked,
        builder: (context, snap) {
          if (busy || snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(Tokens.l),
              child: Text(
                _unreachable ? l10n.bridgeUnreachable : l10n.recipeNotFound,
                style: theme.textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
            ),
          );
        },
      ),
    );
  }
}
