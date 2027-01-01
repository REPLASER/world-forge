extends RefCounted
## Design-time conserved regional logistics. No simulated people, prices or time.
const F=preload("res://core/forge.gd")
const MAX_Q := 1000000

static func ascii_id(v:Variant)->bool:
	return v is String and not v.is_empty() and v.length()<=32 and v.is_valid_ascii_identifier()

static func quantities(v:Variant,resources:Array)->bool:
	if not v is Dictionary:return false
	for k in v:
		if not k is String or not resources.has(k) or not F.valid_int(v[k],0,MAX_Q):return false
	return true

# All v2 quantities are integer grams, including explicit coproduct/loss accounts.
# A batch is bounded to MAX_Q grams total; max_batches is at most 10000.
static func valid_mass_recipe(recipe:Variant,resources:Array,ids:Dictionary)->bool:
	if not recipe is Dictionary or recipe.size()!=4 or not ascii_id(recipe.get("id")) or ids.has(recipe.id) or not F.valid_int(recipe.get("max_batches"),0,10000):
		return false
	if not quantities(recipe.get("inputs_g"),resources) or not quantities(recipe.get("outputs_g"),resources) or recipe.inputs_g.is_empty() or recipe.outputs_g.is_empty():
		return false
	var input_mass:=0
	var output_mass:=0
	var last_input:=-1
	var first_output:=resources.size()
	for key in recipe.inputs_g:
		var q:int=int(recipe.inputs_g[key])
		if q<=0:return false
		input_mass+=q
		last_input=maxi(last_input,resources.find(key))
	for key in recipe.outputs_g:
		var q:int=int(recipe.outputs_g[key])
		if q<=0:return false
		output_mass+=q
		first_output=mini(first_output,resources.find(key))
	return input_mass<=MAX_Q and input_mass==output_mass and last_input<first_output

static func checked(data:Variant)->Dictionary:
	if not data is Dictionary or not data.get("schema") is String or not data.get("resources") is Array or not data.get("settlements") is Array or not data.get("routes") is Array:
		return F.issue("Expected wf.region.v1, wf.region.v2 or wf.region.v3 with resources, settlements and routes.")
	var scalable:bool=data.schema=="wf.region.v3"
	var mass:bool=data.schema in ["wf.region.v2","wf.region.v3"]
	if mass:
		if data.size()!=6 or data.get("quantity_unit")!="g" or not data.get("period") is String or data.period.is_empty() or data.period.length()>48:
			return F.issue("Mass region requires quantity_unit=g and a named planning period.")
	elif data.schema!="wf.region.v1" or data.size()!=4:
		return F.issue("Expected wf.region.v1 with resources, settlements and routes.")
	var resource_limit:int=16 if mass else 8
	var site_limit:int=16 if scalable else 3
	var route_limit:int=48 if scalable else 3
	if data.resources.is_empty() or data.resources.size()>resource_limit or data.settlements.size()<2 or data.settlements.size()>site_limit or data.routes.size()>route_limit:
		return F.issue("Region supports 1-%d ordered resources, 2-%d settlements, up to %d routes."%[resource_limit,site_limit,route_limit])
	var resources:Array=data.resources
	var seen:={}
	for name in resources:
		if not ascii_id(name) or seen.has(name):return F.issue("Invalid or duplicate resource.")
		seen[name]=true
	var sites:={}
	for s in data.settlements:
		if not s is Dictionary or s.size()!=5 or not ascii_id(s.get("id")) or sites.has(s.id) or not s.get("name") is String or s.name.is_empty() or s.name.length()>48:
			return F.issue("Invalid or duplicate settlement.")
		if not quantities(s.get("stock"),resources) or not quantities(s.get("demand"),resources) or not s.get("recipes") is Array or s.recipes.size()>4:
			return F.issue("Invalid stock, demand or recipes in settlement "+str(s.id))
		var ids:={}
		for recipe in s.recipes:
			if mass:
				if not valid_mass_recipe(recipe,resources,ids):
					return F.issue("Invalid mass recipe: positive integer grams, equal total inputs/outputs, and all inputs before outputs are required in "+str(s.id))
				ids[recipe.id]=true
				continue
			if not recipe is Dictionary or recipe.size()!=6 or not ascii_id(recipe.get("id")) or ids.has(recipe.id) or not recipe.get("input") is String or not recipe.get("output") is String or not resources.has(recipe.input) or not resources.has(recipe.output):
				return F.issue("Invalid or duplicate recipe in "+str(s.id))
			if resources.find(recipe.input)>=resources.find(recipe.output):
				return F.issue("Recipe input must precede output in resource order: "+str(recipe.id))
			if not F.valid_int(recipe.get("input_units"),1,1000) or not F.valid_int(recipe.get("output_units"),1,1000) or not F.valid_int(recipe.get("max_batches"),0,10000):
				return F.issue("Invalid recipe quantities: "+str(recipe.id))
			ids[recipe.id]=true
		sites[s.id]=s
	var edges:={}
	var pairs:={}
	for edge in data.routes:
		if not edge is Dictionary or edge.size()!=6 or not ascii_id(edge.get("id")) or edges.has(edge.id) or not edge.get("a") is String or not edge.get("b") is String or edge.a==edge.b or not sites.has(edge.a) or not sites.has(edge.b):
			return F.issue("Invalid region route.")
		if not F.valid_int(edge.get("length"),1,100000) or not F.valid_int(edge.get("capacity"),0,MAX_Q) or not edge.get("enabled") is bool:
			return F.issue("Route needs positive length, integer capacity, boolean enabled.")
		var endpoints:Array=[edge.a,edge.b]
		endpoints.sort()
		var pair_key:String="|".join(endpoints)
		if pairs.has(pair_key):return F.issue("Parallel routes are not supported.")
		pairs[pair_key]=true
		edges[edge.id]=edge
	return {"ok":true,"sites":sites,"edges":edges,"resources":resources,"mass":mass,"scalable":scalable,"period":data.get("period","")}

static func state(ck:Dictionary)->Dictionary:
	var sites:={}
	var ids:Array=ck.sites.keys()
	ids.sort()
	for sid in ids:
		var raw:Dictionary=ck.sites[sid]
		var ledger:={}
		for good in ck.resources:
			var opening:int=raw.stock.get(good,0)
			var demand:int=raw.demand.get(good,0)
			var target:=0
			for recipe in raw.recipes:
				if ck.mass:
					target+=int(recipe.inputs_g.get(good,0))*int(recipe.max_batches)
				elif recipe.input==good:target+=int(recipe.input_units)*int(recipe.max_batches)
			ledger[good]={"opening":opening,"produced":0,"imports":0,"exports":0,"final_demand":demand,"final_consumed":0,"recipe_input_target":target,"recipe_consumed":0,"unmet":demand,"remaining":opening}
		sites[sid]={"id":sid,"name":raw.name,"ledger":ledger,"recipes":[]}
	var edges:={}
	var edge_ids:Array=ck.edges.keys()
	edge_ids.sort()
	for id in edge_ids:
		var edge:Dictionary=ck.edges[id]
		var active:int=int(edge.capacity) if edge.enabled else 0
		edges[id]={"id":id,"a":edge.a,"b":edge.b,"length":int(edge.length),"configured_capacity":int(edge.capacity),"enabled":edge.enabled,"active_capacity":active,"used":0,"remaining":active}
	var adjacency:Dictionary={}
	if ck.scalable:
		for sid in ids:adjacency[sid]=[]
		for id in edge_ids:
			var edge:Dictionary=edges[id]
			adjacency[edge.a].append(id)
			adjacency[edge.b].append(id)
	return {"sites":sites,"ids":ids,"edges":edges,"edge_ids":edge_ids,"transfers":[],"scalable":ck.scalable,"adjacency":adjacency}

static func surplus(line:Dictionary)->int:
	return maxi(0,int(line.remaining)-int(line.final_demand)-int(line.recipe_input_target))

static func deficit(line:Dictionary)->int:
	return maxi(0,int(line.final_demand)+int(line.recipe_input_target)-int(line.remaining))

static func edge_between(st:Dictionary,a:String,b:String)->String:
	for id:String in st.edge_ids:
		var edge:Dictionary=st.edges[id]
		if int(edge.remaining)>0 and ((edge.a==a and edge.b==b) or (edge.a==b and edge.b==a)):return id
	return ""

static func path_capacity(st:Dictionary,path:Array)->Dictionary:
	var distance:=0
	var units:=MAX_Q
	for id in path:
		distance+=int(st.edges[id].length)
		units=mini(units,int(st.edges[id].remaining))
	return {"ids":path,"distance":distance,"units":units}

# Exactly 2-3 sites; enumerate the direct path and the at-most-one intermediate.
# Resource order, then shortest available path, then lexical site IDs determine priority.
static func shortest(st:Dictionary,a:String,b:String)->Dictionary:
	var direct:=edge_between(st,a,b)
	var best:Dictionary={}
	if not direct.is_empty():best=path_capacity(st,[direct])
	for via:String in st.ids:
		if via==a or via==b:continue
		var first:=edge_between(st,a,via)
		var last:=edge_between(st,via,b)
		if first.is_empty() or last.is_empty():continue
		var candidate:=path_capacity(st,[first,last])
		if best.is_empty() or int(candidate.distance)<int(best.distance):best=candidate
	return best

# V3 opt-in residual Dijkstra. Positive lengths; one search for each surplus
# site, at most 16 vertices and 48 explicitly bidirectional edges. Equal distance
# paths choose lexical edge-ID sequence (slash sorts below every valid ID char).
# Capacity is the bottleneck, not a weight; it is shared across every resource
# and direction. No inferred edges, optimizer or runtime schedule.
static func shortest_all(st:Dictionary,source:String)->Dictionary:
	var best:Dictionary={source:{"ids":[],"distance":0,"units":MAX_Q,"key":""}}
	var done:Dictionary={}
	for _iteration in st.ids.size():
		var chosen:String=""
		for sid:String in st.ids:
			if done.has(sid) or not best.has(sid):continue
			if chosen.is_empty() or int(best[sid].distance)<int(best[chosen].distance) or (int(best[sid].distance)==int(best[chosen].distance) and str(best[sid].key)<str(best[chosen].key)):
				chosen=sid
		if chosen.is_empty():break
		done[chosen]=true
		var current:Dictionary=best[chosen]
		for eid:String in st.adjacency[chosen]:
			var edge:Dictionary=st.edges[eid]
			if int(edge.remaining)<=0:continue
			var other:String=edge.b if edge.a==chosen else edge.a
			if done.has(other):continue
			var distance:int=int(current.distance)+int(edge.length)
			var key:String=eid if str(current.key).is_empty() else str(current.key)+"/"+eid
			if best.has(other) and (distance>int(best[other].distance) or (distance==int(best[other].distance) and key>=str(best[other].key))):continue
			var path:Array=current.ids.duplicate()
			path.append(eid)
			best[other]={"ids":path,"distance":distance,"units":mini(int(current.units),int(edge.remaining)),"key":key}
	best.erase(source)
	return best

static func choose_transfer(st:Dictionary,good:String)->Dictionary:
	var best:={}
	for a:String in st.ids:
		var available:=surplus(st.sites[a].ledger[good])
		if available<=0:continue
		var routes:Dictionary=shortest_all(st,a) if st.scalable else {}
		for b:String in st.ids:
			if a==b:continue
			var lacking:=deficit(st.sites[b].ledger[good])
			if lacking<=0:continue
			var path:Dictionary=routes.get(b,{}) if st.scalable else shortest(st,a,b)
			if path.is_empty():continue
			var amount:=mini(available,mini(lacking,int(path.units)))
			if amount<=0:continue
			if best.is_empty() or int(path.distance)<int(best.distance):
				best={"resource":good,"from":a,"to":b,"amount":amount,"route":path.ids,"distance":path.distance}
	return best

static func apply_transfer(st:Dictionary,t:Dictionary):
	var a:Dictionary=st.sites[t.from].ledger[t.resource]
	var b:Dictionary=st.sites[t.to].ledger[t.resource]
	var amount:=int(t.amount)
	a.remaining=int(a.remaining)-amount
	a.exports=int(a.exports)+amount
	b.remaining=int(b.remaining)+amount
	b.imports=int(b.imports)+amount
	for id in t.route:
		var edge:Dictionary=st.edges[id]
		edge.used=int(edge.used)+amount
		edge.remaining=int(edge.remaining)-amount
	st.transfers.append(t.duplicate(true))

# Satisfy final demand from actual stock, then execute declared recipes in local
# list order. Recipe outputs are real additions to a later resource's stock.
static func execute_local(st:Dictionary,ck:Dictionary,good:String):
	for sid:String in st.ids:
		var line:Dictionary=st.sites[sid].ledger[good]
		var served:=mini(int(line.remaining),int(line.final_demand))
		line.final_consumed=served
		line.unmet=int(line.final_demand)-served
		line.remaining=int(line.remaining)-served
		for recipe in ck.sites[sid].recipes:
			if ck.mass:
				execute_mass_recipe(st.sites[sid],ck.resources,recipe,good)
				continue
			if recipe.input!=good:continue
			var batches:=mini(int(recipe.max_batches),floori(float(line.remaining)/float(recipe.input_units)))
			var used:=batches*int(recipe.input_units)
			var made:=batches*int(recipe.output_units)
			line.recipe_consumed=int(line.recipe_consumed)+used
			line.remaining=int(line.remaining)-used
			var output:Dictionary=st.sites[sid].ledger[recipe.output]
			output.produced=int(output.produced)+made
			output.remaining=int(output.remaining)+made
			st.sites[sid].recipes.append({"id":recipe.id,"input":good,"output":recipe.output,"target_batches":int(recipe.max_batches),"actual_batches":batches,"missing_batches":int(recipe.max_batches)-batches,"input_consumed":used,"output_produced":made})

# The DAG order guarantees every input has already reached its resource stage.
# Earlier resources may remain stranded when a later one is scarce; never invent
# a batch or consume a partial recipe. The greedy route allocation is unchanged.
static func execute_mass_recipe(site:Dictionary,resources:Array,recipe:Dictionary,good:String):
	var stage:=-1
	for key in recipe.inputs_g:stage=maxi(stage,resources.find(key))
	if resources[stage]!=good:return
	var target:int=int(recipe.max_batches)
	var batches:int=target
	var available:={}
	var deficits:={}
	for key in recipe.inputs_g:
		var stock:int=int(site.ledger[key].remaining)
		var qty:int=int(recipe.inputs_g[key])
		available[key]=stock
		deficits[key]=maxi(0,target*qty-stock)
		batches=mini(batches,floori(float(stock)/float(qty)))
	var consumed:={}
	var produced:={}
	var limiting:Array=[]
	for key in resources:
		if not recipe.inputs_g.has(key):continue
		if batches<target and floori(float(available[key])/float(recipe.inputs_g[key]))==batches:
			limiting.append(key)
		var used:int=batches*int(recipe.inputs_g[key])
		consumed[key]=used
		site.ledger[key].recipe_consumed=int(site.ledger[key].recipe_consumed)+used
		site.ledger[key].remaining=int(site.ledger[key].remaining)-used
	for key in recipe.outputs_g:
		var made:int=batches*int(recipe.outputs_g[key])
		produced[key]=made
		site.ledger[key].produced=int(site.ledger[key].produced)+made
		site.ledger[key].remaining=int(site.ledger[key].remaining)+made
	site.recipes.append({"id":recipe.id,"inputs_g":recipe.inputs_g.duplicate(true),"outputs_g":recipe.outputs_g.duplicate(true),"target_batches":target,"actual_batches":batches,"missing_batches":target-batches,"available_inputs_g":available,"input_deficit_g":deficits,"limiting_inputs":limiting,"input_consumed_g":consumed,"output_produced_g":produced})

static func snapshot(st:Dictionary,ck:Dictionary)->Dictionary:
	var rows:=[]
	var edge_rows:=[]
	var totals:={}
	var complete:=true
	var conserved:=true
	for id in st.ids:
		rows.append(st.sites[id])
		for recipe in st.sites[id].recipes:
			if int(recipe.missing_batches)>0:complete=false
	for id in st.edge_ids:edge_rows.append(st.edges[id])
	for good in ck.resources:
		var sum:={"opening":0,"produced":0,"imports":0,"exports":0,"final_demand":0,"final_consumed":0,"recipe_input_target":0,"recipe_consumed":0,"unmet":0,"remaining":0}
		for id in st.ids:
			var line:Dictionary=st.sites[id].ledger[good]
			for key in sum:sum[key]=int(sum[key])+int(line[key])
			if int(line.opening)+int(line.produced)+int(line.imports)!=int(line.exports)+int(line.final_consumed)+int(line.recipe_consumed)+int(line.remaining) or int(line.final_consumed)+int(line.unmet)!=int(line.final_demand) or int(line.remaining)<0:
				conserved=false
		if int(sum.opening)+int(sum.produced)!=int(sum.final_consumed)+int(sum.recipe_consumed)+int(sum.remaining) or int(sum.imports)!=int(sum.exports):conserved=false
		if int(sum.unmet)>0:complete=false
		totals[good]=sum
	var routes_ok:=true
	for edge in edge_rows:
		if int(edge.used)<0 or int(edge.remaining)<0 or int(edge.used)+int(edge.remaining)!=int(edge.active_capacity):routes_ok=false
	var report:Dictionary={"schema":"wf.region.result.v1","algorithm":"regional-balance-1","resource_order":ck.resources.duplicate(),"sites":rows,"routes":edge_rows,"transfers":st.transfers,"totals":totals,"complete":complete,"conserved":conserved,"route_capacity_ok":routes_ok}
	if ck.mass:
		var mass_totals:Dictionary={"opening_g":0,"remaining_g":0,"final_consumed_g":0,"recipe_consumed_g":0,"recipe_produced_g":0}
		for key in totals:
			var row:Dictionary=totals[key]
			mass_totals.opening_g=int(mass_totals.opening_g)+int(row.opening)
			mass_totals.remaining_g=int(mass_totals.remaining_g)+int(row.remaining)
			mass_totals.final_consumed_g=int(mass_totals.final_consumed_g)+int(row.final_consumed)
			mass_totals.recipe_consumed_g=int(mass_totals.recipe_consumed_g)+int(row.recipe_consumed)
			mass_totals.recipe_produced_g=int(mass_totals.recipe_produced_g)+int(row.produced)
		var mass_ok:bool=int(mass_totals.opening_g)==int(mass_totals.remaining_g)+int(mass_totals.final_consumed_g) and int(mass_totals.recipe_consumed_g)==int(mass_totals.recipe_produced_g)
		report.schema="wf.region.result.v3" if ck.scalable else "wf.region.result.v2"
		report.algorithm="regional-mass-balance-3" if ck.scalable else "regional-mass-balance-2"
		report.quantity_unit="g"
		report.period=ck.period
		report.mass_balance_g=mass_totals
		report.mass_conserved=mass_ok
		report.conserved=conserved and mass_ok
	return report

static func solve(data:Variant)->Dictionary:
	var ck:=checked(data)
	if not ck.ok:return ck
	var st:=state(ck)
	for good:String in ck.resources:
		var guard:=0
		while true:
			var t:=choose_transfer(st,good)
			if t.is_empty():break
			apply_transfer(st,t)
			guard+=1
			if guard>128:return F.issue("Region transfer search exceeded its bound.")
		execute_local(st,ck,good)
	var report:=snapshot(st,ck)
	var verified:=audit(data,report)
	if not verified.ok:return verified
	return {"ok":true,"value":report}

static func valid_transfer(st:Dictionary,t:Variant,good:String)->bool:
	var max_hops:int=st.ids.size()-1 if st.scalable else 2
	if not t is Dictionary or t.size()!=6 or not t.get("resource") is String or t.resource!=good or not t.get("from") is String or not t.get("to") is String or t.from==t.to or not st.sites.has(t.from) or not st.sites.has(t.to) or not F.valid_int(t.get("amount"),1,MAX_Q) or not F.valid_int(t.get("distance"),1,100000*max_hops) or not t.get("route") is Array or t.route.is_empty() or t.route.size()>max_hops:
		return false
	var amount:=int(t.amount)
	if amount>surplus(st.sites[t.from].ledger[good]) or amount>deficit(st.sites[t.to].ledger[good]):return false
	var cursor:String=t.from
	var seen:Dictionary={cursor:true}
	var length:=0
	for id in t.route:
		if not id is String or not st.edges.has(id):return false
		var edge:Dictionary=st.edges[id]
		if not edge.enabled or int(edge.remaining)<amount:return false
		if edge.a==cursor:cursor=edge.b
		elif edge.b==cursor:cursor=edge.a
		else:return false
		if seen.has(cursor):return false
		seen[cursor]=true
		length+=int(edge.length)
	return cursor==t.to and length==int(t.distance)

static func normalized(v:Variant)->Variant:
	if v is float and is_finite(v) and v==int(v):return int(v)
	if v is Array:
		var a:=[]
		for item in v:a.append(normalized(item))
		return a
	if v is Dictionary:
		var d:={}
		for key in v:d[key]=normalized(v[key])
		return d
	return v

# Replay only the claimed shipments. Do not trust balances or recipe outcomes.
# Reconstruct all production, exports/imports, needs, capacity use and residuals.
static func audit(data:Variant,result:Variant)->Dictionary:
	var ck:=checked(data)
	if not ck.ok:return ck
	var result_schema:String="wf.region.result.v3" if ck.scalable else ("wf.region.result.v2" if ck.mass else "wf.region.result.v1")
	if not result is Dictionary or not result.get("schema") is String or result.schema!=result_schema or not result.get("transfers") is Array or result.transfers.size()>1024:
		return F.issue("Invalid region result format.")
	var st:=state(ck)
	var i:=0
	for good:String in ck.resources:
		while i<result.transfers.size():
			var t:Variant=result.transfers[i]
			if not t is Dictionary or not t.get("resource") is String or not ck.resources.has(t.resource):return F.issue("Invalid regional transfer record.")
			if t.resource!=good:break
			if not valid_transfer(st,t,good):return F.issue("Invalid or over-capacity transfer at record %d."%i)
			if ck.scalable and normalized(t)!=normalized(choose_transfer(st,good)):
				return F.issue("V3 deterministic residual transfer differs at record %d."%i)
			apply_transfer(st,t)
			i+=1
		if not choose_transfer(st,good).is_empty():return F.issue("Feasible surplus-to-deficit transfer was omitted for "+good)
		execute_local(st,ck,good)
	if i!=result.transfers.size():return F.issue("Transfers are not in declared resource order.")
	var rebuilt:=snapshot(st,ck)
	if not rebuilt.conserved or not rebuilt.route_capacity_ok:return F.issue("Regional conservation check failed.")
	if normalized(rebuilt)!=normalized(result):return F.issue("Result differs from replayed stocks, capacity, recipes or demand.")
	return {"ok":true,"complete":rebuilt.complete,"transfers":i,"conserved":true,"route_capacity_ok":true}

static func write_result(path:String,result:Dictionary)->Dictionary:
	if path.get_extension().to_lower()!="json":return F.issue("Expected a .json output file.")
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:return F.issue("Cannot write region output.")
	file.store_string(JSON.stringify(result,"\t",true)+"\n")
	file.flush()
	return {"ok":true} if file.get_error()==OK else F.issue("Write failed.")

static func readable(result:Dictionary)->String:
	var lines:=PackedStringArray(["REGIONAL BALANCE | "+("complete" if result.complete else "unmet targets remain"),"Resource order: "+", ".join(result.resource_order)])
	var mass:bool=result.schema in ["wf.region.result.v2","wf.region.result.v3"]
	if mass:lines.append("All resource quantities and capacities in grams; period: "+str(result.period))
	for site in result.sites:
		lines.append(str(site.name))
		for good in result.resource_order:
			var l:Dictionary=site.ledger[good]
			if int(l.opening)+int(l.produced)+int(l.imports)+int(l.final_demand)+int(l.recipe_input_target)==0:continue
			lines.append("  %s: open %d, made %d, import %d, export %d, final %d/%d, recipe %d/%d, left %d, unmet %d"%[good,l.opening,l.produced,l.imports,l.exports,l.final_consumed,l.final_demand,l.recipe_consumed,l.recipe_input_target,l.remaining,l.unmet])
		for recipe in site.recipes:
			if mass:
				lines.append("  %s: %d/%d batches; debit %s g; credit %s g; limiting %s"%[recipe.id,recipe.actual_batches,recipe.target_batches,JSON.stringify(recipe.input_consumed_g),JSON.stringify(recipe.output_produced_g),JSON.stringify(recipe.limiting_inputs)])
			else:
				lines.append("  %s: %d/%d batches, %d %s → %d %s"%[recipe.id,recipe.actual_batches,recipe.target_batches,recipe.input_consumed,recipe.input,recipe.output_produced,recipe.output])
	lines.append("Routes (shared across goods and directions):")
	for e in result.routes:lines.append("  %s %s—%s: used %d/%d, remaining %d%s"%[e.id,e.a,e.b,e.used,e.active_capacity,e.remaining," (disabled)" if not e.enabled else ""])
	if mass:lines.append("Mass balance (g): "+JSON.stringify(result.mass_balance_g)+" | conserved="+str(result.mass_conserved))
	lines.append("Conserved=%s | capacity=%s | %d transfers"%[str(result.conserved),str(result.route_capacity_ok),result.transfers.size()])
	return "\n".join(lines)
