# Contributing to World Forge

World Forge is an MIT-licensed, deterministic world-design workbench for Godot. Contributions that make the tool easier to reproduce, understand, and integrate are welcome.

## Get running

Use the standard (non-.NET) [Godot 4.8 stable](https://godotengine.org/download/archive/4.8-stable/) executable. Clone the repository or download its source, open a terminal in the folder containing `project.godot`, and run:

```sh
godot --version
godot --headless --path . --script res://tests/run.gd
godot --headless --path . --script res://tests/start_ui.gd
godot --headless --path . --script res://tests/parcel_properties.gd
godot --path .
```

Replace `godot` with the absolute path to your installed executable if needed. On Windows, the console executable is useful for reading test output. In PowerShell, use the call operator (`&`) before a quoted executable path. No plugins, .NET, third-party assets, or paid services are required. The accepted 0.33 core baseline is 998/998 checks. The default startup is tested separately from the legacy Workbench scene. The unit runner prints its check count and exits nonzero on failure.

## Reproduce the CLI examples

Choose a writable scratch directory; output paths must be new files. The commands below assume that directory is named `repro` inside your current checkout. Create it once before running these examples. Do not commit this directory.

```sh
mkdir repro
godot --headless --path . --script res://cli.gd -- region res://examples/region.grain.json repro/region-open.json
godot --headless --path . --script res://cli.gd -- validate-region res://examples/region.grain.json repro/region-open.json
godot --headless --path . --script res://cli.gd -- region res://examples/region.closed.json repro/region-closed.json
godot --headless --path . --script res://cli.gd -- validate-region res://examples/region.closed.json repro/region-closed.json
godot --headless --path . --script res://cli.gd -- project res://examples/project.open.json repro/project-open.json
godot --headless --path . --script res://cli.gd -- validate-project res://examples/project.open.json repro/project-open.json
godot --headless --path . --script res://cli.gd -- project res://examples/project.closed.json repro/project-closed.json
godot --headless --path . --script res://cli.gd -- validate-project res://examples/project.closed.json repro/project-closed.json
godot --headless --path . --script res://cli.gd -- project-site repro/project-open.json town repro/town.json
godot --headless --path . --script res://cli.gd -- validate repro/town.json
godot --headless --path . --script res://cli.gd -- scene repro/town.json 2.0 repro/town.tscn
```

Use [FORMAT.md](FORMAT.md) for the input and output contracts. A consistent report may describe unmet demand and still be successful; invalid inputs and inconsistent reports exit with code 2. Compare generated JSON to the corresponding reference files in `examples/` structurally, not by line endings. The TSCN export is a neutral blockout, not a finished or playable level.

## Report a problem

Search existing issues first. Include:

- World Forge release or commit ID, Godot version, operating system, and whether the problem occurs in the UI or CLI.
- Smallest shareable input (synthetic JSON, seed, grid size and mask), exact commands or UI steps, expected and observed behavior.
- Relevant log lines and exit code; for a graphical issue, an illustrative screenshot if possible.

Remove personal information, absolute private paths, secret keys, and assets you cannot redistribute. If the bug depends on a private project, try to reproduce it with the included synthetic catalog.

## Submit a change

1. Fork the repository and create a focused branch; open an issue first for big changes to a file format, algorithm, or feature scope.
2. Make the smallest change that addresses the issue. Keep the public input/output contracts and deterministic placement behavior unless the change deliberately documents a new version.
3. Add a regression check to `tests/run.gd` or a minimal synthetic example when appropriate. Run the unit checks and relevant commands above; for UI changes, verify the changed interaction in Godot. Report which platforms were actually checked.
4. Open a pull request describing the problem, intended behavior, tests run and any limits. If the expected regional or project result changes, explain the reason and update the corresponding reference fixture in the same PR.

Keep generated cache/output, bundled engine binaries, large artwork and third-party data out of the repository. Only submit code or assets you have the right to contribute under this project's [MIT License](LICENSE); preserve attribution and applicable notices.

The project is a development preview; a valid layout or resource plan is not proof of physical playability or a runtime economic simulation. Contributions should preserve that distinction.
