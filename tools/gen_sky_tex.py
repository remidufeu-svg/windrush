# Génère les textures tuilables des nappes hautes du ciel (assets/textures/sky) : cirrus, altocumulus, altostratus. python3 gen_sky_tex.py dans le dossier cible.
import numpy as np
from PIL import Image
N=1024
rng=np.random.default_rng(7)
def spectral(aniso_x=1.0, aniso_y=1.0, beta=2.2, seed=0):
    r=np.random.default_rng(seed)
    fy=np.fft.fftfreq(N)[:,None]; fx=np.fft.fftfreq(N)[None,:]
    f=np.sqrt((fx*aniso_x)**2+(fy*aniso_y)**2); f[0,0]=1
    amp=f**(-beta/2); amp[0,0]=0
    ph=np.exp(2j*np.pi*r.random((N,N)))
    img=np.real(np.fft.ifft2(amp*ph))
    img-=img.min(); img/=img.max()
    return img
# --- cirrus : fibres etirees, torsadees
base=spectral(1.0,7.0,2.6,1)          # etire selon x (freq y haute => fin en y)
warp=spectral(1.0,1.0,3.0,2)
fine=spectral(1.0,12.0,1.8,3)
# domain warp : decale les lignes
ys=(np.arange(N)[:,None]+ (warp-0.5)*90).astype(int)%N
xs=np.arange(N)[None,:].repeat(N,0)
b=base[ys,xs]
c=np.clip((b-0.42)*3.0,0,1)
c*= (0.55+0.45*fine)
mask=spectral(1.0,1.0,3.2,4)
c*=np.clip((mask-0.35)*2.5,0,1)      # bancs : pas partout
c=np.clip(c,0,1)**1.1
Image.fromarray((c*255).astype(np.uint8)).save('cirrus_a.png')
# --- altocumulus : cellules en nappe, periodiques
r=np.random.default_rng(11)
cells=26
pts=(r.random((cells*cells,2))*0.6+ (np.indices((cells,cells)).reshape(2,-1).T/cells)*1.0)
pts=(np.stack([np.arange(cells*cells)//cells, np.arange(cells*cells)%cells],1)+r.random((cells*cells,2))*0.9)/cells
yy,xx=np.mgrid[0:N,0:N]/N
d=np.full((N,N),9.0)
for p in pts:
    dx=np.abs(xx-p[1]); dx=np.minimum(dx,1-dx)
    dy=np.abs(yy-p[0]); dy=np.minimum(dy,1-dy)
    d=np.minimum(d, dx*dx+dy*dy)
d=np.sqrt(d)*cells
cellv=np.clip(1.0-d*1.25,0,1)**0.8
mod=spectral(1.0,1.0,2.8,12)
a=cellv*np.clip((mod-0.3)*2.2,0,1)
a=np.clip(a*1.3,0,1)
Image.fromarray((a*255).astype(np.uint8)).save('altocumulus_a.png')
# --- altostratus : voile doux, irregulier
v=spectral(1.3,1.0,3.0,21)
v=np.clip((v-0.25)*1.6,0,1)
Image.fromarray((v*255).astype(np.uint8)).save('altostratus_a.png')
print('ok')
