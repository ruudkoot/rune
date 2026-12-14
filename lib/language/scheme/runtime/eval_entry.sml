(* Entry unit for `bin/rscheme.eval.layer`: installs `ScmEvalBridge`
   reverse dispatch hooks into `ScmSupport` at program startup before user
   Scheme code runs (docs/plans/language/scheme.md, D7 and M10). *)
structure ScmEvalEntry =
struct
  val () = ScmEvalBridge.install ()
  val init : unit -> unit = ScmEvalBridge.install
end
