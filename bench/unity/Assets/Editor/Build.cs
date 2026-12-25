// Unity.exe -batchmode -quit -projectPath . -executeMethod Build.Run -pack C:/path/pack
// Reads the shared pack, sets HDRP up, builds the scene and the player (Player/Hero.exe).
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

public class PackTextures : AssetPostprocessor
{
    void OnPreprocessTexture()
    {
        if (!assetPath.StartsWith("Assets/Pack/")) return;
        var t = (TextureImporter)assetImporter; var n = Path.GetFileNameWithoutExtension(assetPath);
        t.maxTextureSize = 4096; t.anisoLevel = 16; t.textureCompression = TextureImporterCompression.CompressedHQ;
        if (n == "sky") { t.textureShape = TextureImporterShape.TextureCube; t.generateCubemap = TextureImporterGenerateCubemap.Cylindrical; t.sRGBTexture = false; t.maxTextureSize = 2048; return; }
        if (n.EndsWith("_n")) t.textureType = TextureImporterType.NormalMap;
        else if (n.EndsWith("_u")) t.sRGBTexture = false;
        else { t.sRGBTexture = true; t.alphaIsTransparency = true; t.mipMapsPreserveCoverage = n != "shaft" && t.DoesSourceTextureHaveAlpha(); t.alphaTestReferenceValue = 0.42f; }
        if (n == "shaft") t.wrapMode = TextureWrapMode.Clamp;
    }
}

public static class Build
{
    static string pack; static byte[] blob; static readonly Dictionary<string, Material> mats = new(); static UnityEngine.Object store;

    static string Arg(string k) { var a = Environment.GetCommandLineArgs(); return a[Array.IndexOf(a, k) + 1]; }
    static T Json<T>(string n) => JsonUtility.FromJson<T>(File.ReadAllText($"{pack}/{n}.json"));
    static T Save<T>(T o, string n) where T : UnityEngine.Object { o.name = n; AssetDatabase.AddObjectToAsset(o, store); return o; }

    public static void Run()
    {
        try { Make(); }
        catch (Exception e) { Debug.LogError("BUILD FAILED " + e); EditorApplication.Exit(1); }
    }

    static void Make()
    {
        pack = Arg("-pack"); Directory.CreateDirectory("Assets/Pack");
        foreach (var f in Directory.GetFiles(pack + "/tex").Where(f => !f.EndsWith("_m.jpg") && !f.Contains("_tmp")).Append(pack + "/sky.hdr").Append(pack + "/world_unity.json").Append(pack + "/reload_unity.json"))
        {
            var to = "Assets/Pack/" + Path.GetFileName(f);
            if (!File.Exists(to) || File.GetLastWriteTimeUtc(f) > File.GetLastWriteTimeUtc(to)) File.Copy(f, to, true);
        }
        AssetDatabase.Refresh();
        PlayerSettings.colorSpace = ColorSpace.Linear; PlayerSettings.companyName = "demo"; PlayerSettings.productName = "Hero"; PlayerSettings.runInBackground = true;
        PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.StandaloneWindows64, false); PlayerSettings.SetGraphicsAPIs(BuildTarget.StandaloneWindows64, new[] { GraphicsDeviceType.Direct3D12 });
        PlayerSettings.SplashScreen.show = false; PlayerSettings.gpuSkinning = true;
        Pipeline();

        var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
        AssetDatabase.DeleteAsset("Assets/Built.asset"); store = ScriptableObject.CreateInstance<VolumeProfile>(); AssetDatabase.CreateAsset(store, "Assets/Built.asset");
        var hero = new GameObject("Hero").AddComponent<Hero>();
        var W = Json<World>("world_unity"); blob = File.ReadAllBytes(pack + "/world.bin"); foreach (var m in W.materials) mats[m.name] = Lit(m);
        Directory.CreateDirectory("Assets/Prefabs"); var prefabs = new List<GameObject>();
        foreach (var m in W.meshes)
        {
            if (m.name == "ground")
            {
                foreach (var s in m.lods[0].subs) { var g = Part(s.mat, new[] { s }, null); g.GetComponent<MeshRenderer>().shadowCastingMode = ShadowCastingMode.Off; g.isStatic = true; }
                continue;
            }
            var place = W.places.FirstOrDefault(p => p.name == m.name); if (place == null) continue;
            var mean = Enumerable.Range(0, place.data.Length / 8).Average(i => place.data[i * 8 + 7]);
            var root = new GameObject(m.name); var lods = new List<LOD>(); var size = 0f; var rs = new List<Renderer>();
            foreach (var l in m.lods) { var g = Part(m.name + "_" + rs.Count, l.subs, root.transform); rs.Add(g.GetComponent<MeshRenderer>()); size = Mathf.Max(size, Mathf.Max(rs[^1].bounds.size.x, Mathf.Max(rs[^1].bounds.size.y, rs[^1].bounds.size.z))); }
            var group = root.AddComponent<LODGroup>(); var half = Mathf.Tan(26 * Mathf.Deg2Rad);
            for (var i = 0; i < rs.Count; i++) lods.Add(new LOD(Mathf.Clamp(size * mean / (2 * half * m.ends[i]), 0.0005f, 0.98f - 0.02f * i), new[] { rs[i] }));
            for (var i = 1; i < lods.Count; i++) if (lods[i].screenRelativeTransitionHeight >= lods[i - 1].screenRelativeTransitionHeight) { var x = lods[i]; x.screenRelativeTransitionHeight = lods[i - 1].screenRelativeTransitionHeight * 0.9f; lods[i] = x; }
            group.SetLODs(lods.ToArray()); group.RecalculateBounds();
            prefabs.Add(PrefabUtility.SaveAsPrefabAsset(root, $"Assets/Prefabs/{m.name}.prefab")); UnityEngine.Object.DestroyImmediate(root);
        }
        var cam = Camera(W.ground); Gun(hero, cam); foreach (var t in cam.GetComponentsInChildren<Transform>(true)) if (t != cam) t.gameObject.layer = Held; Light(); Water(); hero.probe = Probe(cam.position);
        hero.prefabs = prefabs.ToArray(); hero.cam = cam;
        hero.world = AssetDatabase.LoadAssetAtPath<TextAsset>("Assets/Pack/world_unity.json"); hero.reload = AssetDatabase.LoadAssetAtPath<TextAsset>("Assets/Pack/reload_unity.json");
        AssetDatabase.SaveAssets(); EditorSceneManager.SaveScene(scene, "Assets/Hero.unity");
        var r = BuildPipeline.BuildPlayer(new BuildPlayerOptions { scenes = new[] { "Assets/Hero.unity" }, locationPathName = "Player/Hero.exe", target = BuildTarget.StandaloneWindows64 });
        Debug.Log("BUILD RESULT " + r.summary.result + " errors " + r.summary.totalErrors);
        EditorApplication.Exit(r.summary.result == UnityEditor.Build.Reporting.BuildResult.Succeeded ? 0 : 1);
    }

    static void Pipeline()
    {
        const string path = "Assets/HDRP.asset"; var a = AssetDatabase.LoadAssetAtPath<HDRenderPipelineAsset>(path);
        if (a == null) { a = ScriptableObject.CreateInstance<HDRenderPipelineAsset>(); AssetDatabase.CreateAsset(a, path); }
        var s = a.currentPlatformRenderPipelineSettings;
        s.supportWater = true; s.supportSSR = true; s.supportSSAO = true; s.supportSSGI = true; s.supportVolumetrics = true; s.supportSubsurfaceScattering = true;
        s.waterSimulationResolution = RenderPipelineSettingsWater(); s.supportedLitShaderMode = RenderPipelineSettings.SupportedLitShaderMode.Both;
        s.colorBufferFormat = RenderPipelineSettings.ColorBufferFormat.R16G16B16A16;
        s.hdShadowInitParams.directionalShadowFilteringQuality = HDShadowFilteringQuality.High; s.hdShadowInitParams.maxDirectionalShadowMapResolution = 4096; s.hdShadowInitParams.supportContactShadows = true;
        s.gpuResidentDrawerSettings.mode = GPUResidentDrawerMode.InstancedDrawing; s.gpuResidentDrawerSettings.enableOcclusionCullingInCameras = true;
        a.currentPlatformRenderPipelineSettings = s; EditorUtility.SetDirty(a);
        GraphicsSettings.defaultRenderPipeline = a;
        for (var i = 0; i < QualitySettings.names.Length; i++) { QualitySettings.SetQualityLevel(i); QualitySettings.renderPipeline = a; QualitySettings.lodBias = 1; QualitySettings.skinWeights = SkinWeights.FourBones; }
        // the GPU Resident Drawer needs its shader variants in the build
        var so = new SerializedObject(AssetDatabase.LoadAllAssetsAtPath("ProjectSettings/GraphicsSettings.asset")[0]); var p = so.FindProperty("m_BrgStripping"); if (p != null) { p.intValue = 2; so.ApplyModifiedProperties(); }
    }

    static WaterSimulationResolution RenderPipelineSettingsWater() => WaterSimulationResolution.High256;
    static Texture2D Tex(string n) => AssetDatabase.LoadAssetAtPath<Texture2D>("Assets/Pack/" + n);

    static Material Lit(MatInfo i)
    {
        var m = Save(new Material(Shader.Find("HDRP/Lit")) { enableInstancing = true }, i.name);   // saved first: a diffusion profile needs a material asset
        m.SetTexture("_BaseColorMap", Tex(i.color)); m.SetTexture("_NormalMap", Tex(i.name + "_n.jpg")); m.SetTexture("_MaskMap", Tex(i.name + "_u.png")); m.SetFloat("_Metallic", 1);
        if (i.alpha)
        {
            HDMaterial.SetAlphaClipping(m, true); HDMaterial.SetAlphaCutoff(m, 0.42f); m.SetFloat("_DoubleSidedEnable", 1); m.SetFloat("_DoubleSidedNormalMode", 2);   // crown normals, no flip
            m.SetFloat("_SmoothnessRemapMax", 0.45f); m.SetFloat("_NormalScale", 0.7f);
            HDMaterial.SetMaterialType(m, MaterialId.LitTranslucent);
            HDMaterial.SetDiffusionProfile(m, Profile()); m.SetFloat("_TransmissionMask", i.leaf); m.SetFloat("_Thickness", 0.35f);
        }
        HDMaterial.ValidateMaterial(m); return m;
    }

    static DiffusionProfileSettings Profile() => AssetDatabase.LoadAssetAtPath<DiffusionProfileSettings>("Packages/com.unity.render-pipelines.high-definition/Runtime/RenderPipelineResources/FoliageDiffusionProfile.asset");

    static Mesh MakeMesh(string n, Sub[] subs)
    {
        // sub-meshes are appended into one vertex buffer
        var parts = new List<CombineInstance>();
        foreach (var s in subs) { var m = new Mesh(); Pack.Fill(m, blob, s.at, s.verts, false, out var next); m.triangles = Pack.Indices(blob, next, s.indices); parts.Add(new CombineInstance { mesh = m, transform = Matrix4x4.identity }); }
        var o = new Mesh { indexFormat = IndexFormat.UInt32 }; o.CombineMeshes(parts.ToArray(), false, false); o.RecalculateTangents(); o.RecalculateBounds(); return Save(o, n);
    }

    static GameObject Part(string n, Sub[] subs, Transform parent)
    {
        var g = new GameObject(n); g.transform.SetParent(parent, false); g.AddComponent<MeshFilter>().sharedMesh = MakeMesh(n, subs);
        g.AddComponent<MeshRenderer>().sharedMaterials = subs.Select(s => mats[s.mat]).ToArray(); return g;
    }

    const int Held = 6;   // gun and hands: not seen by the mirror and the probe

    static Transform Camera(float ground)
    {
        var c = new GameObject("Camera") { tag = "MainCamera" }.AddComponent<Camera>(); c.transform.SetPositionAndRotation(new Vector3(0, ground + 1.68f, 0), Quaternion.Euler(3.5f, 0, 0));
        c.fieldOfView = 52; c.nearClipPlane = 0.03f; c.farClipPlane = 600; var h = c.gameObject.AddComponent<HDAdditionalCameraData>();
        h.antialiasing = HDAdditionalCameraData.AntialiasingMode.TemporalAntialiasing; h.TAAQuality = HDAdditionalCameraData.TAAQualityLevel.High; h.taaSharpenStrength = 0.4f; return c.transform;
    }

    static void Gun(Hero hero, Transform cam)
    {
        var R = Json<Reload>("reload_unity"); blob = File.ReadAllBytes(pack + "/reload.bin"); foreach (var m in R.materials) mats[m.name] = Lit(m);
        hero.parts = R.tracks.Select(t => Part(t.name, R.meshes.First(m => m.name == t.name).lods[0].subs, cam).transform).ToArray();
        foreach (var side in new[] { "right", "left" })
        {
            var bones = R.bones.Select(b => { var g = new GameObject(b).transform; g.SetParent(cam, false); return g; }).ToArray(); if (side == "right") hero.rightBones = bones; else hero.leftBones = bones;
            foreach (var s in R.skins.Where(s => s.hand == side))
            {
                var m = new Mesh(); Pack.Fill(m, blob, s.at, s.verts, true, out var next); m.triangles = Pack.Indices(blob, next, s.indices); m.bindposes = Enumerable.Repeat(Matrix4x4.identity, bones.Length).ToArray();
                m.RecalculateTangents(); m.RecalculateBounds(); Save(m, s.name);
                var g = new GameObject(s.name); g.transform.SetParent(cam, false); var r = g.AddComponent<SkinnedMeshRenderer>(); r.sharedMesh = m; r.bones = bones; r.rootBone = bones[1]; r.sharedMaterial = mats[s.mat]; r.updateWhenOffscreen = true; r.quality = SkinQuality.Bone4;
            }
        }
    }

    static void Add<T>(VolumeProfile p, Action<T> set) where T : VolumeComponent { var c = p.Add<T>(); set(c); c.name = typeof(T).Name; AssetDatabase.AddObjectToAsset(c, store); }

    static void Light()
    {
        var L = Json<LightInfo>("light_unity"); var sun = new GameObject("Sun"); var hd = sun.AddHDLight(LightType.Directional); var l = sun.GetComponent<Light>();
        sun.transform.rotation = Quaternion.LookRotation(-Pack.Pos(L.to_sun, 0));
        l.lightUnit = LightUnit.Lux; l.intensity = 3.0f * Mathf.PI; l.color = new Color(1, 0.86f, 0.68f).gamma.linear; l.useColorTemperature = false;   // same energy as the Godot sun
        hd.angularDiameter = 0.55f; hd.EnableShadows(true); hd.SetShadowResolutionOverride(true); hd.SetShadowResolution(2048);   // per cascade: 4096 costs 17 ms more and looks the same
        hd.SetLightDimmer(1, 2.6f); hd.useContactShadow.useOverride = true; hd.useContactShadow.@override = true;
        var block = new GameObject("Trunks (shadow only)"); block.AddComponent<MeshFilter>().sharedMesh = Save(Pack.Quads(L.blockers), "blockers"); var bm = new Material(Shader.Find("HDRP/Lit")); bm.SetFloat("_DoubleSidedEnable", 1); HDMaterial.ValidateMaterial(bm);
        var br = block.AddComponent<MeshRenderer>(); br.sharedMaterial = Save(bm, "blocker"); br.shadowCastingMode = ShadowCastingMode.ShadowsOnly;
        var k = 0;
        foreach (var q in L.shafts)
        {
            var m = new Material(Shader.Find("HDRP/Unlit")); HDMaterial.SetSurfaceType(m, true); m.SetFloat("_BlendMode", 1); m.SetFloat("_EnableFogOnTransparent", 0); m.SetFloat("_DoubleSidedEnable", 1); m.SetTexture("_UnlitColorMap", Tex("shaft.png"));
            m.SetColor("_UnlitColor", new Color(1, 0.84f, 0.62f) * q.power * 3.2f); HDMaterial.ValidateMaterial(m);
            var g = new GameObject("Shaft"); g.AddComponent<MeshFilter>().sharedMesh = Save(Pack.Quads(new[] { q }), "shaft" + k); var r = g.AddComponent<MeshRenderer>(); r.sharedMaterial = Save(m, "shaft" + k++); r.shadowCastingMode = ShadowCastingMode.Off;
        }
        var p = (VolumeProfile)store; var v = new GameObject("Volume").AddComponent<Volume>(); v.isGlobal = true; v.sharedProfile = p;
        Add<VisualEnvironment>(p, e => { e.skyType.Override((int)SkyType.HDRI); e.skyAmbientMode.Override(SkyAmbientMode.Dynamic); });
        Add<HDRISky>(p, e => { e.hdriSky.Override(AssetDatabase.LoadAssetAtPath<Cubemap>("Assets/Pack/sky.hdr")); e.rotation.Override(Mathf.Repeat(L.sky_yaw, 360)); e.exposure.Override(0); e.upperHemisphereOnly.Override(false); });
        Add<Exposure>(p, e => { e.mode.Override(ExposureMode.Fixed); e.fixedExposure.Override(-1.25f); });
        Add<Tonemapping>(p, e => e.mode.Override(TonemappingMode.ACES));
        Add<Fog>(p, e => { e.enabled.Override(true); e.meanFreePath.Override(330); e.baseHeight.Override(6); e.maximumHeight.Override(60); e.enableVolumetricFog.Override(true); e.albedo.Override(new Color(0.9f, 0.93f, 1)); e.anisotropy.Override(0.55f); e.depthExtent.Override(100);
            e.globalLightProbeDimmer.Override(0.35f); e.quality.Override((int)ScalableSettingLevelParameter.Level.Medium); e.denoisingMode.Override(FogDenoisingMode.Both); });
        Add<HDShadowSettings>(p, e => { e.maxShadowDistance.Override(110); e.cascadeShadowSplitCount.Override(4); e.cascadeShadowSplit0.Override(0.012f); e.cascadeShadowSplit1.Override(0.10f); e.cascadeShadowSplit2.Override(0.4f); });
        Add<ContactShadows>(p, e => { e.enable.Override(true); e.length.Override(0.12f); e.maxDistance.Override(40); });
        Add<ScreenSpaceAmbientOcclusion>(p, e => { e.intensity.Override(1.2f); e.radius.Override(1.2f); });
        Add<GlobalIllumination>(p, e => e.enable.Override(true));
        Add<ScreenSpaceReflection>(p, e => { e.enabled.Override(true); e.enabledTransparent.Override(false); });
        Add<WaterRendering>(p, e => e.enable.Override(true));
        Add<Bloom>(p, e => { e.intensity.Override(0.12f); e.scatter.Override(0.6f); });
        Add<DiffusionProfileList>(p, e => e.diffusionProfiles.Override(new[] { Profile() }));
        Add<ColorAdjustments>(p, e => { e.contrast.Override(4); e.saturation.Override(4); });
    }

    static void Water()
    {
        var w = new GameObject("Water").AddComponent<WaterSurface>(); w.transform.position = new Vector3(0, 0, 47); w.transform.localScale = new Vector3(170, 1, 120);
        w.surfaceType = WaterSurfaceType.Pool; w.geometryType = WaterGeometryType.Quad; w.ripplesWindSpeed = 1.2f; w.ripplesChaos = 0.9f; w.startSmoothness = 0.97f; w.endSmoothness = 0.93f;
        w.refractionColor = new Color(0.10f, 0.20f, 0.16f); w.scatteringColor = new Color(0.010f, 0.026f, 0.020f); w.absorptionDistance = 1.6f; w.maxRefractionDistance = 0.5f; w.causticsIntensity = 0.25f; w.ambientScattering = 0.15f;
        // the lake mirrors the forest: screen space reflections have hard edges here
        var p = new GameObject("Mirror").AddComponent<PlanarReflectionProbe>(); p.transform.position = new Vector3(0, 0, 47); p.mode = ProbeSettings.Mode.Realtime; p.realtimeMode = ProbeSettings.RealtimeMode.EveryFrame;
        p.influenceVolume.shape = InfluenceShape.Box; p.influenceVolume.boxSize = new Vector3(172, 3, 122); p.settingsRaw.cameraSettings.culling.cullingMask = ~(1 << Held); p.settingsRaw.roughReflections = false;
        p.settingsRaw.cameraSettings.customRenderingSettings = true; p.frameSettingsOverrideMask.mask[(uint)FrameSettingsField.AtmosphericScattering] = true; p.frameSettings.SetEnabled(FrameSettingsField.AtmosphericScattering, false);   // the fog in front of the lake is added once, by the camera
        p.settingsRaw.resolutionScalable.useOverride = true; p.settingsRaw.resolutionScalable.@override = PlanarReflectionAtlasResolution.Resolution1024;
    }

    static ReflectionProbe Probe(Vector3 at)
    {
        var g = new GameObject("Probe"); g.transform.position = at; var d = g.AddComponent<HDAdditionalReflectionData>(); d.mode = ProbeSettings.Mode.Realtime; d.realtimeMode = ProbeSettings.RealtimeMode.OnDemand;
        d.influenceVolume.shape = InfluenceShape.Box; d.influenceVolume.boxSize = new Vector3(240, 60, 240); d.settingsRaw.cameraSettings.culling.cullingMask = ~(1 << Held); return g.GetComponent<ReflectionProbe>();
    }
}
