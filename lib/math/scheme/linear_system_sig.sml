(* Linear systems of hypersurfaces on projective and affine ambient spaces:
   sections, base loci, subsystems with point multiplicities, and maps.

   Models vector subspaces of homogeneous forms of fixed degree or multi-degree
   used in curve/surface adjoint systems, projections, and embeddings.

   Area: Mathematics

   Equivalents: Magma V2.30 H122 `LinearSystem`, `Sections`, `BaseScheme`,
   `BaseComponent`, `Dimension`, `LinearSystemTrace`, `Reduction`, `Complement`,
   `map` from linear system. *)
signature LINEAR_SYSTEM =
sig
  (* ---- Types ---- *)

  (* Algebraic geometry resource budget matching `SCHEME_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  (* Ambient space handle matching `SCHEME.ambient` (refined via `where type`). *)
  type 'a ambient

  (* Algebraic scheme handle matching `SCHEME.scheme` (refined via `where type`). *)
  type 'a scheme

  (* Scheme map handle matching `SCHEME_MAP.scheme_map` (refined via `where type`). *)
  type 'a scheme_map

  (* Immutable linear system of hypersurfaces of fixed degree on an ambient space. *)
  type 'a linear_system

  (* ---- Construction and inspection ---- *)

  (* `complete (amb, deg)` builds the complete linear system `|O(deg)|` of degree-`deg` forms on `amb`.

     Raises: `MathError.Error` with `Domain` if `deg < 0` or `Budget` if monomial count exceeds default limits.

     Equivalents: Magma V2.30 H122 `LinearSystem(A, d)`. *)
  val complete : 'a ambient * int -> 'a linear_system

  (* `completeWithBudget bdg (amb, deg)` builds the complete linear system `|O(deg)|` under explicit `bdg`.

     Raises: `MathError.Error` with `Domain` if `deg < 0` or `Budget`. *)
  val completeWithBudget : budget -> 'a ambient * int -> 'a linear_system

  (* `completeMultiDegree (amb, mdeg)` builds the complete linear system of multi-degree `mdeg` on product-projective `amb`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid multi-degree.

     Equivalents: Magma V2.30 H122 `LinearSystem(A, mdeg)`. *)
  val completeMultiDegree : 'a ambient * int vector -> 'a linear_system

  (* `fromSections (amb, forms)` builds the linear system spanned by homogeneous forms `forms` on `amb`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if forms have mismatched degrees or invalid specs.

     Equivalents: Magma V2.30 H122 `LinearSystem(A, S)`. *)
  val fromSections : 'a ambient * 'a MPoly.mpoly list -> 'a linear_system

  (* `fromScheme bdg (amb, deg, x)` builds the linear system of degree-`deg` forms on `amb` vanishing on subscheme `x`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if `deg < 0` or ambients disagree.

     Equivalents: Magma V2.30 H122 `LinearSystem(L, X)`. *)
  val fromScheme :
      budget -> 'a ambient * int * 'a scheme
      -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision

  (* `ambientOf ls` returns the ambient space of linear system `ls`. *)
  val ambientOf : 'a linear_system -> 'a ambient

  (* `degree ls` returns the total degree of forms in `ls`. *)
  val degree : 'a linear_system -> int

  (* `multiDegree ls` returns the multi-degree vector of forms in `ls`. *)
  val multiDegree : 'a linear_system -> int vector

  (* `sections ls` returns a linearly independent basis of defining forms of `ls`.

     Equivalents: Magma V2.30 H122 `Sections`. *)
  val sections : 'a linear_system -> 'a MPoly.mpoly vector

  (* `dimension ls` returns the projective dimension `vectorSpaceDim ls - 1` (`~1` for the empty system).

     Equivalents: Magma V2.30 H122 `Dimension`. *)
  val dimension : 'a linear_system -> int

  (* `vectorSpaceDim ls` returns the vector-space dimension `Vector.length (sections ls)`. *)
  val vectorSpaceDim : 'a linear_system -> int

  (* `isEmpty ls` returns `true` iff `vectorSpaceDim ls = 0`. *)
  val isEmpty : 'a linear_system -> bool

  (* `containsSection (ls, f)` tests whether polynomial `f` lies in the linear span of `sections ls`. *)
  val containsSection : 'a linear_system * 'a MPoly.mpoly -> bool

  (* `equal (ls1, ls2)` tests whether `ls1` and `ls2` span the same vector space of forms. *)
  val equal : 'a linear_system * 'a linear_system -> bool

  (* ---- Base locus, subsystems, multiplicities, and rational maps ---- *)

  (* `baseScheme ls` returns the scheme-theoretic base locus cut out by `sections ls`.

     Equivalents: Magma V2.30 H122 `BaseScheme`. *)
  val baseScheme : 'a linear_system -> 'a scheme

  (* `baseLocus bdg ls` computes the saturated base locus of `ls` in `ambientOf ls`.

     Equivalents: Magma V2.30 H122 `BaseScheme`. *)
  val baseLocus : budget -> 'a linear_system -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `isBasePointFree bdg ls` returns `true` iff `baseLocus bdg ls` is empty. *)
  val isBasePointFree : budget -> 'a linear_system -> bool

  (* `baseComponents bdg factorUni ls` computes the irreducible components of the base locus of `ls`.

     Equivalents: Magma V2.30 H122 `BaseComponent`. *)
  val baseComponents :
      budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a linear_system
      -> ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision

  (* `throughPoints (ls, pts)` computes the linear subsystem of `ls` vanishing at every point in `pts`.

     Raises: `MathError.Error` with `DimensionMismatch` if any point has wrong coordinate length.

     Equivalents: Magma V2.30 H122 `LinearSystem(L, pts)`. *)
  val throughPoints : 'a linear_system * 'a vector list -> 'a linear_system

  (* `throughPointsWithMult (ls, ptMults)` computes the subsystem vanishing to multiplicity `>= m` at each `(pt, m)`.

     Raises: `MathError.Error` with `Domain` if any multiplicity is `< 0`, or `DimensionMismatch`.

     Equivalents: Magma V2.30 H122 `LinearSystem(L, pts, mults)`. *)
  val throughPointsWithMult : 'a linear_system * ('a vector * int) list -> 'a linear_system

  (* `containingScheme bdg (ls, x)` computes the linear subsystem of `ls` vanishing identically on subscheme `x`.

     Equivalents: Magma V2.30 H122 `LinearSystem(L, X)`. *)
  val containingScheme :
      budget -> 'a linear_system * 'a scheme
      -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision

  (* `subsystem (ls, forms)` intersects `ls` with the span of `forms`. *)
  val subsystem : 'a linear_system * 'a MPoly.mpoly list -> 'a linear_system

  (* `intersection (ls1, ls2)` returns the intersection of two linear systems of the same degree.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if ambients or degrees differ. *)
  val intersection : 'a linear_system * 'a linear_system -> 'a linear_system

  (* `sum (ls1, ls2)` returns the linear span of `ls1` and `ls2` of the same degree.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if ambients or degrees differ. *)
  val sum : 'a linear_system * 'a linear_system -> 'a linear_system

  (* `complement (ls, sub)` returns a complementary linear subsystem to `sub` inside `ls`.

     Raises: `MathError.Error` with `Domain` if `sub` is not contained in `ls`.

     Equivalents: Magma V2.30 H122 `Complement`. *)
  val complement : 'a linear_system * 'a linear_system -> 'a linear_system

  (* `reduction bdg (ls, fixedHyp)` divides out fixed hypersurface component `fixedHyp` from `ls`.

     Equivalents: Magma V2.30 H122 `Reduction`. *)
  val reduction :
      budget -> 'a linear_system * 'a scheme
      -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision

  (* `traceOnScheme bdg (ls, x)` restricts `ls` to the trace linear system on subscheme `x` modulo `I_x`.

     Equivalents: Magma V2.30 H122 `LinearSystemTrace`. *)
  val traceOnScheme :
      budget -> 'a linear_system * 'a scheme
      -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision

  (* `definingMap (ls, x)` constructs the rational map `x -> P^r` defined by `sections ls` (`r = dimension ls`).

     Raises: `MathError.Error` with `Domain` if `isEmpty ls` or `x` lies in a different ambient space.

     Equivalents: Magma V2.30 H122 `map<X -> P^r | Sections(L)>`. *)
  val definingMap : 'a linear_system * 'a scheme -> 'a scheme_map

  (* `imageOfMap bdg (ls, x)` computes the image scheme and rational map induced by `ls` on `x`.

     Raises: `MathError.Error` with `Domain` if `isEmpty ls`. *)
  val imageOfMap :
      budget -> 'a linear_system * 'a scheme
      -> ('a scheme * 'a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
end
