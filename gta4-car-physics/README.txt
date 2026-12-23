GTA 4 Car Physics 1.0
for GTA 6 with VISE
by vozercozer and Claude

Makes the car you drive handle more like GTA 4: the body leans in corners, the
nose dips under braking, and the car rocks once or twice before it settles.
Cars also run a little wider in corners and take longer to stop.

Only the car you are driving is affected. Traffic, bikes, boats and aircraft
are left alone. No game files are changed.


REQUIREMENTS

VISE with Luau scripts enabled. Made and tested with VISE 0.9.8 on game
version 1.0.2.1 in VODKA.


INSTALL

1. Close the game.
2. Copy the plugins, scripts and gta4-car-physics folders into your VODKA
   folder, the one that contains vise.ini. Merge when Windows asks.
3. Start the game.

To uninstall, delete these:
   plugins\Gta4CarPhysics.asi
   scripts\gta4-car-physics.luau
   gta4-car-physics\


USE

Pause menu > VISE Plugins > GTA 4 Car Physics. Select it to switch it on or
off. The change takes effect when you close the pause menu, and it is
remembered. It is on the first time you start the game.


SETTINGS

Open scripts\gta4-car-physics.luau in Notepad. The numbers are at the top:

   lean         how far the body leans in corners
   dive         how far the nose dips when braking
   wobble       how long the body keeps rocking
   slide        how wide the car runs in corners
   longBrakes   how much longer it takes to stop

1.0 is the GTA 4 value, 0.5 is half, 2.0 is double. Save the file and the
change is used straight away, no restart needed.


HOW IT WORKS

Spring strength, damping, grip, brakes and weight height come from GTA 4's
handling.dat. About 50 vehicles that are in both games, or have a close GTA 4
relative, use that vehicle's values. The rest use the typical values for their
type: sports, sedan, muscle, classic, SUV, van or truck.

The mod works out how far a GTA 4 car would lean at that moment, compares it
with how far yours is leaning on the road, and pushes the body to match. It
does not replace GTA 6's physics, so it is close to GTA 4 rather than a copy.


KNOWN ISSUES

- SUVs and other soft vehicles lean less than in GTA 4 in the hardest corners.
  GTA 6's own springs hold them back.
- An inner wheel can lift for a moment in hard corners.
- Tuned mostly on one SUV. Some cars may feel slightly too soft or too stiff.


SOURCE

The script is plain text. The source of the small plugin that adds the menu
entry is in gta4-car-physics\src.
