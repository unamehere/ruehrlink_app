import 'package:flutter_test/flutter_test.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/features/waage/scale.dart';

void main() {
  group('Zielbereich', () {
    test('Toleranz 3 %, mindestens 2 g', () {
      expect(scaleTolerance(500), 15);
      expect(scaleTolerance(10), 2);
    });

    test('Zonen um 500 g', () {
      expect(scaleZone(100, 500), ScaleZone.below);
      expect(scaleZone(430, 500), ScaleZone.near);
      expect(scaleZone(486, 500), ScaleZone.onTarget);
      expect(scaleZone(514, 500), ScaleZone.onTarget);
      expect(scaleZone(516, 500), ScaleZone.over);
    });

    test('kleine Mengen: Salz 8 g', () {
      expect(scaleZone(6, 8), ScaleZone.onTarget);
      expect(scaleZone(11, 8), ScaleZone.over);
    });

    test('Ring bleibt bei zu viel voll', () {
      expect(scaleProgress(250, 500), 0.5);
      expect(scaleProgress(800, 500), 1.0);
      expect(scaleProgress(-5, 500), 0.0);
    });

    test('Zittern um 0 zeigt 0', () {
      expect(displayGrams(0.4), 0);
      expect(displayGrams(-0.3), 0);
      expect(displayGrams(41.6), 42);
    });
  });

  group('Demo-Waage', () {
    test('liefert Werte nach watch, Tara setzt auf 0', () async {
      final api = FakeBridgeApi(latency: Duration.zero);
      addTearDown(api.close); // Demo-Maschine ist von Anfang an verbunden

      final weights = <WeightEvent>[];
      final sub = api.events().listen((e) {
        if (e is WeightEvent) weights.add(e);
      });
      addTearDown(sub.cancel);

      await api.watchScale(seconds: 5);
      await Future<void>.delayed(const Duration(milliseconds: 550));
      expect(weights, isNotEmpty);
      expect(weights.last.grams, greaterThan(0));

      final before = weights.length;
      final tare = await api.tareScale();
      await Future<void>.delayed(Duration.zero); // Stream liefert asynchron
      expect(tare, greaterThan(0));
      expect(weights.skip(before).any((w) => w.grams == 0), isTrue);
    });
  });

  group('ScaleSmoother (feat-020)', () {
    final t0 = DateTime(2026, 1, 1, 12, 0, 0);

    ScaleReading reading(double net, {double? gross, int ms = 0}) =>
        ScaleReading(net: net, gross: gross, at: t0.add(Duration(milliseconds: ms)));

    test('glättet Messwerte per Median über das 1-s-Fenster und ignoriert Ausreißer', () {
      final s = ScaleSmoother();
      expect(s.add(reading(100, ms: 0)), isTrue);
      expect(s.current!.net, 100);

      // Kleine Schwankungen und ein Ausreißer innerhalb der Sekunde verändern die Anzeige noch nicht.
      expect(s.add(reading(102, ms: 200)), isFalse);
      expect(s.add(reading(98, ms: 400)), isFalse);
      expect(s.add(reading(118, ms: 600)), isFalse);
      expect(s.add(reading(101, ms: 800)), isFalse);
      expect(s.current!.net, 100);

      // Zum 1-Hz-Takt wird der Median aus [98, 100, 101, 102, 118] = 101 veröffentlicht.
      expect(s.tick(t0.add(scaleUpdateInterval)), isTrue);
      expect(s.current!.net, 101);
    });

    test('1-Hz-Takt aktualisiert erst nach Ablauf des Intervalls und verwirft alte Proben', () {
      final s = ScaleSmoother();
      s.add(reading(50, ms: 0));
      expect(s.add(reading(54, ms: 300)), isFalse);
      expect(s.add(reading(56, ms: 700)), isFalse);
      expect(s.current!.net, 50);

      s.tick(t0.add(const Duration(seconds: 1)));
      expect(s.current!.net, 54);

      expect(s.add(reading(60, ms: 1400)), isFalse);
      expect(s.current!.net, 54);

      // Nach einer weiteren Sekunde sind die Proben < 1 s alt entfernt → nur 60 im Puffer.
      s.tick(t0.add(const Duration(seconds: 2)));
      expect(s.current!.net, 60);
    });

    test('große Änderung (> scaleFastJumpGrams) aktualisiert sofort und leert den Puffer', () {
      final s = ScaleSmoother();
      s.add(reading(100, ms: 0));
      s.add(reading(102, ms: 200));
      expect(s.current!.net, 100);

      // Sprung um 30 g (> 20 g) wirkt sofort.
      expect(s.add(reading(130, ms: 400)), isTrue);
      expect(s.current!.net, 130);

      // Alte 100-g-Werte dürfen den nächsten Takt nicht mehr herunterziehen.
      s.add(reading(132, ms: 600));
      s.tick(t0.add(const Duration(seconds: 1)));
      expect(s.current!.net, 131);
    });

    test('erkennt Maschinen-Tara am Rohwert gross und zeigt 0 statt negativ', () {
      final s = ScaleSmoother();
      // App-Tara 500 g aktiv, 250 g Zutat in der Schüssel (gross = 750 g).
      s.add(reading(250, gross: 750, ms: 0));
      expect(s.current!.net, 250);

      // Tara an der Maschine: Rohwert springt auf 0,5 g, Brücken-Netto auf -500 g.
      expect(s.add(reading(-500, gross: 0.5, ms: 200)), isTrue);
      expect(displayGrams(s.current!.net), 0);
      expect(s.localTareOffset, -500);

      // Weiteres Einschütten zählt ab 0 weiter.
      expect(s.add(reading(-420, gross: 80.5, ms: 400)), isTrue);
      expect(s.current!.net, 80);

      // Sobald die Brücke selbst neu tariert (gross - net ändert sich), entfällt der lokale Versatz.
      expect(s.add(reading(0, gross: 80.5, ms: 1000)), isTrue);
      expect(s.localTareOffset, 0);
      expect(s.current!.net, 0);
    });

    test('Maschinen-Tara: ältere Firmware ohne gross und unplausible Fälle bleiben unverändert', () {
      // Ohne gross (null): nichts ändern.
      final ohneGross = ScaleSmoother();
      ohneGross.add(reading(250, ms: 0));
      ohneGross.add(reading(-500, ms: 200));
      expect(ohneGross.current!.net, -500);
      expect(ohneGross.localTareOffset, 0);

      // Anzeige war bereits 0 (z. B. leere tarierte Schüssel abgenommen): nicht auf 0 setzen.
      final leereSchuessel = ScaleSmoother();
      leereSchuessel.add(reading(0, gross: 800, ms: 0));
      leereSchuessel.add(reading(-800, gross: 0, ms: 200));
      expect(leereSchuessel.current!.net, -800);
      expect(leereSchuessel.localTareOffset, 0);

      // Zu langer Abstand zwischen den Messwerten (> scaleMachineTareMaxInterval): kein Sprung.
      final zuLang = ScaleSmoother();
      zuLang.add(reading(250, gross: 750, ms: 0));
      zuLang.add(reading(-500, gross: 0, ms: 3000));
      expect(zuLang.current!.net, -500);
      expect(zuLang.localTareOffset, 0);
    });
  });
}
