"""Independent standard-library check of the optional cartographic SVG base.
Verifies rational interpolated triangle polygons, shoreline and contour geometry
at the documented display millipixel precision. It does not audit color, SVG
overlays, source generation, physical terrain, rights or path suitability.
Use validate-world or validate-terrain for exact generated source replay.
"""
from pathlib import Path
from fractions import Fraction
from collections import Counter,defaultdict
import json,re,xml.etree.ElementTree as ET
import argparse,sys
MAX_JSON=2*1024*1024
MAX_SVG=12000000

def triangles(t):
 w,h=t['parameters']['width'],t['parameters']['height'];z=t['height_m']
 def v(x,y):return (Fraction(x),Fraction(y),z[y*w+x])
 for j in range(h-1):
  for i in range(w-1):
   a,b,c,d=v(i,j),v(i+1,j),v(i,j+1),v(i+1,j+1)
   yield a,c,b
   yield b,c,d

def cross(a,b,height):
 # A rational fraction of the original mesh edge, independently computed.
 ratio=Fraction(height-a[2],b[2]-a[2])
 return tuple(a[i]+ratio*(b[i]-a[i]) for i in range(2))
def contour(tri,height):
 if all(p[2]==height for p in tri):return None
 points={v[:2] for v in tri if v[2]==height}
 for a,b in zip(tri,tri[1:]+tri[:1]):
  if min(a[2],b[2])<height<max(a[2],b[2]):points.add(cross(a,b,height))
 return tuple(sorted(points)) if len(points)==2 else None

def clip(tri,level,above):
 points=[]
 for a,b in zip(tri[-1:]+tri[:-1],tri):
  inside=lambda v: (v[2]>level)==above
  if inside(a)!=inside(b):
   points.append(cross(a,b,level))
  if inside(b):points.append(b[:2])
 # Identical convex polygon geometry irrespective of traversal direction.
 return tuple(sorted(set(points))) if len(set(points))>=3 else None

def project(p,q):
 scale=min(Fraction(790,q['width']),Fraction(510,q['height']))
 # Exact rational nearest millipixel, no arbitrary geometric tolerance.
 def coord(v,origin):
  u=(v+Fraction(1,2))*scale*1000
  return origin*1000+(u+Fraction(1,2)).__floor__()
 return coord(p[0],28),coord(p[1],84)

def expected(t):
 sea=t['parameters']['sea_level_m'];q=t['parameters']
 grouped={'water-triangles':Counter(),'land-triangles':Counter()}
 shore=set();contours=defaultdict(set)
 def matrix(poly):return tuple(sorted(project(p,q) for p in poly))
 for tri in triangles(t):
  lo,hi=min(v[2] for v in tri),max(v[2] for v in tri)
  for above,g in [(False,'water-triangles'),(True,'land-triangles')]:
   p=clip(tri,sea,above)
   if p:grouped[g][matrix(p)]+=1
  if lo<=sea<hi:
   v=contour(tri,sea)
   if v:shore.add(v)
  for k in range(max(sea//200+1,-(-lo//200)),hi//200+1):
   v=contour(tri,k*200)
   if v:contours[k*200].add(v)
 return grouped,Counter(matrix(v) for v in shore),{k:Counter(matrix(x) for x in v) for k,v in contours.items()}

def mm(a):
 x,y=a.split('.')
 return int(x)*1000+int(y)
def path_points(body,closed=False):
 tokens=body.split(" ");i=0
 def point():
  nonlocal i
  if i+1>=len(tokens) or not all(re.fullmatch(r"[0-9]+\.[0-9]{3}",v) for v in tokens[i:i+2]):raise ValueError("Invalid map coordinate.")
  p=mm(tokens[i]),mm(tokens[i+1]);i+=2;return p
 while i<len(tokens):
  if tokens[i]!="M":raise ValueError("Unsupported map path.")
  i+=1;points=[point()]
  while i<len(tokens) and tokens[i]=="L":
   i+=1;points.append(point())
  if closed:
   if i>=len(tokens) or tokens[i]!="Z" or len(points)<3:raise ValueError("Invalid clipped polygon.")
   i+=1
  elif len(points)!=2:raise ValueError("Invalid contour line.")
  yield tuple(sorted(points))
def inspect(report,svg):
 report,svg=Path(report),Path(svg)
 if not report.is_file() or report.stat().st_size>MAX_JSON or not svg.is_file() or svg.stat().st_size>MAX_SVG:raise ValueError("Source or SVG is missing or oversized.")
 t=json.loads(report.read_bytes());q=t["parameters"];w,h=q["width"],q["height"];sea=q["sea_level_m"]
 if t["schema"] not in ("wf.terrain.result.v1","wf.terrain.result.v2") or not all(type(v) is int for v in (w,h,sea)) or not (32<=w<=128 and 32<=h<=128 and -2000<=sea<=2000):raise ValueError("Unsupported terrain sample frame.")
 arr=t["height_m"]
 if type(arr) is not list or len(arr)!=w*h or t["summary"]["samples"]!=w*h or not all(type(v) is int and -5000<=v<=6000 for v in arr):raise ValueError("Invalid integer height samples.")
 data=svg.read_bytes()
 if b"<!DOCTYPE" in data.upper() or b"<!ENTITY" in data.upper():raise ValueError("DTD and entity declarations are not accepted.")
 tree=ET.fromstring(data)
 ns={'s':'http://www.w3.org/2000/svg'}
 groups,shore,contours=expected(t)
 for k,v in groups.items():
  actual=Counter()
  for path in tree.findall(f".//s:g[@id='{k}']/s:path",ns):actual.update(path_points(path.attrib['d'],closed=True))
  if actual!=v:raise ValueError(f'Clipped {k} differ: extra {sum((actual-v).values())}, missing {sum((v-actual).values())}.')
 se=tree.find(".//s:path[@id='interpolated-coast']",ns)
 if (Counter(path_points(se.attrib['d'])) if se is not None else Counter())!=shore:raise ValueError('Coast rational segments differ.')
 if se is not None and int(se.attrib['data-segments'])!=sum(shore.values()):raise ValueError('Coast count differs.')
 actual={}
 for path in tree.findall(".//s:path[@class='elevation-contour']",ns):
  k=int(path.attrib['data-height-m'])
  if k in actual:raise ValueError('Duplicate contour level.')
  actual[k]=Counter(path_points(path.attrib['d']))
  if int(path.attrib['data-segments'])!=sum(actual[k].values()):raise ValueError('Contour count differs.')
 if actual!=contours:raise ValueError('Contour rational segments differ.')
 return dict(source_samples=t['summary']['samples'],triangles=2*(t['parameters']['width']-1)*(t['parameters']['height']-1),water_pieces=sum(groups['water-triangles'].values()),land_pieces=sum(groups['land-triangles'].values()),coast_segments=sum(shore.values()),contour_levels=sorted(contours),contour_segments=sum(sum(v.values()) for v in contours.values()),exact_millipixel_geometry=True)


def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument("terrain_report");p.add_argument("cartographic_svg");a=p.parse_args()
 try:
  print(json.dumps(inspect(a.terrain_report,a.cartographic_svg),sort_keys=True))
 except (ValueError,TypeError,KeyError,IndexError,OverflowError,OSError,ET.ParseError,ArithmeticError,AssertionError) as err:
  print("Cartographic consumer refused: "+str(err),file=sys.stderr);return 2
 return 0
if __name__=="__main__":raise SystemExit(main())
