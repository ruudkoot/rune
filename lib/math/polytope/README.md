# Convex Polytopes, Cones, Polyhedra, and Linear Programming

<!-- Area: Mathematics -->

Pure Standard ML '97 exact convex geometry and linear programming covering
rational cones, convex polytopes, general polyhedra, Hilbert bases, Ehrhart
polynomials, lattice-point enumeration, exact and mixed-integer linear
programming over `RationalSimplex` and `FloatSimplex`, plus verified P6.M0
interfaces for finite planes and incidence geometries.

## Modules

- `PolytopeBudget` (`POLYTOPE_BUDGET`): Explicit resource ceilings on vertices,
  facets, lattice points, Hilbert-basis elements, and branch-and-bound nodes
  so high-dimensional double-description or MILP explosions halt cleanly.
- `Cone` (`CONE`): Rational polyhedral cones in `Q^d` with dual ray and
  halfspace representations via Fukuda-Prodon double description and exact
  `RationalSimplex` redundancy elimination, lineality, dual cones, face
  lattices, smoothness, Gorenstein index, Normaliz-style Hilbert bases, and
  polyhedral fans with star subdivision.
- `Polytope` (`POLYTOPE`): Exact rational and lattice convex polytopes via
  homogenization into `Cone`, `f`-vectors, face lattices, polar duals,
  reflexive/canonical/terminal/smooth checks, Minkowski sums, intersections,
  pulling and regular triangulations, exact volumes, lattice points, Ehrhart
  polynomials and `h*`-vectors, all 16 two-dimensional reflexive polygons, and
  pure external table hooks.
- `Polyhedron` (`POLYHEDRON`): General unbounded convex polyhedra represented
  by vertices, recession rays, lineality space, halfspaces, and affine
  equations, with recession cones, Minkowski sums, intersections, and
  coordinate projections.
- `LpBridge` (`LP_BRIDGE`): Immutable linear and mixed-integer programming
  process builder directly wrapping `RationalSimplex` and `FloatSimplex`, with
  exact and floating-point optimal solutions, integer and 0-1 branch-and-bound,
  dual shadow prices, and reduced costs.
- `FINITE_PLANE`, `INCIDENCE_GEOM`: Verified P6.M0 module signatures for
  projective and affine finite planes (`H154`) and Buekenhout-Tits incidence
  and coset geometries (`H155`).

## Quick start

    (* Load via `rune --library collections --library random --library rational --library simplex --library math/algebra --library math/nt --library math/linalg --library sparse/exact --library math/polytope` *)
    val p = Polytope.reflexivePolygon 1
    val ehr = Polytope.ehrhartPolynomial p
    val hstar = Polytope.hStarVector p
    val lp = LpBridge.setObjective (LpBridge.create 2, Vector.fromList [Rational.fromInt 3, Rational.fromInt 2])
