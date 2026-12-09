#!/usr/bin/env python3
"""Adds the training dummies of the Tournament Camp to the client's Tibia.dat / Tibia.spr (7.72).

The 7.72 files have no training dummy, so the three of them are drawn by this
script ("The Pell": an oak post bound with rope) and stored as new 2x2 outfits
after the last original one:

    267 Target Dummy (pell)   268 Sparring Dummy (pell with cross arm)   269 Archery Target (straw butt)

Run it once on a clean 7.72 pair; running it again on its own output changes nothing.

    python3 tools/generate/generate-training-dummies.py --things path/to/data/things/772
"""
import argparse
import math
import random
import struct
from pathlib import Path

from PIL import Image, ImageDraw

BASE_OUTFITS = 266
U16_ATTRS = {0, 8, 9, 25, 28, 29}
# ---------------------------------------------------------------- pixel art
# The dummies are drawn here, pixel by pixel, as "The Pell": an oak post sunk in the
# ground and bound with rope. Seeded noise keeps every run identical.
BX = 46  # centre of the tile the creature stands on; the ground line is y = 60
W=H=64
WOOD=[(46,28,14),(78,48,22),(112,72,34),(148,100,50),(184,134,74),(214,172,108)]
DARKWOOD=[(34,22,14),(56,36,20),(82,54,30),(108,74,44),(138,100,62)]
STRAW=[(98,70,18),(142,106,28),(186,148,44),(222,190,76),(244,224,128)]
BURLAP=[(74,58,36),(108,86,54),(142,116,76),(176,148,102),(204,180,134)]
IRON=[(30,32,40),(62,66,78),(100,106,120),(146,154,168),(196,204,216),(236,240,246)]
STONE=[(52,54,56),(84,86,88),(116,118,118),(150,152,150),(184,186,182),(212,214,208)]
ROPE=[(86,66,36),(132,106,62),(178,152,100),(212,192,140)]
RED=[(84,14,14),(134,24,22),(182,40,34),(222,78,62)]
WHITE=[(120,116,104),(170,166,152),(214,210,196),(244,242,232)]
LEATHER=[(48,26,16),(80,46,26),(114,68,38),(150,96,58)]
MOSS=[(30,58,22),(48,88,30),(74,120,42)]
BLUE=[(20,34,84),(34,58,134),(58,92,182),(104,140,220)]
OUT=(18,12,10,255)
def new(): return Image.new('RGBA',(W,H),(0,0,0,0))
def mask(fn):
    m=Image.new('L',(W,H),0); fn(ImageDraw.Draw(m)); return m
def paint(im,m,ramp,mode='flat',seed=1,grain=0.5,outline=True,hi=0.3):
    """mode: cylv (vertical cylinder, lit from the left), cylh (horizontal, lit from the top), ball, flat"""
    r=random.Random(seed); mp=m.load(); p=im.load(); n=len(ramp)
    bb=m.getbbox()
    if not bb: return
    x0,y0,x1,y1=bb
    colg=[r.uniform(-1,1) for _ in range(W)]; rowg=[r.uniform(-1,1) for _ in range(H)]
    for y in range(y0,y1):
        xs=[x for x in range(x0,x1) if mp[x,y]]
        if not xs: continue
        for x in xs:
            if mode=='cylv':
                a,b=xs[0],xs[-1]; t=(x-a)/max(1,b-a); v=1-abs(t-hi)*1.5-(0.25 if t>0.8 else 0); v+=colg[x]*grain*0.25
            elif mode=='cylh':
                ys=[yy for yy in range(y0,y1) if mp[x,yy]]; a,b=ys[0],ys[-1]; t=(y-a)/max(1,b-a); v=1-abs(t-hi)*1.5-(0.25 if t>0.8 else 0); v+=rowg[y]*grain*0.25
            elif mode=='ball':
                cx,cy=(x0+x1-1)/2,(y0+y1-1)/2; rx,ry=max(1,(x1-x0)/2),max(1,(y1-y0)/2)
                dx,dy=(x-cx)/rx,(y-cy)/ry; v=1-math.hypot(dx+0.35,dy+0.4)*0.75+r.uniform(-1,1)*grain*0.12
            else:
                t=((x-x0)/max(1,x1-x0-1)+(y-y0)/max(1,y1-y0-1))/2; v=0.85-t*0.55+r.uniform(-1,1)*grain*0.2
            i=max(1,min(n-1,int(round(v*(n-1)))))
            p[x,y]=ramp[i]+(255,)
    if outline:
        for y in range(y0,y1):
            for x in range(x0,x1):
                if mp[x,y] and any(not(0<=x+dx<W and 0<=y+dy<H) or not mp[x+dx,y+dy] for dx,dy in ((1,0),(-1,0),(0,1),(0,-1))):
                    c=ramp[0]; p[x,y]=(c[0]*2//3,c[1]*2//3,c[2]*2//3,255)
def poly(pts): return mask(lambda d:d.polygon(pts,fill=255))
def rect(x0,y0,x1,y1): return mask(lambda d:d.rectangle((x0,y0,x1,y1),fill=255))
def ell(x0,y0,x1,y1): return mask(lambda d:d.ellipse((x0,y0,x1,y1),fill=255))
def px(im,pts,c):
    p=im.load()
    for x,y in pts:
        if 0<=x<W and 0<=y<H: p[x,y]=tuple(c)+(255,) if len(c)==3 else c
def line(im,a,b,c,w=1): ImageDraw.Draw(im).line([a,b],fill=tuple(c)+(255,),width=w)
def straw(im,cx,cy,n,spread,length,seed,ang=(0,360)):
    r=random.Random(seed)
    for _ in range(n):
        a=math.radians(r.uniform(*ang)); l=r.uniform(length*0.5,length)
        sx,sy=cx+r.uniform(-spread,spread),cy+r.uniform(-spread,spread)
        line(im,(sx,sy),(sx+math.cos(a)*l,sy-math.sin(a)*l),STRAW[r.choice((1,2,3,3,4))])
def bands(im,m,ramp,step=3,slope=1):
    """rope / stripes over a mask"""
    mp=m.load(); p=im.load()
    for y in range(H):
        for x in range(W):
            if mp[x,y]:
                k=(x*slope+y)%step; p[x,y]=ramp[min(len(ramp)-1,1+k)]+(255,) if k<step-1 else ramp[0]+(255,)

def post(im,top=12,seed=11):
    paint(im,ell(BX-11,54,BX+11,62),DARKWOOD,'ball',3,grain=1)
    paint(im,rect(BX-6,top,BX+6,58),WOOD,'cylv',seed,grain=1)
    paint(im,ell(BX-6,top-4,BX+6,top+4),[WOOD[1],WOOD[3],WOOD[4],WOOD[5]],'flat',5)
    px(im,[(BX-1,top),(BX,top),(BX+1,top-1),(BX-2,top-1)],WOOD[2]); px(im,[(BX,top-1)],WOOD[1])
def rope(im,y,half=7):
    m=rect(BX-half,y,BX+half,y+4); bands(im,m,ROPE,3); paint(im,rect(BX-half,y,BX+half,y),ROPE[:2],'flat',1,outline=False)
    px(im,[(BX-half,yy) for yy in range(y,y+5)]+[(BX+half,yy) for yy in range(y,y+5)],(40,28,14))
def scars(im,spots):
    for (x,y,l) in spots:
        for i in range(l): px(im,[(x+i,y-i//2)],WOOD[0])
        px(im,[(x+i,y-i//2+1) for i in range(l)],WOOD[5])
def pell():
    im=new(); post(im); rope(im,20); rope(im,44)
    paint(im,rect(BX-7,27,BX+7,40),LEATHER,'cylv',9,grain=0.6)
    px(im,[(BX-5,29),(BX+5,29),(BX-5,38),(BX+5,38)],IRON[4])
    for i in range(-3,4): px(im,[(BX+i,33+i),(BX+i,33-i)],RED[2])
    scars(im,((BX-4,17,5),(BX+1,24,4),(BX-3,50,6),(BX+2,53,3)))
    line(im,(BX+4,15),(BX+13,9),WOOD[4]); px(im,[(BX+13,8),(BX+14,9),(BX+14,8)],WHITE[3]); px(im,[(BX+12,8),(BX+13,10)],RED[2])
    return im
def sparring():
    """Same post with a cross arm, an iron cap and a battered buckler: it 'fights back'."""
    im=new()
    # cross arm behind the post
    paint(im,rect(BX-22,22,BX+16,26),WOOD,'cylh',21,grain=1)
    px(im,[(BX-22,y) for y in range(22,27)],WOOD[5]); 
    post(im,seed=12)
    # iron cap on the top
    paint(im,ell(BX-7,7,BX+7,16),IRON,'ball',22)
    paint(im,rect(BX-7,13,BX+7,15),IRON[1:4],'cylv',23)
    px(im,[(BX-4,14),(BX,14),(BX+4,14)],IRON[5])
    rope(im,20); rope(im,44)
    # iron strike plate
    paint(im,rect(BX-7,28,BX+7,40),IRON[:5],'cylv',24,grain=0.5)
    px(im,[(BX-5,30),(BX+5,30),(BX-5,38),(BX+5,38)],IRON[5])
    px(im,[(BX-2,33),(BX-1,34),(BX,35),(BX+2,32),(BX+3,33)],IRON[0])
    # buckler hanging from the left end of the arm
    cx=BX-17
    paint(im,ell(cx-7,22,cx+7,38),WOOD,'ball',25,grain=0.6)
    for a in range(0,360,8):
        px(im,[(round(cx+7*math.cos(math.radians(a))),round(30+8*math.sin(math.radians(a))))],IRON[2])
    paint(im,ell(cx-2,28,cx+2,32),IRON,'ball',26)
    # short club stub on the right end
    paint(im,ell(BX+13,19,BX+19,29),DARKWOOD,'ball',27)
    px(im,[(BX+14,21),(BX+17,20),(BX+18,25),(BX+15,27)],IRON[4])
    scars(im,((BX-3,50,6),(BX+2,53,3)))
    return im
def butt():
    """Archery butt: coiled straw disc with painted rings, roped to a shorter post."""
    im=new()
    post(im,top=30,seed=13); rope(im,48)
    # braces
    paint(im,poly([(BX-6,46),(BX-6,50),(BX-13,59),(BX-15,58)]),DARKWOOD[1:],'flat',31)
    paint(im,poly([(BX+6,46),(BX+6,50),(BX+13,59),(BX+15,58)]),DARKWOOD,'flat',32)
    cy=24
    disc=ell(BX-15,cy-17,BX+15,cy+17)
    paint(im,disc,STRAW,'ball',33,grain=1)
    # coil lines of the straw rope
    p=im.load(); dm=disc.load()
    for r_ in (14,11):
        for a in range(0,360,3):
            x=round(BX+r_*math.cos(math.radians(a))); y=round(cy+(r_*17/15)*math.sin(math.radians(a)))
            if dm[x,y]: p[x,y]=STRAW[1]+(255,)
    paint(im,ell(BX-9,cy-10,BX+9,cy+10),RED[1:],'flat',34,outline=False)
    paint(im,ell(BX-6,cy-7,BX+6,cy+7),WHITE[1:],'flat',35,outline=False)
    paint(im,ell(BX-3,cy-3,BX+3,cy+3),RED[1:],'flat',36,outline=False)
    px(im,[(BX,cy)],(20,14,10))
    # two arrows stuck in it
    line(im,(BX-5,cy+4),(BX-13,cy+10),WOOD[4]); px(im,[(BX-13,cy+11),(BX-14,cy+10),(BX-14,cy+11)],WHITE[3])
    line(im,(BX+4,cy-3),(BX+12,cy-10),WOOD[4]); px(im,[(BX+12,cy-11),(BX+13,cy-10),(BX+13,cy-11)],WHITE[3]); px(im,[(BX+11,cy-11),(BX+13,cy-9)],RED[2])
    return im

DUMMIES = [("Target Dummy", pell), ("Sparring Dummy", sparring), ("Archery Target", butt)]

class Dat:
    def __init__(self, raw):
        self.raw = raw
        self.signature, self.items, self.outfits, self.effects, self.missiles = struct.unpack_from("<IHHHH", raw, 0)
        self.item_sprites = {}
        self.outfit_end = None
        pos = 12
        for kind, first, last in (("item", 100, self.items), ("outfit", 1, self.outfits)):
            for thing_id in range(first, last + 1):
                pos, sprites, width, height = self._thing(pos)
                if kind == "item":
                    self.item_sprites[thing_id] = (sprites, width, height)
            if kind == "outfit":
                self.outfit_end = pos

    def _thing(self, pos):
        raw = self.raw
        while True:
            attr = raw[pos]
            pos += 1
            if attr == 0xFF:
                break
            if attr in U16_ATTRS:
                pos += 2
            elif attr in (21, 24):  # light, displacement
                pos += 4
        width, height = raw[pos], raw[pos + 1]
        pos += 2
        if width > 1 or height > 1:
            pos += 1
        layers, px, py, pz, phases = raw[pos:pos + 5]
        pos += 5
        count = width * height * layers * px * py * pz * phases
        sprites = struct.unpack_from(f"<{count}H", raw, pos)
        return pos + 2 * count, sprites, width, height


class Spr:
    def __init__(self, raw):
        self.raw = raw
        self.signature, self.count = struct.unpack_from("<IH", raw, 0)

    def image(self, sprite_id):
        image = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        if not 0 < sprite_id <= self.count:
            return image
        offset = struct.unpack_from("<I", self.raw, 6 + (sprite_id - 1) * 4)[0]
        if not offset:
            return image
        size = struct.unpack_from("<H", self.raw, offset + 3)[0]
        pos, end, pixel, pixels = offset + 5, offset + 5 + size, 0, image.load()
        while pos < end:
            transparent, colored = struct.unpack_from("<2H", self.raw, pos)
            pos += 4
            pixel += transparent
            for _ in range(colored):
                pixels[pixel % 32, pixel // 32] = (self.raw[pos], self.raw[pos + 1], self.raw[pos + 2], 255)
                pos += 3
                pixel += 1
        return image


def encode_sprite(image):
    """One 32x32 RGBA tile -> sprite record (colour key, size, transparent/coloured runs)."""
    raw = image.tobytes()
    flat = [raw[index:index + 4] for index in range(0, 4096, 4)]
    body, pos = bytearray(), 0
    while pos < 1024:
        start = pos
        while pos < 1024 and flat[pos][3] == 0:
            pos += 1
        if pos == 1024:
            break
        transparent, start = pos - start, pos
        while pos < 1024 and flat[pos][3] != 0:
            pos += 1
        body += struct.pack("<2H", transparent, pos - start)
        for red, green, blue, _ in flat[start:pos]:
            body += bytes((red, green, blue))
    return bytes((255, 0, 255)) + struct.pack("<H", len(body)) + bytes(body)


def build(things, out):
    dat_raw, spr_raw = (things / "Tibia.dat").read_bytes(), (things / "Tibia.spr").read_bytes()
    dat, spr = Dat(dat_raw), Spr(spr_raw)
    if dat.outfits == BASE_OUTFITS + len(DUMMIES):
        print("The dummies are already in these files; nothing to do.")
        return False
    if dat.outfits != BASE_OUTFITS:
        raise SystemExit(f"Expected a 7.72 Tibia.dat with {BASE_OUTFITS} outfits, found {dat.outfits}.")

    records, entries, next_id = [], bytearray(), spr.count
    for _, draw in DUMMIES:
        image = draw()
        tiles = []
        for row in range(2):  # sprite order: bottom right tile first
            for column in range(2):
                tile = image.crop(((1 - column) * 32, (1 - row) * 32, (2 - column) * 32, (2 - row) * 32))
                if tile.getbbox() is None:
                    tiles.append(0)
                    continue
                next_id += 1
                records.append(encode_sprite(tile))
                tiles.append(next_id)
        # displacement 8,8 like every outfit; 2x2 tiles, exact size 64, 1 layer, 4 directions (same picture), 1 frame
        entries += bytes((24, 8, 0, 8, 0, 0xFF, 2, 2, 64, 1, 4, 1, 1, 1)) + struct.pack("<16H", *(tiles * 4))
    if next_id > 0xFFFF:
        raise SystemExit("Tibia.spr has no room for more sprites.")

    new_dat = bytearray(dat_raw[:dat.outfit_end] + bytes(entries) + dat_raw[dat.outfit_end:])
    struct.pack_into("<H", new_dat, 6, dat.outfits + len(DUMMIES))

    added, table_end = len(records), 6 + spr.count * 4
    offsets = [offset + 4 * added if offset else 0 for offset in struct.unpack_from(f"<{spr.count}I", spr_raw, 6)]
    data, position = spr_raw[table_end:], len(spr_raw) + 4 * added
    for record in records:
        offsets.append(position)
        position += len(record)
    new_spr = struct.pack("<IH", spr.signature, spr.count + added) + struct.pack(f"<{len(offsets)}I", *offsets) + data + b"".join(records)

    out.mkdir(parents=True, exist_ok=True)
    (out / "Tibia.dat").write_bytes(bytes(new_dat))
    (out / "Tibia.spr").write_bytes(new_spr)
    print(f"Added {len(DUMMIES)} outfits ({BASE_OUTFITS + 1}-{BASE_OUTFITS + len(DUMMIES)}) and {added} sprites to {out}.")
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--things", required=True, type=Path, help="folder with the client's Tibia.dat and Tibia.spr (data/things/772)")
    parser.add_argument("--out", type=Path, help="where to write the new pair (default: over the originals)")
    args = parser.parse_args()
    build(args.things, args.out or args.things)


if __name__ == "__main__":
    main()
