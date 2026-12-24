# Licht in Schattentann – Recherche und Plan (Stand 12.12.2026)

## 1. Wie Spiele Licht berechnen (Kurzfassung der Recherche)

Licht in Echtzeit besteht aus zwei Teilen: **direktes Licht** (Sonne, Mond, Lampe, Feuer → Fläche → Auge) und **indirektes Licht** (alles, was vorher schon einmal abgeprallt ist: Himmelslicht, Licht vom Boden, von Wänden). Direktes Licht ist billig, indirektes ist teuer; fast jede Technik ist ein Kompromiss dazwischen.

**Direktes Licht**
- *Clustered/Forward+ Shading:* Der Bildraum wird in 3D-Zellen (Cluster) zerlegt, jede Zelle kennt nur die Lichter, die sie treffen. So kosten viele kleine Lichter wenig. Godot 4 Forward+ arbeitet so – Feuer, Lampe, Fackeln, Mündungsfeuer sind deshalb günstig, solange sie **ohne Schatten** laufen.
- *Schattenkarten (Shadow Maps):* Die Szene wird aus Sicht des Lichts in eine Tiefenkarte gezeichnet. Für die Sonne teilt man den Sichtbereich in 2–4 Kaskaden (PSSM), damit Nahes scharf und Fernes grob ist. Schatten sind der teure Teil: jede Schattenlampe zeichnet die Szene noch einmal. Typische Fehler: Eigenschatten-Akne (zu wenig *Bias*), abgelöste Schatten (zu viel *Bias*); *Normal Bias* ist meist die bessere Stellschraube.
- *Abfall mit der Entfernung:* Physikalisch fällt Licht mit 1/d² ab. Für Füll- und Stimmungslichter nimmt man oft weicheren Abfall, damit kein greller Fleck direkt an der Lampe entsteht.
- *Lichtmasken (Cookies/Projektoren):* Ein Bild vor der Lampe formt den Kegel – Taschenlampen bekommen so Ring, Hotspot und leichte Unregelmäßigkeit statt eines perfekten Kreises.

**Indirektes Licht (Global Illumination)**
- *Gebacken (Lightmaps):* Am billigsten zur Laufzeit, aber starr – passt nicht zu Tageszeit, Wetter und wandernder Lampe.
- *Godot-Optionen:* LightmapGI (gebacken), VoxelGI (mittel, Lichtlecks an dünnen Wänden), SDFGI (skaliert auf große Welten, aber das teuerste Verfahren, leidet bei schneller Kamera), dazu SSIL/SSAO im Bildraum.
- *Gefälschte GI („fake GI“):* Halbkugel-Umgebungslicht (Himmel oben, Boden unten), schwache schattenlose Fülllichter gegenüber dem Hauptlicht, Umgebungsverdeckung (AO). Viele Spiele erzeugen dazu eine **Himmelssicht-/Kronendach-Karte** von oben: Wo Bäume stehen, kommt weniger Himmelslicht an. Ambient Obscurance behandelt Laub als halbdurchlässiges Medium statt als feste Fläche.

**Belichtung**
- Szenen werden in HDR berechnet und per *Tonemapping* (ACES, Filmic, AgX) auf den Bildschirm gebracht. Automatische Belichtung (Augenanpassung) erlaubt echte Helligkeitsunterschiede, ist aber unruhig und schwer zu bändigen.

**Horror-spezifisch**
- Licht ist Spielmechanik: Es lenkt (Scheinwerfer, Laterne am Weg), versteckt (Kegel zeigt nur einen Ausschnitt) und verrät (Monster bemerkt die Lampe).
- Zu viel sichtbarer Lichtkegel in der Luft nimmt dem Unbekannten den Schrecken; zu dunkle Nächte sind die häufigste Beschwerde, weil Bildschirme stark unterschiedlich sind → Helligkeitsregler und lesbare Silhouetten (Horizont, Baumumrisse) sind Pflicht.
- Retro-/PS1-Stil: wenige Lichter, gebackenes oder per Ecke berechnetes Licht, Nebel als Gestaltungsmittel (verdeckt die Ferne, schafft Spannung).

## 2. Stand im Spiel

| Bereich | Heute | Bewertung |
|---|---|---|
| Sonne/Mond | DirectionalLight3D, PSSM 2–4 Kaskaden, Schatten bis 50–150 m | gut |
| Himmelslicht | Umgebungslicht aus dem Himmel, nachts Mondgrundton | **überall gleich** – Waldboden unter dichten Kronen so hell wie die Wiese |
| Hinter der Schattenweite | Boden voll besonnt | **Lichtsprung**: ab 80–150 m wird der Wald plötzlich hell |
| AO / indirekt | SSAO (ab mittel), SSIL nur ultra | ok, sieht aber nur den Bildschirm |
| Taschenlampe | SpotLight mit Schatten, harte Kante | **perfekter Kreis**, keine Lampen-Struktur |
| Feuer, Fackeln, Lampen | Omni-Lichter, Feuer mit Schatten in der Nähe, Flackern | gut |
| Nebel | Distanznebel + Volumen-Nebel mit Lichtstrahlen, Bodennebel | gut |
| Bauwagen | Lampe, neu: Mondlicht durch Fenster | gut |
| Belichtung | ACES, Belichtung fest je Tag/Nacht | gut, bewusst ohne Augenanpassung |

## 3. Plan (nach Nutzen/Aufwand)

1. **Kronendach-Karte (Himmelsverdeckung) – umgesetzt.**
   `forest.build_canopy()` zählt beim Start die Kronenfläche aller Bäume (`forest.trees`) in eine 256×256-Karte über die ganze Welt (3,1 m je Texel), Bedeckung = 1 − e^(−Fläche), weichgezeichnet. Globale Shader-Variablen `canopy_tex` und `canopy_set` (Ursprung, 1/Größe, Stärke `forest.CANOPY_AO` = 0,5, Sonnenschatten-Weite aus `sky.apply_quality`), Funktionen in `shaders/canopy.gdshaderinc`. Boden, Rinde, Gras und Farn (`use_canopy`) lesen sie, die Kronen selbst nicht:
   - Umgebungslicht (Himmel) wird unter dichtem Kronendach gedämpft (`AO`, wirkt nur aufs indirekte Licht, Sonne und Lampe bleiben unberührt).
   - Ab 70 % der Sonnenschatten-Weite übernimmt die Karte nach und nach den Kronenschatten (bis −80 % Sonne), damit der ferne Wald nicht aufhellt, wo die echten Schatten enden.
   Gemessen: tiefer Fichtenwald mittags ~9 % dunkler (Helligkeit 18,6 statt 20,4), mittlerer Wald ~4 %, Wiese und Camp unverändert; nachts kaum (dort zählt die Lampe). Bildzeit unverändert (720p Ultra, Laufen: GPU 3,1 ms, Bild 7,7 ms). Vergleich: `--nocanopy`, Karte als Bild: `--canopypng=<pfad>`.
   Bewusst schwach gehalten: stärker (0,65) machte den Waldboden matschig-dunkel, bevor die Palette noch Stufen hatte.
2. **Taschenlampen-Maske – umgesetzt.** `player._lamp_mask()` erzeugt eine 128×128-Maske (heller Kern, dunkler und heller Reflektor-Ring, leichte Kratzer/Staub auf dem Glas) für `flash.light_projector`; kein Download. Die harte Kante (`lamp_edge`) bleibt. Vergleich: `--nomask`. Der Lichtkegel zeigt jetzt einen sichtbaren Ring statt einer gleichmäßigen Scheibe, der Rand bleibt hart.
   Inspirationsbilder wurden nicht heruntergeladen (Regel: jeder Download nur nach Rückfrage); die Quellen unten wurden nur gelesen.
3. **Mondbahn auf dem See – umgesetzt.** Nachts bei klarem Himmel funkeln die Wellen, die den Mond zum Auge spiegeln (`water.gdshader`: Spiegelung über die Wellen-Normale, harte Schwelle, ein zweites Rauschen bricht die Bahn in einzelne Pixel auf). Die Richtung folgt dem Mond, aber höchstens 16° hoch (`water.gd`) – beim hohen Mond läge die Spiegelung sonst direkt vor den Füßen am Ufer. Bei Wolken/Regen schwächer. Kosten: nicht messbar (Nacht am See: GPU 2,2 ms).
4. **Feuerschein unter den Kronen – getestet, verworfen.** Ein schwaches, schattenloses Licht über dem Feuer, das nur auf Bäume wirkt (eigene Render-Ebene, damit es nicht in den Bauwagen scheint), brachte nichts: die Lichtung um das Camp ist 42 m groß, so weit reicht Feuerschein im Nebel nicht; künstlich verstärkt hätte er unecht gewirkt. Wieder entfernt.
5. **Lampe verrät und blendet – umgesetzt (Spielmechanik, `creature.gd`).**
   - *Licht verrät:* Nachts draußen (nicht im Bauwagen, nicht im sicheren Camp) sieht das Biest eine eingeschaltete Lampe bis 150 m weit (Wetter verkürzt) und geht ihr nach (`lamp_pull`, Zustand `investigate` ungefähr zum Spieler). Zeigt der Kegel zu ihm hin, dreimal so oft. Ausgeschaltet nur Lärm und Streifzüge, die dann 25 % seltener kommen. Grob: mit Lampe etwa doppelt so viele Begegnungen pro Nacht.
   - *Licht blendet:* Trifft der Kegel es (`seen_by_lamp`), weicht es in Phase 0–1 immer zurück (kurzes Zucken, Knurren); ab Phase 2 macht das Licht es eher wütend (Angriff wahrscheinlicher). Je ein Gedanke beim ersten Mal. Raserei (falscher George) bleibt unberührt.
   - *Kegel meiden:* Beim Anschleichen bleibt es in Phase 0–2 außerhalb des Lichtkegels, am Rand im Dunkeln.
   - Edwins Seite vom 19. Okt. verrät den Kniff. Selbsttest „Lampe: Biest weicht zurück, Licht lockt es an“.
6. *Bewusst nicht:* SDFGI/VoxelGI (zu teuer bzw. Lichtlecks, das grobe Pixelraster frisst die Feinheiten), Augenanpassung (unruhig mit der festen Palette), physikalische Lichteinheiten (bringen im stilisierten Look nichts).

## 4. Zweite Runde (Dezember 2026)

- **Taschenlampe:** weiche 256²-Maske mit weitem Kegel statt harter Kante, Rücknahme vor nahen Flächen, zurückgeworfenes Licht am Auftreffpunkt. Vor der Wagenwand waren vorher 3 % der Fläche überstrahlt (hellste Stellen 254 von 255), jetzt 0,6 % (230).
- **Anpassung an den Ort:** Entgegen Punkt 6 oben gibt es nun eine kleine, langsame Augenanpassung – aber nicht nach Bildhelligkeit (das war unruhig), sondern nach Kronendach und Wagen. Dichter Fichtenwald mittags: Mittel 56 statt 40. Bauwagen mit Lampe: 5 % statt 46 % reines Schwarz.
- **Wolkenschatten** auf Boden, Rinde und Laub; **Abendrot** und blaue Stunde auch im See; Mond wandert jetzt von Ost nach West.
- **Feuer:** trägt nachts über den ganzen Platz, tags nur ein Viertel.
- **Außenlampe** am Bauwagen mit Strom.
- Messen und vergleichen: `--tour` (siehe CLAUDE.md).

## Quellen
- [Clustered Shading (Olsson u. a.)](https://www.cse.chalmers.se/~uffe/clustered_shading_preprint.pdf), [Clustered Shading mit Schatten](https://www.cse.chalmers.se/~uffe/ClusteredWithShadows.pdf)
- [NVIDIA: Direct and Indirect Lighting](https://blogs.nvidia.com/blog/direct-indirect-lighting)
- [MegaLights, SIGGRAPH 2025](https://www.advances.realtimerendering.com/s2025/content/MegaLights_Stochastic_Direct_Lighting_2025.pdf)
- [Godot: Introduction to global illumination](https://docs.godotengine.org/en/4.7/tutorials/3d/global_illumination/introduction_to_global_illumination.html), [SDFGI](https://docs.godotengine.org/en/4.7/tutorials/3d/global_illumination/using_sdfgi.html), [Faking global illumination](https://docs.godotengine.org/en/4.7/tutorials/3d/global_illumination/faking_global_illumination.html), [Lights and shadows](https://docs.godotengine.org/en/stable/tutorials/3d/lights_and_shadows.html), [Volumetric fog](https://docs.godotengine.org/en/4.7/tutorials/3d/volumetric_fog.html)
- [Sloan u. a.: Ambient Obscurance für Büsche und Sträucher](https://users.cs.utah.edu/~ladislav/sloan13ambient/sloan13ambient.pdf), [Kontkanen: Ambient Occlusion Fields](https://users.aalto.fi/~laines9/publications/kontkanen2005i3d_paper.pdf)
- [gamedev.net: Halbkugel- und Fülllicht](https://gamedev.net/forums/topic/662969-suggestions-for-simulating-ambient-light/5193588/)
- [Unreal: Physical lighting units](https://dev.epicgames.com/documentation/unreal-engine/using-physical-lighting-units-in-unreal-engine), [BeamNG: Physically Based Lighting](https://documentation.beamng.com/modding/lighting/pbl/)
- Horror: [Bloody Disgusting: Lighting in horror games](https://bloody-disgusting.com/news/3227846/horror-declassified-a-look-at-lighting-in-horror-games/), [Rely on Horror: Flashlight](https://www.relyonhorror.com/articles/lest-we-forget-hey-where-did-you-get-that-flashlight), [MCV: Until Dawn](https://www.mcvuk.com/development-news/creating-the-atmosphere-of-until-dawn/), [Unity: Into the Dead lighting](https://unity.com/resources/pikpok-into-the-dead-our-darkest-days)
- Retro: [Godot PSX style demo](https://github.com/MenacingMecha/godot-psx-style-demo), [GamesRadar: Low poly horror](https://www.gamesradar.com/games/survival-horror/indie-devs-discuss-why-low-poly-works-so-well-for-horror-i-actually-think-those-limitations-encourage-weird-unique-compromises)
