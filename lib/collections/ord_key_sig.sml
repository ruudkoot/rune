(* Totally ordered keys for persistent maps and sets.

   Area: Data structures and binary *)
signature ORD_KEY =
sig
  (* The key type equipped with a strict total order. *)
  type ord_key

  (* `compare (a, b)` orders `a` relative to `b` (`LESS`, `EQUAL`, or `GREATER`). *)
  val compare : ord_key * ord_key -> order
end
