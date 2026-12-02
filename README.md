<div align="center">

# SCHATTENTANN

**Etwas geht zwischen den Tannen.**

Ein Singleplayer-Horror-Jagdspiel im Browser – komplett aus Code erzeugt.
Kein einziges Bild, kein Modell, kein Sound als Datei: Wald, Kreatur, Musik und Geräusche entstehen beim Start.

![Three.js](https://img.shields.io/badge/Three.js-r187-000000?logo=threedotjs&logoColor=white)
![Bun](https://img.shields.io/badge/Bun-1.x-f9f1e1?logo=bun&logoColor=black)
![JavaScript](https://img.shields.io/badge/JavaScript-ES2022-f7df1e?logo=javascript&logoColor=black)
![Assets](https://img.shields.io/badge/Assets-0%20Dateien-6b8f5a)
![Code](https://img.shields.io/badge/Code-~14.000%20Zeilen-4a5a7a)

<img src="docs/screenshots/camp-daemmerung.jpg" alt="Das Camp in der Dämmerung: Lagerfeuer, Bauwagen und Antennenmast vor dem Abendhimmel" width="100%">

</div>

---

## Worum es geht

Herbst. Der Revierförster Albrecht ist seit zwei Wochen verschwunden. Im Tal erzählt man von gerissenen Rehen,
von Klopfen in der Nacht und von Abdrücken, die kein Bär hinterlässt.

Du hast ein Camp am Waldrand, ein Gewehr, eine Kamera und drei Wildkameras.
**Finde Beweise. Dann finde es.**

<table>
<tr>
<td width="50%"><img src="docs/screenshots/der-hohle.jpg" alt="Die Silhouette des Hohlen mit Geweih im Nebel, dahinter ein Hochsitz"></td>
<td width="50%"><img src="docs/screenshots/bauwagen-innen.jpg" alt="Im Bauwagen: Funkgerät mit leuchtender Anzeige, vier Röhrenmonitore mit Live-Bildern der Wildkameras, Pinnwand"></td>
</tr>
<tr>
<td><sub><b>Der Hohle</b> – drei Meter groß, mit Geweih aus Ästen. Er lernt, er ahmt nach, und er wird jede Nacht mutiger.</sub></td>
<td><sub><b>Der Bauwagen</b> – Funkstation zur Försterei und vier Monitore mit den Live-Bildern deiner Wildkameras.</sub></td>
</tr>
<tr>
<td><img src="docs/screenshots/kanzel-regen.jpg" alt="Ein Hochsitz auf einer Lichtung im Regen"></td>
<td><img src="docs/screenshots/nest-feuer.jpg" alt="Das brennende Nest in der Höhle bei Nacht"></td>
</tr>
<tr>
<td><sub><b>Wetter</b> – Regen wäscht alte Spuren weg, Nebel nimmt beiden Seiten die Sicht, Blitze zeigen kurz, was zwischen den Bäumen steht.</sub></td>
<td><sub><b>Das Finale</b> – verbrennst du sein Nest, kann er nicht mehr heilen. Und er weiß, wer es war.</sub></td>
</tr>
</table>

## Spielablauf

- **Tagsüber** Spuren suchen: Fußabdrücke, Kadaver, Kratzbäume, Ast-Konstrukte. Fotografieren, Haarproben nehmen, Gipsabdrücke gießen.
- **Abends** im Bauwagen per Funk die Beweise melden – die Försterei schickt dafür Ausrüstung: mehr Wildkameras, Nachtsicht, Lockrufe, Großkaliber.
- **Nachts** das Camp halten: Holz fürs Lagerfeuer, Benzin für den Generator. Solange das Feuer brennt, traut es sich nicht heran – noch nicht.
- **Zwei Enden:** den Hohlen mit Falle, Köder und Gewehr erlegen – oder mit genug Beweisen den Hubschrauber rufen und die letzte Nacht überleben.

<details>
<summary><b>Alle Systeme im Überblick</b></summary>

| | |
|---|---|
| **Kreatur** | Eigene KI mit Zuständen (streifen, anschleichen, werfen, angreifen, fliehen, Köder, Jagd auf Rehe …) und vier Eskalationsphasen. Ab Phase 2 ahmt sie Stimmen, Schritte, Klopfen und Funksprüche nach und sabotiert das leere Camp. |
| **Beweise** | Fotos, Haarproben, Gipsabdrücke, Blutproben, Wildkamera-Aufnahmen. Gemeldet per Funk → Belohnungsstufen. |
| **Ausrüstung** | Gewehr mit 6×-Zielfernrohr (Atem anhalten), Kamera, Wildkameras, Bärenfallen, Köder (Dosen / frisches Fleisch), Leuchtfackeln, Fernglas, Klopfholz, Lockruf, Nachtsicht. |
| **Camp** | Begehbarer Forst-Bauwagen mit Funkgerät, Live-Monitoren und Pritsche. Lagerfeuer und Generator brauchen Nachschub. |
| **Jagd** | Hochsitze mit freiem Blick über Lichtungen, Blutspuren nach Treffern, Nest in der Höhle. |
| **Wildtiere** | Rehe (Ricke, Bock, Kitz), Wildschweine (Bache, Keiler, Frischlinge), Wolfsrudel, Krähen als Warnsignal – mit Skelett-Animation, Fell und Fährten. |
| **Geschichte** | Albrechts herausgerissene Tagebuchseiten liegen an seiner Strecke zur Höhle – sie erzählen, wie es ihn gelockt hat. |
| **Welt** | Jedes Spiel anders: Höhle, Spuren und Albrechts Strecke werden neu verteilt. Tag-Nacht-Wechsel, vier Wetterlagen. |
| **Komfort** | 4 Speicherplätze mit Autosave, 3 Schwierigkeitsgrade, eigene Kartenmarkierungen, Untertitel für Geräusche (mit Richtung), Grafikstufen, Mausempfindlichkeit, Sichtfeld. |

</details>

<table>
<tr>
<td width="50%"><img src="docs/screenshots/blockhuette.jpg" alt="Die Blockhütte des Försters auf einer herbstlichen Wiese vor bewaldeten Bergen"></td>
<td width="50%"><img src="docs/screenshots/see.jpg" alt="Der See im Abenddunst mit Schilf im Vordergrund"></td>
</tr>
</table>

## Starten

Benötigt wird [Bun](https://bun.sh).

```bash
bun install
bun run dev
```

Dann **http://localhost:3000** im Browser öffnen. Kopfhörer empfohlen.

## Steuerung

| Taste | Aktion | Taste | Aktion |
|---|---|---|---|
| **WASD** | laufen | **Maus** | umsehen |
| **Shift** | sprinten / Atem anhalten (Zielfernrohr) | **LMB** | benutzen (schießen, fotografieren, aufstellen) |
| **C** | ducken | **RMB** | zielen / Zielfernrohr |
| **Leertaste** | springen | **R** | nachladen |
| **1–9 / Mausrad** | Ausrüstung | **Q** | vorige Ausrüstung |
| **E** | untersuchen / aufheben / benutzen | **F** | Taschenlampe |
| **M** | Karte | **Tab** | Tagebuch |
| **N** | Nachtsicht (später) | **P** | Markierung setzen (Shift+P löscht) |
| **Esc** | Pause | **F9** | Entwicklermodus |

<img align="right" src="docs/screenshots/karte.jpg" alt="Die Karte mit Camp, Försterhütte, See, gefundenen Spuren und Markierungen" width="300">

## Technik

- **Three.js** mit eigener Nachbearbeitung: Lichtstrahlen, Bloom, Farbkorrektur, Filmkorn, Vignette, MSAA mit Alpha-to-Coverage für Gras und Laub
- **Eigene Shader**: Distanz- und Höhennebel, Streulicht von Sonne, Mond und Taschenlampe, Wind in der Vegetation, Boden mit Relief-Texturen, See mit Spiegelung
- **Prozedural statt Dateien**: Gelände, Bäume aus Zweig-Karten, Texturen auf Canvas, Tiere mit Skelett und Fell, Bauwagen, Blockhütte, Hochsitze
- **Synthetischer Ton** mit WebAudio: Wind, Regen, Donner, Tierstimmen, Schüsse mit Wald-Echo, eine nachgeahmte Menschenstimme
- **Bun** als Entwicklungsserver (Hot Reload)

### Für Entwickler

- **F9 / Entwicklermodus**: Kreatur und Tiere durch Wände und auf der Karte, KI-Zustände, FPS und Zeichenaufrufe, Test-Knöpfe im Pausemenü (Zeit, Wetter, Kreatur herholen …)
- **Balancing-Bots**: `await G.sim({ strategy: "entdecker", days: 5, diff: "jaeger" })` in der Konsole spielt im Zeitraffer gegen die echten Systeme
- **Selbsttest**: `await G.selftest()` im Startmenü prüft Hunderte Welten (nichts im Wasser oder außer Reichweite), Spielstand-Rundlauf, Menüs
- **Kontrollbilder**: `G.debugCreature()`, `G.debugAnimals()`, `G.debugSheet()` rendern Haltungen bzw. feste Ansichten als ein Rasterbild
- **Auftritte & Aufträge testen**: `G.scare("fenster" | "quer" | "rand")`, `G.events.newTask("kadaver" | "sichtung" | "kamera")`, `G.events.nightEvent("woelfe" | "nebel" | "schrei" | "kamera")`
- **Spielprotokoll**: `G.runlog.summary()`, `G.runlog.runs()` (letzte 8 Runden); am Ende „Protokoll kopieren“
- Projektnotizen mit allen Details: [`CLAUDE.md`](CLAUDE.md)

<br clear="right">

<details>
<summary><b>Projektstruktur</b></summary>

| Datei | Inhalt |
|---|---|
| `src/main.js` | Einstieg, Spielschleife, Welt aus Startwert |
| `src/menu.js` | Startmenü, Speicherplätze, Pause, Einstellungen |
| `src/creature.js` | Der Hohle: KI, Nachahmung |
| `src/creatureBody.js` | Der Hohle: Modell, Fell, Animation |
| `src/scares.js` | inszenierte Auftritte (Fenster, Lichtkegel, Lichtrand) |
| `src/events.js` | Funk-Aufträge und Nachtereignisse |
| `src/runlog.js` | Spielprotokoll und Rückblick am Ende |
| `src/world.js` | Gelände, Camp, Försterhütte, Höhle, Kollision, Karte |
| `src/items.js` | Ausrüstung, Zielfernrohr, Wildkameras |
| `src/audio.js` | gesamter Ton, synthetisch |
| `src/wildlife.js` · `src/fauna.js` | Verhalten und Modelle der Wildtiere |
| `src/vegetation.js` | Bäume, Gras, Farne, Falllaub |
| `src/lawn.js` | Dichter Grasteppich um den Spieler (je Grafikstufe) |
| `src/cabin.js` | begehbarer Bauwagen |
| `src/hunt.js` | Hochsitze, Blutspur, Nest |
| `src/weather.js` | Wetter |
| `src/story.js` | Albrechts Spur |
| `src/progress.js` | Funk, Belohnungen, Aufgaben, Hubschrauber |
| `src/camp.js` | Lagerfeuer, Holz, Generator |
| `src/clues.js` | Spuren und Beweise |
| `src/save.js` | Speicherplätze |
| `src/titlescreen.js` | Startbildschirm-Szene (Camp am Nachmittag) |
| `src/captions.js` | Untertitel für Geräusche |
| `src/selftest.js` | automatische Prüfungen |
| `src/sim.js` | Balancing-Bots |
| `src/routes.js` | Entwicklermodus |
| `src/render/` | Shader, Nachbearbeitung, Texturen, Wasser |

</details>

---

<div align="center"><sub>Ein eigenständiges Spiel – Figuren, Welt und Geschichte sind frei erfunden.</sub></div>
