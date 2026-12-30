(* Typed Magma V2.30 associative algebra and `Z`-order facade (`H90`: `AlgAss`),
   wrapping `ASSOC_ALG_EXT` and `ASSOC_ALG`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H90` (`Associative Algebras`),
   `AssociativeAlgebra`, `JacobsonRadical`, `Centre`, `IsSemisimple`,
   `IsSimple`, `CentralIdempotents`, `WedderburnDecomposition`, `Order`,
   `MaximalOrder`, `pMaximalOrder`, `Discriminant`, `LeftOrder`, `RightOrder`. *)
signature MAGMA_ALG_ASS =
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

  (* Associative algebra handle (`ASSOC_ALG_EXT.t`, refined via `where type`). *)
  type 'k alg

  (* Rational algebra `Z`-order (`ASSOC_ALG_EXT.z_order`, refined via `where type`). *)
  type z_order

  (* Lattice ideal of a `Z`-order (`ASSOC_ALG_EXT.z_ideal`, refined via `where type`). *)
  type z_ideal

  (* Wedderburn-Malcev decomposition summary (`ASSOC_ALG_EXT.wedderburn_malcev`, refined via `where type`). *)
  type 'k wedderburn

  (* ---- Construction and structure over arbitrary fields ---- *)

  (* `AssociativeAlgebra bdg (ctx, table)` validates associativity and constructs an associative algebra.

     Equivalents: Magma V2.30 `AssociativeAlgebra`. *)
  val AssociativeAlgebra : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k alg

  (* `Dimension a` returns `dim(a)`. *)
  val Dimension : 'k alg -> int

  (* `JacobsonRadical bdg a` returns the Jacobson radical `J(a)` as a `VecSpace.t`. *)
  val JacobsonRadical : budget -> 'k alg -> 'k VecSpace.t

  (* `IsSemisimple bdg a` tests whether `J(a) = 0`. *)
  val IsSemisimple : budget -> 'k alg -> bool

  (* `IsSimple bdg a` tests whether `a` is a simple associative algebra. *)
  val IsSimple : budget -> 'k alg -> bool

  (* `Centre a` returns `(centerAlg, inclusion)` for `Z(a)`. *)
  val Centre : 'k alg -> 'k alg * ('k vector, 'k vector) MathMap.hom

  (* `CentralIdempotents bdg factorPoly a` returns orthogonal central primitive idempotents of `a`. *)
  val CentralIdempotents : budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k alg -> 'k vector list

  (* `CentralIdempotentsFinite bdg ffCtx a` returns central primitive idempotents over finite field `ffCtx`. *)
  val CentralIdempotentsFinite : budget -> 'k RingCtx.finite_field_ctx -> 'k alg -> 'k vector list

  (* `WedderburnDecomposition bdg factorPoly a` computes the Wedderburn-Malcev decomposition of `a`. *)
  val WedderburnDecomposition : budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k alg -> 'k wedderburn

  (* `WedderburnDecompositionFinite bdg ffCtx a` computes the Wedderburn-Malcev decomposition over finite field `ffCtx`. *)
  val WedderburnDecompositionFinite : budget -> 'k RingCtx.finite_field_ctx -> 'k alg -> 'k wedderburn

  (* `WedderburnDecompositionRat bdg a` computes the Wedderburn-Malcev decomposition over `Q`. *)
  val WedderburnDecompositionRat : budget -> Rational.t alg -> Rational.t wedderburn

  (* `MinimalPolynomial (a, x)` returns the minimal polynomial of `x` in `a`. *)
  val MinimalPolynomial : 'k alg * 'k vector -> 'k PolyCtx.poly

  (* `CharacteristicPolynomial (a, x)` returns the regular characteristic polynomial of `x` in `a`. *)
  val CharacteristicPolynomial : 'k alg * 'k vector -> 'k PolyCtx.poly

  (* `Trace (a, x)` returns the regular trace of `x`. *)
  val Trace : 'k alg * 'k vector -> 'k

  (* `Norm (a, x)` returns the regular norm of `x`. *)
  val Norm : 'k alg * 'k vector -> 'k

  (* ---- Maximal Z-orders and ideals ---- *)

  (* `Order (a, basisMat)` constructs a validated `Z`-order in rational associative algebra `a`. *)
  val Order : Rational.t alg * RatMat.t -> z_order

  (* `Discriminant ord` returns the integer discriminant of `ord`. *)
  val Discriminant : z_order -> IntInf.int

  (* `pMaximalOrder bdg (ord, p)` computes a `p`-maximal overorder of `ord` via Round-2. *)
  val pMaximalOrder : budget -> z_order * IntInf.int -> z_order

  (* `MaximalOrder bdg ord` computes a global maximal `Z`-order containing `ord`. *)
  val MaximalOrder : budget -> z_order -> z_order

  (* `IsMaximal bdg ord` tests whether `ord` is a maximal `Z`-order. *)
  val IsMaximal : budget -> z_order -> bool

  (* `LeftIdeal (ord, gens)` constructs a full-rank left `ord`-ideal from rational generators `gens`. *)
  val LeftIdeal : z_order * Rational.t vector list -> z_ideal

  (* `RightIdeal (ord, gens)` constructs a full-rank right `ord`-ideal from rational generators `gens`. *)
  val RightIdeal : z_order * Rational.t vector list -> z_ideal

  (* `TwoSidedIdeal (ord, gens)` constructs a full-rank two-sided `ord`-ideal from rational generators `gens`. *)
  val TwoSidedIdeal : z_order * Rational.t vector list -> z_ideal

  (* `LeftOrder id` returns the left multiplicator order of `id`. *)
  val LeftOrder : z_ideal -> z_order

  (* `RightOrder id` returns the right multiplicator order of `id`. *)
  val RightOrder : z_ideal -> z_order
end
