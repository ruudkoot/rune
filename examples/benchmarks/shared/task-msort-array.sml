(* Fork and join: a merge sort of SIZE ints in one array, the two halves in two
   tasks above GRAIN elements, with a second array as the room to merge in.
   Tasks share both arrays, each writing its own slice: stores of ints into old
   arrays from many tasks. *)
structure Program =
struct
  fun run (fibers, grain, size) =
    let
      val () = Task.limit fibers
      val a = Array.array (size, 0)
      val room = Array.array (size, 0)
      fun fill (i, s) =
        if i >= size then ()
        else let val s = Concurrent.next s in Array.update (a, i, Concurrent.high (s, 0w10)); fill (i + 1, s) end
      val () = fill (0, 0w42)
      (* a[lo, hi), by insertion *)
      fun insertion (lo, hi) =
        let
          fun put (j, x) =
            if j > lo andalso Array.sub (a, j - 1) > x then (Array.update (a, j, Array.sub (a, j - 1)); put (j - 1, x))
            else Array.update (a, j, x)
        in Concurrent.upto (lo + 1, hi, fn i => put (i, Array.sub (a, i))) end
      (* a[lo, mid) and a[mid, hi), each sorted, through the room *)
      fun merge (lo, mid, hi) =
        let
          fun go (i, j, k) =
            if i < mid andalso (j >= hi orelse Array.sub (a, i) <= Array.sub (a, j)) then
              (Array.update (room, k, Array.sub (a, i)); go (i + 1, j, k + 1))
            else if j < hi then (Array.update (room, k, Array.sub (a, j)); go (i, j + 1, k + 1))
            else ()
          fun back k = if k >= hi then () else (Array.update (a, k, Array.sub (room, k)); back (k + 1))
        in go (lo, mid, lo); back lo end
      fun here (lo, hi) =
        if hi - lo <= 16 then insertion (lo, hi)
        else let val mid = lo + (hi - lo) div 2 in here (lo, mid); here (mid, hi); merge (lo, mid, hi) end
      fun tasks (lo, hi) =
        if hi - lo <= Int.max (1, grain) then here (lo, hi)
        else
          let val mid = lo + (hi - lo) div 2
          in ignore (Task.par (fn () => tasks (lo, mid), fn () => tasks (mid, hi))); merge (lo, mid, hi) end
      val () = tasks (0, size)
      fun sorted i = i >= size orelse (Array.sub (a, i - 1) <= Array.sub (a, i) andalso sorted (i + 1))
      val sum = Array.foldli (fn (i, x, s) => (s + x * (i mod 7 + 1)) mod Concurrent.modulus) 0 a
    in "msort-array " ^ Int.toString size ^ ": sorted " ^ Bool.toString (sorted 1) ^ " checksum " ^ Int.toString sum end
end
