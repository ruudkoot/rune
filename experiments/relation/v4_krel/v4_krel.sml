(* V4: Functorized Static-Schema + Semiring K-Relations, DBSP Incremental View
   Maintenance (ZRel), Window/Ordered Tier-2 ops, and SchemaTableFn. *)

structure V4PMap =
struct
  datatype ('k, 'v) tree =
      E
    | N of int * int * ('k, 'v) tree * 'k * 'v * ('k, 'v) tree

  val empty = E

  fun isEmpty E = true
    | isEmpty (N _) = false

  fun height E = 0
    | height (N (h, _, _, _, _, _)) = h

  fun numItems E = 0
    | numItems (N (_, sz, _, _, _, _)) = sz

  fun mk (l, k, v, r) =
    N (1 + Int.max (height l, height r),
       1 + numItems l + numItems r,
       l, k, v, r)

  fun rotLeft (l, k, v, N (_, _, rl, rk, rv, rr)) =
        mk (mk (l, k, v, rl), rk, rv, rr)
    | rotLeft (l, k, v, E) = mk (l, k, v, E)

  fun rotRight (N (_, _, ll, lk, lv, lr), k, v, r) =
        mk (ll, lk, lv, mk (lr, k, v, r))
    | rotRight (E, k, v, r) = mk (E, k, v, r)

  fun balance (l, k, v, r) =
    let
      val hl = height l
      val hr = height r
    in
      if hl > hr + 1 then
        case l of
          N (_, _, ll, lk, lv, lr) =>
            if height ll >= height lr then rotRight (l, k, v, r)
            else rotRight (rotLeft (ll, lk, lv, lr), k, v, r)
        | E => mk (l, k, v, r)
      else if hr > hl + 1 then
        case r of
          N (_, _, rl, rk, rv, rr) =>
            if height rr >= height rl then rotLeft (l, k, v, r)
            else rotLeft (l, k, v, rotRight (rl, rk, rv, rr))
        | E => mk (l, k, v, r)
      else mk (l, k, v, r)
    end

  fun find (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k) : 'v option =
    case t of
      E => NONE
    | N (_, _, l, tk, tv, r) =>
        case cmp (k, tk) of
          LESS => find cmp (l, k)
        | EQUAL => SOME tv
        | GREATER => find cmp (r, k)

  fun findBy (pred : 'k -> order) (t : ('k, 'v) tree) : ('k * 'v) option =
    case t of
      E => NONE
    | N (_, _, l, tk, tv, r) =>
        case pred tk of
          GREATER => findBy pred l
        | EQUAL => SOME (tk, tv)
        | LESS => findBy pred r

  fun insert (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k, v : 'v) : ('k, 'v) tree =
    case t of
      E => mk (E, k, v, E)
    | N (_, _, l, tk, tv, r) =>
        case cmp (k, tk) of
          LESS => balance (insert cmp (l, k, v), tk, tv, r)
        | EQUAL => mk (l, k, v, r)
        | GREATER => balance (l, tk, tv, insert cmp (r, k, v))

  fun insertWith (cmp : 'k * 'k -> order) (f : 'v * 'v -> 'v)
                 (t : ('k, 'v) tree, k : 'k, v : 'v) : ('k, 'v) tree =
    case t of
      E => mk (E, k, v, E)
    | N (_, _, l, tk, tv, r) =>
        case cmp (k, tk) of
          LESS => balance (insertWith cmp f (l, k, v), tk, tv, r)
        | EQUAL => mk (l, k, f (tv, v), r)
        | GREATER => balance (l, tk, tv, insertWith cmp f (r, k, v))

  fun minView E = NONE
    | minView (N (_, _, E, k, v, r)) = SOME ((k, v), r)
    | minView (N (_, _, l, k, v, r)) =
        case minView l of
          NONE => SOME ((k, v), r)
        | SOME (kv, l') => SOME (kv, balance (l', k, v, r))

  fun remove (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k) : ('k, 'v) tree =
    case t of
      E => E
    | N (_, _, l, tk, tv, r) =>
        case cmp (k, tk) of
          LESS => balance (remove cmp (l, k), tk, tv, r)
        | GREATER => balance (l, tk, tv, remove cmp (r, k))
        | EQUAL =>
            case minView r of
              NONE => l
            | SOME ((rk, rv), r') => balance (l, rk, rv, r')

  fun foldl (f : 'k * 'v * 'acc -> 'acc) (acc : 'acc) (t : ('k, 'v) tree) : 'acc =
    case t of
      E => acc
    | N (_, _, l, k, v, r) =>
        let
          val acc1 = foldl f acc l
          val acc2 = f (k, v, acc1)
        in
          foldl f acc2 r
        end

  fun foldr (f : 'k * 'v * 'acc -> 'acc) (acc : 'acc) (t : ('k, 'v) tree) : 'acc =
    case t of
      E => acc
    | N (_, _, l, k, v, r) =>
        let
          val acc1 = foldr f acc r
          val acc2 = f (k, v, acc1)
        in
          foldr f acc2 l
        end

  fun foldRangePred (loCmp : 'k -> order, hiCmp : 'k -> order)
                    (f : 'k * 'v * 'acc -> 'acc) (acc : 'acc) (t : ('k, 'v) tree) : 'acc =
    case t of
      E => acc
    | N (_, _, l, k, v, r) =>
        case loCmp k of
          LESS => foldRangePred (loCmp, hiCmp) f acc r
        | _ =>
            let
              val acc1 = foldRangePred (loCmp, hiCmp) f acc l
            in
              case hiCmp k of
                GREATER => acc1
              | _ => foldRangePred (loCmp, hiCmp) f (f (k, v, acc1)) r
            end

  fun toListi (t : ('k, 'v) tree) : ('k * 'v) list =
    foldr (fn (k, v, acc) => (k, v) :: acc) [] t

  fun toKeys (t : ('k, 'v) tree) : 'k list =
    foldr (fn (k, _, acc) => k :: acc) [] t
end

functor KRelFn (structure K : SEMIRING) :> K_REL where type weight = K.w =
struct
  type weight = K.w
  type 'r rel = {
    ord : 'r OrdHash.t,
    map : ('r, K.w) V4PMap.tree
  }

  fun empty (ord : 'r OrdHash.t) : 'r rel =
    {ord = ord, map = V4PMap.empty}

  fun setWeight (cmp : 'r * 'r -> order) (m : ('r, K.w) V4PMap.tree, r : 'r, w : K.w)
                : ('r, K.w) V4PMap.tree =
    if K.isZero w then V4PMap.remove cmp (m, r)
    else V4PMap.insert cmp (m, r, w)

  fun addWeight (cmp : 'r * 'r -> order) (m : ('r, K.w) V4PMap.tree, r : 'r, w : K.w)
                : ('r, K.w) V4PMap.tree =
    if K.isZero w then m
    else
      case V4PMap.find cmp (m, r) of
        NONE => V4PMap.insert cmp (m, r, w)
      | SOME old =>
          let
            val w' = K.add (old, w)
          in
            if K.isZero w' then V4PMap.remove cmp (m, r)
            else V4PMap.insert cmp (m, r, w')
          end

  fun addWeightFromLeft (cmp : 'r * 'r -> order) (m : ('r, K.w) V4PMap.tree, r : 'r, wLeft : K.w)
                        : ('r, K.w) V4PMap.tree =
    if K.isZero wLeft then m
    else
      case V4PMap.find cmp (m, r) of
        NONE => V4PMap.insert cmp (m, r, wLeft)
      | SOME wRight =>
          let
            val w' = K.add (wLeft, wRight)
          in
            if K.isZero w' then V4PMap.remove cmp (m, r)
            else V4PMap.insert cmp (m, r, w')
          end

  fun singleton (ord : 'r OrdHash.t) (r : 'r, w : K.w) : 'r rel =
    {ord = ord, map = setWeight (#compare ord) (V4PMap.empty, r, w)}

  fun singletonOne (ord : 'r OrdHash.t) (r : 'r) : 'r rel =
    singleton ord (r, K.one)

  fun fromWeightedList (ord : 'r OrdHash.t) (items : ('r * K.w) list) : 'r rel =
    let
      val cmp = #compare ord
      val m = List.foldl (fn ((r, w), acc) => addWeight cmp (acc, r, w)) V4PMap.empty items
    in
      {ord = ord, map = m}
    end

  fun fromList (ord : 'r OrdHash.t) (items : 'r list) : 'r rel =
    let
      val cmp = #compare ord
      val m = List.foldl (fn (r, acc) => addWeight cmp (acc, r, K.one)) V4PMap.empty items
    in
      {ord = ord, map = m}
    end

  fun toWeightedList ({map, ...} : 'r rel) : ('r * K.w) list =
    V4PMap.toListi map

  fun support ({map, ...} : 'r rel) : 'r list =
    V4PMap.toKeys map

  fun supportSize ({map, ...} : 'r rel) : int =
    V4PMap.numItems map

  fun isEmpty ({map, ...} : 'r rel) : bool =
    V4PMap.isEmpty map

  fun weight ({ord, map} : 'r rel) (r : 'r) : K.w =
    case V4PMap.find (#compare ord) (map, r) of
      SOME w => w
    | NONE => K.zero

  fun member (rel : 'r rel) (r : 'r) : bool =
    not (K.isZero (weight rel r))

  fun ordOf ({ord, ...} : 'r rel) : 'r OrdHash.t = ord

  fun equal (r1 : 'r rel, r2 : 'r rel) : bool =
    if supportSize r1 <> supportSize r2 then false
    else
      let
        val eqRow = OrdHash.equal (#ord r1)
        fun loop ([], []) = true
          | loop ((a, wa) :: xs, (b, wb) :: ys) =
              eqRow (a, b) andalso K.equal (wa, wb) andalso loop (xs, ys)
          | loop _ = false
      in
        loop (toWeightedList r1, toWeightedList r2)
      end

  fun totalWeight ({map, ...} : 'r rel) : K.w =
    V4PMap.foldl (fn (_, w, acc) => K.add (acc, w)) K.zero map

  fun add (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    let
      val ord = #ord r1
      val cmp = #compare ord
      val m1 = #map r1
      val m2 = #map r2
      val m =
        if V4PMap.numItems m1 <= V4PMap.numItems m2 then
          V4PMap.foldl (fn (r, w1, acc) => addWeightFromLeft cmp (acc, r, w1)) m2 m1
        else
          V4PMap.foldl (fn (r, w2, acc) => addWeight cmp (acc, r, w2)) m1 m2
    in
      {ord = ord, map = m}
    end

  fun union (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    add (r1, r2)

  fun scale (k : K.w) ({ord, map} : 'r rel) : 'r rel =
    if K.isZero k then empty ord
    else
      let
        val cmp = #compare ord
        val m =
          V4PMap.foldl (fn (r, w, acc) =>
            let
              val w' = K.mul (k, w)
            in
              if K.isZero w' then acc else V4PMap.insert cmp (acc, r, w')
            end) V4PMap.empty map
      in
        {ord = ord, map = m}
      end

  fun filter (pred : 'r -> bool) ({ord, map} : 'r rel) : 'r rel =
    let
      val cmp = #compare ord
      val m =
        V4PMap.foldl (fn (r, w, acc) =>
          if pred r then V4PMap.insert cmp (acc, r, w) else acc) V4PMap.empty map
    in
      {ord = ord, map = m}
    end

  fun select (pred : 'r -> bool) (rel : 'r rel) : 'r rel =
    filter pred rel

  fun map (outOrd : 'b OrdHash.t) (f : 'a -> 'b) ({map = m, ...} : 'a rel) : 'b rel =
    let
      val cmp = #compare outOrd
      val outMap =
        V4PMap.foldl (fn (a, wa, acc) =>
          addWeight cmp (acc, f a, wa)) V4PMap.empty m
    in
      {ord = outOrd, map = outMap}
    end

  fun project outOrd f rel = map outOrd f rel
  fun extend outOrd f rel = map outOrd f rel
  fun rename outOrd f rel = map outOrd f rel

  fun product (outOrd : 'c OrdHash.t) (combine : 'a * 'b -> 'c)
              ({map = m1, ...} : 'a rel, {map = m2, ...} : 'b rel) : 'c rel =
    let
      val cmp = #compare outOrd
      val outMap =
        V4PMap.foldl (fn (a, wa, acc1) =>
          V4PMap.foldl (fn (b, wb, acc2) =>
            addWeight cmp (acc2, combine (a, b), K.mul (wa, wb))) acc1 m2) V4PMap.empty m1
    in
      {ord = outOrd, map = outMap}
    end

  fun buildKeyIndex (keyFn : 'x -> 'k) (keyOrd : 'k OrdHash.t) (m : ('x, K.w) V4PMap.tree)
                    : ('k, ('x * K.w) list) V4PMap.tree =
    let
      val kCmp = #compare keyOrd
    in
      V4PMap.foldl (fn (x, w, acc) =>
        let
          val k = keyFn x
        in
          V4PMap.insertWith kCmp (fn (old, new) => new @ old) (acc, k, [(x, w)])
        end) V4PMap.empty m
    end

  fun equijoin {leftKey, rightKey, keyOrd, combine, outOrd}
               (r1 : 'a rel, r2 : 'b rel) : 'c rel =
    let
      val kCmp = #compare keyOrd
      val outCmp = #compare outOrd
      val m1 = #map r1
      val m2 = #map r2
      val outMap =
        if V4PMap.numItems m1 <= V4PMap.numItems m2 then
          let
            val idx1 = buildKeyIndex leftKey keyOrd m1
          in
            V4PMap.foldl (fn (b, wb, acc1) =>
              case V4PMap.find kCmp (idx1, rightKey b) of
                NONE => acc1
              | SOME matches =>
                  List.foldl (fn ((a, wa), acc2) =>
                    addWeight outCmp (acc2, combine (a, b), K.mul (wa, wb))) acc1 matches)
              V4PMap.empty m2
          end
        else
          let
            val idx2 = buildKeyIndex rightKey keyOrd m2
          in
            V4PMap.foldl (fn (a, wa, acc1) =>
              case V4PMap.find kCmp (idx2, leftKey a) of
                NONE => acc1
              | SOME matches =>
                  List.foldl (fn ((b, wb), acc2) =>
                    addWeight outCmp (acc2, combine (a, b), K.mul (wa, wb))) acc1 matches)
              V4PMap.empty m1
          end
    in
      {ord = outOrd, map = outMap}
    end

  fun naturalJoin spec pair = equijoin spec pair

  fun thetaJoin {pred, combine, outOrd}
                ({map = m1, ...} : 'a rel, {map = m2, ...} : 'b rel) : 'c rel =
    let
      val outCmp = #compare outOrd
      val outMap =
        V4PMap.foldl (fn (a, wa, acc1) =>
          V4PMap.foldl (fn (b, wb, acc2) =>
            if pred (a, b) then
              addWeight outCmp (acc2, combine (a, b), K.mul (wa, wb))
            else acc2) acc1 m2) V4PMap.empty m1
    in
      {ord = outOrd, map = outMap}
    end

  fun semijoin {leftKey, rightKey, keyOrd}
               ({ord, map = m1} : 'a rel, {map = m2, ...} : 'b rel) : 'a rel =
    let
      val kCmp = #compare keyOrd
      val rCmp = #compare ord
      val keySet =
        V4PMap.foldl (fn (b, _, acc) =>
          V4PMap.insert kCmp (acc, rightKey b, ())) V4PMap.empty m2
      val outMap =
        V4PMap.foldl (fn (a, wa, acc) =>
          case V4PMap.find kCmp (keySet, leftKey a) of
            SOME () => V4PMap.insert rCmp (acc, a, wa)
          | NONE => acc) V4PMap.empty m1
    in
      {ord = ord, map = outMap}
    end

  fun semijoinWeighted {leftKey, rightKey, keyOrd}
                       ({ord, map = m1} : 'a rel, {map = m2, ...} : 'b rel) : 'a rel =
    let
      val kCmp = #compare keyOrd
      val rCmp = #compare ord
      val keyWeights =
        V4PMap.foldl (fn (b, wb, acc) =>
          V4PMap.insertWith kCmp K.add (acc, rightKey b, wb)) V4PMap.empty m2
      val outMap =
        V4PMap.foldl (fn (a, wa, acc) =>
          case V4PMap.find kCmp (keyWeights, leftKey a) of
            SOME ws =>
              let val w = K.mul (wa, ws)
              in if K.isZero w then acc else V4PMap.insert rCmp (acc, a, w)
              end
          | NONE => acc) V4PMap.empty m1
    in
      {ord = ord, map = outMap}
    end

  fun antijoin {leftKey, rightKey, keyOrd}
               ({ord, map = m1} : 'a rel, {map = m2, ...} : 'b rel) : 'a rel =
    let
      val kCmp = #compare keyOrd
      val rCmp = #compare ord
      val keySet =
        V4PMap.foldl (fn (b, _, acc) =>
          V4PMap.insert kCmp (acc, rightKey b, ())) V4PMap.empty m2
      val outMap =
        V4PMap.foldl (fn (a, wa, acc) =>
          case V4PMap.find kCmp (keySet, leftKey a) of
            SOME () => acc
          | NONE => V4PMap.insert rCmp (acc, a, wa)) V4PMap.empty m1
    in
      {ord = ord, map = outMap}
    end

  fun leftJoin {leftKey, rightKey, keyOrd, combineSome, combineNone, outOrd}
               ({map = m1, ...} : 'a rel, {map = m2, ...} : 'b rel) : 'c rel =
    let
      val kCmp = #compare keyOrd
      val outCmp = #compare outOrd
      val idx2 = buildKeyIndex rightKey keyOrd m2
      val outMap =
        V4PMap.foldl (fn (a, wa, acc1) =>
          case V4PMap.find kCmp (idx2, leftKey a) of
            NONE => addWeight outCmp (acc1, combineNone a, wa)
          | SOME matches =>
              List.foldl (fn ((b, wb), acc2) =>
                addWeight outCmp (acc2, combineSome (a, b), K.mul (wa, wb))) acc1 matches)
          V4PMap.empty m1
    in
      {ord = outOrd, map = outMap}
    end

  fun rightJoin {leftKey, rightKey, keyOrd, combineSome, combineNone, outOrd}
                ({map = m1, ...} : 'a rel, {map = m2, ...} : 'b rel) : 'c rel =
    let
      val kCmp = #compare keyOrd
      val outCmp = #compare outOrd
      val idx1 = buildKeyIndex leftKey keyOrd m1
      val outMap =
        V4PMap.foldl (fn (b, wb, acc1) =>
          case V4PMap.find kCmp (idx1, rightKey b) of
            NONE => addWeight outCmp (acc1, combineNone b, wb)
          | SOME matches =>
              List.foldl (fn ((a, wa), acc2) =>
                addWeight outCmp (acc2, combineSome (a, b), K.mul (wa, wb))) acc1 matches)
          V4PMap.empty m2
    in
      {ord = outOrd, map = outMap}
    end

  fun fullJoin {leftKey, rightKey, keyOrd, combineBoth, combineLeft, combineRight, outOrd}
               ({map = m1, ...} : 'a rel, {map = m2, ...} : 'b rel) : 'c rel =
    let
      val kCmp = #compare keyOrd
      val outCmp = #compare outOrd
      val idx1 = buildKeyIndex leftKey keyOrd m1
      val idx2 = buildKeyIndex rightKey keyOrd m2
      val afterLeft =
        V4PMap.foldl (fn (a, wa, acc1) =>
          case V4PMap.find kCmp (idx2, leftKey a) of
            NONE => addWeight outCmp (acc1, combineLeft a, wa)
          | SOME matches =>
              List.foldl (fn ((b, wb), acc2) =>
                addWeight outCmp (acc2, combineBoth (a, b), K.mul (wa, wb))) acc1 matches)
          V4PMap.empty m1
      val outMap =
        V4PMap.foldl (fn (b, wb, acc1) =>
          case V4PMap.find kCmp (idx1, rightKey b) of
            NONE => addWeight outCmp (acc1, combineRight b, wb)
          | SOME _ => acc1) afterLeft m2
    in
      {ord = outOrd, map = outMap}
    end

  fun divide {projA, projB, keyAOrd, keyBOrd}
             ({map = m1, ...} : 'a rel, {map = m2, ...} : 'kb rel) : 'ka rel =
    let
      val aCmp = #compare keyAOrd
      val bCmp = #compare keyBOrd
      val sSet =
        V4PMap.foldl (fn (kb, _, acc) => V4PMap.insert bCmp (acc, kb, ())) V4PMap.empty m2
      val sCount = V4PMap.numItems sSet
    in
      if sCount = 0 then
        let
          val outMap =
            V4PMap.foldl (fn (a, _, acc) =>
              V4PMap.insert aCmp (acc, projA a, K.one)) V4PMap.empty m1
        in
          {ord = keyAOrd, map = outMap}
        end
      else
        let
          val grouped =
            V4PMap.foldl (fn (a, _, acc) =>
              let
                val kb = projB a
              in
                case V4PMap.find bCmp (sSet, kb) of
                  NONE => acc
                | SOME () =>
                    let
                      val ka = projA a
                      val prev =
                        case V4PMap.find aCmp (acc, ka) of
                          SOME bs => bs
                        | NONE => V4PMap.empty
                    in
                      V4PMap.insert aCmp (acc, ka, V4PMap.insert bCmp (prev, kb, ()))
                    end
              end) V4PMap.empty m1
          val outMap =
            V4PMap.foldl (fn (ka, bs, acc) =>
              if V4PMap.numItems bs = sCount then V4PMap.insert aCmp (acc, ka, K.one)
              else acc) V4PMap.empty grouped
        in
          {ord = keyAOrd, map = outMap}
        end
    end

  fun groupBy {key, keyOrd, agg, outOrd} ({map = m, ...} : 'a rel) : 'c rel =
    let
      val kCmp = #compare keyOrd
      val outCmp = #compare outOrd
      val grouped =
        V4PMap.foldr (fn (a, w, acc) =>
          V4PMap.insertWith kCmp (fn (old, new) => new @ old) (acc, key a, [(a, w)]))
          V4PMap.empty m
      val outMap =
        V4PMap.foldl (fn (k, items, acc) =>
          addWeight outCmp (acc, agg (k, items), K.one)) V4PMap.empty grouped
    in
      {ord = outOrd, map = outMap}
    end

  fun groupSumWith {key, keyOrd, weightToInt, value, combine, outOrd}
                   ({map = m, ...} : 'a rel) : 'c rel =
    let
      val kCmp = #compare keyOrd
      val outCmp = #compare outOrd
      val grouped =
        V4PMap.foldl (fn (a, w, acc) =>
          let
            val k = key a
            val wi = weightToInt w
            val dv = wi * value a
            val (cOld, sOld) =
              case V4PMap.find kCmp (acc, k) of
                SOME p => p
              | NONE => (0, 0)
          in
            V4PMap.insert kCmp (acc, k, (cOld + wi, sOld + dv))
          end) V4PMap.empty m
      val outMap =
        V4PMap.foldl (fn (k, (cnt, sumVal), acc) =>
          if cnt <> 0 then addWeight outCmp (acc, combine (k, sumVal), K.one)
          else acc) V4PMap.empty grouped
    in
      {ord = outOrd, map = outMap}
    end

  fun distinctSupport ({ord, map} : 'r rel) : 'r rel =
    let
      val cmp = #compare ord
      val m =
        V4PMap.foldl (fn (r, _, acc) => V4PMap.insert cmp (acc, r, K.one)) V4PMap.empty map
    in
      {ord = ord, map = m}
    end

  fun differenceSupport ({ord, map = m1} : 'r rel, {map = m2, ...} : 'r rel) : 'r rel =
    let
      val cmp = #compare ord
      val m =
        V4PMap.foldl (fn (r, w, acc) =>
          case V4PMap.find cmp (m2, r) of
            SOME _ => acc
          | NONE => V4PMap.insert cmp (acc, r, w)) V4PMap.empty m1
    in
      {ord = ord, map = m}
    end

  fun intersectWith (f : K.w * K.w -> K.w)
                    ({ord, map = m1} : 'r rel, {map = m2, ...} : 'r rel) : 'r rel =
    let
      val cmp = #compare ord
      val m =
        if V4PMap.numItems m1 <= V4PMap.numItems m2 then
          V4PMap.foldl (fn (r, w1, acc) =>
            case V4PMap.find cmp (m2, r) of
              NONE => acc
            | SOME w2 => setWeight cmp (acc, r, f (w1, w2))) V4PMap.empty m1
        else
          V4PMap.foldl (fn (r, w2, acc) =>
            case V4PMap.find cmp (m1, r) of
              NONE => acc
            | SOME w1 => setWeight cmp (acc, r, f (w1, w2))) V4PMap.empty m2
    in
      {ord = ord, map = m}
    end

  fun intersect pair = intersectWith K.mul pair

  fun explode (outOrd : 'c OrdHash.t) (extract : 'a -> 'b list) (combine : 'a * 'b -> 'c)
              ({map = m, ...} : 'a rel) : 'c rel =
    let
      val cmp = #compare outOrd
      val outMap =
        V4PMap.foldl (fn (a, w, acc1) =>
          List.foldl (fn (b, acc2) =>
            addWeight cmp (acc2, combine (a, b), w)) acc1 (extract a)) V4PMap.empty m
    in
      {ord = outOrd, map = outMap}
    end

  fun foldl (f : 'r * K.w * 'acc -> 'acc) (init : 'acc) ({map, ...} : 'r rel) : 'acc =
    V4PMap.foldl f init map

  fun app (f : 'r * K.w -> unit) ({map, ...} : 'r rel) : unit =
    V4PMap.foldl (fn (r, w, ()) => f (r, w)) () map
end

functor SignedKRelFn (structure K : SIGNED_SEMIRING) :> SIGNED_K_REL where type weight = K.w =
struct
  structure Base = KRelFn (structure K = K)
  open Base

  fun negate (rel : 'r rel) : 'r rel =
    let
      val ord = ordOf rel
    in
      fromWeightedList ord
        (List.map (fn (r, w) => (r, K.neg w)) (toWeightedList rel))
    end

  fun sub (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    add (r1, negate r2)
end

structure BoolRel = KRelFn (structure K = BoolSemiring)
structure NatRel = KRelFn (structure K = NatSemiring)
structure TropicalRel = KRelFn (structure K = TropicalSemiring)
structure WhyRel = KRelFn (structure K = WhySemiring)

structure ZRel :> DBSP_REL =
struct
  structure Base = SignedKRelFn (structure K = ZSemiring)
  open Base

  fun distinct (rel : 'a rel) : 'a rel =
    let
      val ord = ordOf rel
      val items =
        foldl (fn (r, w, acc) => if w > 0 then (r, 1) :: acc else acc) [] rel
    in
      fromWeightedList ord items
    end

  fun groupSum {key, keyOrd, value, combine, outOrd} (rel : 'a rel) : 'c rel =
    groupSumWith {
      key = key,
      keyOrd = keyOrd,
      weightToInt = fn w => w,
      value = value,
      combine = combine,
      outOrd = outOrd
    } rel

  fun groupSumReal {key, keyOrd, value, combine, outOrd} (rel : 'a rel) : 'c rel =
    let
      val kCmp = #compare keyOrd
      val grouped =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val dv = Real.fromInt w * value a
            val (cOld, sOld) =
              case V4PMap.find kCmp (acc, k) of
                SOME p => p
              | NONE => (0, 0.0)
          in
            V4PMap.insert kCmp (acc, k, (cOld + w, sOld + dv))
          end) V4PMap.empty rel
      val items =
        V4PMap.foldl (fn (k, (cnt, sumVal), acc) =>
          if cnt <> 0 then (combine (k, sumVal), 1) :: acc else acc) [] grouped
    in
      fromWeightedList outOrd items
    end

  fun selectDelta pred dR = select pred dR
  fun projectDelta outOrd f dR = project outOrd f dR

  fun joinDelta spec (r, dr, s, ds) =
    let
      val t1 = equijoin spec (dr, s)
      val t2 = equijoin spec (r, ds)
      val t3 = equijoin spec (dr, ds)
    in
      add (add (t1, t2), t3)
    end

  datatype ('a, 'b, 'k, 'c) join_state = JoinState of {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combine : 'a * 'b -> 'c,
    outOrd : 'c OrdHash.t,
    leftIdx : ('k, 'a rel) V4PMap.tree,
    rightIdx : ('k, 'b rel) V4PMap.tree
  }

  fun indexRelByKey (keyFn : 'x -> 'k) (keyOrd : 'k OrdHash.t) (xOrd : 'x OrdHash.t) (r : 'x rel)
                    : ('k, 'x rel) V4PMap.tree =
    let
      val kCmp = #compare keyOrd
    in
      foldl (fn (x, w, acc) =>
        let
          val k = keyFn x
          val prev =
            case V4PMap.find kCmp (acc, k) of
              SOME subRel => subRel
            | NONE => empty xOrd
          val updated = add (prev, singleton xOrd (x, w))
        in
          if isEmpty updated then V4PMap.remove kCmp (acc, k)
          else V4PMap.insert kCmp (acc, k, updated)
        end) V4PMap.empty r
    end

  fun applyDeltaToKeyIndex (keyFn : 'x -> 'k) (keyOrd : 'k OrdHash.t) (xOrd : 'x OrdHash.t)
                           (idx : ('k, 'x rel) V4PMap.tree) (dRel : 'x rel)
                           : ('k, 'x rel) V4PMap.tree =
    let
      val kCmp = #compare keyOrd
    in
      foldl (fn (x, w, acc) =>
        let
          val k = keyFn x
          val prev =
            case V4PMap.find kCmp (acc, k) of
              SOME subRel => subRel
            | NONE => empty xOrd
          val updated = add (prev, singleton xOrd (x, w))
        in
          if isEmpty updated then V4PMap.remove kCmp (acc, k)
          else V4PMap.insert kCmp (acc, k, updated)
        end) idx dRel
    end

  fun joinDeltaAgainstIndex (keyFn : 'x -> 'k) (keyOrd : 'k OrdHash.t)
                            (combine : 'x * 'y -> 'c) (outOrd : 'c OrdHash.t)
                            (dx : 'x rel) (yIdx : ('k, 'y rel) V4PMap.tree)
                            (flipMul : bool) : 'c rel =
    let
      val kCmp = #compare keyOrd
      val acc =
        foldl (fn (x, wx, acc1) =>
          case V4PMap.find kCmp (yIdx, keyFn x) of
            NONE => acc1
          | SOME bucket =>
              foldl (fn (y, wy, acc2) =>
                let
                  val w = if flipMul then wy * wx else wx * wy
                in
                  (combine (x, y), w) :: acc2
                end) acc1 bucket) [] dx
    in
      fromWeightedList outOrd acc
    end

  fun initJoin {leftKey, rightKey, keyOrd, combine, outOrd} (r0 : 'a rel, s0 : 'b rel) =
    let
      val leftIdx = indexRelByKey leftKey keyOrd (ordOf r0) r0
      val rightIdx = indexRelByKey rightKey keyOrd (ordOf s0) s0
      val out0 = equijoin {
        leftKey = leftKey,
        rightKey = rightKey,
        keyOrd = keyOrd,
        combine = combine,
        outOrd = outOrd
      } (r0, s0)
      val st = JoinState {
        leftKey = leftKey,
        rightKey = rightKey,
        keyOrd = keyOrd,
        combine = combine,
        outOrd = outOrd,
        leftIdx = leftIdx,
        rightIdx = rightIdx
      }
    in
      (st, out0)
    end

  fun stepJoin (JoinState st, dL : 'a rel, dR : 'b rel) =
    let
      val {leftKey, rightKey, keyOrd, combine, outOrd, leftIdx, rightIdx} = st
      val dL_S = joinDeltaAgainstIndex leftKey keyOrd combine outOrd dL rightIdx false
      val L_dR = joinDeltaAgainstIndex rightKey keyOrd (fn (b, a) => combine (a, b)) outOrd dR leftIdx true
      val dL_dR = equijoin {
        leftKey = leftKey,
        rightKey = rightKey,
        keyOrd = keyOrd,
        combine = combine,
        outOrd = outOrd
      } (dL, dR)
      val dOut = add (add (dL_S, L_dR), dL_dR)
      val leftIdx' = applyDeltaToKeyIndex leftKey keyOrd (ordOf dL) leftIdx dL
      val rightIdx' = applyDeltaToKeyIndex rightKey keyOrd (ordOf dR) rightIdx dR
      val st' = JoinState {
        leftKey = leftKey,
        rightKey = rightKey,
        keyOrd = keyOrd,
        combine = combine,
        outOrd = outOrd,
        leftIdx = leftIdx',
        rightIdx = rightIdx'
      }
    in
      (st', dOut)
    end

  datatype ('a, 'k, 'c) group_sum_state = GroupSumState of {
    key : 'a -> 'k,
    keyOrd : 'k OrdHash.t,
    value : 'a -> int,
    combine : 'k * int -> 'c,
    outOrd : 'c OrdHash.t,
    groups : ('k, int * int) V4PMap.tree
  }

  fun initGroupSum {key, keyOrd, value, combine, outOrd} (r0 : 'a rel) =
    let
      val kCmp = #compare keyOrd
      val groups0 =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (cOld, sOld) =
              case V4PMap.find kCmp (acc, k) of
                SOME p => p
              | NONE => (0, 0)
            val cNew = cOld + w
            val sNew = sOld + w * value a
          in
            if cNew = 0 andalso sNew = 0 then V4PMap.remove kCmp (acc, k)
            else V4PMap.insert kCmp (acc, k, (cNew, sNew))
          end) V4PMap.empty r0
      val outItems =
        V4PMap.foldl (fn (k, (cnt, sumVal), acc) =>
          if cnt <> 0 then (combine (k, sumVal), 1) :: acc else acc) [] groups0
      val st = GroupSumState {
        key = key,
        keyOrd = keyOrd,
        value = value,
        combine = combine,
        outOrd = outOrd,
        groups = groups0
      }
    in
      (st, fromWeightedList outOrd outItems)
    end

  fun groupSumDelta (GroupSumState st, dR : 'a rel) =
    let
      val {key, keyOrd, value, combine, outOrd, groups} = st
      val kCmp = #compare keyOrd
      val touched =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (dcOld, dsOld) =
              case V4PMap.find kCmp (acc, k) of
                SOME p => p
              | NONE => (0, 0)
          in
            V4PMap.insert kCmp (acc, k, (dcOld + w, dsOld + w * value a))
          end) V4PMap.empty dR
      val (groups', outItems) =
        V4PMap.foldl (fn (k, (dc, ds), (gAcc, oAcc)) =>
          let
            val (cOld, sOld) =
              case V4PMap.find kCmp (gAcc, k) of
                SOME p => p
              | NONE => (0, 0)
            val cNew = cOld + dc
            val sNew = sOld + ds
            val gNext =
              if cNew = 0 andalso sNew = 0 then V4PMap.remove kCmp (gAcc, k)
              else V4PMap.insert kCmp (gAcc, k, (cNew, sNew))
            val oNext =
              if cOld <> 0 andalso cNew <> 0 andalso sOld = sNew then oAcc
              else
                let
                  val o1 = if cOld <> 0 then (combine (k, sOld), ~1) :: oAcc else oAcc
                  val o2 = if cNew <> 0 then (combine (k, sNew), 1) :: o1 else o1
                in
                  o2
                end
          in
            (gNext, oNext)
          end) (groups, []) touched
      val st' = GroupSumState {
        key = key,
        keyOrd = keyOrd,
        value = value,
        combine = combine,
        outOrd = outOrd,
        groups = groups'
      }
    in
      (st', fromWeightedList outOrd outItems)
    end

  datatype ('a, 'k, 'c) group_sum_real_state = GroupSumRealState of {
    key : 'a -> 'k,
    keyOrd : 'k OrdHash.t,
    value : 'a -> real,
    combine : 'k * real -> 'c,
    outOrd : 'c OrdHash.t,
    groups : ('k, int * real) V4PMap.tree
  }

  fun initGroupSumReal {key, keyOrd, value, combine, outOrd} (r0 : 'a rel) =
    let
      val kCmp = #compare keyOrd
      val groups0 =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (cOld, sOld) =
              case V4PMap.find kCmp (acc, k) of
                SOME p => p
              | NONE => (0, 0.0)
            val cNew = cOld + w
            val sNew = sOld + Real.fromInt w * value a
          in
            if cNew = 0 andalso Real.== (sNew, 0.0) then V4PMap.remove kCmp (acc, k)
            else V4PMap.insert kCmp (acc, k, (cNew, sNew))
          end) V4PMap.empty r0
      val outItems =
        V4PMap.foldl (fn (k, (cnt, sumVal), acc) =>
          if cnt <> 0 then (combine (k, sumVal), 1) :: acc else acc) [] groups0
      val st = GroupSumRealState {
        key = key,
        keyOrd = keyOrd,
        value = value,
        combine = combine,
        outOrd = outOrd,
        groups = groups0
      }
    in
      (st, fromWeightedList outOrd outItems)
    end

  fun groupSumRealDelta (GroupSumRealState st, dR : 'a rel) =
    let
      val {key, keyOrd, value, combine, outOrd, groups} = st
      val kCmp = #compare keyOrd
      val touched =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (dcOld, dsOld) =
              case V4PMap.find kCmp (acc, k) of
                SOME p => p
              | NONE => (0, 0.0)
          in
            V4PMap.insert kCmp (acc, k, (dcOld + w, dsOld + Real.fromInt w * value a))
          end) V4PMap.empty dR
      val (groups', outItems) =
        V4PMap.foldl (fn (k, (dc, ds), (gAcc, oAcc)) =>
          let
            val (cOld, sOld) =
              case V4PMap.find kCmp (gAcc, k) of
                SOME p => p
              | NONE => (0, 0.0)
            val cNew = cOld + dc
            val sNew = sOld + ds
            val gNext =
              if cNew = 0 andalso Real.== (sNew, 0.0) then V4PMap.remove kCmp (gAcc, k)
              else V4PMap.insert kCmp (gAcc, k, (cNew, sNew))
            val oNext =
              if cOld <> 0 andalso cNew <> 0 andalso #compare OrdHash.realTotal (sOld, sNew) = EQUAL then oAcc
              else
                let
                  val o1 = if cOld <> 0 then (combine (k, sOld), ~1) :: oAcc else oAcc
                  val o2 = if cNew <> 0 then (combine (k, sNew), 1) :: o1 else o1
                in
                  o2
                end
          in
            (gNext, oNext)
          end) (groups, []) touched
      val st' = GroupSumRealState {
        key = key,
        keyOrd = keyOrd,
        value = value,
        combine = combine,
        outOrd = outOrd,
        groups = groups'
      }
    in
      (st', fromWeightedList outOrd outItems)
    end

  datatype 'a distinct_state = DistinctState of {
    ord : 'a OrdHash.t,
    counts : 'a rel
  }

  fun initDistinct (ord : 'a OrdHash.t) (r0 : 'a rel) =
    (DistinctState {ord = ord, counts = r0}, distinct r0)

  fun distinctDelta (DistinctState {ord, counts}, dR : 'a rel) =
    let
      val counts' = add (counts, dR)
      val outItems =
        foldl (fn (row, dz, acc) =>
          let
            val oldZ = weight counts row
            val newZ = oldZ + dz
            val oldBit = if oldZ > 0 then 1 else 0
            val newBit = if newZ > 0 then 1 else 0
            val dBit = newBit - oldBit
          in
            if dBit <> 0 then (row, dBit) :: acc else acc
          end) [] dR
    in
      (DistinctState {ord = ord, counts = counts'}, fromWeightedList ord outItems)
    end
end

structure V4Agg :> V4_AGG =
struct
  fun count xs = List.length xs

  fun countWeighted xs =
    List.foldl (fn ((_, w), acc) => acc + w) 0 xs

  fun sumInt get xs =
    List.foldl (fn ((a, _), acc) => acc + get a) 0 xs

  fun sumWeightedInt get xs =
    List.foldl (fn ((a, w), acc) => acc + w * get a) 0 xs

  fun sumReal get xs =
    List.foldl (fn ((a, _), acc) => acc + get a) 0.0 xs

  fun sumWeightedReal get xs =
    List.foldl (fn ((a, w), acc) => acc + Real.fromInt w * get a) 0.0 xs

  fun toRealVec get xs =
    Vector.fromList (List.map (fn (a, _) => get a) xs)

  fun mean get xs =
    case xs of
      [] => 0.0 / 0.0
    | _ => #mean (Stats.summarize (toRealVec get xs))

  fun minBy get cmp xs =
    case xs of
      [] => NONE
    | (a0, _) :: rest =>
        SOME (List.foldl (fn ((a, _), best) =>
          let val v = get a
          in case cmp (v, best) of LESS => v | _ => best
          end) (get a0) rest)

  fun maxBy get cmp xs =
    case xs of
      [] => NONE
    | (a0, _) :: rest =>
        SOME (List.foldl (fn ((a, _), best) =>
          let val v = get a
          in case cmp (v, best) of GREATER => v | _ => best
          end) (get a0) rest)

  fun std get xs =
    case xs of
      [] => 0.0 / 0.0
    | _ => #sd (Stats.summarize (toRealVec get xs))

  fun variance get xs =
    case xs of
      [] => 0.0 / 0.0
    | _ => #variance (Stats.summarize (toRealVec get xs))

  fun median get xs =
    case xs of
      [] => 0.0 / 0.0
    | _ => #median (Stats.summarize (toRealVec get xs))

  fun quantile qt get p xs =
    case xs of
      [] => 0.0 / 0.0
    | _ => Stats.quantile qt (toRealVec get xs, p)

  fun first xs =
    case xs of
      [] => NONE
    | (a, _) :: _ => SOME a

  fun last xs =
    case List.rev xs of
      [] => NONE
    | (a, _) :: _ => SOME a

  fun collect xs = List.map #1 xs

  fun the get eq xs =
    case xs of
      [] => raise Fail "V4Agg.the: empty group"
    | (a0, _) :: rest =>
        let
          val v0 = get a0
          val allEq = List.all (fn (a, _) => eq (v0, get a)) rest
        in
          if allEq then v0 else raise Fail "V4Agg.the: non-unique value in group"
        end

  fun foldRows f init xs =
    List.foldl (fn ((a, _), acc) => f (a, acc)) init xs
end

structure V4Window :> V4_WINDOW =
struct
  datatype rolling_agg = RollMean | RollSum | RollMin | RollMax | RollStd
  datatype asof_dir = AsofBackward | AsofForward | AsofNearest

  fun orderBy cmp rows = ListSort.sort cmp rows

  fun orderByList cmps rows =
    ListSort.sort (OrdHash.chain cmps) rows

  fun head n rows =
    if n <= 0 then []
    else
      let
        fun go (_, [], acc) = List.rev acc
          | go (0, _, acc) = List.rev acc
          | go (k, x :: xs, acc) = go (k - 1, xs, x :: acc)
      in
        go (n, rows, [])
      end

  fun tail n rows =
    if n <= 0 then []
    else
      let
        val len = List.length rows
        val dropN = Int.max (0, len - n)
      in
        List.drop (rows, dropN)
      end

  fun slice (start, len) rows =
    if len <= 0 then []
    else
      let
        val s = Int.max (0, start)
        val total = List.length rows
      in
        if s >= total then []
        else head len (List.drop (rows, s))
      end

  fun dropDuplicates (kOrd : 'k OrdHash.t, get : 'a -> 'k) (rows : 'a list) : 'a list =
    let
      val kCmp = #compare kOrd
      fun go ([], _, acc) = List.rev acc
        | go (x :: xs, seen, acc) =
            let
              val k = get x
            in
              case V4PMap.find kCmp (seen, k) of
                SOME () => go (xs, seen, acc)
              | NONE => go (xs, V4PMap.insert kCmp (seen, k, ()), x :: acc)
            end
    in
      go (rows, V4PMap.empty, [])
    end

  fun sampleList {n, seed, replace} (rows : 'a list) : 'a list =
    let
      val arr = Array.fromList rows
      val m = Array.length arr
    in
      if m = 0 orelse n <= 0 then []
      else if replace then
        let
          fun go (0, _, acc) = List.rev acc
            | go (k, g, acc) =
                let
                  val (idx, g') = Random.int (0, m - 1) g
                in
                  go (k - 1, g', Array.sub (arr, idx) :: acc)
                end
        in
          go (n, Random.fromSeed seed, [])
        end
      else
        let
          val takeN = Int.min (n, m)
          fun go (i, g, acc) =
            if i >= takeN then List.rev acc
            else
              let
                val (j, g') = Random.int (i, m - 1) g
                val tmp = Array.sub (arr, i)
                val picked = Array.sub (arr, j)
              in
                Array.update (arr, j, tmp);
                Array.update (arr, i, picked);
                go (i + 1, g', picked :: acc)
              end
        in
          go (0, Random.fromSeed seed, [])
        end
    end

  fun partitionRun {partitionBy, partOrd} (rows : 'a list)
                   (perPart : 'a list -> 'b list) : 'b list =
    let
      val total = List.length rows
    in
      if total = 0 then []
      else
        let
          val pCmp = #compare partOrd
          fun collect (_, [], partMap) = partMap
            | collect (idx, x :: xs, partMap) =
                let
                  val p = partitionBy x
                in
                  collect (idx + 1, xs,
                    V4PMap.insertWith pCmp (fn (old, new) => new @ old)
                      (partMap, p, [(idx, x)]))
                end
          val partMap = collect (0, rows, V4PMap.empty)
          val outArr = Array.array (total, NONE : 'b option)
          val () =
            V4PMap.foldl (fn (_, revPairs, ()) =>
              let
                val pairs = List.rev revPairs
                val idxs = List.map #1 pairs
                val vals = List.map #2 pairs
                val res = perPart vals
              in
                ListPair.appEq (fn (i, b) => Array.update (outArr, i, SOME b)) (idxs, res)
              end) () partMap
        in
          List.tabulate (total, fn i => valOf (Array.sub (outArr, i)))
        end
    end

  fun rowNumber spec rows =
    partitionRun spec rows (fn partRows =>
      let
        fun go (_, []) = []
          | go (i, r :: rs) = (r, i) :: go (i + 1, rs)
      in
        go (1, partRows)
      end)

  fun rank {partitionBy, partOrd, orderBy = cmp} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      let
        fun go (_, _, _, []) = []
          | go (pos, curRank, prevOpt, r :: rs) =
              let
                val rk =
                  case prevOpt of
                    NONE => 1
                  | SOME prev => if cmp (prev, r) = EQUAL then curRank else pos
              in
                (r, rk) :: go (pos + 1, rk, SOME r, rs)
              end
      in
        go (1, 1, NONE, partRows)
      end)

  fun denseRank {partitionBy, partOrd, orderBy = cmp} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      let
        fun go (_, _, []) = []
          | go (curRank, prevOpt, r :: rs) =
              let
                val rk =
                  case prevOpt of
                    NONE => 1
                  | SOME prev => if cmp (prev, r) = EQUAL then curRank else curRank + 1
              in
                (r, rk) :: go (rk, SOME r, rs)
              end
      in
        go (1, NONE, partRows)
      end)

  fun lag {partitionBy, partOrd, offset, get} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      let
        val vec = Vector.fromList partRows
        val n = Vector.length vec
      in
        List.tabulate (n, fn i =>
          let
            val r = Vector.sub (vec, i)
            val src = i - offset
            val vOpt =
              if src >= 0 andalso src < n then SOME (get (Vector.sub (vec, src)))
              else NONE
          in
            (r, vOpt)
          end)
      end)

  fun lead {partitionBy, partOrd, offset, get} rows =
    lag {partitionBy = partitionBy, partOrd = partOrd, offset = ~offset, get = get} rows

  fun cumsum {partitionBy, partOrd, get} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      let
        fun go (_, []) = []
          | go (acc, r :: rs) =
              let val acc' = acc + get r
              in (r, acc') :: go (acc', rs)
              end
      in
        go (0.0, partRows)
      end)

  fun cumprod {partitionBy, partOrd, get} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      let
        fun go (_, []) = []
          | go (acc, r :: rs) =
              let val acc' = acc * get r
              in (r, acc') :: go (acc', rs)
              end
      in
        go (1.0, partRows)
      end)

  fun cummin {partitionBy, partOrd, get} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      case partRows of
        [] => []
      | r0 :: rest =>
          let
            val v0 = get r0
            fun go (_, []) = []
              | go (best, r :: rs) =
                  let
                    val v = get r
                    val best' =
                      case #compare OrdHash.realTotal (v, best) of
                        LESS => v
                      | _ => best
                  in
                    (r, best') :: go (best', rs)
                  end
          in
            (r0, v0) :: go (v0, rest)
          end)

  fun cummax {partitionBy, partOrd, get} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      case partRows of
        [] => []
      | r0 :: rest =>
          let
            val v0 = get r0
            fun go (_, []) = []
              | go (best, r :: rs) =
                  let
                    val v = get r
                    val best' =
                      case #compare OrdHash.realTotal (v, best) of
                        GREATER => v
                      | _ => best
                  in
                    (r, best') :: go (best', rs)
                  end
          in
            (r0, v0) :: go (v0, rest)
          end)

  fun evalWindowAgg (agg : rolling_agg) (vals : real Vector.vector) (lo : int) (hi : int) : real option =
    let
      val cnt = hi - lo + 1
    in
      if cnt <= 0 then NONE
      else
        case agg of
          RollSum =>
            let
              fun loop (i, s) = if i > hi then s else loop (i + 1, s + Vector.sub (vals, i))
            in
              SOME (loop (lo, 0.0))
            end
        | RollMean =>
            let
              fun loop (i, s) = if i > hi then s else loop (i + 1, s + Vector.sub (vals, i))
            in
              SOME (loop (lo, 0.0) / Real.fromInt cnt)
            end
        | RollMin =>
            let
              fun loop (i, m) =
                if i > hi then m
                else
                  let val v = Vector.sub (vals, i)
                  in loop (i + 1, if Real.isNan m orelse Real.isNan v then 0.0 / 0.0 else Real.min (m, v))
                  end
            in
              SOME (loop (lo + 1, Vector.sub (vals, lo)))
            end
        | RollMax =>
            let
              fun loop (i, m) =
                if i > hi then m
                else
                  let val v = Vector.sub (vals, i)
                  in loop (i + 1, if Real.isNan m orelse Real.isNan v then 0.0 / 0.0 else Real.max (m, v))
                  end
            in
              SOME (loop (lo + 1, Vector.sub (vals, lo)))
            end
        | RollStd =>
            if cnt < 2 then NONE
            else
              let
                fun welford (i, k, mean, m2) =
                  if i > hi then Math.sqrt (m2 / Real.fromInt (cnt - 1))
                  else
                    let
                      val x = Vector.sub (vals, i)
                      val k' = k + 1
                      val d1 = x - mean
                      val mean' = mean + d1 / Real.fromInt k'
                      val d2 = x - mean'
                    in
                      welford (i + 1, k', mean', m2 + d1 * d2)
                    end
              in
                SOME (welford (lo, 0, 0.0, 0.0))
              end
    end

  fun rollingCount {partitionBy, partOrd, window, minPeriods, agg, get} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      let
        val vec = Vector.fromList partRows
        val vals = Vector.map get vec
        val n = Vector.length vec
        val reqMin = Int.max (1, minPeriods)
      in
        List.tabulate (n, fn i =>
          let
            val r = Vector.sub (vec, i)
            val res =
              if window <= 0 then NONE
              else
                let
                  val lo = Int.max (0, i - window + 1)
                  val cnt = i - lo + 1
                in
                  if cnt < reqMin then NONE
                  else evalWindowAgg agg vals lo i
                end
          in
            (r, res)
          end)
      end)

  fun rollingRange {partitionBy, partOrd, time, windowSpan, minPeriods, agg, get} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      let
        val vec = Vector.fromList partRows
        val times = Vector.map time vec
        val vals = Vector.map get vec
        val n = Vector.length vec
        val reqMin = Int.max (1, minPeriods)
      in
        List.tabulate (n, fn i =>
          let
            val r = Vector.sub (vec, i)
            val ti = Vector.sub (times, i)
            fun findLo (j, accLo) =
              if j < 0 then accLo
              else
                let
                  val tj = Vector.sub (times, j)
                in
                  if Real.isNan ti orelse Real.isNan tj then accLo
                  else if tj >= ti - windowSpan andalso tj <= ti then findLo (j - 1, j)
                  else accLo
                end
            val res =
              if windowSpan < 0.0 orelse Real.isNan ti then NONE
              else
                let
                  val lo = findLo (i, i + 1)
                  val cnt = i - lo + 1
                in
                  if cnt < reqMin then NONE
                  else evalWindowAgg agg vals lo i
                end
          in
            (r, res)
          end)
      end)

  fun asofJoin {leftPart, rightPart, partOrd, leftTime, rightTime, direction, tolerance, combine}
               (leftRows : 'a list, rightRows : 'b list) : 'c list =
    let
      val pCmp = #compare partOrd
      val realCmp = #compare OrdHash.realTotal
      val rightGroups =
        List.foldl (fn (b, acc) =>
          V4PMap.insertWith pCmp (fn (old, new) => new @ old) (acc, rightPart b, [b]))
          V4PMap.empty rightRows
      val rightArrays =
        V4PMap.foldl (fn (p, revList, acc) =>
          let
            val sorted =
              ListSort.sort (fn (b1, b2) => realCmp (rightTime b1, rightTime b2)) (List.rev revList)
          in
            V4PMap.insert pCmp (acc, p, Vector.fromList sorted)
          end) V4PMap.empty rightGroups

      fun withinTol (dt : real) : bool =
        case tolerance of
          NONE => true
        | SOME tol => dt >= 0.0 andalso dt <= tol

      fun findBackward (vec : 'b Vector.vector) (t : real) : 'b option =
        let
          val n = Vector.length vec
          fun search (lo, hi, best) =
            if lo > hi then best
            else
              let
                val mid = lo + (hi - lo) div 2
                val rt = rightTime (Vector.sub (vec, mid))
              in
                if Real.isNan rt then search (lo, mid - 1, best)
                else if rt <= t then search (mid + 1, hi, SOME mid)
                else search (lo, mid - 1, best)
              end
        in
          case search (0, n - 1, NONE) of
            NONE => NONE
          | SOME idx =>
              let val b = Vector.sub (vec, idx)
              in if withinTol (t - rightTime b) then SOME b else NONE
              end
        end

      fun findForward (vec : 'b Vector.vector) (t : real) : 'b option =
        let
          val n = Vector.length vec
          fun search (lo, hi, best) =
            if lo > hi then best
            else
              let
                val mid = lo + (hi - lo) div 2
                val rt = rightTime (Vector.sub (vec, mid))
              in
                if Real.isNan rt then search (lo, mid - 1, best)
                else if rt >= t then search (lo, mid - 1, SOME mid)
                else search (mid + 1, hi, best)
              end
        in
          case search (0, n - 1, NONE) of
            NONE => NONE
          | SOME idx =>
              let val b = Vector.sub (vec, idx)
              in if withinTol (rightTime b - t) then SOME b else NONE
              end
        end

      fun findNearest (vec : 'b Vector.vector) (t : real) : 'b option =
        case (findBackward vec t, findForward vec t) of
          (NONE, NONE) => NONE
        | (SOME b, NONE) => SOME b
        | (NONE, SOME f) => SOME f
        | (SOME b, SOME f) =>
            let
              val db = Real.abs (t - rightTime b)
              val df = Real.abs (rightTime f - t)
            in
              if db <= df then SOME b else SOME f
            end
    in
      List.map (fn a =>
        let
          val t = leftTime a
          val matchOpt =
            if Real.isNan t then NONE
            else
              case V4PMap.find pCmp (rightArrays, leftPart a) of
                NONE => NONE
              | SOME vec =>
                  if Vector.length vec = 0 then NONE
                  else
                    case direction of
                      AsofBackward => findBackward vec t
                    | AsofForward => findForward vec t
                    | AsofNearest => findNearest vec t
        in
          combine (a, matchOpt)
        end) leftRows
    end

  fun ffill {partitionBy, partOrd, get, set} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      let
        fun go (_, []) = []
          | go (lastOpt, r :: rs) =
              case get r of
                SOME v => r :: go (SOME v, rs)
              | NONE => set (r, lastOpt) :: go (lastOpt, rs)
      in
        go (NONE, partRows)
      end)

  fun bfill {partitionBy, partOrd, get, set} rows =
    partitionRun {partitionBy = partitionBy, partOrd = partOrd} rows (fn partRows =>
      let
        fun go (_, [], acc) = acc
          | go (nextOpt, r :: rs, acc) =
              case get r of
                SOME v => go (SOME v, rs, r :: acc)
              | NONE => go (nextOpt, rs, set (r, nextOpt) :: acc)
      in
        go (NONE, List.rev partRows, [])
      end)

  fun hstack combine (xs, ys) =
    ListPair.map combine (xs, ys)

  fun toCanonical {workload, ordered, columns, toCells} rows =
    {variant = "V4",
     workload = workload,
     ordered = ordered,
     columns = columns,
     rows = List.map toCells rows}
end

structure SchemaKey :> SCHEMA_KEY =
struct
  type 'r key_spec = {
    name : string,
    compare : 'r * 'r -> order,
    hasNaN : 'r -> bool,
    show : 'r -> string
  }

  fun make {name, get, ord} = {
    name = name,
    compare = fn (r1, r2) => #compare ord (get r1, get r2),
    hasNaN = fn r =>
      (ignore (#hash ord (get r)); false)
      handle OrdHash.NaNKey => true,
    show = fn r => #show ord (get r)
  }

  fun makeReal {name, get} = {
    name = name,
    compare = fn (r1, r2) => #compare OrdHash.realTotal (get r1, get r2),
    hasNaN = fn r => Real.isNan (get r),
    show = fn r => #show OrdHash.realTotal (get r)
  }

  fun makeWithNaN {name, get, ord, hasNaN} = {
    name = name,
    compare = fn (r1, r2) => #compare ord (get r1, get r2),
    hasNaN = fn r => hasNaN (get r),
    show = fn r => #show ord (get r)
  }
end

functor SchemaTableFn (structure Schema : SCHEMA)
  :> SCHEMA_TABLE where type row = Schema.row and type 'a bool_rel = 'a BoolRel.rel =
struct
  type row = Schema.row
  type 'a bool_rel = 'a BoolRel.rel

  datatype rolling_agg = RollMean | RollSum | RollMin | RollMax | RollStd
  datatype asof_dir = AsofBackward | AsofForward | AsofNearest

  exception KeyConflict of {keyName : string, existing : string, incoming : string}
  exception NaNKey = OrdHash.NaNKey
  exception MissingKey of string
  exception SchemaMismatch of string

  type key_index = Schema.key_spec * (row, row) V4PMap.tree

  datatype t = Table of {
    rel : row BoolRel.rel,
    indexes : key_index list,
    rejectNaN : bool
  }

  datatype ordered = Ordered of row list

  fun mkEmpty (strict : bool) : t =
    Table {
      rel = BoolRel.empty Schema.rowOrd,
      indexes = List.map (fn k => (k, V4PMap.empty)) Schema.keys,
      rejectNaN = strict
    }

  val empty : t = mkEmpty false
  val emptyStrict : t = mkEmpty true

  fun checkNoNaN (strict : bool) (r : row) : unit =
    if not strict then ()
    else if List.exists (fn k => #hasNaN k r) Schema.keys then raise NaNKey
    else ()

  fun withRejectNaN (strict : bool) (Table {rel, indexes, ...}) : t =
    let
      val () =
        if strict then
          BoolRel.app (fn (r, _) => checkNoNaN true r) rel
        else ()
    in
      Table {rel = rel, indexes = indexes, rejectNaN = strict}
    end

  fun rejectNaN (Table {rejectNaN = s, ...}) : bool = s

  fun eqRow (r1 : row, r2 : row) : bool =
    OrdHash.equal Schema.rowOrd (r1, r2)

  fun insertRaw (r : row, Table {rel, indexes, rejectNaN = strict}) : t =
    let
      val rel' = BoolRel.add (rel, BoolRel.singletonOne Schema.rowOrd r)
      val idxs' =
        List.map (fn (k, m) => (k, V4PMap.insert (#compare k) (m, r, r))) indexes
    in
      Table {rel = rel', indexes = idxs', rejectNaN = strict}
    end

  fun removeRaw (r : row, Table {rel, indexes, rejectNaN = strict}) : t =
    let
      val rel' = BoolRel.differenceSupport (rel, BoolRel.singletonOne Schema.rowOrd r)
      val idxs' =
        List.map (fn (k, m) =>
          case V4PMap.find (#compare k) (m, r) of
            SOME cur =>
              if eqRow (cur, r) then (k, V4PMap.remove (#compare k) (m, r))
              else (k, m)
          | NONE => (k, m)) indexes
    in
      Table {rel = rel', indexes = idxs', rejectNaN = strict}
    end

  fun insert (r : row, tbl as Table {rel, indexes, rejectNaN = strict}) : t =
    let
      val () = checkNoNaN strict r
      fun checkKeys [] = ()
        | checkKeys ((k, m) :: rest) =
            case V4PMap.find (#compare k) (m, r) of
              NONE => checkKeys rest
            | SOME existing =>
                if eqRow (existing, r) then checkKeys rest
                else
                  raise KeyConflict {
                    keyName = #name k,
                    existing = #show Schema.rowOrd existing,
                    incoming = #show Schema.rowOrd r
                  }
      val () = checkKeys indexes
    in
      if BoolRel.member rel r then tbl
      else insertRaw (r, tbl)
    end

  fun findCollidingRows (r : row) (indexes : key_index list) : row list =
    let
      fun addUnique (x, acc) =
        if List.exists (fn y => eqRow (x, y)) acc then acc else x :: acc
    in
      List.foldl (fn ((k, m), acc) =>
        case V4PMap.find (#compare k) (m, r) of
          NONE => acc
        | SOME existing => addUnique (existing, acc)) [] indexes
    end

  fun upsert (r : row, tbl as Table {indexes, rejectNaN = strict, ...}) : t =
    let
      val () = checkNoNaN strict r
      val collisions = findCollidingRows r indexes
      val tblCleared = List.foldl (fn (old, acc) => removeRaw (old, acc)) tbl collisions
    in
      insertRaw (r, tblCleared)
    end

  fun insertWith (merge : row * row -> row)
                 (r : row, tbl as Table {rel, indexes, rejectNaN = strict}) : t =
    let
      val () = checkNoNaN strict r
      val collisions = findCollidingRows r indexes
    in
      case collisions of
        [] =>
          if BoolRel.member rel r then tbl
          else insertRaw (r, tbl)
      | [existing] =>
          let
            val merged = merge (existing, r)
            val () = checkNoNaN strict merged
            val tblCleared = removeRaw (existing, tbl)
          in
            insert (merged, tblCleared)
          end
      | many =>
          let
            val merged = List.foldl (fn (ex, acc) => merge (ex, acc)) r many
            val () = checkNoNaN strict merged
            val tblCleared = List.foldl (fn (ex, acc) => removeRaw (ex, acc)) tbl many
          in
            insert (merged, tblCleared)
          end
    end

  fun delete (r : row, tbl as Table {rel, ...}) : t =
    if BoolRel.member rel r then removeRaw (r, tbl)
    else tbl

  fun singleton (r : row) : t =
    insert (r, empty)

  fun fromList (rows : row list) : t =
    List.foldl insert empty rows

  fun fromListStrict (rows : row list) : t =
    List.foldl insert emptyStrict rows

  fun toList (Table {rel, ...}) : row list =
    BoolRel.support rel

  fun toBoolRel (Table {rel, ...}) : row BoolRel.rel = rel

  fun fromBoolRel (rel : row BoolRel.rel) : t =
    BoolRel.foldl (fn (r, _, acc) => insert (r, acc)) empty rel

  fun fromBoolRelStrict (rel : row BoolRel.rel) : t =
    BoolRel.foldl (fn (r, _, acc) => insert (r, acc)) emptyStrict rel

  fun size (Table {rel, ...}) : int = BoolRel.supportSize rel

  fun isEmpty (Table {rel, ...}) : bool = BoolRel.isEmpty rel

  fun member (r : row, Table {rel, ...}) : bool = BoolRel.member rel r

  fun update (pred : row -> bool) (f : row -> row) (tbl as Table {rejectNaN = strict, ...}) : t =
    let
      val base = mkEmpty strict
    in
      List.foldl (fn (r, acc) =>
        insert (if pred r then f r else r, acc)) base (toList tbl)
    end

  fun findKeyIndex (keyName : string) (indexes : key_index list) : key_index =
    case List.find (fn (k, _) => #name k = keyName) indexes of
      SOME ki => ki
    | NONE => raise MissingKey keyName

  fun lookupKey (keyName : string) (cmpProbe : row -> order) (Table {indexes, ...}) : row option =
    let
      val (_, m) = findKeyIndex keyName indexes
    in
      case V4PMap.findBy cmpProbe m of
        SOME (_, r) => SOME r
      | NONE => NONE
    end

  fun lookupLike (keyName : string) (probe : row) (Table {indexes, ...}) : row option =
    let
      val (k, m) = findKeyIndex keyName indexes
    in
      V4PMap.find (#compare k) (m, probe)
    end

  fun rangeLookup (keyName : string) (loCmp : row -> order, hiCmp : row -> order)
                  (Table {indexes, ...}) : row list =
    let
      val (_, m) = findKeyIndex keyName indexes
      val revRows =
        V4PMap.foldRangePred (loCmp, hiCmp) (fn (_, r, acc) => r :: acc) [] m
    in
      List.rev revRows
    end

  fun select (pred : row -> bool) (tbl as Table {rejectNaN = strict, ...}) : t =
    let
      val rows = List.filter pred (toList tbl)
    in
      if strict then fromListStrict rows else fromList rows
    end

  fun union (t1 : t, t2 : t) : t =
    let
      val strict = rejectNaN t1 orelse rejectNaN t2
      val (big, small) = if size t1 >= size t2 then (t1, t2) else (t2, t1)
      val base = withRejectNaN strict big
    in
      List.foldl insert base (toList small)
    end

  fun difference (t1 : t, t2 : t) : t =
    let
      val strict = rejectNaN t1
      val r = BoolRel.differenceSupport (toBoolRel t1, toBoolRel t2)
    in
      if strict then fromBoolRelStrict r else fromBoolRel r
    end

  fun intersect (t1 : t, t2 : t) : t =
    let
      val strict = rejectNaN t1 orelse rejectNaN t2
      val r = BoolRel.intersect (toBoolRel t1, toBoolRel t2)
    in
      if strict then fromBoolRelStrict r else fromBoolRel r
    end

  fun semijoin spec (t1 : t, r2 : 'b BoolRel.rel) : t =
    let
      val r = BoolRel.semijoin spec (toBoolRel t1, r2)
    in
      if rejectNaN t1 then fromBoolRelStrict r else fromBoolRel r
    end

  fun antijoin spec (t1 : t, r2 : 'b BoolRel.rel) : t =
    let
      val r = BoolRel.antijoin spec (toBoolRel t1, r2)
    in
      if rejectNaN t1 then fromBoolRelStrict r else fromBoolRel r
    end

  fun project outOrd f tbl = BoolRel.project outOrd f (toBoolRel tbl)
  fun extend outOrd f tbl = BoolRel.extend outOrd f (toBoolRel tbl)
  fun rename outOrd f tbl = BoolRel.rename outOrd f (toBoolRel tbl)
  fun product outOrd f (tbl, r2) = BoolRel.product outOrd f (toBoolRel tbl, r2)
  fun equijoin spec (tbl, r2) = BoolRel.equijoin spec (toBoolRel tbl, r2)
  fun naturalJoin spec (tbl, r2) = BoolRel.naturalJoin spec (toBoolRel tbl, r2)
  fun thetaJoin spec (tbl, r2) = BoolRel.thetaJoin spec (toBoolRel tbl, r2)
  fun leftJoin spec (tbl, r2) = BoolRel.leftJoin spec (toBoolRel tbl, r2)
  fun rightJoin spec (tbl, r2) = BoolRel.rightJoin spec (toBoolRel tbl, r2)
  fun fullJoin spec (tbl, r2) = BoolRel.fullJoin spec (toBoolRel tbl, r2)
  fun divide spec (tbl, r2) = BoolRel.divide spec (toBoolRel tbl, r2)
  fun groupBy spec tbl = BoolRel.groupBy spec (toBoolRel tbl)

  fun orderBy cmp tbl = Ordered (V4Window.orderBy cmp (toList tbl))
  fun orderByList cmps tbl = Ordered (V4Window.orderByList cmps (toList tbl))
  fun orderedFromList rows = Ordered rows
  fun orderedToList (Ordered rows) = rows
  fun orderedSize (Ordered rows) = List.length rows
  fun toUnordered (Ordered rows) = fromList rows
  fun head n (Ordered rows) = Ordered (V4Window.head n rows)
  fun tail n (Ordered rows) = Ordered (V4Window.tail n rows)
  fun slice rng (Ordered rows) = Ordered (V4Window.slice rng rows)
  fun orderedConcat (Ordered a, Ordered b) = Ordered (a @ b)
  fun dropDuplicates spec (Ordered rows) = Ordered (V4Window.dropDuplicates spec rows)
  fun rowNumber spec (Ordered rows) = V4Window.rowNumber spec rows
  fun rank spec (Ordered rows) = V4Window.rank spec rows
  fun denseRank spec (Ordered rows) = V4Window.denseRank spec rows
  fun lag spec (Ordered rows) = V4Window.lag spec rows
  fun lead spec (Ordered rows) = V4Window.lead spec rows
  fun cumsum spec (Ordered rows) = V4Window.cumsum spec rows
  fun cumprod spec (Ordered rows) = V4Window.cumprod spec rows
  fun cummin spec (Ordered rows) = V4Window.cummin spec rows
  fun cummax spec (Ordered rows) = V4Window.cummax spec rows

  fun toWinAgg RollMean = V4Window.RollMean
    | toWinAgg RollSum = V4Window.RollSum
    | toWinAgg RollMin = V4Window.RollMin
    | toWinAgg RollMax = V4Window.RollMax
    | toWinAgg RollStd = V4Window.RollStd

  fun toWinDir AsofBackward = V4Window.AsofBackward
    | toWinDir AsofForward = V4Window.AsofForward
    | toWinDir AsofNearest = V4Window.AsofNearest

  fun rollingCount {partitionBy, partOrd, window, minPeriods, agg, get} (Ordered rows) =
    V4Window.rollingCount {
      partitionBy = partitionBy,
      partOrd = partOrd,
      window = window,
      minPeriods = minPeriods,
      agg = toWinAgg agg,
      get = get
    } rows

  fun rollingRange {partitionBy, partOrd, time, windowSpan, minPeriods, agg, get} (Ordered rows) =
    V4Window.rollingRange {
      partitionBy = partitionBy,
      partOrd = partOrd,
      time = time,
      windowSpan = windowSpan,
      minPeriods = minPeriods,
      agg = toWinAgg agg,
      get = get
    } rows

  fun asofJoin {leftPart, rightPart, partOrd, leftTime, rightTime, direction, tolerance, combine}
               (Ordered leftRows, rightRows) =
    V4Window.asofJoin {
      leftPart = leftPart,
      rightPart = rightPart,
      partOrd = partOrd,
      leftTime = leftTime,
      rightTime = rightTime,
      direction = toWinDir direction,
      tolerance = tolerance,
      combine = combine
    } (leftRows, rightRows)

  fun sample {n, seed, replace} (tbl as Table {rejectNaN = strict, ...}) : t =
    let
      val picked = V4Window.sampleList {n = n, seed = seed, replace = replace} (toList tbl)
    in
      if strict then fromListStrict picked else fromList picked
    end

  fun isNumericType ty =
    ty = "int" orelse ty = "int64" orelse ty = "real"

  fun describe (tbl : t) =
    let
      val rowsCells = List.map Schema.toCells (toList tbl)
      val cols = Schema.columns
      fun oneCol (ci, (colName, colTy)) =
        if not (isNumericType colTy) then NONE
        else
          let
            fun collect ([], nums, nulls) = (List.rev nums, nulls)
              | collect (cells :: rest, nums, nulls) =
                  case List.nth (cells, ci) of
                    ParityHarness.CNull => collect (rest, nums, nulls + 1)
                  | ParityHarness.CInt n =>
                      collect (rest, Real.fromLargeInt n :: nums, nulls)
                  | ParityHarness.CReal r =>
                      if Real.isFinite r then collect (rest, r :: nums, nulls)
                      else collect (rest, nums, nulls + 1)
                  | _ => collect (rest, nums, nulls)
            val (nums, nulls) = collect (rowsCells, [], 0)
            val cnt = List.length nums
          in
            if cnt = 0 then
              SOME {
                column = colName,
                count = 0,
                nullCount = nulls,
                mean = 0.0 / 0.0,
                sd = 0.0 / 0.0,
                min = 0.0 / 0.0,
                q25 = 0.0 / 0.0,
                median = 0.0 / 0.0,
                q75 = 0.0 / 0.0,
                max = 0.0 / 0.0
              }
            else
              let
                val s = Stats.summarize (Vector.fromList nums)
              in
                SOME {
                  column = colName,
                  count = #n s,
                  nullCount = nulls,
                  mean = #mean s,
                  sd = #sd s,
                  min = #min s,
                  q25 = #q25 s,
                  median = #median s,
                  q75 = #q75 s,
                  max = #max s
                }
              end
          end
      fun loop (_, [], acc) = List.rev acc
        | loop (ci, c :: cs, acc) =
            case oneCol (ci, c) of
              NONE => loop (ci + 1, cs, acc)
            | SOME d => loop (ci + 1, cs, d :: acc)
    in
      loop (0, cols, [])
    end

  fun describeCanonical (workload : string) (tbl : t) : ParityHarness.table =
    let
      val stats = describe tbl
      val cols = [
        ("column", "string"),
        ("count", "int"),
        ("null_count", "int"),
        ("mean", "real"),
        ("sd", "real"),
        ("min", "real"),
        ("q25", "real"),
        ("median", "real"),
        ("q75", "real"),
        ("max", "real")
      ]
      val rows = List.map (fn d => [
        ParityHarness.CStr (#column d),
        ParityHarness.CInt (IntInf.fromInt (#count d)),
        ParityHarness.CInt (IntInf.fromInt (#nullCount d)),
        ParityHarness.CReal (#mean d),
        ParityHarness.CReal (#sd d),
        ParityHarness.CReal (#min d),
        ParityHarness.CReal (#q25 d),
        ParityHarness.CReal (#median d),
        ParityHarness.CReal (#q75 d),
        ParityHarness.CReal (#max d)
      ]) stats
    in
      {variant = "V4", workload = workload, ordered = false, columns = cols, rows = rows}
    end

  fun pivotDynamic {workload, index, indexOrd, indexCols, indexCells, colKey, value, agg} (tbl : t)
                   : ParityHarness.table =
    let
      val kCmp = #compare indexOrd
      val rows = toList tbl
      val colSet =
        List.foldl (fn (r, acc) =>
          V4PMap.insert String.compare (acc, colKey r, ())) V4PMap.empty rows
      val pivotColNames = V4PMap.toKeys colSet
      val groups =
        List.foldl (fn (r, acc) =>
          let
            val k = index r
            val ck = colKey r
            val v = value r
            val inner =
              case V4PMap.find kCmp (acc, k) of
                SOME m => m
              | NONE => V4PMap.empty
            val inner' =
              V4PMap.insertWith String.compare (fn (old, new) => new @ old) (inner, ck, [v])
          in
            V4PMap.insert kCmp (acc, k, inner')
          end) V4PMap.empty rows
      val outRows =
        V4PMap.foldr (fn (k, inner, acc) =>
          let
            val pCells =
              List.map (fn ck =>
                case V4PMap.find String.compare (inner, ck) of
                  NONE => ParityHarness.CNull
                | SOME revCells => agg (List.rev revCells)) pivotColNames
          in
            (indexCells k @ pCells) :: acc
          end) [] groups
      fun inferCellTy (ParityHarness.CNull) = NONE
        | inferCellTy (ParityHarness.CInt _) = SOME "int"
        | inferCellTy (ParityHarness.CReal _) = SOME "real"
        | inferCellTy (ParityHarness.CBool _) = SOME "bool"
        | inferCellTy (ParityHarness.CDate _) = SOME "date"
        | inferCellTy (ParityHarness.CStr _) = SOME "string"
      val baseColsLen = List.length indexCols
      val pivotCols =
        List.tabulate (List.length pivotColNames, fn j =>
          let
            val cname = List.nth (pivotColNames, j)
            val ci = baseColsLen + j
            fun scan [] = "string"
              | scan (r :: rs) =
                  case inferCellTy (List.nth (r, ci)) of
                    SOME ty => ty
                  | NONE => scan rs
          in
            (cname, scan outRows)
          end)
    in
      {variant = "V4",
       workload = workload,
       ordered = false,
       columns = indexCols @ pivotCols,
       rows = outRows}
    end

  fun pivotStatic {index, indexOrd, colKey, value, build, outOrd} (tbl : t) : 'c BoolRel.rel =
    let
      val kCmp = #compare indexOrd
      val groups =
        BoolRel.foldl (fn (r, _, acc) =>
          let
            val k = index r
            val ck = colKey r
            val v = value r
            val inner =
              case V4PMap.find kCmp (acc, k) of
                SOME m => m
              | NONE => V4PMap.empty
            val inner' =
              V4PMap.insertWith String.compare (fn (old, new) => new @ old) (inner, ck, [v])
          in
            V4PMap.insert kCmp (acc, k, inner')
          end) V4PMap.empty (toBoolRel tbl)
      val outRows =
        V4PMap.foldr (fn (k, inner, acc) =>
          let
            fun lookupCol ck =
              case V4PMap.find String.compare (inner, ck) of
                NONE => []
              | SOME xs => List.rev xs
          in
            build (k, lookupCol) :: acc
          end) [] groups
    in
      BoolRel.fromList outOrd outRows
    end

  fun melt {unpivot, combine, outOrd} (tbl : t) : 'c BoolRel.rel =
    let
      val rows =
        BoolRel.foldl (fn (r, _, acc) =>
          List.foldl (fn ((varName, v), acc2) =>
            combine (r, varName, v) :: acc2) acc (unpivot r)) [] (toBoolRel tbl)
    in
      BoolRel.fromList outOrd rows
    end

  fun explode {extract, combine, outOrd} (tbl : t) : 'c BoolRel.rel =
    BoolRel.explode outOrd extract combine (toBoolRel tbl)

  fun fillMissingRows f tbl =
    update (fn _ => true) f tbl

  fun dropMissingRows pred tbl = select pred tbl

  fun toCanonical (workload : string) (tbl : t) : ParityHarness.table =
    {variant = "V4",
     workload = workload,
     ordered = false,
     columns = Schema.columns,
     rows = List.map Schema.toCells (toList tbl)}

  fun orderedToCanonical (workload : string) (Ordered rows) : ParityHarness.table =
    {variant = "V4",
     workload = workload,
     ordered = true,
     columns = Schema.columns,
     rows = List.map Schema.toCells rows}

  fun cellToCsvStr (c : ParityHarness.cell) : string =
    case c of
      ParityHarness.CNull => ""
    | ParityHarness.CBool b => Bool.toString b
    | ParityHarness.CInt n => IntInf.toString n
    | ParityHarness.CReal r =>
        if Real.isNan r then "NaN"
        else if not (Real.isFinite r) then (if r > 0.0 then "Inf" else "-Inf")
        else if Real.== (r, 0.0) then "0.0"
        else Real.toString r
    | ParityHarness.CDate rd => CalendarFormat.toIsoDate (CivilDate.fromRataDie rd)
    | ParityHarness.CStr s => s

  fun toCsvString (cfg : Csv.config) (tbl : t) : string =
    Csv.writeString cfg {
      headers = List.map #1 Schema.columns,
      rows = List.map (fn r => List.map cellToCsvStr (Schema.toCells r)) (toList tbl)
    }

  fun writeCsvFile (cfg : Csv.config) (path : string) (tbl : t) : unit =
    Csv.writeFile cfg path {
      headers = List.map #1 Schema.columns,
      rows = List.map (fn r => List.map cellToCsvStr (Schema.toCells r)) (toList tbl)
    }

  fun parseCsvCell (missing : string list) (ty : string) (raw : string) : ParityHarness.cell =
    if List.exists (fn m => m = raw) missing then ParityHarness.CNull
    else
      case ty of
        "int" =>
          (case IntInf.fromString raw of
             SOME n => ParityHarness.CInt n
           | NONE => raise SchemaMismatch ("invalid int cell: " ^ raw))
      | "int64" =>
          (case IntInf.fromString raw of
             SOME n => ParityHarness.CInt n
           | NONE => raise SchemaMismatch ("invalid int64 cell: " ^ raw))
      | "real" =>
          if raw = "NaN" orelse raw = "nan" then ParityHarness.CReal (0.0 / 0.0)
          else if raw = "Inf" orelse raw = "inf" then ParityHarness.CReal (1.0 / 0.0)
          else if raw = "-Inf" orelse raw = "-inf" orelse raw = "~inf" then
            ParityHarness.CReal (~1.0 / 0.0)
          else
            (case Real.fromString raw of
               SOME r => ParityHarness.CReal r
             | NONE => raise SchemaMismatch ("invalid real cell: " ^ raw))
      | "bool" =>
          if raw = "true" orelse raw = "TRUE" orelse raw = "1" then ParityHarness.CBool true
          else if raw = "false" orelse raw = "FALSE" orelse raw = "0" then ParityHarness.CBool false
          else raise SchemaMismatch ("invalid bool cell: " ^ raw)
      | "date" =>
          ParityHarness.CDate (CivilDate.toRataDie (CalendarFormat.fromIsoDate raw))
      | _ => ParityHarness.CStr raw

  fun rowsFromCsvTable (cfg : Csv.config) (csvTbl : Csv.table) : t =
    let
      val missing = #missingTokens cfg
      val colCount = List.length Schema.columns
      val colMapping =
        if #hasHeader cfg then
          let
            fun findIdx name =
              let
                fun go (_, []) = raise SchemaMismatch ("missing CSV column: " ^ name)
                  | go (i, h :: hs) = if h = name then i else go (i + 1, hs)
              in
                go (0, #headers csvTbl)
              end
          in
            List.map (fn (name, ty) => (findIdx name, ty)) Schema.columns
          end
        else
          List.tabulate (colCount, fn i => (i, #2 (List.nth (Schema.columns, i))))
      val parsedRows =
        List.map (fn rawRow =>
          let
            val cells =
              List.map (fn (idx, ty) =>
                if idx >= List.length rawRow then ParityHarness.CNull
                else parseCsvCell missing ty (List.nth (rawRow, idx))) colMapping
          in
            case Schema.fromCells cells of
              SOME r => r
            | NONE => raise SchemaMismatch ("Schema.fromCells failed on CSV row for " ^ Schema.tableName)
          end) (#rows csvTbl)
    in
      fromList parsedRows
    end

  fun fromCsvString (cfg : Csv.config) (s : string) : t =
    rowsFromCsvTable cfg (Csv.parseString cfg s)

  fun fromCsvFile (cfg : Csv.config) (path : string) : t =
    rowsFromCsvTable cfg (Csv.parseFile cfg path)

  fun toJson (tbl : t) : Json.value =
    JsonBridge.toJsonTable {
      columns = Schema.columns,
      rows = List.map (fn r => List.map ParityHarness.cellToJson (Schema.toCells r)) (toList tbl)
    }

  fun toJsonString (tbl : t) : string =
    Json.encode (toJson tbl)

  fun fromJson (v : Json.value) : t =
    let
      val tab =
        case v of
          Json.Array _ => JsonBridge.fromJsonObjects v
        | _ => JsonBridge.fromJsonTable v
      val hdrNames = List.map #1 (#columns tab)
      val colMapping =
        List.map (fn (name, ty) =>
          let
            fun findIdx (_, []) = raise SchemaMismatch ("missing JSON column: " ^ name)
              | findIdx (i, h :: hs) = if h = name then i else findIdx (i + 1, hs)
          in
            (findIdx (0, hdrNames), ty)
          end) Schema.columns
      val rows =
        List.map (fn jrow =>
          let
            val cells =
              List.map (fn (idx, ty) =>
                if idx >= List.length jrow then ParityHarness.CNull
                else ParityHarness.cellFromJson ty (List.nth (jrow, idx))) colMapping
          in
            case Schema.fromCells cells of
              SOME r => r
            | NONE => raise SchemaMismatch ("Schema.fromCells failed on JSON row for " ^ Schema.tableName)
          end) (#rows tab)
    in
      fromList rows
    end

  fun cellToSqlite (c : ParityHarness.cell) : SqliteValue.value =
    case c of
      ParityHarness.CNull => SqliteValue.Null
    | ParityHarness.CInt n => SqliteValue.Int (Int64.fromLarge n)
    | ParityHarness.CReal r => SqliteValue.Real r
    | ParityHarness.CBool b => SqliteValue.Int (if b then 1 else 0)
    | ParityHarness.CStr s => SqliteValue.Text s
    | ParityHarness.CDate rd => SqliteValue.Int (Int64.fromInt rd)

  fun sqliteToCell (ty : string) (v : SqliteValue.value) : ParityHarness.cell =
    case v of
      SqliteValue.Null => ParityHarness.CNull
    | SqliteValue.Int n =>
        if ty = "bool" then ParityHarness.CBool (n <> 0)
        else if ty = "date" then ParityHarness.CDate (Int64.toInt n)
        else if ty = "real" then ParityHarness.CReal (Real.fromLargeInt (Int64.toLarge n))
        else ParityHarness.CInt (Int64.toLarge n)
    | SqliteValue.Real r => ParityHarness.CReal r
    | SqliteValue.Text s =>
        if ty = "date" then ParityHarness.CDate (CivilDate.toRataDie (CalendarFormat.fromIsoDate s))
        else ParityHarness.CStr s
    | SqliteValue.Blob _ => raise SchemaMismatch "unsupported SQLite BLOB cell"

  fun writeSqlite (db : Sqlite.db) {table, dropIfExists} (tbl : t) : unit =
    SqliteBridge.writeTable db {
      table = table,
      columns = Schema.columns,
      rows = List.map (fn r => List.map cellToSqlite (Schema.toCells r)) (toList tbl),
      dropIfExists = dropIfExists
    }

  fun rowsFromSqliteTable (sqlTbl : SqliteBridge.sql_table) : t =
    let
      val hdrNames = List.map #1 (#columns sqlTbl)
      val colMapping =
        List.map (fn (name, ty) =>
          let
            fun findIdx (_, []) = raise SchemaMismatch ("missing SQLite column: " ^ name)
              | findIdx (i, h :: hs) = if h = name then i else findIdx (i + 1, hs)
          in
            (findIdx (0, hdrNames), ty)
          end) Schema.columns
      val rows =
        List.map (fn srow =>
          let
            val cells =
              List.map (fn (idx, ty) =>
                if idx >= List.length srow then ParityHarness.CNull
                else sqliteToCell ty (List.nth (srow, idx))) colMapping
          in
            case Schema.fromCells cells of
              SOME r => r
            | NONE => raise SchemaMismatch ("Schema.fromCells failed on SQLite row for " ^ Schema.tableName)
          end) (#rows sqlTbl)
    in
      fromList rows
    end

  fun loadSqliteCounted (counter : SqliteBridge.step_counter) (db : Sqlite.db) (tableName : string) : t =
    rowsFromSqliteTable (SqliteBridge.loadTableCounted counter db tableName)

  fun loadSqlite (db : Sqlite.db) (tableName : string) : t =
    loadSqliteCounted (SqliteBridge.newCounter ()) db tableName

  fun querySqliteCounted (counter : SqliteBridge.step_counter)
                         (db : Sqlite.db, sql : string, params : SqliteValue.value list) : t =
    rowsFromSqliteTable (SqliteBridge.queryTableCounted counter (db, sql, params))

  fun querySqlite (db : Sqlite.db, sql : string, params : SqliteValue.value list) : t =
    querySqliteCounted (SqliteBridge.newCounter ()) (db, sql, params)

  fun cellToOptStr (c : ParityHarness.cell) : string option =
    case c of
      ParityHarness.CNull => NONE
    | ParityHarness.CBool b => SOME (Bool.toString b)
    | ParityHarness.CInt n => SOME (IntInf.toString n)
    | ParityHarness.CReal r => SOME (#show OrdHash.realTotal r)
    | ParityHarness.CDate rd => SOME (CalendarFormat.toIsoDate (CivilDate.fromRataDie rd))
    | ParityHarness.CStr s => SOME s

  fun rowsToTableFmtInput (titleOpt : string option) (rows : row list) (nOpt : int option) : TableFmt.input =
    let
      val keyNames = List.map #name Schema.keys
      val keySum =
        case keyNames of
          [] => NONE
        | ks => SOME ("keys: " ^ String.concatWith ", " ks)
    in
      {title = case titleOpt of SOME t => SOME t | NONE => SOME Schema.tableName,
       columns = List.map (fn (n, ty) =>
         {name = n, ty = ty, align = TableFmt.alignForType ty}) Schema.columns,
       fds = [],
       keySummary = keySum,
       nrows = nOpt,
       rows = List.map (fn r => List.map cellToOptStr (Schema.toCells r)) rows}
    end

  fun toTableFmtInput (titleOpt : string option) (tbl : t) : TableFmt.input =
    rowsToTableFmtInput titleOpt (toList tbl) (SOME (size tbl))

  fun orderedToTableFmtInput (titleOpt : string option) (Ordered rows) : TableFmt.input =
    rowsToTableFmtInput titleOpt rows (SOME (List.length rows))

  fun format (cfg : TableFmt.config) (titleOpt : string option) (tbl : t) : string =
    TableFmt.formatString cfg (toTableFmtInput titleOpt tbl)

  fun formatOrdered (cfg : TableFmt.config) (titleOpt : string option) (ord : ordered) : string =
    TableFmt.formatString cfg (orderedToTableFmtInput titleOpt ord)

  fun replPretty (tbl : t) : Compiler.pretty =
    RelReplPrinter.formatTable TableFmt.defaultConfig (toTableFmtInput NONE tbl)

  fun replOrderedPretty (ord : ordered) : Compiler.pretty =
    RelReplPrinter.formatTable TableFmt.defaultConfig (orderedToTableFmtInput NONE ord)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter (fn _ => fn _ => fn (tbl : t) => replPretty tbl);
     Compiler.addPrettyPrinter (fn _ => fn _ => fn (ord : ordered) => replOrderedPretty ord))
end
