# Publishing to Wally

How Faye is published, written so the same steps work for any other Wally package.

## The two rules

1. **Always isolate.** Never publish from the repo. Build a separate folder that holds only the package source, with `init.luau` at its root, and publish from there. The repo's `src` is never edited for a publish.
2. **Never reference `.Packages` in published code.** In the repo, dependencies are reached through the local `Packages` folder. In the published copy, every such require is rewritten to climb with `.Parent` to where Wally puts the dependency.

## Why the require path changes

In the repo (and in `Faye.rbxm`) the dependency sits inside the package:

```
Faye                      <- src/init.luau
├── Value                 <- src/Value.luau
└── Packages
    └── simplesignal
```

```lua
-- src/Value.luau, in the repo
require(script.Parent.Packages.simplesignal)
```

Once installed through Wally, the dependency is a sibling of the package instead:

```
Packages/_Index/ouw2204_faye@2.5.5
├── faye                  <- the published folder (init.luau at its root)
│   └── Value
└── simplesignal          <- link Wally creates for the dependency
```

```lua
-- Value.luau, in the published copy
require(script.Parent.Parent.simplesignal)
```

Count the `.Parent`s from where the file sits in the package:

| File location in the package | Path to a dependency |
|---|---|
| `init.luau` (the package root itself) | `script.Parent.<dependency>` |
| A file directly under the root, such as `Value.luau` | `script.Parent.Parent.<dependency>` |
| One folder down, such as `Misc/Thing.luau` | `script.Parent.Parent.Parent.<dependency>` |
| An `init.luau` one folder down, such as `Create/init.luau` | `script.Parent.Parent.<dependency>` |

Each extra folder level adds one `.Parent`. An `init.luau` counts as its folder, so it needs one fewer than a regular file beside it.

The dependency name is the key on the left of `[dependencies]` in `wally.toml`, with the same capitalization. Roblox lookups are case-sensitive.

## Steps

Run from the repo root unless a step says otherwise.

### 1. Check the code

Run the regression script in Studio and confirm every check passes:

```lua
require(game.ReplicatedStorage.Test.Regression)()
```

### 2. Bump the version

Wally rejects a version that has already been published. Update both:

- `wally.toml`: `version = "x.y.z"`
- `README.md`: the install line `Faye = "ouw2204/faye@x.y.z"`

### 3. Rebuild the model file

```bash
rojo build pack.project.json -o Faye.rbxm
```

### 4. Create the isolated folder

Use an empty folder outside the repo. Copy the contents of `src` into its root, then add `wally.toml`:

```bash
PUBLISH=/path/to/empty/faye-publish
rm -rf "$PUBLISH" && mkdir -p "$PUBLISH"
cp -r src/. "$PUBLISH/"
cp wally.toml "$PUBLISH/"
```

The folder should contain `init.luau`, the other source files and folders, and `wally.toml`. It should not contain `Packages`, `Tests`, docs or a lock file.

### 5. Rewrite the dependency requires

In the isolated folder only:

```bash
grep -rl "script\.Parent\.Packages\.simplesignal" "$PUBLISH" \
  | xargs sed -i 's/script\.Parent\.Packages\.simplesignal/script.Parent.Parent.simplesignal/'
```

This one-line replacement is correct for Faye because every file that requires SimpleSignal sits directly under the root (`Value.luau`, `DelayValue.luau`, `InstancePropertySync.luau`, `InstanceAttributeSync.luau`). If a file deeper in the tree starts requiring a dependency, give it the number of `.Parent`s from the table above.

Then confirm nothing still points at `Packages`:

```bash
grep -rn "Packages" "$PUBLISH" --include=*.luau    # expect no output
grep -rn "simplesignal)" "$PUBLISH" --include=*.luau
```

### 6. Dry run

`wally package` builds the zip locally and sends nothing to the registry:

```bash
cd "$PUBLISH"
wally package --output ../faye-check.zip
```

### 7. Publish

Publishing is permanent: a version cannot be removed or replaced once it is on the registry.

```bash
cd "$PUBLISH"
wally publish
```

### 8. Record the release

Back in the repo, commit the version bump, the rebuilt `Faye.rbxm` and the source changes, then tag it:

```bash
git tag vx.y.z
```

## Gotchas

- **`wally` not found in the isolated folder.** Rokit only exposes tools listed in a `rokit.toml` it can find, and the isolated folder has none. Call the binary directly instead, for example `~/.rokit/tool-storage/upliftgames/wally/0.3.2/wally.exe publish`.
- **Dependency file with the wrong capitalization.** Windows ignores case in file names, so renaming a dependency in `wally.toml` (for example `SimpleSignal` to `simplesignal`) leaves the old file name in `Packages`, and git does not notice either. Rojo then names the module after the old file and the require fails in Studio. Fix it with a two-step rename: `git mv Packages/Old.lua Packages/tmp.lua`, then `git mv Packages/tmp.lua Packages/new.lua`.
- **The isolated folder is throwaway.** Rebuild it from `src` for every publish so it never drifts from the repo.

## Using this for another package

Swap in that package's names and keep the two rules:

1. Find every require that goes through `Packages` (`grep -rn "\.Packages\." src`).
2. Build the isolated folder with that package's `init.luau` at the root and its `wally.toml`.
3. Rewrite each require using the `.Parent` table, one dependency at a time.
4. Dry run with `wally package`, then `wally publish`.
