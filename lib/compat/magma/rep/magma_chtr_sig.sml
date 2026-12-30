(* Typed Magma V2.30 finite-group character facade (`H100`: `AlgChtr`),
   wrapping `CHAR_TABLE` Dixon-Schneider ordinary character tables, Brauer
   tables, decomposition/Cartan matrices, `p`-blocks, and Schur indices.

   Area: Mathematics

   Equivalents: Magma V2.30 `H100` (`Characters of Finite Groups`),
   `CharacterTable`, `InnerProduct`, `IsIrreducible`, `Decomposition`,
   `Symmetrization`, `Indicator`, `Induction`, `Restriction`,
   `PermutationCharacter`, `Kernel`, `Centre`, `Determinant`,
   `GaloisConjugate`, `BrauerCharacterTable`, `DecompositionMatrix`,
   `CartanMatrix`, `Blocks`, `SchurIndex`, `RationalCharacterTable`. *)
signature MAGMA_CHTR =
sig
  (* ---- Types ---- *)

  (* Explicit algebra and representation budget matching `NCALG_BUDGET.t`. *)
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

  (* Exact cyclotomic value matching `CHAR_TABLE.cyc_val`. *)
  type cyc_val = {
    conductor : int,
    coeffs : Rational.t vector
  }

  (* Ordinary character table handle (`CHAR_TABLE.t`, refined via `where type`). *)
  type 'g table

  (* Class function / character (`CHAR_TABLE.char_elt`, refined via `where type`). *)
  type chtr

  (* Brauer character table handle (`CHAR_TABLE.brauer_table`, refined via `where type`). *)
  type 'g brauer_table

  (* Modular `p`-block descriptor matching `CHAR_TABLE.p_block`. *)
  type p_block = {
    blockId : int,
    defect : int,
    ordinaryIndices : int list,
    brauerIndices : int list
  }

  (* ---- Ordinary character tables and character ring operations ---- *)

  (* `CharacterTable bdg (gCtx, gens)` computes the Dixon-Schneider ordinary character table of `<gens>`. *)
  val CharacterTable : budget -> 'g RingCtx.group_ctx * 'g list -> 'g table

  (* `CharacterTablePerm bdg gens` computes the ordinary character table of permutation group `<gens>`. *)
  val CharacterTablePerm : budget -> Perm.t list -> Perm.t table

  (* `Irreducibles tbl` returns all irreducible ordinary characters of `tbl`. *)
  val Irreducibles : 'g table -> chtr vector

  (* `CharacterDegrees tbl` returns `(degree, count)` pairs for `tbl`. *)
  val CharacterDegrees : 'g table -> (int * int) list

  (* `InnerProduct (tbl, a, b)` returns `<a, b>_G`. *)
  val InnerProduct : 'g table * chtr * chtr -> cyc_val

  (* `IsIrreducible (tbl, a)` tests whether `a` is an irreducible character of `tbl`. *)
  val IsIrreducible : 'g table * chtr -> bool

  (* `Decomposition (tbl, a)` decomposes virtual character `a` into `(irredIdx, multiplicity)` pairs. *)
  val Decomposition : 'g table * chtr -> (int * IntInf.int) list

  (* `TensorProduct (a, b)` returns the pointwise product character `a * b`. *)
  val TensorProduct : chtr * chtr -> chtr

  (* `Symmetrization (tbl, a, partition)` computes the Schur symmetrization of `a` by `partition`. *)
  val Symmetrization : 'g table * chtr * int list -> chtr

  (* `Indicator (tbl, a)` returns the Frobenius-Schur indicator `nu_2(a)` in `{~1, 0, 1}`. *)
  val Indicator : 'g table * chtr -> int

  (* `Kernel (tbl, a)` returns the class indices lying in `ker(a)`. *)
  val Kernel : 'g table * chtr -> int list

  (* `Centre (tbl, a)` returns the class indices lying in `Z(a)`. *)
  val Centre : 'g table * chtr -> int list

  (* `Determinant (tbl, a)` returns the linear determinant character `det(a)`. *)
  val Determinant : 'g table * chtr -> chtr

  (* `GaloisConjugate (tbl, a, k)` returns the `k`-th Galois conjugate of `a`. *)
  val GaloisConjugate : 'g table * chtr * int -> chtr

  (* `PermutationCharacter (tbl, fixedCount)` constructs the permutation character `g |-> fixedCount g`. *)
  val PermutationCharacter : 'g table * ('g -> int) -> chtr

  (* `Induction (subTbl, grpTbl, embed, chi)` computes `Ind_H^G(chi)`. *)
  val Induction : 'h table * 'g table * ('h -> 'g) * chtr -> chtr

  (* `Restriction (grpTbl, subTbl, embed, chi)` computes `Res_H^G(chi)`. *)
  val Restriction : 'g table * 'h table * ('h -> 'g) * chtr -> chtr

  (* ---- Brauer tables, blocks, Schur indices, and rational characters ---- *)

  (* `BrauerCharacterTable bdg (tbl, p, rng)` computes the `p`-modular Brauer table of `tbl`. *)
  val BrauerCharacterTable : budget -> 'g table * IntInf.int * Random.gen -> 'g brauer_table * Random.gen

  (* `DecompositionMatrix bt` returns the integer decomposition matrix `D` of Brauer table `bt`. *)
  val DecompositionMatrix : 'g brauer_table -> IntMat.t

  (* `CartanMatrix bt` returns the Cartan matrix `C = D^T * D` of Brauer table `bt`. *)
  val CartanMatrix : 'g brauer_table -> IntMat.t

  (* `Blocks bt` returns the `p`-blocks of Brauer table `bt`. *)
  val Blocks : 'g brauer_table -> p_block list

  (* `SchurIndex bdg (tbl, idx)` returns `(rationalIndex, localIndices, realIndex)` for `idx`-th irreducible. *)
  val SchurIndex : budget -> 'g table * int -> int * (IntInf.int * int) list * int

  (* `RationalCharacterTable bdg tbl` returns `(irreds, schurIndices, orbitSizes)` over `Q`. *)
  val RationalCharacterTable : budget -> 'g table -> IntInf.int vector vector * int vector * int vector
end
