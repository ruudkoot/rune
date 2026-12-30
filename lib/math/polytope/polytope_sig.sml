(* Exact rational and lattice convex polytopes in `Q^d` via homogenization into
   `Cone`, with dual vertex/halfspace conversion, face lattices, polar duals,
   triangulations, volumes, lattice-point enumeration, Ehrhart polynomials,
   `h*`-vectors, and all 16 two-dimensional reflexive polygons.

   Area: Mathematics

   Equivalents: Magma V2.30 H156 `Polytope`, `PolyhedronWithInequalities`,
   `Vertices`, `Facets`, `Inequalities`, `Equations`, `Dimension`, `fVector`,
   `Faces`, `IsSimplicial`, `IsSimple`, `IsSmooth`, `IsReflexive`,
   `IsCanonical`, `IsTerminal`, `Polar`, `Dual`, `MinkowskiSum`, `meet`,
   `Triangulation`, `Volume`, `Points`, `InteriorPoints`, `BoundaryPoints`,
   `EhrhartPolynomial`, `EhrhartDeltaVector`, `EhrhartSeries`,
   `ReflexivePolytopes`, `Simplex`, `CrossPolytope`, `Hypercube`. *)
signature POLYTOPE =
sig
  (* ---- Types ---- *)

  (* Immutable convex polytope in `Q^d` (possibly empty) in canonical dual `V`/`H` form. *)
  eqtype t

  (* Closed linear halfspace `{x in Q^d : normal . x >= bound}` (Magma H156 inward-normal convention). *)
  type halfspace = {
    normal : Rational.t vector,  (* Inward normal vector `a` in `Q^d`. *)
    bound : Rational.t           (* Lower bound `b` in `a . x >= b`. *)
  }

  (* Affine hyperplane `{x in Q^d : normal . x = rhs}`. *)
  type hyperplane = {
    normal : Rational.t vector,  (* Normal vector `a` in `Q^d`. *)
    rhs : Rational.t             (* Constant `b` in `a . x = b`. *)
  }

  (* Face of a polytope given by its dimension, vertex indices, and active facet indices. *)
  type face = {
    dimension : int,            (* Face dimension (`~1` for empty face up to `dim P`). *)
    vertexIndices : int list,   (* Sorted 0-based indices into `vertices p` belonging to this face. *)
    facetIndices : int list     (* Sorted 0-based indices into `inequalities p` tight on this face. *)
  }

  (* Graded face lattice indexed from dimension `~1` (level `0`) to `dim P` (level `dim P + 1`). *)
  type face_lattice = {
    levels : face list vector   (* Entry `k` holds all faces of dimension `k - 1`. *)
  }

  (* Rational Ehrhart generating series `(sum h*_i z^i) / (1 - z)^denominatorPower`. *)
  type ehrhart_series = {
    numerator : IntInf.int vector,  (* Ascending `h*`-vector coefficients `[h*_0, ..., h*_d]`. *)
    denominatorPower : int          (* Exponent `d + 1` of `(1 - z)` in the denominator. *)
  }

  (* Pure external polytope table hook mapping `(dim, id)` to integer vertex rows (matches `lib/math/data` hook type). *)
  type polytope_hook = int * int -> IntInf.int vector vector option

  (* ---- Construction ---- *)

  (* `empty d` returns the empty polytope in `Q^d`.

     Raises: `MathError.Error` with `Domain` if `d < 0`. *)
  val empty : int -> t

  (* `fromVertices (d, pts)` constructs `conv(pts)` in `Q^d` under `PolytopeBudget.default`.

     Raises: `MathError.Error` with `Domain` if `d < 0`, `DimensionMismatch`, or `Budget`.

     Equivalents: Magma V2.30 H156 `Polytope`. *)
  val fromVertices : int * Rational.t vector list -> t

  (* `fromVerticesWithBudget budget (d, pts)` constructs `conv(pts)` in `Q^d` under explicit `budget`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`. *)
  val fromVerticesWithBudget : PolytopeBudget.t -> int * Rational.t vector list -> t

  (* `fromIntVertices (d, pts)` constructs the lattice polytope `conv(pts)` in `Q^d` under `PolytopeBudget.default`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`.

     Equivalents: Magma V2.30 H156 `Polytope`. *)
  val fromIntVertices : int * IntInf.int vector list -> t

  (* `fromIntVerticesWithBudget budget (d, pts)` constructs `conv(pts)` in `Q^d` under explicit `budget`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`. *)
  val fromIntVerticesWithBudget : PolytopeBudget.t -> int * IntInf.int vector list -> t

  (* `convexHull (d, pts)` returns the convex hull of rational points `pts` in `Q^d`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`.

     Equivalents: Magma V2.30 H156 `Polytope`. *)
  val convexHull : int * Rational.t vector list -> t

  (* `fromHalfspaces {ambientDim, inequalities, equations}` builds the bounded polytope `{x : a . x >= b, e . x = rhs}`.

     Raises: `MathError.Error` with `Domain` if `ambientDim < 0` or the defined polyhedron is unbounded, `DimensionMismatch`, or `Budget`.

     Equivalents: Magma V2.30 H156 `PolyhedronWithInequalities`. *)
  val fromHalfspaces : {ambientDim : int, inequalities : halfspace list, equations : hyperplane list} -> t

  (* `fromHalfspacesWithBudget budget {ambientDim, inequalities, equations}` builds a bounded polytope under `budget`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`. *)
  val fromHalfspacesWithBudget :
    PolytopeBudget.t -> {ambientDim : int, inequalities : halfspace list, equations : hyperplane list} -> t

  (* `fromHook hook (dim, id)` queries pure external lookup `hook (dim, id)` and builds the corresponding lattice polytope if present.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`.

     Equivalents: Magma V2.30 H156 `PolytopeSmoothFanoDim3`, `ReflexivePolytopes`. *)
  val fromHook : polytope_hook -> int * int -> t option

  (* ---- Standard constructors and reflexive tables ---- *)

  (* `simplex d` returns the standard unit `d`-simplex `conv(0, e_1, ..., e_d)` in `Q^d` (`d >= 0`).

     Raises: `MathError.Error` with `Domain` if `d < 0`.

     Equivalents: Magma V2.30 H156 `StandardSimplex`. *)
  val simplex : int -> t

  (* `crossPolytope d` returns the `d`-dimensional cross-polytope `conv(+/- e_1, ..., +/- e_d)` in `Q^d` (`d >= 1`).

     Raises: `MathError.Error` with `Domain` if `d < 1`, or `Budget` if oversized.

     Equivalents: Magma V2.30 H156 `CrossPolytope`. *)
  val crossPolytope : int -> t

  (* `hypercube d` returns the unit `d`-cube `[0, 1]^d` in `Q^d` (`d >= 0`).

     Raises: `MathError.Error` with `Domain` if `d < 0`, or `Budget` if oversized.

     Equivalents: Magma V2.30 H156 `Polytope` hypercube. *)
  val hypercube : int -> t

  (* `centeredCube d` returns the reflexive centered `d`-cube `[-1, 1]^d` in `Q^d` (`d >= 1`).

     Raises: `MathError.Error` with `Domain` if `d < 1`, or `Budget` if oversized. *)
  val centeredCube : int -> t

  (* `permutohedron n` returns the `(n - 1)`-dimensional permutohedron in `Q^n`, hull of all permutations of `(1, ..., n)`.

     Raises: `MathError.Error` with `Domain` if `n < 1`, or `Budget` if oversized. *)
  val permutohedron : int -> t

  (* `cyclicPolytope (n, d)` returns the cyclic `d`-polytope on `n` moment-curve vertices `(t, t^2, ..., t^d)` for `t = 1..n`.

     Raises: `MathError.Error` with `Domain` if `d < 1` or `n <= d`, or `Budget` if oversized. *)
  val cyclicPolytope : int * int -> t

  (* `reflexivePolygon k` returns the `k`-th isomorphism class of 2D reflexive lattice polygons (`1 <= k <= 16`).

     Raises: `MathError.Error` with `Domain` if `k < 1` or `k > 16`.

     Equivalents: Magma V2.30 H156 `PolytopeReflexiveFanoDim2`. *)
  val reflexivePolygon : int -> t

  (* `reflexivePolytope3D k` returns the `k`-th built-in canonical 3D reflexive lattice polytope (`1 <= k <= 6`).

     Covers the 3-simplex `P^3`, its polar dual, the 3-octahedron, the centered 3-cube,
     weighted `P(1, 1, 1, 3)`, and the prism `P^2 x P^1`.

     Raises: `MathError.Error` with `Domain` if `k < 1` or `k > 6`. *)
  val reflexivePolytope3D : int -> t

  (* ---- Representation and inspection ---- *)

  (* `ambientDim p` returns the ambient space dimension `d`. *)
  val ambientDim : t -> int

  (* `dimension p` returns the affine dimension of `p` (`~1` for the empty polytope).

     Equivalents: Magma V2.30 H156 `Dimension`. *)
  val dimension : t -> int

  (* `isEmpty p` returns `true` iff `p` contains no points.

     Equivalents: Magma V2.30 H156 `IsEmpty`. *)
  val isEmpty : t -> bool

  (* `isFullDimensional p` returns `true` iff `dimension p = ambientDim p`.

     Equivalents: Magma V2.30 H156 `IsMaximumDimensional`. *)
  val isFullDimensional : t -> bool

  (* `vertices p` returns the sorted canonical list of extreme vertices of `p`.

     Equivalents: Magma V2.30 H156 `Vertices`. *)
  val vertices : t -> Rational.t vector list

  (* `inequalities p` returns the minimal canonical facet inequalities `normal . x >= bound` of `p`.

     Equivalents: Magma V2.30 H156 `Inequalities`. *)
  val inequalities : t -> halfspace list

  (* `equations p` returns a canonical basis of affine hull equations `normal . x = rhs` vanishing on `p`.

     Equivalents: Magma V2.30 H156 `Equations`. *)
  val equations : t -> hyperplane list

  (* `facets p` returns all `(dim p - 1)`-dimensional faces of `p`.

     Equivalents: Magma V2.30 H156 `Facets`. *)
  val facets : t -> face list

  (* `faceLattice p` computes the full graded face lattice of `p` under `PolytopeBudget.default`.

     Raises: `MathError.Error` with `Budget` if face count exceeds budget.

     Equivalents: Magma V2.30 H156 `Faces`. *)
  val faceLattice : t -> face_lattice

  (* `faceLatticeWithBudget budget p` computes the graded face lattice of `p` under `budget`.

     Raises: `MathError.Error` with `Budget`. *)
  val faceLatticeWithBudget : PolytopeBudget.t -> t -> face_lattice

  (* `faces (p, k)` returns all `k`-dimensional faces of `p`.

     Equivalents: Magma V2.30 H156 `Faces`. *)
  val faces : t * int -> face list

  (* `fVector p` returns `[f_0, f_1, ..., f_{d-1}]`, the counts of faces of dimensions `0` through `dim p - 1`.

     Equivalents: Magma V2.30 H156 `fVector`. *)
  val fVector : t -> int list

  (* ---- Structural and toric predicates ---- *)

  (* `isSimplicial p` returns `true` iff every facet of `p` has exactly `dimension p` vertices.

     Equivalents: Magma V2.30 H156 `IsSimplicial`. *)
  val isSimplicial : t -> bool

  (* `isSimple p` returns `true` iff every vertex of `p` lies on exactly `dimension p` facets.

     Equivalents: Magma V2.30 H156 `IsSimple`. *)
  val isSimple : t -> bool

  (* `isLatticePolytope p` returns `true` iff every vertex of `p` has integer coordinates.

     Equivalents: Magma V2.30 H156 `IsIntegral`. *)
  val isLatticePolytope : t -> bool

  (* `isSmooth p` returns `true` iff `p` is a Delzant-smooth lattice polytope (simple with unimodular primitive edge bases at every vertex).

     Equivalents: Magma V2.30 H156 `IsSmooth`; Polymake `SMOOTH`. *)
  val isSmooth : t -> bool

  (* `isReflexive p` returns `true` iff `p` is a full-dimensional lattice polytope with origin strictly interior whose polar dual is a lattice polytope.

     Equivalents: Magma V2.30 H156 `IsReflexive`. *)
  val isReflexive : t -> bool

  (* `isCanonical p` returns `true` iff `p` is a full-dimensional lattice polytope whose only strictly interior lattice point is the origin.

     Equivalents: Magma V2.30 H156 `IsCanonical`. *)
  val isCanonical : t -> bool

  (* `isTerminal p` returns `true` iff `p` is a full-dimensional lattice polytope whose lattice points are precisely the origin and its vertices.

     Equivalents: Magma V2.30 H156 `IsTerminal`. *)
  val isTerminal : t -> bool

  (* ---- Operations and membership ---- *)

  (* `contains (p, x)` returns `true` iff rational point `x` lies in `p`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length x <> ambientDim p`.

     Equivalents: Magma V2.30 H156 `in`. *)
  val contains : t * Rational.t vector -> bool

  (* `interiorContains (p, x)` returns `true` iff `x` lies in the relative interior of `p`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length x <> ambientDim p`.

     Equivalents: Magma V2.30 H156 `IsInInterior`. *)
  val interiorContains : t * Rational.t vector -> bool

  (* `polar p` computes the polar dual polytope `P^o = {y in Q^d : y . x >= ~1 for all x in P}`.

     Raises: `MathError.Error` with `Domain` if `p` is not full-dimensional or does not contain the origin in its strict interior.

     Equivalents: Magma V2.30 H156 `Polar`, `Dual`. *)
  val polar : t -> t

  (* `dual p` is a synonym for `polar p`.

     Raises: `MathError.Error` with `Domain` if `p` is not full-dimensional with origin strictly interior.

     Equivalents: Magma V2.30 H156 `Dual`. *)
  val dual : t -> t

  (* `translate (p, shift)` returns `p + shift`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length shift <> ambientDim p`. *)
  val translate : t * Rational.t vector -> t

  (* `dilate (p, s)` returns the scaled polytope `s * p`.

     Raises: `MathError.Error` with `Budget` if representation exceeds budget. *)
  val dilate : t * Rational.t -> t

  (* `minkowskiSum (p1, p2)` computes the Minkowski sum `p1 + p2` under `PolytopeBudget.default`.

     Raises: `MathError.Error` with `DimensionMismatch` if ambient dimensions differ, or `Budget`.

     Equivalents: Magma V2.30 H156 `+`, `MinkowskiSum`. *)
  val minkowskiSum : t * t -> t

  (* `minkowskiSumWithBudget budget (p1, p2)` computes `p1 + p2` under explicit `budget`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Budget`. *)
  val minkowskiSumWithBudget : PolytopeBudget.t -> t * t -> t

  (* `intersection (p1, p2)` computes `p1 cap p2` under `PolytopeBudget.default`.

     Raises: `MathError.Error` with `DimensionMismatch` if ambient dimensions differ, or `Budget`.

     Equivalents: Magma V2.30 H156 `meet`. *)
  val intersection : t * t -> t

  (* `intersectionWithBudget budget (p1, p2)` computes `p1 cap p2` under explicit `budget`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Budget`. *)
  val intersectionWithBudget : PolytopeBudget.t -> t * t -> t

  (* `normalFan p` constructs the complete inner normal fan of full-dimensional polytope `p`.

     Raises: `MathError.Error` with `Domain` if `p` is empty or not full-dimensional, or `Budget`.

     Equivalents: Magma V2.30 H156 `NormalFan`. *)
  val normalFan : t -> Cone.fan

  (* ---- Triangulation, volume, lattice points, and Ehrhart theory ---- *)

  (* `triangulation p` returns a pulling triangulation of `p` as a list of sorted vertex-index simplices.

     Raises: `MathError.Error` with `Budget` if face lattice exceeds `PolytopeBudget.default`.

     Equivalents: Magma V2.30 H156 `Triangulation`. *)
  val triangulation : t -> int list list

  (* `triangulationWithBudget budget p` returns a pulling triangulation of `p` under explicit `budget`.

     Raises: `MathError.Error` with `Budget`. *)
  val triangulationWithBudget : PolytopeBudget.t -> t -> int list list

  (* `regularTriangulation (p, weights)` returns a regular triangulation induced by vertex lifting `weights`.

     Non-simplicial lower cells from non-generic weights are refined by pulling triangulation.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length weights <> length (vertices p)`, or `Budget`. *)
  val regularTriangulation : t * Rational.t vector -> int list list

  (* `volume p` computes the exact rational volume of `p` (Euclidean volume when full-dimensional, relative lattice volume on its affine hull otherwise).

     Equivalents: Magma V2.30 H156 `Volume`; Polymake `VOLUME`. *)
  val volume : t -> Rational.t

  (* `normalizedVolume p` computes the normalized lattice volume `(dim p)! * volume p` (an integer for lattice polytopes).

     Equivalents: Magma V2.30 H156 `Volume`; Polymake `LATTICE_VOLUME`. *)
  val normalizedVolume : t -> Rational.t

  (* `points p` enumerates all lattice points `p cap Z^d` under `PolytopeBudget.default`.

     Raises: `MathError.Error` with `Budget` if the count exceeds `#maxLatticePoints PolytopeBudget.default`.

     Equivalents: Magma V2.30 H156 `Points`. *)
  val points : t -> IntInf.int vector list

  (* `pointsWithBudget budget p` enumerates all lattice points `p cap Z^d` under explicit `budget`.

     Raises: `MathError.Error` with `Budget`. *)
  val pointsWithBudget : PolytopeBudget.t -> t -> IntInf.int vector list

  (* `interiorPoints p` enumerates all strictly relative-interior lattice points of `p` under `PolytopeBudget.default`.

     Raises: `MathError.Error` with `Budget`.

     Equivalents: Magma V2.30 H156 `InteriorPoints`. *)
  val interiorPoints : t -> IntInf.int vector list

  (* `interiorPointsWithBudget budget p` enumerates strictly relative-interior lattice points under `budget`.

     Raises: `MathError.Error` with `Budget`. *)
  val interiorPointsWithBudget : PolytopeBudget.t -> t -> IntInf.int vector list

  (* `boundaryPoints p` enumerates all boundary lattice points of `p` under `PolytopeBudget.default`.

     Raises: `MathError.Error` with `Budget`.

     Equivalents: Magma V2.30 H156 `BoundaryPoints`. *)
  val boundaryPoints : t -> IntInf.int vector list

  (* `boundaryPointsWithBudget budget p` enumerates boundary lattice points of `p` under `budget`.

     Raises: `MathError.Error` with `Budget`. *)
  val boundaryPointsWithBudget : PolytopeBudget.t -> t -> IntInf.int vector list

  (* `countDilate (p, m)` counts lattice points in the `m`-th dilate `m * p` for integer `m >= 0`.

     Raises: `MathError.Error` with `Domain` if `m < 0`, or `Budget`. *)
  val countDilate : t * IntInf.int -> IntInf.int

  (* `ehrhartPolynomial p` computes ascending rational coefficients `[c_0, ..., c_d]` of the Ehrhart polynomial `E_P(t)` of lattice polytope `p`.

     Uses Ehrhart-Macdonald reciprocity and exact volume to halve required dilation order.

     Raises: `MathError.Error` with `Domain` if `p` is not a lattice polytope, or `Budget`.

     Equivalents: Magma V2.30 H156 `EhrhartPolynomial`; Polymake `EHRHART_POLYNOMIAL_COEFF`. *)
  val ehrhartPolynomial : t -> Rational.t vector

  (* `ehrhartPolynomialWithBudget budget p` computes the Ehrhart polynomial of lattice polytope `p` under `budget`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val ehrhartPolynomialWithBudget : PolytopeBudget.t -> t -> Rational.t vector

  (* `evalEhrhart (coeffs, m)` evaluates ascending Ehrhart polynomial `coeffs` at integer `m`. *)
  val evalEhrhart : Rational.t vector * IntInf.int -> Rational.t

  (* `hStarVector p` computes the exact integer Ehrhart `h*`-vector (delta-vector) `[h*_0, ..., h*_d]` of lattice polytope `p`.

     Raises: `MathError.Error` with `Domain` if `p` is not a lattice polytope, or `Budget`.

     Equivalents: Magma V2.30 H156 `EhrhartDeltaVector`; Polymake `H_STAR_VECTOR`. *)
  val hStarVector : t -> IntInf.int vector

  (* `hStarVectorWithBudget budget p` computes the `h*`-vector of lattice polytope `p` under `budget`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val hStarVectorWithBudget : PolytopeBudget.t -> t -> IntInf.int vector

  (* `ehrhartSeries p` computes the rational Ehrhart generating series of lattice polytope `p`.

     Raises: `MathError.Error` with `Domain` if `p` is not a lattice polytope, or `Budget`.

     Equivalents: Magma V2.30 H156 `EhrhartSeries`. *)
  val ehrhartSeries : t -> ehrhart_series

  (* `ehrhartSeriesWithBudget budget p` computes the rational Ehrhart generating series under `budget`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val ehrhartSeriesWithBudget : PolytopeBudget.t -> t -> ehrhart_series
end
