(* Internal persistent AVL ordered maps parameterized by explicit
   comparators and range predicates, shared by `RelOltp`, `KRelFn`, and `RelIvm`. *)
structure RelAvl =
struct
  datatype ('k, 'v) tree =
      E
    | T of int * int * ('k, 'v) tree * 'k * 'v * ('k, 'v) tree

  val empty : ('k, 'v) tree = E

  fun isEmpty E = true
    | isEmpty _ = false

  fun height E = 0
    | height (T (h, _, _, _, _, _)) = h

  fun size E = 0
    | size (T (_, n, _, _, _, _)) = n

  fun mk (l : ('k, 'v) tree, k : 'k, v : 'v, r : ('k, 'v) tree) : ('k, 'v) tree =
    let
      val hl = height l
      val hr = height r
      val h = (if hl > hr then hl else hr) + 1
      val n = size l + size r + 1
    in
      T (h, n, l, k, v, r)
    end

  fun bal (l : ('k, 'v) tree, k : 'k, v : 'v, r : ('k, 'v) tree) : ('k, 'v) tree =
    let
      val hl = height l
      val hr = height r
    in
      if hl > hr + 1 then
        (case l of
           T (_, _, ll, lk, lv, lr) =>
             if height ll >= height lr then
               mk (ll, lk, lv, mk (lr, k, v, r))
             else
               (case lr of
                  T (_, _, lrl, lrk, lrv, lrr) =>
                    mk (mk (ll, lk, lv, lrl), lrk, lrv, mk (lrr, k, v, r))
                | E => mk (l, k, v, r))
         | E => mk (l, k, v, r))
      else if hr > hl + 1 then
        (case r of
           T (_, _, rl, rk, rv, rr) =>
             if height rr >= height rl then
               mk (mk (l, k, v, rl), rk, rv, rr)
             else
               (case rl of
                  T (_, _, rll, rlk, rlv, rlr) =>
                    mk (mk (l, k, v, rll), rlk, rlv, mk (rlr, rk, rv, rr))
                | E => mk (l, k, v, r))
         | E => mk (l, k, v, r))
      else
        mk (l, k, v, r)
    end

  fun minView (t : ('k, 'v) tree) : ('k * 'v) * ('k, 'v) tree =
    case t of
      E => raise Subscript
    | T (_, _, E, k, v, r) => ((k, v), r)
    | T (_, _, l, k, v, r) =>
        let val (kv, l') = minView l
        in (kv, bal (l', k, v, r)) end

  fun joinPair (l : ('k, 'v) tree, r : ('k, 'v) tree) : ('k, 'v) tree =
    case (l, r) of
      (E, _) => r
    | (_, E) => l
    | _ =>
        let val ((rk, rv), r') = minView r
        in bal (l, rk, rv, r') end

  fun find (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k) : 'v option =
    let
      fun go E = NONE
        | go (T (_, _, l, tk, tv, r)) =
            case cmp (k, tk) of
              LESS => go l
            | GREATER => go r
            | EQUAL => SOME tv
    in
      go t
    end

  fun alter (cmp : 'k * 'k -> order) (f : 'v option -> 'v option)
            (t : ('k, 'v) tree, k : 'k) : ('k, 'v) tree =
    let
      fun go E =
            (case f NONE of
               NONE => E
             | SOME v => T (1, 1, E, k, v, E))
        | go (T (h, n, l, tk, tv, r)) =
            case cmp (k, tk) of
              LESS => bal (go l, tk, tv, r)
            | GREATER => bal (l, tk, tv, go r)
            | EQUAL =>
                (case f (SOME tv) of
                   NONE => joinPair (l, r)
                 | SOME v' => T (h, n, l, tk, v', r))
    in
      go t
    end

  fun insert (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k, v : 'v) : ('k, 'v) tree =
    alter cmp (fn _ => SOME v) (t, k)

  fun insertDelta (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k, v : 'v) : ('k, 'v) tree * int =
    let
      val n0 = size t
      val t' = insert cmp (t, k, v)
    in
      (t', size t' - n0)
    end

  fun remove (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k) : ('k, 'v) tree =
    alter cmp (fn _ => NONE) (t, k)

  fun foldl (f : 'k * 'v * 'acc -> 'acc) (acc : 'acc) (t : ('k, 'v) tree) : 'acc =
    case t of
      E => acc
    | T (_, _, l, k, v, r) =>
        let
          val acc1 = foldl f acc l
          val acc2 = f (k, v, acc1)
        in
          foldl f acc2 r
        end

  fun foldr (f : 'k * 'v * 'acc -> 'acc) (acc : 'acc) (t : ('k, 'v) tree) : 'acc =
    case t of
      E => acc
    | T (_, _, l, k, v, r) =>
        let
          val acc1 = foldr f acc r
          val acc2 = f (k, v, acc1)
        in
          foldr f acc2 l
        end

  fun appInOrder (f : 'k * 'v -> unit) (t : ('k, 'v) tree) : unit =
    case t of
      E => ()
    | T (_, _, l, k, v, r) =>
        (appInOrder f l; f (k, v); appInOrder f r)

  fun toAscList (t : ('k, 'v) tree) : ('k * 'v) list =
    foldr (fn (k, v, acc) => (k, v) :: acc) [] t

  fun fromSortedArray (arr : ('k * 'v) array, lo : int, hi : int) : ('k, 'v) tree =
    if lo >= hi then E
    else
      let
        val mid = lo + (hi - lo) div 2
        val (k, v) = Array.sub (arr, mid)
        val l = fromSortedArray (arr, lo, mid)
        val r = fromSortedArray (arr, mid + 1, hi)
      in
        mk (l, k, v, r)
      end

  fun fromSortedList (xs : ('k * 'v) list) : ('k, 'v) tree =
    if List.null xs then E
    else
      let val arr = Array.fromList xs
      in fromSortedArray (arr, 0, Array.length arr) end

  fun mapFilter (f : 'k * 'v -> 'w option) (t : ('k, 'v) tree) : ('k, 'w) tree =
    let
      val kept =
        foldr (fn (k, v, acc) =>
          case f (k, v) of
            NONE => acc
          | SOME w => (k, w) :: acc) [] t
    in
      fromSortedList kept
    end

  fun foldrRange (goRight : 'k -> bool, inRange : 'k -> bool, goLeft : 'k -> bool)
                 (f : 'k * 'v * 'acc -> 'acc) (acc : 'acc) (t : ('k, 'v) tree) : 'acc =
    let
      fun go (E, a) = a
        | go (T (_, _, l, k, v, r), a) =
            let
              val a1 = if goRight k then go (r, a) else a
              val a2 = if inRange k then f (k, v, a1) else a1
            in
              if goLeft k then go (l, a2) else a2
            end
    in
      go (t, acc)
    end

  fun unionWith (cmp : 'k * 'k -> order) (combine : 'v * 'v -> 'v option)
                (t1 : ('k, 'v) tree, t2 : ('k, 'v) tree) : ('k, 'v) tree =
    let
      val n1 = size t1
      val n2 = size t2
    in
      if n1 = 0 then t2
      else if n2 = 0 then t1
      else if n2 * 4 <= n1 then
        foldl (fn (k, v2, acc) =>
          alter cmp (fn NONE => SOME v2 | SOME v1 => combine (v1, v2)) (acc, k)) t1 t2
      else if n1 * 4 <= n2 then
        foldl (fn (k, v1, acc) =>
          alter cmp (fn NONE => SOME v1 | SOME v2 => combine (v1, v2)) (acc, k)) t2 t1
      else
        let
          val l1 = toAscList t1
          val l2 = toAscList t2
          fun merge ([], ys, acc) = List.revAppend (acc, ys)
            | merge (xs, [], acc) = List.revAppend (acc, xs)
            | merge (xs as (kx, vx) :: xr, ys as (ky, vy) :: yr, acc) =
                case cmp (kx, ky) of
                  LESS => merge (xr, ys, (kx, vx) :: acc)
                | GREATER => merge (xs, yr, (ky, vy) :: acc)
                | EQUAL =>
                    (case combine (vx, vy) of
                       NONE => merge (xr, yr, acc)
                     | SOME v => merge (xr, yr, (kx, v) :: acc))
        in
          fromSortedList (merge (l1, l2, []))
        end
    end
end
