(* Helper functor referencing CYCLE_SIG via parameter. *)
functor CycleHelperFn (X : CYCLE_SIG) =
struct
  (* Helper value. *)
  val c = X.c
end
