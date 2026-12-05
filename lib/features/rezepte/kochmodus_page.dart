import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/bridge_providers.dart';
import '../../core/event_log.dart';
import '../../core/models/models.dart';
import '../../l10n/l10n.dart';
import '../../ui/format.dart';
import '../../ui/hilfe_knopf.dart';
import '../../ui/illustrations.dart';
import '../../ui/layout.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/big_button.dart';
import '../../ui/widgets/hint_card.dart';
import '../../ui/widgets/smooth_countdown.dart';
import '../../ui/widgets/speed_slider.dart';
import '../../ui/werkzeug.dart';
import '../../ui/zutat_icons.dart';
import '../assistenten/sicherheit.dart';
import '../hilfe/hilfe_themen.dart';
import '../kochen/nachstellen.dart';
import '../kochen/programs.dart';
import '../maschine/bowl_setting.dart';
import '../waage/scale_sheet.dart';
import 'recipe_library.dart';
import 'weigh_step_slot.dart';

/// Kochmodus: ein Schritt pro Bildschirm, große Knöpfe, „Weiter“.
///
/// Seiten: Bereitstellen (Zutaten) → Schritte → Fertig. Maschinenschritte startet er über den
/// Sequencer der Brücke (`POST /sequence/start`, gestartet wird am Gerät); ist der Schritt
/// fertig, bleibt er stehen und bietet „Noch nicht fertig?“ an ([NachstellenLeiste]); „Weiter“
/// blättert wie immer. Lässt sich ein Schritt nicht nachstellen, blättert er von selbst weiter.
/// Wiegeschritte zeigen [WeighStepSlot], eine Zutat nach der anderen: Solange im Schritt noch
/// Zutaten offen sind, führt der Hauptknopf zur nächsten Zutat („Nächste Zutat: 125 ml Milch“),
/// erst danach zum nächsten Schritt. Wischen bleibt frei (der Koch hat die Kontrolle); wer von
/// einem Schritt mit offenen Zutaten wegwischt, sieht oben dezent „Schritt 2: 2 Zutaten offen“,
/// zurück geht es mit der ersten offenen Zutat weiter.
class KochmodusPage extends ConsumerStatefulWidget {
  const KochmodusPage({super.key, required this.id, this.servings});

  final String id;

  /// Portionen von der Rezeptseite; `null` = wie im Rezept.
  final int? servings;

  @override
  ConsumerState<KochmodusPage> createState() => _KochmodusPageState();
}

class _KochmodusPageState extends ConsumerState<KochmodusPage> {
  final _pages = PageController();
  int _page = 0;

  /// Seite, auf der ein Maschinenschritt gestartet wurde (für „automatisch weiter“).
  int? _startedOn;

  /// Seite, deren Maschinenschritt gerade fertig geworden ist (Nachstellen anbieten).
  int? _doneOn;

  /// Seiten, auf denen die Maschine in diesem Durchlauf schon gestartet wurde.
  final _maschineGestartet = <int>{};

  /// Zähler je Seite: Erhöhen scrollt den Maschinenteil ins Bild und hebt ihn kurz hervor (F45).
  final _maschineFokus = <int, int>{};
  bool _sending = false;

  /// Je Seite: abgehakte Zutaten (Zielmenge erreicht oder mit dem Hauptknopf weiter).
  final _erledigt = <int, Set<int>>{};

  /// Je Seite: gerade gezeigte Zutat – nur solange man auf der Seite bleibt; zurückgewischt geht
  /// es mit der ersten offenen weiter.
  final _zutat = <int, int>{};

  /// Seiten, auf denen man wirklich war: mindestens [verweilZeit] lang oder mit einer abgehakten
  /// Zutat. Nur dort werden offene Zutaten angemerkt – schnelles Durchblättern (z. B. um später
  /// weiterzukochen) zählt nicht.
  final _besucht = <int>{};

  /// Offene-Zutaten-Hinweise, die mit ✕ weggeklickt wurden (bis man wieder auf der Seite ist).
  final _ausgeblendet = <int>{};

  Timer? _verweil;

  /// So lange muss man auf einer Seite bleiben, damit sie als besucht gilt.
  static const verweilZeit = Duration(seconds: 4);

  void _fokusAufMaschine(int p) {
    _maschineFokus[p] = (_maschineFokus[p] ?? 0) + 1;
  }

  void _verweilen(int p) {
    _verweil?.cancel();
    _verweil = Timer(verweilZeit, () {
      if (mounted && _page == p) setState(() => _besucht.add(p));
    });
  }

  Set<int> _fertig(int p) => _erledigt[p] ?? const {};

  int _offen(int p, int n) => n - _fertig(p).where((i) => i < n).length;

  /// Gezeigte Zutat auf Seite [p] mit [n] Wiegezutaten.
  int _aktuelleZutat(int p, int n) {
    if (_zutat[p] case final i? when i < n) return i;
    for (var i = 0; i < n; i++) {
      if (!_fertig(p).contains(i)) return i;
    }
    return n - 1;
  }

  /// Nächste offene Zutat nach [cur] (ringsum), `null` = keine mehr.
  int? _naechsteOffene(int p, int n, int cur) {
    for (var k = 1; k < n; k++) {
      final i = (cur + k) % n;
      if (!_fertig(p).contains(i)) return i;
    }
    return null;
  }

  void _abhaken(int p, int i) {
    _besucht.add(p);
    if ((_erledigt[p] ??= <int>{}).add(i)) {
      appEvents.add('kochmodus', 'Seite ${p + 1}: Zutat ${i + 1} erledigt');
    }
  }

  /// Haken in der Zutatenliste von Hand setzen oder wieder wegnehmen.
  void _umschalten(int p, int i) {
    _besucht.add(p);
    final set = _erledigt[p] ??= <int>{};
    final jetzt = set.contains(i) ? !set.remove(i) : set.add(i);
    appEvents.add(
      'kochmodus',
      'Seite ${p + 1}: Zutat ${i + 1} von Hand ${jetzt ? 'abgehakt' : 'offen'}',
    );
  }

  @override
  void initState() {
    super.initState();
    appEvents.add('kochmodus', 'geöffnet (Rezept ${widget.id})');
    _verweilen(0);
  }

  @override
  void dispose() {
    appEvents.add('kochmodus', 'geschlossen auf Seite ${_page + 1}');
    _verweil?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _go(int page) => _pages.animateToPage(
    page,
    duration: const Duration(milliseconds: 300),
    curve: Curves.easeOutCubic,
  );

  void _close() =>
      context.canPop() ? context.pop() : context.go('/rezepte/${widget.id}');

  Future<void> _start(Recipe recipe, RecipeStep step) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final m = step.machine!;
    Program? program;
    if (m.programId case final id?) {
      final programs = await ref.read(bridgeProgramsProvider.future);
      program = programs.where((p) => p.id == id).firstOrNull;
      if (program == null) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.cookProgramMissing(id))),
        );
        return;
      }
    } else {
      program = einzelschrittProgramm(recipe, step);
    }
    setState(() => _sending = true);
    final error = await ref
        .read(sequenceControllerProvider)
        .start(program, l10n);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (error == null) {
        _startedOn = _page;
        _doneOn = null;
        _maschineGestartet.add(_page);
      }
    });
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final recipe = ref.watch(recipeProvider(widget.id));
    if (recipe == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(l10n.recipeNotFound, style: theme.textTheme.bodyLarge),
        ),
      );
    }
    final base = recipe.servings < 1 ? 1 : recipe.servings;
    final servings = widget.servings ?? base;
    final factor = servings / base;
    // Seiten: Bereitstellen, je Schritt ggf. erst „Werkzeug wechseln“, dann der Schritt, Fertig.
    final pages = <_Seite>[
      const _Seite.bereitstellen(),
      for (final (i, s) in recipe.steps.indexed) ...[
        if (s.tool case final t? when t != werkzeugVor(recipe.steps, i))
          _Seite.wechsel(t, werkzeugVor(recipe.steps, i)),
        _Seite.schritt(i),
      ],
      const _Seite.fertig(),
    ];
    final total = pages.length;
    final last = total - 1;
    List<Ingredient> wiegen(int p) => switch (pages[p].schritt) {
      final i? => zuWiegen(recipe.steps[i], factor),
      null => const [],
    };
    // Verlassene Schritte mit offenen Zutaten (dezent oben angemerkt, antippen = hin).
    final offeneSchritte = [
      for (final p in _besucht)
        if (p != _page &&
            p < total &&
            !_ausgeblendet.contains(p) &&
            pages[p].schritt != null)
          if (_offen(p, wiegen(p).length) case final n when n > 0)
            (p, pages[p].schritt! + 1, n),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final hier = wiegen(_page);
    final hierAktuell = hier.isEmpty ? 0 : _aktuelleZutat(_page, hier.length);
    final hierNaechste = hier.isEmpty
        ? null
        : _naechsteOffene(_page, hier.length, hierAktuell);
    final aktuellerSchritt = switch (pages[_page].schritt) {
      final i? => recipe.steps[i],
      null => null,
    };
    final hatMaschine = aktuellerSchritt?.machine != null;
    final maschineOffen = hatMaschine && !_maschineGestartet.contains(_page);
    final info = ref.watch(bridgeInfoProvider).value;
    final canStartMachine =
        (info?.has('sequence') ?? false) && info?.readyCaps != null;
    final seqActive = ref.watch(sequenceProvider).value?.active ?? false;
    final alleZutatenFertig =
        hier.isNotEmpty && _offen(_page, hier.length) == 0;
    final maschineStartenKnopf =
        alleZutatenFertig && maschineOffen && canStartMachine && !seqActive;
    final zurMaschineKnopf =
        hier.isNotEmpty &&
        hierNaechste == null &&
        !alleZutatenFertig &&
        maschineOffen &&
        !seqActive;
    final zeigeWeiterPfeil =
        (maschineStartenKnopf || zurMaschineKnopf) && _page < last;

    // Maschinenschritt fertig → „Noch nicht fertig?“ anbieten, sonst automatisch weiter.
    ref.listen(sequenceProvider, (prev, next) {
      final was = prev?.value, now = next.value;
      if (_startedOn == null || _startedOn != _page || now == null) return;
      if (was?.active == true && now.state == SequenceRunState.done) {
        final nachstellbar =
            nachstellAngebot(
              now,
              ref.read(letzterLaufProvider),
              ref.read(bridgeInfoProvider).value?.readyCaps,
            ) !=
            null;
        setState(() {
          _doneOn = _startedOn;
          _startedOn = null;
        });
        if (nachstellbar) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.cookStepDone)));
        Timer(const Duration(milliseconds: 1200), () {
          if (mounted && _page < last) _go(_page + 1);
        });
      }
    });

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: l10n.cookClose,
          icon: const Icon(Icons.close_rounded),
          onPressed: _close,
        ),
        title: _page == last
            ? null
            : Text(recipe.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: const [HilfeKnopf(hilfeKochmodus)],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Tokens.m),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (_page + 1) / total,
                minHeight: 8,
                color: Tokens.glow,
              ),
            ),
          ),
          if (offeneSchritte.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Tokens.m,
                Tokens.s,
                Tokens.m,
                0,
              ),
              child: Wrap(
                spacing: Tokens.s,
                runSpacing: Tokens.s,
                children: [
                  for (final (p, nummer, n) in offeneSchritte)
                    InputChip(
                      avatar: const Icon(
                        Icons.circle,
                        size: 10,
                        color: Tokens.glow,
                      ),
                      label: Text(l10n.cookWeighOpenStep(nummer, n)),
                      visualDensity: VisualDensity.compact,
                      // springen statt blättern: Schritte dazwischen gelten nicht als besucht
                      onPressed: () => _pages.jumpToPage(p),
                      deleteButtonTooltipMessage: l10n.cookWeighOpenHide,
                      onDeleted: () => setState(() => _ausgeblendet.add(p)),
                    ),
                ],
              ),
            ),
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: total,
              onPageChanged: (p) {
                final s = pages[p];
                appEvents.add(
                  'kochmodus',
                  'Seite ${p + 1}/$total: ${s.art.name}'
                      '${s.schritt != null ? ' ${s.schritt! + 1}' : ''}',
                );
                setState(() {
                  _zutat.remove(_page);
                  // wieder dort gewesen: ein ausgeblendeter Hinweis darf erneut kommen
                  _ausgeblendet.remove(p);
                  _page = p;
                });
                _verweilen(p);
              },
              itemBuilder: (context, p) {
                final seite = pages[p];
                if (seite.art == _Art.bereitstellen) {
                  return _PreparePage(recipe: recipe, factor: factor);
                }
                if (seite.art == _Art.fertig) return const _DonePage();
                if (seite.art == _Art.wechsel) {
                  return _WechselPage(neu: seite.neu!, alt: seite.alt);
                }
                final step = recipe.steps[seite.schritt!];
                final n = wiegen(p).length;
                return _StepPage(
                  key: ValueKey(p),
                  recipe: recipe,
                  step: step,
                  number: seite.schritt! + 1,
                  of: recipe.steps.length,
                  factor: factor,
                  toolChange: null,
                  doneHere: _doneOn == p,
                  sending: _sending,
                  machineFocusTick: _maschineFokus[p] ?? 0,
                  onStart: () => _start(recipe, step),
                  onNachgestellt: () => setState(() {
                    _startedOn = p;
                    _doneOn = null;
                    _maschineGestartet.add(p);
                  }),
                  weighIndex: n == 0 ? 0 : _aktuelleZutat(p, n),
                  weighDone: _fertig(p),
                  // Gezeigte Zutat festhalten, sonst wäre nach dem Abhaken sofort die nächste
                  // offene „aktuell“ und es spränge ohne Pause weiter (F39).
                  onWeighReached: (i) => setState(() {
                    final vorher = _offen(p, n);
                    _zutat[p] = i;
                    _abhaken(p, i);
                    if (vorher > 0 &&
                        _offen(p, n) == 0 &&
                        step.machine != null &&
                        !_maschineGestartet.contains(p)) {
                      _fokusAufMaschine(p);
                    }
                  }),
                  // Einstellung „Automatisch zur nächsten Zutat“: nur innerhalb des Schritts,
                  // nie automatisch zum nächsten Schritt (Werkzeugwechsel o. Ä. bleibt beim Koch).
                  // Ohne nächste Zutat gar nicht erst „Gleich kommt die nächste Zutat“ zeigen.
                  onWeighSettled:
                      !ref.watch(weighAutoNextProvider) ||
                          n == 0 ||
                          _naechsteOffene(p, n, _aktuelleZutat(p, n)) == null
                      ? null
                      : (i) {
                          if (!ref.read(weighAutoNextProvider) || p != _page) {
                            return;
                          }
                          final next = _naechsteOffene(p, n, i);
                          if (next == null) return;
                          setState(() {
                            _abhaken(p, i);
                            _zutat[p] = next;
                          });
                        },
                  onWeighSelect: (i) => setState(() => _zutat[p] = i),
                  onWeighToggle: (i) => setState(() {
                    final vorher = _offen(p, n);
                    _umschalten(p, i);
                    if (vorher > 0 &&
                        _offen(p, n) == 0 &&
                        step.machine != null &&
                        !_maschineGestartet.contains(p)) {
                      _fokusAufMaschine(p);
                    }
                  }),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: Tokens.maxTwoPaneWidth,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Tokens.m,
                    Tokens.s,
                    Tokens.m,
                    Tokens.m,
                  ),
                  child: Row(
                    children: [
                      if (_page > 0) ...[
                        // Nur Pfeil, feste Breite: „Zurück“ brach bei großer Schrift um,
                        // und der Hauptknopf bekommt mehr Platz.
                        Tooltip(
                          message: l10n.back,
                          child: OutlinedButton(
                            onPressed: () => _go(_page - 1),
                            style: OutlinedButton.styleFrom(
                              minimumSize: Size(
                                zeigeWeiterPfeil
                                    ? Tokens.tap
                                    : Tokens.bigButton + 8,
                                Tokens.bigButton,
                              ),
                              padding: EdgeInsets.zero,
                            ),
                            child: Icon(
                              Icons.arrow_back_rounded,
                              size: 30,
                              semanticLabel: l10n.back,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: zeigeWeiterPfeil ? Tokens.s : Tokens.m,
                        ),
                      ],
                      Expanded(
                        child: _page == last
                            ? BigButton(
                                label: l10n.cookBackToRecipe,
                                icon: Icons.check_rounded,
                                onPressed: _close,
                              )
                            : hierNaechste != null
                            // Im Schritt sind noch Zutaten offen: erst die nächste Zutat.
                            ? BigButton(
                                // Ohne Namen: der steht schon über der Waage und in der Liste.
                                label: l10n.cookWeighNext,
                                icon: _fertig(_page).contains(hierAktuell)
                                    ? Icons.check_circle_rounded
                                    : Icons.arrow_forward_rounded,
                                onPressed: () => setState(() {
                                  _abhaken(_page, hierAktuell);
                                  _zutat[_page] = hierNaechste;
                                }),
                              )
                            : zurMaschineKnopf
                            // Letzte offene Zutat auf einer Seite mit Maschinenteil: erst zur Maschine lenken (F45).
                            ? BigButton(
                                label: l10n.cookToMachine,
                                icon: Icons.arrow_downward_rounded,
                                onPressed: () => setState(() {
                                  _abhaken(_page, hierAktuell);
                                  _fokusAufMaschine(_page);
                                }),
                              )
                            : maschineStartenKnopf
                            // Alle Zutaten erledigt, Maschine auf dieser Seite noch nicht gestartet (F45).
                            ? BigButton(
                                label: l10n.cookStartMachine,
                                icon: Icons.play_arrow_rounded,
                                busy: _sending,
                                onPressed: () {
                                  setState(() => _fokusAufMaschine(_page));
                                  unawaited(_start(recipe, aktuellerSchritt!));
                                },
                              )
                            : BigButton(
                                label: pages[_page].art == _Art.wechsel
                                    ? l10n.toolSwapDone
                                    : l10n.cookNext,
                                icon:
                                    alleZutatenFertig || _doneOn == _page
                                    ? Icons.check_circle_rounded
                                    : Icons.arrow_forward_rounded,
                                onPressed: () {
                                  // Letzte Zutat mit dem Hauptknopf = erledigt.
                                  if (hier.isNotEmpty) {
                                    setState(
                                      () => _abhaken(_page, hierAktuell),
                                    );
                                  }
                                  _go(_page + 1);
                                },
                              ),
                      ),
                      if (zeigeWeiterPfeil) ...[
                        const SizedBox(width: Tokens.s),
                        // Weiterblättern bleibt jederzeit ohne Zwang möglich (F45).
                        Tooltip(
                          message: l10n.cookNext,
                          child: OutlinedButton(
                            onPressed: () => _go(_page + 1),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(
                                Tokens.tap,
                                Tokens.bigButton,
                              ),
                              padding: EdgeInsets.zero,
                            ),
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              size: 30,
                              semanticLabel: l10n.cookNext,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _Art { bereitstellen, wechsel, schritt, fertig }

/// Eine Seite im Kochmodus.
class _Seite {
  const _Seite.bereitstellen()
    : art = _Art.bereitstellen,
      schritt = null,
      neu = null,
      alt = null;
  const _Seite.fertig()
    : art = _Art.fertig,
      schritt = null,
      neu = null,
      alt = null;
  const _Seite.schritt(int this.schritt)
    : art = _Art.schritt,
      neu = null,
      alt = null;
  const _Seite.wechsel(Werkzeug this.neu, this.alt)
    : art = _Art.wechsel,
      schritt = null;

  final _Art art;
  final int? schritt;
  final Werkzeug? neu;
  final Werkzeug? alt;
}

/// „Werkzeug wechseln“: eigene Seite, nur wenn sich das Werkzeug gegenüber dem vorigen Schritt ändert.
class _WechselPage extends StatelessWidget {
  const _WechselPage({required this.neu, this.alt});

  final Werkzeug neu;
  final Werkzeug? alt;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = werkzeugName(l10n, neu);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Tokens.l),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Tokens.maxContentWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.toolSwapTitle.toUpperCase(),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: Tokens.l),
              Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: WerkzeugBild(
                  neu,
                  size: 112,
                  background: scheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: Tokens.l),
              Text(
                l10n.toolInsert(name),
                style: theme.textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: Tokens.s),
              Text(
                alt == null
                    ? l10n.toolSwapHintFirst(name)
                    : l10n.toolSwapHint(werkzeugName(l10n, alt!), name),
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreparePage extends StatelessWidget {
  const _PreparePage({required this.recipe, required this.factor});

  final Recipe recipe;
  final double factor;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final mitIcons = ZutatIcon.irgendeins(
      recipe.ingredients.map((i) => i.name),
    );
    return AdaptivePage(
      primary: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.cookPrepare, style: theme.textTheme.headlineMedium),
          const SizedBox(height: Tokens.s),
          Text(
            l10n.recipeServings((recipe.servings * factor).round()),
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Tokens.m),
          for (final i in recipe.ingredients)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  if (mitIcons) ...[
                    ZutatIcon(i.name, size: 44),
                    const SizedBox(width: Tokens.m),
                  ],
                  Expanded(
                    child: Text(
                      ingredientText(context.l10n, i, factor),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DonePage extends StatelessWidget {
  const _DonePage();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return AdaptivePage(
      primary: Column(
        children: [
          const SizedBox(height: Tokens.xl),
          const Illustration(Illustrations.cooking, size: 120),
          const SizedBox(height: Tokens.l),
          Text(
            l10n.cookDoneTitle,
            style: theme.textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Tokens.s),
          Text(
            l10n.cookDoneText,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Ein Schritt: ggf. „Werkzeug einsetzen“, Text (groß), Zutaten, optional Foto; daneben bzw.
/// darunter die Waage (Gramm-Zutaten nacheinander) und die Maschine.
class _StepPage extends StatelessWidget {
  const _StepPage({
    super.key,
    required this.recipe,
    required this.step,
    required this.number,
    required this.of,
    required this.factor,
    required this.toolChange,
    required this.doneHere,
    required this.sending,
    this.machineFocusTick = 0,
    required this.onStart,
    required this.onNachgestellt,
    required this.weighIndex,
    required this.weighDone,
    required this.onWeighReached,
    this.onWeighSettled,
    required this.onWeighSelect,
    required this.onWeighToggle,
  });

  final Recipe recipe;
  final RecipeStep step;
  final int number;
  final int of;
  final double factor;

  /// Werkzeug, das jetzt neu eingesetzt werden muss (`null` = kein Wechsel).
  final Werkzeug? toolChange;
  final bool doneHere;
  final bool sending;
  final int machineFocusTick;
  final VoidCallback onStart;
  final VoidCallback onNachgestellt;

  /// Gezeigte Wiegezutat und abgehakte (Indizes in [zuWiegen]).
  final int weighIndex;
  final Set<int> weighDone;
  final ValueChanged<int> onWeighReached;

  /// `null`: nicht automatisch weiter (Einstellung aus oder letzte offene Zutat).
  final ValueChanged<int>? onWeighSettled;
  final ValueChanged<int> onWeighSelect;
  final ValueChanged<int> onWeighToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final ingredients = [for (final i in step.ingredients) i.scaled(factor)];
    final mitIcons = ZutatIcon.irgendeins(ingredients.map((i) => i.name));
    final toWeigh = zuWiegen(step, factor);
    final machine = step.machine != null
        ? _MachinePanel(
            step: step,
            werkzeug: werkzeugIn(recipe.steps, number - 1),
            doneHere: doneHere,
            sending: sending,
            focusTick: machineFocusTick,
            onStart: onStart,
            onNachgestellt: onNachgestellt,
          )
        : null;
    final Widget? side = toWeigh.isEmpty
        ? machine
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WeighSequence(
                ingredients: toWeigh,
                current: weighIndex,
                done: weighDone,
                onReached: onWeighReached,
                onSettled: onWeighSettled,
                onSelect: onWeighSelect,
                onToggle: onWeighToggle,
              ),
              if (machine != null) ...[
                const SizedBox(height: Tokens.l),
                machine,
              ],
            ],
          );
    return AdaptivePage(
      primary: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.seqStep(number, of),
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Tokens.s),
          if (toolChange case final t?) ...[
            HintCard(
              icon: Icons.handyman_rounded,
              leading: WerkzeugBild(t, size: 36),
              text: l10n.toolInsert(werkzeugName(l10n, t)),
            ),
            const SizedBox(height: Tokens.m),
          ],
          if (step.text.isNotEmpty)
            Text(step.text, style: theme.textTheme.headlineMedium),
          if (ingredients.isNotEmpty) ...[
            const SizedBox(height: Tokens.m),
            Text(
              l10n.cookIngredients,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            for (final i in ingredients)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    if (mitIcons) ...[
                      ZutatIcon(i.name, size: 36),
                      const SizedBox(width: Tokens.m),
                    ],
                    Expanded(
                      child: Text(
                        ingredientText(context.l10n, i, 1),
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (step.photo case final sha?) ...[
            const SizedBox(height: Tokens.m),
            ClipRRect(
              borderRadius: BorderRadius.circular(Tokens.radius),
              child: _StepPhoto(sha: sha),
            ),
          ],
        ],
      ),
      secondary: side,
    );
  }
}

/// Alle Zutaten eines Schritts in Rezeptreihenfolge, mit den Portionen skaliert. Wiegbare
/// (g/kg/ml/l, [Ingredient.grams]) kommen mit Waage, die übrigen („2 Eier“, „1 Prise Salz“) mit
/// einer Karte zum Abhaken – damit in der Reihenfolge nichts untergeht.
List<Ingredient> zuWiegen(RecipeStep step, double factor) => [
  for (final i in step.ingredients) i.scaled(factor),
];

/// Waage für alle Wiegezutaten eines Schritts, eine nach der anderen: „Zutat 2 von 4“, die Waage
/// für die gezeigte Zutat (Key = Index → eigene Tara) und eine kleine Liste mit Haken. Weiter
/// geht es über den Hauptknopf der Seite; Antippen in der Liste springt zu einer Zutat.
class _WeighSequence extends StatelessWidget {
  const _WeighSequence({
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

class _StepPhoto extends ConsumerWidget {
  const _StepPhoto({required this.sha});
  final String sha;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(recipePhotoProvider(sha)).value;
    if (bytes == null) return const SizedBox.shrink();
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Image.memory(bytes, fit: BoxFit.cover),
    );
  }
}

/// Maschinenschritt: Werte groß, „An die Maschine senden“, danach Zustand des Programms
/// und ein großer Stopp-Button.
class _MachinePanel extends ConsumerStatefulWidget {
  const _MachinePanel({
    required this.step,
    this.werkzeug,
    required this.doneHere,
    required this.sending,
    this.focusTick = 0,
    required this.onStart,
    required this.onNachgestellt,
  });

  final RecipeStep step;

  /// Werkzeug, das dabei drin sein soll (klein über den Werten).
  final Werkzeug? werkzeug;

  /// Der hier gestartete Schritt ist gerade fertig geworden.
  final bool doneHere;
  final bool sending;

  /// Erhöht sich, wenn die letzte Zutat fertig ist → ins Bild scrollen und kurz hervorheben.
  final int focusTick;
  final VoidCallback onStart;
  final VoidCallback onNachgestellt;

  @override
  ConsumerState<_MachinePanel> createState() => _MachinePanelState();
}

class _MachinePanelState extends ConsumerState<_MachinePanel> {
  bool _highlighted = false;
  Timer? _highlightTimer;

  @override
  void didUpdateWidget(covariant _MachinePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusTick != oldWidget.focusTick && widget.focusTick > 0) {
      _hervorheben();
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    super.dispose();
  }

  void _hervorheben() {
    _highlightTimer?.cancel();
    setState(() => _highlighted = true);
    _highlightTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _highlighted = false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        alignment: 0.85,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final info = ref.watch(bridgeInfoProvider).value;
    // Gestartet wird als Programm – ohne Fähigkeit `sequence` geht der Knopf aus.
    final caps = (info?.has('sequence') ?? false) ? info?.readyCaps : null;
    final seq = ref.watch(sequenceProvider).value;
    final m = widget.step.machine!;
    final v = m.settings;
    final phasen = m.phasen;
    // Hinweis „wird heiß“, sobald eine Phase heiß wird.
    final hot = phasen.any(
      (p) => p.temperature > 0 && p.temperature >= (caps?.hotTemp ?? 60),
    );
    final showHot =
        hot &&
        ref.watch(sicherheitsHinweiseProvider) != SicherheitsHinweise.aus;

    final values = v == null
        ? _programInfo(context, ref, m.programId!)
        : phasen.length > 1
        ? _PhasenListe(
            phasen: phasen,
            caps: caps,
            // Läuft gerade dieser Schritt? Dann die aktuelle Phase hervorheben.
            aktiv:
                seq != null &&
                    seq.active &&
                    seq.of == phasen.length &&
                    seq.label == fitUtf8(widget.step.text, 31)
                ? seq.step - 1
                : null,
          )
        : Row(
            children: [
              Expanded(
                child: _BigValue(
                  label: l10n.dialTemperature,
                  value: v.temperature > 0
                      ? l10n.temperatureValue(v.temperature)
                      : l10n.valueOff,
                ),
              ),
              Expanded(
                child: _BigValue(
                  label: l10n.dialTime,
                  value: formatDuration(v.time),
                ),
              ),
              Expanded(
                child: _BigValue(
                  label: l10n.dialSpeed,
                  value: speedShort(l10n, caps, v.speed),
                  detail: speedText(context, caps, v.speed),
                ),
              ),
            ],
          );

    final children = <Widget>[
      if (widget.werkzeug case final w?) ...[
        WerkzeugMarke(w, size: 28),
        const SizedBox(height: Tokens.s),
      ],
      AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: _highlighted
              ? Color.alphaBlend(
                  Tokens.glow.withValues(alpha: 0.18),
                  theme.colorScheme.surfaceContainerLow,
                )
              : theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(Tokens.radius),
          border: Border.all(
            color: _highlighted ? Tokens.glow : Colors.transparent,
            width: 2.5,
          ),
          boxShadow: _highlighted
              ? [
                  BoxShadow(
                    color: Tokens.glow.withValues(alpha: 0.35),
                    blurRadius: 16,
                    spreadRadius: 2,
                  ),
                ]
              : const [],
        ),
        child: Padding(padding: const EdgeInsets.all(Tokens.m), child: values),
      ),
      if (showHot) ...[
        const SizedBox(height: Tokens.s),
        // Dezent, abschaltbar unter Mehr → Hinweise beim Kochen.
        Row(
          children: [
            Icon(
              Icons.local_fire_department_outlined,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: Tokens.s),
            Expanded(
              child: Text(
                l10n.cookHotHint,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: Tokens.m),
    ];

    if (seq != null && seq.active) {
      children.addAll([
        _SeqStatus(seq: seq, phasen: phasen),
        const SizedBox(height: Tokens.m),
        BigButton.stop(
          label: l10n.seqAbort,
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            final ok = await ref.read(sequenceControllerProvider).abort();
            if (!ok) {
              messenger.showSnackBar(SnackBar(content: Text(l10n.stopFailed)));
            }
          },
        ),
      ]);
    } else {
      final done = widget.doneHere && seq?.state == SequenceRunState.done;
      if (done) {
        children.addAll([
          HintCard(icon: Icons.check_circle_rounded, text: l10n.seqDone),
          const SizedBox(height: Tokens.m),
          NachstellenLeiste(onGestartet: widget.onNachgestellt),
          const SizedBox(height: Tokens.m),
        ]);
      }
      if (caps == null) {
        children.addAll([
          HintCard(
            icon: Icons.link_off_rounded,
            text: l10n.programsMachineMissing,
          ),
          const SizedBox(height: Tokens.m),
        ]);
      }
      children.add(
        BigButton(
          label: l10n.cookSend,
          icon: Icons.play_arrow_rounded,
          // Nach dem Schritt ist „Weiter“ bzw. Nachstellen dran, nicht der ganze Schritt noch einmal.
          kind: done ? BigButtonKind.secondary : BigButtonKind.primary,
          busy: widget.sending,
          onPressed: caps == null ? null : widget.onStart,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _programInfo(BuildContext context, WidgetRef ref, String id) {
    final theme = Theme.of(context);
    final programs = ref.watch(bridgeProgramsProvider).value ?? const [];
    final p = programs.where((p) => p.id == id).firstOrNull;
    return Row(
      children: [
        Illustration(
          Illustrations.forName(p?.name ?? id) ?? Illustrations.bowl,
        ),
        const SizedBox(width: Tokens.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p?.name ?? id, style: theme.textTheme.titleLarge),
              if (p != null)
                Text(
                  context.l10n.programStepsInfo(
                    p.steps.length,
                    formatDuration(p.totalTime),
                  ),
                  style: theme.textTheme.bodyLarge,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Maschinenschritt mit mehreren Phasen: Gesamtzeit, Ablauf in einer Zeile
/// („1:00 Stufe min → 5:00 Stufe 1“) und je Phase eine Zeile, die laufende hervorgehoben.
class _PhasenListe extends StatelessWidget {
  const _PhasenListe({required this.phasen, required this.caps, this.aktiv});

  final List<MachineSettings> phasen;
  final ApplianceCaps? caps;

  /// Index der laufenden Phase, `null` = läuft nicht.
  final int? aktiv;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gesamt = phasen.fold(0, (sum, p) => sum + p.time);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.cookPhasesTitle(phasen.length, formatDuration(gesamt)),
          style: theme.textTheme.titleMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Tokens.s),
        Text(
          phasenKurz(context, caps, phasen),
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: Tokens.s),
        for (final (i, p) in phasen.indexed)
          Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(
              horizontal: Tokens.s,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: i == aktiv ? Tokens.glow.withValues(alpha: 0.25) : null,
              borderRadius: BorderRadius.circular(Tokens.s),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${i + 1}.',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    [
                      formatDuration(p.time),
                      speedText(context, caps, p.speed),
                      if (p.temperature > 0)
                        l10n.temperatureValue(p.temperature),
                    ].join(' · '),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: i == aktiv ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                if (i == aktiv)
                  const Icon(Icons.play_arrow_rounded, color: Tokens.accent),
              ],
            ),
          ),
      ],
    );
  }
}

/// Phasen in einer Zeile: „1:00 Stufe min → 5:00 Stufe 1“ (Temperatur nur, wenn an).
String phasenKurz(
  BuildContext context,
  ApplianceCaps? caps,
  List<MachineSettings> phasen,
) {
  final l10n = context.l10n;
  return [
    for (final p in phasen)
      [
        formatDuration(p.time),
        l10n.cookPhaseSpeed(_stufeKlein(l10n, caps, p.speed)),
        if (p.temperature > 0) l10n.temperatureValue(p.temperature),
      ].join(' '),
  ].join(' → ');
}

class _BigValue extends StatelessWidget {
  const _BigValue({required this.label, required this.value, this.detail});

  final String label;
  final String value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: theme.textTheme.headlineMedium),
        ),
        if (detail != null && detail != value)
          Text(
            detail!,
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
            maxLines: 2,
          ),
      ],
    );
  }
}

/// Zustand des laufenden Programms in einer Zeile bzw. mit Restzeit.
class _SeqStatus extends ConsumerWidget {
  const _SeqStatus({required this.seq, required this.phasen});

  final SequenceState seq;
  final List<MachineSettings> phasen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final status = ref.watch(applianceStatusProvider).value;
    if (seq.state == SequenceRunState.running) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(Tokens.m),
          child: SmoothCountdown(
            key: ValueKey('${seq.name}/${seq.step}'),
            seconds: seq.stepRemainingS,
            running: true,
            builder: (context, left, counting) {
              final heatingUp = isHeatingUp(
                status,
                counting: counting,
                remaining: left,
              );
              return Column(
                children: [
                  Text(l10n.seqRunning, style: theme.textTheme.titleMedium),
                  Text(
                    formatDuration(left),
                    style: theme.textTheme.displaySmall,
                  ),
                  if (heatingUp) ...[
                    const SizedBox(height: 4),
                    Text(
                      l10n.statusHeatingUp,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      );
    }
    final unrecognizedBowl = ref.watch(unrecognizedBowlProvider);
    final lauf = ref.watch(letzterLaufProvider);
    final heating = lauf != null && lauf.passt(seq)
        ? sequenceStepHasHeat(seq, status: status, lauf: lauf)
        : (phasen.isNotEmpty &&
              seq.of == phasen.length &&
              seq.step >= 1 &&
              seq.step <= phasen.length)
        ? phasen[seq.step - 1].temperature > 0
        : (status?.tempSet ?? 0) > 0;
    final bowlMissing =
        seq.state == SequenceRunState.paused && seq.reason == 'bowl_missing';
    if (unrecognizedBowl && bowlMissing && !heating) {
      return const SizedBox.shrink();
    }
    final text = switch ((seq.state, seq.reason)) {
      (SequenceRunState.waitingStart, _) => l10n.seqPressStart,
      (SequenceRunState.paused, 'lid_open') => l10n.seqLidOpen,
      (SequenceRunState.paused, 'bowl_missing') => l10n.seqBowlMissing,
      (SequenceRunState.paused, 'machine_paused') => l10n.seqMachinePaused,
      _ => l10n.seqPaused,
    };
    return HintCard(
      icon: seq.state == SequenceRunState.waitingStart
          ? Icons.touch_app_rounded
          : Icons.pause_circle_rounded,
      text: text,
      detail: unrecognizedBowl && bowlMissing && heating
          ? l10n.bowlHeatNeedsOriginal
          : null,
      emphasized: true,
    );
  }
}

/// Programm, das der Kochmodus für einen Rezeptschritt mit Einzelwerten schickt: je Phase ein
/// Programmschritt (ein Knopfdruck am Gerät für alle), Name = Rezepttitel, Beschriftung =
/// Schritttext (gekürzt auf die Puffer der Brücke).
Program einzelschrittProgramm(Recipe recipe, RecipeStep step) => Program(
  id: '',
  name: fitUtf8(recipe.title, 39),
  steps: [
    for (final p in step.machine!.phasen)
      ProgramStep(settings: p, label: fitUtf8(step.text, 31)),
  ],
);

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

/// Stufe in der Phasenzeile: „Stufe 3“, aber „Stufe aus“ / „Speed off“.
String _stufeKlein(AppLocalizations l10n, ApplianceCaps? caps, int v) {
  final s = speedShort(l10n, caps, v);
  return s == l10n.valueOff ? s.toLowerCase() : s;
}
