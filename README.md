# Schattentann

Singleplayer-Horror-Jagdspiel im Wald. Alles prozedural: Three.js, JavaScript, Bun. Keine externen Modelle, Texturen oder Sounds.

## Starten

```
bun install
bun run dev
```

Danach http://localhost:3000 öffnen.

## Steuerung

WASD laufen · Shift sprinten · C ducken · Leertaste springen · Maus umsehen
LMB benutzen · RMB zielen · R nachladen · 1–8 / Mausrad Ausrüstung
F Taschenlampe · E untersuchen/aufheben · M Karte · Tab Tagebuch · Esc Pause (mit Lautstärkereglern)

## Dateien

- `src/terrain.js` Höhenfeld, See, Straße
- `src/world.js` Wald, Felsen, Camp, Försterhütte, Höhle, Kollision, Karte
- `src/sky.js` Tag/Nacht, Nebel, Sterne, Mond
- `src/player.js` Bewegung, Ausdauer, Taschenlampe
- `src/items.js` Gewehr, Kamera, Wildkameras, Fallen, Köder, Fackeln, Fernglas, Klopfholz
- `src/hands.js` Ego-Hände mit Halbfinger-Handschuhen und Griffhaltungen
- `src/creature.js` Der Hohle: Modell, Animation, KI
- `src/wildlife.js` Verhalten von Rehen und Wölfen
- `src/fauna.js` Modelle, Fell und Animation der Wildtiere (Skelett, Gangarten)
- `src/clues.js` Fußspuren, Kadaver, Ast-Konstrukte, Kratzspuren
- `src/audio.js` synthetischer Sound (WebAudio)
- `src/hud.js` HUD, Karte, Tagebuch
- `src/vegetation.js` Bäume aus Zweig-Karten (nah) / einfache Formen (fern), Gras & Farne um den Spieler
- `src/render/atmo.js` Höhennebel, Sonnen- & Taschenlampen-Streulicht, Wind- und Gegenlicht-Shader
- `src/render/post.js` Lichtstrahlen, Bloom, Farbkorrektur, Korn, Vignette, Grafikstufen
- `src/render/textures.js` prozedurale Texturen (Tannenzweig, Laub, Rinde, Farn)
- `src/render/ground.js` Boden-Shader (Gras/Waldboden/Fels/Erde mit Relief), Triplanar-Texturen für Felsen & Holz
- `src/render/water.js` See mit Wellen, Spiegelung, klarem Flachwasser und Seerosen

Grafikstufe (Niedrig/Mittel/Hoch) und Lautstärke stellst du im Start- oder Pausemenü ein.
