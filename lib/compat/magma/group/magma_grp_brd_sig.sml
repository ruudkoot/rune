(* Magma V2.30 typed braid group compatibility facade (`H82`).

   Wraps `BRAID_GROUP` with Magma V2.30 intrinsic names for Artin and BKL
   Garside normal forms, ultra-summit conjugacy, centralizers, and Burau /
   Lawrence-Krammer matrix representations.

   Area: Mathematics

   Equivalents: Magma V2.30 `H82` (`Braid Groups`), `BraidGroup`, `CFP`,
   `LeftNormalForm`, `RightNormalForm`, `FundamentalElement`, `Infimum`,
   `Supremum`, `CanonicalLength`, `Cycle`, `Decycle`, `UltraSummitSet`,
   `IsConjugate`, `Centralizer`, `InducedPermutation`, `BurauRepresentation`,
   `LawrenceKrammerRepresentation`. *)
signature MAGMA_GRP_BRD =
sig
  (* ---- Types ---- *)

  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Braid group handle (`BRAID_GROUP.t`, refined via `where type`). *)
  type grp

  (* Canonical braid element (`BRAID_GROUP.braid`, refined via `where type`). *)
  eqtype elt

  (* Garside normal form matching `BRAID_GROUP.garside_nf`. *)
  type garside_nf = {
    infimum : int,
    factors : Perm.t list
  }

  (* Sparse Laurent polynomial in `Z[t, t^-1]` matching `BRAID_GROUP.laurent_poly`. *)
  type laurent_poly = (int * IntInf.int) list

  (* Sparse bivariate Laurent polynomial in `Z[q^+-1, t^+-1]` matching `BRAID_GROUP.laurent2_poly`. *)
  type laurent2_poly = (int * int * IntInf.int) list

  (* ---- Construction and normal forms ---- *)

  (* `BraidGroup n` constructs `B_n` in the standard Artin presentation. *)
  val BraidGroup : int -> grp

  (* `BraidGroupBKL n` constructs `B_n` in the Birman-Ko-Lee dual presentation. *)
  val BraidGroupBKL : int -> grp

  (* `NumberOfStrings g` returns strand count `n`. *)
  val NumberOfStrings : grp -> int

  (* `Id g` returns the identity braid in `g`. *)
  val Id : grp -> elt

  (* `FundamentalElement g` returns the Garside fundamental element `Delta` (or `delta`). *)
  val FundamentalElement : grp -> elt

  (* `Generators g` returns the standard Artin generators `[sigma_1, ..., sigma_{n-1}]`. *)
  val Generators : grp -> elt list

  (* `FromWord (g, w)` builds a braid from signed 1-based Artin word `w`. *)
  val FromWord : grp * int vector -> elt

  (* `Word (g, b)` returns a signed 1-based Artin word representing `b`. *)
  val Word : grp * elt -> int vector

  (* `CFP (g, b)` returns the canonical left-greedy Garside normal form of `b`. *)
  val CFP : grp * elt -> garside_nf

  (* `RightNormalForm (g, b)` returns the canonical right-greedy Garside normal form of `b`. *)
  val RightNormalForm : grp * elt -> garside_nf

  (* `Infimum (g, b)` returns `inf(b)`. *)
  val Infimum : grp * elt -> int

  (* `Supremum (g, b)` returns `sup(b)`. *)
  val Supremum : grp * elt -> int

  (* `CanonicalLength (g, b)` returns `sup(b) - inf(b)`. *)
  val CanonicalLength : grp * elt -> int

  (* ---- Arithmetic, conjugacy, and representations ---- *)

  (* `Mul (g, a, b)` multiplies braids `a * b`. *)
  val Mul : grp * elt * elt -> elt

  (* `Inv (g, a)` computes `a^-1`. *)
  val Inv : grp * elt -> elt

  (* `InducedPermutation (g, b)` projects `b` to `S_n`. *)
  val InducedPermutation : grp * elt -> Perm.t

  (* `Cycle (g, b)` returns `(cycled, conjugator)` for one Garside cycling step. *)
  val Cycle : grp * elt -> elt * elt

  (* `Decycle (g, b)` returns `(decycled, conjugator)` for one Garside decycling step. *)
  val Decycle : grp * elt -> elt * elt

  (* `UltraSummitSet bdg (g, b)` computes Gebhardt's ultra-summit set within `bdg`. *)
  val UltraSummitSet : budget -> grp * elt -> (elt list, int) MathError.decision

  (* `IsConjugate bdg (g, u, v)` decides braid conjugacy returning `Decided (SOME c)` with `c^-1 * u * c = v`. *)
  val IsConjugate : budget -> grp * elt * elt -> (elt option, int) MathError.decision

  (* `Centralizer bdg (g, b)` computes generators of `C_{B_n}(b)`. *)
  val Centralizer : budget -> grp * elt -> (elt list, int) MathError.decision

  (* `BurauRepresentation {Reduced} (g, b)` returns the Burau matrix over `Z[t, t^-1]`. *)
  val BurauRepresentation : {Reduced : bool} -> grp * elt -> laurent_poly MatCtx.mat

  (* `LawrenceKrammerRepresentation (g, b)` returns the Lawrence-Krammer matrix over `Z[q^+-1, t^+-1]`. *)
  val LawrenceKrammerRepresentation : grp * elt -> laurent2_poly MatCtx.mat
end
