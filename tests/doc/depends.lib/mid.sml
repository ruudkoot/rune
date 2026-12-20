(* Mid functor depending on PAIR. *)
functor MidFn (P : PAIR) =
struct
  (* Forwarded zero. *)
  val value = P.zero
end
