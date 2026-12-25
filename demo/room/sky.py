# Clamp the sun out of the sky photo (the sun is its own light) and level its brightness.
import cv2,numpy as np
i=cv2.imread('src/ballawley_park/ballawley_park_2k.hdr',-1).astype('f4'); H,W=i.shape[:2]
top=i[:H//2]; k=np.median(top.mean(-1)); i/=k; m=i.max(-1,keepdims=True); i*=np.minimum(1,3.0/np.maximum(m,1e-6))
w=i[:H//2].reshape(-1,3).mean(0); i*=(w.mean()/w)**.6
cv2.imwrite('src/sky.hdr',i); print(w)
