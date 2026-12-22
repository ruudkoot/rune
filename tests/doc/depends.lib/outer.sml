(* Outer structure containing Inner. *)
structure Outer =
struct
  (* Inner substructure claiming INNER.

     Implements: INNER *)
  structure Inner : INNER =
  struct
    val k = 6
  end
end
