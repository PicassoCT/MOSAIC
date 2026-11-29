"""Use the shipped S3O geometry, not hand-written approximate test bounds."""
from pathlib import Path
import struct,subprocess,tempfile,json
b=Path('objects3d/gCScrapHeap.s3o').read_bytes();infos={};names=[]
def string(p):return b[p:b.index(b'\0',p)].decode()
def visit(at,parent='[null]'):
 h=struct.unpack_from('<10i3f',b,at);name=string(h[0]);names.append(name)
 verts=[struct.unpack_from('<8f',b,h[4]+i*32)[:3] for i in range(h[3])]
 infos[name]=dict(name=name,parent=parent,offset=list(h[10:]),isEmpty=not verts,
  min=[min(v[a] for v in verts) if verts else 0 for a in range(3)],
  max=[max(v[a] for v in verts) if verts else 0 for a in range(3)])
 for child in struct.unpack_from('<'+'i'*h[1],b,h[2]):visit(child,name)
visit(struct.unpack_from('<i',b,36)[0])
def lua(v):
 if isinstance(v,bool):return str(v).lower()
 if isinstance(v,str):return json.dumps(v)
 if isinstance(v,(int,float)):return repr(v)
 if isinstance(v,list):return '{'+','.join(lua(x) for x in v)+'}'
 return '{'+','.join('['+lua(k)+']='+lua(x) for k,x in v.items())+'}'
with tempfile.TemporaryDirectory(prefix='excavator-geometry-') as tmp:
 fixture=Path(tmp)/'model.lua';fixture.write_text('return '+lua(dict(infos=infos,names=names))+'\n')
 subprocess.run(['lua','tests/scrapheap_excavator_test.lua',str(fixture)],check=True)
