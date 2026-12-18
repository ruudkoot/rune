(* Persistent AVL ordered sets parameterized by a total element order.

   Implements: ORD_SET *)
functor OrdSetFn (Key : ORD_KEY) :> ORD_SET where type item = Key.ord_key =
struct
  type item = Key.ord_key

  (* E | T (height, size, left, item, right) *)
  datatype set = E | T of int * int * set * item * set

  exception EmptySet
  exception Unchanged

  val empty : set = E

  fun isEmpty E = true
    | isEmpty _ = false

  fun height E = 0
    | height (T (h, _, _, _, _)) = h

  fun size E = 0
    | size (T (_, n, _, _, _)) = n

  fun singleton x = T (1, 1, E, x, E)

  fun mk (l, x, r) =
    let
      val hl = height l
      val hr = height r
      val h = (if hl > hr then hl else hr) + 1
      val n = size l + size r + 1
    in
      T (h, n, l, x, r)
    end

  fun bal (l, x, r) =
    let
      val hl = height l
      val hr = height r
    in
      if hl > hr + 1 then
        (case l of
           T (_, _, ll, lx, lr) =>
             if height ll >= height lr then
               mk (ll, lx, mk (lr, x, r))
             else
               (case lr of
                  T (_, _, lrl, lrx, lrr) =>
                    mk (mk (ll, lx, lrl), lrx, mk (lrr, x, r))
                | E => mk (l, x, r))
         | E => mk (l, x, r))
      else if hr > hl + 1 then
        (case r of
           T (_, _, rl, rx, rr) =>
             if height rr >= height rl then
               mk (mk (l, x, rl), rx, rr)
             else
               (case rl of
                  T (_, _, rll, rlx, rlr) =>
                    mk (mk (l, x, rll), rlx, mk (rlr, rx, rr))
                | E => mk (l, x, r))
         | E => mk (l, x, r))
      else
        T ((if hl > hr then hl else hr) + 1, size l + size r + 1, l, x, r)
    end

  fun removeMin (T (_, _, E, x, r)) = (x, r)
    | removeMin (T (_, _, l, x, r)) =
        let
          val (mx, l') = removeMin l
        in
          (mx, bal (l', x, r))
        end
    | removeMin E = raise EmptySet

  fun removeMax (T (_, _, l, x, E)) = (x, l)
    | removeMax (T (_, _, l, x, r)) =
        let
          val (mx, r') = removeMax r
        in
          (mx, bal (l, x, r'))
        end
    | removeMax E = raise EmptySet

  fun join (l, x, r) =
    let
      val hl = height l
      val hr = height r
    in
      if hl > hr + 1 then
        (case l of
           T (_, _, ll, lx, lr) => bal (ll, lx, join (lr, x, r))
         | E => mk (l, x, r))
      else if hr > hl + 1 then
        (case r of
           T (_, _, rl, rx, rr) => bal (join (l, x, rl), rx, rr)
         | E => mk (l, x, r))
      else
        mk (l, x, r)
    end

  fun join2 (E, r) = r
    | join2 (l, E) = l
    | join2 (l, r) =
        if height l > height r then
          let
            val (mx, l') = removeMax l
          in
            join (l', mx, r)
          end
        else
          let
            val (mx, r') = removeMin r
          in
            join (l, mx, r')
          end

  fun split (s, x) =
    let
      fun go E = (E, false, E)
        | go (T (_, _, l, x', r)) =
            (case Key.compare (x, x') of
               LESS =>
                 let
                   val (ll, found, lr) = go l
                 in
                   (ll, found, join (lr, x', r))
                 end
             | GREATER =>
                 let
                   val (rl, found, rr) = go r
                 in
                   (join (l, x', rl), found, rr)
                 end
             | EQUAL => (l, true, r))
    in
      go s
    end

  fun add (s, x) =
    let
      fun go E = T (1, 1, E, x, E)
        | go (T (_, _, l, x', r)) =
            (case Key.compare (x, x') of
               LESS => bal (go l, x', r)
             | GREATER => bal (l, x', go r)
             | EQUAL => raise Unchanged)
    in
      go s handle Unchanged => s
    end

  fun member (s, x) =
    let
      fun go E = false
        | go (T (_, _, l, x', r)) =
            (case Key.compare (x, x') of
               LESS => go l
             | GREATER => go r
             | EQUAL => true)
    in
      go s
    end

  fun remove (s, x) =
    let
      fun go E = raise Unchanged
        | go (T (_, _, l, x', r)) =
            (case Key.compare (x, x') of
               LESS => bal (go l, x', r)
             | GREATER => bal (l, x', go r)
             | EQUAL =>
                 (case (l, r) of
                    (E, _) => r
                  | (_, E) => l
                  | _ =>
                      let
                        val (mx, r') = removeMin r
                      in
                        bal (l, mx, r')
                      end))
    in
      go s handle Unchanged => s
    end

  fun minView E = NONE
    | minView s = SOME (removeMin s)

  fun maxView E = NONE
    | maxView s = SOME (removeMax s)

  fun first E = NONE
    | first (T (_, _, E, x, _)) = SOME x
    | first (T (_, _, l, _, _)) = first l

  fun last E = NONE
    | last (T (_, _, _, x, E)) = SOME x
    | last (T (_, _, _, _, r)) = last r

  fun union (s1, s2) =
    let
      fun go (E, t2) = t2
        | go (t1, E) = t1
        | go (t1 as T (h1, _, l1, x1, r1), t2 as T (h2, _, l2, x2, r2)) =
            if h1 >= h2 then
              let
                val (s2l, _, s2r) = split (t2, x1)
              in
                join (go (l1, s2l), x1, go (r1, s2r))
              end
            else
              let
                val (s1l, _, s1r) = split (t1, x2)
              in
                join (go (s1l, l2), x2, go (s1r, r2))
              end
    in
      go (s1, s2)
    end

  fun intersection (s1, s2) =
    let
      fun go (E, _) = E
        | go (_, E) = E
        | go (t1 as T (h1, _, l1, x1, r1), t2 as T (h2, _, l2, x2, r2)) =
            if h1 >= h2 then
              let
                val (s2l, found, s2r) = split (t2, x1)
                val l' = go (l1, s2l)
                val r' = go (r1, s2r)
              in
                if found then join (l', x1, r') else join2 (l', r')
              end
            else
              let
                val (s1l, found, s1r) = split (t1, x2)
                val l' = go (s1l, l2)
                val r' = go (s1r, r2)
              in
                if found then join (l', x2, r') else join2 (l', r')
              end
    in
      go (s1, s2)
    end

  fun difference (s1, s2) =
    let
      fun go (E, _) = E
        | go (t1, E) = t1
        | go (t1, T (_, _, l2, x2, r2)) =
            let
              val (s1l, _, s1r) = split (t1, x2)
            in
              join2 (go (s1l, l2), go (s1r, r2))
            end
    in
      go (s1, s2)
    end

  fun isSubset (s1, s2) =
    let
      fun go (E, _) = true
        | go (_, E) = false
        | go (T (_, n1, l1, x1, r1), t2 as T (_, n2, _, _, _)) =
            if n1 > n2 then
              false
            else
              let
                val (s2l, found, s2r) = split (t2, x1)
              in
                found andalso go (l1, s2l) andalso go (r1, s2r)
              end
    in
      go (s1, s2)
    end

  fun foldl f init s =
    let
      fun go (E, acc) = acc
        | go (T (_, _, l, x, r), acc) = go (r, f (x, go (l, acc)))
    in
      go (s, init)
    end

  fun foldr f init s =
    let
      fun go (E, acc) = acc
        | go (T (_, _, l, x, r), acc) = go (l, f (x, go (r, acc)))
    in
      go (s, init)
    end

  fun app f s =
    let
      fun go E = ()
        | go (T (_, _, l, x, r)) = (go l; f x; go r)
    in
      go s
    end

  fun filter p s =
    let
      fun go E = E
        | go (T (_, _, l, x, r)) =
            let
              val l' = go l
              val keep = p x
              val r' = go r
            in
              if keep then join (l', x, r') else join2 (l', r')
            end
    in
      go s
    end

  fun toList s = foldr (fn (x, acc) => x :: acc) [] s

  fun fromList xs = List.foldl (fn (x, acc) => add (acc, x)) E xs

  fun pushLeft (E, stk) = stk
    | pushLeft (T (_, _, l, x, r), stk) = pushLeft (l, (x, r) :: stk)

  fun equal (s1, s2) =
    if size s1 <> size s2 then false
    else
      let
        fun go ([], []) = true
          | go ((x1, r1) :: k1, (x2, r2) :: k2) =
              Key.compare (x1, x2) = EQUAL
              andalso go (pushLeft (r1, k1), pushLeft (r2, k2))
          | go _ = false
      in
        go (pushLeft (s1, []), pushLeft (s2, []))
      end

  fun compare (s1, s2) =
    let
      fun go ([], []) = EQUAL
        | go ([], _ :: _) = LESS
        | go (_ :: _, []) = GREATER
        | go ((x1, r1) :: k1, (x2, r2) :: k2) =
            (case Key.compare (x1, x2) of
               EQUAL => go (pushLeft (r1, k1), pushLeft (r2, k2))
             | ord => ord)
    in
      go (pushLeft (s1, []), pushLeft (s2, []))
    end

  fun disjoint (s1, s2) =
    let
      fun go ([], _) = true
        | go (_, []) = true
        | go (stk1 as (x1, r1) :: k1, stk2 as (x2, r2) :: k2) =
            (case Key.compare (x1, x2) of
               EQUAL => false
             | LESS => go (pushLeft (r1, k1), stk2)
             | GREATER => go (stk1, pushLeft (r2, k2)))
    in
      go (pushLeft (s1, []), pushLeft (s2, []))
    end

  fun exists p s =
    let
      fun go E = false
        | go (T (_, _, l, x, r)) = go l orelse p x orelse go r
    in
      go s
    end

  fun all p s =
    let
      fun go E = true
        | go (T (_, _, l, x, r)) = go l andalso p x andalso go r
    in
      go s
    end
end

(* Ordered sets of `string` values.

   Implements: ORD_SET where type item = string *)
structure StringSet :> ORD_SET where type item = string =
  OrdSetFn (struct type ord_key = string val compare = String.compare end)

(* Ordered sets of `int` values.

   Implements: ORD_SET where type item = int *)
structure IntSet :> ORD_SET where type item = int =
  OrdSetFn (struct type ord_key = int val compare = Int.compare end)
