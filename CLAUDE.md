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
- Fernansichten der Bäume neu rendern (nach Änderungen in `tree_gen.gd`): `Godot --path . --script res://tools/paint.gd`, danach `--headless --import`
- Leistung: `--shot=… --frames=600 --bench [--walk]` gibt GPU-/Bildzeiten und Spitzen je System aus (Gras, Wald); mit `--disable-vsync` vor `--path` ungebremst
- Entwicklermodus: F9 im Spiel (oder `-- --dev`, Schalter in den Einstellungen): Kreatur/Tiere durch Wände, Spuren (auch Karte), KI-Infokasten, Test-Knöpfe im Pausemenü (`devmode.gd`).
- Story-Schritt direkt (mit `--shot`): `--story=<schritt>` (intro, wood, fire, gen, crate, call1, hunt, wait, call18, hut, return, report1, sleep, call_d2, trail, report_d2, free) [`--flowcall=<methode>`, z. B. `on_radio`, `sleep`, `_fake_call`]; neues Spiel ohne Story: `-- --nostory`
- Tier-Posen: `--animal --pose=rest|eat|drink|walk|run|sit|dead` (Reh, Wolf, Wildschwein vor der Kamera)
- Nur Syntax: `Godot --headless --path . --check-only --script scripts/x.gd` (Fehler zu G/Terrain/Sfx ignorieren)
- Typinferenz: Werte aus Dictionaries/Arrays brauchen explizite Typen (`var x: float = d["k"]`).

## Grafikstil (malerisch, Vorbild: alte Three.js-Version)
- Kräftige Farben: Bäume/Gras sattgrün, Boden braun, Himmel blau, wenig Dunst (Ferne leicht bläulich).
- Bäume sind Comic-Formen ohne Blatt-/Nadeltextur (`tree_gen.gd`), Typen 0–2 Fichte, 3–4 Kiefer, 5 Laubbaum, 6 Birke; Fernansichten (`assets/textures/painted/far_*.png`) rendert `tools/paint.gd` aus den nahen Meshes.
- Fichte: gestapelte Kegel-Stufen mit gezacktem Saum (`_tier`), Kiefer: kahler Stamm mit Schirmkrone aus flachen Ballen; Nadelfarbe `TreeGen.FIR_COL`/`PINE_COL` im Material, gedämpfte Sonne `NEEDLE_GAIN` (sonst wird bei dunkler Grundfarbe die Schattenseite schwarz). Fernbilder in Nadelfarbe – paint.gd wandelt sie nach linear um wie die `source_color`-Uniform im Spiel, sonst wird die Ferne blass.
- Laubbaum und Birke (`TreeGen.oak`/`birch`) haben Ballenkronen aus verformten Kugeln (`_blob`): Farbe = Eckfarbe × Instanzfarbe × `BLOB_VAL` (0,5; heller überstrahlt die Sonnenseite weiß). Birkenrinde wird gemalt (`birch_bark_image`), die Fernbilder `far_oak`/`far_birch` sind weiß und werden erst im Spiel eingefärbt.
- Mischwald (`forest._scatter`, eigener Zufall `rng_mix`, die Positionen bleiben gleich): um Camp, See und Wiesen viele Laubbäume und Birken, zur Höhle des Biests (`G.lair`) und zu den Randhügeln hin nur Fichten, dort auch dunkler getönt.
- Laub-Shader: Inhalt in `shaders/foliage.gdshaderinc` mit eigenem `light()` (weiche Lichtkante, warm/kühl, Gegenlicht); `foliage.gdshader` mit Kantenglättung (nahe Bäume, Farn), `foliage_noaa.gdshader` ohne (Gras, ferne Bäume – spart bei WQHD ~5 ms).
- Malfilter `shaders/paint.gdshader` (Einstellung „Malfilter“, an): sanft, halb gemischt + nachgeschärft; nicht stärker machen, sonst wirkt das Bild unscharf.
- Comic-Stil-Schicht (bunt-verspielt bei Tag, filmisch-gruselig bei Nacht): `scripts/style.gd` (Knoten „Style“ in main) behandelt jeden neuen MeshInstance3D – BoxMesh → Quader mit runden Kanten (nur ohne Textur oder triplanar), Materialien mit Toon-Licht (`DIFFUSE_TOON`, Kantenbreite = Rauheit, daher auf 0.3–0.5 begrenzt), Randlicht, kräftigerer Farbe; Meta `nostyle` am Knoten/Material schließt aus.
- Toon-Licht, Lehren daraus: Nichtmetalle ohne Glanz UND mit `metallic_specular = 0` (bei niedriger Rauheit spiegelten Hände/Schaft den Himmel als weiße Flecken); Randlicht schwach (≤ 0.18) und in Eigenfarbe (Godot macht es bei niedriger Rauheit schmal und grell); Grundfarben eher abdunkeln (`VAL` 0.94), weil die ganze Lichtseite voll hell wird.
- Boden (`terrain.gdshader`) und Rinde (`bark.gdshader`): Fototexturen über Mipmap-Bias weichgezeichnet (ruhige, gemalte Flächen), flacheres Relief, eigenes `light()` mit zwei weichen Licht-Stufen für Sonne/Mond (Lichtseite warm, Schattenseite kühl); Lampen und Fackeln normal, sonst harte Ringe im Lichtkegel. Laub (`foliage.gdshaderinc`) bekommt die Stufen zu 70 % beigemischt.
- Oberfläche (HUD + Menüs) im selben Comic-Stil: `scripts/ui_style.gd` (per preload) liefert dicke Schrift (Standardschrift + Embolden), runde Kästen mit dunklem Rand und dicker Unterkante, `menu_theme()`; Menüseiten scrollen, wenn sie nicht ins Bild passen.
- Camp-Farben kräftig: Bauwagen rot mit weißen Rahmen, Pickup türkis, Zelt orange, Generator gelb.
- `paint.gdshader` ist auch das Stil-Grading (immer an): kühle Schatten, warme Lichter, Vibrance, Vignette, nachts Filmkorn; der Malfilter ist darin nur der abschaltbare Teil (`paint_on`).
- Gras (`grass.gd`): Comic-Büschel aus gebauten Halmen (9 je Büschel, spitz, nach außen gebogen, 0,22–0,42 m), keine Foto-Textur mehr; Farbe = Tönung × Eckfarben-Verlauf (Ansatz dunkel, Spitze hell), Normalen nach oben → schattiert wie der Boden. Die Zeile `if (!FRONT_FACING) NORMAL = -NORMAL` im Laub-Shader NICHT entfernen: Godot dreht Rückseiten-Normalen selbst um, die Zeile macht das rückgängig (sonst halbe Halme schwarz). Dichte je Stufe 2,2/3,8/4,8/5,2 Büschel/m²; kostet bei Ultra ~0,4 ms GPU mehr als das alte Gras. Wiesenboden darunter grün (terrain.gdshader). Farne sind noch Foto-Modelle (CC0 fern_02).
- Ferne: Der Distanznebel (`fog_density`) machte den Wald tagsüber ab ~80 m milchig, nicht der Lichtstrahlen-Dunst – tagsüber jetzt 0,00025 (nachts unverändert 0,005); leichte Blaufärbung der Ferne kommt von `fog_aerial_perspective`.
- Licht: Volumen-Nebel mit Anisotropie 0.35 (Lichtstrahlen zur Sonne), Bodennebel als FogVolume um den Spieler (nachts, Morgengrauen, Wetter) in `sky.gd`.
- Ziel: Ultra bei 1440p ≥ 60 FPS (zuletzt ~64 FPS beim Laufen).

## Regeln
- Assets nur CC0, Quelle in `assets/QUELLEN.md`. Keine Nachbildung bekannter Spiele oder Figuren.
- Jeder Download nur nach Rückfrage (Datei, Quelle, Größe).
- Commits: Autor „Schattentann <dev@localhost>“; Push nur auf Wunsch.
- Steam-Fahrplan: `steam/CHECKLISTE.md`, Store-Texte: `steam/STORE.md`.
- Ideen und geplante Arbeit (Tiere, Biest, Story mit Tagesablauf, Tutorial, Enden): `IDEEN.md`.
