(* Typed Magma V2.30 root datum compatibility facade (`H107`: `MagmaRootDtm`),
   wrapping `ROOT_DATUM` for split, twisted, extended, and non-reduced root
   data, isogenies, duality, fundamental groups, and morphisms.

   Area: Mathematics

   Equivalents: Magma V2.30 `H107` (`Root Data`), `RootDatum`,
   `TwistedRootDatum`, `ToralRootDatum`, `ExtendedRootDatum`,
   `IrreducibleRootDatum`, `IsogenyType`, `IsAdjoint`, `IsSimplyConnected`,
   `IsSemisimple`, `IsTwisted`, `IsReduced`, `FundamentalGroup`,
   `IsogenyGroup`, `CoisogenyGroup`, `Dual`, `DirectSum`, `IsIsomorphic`,
   `IsIsogenous`. *)
signature MAGMA_ROOT_DTM =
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

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_dtm

  (* Isogeny specification handle (`ROOT_DATUM.isogeny_type`, refined via `where type`). *)
  type isogeny_type

  (* Root datum morphism handle (`ROOT_DATUM.datum_hom`, refined via `where type`). *)
  type datum_hom

  (* Default Lie-theory resource budget. *)
  val DefaultBudget : budget

  (* ---- Construction and transforms ---- *)

  (* `RootDatum bdg (name, isog)` builds a root datum for Cartan name `name` and isogeny `isog`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `RootDatum`. *)
  val RootDatum : budget -> string * isogeny_type -> root_dtm

  (* `RootDatumFromMatrices bdg (simpleRoots, simpleCoroots)` builds a root datum from integral matrices `A, B`. *)
  val RootDatumFromMatrices : budget -> IntMat.t * IntMat.t -> root_dtm

  (* `IrreducibleRootDatum bdg (family, rank, isog)` builds irreducible root datum `family_rank` with isogeny `isog`.

     Equivalents: Magma V2.30 `IrreducibleRootDatum`. *)
  val IrreducibleRootDatum : budget -> string * int * isogeny_type -> root_dtm

  (* `TwistedRootDatum bdg (name, isog, order, perm)` constructs a twisted root datum with diagram automorphism `perm`.

     Equivalents: Magma V2.30 `TwistedRootDatum`. *)
  val TwistedRootDatum : budget -> string * isogeny_type * int * Perm.t -> root_dtm

  (* `ToralRootDatum d` constructs the `d`-dimensional pure toral root datum.

     Equivalents: Magma V2.30 `ToralRootDatum`. *)
  val ToralRootDatum : int -> root_dtm

  (* `ExtendedRootDatum bdg (rd, toralDim)` extends `rd` by a `toralDim`-dimensional central torus.

     Equivalents: Magma V2.30 `ExtendedRootDatum`. *)
  val ExtendedRootDatum : budget -> root_dtm * int -> root_dtm

  (* `NonReducedBC bdg (n, isog)` builds the non-reduced `BC_n` root datum. *)
  val NonReducedBC : budget -> int * isogeny_type -> root_dtm

  (* `Dual rd` returns the dual root datum of `rd`. *)
  val Dual : root_dtm -> root_dtm

  (* `DirectSum (rd1, rd2)` returns the orthogonal direct sum `rd1 (+) rd2`. *)
  val DirectSum : root_dtm * root_dtm -> root_dtm

  (* ---- Inspection, invariants, and morphisms ---- *)

  (* `Rank rd` returns the semisimple rank of `rd`. *)
  val Rank : root_dtm -> int

  (* `Dimension rd` returns the lattice dimension of `rd`. *)
  val Dimension : root_dtm -> int

  (* `CartanMatrix rd` returns the Cartan matrix of `rd`. *)
  val CartanMatrix : root_dtm -> IntMat.t

  (* `IsogenyType rd` returns the `ROOT_DATUM.isogeny_type` of `rd`. *)
  val IsogenyType : root_dtm -> isogeny_type

  (* `IsAdjoint rd` tests whether `rd` is adjoint. *)
  val IsAdjoint : root_dtm -> bool

  (* `IsSimplyConnected rd` tests whether `rd` is simply connected. *)
  val IsSimplyConnected : root_dtm -> bool

  (* `IsSemisimple rd` tests whether `Rank rd = Dimension rd`. *)
  val IsSemisimple : root_dtm -> bool

  (* `IsTwisted rd` tests whether `rd` carries a non-trivial twist. *)
  val IsTwisted : root_dtm -> bool

  (* `IsReduced rd` tests whether `rd` is reduced. *)
  val IsReduced : root_dtm -> bool

  (* `FundamentalGroup rd` computes the algebraic fundamental group `P(Phi) / X` as an `AbelianGroup.t`. *)
  val FundamentalGroup : root_dtm -> AbelianGroup.t

  (* `IsogenyGroup rd` computes `X / Z*Phi` as an `AbelianGroup.t`. *)
  val IsogenyGroup : root_dtm -> AbelianGroup.t

  (* `CoisogenyGroup rd` computes `Y / Z*Phi^v` as an `AbelianGroup.t`. *)
  val CoisogenyGroup : root_dtm -> AbelianGroup.t

  (* `SimpleRoots rd` returns the integral simple roots matrix of `rd`. *)
  val SimpleRoots : root_dtm -> IntMat.t

  (* `SimpleCoroots rd` returns the integral simple coroots matrix of `rd`. *)
  val SimpleCoroots : root_dtm -> IntMat.t

  (* `IsIsomorphic (rd1, rd2)` returns `(true, SOME hom)` iff `rd1` and `rd2` are isomorphic root data. *)
  val IsIsomorphic : root_dtm * root_dtm -> bool * datum_hom option

  (* `IsIsogenous (rd1, rd2)` returns `(true, SOME hom)` iff `rd1` and `rd2` are isogenous root data. *)
  val IsIsogenous : root_dtm * root_dtm -> bool * datum_hom option
end
