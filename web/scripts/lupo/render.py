import bpy, sys, math, json
from mathutils import Vector, Matrix, noise
A=json.loads(sys.argv[sys.argv.index('--')+1])
OUT=A['out']; RES=A.get('res',500); SPP=A.get('spp',48); POSE=A.get('pose','hero')
gaze=A.get('gaze',[0,0]); lid=A.get('lid',37); wave=A.get('wave',0); layer=A.get('layer','all'); Q=A.get('q',1.0)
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
EX,EY,EZ,ER=.415,-.705,.12,.283
def facemask(c):
    x=abs(c.x); z=c.z
    # светлая маска волка: щёки, морда, брови; тёмный лоб с клином
    brow=.355+.075*math.sin(min(1,x/.8)*math.pi)-(.30*max(0,1-x/.17))
    front=ss(.25,-.25,c.y)
    m=ss(brow+.07,brow-.07,z+noise.noise(c*6)*.05)*front
    side=ss(.98,.78,x-.10*ss(.1,-.6,z))
    return max(0,min(1,m*max(side,ss(-.1,-.45,z))))
def mat_lid(name,stops):
    # веко: матовое, от тёмного края к цвету шерсти
    m=bpy.data.materials.new(name); m.use_nodes=True; n=m.node_tree; b=n.nodes['Principled BSDF']; k=n.links.new
    tc=n.nodes.new('ShaderNodeTexCoord'); sp=n.nodes.new('ShaderNodeSeparateXYZ'); k(tc.outputs['Object'],sp.inputs[0])
    d=n.nodes.new('ShaderNodeMath'); d.operation='DIVIDE'; k(sp.outputs['Z'],d.inputs[0]); d.inputs[1].default_value=ER*1.09
    r=n.nodes.new('ShaderNodeValToRGB'); e=r.color_ramp.elements; e[0].position=stops[0][1]; e[0].color=(*lin(stops[0][0]),1); e[1].position=stops[-1][1]; e[1].color=(*lin(stops[-1][0]),1)
    for c,q in stops[1:-1]: x=e.new(q); x.color=(*lin(c),1)
    # к уголкам глаза кромка светлеет до шерсти: иначе её хвостик читается как подводка
    ab=n.nodes.new('ShaderNodeMath'); ab.operation='ABSOLUTE'; k(sp.outputs['X'],ab.inputs[0])
    mr=n.nodes.new('ShaderNodeMapRange'); mr.interpolation_type='SMOOTHSTEP'; k(ab.outputs[0],mr.inputs['Value'])
    for q,v in (('From Min',ER*.10),('From Max',ER*1.12),('To Min',0),('To Max',.40)): mr.inputs[q].default_value=v
    ad=n.nodes.new('ShaderNodeMath'); ad.operation='ADD'; k(d.outputs[0],ad.inputs[0]); k(mr.outputs['Result'],ad.inputs[1]); d=ad
    k(d.outputs[0],r.inputs[0]); k(r.outputs[0],b.inputs['Base Color'])
    no=n.nodes.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value=90; bu=n.nodes.new('ShaderNodeBump'); bu.inputs['Strength'].default_value=.18; bu.inputs['Distance'].default_value=.01; k(no.outputs[0],bu.inputs['Height']); k(bu.outputs[0],b.inputs['Normal'])
    b.inputs['Roughness'].default_value=.88; b.inputs['Sheen Weight'].default_value=.35; b.inputs['Sheen Roughness'].default_value=.4; return m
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
    r=mt('ARCCOSINE',mt('MULTIPLY',Y,-1)); rho=mt('MAXIMUM',mt('SQRT',mt('ADD',mt('MULTIPLY',X,X),mt('MULTIPLY',Z,Z))),1e-4); ux,uz=mt('DIVIDE',X,rho),mt('DIVIDE',Z,rho)
    def fibre(f,stretch,scale,seed):
        c=n.nodes.new('ShaderNodeCombineXYZ'); k(mt('MULTIPLY',ux,f),c.inputs[0]); k(mt('ADD',mt('MULTIPLY',r,stretch),seed),c.inputs[1]); k(mt('MULTIPLY',uz,f),c.inputs[2])
        q=n.nodes.new('ShaderNodeTexNoise'); q.inputs['Scale'].default_value=scale; q.inputs['Detail'].default_value=5; q.inputs['Roughness'].default_value=.62; k(c.outputs[0],q.inputs['Vector']); return q.outputs[0]
    P0,P1,I1=.40,.445,.735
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
    # тёмная кромка века: глаз читается на светлой морде; к внешнему углу толще
    R=ER*(1.10 if up else 1.025); cu=bpy.data.curves.new('m','CURVE'); cu.dimensions='3D'; cu.bevel_depth=.0125 if up else .006; cu.bevel_resolution=5; cu.use_fill_caps=True; sp=cu.splines.new('BEZIER'); n=11; sp.bezier_points.add(n-1)
    for i,bp in enumerate(sp.bezier_points):
        t=(i/(n-1)*2-1); o=t*s; az=math.radians((66 if up and o>0 else 76)*t)   # зовнішній кінець коротший: без «стрілки»
        bp.co=(R*math.sin(az),-R*math.cos(az),.004); bp.radius=(.62+.42*ss(-1,.4,o))*(1-.85*ss(.5,1,abs(t))); bp.handle_left_type=bp.handle_right_type='AUTO'
    q=link(bpy.data.objects.new('m',cu)); cu.materials.append(mat_plain('lash',lin('#1e2217' if up else '#8d8060'),.6)); return q
LOW_=50
GRP={}; EYES=[]; LIDS=[]; SHUT=[]; ARCS={'blink':[],'happy':[]}
def socket(H):
    # глазницы: кожа отступает за глаз, радужка остаётся круглой при любом взгляде
    for v in H.data.vertices:
        for s in (-1,1):
            q=math.hypot(v.co.x-s*EX,v.co.z-EZ)
            if v.co.y<EY+.2 and q<ER*1.5:
                t=ss(ER*1.5,ER*1.04,q); v.co.y=max(v.co.y,v.co.y+(EY-.075-v.co.y)*t)
    H.data.update()
def build():
    H=head(); socket(H)
    dg=bpy.context.evaluated_depsgraph_get()
    def hit(x,z):
        ok,loc,n,_=H.ray_cast(Vector((x,-4,z)),Vector((0,1,0))); return loc if ok else Vector((x,-1,z))
    nose_z=-.225; ny=hit(0,nose_z).y
    # рот: линия вниз от носа и широкая хитрая улыбка
    pts=[(-.50,-.40),(-.44,-.465),(-.33,-.525),(-.2,-.55),(-.08,-.53),(0,-.475),(.08,-.53),(.2,-.55),(.34,-.52),(.47,-.44),(.55,-.345)]
    M=[hit(x,z)+Vector((0,-.018,0)) for x,z in pts]
    if GRIN:   # уголки вверх, нижняя губа опускается
        pts=[(x*(1+.07*GRIN*abs(x)*2),z+.07*GRIN*max(0,abs(x)-.2)) for x,z in pts]; M=[hit(x,z)+Vector((0,-.018,0)) for x,z in pts]
    def curve(P,n=6):   # гладкая линия по коже: сглаженная глубина, частые точки
        Q=[]
        for i in range(len(P)-1):
            a,b,c,d=[P[max(0,min(len(P)-1,j))] for j in (i-1,i,i+1,i+2)]
            for q in range(n):
                t=q/n; Q.append(tuple(.5*((2*b[j])+(c[j]-a[j])*t+(2*a[j]-5*b[j]+4*c[j]-d[j])*t*t+(3*b[j]-a[j]-3*c[j]+d[j])*t**3) for j in (0,1)))
        Q.append(P[-1]); L=[hit(x,z) for x,z in Q]
        for _ in range(12): L=[L[0]]+[Vector((v.x,(u.y+2*v.y+w.y)/4,v.z)) for u,v,w in zip(L,L[1:],L[2:])]+[L[-1]]
        return [Vector((v.x,min(v.y,h.y)-.022-.030*ss(.28,.46,abs(v.x)),v.z)) for v,h in zip(L,[hit(x,z) for x,z in Q])]
    ML=curve(pts)
    dense=list(ML)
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
        k=min((c-q).length for q in dense[::3]); l*=.14+.86*ss(.03,.50,k)   # у рта ворс короткий, линия не рвётся
        l=max(l,.13*ss(.0,.10,k))
        if c.z>.5: l*=1.05
        return l
    def dens(c,n):
        if min((c-e).length for e in eyes)<ER+.02: return 0
        if min((c-q).length for q in dense[::2])<.042+.05*ss(.26,.42,abs(c.x)): return 0
        if c.y<-.1 and GRIN and X0-.02<c.x<X1+.02 and zl(c.x)-.03<c.z<zu(c.x)+.02: return 0
        return 0 if (Vector((c.x*1.0,(c.y-ny)*.8,c.z-nose_z))).length<.115 else 1
    furry(H,col,length,dens,(0,.15,-.62),.34,5200,1)
    parts=[H]+([GR]+TG if GRIN else [])
    # глаза
    em=mat_eye()
    lm,lm2=mat_lid('lid',(('#3a4229',0),('#5a6142',.07),('#b3ac88',.20),('#f0e7cd',.42))),mat_lid('lidl',(('#d9ccaa',0),('#ece1c4',.12),('#f3ead2',.5)))
    for s,c in zip((-1,1),eyes):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=64,ring_count=40,radius=ER,location=c); o=bpy.context.object; bpy.ops.object.shade_smooth(); o.data.materials.append(em)
        EYES.append((o,s)); o.rotation_euler=(math.radians(gaze[1]*24),0,math.radians(gaze[0]*26-s*3)); parts.append(o)
        for up in (1,0):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=64,ring_count=40,radius=ER*(1.065 if up else 1.008)); L=bpy.context.object; me=L.data
            import bmesh; bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.co.z<-.001],context='VERTS'); bm.to_mesh(me); bm.free(); bpy.ops.object.shade_smooth()
            q=L.modifiers.new('t','SOLIDIFY'); q.thickness=.022 if up else .006; q.offset=1; L.data.materials.append(lm if up else lm2)
            brow=math.radians(s*A.get('brow',-1))
            for q in (L,lash_line(s,up)):
                LIDS.append((q,c.copy(),brow,up))
                if up: q.matrix_world=Matrix.Translation(c)@Matrix.Rotation(brow,4,'Y')@Matrix.Rotation(math.radians(-lid),4,'X')
                else: q.matrix_world=Matrix.Translation(c)@Matrix.Rotation(-brow*.5,4,'Y')@Matrix.Rotation(math.radians(180+A.get('low',LOW_)),4,'X')
                parts.append(q)
    cr=mat_plain('shut',lin('#f4ebd4'),.85); lash=mat_plain('lash',lin('#23261a'),.5)
    for s,c in zip((-1,1),eyes):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=64,ring_count=40,radius=ER*1.03,location=c); o=bpy.context.object; bpy.ops.object.shade_smooth(); o.data.materials.append(cr); SHUT.append(o); parts.append(o)
        for kind in ARCS:
            P=[]
            for i in range(9):
                t=(i-4)/4; az=t*math.radians(58); el=math.radians(-26+20*t*t if kind=='blink' else 20-34*t*t); R=ER*1.05
                P.append(c+Vector((R*math.sin(az)*math.cos(el),-R*math.cos(az)*math.cos(el),R*math.sin(el))))
            cu=bpy.data.curves.new('m','CURVE'); cu.dimensions='3D'; cu.bevel_depth=.026; cu.bevel_resolution=6; cu.use_fill_caps=True; sp=cu.splines.new('BEZIER'); sp.bezier_points.add(8)
            for i,(bp,q) in enumerate(zip(sp.bezier_points,P)): bp.co=q; bp.radius=1-.55*(abs(i-4)/4)**2.2; bp.handle_left_type=bp.handle_right_type='AUTO'
            a=link(bpy.data.objects.new('m',cu)); cu.materials.append(lash); ARCS[kind].append(a); parts.append(a)
    # нос — ромб из знака
    bpy.ops.mesh.primitive_cube_add(size=1); N=bpy.context.object; N.rotation_euler=(0,math.radians(45),0); bpy.ops.object.transform_apply(rotation=True)
    N.scale=(.245,.17,.195); N.location=(0,ny-.03,nose_z); bpy.ops.object.transform_apply(location=False,scale=True)
    m=N.modifiers.new('b','BEVEL'); m.width=.05; m.segments=6; m=N.modifiers.new('s','SUBSURF'); m.levels=m.render_levels=2; bpy.ops.object.shade_smooth()
    N.rotation_euler=(math.radians(-8),0,0); N.data.materials.append(mat_plain('nose',lin('#1b2016'),.22,1)); parts.append(N)
    def wire(P,r,ends=1):
        cu=bpy.data.curves.new('m','CURVE'); cu.dimensions='3D'; cu.bevel_depth=r; cu.bevel_resolution=6; cu.use_fill_caps=True; sp=cu.splines.new('BEZIER'); sp.bezier_points.add(len(P)-1)
        for i,(bp,q) in enumerate(zip(sp.bezier_points,P)): bp.co=q; bp.handle_left_type=bp.handle_right_type='AUTO'; bp.radius=ends+(1-ends)*ss(0,.16,min(i,len(P)-1-i)/len(P))
        o=link(bpy.data.objects.new('m',cu)); cu.materials.append(mat_plain('mouth',lin('#2b1d17'),.6)); parts.append(o)
    wire(ML,.019,.45); wire(line,.012)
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
            return mix(mix(OLIVE,DARK,ss(.45,.85,t)),mix(lin('#f0c9ae'),pink,ss(.05,.55,t)),i)
        furry(E,ecol,lambda c,n,inner=inner: .36-.33*inner(Vector((c.x,0,c.z))),lambda c,n,inner=inner:1-.15*inner(Vector((c.x,0,c.z))),(s*.2,0,.6),.30,1500,5+s,.3,60); parts.append(E)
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
    l=bpy.data.lights.new('a','AREA'); l.shape='DISK'; l.size=size*1.13; l.energy=power; l.color=col; o=link(bpy.data.objects.new('a',l)); o.location=loc; o.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); return o
E_=A.get('light',1)
area((-3.2,-5,3.4),(0,0,-.5),3.2,430*E_,(1,.97,.9)); fill=area((4.2,-3.2,.6),(0,0,-.6),4,130*E_,(.96,1,.86)); fill.visible_glossy=False; spark=area((2.9,-7,-2.6),(0,-.7,0),.9,46*E_); spark.visible_diffuse=False; area((2.4,3.6,3.2),(0,0,0),2,480*E_,(1,1,.82)); area((-3.4,3,1.5),(0,0,-.4),2,300*E_,(.95,1,.85))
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
# ── гардероб: речі, які Лупо носить. Голова й тіло стоять як «дірка» (holdout), тож вухо чи хутро перед річчю її перекриває ──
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
    out=[]; Y=-1.17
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
    n0=set(S.objects); bpy.ops.import_curve.svg(filepath=A['mark']); cs=[o for o in S.objects if o not in n0]; activate(cs[0]); [o.select_set(True) for o in cs]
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
        n0=set(S.objects); G=globals()['g_'+k](); neck=k in('scarf','bow','medal'); G=[o for o in S.objects if o not in n0]
        if not neck:
            for o in G: o.parent=root
        bpy.context.view_layer.update()
        for o in allo:
            hold=o in (GRP['body'] if neck else GRP['head']); cast=neck and o in GRP['head']; o.hide_render=not(hold or cast); o.is_holdout=hold; o.visible_camera=hold
            for m in o.modifiers:
                if m.type=='PARTICLE_SYSTEM': m.show_render=hold or cast
        for o in SHUT+ARCS['blink']+ARCS['happy']: o.hide_render=True
        for o in S.objects:
            if o.type in('MESH','CURVE') and o not in allo: o.hide_render=o not in G
        P=[]; [P.append(o.matrix_world@Vector(c)+Vector((a,0,b))) for o in G for c in o.bound_box for a in(-.08,.08) for b in(-.08,.08)]
        b=pxbox(P); info[k]=b; shot(f'{OUT}/gear-{k}.png',b); json.dump({k:b},open(f'{OUT}/gear-{k}.json','w'))
    sys.exit()
if 'grin' in want:   # тот же кадр, вырезан вокруг рта
    only('head'); P=[root.matrix_world@Vector((x,y,z)) for x in(-.80,.84) for y in(-.9,-.5) for z in(-.17,-1.22)]
    for o in SHUT+ARCS['happy']: o.hide_render=False   # сміється з примруженими очима: край кадру збігається з ними
    for q in LIDS: q[0].hide_render=True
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
    setlid(2,50); shot(f'{OUT}/eye-{i:02d}.png',b); i+=1; setlid(lid,LOW_)
    for kind in ('blink','happy'):
        if kind=='blink':
            setlid(A.get('shut',-27),24); shot(f'{OUT}/eye-{i:02d}.png',b); i+=1; setlid(lid,LOW_); continue
        for o in SHUT: o.hide_render=False
        for q in LIDS: q[0].hide_render=True   # усмішка очима: лише дуга, без вік і їхніх кромок
        for q in ARCS: 
            for o in ARCS[q]: o.hide_render=q!=kind
        shot(f'{OUT}/eye-{i:02d}.png',b); i+=1
json.dump(info,open(f'{OUT}/{POSE}-{want[0]}.json','w'))
