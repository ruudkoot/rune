(* Direct-style core intermediate representation for rlisp
   (docs/plans/language/lisp.md, D3, D4, and M6).

   Defines source spans, symbol/function references, immutable constant datums
   (including cyclic `#=`/`##` graphs), ANSI lambda-list specifications, the
   direct-style `cl_exp` AST (with zero CPS nodes), top-level programs,
   primitive arity specifications, and AST traversal utilities.

   Area: Compiler and languages *)
signature CL_CORE =
sig
  (* ---- Source spans and symbol/function names ---- *)

  (* Lightweight source location attached to core forms. *)
  type span = {file : string, line : int, col : int}

  (* Empty synthetic source span. *)
  val noSpan : span

  (* `formatSpan sp` formats `sp` as `"file:line:col"` or `"<unknown>"`. *)
  val formatSpan : span -> string

  (* Package-qualified or uninterned symbol reference. *)
  type sym_ref = {pkg : string option, name : string}

  (* `symRefEq (a, b)` returns `true` iff `a` and `b` have equal package and name. *)
  val symRefEq : sym_ref * sym_ref -> bool

  (* `symRefCompare (a, b)` orders two symbol references lexicographically. *)
  val symRefCompare : sym_ref * sym_ref -> order

  (* `symRefToString r` formats `r` in human-readable form. *)
  val symRefToString : sym_ref -> string

  (* Common Lisp function name: either a symbol or `(SETF symbol)`. *)
  datatype fun_name =
      FunSym of sym_ref   (* named function symbol *)
    | FunSetf of sym_ref  (* `(setf sym)` writer function name *)

  (* `funNameEq (a, b)` returns `true` iff `a` and `b` denote the same function name. *)
  val funNameEq : fun_name * fun_name -> bool

  (* `funNameToString f` formats `f` as `"pkg:name"` or `"(SETF pkg:name)"`. *)
  val funNameToString : fun_name -> string

  (* `TAGBODY` segment label: either a symbol or an integer tag. *)
  datatype tag_label =
      TagSym of sym_ref     (* symbol tag *)
    | TagInt of IntInf.int  (* integer tag *)

  (* ---- Constant datums ---- *)

  (* Node inside an explicit cyclic/shared constant datum graph. *)
  datatype graph_node =
      GAtom of const_datum  (* non-graph leaf datum *)
    | GCons of int * int    (* cons cell referencing `(carNodeIdx, cdrNodeIdx)` *)
    | GVec of int vector    (* vector referencing element node indices *)

  (* Immutable constant datum in `Lit`. *)
  and const_datum =
      CNil                                              (* `CL:NIL` / empty list `()` *)
    | CT                                                (* `CL:T` *)
    | CChar of int                                      (* Unicode scalar value *)
    | CStr of string                                    (* UTF-8 string literal *)
    | CSym of sym_ref                                   (* symbol literal *)
    | CFix of IntInf.int                                (* exact fixnum or bignum *)
    | CRat of IntInf.int * IntInf.int                   (* exact rational `num / den` *)
    | CSFloat of real                                   (* IEEE-754 binary32 single-float *)
    | CDFloat of real                                   (* IEEE-754 binary64 double-float *)
    | CComp of const_datum * const_datum                (* complex `re + im*i` *)
    | CCons of const_datum * const_datum                (* immutable cons cell *)
    | CVec of const_datum vector                        (* immutable simple vector *)
    | CBitVec of bool vector                            (* immutable simple bit-vector *)
    | CPath of string                                   (* literal pathname namestring from #P"..." *)
    | CGraph of {root : int, nodes : graph_node vector} (* cyclic/shared datum graph *)

  (* ---- Lambda lists and direct-style core expressions ---- *)

  (* Direct-style Common Lisp core expression AST (no CPS nodes). *)
  datatype cl_exp =
      Lit of const_datum
    | LexRef of int
    | LexSet of int * cl_exp
    | SpecRef of sym_ref
    | SpecSet of sym_ref * cl_exp
    | SpecBind of (sym_ref * cl_exp) list * cl_exp
    | Progv of cl_exp * cl_exp * cl_exp
    | FunRef of fun_name
    | Lam of {
        id : int,
        name : fun_name option,
        spec : {
          req : int list,
          opt : {var : int, init : cl_exp, suppliedP : int option} list,
          rest : int option,
          key : {key : sym_ref, var : int, init : cl_exp, suppliedP : int option} list,
          allowOtherKeys : bool,
          aux : {var : int, init : cl_exp} list
        },
        body : cl_exp,
        span : span
      }
    | App of cl_exp * cl_exp list * span
    | MVCall of cl_exp * cl_exp list * span
    | MVProg1 of cl_exp * cl_exp list
    | Values of cl_exp list
    | If of cl_exp * cl_exp * cl_exp
    | Progn of cl_exp list
    | Let of (int * cl_exp) list * cl_exp
    | Labels of (int * {
        id : int,
        name : fun_name option,
        spec : {
          req : int list,
          opt : {var : int, init : cl_exp, suppliedP : int option} list,
          rest : int option,
          key : {key : sym_ref, var : int, init : cl_exp, suppliedP : int option} list,
          allowOtherKeys : bool,
          aux : {var : int, init : cl_exp} list
        },
        body : cl_exp,
        span : span
      }) list * cl_exp
    | Block of {
        id : int,
        name : sym_ref,
        escapes : bool,
        body : cl_exp,
        span : span
      }
    | ReturnFrom of {
        id : int,
        value : cl_exp,
        span : span
      }
    | Tagbody of {
        id : int,
        escapes : bool,
        entry : cl_exp,
        segments : (int * tag_label * cl_exp) list,
        span : span
      }
    | Go of {
        tagbodyId : int,
        segId : int,
        span : span
      }
    | Catch of cl_exp * cl_exp * span
    | Throw of cl_exp * cl_exp * span
    | UnwindProtect of cl_exp * cl_exp * span
    | LoadTimeValue of {
        id : int,
        form : cl_exp,
        readOnly : bool,
        span : span
      }
    | PrimOp of string * cl_exp list * span

  (* Optional `&optional` parameter with default expression and optional `supplied-p` stamp. *)
  type opt_param = {
    var : int,
    init : cl_exp,
    suppliedP : int option
  }

  (* Keyword `&key` parameter with keyword symbol, variable stamp, default, and `supplied-p`. *)
  type key_param = {
    key : sym_ref,
    var : int,
    init : cl_exp,
    suppliedP : int option
  }

  (* Auxiliary `&aux` local binding with variable stamp and initializer. *)
  type aux_param = {
    var : int,
    init : cl_exp
  }

  (* Full ANSI Common Lisp ordinary lambda-list specification. *)
  type lambda_spec = {
    req : int list,
    opt : opt_param list,
    rest : int option,
    key : key_param list,
    allowOtherKeys : bool,
    aux : aux_param list
  }

  (* Lambda abstraction descriptor shared by `Lam` and `Labels`. *)
  type cl_lam = {
    id : int,
    name : fun_name option,
    spec : lambda_spec,
    body : cl_exp,
    span : span
  }

  (* Top-level core program unit: default package, proclaimed symbols, and init form. *)
  type program = {
    package : string option,
    decls : sym_ref list,
    init : cl_exp
  }

  (* ---- Lambda-spec helpers and primitive registry ---- *)

  (* `simpleLambdaSpec req` constructs a fixed-arity `lambda_spec` with required parameters `req`. *)
  val simpleLambdaSpec : int list -> lambda_spec

  (* `lambdaMinArity spec` returns the minimum number of arguments required by `spec`. *)
  val lambdaMinArity : lambda_spec -> int

  (* `lambdaMaxArity spec` returns `SOME n` if `spec` accepts at most `n` arguments, else `NONE`. *)
  val lambdaMaxArity : lambda_spec -> int option

  (* `lambdaAllStamps spec` returns all parameter and `supplied-p`/`&aux` stamps bound by `spec`. *)
  val lambdaAllStamps : lambda_spec -> int list

  (* Maximum number of values supported in a single `Values` node. *)
  val multipleValuesLimit : int

  (* Admissible argument count for a `PrimOp`. *)
  datatype prim_arity =
      PrimExact of int
    | PrimRange of int * int
    | PrimAtLeast of int

  (* `primOpArity name` returns `SOME spec` for a known primitive `name`, else `NONE`. *)
  val primOpArity : string -> prim_arity option

  (* `primOpAccepts (name, argc)` returns `true` iff `name` is a known primitive accepting `argc` arguments. *)
  val primOpAccepts : string * int -> bool

  (* `isPurePrimOp name` returns `true` iff `name` neither mutates state nor performs non-local control nor I/O. *)
  val isPurePrimOp : string -> bool

  (* `isTotalPrimOp name` returns `true` iff `name` is pure and never signals an error on valid core inputs. *)
  val isTotalPrimOp : string -> bool

  (* ---- Pure AST traversal utilities ---- *)

  (* `freeVars e` returns the set of free lexical variable stamps in `e`. *)
  val freeVars : cl_exp -> IntSet.set

  (* `assignedVars e` returns the set of lexical variable stamps assigned by `LexSet` in `e`. *)
  val assignedVars : cl_exp -> IntSet.set

  (* `maxStampExp e` returns the maximum lexical variable stamp appearing in `e`, or `0` if none. *)
  val maxStampExp : cl_exp -> int

  (* `maxStampProg p` returns the maximum lexical variable stamp appearing in `p`, or `0` if none. *)
  val maxStampProg : program -> int

  (* `maxLamIdExp e` returns the maximum `Lam`/`Labels` identifier appearing in `e`, or `0` if none. *)
  val maxLamIdExp : cl_exp -> int

  (* `maxLamIdProg p` returns the maximum `Lam`/`Labels` identifier appearing in `p`, or `0` if none. *)
  val maxLamIdProg : program -> int

  (* `mapChildren f e` applies `f` to every immediate child expression of `e`. *)
  val mapChildren : (cl_exp -> cl_exp) -> cl_exp -> cl_exp

  (* `collectLoadTimeValues e` collects all `(id, form, readOnly)` entries in `e` in pre-order. *)
  val collectLoadTimeValues : cl_exp -> (int * cl_exp * bool) list
end
