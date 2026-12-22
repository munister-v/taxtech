import bpy, sys, math, json
from mathutils import Vector, Matrix, noise
A=json.loads(sys.argv[sys.argv.index('--')+1])
OUT=A['out']; RES=A.get('res',500); SPP=A.get('spp',48); POSE=A.get('pose','hero')
gaze=A.get('gaze',[0,0]); lid=A.get('lid',38); wave=A.get('wave',0); layer=A.get('layer','all'); Q=A.get('q',1.0)
bpy.ops.wm.read_factory_settings(use_empty=True)
S=bpy.context.scene; S.render.engine='CYCLES'
p=bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type='METAL'; p.get_devices()
for d in p.devices: d.use=d.type!='CPU'
S.cycles.device='GPU'; S.cycles.samples=SPP; S.cycles.use_denoising=True; S.cycles.seed=3
S.cycles.max_bounces=8; S.cycles.transparent_max_bounces=16
S.render.film_transparent=True; S.view_settings.view_transform='Khronos PBR Neutral'
def lin(h):
    h=h.lstrip('#'); c=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    return [x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in c]
CREAM,OLIVE,DARK,LIME=lin('#fbf3df'),lin('#5d644c'),lin('#2c3224'),lin('#c4dc2e')
mix=lambda a,b,t:[x+(y-x)*t for x,y in zip(a,b)]
ss=lambda a,b,x:(lambda t:t*t*(3-2*t))(max(0,min(1,(x-a)/(b-a))))
def link(o):
    S.collection.objects.link(o); return o
def activate(o):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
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
def mat_skin():
    m=bpy.data.materials.new('skin'); m.use_nodes=True; n=m.node_tree; b=n.nodes['Principled BSDF']; a=n.nodes.new('ShaderNodeAttribute'); a.attribute_name='Col'
    n.links.new(a.outputs['Color'],b.inputs['Base Color']); b.inputs['Roughness'].default_value=.8; return m
def mat_fur():
    m=bpy.data.materials.new('fur'); m.use_nodes=True; n=m.node_tree; n.nodes.clear(); out=n.nodes.new('ShaderNodeOutputMaterial')
    a=n.nodes.new('ShaderNodeAttribute'); a.attribute_name='Col'; h=n.nodes.new('ShaderNodeBsdfHairPrincipled'); h.parametrization='COLOR'
    h.inputs['Roughness'].default_value=.42; h.inputs['Radial Roughness'].default_value=.55; h.inputs['Random Roughness'].default_value=.2
    hi=n.nodes.new('ShaderNodeHairInfo'); hs=n.nodes.new('ShaderNodeHueSaturation'); mr=n.nodes.new('ShaderNodeMapRange')
    mr.inputs['To Min'].default_value=.80; mr.inputs['To Max'].default_value=1.12; n.links.new(hi.outputs['Random'],mr.inputs['Value'])
    n.links.new(mr.outputs[0],hs.inputs['Value']); n.links.new(a.outputs['Color'],hs.inputs['Color']); n.links.new(hs.outputs[0],h.inputs['Color'])
    d=n.nodes.new('ShaderNodeBsdfDiffuse'); n.links.new(hs.outputs[0],d.inputs['Color']); mx=n.nodes.new('ShaderNodeMixShader'); mx.inputs[0].default_value=.35
    n.links.new(h.outputs[0],mx.inputs[1]); n.links.new(d.outputs[0],mx.inputs[2]); n.links.new(mx.outputs[0],out.inputs['Surface']); return m
SKIN,FUR=mat_skin(),mat_fur()
def furry(o,col,length,dens,comb,L,count,seed=1,clump=.35,kids=70):
    me=o.data; ca=me.color_attributes.new(name='Col',type='BYTE_COLOR',domain='CORNER'); vc={}; g1=o.vertex_groups.new(name='len'); g2=o.vertex_groups.new(name='den')
    for v in me.vertices:
        c=col(v.co,v.normal); vc[v.index]=(*c,1); g1.add([v.index],max(.02,length(v.co,v.normal)),'REPLACE'); g2.add([v.index],dens(v.co,v.normal),'REPLACE')
    for lp in me.loops: ca.data[lp.index].color=vc[lp.vertex_index]
    me.color_attributes.active_color=ca; me.color_attributes.render_color_index=0; me.materials.append(SKIN); me.materials.append(FUR)
    activate(o); m=o.modifiers.new('fur','PARTICLE_SYSTEM'); ps=o.particle_systems[0]; s=ps.settings; ps.seed=seed
    s.type='HAIR'; s.count=int(count*Q); s.hair_step=5; s.use_advanced_hair=True; s.emit_from='FACE'; s.use_even_distribution=True
    s.hair_length=L; V=A.get('fur',.038); s.normal_factor=V; s.object_align_factor=[x*V for x in comb]; s.factor_random=V*.28
    ps.vertex_group_length='len'; ps.vertex_group_density='den'
    s.child_type='INTERPOLATED'; s.rendered_child_count=int(kids); s.child_percent=2; s.clump_factor=clump; s.clump_shape=-.2
    s.roughness_1=.02; s.roughness_1_size=.6; s.roughness_2=.045; s.roughness_2_size=.8; s.roughness_endpoint=.035; s.child_length=1; s.child_length_threshold=.0
    s.material=2; s.root_radius=.55; s.tip_radius=.08; s.radius_scale=A.get('hair',.0085); s.render_step=4; s.display_step=3
    return o
# ── голова ──
T=Matrix.Identity(4)
GRIN=A.get('grin',0)   # 0 рот закрыт, 1 широкая улыбка: слой «grin» поверх закрытого рта
def head():
    return blob('head',([((0,-.66,-.60-.20*GRIN),(.31,.30,.17),(0,0,0))] if GRIN else [])+[((0,0,0),(1.12,.94,.94),(0,0,0)),((-.62,-.28,-.34),(.52,.5,.44),(0,0,0)),((.62,-.28,-.34),(.52,.5,.44),(0,0,0)),
      ((0,-.72,-.36),(.42,.46,.30),(0,0,0)),((-.17,-.90,-.40),(.25,.24,.2),(0,0,0)),((.17,-.90,-.40),(.25,.24,.2),(0,0,0)),((0,-.72,-.55),(.3,.3,.18),(0,0,0))],vox=.03,smooth=10)
EX,EY,EZ,ER=.415,-.70,.115,.265
def facemask(c):
    x=abs(c.x); z=c.z
    # светлая маска волка: щёки, морда, брови; тёмный лоб с клином
    brow=.40+.10*math.sin(min(1,x/.7)*math.pi)-(.34*max(0,1-x/.17))
    front=ss(.25,-.25,c.y)
    m=ss(brow+.07,brow-.07,z+noise.noise(c*6)*.05)*front
    side=ss(.98,.78,x-.10*ss(.1,-.6,z))
    return max(0,min(1,m*max(side,ss(-.1,-.45,z))))
GRP={}; EYES=[]; LIDS=[]; SHUT=[]; ARCS={'blink':[],'happy':[]}
def build():
    H=head()
    dg=bpy.context.evaluated_depsgraph_get()
    def hit(x,z):
        ok,loc,n,_=H.ray_cast(Vector((x,-4,z)),Vector((0,1,0))); return loc if ok else Vector((x,-1,z))
    nose_z=-.225; ny=hit(0,nose_z).y
    # рот: линия вниз от носа и широкая хитрая улыбка
    pts=[(-.50,-.40),(-.44,-.465),(-.33,-.525),(-.2,-.55),(-.08,-.53),(0,-.475),(.08,-.53),(.2,-.55),(.34,-.52),(.47,-.44),(.55,-.345)]
    M=[hit(x,z)+Vector((0,-.012,0)) for x,z in pts]
    if GRIN:   # уголки вверх, нижняя губа опускается
        pts=[(x*(1+.07*GRIN*abs(x)*2),z+.07*GRIN*max(0,abs(x)-.2)) for x,z in pts]; M=[hit(x,z)+Vector((0,-.012,0)) for x,z in pts]
    dense=[]
    for i in range(len(M)-1):
        for k in range(8): dense.append(M[i].lerp(M[i+1],k/8))
    line=[hit(0,z)+Vector((0,-.012,0)) for z in (-.30,-.36,-.42,-.475)]; dense+=line
    eyes=[Vector((s*EX,EY,EZ)) for s in (-1,1)]; nose=Vector((0,ny,nose_z))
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
    def col(c,n): return mix(OLIVE,CREAM,facemask(c)) if c.z<.9 else OLIVE
    def length(c,n):
        l=.55+.95*ss(.55,1.05,abs(c.x))*ss(.35,-.3,c.z)+.35*ss(-.45,-.85,c.z)*ss(-.9,-.3,c.y)
        d=min((c-e).length for e in eyes); l*=.18+.82*ss(.30,.62,d)
        l*=.16+.84*ss(.2,.62,(c-nose).length)
        l*=.35+.65*ss(.0,.35,min((c-q).length for q in dense[::3])); 
        if c.z>.5: l*=1.05
        return l
    def dens(c,n):
        if min((c-e).length for e in eyes)<ER+.02: return 0
        if min((c-q).length for q in dense[::2])<.022: return 0
        if c.y<-.1 and GRIN and X0-.02<c.x<X1+.02 and zl(c.x)-.03<c.z<zu(c.x)+.02: return 0
        return 0 if (Vector((c.x*1.0,(c.y-ny)*.8,c.z-nose_z))).length<.115 else 1
    furry(H,col,length,dens,(0,.15,-.62),.34,5200,1)
    parts=[H]+([GR]+TG if GRIN else [])
    # глаза
    em=bpy.data.materials.new('eye'); em.use_nodes=True; n=em.node_tree; b=n.nodes['Principled BSDF']
    tc=n.nodes.new('ShaderNodeTexCoord'); nm=n.nodes.new('ShaderNodeVectorMath'); nm.operation='NORMALIZE'; dt=n.nodes.new('ShaderNodeVectorMath'); dt.operation='DOT_PRODUCT'; dt.inputs[1].default_value=(0,-1,0)
    ac=n.nodes.new('ShaderNodeMath'); ac.operation='ARCCOSINE'; r=n.nodes.new('ShaderNodeValToRGB'); e=r.color_ramp.elements
    n.links.new(tc.outputs['Object'],nm.inputs[0]); n.links.new(nm.outputs[0],dt.inputs[0]); n.links.new(dt.outputs['Value'],ac.inputs[0]); n.links.new(ac.outputs[0],r.inputs[0]); n.links.new(r.outputs[0],b.inputs['Base Color'])
    e[0].position=0; e[0].color=(.003,.004,.003,1); e[1].position=.40; e[1].color=(.003,.004,.003,1)
    for pos,c in ((.43,lin('#7d8f1e')),(.60,lin('#d6e24a')),(.655,lin('#3a4318')),(.685,lin('#fffdf5'))): x=e.new(pos); x.color=(*c,1)
    b.inputs['Roughness'].default_value=.12; b.inputs['Coat Weight'].default_value=1; b.inputs['Coat Roughness'].default_value=.01
    lm=mat_plain('lid',lin('#47512f'),.55); lm2=mat_plain('lidl',lin('#e9dfc4'),.6)
    for s,c in zip((-1,1),eyes):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=64,ring_count=40,radius=ER,location=c); o=bpy.context.object; bpy.ops.object.shade_smooth(); o.data.materials.append(em)
        EYES.append((o,s)); o.rotation_euler=(math.radians(gaze[1]*24),0,math.radians(gaze[0]*26-s*3)); parts.append(o)
        for up in (1,0):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=64,ring_count=40,radius=ER*(1.075 if up else 1.045)); L=bpy.context.object; me=L.data
            import bmesh; bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.co.z<-.001],context='VERTS'); bm.to_mesh(me); bm.free(); bpy.ops.object.shade_smooth()
            q=L.modifiers.new('t','SOLIDIFY'); q.thickness=.022; q.offset=1; L.data.materials.append(lm if up else lm2)
            brow=math.radians(s*A.get('brow',9))
            LIDS.append((L,c.copy(),brow,up))
            if up: L.matrix_world=Matrix.Translation(c)@Matrix.Rotation(brow,4,'Y')@Matrix.Rotation(math.radians(-lid),4,'X')
            else: L.matrix_world=Matrix.Translation(c)@Matrix.Rotation(-brow*.5,4,'Y')@Matrix.Rotation(math.radians(180+A.get('low',56)),4,'X')
            parts.append(L)
    cr=mat_plain('shut',lin('#f3ead2'),.75); lash=mat_plain('lash',lin('#2b2a1c'),.5)
    for s,c in zip((-1,1),eyes):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=64,ring_count=40,radius=ER*1.03,location=c); o=bpy.context.object; bpy.ops.object.shade_smooth(); o.data.materials.append(cr); SHUT.append(o); parts.append(o)
        for kind in ARCS:
            P=[]
            for i in range(9):
                t=(i-4)/4; az=t*math.radians(52); el=math.radians(-26+20*t*t if kind=='blink' else 14-30*t*t); R=ER*1.05
                P.append(c+Vector((R*math.sin(az)*math.cos(el),-R*math.cos(az)*math.cos(el),R*math.sin(el))))
            cu=bpy.data.curves.new('m','CURVE'); cu.dimensions='3D'; cu.bevel_depth=.022; cu.bevel_resolution=6; cu.use_fill_caps=True; sp=cu.splines.new('BEZIER'); sp.bezier_points.add(8)
            for bp,q in zip(sp.bezier_points,P): bp.co=q; bp.handle_left_type=bp.handle_right_type='AUTO'
            a=link(bpy.data.objects.new('m',cu)); cu.materials.append(lash); ARCS[kind].append(a); parts.append(a)
    # нос — ромб из знака
    bpy.ops.mesh.primitive_cube_add(size=1); N=bpy.context.object; N.rotation_euler=(0,math.radians(45),0); bpy.ops.object.transform_apply(rotation=True)
    N.scale=(.245,.17,.195); N.location=(0,ny-.03,nose_z); bpy.ops.object.transform_apply(location=False,scale=True)
    m=N.modifiers.new('b','BEVEL'); m.width=.05; m.segments=6; m=N.modifiers.new('s','SUBSURF'); m.levels=m.render_levels=2; bpy.ops.object.shade_smooth()
    N.rotation_euler=(math.radians(-8),0,0); N.data.materials.append(mat_plain('nose',lin('#1b2016'),.22,1)); parts.append(N)
    def wire(P,r):
        cu=bpy.data.curves.new('m','CURVE'); cu.dimensions='3D'; cu.bevel_depth=r; cu.bevel_resolution=6; cu.use_fill_caps=True; sp=cu.splines.new('BEZIER'); sp.bezier_points.add(len(P)-1)
        for bp,q in zip(sp.bezier_points,P): bp.co=q; bp.handle_left_type=bp.handle_right_type='AUTO'
        o=link(bpy.data.objects.new('m',cu)); cu.materials.append(mat_plain('mouth',lin('#2b1d17'),.6)); parts.append(o)
    wire(M,.017); wire(line,.012)
    if GRIN: wire(LOW,.014)
    # уши
    pink=lin('#e8a58f')
    for s in (-1,1):
        base=Vector((s*.60,.05,.68)); tip=Vector((s*(1.02 if s<0 else .96),.06,1.56)); d=(tip-base)
        prt=[]
        for k in range(15):
            t=k/14; w=.43*(1-t)**.66+.05; q=base+d*t+Vector((s*.07*math.sin(t*math.pi),0,0)); prt.append((q,(w,.13*(1-t*.5),w*.8),(0,s*math.atan2(abs(d.x),d.z),0)))
        E=blob('ear',prt,vox=.028,smooth=8)
        # вогнутая раковина
        ax=d.normalized()
        def inner(c):
            q=c-base; t=q.dot(ax)/d.length; off=(q-ax*q.dot(ax)); w=.43*max(0,1-t)**.66+.05
            return ss(.80,.45,abs(off.x-s*.07*math.sin(max(0,min(1,t))*math.pi))/w)*ss(.93,.7,t)*(1 if c.y<.06 else 0)
        for v in E.data.vertices: v.co.y+=.13*inner(v.co)
        def ecol(c,n,base=base,ax=ax,L=d.length,inner=inner):
            i=inner(Vector((c.x,min(c.y,.0),c.z))); t=(c-base).dot(ax)/L
            return mix(mix(OLIVE,DARK,ss(.45,.85,t)),pink,i)
        furry(E,ecol,lambda c,n,inner=inner: .36-.20*inner(Vector((c.x,0,c.z))),lambda c,n,inner=inner:1-.55*inner(Vector((c.x,0,c.z))),(s*.2,0,.6),.30,1500,5+s,.3,60); parts.append(E)
        if s>0:
            for i,z in enumerate((.80,)):
                bpy.ops.mesh.primitive_torus_add(major_radius=.115,minor_radius=.02,major_segments=48,location=(1.17,-.02,1.02),rotation=(math.radians(82),0,math.radians(28))); r_=bpy.context.object; bpy.ops.object.shade_smooth(); r_.data.materials.append(mat_plain('gold',lin('#e8c04a'),.18,0,1)); parts.append(r_)
    return parts
HP=build()
tilt=Matrix.Rotation(math.radians(A.get('roll',-5)),4,'Y')@Matrix.Rotation(math.radians(A.get('yaw',-6)),4,'Z')
GRP['head']=list(HP)
root=link(bpy.data.objects.new('hr',None))
for o in HP: o.parent=root
root.matrix_world=Matrix.Translation((0,0,-.05))@tilt
# ── тело ──
def bcol(c,n):
    t=ss(.40,.20,abs(c.x)+noise.noise(c*5)*.05)*ss(.1,-.2,c.y); return mix(OLIVE,CREAM,t)
n0=set(S.objects)
B=blob('body',[((0,.12,-1.15),(.50,.42,.45),(0,0,0)),((0,.14,-1.75),(.66,.52,.75),(0,0,0)),((-.42,.12,-1.22),(.24,.24,.24),(0,0,0)),((.42,.12,-1.22),(.24,.24,.24),(0,0,0))],vox=.04)
furry(B,bcol,lambda c,n:.8,lambda c,n:1,(0,0,-1.3),.30,3200,9)
def paw(pos,dirv,side,scale=1,curl=None):
    """ладонь и четыре пальца вдоль dirv, развёрнутые вдоль side"""
    pos,dirv,side=Vector(pos),Vector(dirv).normalized(),Vector(side).normalized(); pr=[(pos,(.20*scale,)*3,(0,0,0))]
    for k in range(4):
        a=(k-1.5)*.36; q=dirv*math.cos(a)+side*math.sin(a)
        for j in range(5): r=(.092-.006*abs(k-1.5))*scale; pr.append((pos+q*(.13+j*.058)*scale+(Vector(curl)*(j/4)**2 if curl else Vector()),(r,r,r),(0,0,0)))
    th=(side*-1+dirv*.25).normalized()
    for j in range(4): pr.append((pos+th*(.12+j*.05)*scale,(.082*scale,)*3,(0,0,0)))
    return pr
def limb(name,pts,rs,pw,wrist,seed):
    o=blob(name,tube(pts,rs)+pw,vox=.026,smooth=5); w=Vector(wrist)
    ax=(w-Vector(pts[-2])).normalized()
    f=lambda c:ss(-.28,.02,(c-w).dot(ax)+noise.noise(c*7)*.05); PD=w+ax*.12
    furry(o,lambda c,n:mix(OLIVE,DARK,f(c)),lambda c,n:.62-.36*f(c),lambda c,n:1,tuple(ax*-.0+Vector((0,0,-.8))*(.8)),.26,2100,seed,.3,60); return o
arms=[]
GRP['body']=[B]
if POSE=='hero':
    # левая от зрителя лапа машет, правая держит карту сверху
    a=math.radians(wave); el=Vector((-1.24,-.15,-1.46)); u=Vector((math.sin(a),0,math.cos(a)))
    w=el+u*.66+Vector((-.16,-.22,0)); sd=Vector((-math.cos(a),0,math.sin(a)))
    n0=set(S.objects); arms.append(limb('wave',[tuple(el+Vector((.05,.02,-.06))),tuple(el+(w-el)*.5+Vector((-.03,0,0))),tuple(w)],[.19,.185,.165],paw(w+u*.12,u,sd,1.22),w,21))
    pad=mat_plain('pad',lin('#e2b39f'),.55,.2); C0=w+u*.12
    def pd(q,r):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32,ring_count=20,radius=1,location=q); o=bpy.context.object; o.scale=(r,r*.45,r*.9); bpy.ops.object.shade_smooth(); o.data.materials.append(pad)
    pd(C0+Vector((0,-.235,0))-u*.01,.115)
    for k in range(4):
        an=(k-1.5)*.36; qv=u*math.cos(an)+sd*math.sin(an); pd(C0+qv*.40+Vector((0,-.150,0)),.056)
    GRP['arm']=[o for o in S.objects if o not in n0 and o is not B]
    U=limb('up',[(-.46,.1,-1.22),(-.88,-.02,-1.54),tuple(el)],[.2,.2,.19],[],tuple(el+(el-Vector((-.88,-.02,-1.54)))*20),23)
    arms.append(limb('hold',[(.46,.1,-1.22),(.80,-.05,-1.5),(.78,-.45,-1.62)],[.2,.185,.17],[],(.78,-.45,-1.62),22)); GRP['body']+=[arms[-1],U]
if POSE=='coin':
    for s in (-1,1): arms.append(limb('c%d'%s,[(s*.46,.1,-1.2),(s*.95,-.15,-1.5),(s*.86,-.66,-1.62)],[.2,.185,.17],paw((s*.80,-.80,-1.62),(-s*.75,-.45,.1),(0,-.05,1),1.0),(s*.86,-.66,-1.62),30+s))
if POSE=='hide':
    GRP['cover']=[]
    for s_ in (-1,1):
        w=Vector((s_*.60,-1.28,-.40)); d=Vector((-s_*.20,0,1)).normalized(); sd=Vector((s_*d.z,0,-s_*d.x))
        GRP['cover'].append(limb('cv%d'%s_,[(s_*.95,-.95,-1.75),(s_*.80,-1.2,-1.05),tuple(w)],[.23,.22,.21],paw(w+d*.20,d,sd,1.52),w,60+s_))
grip=None
if layer=='grip':
    pr=[((0,.05,.06),(.40,.20,.21),(0,0,0)),((-.18,.03,.04),(.22,.19,.20),(0,0,0)),((.18,.03,.04),(.22,.19,.20),(0,0,0))]
    for k in range(4):
        x=(k-1.5)*.205; dz=.035*abs(k-1.5)
        pr+=[((x,-.10,-.06+dz),(.098,.13,.15),(0,0,0)),((x,-.13,-.17+dz),(.092,.12,.115),(0,0,0))]
    grip=blob('grip',pr,vox=.022,smooth=3)
    furry(grip,lambda c,n:mix(DARK,OLIVE,.30),lambda c,n:.17,lambda c,n:1,(0,0,-.6),.26,1500,41,.3,60)
n1=set(S.objects)
# ── хвост ──
tp=[(.35,.55,-2.2),(1.05,.62,-2.15),(1.70,.55,-1.62),(1.88,.45,-.92),(1.62,.38,-.30)]
TL=blob('tail',tube(tp,[.16,.28,.42,.42,.16]),vox=.045,smooth=10)
furry(TL,lambda c,n:mix(OLIVE,CREAM,ss(-1.25,-.75,c.z+noise.noise(c*4)*.18)),lambda c,n:1,lambda c,n:1,(.05,0,.8),.62,3400,51,.45,80)
GRP['tail']=[TL]; n2=set(S.objects)
if POSE=='coin':
    bpy.ops.mesh.primitive_cylinder_add(vertices=128,radius=.80,depth=.15,location=(0,-.92,-1.72),rotation=(math.radians(84),0,0)); C=bpy.context.object; bv=C.modifiers.new('b','BEVEL'); bv.width=.03; bv.segments=4; C.data.materials.append(mat_plain('coin',lin('#cfe04a'),.25,.6,.55)); bpy.ops.object.shade_auto_smooth()
    bpy.ops.mesh.primitive_torus_add(major_radius=.70,minor_radius=.022,major_segments=128,location=(0,-1.0,-1.728),rotation=(math.radians(84),0,0)); bpy.ops.object.shade_smooth(); bpy.context.object.data.materials.append(C.data.materials[0])
    bpy.ops.import_curve.svg(filepath=A['mark']); cs=[o for o in S.objects if o.type=='CURVE' and o.name not in ('m',) and not o.name.startswith('m.')]
    activate(cs[0]); [o.select_set(True) for o in cs]; 
    for o in cs: o.data.extrude=0
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY',center='BOUNDS'); c=cs[0]; k=.78/max(c.dimensions); c.data.extrude=.02/k*1; c.data.materials.clear(); c.data.materials.append(mat_plain('mk',lin('#2c3424'),.35,.5))
    c.matrix_world=Matrix.Translation((0,-1.005,-1.728))@Matrix.Rotation(math.radians(84),4,'X')@Matrix.Diagonal((k,k,k,1))
if POSE=='coin': GRP['body']=[B]+arms+[o for o in S.objects if o not in n2]
# ── свет, камера ──
def area(loc,to,size,power,col=(1,1,1)):
    l=bpy.data.lights.new('a','AREA'); l.size=size; l.energy=power; l.color=col; o=link(bpy.data.objects.new('a',l)); o.location=loc; o.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler()
E_=A.get('light',1)
area((-3.2,-5,3.4),(0,0,-.5),3.2,430*E_,(1,.97,.9)); area((4.2,-3.2,.6),(0,0,-.6),4,130*E_,(.96,1,.86)); area((2.4,3.6,3.2),(0,0,0),2,480*E_,(1,1,.82)); area((-3.4,3,1.5),(0,0,-.4),2,300*E_,(.95,1,.85))
W=bpy.data.worlds.new('w'); S.world=W; W.use_nodes=True; W.node_tree.nodes['Background'].inputs[0].default_value=(1,1,.93,1); W.node_tree.nodes['Background'].inputs[1].default_value=.62
cam=bpy.data.cameras.new('c'); co=link(bpy.data.objects.new('c',cam)); S.camera=co; cam.type='PERSP'; cam.lens=85
ctr=Vector(A.get('ctr',[.12,0,-.36])); co.location=ctr+Vector((0,-11.5,.35)); co.rotation_euler=(ctr-co.location).to_track_quat('-Z','Y').to_euler()
cam.sensor_width=36; cam.lens=36*11.5/A.get('span',4.4)
if grip:
    for o in S.objects:
        if o.type in('MESH','CURVE') and o is not grip: o.hide_render=True
    ctr=Vector((0,0,-.05)); co.location=ctr+Vector((0,-11.5,.35)); co.rotation_euler=(ctr-co.location).to_track_quat('-Z','Y').to_euler(); cam.lens=36*11.5/1.1
S.render.resolution_x=S.render.resolution_y=RES
if 'border' in A:
    x0,y0,x1,y1=A['border']; S.render.use_border=True; S.render.use_crop_to_border=True; S.render.border_min_x,S.render.border_max_x,S.render.border_min_y,S.render.border_max_y=x0,x1,1-y1,1-y0

S.render.image_settings.file_format='PNG'; S.render.image_settings.color_mode='RGBA'; S.render.use_persistent_data=False; S.cycles.use_auto_tile=False
import time
from bpy_extras.object_utils import world_to_camera_view as wcv
def shot(path,box=None):
    if 'eye-' in path and A.get('tiles') and int(path[-6:-4]) not in A['tiles']: return
    t=time.time()
    S.render.use_border=S.render.use_crop_to_border=bool(box)
    if box: S.render.border_min_x,S.render.border_min_y,S.render.border_max_x,S.render.border_max_y=box
    S.render.filepath=path; bpy.ops.render.render(write_still=True); print('RENDER',path.split('/')[-1],round(time.time()-t,1),flush=True)
if grip: shot(OUT+'/grip.png'); sys.exit()
bpy.context.view_layer.update()
def pxbox(pts):
    q=[wcv(S,co,p) for p in pts]; f=lambda v,up:(math.ceil if up else math.floor)(v*RES)/RES
    return (max(0,f(min(p.x for p in q),0)),max(0,f(min(p.y for p in q),0)),min(1,f(max(p.x for p in q),1)),min(1,f(max(p.y for p in q),1)))
allo=[o for o in S.objects if o.type in('MESH','CURVE')]; info={}
def only(k):
    for o in allo:
        o.hide_render=o not in GRP[k]; o.visible_camera=True
        for m in o.modifiers:
            if m.type=='PARTICLE_SYSTEM': m.show_render=o in GRP[k]
    if k in('body','cover') or k=='tail':
        for o in GRP['head'] if k!='tail' else GRP['body']: o.hide_render=False; o.visible_camera=False
    for o in SHUT+ARCS['blink']+ARCS['happy']: o.hide_render=True
def objbox(k,pad):
    P=[]
    for o in GRP[k]:
        for c in o.bound_box:
            w=o.matrix_world@Vector(c); P+= [w+Vector((a,0,b)) for a in(-pad,pad) for b in(-pad,pad)]
    return pxbox(P)
want=A.get('layers',list(GRP))
if 'grin' in want:   # тот же кадр, вырезан вокруг рта
    only('head'); P=[root.matrix_world@Vector((x,y,z)) for x in(-.80,.84) for y in(-.9,-.5) for z in(-.17,-1.22)]
    b=pxbox(P); info['grin']=b; shot(f"{OUT}/grin-{A['name']}.png",b); json.dump(info,open(f'{OUT}/grin.json','w')); sys.exit()
for k in want:
    if k=='eyes': continue
    only(k); b=objbox(k,.32 if k!='tail' else .45); info[k]=b; shot(f'{OUT}/{POSE}-{k}.png',b)
if 'eyes' in want:
    for o in allo:
        if o not in GRP['head']: o.hide_render=True
    ONLY=A.get('tiles')
    S.cycles.samples=max(12,SPP//2)
    only('head'); P=[root.matrix_world@Vector((sx*EX+dx*.40,EY-.2,EZ+dz*.36)) for sx in(-1,1) for dx in(-1,1) for dz in(-1,1)]
    b=pxbox(P); info['eyes']=b
    def setlid(a,low):
        for L,c,brow,up in LIDS:
            L.matrix_basis=Matrix.Translation(c)@(Matrix.Rotation(brow,4,'Y')@Matrix.Rotation(math.radians(-a),4,'X') if up else Matrix.Rotation(-brow*.5,4,'Y')@Matrix.Rotation(math.radians(180+low),4,'X'))
    def setg(x,y):
        for o,s in EYES: o.rotation_euler=(math.radians(-y*13),0,math.radians(x*17-s*3))
    i=0
    for y in (1,0,-1):
        for x in (-1,-.5,0,.5,1): setg(x,y); shot(f'{OUT}/eye-{i:02d}.png',b); i+=1
    setg(0,0)
    setlid(2,50); shot(f'{OUT}/eye-{i:02d}.png',b); i+=1; setlid(lid,56)
    for kind in ('blink','happy'):
        for o in SHUT: o.hide_render=False
        for q in ARCS: 
            for o in ARCS[q]: o.hide_render=q!=kind
        shot(f'{OUT}/eye-{i:02d}.png',b); i+=1
json.dump(info,open(f'{OUT}/{POSE}-{want[0]}.json','w'))
