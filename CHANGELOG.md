# Änderungen – Rührlink App

Neueste Version oben. Für Nutzer geschrieben: was sich beim Benutzen ändert, nicht wie es gebaut ist.
Einträge kommen mit jeder Änderung unter **Unveröffentlicht** und wandern beim Versionssprung in die neue Version
(siehe [CONTRIBUTING.md](CONTRIBUTING.md)). Nummern wie F19 verweisen auf `user_feedback/fehlerliste.md`.
Die Firmware der Box hat ein eigenes Changelog (`ruehrlink_esp/CHANGELOG.md`).

## Unveröffentlicht

### Neu

- **Milchreis-Assistent mit „Waage zuerst“:** Reis in die Schüssel füllen, OK tippen – Milch, Zucker und Salz werden
  passend dazu berechnet und lassen sich nacheinander einwiegen. Ohne Waage kann man die Reismenge eintippen.
- **Rezepte nach vorhandener Zutat umrechnen:** Auf der Rezeptseite eine Zutat wählen und wiegen oder eintippen, wie
  viel davon da ist („350 g Mehl“, „3 Eier“). Alle Mengen passen sich an, auch im Kochmodus; Zeiten und
  Temperaturen bleiben wie im Rezept.
- Heiße Schüssel: Meldet die Maschine „heiß“ oder hat die Schüssel 50 °C und mehr, zeigt der Maschinen-Kopf dezent
  ein kleines Symbol mit „Schüssel heiß“ – auch wenn gerade nichts läuft. Es verschwindet unter 45 °C.
- Temperatur-Schnellwahl: „Aus“ (nicht heizen) steht jetzt als erste Option zur Wahl.
- Mehr → Rührlink & Maschine: Neue Einstellung **„Schüssel ohne Erkennung“** (ab Werk aus) für z. B.
  Kunststoff-Nachbauschüsseln. Ist sie an, starten Abläufe ohne Hitze auch ohne erkannte Schüssel (ab Firmware mit
  `sequence.bowl_check`) und Hinweise zur fehlenden Schüssel entfallen für kalte Schritte; beim Heizen bleibt der
  Hinweis mit dem Vermerk auf die Original-Schüssel (F49).
- Waage: Ein Tipp auf die große Gewichtszahl blendet darunter dezent das Rohgewicht der Maschine ein („Maschine zeigt
  … g“); erneuter Tipp blendet es wieder aus (F48).
- **Rezepte sichern:** Mehr → „Rezepte sichern“ packt alle Rezepte mit Fotos in eine Datei (`.rlbackup`) zum
  Teilen oder Speichern. „Sicherung einspielen“ zeigt vorher, wie viele Rezepte neu sind, und übernimmt nur
  diese – Vorhandenes bleibt unverändert.
- Einrichtung: Das WLAN lässt sich per **QR-Code** übernehmen (Kamera-Symbol am Passwortfeld) – vom Router-Aufkleber
  oder von „WLAN teilen“ auf einem anderen Handy. Mit einem Rührlink ab 0.7 geht es auch per **WPS-Taste am Router**.
- Mehr → Update → **„Nach Rührlink-Update suchen“**: Die App fragt auf Knopfdruck bei GitHub nach der neuesten
  Firmware, lädt sie und spielt sie nach der üblichen Prüfung auf. Vorher erklärt sie einmal, dass sie sich dafür
  kurz mit dem Internet verbindet; sonst bleibt sie offline.

### Geändert

- Waage: Die Anzeige ist ruhiger – sie mittelt kurz und aktualisiert gleichmäßig einmal pro Sekunde; beim
  Einschütten springt sie sofort mit. Wird an der Maschine tariert, übernimmt die App das als Tara, statt ins Minus
  zu springen.
- Einrichtung per WPS: klarer Knopf „WPS starten“ mit dem Hinweis, danach innerhalb von 2 Minuten die WPS-Taste am
  Router zu drücken; während des Wartens zeigt ein Balken die verbleibende Zeit.
- Englische Texte, Hilfen, Demo- und Grundrezepte gegengelesen und in natürlicherem britischem Englisch formuliert
  (u. a. einheitliche Geräte- und Kochbegriffe).
- Mehr-Tab aufgeräumt und in klare Gruppen gegliedert (Rührlink & Maschine, Kochen & Rezepte, Anzeige, Hilfe &
  Über, Zurücksetzen). In den Umschaltern für Sprache und Darstellung steht jetzt „Auto“ statt „Automatisch“,
  damit nichts mehr auf schmalen Handys oder bei großer Schrift auf zwei Zeilen umbricht.

### Behoben

- Mehr → Rührlink zurücksetzen: Läuft gerade ein Programm oder die Maschine, sagt die App klar, dass erst gestoppt
  werden muss, statt „Ist der Rührlink erreichbar?“ zu fragen.
- iPhone & iPad: Bleibt der Rührlink länger nicht erreichbar oder findet die WLAN-Suche nichts, weist die App dezent
  auf die Freigabe „Lokales Netzwerk“ in den iOS-Einstellungen hin (mit Knopf „Einstellungen öffnen“).
- SD-Karte aus dem Rührlink gezogen und neu eingesteckt: Die App lädt die Speicherinfo sofort neu, zeigt unter Mehr →
  Verbindung den aktuellen Speicher und in den Rezepten nur „SD-Karte nicht gefunden“ statt zusätzlich „Speicher
  gewechselt“.
- Kochmodus: Auf Seiten mit Zutaten und Maschinenteil scrollt die App nach der letzten Zutat zum Maschinenteil, hebt
  ihn kurz hervor und bietet „Zur Maschine“ bzw. „Maschine starten“ als Hauptknopf an – weiterblättern bleibt
  jederzeit möglich (F45).
- Rezept-Editor: Die Werkzeugwahl erscheint nur noch, wenn „Maschine“ im Schritt eingeschaltet ist; beim Ausschalten
  wird das Werkzeug ausgeblendet und nicht mitgespeichert (F46).
- Kochmodus: Die Fertig-Seite zeigt kurz „Fertig“ statt groß den Rezeptnamen und führt mit „Zurück zum Rezept“ klar
  zurück (F47).
- Nach einem Wechsel der SD-Karte (getauscht, herausgezogen, aus einem anderen Rührlink) zeigt die App genau die
  Rezepte der Box. Bisher konnte eine Mischung aus alter und neuer Karte entstehen. Hinweis „Speicher gewechselt“.
- Ist der neue Speicher leer, gehen die Rezepte auf dem Handy nicht mehr verloren: Die App bietet an, sie samt
  Fotos auf den Rührlink zu übernehmen.
- Fehlt die SD-Karte oder ist sie nicht lesbar, zeigt die App einen Hinweis, statt dass der Rührlink still den
  internen Speicher nutzt.

### Sicherheit

- Die App spricht mit einem Rührlink ab 0.7 nur noch **verschlüsselt** und prüft dabei, dass es wirklich der
  gekoppelte Rührlink ist. Schon gekoppelte Handys stellen von selbst um – neu koppeln ist nicht nötig.
- Der Zugangsschlüssel liegt im geschützten Schlüsselspeicher des Handys (Android-Keystore).
- Android-Auto-Backup und Geräteübertragung sind abgeschaltet – App-Daten (Zugangsschlüssel, Einstellungen,
  Rezepte) bleiben auf dem Gerät und landen nicht in Cloud-Backups.
- Bluetooth-Einrichtung: Veraltete Sicherheitsstufe ohne fortlaufenden Nonce-Zähler (`sec_patch_ver` < 1) wird
  abgelehnt.

### Neu

- Die App gibt es jetzt auch **auf Englisch** (britisch): Sie folgt den Sprachen des Handys – Deutsch,
  wenn Deutsch dort vor Englisch steht, sonst Englisch. Unter Mehr → Sprache lässt sich Automatisch,
  Deutsch oder English fest wählen; das wirkt sofort und bleibt gespeichert. Übersetzt sind alle Texte,
  die Assistenten, die Hilfe, der Demo-Modus und die Grundrezepte – auf Englisch fügt „Add basic
  recipes“ die englische Fassung hinzu, aber keine, die es auf Deutsch schon gibt. Einheiten bleiben
  metrisch, EL/TL/Prise heißen auf Englisch tbsp/tsp/pinch, Stückzahlen stehen ohne Einheit („2 eggs“).
  Englische Zutatennamen wie „flour“ bekommen dasselbe Bild wie „Mehl“.

- Mehr → Darstellung: Die App kann hell, dunkel oder automatisch (wie das Handy) angezeigt werden.
- Mehr → Verbindung zeigt, ob die Verbindung verschlüsselt ist. Meldet sich der Rührlink mit einer anderen
  Kennung, verbindet die App nicht und bietet „Mit Code vom Etikett koppeln“ an.

### Behoben

- Kochen: Die Programmkacheln laufen auf schmalen Handys (360 dp) nicht mehr ein paar Pixel über den
  Rand.
- Maschine: Eine ungültige Direkteingabe bei Temperatur oder Zeit blockiert „Senden“ nach einem
  Verbindungsabbruch, Tab-Wechsel oder Temperatur-Vorschlag nicht mehr dauerhaft.
- Waage im Kochmodus: Nach dem Wechsel zur nächsten Zutat wartet die Anzeige jetzt zuverlässig auf die
  erfolgreiche automatische Tara und einen frischen Messwert – das Gewicht der vorherigen Zutat löst keinen
  falschen Haken mehr aus; schlägt Tara fehl, lässt sie sich direkt erneut versuchen.
- Kochmodus: Schlägt der Stopp-Knopf fehl (z. B. Rührlink kurz nicht erreichbar), zeigt die App jetzt den
  Hinweis „Stopp fehlgeschlagen“ statt den Fehler still zu verschlucken.
- Verbindung: Nach dem Abbrechen oder Fehlschlagen einer WLAN-Kopplung stürzt die Verbindungsseite nicht mehr
  ab, sondern startet die Suche nach Rührlinks im WLAN sauber neu.
- Update: Beim Aktualisieren von Firmware 0.6 auf 0.7 (Umstieg auf verschlüsselte Verbindung) erkennt die App
  den erfolgreichen Neustart jetzt zuverlässig, statt nach 90 Sekunden eine Zeitüberschreitung zu melden.
- Update: Während eines Firmware-Updates lässt sich die Seite nicht mehr versehentlich über die Tableiste
  schließen; defekte Dateien blockieren die Prüfung nicht mehr, und nach der Downgrade-Bestätigung wird noch
  einmal geprüft, ob die Maschine inzwischen gestartet wurde.
- Verbindung: Der automatische Umstieg auf die verschlüsselte Verbindung klappt jetzt auch nach einem kurzen
  WLAN-Aussetzer oder Rührlink-Neustart ohne App-Neustart.
- Aufheizen: Solange die Maschine noch aufheizt und ihre Zeit anhält, läuft die Restzeit in der App nicht mehr vorab herunter – stattdessen steht dezent „Heizt auf …“ dabei, bis die Maschine selbst zählt (F43).
- Maschine-Tab: Ein Temperatur-Vorschlag beendet jetzt auch während einer laufenden Zahleneingabe das Eingabefeld und übernimmt den gewählten Wert – selbst wenn derselbe Vorschlag vorher schon eingestellt war (F42).
- Einrichtung: Die Bildanleitung „Maschine koppeln“ zeigt jetzt den richtigen Ablauf – an der Maschine
  erst „Netzwerk ignorieren …“, nach dem Zurücksetzen dann „Connect …“ (vorher stand „Connect …“ einen
  Schritt zu früh).

## 0.6.1 – 27.11.2026

Enthält Firmware 0.6.1 (Sicherheit). Alles aus der Testversion 0.6.1-rc.1 (unten) plus:

### Neu

- Rezepte: Jeder Maschinenschritt zeigt klein das Werkzeug, das drin sein soll („mit Schneebesen“) – in
  der Rezeptansicht, der Vorschau und im Kochmodus, auch wenn der Wechsel ein paar Schritte vorher war.

### Behoben

- Kochmodus: Nach dem Abwiegen sprang die Anzeige sofort zur nächsten Zutat, auch ohne „Automatisch zur
  nächsten Zutat“. Jetzt bleibt die Zutat stehen; automatisch weiter geht es nur mit der Einstellung, nach
  ruhigem Gewicht und 3 s „Passt!“ (F39).

### Aus der Testversion 0.6.1-rc.1

#### Neu
- **Sicherheit:** Mehr → Rührlink zurücksetzen bietet „Auch Rezepte und Fotos auf dem Rührlink löschen“ an –
  z. B. vor Weitergabe oder Verkauf (ab Firmware 0.6.1). Die Rezepte in der App bleiben.
- **Sicherheit:** Läuft am Rührlink schon eine Kopplungsanfrage, sagt die App jetzt „Bitte in einer Minute noch
  einmal versuchen“ statt „nicht erreichbar“ (Firmware 0.6.1 lässt laufende Anfragen nicht mehr ersetzen).
- Meldeweg für Sicherheitslücken: `SECURITY.md`.

#### Behoben
- Kochen-Tab: Ein laufender Rezept- oder Assistenten-Schritt zeigte ein Reagenzglas (Symbol für Testprogramme)
  und „Schritt 1 von 1“. Jetzt die Schüssel, und gezählt wird nur bei mehreren Schritten (F36).
- Kochmodus: „Schritt 2: 1 Zutat offen“ erschien auch für Schritte, durch die man nur geblättert hat (z. B. um
  später weiterzukochen). Jetzt nur, wenn man mindestens 4 s dort war oder dort etwas abgehakt hat. Mit ✕
  lässt sich der Hinweis ausblenden (F37).

## 0.6.0 – 27.11.2026

Eingebaute Firmware bleibt 0.6.0. Ab jetzt gehören App und Firmware mit gleicher Mittelzahl zusammen (0.6.x).

### Neu
- Rezept-Editor: Schritte lassen sich am Griff ⠿ ziehen oder über das ⋮-Menü nach oben/unten schieben;
  dort auch „Schritt davor einfügen“ und „Schritt danach einfügen“.
- Mehr → Schriftgröße: Klein, Mittel oder Groß für die ganze App (zusätzlich zur Schriftgröße des Handys).

### Geändert
- Rezept-Editor: Die Zutat steht jetzt über die ganze Breite, Menge und Einheit darunter. Vorher war vom Namen
  nur der Anfang zu lesen („Zuc“, „Zitr“ …) (F31).
- Kochmodus, „Automatisch zur nächsten Zutat“: Es geht erst weiter, wenn das Gewicht wirklich still liegt
  (nachrieselndes Mehl zählt nicht). Danach ist 3 s lang „Passt!“ mit Balken zu sehen, „Hier bleiben“ hält an.
  Das erscheint nur, wenn es eine nächste Zutat gibt (F32).
- Kochmodus: Zurück ist nur noch ein Pfeil links unten (brach bei großer Schrift auf zwei Zeilen um), der
  Hauptknopf wird breiter (F33).
- Kochmodus: Den Kreis vor einer Zutat kannst du antippen, um sie abzuhaken oder wieder zu öffnen – z. B. wenn
  oben „2 Zutaten offen“ steht, obwohl sie schon drin sind (F34).
- Kochmodus: Zutaten ohne Waage („3 Eier“, „1 Prise Salz“) stehen jetzt in derselben Reihenfolge wie die
  gewogenen, mit eigener Karte „3 Eier zugeben“. Vorher standen sie nur oben in der Liste und gingen leicht unter
  (F35).

### Behoben
- App neu installiert und kein anderes Handy mehr gekoppelt: Beim Warten auf die Bestätigung bietet die App jetzt
  „Mit Code vom Etikett koppeln“ an und springt direkt zum Code-Schritt der Einrichtung.
- Einrichtung mit schon gekoppelter Maschine: „Maschine koppeln“ entfällt, „Fertig“ sagt, dass die Maschine schon
  gekoppelt ist (vorher musste man den Schritt überspringen).

## 0.5.4 – 26.11.2026

### Geändert
- Zutaten-Icons neu gezeichnet (52 Stück im Rührlink-Stil). Ein Icon gibt es nur noch, wenn die Zutat sicher bekannt ist – unbekannte Zutaten bekommen keins statt eines falschen (vorher z. B. Fleisch bei „gehackte Mandeln“).
- Rezepte ohne Foto zeigen oben kein geratenes Bild mehr; in der Rezeptliste steht ein neutraler Platzhalter.
- Bildanleitung „Maschine koppeln“: klare Zeichnungen des Maschinen-Displays statt Fotos, der nächste Tipp ist jeweils orange markiert.

## 0.5.3 – 24.11.2026

### Geändert
- Eingebaute Firmware 0.6.0 für die Rührlink-Platine (ESP32-C6): Maschine koppeln und Waage wieder zuverlässig.
- Die App ist jetzt mit einem eigenen Schlüssel signiert. **Einmalig:** Wer eine ältere Version installiert hat,
  muss sie deinstallieren, 0.5.3 installieren und den Rührlink neu koppeln. Danach gehen Updates wieder darüber.

## 0.5.2 – 23.11.2026

### Geändert
- Kochmodus: Der Knopf heißt nur „Nächste Zutat“; mit ‹ › neben „Zutat 2 von 4“ geht es auch zurück zu schon
  gewogenen Zutaten (F23).
- Rezept-Editor: Die Stufe wählt man mit demselben Regler wie im Maschinen-Tab statt aus einer Liste.
- Rezept-Editor: Die Auswahl „Einzelwerte / Programm“ entfällt. Maschinenschritte bestehen aus Phasen; Box-Programme
  startet man weiter im Koch-Tab.

## 0.5.1 – 22.11.2026

### Neu
- Rezepte: Maschinenschritte können mehrere Phasen haben (z. B. 1 min Stufe min → 5 min Stufe 1), die mit einem
  Start an der Maschine durchlaufen; im Editor über „Phase anhängen“ (F24).
- Assistent als Rezept und Grundrezepte (Pizza, Brot, Hefezopf, Strudel, Pudding): Unterrühren und Kneten laufen
  als ein Schritt.

### Geändert
- Kochmodus: Der Hauptknopf führt durch alle Wiegezutaten eines Schritts („Nächste Zutat: …“, „Zutat 2 von 4“,
  Liste mit Haken), erst danach zum nächsten Schritt (F23).
- Kochmodus: Wischen zwischen Schritten bleibt frei; offene Zutaten in verlassenen Schritten werden oben dezent
  angezeigt.
- Neue Einstellung (Mehr → Hinweise beim Kochen): „Automatisch zur nächsten Zutat“. Liegt das Gewicht gut 2 s
  ruhig im Zielbereich, zeigt der Kochmodus die nächste Zutat. Ab Werk aus.
- Die App holt den Programmstand nach dem Wiederverbinden und während eines Programms alle 5 s neu.
- Wird ein Start abgelehnt, nennt die App nur, was fehlt, z. B. „Kopf der Maschine schließen.“ (F25).

### Behoben
- Programm-Karte blieb bei „Knopf an der Maschine drücken“ stehen, obwohl die Maschine lief; Uhr und Nachstellen
  fehlten (F26). Der große Hinweis schließt sich, sobald es weitergeht.
- Rezept-Datei aus WhatsApp öffnen führte zu „no routes found“ (F22).

## 0.5.0 – 22.11.2026

### Neu
- Rezepte teilen: Rezeptseite → Teilen erzeugt eine `.rlrezept`-Datei (mit Fotos) für WhatsApp, Mail usw.
- Rezept-Dateien öffnen: „Öffnen mit Rührlink“ oder Rezeptliste → „Rezept-Datei öffnen“, mit Vorschau. Übernommen
  wird immer als neues Rezept, bei gleichem Titel mit „(2)“.
- 10 Grundrezepte (Pizzateig, Brot, Hefezopf, Marmorkuchen, Biskuit, Sahne, Baiser, Strudelteig, Béchamel,
  Vanillepudding) über „Grundrezepte hinzufügen“ in der Rezeptliste.
- Assistenten: Das Ergebnis lässt sich als normales Rezept speichern („Meine Pizza“ …) und danach im Editor ändern.
- Nachstellen: Nach einem Maschinenschritt „Noch nicht fertig?“ mit kurzen Verlängerungen (+30 s/+1 min,
  +1/+5 min, beim Gehen +5/+10 min) mit derselben Stufe und Temperatur.
- Kleine (?)-Knöpfe erklären an vielen Stellen kurz, was passiert: Einrichtung, Maschine, Waage, Programme,
  Kochmodus, Rezept-Editor, Update und Verbindung. Sie öffnen sich nur auf Tipp.
- Bildanleitung „So geht's an der Maschine“ mit sechs Fotos beim Koppeln der Maschine.
- Mehr → „Problem melden“: kurze Beschreibung, optional ein Bild, dazu ein Diagnosebericht, den du vor dem Senden
  komplett siehst. Versand über das Teilen-Menü oder per E-Mail; die App selbst sendet nichts.
- Mehr → „Maschine neu koppeln“ ohne Werksreset; Heim-WLAN, Handys und Rezepte bleiben (F18).
- Mehr → Verbindung zeigt den Speicher des Rührlink (SD-Karte oder intern, Belegung, Hinweis wenn fast voll).

### Geändert
- Die Testprogramme (Zwei Stufen, Ruhephase, Rampe) sind aus dem Kochen-Tab entfernt.
- Kochmodus: Nach einem fertigen Maschinenschritt bleibt die Seite stehen, damit man nachstellen kann; „Weiter“
  geht wie gewohnt weiter.
- Der Hinweis zum Koppeln nennt die Beschriftungen wie auf dem Display (Zahnrad → WiFi → Connect …).
- Die Rezepthilfe nennt beim Wiegen jetzt auch ml und l.

### Behoben
- Ein neu angelegtes Rezept konnte nach dem Abgleich verschwinden und ließ sich nicht wieder öffnen (F20).

## 0.4.0 – 22.11.2026

### Neu
- Rührlink-Update per Datei: „Update-Datei wählen“ spielt eine heruntergeladene Rührlink-Firmware (`.rlfw`)
  auf. Die App prüft sie vorher selbst und zeigt Version und Änderungen.
- Link „Neueste Version auf GitHub“ (öffnet den Browser). Die App selbst verbindet sich weiterhin nie mit
  dem Internet.

### Geändert
- Die App hat eine eigene Versionsnummer, unabhängig von der Firmware des Rührlink.
- Eine ältere Firmware wird nur nach Rückfrage installiert, während eines Programms gar nicht.
- Passen App und Rührlink nicht zusammen, zeigt die App weiter den Status und sagt, was aktualisiert werden
  muss. Fehlt dem Rührlink eine Funktion, kommt einmal ein dezenter Hinweis.
- Rezept-Editor: Die Einheit wählst du aus einer Liste (g, kg, ml, l, EL, TL, Prise, Msp., Pck., Stück, ohne)
  statt sie einzutippen.
- Kochmodus: Flüssigkeiten in ml oder l lassen sich jetzt auch abwiegen, z. B. „500 ml Milch (≈ 515 g)“.
  Vorher wurde bei ml-Zutaten keine Waage angezeigt.
- „Prise Salz“ und ähnliche Angaben ohne Menge zeigen die Einheit jetzt mit an.

## 0.3.9 – 15.11.2026

### Behoben
- Wird der Rührlink ausgesteckt oder ist das WLAN weg, zeigt die App nach wenigen Sekunden „nicht erreichbar“
  (vorher blieb der letzte Stand stehen). Ist er wieder da, verbindet sie sich von selbst.

### Geändert
- Kochen-Tab: Begrüßung kleiner, die zusätzliche Zeile „Waage“ ist weg (Waage über das Symbol oben rechts).

## 0.3.8 – 15.11.2026

### Geändert
- Stufenregler: Statt des langen Worts „Rührintervall“ steht über den Rührstufen ein eigenes Rühr-Symbol
  (Schüssel mit Kochlöffel).
- Assistenten zeigen beim Werkzeug-Hinweis das passende Werkzeug-Symbol.

### Neu
- Waage auch im Kochen-Tab über das Symbol oben rechts (wie im Maschinen-Tab).
- Eigene Piktogramme für alle Rührelemente und den Dämpfeinsatz – im Kochmodus, auf der Rezeptseite, im Editor
  und in den Assistenten.
- Kochmodus: Muss das Werkzeug gewechselt werden, kommt dafür eine eigene Seite („Werkzeug wechseln“) mit großem
  Piktogramm und „Erledigt, weiter“.

## 0.3.7 – 15.11.2026

### Neu
- Temperatur-Vorschläge direkt im Temperatur-Regler: Knopf „Vorschläge“ öffnet ein Menü (Schmelzen 60 °C bis
  Anbraten 180 °C), der gerade eingestellte Wert ist abgehakt. Ersetzt die Chip-Reihe (F19).
- Rezepte zeigen, ob sie auf dem Rührlink gespeichert sind, gerade abgeglichen werden oder nur als Kopie
  vorliegen, weil der Rührlink nicht erreichbar ist (F21).
- Waage auch im Maschinen-Tab (Symbol oben rechts).

### Behoben
- Unter „Mehr“ stand eine veraltete App-Version.
- In der App enthaltene Firmware auf 0.3.3 aktualisiert (vorher 0.3.0).

## 0.3.6 – 15.11.2026

### Neu
- Kleine Hilfe zu Rezepten: „?“ in der Rezeptliste und im Editor.

### Geändert
- Waage ist sofort da: Solange die App offen ist und die Maschine an, hält die App die Waage verbunden. Im
  Hintergrund schaltet der Rührlink sie nach spätestens 30 s ab.

## 0.3.5 – 15.11.2026

### Geändert
- Tipp auf den aktiven Tab bringt zurück zu seiner Startseite, auch aus einem Assistenten heraus.

## 0.3.4 – 15.11.2026

### Neu
- Acht Schnellprogramme im Kochen-Tab: ein Tipp startet, ⓘ zeigt die Details. Programme stehen jetzt vor den
  Assistenten.

### Geändert
- Hinweis „Schüssel einsetzen“ / „Kopf schließen“ nennt nur, was wirklich fehlt.
- Assistenten lassen sich mit ✕ schließen.

## 0.3.3 – 15.11.2026

### Neu
- Rezepte: Zutaten und Rührelement pro Schritt. Die Zutatenliste oben rechnet die App selbst zusammen.
- Kochmodus: sagt nur Bescheid, wenn das Rührelement gewechselt werden muss, und wiegt die Zutaten eines
  Schritts nacheinander ab (Waage stellt sich jedes Mal auf null).

## 0.3.2 – 15.11.2026

### Neu
- Rezepte: Liste, Rezeptseite mit Portionen-Rechner, Editor mit Foto, Kochmodus Schritt für Schritt. Gespeichert
  auf dem Rührlink, für alle gekoppelten Handys gleich.
- Kochmodus wiegt mit der Waage der Maschine ab.
- Assistenten: Pizzateig, Brot-/Hefeteig, Eischnee, Sahne, Schokolade (Werte noch vorläufig).
- Temperatur-Schnellwahl im Maschinen-Tab.
- Sicherheitshinweise in drei Stufen einstellbar: Alle, Nur kritische, Aus.

## 0.3.1 – 15.11.2026

### Neu
- Waage im Kochen-Tab mit Tara. Öffnet sich auf Wunsch von selbst, wenn der Kopf hochgeklappt wird.

## 0.3.0 – 15.11.2026

### Geändert
- Die App heißt jetzt **Rührlink** (vorher Freikoch), die Box in allen Texten „Rührlink“ statt „Brücke“.

## 0.2.0 – 15.11.2026

### Neu
- Firmware-Update der Box direkt aus der App (signiert, bei Problemen automatisch zurück zur alten Version).

## 0.1.12 – 13.11.2026

### Neu
- Maschinenstatus im Kochen-Tab als einklappbare Zeile.
- Warmhalten wird angezeigt und lässt sich stoppen (F4).
- Hinweise „du wirst gebraucht“ einstellbar, nur noch wenn die Maschine wirklich wartet (F14).

### Geändert
- „An Maschine senden“ steht neben „Stopp“, unten fest (F15).
- Temperatur im Status kompakter: Ist groß, Ziel klein (F6).
- Offizielle Stufennamen, im Maschinen-Tab startet die Stufe auf „Aus“.

### Behoben
- Nach dem Entsperren des Handys kommt der Status sofort statt nach etlichen Sekunden (F5).

## 0.1.11 – 13.11.2026

### Behoben
- Restzeit zählt flüssig, der Fortschrittsring gleitet (F9, F13).

## 0.1.10 – 13.11.2026

### Neu
- Vibration, wenn an der Maschine etwas zu tun ist.

## 0.1.9 – 13.11.2026

### Neu
- Programme im Kochen-Tab, neues Design und App-Symbol.

## 0.1.7 – 12.11.2026

### Behoben
- WLAN-Liste bei der Einrichtung wird vollständig geladen (seitenweise).

## 0.1.6 – 12.11.2026

### Neu
- Einrichtung per Bluetooth, QR-Code-Scanner (lokal), Werksreset, Weg „Rührlink ist schon im WLAN“.
- Werte eintippen (Zeit, Temperatur), Stufen-Schieberegler wie am Drehknopf, weitere Handys koppeln per
  Bestätigung, Maschine koppeln.
- App-Version unter „Mehr“.

## 0.1.0 – 12.11.2026

- Erste Version: Maschine steuern (Temperatur, Zeit, Stufe), Einrichtung, Tablet-Layout.
