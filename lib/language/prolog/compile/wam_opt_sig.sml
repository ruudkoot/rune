(* WAM-lite clause indexing, mode inference, and CFG/peephole optimization
   (docs/plans/performance/dynamic-frontends.md, M8).

   Provides multi-argument and deep clause indexing for `PlCompile`, per-procedure
   mode inference (`ModeIn`, `ModeOut`, `ModeAny`) for `Det`/`Semidet`
   unboxed-output optimization, and local CFG/peephole cleanups preserving exact
   ISO Prolog clause ordering, choice-point order, and cut semantics.

   Area: Compiler and languages *)
signature WAM_OPT =
sig
  (* ---- Multi-argument and deep clause indexing ---- *)

  (* Compiled clause summary supplied to `emitMultiIndex`: the clause head's
     top-level argument ASTs together with the entry label of its compiled
     clause body. *)
  type index_clause = {
    headArgs : PlAst.term list,
    label : int
  }

  (* Builder callbacks passed to `emitMultiIndex` so indexing switches allocate
     registers, labels, and blocks inside the host procedure builder. *)
  type index_ctx = {
    arity : int,
    internAtom : string -> int,
    internFunctor : int * int -> int,
    freshLbl : unit -> int,
    freshReg : unit -> int,
    emitSingleBlock : int * Wam.instr list -> unit,
    emitChoiceChain : int list -> int
  }

  (* `emitMultiIndex (icx, clauses)` builds a multi-argument and deep indexing
     tree over `clauses` inside `icx`, returning the entry block label.

     Indexes on whichever argument or nested compound/list child best
     discriminates `clauses`, partitioning on variable positions so ISO clause
     ordering, choice-point order, and cut semantics are strictly preserved. *)
  val emitMultiIndex : index_ctx * index_clause list -> int

  (* ---- Mode analysis ---- *)

  (* Inferred per-parameter usage mode for a compiled WAM-lite procedure. *)
  datatype arg_mode =
      ModeIn   (* argument is inspected/matched as an input or guard *)
    | ModeOut  (* argument receives deterministic/semidet output construction only *)
    | ModeAny  (* bidirectional, polymorphic, or unknown dataflow *)

  (* Mode and determinism summary inferred for one procedure. *)
  type proc_modes = {
    pi : Wam.pi,
    det : Wam.det,
    args : arg_mode list
  }

  (* `inferModes prog` infers per-parameter modes across all procedures in
     `prog` by whole-program fixpoint propagation. *)
  val inferModes : Wam.program -> proc_modes list

  (* ---- CFG and peephole optimization ---- *)

  (* `optimizeProc proc` simplifies unreachable blocks, trivial switches,
     single-predecessor jumps, local `GetVar` copies, and dead pure register
     writes in `proc`, returning a semantically equivalent `WamLint`-valid
     procedure. *)
  val optimizeProc : Wam.proc -> Wam.proc

  (* `optimizeProgram (extraRoots, prog)` optimizes all procedures in `prog`
     and prunes procedures unreachable from `#init prog` and `extraRoots`. *)
  val optimizeProgram : Wam.pi list * Wam.program -> Wam.program
end
