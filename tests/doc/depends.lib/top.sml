(* Top structure depending on Pair and MidFn. *)
structure Top =
struct
  (* Direct value. *)
  val x = Pair.zero
  local
    structure M = MidFn (Pair)
  in
    (* Functor value. *)
    val y = M.value
  end
end
