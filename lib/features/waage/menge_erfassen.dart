import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../ui/layout.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/big_button.dart';
import 'scale_view.dart';

/// Eine Menge erfassen: Zutat einfüllen und „OK“ tippen, oder eintippen (Waage nicht verfügbar,
/// Zutat nicht wiegbar). Seitenrumpf ohne eigene AppBar.
class MengeErfassenSeite extends StatefulWidget {
  const MengeErfassenSeite({
    super.key,
    required this.titel,
    required this.einheit,
    required this.grammJeEinheit,
    required this.min,
    required this.max,
    required this.onFertig,
    this.detail,
    this.vorher,
  });

  final String titel;
  final String? detail;

  /// Einheit zum Anzeigen („g“, „ml“, „“ für Stück).
  final String einheit;

  /// Gramm je Einheit, `null` = nicht wiegbar (nur eintippen).
  final double? grammJeEinheit;

  /// Kleinste und größte Menge, die angenommen wird (in [einheit]).
  final double min;
  final double max;

  /// Schon erfasste Menge: beginnt beim Eintippen, sonst würde die Waage die Zutat, die bereits in
  /// der Schüssel liegt, wegtarieren.
  final double? vorher;

  /// Menge in [einheit]; `gewogen` = liegt in der Schüssel.
  final void Function(double menge, {required bool gewogen}) onFertig;

  @override
  State<MengeErfassenSeite> createState() => _MengeErfassenSeiteState();
}

class _MengeErfassenSeiteState extends State<MengeErfassenSeite> {
  late bool _tippen = widget.grammJeEinheit == null || widget.vorher != null;
  TextEditingController? _feld;
  double? _net;

  static double? _parse(String s) =>
      double.tryParse(s.trim().replaceAll(',', '.'));

  /// Gewogene Menge: ganze Gramm/Milliliter, bei großen Einheiten (kg, l) auf Tausendstel.
  double? get _gewogen {
    final net = _net, je = widget.grammJeEinheit;
    if (net == null || je == null) return null;
    final m = net / je;
    return je >= 100 ? (m * 1000).round() / 1000 : m.roundToDouble();
  }

  bool _passt(double? m) => m != null && m >= widget.min && m <= widget.max;

  @override
  void dispose() {
    _feld?.dispose();
    super.dispose();
  }

  String _text(double m) => [
    NumberFormat('0.###', context.l10n.localeName).format(m),
    if (widget.einheit.isNotEmpty) widget.einheit,
  ].join(' ');

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final feld = _feld ??= TextEditingController(
      text: widget.vorher == null
          ? ''
          : NumberFormat('0.###', l10n.localeName).format(widget.vorher),
    );
    final menge = _tippen ? _parse(feld.text) : _gewogen;
    final ok = _passt(menge);
    void fertig() => widget.onFertig(menge!, gewogen: !_tippen);
    return AdaptivePage(
      primary: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.titel, style: theme.textTheme.headlineSmall),
          if (widget.detail case final d? when !_tippen) ...[
            const SizedBox(height: Tokens.s),
            Text(
              d,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: Tokens.l),
          if (_tippen)
            TextField(
              controller: feld,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
              ],
              style: theme.textTheme.headlineMedium,
              decoration: InputDecoration(
                labelText: l10n.amountLabel,
                suffixText: widget.einheit,
                errorText: feld.text.isEmpty || ok
                    ? null
                    : l10n.amountRange(_text(widget.min), _text(widget.max)),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => ok ? fertig() : null,
            )
          else
            ScaleView(
              size: 220,
              autoTare: true,
              onNet: (n) => setState(() => _net = n),
            ),
          const SizedBox(height: Tokens.m),
          if (widget.grammJeEinheit != null)
            TextButton.icon(
              onPressed: () => setState(() {
                _tippen = !_tippen;
                _net = null;
              }),
              icon: Icon(
                _tippen ? Icons.scale_rounded : Icons.keyboard_rounded,
              ),
              label: Text(_tippen ? l10n.amountWeigh : l10n.amountType),
            ),
        ],
      ),
      bottom: BigButton(
        label: ok ? l10n.amountOk(_text(menge!)) : l10n.amountOkEmpty,
        icon: Icons.check_rounded,
        onPressed: ok ? fertig : null,
      ),
    );
  }
}
