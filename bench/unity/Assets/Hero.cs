// Spawns the forest, plays the baked reload, takes pictures and measures frame time.
//   Hero.exe -screen-width 1600 -screen-height 900 -screen-fullscreen 0 -out C:/path [-frames 0:181:15] [-bench 1] [-off gi,ssr,ao,contact,mirror,fog,shadow]
using System;
using System.Collections;
using System.Globalization;
using System.IO;
using System.Linq;
using Unity.Profiling;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

public class Hero : MonoBehaviour
{
    public TextAsset world, reload;
    public GameObject[] prefabs;
    public Transform[] parts, rightBones, leftBones;
    public Transform cam;
    public ReflectionProbe probe;
    Reload data; Quaternion baseRot;

    static string Arg(string key, string other = null) { var a = Environment.GetCommandLineArgs(); var i = Array.IndexOf(a, key); return i >= 0 && i + 1 < a.Length ? a[i + 1] : other; }

    void Awake()
    {
        QualitySettings.vSyncCount = 0; Application.targetFrameRate = -1; Application.runInBackground = true; QualitySettings.lodBias = 1;
        data = JsonUtility.FromJson<Reload>(reload.text); baseRot = cam.localRotation;
        var root = new GameObject("forest").transform;
        foreach (var row in JsonUtility.FromJson<World>(world.text).places)
        {
            var prefab = prefabs.First(p => p.name == row.name); var d = row.data;
            for (var i = 0; i < d.Length; i += 8)
            {
                var go = Instantiate(prefab, Pack.Pos(d, i), Pack.Rot(d, i + 3), root); go.transform.localScale = Vector3.one * d[i + 7];
            }
        }
    }

    public void Pose(float t)
    {
        var f = Mathf.Clamp(Mathf.RoundToInt(t * data.fps), 0, data.frames - 1);
        for (var i = 0; i < parts.Length; i++)
        {
            var r = data.tracks[i]; parts[i].localPosition = Pack.Pos(r.data, f * 7); parts[i].localRotation = Pack.Rot(r.data, f * 7 + 3);
            if (parts[i].gameObject.activeSelf != (r.show[f] == 1)) parts[i].gameObject.SetActive(r.show[f] == 1);
        }
        foreach (var h in data.hands)
        {
            var b = h.name == "right" ? rightBones : leftBones;
            for (var i = 0; i < b.Length; i++) { var o = (f * b.Length + i) * 7; b[i].localPosition = Pack.Pos(h.data, o); b[i].localRotation = Pack.Rot(h.data, o + 3); }
        }
        cam.localRotation = baseRot * Quaternion.Euler(-data.camera[f * 3], -data.camera[f * 3 + 1], data.camera[f * 3 + 2]);
    }

    // switches one effect off, to see what it costs
    void Off(string x)
    {
        var p = FindAnyObjectByType<Volume>().profile;
        if (x == "gi" && p.TryGet<GlobalIllumination>(out var g)) g.enable.Override(false);
        if (x == "ssr" && p.TryGet<ScreenSpaceReflection>(out var r)) r.enabled.Override(false);
        if (x == "ao" && p.TryGet<ScreenSpaceAmbientOcclusion>(out var a)) a.intensity.Override(0);
        if (x == "contact" && p.TryGet<ContactShadows>(out var c)) c.enable.Override(false);
        if (x == "fog" && p.TryGet<Fog>(out var f)) f.enableVolumetricFog.Override(false);
        if (x == "mirror") FindAnyObjectByType<PlanarReflectionProbe>().enabled = false;
        if (x == "shadow") FindAnyObjectByType<Light>().shadows = LightShadows.None;
    }

    IEnumerator Start()
    {
        var dir = Arg("-out"); if (dir == null) yield break;
        foreach (var x in Arg("-off", "").Split(',')) Off(x);
        Directory.CreateDirectory(dir); Pose(float.Parse(Arg("-time", "0"), CultureInfo.InvariantCulture));
        for (var i = 0; i < 40; i++) yield return null;
        if (probe != null) probe.GetComponent<HDAdditionalReflectionData>().RequestRenderNextUpdate();
        for (var i = 0; i < 160; i++) yield return null;
        var frames = Arg("-frames");
        if (frames != null)
        {
            var r = frames.Split(':').Select(int.Parse).ToArray();
            for (var f = r[0]; f < r[1]; f += r[2])
            {
                Pose(f / 60f); for (var i = 0; i < 14; i++) yield return null;
                ScreenCapture.CaptureScreenshot($"{dir}/u{f:000}.png"); yield return null; yield return null;
            }
        }
        else { ScreenCapture.CaptureScreenshot($"{dir}/unity_{Arg("-off", Arg("-level", "high"))}.png"); for (var i = 0; i < 10; i++) yield return null; }
        if (Arg("-bench") != null)
        {
            var tris = ProfilerRecorder.StartNew(ProfilerCategory.Render, "Triangles Count"); var calls = ProfilerRecorder.StartNew(ProfilerCategory.Render, "Draw Calls Count");
            var ms = new float[600];
            for (var i = 0; i < 600; i++) { Pose(i / 60f % 2.8f); yield return null; ms[i] = Time.unscaledDeltaTime * 1000; }
            Array.Sort(ms);
            File.AppendAllText($"{dir}/bench.txt", string.Format(CultureInfo.InvariantCulture, "BENCH unity,{0} -{6},{1:F3},{2:F3},{3},{4},{5}\n", Arg("-level", "high"), ms[300], ms[594], tris.LastValue, calls.LastValue,
                UnityEngine.Profiling.Profiler.GetAllocatedMemoryForGraphicsDriver() / 1048576, Arg("-off", "")));
        }
        Application.Quit();
    }
}
