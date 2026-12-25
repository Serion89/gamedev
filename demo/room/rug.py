# Rug pattern of our own: border, lattice of diamonds, worn and slightly uneven dye.
import numpy as np, cv2
rng=np.random.default_rng(7); W,H=1536,1024
ink=np.array([44,52,66.]);cream=np.array([196,180,150.]);clay=np.array([146,70,52.]);ochre=np.array([176,132,72.]);teal=np.array([78,104,102.])
y,x=np.mgrid[0:H,0:W].astype('f4'); im=np.ones((H,W,3))*clay
d=np.minimum(np.minimum(x,W-1-x),np.minimum(y,H-1-y))
def put(m,c): im[m]=c
u=((x-W/2)/96); v=((y-H/2)/96); a=np.abs(((u+v)%2)-1); b=np.abs(((u-v)%2)-1); q=np.maximum(a,b)
put(np.abs(a-.0)<.07,cream);put(np.abs(b-.0)<.07,cream)
cu=(np.floor(u+v)/2+np.floor(u-v)/2)
r=np.abs(((u+v)%1)-.5)+np.abs(((u-v)%1)-.5)
put(r<.42,ink);put(r<.30,ochre);put(r<.17,clay);put(r<.08,cream)
# centre medallion
m=np.abs(x-W/2)/1.5+np.abs(y-H/2); put(m<250,ink);put(m<236,cream);put(m<222,teal);put((m<170),ink);put(m<158,clay);put(m<100,cream);put(m<88,ink);put(m<44,ochre)
# borders
put(d<150,cream);put(d<142,ink);t=np.where(np.minimum(x,W-1-x)<np.minimum(y,H-1-y),y,x)
w=np.abs((t%80)-40)+np.abs(d-88)*1.0; put((d<142)&(d>34)&(w<34),clay);put((d<142)&(d>34)&(w<22),cream);put((d<142)&(d>34)&(w<11),teal)
put(d<34,cream);put(d<26,clay);put(d<10,ink)
# hand made: wobble, dye bands, wear, weave
nx=cv2.GaussianBlur(rng.normal(0,1,(H,W)).astype('f4'),(0,0),18);ny=cv2.GaussianBlur(rng.normal(0,1,(H,W)).astype('f4'),(0,0),18)
im=cv2.remap(im.astype('f4'),x+nx/nx.std()*1.6,y+ny/ny.std()*1.6,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
band=cv2.GaussianBlur(rng.normal(0,1,(H,1)).astype('f4'),(1,0),sigmaX=0.1,sigmaY=6); im*=1+.05*(band/band.std())[...,None] if band.ndim==2 else 1
wear=cv2.GaussianBlur(rng.normal(0,1,(H,W)).astype('f4'),(0,0),60); wear=np.clip(wear/wear.std()*.10+.12,0,.4)[...,None]; g=im.mean(-1,keepdims=True)
im=im*(1-wear)+(g*.5+80)*wear
weave=(1+.10*np.sin(x*np.pi/2.0))*(1+.12*np.sin(y*np.pi/2.5+np.pi*(np.floor(x/4)%2))); im*=weave[...,None]*(1+rng.normal(0,.06,(H,W,1)))
cv2.imwrite('src/rug_diff.jpg',np.clip(im,0,255)[...,::-1].astype('uint8'),[1,93])
