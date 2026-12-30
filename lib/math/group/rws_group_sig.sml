(* Groups defined by dedicated KBMAG free-monoid string rewrite systems (`H83`)
   with trie reduction and bounded Knuth-Bendix completion.

   Uses packed signed `int vector` words (`+i` generator, `~i` inverse),
   ShortLex, WtLex, WreathProd, and Recursive orderings, trie-indexed
   left-to-right reduction, and exact critical-pair confluence verification.

   Area: Mathematics

   Equivalents: Magma V2.30 `H83` (`Groups Defined by Rewrite Systems`),
   `RWSGroup`, `IsConfluent`, `Rules`, `Reduce`, `Order`, `SetOrdering`;
   GAP 4.12.1 `kbmag` (`KBMAGRewritingSystem`, `KnuthBendix`). *)
signature RWS_GROUP =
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

  (* Packed signed generator word (`+i` = `g_i`, `~i` = `g_i^-1`, `1 <= i <= numGens`). *)
  type word = int vector

  (* Admissible reduction ordering on the inverse-closed monoid alphabet. *)
  datatype ordering =
      ShortLex                   (* Length-first, then lexicographic order on generator symbols. *)
    | WtLex of int vector        (* Positive weight-first, then lexicographic order. *)
    | WreathProd of int vector   (* Wreath-product level ordering for semidirect/polycyclic systems. *)
    | Recursive                  (* Recursive path ordering for monoid strings. *)

  (* Oriented string rewrite rule `lhs -> rhs` with `lhs > rhs` in the active ordering. *)
  type rule = {
    lhs : word,
    rhs : word
  }

  (* Immutable KBMAG group rewrite system carrying ordering, reduced rules, confluence status, and trie index. *)
  type t

  (* Partial Knuth-Bendix state returned inside `MathError.Undetermined` when `#maxRewriteRules bdg` is hit. *)
  type partial_rws = {
    system : t,
    processedPairs : int
  }

  (* ---- Construction and inspection ---- *)

  (* `fromFpGroup (g, ord)` initializes an inverse-closed group rewrite system from `FP_GROUP.t` and `ord`.

     Equivalents: Magma V2.30 `RWSGroup`. *)
  val fromFpGroup : fp_group * ordering -> t

  (* `fromRules (numGens, ord, rules)` builds a group rewrite system on `numGens` generators with inverse rules.

     Raises: `MathError.Error` with `Domain` if `numGens < 0` or any symbol is out of range. *)
  val fromRules : int * ordering * rule list -> t

  (* `numGenerators rws` returns the number of group generators `n`. *)
  val numGenerators : t -> int

  (* `orderingKind rws` returns the reduction ordering of `rws`. *)
  val orderingKind : t -> ordering

  (* `rules rws` returns the current reduced oriented rewrite rules of `rws`.

     Equivalents: Magma V2.30 `Rules`. *)
  val rules : t -> rule list

  (* `numRules rws` returns the number of rewrite rules currently stored in `rws`. *)
  val numRules : t -> int

  (* `isConfluent rws` returns `true` iff `rws` is certified confluent.

     Equivalents: Magma V2.30 `IsConfluent`. *)
  val isConfluent : t -> bool

  (* ---- Knuth-Bendix completion, reduction, and language queries ---- *)

  (* `knuthBendix bdg rws` runs KBMAG Knuth-Bendix completion bounded by `#maxRewriteRules bdg`.

     Returns `Decided confluentRws` on termination or `Undetermined {reason, partial}` on budget cap.

     Equivalents: Magma V2.30 `RWSGroup` completion; GAP `KnuthBendix`. *)
  val knuthBendix : budget -> t -> (t, partial_rws) MathError.decision

  (* `verifyConfluent bdg rws` independently checks that every critical-pair overlap of `rules rws` joins. *)
  val verifyConfluent : budget -> t -> bool

  (* `reduce (rws, w)` computes the normal form of `w` via trie-indexed left-to-right rewriting.

     Equivalents: Magma V2.30 `Reduce`. *)
  val reduce : t * word -> word

  (* `mul (rws, u, v)` returns `reduce (rws, u * v)`. *)
  val mul : t * word * word -> word

  (* `inv (rws, w)` returns `reduce (rws, w^-1)`. *)
  val inv : t * word -> word

  (* `equalWord (rws, u, v)` compares `reduce (rws, u)` and `reduce (rws, v)` (exact when `isConfluent rws`). *)
  val equalWord : t * word * word -> bool

  (* `orderOpt bdg rws` counts the language of irreducible words of confluent `rws` (`SOME k` or `NONE` if infinite).

     Returns `Undetermined` if `rws` is not confluent or DFA size exceeds `#maxFsaStates bdg`.

     Equivalents: Magma V2.30 `Order` on `GrpRWS`. *)
  val orderOpt : budget -> t -> (IntInf.int option, int) MathError.decision

  (* `enumerateWords bdg (rws, maxLen)` enumerates all irreducible words of length `<= maxLen` in order.

     Raises: `MathError.Error` with `Domain` if `maxLen < 0` or `Budget` if count exceeds `#maxCosets bdg`. *)
  val enumerateWords : budget -> t * int -> word list

  (* `groupCtx rws` exposes confluent `rws` as a `RingCtx.group_ctx`. *)
  val groupCtx : t -> word RingCtx.group_ctx
end
