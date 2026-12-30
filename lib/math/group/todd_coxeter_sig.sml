(* Havas/ACE-style Todd-Coxeter coset enumeration (`H80`) and Sims' Low-Index
   Subgroups backtrack enumeration.

   Supports HLT, Felsch, and Hybrid strategies, coincidence processing, Sims
   table standardization, and Schreier transversals. Every semi-decidable
   search enforces `#maxCosets bdg` and returns `MathError.decision` cleanly.

   Area: Mathematics

   Equivalents: Magma V2.30 `ToddCoxeter`, `CosetTable`, `CosetAction`,
   `CosetTableToRepresentation`, `Index`, `LowIndexSubgroups`,
   `LowIndexNormalSubgroups`; GAP 4.12.1 `CosetTable`, `LowIndexSubgroupsFpGroup`,
   `ACE`. *)
signature TODD_COXETER =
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

  (* Finitely presented group handle (`FP_GROUP.t`, refined via `where type`). *)
  type fp_group

  (* Freely reduced word (`FREE_GROUP.word`, refined via `where type`). *)
  eqtype word

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Coset definition and relator scanning strategy. *)
  datatype strategy =
      Hlt       (* Haselgrove-Leech-Trotter relator-based definition strategy. *)
    | Felsch    (* Felsch table-based definition with immediate consequence deduction. *)
    | Hybrid    (* Alternating HLT scanning with Felsch deduction queue. *)

  (* Complete closed coset table (`0`-based cosets; coset `0` is the subgroup `H`; `~1` is undefined). *)
  type coset_table = {
    numCosets : int,
    numGens : int,
    image : int vector vector,     (* `image[c][g]` = image of coset `c` under generator `g` (`0`-based). *)
    invImage : int vector vector   (* `invImage[c][g]` = image of coset `c` under `g^-1`. *)
  }

  (* Diagnostic partial progress returned inside `MathError.Undetermined` on budget exhaustion. *)
  type partial_state = {
    definedCosets : int,
    activeCosets : int,
    maxCosetsReached : int
  }

  (* Options controlling Todd-Coxeter enumeration. *)
  type enum_opts = {
    strategy : strategy,
    standardize : bool
  }

  (* Options controlling Sims' Low-Index Subgroups backtrack search. *)
  type low_index_opts = {
    minIndex : int,
    maxIndex : int,
    normalOnly : bool
  }

  (* Subgroup discovered by `lowIndexSubgroups` up to conjugacy in `G`. *)
  type low_index_entry = {
    index : int,
    subgroupGens : word list,
    cosetTable : coset_table,
    isNormal : bool
  }

  (* ---- Coset enumeration and table inspection ---- *)

  (* `enumerate bdg opts (g, subGens)` enumerates cosets of `<subGens>` in `g` under `opts` and `bdg`.

     Returns `Decided table` upon closure or `Undetermined {reason, partial}` if `#maxCosets bdg` is hit.

     Equivalents: Magma V2.30 `ToddCoxeter`, `CosetTable`. *)
  val enumerate : budget -> enum_opts -> fp_group * word list -> (coset_table, partial_state) MathError.decision

  (* `index bdg (g, subGens)` returns `Decided [g : <subGens>]` or `Undetermined` on budget exhaustion.

     Equivalents: Magma V2.30 `Index` on `GrpFP`. *)
  val index : budget -> fp_group * word list -> (int, partial_state) MathError.decision

  (* `cosetAction table` converts complete `table` into its right-action permutation group and generator images.

     Raises: `MathError.Error` with `Domain` if `table` is incomplete.

     Equivalents: Magma V2.30 `CosetAction`, `CosetTableToRepresentation`. *)
  val cosetAction : coset_table -> {permGroup : perm_group, genImages : Perm.t vector}

  (* `cosetRepresentatives table` extracts a Schreier transversal of coset words from complete `table`.

     Raises: `MathError.Error` with `Domain` if `table` is incomplete. *)
  val cosetRepresentatives : coset_table -> word vector

  (* `traceWord (table, startCoset, w)` traces word `w` from `startCoset`, returning `SOME endCoset` or `NONE`. *)
  val traceWord : coset_table * int * word -> int option

  (* `isStandard table` returns `true` iff `table` is in canonical Sims BFS-standard coset order. *)
  val isStandard : coset_table -> bool

  (* `standardize table` permutes cosets of `table` into canonical Sims standard order (fixing coset `0`).

     Equivalents: Magma V2.30 `Standardize`. *)
  val standardize : coset_table -> coset_table

  (* ---- Sims Low-Index Subgroups ---- *)

  (* `lowIndexSubgroups bdg opts g` enumerates conjugacy classes of subgroups of `g` with index in `[minIndex, maxIndex]`.

     Raises: `MathError.Error` with `Domain` if `minIndex < 1` or `maxIndex < minIndex`.

     Equivalents: Magma V2.30 `LowIndexSubgroups`, `LowIndexNormalSubgroups`. *)
  val lowIndexSubgroups : budget -> low_index_opts -> fp_group -> (low_index_entry list, int) MathError.decision
end
