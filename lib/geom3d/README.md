# 3D geometry

<!-- Area: Graphics -->

Pure 3D points, vectors, monoidal bounding boxes, unit quaternions, column-major
4x4 homogeneous transforms, cameras, frustum clipping, and 3D plane splitting.

Provides right-handed `Geom3d.lookAt` and pole-clamped `Geom3d.orbitCamera`
views, OpenGL symmetric NDC `Perspective`, `Orthographic`, and `Isometric`
projections, viewport projection and inverse `Geom3d.unprojectRay` ray casting,
6-plane homogeneous clip-space Sutherland-Hodgman polygon and Liang-Barsky
segment clipping strictly before perspective division, and 3D plane splitting
for BSP vector hidden-surface removal. This is a Rune-only library per
docs/plans/lib/plot.md (D9).
