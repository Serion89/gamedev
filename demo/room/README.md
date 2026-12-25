# The lived-in room

Furniture, plants and dishes are CC0 scans from Poly Haven. Walls, window, curtains, rug, books and lamp shade are made by code. The light is baked with Blender Cycles, on the processor if there is no graphics card; the direct sun and the reflections stay live in Godot.

    pip install bpy opencv-python OpenEXR oidn tbb
    python fetch.py            # scans, about 80 MB
    python sky.py              # sky without its sun
    python rug.py              # rug pattern
    python build.py            # room.blend
    python bake.py 48 2048     # room.glb and the raw light; 14 minutes on two processor cores
    python post.py             # light.exr, denoised
    godot --path view

Run them inside this folder. `python bake.py 4 1024` is a rough bake for a quick look (about one minute). `python bake.py 48 2048 reuse` keeps the big map and bakes only the props again; use it when nothing in the shell or the furniture moved. If `oidn` does not find `libtbb`, add its folder to the library path.
