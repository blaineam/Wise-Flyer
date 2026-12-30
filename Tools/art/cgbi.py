import zlib,struct,sys
import numpy as np
from PIL import Image
def load(path):
    d=open(path,'rb').read();p=8;idat=b'';cg=False
    while p<len(d):
        n,=struct.unpack('>I',d[p:p+4]);t=d[p+4:p+8];b=d[p+8:p+8+n];p+=12+n
        if t==b'CgBI':cg=True
        if t==b'IHDR':w,h,bd,ct=struct.unpack('>IIBB',b[:10])
        if t==b'IDAT':idat+=b
    if not cg:return Image.open(path).convert('RGBA')
    raw=zlib.decompressobj(-15).decompress(idat);bpp={6:4,2:3}[ct];st=w*bpp
    out=np.zeros((h,st),np.uint8);prev=bytearray(st);q=0
    for y in range(h):
        f=raw[q];l=bytearray(raw[q+1:q+1+st]);q+=1+st
        for i in range(st):
            a=l[i-bpp] if i>=bpp else 0;b=prev[i];c=prev[i-bpp] if i>=bpp else 0
            if f==1:l[i]=(l[i]+a)&255
            elif f==2:l[i]=(l[i]+b)&255
            elif f==3:l[i]=(l[i]+(a+b)//2)&255
            elif f==4:
                pa,pb,pc=abs(b-c),abs(a-c),abs(a+b-2*c)
                l[i]=(l[i]+(a if pa<=pb and pa<=pc else b if pb<=pc else c))&255
        out[y]=l;prev=l
    a=out.reshape(h,w,bpp).astype(float)
    if bpp==4:
        al=a[...,3:4];rgb=np.where(al>0,a[...,[2,1,0]]*255/np.maximum(al,1),0);a=np.dstack([rgb,al])
        return Image.fromarray(np.clip(a,0,255).astype(np.uint8),'RGBA')
    return Image.fromarray(a[...,[2,1,0]].astype(np.uint8),'RGB').convert('RGBA')
