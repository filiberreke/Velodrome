"""Pratende cartoonversie van de reporter met de regenboogtrui, voor de stand-ups in de mixed zone.

    python build_reporter.py        (pip install bpy numpy scipy opencv-python)

Gezicht, ogen en mond komen uit het bouwscript van de linker presentator, zodat ze in dezelfde stijl praat en knippert.
Haar, trui, armen en de micro van haar podcast She Rides zijn van haar. Uitvoer: game/euromax/presenters/presenter_reporter.glb.
"""
import sys, tempfile
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np, bpy
import build_presenters as bp

STYLE = r'''
import random
for o in list(bpy.context.scene.objects):
 if o.name.startswith(('Sleeve','Simple mitten','Thumb','Small shirt','Folded','Blue lanyard','Press pass','Red pass','Printed','Trouser','Rounded shoe','Hip','Expressive','Nostril')):
  bpy.data.objects.remove(o)
for name,col in [('Hair root',(.20,.108,.046)),('Hair mid',(.30,.170,.072)),('Hair end',(.40,.240,.105)),('Hair light',(.52,.335,.160)),('Hair dark',(.13,.068,.030)),
  ('Rose',(.56,.17,.16)),('Brow',(.21,.12,.058)),('Lens',(.012,.022,.035)),('Frame',(.016,.028,.048)),('Gold',(.80,.52,.10)),
  ('Blush1',(.80,.458,.322)),('Blush2',(.80,.436,.310)),('Blush3',(.80,.414,.298)),
  ('Rainbow blue',(.006,.28,.66)),('Rainbow red',(.69,.028,.045)),('Rainbow black',(.008,.01,.012)),('Rainbow yellow',(.88,.63,.015)),('Rainbow green',(.03,.29,.065)),
  ('Tee',(.80,.81,.83)),('Tee rib',(.66,.68,.72)),('Zip',(.09,.10,.12)),('Zip light',(.42,.45,.48)),('Pod peach',(.955,.660,.535)),('Pod pink',(.66,.28,.43)),('Pod light',(.94,.80,.76)),('Logo navy',(.009,.022,.138)),('Logo red',(.68,.012,.026)),('Logo yellow',(.92,.54,.012)),('Logo white',(.93,.93,.93))]:
 material(name,col)
def tint(name,col):
 M[name].node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*col,1)
tint('Skin',(.80,.48,.335)); tint('Ear accent',(.64,.30,.19)); tint('Hazel iris',(.135,.062,.024))
RAINBOW=['Rainbow blue','Rainbow red','Rainbow black','Rainbow yellow','Rainbow green']
# Iets smallere kin
head_o=bpy.data.objects['Mii inspired head']
for v in head_o.data.vertices:
 w=max(0,min(1,(1.34-v.co.z)/.16)); v.co.x*=1-.11*w*w
for o in bpy.context.scene.objects:
 base=o.name.split('.')[0]
 if base=='Soft lower lip':
  o.data.materials[0]=M['Rose']; o.data.bevel_depth=.0042
  pts=o.data.splines[0].bezier_points
  for i,p in enumerate(pts): p.co.z-=.015*math.sin(math.pi*i/(len(pts)-1))
 elif base=='Upper eyelid': o.data.materials[0]=M['Hair dark']; o.data.bevel_depth=.0024
# Open lach: onderste rand iets lager, met een rij boventanden
for kb in mouth.data.shape_keys.key_blocks:
 for i in range(N+1):
  t=i/N; v=kb.data[N+1+i]; v.co.z-=.015*math.sin(math.pi*t); v.co.y=face_y(v.co.x,v.co.z,.005)
new_from={o.name for o in bpy.context.scene.objects}
tv=[];tf=[];NT=30
for i in range(NT+1):
 t=.10+.80*i/NT; x=-.073+.146*t; arc=math.sin(math.pi*t); z=1.295-.014*arc
 d=.0125*math.sin(math.pi*i/NT)**.5 if 0<i<NT else 0
 for zz in (z-.0005,z-d-.001): tv.append((x,face_y(x,zz,.0064),zz))
for i in range(NT):tf.append((2*i,2*i+1,2*i+3,2*i+2))
teeth=mesh('Teeth strip',tv,tf,'Teeth')
sol=teeth.modifiers.new('t','SOLIDIFY');sol.thickness=.0016;sol.offset=0;bpy.context.view_layer.objects.active=teeth;bpy.ops.object.modifier_apply(modifier=sol.name)
line('Upper lip',[(-.073+.146*i/16,face_y(-.073+.146*i/16,1.295-.014*math.sin(math.pi*i/16),.006),1.295-.014*math.sin(math.pi*i/16)+.001) for i in range(17)],.0022,'Rose')
# Zachte wenkbrauwen
for side in [-1,1]:
 top=[];bot=[]
 for i in range(17):
  t=i/16; x=side*(.043+.100*t); z=1.508+.012*math.sin(math.pi*min(1,t*.78))-.006*max(0,t-.7)/.3
  h=.0062*(1-.65*t)
  top.append((x,face_y(x,z+h,.005),z+h)); bot.append((x,face_y(x,z-h,.005),z-h))
 pts=top+bot[::-1]
 mesh('Expressive brown eyebrow',pts,[(i,i+1,32-i,33-i) for i in range(16)],'Brow',False)
# wimpers, neusgaatjes en blosjes
for side in [-1,1]:
 x=side*.139
 line('Upper eyelid',[(x-side*.004,face_y(x,1.449,.006),1.449),(x+side*.012,face_y(x+side*.010,1.459,.008),1.461)],.0024,'Hair dark')
 sphere('Nostril hint',(side*.015,face_y(side*.015,1.366,.001),1.366),(.0045,.0012,.0022),'Ear accent',20,10)
 for k,(rx,rz) in enumerate([(.050,.033),(.036,.023),(.021,.013)]):
  cx=side*.138; cz=1.352
  vv=[(cx,face_y(cx,cz,.0012+k*.0005),cz)]
  for j in range(40):
   a=math.tau*j/40; xx=cx+rx*math.cos(a); zz=cz+rz*math.sin(a); vv.append((xx,face_y(xx,zz,.0012+k*.0005),zz))
  mesh('Cheek',vv,[(0,j+1,(j+1)%40+1) for j in range(40)],'Blush%d'%(k+1))
# Haar: zonder pony, scheiding opzij, links voor het oor, rechts erachter, golvende punten
def interp(t,pts):
 for (a0,z0),(a1,z1) in zip(pts,pts[1:]):
  if t<=a1:
   u=max(0,(t-a0)/(a1-a0));u=u*u*(3-2*u);return z0+(z1-z0)*u
 return pts[-1][1]
def low_edge(a):
 a=(a+math.pi)%math.tau-math.pi; t=abs(a)
 if a<0: z=interp(t,[(0,1.628),(.30,1.642),(.60,1.615),(.88,1.545),(1.06,1.40),(1.22,1.19),(1.45,1.105),(2.0,1.095),(math.pi,1.11)])
 else: z=interp(t,[(0,1.628),(.30,1.660),(.62,1.622),(.90,1.548),(1.08,1.40),(1.24,1.19),(1.47,1.105),(2.0,1.095),(math.pi,1.11)])
 return z
TOP=HC+RZ+.040
def hair_point(a,q,grow):
 low=low_edge(a); z=low+(TOP-low)*q
 c=max(-1,min(1,(z-HC)/(RZ+.040)))
 r=math.sqrt(max(0,1-c*c)) if z>=HC else 1.0-.05*((HC-z)/.30)**2
 wave=-.010*max(0,min(1,(1.20-z)/.10))
 r=r*(1+.0)
 return ((RX+.022+grow+wave)*r*math.sin(a),.022-(RY+.026+grow+wave)*r*math.cos(a),z)
N_=180;J=45
for name,j0,j1 in [('Hair end',0,17),('Hair mid',17,32),('Hair root',32,45)]:
 verts=[];faces=[]
 for j in range(j0,j1+1):
  for i in range(N_):verts.append(hair_point(math.tau*i/N_,j/J,0))
 for j in range(j1-j0):
  for i in range(N_):faces.append((j*N_+i,j*N_+(i+1)%N_,(j+1)*N_+(i+1)%N_,(j+1)*N_+i))
 hb=mesh('Bob hair',verts,faces,name)
 sol=hb.modifiers.new('Volume','SOLIDIFY');sol.thickness=.014;sol.offset=0;bpy.context.view_layer.objects.active=hb;bpy.ops.object.modifier_apply(modifier=sol.name)
rng=random.Random(7)
for k in range(120):
 a=rng.uniform(-math.pi,math.pi); q0=rng.uniform(.01,.50); q1=min(.97,q0+rng.uniform(.35,.65)); bend=rng.uniform(-.025,.025)
 line('Hair strand',[hair_point(a+bend*(1-u),q0+(q1-q0)*u,.0080) for u in (0,.25,.5,.75,1)],rng.uniform(.0012,.0020),rng.choice(['Hair end','Hair mid','Hair mid','Hair light','Hair light','Hair root']))
# lokken die vanuit de scheiding naar opzij vallen, zo blijft de rand zacht
for side in [-1,1]:
 for k in range(5):
  a0=.30+side*.03*k; a1=.30+side*(.55+.16*k) if side>0 else .30-(.55+.20*k)
  line('Hair sweep',[hair_point(a0+(a1-a0)*u,max(.015,(.82-.05*k)*(1-u)**1.3+.03),.0095) for u in (0,.2,.4,.6,.8,1)],.0055-.0005*k,['Hair mid','Hair light','Hair end','Hair mid','Hair light'][k])
line('Hair part',[hair_point(.30,q,.0090) for q in (.02,.3,.6,.9,.99)],.0022,'Hair dark')
# de oren zitten onder het haar
for o in list(bpy.context.scene.objects):
 if o.name.split('.')[0] in ('Ear','Inner ear'): bpy.data.objects.remove(o)
face_names.update(o.name for o in bpy.context.scene.objects if o.name not in new_from)
# Regenboogband over de borst, op het truitje gelegd
def chest(x,z):
 hit,p,n,i=shirt.ray_cast(Vector((x,-.5,z)),Vector((0,1,0)))
 return (x,p.y-.0035,z) if hit else (x,.015-.09,z)
for k,name in enumerate(RAINBOW):
 z1=.925-k*.026; z0=z1-.026
 verts=[];faces=[];NX=40
 for i in range(NX+1):
  x=-.160+.320*i/NX; verts.append(chest(x,z0)); verts.append(chest(x,z1))
 for i in range(NX):faces.append((2*i,2*i+2,2*i+3,2*i+1))
 mesh('Chest rainbow',verts,faces,name)
# Truitje een stuk opengeritst, met een wit T-shirt met ronde hals eronder
V0,V1=.878,1.016
def half(z): return .006+.066*max(0,min(1,(z-V0)/(V1-V0)))**.85
def strip(name,xa,xb,z0,z1,mat,lift,n=18):
 verts=[];faces=[]
 for i in range(n+1):
  z=z0+(z1-z0)*i/n
  for j in range(9):
   x=xa(z)+(xb(z)-xa(z))*j/8; p=chest(x,min(z,1.012)); verts.append((x,p[1]-lift,z))
 for i in range(n):
  for j in range(8):k=i*9+j;faces.append((k,k+1,k+10,k+9))
 o=mesh(name,verts,faces,mat)
 sol=o.modifiers.new('d','SOLIDIFY');sol.thickness=.0016;sol.offset=0;bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=sol.name)
strip('Chest tee',lambda z:-half(z),half,V0,V1,'Tee',.0048)
for k in range(-6,7):
 x=k*.010
 pts=[(x,chest(x,z)[1]-.0064,z) for z in [V0+(1.0-V0)*i/10 for i in range(11)] if half(z)>abs(x)+.004]
 if len(pts)>1: line('Chest tee rib',pts,.0006,'Tee rib')
bpy.ops.mesh.primitive_torus_add(location=(0,.018,1.022),major_radius=.078,minor_radius=.0075,major_segments=56,minor_segments=10)
finish(bpy.context.object,'Chest tee neck','Tee rib')
for side in [-1,1]:
 edge=lambda z,d,side=side: side*(half(z)+d)
 strip('Chest flap',lambda z:edge(z,0),lambda z:edge(z,.020),V0,V1,'Shirt',.0085)
 for k,name in enumerate(RAINBOW):
  strip('Chest collar',lambda z,k=k:edge(z,.002+k*.0042),lambda z,k=k:edge(z,.0062+k*.0042),.952,1.024,name,.0105,8)
 zs=[V0+(V1-V0)*i/14 for i in range(15)]
 line('Chest zip',[(edge(z,0),chest(edge(z,0),min(z,1.012))[1]-.0105,z) for z in zs],.0016,'Zip')
p=chest(half(V0+.01),V0+.01); sphere('Chest zip pull',(half(V0+.01),p[1]-.013,V0+.002),(.005,.004,.012),'Zip light',16,10)
line('Chest zip closed',[(0,chest(0,z)[1]-.0095,z) for z in (.80,.84,V0)],.0018,'Zip')
# Armen: links losjes langs het lijf, rechts geplooid met de micro
def band(a,b,r,mat):
 a,b=Vector(a),Vector(b);d=b-a
 bpy.ops.mesh.primitive_cylinder_add(vertices=32,radius=r,depth=d.length,location=(a+b)/2,end_fill_type='NOTHING')
 o=bpy.context.object;o.rotation_euler=d.to_track_quat('Z','Y').to_euler();finish(o,'Sleeve band',mat)
 for f in o.data.polygons:f.use_smooth=True
def sleeve(shoulder,elbow,wrist):
 s,e,w=Vector(shoulder),Vector(elbow),Vector(wrist)
 capsule('Sleeve',s,s.lerp(e,.55),.060,'Shirt')
 for k,name in enumerate(RAINBOW): band(s.lerp(e,.55+k*.065),s.lerp(e,.615+k*.065),.0615,name)
 capsule('Sleeve skin',s.lerp(e,.80),e,.046,'Skin'); capsule('Sleeve skin',e,w,.039,'Skin')
sleeve((.165,.015,.93),(.245,.005,.72),(.255,-.04,.55))
sphere('Simple mitten hand',(.258,-.048,.50),(.050,.048,.062),'Skin',32,20)
sleeve((-.165,.015,.93),(-.262,-.065,.715),(-.140,-.215,.772))
sphere('Simple mitten hand',(-.115,-.232,.785),(.056,.050,.052),'Skin',32,20)
sphere('Thumb',(-.085,-.256,.809),(.021,.023,.033),'Skin',24,16)
# Micro met EuroMax Cycling-logo op het blokje
capsule('Chest mic handle',(-.123,-.238,.722),(-.095,-.250,.847),.019,'Frame')
MX,MY,MZ=-.087,-.255,.875
SIDE=.112
def box(name,p,s,mat):
 bpy.ops.mesh.primitive_cube_add(size=1,location=p);o=bpy.context.object;o.scale=s;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 bev=o.modifiers.new('r','BEVEL');bev.width=.006;bev.segments=2;bpy.ops.object.modifier_apply(modifier=bev.name);return finish(o,name,mat)
box('Chest mic flag',(MX,MY,MZ),(SIDE+.008,.066,SIDE+.008),'Pod peach')
front=MY-.033
# Het logo van haar podcast She Rides, als gekleurde vlakjes: de figuren gebruiken enkel puntkleuren.
import cv2, numpy as np
px=cv2.cvtColor(cv2.imread(LOGO),cv2.COLOR_BGR2RGB); G_=220
px=cv2.resize(px,(G_,G_),interpolation=cv2.INTER_CUBIC).astype(float)
peach=np.median(px[:12,:12].reshape(-1,3),axis=0)
pink=np.array([214.,152.,176.]); light=np.array([250.,232.,228.])
dist=np.stack([np.linalg.norm(px-c,axis=2) for c in (peach,pink,light)])
kind=dist.argmin(axis=0)
for k,mat in ((1,'Pod pink'),(2,'Pod light')):
 verts=[];faces=[]
 for row in range(G_):
  col=0
  while col<G_:
   if kind[row,col]!=k: col+=1; continue
   end=col
   while end<G_ and kind[row,end]==k: end+=1
   x0=MX-SIDE/2+SIDE*col/G_; x1=MX-SIDE/2+SIDE*end/G_; z1=MZ+SIDE/2-SIDE*row/G_; z0=z1-SIDE/G_
   n=len(verts); y=front-.0012
   verts+=[(x0,y,z0),(x1,y,z0),(x1,y,z1),(x0,y,z1)]; faces.append((n,n+1,n+2,n+3)); col=end
 me=bpy.data.meshes.new('logo');me.from_pydata(verts,[],faces);me.update()
 o=bpy.data.objects.new('Chest logo',me);bpy.context.collection.objects.link(o);me.materials.append(M[mat])
capsule('Chest mic neck',(-.087,-.255,.907),(-.083,-.255,.942),.016,'Frame')
sphere('Chest mic foam',(-.080,-.256,.962),(.038,.036,.042),'Headset',32,20)
'''

def load(which):
    src = (bp.SOURCES / "build_left_seated.py").read_text()
    face = src[:src.index("# Close shave covering")]
    finish = src[src.index("# Convert curves and batch"):src.index("# Pose arms before batching")]
    fake = Path(tempfile.mkdtemp()) / "a/b/c/x.py"; space = {"__file__": str(fake), "__name__": "bron"}
    space["LOGO"] = str(Path(__file__).with_name("she_rides.jpg"))
    exec(compile(face + STYLE + finish, "reporter", "exec"), space)
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]

if __name__ == "__main__":
    bp.load = load
    bp.NECK = np.array([0.0, 0.015, 1.09])
    bp.HIDDEN = ("Trouser",)
    bp.build("reporter", "reporter")
