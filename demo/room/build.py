"""Builds the room from CC0 scans. Blender units are metres, z up. python build.py -> room.blend"""
import bpy, bmesh, math, random, glob, os
from mathutils import Vector, Matrix, Euler
R=random.Random(11); S=os.path.abspath('src')
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
W,H=5.0,2.75; Y0,Y1=-2.6,3.0; X0,X1=-2.5,2.5

# ---------- materials
def dye(name,f,tint,sat):
    import cv2,numpy as np
    i=(cv2.imread(f).astype('f4')/255)[...,::-1]; i=np.where(i<=.04045,i/12.92,((i+.055)/1.055)**2.4); g=i.mean(-1,keepdims=True); i=np.clip((g+(i-g)*sat)*np.array(tint,'f4'),0,1)
    if name.startswith('book') : i=cv2.resize(i,(256,256),interpolation=cv2.INTER_AREA)
    i=np.where(i<=.0031308,i*12.92,1.055*i**(1/2.4)-.055); os.makedirs('dyed',exist_ok=True); o=os.path.abspath(f'dyed/{name}.jpg'); cv2.imwrite(o,(i[...,::-1]*255+.5).astype('uint8'),[1,92]); return o
def pbr(name,folder,scale=1.0,tint=(1,1,1),sat=1.0,val=1.0,rough=1.0,normal=1.0,files=None,metal=False):
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; N=nt.nodes; L=nt.links; b=N['Principled BSDF']
    m['uvscale']=scale; m['tint']=[c*val for c in tint]; m['rough']=rough; m['normal']=normal; m['sat']=sat
    g=lambda k:(files or {}).get(k) or next(iter(glob.glob(f'{S}/{folder}/*_{k}_*.jpg')),None)
    def tex(f,non):
        t=N.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(f,check_existing=True)
        if non: t.image.colorspace_settings.name='Non-Color'
        return t
    d=tex(dye(name,g('diff'),[c*val for c in tint],sat),False); L.new(d.outputs[0],b.inputs['Base Color'])
    a=g('arm')
    if a:
        t=tex(a,True); sp=N.new('ShaderNodeSeparateColor'); L.new(t.outputs[0],sp.inputs[0]); mu=N.new('ShaderNodeMath'); mu.operation='MULTIPLY'; mu.inputs[1].default_value=rough
        L.new(sp.outputs[1],mu.inputs[0]); L.new(mu.outputs[0],b.inputs['Roughness']); m['arm']=a
    else: b.inputs['Roughness'].default_value=.9
    n=g('nor_gl')
    if n:
        t=tex(n,True); nm=N.new('ShaderNodeNormalMap'); nm.inputs[0].default_value=normal; L.new(t.outputs[0],nm.inputs[1]); L.new(nm.outputs[0],b.inputs['Normal']); m['nor']=n
    m['diff']=g('diff'); return m
def flat(name,c,rough=.6,metal=0,emit=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(*c,1); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal
    m['tint']=c; m['rough']=rough; m['metal']=metal; m['uvscale']=1.0
    if emit: b.inputs['Emission Color'].default_value=(*c,1); b.inputs['Emission Strength'].default_value=emit
    return m
M=dict(
 floor=pbr('floor','wood_floor_worn',.5,(1,.96,.90),.72,.98,.9),
 wall=pbr('wall','painted_plaster_wall',.45,(1.0,.985,.94),.12,1.28,1.0,.7),
 ceil=pbr('ceil','painted_plaster_wall',.45,(1.0,.99,.965),.08,1.35,1.0,.6),
 panel=pbr('panel','painted_plaster_wall',.9,(.43,.56,.53),.12,1.15,.72,.35),
 trim=pbr('trim','painted_plaster_wall',.9,(1,.98,.93),.12,1.3,.6,.3),
 beam=pbr('beam','wood_table_001',1.0,(.95,.86,.78),.42,1.15,1.0),
 linen=pbr('linen','rough_linen',2.2,(.95,.90,.80),.8,1.0,1.0),
 shade=pbr('shade','rough_linen',4,(1,.93,.80),.6,1.0,1.0),
 rug=pbr('rug','rough_linen',1,(1,1,1),.85,.95,1,.8,files={'diff':f'{S}/rug_diff.jpg'}),
 fringe=flat('fringe',(.55,.49,.38),.95), brass=flat('brass',(.62,.45,.22),.35,1), black=flat('iron',(.03,.03,.03),.5,.6),
 page=flat('page',(.72,.67,.56),.95), cable=flat('cable',(.05,.04,.035),.6), paper=flat('paper',(.80,.77,.70),.9), white=flat('switch',(.75,.73,.68),.4))
BOOK=[]
for i,c in enumerate([(.17,.045,.04),(.05,.09,.13),(.09,.12,.07),(.30,.22,.12),(.045,.045,.05),(.24,.11,.05),(.42,.38,.30),(.10,.17,.17),(.20,.16,.13),(.33,.27,.20),(.13,.06,.09)]):
    BOOK.append(pbr(f'book{i}','rough_linen',7,tuple(min(1,x*2.1) for x in c),.15,1,.85,.5))

# ---------- geometry helpers
def obj(name,me,m=None,loc=(0,0,0),rot=(0,0,0)):
    o=bpy.data.objects.new(name,me); scene.collection.objects.link(o); o.location=loc; o.rotation_euler=[math.radians(a) for a in rot]
    if m: me.materials.append(M[m] if isinstance(m,str) else m)
    return o
def cube_uv(me,scale,seed=0,along=None):
    uv=me.uv_layers.get('UVMap') or me.uv_layers.new(name='UVMap'); ox,oy=R.random(),R.random()
    dims=[max(v.co[i] for v in me.vertices)-min(v.co[i] for v in me.vertices) for i in range(3)]; lng=dims.index(max(dims)) if along is None else along
    for p in me.polygons:
        n=[abs(c) for c in p.normal]; ax=n.index(max(n)); u,v=[i for i in range(3) if i!=ax]
        if v==lng: u,v=v,u          # grain follows the longer side
        for li in p.loop_indices:
            c=me.vertices[me.loops[li].vertex_index].co; uv.data[li].uv=(c[u]*scale+ox,c[v]*scale+oy)
def box(name,size,loc,m,bevel=.004,rot=(0,0,0),seg=2,along=None):
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); bmesh.ops.scale(bm,vec=size,verts=bm.verts)
    if bevel: bmesh.ops.bevel(bm,geom=bm.edges[:],offset=min(bevel,min(size)*.45),segments=seg,profile=.5,affect='EDGES')
    me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); mt=M[m] if isinstance(m,str) else m
    cube_uv(me,mt['uvscale'],along=along); o=obj(name,me,mt,loc,rot)
    if bevel: smooth(o)
    return o
def smooth(o,ang=35):
    me=o.data
    for p in me.polygons: p.use_smooth=True
    me.set_sharp_from_angle(angle=math.radians(ang))
def lathe(name,prof,m,loc,seg=48):
    vs=[];fs=[]
    for r,z in prof:
        for i in range(seg): a=2*math.pi*i/seg; vs.append((r*math.cos(a),r*math.sin(a),z))
    for j in range(len(prof)-1):
        for i in range(seg): k=(i+1)%seg; fs.append((j*seg+i,j*seg+k,(j+1)*seg+k,(j+1)*seg+i))
    me=bpy.data.meshes.new(name); me.from_pydata(vs,[],fs); uv=me.uv_layers.new(name='UVMap')
    for p in me.polygons:
        for li in p.loop_indices:
            vi=me.loops[li].vertex_index; j,i=divmod(vi,seg); u=i/seg
            if u==0 and any(me.loops[l].vertex_index%seg==seg-1 for l in p.loop_indices): u=1
            uv.data[li].uv=(u*3,j/len(prof))
    o=obj(name,me,m,loc); smooth(o,40); return o
def tube(name,pts,r,m,res=8):
    cu=bpy.data.curves.new(name,'CURVE'); cu.dimensions='3D'; cu.bevel_depth=r; cu.bevel_resolution=2; s=cu.splines.new('BEZIER'); s.bezier_points.add(len(pts)-1); cu.resolution_u=res
    for b,p in zip(s.bezier_points,pts): b.co=p; b.handle_left_type=b.handle_right_type='AUTO'
    o=bpy.data.objects.new(name,cu); scene.collection.objects.link(o); me=bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o)
    o=obj(name,me,m); me.uv_layers.new(name='UVMap') if not me.uv_layers else None; smooth(o,60); return o
CACHE={}
def scan(folder,loc,rot=0,scale=1,only=None,tilt=(0,0),drop=None):
    """Place a scan. rot in degrees around z. only: names (parts) to keep, moved so that they stand at loc."""
    if folder not in CACHE:
        before=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=glob.glob(f'{S}/{folder}/*.gltf')[0]); new=[o for o in bpy.data.objects if o not in before]
        L=[]
        for o in new:
            if o.type=='MESH': o.data.transform(o.matrix_world) if o.data.users==1 else None; L.append((o.name,o.data))
        CACHE[folder]=L
        for o in new: bpy.data.objects.remove(o)
    out=[]; parts=[(n,me) for n,me in CACHE[folder] if (not only or n in only) and not (drop and n in drop)]
    off=Vector((0,0,0))
    if only:
        P=[v.co for _,me in parts for v in me.vertices]; mn=[min(p[i] for p in P) for i in range(3)]; mx=[max(p[i] for p in P) for i in range(3)]; off=Vector(((mn[0]+mx[0])/2,(mn[1]+mx[1])/2,mn[2]))
    sc=scale if hasattr(scale,'__len__') else (scale,)*3
    for n,me in parts:
        o=bpy.data.objects.new(n,me.copy()); scene.collection.objects.link(o)
        o.matrix_world=Matrix.Translation(loc)@Euler((math.radians(tilt[0]),math.radians(tilt[1]),math.radians(rot))).to_matrix().to_4x4()@Matrix.Diagonal((*sc,1))@Matrix.Translation(-off)
        o['scan']=folder; out.append(o)
    return out

# ---------- shell
def quad(name,pts,m,uvs):
    me=bpy.data.meshes.new(name); me.from_pydata(pts,[],[(0,1,2,3)]); uv=me.uv_layers.new(name='UVMap')
    for i,u in enumerate(uvs): uv.data[i].uv=u
    return obj(name,me,m)
box('floor',(W+.4,Y1-Y0+.4,.1),(0,(Y0+Y1)/2,-.05),'floor',0,along=1)
box('ceiling',(W+.4,Y1-Y0+.4,.2),(0,(Y0+Y1)/2,H+.1),'ceil',0)
box('wall_back',(W+.4,.2,H),(0,Y1+.1,H/2),'wall',0); box('wall_front',(W+.4,.2,H),(0,Y0-.1,H/2),'wall',0)
box('wall_right',(.2,Y1-Y0,H),(X1+.1,(Y0+Y1)/2,H/2),'wall',0)
wy0,wy1,wz0,wz1=-1.05,.50,.92,2.28; t=.32; xw=X0-t/2     # thick old wall with a deep window
box('wall_l1',(t,Y1-Y0,wz0),(xw,(Y0+Y1)/2,wz0/2),'wall',0); box('wall_l2',(t,Y1-Y0,H-wz1),(xw,(Y0+Y1)/2,(H+wz1)/2),'wall',0)
box('wall_l3',(t,wy0-Y0,wz1-wz0),(xw,(wy0+Y0)/2,(wz0+wz1)/2),'wall',0); box('wall_l4',(t,Y1-wy1,wz1-wz0),(xw,(Y1+wy1)/2,(wz0+wz1)/2),'wall',0)
# boarded lower wall with a rail
ph=.86
def boards(axis,fixed,a,b,sgn):
    x=a; k=0
    while x<b-.001:
        w=min(.105,b-x); c=x+w/2; j=R.uniform(-.0012,.0012)
        if axis=='x': box('board',(w-.0025,.016,ph),(c,fixed-sgn*(.008+j),ph/2),'panel',.004)
        else: box('board',(.016,w-.0025,ph),(fixed-sgn*(.008+j),c,ph/2),'panel',.004)
        x+=w
boards('x',Y1,X0,X1,1); boards('y',X1,-.2,Y1,1); boards('y',X0,Y0+.6,Y1,-1)
def rail(size,loc,m='panel',bv=.006): return box('rail',size,loc,m,bv,seg=3)
rail((W,.034,.045),(0,Y1-.017,ph+.015)); rail((.034,Y1+.2,.045),(X1-.017,(Y1-.2)/2,ph+.015)); rail((.034,Y1-Y0-.6,.045),(X0+.017,(Y1+Y0+.6)/2,ph+.015))
rail((W,.026,.12),(0,Y1-.026,.06)); rail((.026,Y1+.2,.12),(X1-.026,(Y1-.2)/2,.06)); rail((.026,Y1-Y0-.6,.12),(X0+.026,(Y1+Y0+.6)/2,.06))
for y in (-1.55,.05,1.65): box('beam',(W+.1,.17,.17),(0,y+R.uniform(-.02,.02),H-.075),'beam',.018,(R.uniform(-1,1),0,R.uniform(-.4,.4)),3)
# window: four panes, sill, casing
xf=X0-.20
def fr(sz,l,m='trim',b=.006): box('window',sz,l,m,b,seg=2)
cy=(wy0+wy1)/2; cz=(wz0+wz1)/2; ww=wy1-wy0; wh=wz1-wz0
for y in (wy0+.03,wy1-.03): fr((.07,.06,wh),(xf,y,cz))
for z in (wz0+.03,wz1-.03): fr((.07,ww,.06),(xf,cy,z))
fr((.06,.075,wh),(xf+.004,cy,cz)); fr((.045,ww,.034),(xf,cy,cz+.06))
fr((.30,ww+.14,.035),(X0-.09,cy,wz0-.005),b=.010)
box('handle',(.02,.018,.10),(xf+.05,cy,cz-.12),'brass',.006); box('handle',(.035,.018,.018),(xf+.04,cy,cz-.08),'brass',.005)
# curtains: folded linen with uneven pleats
def curtain(y0,y1,z0,z1,x,seed,folds):
    r=random.Random(seed); nu,nv=150,46; vs=[];ph1=[r.uniform(0,6.28) for _ in range(4)]
    for j in range(nv+1):
        v=j/nv; z=z1+(z0-z1)*v
        for i in range(nu+1):
            u=i/nu; amp=.020+.024*v; f=2*math.pi*folds*u+.5*math.sin(2.3*u*6.28+ph1[0])+.35*v*math.sin(3*u*6.28+ph1[1])
            spread=1+.06*v; yc=(y0+y1)/2; vs.append((x+amp*math.sin(f)+.008*math.sin(2*f+ph1[2])+.012*v*math.sin(u*5+ph1[3]),yc+(y0-yc+(y1-y0)*u)*spread+.35*amp*math.cos(f),z+.006*math.sin(f*.5+1)*v))
    fs=[((j+1)*(nu+1)+i,(j+1)*(nu+1)+i+1,j*(nu+1)+i+1,j*(nu+1)+i) for j in range(nv) for i in range(nu)]
    me=bpy.data.meshes.new('curtain'); me.from_pydata(vs,[],fs); uv=me.uv_layers.new(name='UVMap')
    for l in me.loops: j,i=divmod(l.vertex_index,nu+1); uv.data[l.index].uv=(i/nu*2.2,j/nv*3.6)
    o=obj('curtain',me,'linen'); smooth(o,180); return o
zr=2.47; xr=X0+.10
curtain(wy0-.36,wy0+.06,.10,zr-.03,xr,3,6.0); curtain(wy1-.02,wy1+.30,.10,zr-.03,xr,8,5.0)
tube('rod',[(xr,wy0-.46,zr),(xr,cy,zr-.004),(xr,wy1+.40,zr)],.011,'black')
for y in (wy0-.48,wy1+.42): lathe('knob',[(.001,-.025),(.018,-.018),(.025,0),(.018,.018),(.001,.025)],'black',(xr,y,zr),20)
for y in (wy0-.40,wy1+.33): box('bracket',(.11,.014,.014),(X0+.05,y,zr-.012),'black',.003)
for a,b,n in ((wy0-.34,wy0+.04,6),(wy1,wy1+.28,5)):
    for i in range(n):
        o=lathe('ring',[(.0165+.0025*math.cos(q),.0025*math.sin(q)) for q in [k*math.pi/4 for k in range(9)]],'black',(xr,a+(b-a)*i/(n-1),zr-.006),20); o.rotation_euler=(math.pi/2,0,R.uniform(-.2,.2))
# rug: slightly turned, wavy, with fringe
def rug(cx,cy,w,d,rot):
    nx,ny=90,60; vs=[]; 
    f=lambda x,y: .010+.0022*math.sin(x*5.1+1)*math.sin(y*4.3)+.012*max(0,1-math.hypot(x-w/2,y+d/2)/.22)**2
    for j in range(ny+1):
        for i in range(nx+1): x=(i/nx-.5)*w; y=(j/ny-.5)*d; e=.006*math.sin(y*7) if i in(0,nx) else 0; vs.append((x+e,y,f(x,y)))
    fs=[(j*(nx+1)+i,j*(nx+1)+i+1,(j+1)*(nx+1)+i+1,(j+1)*(nx+1)+i) for j in range(ny) for i in range(nx)]
    base=len(vs); 
    me=bpy.data.meshes.new('rug'); me.from_pydata(vs,[],fs); uv=me.uv_layers.new(name='UVMap')
    for l in me.loops: j,i=divmod(l.vertex_index,nx+1); uv.data[l.index].uv=(i/nx,j/ny)
    o=obj('rug',me,'rug',(cx,cy,0),(0,0,rot)); smooth(o,180)
    vs=[];fs=[]
    for s in(-1,1):
        n=130
        for k in range(n):
            y=(k/(n-1)-.5)*d*.99; a=R.uniform(-.012,.012); L=R.uniform(.045,.065); b=len(vs); z=.008
            vs+=[(s*w/2,y-.0035,z),(s*w/2,y+.0035,z),(s*(w/2+L*.5),y+a*.4+.003,.006),(s*(w/2+L*.5),y+a*.4-.003,.006),(s*(w/2+L),y+a+.002,.002),(s*(w/2+L),y+a-.002,.002)]
            fs+=[(b,b+1,b+2,b+3),(b+3,b+2,b+4,b+5)] if s<0 else [(b+3,b+2,b+1,b),(b+5,b+4,b+2,b+3)]
    me=bpy.data.meshes.new('fringe'); me.from_pydata(vs,[],fs); me.uv_layers.new(name='UVMap'); 
    for p in me.polygons:
        if p.normal.z<0: p.flip()
    obj('fringe',me,'fringe',(cx,cy,0),(0,0,rot))
rug(.12,.42,2.55,1.72,3)

# ---------- furniture
TX,TY=.12,.55; TZ=.80*.955
scan('wooden_table_02',(TX,TY,.012),2,(1.12,1.12,.955)); TZ+=.012
scan('painted_wooden_chair_02',(-.70,.42,.012),-78+180,.80)      # turned a little away, as if someone got up
scan('painted_wooden_chair_02',(.42,1.22,.010),187+180,.80)
SX=X0+.045+.19; SY=1.42; scan('wooden_bookshelf_worn',(SX,SY,0),90,(.86,.62,.95))
BX,BY=.98,Y1-.034-.28*.92; scan('WoodenTable_03',(BX,BY,0),0,(1.08,.92,.96)); BZ=.83*.96
scan('ArmChair_01',(2.0,2.05,0),-38,.95)
p=scan('throw_pillows_01',(1.96,2.03,.47),-30,.72,only=['throw_pillows_01_pillow02'],tilt=(-14,0))
scan('wooden_stool_01',(-1.62,-.62,0),20,1.0)
# ---------- walls
def hang(f,x,z,s,m='back',tilt=0,y=None):
    if m=='back': return scan(f,(x,Y1-.002,z),0,s,tilt=(0,tilt))
    return scan(f,(X1-.002,y,z),-90,s)
hang('fancy_picture_frame_01',.72,1.62,1.35,tilt=.5); hang('hanging_picture_frame_03',1.42,1.66,.95); hang('fancy_picture_frame_02',0,1.62,.80,'right',y=1.72)
# ---------- table
scan('binder_notebook',(-.10,.33,TZ),14,1.0,only=['binder_notebook'])
tea=lambda n,l,r,s=1:scan('tea_set_01',l,r,s,only=n if isinstance(n,list) else [n])
tea('tea_set_01_teapot_01',(.30,.78,TZ),205); 
o=tea('tea_set_01_saucer_circular_03',(.14,.40,TZ),0); o=tea('tea_set_01_cup_small_01',(.14,.40,TZ+.010),130)
scan('wooden_bowl_02',(-.20,.74,TZ),0,1.75)
for (x,y,z,r,t) in((-.235,.715,.045,20,8),(-.165,.735,.047,100,-10),(-.205,.785,.050,200,14)): scan('food_apple_01',(x,y,TZ+z),r,.78,tilt=(t,t/2))
scan('lemon',(-.02,.72,TZ+.036),40,.9,tilt=(80,0))
box('letter',(.148,.21,.0008),(.40,.36,TZ+.001),'paper',0,(0,0,-22)); box('letter',(.148,.21,.0008),(.42,.35,TZ+.0022),'paper',0,(0,0,-9))
tube('pencil',[(-.02,.235,TZ+.004),(.07,.215,TZ+.004)],.0036,flat('pencil',(.45,.28,.05),.5))
# lamp: a painted vase as base, brass neck, linen shade
LX,LY=.55,.66; ls=.62; scan('antique_ceramic_vase_01',(LX,LY,TZ),0,ls); zt=TZ+.44*ls
lathe('neck',[(.001,-.002),(.045,-.002),(.045,.006),(.018,.012),(.009,.02),(.009,.10),(.001,.10)],'brass',(LX,LY,zt),28)
lathe('lampshade',[(.150-.052*k/14,.05+.20*k/14) for k in range(15)],'shade',(LX,LY,zt),72)
lathe('bulb',[(.001,.10),(.014,.10),(.016,.115),(.028,.14),(.030,.16),(.022,.18),(.001,.19)],flat('bulb',(1,.75,.45),.4,0,60),(LX,LY,zt),20)
tube('flex',[(LX+.05,LY+.02,TZ+.004),(LX+.10,LY+.10,TZ+.004),(LX+.125,LY+.02,TZ-.02),(LX+.14,LY+.05,.40),(LX+.13,LY+.12,.03),(1.05,1.35,.012),(1.45,2.2,.008),(1.66,2.90,.01)],.0032,'cable',14)
# ---------- sideboard
scan('potted_plant_02',(BX+.42,BY-.02,BZ),70,.68); scan('ceramic_vase_04',(BX-.52,BY+.05,BZ),35,.88); scan('brass_vase_03',(BX-.33,BY+.02,BZ),0,1.0)
scan('standing_picture_frame_02',(BX-.06,BY+.05,BZ),-108,.95)
# ---------- floor, stool, sill
scan('wicker_basket_01',(-.55,2.68,0),12,1.45); scan('ceramic_vase_02',(-1.18,2.66,0),0,1.35)
scan('ceramic_vase_02',(X0-.06,-.80,wz0+.013),0,.42)
# ---------- books
def book(w,h,d,m,loc,rot):
    """w thickness, d depth, h height; spine to -y."""
    bm=bmesh.new(); t=.0025; parts=[]
    root=Matrix.Translation(loc)@Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
    for n,sz,l,mt,bv in (('cover',(t,d,h),(-w/2+t/2,0,h/2),m,.001),('cover',(t,d,h),(w/2-t/2,0,h/2),m,.001),('spine',(w,t*1.6,h),(0,-d/2,h/2),m,.0018),('pages',(w-2*t,d-.008,h-.008),(0,.001,h/2),'page',0)):
        o=box('book_'+n,sz,(0,0,0),mt,bv,seg=1); o.matrix_world=root@Matrix.Translation(l); parts.append(o)
    return parts
shelf=next(me for n,me in CACHE['wooden_bookshelf_worn']); area={}
for p in shelf.polygons:
    if p.normal.z>.95: k=round(p.center.z,2); area[k]=area.get(k,0)+p.area
lv=sorted(k for k,a in area.items() if a>.25); print('SHELVES',lv,{k:round(a,2) for k,a in area.items() if a>.1})
def row(z,y0,y1,maxh,seed):
    r=random.Random(seed); y=y0
    while y<y1:
        if r.random()<.035: y+=r.uniform(.02,.06); continue
        w=r.uniform(.016,.048); h=r.uniform(.6,.93)*maxh; d=r.uniform(.12,.17); lean=r.uniform(6,13) if r.random()<.10 else r.uniform(-.7,.7)
        if y+w>y1: break
        off=math.sin(math.radians(max(lean,0)))*h; m=r.choice(BOOK)
        book(w,h,d,m,(SX-.01+r.uniform(-.018,.01),y+w/2+.001,z),(lean,0,90)); y+=w+.0015+(off if lean>3 else 0)
def stack(x,y,z,n,seed,rot=0):
    r=random.Random(seed)
    for i in range(n):
        w=r.uniform(.018,.04); h=r.uniform(.19,.25); d=r.uniform(.13,.17); a=rot+r.uniform(-12,12)
        book(w,h,d,r.choice(BOOK),(x-math.cos(math.radians(a))*0-(h/2)*math.cos(math.radians(a)),y-(h/2)*math.sin(math.radians(a)),z+w/2),(0,90,a)); z+=w+.0006
    return z
sz=[k*.95 for k in lv]; print('levels',sz)
globals().update(sz=sz)
a,b=SY-.52,SY+.52
inner=[z for z in sz if .08<z<1.9*.95]
for i,z in enumerate(inner):
    gap=((inner+[2.0*.95])[i+1]-z)-.03; mh=min(.27,gap*.93)
    if i==0: row(z,a,b-.35,mh,20); stack(SX,b-.15,z,3,4,90)
    elif i==1: row(z,a+.02,b,mh,21)
    elif i==2:
        s=min(1,mh/.235); scan('book_encyclopedia_set_01',(SX-.005,a+.03,z),90,s); row(z,a+.62,b-.1,mh,31)
    elif i==3: row(z,a,b-.38,mh,22); scan('ceramic_vase_02',(SX,b-.17,z),0,min(.62,mh/.31))
    elif i==4: row(z,a+.32,b,mh,33); stack(SX,a+.14,z,4,9,90)
    else: row(z,a,a+.62,mh,24+i); stack(SX,b-.17,z,3,40+i,90)
book(.028,.21,.145,BOOK[3],(1.86,1.80,.475),(0,90,-60)); book(.034,.23,.15,BOOK[7],(X0+.20,.36,0) and (-1.02,-.02,.03),(0,90,25))
zt=stack(-1.60,-.62,.445,3,5,40); tea(['tea_set_01_cup_small_02'],(-1.58,-.60,zt),60)
box('switch',(.012,.08,.08),(X1-.006,.98,1.18),'white',.004); box('switch',(.010,.03,.045),(X1-.014,.98,1.18),'white',.003,(0,4,0))

# ---------- light
sun=bpy.data.lights.new('Sun','SUN'); so=bpy.data.objects.new('Sun',sun); scene.collection.objects.link(so); sun.angle=math.radians(.6); sun.energy=20.0; sun.color=(1,.86,.68)
SD=Vector((.80,.30,-.50)).normalized(); so.rotation_euler=SD.to_track_quat('-Z','Y').to_euler(); scene['sun_dir']=list(SD)
w=bpy.data.worlds.new('w'); scene.world=w; w.use_nodes=True; N=w.node_tree.nodes; L=w.node_tree.links; e=N.new('ShaderNodeTexEnvironment'); e.image=bpy.data.images.load(f'{S}/sky.hdr'); mp=N.new('ShaderNodeMapping'); tc=N.new('ShaderNodeTexCoord'); L.new(tc.outputs['Generated'],mp.inputs[0]); L.new(mp.outputs[0],e.inputs[0]); L.new(e.outputs[0],N['Background'].inputs[0]); N['Background'].inputs[1].default_value=7.0; mp.inputs['Rotation'].default_value=(0,0,math.radians(139.4)); scene['sky_rot']=139.4
ar=bpy.data.lights.new('Portal','AREA'); ao=bpy.data.objects.new('Portal',ar); scene.collection.objects.link(ao); ar.shape='RECTANGLE'; ar.size=ww; ar.size_y=wh; ar.cycles.is_portal=True; ao.location=(X0-.30,cy,cz); ao.rotation_euler=Vector((1,0,0)).to_track_quat('-Z','Z').to_euler()
la=bpy.data.lights.new('Lamp','POINT'); lo=bpy.data.objects.new('Lamp',la); scene.collection.objects.link(lo); la.energy=42; la.color=(1,.66,.36); la.shadow_soft_size=.03; lo.location=(LX,LY,TZ+.44*ls+.15)
bpy.data.materials['shade'].node_tree.nodes['Principled BSDF'].inputs['Transmission Weight'].default_value=0
# lamp shade lets light through
nt=bpy.data.materials['shade'].node_tree; pb=nt.nodes['Principled BSDF']; tr=nt.nodes.new('ShaderNodeBsdfTranslucent'); mx=nt.nodes.new('ShaderNodeMixShader'); mx.inputs[0].default_value=.45; tr.inputs[0].default_value=(1,.80,.55,1); nt.links.new(pb.outputs[0],mx.inputs[1]); nt.links.new(tr.outputs[0],mx.inputs[2]); nt.links.new(mx.outputs[0],nt.nodes['Material Output'].inputs[0])
nt=bpy.data.materials['linen'].node_tree; pb=nt.nodes['Principled BSDF']; tr=nt.nodes.new('ShaderNodeBsdfTranslucent'); mx=nt.nodes.new('ShaderNodeMixShader'); mx.inputs[0].default_value=.35; tr.inputs[0].default_value=(.9,.84,.72,1); nt.links.new(pb.outputs[0],mx.inputs[1]); nt.links.new(tr.outputs[0],mx.inputs[2]); nt.links.new(mx.outputs[0],nt.nodes['Material Output'].inputs[0])
cam=bpy.data.cameras.new('cam'); co=bpy.data.objects.new('cam',cam); scene.collection.objects.link(co); co.location=(1.62,-2.42,1.52); yaw,pit=29,-7; co.rotation_euler=(math.radians(90+pit),0,math.radians(yaw)); cam.sensor_fit='VERTICAL'; cam.angle=math.radians(59); cam.clip_start=.03; scene.camera=co
scene.render.engine='CYCLES'; scene.cycles.device='CPU'; scene.view_settings.view_transform='AgX'; scene.view_settings.exposure=1.5
scene.render.resolution_x=1600; scene.render.resolution_y=900
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath('room.blend')); print('TRIS',sum(len(p.vertices)-2 for o in scene.objects if o.type=='MESH' for p in o.data.polygons),'OBJ',len(scene.objects))
