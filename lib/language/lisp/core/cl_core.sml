(* Implements: CL_CORE *)
structure ClCore :> CL_CORE =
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

  type sym_ref = {pkg : string option, name : string}

  fun symRefEq ({pkg = p1, name = n1} : sym_ref, {pkg = p2, name = n2} : sym_ref) : bool =
    n1 = n2 andalso p1 = p2

  fun optionCompare _ (NONE, NONE) = EQUAL
    | optionCompare _ (NONE, SOME _) = LESS
    | optionCompare _ (SOME _, NONE) = GREATER
    | optionCompare cmp (SOME a, SOME b) = cmp (a, b)

  fun symRefCompare ({pkg = p1, name = n1} : sym_ref, {pkg = p2, name = n2} : sym_ref) : order =
    case optionCompare String.compare (p1, p2) of
      EQUAL => String.compare (n1, n2)
    | ord => ord

  fun symRefToString ({pkg, name} : sym_ref) : string =
    case pkg of
      NONE => "#:" ^ name
    | SOME "KEYWORD" => ":" ^ name
    | SOME p => p ^ ":" ^ name

  datatype fun_name =
      FunSym of sym_ref
    | FunSetf of sym_ref

  fun funNameEq (FunSym a, FunSym b) = symRefEq (a, b)
    | funNameEq (FunSetf a, FunSetf b) = symRefEq (a, b)
    | funNameEq _ = false

  fun funNameToString (FunSym s) = symRefToString s
    | funNameToString (FunSetf s) = "(SETF " ^ symRefToString s ^ ")"

  datatype tag_label =
      TagSym of sym_ref
    | TagInt of IntInf.int

  datatype graph_node =
      GAtom of const_datum
    | GCons of int * int
    | GVec of int vector

  and const_datum =
      CNil
    | CT
    | CChar of int
    | CStr of string
    | CSym of sym_ref
    | CFix of IntInf.int
    | CRat of IntInf.int * IntInf.int
    | CSFloat of real
    | CDFloat of real
    | CComp of const_datum * const_datum
    | CCons of const_datum * const_datum
    | CVec of const_datum vector
    | CBitVec of bool vector
    | CPath of string
    | CGraph of {root : int, nodes : graph_node vector}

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

  type opt_param = {
    var : int,
    init : cl_exp,
    suppliedP : int option
  }

  type key_param = {
    key : sym_ref,
    var : int,
    init : cl_exp,
    suppliedP : int option
  }

  type aux_param = {
    var : int,
    init : cl_exp
  }

  type lambda_spec = {
    req : int list,
    opt : opt_param list,
    rest : int option,
    key : key_param list,
    allowOtherKeys : bool,
    aux : aux_param list
  }

  type cl_lam = {
    id : int,
    name : fun_name option,
    spec : lambda_spec,
    body : cl_exp,
    span : span
  }

  type program = {
    package : string option,
    decls : sym_ref list,
    init : cl_exp
  }

  fun simpleLambdaSpec (req : int list) : lambda_spec = {
    req = req,
    opt = [],
    rest = NONE,
    key = [],
    allowOtherKeys = false,
    aux = []
  }

  fun lambdaMinArity (spec : lambda_spec) : int =
    List.length (#req spec)

  fun lambdaMaxArity (spec : lambda_spec) : int option =
    if Option.isSome (#rest spec) orelse not (List.null (#key spec)) orelse #allowOtherKeys spec then
      NONE
    else
      SOME (List.length (#req spec) + List.length (#opt spec))

  fun lambdaAllStamps (spec : lambda_spec) : int list =
    let
      fun addOpt ({var, suppliedP, ...} : opt_param, acc) =
        case suppliedP of
          SOME sp => sp :: var :: acc
        | NONE => var :: acc
      fun addKey ({var, suppliedP, ...} : key_param, acc) =
        case suppliedP of
          SOME sp => sp :: var :: acc
        | NONE => var :: acc
      fun addAux ({var, ...} : aux_param, acc) = var :: acc
      val acc0 = List.rev (#req spec)
      val acc1 = List.foldl addOpt acc0 (#opt spec)
      val acc2 = case #rest spec of SOME r => r :: acc1 | NONE => acc1
      val acc3 = List.foldl addKey acc2 (#key spec)
      val acc4 = List.foldl addAux acc3 (#aux spec)
    in
      List.rev acc4
    end

  val multipleValuesLimit : int = 256

  datatype prim_arity =
      PrimExact of int
    | PrimRange of int * int
    | PrimAtLeast of int

  val primTable : (string * prim_arity * bool * bool) list = [
    (* Internal compiler, runtime, and condition/restart ops: (name, arity, pure, total) *)
    ("$apply",                  PrimAtLeast 2,   false, false),
    ("$funcall",                PrimAtLeast 1,   false, false),
    ("$error",                  PrimAtLeast 1,   false, false),
    ("$cerror",                 PrimAtLeast 2,   false, false),
    ("$signal",                 PrimAtLeast 1,   false, false),
    ("$warn",                   PrimAtLeast 1,   false, false),
    ("$handler-bind",           PrimExact 2,     false, false),
    ("$restart-bind",           PrimExact 2,     false, false),
    ("$with-condition-restarts",PrimExact 3,     false, false),
    ("$compute-restarts",       PrimRange (0, 1),false, false),
    ("$find-restart",           PrimRange (1, 2),false, false),
    ("$invoke-restart",         PrimAtLeast 1,   false, false),
    ("$invoke-debugger",        PrimExact 1,     false, false),
    ("$values-list",            PrimExact 1,     false, false),
    ("$defun",                  PrimExact 2,     false, false),
    ("$set-fdefinition",        PrimExact 2,     false, false),
    ("$fdefinition",            PrimExact 1,     false, false),
    ("$fboundp",                PrimExact 1,     false, false),
    ("$fmakunbound",            PrimExact 1,     false, false),
    ("$boundp",                 PrimExact 1,     false, false),
    ("$makunbound",             PrimExact 1,     false, false),
    ("$symbol-value",           PrimExact 1,     false, false),
    ("$set-symbol-value",       PrimExact 2,     false, false),
    ("$proclaim-special",       PrimExact 1,     false, false),
    ("$proclaim-inline",        PrimExact 1,     false, false),
    ("$proclaim-notinline",     PrimExact 1,     false, false),
    ("$proclaim-constant",      PrimExact 2,     false, false),
    ("$register-macro",         PrimExact 2,     false, false),
    ("$register-compiler-macro",PrimExact 2,     false, false),
    ("$set-doc",                PrimExact 3,     false, false),
    ("$box",                    PrimExact 1,     false, false),
    ("$box-ref",                PrimExact 1,     false, false),
    ("$box-set",                PrimExact 2,     false, false),
    ("$make-condition",         PrimAtLeast 1,   false, false),
    ("$expand-uninterned-sym",  PrimExact 1,     false, false),
    ("$struct-instance-p",      PrimExact 1,     true,  true),
    ("$raw-svref",              PrimExact 2,     true,  false),
    ("$cl-interp-tagged-array-p", PrimExact 1,   true,  true),

    (* Type predicates *)
    ("null",                    PrimExact 1,     true,  true),
    ("consp",                   PrimExact 1,     true,  true),
    ("atom",                    PrimExact 1,     true,  true),
    ("listp",                   PrimExact 1,     true,  true),
    ("symbolp",                 PrimExact 1,     true,  true),
    ("keywordp",                PrimExact 1,     true,  true),
    ("numberp",                 PrimExact 1,     true,  true),
    ("integerp",                PrimExact 1,     true,  true),
    ("fixnump",                 PrimExact 1,     true,  true),
    ("bignump",                 PrimExact 1,     true,  true),
    ("ratiop",                  PrimExact 1,     true,  true),
    ("rationalp",               PrimExact 1,     true,  true),
    ("realp",                   PrimExact 1,     true,  true),
    ("floatp",                  PrimExact 1,     true,  true),
    ("short-float-p",           PrimExact 1,     true,  true),
    ("single-float-p",          PrimExact 1,     true,  true),
    ("double-float-p",          PrimExact 1,     true,  true),
    ("long-float-p",            PrimExact 1,     true,  true),
    ("complexp",                PrimExact 1,     true,  true),
    ("characterp",              PrimExact 1,     true,  true),
    ("stringp",                 PrimExact 1,     true,  true),
    ("vectorp",                 PrimExact 1,     true,  true),
    ("bit-vector-p",            PrimExact 1,     true,  true),
    ("arrayp",                  PrimExact 1,     true,  true),
    ("functionp",               PrimExact 1,     true,  true),
    ("hash-table-p",            PrimExact 1,     true,  true),
    ("packagep",                PrimExact 1,     true,  true),
    ("streamp",                 PrimExact 1,     true,  true),
    ("pathnamep",               PrimExact 1,     true,  true),
    ("readtablep",              PrimExact 1,     true,  true),
    ("compiled-function-p",     PrimExact 1,     true,  true),

    (* Equivalence & logic *)
    ("eq",                      PrimExact 2,     true,  true),
    ("eql",                     PrimExact 2,     true,  true),
    ("equal",                   PrimExact 2,     true,  true),
    ("equalp",                  PrimExact 2,     true,  true),
    ("not",                     PrimExact 1,     true,  true),
    ("identity",                PrimExact 1,     true,  true),

    (* Conses & lists *)
    ("cons",                    PrimExact 2,     true,  true),
    ("car",                     PrimExact 1,     true,  false),
    ("cdr",                     PrimExact 1,     true,  false),
    ("rplaca",                  PrimExact 2,     false, false),
    ("rplacd",                  PrimExact 2,     false, false),
    ("list",                    PrimAtLeast 0,   true,  true),
    ("list*",                   PrimAtLeast 1,   true,  true),
    ("length",                  PrimExact 1,     true,  false),
    ("append",                  PrimAtLeast 0,   true,  false),
    ("reverse",                 PrimExact 1,     true,  false),
    ("nreverse",                PrimExact 1,     false, false),
    ("nth",                     PrimExact 2,     true,  false),
    ("nthcdr",                  PrimExact 2,     true,  false),
    ("last",                    PrimRange (1, 2),true,  false),
    ("copy-list",               PrimExact 1,     true,  false),
    ("endp",                    PrimExact 1,     true,  false),

    (* Numeric tower *)
    ("+",                       PrimAtLeast 0,   true,  false),
    ("-",                       PrimAtLeast 1,   true,  false),
    ("*",                       PrimAtLeast 0,   true,  false),
    ("/",                       PrimAtLeast 1,   true,  false),
    ("1+",                      PrimExact 1,     true,  false),
    ("1-",                      PrimExact 1,     true,  false),
    ("=",                       PrimAtLeast 1,   true,  false),
    ("/=",                      PrimAtLeast 1,   true,  false),
    ("<",                       PrimAtLeast 1,   true,  false),
    (">",                       PrimAtLeast 1,   true,  false),
    ("<=",                      PrimAtLeast 1,   true,  false),
    (">=",                      PrimAtLeast 1,   true,  false),
    ("zerop",                   PrimExact 1,     true,  false),
    ("plusp",                   PrimExact 1,     true,  false),
    ("minusp",                  PrimExact 1,     true,  false),
    ("evenp",                   PrimExact 1,     true,  false),
    ("oddp",                    PrimExact 1,     true,  false),
    ("abs",                     PrimExact 1,     true,  false),
    ("min",                     PrimAtLeast 1,   true,  false),
    ("max",                     PrimAtLeast 1,   true,  false),
    ("gcd",                     PrimAtLeast 0,   true,  false),
    ("lcm",                     PrimAtLeast 0,   true,  false),
    ("floor",                   PrimRange (1, 2),true,  false),
    ("ceiling",                 PrimRange (1, 2),true,  false),
    ("truncate",                PrimRange (1, 2),true,  false),
    ("round",                   PrimRange (1, 2),true,  false),
    ("mod",                     PrimExact 2,     true,  false),
    ("rem",                     PrimExact 2,     true,  false),
    ("ash",                     PrimExact 2,     true,  false),
    ("logand",                  PrimAtLeast 0,   true,  false),
    ("logior",                  PrimAtLeast 0,   true,  false),
    ("logxor",                  PrimAtLeast 0,   true,  false),
    ("lognot",                  PrimExact 1,     true,  false),
    ("logbitp",                 PrimExact 2,     true,  false),
    ("integer-length",          PrimExact 1,     true,  false),
    ("numerator",               PrimExact 1,     true,  false),
    ("denominator",             PrimExact 1,     true,  false),
    ("realpart",                PrimExact 1,     true,  false),
    ("imagpart",                PrimExact 1,     true,  false),
    ("complex",                 PrimRange (1, 2),true,  false),
    ("float",                   PrimRange (1, 2),true,  false),
    ("rational",                PrimExact 1,     true,  false),
    ("rationalize",             PrimExact 1,     true,  false),
    ("sqrt",                    PrimExact 1,     true,  false),
    ("expt",                    PrimExact 2,     true,  false),
    ("exp",                     PrimExact 1,     true,  false),
    ("log",                     PrimRange (1, 2),true,  false),
    ("sin",                     PrimExact 1,     true,  false),
    ("cos",                     PrimExact 1,     true,  false),
    ("tan",                     PrimExact 1,     true,  false),
    ("asin",                    PrimExact 1,     true,  false),
    ("acos",                    PrimExact 1,     true,  false),
    ("atan",                    PrimRange (1, 2),true,  false),
    ("sinh",                    PrimExact 1,     true,  false),
    ("cosh",                    PrimExact 1,     true,  false),
    ("tanh",                    PrimExact 1,     true,  false),
    ("asinh",                   PrimExact 1,     true,  false),
    ("acosh",                   PrimExact 1,     true,  false),
    ("atanh",                   PrimExact 1,     true,  false),
    ("random",                  PrimRange (1, 2),false, false),
    ("make-random-state",       PrimRange (0, 1),false, false),
    ("random-state-p",          PrimExact 1,     true,  true),
    ("%float-shortest-digits",  PrimExact 1,     true,  false),

    (* Characters & strings *)
    ("char-code",               PrimExact 1,     true,  false),
    ("code-char",               PrimExact 1,     true,  false),
    ("char=",                   PrimAtLeast 1,   true,  false),
    ("char<",                   PrimAtLeast 1,   true,  false),
    ("char>",                   PrimAtLeast 1,   true,  false),
    ("char<=",                  PrimAtLeast 1,   true,  false),
    ("char>=",                  PrimAtLeast 1,   true,  false),
    ("char-upcase",             PrimExact 1,     true,  false),
    ("char-downcase",           PrimExact 1,     true,  false),
    ("char",                    PrimExact 2,     true,  false),
    ("schar",                   PrimExact 2,     true,  false),
    ("set-char",                PrimExact 3,     false, false),
    ("string=",                 PrimAtLeast 2,   true,  false),
    ("string-equal",            PrimAtLeast 2,   true,  false),
    ("make-string",             PrimAtLeast 1,   false, false),
    ("string-upcase",           PrimAtLeast 1,   true,  false),
    ("string-downcase",         PrimAtLeast 1,   true,  false),
    ("concatenate-strings",     PrimAtLeast 0,   true,  false),

    (* Symbols *)
    ("symbol-name",             PrimExact 1,     true,  false),
    ("symbol-package",          PrimExact 1,     true,  false),
    ("intern",                  PrimRange (1, 2),false, false),
    ("make-symbol",             PrimExact 1,     false, false),
    ("gensym",                  PrimRange (0, 1),false, false),
    ("get",                     PrimRange (2, 3),false, false),
    ("put",                     PrimExact 3,     false, false),
    ("remprop",                 PrimExact 2,     false, false),
    ("symbol-plist",            PrimExact 1,     false, false),
    ("set-symbol-plist",        PrimExact 2,     false, false),

    (* Vectors, arrays, and bit-vectors *)
    ("vector",                  PrimAtLeast 0,   true,  true),
    ("svref",                   PrimExact 2,     true,  false),
    ("set-svref",               PrimExact 3,     false, false),
    ("aref",                    PrimAtLeast 1,   true,  false),
    ("set-aref",                PrimAtLeast 2,   false, false),
    ("make-array",              PrimAtLeast 1,   false, false),
    ("array-dimension",         PrimExact 2,     true,  false),
    ("array-dimensions",        PrimExact 1,     true,  false),
    ("array-rank",              PrimExact 1,     true,  false),
    ("array-total-size",        PrimExact 1,     true,  false),
    ("array-element-type",      PrimExact 1,     true,  false),
    ("upgraded-array-element-type", PrimRange (1, 2), true, false),
    ("adjustable-array-p",      PrimExact 1,     true,  false),
    ("array-has-fill-pointer-p",PrimExact 1,     true,  false),
    ("array-displacement",      PrimExact 1,     true,  false),
    ("array-in-bounds-p",       PrimAtLeast 1,   true,  false),
    ("array-row-major-index",   PrimAtLeast 1,   true,  false),
    ("row-major-aref",          PrimExact 2,     true,  false),
    ("set-row-major-aref",      PrimExact 3,     false, false),
    ("simple-vector-p",         PrimExact 1,     true,  true),
    ("simple-bit-vector-p",     PrimExact 1,     true,  true),
    ("simple-string-p",         PrimExact 1,     true,  true),
    ("%bit-op",                 PrimExact 4,     false, false),
    ("%bit-not",                PrimExact 2,     false, false),
    ("%adjust-array",           PrimExact 10,    false, false),
    ("fill-pointer",            PrimExact 1,     true,  false),
    ("set-fill-pointer",        PrimExact 2,     false, false),
    ("vector-push",             PrimExact 2,     false, false),
    ("vector-push-extend",      PrimRange (2, 3),false, false),
    ("vector-pop",              PrimExact 1,     false, false),
    ("bit",                     PrimAtLeast 1,   true,  false),
    ("sbit",                    PrimAtLeast 1,   true,  false),
    ("set-bit",                 PrimAtLeast 2,   false, false),

    (* Hash tables *)
    ("make-hash-table",         PrimAtLeast 0,   false, false),
    ("gethash",                 PrimRange (2, 3),false, false),
    ("set-gethash",             PrimExact 3,     false, false),
    ("remhash",                 PrimExact 2,     false, false),
    ("clrhash",                 PrimExact 1,     false, false),
    ("hash-table-count",        PrimExact 1,     false, false),
    ("hash-table-test",         PrimExact 1,     true,  false),
    ("hash-table-size",         PrimExact 1,     false, false),
    ("hash-table-rehash-size",  PrimExact 1,     true,  false),
    ("hash-table-rehash-threshold", PrimExact 1, true,  false),
    ("%ht-entries",             PrimExact 1,     false, false),
    ("sxhash",                  PrimExact 1,     true,  true),

    (* Control, output, and environment *)
    ("apply",                   PrimAtLeast 2,   false, false),
    ("funcall",                 PrimAtLeast 1,   false, false),
    ("values",                  PrimAtLeast 0,   true,  true),
    ("values-list",             PrimExact 1,     true,  false),
    ("error",                   PrimAtLeast 1,   false, false),
    ("warn",                    PrimAtLeast 1,   false, false),
    ("break",                   PrimAtLeast 0,   false, false),
    ("write-to-string",         PrimExact 1,     false, false),
    ("princ-to-string",         PrimExact 1,     false, false),
    ("prin1-to-string",         PrimExact 1,     false, false),
    ("print",                   PrimRange (1, 2),false, false),
    ("prin1",                   PrimRange (1, 2),false, false),
    ("princ",                   PrimRange (1, 2),false, false),
    ("terpri",                  PrimRange (0, 1),false, false),
    ("fresh-line",              PrimRange (0, 1),false, false),
    ("write-char",              PrimRange (1, 2),false, false),
    ("write-string",            PrimRange (1, 2),false, false),
    ("get-internal-real-time",  PrimExact 0,     false, false),

    (* Pathnames & files (Chapters 19 & 20) *)
    ("logical-pathname-p",              PrimExact 1,     true,  true),
    ("pathname",                        PrimExact 1,     false, false),
    ("make-pathname",                   PrimAtLeast 0,   false, false),
    ("$make-pathname-spec",             PrimExact 1,     false, false),
    ("pathname-host",                   PrimAtLeast 1,   false, false),
    ("pathname-device",                 PrimAtLeast 1,   false, false),
    ("pathname-directory",              PrimAtLeast 1,   false, false),
    ("pathname-name",                   PrimAtLeast 1,   false, false),
    ("pathname-type",                   PrimAtLeast 1,   false, false),
    ("pathname-version",                PrimExact 1,     false, false),
    ("parse-namestring",                PrimAtLeast 1,   false, false),
    ("merge-pathnames",                 PrimRange (1, 3),false, false),
    ("namestring",                      PrimExact 1,     false, false),
    ("file-namestring",                 PrimExact 1,     false, false),
    ("directory-namestring",            PrimExact 1,     false, false),
    ("host-namestring",                 PrimExact 1,     false, false),
    ("enough-namestring",               PrimRange (1, 2),false, false),
    ("wild-pathname-p",                 PrimRange (1, 2),false, false),
    ("pathname-match-p",                PrimExact 2,     false, false),
    ("translate-pathname",              PrimAtLeast 3,   false, false),
    ("logical-pathname",                PrimExact 1,     false, false),
    ("logical-pathname-translations",   PrimExact 1,     false, false),
    ("$set-logical-pathname-translations", PrimExact 2,  false, false),
    ("translate-logical-pathname",      PrimAtLeast 1,   false, false),
    ("load-logical-pathname-translations", PrimExact 1,  false, false),
    ("probe-file",                      PrimExact 1,     false, false),
    ("truename",                        PrimExact 1,     false, false),
    ("directory",                       PrimAtLeast 1,   false, false),
    ("ensure-directories-exist",        PrimAtLeast 1,   false, false),
    ("rename-file",                     PrimExact 2,     false, false),
    ("delete-file",                     PrimExact 1,     false, false),
    ("file-author",                     PrimExact 1,     false, false),
    ("file-write-date",                 PrimExact 1,     false, false),
    ("user-homedir-pathname",           PrimRange (0, 1),false, false),

    (* Streams (Chapter 21) *)
    ("input-stream-p",                  PrimExact 1,     false, false),
    ("output-stream-p",                 PrimExact 1,     false, false),
    ("open-stream-p",                   PrimExact 1,     false, false),
    ("interactive-stream-p",            PrimExact 1,     false, false),
    ("stream-element-type",             PrimExact 1,     false, false),
    ("stream-external-format",          PrimExact 1,     false, false),
    ("make-string-input-stream",        PrimRange (1, 3),false, false),
    ("make-string-output-stream",       PrimRange (0, 2),false, false),
    ("get-output-stream-string",        PrimExact 1,     false, false),
    ("make-synonym-stream",             PrimExact 1,     false, false),
    ("synonym-stream-symbol",           PrimExact 1,     false, false),
    ("make-broadcast-stream",           PrimAtLeast 0,   false, false),
    ("broadcast-stream-streams",        PrimExact 1,     false, false),
    ("make-concatenated-stream",        PrimAtLeast 0,   false, false),
    ("concatenated-stream-streams",     PrimExact 1,     false, false),
    ("make-two-way-stream",             PrimExact 2,     false, false),
    ("two-way-stream-input-stream",     PrimExact 1,     false, false),
    ("two-way-stream-output-stream",    PrimExact 1,     false, false),
    ("make-echo-stream",                PrimExact 2,     false, false),
    ("echo-stream-input-stream",        PrimExact 1,     false, false),
    ("echo-stream-output-stream",       PrimExact 1,     false, false),
    ("stream-error-stream",             PrimExact 1,     false, false),
    ("file-length",                     PrimExact 1,     false, false),
    ("file-position",                   PrimRange (1, 2),false, false),
    ("file-string-length",              PrimExact 2,     false, false),
    ("close",                           PrimRange (1, 2),false, false),
    ("write-line",                      PrimRange (1, 2),false, false),
    ("read-char",                       PrimRange (0, 1),false, false),
    ("read-char-no-hang",               PrimRange (0, 1),false, false),
    ("peek-char",                       PrimRange (0, 2),false, false),
    ("unread-char",                     PrimRange (1, 2),false, false),
    ("listen",                          PrimRange (0, 1),false, false),
    ("clear-input",                     PrimRange (0, 1),false, false),
    ("finish-output",                   PrimRange (0, 1),false, false),
    ("force-output",                    PrimRange (0, 1),false, false),
    ("clear-output",                    PrimRange (0, 1),false, false),
    ("read-byte",                       PrimExact 1,     false, false),
    ("write-byte",                      PrimExact 2,     false, false),
    ("$stream-std-var",                 PrimExact 1,     false, false),
    ("$stream-class-tag",               PrimExact 1,     true,  true),
    ("$stream-pathname-str",            PrimExact 1,     false, false),
    ("$stream-open",                    PrimExact 8,     false, false),
    ("$stream-close",                   PrimExact 2,     false, false),
    ("$stream-make-string-output",      PrimExact 1,     false, false),
    ("$stream-make-broadcast",          PrimExact 1,     false, false),
    ("$stream-make-concatenated",       PrimExact 1,     false, false),
    ("$stream-read-char",               PrimExact 4,     false, false),
    ("$stream-read-char-no-hang",       PrimExact 4,     false, false),
    ("$stream-peek-char",               PrimExact 5,     false, false),
    ("$stream-unread-char",             PrimExact 2,     false, false),
    ("$stream-read-line-pair",          PrimExact 4,     false, false),
    ("$stream-listen",                  PrimExact 1,     false, false),
    ("$stream-clear-input",             PrimExact 1,     false, false),
    ("$stream-write-char",              PrimExact 2,     false, false),
    ("$stream-write-string",            PrimExact 4,     false, false),
    ("$stream-write-line",              PrimExact 4,     false, false),
    ("$stream-terpri",                  PrimExact 1,     false, false),
    ("$stream-fresh-line",              PrimExact 1,     false, false),
    ("$stream-finish-output",           PrimExact 1,     false, false),
    ("$stream-force-output",            PrimExact 1,     false, false),
    ("$stream-clear-output",            PrimExact 1,     false, false),
    ("$stream-read-byte",               PrimExact 3,     false, false),
    ("$stream-write-byte",              PrimExact 2,     false, false),
    ("$stream-read-sequence",           PrimExact 4,     false, false),
    ("$stream-write-sequence",          PrimExact 4,     false, false),
    ("$stream-prin1",                   PrimExact 2,     false, false),
    ("$stream-princ",                   PrimExact 2,     false, false),
    ("$stream-print",                   PrimExact 2,     false, false),
    ("$stream-col",                     PrimExact 1,     false, false),
    ("$fast-write-to-string",           PrimExact 2,     false, false),
    ("$fast-write-object",              PrimExact 3,     false, false),
    ("$fmt-write-int",                  PrimExact 5,     false, false),

    (* CLOS wrappers, instances, and PIC4 (M17/M18) *)
    ("%clos-make-wrapper",              PrimRange (3, 4),false, false),
    ("%clos-wrapper-id",                PrimExact 1,     true,  false),
    ("%clos-wrapper-obsolete-p",        PrimExact 1,     false, false),
    ("%clos-mark-obsolete",             PrimExact 1,     false, false),
    ("%clos-wrapper-class",             PrimExact 1,     false, false),
    ("%clos-set-wrapper-class",         PrimExact 2,     false, false),
    ("%clos-wrapper-class-name",        PrimExact 1,     true,  false),
    ("%clos-wrapper-slot-names",        PrimExact 1,     true,  false),
    ("%clos-set-wrapper-update-fn",     PrimExact 2,     false, false),
    ("%clos-make-instance",             PrimRange (2, 3),false, false),
    ("%clos-instance-p",                PrimExact 1,     true,  true),
    ("%clos-ensure-current",            PrimExact 1,     false, false),
    ("%clos-instance-wrapper",          PrimExact 1,     false, false),
    ("%clos-instance-class",            PrimExact 1,     false, false),
    ("%clos-instance-slot-count",       PrimExact 1,     false, false),
    ("%clos-slot-index",                PrimExact 2,     true,  false),
    ("%clos-slot-ref-or",               PrimExact 3,     false, false),
    ("%clos-slot-set-at",               PrimExact 3,     false, false),
    ("%clos-slot-boundp-at",            PrimExact 2,     false, false),
    ("%clos-slot-makunbound-at",        PrimExact 2,     false, false),
    ("%clos-reset-slots",               PrimExact 4,     false, false),
    ("%clos-set-funcallable-fn",        PrimExact 2,     false, false),
    ("%clos-funcallable-p",             PrimExact 1,     true,  true),
    ("%clos-make-pic4",                 PrimExact 2,     false, false),
    ("%clos-invalidate-pic4",           PrimExact 1,     false, false),
    ("%clos-pic4-dispatch",             PrimAtLeast 1,   false, false),

    (* Condition hooks *)
    ("$set-cond-hooks",                 PrimExact 2,     false, false),

    (* Symbols & packages *)
    ("boundp",                          PrimExact 1,     false, false),
    ("symbol-value",                    PrimExact 1,     false, false),
    ("constantp",                       PrimRange (1, 2),false, false),
    ("special-operator-p",              PrimExact 1,     true,  true),
    ("gentemp",                         PrimRange (0, 2),false, false),
    ("find-package",                    PrimExact 1,     false, false),
    ("list-all-packages",               PrimExact 0,     false, false),
    ("package-name",                    PrimExact 1,     false, false),
    ("package-nicknames",               PrimExact 1,     false, false),
    ("package-use-list",                PrimExact 1,     false, false),
    ("package-used-by-list",            PrimExact 1,     false, false),
    ("package-shadowing-symbols",       PrimExact 1,     false, false),
    ("make-package",                    PrimAtLeast 1,   false, false),
    ("rename-package",                  PrimRange (2, 3),false, false),
    ("delete-package",                  PrimExact 1,     false, false),
    ("find-symbol",                     PrimRange (1, 2),false, false),
    ("find-all-symbols",                PrimExact 1,     false, false),
    ("unintern",                        PrimRange (1, 2),false, false),
    ("export",                          PrimRange (1, 2),false, false),
    ("unexport",                        PrimRange (1, 2),false, false),
    ("import",                          PrimRange (1, 2),false, false),
    ("shadow",                          PrimRange (1, 2),false, false),
    ("shadowing-import",                PrimRange (1, 2),false, false),
    ("use-package",                     PrimRange (1, 2),false, false),
    ("unuse-package",                   PrimRange (1, 2),false, false),
    ("$defpackage",                     PrimExact 1,     false, false),
    ("$in-package",                     PrimExact 1,     false, false),

    (* %EVAL-* and %ENV-* (M25) *)
    ("%eval-eval",                      PrimExact 1,     false, false),
    ("%eval-load",                      PrimExact 1,     false, false),
    ("%eval-compile",                   PrimExact 1,     false, false),
    ("%eval-compile-file",              PrimExact 1,     false, false),
    ("%env-internal-run-time",          PrimExact 0,     false, false),
    ("%env-local-tz",                   PrimExact 1,     false, false),
    ("%env-sleep",                      PrimExact 1,     false, false),
    ("%env-consing-bytes",              PrimExact 0,     false, false),
    ("%env-room-stats",                 PrimExact 0,     false, false),
    ("%env-impl-version",               PrimExact 0,     false, false),
    ("%env-machine-type",               PrimExact 0,     false, false),
    ("%env-machine-version",            PrimExact 0,     false, false),
    ("%env-machine-instance",           PrimExact 0,     false, false),
    ("%env-software-type",              PrimExact 0,     false, false),
    ("%env-software-version",           PrimExact 0,     false, false),
    ("%env-short-site-name",            PrimExact 0,     false, false),
    ("%env-long-site-name",             PrimExact 0,     false, false),
    ("%env-package-symbols",            PrimExact 2,     false, false),
    ("%env-disassemble",                PrimExact 1,     false, false),
    ("%env-ed",                         PrimRange (0, 1),false, false),

    (* Unicode character predicates & case-insensitive comparisons *)
    ("alpha-char-p",                    PrimExact 1,     true,  false),
    ("upper-case-p",                    PrimExact 1,     true,  false),
    ("lower-case-p",                    PrimExact 1,     true,  false),
    ("both-case-p",                     PrimExact 1,     true,  false),
    ("graphic-char-p",                  PrimExact 1,     true,  false),
    ("alphanumericp",                   PrimExact 1,     true,  false),
    ("standard-char-p",                 PrimExact 1,     true,  false),
    ("char-int",                        PrimExact 1,     true,  false),
    ("char/=",                          PrimAtLeast 1,   true,  false),
    ("char-equal",                      PrimAtLeast 1,   true,  false),
    ("char-not-equal",                  PrimAtLeast 1,   true,  false),
    ("char-lessp",                      PrimAtLeast 1,   true,  false),
    ("char-greaterp",                   PrimAtLeast 1,   true,  false),
    ("char-not-greaterp",               PrimAtLeast 1,   true,  false),
    ("char-not-lessp",                  PrimAtLeast 1,   true,  false),

    (* Package-Local Nicknames & OS / Subprocess (M27B) *)
    ("%pln-local-nicknames",            PrimExact 1,     false, false),
    ("%pln-locally-nicknamed-by-list",  PrimExact 1,     false, false),
    ("%pln-add-local-nickname",         PrimExact 3,     false, false),
    ("%pln-remove-local-nickname",      PrimExact 2,     false, false),
    ("%os-getenv",                      PrimExact 1,     false, false),
    ("%os-setenv",                      PrimExact 3,     false, false),
    ("%os-unsetenv",                    PrimExact 1,     false, false),
    ("%os-environ",                     PrimExact 0,     false, false),
    ("%os-argv",                        PrimExact 0,     false, false),
    ("%os-exit",                        PrimExact 2,     false, false),
    ("%os-getcwd",                      PrimExact 0,     false, false),
    ("%os-chdir",                       PrimExact 1,     false, false),
    ("%os-stat",                        PrimExact 2,     false, false),
    ("%os-mkdir",                       PrimExact 2,     false, false),
    ("%os-rmdir",                       PrimExact 1,     false, false),
    ("%os-waitpid",                     PrimExact 2,     false, false),
    ("%os-kill",                        PrimExact 2,     false, false),
    ("%os-run-program",                 PrimExact 9,     false, false)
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

  fun removeOpt (s : IntSet.set, NONE) : IntSet.set = s
    | removeOpt (s, SOME x) = IntSet.remove (s, x)

  fun unionList (ss : IntSet.set list) : IntSet.set =
    List.foldl IntSet.union IntSet.empty ss

  fun lamFreeVars ({spec, body, ...} : cl_lam) : IntSet.set =
    let
      val fvs0 = freeVars body
      val fvs1 =
        List.foldr (fn ({var, init}, acc) =>
          IntSet.union (freeVars init, IntSet.remove (acc, var))
        ) fvs0 (#aux spec)
      val fvs2 =
        List.foldr (fn ({var, init, suppliedP, ...}, acc) =>
          let val acc' = removeOpt (IntSet.remove (acc, var), suppliedP) in
            IntSet.union (freeVars init, acc')
          end
        ) fvs1 (#key spec)
      val fvs3 = removeOpt (fvs2, #rest spec)
      val fvs4 =
        List.foldr (fn ({var, init, suppliedP}, acc) =>
          let val acc' = removeOpt (IntSet.remove (acc, var), suppliedP) in
            IntSet.union (freeVars init, acc')
          end
        ) fvs3 (#opt spec)
    in
      removeAll (fvs4, #req spec)
    end

  and freeVars (e : cl_exp) : IntSet.set =
    case e of
      Lit _ => IntSet.empty
    | LexRef v => IntSet.singleton v
    | LexSet (v, rhs) => IntSet.add (freeVars rhs, v)
    | SpecRef _ => IntSet.empty
    | SpecSet (_, rhs) => freeVars rhs
    | SpecBind (bs, body) =>
        IntSet.union (unionList (List.map (fn (_, rhs) => freeVars rhs) bs), freeVars body)
    | Progv (s, v, body) =>
        IntSet.union (freeVars s, IntSet.union (freeVars v, freeVars body))
    | FunRef _ => IntSet.empty
    | Lam lam => lamFreeVars lam
    | App (f, args, _) => IntSet.union (freeVars f, unionList (List.map freeVars args))
    | MVCall (f, args, _) => IntSet.union (freeVars f, unionList (List.map freeVars args))
    | MVProg1 (first, rest) => IntSet.union (freeVars first, unionList (List.map freeVars rest))
    | Values es => unionList (List.map freeVars es)
    | If (c, t, f) => IntSet.union (freeVars c, IntSet.union (freeVars t, freeVars f))
    | Progn es => unionList (List.map freeVars es)
    | Let (bs, body) =>
        let
          val rhsFvs = unionList (List.map (fn (_, rhs) => freeVars rhs) bs)
          val bound = List.map #1 bs
        in
          IntSet.union (rhsFvs, removeAll (freeVars body, bound))
        end
    | Labels (bs, body) =>
        let
          val bound = List.map #1 bs
          val allFvs = unionList (freeVars body :: List.map (fn (_, lam) => lamFreeVars lam) bs)
        in
          removeAll (allFvs, bound)
        end
    | Block {body, ...} => freeVars body
    | ReturnFrom {value, ...} => freeVars value
    | Tagbody {entry, segments, ...} =>
        IntSet.union (freeVars entry, unionList (List.map (fn (_, _, b) => freeVars b) segments))
    | Go _ => IntSet.empty
    | Catch (tag, body, _) => IntSet.union (freeVars tag, freeVars body)
    | Throw (tag, value, _) => IntSet.union (freeVars tag, freeVars value)
    | UnwindProtect (prot, clean, _) => IntSet.union (freeVars prot, freeVars clean)
    | LoadTimeValue {form, ...} => freeVars form
    | PrimOp (_, args, _) => unionList (List.map freeVars args)

  fun lamAssignedVars ({spec, body, ...} : cl_lam) : IntSet.set =
    let
      val optS = unionList (List.map (fn {init, ...} => assignedVars init) (#opt spec))
      val keyS = unionList (List.map (fn {init, ...} => assignedVars init) (#key spec))
      val auxS = unionList (List.map (fn {init, ...} => assignedVars init) (#aux spec))
    in
      IntSet.union (optS, IntSet.union (keyS, IntSet.union (auxS, assignedVars body)))
    end

  and assignedVars (e : cl_exp) : IntSet.set =
    case e of
      Lit _ => IntSet.empty
    | LexRef _ => IntSet.empty
    | LexSet (v, rhs) => IntSet.add (assignedVars rhs, v)
    | SpecRef _ => IntSet.empty
    | SpecSet (_, rhs) => assignedVars rhs
    | SpecBind (bs, body) =>
        IntSet.union (unionList (List.map (fn (_, rhs) => assignedVars rhs) bs), assignedVars body)
    | Progv (s, v, body) =>
        IntSet.union (assignedVars s, IntSet.union (assignedVars v, assignedVars body))
    | FunRef _ => IntSet.empty
    | Lam lam => lamAssignedVars lam
    | App (f, args, _) => IntSet.union (assignedVars f, unionList (List.map assignedVars args))
    | MVCall (f, args, _) => IntSet.union (assignedVars f, unionList (List.map assignedVars args))
    | MVProg1 (first, rest) => IntSet.union (assignedVars first, unionList (List.map assignedVars rest))
    | Values es => unionList (List.map assignedVars es)
    | If (c, t, f) => IntSet.union (assignedVars c, IntSet.union (assignedVars t, assignedVars f))
    | Progn es => unionList (List.map assignedVars es)
    | Let (bs, body) =>
        IntSet.union (unionList (List.map (fn (_, rhs) => assignedVars rhs) bs), assignedVars body)
    | Labels (bs, body) =>
        IntSet.union (unionList (List.map (fn (_, lam) => lamAssignedVars lam) bs), assignedVars body)
    | Block {body, ...} => assignedVars body
    | ReturnFrom {value, ...} => assignedVars value
    | Tagbody {entry, segments, ...} =>
        IntSet.union (assignedVars entry, unionList (List.map (fn (_, _, b) => assignedVars b) segments))
    | Go _ => IntSet.empty
    | Catch (tag, body, _) => IntSet.union (assignedVars tag, assignedVars body)
    | Throw (tag, value, _) => IntSet.union (assignedVars tag, assignedVars value)
    | UnwindProtect (prot, clean, _) => IntSet.union (assignedVars prot, assignedVars clean)
    | LoadTimeValue {form, ...} => assignedVars form
    | PrimOp (_, args, _) => unionList (List.map assignedVars args)

  fun maxList (xs : int list) : int =
    List.foldl Int.max 0 xs

  fun maxStampLam ({spec, body, ...} : cl_lam) : int =
    let
      val mStamps = maxList (lambdaAllStamps spec)
      val mOpt = maxList (List.map (fn {init, ...} => maxStampExp init) (#opt spec))
      val mKey = maxList (List.map (fn {init, ...} => maxStampExp init) (#key spec))
      val mAux = maxList (List.map (fn {init, ...} => maxStampExp init) (#aux spec))
    in
      Int.max (mStamps, Int.max (mOpt, Int.max (mKey, Int.max (mAux, maxStampExp body))))
    end

  and maxStampExp (e : cl_exp) : int =
    case e of
      Lit _ => 0
    | LexRef v => Int.max (0, v)
    | LexSet (v, rhs) => Int.max (v, maxStampExp rhs)
    | SpecRef _ => 0
    | SpecSet (_, rhs) => maxStampExp rhs
    | SpecBind (bs, body) =>
        Int.max (maxList (List.map (fn (_, rhs) => maxStampExp rhs) bs), maxStampExp body)
    | Progv (s, v, body) => Int.max (maxStampExp s, Int.max (maxStampExp v, maxStampExp body))
    | FunRef _ => 0
    | Lam lam => maxStampLam lam
    | App (f, args, _) => Int.max (maxStampExp f, maxList (List.map maxStampExp args))
    | MVCall (f, args, _) => Int.max (maxStampExp f, maxList (List.map maxStampExp args))
    | MVProg1 (first, rest) => Int.max (maxStampExp first, maxList (List.map maxStampExp rest))
    | Values es => maxList (List.map maxStampExp es)
    | If (c, t, f) => Int.max (maxStampExp c, Int.max (maxStampExp t, maxStampExp f))
    | Progn es => maxList (List.map maxStampExp es)
    | Let (bs, body) =>
        Int.max (maxList (List.map (fn (v, rhs) => Int.max (v, maxStampExp rhs)) bs), maxStampExp body)
    | Labels (bs, body) =>
        Int.max (maxList (List.map (fn (v, lam) => Int.max (v, maxStampLam lam)) bs), maxStampExp body)
    | Block {body, ...} => maxStampExp body
    | ReturnFrom {value, ...} => maxStampExp value
    | Tagbody {entry, segments, ...} =>
        Int.max (maxStampExp entry, maxList (List.map (fn (_, _, b) => maxStampExp b) segments))
    | Go _ => 0
    | Catch (tag, body, _) => Int.max (maxStampExp tag, maxStampExp body)
    | Throw (tag, value, _) => Int.max (maxStampExp tag, maxStampExp value)
    | UnwindProtect (prot, clean, _) => Int.max (maxStampExp prot, maxStampExp clean)
    | LoadTimeValue {form, ...} => maxStampExp form
    | PrimOp (_, args, _) => maxList (List.map maxStampExp args)

  fun maxStampProg ({init, ...} : program) : int = maxStampExp init

  fun maxLamIdLam ({id, spec, body, ...} : cl_lam) : int =
    let
      val mOpt = maxList (List.map (fn {init, ...} => maxLamIdExp init) (#opt spec))
      val mKey = maxList (List.map (fn {init, ...} => maxLamIdExp init) (#key spec))
      val mAux = maxList (List.map (fn {init, ...} => maxLamIdExp init) (#aux spec))
    in
      Int.max (Int.max (0, id), Int.max (mOpt, Int.max (mKey, Int.max (mAux, maxLamIdExp body))))
    end

  and maxLamIdExp (e : cl_exp) : int =
    case e of
      Lit _ => 0
    | LexRef _ => 0
    | LexSet (_, rhs) => maxLamIdExp rhs
    | SpecRef _ => 0
    | SpecSet (_, rhs) => maxLamIdExp rhs
    | SpecBind (bs, body) =>
        Int.max (maxList (List.map (fn (_, rhs) => maxLamIdExp rhs) bs), maxLamIdExp body)
    | Progv (s, v, body) => Int.max (maxLamIdExp s, Int.max (maxLamIdExp v, maxLamIdExp body))
    | FunRef _ => 0
    | Lam lam => maxLamIdLam lam
    | App (f, args, _) => Int.max (maxLamIdExp f, maxList (List.map maxLamIdExp args))
    | MVCall (f, args, _) => Int.max (maxLamIdExp f, maxList (List.map maxLamIdExp args))
    | MVProg1 (first, rest) => Int.max (maxLamIdExp first, maxList (List.map maxLamIdExp rest))
    | Values es => maxList (List.map maxLamIdExp es)
    | If (c, t, f) => Int.max (maxLamIdExp c, Int.max (maxLamIdExp t, maxLamIdExp f))
    | Progn es => maxList (List.map maxLamIdExp es)
    | Let (bs, body) =>
        Int.max (maxList (List.map (fn (_, rhs) => maxLamIdExp rhs) bs), maxLamIdExp body)
    | Labels (bs, body) =>
        Int.max (maxList (List.map (fn (_, lam) => maxLamIdLam lam) bs), maxLamIdExp body)
    | Block {body, ...} => maxLamIdExp body
    | ReturnFrom {value, ...} => maxLamIdExp value
    | Tagbody {entry, segments, ...} =>
        Int.max (maxLamIdExp entry, maxList (List.map (fn (_, _, b) => maxLamIdExp b) segments))
    | Go _ => 0
    | Catch (tag, body, _) => Int.max (maxLamIdExp tag, maxLamIdExp body)
    | Throw (tag, value, _) => Int.max (maxLamIdExp tag, maxLamIdExp value)
    | UnwindProtect (prot, clean, _) => Int.max (maxLamIdExp prot, maxLamIdExp clean)
    | LoadTimeValue {form, ...} => maxLamIdExp form
    | PrimOp (_, args, _) => maxList (List.map maxLamIdExp args)

  fun maxLamIdProg ({init, ...} : program) : int = maxLamIdExp init

  fun mapLam (f : cl_exp -> cl_exp) ({id, name, spec, body, span} : cl_lam) : cl_lam =
    {
      id = id,
      name = name,
      spec = {
        req = #req spec,
        opt = List.map (fn {var, init, suppliedP} => {var = var, init = f init, suppliedP = suppliedP}) (#opt spec),
        rest = #rest spec,
        key = List.map (fn {key, var, init, suppliedP} => {key = key, var = var, init = f init, suppliedP = suppliedP}) (#key spec),
        allowOtherKeys = #allowOtherKeys spec,
        aux = List.map (fn {var, init} => {var = var, init = f init}) (#aux spec)
      },
      body = f body,
      span = span
    }

  fun mapChildren (f : cl_exp -> cl_exp) (e : cl_exp) : cl_exp =
    case e of
      Lit _ => e
    | LexRef _ => e
    | LexSet (v, rhs) => LexSet (v, f rhs)
    | SpecRef _ => e
    | SpecSet (s, rhs) => SpecSet (s, f rhs)
    | SpecBind (bs, body) => SpecBind (List.map (fn (s, rhs) => (s, f rhs)) bs, f body)
    | Progv (s, v, body) => Progv (f s, f v, f body)
    | FunRef _ => e
    | Lam lam => Lam (mapLam f lam)
    | App (fnExp, args, sp) => App (f fnExp, List.map f args, sp)
    | MVCall (fnExp, args, sp) => MVCall (f fnExp, List.map f args, sp)
    | MVProg1 (first, rest) => MVProg1 (f first, List.map f rest)
    | Values es => Values (List.map f es)
    | If (c, t, el) => If (f c, f t, f el)
    | Progn es => Progn (List.map f es)
    | Let (bs, body) => Let (List.map (fn (v, rhs) => (v, f rhs)) bs, f body)
    | Labels (bs, body) => Labels (List.map (fn (v, lam) => (v, mapLam f lam)) bs, f body)
    | Block {id, name, escapes, body, span} =>
        Block {id = id, name = name, escapes = escapes, body = f body, span = span}
    | ReturnFrom {id, value, span} =>
        ReturnFrom {id = id, value = f value, span = span}
    | Tagbody {id, escapes, entry, segments, span} =>
        Tagbody {
          id = id,
          escapes = escapes,
          entry = f entry,
          segments = List.map (fn (sid, lbl, b) => (sid, lbl, f b)) segments,
          span = span
        }
    | Go _ => e
    | Catch (tag, body, sp) => Catch (f tag, f body, sp)
    | Throw (tag, value, sp) => Throw (f tag, f value, sp)
    | UnwindProtect (prot, clean, sp) => UnwindProtect (f prot, f clean, sp)
    | LoadTimeValue {id, form, readOnly, span} =>
        LoadTimeValue {id = id, form = f form, readOnly = readOnly, span = span}
    | PrimOp (nm, args, sp) => PrimOp (nm, List.map f args, sp)

  fun collectLoadTimeValues (e : cl_exp) : (int * cl_exp * bool) list =
    let
      fun goLam ({spec, body, ...} : cl_lam, acc) =
        let
          val acc1 = List.foldl (fn ({init, ...}, a) => go (init, a)) acc (#opt spec)
          val acc2 = List.foldl (fn ({init, ...}, a) => go (init, a)) acc1 (#key spec)
          val acc3 = List.foldl (fn ({init, ...}, a) => go (init, a)) acc2 (#aux spec)
        in
          go (body, acc3)
        end
      and go (exp, acc) =
        case exp of
          Lit _ => acc
        | LexRef _ => acc
        | LexSet (_, rhs) => go (rhs, acc)
        | SpecRef _ => acc
        | SpecSet (_, rhs) => go (rhs, acc)
        | SpecBind (bs, body) =>
            go (body, List.foldl (fn ((_, rhs), a) => go (rhs, a)) acc bs)
        | Progv (s, v, body) => go (body, go (v, go (s, acc)))
        | FunRef _ => acc
        | Lam lam => goLam (lam, acc)
        | App (f, args, _) => List.foldl go (go (f, acc)) args
        | MVCall (f, args, _) => List.foldl go (go (f, acc)) args
        | MVProg1 (first, rest) => List.foldl go (go (first, acc)) rest
        | Values es => List.foldl go acc es
        | If (c, t, el) => go (el, go (t, go (c, acc)))
        | Progn es => List.foldl go acc es
        | Let (bs, body) =>
            go (body, List.foldl (fn ((_, rhs), a) => go (rhs, a)) acc bs)
        | Labels (bs, body) =>
            go (body, List.foldl (fn ((_, lam), a) => goLam (lam, a)) acc bs)
        | Block {body, ...} => go (body, acc)
        | ReturnFrom {value, ...} => go (value, acc)
        | Tagbody {entry, segments, ...} =>
            List.foldl (fn ((_, _, b), a) => go (b, a)) (go (entry, acc)) segments
        | Go _ => acc
        | Catch (tag, body, _) => go (body, go (tag, acc))
        | Throw (tag, value, _) => go (value, go (tag, acc))
        | UnwindProtect (prot, clean, _) => go (clean, go (prot, acc))
        | LoadTimeValue {id, form, readOnly, ...} =>
            (id, form, readOnly) :: go (form, acc)
        | PrimOp (_, args, _) => List.foldl go acc args
    in
      List.rev (go (e, []))
    end
end
