"""Bake the intro-only cumulus atlas. Run from game root with NumPy, SciPy and Pillow."""
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter
from PIL import Image

rng = np.random.default_rng(216)
z, y, x = np.indices((96, 96, 128), dtype=np.float32)
coords = np.array([z, y, x])
z, y, x = z / 64, (y - 48) / 64, (x - 64) / 64

def noise(scale):
    grid = rng.normal(size=(int(100/scale)+4,)*2+(int(130/scale)+4,)).astype('f')
    return map_coordinates(grid, coords / scale + 1, order=3)

# Rounded rising columns, a low foreground bank and an off-axis skylight.
lobes = [(-.36,.09,.72,.36),(-.25,.36,.78,.203),(-.48,.29,.69,.19),
         (-.10,.14,.83,.225),(.03,.01,.81,.15),(.31,-.07,.72,.21),
         (.52,.03,.87,.27),(.65,.21,.92,.16),(-.63,-.12,.66,.23),
         (-.08,-.13,.49,.224),(-.30,-.14,.42,.18),(.20,-.16,.52,.163),
         (.02,-.11,.94,.32),(.72,-.13,.64,.17)]
for low, high in ((.22,.47),(.21,.46)):
    children = []
    for a,b,c,r in lobes:
        for i in range(7):
            v = rng.normal(size=3)
            u,w,h = v * rng.uniform(.72,1.05)*r/np.linalg.norm(v)
            children.append((a+u,b+w,c+h,r*rng.uniform(low,high)))
    lobes += children

field = np.full(x.shape,-1,dtype='f')
for a,b,c,r in lobes:
    box = tuple(slice(max(0,int((v-r-.08)*64)), max(0,int((v+r+.08)*64)+1))
                for v in (c,b+.75,a+1))
    d = r - np.sqrt((x[box]-a)**2+(y[box]-b)**2+(z[box]-c)**2)
    field[box] = np.maximum(field[box],d)
field = gaussian_filter(field,1.1)
field = np.minimum(field,y+.27)
field += sum(noise(s)*amp for s,amp in [(10,.032),(5,.020),(2.5,.012),(1.3,.008)])
field = np.minimum(field, np.minimum(.99-abs(x),.74-abs(y)))
density = np.clip(field/.065,0,1)**1.5
# Cone samples along a low sun direction, then toward the open sky.
def depth(direction):
    tau = np.zeros_like(field)
    step, dist = 1., 0.
    for i in range(15):
        tau += step*map_coordinates(gaussian_filter(density,dist*.06),
            coords+np.array(direction,dtype='f')[:,None,None,None]*(dist+.5*step),order=1)
        dist += step
        step *= 1.24
    return tau

sun = depth((.245,.225,.943))
sky = depth((0,1,0))
# Store compressed optical depth in G, sky visibility in B.
rgb = np.stack([np.clip(.375+field*3,0,1),np.exp(-sun*.073),np.exp(-sky*.085)],axis=-1)
atlas = rgb.reshape(8,12,96,128,3).transpose(0,2,1,3,4).reshape(768,1536,3)
Image.fromarray(np.rint(atlas*255).astype('uint8')).save('luaui/widgets_mosaic/images/arrival_cloud.png')
