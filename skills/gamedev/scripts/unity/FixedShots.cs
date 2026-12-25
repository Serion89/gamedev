// Fixed-camera screenshots and frame times from the real build.
// Copy into Assets/ (not an Editor folder). Does nothing without -shots.
//
//   Game.exe -screen-width 1920 -screen-height 1080 -screen-fullscreen 0 ^
//            -shots C:\path\shots.json -shotsOut C:\path\shots\before
//
// shots.json: {"shots":[{"name":"door","pos":[0,1.7,-4],"rot":[0,0,0],"fov":60}]}
// Run with a window: -batchmode or -nographics give no picture.
// Needs the built-in "Screen Capture" module (Package Manager).
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using UnityEngine;

public class FixedShots : MonoBehaviour
{
    [Serializable] class Shot { public string name; public float[] pos; public float[] rot; public float fov; }
    [Serializable] class Plan { public Shot[] shots; public int warmupFrames; public int timedFrames; }

    Plan plan;
    string outDir;
    Shot current;
    Camera seen;
    float ownFov;

    [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
    static void Boot()
    {
        var file = Arg("-shots");
        if (file == null) return;
        var self = new GameObject("FixedShots").AddComponent<FixedShots>();
        DontDestroyOnLoad(self.gameObject);
        self.plan = JsonUtility.FromJson<Plan>(File.ReadAllText(file));
        self.outDir = Path.GetFullPath(Arg("-shotsOut") ?? "shots");
    }

    static string Arg(string key)
    {
        var args = Environment.GetCommandLineArgs();
        var i = Array.IndexOf(args, key);
        return i >= 0 && i + 1 < args.Length ? args[i + 1] : null;
    }

    // onBeforeRender runs after LateUpdate, so it wins over camera controllers.
    void OnEnable() => Application.onBeforeRender += Place;
    void OnDisable() => Application.onBeforeRender -= Place;

    void Place()
    {
        var cam = Camera.main;
        if (current == null || cam == null) return;
        if (cam != seen) { seen = cam; ownFov = cam.fieldOfView; }
        cam.transform.SetPositionAndRotation(
            new Vector3(current.pos[0], current.pos[1], current.pos[2]),
            current.rot != null && current.rot.Length == 3
                ? Quaternion.Euler(current.rot[0], current.rot[1], current.rot[2])
                : Quaternion.identity);
        cam.fieldOfView = current.fov > 0 ? current.fov : ownFov;
    }

    IEnumerator Start()
    {
        Directory.CreateDirectory(outDir);
        QualitySettings.vSyncCount = 0;
        Application.targetFrameRate = -1;
        Application.runInBackground = true;
        var rows = new List<string> { "name,median_ms,worst_ms" };
        var warmup = plan.warmupFrames > 0 ? plan.warmupFrames : 120;
        var timed = plan.timedFrames > 0 ? plan.timedFrames : 300;

        foreach (var shot in plan.shots)
        {
            current = shot;
            for (var i = 0; i < warmup; i++) yield return null;
            var ms = new float[timed];
            for (var i = 0; i < timed; i++) { yield return null; ms[i] = Time.unscaledDeltaTime * 1000f; }
            Array.Sort(ms);
            rows.Add(string.Format(CultureInfo.InvariantCulture, "{0},{1:F3},{2:F3}",
                shot.name, ms[timed / 2], ms[timed - 1]));
            ScreenCapture.CaptureScreenshot(Path.Combine(outDir, shot.name + ".png"));
            for (var i = 0; i < 5; i++) yield return null;
        }
        File.WriteAllLines(Path.Combine(outDir, "timings.csv"), rows);
        Application.Quit();
    }
}
