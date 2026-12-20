(* ISO/IEC 13211-1 Clause 7.5.4 Logical Update View dynamic database
   (docs/plans/language/prolog.md, D19 and M12).

   Maintains dynamic clauses stamped with monotonic birth and death generations
   (`born`, `dead`) so active calls and `clause/2`/`retract/1` activations see
   an immutable snapshot frozen at call entry, unaffected by subsequent
   `asserta`, `assertz`, `retract`, `retractall`, or `abolish` mutations.
   Supports first-argument indexing, predicate property metadata, and a
   mutation callback hook for incremental SLG tabling.

   Area: Compiler and languages *)
signature PL_DB =
sig
  (* ---- Types and exceptions ---- *)

  (* First-argument index key extracted from a clause head or call argument. *)
  datatype first_arg_key =
      KeyVar               (* unbound variable or 0-arity predicate *)
    | KeyAtom of int       (* interned atom id *)
    | KeyInt of IntInf.int (* arbitrary-precision integer *)
    | KeyList              (* cons cell `[H|T]` *)
    | KeyStr of int        (* interned functor id *)
    | KeyString of string  (* SWI-7 atomic string *)
    | KeyOther             (* float, rational, dict, or blob *)

  (* Predicate property tags queried by `predicate_property/2`. *)
  datatype pred_prop =
      PropDynamic                     (* dynamic procedure modifiable at runtime *)
    | PropStatic                      (* static compiled procedure *)
    | PropMultifile                   (* clauses may span multiple source files *)
    | PropDiscontiguous               (* clauses need not be adjacent *)
    | PropBuiltIn                     (* system built-in procedure *)
    | PropIncremental                 (* participates in incremental tabling IDG *)
    | PropTabled                      (* SLG-tabled procedure *)
    | PropExported                    (* exported by its defining module *)
    | PropImportedFrom of string      (* imported from the named module *)
    | PropMetaPredicate of PlTerm.term (* declared with the given `meta_predicate/1` template *)

  (* A single stored dynamic clause with Logical Update View generation stamps. *)
  type clause_rec = {
    id : int,                 (* unique monotonic clause identifier *)
    head : PlTerm.term,       (* copied clause head term *)
    body : PlTerm.term,       (* copied clause body term (`true` for facts) *)
    born : int,               (* `db_gen` at which this clause was asserted *)
    dead : int option ref,    (* `SOME g` when retracted/abolished at `db_gen = g` *)
    firstArgKey : first_arg_key  (* first-argument index key of `head` *)
  }

  (* A frozen Logical Update View snapshot of clauses visible at `gen`. *)
  type snapshot = {
    gen : int,
    clauses : clause_rec list
  }

  (* Mutable dynamic database state. *)
  type state

  (* Raised on permission or domain errors (such as modifying a static procedure),
     carrying the ISO `error(ErrorTerm, ImpDef)` term. *)
  exception DbError of PlTerm.term

  (* ---- Lifecycle and hooks ---- *)

  (* `create ()` creates a fresh empty dynamic database at generation `0`. *)
  val create : unit -> state

  (* `currentGen db` returns the current monotonic database generation counter. *)
  val currentGen : state -> int

  (* `setOnMutation (db, cbOpt)` installs or clears a callback invoked whenever
     any predicate is mutated by `asserta`, `assertz`, `retract`, `retractall`,
     or `abolish`. *)
  val setOnMutation : state * (Wam.pi -> unit) option -> unit

  (* ---- Key extraction and clause copying ---- *)

  (* `keyOfTerm t` extracts the `first_arg_key` of `PlTerm.deref t`. *)
  val keyOfTerm : PlTerm.term -> first_arg_key

  (* `firstArgKeyOfHead head` extracts the index key of the first argument of
     clause head `head`, or `KeyVar` for 0-arity heads. *)
  val firstArgKeyOfHead : PlTerm.term -> first_arg_key

  (* `copyClause (plSt, clause)` returns a fresh variable-renamed `(head, body)`
     copy of `clause`, preserving variable sharing between head and body. *)
  val copyClause : PlTerm.state * clause_rec -> PlTerm.term * PlTerm.term

  (* ---- Predicate properties and queries ---- *)

  (* `declareProp (db, pi, prop)` records property `prop` on predicate `pi`. *)
  val declareProp : state * Wam.pi * pred_prop -> unit

  (* `hasProp (db, pi, prop)` is `true` iff `pi` carries property `prop`. *)
  val hasProp : state * Wam.pi * pred_prop -> bool

  (* `predProps (db, pi)` lists all properties currently declared on `pi` in
     deterministic order. *)
  val predProps : state * Wam.pi -> pred_prop list

  (* `isDynamic (db, pi)` is `true` iff `pi` is marked dynamic. *)
  val isDynamic : state * Wam.pi -> bool

  (* `isStatic (db, pi)` is `true` iff `pi` is marked static or built-in. *)
  val isStatic : state * Wam.pi -> bool

  (* `currentPredicates db` lists all currently existing predicates in `db`
     sorted by `Wam.piCompare`. *)
  val currentPredicates : state -> Wam.pi list

  (* ---- Logical Update View mutations and snapshots ---- *)

  (* `asserta (db, plSt, pi, head, body)` prepends `(head :- body)` to dynamic
     predicate `pi`, returning the new clause id.

     Raises: `DbError` with `permission_error(modify, static_procedure, PI)` if
     `pi` is static or built-in. *)
  val asserta : state * PlTerm.state * Wam.pi * PlTerm.term * PlTerm.term -> int

  (* `assertz (db, plSt, pi, head, body)` appends `(head :- body)` to dynamic
     predicate `pi`, returning the new clause id.

     Raises: `DbError` with `permission_error(modify, static_procedure, PI)` if
     `pi` is static or built-in. *)
  val assertz : state * PlTerm.state * Wam.pi * PlTerm.term * PlTerm.term -> int

  (* `snapshot (db, pi, firstArgOpt)` freezes the Logical Update View of `pi`
     at `currentGen db`, optionally filtering by `firstArgOpt` while preserving
     clause order. *)
  val snapshot : state * Wam.pi * PlTerm.term option -> snapshot

  (* `retractById (db, pi, clauseId)` marks clause `clauseId` of `pi` dead at
     the next generation if still alive, returning `true` iff it was retracted. *)
  val retractById : state * Wam.pi * int -> bool

  (* `retractFirst (db, plSt, pi, headPat, bodyPat)` retracts the first live
     clause of `pi` unifying with `(headPat, bodyPat)`, returning `true` on match.

     Raises: `DbError` if `pi` is static or built-in. *)
  val retractFirst : state * PlTerm.state * Wam.pi * PlTerm.term * PlTerm.term -> bool

  (* `retractAll (db, plSt, pi, headPat)` retracts every live clause of `pi`
     whose head unifies with `headPat`, returning the number of clauses removed.

     Raises: `DbError` if `pi` is static or built-in. *)
  val retractAll : state * PlTerm.state * Wam.pi * PlTerm.term -> int

  (* `abolish (db, plSt, pi)` marks all live clauses of dynamic predicate `pi`
     dead and removes `pi` from active metadata without breaking open snapshots.

     Raises: `DbError` if `pi` is static or built-in. *)
  val abolish : state * PlTerm.state * Wam.pi -> unit
end
