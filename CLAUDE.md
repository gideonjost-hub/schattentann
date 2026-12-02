# Schattentann – Projektnotizen für Claude

Singleplayer-Horror-Jagdspiel im Wald (Ego-Perspektive). Genre und Mechaniken sind
an Kryptiden-Jagdspiele angelehnt, aber **eigenständig**: eigener Name, eigene Kreatur
("Der Hohle": ~3 m, zottiges Fell, Geäst-Geweih, leuchtende Augen), eigene Welt.
**Kein Nachbau von BIGFOOT** (keine Namen, Figuren, Orte oder Looks daraus übernehmen).
Referenzbilder des Nutzers dienen nur als Vorlage für Stimmung, Licht und Dichte
(bei Tieren: Farben und Proportionen, z. B. Reh rotbraun mit hellem Kinn, Wolf grau-beige mit dunklem Sattel).

## Regeln des Nutzers
- **Nur Code**: Three.js + JavaScript + Bun. Keine externen Modelle, Texturen oder Sounds.
  Alles prozedural (Canvas-Texturen, Shader, WebAudio-Synthese).
- Sprache im Spiel und im Chat: **Deutsch**.
- Lautstärke: lieber leise. Standard ist Gesamt 45 %; beim Testen keine Ton-Orgien
  (Simulationen im Zeitraffer erzeugen viele Sounds auf einmal).

## Starten
```
bun install
bun run dev        # http://localhost:3000 (Bun.serve + HTML-Import, Hot Reload)
```
Neue Dateien unter `src/` werden vom Hot Reload erst nach einem Neustart des Servers beobachtet.

## Aufbau (src/)
| Datei | Inhalt |
|---|---|
| `main.js` | Einstieg, Spielschleife, Grafikstufen, `G.applySeed()` (Welt aus Startwert), `G.setDifficulty()`, `G.advanceTime()` (Uhr; auch die Bots nutzen sie). `window.G` zum Debuggen, `G.heightAt` |
| `menu.js` | Alle Menüs (`initMenus({ applyQuality, getQuality })`). Startbildschirm: linke dunkle Spalte (`.menu-col`) mit Titel und Hauptmenü **Fortsetzen** (zuletzt gespeicherter Platz, `latestSlot()`, Untertitel zeigt welchen; ohne Stand ausgegraut) · **Neues Spiel** · **Spiel laden** · **Einstellungen** · **Verlassen**. Unterseiten `.menu-page` (`#page-new/-load/-settings/-quit`) erscheinen neben dem Menü (`showPage()`, nochmal klicken oder Esc = zu). Neues Spiel: Geschichte, Schwierigkeit, Platzwahl (erster freier vorgewählt, belegter Platz braucht zweiten Klick „wirklich überschreiben?“). Verlassen blendet ab und ruft `window.close()` (geht bei Tabs ohne Vorgeschichte), sonst Hinweis „Tab schließen“. Pause, Einstellungen (Lautstärke, Grafik, Maus, Sichtfeld, Y umkehren, Untertitel, Entwicklermodus + Test-Knöpfe), `Input.onLockChange`. `G.menu.newGame(slot, diff)` / `continueGame(slot)` / `rebuild()` / `showPage(name)` = dieselben Abläufe wie die Knöpfe (für Tests) |
| `titlescreen.js` | Startbildschirm-Szene `G.title` (läuft, solange `!G.running`): das Camp um 15:30, kaum Dunst, langsame Kamerafahrt schräg vor dem Bauwagen (Punkte in Wagen-Koordinaten `CAM_A`/`CAM_B`/`LOOK`, Tür = +z; der Wagen steht rechts vom Menü; `A`/`B`/`look` live änderbar). Alle 25–45 s steht der Hohle 24–42 m entfernt auf Wiese/Waldkante (`spot()`: im Bild rechts vom Menü per `project()`, Sichtlinie frei – auch nicht hinter dem Wagen –, kein Stamm), sieht her, dreht um und geht zurück zwischen die Bäume, dann leichtes Flackern. Ton startet bei der ersten Eingabe (Vögel, Wind, fernes Klopfen). Leiht sich Spieler, Kreatur, Ego-Modell und gibt sie in `stop()` zurück – `stop()` läuft VOR `applySeed`/`loadGame` (menu.js, `loadGame(slot, before)`). Layout in style.css („Titelbildschirm“), Logo blendet Buchstabe für Buchstabe ein |
| `captions.js` | Untertitel für Geräusche (Einstellung, aus): umhüllt zentral die Ton-Funktionen in `LABELS` (audio.js) und zeigt „[Klopfen · vorne links · fern]“ – Richtung relativ zum Blick, Entfernung nah < 25 m / fern > 90 m, eigene Geräusche (< 3 m) stumm, Wiederholsperre je Text (`REPEAT`), Wichtiges (Stimme, Schritte im Takt, Wurf, Brüllen, Falle) gold. Neue Ton-Funktionen der Welt dort eintragen |
| `runlog.js` | Spielprotokoll `G.runlog`: hängt sich (wie captions.js) an `hud.note`, `addEvidence`, `player.damage`, `creature.setState/takeDamage`, `G.end` und zeichnet Ereignisse auf (`events`: note/ev/hurt/enc/hit/phase/fire/scare/task/night/end, Ursache des Schadens aus der Angreifer-Position), dazu alle 15 s eine Stichprobe (Leben, Abstand zur Kreatur, Beweise). Wird im Spielstand mitgespeichert; am Ende in `localStorage schattentann.runs` (letzte 8). Endbildschirm: `renderReview()` = 7 Kacheln, Verlaufsdiagramm (Leben, Beweise, Nächte als Bänder, Begegnungen/Verletzungen als Striche), wichtigste Momente; Knopf „Protokoll kopieren“ (`text()`). Konsole: `G.runlog.summary()`, `G.runlog.runs()` |
| `scares.js` | Inszenierte Auftritte (Zustand `scare`, ab Phase 1, nachts, frühestens alle 7 min, aus dem Ereignis-Timer in `sRoam`): **fenster** (im Bauwagen: kauert vor einem Fenster, das man gerade nicht ansieht, Atmen + Schlag gegen das Holz), **quer** (läuft in 20–30 m quer durch den Blick), **rand** (steht reglos 15–24 m schräg vor einem; schaut man genau hin, setzt die Lampe aus – `player.flicker` – und es ist weg). Davor 2,5–4 s Stille (`audio.hush`: Wind, Grillen, Vögel verstummen, spätestens nach 30 s zurück). Gesehen → `sting`, Protokolleintrag. Haltung über `data.hunch`/`data.crouch`. Testen: `G.scare("fenster" | "quer" | "rand")` |
| `events.js` | Mittelteil `G.events`: ab Tag 2 morgens (8–12 Uhr) ein Funk-Auftrag der Försterei – Riss ansehen (neuer Kadaver), Sichtung prüfen (frische Spur, `walkTrail`), Wildkamera an einem Wechsel aufstellen; Ort 150–380 m vom Camp, auf Karte (Ring „Auftrag“) und Kompass (!). Erledigt (Foto bzw. Kamera < 35 m) = +3 Beweise, +5 Patronen. Nachts höchstens ein Ereignis (65 %): Wölfe in der Nähe, Nebelbank, Schrei in der Ferne (frischer Riss dort), Wildkamera zerstört (ab Phase 1). Im Spielstand. Konsole: `G.events.newTask(art)`, `G.events.nightEvent(art)` |
| `selftest.js` | Automatische Prüfungen: `await G.selftest({ worlds: 120 })` im Startmenü (danach neu laden). Prüft viele Welten (Höhle/Nest trocken + flach, Albrechts Seiten und alle Spuren an Land und auf der Karte, gleicher Startwert = gleiche Welt), Schwierigkeitsgrade, Spielstand speichern → laden → speichern identisch (eigener Platz 99), Menüs, Untertitel-Anbindung, Protokoll + Auftrag im Spielstand, 30 Auftragsorte. Fand gleich einen Fehler: Kratzbäume lagen teils im Randwald auf den steilen Grenzhügeln (jetzt nur Bäume < 340 m vom Zentrum, Höhe < 50) |
| `state.js` | `CFG` (Kartengröße 800 m, Camp, See, Höhle, Hütte, 40 s = 1 Spielstunde), globaler Zustand `G`, `DIFFS` (Wanderer/Jäger/Albtraum: `dmg` an dir, `hp` der Kreatur, `fire`, `phase` = Versatz der Beweis-Schwellen, `cool` = Angriffspause) → `G.diff`/`G.D`, gesetzt über `G.setDifficulty()` (main.js). `G.seed` = Spurenverteilung; jedes neue Spiel `clues.reset(zufall)`, Spielstand speichert den Startwert |
| `terrain.js` | Höhenfeld (`heightAt` exakt wie Mesh), Straße, Walddichte, See. Um den See (bis 3,4 r) wird die Senke per `smax` zu einer Uferwiese knapp über `WATER` angehoben (sonst hing die Wasserfläche über tieferem Gelände); Seebecken mit verrauschter Uferlinie (Ufer bei ~1,15–1,5 r, Wasserscheibe 1,75 r) |
| `save.js` | 4 Speicherplätze in `localStorage` (`schattentann.save.1`–`.4`, alter Einzelstand wird nach Platz 1 übernommen), aktueller Platz `G.saveSlot`; Startmenü `buildSlots()` (menu.js) zeigt je Platz Tag/Zeit/Beweise/Schwierigkeit/Albrechts Seiten/Datum mit Fortsetzen, Löschen (zweiter Klick bestätigt) oder Neues Spiel; Pause: „Speichern & Hauptmenü“ (speichern + neu laden). Autosave alle 2 min, bei Tageswechsel, Pause und `pagehide`; `loadGame(slot, before)` wendet den Stand auf die frisch gebaute Welt an. Gespeichert: Zeit, Beweise, Spieler, Inventar, platzierte Objekte (`items.spawnPlaced`), Kreatur, Spuren-Flags (gesetzte Spuren per Index bis `clues.seedCount`, frische Risse extra), Fußabdrücke, Fortschritt (Lieferungen als Kennungen `goodsToSave`), Camp, Peilungen. Nicht: Fotos, Wildtiere. Spielende löscht den Stand |
| `hunt.js` | Jagd (`G.hunt`): 5 Hochsitze an Waldrändern mit freiem Sichtkorridor (keine Stämme/Kronen auf der Blickachse 3–55 m, `lookYaw`), Plattform 3,4 m als `addFloor` + Brüstung als Wände nur in Plattformhöhe; [E] hoch/runter (Teleport). Auf dem Sitz `player.elevated` → Wölfe/Keiler beißen nicht. Kreatur-Angriff auf Sitz → rüttelt (3× = Sturz, 22 Schaden), dazwischen 1,6 s `freeze` für einen Schuss. Blutspur: `creature.takeDamage` → `wound`/`bleed`, Tropfen alle 1,4–5 m für ~3 min, [E] Blutprobe +2 je Wunde, Richtung zum nächsten Tropfen. Nest im Versteck mit Leuchtfackel anzünden (+3, `nestBurned` → keine Heilung mehr in `sRest`, Kreatur stürmt los) |
| `story.js` | Albrechts Spur (`G.story`): Notizbuch in der Hütte endet am 16. Okt. mitten im Satz; 7 herausgerissene Seiten (17.–23. Okt., Text in `PAGES`) auf der Strecke Hütte → Höhle, je nach `G.seed` etwas anders verteilt: Pfähle mit rot-weißem Absperrband (flattert), Seite 4 in Albrechts verlassenem Lager (+2, eigene Markierung), Seite 7 bei seinen Überresten im Unterschlupf (+3). Seiten selbst geben keine Punkte (Geschichte), Tagebuch-Abschnitt `hud.storyHTML()`, Karte zeigt gefundene Seiten + gestrichelten Bereich der nächsten. Freiflächen ohne Gras: `world.CLEARINGS` + `grass.refresh()`. Die Seiten erzählen genau die Nachahmung, die man danach selbst erlebt |
| `weather.js` | Wetter (`G.weather`): klar/nebel/regen/gewitter, Wechsel alle 3–8 Spielstunden (erster Tag bis 18 Uhr klar), Stärken `k.fog/rain/cloud/dark` weich geglättet. `tick()` = Logik (auch für Bots), `update()` + Regenschlieren (LineSegments um die Kamera, nicht unter Dächern). Wirkt auf sky.js (Nebel, graue Decke, dunklerer Tag, Blitz), Kreatur-Sicht (`sightK`, Blitz = taghell), Feuer (Regen +35 % Verbrauch; mit +60 % ging es in Bot-Läufen ganze Nächte aus), Spuren (Regen wäscht Abdrücke/Blut > 2 h weg), Ton (`setRain`, `thunder`) |
| `sim.js` | Balancing-Bots: `await G.sim({ strategy, days })` – sammler (kennt alle Spuren), jaeger (+ Fallen/Fleisch), entdecker (kennt nichts, erkundet), zoegerlich (langsam, 220 m ums Camp). Spielt ohne Rendern/Ton gegen die echten Systeme (~2 s pro Spieltag), misst Meilensteine 5/12/20/30/35, Feuer, Schaden, Abholung. Danach Seite neu laden. Serien am besten in iframes |
| `world.js` | Terrain, Felsen, Stämme, Büsche, Camp (Feuer, Wohnwagen, Laterne, Kiste), Försterhütte, Höhle, Kollisionsgitter, `lineBlocked`, Karte |
| `vegetation.js` | Bäume aus Zweig-Karten mit LOD-Chunks (nah/fern), Büsche, Gras/gebogene Farne/Schilf/Falllaub in Zellen um den Spieler, `FallingLeaves` (fallende Blätter am Tag) |
| `lawn.js` | Dichter Grasteppich (`world.lawn`): Büschel aus 10 kurzen Halmen in 8-m-Zellen um den Spieler, je Bild höchstens 3 neue Zellen (beim Teleport alle). Farbe nah an der Bodenfarbe, damit das Ausblenden (patchFoliage `fade`) nicht auffällt; im Wald dünner, Wege/Camp/Lichtungen frei. Stufe `QUALITY.lawn = [Zellradius, Büschel je Zelle]`. Kosten (mittel, Wiese): ~1 ms, ultra ~3,4 ms |
| `campProps.js` | Firstzelt (Stoffbahnen, Tür, Leinen, Heringe), Pickup (Kabine extrudiert, Ladefläche, Felgen, Grill), Ausrüstungskiste (Bretter, Metallecken, Seilgriffe) |
| `cabin.js` | Begehbarer Forst-Bauwagen (ersetzt den alten Wohnwagen): Wände als `ShapeGeometry` mit Tür-/Fensterausschnitten (Außen- + Innenschale, Bretter-Canvas-Texturen, UV in Metern), Bogendach, Treppe, offene Tür, Schild „Forstamt Talbach“. Innen: Funkstation (Bernstein-Anzeige, grüne Strom-LED, rote LED blinkt bei Ungemeldetem/Lieferung), 2×2 Röhrenmonitore mit Canvas-Atlas (`monitor.updateCabinScreens` rendert live, wenn man < 18 m entfernt ist), Pritsche (ausruhen), Ofen, Pinnwand, Deckenlampe. Außen Antennenmast mit Yagi + rotem Blinklicht. Lokale Maße in `CABIN` |
| `routes.js` | Entwicklermodus (früher Routen-Modus): `?routen`, F9 oder Schalter „Entwicklermodus“ im Start-/Pausemenü, gespeichert in `localStorage schattentann.dev`. Infokasten unten links (Zustand, Phase/Wut, Ziel, Angriffsbereitschaft, Camp sicher?, Blut, Nachahmungen, Überfall-Sperre, Wetter, Feuer/Strom, eigene Lage), Kreatur-Zustand auch auf der Karte. Test-Knöpfe im Pausemenü (`action()`): +1 h, +6 h, Nacht, Wetter weiter, Kreatur herholen, Wut +1, Heilen, +5 Beweise. Kreatur (rot), Rehe (orange), Wölfe (blau) dauerhaft markiert (durch Wände), Spuren als Linien, Ziel der Kreatur gestrichelt, Infokasten, Routen auf der Karte [M] |
| `debug.js` | `await G.debugAnimals()` = Kontrollbild aller Tiere/Haltungen (eigene Liste + Raster möglich, Ansichten side/front/front3/close, Debug-Optionen noFur/furNoShadow/furA2C); `await G.debugSheet()` rendert 6 feste Kontrollansichten (Camp, Wiese, Wald, See, Dämmerung, Nacht) als ein Rasterbild; `await G.debugHands()` zeigt Ego-Zustände (Ruhe, Abzug, Repetieren, Nachladen, Kamera) + Pickup/Kiste; `await G.debugCreature()` = der Hohle in 13 Haltungen (Stehen, Gesicht, Hand, Gehen, Anschleichen, Sprint, Brüllen, Ausholen, Schlag, Wurf, Tod, Nacht; sucht selbst eine freie Wiesenstelle, Kamera relativ zur Kreatur, eigene Liste möglich, z. B. 1 Spalte 800×400 für Nahaufnahmen) – EIN Screenshot statt vieler |
| `sky.js` | Tag/Nacht, Sonne, Nebelfarben, setzt Atmosphären-Uniforms. Himmels-Shader zeichnet Wolken (fbm auf Wolkenebene, Selbstschatten, Dämmerungsfarben), Sterne und Mond selbst, damit Wolken sie verdecken. Nacht: tiefblauer Himmel (`NIGHT_TOP/HOR`, Horizont heller als der Wald → Kronen als Silhouette), nachts weniger Wolken (`cloudCover` steigt; kleiner Wert = MEHR Wolken), bläuliches Mondlicht, setzt `ATMO.uNight` |
| `player.js` | Bewegung, Ausdauer, Leben, Taschenlampe (+ Streulicht im Nebel) |
| `items.js` | Gewehr mit Zielfernrohr (Modell: Tubus, Glocken, Türme, Ringe, Linsen; `updateScope()`: Anlegen `aimK`, ab 0,85 Scope-Ansicht mit FOV 12 = 6×, Viewmodel aus, Atem-Schwanken `player.aimSwayX/Y` je Bewegung/Ausdauer/Leben, Shift = Atem anhalten ~4 s, danach Zittern; Streuung 0,0005; Overlay `hud.setScope()` mit Absehen, nachts rotem Leuchtpunkt, wandernder Austrittspupille), Kamera, Wildkameras (IR-Bilder per RenderTarget), Fallen, Köder, Fackeln, Fernglas, Klopfholz; `attachHands()` legt pro Ausrüstung Griff fest (`at` Handflächenmitte, `fwd` Fingerrichtung, `up` Handrücken, `elbow`) |
| `hands.js` | Ego-Hände: Halbfinger-Lederhandschuhe (Finger mit 3 Gliedern, Daumen, Knöchel, Naht, Haut + Nägel an den Kuppen), gerippter Strickbund, Jackenärmel mit Falten. `GRIPS` = Haltungen (fist, trigger, cradle, wrap, shutter, palmUp). 1 Mesh pro Arm |
| `creature.js` | KI der Kreatur: `class Creature extends CreatureBody`, Zustände (rest, roam, stalk, freeze, charge, throw, leave, flee, investigate, bait, hunt, feed, sabotage, trapped, scare, dead), Eskalationsphasen 0–3, Wahrnehmung, Reaktionen, Steinwurf, `BAL` |
| `creatureBody.js` | Körper der Kreatur (Basisklasse `CreatureBody`): `build()`, `addFur()`, `roar()`, `legPose()`, `animate()`, `deathAnim()`. Modell (Dez. 2026): hager – schmale Taille, Rippen + eingefallener Bauch nackt, Buckel, Arme bis unter die Knie, Hände mit 4 langen Krallenfingern (`arm.fingers`, krümmen per rotation.z), Füße mit Krallenzehen (`leg.ank`), nacktes Gesicht (Stirn, Brauenbögen, tiefe Augenhöhlen mit hellem Punkt, kurze Schnauze, Zähne, aufklappbarer Kiefer `jaw`), knorriges Geweih mit Flechten. Nackte Teile je Gelenk zu einem Mesh mit Eckfarben (`bare()`), Fell nur auf Meshes ohne `userData.noFur`, `userData.furMask(p, n)` hält Gesicht/Brust frei |
| `wildlife.js` | KI: Rehe (Gruppen: Ricke + Kitz(e) / Bock; äsen, ruhen liegend v. a. mittags, trinken am See über `shorePoints()`, fliehen), Wildschweine (Rotte: Bache + Frischlinge / Keiler; wühlen, Angriff wenn < 7 m und Keiler oder Jungtiere dabei), Wolfsrudel (erst heulen, dann ggf. an Kadaver fressen, dann anschleichen, kreisen, zuschnappen). Jungtiere `follow` der Mutter (`a.mother`). Alle hinterlassen Fährten (`G.clues.addAnimalPrint`) |
| `progress.js` | Spielfortschritt: Beweise per Funkgerät (Wohnwagen) melden → Stufen `TIERS` (5: +2 Wildkameras/15 Patronen, 12: Nachtsicht [N] + 2 Lockrufe, 20: Großkaliber ×1,7 + schwere Fangeisen ×2,5 Haltezeit, 35: Abholung, Hubschrauber erst im Morgengrauen 5:30, mind. 2 h → `extractionTime()`). Lieferung kommt 1,5 Spielstunden später an die Kiste (`collectDelivery` vor normalem Auffüllen). Wolfsfelle → 6 Patronen. Aufgabenliste (`objectives()`) im HUD oben rechts + Tagebuch |
| `camp.js` | Camp-Versorgung `G.camp`: Lagerfeuer `fuel` (brennt ~4,6 min = 7 Spielstunden/100 %, Holz +30 %, eine Nacht ≈ 5–6 Scheite), Holz tragen (max. 4) vom Stapel (5/Tag) oder von umgestürzten Stämmen (`world.logs`, je 2/Tag); Generator hinter dem Wohnwagen (`gas`, Kanister +60 %, verbraucht nur nachts/bei offenem Monitor) für Lampen + Monitor. Feuer aus → `creature.campSafe()` false, Wölfe kommen ins Camp |
| `monitor.js` | Kontrollraum: Overlay "monitor" (Monitor am Wohnwagenfenster) zeigt alle Wildkameras live (`items.renderCamCanvas(o, canvas, true)`, reihum ~10 Bilder/s, ohne Schatten-Neuberechnung), Alarmrahmen 6 s nach Auslösung, zerstörte Kameras = "KEIN SIGNAL" |
| `birds.js` | Krähenschwärme (3 InstancedMesh: Körper + 2 Flügel): picken am Boden, fliegen krächzend auf, wenn der Hohle < 55 m kommt (Warnsignal), bei Schüssen (`scare`) oder wenn der Spieler zu nah ist; kreisen, landen woanders |
| `fauna.js` | Varianten: Reh 0 Ricke / 1 Bock / 2 Kitz (gefleckt, skaliert ~0,62), Wolf 0/1, Wildschwein 0 Bache / 1 Keiler (Hauer) / 2 Frischling (gestreift, ~0,45). Reh-Proportionen über `deerY()` (Läufe länger) inkl. Skelett `DEER_J2`. Haltungen: `lie` (`LIE_ANGLES`), `howl`, `eat`, `graze` (Wildschwein: wühlen). Fellkarten-Licht-Normale nur leicht angehoben (sonst Flecken zwischen Karten und Körper). Modelle + Animation der Wildtiere: `AnimalRig` = 1 SkinnedMesh Körper + 1 SkinnedMesh Fellkarten, 21 Knochen. Körper aus `tube()` (Catmull-Rom-Röhren mit elliptischem Querschnitt), Vertexfarben, Gangarten Schritt/Trab/Galopp/Sprung, Äsen, Ohren-/Wedelzucken, Augenleuchten. Geometrie pro Variante (Ricke, Bock, 2 Wölfe) einmal gebaut und geteilt |
| `clues.js` | Fußspuren (InstancedMesh-Ringpuffer), Kadaver, Ast-Konstrukte, Kratzspuren, Höhle; Foto-Beweise. Tierfährten (Reh/Wolf/Wildschwein, je 400er-Ringpuffer, `ANIMAL_PRINTS`) mit [E] untersuchbar, aber kein Beweis |
| `audio.js` | komplett synthetisch, Busse: master / amb / sfx; jeder Bus hat einen `world`-Tiefpass für Klänge aus der Welt (räumlich `at()`, Wind, Grillen, Blätter) – im Bauwagen 900 Hz + weniger Hall. Dauergeräusche `updateLoops()`: Generator (tuckert nur mit Strombedarf), Lagerfeuer-Glut (nach `camp.fuel`), Monitor-Brummen. Schuss mit Überschallknall + 5 gerichteten Wald-Echos + Grollen (drinnen: Raumreflexe + Ohrenklingeln), `boltCycle` nach jedem Schuss, `reload(n)` pro Patrone, `dryFire`, `scope`, Schritte je Untergrund (`player.surface()`: grass/leaves/gravel/water/wood/metal), Funk (`radioSquelch`, `radioVoice` = Formant-Silben), `woodBang`. Pegel geprüft: nichts lauter als der Schuss |
| `hud.js` | HUD, Kompass, Karte, Tagebuch, Notizbuch, Endbildschirm (+ Rückblick aus runlog.js). Treffer-Rückmeldung `hurt(a, from)`: roter Rand, roter Bogen in Richtung des Angreifers (`#hitDir`), ab 15 Schaden Blutspritzer am Bildrand (`#blood`, trocknet in ~4 s weg); dazu in player.js Zusammenzucken (`flinch`: Kopf hoch, kippt weg vom Angreifer) und in audio.js Keuchen + ab 20 Schaden Benommenheit (`daze`-Tiefpass vor dem Kompressor) und Ohrenklingeln |
| `index.html` | Ladebildschirm `#loading` (steht vor allen Skripten, zufälliger Tipp per Inline-Skript); main.js blendet ihn nach dem ersten Bild aus und setzt `body.ready` – erst dann läuft das Titel-Intro (Animationen bis dahin pausiert) |
| `render/atmo.js` | Ersetzt Three.js-Nebel-Chunks: Distanz- + Höhennebel, Sonnen-/Mond-Streuung, Taschenlampen-Streulicht. Globaler `Material.prototype.onBeforeCompile` hängt `ATMO`-Uniforms an. `patchFoliage()` = Wind, Gegenlicht, keine Normalen-Umkehr, nachts entsättigt (`uNight`, Dämmerungssehen: Gras nicht gelb) |
| `render/post.js` | EffectComposer: Lichtstrahlen, Bloom, OutputPass, Farbkorrektur/Korn/Vignette. `QUALITY` (niedrig/mittel/hoch/ultra), nachts weniger Sättigung |
| `render/ground.js` | Boden-Shader mit Splat-Attribut (nahe Kachel 2,5 m + ferne Kachel, Makro-Variation, Relief aus Höhen-Alpha) + Triplanar-Patch; alte 256er-Detailtexturen nur noch für Holz |
| `render/groundTex.js` | Boden-Texturen 512² pixelweise (kachelbares fbm + Objekte): Waldboden (Nadeln, Laub, Zweige, Zapfen, Moos), Wiese, Erde (Kiesel, Risse), Fels. RGB = Multiplikator um 0.5, A = Höhe. Schatten werden auf eigener Ebene gezeichnet und EINMAL weichgezeichnet (Blur pro Objekt blockiert die Seite) |
| `render/water.js` | See-Shader (Wellen-Normalmap, Fresnel, Glitzern, Tiefe über Höhentextur), Seerosen. Grafikstufe "hoch": echte planare Spiegelung (gespiegelte Kamera, schiefe Near-Plane, halbe Auflösung, HalfFloat-RenderTarget), nur wenn der See im Bild und < 360 m entfernt ist; ~2,8 ms |
| `render/shapes.js` | `tube()` (Catmull-Rom-Röhre mit elliptischem Querschnitt), `ellipsoid()` – Grundformen für Tiere und Hände |
| `render/textures.js`, `render/halo.js` | Canvas-Texturen (Zweig, Laub, Rinde, Farn), Lichthöfe |

## Wichtige Details
- `atmo.js` muss als erstes importiert werden (passiert in `main.js`).
- Wände/Böden (world.js): `addWall` = Segment-Kollision (in `resolveCircle` für alle Figuren und in `lineBlocked`
  für Sicht/Schüsse/Steine), `addFloor` = begehbare Fläche; Spieler-Boden ist `groundAt()` (Gelände oder Fläche),
  Stufen federn über `landDip`. `world.inCabin(x, z)` / `player.inCabin`. Vegetation spart Flächen aus (`floorAt`).
  Kreatur passt nicht durch die Tür: Angriff auf Spieler im Wagen → läuft zur Tür (`cabin.doorOutside`),
  packt zu, wenn er < 3,6 m entfernt steht, sonst hämmert sie gegen den Wagen (kein Schaden).
- PowerShell-Ersetzungen mit verschachtelten Arrays (`@(@("a","b"))`) werden flachgeklopft → ersetzt dann einzelne
  Zeichen! Dateien lieber mit dem Edit-Tool ändern.
- Eigene `onBeforeCompile` müssen `addAtmoUniforms(shader)` aufrufen, sonst fehlen Nebel-Uniforms.
- Helle Lichtquellen (Flammen, Augen, Lampen) nutzen Farben > 1 für Bloom; Sprites mit `fog: false`.
- Konstante Anzahl Lichter (vorab angelegt), um Shader-Neukompilierung zu vermeiden.
- Ausgeblendetes Fenster (innerWidth 0) → kein Rendern (sonst WebGL-Framebuffer-Warnungen).
- Leistung bei "mittel": ~8 ms pro Bild bei 1024×768 (inkl. 4× MSAA).
- Kantenglättung: Der Composer nutzt einen eigenen HalfFloat-Puffer mit `samples` (MSAA, je Grafikstufe 2/4/8),
  denn `antialias: true` am Renderer wirkt hinter dem EffectComposer nicht. Ausgestanzte Texturen
  (alphaTest) bekommen über `smoothAlpha()` (atmo.js, automatisch in `patchFoliage`) Alpha-to-Coverage.
  Neue Materialien mit alphaTest immer durch `smoothAlpha()` schicken.
- Fellkarten-Texturen: transparente Pixel hell vorbelegen und Strähnen fast weiß zeichnen
  (Farbe aus Vertexfarben), sonst dunkle Säume durch Mipmapping bzw. sRGB-Abdunklung.
- Taschenlampe sitzt ~1 m vor der Kamera. Gegen Ausbrennen: `Player.flashNearFactor()` misst die Entfernung
  der angeleuchteten Fläche (Boden per Höhenfeld, Hindernisse per `lineBlocked`) und dimmt nah auf bis zu 8 %.
- Köder: `counts.meat` (Fleisch von erlegten Rehen/Wildschweinen via `wildlife.interactables()`) wird vor Dosenködern
  ausgelegt (`obj.strong`). Fleisch lockt schon ab Dämmerung (nightFactor > 0,2) aus 520 m, Fressdauer 24 s.
  Unerreichbarer Köder (am Lagerfeuer) wird nach 70 s aufgegeben. Lockruf (Slot 9, `type: "lure"`) ruft nachts alle 45–80 s,
  `creature.hearNoise(..., "lure")` → investigate.
- Overlays mit [E] schließen: read, radio, monitor (nur wenn vor dem Tastendruck offen). Im Funkgerät: [R] melden.
- Tageszeiten: Start 12:00 (`CFG.START_TIME`), Sonne 6:00–19:30 (`CFG.SUNRISE/SUNSET`, Sonnenbogen in sky.js
  stückweise), `nightFactor()` weich 19–22 Uhr bzw. 4:30–6:30, neue Nacht zählt um 21:00. Helligkeit/Nebel
  hängen an `nightFactor`, nicht nur am Sonnenstand (sonst schlagartig dunkel). Nachtnebel bewusst licht.
- Taschenlampen-Streulicht im Nebel (`ATMO.flashI`) nur schwach, sonst entsteht eine weiße Wand.
- Maus: Pointer-Lock mit `unadjustedMovement`, Ausreißer > 220 px pro Ereignis werden verworfen (Kamerasprünge).
- Spielerbewegung: erst Wunschposition auf Steilheit/Wasser prüfen, dann Kollision 3× auflösen, Versatz max. 0,25 m/Bild.
- Overlays: `overlayKeys(before)` in main.js – [E] schließt das Notizbuch nur, wenn es vor dem Tastendruck schon offen war.
  Bei offener Karte (`G.overlay === "map"`) darf man laufen und sich umsehen.
- Wildkamera-Aufnahmen werden 7 s unten links eingeblendet (`hud.showCamShot`), alle im Tagebuch [Tab].
- Boden-Shader: Mipmap-Bias +0,7 (nah) und begrenzte Relief-Ableitungen gegen Flimmern auf "hoch".
- Spiegel-Durchgang rendert ohne Wasser und Ego-Modell und mit `shadowMap.autoUpdate = false`
  (Schatten nicht doppelt berechnen). Wird in `main.js` direkt vor `post.render()` aufgerufen.
- Balancing-Werte der Kreatur stehen gesammelt in `BAL` (creature.js): Beweis-Schwellen 8/18/30
  (max. eine Phase pro erlebter Nacht), Heilung im Versteck 0,6/s, Angriffspause 25–18 s nach einem
  Treffer, Steinwurf 18 Schaden. Am Versteck (< 40 m) flieht es nicht mehr, sondern kämpft.
  Munition: Kiste füllt Reserve auf 20 auf.
- Zeitraffer-Test (eigene Bots, ohne Ton): Camper überlebt 6 Tage (ab Phase 3 bedrängt), normaler
  Spieler stirbt ~Nacht 5, Jäger erlegt es ~Tag 6. Phasen kommen etwa in Nacht 2/3/4.
- Bot-Serie Nov. 2026 (`sim.js`, 16 Läufe à 5 Tage): Entdecker (realistisch) meldet 5 Punkte an Tag 2 früh,
  12 an Tag 2, 20 an Tag 2–4, 35 an Tag 2 Nacht bis Tag 5 → Abholung am Morgen darauf. Allwissende Bots
  schaffen 35 schon an Tag 2. Letzte Nacht vor der Abholung: Treffer bis 44 Schaden, kein Bot gestorben.
  Nachts 1–2 Holzgänge pro Nacht (daher Stapel 5/Tag). Vorher (Abholung nach 1 h, ab 30 Punkten) war sie trivial.
- Kreatur-Bewegung: `moveTo` erkennt fehlenden Fortschritt (3 s) und nimmt einen Umweg (`detourPoint`,
  um den See herum). Früher blieb sie am Seeufer hängen bzw. wurde durch `stalk` ohne Daten zu NaN.
- **Optik prüfen sparsam**: erst mehrere Änderungen bündeln, dann einmal `G.debugSheet()` + ein Screenshot.
  Nicht per Einzel-Screenshots herumlaufen (teuer). Neue Dateien unter `src/` brauchen einen Server-Neustart.
- Horror ab Phase 2 (creature.js): `mimic()` = Menschenstimme aus dem Wald (`audio.mimicVoice` hallo/hilfe, Phase 3 auch "name") oder Klopfen von einem Ort, an dem es nicht ist (verfälscht die Peilung); `mimicStep()` = beim Anschleichen geht es im Takt deiner Schritte mit (12–48 m, nur Ton); `ghostRadio()` = nachts rauscht das Funkgerät „Hier … Talbach“, wenn man < 25 m vom Wagen ist. `maybeRaid()`/`sRaid` = Überfall aufs Camp, wenn du > 110 m weg bist (oder das Camp nicht mehr schützt), höchstens alle 10 min: Generatorkabel (`camp.cableCut`, am Generator flicken), Holzstapel umwerfen oder Feuer austreten (nur Phase 3 / Feuer < 40 %); bei Rückkehr Meldung über `camp.raidNews`.
- Leistung (Spieler-Feedback „keine stabilen 60 FPS auf RTX 3060 Ti“): Ursachen waren Schattenkarte jedes Bild (Zeichenaufrufe im Camp 635 → mit Drosselung 296/612 im Wechsel), 16 Lichtquellen in jedem Shader (jetzt 12: Mündungsfeuer = Kamerablitz, Monitorlicht und Türlampe entfernt bzw. ins Raumlicht, Nestfeuer leiht ein Fackel-Licht) und „hoch“ mit 1,5× Auflösung + 8× MSAA (jetzt nativ + 4×; alte Werte als „ultra“). Sonnenschatten nur jedes 2. Bild (`sky.light.shadow.autoUpdate=false` + `needsUpdate` im Takt, Schattenkamera bewegt sich nur dann mit), Taschenlampe weiter jedes Bild. Neue Lichtquellen vermeiden! Entwicklermodus zeigt FPS, ms, Zeichenaufrufe, Dreiecke.
- Höhle je Welt an einem von 4 Plätzen (`CFG.LAIR_SPOTS`, alle im Gelände eingeebnet und von Bäumen frei), gewählt in `G.applySeed()` (main.js: Höhle, Nest, Spuren, Albrechts Strecke; 777 = alter Spielstand → Nordosten). `world.setLair(i)` baut Felsen + Kollider neu, `CFG.LAIR` wird umgesetzt (inkl. `dir` für Texte: Notizbuch ist eine Funktion).
- Modelle: Försterhütte als Blockhütte (Stämme zu einem Mesh gemerged, Wände als `addWall`, Freifläche gegen Gras), Hochsitz als geschlossene Kanzel (Bretter-Textur `plankTex` aus cabin.js, großes Sichtfenster 0,85–2,0 m). Freiflächen: `CLEARINGS` mit `owner` (story.js entfernt nur eigene).
- Seiten leichter zu finden: nah an der Strecke (±12–27 m), lichte Stellen bevorzugt, Hinweis unter 35 m, Kompass „S 85m“. Nachladen/Repetieren hörbarer (`audio.clack`).
- HUD schreibt nur geänderte Werte ins DOM (`hud.put(key, wert, fn)`) – vorher ~25 DOM-Schreibvorgänge pro Bild inkl. `innerHTML`. Toter Code entfernt (Körnungs-Canvas, Vignette-Element; beides macht der Post-Shader). Gespeichert wird jetzt auch die Munition der Hütte (`G.hutAmmoTaken`) und eigene Markierungen (`G.marks`).
- Markierungen: [P] setzt (max. 6, älteste fällt weg), [Shift+P] löscht die nächste (< 40 m); Karte: blauer Stern, Kompass: ★n. Batterie-Warnung bei 20 % und 5 %. Steuerung auch im Pausemenü. Karte: Legende neben der Karte.
- Bun-Hot-Reload kann sich nach vielen Änderungen verschlucken („Failed to load bundled module“) → Server neu starten.
- Albrechts Strecke führt um den See herum (Basispunkt außerhalb 1,9 r, Suche notfalls weiter seitlich): Bei Höhle im Südosten lagen vorher die Seiten 4 und 5 immer im Wasser. Geprüft an 400 Welten.
- Bun-Dev-Server: Änderungen an `index.html` lassen den Hot-Reload oft hängen („Failed to load bundled module“) → Server neu starten.
- Komfort: Einstellungen `SETTINGS` (state.js, localStorage): Mausempfindlichkeit, Sichtfeld (Zielen = 70 %), Maus Y umkehren. [Q] = vorige Ausrüstung (`items.lastSel`), leeres Magazin + Abzug = automatisch nachladen, Meldungsverlauf (`hud.noteLog`, 40) im Tagebuch, Kompass-Marken H (nächster Hochsitz < 220 m), S (Gegend der nächsten Tagebuchseite), L (Landeplatz), Aufgabenanzeige mit Albrechts Seiten. Einstellungen zweispaltig, Bildschirme scrollen statt abzuschneiden.
- Aufräumen Nov. 2026: Prüfskript für ungenutzte Importe (Textsuche je Datei) fand 7, entfernt. `world.removeCollider()` für Objekte, die neu verteilt werden (story.js). Ton-Schleifen werden nur ~8×/s nachgeführt (`audio.loopT`), Regen nur bei merklicher Änderung (`rainKey`) – keine Automations-Flut pro Bild. Wölfe unter einem Hochsitz ziehen nach 25 s ab (`a.treedT`). Lauftest im echten Spiel: keine Fehler, Bildzeit ohne messbaren Aufschlag durch Regen/Monitore.
- Verschlankt Dez. 2026 (Prüfskripte: Namen, die nur an der Definition vorkommen; nur geschriebene Eigenschaften; ungenutzte CSS-Klassen; doppelte Zeilenblöcke): alte 256er-Boden-Detailtexturen (nur `plankDetail` blieb), Lichtkegel `makeBeam`, alte Grasgeometrie, `isNight`, `randInt`, `dist2D`, `G.noiseEvents` entfernt; eigene smoothstep/clamp/lerp-Kopien → util.js, Handgeometrie über `mergeGeometries`, debug.js mit `showSheet()`/`hideGrass()`. `debugHands()` blendet das Ego-Modell selbst ein (der Titelbildschirm versteckt es).
- Shell-Fallen beim Bearbeiten: In Bash-Heredocs/`node -e` gehen Backslashes in Regex/Strings verloren (`\n`, `\b`) – solche Stellen mit dem Edit-/Write-Werkzeug ändern.
- Bäume wachsen bis 118 m Höhe; der Hügelring am Kartenrand wird zusätzlich dicht bewaldet (nur Fern-LOD sichtbar).
- Kreatur-Animation (`animate`): Blick nach -z. `hip/sh.rotation.x > 0` = nach vorn, `kn.rotation.x < 0` beugt das Knie
  (früher war das Vorzeichen falsch: Knie knickten nach vorn, Ellbogen nach hinten), `el.rotation.x > 0` beugt den Ellbogen,
  `jaw.rotation.x < 0` öffnet. Hüfthöhe kommt aus der Beinhaltung (`legPose`), Füße bleiben am Boden. Arme gleichen den Buckel aus
  (hängen senkrecht). Überlagerungen: `roar()` (Ton + `roarT` 1,4 s: Kopf hoch, Arme auseinander), `windup` (setzt `sCharge` < 7 m:
  rechte Pranke hoch, Maul auf), `attackT` (Hieb quer nach links unten; auch Wurf-Nachschwung), Wurf: bückt sich, Stein `handRock`
  in der Hand, holt über den Kopf aus. Lauern: Kopf schief, Finger zucken. Tod (`deathAnim`, in Stufen): Todesschrei zurückgeworfen →
  Knie knicken ein → kippt um die Knie nach vorn aufs Gesicht (Hüfte als Drehpunkt-Ausgleich) → letzter Atemzug, Finger zucken.
  Prüfen mit `G.debugCreature()`.
- Handanimationen (`Items.animateHands`): Zeigefinger ist ein eigenes Gelenk (`arm.userData.finger.rotation.x < 0`
  = beugen). Arme nur verschieben, nicht drehen (Drehung wäre um den Modell-Ursprung). Gewehr: Abzug,
  Repetieren nach dem Schuss (`fireT`), Nachladen mit gekantetem Gewehr (`reloadPose`), Verschluss `userData.bolt`.
- Hände: `fwd` sollte grob die Unterarm-Richtung (Ellbogen → Hand) fortsetzen, sonst knickt das
  Handgelenk und der Bund verdeckt die Hand. Rechte Hand am Gewehr ist vom Schaft großteils verdeckt (gewollt).

## Stand / nächste Ideen
Erledigt: Spielmechaniken, Lautstärkeregler, Grafik Stufe 1–4 (Atmosphäre, Vegetation,
Boden/Wasser/Materialien, Fell + Hände), Rehe und Wölfe mit Skelett, Fell und Gangarten,
detaillierte Hände mit Griffhaltungen, echte Wasserspiegelung (Stufe "hoch"), Balancing per Zeitraffer,
Wolkenhimmel, bewaldete Randhügel, Camp-Details (Zelt, Wohnwagen, Pickup, Kiste), Herbstfarne + Falllaub,
Handanimationen (Abzug, Repetieren, Nachladen, Auslöser). Git-Repository angelegt.
Gameplay-Paket 1 (Aufgabenliste, Funkgerät + Belohnungen, Kontrollraum, Fleisch-Köder, Lockruf, Nachtsicht) erledigt.
Gameplay-Paket 2 erledigt: Lagerfeuer/Holz + Generator (camp.js), Klopf-Peilung (`G.bearings`, Linien auf der Karte,
Antwort von `creature.pendingKnock.from` aus), Haarprobe an Kratzbäumen (+2, [E]), Gipsabdruck an Fußspuren (+3, `counts.plaster`,
Kiste füllt auf 2), zweites Ende: ab 30 gemeldeten Punkten im Funkgerät [H] → Hubschrauber nach 1 Spielstunde am Landeplatz
südlich vom Feuer (`progress.heli`), Kreatur wird dabei maximal wütend; Einsteigen → `G.end(true, "escape")`.
Esc schließt offene Fenster (sonst lag der Monitor über dem Pause-Bildschirm); Pause-/Start-/Ende-Bildschirme z-index 30.
Danach: See-Westufer korrigiert (Senke angehoben), Spielstand speichern/fortsetzen (save.js), Balancing-Bots (sim.js),
Abholung erst ab 35 Punkten und im Morgengrauen. Paket 3 (Hochsitze, Blutspur, Nest) + Paket 4 (Wetter, zufällige Welt, Schwierigkeitsgrade): Bot-Serie mit Entdecker zeigt 35 Punkte an Tag 3–5, min. Leben Wanderer 71 / Jäger 56 / Albtraum 30–41. Git unter Windows installiert (Git + GitHub CLI `gh`), Autor lokal
„Schattentann <dev@localhost>“, `core.autocrlf false`. Sync PC ↔ Mac über ein privates GitHub-Repo (Anmeldung macht der Nutzer selbst).
Dez. 2026: Kreatur aufgeteilt (creatureBody.js), Spielprotokoll + Rückblick am Ende (runlog.js), Ladebildschirm,
Treffer-Rückmeldung, inszenierte Auftritte (scares.js), Funk-Aufträge + Nachtereignisse (events.js).
Offen / Ideen:
- Feinschliff Balancing mit echten Spielrunden (Bot weicht nicht aus, zielt mittelmäßig)
- Grafik: Kreatur bei Gegenlicht nur Silhouette; Taschenlampe brennt nahe helle Flächen aus
- Leistung auf der RTX 3060 Ti messen (F9-Zahlen vom Nutzer)
- Tests ohne Mausfang: `G.input.mouse.add(2)` hält die rechte Maustaste (Zielfernrohr), Klicks per Event werden ohne Pointer-Lock ignoriert
