# World Forge — plan connected game worlds

World Forge is a free, open-source workbench for game developers.
Create the landscape, find settlement sites, plan supply routes and turn a settlement's needs into a building layout.
The same inputs reproduce the same design; missing resources and impossible layouts stay visible instead of being invented.

**MIT · English / Russian · local-first, no account required** | [Русская версия](README.ru.md)

- [Download the Windows portable preview (0.31)](https://github.com/REPLASER/world-forge/releases/download/v0.31.0-preview/WorldForge-0.31.0-dev-Windows-x86_64.zip) — no separate Godot editor, unsigned.
- [Download the current editable source (0.34)](https://github.com/REPLASER/world-forge/releases/download/v0.34.0-preview/WorldForge-0.34-REPLASER-local-release.zip) — open in Godot 4.8.
- [Actual screenshot: settlement and parcel preview, 0.33 source](https://github.com/REPLASER/world-forge/releases/download/v0.33.0-preview/parcel_on_ru_1140.png) — green areas are proposed extensions, hatching is reserved land, H means no proposal.

It is a **design-time tool**, not a game engine, finished 3D level or resident simulation.

## What can I make?

| What you need | What World Forge produces |
|---|---|
| A continent or islands | Repeatable terrain, schematic biomes and drainage, terrain-aware site and route candidates |
| A region with supply and demand | Author-defined resources, recipes and route limits; calculated flows and unmet demand |
| A village or town | Local plans with building roles, street links, entrances and reserved space for future development |
| Something to use in a game project | Portable JSON/CSV/OBJ and ordinary Godot scene blockouts (TSCN) |

These are design models. The tool does not confirm land rights, physical accessibility, roads, water availability or finished artwork.

## 1. Start the program

**Windows, easiest way:** extract the entire 0.31 ZIP into one folder and open WorldForge.exe with its PCK and companion files beside it.
This is an unsigned development preview. Verify the known file using the [release notes and checksum](https://github.com/REPLASER/world-forge/releases/tag/v0.31.0-preview); do not disable security protections.

**Source, newer features:** extract the 0.34 source ZIP to a writable folder; install the standard [Godot 4.8](https://godotengine.org/download/archive/4.8-stable/) (no .NET needed).
In Godot Project Manager choose Import, select project.godot, open it and press F5.
Or run `godot --path .` from the extracted project folder.

The verified portable preview is still 0.31. The 0.34 source opens on a new start screen: **Try an example**, **Create a world** or **Open a project**. It includes the simpler layout editor, parcel preview and reopening a complete accepted design folder. No 0.34 Windows portable build is claimed here.

## 2. Try a settlement first

1. On the start screen choose **Try it** under **Try an example**. A neutral layout contains 16 buildings and 15 declared functional links.
2. Click a building to inspect its kit, rotation and entrance. Try **Other example** to compare layouts.
3. Change the allowed dimensions/count and press **Rebuild layout**. Reserved cells are protected; a rejected edit leaves the plan intact. A functional brief may fix its building count.
4. Try **Reserve space** and select a building to reveal available edits. Switch on **Plot extensions** to inspect possible extensions; switch it off to remove the sketch. It never changes the plan.
5. Use **Save layout…** to save a new local JSON file. **Home → Open a project → Settlement plan (.json)** reopens a file; **Data & validation** also provides the existing plan, catalog and regional tools. Home keeps the current layout in this session; choosing **Continue layout** does not reload it. No coding is needed.

## 3. Try a whole region

1. On the start screen choose **Create world**, or choose **World studio** from a layout, select classic **Islands**, and inspect the Terrain, Sites and Corridors views.
2. Under **Design** select **Demo: islands, enabled**, then compare **Demo: islands, disabled**. Watch unmet demand change when a route is not available. This is a synthetic design example, not actual travel or production.
3. Use **Design → Export design folder** and choose a new folder. **Validate design folder** checks the accepted design. **World export** is separate: it exports terrain and candidate geography.
4. For your own world, use **Design → Quick start: profile to design**. Define a profile/scenario, explicitly choose suitable sites and routes, and validate before export. Nothing is approved or given stock automatically.
5. To resume a complete accepted folder, choose **Home → Open a project → Saved world design folder**, or **Design → Open saved design folder** inside World Studio. The folder is verified and previewed before explicit replacement; Cancel keeps your current workspace. A regional project brief (.json) is a separate input type.

Keep private terrain/coordinates and other author data private. Exports are local and preserve design provenance.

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
The 0.34 source passed Windows native and headless startup checks (75 and 64 assertions) and reuses the unchanged 0.34 first-pass regression evidence: core 998, parcel 57, resume 35, property probe 11. The final UI candidate has 11 real Windows captures; the 0.34 Linux GUI, macOS, mobile and web are not claimed tested. The portable Windows binary is specifically 0.31. Linux headless CI evidence for earlier 0.33 is separate; see the 0.34 release workflow for its current status.

Found a problem? Please include the version, OS, the smallest reproducible example and expected/observed behavior. Do not post private project data.

Previous deep links: old README headings are retained in [the full guide](GUIDE_HISTORY_EN.md), in the same order. Move an old fragment to that file, or use the [unchanged 0.33 README at its release tag](https://github.com/REPLASER/world-forge/blob/v0.33.0-preview/README.md).

## License

[MIT](LICENSE). The bundled examples are synthetic and the Godot engine is separately licensed.
