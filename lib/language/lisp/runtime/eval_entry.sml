(** Startup entrypoint for the on-demand Common Lisp eval/compile layer.
 *
 * Area: Compiler and languages
 *)
structure ClEvalEntry =
struct
  val _ = ClEvalBridge.install ()
end
