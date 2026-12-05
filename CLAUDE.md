# Schattentann – Godot-Version

Godot 4.7.2 (Forward+), GDScript, alles im Code aufgebaut (Szenen fast leer). Vorlage und Mechanik-Doku: `../schattentann` (Three.js, dortige CLAUDE.md).
Godot: `D:\Schatten\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`

## Aufbau
- Autoloads: `G` (Zustand, Einstellungen, Sprache `G.L(de, en)`), `Terrain` (Höhen, See, Straße, Walddichte), `Sfx` (synthetisierte Töne), `Platform` (Steam/Erfolge/Demo).
- `main.gd` baut alles: Himmel, Welt (Gelände, Wald, Gras, Wasser, Felsen), Camp, Spieler, Kreatur, `Scares`, HUD, Menü, danach unter `World`: items, clues, progress, weather, events, story, wildlife, hunt, story_flow.
- Startablauf: Titel → `new_game(diff)` / `load_game(d)` laden die Szene neu; `G.skip_title` bzw. `G.pending_load` (save.gd `apply`) greifen danach.
- Interaktionen: `G.world.add_interactable(pos, label_fn, use_fn, r)` oder `interactables()` eines Systems (abgefragt in `items._update_interact`; neues System dort in die Liste eintragen) → `[{pos, label, use, r?}]`.
- Fenster: `G.overlay` ("map", "journal", "read", "radio"); `hud.open_overlay` / `set_panel_text` (BBCode).
- Speichern: `save.gd` (keine class_name, per `preload`), `user://save_<n>.json`, 0 = Autosave jeden Morgen.
- Koordinaten: Norden = −Z, vorwärts = (−sin yaw, −cos yaw).
- Figuren: namenloser Jäger (Spieler), George (nur über Funk), Edwin Kessler (vermisster Jäger, Tagebuch „E. K.“), das Biest (Kreatur).
- Story-Regie `story_flow.gd` (`G.flow`): Tag 1 (Anfangsszene: Blick über den See mit Motorgeräusch, Ankunft 8:00; Tutorial im Camp mit Reisig am Waldrand, Pflicht-Rehjagd, 18-Uhr-Funk, Edwins Hütte, Verfolger), Nacht 1 im Bauwagen (Tür schließen `camp.toggle_door`, dann Pritsche; morgens Pickup-Reifen zerstochen), Tag 2 bis zur ersten Meldung; danach `step = "free"`. `step == ""` = keine Regie (Selbsttest, alte Spielstände). Erzählt wird mit `hud.say(text, who)` (who: "" Gedanke, "george", "me", "fake"); Routenbremse `flow.brake()` im Spieler (nur Tag 1/Nacht 1); falscher George ab Nacht 3. Funkgerät braucht Strom (`camp.has_power()`).

## Testen
- Testläufe mit `--shot` oder `--selftest` sind stumm (Master-Bus), sonst `-- --mute`.
- Selbsttest (alle Systeme, ~32 Prüfungen): `Godot --path . -- --selftest[=<ordner für bilder>]`
- Bild: `Godot --path . -- --shot=<pfad.png> --time=14 --pos=x,z,yawGrad,pitchGrad --frames=130 [--flash] [--creature=25] [--q=mittel] [--menu=title|pause|settings|end] [--demo] [--loadslot=n]`
- Baumtexturen neu malen: `Godot --path . --script res://tools/paint.gd`, danach `--headless --import`
- Leistung: `--shot=… --frames=600 --bench [--walk]` gibt GPU-/Bildzeiten und Spitzen je System aus (Gras, Wald); mit `--disable-vsync` vor `--path` ungebremst
- Entwicklermodus: F9 im Spiel (oder `-- --dev`, Schalter in den Einstellungen): Kreatur/Tiere durch Wände, Spuren (auch Karte), KI-Infokasten, Test-Knöpfe im Pausemenü (`devmode.gd`).
- Story-Schritt direkt (mit `--shot`): `--story=<schritt>` (intro, wood, fire, gen, crate, call1, hunt, wait, call18, hut, return, report1, sleep, call_d2, trail, report_d2, free) [`--flowcall=<methode>`, z. B. `on_radio`, `sleep`, `_fake_call`]; neues Spiel ohne Story: `-- --nostory`
- Tier-Posen: `--animal --pose=rest|eat|drink|walk|run|sit|dead` (Reh, Wolf, Wildschwein vor der Kamera)
- Nur Syntax: `Godot --headless --path . --check-only --script scripts/x.gd` (Fehler zu G/Terrain/Sfx ignorieren)
- Typinferenz: Werte aus Dictionaries/Arrays brauchen explizite Typen (`var x: float = d["k"]`).

## Grafikstil (malerisch, Vorbild: alte Three.js-Version)
- Kräftige Farben: Bäume/Gras sattgrün, Boden braun, Himmel blau, wenig Dunst (Ferne leicht bläulich).
- Baumtexturen und Fernansichten sind gemalt (`tools/paint.gd` → `assets/textures/painted/`); Baumtypen 0–2 Fichte, 3–4 Kiefer, 5 Laubbaum (Herbstfarbe je Instanz).
- Laub-Shader: Inhalt in `shaders/foliage.gdshaderinc` mit eigenem `light()` (weiche Lichtkante, warm/kühl, Gegenlicht); `foliage.gdshader` mit Kantenglättung (nahe Bäume, Farn), `foliage_noaa.gdshader` ohne (Gras, ferne Bäume – spart bei WQHD ~5 ms).
- Malfilter `shaders/paint.gdshader` (Einstellung „Malfilter“, an): sanft, halb gemischt + nachgeschärft; nicht stärker machen, sonst wirkt das Bild unscharf.
- Comic-Stil-Schicht (bunt-verspielt bei Tag, filmisch-gruselig bei Nacht): `scripts/style.gd` (Knoten „Style“ in main) behandelt jeden neuen MeshInstance3D – BoxMesh → Quader mit runden Kanten (nur ohne Textur oder triplanar), Materialien mit Lambert-Wrap, Randlicht, kräftigerer Farbe; Meta `nostyle` am Knoten/Material schließt aus.
- Oberfläche (HUD + Menüs) im selben Comic-Stil: `scripts/ui_style.gd` (per preload) liefert dicke Schrift (Standardschrift + Embolden), runde Kästen mit dunklem Rand und dicker Unterkante, `menu_theme()`; Menüseiten scrollen, wenn sie nicht ins Bild passen.
- Camp-Farben kräftig: Bauwagen rot mit weißen Rahmen, Pickup türkis, Zelt orange, Generator gelb.
- `paint.gdshader` ist auch das Stil-Grading (immer an): kühle Schatten, warme Lichter, Vibrance, Vignette, nachts Filmkorn; der Malfilter ist darin nur der abschaltbare Teil (`paint_on`).
- Licht: Volumen-Nebel mit Anisotropie 0.35 (Lichtstrahlen zur Sonne), Bodennebel als FogVolume um den Spieler (nachts, Morgengrauen, Wetter) in `sky.gd`.
- Ziel: Ultra bei 1440p ≥ 60 FPS (zuletzt ~64 FPS beim Laufen).

## Regeln
- Assets nur CC0, Quelle in `assets/QUELLEN.md`. Keine Nachbildung bekannter Spiele oder Figuren.
- Jeder Download nur nach Rückfrage (Datei, Quelle, Größe).
- Commits: Autor „Schattentann <dev@localhost>“; Push nur auf Wunsch.
- Steam-Fahrplan: `steam/CHECKLISTE.md`, Store-Texte: `steam/STORE.md`.
- Ideen und geplante Arbeit (Tiere, Biest, Story mit Tagesablauf, Tutorial, Enden): `IDEEN.md`.
