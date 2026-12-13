"""Generate the lighting rig and original material inputs. No network assets."""
from pathlib import Path
from PIL import Image
import numpy as np
import sys, json

out = Path(__file__).resolve().parent.parent/'Wipe'/'Studio'
work = Path(sys.argv[1])
rng=np.random.default_rng(321)
def ramp(a,b,x):
    t=np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)

def save(name,data):
    Image.fromarray((np.clip(data,0,1)*255+.5).astype('uint8')).save(out/(name+'.png'))

def studio():
    # Lat-long studio with rectangular area emitters and dark flags.
    w,h=1024,512
    u,v=np.meshgrid((np.arange(w)+.5)/w,(np.arange(h)+.5)/h)
    theta,phi=2*np.pi*(u-.5),np.pi*(.5-v)
    ray=np.stack([np.sin(theta)*np.cos(phi),np.sin(phi),np.cos(theta)*np.cos(phi)],axis=2)
    sky=(.035+.068*ramp(-.29,.8,ray[:,:,1]))[:,:,None] * np.array([1,1,1.03])
    white,warm,cool=(1,.995,.99),(1,.972,.945),(.90,.95,1)
    for yaw,pitch,width,height,power,tone,soft,roll in [
        # Feather the long side of each overhead softbox across the deck.
        (-12,34,13,37,6.8,white,.55,-16),
        (-23,67,22,35,4.8,white,.40,12),
        (-54,49,44,45,1.8,warm,.38,10),
        (110,29,42,60,1.75,cool,.28,0),
        (38,12,12,69,2.9,cool,.17,0),
        (-142,4,10,55,4.4,white,.13,0),
        (172,61,94,13,3.8,cool,.36,0),
        (-118,16,38,55,1.5,cool,.40,0),
        (0,-49,110,44,.28,warm,.40,0),
        (178,-23,112,11,1.1,white,.28,0),
        # Low cards for the sidewalls and narrow returns on the edge break.
        (132,-24,23,39,1.35,white,.46,13),
        (-72,-18,21,37,.83,cool,.41,-18),
        (85,45,22,57,1.75,white,.48,22),
        (-83,48,19,59,1.75,cool,.48,-24),
    ]:
        a,b=np.radians([yaw,pitch])
        normal=np.array([np.sin(a)*np.cos(b),np.sin(b),np.cos(a)*np.cos(b)])
        side=np.array([np.cos(a),0,-np.sin(a)])
        up=np.cross(normal,side)
        ca,sa=np.cos(np.radians(roll)),np.sin(np.radians(roll))
        side,up=ca*side+sa*up,ca*up-sa*side
        f=ray@normal
        x=np.abs(ray@side)/np.maximum(f,.001)/np.tan(np.radians(width/2))
        y=np.abs(ray@up)/np.maximum(f,.001)/np.tan(np.radians(height/2))
        box=ramp(1+soft,1-soft,x)*ramp(1+soft,1-soft,y)*ramp(0,.02,f)
        sky+=box[:,:,None]*np.array(tone)*power
    # Radiance RGBE, literal runs per channel for wide reader compatibility.
    _,e=np.frexp(np.max(sky,axis=-1))
    rgbe=np.concatenate([sky*np.exp2(8.-e[:,:,None]),(128+e)[:,:,None]],axis=-1).astype('uint8')
    with (out/'Atelier.hdr').open('wb') as file:
        file.write(f'#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y {h} +X {w}\n'.encode())
        for row in rgbe:
            file.write(bytes([2,2,w>>8,w&255]))
            for channel in row.T:
                for i in range(0,w,128):
                    file.write(bytes([128])+channel[i:i+128].tobytes())

def surface():
    # Square texels on the full deck. Pair the fine bead-blast relief with
    # independent facet slopes, keeping the dye uniform as the light moves.
    # Keep the first mip levels even along both axes so the two repeats
    # sample the same footprint at the centre of the shell and at its edges.
    grain=rng.standard_normal((400,576),dtype=np.float32)
    # Periodic differences keep the normal continuous at the UV wrap.
    dy,dx=[.5*(np.roll(grain,-1,axis)-np.roll(grain,1,axis)) for axis in (0,1)]
    dx+=.58*rng.standard_normal(grain.shape,dtype=np.float32)
    dy+=.58*rng.standard_normal(grain.shape,dtype=np.float32)
    normals=np.stack([-dx*.033,-dy*.033,np.ones_like(dx)],axis=-1)
    normals/=np.linalg.norm(normals,axis=-1,keepdims=True)
    save('AlloyNormal',normals*.5+.5)
    save('AlloyRoughness',.318+.023*grain)
    # The deck blocks the lower part of the studio environment. Vary the
    # occlusion with height so it falls away smoothly through both corners.
    height=np.linspace(212.5,0,512)[:,None]
    save('LidAO',np.repeat(.16+.84*ramp(.3,10.3,height),4,axis=1))
    y,x=np.mgrid[:1536,:192].astype('float32')
    d=np.sqrt(((x%12)-5.5)**2+((y%12)-5.5)**2)
    # Include the anodized finish in the colour map for standalone USDZ viewers.
    tint=np.array([63,65,70])/255
    save('Perforation',(.29+.71*ramp(1.55,4.2,d))[:,:,None]*tint)
    labels=np.array(Image.open(work/'Legends.png').getchannel('A'),dtype='float32')/255
    # Convert grayscale coverage to sRGB exactly once so mip filtering is
    # linear and each letter contributes the same energy at small sizes.
    save('Legends',np.where(labels<.0031308,labels*12.92,1.055*labels**(1/2.4)-.055))
    key_black=np.array([16,17,20],dtype='float32')/255
    save('Keys',key_black+labels[:,:,None]*(.855-key_black))
    # Fine mould texture on the dish and a smoother lip at each curved edge.
    rough=np.full_like(labels,.62)
    for key in json.loads((work/'keys.json').read_text()):
        cx,cy=1376+100*key['x'],554-100*key['y']
        w,h=key['w']*50,key['h']*50
        region=np.s_[int(cy-h)-1:int(cy+h)+2,int(cx-w)-1:int(cx+w)+2]
        y,x=np.mgrid[region]
        dx,dy=abs(x-cx)-w+20,abs(y-cy)-h+20
        edge=np.hypot(np.maximum(0,dx),np.maximum(0,dy))+np.minimum(0,np.maximum(dx,dy))-20
        rough[region]-=.04*ramp(-14,-4,edge)
    save('KeyRoughness',rough.reshape(554,2,1376,2).mean((1,3)))
    # Transparent floor catcher. Its fade is smooth at all four borders.
    floor=np.array(Image.open(Path(__file__).parent/'FloorAO.png'),dtype='float32')/255
    h,w=floor.shape
    x,y=np.meshgrid(np.linspace(-1,1,w),np.linspace(-1,1,h))
    edge=1-ramp(.68,.997,np.maximum(abs(x),abs(y)))
    alpha=np.clip(1-floor,0,1)*.74*edge
    rgba=np.zeros((h,w,4))
    rgba[:,:,3]=alpha
    save('Contact',rgba)

def display():
    # A folded curtain of light. Each ribbon consists of an anodic highlight,
    # a wide curved penumbra and a smooth falloff.
    w,h=2016,1324
    x,y=np.meshgrid(np.linspace(0,1,w,dtype='float32'),np.linspace(0,1,h,dtype='float32'))
    rgb=np.zeros((h,w,3),dtype='float32')
    rgb[:]=[.004,.006,.014]
    rgb+=np.exp(-((x-.59)**2/.22+(y+.06)**2/.087))[:,:,None]*[.25,.25,.46]
    for idx,(dx,dy,rise,col) in enumerate([
        (-.18,-.26,.34,[.12,.14,.37]),(-.04,-.11,.4,[.36,.36,.89]),
        (.01,.07,.34,[.78,.81,1.13]), (.16,.27,.32,[.32,.37,.99]),
        (.32,.42,.30,[.46,.49,.98]),(.49,.56,.32,[.29,.28,.56])]):
        mid=.54+dx
        f=(x-mid)
        spine=.55+dy-rise*np.tanh(f*6.9)-.25*f+.12*np.sin(x*4+1.5)
        spread=.077+.32*(1-np.exp(-f*f/.06))
        d=(y-spine)/spread
        glow=np.exp(-np.abs(d)*4)*.25
        strength=(.38+.62*np.exp(-((f-.1)/.32)**2))
        film=(np.exp(-abs(d)*1.62)*.85+np.exp(-abs(d)*13)*.54+.42*np.exp(-abs(d)*170))*strength
        rgb+=glow[:,:,None]*np.array(col)
        mask=ramp(-.006,.003,d)[:,:,None]
        rgb=rgb*(1-mask*.94)+mask*film[:,:,None]*np.array(col)
    # A diffuse spot behind the camera leaves the black aperture legible.
    rgb+=np.exp(-((x-.5)**2/.033+y*y/.045))[:,:,None]*[.12,.126,.175]
    # Dither at export, anchored to the wallpaper. A shared sub-code offset
    # avoids coloured specks or frame-to-frame noise in the dark gradients.
    offset=np.random.default_rng(817).uniform(-.5,.5,(h,w,1)).astype('float32')
    save('Aperture',np.power(np.clip(rgb,0,1),.53)+offset/255)

studio()
surface()
display()
