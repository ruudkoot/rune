# 2D geometry

<!-- Area: Graphics -->

Pure 2D points, vectors, monoidal bounding boxes, 3x3 affine matrices, SVG
viewBox transforms, Bezier curves, and W3C SVG elliptical arcs.

Provides exact endpoint-to-center arc conversion (W3C SVG 1.1 Appendix F.6),
Maisonobe cubic Bezier splitting (`Geom2d.arcToCubics`), analytical tight
bounding boxes for lines, quadratics, cubics and arcs, Gauss-Legendre
arc-length quadrature, adaptive flattening, affine curve transformation,
point-to-segment distance, exact winding numbers, and `Geom2dRaster` analytical
signed-trapezoid scanline rasterization (`NonZero` and `EvenOdd`).
