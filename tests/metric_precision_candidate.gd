extends SceneTree
## Portable exact replay proof. The decoder's stability is observed on this platform.
## Requires actual fresh reports written by the CLI in WORLD_FORGE_METRIC_QA_DIR.
const M=preload("res://core/metric.gd")
const R=preload("res://core/region.gd")
var failures:=0
var checks:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+label)

# Positive finite coordinate/measure, next adjacent IEEE-754 binary64.
func next_positive(x:float)->float:
	var packed:=PackedByteArray()
	packed.resize(8)
	packed.encode_double(0,x)
	packed.encode_u64(0,packed.decode_u64(0)+1)
	return packed.decode_double(0)

func refuses_file(src:Dictionary,altered:Dictionary)->bool:
	var bytes:=M.report_text(altered).to_utf8_buffer()
	var parsed:Variant=JSON.parse_string(bytes.get_string_from_utf8())
	return parsed is Dictionary and not M.audit_source(src,parsed,bytes).ok

# Scan whole JSON numeric tokens, not substrings. Ignore quoted strings
# (including escapes); require explicit structural/whitespace boundaries.
# Unique token ensures the changed source coordinate is unambiguous.
func numeric_token_offsets(text:String,needle:String)->Array[int]:
	var offsets:Array[int]=[]
	var i:=0
	var in_string:=false
	var escaped:=false
	while i<text.length():
		var c:=text.unicode_at(i)
		if in_string:
			if escaped:escaped=false
			elif c==92:escaped=true
			elif c==34:in_string=false
			i+=1
		elif c==34:
			in_string=true;i+=1
		elif c==45 or (c>=48 and c<=57):
			var start:=i
			i+=1
			while i<text.length():
				var n:=text.unicode_at(i)
				if not ((n>=48 and n<=57) or n in [43,45,46,69,101]):break
				i+=1
			var left_ok:bool=start==0 or text.unicode_at(start-1) in [9,10,13,32,44,58,91]
			var right_ok:bool=i==text.length() or text.unicode_at(i) in [9,10,13,32,44,93,125]
			if left_ok and right_ok and text.substr(start,i-start)==needle:offsets.append(start)
		else:i+=1
	return offsets

func check_one_ulp(src:Dictionary,report:Dictionary,expected_bytes:PackedByteArray,parsed:Dictionary,label:String):
	var text:=expected_bytes.get_string_from_utf8()
	var changed:Dictionary=report.duplicate(true)
	var ring:Array=changed.reserve_geometry_parsed[0].geometry_xz.coordinates[0]
	var changed_token:=false
	for i in range(1,ring.size()-1):
		# Only mutate the synthetic vertex z ordinate, at exactly one ULP.
		var raw:float=float(ring[i][1])
		var neighbor:=next_positive(raw)
		var needle:=JSON.stringify(raw,"",true,true)
		var replacement:=JSON.stringify(neighbor,"",true,true)
		if neighbor<=raw or replacement==needle:continue
		var offsets:=numeric_token_offsets(text,needle)
		if offsets.size()!=1:continue
		var at:int=offsets[0]
		# On a stable decoder, require a token whose decoded value is
		# genuinely different. Never mistake a harmless alternate spelling
		# for a semantic mutation; fail if no adjacent token can be exercised.
		var mutated_text:=text.substr(0,at)+replacement+text.substr(at+needle.length())
		var mutated:=mutated_text.to_utf8_buffer()
		var decoded:Variant=JSON.parse_string(mutated_text)
		if not decoded is Dictionary or R.normalized(decoded)==R.normalized(parsed):continue
		ring[i][1]=neighbor
		expect(not M.audit_source(src,changed).ok,"one ULP in-memory tamper refused "+label)
		# Change one persisted numeric token, leave all other exact bytes,
		# including source hash/base64 and whitespace, untouched.
		expect(mutated!=expected_bytes and decoded is Dictionary and R.normalized(decoded)!=R.normalized(parsed),"one ULP distinct serialized representation "+label)
		if decoded is Dictionary:
			expect(not M.audit_source(src,decoded,mutated).ok,"persisted one-ULP token tamper refused "+label)
		expect(not M.audit_source(src,parsed,mutated).ok,"one ULP bytes cannot borrow previously parsed proof "+label)
		print("ULP_TAMPER "+JSON.stringify({"fixture":label,"original_token":needle,"mutated_token":replacement,"token_offset_chars":at,"reserve_ring_index":i,"original_report_sha256":M.digest(expected_bytes),"mutated_report_sha256":M.digest(mutated),"distinct_parsed":R.normalized(decoded)!=R.normalized(parsed)}))
		changed_token=true
		break
	expect(changed_token,"one ULP persisted test was actually exercised "+label)

func test(path:String,synthetic:bool):
	var src:=M.read_source(path)
	expect(src.ok,"source loaded "+path)
	if not src.ok:return
	var initial:PackedByteArray=src.raw_bytes.duplicate()
	var analyzed:=M.analyze_source(src)
	expect(analyzed.ok,"analysis accepted "+path)
	if not analyzed.ok:return
	var report:Dictionary=analyzed.value
	var bytes:=M.report_text(report).to_utf8_buffer()
	var decoded:Variant=JSON.parse_string(bytes.get_string_from_utf8())
	expect(decoded is Dictionary,"canonical output is dictionary "+path)
	if not decoded is Dictionary:return
	var parsed:Dictionary=decoded
	var unstable:bool=R.normalized(report)!=R.normalized(parsed)
	if synthetic:
		var output_dir:=OS.get_environment("WORLD_FORGE_METRIC_QA_DIR")
		var report_file:=output_dir.path_join("v3.json" if src.data.schema=="wf.metric_site.v3" else "v4.json")
		expect(not output_dir.is_empty() and FileAccess.file_exists(report_file),"actual CLI report is required "+path)
		var file_proof:=M.read_metric_report(report_file,src)
		expect(file_proof.ok and file_proof.get("raw_bytes",PackedByteArray())==bytes,"actual CLI bytes match regenerated canonical report "+path)
		expect(file_proof.ok and R.normalized(file_proof.value)==R.normalized(parsed),"actual CLI decoded report exact "+path)
		expect(file_proof.ok and M.audit_source(src,file_proof.value,file_proof.get("raw_bytes",PackedByteArray())).ok,"actual CLI bytes pass exact replay "+path)
		expect(report.status=="HOLD" and report.errors==0,"neutral fixture remains design HOLD "+path)
		print("METRIC_DECODER_BRANCH "+("non_idempotent_exact_bytes" if unstable else "stable_exact_semantics")+" "+path)
	expect(M.audit_source(src,report).ok,"strict in-memory audit succeeds "+path)
	var replay:=M.audit_source(src,parsed,bytes)
	expect(replay.ok and replay.get("canonical_file_replay",false)==unstable,"file replay correct, strict branch evidence "+path)
	expect(report.status==replay.get("status") and report.errors==replay.get("errors") and report.holds==replay.get("holds"),"status/counts unchanged "+path)
	expect(src.raw_bytes==initial and Marshalls.base64_to_raw(parsed.source_document_base64)==initial and parsed.source_sha256==M.digest(initial),"original source byte evidence exact "+path)
	expect(not report.physical_or_service_authority and not report.source_modified,"no physical/rights/source promotion "+path)
	if unstable:
		expect(not M.audit_source(src,parsed).ok,"unstable parsed object alone cannot pass memory audit "+path)
		var padded:=bytes.duplicate()
		padded.append(10)
		expect(not M.audit_source(src,parsed,padded).ok,"unstable case requires exact canonical bytes, no reformat "+path)
		# Crucial: even the exact in-memory body is not accepted as a file
		# if supplied file proof differs from the genuine writer output.
		var reformatted:=JSON.stringify(report,"",true,true).to_utf8_buffer()
		var alternative:Variant=JSON.parse_string(reformatted.get_string_from_utf8())
		expect(reformatted!=bytes and not M.audit_source(src,alternative,reformatted).ok,"unstable reformat refused irrespective of semantic parse "+path)
	else:
		var padded:=bytes.duplicate();padded.append(10)
		expect(M.audit_source(src,parsed,padded).ok,"stable exact semantic compatibility "+path)
	var fake:Dictionary=parsed.duplicate(true)
	fake.source_sha256="0".repeat(64)
	expect(refuses_file(src,fake),"hash tamper refused "+path)
	fake=parsed.duplicate(true);fake.source_document_base64=("A" if str(fake.source_document_base64)[0]!="A" else "B")+str(fake.source_document_base64).substr(1)
	expect(refuses_file(src,fake),"base64 tamper refused "+path)
	fake=parsed.duplicate(true);fake.source_document_bytes+=1
	expect(refuses_file(src,fake),"source byte count tamper refused "+path)
	fake=parsed.duplicate(true);fake.roles[0].existing_declared+=1
	expect(refuses_file(src,fake),"role count tamper refused "+path)
	expect(not M.audit_source(src,fake,bytes).ok,"raw bytes cannot be paired with changed parsed object "+path)
	fake=parsed.duplicate(true);fake.buildings[0].id="forged_actor"
	expect(refuses_file(src,fake),"building ID tamper refused "+path)
	fake=parsed.duplicate(true);fake.buildings[0].physical_access_verified=true
	expect(refuses_file(src,fake),"forged physical verification refused "+path)
	fake=parsed.duplicate(true);fake.physical_or_service_authority=true
	expect(refuses_file(src,fake),"forged authority refused "+path)
	fake=parsed.duplicate(true);fake.reserve_geometry_parsed[0].geometry_xz.coordinates[0][0][1]+=0.001
	expect(refuses_file(src,fake),"1mm source geometry tamper refused "+path)
	if src.data.schema=="wf.metric_site.v4":
		fake=parsed.duplicate(true);fake.roads[0].source_id="Forged original road"
		expect(refuses_file(src,fake),"original road ID tamper refused "+path)
		fake=parsed.duplicate(true);fake.roads[0].segment_lineage[0].last_vertex_index+=1
		expect(refuses_file(src,fake),"lineage tamper refused "+path)
		fake=parsed.duplicate(true);fake.junctions[0].graph_edge=not fake.junctions[0].graph_edge
		expect(refuses_file(src,fake),"junction promotion/removal refused "+path)
		fake=parsed.duplicate(true);fake.source_routes[0].graph_contribution=true
		expect(refuses_file(src,fake),"source route promotion refused "+path)
	if synthetic:check_one_ulp(src,report,bytes,parsed,path)
	expect(M.report_text(M.analyze_source(src).value).to_utf8_buffer()==bytes and src.raw_bytes==initial,"writer deterministic and source unchanged "+path)
	print("CANDIDATE "+JSON.stringify({"path":path,"raw_source_sha256":src.sha256,"report_sha256":M.digest(bytes),"status":report.status,"errors":report.errors,"holds":report.holds,"decoder_diff":unstable,"canonical_file_replay":replay.get("canonical_file_replay",false)}))

func _initialize():
	var scanner_sample:='{"comment":'+JSON.stringify('12.345 and escaped " 12.3')+',"prefix":12.345,"token":12.3,"negative":-12.3}'
	var scanner_hits:=numeric_token_offsets(scanner_sample,"12.3")
	expect(scanner_hits.size()==1 and scanner_sample.substr(scanner_hits[0],4)=="12.3","whole token scanner excludes prefix, string, escaped quote and negative")
	test("res://examples/metric.precision_neutral_v3.json",true)
	test("res://examples/metric.precision_neutral_v4.json",true)
	test("res://examples/metric.complex_reserves.json",false)
	# Existing v4 fixture has no reserve; avoid reserve-dependent test helper:
	# existing full tests/run.gd and GUI cover it separately.
	print("NEUTRAL_CANDIDATE_EXACT_REPLAY checks=%d failures=%d"%[checks,failures])
	quit(0 if failures==0 else 2)
