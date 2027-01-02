"""Independent standard-library audit of optional spill-routing design data.

Verifies exact source bytes, source downhill adjacency, independently recomputed
minimax spill elevations, deterministic predecessor DAG, contributing-cell
accounting and land basin groups. Not water volume, rainfall or physical rights.
Use native validate-world to prove the terrain generator's source replay.
"""
from pathlib import Path
import argparse, collections, hashlib, heapq, json, sys

MAX_BYTES=2*1024*1024
CLASSES=["UNCLASSIFIED","BOUNDARY_CONNECTED_BELOW_SEA","ENCLOSED_BELOW_SEA","DRY_SOURCE_SINK"]

def need(ok,message):
    if not ok:raise ValueError(message)

def neighbors(i,w,h,diag):
    x,z=i%w,i//w
    return [(z+b)*w+x+a for b in (-1,0,1) for a in (-1,0,1) if (a or b) and (diag or abs(a)+abs(b)==1) and 0<=x+a<w and 0<=z+b<h]

def compute(y,w,h,sea,threshold,flow):
    n=w*h
    low={i for i,v in enumerate(y) if v<=sea}
    land=set(range(n))-low
    ocean={i for i in low if i%w in (0,w-1) or i//w in (0,h-1)}
    queue=collections.deque(sorted(ocean))
    while queue:
        i=queue.popleft()
        for j in neighbors(i,w,h,False):
            if j in low and j not in ocean:ocean.add(j);queue.append(j)
    # Independent source terminal path following (memoized), not a flood.
    actual=[]
    for i in range(n):
        lower=[j for j in neighbors(i,w,h,True) if y[j]<y[i]] if i in land else []
        actual.append(min(lower,key=lambda j:(y[j],j)) if lower else -1)
    need(actual==flow,"Source strict downhill edges differ.")
    types=[0]*n
    for i in low:types[i]=1 if i in ocean else 2
    for start in sorted(land):
        path=[];at=start
        while types[at]==0:
            path.append(at)
            if flow[at]<0:types[at]=3;break
            at=flow[at]
        for i in path:types[i]=types[at]
    strict=collections.Counter(types[i] for i in land)
    # Minimax distance from the declared sea-level boundary surface.
    spill=[None]*n;rank=[-1]*n;order=[];heap=[]
    for i in ocean:spill[i]=sea;heapq.heappush(heap,(sea,i))
    while heap:
        cost,i=heapq.heappop(heap)
        if rank[i]>=0 or spill[i]!=cost:continue
        rank[i]=len(order);order.append(i)
        for j in neighbors(i,w,h,True):
            if j in ocean or rank[j]>=0:continue
            nxt=max(cost,y[j])
            if spill[j] is None or nxt<spill[j]:spill[j]=nxt;heapq.heappush(heap,(nxt,j))
    need(not ocean or len(order)==n,"Incomplete minimax reachability.")
    parent=[-1]*n;depth=[None]*n;conditional=[False]*n;count=[0]*n;conditional_count=[0]*n
    for i in order:
        if i in ocean:continue
        eligible=[j for j in neighbors(i,w,h,True) if 0<=rank[j]<rank[i] and spill[j]<=spill[i]]
        need(bool(eligible),"No predecessor for reachable sample.")
        p=min(eligible,key=lambda j:(spill[j],y[j],j));parent[i]=p
        depth[i]=max(0,spill[i]-y[i]);conditional[i]=depth[i]>0 or y[p]>=y[i] or conditional[p]
        if i in land:count[i]=1;conditional_count[i]=int(conditional[i])
    for i in reversed(order):
        if parent[i]>=0:count[parent[i]]+=count[i];conditional_count[parent[i]]+=conditional_count[i]
    outlet=sum(count[i] for i in ocean);closed=len(land) if not ocean else 0
    cond=sum(conditional[i] for i in land);direct=outlet-cond
    need(outlet+closed==len(land) and direct>=0 and sum(conditional_count[i] for i in ocean)==cond,"Contributing-cell balance differs.")
    rivers=[[i,parent[i],count[i],conditional_count[i],conditional[i]] for i in range(n) if parent[i]>=0 and count[i]>=threshold]
    # Cardinal-connected positive land fill gaps at a shared spill level.
    remaining={i for i in land if depth[i] is not None and depth[i]>0}
    basin_index=[-1]*n;basins=[]
    for start in sorted(remaining):
        if start not in remaining:continue
        remaining.remove(start);group=[start];queue=collections.deque([start]);level=spill[start]
        while queue:
            i=queue.popleft()
            for j in neighbors(i,w,h,False):
                if j in remaining and spill[j]==level:remaining.remove(j);queue.append(j);group.append(j)
        order_index=len(basins)
        for i in group:basin_index[i]=order_index
        xs=[i%w for i in group];zs=[i//w for i in group]
        basins.append(dict(basin_id=f"basin_{order_index+1:04d}",lowest_sample_index=start,sample_count=len(group),spill_elevation_m=level,
                           minimum_source_height_m=min(y[i] for i in group),maximum_fill_gap_m=max(depth[i] for i in group),
                           bounds_samples_xz=[min(xs),min(zs),max(xs),max(zs)]))
    status="HOLD_NO_OCEAN_OUTLET" if not ocean else ("NO_LAND_SAMPLES" if not land else ("CONDITIONAL_SPILL_POTENTIAL" if cond else "DOWNHILL_POTENTIAL_ONLY"))
    return dict(status=status,boundary_connected_below_sea=[i in ocean for i in range(n)],source_terminal_class=types,spill_surface_m=spill,fill_gap_m=depth,
                overflow_to_index=parent,flood_rank=rank,conditional_overflow=conditional,overflow_catchment_cells=count,conditional_catchment_cells=conditional_count,
                overflow_edges=rivers,basin_index=basin_index,basins=basins,
                summary=dict(samples=n,land_samples=len(land),boundary_connected_below_sea_samples=len(ocean),
                             enclosed_below_sea_samples=len(low-ocean),source_to_boundary_connected_land_cells=strict[1],source_to_enclosed_below_sea_land_cells=strict[2],
                             source_to_dry_sink_land_cells=strict[3],potential_outlet_land_cells=outlet,potential_downhill_land_cells=direct,potential_conditional_land_cells=cond,
                             closed_no_outlet_land_cells=closed,potential_edge_count=len(rivers),land_fill_gap_samples=sum(b['sample_count'] for b in basins),
                             land_basins=len(basins),maximum_land_fill_gap_m=max((b['maximum_fill_gap_m'] for b in basins),default=0),contributing_land_cells_conserved=True))

def inspect(terrain_file,report_file):
    a,b=Path(terrain_file),Path(report_file)
    need(a.is_file() and b.is_file() and a.stat().st_size<=MAX_BYTES and b.stat().st_size<=MAX_BYTES,"Source/report missing or oversized.")
    original=a.read_bytes();t=json.loads(original);r=json.loads(b.read_bytes());q=t["parameters"]
    need(t["schema"] in ("wf.terrain.result.v1","wf.terrain.result.v2"),"Unsupported terrain result.")
    w,h,sea,threshold=q["width"],q["height"],q["sea_level_m"],q["river_min_catchment"]
    need(all(type(v) is int for v in (w,h,sea,threshold,q["cell_m"])) and 32<=w<=128 and 32<=h<=128 and -2000<=sea<=2000 and 2<=threshold<=1024 and 1<=q["cell_m"]<=1000,"Unsupported explicit frame.")
    y,flow=t["height_m"],t["flow_to_index"];n=w*h
    need(type(y) is list and len(y)==n and all(type(v) is int and -5000<=v<=6000 for v in y),"Invalid height samples.")
    need(type(flow) is list and len(flow)==n and all(type(v) is int and -1<=v<n for v in flow),"Invalid source flow.")
    result=compute(y,w,h,sea,threshold,flow)
    s=result["summary"];strict=t["summary"]
    need(s["land_samples"]==strict["land_samples"] and s["source_to_dry_sink_land_cells"]==strict["runoff_to_internal_sink_cells"] and s["source_to_boundary_connected_land_cells"]+s["source_to_enclosed_below_sea_land_cells"]==strict["runoff_to_sea_cells"],"Strict source accounting differs.")
    result.update(schema="wf.hydrology.result.v1",algorithm="boundary-sea-minimax-spill-1",terrain_result_sha256=hashlib.sha256(original).hexdigest(),
                  frame=t["frame"],source_parameters=dict(terrain_schema=t["schema"],id=q["id"],width=w,height=h,cell_m=q["cell_m"],sea_level_m=sea,min_catchment_cells=threshold),
                  source_terminal_class_legend=CLASSES,scope=dict(design_only=True,terrain_modified=False,outlet_policy="BOUNDARY_CONNECTED_BELOW_SEA_CARDINAL",
                  potential_neighbor_mode="D8_EARLIER_FLOOD_RANK",runoff_unit="CONTRIBUTING_LAND_SAMPLE_CELLS",fill_gap_unit="ELEVATION_METRES_NOT_WATER_VOLUME",
                  actual_water_volume=False,physical_or_service_authority=False,used_by_site_or_road_constraints=False))
    # JSON integer/bool types must not silently conflate true with 1.
    need(json.dumps(result,sort_keys=True,separators=(",",":"))==json.dumps(r,sort_keys=True,separators=(",",":")),"Hydrology differs from exact source-backed independent result.")
    return dict(ok=True,source_sha256=result["terrain_result_sha256"],summary=s,status=result["status"],exact_minimax_and_predecessor_replay=True,physical_or_service_authority=False)

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("terrain_report");p.add_argument("hydrology_report");a=p.parse_args()
    try:print(json.dumps(inspect(a.terrain_report,a.hydrology_report),sort_keys=True))
    except (ValueError,TypeError,KeyError,IndexError,OverflowError,OSError,AttributeError) as err:
        print("Hydrology consumer refused: "+str(err),file=sys.stderr);return 2
    return 0
if __name__=="__main__":raise SystemExit(main())

