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
| `main.js` | Einstieg, Spielschleife, Zeit, Grafikstufen, Lautstärke-UI. `window.G` zum Debuggen, `G.heightAt` |
| `state.js` | `CFG` (Kartengröße 800 m, Camp, See, Höhle, Hütte, 40 s = 1 Spielstunde) und globaler Zustand `G` |
| `terrain.js` | Höhenfeld (`heightAt` exakt wie Mesh), Straße, Walddichte, See |
| `world.js` | Terrain, Felsen, Stämme, Büsche, Camp (Feuer, Wohnwagen, Laterne, Kiste), Försterhütte, Höhle, Kollisionsgitter, `lineBlocked`, Karte |
| `vegetation.js` | Bäume aus Zweig-Karten mit LOD-Chunks (nah/fern), Büsche, Gras/gebogene Farne/Schilf/Falllaub in Zellen um den Spieler, `FallingLeaves` (fallende Blätter am Tag) |
| `campProps.js` | Firstzelt (Stoffbahnen, Tür, Leinen, Heringe), Retro-Wohnwagen-Aufbau (extrudiertes Profil) + Anbauteile, Pickup (Kabine extrudiert, Ladefläche, Felgen, Grill), Ausrüstungskiste (Bretter, Metallecken, Seilgriffe) |
| `routes.js` | Routen-Modus zum Testen: `?routen` in der URL oder F9. Kreatur (rot), Rehe (orange), Wölfe (blau) dauerhaft markiert (durch Wände), Spuren als Linien, Ziel der Kreatur gestrichelt, Infokasten, Routen auf der Karte [M] |
| `debug.js` | `await G.debugSheet()` rendert 6 feste Kontrollansichten (Camp, Wiese, Wald, See, Dämmerung, Nacht) als ein Rasterbild; `await G.debugHands()` zeigt Ego-Zustände (Ruhe, Abzug, Repetieren, Nachladen, Kamera) + Pickup/Kiste – EIN Screenshot statt vieler |
| `sky.js` | Tag/Nacht, Sonne, Nebelfarben, setzt Atmosphären-Uniforms. Himmels-Shader zeichnet Wolken (fbm auf Wolkenebene, Selbstschatten, Dämmerungsfarben), Sterne und Mond selbst, damit Wolken sie verdecken |
| `player.js` | Bewegung, Ausdauer, Leben, Taschenlampe (+ Streulicht im Nebel) |
| `items.js` | Gewehr, Kamera, Wildkameras (IR-Bilder per RenderTarget), Fallen, Köder, Fackeln, Fernglas, Klopfholz; `attachHands()` legt pro Ausrüstung Griff fest (`at` Handflächenmitte, `fwd` Fingerrichtung, `up` Handrücken, `elbow`) |
| `hands.js` | Ego-Hände: Halbfinger-Lederhandschuhe (Finger mit 3 Gliedern, Daumen, Knöchel, Naht, Haut + Nägel an den Kuppen), gerippter Strickbund, Jackenärmel mit Falten. `GRIPS` = Haltungen (fist, trigger, cradle, wrap, shutter, palmUp). 1 Mesh pro Arm |
| `creature.js` | Modell + Fell + Animation + KI-Zustände (rest, roam, stalk, freeze, charge, throw, leave, flee, investigate, bait, hunt, feed, sabotage, trapped, dead), Eskalationsphasen 0–3 |
| `wildlife.js` | KI für Rehe (äsen, sichern, fliehen) und Wolfsrudel (anschleichen, kreisen, zuschnappen) |
| `fauna.js` | Modelle + Animation der Wildtiere: `AnimalRig` = 1 SkinnedMesh Körper + 1 SkinnedMesh Fellkarten, 21 Knochen. Körper aus `tube()` (Catmull-Rom-Röhren mit elliptischem Querschnitt), Vertexfarben, Gangarten Schritt/Trab/Galopp/Sprung, Äsen, Ohren-/Wedelzucken, Augenleuchten. Geometrie pro Variante (Ricke, Bock, 2 Wölfe) einmal gebaut und geteilt |
| `clues.js` | Fußspuren (InstancedMesh-Ringpuffer), Kadaver, Ast-Konstrukte, Kratzspuren, Höhle; Foto-Beweise |
| `audio.js` | komplett synthetisch, Busse: master / amb / sfx |
| `hud.js` | HUD, Kompass, Karte, Tagebuch, Notizbuch, Endbildschirm |
| `render/atmo.js` | Ersetzt Three.js-Nebel-Chunks: Distanz- + Höhennebel, Sonnen-/Mond-Streuung, Taschenlampen-Streulicht. Globaler `Material.prototype.onBeforeCompile` hängt `ATMO`-Uniforms an. `patchFoliage()` = Wind, Gegenlicht, keine Normalen-Umkehr |
| `render/post.js` | EffectComposer: Lichtstrahlen, Bloom, OutputPass, Farbkorrektur/Korn/Vignette. `QUALITY` (niedrig/mittel/hoch) |
| `render/ground.js` | Detail-Texturen (Multiplikator um 0.5) + Boden-Shader mit Splat-Attribut + Triplanar-Patch |
| `render/water.js` | See-Shader (Wellen-Normalmap, Fresnel, Glitzern, Tiefe über Höhentextur), Seerosen. Grafikstufe "hoch": echte planare Spiegelung (gespiegelte Kamera, schiefe Near-Plane, halbe Auflösung, HalfFloat-RenderTarget), nur wenn der See im Bild und < 360 m entfernt ist; ~2,8 ms |
| `render/shapes.js` | `tube()` (Catmull-Rom-Röhre mit elliptischem Querschnitt), `ellipsoid()` – Grundformen für Tiere und Hände |
| `render/textures.js`, `render/halo.js` | Canvas-Texturen (Zweig, Laub, Rinde, Farn), Lichthöfe |

## Wichtige Details
- `atmo.js` muss als erstes importiert werden (passiert in `main.js`).
- Eigene `onBeforeCompile` müssen `addAtmoUniforms(shader)` aufrufen, sonst fehlen Nebel-Uniforms.
- Helle Lichtquellen (Flammen, Augen, Lampen) nutzen Farben > 1 für Bloom; Sprites mit `fog: false`.
- Konstante Anzahl Lichter (vorab angelegt), um Shader-Neukompilierung zu vermeiden.
- Ausgeblendetes Fenster (innerWidth 0) → kein Rendern (sonst WebGL-Framebuffer-Warnungen).
- Leistung bei "mittel": ~4–6 ms pro Bild bei 1024×768.
- Fellkarten-Texturen: transparente Pixel hell vorbelegen und Strähnen fast weiß zeichnen
  (Farbe aus Vertexfarben), sonst dunkle Säume durch Mipmapping bzw. sRGB-Abdunklung.
- Taschenlampe sitzt ~1 m vor der Kamera: helle Oberflächen aus < 2 m brennen aus.
- Spiegel-Durchgang rendert ohne Wasser und Ego-Modell und mit `shadowMap.autoUpdate = false`
  (Schatten nicht doppelt berechnen). Wird in `main.js` direkt vor `post.render()` aufgerufen.
- Balancing-Werte der Kreatur stehen gesammelt in `BAL` (creature.js): Beweis-Schwellen 8/18/30
  (max. eine Phase pro erlebter Nacht), Heilung im Versteck 0,6/s, Angriffspause 25–18 s nach einem
  Treffer, Steinwurf 18 Schaden. Am Versteck (< 40 m) flieht es nicht mehr, sondern kämpft.
  Munition: Kiste füllt Reserve auf 20 auf.
- Zeitraffer-Test (eigene Bots, ohne Ton): Camper überlebt 6 Tage (ab Phase 3 bedrängt), normaler
  Spieler stirbt ~Nacht 5, Jäger erlegt es ~Tag 6. Phasen kommen etwa in Nacht 2/3/4.
- Kreatur-Bewegung: `moveTo` erkennt fehlenden Fortschritt (3 s) und nimmt einen Umweg (`detourPoint`,
  um den See herum). Früher blieb sie am Seeufer hängen bzw. wurde durch `stalk` ohne Daten zu NaN.
- **Optik prüfen sparsam**: erst mehrere Änderungen bündeln, dann einmal `G.debugSheet()` + ein Screenshot.
  Nicht per Einzel-Screenshots herumlaufen (teuer). Neue Dateien unter `src/` brauchen einen Server-Neustart.
- Bäume wachsen bis 118 m Höhe; der Hügelring am Kartenrand wird zusätzlich dicht bewaldet (nur Fern-LOD sichtbar).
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
Offen / Ideen:
- Feinschliff Balancing mit echten Spielrunden (Bot weicht nicht aus, zielt mittelmäßig)
- Grafik: Kreatur bei Gegenlicht nur Silhouette; Taschenlampe brennt nahe helle Flächen aus
- Ton: eigenes Repetier-Geräusch nach dem Schuss fehlt (Nachladen hat `audio.reload`)
