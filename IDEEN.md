# Ideen und offene Punkte

Stand: 9.12.2026. **Umgesetzt** ist alles außer den unten als offen markierten Punkten (Regie: `scripts/story_flow.gd`, Tiere: `scripts/wildlife.gd`).

## 1. Tiere überarbeiten (Reh, Wildschwein, Wolf)

- **Umgesetzt (13.12.2026):** Rehmodell neu: kompakter Rumpf mit tiefer Brust, aufgezogenem Bauch und hoher, runder Keule (Kruppe höher als der Widerrist), großer weißer Spiegel ohne Wedel, kürzerer kräftiger Hals, größerer Kopf mit weißem Fleck über dem schwarzen Windfang, große Lauscher, Sprunggelenk deutlich abgewinkelt, kräftigere Läufe; Fell heller fuchsrot (im Raster vorher fast schokoladenbraun), Variante 2 winterlich graubraun.
- **Umgesetzt:** Animationen für Reh, Wildschwein und Wolf:
  - Laufen (Schritt → Trab → Galopp mit paarweisem Beinschlag und Rumpfschaukeln)
  - Ruhen (Beine eingeklappt, Atmen, Umsehen; Wildschweine halten Mittagsruhe, Wölfe legen sich nach dem Fressen hin)
  - Trinken (Vorderbeine gespreizt, Kopf tief, Schlabbern; Wildschweine und Wölfe gehen jetzt auch ans Ufer)
  - Fressen (Kopf unten, Kauen, ab und zu sichern; Wildschwein wühlt)
  - Sterben (einknicken, umkippen, Beine zucken nach)
  - Wolf sitzt beim Heulen

## 2. Das Biest (bisher „der Hohle“)

- **Umgesetzt (9.12.2026):** neues Aussehen, noch dürrer und unheimlicher: überlang (~3,3 m), Wespentaille, Rippen und Wirbel, Arme mit Doppel-Ellbogen bis zum Boden, Beine mit Sprunggelenk wie beim Hirsch, Hirschschädel mit schiefem, halb abgebrochenem Geweih, aschgraue Haut, glühende Augenpunkte. Bewegt sich ruckartig: Stop-Motion im Stehen, Zucken, legt beim Beobachten den Kopf schief; rennt fast waagerecht.
- **Umgesetzt:** öfter zu sehen. Neues Verhalten „Beobachten“: Es stellt sich unbemerkt neben oder hinter dich an den Waldrand. Drehst du dich um, steht es da, starrt zurück und verschwindet; bemerkst du es nicht, rückt es näher. Nachts bei Ereignissen, tagsüber ab und zu (erst nach der Story-Regie). Schreckmomente häufiger (alle 5 statt 7 min), beim Anschleichen manchmal seitlich am Rand des Blickfelds.
- **Umgesetzt (13.12.2026):** Töne des Biests (siehe Punkt 4).
- **Offen:** im Spiel anspielen, ob es jetzt oft genug (und nicht zu oft) zu sehen ist.
- **Umgesetzt:** neuer Name überall im Spiel, in Erfolgen und Store-Texten.
- Heißt künftig **„das Biest“**. Den Namen gibt ihm Edwin in seinem Tagebuch; der Spieler übernimmt ihn von dort.

## 3. Story, Tutorial und Ablauf

Aus einem Frage-Antwort-Gespräch mit 20 Fragen (5.12.2026).

### Figuren

- **Hauptcharakter:** namenloser, frisch geschiedener Jäger. Er will an einem Wochenende den Kopf freibekommen und 1–2 Rehe schießen.
- **George:** lokaler Freund, kümmert sich um die Wälder der Gegend. Spricht **nur über das Funkgerät** (ersetzt die bisherige „Försterei Talbach“).
- **Edwin:** der vermisste Jäger (ersetzt Albrecht). Nachname Kessler, seine Tagebuchseiten sind mit „E. K.“ unterschrieben.

### Erzählweise

- **Gedanken des Jägers** erscheinen als kleiner eingeblendeter Text, z. B. „Ganz schön kühl, am besten hole ich schnell Holz und zünde das Lagerfeuer an.“
- **George** gibt die Aufträge über Funk, ebenfalls als eingeblendeter Text. Zwischen den Schritten geht der Spieler immer wieder zum Funkgerät und meldet sich.
- **Funkgerät braucht Strom:** Ohne laufenden Generator funktioniert es nicht. Das ist der Grund, den Generator aufzutanken. Später kann das Biest das Generatorkabel herausreißen; dann ist man von George abgeschnitten, bis man es flickt.

### Führung am ersten Tag und in der ersten Nacht

- Das Spiel nimmt dem Spieler am ersten Tag und in der ersten Nacht bewusst Freiheiten, durch passives Eingreifen.
- Entfernt sich der Spieler zu weit von der gedachten Route, wird er **immer langsamer, bis er nicht mehr weiterkommt**. Dazu erscheint ein Gedanke wie „Das ist die falsche Richtung, ich muss doch zu den Rehen / ins Lager / zur Hütte.“
- Ab dem zweiten Tag gibt es diese Bremse nicht mehr.

### Tag 1

1. **Ankunft um 8:00:** Ruhiger Blick über den See, im Hintergrund nähert sich ein Motor. Das Bild wird kurz schwarz, und der Spieler steht schon draußen neben dem geparkten Pickup. Keine Animationen fürs Aussteigen oder Motor-Abstellen. (Erst 12:00 mit Kamerafahrt, nach dem ersten Anspielen geändert: so bleibt mehr vom Tag.)
2. Lagerfeuer, Bauwagen, Zelt und Generator **stehen bereits**.
3. **Tutorial im Camp**, angestoßen durch Gedanken:
   - Feuerholz in der Nähe sammeln: Reisig, am Waldrand zum Trocknen aufgestellt (ragt übers Gras, auf der Karte markiert), statt des fertigen Holzstapels
   - Lagerfeuer anzünden
   - Generator auftanken → das Funkgerät geht
   - Waffe, Munition, Kameras usw. an der Kiste nehmen
4. **Erster Funkspruch von George:** nur zur Jagd, also gute Stellen für Rehe, Kameras an Wildwechseln aufstellen, ein Reh schießen. Edwin wird noch nicht erwähnt.
5. **Rehjagd ist Pflicht im Tutorial:** Spuren lesen, Kameras aufstellen, schießen. Der Anruf um 18:00 kommt aber auch, wenn man noch kein Reh hat.
6. **Gegen 18:00** knackt das Funkgerät von selbst, und George meldet sich ungefragt. Er bittet darum, heute noch kurz bei Edwins Hütte vorbeizuschauen, sie sei nicht weit.
7. **Edwins Hütte in der Dämmerung:** ordentlich, aber verlassen. Das Essen auf dem Tisch ist verschimmelt, das Gewehr fehlt, im Notizbuch stehen nur normale Jagdnotizen. Dass etwas nicht stimmt, merkt man erst nach und nach.
8. **Rückweg im Dunkeln:** Etwas folgt dem Spieler. Es bleibt stehen, wenn er stehen bleibt, und geht weiter, wenn er weitergeht.
9. **Meldung an George:** „Edwin ist nicht da.“ George ist besorgt und bittet darum, sich morgen früh rund um Edwins Hütte umzusehen.

### Erste Nacht

- Der Spieler schläft **im Bauwagen** auf der Pritsche. Vorher muss er die **Bauwagentür schließen** (geht jetzt immer; bei geschlossener Tür kann das Biest nicht hineingreifen).
- Komische Geräusche wecken ihn, er schläft weiter.
- Am Morgen sind die **Reifen des Pickups zerstochen**. Damit ist auch klar, warum er nicht einfach wegfährt.
- Das ist die **einzige Nacht, in der man schläft**. Danach will der Jäger nicht mehr schlafen, weil das Biest herumläuft.

### Tag 2

- Edwins Spur suchen: In der Nähe seiner Hütte beginnt rot-weißes Absperrband mit Tagebuchseite 1. Die Seiten führen Schritt für Schritt tiefer in den Wald, so wie bisher.
- Erste Beweise sammeln und über Funk melden. **George glaubt einem anfangs nicht**, nimmt es aber mit jedem gemeldeten Beweis ernster. Er übernimmt das bisherige Belohnungssystem: Ausrüstungslieferungen, am Ende der Hubschrauber.

### Ab Tag 3 (Tempo des Spielers)

- Kein fester Ablauf mehr: Höhle, Edwins Überreste, Beweise, Jagd auf das Biest, alles im eigenen Tempo.
- **Edwin ist tot.** Man findet seine Überreste am Ende seiner Spur und bringt seiner Familie Gewissheit (wie bisher, mit Hut).
- **Falscher George:** In einer späteren Nacht meldet sich „George“ über Funk und lockt einen an einen bestimmten Ort im Wald. Es ist das Biest, das seine Stimme nachahmt. Wer genau hinhört, erkennt die Täuschung, z. B. an der Uhrzeit oder an einem falschen Wort. Folgt man dem Ruf, wird es gefährlich.

### Enden

- **Sieg 1:** das Biest erlegen (Falle, Köder, Gewehr).
- **Sieg 2:** genug Beweise an George melden, den Hubschrauber rufen und bis zum Morgengrauen am Landeplatz durchhalten.
- **Niederlage:** Tod.
- Keine weiteren Enden.

### Festgelegt beim Umsetzen (änderbar)

- Edwins Nachname: **Kessler**, das Tagebuch ist mit „E. K.“ unterschrieben. Edwin ist jetzt Jäger, nicht mehr Förster.
- Der falsche George verrät sich zweifach: Er funkt mitten in der Nacht (George sagt am ersten Abend, dass er ab zehn schläft, und Edwins Seite 4 erwähnt es auch) und nennt den Spieler „Edwin“. Er lockt zur „alten Fichte“ (Ort auf der Karte mit „?“); wer hingeht, wird angegriffen. Am Morgen danach streitet der echte George alles ab (+2 Beweis).
- Edwins Notizbuch in der Hütte enthält nur noch gewöhnliche Jagdnotizen mit leisen Hinweisen; die Spielhinweise (Feuer/Fackeln, Fleisch + Falle, Höhle heilt, Nest anzünden) stehen jetzt auf seinen Tagebuchseiten.
- George übernimmt die Lieferungen; mit jedem gemeldeten Beweis nimmt er einen ernster, das hört man an seinen Funksprüchen (Stufen bei 5 / 12 / 20 / 35 Punkten).
- Pflicht-Rehjagd: Lichtung mit Wildwechsel (Trampelpfad, Trittsiegel) 80–130 m vom Camp, auf der Karte markiert; Rehe kommen nach, bis eines erlegt ist.
- Die Pritsche im Bauwagen ist im Story-Spiel kein Zeitsprung mehr („Schlafen? Nicht, solange …“).
- Ausnahme: Nach dem Reh kann man sich bis kurz vor dem 18-Uhr-Funk auf die Pritsche legen (Zeitsprung auf 17:45).

### Noch offen

- Im Spiel durchspielen und Texte, Zeiten und Abstände feinjustieren (z. B. Verfolger-Abstand 32 m, Bremse ab 22 m außerhalb der Route).

## 4. Ton (erledigt, 9.12.2026)

- Fast alle Geräusche sind CC0-Aufnahmen (`assets/sounds/`, Quellen in `assets/QUELLEN.md`), Pegel je Ton im Ton-Mischpult (Entwicklermodus → Pausemenü). Vom Entwickler angehört und für gut befunden.
- Biest (13.12.2026): Aufnahmen statt Synthese für Knurren, Heulen in der Ferne (tiefer gelegtes Hirschröhren, passt zum Hirschschädel), Brüllen, Atmen, Schmerz, Todesschrei, Fressen; der Wurf nimmt die Luftzug-Aufnahmen tiefer. Noch nicht vom Entwickler angehört, Pegel im Ton-Mischpult prüfen.
- Noch synthetisch: die schweren Schritte des Biests, Nachahmungen, Geisterfunk, Funkstimme, Piepen, Schreck-Akzent.
- Keine Musik – die macht der Entwickler selbst.

## Außerdem offen

- Grafikstufe „niedrig“ mit dem Retro-Stil prüfen (Leistung auf schwächerer Hardware), siehe `steam/CHECKLISTE.md`.
- Vor dem Release (siehe `steam/CHECKLISTE.md`): App-Icon und Startbild, Spieltest über mehrere Nächte, Godot-Exportvorlagen und GodotSteam herunterladen (nur nach Rückfrage).
- Vorschlag für die Reihenfolge: Biest anspielen → Rehmodelle → Töne des Biests → Durchspielen und Feinjustieren → Release-Vorbereitung.

## Umbau vom 22.12.2026 (umgesetzt)
- Optik: neue Bäume, Bildfilter mit Farbstufen statt fester Palette, Pixelgröße nach Fensterhöhe, neues Biest mit Fell, stärkere Lampe.
- Mechanik: Wind und Geruch, Verstecken und Suchen, Luft anhalten, Ausweichsprung, Finten, Taumeln, Verletzungen, letztes Gefecht.
- Welt: fünf verlassene Orte, wechselnde Höhle.
- Zweite Runde: drei neue Auftragsarten, drei neue Nachtereignisse, Wölfe mit Mut, bessere Gegenstände in der Hand, Tageslicht im Bauwagen, Licht auf Tieren und Biest richtig herum.
- Offen: ein langes Spiel am Stück von Hand (gemessen sind nur einzelne Nächte mit einem Bot).
- Dritte Runde (gleicher Tag): Biest, Rehe, Wölfe, Wildschweine und Hände neu modelliert (gebackene, durchgehende Körper mit Fell statt zusammengesteckter Teile); das Biest lernt aus Gewohnheiten (Fallen, Hochsitz, Bauwagen, Lampe, Fackeln, Dosen); Blechdosen-Alarm; Beweiswand mit eigenen Fotos im Bauwagen; ein neuer Titel und ein Menüstil statt vier plus fünf Varianten; Wanderkarte mit Höhenlinien; Nächte mit etwas Mondlicht, damit man auch ohne Lampe gehen kann.

## Überarbeitung 22.12.2026 (Durchspielen, Herbst, Nächte)

- **Befund:** Ein Bot hat das ganze Spiel gespielt. Wer tagsüber sammelte und jede Nacht schlief, wurde bis zum Hubschrauber (Tag 5–6, ~45 min) kein einziges Mal angegriffen. Kratzspuren zählten nie als Foto (der Punkt lag im Stamm).
- **Umgesetzt:** echte Fenster im Bauwagen, das Biest am Fenster, sichere Nachtbesuche je Phase, Beweise am Tag machen es ab Phase 2 wütend, Hubschrauber nur mit einem Bild vom Biest, Kratzspuren fotografierbar.
- **Umgesetzt:** Herbst statt Sommergrün: gemalte Gräser, Wiesenflecken, Zwergsträucher, Falllaub, klare Mittage und neblige Morgen.
- **Offen:** von einem Menschen durchspielen lassen – der Bot misst nur Zeiten und Treffer, nicht, ob es sich gut anfühlt.
