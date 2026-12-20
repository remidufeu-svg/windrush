"""Carte marine Port Gwen, mode sombre, par tuiles. Usage: gen2.py <dossier_sortie> [S_chunks=3] [taille_chunk_m=512]
Ecrit porz_marine.jpg (vue d'ensemble 1 px/m) et porz_marine_chunks/c_<i>_<j>.jpg (S px/m)."""
import json, sys, math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
SRC='/tmp/mq/maps/porz_gwenn/src/'
X0,Z0=-1736.0,-2296.0; W,H=3472,3632
OUTD=sys.argv[1]; SC=float(sys.argv[2]) if len(sys.argv)>2 else 3.0; CM=int(sys.argv[3]) if len(sys.argv)>3 else 512
o=json.load(open(SRC+'objects.json'))
g=np.fromfile(SRC+'hgt.bin',dtype='<f4').reshape(909,869)
PADC=24
gp=np.pad(g,PADC,mode='edge')
gimg=Image.fromarray(gp,mode='F')
def crop_resize(img,cellsz,wx0,wz0,wx1,wz1,w,h,pad=0):
    # img : grille de pas cellsz m, origine monde (X0-pad*cellsz, Z0-pad*cellsz)
    box=((wx0-X0)/cellsz+pad,(wz0-Z0)/cellsz+pad,(wx1-X0)/cellsz+pad,(wz1-Z0)/cellsz+pad)
    return np.array(img.resize((w,h),Image.BICUBIC,box=box),dtype=np.float32)
def mknoise(cell,seed):
    r=np.random.default_rng(seed); n=int(max(W,H)/cell)+PADC*0+8
    return Image.fromarray(r.random((int(H/cell)+8,int(W/cell)+8)).astype(np.float32),mode='F')
NZ=[(mknoise(90,1),90,0.6),(mknoise(30,2),30,0.3),(mknoise(10,3),10,0.1)]
def box(a,r):
    k=2*r+1
    for ax in (0,1):
        sh=[(0,0),(0,0)]; sh[ax]=(r+1,r)
        c=np.cumsum(np.pad(a,sh,mode='edge'),axis=ax,dtype=np.float64)
        n=c.shape[ax]
        a=((np.take(c,range(k,n),axis=ax)-np.take(c,range(0,n-k),axis=ax))/k).astype(np.float32)
    return a
def edges(a):
    e=np.zeros(a.shape,bool); e[:,1:]|=a[:,1:]!=a[:,:-1]; e[1:,:]|=a[1:,:]!=a[:-1,:]; return e
def thin(e,w):
    if w<=1: return e
    if w==2: return e|np.roll(e,1,0)|np.roll(e,1,1)|np.roll(np.roll(e,1,0),1,1)
    return thick(e,(w-1)//2)
def thick(e,r):
    out=e.copy()
    for dy in range(-r,r+1):
        for dx in range(-r,r+1):
            if (dx or dy) and dx*dx+dy*dy<=r*r+0.5: out|=np.roll(np.roll(e,dy,0),dx,1)
    return out
LAND=1.4; ESTR=-0.9
# palette sombre
BANDS=[(0,(52,90,124)),(2,(38,68,100)),(5,(28,50,78)),(10,(20,36,58)),(20,(13,25,42))]
C_EST=(52,72,70); C_LAND=(48,50,57); C_WOOD=(42,54,54)
L_ISO=(92,128,164); L_ISO20=(112,150,188); L_COAST=(196,206,218); L_EST=(110,140,130)
INK=(168,188,212,255); GRIDC=(130,130,160,50)
def hfield(wx0,wz0,wx1,wz1,S):
    m=int(6*S)
    w=int(round((wx1-wx0)*S)); h=int(round((wz1-wz0)*S))
    ex=m/S
    a=crop_resize(gimg,4.0,wx0-ex,wz0-ex,wx1+ex,wz1+ex,w+2*m,h+2*m,PADC)
    a=box(a,max(2,int(3*S)))
    return a   # avec marge m
def render(wx0,wz0,wx1,wz1,S,marks):
    """image de la zone monde (en px S/m) ; marks = listes globales (sondes, croix)."""
    m=int(6*S); ex=m/S
    w=int(round((wx1-wx0)*S)); h=int(round((wz1-wz0)*S))
    hh=hfield(wx0,wz0,wx1,wz1,S)
    Wm,Hm=w+2*m,h+2*m
    nz=np.zeros((Hm,Wm),np.float32)
    for im_,cell,wt in NZ:
        nz+=wt*crop_resize(im_,cell,wx0-ex,wz0-ex,wx1+ex,wz1+ex,Wm,Hm,4)
    depth=-hh
    col=np.zeros((Hm,Wm,3),np.float32); idx=np.zeros((Hm,Wm),np.int8)
    for i,(dd,c) in enumerate(BANDS):
        mk=depth>=dd; idx[mk]=i; col[mk]=c
    est=(hh<=LAND)&(hh>ESTR); col[est]=C_EST
    land=hh>LAND; col[land]=C_LAND
    wood=land&(hh>5)&(nz>0.60); col[wood]=C_WOOD
    gy,gx=np.gradient(box(hh,2))
    sh=np.clip(1.0+(-gx-gy)*0.9/max(S,0.5)*0.35,0.8,1.25)
    col[land]*=sh[land][:,None]
    sea=~(est|land)
    col=np.clip(col,0,255)
    a=col.astype(np.uint8)
    a[thin(edges(idx)&sea,max(1,round(0.7*S)))&~land]=L_ISO
    a[thin(edges((depth>=20).astype(np.int8))&sea,max(1,round(0.8*S)))&~land]=L_ISO20
    a[thin(edges(land.astype(np.int8)),max(2,round(0.9*S)))]=L_COAST
    a[thin(edges((hh>ESTR).astype(np.int8)),max(1,round(0.5*S)))&~land]=L_EST
    img=Image.fromarray(a)
    d=ImageDraw.Draw(img,'RGBA')
    def P(x,z): return ((x-wx0)*S+m,(z-wz0)*S+m)
    def vis(x,z,r): return wx0-ex-r<=x<=wx1+ex+r and wz0-ex-r<=z<=wz1+ex+r
    for gxp in range(-1500,1501,500):
        if wx0-5<=gxp<=wx1+5: x,_=P(gxp,0); d.line([(x,0),(x,Hm)],fill=GRIDC,width=max(1,int(2*S)))
    for gzp in range(-2000,1001,500):
        if wz0-5<=gzp<=wz1+5: _,y=P(0,gzp); d.line([(0,y),(Wm,y)],fill=GRIDC,width=max(1,int(2*S)))
    def poly(pts,fill,width,dash=None):
        p=[P(*q) for q in pts]
        if dash is None: d.line(p,fill=fill,width=max(1,int(width*S)),joint='curve'); return
        for i in range(len(p)-1):
            x0,y0=p[i];x1,y1=p[i+1];L=math.hypot(x1-x0,y1-y0);n=int(L/(dash*S))
            for k in range(0,n,2):
                a0=k/max(n,1);a1=min((k+1)/max(n,1),1)
                d.line([(x0+(x1-x0)*a0,y0+(y1-y0)*a0),(x0+(x1-x0)*a1,y0+(y1-y0)*a1)],fill=fill,width=max(1,int(width*S)))
    poly(o['road'],(14,12,10,255),9); poly(o['road'],(160,130,92,255),6)
    for s_ in o['sentier']: poly(s_,(200,200,205,255),2,dash=9)
    for p in o['ponton']:
        x,y=P(p[0],p[1]); d.rectangle([x-4*S,y-4*S,x+4*S,y+4*S],fill=(226,230,238,255))
    for c in o['cales']: poly([c[1],c[2]],(226,230,238,255),4)
    for dg in o['doigts']: poly(dg,(226,230,238,255),4)
    HC=(206,210,218,255)
    for hx,hz,yaw,hw,hd in o['houses']:
        if not vis(hx,hz,60): continue
        r=math.radians(yaw);c,s_=math.cos(r),math.sin(r)
        d.polygon([P(hx+u*c-v*s_,hz+u*s_+v*c) for u,v in ((-hw/2,-hd/2),(hw/2,-hd/2),(hw/2,hd/2),(-hw/2,hd/2))],fill=HC)
    v=o['hotel']; r=math.radians(v[2]);c,s_=math.cos(r),math.sin(r)
    d.polygon([P(v[0]+u*c-q*s_,v[1]+u*s_+q*c) for u,q in ((-20,-10),(20,-10),(20,10),(-20,10))],fill=HC)
    for k in ('chapel','castle'):
        v=o[k]; x,y=P(v[0],v[1]); r=9*S
        d.rectangle([x-r,y-r,x+r,y+r],fill=HC)
        d.line([(x,y-r*2.2),(x,y+r*0.2)],fill=HC,width=max(1,int(3*S))); d.line([(x-r*0.9,y-r*1.4),(x+r*0.9,y-r*1.4)],fill=HC,width=max(1,int(3*S)))
    def cross(x,y,r,c,wd=2):
        d.line([(x-r,y),(x+r,y)],fill=c,width=max(1,int(wd*S))); d.line([(x,y-r),(x,y+r)],fill=c,width=max(1,int(wd*S)))
    RC=(196,206,220,255)
    for kind,x_,z_,r_ in marks['syms']:
        if not vis(x_,z_,30): continue
        x,y=P(x_,z_)
        if kind=='c': cross(x,y,r_*S,RC,2)
        elif kind=='d': d.ellipse([x-r_*S,y-r_*S,x+r_*S,y+r_*S],fill=RC)
        else: d.ellipse([x-r_*S,y-r_*S,x+r_*S,y+r_*S],fill=(104,140,178,255))
    fb=ImageFont.truetype('/usr/share/fonts/truetype/liberation/LiberationSerif-BoldItalic.ttf',int(34*S))
    fs=ImageFont.truetype('/usr/share/fonts/truetype/liberation/LiberationSerif-BoldItalic.ttf',int(20*S))
    for x_,z_,ip,fr in marks['snd']:
        if not vis(x_,z_,40): continue
        x,y=P(x_,z_)
        d.text((x,y),str(ip),font=fb,fill=INK,anchor='rm'); d.text((x+1*S,y+9*S),str(fr),font=fs,fill=INK,anchor='lm')
    return img.crop((m,m,m+w,m+h)).convert('RGB')
def build_marks():
    rng=np.random.default_rng(7)
    syms=[]
    # roches / récifs (lus sur la grille 1 px/m)
    hg=hfield(X0,Z0,X0+W,Z0+H,1.0)
    mm=6
    def hat(x,z):
        i=int((x-X0)+mm);j=int((z-Z0)+mm)
        return hg[min(max(j,0),hg.shape[0]-1),min(max(i,0),hg.shape[1]-1)]
    for rx,rz,rr,*_ in o['rocks']:
        if hat(rx,rz)>LAND: continue
        syms.append(('c',rx,rz,max(4,min(rr*0.5,7))))
    for rx,rz,rr,*_ in o['reefs']:
        n=max(8,int(rr/6))
        for _ in range(n):
            a=rng.random()*6.283;q=math.sqrt(rng.random())*rr*0.8
            syms.append(('c' if rng.random()<0.5 else 'd',rx+math.cos(a)*q,rz+math.sin(a)*q,5 if True else 2.5))
        m_=int(2*math.pi*rr/22)
        for i in range(m_):
            a=i/m_*6.283; syms.append(('p',rx+math.cos(a)*rr,rz+math.sin(a)*rr,2))
    # corrige rayon des points pleins
    syms=[(k,x,z,(2.5 if k=='d' else r)) for k,x,z,r in syms]
    # sondes : sélection sur la grille 1 px/m
    depth=-hg; idx=np.zeros(hg.shape,np.int8)
    for i,(dd,c) in enumerate(BANDS): idx[depth>=dd]=i
    snd=[]
    for gz in range(int(Z0)+60,int(Z0+H)-60,150):
        for gx in range(int(X0)+60,int(X0+W)-60,150):
            px_=gx+rng.uniform(-45,45);pz_=gz+rng.uniform(-45,45)
            xi=int(px_-X0)+mm;yi=int(pz_-Z0)+mm
            if not(30<xi<hg.shape[1]-30 and 30<yi<hg.shape[0]-30): continue
            dv=depth[yi,xi]
            if dv<1.2: continue
            win=idx[yi-22:yi+22,xi-30:xi+30]
            if win.min()!=win.max(): continue
            if (hg[yi-30:yi+30,xi-30:xi+30]>ESTR).any(): continue
            ip=int(dv);fr=int(round((dv-ip)*10))
            if fr==10: ip+=1;fr=0
            snd.append((px_,pz_,ip,fr))
    return {'syms':syms,'snd':snd}
if __name__=='__main__':
    os.makedirs(OUTD+'/porz_marine_chunks',exist_ok=True)
    marks=build_marks()
    ov=render(X0,Z0,X0+W,Z0+H,1.0,marks)
    ov.save(OUTD+'/porz_marine.jpg',quality=90); print('overview',ov.size,flush=True)
    nx=math.ceil(W/CM); nz_=math.ceil(H/CM)
    for j in range(nz_):
        for i in range(nx):
            x0=X0+i*CM; z0=Z0+j*CM; x1=min(x0+CM,X0+W); z1=min(z0+CM,Z0+H)
            t=render(x0,z0,x1,z1,SC,marks)
            t.save(OUTD+'/porz_marine_chunks/c_%d_%d.jpg'%(i,j),quality=88)
        print('row',j,flush=True)
    print('chunks',nx,nz_)
