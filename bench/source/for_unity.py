"""Rewrites the pack's json files in a flat form that Unity's JsonUtility can read.   python for_unity.py <pack folder>"""
import json, sys
P = sys.argv[1]; load = lambda n: json.load(open(f"{P}/{n}.json")); flat = lambda rows: [x for r in rows for x in r]
W, R, L = load("world"), load("reload"), load("light")
mesh = lambda d: [dict(name=n, lods=[dict(subs=s) for s in m["lods"]], ends=[min(e, 1e6) for e in m["ends"]]) for n, m in d.items()]
mats = lambda d: [dict(name=n, leaf=m.get("leaf", 0), **{k: m[k] for k in ("color", "alpha")}) for n, m in d.items()]
json.dump(dict(meshes=mesh(W["meshes"]), materials=mats(W["materials"]), places=[dict(name=n, data=flat(v)) for n, v in W["places"].items()], ground=W["ground_at_camera"]), open(P + "/world_unity.json", "w"))
json.dump(dict(fps=R["fps"], frames=R["frames"], bones=R["bones"], meshes=mesh(R["meshes"]), materials=mats(R["materials"]), skins=[dict(name=n, **s) for n, s in R["skins"].items()],
               tracks=[dict(name=n, data=flat(v), show=R["show"][n]) for n, v in R["tracks"].items()], hands=[dict(name=n, data=flat(flat(v))) for n, v in R["hands"].items()], camera=flat(R["camera"])), open(P + "/reload_unity.json", "w"))
json.dump(dict(to_sun=L["to_sun"], sky_yaw=L["unity_sky_yaw"], blockers=[dict(at=flat(q)) for q in L["blockers"]], shafts=[dict(at=flat(q["at"]), power=q["power"]) for q in L["shafts"]]), open(P + "/light_unity.json", "w"))
