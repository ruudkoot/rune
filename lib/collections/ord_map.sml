(* Persistent AVL ordered maps parameterized by a total key order.

   Implements: ORD_MAP *)
functor OrdMapFn (Key : ORD_KEY) :> ORD_MAP where type key = Key.ord_key =
struct
  type key = Key.ord_key

  (* E | T (height, size, left, key, value, right) *)
  datatype 'a map = E | T of int * int * 'a map * key * 'a * 'a map

  exception NotFound
  exception Unchanged

  val empty : 'a map = E

  fun isEmpty E = true
    | isEmpty _ = false

  fun height E = 0
    | height (T (h, _, _, _, _, _)) = h

  fun size E = 0
    | size (T (_, n, _, _, _, _)) = n

  fun singleton (k, v) = T (1, 1, E, k, v, E)

  fun mk (l, k, v, r) =
    let
      val hl = height l
      val hr = height r
      val h = (if hl > hr then hl else hr) + 1
      val n = size l + size r + 1
    in
      T (h, n, l, k, v, r)
    end

  fun bal (l, k, v, r) =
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
        T ((if hl > hr then hl else hr) + 1, size l + size r + 1, l, k, v, r)
    end

  fun removeMin (T (_, _, E, k, v, r)) = (k, v, r)
    | removeMin (T (_, _, l, k, v, r)) =
        let
          val (mk', mv, l') = removeMin l
        in
          (mk', mv, bal (l', k, v, r))
        end
    | removeMin E = raise NotFound

  fun removeMax (T (_, _, l, k, v, E)) = (k, v, l)
    | removeMax (T (_, _, l, k, v, r)) =
        let
          val (mk', mv, r') = removeMax r
        in
          (mk', mv, bal (l, k, v, r'))
        end
    | removeMax E = raise NotFound

  fun join (l, k, v, r) =
    let
      val hl = height l
      val hr = height r
    in
      if hl > hr + 1 then
        (case l of
           T (_, _, ll, lk, lv, lr) => bal (ll, lk, lv, join (lr, k, v, r))
         | E => mk (l, k, v, r))
      else if hr > hl + 1 then
        (case r of
           T (_, _, rl, rk, rv, rr) => bal (join (l, k, v, rl), rk, rv, rr)
         | E => mk (l, k, v, r))
      else
        mk (l, k, v, r)
    end

  fun join2 (E, r) = r
    | join2 (l, E) = l
    | join2 (l, r) =
        if height l > height r then
          let
            val (mk', mv, l') = removeMax l
          in
            join (l', mk', mv, r)
          end
        else
          let
            val (mk', mv, r') = removeMin r
          in
            join (l, mk', mv, r')
          end

  fun split (m, k) =
    let
      fun go E = (E, NONE, E)
        | go (T (_, _, l, k', v', r)) =
            (case Key.compare (k, k') of
               LESS =>
                 let
                   val (ll, found, lr) = go l
                 in
                   (ll, found, join (lr, k', v', r))
                 end
             | GREATER =>
                 let
                   val (rl, found, rr) = go r
                 in
                   (join (l, k', v', rl), found, rr)
                 end
             | EQUAL => (l, SOME v', r))
    in
      go m
    end

  fun insert (m, k, v) =
    let
      fun go E = T (1, 1, E, k, v, E)
        | go (T (h, n, l, k', v', r)) =
            (case Key.compare (k, k') of
               LESS => bal (go l, k', v', r)
             | GREATER => bal (l, k', v', go r)
             | EQUAL => T (h, n, l, k, v, r))
    in
      go m
    end

  fun insertWith f (m, k, v) =
    let
      fun go E = T (1, 1, E, k, v, E)
        | go (T (h, n, l, k', v', r)) =
            (case Key.compare (k, k') of
               LESS => bal (go l, k', v', r)
             | GREATER => bal (l, k', v', go r)
             | EQUAL => T (h, n, l, k', f (v', v), r))
    in
      go m
    end

  fun insertIfAbsent (m, k, v) =
    let
      fun go E = T (1, 1, E, k, v, E)
        | go (T (_, _, l, k', v', r)) =
            (case Key.compare (k, k') of
               LESS => bal (go l, k', v', r)
             | GREATER => bal (l, k', v', go r)
             | EQUAL => raise Unchanged)
    in
      go m handle Unchanged => m
    end

  fun find (m, k) =
    let
      fun go E = NONE
        | go (T (_, _, l, k', v, r)) =
            (case Key.compare (k, k') of
               LESS => go l
             | GREATER => go r
             | EQUAL => SOME v)
    in
      go m
    end

  fun lookup (m, k) =
    case find (m, k) of
      SOME v => v
    | NONE => raise NotFound

  fun member (m, k) =
    case find (m, k) of
      SOME _ => true
    | NONE => false

  fun remove (m, k) =
    let
      fun go E = raise Unchanged
        | go (T (_, _, l, k', v', r)) =
            (case Key.compare (k, k') of
               LESS => bal (go l, k', v', r)
             | GREATER => bal (l, k', v', go r)
             | EQUAL =>
                 (case (l, r) of
                    (E, _) => r
                  | (_, E) => l
                  | _ =>
                      let
                        val (mk', mv, r') = removeMin r
                      in
                        bal (l, mk', mv, r')
                      end))
    in
      go m handle Unchanged => m
    end

  fun minView E = NONE
    | minView t =
        let
          val (k, v, r) = removeMin t
        in
          SOME ((k, v), r)
        end

  fun maxView E = NONE
    | maxView t =
        let
          val (k, v, l) = removeMax t
        in
          SOME ((k, v), l)
        end

  fun firsti E = NONE
    | firsti (T (_, _, E, k, v, _)) = SOME (k, v)
    | firsti (T (_, _, l, _, _, _)) = firsti l

  fun lasti E = NONE
    | lasti (T (_, _, _, k, v, E)) = SOME (k, v)
    | lasti (T (_, _, _, _, _, r)) = lasti r

  fun firstNot p m =
    let
      fun go (E, best) = best
        | go (T (_, _, l, k, _, r), best) =
            if p k then go (r, best) else go (l, SOME k)
    in
      go (m, NONE)
    end

  fun lastWhere p m =
    let
      fun go (E, best) = best
        | go (T (_, _, l, k, _, r), best) =
            if p k then go (r, SOME k) else go (l, best)
    in
      go (m, NONE)
    end

  fun foldli f init m =
    let
      fun go (E, acc) = acc
        | go (T (_, _, l, k, v, r), acc) = go (r, f (k, v, go (l, acc)))
    in
      go (m, init)
    end

  fun foldri f init m =
    let
      fun go (E, acc) = acc
        | go (T (_, _, l, k, v, r), acc) = go (l, f (k, v, go (r, acc)))
    in
      go (m, init)
    end

  fun foldl f init m =
    let
      fun go (E, acc) = acc
        | go (T (_, _, l, _, v, r), acc) = go (r, f (v, go (l, acc)))
    in
      go (m, init)
    end

  fun foldr f init m =
    let
      fun go (E, acc) = acc
        | go (T (_, _, l, _, v, r), acc) = go (l, f (v, go (r, acc)))
    in
      go (m, init)
    end

  fun foldRange f init (lo, hi) m =
    if Key.compare (lo, hi) <> LESS then
      init
    else
      let
        fun go (E, acc) = acc
          | go (T (_, _, l, k, v, r), acc) =
              (case Key.compare (k, lo) of
                 LESS => go (r, acc)
               | EQUAL =>
                   if Key.compare (k, hi) = LESS then
                     go (r, f (k, v, acc))
                   else
                     acc
               | GREATER =>
                   let
                     val acc1 = go (l, acc)
                   in
                     if Key.compare (k, hi) = LESS then
                       go (r, f (k, v, acc1))
                     else
                       acc1
                   end)
      in
        go (m, init)
      end

  fun toList m = foldri (fn (k, v, acc) => (k, v) :: acc) [] m
  fun values m = foldr (fn (v, acc) => v :: acc) [] m
  fun keys m = foldri (fn (k, _, acc) => k :: acc) [] m

  fun app f m =
    let
      fun go E = ()
        | go (T (_, _, l, _, v, r)) = (go l; f v; go r)
    in
      go m
    end

  fun appi f m =
    let
      fun go E = ()
        | go (T (_, _, l, k, v, r)) = (go l; f (k, v); go r)
    in
      go m
    end

  fun map f m =
    let
      fun go E = E
        | go (T (h, n, l, k, v, r)) =
            let
              val l' = go l
              val v' = f v
              val r' = go r
            in
              T (h, n, l', k, v', r')
            end
    in
      go m
    end

  fun mapi f m =
    let
      fun go E = E
        | go (T (h, n, l, k, v, r)) =
            let
              val l' = go l
              val v' = f (k, v)
              val r' = go r
            in
              T (h, n, l', k, v', r')
            end
    in
      go m
    end

  fun mapKeep changes f m =
    let
      fun go E = E
        | go (t as T (h, n, l, k, v, r)) =
            let
              val c = changes ()
              val l' = go l
              val v' = f v
              val r' = go r
            in
              if changes () = c then t else T (h, n, l', k, v', r')
            end
    in
      go m
    end

  fun filteri p m =
    let
      fun go E = E
        | go (T (_, _, l, k, v, r)) =
            let
              val l' = go l
              val keep = p (k, v)
              val r' = go r
            in
              if keep then join (l', k, v, r') else join2 (l', r')
            end
    in
      go m
    end

  fun filter p m = filteri (fn (_, v) => p v) m

  fun unionWith f (m1, m2) =
    let
      fun go (E, t2) = t2
        | go (t1, E) = t1
        | go (t1 as T (h1, _, l1, k1, v1, r1), t2 as T (h2, _, l2, k2, v2, r2)) =
            if h1 >= h2 then
              let
                val (s2l, mv2, s2r) = split (t2, k1)
                val l' = go (l1, s2l)
                val v' = case mv2 of NONE => v1 | SOME v2' => f (v1, v2')
                val r' = go (r1, s2r)
              in
                join (l', k1, v', r')
              end
            else
              let
                val (s1l, mv1, s1r) = split (t1, k2)
                val l' = go (s1l, l2)
                val v' = case mv1 of NONE => v2 | SOME v1' => f (v1', v2)
                val r' = go (s1r, r2)
              in
                join (l', k2, v', r')
              end
    in
      go (m1, m2)
    end

  fun interWith f (m1, m2) =
    let
      fun go (E, _) = E
        | go (_, E) = E
        | go (t1 as T (h1, _, l1, k1, v1, r1), t2 as T (h2, _, l2, k2, v2, r2)) =
            if h1 >= h2 then
              let
                val (s2l, mv2, s2r) = split (t2, k1)
                val l' = go (l1, s2l)
              in
                case mv2 of
                  NONE => join2 (l', go (r1, s2r))
                | SOME v2' =>
                    let
                      val v' = f (v1, v2')
                      val r' = go (r1, s2r)
                    in
                      join (l', k1, v', r')
                    end
              end
            else
              let
                val (s1l, mv1, s1r) = split (t1, k2)
                val l' = go (s1l, l2)
              in
                case mv1 of
                  NONE => join2 (l', go (s1r, r2))
                | SOME v1' =>
                    let
                      val v' = f (v1', v2)
                      val r' = go (s1r, r2)
                    in
                      join (l', k2, v', r')
                    end
              end
    in
      go (m1, m2)
    end

  fun diff (m1, m2) =
    let
      fun go (E, _) = E
        | go (t1, E) = t1
        | go (t1, T (_, _, l2, k2, _, r2)) =
            let
              val (s1l, _, s1r) = split (t1, k2)
            in
              join2 (go (s1l, l2), go (s1r, r2))
            end
    in
      go (m1, m2)
    end

  fun fromList kvs =
    List.foldl (fn ((k, v), acc) => insert (acc, k, v)) E kvs

  fun pushLeft (E, stk) = stk
    | pushLeft (T (_, _, l, k, v, r), stk) = pushLeft (l, (k, v, r) :: stk)

  fun equal eqV (m1, m2) =
    if size m1 <> size m2 then false
    else
      let
        fun go ([], []) = true
          | go ((k1, v1, r1) :: s1, (k2, v2, r2) :: s2) =
              Key.compare (k1, k2) = EQUAL andalso eqV (v1, v2)
              andalso go (pushLeft (r1, s1), pushLeft (r2, s2))
          | go _ = false
      in
        go (pushLeft (m1, []), pushLeft (m2, []))
      end

  fun collate cmpV (m1, m2) =
    let
      fun go ([], []) = EQUAL
        | go ([], _ :: _) = LESS
        | go (_ :: _, []) = GREATER
        | go ((k1, v1, r1) :: s1, (k2, v2, r2) :: s2) =
            (case Key.compare (k1, k2) of
               EQUAL =>
                 (case cmpV (v1, v2) of
                    EQUAL => go (pushLeft (r1, s1), pushLeft (r2, s2))
                  | ord => ord)
             | ord => ord)
    in
      go (pushLeft (m1, []), pushLeft (m2, []))
    end

  fun exists p m =
    let
      fun go E = false
        | go (T (_, _, l, _, v, r)) = go l orelse p v orelse go r
    in
      go m
    end

  fun all p m =
    let
      fun go E = true
        | go (T (_, _, l, _, v, r)) = go l andalso p v andalso go r
    in
      go m
    end
end

(* Ordered maps keyed by `string`.

   Implements: ORD_MAP where type key = string *)
structure StringMap :> ORD_MAP where type key = string =
  OrdMapFn (struct type ord_key = string val compare = String.compare end)

(* Ordered maps keyed by `int`.

   Implements: ORD_MAP where type key = int *)
structure IntMap :> ORD_MAP where type key = int =
  OrdMapFn (struct type ord_key = int val compare = Int.compare end)
