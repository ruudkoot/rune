(* Core intermediate representation for rscheme
   (docs/plans/language/scheme.md, D3 and M6).

   Defines source spans, procedure arities, constant datum graphs, library
   global references, the core expression AST, top-level programs, primitive
   arity specifications, and pure AST traversal utilities.

   Area: Compiler and languages *)
signature SCM_CORE =
sig
  (* ---- Source spans and arities ---- *)

  (* Lightweight source location attached to core forms. *)
  type span = {file : string, line : int, col : int}

  (* Empty synthetic source span. *)
  val noSpan : span

  (* `formatSpan sp` formats `sp` as `"file:line:col"` or `"<unknown>"`. *)
  val formatSpan : span -> string

  (* Procedure formal arity: exact argument count or minimum plus rest list. *)
  datatype arity =
      Fixed of int    (* fixed count `n >= 0` *)
    | AtLeast of int  (* `n >= 0` required parameters plus one rest list parameter *)

  (* `arityAccepts (ar, n)` returns `true` iff `ar` accepts `n` arguments. *)
  val arityAccepts : arity * int -> bool

  (* `arityParamCount ar` returns the formal parameter list length required by `ar`. *)
  val arityParamCount : arity -> int

  (* `arityToString ar` formats `ar` in human-readable form. *)
  val arityToString : arity -> string

  (* ---- Constant datums and global references ---- *)

  (* Node inside an explicit cyclic/shared constant datum graph. *)
  datatype graph_node =
      GAtom of const_datum  (* non-graph leaf datum *)
    | GPair of int * int    (* pair referencing `(carNodeIdx, cdrNodeIdx)` *)
    | GVec of int vector    (* vector referencing element node indices *)

  (* Immutable constant datum in `Lit`. *)
  and const_datum =
      CNull                                           (* empty list `()` *)
    | CBool of bool                                   (* `#t` or `#f` *)
    | CVoid                                           (* unspecified value *)
    | CEof                                            (* end-of-file object *)
    | CChar of int                                    (* Unicode scalar value *)
    | CSym of string                                  (* symbol spelling *)
    | CStr of string                                  (* UTF-8 string literal *)
    | CBytes of Word8Vector.vector                    (* immutable bytevector literal *)
    | CInt of IntInf.int                              (* exact integer *)
    | CRat of IntInf.int * IntInf.int                 (* exact rational `num / den` *)
    | CFlo of real                                    (* IEEE-754 binary64 flonum *)
    | CComp of const_datum * const_datum              (* complex `re + im*i` *)
    | CPair of const_datum * const_datum              (* immutable pair *)
    | CVec of const_datum vector                      (* immutable vector *)
    | CGraph of {root : int, nodes : graph_node vector} (* cyclic/shared datum graph *)

  (* Qualified library identifier and binding name. *)
  type lib_ref = {libPath : string list, name : string}

  (* `libRefEq (a, b)` returns `true` iff `a` and `b` denote the same global reference. *)
  val libRefEq : lib_ref * lib_ref -> bool

  (* `libRefCompare (a, b)` orders two library references lexicographically. *)
  val libRefCompare : lib_ref * lib_ref -> order

  (* `libRefToString r` formats `r` as `"((p1 ...) name)"`. *)
  val libRefToString : lib_ref -> string

  (* ---- Core expressions and programs ---- *)

  (* Scheme core expression AST. *)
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

  (* Top-level core program: declared global slots and initialization expression. *)
  type program = {
    globals : (lib_ref * int * string) list,
    init : core_exp
  }

  (* ---- Primitive metadata and AST utilities ---- *)

  (* Admissible argument count for a `PrimOp`. *)
  datatype prim_arity =
      PrimExact of int
    | PrimRange of int * int
    | PrimAtLeast of int

  (* `primOpArity name` returns `SOME spec` for a known primitive `name`, else `NONE`. *)
  val primOpArity : string -> prim_arity option

  (* `primOpAccepts (name, argc)` returns `true` iff `name` is a known primitive accepting `argc` arguments. *)
  val primOpAccepts : string * int -> bool

  (* `isPurePrimOp name` returns `true` iff `name` neither mutates state nor raises on valid total inputs nor captures continuations. *)
  val isPurePrimOp : string -> bool

  (* `isTotalPrimOp name` returns `true` iff `name` is pure and never raises runtime exceptions. *)
  val isTotalPrimOp : string -> bool

  (* `freeVars e` returns the set of free lexical variable stamps in `e`. *)
  val freeVars : core_exp -> IntSet.set

  (* `assignedVars e` returns the set of lexical variable stamps assigned by `SetVar` anywhere in `e`. *)
  val assignedVars : core_exp -> IntSet.set

  (* `maxStampExp e` returns the maximum variable stamp appearing in `e`, or `0` if none. *)
  val maxStampExp : core_exp -> int

  (* `maxStampProg p` returns the maximum variable stamp appearing in `p`, or `0` if none. *)
  val maxStampProg : program -> int

  (* `maxLamIdExp e` returns the maximum `Lam` identifier appearing in `e`, or `0` if none. *)
  val maxLamIdExp : core_exp -> int

  (* `maxLamIdProg p` returns the maximum `Lam` identifier appearing in `p`, or `0` if none. *)
  val maxLamIdProg : program -> int

  (* `mapChildren f e` applies `f` to every immediate child expression of `e`. *)
  val mapChildren : (core_exp -> core_exp) -> core_exp -> core_exp
end
