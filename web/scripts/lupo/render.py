# Lupo the wolf cub, the bank's mascot: the whole model is this file. Blender builds him, grows his fur strand by strand
# (numpy → hair curves, so every hair knows its own direction, length and colour) and renders him in layers for the site and the app.
#   blender -b --factory-startup -P render.py -- '{"out":"<folder>","res":1680,"spp":96,"pose":"hero","layers":["head"]}'
# pose hero | coin | hide, layer "grip" for the paw over a card, "gear":[…] for the wardrobe, "layers":["grin"] with "grin":0..1 for the
# laugh, "light":"dusk" for the evening set. Then pack.py and gear.py turn the layers into webp.
import bpy, bmesh, sys, os, math, json, time
import numpy as np
from mathutils import Vector, Matrix, kdtree
from bpy_extras.object_utils import world_to_camera_view as wcv
A=json.loads(sys.argv[sys.argv.index('--')+1])
MARK=os.path.join(os.path.dirname(os.path.abspath(__file__)),'mark.svg')   # the bank's mark for the coin and the medal
OUT=A['out']; RES=A.get('res',500); SPP=A.get('spp',48); POSE=A.get('pose','hero'); DUSK=A.get('light')=='dusk'
gaze=A.get('gaze',[0,0]); lid=A.get('lid',48); wave=A.get('wave',0); layer=A.get('layer','all'); Q=A.get('q',1.0); GRIN=A.get('grin',0)
bpy.ops.wm.read_factory_settings(use_empty=True)
S=bpy.context.scene; S.render.engine='CYCLES'
p=bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type='METAL'; p.get_devices()
for d in p.devices: d.use=d.type!='CPU'
S.cycles.device='GPU'; S.cycles.samples=SPP; S.cycles.use_denoising=True; S.cycles.seed=3; S.cycles.use_adaptive_sampling=True; S.cycles.adaptive_threshold=.012
S.cycles.max_bounces=12; S.cycles.diffuse_bounces=3; S.cycles.glossy_bounces=6; S.cycles.transmission_bounces=10; S.cycles.transparent_max_bounces=16
S.cycles.denoising_prefilter='ACCURATE'; S.cycles.sample_clamp_indirect=6
S.render.film_transparent=True; S.view_settings.view_transform='Khronos PBR Neutral'; S.cycles_curves.shape='RIBBONS'; S.cycles_curves.subdivisions=2
def lin(h):
    h=h.lstrip('#'); c=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    return [x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in c]
CREAM,SAND,OLIVE,DARK,LIME=lin('#fff6e2'),lin('#d8cba6'),lin('#69704f'),lin('#3a4231'),lin('#c4dc2e')
ss=lambda a,b,x:(lambda t:t*t*(3-2*t))(max(0,min(1,(x-a)/(b-a))))
# the same for whole arrays
SS=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
def MIX(a,b,t): a,b=np.asarray(a,float),np.asarray(b,float); return a+(b-a)*np.asarray(t)[...,None]
def unit(v): return v/np.maximum(1e-9,np.linalg.norm(v,axis=-1,keepdims=True))
def noise(P,f,seed=0):
    q=np.asarray(P,float)*f+seed*7.13; i=np.floor(q).astype(np.int64); t=q-i; t=t*t*(3-2*t); out=0
    def h(a,b,c):
        n=(a*374761393+b*668265263+c*1440662683+seed*974634777)&0xffffffff; n=((n^(n>>13))*1274126177)&0xffffffff; return ((n^(n>>16))&0xffff)/32767.5-1
    for a in (0,1):
        for b in (0,1):
            for c in (0,1): out=out+h(i[...,0]+a,i[...,1]+b,i[...,2]+c)*(t[...,0] if a else 1-t[...,0])*(t[...,1] if b else 1-t[...,1])*(t[...,2] if c else 1-t[...,2])
    return out
def link(o): S.collection.objects.link(o); return o
def activate(o): bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
def blob(name,parts,vox=.035,smooth=14):
    obs=[]
    for c,r,rot in parts:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=40,ring_count=24,radius=1)
        o=bpy.context.object; o.matrix_world=Matrix.Translation(c)@Matrix.Rotation(rot[2],4,'Z')@Matrix.Rotation(rot[1],4,'Y')@Matrix.Rotation(rot[0],4,'X')@Matrix.Diagonal((*r,1)); obs.append(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs:o.select_set(True)
    bpy.context.view_layer.objects.active=obs[0]
    if len(obs)>1: bpy.ops.object.join()
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    o=bpy.context.object; o.name=name
    m=o.modifiers.new('r','REMESH'); m.mode='VOXEL'; m.voxel_size=vox
    s=o.modifiers.new('s','SMOOTH'); s.factor=.6; s.iterations=smooth
    for x in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=x.name)
    bpy.ops.object.shade_smooth(); return o
def tube(pts,rs,n=10):
    # chain of overlapping spheres along a smooth path
    out=[]
    for i in range(len(pts)-1):
        for k in range(n):
            t=k/n; P=[Vector(pts[max(0,min(len(pts)-1,j))]) for j in (i-1,i,i+1,i+2)]
            q=.5*((2*P[1])+(-P[0]+P[2])*t+(2*P[0]-5*P[1]+4*P[2]-P[3])*t*t+(-P[0]+3*P[1]-3*P[2]+P[3])*t**3)
            r=rs[i]+(rs[i+1]-rs[i])*t; out.append((q,(r,r,r),(0,0,0)))
    r=rs[-1]; out.append((Vector(pts[-1]),(r,r,r),(0,0,0))); return out
def mat_plain(name,col,rough=.4,coat=0,metal=0,sss=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value=(*col,1); b.inputs['Roughness'].default_value=rough; b.inputs['Coat Weight'].default_value=coat; b.inputs['Coat Roughness'].default_value=.05; b.inputs['Metallic'].default_value=metal; b.inputs['Subsurface Weight'].default_value=sss
    return m
def bumpy(m,scale,strength,dist=.01,kind='ShaderNodeTexNoise'):
    n=m.node_tree; b=n.nodes['Principled BSDF']; tc=n.nodes.new('ShaderNodeTexCoord'); tx=n.nodes.new(kind); tx.inputs['Scale'].default_value=scale; n.links.new(tc.outputs['Object'],tx.inputs['Vector'])
    bu=n.nodes.new('ShaderNodeBump'); bu.inputs['Strength'].default_value=strength; bu.inputs['Distance'].default_value=dist; n.links.new(tx.outputs[0],bu.inputs['Height']); n.links.new(bu.outputs[0],b.inputs['Normal']); return m
def mat_skin():
    m=bpy.data.materials.new('skin'); m.use_nodes=True; n=m.node_tree; b=n.nodes['Principled BSDF']; a=n.nodes.new('ShaderNodeAttribute'); a.attribute_name='Col'
    n.links.new(a.outputs['Color'],b.inputs['Base Color']); b.inputs['Roughness'].default_value=.85; b.inputs['Specular IOR Level'].default_value=.15; return m
def mat_fur():
    # a hair is darker at the root and lighter at the tip: that is what gives fur its depth
    m=bpy.data.materials.new('fur'); m.use_nodes=True; n=m.node_tree; n.nodes.clear(); k=n.links.new; out=n.nodes.new('ShaderNodeOutputMaterial')
    a=n.nodes.new('ShaderNodeAttribute'); a.attribute_name='Col'; hi=n.nodes.new('ShaderNodeHairInfo')
    mr=n.nodes.new('ShaderNodeMapRange'); mr.interpolation_type='SMOOTHSTEP'; k(hi.outputs['Intercept'],mr.inputs['Value'])
    for q,v in (('From Min',.0),('From Max',.75),('To Min',A.get('root',.62)),('To Max',1.0)): mr.inputs[q].default_value=v
    vm=n.nodes.new('ShaderNodeVectorMath'); vm.operation='SCALE'; k(a.outputs['Color'],vm.inputs[0]); k(mr.outputs[0],vm.inputs['Scale'])
    h=n.nodes.new('ShaderNodeBsdfHairPrincipled'); h.parametrization='COLOR'; k(vm.outputs[0],h.inputs['Color'])
    h.inputs['Roughness'].default_value=.36; h.inputs['Radial Roughness'].default_value=.62; h.inputs['Coat'].default_value=.12
    d=n.nodes.new('ShaderNodeBsdfDiffuse'); k(vm.outputs[0],d.inputs['Color']); mx=n.nodes.new('ShaderNodeMixShader'); mx.inputs[0].default_value=A.get('dif',.42)
    k(h.outputs[0],mx.inputs[1]); k(d.outputs[0],mx.inputs[2]); k(mx.outputs[0],out.inputs['Surface']); return m
SKIN,FUR=mat_skin(),mat_fur(); COAT={}
def fur(o,N,L,col,length,dens,flow,lift=.42,r=.0036,clump=.45,csize=34,jit=.20,wild=.30,seed=1,keys=6,skin=.8):
    """Grows N strands on the mesh o. col/length/dens take (points, normals) and flow gives the way the fur lies; every strand leaves the
    skin at `lift`, then lies down along the flow; neighbours gather into locks (clump, csize) and stray a little (jit, wild)."""
    g=np.random.default_rng(seed); me=o.data; me.calc_loop_triangles(); nv=len(me.vertices)
    V=np.empty(nv*3,np.float32); me.vertices.foreach_get('co',V); V=V.reshape(-1,3).astype(float); VN=np.empty(nv*3,np.float32); me.vertices.foreach_get('normal',VN); VN=VN.reshape(-1,3).astype(float)
    T=np.empty(len(me.loop_triangles)*3,np.int32); me.loop_triangles.foreach_get('vertices',T); T=T.reshape(-1,3)
    a,b,c=V[T[:,0]],V[T[:,1]],V[T[:,2]]; ar=np.linalg.norm(np.cross(b-a,c-a),axis=1)/2; dv=np.clip(dens(V,VN),0,None); dt=dv[T].max(1); w=ar*dt
    N=int(N*Q); i=g.choice(len(T),N,p=w/w.sum()); u=g.random((N,2)); f=u.sum(1)>1; u[f]=1-u[f]; W=np.stack([1-u.sum(1),u[:,0],u[:,1]],1)
    P=(V[T[i]]*W[...,None]).sum(1); Nn=unit((VN[T[i]]*W[...,None]).sum(1)); keep=g.random(N)<dens(P,Nn)/np.maximum(dt[i],1e-6); P,Nn=P[keep],Nn[keep]; N=len(P)
    l=L*np.clip(length(P,Nn),.02,None)*(.70+.45*g.random(N)); l[g.random(N)<.05]*=1.22
    D=unit(flow(P,Nn)); D=D+wild*np.stack([noise(P,3.1,s) for s in (1,2,3)],1)+jit*g.normal(size=(N,3)); t=unit(D-(D*Nn).sum(1,keepdims=True)*Nn)
    li=np.clip(lift*(1+.35*g.normal(size=N)),.08,1.2)[:,None]; a0=unit(Nn*li+t*(1.05-li*.6)); a1=unit(t+Nn*li*.25+np.array([0,0,-.22]))
    s=np.linspace(0,1,keys); X=P[:,None]+l[:,None,None]*(a0[:,None]*(s-.5*s*s)[None,:,None]+a1[:,None]*(.5*s*s)[None,:,None])
    if clump:
        M=max(1,N//csize); ci=g.choice(N,M,replace=False); kd=kdtree.KDTree(M)
        for j,q in enumerate(P[ci]): kd.insert(q,j)
        kd.balance(); near=np.fromiter((kd.find(q)[1] for q in P),np.int64,N); k=(clump*(.45+.9*g.random(M)))[near]; k=np.clip(k,0,.95)
        C=X[ci][near]; base=P[ci][near]; m=(k[:,None]*s[None,:]**1.3)[...,None]; X=X+(C-base[:,None]*0-X)*m
    R=r*(1-.88*s[None,:]**1.6)*(.75+.5*g.random((N,1)))
    K=col(P,Nn)*(.86+.28*g.random((N,1)))*(1+.10*noise(P,5,9))[:,None]; K=np.clip(K,0,1)
    hc=bpy.data.hair_curves.new(o.name+'-fur'); hc.add_curves([keys]*N)
    hc.attributes['position'].data.foreach_set('vector',X.astype(np.float32).ravel())
    at=hc.attributes.get('radius') or hc.attributes.new('radius','FLOAT','POINT'); at.data.foreach_set('value',R.astype(np.float32).ravel())
    at=hc.attributes.new('Col','FLOAT_COLOR','CURVE'); at.data.foreach_set('color',np.concatenate([K,np.ones((N,1))],1).astype(np.float32).ravel())
    hc.materials.append(FUR); h=link(bpy.data.objects.new(o.name+'-fur',hc)); h.parent=o
    if not me.color_attributes.get('Col'):
        ca=me.color_attributes.new(name='Col',type='FLOAT_COLOR',domain='POINT'); ca.data.foreach_set('color',np.concatenate([np.clip(col(V,VN)*skin,0,1),np.ones((nv,1))],1).astype(np.float32).ravel()); me.materials.append(SKIN)
    COAT.setdefault(o,[]).append(h); return h
# ── head ──
EX,EY,EZ,ER=.405,-.590,.085,.285
NOSE=np.array([0,-1.30,-.27])
def head():
    G=GRIN
    return blob('head',[((0,.06,.13),(1.03,.90,.83),(0,0,0)),((0,-.26,.30),(.74,.56,.48),(0,0,0)),
      ((-.54,-.14,-.21),(.45,.48,.40),(0,0,0)),((.54,-.14,-.21),(.45,.48,.40),(0,0,0)),((-.36,-.48,-.27),(.33,.34,.25),(0,0,0)),((.36,-.48,-.27),(.33,.34,.25),(0,0,0)),
      ((0,-.66,-.12),(.27,.40,.24),(.35,0,0)),((0,-.86,-.36),(.41,.40,.26),(0,0,0)),((-.155,-1.02,-.40),(.225,.245,.185),(0,0,0)),((.155,-1.02,-.40),(.225,.245,.185),(0,0,0)),
      ((0,-.84,-.57-.20*G),(.27,.32,.17),(0,0,0)),((0,-.45,-.54-.08*G),(.54,.46,.25),(0,0,0))],vox=.024,smooth=9)
def facemask(P):
    # the light mask of a wolf: brows, cheeks, muzzle; a dark cap with a wedge that runs down the bridge of the nose
    x=np.abs(P[:,0]); z=P[:,2]; y=P[:,1]; n=noise(P,6,4)*.035+noise(P,17,5)*.02
    brow=.40+.085*np.sin(np.clip(x/.82,0,1)*math.pi)-.36*np.clip(1-x/.19,0,None)**.9
    m=SS(brow+.075,brow-.075,z+n)*SS(.30,-.20,y); side=SS(1.02,.76,x-.12*SS(.1,-.6,z)+n)
    return np.clip(m*np.maximum(side,SS(-.12,-.45,z)),0,1)
def hcol(P,N):
    m=facemask(P); x=np.abs(P[:,0]); z=P[:,2]; y=P[:,1]
    c=MIX(OLIVE,SAND,SS(.06,.50,m)); c=MIX(c,CREAM,SS(.42,.95,m))
    c=MIX(c,DARK,.60*(1-m)*SS(.45,.95,z)*SS(.75,.1,x))                    # darker crown
    c=MIX(c,SAND,.55*SS(.15,.02,x)*SS(-.02,-.16,z)*SS(-.95,-.70,y)*m)     # the bridge
    c=MIX(c,SAND,.50*SS(-.62,-.86,z)*m)                                   # under the chin
    return c
def mat_eye():
    # глаз: мягкий зрачок, радужка с волокнами, тёмный лимб, свет, собранный роговицей на стороне против лампы
    m=bpy.data.materials.new('eye'); m.use_nodes=True; n=m.node_tree; b=n.nodes['Principled BSDF']; k=n.links.new
    def mt(op,x,y=None,z=None):
        q=n.nodes.new('ShaderNodeMath'); q.operation=op
        for i,v in enumerate((x,y,z)):
            if v is None: continue
            if isinstance(v,(int,float)): q.inputs[i].default_value=v
            else: k(v,q.inputs[i])
        return q.outputs[0]
    def sm(v,a,c):
        q=n.nodes.new('ShaderNodeMapRange'); q.interpolation_type='SMOOTHSTEP'; k(v,q.inputs['Value']); q.inputs['From Min'].default_value=a; q.inputs['From Max'].default_value=c; return q.outputs[0]
    tc=n.nodes.new('ShaderNodeTexCoord'); nm=n.nodes.new('ShaderNodeVectorMath'); nm.operation='NORMALIZE'; k(tc.outputs['Object'],nm.inputs[0]); sp=n.nodes.new('ShaderNodeSeparateXYZ'); k(nm.outputs[0],sp.inputs[0]); X,Y,Z=sp.outputs
    r=mt('MULTIPLY',mt('ARCCOSINE',mt('MULTIPLY',Y,-1)),A.get('iris',.80)); rho=mt('MAXIMUM',mt('SQRT',mt('ADD',mt('MULTIPLY',X,X),mt('MULTIPLY',Z,Z))),1e-4); ux,uz=mt('DIVIDE',X,rho),mt('DIVIDE',Z,rho)
    def fibre(f,stretch,scale,seed):
        c=n.nodes.new('ShaderNodeCombineXYZ'); k(mt('MULTIPLY',ux,f),c.inputs[0]); k(mt('ADD',mt('MULTIPLY',r,stretch),seed),c.inputs[1]); k(mt('MULTIPLY',uz,f),c.inputs[2])
        q=n.nodes.new('ShaderNodeTexNoise'); q.inputs['Scale'].default_value=scale; q.inputs['Detail'].default_value=5; q.inputs['Roughness'].default_value=.62; k(c.outputs[0],q.inputs['Vector']); return q.outputs[0]
    P0,P1,I1=.37,.415,.735;   # the pattern is drawn for a small iris and widened: a cub has little white
    rag=mt('ADD',r,mt('MULTIPLY',mt('SUBTRACT',fibre(3,.4,2.4,3),.5),.05))
    ramp=n.nodes.new('ShaderNodeValToRGB'); e=ramp.color_ramp.elements; e[0].position=0; e[0].color=(.002,.003,.002,1); e[1].position=P0; e[1].color=(.002,.003,.002,1)
    for q,c in ((P1,'#4a5a0c'),(.50,'#8fa51a'),(.57,'#b4cb28'),(.645,'#86a018'),(.69,'#425010'),(I1-.012,'#1f2712'),(I1+.012,'#2a2f20'),(I1+.05,'#e9e6da'),(.98,'#ece8da')): x=e.new(q); x.color=(*lin(c),1)
    k(rag,ramp.inputs[0])
    iris=mt('MULTIPLY',sm(r,P0+.01,P1+.03),sm(r,I1,I1-.06))
    f=mt('ADD',mt('MULTIPLY',sm(fibre(4,.7,3.2,0),.30,.72),.65),mt('MULTIPLY',sm(fibre(9,.9,4.0,7),.32,.70),.45))
    gain=mt('ADD',mt('MULTIPLY',iris,mt('ADD',mt('MULTIPLY',f,.95),-.42)),1)
    side=sm(mt('ADD',mt('MULTIPLY',ux,.50),mt('MULTIPLY',uz,-.866)),-.35,1.0); ca=mt('MULTIPLY',mt('MULTIPLY',iris,side),mt('ADD',mt('MULTIPLY',f,.55),.45))
    shade=mt('SUBTRACT',1,mt('MULTIPLY',sm(Z,-.02,.62),.62))   # тень века сверху
    mul=n.nodes.new('ShaderNodeVectorMath'); mul.operation='SCALE'; k(ramp.outputs[0],mul.inputs[0]); k(mt('MULTIPLY',gain,shade),mul.inputs['Scale'])
    mx=n.nodes.new('ShaderNodeMix'); mx.data_type='RGBA'; k(mt('MULTIPLY',ca,.72),mx.inputs['Factor']); cs=[i for i in mx.inputs if i.type=='RGBA']; k(mul.outputs[0],cs[0]); cs[1].default_value=(*lin('#eef56a'),1)
    out=[o for o in mx.outputs if o.type=='RGBA'][0]; k(out,b.inputs['Base Color']); k(out,b.inputs['Emission Color']); k(mt('MULTIPLY',mt('ADD',mt('MULTIPLY',iris,.10),mt('MULTIPLY',ca,.34)),1),b.inputs['Emission Strength'])
    b.inputs['Roughness'].default_value=.35; b.inputs['Specular IOR Level'].default_value=.3; b.inputs['Coat Weight'].default_value=1; b.inputs['Coat Roughness'].default_value=.015; b.inputs['Coat IOR'].default_value=1.55; return m
def lash_line(s,up):
    # the dark rim of the lid: the eye reads on a light face; thicker towards the outer corner
    R=ER*(1.085 if up else 1.03); cu=bpy.data.curves.new('m','CURVE'); cu.dimensions='3D'; cu.bevel_depth=.0125 if up else .0060; cu.bevel_resolution=5; cu.use_fill_caps=True; sp=cu.splines.new('BEZIER'); n=13; sp.bezier_points.add(n-1)
    for i,bp in enumerate(sp.bezier_points):
        t=(i/(n-1)*2-1); o=t*s; az=math.radians((74 if o>0 else 70)*t)
        bp.co=(R*math.sin(az),(-R if up else R)*math.cos(az),.002); bp.radius=(.70+.45*ss(-1,.4,o))*(1-.8*ss(.55,1,abs(t))); bp.handle_left_type=bp.handle_right_type='AUTO'
    q=link(bpy.data.objects.new('m',cu)); cu.materials.append(mat_plain('lash',lin('#20241a' if up else '#9a8a6c'),.45,.2)); return q
LOW_=A.get('low',55)
GRP={}; EYES=[]; LIDS=[]; SHUT=[]; ARCS={'blink':[],'happy':[]}
def socket(H):
    # the skin steps back behind the eye: the iris stays round whatever he looks at
    for v in H.data.vertices:
        for s in (-1,1):
            q=math.hypot(v.co.x-s*EX,v.co.z-EZ)
            if v.co.y<EY+.25 and q<ER*1.20: t=ss(ER*1.20,ER*1.0,q); v.co.y=max(v.co.y,v.co.y+(EY-.06-v.co.y)*t)
    H.data.update()
def seg(P,Q_):
    """distance from each point to the nearest of the points Q_"""
    d=np.full(len(P),9.); Q_=np.asarray([tuple(q) for q in Q_],float)
    for i in range(0,len(Q_),24): d=np.minimum(d,np.linalg.norm(P[:,None]-Q_[None,i:i+24],axis=2).min(1))
    return d
def capcolor(P,N): return MIX(MIX(lin('#5d6146'),SAND,SS(.03,.16,P[:,2]/ER)),CREAM,SS(.16,.55,P[:,2]/ER))
def build():
    H=head(); socket(H); bpy.context.view_layer.update()
    def hit(x,z):
        ok,loc,n,_=H.ray_cast(Vector((x,-4,z)),Vector((0,1,0))); return loc if ok else Vector((x,-.8,z))
    nose_z=-.235; ny=hit(0,nose_z).y
    # the mouth: a line down from the nose and a wide sly smile that climbs the cheeks
    pts=[(-.52,-.375),(-.45,-.455),(-.345,-.520),(-.22,-.560),(-.10,-.555),(0,-.492),(.10,-.555),(.22,-.560),(.355,-.512),(.475,-.430),(.555,-.330)]
    if not GRIN: pts=[(-.365,-.505)]+pts[3:]
    if GRIN: pts=[(x*(1+.07*GRIN*abs(x)*2),z+.07*GRIN*max(0,abs(x)-.2)) for x,z in pts]
    def curve(P,n=8,sink=.004):
        Q=[]
        for i in range(len(P)-1):
            a,b,c,d=[P[max(0,min(len(P)-1,j))] for j in (i-1,i,i+1,i+2)]
            for q in range(n):
                t=q/n; Q.append(tuple(.5*((2*b[j])+(c[j]-a[j])*t+(2*a[j]-5*b[j]+4*c[j]-d[j])*t*t+(3*b[j]-a[j]-3*c[j]+d[j])*t**3) for j in (0,1)))
        Q.append(P[-1]); L=[hit(x,z) for x,z in Q]; Y=[v.y for v in L]; L=[Vector((v.x,min(Y[max(0,i-7):i+8]),v.z)) for i,v in enumerate(L)]   # from the muzzle to the cheek in one sweep
        for _ in range(60): L=[L[0]]+[Vector((v.x,(u.y+2*v.y+w.y)/4,v.z)) for u,v,w in zip(L,L[1:],L[2:])]+[L[-1]]
        return [Vector((v.x,min(v.y,h.y)-sink-.016*ss(.18,.34,abs(v.x)),v.z)) for v,h in zip(L,[hit(x,z) for x,z in Q])]
    ML=curve(pts); line=[hit(0,z)+Vector((0,-.004,0)) for z in (-.33,-.38,-.44,-.492)]; dense=list(ML)+line
    eyes=[Vector((s*EX,EY,EZ)) for s in (-1,1)]
    inner=lambda x,z:0
    if GRIN:
        X0,X1=pts[0][0],pts[-1][0]
        def zu(x):
            for (a,za),(b,zb) in zip(pts,pts[1:]):
                if a<=x<=b: return za+(zb-za)*(x-a)/(b-a)
            return pts[0][1] if x<X0 else pts[-1][1]
        def zl(x):
            u=max(-1,min(1,(x-(X0+X1)/2)/((X1-X0)/2))); e=pts[0][1]+(pts[-1][1]-pts[0][1])*(u+1)/2
            return min(zu(x),e-(e+.545)*(1-u*u)-GRIN*.37*(1-abs(u)**2.1)**.95)
        def inner(x,z):
            if not X0<x<X1: return 0
            a,b=zl(x),zu(x); v=(z-a)/max(1e-4,b-a); return max(0,4*v*(1-v))*ss(0,.12,b-a) if 0<v<1 else 0
        NU,NV=72,30; V=[]; F=[]
        for i in range(NU+1):
            x=X0+(X1-X0)*i/NU
            for j in range(NV+1):
                z=zl(x)+(zu(x)-zl(x))*j/NV; V.append(hit(x,z)+Vector((0,-.022+.32*inner(x,z)**.6,0)))
        for i in range(NU):
            for j in range(NV): q=i*(NV+1)+j; F.append((q,q+1,q+NV+2,q+NV+1))
        me=bpy.data.meshes.new('grin'); me.from_pydata(V,[],F); GR=link(bpy.data.objects.new('grin',me)); activate(GR); bpy.ops.object.shade_smooth(); GR.data.materials.append(mat_plain('gum',lin('#5b1f1d'),.45,.3))
        LOW=[hit(X0+(X1-X0)*i/14,zl(X0+(X1-X0)*i/14))+Vector((0,-.012,0)) for i in range(15)]
        for _ in range(3): LOW=[LOW[0]]+[Vector((b.x,(a.y+b.y*2+c.y)/4,b.z)) for a,b,c in zip(LOW,LOW[1:],LOW[2:])]+[LOW[-1]]
        for i in range(14):
            for k in range(6): dense.append(LOW[i].lerp(LOW[i+1],k/6))
        TG=[]
        zb=zl(.02); bpy.ops.mesh.primitive_uv_sphere_add(segments=48,ring_count=32,radius=1,location=hit(.02,zb+.10*GRIN)+Vector((0,.13+.07*GRIN,.005+.025*GRIN))); g=bpy.context.object; g.scale=(.235*GRIN**.5,.17,.115*GRIN); bpy.ops.object.shade_smooth(); g.data.materials.append(mat_plain('tongue',lin('#e8867a'),.35,.5,0,.1)); TG.append(g)
        for x in (-.235,.255):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=16,radius=1,location=hit(x,zu(x)-.035)+Vector((0,.012,0))); g=bpy.context.object; g.scale=(.040,.032,.075*GRIN**.5); bpy.ops.object.shade_smooth(); g.data.materials.append(mat_plain('fang',lin('#fffaf0'),.25,.6)); TG.append(g)
        for v in H.data.vertices:
            if v.co.y<-.2:
                k=inner(v.co.x,v.co.z)
                if k>0: v.co.y+=.09+.36*k**.6
                elif X0<v.co.x<X1 and zl(v.co.x)-.02<v.co.z<zu(v.co.x)+.012: v.co.y+=.03
    # the crease itself: the skin sinks along the smile, so the lips have a shape and not a drawn line
    if not GRIN:
        kd=kdtree.KDTree(len(dense)); [kd.insert(q,i) for i,q in enumerate(dense)]; kd.balance()
        for v in H.data.vertices:
            if v.co.y<-.3: d=kd.find(v.co)[2]; v.co-=v.normal*.030*ss(.075,.0,d)
        H.data.update()
    E=np.array([tuple(e) for e in eyes]); DN=np.array([tuple(q) for q in dense[::2]]); NZ=np.array([0,ny,nose_z])
    near=lambda P:np.minimum(*[np.linalg.norm(P-e,axis=1) for e in E])
    def flow(P,N):
        x,y,z=P.T; sx=np.tanh(x*6); F=unit(P-np.array([0,-1.05,-.20])); ch=SS(.38,.78,np.abs(x))*SS(.35,-.15,z)
        F=F+np.stack([sx*.70*ch,.15*ch,-.80*ch],1); mu=SS(-.60,-.90,y); F=F+np.stack([sx*.35*mu,.9*mu,-.10*mu],1); ch2=SS(-.50,-.72,z); F=F+np.stack([0*x,.2*ch2,-1.1*ch2],1)
        top=SS(.45,.9,z)*SS(.55,.2,np.abs(x)); F=F+np.stack([.25*top*np.sin(x*9),-.2*top,.6*top],1)
        for e in E: q=P-e; d=np.linalg.norm(q,axis=1); F=F+unit(q)*(1.6*SS(ER*1.75,ER*1.05,d))[:,None]
        return F
    def length(P,N):
        x,y,z=np.abs(P[:,0]),P[:,1],P[:,2]
        l=.52+.55*SS(.45,.9,z)*SS(.55,.1,x)+1.45*SS(.60,.95,x+.10*noise(P,4,2))*SS(.30,-.15,z)+.75*SS(-.45,-.80,z)*SS(-.95,-.35,y)
        l*=.16+.84*SS(ER*1.02,ER*1.95,near(P)); l*=.24+.76*SS(-1.0,-.45,y); l*=.30+.70*SS(.12,.55,np.linalg.norm(P-NZ,axis=1)); l*=.20+.80*SS(.0,.26,seg(P,DN)); return l
    def dens(P,N):
        d=np.where(near(P)<ER*1.0,0,1.)*np.where(np.linalg.norm((P-NZ)*[1,.8,1.05],axis=1)<.105,0,1)*SS(.016,.032+.030*SS(.18,.42,np.abs(P[:,0])),seg(P,DN))*(1+1.1*SS(-.2,-.8,P[:,1]))*(.10+.90*SS(.55,.15,P[:,1]))
        if GRIN: d=d*np.array([0 if y<-.1 and X0-.02<x<X1+.02 and zl(x)-.03<z<zu(x)+.012 else 1 for x,y,z in P])
        return d
    fur(H,A.get('nh',230000),.30,hcol,length,dens,flow,lift=.40,seed=1,clump=.42)
    parts=[H]+([GR]+TG if GRIN else [])
    # the eyes, and lids with fur of their own
    em=mat_eye()
    lidflow=lambda P,N:np.stack([P[:,0]*.9,0*P[:,0]+.2,0*P[:,0]+1],1)
    for s,c in zip((-1,1),eyes):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=96,ring_count=64,radius=ER,location=c); o=bpy.context.object; bpy.ops.object.shade_smooth(); o.data.materials.append(em)
        EYES.append((o,s)); o.rotation_euler=(math.radians(gaze[1]*24),0,math.radians(gaze[0]*26-s*3)); parts.append(o)
        for up in (1,0):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=96,ring_count=64,radius=ER*(1.055 if up else 1.012)); L=bpy.context.object; me=L.data; L.name='lid%d%d'%(s,up)
            bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.co.z<-.001],context='VERTS'); bm.to_mesh(me); bm.free(); bpy.ops.object.shade_smooth()
            kc=capcolor if up else (lambda P,N:MIX(MIX(SAND,CREAM,.55),CREAM,SS(.0,.10,P[:,2]/ER)))
            fur(L,26000 if up else 34000,.13 if up else .115,kc,lambda P,N:.40+.60*SS(.02,.5 if up else .22,P[:,2]/ER),lambda P,N,f=(1 if up else -1):SS(.004,.02,P[:,2])*(P[:,1]*f<.1),lidflow,lift=.30,r=.0032,clump=.25,wild=.12,jit=.14,seed=70+up+s,skin=.95)
            q=L.modifiers.new('t','SOLIDIFY'); q.thickness=.012 if up else .003; q.offset=-1
            brow=math.radians(s*A.get('brow',-5))
            for q in (L,lash_line(s,up)):
                LIDS.append((q,c.copy(),brow,up))
                q.matrix_world=Matrix.Translation(c)@Matrix.Rotation(brow,4,'Y')@Matrix.Rotation(math.radians(-lid),4,'X') if up else Matrix.Translation(c)@Matrix.Rotation(-brow*.5,4,'Y')@Matrix.Rotation(math.radians(180+LOW_),4,'X')
                parts.append(q)
    lash=mat_plain('lash',lin('#23261a'),.5)
    for s,c in zip((-1,1),eyes):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=64,ring_count=40,radius=ER*1.03); o=bpy.context.object; bpy.ops.object.shade_smooth(); o.name='shut%d'%s; SHUT.append(o); parts.append(o)
        AR=lambda kind,t:(t*math.radians(62),math.radians(-24+18*t*t if kind=='blink' else 20-34*t*t))
        A0=np.array([[math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)] for a,e in (AR('happy',t) for t in np.linspace(-1,1,30))])*ER*1.03
        fur(o,30000,.17,lambda P,N:MIX(SAND,CREAM,SS(.0,.08,seg(P,A0))),lambda P,N:.28+.72*SS(.02,.20,seg(P,A0)),lambda P,N:(P[:,1]<.05)*SS(.012,.03,seg(P,A0)),lambda P,N:np.stack([P[:,0]*3.2,0*P[:,0],np.where(P[:,2]>.06,1.,-1.)*(.35+3*np.abs(P[:,2]-.06))],1),lift=.30,r=.0030,clump=.25,wild=.12,seed=90+s,skin=.95); o.location=c+Vector((0,.05,0)); o.scale=(1.04,.93,1.0)
        for kind in ARCS:
            P=[]
            for i in range(13):
                t=(i-6)/6; az,el=AR(kind,t); R=ER*1.075; P.append(c+Vector((R*math.sin(az)*math.cos(el)*1.02,.05-R*math.cos(az)*math.cos(el)*.93,R*math.sin(el))))
            cu=bpy.data.curves.new('m','CURVE'); cu.dimensions='3D'; cu.bevel_depth=.026; cu.bevel_resolution=6; cu.use_fill_caps=True; sp=cu.splines.new('BEZIER'); sp.bezier_points.add(12)
            for i,(bp,q) in enumerate(zip(sp.bezier_points,P)): bp.co=q; bp.radius=1-.7*(abs(i-6)/6)**2.2; bp.handle_left_type=bp.handle_right_type='AUTO'
            a=link(bpy.data.objects.new('m',cu)); cu.materials.append(lash); ARCS[kind].append(a); parts.append(a)
    # the nose is the rhombus of the bank's mark, only alive: soft, wet, with nostrils
    npr=[]
    for i in range(-6,7):
        for j in range(-6,7):
            u,v=i/6,j/6; k=(abs(u)**1.22+abs(v)**1.22)**(1/1.22)
            if k<=1.001: npr.append((Vector((u*.150,ny+.018-.060*(1-k)**.6,nose_z+v*.118)),(.040,.062,.040),(0,0,0)))
    NS=blob('nose',npr,vox=.0095,smooth=7)
    for v in NS.data.vertices:
        for s in (-1,1):
            q=math.hypot((v.co.x-s*.078)/1.35,(v.co.z-(nose_z-.030+.10*(abs(v.co.x)-.078)))/.8)
            if v.co.y<ny: v.co.y+=.075*ss(.034,.004,q)
        v.co.y+=.012*ss(.012,.0,abs(v.co.x))*ss(nose_z+.02,nose_z-.06,v.co.z)
    NS.data.update(); NS.data.materials.append(bumpy(mat_plain('nose',lin('#1a1d17'),.34,.75),95,.10,.006,'ShaderNodeTexVoronoi')); parts.append(NS)
    def wire(P,r,ends=1,c='#2a1c16'):
        cu=bpy.data.curves.new('m','CURVE'); cu.dimensions='3D'; cu.bevel_depth=r; cu.bevel_resolution=6; cu.use_fill_caps=True; sp=cu.splines.new('BEZIER'); sp.bezier_points.add(len(P)-1)
        for i,(bp,q) in enumerate(zip(sp.bezier_points,P)): bp.co=q; bp.handle_left_type=bp.handle_right_type='AUTO'; bp.radius=ends+(1-ends)*ss(0,.22,min(i,len(P)-1-i)/len(P))
        o=link(bpy.data.objects.new('m',cu)); cu.materials.append(mat_plain('mouth',lin(c),.5,.2)); parts.append(o)
    wire(ML,.0125,.2); wire(line,.0085)
    if GRIN: wire(LOW,.013)
    # whiskers
    g=np.random.default_rng(8); wk=mat_plain('whisker',lin('#efe6cf'),.35)
    for s in (-1,1):
        for i in range(6):
            x,z=s*(.17+.055*(i%3)),-.36-.052*(i//3)-.012*(i%3); q=hit(x,z); d=Vector((s*1.0,-.12+.1*g.random(),.10-.13*(i//3)+.10*g.random()-.02*(i%3))).normalized(); Lw=.50+.20*g.random()
            cu=bpy.data.curves.new('w','CURVE'); cu.dimensions='3D'; cu.bevel_depth=.0042; cu.bevel_resolution=3; sp=cu.splines.new('BEZIER'); sp.bezier_points.add(3)
            for k,bp in enumerate(sp.bezier_points): t=k/3; bp.co=q+d*Lw*t+Vector((0,.16*t*t,-.13*t*t)); bp.radius=1-.85*t; bp.handle_left_type=bp.handle_right_type='AUTO'
            o=link(bpy.data.objects.new('w',cu)); cu.materials.append(wk); parts.append(o)
    # the ears: a shell with skin inside and long tufts across it
    EW=lambda t:.45*(1-t**1.35)**.84+.045
    PINK,PEACH=lin('#c99888'),lin('#ecd0b8')
    for s in (-1,1):
        base=Vector((s*.60,.05,.64)); tip=Vector((s*(1.00 if s<0 else .94),.06,1.55)); d=(tip-base); ax=d.normalized(); Ld=d.length; prt=[]
        for k in range(19):
            t=k/18; w=EW(t); q=base+d*t+Vector((s*.08*math.sin(t*math.pi),0,0)); prt.append((q,(w,.115*(1-t*.55),w*.70),(0,s*math.atan2(abs(d.x),d.z),0)))
        EAR=blob('ear',prt,vox=.022,smooth=7); b_=np.array(tuple(base)); a_=np.array(tuple(ax)); xa=unit(np.cross(a_,[0,-1,0])[None])[0]
        def local(P): q=P-b_; t=q@a_/Ld; off=(q-(q@a_)[:,None]*a_)@xa-s*.08*np.sin(np.clip(t,0,1)*math.pi)*xa[0]; return t,off/EW(np.clip(t,0,1))
        def cup(P,front=.07): t,o_=local(P); return SS(.80,.40,np.abs(o_))*SS(.97,.70,t)*(P[:,1]<front)
        nv=len(EAR.data.vertices); V=np.empty(nv*3,np.float32); EAR.data.vertices.foreach_get('co',V); V=V.reshape(-1,3); V[:,1]+=.135*cup(V.astype(float))*(1-.60*np.clip(local(V.astype(float))[0],0,1)); EAR.data.vertices.foreach_set('co',V.ravel()); EAR.data.update()
        def ecol(P,N): t,_=local(P); i=cup(np.stack([P[:,0],P[:,1]*0,P[:,2]],1))*(N[:,1]<.55); return MIX(MIX(OLIVE,DARK,SS(.35,.85,t)),MIX(PEACH,PINK,SS(.05,.6,t)),i)
        up=np.array(tuple(ax)); fl=lambda P,N:up*1.0+np.stack([np.sign(local(P)[1])*xa[0]*.45,0*P[:,0],np.sign(local(P)[1])*xa[2]*.45],1)
        fur(EAR,60000,.17,ecol,lambda P,N:(1.0-.72*cup(P*[1,0,1])*(N[:,1]<.55))*(.75+.5*SS(.6,.1,local(P)[0])),lambda P,N:(.3+.7*(N[:,1]<.35)),fl,lift=.36,clump=.45,seed=30+s,skin=.92)
        # tufts from the inner edge and the root
        def td(P,N): t,o_=local(P); side=SS(.52,.86,-s*o_*np.sign(xa[0]))*SS(.66,.30,t)*SS(.02,.12,t); root=.8*SS(.22,.06,t)*SS(.9,.5,np.abs(o_)); return np.maximum(side,root)*(P[:,1]<.12)*(N[:,1]<.2)
        tf=fur(EAR,2600,.36,lambda P,N:MIX(SAND,CREAM,.35+.65*SS(-.02,.35,local(P)[0])),lambda P,N:.55+.5*SS(.5,.1,local(P)[0]),td,lambda P,N:up*1.0+np.array([s*.62,-.25,0]),lift=.75,r=.0042,clump=.70,csize=26,jit=.16,wild=.35,seed=40+s,keys=8)
        parts.append(EAR)
        if s>0:
            bpy.ops.mesh.primitive_torus_add(major_radius=.105,minor_radius=.0185,major_segments=96,minor_segments=24,location=(1.15,-.03,.98),rotation=(math.radians(82),0,math.radians(28))); r_=bpy.context.object; bpy.ops.object.shade_smooth(); r_.data.materials.append(mat_plain('gold',lin('#e8c04a'),.16,0,1)); parts.append(r_)
    return parts
HP=build()
tilt=Matrix.Rotation(math.radians(A.get('roll',-5)),4,'Y')@Matrix.Rotation(math.radians(A.get('yaw',-9)),4,'Z')@Matrix.Rotation(math.radians(A.get('pitch',3)),4,'X')
GRP['head']=list(HP)
root=link(bpy.data.objects.new('hr',None))
for o in HP: o.parent=root
root.matrix_world=Matrix.Translation((0,0,-.05))@tilt
# ── body: a bib of long fur over the chest ──
def bcol(P,N):
    x=np.abs(P[:,0])+noise(P,5,2)*.05+noise(P,16,3)*.02; t=SS(.44,.22,x)*SS(.12,-.18,P[:,1]); c=MIX(OLIVE,SAND,SS(.05,.5,t)); return MIX(c,CREAM,SS(.4,.95,t))
B=blob('body',[((0,.10,-1.10),(.50,.42,.45),(0,0,0)),((0,-.05,-1.28),(.44,.36,.50),(0,0,0)),((0,.14,-1.75),(.65,.52,.75),(0,0,0)),((-.42,.12,-1.22),(.24,.24,.24),(0,0,0)),((.42,.12,-1.22),(.24,.24,.24),(0,0,0))],vox=.034,smooth=40)
if POSE!='grip' and layer!='grip':
    bib=lambda P:SS(.46,.20,np.abs(P[:,0]))*SS(.15,-.15,P[:,1])*SS(-2.5,-1.25,P[:,2])
    fur(B,150000,.27,bcol,lambda P,N:.72+.70*bib(P),lambda P,N:(.12+.88*SS(.35,.0,P[:,1]))*(1+.4*bib(P)),lambda P,N:np.stack([P[:,0]*.55*(1-bib(P))-np.sign(P[:,0])*.10*bib(P),0*P[:,0],-1+0*P[:,0]],1),lift=.44,r=.0040,clump=.55,csize=44,jit=.16,wild=.34,seed=9,keys=7)
def paw(pos,dirv,side,scale=1,curl=None):
    """a palm and four plump toes along dirv, fanned along side"""
    pos,dirv,side=Vector(pos),Vector(dirv).normalized(),Vector(side).normalized(); pr=[(pos,(.205*scale,)*3,(0,0,0)),(pos+dirv*.07*scale,(.20*scale,)*3,(0,0,0))]
    for k in range(4):
        a=(k-1.5)*.40; q=dirv*math.cos(a)+side*math.sin(a); far=.335-.030*abs(k-1.5)
        for j in range(4): t=j/3; r=(.080+.026*math.sin(min(1,t*1.1)*math.pi*.62))*scale; pr.append((pos+q*(.15+(far-.15)*t)*scale+(Vector(curl)*t*t if curl else Vector()),(r,r,r),(0,0,0)))
    return pr
def limb(name,pts,rs,pw,wrist,seed,end=None,pads=(),dark=True,n=52000):
    o=blob(name,tube(pts,rs)+pw,vox=.021,smooth=5); w=np.array(tuple(wrist),float); path=np.array([tuple(c) for c,r,_ in tube(pts,rs,12)]+([tuple(Vector(pts[-1]).lerp(Vector(end),t)) for t in (.33,.66,1)] if end else []))
    tan=unit(np.gradient(path,axis=0)); ax=tan[-1 if not end else -3]
    def fl(P,N): i=np.linalg.norm(P[:,None]-path[None],axis=2).argmin(1); return tan[i]*1.0+np.array([0,0,-.30])
    f=lambda P:SS(-.30,.02,(P-w)@ax+noise(P,7,1)*.05) if dark else np.zeros(len(P))
    pc=np.array([tuple(c) for c,_ in pads]) if pads else None; pr=np.array([r for _,r in pads]) if pads else None
    gap=(lambda P:(np.linalg.norm((P[:,None]-pc[None])*[1,.6,1],axis=2)-pr[None]).min(1)) if pads else (lambda P:np.full(len(P),9.))
    fur(o,n,.20,lambda P,N:MIX(OLIVE,DARK,f(P)),lambda P,N:(1.05-.60*f(P))*(.45+.55*SS(.0,.10,gap(P))),lambda P,N:(gap(P)>-.008)*(.25+.75*(N[:,1]<.45)),fl,lift=.46,r=.0036,clump=.48,csize=36,wild=.30,seed=seed); return o
arms=[]
GRP['body']=[B]
if POSE=='hero':
    # the paw on the left waves, the other one holds the card from above
    a=math.radians(wave); el=Vector((-1.24,-.15,-1.46)); u=Vector((math.sin(a),0,math.cos(a)))
    w=el+u*.66+Vector((-.16,-.22,0)); sd=Vector((-math.cos(a),0,math.sin(a))); C0=w+u*.12
    prs=paw(C0,u,sd,1.22); toes=[C0+(u*math.cos((k-1.5)*.40)+sd*math.sin((k-1.5)*.40))*(.335-.030*abs(k-1.5))*1.22 for k in range(4)]
    probe=blob('probe',prs,vox=.02,smooth=5); bpy.context.view_layer.update()
    def on(q): ok,loc,_,_=probe.ray_cast(Vector((q.x,-4,q.z)),Vector((0,1,0))); return loc if ok else q
    mid=on(C0-u*.02); main=[on(C0+u*.045),on(C0+sd*.085-u*.045),on(C0-sd*.085-u*.045)]; tp=[on(q+u*.004) for q in toes]
    pads=[(main[0],.092),(main[1],.066),(main[2],.066),(mid,.085)]+[(q,.050) for q in tp]
    bpy.data.objects.remove(probe)
    n0=set(S.objects); arms.append(limb('wave',[tuple(el+Vector((.05,.02,-.06))),tuple(el+(w-el)*.5+Vector((-.03,0,0))),tuple(w)],[.19,.180,.160],prs,w,21,tuple(C0+u*.35),pads))
    pad=bumpy(mat_plain('pad',lin('#d9a692'),.52,.12,0,.12),60,.16,.006)
    PM=blob('pad',[(main[0]+Vector((0,.012,0)),(.094,.050,.082),(0,0,0)),(main[1]+Vector((0,.014,0)),(.066,.044,.056),(0,0,0)),(main[2]+Vector((0,.014,0)),(.066,.044,.056),(0,0,0)),(mid+Vector((0,.012,0)),(.095,.046,.060),(0,0,0))],vox=.010,smooth=9); PM.data.materials.append(pad)
    for q in tp:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=40,ring_count=28,radius=1,location=q+Vector((0,.014,0))); o=bpy.context.object; o.scale=(.049,.040,.060); bpy.ops.object.shade_smooth(); o.data.materials.append(pad)
    GRP['arm']=[o for o in S.objects if o not in n0 and o is not B and o.type=='MESH']
    U=limb('up',[(-.46,.1,-1.22),(-.88,-.02,-1.54),tuple(el)],[.2,.2,.19],[],tuple(el),23,dark=False)
    arms.append(limb('hold',[(.46,.1,-1.22),(.80,-.05,-1.5),(.78,-.45,-1.62)],[.2,.185,.17],paw((.78,-.52,-1.63),(0,-.9,-.45),(1,0,0),.86),(.78,-.45,-1.62),22)); GRP['body']+=[arms[-1],U]
if POSE=='coin':
    for s in (-1,1): arms.append(limb('c%d'%s,[(s*.46,.1,-1.2),(s*.95,-.15,-1.5),(s*.86,-.66,-1.62)],[.2,.185,.17],paw((s*.80,-.80,-1.62),(-s*.75,-.45,.1),(0,-.05,1),1.0),(s*.86,-.66,-1.62),30+s,(s*.55,-.95,-1.60)))
if POSE=='hide':
    GRP['cover']=[]
    for s_ in (-1,1):
        w=Vector((-.665 if s_<0 else .335,-1.45,-.40)); d=Vector((-s_*.20,0,1)).normalized(); sd=Vector((s_*d.z,0,-s_*d.x))
        GRP['cover'].append(limb('cv%d'%s_,[(s_*.95-.06,-1.05,-1.80),(w.x+s_*.17,-1.35,-1.05),tuple(w)],[.23,.22,.21],paw(w+d*.20,d,sd,1.60),w,60+s_,tuple(w+d*.6),n=80000))
grip=None
if layer=='grip':
    pr=[((0,.05,.06),(.40,.20,.21),(0,0,0)),((-.18,.03,.04),(.22,.19,.20),(0,0,0)),((.18,.03,.04),(.22,.19,.20),(0,0,0))]
    for k in range(4):
        x=(k-1.5)*.205; dz=.035*abs(k-1.5)
        pr+=[((x,-.10,-.06+dz),(.098,.13,.15),(0,0,0)),((x,-.13,-.17+dz),(.095,.12,.115),(0,0,0))]
    grip=blob('grip',pr,vox=.014,smooth=5)
    fur(grip,60000,.125,lambda P,N:MIX(OLIVE,DARK,SS(.20,-.12,P[:,2]+noise(P,8,1)*.05)),lambda P,N:.55+.5*SS(-.15,.15,P[:,2]),lambda P,N:.3+.7*(N[:,1]<.4),lambda P,N:np.stack([P[:,0]*.4,-.5+0*P[:,0],-1+0*P[:,0]],1),lift=.40,r=.0026,clump=.42,seed=41)
n1=set(S.objects)
# ── tail ──
tp=[(.35,.55,-2.2),(1.05,.62,-2.15),(1.70,.55,-1.62),(1.88,.45,-.92),(1.62,.38,-.30)]
TL=blob('tail',tube(tp,[.15,.26,.38,.37,.12]),vox=.036,smooth=10); TP=np.array([tuple(c) for c,_,_ in tube(tp,[1]*5,12)]); TT=unit(np.gradient(TP,axis=0))
if layer!='grip':
    fur(TL,190000,.40,lambda P,N:MIX(MIX(OLIVE,SAND,SS(-1.25,-.98,P[:,2]+noise(P,4,3)*.16)),CREAM,SS(-1.12,-.78,P[:,2]+noise(P,4,3)*.16)),lambda P,N:.80+.35*SS(-2.1,-1.2,P[:,2]),lambda P,N:.25+.75*(N[:,1]<.45),lambda P,N:TT[np.linalg.norm(P[:,None]-TP[None],axis=2).argmin(1)]+N*.10,lift=.55,r=.0044,clump=.55,csize=46,jit=.18,wild=.36,seed=51,keys=7)
GRP['tail']=[TL]; n2=set(S.objects)
if POSE=='coin':
    bpy.ops.mesh.primitive_cylinder_add(vertices=192,radius=.80,depth=.15,location=(0,-.92,-1.72),rotation=(math.radians(84),0,0)); C=bpy.context.object; bv=C.modifiers.new('b','BEVEL'); bv.width=.03; bv.segments=5; C.data.materials.append(mat_plain('coin',lin('#cfe04a'),.25,.6,.55)); bpy.ops.object.shade_auto_smooth()
    bpy.ops.mesh.primitive_torus_add(major_radius=.70,minor_radius=.022,major_segments=192,minor_segments=24,location=(0,-1.0,-1.728),rotation=(math.radians(84),0,0)); bpy.ops.object.shade_smooth(); bpy.context.object.data.materials.append(C.data.materials[0])
    kn=mat_plain('ridge',lin('#a9b935'),.3,.4,.5)
    c0=set(S.objects); bpy.ops.import_curve.svg(filepath=MARK); cs=[o for o in S.objects if o not in c0 and o.type=='CURVE']
    activate(cs[0]); [o.select_set(True) for o in cs]
    for o in cs: o.data.extrude=0
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY',center='BOUNDS'); c=cs[0]; k=.78/max(c.dimensions); c.data.extrude=.02/k*1; c.data.materials.clear(); c.data.materials.append(mat_plain('mk',lin('#2c3424'),.35,.5))
    c.matrix_world=Matrix.Translation((0,-1.005,-1.728))@Matrix.Rotation(math.radians(84),4,'X')@Matrix.Diagonal((k,k,k,1))
if POSE=='coin': GRP['body']=[B]+arms+[o for o in S.objects if o not in n2]
# ── light, camera ──
def area(loc,to,size,power,col=(1,1,1),glossy=True,diffuse=True):
    l=bpy.data.lights.new('a','AREA'); l.shape='DISK'; l.size=size*1.13; l.energy=power; l.color=col; o=link(bpy.data.objects.new('a',l)); o.location=loc; o.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); o.visible_glossy=glossy; o.visible_diffuse=diffuse; return o
W=bpy.data.worlds.new('w'); S.world=W; W.use_nodes=True; bg=W.node_tree.nodes['Background']
if DUSK:   # over the city after sunset: a cold sky behind him, a soft lamp in front, warm streets below
    e=A.get('E',1.3)
    area((-3.6,-4.6,3.4),(0,0,-.2),2.6,150*e,(.93,1,.90)); area((.4,-4.5,-4.6),(0,0,-.8),3,34*e,(1,.86,.62),False)
    area((3.4,3.2,3.6),(0,0,0),2.2,620*e,(.84,.96,.86)); area((-3.8,3.0,2.8),(0,0,-.1),2.2,560*e,(.86,.97,.84)); area((2.9,-7,-2.6),(0,-.7,0),.9,30*e,(1,1,1),True,False)
    bg.inputs[0].default_value=(.80,.92,.84,1); bg.inputs[1].default_value=.055*e
else:
    area((-3.4,-5,3.8),(0,0,-.3),2.6,620,(1,.97,.91)); area((4.2,-3.6,.4),(0,0,-.6),4,170,(.97,1,.90),False); area((2.9,-7,-2.6),(0,-.7,0),.9,46,(1,1,1),True,False)
    area((2.6,3.6,3.2),(0,0,0),2,620,(1,1,.86)); area((-3.4,3,1.8),(0,0,-.2),2,420,(.95,1,.88)); bg.inputs[0].default_value=(1,1,.95,1); bg.inputs[1].default_value=.55
cam=bpy.data.cameras.new('c'); co=link(bpy.data.objects.new('c',cam)); S.camera=co; cam.type='PERSP'
ctr=Vector((.12,0,-.36)); co.location=ctr+Vector((0,-11.5,.35)); co.rotation_euler=(ctr-co.location).to_track_quat('-Z','Y').to_euler(); cam.sensor_width=36; cam.lens=36*11.5/4.8
S.render.resolution_x=S.render.resolution_y=RES; S.render.image_settings.file_format='PNG'; S.render.image_settings.color_mode='RGBA'; S.cycles.use_auto_tile=False; S.render.use_persistent_data=False
def shot(path,box=None):
    if 'eye-' in path and A.get('tiles') and int(path[-6:-4]) not in A['tiles']: return
    t=time.time(); S.render.use_border=S.render.use_crop_to_border=bool(box)
    if box: S.render.border_min_x,S.render.border_min_y,S.render.border_max_x,S.render.border_max_y=box
    S.render.filepath=path; bpy.ops.render.render(write_still=True); print('RENDER',path.split('/')[-1],round(time.time()-t,1),flush=True)
def see(o,on,cam_=True,hold=False):
    for q in [o]+COAT.get(o,[]): q.hide_render=not on; q.visible_camera=cam_; q.is_holdout=hold
def asleep():   # the closed eyes stay away until asked for
    for o in SHUT+ARCS['blink']+ARCS['happy']: see(o,False)
allo=[o for o in S.objects if o.type in('MESH','CURVE')]; info={}
if grip:
    for o in allo: see(o,o is grip)
    ctr=Vector((0,0,-.05)); co.location=ctr+Vector((0,-11.5,.35)); co.rotation_euler=(ctr-co.location).to_track_quat('-Z','Y').to_euler(); cam.lens=36*11.5/1.1; S.render.resolution_x=S.render.resolution_y=A.get('gripres',900); shot(OUT+'/grip.png'); sys.exit()
bpy.context.view_layer.update()
def pxbox(pts):
    q=[wcv(S,co,p) for p in pts]; f=lambda v,up:(math.ceil if up else math.floor)(v*RES)/RES
    return (max(0,f(min(p.x for p in q),0)),max(0,f(min(p.y for p in q),0)),min(1,f(max(p.x for p in q),1)),min(1,f(max(p.y for p in q),1)))
def only(k):
    for o in allo: see(o,o in GRP[k])
    if k in('body','cover','tail'):   # the head throws its shadow, but is not in the picture
        for o in GRP['head'] if k!='tail' else GRP['body']: see(o,True,False)
    asleep()
def objbox(k,pad):
    P=[]
    for o in GRP[k]:
        for c in o.bound_box:
            w=o.matrix_world@Vector(c); P+= [w+Vector((a,0,b)) for a in(-pad,pad) for b in(-pad,pad)]
    return pxbox(P)
if A.get('whole'): asleep(); shot(OUT+'/whole.png',A.get('border')); sys.exit()
want=A.get('layers',list(GRP))
def cloth(name,col,scale=60,bump=.35,rough=.85,sheen=.5):
    m=mat_plain(name,col,rough); n=m.node_tree; b=n.nodes['Principled BSDF']; b.inputs['Sheen Weight'].default_value=sheen
    tx=n.nodes.new('ShaderNodeTexNoise'); tx.inputs['Scale'].default_value=scale; bu=n.nodes.new('ShaderNodeBump'); bu.inputs['Strength'].default_value=bump; bu.inputs['Distance'].default_value=.02
    n.links.new(tx.outputs[0],bu.inputs['Height']); n.links.new(bu.outputs[0],b.inputs['Normal']); return m
def rope(P,r,mat,closed=False,taper=None):
    cu=bpy.data.curves.new('g','CURVE'); cu.dimensions='3D'; cu.bevel_depth=r; cu.bevel_resolution=8; cu.use_fill_caps=True; cu.resolution_u=16; sp=cu.splines.new('BEZIER'); sp.bezier_points.add(len(P)-1); sp.use_cyclic_u=closed
    for i,(bp,q) in enumerate(zip(sp.bezier_points,P)): bp.co=q; bp.handle_left_type=bp.handle_right_type='AUTO'; bp.radius=taper(i/(len(P)-1)) if taper else 1
    o=link(bpy.data.objects.new('g',cu)); cu.materials.append(mat); return o
def ball(c,r,mat,rot=(0,0,0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48,ring_count=32,radius=1,location=c,rotation=rot); o=bpy.context.object; o.scale=r; bpy.ops.object.shade_smooth(); o.data.materials.append(mat); return o
def disc(c,r,d,mat,rot,bev=.03):
    bpy.ops.mesh.primitive_cylinder_add(vertices=96,radius=r,depth=d,location=c,rotation=rot); o=bpy.context.object; m=o.modifiers.new('b','BEVEL'); m.width=bev; m.segments=5; bpy.ops.object.shade_auto_smooth(); o.data.materials.append(mat); return o
INK=lin('#15191a'); MILK=lin('#f1eee0')
def g_glasses():
    fr=mat_plain('acetate',INK,.16,.8); le=bpy.data.materials.new('lens'); le.use_nodes=True; n=le.node_tree; b=n.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value=(*lin('#1c2410'),1); b.inputs['Roughness'].default_value=.04; b.inputs['Coat Weight'].default_value=1; b.inputs['Alpha'].default_value=.90
    tc=n.nodes.new('ShaderNodeTexCoord'); sp=n.nodes.new('ShaderNodeSeparateXYZ'); n.links.new(tc.outputs['Object'],sp.inputs[0]); mr=n.nodes.new('ShaderNodeMapRange'); n.links.new(sp.outputs['Z'],mr.inputs['Value'])
    for q,v in (('From Min',-.30),('From Max',.24),('To Min',0),('To Max',1)): mr.inputs[q].default_value=v
    rp=n.nodes.new('ShaderNodeValToRGB'); rp.color_ramp.elements[0].color=(*lin('#74871b'),1); rp.color_ramp.elements[1].color=(*lin('#10150c'),1); n.links.new(mr.outputs[0],rp.inputs[0]); n.links.new(rp.outputs[0],b.inputs['Base Color'])
    out=[]; Y=-1.25
    for s in (-1,1):
        P=[]
        for i in range(28):
            t=i/28*math.tau; f=lambda v:math.copysign(abs(v)**(2/2.7),v); x,z=.37*f(math.cos(t)),.315*f(math.sin(t)); z+=.03*(x*s)/.37 if z>0 else 0
            P.append(Vector((s*.435+x,Y+.16*max(0,(x*s)/.37)**2,.115+z)))
        out.append(rope(P,.046,fr,True))
        me=bpy.data.meshes.new('ln'); me.from_pydata([tuple(p+Vector((0,.012,0))) for p in P],[],[tuple(range(28))]); o=link(bpy.data.objects.new('ln',me)); activate(o); bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY'); me.materials.append(le); so=o.modifiers.new('s','SOLIDIFY'); so.thickness=.02; out.append(o)
        out.append(rope([(s*.79,Y+.16,.22),(s*.95,Y+.44,.24),(s*1.02,-.45,.25),(s*1.02,-.05,.25)],.040,fr))
    out.append(rope([(-.085,Y,.17),(0,Y-.03,.215),(.085,Y,.17)],.044,fr)); return out
def leafmesh():
    V=[];F=[];N,M=16,8
    for i in range(N+1):
        t=i/N; w=.108*math.sin(math.pi*t**.80)**.85+.002
        for j in range(M+1):
            u=j/M*2-1; V.append((u*w,.030*math.sin(t*math.pi)-.040*abs(u)**1.3*w/.108-.016*max(0,1-abs(u)*4),t*.40))
    for i in range(N):
        for j in range(M): q=i*(M+1)+j; F.append((q,q+1,q+M+2,q+M+1))
    me=bpy.data.meshes.new('leaf'); me.from_pydata(V,[],F); [setattr(p,'use_smooth',True) for p in me.polygons]; return me
def g_wreath():
    import random; R=random.Random(4); mats=[mat_plain('lf%d'%i,lin(c),.36,.3,0,.05) for i,c in enumerate(('#c9da4f','#b3c63c','#8da52c','#d6e566'))]; me=leafmesh()
    ring=lambda a:Vector((.99*math.sin(a),-1.00*math.cos(a)+.02,.58+.26*(1-math.cos(a))))   # чоло спереду нижче, до вух вище
    st=mat_plain('stem',lin('#6d7a34'),.6); berry=mat_plain('berry',lin('#39421d'),.25,.6)
    for s in (-1,1):
        rope([ring(s*(.10+i*.13)) for i in range(11)],.020,st)
        for i in range(7):
            a=.10+i*.205; p=ring(s*a); tg=(ring(s*(a-.05))-p).normalized(); nrm=Vector((p.x,p.y*1.1,.55)).normalized(); up=nrm.cross(tg).normalized(); up*=1 if up.z>0 else -1
            for side in (1,-1):
                d=(tg*.80+up*side*(.95 if side>0 else .72)+nrm*(.25 if side>0 else .85)+Vector([R.uniform(-.05,.05) for _ in range(3)])).normalized(); x=d.cross(nrm).normalized(); y=x.cross(d).normalized()
                o=link(bpy.data.objects.new('lf',me.copy())); sc=(1.02-.035*i)*R.uniform(.95,1.05); o.matrix_world=Matrix.Translation(p+nrm*.05-tg*.02)@Matrix((x,y,d)).transposed().to_4x4()@Matrix.Scale(sc,4); o.data.materials.append(mats[(i*2+(side>0)+(s>0))%4]); so=o.modifiers.new('s','SOLIDIFY'); so.thickness=.012
            if i in (0,2,4): ball(p+nrm*.15-tg*.09+up*.01,(.046,)*3,berry)
def g_chef():
    m=cloth('toque',MILK,38,.22,.9); c=Vector((0,-.20,.90)); n0=set(S.objects)
    disc(c+Vector((0,0,.10)),.47,.42,m,(0,0,0),.03)
    import random; R=random.Random(2); pr=[(c+Vector((0,0,.52)),(.54,.50,.28),(0,0,0))]
    for k in range(9): a=k/9*math.tau; pr.append((c+Vector((.42*math.cos(a),.38*math.sin(a),.52+.03*R.uniform(-1,1))),(.255,.255,.27),(0,0,0)))
    pr.append((c+Vector((.06,-.04,.73)),(.40,.38,.19),(0,0,0))); t=blob('puff',pr,vox=.026,smooth=9); t.data.materials.append(m)
    rope([c+Vector((.482*math.cos(a/40*math.tau),.482*math.sin(a/40*math.tau),-.04)) for a in range(40)],.042,cloth('band',lin('#c9da4f'),50,.2),True); lean(n0,c,-7)
def lean(n0,c,deg):   # капелюх трохи набакир
    bpy.context.view_layer.update(); M=Matrix.Translation(c)@Matrix.Rotation(math.radians(deg),4,'Y')@Matrix.Rotation(math.radians(-6),4,'X')@Matrix.Translation(-c)
    for o in [o for o in S.objects if o not in n0]: o.matrix_world=M@o.matrix_world
def g_boater():
    m=mat_plain('straw',lin('#e9d9a0'),.7); n=m.node_tree; b_=n.nodes['Principled BSDF']; tc=n.nodes.new('ShaderNodeTexCoord'); wv=n.nodes.new('ShaderNodeTexWave'); wv.wave_type='RINGS'; wv.rings_direction='Z'; wv.inputs['Scale'].default_value=9; wv.inputs['Distortion'].default_value=.5; wv.inputs['Detail Scale'].default_value=6
    n.links.new(tc.outputs['Object'],wv.inputs[0]); bu=n.nodes.new('ShaderNodeBump'); bu.inputs['Strength'].default_value=.55; bu.inputs['Distance'].default_value=.02; n.links.new(wv.outputs[1],bu.inputs['Height']); n.links.new(bu.outputs[0],b_.inputs['Normal'])
    c=Vector((0,-.26,.84)); n0=set(S.objects); disc(c,.86,.055,m,(0,0,0),.025); disc(c+Vector((0,0,.20)),.53,.40,m,(0,0,0),.05)
    disc(c+Vector((0,0,.125)),.545,.17,mat_plain('rib',INK,.55,.1),(0,0,0),.01); disc(c+Vector((0,0,.125)),.549,.055,mat_plain('rib2',lin('#c9da4f'),.5,.1),(0,0,0),.006); lean(n0,c,8)
def g_medal():
    m=mat_plain('ribbon',INK,.6); l=mat_plain('ribbon2',lin('#c9da4f'),.55); g=mat_plain('goldm',lin('#e8c04a'),.22,.3,1)
    for k,(mm,dx,r) in enumerate(((m,0,.058),(l,.085,.040))):
        for s in (-1,1): rope([(s*(.50-dx),-.52,-1.02),(s*(.36-dx*.8),-.70,-1.24),(s*(.17-dx*.5),-.80,-1.50),(s*(.05),-.84,-1.68)],r,mm)
    r=(math.radians(82),0,0); disc((0,-.90,-1.93),.255,.07,g,r,.02); bpy.ops.mesh.primitive_torus_add(major_radius=.215,minor_radius=.018,major_segments=96,location=(0,-.945,-1.937),rotation=r); bpy.ops.object.shade_smooth(); bpy.context.object.data.materials.append(g)
    n0=set(S.objects); bpy.ops.import_curve.svg(filepath=MARK); cs=[o for o in S.objects if o not in n0]; activate(cs[0]); [o.select_set(True) for o in cs]
    for o in cs: o.data.extrude=0
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY',center='BOUNDS'); c=cs[0]; k=.25/max(c.dimensions); c.data.extrude=.012/k; c.data.materials.clear(); c.data.materials.append(mat_plain('mk2',INK,.35,.5)); c.matrix_world=Matrix.Translation((0,-.945,-1.937))@Matrix.Rotation(math.radians(82),4,'X')@Matrix.Diagonal((k,k,k,1))
def g_phones():
    sh=mat_plain('shell',INK,.24,.7); cu_=cloth('cush',lin('#c9da4f'),30,.12,.7); out=[]
    P=[(1.28*math.cos(a),-.30-.0*a,.06+1.02*math.sin(a)) for a in [math.radians(6+i*14) for i in range(13)]]; out.append(rope(P,.062,sh)); P2=[(1.19*math.cos(a),-.30,.06+.945*math.sin(a)) for a in [math.radians(38+i*13) for i in range(9)]]; out.append(rope(P2,.07,cu_))
    for s in (-1,1):
        r=(math.radians(0),math.radians(90-s*4),math.radians(s*-22)); c=Vector((s*1.24,-.24,.0)); out+=[disc(c,.335,.17,cu_,r,.07),disc(c+Vector((s*.13,-.03,0)),.315,.15,sh,r,.05),disc(c+Vector((s*.215,-.05,0)),.15,.03,mat_plain('cap',lin('#c9da4f'),.3,.5),r,.01)]
    return out
def g_scarf():
    m=mat_plain('knit',lin('#c9da4f'),.9); n=m.node_tree; b=n.nodes['Principled BSDF']; b.inputs['Sheen Weight'].default_value=.6
    tc=n.nodes.new('ShaderNodeTexCoord'); wv=n.nodes.new('ShaderNodeTexWave'); wv.inputs['Scale'].default_value=7; wv.inputs['Distortion'].default_value=.6; wv.bands_direction='DIAGONAL'; n.links.new(tc.outputs['Object'],wv.inputs[0]); bu=n.nodes.new('ShaderNodeBump'); bu.inputs['Strength'].default_value=.7; bu.inputs['Distance'].default_value=.03; n.links.new(wv.outputs[1],bu.inputs['Height']); n.links.new(bu.outputs[0],b.inputs['Normal'])
    ink=cloth('knit2',lin('#2c3224'),45,.5); out=[]
    P=[(.70*math.cos(a),.10+.68*math.sin(a),-1.08+.055*math.sin(a*2+.4)) for a in [i/18*math.tau for i in range(18)]]; o=rope(P,.165,m,True); out.append(o)
    P=[(.67*math.cos(a),.05+.70*math.sin(a),-1.28+.05*math.cos(a+1)) for a in [i/18*math.tau for i in range(18)]]; out.append(rope(P,.155,m,True))
    k=ball((.26,-.74,-1.27),(.20,.15,.19),m); out.append(k)
    for (x0,x1,z1,w) in ((.24,.12,-2.02,.17),(.36,.50,-1.86,.15)):
        pr=[(Vector((x0+(x1-x0)*t,-.80-.05*math.sin(t*3),-1.36+(z1+1.36)*t)),(w*(.72+.28*ss(0,.4,t)),.055,.09),(0,0,0)) for t in [i/16 for i in range(17)]]
        e=blob('end',pr,vox=.02,smooth=4); e.data.materials.append(m); out.append(e)
        for q in (.70,.84):
            t=q; out.append(ball((x0+(x1-x0)*t,-.805-.05*math.sin(t*3),-1.36+(z1+1.36)*t),(w*1.03,.068,.028),ink))
        for i in range(7):
            x=x1+(i-3)*w*.29; out.append(rope([(x,-.80,z1-.03),(x+.012*(i-3),-.80,z1-.17)],.017,m))
    return out
def g_bow():
    k_=1.32
    m=mat_plain('satin',lin('#c9da4f'),.38,.15); b=m.node_tree.nodes['Principled BSDF']; b.inputs['Sheen Weight'].default_value=.3; d=mat_plain('dot',INK,.5); out=[]; c=Vector((0,-.80,-1.24))
    n0=set(S.objects)
    for s in (-1,1):
        pr=[(c+Vector((s*(.07+.33*t),-.02+.02*math.sin(t*3),0)),(.055,.075+.02*t,.075+.165*t**.8),(0,0,0)) for t in [i/12 for i in range(13)]]
        w=blob('wing',pr,vox=.018,smooth=5); w.data.materials.append(m); out.append(w)
        for t,z in ((.45,.05),(.72,-.07),(.78,.11),(1.0,.01),(.98,-.15),(.99,.17)): out.append(ball(c+Vector((s*(.07+.33*t),-.115-.02*t,z)),(.024,.014,.024),d))
    out.append(ball(c+Vector((0,-.05,0)),(.085,.085,.10),m)); bpy.context.view_layer.update()
    for o in [o for o in S.objects if o not in n0]: o.matrix_world=Matrix.Translation(c)@Matrix.Scale(k_,4)@Matrix.Translation(-c)@o.matrix_world
    out.append(rope([(.60*math.cos(a),.10+.78*math.sin(a),-1.20) for a in [i/18*math.tau for i in range(18)]],.045,m,True)); return out
if A.get('gear'):
    for k in A['gear']:
        n0=set(S.objects); globals()['g_'+k](); neck=k in('scarf','bow','medal'); G=[o for o in S.objects if o not in n0]
        if not neck:
            for o in G: o.parent=root
        bpy.context.view_layer.update()
        for o in allo:
            hold=o in (GRP['body'] if neck else GRP['head']); cast=neck and o in GRP['head']; see(o,hold or cast,hold,hold)
        asleep()
        for o in S.objects:
            if o.type in('MESH','CURVE') and o not in allo: o.hide_render=o not in G
        P=[]; [P.append(o.matrix_world@Vector(c)+Vector((a,0,b))) for o in G for c in o.bound_box for a in(-.08,.08) for b in(-.08,.08)]
        b=pxbox(P); info[k]=b; shot(f'{OUT}/gear-{k}.png',b); json.dump({k:b},open(f'{OUT}/gear-{k}.json','w'))
    sys.exit()
if 'grin' in want:   # the same frame, cut around the mouth
    only('head'); P=[root.matrix_world@Vector((x,y,z)) for x in(-.80,.84) for y in(-.9,-.5) for z in(-.25,-1.24)]
    for o in SHUT+ARCS['happy']: see(o,True)   # he laughs with his eyes closed: the edge of the frame meets them
    for o,_ in EYES: see(o,False)
    for q in LIDS: see(q[0],False)
    b=pxbox(P); info['grin']=b; shot(f"{OUT}/grin-{A['name']}.png",b); json.dump(info,open(f'{OUT}/grin.json','w')); sys.exit()
for k in want:
    if k=='eyes': continue
    only(k); b=objbox(k,.32 if k!='tail' else .45); info[k]=b; shot(f'{OUT}/{POSE}-{k}.png',b)
if 'eyes' in want:
    only('head'); S.cycles.samples=max(16,SPP*2//3); P=[root.matrix_world@Vector((sx*EX+dx*.42,EY-.2,EZ+dz*.38)) for sx in(-1,1) for dx in(-1,1) for dz in(-1,1)]
    b=pxbox(P); info['eyes']=b
    def setlid(a,low):
        for L,c,brow,up in LIDS: L.matrix_basis=Matrix.Translation(c)@(Matrix.Rotation(brow,4,'Y')@Matrix.Rotation(math.radians(-a),4,'X') if up else Matrix.Rotation(-brow*.5,4,'Y')@Matrix.Rotation(math.radians(180+low),4,'X'))
    def setg(x,y):
        for o,s in EYES: o.rotation_euler=(math.radians(-y*13),0,math.radians(x*17-s*3))
    S.render.use_persistent_data=bool(A.get('persist',1)); i=0
    for y in (1,0,-1):
        for x in (-1,-.5,0,.5,1): setg(x,y); shot(f'{OUT}/eye-{i:02d}.png',b); i+=1
    setg(0,0); setlid(4,46); shot(f'{OUT}/eye-{i:02d}.png',b); i+=1
    setlid(A.get('shut',-27),24); shot(f'{OUT}/eye-{i:02d}.png',b); i+=1; setlid(lid,LOW_)
    for o in SHUT+ARCS['happy']: see(o,True)
    for o,_ in EYES: see(o,False)
    for q in LIDS: see(q[0],False)   # smiling eyes: only the arc
    shot(f'{OUT}/eye-{i:02d}.png',b)
p_=f'{OUT}/{POSE}-{want[0]}.json'; old=json.load(open(p_)) if os.path.exists(p_) else {}   # head+eyes come after the whole figure: one file keeps all the boxes
json.dump({**old,**info},open(p_,'w'))
