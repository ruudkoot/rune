(* the first unit (`flags`: the lint, and `p.build`, which marks G to be
   inlined): two polymorphic functions that the second unit's arguments
   pass to functors, and a functor marked to be inlined. mk is small, so
   that the basis keeps its Mid and the second unit has a copy of it
   (Expand.keepValues); last is far too large for that, and takes no
   function and tests no equality, so that it stays this unit's, whose
   scheme the second takes from the basis *)
structure A = struct
  fun mk n = n
  fun last (n, m) =
    let
      fun go ([], k) = (n, k)
        | go ([x], k) = (x, k)
        | go (_ :: xs, k) = go (xs, k + 1)
      val (x, k) = go ([m, m, m, n], 0)
    in
      if k > 2 then x else if k > 1 then m else #1 (go ([x, m], k + 1))
    end
end
functor G (X : sig val mk : int -> int val last : int * int -> int end) = struct
  fun mk n = X.mk n + 1
  fun last (n, m) = X.last (n, m) + 1
end
