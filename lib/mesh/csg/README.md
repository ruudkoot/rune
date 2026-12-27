# Exact 3D Mesh CSG Booleans

<!-- Area: Graphics -->

Pure Standard ML '97 exact corefinement and mesh-arrangement CSG boolean
operations (`union`, `intersect`, `difference`, `xor`, `slice`, `clip`),
mutual corefinement (`corefine`), N-ary CSG expression evaluation (`eval`), and
optional voxel SDF boolean fallback over `lib/mesh` and `lib/rational`.

## Modules

- `MeshCsg`: Exact rational/IntInf corefinement + 2D CDT + generalized winding-number CSG booleans and plane slicing.
