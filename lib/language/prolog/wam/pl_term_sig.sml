(* Shared Prolog runtime term representation, interned atom and functor tables,
   conditional backtracking trail, forward trail, and cycle-safe term operations.

   The `term` datatype is shared identically between the WAM-lite reference
   interpreter and the frozen SML runtime support layer linked by compiled
   Prolog programs (`docs/plans/language/prolog.md`, M7 and M8). Unbound
   variables carry a monotonic creation identifier for GC-safe ISO standard
   order, a choice-point generation stamp for conditional trailing, and an
   attribute list for SWI/hProlog attributed variables.

   Area: Compiler and languages *)
signature PL_TERM =
sig
  (* ---- Runtime term representation ---- *)

  (* A linked list of module-keyed attributes attached to an unbound variable. *)
  datatype attr_entry =
      AttrEntry of int * term * attr_entry   (* module atom id, attribute value, and remaining entries *)
    | AttrNil                                (* no further attributes *)

  (* The mutable cell state of a logic variable. *)
  and binding =
      Unbound of int * int * attr_entry      (* monotonic var id, creation generation, and attributes *)
    | Bound of term                          (* dereferencing link to the bound term *)

  (* A Prolog runtime term; constructors are ordered deterministically for
     cross-unit ABI compatibility. *)
  and term =
      Atom of int                            (* interned atom identifier *)
    | Blob of int * int                      (* opaque handle: kind tag and handle id *)
    | Dict of term * (int * term) vector ref (* SWI-7 dict: tag term and mutable sorted key-value pairs *)
    | Fix of int                             (* immediate 63-bit signed fixnum integer *)
    | Float of real                          (* IEEE-754 binary64 floating-point number *)
    | Int of IntInf.int                      (* arbitrary-precision integer *)
    | List of term * term                    (* specialized cons cell `[H|T]` *)
    | Rat of IntInf.int * IntInf.int         (* canonical reduced rational `p/q` with `q > 1` *)
    | Str of int * term vector               (* general compound term `f(A1..An)` with arity `0` or `>= 4` *)
    | Str1 of int * term                     (* flat 1-argument compound term `f(A1)` *)
    | Str2 of int * term * term              (* flat 2-argument compound term `f(A1, A2)` *)
    | Str3 of int * term * term * term       (* flat 3-argument compound term `f(A1, A2, A3)` *)
    | String of string                       (* SWI-7 atomic string *)
    | Var of binding ref                     (* mutable logic variable cell *)

  (* ---- Immediate fixnum integer helpers ---- *)

  (* Minimum integer representable as an immediate `Fix` term. *)
  val fixMin : IntInf.int

  (* Maximum integer representable as an immediate `Fix` term. *)
  val fixMax : IntInf.int

  (* `fitsFixnum z` returns `true` iff `z` lies in `[fixMin, fixMax]`. *)
  val fitsFixnum : IntInf.int -> bool

  (* `fromInt n` constructs a canonical `Fix n` integer term. *)
  val fromInt : int -> term

  (* `fromIntInf z` constructs `Fix (IntInf.toInt z)` when `fitsFixnum z`, or `Int z` otherwise. *)
  val fromIntInf : IntInf.int -> term

  (* `toIntInf t` returns `SOME z` when `deref t` is `Fix` or `Int`, or `NONE` otherwise. *)
  val toIntInf : term -> IntInf.int option

  (* ---- Well-known atom and blob identifiers ---- *)

  (* Atom id `0`, for the empty list atom `"[]"`. *)
  val atomNil : int
  (* Atom id `1`, for the list cons functor `"."`. *)
  val atomCons : int
  (* Atom id `2`, for the conjunction functor `","`. *)
  val atomComma : int
  (* Atom id `3`, for the disjunction functor `";"`. *)
  val atomSemi : int
  (* Atom id `4`, for the if-then functor `"->"`. *)
  val atomArrow : int
  (* Atom id `5`, for the cut atom `"!"`. *)
  val atomCut : int
  (* Atom id `6`, for `"true"`. *)
  val atomTrue : int
  (* Atom id `7`, for `"fail"`. *)
  val atomFail : int
  (* Atom id `8`, for `"false"`. *)
  val atomFalse : int
  (* Atom id `9`, for `"error"`. *)
  val atomError : int
  (* Atom id `10`, for the module qualification functor `":"`. *)
  val atomColon : int
  (* Atom id `11`, for the curly-brace atom `"{}"`. *)
  val atomCurly : int
  (* Atom id `12`, for the default user module `"user"`. *)
  val atomUser : int
  (* Atom id `13`, for the clause neck functor `":-"`. *)
  val atomNeck : int
  (* Atom id `14`, for the unification functor `"="`. *)
  val atomEq : int
  (* Atom id `15`, for `"attr"`. *)
  val atomAttr : int

  (* Blob kind tag `0`, for captured delimited continuations. *)
  val blobCont : int
  (* Blob kind tag `1`, for cut-level handles. *)
  val blobCut : int
  (* Blob kind tag `2`, for I/O stream handles. *)
  val blobStream : int
  (* Blob kind tag `3`, for external constraint-solver handles. *)
  val blobSolver : int
  (* Blob kind tag `4`, for tabling handles. *)
  val blobTable : int

  (* ---- Interned atom and functor tables ---- *)

  (* Mutable table mapping atom names bijectively to sequential integer ids. *)
  type atom_table

  (* Mutable table mapping `(atom_id, arity)` pairs to sequential functor ids. *)
  type functor_table

  (* `newAtomTable ()` creates an atom table pre-populated with the well-known
     atoms `0..15`. *)
  val newAtomTable : unit -> atom_table

  (* `atomTableFromVector v` creates an atom table initialized with the names in
     `v` at their exact indices. *)
  val atomTableFromVector : string vector -> atom_table

  (* `internAtom (tbl, name)` returns the integer id of `name`, inserting it if
     not already present. *)
  val internAtom : atom_table * string -> int

  (* `lookupAtom (tbl, name)` returns `SOME id` if `name` is interned in `tbl`,
     or `NONE` otherwise. *)
  val lookupAtom : atom_table * string -> int option

  (* `atomName (tbl, id)` returns the string spelling of atom `id`.

     Raises: `Subscript` if `id` is out of range. *)
  val atomName : atom_table * int -> string

  (* `atomCount tbl` returns the number of interned atoms in `tbl`. *)
  val atomCount : atom_table -> int

  (* `atomTableToVector tbl` snapshots all interned atoms in id order. *)
  val atomTableToVector : atom_table -> string vector

  (* `newFunctorTable ()` creates an empty functor table. *)
  val newFunctorTable : unit -> functor_table

  (* `functorTableFromVector v` creates a functor table initialized with the
     `(atom_id, arity)` entries in `v` at their exact indices. *)
  val functorTableFromVector : (int * int) vector -> functor_table

  (* `internFunctor (tbl, atomId, arity)` returns the functor id for
     `(atomId, arity)`, inserting it if absent. *)
  val internFunctor : functor_table * int * int -> int

  (* `lookupFunctor (tbl, atomId, arity)` returns `SOME fid` if
     `(atomId, arity)` is interned, or `NONE` otherwise. *)
  val lookupFunctor : functor_table * int * int -> int option

  (* `functorInfo (tbl, fid)` returns `(atomId, arity)` for functor `fid`.

     Raises: `Subscript` if `fid` is out of range. *)
  val functorInfo : functor_table * int -> int * int

  (* `functorCount tbl` returns the number of interned functors in `tbl`. *)
  val functorCount : functor_table -> int

  (* `functorTableToVector tbl` snapshots all interned functors in id order. *)
  val functorTableToVector : functor_table -> (int * int) vector

  (* ---- Trail, variable state, and attributed wakeups ---- *)

  (* ISO `occurs_check` flag mode governing unification. *)
  datatype occurs_check =
      OccursFalse    (* rational-tree unification without occurs check *)
    | OccursTrue     (* fail unification on an occurs-check cycle *)
    | OccursError    (* signal an ISO representation error on an occurs-check cycle *)

  (* Outcome of unifying two terms. *)
  datatype unify_result =
      UnifyOk           (* unification succeeded *)
    | UnifyFail         (* terms do not unify or failed occurs check *)
    | UnifyOccursError  (* occurs check failed under `OccursError` mode *)

  (* A pending attributed-variable wakeup: bound variable cell, its prior
     attribute list, and the term it was bound to. *)
  type wakeup = binding ref * attr_entry * term

  (* A captured forward trail slice for delimited continuation replay. *)
  type forward_trail = (binding ref * binding) vector

  (* Mutable runtime state holding tables, trail, generation counter, prompt
     depth, occurs-check mode, and pending wakeups. *)
  type state

  (* `newState ()` creates a fresh runtime state with default atom and functor
     tables and `OccursFalse`. *)
  val newState : unit -> state

  (* `newStateWith {atoms, functors, occurs_check}` creates a runtime state
     initialized with the given tables and occurs-check mode. *)
  val newStateWith : {atoms : atom_table, functors : functor_table, occurs_check : occurs_check} -> state

  (* `atoms st` returns the atom table of `st`. *)
  val atoms : state -> atom_table

  (* `functors st` returns the functor table of `st`. *)
  val functors : state -> functor_table

  (* `cpGen st` returns the current monotonic choice-point generation. *)
  val cpGen : state -> int

  (* `bumpCpGen st` increments the choice-point generation counter and returns
     the new value. *)
  val bumpCpGen : state -> int

  (* `promptDepth st` returns the current nesting depth of active `reset`
     prompts. *)
  val promptDepth : state -> int

  (* `enterPrompt st` increments the active prompt nesting depth. *)
  val enterPrompt : state -> unit

  (* `leavePrompt st` decrements the active prompt nesting depth if positive. *)
  val leavePrompt : state -> unit

  (* `setPromptDepth (st, depth)` sets the active prompt nesting depth to
     `depth`. *)
  val setPromptDepth : state * int -> unit

  (* `occursCheck st` returns the current `occurs_check` mode of `st`. *)
  val occursCheck : state -> occurs_check

  (* `setOccursCheck (st, mode)` updates the `occurs_check` mode of `st`. *)
  val setOccursCheck : state * occurs_check -> unit

  (* `freshVar st` allocates a fresh unbound variable with a monotonic id and
     current generation stamp. *)
  val freshVar : state -> term

  (* `deref t` follows `Bound` variable chains to the representative term. *)
  val deref : term -> term

  (* `bind st (cell, value)` binds an unbound `cell` to `value`, conditionally
     trailing it and queuing wakeups if it carries attributes. *)
  val bind : state -> binding ref * term -> unit

  (* `putAttr st (t, modId, attrVal)` attaches or replaces attribute `modId` on
     an unbound variable `t`, returning `true`, or `false` if `t` is nonvar. *)
  val putAttr : state -> term * int * term -> bool

  (* `getAttr (t, modId)` returns `SOME attrVal` if `t` is an unbound variable
     with attribute `modId`, or `NONE` otherwise. *)
  val getAttr : term * int -> term option

  (* `delAttr st (t, modId)` removes attribute `modId` from unbound variable `t`
     if present, trailing the previous state when needed. *)
  val delAttr : state -> term * int -> unit

  (* `hasWakeups st` returns `true` when at least one attributed-variable wakeup
     is pending. *)
  val hasWakeups : state -> bool

  (* `takeWakeups st` drains and returns all pending attributed-variable wakeups
     in FIFO order. *)
  val takeWakeups : state -> wakeup list

  (* `clearWakeups st` discards all pending attributed-variable wakeups. *)
  val clearWakeups : state -> unit

  (* `trailMark st` returns the current trail watermark index. *)
  val trailMark : state -> int

  (* `trailUndo st mark` unwinds all trailed cell mutations back to `mark`. *)
  val trailUndo : state -> int -> unit

  (* `tidyTrail (st, mark, cutGen)` compacts obsolete trail entries above `mark`
     whose variable creation generation is at least `cutGen`.

     Does nothing when `promptDepth st > 0` so active forward trails stay exact. *)
  val tidyTrail : state * int * int -> unit

  (* `trailSlice st mark` captures a forward trail slice recording the current
     bindings of all cells trailed since `mark`. *)
  val trailSlice : state -> int -> forward_trail

  (* `trailReplay st slice` re-applies a captured forward trail slice, trailing
     each overwritten cell against the current execution context. *)
  val trailReplay : state -> forward_trail -> unit

  (* ---- Term construction and cycle-safe operations ---- *)

  (* `mkStr (fid, args)` builds flat `Str1`, `Str2`, or `Str3` for arities 1..3
     and `Str (fid, args)` otherwise; cons lists use `List` explicitly. *)
  val mkStr : int * term vector -> term

  (* `makeStr st (fid, args)` builds `List (a0, a1)` when `fid` is `"."/2`, and
     dispatches via `mkStr` to `Str1`/`Str2`/`Str3`/`Str` otherwise. *)
  val makeStr : state -> int * term vector -> term

  (* `strFunctor t` returns `SOME fid` if `deref t` is `Str`, `Str1`, `Str2`,
     or `Str3`, and `NONE` otherwise. *)
  val strFunctor : term -> int option

  (* `strArity t` returns `SOME arity` if `deref t` is `Str`, `Str1`, `Str2`,
     or `Str3`, and `NONE` otherwise. *)
  val strArity : term -> int option

  (* `strArgs t` returns `SOME args` as a vector if `deref t` is `Str`, `Str1`,
     `Str2`, or `Str3`, and `NONE` otherwise. *)
  val strArgs : term -> term vector option

  (* `strArg (t, i)` returns `SOME arg` for zero-based argument `i` of a
     `Str`, `Str1`, `Str2`, `Str3`, or `List` term, and `NONE` otherwise. *)
  val strArg : term * int -> term option

  (* `makeList ts` builds a proper Prolog list from `ts` terminated by
     `Atom atomNil`. *)
  val makeList : term list -> term

  (* `unify st (t1, t2)` unifies `t1` and `t2` according to `st`'s
     `occurs_check` mode, rolling back partial bindings on failure. *)
  val unify : state -> term * term -> unify_result

  (* `unifyWithOccursCheck st (t1, t2)` unifies `t1` and `t2` with strict occurs
     checking regardless of `st`'s current flag. *)
  val unifyWithOccursCheck : state -> term * term -> unify_result

  (* `termEq (t1, t2)` tests cycle-safe structural term identity (`==/2`). *)
  val termEq : term * term -> bool

  (* `termCompare st (t1, t2)` compares `t1` and `t2` under cycle-safe ISO
     7.2.1 standard term order (`@<`). *)
  val termCompare : state -> term * term -> order

  (* `acyclicTerm t` returns `true` iff `t` contains no cycles. *)
  val acyclicTerm : term -> bool

  (* `ground t` returns `true` iff `t` contains no unbound variables, terminating
     on cyclic terms. *)
  val ground : term -> bool

  (* `termVariables t` returns the distinct unbound variables of `t` in
     left-to-right first-occurrence order, terminating on cyclic terms. *)
  val termVariables : term -> term list

  (* `copyTerm st t` copies `t` with fresh variables, preserving sharing and
     cycles while stripping attributes. *)
  val copyTerm : state -> term -> term

  (* `copyTerms st ts` copies a list of terms together under one shared variable
     renaming map, preserving cross-term sharing and cycles. *)
  val copyTerms : state -> term list -> term list

  (* `copyTerm3 st t` copies `t` without attributes and returns the extracted
     `(copiedVar, modAtomId, copiedAttrVal)` triples in deterministic order. *)
  val copyTerm3 : state -> term -> term * (term * int * term) list

  (* `toString st t` formats `t` as a readable, cycle-safe diagnostic string. *)
  val toString : state -> term -> string
end
