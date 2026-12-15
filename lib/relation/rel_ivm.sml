(* Internal persistent AVL ordered maps parameterized by an explicit
   comparator, shared by `KRelFn` and `RelIvm`. *)
structure RelIvmAvl =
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
        | go (T (_, _, l, tk, tv, r)) =
            case cmp (k, tk) of
              LESS => bal (go l, tk, tv, r)
            | GREATER => bal (l, tk, tv, go r)
            | EQUAL =>
                (case f (SOME tv) of
                   NONE => joinPair (l, r)
                 | SOME v' => mk (l, tk, v', r))
    in
      go t
    end

  fun insert (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k, v : 'v) : ('k, 'v) tree =
    alter cmp (fn _ => SOME v) (t, k)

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

(* Functorized K-relations parameterized by a commutative semiring.

   Implements: K_REL where type w = S.w *)
functor KRelFn (S : SEMIRING) :> K_REL where type w = S.w =
struct
  type w = S.w
  type 'a rel = {ord : 'a OrdHash.t, tree : ('a, w) RelIvmAvl.tree}

  fun empty (ord : 'a OrdHash.t) : 'a rel =
    {ord = ord, tree = RelIvmAvl.empty}

  fun addWeight (cmp : 'a * 'a -> order) (tree : ('a, w) RelIvmAvl.tree, k : 'a, w : w)
      : ('a, w) RelIvmAvl.tree =
    if S.isZero w then tree
    else
      RelIvmAvl.alter cmp
        (fn NONE => SOME w
          | SOME w0 =>
              let val w' = S.add (w0, w)
              in if S.isZero w' then NONE else SOME w' end)
        (tree, k)

  fun fromList (ord : 'a OrdHash.t) (xs : 'a list) : 'a rel =
    if S.isZero S.one then empty ord
    else
      let
        val cmp = #compare ord
        val tree = List.foldl (fn (x, acc) => addWeight cmp (acc, x, S.one)) RelIvmAvl.empty xs
      in
        {ord = ord, tree = tree}
      end

  fun fromWeightedList (ord : 'a OrdHash.t) (kws : ('a * w) list) : 'a rel =
    let
      val cmp = #compare ord
      val tree = List.foldl (fn ((k, w), acc) => addWeight cmp (acc, k, w)) RelIvmAvl.empty kws
    in
      {ord = ord, tree = tree}
    end

  fun toWeightedList (r : 'a rel) : ('a * w) list =
    RelIvmAvl.toAscList (#tree r)

  fun support (r : 'a rel) : 'a list =
    RelIvmAvl.foldr (fn (k, _, acc) => k :: acc) [] (#tree r)

  fun weight (r : 'a rel) (x : 'a) : w =
    case RelIvmAvl.find (#compare (#ord r)) (#tree r, x) of
      NONE => S.zero
    | SOME w => w

  fun size (r : 'a rel) : int =
    RelIvmAvl.size (#tree r)

  fun add (a : 'a rel, b : 'a rel) : 'a rel =
    let
      val ord = #ord a
      val tree =
        RelIvmAvl.unionWith (#compare ord)
          (fn (w1, w2) =>
            let val w' = S.add (w1, w2)
            in if S.isZero w' then NONE else SOME w' end)
          (#tree a, #tree b)
    in
      {ord = ord, tree = tree}
    end

  fun select (pred : 'a -> bool) (r : 'a rel) : 'a rel =
    {ord = #ord r,
     tree = RelIvmAvl.mapFilter (fn (k, w) => if pred k then SOME w else NONE) (#tree r)}

  fun project (outOrd : 'b OrdHash.t) (f : 'a -> 'b) (r : 'a rel) : 'b rel =
    let
      val cmp = #compare outOrd
      val tree =
        RelIvmAvl.foldl (fn (k, w, acc) => addWeight cmp (acc, f k, w)) RelIvmAvl.empty (#tree r)
    in
      {ord = outOrd, tree = tree}
    end

  fun equijoin {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyOrd : 'k OrdHash.t,
                combine : 'a * 'b -> 'c, outOrd : 'c OrdHash.t}
               (a : 'a rel, b : 'b rel) : 'c rel =
    let
      val na = size a
      val nb = size b
    in
      if na = 0 orelse nb = 0 then
        empty outOrd
      else
        let
          val keyHash = #hash keyOrd
          val keyEq = OrdHash.equal keyOrd
          val outHash = #hash outOrd
          val outEq = OrdHash.equal outOrd
          val outCmp = #compare outOrd

          val outTbl : ('c * w ref) list IntTable.table =
            IntTable.create (Int.min (na + nb + 8, 65536))
          val outEntries : ('c * w ref) list ref = ref []

          fun emit (c : 'c, w : w) : unit =
            if S.isZero w then ()
            else
              let
                val h = Word.toIntX (outHash c)
                val bucket = case IntTable.find (outTbl, h) of SOME bkt => bkt | NONE => []
                fun findEntry [] = NONE
                  | findEntry ((c0, wr) :: rest) =
                      if outEq (c0, c) then SOME wr else findEntry rest
              in
                case findEntry bucket of
                  SOME wr => wr := S.add (!wr, w)
                | NONE =>
                    let
                      val entry = (c, ref w)
                    in
                      IntTable.insert (outTbl, h, entry :: bucket);
                      outEntries := entry :: !outEntries
                    end
              end
        in
          if na <= nb then
            let
              val idx : ('k * ('a * w) list) list IntTable.table =
                IntTable.create (na * 2 + 8)
              fun insertLeft (x, wx, ()) =
                let
                  val k = leftKey x
                  val h = Word.toIntX (keyHash k)
                  val bucket = case IntTable.find (idx, h) of SOME bkt => bkt | NONE => []
                  fun ins [] = [(k, [(x, wx)])]
                    | ins ((k0, xs) :: rest) =
                        if keyEq (k0, k) then (k0, (x, wx) :: xs) :: rest
                        else (k0, xs) :: ins rest
                in
                  IntTable.insert (idx, h, ins bucket)
                end
              val () = RelIvmAvl.foldl insertLeft () (#tree a)
              fun probeRight (y, wy, ()) =
                let
                  val k = rightKey y
                  val h = Word.toIntX (keyHash k)
                in
                  case IntTable.find (idx, h) of
                    NONE => ()
                  | SOME bucket =>
                      let
                        fun findKey [] = []
                          | findKey ((k0, xs) :: rest) =
                              if keyEq (k0, k) then xs else findKey rest
                        val xs = findKey bucket
                      in
                        List.app (fn (x, wx) => emit (combine (x, y), S.mul (wx, wy))) xs
                      end
                end
              val () = RelIvmAvl.foldl probeRight () (#tree b)
            in
              ()
            end
          else
            let
              val idx : ('k * ('b * w) list) list IntTable.table =
                IntTable.create (nb * 2 + 8)
              fun insertRight (y, wy, ()) =
                let
                  val k = rightKey y
                  val h = Word.toIntX (keyHash k)
                  val bucket = case IntTable.find (idx, h) of SOME bkt => bkt | NONE => []
                  fun ins [] = [(k, [(y, wy)])]
                    | ins ((k0, ys) :: rest) =
                        if keyEq (k0, k) then (k0, (y, wy) :: ys) :: rest
                        else (k0, ys) :: ins rest
                in
                  IntTable.insert (idx, h, ins bucket)
                end
              val () = RelIvmAvl.foldl insertRight () (#tree b)
              fun probeLeft (x, wx, ()) =
                let
                  val k = leftKey x
                  val h = Word.toIntX (keyHash k)
                in
                  case IntTable.find (idx, h) of
                    NONE => ()
                  | SOME bucket =>
                      let
                        fun findKey [] = []
                          | findKey ((k0, ys) :: rest) =
                              if keyEq (k0, k) then ys else findKey rest
                        val ys = findKey bucket
                      in
                        List.app (fn (y, wy) => emit (combine (x, y), S.mul (wx, wy))) ys
                      end
                end
              val () = RelIvmAvl.foldl probeLeft () (#tree a)
            in
              ()
            end;
          let
            val nonZero =
              List.foldl (fn ((c, wr), acc) =>
                let val w = !wr
                in if S.isZero w then acc else (c, w) :: acc end) [] (!outEntries)
            val sorted = ListSort.sort (fn ((c1, _), (c2, _)) => outCmp (c1, c2)) nonZero
          in
            {ord = outOrd, tree = RelIvmAvl.fromSortedList sorted}
          end
        end
    end
end

(* Commutative semirings, generic DBSP Z-set incremental operators, and
   unboxed integer-keyed join-and-sum incremental views.

   Implements: REL_IVM *)
structure RelIvm :> REL_IVM =
struct
  (* ---- Built-In Semirings ---- *)

  structure BoolSemiring : SEMIRING where type w = bool =
  struct
    type w = bool
    val zero = false
    val one = true
    fun isZero b = not b
    fun add (a, b) = a orelse b
    fun mul (a, b) = a andalso b
    fun equal (a : bool, b : bool) = a = b
    fun show b = if b then "true" else "false"
  end

  structure NatSemiring : SEMIRING where type w = int =
  struct
    type w = int
    val zero = 0
    val one = 1
    fun isZero n = n = 0
    fun add (a, b) = a + b
    fun mul (a, b) = a * b
    fun equal (a : int, b : int) = a = b
    val show = Int.toString
  end

  structure ZSemiring : SEMIRING where type w = int =
  struct
    type w = int
    val zero = 0
    val one = 1
    fun isZero n = n = 0
    fun add (a, b) = a + b
    fun mul (a, b) = a * b
    fun equal (a : int, b : int) = a = b
    val show = Int.toString
  end

  structure TropicalSemiring : SEMIRING =
  struct
    datatype w = Inf | Val of real

    fun norm (r : real) : real =
      if Real.== (r, 0.0) then 0.0 else r

    val zero = Inf
    val one = Val 0.0

    fun isZero Inf = true
      | isZero (Val _) = false

    fun add (Inf, y) = y
      | add (x, Inf) = x
      | add (Val a, Val b) =
          (case #compare OrdHash.realTotal (a, b) of
             GREATER => Val (norm b)
           | _ => Val (norm a))

    fun mul (Inf, _) = Inf
      | mul (_, Inf) = Inf
      | mul (Val a, Val b) = Val (norm (a + b))

    fun equal (Inf, Inf) = true
      | equal (Val a, Val b) = OrdHash.equal OrdHash.realTotal (a, b)
      | equal _ = false

    fun show Inf = "inf"
      | show (Val r) = #show OrdHash.realTotal r
  end

  structure WhySemiring : SEMIRING =
  struct
    type w = string list list

    fun cmpClause ([], []) = EQUAL
      | cmpClause ([], _) = LESS
      | cmpClause (_, []) = GREATER
      | cmpClause (x :: xs, y :: ys) =
          case String.compare (x, y) of
            EQUAL => cmpClause (xs, ys)
          | ord => ord

    val zero : w = []
    val one : w = [[]]

    fun isZero [] = true
      | isZero _ = false

    fun add (xs : w, ys : w) : w =
      ListSort.mergeUnique cmpClause (xs, ys)

    fun mul ([], _) = []
      | mul (_, []) = []
      | mul (xs : w, ys : w) : w =
          let
            val prod =
              List.foldl (fn (c1, acc) =>
                List.foldl (fn (c2, acc2) =>
                  ListSort.mergeUnique String.compare (c1, c2) :: acc2)
                  acc ys)
                [] xs
          in
            ListSort.sortUnique cmpClause prod
          end

    fun equal (xs : w, ys : w) : bool = xs = ys

    fun show (xs : w) : string =
      let
        fun showClause c = "{" ^ String.concatWith ", " c ^ "}"
      in
        "{" ^ String.concatWith ", " (List.map showClause xs) ^ "}"
      end
  end

  (* ---- Generic DBSP Z-Set Incremental Operators ---- *)

  type 'a zrel = {ord : 'a OrdHash.t, tree : ('a, int) RelIvmAvl.tree}

  fun empty (ord : 'a OrdHash.t) : 'a zrel =
    {ord = ord, tree = RelIvmAvl.empty}

  fun addZWeight (cmp : 'a * 'a -> order) (tree : ('a, int) RelIvmAvl.tree, k : 'a, w : int)
      : ('a, int) RelIvmAvl.tree =
    if w = 0 then tree
    else
      RelIvmAvl.alter cmp
        (fn NONE => SOME w
          | SOME w0 =>
              let val w' = w0 + w
              in if w' = 0 then NONE else SOME w' end)
        (tree, k)

  fun fromList (ord : 'a OrdHash.t) (xs : 'a list) : 'a zrel =
    let
      val cmp = #compare ord
      val tree = List.foldl (fn (x, acc) => addZWeight cmp (acc, x, 1)) RelIvmAvl.empty xs
    in
      {ord = ord, tree = tree}
    end

  fun fromWeightedList (ord : 'a OrdHash.t) (kws : ('a * int) list) : 'a zrel =
    let
      val cmp = #compare ord
      val tree = List.foldl (fn ((k, w), acc) => addZWeight cmp (acc, k, w)) RelIvmAvl.empty kws
    in
      {ord = ord, tree = tree}
    end

  fun toWeightedList (r : 'a zrel) : ('a * int) list =
    RelIvmAvl.toAscList (#tree r)

  fun support (r : 'a zrel) : 'a list =
    RelIvmAvl.foldr (fn (k, w, acc) => if w > 0 then k :: acc else acc) [] (#tree r)

  fun weight (r : 'a zrel) (x : 'a) : int =
    case RelIvmAvl.find (#compare (#ord r)) (#tree r, x) of
      NONE => 0
    | SOME w => w

  fun add (a : 'a zrel, b : 'a zrel) : 'a zrel =
    let
      val ord = #ord a
      val tree =
        RelIvmAvl.unionWith (#compare ord)
          (fn (w1, w2) =>
            let val w' = w1 + w2
            in if w' = 0 then NONE else SOME w' end)
          (#tree a, #tree b)
    in
      {ord = ord, tree = tree}
    end

  fun neg (r : 'a zrel) : 'a zrel =
    {ord = #ord r,
     tree = RelIvmAvl.mapFilter (fn (_, w) => SOME (~w)) (#tree r)}

  fun sub (a : 'a zrel, b : 'a zrel) : 'a zrel =
    let
      val nb = RelIvmAvl.size (#tree b)
      val na = RelIvmAvl.size (#tree a)
    in
      if nb = 0 then a
      else if na = 0 then neg b
      else if nb * 4 <= na then
        let
          val ord = #ord a
          val cmp = #compare ord
          val tree =
            RelIvmAvl.foldl (fn (k, w, acc) => addZWeight cmp (acc, k, ~w)) (#tree a) (#tree b)
        in
          {ord = ord, tree = tree}
        end
      else
        add (a, neg b)
    end

  fun select (pred : 'a -> bool) (r : 'a zrel) : 'a zrel =
    {ord = #ord r,
     tree = RelIvmAvl.mapFilter (fn (k, w) => if pred k then SOME w else NONE) (#tree r)}

  fun project (outOrd : 'b OrdHash.t) (f : 'a -> 'b) (r : 'a zrel) : 'b zrel =
    let
      val cmp = #compare outOrd
      val tree =
        RelIvmAvl.foldl (fn (k, w, acc) => addZWeight cmp (acc, f k, w)) RelIvmAvl.empty (#tree r)
    in
      {ord = outOrd, tree = tree}
    end

  fun distinct (r : 'a zrel) : 'a zrel =
    {ord = #ord r,
     tree = RelIvmAvl.mapFilter (fn (_, w) => if w > 0 then SOME 1 else NONE) (#tree r)}

  (* ---- Stateful Incremental Join ---- *)

  type ('a, 'b, 'k, 'c) join_state = {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combine : 'a * 'b -> 'c,
    outOrd : 'c OrdHash.t,
    leftOrd : 'a OrdHash.t,
    rightOrd : 'b OrdHash.t,
    rIdx : ('k, 'a zrel) RelIvmAvl.tree,
    sIdx : ('k, 'b zrel) RelIvmAvl.tree
  }

  fun updateBucket (keyOrd : 'k OrdHash.t, elemOrd : 'e OrdHash.t,
                    keyFn : 'e -> 'k, idx : ('k, 'e zrel) RelIvmAvl.tree,
                    delta : 'e zrel) : ('k, 'e zrel) RelIvmAvl.tree =
    let
      val keyCmp = #compare keyOrd
      val elemCmp = #compare elemOrd
    in
      RelIvmAvl.foldl (fn (x, wx, acc) =>
        let val k = keyFn x
        in
          RelIvmAvl.alter keyCmp
            (fn NONE =>
                  let val t = addZWeight elemCmp (RelIvmAvl.empty, x, wx)
                  in if RelIvmAvl.isEmpty t then NONE else SOME {ord = elemOrd, tree = t} end
              | SOME bkt =>
                  let val t' = addZWeight elemCmp (#tree bkt, x, wx)
                  in if RelIvmAvl.isEmpty t' then NONE else SOME {ord = elemOrd, tree = t'} end)
            (acc, k)
        end) idx (#tree delta)
    end

  fun initJoin {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyOrd : 'k OrdHash.t,
                combine : 'a * 'b -> 'c, outOrd : 'c OrdHash.t}
               (r0 : 'a zrel, s0 : 'b zrel) : ('a, 'b, 'k, 'c) join_state * 'c zrel =
    let
      val leftOrd = #ord r0
      val rightOrd = #ord s0
      val rIdx = updateBucket (keyOrd, leftOrd, leftKey, RelIvmAvl.empty, r0)
      val sIdx = updateBucket (keyOrd, rightOrd, rightKey, RelIvmAvl.empty, s0)
      val st : ('a, 'b, 'k, 'c) join_state = {
        leftKey = leftKey,
        rightKey = rightKey,
        keyOrd = keyOrd,
        combine = combine,
        outOrd = outOrd,
        leftOrd = leftOrd,
        rightOrd = rightOrd,
        rIdx = rIdx,
        sIdx = sIdx
      }
      val keyCmp = #compare keyOrd
      val outCmp = #compare outOrd
      val outTree =
        if RelIvmAvl.size (#tree r0) <= RelIvmAvl.size (#tree s0) then
          RelIvmAvl.foldl (fn (a, wa, acc) =>
            case RelIvmAvl.find keyCmp (sIdx, leftKey a) of
              NONE => acc
            | SOME sbkt =>
                RelIvmAvl.foldl (fn (b, wb, acc2) =>
                  addZWeight outCmp (acc2, combine (a, b), wa * wb)) acc (#tree sbkt))
            RelIvmAvl.empty (#tree r0)
        else
          RelIvmAvl.foldl (fn (b, wb, acc) =>
            case RelIvmAvl.find keyCmp (rIdx, rightKey b) of
              NONE => acc
            | SOME rbkt =>
                RelIvmAvl.foldl (fn (a, wa, acc2) =>
                  addZWeight outCmp (acc2, combine (a, b), wa * wb)) acc (#tree rbkt))
            RelIvmAvl.empty (#tree s0)
    in
      (st, {ord = outOrd, tree = outTree})
    end

  fun stepJoin (st : ('a, 'b, 'k, 'c) join_state, dR : 'a zrel, dS : 'b zrel)
      : ('a, 'b, 'k, 'c) join_state * 'c zrel =
    if RelIvmAvl.isEmpty (#tree dR) andalso RelIvmAvl.isEmpty (#tree dS) then
      (st, empty (#outOrd st))
    else
      let
        val keyCmp = #compare (#keyOrd st)
        val outOrd = #outOrd st
        val outHash = #hash outOrd
        val outEq = OrdHash.equal outOrd
        val outCmp = #compare outOrd
        val leftKey = #leftKey st
        val rightKey = #rightKey st
        val combine = #combine st

        val nDelta = RelIvmAvl.size (#tree dR) + RelIvmAvl.size (#tree dS)
        val outTbl : ('c * int ref) list IntTable.table =
          IntTable.create (Int.min (nDelta * 4 + 8, 65536))
        val outEntries : ('c * int ref) list ref = ref []

        fun emit (c : 'c, w : int) : unit =
          if w = 0 then ()
          else
            let
              val h = Word.toIntX (outHash c)
              val bucket = case IntTable.find (outTbl, h) of SOME bkt => bkt | NONE => []
              fun findEntry [] = NONE
                | findEntry ((c0, wr) :: rest) =
                    if outEq (c0, c) then SOME wr else findEntry rest
            in
              case findEntry bucket of
                SOME wr => wr := !wr + w
              | NONE =>
                  let val entry = (c, ref w)
                  in
                    IntTable.insert (outTbl, h, entry :: bucket);
                    outEntries := entry :: !outEntries
                  end
            end

        (* dR |><| S_old *)
        val sIdxOld = #sIdx st
        val () =
          if RelIvmAvl.isEmpty sIdxOld then ()
          else
            RelIvmAvl.foldl (fn (a, wa, ()) =>
              case RelIvmAvl.find keyCmp (sIdxOld, leftKey a) of
                NONE => ()
              | SOME sbkt =>
                  RelIvmAvl.foldl (fn (b, wb, ()) => emit (combine (a, b), wa * wb)) () (#tree sbkt))
              () (#tree dR)

        (* R_new = R_old + dR *)
        val rIdxNew = updateBucket (#keyOrd st, #leftOrd st, leftKey, #rIdx st, dR)

        (* R_new |><| dS *)
        val () =
          if RelIvmAvl.isEmpty rIdxNew then ()
          else
            RelIvmAvl.foldl (fn (b, wb, ()) =>
              case RelIvmAvl.find keyCmp (rIdxNew, rightKey b) of
                NONE => ()
              | SOME rbkt =>
                  RelIvmAvl.foldl (fn (a, wa, ()) => emit (combine (a, b), wa * wb)) () (#tree rbkt))
              () (#tree dS)

        (* S_new = S_old + dS *)
        val sIdxNew = updateBucket (#keyOrd st, #rightOrd st, rightKey, sIdxOld, dS)

        val nonZero =
          List.foldl (fn ((c, wr), acc) =>
            let val w = !wr
            in if w = 0 then acc else (c, w) :: acc end) [] (!outEntries)
        val sorted = ListSort.sort (fn ((c1, _), (c2, _)) => outCmp (c1, c2)) nonZero

        val st' : ('a, 'b, 'k, 'c) join_state = {
          leftKey = leftKey,
          rightKey = rightKey,
          keyOrd = #keyOrd st,
          combine = combine,
          outOrd = outOrd,
          leftOrd = #leftOrd st,
          rightOrd = #rightOrd st,
          rIdx = rIdxNew,
          sIdx = sIdxNew
        }
      in
        (st', {ord = outOrd, tree = RelIvmAvl.fromSortedList sorted})
      end

  (* ---- Stateful Incremental Group-Sum (int) ---- *)

  type ('a, 'k, 'c) group_sum_state = {
    key : 'a -> 'k,
    keyOrd : 'k OrdHash.t,
    value : 'a -> int,
    combine : 'k * int -> 'c,
    outOrd : 'c OrdHash.t,
    groups : ('k, int * int) RelIvmAvl.tree
  }

  fun initGroupSum {key : 'a -> 'k, keyOrd : 'k OrdHash.t, value : 'a -> int,
                    combine : 'k * int -> 'c, outOrd : 'c OrdHash.t}
                   (r0 : 'a zrel) : ('a, 'k, 'c) group_sum_state * 'c zrel =
    let
      val keyCmp = #compare keyOrd
      val outCmp = #compare outOrd
      val groups =
        RelIvmAvl.foldl (fn (x, w, acc) =>
          let
            val k = key x
            val v = value x
          in
            RelIvmAvl.alter keyCmp
              (fn NONE => SOME (w, w * v)
                | SOME (c, s) =>
                    let
                      val c' = c + w
                      val s' = s + w * v
                    in
                      if c' = 0 andalso s' = 0 then NONE else SOME (c', s')
                    end)
              (acc, k)
          end) RelIvmAvl.empty (#tree r0)
      val outTree =
        RelIvmAvl.foldl (fn (k, (c, s), acc) =>
          if c > 0 then addZWeight outCmp (acc, combine (k, s), 1)
          else acc) RelIvmAvl.empty groups
      val st : ('a, 'k, 'c) group_sum_state = {
        key = key,
        keyOrd = keyOrd,
        value = value,
        combine = combine,
        outOrd = outOrd,
        groups = groups
      }
    in
      (st, {ord = outOrd, tree = outTree})
    end

  fun stepGroupSum (st : ('a, 'k, 'c) group_sum_state, dR : 'a zrel)
      : ('a, 'k, 'c) group_sum_state * 'c zrel =
    if RelIvmAvl.isEmpty (#tree dR) then
      (st, empty (#outOrd st))
    else
      let
        val keyFn = #key st
        val valFn = #value st
        val keyCmp = #compare (#keyOrd st)
        val combine = #combine st
        val outOrd = #outOrd st
        val outCmp = #compare outOrd

        val deltaGroups =
          RelIvmAvl.foldl (fn (x, w, acc) =>
            let
              val k = keyFn x
              val v = valFn x
            in
              RelIvmAvl.alter keyCmp
                (fn NONE => SOME (w, w * v)
                  | SOME (dc, ds) => SOME (dc + w, ds + w * v))
                (acc, k)
            end) RelIvmAvl.empty (#tree dR)

        val (groups', outTree) =
          RelIvmAvl.foldl (fn (k, (dc, ds), (gAcc, oAcc)) =>
            if dc = 0 andalso ds = 0 then (gAcc, oAcc)
            else
              let
                val (oldC, oldS) =
                  case RelIvmAvl.find keyCmp (gAcc, k) of
                    NONE => (0, 0)
                  | SOME p => p
                val newC = oldC + dc
                val newS = oldS + ds
                val wasActive = oldC > 0
                val isActive = newC > 0
                val gAcc' =
                  if newC = 0 andalso newS = 0 then
                    RelIvmAvl.remove keyCmp (gAcc, k)
                  else
                    RelIvmAvl.insert keyCmp (gAcc, k, (newC, newS))
                val oAcc' =
                  if wasActive andalso isActive then
                    if oldS = newS then oAcc
                    else
                      let val o1 = addZWeight outCmp (oAcc, combine (k, oldS), ~1)
                      in addZWeight outCmp (o1, combine (k, newS), 1) end
                  else if wasActive then
                    addZWeight outCmp (oAcc, combine (k, oldS), ~1)
                  else if isActive then
                    addZWeight outCmp (oAcc, combine (k, newS), 1)
                  else
                    oAcc
              in
                (gAcc', oAcc')
              end) (#groups st, RelIvmAvl.empty) deltaGroups

        val st' : ('a, 'k, 'c) group_sum_state = {
          key = keyFn,
          keyOrd = #keyOrd st,
          value = valFn,
          combine = combine,
          outOrd = outOrd,
          groups = groups'
        }
      in
        (st', {ord = outOrd, tree = outTree})
      end

  (* ---- Stateful Incremental Group-Sum (real) ---- *)

  type ('a, 'k, 'c) group_sum_real_state = {
    key : 'a -> 'k,
    keyOrd : 'k OrdHash.t,
    value : 'a -> real,
    combine : 'k * real -> 'c,
    outOrd : 'c OrdHash.t,
    groups : ('k, int * real) RelIvmAvl.tree
  }

  fun normRealZero (r : real) : real =
    if Real.== (r, 0.0) then 0.0 else r

  fun realEqTotal (a : real, b : real) : bool =
    OrdHash.equal OrdHash.realTotal (a, b)

  fun initGroupSumReal {key : 'a -> 'k, keyOrd : 'k OrdHash.t, value : 'a -> real,
                        combine : 'k * real -> 'c, outOrd : 'c OrdHash.t}
                       (r0 : 'a zrel) : ('a, 'k, 'c) group_sum_real_state * 'c zrel =
    let
      val keyCmp = #compare keyOrd
      val outCmp = #compare outOrd
      val groups =
        RelIvmAvl.foldl (fn (x, w, acc) =>
          let
            val k = key x
            val dv = Real.fromInt w * value x
          in
            RelIvmAvl.alter keyCmp
              (fn NONE =>
                    let val s' = normRealZero dv
                    in if w = 0 andalso Real.== (s', 0.0) then NONE else SOME (w, s') end
                | SOME (c, s) =>
                    let
                      val c' = c + w
                      val s' = normRealZero (s + dv)
                    in
                      if c' = 0 andalso Real.== (s', 0.0) then NONE else SOME (c', s')
                    end)
              (acc, k)
          end) RelIvmAvl.empty (#tree r0)
      val outTree =
        RelIvmAvl.foldl (fn (k, (c, s), acc) =>
          if c > 0 then addZWeight outCmp (acc, combine (k, s), 1)
          else acc) RelIvmAvl.empty groups
      val st : ('a, 'k, 'c) group_sum_real_state = {
        key = key,
        keyOrd = keyOrd,
        value = value,
        combine = combine,
        outOrd = outOrd,
        groups = groups
      }
    in
      (st, {ord = outOrd, tree = outTree})
    end

  fun stepGroupSumReal (st : ('a, 'k, 'c) group_sum_real_state, dR : 'a zrel)
      : ('a, 'k, 'c) group_sum_real_state * 'c zrel =
    if RelIvmAvl.isEmpty (#tree dR) then
      (st, empty (#outOrd st))
    else
      let
        val keyFn = #key st
        val valFn = #value st
        val keyCmp = #compare (#keyOrd st)
        val combine = #combine st
        val outOrd = #outOrd st
        val outCmp = #compare outOrd

        val deltaGroups =
          RelIvmAvl.foldl (fn (x, w, acc) =>
            let
              val k = keyFn x
              val dv = Real.fromInt w * valFn x
            in
              RelIvmAvl.alter keyCmp
                (fn NONE => SOME (w, dv)
                  | SOME (dc, ds) => SOME (dc + w, ds + dv))
                (acc, k)
            end) RelIvmAvl.empty (#tree dR)

        val (groups', outTree) =
          RelIvmAvl.foldl (fn (k, (dc, ds), (gAcc, oAcc)) =>
            if dc = 0 andalso Real.== (ds, 0.0) then (gAcc, oAcc)
            else
              let
                val (oldC, oldS) =
                  case RelIvmAvl.find keyCmp (gAcc, k) of
                    NONE => (0, 0.0)
                  | SOME p => p
                val newC = oldC + dc
                val newS = normRealZero (oldS + ds)
                val wasActive = oldC > 0
                val isActive = newC > 0
                val gAcc' =
                  if newC = 0 andalso Real.== (newS, 0.0) then
                    RelIvmAvl.remove keyCmp (gAcc, k)
                  else
                    RelIvmAvl.insert keyCmp (gAcc, k, (newC, newS))
                val oAcc' =
                  if wasActive andalso isActive then
                    if realEqTotal (oldS, newS) then oAcc
                    else
                      let val o1 = addZWeight outCmp (oAcc, combine (k, oldS), ~1)
                      in addZWeight outCmp (o1, combine (k, newS), 1) end
                  else if wasActive then
                    addZWeight outCmp (oAcc, combine (k, oldS), ~1)
                  else if isActive then
                    addZWeight outCmp (oAcc, combine (k, newS), 1)
                  else
                    oAcc
              in
                (gAcc', oAcc')
              end) (#groups st, RelIvmAvl.empty) deltaGroups

        val st' : ('a, 'k, 'c) group_sum_real_state = {
          key = keyFn,
          keyOrd = #keyOrd st,
          value = valFn,
          combine = combine,
          outOrd = outOrd,
          groups = groups'
        }
      in
        (st', {ord = outOrd, tree = outTree})
      end

  (* ---- Stateful Incremental Distinct ---- *)

  type 'a distinct_state = 'a zrel

  fun initDistinct (ord : 'a OrdHash.t) (r0 : 'a zrel) : 'a distinct_state * 'a zrel =
    let
      val st = {ord = ord, tree = #tree r0}
    in
      (st, distinct st)
    end

  fun stepDistinct (st : 'a distinct_state, dR : 'a zrel) : 'a distinct_state * 'a zrel =
    if RelIvmAvl.isEmpty (#tree dR) then
      (st, empty (#ord st))
    else
      let
        val ord = #ord st
        val cmp = #compare ord
        val outTree =
          RelIvmAvl.foldl (fn (x, dw, acc) =>
            let
              val wOld = weight st x
              val wNew = wOld + dw
            in
              if wOld <= 0 andalso wNew > 0 then addZWeight cmp (acc, x, 1)
              else if wOld > 0 andalso wNew <= 0 then addZWeight cmp (acc, x, ~1)
              else acc
            end) RelIvmAvl.empty (#tree dR)
        val st' = add (st, dR)
      in
        (st', {ord = ord, tree = outTree})
      end

  (* ---- Unboxed Integer-Keyed Columnar DBSP Fast View (`IntJoinSum`) ---- *)

  fun hashIntFast (k : int) : word =
    let
      val h = Word.* (Word.fromInt k, 0wx9E3779B1)
    in
      Word.xorb (h, Word.>> (h, 0w16))
    end

  fun nextPow2AtLeast (n : int) : int =
    let
      fun go p = if p >= n then p else go (p * 2)
    in
      go 16
    end

  (* Open-addressed int -> (count : int, sum : real) table with unboxed RealArray sums. *)
  type cs_tbl = {
    cap : int ref,
    mask : word ref,
    live : int ref,
    used : int ref,
    state : int array ref,  (* 0 = empty, 1 = live, 2 = tombstone *)
    keys : int array ref,
    counts : int array ref,
    sums : RealArray.array ref
  }

  fun csCreate (hint : int) : cs_tbl =
    let
      val c = nextPow2AtLeast (hint * 2 + 8)
    in
      {cap = ref c,
       mask = ref (Word.fromInt (c - 1)),
       live = ref 0,
       used = ref 0,
       state = ref (Array.array (c, 0)),
       keys = ref (Array.array (c, 0)),
       counts = ref (Array.array (c, 0)),
       sums = ref (RealArray.array (c, 0.0))}
    end

  fun csRehash (tbl : cs_tbl, newCap : int) : unit =
    let
      val oldCap = !(#cap tbl)
      val oldState = !(#state tbl)
      val oldKeys = !(#keys tbl)
      val oldCounts = !(#counts tbl)
      val oldSums = !(#sums tbl)
      val newMask = Word.fromInt (newCap - 1)
      val nState = Array.array (newCap, 0)
      val nKeys = Array.array (newCap, 0)
      val nCounts = Array.array (newCap, 0)
      val nSums = RealArray.array (newCap, 0.0)
      fun place (k, c, s) =
        let
          val s0 = Word.toInt (Word.andb (hashIntFast k, newMask))
          fun probe slot =
            if Array.sub (nState, slot) = 0 then
              (Array.update (nState, slot, 1);
               Array.update (nKeys, slot, k);
               Array.update (nCounts, slot, c);
               RealArray.update (nSums, slot, s))
            else
              probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), newMask)))
        in
          probe s0
        end
      fun loop i =
        if i >= oldCap then ()
        else
          (if Array.sub (oldState, i) = 1 then
             place (Array.sub (oldKeys, i), Array.sub (oldCounts, i), RealArray.sub (oldSums, i))
           else ();
           loop (i + 1))
      val () = loop 0
    in
      #cap tbl := newCap;
      #mask tbl := newMask;
      #used tbl := !(#live tbl);
      #state tbl := nState;
      #keys tbl := nKeys;
      #counts tbl := nCounts;
      #sums tbl := nSums
    end

  fun csEnsureSpace (tbl : cs_tbl) : unit =
    let
      val u = !(#used tbl)
      val c = !(#cap tbl)
    in
      if (u + 1) * 10 >= c * 7 then
        if !(#live tbl) * 4 <= c then csRehash (tbl, c)
        else csRehash (tbl, c * 2)
      else ()
    end

  fun csFindSlot (tbl : cs_tbl, k : int) : int =
    let
      val m = !(#mask tbl)
      val stArr = !(#state tbl)
      val kArr = !(#keys tbl)
      val s0 = Word.toInt (Word.andb (hashIntFast k, m))
      fun probe slot =
        let val st = Array.sub (stArr, slot)
        in
          if st = 0 then ~1
          else if st = 1 andalso Array.sub (kArr, slot) = k then slot
          else probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), m)))
        end
    in
      probe s0
    end

  fun csFindOrInsertSlot (tbl : cs_tbl, k : int) : int * bool =
    let
      val () = csEnsureSpace tbl
      val m = !(#mask tbl)
      val stArr = !(#state tbl)
      val kArr = !(#keys tbl)
      val s0 = Word.toInt (Word.andb (hashIntFast k, m))
      fun probe (slot, firstTomb) =
        let val st = Array.sub (stArr, slot)
        in
          if st = 0 then
            (if firstTomb >= 0 then (firstTomb, false) else (slot, false))
          else if st = 1 andalso Array.sub (kArr, slot) = k then
            (slot, true)
          else if st = 2 andalso firstTomb < 0 then
            probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), m)), slot)
          else
            probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), m)), firstTomb)
        end
    in
      probe (s0, ~1)
    end

  fun csAddNoUndo (tbl : cs_tbl, k : int, dc : int, ds : real) : unit =
    let
      val (slot, found) = csFindOrInsertSlot (tbl, k)
      val stArr = !(#state tbl)
      val cArr = !(#counts tbl)
      val sArr = !(#sums tbl)
    in
      if found then
        let
          val nc = Array.sub (cArr, slot) + dc
          val ns = RealArray.sub (sArr, slot) + ds
        in
          if nc = 0 andalso Real.== (ns, 0.0) then
            (Array.update (stArr, slot, 2);
             #live tbl := !(#live tbl) - 1)
          else
            (Array.update (cArr, slot, nc);
             RealArray.update (sArr, slot, ns))
        end
      else if dc = 0 andalso Real.== (ds, 0.0) then
        ()
      else
        let
          val wasEmpty = Array.sub (stArr, slot) = 0
        in
          Array.update (stArr, slot, 1);
          Array.update (!(#keys tbl), slot, k);
          Array.update (cArr, slot, dc);
          RealArray.update (sArr, slot, ds);
          #live tbl := !(#live tbl) + 1;
          if wasEmpty then #used tbl := !(#used tbl) + 1 else ()
        end
    end

  fun csSet (tbl : cs_tbl, k : int, opt : (int * real) option) : (int * real) option =
    case opt of
      NONE =>
        let val slot = csFindSlot (tbl, k)
        in
          if slot < 0 then NONE
          else
            let
              val old = (Array.sub (!(#counts tbl), slot), RealArray.sub (!(#sums tbl), slot))
            in
              Array.update (!(#state tbl), slot, 2);
              #live tbl := !(#live tbl) - 1;
              SOME old
            end
        end
    | SOME (nc, ns) =>
        let
          val (slot, found) = csFindOrInsertSlot (tbl, k)
          val stArr = !(#state tbl)
          val cArr = !(#counts tbl)
          val sArr = !(#sums tbl)
        in
          if found then
            let val old = (Array.sub (cArr, slot), RealArray.sub (sArr, slot))
            in
              Array.update (cArr, slot, nc);
              RealArray.update (sArr, slot, ns);
              SOME old
            end
          else
            let val wasEmpty = Array.sub (stArr, slot) = 0
            in
              Array.update (stArr, slot, 1);
              Array.update (!(#keys tbl), slot, k);
              Array.update (cArr, slot, nc);
              RealArray.update (sArr, slot, ns);
              #live tbl := !(#live tbl) + 1;
              if wasEmpty then #used tbl := !(#used tbl) + 1 else ();
              NONE
            end
        end

  (* Open-addressed int -> (groupKey * count) list table with unboxed fast path for 1 group. *)
  type right_tbl = {
    cap : int ref,
    mask : word ref,
    live : int ref,
    used : int ref,
    state : int array ref,   (* 0 = empty, 1 = live, 2 = tombstone *)
    keys : int array ref,
    g0 : int array ref,
    c0 : int array ref,
    extra : (int * int) list array ref
  }

  fun rtCreate (hint : int) : right_tbl =
    let
      val c = nextPow2AtLeast (hint * 2 + 8)
    in
      {cap = ref c,
       mask = ref (Word.fromInt (c - 1)),
       live = ref 0,
       used = ref 0,
       state = ref (Array.array (c, 0)),
       keys = ref (Array.array (c, 0)),
       g0 = ref (Array.array (c, 0)),
       c0 = ref (Array.array (c, 0)),
       extra = ref (Array.array (c, []))}
    end

  fun rtRehash (tbl : right_tbl, newCap : int) : unit =
    let
      val oldCap = !(#cap tbl)
      val oldState = !(#state tbl)
      val oldKeys = !(#keys tbl)
      val oldG0 = !(#g0 tbl)
      val oldC0 = !(#c0 tbl)
      val oldExtra = !(#extra tbl)
      val newMask = Word.fromInt (newCap - 1)
      val nState = Array.array (newCap, 0)
      val nKeys = Array.array (newCap, 0)
      val nG0 = Array.array (newCap, 0)
      val nC0 = Array.array (newCap, 0)
      val nExtra = Array.array (newCap, [] : (int * int) list)
      fun place (k, g, c, ex) =
        let
          val s0 = Word.toInt (Word.andb (hashIntFast k, newMask))
          fun probe slot =
            if Array.sub (nState, slot) = 0 then
              (Array.update (nState, slot, 1);
               Array.update (nKeys, slot, k);
               Array.update (nG0, slot, g);
               Array.update (nC0, slot, c);
               Array.update (nExtra, slot, ex))
            else
              probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), newMask)))
        in
          probe s0
        end
      fun loop i =
        if i >= oldCap then ()
        else
          (if Array.sub (oldState, i) = 1 then
             place (Array.sub (oldKeys, i), Array.sub (oldG0, i),
                    Array.sub (oldC0, i), Array.sub (oldExtra, i))
           else ();
           loop (i + 1))
      val () = loop 0
    in
      #cap tbl := newCap;
      #mask tbl := newMask;
      #used tbl := !(#live tbl);
      #state tbl := nState;
      #keys tbl := nKeys;
      #g0 tbl := nG0;
      #c0 tbl := nC0;
      #extra tbl := nExtra
    end

  fun rtEnsureSpace (tbl : right_tbl) : unit =
    let
      val u = !(#used tbl)
      val c = !(#cap tbl)
    in
      if (u + 1) * 10 >= c * 7 then
        if !(#live tbl) * 4 <= c then rtRehash (tbl, c)
        else rtRehash (tbl, c * 2)
      else ()
    end

  fun rtFindSlot (tbl : right_tbl, k : int) : int =
    let
      val m = !(#mask tbl)
      val stArr = !(#state tbl)
      val kArr = !(#keys tbl)
      val s0 = Word.toInt (Word.andb (hashIntFast k, m))
      fun probe slot =
        let val st = Array.sub (stArr, slot)
        in
          if st = 0 then ~1
          else if st = 1 andalso Array.sub (kArr, slot) = k then slot
          else probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), m)))
        end
    in
      probe s0
    end

  fun rtFindOrInsertSlot (tbl : right_tbl, k : int) : int * bool =
    let
      val () = rtEnsureSpace tbl
      val m = !(#mask tbl)
      val stArr = !(#state tbl)
      val kArr = !(#keys tbl)
      val s0 = Word.toInt (Word.andb (hashIntFast k, m))
      fun probe (slot, firstTomb) =
        let val st = Array.sub (stArr, slot)
        in
          if st = 0 then
            (if firstTomb >= 0 then (firstTomb, false) else (slot, false))
          else if st = 1 andalso Array.sub (kArr, slot) = k then
            (slot, true)
          else if st = 2 andalso firstTomb < 0 then
            probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), m)), slot)
          else
            probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), m)), firstTomb)
        end
    in
      probe (s0, ~1)
    end

  fun updateExtra ([], g, dc) = if dc = 0 then [] else [(g, dc)]
    | updateExtra ((g1, c1) :: rest, g, dc) =
        if g1 = g then
          let val nc = c1 + dc
          in if nc = 0 then rest else (g1, nc) :: rest end
        else (g1, c1) :: updateExtra (rest, g, dc)

  fun rtAddNoUndo (tbl : right_tbl, k : int, g : int, dc : int) : unit =
    if dc = 0 then ()
    else
      let
        val (slot, found) = rtFindOrInsertSlot (tbl, k)
        val stArr = !(#state tbl)
        val g0Arr = !(#g0 tbl)
        val c0Arr = !(#c0 tbl)
        val exArr = !(#extra tbl)
      in
        if found then
          let
            val pg = Array.sub (g0Arr, slot)
            val pc = Array.sub (c0Arr, slot)
          in
            if pg = g then
              let val nc = pc + dc
              in
                if nc = 0 then
                  case Array.sub (exArr, slot) of
                    [] =>
                      (Array.update (stArr, slot, 2);
                       Array.update (c0Arr, slot, 0);
                       #live tbl := !(#live tbl) - 1)
                  | (g1, c1) :: rest =>
                      (Array.update (g0Arr, slot, g1);
                       Array.update (c0Arr, slot, c1);
                       Array.update (exArr, slot, rest))
                else
                  Array.update (c0Arr, slot, nc)
              end
            else
              Array.update (exArr, slot, updateExtra (Array.sub (exArr, slot), g, dc))
          end
        else
          let val wasEmpty = Array.sub (stArr, slot) = 0
          in
            Array.update (stArr, slot, 1);
            Array.update (!(#keys tbl), slot, k);
            Array.update (g0Arr, slot, g);
            Array.update (c0Arr, slot, dc);
            Array.update (exArr, slot, []);
            #live tbl := !(#live tbl) + 1;
            if wasEmpty then #used tbl := !(#used tbl) + 1 else ()
          end
      end

  fun rtSetBucket (tbl : right_tbl, k : int, opt : (int * int) list option) : (int * int) list option =
    case opt of
      NONE =>
        let val slot = rtFindSlot (tbl, k)
        in
          if slot < 0 then NONE
          else
            let
              val old = (Array.sub (!(#g0 tbl), slot), Array.sub (!(#c0 tbl), slot))
                        :: Array.sub (!(#extra tbl), slot)
            in
              Array.update (!(#state tbl), slot, 2);
              Array.update (!(#c0 tbl), slot, 0);
              Array.update (!(#extra tbl), slot, []);
              #live tbl := !(#live tbl) - 1;
              SOME old
            end
        end
    | SOME [] => rtSetBucket (tbl, k, NONE)
    | SOME ((g, c) :: ex) =>
        let
          val (slot, found) = rtFindOrInsertSlot (tbl, k)
          val stArr = !(#state tbl)
          val g0Arr = !(#g0 tbl)
          val c0Arr = !(#c0 tbl)
          val exArr = !(#extra tbl)
        in
          if found then
            let
              val old = (Array.sub (g0Arr, slot), Array.sub (c0Arr, slot)) :: Array.sub (exArr, slot)
            in
              Array.update (g0Arr, slot, g);
              Array.update (c0Arr, slot, c);
              Array.update (exArr, slot, ex);
              SOME old
            end
          else
            let val wasEmpty = Array.sub (stArr, slot) = 0
            in
              Array.update (stArr, slot, 1);
              Array.update (!(#keys tbl), slot, k);
              Array.update (g0Arr, slot, g);
              Array.update (c0Arr, slot, c);
              Array.update (exArr, slot, ex);
              #live tbl := !(#live tbl) + 1;
              if wasEmpty then #used tbl := !(#used tbl) + 1 else ();
              NONE
            end
        end

  datatype undo_op =
      UndoLeft of int * (int * real) option
    | UndoRight of int * (int * int) list option
    | UndoGroup of int * (int * real) option

  type join_sum_state = {
    leftKeyName : string,
    leftValName : string,
    rightKeyName : string,
    rightGroupName : string,
    leftKeyPrism : int,
    leftValPrism : int,
    rightKeyPrism : int,
    rightGroupPrism : int,
    leftTbl : cs_tbl,
    rightTbl : right_tbl,
    groupTbl : cs_tbl
  }

  datatype view_node =
      Current of join_sum_state
    | Diff of undo_op list * int_join_sum_view

  and int_join_sum_view = View of view_node ref

  fun applyUndoOp (st : join_sum_state, op1 : undo_op) : undo_op =
    case op1 of
      UndoLeft (k, oldOpt) => UndoLeft (k, csSet (#leftTbl st, k, oldOpt))
    | UndoRight (k, oldOpt) => UndoRight (k, rtSetBucket (#rightTbl st, k, oldOpt))
    | UndoGroup (g, oldOpt) => UndoGroup (g, csSet (#groupTbl st, g, oldOpt))

  fun reroot (v as View r : int_join_sum_view) : join_sum_state =
    case !r of
      Current st => st
    | Diff (ops, nextView) =>
        let
          val st = reroot nextView
          val View nextRef = nextView
          val revOps = List.foldl (fn (op1, acc) => applyUndoOp (st, op1) :: acc) [] ops
        in
          nextRef := Diff (revOps, v);
          r := Current st;
          st
        end

  fun csAddUndo (tbl : cs_tbl, k : int, dc : int, ds : real,
                 mkUndo : int * (int * real) option -> undo_op,
                 undoRef : undo_op list ref) : unit =
    let
      val (slot, found) = csFindOrInsertSlot (tbl, k)
      val stArr = !(#state tbl)
      val cArr = !(#counts tbl)
      val sArr = !(#sums tbl)
    in
      if found then
        let
          val oc = Array.sub (cArr, slot)
          val os = RealArray.sub (sArr, slot)
          val nc = oc + dc
          val ns = os + ds
        in
          undoRef := mkUndo (k, SOME (oc, os)) :: !undoRef;
          if nc = 0 andalso Real.== (ns, 0.0) then
            (Array.update (stArr, slot, 2);
             #live tbl := !(#live tbl) - 1)
          else
            (Array.update (cArr, slot, nc);
             RealArray.update (sArr, slot, ns))
        end
      else if dc = 0 andalso Real.== (ds, 0.0) then
        ()
      else
        let val wasEmpty = Array.sub (stArr, slot) = 0
        in
          undoRef := mkUndo (k, NONE) :: !undoRef;
          Array.update (stArr, slot, 1);
          Array.update (!(#keys tbl), slot, k);
          Array.update (cArr, slot, dc);
          RealArray.update (sArr, slot, ds);
          #live tbl := !(#live tbl) + 1;
          if wasEmpty then #used tbl := !(#used tbl) + 1 else ()
        end
    end

  fun rtAddUndo (tbl : right_tbl, k : int, g : int, dc : int, undoRef : undo_op list ref) : unit =
    if dc = 0 then ()
    else
      let
        val (slot, found) = rtFindOrInsertSlot (tbl, k)
        val stArr = !(#state tbl)
        val g0Arr = !(#g0 tbl)
        val c0Arr = !(#c0 tbl)
        val exArr = !(#extra tbl)
      in
        if found then
          let
            val pg = Array.sub (g0Arr, slot)
            val pc = Array.sub (c0Arr, slot)
            val pex = Array.sub (exArr, slot)
          in
            undoRef := UndoRight (k, SOME ((pg, pc) :: pex)) :: !undoRef;
            if pg = g then
              let val nc = pc + dc
              in
                if nc = 0 then
                  case pex of
                    [] =>
                      (Array.update (stArr, slot, 2);
                       Array.update (c0Arr, slot, 0);
                       #live tbl := !(#live tbl) - 1)
                  | (g1, c1) :: rest =>
                      (Array.update (g0Arr, slot, g1);
                       Array.update (c0Arr, slot, c1);
                       Array.update (exArr, slot, rest))
                else
                  Array.update (c0Arr, slot, nc)
              end
            else
              Array.update (exArr, slot, updateExtra (pex, g, dc))
          end
        else
          let val wasEmpty = Array.sub (stArr, slot) = 0
          in
            undoRef := UndoRight (k, NONE) :: !undoRef;
            Array.update (stArr, slot, 1);
            Array.update (!(#keys tbl), slot, k);
            Array.update (g0Arr, slot, g);
            Array.update (c0Arr, slot, dc);
            Array.update (exArr, slot, []);
            #live tbl := !(#live tbl) + 1;
            if wasEmpty then #used tbl := !(#used tbl) + 1 else ()
          end
      end

  fun extractIntCol (r : Rel.t, colName : string, expectedPrism : int) : RelCol.col_data =
    let
      val d = RelInternal.translateExn (fn () => RelInternal.colAt (r, colName))
    in
      if RelColInternal.dataPrismId d <> expectedPrism then
        raise RelCol.TypeMismatch ("IntJoinSum: column '" ^ colName ^ "' is not of expected int type")
      else d
    end

  fun extractRealCol (r : Rel.t, colName : string, expectedPrism : int) : RelCol.col_data =
    let
      val d = RelInternal.translateExn (fn () => RelInternal.colAt (r, colName))
    in
      if RelColInternal.dataPrismId d <> expectedPrism then
        raise RelCol.TypeMismatch ("IntJoinSum: column '" ^ colName ^ "' is not of expected real type")
      else d
    end

  fun intVecOf (d : RelCol.col_data) : int vector option =
    case #repr (RelColInternal.inspect d) of
      RelColInternal.RInt v => SOME v
    | RelColInternal.RAllNull => NONE
    | _ => raise RelCol.TypeMismatch ("IntJoinSum: internal expected RInt for '" ^ RelCol.dataName d ^ "'")

  fun realVecOf (d : RelCol.col_data) : RealVector.vector option =
    case #repr (RelColInternal.inspect d) of
      RelColInternal.RReal v => SOME v
    | RelColInternal.RAllNull => NONE
    | _ => raise RelCol.TypeMismatch ("IntJoinSum: internal expected RReal for '" ^ RelCol.dataName d ^ "'")

  fun collectActiveGroups (groupTbl : cs_tbl) : (int * real) list =
    let
      val cap = !(#cap groupTbl)
      val stArr = !(#state groupTbl)
      val kArr = !(#keys groupTbl)
      val cArr = !(#counts groupTbl)
      val sArr = !(#sums groupTbl)
      fun loop (i, acc) =
        if i >= cap then acc
        else if Array.sub (stArr, i) = 1 andalso Array.sub (cArr, i) > 0 then
          loop (i + 1, (Array.sub (kArr, i), RealArray.sub (sArr, i)) :: acc)
        else
          loop (i + 1, acc)
    in
      ListSort.sort (fn ((g1, _), (g2, _)) => Int.compare (g1, g2)) (loop (0, []))
    end

  fun initIntJoinSum {leftKey : int RelCol.col, leftVal : real RelCol.col,
                      rightKey : int RelCol.col, rightGroup : int RelCol.col}
                     (leftRel : Rel.t, rightRel : Rel.t) : int_join_sum_view * (int * real) list =
    let
      val lkName = RelCol.name leftKey
      val lvName = RelCol.name leftVal
      val rkName = RelCol.name rightKey
      val rgName = RelCol.name rightGroup
      val lkPrism = RelCol.prismId leftKey
      val lvPrism = RelCol.prismId leftVal
      val rkPrism = RelCol.prismId rightKey
      val rgPrism = RelCol.prismId rightGroup

      val lkData = extractIntCol (leftRel, lkName, lkPrism)
      val lvData = extractRealCol (leftRel, lvName, lvPrism)
      val rkData = extractIntCol (rightRel, rkName, rkPrism)
      val rgData = extractIntCol (rightRel, rgName, rgPrism)

      val nL = RelCol.dataLen lkData
      val nR = RelCol.dataLen rkData

      val leftTbl = csCreate nL
      val rightTbl = rtCreate nR
      val groupTbl = csCreate (Int.min (nL, nR) + 16)

      val () =
        if nL = 0 then ()
        else
          case (intVecOf lkData, realVecOf lvData) of
            (SOME lkv, SOME lvv) =>
              if RelCol.nullCount lkData = 0 andalso RelCol.nullCount lvData = 0 then
                let
                  fun loopL i =
                    if i >= nL then ()
                    else
                      (csAddNoUndo (leftTbl, Vector.sub (lkv, i), 1, RealVector.sub (lvv, i));
                       loopL (i + 1))
                in
                  loopL 0
                end
              else
                let
                  fun loopL i =
                    if i >= nL then ()
                    else
                      (if RelCol.isNullAt (lkData, i) orelse RelCol.isNullAt (lvData, i) then ()
                       else csAddNoUndo (leftTbl, Vector.sub (lkv, i), 1, RealVector.sub (lvv, i));
                       loopL (i + 1))
                in
                  loopL 0
                end
          | _ => ()

      val lStArr = !(#state leftTbl)
      val lCArr = !(#counts leftTbl)
      val lSArr = !(#sums leftTbl)

      fun applyRightRow (k : int, g : int) : unit =
        let
          val () = rtAddNoUndo (rightTbl, k, g, 1)
          val lslot = csFindSlot (leftTbl, k)
        in
          if lslot >= 0 andalso Array.sub (lStArr, lslot) = 1 then
            csAddNoUndo (groupTbl, g, Array.sub (lCArr, lslot), RealArray.sub (lSArr, lslot))
          else ()
        end

      val () =
        if nR = 0 then ()
        else
          case (intVecOf rkData, intVecOf rgData) of
            (SOME rkv, SOME rgv) =>
              if RelCol.nullCount rkData = 0 andalso RelCol.nullCount rgData = 0 then
                let
                  fun loopR i =
                    if i >= nR then ()
                    else
                      (applyRightRow (Vector.sub (rkv, i), Vector.sub (rgv, i));
                       loopR (i + 1))
                in
                  loopR 0
                end
              else
                let
                  fun loopR i =
                    if i >= nR then ()
                    else
                      (if RelCol.isNullAt (rkData, i) orelse RelCol.isNullAt (rgData, i) then ()
                       else applyRightRow (Vector.sub (rkv, i), Vector.sub (rgv, i));
                       loopR (i + 1))
                in
                  loopR 0
                end
          | _ => ()

      val st : join_sum_state = {
        leftKeyName = lkName,
        leftValName = lvName,
        rightKeyName = rkName,
        rightGroupName = rgName,
        leftKeyPrism = lkPrism,
        leftValPrism = lvPrism,
        rightKeyPrism = rkPrism,
        rightGroupPrism = rgPrism,
        leftTbl = leftTbl,
        rightTbl = rightTbl,
        groupTbl = groupTbl
      }
      val initPairs = collectActiveGroups groupTbl
    in
      (View (ref (Current st)), initPairs)
    end

  fun stepIntJoinSum (view : int_join_sum_view,
                      leftIns : Rel.t, leftDel : Rel.t,
                      rightIns : Rel.t, rightDel : Rel.t)
      : int_join_sum_view * (int * real) list =
    let
      val st = reroot view
      val lkName = #leftKeyName st
      val lvName = #leftValName st
      val rkName = #rightKeyName st
      val rgName = #rightGroupName st
      val lkPrism = #leftKeyPrism st
      val lvPrism = #leftValPrism st
      val rkPrism = #rightKeyPrism st
      val rgPrism = #rightGroupPrism st

      val lkiD = extractIntCol (leftIns, lkName, lkPrism)
      val lviD = extractRealCol (leftIns, lvName, lvPrism)
      val lkdD = extractIntCol (leftDel, lkName, lkPrism)
      val lvdD = extractRealCol (leftDel, lvName, lvPrism)
      val rkiD = extractIntCol (rightIns, rkName, rkPrism)
      val rgiD = extractIntCol (rightIns, rgName, rgPrism)
      val rkdD = extractIntCol (rightDel, rkName, rkPrism)
      val rgdD = extractIntCol (rightDel, rgName, rgPrism)

      val nLi = RelCol.dataLen lkiD
      val nLd = RelCol.dataLen lkdD
      val nRi = RelCol.dataLen rkiD
      val nRd = RelCol.dataLen rkdD
      val nTotal = nLi + nLd + nRi + nRd
    in
      if nTotal = 0 then
        (view, [])
      else
        let
          val leftTbl = #leftTbl st
          val rightTbl = #rightTbl st
          val groupTbl = #groupTbl st
          val undoRef : undo_op list ref = ref []

          val touchedTbl : (int ref * real ref) IntTable.table =
            IntTable.create (Int.min (nTotal * 2 + 8, 65536))
          val touchedKeys : int list ref = ref []

          fun recordTouched (g : int, dc : int, ds : real) : unit =
            case IntTable.find (touchedTbl, g) of
              SOME (cr, sr) => (cr := !cr + dc; sr := !sr + ds)
            | NONE =>
                (IntTable.insert (touchedTbl, g, (ref dc, ref ds));
                 touchedKeys := g :: !touchedKeys)

          fun stepLeftBatch (kd : RelCol.col_data, vd : RelCol.col_data, n : int, sign : int) : unit =
            if n = 0 then ()
            else
              case (intVecOf kd, realVecOf vd) of
                (SOME kv, SOME vv) =>
                  let
                    val rStArr = !(#state rightTbl)
                    val rG0Arr = !(#g0 rightTbl)
                    val rC0Arr = !(#c0 rightTbl)
                    val rExArr = !(#extra rightTbl)
                    val noNulls = RelCol.nullCount kd = 0 andalso RelCol.nullCount vd = 0
                    fun processRow (k : int, v : real) : unit =
                      let
                        val dv = if sign > 0 then v else ~v
                        val () = csAddUndo (leftTbl, k, sign, dv, UndoLeft, undoRef)
                        val rslot = rtFindSlot (rightTbl, k)
                      in
                        if rslot >= 0 andalso Array.sub (rStArr, rslot) = 1 then
                          let
                            val g0 = Array.sub (rG0Arr, rslot)
                            val c0 = Array.sub (rC0Arr, rslot)
                            val dc0 = sign * c0
                            val ds0 = Real.fromInt dc0 * v
                            val () = csAddUndo (groupTbl, g0, dc0, ds0, UndoGroup, undoRef)
                            val () = recordTouched (g0, dc0, ds0)
                          in
                            case Array.sub (rExArr, rslot) of
                              [] => ()
                            | ex =>
                                List.app (fn (g, rc) =>
                                  let
                                    val dc = sign * rc
                                    val ds = Real.fromInt dc * v
                                  in
                                    csAddUndo (groupTbl, g, dc, ds, UndoGroup, undoRef);
                                    recordTouched (g, dc, ds)
                                  end) ex
                          end
                        else ()
                      end
                    fun loop i =
                      if i >= n then ()
                      else
                        (if noNulls orelse
                            (not (RelCol.isNullAt (kd, i)) andalso not (RelCol.isNullAt (vd, i))) then
                           processRow (Vector.sub (kv, i), RealVector.sub (vv, i))
                         else ();
                         loop (i + 1))
                  in
                    loop 0
                  end
              | _ => ()

          fun stepRightBatch (kd : RelCol.col_data, gd : RelCol.col_data, n : int, sign : int) : unit =
            if n = 0 then ()
            else
              case (intVecOf kd, intVecOf gd) of
                (SOME kv, SOME gv) =>
                  let
                    val lStArr = !(#state leftTbl)
                    val lCArr = !(#counts leftTbl)
                    val lSArr = !(#sums leftTbl)
                    val noNulls = RelCol.nullCount kd = 0 andalso RelCol.nullCount gd = 0
                    fun processRow (k : int, g : int) : unit =
                      let
                        val () = rtAddUndo (rightTbl, k, g, sign, undoRef)
                        val lslot = csFindSlot (leftTbl, k)
                      in
                        if lslot >= 0 andalso Array.sub (lStArr, lslot) = 1 then
                          let
                            val lc = Array.sub (lCArr, lslot)
                            val ls = RealArray.sub (lSArr, lslot)
                            val dc = sign * lc
                            val ds = if sign > 0 then ls else ~ls
                          in
                            csAddUndo (groupTbl, g, dc, ds, UndoGroup, undoRef);
                            recordTouched (g, dc, ds)
                          end
                        else ()
                      end
                    fun loop i =
                      if i >= n then ()
                      else
                        (if noNulls orelse
                            (not (RelCol.isNullAt (kd, i)) andalso not (RelCol.isNullAt (gd, i))) then
                           processRow (Vector.sub (kv, i), Vector.sub (gv, i))
                         else ();
                         loop (i + 1))
                  in
                    loop 0
                  end
              | _ => ()

          val () = stepLeftBatch (lkiD, lviD, nLi, 1)
          val () = stepLeftBatch (lkdD, lvdD, nLd, ~1)
          val () = stepRightBatch (rkiD, rgiD, nRi, 1)
          val () = stepRightBatch (rkdD, rgdD, nRd, ~1)

          val deltas =
            List.foldl (fn (g, acc) =>
              case IntTable.find (touchedTbl, g) of
                NONE => acc
              | SOME (cr, sr) =>
                  let
                    val dc = !cr
                    val ds = !sr
                  in
                    if dc = 0 andalso Real.== (ds, 0.0) then acc
                    else (g, ds) :: acc
                  end) [] (!touchedKeys)
          val sortedDeltas = ListSort.sort (fn ((g1, _), (g2, _)) => Int.compare (g1, g2)) deltas

          val View curRef = view
          val nextView = View (ref (Current st))
          val () = curRef := Diff (!undoRef, nextView)
        in
          (nextView, sortedDeltas)
        end
    end

  fun snapshotIntJoinSum {groupCol : int RelCol.col, sumCol : real RelCol.col}
                         (view : int_join_sum_view) : Rel.t =
    let
      val st = reroot view
      val active = collectActiveGroups (#groupTbl st)
      val arr = Array.fromList active
      val n = Array.length arr
      val gVec = Vector.tabulate (n, fn i => #1 (Array.sub (arr, i)))
      val sVec = RealVector.tabulate (n, fn i => #2 (Array.sub (arr, i)))
      val gData = RelCol.fromVector groupCol gVec
      val sData = RelCol.fromRealVector sumCol sVec
    in
      Rel.fromColumnsWithKey [RelCol.any groupCol] [gData, sData]
    end
end
