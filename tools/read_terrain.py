"""Independent standard-library terrain data + OBJ consumer.

Verifies explicit height samples, locked values, simple downhill graph and
runoff conservation, and exact OBJ vertex/triangle geometry. This is a local
data-level verification, not terrain simulation, rendering or access proof.
Use validate-terrain in the native tool for deterministic generation replay.
"""
from pathlib import Path
import argparse
import collections
import json
import sys

MAX_BYTES = 2 * 1024 * 1024
BIOMES = ["sea", "coast", "grassland", "woodland", "dryland", "mountain", "snow"]
CARD = [(0, -1), (1, 0), (0, 1), (-1, 0)]


def need(value, message):
    if not value:
        raise ValueError(message)


def integers(values, n, low, high):
    need(type(values) is list and len(values) == n and all(type(v) is int and low <= v <= high for v in values), "Invalid integer sample array.")


def inspect(report_file, mesh_file):
    report_file, mesh_file = Path(report_file), Path(mesh_file)
    need(report_file.is_file() and report_file.stat().st_size <= MAX_BYTES, "Terrain JSON missing or oversized.")
    need(mesh_file.is_file() and mesh_file.stat().st_size <= MAX_BYTES, "Terrain OBJ missing or oversized.")
    r = json.loads(report_file.read_bytes())
    need((r["schema"], r["algorithm"]) in (("wf.terrain.result.v1","integer-lattice-terrain-1"),("wf.terrain.result.v2","integer-organic-terrain-2")), "Unsupported terrain result.")
    q = r["parameters"]
    w, h, spacing = q["width"], q["height"], q["cell_m"]
    need(all(type(v) is int for v in (w, h, spacing, q["sea_level_m"], q["river_min_catchment"])) and 32 <= w <= 128 and 32 <= h <= 128 and 1 <= spacing <= 1000, "Invalid terrain sample frame.")
    n = w*h
    frame = r["frame"]
    need(frame == dict(axes="xz", unit="m", sample_origin_xz_m=[0,0], sample_spacing_m=spacing,
                       sample_extents_xz_m=[0,0,(w-1)*spacing,(h-1)*spacing], height_axis="y"), "Frame differs.")
    heights = r["height_m"]
    integers(heights,n,-5000,6000)
    integers(r["biome_ids"],n,0,6)
    integers(r["temperature_index"],n,0,1000)
    integers(r["moisture_index"],n,0,1000)
    integers(r["flow_to_index"],n,-1,n-1)
    integers(r["catchment_cells"],n,0,n)
    need(r["biome_legend"] == BIOMES, "Unknown biome IDs.")
    land = [y > q["sea_level_m"] for y in heights]
    need(all((biome != 0) == wet for biome, wet in zip(r["biome_ids"],land)), "Water/land classification differs.")
    locks = q["height_locks"]; seen = set()
    for lock in locks:
        x,z,y=lock["x"],lock["z"],lock["height_m"]
        need(all(type(v) is int for v in (x,z,y)) and 0<=x<w and 0<=z<h and (x,z) not in seen and heights[z*w+x]==y, "Authored height lock differs.")
        seen.add((x,z))
    def neighbors(i,diag):
        x,z=i%w,i//w
        d=[(a,b) for a in (-1,0,1) for b in (-1,0,1) if a or b] if diag else CARD
        return [(z+b)*w+x+a for a,b in d if 0<=x+a<w and 0<=z+b<h]
    flow=[]
    for i in range(n):
        lower=[j for j in neighbors(i,True) if heights[j]<heights[i]] if land[i] else []
        flow.append(min(lower,key=lambda j:(heights[j],j)) if lower else -1)
    need(flow==r["flow_to_index"],"Non-downhill or different flow edge.")
    catch=[int(x) for x in land]
    mouths=sinks=mouth_runoff=sink_runoff=0
    for i in sorted((i for i in range(n) if land[i]),key=lambda i:(-heights[i],i)):
        d=flow[i]
        if d<0:sinks+=1;sink_runoff+=catch[i]
        elif not land[d]:mouths+=1;mouth_runoff+=catch[i]
        else:catch[d]+=catch[i]
    need(catch==r["catchment_cells"] and sink_runoff+mouth_runoff==sum(land),"Downhill catchment/runoff doesn't conserve.")
    rivers=[[i,d,catch[i]] for i,d in enumerate(flow) if d>=0 and catch[i]>=q["river_min_catchment"]]
    need(rivers==r["river_edges"],"River segments differ.")
    unseen={i for i in range(n) if land[i]};sizes=[]
    while unseen:
        queue=[unseen.pop()];size=0
        while queue:
            j=queue.pop();size+=1
            for k in neighbors(j,False):
                if k in unseen:unseen.remove(k);queue.append(k)
        sizes.append(size)
    counts=collections.Counter(BIOMES[i] for i in r["biome_ids"])
    expected=dict(samples=n,land_samples=sum(land),sea_samples=n-sum(land),minimum_height_m=min(heights),maximum_height_m=max(heights),
                  land_components_cardinal=len(sizes),largest_land_component_samples=max(sizes,default=0),biome_counts={k:counts[k] for k in BIOMES},
                  river_edge_count=len(rivers),sea_mouth_cells=mouths,interior_sink_cells=sinks,runoff_to_sea_cells=mouth_runoff,
                  runoff_to_internal_sink_cells=sink_runoff,runoff_conserved=True,locked_height_count=len(locks))
    if r["schema"]=="wf.terrain.result.v2":
        need(q["schema"]=="wf.terrain_params.v2","Organic result requires its explicit parameters.")
        expected["coast_edges_cardinal"]=sum(4-sum(land[j] for j in neighbors(i,False)) for i in range(n) if land[i])
        expected["land_component_samples_desc"]=sorted(sizes,reverse=True)
    need(expected==r["summary"],"Report summary differs from arrays.")
    need(r["scope"]["design_only"] is True and r["scope"]["schematic_climate"] is True and r["scope"]["settlements_generated"]==0 and r["scope"]["physical_or_service_authority"] is False,"Incorrect terrain scope.")
    verts=[];faces=[]
    for line in mesh_file.read_text("utf8").splitlines():
        if not line or line.startswith("#") or line=="o WorldForgeTerrain":continue
        cols=line.split(" ")
        need(len(cols)==4 and cols[0] in ("v","f"),"Unsupported OBJ statement.")
        xyz=tuple(map(int,cols[1:]))
        (verts if cols[0]=="v" else faces).append(xyz)
    need(len(verts)==n and len(faces)==2*(w-1)*(h-1),"Wrong mesh count.")
    for i,(x,y,z) in enumerate(verts):
        need((x,y,z)==((i%w)*spacing,heights[i],(i//w)*spacing),"OBJ vertex differs from local height sample.")
    j=0
    for z in range(h-1):
        for x in range(w-1):
            a=z*w+x+1;b=a+1;c=a+w;d=c+1
            need(faces[j]==(a,c,b) and faces[j+1]==(b,c,d),"OBJ face topology differs.")
            j+=2
    return dict(ok=True,vertices=n,faces=len(faces),land_samples=sum(land),sea_samples=n-sum(land),river_edges=len(rivers),
                runoff_conserved=True,source_generation_replay_required=True,design_only=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("terrain_report");p.add_argument("terrain_obj");a=p.parse_args()
    try:
        print(json.dumps(inspect(a.terrain_report,a.terrain_obj),sort_keys=True))
    except (ValueError,TypeError,KeyError,IndexError,OverflowError,OSError,AttributeError) as err:
        print("Terrain consumer refused: "+str(err),file=sys.stderr);return 2
    return 0


if __name__=="__main__":
    raise SystemExit(main())
