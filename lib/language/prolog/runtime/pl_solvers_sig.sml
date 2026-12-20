(* Trail-synchronized constraint solver manager for CLP(B), CLP(Q), CLP(R),
   CLP(FD), and CHR (docs/plans/language/prolog.md, M20-M23).

   Owns active instances of `Bdd.manager`, `RationalSimplex.state`,
   `FloatSimplex.state`, `FdSolver.store`, and a trail-reversible CHR
   constraint store and propagation history table. `checkpointAll`/`restoreAll`
   and integer handle checkpoints (`checkpointMark`/`restoreMark`) rewind every
   solver state in lockstep with Prolog backtracking.

   Area: Compiler and languages *)
signature PL_SOLVERS =
sig
  (* ---- Types and exceptions ---- *)

  (* Mutable manager bundling all CLP solver stores and the CHR store. *)
  type state

  (* Combined checkpoint mark spanning all solver trails. *)
  type mark = {
    clpb : int,
    clpq : int,
    clpr : int,
    clpfd : int,
    chr : int
  }

  (* Boolean gate operator for `clpfdBool`. *)
  datatype fd_bool_op =
      FdNot    (* unary negation: `[x, y]` with `y = not x` *)
    | FdAnd    (* conjunction: `[r, x, y]` with `r <=> (x and y)` *)
    | FdOr     (* disjunction: `[r, x, y]` with `r <=> (x or y)` *)
    | FdXor    (* exclusive-or: `[r, x, y]` with `r <=> (x xor y)` *)
    | FdImp    (* implication: `[r, x, y]` with `r <=> (x => y)` *)
    | FdEquiv  (* equivalence: `[r, x, y]` with `r <=> (x <=> y)` *)

  (* Domain inspection summary returned by `clpfdInfo`. *)
  type fd_info = {
    domain : FdDomain.t,
    min : FdDomain.bound,
    max : FdDomain.bound,
    size : IntInf.int option,
    degree : int
  }

  (* Operations on `FdDomain.t` sets backing SWI-Prolog's `fdset_*` API. *)
  datatype fdset_op =
      FdSetUnion of FdDomain.t * FdDomain.t
    | FdSetInter of FdDomain.t * FdDomain.t
    | FdSetDiff of FdDomain.t * FdDomain.t
    | FdSetComplement of FdDomain.t
    | FdSetAddElem of FdDomain.t * IntInf.int
    | FdSetDelElem of FdDomain.t * IntInf.int
    | FdSetInterval of FdDomain.bound * FdDomain.bound
    | FdSetFromList of IntInf.int list

  (* Raised on invalid solver formula terms or malformed arguments, carrying
     the ISO `error(ErrorTerm, ImpDef)` term. *)
  exception SolverError of PlTerm.term

  (* ---- Lifecycle and synchronized trail checkpoints ---- *)

  (* `create ()` creates a fresh solver manager with empty CLP(B/Q/R/FD) and CHR stores. *)
  val create : unit -> state

  (* `isActive st` is `true` once any solver or CHR constraint has been posted in `st`. *)
  val isActive : state -> bool

  (* `checkpointAll st` captures a synchronized trail mark across all five solvers. *)
  val checkpointAll : state -> mark

  (* `restoreAll (st, mark)` rewinds CLP(B), CLP(Q), CLP(R), CLP(FD), and CHR to `mark`. *)
  val restoreAll : state * mark -> unit

  (* `checkpointMark st` captures a synchronized trail mark and returns its integer handle. *)
  val checkpointMark : state -> int

  (* `restoreMark (st, h)` rewinds all five solvers to the mark stored at handle `h`. *)
  val restoreMark : state * int -> unit

  (* ---- CLP(B) over lib/bdd ---- *)

  (* `clpbVarId (st, plSt, term)` returns the BDD variable id associated with unbound variable `term`.

     Raises: `SolverError` if `term` is not an unbound variable. *)
  val clpbVarId : state * PlTerm.state * PlTerm.term -> Bdd.var

  (* `clpbVarTerm (st, v)` returns `SOME varTerm` previously registered for BDD var `v`, or `NONE`. *)
  val clpbVarTerm : state * Bdd.var -> PlTerm.term option

  (* `clpbCompileFormula (st, plSt, formula)` compiles a Prolog CLP(B) boolean formula to a `Bdd.node`.

     Raises: `SolverError` on malformed boolean expressions. *)
  val clpbCompileFormula : state * PlTerm.state * PlTerm.term -> Bdd.node

  (* `clpbSat (st, plSt, formula)` conjoins `formula` into the CLP(B) store.

     Returns `NONE` if unsatisfiable (leaving the store unchanged), or
     `SOME impliedUnits` with forced `(bddVar, bool)` assignments.

     Raises: `SolverError` on malformed boolean expressions. *)
  val clpbSat : state * PlTerm.state * PlTerm.term -> (Bdd.var * bool) list option

  (* `clpbTaut (st, plSt, formula)` tests whether `formula` is entailed (`SOME true`),
     refuted (`SOME false`), or contingent (`NONE`) under the CLP(B) store.

     Raises: `SolverError` on malformed boolean expressions. *)
  val clpbTaut : state * PlTerm.state * PlTerm.term -> bool option

  (* `clpbSatCount (st, plSt, vars, formulaOpt)` counts satisfying assignments of the store
     (optionally conjoined with `formulaOpt`) over `vars`.

     Raises: `SolverError` on malformed formulas or non-variable entries. *)
  val clpbSatCount : state * PlTerm.state * Bdd.var list * PlTerm.term option -> IntInf.int

  (* `clpbWeightedMax (st, plSt, weights, formulaOpt)` maximizes linear `weights` over satisfying
     assignments of the store (optionally conjoined with `formulaOpt`).

     Raises: `SolverError` on malformed formulas. *)
  val clpbWeightedMax : state * PlTerm.state * (Bdd.var * IntInf.int) list * PlTerm.term option
                        -> (IntInf.int * (Bdd.var * bool) list) option

  (* `clpbLabelOne (st, plSt, formulaOpt)` finds one deterministic satisfying assignment of
     the store (optionally conjoined with `formulaOpt`).

     Raises: `SolverError` on malformed formulas. *)
  val clpbLabelOne : state * PlTerm.state * PlTerm.term option -> (Bdd.var * bool) list option

  (* `clpbModels (st, plSt, vars, formulaOpt, limitOpt)` enumerates up to `limitOpt` satisfying
     assignments over `vars`.

     Raises: `SolverError` on malformed formulas. *)
  val clpbModels : state * PlTerm.state * Bdd.var list * PlTerm.term option * int option
                   -> (Bdd.var * bool) list list

  (* `clpbImpliedUnits st` returns all `(bddVar, bool)` assignments forced by the current CLP(B) store. *)
  val clpbImpliedUnits : state -> (Bdd.var * bool) list

  (* ---- CLP(Q) over lib/simplex (RationalSimplex) ---- *)

  (* `clpqFreshVar st` allocates a fresh unconstrained CLP(Q) variable id. *)
  val clpqFreshVar : state -> RationalSimplex.var

  (* `clpqAdd (st, lin, rel)` asserts exact linear constraint `lin rel 0` in CLP(Q). *)
  val clpqAdd : state * RationalSimplex.lin * RationalSimplex.rel -> bool

  (* `clpqEntailed (st, lin, rel)` is `true` iff the CLP(Q) store entails `lin rel 0`. *)
  val clpqEntailed : state * RationalSimplex.lin * RationalSimplex.rel -> bool

  (* `clpqInf (st, lin)` computes the exact infimum of `lin` in CLP(Q). *)
  val clpqInf : state * RationalSimplex.lin -> RationalSimplex.opt_result

  (* `clpqSup (st, lin)` computes the exact supremum of `lin` in CLP(Q). *)
  val clpqSup : state * RationalSimplex.lin -> RationalSimplex.opt_result

  (* `clpqMinimize (st, lin)` constrains `lin` to its exact infimum in CLP(Q). *)
  val clpqMinimize : state * RationalSimplex.lin -> bool

  (* `clpqMaximize (st, lin)` constrains `lin` to its exact supremum in CLP(Q). *)
  val clpqMaximize : state * RationalSimplex.lin -> bool

  (* `clpqBbInf (st, intVars, lin, eps)` solves exact mixed-integer minimization in CLP(Q). *)
  val clpqBbInf : state * RationalSimplex.var list * RationalSimplex.lin * Rational.t
                  -> (Rational.t * (RationalSimplex.var * Rational.t) list) option

  (* `clpqProject (st, keepVars)` projects the CLP(Q) store onto `keepVars` for `dump/3`. *)
  val clpqProject : state * RationalSimplex.var list -> (RationalSimplex.lin * RationalSimplex.rel) list

  (* `clpqFixed (st, v)` returns `SOME q` iff the CLP(Q) store implies `v = q`. *)
  val clpqFixed : state * RationalSimplex.var -> Rational.t option

  (* ---- CLP(R) over lib/simplex (FloatSimplex) ---- *)

  (* `clprFreshVar st` allocates a fresh unconstrained CLP(R) variable id. *)
  val clprFreshVar : state -> FloatSimplex.var

  (* `clprAdd (st, lin, rel)` asserts linear constraint `lin rel 0` in CLP(R). *)
  val clprAdd : state * FloatSimplex.lin * FloatSimplex.rel -> bool

  (* `clprEntailed (st, lin, rel)` is `true` iff the CLP(R) store entails `lin rel 0`. *)
  val clprEntailed : state * FloatSimplex.lin * FloatSimplex.rel -> bool

  (* `clprInf (st, lin)` computes the infimum of `lin` in CLP(R). *)
  val clprInf : state * FloatSimplex.lin -> FloatSimplex.opt_result

  (* `clprSup (st, lin)` computes the supremum of `lin` in CLP(R). *)
  val clprSup : state * FloatSimplex.lin -> FloatSimplex.opt_result

  (* `clprMinimize (st, lin)` constrains `lin` to its infimum in CLP(R). *)
  val clprMinimize : state * FloatSimplex.lin -> bool

  (* `clprMaximize (st, lin)` constrains `lin` to its supremum in CLP(R). *)
  val clprMaximize : state * FloatSimplex.lin -> bool

  (* `clprBbInf (st, intVars, lin, eps)` solves mixed-integer minimization in CLP(R). *)
  val clprBbInf : state * FloatSimplex.var list * FloatSimplex.lin * real
                  -> (real * (FloatSimplex.var * real) list) option

  (* `clprProject (st, keepVars)` projects the CLP(R) store onto `keepVars` for `dump/3`. *)
  val clprProject : state * FloatSimplex.var list -> (FloatSimplex.lin * FloatSimplex.rel) list

  (* `clprFixed (st, v)` returns `SOME r` iff the CLP(R) store implies `v = r`. *)
  val clprFixed : state * FloatSimplex.var -> real option

  (* ---- CLP(FD) over lib/fd ---- *)

  (* `clpfdNewVar (st, dom)` allocates a new CLP(FD) variable with initial domain `dom`. *)
  val clpfdNewVar : state * FdDomain.t -> FdSolver.var

  (* `clpfdDomain (st, v)` returns the current `FdDomain.t` of CLP(FD) variable `v`. *)
  val clpfdDomain : state * FdSolver.var -> FdDomain.t

  (* `clpfdIn (st, v, dom)` constrains CLP(FD) variable `v` to `dom` and propagates. *)
  val clpfdIn : state * FdSolver.var * FdDomain.t -> bool

  (* `clpfdLinear (st, terms, rel, rhs)` posts `sum (c * v) rel rhs` in CLP(FD). *)
  val clpfdLinear : state * (IntInf.int * FdSolver.var) list * FdSolver.rel * IntInf.int -> bool

  (* `clpfdMul (st, x, y, z)` posts `x * y = z` in CLP(FD). *)
  val clpfdMul : state * FdSolver.var * FdSolver.var * FdSolver.var -> bool

  (* `clpfdDivMod (st, x, y, q, r)` posts floored division `(q, r) = divMod(x, y)` in CLP(FD). *)
  val clpfdDivMod : state * FdSolver.var * FdSolver.var * FdSolver.var * FdSolver.var -> bool

  (* `clpfdQuotRem (st, x, y, q, r)` posts truncated division `(q, r) = quotRem(x, y)` in CLP(FD). *)
  val clpfdQuotRem : state * FdSolver.var * FdSolver.var * FdSolver.var * FdSolver.var -> bool

  (* `clpfdAbs (st, x, y)` posts `|x| = y` in CLP(FD). *)
  val clpfdAbs : state * FdSolver.var * FdSolver.var -> bool

  (* `clpfdReify (st, b, postPos, postNeg)` posts general reification `b = 1 <=> postPos`. *)
  val clpfdReify : state * FdSolver.var * (FdSolver.store -> bool) * (FdSolver.store -> bool) -> bool

  (* `clpfdReifyLinear (st, b, terms, rel, rhs)` posts reified linear constraint `b = 1 <=> linear`. *)
  val clpfdReifyLinear : state * FdSolver.var * (IntInf.int * FdSolver.var) list * FdSolver.rel * IntInf.int -> bool

  (* `clpfdReifyDomain (st, b, x, dom)` posts reified membership `b = 1 <=> x in dom`. *)
  val clpfdReifyDomain : state * FdSolver.var * FdSolver.var * FdDomain.t -> bool

  (* `clpfdBool (st, opKind, vars)` posts Boolean gate `opKind` over `vars` in CLP(FD). *)
  val clpfdBool : state * fd_bool_op * FdSolver.var list -> bool

  (* `clpfdAllDifferent (st, vars)` posts pairwise `all_different` in CLP(FD). *)
  val clpfdAllDifferent : state * FdSolver.var list -> bool

  (* `clpfdAllDistinct (st, vars)` posts domain-consistent Regin `all_distinct` in CLP(FD). *)
  val clpfdAllDistinct : state * FdSolver.var list -> bool

  (* `clpfdGcc (st, vars, counts, closed)` posts `global_cardinality` in CLP(FD). *)
  val clpfdGcc : state * FdSolver.var list * (IntInf.int * FdSolver.var) list * bool -> bool

  (* `clpfdElement (st, idx, arr, valVar)` posts 1-based `element(idx, arr, valVar)` in CLP(FD). *)
  val clpfdElement : state * FdSolver.var * FdSolver.var vector * FdSolver.var -> bool

  (* `clpfdTuplesIn (st, rows, tuples)` posts `tuples_in(rows, tuples)` in CLP(FD). *)
  val clpfdTuplesIn : state * FdSolver.var list list * IntInf.int list list -> bool

  (* `clpfdCumulative (st, tasks, limit)` posts `cumulative(tasks, limit)` in CLP(FD). *)
  val clpfdCumulative : state * {start : FdSolver.var, dur : FdSolver.var, end_ : FdSolver.var, height : FdSolver.var} list
                        * FdSolver.var -> bool

  (* `clpfdCircuit (st, succs)` posts Hamiltonian `circuit(succs)` in CLP(FD). *)
  val clpfdCircuit : state * FdSolver.var vector -> bool

  (* `clpfdAutomaton (st, vars, startState, acceptStates, transitions)` posts `automaton` in CLP(FD). *)
  val clpfdAutomaton : state * FdSolver.var list * int * int list * (int * IntInf.int * int) list -> bool

  (* `clpfdLexChain (st, rows)` posts `lex_chain(rows)` in CLP(FD). *)
  val clpfdLexChain : state * FdSolver.var list list -> bool

  (* `clpfdLabelAll (st, opts, limitOpt)` enumerates up to `limitOpt` CLP(FD) labeling solutions. *)
  val clpfdLabelAll : state * {vars : FdSolver.var list, sel : FdSolver.var_sel, ord : FdSolver.val_ord, obj : FdSolver.obj}
                      * int option -> (FdSolver.var * IntInf.int) list list

  (* `clpfdLabelNext (st, opts)` returns the first solution of `opts` (or optimal under `Minimize`/`Maximize`). *)
  val clpfdLabelNext : state * {vars : FdSolver.var list, sel : FdSolver.var_sel, ord : FdSolver.val_ord, obj : FdSolver.obj}
                       -> (FdSolver.var * IntInf.int) list option

  (* `clpfdFdSetOp opKind` evaluates an `FdDomain.t` set operation for `fdset_*`. *)
  val clpfdFdSetOp : fdset_op -> FdDomain.t

  (* `clpfdInfo (st, v)` returns domain, bounds, size, and propagator degree of CLP(FD) variable `v`. *)
  val clpfdInfo : state * FdSolver.var -> fd_info

  (* ---- Trail-reversible CHR store & propagation history ---- *)

  (* `chrStoreAdd (st, functorId, args)` adds a live CHR constraint, returning its unique id. *)
  val chrStoreAdd : state * int * PlTerm.term vector -> int

  (* `chrStoreKill (st, id)` marks CHR constraint `id` dead (reversibly), returning `true` iff it was alive. *)
  val chrStoreKill : state * int -> bool

  (* `chrStoreAlive (st, id)` is `true` iff CHR constraint `id` is currently alive in the store. *)
  val chrStoreAlive : state * int -> bool

  (* `chrStoreGet (st, id)` returns `SOME (functorId, args)` if CHR constraint `id` is alive, or `NONE`. *)
  val chrStoreGet : state * int -> (int * PlTerm.term vector) option

  (* `chrStoreLookup (st, functorId)` lists all alive CHR constraints with `functorId` in creation order. *)
  val chrStoreLookup : state * int -> (int * PlTerm.term vector) list

  (* `chrStoreAll st` lists all alive CHR constraints `(id, functorId, args)` in creation order. *)
  val chrStoreAll : state -> (int * int * PlTerm.term vector) list

  (* `chrHistoryCheckAdd (st, ruleName, ids)` records `(ruleName, ids)` in the CHR propagation history.

     Returns `true` if the tuple was fresh and newly recorded (trailed for backtracking),
     or `false` if this rule already fired on `ids`. *)
  val chrHistoryCheckAdd : state * string * int list -> bool
end
