# 2D and 3D vector graphics

<!-- Area: Graphics -->

Pure native Standard ML 2D and 3D scalable vector graphics, Kurbo parallel
Bezier stroke expansion, analytical scanline software rasterization to
`Image.t`, and 3D BSP vector projection and Z-buffer rendering.

Provides `DrawPath` for fluent 2D path construction, standard shapes,
centripetal Catmull-Rom splines, arclength dashing, and Kurbo parallel Bezier
stroke-to-fill expansion; `Draw` for immutable algebraic 2D scene graphs with
gradients, image patterns, W3C blend modes, clipping, alpha and luminance
masking, drop shadows and label halos, shaped text and LaTeX math nodes, exact
analytical bounds, and `Tagged` geometric `hitTest`; `DrawArrow` for Graphviz,
TikZ, UML, and ER arrowheads with shaft trim distances; `DrawTextPath` for
curved glyph and paragraph placement along paths; `DrawTable` for constraint-solved
grid boxes and Graphviz records with inline LaTeX math; `DrawRaster` for exact
analytical signed-trapezoid scanline rasterization in premultiplied linear sRGB
with dirty-rectangle `clipRectPx` rendering and persistent `FontRaster.cache`
reuse; and `Draw3d` for 3D scenes with 6-plane homogeneous frustum clipping,
normal shading, `BspExactVector` overlap-free 3D-to-2D projection, and
supersampled `rasterizeZBuffer`. Pure native with zero external file-format
dependencies and Rune-only (see `docs/plans/lib/plot.md`, decisions D2 and D9).
