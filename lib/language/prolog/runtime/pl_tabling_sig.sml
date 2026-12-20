(* SLG tabling runtime engine supporting variant tabling, answer subsumption,
   Well-Founded Semantics (WFS), and incremental maintenance (IDG)
   (docs/plans/language/prolog.md, D14 and M24-M26).

   Canonicalizes subgoal calls up to variable renaming (`=@=`) in a cycle-safe
   variant call table, maintains answer tries with conditional delay lists and
   mode-directed answer subsumption, runs fixpoint WFS positive/negative
   simplification on SCC completion, and tracks the Incremental Dependency
   Graph for `as incremental` subgoals.

   Area: Compiler and languages *)
signature PL_TABLING =
sig
  (* ---- Types ---- *)

  (* Unique integer identifier of a tabled subgoal entry. *)
  type entry_id = int

  (* Lifecycle status of a tabled subgoal. *)
  datatype status =
      Fresh     (* newly created; generator has not started *)
    | Active    (* currently being evaluated in an active SCC *)
    | Complete  (* evaluation finished; answers and residual delays finalized *)
    | Invalid   (* incremental subgoal invalidated by an upstream IDG mutation *)

  (* Answer aggregation / subsumption mode of a tabled predicate. *)
  datatype subsumption =
      SubVariant             (* standard variant tabling *)
    | SubLattice of Wam.pi   (* user-defined lattice join predicate `P/3` *)
    | SubMin                 (* keep minimum aggregated argument *)
    | SubMax                 (* keep maximum aggregated argument *)
    | SubSum                 (* sum aggregated numeric arguments *)
    | SubPo of Wam.pi        (* user-defined partial-order predicate `P/2` *)
    | SubFirst               (* keep first answer per key *)
    | SubLast                (* keep most recent answer per key *)

  (* A single delay literal attached to a conditional WFS answer. *)
  datatype delay_lit =
      PosDelay of entry_id * int  (* positive dependency on `(entryId, ansIdx)` *)
    | NegDelay of entry_id        (* negative dependency on `tnot(entryId)` *)

  (* Three-valued Well-Founded Semantics truth status of an answer. *)
  datatype truth_val =
      TruthTrue       (* unconditionally true (`delayLists = [[]]`) *)
    | TruthFalse      (* simplified away as false (`delayLists = []`) *)
    | TruthUndefined  (* conditional on non-empty residual delay lists *)

  (* Stored answer record within a table entry. *)
  type answer_rec = {
    idx : int,
    key : string,
    skel : PlTerm.term vector,
    delayLists : delay_lit list list ref
  }

  (* Suspended consumer continuation waiting for further answers of a subgoal.

     `ownerMeta` preserves live variable sharing with the owning generator's
     answer skeleton across suspension and resumption without `assertz` copying. *)
  type consumer = {
    contBlob : PlTerm.term,
    targetVars : PlTerm.term vector,
    delayCtx : delay_lit list,
    nextAnsIdx : int ref,
    ownerMeta : PlTerm.term
  }

  (* Tarjan SCC completion metadata for an active table entry. *)
  type scc_meta = {
    dfn : int ref,
    lowlink : int ref,
    leader : int ref,
    inStack : bool ref
  }

  (* Outcome of attempting to add an answer to a table entry. *)
  datatype add_answer_result =
      AnswerNew of int                                      (* inserted new answer at index *)
    | AnswerDup of int                                      (* duplicate or already subsumed *)
    | AnswerUpgraded of int                                 (* conditional answer upgraded to unconditional *)
    | AnswerUpdated of int                                  (* subsumption updated existing aggregate *)
    | AnswerFalsified                                       (* delay list immediately falsified by WFS *)
    | AnswerNeedsJoin of int * PlTerm.term * PlTerm.term * Wam.pi  (* lattice/PO callback required *)

  (* Residual clause in a WFS residual program (`callSkel :- delayLists`). *)
  type residual_clause = {
    entryId : entry_id,
    pi : Wam.pi,
    callSkel : PlTerm.term vector,
    ansIdx : int,
    answerSkel : PlTerm.term vector,
    delayLists : delay_lit list list
  }

  (* Mutable SLG tabling runtime state. *)
  type state

  (* ---- Lifecycle and variant canonicalization ---- *)

  (* `create ()` creates a fresh empty SLG tabling state. *)
  val create : unit -> state

  (* `canonicalize (plSt, args)` computes a deterministic, cycle-safe variant key
     and distinct template variable vector for `args`. *)
  val canonicalize : PlTerm.state * PlTerm.term vector -> string * PlTerm.term vector

  (* `isVariant (plSt, t1, t2)` is `true` iff `t1` and `t2` are structural variants (`=@=/2`). *)
  val isVariant : PlTerm.state * PlTerm.term * PlTerm.term -> bool

  (* ---- Subgoal table lookup and inspection ---- *)

  (* `lookupOrCreate (tbl, plSt, pi, args, spec, incremental)` finds or creates
     the variant table entry for `(pi, args)`, returning `(id, callVars, status)`. *)
  val lookupOrCreate : state * PlTerm.state * Wam.pi * PlTerm.term vector * subsumption * bool
                       -> entry_id * PlTerm.term vector * status

  (* `lookup (tbl, plSt, pi, args)` returns `SOME id` if a variant entry exists, or `NONE`. *)
  val lookup : state * PlTerm.state * Wam.pi * PlTerm.term vector -> entry_id option

  (* `status (tbl, id)` returns the current `status` of table entry `id`. *)
  val status : state * entry_id -> status

  (* `setStatus (tbl, id, st)` updates the lifecycle status of table entry `id`. *)
  val setStatus : state * entry_id * status -> unit

  (* `entryPi (tbl, id)` returns the predicate indicator of table entry `id`. *)
  val entryPi : state * entry_id -> Wam.pi

  (* `entryCallSkel (tbl, id)` returns the stored call argument skeleton of `id`. *)
  val entryCallSkel : state * entry_id -> PlTerm.term vector

  (* `entryScc (tbl, id)` returns the mutable Tarjan SCC metadata of `id`. *)
  val entryScc : state * entry_id -> scc_meta

  (* `allEntries tbl` returns all live table entry ids in deterministic ascending order. *)
  val allEntries : state -> entry_id list

  (* ---- Answers, subsumption, and consumers ---- *)

  (* `answerTruth ans` classifies `ans` as `TruthTrue`, `TruthFalse`, or `TruthUndefined`. *)
  val answerTruth : answer_rec -> truth_val

  (* `addAnswer (tbl, plSt, id, ansSkel, delayList)` inserts an answer into `id`,
     applying `id`'s subsumption mode and immediate WFS simplification. *)
  val addAnswer : state * PlTerm.state * entry_id * PlTerm.term vector * delay_lit list -> add_answer_result

  (* `addAnswerWithJoin (tbl, plSt, id, ansSkel, delayList, joinFn)` inserts an answer
     using `joinFn (oldVal, newVal)` for `SubLattice` / `SubPo` subsumption. *)
  val addAnswerWithJoin : state * PlTerm.state * entry_id * PlTerm.term vector * delay_lit list
                          * (PlTerm.term * PlTerm.term -> PlTerm.term option) -> add_answer_result

  (* `updateAnswer (tbl, plSt, id, ansIdx, newSkel, delayList)` replaces answer `ansIdx`
     in entry `id` after an external `lattice`/`po` join evaluation.

     Returns `AnswerUpdated ansIdx` when the answer changed or upgraded,
     `AnswerDup ansIdx` when unchanged, or `AnswerFalsified` if `delayList`
     is falsified by WFS. *)
  val updateAnswer : state * PlTerm.state * entry_id * int * PlTerm.term vector * delay_lit list
                     -> add_answer_result

  (* `answers (tbl, id)` returns all live (non-falsified) answers of `id` in index order. *)
  val answers : state * entry_id -> answer_rec list

  (* `unconditionalAnswers (tbl, id)` returns all unconditionally true answers of `id`. *)
  val unconditionalAnswers : state * entry_id -> answer_rec list

  (* `hasUnconditionalAnswer (tbl, id)` is `true` iff `id` has at least one unconditionally true answer. *)
  val hasUnconditionalAnswer : state * entry_id -> bool

  (* `isCompletelyFailed (tbl, id)` is `true` iff `id` is `Complete` with zero live answers. *)
  val isCompletelyFailed : state * entry_id -> bool

  (* `addConsumer (tbl, id, consumer)` suspends `consumer` on table entry `id`. *)
  val addConsumer : state * entry_id * consumer -> unit

  (* `consumers (tbl, id)` returns all consumers suspended on `id` in registration order. *)
  val consumers : state * entry_id -> consumer list

  (* `clearConsumers (tbl, id)` removes all suspended consumers from `id` upon completion. *)
  val clearConsumers : state * entry_id -> unit

  (* ---- WFS completion and residual programs ---- *)

  (* `completeScc (tbl, ids)` marks all subgoals in `ids` `Complete` and runs WFS
     positive/negative delay simplification to fixpoint. *)
  val completeScc : state * entry_id list -> unit

  (* `getResidual (tbl, id)` returns all conditional (undefined) answers of `id`
     and their simplified residual delay lists. *)
  val getResidual : state * entry_id -> residual_clause list

  (* `callResidualProgram (tbl, rootId)` returns the transitively reachable WFS
     residual program starting from `rootId` in deterministic order. *)
  val callResidualProgram : state * entry_id -> residual_clause list

  (* ---- Incremental Dependency Graph (IDG) and abolishing ---- *)

  (* `recordDepPi (tbl, entryId, pi)` records that incremental entry `entryId` depends on `pi`. *)
  val recordDepPi : state * entry_id * Wam.pi -> unit

  (* `recordDepEntry (tbl, childId, parentId)` records that `childId` depends on `parentId`. *)
  val recordDepEntry : state * entry_id * entry_id -> unit

  (* `invalidatePi (tbl, pi)` invalidates all incremental subgoals transitively depending on `pi`,
     returning the sorted list of invalidated entry ids. *)
  val invalidatePi : state * Wam.pi -> entry_id list

  (* `invalidateCall (tbl, id)` invalidates `id` and all transitive incremental dependents,
     returning the sorted list of invalidated entry ids. *)
  val invalidateCall : state * entry_id -> entry_id list

  (* `isInvalid (tbl, id)` is `true` iff table entry `id` is currently marked invalid. *)
  val isInvalid : state * entry_id -> bool

  (* `invalidSubgoals tbl` lists all currently invalid incremental entry ids in ascending order. *)
  val invalidSubgoals : state -> entry_id list

  (* `directlyDepends (tbl, id)` returns direct dynamic predicate and tabled subgoal dependencies of `id`. *)
  val directlyDepends : state * entry_id -> {pis : Wam.pi list, entries : entry_id list}

  (* `transDepends (tbl, id)` returns all transitive predicate and subgoal dependencies of `id`. *)
  val transDepends : state * entry_id -> {pis : Wam.pi list, entries : entry_id list}

  (* `beginReeval (tbl, id)` snapshots previous answer keys and resets `id` to `Active` for lazy re-evaluation. *)
  val beginReeval : state * entry_id -> unit

  (* `finishReeval (tbl, id)` completes re-evaluation of `id` and returns `true` iff its answer set changed. *)
  val finishReeval : state * entry_id -> bool

  (* `abolishAll tbl` removes all table entries and resets the tabling state. *)
  val abolishAll : state -> unit

  (* `abolishModule (tbl, modName)` removes all table entries belonging to `modName`. *)
  val abolishModule : state * string -> unit

  (* `abolishSubgoals (tbl, plSt, pi, patArgs)` removes all table entries of `pi`
     whose call skeleton unifies with `patArgs`. *)
  val abolishSubgoals : state * PlTerm.state * Wam.pi * PlTerm.term vector -> int
end
