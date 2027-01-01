# Tracers, gun smoke, lamps in the fog and rays of the sun

Date: 2027-01-01.

## What changes

- **Tracers.** All shooters have the same tracer: a short, bright piece of light that flies, with a glow round it. Before, a survivor drew a line over the whole way of the bullet. The one of the heavy gun of the BTR is thicker.
- **Smoke of a shot.** The flash lights the gas that leaves the barrel. A strong gun near the ground throws up dust.
- **Burning fuel.** Embers rise high above the fire and go with the wind.
- **Street lamps.** In fog and in rain a cone of light hangs under each street lamp.
- **Rays of the sun** are wider and have the colour of the sun: red when it is low, stronger in wet air. They are still an option of the graphics.

## How

- `tracer` in `game/fx/fx.gd` draws them for the guns, the vehicles and the survivors. The three old ways to draw a line are gone.
- The cone is in the shader of the glow of the lamps (`game/lamps/halo.gdshader`): no new program.

