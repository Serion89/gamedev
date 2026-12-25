"""Joins the room, bakes its light with Cycles on the CPU, writes room.glb + light.exr + room.json"""
import bpy,sys,time,json,math,os,numpy as np
SPP=int(sys.argv[1]) if len(sys.argv)>1 else 96; SIZE=int(sys.argv[2]) if len(sys.argv)>2 else 2048; T0=time.time()
bpy.ops.wm.open_mainfile(filepath='room.blend'); sc=bpy.context.scene; VL=bpy.context.view_layer
DENSE=('tea_set','wooden_bowl','food_apple','lemon','book_enc','binder','potted_plant','ceramic_vase','brass_vase','antique','wicker','standing_picture','throw_pillows','hanging_picture_frame_03','fancy_picture_frame_02')
OWN=('curtain','fringe','rod','knob','bracket','ring','pencil','neck','lampshade','flex','book_','letter','handle','switch')
mesh=[o for o in sc.objects if o.type=='MESH' and not o.name.startswith('bulb')]; bulb=[o for o in sc.objects if o.name.startswith('bulb')]
for o in mesh+bulb:
    me=o.data
    if me.uv_layers: 
        for u in list(me.uv_layers)[1:]: me.uv_layers.remove(u)
        me.uv_layers[0].name='UVMap'
    for a in list(me.color_attributes): me.color_attributes.remove(a)
import bmesh
from mathutils import Vector
# The shell: only faces seen from inside are kept and baked. Thick blockers behind them stop the light.
IN={'floor':(0,0,1),'ceiling':(0,0,-1),'wall_back':(0,-1,0),'wall_front':(0,1,0),'wall_right':(-1,0,0)}
SHR={'wall_l1':(2,1,-.01),'wall_l2':(2,0,.01),'wall_l3':(1,1,-.01),'wall_l4':(1,0,.01)}
shell=[]
for o in list(mesh):
    n=o.name
    if n not in IN and n not in SHR: continue
    k=o.copy(); k.data=o.data.copy(); sc.collection.objects.link(k); shell.append(k); inw=Vector(IN.get(n,(1,0,0))); k.location=k.location-inw*.015
    if n in SHR:
        ax,hi,d=SHR[n]; c=[v.co[ax] for v in k.data.vertices]; e=max(c) if hi else min(c)
        for v in k.data.vertices:
            if abs(v.co[ax]-e)<1e-5: v.co[ax]+=d
    bm=bmesh.new(); bm.from_mesh(o.data); bm.normal_update()
    if n in IN: bad=[f for f in bm.faces if f.normal.dot(inw)<.9]
    else: ax,hi,_=SHR[n]; bad=[f for f in bm.faces if not(f.normal.x>.9 or f.normal[ax]*(1 if hi else -1)>.9)]
    bmesh.ops.delete(bm,geom=bad,context='FACES'); bm.to_mesh(o.data); bm.free()
def join(L,name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in L: o.select_set(True)
    VL.objects.active=L[0]; bpy.ops.object.join(); o=VL.objects.active; bpy.ops.object.transform_apply(location=True,rotation=True,scale=True); o.name=name; return o
soft=[o for o in mesh if o.name.startswith(('curtain','lampshade'))]
B=[o for o in mesh if o not in soft and (any(o.get('scan','').startswith(d) for d in DENSE) or (not o.get('scan') and o.name.startswith(OWN)))]
A=[o for o in mesh if o not in B and o not in soft]
for o in mesh:   # glass in front of pictures: gone, it only costs a transparent layer
    gl=[i for i,m in enumerate(o.data.materials) if m and m.name.endswith('_glass')]
    if gl:
        bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.delete(bm,geom=[f for f in bm.faces if f.material_index in gl],context='FACES'); bm.to_mesh(o.data); bm.free()
B=[o for o in B if len(o.data.polygons)]
a=join(A,'Room'); b=join(B,'Props'); c=join(soft,'Cloth'); g=join(bulb,'Bulb'); sh=join(shell,'Shell')
print('A',len(a.data.polygons),'B',len(b.data.polygons),'surfaces',len(a.data.materials),len(b.data.materials))
# second UV set for the light
bpy.ops.object.select_all(action='DESELECT'); a.select_set(True); VL.objects.active=a
u=a.data.uv_layers.new(name='UVLight'); a.data.uv_layers.active=u
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(66),island_margin=5.0/SIZE,margin_method='ADD',correct_aspect=False,scale_to_bounds=False); bpy.ops.object.mode_set(mode='OBJECT')
uv=np.zeros(len(a.data.loops)*2,'f4'); a.data.uv_layers['UVLight'].data.foreach_get('uv',uv); print('uv',uv.min(),uv.max(),'%.0f s'%(time.time()-T0))
img=bpy.data.images.new('light',SIZE,SIZE,float_buffer=True,alpha=True)
for m in a.data.materials: n=m.node_tree.nodes.new('ShaderNodeTexImage'); n.image=img; m.node_tree.nodes.active=n; n.select=True
cy=sc.cycles; cy.samples=SPP; cy.use_adaptive_sampling=False; cy.diffuse_bounces=6; cy.max_bounces=8; cy.sample_clamp_indirect=12; cy.caustics_reflective=False; cy.caustics_refractive=False
sun=bpy.data.objects['Sun']; bk=sc.render.bake; bk.use_pass_color=False; bk.margin=0; bk.use_clear=True
def grab(): x=np.zeros(SIZE*SIZE*4,'f4'); img.pixels.foreach_get(x); return x.reshape(SIZE,SIZE,4)
def bake(o,t,flt,target='IMAGE_TEXTURES'):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); VL.objects.active=o; bk.target=target; bpy.ops.object.bake(type=t,pass_filter=flt,target=target)
# image: lamp and sky direct, everything indirect. The direct sun stays live in the engine.
REUSE='reuse' in sys.argv
def front_check():
    o=bpy.data.objects['Cloth']; d={}
    for p in o.data.polygons: d.setdefault(o.data.materials[p.material_index].name,[]).append(tuple(p.normal))
    print({k:[round(float(x),2) for x in np.mean(v,0)] for k,v in d.items()})
front_check()
if not REUSE: bake(a,'DIFFUSE',{'INDIRECT'})
I=grab().copy(); print('indirect %.0f s'%(time.time()-T0),flush=True)
sun.hide_render=True
if not REUSE: bake(a,'DIFFUSE',{'DIRECT'})
D=grab().copy(); print('direct %.0f s'%(time.time()-T0),flush=True)
if not REUSE: np.save('bake_raw.npy',np.concatenate([I[...,:3]+D[...,:3],np.maximum(I[...,3:],D[...,3:])],-1))
def verts(o,t,flt):
    me=o.data; at=me.color_attributes.get('Light') or me.color_attributes.new('Light','FLOAT_COLOR','CORNER'); me.color_attributes.active_color=at; me.color_attributes.render_color_index=me.color_attributes.active_color_index
    bake(o,t,flt,'VERTEX_COLORS'); x=np.zeros(len(at.data)*4,'f4'); at.data.foreach_get('color',x); return x.reshape(-1,4)[:,:3].copy()
def store(o,x):
    # one value per vertex and smoothing group is noisy: average corners that share position and normal
    me=o.data; vi=np.zeros(len(me.loops),'i4'); me.loops.foreach_get('vertex_index',vi); n=np.zeros(len(me.loops)*3,'f4'); me.corner_normals.foreach_get('vector',n); key=np.concatenate([vi[:,None],np.round(n.reshape(-1,3)*4).astype('i4')],1)
    _,inv=np.unique(key,axis=0,return_inverse=True); inv=inv.reshape(-1); k=inv.max()+1; cnt=np.bincount(inv,minlength=k)[:,None]; m=np.stack([np.bincount(inv,x[:,i],k) for i in range(3)],1)/cnt; x=m[inv]
    # a few rounds of smoothing along the surface; sharp edges are separate groups and stay sharp
    st=np.zeros(len(me.polygons),'i4'); tot=st.copy(); me.polygons.foreach_get('loop_start',st); me.polygons.foreach_get('loop_total',tot)
    nxt=np.arange(len(inv))+1; nxt[st+tot-1]=st; A_,B_=inv,inv[nxt]
    for _ in range(4):
        w=np.ones(k)*2; acc=m*2
        for p_,q_ in ((A_,B_),(B_,A_)):
            w=w+np.bincount(p_,minlength=k); acc=acc+np.stack([np.bincount(p_,m[q_,i],k) for i in range(3)],1)
        m=acc/w[:,None]
    x=m[inv]
    enc=np.clip(x/16,0,1)**(1/2.2); at=me.color_attributes['Light']; at.data.foreach_set('color',np.concatenate([enc,np.ones((len(enc),1))],1).astype('f4').ravel())
res={}; cy.samples=max(4,int(SPP*.8))
res['Props']=verts(b,'DIFFUSE',{'DIRECT'})
sun.hide_render=False
res['Props']+=verts(b,'DIFFUSE',{'INDIRECT'})
# cloth lets light through (the diffuse pass counts that too), so the sun behind it belongs to its bake
res['Cloth']=verts(c,'DIFFUSE',{'DIRECT'})+verts(c,'DIFFUSE',{'INDIRECT'})
print('verts %.0f s'%(time.time()-T0),'max',res['Props'].max(),res['Cloth'].max(),flush=True)
store(b,res['Props']); store(c,res['Cloth'])
J={'sun_dir':list(sc['sun_dir']),'sun_energy':sun.data.energy/math.pi,'sun_color':list(sun.data.color),'sky_rot':sc['sky_rot'],'cam':[list(r) for r in sc.camera.matrix_world],'fov':math.degrees(sc.camera.data.angle),'mats':{m.name:{k:m.get(k) for k in('rough','normal','metal') if m.get(k) is not None} for m in bpy.data.materials},'seconds':round(time.time()-T0)}
json.dump(J,open('room.json','w'),indent=1)
# plain materials for the exporter
for m in bpy.data.materials:
    if not m.node_tree: continue
    nt=m.node_tree; pb=next((n for n in nt.nodes if n.type=='BSDF_PRINCIPLED'),None)
    if not pb: continue
    out=next(n for n in nt.nodes if n.type=='OUTPUT_MATERIAL'); nt.links.new(pb.outputs[0],out.inputs[0])
    for l in list(pb.inputs['Roughness'].links):
        if l.from_node.type=='MATH' and l.from_node.inputs[0].links: src=l.from_node.inputs[0].links[0].from_socket; nt.links.new(src,pb.inputs['Roughness'])
a.data.uv_layers.active=a.data.uv_layers['UVMap']; a.data.uv_layers['UVMap'].active_render=True
bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in (a,b,c,g,sh)]
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath('baked.blend'))
bpy.ops.export_scene.gltf(filepath='room.glb',use_selection=True,export_format='GLB',export_tangents=True,export_vertex_color='ACTIVE',export_all_vertex_colors=False,export_active_vertex_color_when_no_material=True,export_image_format='AUTO',export_lights=False,export_cameras=False)
print('done %.0f s'%(time.time()-T0),os.path.getsize('room.glb')//1000000,'MB')
