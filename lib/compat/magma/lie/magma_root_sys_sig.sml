(* Typed Magma V2.30 root system compatibility facade (`H106`: `MagmaRootSys`),
   wrapping `ROOT_SYS` over `Q`, real cyclotomic subfields, and `AlgClosure`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H106` (`Root Systems`), `RootSystem`, `Rank`,
   `Dimension`, `SimpleRoots`, `SimpleCoroots`, `PositiveRoots`,
   `NegativeRoots`, `Roots`, `Coroots`, `NumPosRoots`, `RootPosition`,
   `RootHeight`, `HighestRoot`, `ExtraspecialPairs`, `LieConstant_N`,
   `CoxeterForm`, `SimpleReflectionMatrices`, `SimpleReflectionPermutations`,
   `DominantWeight`, `WeightOrbit`, `Dual`. *)
signature MAGMA_ROOT_SYS =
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

  (* Exact cyclotomic value matching `ROOT_SYS.cyc_val`. *)
  type cyc_val = {
    conductor : int,
    coeffs : Rational.t vector
  }

  (* Root system handle (`ROOT_SYS.t`, refined via `where type`). *)
  type root_sys

  (* Default Lie-theory resource budget. *)
  val DefaultBudget : budget

  (* ---- Construction and root/coroot access ---- *)

  (* `RootSystem bdg name` constructs the finite root system named by `name`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `RootSystem`. *)
  val RootSystem : budget -> string -> root_sys

  (* `RootSystemFromCartanMatrix bdg mat` constructs the crystallographic root system for finite Cartan matrix `mat`. *)
  val RootSystemFromCartanMatrix : budget -> IntMat.t -> root_sys

  (* `RootSystemFromMatrices bdg (simpleRoots, simpleCoroots)` constructs a rational root system from simple root/coroot matrices. *)
  val RootSystemFromMatrices : budget -> RatMat.t * RatMat.t -> root_sys

  (* `Rank rs` returns the semisimple rank of `rs`. *)
  val Rank : root_sys -> int

  (* `Dimension rs` returns the ambient space dimension of `rs`. *)
  val Dimension : root_sys -> int

  (* `NumPosRoots rs` returns the number `N` of positive roots of `rs`. *)
  val NumPosRoots : root_sys -> int

  (* `CartanMatrix rs` returns the integral Cartan matrix of crystallographic `rs`.

     Raises: `MathError.Error` with `Domain` if `rs` is non-crystallographic. *)
  val CartanMatrix : root_sys -> IntMat.t

  (* `CoxeterMatrix rs` returns the Coxeter matrix of `rs`. *)
  val CoxeterMatrix : root_sys -> IntMat.t

  (* `IsCrystallographic rs` tests whether `rs` is crystallographic. *)
  val IsCrystallographic : root_sys -> bool

  (* `IsIrreducible rs` tests whether `rs` is irreducible. *)
  val IsIrreducible : root_sys -> bool

  (* `SimpleRoots rs` returns the rational simple roots matrix of `rs`.

     Raises: `MathError.Error` with `Domain` if `rs` is non-crystallographic. *)
  val SimpleRoots : root_sys -> RatMat.t

  (* `SimpleCoroots rs` returns the rational simple coroots matrix of `rs`.

     Raises: `MathError.Error` with `Domain` if `rs` is non-crystallographic. *)
  val SimpleCoroots : root_sys -> RatMat.t

  (* `SimpleRootsCyc rs` returns the exact cyclotomic simple roots matrix (supporting `H_3`, `H_4`, `I_2(m)`). *)
  val SimpleRootsCyc : root_sys -> cyc_val MatCtx.mat

  (* `SimpleCorootsCyc rs` returns the exact cyclotomic simple coroots matrix. *)
  val SimpleCorootsCyc : root_sys -> cyc_val MatCtx.mat

  (* `Roots rs` returns all `2*N` rational roots of `rs`. *)
  val Roots : root_sys -> Rational.t vector vector

  (* `Coroots rs` returns all `2*N` rational coroots of `rs`. *)
  val Coroots : root_sys -> Rational.t vector vector

  (* `PositiveRoots rs` returns the `N` positive rational roots of `rs`. *)
  val PositiveRoots : root_sys -> Rational.t vector vector

  (* `NegativeRoots rs` returns the `N` negative rational roots of `rs`. *)
  val NegativeRoots : root_sys -> Rational.t vector vector

  (* `RootPosition (rs, v)` returns `SOME idx` if `v` is a root of `rs`, else `NONE`. *)
  val RootPosition : root_sys * Rational.t vector -> int option

  (* `RootHeight (rs, idx)` returns the integer height of 0-based root `idx`. *)
  val RootHeight : root_sys * int -> IntInf.int

  (* `HighestRoot rs` returns the 0-based index of the highest root for irreducible crystallographic `rs`.

     Raises: `MathError.Error` with `Domain` if undefined. *)
  val HighestRoot : root_sys -> int

  (* `ExtraspecialPairs rs` returns canonical extraspecial root index pairs of `rs`. *)
  val ExtraspecialPairs : root_sys -> (int * int) vector

  (* `LieConstant_N (rs, i, j)` returns the Chevalley structure constant `N_{alpha_i, alpha_j}`. *)
  val LieConstant_N : root_sys * int * int -> IntInf.int

  (* `CoxeterForm rs` returns a Weyl-invariant symmetric Gram matrix on root space. *)
  val CoxeterForm : root_sys -> RatMat.t

  (* ---- Reflections, dominance reduction, orbits, and duality ---- *)

  (* `SimpleReflectionMatrices rs` returns rational simple reflection matrices `[s_1, ..., s_r]`. *)
  val SimpleReflectionMatrices : root_sys -> RatMat.t vector

  (* `SimpleReflectionPermutations rs` returns right-action simple reflection permutations on `{1, ..., 2*N}`. *)
  val SimpleReflectionPermutations : root_sys -> Perm.t vector

  (* `DominantWeight (rs, w)` returns `(dominant, word)` for fundamental-weight vector `w`. *)
  val DominantWeight : root_sys * Rational.t vector -> Rational.t vector * int vector

  (* `WeightOrbit bdg (rs, w)` computes the Weyl-group orbit of fundamental-weight vector `w`. *)
  val WeightOrbit :
      budget -> root_sys * Rational.t vector
      -> (Rational.t vector list, Rational.t vector list) MathError.decision

  (* `Dual rs` returns the dual root system of `rs`. *)
  val Dual : root_sys -> root_sys

  (* `DirectSum (rs1, rs2)` forms the orthogonal direct sum `rs1 (+) rs2`. *)
  val DirectSum : root_sys * root_sys -> root_sys
end
