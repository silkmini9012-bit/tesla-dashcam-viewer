#!/usr/bin/env python3
import math, random, struct, wave, os
from PIL import Image, ImageDraw, ImageFilter
ROOT=os.path.dirname(os.path.abspath(__file__))
random.seed(42)
# --- Korean font extract from TTC ---
from fontTools.ttLib import TTCollection
for src,out in [("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc","assets/fonts/NotoSansKR-Bold.ttf"),
                ("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc","assets/fonts/NotoSansKR-Regular.ttf")]:
    ttc=TTCollection(src)
    for f in ttc.fonts:
        name=f['name'].getDebugName(4) or ""
        if 'KR' in name:
            f.save(os.path.join(ROOT,out)); print("font",out,name); break
# --- tiles 128px, 4 variants per theme in atlas 512x128 ---
themes={
 "lava": ((38,26,30),(58,34,34),(255,90,30),(255,170,40)),
 "ice":  ((24,34,48),(36,52,72),(140,220,255),(220,245,255)),
 "storm":((30,28,46),(46,42,66),(170,140,255),(255,230,120)),
}
for tname,(base,alt,glow,glow2) in themes.items():
    atlas=Image.new("RGB",(512,128),base)
    d=ImageDraw.Draw(atlas)
    for v in range(4):
        x0=v*128
        d.rectangle([x0,0,x0+127,127],fill=base if v%2==0 else alt)
        # stone slabs
        for i in range(4):
            for j in range(4):
                c=tuple(max(0,min(255,base[k]+random.randint(-8,14))) for k in range(3))
                d.rectangle([x0+i*32+1,j*32+1,x0+i*32+30,j*32+30],fill=c,outline=(12,10,16),width=2)
        # cracks / veins (no radial patterns)
        for _ in range(3):
            x,y=x0+random.randint(6,120),random.randint(6,120)
            pts=[(x,y)]
            for s in range(5):
                x+=random.randint(-18,18); y+=random.randint(4,20); pts.append((x,y))
            d.line(pts,fill=glow,width=3)
            d.line(pts,fill=glow2,width=1)
        for _ in range(26):
            x,y=x0+random.randint(2,125),random.randint(2,125)
            d.ellipse([x,y,x+2,y+2],fill=glow)
    atlas=atlas.filter(ImageFilter.GaussianBlur(0.6))
    atlas.save(os.path.join(ROOT,f"assets/tiles/tile_{tname}.png"))
    # obstacle block
    ob=Image.new("RGBA",(128,128),(0,0,0,0)); d=ImageDraw.Draw(ob)
    d.rounded_rectangle([8,28,120,122],10,fill=alt+(255,),outline=(10,8,14,255),width=5)
    d.rounded_rectangle([20,14,108,44],8,fill=base+(255,),outline=(10,8,14,255),width=5)
    for _ in range(4):
        x=random.randint(20,100); d.line([(x,40),(x+random.randint(-14,14),110)],fill=glow+(255,),width=4)
    ob.save(os.path.join(ROOT,f"assets/tiles/obstacle_{tname}.png"))
    print("tiles",tname)
# light texture radial gradient (soft circle, not sunburst)
L=256; img=Image.new("L",(L,L),0); px=img.load()
for y in range(L):
    for x in range(L):
        r=math.hypot(x-L/2,y-L/2)/(L/2)
        px[x,y]=int(255*max(0,1-r)**1.6)
img.save(os.path.join(ROOT,"assets/tiles/light.png"))
# --- audio synth ---
SR=22050
def save_wav(name,samples):
    path=os.path.join(ROOT,"assets/audio",name)
    with wave.open(path,'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b''.join(struct.pack('<h',int(max(-1,min(1,s))*30000)) for s in samples))
    print(name,len(samples)/SR)
def tone(freq,dur,vol=0.5,kind='sine',slide=0):
    out=[]
    for i in range(int(SR*dur)):
        t=i/SR; f=freq*(1+slide*t)
        ph=2*math.pi*f*t
        v=math.sin(ph) if kind=='sine' else (0.6*math.sin(ph)+0.3*math.sin(2*ph)+0.15*math.sin(3*ph))
        out.append(v*vol*math.exp(-2.2*t/dur))
    return out
def mix(*tracks):
    n=max(len(t) for t in tracks); out=[0.0]*n
    for tr in tracks:
        off=tr[1] if isinstance(tr,tuple) else 0
        data=tr[0] if isinstance(tr,tuple) else tr
        if len(out)<off+len(data): out+=[0.0]*(off+len(data)-len(out))
        for i,v in enumerate(data): out[off+i]+=v
    m=max(1e-6,max(abs(x) for x in out))
    return [x/m*0.85 for x in out]
# extra sfx
save_wav("sfx_dash.wav",[ (random.random()*2-1)*0.4*math.sin(math.pi*i/(SR*0.25)) for i in range(int(SR*0.25))])
save_wav("sfx_hurt.wav",tone(180,0.3,0.7,'tri',-1.2))
save_wav("sfx_forge.wav",mix(tone(880,0.5,0.5,'tri'),(tone(1320,0.5,0.4,'tri'),int(SR*0.08)),(tone(1760,0.6,0.35,'tri'),int(SR*0.16))))
save_wav("sfx_stop.wav",mix(tone(220,0.18,0.7,'tri'),tone(110,0.2,0.5)))
save_wav("sfx_shoot.wav",tone(720,0.16,0.4,'tri',-2.0))
# BGM loop 16s: Am - F - C - G arpeggio + bass, forge hammer ticks
chords=[[220,261.6,329.6],[174.6,220,261.6],[130.8,164.8,196],[196,246.9,293.7]]
tracks=[]
bar=int(SR*4)
for b,ch in enumerate(chords):
    for step in range(16):
        f=ch[step%3]*(2 if step%4==3 else 1)
        tracks.append((tone(f,0.42,0.20,'tri'),b*bar+step*int(SR*0.25)))
    for beat in range(4):
        tracks.append((tone(ch[0]/2,0.9,0.30),b*bar+beat*SR))
        tracks.append((tone(1560,0.12,0.10,'tri'),b*bar+beat*SR+int(SR*0.5)))
bgm=mix(*tracks)[:SR*16]
# crossfade loop ends
for i in range(SR//2):
    a=i/(SR//2); bgm[i]=bgm[i]*a+bgm[-SR//2+i]*(1-a)*0.0
save_wav("bgm_forge.wav",bgm)
print("done")
