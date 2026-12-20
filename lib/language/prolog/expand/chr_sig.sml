(* Constraint Handling Rules (CHR) refined operational semantics (`omega_r`)
   source-to-source compiler (Duck et al. 2004; Schrijvers & Demoen 2004).

   Compiles `:- chr_constraint/1`, `:- chr_type/1`, `:- chr_option/2`, and
   simplification (`<=>`), propagation (`==>`), and simpagation (`\`) rules
   into pure Prolog clauses targeting the CHR runtime store, propagation
   history, and attributed-variable wakeup primitives.

   Area: Compiler and languages *)
signature PL_CHR =
sig
  (* Raised when a CHR directive, option, pragma, or rule is malformed. *)
  exception ChrError of {span : PlSource.span, kind : string, message : string}

  (* Classification of a CHR rule. *)
  datatype rule_kind =
      Simplification  (* `H1, ..., Hk <=> [Guard |] Body` *)
    | Propagation     (* `H1, ..., Hk ==> [Guard |] Body` *)
    | Simpagation     (* `K1, ..., Km \ R1, ..., Rn <=> [Guard |] Body` *)

  (* A declared CHR constraint from `:- chr_constraint/1`. *)
  type constraint_decl = {
    name : string,
    arity : int,
    argSpecs : PlAst.term list option,
    span : PlSource.span
  }

  (* A single head constraint occurrence inside a parsed CHR rule. *)
  type rule_head = {
    name : string,
    arity : int,
    args : PlAst.term list,
    kept : bool,
    passive : bool,
    headId : string option,
    span : PlSource.span
  }

  (* A parsed CHR rule prior to `omega_r` lowering. *)
  type chr_rule = {
    id : int,
    ruleName : string option,
    kind : rule_kind,
    heads : rule_head list,
    guard : PlAst.term option,
    body : PlAst.term,
    pragmas : PlAst.term list,
    span : PlSource.span
  }

  (* Compilation options controlled by `:- chr_option/2`. *)
  type options = {
    optimize : bool,
    lateStorage : bool,
    checkGuardBindings : bool,
    debug : bool
  }

  (* Default CHR options with optimization, late storage, and safe guard
     entailment checking enabled. *)
  val defaultOptions : options

  (* Result of compiling CHR directives and rules into pure Prolog clauses. *)
  type result = {
    items : PlAst.program_item list,
    constraints : constraint_decl list,
    rules : chr_rule list,
    types : PlAst.term list,
    options : options
  }

  (* `isChrRule term` is `true` when `term` is a CHR rule term. *)
  val isChrRule : PlAst.term -> bool

  (* `isChrDirective goal` is `true` when `goal` is a CHR directive. *)
  val isChrDirective : PlAst.term -> bool

  (* `compileItems items` compiles all CHR directives and rules in `items`
     under `defaultOptions`.

     Non-CHR directives and ordinary Prolog clauses are preserved unchanged.

     Raises: `ChrError` on undeclared head constraints, invalid pragmas,
     malformed rules, or unsupported options. *)
  val compileItems : PlAst.program_item list -> result

  (* `compileItemsWith (opts, items)` compiles CHR directives and rules in
     `items` starting from `opts`.

     Raises: `ChrError` on any invalid CHR declaration, option, or rule. *)
  val compileItemsWith : options * PlAst.program_item list -> result

  (* `formatError {span, kind, message}` formats a CHR error diagnostic line. *)
  val formatError : {span : PlSource.span, kind : string, message : string} -> string
end
