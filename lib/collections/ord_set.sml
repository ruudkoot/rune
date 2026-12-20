(* Persistent AVL ordered sets parameterized by a total element order.

   Implements: ORD_SET *)
functor OrdSetFn (Key : ORD_KEY) :> ORD_SET where type item = Key.ord_key =
struct
  type item = Key.ord_key

  (* E | T (hs, left, item, right) where hs = Word.orb (Word.<< (size, 0w6), height) *)
  datatype set = E | T of word * set * item * set

  exception EmptySet
  exception Unchanged

  val empty : set = E

  fun isEmpty E = true
    | isEmpty _ = false

  fun height E = 0w0
    | height (T (hs, _, _, _)) = Word.andb (hs, 0w63)

  fun size E = 0
    | size (T (hs, _, _, _)) = Word.toInt (Word.>> (hs, 0w6))

  fun singleton x = T (0w65, E, x, E)

  fun mk (l, x, r) =
    let
      val (hsl, hl) = case l of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
      val (hsr, hr) = case r of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
      val h = (if hl > hr then hl else hr) + 0w1
    in
      T ((hsl - hl) + (hsr - hr) + 0w64 + h, l, x, r)
    end

  fun balL (l, x, r) =
    let
      val (hsl, hl) = case l of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
      val (hsr, hr) = case r of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
    in
      if hl > hr + 0w1 then
        (case l of
           T (_, ll, lx, lr) =>
             let
               val (hsll, hll) = case ll of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
               val (hslr, hlr) = case lr of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
             in
               if hll >= hlr then
                 let
                   val hr' = (if hlr > hr then hlr else hr) + 0w1
                   val h' = (if hll > hr' then hll else hr') + 0w1
                 in
                   T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                      ll, lx,
                      T ((hslr - hlr) + (hsr - hr) + 0w64 + hr', lr, x, r))
                 end
               else
                 (case lr of
                    T (_, lrl, lrx, lrr) =>
                      let
                        val (hslrl, hlrl) = case lrl of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val (hslrr, hlrr) = case lrr of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val hl' = (if hll > hlrl then hll else hlrl) + 0w1
                        val hr' = (if hlrr > hr then hlrr else hr) + 0w1
                        val h' = (if hl' > hr' then hl' else hr') + 0w1
                      in
                        T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                           T ((hsll - hll) + (hslrl - hlrl) + 0w64 + hl', ll, lx, lrl),
                           lrx,
                           T ((hslrr - hlrr) + (hsr - hr) + 0w64 + hr', lrr, x, r))
                      end
                  | E => mk (l, x, r))
             end
         | E => mk (l, x, r))
      else
        let
          val h = (if hl > hr then hl else hr) + 0w1
        in
          T ((hsl - hl) + (hsr - hr) + 0w64 + h, l, x, r)
        end
    end

  fun balR (l, x, r) =
    let
      val (hsl, hl) = case l of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
      val (hsr, hr) = case r of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
    in
      if hr > hl + 0w1 then
        (case r of
           T (_, rl, rx, rr) =>
             let
               val (hsrl, hrl) = case rl of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
               val (hsrr, hrr) = case rr of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
             in
               if hrr >= hrl then
                 let
                   val hl' = (if hl > hrl then hl else hrl) + 0w1
                   val h' = (if hl' > hrr then hl' else hrr) + 0w1
                 in
                   T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                      T ((hsl - hl) + (hsrl - hrl) + 0w64 + hl', l, x, rl),
                      rx, rr)
                 end
               else
                 (case rl of
                    T (_, rll, rlx, rlr) =>
                      let
                        val (hsrll, hrll) = case rll of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val (hsrlr, hrlr) = case rlr of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val hl' = (if hl > hrll then hl else hrll) + 0w1
                        val hr' = (if hrlr > hrr then hrlr else hrr) + 0w1
                        val h' = (if hl' > hr' then hl' else hr') + 0w1
                      in
                        T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                           T ((hsl - hl) + (hsrll - hrll) + 0w64 + hl', l, x, rll),
                           rlx,
                           T ((hsrlr - hrlr) + (hsrr - hrr) + 0w64 + hr', rlr, rx, rr))
                      end
                  | E => mk (l, x, r))
             end
         | E => mk (l, x, r))
      else
        let
          val h = (if hl > hr then hl else hr) + 0w1
        in
          T ((hsl - hl) + (hsr - hr) + 0w64 + h, l, x, r)
        end
    end

  fun bal (l, x, r) =
    let
      val (hsl, hl) = case l of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
      val (hsr, hr) = case r of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
    in
      if hl > hr + 0w1 then
        (case l of
           T (_, ll, lx, lr) =>
             let
               val (hsll, hll) = case ll of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
               val (hslr, hlr) = case lr of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
             in
               if hll >= hlr then
                 let
                   val hr' = (if hlr > hr then hlr else hr) + 0w1
                   val h' = (if hll > hr' then hll else hr') + 0w1
                 in
                   T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                      ll, lx,
                      T ((hslr - hlr) + (hsr - hr) + 0w64 + hr', lr, x, r))
                 end
               else
                 (case lr of
                    T (_, lrl, lrx, lrr) =>
                      let
                        val (hslrl, hlrl) = case lrl of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val (hslrr, hlrr) = case lrr of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val hl' = (if hll > hlrl then hll else hlrl) + 0w1
                        val hr' = (if hlrr > hr then hlrr else hr) + 0w1
                        val h' = (if hl' > hr' then hl' else hr') + 0w1
                      in
                        T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                           T ((hsll - hll) + (hslrl - hlrl) + 0w64 + hl', ll, lx, lrl),
                           lrx,
                           T ((hslrr - hlrr) + (hsr - hr) + 0w64 + hr', lrr, x, r))
                      end
                  | E => mk (l, x, r))
             end
         | E => mk (l, x, r))
      else if hr > hl + 0w1 then
        (case r of
           T (_, rl, rx, rr) =>
             let
               val (hsrl, hrl) = case rl of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
               val (hsrr, hrr) = case rr of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
             in
               if hrr >= hrl then
                 let
                   val hl' = (if hl > hrl then hl else hrl) + 0w1
                   val h' = (if hl' > hrr then hl' else hrr) + 0w1
                 in
                   T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                      T ((hsl - hl) + (hsrl - hrl) + 0w64 + hl', l, x, rl),
                      rx, rr)
                 end
               else
                 (case rl of
                    T (_, rll, rlx, rlr) =>
                      let
                        val (hsrll, hrll) = case rll of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val (hsrlr, hrlr) = case rlr of E => (0w0, 0w0) | T (hs, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val hl' = (if hl > hrll then hl else hrll) + 0w1
                        val hr' = (if hrlr > hrr then hrlr else hrr) + 0w1
                        val h' = (if hl' > hr' then hl' else hr') + 0w1
                      in
                        T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                           T ((hsl - hl) + (hsrll - hrll) + 0w64 + hl', l, x, rll),
                           rlx,
                           T ((hsrlr - hrlr) + (hsrr - hrr) + 0w64 + hr', rlr, rx, rr))
                      end
                  | E => mk (l, x, r))
             end
         | E => mk (l, x, r))
      else
        let
          val h = (if hl > hr then hl else hr) + 0w1
        in
          T ((hsl - hl) + (hsr - hr) + 0w64 + h, l, x, r)
        end
    end

  fun removeMin (T (_, E, x, r)) = (x, r)
    | removeMin (T (_, l, x, r)) =
        let
          val (mx, l') = removeMin l
        in
          (mx, balR (l', x, r))
        end
    | removeMin E = raise EmptySet

  fun removeMax (T (_, l, x, E)) = (x, l)
    | removeMax (T (_, l, x, r)) =
        let
          val (mx, r') = removeMax r
        in
          (mx, balL (l, x, r'))
        end
    | removeMax E = raise EmptySet

  fun join (l, x, r) =
    let
      val hl = height l
      val hr = height r
    in
      if hl > hr + 0w1 then
        (case l of
           T (_, ll, lx, lr) => balR (ll, lx, join (lr, x, r))
         | E => mk (l, x, r))
      else if hr > hl + 0w1 then
        (case r of
           T (_, rl, rx, rr) => balL (join (l, x, rl), rx, rr)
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

  fun split (E, _) = (E, false, E)
    | split (T (_, l, x', r), x) =
        (case Key.compare (x, x') of
           LESS =>
             let
               val (ll, found, lr) = split (l, x)
             in
               (ll, found, join (lr, x', r))
             end
         | GREATER =>
             let
               val (rl, found, rr) = split (r, x)
             in
               (join (l, x', rl), found, rr)
             end
         | EQUAL => (l, true, r))

  fun add' (E, x) = T (0w65, E, x, E)
    | add' (T (_, l, x', r), x) =
        (case Key.compare (x, x') of
           LESS => balL (add' (l, x), x', r)
         | GREATER => balR (l, x', add' (r, x))
         | EQUAL => raise Unchanged)

  fun add (s, x) = add' (s, x) handle Unchanged => s

  fun addKeep (E, x) = T (0w65, E, x, E)
    | addKeep (t as T (_, l, x', r), x) =
        (case Key.compare (x, x') of
           LESS => balL (addKeep (l, x), x', r)
         | GREATER => balR (l, x', addKeep (r, x))
         | EQUAL => t)

  fun member (E, _) = false
    | member (T (_, l, x', r), x) =
        (case Key.compare (x, x') of
           LESS => member (l, x)
         | GREATER => member (r, x)
         | EQUAL => true)

  fun rem (E, _) = raise Unchanged
    | rem (T (_, l, x', r), x) =
        (case Key.compare (x, x') of
           LESS => balR (rem (l, x), x', r)
         | GREATER => balL (l, x', rem (r, x))
         | EQUAL =>
             (case (l, r) of
                (E, _) => r
              | (_, E) => l
              | _ =>
                  let
                    val (mx, r') = removeMin r
                  in
                    balL (l, mx, r')
                  end))

  fun remove (s, x) = rem (s, x) handle Unchanged => s

  fun minView E = NONE
    | minView s = SOME (removeMin s)

  fun maxView E = NONE
    | maxView s = SOME (removeMax s)

  fun first E = NONE
    | first (T (_, E, x, _)) = SOME x
    | first (T (_, l, _, _)) = first l

  fun last E = NONE
    | last (T (_, _, x, E)) = SOME x
    | last (T (_, _, _, r)) = last r

  fun foldAdd (E, acc) = acc
    | foldAdd (T (_, E, x, E), acc) = addKeep (acc, x)
    | foldAdd (T (_, l, x, r), acc) = foldAdd (r, addKeep (foldAdd (l, acc), x))

  fun union' (E, t2) = t2
    | union' (t1, E) = t1
    | union' (t1, T (0w65, E, x2, E)) = add (t1, x2)
    | union' (T (0w65, E, x1, E), t2) = add (t2, x1)
    | union' (t1 as T (hs1, l1, x1, r1), t2 as T (hs2, l2, x2, r2)) =
        if hs2 <= hs1 andalso (hs2 < 0w1088 orelse hs2 <= Word.>> (hs1, 0w2)) then
          foldAdd (t2, t1)
        else if hs1 < hs2 andalso (hs1 < 0w1088 orelse hs1 <= Word.>> (hs2, 0w2)) then
          foldAdd (t1, t2)
        else if Word.andb (hs1, 0w63) <= Word.andb (hs2, 0w63) then
          let
            val (s2l, _, s2r) = split (t2, x1)
          in
            join (union' (l1, s2l), x1, union' (r1, s2r))
          end
        else
          let
            val (s1l, _, s1r) = split (t1, x2)
          in
            join (union' (s1l, l2), x2, union' (s1r, r2))
          end

  fun union (s1, s2) = union' (s1, s2)

  fun foldInter (E, _, acc) = acc
    | foldInter (T (_, E, x, E), t2, acc) = if member (t2, x) then addKeep (acc, x) else acc
    | foldInter (T (_, l, x, r), t2, acc) =
        let
          val acc1 = foldInter (l, t2, acc)
          val acc2 = if member (t2, x) then addKeep (acc1, x) else acc1
        in
          foldInter (r, t2, acc2)
        end

  fun intersection' (E, _) = E
    | intersection' (_, E) = E
    | intersection' (t1, T (0w65, E, x2, E)) = if member (t1, x2) then T (0w65, E, x2, E) else E
    | intersection' (T (0w65, E, x1, E), t2) = if member (t2, x1) then T (0w65, E, x1, E) else E
    | intersection' (t1 as T (hs1, l1, x1, r1), t2 as T (hs2, l2, x2, r2)) =
        if hs1 <= hs2 andalso (hs1 < 0w1088 orelse hs1 <= Word.>> (hs2, 0w2)) then
          foldInter (t1, t2, E)
        else if hs2 < hs1 andalso (hs2 < 0w1088 orelse hs2 <= Word.>> (hs1, 0w2)) then
          foldInter (t2, t1, E)
        else if Word.andb (hs1, 0w63) <= Word.andb (hs2, 0w63) then
          let
            val (s2l, found, s2r) = split (t2, x1)
            val l' = intersection' (l1, s2l)
            val r' = intersection' (r1, s2r)
          in
            if found then join (l', x1, r') else join2 (l', r')
          end
        else
          let
            val (s1l, found, s1r) = split (t1, x2)
            val l' = intersection' (s1l, l2)
            val r' = intersection' (s1r, r2)
          in
            if found then join (l', x2, r') else join2 (l', r')
          end

  fun intersection (s1, s2) = intersection' (s1, s2)

  fun difference' (E, _) = E
    | difference' (t1, E) = t1
    | difference' (t1, T (0w65, E, x2, E)) = remove (t1, x2)
    | difference' (t1, T (_, l2, x2, r2)) =
        let
          val (s1l, _, s1r) = split (t1, x2)
        in
          join2 (difference' (s1l, l2), difference' (s1r, r2))
        end

  fun difference (s1, s2) = difference' (s1, s2)

  fun isSubset (s1, s2) =
    let
      fun go (E, _) = true
        | go (_, E) = false
        | go (T (hs1, l1, x1, r1), t2 as T (hs2, _, _, _)) =
            if Word.>> (hs1, 0w6) > Word.>> (hs2, 0w6) then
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
        | go (T (_, l, x, r), acc) = go (r, f (x, go (l, acc)))
    in
      go (s, init)
    end

  fun foldr f init s =
    let
      fun go (E, acc) = acc
        | go (T (_, l, x, r), acc) = go (l, f (x, go (r, acc)))
    in
      go (s, init)
    end

  fun app f s =
    let
      fun go E = ()
        | go (T (_, l, x, r)) = (go l; f x; go r)
    in
      go s
    end

  fun filter p s =
    let
      fun go E = E
        | go (T (_, l, x, r)) =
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
    | pushLeft (T (_, l, x, r), stk) = pushLeft (l, (x, r) :: stk)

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
        | go (T (_, l, x, r)) = go l orelse p x orelse go r
    in
      go s
    end

  fun all p s =
    let
      fun go E = true
        | go (T (_, l, x, r)) = go l andalso p x andalso go r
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
