(* WAM-lite intermediate language for rprolog (docs/plans/language/prolog.md,
   D2 and M7).

   WAM-lite retains classic WAM head/body unification, two-stream read/write
   structure matching, first-argument indexing, choice-point chains, cut
   levels, exceptions, and delimited control, while omitting WAM stack frames,
   permanent Y variables, and heap-top resets that Rune's Mid closure
   conversion and generational GC handle automatically.

   Area: Compiler and languages *)
signature WAM =
sig
  (* ---- Identifiers and annotations ---- *)

  (* A fully qualified predicate indicator: module, functor name, and arity. *)
  type pi = {module : string, name : string, arity : int}

  (* Static determinism classification of a compiled procedure. *)
  datatype det =
      Det        (* succeeds exactly once or throws *)
    | Semidet    (* succeeds at most once *)
    | Multi      (* succeeds one or more times *)
    | Nondet     (* succeeds zero or more times *)

  (* A virtual register index within a procedure, zero-based. *)
  type reg = int

  (* A basic-block label within a procedure, non-negative. *)
  type lbl = int

  (* ---- Instructions ---- *)

  (* A WAM-lite instruction. *)
  datatype instr =
      (* copy `src` into `dst`: `GetVar (dst, src)` *)
      GetVar of reg * reg
      (* unify registers `r1` and `r2` *)
    | GetVal of reg * reg
      (* unify atom `atomId` with register `r` *)
    | GetAtom of int * reg
      (* unify integer `z` with register `r` *)
    | GetInt of IntInf.int * reg
      (* unify float `f` with register `r` *)
    | GetFloat of real * reg
      (* unify SWI-7 string `s` with register `r` *)
    | GetString of string * reg
      (* unify rational `p/q` with register `r` *)
    | GetRat of IntInf.int * IntInf.int * reg
      (* two-stream read/write list match: `GetList (src, head, tail)` *)
    | GetList of reg * reg * reg
      (* two-stream read/write compound match: `GetStr (fid, arity, src, args)` *)
    | GetStr of int * int * reg * reg list
      (* allocate a fresh unbound variable into `dst` *)
    | PutVar of reg
      (* store atom `atomId` into `dst` *)
    | PutAtom of reg * int
      (* store integer `z` into `dst` *)
    | PutInt of reg * IntInf.int
      (* store float `f` into `dst` *)
    | PutFloat of reg * real
      (* store SWI-7 string `s` into `dst` *)
    | PutString of reg * string
      (* store rational `p/q` into `dst` *)
    | PutRat of reg * IntInf.int * IntInf.int
      (* build cons cell `[head|tail]` into `dst`: `PutList (dst, head, tail)` *)
    | PutList of reg * reg * reg
      (* build compound term into `dst`: `PutStr (dst, fid, args)` *)
    | PutStr of reg * int * reg list
      (* build SWI-7 dict into `dst` from `tag` and `(keyAtomId, valReg)` entries *)
    | PutDict of reg * reg * (int * reg) list
      (* first-argument type dispatch terminator *)
    | SwitchOnTerm of {
        arg : reg,            (* register to inspect *)
        l_var : lbl option,   (* branch when unbound variable *)
        l_atom : lbl option,  (* branch when atom *)
        l_int : lbl option,   (* branch when integer *)
        l_float : lbl option, (* branch when float *)
        l_list : lbl option,  (* branch when cons cell *)
        l_str : lbl option,   (* branch when compound structure *)
        l_other : lbl option  (* branch when string, rational, blob, or dict *)
      }
      (* constant dispatch terminator *)
    | SwitchOnConst of {
        arg : reg,                      (* register to inspect *)
        atoms : (int * lbl) list,       (* atom id dispatch table *)
        ints : (IntInf.int * lbl) list, (* integer dispatch table *)
        default : lbl option            (* fallback label when no entry matches *)
      }
      (* structure functor dispatch terminator *)
    | SwitchOnStruct of {
        arg : reg,                 (* register to inspect *)
        table : (int * lbl) list,  (* functor id dispatch table *)
        default : lbl option       (* fallback label when no entry matches *)
      }
      (* push choice point for `alt` and jump to `body`: `Try (body, alt)` *)
    | Try of lbl * lbl
      (* update choice point to `alt` and jump to `body`: `Retry (body, alt)` *)
    | Retry of lbl * lbl
      (* jump to final alternative `body` without pushing a choice point *)
    | Trust of lbl
      (* unconditional jump to `target` *)
    | Jump of lbl
      (* save the enclosing cut level into `dst` *)
    | GetLevel of reg
      (* cut choice points back to the level stored in `r` *)
    | Cut of reg
      (* cut choice points back to the current procedure entry level *)
    | NeckCut
      (* CPS call to `callee` with `args`, continuing at `cont` on success *)
    | Call of pi * reg list * lbl
      (* tail call to `callee` with `args` *)
    | Execute of pi * reg list
      (* succeed and invoke the active success continuation *)
    | Proceed
      (* fail and invoke the active failure continuation *)
    | Fail
      (* shift-free `Det`/`Semidet` call; `SOME r` captures boolean result *)
    | DirectCall of pi * reg list * reg option
      (* branch to `onTrue` or `onFalse` on boolean register `r` *)
    | BranchBool of reg * lbl * lbl
      (* run `body` with exception handler `handler` receiving ball in `ballReg` *)
    | Catch of lbl * reg * lbl
      (* raise the term in `ballReg` to the innermost catcher *)
    | Throw of reg
      (* run `body` under a prompt, continuing at `after` with `ballReg` and `contReg` *)
    | Reset of lbl * reg * reg * lbl
      (* suspend to the innermost `Reset` prompt with the term in `ballReg` *)
    | Shift of reg
      (* invoke named runtime builtin with `args` and optional destination register *)
    | Builtin of string * reg list * reg option
      (* source position annotation: file path, line, and column *)
    | Span of string * int * int

  (* ---- Blocks, procedures, and programs ---- *)

  (* A labeled basic block ending in a terminator instruction. *)
  type block = {
    label : lbl,          (* unique label within the enclosing procedure *)
    instrs : instr list   (* non-empty sequence of instructions *)
  }

  (* A compiled Prolog procedure in WAM-lite form. *)
  type proc = {
    pi : pi,              (* qualified predicate indicator *)
    det : det,            (* determinism classification *)
    shift_free : bool,    (* true when no unhandled `Shift` can escape *)
    dynamic : bool,       (* true for dynamic database predicates *)
    arity : int,          (* number of arguments, matching `#arity pi` *)
    nregs : int,          (* total virtual register slots, at least `arity` *)
    entry : lbl,          (* entry basic-block label *)
    blocks : block list   (* basic blocks comprising the procedure *)
  }

  (* A self-contained WAM-lite program unit. *)
  type program = {
    atoms : string vector,          (* interned atom spelling table *)
    functors : (int * int) vector,  (* interned `(atomId, arity)` functor table *)
    procs : proc list,              (* procedure definitions *)
    init : pi list                  (* initialization goals executed in order *)
  }

  (* ---- Inspection utilities ---- *)

  (* `piEq (a, b)` returns `true` iff `a` and `b` denote the same predicate. *)
  val piEq : pi * pi -> bool

  (* `piCompare (a, b)` orders predicate indicators lexicographically by
     module, name, and arity. *)
  val piCompare : pi * pi -> order

  (* `piToString pi` formats `pi` as `"module:name/arity"`. *)
  val piToString : pi -> string

  (* `isTerminator instr` returns `true` iff `instr` ends a basic block. *)
  val isTerminator : instr -> bool

  (* `targetLabels instr` lists all basic-block labels referenced by `instr`
     in deterministic order. *)
  val targetLabels : instr -> lbl list

  (* `usedRegs instr` lists all register indices referenced by `instr` in
     deterministic order. *)
  val usedRegs : instr -> reg list

  (* `findProc (prog, pi)` returns `SOME proc` if `pi` is defined in `prog`,
     or `NONE` otherwise. *)
  val findProc : program * pi -> proc option

  (* `findBlock (proc, label)` returns `SOME block` if `label` exists in
     `proc`, or `NONE` otherwise. *)
  val findBlock : proc * lbl -> block option
end
