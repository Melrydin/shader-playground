# ShaderPlayground

A Godot playground for a 2D pixel-art world: dual-grid terrain with seamless
textures, water with an irregular shoreline, trees with wind and projected
shadows, and a shared day/night cycle. Based on examples by **jess-hammer**
(see [Credits](#credits)).

## Terrain

Paint on `GridContainer/WorldGrid` in the main scene. The atlas tile selects the
terrain: `(0,0)` grass, `(1,0)` sand, `(2,0)` dirt, `(0,1)` water. On start,
`dual_grid.gd` hides the WorldGrid and generates the display layers.

**Dual grid:** display layers are offset by half a tile `(16, 16)`. Each display
cell reads its four corner world cells (bits 1, 2, 4, 8) and picks one of 16 tiles
via `MASK_TO_ATLAS`. Layers stack: dirt is filled by dirt/sand/grass, sand by
sand/grass. Water cells use the terrain of their nearest bank underneath, so a
lake in dirt gets no sand beach.

`terrain_texture.gdshader` replaces the red areas of the mask atlases with a
texture sampled in world space, so the pattern runs across tile borders.

Select a terrain layer's **Material** in the Inspector to preview its repeating
texture. Use **Texture Scale** for manual scaling, or enable
**Automatic Texture Scale** and set **Pixels per World Unit**. The shader reads
the texture dimensions automatically. A 128 × 128 texture at 2 pixels per
world unit repeats every 64 world units in both directions.

The Material Inspector also previews water and riverbed at a sample shoreline.
The **Material Previews** editor plugin shows wet banks on grass and uses the
project's tree sprite for foliage wind and projected shadows.

## Water and shoreline

The shoreline is not taken from tile masks. `water/shore_field.gd` builds a small
signed-distance texture (2 × 2 texels per world cell) and publishes it as shader
globals. The shaders interpolate it per pixel and offset it with procedural
noise. The coast therefore follows the painted cells with rounded corners and
small bumps, without seams or repetition.

From land to water the shore reads: darkened wet ground, a sandy rim (grass
only), a pale line where the water starts, a light shallow band, then deep water.

- `pixel_water` – sandy rim (`Rim Color`; `Rim Width Dirt/Sand/Grass` per
  neighbouring ground, by default only on grass; its alpha keeps it subtle),
  `Edge Dither` for ragged, interlocking band edges, edge line
  (`Edge Line Color`, `Edge Line Width`), surface colour, caustics, foam and a
  gentle wave that washes over the rim. `See Through` clears the deep water
  towards the middle so fish show through; surface light stays.
- `riverbed` – pebble bed visible through shallow water.
- `shore_bank` – multiplies the ground (`blend_mul`) to darken it like wet soil.

Tune the coast under **Project Settings → Shader Globals**: `shore_roughness`
(how far it bulges, in pixels) and `shore_noise_scale` (bay size). Keep
`Shore Depth Width` equal in the water and riverbed materials.

## Objects, wind and shadows

Create new objects as inherited scenes of `objects/world_object.tscn`, place them
under `ObjectContainer` and set **Foot Pixel** on `ProjectedShadow` to the pixel
where the object touches the ground.

- **ProjectedShadow** draws a skewed copy of the sprite, anchored at the foot pixel.
- **WindController** sets strength, direction and speed for all trees; the motion
  itself runs in `foliage_wind.gdshader`, and the shadow uses the same deformation.
- **DayNightCycle** drives sun, moon and ambient light. Shadow direction, length
  (`height × cot(light elevation)`) and strength follow the light.

Both controllers publish their values as global shader parameters
(`global_wind_*`, `global_shadow_*` in Project Settings → Shader Globals), and the
shaders skew and bend every sprite themselves. Only one WindController and one
DayNightCycle can be active at a time. `ProjectedShadow` only hands the shaders
the values that are fixed per object (foot pixel, height, width). Objects with
the same values share one material copy, so they batch. Per-object settings
override the controllers when `Follow Day Night Cycle` / `Follow Wind Controller`
are off.

### Water reflections

Every world object has a **WaterReflection** node: a mirror image of the sprite,
flipped at the shadow's **Foot Pixel**, with the same wind sway. The shader
(`objects/reflection/water_reflection.gdshader`) draws it only where the shore
field says water (`Shore Inset` pixels from the coast) and fades it out in a few
dithered steps over `Reflection Length` pixels below the foot. Waves shift whole
rows sideways by whole pixels (`Wave Shift`, `Wave Shift Far`, `Wave Rows`,
`Wave Length`, `Wave Speed`), so the image moves without blurring.

Only objects above water reflect into it, as in a top-down view. On start, each
reflection checks for water below it and hides itself otherwise, so trees far
from water cost nothing. Turn off **Hide Without Water** for objects that move.

### Water life: rings, rain, fish and leaves

`world/water_life.tscn` holds everything that lives on the water. The main scene
instances it as `WaterLife`, after `GridContainer`, so the fish draw between
riverbed and water.

- **WaterRipples** draws the splash rings of fish and leaves, one small quad
  per ring; `water_ripples.gdshader`
  draws the ring line in it and keeps it on water only. Rings are squashed
  ellipses one pixel wide that bend a little (`Ring Wobble`), break up as they
  spread (`Ring Gaps`) and fade in three steps. Call
  `WaterRipples.spawn_at(get_tree(), position, size)` for a splash (outer ring,
  then a smaller inner one), or `spawn()` for a single ring of any radius.
- **Rain** draws falling drops over the visible area entirely on the GPU: each
  drop is one MultiMesh instance whose size, fall, landing spot and timing
  `environment/rain_drop.gdshaderinc` works out from the instance, a world cell
  and the time (`rain_drops.gdshader`); a second MultiMesh with the same
  instances draws the ring or splash where each drop lands
  (`rain_impacts.gdshader`). The node only sends the view, the drop count and the
  look, so the drop count costs no CPU time. Drops belong to world cells and do
  not move when the camera pans. Every drop has its own size, mostly small: it sets length, speed and brightness, the splash on land
  (one pixel or a pair flying apart) and the ring on water (`Ring Radius`,
  `Ring Seconds`). Slow gusts thin the rain out now and then (`Gust Strength`,
  `Gust Speed`), and drops arrive at random moments, so nothing falls in step.
  `Intensity` and `Raining` fade over `Fade Seconds` and go out as
  `global_rain_intensity`, which makes reflections shift further
  (`Rain Wave Shift`).
- **WeatherCycle** (child of Rain, `environment/weather_cycle.gd`) alternates
  dry spells (`Dry Seconds`) and showers (`Shower Seconds`). Each shower starts
  at `Drizzle Intensity`, swells to a random `Peak Intensity`, holds it for
  `Peak Share` of its length and dies away. It emits `shower_started(peak)` and
  `shower_ended`. Turn off `Cycle Enabled` to drive Rain yourself through
  `raining` and `intensity`; Rain fades every change over `Fade Seconds`.
- **RainPreset** (`environment/rain_preset.gd`) describes a kind of rain:
  drop count, peak and shower length, gusts, fall speed, drop length and width,
  colour and rings. `environment/rain_presets/` holds `drizzle`, `shower` and
  `heavy_rain`. Set one as Rain's `Preset`, or list several in WeatherCycle's
  `Presets`: each shower then picks one at random and takes its peak and length
  from it. Drops are drawn as pixel buns, the shape real falling drops have:
  domed and lit on top, flat underneath. `Drop Width` 1–2 gives dots, 3–5 buns;
  a faint streak above (`Drop Length`, `Trail Opacity`) shows the fall.
  `environment/raindrop_atlas.gd` bakes every shape into one texture, so each
  drop is one batched draw command (heavy rain: about 0.4 ms render CPU).
  About 90 % of `Maximum Drops` are in the air at full intensity.
- **FishSchool** puts `Fish Count` fish (`water/fish/fish.gd`) on random water
  spots. They swim under the water layer and keep half their sprite size
  plus `Shore Margin` pixels off the shore in eight directions; they only spawn
  where there is that much room. Now and then they touch the surface (one small ring)
  or jump out (`Jump Chance`): a lit fish above the water with a ring on
  take-off and landing. Each fish picks a row of `Fish Sheet`
  (`Frame Size` cells, facing right): the first cell swims under water, the
  whole row plays over a jump. Rows with an empty first cell are skipped, and an
  empty sheet draws the silhouette. `water/fish/koi_jump_sheet.png` holds three
  koi (kohaku, sanke, ogon) with a 5-frame jump each, animated with PixelLab from
  `water/fish/drafts/koi_sheet.png` and kept to each koi's four colours.
- **FallingLeaves** (`objects/leaves/falling_leaves.gd`) lets `Leaves per Second`
  two-pixel leaves come loose from the crowns of visible trees. They flutter
  down, drift with the WindController and land up to `Landing Spread` pixels
  around the foot. On water they make a small ring and drift for
  `Water Fade Seconds`, on land they fade over `Ground Fade Seconds`. Trees are
  picked with a few random tries, so the cost does not grow with the tree count.

**ObjectContainer** (`objects/y_sort_strips.gd`) is a Y-sorted container in the
editor. At runtime it moves its objects into horizontal strips (`Strip Height`,
default one tile row), each Y-sorted on its own and ordered top to bottom. The
draw order stays the same, but sorting is much cheaper. Add moving objects with
`add_object(node, true)` so they change strips as they move, or call
`update_object(node)` after moving them.

Once the world is built, ObjectContainer draws the sprites of the objects already
placed as MultiMesh batches (`objects/static_batcher.gd`): one per strip for the
objects, one for all shadows and one for all reflections. The renderer's CPU
cost grows with the number of canvas items, so ten thousand trees with shadows
and reflections are now a few hundred items. The objects stay nodes (only their
sprites are hidden), and the shaders see the same `MODEL_MATRIX`, `VERTEX` and
`UV` as before. Moving objects are never batched; one in the same strip as
batched objects draws above or below all of them together. Turn off
`Batch Static Objects` to draw every object as its own node.

## Performance

Target: stable 120 FPS (99th percentile frame time ≤ 8.33 ms) on the whole map
with heavy rain, fish and reflections. Measured with `benchmark/benchmark.tscn`
(below): 1280 × 720, VSync off, RTX 5070, 100 × 100 cells with 17 % water,
10 000 trees, heavy rain at full strength, 6 fish, falling leaves, and a whole
day/night cycle per view (dawn to dawn in the 20 s of measuring). Median of 3
runs of 20 s per view:

| View | Avg FPS | p99 frame time | p99 FPS | Render CPU | GPU |
|---|---:|---:|---:|---:|---:|
| 1:1 | 570 | 2.17 ms | 461 | 1.6 ms | 0.6 ms |
| Zoom 0.5 | 357 | 3.22 ms | 310 | 2.6 ms | 0.6 ms |
| Whole map (zoom 0.225) | 246 | 4.56 ms | 219 | 3.9 ms | 0.5 ms |

Before this pass the whole map reached 75 FPS (p99 15.3 ms). What it took:

- Trees, shadows and reflections as MultiMesh batches (see ObjectContainer):
  render CPU 8.9 → 4.8 ms, p99 15.3 → 10.4 ms.
- Rain on the GPU: p99 10.4 → 6.6 ms. The CPU-side drops cost about 4 ms.
- Land tiles under a full tile above are skipped (`DualGrid`): 37.7k → 21.2k
  canvas objects, average 217 → 236 FPS.

Nothing runs per object or per drop each frame: light, wind, water and rain
animate on the GPU. Terrain is built once in `_ready()`.

### Benchmark

`benchmark/benchmark.tscn` generates a map, plants trees, sets the rain and
measures each camera zoom with VSync off. It prints average FPS, the 99th
percentile frame time and the FPS that frame time allows, and saves the table to
`user://benchmark_results.txt`. Set the values in the Inspector or on the
command line:

```
godot --path . res://benchmark/benchmark.tscn -- trees=10000 map_width=100 map_height=100 water=0.17 rain=heavy_rain intensity=1 zooms=1,0.5,0.225 warmup=2 measure=10 seed=1 day_night=1 day_seconds=0 start_hour=6
```

`rain` takes a preset name from `environment/rain_presets/` or `none`. The
day/night cycle restarts at `start_hour` for every view; `day_seconds=0` makes
one game day as long as the measuring time, so each view covers dawn, noon,
dusk and night. `day_night=0` keeps the time at `start_hour`.

Besides the rain, `fish=`, `reflections=0` and `leaves=0` switch features to
see what each costs. The table adds render CPU and GPU time, draw calls and
canvas objects per frame; see Performance above for the results. The run
aborts without a table when the main scene lacks Rain, WeatherCycle or
FishSchool (WaterLife missing), or when rain is asked for but no drops are drawn.

## Credits

The four examples below are MIT-licensed. Their copyright notices and license
text are in [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt). Include this file
alongside the exported game in each release download.

- [jess-hammer/dual-grid-tilemap-system-godot](https://github.com/jess-hammer/dual-grid-tilemap-system-godot) – dual-grid layout
- [jess-hammer/repeated-texture-on-tilemap-demo-godot](https://github.com/jess-hammer/repeated-texture-on-tilemap-demo-godot) – world-space terrain texture
- [jess-hammer/tree-and-foliage-wind-shader-godot](https://github.com/jess-hammer/tree-and-foliage-wind-shader-godot) – foliage wind
- [jess-hammer/2d-pixel-water-shader-godot](https://github.com/jess-hammer/2d-pixel-water-shader-godot) – water shader
