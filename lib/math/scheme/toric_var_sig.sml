(* Brown-Kasprzyk toric varieties over `Cone` and `Polytope`: fans, dual
   lattices, Cox rings, Weil/Cartier divisors, Mori/Nef cones, and resolutions.

   Computes divisor class and Picard groups as `AbelianGroup.t`, Riemann-Roch
   section bases via lattice points `P_D cap M` of section polytopes, Mori and
   Nef cones, smooth resolutions via star subdivisions, and toric morphisms.

   Area: Mathematics

   Equivalents: Magma V2.30 H129 `ToricVariety`, `Fan`, `CoxRing`, `Divisor`,
   `IsCartier`, `IsQCartier`, `IsNef`, `IsAmple`, `Polyhedron`,
   `RiemannRochBasis`, `DivisorClassGroup`, `PicardGroup`, `IsNonsingular`,
   `IsSimplicial`, `IsComplete`, `IsProjective`, `IsFano`, `MoriCone`,
   `NefCone`, `Resolution`, `ToricMap`. *)
signature TORIC_VAR =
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

  (* Algebraic scheme handle matching `SCHEME.scheme` (refined via `where type`). *)
  type 'a scheme

  (* Immutable toric variety `X_Sigma` defined by a `Cone.fan` in lattice `N = Z^d`. *)
  type toric_var

  (* Torus-invariant Weil divisor `D = sum a_rho * D_rho` on a toric variety. *)
  type toric_divisor

  (* Toric morphism `phi : X_1 -> X_2` induced by a fan-compatible lattice homomorphism `N_1 -> N_2`. *)
  type toric_map

  (* Dual lattice pair `(N, M = Hom(N, Z))` of a toric variety. *)
  type lattice_pair = {
    dim : int,       (* Lattice rank `d = dim X`. *)
    nName : string,  (* Display name of the fan lattice `N`. *)
    mName : string   (* Display name of the character lattice `M`. *)
  }

  (* Cox homogeneous coordinate ring presentation of a toric variety. *)
  type cox_ring_data = {
    ringSpec : MPoly.ring_spec,        (* Cox polynomial ring variable specification `K[x_1, ..., x_r]`. *)
    gradingMatrix : IntMat.t,          (* Divisor-class grading matrix of Cox variables. *)
    irrelevantIdealGens : int list list, (* Squarefree monomial generators of the irrelevant ideal `B(Sigma)` as ray index sets. *)
    divisorClassGroup : AbelianGroup.t (* Divisor class group `Cl(X)` grading the Cox ring. *)
  }

  (* Combined Weil divisor class group and Cartier Picard group invariants. *)
  type picard_info = {
    classGroup : AbelianGroup.t,   (* Weil divisor class group `Cl(X)`. *)
    picardGroup : AbelianGroup.t,  (* Cartier Picard group `Pic(X) <= Cl(X)`. *)
    picardRank : int,              (* Free rank `rho(X) = rank Pic(X)`. *)
    classRank : int                (* Free rank of `Cl(X)`. *)
  }

  (* ---- Construction and standard toric varieties ---- *)

  (* `fromFan (f, varNames)` builds the toric variety `X_f` with Cox variable names `varNames` (one per ray of `f`).

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length varNames <> length (Cone.fanRays f)`.

     Equivalents: Magma V2.30 H129 `ToricVariety(F)`. *)
  val fromFan : Cone.fan * string vector -> toric_var

  (* `fromPolytope (p, varNames)` builds the projective toric variety of the inner normal fan of lattice polytope `p`.

     Raises: `MathError.Error` with `Domain` if `p` is not full-dimensional or `DimensionMismatch`.

     Equivalents: Magma V2.30 H129 `ToricVariety(P)`. *)
  val fromPolytope : Polytope.t * string vector -> toric_var

  (* `fromFanoPolytope (p, varNames)` builds the Fano toric variety of the face-spanning fan of Fano polytope `p`.

     Raises: `MathError.Error` with `Domain` if the origin is not strictly interior to `p`, or `DimensionMismatch`.

     Equivalents: Magma V2.30 H129 `ToricVariety(Dual(P))`. *)
  val fromFanoPolytope : Polytope.t * string vector -> toric_var

  (* `fromCone (c, varNames)` builds the affine toric variety `Spec K[c^v cap M]` of pointed cone `c`.

     Raises: `MathError.Error` with `Domain` if `c` is not pointed, or `DimensionMismatch`.

     Equivalents: Magma V2.30 H129 `ToricVariety(C)`. *)
  val fromCone : Cone.t * string vector -> toric_var

  (* `projectiveSpace n` constructs `P^n` (`n >= 1`) as a smooth complete toric variety.

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: Magma V2.30 H129 `ProjectiveSpace`. *)
  val projectiveSpace : int -> toric_var

  (* `weightedProjectiveSpace weights` constructs `P(w_0, ..., w_n)` as a complete simplicial toric variety.

     Raises: `MathError.Error` with `Domain` if fewer than 2 weights or any weight is `<= 0`.

     Equivalents: Magma V2.30 H129 `WeightedProjectiveSpace`. *)
  val weightedProjectiveSpace : int vector -> toric_var

  (* `hirzebruchSurface r` constructs the Hirzebruch surface `F_r` (`r >= 0`) as a smooth projective toric surface.

     Raises: `MathError.Error` with `Domain` if `r < 0`.

     Equivalents: Magma V2.30 H129 `HirzebruchSurface`. *)
  val hirzebruchSurface : int -> toric_var

  (* `product (x1, x2)` constructs the product toric variety `x1 x x2` from the product fan.

     Equivalents: Magma V2.30 H129 `DirectProduct`. *)
  val product : toric_var * toric_var -> toric_var

  (* `fromPolytopeHook hook (dim, id)` queries external polytope table `hook (dim, id)` and builds its Fano toric variety.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val fromPolytopeHook : Polytope.polytope_hook -> int * int -> toric_var option

  (* ---- Fan, Cox ring, and structural predicates ---- *)

  (* `dimension x` returns the algebraic dimension `d = Cone.fanAmbientDim (fan x)`.

     Equivalents: Magma V2.30 H129 `Dimension`. *)
  val dimension : toric_var -> int

  (* `fan x` returns the defining `Cone.fan` of toric variety `x`.

     Equivalents: Magma V2.30 H129 `Fan`. *)
  val fan : toric_var -> Cone.fan

  (* `rays x` returns the ordered primitive ray generators of `fan x` in `N = Z^d`.

     Equivalents: Magma V2.30 H129 `Rays`. *)
  val rays : toric_var -> IntInf.int vector list

  (* `maximalCones x` returns the maximal cones of `fan x`.

     Equivalents: Magma V2.30 H129 `Cones`. *)
  val maximalCones : toric_var -> Cone.t list

  (* `dualLattices x` returns the dual lattice pair `(N, M)` metadata of `x`. *)
  val dualLattices : toric_var -> lattice_pair

  (* `coxRing x` computes the Cox homogeneous coordinate ring presentation of `x`.

     Equivalents: Magma V2.30 H129 `CoxRing`. *)
  val coxRing : toric_var -> cox_ring_data

  (* `coxVarNames x` returns the vector of Cox coordinate variable names of `x`. *)
  val coxVarNames : toric_var -> string vector

  (* `isSmooth x` returns `true` iff every cone of `fan x` is smooth (unimodular).

     Equivalents: Magma V2.30 H129 `IsNonsingular`, `IsSmooth`. *)
  val isSmooth : toric_var -> bool

  (* `isSimplicial x` returns `true` iff every cone of `fan x` is simplicial (i.e. `x` is Q-factorial).

     Equivalents: Magma V2.30 H129 `IsSimplicial`, `IsQFactorial`. *)
  val isSimplicial : toric_var -> bool

  (* `isComplete x` returns `true` iff `fan x` covers all of `N_Q`.

     Equivalents: Magma V2.30 H129 `IsComplete`. *)
  val isComplete : toric_var -> bool

  (* `isProjective bdg x` tests whether `x` admits a strictly convex piecewise-linear support function (nonempty ample cone).

     Equivalents: Magma V2.30 H129 `IsProjective`. *)
  val isProjective : budget -> toric_var -> bool

  (* `isFano bdg x` tests whether the anticanonical divisor `-K_x` is ample.

     Equivalents: Magma V2.30 H129 `IsFano`. *)
  val isFano : budget -> toric_var -> bool

  (* `isWeakFano bdg x` tests whether `-K_x` is nef and big.

     Equivalents: Magma V2.30 H129 `IsWeakFano`. *)
  val isWeakFano : budget -> toric_var -> bool

  (* `isGorenstein x` returns `true` iff `K_x` is a Cartier divisor.

     Equivalents: Magma V2.30 H129 `IsGorenstein`. *)
  val isGorenstein : toric_var -> bool

  (* `isAffine x` returns `true` iff `fan x` consists of the faces of a single pointed cone.

     Equivalents: Magma V2.30 H129 `IsAffine`. *)
  val isAffine : toric_var -> bool

  (* `eulerCharacteristic x` returns the topological Euler characteristic of complete simplicial toric variety `x`.

     Raises: `MathError.Error` with `Domain` if `x` is not complete. *)
  val eulerCharacteristic : toric_var -> int

  (* `bettiNumbers x` returns `[b_0, b_2, ..., b_{2d}]` from the `h`-vector of smooth projective `x`.

     Raises: `MathError.Error` with `Domain` if `x` is not complete and simplicial. *)
  val bettiNumbers : toric_var -> int list

  (* ---- Toric Weil/Cartier divisors, class and Picard groups, and Riemann-Roch ---- *)

  (* `zeroDivisor x` returns the zero torus-invariant divisor on `x`. *)
  val zeroDivisor : toric_var -> toric_divisor

  (* `rayDivisor (x, idx)` returns the prime torus-invariant divisor `D_idx` for 0-based ray `idx`.

     Raises: `MathError.Error` with `Domain` if `idx` is out of range.

     Equivalents: Magma V2.30 H129 `Divisor(X, i)`. *)
  val rayDivisor : toric_var * int -> toric_divisor

  (* `divisorFromCoeffs (x, cs)` constructs `sum cs[i] * D_i` on `x`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length cs <> length (rays x)`.

     Equivalents: Magma V2.30 H129 `Divisor(X, cs)`. *)
  val divisorFromCoeffs : toric_var * IntInf.int vector -> toric_divisor

  (* `canonicalDivisor x` returns the canonical divisor `K_x = -sum D_rho`.

     Equivalents: Magma V2.30 H129 `CanonicalDivisor`. *)
  val canonicalDivisor : toric_var -> toric_divisor

  (* `anticanonicalDivisor x` returns the anticanonical divisor `-K_x = sum D_rho`. *)
  val anticanonicalDivisor : toric_var -> toric_divisor

  (* `divisorCoeffs d` returns the integer ray multiplicity vector of `d`. *)
  val divisorCoeffs : toric_divisor -> IntInf.int vector

  (* `varietyOfDivisor d` returns the parent toric variety of `d`. *)
  val varietyOfDivisor : toric_divisor -> toric_var

  (* `addDivisor (d1, d2)` returns `d1 + d2`.

     Raises: `MathError.Error` with `RingMismatch` if varieties differ. *)
  val addDivisor : toric_divisor * toric_divisor -> toric_divisor

  (* `subDivisor (d1, d2)` returns `d1 - d2`.

     Raises: `MathError.Error` with `RingMismatch` if varieties differ. *)
  val subDivisor : toric_divisor * toric_divisor -> toric_divisor

  (* `scaleDivisor (k, d)` returns `k * d`. *)
  val scaleDivisor : IntInf.int * toric_divisor -> toric_divisor

  (* `isCartier d` tests whether `d` is a Cartier divisor (integral support function on every maximal cone).

     Equivalents: Magma V2.30 H129 `IsCartier`. *)
  val isCartier : toric_divisor -> bool

  (* `isQCartier d` tests whether some positive integer multiple of `d` is Cartier.

     Equivalents: Magma V2.30 H129 `IsQCartier`. *)
  val isQCartier : toric_divisor -> bool

  (* `cartierIndex d` returns `SOME r` for the minimal `r >= 1` with `r * d` Cartier, or `NONE` if not Q-Cartier.

     Equivalents: Magma V2.30 H129 `CartierIndex`. *)
  val cartierIndex : toric_divisor -> IntInf.int option

  (* `isNef bdg d` tests whether Q-Cartier divisor `d` is nef (convex piecewise-linear support function).

     Equivalents: Magma V2.30 H129 `IsNef`. *)
  val isNef : budget -> toric_divisor -> bool

  (* `isAmple bdg d` tests whether Q-Cartier divisor `d` is ample (strictly convex support function).

     Equivalents: Magma V2.30 H129 `IsAmple`. *)
  val isAmple : budget -> toric_divisor -> bool

  (* `isEffective d` returns `true` iff every ray coefficient of `d` is non-negative.

     Equivalents: Magma V2.30 H129 `IsEffective`. *)
  val isEffective : toric_divisor -> bool

  (* `isLinearlyEquivalent (d1, d2)` returns `SOME m` in `M` with `d1 - d2 = div(chi^m)`, or `NONE`.

     Raises: `MathError.Error` with `RingMismatch` if varieties differ.

     Equivalents: Magma V2.30 H129 `IsLinearlyEquivalent`. *)
  val isLinearlyEquivalent : toric_divisor * toric_divisor -> IntInf.int vector option

  (* `sectionPolytope bdg d` computes the section polytope `P_d = {m in M_Q : <m, u_rho> >= -a_rho}`.

     Raises: `MathError.Error` with `Domain` if `P_d` is unbounded (non-complete variety) or `Budget`.

     Equivalents: Magma V2.30 H129 `Polyhedron(D)`. *)
  val sectionPolytope : budget -> toric_divisor -> Polytope.t

  (* `riemannRochBasis bdg d` returns the lattice points `P_d cap M` indexing the global section basis `H^0(X, O(d))`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 H129 `RiemannRochBasis`. *)
  val riemannRochBasis : budget -> toric_divisor -> IntInf.int vector list

  (* `riemannRochDim bdg d` computes `h^0(X, O(d)) = |P_d cap M|`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val riemannRochDim : budget -> toric_divisor -> int

  (* `divisorClassGroup x` computes the Weil divisor class group `Cl(x)` as an `AbelianGroup.t`.

     Equivalents: Magma V2.30 H129 `DivisorClassGroup`. *)
  val divisorClassGroup : toric_var -> AbelianGroup.t

  (* `picardGroup x` computes the Cartier Picard group `Pic(x)` as an `AbelianGroup.t`.

     Equivalents: Magma V2.30 H129 `PicardGroup`. *)
  val picardGroup : toric_var -> AbelianGroup.t

  (* `picardInfo x` returns `Cl(x)`, `Pic(x)`, and their free ranks together. *)
  val picardInfo : toric_var -> picard_info

  (* `selfIntersection bdg d` computes the top self-intersection `D^d` of nef Q-Cartier divisor `d` via normalized volume of `P_d`.

     Raises: `MathError.Error` with `Domain` if `d` is not nef on a complete variety, or `Budget`.

     Equivalents: Magma V2.30 H129 `SelfIntersection`. *)
  val selfIntersection : budget -> toric_divisor -> Rational.t

  (* ---- Mori/Nef cones, toric resolutions, and toric morphisms ---- *)

  (* `effectiveCone bdg x` computes the effective divisor cone in `Cl(x) (x) Q`.

     Equivalents: Magma V2.30 H129 `EffectiveCone`. *)
  val effectiveCone : budget -> toric_var -> Cone.t

  (* `nefCone bdg x` computes the nef cone `Nef(x)` inside `Pic(x) (x) Q`.

     Equivalents: Magma V2.30 H129 `NefCone`. *)
  val nefCone : budget -> toric_var -> Cone.t

  (* `moriCone bdg x` computes the Mori cone `NE(x)` of effective 1-cycles as the polar dual of `Nef(x)`.

     Equivalents: Magma V2.30 H129 `MoriCone`. *)
  val moriCone : budget -> toric_var -> Cone.t

  (* `resolution bdg x` computes a smooth toric resolution `(x', pi : x' -> x)` via iterated star subdivisions.

     Raises: `MathError.Error` with `Budget` if cone count exceeds `#maxFanCones bdg`.

     Equivalents: Magma V2.30 H129 `Resolution`, `Resolve`. *)
  val resolution : budget -> toric_var -> toric_var * toric_map

  (* `blowupRay bdg (x, ray)` performs toric blowup along primitive lattice vector `ray` via `Cone.starSubdivision`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`.

     Equivalents: Magma V2.30 H129 `Blowup`. *)
  val blowupRay : budget -> toric_var * IntInf.int vector -> toric_var * toric_map

  (* `toricMap (src, dst, latMat)` validates that row-acting integer matrix `latMat : N_src -> N_dst` respects fans and builds a `toric_map`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `latMat` fails fan compatibility.

     Equivalents: Magma V2.30 H129 `ToricMap`. *)
  val toricMap : toric_var * toric_var * IntMat.t -> toric_map

  (* `mapSource phi` returns the source toric variety of `phi`. *)
  val mapSource : toric_map -> toric_var

  (* `mapTarget phi` returns the target toric variety of `phi`. *)
  val mapTarget : toric_map -> toric_var

  (* `mapMatrix phi` returns the lattice homomorphism matrix `N_src -> N_dst` of `phi`. *)
  val mapMatrix : toric_map -> IntMat.t

  (* `composeToricMap (phi, psi)` composes `phi : X -> Y` followed by `psi : Y -> Z`.

     Raises: `MathError.Error` with `Domain` if `mapTarget phi` and `mapSource psi` disagree. *)
  val composeToricMap : toric_map * toric_map -> toric_map

  (* `isBirationalMap phi` returns `true` iff `mapMatrix phi` is unimodular (`det = +/- 1`). *)
  val isBirationalMap : toric_map -> bool

  (* `isProperMap phi` returns `true` iff the preimage of the support of `mapTarget phi` equals the support of `mapSource phi`. *)
  val isProperMap : toric_map -> bool

  (* `pullbackDivisor (phi, d)` pulls back Cartier divisor `d` on `mapTarget phi` to `mapSource phi`.

     Raises: `MathError.Error` with `Domain` if `d` is not Cartier or does not lie on `mapTarget phi`.

     Equivalents: Magma V2.30 H129 `Pullback`. *)
  val pullbackDivisor : toric_map * toric_divisor -> toric_divisor

  (* `toProjectiveScheme bdg fctx d` embeds `varietyOfDivisor d` into `P^{|P_d cap M| - 1}` over `fctx` via ample divisor `d`.

     Raises: `MathError.Error` with `Domain` if `d` is not very ample or `Budget`. *)
  val toProjectiveScheme :
      budget -> 'a RingCtx.field_ctx -> toric_divisor
      -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
end
