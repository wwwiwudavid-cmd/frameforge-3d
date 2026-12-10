# FrameForge 3D — handover notes

These notes are for the next person who will work on the app. The app itself is
already known, so this page is mostly about **how not to break it**.

---

## 1. The short version

- **Repo:** `github.com/wwwiwudavid-cmd/frameforge-3d`, branch `main`.
- **Engine:** Godot **4.7.2**, GDScript, **GL Compatibility** (OpenGL ES 3).
- **Build:** GitHub Actions builds a debug APK on every push to `main`.
- **Artifact name:** `FrameForge3D-apk`.
- **The real project is in the repo root.** Edit files such as `scripts/core.gd`
  at the root. **Do not edit the `frameforge-godot/` folder** — it is an old
  duplicate and the build ignores it.
- **Local check:** `godot --headless --path . --import` must show no
  `SCRIPT ERROR`. The build fails on purpose if that text appears.

---

## 2. How the build works

Workflow file: `.github/workflows/build-apk.yml`
Job: **Build APK → Export Android APK** on `barichello/godot-ci:4.7.2`.

Steps, in order:

1. Checkout.
2. Draw `icon.png` with Godot (`tools/make_icon.gd`). The CI image has **no
   `python3` and no `file`**, so do not add a step that needs them.
3. Copy export templates.
4. Make a throwaway debug keystore with `keytool`.
5. Point Godot at the Android SDK and Java SDK.
6. `godot --headless --path . --import`, then fail if `SCRIPT ERROR` is in the log.
7. `godot --headless --path . --export-debug "Android" build/FrameForge3D.apk`.
8. Upload the APK as `FrameForge3D-apk`.

To get the APK: open the repo on a phone → **Actions** → latest green
**Build APK** run → download **FrameForge3D-apk** at the bottom → unzip → tap
the `.apk`.

**Install rule:** every build makes a *new* debug key. Android will refuse to
update over an old copy. **Uninstall the old app first.** Uninstalling also
deletes the saved project, because `retain_data_on_uninstall=false`.

---

## 3. File map (repo root)

| File | What it does |
|---|---|
| `project.godot` | App name, portrait 720x1560, GL Compatibility, icon |
| `export_presets.cfg` | Android export: arm32 + arm64, package id, version |
| `scenes/main.tscn` | Almost empty: one `Node3D` with `main.gd` attached |
| `scripts/core.gd` | World, character, camera, frames, input, painting, save/load |
| `scripts/main.gd` | Theme hookup and all touch UI panels |
| `scripts/ui_theme.gd` | Colours, fonts, buttons, sliders, swatches |
| `scripts/character.gd` | The blocky figure, joints, paint data, hair, props |
| `scripts/meshkit.gd` | Rounded-box / ball / cone mesh builders |
| `shaders/paint.gdshader` | **Unused now.** Kept only for reference. Do not wire it back. |
| `tools/make_icon.gd` | Draws the launcher icon during the build |
| `scripts/test_placeholder.gd` | Empty leftover. Safe to delete. |
| `frameforge-godot/` | **Stale duplicate. Ignore it.** |

Class chain: `main.gd` extends `ui_theme.gd`, which extends `core.gd`, which
extends `Node3D`. `core.gd` calls `_setup_ui()`, which `main.gd` fills in.

---

## 4. The important "do not break this" list

1. **Never bring back a big custom paint shader.**
   The old shader used four uniform arrays of 96 entries. That is about 384
   values, past the mobile GLES3 limit, and it caused the black / brown /
   shattered model. Paint now lives in the **vertex colours** of each part.
   `shaders/paint.gdshader` must stay unused.

2. **Always build a fresh `ArrayMesh` in `character.gd` → `_upload()`.**
   Reusing one mesh through `clear_surfaces()` + `add_surface_from_arrays()`
   left the GL Compatibility server with stale vertex data (black or brown
   surfaces when rotating). The comment in the code explains this.

3. **Keep `cull_mode = CULL_BACK`.**
   `CULL_DISABLED` made the character look transparent / see-through. The mesh
   builder already winds every face outward.

4. **Keep onion-skin ghosts hidden during playback.**
   `core.gd` → `_toggle_play()` and `_update_onion()` hide the ghosts while
   `playing`. Showing them put a dark stain over the model during playback.

5. **Do not reset the Hardness value when a stroke starts.**
   `_begin_stroke()` must not overwrite the slider value. The slider is the
   single source of truth for hardness.

6. **Keep the forgiving pick and the stroke lock.**
   `_pick()` tries a small ring of rays around the finger, so a slip off the
   edge does not end a stroke. A stroke stays on the part it started on.

7. **Keep the touch blockers and safe-area padding.**
   Two invisible `MOUSE_FILTER_STOP` strips cover the top and bottom system-bar
   areas, and the UI margin uses `DisplayServer.get_display_safe_area()`. This
   stops a reach for the notification bar from spinning the model.

8. **Keep both CPU types on.**
   `architectures/armeabi-v7a=true` and `arm64-v8a=true` in
   `export_presets.cfg`. This is what makes the same APK work on old 32-bit
   phones and new 64-bit phones.

9. **Keep the GL Compatibility renderer.**
   Low-end and older phones cannot run the Forward+ renderer.

10. **Do not change the Godot minor version carelessly.**
    The CI image is pinned to `4.7.2`. A different version can change GDScript
    parsing and mesh APIs.

---

## 5. How painting works now (so changes make sense)

- Each body part is a **rounded box** (superellipsoid) sampled on a cube grid
  in `meshkit.gd`. There are **no UVs**. Normals are analytic.
- A stroke colours the **vertices** near a tapered capsule in the part's local
  3D space. The brush radius is in 3D units, so paint wraps round limbs with no
  seams and no pole pinching.
- If the brush is smaller than the gap between vertices, the nearest vertex is
  coloured solid, so a tap still leaves a dot.
- **Undo:** up to 20 snapshots (`MAX_UNDO = 20`). One snapshot per stroke.
- **Bucket / Clear:** fill all vertices of the selected part.
- **Painting is per frame:** each frame stores the part base colours, so paint
  changes travel with the frame. Pose is stored per frame too.
- **Smoothness:** `0..5` (slider "Roundness"). Higher rebuilds the mesh with
  more roundness and keeps the existing paint if the vertex count matches.
- **Highlight:** `character.highlight(part)` adds an orange emission to the
  selected part and clears the others. Used on tap, pose pick and stroke start.

---

## 6. App settings that matter

From `project.godot` and `export_presets.cfg`:

- Portrait only: `window/handheld/orientation=1`.
- Base size: `720 x 1560`, stretch `canvas_items`, aspect `expand`.
- `pointing/emulate_mouse_from_touch=false` — touch is handled directly as
  `InputEventScreenTouch` / `InputEventScreenDrag`.
- Package id: `com.frameforge3d.app`.
- Version code `3`, version name `1.2`. **Bump the version code before a new
  release.**
- Immersive mode on; small/normal/large/xlarge screens supported.
- Debug signed only. For Google Play you need a release keystore and an `.aab`.

---

## 7. What was and was not tested

- Imports and boots with no script errors on Godot 4.7.2 (headless).
- Headless smoke run with `--quit-after 60` shows no script errors.
- The GitHub build succeeds: import, export and upload all pass.
- **Not tested on a real phone or GPU here.** Black-stain, transparency and
  touch-at-the-screen-tip behaviour must be checked on a device.
- There are **no automated gameplay tests**. `test_placeholder.gd` is empty.

---

## 8. Safe change checklist

1. Edit the file at the **repo root** (not `frameforge-godot/`).
2. Run locally: `godot --headless --path . --import`, then
   `godot --headless --path . --quit-after 60`. Look for `SCRIPT ERROR`.
3. Push to `main`.
4. Wait for the green tick in **Actions → Build APK**.
5. Download `FrameForge3D-apk`, uninstall the old app, install the new one.
6. Bump `version/code` in `export_presets.cfg` when you hand out a new build.

---

## 9. Access the new owner needs

- **GitHub repo access** (`wwwiwudavid-cmd/frameforge-3d`) — push to `main`.
- That is all for building. The CI makes its own debug key; there are no build
  secrets to copy.
- For Play Store publishing later: a Google Play developer account, a release
  keystore (keep it safe and never commit it), and an `.aab` export.

---

## 10. Known rough edges

- `README.md` is partly out of date: it still describes the old shader paint
  and the old single-file layout. Treat this handover page as correct.
- `frameforge-godot/` and `scripts/test_placeholder.gd` are leftovers.
- The app paints per frame; there is no per-stroke layer system.
- Undo is per part snapshot, not a full animation history.
