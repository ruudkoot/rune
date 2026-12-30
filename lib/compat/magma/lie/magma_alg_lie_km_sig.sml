(* Typed Magma V2.30 Kac-Moody Lie algebra compatibility facade (`H111`:
   `MagmaAlgLieKM`), wrapping `KAC_MOODY` for generalized Cartan matrices,
   Peterson/Berman-Moody root multiplicities, affine algebras, and Weyl-Kac
   characters.

   Area: Mathematics

   Equivalents: Magma V2.30 `H111` (`Kac-Moody Lie Algebras`),
   `KacMoodyLieAlgebra`, `AffineLieAlgebra`, `CartanMatrix`, `IsRealRoot`,
   `IsImaginaryRoot`, `RootMultiplicity`, `NullRoot`, `WeylKacCharacter`. *)
signature MAGMA_ALG_LIE_KM =
sig
  (* ---- Types ---- *)

  (* Explicit Lie-theory resource budget matching `LIE_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  (* Kac-Moody Lie algebra handle (`KAC_MOODY.t`, refined via `where type`). *)
  type km_alg

  (* Root record matching `KAC_MOODY.km_root`. *)
  type km_root = {
    coords : IntInf.int vector,
    height : IntInf.int,
    isReal : bool,
    normSquared : Rational.t,
    multiplicity : IntInf.int
  }

  (* Weight multiplicity pair matching `KAC_MOODY.weight_mult`. *)
  type weight_mult = {
    weight : IntInf.int vector,
    mult : IntInf.int
  }

  (* Affine algebra element matching `KAC_MOODY.affine_elt`. *)
  type affine_elt = {
    finitePart : (int * Rational.t vector) list,
    centralCoeff : Rational.t,
    derivationCoeff : Rational.t
  }

  (* Default Lie-theory resource budget. *)
  val DefaultBudget : budget

  (* ---- Construction, roots, multiplicities, affine brackets, and characters ---- *)

  (* `KacMoodyLieAlgebra bdg mat` constructs the Kac-Moody algebra for generalized Cartan matrix `mat`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`.

     Equivalents: Magma V2.30 `KacMoodyLieAlgebra`. *)
  val KacMoodyLieAlgebra : budget -> IntMat.t -> km_alg

  (* `AffineLieAlgebra bdg name` constructs the untwisted affine Kac-Moody algebra `g~` for finite `name`.

     Equivalents: Magma V2.30 `AffineLieAlgebra`. *)
  val AffineLieAlgebra : budget -> string -> km_alg

  (* `TwistedAffineLieAlgebra bdg (name, order)` constructs twisted affine Kac-Moody algebra `X_n^(order)`. *)
  val TwistedAffineLieAlgebra : budget -> string * int -> km_alg

  (* `CartanMatrix km` returns the generalized Cartan matrix of `km`. *)
  val CartanMatrix : km_alg -> IntMat.t

  (* `Rank km` returns the simple-root rank of `km`. *)
  val Rank : km_alg -> int

  (* `IsFiniteType km` tests whether `km` is of finite type. *)
  val IsFiniteType : km_alg -> bool

  (* `IsAffineType km` tests whether `km` is of affine type. *)
  val IsAffineType : km_alg -> bool

  (* `IsIndefiniteType km` tests whether `km` is of indefinite type. *)
  val IsIndefiniteType : km_alg -> bool

  (* `IsSymmetrizable km` tests whether the GCM of `km` is symmetrizable. *)
  val IsSymmetrizable : km_alg -> bool

  (* `IsRealRoot bdg (km, alpha)` tests whether `alpha` is a real root of `km`. *)
  val IsRealRoot : budget -> km_alg * IntInf.int vector -> bool

  (* `IsImaginaryRoot bdg (km, alpha)` tests whether `alpha` is an imaginary root of `km`. *)
  val IsImaginaryRoot : budget -> km_alg * IntInf.int vector -> bool

  (* `RootMultiplicity bdg (km, alpha)` computes exact `dim g_alpha` via Peterson / Berman-Moody recursion. *)
  val RootMultiplicity : budget -> km_alg * IntInf.int vector -> (IntInf.int, int) MathError.decision

  (* `PositiveRootsUpToHeight bdg (km, maxHeight)` enumerates all positive roots of height `<= maxHeight`. *)
  val PositiveRootsUpToHeight : budget -> km_alg * int -> (km_root list, km_root list) MathError.decision

  (* `NullRoot km` returns `SOME delta` for affine `km`, else `NONE`. *)
  val NullRoot : km_alg -> IntInf.int vector option

  (* `CanonicalCentralElement km` returns `SOME c` for affine `km`, else `NONE`. *)
  val CanonicalCentralElement : km_alg -> IntInf.int vector option

  (* `AffineBracket bdg (km, x, y)` evaluates the bracket `[x, y]` in untwisted affine `km`. *)
  val AffineBracket : budget -> km_alg * affine_elt * affine_elt -> affine_elt

  (* `WeylKacCharacter bdg (km, highestWeight, maxDepth)` computes truncated integrable character weights up to `maxDepth`. *)
  val WeylKacCharacter :
      budget -> km_alg * IntInf.int vector * int -> (weight_mult list, weight_mult list) MathError.decision
end
