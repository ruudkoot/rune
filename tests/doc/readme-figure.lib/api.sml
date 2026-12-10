(* A minimal library API. *)
signature API =
sig
  (* Constant `x`. *)
  val x : int
end

(* Implements: API *)
structure Api =
struct
  val x = 1
end
