# Schattentann – Godot-Version

Godot 4.7.2 (Forward+), GDScript, alles im Code aufgebaut (Szenen fast leer). Vorlage und Mechanik-Doku: `../schattentann` (Three.js, dortige CLAUDE.md).
Godot: `D:\Schatten\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`

## Aufbau
- Autoloads: `G` (Zustand, Einstellungen, Sprache `G.L(de, en)`), `Terrain` (Höhen, See, Straße, Walddichte), `Sfx` (`audio.gd`: CC0-Aufnahmen in `assets/sounds/` – Schleifen `<name>.wav` (Liste `REC_LOOPS`, Schleife im Import `edit/loop_mode=2`), Varianten `<name>_<n>.wav` (`REC_SHOTS`), Schritte `steps/<boden>_<n>.wav` – ersetzen gleichnamige synthetische Töne, `Sfx.rec` sagt welche; Pegel je Ton in `assets/sounds/pegel.cfg` (Ton-Mischpult `mixer.gd`, `Sfx.trim(name)` auf jedes Abspielen angerechnet; neue Lautstärke-Stellen im Code müssen `+ Sfx.trim(name)` bekommen; Datei steht im Export-`include_filter`); Biest, Funkstimme, Piepen und Schreck-Akzent bleiben synthetisch; Systeme, die eigene Töne in `Sfx.streams` legen (events, wildlife, weather), prüfen vorher `Sfx.rec`; Busse Amb/Sfx (Hall)/Steps (trocken); keine Musik – die macht der Entwickler selbst), `Platform` (Steam/Erfolge/Demo).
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
- `--nohud` blendet bei `--shot` HUD und Infokasten aus.
- Biest prüfen: `--creature=<m> [--cyaw=<grad>] --cpose=walk|stalk|run|roar|throw|peer|dead` (Haltung), `--watch` (stellt sich zum Beobachten hin, Spieler dreht sich hin).
- Weitere `--shot`-Optionen: `--weather=regen|nebel|gewitter` (sofort voll), `--prints` (Spur des Biests quer vor dem Spieler), `--camshot=<pfad.png>` (Wildkamera-Bild aus Spielersicht), Regen prüfen: `--rainvis` (Tropfen rot, dick, alle direkt über dem Spieler), `--noshelter` (alle Regenschutz-Kästen weg), `--shelter` (Test-Kasten 12 m voraus).
- Regen (GPU-Partikel mit Kollision) endet unter Dächern nur, wo ein `G.rain_shelter(parent, size, pos)` steht (Bauwagen, Hütte, Hochsitze, Höhle) – neue Unterstände ebenso. Regen läuft mit `fixed_fps = 120` und `collision_base_size = 0.35`; mit den üblichen 30 Schritten/s rutschten die schnellen Tropfen ~1 m durchs Dach.
- Fußabdrücke in der Wiese (`clues._is_grassy`): eigene Textur (helles, umgeknicktes Gras), Gras im Umkreis von 1 m liegt platt (`clues.grass_prints` → `grass.trample()` rechnet die Zelle neu).
- Steine des Biests prallen an Wänden/Stämmen/Felsen ab (Strahl auf Ebene 2 je Bild).
- Biest beobachtet (`creature.gd` Zustand `watch`, nachts bei Ereignissen, tagsüber alle 4–7 min außerhalb der Story-Regie): stellt sich unbemerkt 80–155° neben/hinter den Blick an einen Stamm am Waldrand (tags 22–38 m, nachts 16–28 m), zwei Fußabdrücke; wird es gesehen, starrt es zurück und verschwindet (ab Phase 2 nachts: Angriff/Wurf), sonst rückt es bis zu 2× näher.
- Wildkamera-Bilder (`Look.retro_image`) und Monitore im Bauwagen sind grob gepixelt mit Palette bzw. Grünstufen und Bayer-Raster.
- Leistung: `--shot=… --frames=600 --bench [--walk]` gibt GPU-/Bildzeiten und Spitzen je System aus (Gras, Wald); mit `--disable-vsync` vor `--path` ungebremst
- Ton-Mischpult: Pausemenü im Entwicklermodus → „Ton-Mischpult“ oder direkt `Godot --path . -- --nostory --mixer`: jeder Ton mit Regler (dB), ▶ zum Probehören, Speichern in `assets/sounds/pegel.cfg`.
- Entwicklermodus: F9 im Spiel (oder `-- --dev`, Schalter in den Einstellungen): Kreatur/Tiere durch Wände, Spuren (auch Karte), KI-Infokasten, Test-Knöpfe im Pausemenü (`devmode.gd`).
- Story-Schritt direkt (mit `--shot`): `--story=<schritt>` (intro, wood, fire, gen, crate, call1, hunt, wait, call18, hut, return, report1, sleep, call_d2, trail, report_d2, free) [`--flowcall=<methode>`, z. B. `on_radio`, `sleep`, `_fake_call`]; neues Spiel ohne Story: `-- --nostory`
- Tier-Posen: `--animal --pose=rest|eat|drink|walk|run|sit|dead` (Reh, Wolf, Wildschwein vor der Kamera)
- Nur Syntax: `Godot --headless --path . --check-only --script scripts/x.gd` (Fehler zu G/Terrain/Sfx ignorieren)
- Typinferenz: Werte aus Dictionaries/Arrays brauchen explizite Typen (`var x: float = d["k"]`).

## Grafikstil (Retro-Horror: grobe Pixel, wenige Farben, dichter Nebel)
- Alle Stilwerte in `scripts/look.gd` (`Look.V`, gelesen über `G.look[...]`; Paare [Tag, Nacht] mischt `Look.dn`) und die feste Farbpalette `Look.PALETTE`. Frühere Stile (Comic, malerisch u. a.) sind entfernt; der Stand davor steckt in Commit 18d6372 (Comic) bzw. e366990.
- Grobe Pixel: 3D wird wirklich in 1/`pixel` Auflösung gerendert (`SCALING_3D_MODE_NEAREST`, MSAA/FXAA aus; HUD bleibt scharf, `main.apply_render_scale`).
- `shaders/retro.gdshaderinc`: `retro_snap` (Ecken rasten aufs Bildschirmraster → wackelnde Geometrie; am Ende von `vertex()` in Boden, Rinde, Laub, Wasser) und `retro_tex` (Texturen ohne Glättung, Texel-Mitte der passenden Mipmap). StandardMaterial3D (Camp, Gegenstände, Tiere, Hände) bekommt `TEXTURE_FILTER_NEAREST_WITH_MIPMAPS` über `scripts/style.gd` (Knoten „Style“, sieht jeden neuen MeshInstance3D; Meta `nostyle` schließt aus), wackelt aber nicht.
- Bildfilter `shaders/paint.gdshader` (CanvasLayer unter dem HUD): je Pixelblock eine Farbe, dunkle Töne kühl/helle warm, Vignette, Filmkorn, dann die Palette (42 Farben sRGB, Shader-Array fasst 48) mit Bayer-Raster (`palette` = Rasterstärke). Nächste Farbe in YCoCg mit doppelt gewichtetem Farbanteil (sonst kippt Grau ins Orange). Fehlen Töne (z. B. Haut, Nebelgrau), Farben ergänzen statt das Maß zu ändern; ein dunkler Warmgrauton zog graugrüne Kronen ins Beige.
- Nebel: feste graugrüne Nebelfarbe, dichter Distanznebel (`fog`); ferne Bäume enden nach `4.5 / fog` m (`forest.set_quality`). Lichtstrahlen (Volumen-Nebel, Anisotropie 0.35) und Bodennebel als FogVolume um den Spieler (nachts, Morgengrauen, Wetter) in `sky.gd`.
- Nacht dunkel (`exposure`/`ambient`/`moon`), Horizont und Baumumrisse bleiben erkennbar. Taschenlampe: `lamp_edge` = `spot_angle_attenuation` – KLEIN (0,1–0,15) = hell bis zum Rand mit harter Kante, groß bündelt das Licht zur Mitte und macht es dunkler.
- Bäume (`tree_gen.gd`): Typen 0–2 Fichte (gestapelte Kegel-Stufen, `_tier`), 3–4 Kiefer (kahler Stamm, Schirmkrone aus flachen Ballen), 5 Laubbaum, 6 Birke (Ballenkronen aus verformten Kugeln, `_blob`); wenige Ecken, Kronen mit 32×32-Pixeltexturen (`needle_pixel_image`/`leaf_pixel_image`, eine Wiederholung je `TEX_M` m), Kronenfarbe × `TEX_GAIN` (Texturen sind dunkler als Weiß), Laub ohne Flattern (`flutter` 0). Nadelfarbe `FIR_COL`/`PINE_COL` im Material, gedämpfte Sonne `NEEDLE_GAIN`; Ballenkronen: Eckfarbe × Instanzfarbe × `BLOB_VAL` (heller überstrahlt die Sonnenseite weiß). Birkenrinde gemalt (`birch_bark_image`).
- Fernansichten `assets/textures/painted/far_*.png` rendert `tools/paint.gd` aus den nahen Meshes (nach Änderungen in `tree_gen.gd` neu rendern); Fichte/Kiefer in Nadelfarbe (paint.gd wandelt nach linear um wie die `source_color`-Uniform im Spiel, sonst wird die Ferne blass), Laubbaum/Birke weiß, im Spiel eingefärbt.
- Mischwald (`forest._scatter`, eigener Zufall `rng_mix`, Positionen bleiben gleich): um Camp, See und Wiesen viele Laubbäume und Birken, zur Höhle des Biests (`G.lair`) und zu den Randhügeln hin nur Fichten, dort dunkler getönt.
- Laub-Shader: `shaders/foliage.gdshaderinc` mit eigenem `light()` (weiche Lichtkante, warm/kühl, Gegenlicht); `foliage.gdshader` mit Kantenglättung, `foliage_noaa.gdshader` ohne (Gras, ferne Bäume). Die Zeile `if (!FRONT_FACING) NORMAL = -NORMAL` NICHT entfernen: Godot dreht Rückseiten-Normalen selbst um, die Zeile macht das rückgängig (sonst halbe Halme schwarz).
- Boden (`terrain.gdshader`, 5 Fotomaterialien über Splat-Gewichte) und Rinde (`bark.gdshader`): schlichtes Lambert ohne Glanz im eigenen `light()`.
- Gras (`grass.gd`): Büschel aus Foto-Halmen (CC0 grass_medium_02) und Farne (CC0 fern_02) in Zellen um den Spieler.
- Oberfläche (HUD + Menüs): `scripts/ui_style.gd` (per preload, `UI`): eckige Kästen mit 2-px-Rand (`box()`; der Innenabstand gleicht dickere Ränder aus, Layout bleibt), Farben aus der Palette, harter Schlagschatten, Pixelschrift Pixel Operator (CC0, `assets/fonts/`, normal/fett ab weight 0.7) ohne Glättung. Schriftgrößen immer über `UI.fs()` (Vielfache von 16 px, sonst ungleich breite Pixel); BBCode-Überschriften `[font_size=24]` rechnet `hud.set_panel_text` um. Menüseiten scrollen, wenn sie nicht ins Bild passen.
- Biest (`creature_body.gd`): dürr und überlang (~3,3 m), Wespentaille, Rippen/Wirbel, Doppel-Ellbogen, Hirsch-Sprunggelenke, Hirschschädel mit schiefem Geweih; Hüfthöhe folgt aus den Beinwinkeln (`_leg`, Füße bleiben am Boden). Haut hell aschgrau – dunkel verschwand es schon auf 25 m im Nebel. Im Stehen beim Beobachten Stop-Motion (Haltung springt alle 0,07–0,2 s), Zucken (`_twitch`), schiefer Kopf (`peer`). Augenschein `shaders/eye_glow.gdshader` (zur Kamera gezogen, sonst verdeckt ihn der Schädel; wächst mit der Entfernung, sonst frisst ihn das Pixelraster).
- Camp-Farben kräftig: Bauwagen rot mit weißen Rahmen, Pickup türkis, Zelt orange, Generator gelb.
- Ziel: Ultra bei 1440p ≥ 60 FPS (720p beim Laufen zuletzt ~175 FPS, GPU 2,6 ms).

## Regeln
- Assets nur CC0, Quelle in `assets/QUELLEN.md`. Keine Nachbildung bekannter Spiele oder Figuren.
- Jeder Download nur nach Rückfrage (Datei, Quelle, Größe).
- Commits: Autor „Schattentann <dev@localhost>“; Push nur auf Wunsch.
- Steam-Fahrplan: `steam/CHECKLISTE.md`, Store-Texte: `steam/STORE.md`.
- Ideen und geplante Arbeit (Tiere, Biest, Story mit Tagesablauf, Tutorial, Enden): `IDEEN.md`.
