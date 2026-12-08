# FrameForge 3D (Godot)

A touch-first, frame-by-frame 3D animation and 3D painting app for Android, built
with **Godot 4.7** and **GDScript**. No PC needed: you edit the project on your
phone and GitHub builds the APK for you.

## What it does

- **Pose** tab - drag any body part to pose the character. Rotation is stored per
  frame, no rigging or weight painting.
- **Paint** tab - paint straight onto the 3D model. Strokes are stamped in 3D
  space, so there are no UV seams, no pinching at the poles of the head, and no
  dotted gaps when you swipe fast.
- **Animate** tab - frame list with add / duplicate / delete, 12 / 24 / 30 / 60 fps
  playback, and onion skinning (past frames ghosted red, future frames blue).
- **Library** tab - hair styles, hair colours, props, save and load the project on
  the device.
- **Check** - triangle count and a Roblox-style weight verdict.
- **Shot** - saves a PNG of the current frame to the app's files.

## The brush engine

Every body part uses `shaders/paint.gdshader`. A stroke is stored as a list of
tapered capsules in the part's **local 3D space**, and the shader shades any
pixel whose 3D distance to a capsule is inside its radius. That is why paint
stays stuck to a rotating limb and why a stroke across the top of a sphere looks
smooth instead of stretched.

On top of that:

- **No dotted gaps** - each finger movement is split into small steps (max 0.05
  units) and each step is stamped, so a fast swipe is still one solid line.
- **Tapered ends** - the stroke starts at 45% width, widens over the first 0.12 s,
  thins when you move fast, and gets a shrinking tail when you lift your finger.
- **Pressure** - a stylus pressure value below 1.0 scales the brush width.
- **Stabiliser** - the brush point lags behind your finger and is lerped toward it,
  which hides hand shake (0 = raw, 1 = very smooth).
- **Brush presets** - Dip Pen (hard), Airbrush (soft, 45% opacity), Marker.
- **Stay-in-the-lines lock** - a stroke is locked to the part it started on, so
  wild swiping can't paint the eyes onto the torso.
- **Forgiving touch** - if the finger slips just off the edge of the model, a ring
  of nearby rays still catches it instead of ending the stroke.
- **Big arrow buttons** - four large arrows rotate the model, because two-finger
  gestures are hard for young children.
- **Sparkles** - a small particle burst at the brush tip while painting.

Limits worth knowing: each part holds up to 96 strokes (smooth strokes merge
into one, so this is plenty for a scene). Painting is per-model, not per-frame.

## Build the APK (no computer needed)

1. Open the repo's **Actions** tab on your phone and pick the **Build APK** run.
2. Wait for the green tick (a few minutes).
3. At the bottom of that run page, download the **FrameForge3D-apk** artifact.
4. Unzip it and tap the `.apk` file. Android will ask you to allow installing from
   your browser or file manager - allow it, then install.

The APK is a debug build signed with a throwaway debug key, which is fine for
installing on your own phone. To publish on Google Play you need a release
keystore and an `.aab`; that is a separate step.

The build includes **both 32-bit (`armeabi-v7a`) and 64-bit (`arm64-v8a`)** ARM
libraries, so old 32-bit Android phones install the same APK as newer ones. It
uses the **Compatibility** renderer (OpenGL ES 3), which is what low-end and
older phones can actually run.

## Edit the app on your phone

- **GitHub.dev** - change `project.godot` in the repo page (the pencil icon) or
  press `.` on a computer keyboard for the web editor.
- **Godot web editor** - open the official Godot 4 web editor in your browser,
  open this project from your GitHub repo, and press Play. It runs the same
  GDScript.
- Every push to `main` rebuilds the APK automatically.

## Layout

```
project.godot            Godot project settings (portrait, 720x1560, GL Compatibility)
export_presets.cfg       Android export: arm32 + arm64, debug keystore from CI env vars
scenes/main.tscn         Nearly empty: one Node3D with main.gd attached
scripts/main.gd          World, camera, touch input, frames, UI, exports
scripts/character.gd     The blocky character, joints, paint storage, hair, props
shaders/paint.gdshader   World-space 3D paint stamp shader
.github/workflows/       Builds the APK on every push
```

## Tested where

- Project imports cleanly and boots with no script errors on Godot 4.7.2.
- Headless smoke test: 6 parts, 4,860 triangles at smoothness 3 (228 blocky,
  9,972 smooth), painting, merging, undo, bucket fill, pose read/write, hair and
  prop rebuilds all pass.
- The APK export itself runs on GitHub's servers - not verified from a phone.
