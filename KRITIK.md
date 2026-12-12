# Schattentann – Kritik (Stand 9.12.2026)

Fünf Prüfer haben je einen Bereich durchgesehen: Story, Gameplay/Balance, Grafik, Ton/Oberfläche, Technik. Grundlage waren der Code (Worktree inkl. uncommitteter Änderungen: Hinterhalt, Kameras, neues Reh), 50+ Testbilder, Selbsttest, Leistungsmessung und ein Test-Export. Die wichtigsten Behauptungen habe ich im Code nachgeprüft (markiert mit ✔).

**Grenzen:** Niemand hat das Spiel mit Maus und Tastatur durchgespielt. Ton wurde nur aus Code und Dateien bewertet, nicht gehört. Grafik nur als Standbilder (Wackeln/Korn in Bewegung nicht gesehen). Die UI-Bilder zeigen den Entwickler-Infokasten, weil lokal `dev=true` gesetzt ist.

---

## Gesamturteil

> Ein Horrorspiel mit echter eigener Handschrift und einem sehr starken ersten Tag – danach fehlt ihm aber noch das Rückgrat: Das Biest ist draußen tödlich und drinnen harmlos, mehrere versprochene Mechaniken gibt es nur halb, und die Geschichte verstummt nach Tag 2.

| Bereich | Note | in einem Satz |
|---|---|---|
| Story & Einstieg | 6/10 | Tag 1 eine 8, der Mittelteil eine 4 |
| Gameplay & Balance | 5/10 | gute Bausteine, aber Extreme (Wagen sicher / draußen tödlich, keine Heilung) |
| Grafik & Atmosphäre | 6/10 | Nacht und Dämmerung stark (8), Tag unruhig (5) |
| Ton & Oberfläche | 6/10 | Ton-Technik gut, Zugänglichkeit schwach (4) |
| Technik & Release | 6,5/10 | stabil und schnell, aber Spielstände/Steam nicht release-fest |
| **Gesamt** | **6/10** | Fundament steht; für Steam noch grob 2–3 Monate |

---

## Was richtig stark ist

1. **Der Verfolger auf dem Rückweg von der Hütte** (`story_flow.gd:687-768`). Das Biest bleibt stehen, wenn du stehst („Es bleibt stehen. Genau wie ich.“), und huscht weg, wenn du es ansiehst. Das beste Stück Regie im Spiel.
2. **Nacht 1 als Hörspiel** (`story_flow.gd:802-840`): schwarzes Bild, Klopfen, Atmen, der Wagen wackelt. Am Morgen sind die Reifen zerstochen, das begründet, warum man bleibt.
3. **Das Biest beobachtet** (`creature.gd:852-951`): Es steht 80–155° neben deinem Blick am Waldrand und rückt näher, wenn du es nicht bemerkst. Echter Grusel ganz ohne Schaden.
4. **Nachtbilder:** Das einzelne gelbe Auge im Schwarz auf 20 m ist das gruseligste Bild der Reihe.
   ![Auge im Dunkel](kritik_bilder/22_biest_20_nacht_ohne.png)
   Dazu kommen die Dämmerung mit gestaffelten Baumschatten und der harte Lichtkegel der Taschenlampe.
   ![Dämmerung](kritik_bilder/16_biest_watch_daemmerung.png)
5. **Systemische Werkzeuge, die zum Jäger passen:**
   - Klopf-Peilung von zwei Standorten (`creature.gd:815-845`)
   - Blutspur zur Höhle nach jedem Treffer
   - Wildkameras
   - Das Nest anzünden: viel Belohnung, aber das Biest wird dauerhaft wütend (`hunt.gd:280-294`)
6. **Falscher George mit fairen Hinweisen:**
   - George sagt vorher, dass er nach zehn nicht mehr erreichbar ist.
   - Der Anrufer sagt „Edwin“.
   - Am Morgen streitet George alles ab.
   - Seit heute folgt ein echter Hinterhalt mit 3 Angriffen.
7. **Edwins Notizbuch** kippt leise ins Unheimliche („Ein Specht? Nachts?“, „Hier gibt es keine Bären.“).
8. **Ton-Architektur:**
   - drei Busse
   - ferne Töne klingen dumpfer
   - viele Varianten
   - `Sfx.hush()` als Schreckmittel
   - Herzschlag nach Nähe des Biests
   - Ton-Mischpult
9. **Oberfläche:**
   - einheitlicher Pixelstil
   - Gedanke und Funk klar unterscheidbar
   - Geräusch-Untertitel mit Richtung („Klopfen · hinten · fern“)
   - komplett DE/EN (~430 `G.L`)
10. **Technik:**
    - Selbsttest 40/40 grün, keine Skriptfehler
    - Ultra bei 1440p läuft mit ~100–120 FPS (RTX 3060 Ti), das Ziel ist also klar erfüllt
    - Export läuft (72,6 MB)
    - Eingaben über physische Tasten

---

## Die größten Baustellen (bereichsübergreifend, nach Priorität)

### A. Echte Fehler – schnell zu beheben

> **Stand 9.12.: A1–A7 behoben**, jeweils mit Selbsttest-Prüfung. Ausnahmen:
> - A1: Der Zustand des Biests wird weiter nicht gespeichert. Stattdessen ist Speichern gesperrt, solange es angreift oder in der Nähe ist.
> - A7: Der „Überfall“ auf Seite 5 betrifft Edwins eigenes Lager und ist kein Widerspruch.
>
> Aus F erledigt:
> - Haarfarbe
> - Fangeisen
> - „mitten im Satz“
> - `STORE.md`
> - Waidmannsheil
> - Rufzeichen
> - „Oct 17.“
> - steife englische Sätze
>
> Stand 12.12., auch erledigt:
> - Erzählstimme: Hinweise (`G.note`) sprechen den Spieler mit „du“ an, Gedanken (`hud.say`) sind in Ich-Form. Abweichende Zeilen sind angeglichen.
> - „Examine the torn deer“ (alle Untersuchen-Texte mit Artikel)
> - Georges Edwin-Frage passt zur Nachbesprechung
> - Fußabdruck: fünf Zehen wie in Edwins Tagebuch (auch am Modell des Biests)

| # | Problem | Beleg |
|---|---|---|
| A1 | **Spielstand-Exploit:** `claimed` wird als JSON gespeichert und kommt mit Text-Schlüsseln zurück. Nach dem Laden findet `claimed.has(5)` nichts mehr, und die nächste Meldung vergibt alle Lieferstufen erneut. Auch Lieferung unterwegs (`pending`), Hubschrauber-Anforderung und der Zustand des Biests werden nicht gespeichert. | ✔ `save.gd:44, 132-134`, `progress.gd:162` |
| A2 | **Falle praktisch nutzlos:** Das Biest bleibt 1,6 m vor dem Köder stehen, die Falle schnappt aber erst unter 1,1 m zu. Ist es gefangen, löst ein Treffer trotzdem Angriff oder Flucht aus. | ✔ `creature.gd:353, 700, 317-322` |
| A3 | **Steckenbleiben an der Hütte möglich:** Weiter geht es nur nach dem Lesen des Notizbuchs, und die Aufgabe sagt das nicht. | `story_flow.gd:680-684, 66` |
| A4 | **Spielstände nach einem Update weg:** `v != VERSION` verwirft den Stand stillschweigend. Das Schreiben ist nicht atomar, und `apply()` greift hart auf Schlüssel zu. | ✔ `save.gd:65`, `:84-138` |
| A5 | **Steam-Erfolge gehen verloren:** Lokal gemerkte Erfolge werden übersprungen und nie an Steam nachgereicht. | ✔ `platform.gd:65` |
| A6 | **Ende widerspricht sich:** „Edwins Hut … seine Familie wird endlich wissen“ steht auch im Todesende. Das Sieg-Ende sagt immer „Im Morgengrauen“. | `menu.gd:329-330` |
| A7 | **Halbe Mechaniken:** `cable_cut` wird nie auf `true` gesetzt, `hunt.shake()` (Hochsitz rütteln) nie aufgerufen. Den Überfall aufs Lager aus Edwins Seite 5 gibt es nicht. | ✔ `camp.gd:12`, `hunt.gd:187` |

### B. Design – das macht das Spiel besser

> **Stand 9.12.: B1, B4 und B5 umgesetzt.**
> - **Heilung:** Verbandskasten im Bauwagen und Erholung bis 60.
> - **Fackeln:** eine pro Tag, dazu welche in den Lieferungen.
> - **Bauwagen:** Ab Phase 3 bricht die Tür auf; das Generatorkabel kann herausgerissen werden.
> - **Hubschrauber:** frühestens nach 5 Spielstunden.
> - **Eskalation:** hängt vom Schwierigkeitsgrad ab.
> - **Falscher George:** Wer hingeht und überlebt, findet Edwins Funkgerät; der Anrufer nennt dich jetzt „Edwin“ im Gespräch.
>
> **Stand 11.12.: B2, B3, B6, B7 und B8 umgesetzt (Story-Mittelteil).**
> - **B2:** George reagiert per Funk auf Lager, Überreste, Seiten, Höhle, Nest, Kamerabild und Phasen. Alle gesprochenen Zeilen stehen im Tagebuch. Nachts kann man im Bauwagen schlafen (ab Phase 2 oft unterbrochen). In der Story gibt es jede Nacht ein Ereignis, neu ist eine SOS-Lampe am Waldrand.
> - **B3:** Ab Tag 2 sperren umgedrückte Stämme den Weg. Der Fahrer legt Lieferungen hinter der Sperre ab und traut sich nicht weiter; der Jäger bleibt, solange Edwin vermisst ist.
> - **B5 (Rest):** Seite 4 verrät den Trick nicht mehr, der Geisterfunk kommt erst nach dem falschen George, der Gedanke „Um diese Uhrzeit?“ ist weg, +2 Beweise nur fürs Hingehen.
> - **B6:** Beim Beobachten läuft das Biest hin, statt zu springen. Schreckmomente nur, wenn es schon nah ist, mit Spur zum Auftrittsort. Rennen lockt es an, Ducken bremst es.
> - **B7:** Tag 1 läuft 1,6× langsamer, Georges unerfülltes Versprechen ist gestrichen.
> - **B8:** Die Demo endet nach Nacht 3.
>
> Nicht im echten Spiel durchgespielt, nur Selbsttest und Einzelbilder.

1. **Der Bauwagen ist eine Festung, draußen ist es tödlich, und Heilung gibt es nicht.** Das ist der Kern des Balance-Problems.
   - Bei geschlossener Tür hämmert das Biest nur.
   - Eine Fackel macht dich 60 s unangreifbar, und die Kiste füllt täglich auf 3 auf.
   - Den Hubschrauber kann man um 3:29 rufen, dann sind es nur ~80 s Wartezeit.
   - Draußen tötet die Raserei auf Albtraum mit 2 Treffern.
   - Im Story-Spiel gibt es nach Tag 2 **keine Heilung** mehr, jeder Wolfsbiss bleibt.
   → Vorschlag:
   - begrenzte Heilung (Verbandszeug, Erholung am Feuer)
   - ab Phase 3 bricht die Tür auf oder das Kabel wird herausgerissen (`cable_cut` ist schon da)
   - Fackeln nur über Lieferungen
   - mindestens 4–6 Spielstunden Wartezeit auf den Hubschrauber
2. **Leerlauf nach `free`.**
   - George wird zum Punktezähler.
   - Auf Edwins Lager und Überreste reagiert niemand.
   - Gesprochene Zeilen landen nicht im Tagebuch.
   - Nachts gibt es keinen Schlaf, also 6 Echtminuten im Wagen sitzen.
   → George reagiert per Funk auf Funde und Phasen, ein kleines geskriptetes Ereignis pro Nacht, `say()` ins Tagebuch.
3. **Die Isolation ist unglaubwürdig.** George schickt einen Wagen mit Lieferung in 1,5 h, aber Reifen dauern „ein paar Tage“, und niemand nimmt den Jäger mit. Laut `IDEEN.md` ist George nur über Funk da, liefert aber persönlich.
   → Zum Beispiel blockieren gefällte Stämme die Straße, und die Lieferung wird an der Sperre abgestellt.
4. **Schwierigkeitsgrad verschiebt die Eskalation kaum.** Phase 3 ist auf jedem Grad ab Nacht 4 erreicht (`creature.gd:131-133`). → Die Nacht-Untergrenze je Schwierigkeitsgrad festlegen.
5. **Der falsche George ist keine Entscheidung.**
   - Seite 4 erklärt den Trick schon.
   - Der Geisterfunk kann vorher kommen.
   - Der Gedanke „Um diese Uhrzeit?“ folgt sofort.
   - Die +2 Beweise gibt es auch, wenn man nicht hingeht.
   → Vorwegnahmen streichen, eine Belohnung fürs Hingehen und Überleben (Funde an der Fichte).
6. **Das Biest teleportiert und ignoriert Schleichen.** Beobachten und Schreckmomente setzen es direkt neben dich, also lügen Spuren und Peilung. `player.noise` liest nur die Tierwelt.
7. **Tag 1 ist zu knapp.**
   - 40 s pro Spielstunde, also 8–18 Uhr in 6:40 Echtminuten.
   - Ab 17 Uhr fällt die Pflicht-Rehjagd weg.
   - Georges „Morgen früh zeige ich Ihnen die besten Stellen“ wird nie eingelöst.
   → Tag 1 langsamer laufen lassen oder den 18-Uhr-Funk an den Fortschritt koppeln.
8. **Die Demo endet an Tag 3**, noch vor allem, was unheimlich ist (Nachahmungen, falscher George). → bis Nacht 3 verlängern.

### C. Grafik

> **Stand 9.12.: C1–C4 und die Wetterpunkte aus C5 umgesetzt.**
> - C1: Herbstlaub in Ocker, Rost und Gold. Die Palette hat 4 neue Töne (Olivgrau, Ocker, Rostbraun), helle Töne sind kaum noch warm.
> - C2: Das Raster wird auf kontrastarmen Flächen auf 30 % gedämpft.
> - C3: Der See ist dunkler, mit hellem Ufersaum und Glanzstreifen auf den Wellen.
> - C4: Das Biest beobachtet tags gebückt. Beim Brüllen greift es vornübergebeugt mit beiden Armen nach vorn.
> - C5: Wetternebel ist kühles Grau (auch Sonnenhof und Himmel unter dem Horizont), der Bodennebel ist morgens nicht mehr braun, Regentropfen sind breiter.
>
> **Stand 12.12.: C5 komplett.**
> - Kronen: nahe Ballen feiner unterteilt, die Unterseite ist knubbelig statt flach (Fernansichten neu gerendert).
> - Bauwagen: Mondlicht durch die Fenster (bläulich, folgt Nacht und Bewölkung), Fenster schimmern schwach.
> - Ärmel: Stofftextur mit Falten und Naht.
> - Fußspur: Ballen, schmaler Mittelfuß, Ferse, fünf Zehen mit Krallen, heller Rand.
> - Wiese: Flecken mit kurzem, gelblichem Gras zwischen höheren Büscheln statt gleich hoher Halme.

1. **Lachsfarbene Flecken (hoch).** Oranges und rotes Herbstlaub (`forest.gd:25` `LEAF`) sowie heller Dunst fallen in der Palette auf den Hautton. Laubkronen sehen dann aus wie Zuckerwatte oder Pilze, Wolken wie Sandsturm. ✔ selbst angesehen.
   ![Lachskronen](kritik_bilder/35_watch_tag.png)
   → Herbstlaub ins Ocker oder Rostbraun schieben, einen gedämpften Ocker- oder Olivton in die Palette aufnehmen.
2. **Bayer-Raster auf großen Flächen zu stark.** Himmel, Nebel und Wasser wirken wie Zeitungsdruck (`palette` 0.12, `look.gd:9`). Das Wildkamerabild mit schwachem Raster sieht ruhiger aus. → Raster auf ruhigen Flächen abschwächen.
3. **Der See ist nicht als Wasser erkennbar.** Das ist kritisch, weil die Anfangsszene über den See blickt. ✔
   ![See](kritik_bilder/03_see_tag.png)
   → dunklere Fläche, klare Uferkante, gespiegelte Silhouetten oder Glanzstreifen, Schilf.
4. **Das Biest bei Tag** wirkt auf 6–12 m wie eine blasse Strichpuppe, auf 25 m wie eine Birke. Die Brüll-Pose sieht aus wie eine T-Pose.
   ![Biest Tag](kritik_bilder/31_biest_12_wiese_tag.png) ![Brüllen](kritik_bilder/28_biest_8_nacht_roar.png)
   → gebücktere Silhouette, Arme bis zum Boden, Brüllen mit Armen nach vorn oder unten.
5. **Weitere Punkte:**
   - Wetter liest sich schwach: Regen ist kaum sichtbar, Nebel wird beige.
   - Nahe Laub- und Kiefernkronen zeigen von unten riesige flache Polygone.
   - Bauwagen innen: Ohne Lampe ist alles schwarz, es fällt kein Mondlicht.
   - Der Ärmel ist ein glatter Zylinder.
   - Fußspuren sind nur Flecken, keine Fußform.
   - Gras auf Lichtungen wirkt wie ein Maisfeld.

### D. Ton, Oberfläche, Bedienung

> **Stand 12.12.: D1–D9 umgesetzt.**
> - D1: Oberfläche ganzzahlig skaliert (automatisch 1×/2×/3× nach Fensterhöhe, oder fest in den Einstellungen).
> - D2: Tasten änderbar (Einstellungen → Steuerung), Gamepad (Sticks, Trigger, Knöpfe, Menü per Fokus). Tastennamen in allen Texten folgen Belegung und Gerät (`G.keys_in`, aus `G.L`).
> - D3: Helligkeitsregler (Gamma im Bildfilter).
> - D4: Geräusch-Untertitel standardmäßig an, ergänzt um Nachahmung, Schrei, Holzschlag, Schritte, Geisterfunk und Donner.
> - D5: Zeilen mit Eingabe (Gamepad: Kreuz rechts) überspringen, das Protokoll steht im Tagebuch.
> - D6: Sicherheitsabfragen bei Hauptmenü, Beenden und Überschreiben.
> - D7: Menüklicks trocken (Bus „Ui“). Welt-Geräusche laufen über den Bus „World“ und klingen im Bauwagen dumpf (Tiefpass).
> - D8: Symbol-Ersatzschrift (Segoe UI Symbol, ungeglättet) für ✓ ○ ● ▲ ☾ ✉. Die Karte nutzt die Pixelschrift.
> - D9: Regler und Schalter als Pixelgrafik, sichtbarer Fokusrahmen. Der Entwicklermodus ist im Release gesperrt. Die Tastenhilfe nennt Ducken und Rennen.

1. **Keine UI-Skalierung:** `stretch/mode="disabled"` ✔. Bei 1440p oder 4K wird die 16-px-Schrift winzig. → `canvas_items` oder ein ganzzahliger Faktor 1×/2×/3×.
2. **Keine Tastenbelegung, kein Gamepad.** 31 Texte nennen die Tasten fest. Für Steam und Steam Deck ist das ein Mangel.
3. **Kein Helligkeits- oder Gamma-Regler**, obwohl die Nächte fast schwarz sind.
4. **Geräusch-Untertitel** sind standardmäßig aus ✔ und lückenhaft: Es fehlen Nachahmung, Schrei, Holzschlag, Schritte des Biests, Geisterfunk und Donner.
5. **Dialog:** Zeilen laufen automatisch durch, ohne Überspringen und ohne Protokoll.
6. **Keine Sicherheitsabfragen** bei „Hauptmenü“, „Beenden“ und beim Überschreiben eines Speicherplatzes.
7. **Ein Hall für alles:** Auch Menüklicks hallen nach. Innen klingt das Biest genauso wie draußen.
8. **Schrift:** Pixel Operator fehlen ✓, − und die Runlog-Symbole, dort springt die Systemschrift ein. Die Karte nutzt `ThemeDB.fallback_font` in 12–15 px.
9. **Weitere Punkte:**
   - Einstellungen mit Godot-Standard-Reglern.
   - Der Entwicklermodus ist für Spieler sichtbar.
   - Die Tastenhilfe nennt weder Ducken noch Sprinten.
   ![Einstellungen](kritik_bilder/ui_einstellungen.png)
10. *Nicht mehr aktuell:* Der Ton-Prüfer bemängelte 8 Töne auf −30 dB. Im Worktree stimmt das zwar, dein neuerer, uncommitteter Mix im Haupt-Checkout hat sie aber schon auf −24 bis −13 dB angehoben.

### E. Technik und Release

> **Stand 12.12.:**
> - E2: Entwicklermodus, F9 und alle Test-Optionen gibt es nur in Debug-Builds (`G.dev_allowed()`).
> - E3: „Skripte“ wird jetzt selbst gemessen (`bench_clock.gd`, ~3 ms Median bei ~10 ms Bildzeit), `--benchprof` zeigt die Zeit je System. Die Interaktionssuche und ferne Tiere sind billiger geworden.
> - E4: Den toten Tier-Bau entfernt, `LAIR_SPOTS` erklärt (Plätze 1–3 sind Attrappen).
> - E5: Schalter für VSync und FPS-Anzeige, Ladeanzeige, Windows-Symbol `assets/icon.ico` im Export (`tools/make_icon.gd`).
>
> Offen: E1 (GodotSteam braucht einen Download und die eigene App-ID) und die übrige Wartbarkeit aus E4.

1. **Steam ist nicht angebunden:** GodotSteam fehlt, die App-ID ist 480.
2. **Entwicklermodus und Test-Optionen funktionieren auch im Export:** F9, `--shot` und andere Test-Optionen. → in Release-Builds sperren (`OS.is_debug_build()`).
3. **CPU-gebunden:** „niedrig“ spart kaum Bildzeit (8,8 statt 9,9 ms), Spitzen bis 40 ms. Der Wert „Skripte“ in `--bench` ist unplausibel, er ist größer als die gesamte Bildzeit.
4. **Wartbarkeit:**
   - 14.200 Zeilen mit 2.261 Zugriffen auf `G`, Systemverweise untypisiert
   - Riesendateien: `story_flow.gd`, `items.gd`, `creature.gd`
   - toter alter Tier-Bau in `wildlife.gd:111-213`
   - nur Index 0 von `LAIR_SPOTS` wird genutzt
5. **Fehlende Einstellungen:** kein VSync- und kein FPS-Schalter, keine Ladeanzeige, kein Windows-Icon im Export.

### F. Texte und Stimmigkeit (Kleinkram, ein Durchgang)

- **Widersprüche:**
  - Die Haarprobe ist „dunkel, grob, 20 cm“, das Biest ist aber aschgrau und fast fellos (`clues.gd:482`).
  - „Bärenfalle“ gegenüber „Fangeisen“.
  - Im Tagebuch steht „endet mitten im Satz“, der Satz ist aber vollständig.
- **`STORE.md` passt nicht zum Code:**
  - Edwin heißt dort „Revierförster“, im Code ist er Jäger.
  - Auf Deutsch ist er „seit Wochen“ verschwunden, auf Englisch „for days“.
  - „George schickt dich“ stimmt nicht.
- **Englische Texte:**
  - „Waidmannsheil“ → „good hunting“, außerdem wünscht sich der Jäger das selbst.
  - Steife Sätze: „I will take that.“
  - Fehlende Artikel: „Examine torn deer“.
- **Uneinheitlich:**
  - Die Erzählstimme mischt Ich und Du.
  - Die Rufzeichen wechseln zwischen „George an Camp“ und „George an Bauwagen“.

---

## Vorgeschlagene Reihenfolge

1. **Fehler-Paket (1–2 Tage):** A1–A7 und der Text-Durchgang F. Danach ein Selbsttest, der Speichern → Laden → `apply` prüft.
2. **Balance-Paket:**
   - Heilung
   - Wagen und Fackeln entschärfen
   - Hubschrauber-Wartezeit
   - Falle als echter Sieg-Weg
   - Eskalation je Schwierigkeitsgrad
3. **Grafik-Paket:** Lachsflecken, Raster, See, Biest bei Tag, Brüll-Pose.
4. **Story-Mittelteil:** George reagiert auf Funde, ein Ereignis pro Nacht, die Isolation glaubwürdig machen, der falsche George als Entscheidung.
5. **Release-Paket:**
   - UI-Skalierung
   - Tastenbelegung und Gamepad
   - Helligkeitsregler
   - Untertitel an
   - Spielstände härten
   - GodotSteam
   - Entwicklermodus im Export sperren

Die vollständigen Einzelberichte und alle Testbilder liegen (vorübergehend) in `C:\Users\gideo\AppData\Local\Temp\claude\s\722871118087\scratchpad\kritik\`.
