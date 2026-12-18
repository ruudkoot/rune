(* Implements: SCM_CORE *)
structure ScmCore :> SCM_CORE =
struct
  type span = {file : string, line : int, col : int}

  val noSpan : span = {file = "", line = 0, col = 0}

  fun formatSpan ({file, line, col} : span) : string =
    if file = "" andalso line = 0 andalso col = 0 then
      "<unknown>"
    else if file = "" then
      Int.toString line ^ ":" ^ Int.toString col
    else
      file ^ ":" ^ Int.toString line ^ ":" ^ Int.toString col

  datatype arity =
      Fixed of int
    | AtLeast of int

  fun arityAccepts (Fixed n, argc) = argc = n
    | arityAccepts (AtLeast n, argc) = argc >= n

  fun arityParamCount (Fixed n) = n
    | arityParamCount (AtLeast n) = n + 1

  fun arityToString (Fixed n) = Int.toString n
    | arityToString (AtLeast n) = Int.toString n ^ "+"

  datatype graph_node =
      GAtom of const_datum
    | GPair of int * int
    | GVec of int vector

  and const_datum =
      CNull
    | CBool of bool
    | CVoid
    | CEof
    | CChar of int
    | CSym of string
    | CStr of string
    | CBytes of Word8Vector.vector
    | CInt of IntInf.int
    | CRat of IntInf.int * IntInf.int
    | CFlo of real
    | CComp of const_datum * const_datum
    | CPair of const_datum * const_datum
    | CVec of const_datum vector
    | CGraph of {root : int, nodes : graph_node vector}

  type lib_ref = {libPath : string list, name : string}

  fun libRefEq ({libPath = p1, name = n1} : lib_ref, {libPath = p2, name = n2} : lib_ref) : bool =
    n1 = n2 andalso p1 = p2

  fun listCompare _ ([], []) = EQUAL
    | listCompare _ ([], _) = LESS
    | listCompare _ (_, []) = GREATER
    | listCompare cmp (x :: xs, y :: ys) =
        case cmp (x, y) of
          EQUAL => listCompare cmp (xs, ys)
        | ord => ord

  fun libRefCompare ({libPath = p1, name = n1} : lib_ref, {libPath = p2, name = n2} : lib_ref) : order =
    case listCompare String.compare (p1, p2) of
      EQUAL => String.compare (n1, n2)
    | ord => ord

  fun libRefToString ({libPath, name} : lib_ref) : string =
    "((" ^ String.concatWith " " libPath ^ ") " ^ name ^ ")"

  datatype core_exp =
      Lit of const_datum
    | Var of int
    | Global of lib_ref * int
    | SetVar of int * core_exp
    | SetGlobal of lib_ref * int * core_exp
    | Lam of {
        id : int,
        name : string option,
        clauses : (arity * int list * core_exp) list,
        span : span
      }
    | App of core_exp * core_exp list * span
    | If of core_exp * core_exp * core_exp
    | Begin of core_exp list
    | Let of (int * core_exp) list * core_exp
    | LetrecStar of (int * core_exp) list * core_exp
    | PrimOp of string * core_exp list * span
    | CallCC of core_exp * span
    | Values of core_exp list
    | CallWithValues of core_exp * core_exp * span
    | DynamicWind of core_exp * core_exp * core_exp * span
    | WithExnHandler of core_exp * core_exp * span
    | Raise of core_exp * span
    | RaiseContinuable of core_exp * span

  type program = {
    globals : (lib_ref * int * string) list,
    init : core_exp
  }

  datatype prim_arity =
      PrimExact of int
    | PrimRange of int * int
    | PrimAtLeast of int

  val primTable : (string * prim_arity * bool * bool) list = [
    (* Internal compiler & runtime ops: (name, arity, pure, total) *)
    ("$box",              PrimExact 1,   false, false),
    ("$box-ref",          PrimExact 1,   false, false),
    ("$box-set!",         PrimExact 2,   false, false),
    ("$uninit",           PrimExact 0,   true,  true),
    ("$check-init",       PrimExact 2,   false, false),
    ("$error",            PrimAtLeast 1, false, false),
    ("$apply",            PrimAtLeast 2, false, false),
    ("$case-lambda-error",PrimRange (0, 1), false, false),

    (* Type predicates *)
    ("null?",             PrimExact 1,   true,  true),
    ("pair?",             PrimExact 1,   true,  true),
    ("boolean?",          PrimExact 1,   true,  true),
    ("char?",             PrimExact 1,   true,  true),
    ("symbol?",           PrimExact 1,   true,  true),
    ("string?",           PrimExact 1,   true,  true),
    ("vector?",           PrimExact 1,   true,  true),
    ("bytevector?",       PrimExact 1,   true,  true),
    ("procedure?",        PrimExact 1,   true,  true),
    ("number?",           PrimExact 1,   true,  true),
    ("complex?",          PrimExact 1,   true,  true),
    ("real?",             PrimExact 1,   true,  true),
    ("rational?",         PrimExact 1,   true,  true),
    ("integer?",          PrimExact 1,   true,  true),
    ("exact?",            PrimExact 1,   true,  false),
    ("inexact?",          PrimExact 1,   true,  false),
    ("fixnum?",           PrimExact 1,   true,  true),
    ("eof-object?",       PrimExact 1,   true,  true),
    ("void?",             PrimExact 1,   true,  true),

    (* Equivalence & booleans *)
    ("eq?",               PrimExact 2,   true,  true),
    ("eqv?",              PrimExact 2,   true,  true),
    ("equal?",            PrimExact 2,   true,  true),
    ("not",               PrimExact 1,   true,  true),
    ("boolean=?",         PrimAtLeast 2, true,  false),
    ("symbol=?",          PrimAtLeast 2, true,  false),

    (* Pairs & lists *)
    ("cons",              PrimExact 2,   true,  true),
    ("car",               PrimExact 1,   true,  false),
    ("cdr",               PrimExact 1,   true,  false),
    ("set-car!",          PrimExact 2,   false, false),
    ("set-cdr!",          PrimExact 2,   false, false),
    ("list",              PrimAtLeast 0, true,  true),
    ("length",            PrimExact 1,   true,  false),
    ("append",            PrimAtLeast 0, true,  false),
    ("reverse",           PrimExact 1,   true,  false),
    ("list?",             PrimExact 1,   true,  true),

    (* Numeric tower *)
    ("+",                 PrimAtLeast 0, true,  false),
    ("-",                 PrimAtLeast 1, true,  false),
    ("*",                 PrimAtLeast 0, true,  false),
    ("/",                 PrimAtLeast 1, true,  false),
    ("=",                 PrimAtLeast 2, true,  false),
    ("<",                 PrimAtLeast 2, true,  false),
    (">",                 PrimAtLeast 2, true,  false),
    ("<=",                PrimAtLeast 2, true,  false),
    (">=",                PrimAtLeast 2, true,  false),
    ("quotient",          PrimExact 2,   true,  false),
    ("remainder",         PrimExact 2,   true,  false),
    ("modulo",            PrimExact 2,   true,  false),
    ("abs",               PrimExact 1,   true,  false),
    ("zero?",             PrimExact 1,   true,  false),
    ("positive?",         PrimExact 1,   true,  false),
    ("negative?",         PrimExact 1,   true,  false),
    ("even?",             PrimExact 1,   true,  false),
    ("odd?",              PrimExact 1,   true,  false),
    ("min",               PrimAtLeast 1, true,  false),
    ("max",               PrimAtLeast 1, true,  false),
    ("gcd",               PrimAtLeast 0, true,  false),
    ("lcm",               PrimAtLeast 0, true,  false),
    ("fx+",               PrimExact 2,   true,  false),
    ("fx-",               PrimExact 2,   true,  false),
    ("fx*",               PrimExact 2,   true,  false),
    ("fx=?",              PrimAtLeast 2, true,  false),
    ("fx<?",              PrimAtLeast 2, true,  false),
    ("fx>?",              PrimAtLeast 2, true,  false),
    ("fx<=?",             PrimAtLeast 2, true,  false),
    ("fx>=?",             PrimAtLeast 2, true,  false),
    ("exact",             PrimExact 1,   true,  false),
    ("inexact",           PrimExact 1,   true,  false),
    ("exact->inexact",    PrimExact 1,   true,  false),
    ("inexact->exact",    PrimExact 1,   true,  false),
    ("numerator",         PrimExact 1,   true,  false),
    ("denominator",       PrimExact 1,   true,  false),
    ("real-part",         PrimExact 1,   true,  false),
    ("imag-part",         PrimExact 1,   true,  false),
    ("make-rectangular",  PrimExact 2,   true,  false),
    ("make-polar",        PrimExact 2,   true,  false),
    ("magnitude",         PrimExact 1,   true,  false),
    ("angle",             PrimExact 1,   true,  false),
    ("number->string",    PrimRange (1, 2), true, false),
    ("string->number",    PrimRange (1, 2), true, false),
    ("sqrt",              PrimExact 1,   true,  false),
    ("expt",              PrimExact 2,   true,  false),
    ("square",            PrimExact 1,   true,  false),

    (* Characters *)
    ("char->integer",     PrimExact 1,   true,  false),
    ("integer->char",     PrimExact 1,   true,  false),
    ("char=?",            PrimAtLeast 2, true,  false),
    ("char<?",            PrimAtLeast 2, true,  false),
    ("char>?",            PrimAtLeast 2, true,  false),
    ("char<=?",           PrimAtLeast 2, true,  false),
    ("char>=?",           PrimAtLeast 2, true,  false),

    (* Strings & symbols *)
    ("make-string",       PrimRange (1, 2), false, false),
    ("string-length",     PrimExact 1,   true,  false),
    ("string-ref",        PrimExact 2,   true,  false),
    ("string-set!",       PrimExact 3,   false, false),
    ("string=?",          PrimAtLeast 2, true,  false),
    ("string-append",     PrimAtLeast 0, true,  false),
    ("substring",         PrimExact 3,   true,  false),
    ("symbol->string",    PrimExact 1,   true,  false),
    ("string->symbol",    PrimExact 1,   true,  false),

    (* Vectors *)
    ("make-vector",       PrimRange (1, 2), false, false),
    ("vector",            PrimAtLeast 0, true,  true),
    ("vector-length",     PrimExact 1,   true,  false),
    ("vector-ref",        PrimExact 2,   true,  false),
    ("vector-set!",       PrimExact 3,   false, false),

    (* Bytevectors *)
    ("make-bytevector",   PrimRange (1, 2), false, false),
    ("bytevector-length", PrimExact 1,   true,  false),
    ("bytevector-u8-ref", PrimExact 2,   true,  false),
    ("bytevector-u8-set!",PrimExact 3,   false, false),

    (* Ports & I/O *)
    ("port?",                     PrimExact 1,   true,  true),
    ("input-port?",               PrimExact 1,   true,  true),
    ("output-port?",              PrimExact 1,   true,  true),
    ("binary-port?",              PrimExact 1,   true,  true),
    ("textual-port?",             PrimExact 1,   true,  true),
    ("input-port-open?",          PrimExact 1,   false, false),
    ("output-port-open?",         PrimExact 1,   false, false),
    ("current-input-port",        PrimExact 0,   false, false),
    ("current-output-port",       PrimExact 0,   false, false),
    ("current-error-port",        PrimExact 0,   false, false),
    ("open-input-file",           PrimExact 1,   false, false),
    ("open-output-file",          PrimExact 1,   false, false),
    ("open-binary-input-file",    PrimExact 1,   false, false),
    ("open-binary-output-file",   PrimExact 1,   false, false),
    ("close-input-port",          PrimExact 1,   false, false),
    ("close-output-port",         PrimExact 1,   false, false),
    ("close-port",                PrimExact 1,   false, false),
    ("read",                      PrimRange (0, 1), false, false),
    ("read-char",                 PrimRange (0, 1), false, false),
    ("peek-char",                 PrimRange (0, 1), false, false),
    ("char-ready?",               PrimRange (0, 1), false, false),
    ("read-u8",                   PrimRange (0, 1), false, false),
    ("peek-u8",                   PrimRange (0, 1), false, false),
    ("u8-ready?",                 PrimRange (0, 1), false, false),
    ("write-u8",                  PrimRange (1, 2), false, false),
    ("write",                     PrimRange (1, 2), false, false),
    ("write-shared",              PrimRange (1, 2), false, false),
    ("write-simple",              PrimRange (1, 2), false, false),
    ("display",                   PrimRange (1, 2), false, false),
    ("write-char",                PrimRange (1, 2), false, false),
    ("newline",                   PrimRange (0, 1), false, false),
    ("flush-output-port",         PrimRange (0, 1), false, false),
    ("%set-current-input-port!",  PrimExact 1,   false, false),
    ("%set-current-output-port!", PrimExact 1,   false, false),
    ("%transcript-on",            PrimExact 1,   false, false),
    ("%transcript-off",           PrimExact 0,   false, false),
    ("open-input-string",         PrimExact 1,   false, false),
    ("open-output-string",        PrimExact 0,   false, false),
    ("get-output-string",         PrimExact 1,   false, false),
    ("eof-object",                PrimExact 0,   true,  true),

    (* System, OS, Process & Time *)
    ("current-jiffy",             PrimExact 0,   false, false),
    ("jiffies-per-second",        PrimExact 0,   true,  true),
    ("current-second",            PrimExact 0,   false, false),
    ("command-line",              PrimExact 0,   false, false),
    ("file-exists?",              PrimExact 1,   false, false),
    ("delete-file",               PrimExact 1,   false, false),
    ("exit",                      PrimRange (0, 1), false, false),
    ("emergency-exit",            PrimRange (0, 1), false, false),
    ("get-environment-variable",  PrimExact 1,   false, false),
    ("get-environment-variables", PrimExact 0,   false, false),

    (* Control / misc *)
    ("apply",             PrimAtLeast 2, false, false),
    ("error",             PrimAtLeast 1, false, false),
    ("void",              PrimExact 0,   true,  true)
  ]

  val primMap : (prim_arity * bool * bool) StringMap.map =
    List.foldl (fn ((k, a, p, t), m) => StringMap.insert (m, k, (a, p, t)))
               StringMap.empty primTable

  fun primOpArity (name : string) : prim_arity option =
    case StringMap.find (primMap, name) of
      SOME (a, _, _) => SOME a
    | NONE => NONE

  fun primOpAccepts (name : string, argc : int) : bool =
    case primOpArity name of
      NONE => false
    | SOME (PrimExact n) => argc = n
    | SOME (PrimRange (lo, hi)) => argc >= lo andalso argc <= hi
    | SOME (PrimAtLeast n) => argc >= n

  fun isPurePrimOp (name : string) : bool =
    case StringMap.find (primMap, name) of
      SOME (_, p, _) => p
    | NONE => false

  fun isTotalPrimOp (name : string) : bool =
    case StringMap.find (primMap, name) of
      SOME (_, _, t) => t
    | NONE => false

  fun removeAll (s : IntSet.set, xs : int list) : IntSet.set =
    List.foldl (fn (x, acc) => IntSet.remove (acc, x)) s xs

  fun unionList (ss : IntSet.set list) : IntSet.set =
    List.foldl IntSet.union IntSet.empty ss

  fun freeVars (e : core_exp) : IntSet.set =
    case e of
      Lit _ => IntSet.empty
    | Var v => IntSet.singleton v
    | Global _ => IntSet.empty
    | SetVar (v, rhs) => IntSet.add (freeVars rhs, v)
    | SetGlobal (_, _, rhs) => freeVars rhs
    | Lam {clauses, ...} =>
        unionList (List.map (fn (_, ps, b) => removeAll (freeVars b, ps)) clauses)
    | App (f, args, _) =>
        IntSet.union (freeVars f, unionList (List.map freeVars args))
    | If (c, t, f) =>
        IntSet.union (freeVars c, IntSet.union (freeVars t, freeVars f))
    | Begin es => unionList (List.map freeVars es)
    | Let (bs, body) =>
        let
          val rhsFvs = unionList (List.map (fn (_, rhs) => freeVars rhs) bs)
          val bound = List.map #1 bs
        in
          IntSet.union (rhsFvs, removeAll (freeVars body, bound))
        end
    | LetrecStar (bs, body) =>
        let
          val bound = List.map #1 bs
          val allFvs = unionList (freeVars body :: List.map (fn (_, rhs) => freeVars rhs) bs)
        in
          removeAll (allFvs, bound)
        end
    | PrimOp (_, args, _) => unionList (List.map freeVars args)
    | CallCC (f, _) => freeVars f
    | Values es => unionList (List.map freeVars es)
    | CallWithValues (p, c, _) => IntSet.union (freeVars p, freeVars c)
    | DynamicWind (b, t, a, _) =>
        IntSet.union (freeVars b, IntSet.union (freeVars t, freeVars a))
    | WithExnHandler (h, t, _) => IntSet.union (freeVars h, freeVars t)
    | Raise (ex, _) => freeVars ex
    | RaiseContinuable (ex, _) => freeVars ex

  fun assignedVars (e : core_exp) : IntSet.set =
    case e of
      Lit _ => IntSet.empty
    | Var _ => IntSet.empty
    | Global _ => IntSet.empty
    | SetVar (v, rhs) => IntSet.add (assignedVars rhs, v)
    | SetGlobal (_, _, rhs) => assignedVars rhs
    | Lam {clauses, ...} =>
        unionList (List.map (fn (_, _, b) => assignedVars b) clauses)
    | App (f, args, _) =>
        IntSet.union (assignedVars f, unionList (List.map assignedVars args))
    | If (c, t, f) =>
        IntSet.union (assignedVars c, IntSet.union (assignedVars t, assignedVars f))
    | Begin es => unionList (List.map assignedVars es)
    | Let (bs, body) =>
        IntSet.union (unionList (List.map (fn (_, rhs) => assignedVars rhs) bs),
                      assignedVars body)
    | LetrecStar (bs, body) =>
        IntSet.union (unionList (List.map (fn (_, rhs) => assignedVars rhs) bs),
                      assignedVars body)
    | PrimOp (_, args, _) => unionList (List.map assignedVars args)
    | CallCC (f, _) => assignedVars f
    | Values es => unionList (List.map assignedVars es)
    | CallWithValues (p, c, _) => IntSet.union (assignedVars p, assignedVars c)
    | DynamicWind (b, t, a, _) =>
        IntSet.union (assignedVars b, IntSet.union (assignedVars t, assignedVars a))
    | WithExnHandler (h, t, _) => IntSet.union (assignedVars h, assignedVars t)
    | Raise (ex, _) => assignedVars ex
    | RaiseContinuable (ex, _) => assignedVars ex

  fun maxList (xs : int list) : int =
    List.foldl Int.max 0 xs

  fun maxStampExp (e : core_exp) : int =
    case e of
      Lit _ => 0
    | Var v => Int.max (0, v)
    | Global _ => 0
    | SetVar (v, rhs) => Int.max (v, maxStampExp rhs)
    | SetGlobal (_, _, rhs) => maxStampExp rhs
    | Lam {clauses, ...} =>
        maxList (List.map (fn (_, ps, b) => Int.max (maxList ps, maxStampExp b)) clauses)
    | App (f, args, _) => Int.max (maxStampExp f, maxList (List.map maxStampExp args))
    | If (c, t, f) => Int.max (maxStampExp c, Int.max (maxStampExp t, maxStampExp f))
    | Begin es => maxList (List.map maxStampExp es)
    | Let (bs, body) =>
        Int.max (maxList (List.map (fn (v, rhs) => Int.max (v, maxStampExp rhs)) bs),
                 maxStampExp body)
    | LetrecStar (bs, body) =>
        Int.max (maxList (List.map (fn (v, rhs) => Int.max (v, maxStampExp rhs)) bs),
                 maxStampExp body)
    | PrimOp (_, args, _) => maxList (List.map maxStampExp args)
    | CallCC (f, _) => maxStampExp f
    | Values es => maxList (List.map maxStampExp es)
    | CallWithValues (p, c, _) => Int.max (maxStampExp p, maxStampExp c)
    | DynamicWind (b, t, a, _) =>
        Int.max (maxStampExp b, Int.max (maxStampExp t, maxStampExp a))
    | WithExnHandler (h, t, _) => Int.max (maxStampExp h, maxStampExp t)
    | Raise (ex, _) => maxStampExp ex
    | RaiseContinuable (ex, _) => maxStampExp ex

  fun maxStampProg ({init, ...} : program) : int = maxStampExp init

  fun maxLamIdExp (e : core_exp) : int =
    case e of
      Lit _ => 0
    | Var _ => 0
    | Global _ => 0
    | SetVar (_, rhs) => maxLamIdExp rhs
    | SetGlobal (_, _, rhs) => maxLamIdExp rhs
    | Lam {id, clauses, ...} =>
        Int.max (Int.max (0, id),
                 maxList (List.map (fn (_, _, b) => maxLamIdExp b) clauses))
    | App (f, args, _) => Int.max (maxLamIdExp f, maxList (List.map maxLamIdExp args))
    | If (c, t, f) => Int.max (maxLamIdExp c, Int.max (maxLamIdExp t, maxLamIdExp f))
    | Begin es => maxList (List.map maxLamIdExp es)
    | Let (bs, body) =>
        Int.max (maxList (List.map (fn (_, rhs) => maxLamIdExp rhs) bs),
                 maxLamIdExp body)
    | LetrecStar (bs, body) =>
        Int.max (maxList (List.map (fn (_, rhs) => maxLamIdExp rhs) bs),
                 maxLamIdExp body)
    | PrimOp (_, args, _) => maxList (List.map maxLamIdExp args)
    | CallCC (f, _) => maxLamIdExp f
    | Values es => maxList (List.map maxLamIdExp es)
    | CallWithValues (p, c, _) => Int.max (maxLamIdExp p, maxLamIdExp c)
    | DynamicWind (b, t, a, _) =>
        Int.max (maxLamIdExp b, Int.max (maxLamIdExp t, maxLamIdExp a))
    | WithExnHandler (h, t, _) => Int.max (maxLamIdExp h, maxLamIdExp t)
    | Raise (ex, _) => maxLamIdExp ex
    | RaiseContinuable (ex, _) => maxLamIdExp ex

  fun maxLamIdProg ({init, ...} : program) : int = maxLamIdExp init

  fun mapChildren (f : core_exp -> core_exp) (e : core_exp) : core_exp =
    case e of
      Lit _ => e
    | Var _ => e
    | Global _ => e
    | SetVar (v, rhs) => SetVar (v, f rhs)
    | SetGlobal (lib, slot, rhs) => SetGlobal (lib, slot, f rhs)
    | Lam {id, name, clauses, span} =>
        Lam {
          id = id,
          name = name,
          clauses = List.map (fn (a, ps, b) => (a, ps, f b)) clauses,
          span = span
        }
    | App (fnExp, args, sp) => App (f fnExp, List.map f args, sp)
    | If (c, t, el) => If (f c, f t, f el)
    | Begin es => Begin (List.map f es)
    | Let (bs, body) => Let (List.map (fn (v, rhs) => (v, f rhs)) bs, f body)
    | LetrecStar (bs, body) => LetrecStar (List.map (fn (v, rhs) => (v, f rhs)) bs, f body)
    | PrimOp (nm, args, sp) => PrimOp (nm, List.map f args, sp)
    | CallCC (fnExp, sp) => CallCC (f fnExp, sp)
    | Values es => Values (List.map f es)
    | CallWithValues (p, c, sp) => CallWithValues (f p, f c, sp)
    | DynamicWind (b, t, a, sp) => DynamicWind (f b, f t, f a, sp)
    | WithExnHandler (h, t, sp) => WithExnHandler (f h, f t, sp)
    | Raise (ex, sp) => Raise (f ex, sp)
    | RaiseContinuable (ex, sp) => RaiseContinuable (f ex, sp)
end
