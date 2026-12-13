"""Bake hemispherical visibility against the actual chassis and keys with Cycles."""
import bpy
from pathlib import Path
import numpy as np
from PIL import Image
import sys
root = Path(__file__).resolve().parent
out = root.parent/'Wipe'/'Studio'
bpy.ops.wm.open_mainfile(filepath=str(root/'MacBookPro14.blend'))
scene=bpy.context.scene
scene.render.engine="CYCLES"
scene.cycles.samples=32
scene.cycles.device='CPU'
scene.render.bake.margin=1
scene.render.bake.use_clear=True
scene.world=bpy.data.worlds.new('Bounce')
if hasattr(scene.world,"light_settings"): scene.world.light_settings.distance=32
bpy.ops.object.select_all(action='DESELECT')
def bake(name,center,w,h,nx,ny):
    bpy.ops.mesh.primitive_plane_add(size=2,location=center)
    plane=bpy.context.object
    plane.scale=(w/2,h/2,1)
    mat=bpy.data.materials.new('BakeTarget')
    plane.data.materials.append(mat)
    image=bpy.data.images.new('Visibility',width=nx,height=ny,float_buffer=True,alpha=False,is_data=True)
    image.colorspace_settings.name='Non-Color'
    tex=mat.node_tree.nodes.new('ShaderNodeTexImage')
    tex.image=image
    mat.node_tree.nodes.active=tex
    bpy.ops.object.bake(type='AO', margin=1)
    pixels=np.empty(nx*ny*4,dtype=np.float32)
    image.pixels.foreach_get(pixels)
    values=pixels.reshape(ny,nx,4)[::-1,:,0].copy()
    print(name,np.percentile(values,[0,5,25,50,98,100]),flush=True)
    # Average the Monte Carlo noise while retaining pocket and key edges.
    for _ in range(3 if name!='FloorAO' else 14):
        tmp=np.pad(values,1,mode='edge')
        values=(values*4+tmp[:-2,1:-1]+tmp[2:,1:-1]+tmp[1:-1,:-2]+tmp[1:-1,2:])/8
    if name=='DeckAO':
        # The open display masks the rear softbox more than a uniform sky.
        # Fade this extra occlusion out over the narrow strip behind the keys.
        rear=(np.arange(ny)+.5)*h/ny
        t=np.clip((rear-5)/11,0,1)
        values*=(.53+.47*t*t*(3-2*t))[:,None]
    Image.fromarray((np.clip(values,0,1)*255).astype('uint8')).save((root if name=='FloorAO' else out)/(name+'.png'))
    bpy.data.objects.remove(plane,do_unlink=True)
bake('DeckAO',(0,0,.025),310.8,216.3,1536,1069)
bake('WellAO',(0,34.9,-.60),275.2,110.8,1536,618)
bake('FloorAO',(0,0,-11.33),468,360,768,590)
