// Data classes and readers for the shared pack. The pack is right-handed; Unity is left-handed, so Z is mirrored.
using System;
using UnityEngine;

[Serializable] public class Sub { public string mat; public int at, verts, indices; }
[Serializable] public class Lod { public Sub[] subs; }
[Serializable] public class MeshInfo { public string name; public Lod[] lods; public float[] ends; }
[Serializable] public class MatInfo { public string name, color; public bool alpha; public float leaf; }
[Serializable] public class Row { public string name; public float[] data; public int[] show; }
[Serializable] public class SkinInfo { public string name, mat, hand; public int at, verts, indices; }
[Serializable] public class World { public MeshInfo[] meshes; public MatInfo[] materials; public Row[] places; public float ground; }
[Serializable] public class Reload { public float fps; public int frames; public string[] bones; public MeshInfo[] meshes; public MatInfo[] materials; public SkinInfo[] skins; public Row[] tracks, hands; public float[] camera; }
[Serializable] public class Quad { public float[] at; public float power; }
[Serializable] public class LightInfo { public float[] to_sun; public float sky_yaw; public Quad[] blockers, shafts; }

public static class Pack
{
    public static Vector3 Pos(float[] d, int i) => new Vector3(d[i], d[i + 1], -d[i + 2]);
    public static Quaternion Rot(float[] d, int i) => new Quaternion(-d[i], -d[i + 1], d[i + 2], d[i + 3]).normalized;

    static float[] Floats(byte[] b, int at, int n) { var f = new float[n]; Buffer.BlockCopy(b, at, f, 0, n * 4); return f; }

    public static void Fill(Mesh m, byte[] b, int at, int verts, bool skin, out int next)
    {
        var p = Floats(b, at, verts * 3); var n = Floats(b, at + verts * 12, verts * 3); var u = Floats(b, at + verts * 24, verts * 2);
        var vp = new Vector3[verts]; var vn = new Vector3[verts]; var vu = new Vector2[verts];
        for (var i = 0; i < verts; i++) { vp[i] = Pos(p, i * 3); vn[i] = Pos(n, i * 3); vu[i] = new Vector2(u[i * 2], 1 - u[i * 2 + 1]); }
        m.indexFormat = UnityEngine.Rendering.IndexFormat.UInt32;
        m.vertices = vp; m.normals = vn; m.uv = vu; next = at + verts * 32;
        if (!skin) return;
        var k = new int[verts * 4]; Buffer.BlockCopy(b, next, k, 0, verts * 16); var w = Floats(b, next + verts * 16, verts * 4);
        var bw = new BoneWeight[verts];
        for (var i = 0; i < verts; i++)
            bw[i] = new BoneWeight { boneIndex0 = k[i * 4], boneIndex1 = k[i * 4 + 1], boneIndex2 = k[i * 4 + 2], boneIndex3 = k[i * 4 + 3], weight0 = w[i * 4], weight1 = w[i * 4 + 1], weight2 = w[i * 4 + 2], weight3 = w[i * 4 + 3] };
        m.boneWeights = bw; next += verts * 32;
    }

    // Mirroring Z keeps the order on screen; Unity's front side is clockwise, so every triangle is reversed.
    public static int[] Indices(byte[] b, int at, int n) { var i = new int[n]; Buffer.BlockCopy(b, at, i, 0, n * 4); Array.Reverse(i); return i; }

    public static Mesh Quads(Quad[] list)
    {
        var v = new Vector3[list.Length * 4]; var uv = new Vector2[v.Length]; var t = new int[list.Length * 6];
        for (var q = 0; q < list.Length; q++)
        {
            for (var k = 0; k < 4; k++) { v[q * 4 + k] = Pos(list[q].at, k * 3); uv[q * 4 + k] = new Vector2(k == 1 || k == 2 ? 1 : 0, k > 1 ? 0 : 1); }
            var o = new[] { 0, 2, 1, 0, 3, 2 }; for (var k = 0; k < 6; k++) t[q * 6 + k] = q * 4 + o[k];
        }
        var m = new Mesh { vertices = v, uv = uv, triangles = t }; m.RecalculateNormals(); m.RecalculateBounds(); return m;
    }
}
