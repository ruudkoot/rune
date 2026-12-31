(* Fork and join: a merge sort of a list of SIZE ints, the two halves in two
   tasks above GRAIN elements. Tasks share the input, which all read, and each
   gives a fresh list that its parent reads and merges. *)
structure Program =
struct
  fun run (fibers, grain, size) =
    let
      val () = Task.limit fibers
      fun make (i, s, l) = if i >= size then l else let val s = Concurrent.next s in make (i + 1, s, Concurrent.high (s, 0w10) :: l) end
      val input = make (0, 0w7, [])
      (* the first n, and the rest *)
      fun split (l, n) =
        let
          fun go (l, 0, first) = (List.rev first, l)
            | go (x :: r, n, first) = go (r, n - 1, x :: first)
            | go ([], _, first) = (List.rev first, [])
        in go (l, n, []) end
      fun merge (xs, ys) =
        let
          fun go ([], ys, l) = List.revAppend (l, ys)
            | go (xs, [], l) = List.revAppend (l, xs)
            | go (xs as x :: xr, ys as y :: yr, l) = if x <= y then go (xr, ys, x :: l) else go (xs, yr, y :: l)
        in go (xs, ys, []) end
      fun here (l, n) =
        if n <= 1 then l
        else
          let val h = n div 2 val (a, b) = split (l, h) val a = here (a, h)
          in merge (a, here (b, n - h)) end
      fun tasks (l, n) =
        if n <= Int.max (1, grain) then here (l, n)
        else let val h = n div 2 val (a, b) = split (l, h) in merge (Task.par (fn () => tasks (a, h), fn () => tasks (b, n - h))) end
      val output = tasks (input, size)
      fun sorted (x :: (r as y :: _)) = x <= y andalso sorted r | sorted _ = true
      val (sum, _) = List.foldl (fn (x, (s, i)) => ((s + x * (i mod 7 + 1)) mod Concurrent.modulus, i + 1)) (0, 0) output
    in
      "msort-list " ^ Int.toString size ^ ": sorted " ^ Bool.toString (sorted output) ^ " length "
      ^ Int.toString (List.length output) ^ " checksum " ^ Int.toString sum
    end
end
