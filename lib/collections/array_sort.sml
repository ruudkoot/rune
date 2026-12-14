(* Stable bottom-up mergesort and zero-extra-allocation in-place introsort/heapsort for arrays.

   Implements: ARRAY_SORT *)
structure ArraySort :> ARRAY_SORT =
struct
  val insertionCutoff : int = 16

  fun swap (arr, i, j) =
    let
      val tmp = Array.sub (arr, i)
    in
      Array.update (arr, i, Array.sub (arr, j));
      Array.update (arr, j, tmp)
    end

  (* Stable in-place insertion sort over arr[l .. r - 1]. *)
  fun insertionSortSlice (cmp, arr, l, r) =
    let
      fun shift (j, key) =
        if j < l then
          Array.update (arr, l, key)
        else
          let
            val cur = Array.sub (arr, j)
          in
            if cmp (cur, key) = GREATER then
              (Array.update (arr, j + 1, cur); shift (j - 1, key))
            else
              Array.update (arr, j + 1, key)
          end
      fun outer i =
        if i >= r then ()
        else (shift (i - 1, Array.sub (arr, i)); outer (i + 1))
    in
      outer (l + 1)
    end

  fun checkSlice (arr, lo, len) =
    if lo < 0 orelse len < 0 orelse len > Array.length arr - lo then
      raise Subscript
    else
      ()

  fun mergeRun (cmp, src, srcBase, dst, dstBase, i, mid, r) =
    if mid >= r orelse cmp (Array.sub (src, srcBase + mid - 1), Array.sub (src, srcBase + mid)) <> GREATER then
      ArraySlice.copy
        {src = ArraySlice.slice (src, srcBase + i, SOME (r - i)), dst = dst, di = dstBase + i}
    else
      let
        fun go (p, q, out) =
          if p >= mid then
            ArraySlice.copy
              {src = ArraySlice.slice (src, srcBase + q, SOME (r - q)), dst = dst, di = dstBase + out}
          else if q >= r then
            ArraySlice.copy
              {src = ArraySlice.slice (src, srcBase + p, SOME (mid - p)), dst = dst, di = dstBase + out}
          else
            let
              val lv = Array.sub (src, srcBase + p)
              val rv = Array.sub (src, srcBase + q)
            in
              if cmp (lv, rv) = GREATER then
                (Array.update (dst, dstBase + out, rv); go (p, q + 1, out + 1))
              else
                (Array.update (dst, dstBase + out, lv); go (p + 1, q, out + 1))
            end
      in
        go (i, mid, i)
      end

  fun sortSlice cmp (arr, lo, len) =
    let
      val () = checkSlice (arr, lo, len)
    in
      if len <= 1 then
        ()
      else if len <= insertionCutoff then
        insertionSortSlice (cmp, arr, lo, lo + len)
      else
        let
          val aux = Array.array (len, Array.sub (arr, lo))
          fun sortBlocks i =
            if i >= len then ()
            else
              let
                val endIdx = Int.min (i + insertionCutoff, len)
              in
                insertionSortSlice (cmp, arr, lo + i, lo + endIdx);
                sortBlocks endIdx
              end
          fun mergePasses (width, fromArr) =
            if width >= len then
              if fromArr then ()
              else
                ArraySlice.copy
                  {src = ArraySlice.slice (aux, 0, SOME len), dst = arr, di = lo}
            else
              let
                val (src, srcBase, dst, dstBase) =
                  if fromArr then (arr, lo, aux, 0) else (aux, 0, arr, lo)
                fun pass i =
                  if i >= len then ()
                  else
                    let
                      val mid = if width > len - i then len else i + width
                      val r = if width > len - mid then len else mid + width
                    in
                      mergeRun (cmp, src, srcBase, dst, dstBase, i, mid, r);
                      pass r
                    end
                val nextWidth = if width > len - width then len else width * 2
              in
                pass 0;
                mergePasses (nextWidth, not fromArr)
              end
        in
          sortBlocks 0;
          mergePasses (insertionCutoff, true)
        end
    end

  fun sort cmp arr = sortSlice cmp (arr, 0, Array.length arr)

  (* Zero-extra-allocation in-place heapsort over arr[base .. base + count - 1]. *)
  fun heapsortSlice (cmp, arr, base, count) =
    if count <= 1 then
      ()
    else
      let
        fun siftDown (root, limit) =
          let
            val left = 2 * root + 1
          in
            if left >= limit then
              ()
            else
              let
                val right = left + 1
                val child =
                  if right < limit
                     andalso cmp (Array.sub (arr, base + left), Array.sub (arr, base + right)) = LESS
                  then right
                  else left
              in
                if cmp (Array.sub (arr, base + root), Array.sub (arr, base + child)) = LESS then
                  (swap (arr, base + root, base + child); siftDown (child, limit))
                else
                  ()
              end
          end
        fun build i =
          if i < 0 then ()
          else (siftDown (i, count); build (i - 1))
        fun drain endIdx =
          if endIdx <= 0 then ()
          else (swap (arr, base, base + endIdx); siftDown (0, endIdx); drain (endIdx - 1))
      in
        build (count div 2 - 1);
        drain (count - 1)
      end

  fun floorLog2 n =
    let
      fun go (m, acc) = if m <= 1 then acc else go (m div 2, acc + 1)
    in
      go (n, 0)
    end

  fun sortSliceInPlace cmp (arr, lo, len) =
    let
      val () = checkSlice (arr, lo, len)
      fun scanLeft (last, pivot, i) =
        if i < last andalso cmp (Array.sub (arr, i), pivot) = LESS then
          scanLeft (last, pivot, i + 1)
        else i
      fun scanRight (l, pivot, j) =
        if j > l andalso cmp (Array.sub (arr, j), pivot) = GREATER then
          scanRight (l, pivot, j - 1)
        else j
      fun partition (l, last, pivot, i, j) =
        let
          val i' = scanLeft (last, pivot, i + 1)
          val j' = scanRight (l, pivot, j - 1)
        in
          if i' >= j' then j'
          else (swap (arr, i', j'); partition (l, last, pivot, i', j'))
        end
      fun introsort (l, r, depth) =
        let
          val count = r - l
        in
          if count <= 1 then
            ()
          else if count <= insertionCutoff then
            insertionSortSlice (cmp, arr, l, r)
          else if depth <= 0 then
            heapsortSlice (cmp, arr, l, count)
          else
            let
              val mid = l + count div 2
              val last = r - 1
              val () =
                if cmp (Array.sub (arr, mid), Array.sub (arr, l)) = LESS then
                  swap (arr, l, mid)
                else ()
              val () =
                if cmp (Array.sub (arr, last), Array.sub (arr, l)) = LESS then
                  swap (arr, l, last)
                else ()
              val () =
                if cmp (Array.sub (arr, last), Array.sub (arr, mid)) = LESS then
                  swap (arr, mid, last)
                else ()
              val pivot = Array.sub (arr, mid)
              val split = partition (l, last, pivot, l, last) + 1
            in
              if split <= l orelse split >= r then
                heapsortSlice (cmp, arr, l, count)
              else if split - l < r - split then
                (introsort (l, split, depth - 1); introsort (split, r, depth - 1))
              else
                (introsort (split, r, depth - 1); introsort (l, split, depth - 1))
            end
        end
    in
      if len <= 1 then ()
      else introsort (lo, lo + len, 2 * floorLog2 len)
    end

  fun sortInPlace cmp arr = sortSliceInPlace cmp (arr, 0, Array.length arr)

  fun isSorted cmp arr =
    let
      val n = Array.length arr
      fun go i =
        if i + 1 >= n then true
        else cmp (Array.sub (arr, i), Array.sub (arr, i + 1)) <> GREATER andalso go (i + 1)
    in
      go 0
    end
end
