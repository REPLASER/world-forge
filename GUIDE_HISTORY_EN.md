> **Historical reference and detailed guide — public 0.33.** [Current quick start](README.md) · [Русский архив](GUIDE_HISTORY_RU.md)
>
> Every heading, example, command and statement below is preserved verbatim from the 0.33 source README (including historical claims). Current release links/status are in the quick start. The old platform wording predates verified Linux headless CI; Linux GUI/portable builds are still not claimed verified. For earlier deep links, the old fragment is unchanged here. [Original tag](https://github.com/REPLASER/world-forge/blob/v0.33.0-preview/README.md).

# World Forge · procedural world design studio
**Version 0.33 (development preview). MIT licensed.** [Русская версия](README.ru.md)

**[Download for Windows x86_64 (verified 0.31 preview)](https://github.com/REPLASER/world-forge/releases/download/v0.31.0-preview/WorldForge-0.31.0-dev-Windows-x86_64.zip).** Extract the entire ZIP into one folder, then run the EXE. Godot is not required to use the portable build. This preview executable is unsigned. The 0.33 changes described below are source changes.

World Forge is a local, reproducible tool for planning interconnected game worlds in Godot. It connects generated geography, candidate settlement locations and routes, explicit author design decisions, conserved economic planning, and reusable local building layouts.

**What works now**
- Seeded continent/archipelago heightfields, including opt-in organic coast shapes, varying island sizes and ridge/lowland relief; schematic biomes, original strict downhill drainage and optional design-only basin/spill analysis, protected authored height locks, and exportable OBJ geometry.
- Terrain-constrained settlement pads and corridor candidates, immutable authored site locks, explicit HOLD cases and an editable World Studio with numbered map previews and optional cartographic rendering.
- Author-selected site/route designs bound to configurable genre profiles, recipes, stocks, demand and shared route capacity. Deficits remain visible when a site or route is unavailable; planned infrastructure does not vanish.
- Existing-layout metric/road/reserve/provenance audits, local settlement workbench with editable kits and reserve brush, exact replay, portable JSON/CSV/OBJ and standard Godot blockout scenes.

This is a **design-time tool**, not a finished playable continent, realistic climate/hydrology simulator, resident AI, navigation/physical right validator or finished art generator. It runs locally without accounts, downloaded assets or external inference. The bundled examples are neutral synthetic data.

## Run from source (Godot)
Use [Godot 4.8](https://godotengine.org/download/archive/) (the standard build; .NET is not required). Extract the folder to a writable location. In Godot Project Manager choose Import, select `project.godot`, open the project, and press **F5**. No editor plugins, accounts or asset downloads are needed. Command-line alternative from the same folder: `godot --path .`.

Verified on Windows with Godot 4.8 stable / Compatibility rendering. The project uses standard cross-platform Godot APIs, but Linux, macOS, mobile and web export have not been tested. These instructions are for the source project, not the portable Windows executable.


## Quick start: World Studio

1. Start the project and click **World studio**. Select the classic Continent/Islands or an example under **Organic**, adjust the seed and geography parameters, use **Site & route requirements** for explicit role constraints, authored locks and route pairs, or open **All parameters JSON** for the complete source. Generate, and switch between Terrain, Sites and Corridors.
2. Under **Design**, select **Demo: islands, enabled** (or disabled) to see a real author-supplied neutral declaration and modeled deficit. The teal markers/route are design declarations, not physically verified roads. No automatic approval is made in your own world.
3. For your project, generate a complete candidate map, save an empty approval template, fill the explicit profile/scenario/site/route fields described in [FORMAT.md](FORMAT.md), and open your author declaration. Source hashes, role fit, path state and local pad extent are checked. Invalid declarations cannot export or replace the candidate map.
4. Export the candidate world or the accepted design to a **new local folder** and use Validate folder. The design bundle contains local site plans, neutral JSON/CSV and reproducible provenance; export any local plan to a standard Godot TSCN via the existing scene command. The design report includes author data: keep private inputs private.

CLI example:
```
godot --headless --path . --script res://cli.gd -- world-build res://examples/world.islands.json generated-islands
godot --headless --path . --script res://cli.gd -- world-adopt res://examples/world.islands.json res://examples/adoption.islands.json adopted-islands
godot --headless --path . --script res://cli.gd -- validate-adoption res://examples/world.islands.json res://examples/adoption.islands.json adopted-islands
```

## Settlement workbench (local layout workflow)

1. Run the project as above. The default Functional Brief example shows exact role quotas and verified street links. Use Other example to browse the two neutral plans and the same settlement generated without functional constraints.
2. For the traditional placement demo, choose the woodlot example (seed **42**, 28 × 18, target **25**, reserved woodlot). Press **EN** for English. Gold marks show the public door of each building. Click a building for kit, rotation, variant and door position.
3. Change the site size/count and choose **Rebuild plan**. **Next seed** produces a different street layout. In free layout, if fewer kits fit, the workbench shows the actual count instead of inserting blocked buildings. Functional briefs instead reject incomplete results.
4. Switch on **Reserve brush** and drag over empty cells to protect land. A stroke starting on a reserved cell erases reserve instead. Existing roads and buildings cannot be covered; rejected edits leave the layout untouched. **Rebuild plan** asks before replacing the current layout, keeps the mask and routes streets around it. Resize only into dimensions containing the existing mask, or clear the mask first.
5. Switch the brush off, select a building, and replace the kit (same doorway and world-facing direction), rotate 90 degrees or remove it. If a new footprint intersects another building or mask, or its door does not reach a street, the edit is rejected. **Undo** restores the previous plan. **Other example** cycles through the original layouts, the free comparison and the functional plan; masks are generic exclusion areas, not simulated terrain.
6. **Save plan JSON** exports a portable snapshot including its catalog. **Open plan** verifies it before replacing the view. **Open catalog** accepts a custom kit library, then regenerates with the current parameters. No account, internet access, plugin, Python, textures or editor import scripts are required.

### Parcel preview (0.33)
Turn on **Parcel preview** to inspect hypothetical rectangular extensions beside existing buildings. It is off by default. Green cells with a dark dashed border are proposals, distinct from hatched reserves; **H** marks a held module (select it for the reason). Existing doors, roads, footprints and reserves remain untouched. The draft is sorted deterministically, prefers constrained sites first, and cannot overlap roads, existing buildings, reserves, other proposals or map bounds. Side extensions need adjoining grid streets; the street graph must reach the map boundary. Non-rectangular footprints and unavailable extensions remain HOLD. A malformed or disconnected source is refused. This is geometry in grid cells, not land ownership, building permission, physical access, water or terrain evidence, or a new economy feature. Preview does not appear in saved JSON, scenes or project reports; it is recalculated from the actual plan after editing, refusal, reload and undo. Toggle it off to return to the original map view.

The independent neutral seed-91 test fixture specifies 13 proposals from 16 modules (+75 cells) and 3 holds, with every per-ID cell set and diagnostic pinned. Different authored plans may produce different or zero proposals.

## Build integration

The independent Python 3 checker verifies actual serialized XZ door-to-road geometry in the current self-contained blockout, after the plan validator and scene export:

```sh
python3 -B tools/verify_scene_doors.py plan.json scene.tscn --cell-size 2 --negative-controls
```

Use the actual export cell size. It checks static marker/reference geometry only, not collision, navigation, rendering or physical walkability. CI invokes it for both open and closed regional sample exports. Interface acceptance gates: [DESIGN.md](DESIGN.md).

Run from this directory (use your installed Godot executable instead of the alias if necessary):
```
godot --headless --path . --script res://tests/run.gd
godot --headless --path . --script res://cli.gd -- generate res://examples/catalog.json 42 28 18 25 my-plan.json res://examples/woodlot.mask.json
godot --headless --path . --script res://cli.gd -- validate my-plan.json
```
For a portable 3D blockout, select the grid size in metres (0.5–8) and **Godot scene .tscn**. Or:
```
godot --headless --path . --script res://cli.gd -- scene my-plan.json 2.0 my-blockout.tscn
```
### Reopen an existing design folder (0.32)
In World Studio, choose **Design → Open saved design folder** and select the complete folder produced by **Export design folder**, not an individual file. The preset, embedded profile/scenario, original explicit approvals, and every exported byte are checked against a new deterministic replay. The preview shows the saved identities, route counts (including disabled routes), HOLD and unmet demand. Confirm to replace the current Studio workspace (including unsaved changes), or Cancel to keep it. No file is modified; no new rights, stocks or decisions are inferred. Re-export into a new folder as usual. This resumes an accepted design, not an incomplete declaration draft. The settlement workbench's Open project is a separate regional specification loader. Use ordinary local folders; linked files/directories, unexpected files, mismatches and oversized inputs are refused. As with other local file tools, do not concurrently alter the directory during a read.

### Continue directly from scenario to declaration (0.31)
Open **Design → Quick start: profile to design** for the short bilingual workflow. In a classic Islands world, choose a compatible bundled profile in the scenario editor, enter the scenario and save a new local JSON. **Continue to declaration** appears as an explicit enabled action only after saving and verifying that exact file. It opens the declaration wizard with the same validated profile and scenario as local copies; every site, cell size, route and reference selection remains empty. Editing the draft, changing candidate source/profile, or modifying the saved file invalidates the handoff. Cancel preserves existing author data, and no authority is created until explicit author choices pass adoption validation.

For an exported portable build the wizard also offers **Choose built-in profile only** for compatible neutral profiles, then open your separately saved scenario. There is no need to browse the internal packaged examples. Existing local profile/scenario pickers and the explicit neutral example remain available. Custom profiles still require an explicit matching world profile ID and appropriate site/route requirements; they are never silently assigned. **World export** writes terrain/candidates; **Design → Export design folder** writes the separately accepted declaration and calculated local plans. Neither verifies physical rights.

### Author a profile and kit catalog (0.30)
In **World Studio → Design → Profile & catalog editor**, start an independent blank profile. Enter an explicit ID/label, select the only currently supported quantity unit (grams), and list ordered resource IDs one per line. Create compact grid kits with explicit ID, name, color, variant count, X,Z footprint cells (one comma-separated pair per line) and an outward door coordinate/direction. Alternatively explicitly import a local valid catalog or the catalog from a valid profile; importing the catalog does not import its economy.

Create archetypes, their explicit stock/demand resource keys and base-kit IDs, and the selected archetype's recipe, capacity-role and functional-link rows. Recipe inputs/outputs use `resource=grams` per line; IDs must be declared, positive integer mass must balance and every input precedes outputs in resource order. Capacity roles use one of the existing three kinds, explicit kit/capacity and matching fields. Links use explicit resource and supplier/consumer kit IDs, link capacity and maximum steps. Removal never silently rewrites references. These are design rules/types, not actual stock, target quantities, authority, physical access or production.

Validate existing catalog/profile checks and canonical replay, then explicitly confirm and save a new local profile JSON without overwrite. To use it, set its ID and appropriate site roles/routes explicitly in **Site & route requirements**, then open the saved profile in **Economic scenario editor**; no automatic world changes. The independent neutral `examples/profile.workshop.json` and `examples/profile.workshop.scenario.json` illustrate a two-site read-only design calculation with a balanced mass recipe and a coproduct, not realistic metal production or a particular game.

### Author a scenario before choosing sites (0.29)
In a generated world, choose **Design → Economic scenario editor**, open one compatible explicit profile (or choose its neutral bundled profile intentionally), and enter the named planning interval. The new scenario is blank. Add individual sites: ID, name, selected archetype, local seed, width/height and cell budget, and explicitly confirm an empty reserve mask. The selected archetype supplies the required stock, demand, recipe, provisioning and base-role field **keys** only; every numeric value remains blank until entered. Enter zero explicitly where the existing profile contract allows it. No reserve is assumed; custom masks and editing imported scenarios are still handled through the existing JSON contract.

Add explicit route ID, from/to site IDs, enabled/disabled state, capacity in grams per named interval and abstract cost (not metres). Removing/renaming a site never removes or retargets its routes; dangling references fail validation. The editor validates the existing profile compiler and canonical scenario replay; no physical site or route is approved. Confirm the local-data checkbox and **Validate & save** to select a new JSON path; previous files cannot be overwritten, and changes invalidate pending save consent. Open this file in the existing New declaration wizard to make explicit candidate and provenance choices. The scenario has no route-approval references; those are explicitly supplied later in the declaration wizard.

### Create an explicit author declaration from inputs (0.28)
In World Studio, generate a world, then choose **Design → New declaration wizard**. Open a local `wf.profile.v1` matching the world's declared profile ID and a local `wf.profile_scenario.v1`. For a neutral walkthrough choose the classic **Islands** preset, `examples/profile.survival.json` and the small `examples/profile.survival.islands.scenario.json`, or explicitly choose **Neutral example inputs (no mappings)** when the world requires the survival profile. No site, route or stock is invented. Each scenario site has an explicit selection of a suitable candidate, a user-declared local cell size in mm and a decision reference. Held/absent candidates are not selectable. Then select every scenario route with exactly ordered site endpoints, a suitable dry geometric path, and three explicit author references: design, capacity, cost. Capacity, enabled state and abstract cost come only from the scenario, not geography. They can be edited afterward in the balance editor.

No assignment is preselected, even when only one candidate exists. A prior accepted declaration is kept until Apply validates the entire new document; invalid references, held routes, duplicate design mappings, out-of-pad layout and shared path contacts are refused. The full `examples/profile.survival.scenario.json` intentionally requests an additional unavailable path in the classic islands example: the wizard retains that row and refuses the draft rather than inventing a connection. Cancel or explicit reset changes only the draft. Valid declarations use the existing exact local JSON save/reopen and design export. This is authorship of a design, not physical site ownership, production, travel, or rights.

### Edit a regional economic balance (0.27)
After a valid author declaration is loaded in **World Studio → Design**, choose **Regional balance editor**. The Sites tab edits the already declared stock, demand, batch goals, provisioning goals (grams per named interval) and base building counts. Recipes, resource keys, profile, adopted site coordinates and route endpoints remain unchanged. **Routes & interval** edits enabled state, capacity, abstract cost and the named planning interval: changed state/capacity/cost needs new explicit provenance references; changing the period requires fresh capacity references on all routes. Nothing is automatically scaled or invented.

The draft leaves the accepted result intact. **Accepted calculation** lists each resource, each site's actual calculated batch counts and planned buildings versus realized-use equivalents. **Apply and validate** replays the existing profile/adoption checks. Failure or Cancel preserves the previous accepted design; successful changes invalidate old export consent. **Save declaration locally** prompts before writing a new JSON, never overwrites, and the existing 13-file example design export remains strict. Load a saved declaration to continue editing. No physical rights, actual production or occupancy are inferred.

### Practical developer workflow
Want an early village layout in an existing 3D RPG? Generate a plan, reserve a pond/woodlot/future development, change a building at its door, then export at the grid scale used by your project. Copy just that TSCN into your own Godot project's filesystem and open it in the 3D editor. The included `examples/woodlot.blockout.tscn` is a ready-to-open synthetic sample (2 m per cell, 25 building anchors; generated via the CLI above). It was loaded in a clean Godot project without World Forge. Opening a scene in the editor does not require running it; to play/view it in runtime, add your own camera and lighting.

The scene contains ordinary Node3D groups, BoxMesh instances and Marker3D entrances with metadata; all materials and meshes are embedded subresources. It has no scripts, external asset paths, collision, navigation, lights or camera. Door markers indicate agreed boundary locations on the plan, not actual openings. Place your own reusable models inside the numbered building Node3D anchors, remove/replace their `Module_*` meshes, and keep the anchor transform and `Door` marker. The semantic kit ID, orientation and door/world-facing street cell are in node metadata; world scale is in root metadata. No runtime dependency remains after export.

CLI exits 0 on success, 2 on invalid input; generate refuses an existing output. Run from a writable directory for relative output paths or pass an absolute one. The GUI writes only to a user-selected destination. No project data or saved game is required.

As a library, copy `core/forge.gd` into a compatible Godot project under the MIT License. It does not require any autoloads. Call `generate(catalog, seed, width, height, target)` and inspect `ok`; a successful result has `value`. Use `validate(document)` before using an imported plan. A sixth optional argument to `generate` is a list of reserved grid cells. `change_reserve` and `edit_building` return a newly verified plan; the original plan is unchanged. See [data format](FORMAT.md).

## What is guaranteed
For algorithm **street-weave-2**, the same parameters and kit order give identical output. Reordering catalog rows preserves placements (the embedded catalog still keeps its order). Raising only the target preserves the old placement prefix. Individual visual variants use the kit id, seed, position and rotation, not array index. Every kit is wholly inside the site, no two kits overlap, and each marked street door touches the same 4-connected public street network. This is a greedy sampler, not an optimal packing solver. Absolute grid dimensions are cells, **not metres**; street grades, fire rules and room clearances are outside the contract.


### Scope and limits
The blockout is intentionally cubic and grid-based. Reserved cells are generic exclusion data, not terrain, rivers or forests; roads are one-cell graph geometry, not terrain grading or road meshes suitable for driving. There is no population, simulation, collision, navigation, interior, real door opening or finished artwork. The generator can return fewer buildings than requested; the user sees the count. It uses deterministic greedy placement, not optimal packing or historical zoning.

A completely masked site is rejected. If a reserve splits all free land, generation keeps the reachable component containing the most intended road cells; it cannot cross the reserve. A shortage is reported, not silently filled. Version 1 plans can still be opened and are upgraded to v2 by an explicit edit or rebuild.

## License
This project, including the synthetic examples, is available under the [MIT License](LICENSE). Godot itself is not included and is separately licensed.

## Functional Brief: plan the purpose before the buildings
Use `examples/market.catalog.json` and `examples/market.program.json`. A brief declares exact building quotas, a maximum footprint-cell budget and directed resource/service relationships. Each relationship specifies a supplier role, a consumer role, supplier capacity (number of assigned clients) and maximum shortest-path steps on the actual street network. The generator places suppliers first and clients near an available source; it returns only a complete validated programme. If the bounded search cannot find one, it explains the shortage instead of silently reducing quotas. All assignments are independently rechecked with bipartite capacity matching.

For a repeatable comparison (same seed, mask, catalog and 16 buildings):
```
godot --headless --path . --script res://cli.gd -- generate res://examples/market.catalog.json 91 36 24 16 before.json res://examples/wetland.mask.json
godot --headless --path . --script res://cli.gd -- program res://examples/market.catalog.json 91 36 24 res://examples/market.program.json after.json res://examples/wetland.mask.json
godot --headless --path . --script res://cli.gd -- validate after.json
```
The unconstrained fixture has 3 grain stores, no mill, 4 bakehouses, 3 markets and 6 homes. The functional reference has exactly 1, 1, 2, 2 and 10 respectively, 71 footprint cells under the 80-cell budget, 15 verified supply/service assignments, longest road path 7 cells. In the UI, select a functional building to see and trace its assigned routes. Load a custom compatible catalog and brief to regenerate; **Free layout** explicitly detaches the brief while preserving the geometry. Existing v1/v2 plans remain readable. Functional TSCN exports embed the brief and verified relationship metadata at root and building nodes.

This is a design-time capacity/route contract, not a simulation of production, inventory, wages, demand quantities or prices. Each consumer needs one slot per declared relationship. Resources are labels, not kilograms. Supplier graphs must be acyclic; search is bounded and failure is not proof that no globally feasible arrangement exists.

Verified in Godot 4.8 on Windows: 450/450 unit checks in 0.6, including regional and integrated project scenarios; three independent project scene exports passed 1478 additional consumer checks. Version 0.7 passed 498/498 unit checks and 14/14 bounded native stages in a clean install, including v1 exact-result regression, v2 regional/project replay, portable scene generation and two actual GUI examples.

## Regional balance: connect settlement briefs without inventing goods
A `wf.region.v1` document describes 2–3 settlements, ordered resources, initial stocks, final demands, simple one-input/one-output recipes with integer batch targets, and routes with length, enabled flag and capacity shared by **all resources and both directions**. This is a small, deterministic design-time balance for one planning period; not a time simulation. The tool reserves local needs, sends surplus along a shortest currently usable road path, serves actual local final demand, and only then converts remaining input into feasible whole recipe batches. Resource order determines shipment priority. The greedy multi-resource allocator is deliberately bounded, not an optimizer; unmet needs and stranded surplus stay explicit.

```
godot --headless --path . --script res://cli.gd -- region res://examples/region.grain.json region-result.json
godot --headless --path . --script res://cli.gd -- validate-region res://examples/region.grain.json region-result.json
godot --headless --path . --script res://cli.gd -- region res://examples/region.closed.json closed-result.json
```
In the example, the field village starts with 18 grain. A road limited to 14 units conveys 14 grain to the mill; seven actual batches produce seven flour, and the second road carries seven flour to town. Seven batches produce fourteen bread. Town uses ten, four remain there and five bread needs in other settlements are unmet because both roads are already full. Disable the mill–town route and seven flour stays at the mill, no bread is produced, all fifteen bread needs remain unmet. No stock, production or capacity is invented. The JSON and human-readable CLI report record exports/imports, recipes, unmet demand, leftovers and shared route use. `validate-region` replays the shipments and independently reconstructs stock, production and capacity accounts. A valid incomplete plan exits 0; invalid data or an inconsistent replay exits 2. See the expected fixtures and [FORMAT.md](FORMAT.md). Local building briefs may inform user-entered regional quantities; the planner does not infer production from building count.

## Integrated regional project: economic targets to local blueprints
`wf.project.v1` combines a regional specification, shared modular catalog and one local planning specification per settlement. Each site defines its grid/mask/seed, area budget, explicit base quotas (such as homes, not inferred people), capacity profiles and local links. Profiles map:
- recipe target/actual batches to capacity per building;
- final demand/actual consumption to service capacity per building;
- explicit provisioning target units to realized imports, exports, opening/remaining stocks or production.

Planned building quota = ceil(target units / unit capacity); actual-use building equivalents = ceil(realized units / unit capacity). Planned buildings do not vanish if a road closes. Actual-use equivalents, idle planned equivalents, shortfall and above-planned capacity are separate report columns, not claims about actual individual worker occupancy. The project generates each existing Functional Brief from the planned quotas, checks its links/footprint/routes, and preserves a blocker if a planned consumer lacks a supplier. A regional deficit can coexist with valid local blueprint layouts; the report distinguishes them.

```
godot --headless --path . --script res://cli.gd -- project res://examples/project.open.json project-report.json
godot --headless --path . --script res://cli.gd -- validate-project res://examples/project.open.json project-report.json
godot --headless --path . --script res://cli.gd -- project-site project-report.json town town-plan.json
godot --headless --path . --script res://cli.gd -- scene town-plan.json 2.0 town.tscn
```
The included open/closed projects plan 10 buildings in each village/hamlet and 14 in town. Closing the road retains these exact three geometries and the three planned bakehouses/two planned markets; realized baking and market-service equivalents become zero, regional bread deficit increases from 5 to 15. This avoids phantom demolition or fabricated delivery. Change a profile's capacity to derive a different quota (e.g. town bakery four target batches per building gives two planned bakeries instead of three). The report can extract each validated plan for use in Godot and capture a TSCN separately.

In the existing GUI choose **Open regional project**, select `examples/project.open.json` (or the closed scenario) and use the site picker near the map. Status distinguishes planned count, operational equivalents and regional unmet demand. **Save project report** stores the replay-verified unified report; map edits are local copies, not edits to the project report. The CLI can audit a report against its actual specification; project-site extraction separately validates local geometry. This remains design-time, not ongoing population/economic simulation.

## Mass-conserving production recipes (0.7)
Optional region format wf.region.v2 keeps every input, main product, coproduct and waste account in integer grams for one named planning interval. Recipes execute only whole batches when **all** required resources are available; missing water, fuel or any other input can stop production. Mass conservation is checked for each batch, each resource ledger, and the whole region. Both directions and all transported goods still share road capacity. Standard region v1 and existing project specifications retain their original semantics and outputs.

Run a neutral three-site example:
```
godot --headless --path . --script res://cli.gd -- region res://examples/region.mass.open.json mass-report.json
godot --headless --path . --script res://cli.gd -- validate-region res://examples/region.mass.open.json mass-report.json
godot --headless --path . --script res://cli.gd -- project res://examples/project.mass.open.json mass-project.json
```

The illustrative field/mill/town example sends 60 g grain to the mill, producing 45 g meal, 12 g bran and 3 g trim. Baking needs meal, water and fuel; only two of three target batches can run, with 40 g bread served, 20 g unmet, and 15 g meal retained. Vapor and spent fuel remain explicit material accounts. Closing the mill-town road stops baking and preserves the same 9/12/15 planned buildings, including three bakehouses; actual-use bakehouse equivalents fall from 2 to 0. These are small made-up planning quantities, not realistic recipe yields or economic policy. The regional total opens at 78 g; open scenario consumes 40 g final food and retains 38 g including coproducts and residue; closed retains all 78 g.

Use the same GUI Open regional project with project.mass.open.json or project.mass.closed.json, or extract a validated plan and export its scene. Mass-region reports have explicit gram/period headers; recipe batch profiles use batches, provisioning/final demand use grams. See FORMAT.md. This is not a material chemistry, time-based production or economic ownership simulator. Greedy resource-priority allocation can strand input when another input is missing; that stock remains visible. No arbitrary mixed-unit conversion.

## Audit an existing metric settlement without rebuilding it (0.8)
Have an existing authored or procedural site? Import the bounded optional wf.metric_site.v1 format: source metres, stable qualified IDs, footprint/reserve polygons, named road nodes and width/centerline, exact source doors and explicit approach paths, desired role counts. The tool reads only the source bytes, never snaps or regenerates its layout. It emits a replayable SHA-256-bound report and optional standalone SVG overlay. Reports distinguish planned role count, declared existing buildings and entry-connected design count; missing target/entry/door/access is unresolved, not guessed. Intersections, reserve/road width conflicts and disconnected approaches are diagnostic rather than automatically fixed.

```
godot --headless --path . --script res://cli.gd -- metric res://examples/metric.existing.json fixed-report.json
godot --headless --path . --script res://cli.gd -- validate-metric res://examples/metric.existing.json fixed-report.json
godot --headless --path . --script res://cli.gd -- metric-preview res://examples/metric.conflicts.json fixed-conflicts.svg
```

The neutral existing example has three declared entry-connected buildings, but the planned home count is two and only one exists. The conflict example has two declared homes, but neither has valid entry-connected geometry; overlapping warehouses also show that a count is not a service proof. SVG uses green for connected designs, amber for unresolved buildings, red for conflicts, and gold door markers. Re-run with a corrected source and a new output filename whenever you want to compare. CLI exits 0 on a well-formed evaluated source even with HOLD/CONFLICT; the JSON status carries the diagnosis. Malformed data or tampered report exits 2. This checks local flat design geometry with explicit tolerances and graph connectivity, not actual terrain elevation, runtime colliders, navmesh, ownership, permission or occupancy. Existing grid and economic workflows remain intact.

0.8 validation on Windows/Godot 4.8: 535/535 unit checks and all 11 bounded native engine stages passed, including independent expected metric diagnostics, exact source hashes, replay, tampered report refusal, SVG output and geometric raster. Open the SVG in a normal browser or compatible SVG viewer; Godot's internal SVG rasterizer displays the geometry but omits text labels. The actual SVG labels were separately checked against the JSON report. The preview is not an in-game UI or physical navigation proof.

### Metric replay precision (0.8.1)
Fixed serialization of fractional metric reports: measurements and original coordinates now use Godot's full-precision JSON writer, so exact validation of an exported report does not lose floating-point digits. Source bytes, hash and strict replay checks are unchanged. Regenerate metric reports that were exported by 0.8 with fractional coordinates or lengths and cannot be replayed. The synthetic metric.fractional.json exercises this case. No new geometry or economic model is introduced.
 Verified on Godot 4.8 Windows: 544/544 unit checks, all eight bounded native stages; the old precision loss is reproduced by the fractional fixture and exact report replay succeeds with the patch. A tiny edited measurement is still rejected.

## Metric entry provenance (0.9)
Optional wf.metric_site.v2 keeps a declared design threshold, a separately declared footprint-boundary door, and an external physical observation reference as **different facts**. A threshold can be off the footprint. An exact source approach from it to a named road can be validated geometrically even if the boundary door is unknown. If the approach is only a geometry candidate, it remains HOLD even when it aligns. A separately declared door must meet the old boundary check; a different threshold/door pair does not imply a connecting path. A provided external observation ID and digest is recorded, not opened or independently verified. The tool never grants physical access, service, property rights or actual operation.

```
godot --headless --path . --script res://cli.gd -- metric res://examples/metric.provenance.json provenance-report.json
godot --headless --path . --script res://cli.gd -- validate-metric res://examples/metric.provenance.json provenance-report.json
godot --headless --path . --script res://cli.gd -- metric-preview res://examples/metric.provenance.json provenance.svg
```

The neutral provenance example has three source thresholds, three geometrically aligned approaches (two with named source road bindings), one separately declared aligned design door, and one illustrative external evidence reference. Zero physical access claims are verified. Gold square: threshold; blue circle: boundary door; green building color: named connected design approach only. Existing wf.metric_site.v1 files and their reports retain their boundary-door contract and exact results; do not automatically promote old source door/threshold fields. Other metric geometry constraints, including simple polygon reserves, explicit road graph and exact IDs, remain unchanged. Unsupported complex source geometry is not flattened.

## Preserve holes and separate reserve parcels (0.10)
Use optional wf.metric_site.v3 to audit an existing layout containing Polygon holes or MultiPolygon reserve components in metres. A reserve can contain deliberate unprotected gaps; those gaps are not filled in or silently unioned. Buildings, road-width corridors and approaches may be geometrically clear wholly in an explicit hole, but any occupied interior intersection or <=5 mm boundary contact is a design conflict. This conservative rule includes tangency; unsupported touching or malformed rings are refused rather than repaired automatically. Physical access and service rights still are not verified.
```
godot --headless --path . --script res://cli.gd -- metric res://examples/metric.complex_reserves.json reserves.json
godot --headless --path . --script res://cli.gd -- validate-metric res://examples/metric.complex_reserves.json reserves.json
godot --headless --path . --script res://cli.gd -- metric-preview res://examples/metric.complex_reserves.json reserves.svg
```
The neutral example contains one reserve with two holes and two additional separate protected components. One building and road lie inside a declared hole, one building in the gap between components. The diagnostic overlay distinguishes reserve area and holes. Parsed design rings are kept separately from a base64 copy of the entire original source file; this preserves every original byte, including fractional coordinate lexemes, even when engine numeric parsing rounds differently. **Do not share reports of private inputs: the v3 JSON report contains the complete original source.** File-backed replay verifies the exact decoded bytes, original SHA-256 and all parsed diagnostics; in-memory analysis with no source bytes is explicitly marked parsed-only. Source cap 2 MiB, v3 report cap 8 MiB; older readers unchanged. No automatic construction, topology repair, permissions or physical proof. Existing v1/v2 outputs keep their original contracts. See FORMAT.md for strict topology limits.

## Local metric audit window (0.11)
The Workbench header's **Metric audit** button opens a read-only inspector. The built-in safe reserves demo loads automatically; choose Open JSON for your own local metric v1, v2 or v3 source. View design geometry, status, errors/HOLD, planned versus existing role counts and distinct threshold/door/approach/physical-evidence status. The map preview shows geometry; text labels/diagnostics are available in the details and saved SVG. Back returns to the unchanged existing grid plan.
Choose Save report or Save SVG and a local filename. Reports use the same strict CLI replay; if the original input changed since opening, reopen it before export. Existing files are never overwritten by this screen. v3 JSON save requires an explicit privacy confirmation because it contains all original source bytes. There is no upload; output is local. Neither this screen nor the report establishes physical access or service.
Reproducible synthetic GUI smoke (no private input): `godot --path . --script res://tests/metric_ui.gd`. Use a normal window for native rendering; the test creates and removes only its own temporary synthetic files by default.

## Author-provided road network lineage (0.12)
Optional wf.metric_site.v4 preserves exact opaque source road/path IDs, original centerlines, explicit source vertex-to-vertex junction declarations, elevation labels and disabled routes. A local stable road ID is an explicit mapping, not a sanitized replacement. Coincident vertices or line intersections are never merged automatically: only authored joins contribute to the design graph; candidates, known different layers and unavailable roads remain unresolved. Segment lineage references original vertex ranges without moving points or creating new geometry. Standalone source paths, including disabled routes, never become graph edges.
Choose **Demo: roads** in Metric Audit to examine a neutral example: one explicitly declared endpoint-to-interior junction, two ambiguous candidates sharing an original vertex, a known different-layer join, a disabled road and disabled standalone path, and an unrelated crossing. Inspect the actual source names and design-only states. CLI:
```
godot --headless --path . --script res://cli.gd -- metric res://examples/metric.road_network.json road-report.json
godot --headless --path . --script res://cli.gd -- validate-metric res://examples/metric.road_network.json road-report.json
godot --headless --path . --script res://cli.gd -- metric-preview res://examples/metric.road_network.json road-overlay.svg
```
v4 reports preserve the complete original source bytes separately from decoded geometry; do not share reports of private inputs. The inspector requires the same raw-source save confirmation. No physical connectivity, automatic repairs, elevation inference, regional access or actual operation. Older v1-v3 inputs/outputs unchanged; see FORMAT.md.

## World Atlas Bridge (0.13)
A first multi-scale bridge from an authored world/region map to the existing regional mass-flow project and local scene exporter. The bounded neutral local atlas includes region polygons/holes, authored settlement points, original route polylines and explicit source-ID mappings to the three existing project sites. An extra settlement/route remains visibly unbound; no guessed graph, recipe, capacity or placement.
```
godot --headless --path . --script res://cli.gd -- atlas res://examples/atlas.local.json atlas-report.json
godot --headless --path . --script res://cli.gd -- validate-atlas res://examples/atlas.local.json atlas-report.json
godot --headless --path . --script res://cli.gd -- atlas-preview res://examples/atlas.local.json atlas.svg
godot --headless --path . --script res://cli.gd -- atlas-site res://examples/atlas.local.json atlas-report.json town town.json
godot --headless --path . --script res://cli.gd -- atlas-site res://examples/atlas.local.json atlas-report.json town town.tscn
```
The selected scene is local; exact author-supplied XZ origin and cell scale are in the atlas report's site_exports manifest. It is not silently positioned in a full continent or a final game scene. The bridge reuses the actual existing project solver: v2 remains at 2-3 sites and at most three regional routes; opt-in v3 below supports larger explicit graphs. It is not a new macro simulator.
Explicit local projected XZ/metres is required for planning. A standard RFC 7946 GeoJSON is longitude/latitude in degrees (see https://www.rfc-editor.org/rfc/rfc7946.html#section-4). Try the separate examples/atlas.geojson: it reports CRS HOLD and a schematic inventory; **no coordinate conversion, metric distance or project activation**. Supply a deliberately projected local game-world source with an explicit frame and mappings; the tool does not guess scale. Missing/candidate/mismatched IDs, endpoints, state, capacity, period, or abstract travel cost block the mapped project rather than alter declared data. Original source bytes are distinct from decoded geometry and included in the atlas JSON report. **Do not share reports of private sources.** Local outputs only; no actual service/rights or terrain generation is implied.
Historical 0.13 roadmap: terrain-constrained candidates and explicit profile/atlas integration were implemented in 0.17–0.22 below. Wider author locks, richer geography and multi-scale production remain future work; earlier workflows remain available.


## Larger regional networks (0.14)

Opt-in wf.region.v3 supports 2–16 sites and up to 48 explicit bidirectional routes. Grams, whole multi-input recipes and shared route capacities remain; the new deterministic residual shortest-path search can use up to 15 hops. It reroutes only along declared enabled edges, protects actual mass ledgers, and rejects a different feasible shipment ordering at validation. No global optimization or actual transit simulation. Existing v1/v2 documents and outputs are unchanged.

The neutral five-site valley demonstrates a supply hamlet, field village, mill, bakehouse village and market town. Their routes and stocks are explicit: two bottlenecks leave 25g bread demand unmet despite an alternate path. Closing the supply-to-bakehouse route causes zero modeled bread output but the planned bakehouse premises remain. The separate 16-site max-boundary graph uses 48 declared edges (32 disabled); 60g travels through 15 consecutive links, 40g through a longer explicit route, and reverse freight remains unmet once the shared capacities are spent.

```
godot --headless --path . --script res://cli.gd -- region res://examples/region.scalable.five.json five.json
godot --headless --path . --script res://cli.gd -- validate-region res://examples/region.scalable.five.json five.json
godot --headless --path . --script res://cli.gd -- region res://examples/region.scalable.sixteen.json stress.json
godot --headless --path . --script res://cli.gd -- atlas res://examples/atlas.scalable.five.json five-atlas.json
godot --headless --path . --script res://cli.gd -- atlas-preview res://examples/atlas.scalable.five.json five-atlas.svg
godot --headless --path . --script res://cli.gd -- atlas-site res://examples/atlas.scalable.five.json five-atlas.json bakery bakery.tscn
```

All five author-mapped sites use the existing local functional plans; the scalable graph stress scenario is not a claim of a fully generated game world. Raw-source privacy, local scene placement and explicit CRS requirements are unchanged. Larger project layouts are still subject to existing report/geometry bounds.


## Reusable game/era profiles (0.15)

Profiles are editable data: resource order, catalog and settlement archetypes with conserved recipe definitions, capacity roles and links. A scenario gives each site an archetype, its **explicit** opening stock, demand, whole-batch targets, planned provisioning, building counts, seed/grid, and authored routes. Zero has to be explicit for required quantity fields. Unknown/missing targets, units or IDs refuse rather than invent supply. A different scenario can reuse an archetype multiple times. The compiler creates the existing ordinary `wf.project.v1` specification; solving and scene export use existing commands.

Two neutral examples: fantasy trade (the previously verified five-site project reproduced exactly) and survival supply (a different resource/kit vocabulary and three-site example). The survival mass flow is an illustrative math model, **not real safe-water treatment or chemistry**. In one named period it serves 40/60 modeled grams, with 20 unmet and planned premises separate from actual use. The same compile code handles both; no hardcoded genre mode or finished assets.

```
godot --headless --path . --script res://cli.gd -- profile-compile res://examples/profile.fantasy.json res://examples/profile.fantasy.scenario.json fantasy-project.json
godot --headless --path . --script res://cli.gd -- validate-profile res://examples/profile.fantasy.json res://examples/profile.fantasy.scenario.json fantasy-project.json
godot --headless --path . --script res://cli.gd -- profile-compile res://examples/profile.survival.json res://examples/profile.survival.scenario.json survival-project.json
godot --headless --path . --script res://cli.gd -- project survival-project.json survival-report.json
godot --headless --path . --script res://cli.gd -- validate-project survival-project.json survival-report.json
godot --headless --path . --script res://cli.gd -- project-site survival-report.json station station.json
godot --headless --path . --script res://cli.gd -- scene station.json 2.0 station.tscn
```

Edit target amounts and kit capacities in the source data, then compile to a new local JSON and solve. For an atlas, bind actual authored source points and routes as before; the profile itself creates no world coordinates. See FORMAT.md for the strict schema and current common-unit limits. This milestone was initially CLI-first; see World Studio and Author Design below.


## Portable world data bundle (0.16)

Export a strict authored-metre atlas into an ordinary folder of neutral JSON/CSV and a SHA manifest. This is a source-derived design handoff; no original source bytes or arbitrary source properties are copied, **but names, planned geometry and coordinates may still be sensitive**. The manifest is a content checksum, not a signature. With original source/report the native validator recomputes the exact exported bytes.

```
godot --headless --path . --script res://cli.gd -- atlas res://examples/atlas.scalable.five.json region-report.json
godot --headless --path . --script res://cli.gd -- bundle-export res://examples/atlas.scalable.five.json region-report.json valley-bundle
godot --headless --path . --script res://cli.gd -- validate-bundle res://examples/atlas.scalable.five.json region-report.json valley-bundle
python tools/read_bundle.py valley-bundle
godot --headless --path . --script res://cli.gd -- scene valley-bundle/site_bakery.json 2.0 bakery-blockout.tscn
```

Use a **new folder** in an existing parent. Manifest lists `world.json` with author frame/features, declared graph, actual modeled balances and site status, `placements.csv` with local anchor/design door marker and derived world XZ, and ordinary `site_<id>.json` plans. The neutral five-site proof includes 42 placement rows. Global marker coordinates are author-provided origin + local offset; never physical doorway proof or terrain elevation. Overlapping rectangular extents or out-of-frame positions leave world coordinates blank and retain the local plan; a blocked layout retains explicit site status instead of an invented scene. No CRS conversion or world Y is supplied.

The standalone Python consumer needs no Godot; it checks file hashes and the portable geometry/marker arithmetic. Existing Godot blockout path uses the bundled plan; other engine plugins, whole-world terrain and finished graphics are not claimed. See FORMAT.md. This historical milestone was CLI-first; see later Studio workflow.

Atlas replay uses exact original source evidence. For file-backed reports, an engine JSON decoder's differing representable derived value is accepted only when the supplied parsed data matches those file bytes and the actual entire report file exactly equals freshly regenerated canonical bytes; there is no numeric tolerance.


## Seeded geography: terrain, biomes and drainage (0.17)

The first original terrain generator creates a heightfield from user-selected integer seed, sample dimensions/spacing, landform bias, relief, sea threshold, warmth/wetness indices, river catchment threshold and optional exact authored height locks. Continent and archipelago are actual distinct shape inputs, not static maps or guaranteed island counts. Re-running the same source recreates identical arrays, SVG and portable height mesh. Land/water and schematic biomes are derived from elevations and parameters. Rivers follow strictly lower adjacent samples, preserving all abstract contributing land sample counts, with internal closed sinks retained. This is an original **design-time schematic**, not real climate, water volume, playable map or automatic settlement creation.

```
godot --headless --path . --script res://cli.gd -- terrain-generate res://examples/terrain.continent.json continent.json
godot --headless --path . --script res://cli.gd -- terrain-preview res://examples/terrain.continent.json continent.svg
godot --headless --path . --script res://cli.gd -- validate-terrain res://examples/terrain.continent.json continent.json
godot --headless --path . --script res://cli.gd -- terrain-mesh res://examples/terrain.continent.json continent.json continent.obj
python tools/read_terrain.py continent.json continent.obj
godot --headless --path . --script res://cli.gd -- terrain-generate res://examples/terrain.islands.json islands.json
godot --headless --path . --script res://cli.gd -- terrain-preview res://examples/terrain.islands.json islands.svg
```

Example maps 96×64 samples (250m spacing) intentionally contrast one large connected cooler continent and a warmer archipelago generated from five bias centers. The actual number of separated land masses is measured, not injected. Explicit height locks stay exact when seed changes; hydrology and biomes update from the new terrain. SVG depicts colored actual samples, coastline, derived drainage and locks; the neutral OBJ is only a sampled elevation mesh (no water surface, trees, buildings, road generation or finished terrain materials). Independent standard-library consumer verifies geometry and drainage consistency. See FORMAT.md for editable fields and bounds. This historical milestone was CLI-first; see later Studio workflow.

Godot precision note: for exact large-world sample coordinates enable **Force Disable Mesh Compression** in OBJ Import settings and reimport ([official ResourceImporterOBJ reference](https://docs.godotengine.org/en/stable/classes/class_resourceimporterobj.html#class-resourceimporterobj-property-force-disable-mesh-compression)). Default compressed import in our 23.75×15.75 km example retained topology but introduced sub-metre vertex quantization; configured uncompressed import preserved every original integer-metre position and face exactly. The neutral OBJ itself was unchanged.


## Terrain-aware settlement candidates (0.18)

Select desired role counts and location constraints instead of randomly scattering buildings across terrain. The previous actual seed terrain is replayed before evaluating complete sample pads: allowed land biomes, elevation, cardinal slope, optional proximity to sea/derived river segments, minimum separation and non-overlap. Suitable pads are ranked deterministically. An in-grid authored lock stays exactly where provided, even when unsuitable; held or impossible slots are explicit with no invented coordinates. No terrain alteration, road, stock, resource right or operating settlement is fabricated. These are **candidates**, not approved or built cities.

```
godot --headless --path . --script res://cli.gd -- terrain-generate res://examples/terrain.continent.json continent.json
godot --headless --path . --script res://cli.gd -- site-generate res://examples/terrain.continent.json continent.json res://examples/siting.continent.json sites.json
godot --headless --path . --script res://cli.gd -- validate-sites res://examples/terrain.continent.json continent.json res://examples/siting.continent.json sites.json
godot --headless --path . --script res://cli.gd -- site-preview res://examples/terrain.continent.json continent.json res://examples/siting.continent.json sites.svg
godot --headless --path . --script res://cli.gd -- site-atlas res://examples/terrain.continent.json continent.json res://examples/siting.continent.json sites.json candidate-atlas.json
godot --headless --path . --script res://cli.gd -- atlas candidate-atlas.json candidate-inventory.json
```

Try the matching terrain.islands.json / siting.islands.json as a distinct survival-role example: an authored site deliberately locked on unsuitable water stays HOLD, and a second unplaceable site has no point at all. The continent example produces five suitable candidate slots, one pinned author location, matching existing neutral fantasy role IDs. Site locations are local metre grid samples, not build-ready foundations. Optional display_min_catchment declutters the preview without changing drainage data or water proximity. The generated atlas scaffold has points only, project null and no site/road bindings. To activate the existing profile/economy workflow, the author still provides the actual stocks, intended role instances and explicit economic links. Terrain-aware road candidates and integrated workbench are planned next; no new GUI.


## Terrain-aware corridor candidates (0.19)

After the previous terrain and siting commands have created the exact continent.json and sites.json, name the desired endpoint slot pairs and explicit per-land-biome crossing costs, maximum cardinal grade and drainage policy. A deterministic shortest-path search over land samples respects the full pads of all unrelated placed/locked sites. It first requires a path free of contact with the original derived drainage segments' endpoints; REVIEW allows a fallback path with such contact **only as HOLD** for explicit crossing review. BLOCK refuses these paths outright. Neither mode changes terrain or constructs bridges. The calculated length is horizontal grid metres; the abstract score is the sum of the two biome weights per cardinal edge, not time, transport capacity or cost in money.

```
godot --headless --path . --script res://cli.gd -- corridor-generate res://examples/terrain.continent.json continent.json res://examples/siting.continent.json sites.json res://examples/corridor.continent.json corridors.json
godot --headless --path . --script res://cli.gd -- validate-corridors res://examples/terrain.continent.json continent.json res://examples/siting.continent.json sites.json res://examples/corridor.continent.json corridors.json
godot --headless --path . --script res://cli.gd -- corridor-preview res://examples/terrain.continent.json continent.json res://examples/siting.continent.json sites.json res://examples/corridor.continent.json corridors.svg
godot --headless --path . --script res://cli.gd -- corridor-atlas res://examples/terrain.continent.json continent.json res://examples/siting.continent.json sites.json res://examples/corridor.continent.json corridors.json corridor-atlas.json
godot --headless --path . --script res://cli.gd -- atlas corridor-atlas.json corridor-inventory.json
```


The continent example finds four sample-level geometry candidates and one held 20 km path with four drainage-contact samples. The mill remains disconnected in the candidate graph. In the islands example, only one requested route is a geometry candidate, one is disconnected and two have unavailable endpoint slots. No route is invented across sea. Explicit requested pairs only; shared samples between paths are marked HOLD, not automatically connected intersections. The report and SVG are reproducible; the scaffold contains actual generated points and available/held path LineStrings, no invented road bindings or project. Inspect and author the next profile/stock/transport decisions separately. This is not physical route clearance or a construction/navmesh simulation. New local files only; the 0.20 Studio adds GUI access. See FORMAT.md.


## World Studio: authoring workspace (0.20)

Open the ordinary World Forge workbench and choose **World studio** in the header. Pick Continent or Islands, edit seed, terrain form/size/spacing, relief, sea level, climate indices, drainage threshold and road constraints, then **Generate world**. The three stage views show the actual enlarged terrain, numbered site markers and corridor candidates with matching endpoint numbers and measured counts/HOLD reasons below. Studio uses the available wide window while preserving proportions and restores the previous aspect on return. The original settlement workbench remains independent. Use **All parameters JSON** to edit the complete preset including role counts, pad/spacing constraints, authored locks and endpoint pairs. Open/Save preset use user-selected local JSON; advanced edits are validated before adoption. Parameter changes clear the old preview and disable save/export until generation succeeds.

**Export folder** asks for the name of a new folder (in an existing parent), not an existing directory. It writes the canonical preset, exact terrain/site/corridor reports, actual previews, neutral OBJ, candidate atlas and final checksummed manifest. **Validate folder** replays the current preset and compares every byte and file name. No overwrite, no external uploads, no economic/physical approval. The folder contains the full authoring preset and derived names/coordinates; do not share private input accidentally. Terrain OBJ precision notes from 0.17 still apply.

Equivalent headless workflow:

```
godot --headless --path . --script res://cli.gd -- world-build res://examples/world.continent.json generated-continent
godot --headless --path . --script res://cli.gd -- validate-world res://examples/world.continent.json generated-continent
godot --headless --path . --script res://cli.gd -- atlas generated-continent/candidate-atlas.json candidate-inventory.json
```

The generated atlas has no site/route bindings or project. Explicit candidate adoption and separately supplied profile and transport data are required before economics can run; the existing profile/atlas workflows remain available. The workspace currently generates macrogeography, candidate pads and routes; it does not produce a final playable world or actual buildings across the terrain.


## Author-approved design adoption (0.21)

The generated Studio candidate map is not an approved project. You can now explicitly select suitable site slots and dry geometric corridor pairs into a new authored design atlas. Use a complete named profile and scenario: stock, demand, production targets, transport capacity and abstract economic cost must be supplied by the author. The candidate preset and two reports are pinned by SHA-256 so a changed seed or constraint requires a new declaration.

```
godot --headless --path . --script res://cli.gd -- adoption-template res://examples/world.islands.json my-approval-template.json
godot --headless --path . --script res://cli.gd -- world-adopt res://examples/world.islands.json res://examples/adoption.islands.json adopted-island
godot --headless --path . --script res://cli.gd -- validate-adoption res://examples/world.islands.json res://examples/adoption.islands.json adopted-island
godot --headless --path . --script res://cli.gd -- validate-bundle adopted-island/declared-atlas.json adopted-island/atlas-report.json adopted-island/bundle
godot --headless --path . --script res://cli.gd -- scene adopted-island/bundle/site_station.json 2.0 station-blockout.tscn
```

The template contains source digests, null profile/scenario and empty approval lists: it is not an approval. Copy and explicitly fill the required fields, using the Studio export's site and corridor IDs. The neutral island declaration accepts three suitable pads and the one dry source-to-station sample path. Held, absent, drainage-contact and unavailable paths cannot be adopted. No new economic edge is inferred; the camp's missing route remains absent. In the illustrative period, author-supplied 60 g raw stock and 10 g media yield two batches, 40 g filtered output and 10 g spent media; the disconnected camp has 60 g unmet demand. An explicit disabled-supply example keeps the path geometry and plans but makes no transfer or output. These tiny gram values demonstrate design accounting only, not real survival kinetics or water treatment.

All accepted local layout extents must fit their candidate sample pad (origin policy explicitly selected, integer millimetre scale). Selected corridor paths sharing a nonendpoint sample with another selected route are refused pending an authored topology/capacity model. New declared atlas source preserves lineage; no original candidate geometry or source is modified. New folder contains complete declaration, candidate/declared atlases, strict atlas report, approval report, and validated portable bundle including actual site plans, JSON/CSV. The atlas report includes exact declared-source bytes and author data; **keep private inputs private**. No physical right, route construction, automatic authority or economic quantity is inferred. See FORMAT.md. This 0.21 workflow was initially CLI-based; version 0.22 adds a native user-facing design menu below.


## Author design in World Studio (0.22)

The **Design** menu now exposes the existing strict 0.21 author workflow: save a new empty digest-pinned approval template, open an explicit local declaration, load the neutral enabled/disabled island examples, export the valid design to a new folder, validate an export or clear the declaration. The Design view shows the unchanged candidate terrain map under the author's selected sample positions, teal rings/paths for design declarations and gray for disabled paths, plus actual model counts, demand shortfall and route usage. Unbound/HOLD candidates remain visible.

The complete author data remains explicit JSON; there is no automatic stock, capacity or route approval and no profile form that invents defaults. A structurally valid design with modeled unmet demand remains HOLD but can be exported truthfully. Any world parameter or preset change, or rejected declaration, immediately invalidates the author data and export actions; the original candidate map isn't altered. An explicit local privacy confirmation is required before the author-design export dialog. GUI outputs use the unchanged core and are exactly the file-based declaration workflow described above.


## Optional organic terrain (0.23)

The **Organic** menu opens three complete neutral world presets: a continent, an archipelago and a different continent seed. **Algorithm** explicitly selects Classic v1 or Organic v2. Existing classic seeds retain their exact prior results; no project migrates automatically. Four v2 controls tune domain warping, finer shoreline detail, ridge amplitude and island-radius variation (island spread applies only to archipelago). These create actual seeded geometry in the height array/OBJ, not a texture or concept image. Existing authored height locks override the same samples; held site requests and routes remain honest.

Organic geography combines asymmetric oriented lobe biases, seeded best-candidate archipelago centers, coast-weighted noise and elongated coherent ridge bands. The map adds slope-derived hillshade and shoreline contrast only as presentation. No elevation is changed for display. The result exposes measured cardinal shoreline edge counts and descending connected-component sample sizes: actual island count can differ from the bias count. The existing full downhill runoff graph, schematic biome model and site/corridor constraints still apply. Shapes are stylized at the selected grid resolution; this is not erosion, geologic tectonics, realistic climate, physical roads or a playable environment.

From the project folder:
```
godot --headless --path . --script res://cli.gd -- world-build res://examples/world.organic.continent.json organic-continent
godot --headless --path . --script res://cli.gd -- validate-world res://examples/world.organic.continent.json organic-continent
python tools/read_terrain.py organic-continent/terrain.json organic-continent/terrain.obj
```

Use the same workflow for `world.organic.islands.json` and `world.organic.alternate.json`. The output retains the complete source parameters and derived local coordinates, including author locks. Keep private source private. To run the native Studio regression after importing the project, use `godot --headless --path . --script res://tests/organic_ui.gd`. This is a design-time procedural heightfield, not a final art asset. For exact local metre import into Godot, disable mesh compression in the OBJ Import panel as described in the terrain section.


## Cartographic view (0.24)

In World Studio select **Cartographic** instead of Grid. This changes the presentation only. Each exported OBJ triangle is clipped at the real sea level using rational linear interpolation of its original vertex heights. 200 m contour lines follow the same triangles; saddle cases follow the OBJ's actual diagonal rather than an invented connection. Elevation tint and derived slope shading improve the map's legibility; select Grid for the original schematic biome raster and exact previous preview. No additional terrain samples or geographic edits are created. The half-cell margin outside sample centers is not modeled.

Terrain, Sites and Corridors display the cartographic base at the same sample coordinates. Candidate site and route markers do not move; the existing graph, full drainage and HOLD outcomes are unchanged. Design can use the presentation layer without changing its author declaration. **Map SVG** saves the currently selected candidate-stage style to a new local path; disabled in Design because an approved overlay is not part of the candidate SVG. This is separate from the unchanged ten-file world export and its exact validation. Invalid/stale source or style cannot write a map.

CLI:
```
godot --headless --path . --script res://cli.gd -- world-map res://examples/world.organic.continent.json terrain cartographic terrain-map.svg
python tools/read_cartography.py organic-continent/terrain.json terrain-map.svg
```

First create the matching terrain report with the existing world-build example above. world-map PRESET terrain|sites|corridors grid|cartographic OUTPUT.svg replays the explicit source; new SVG only. The independent consumer verifies the clipped base polygon/coast/contour geometry at the published 0.001 SVG pixel precision; it does not verify color, physical accessibility or other overlays. The source remains the same integer heightfield and exact OBJ, not the illustrated SVG. It is not a high-resolution terrain generator, hydraulic model or source anonymizer. Its normal runoff graph can retain closed sinks; later hydrology work requires explicit algorithms rather than cosmetic river painting.


## Structured site and route requirements (0.25)

In World Studio open **Site & route requirements**. Edit the existing source without writing JSON: three localized tabs expose role IDs, counts, suitable land biomes, pad radius, slope, elevation, explicit water proximity and distance, site seed, spacing and profile ID; authored slot locks with exact X/Z sample coordinates; route IDs, pairs of declared slots and land-biome costs (integer 1–1000 or blocked). Existing terrain and road controls remain in Studio; All parameters JSON remains available.

A new role is blank and invalid until completed, or explicitly cloned from selected constraints with new ID/count required. New locks and route pairs have blank/sentinel fields until explicitly completed. For an existing visible candidate, Copy current candidate coordinates copies only its current source sample into the lock draft; it does not confirm suitability and never relocates a lock automatically. If a role/count change leaves dangling locks or route endpoints, the references remain visible as missing. Remove or correct them explicitly. The existing validators reject invalid or duplicate IDs, unavailable endpoints, invalid costs and other schema violations.

All changes are made to a separate draft. Apply and build invokes the same strict World Studio source generator; only a successful current validation replaces the previous source/map. A refusal stays in the editor with the error and previous accepted map unchanged. Cancel discards the draft. An unchanged successful Apply retains the existing author declaration; a changed source requires fresh approval. Save the accepted old-schema preset and validate the normal world export as before. No automatic production, capacity, physical rights or route approval. This adds no new data schema.

Adjacent native map numbers use deterministic presentation-only callouts with leaders to their exact source sample centers. The existing SVG data/marker positions are not moved; the editor and map remain local.


## Hydrology design analysis (0.26)

Choose **Hydrology** in World Studio for optional analysis of the exact current terrain. The original strict-downhill drainage graph, heights, locks, OBJ, site and corridor outcomes remain unchanged. The original source's contributors are separated into those terminating in boundary-connected below-sea samples, enclosed below-sea samples or dry interior sinks. This clarifies where the original coarse grid's sink/sea accounting ends; none is a measured water supply.

A deterministic minimax flood seeded only from cardinal-connected below-sea samples touching the boundary derives a hypothetical spill surface and an acyclic overflow graph. It reports potential contributors requiring a fill gap or non-downhill path, land depression groups at a shared spill elevation, gap depths and closed/no-outlet domains. No ocean is invented for isolated below-sea samples; all-land maps are explicitly HOLD_NO_OCEAN_OUTLET. Land sample counts conserve, not water volume. A downstream segment carrying conditional contributors remains conditional even if that local edge is downhill. Potential paths can differ from the original source graph; they are not actual rivers or an automatic terrain correction.

Grid/cartographic hydrology maps show the original graph (blue), downhill-only potential (green), conditional overflow (dashed amber), land fill-gap samples (amber), enclosed below-sea samples (violet), and original dry sinks (red rings). Map fill gaps are elevation differences, not water depth, volume or planned lakes. Save a separate local **Hydro JSON** or **Map SVG** with the current validated source. The optional report and map are not part of the unchanged ten-file world export and cannot grant service/access, supply water, change candidate water proximity or edit author design declarations.

CLI:
```
godot --headless --path . --script res://cli.gd -- world-hydrology res://examples/world.organic.continent.json continent-hydrology.json
godot --headless --path . --script res://cli.gd -- validate-hydrology res://examples/world.organic.continent.json continent-hydrology.json
godot --headless --path . --script res://cli.gd -- world-hydrology-map res://examples/world.organic.continent.json cartographic continent-hydrology.svg
python tools/read_hydrology.py organic-continent/terrain.json continent-hydrology.json
```

First obtain the matching exact terrain.json with world-build. The independent consumer checks source bytes, strict downhill classification, minimax surface, predecessor order, counts and basin rows. It does not model rainfall, erosion, discharge, infiltration, aquifers, navigability or physical water service. Reports retain local source frame and derived sample positions, so keep private data private.
