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
  gentle wave that washes over the rim.
- `riverbed` – pebble bed visible through shallow water.
- `shore_bank` – multiplies the ground (`blend_mul`) to darken it like wet soil.

Tune the coast under **Project Settings → Shader Globals**: `shore_roughness`
(how far it bulges, in pixels) and `shore_noise_scale` (bay size). Keep
`Shore Depth Width` equal in the water and riverbed materials.

## Objects, wind and shadows

Create new objects as inherited scenes of `objects/world_object.tscn`, place them
under `ObjectContainer` (Y-sorted) and set **Foot Pixel** on `ProjectedShadow` to
the pixel where the object touches the ground.

- **ProjectedShadow** draws a skewed copy of the sprite, anchored at the foot pixel.
- **WindController** sets strength, direction and speed for all trees; the motion
  itself runs in `foliage_wind.gdshader`, and the shadow uses the same deformation.
- **DayNightCycle** drives sun, moon and ambient light. Shadow direction, length
  (`height × cot(light elevation)`) and strength follow the light.

Shadows find their controllers once and listen to the `shadows_changed` and
`wind_changed` signals. Per-object settings override the controllers when
`Follow Day Night Cycle` / `Follow Wind Controller` are off.

## Performance

Target: stable 120 FPS. Measured at 1280 × 720, VSync off (Radeon 780M):

| Scene | FPS |
|---|---:|
| Demo scene (7 trees) | ~900 |
| + 200 trees | ~406 |
| + 1000 trees | ~132 |

Nothing searches the scene tree per frame. Shadows are re-projected only after a
visible change (`Shadow Update Step`, default 0.2°). Wind and water animate on
the GPU, and terrain is built once in `_ready()`.

## Credits

- [jess-hammer/dual-grid-tilemap-system-godot](https://github.com/jess-hammer/dual-grid-tilemap-system-godot) – dual-grid layout
- [jess-hammer/repeated-texture-on-tilemap-demo-godot](https://github.com/jess-hammer/repeated-texture-on-tilemap-demo-godot) – world-space terrain texture
- [jess-hammer/tree-and-foliage-wind-shader-godot](https://github.com/jess-hammer/tree-and-foliage-wind-shader-godot) – foliage wind (MIT, `objects/wind/LICENSE-foliage-wind.txt`)
- [jess-hammer/2d-pixel-water-shader-godot](https://github.com/jess-hammer/2d-pixel-water-shader-godot) – water shader (MIT, `water/LICENSE-pixel-water.txt`)
