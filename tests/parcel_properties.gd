extends SceneTree
## Bounded independent-data experiment for wf.blockout parcel proposals.
## Production generation/analysis are system under test, not the oracle.
const Factory = preload("res://core/forge.gd")
const Parcels = preload("res://core/parcel_preview.gd")
const KEYS = [0, 3, 7, 11, 15, 19, 23, 31]
const DIR = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const PROPOSED = "GEOMETRY_PROPOSAL"
const NO_ROUTE = "HOLD_ROAD_NETWORK_UNAVAILABLE"
const HELD = [NO_ROUTE, "HOLD_UNSUPPORTED_FOOTPRINT", "HOLD_NO_GEOMETRIC_EXTENSION", "HOLD_COMPETING_PROPOSALS"]

var checks: int = 0
var failures: int = 0
var generated_count: int = 0
var generation_us: int = 0
var analyze_us: int = 0
var oracle_us: int = 0
var modules: int = 0
var proposals: int = 0

func fail(code: String, id: String, expected: Variant, actual: Variant) -> Dictionary:
	return {"ok": false, "code": code, "id": id, "expected": expected, "actual": actual}

func report(case_id: String, result: Dictionary, expected_code: String = ""):
	checks += 1
	var passed: bool = result.get("ok", false) if expected_code.is_empty() else not result.get("ok", false) and result.get("code", "") == expected_code
	if passed:
		print("CASE ", case_id, " PASS ", JSON.stringify(result))
	else:
		failures += 1
		printerr("FAIL ", case_id, " expected rejection=", expected_code, " result=", JSON.stringify(result))

func v2(q: Array) -> Vector2i:
	return Vector2i(int(q[0]), int(q[1]))

func rotate(q: Vector2i, turns: int) -> Vector2i:
	for _i in range(turns):
		q = Vector2i(-q.y, q.x)
	return q

func collect(points: Array) -> Dictionary:
	var found: Dictionary = {}
	for p: Array in points:
		found[v2(p)] = true
	return found

func union_sets(a: Dictionary, b: Dictionary) -> Dictionary:
	var result: Dictionary = a.duplicate()
	for p: Vector2i in b:
		result[p] = true
	return result

func same_set(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for p: Vector2i in a:
		if not b.has(p):
			return false
	return true

func flood(cells: Dictionary, start: Array) -> Dictionary:
	var queue: Array = start.duplicate()
	var seen: Dictionary = {}
	for p: Vector2i in queue:
		seen[p] = true
	var i: int = 0
	while i < queue.size():
		var p: Vector2i = queue[i]
		i += 1
		for d: Vector2i in DIR:
			var next: Vector2i = p + d
			if cells.has(next) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return seen

func in_grid(p: Vector2i, w: int, h: int) -> bool:
	return p.x >= 0 and p.x < w and p.y >= 0 and p.y < h

func audit(plan: Dictionary, proof: Dictionary) -> Dictionary:
	# No production geometry calls, flags, connected(), spin() or world_cells() here.
	var w: int = int(plan.width)
	var h: int = int(plan.height)
	var roads: Dictionary = collect(plan.roads)
	var reserve: Dictionary = collect(plan.get("reserved", []))
	var blocked: Dictionary = union_sets(roads, reserve)
	if blocked.size() != plan.roads.size() + plan.get("reserved", []).size():
		return fail("SOURCE_MASK_PARTITION", "plan", "unique disjoint roads/reserve", blocked.size())
	var starts: Array = []
	for cell: Vector2i in blocked:
		if not in_grid(cell, w, h):
			return fail("SOURCE_BOUNDS", "mask", [w, h], cell)
		if roads.has(cell) and (cell.x == 0 or cell.x == w - 1 or cell.y == 0 or cell.y == h - 1):
			starts.append(cell)
	var reached: Dictionary = flood(roads, starts)
	var kits: Dictionary = {}
	for k: Dictionary in plan.catalog.kits:
		kits[k.id] = k
	var existing: Dictionary = {}
	var occupied: Dictionary = {}
	for b: Dictionary in plan.buildings:
		var id: String = b.id
		var kit: Dictionary = kits[b.kit]
		var anchor: Vector2i = v2(b.door)
		var port: Vector2i = Vector2i(int(kit.port[0]), int(kit.port[1]))
		var face: Vector2i = rotate(DIR["NESW".find(kit.port[2])], int(b.turns))
		var footprint: Dictionary = {}
		for local: Array in kit.cells:
			var cell: Vector2i = anchor + rotate(v2(local) - port, int(b.turns))
			if not in_grid(cell, w, h) or blocked.has(cell) or occupied.has(cell):
				return fail("SOURCE_FOOTPRINT_PARTITION", id, "unoccupied in-grid cell", cell)
			occupied[cell] = true
			footprint[cell] = true
		var front: Vector2i = anchor + face
		if not roads.has(front) or existing.has(id):
			return fail("SOURCE_FRONTAGE", id, "unique module adjoining a road", front)
		existing[id] = {"footprint": footprint, "anchor": anchor, "kit": b.kit, "face": face, "front": front}
	var ids: Dictionary = {}
	var claimed: Dictionary = {}
	var statuses: Dictionary = {}
	var n_proposed: int = 0
	var n_routed: int = 0
	for row: Dictionary in proof.rows:
		var id: String = row.id
		if not existing.has(id) or ids.has(id):
			return fail("ROW_ID", id, "unique known ID", row.id)
		ids[id] = true
		var actual: Dictionary = existing[id]
		var footprint: Dictionary = actual.footprint
		var reported_footprint: Dictionary = collect(row.footprint_cells)
		if not same_set(footprint, reported_footprint) or int(row.footprint_cells_n) != footprint.size() or row.footprint_cells.size() != footprint.size():
			return fail("FOOTPRINT", id, footprint.keys(), row.footprint_cells)
		if row.kit != actual.kit or v2(row.door) != actual.anchor or v2(row.facing) != actual.face:
			return fail("DOOR_IDENTITY", id, [actual.kit, actual.anchor, actual.face], [row.kit, row.door, row.facing])
		var front: Vector2i = actual.front
		var routed: bool = roads.has(front) and reached.has(front) and reached.size() == roads.size()
		if v2(row.front_road_cell) != front or row.door_adjacent_to_road != roads.has(front) or row.door_has_grid_boundary_route != routed:
			return fail("FRONTAGE", id, [front, roads.has(front), routed], [row.front_road_cell, row.door_adjacent_to_road, row.door_has_grid_boundary_route])
		if row.door_has_physical_route_proof != false:
			return fail("PHYSICAL_AUTHORITY", id, false, row.door_has_physical_route_proof)
		if routed:
			n_routed += 1
		var status: String = row.status
		statuses[status] = int(statuses.get(status, 0)) + 1
		var extra: Dictionary = collect(row.additional_cells)
		var envelope: Dictionary = collect(row.proposed_envelope_cells)
		if status != PROPOSED:
			if not HELD.has(status) or (status == NO_ROUTE) == routed:
				return fail("HOLD_REASON", id, "known HOLD consistent with boundary availability", [status, routed])
			if not extra.is_empty() or not envelope.is_empty() or int(row.additional_cells_n) != 0:
				return fail("HOLD_GEOMETRY", id, 0, [row.additional_cells, row.proposed_envelope_cells])
			continue
		if not routed or extra.is_empty() or int(row.additional_cells_n) != extra.size() or row.additional_cells.size() != extra.size():
			return fail("PROPOSAL_SCOPE", id, "routed, positive unique extension", [routed, row.additional_cells])
		for p: Vector2i in extra:
			if not in_grid(p, w, h) or blocked.has(p) or occupied.has(p) or claimed.has(p):
				return fail("EXTRA_PARTITION", id, "unclaimed in-grid open cell", p)
			claimed[p] = true
		var required: Dictionary = union_sets(footprint, extra)
		if not same_set(required, envelope) or row.proposed_envelope_cells.size() != required.size():
			return fail("ENVELOPE", id, required.keys(), row.proposed_envelope_cells)
		if flood(envelope, [envelope.keys()[0]]).size() != envelope.size():
			return fail("ENVELOPE_CONNECTED", id, "one connected envelope", envelope.keys())
		n_proposed += 1
	if ids.size() != existing.size():
		return fail("MISSING_ROW", "plan", existing.keys(), ids.keys())
	var source_open: int = w * h - blocked.size() - occupied.size()
	var final_open: int = source_open - claimed.size()
	if final_open < 0:
		return fail("AREA", "plan", "nonnegative remainder", final_open)
	var expect_metrics: Dictionary = {
		"reviewed_modules": existing.size(), "source_footprint_cells": occupied.size(),
		"valid_adjacent_doors": existing.size(), "doors_with_boundary_route": n_routed,
		"road_cells": roads.size(), "road_cells_reached_from_boundary": reached.size(),
		"reserve_cells": reserve.size(), "source_open_cells": source_open,
		"proposal_count": n_proposed, "hold_count": existing.size() - n_proposed, "statuses": statuses,
		"proposed_extra_cells": claimed.size(), "remaining_open_cells": final_open,
		"intersections_with_road_cells": 0, "intersections_with_reserved_cells": 0,
		"intersections_with_source_footprint_cells": 0, "pairwise_proposal_conflict_cells": 0,
		"valid_boundary_route_for_all_proposals": true if n_proposed > 0 else null,
		"physical_access_verified": false, "separate_water_mask": "NOT_EXPOSED_BY_SOURCE"
	}
	for key: String in expect_metrics:
		if not proof.metrics.has(key):
			return fail("AREA_OR_METRIC", key, expect_metrics[key], "missing")
		if key == "statuses":
			# Fixture JSON numeric representation may be float; preserve exact counts, not spelling.
			var counts: Dictionary = proof.metrics[key]
			if counts.size() != statuses.size():
				return fail("AREA_OR_METRIC", key, statuses, counts)
			for status_key: String in statuses:
				var n: Variant = counts.get(status_key)
				if not (n is int or n is float) or n != statuses[status_key]:
					return fail("AREA_OR_METRIC", key + "/" + status_key, statuses[status_key], n)
		else:
			var expected_value: Variant = expect_metrics[key]
			var actual_value: Variant = proof.metrics[key]
			if expected_value is int and not (actual_value is int or actual_value is float):
				return fail("AREA_OR_METRIC_TYPE", key, expected_value, actual_value)
			if expected_value is bool and not actual_value is bool:
				return fail("AREA_OR_METRIC_TYPE", key, expected_value, actual_value)
			if actual_value != expected_value:
				return fail("AREA_OR_METRIC", key, expected_value, actual_value)
	return {"ok": true, "modules": ids.size(), "proposals": n_proposed, "extra_cells": claimed.size(), "remaining_open_cells": final_open, "routed": n_routed}

func run_case(catalog: Dictionary, key: int):
	var label: String = "seed_%d" % key
	var started: int = Time.get_ticks_usec()
	var generated: Dictionary = Factory.generate(catalog, key, 16 + key % 8, 12 + key % 7, 48)
	generation_us += Time.get_ticks_usec() - started
	generated_count += 1
	# Factory.generate validates internally. If it declines, do not substitute a case.
	if not generated.ok:
		report(label, fail("GENERATOR_REFUSED", "plan", "valid generated plan", generated.get("error")))
		return
	var plan: Dictionary = generated.value
	var before: String = JSON.stringify(plan, "", true, true)
	started = Time.get_ticks_usec()
	var analyzed: Dictionary = Parcels.analyze(plan)
	analyze_us += Time.get_ticks_usec() - started
	if not analyzed.ok:
		report(label, fail("ANALYZER_REFUSED", "plan", "valid analysis", analyzed.get("error")))
		return
	if JSON.stringify(plan, "", true, true) != before or analyzed.value.source_pin != before.sha256_text():
		report(label, fail("SOURCE_PIN", "plan", [before.sha256_text(), before.sha256_text()], [JSON.stringify(plan, "", true, true).sha256_text(), analyzed.value.source_pin]))
		return
	started = Time.get_ticks_usec()
	var verdict: Dictionary = audit(plan, analyzed.value)
	oracle_us += Time.get_ticks_usec() - started
	if verdict.ok:
		modules += int(verdict.modules)
		proposals += int(verdict.proposals)
	report(label, verdict)

func _initialize():
	# Only the fixed data sources from the sealed fixture set; no writes, no UI.
	var start: int = Time.get_ticks_usec()
	var cat: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://examples/catalog.json"))
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://examples/market.plan.json"))
	var proof: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/parcel_expected.json"))
	if not cat is Dictionary or not source is Dictionary or not proof is Dictionary:
		printerr("FAIL input fixture unreadable")
		quit(2)
		return
	for key: int in KEYS:
		run_case(cat, key)
	# The two negatives mutate the frozen proof in memory only. Not an extra generation.
	report("oracle_fixture_market", audit(source, proof))
	var wrong_front: Dictionary = proof.duplicate(true)
	wrong_front.rows[0].front_road_cell = [0, 0]
	report("negative_false_frontage", audit(source, wrong_front), "FRONTAGE")
	var lost_footprint: Dictionary = proof.duplicate(true)
	lost_footprint.rows[0].proposed_envelope_cells = lost_footprint.rows[0].additional_cells.duplicate(true)
	report("negative_envelope_without_footprint", audit(source, lost_footprint), "ENVELOPE")
	var elapsed: int = Time.get_ticks_usec() - start
	print("PARCEL_TIMING ", JSON.stringify({
		"fixed_cases": generated_count, "generation_us": generation_us,
		"analysis_us": analyze_us, "oracle_us": oracle_us, "entire_process_body_us": elapsed,
		"modules": modules, "proposals": proposals, "physics_claim": false
	}))
	print("PARCEL_PROPERTIES %d/%d; failures=%d" % [checks - failures, checks, failures])
	quit(0 if failures == 0 and checks == 11 and generated_count == 8 else 2)
