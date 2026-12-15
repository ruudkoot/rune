(** Startup entrypoint for the on-demand Common Lisp eval/compile layer.
 *
 * Area: runtime
 *)
structure ClEvalEntry =
struct
  val _ = ClEvalBridge.install ()
end
