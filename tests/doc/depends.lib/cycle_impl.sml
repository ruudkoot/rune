(* Structure claiming CYCLE_SIG while depending on CycleHelperFn.

   Implements: CYCLE_SIG *)
structure CycleImpl : CYCLE_SIG =
struct
  local
    structure H = CycleHelperFn (struct val c = 7 end)
  in
    val c = H.c
  end
end
