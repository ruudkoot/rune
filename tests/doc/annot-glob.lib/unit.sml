(* A tiny library for testing pathological glob patterns in ANNOTATIONS (B16). *)
signature UNIT =
sig
  (* `it x` returns `x`. *)
  val it : int -> int
  (* `openIt x` returns `x`. *)
  val openIt : int -> int
end

(* Implements: UNIT *)
structure Unit : UNIT =
struct
  fun it x = x
  fun openIt x = x
end
