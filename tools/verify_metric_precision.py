"""Independent exact-token proof for neutral metric replay fixtures.

The CLI writes the reports on the platform under test. The GDScript regression
must mutate one entire numeric token and refuse the altered persisted report.
Python independently reconstructs the bytes and verifies exactly one adjacent
binary64 value and exactly one intended geometry field. No fixed OS hash.
"""
import argparse,base64,hashlib,json,math,re,struct
from pathlib import Path
def need(ok,msg):
    if not ok:raise RuntimeError(msg)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return json.loads(p.read_bytes())
# Independent lexical tokenizer: a quoted string token is consumed whole,
# so digits inside strings or substrings of longer numeric tokens never match.
JSON_TOKEN=re.compile(r'"(?:[^"\\]|\\.)*"|(?P<number>-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)')
def numeric_token_matches(text):
    return [m for m in JSON_TOKEN.finditer(text) if m.group('number') is not None]
def value_differences(a,b,path=()):
    if isinstance(a,dict) and isinstance(b,dict) and a.keys()==b.keys():
        return [d for k in a for d in value_differences(a[k],b[k],path+(k,))]
    if isinstance(a,list) and isinstance(b,list) and len(a)==len(b):
        return [d for i,(x,y) in enumerate(zip(a,b)) for d in value_differences(x,y,path+(i,))]
    return [] if a==b else [(path,a,b)]
def independent_ulp_receipts(stdout,actual_reports):
    rows=[json.loads(l[len('ULP_TAMPER '):]) for l in stdout.splitlines() if l.startswith('ULP_TAMPER ')]
    need(len(rows)==2,'expected two actual ULP mutation receipts')
    proofs=[]
    for row in rows:
        v=re.fullmatch(r'res://examples/metric\.precision_neutral_v([34])\.json',row['fixture'])
        need(v is not None and row.get('distinct_parsed') is True,'unexpected ULP fixture or decoded value did not change')
        version=int(v.group(1));raw=actual_reports[version].read_bytes()
        text=raw.decode('utf-8')
        need(hashlib.sha256(raw).hexdigest()==row['original_report_sha256'],'actual canonical GDScript test body is not actual CLI file')
        old=row['original_token'];new=row['mutated_token'];at=row['token_offset_chars']
        hits=[m for m in numeric_token_matches(text) if m.group('number')==old]
        need(len(hits)==1 and hits[0].start()==at and hits[0].end()==at+len(old),'actual original full numeric token not unique or offset differs')
        changed_text=text[:at]+new+text[at+len(old):];changed_raw=changed_text.encode('utf-8')
        need(hashlib.sha256(changed_raw).hexdigest()==row['mutated_report_sha256'] and changed_raw!=raw,'independently reconstructed actual mutated bytes differ from GDScript proof')
        changed_hits=[m for m in numeric_token_matches(changed_text) if m.start()==at and m.end()==at+len(new)]
        need(len(changed_hits)==1 and changed_hits[0].group('number')==new,'actual replacement not one entire JSON numeric token')
        old_decoded=json.loads(old);new_decoded=json.loads(new)
        need(isinstance(old_decoded,float) and isinstance(new_decoded,float) and 0<old_decoded<new_decoded and math.nextafter(old_decoded,math.inf)==new_decoded,'independent Python decoder does not see exactly next binary64')
        old_bits=struct.unpack('>Q',struct.pack('>d',old_decoded))[0];new_bits=struct.unpack('>Q',struct.pack('>d',new_decoded))[0]
        need(new_bits-old_bits==1,'not exact one-ULP bit delta')
        diffs=value_differences(json.loads(raw),json.loads(changed_raw))
        expected_path=('reserve_geometry_parsed',0,'geometry_xz','coordinates',0,row['reserve_ring_index'],1)
        need(len(diffs)==1 and diffs[0]==(expected_path,old_decoded,new_decoded),'actual changed persisted value is not exactly one intended reserve coordinate')
        proofs.append({'version':version,'path':list(expected_path),'offset_chars':at,'original_token':old,'mutated_token':new,'original_bits_hex':f'{old_bits:016x}','mutated_bits_hex':f'{new_bits:016x}','bit_delta':1,'original_report_sha256':row['original_report_sha256'],'mutated_report_sha256':row['mutated_report_sha256'],'independent_python_parser_exact':True,'godot_distinct_parsed':row['distinct_parsed']})
    need({p['version'] for p in proofs}=={3,4},'missing distinct versions')
    return proofs
def verify_report(p,source):
    d=read(p);raw=source.read_bytes()
    need(d['source_sha256']==sha(source) and d['source_document_bytes']==len(raw) and base64.b64decode(d['source_document_base64'],validate=True)==raw,'source evidence false')
    need(d['status']=='HOLD' and d['errors']==0 and not d['physical_or_service_authority'] and not d['source_modified'],'unexpected fixture domain disposition')
    return d

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--log",required=True,type=Path)
    parser.add_argument("--reports",required=True,type=Path)
    args=parser.parse_args()
    root=Path(__file__).resolve().parents[1]
    text=args.log.read_text(encoding="utf8")
    need(re.search(r"^NEUTRAL_CANDIDATE_EXACT_REPLAY checks=[1-9][0-9]* failures=0$",text,re.M),"GDScript proof did not pass")
    reports={v:args.reports/f"v{v}.json" for v in (3,4)}
    source_pins={3:"3bcd1cbecba8261e7028739c79b46cf34ee89465564a172f5c6895e4a74eb0db",
                 4:"1284ec891c0d7e64970b2cd11d3449419e7eb1269bf7270aea174fdd57fb634f"}
    summaries=[json.loads(x[10:]) for x in text.splitlines() if x.startswith("CANDIDATE ")]
    need(len(summaries)==3,"expected two neutral cases and prior stable fixture")
    for v,p in reports.items():
        source=root/f"examples/metric.precision_neutral_v{v}.json"
        need(sha(source)==source_pins[v],"synthetic input fixture differs")
        verify_report(p,source)
        rel=f"res://examples/metric.precision_neutral_v{v}.json"
        match=[x for x in summaries if x["path"]==rel]
        need(len(match)==1 and match[0]["report_sha256"]==sha(p) and match[0]["raw_source_sha256"]==source_pins[v],"actual CLI report/source hashes differ from GDScript")
        row=match[0]
        need(type(row["decoder_diff"]) is bool and row["canonical_file_replay"]==row["decoder_diff"],"incorrect decoder branch")
        branch="non_idempotent_exact_bytes" if row["decoder_diff"] else "stable_exact_semantics"
        need(f"METRIC_DECODER_BRANCH {branch} {rel}" in text.splitlines(),"decoder branch evidence missing")
    proofs=independent_ulp_receipts(text,reports)
    print(json.dumps({"status":"PASS","fixture_count":2,"one_ulp_bit_deltas":[p["bit_delta"] for p in proofs],"proofs":proofs},sort_keys=True))
if __name__=="__main__":main()
