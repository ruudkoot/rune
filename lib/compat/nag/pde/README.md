# NAG Compatibility: Partial Differential Equations & Mesh Generation (D03, D06)

<!-- Area: Mathematics -->

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/pde`) covering
Chapter `D03` (*Partial Differential Equations*) and Chapter `D06`
(*Mesh Generation*) via shallow delegation over `lib/math/pde` and
`lib/geom2d`.

## Isolation Boundary

`lib/compat/nag/pde` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All PDE and mesh generation kernels
live in Layer 1 (`lib/math/pde` and `lib/geom2d`); every chapter module exposes
canonical NAG short names alongside descriptive `nag_pde_*` and `nag_mesh2d_*`
long-name aliases as thin wrappers.

## Signatures

- **Partial Differential Equations (`D03`):** `NAG_D03` (`NagD03`) covering
  2D/3D elliptic Stone SIP and multigrid (`d03ea`-`d03ef`, `d03ua`), 3D
  FFT/DCT/DST Helmholtz (`d03fa`), 1D Black-Scholes PDE, analytic, and Asian
  options (`d03nc`, `d03nd`, `d03ne`), 1D parabolic/DAE MOL finite differences,
  C0 collocation, moving mesh, and Keller Box (`d03pc`, `d03pd`, `d03ph`,
  `d03pp`, `d03pr`), 1D hyperbolic conservation laws and Euler Riemann fluxes
  (`d03pf`, `d03pl`, `d03ps`, `d03pu`-`d03px`), and 2D adaptive ALUGR parabolic
  MOL (`d03ra`, `d03rb`).
- **Mesh Generation (`D06`):** `NAG_D06` (`NagD06`) covering 2D boundary
  discretization (`d06ba`), Constrained Delaunay triangulation and Ruppert/Chew
  quality refinement (`d06aa`, `d06ab`), Advancing-Front triangulation
  (`d06ac`), inversion-free interior smoothing (`d06ca`), P1/P2 FEM CSR
  sparsity pattern extraction (`d06cb`), and affine mesh transforms and
  conformal mesh joining (`d06da`, `d06db`).
