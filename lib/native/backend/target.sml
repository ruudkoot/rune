(* The convention of the calls into C of the code being made, Windows's or
   the System V one (docs/plans/performance/ir-and-optimization.md, M20):
   what a machine of the back end (NATIVE_MACHINE) needs to know of the
   target's system. NativeBackend.make sets it. *)
structure NativeTarget =
struct
  val windows = ref false
  val () = CompilerState.cellRoot ("NativeTarget.windows", windows)
end
