(* Stable sorting and deduplication for immutable vectors.

   Implements: VECTOR_SORT *)
structure VectorSort :> VECTOR_SORT =
struct
  fun isSorted cmp v =
    let
      val n = Vector.length v
      fun go i =
        if i + 1 >= n then true
        else cmp (Vector.sub (v, i), Vector.sub (v, i + 1)) <> GREATER andalso go (i + 1)
    in
      go 0
    end

  fun sort cmp v =
    let
      val n = Vector.length v
    in
      if n <= 1 orelse isSorted cmp v then
        v
      else
        let
          val arr = Array.tabulate (n, fn i => Vector.sub (v, i))
        in
          ArraySort.sort cmp arr;
          Array.vector arr
        end
    end

  fun sortUnique cmp v =
    let
      val n = Vector.length v
    in
      if n <= 1 then
        v
      else
        let
          val arr = Array.tabulate (n, fn i => Vector.sub (v, i))
          val () = ArraySort.sort cmp arr
          fun compact (i, w) =
            if i >= n then w
            else
              let
                val x = Array.sub (arr, i)
              in
                if cmp (Array.sub (arr, w - 1), x) = EQUAL then
                  compact (i + 1, w)
                else
                  (if w <> i then Array.update (arr, w, x) else ();
                   compact (i + 1, w + 1))
              end
          val uniqueLen = compact (1, 1)
        in
          if uniqueLen = n then Array.vector arr
          else ArraySlice.vector (ArraySlice.slice (arr, 0, SOME uniqueLen))
        end
    end
end
