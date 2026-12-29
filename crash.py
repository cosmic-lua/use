import sys,struct,re
d=open(sys.argv[1],'rb').read()
n,rva=struct.unpack_from('<II',d,8)
s={}
for i in range(n):
    t,sz,o=struct.unpack_from('<III',d,rva+12*i); s.setdefault(t,(sz,o))
print('streams',{hex(k):v for k,v in s.items()})
if 6 in s:
    sz,o=s[6]; tid,_,code,fl,rec,addr,np=struct.unpack_from('<IIIIQQI',d,o); print('exception tid',tid,'code',hex(code),'flags',hex(fl),'addr',hex(addr))
    csz,crva=struct.unpack_from('<II',d,o+8+32+15*8)
    rip,=struct.unpack_from('<Q',d,crva+0xf8); rsp,=struct.unpack_from('<Q',d,crva+0x98); print('rip',hex(rip),'rsp',hex(rsp)); print('regs',[hex(x) for x in struct.unpack_from('<16Q',d,crva+0x78)])
mods=[]
if 4 in s:
    sz,o=s[4]; c,=struct.unpack_from('<I',d,o)
    for i in range(c):
        b,size,ck,ts,name=struct.unpack_from('<QIIII',d,o+4+108*i); l,=struct.unpack_from('<I',d,name); mods.append((b,size,d[name+4:name+4+l].decode('utf-16le')))
    print([m for m in mods if m[0]<=rip<m[0]+m[1]], [m for m in mods if 'chrome' in m[2]])
if 3 in s:
    sz,o=s[3]; c,=struct.unpack_from('<I',d,o); print('threads',c)
for m in sorted(set(re.findall(rb'[\x20-\x7e]{6,200}',d))):
    if re.search(rb'(?i)oom|out of memory|check fail|fatal|v8[-_]|wasm|terminat|allocation|reason|url|bfcache|discard|hang|unresponsive|heap',m): print(m.decode()[:200])
