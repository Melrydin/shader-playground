# ShaderPlayground

Godot-Spielwiese für eine 2D-Pixelart-Welt mit Dual-Grid-Terrain, wiederholter
Grastextur, wiederverwendbaren Weltobjekten und einem gemeinsamen Tag-Nacht-Zyklus.

Die Umsetzung orientiert sich an den Beispielen von **jess-hammer**. Die verwendeten
GitHub-Projekte und ihre Rolle sind unter [Quellen und Credits](#quellen-und-credits)
aufgeführt.

## Voraussetzungen und Start

- Godot **4.7**, geprüft mit Godot **4.7.2**.
- Renderer: **Compatibility / GL Compatibility**.
- GDScript; eine .NET-Installation ist für dieses Projekt nicht erforderlich.
- Optional für Formatierung und Lint-Prüfung: **gdtoolkit**, hier mit Version **4.5.0** geprüft.

1. `project.godot` in Godot importieren und öffnen.
2. Den Import der Grafiken abwarten.
3. Mit **F5** das Projekt starten.
4. Mit **F6** lässt sich alternativ die geöffnete Szene starten.

Die Hauptszene ist `world/dual_grid.tscn`.

Start über die Kommandozeile, ausgeführt im Projektordner:

```bash
godot --path .
```

Falls die Godot-Datei auf dem eigenen Rechner anders heißt, `godot` in den Befehlen
durch den passenden ausführbaren Pfad ersetzen.

## Funktionsumfang

- Dual Grid mit 32 × 32 Pixel großen Kacheln und 16 Eckkombinationen.
- Dirt, Sand und Gras als übereinanderliegende Darstellungsebenen.
- Durchgehende Grastextur über Kachelgrenzen hinweg.
- Objektvorlage mit automatisch übernommener Schattenmaske.
- Y-Sortierung für Weltobjekte.
- Auf den Boden projizierte Baum- und Kronenschatten mit festem Stamm-Anker.
- Windbewegung der Krone mit synchron bewegter Schatten-Silhouette und festem Stamm.
- Gemeinsamer Wind-Controller für Stärke, Richtung und Bewegung aller Bäume.
- Sonnenlicht, Mondlicht, Dämmerung und automatische Spielzeit.
- Gemeinsame Schattenrichtung, Schattenlänge und Deckkraft abhängig vom Lichtstand.

## Projektstruktur

```text
project.godot
.gdlintrc                          # Einstellungen für gdlint
world/
  dual_grid.tscn                   # Hauptszene und gespeicherte Weltzellen
  dual_grid.gd                     # Terrain-Abfragen, Bitmasken und Display-Aufbau
terrain/
  terrain_texture.gdshader         # Ersetzt rote Maskenflächen durch eine Textur
  textures/                        # gras.png, sand.png, dirt.png
  tiles/                           # tilemapPlaceholders.png und *_maske.png-Atlanten
water/
  pixel_water.gdshader, pixel_water.tres   # Wasseroberfläche, Lichtmuster, Uferschaum
  riverbed.gdshader, riverbed.tres         # Sichtbarer Flussgrund unter dem Wasser
  shore_bank.gdshader, shore_bank.tres     # Nasser Uferrand auf dem Boden
  shore_field.gdshaderinc          # Gemeinsame, unregelmäßige Uferlinie
  water_motion_noise.tres          # Gemeinsames Bewegungsrauschen
  LICENSE-pixel-water.txt          # MIT-Lizenz der Wassershader-Referenz
  textures/                        # Ufer- und Bank-Frames, Lichtmuster, Kieselgrund
objects/
  world_object.tscn                # Gemeinsame Objektvorlage
  tree/                            # tree.tscn und tree.png
  shadow/                          # projected_shadow.gd und .gdshader
  wind/                            # foliage_wind.gdshader, *.gdshaderinc, Lizenz
environment/
  day_night_cycle.tscn, .gd        # Spielzeit, Beleuchtung und Sonnen-/Mondstand
  wind_controller.tscn, .gd        # Gemeinsame Windstärke, Richtung und Geschwindigkeit
```

Die zugehörigen `.uid`-Dateien erhalten die Ressourcenidentität. Der Ordner
`.godot/` enthält generierte Import- und Editordaten und ist über `.gitignore`
ausgeschlossen.

## Szenenaufbau und Zeichenreihenfolge

```text
DualGrid
├── DayNightCycle
│   ├── AmbientLight (CanvasModulate)
│   ├── SunLight (DirectionalLight2D)
│   └── MoonLight (DirectionalLight2D)
├── WindController
├── GridContainer
│   ├── WorldGrid
│   ├── DisplayDirt
│   ├── DisplaySand
│   ├── DisplayGras
│   ├── DisplayWaterBank
│   └── DisplayWater
└── ObjectContainer
    ├── Tree
    ├── Tree2
    ├── Tree3
    └── Tree4
```

| Ebene | Z Index | Aufgabe |
|---|---:|---|
| DisplayDirt | 0 | Grundfläche unter allen Geländearten |
| DisplaySand | 1 | Sandfläche unter Sand, Gras und Wasser |
| DisplayGras | 2 | Grasfläche und Grastextur |
| DisplayWaterBank | 3 | Nasser, abgedunkelter Uferrand |
| DisplayWater | 4 | Animiertes Wasser und Uferschaum |
| Projizierte Schatten | effektiv 5 | Bodenschatten unter den Weltobjekten |
| ObjectContainer | 10 | Gemeinsame Ebene der sichtbaren Objekte |

`ObjectContainer` hat **Y Sort Enabled** aktiviert. Die Objekt-Roots haben relativ
Z Index `0`. Ihre Y-Position bestimmt die Reihenfolge: weiter unten platzierte
Objekte werden vor weiter oben platzierten Objekten gezeichnet.

`ProjectedShadow` hat relativ Z Index `-5`. Zusammen mit dem Container ergibt das
Z Index `5`, sodass die Schatten über dem Gelände und unter allen Objekten liegen.

## Terrain bearbeiten

1. `world/dual_grid.tscn` öffnen.
2. `GridContainer/WorldGrid` auswählen.
3. Im unteren **TileMap**-Panel eine Platzhalterkachel auswählen und die Karte malen.
4. Szene speichern und mit **F6** starten.

Die vier Platzhalterkacheln bestimmen den Geländetyp:

| WorldGrid-Atlasposition | Farbe | Gelände | Interner Terrain-Wert |
|---|---|---|---:|
| `(0, 0)` | Grün | Gras | 2 |
| `(1, 0)` | Beige | Sand | 1 |
| `(2, 0)` | Braun | Dirt | 0 |
| `(0, 1)` | Blau | Wasser | 3 |
| Leere Zelle | Transparent | Leer | -1 |

Das WorldGrid verwendet Source ID `0`. Die Atlasposition bestimmt den Geländetyp.

Beim Start blendet `dual_grid.gd` das WorldGrid aus und erzeugt die Display-Zellen.
Änderungen an der Karte erscheinen damit beim nächsten Start. Die Display-Ebenen
werden automatisch erzeugt und müssen nicht von Hand bemalt werden.

### Dual-Grid-Prinzip

Die vier Display-Ebenen sind gegenüber dem WorldGrid jeweils um `(16, 16)` versetzt,
also um eine halbe Kachel. Eine Display-Zelle liest vier WorldGrid-Zellen:

```text
oben links:   cell + (0, 0)    Bitwert 1
oben rechts:  cell + (1, 0)    Bitwert 2
unten links:  cell + (0, 1)    Bitwert 4
unten rechts: cell + (1, 1)    Bitwert 8
```

Aus der Summe der belegten Ecken entsteht eine Maske von `0` bis `15`.
Beispielsweise bedeutet `9`, dass oben links und unten rechts gefüllt sind.
Maske `0` entfernt die Display-Zelle.

Die vier Geländeebenen verwenden unterschiedliche Füllkriterien:

- Dirt: Dirt, Sand und Gras zählen als gefüllt.
- Sand: Sand und Gras zählen als gefüllt.
- Gras: Gras zählt als gefüllt.
- Wasser: Nur Wasser zählt als gefüllt.

Wasser übernimmt für die unteren Geländeebenen den Typ des nächstgelegenen
verbundenen Ufers. Ein See in Dirt erzeugt dadurch keinen Sandstrand und ein
Grasufer läuft bis an dieselbe Wasserlinie. Die Zuordnung wird beim Neuaufbau
berechnet und verändert die gemalten WorldGrid-Kacheln nicht. Isoliertes Wasser
ohne angrenzendes Land verwendet Sand als Ersatzuntergrund.
Direkt anliegendes Gelände hat Vorrang vor Gelände, das nur eine Ecke berührt.
`DisplayWaterBank` belegt die Randzellen und die Landzellen direkt daneben; der
nasse Rand wird dort vom Shader gezeichnet (siehe [Uferlinie](#uferlinie)).
Die unteren Ebenen liefern damit den Untergrund für transparente Übergänge.
Beim vollständigen Neuaufbau wird jede betroffene Display-Zelle einmal aktualisiert.

### Display-TileSet und Atlas-Anordnung

Alle vier Display-Ebenen teilen sich ein TileSet:

| Source ID | Konstante in `dual_grid.gd` | Grafik |
|---:|---|---|
| 0 | `DisplaySource.GRASS` | `gras_maske.png` |
| 1 | `DisplaySource.DIRT` | `dirt_maske.png` |
| 2 | `DisplaySource.SAND` | `sand_maske.png` |
| 3 | `DisplaySource.WATER` | `water_shore_frames.png` |
| 4 | `DisplaySource.WATER_BANK` | `water_bank_frames.png` |

Die Atlanten sind 128 × 128 Pixel groß und enthalten ein 4 × 4-Raster mit
32 × 32 Pixeln pro Feld. Die Masken liegen im Atlas in dieser Reihenfolge:

```text
 4  10  13  12
 9  14  15   7
 2   3  11   5
 0   8   6   1
```

`MASK_TO_ATLAS` ordnet die Bitmaske der jeweiligen Atlasposition zu.
Bei einer anderen Atlas-Anordnung muss diese Tabelle angepasst werden.
Bei geänderten Source IDs müssen auch die `DisplaySource`-Werte angepasst werden.

## Durchgehende Terraintexturen

`terrain_texture.gdshader` liegt auf getrennten Materialien von `DisplayGras`,
`DisplaySand` und `DisplayDirt`.
Er erkennt deckende rote Flächen im Masken-Atlas und ersetzt sie durch die
wiederholbare Textur der jeweiligen Ebene. Die übrigen Randfarben und die
Transparenz bleiben erhalten.

Die Texturkoordinaten entstehen aus der Weltposition. So läuft das Muster über
mehrere Kacheln hinweg, ohne an jeder Kachel neu zu beginnen.

| Shader-Parameter | Bedeutung |
|---|---|
| Terrain Texture | Flächentextur der jeweiligen Ebene: `gras.png`, `sand.png` oder `dirt.png` |
| Texture Scale = 1 | Textur in ihrer gespeicherten Größe |
| Texture Scale = 2 | Muster doppelt so groß |
| Texture Scale = 0.5 | Muster halb so groß |

Zum Texturwechsel die gewünschte Display-Ebene auswählen und im Inspector unter
`Material > Shader Parameters > Terrain Texture` die passende Textur aus
`terrain/textures/` einsetzen. Der TileSet-Atlas behält die zugehörige Datei aus
`terrain/tiles/` mit der Endung `_maske.png`. Die Atlas-IDs müssen zum Skript passen:
Gras = 0, Dirt = 1, Sand = 2. Die roten Maskenflächen müssen deckend rot bleiben.
Texturen werden mit Nearest-Filter abgetastet, damit die Pixelkanten erhalten bleiben.

## Eigene Wassertexturen

Das Wasser-Material `water/pixel_water.tres` verwendet die Effektberechnung
des jess-hammer-Beispiels mit dessen Noise-Einstellungen und eigenen Lichtmustern.
`Deep Water Opacity` hebt die Deckkraft im tiefen Inneren an, direkt am flachen
Rand scheint der passende Boden durch. Der Wert 0 verwendet die ursprüngliche
Transparenzberechnung ohne diese Erweiterung.
Die aktuelle Abstimmung folgt einem trüben, grün-grauen Flusswasser: `Water Color`
`(0.33, 0.39, 0.37, 0.35)`, `Deep Water Opacity` 0.55 und ein Kieselgrund
(`water/textures/flussgrund_kiesel.png`) im Material `water/riverbed.tres`.
`Shallow Color` tönt das flache Uferband hell grau-beige, unabhängig vom Untergrund;
`Shallow Start`/`Shallow End` legen fest, wo das Band zwischen Ufer (1) und tiefem
Wasser (0) beginnt und endet. Alpha 0 schaltet die Tönung ab.
Der Shader erzeugt Wasserfarbe, Lichtmuster und Schaum.
In der Hauptszene ist Wasser als vierte Terrainart eingerichtet. Zum Malen
`GridContainer/WorldGrid` auswählen und die blaue Kachel unterhalb der grünen
Gras-Kachel verwenden (`(0, 1)`). Speichern und mit F6 starten. Der automatische
Aufbau erzeugt `DisplayWater`, dessen Material Wasser und Schaum animiert.
Für die Farbe in der Hauptszene `GridContainer/DisplayWater` auswählen und unter
`Material > Shader Parameters > Water Color` den Wert ändern. Eine vorhandene
Wasserfläche mit Gras, Sand oder Dirt übermalen oder mit dem Radierer löschen.
Die Änderung wird wie bei den übrigen Geländearten beim nächsten Start sichtbar.

### Uferlinie

Wasser, Flussgrund und nasser Rand berechnen ihre Uferlinie gemeinsam in
`water/shore_field.gdshaderinc`, nicht aus Kachelmasken. Dadurch ist das Ufer
unregelmäßig, ohne Wiederholung und ohne Nähte an Kachelgrenzen.

1. `dual_grid.gd` schreibt beim Neuaufbau eine kleine Datentextur mit einem Texel je
   Weltzelle: Rot ist der Abstand der Zelle zur Küste (Chamfer-Abstand, an der Küste
   128, 32 Stufen je Zelle).
2. Der Shader interpoliert daraus pro Pixel den Abstand zur Küste in Pixeln und
   verschiebt ihn mit prozeduralem Rauschen. Positiv ist Wasser, negativ Land.
3. Die Wasserkante bewegt sich zusätzlich leicht als Welle über den nassen Rand
   (`Wave Reach`, `Wave Speed` im Wasser-Material); der nasse Rand steht still.

Die gemeinsamen Werte stehen unter **Project Settings → Shader Globals**:

| Wert | Bedeutung |
|---|---|
| `shore_roughness` | Wie weit das Ufer aus- und einbuchtet, in Pixeln (Standard 8) |
| `shore_noise_scale` | Größe der Buchten; kleiner ergibt größere Buchten (Standard 0.03) |
| `shore_field`, `shore_field_origin`, `shore_field_size`, `shore_cell_size` | Werden vom Skript gesetzt |

`shore_roughness` plus nasse Randbreite sollte unter einer halben Zelle
(16 Pixel) bleiben, sonst wird der Rand an den belegten Zellen abgeschnitten.

Der nasse Uferrand kommt aus `water/shore_bank.gdshader` mit dem Material
`water/shore_bank.tres`. Er zeichnet keine eigenen Farben, sondern multipliziert den
Boden darunter (`blend_mul`). Dirt, Sand und Gras behalten so ihre Textur und werden
zum Wasser hin in wenigen, gerasterten Stufen dunkler, wie nasse Erde.

| Parameter | Bedeutung |
|---|---|
| `Wet Tint` | Farbe, mit der der Boden an der Wasserlinie multipliziert wird |
| `Wet Width`, `Wet Width Variation` | Breite des nassen Rands auf Land in Pixeln |
| `Under Water Width` | Wie weit die Abdunklung unter das Flachwasser reicht |
| `Steps`, `Edge Dither` | Anzahl der Helligkeitsstufen und wie ausgefranst ihre Kanten sind |

`Shore Depth Width` im Wasser- und im Flussgrund-Material legt die Breite des
Flachwasserbands fest; beide Werte gleich halten. Der helle, durchscheinende
Saum im Flachwasser kommt aus `Shallow Color` des Wasser-Materials.

| Datei | Bedeutung |
|---|---|
| `water/shore_field.gdshaderinc` | Gemeinsame Uferlinie für Wasser, Flussgrund und nassen Rand |
| `water/shore_bank.gdshader`, `shore_bank.tres` | Nasser, abgedunkelter Uferrand |
| `water/textures/water_shore_frames.png`, `water_bank_frames.png` | Nur noch als Kachelfläche für die TileMapLayer; ihre Masken werden nicht mehr gelesen |
| `water/textures/water_caustics.png`, `water_highlights.png` | Lichtmuster und Glanzpunkte der Wasseroberfläche |
| `water/textures/flussgrund_kiesel.png` | Nahtloser Kieselgrund, 256 × 256 Pixel |

## Objektvorlage und neue Objekte

`objects/world_object.tscn` enthält den gemeinsamen Aufbau:

```text
WorldObject (Node2D)
├── Sprite2D
└── ProjectedShadow (Sprite2D)
```

Der Schatten-Node besitzt bereits Material und Projektionsskript. Er übernimmt
die Textur des sichtbaren Sprites automatisch über `Source Sprite Path`, dessen
Standardwert `../Sprite2D` ist.

Ein neues Objekt erstellen:

1. **Scene → New Inherited Scene…** öffnen.
2. `world_object.tscn` als Vorlage auswählen.
3. Die neue Szene unter `objects/` in einem eigenen Unterordner speichern, z. B. `objects/bush/`.
4. Dem geerbten `Sprite2D` eine Textur zuweisen und ihn passend zum Root positionieren.
5. Unter `ProjectedShadow` den Fußpunkt und bei Bedarf Höhe und Breite einstellen.
6. Die neue Szene als Instanz unter `ObjectContainer` platzieren.

Der Objekt-Root dient als Sortierpunkt. Er sollte bei neuen Objekten ungefähr am
Bodenkontakt liegen. Die berechnete Transformation von `ProjectedShadow` wird vom
Skript gesteuert; den Ansatzpunkt über **Foot Pixel** einstellen.

### Baum und Stamm-Anker

`tree.tscn` erbt die Vorlage und ergänzt:

- `objects/tree/tree.png` als sichtbare Grafik mit 95 × 105 Pixeln.
- Sprite-Position `(0, -52)`.
- Schatten-Anker **Foot Pixel = `(46.5, 95.5)`**.

**Foot Pixel** ist eine Position innerhalb der untransformierten Bilddatei, gemessen
von deren oberer linker Ecke. Halbe Pixelwerte bezeichnen hier Pixelmittelpunkte.
Der Baum-Anker liegt auf einem deckenden Stamm-Pixel. Das Skript rechnet diesen
Punkt in die lokale Objektposition um und hält ihn bei Winkeländerungen fest.
Pixel unterhalb dieses Boden-Ankers werden aus der Schattenmaske ausgeschlossen.
Dadurch erzeugen die sichtbaren Wurzeln dort keinen zusätzlichen Schatten entgegen
der eigentlichen Schattenrichtung.

Negative Werte verwenden für die betreffende Achse die Standardposition:
horizontal die Bildmitte, vertikal den unteren Bildrand. Bei transparenten Rändern
oder versetztem Stamm sollte der Fußpunkt ausdrücklich gesetzt werden.

### Einstellungen der Schattenprojektion

| Inspector-Einstellung | Bedeutung |
|---|---|
| Follow Day Night Cycle | Gemeinsame Beleuchtungssteuerung verwenden |
| Object Height | Virtuelle Objekthöhe für die Schattenlänge, Standard 96 |
| Foot Pixel | Verankerung in der Bilddatei |
| Shadow Width | Breite der projizierten Silhouette, Standard 0.75 |
| Shadow Angle | Lokale Richtung bei deaktivierter oder fehlender Zyklussteuerung |
| Shadow Length | Lokale Länge bei deaktivierter oder fehlender Zyklussteuerung |

Bei lokaler Steuerung bedeutet `0°` rechts, `90°` unten, `180°` links und `270°` oben.
Die Schattenfarbe einschließlich Deckkraft wird im ShaderMaterial über
**Shadow Color** eingestellt.

Die Projektion verwendet die Alpha-Silhouette einer statischen Sprite-Textur.
SpriteSheets, Regionen und Animationen benötigen bei einer späteren Erweiterung
eine entsprechende Anpassung. Überlappende Schatten können sich durch Alpha-Blending
stärker abdunkeln.

## Wind für Bäume und Laub

Die Objektvorlage enthält einen Windshader am sichtbaren `Sprite2D`. In der
allgemeinen Vorlage ist Wind deaktiviert; `tree.tscn` aktiviert ihn für Bäume.
Neue unbewegliche Objekte können dieselbe Vorlage ohne Wind verwenden.

### Gemeinsamer Wind-Controller

In der Hauptszene **WindController** auswählen. Änderungen wirken sofort im Editor
und während des Spiels auf alle Bäume, die dem Controller folgen.

| Einstellung | Standard | Wirkung |
|---|---:|---|
| Wind Enabled | An | Schaltet den gemeinsam gesteuerten Wind ein oder aus |
| Wind Strength | 0.12 | Gemeinsame Stärke der Neigung und Bewegung |
| Wind Direction | 0° | Bewegungsrichtung: 0° rechts, 90° unten, 180° links, 270° oben |
| Wind Speed | 0.08 | Geschwindigkeit der vorbeiziehenden Windphase |
| Wind Noise Scale | 0.003 | Räumliche Unterschiede zwischen den Bäumen |

Die Richtung bezeichnet, **wohin** der Wind die Krone bewegt. Das Noise-Muster
wandert in dieselbe Richtung. Die Bäume neigen sich gemeinsam in diese Richtung,
mit unterschiedlich starken Böen und einer kleinen zusätzlichen Rotation.
Die projizierten Schatten verwenden dieselbe Verformung.

Der Controller liegt als Szene unter `environment/wind_controller.tscn`.
Er ist wie der `ObjectContainer` ein Kind von `DualGrid`. Controller werden über
die Gruppe `wind_controllers` gefunden; der nächste gemeinsame Vorfahr bestimmt
die Zuständigkeit. Neu platzierte Bäume übernehmen die aktuellen Werte automatisch.

### Einstellungen je Objekt

Unter **ProjectedShadow → Wind** lassen sich Ausnahmen einstellen:

| Einstellung | Standard | Wirkung |
|---|---:|---|
| Follow Wind Controller | An | Gemeinsame Werte übernehmen; für lokale Einstellungen deaktivieren |
| Wind Enabled | Baum: an, Vorlage: aus | Schaltet Wind für Objekt und Schatten gemeinsam |
| Wind Strength | 0.12 | Lokale Stärke bei abgeschalteter oder fehlender Controller-Anbindung |
| Wind Direction | 0° | Lokale Bewegungsrichtung |
| Wind Speed | 0.08 | Lokale Geschwindigkeit; 0 hält die Windphase an |
| Wind Noise Scale | 0.003 | Lokale räumliche Variation |
| Wind Base Lock | 0.35 | Hält den unteren Anteil über dem Fußpunkt unbewegt |

Die Stärke nimmt zur Krone hin zu. Die unteren 35 % der Strecke vom Fußpunkt
zur Bildoberkante bleiben mit dem Standardwert starr. Für vollständiges Abschalten
**Wind Enabled** deaktivieren; eine Geschwindigkeit von 0 liefert eine statische Windform.
Das lokale **Wind Enabled** bleibt auch bei aktivem Controller eine Freigabe je Objekt.
Eine windfreie Objektvorlage wird dadurch nicht automatisch eingeschaltet.

`foliage_wind.gdshaderinc` enthält die gemeinsame UV-Verformung. Sichtbarer Baum
und Schatten verwenden denselben Fußpunkt, dieselbe Engine-Zeit und dieselbe
Noise-Textur. Die Windphase wird aus der Weltposition des Fußpunkts bestimmt.
Dadurch bewegen sich verschiedene Bäume unterschiedlich, während der zugehörige
Schatten der jeweiligen Krone folgt.

Die Vorlage erzeugt die nahtlose Noise-Textur mit `FastNoiseLite`; eine zusätzliche
Bilddatei wird dafür nicht benötigt. Shaderparameter pro Instanz verhindern,
dass eine Änderung an einem Baum andere Bäume mit demselben Material verändert.

Der Shader erweitert die Zeichenfläche um einen Rand. Das Skript erweitert auch
die Culling-Grenzen, damit bewegte Blätter am Bild- und Viewportrand sichtbar bleiben.
Texturzugriffe außerhalb des Bildes ergeben Transparenz. Die bewegte Krone wird
zwischen benachbarten Texelpixeln interpoliert. Dadurch führen kleine Windbewegungen
zu weichen Übergängen, statt einzelne Bildpunkte abrupt umzuschalten. Die Interpolation
verwendet vormultiplizierte Farben, damit transparente Ränder keine dunklen Säume bilden.
Der geschützte Stammbereich und windfreie Objekte behalten den Nearest-Filter des Projekts.

Das Modell verwendet vollständige, statische Sprite-Texturen. Bei SpriteSheets
oder animierten Frames müssen Texturkoordinaten, Fußpunkt und Zeichenfläche passend
erweitert werden. Die Windanimation läuft über Shader-`TIME` und bleibt auch bei
pausiertem Tag-Nacht-Zyklus aktiv; `Engine.time_scale` beeinflusst ihre Geschwindigkeit.

## Sonnenstand und Tag-Nacht-Zyklus

In der Hauptszene **DayNightCycle** auswählen. Seine Szene liegt unter
`environment/day_night_cycle.tscn`.

| Inspector-Einstellung | Standard | Bedeutung |
|---|---:|---|
| Time Of Day | 9.0 | Spielzeit in Stunden von 0 bis 24 |
| Cycle Duration | 600 | Reale Sekunden für einen vollständigen Spieltag |
| Cycle Running | Aktiviert | Automatischer Ablauf während des Spiels |
| Sun Intensity | 0.7 | Maximale Stärke des Sonnenlichts |
| Moon Intensity | 0.22 | Maximale Stärke des Mondlichts |
| Day Ambient | RGB `(0.35, 0.38, 0.42)` | Umgebungslicht bei Tag |
| Night Ambient | RGB `(0.055, 0.075, 0.14)` | Umgebungslicht bei Nacht |
| Orbit Rotation | 0° | Dreht die gemeinsame Sonnen-/Mondbahn |
| Shadow Length Scale | 1.0 | Gemeinsamer Faktor für die Schattenlänge |
| Maximum Shadow Length | 256 | Begrenzung langer Schatten nahe dem Horizont |

Im Editor bleibt die Zeit stehen und zeigt den eingestellten Lichtzustand.
Beim Start läuft sie bei aktiviertem **Cycle Running** weiter. Für eine feste
Uhrzeit im Spiel diese Option deaktivieren.

Zum Ausprobieren: `9` für Vormittag, `12` für Mittag, `17.5` für Abend und `0` für Nacht.

### Licht und Schatten im Verlauf

- Sonnenaufgang: 06:00 Spielzeit.
- Sonnenuntergang: 18:00 Spielzeit.
- Der Mond läuft in diesem vereinfachten Modell gegenüber der Sonne.
- `CanvasModulate` steuert das Umgebungslicht; zwei `DirectionalLight2D`-Nodes
  ergänzen warmes Sonnenlicht und kühles Mondlicht.
- Mit sinkendem Lichtstand verlängern sich die Schatten. Mittags sind sie kurz.
- Nahe dem Horizont werden die Schatten ausgeblendet und ihre Länge begrenzt.
- Nachts richtet sich die Projektion nach dem Mond und wird schwächer dargestellt.

Die Länge folgt einer vereinfachten Höhenprojektion:

```text
Länge = Objekthöhe × Längenskalierung × cot(Lichthöhe)
```

Der Controller berechnet dies ohne eine Division durch null am Horizont.
Die aktuelle Mindestlänge beträgt bis zu 12 Pixel, die maximale Länge ist einstellbar.

Controller registrieren sich in `day_night_controllers`, Schatten in
`projected_shadows`. Ein Objekt verwendet den Controller, dessen Parent der nächste
gemeinsame Vorfahr ist. Im Demo sind `DayNightCycle` und `ObjectContainer` Kinder
von `DualGrid`. Auch später hinzugefügte Objekte übernehmen so die aktuelle Spielzeit.

Die Beleuchtung ist ein gestalterisches Tagesmodell mit gegenüberliegendem Mond.
Kalenderdatum, geografischer Standort und Mondphasen werden bisher nicht berechnet.

### Aktueller Schattenaufbau

Die Bodenschatten sind projizierte Sprite-Kopien. Ihre Bewegung folgt der gemeinsamen
Beleuchtungssteuerung. Die eingebauten Schatten der beiden Licht-Nodes bleiben deaktiviert.

Der frühere SDF-Aufbau mit `LightOccluder2D`, einer bildfüllenden Schattenfläche und
`directional_shadows.gdshader` wurde entfernt. Für die aktuellen Baumschatten werden
keine Occluder benötigt.

## Auflösung und Pixelgrafik

| Einstellung | Wert |
|---|---|
| Viewport Width / Height | 1280 × 720 |
| Stretch Mode | `viewport` |
| Stretch Aspect | `keep` über den Godot-Standardwert |
| Stretch Scale Mode | `integer` |
| Default Texture Filter | `Nearest` |
| Tile Size | 32 × 32 |
| Display-Verschiebung | `(16, 16)` |

Bei einer verfügbaren Spielfläche von 2560 × 1440 skaliert das Bild zweifach,
bei 3840 × 2160 dreifach. Die Skalierung springt in ganzen Stufen. Fensterrahmen
und Editorleisten reduzieren die verfügbare Fläche; freie Bereiche erhalten Ränder.

Wenn in der eingebetteten Spielvorschau nur der Rahmen größer wird:

1. Oben rechts im **Game**-Panel das Menü neben der Auflösungsanzeige öffnen.
2. **Keep Aspect Ratio** anstelle von **Fixed Size** wählen.
3. Die Vorschau erneut vergrößern.

Der Zoom der 2D-Editoransicht verändert die Darstellung des laufenden Spiels nicht.

## Formatierung und Prüfungen

Alle Befehle im Projektordner ausführen. Die Werkzeuge gehören zum
[Godot GDScript Toolkit](https://github.com/Scony/godot-gdscript-toolkit).
Eine mögliche Installation ist `pipx install gdtoolkit`.

### gdformat

GDScript-Dateien formatieren:

```bash
gdformat world environment objects
```

Formatierung ausschließlich prüfen:

```bash
gdformat --check world environment objects
```

### gdlint

```bash
gdlint world environment objects
```

Die Projektkonfiguration steht in `.gdlintrc`. `gdformat` und `gdlint` prüfen
GDScript; die `.gdshader`-Dateien werden damit nicht geprüft.

### Szenenstart ohne Fenster

```bash
godot --headless --path . --scene res://world/dual_grid.tscn --quit-after 3
```

Für die visuelle Shader-Prüfung das Projekt zusätzlich mit normalem Rendering
starten und verschiedene Uhrzeiten im Controller testen. Ein Headless-Test ersetzt
diese Sichtprüfung nicht.

## Quellen und Credits

### GitHub-Beispiele

| Quelle | Rolle in diesem Projekt |
|---|---|
| [jess-hammer/dual-grid-tilemap-system-godot](https://github.com/jess-hammer/dual-grid-tilemap-system-godot) | Grundlage für WorldGrid, versetzte Display-Ebenen und die Zuordnung der 16 Eckkombinationen; hier in GDScript umgesetzt |
| [jess-hammer/repeated-texture-on-tilemap-demo-godot](https://github.com/jess-hammer/repeated-texture-on-tilemap-demo-godot) | Grundlage für den Weltkoordinaten-Texturshader und Quelle der verwendeten Beispielgrafiken TilemapDemo.png und GrassTexture2.png |
| [jess-hammer/2d-shadows-demo-godot](https://github.com/jess-hammer/2d-shadows-demo-godot) | Referenz für den zunächst erprobten gerichteten SDF-Schatten; die aktuellen Baumschatten verwenden die im Projekt ergänzte Sprite-Projektion |
| [jess-hammer/tree-and-foliage-wind-shader-godot](https://github.com/jess-hammer/tree-and-foliage-wind-shader-godot) | Grundlage für Noise-gesteuerte UV-Rotation um einen Pivot; hier um gemeinsamen Stamm-Anker, synchrone Schatten, geschützten Stamm und zusätzlichen Zeichenraum ergänzt |
| [jess-hammer/2d-pixel-water-shader-godot](https://github.com/jess-hammer/2d-pixel-water-shader-godot) | Portierte Wasserberechnung, Noise-Vorgaben und Caustic-Texturen; eigene animierte Uferkacheln für unser Dual Grid |
| [Scony/godot-gdscript-toolkit](https://github.com/Scony/godot-gdscript-toolkit) | Werkzeuge gdformat und gdlint |

### Weitere Referenzen

- [Draw fewer tiles, by using a Dual-Grid system!](https://www.youtube.com/watch?v=jEWFSv3ivTg)
- [Weiteres beim Projektstart genanntes Video](https://www.youtube.com/watch?v=buKQjkad2I0&t=83s)
- [Godot: Multiple resolutions](https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html)
- [Godot: Game embedding](https://docs.godotengine.org/en/stable/tutorials/editor/game_embedding.html)
- [Godot: 2D lights and shadows](https://docs.godotengine.org/en/stable/tutorials/2d/2d_lights_and_shadows.html)

### Assets und Lizenzstand

- `TilemapDemo_128.png` und `GrassTexture2_288.png` sind vergrößerte Fassungen der
  Grafiken aus dem oben verlinkten Texturbeispiel.
- Der zugehörige MIT-Lizenztext mit Copyright-Hinweis auf jess-hammer liegt unter
  `terrain/textures/LICENSE-jess-hammer.txt`.
- Der MIT-Lizenztext der Windshader-Referenz mit Copyright 2025 jess-hammer liegt
  unter `objects/wind/LICENSE-foliage-wind.txt`.
- Der MIT-Lizenztext für die portierte Wasserberechnung mit Copyright 2024
  jess-hammer liegt unter
  `water/LICENSE-pixel-water.txt`.
- Baumgrafik, farbige Dirt-/Sand-Atlanten und Platzhalter wurden beim Projektaufbau
  bereitgestellt. Ihre genaue Einzelherkunft und Lizenz sind hier bislang nicht dokumentiert.
- Für den eigenen Projektcode ist aktuell keine separate projektweite Lizenzdatei festgelegt.

Diese Credits dokumentieren die verwendeten Referenzen und den vorhandenen Lizenzstand.
Die Lizenz des Texturbeispiels legt keine pauschale Lizenz für alle Projektdateien fest.
