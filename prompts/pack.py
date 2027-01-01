import json,numpy as np
from scipy import ndimage
from PIL import Image,ImageDraw
pal=np.array([[int(c[i:i+2],16) for i in (1,3,5)] for c in json.load(open('client/game/hud/art/palette.json'))],float)
S="prof.walker prof.electrician prof.poacher prof.feldsher shovel bottle detonator fuse snare bait searchlight tin spec.signalman spec.night spec.line spec.power spec.hide spec.tracker spec.ambulance spec.morgue torch_red shovel_wrapped dressing tag eye.closed eye.half eye.open ear lit shade dead.sleeps dead.listens dead.hunts decoy stamp book".split()
A="eye ear detonator snare lamp stamp".split()
def cells(f):
    im=np.asarray(Image.open(f).convert('RGBA')).astype(float);h=im.shape[0]/6
    out=[im[round(r*h):round((r+1)*h),round(c*h):round((c+1)*h)].copy() for r in range(6) for c in range(6)]
    for p in out:
        L,n=ndimage.label(p[...,3]>64,np.ones((3,3)));z=np.bincount(L.ravel(),minlength=n+1)
        rim=np.unique(np.r_[L[:3].ravel(),L[-3:].ravel(),L[:,:3].ravel(),L[:,-3:].ravel()])
        p[np.isin(L,[m for m in rim if m and z[m]<.12*z[1:].max()]),3]=0
    return out
def small(p,box,n=48):
    x0,y0,x1,y1=box;s=max(x1-x0,y1-y0)/(n-4);cx,cy=(x0+x1)/2,(y0+y1)/2;o=np.zeros((n,n,4),np.uint8)
    for y in range(n):
        for x in range(n):
            a,b=int(cy+(y-n/2)*s),int(cy+(y+1-n/2)*s)+1;c,d=int(cx+(x-n/2)*s),int(cx+(x+1-n/2)*s)+1
            q=p[max(a,0):max(b,0),max(c,0):max(d,0)].reshape(-1,4)
            if len(q)==0 or q[:,3].mean()<127: continue
            m=np.median(q[q[:,3]>127][:,:3],0);o[y,x]=[*pal[((pal-m)**2*[.3,.59,.11]).sum(1).argmin()],255]
    return Image.fromarray(o)
def box(ps):
    m=np.max([p[:200,:200,3] for p in ps],0)>128;ys,xs=np.where(m.sum(1)>2)[0],np.where(m.sum(0)>2)[0];return xs[0],ys[0],xs[-1]+1,ys[-1]+1
import os;os.makedirs('icons',exist_ok=True)
for n,p in zip(S,cells('gen_I_still.png')): small(p,box([p])).save(f'icons/{n}.png')
m=cells('gen_I_move.png')
for i,n in enumerate(A):
    r=m[i*6:i*6+6];b=box(r);fs=[small(p,b) for p in r];w=Image.new('RGBA',(288,48))
    for k,f in enumerate(fs): w.paste(f,(k*48,0))
    w.save(f'icons/move.{n}.png')
    g=[Image.new('RGB',(48,48),'#24322b') for _ in fs]
    for a,f in zip(g,fs): a.paste(f,(0,0),f)
    g=[a.resize((144,144),0) for a in g];g[0].save(f'icons/move.{n}.gif',save_all=True,append_images=g[1:],duration=170,loop=0)
def sheet(fs,cols,z,out,small_row=False):
    rows=-(-len(fs)//cols);W=Image.new('RGB',(cols*(48*z+12)+12,rows*(48*z+12)+12),'#24322b')
    for i,f in enumerate(fs):
        q=f.resize((48*z,)*2,0);W.paste(q,(12+i%cols*(48*z+12),12+i//cols*(48*z+12)),q)
    W.save(out)
sheet([Image.open(f'icons/{n}.png') for n in S],12,2,'icons_still.png')
sheet([Image.open(f'icons/move.{n}.png').crop((k*48,0,k*48+48,48)) for n in A for k in range(6)],12,2,'icons_move.png')
