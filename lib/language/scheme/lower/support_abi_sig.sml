(* Frozen SML support layer loader, ABI symbol index, and cross-unit linker
   for compiled `rscheme` programs (`bin/rscheme.support.layer` and optional
   on-demand `bin/rscheme.eval.layer`; docs/plans/language/scheme.md, D7,
   M7, M8, M10).

   `ScmSupportAbi` loads precompiled `.rbu` bytecode units produced by
   `rune --units --emit-units`, extracts each exported SML function's link key,
   arity, and low-level representation signature, and links compiled Scheme
   `Link.unitCode` units on top of `supportUnits` (and `evalUnits` when
   `eval`/`load` is reachable) through Rune's `Link.program` checker.

   Area: Compiler and languages *)
signature SCM_SUPPORT_ABI =
sig
  (* ---- Types and exceptions ---- *)

  exception SupportError of string

  type symbol = {
    name : string,
    key : Link.key,
    arity : int,
    paramReps : int list,
    resultRep : int
  }

  type layer

  (* ---- Loading and constructing layers ---- *)

  val empty : string -> layer
  val fromUnits : int * Link.unitCode list -> layer
  val loadFiles : string list -> layer
  val loadDir : string -> layer
  val merge : layer * layer -> layer

  (* ---- Inspecting symbols and units ---- *)

  val target : layer -> string
  val fingerprint : layer -> int
  val units : layer -> Link.unitCode list
  val symbols : layer -> symbol list
  val find : layer * string -> symbol option
  val findWithArity : layer * string * int -> symbol option
  val findAll : layer * string -> symbol list
  val formatManifest : layer -> string
  val writeManifest : layer * string -> unit

  (* ---- Linking ---- *)

  val linkProgram : {
    supportUnits : Link.unitCode list,
    evalUnits : Link.unitCode list,
    schemeUnits : Link.unitCode list,
    target : string
  } -> Code.program

  val linkWithSupport : {
    supportUnits : Link.unitCode list,
    evalUnits : Link.unitCode list,
    schemeUnits : Link.unitCode list,
    target : string,
    out : string
  } -> unit
end
