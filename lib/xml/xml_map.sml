(* Internal deterministic AVL string map and set for lib/xml (private to the
   library via library.build exports). *)
structure XmlMap =
struct
  datatype 'a map =
      Empty
    | Node of int * string * 'a * 'a map * 'a map

  val empty = Empty

  fun height Empty = 0
    | height (Node (h, _, _, _, _)) = h

  fun mk (k, v, l, r) =
    Node (1 + Int.max (height l, height r), k, v, l, r)

  fun bal (k, v, l, r) =
    let val hl = height l val hr = height r
    in
      if hl > hr + 1 then
        case l of
          Node (_, lk, lv, ll, lr) =>
            if height ll >= height lr then mk (lk, lv, ll, mk (k, v, lr, r))
            else
              (case lr of
                 Node (_, lrk, lrv, lrl, lrr) =>
                   mk (lrk, lrv, mk (lk, lv, ll, lrl), mk (k, v, lrr, r))
               | Empty => mk (k, v, l, r))
        | Empty => mk (k, v, l, r)
      else if hr > hl + 1 then
        case r of
          Node (_, rk, rv, rl, rr) =>
            if height rr >= height rl then mk (rk, rv, mk (k, v, l, rl), rr)
            else
              (case rl of
                 Node (_, rlk, rlv, rll, rlr) =>
                   mk (rlk, rlv, mk (k, v, l, rll), mk (rk, rv, rlr, rr))
               | Empty => mk (k, v, l, r))
        | Empty => mk (k, v, l, r)
      else mk (k, v, l, r)
    end

  fun find (Empty, _) = NONE
    | find (Node (_, k, v, l, r), key) =
        case String.compare (key, k) of
          EQUAL => SOME v
        | LESS => find (l, key)
        | GREATER => find (r, key)

  fun insert (Empty, key, value) = Node (1, key, value, Empty, Empty)
    | insert (Node (_, k, v, l, r), key, value) =
        case String.compare (key, k) of
          EQUAL => mk (key, value, l, r)
        | LESS => bal (k, v, insert (l, key, value), r)
        | GREATER => bal (k, v, l, insert (r, key, value))

  (* First declaration wins (XML DTD semantics for ENTITY / ATTLIST). *)
  fun insertIfAbsent (m, key, value) =
    case find (m, key) of
      SOME _ => m
    | NONE => insert (m, key, value)

  fun deleteMin (Node (_, k, v, Empty, r)) = (k, v, r)
    | deleteMin (Node (_, k, v, l, r)) =
        let val (mk', mv', l') = deleteMin l
        in (mk', mv', bal (k, v, l', r)) end
    | deleteMin Empty = raise General.Fail "XmlMap.deleteMin"

  fun remove (Empty, _) = Empty
    | remove (Node (_, k, v, l, r), key) =
        case String.compare (key, k) of
          LESS => bal (k, v, remove (l, key), r)
        | GREATER => bal (k, v, l, remove (r, key))
        | EQUAL =>
            (case (l, r) of
               (Empty, _) => r
             | (_, Empty) => l
             | _ =>
                 let val (mk', mv', r') = deleteMin r
                 in bal (mk', mv', l, r') end)

  fun foldli f init m =
    let
      fun go (Empty, acc) = acc
        | go (Node (_, k, v, l, r), acc) = go (r, f (k, v, go (l, acc)))
    in
      go (m, init)
    end

  fun toList m =
    let
      fun go (Empty, acc) = acc
        | go (Node (_, k, v, l, r), acc) = go (l, (k, v) :: go (r, acc))
    in
      go (m, [])
    end

  fun size m =
    foldli (fn (_, _, n) => n + 1) 0 m
end
