# 2D geometry

<!-- Area: Graphics -->

Pure 2D points, vectors, monoidal bounding boxes, 3x3 affine matrices, SVG
viewBox transforms, Bezier curves, W3C SVG elliptical arcs, spatial indices, and
2D computational geometry meshes.

Provides exact endpoint-to-center arc conversion (W3C SVG 1.1 Appendix F.6),
Maisonobe cubic Bezier splitting (`Geom2d.arcToCubics`), analytical tight
bounding boxes for lines, quadratics, cubics and arcs, Gauss-Legendre
arc-length quadrature, adaptive flattening, affine curve transformation,
point-to-segment distance, exact winding numbers, `Geom2dRaster` analytical
signed-trapezoid scanline rasterization (`NonZero` and `EvenOdd`),
`Geom2dSpatial` (Barnes-Hut 2D quadtree, STR/dynamic 2D R-tree, uniform spatial
hash), and `Geom2dMesh` (adaptive-exact `orient2d`/`incircle`, convex hull,
Delaunay triangulation, Voronoi dual, polygon clipping/offsetting, ray-shape
intersection, visibility graphs, funnel shortest paths, and VPSC solving).
