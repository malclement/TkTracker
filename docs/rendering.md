# Workshops rendering

Workshops shows up to six agents in an open, orthographic diorama. A frame
can stay on screen for minutes. The first frame needs finished lighting,
including when the camera jumps between projects. The small scene and the
need to stop drawing at rest drive the architecture.

## Audit of 2.4.0

At `3a0632b` SwiftUI hosted an AppKit view with a CAMetalLayer.
RealityKit's RealityRenderer owned the shading, shadow filter, color
transform and GPU submission. The app supplied an orthographic camera,
4× MSAA, BGRA8 output, two directional lights, one shadow, a local lamp
and close-up screen lighting. A 256 × 128 gradient lit every environment.
The six-seat Live sample had 157 enabled model components, 48,264 triangles
and 769 material slots. Every inspected slot used roughness 0.74 and
metallic 0. Wood, metal and cloth responded alike.

The app had no local indirect light transport, room-aware reflections,
character occlusion field, controllable atmosphere, scene-linear
intermediate target, shader diagnostics or GPU timestamps of its own.
Most of the scene was static, yet the same render path handled every
piece. We kept the camera, picking, animation rig, one frame in flight
and idle behavior. We replaced the primary rendering path.

## From Blender to the display

1. **Author once.** The [art scripts](../Scripts/StationArt) generate
   both USDZ and compact TKQ1 face buffers from metre-scale geometry.
   A face carries its surface family, roughness, metallic response, emission,
   motion and chart bounds. The 16 families include timber, floor, ceramic,
   painted surfaces, metal, glass, leaf, skin, hair, cloth, leather, plastic,
   paper, scenery, lamp and display pixels. The loader keeps RGBA lighting
   data linear and unpremultiplied. Portraits use the same characters.
2. **Pose and batch.** StationWorld evaluates agent movement and chair,
   desk and body transforms. StationMetalFrame reuses face references until
   the parts change and uploads joint matrices each frame. Décor deforms in
   world geometry shared by the camera, shadow and reflection passes.
   Changes to room size update fitting, projection, lights and hit targets.
   The Compact shell scales to 80% with its furniture, leaving the active
   desk and user full size. Spacious adds 2.14 m of independently lit scenery.
3. **Visibility.** A fixed light-space depth map covers the room. Beyond
   Performance, eight blocker taps estimate the penumbra, followed by
   paired comparison samples with a receiver-plane correction. This adapts
   [percentage-closer soft shadows](https://developer.download.nvidia.com/shaderlibrary/docs/shadow_PCSS.pdf)
   to a bounded light frustum without cascade seams. One 768 × 512 R8 floor
   pass records soft contacts under shoes, chair wheels and desk legs.
   Contact darkens environmental fill, leaving direct sunlight separately
   shadowed. Screen-space AO would lose off-screen occluders and accentuate
   thin voxel edges.
4. **Forward lighting.** One scene batch shades into RGBA16Float. Palette
   colors decode from sRGB. The metal/roughness BRDF uses GGX, correlated
   Smith visibility, Schlick Fresnel and energy-partitioned diffuse, following
   [Filament's shading reference](https://google.github.io/filament/main/filament.html).
   Wood grain fades below pixel scale. Fabric sheen, leaf backlighting and
   additional face fill keep characters readable. These are artistic
   approximations. The sun, sky, ground, exterior panels and practical
   fixtures change together. Screen lights face their users and bounded
   sources have softened inverse-square falloff. The fireplace changes both
   emission and local flux. This small light list fits a direct range test.
   Cluster building, deferred G-buffers and reservoir sampling would add
   storage and passes for a maximum of six desks and a handful of fixtures.
5. **Diffuse light.** Blender builds a BVH and samples 64 cosine-weighted
   directions per receiver, with a second segment toward sky and emitters.
   Each static face has a padded chart in a 1024² atlas storing RGB bounce
   and sky visibility. Each main room also stores four coefficients per
   point on a 14 × 6 × 9 grid at 35 cm spacing. Six hemispheres fit a
   constant and three first-order terms. Moving desks and people sample the
   field with hardware trilinear interpolation. The atlas responds to the
   current light palette. Geometry, emitter visibility and color bleed in
   the bake remain static. A moving actor casts shadows but does not relight
   the probes. Updating a [dynamic irradiance field](https://research.nvidia.com/publication/2019-05_dynamic-diffuse-global-illumination-ray-traced-irradiance-fields)
   would require recurring ray work and convergence after a room change.
6. **Specular light.** Raster uses an analytic sky, ground and projected
   window with roughness-dependent blur. Ultra and Cinematic trace selected
   finishes against the actual triangles, including off-screen people and
   props. A compute pass poses vertices, then Metal builds or refits one
   [acceleration structure](https://developer.apple.com/documentation/metal/mtlaccelerationstructure)
   in place. The fragment shader blends approximate hit radiance with the
   analytic field according to roughness. The bounded geometry avoids
   a separate instance hierarchy. See [Apple's GPU ray tracing overview](https://developer.apple.com/videos/play/wwdc2023/10128/).
   Only reflections are traced at runtime. Glass is a reflective stylized
   surface. Window openings reveal authored scenery. There is no refraction,
   ray-traced GI, simulated ocean, global weather or real-time path tracing.
7. **Air and display.** A fixed integration along the view ray checks the
   window opening and shadow visibility. In-scattering is reduced over
   people. Optional bloom extracts highlights at quarter width and height,
   then blurs them in two passes. Exposure, a neutral shoulder with highlight
   desaturation and one sRGB transfer feed the SDR layer. Labels remain
   native UI. There is no automatic exposure pumping, depth blur or frame
   history. Fixed sample patterns and MSAA preserve block edges through
   selection changes without requiring motion vectors or history rejection.

## Runtime budgets

| Setting | MSAA | Sun map | Filter | Shaft steps | Reflection rays on eligible surfaces | Active target |
| --- | ---: | ---: | --- | ---: | ---: | ---: |
| Performance | 1× | 1024² | Hardware comparison | 0 | 0 | 15 Hz |
| High | 4× | 2048² | 10 taps | 16 | 0 | 30 Hz |
| Ultra | 4× | 2048² | 16 taps | 24 | 1 | 30 Hz |
| Cinematic | 4× | 3072² | 16 taps | 34 | 5 | 15 Hz |

Automatic selects High on Apple GPU family 7 or newer outside Low Power
Mode and Performance otherwise. The stage limits the longer axis to 2400
pixels and scales up to 2×. An obscured or quiet view stops scheduling
animation. Reduce Motion freezes poses. Settings, camera or agent changes
can request a single new frame.

StationKit compiles the bundled [Metal source](../Sources/TkTracker/Resources/Station3D/Station.metal)
off the main thread once per process. The optional ray variant requires
Apple family 9 or newer, ray tracing and ray tracing from render stages.
It falls back to High if unavailable. A failed traced command retries the
same drawable once using raster lighting. Allocation pressure can lower
the target budget to Performance. Unsupported 4× MSAA falls back to 1×.
Depth and multisample color use [memoryless tile storage](https://developer.apple.com/documentation/metal/mtlresourceoptions/storagemodememoryless)
on Apple GPUs and private textures otherwise. Persistent targets are
reused until resolution, sample count or shadow size changes.

If the Metal kit fails to initialize, RealityKit loads the matching USDZ
assets. That path preserves agent animation and camera navigation with
simpler lighting and static décor. If 3D is unavailable, Now and Activity
remain usable. Hardware faults and older Macs were not physically tested.

## Measurements with the 2.5.0 room set

Apple M4, 10 GPU cores, 16 GB unified memory, macOS 26.5.2. Debug builds,
1440 × 1080 offscreen, one frame in flight, 12 warm-up frames and 195
samples per scene. A fixed 15 Hz simulation clock makes movement comparable.
Frames run as quickly as the completion handler allows. Wall time covers
layout, pose, submission and completion. Display pacing, session scanning,
SwiftUI and PNG encoding are excluded.

| Standard room | 2.4 mean / p95 wall ms | 2.5 High mean / p95 wall ms | 2.5 GPU mean / p95 / p99 ms |
| --- | ---: | ---: | ---: |
| Team visit, 3 people | 8.21 / 11.12 | 2.78 / 3.64 | 2.20 / 2.96 / 3.15 |
| Live, 6 people | 9.13 / 12.07 | 2.29 / 2.35 | 1.70 / 1.71 / 1.82 |
| Pan, rotate and zoom, 6 people | 10.25 / 13.98 | 2.72 / 2.97 | 2.10 / 2.29 / 2.93 |
| Clock Hall | 7.79 / 10.83 | 2.08 / 2.15 | 1.57 / 1.59 / 2.18 |
| Glasshouse | 9.03 / 12.38 | 2.30 / 2.34 | 1.72 / 1.73 / 2.59 |
| Archive | 6.96 / 10.11 | 2.20 / 2.24 | 1.77 / 1.78 / 1.83 |
| Solo | 2.58 / 3.32 | 2.05 / 2.08 | 1.62 / 1.63 / 1.64 |

| Six-person Live | Main-thread CPU mean / p95 / p99 ms | GPU mean / p95 / p99 ms | Wall mean / p95 / p99 ms | Peak Metal MiB |
| --- | ---: | ---: | ---: | ---: |
| 2.4 Standard | 0.72 / 0.87 / 1.04 | See below | 9.13 / 12.07 / 12.90 | 315.81 |
| Performance | 0.25 / 0.26 / 0.29 | 0.69 / 0.84 / 1.06 | 1.30 / 1.45 / 1.72 | 77.38 |
| High | 0.25 / 0.29 / 0.41 | 1.70 / 1.71 / 1.82 | 2.29 / 2.35 / 2.48 | 90.47 |
| Automatic, Spacious | 0.26 / 0.36 / 0.43 | 2.01 / 3.04 / 3.17 | 2.69 / 4.08 / 4.25 | 90.48 |
| Ultra | 0.25 / 0.27 / 0.29 | 13.72 / 14.42 / 14.87 | 14.29 / 15.02 / 15.44 | 115.91 |
| Cinematic | 0.27 / 0.29 / 0.34 | 24.16 / 25.00 / 26.04 | 24.74 / 25.57 / 26.62 | 136.28 |

Peak Metal is sampled device allocation in the benchmark process. It
includes shared assets and excludes general application memory. The old
renderer exposed no command buffer. A separate fenced trial measured
9.51 / 12.35 / 12.98 ms for Live, including inter-queue waits and marker
overhead. Compare unfenced wall times across versions. The new GPU column
uses command-buffer start/end timestamps. CPU is main-thread CPU through
submission. It excludes worker threads.

The five new Spacious rooms averaged 2.17–2.35 ms wall during team visits
on High. Cinematic at 2400 × 1800 in a moving Studio averaged 67.66 ms GPU
with p95 76.86 and p99 81.09 over 60 samples. It can miss even 15 Hz.
Ray modes stay opt-in. Measurements are specific to this Mac and workload.

## Fifteen-room build (2.6.0)

The expanded collection uses the same scene and benchmark harness. The
atlas occupies 1024² texels on disk. At load time the last chart and two
rows of edge dilation determine the resident texture height. Pixel-space
filtering preserves the original sample locations even for side rooms
with different texture heights. This reduced the six-seat High allocation
from 118.53 to 85.39 MiB. All 39 captures without a timing readout were
byte-identical before and after the change. The remaining capture differed
only in the timing readout.

| Scene | Main-thread CPU mean ms | GPU mean / p95 / p99 ms | Wall mean / p95 / p99 ms | Peak Metal MiB |
| --- | ---: | ---: | ---: | ---: |
| Live, Performance | 0.28 | 1.13 / 3.23 / 4.86 | 1.76 / 3.96 / 5.55 | 72.30 |
| Live, High | 0.27 | 1.76 / 2.60 / 3.39 | 2.34 / 3.16 / 3.94 | 85.39 |
| Pan, High | 0.30 | 2.36 / 3.68 / 4.75 | 2.99 / 4.31 / 5.40 | 85.39 |
| Live, automatic size and quality | 0.26 | 1.95 / 2.76 / 3.54 | 2.56 / 3.36 / 4.12 | 85.41 |
| Live, Ultra | 0.29 | 14.91 / 16.41 / 17.42 | 15.52 / 17.01 / 17.93 | 110.83 |
| Live, Cinematic | 0.29 | 24.14 / 24.94 / 27.62 | 24.76 / 25.73 / 28.24 | 131.20 |
| Studio stress, Cinematic | 0.29 | 70.06 / 83.20 / 83.57 | 70.68 / 83.79 / 84.28 | 167.44 |

The six newest rooms averaged 2.09–2.32 ms wall in Spacious team visits
on High. The ripple lighting in Reef Station is a projected animated
pattern masked by the sun shadow. It approximates caustics without a
fluid surface simulation. The tower's book light follows its spine, the
bakery hearth changes flux with the flames and the windmill rotates
independently of its painted counterpart.

## Reproduce and inspect

Use fresh output directories. Everything below uses demo agents. The
original and new capture sets share the first seven camera and roster
fixtures. Compare the same filenames. The baseline profiler patches a
temporary copy to expose timings and leaves the original tree untouched.

```sh
swift build
python3 Scripts/StationArt/capture.py /tmp/workshops-new --bench
old=$(mktemp -d)
git archive 3a0632b | tar -xf - -C "$old"
swift build --package-path "$old"
python3 Scripts/StationArt/capture.py /tmp/workshops-old --original --binary "$old/.build/debug/TkTracker"
python3 Scripts/StationArt/benchmark_baseline.py "$old" --frames 195 > /tmp/old.json
blender -b --factory-startup --python-exit-code 1 --python Scripts/StationArt/reference.py -- --out /tmp/refs --samples 64
```

The independent Cycles reference uses the native camera, pose, geometry
and material parameters with Principled BSDF, path visibility, area screen
lights and AgX. Use it to compare light direction, occlusion and relative
brightness. Differences in the display curve and face fill are intentional.
In review, window shafts initially reduced face contrast and small gaps
under casters made furniture float. The final pass attenuates mist over
agents and adds the moving contact map.

Use **Scene → house → Lighting → Inspect** to isolate albedo, normals,
roughness, metallic, material ID, direct and indirect light, occlusion,
sun visibility, shadow map, emission, reflection, depth, light complexity,
atmosphere, exposure and ray counts. The GPU readout is the latest sampled
command duration. Select Beauty to return to the scene. The debug binary
can also hold a specific visit pose and render individual passes.

```sh
.build/debug/TkTracker --workshops-snapshot /tmp/loft.png --teamwork --live --moment 5 --room Loft --size spacious --side Annex --quality high --no-labels
.build/debug/TkTracker --workshops-snapshot /tmp/bounce.png --room Nook --live --live-count 1 --pass indirect --no-labels
.build/debug/TkTracker --workshops-benchmark --scene pan --size spacious --room Studio --quality ultra
swift test --filter Station
```

For lighting comparisons use `--lighting daylight|golden|overcast|night`,
`--exposure` from −2 to +2, `--no-shadows`, `--no-bounce`, `--no-bloom`,
`--no-shafts` or `--no-decor-motion`. Check the reported effective quality
when running on a different device. See [Workshops](workshops.md) to
rebuild the art or change the home schedule.
