# World Forge · settlement workbench
**Version 0.3 (development preview). MIT licensed.** [Русская инструкция](README.ru.md)

Generate small, replayable, editable-by-data settlement plans in Godot. This is a layout tool with neutral 3D blockout export: it does not build a continent, simulate residents, generate finished art or claim that a grid plan is a physically playable scene. The demo uses five synthetic kits, colored cells and no downloaded assets.

## Install locally
Use [Godot 4.8](https://godotengine.org/download/archive/) (the standard build; .NET is not required). Extract the folder to a writable location. In Godot Project Manager choose Import, select `project.godot`, open the project, and press **F5**. No editor plugins, accounts or asset downloads are needed. Command-line alternative from the same folder: `godot --path .`.

Verified on Windows with Godot 4.8 stable / Compatibility rendering. The project uses standard cross-platform Godot APIs, but Linux, macOS, mobile and web export have not been tested. This is source, not an installer or bundled executable.

## Use it
1. Run the project as above.
2. Start with seed **42**, 28 × 18, target **25**, with a small reserved woodlot. Press **EN** for English. Gold marks show the public door of each building. Click a building for kit, rotation, variant and door position.
3. Change the site size/count and choose **Rebuild plan**. **Next seed** produces a different street layout. If fewer kits fit, the workbench shows the actual count instead of inserting blocked buildings.
4. Switch on **Reserve brush** and drag over empty cells to protect land. A stroke starting on a reserved cell erases reserve instead. Existing roads and buildings cannot be covered; rejected edits leave the layout untouched. **Rebuild plan** asks before replacing the current layout, keeps the mask and routes streets around it. Resize only into dimensions containing the existing mask, or clear the mask first.
5. Switch the brush off, select a building, and replace the kit (same doorway and world-facing direction), rotate 90 degrees or remove it. If a new footprint intersects another building or mask, or its door does not reach a street, the edit is rejected. **Undo** restores the previous plan. **Other example** opens a second synthetic layout with a wetland reserve; the examples are generic masks, not simulated terrain.
6. **Save plan JSON** exports a portable snapshot including its catalog. **Open plan** verifies it before replacing the view. **Open catalog** accepts a custom kit library, then regenerates with the current parameters. No account, internet access, plugin, Python, textures or editor import scripts are required.

## Build integration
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
