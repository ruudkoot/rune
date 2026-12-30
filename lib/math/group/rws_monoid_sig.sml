(* Monoids defined by dedicated KBMAG free-monoid string rewrite systems (`H87`)
   with trie reduction and bounded Knuth-Bendix completion.

   Uses packed positive `int vector` words (`1..numGens`), ShortLex, WtLex,
   WreathProd, and Recursive orderings, trie-indexed reduction, and exact
   critical-pair confluence verification.

   Area: Mathematics

   Equivalents: Magma V2.30 `H87` (`Monoids Given by Rewrite Systems`),
   `RWSMonoid`, `IsConfluent`, `Rules`, `Reduce`, `Order`; GAP 4.12.1
   `kbmag` (`KBMAGRewritingSystem`). *)
signature RWS_MONOID =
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

  (* Packed free-monoid word with 1-based positive generator indices `1..numGens`. *)
  type word = int vector

  (* Admissible monoid string reduction ordering. *)
  datatype ordering =
      ShortLex                   (* Length-first, then lexicographic order on generator indices. *)
    | WtLex of int vector        (* Positive weight-first, then lexicographic order. *)
    | WreathProd of int vector   (* Wreath-product level ordering. *)
    | Recursive                  (* Recursive path ordering for free-monoid strings. *)

  (* Oriented monoid rewrite rule `lhs -> rhs`. *)
  type rule = {
    lhs : word,
    rhs : word
  }

  (* Immutable KBMAG monoid rewrite system with trie index. *)
  type t

  (* Partial Knuth-Bendix state returned inside `MathError.Undetermined` when `#maxRewriteRules bdg` is hit. *)
  type partial_rws = {
    system : t,
    processedPairs : int
  }

  (* ---- Construction, completion, reduction, and queries ---- *)

  (* Empty monoid identity word. *)
  val identity : word

  (* `fromRelations (numGens, ord, rels)` builds a monoid rewrite system on `numGens` generators from `(u, v)` pairs.

     Raises: `MathError.Error` with `Domain` if `numGens < 0` or any symbol lies outside `1..numGens`.

     Equivalents: Magma V2.30 `RWSMonoid`. *)
  val fromRelations : int * ordering * (word * word) list -> t

  (* `numGenerators rws` returns the number of monoid generators `n`. *)
  val numGenerators : t -> int

  (* `orderingKind rws` returns the reduction ordering of `rws`. *)
  val orderingKind : t -> ordering

  (* `rules rws` returns the oriented rewrite rules of `rws`.

     Equivalents: Magma V2.30 `Rules`. *)
  val rules : t -> rule list

  (* `numRules rws` returns the rule count of `rws`. *)
  val numRules : t -> int

  (* `isConfluent rws` returns `true` iff `rws` is certified confluent.

     Equivalents: Magma V2.30 `IsConfluent`. *)
  val isConfluent : t -> bool

  (* `knuthBendix bdg rws` runs bounded Knuth-Bendix completion on monoid rewrite system `rws`.

     Returns `Decided confluentRws` or `Undetermined {reason, partial}` on rule-budget exhaustion. *)
  val knuthBendix : budget -> t -> (t, partial_rws) MathError.decision

  (* `verifyConfluent bdg rws` independently checks all critical-pair overlaps of `rules rws`. *)
  val verifyConfluent : budget -> t -> bool

  (* `reduce (rws, w)` computes the normal form of `w` under `rws`.

     Equivalents: Magma V2.30 `Reduce`. *)
  val reduce : t * word -> word

  (* `mul (rws, u, v)` returns `reduce (rws, u * v)`. *)
  val mul : t * word * word -> word

  (* `equalWord (rws, u, v)` compares `reduce (rws, u)` and `reduce (rws, v)`. *)
  val equalWord : t * word * word -> bool

  (* `orderOpt bdg rws` computes the exact cardinality of confluent `rws` (`SOME k` or `NONE` if infinite).

     Equivalents: Magma V2.30 `Order` on `MonRWS`. *)
  val orderOpt : budget -> t -> (IntInf.int option, int) MathError.decision

  (* `enumerateWords bdg (rws, maxLen)` enumerates all irreducible words of length `<= maxLen`.

     Raises: `MathError.Error` with `Domain` if `maxLen < 0` or `Budget` if count exceeds `#maxCosets bdg`. *)
  val enumerateWords : budget -> t * int -> word list
end
