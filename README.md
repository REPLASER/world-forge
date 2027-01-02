# World Forge — plan connected game worlds

World Forge is a free, open-source workbench for game developers.
Create the landscape, find settlement sites, plan supply routes and turn a settlement's needs into a building layout.
The same inputs reproduce the same design; missing resources and impossible layouts stay visible instead of being invented.

**MIT · English / Russian · local-first, no account required** | [Русская версия](README.ru.md)

- [Download the verified Windows portable preview (0.37)](https://github.com/REPLASER/world-forge/releases/download/v0.37.0-preview/WorldForge-0.37.0-dev-Windows-x86_64.zip) — no separate Godot editor, unsigned.
- **This editable source preview: 0.42** (Godot 4.8, source only). [Verified public source baseline 0.39](https://github.com/REPLASER/world-forge/tree/a0e06c8cb3a0fe6d1d54bf23abc4529dd7b97031). No newer packaged download is claimed.
- [Historical 0.38 source: textual accepted result](https://github.com/REPLASER/world-forge/releases/download/v0.38.0-preview/handoff_open_ru.png) · [Earlier review & export](https://github.com/REPLASER/world-forge/releases/download/v0.38.0-preview/handoff_review_en.png)
- [Historical actual 0.37 source screenshots: map zoom (RU)](https://github.com/REPLASER/world-forge/releases/download/v0.37.0-preview/atlas_zoom_ru.png) · [Complete world example (EN)](https://github.com/REPLASER/world-forge/releases/download/v0.37.0-preview/guide_demo_popup_en.png)
- [Historical actual 0.36 screenshot: Readable atlas, Organic continent (RU)](https://github.com/REPLASER/world-forge/releases/download/v0.36.0-preview/organic_atlas_ru.png) · [Road review and scale (EN)](https://github.com/REPLASER/world-forge/releases/download/v0.36.0-preview/classic_continent_roads_en.png)
- [Download the Frontier Colony tutorial (WorldForge-Frontier-Colony-Demo-0.35-verified.zip)](https://github.com/REPLASER/world-forge/releases/download/v0.36.0-preview/WorldForge-Frontier-Colony-Demo-0.35-verified.zip) — separate MIT walkthrough replayed with 0.35 source: 3 sites, 2 routes, 20 planned buildings; compare open and restricted supply.
- [Actual screenshot: guided Studio start, 0.35 source (RU)](https://github.com/REPLASER/world-forge/releases/download/v0.35.0-preview/guide_empty_ru.png) · [Organic continent after generation, 0.35 source (EN)](https://github.com/REPLASER/world-forge/releases/download/v0.35.0-preview/guide_organic_continent_en.png)
- [Historical actual screenshot: settlement and parcel preview, 0.33 source](https://github.com/REPLASER/world-forge/releases/download/v0.33.0-preview/parcel_on_ru_1140.png) — green areas are proposed extensions, hatching is reserved land, H means no proposal.

It is a **design-time tool**, not a game engine, finished 3D level or resident simulation.

## What can I make?

| What you need | What World Forge produces |
|---|---|
| A continent or islands | Repeatable terrain, schematic biomes and drainage, terrain-aware site and route candidates |
| A region with supply and demand | Author-defined resources, recipes and route limits; calculated flows and unmet demand |
| Typed resources & work | Explicit opening stocks, demand, capacities, sequential process/task limits and a reviewable report (not runtime) |
| A village or town | Local plans with building roles, street links, entrances and reserved space for future development |
| Something to use in a game project | Portable JSON/CSV/OBJ and ordinary Godot scene blockouts (TSCN) |

These are design models. The tool does not confirm land rights, physical accessibility, roads, water availability or finished artwork.

## 1. Start the program

**Windows, easiest way:** extract the entire 0.37 ZIP into one folder and open WorldForge.exe with its PCK and companion files beside it.
This is an unsigned development preview. Verify the known file using the [release notes and checksum](https://github.com/REPLASER/world-forge/releases/tag/v0.37.0-preview); do not disable security protections.

**Source, editable project:** extract this 0.42 source ZIP or use the source checkout in a writable folder; install the standard [Godot 4.8](https://godotengine.org/download/archive/4.8-stable/) (no .NET needed).
In Godot Project Manager choose Import, select project.godot, open it and press F5.
Or run `godot --path .` from the extracted project folder.

The published, verified Windows portable remains 0.37. The 0.39 visual improvements and 0.40–0.42 planning tools are available in this source preview; no newer fully interaction-verified packed Windows build is supplied here. The 0.37 Windows portable preview was verified as a complete downloaded ZIP (37,869,454 bytes; SHA-256: `08b73a9e0d7e773dc8017b420ddd61cf89f6f7613dce87a187ef29a6d842cce0`). The packed program started and closed normally, and four actual startup frames were captured at 1140×760. Full interaction was tested on matching 0.37 source, not independently repeated in the packed program. Both 0.37 builds include guided World Studio, Readable atlas, map navigation and the complete world examples. The 0.37 start screen offers **Try an example**, **Create a world** or **Open a project**. In the 0.42 source preview, **Resources & work** is an additional independent action. The previous [0.36 portable preview](https://github.com/REPLASER/world-forge/releases/tag/v0.36.0-preview) and [0.34 preview](https://github.com/REPLASER/world-forge/releases/tag/v0.34.0-preview) remain in release history.

## 2. Try a settlement first

1. On the start screen choose **Try it** under **Try an example**. A neutral layout contains 16 buildings and 15 declared functional links.
2. Click a building to inspect its kit, rotation and entrance. Try **Other example** to compare layouts.
3. Change the allowed dimensions/count and press **Rebuild layout**. Reserved cells are protected; a rejected edit leaves the plan intact. A functional brief may fix its building count.
4. Try **Reserve space** and select a building to reveal available edits. Switch on **Plot extensions** to inspect possible extensions; switch it off to remove the sketch. It never changes the plan.
5. Use **Save layout…** to save a new local JSON file. **Home → Open a project → Settlement plan (.json)** reopens a file; **Data & validation** also provides the existing plan, catalog and regional tools. Home keeps the current layout in this session; choosing **Continue layout** does not reload it. No coding is needed.

## 3. Try a whole region

1. On the start screen choose **Create world**, or open **World studio** from a layout. Choose a continent or archipelago, Classic or Organic terrain, a seed and actual map size. Nothing is generated until you choose **Generate draft map**. The starter uses explicit neutral template requirements; Organic continent and Cartographic display are its initial choices. For the built-in 96×64 sample grid the three size choices are 11.875×7.875, 23.750×15.750 and 47.500×31.500 km, calculated from the sample intervals at 125/250/500 m spacing. Custom source/locks are not silently replaced.
2. Review **Terrain → Settlements → Roads → Economy**. Previous/Next changes the displayed layer, not the source. If a site or road cannot meet the requirements, it stays unavailable or held for review; open **Site & route requirements** to adjust explicit roles, locks and route pairs. The detailed status retains technical reason codes. Hydrology is separate.
3. In **Economy**, use the profile/catalog, economic scenario and declaration tools to explicitly define and map candidates. The accepted design is separate from draft geometry; no stock or approval is invented. For a synthetic walkthrough, before generating or in unaccepted Economy, choose **Try a complete world… → Supply route enabled** (or disabled), then explicitly confirm. The existing examples under Design remain available. Watch unmet demand change when a route is unavailable.
4. **Export draft map** is terrain and candidate geometry. **Review & export…** becomes available for an accepted declaration, shows actual design results and file scope, and requires the existing local export confirmation. **Validate design** checks an accepted folder in Economy; **Validate draft** checks a draft map from other steps. New candidate inputs preview their replacement; cancel, invalid and stale choices preserve the current workspace. An unchanged candidate preserves the accepted design.
5. Resume a complete accepted folder via **Home → Open a project → Saved world design folder**, or **Design → Open saved design folder**. The folder is verified and previewed before explicit replacement. A regional project brief (.json) is a separate input type.

Keep private terrain/coordinates and other author data private. Exports are local and preserve design provenance.

**Readable atlas (0.36).** In Terrain, Settlements or Roads, choose **Readable atlas** in the map style menu. It is optional: the default guided style remains Cartographic. Land/water, 200 m contours, actual drainage, sites and candidate/held paths are more legible. The scale uses the actual distance between the sample endpoints, not the padded map image, and preserves the local +X/right and +Z/down axes. The 96×64, 250 m example spans exactly 23.750×15.750 km. An unavailable site has no invented marker; unavailable routes have no line. The atlas is view-only: Map SVG is disabled in this mode, and Design/Hydrology use the previous Cartographic view. Existing Cartographic, draft map and accepted design exports are unchanged.

**Zoom and pan (0.37).** On a generated map, click + or use the wheel over its image to zoom from 100% to 400%. Drag with the left mouse button to pan; Fit returns the whole map. With the map focused, +/−, Home and the arrow keys also work. The Readable atlas scale follows the current zoom. Since 0.39, at 200–400% an optional cached 2× raster of the identical existing SVG sharpens lines; 100–150% use the original raster and Fit restores its exact pixels. The higher raster adds no terrain samples or new geography. If unavailable, the original image is retained. Navigation changes the display only, not source coordinates, route order, approvals or exports. It works on generated drafts and accepted maps, not empty views. A complete synthetic Islands example requires explicit confirmation, cannot silently replace an accepted project, and grants no physical rights or real economic approval.

**Design result and handoff (0.38).** Guided Economy distinguishes accepted design from unresolved review items. It shows actual generated plans, planned buildings and placement rows, route usage and unmet resources, highlights the existing Regional balance action when needed and keeps the exact detailed reasons. Review & export… previews the existing local JSON/CSV folder and consent; it is not terrain OBJ or a finished scene. Draft-map export separately supplies OBJ/SVG. After saving, use the actual listed bundle plan JSON in Home → Open a project → Settlement plan (.json) → 3D export to create a separate TSCN. Use the exact declared scale from bundle/world.json; finer than the 0.5 m UI step requires the existing CLI scene command. No data, geometry, economy or export format change. The 0.38 text summary is complemented in 0.39 by four compact cards in accepted Economy: generated/required local plans, planned buildings, enabled/explicitly declared routes and total unmet demand across all resources. No declared routes display a dash, not 0/0. HOLD and exact details remain visible. The existing export dialog has three clearer sections and the same explicit consent. This is not a one-click game importer or proof of physical readiness.

## 0.40: review all declared resources and optional genre rules

The existing profile/project mass ledger remains **wf.region.v3**, with grams in a named planning interval. The neutral multichain example covers 16 different mass resources at seven settlements (food, fish, water, wood, fuel, textile, hides, ore, tools and residue) with seven recipes and 40 validated planned buildings. The two scenarios differ only by one enabled ore route. Synthetic tokens: opening 150 g; open delivery 112 g and remainder 38 g; disabled route delivery 94 g, remainder 56 g and unmet tools 18 g. These are test quantities, not historical yields, worker rates, nutrition or industrial estimates.

Try the existing solver and then **inspect its exact audited report**, not an invented regional balance:
```sh
godot --headless --path . --script res://cli.gd -- profile-compile examples/profile.multichain.json examples/profile.multichain.scenario.json multi.project.json
godot --headless --path . --script res://cli.gd -- project multi.project.json multi.report.json
godot --headless --path . --script res://cli.gd -- plausibility-review examples/profile.multichain.json examples/profile.multichain.scenario.json multi.report.json multi.coverage.json
```
Replace the scenario with [disabled route](examples/profile.multichain.closed.scenario.json) and choose three new output names to compare. The read-only coverage report lists each declared resource, realized/required mass, producers/consumers, route transfers, design-capacity roles and explicit review flags. It refuses a report that does not match the submitted profile/scenario replay. Unassigned remainder purpose stays unknown; no invented demand, sales, stock or rights. Existing final_service remains a mass-serving capacity, not true service execution.

**Optional rule declarations**, not a new solver, use wf.ruleset.v1. The same validator accepts distinct [fantasy workshop](examples/ruleset.fantasy.json) and [orbital module](examples/ruleset.orbital.json) examples:
```sh
godot --headless --path . --script res://cli.gd -- ruleset-check examples/ruleset.fantasy.json fantasy.review.json
godot --headless --path . --script res://cli.gd -- ruleset-check examples/ruleset.orbital.json orbital.review.json
```
Separate stocks, flows per named interval, capacity, service request counts, elapsed/worker/slot time, lengths, energy, volume and mass using exact declared rational unit factors. Cross-dimension mappings are explicit representation declarations only, with an authored reference, never automatic material creation. Terrain-grid/node-graph place/route constraints and source/sink references are author data, not physical evidence. The vocabulary is not tied to a specific game. Existing v3 inputs are not migrated or accepted as a ruleset. No new typed simulation, extraction, authority, labor scheduling, services, seasonality or pricing is claimed. See [the optional declaration contract](FORMAT.md#optional-ruleset-and-mass-review). Both commands write only a new explicitly requested local JSON file, bounded by the existing 2 MiB reader; invalid input or an existing filename refuses. Reports may contain private author data. The declaration and mass-coverage review commands are CLI-only; the optional typed planner and its desktop screen are described below.

## 0.41: explicit typed serial planning

An optional, bounded serial interval uses the validated **wf.ruleset.v1** declarations. This is a separate design planner, not the v3 mass solver, a game runtime or physical evidence. A scenario must explicitly supply every opening stock, stock demand, service-request demand, capacity budget and finite process-specific source/sink allowance (including zero), every planned process/task count, maximum batches, per-batch duration and capacity requirements, and a finite serial elapsed budget within the declared period. Missing values are refused; an explicitly unknown duration blocks the corresponding planned work. Whole batches run in authored process order followed by service order; this is not an optimizer or concurrent scheduler. Cross-dimension representation conversions never generate or consume stock; FLOW and route/place declarations remain unexecuted.

Try the two deliberately synthetic examples (fictional planning values, not historical/engineering estimates):
```sh
godot --headless --path . --script res://cli.gd -- typed-plan examples/ruleset.fantasy.json examples/typed-plan.fantasy.json fantasy.plan-report.json
godot --headless --path . --script res://cli.gd -- validate-typed-plan examples/ruleset.fantasy.json examples/typed-plan.fantasy.json fantasy.plan-report.json
godot --headless --path . --script res://cli.gd -- typed-plan examples/ruleset.orbital.json examples/typed-plan.orbital.json orbital.plan-report.json
godot --headless --path . --script res://cli.gd -- validate-typed-plan examples/ruleset.orbital.json examples/typed-plan.orbital.json orbital.plan-report.json
```
The report distinguishes requested/completed/blocked batches and tasks; exact stocks by resource/dimension; unmet final demand; external inflow/outflow and unused allowances; worker/slot/elapsed and other declared capacity; and causes of limits. HOLD is allowed: an incomplete authored plan is a useful design result, not real-world production. The planner does not create stock from a representation map, infer replenishment, simulate workers/travel/transport, execute services or confer rights. All timings and rates are authored constraints rather than automatic reality. Outputs are new explicit local JSON files within the existing bound, and the replay command refuses changed reports. See [typed scenario and report contract](FORMAT.md#optional-typed-serial-planning). Existing v3, earlier rule declarations, and map/export workflows are unchanged. This is the optional serial planning contract, separate from World Studio and the v3 regional mass model.

## 0.42: Resources & work

From Home choose **Resources & work** beneath the existing three actions. Pick a built-in Fantasy workshop or Sci-fi station pair, or choose your own local wf.ruleset.v1 and matching wf.typed_plan.v1 scenario JSON files. The pair is checked before Calculate becomes available. Calculate is explicit; mismatched or malformed inputs are refused and cannot leave an old report visible. Valid HOLD is a design needing review, not an invalid file. The Resources tab keeps stock and service requests separate from capacity budgets; the Work & limits tab exposes exact batches, task counts, external accounting allowances, limit reasons and unmodeled flows. Select a row to inspect its exact identifier, units and ledger or limit details. The sample quantities are synthetic, not historical or engineering values.

Save JSON… writes a new local canonical report (same format and replay as the 0.41 CLI) without overwriting an existing file. Changing files invalidates the previous report; a change to their canonical contents is checked before calculation or saving. Home restores the session workspace and language; this screen never alters a settlement or World Studio design. Geography, transport, actual rights and runtime services are not modeled. The desktop screen adds no additional data format, solver or service authority. The 0.42 source preview is not included in the published 0.37 Windows portable.

## 4. Use the output in your own game

In the layout editor choose **3D export**, set the cell size in metres, then **Save Godot scene…**.
The ready-made [woodlot scene](examples/woodlot.blockout.tscn) illustrates a 25-building blockout at 2 m per cell.
Copy the TSCN into your own compatible Godot project and open it in the 3D editor. Add your own models inside the building groups and retain their anchor and Door markers.

The scene has simple embedded geometry and metadata, not scripts, collisions, navigation, actual door openings, lights, cameras or a finished level.
OBJ gives terrain geometry; JSON and CSV support custom consumers. No World Forge runtime dependency is needed for the exported TSCN.

## Documentation, tests and contributions

- [Complete English guide and archived version history through 0.33](GUIDE_HISTORY_EN.md) · [RU guide](GUIDE_HISTORY_RU.md)
- [Data formats, example inputs and export contracts](FORMAT.md)
- [UI acceptance criteria](DESIGN.md) · [Contributing and reproduction steps](CONTRIBUTING.md)
- [Issues and feedback](https://github.com/REPLASER/world-forge/issues) · [Releases](https://github.com/REPLASER/world-forge/releases)

For developers, run the core test suite from source:
```sh
godot --headless --path . --script res://tests/run.gd
```
**0.42 source preview verification (Windows, Godot 4.8):** the preceding 0.40 checkpoint passed 432 multi-chain, 75 declaration and 13 boundary checks plus 96 assertions across 14 real CLI commands (616 assertion counts including repeated coverage). The 0.41 checkpoint passed 113 typed planning checks and 71 assertions across 11 real CLI commands. The 0.42 desktop candidate passed 72/72 headless and 81/81 native assertions plus the unchanged 65/65 startup regression (218 assertion counts including repeated coverage), with no engine diagnostics. Four actual saved report comparisons matched the prior 0.41 CLI files byte-for-byte. Accepted World Studio and settlement data remained unchanged. Nine native source frames were captured at actual viewport sizes 1140×760, 1080×720 and 1000×666 (last two from 1280×720 and 1000×700 requested windows). The compact input row leaves a 240-logical-pixel scrolling table. An earlier isolated parser issue, layout issue and persistent post-dialog button-caption rendering glitch were corrected; seven original frames remained byte-exact after the final local redraw fix and the two affected full frames were visually verified. Local file-picker callbacks, cancellation, refusal, keyboard entry and save/no-overwrite behavior were tested using QA fixtures, not private files. The accumulated CI gates remain in the source; Linux CI for this consolidated 0.42 revision, packaged Windows interaction, Linux GUI, macOS and mobile are not claimed verified.

History: 0.39 source passed two focused Windows checkpoints: 218 assertion counts for the design cards and dialog (56 headless + 63 native + 99 guided), then 332 for map detail and relevant regressions (64 headless + 78 native navigation, 56 handoff, 35 resume, 99 guided). Counts include repeated coverage, not 550 unique tests. Seven actual R2 and nine actual R4 native frames, 1140×760/1280×720. The 49-pixel metric strip preserves the map height (372 logical pixels, previously 371), and both normal review dialogs fit. At 400%, the same-camera comparison of the old 1× and new 2× raster is clearer, with 70,466 of 256,034 pixels changed in the actual map crop. The 548×371 Fit crop is byte-exact to the old 0.37 Windows frame and to the returned Fit. The 2× draw uses the exact same SVG, integer-doubled crop and one optional cache; all 36 actual draft/open/closed Windows export files and the 23 guided replay files remain exact. Source models, economy, geometry, formats, CLI and writer are unchanged. Initial parser and overly narrow canvas guards were corrected in isolated checkpoints. [0.39 Linux headless CI](https://github.com/REPLASER/world-forge/actions/runs/53284663071/job/165015147058?pr=35) passed all 16 steps (1,679 assertion counts including repeated coverage); packed interaction and Linux GUI/macOS/mobile are not verified.

History: 0.38 source passed 202 focused Windows assertion counts including repeats (48 headless/55 native handoff, 99 guided) and its [Linux headless CI](https://github.com/REPLASER/world-forge/actions/runs/53281440062/job/165004871852?pr=34) passed all 16 steps, 1,654 assertion counts including repetitions. Packed 0.38 interactive acceptance remained pending.

History: 0.37 source passed 494 targeted Windows assertion checks, including repeated coverage: navigation 47 headless and 53 native, guided Studio 99 and 112, legacy atlas 166, and Cartographic regression 17. Genuine mouse and keyboard events, 19 native captures at 1140×760/1280×720, the same 520 prior modeled points and byte-exact 10 draft-map and 13 accepted-design files were verified. Geometry, economy, formats and export writer are unchanged; metric v3/v4 file replay validation is corrected separately. Initial synthetic-input test failures were corrected in tests only; the count is not unique tests. The [0.37 Linux headless CI](https://github.com/REPLASER/world-forge/actions/runs/53278207487/job/164994585028?pr=33) passed its entire workflow (1,606 assertion counts including repeated coverage, plus regional/project export and independent one-ULP proofs); Linux GUI, macOS and mobile are not verified for 0.37.

**Exact metric report replay.** The same high-precision v3/v4 source and report are accepted after a strict audit: if the canonical writer's file roundtrip changes its exact in-memory numbers, the freshly regenerated canonical bytes are required. Otherwise the previous exact semantic audit remains. The original source byte evidence is still mandatory; no coordinate rounding, epsilon or authority is introduced. Two neutral cases exercise one-ULP mutations, source hash/base64/length, geometry and authority negatives. See [the format contract](FORMAT.md). The final 0.37 Windows integration passed 86/86 metric checks, independently proved two adjacent-binary64 token mutations, and revalidated the two freshly generated canonical reports byte-for-byte against the earlier Windows proof. Their design HOLDs (5 and 7) remain. The identical metric patch separately passed 998 core and 39 metric UI checks before integration. The portable CI checks same-platform output and the observed decoder branch; this is not an assertion that every OS has the same decoding discrepancy.

History: 0.36 passed 435 initial targeted assertion checks on Windows (atlas 161 headless and 176 native, cartographic regression 17, hydrology 20, guided Studio 61), including repeated coverage. A test-only correction later passed 166/166 Windows headless checks without changing production code. Nine real native source captures at 1140×760 and 1280×720 verified the old/new maps and statuses; each shown atlas has the same 789×534 rendered crop, and the 5 km scale bar matches the actual logical display transform within 0.5 px. All 30 old default exports, two old Cartographic SVGs and 23 actual saved candidate/design files matched their pinned prior Windows bytes. The [0.36 Linux headless CI](https://github.com/REPLASER/world-forge/actions/runs/53272814420/job/164977239320?pr=32) passed 169/169 atlas checks and the full regression workflow, reproducing all 45 prior Linux export files from the pinned 0.35 release. Historical cross-platform byte differences were confined to presentation SVGs and their candidate manifests; generated world data remained exact. Linux GUI, macOS, mobile and web are not claimed tested.

Found a problem? Please include the version, OS, the smallest reproducible example and expected/observed behavior. Do not post private project data.

Previous deep links: old README headings are retained in [the full guide](GUIDE_HISTORY_EN.md), in the same order. Move an old fragment to that file, or use the [unchanged 0.33 README at its release tag](https://github.com/REPLASER/world-forge/blob/v0.33.0-preview/README.md).

## License

[MIT](LICENSE). The bundled examples are synthetic and the Godot engine is separately licensed.
