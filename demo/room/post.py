"""Cleans the baked map: denoise, grow the island edges, half float EXR."""
import numpy as np,cv2,OpenEXR,oidn
L=np.load('bake_raw.npy').astype('f4'); m=L[...,3]>0.5; x=np.nan_to_num(L[...,:3]); x[~m]=0; print('filled %.2f max %.1f'%(m.mean(),x.max()))
def fill(x,m,n):
    x=x.copy(); m=m.copy()
    for _ in range(n):
        w=cv2.blur(m.astype('f4'),(3,3))*9; s=cv2.blur(x*m[...,None],(3,3))*9; new=(~m)&(w>.5); x[new]=s[new]/w[new][:,None]; m|=new
    return x,m
y,_=fill(x,m,12); t=np.ascontiguousarray((y/(y+2.0)).astype('f4')); out=np.zeros_like(t)   # squeezed into 0..1 for the denoiser
d=oidn.NewDevice(); oidn.CommitDevice(d); f=oidn.NewFilter(d,'RT')
for k,v in (('color',t),('output',out)): oidn.SetSharedFilterImage(f,k,v,oidn.FORMAT_FLOAT3,t.shape[1],t.shape[0])
oidn.CommitFilter(f); oidn.ExecuteFilter(f); out=np.clip(out,0,.995); out=2*out/(1-out); print('oidn',oidn.GetDeviceError(d) if hasattr(oidn,'GetDeviceError') else '',out.mean(),y.mean())
# the denoiser must not carry light over from the island next door
cap=cv2.dilate(np.where(m[...,None],x,0),np.ones((5,5),'u1'))*1.05+.002; out=np.minimum(out,cap)
out[~m]=0; o,_=fill(out,m,8); o=np.flipud(np.clip(o,0,200)).copy()
OpenEXR.File({'compression':OpenEXR.ZIP_COMPRESSION,'type':OpenEXR.scanlineimage},{'RGB':o.astype('f2')}).write('light.exr')
cv2.imwrite('light_view.jpg',(np.clip(np.concatenate([np.flipud(y),o],1)/4,0,1)**(1/2.2)*255)[...,::-1].astype('uint8'))
