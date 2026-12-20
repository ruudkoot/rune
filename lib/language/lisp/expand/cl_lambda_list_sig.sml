(* Parser and destructuring compiler for all 10 ANSI Common Lisp section 3.4
   lambda-list kinds (docs/plans/language/lisp.md, M5).

   Covers Ordinary, GenericFunction, Specialized, Macro, Destructuring, BOA,
   DEFSETF, DEFTYPE (with `*` default for omitted `&optional`/`&key` init-forms
   per CLHS section 3.4.8), DEFINE-MODIFY-MACRO, and DEFINE-METHOD-COMBINATION.

   Area: Compiler and languages *)
signature CL_LAMBDA_LIST =
sig
  (* ---- Lambda-list kinds and parsed AST ---- *)

  (* Classification of the 10 ANSI Common Lisp section 3.4 lambda-list forms. *)
  datatype kind =
      Ordinary                 (* CLHS section 3.4.1 ordinary function lambda list *)
    | GenericFunction          (* CLHS section 3.4.2 generic function lambda list *)
    | Specialized              (* CLHS section 3.4.3 `defmethod` specialized lambda list *)
    | Macro                    (* CLHS section 3.4.4 `defmacro`/`macrolet`/`define-compiler-macro` *)
    | Destructuring            (* CLHS section 3.4.5 `destructuring-bind` lambda list *)
    | Boa                      (* CLHS section 3.4.6 `defstruct` BOA constructor lambda list *)
    | Defsetf                  (* CLHS section 3.4.7 `defsetf` long-form lambda list *)
    | Deftype                  (* CLHS section 3.4.8 `deftype` lambda list with `*` defaults *)
    | DefineModifyMacro        (* CLHS section 3.4.9 `define-modify-macro` lambda list *)
    | DefineMethodCombination  (* CLHS section 3.4.10 `define-method-combination` lambda list *)

  (* Raised when a lambda list violates section 3.4 syntax, ordering, or binder rules. *)
  exception LambdaListError of ClSource.span * string

  (* Parameter target pattern: either a variable symbol or nested destructuring. *)
  datatype pattern =
      PatVar of ClSym.sym * ClSource.span  (* simple parameter variable *)
    | PatTree of parsed                    (* nested destructuring lambda list *)

  (* Parsed lambda list preserving section structure, defaults, and spans. *)
  and parsed = Parsed of {
    kind : kind,                                       (* lambda-list kind *)
    whole : (pattern * ClSource.span) option,          (* `&whole` pattern or variable *)
    env : (ClSym.sym * ClSource.span) option,          (* `&environment` variable *)
    req : {pat : pattern, specializer : ClReader.spanned option, span : ClSource.span} list, (* required parameters *)
    opt : {pat : pattern, init : ClReader.spanned option, suppliedP : (ClSym.sym * ClSource.span) option, span : ClSource.span} list, (* `&optional` parameters *)
    rest : (pattern * bool * ClSource.span) option,    (* `&rest` (`false`) or `&body` (`true`) *)
    dottedRest : bool,                                 (* `true` when rest came from `. var` *)
    key : {key : ClSym.sym, pat : pattern, init : ClReader.spanned option, suppliedP : (ClSym.sym * ClSource.span) option, span : ClSource.span} list, (* `&key` parameters *)
    hasKey : bool,                                     (* `true` when `&key` appeared *)
    allowOtherKeys : bool,                             (* `true` when `&allow-other-keys` appeared *)
    aux : {var : ClSym.sym, init : ClReader.spanned option, span : ClSource.span} list, (* `&aux` local bindings *)
    span : ClSource.span                               (* whole lambda-list span *)
  }

  (* Required parameter descriptor. *)
  type req_param = {
    pat : pattern,
    specializer : ClReader.spanned option,
    span : ClSource.span
  }

  (* Optional `&optional` parameter descriptor. *)
  type opt_param = {
    pat : pattern,
    init : ClReader.spanned option,
    suppliedP : (ClSym.sym * ClSource.span) option,
    span : ClSource.span
  }

  (* Keyword `&key` parameter descriptor. *)
  type key_param = {
    key : ClSym.sym,
    pat : pattern,
    init : ClReader.spanned option,
    suppliedP : (ClSym.sym * ClSource.span) option,
    span : ClSource.span
  }

  (* Auxiliary `&aux` parameter descriptor. *)
  type aux_param = {
    var : ClSym.sym,
    init : ClReader.spanned option,
    span : ClSource.span
  }

  (* ---- Parsing and inspection ---- *)

  (* `kindName k` returns the human-readable ANSI name of lambda-list kind `k`. *)
  val kindName : kind -> string

  (* `isLambdaListKeyword sym` returns `true` iff `sym` is one of the 8 ANSI
     `lambda-list-keywords`. *)
  val isLambdaListKeyword : ClSym.sym -> bool

  (* `parse (k, reg, form)` parses `form` as a lambda list of kind `k` in `reg`.

     Raises: `LambdaListError` on invalid syntax, ordering, or duplicate binders. *)
  val parse : kind * ClPackage.registry * ClReader.spanned -> parsed

  (* `boundVars p` returns all parameter and `supplied-p`/`&aux` variables bound by `p`
     in binding order. *)
  val boundVars : parsed -> (ClSym.sym * ClSource.span) list

  (* `effectiveOptInit (reg, p, opt)` returns the default init-form of `opt`
     (`'*` for omitted `Deftype` parameters, `NIL` otherwise). *)
  val effectiveOptInit : ClPackage.registry * parsed * opt_param -> ClReader.spanned

  (* `effectiveKeyInit (reg, p, kp)` returns the default init-form of `kp`
     (`'*` for omitted `Deftype` parameters, `NIL` otherwise). *)
  val effectiveKeyInit : ClPackage.registry * parsed * key_param -> ClReader.spanned

  (* ---- Destructuring compiler ---- *)

  (* Callbacks supplied by the expander to compile init-forms and bind lexical
     or special variables during destructuring compilation. *)
  type 'env compile_hooks = {
    pkgReg : ClPackage.registry,
    freshStamp : unit -> int,
    compileInit : 'env * ClReader.spanned -> ClCore.cl_exp,
    bindSym : 'env * ClSym.sym * int * ClSource.span -> 'env * bool,
    symRef : ClSym.sym -> ClCore.sym_ref,
    span : ClSource.span
  }

  (* `compileDestructure (hooks, p, inputs, bodyFn, env)` compiles `p` into a
     `ClCore.cl_exp` binding parameters from `inputs` and continuing with `bodyFn`. *)
  val compileDestructure :
    'env compile_hooks *
    parsed *
    {wholeExp : ClCore.cl_exp, argsExp : ClCore.cl_exp, envExp : ClCore.cl_exp option} *
    ('env -> ClCore.cl_exp) *
    'env ->
    ClCore.cl_exp
end
