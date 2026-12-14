(* WAM-lite intermediate language datatypes and inspection utilities
   (wam_sig.sml).

   Implements: WAM *)
structure Wam : WAM =
struct
  type pi = {module : string, name : string, arity : int}

  datatype det = Det | Semidet | Multi | Nondet

  type reg = int

  type lbl = int

  datatype instr =
      GetVar of reg * reg
    | GetVal of reg * reg
    | GetAtom of int * reg
    | GetInt of IntInf.int * reg
    | GetFloat of real * reg
    | GetString of string * reg
    | GetRat of IntInf.int * IntInf.int * reg
    | GetList of reg * reg * reg
    | GetStr of int * int * reg * reg list
    | PutVar of reg
    | PutAtom of reg * int
    | PutInt of reg * IntInf.int
    | PutFloat of reg * real
    | PutString of reg * string
    | PutRat of reg * IntInf.int * IntInf.int
    | PutList of reg * reg * reg
    | PutStr of reg * int * reg list
    | PutDict of reg * reg * (int * reg) list
    | SwitchOnTerm of {
        arg : reg,
        l_var : lbl option,
        l_atom : lbl option,
        l_int : lbl option,
        l_float : lbl option,
        l_list : lbl option,
        l_str : lbl option,
        l_other : lbl option
      }
    | SwitchOnConst of {
        arg : reg,
        atoms : (int * lbl) list,
        ints : (IntInf.int * lbl) list,
        default : lbl option
      }
    | SwitchOnStruct of {
        arg : reg,
        table : (int * lbl) list,
        default : lbl option
      }
    | Try of lbl * lbl
    | Retry of lbl * lbl
    | Trust of lbl
    | Jump of lbl
    | GetLevel of reg
    | Cut of reg
    | NeckCut
    | Call of pi * reg list * lbl
    | Execute of pi * reg list
    | Proceed
    | Fail
    | DirectCall of pi * reg list * reg option
    | BranchBool of reg * lbl * lbl
    | Catch of lbl * reg * lbl
    | Throw of reg
    | Reset of lbl * reg * reg * lbl
    | Shift of reg
    | Builtin of string * reg list * reg option
    | Span of string * int * int

  type block = {label : lbl, instrs : instr list}

  type proc = {
    pi : pi,
    det : det,
    shift_free : bool,
    dynamic : bool,
    arity : int,
    nregs : int,
    entry : lbl,
    blocks : block list
  }

  type program = {
    atoms : string vector,
    functors : (int * int) vector,
    procs : proc list,
    init : pi list
  }

  fun piEq (a : pi, b : pi) : bool =
    #arity a = #arity b andalso #name a = #name b andalso #module a = #module b

  fun piCompare (a : pi, b : pi) : order =
    case String.compare (#module a, #module b) of
      EQUAL =>
        (case String.compare (#name a, #name b) of
           EQUAL => Int.compare (#arity a, #arity b)
         | ord => ord)
    | ord => ord

  fun piToString ({module, name, arity} : pi) : string =
    module ^ ":" ^ name ^ "/" ^ Int.toString arity

  fun isTerminator (i : instr) : bool =
    case i of
      Proceed => true
    | Fail => true
    | Execute _ => true
    | Jump _ => true
    | Try _ => true
    | Retry _ => true
    | Trust _ => true
    | SwitchOnTerm _ => true
    | SwitchOnConst _ => true
    | SwitchOnStruct _ => true
    | Call _ => true
    | Throw _ => true
    | BranchBool _ => true
    | Catch _ => true
    | Reset _ => true
    | _ => false

  fun optToList NONE = []
    | optToList (SOME x) = [x]

  fun targetLabels (i : instr) : lbl list =
    case i of
      SwitchOnTerm {l_var, l_atom, l_int, l_float, l_list, l_str, l_other, ...} =>
        optToList l_var @ optToList l_atom @ optToList l_int @ optToList l_float
        @ optToList l_list @ optToList l_str @ optToList l_other
    | SwitchOnConst {atoms, ints, default, ...} =>
        List.map #2 atoms @ List.map #2 ints @ optToList default
    | SwitchOnStruct {table, default, ...} =>
        List.map #2 table @ optToList default
    | Try (b, a) => [b, a]
    | Retry (b, a) => [b, a]
    | Trust b => [b]
    | Jump l => [l]
    | Call (_, _, cont) => [cont]
    | BranchBool (_, lt, lf) => [lt, lf]
    | Catch (b, _, h) => [b, h]
    | Reset (b, _, _, a) => [b, a]
    | _ => []

  fun usedRegs (i : instr) : reg list =
    case i of
      GetVar (d, s) => [d, s]
    | GetVal (r1, r2) => [r1, r2]
    | GetAtom (_, r) => [r]
    | GetInt (_, r) => [r]
    | GetFloat (_, r) => [r]
    | GetString (_, r) => [r]
    | GetRat (_, _, r) => [r]
    | GetList (s, h, t) => [s, h, t]
    | GetStr (_, _, s, args) => s :: args
    | PutVar r => [r]
    | PutAtom (r, _) => [r]
    | PutInt (r, _) => [r]
    | PutFloat (r, _) => [r]
    | PutString (r, _) => [r]
    | PutRat (r, _, _) => [r]
    | PutList (d, h, t) => [d, h, t]
    | PutStr (d, _, args) => d :: args
    | PutDict (d, tg, kvs) => d :: tg :: List.map #2 kvs
    | SwitchOnTerm {arg, ...} => [arg]
    | SwitchOnConst {arg, ...} => [arg]
    | SwitchOnStruct {arg, ...} => [arg]
    | GetLevel r => [r]
    | Cut r => [r]
    | Call (_, args, _) => args
    | Execute (_, args) => args
    | DirectCall (_, args, dst) => args @ optToList dst
    | BranchBool (r, _, _) => [r]
    | Catch (_, ball, _) => [ball]
    | Throw r => [r]
    | Reset (_, ball, cont, _) => [ball, cont]
    | Shift r => [r]
    | Builtin (_, args, dst) => args @ optToList dst
    | _ => []

  fun findProc (prog : program, target : pi) : proc option =
    List.find (fn p => piEq (#pi p, target)) (#procs prog)

  fun findBlock (p : proc, target : lbl) : block option =
    List.find (fn b => #label b = target) (#blocks p)
end
