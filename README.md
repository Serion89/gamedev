<p align="center"><img src="images/logo.svg" alt="gamedev logo" width="140"></p>

<h1 align="center">gamedev</h1>

## What is this?

**gamedev is a skill for [Claude Code](https://claude.com/claude-code) that helps you make your game better.** A skill is a folder of instructions that Claude reads when your request fits. This one teaches it how to work on games: what makes a scene look flat, why a reload feels stiff, where the frame time goes, and what to do about each.

You say what bothers you in plain words, for example "my forest looks cheap", "the reload looks stiff" or "I only get 40 fps". Claude then:

1. runs your game and takes pictures from fixed cameras,
2. names what is wrong,
3. changes one thing at a time,
4. shows you before and after, with frame times and triangle counts,
5. makes it run faster again if the new look costs too much.

| It helps with | Examples |
|---|---|
| Graphics | light, shadows, fog, materials, water, forests, 2D and pixel art |
| Objects and worlds | weapons, hands, props, levels, open worlds, block worlds |
| Animation | reloads, recoil, walking, weight and timing |
| Gameplay | game feel, combat, puzzles, level design, menus |
| Sound | finding free real recordings, timing, mixing |
| Speed | GPU, CPU, memory, loading, graphics settings, upscalers |

It is for games only. It works on a game you already have and can also help to start a new scene. It is written for Unity, Godot, Unreal and own engines, and tested in Godot and Unity.

## What you get

- **Four graphics levels:** low, mid, high, extreme, with budgets for each.
- **Optimization is part of every job:** do we need this many triangles for this resolution, what is drawn but never seen, which frames are not needed.
- **Baked light for rooms that do not change:** bounced light is worked out once instead of in every frame, at every graphics level. For Godot 4 there is a script that prepares and bakes a room without a click, also one that is built by code.
- **Scans before boxes:** for realistic rooms it looks for free scanned models first, and checks the picture against a list of common faults before showing it.
- **Upscalers and settings:** what to offer for DLSS, FSR, XeSS and MetalFX, plus a ready settings script for Godot 4.
- **Real sound only:** finds free recordings and puts them on the right frame, no generated noise. Claude cannot hear, so a person has to judge the result.
- **Works from your reference picture,** and can fetch more that are CC0 or public domain.
- **Asks little:** nothing for a clear job, at most three questions for "build me a world".

## Be realistic about it

- **It does what it can, not the best that is possible.** After an optimization pass your game should run better, but it is not "fully optimized". An AI misses things: problems that show only in long play, on other graphics cards, or in places it did not look at. Profile the game yourself and keep optimizing.
- **It improves graphics, it does not reach the absolute best look.** A good artist will still see things to fix, in the pictures below too.
- **For a specific style, give it a reference picture.** "Make it look better" gives you the AI's guess. A picture gives you your style.
- **It cannot hear or feel.** Sound, controls and fun have to be judged by a person.
- **Check its work.** Look at the pictures, play the part it changed, and keep a backup or use version control.

## Same scene, without and with the skill

Same gun model, same camera, same places for trees and rocks. Picture 1 is the base before the skill. Pictures 2 and 3 are made with the skill from one shared set of files (same trees, gun, glove, animation), once in Godot and once in Unity.

![base](images/hero_base.jpg)
![Godot](images/hero_godot.jpg)
![Unity](images/hero_unity.jpg)

Close-up of the gun, same order:

![gun close-ups](images/hero_gun.jpg)

What the skill changed:

- **Light:** low sun with soft shadows that sharpen where things touch, volumetric fog, sun rays between the trees.
- **Forest and lake:** scanned firs, ferns, grass and rocks with up to four detail levels each, a lake that mirrors the forest.
- **Gun:** gunmetal and worn wood, sharp small marks, forest reflections in the metal. The free source model has a bare barrel; its slide and sights were reshaped by script for all three pictures.
- **Hands:** glove with seams and wrinkles, fingers placed on the gun by a solver, with at most about 2 mm of overlap.
- **Animation:** the magazine drops, the new one is seated, the slide is pulled and snaps back. Springs carry the weight of each hit.

### Reload in both engines

[![reload](images/hero_reload.gif)](images/hero_reload.mp4)

**[Watch it with sound](images/hero_reload.mp4)** (click the picture). All sounds are real recordings, cut and placed on the frame where each part moves. The skill does not allow generated noise as game sound.

### Godot against Unity

Same files, camera, 1600x900, level "high", RTX 4060 Laptop GPU. Median of three runs of 600 frames per engine, while the reload plays.

| | Godot 4.8 | Unity 6000.6 HDRP |
|---|---|---|
| Frame time, median | **13.0 ms** (77 fps) | 18.2 ms (55 fps) |
| Frame time, slowest 1 % | 14.6 ms | 19.8 ms |
| Triangles, with shadows and mirror | 7.0 M | 8.2 M |
| Draw calls | 2966 | 1095 |
| Before the optimization pass | not recorded | 39 ms |

This compares two builds of one scene, not the engines in general. Fog, water, bounced light and tone curve are each engine's own, so the pictures and the work per frame differ. Unity reached 18 ms from 39 ms by a smaller sun shadow map and medium fog quality, without a visible loss.

| Unity, one effect off | Saved from 38.9 ms |
|---|---|
| sun shadows | 24.6 ms |
| lake mirror | 11.8 ms |
| volumetric fog | 8.6 ms |
| bounced light | 2.5 ms |
| contact shadows, ambient occlusion, reflections | under 0.2 ms each |

## More before and after

These are demo scenes built for this repository, not a shipped game. "Before" is a deliberately basic first pass; "after" keeps layout and camera.

![forest](images/forest.jpg)
![lake](images/lake.jpg)
![interior](images/interior.jpg)

The interior above is lit **live** and its furniture is built from boxes (5.6 ms). Nothing in it changes, so the skill now goes another way: scanned CC0 furniture and **baked** light. The same layout, drawn in real time in Godot 4.8:

![lived-in room, baked](images/room.jpg)

450 thousand triangles in the room. The light took 14 minutes to bake with Blender Cycles on two processor cores. Only the direct sun and the reflections are worked out while it runs. **There is no frame time yet:** it was drawn on a machine without a graphics card, so it cannot be compared with the 5.6 ms. How to build it: [demo/room](demo/room).

For Godot's own lightmaps there is a bake script, tested on a small room:

![small test room, live lamp and baked](images/baked_room.png)

![pistol](images/gun.jpg)

### 2D pixel art

![2D](images/pixel.png)

## Graphics levels

![forest levels](images/forest_levels.jpg)
![lake levels](images/lake_levels.jpg)
![interior levels](images/interior_levels.jpg)
![pistol levels](images/gun_levels.jpg)

## The optimization pass

Same level, same camera, after the steps in `references/optimization.md`: split large batches so they can be culled, LOD for far trees, no shadows from grass, distance limits.

| Scene, high | Triangles | Frame time |
|---|---|---|
| forest | 12.0 M to 3.3 M | 10.1 to 7.5 ms |
| lake | 24.5 M to 8.1 M | 17.0 to 11.8 ms |

![forest optimized](images/forest_optimized.jpg)
![lake optimized](images/lake_optimized.jpg)

Far trees are slightly thinner when compared closely.

## Upscaling

![upscalers](images/upscalers.jpg)

Lake at extreme, enlarged. The gain is small here because this scene is limited by geometry and shadows, not by pixels. That is why the skill puts upscaling last. Godot has no DLSS or XeSS, so they are described in the skill but not shown.

## Install

Copy `skills/gamedev` to `~/.claude/skills/`. Then say what you want: "make my forest look better", "high graphics but 60 fps", "build me an FPS level".

## Tested on

| Engine | State |
|---|---|
| Godot 4.8 | all demos, capture script, settings script; bake script on a small test room only |
| Unity 6000.6, HDRP 17.6 | the lake and pistol scene above, frame time test |
| Unity 6000.6, built-in pipeline | capture script |
| Unreal | not tested. Nanite, Lumen and path tracing may allow better results than shown here |

Frame times are at 1600x900 on an RTX 4060 Laptop GPU, single runs except for the lake and pistol scene. Extreme does not hold 60 fps on that card in the forest, lake and interior.

## Run the demos

    python demo/fetch.py
    godot --path demo -- --scene=forest --variant=after --quality=extreme --optimise=1

The first line downloads the textures and skies (about 70 MB, CC0) once into `demo/cc0`; they are not in this repository. It needs only Python 3.

The interior with baked light. The bake needs a desktop with a graphics card:

    godot --path demo -- --scene=interior --save=res://interior.scn
    godot --path demo --editor -- --bake=res://interior.scn
    godot --path demo -- --scene=interior --load=res://interior.scn

Scenes: `forest`, `lake`, `interior`, `gun`, `reload`, `pixel`. All options are at the top of `demo/main.gd`. `reload` plays only while recording with `--frames=DIR`.

The lake and pistol scene is built from source files that are not in this repository (about 250 MB, all CC0). Python 3 with numpy, scipy, Pillow and opencv-python:

    cd bench/source
    python fetch.py raw
    python world.py raw pack
    python light.py raw pack -68 11
    python reload.py raw pack grips.json
    python for_unity.py pack

    godot --path ../godot --resolution 1600x900 -- --pack=FULL/PATH/pack --out=FULL/PATH/out --bench
    Unity.exe -batchmode -projectPath ../unity -executeMethod Build.Run -pack FULL/PATH/pack
    ../unity/Player/Hero.exe -screen-width 1600 -screen-height 900 -screen-fullscreen 0 -out FULL/PATH/out -bench 1

`sound.py` makes the video with sound. It needs `pip install av soundfile pyloudnorm` and the pictures of both engines, taken with `--frames=0:180:2` and `-frames 0:180:2`.

`--base --level=base` makes picture 1. `grip.py` solves the finger angles in `grips.json` again if you change the gun or the hand.

## Licence

The skill, scripts and demo code: [MIT](LICENSE). Assets keep the licences listed under Credits (CC0 or public domain).

## Credits

Lake and pistol scene, from Poly Haven, CC0: `service_pistol` (reshaped), `fir_sapling_medium`, `fir_sapling`, `fern_02`, `grass_medium_01`, `rock_moss_set_01`, `rock_moss_set_02`, `boulder_01`, `dead_tree_trunk`, `tree_stump_01`, `root_cluster_01`, `forrest_ground_01`, `brown_mud_leaves_01`, `coast_sand_rocks_02`, `table_mountain_1_puresky`. The hand starts from the [MakeHuman](https://github.com/makehumancommunity/makehuman) base mesh and rig, CC0. Sounds, all CC0: [handgun reload](https://opengameart.org/content/handgun-reload-sound-effect) and [Vistula river waves](https://opengameart.org/content/sea-and-river-wave-sounds) from OpenGameArt, [Waidachswald in the evening](https://commons.wikimedia.org/wiki/File:Waidachswald_Oberschefflenz_Abend_20250616_2005.ogg) by Evillan from Wikimedia Commons. The glove, sleeve, trees with distance levels and all animation are made by the scripts in `bench/source`.

Textures and skies that `demo/fetch.py` downloads are from [Poly Haven](https://polyhaven.com), licence [CC0](https://polyhaven.com/license): `forrest_ground_01`, `bark_brown_02`, `mossy_rock`, `wood_floor_deck`, `painted_plaster_wall`, `wood_table_001`, `fabric_pattern_07`, `metal_plate`, `brown_leather`, `red_brick_03`, `kloofendal_48d_partly_cloudy_puresky`, `studio_small_08`. Models, leaves, pixel art and animation are generated by the demo code. The pistol is an own design without maker's marks.

The lived-in room uses scans from Poly Haven, CC0, by way of the [zuujis-cc0](https://github.com/zuujis-cc0) copy on GitHub: `wooden_table_02`, `painted_wooden_chair_02`, `wooden_bookshelf_worn`, `WoodenTable_03`, `wooden_stool_01`, `ArmChair_01`, `ceramic_vase_02`, `ceramic_vase_04`, `brass_vase_03`, `antique_ceramic_vase_01`, `fancy_picture_frame_01`, `fancy_picture_frame_02`, `hanging_picture_frame_03`, `standing_picture_frame_02`, `throw_pillows_01`, `tea_set_01`, `wooden_bowl_02`, `food_apple_01`, `lemon`, `book_encyclopedia_set_01`, `binder_notebook`, `wicker_basket_01`, `potted_plant_02`, `wood_floor_worn`, `wood_table_001`, `painted_plaster_wall`, `rough_linen`, `ballawley_park`.

Pictures in `reference/` are listed with licence and source in `reference/SOURCES.md`.

Skill by Sahil Bhatt (Serion89).
