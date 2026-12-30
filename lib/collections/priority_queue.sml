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

  fun siftUp (cmp, heap, i, v) =
    if i <= 0 then
      DynArray.update (heap, 0, v)
    else
      let
        val p = (i - 1) div 2
        val vp = DynArray.sub (heap, p)
      in
        if cmp (v, vp) = LESS then
          (DynArray.update (heap, i, vp);
           siftUp (cmp, heap, p, v))
        else
          DynArray.update (heap, i, v)
      end

  fun siftDown (cmp, heap, i, limit, v) =
    if i >= limit div 2 then
      DynArray.update (heap, i, v)
    else
      let
        val left = 2 * i + 1
        val vLeft = DynArray.sub (heap, left)
        val (smallest, vs) =
          if left < limit - 1 then
            let
              val right = left + 1
              val vRight = DynArray.sub (heap, right)
            in
              if cmp (vRight, vLeft) = LESS then (right, vRight)
              else (left, vLeft)
            end
          else
            (left, vLeft)
      in
        if cmp (vs, v) = LESS then
          (DynArray.update (heap, i, vs);
           siftDown (cmp, heap, smallest, limit, v))
        else
          DynArray.update (heap, i, v)
      end

  fun push ({cmp, heap} : 'a t, x) =
    let
      val i = DynArray.length heap
    in
      DynArray.push (heap, x);
      if i > 0 then
        let
          val p = (i - 1) div 2
          val vp = DynArray.sub (heap, p)
        in
          if cmp (x, vp) = LESS then
            (DynArray.update (heap, i, vp);
             siftUp (cmp, heap, p, x))
          else ()
        end
      else ()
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
              if n > 0 then siftDown (cmp, heap, 0, n, last) else ();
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
        siftDown (cmp, heap, 0, DynArray.length heap, x);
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
