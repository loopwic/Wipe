"""Rebuild the editable 14-inch model and its runtime USDZ with Blender 5.2."""
from pathlib import Path
from math import sin, cos, pi, radians, sqrt
from collections import defaultdict
import json, sys, subprocess
import bpy
from mathutils import Matrix, Vector
from mathutils.geometry import tessellate_polygon

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / 'Wipe' / 'Studio'
TEMP = Path(sys.argv[1]).resolve()
TEMP.mkdir(exist_ok=True, parents=True)
OUT.mkdir(exist_ok=True, parents=True)
subprocess.run(['xcrun', 'swift', str(HERE / 'KeyLayout.swift'), str(TEMP)], check=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 0.001  # all dimensions below are millimetres
bpy.context.preferences.filepaths.save_version = 0
identity = Matrix.Identity(4)
hinge = Matrix.Translation((0,104.4,0.5)) @ Matrix.Rotation(pi/2, 4,'X')
parts = defaultdict(list)
materials = {}

def material(name, value, metal, rough):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*value,1)
    mat.metallic,mat.roughness = metal,rough
    node = mat.node_tree.nodes.get('Principled BSDF')
    node.inputs['Base Color'].default_value = mat.diffuse_color
    node.inputs['Roughness'].default_value = rough
    node.inputs['Metallic'].default_value = metal
    if name in ('Hinge','LidSeal'):
        node.inputs['Specular IOR Level'].default_value=.05
    if name in ('KeyWell','Keycaps','Socket'):
        node.inputs['Specular IOR Level'].default_value=.04
    if name in ('PortLining','Ceramic','Index'):
        node.inputs['Specular IOR Level'].default_value={'PortLining':.08,'Ceramic':.105,'Index':.09}[name]
    if name=='LidGlass':
        node.inputs['Alpha'].default_value=.035
        mat.diffuse_color=(*value,.035)
    materials[name] = mat

# Space Black. Match the sRGB tints in StudioModel in Blender's linear space.
def linear(hex_color):
    return tuple(((channel/255+.055)/1.055)**2.4 for channel in bytes.fromhex(hex_color))

material('Alloy', linear('3f4146'), .94,.318)
anodized=materials['Alloy'].node_tree.nodes.get('Principled BSDF')
anodized.inputs['Coat Weight'].default_value=.08
anodized.inputs['Coat Roughness'].default_value=.435
material('DiamondCut', linear('595c61'), .85,.418)
material('Seal', (.012,.012,.015), .04,.61)
material('PortLining', linear('232428'), .28,.50)
material('Hinge', linear('17171a'), .04,.66)
material('Trackpad', linear('37383e'), .48,.46)
for key_surface in ('KeyWell','Keycaps'):
    material(key_surface,linear('101114'),0,.62)
material('Index', linear('2c2d30'), .16,.52)
material('Ceramic', linear('101114'), 0,.345)
material('Speaker', linear('3f4146'), .94,.318)
material('Socket', linear('050507'), 0,.78)
material('Contacts', linear('937447'), .71,.41)
material('LidAlloy', linear('4d4f55'), .82,.49)
material('LidSeal', linear('121215'), .0,.70)
material('LidBezel', (.002,.002,.003), .09,.19)
material('LidOLED', (.001,.001,.002), .0,.3)
material('LidGlass', (.005,.007,.012), .0,.06)
material('LidIsland', (.001,.001,.002), .01,.16)
material('LidLens', (.008,.015,.036), .38,.12)
material('LidCoating', (.052,.082,.14), .58,.13)

def outline(w,h,r,n=12,side_break=None):
    for corner in range(4):
        x = (w*.5-r) * (1 if corner in (0,3) else -1)
        y = (h*.5-r) * (1 if corner < 2 else -1)
        for j in range(n+1):
            a = (corner+j/n)*pi/2
            yield x+r*cos(a), y+r*sin(a)
        if side_break is not None and corner in (1,3):
            yield (-w*.5 if corner==1 else w*.5),side_break

def part(name, verts, faces, group, sharp=False):
    m=bpy.data.meshes.new(name)
    m.from_pydata(verts,[],faces)
    m.update()
    obj=bpy.data.objects.new(name,m)
    scene.collection.objects.link(obj)
    if group:
        parts[group].append(obj)
        m.materials.append(materials[group])
    for f in m.polygons:
        f.use_smooth = not sharp
    return obj

def solid(group,center,w,h,r,levels,n=12,transform=identity,name=None,dish=0,
          cap_bottom=True,cap_top=True,side_break=None):
    # Rings along Z define the machined bottom roll, side walls and top edge.
    verts,faces=[],[]
    def add_ring(coords):
        start=len(verts)
        verts.extend(transform @ (Vector(center)+Vector(coord)) for coord in coords)
        count=len(verts)-start
        if not start:
            if cap_bottom: faces.append(tuple(reversed(range(count))))
            return
        for j in range(count):
            a,b=start+j,start+(j+1)%count
            faces.append((a-count,b-count,b,a))
    for z,inset in levels:
        points=list(outline(w-inset*2,h-inset*2,max(.001,r-inset),n,side_break))
        add_ring((x,y,z) for x,y in points)
    if dish:
        for j in range(1,7):
            t=1-j/7
            add_ring((x*t,y*t,z-dish*(1-t*t)**2) for x,y in points)
    length=len(points)
    if cap_top: faces.append(tuple(range(len(verts)-length,len(verts))))
    return part(name or group or 'Tool',verts,faces,group)

def plate(group,center,w,h,d,r,b=0,n=12,**kwargs):
    r=min(r,w*.4999,h*.4999)
    b=min(d*.49,b,r*.95)
    levels=[(-d/2,0),(d/2,0)]
    if b:
        levels=[(-d/2+b*(1-cos(a*pi/12)), b*(1-sin(a*pi/12))) for a in range(7)]
        levels+=[(-z,t) for z,t in reversed(levels)]
    return solid(group,center,w,h,r,levels,n,**kwargs)

def cut(obj, tool):
    modifier=obj.modifiers.new('Recess','BOOLEAN')
    modifier.operation='DIFFERENCE'
    modifier.solver='EXACT'
    modifier.object=tool
    with bpy.context.temp_override(object=obj,active_object=obj):
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.data.objects.remove(tool,do_unlink=True)

def uv(obj,project):
    mesh=obj.data
    layer=mesh.uv_layers.new(name='st')
    coords=[project(v.co) for v in mesh.vertices]
    for loop in mesh.loops:
        layer.data[loop.index].uv=coords[loop.vertex_index]

def deck_uv(p):
    return p.x/310.8+.5, p.y/216.3+.5

def keyboard_uv(p):
    return p.x/275.2+.5, (p.y-34.9)/110.8+.5

# The main shell has a long lower blend and a narrow polished upper break.
levels=[(-10+4.62*(1-cos(a*pi/48)),4.62*(1-sin(a*pi/48))) for a in range(25)]
levels += [(-.38+.38*sin(a*pi/20),.38*(1-cos(a*pi/20))) for a in range(11)]
shell=solid('Alloy',(0,0,0),310.8,216.3,11.4,levels,n=36,name='Unibody')
cut(shell,plate(None,(0,34.9,.1),279.4,114.68,4.8,4.3,.34))
cut(shell,plate(None,(0,-64,.1),124.8,78,3.1,5.1,.20))
# The front lip is a rolled scoop cut into the leading edge.
cut(shell,plate(None,(0,-109.8,1),55.1,9.55,9.15,4.7,3.4,n=20))
plate('Seal',(0,-64,-1.05),124.65,77.85,.64,5,.15)
pad=plate('Trackpad',(0,-64,-.365),123.96,77.16,.65,4.74,.11,n=18)
uv(pad,deck_uv)
# One continuous curved cover. It meets the deck at z=0 and stays below
# the moving lower lip of the lid, including at the ends of the hinge.
solid('Hinge',(0,103.35,0),238.4,6.8,2.1,
      [(0,0),(.12,.06),(.24,.22),(.32,.47),(.35,.86)],n=20,cap_bottom=False)
for direction in [-1,1]:
    for yy in [-85,85]:
        plate('Seal',(direction*129,yy,-10.58),18.5,18.5,1.44,9.23,.68,n=20)
    # Inset the perforated zone instead of overlaying a film 26μm above the deck.
    cut(shell,plate(None,(147.4*direction,34.9,.02),12.56,106.6,.60,.36))
    grille=plate('Speaker',(147.4*direction,34.9,-.105),12.56,106.6,.21,.36)
    for face in grille.data.polygons: face.use_smooth=False
    uv(grille,lambda p: ((p.x-147.4*direction)/12.56+.5,(p.y-34.9)/106.6+.5))
# Local X follows the row of connectors, Y points up and Z points out.
# Generate the cutter, return and socket from the same cross-section.
def opening(direction, kind, offset, w, h, r, y=-3.1):
    x=direction*(108.15-offset)
    basis=Matrix.Translation((direction*155.4,0,0)) @ Matrix.Rotation(direction*pi/2,4,'Z') @ Matrix.Rotation(pi/2,4,'X')
    def sweep(group,profile,closed=False):
        obj=solid(group,(0,0,0),w,h,r,profile,cap_bottom=group is None,
                  cap_top=closed or group is None,name=kind+' '+(group or 'tool'),
                  side_break=-.58 if kind=='HDMI' else None)
        for vertex in obj.data.vertices:
            q=vertex.co.copy()
            if kind=='HDMI':
                # The connector narrows below the tongue, including the lining.
                q.x*=1-.109*max(0,-q.y-.58)
            q.x+=x
            q.y+=y
            if kind=='Vent':
                # Trace the 4.62 mm roll, keeping a constant reveal at both lips.
                q.z+=sqrt(4.62**2-(q.y+5.38)**2)-4.62
            vertex.co=basis@q
        obj.data.update()
        if closed: obj.data.polygons[-1].use_smooth=False
        return obj

    # The cutter extends past the skin. Its rear face stays behind the socket.
    sweep_depth=1.6 if kind=='Vent' else 3.6
    cut(shell,sweep(None,[(-sweep_depth,0),(.5,0)]))
    if kind=='Vent':
        sweep('Socket',[(-.12,.008),(-.024,.008),(-.024,.038),(-.11,.066),
                        (-1.3,.066),(-1.34,.12)],closed=True)
        return
    # Fold a narrow graphite lip back into a hollow, shadowed well. Only
    # MagSafe has exposed contact pins. No metal strip across the SD slot.
    depth=.94 if kind=='MagSafe' else 3.05
    sweep('PortLining',[(-.3,.012),(-.12,.012),(-.095,.04),(-.095,.08),(-.14,.125),(-.24,.14)])
    sweep('Socket',[(-.24,.14),(-.35,.14),(-depth+.07,.14),(-depth,.2)],closed=True)
    if kind in ('USB','HDMI'):
        plate('Index',(x,y,-2.12),w-2.15,.47,2.08,.215,.072,n=6,transform=basis)
    elif kind=='MagSafe':
        plate('PortLining',(x,y,-.79),15.16,2.56,.48,1.27,.11,transform=basis)
        plate('Socket',(x,y,-.53),10.42,1.41,.21,.7,.08,transform=basis)
        for j in range(-2,3):
            plate('Contacts',(x+j*1.7,y,-.431),.44,.44,.24,.219,.065,n=8,transform=basis)

opening(-1,'MagSafe',24.5,15.8,3.1,1.54)
opening(-1,'USB',41.2,8.8,2.9,1.44)
opening(-1,'USB',55.2,8.8,2.9,1.44)
opening(-1,'Audio',67.9,3.66,3.66,1.829)
opening(1,'HDMI',25,14.3,4.35,.42)
opening(1,'USB',42,8.8,2.9,1.44)
opening(1,'SD',65,25.2,2.48,.34)
# Small chamfers around keyboard pocket, glass trackpad and port mouths.
bevel=shell.modifiers.new('Polished break','BEVEL')
bevel.width=.075
bevel.segments=3
bevel.limit_method='ANGLE'
bevel.angle_limit=radians(38)
bevel.use_clamp_overlap=False
bevel.harden_normals=True
with bpy.context.temp_override(object=shell,active_object=shell):
    bpy.ops.object.modifier_apply(modifier=bevel.name)
# Cut the vents after beveling. A second bevel across the short segments
# of the bottom roll would intersect the vent lip at the rounded ends.
for side in [-1,1]:
    opening(side,'Vent',126.3,87.6,1.13,.56,y=-6.94)
# Keep the deck AO on the upper face only. For the rolled edge and
# the small machined recesses, project along the dominant face normal.
uv(shell,deck_uv)
mesh=shell.data
# Keep the curved shoulder and the trackpad pocket on the same mesh in
# Blender. The finish follows the actual bevel, including the rounded corners.
mesh.materials.clear()
mesh.materials.append(materials['Alloy'])
mesh.materials.append(materials['DiamondCut'])
for f in mesh.polygons:
    c=f.center
    # Distance from the inner rectangle of the 11.4 mm corner radius.
    shoulder=max(abs(c.x)-144,0)**2 + max(abs(c.y)-96.75,0)**2 > 10.88**2
    pocket=abs(c.x)<64 and -104<c.y<-24
    cut_edge=(shoulder and -.379<c.z<0 and .1<f.normal.z<.995)
    pad_edge=(pocket and -.079<c.z<0 and .1<f.normal.z<.975)
    f.material_index=1 if cut_edge or pad_edge else 0
    if f.normal.z > .98 and f.center.z > -.025: continue
    for i in f.loop_indices:
        v=mesh.vertices[mesh.loops[i].vertex_index].co
        length = v.y if abs(f.normal.x)>abs(f.normal.y) else v.x
        mesh.uv_layers.active.data[i].uv = (length/350+.5,.05+v.z/225)

# UV0 locates the unique deck shadow. UV1 repeats only the fine grain;
# four periods per axis preserve the pitch without a full-size noise map.
grain_uv=mesh.uv_layers.new(name='st1',do_init=False)
for i,coord in enumerate(mesh.uv_layers['st'].data):
    grain_uv.data[i].uv=4*coord.uv
mesh.uv_layers.active_index=0

print('Shell:',len(shell.data.vertices),'vertices',flush=True)
well=plate('KeyWell',(0,34.9,-1.37),279.08,114.36,1.51,4.14,.39)
uv(well,keyboard_uv)
for key in json.loads((TEMP/'keys.json').read_text()):
    x,y,w,h=[key[field]*10 for field in ('x','y','w','h')]
    y+=34.9
    label=key['legend']
    # A shallow concavity in the cap face is modelled with ten additional rings.
    cap=solid('Keycaps',(x,y,0),w,h,2.04,
              [(-.74,.08),(-.65,0),(.17,0),(.36,.035),(.49,.122),(.60,.26),(.65,.48),(.66,.65)],
              n=5,dish=.105 if label!='touchID' else 0,name='Key '+(label or 'Space'))
    # Keep the same UV at the face of every glyph. The vertical sidewalls
    # sample an empty margin rather than the next key in lower mip levels.
    uv(cap,keyboard_uv)
    for face in cap.data.polygons:
        if face.normal.z < .45:
            for i in face.loop_indices:
                cap.data.uv_layers.active.data[i].uv=(.494,.082)
    if label=='touchID':
        plate('PortLining',(x,y,.672),10.24,10.24,.134,5.119,.056,n=18)
        plate('Ceramic',(x,y,.709),9.7,9.7,.13,4.849,.055,n=18)
    if label in ('F','J'):
        plate('Index',(x,y-5.6,.63),3.49,.55,.28,.27,.125,n=5)
    if label=='⇪':
        plate('Index',(x-10.8,y+4.5,.675),1.21,1.21,.14,.6,.06,n=8)
print('Keyboard complete',flush=True)

# One continuous profile from the back of the lid to the cover glass.
# The alloy and seal share a ring, with no hidden plates or overlapping rolls.
lid_w,lid_h,lid_r=310.8,212.5,11.6
lid_center=(0,lid_h/2,0)
rim,seat,lip=.64,.7,.85
panel_z,glass_z=2.09,2.19
back=[(-1.515+1.11*(1-cos(a*pi/16)),1.11*(1-sin(a*pi/16))) for a in range(9)]
# A narrow edge break and a flat land keep the rim visible in a small preview.
front=[(1.315+.2*sin(a*pi/12),.2*(1-cos(a*pi/12))) for a in range(7)]
joint=(1.515,rim)
lid=solid('LidAlloy',lid_center,lid_w,lid_h,lid_r,back+front+[joint],
          n=32,transform=hinge,cap_top=False)
uv(lid,lambda p:(p.x/lid_w+.5,(p.z-hinge.translation.z)/lid_h))
solid('LidSeal',lid_center,lid_w,lid_h,lid_r,
      [joint,(1.56,rim),(1.94,rim),(2.03,.66),(panel_z,seat),(2.16,.77),(glass_z,lip)],
      n=32,transform=hinge,cap_bottom=False,cap_top=False)

def contour(cx,cy,w,h,r,n=24):
    return [Vector((x+cx,y+cy,0)) for x,y in outline(w,h,r,n)]

def inlay(name, outer, hole=None, depth=panel_z):
    loops=[outer] if hole is None else [outer,hole[::-1]]
    points=[v for loop in loops for v in loop]
    vertices=[hinge @ Vector((v.x,v.y,depth)) for v in points]
    faces=[]
    for tri in tessellate_polygon(loops):
        a,b,c=tri
        z=(points[b]-points[a]).cross(points[c]-points[a]).z
        if abs(z)>1e-10: faces.append((a,b,c) if z>0 else (c,b,a))
    return part('Lid'+name,vertices,faces,'Lid'+name,sharp=True)

def lid_contour(inset):
    return contour(0,lid_h/2,lid_w-2*inset,lid_h-2*inset,lid_r-inset,32)

frame=lid_contour(seat)
panel=contour(0,109,302.4,198.6,7.8,32)
island=contour(0,203.45,11.8,5.64,2.819,20)
lens=contour(0,203.45,2.24,2.24,1.119,12)
coat=contour(-.21,203.64,.59,.43,.214,8)
inlay('Bezel',frame,panel)
screen=inlay('OLED',panel,island)
uv(screen,lambda p:(p.x/302.4+.5,(p.z-109.5)/198.6+.5))
inlay('Island',island,lens)
inlay('Lens',lens,coat)
inlay('Coating',coat)
inlay('Glass',lid_contour(lip),depth=glass_z)
# Combine by optical material for efficient draw submission. The editable
# .blend retains each switch and port part; fusion applies only to export.
scene.render.engine='CYCLES'
scene.cycles.samples=32
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'MacBookPro14.blend'),compress=True)
# Bake against the undecorated mesh. The materials do not participate in
# ambient occlusion, and the source for the editable file stays unmerged.
subprocess.run([sys.executable,str(HERE/'bake_ao.py')],check=True)
subprocess.run([sys.executable,str(HERE/'studio_maps.py'),str(TEMP)],check=True)

def connect(group,socket,filename,kind='color',slot=0):
    tree=materials[group].node_tree
    target=tree.nodes.get('Principled BSDF')
    image=tree.nodes.new('ShaderNodeTexImage')
    image.image=bpy.data.images.load(str(OUT/(filename+'.png')))
    image.location=(-700,220-330*slot)
    if kind!='color': image.image.colorspace_settings.name='Non-Color'
    source=image.outputs['Color']
    if kind=='normal':
        decoder=tree.nodes.new('ShaderNodeNormalMap')
        decoder.location=(-330,220-330*slot)
        decoder.uv_map='st1'
        tree.links.new(source,decoder.inputs['Color'])
        source=decoder.outputs['Normal']
    tree.links.new(source,target.inputs[socket])
    return image

# Embed legends, perforations and wallpaper for USD viewers. Wipe adds the
# optical layers, roughness, normal and AO maps when the model is loaded.
connect('Keycaps','Base Color','Keys')
connect('Speaker','Base Color','Perforation')
connect('LidOLED','Emission Color','Aperture')
materials['LidOLED'].node_tree.nodes.get('Principled BSDF').inputs['Emission Strength'].default_value=1.1
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'MacBookPro14.blend'),compress=True)
# RealityKit assigns one surface per exported group. Merge the shoulder
# with the trackpad chamfer, without a second overlay mesh.
before=set(scene.objects)
with bpy.context.temp_override(object=shell,active_object=shell,selected_editable_objects=[shell]):
    bpy.ops.mesh.separate(type='MATERIAL')
other,=set(scene.objects)-before
parts['Alloy'].remove(shell)
for piece in (shell,other):
    parts[piece.data.materials[0].name].append(piece)
for group,objects in parts.items():
    if len(objects)>1:
        with bpy.context.temp_override(active_object=objects[0],selected_editable_objects=objects):
            bpy.ops.object.join()
    obj=objects[0]
    obj.name=obj.data.name=group
    obj.data.transform(Matrix.Scale(.001,4))
scene.unit_settings.scale_length=1.0
bpy.ops.wm.usd_export(filepath=str(OUT/'MacBookPro14.usdz'),convert_orientation=True,
    export_global_up_selection='Y', export_global_forward_selection='NEGATIVE_Z',
    triangulate_meshes=True, export_custom_properties=False, export_materials=True,
    merge_parent_xform=True,root_prim_path='/MacBookPro')
print('USDZ:',sum(len(o.data.polygons) for o in scene.objects),'faces',flush=True)

# Restore the individual keys for authoring. Keep normal/roughness and the
# studio light editable in Blender without shipping another copy in USDZ.
bpy.ops.wm.open_mainfile(filepath=str(HERE/'MacBookPro14.blend'))
materials=bpy.data.materials
tree=materials['Alloy'].node_tree
coords=tree.nodes.new('ShaderNodeUVMap')
coords.uv_map='st1'
coords.location=(-1020,140)
normal=connect('Alloy','Normal','AlloyNormal','normal')
roughness=connect('Alloy','Roughness','AlloyRoughness','scalar',1)
for tex in (normal,roughness):
    tree.links.new(coords.outputs['UV'],tex.inputs['Vector'])
connect('Keycaps','Roughness','KeyRoughness','scalar',1)
scene=bpy.context.scene
scene.world=bpy.data.worlds.new('Atelier')
nodes=scene.world.node_tree
sky=nodes.nodes.new('ShaderNodeTexEnvironment')
sky.image=bpy.data.images.load(str(OUT/'Atelier.hdr'))
sky.location=(-580,250)
nodes.links.new(sky.outputs['Color'],nodes.nodes['Background'].inputs['Color'])
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_distance=550
        area.spaces.active.region_3d.view_location=(0,0,82)
bpy.ops.file.make_paths_relative()
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'MacBookPro14.blend'),compress=True)
