(* Persistent AVL ordered maps parameterized by a total key order.

   Implements: ORD_MAP *)
functor OrdMapFn (Key : ORD_KEY) :> ORD_MAP where type key = Key.ord_key =
struct
  type key = Key.ord_key

  (* E | T (hs, left, key, value, right) where hs = Word.orb (Word.<< (size, 0w6), height) *)
  datatype 'a map = E | T of word * 'a map * key * 'a * 'a map

  exception NotFound
  exception Unchanged

  val empty : 'a map = E

  fun isEmpty E = true
    | isEmpty _ = false

  fun height E = 0w0
    | height (T (hs, _, _, _, _)) = Word.andb (hs, 0w63)

  fun size E = 0
    | size (T (hs, _, _, _, _)) = Word.toInt (Word.>> (hs, 0w6))

  fun singleton (k, v) = T (0w65, E, k, v, E)

  fun mk (l, k, v, r) =
    let
      val (hsl, hl) = case l of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
      val (hsr, hr) = case r of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
      val h = (if hl > hr then hl else hr) + 0w1
    in
      T ((hsl - hl) + (hsr - hr) + 0w64 + h, l, k, v, r)
    end

  fun balL (l, k, v, r) =
    let
      val (hsl, hl) = case l of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
      val (hsr, hr) = case r of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
    in
      if hl > hr + 0w1 then
        (case l of
           T (_, ll, lk, lv, lr) =>
             let
               val (hsll, hll) = case ll of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
               val (hslr, hlr) = case lr of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
             in
               if hll >= hlr then
                 let
                   val hr' = (if hlr > hr then hlr else hr) + 0w1
                   val h' = (if hll > hr' then hll else hr') + 0w1
                 in
                   T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                      ll, lk, lv,
                      T ((hslr - hlr) + (hsr - hr) + 0w64 + hr', lr, k, v, r))
                 end
               else
                 (case lr of
                    T (_, lrl, lrk, lrv, lrr) =>
                      let
                        val (hslrl, hlrl) = case lrl of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val (hslrr, hlrr) = case lrr of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val hl' = (if hll > hlrl then hll else hlrl) + 0w1
                        val hr' = (if hlrr > hr then hlrr else hr) + 0w1
                        val h' = (if hl' > hr' then hl' else hr') + 0w1
                      in
                        T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                           T ((hsll - hll) + (hslrl - hlrl) + 0w64 + hl', ll, lk, lv, lrl),
                           lrk, lrv,
                           T ((hslrr - hlrr) + (hsr - hr) + 0w64 + hr', lrr, k, v, r))
                      end
                  | E => mk (l, k, v, r))
             end
         | E => mk (l, k, v, r))
      else
        let
          val h = (if hl > hr then hl else hr) + 0w1
        in
          T ((hsl - hl) + (hsr - hr) + 0w64 + h, l, k, v, r)
        end
    end

  fun balR (l, k, v, r) =
    let
      val (hsl, hl) = case l of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
      val (hsr, hr) = case r of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
    in
      if hr > hl + 0w1 then
        (case r of
           T (_, rl, rk, rv, rr) =>
             let
               val (hsrl, hrl) = case rl of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
               val (hsrr, hrr) = case rr of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
             in
               if hrr >= hrl then
                 let
                   val hl' = (if hl > hrl then hl else hrl) + 0w1
                   val h' = (if hl' > hrr then hl' else hrr) + 0w1
                 in
                   T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                      T ((hsl - hl) + (hsrl - hrl) + 0w64 + hl', l, k, v, rl),
                      rk, rv, rr)
                 end
               else
                 (case rl of
                    T (_, rll, rlk, rlv, rlr) =>
                      let
                        val (hsrll, hrll) = case rll of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val (hsrlr, hrlr) = case rlr of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val hl' = (if hl > hrll then hl else hrll) + 0w1
                        val hr' = (if hrlr > hrr then hrlr else hrr) + 0w1
                        val h' = (if hl' > hr' then hl' else hr') + 0w1
                      in
                        T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                           T ((hsl - hl) + (hsrll - hrll) + 0w64 + hl', l, k, v, rll),
                           rlk, rlv,
                           T ((hsrlr - hrlr) + (hsrr - hrr) + 0w64 + hr', rlr, rk, rv, rr))
                      end
                  | E => mk (l, k, v, r))
             end
         | E => mk (l, k, v, r))
      else
        let
          val h = (if hl > hr then hl else hr) + 0w1
        in
          T ((hsl - hl) + (hsr - hr) + 0w64 + h, l, k, v, r)
        end
    end

  fun bal (l, k, v, r) =
    let
      val (hsl, hl) = case l of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
      val (hsr, hr) = case r of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
    in
      if hl > hr + 0w1 then
        (case l of
           T (_, ll, lk, lv, lr) =>
             let
               val (hsll, hll) = case ll of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
               val (hslr, hlr) = case lr of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
             in
               if hll >= hlr then
                 let
                   val hr' = (if hlr > hr then hlr else hr) + 0w1
                   val h' = (if hll > hr' then hll else hr') + 0w1
                 in
                   T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                      ll, lk, lv,
                      T ((hslr - hlr) + (hsr - hr) + 0w64 + hr', lr, k, v, r))
                 end
               else
                 (case lr of
                    T (_, lrl, lrk, lrv, lrr) =>
                      let
                        val (hslrl, hlrl) = case lrl of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val (hslrr, hlrr) = case lrr of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val hl' = (if hll > hlrl then hll else hlrl) + 0w1
                        val hr' = (if hlrr > hr then hlrr else hr) + 0w1
                        val h' = (if hl' > hr' then hl' else hr') + 0w1
                      in
                        T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                           T ((hsll - hll) + (hslrl - hlrl) + 0w64 + hl', ll, lk, lv, lrl),
                           lrk, lrv,
                           T ((hslrr - hlrr) + (hsr - hr) + 0w64 + hr', lrr, k, v, r))
                      end
                  | E => mk (l, k, v, r))
             end
         | E => mk (l, k, v, r))
      else if hr > hl + 0w1 then
        (case r of
           T (_, rl, rk, rv, rr) =>
             let
               val (hsrl, hrl) = case rl of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
               val (hsrr, hrr) = case rr of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
             in
               if hrr >= hrl then
                 let
                   val hl' = (if hl > hrl then hl else hrl) + 0w1
                   val h' = (if hl' > hrr then hl' else hrr) + 0w1
                 in
                   T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                      T ((hsl - hl) + (hsrl - hrl) + 0w64 + hl', l, k, v, rl),
                      rk, rv, rr)
                 end
               else
                 (case rl of
                    T (_, rll, rlk, rlv, rlr) =>
                      let
                        val (hsrll, hrll) = case rll of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val (hsrlr, hrlr) = case rlr of E => (0w0, 0w0) | T (hs, _, _, _, _) => (hs, Word.andb (hs, 0w63))
                        val hl' = (if hl > hrll then hl else hrll) + 0w1
                        val hr' = (if hrlr > hrr then hrlr else hrr) + 0w1
                        val h' = (if hl' > hr' then hl' else hr') + 0w1
                      in
                        T ((hsl - hl) + (hsr - hr) + 0w64 + h',
                           T ((hsl - hl) + (hsrll - hrll) + 0w64 + hl', l, k, v, rll),
                           rlk, rlv,
                           T ((hsrlr - hrlr) + (hsrr - hrr) + 0w64 + hr', rlr, rk, rv, rr))
                      end
                  | E => mk (l, k, v, r))
             end
         | E => mk (l, k, v, r))
      else
        let
          val h = (if hl > hr then hl else hr) + 0w1
        in
          T ((hsl - hl) + (hsr - hr) + 0w64 + h, l, k, v, r)
        end
    end

  fun removeMin (T (_, E, k, v, r)) = (k, v, r)
    | removeMin (T (_, l, k, v, r)) =
        let
          val (mk', mv, l') = removeMin l
        in
          (mk', mv, balR (l', k, v, r))
        end
    | removeMin E = raise NotFound

  fun removeMax (T (_, l, k, v, E)) = (k, v, l)
    | removeMax (T (_, l, k, v, r)) =
        let
          val (mk', mv, r') = removeMax r
        in
          (mk', mv, balL (l, k, v, r'))
        end
    | removeMax E = raise NotFound

  fun join (l, k, v, r) =
    let
      val hl = height l
      val hr = height r
    in
      if hl > hr + 0w1 then
        (case l of
           T (_, ll, lk, lv, lr) => balR (ll, lk, lv, join (lr, k, v, r))
         | E => mk (l, k, v, r))
      else if hr > hl + 0w1 then
        (case r of
           T (_, rl, rk, rv, rr) => balL (join (l, k, v, rl), rk, rv, rr)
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

  fun split (E, _) = (E, NONE, E)
    | split (T (_, l, k', v', r), k) =
        (case Key.compare (k, k') of
           LESS =>
             let
               val (ll, found, lr) = split (l, k)
             in
               (ll, found, join (lr, k', v', r))
             end
         | GREATER =>
             let
               val (rl, found, rr) = split (r, k)
             in
               (join (l, k', v', rl), found, rr)
             end
         | EQUAL => (l, SOME v', r))

  fun insert (E, k, v) = T (0w65, E, k, v, E)
    | insert (T (hs, l, k', v', r), k, v) =
        (case Key.compare (k, k') of
           LESS => balL (insert (l, k, v), k', v', r)
         | GREATER => balR (l, k', v', insert (r, k, v))
         | EQUAL => T (hs, l, k, v, r))

  fun insWith (_, E, k, v) = T (0w65, E, k, v, E)
    | insWith (f, T (hs, l, k', v', r), k, v) =
        (case Key.compare (k, k') of
           LESS => balL (insWith (f, l, k, v), k', v', r)
         | GREATER => balR (l, k', v', insWith (f, r, k, v))
         | EQUAL => T (hs, l, k', f (v', v), r))

  fun insWithFlip (_, E, k, v) = T (0w65, E, k, v, E)
    | insWithFlip (f, T (hs, l, k', v', r), k, v) =
        (case Key.compare (k, k') of
           LESS => balL (insWithFlip (f, l, k, v), k', v', r)
         | GREATER => balR (l, k', v', insWithFlip (f, r, k, v))
         | EQUAL => T (hs, l, k', f (v, v'), r))

  fun insertWith f (m, k, v) = insWith (f, m, k, v)

  fun insAbsent (E, k, v) = T (0w65, E, k, v, E)
    | insAbsent (T (_, l, k', v', r), k, v) =
        (case Key.compare (k, k') of
           LESS => balL (insAbsent (l, k, v), k', v', r)
         | GREATER => balR (l, k', v', insAbsent (r, k, v))
         | EQUAL => raise Unchanged)

  fun insertIfAbsent (m, k, v) = insAbsent (m, k, v) handle Unchanged => m

  fun find (E, _) = NONE
    | find (T (_, l, k', v, r), k) =
        (case Key.compare (k, k') of
           LESS => find (l, k)
         | GREATER => find (r, k)
         | EQUAL => SOME v)

  fun lookup (m, k) =
    case find (m, k) of
      SOME v => v
    | NONE => raise NotFound

  fun member (E, _) = false
    | member (T (_, l, k', _, r), k) =
        (case Key.compare (k, k') of
           LESS => member (l, k)
         | GREATER => member (r, k)
         | EQUAL => true)

  fun rem (E, _) = raise Unchanged
    | rem (T (_, l, k', v', r), k) =
        (case Key.compare (k, k') of
           LESS => balR (rem (l, k), k', v', r)
         | GREATER => balL (l, k', v', rem (r, k))
         | EQUAL =>
             (case (l, r) of
                (E, _) => r
              | (_, E) => l
              | _ =>
                  let
                    val (mk', mv, r') = removeMin r
                  in
                    balL (l, mk', mv, r')
                  end))

  fun remove (m, k) = rem (m, k) handle Unchanged => m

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
    | firsti (T (_, E, k, v, _)) = SOME (k, v)
    | firsti (T (_, l, _, _, _)) = firsti l

  fun lasti E = NONE
    | lasti (T (_, _, k, v, E)) = SOME (k, v)
    | lasti (T (_, _, _, _, r)) = lasti r

  fun firstNot p m =
    let
      fun go (E, best) = best
        | go (T (_, l, k, _, r), best) =
            if p k then go (r, best) else go (l, SOME k)
    in
      go (m, NONE)
    end

  fun lastWhere p m =
    let
      fun go (E, best) = best
        | go (T (_, l, k, _, r), best) =
            if p k then go (r, SOME k) else go (l, best)
    in
      go (m, NONE)
    end

  fun foldli f init m =
    let
      fun go (E, acc) = acc
        | go (T (_, l, k, v, r), acc) = go (r, f (k, v, go (l, acc)))
    in
      go (m, init)
    end

  fun foldri f init m =
    let
      fun go (E, acc) = acc
        | go (T (_, l, k, v, r), acc) = go (l, f (k, v, go (r, acc)))
    in
      go (m, init)
    end

  fun foldl f init m =
    let
      fun go (E, acc) = acc
        | go (T (_, l, _, v, r), acc) = go (r, f (v, go (l, acc)))
    in
      go (m, init)
    end

  fun foldr f init m =
    let
      fun go (E, acc) = acc
        | go (T (_, l, _, v, r), acc) = go (l, f (v, go (r, acc)))
    in
      go (m, init)
    end

  fun foldRange f init (lo, hi) m =
    if Key.compare (lo, hi) <> LESS then
      init
    else
      let
        fun go (E, acc) = acc
          | go (T (_, l, k, v, r), acc) =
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
        | go (T (_, l, _, v, r)) = (go l; f v; go r)
    in
      go m
    end

  fun appi f m =
    let
      fun go E = ()
        | go (T (_, l, k, v, r)) = (go l; f (k, v); go r)
    in
      go m
    end

  fun map f m =
    let
      fun go E = E
        | go (T (hs, l, k, v, r)) =
            let
              val l' = go l
              val v' = f v
              val r' = go r
            in
              T (hs, l', k, v', r')
            end
    in
      go m
    end

  fun mapi f m =
    let
      fun go E = E
        | go (T (hs, l, k, v, r)) =
            let
              val l' = go l
              val v' = f (k, v)
              val r' = go r
            in
              T (hs, l', k, v', r')
            end
    in
      go m
    end

  fun mapKeep changes f m =
    let
      fun go E = E
        | go (t as T (hs, l, k, v, r)) =
            let
              val c = changes ()
              val l' = go l
              val v' = f v
              val r' = go r
            in
              if changes () = c then t else T (hs, l', k, v', r')
            end
    in
      go m
    end

  fun filteri p m =
    let
      fun go E = E
        | go (T (_, l, k, v, r)) =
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

  fun foldIns (_, E, acc) = acc
    | foldIns (cmb, T (_, E, k, v, E), acc) = insWith (cmb, acc, k, v)
    | foldIns (cmb, T (_, l, k, v, r), acc) =
        foldIns (cmb, r, insWith (cmb, foldIns (cmb, l, acc), k, v))

  fun foldInsFlip (_, E, acc) = acc
    | foldInsFlip (cmb, T (_, E, k, v, E), acc) = insWithFlip (cmb, acc, k, v)
    | foldInsFlip (cmb, T (_, l, k, v, r), acc) =
        foldInsFlip (cmb, r, insWithFlip (cmb, foldInsFlip (cmb, l, acc), k, v))

  fun unionWith' (_, E, t2) = t2
    | unionWith' (_, t1, E) = t1
    | unionWith' (f, t1, T (0w65, E, k2, v2, E)) = insWith (f, t1, k2, v2)
    | unionWith' (f, T (0w65, E, k1, v1, E), t2) = insWithFlip (f, t2, k1, v1)
    | unionWith' (f, t1 as T (hs1, l1, k1, v1, r1), t2 as T (hs2, l2, k2, v2, r2)) =
        if hs2 <= hs1 andalso (hs2 < 0w1088 orelse hs2 <= Word.>> (hs1, 0w2)) then
          foldIns (f, t2, t1)
        else if hs1 < hs2 andalso (hs1 < 0w1088 orelse hs1 <= Word.>> (hs2, 0w2)) then
          foldInsFlip (f, t1, t2)
        else if Word.andb (hs1, 0w63) <= Word.andb (hs2, 0w63) then
            let
              val (s2l, mv2, s2r) = split (t2, k1)
              val l' = unionWith' (f, l1, s2l)
              val v' = case mv2 of NONE => v1 | SOME v2' => f (v1, v2')
              val r' = unionWith' (f, r1, s2r)
            in
              join (l', k1, v', r')
            end
          else
            let
              val (s1l, mv1, s1r) = split (t1, k2)
              val l' = unionWith' (f, s1l, l2)
              val v' = case mv1 of NONE => v2 | SOME v1' => f (v1', v2)
              val r' = unionWith' (f, s1r, r2)
            in
              join (l', k2, v', r')
            end

  fun unionWith f (m1, m2) = unionWith' (f, m1, m2)

  fun interWith' (_, E, _) = E
    | interWith' (_, _, E) = E
    | interWith' (f, t1, T (0w65, E, k2, v2, E)) =
        (case find (t1, k2) of SOME v1 => T (0w65, E, k2, f (v1, v2), E) | NONE => E)
    | interWith' (f, T (0w65, E, k1, v1, E), t2) =
        (case find (t2, k1) of SOME v2 => T (0w65, E, k1, f (v1, v2), E) | NONE => E)
    | interWith' (f, t1 as T (hs1, l1, k1, v1, r1), t2 as T (hs2, l2, k2, v2, r2)) =
        if Word.andb (hs1, 0w63) <= Word.andb (hs2, 0w63) then
          let
            val (s2l, mv2, s2r) = split (t2, k1)
            val l' = interWith' (f, l1, s2l)
          in
            case mv2 of
              NONE => join2 (l', interWith' (f, r1, s2r))
            | SOME v2' =>
                let
                  val v' = f (v1, v2')
                  val r' = interWith' (f, r1, s2r)
                in
                  join (l', k1, v', r')
                end
          end
        else
          let
            val (s1l, mv1, s1r) = split (t1, k2)
            val l' = interWith' (f, s1l, l2)
          in
            case mv1 of
              NONE => join2 (l', interWith' (f, s1r, r2))
            | SOME v1' =>
                let
                  val v' = f (v1', v2)
                  val r' = interWith' (f, s1r, r2)
                in
                  join (l', k2, v', r')
                end
          end

  fun interWith f (m1, m2) = interWith' (f, m1, m2)

  fun diff (m1, m2) =
    let
      fun go (E, _) = E
        | go (t1, E) = t1
        | go (t1, T (_, l2, k2, _, r2)) =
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
    | pushLeft (T (_, l, k, v, r), stk) = pushLeft (l, (k, v, r) :: stk)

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
        | go (T (_, l, _, v, r)) = go l orelse p v orelse go r
    in
      go m
    end

  fun all p m =
    let
      fun go E = true
        | go (T (_, l, _, v, r)) = go l andalso p v andalso go r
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
