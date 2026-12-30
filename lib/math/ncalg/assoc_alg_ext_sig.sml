(* Associative algebra extensions (`H90`) over arbitrary runtime fields
   `'k RingCtx.field_ctx` and maximal orders over `Z`.

   Extends Pillar 0's `AssocAlg` with arbitrary-field Jacobson radical (trace
   radical in char 0 and Frobenius powers in char `p`), central and primitive
   idempotents, Wedderburn-Malcev splitting, and Ivanyos-Ronyai / Friedrichs
   Round-2 maximal `Z`-orders and fractional/integral ideals.

   Area: Mathematics

   Equivalents: Magma V2.30 `H90` (`Associative Algebras`),
   `AssociativeAlgebra`, `JacobsonRadical`, `Centre`,
   `CentralIdempotents`, `WedderburnDecomposition`, `Order`, `MaximalOrder`,
   `pMaximalOrder`, `Discriminant`, `LeftIdeal`, `RightIdeal`, `TwoSidedIdeal`. *)
signature ASSOC_ALG_EXT =
sig
  (* ---- Types ---- *)

  (* Explicit algebra resource budget matching `NCALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  (* Finite-dimensional associative algebra over arbitrary `'k RingCtx.field_ctx`. *)
  type 'k t

  (* Element coordinate row vector of length `dim`. *)
  type 'k elt = 'k vector

  (* Sidedness classification for ideals of an associative algebra or order. *)
  datatype ideal_side =
      LeftIdeal       (* Closed under left multiplication. *)
    | RightIdeal      (* Closed under right multiplication. *)
    | TwoSidedIdeal   (* Closed under both left and right multiplication. *)

  (* Simple Wedderburn component of `A / J(A)` with central idempotent and projection. *)
  type 'k wedderburn_factor = {
    algebra : 'k t,                              (* Simple factor algebra `A_i`. *)
    projection : ('k elt, 'k elt) MathMap.hom,   (* Surjective algebra homomorphism `A -> A_i`. *)
    idempotent : 'k elt,                         (* Lifted central primitive idempotent `e_i` (mod `J(A)`). *)
    centerDim : int,                             (* Dimension `[Z(A_i) : K]` of the factor center. *)
    degree : int,                                (* Degree `n` where `dim_{Z(A_i)}(A_i) = n^2`. *)
    isSplitMatrix : bool                         (* `true` iff `A_i` is isomorphic to `M_n(Z(A_i))`. *)
  }

  (* Wedderburn-Malcev decomposition `A = S (+) J(A)` into semisimple subalgebra and radical. *)
  type 'k wedderburn_malcev = {
    radical : 'k VecSpace.t,                     (* Jacobson radical `J(A)` as a subspace of `A`. *)
    semisimpleQuotient : 'k t,                   (* Semisimple quotient `A / J(A)`. *)
    splittingBasisOpt : 'k MatCtx.mat option,    (* Basis of a splitting subalgebra `S <= A` when separable. *)
    factors : 'k wedderburn_factor list,         (* Simple Wedderburn factors of `A / J(A)`. *)
    isSeparable : bool                           (* `true` iff `A / J(A)` is separable over `K`. *)
  }

  (* Full-rank `Z`-order inside a finite-dimensional rational associative algebra `A / Q`. *)
  type z_order

  (* Left, right, or two-sided full-rank lattice ideal of a `z_order`. *)
  type z_ideal

  (* ---- Construction and adapters ---- *)

  (* `fromBasisProducts bdg (ctx, products)` validates associativity and builds an associative algebra over `ctx`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` if non-associative or malformed.

     Equivalents: Magma V2.30 `AssociativeAlgebra`. *)
  val fromBasisProducts : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k t

  (* `fromAssocGen alg` lifts an `AssocAlg.gen_alg` into `ASSOC_ALG_EXT.t`. *)
  val fromAssocGen : 'k AssocAlg.gen_alg -> 'k t

  (* `toAssocGen alg` exports `alg` as an `AssocAlg.gen_alg`. *)
  val toAssocGen : 'k t -> 'k AssocAlg.gen_alg

  (* `fromLegacyAssoc alg` lifts a Pillar 0 `AssocAlg.t` over `Q` into `Rational.t t`.

     Raises: `MathError.Error` with `Domain` if `AssocAlg.char alg <> 0`. *)
  val fromLegacyAssoc : AssocAlg.t -> Rational.t t

  (* `toLegacyAssocOpt alg` converts a rational `Rational.t t` to Pillar 0 `AssocAlg.t` when unital. *)
  val toLegacyAssocOpt : Rational.t t -> AssocAlg.t option

  (* `field alg` returns the underlying `RingCtx.field_ctx`. *)
  val field : 'k t -> 'k RingCtx.field_ctx

  (* `dim alg` returns the dimension `d` of `alg`. *)
  val dim : 'k t -> int

  (* `zero alg` returns the zero element of `alg`. *)
  val zero : 'k t -> 'k elt

  (* `oneOpt alg` returns `SOME 1` if `alg` is unital, else `NONE`. *)
  val oneOpt : 'k t -> 'k elt option

  (* `hasUnit alg` returns `true` iff `alg` is unital. *)
  val hasUnit : 'k t -> bool

  (* `basisElt (alg, i)` returns the `i`-th basis element `e_i`.

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val basisElt : 'k t * int -> 'k elt

  (* ---- Element arithmetic and polynomials ---- *)

  (* `add (alg, x, y)` computes `x + y`. *)
  val add : 'k t * 'k elt * 'k elt -> 'k elt

  (* `sub (alg, x, y)` computes `x - y`. *)
  val sub : 'k t * 'k elt * 'k elt -> 'k elt

  (* `neg (alg, x)` computes `-x`. *)
  val neg : 'k t * 'k elt -> 'k elt

  (* `scale (alg, c, x)` computes `c * x`. *)
  val scale : 'k t * 'k * 'k elt -> 'k elt

  (* `mul (alg, x, y)` computes `x * y`. *)
  val mul : 'k t * 'k elt * 'k elt -> 'k elt

  (* `pow (alg, x, n)` computes `x^n` for signed integer `n` (`n <= 0` requires unit).

     Raises: `MathError.Error` with `DivByZero` or `Domain` if `x` is not invertible when `n < 0`. *)
  val pow : 'k t * 'k elt * IntInf.int -> 'k elt

  (* `invOpt (alg, x)` returns `SOME (x^-1)` if `x` is invertible in unital `alg`, else `NONE`. *)
  val invOpt : 'k t * 'k elt -> 'k elt option

  (* `leftDivOpt (alg, x, y)` returns `SOME z` with `x * z = y`, or `NONE`. *)
  val leftDivOpt : 'k t * 'k elt * 'k elt -> 'k elt option

  (* `rightDivOpt (alg, x, y)` returns `SOME z` with `z * y = x`, or `NONE`. *)
  val rightDivOpt : 'k t * 'k elt * 'k elt -> 'k elt option

  (* `evalPoly (alg, poly, x)` evaluates scalar polynomial `poly(x)` in `alg`. *)
  val evalPoly : 'k t * 'k PolyCtx.poly * 'k elt -> 'k elt

  (* `leftMulMatrix (alg, x)` returns `L_x` with `v * L_x = x * v`. *)
  val leftMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat

  (* `rightMulMatrix (alg, x)` returns `R_x` with `v * R_x = v * x`. *)
  val rightMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat

  (* `charPoly (alg, x)` computes the regular characteristic polynomial `det(t*I - R_x)`. *)
  val charPoly : 'k t * 'k elt -> 'k PolyCtx.poly

  (* `minPoly (alg, x)` computes the monic minimal polynomial of `x` over `field alg`. *)
  val minPoly : 'k t * 'k elt -> 'k PolyCtx.poly

  (* `trace (alg, x)` returns the regular trace `tr(R_x)`. *)
  val trace : 'k t * 'k elt -> 'k

  (* `norm (alg, x)` returns the regular norm `det(R_x)`. *)
  val norm : 'k t * 'k elt -> 'k

  (* ---- Radical, center, idempotents, and Wedderburn-Malcev over arbitrary fields ---- *)

  (* `isCommutative alg` tests commutativity of `alg`. *)
  val isCommutative : 'k t -> bool

  (* `jacobsonRadical bdg alg` computes `J(alg)` via Dickson trace radical (char `0`) or Cohen-Ivanyos-Wales Frobenius powers (char `p`).

     Equivalents: Magma V2.30 `JacobsonRadical`. *)
  val jacobsonRadical : budget -> 'k t -> 'k VecSpace.t

  (* `radicalSeries bdg alg` returns the descending radical powers `[J(A), J(A)^2, ..., 0]`. *)
  val radicalSeries : budget -> 'k t -> 'k VecSpace.t list

  (* `isSemisimple bdg alg` returns `true` iff `jacobsonRadical bdg alg` is zero.

     Equivalents: Magma V2.30 `IsSemisimple`. *)
  val isSemisimple : budget -> 'k t -> bool

  (* `isSimple bdg alg` returns `true` iff `alg` is nonzero, semisimple, and has a single central primitive idempotent.

     Equivalents: Magma V2.30 `IsSimple`. *)
  val isSimple : budget -> 'k t -> bool

  (* `center alg` computes `{centerAlg, basis, inclusion}` for the center `Z(alg)`.

     Equivalents: Magma V2.30 `Centre`. *)
  val center : 'k t -> {centerAlg : 'k t, basis : 'k MatCtx.mat, inclusion : ('k elt, 'k elt) MathMap.hom}

  (* `centralPrimitiveIdempotents bdg factorPoly alg` computes orthogonal central primitive idempotents of `alg / J(alg)` lifted modulo `J(alg)`.

     Equivalents: Magma V2.30 `CentralIdempotents`. *)
  val centralPrimitiveIdempotents :
      budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k t -> 'k elt list

  (* `centralPrimitiveIdempotentsFinite bdg ffCtx alg` computes central primitive idempotents over finite field `ffCtx`. *)
  val centralPrimitiveIdempotentsFinite : budget -> 'k RingCtx.finite_field_ctx -> 'k t -> 'k elt list

  (* `centralPrimitiveIdempotentsRat bdg alg` computes central primitive idempotents over `Q`. *)
  val centralPrimitiveIdempotentsRat : budget -> Rational.t t -> Rational.t elt list

  (* `wedderburnMalcev bdg factorPoly alg` computes the Wedderburn-Malcev decomposition and separable splitting of `alg`.

     Equivalents: Magma V2.30 `WedderburnDecomposition`, `DirectSumDecomposition`. *)
  val wedderburnMalcev :
      budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k t -> 'k wedderburn_malcev

  (* `wedderburnMalcevFinite bdg ffCtx alg` computes the Wedderburn-Malcev decomposition over finite field `ffCtx`. *)
  val wedderburnMalcevFinite : budget -> 'k RingCtx.finite_field_ctx -> 'k t -> 'k wedderburn_malcev

  (* `wedderburnMalcevRat bdg alg` computes the Wedderburn-Malcev decomposition over `Q`. *)
  val wedderburnMalcevRat : budget -> Rational.t t -> Rational.t wedderburn_malcev

  (* `subalgebra bdg (alg, gens)` constructs the associative subalgebra generated by `gens`. *)
  val subalgebra : budget -> 'k t * 'k elt list -> {subalg : 'k t, basis : 'k MatCtx.mat, inclusion : ('k elt, 'k elt) MathMap.hom}

  (* `quotient (alg, idealBasis)` constructs `alg / I` for a two-sided ideal with row basis `idealBasis`.

     Raises: `MathError.Error` with `Domain` if `idealBasis` does not span a two-sided ideal. *)
  val quotient : 'k t * 'k MatCtx.mat -> {quot : 'k t, projection : ('k elt, 'k elt) MathMap.hom}

  (* `directSum (a1, a2)` constructs `a1 (+) a2`. *)
  val directSum : 'k t * 'k t -> 'k t

  (* `tensorProduct bdg (a1, a2)` constructs `a1 (x) a2`. *)
  val tensorProduct : budget -> 'k t * 'k t -> 'k t

  (* `opposite alg` constructs the opposite associative algebra `alg^op`. *)
  val opposite : 'k t -> 'k t

  (* `algebraCtx alg` exposes `alg` as a `RingCtx.algebra_ctx`. *)
  val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx

  (* `ringCtx alg` exposes unital `alg` as a `RingCtx.ring_ctx`.

     Raises: `MathError.Error` with `Domain` if `alg` is not unital. *)
  val ringCtx : 'k t -> 'k elt RingCtx.ring_ctx

  (* ---- Orders over Z (Ivanyos-Ronyai / Friedrichs Round-2) ---- *)

  (* `orderFromBasis (alg, basisMat)` constructs a validated `Z`-order in `alg` spanned over `Z` by rows of `basisMat`.

     Raises: `MathError.Error` with `Domain` or `Singular` if `basisMat` is not full rank or not closed under multiplication or missing `1`.

     Equivalents: Magma V2.30 `Order`. *)
  val orderFromBasis : Rational.t t * RatMat.t -> z_order

  (* `naturalOrder alg` builds the `Z`-order generated by the standard basis of `alg` when structure constants are integral.

     Raises: `MathError.Error` with `Domain` if structure constants are non-integral or `1` is not in the lattice. *)
  val naturalOrder : Rational.t t -> z_order

  (* `orderAmbient ord` returns the ambient rational associative algebra `A / Q` of `ord`. *)
  val orderAmbient : z_order -> Rational.t t

  (* `orderBasis ord` returns the `d`-by-`d` rational basis matrix whose rows generate `ord` over `Z`. *)
  val orderBasis : z_order -> RatMat.t

  (* `orderDiscriminant ord` returns the integer discriminant `det(tr(w_i * w_j))` of `ord`.

     Equivalents: Magma V2.30 `Discriminant`. *)
  val orderDiscriminant : z_order -> IntInf.int

  (* `pMaximalOrder bdg (ord, p)` computes a `p`-maximal overorder of `ord` via Ivanyos-Ronyai / Friedrichs Round-2.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime, or `Domain` if ambient algebra is not semisimple.

     Equivalents: Magma V2.30 `pMaximalOrder`. *)
  val pMaximalOrder : budget -> z_order * IntInf.int -> z_order

  (* `maximalOrder bdg ord` computes a global maximal `Z`-order containing `ord` across all primes dividing its discriminant.

     Raises: `MathError.Error` with `Domain` if the ambient algebra is not semisimple.

     Equivalents: Magma V2.30 `MaximalOrder`. *)
  val maximalOrder : budget -> z_order -> z_order

  (* `isMaximalOrder bdg ord` returns `true` iff `ord` is a maximal `Z`-order in `orderAmbient ord`.

     Equivalents: Magma V2.30 `IsMaximal`. *)
  val isMaximalOrder : budget -> z_order -> bool

  (* `orderIdeal (ord, side, gens)` constructs the integral/fractional `ord`-ideal generated by rational coordinate vectors `gens`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `gens` fails to span a full-rank lattice.

     Equivalents: Magma V2.30 `lideal`, `rideal`, `ideal`. *)
  val orderIdeal : z_order * ideal_side * Rational.t vector list -> z_ideal

  (* `idealBasis id` returns the rational row-HNF basis matrix of lattice ideal `id` in ambient coordinates. *)
  val idealBasis : z_ideal -> RatMat.t

  (* `idealNorm id` returns the rational index `[ord : id]` of ideal `id` relative to its defining order.

     Equivalents: Magma V2.30 `Norm`. *)
  val idealNorm : z_ideal -> Rational.t

  (* `idealMul (i1, i2)` computes the lattice product ideal `i1 * i2`. *)
  val idealMul : z_ideal * z_ideal -> z_ideal

  (* `idealAdd (i1, i2)` computes the lattice sum `i1 + i2`. *)
  val idealAdd : z_ideal * z_ideal -> z_ideal

  (* `idealMeet (i1, i2)` computes the lattice intersection `i1 cap i2`. *)
  val idealMeet : z_ideal * z_ideal -> z_ideal

  (* `leftOrder id` computes the left multiplicator order `{x in A : x * id <= id}`.

     Equivalents: Magma V2.30 `LeftOrder`. *)
  val leftOrder : z_ideal -> z_order

  (* `rightOrder id` computes the right multiplicator order `{x in A : id * x <= id}`.

     Equivalents: Magma V2.30 `RightOrder`. *)
  val rightOrder : z_ideal -> z_order
end
