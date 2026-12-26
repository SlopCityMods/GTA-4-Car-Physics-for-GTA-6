# GTA 4 Car Physics 1.1

For GTA 6 with VISE, tested on vodka/vodka-rdna.

(Claude was used to make this)

Makes the car you drive handle more like GTA 4: the body leans in corners, the nose dips under braking, and the car rocks once or twice before it settles. Cars also run a little wider in corners and take longer to stop.

Only the car you are driving is affected. Traffic, bikes, boats and aircraft are left alone. No game files are changed.

## Requirements

VISE with Luau scripts enabled. Made and tested with VISE 0.9.8 on game version 1.0.2.1 in VODKA/RDNA.

## Install

1. Close the game.
2. Copy the `plugins`, `scripts` and `gta4-car-physics` folders into your VODKA folder, the one that contains `vise.ini`. Merge when Windows asks.
3. Start the game.

To uninstall, delete `plugins\Gta4CarPhysics.asi`, `scripts\gta4-car-physics.luau` and the `gta4-car-physics` folder.

## Use

Go to **Pause menu > VISE Plugins > GTA 4 Car Physics** and select it to switch it on or off. The change takes effect when you close the pause menu, and it is remembered. It is on the first time you start the game.

## Settings

Open `scripts\gta4-car-physics.luau` in Notepad. The numbers are at the top:

| Setting | What it changes |
| --- | --- |
| `lean` | how far the body leans in corners |
| `dive` | how far the nose dips when braking |
| `wobble` | how long the body keeps rocking |
| `slide` | how wide the car runs in corners |
| `longBrakes` | how much longer it takes to stop |

1.0 is the GTA 4 value, 0.5 is half, 2.0 is double. Save the file and the change is used straight away, no restart needed.

## How it works

Spring strength, damping, grip, brakes and weight height come from GTA 4's `handling.dat`. About 50 vehicles that are in both games, or have a close GTA 4 relative, use that vehicle's values. The rest use the typical values for their type: sports, sedan, muscle, classic, SUV, van or truck.

The mod works out how far a GTA 4 car would lean at that moment, compares it with how far yours is leaning on the road, and pushes the body to match. A heavy van feels much less of the same push than a sports car, so the push is worked out from the weight and size of whatever car you get into. It does not replace GTA 6's physics, so it is close to GTA 4 rather than a copy.

## Known issues

- SUVs and other soft vehicles lean less than in GTA 4 in the hardest corners. GTA 6's own springs hold them back.
- An inner wheel can lift for a moment in hard corners.
- The push is estimated from weight and size, based on 26 measured cars. Unusual vehicles may feel too soft or too stiff.

## Changes

**1.1**

- The push now depends on the weight and size of the car, instead of being the same for all of them. The difference is small in most cars and clearest in vans.

**1.0**

- First release.

## Source

The script is plain text. The source of the small plugin that adds the menu entry is in `gta4-car-physics\src`.
