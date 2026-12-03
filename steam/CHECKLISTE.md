# Weg auf Steam – Checkliste

Was schon im Projekt ist:
- `scripts/platform.gd` (Autoload „Platform“): nutzt GodotSteam, wenn das Plugin da ist; ohne Plugin läuft alles normal.
  Erfolge, Rich Presence und die erste Sprache aus der Steam-Einstellung. 11 Erfolge (IDs unten).
- Demo-Modus: Export mit Feature-Tag `demo` (Vorlage „Windows Demo“). Titel zeigt „DEMO“, Ende am Morgen von Tag 3, keine Erfolge.
- `export_presets.cfg`: Windows, Windows Demo, Linux. Ausgabe nach `../builds/…`.
- `steam/STORE.md`: Store-Texte DE/EN, Tags, Systemanforderungen, Bildgrößen.

## 1. Was du selbst machen musst (Konto und Bezahlung)
1. Steamworks-Partnerkonto anlegen: partner.steamgames.com. Dafür brauchst du Bankdaten, Steuerformular und die App-Gebühr von 100 $ je Spiel. Die Demo ist kostenlos und hängt am Hauptspiel.
2. App anlegen, App-ID notieren und in `steam/steam_appid.txt` eintragen. Dort steht jetzt 480, die Test-App „Spacewar“.
3. Demo-App im Steamworks-Backend anlegen: „Demo“ beim Hauptspiel.

## 2. Downloads (ich frage vorher)
1. **Godot-Exportvorlagen 4.7.2** von godotengine.org, etwa 1 GB. Ohne sie kann Godot keine .exe bauen.
2. **GodotSteam GDExtension** passend zu Godot 4.7 von godotsteam.com bzw. GitHub, in `addons/godotsteam/`. Beim Testen muss `steam_api64.dll` neben der .exe liegen.

## 3. Erfolge im Steamworks-Backend anlegen (API-Namen exakt so)
| ID | DE | EN |
|---|---|---|
| NOTEBOOK | Revierförster | District forester |
| FIRST_PHOTO | Beweisstück | Exhibit A |
| TRAIL_CAM | Erwischt | Caught on camera |
| ALL_PAGES | Albrechts Strecke | Albrecht's route |
| REMAINS | Heimgekehrt | Brought home |
| NEST | Kein Ort zum Heilen | Nowhere to heal |
| STAND | Hochsitz | High seat |
| NIGHTS_3 | Drei Nächte | Three nights |
| ESCAPE | Ausgeflogen | Airlifted |
| KILL | Der Hohle | The Hollow One |
| NIGHTMARE | Albtraum | Nightmare |

Rich Presence: Lokalisierungsdatei mit `"#Status" "{#status}"`. Der Text kommt fertig aus dem Spiel.

## 4. Bauen und hochladen
1. In Godot: Projekt → Exportieren → „Windows“ bzw. „Windows Demo“.
   Alternativ per Kommandozeile: `Godot --headless --path . --export-release "Windows" ../builds/windows/Schattentann.exe`
2. Steamworks SDK → `tools/ContentBuilder`: Depot-Skripte auf `builds/windows` zeigen lassen und mit `steamcmd +login … +run_app_build …` hochladen. Das Login machst du selbst.
3. Build im Backend auf den Branch „default“ setzen und über Steam testen (Erfolge, Overlay mit Shift+Tab).

## 5. Store-Seite und Veröffentlichung
1. Store-Seite mit Texten aus `STORE.md`, Capsules und mindestens 5 Screenshots. Trailer empfohlen.
2. Fragebogen zu Inhalten ausfüllen: Gewalt (Jagd, Tierkadaver, Blut), Horror, keine Sexualität.
3. „Coming Soon“ mindestens 2 Wochen vor dem Release. Steam verlangt das; die Zeit dient dem Sammeln von Wunschlisten.
4. Seite und Build bei Valve zur Prüfung einreichen. Die Prüfung dauert ein paar Tage.
5. Demo idealerweise beim Steam Next Fest zeigen.

## 6. Noch offen im Spiel (vor Release)
- App-Icon (`icon.svg`/`.ico`) und Startbild
- Leistung auf schwächerer Hardware messen, Grafikstufe „niedrig“ prüfen
- Spieltest über mehrere Nächte (Balance, Bugs)
- Gamepad-Steuerung (Steam Deck), falls gewünscht
