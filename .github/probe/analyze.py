import sys,zlib,struct,json
p=sys.argv[1]
d=open(p,'rb').read();pos=8;idat=b'';w=h=0
while pos<len(d):
    n,=struct.unpack('>I',d[pos:pos+4]);k=d[pos+4:pos+8];b=d[pos+8:pos+8+n];pos+=12+n
    if k==b'IHDR':w,h,bd,ct=struct.unpack('>IIBB',b[:10])
    if k==b'IDAT':idat+=b
bpp={2:3,6:4}[ct];raw=zlib.decompress(idat);st=w*bpp;rows=[];prev=bytearray(st);i=0
for y in range(h):
    f=raw[i];line=bytearray(raw[i+1:i+1+st]);i+=1+st
    for x in range(st):
        a=line[x-bpp] if x>=bpp else 0;c=prev[x-bpp] if x>=bpp else 0;u=prev[x]
        if f==1:line[x]=(line[x]+a)&255
        elif f==2:line[x]=(line[x]+u)&255
        elif f==3:line[x]=(line[x]+(a+u)//2)&255
        elif f==4:
            q=a+u-c;pa,pb,pc=abs(q-a),abs(q-u),abs(q-c);line[x]=(line[x]+(a if pa<=pb and pa<=pc else u if pb<=pc else c))&255
    rows.append(line);prev=line
cols=set();white=0;tot=0
for y in range(0,h,4):
    for x in range(0,w,4):
        px=tuple(rows[y][x*bpp:x*bpp+3]);cols.add(px);white+=px==(255,255,255);tot+=1
r={"file":p,"w":w,"h":h,"distinct_colors":len(cols),"pure_white_pct":round(100*white/tot,1)}
print(json.dumps(r))
