(** Bridge connecting `ClSupport` reverse hooks to the eval/compile layer.
 *
 * Installed at startup by `ClEvalEntry` when `bin/rlisp.eval.layer` is linked
 * into a compiled `rlisp` program.
 *
 * Area: Compiler and languages
 *)
signature CL_EVAL_BRIDGE =
sig
  (** `install ()` registers the runtime `eval`, `load`, `compile`,
   * `compile-file`, `macroexpand`, and `#.` reader hooks in `ClSupport`
   * and binds `CL:EVAL`, `CL:LOAD`, `CL:COMPILE`, `CL:COMPILE-FILE`,
   * `CL:MACROEXPAND`, `CL:MACROEXPAND-1`, `CL:READ`,
   * `CL:READ-FROM-STRING`, and `CL:READ-PRESERVING-WHITESPACE` in
   * `ClVal.symRegistry`.
   *)
  val install : unit -> unit

  (** `bridgeEval form` evaluates a `ClVal.cl_val` form in the live image. *)
  val bridgeEval : ClVal.cl_val -> ClVal.cl_val

  (** `bridgeLoad args` loads a `.lisp` source or `.rlf` FASL file. *)
  val bridgeLoad : ClVal.cl_val vector -> ClVal.cl_val

  (** `bridgeCompile args` compiles a named function or lambda definition. *)
  val bridgeCompile : ClVal.cl_val vector -> ClVal.cl_val

  (** `bridgeCompileFile args` compiles a `.lisp` file into a `.rlf` FASL. *)
  val bridgeCompileFile : ClVal.cl_val vector -> ClVal.cl_val

  (** `bridgeMacroexpand args` expands a macro form repeatedly. *)
  val bridgeMacroexpand : ClVal.cl_val vector -> ClVal.cl_val

  (** `bridgeMacroexpand1 args` performs a single macroexpansion step. *)
  val bridgeMacroexpand1 : ClVal.cl_val vector -> ClVal.cl_val

  (** `bridgeReadEval form` evaluates a `#.` read-time evaluation form. *)
  val bridgeReadEval : ClVal.cl_val -> ClVal.cl_val
end
