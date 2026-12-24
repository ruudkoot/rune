# 3D Mesh Visualization and Rendering

<!-- Area: Graphics -->

Pure Standard ML '97 3D mesh visualization themes (`MeshDrawTheme`), vector
and analytical inspection sheets (`MeshDraw`), and glTF 2.0 Metallic-Roughness
PBR software rasterization and deterministic BVH ray tracing (`MeshRender`)
built over `lib/mesh`, `lib/draw`, `lib/viz`, and `lib/image`.

## Modules

- `MeshDrawTheme` -- Six curated inspection and publication themes (`studio`, `blueprint`, `clay`, `cadShaded`, `darkInspect`, `wireframePaper`).
- `MeshDraw` -- `Draw3d` vector scene conversion, scalar-field colormaps, diagnostic overlays, auto-framed cameras, and `VizFigure` multi-view and comparison sheets.
- `MeshRender` -- Pure-SML glTF 2.0 Metallic-Roughness GGX PBR software rasterizer, deterministic BVH ray tracer, and turntable/animation sequence rendering to `Image.t`.