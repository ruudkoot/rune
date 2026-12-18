(* Mutable dynamically resizing binary min-heap priority queue.

   Implements: PRIORITY_QUEUE *)
structure PriorityQueue :> PRIORITY_QUEUE =
struct
  type 'a t = {cmp : 'a * 'a -> order, heap : 'a DynArray.t}

  fun new cmp = {cmp = cmp, heap = DynArray.fromList []}

  fun size ({heap, ...} : 'a t) = DynArray.length heap

  fun isEmpty ({heap, ...} : 'a t) = DynArray.isEmpty heap

  fun peek ({heap, ...} : 'a t) =
    if DynArray.isEmpty heap then NONE
    else SOME (DynArray.sub (heap, 0))

  fun siftUp (cmp, heap, i) =
    if i <= 0 then ()
    else
      let
        val p = (i - 1) div 2
        val vi = DynArray.sub (heap, i)
        val vp = DynArray.sub (heap, p)
      in
        if cmp (vi, vp) = LESS then
          (DynArray.update (heap, i, vp);
           DynArray.update (heap, p, vi);
           siftUp (cmp, heap, p))
        else ()
      end

  fun siftDown (cmp, heap, i, limit) =
    let
      val left = 2 * i + 1
    in
      if left >= limit then ()
      else
        let
          val right = left + 1
          val smallest =
            if right < limit andalso cmp (DynArray.sub (heap, right), DynArray.sub (heap, left)) = LESS then
              right
            else
              left
          val vi = DynArray.sub (heap, i)
          val vs = DynArray.sub (heap, smallest)
        in
          if cmp (vs, vi) = LESS then
            (DynArray.update (heap, i, vs);
             DynArray.update (heap, smallest, vi);
             siftDown (cmp, heap, smallest, limit))
          else ()
        end
    end

  fun push ({cmp, heap} : 'a t, x) =
    let
      val i = DynArray.length heap
    in
      DynArray.push (heap, x);
      siftUp (cmp, heap, i)
    end

  fun pop ({cmp, heap} : 'a t) =
    if DynArray.isEmpty heap then NONE
    else
      let
        val top = DynArray.sub (heap, 0)
      in
        case DynArray.pop heap of
          NONE => NONE
        | SOME last =>
            let
              val n = DynArray.length heap
            in
              if n > 0 then
                (DynArray.update (heap, 0, last);
                 siftDown (cmp, heap, 0, n))
              else ();
              SOME top
            end
      end

  fun replaceTop ({cmp, heap} : 'a t, x) =
    if DynArray.isEmpty heap then
      (DynArray.push (heap, x); NONE)
    else
      let
        val top = DynArray.sub (heap, 0)
      in
        DynArray.update (heap, 0, x);
        siftDown (cmp, heap, 0, DynArray.length heap);
        SOME top
      end

  fun clear ({heap, ...} : 'a t) = DynArray.clear heap

  fun toSortedList q =
    let
      fun go acc =
        case pop q of
          NONE => List.rev acc
        | SOME x => go (x :: acc)
    in
      go []
    end
end
