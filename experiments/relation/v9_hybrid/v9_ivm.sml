(* DBSP Z-set Incremental View Maintenance (V9Ivm) parameterized over
   --experimental-records _ordHash dictionaries ('a V9Rel.dict).
   Uses V9Oltp.Avl with O(N log N) bottom-up bulk construction and
   O(|delta| log N) persistent join, groupSum, groupCountSumReal, and
   distinct operators. *)
structure V9Ivm =
struct
  type 'r zset = {
    dict : 'r V9Rel.dict,
    tree : ('r, int) V9Oltp.Avl.tree
  }

  fun empty (d : 'r V9Rel.dict) : 'r zset =
    {dict = d, tree = V9Oltp.Avl.empty}

  fun setWeight (cmp : 'r * 'r -> order) (t : ('r, int) V9Oltp.Avl.tree, r : 'r, w : int)
                : ('r, int) V9Oltp.Avl.tree =
    if w = 0 then V9Oltp.Avl.remove cmp (t, r)
    else V9Oltp.Avl.insert cmp (t, r, w)

  fun addWeight (cmp : 'r * 'r -> order) (t : ('r, int) V9Oltp.Avl.tree, r : 'r, w : int)
                : ('r, int) V9Oltp.Avl.tree =
    if w = 0 then t
    else
      case V9Oltp.Avl.find cmp (t, r) of
        NONE => V9Oltp.Avl.insert cmp (t, r, w)
      | SOME old =>
          let val w' = old + w
          in
            if w' = 0 then V9Oltp.Avl.remove cmp (t, r)
            else V9Oltp.Avl.insert cmp (t, r, w')
          end

  fun singleton (d : 'r V9Rel.dict) (r : 'r, w : int) : 'r zset =
    {dict = d, tree = setWeight (#compare d) (V9Oltp.Avl.empty, r, w)}

  fun singletonOne (d : 'r V9Rel.dict) (r : 'r) : 'r zset =
    singleton d (r, 1)

  fun fromWeightedList (d : 'r V9Rel.dict) (items : ('r * int) list) : 'r zset =
    case items of
      [] => empty d
    | _ =>
        let
          val cmp = #compare d
          val arr = Array.fromList items
          val () = ArraySort.sort (fn ((a, _), (b, _)) => cmp (a, b)) arr
          val n = Array.length arr
          val out = DynArray.new (Int.max (8, n), Array.sub (arr, 0))
          fun pack i =
            if i >= n then ()
            else
              let
                val (r0, w0) = Array.sub (arr, i)
                fun scan (j, wSum) =
                  if j >= n then (j, wSum)
                  else
                    let val (rj, wj) = Array.sub (arr, j)
                    in
                      if cmp (r0, rj) = EQUAL then scan (j + 1, wSum + wj)
                      else (j, wSum)
                    end
                val (nextI, wTot) = scan (i + 1, w0)
              in
                if wTot <> 0 then DynArray.push (out, (r0, wTot)) else ();
                pack nextI
              end
          val () = pack 0
          val m = DynArray.length out
          val sortedArr = Array.tabulate (m, fn i => DynArray.sub (out, i))
        in
          {dict = d, tree = V9Oltp.Avl.fromSortedArray (sortedArr, m)}
        end

  fun fromList (d : 'r V9Rel.dict) (items : 'r list) : 'r zset =
    fromWeightedList d (List.map (fn r => (r, 1)) items)

  fun fromRel (d : 'r V9Rel.dict) (rel : 'r V9Rel.rel) : 'r zset =
    fromList d (V9Rel.toList rel)

  fun toWeightedList ({tree, ...} : 'r zset) : ('r * int) list =
    V9Oltp.Avl.toListi tree

  fun support ({tree, ...} : 'r zset) : 'r list =
    V9Oltp.Avl.foldr (fn (r, w, acc) => if w > 0 then r :: acc else acc) [] tree

  fun allKeys ({tree, ...} : 'r zset) : 'r list =
    V9Oltp.Avl.toKeys tree

  fun supportSize ({tree, ...} : 'r zset) : int =
    V9Oltp.Avl.numItems tree

  fun isEmpty ({tree, ...} : 'r zset) : bool =
    V9Oltp.Avl.isEmpty tree

  fun toRel (spec : 'r V9Rel.spec) (z : 'r zset) : 'r V9Rel.rel =
    V9Rel.fromList spec (support z)

  fun weight ({dict, tree} : 'r zset) (r : 'r) : int =
    case V9Oltp.Avl.find (#compare dict) (tree, r) of
      SOME w => w
    | NONE => 0

  fun member (z : 'r zset) (r : 'r) : bool =
    weight z r <> 0

  fun dictOf ({dict, ...} : 'r zset) : 'r V9Rel.dict = dict

  fun totalWeight ({tree, ...} : 'r zset) : int =
    V9Oltp.Avl.foldl (fn (_, w, acc) => acc + w) 0 tree

  fun equal (z1 : 'r zset, z2 : 'r zset) : bool =
    if supportSize z1 <> supportSize z2 then false
    else
      let
        val cmp = #compare (#dict z1)
        fun loop ([], []) = true
          | loop ((a, wa) :: xs, (b, wb) :: ys) =
              cmp (a, b) = EQUAL andalso wa = wb andalso loop (xs, ys)
          | loop _ = false
      in
        loop (toWeightedList z1, toWeightedList z2)
      end

  fun foldl (f : 'r * int * 'a -> 'a) (init : 'a) ({tree, ...} : 'r zset) : 'a =
    V9Oltp.Avl.foldl f init tree

  fun add ({dict, tree = t1} : 'r zset, {tree = t2, ...} : 'r zset) : 'r zset =
    let
      val cmp = #compare dict
      val tOut =
        if V9Oltp.Avl.numItems t1 >= V9Oltp.Avl.numItems t2 then
          V9Oltp.Avl.foldl (fn (r, w, acc) => addWeight cmp (acc, r, w)) t1 t2
        else
          V9Oltp.Avl.foldl (fn (r, w, acc) => addWeight cmp (acc, r, w)) t2 t1
    in
      {dict = dict, tree = tOut}
    end

  fun negate ({dict, tree} : 'r zset) : 'r zset =
    let
      val cmp = #compare dict
      val items = V9Oltp.Avl.foldr (fn (r, w, acc) => (r, ~w) :: acc) [] tree
      val arr = Array.fromList items
    in
      {dict = dict, tree = V9Oltp.Avl.fromSortedArray (arr, Array.length arr)}
    end

  fun sub (z1 : 'r zset, z2 : 'r zset) : 'r zset =
    let
      val cmp = #compare (#dict z1)
      val tOut = V9Oltp.Avl.foldl (fn (r, w, acc) => addWeight cmp (acc, r, ~w)) (#tree z1) (#tree z2)
    in
      {dict = #dict z1, tree = tOut}
    end

  fun scale (k : int) ({dict, tree} : 'r zset) : 'r zset =
    if k = 0 then empty dict
    else
      let
        val items = V9Oltp.Avl.foldr (fn (r, w, acc) => (r, k * w) :: acc) [] tree
        val arr = Array.fromList items
      in
        {dict = dict, tree = V9Oltp.Avl.fromSortedArray (arr, Array.length arr)}
      end

  fun filter (pred : 'r -> bool) ({dict, tree} : 'r zset) : 'r zset =
    let
      val items = V9Oltp.Avl.foldr (fn (r, w, acc) => if pred r then (r, w) :: acc else acc) [] tree
      val arr = Array.fromList items
    in
      {dict = dict, tree = V9Oltp.Avl.fromSortedArray (arr, Array.length arr)}
    end

  val select = filter

  fun map (outDict : 'b V9Rel.dict) (f : 'a -> 'b) ({tree, ...} : 'a zset) : 'b zset =
    let
      val items = V9Oltp.Avl.foldl (fn (r, w, acc) => (f r, w) :: acc) [] tree
    in
      fromWeightedList outDict items
    end

  val project = map

  fun distinct (z : 'a zset) : 'a zset =
    let
      val items = foldl (fn (r, w, acc) => if w > 0 then (r, 1) :: acc else acc) [] z
    in
      fromWeightedList (#dict z) items
    end

  fun indexByKey (keyFn : 'r -> 'k) (keyDict : 'k V9Rel.dict) (z : 'r zset) : ('k, ('r * int) list) V9Oltp.Avl.tree =
    let
      val kCmp = #compare keyDict
    in
      foldl (fn (r, w, acc) =>
        V9Oltp.Avl.insertWith kCmp (fn (old, new) => new @ old) (acc, keyFn r, [(r, w)]))
        V9Oltp.Avl.empty z
    end

  fun equijoin {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyDict : 'k V9Rel.dict,
                combine : 'a * 'b -> 'c, outDict : 'c V9Rel.dict}
               (z1 : 'a zset, z2 : 'b zset) : 'c zset =
    if isEmpty z1 orelse isEmpty z2 then empty outDict
    else
      let
        val kCmp = #compare keyDict
        val acc = ref []
      in
        if supportSize z2 <= supportSize z1 then
          let
            val idx2 = indexByKey rightKey keyDict z2
            val () = foldl (fn (a, wa, ()) =>
              case V9Oltp.Avl.find kCmp (idx2, leftKey a) of
                NONE => ()
              | SOME matches =>
                  List.app (fn (b, wb) => acc := (combine (a, b), wa * wb) :: !acc) matches)
              () z1
          in
            fromWeightedList outDict (!acc)
          end
        else
          let
            val idx1 = indexByKey leftKey keyDict z1
            val () = foldl (fn (b, wb, ()) =>
              case V9Oltp.Avl.find kCmp (idx1, rightKey b) of
                NONE => ()
              | SOME matches =>
                  List.app (fn (a, wa) => acc := (combine (a, b), wa * wb) :: !acc) matches)
              () z2
          in
            fromWeightedList outDict (!acc)
          end
      end

  fun groupSum {key : 'a -> 'k, keyDict : 'k V9Rel.dict, value : 'a -> int,
                combine : 'k * int -> 'c, outDict : 'c V9Rel.dict} (z : 'a zset) : 'c zset =
    let
      val kCmp = #compare keyDict
      val grouped =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (cOld, sOld) = getOpt (V9Oltp.Avl.find kCmp (acc, k), (0, 0))
          in
            V9Oltp.Avl.insert kCmp (acc, k, (cOld + w, sOld + w * value a))
          end) V9Oltp.Avl.empty z
      val items =
        V9Oltp.Avl.foldl (fn (k, (cnt, s), acc) =>
          if cnt <> 0 then (combine (k, s), 1) :: acc else acc) [] grouped
    in
      fromWeightedList outDict items
    end

  fun groupSumReal {key : 'a -> 'k, keyDict : 'k V9Rel.dict, value : 'a -> real,
                    combine : 'k * real -> 'c, outDict : 'c V9Rel.dict} (z : 'a zset) : 'c zset =
    let
      val kCmp = #compare keyDict
      val grouped =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (cOld, sOld) = getOpt (V9Oltp.Avl.find kCmp (acc, k), (0, 0.0))
          in
            V9Oltp.Avl.insert kCmp (acc, k, (cOld + w, sOld + Real.fromInt w * value a))
          end) V9Oltp.Avl.empty z
      val items =
        V9Oltp.Avl.foldl (fn (k, (cnt, s), acc) =>
          if cnt <> 0 then (combine (k, s), 1) :: acc else acc) [] grouped
    in
      fromWeightedList outDict items
    end

  fun groupCountSumReal {key : 'a -> 'k, keyDict : 'k V9Rel.dict, value : 'a -> real,
                         combine : 'k * int * real -> 'c, outDict : 'c V9Rel.dict} (z : 'a zset) : 'c zset =
    let
      val kCmp = #compare keyDict
      val grouped =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (cOld, sOld) = getOpt (V9Oltp.Avl.find kCmp (acc, k), (0, 0.0))
          in
            V9Oltp.Avl.insert kCmp (acc, k, (cOld + w, sOld + Real.fromInt w * value a))
          end) V9Oltp.Avl.empty z
      val items =
        V9Oltp.Avl.foldl (fn (k, (cnt, s), acc) =>
          if cnt <> 0 then (combine (k, cnt, s), 1) :: acc else acc) [] grouped
    in
      fromWeightedList outDict items
    end

  (* ---- DBSP Stateless & Stateful Incremental Operators ---- *)

  fun selectDelta pred dz = filter pred dz
  fun projectDelta outDict f dz = map outDict f dz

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
    keyDict : 'k V9Rel.dict,
    combine : 'a * 'b -> 'c,
    outDict : 'c V9Rel.dict,
    leftIdx : ('k, 'a zset) V9Oltp.Avl.tree,
    rightIdx : ('k, 'b zset) V9Oltp.Avl.tree
  }

  fun indexZsetByKey (keyFn : 'x -> 'k) (keyDict : 'k V9Rel.dict) (xDict : 'x V9Rel.dict) (z : 'x zset)
                     : ('k, 'x zset) V9Oltp.Avl.tree =
    let
      val kCmp = #compare keyDict
    in
      foldl (fn (x, w, acc) =>
        let
          val k = keyFn x
          val prev = getOpt (V9Oltp.Avl.find kCmp (acc, k), empty xDict)
          val updated = add (prev, singleton xDict (x, w))
        in
          if isEmpty updated then V9Oltp.Avl.remove kCmp (acc, k)
          else V9Oltp.Avl.insert kCmp (acc, k, updated)
        end) V9Oltp.Avl.empty z
    end

  fun applyDeltaToKeyIndex (keyFn : 'x -> 'k) (keyDict : 'k V9Rel.dict) (xDict : 'x V9Rel.dict)
                           (idx : ('k, 'x zset) V9Oltp.Avl.tree) (dz : 'x zset)
                           : ('k, 'x zset) V9Oltp.Avl.tree =
    let val kCmp = #compare keyDict
    in
      foldl (fn (x, w, acc) =>
        let
          val k = keyFn x
          val prev = getOpt (V9Oltp.Avl.find kCmp (acc, k), empty xDict)
          val updated = add (prev, singleton xDict (x, w))
        in
          if isEmpty updated then V9Oltp.Avl.remove kCmp (acc, k)
          else V9Oltp.Avl.insert kCmp (acc, k, updated)
        end) idx dz
    end

  fun joinDeltaAgainstIndex (keyFn : 'x -> 'k) (keyDict : 'k V9Rel.dict)
                            (combine : 'x * 'y -> 'c) (outDict : 'c V9Rel.dict)
                            (dx : 'x zset) (yIdx : ('k, 'y zset) V9Oltp.Avl.tree)
                            : 'c zset =
    if isEmpty dx then empty outDict
    else
      let
        val kCmp = #compare keyDict
        val acc =
          foldl (fn (x, wx, acc1) =>
            case V9Oltp.Avl.find kCmp (yIdx, keyFn x) of
              NONE => acc1
            | SOME bucket =>
                foldl (fn (y, wy, acc2) => (combine (x, y), wx * wy) :: acc2) acc1 bucket) [] dx
      in
        fromWeightedList outDict acc
      end

  fun initJoin {leftKey, rightKey, keyDict, combine, outDict} (r0 : 'a zset, s0 : 'b zset) =
    let
      val leftIdx = indexZsetByKey leftKey keyDict (#dict r0) r0
      val rightIdx = indexZsetByKey rightKey keyDict (#dict s0) s0
      val out0 = equijoin {
        leftKey = leftKey, rightKey = rightKey, keyDict = keyDict,
        combine = combine, outDict = outDict
      } (r0, s0)
      val st = JoinState {
        leftKey = leftKey, rightKey = rightKey, keyDict = keyDict,
        combine = combine, outDict = outDict,
        leftIdx = leftIdx, rightIdx = rightIdx
      }
    in
      (st, out0)
    end

  fun stepJoin (JoinState st, dL : 'a zset, dR : 'b zset) =
    let
      val {leftKey, rightKey, keyDict, combine, outDict, leftIdx, rightIdx} = st
      val dL_S = joinDeltaAgainstIndex leftKey keyDict combine outDict dL rightIdx
      val L_dR = joinDeltaAgainstIndex rightKey keyDict (fn (b, a) => combine (a, b)) outDict dR leftIdx
      val dL_dR = equijoin {
        leftKey = leftKey, rightKey = rightKey, keyDict = keyDict,
        combine = combine, outDict = outDict
      } (dL, dR)
      val dOut = add (add (dL_S, L_dR), dL_dR)
      val leftIdx' = applyDeltaToKeyIndex leftKey keyDict (#dict dL) leftIdx dL
      val rightIdx' = applyDeltaToKeyIndex rightKey keyDict (#dict dR) rightIdx dR
      val st' = JoinState {
        leftKey = leftKey, rightKey = rightKey, keyDict = keyDict,
        combine = combine, outDict = outDict,
        leftIdx = leftIdx', rightIdx = rightIdx'
      }
    in
      (st', dOut)
    end

  datatype ('a, 'k, 'c) group_sum_state = GroupSumState of {
    key : 'a -> 'k,
    keyDict : 'k V9Rel.dict,
    value : 'a -> int,
    combine : 'k * int -> 'c,
    outDict : 'c V9Rel.dict,
    groups : ('k, int * int) V9Oltp.Avl.tree
  }

  fun initGroupSum {key, keyDict, value, combine, outDict} (r0 : 'a zset) =
    let
      val kCmp = #compare keyDict
      val groups0 =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (cOld, sOld) = getOpt (V9Oltp.Avl.find kCmp (acc, k), (0, 0))
            val cNew = cOld + w
            val sNew = sOld + w * value a
          in
            if cNew = 0 andalso sNew = 0 then V9Oltp.Avl.remove kCmp (acc, k)
            else V9Oltp.Avl.insert kCmp (acc, k, (cNew, sNew))
          end) V9Oltp.Avl.empty r0
      val outItems =
        V9Oltp.Avl.foldl (fn (k, (cnt, sumVal), acc) =>
          if cnt <> 0 then (combine (k, sumVal), 1) :: acc else acc) [] groups0
      val st = GroupSumState {
        key = key, keyDict = keyDict, value = value,
        combine = combine, outDict = outDict, groups = groups0
      }
    in
      (st, fromWeightedList outDict outItems)
    end

  fun groupSumDelta (GroupSumState st, dR : 'a zset) =
    let
      val {key, keyDict, value, combine, outDict, groups} = st
      val kCmp = #compare keyDict
      val touched =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (dcOld, dsOld) = getOpt (V9Oltp.Avl.find kCmp (acc, k), (0, 0))
          in
            V9Oltp.Avl.insert kCmp (acc, k, (dcOld + w, dsOld + w * value a))
          end) V9Oltp.Avl.empty dR
      val (groups', outItems) =
        V9Oltp.Avl.foldl (fn (k, (dc, ds), (gAcc, oAcc)) =>
          let
            val (cOld, sOld) = getOpt (V9Oltp.Avl.find kCmp (gAcc, k), (0, 0))
            val cNew = cOld + dc
            val sNew = sOld + ds
            val gNext =
              if cNew = 0 andalso sNew = 0 then V9Oltp.Avl.remove kCmp (gAcc, k)
              else V9Oltp.Avl.insert kCmp (gAcc, k, (cNew, sNew))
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
        key = key, keyDict = keyDict, value = value,
        combine = combine, outDict = outDict, groups = groups'
      }
    in
      (st', fromWeightedList outDict outItems)
    end

  datatype ('a, 'k, 'c) group_sum_real_state = GroupSumRealState of {
    key : 'a -> 'k,
    keyDict : 'k V9Rel.dict,
    value : 'a -> real,
    combine : 'k * real -> 'c,
    outDict : 'c V9Rel.dict,
    groups : ('k, int * real) V9Oltp.Avl.tree
  }

  fun initGroupSumReal {key, keyDict, value, combine, outDict} (r0 : 'a zset) =
    let
      val kCmp = #compare keyDict
      val groups0 =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (cOld, sOld) = getOpt (V9Oltp.Avl.find kCmp (acc, k), (0, 0.0))
            val cNew = cOld + w
            val sNew = sOld + Real.fromInt w * value a
          in
            if cNew = 0 andalso Real.== (sNew, 0.0) then V9Oltp.Avl.remove kCmp (acc, k)
            else V9Oltp.Avl.insert kCmp (acc, k, (cNew, sNew))
          end) V9Oltp.Avl.empty r0
      val outItems =
        V9Oltp.Avl.foldl (fn (k, (cnt, sumVal), acc) =>
          if cnt <> 0 then (combine (k, sumVal), 1) :: acc else acc) [] groups0
      val st = GroupSumRealState {
        key = key, keyDict = keyDict, value = value,
        combine = combine, outDict = outDict, groups = groups0
      }
    in
      (st, fromWeightedList outDict outItems)
    end

  fun groupSumRealDelta (GroupSumRealState st, dR : 'a zset) =
    let
      val {key, keyDict, value, combine, outDict, groups} = st
      val kCmp = #compare keyDict
      val touched =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (dcOld, dsOld) = getOpt (V9Oltp.Avl.find kCmp (acc, k), (0, 0.0))
          in
            V9Oltp.Avl.insert kCmp (acc, k, (dcOld + w, dsOld + Real.fromInt w * value a))
          end) V9Oltp.Avl.empty dR
      val (groups', outItems) =
        V9Oltp.Avl.foldl (fn (k, (dc, ds), (gAcc, oAcc)) =>
          let
            val (cOld, sOld) = getOpt (V9Oltp.Avl.find kCmp (gAcc, k), (0, 0.0))
            val cNew = cOld + dc
            val sNew = sOld + ds
            val gNext =
              if cNew = 0 andalso Real.== (sNew, 0.0) then V9Oltp.Avl.remove kCmp (gAcc, k)
              else V9Oltp.Avl.insert kCmp (gAcc, k, (cNew, sNew))
            val oNext =
              if cOld <> 0 andalso cNew <> 0 andalso Real.== (sOld, sNew) then oAcc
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
        key = key, keyDict = keyDict, value = value,
        combine = combine, outDict = outDict, groups = groups'
      }
    in
      (st', fromWeightedList outDict outItems)
    end

  datatype ('a, 'k, 'c) group_count_sum_real_state = GroupCountSumRealState of {
    key : 'a -> 'k,
    keyDict : 'k V9Rel.dict,
    value : 'a -> real,
    combine : 'k * int * real -> 'c,
    outDict : 'c V9Rel.dict,
    groups : ('k, int * real) V9Oltp.Avl.tree
  }

  fun initGroupCountSumReal {key, keyDict, value, combine, outDict} (r0 : 'a zset) =
    let
      val kCmp = #compare keyDict
      val groups0 =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (cOld, sOld) = getOpt (V9Oltp.Avl.find kCmp (acc, k), (0, 0.0))
            val cNew = cOld + w
            val sNew = sOld + Real.fromInt w * value a
          in
            if cNew = 0 andalso Real.== (sNew, 0.0) then V9Oltp.Avl.remove kCmp (acc, k)
            else V9Oltp.Avl.insert kCmp (acc, k, (cNew, sNew))
          end) V9Oltp.Avl.empty r0
      val outItems =
        V9Oltp.Avl.foldl (fn (k, (cnt, sumVal), acc) =>
          if cnt <> 0 then (combine (k, cnt, sumVal), 1) :: acc else acc) [] groups0
      val st = GroupCountSumRealState {
        key = key, keyDict = keyDict, value = value,
        combine = combine, outDict = outDict, groups = groups0
      }
    in
      (st, fromWeightedList outDict outItems)
    end

  fun groupCountSumRealDelta (GroupCountSumRealState st, dR : 'a zset) =
    let
      val {key, keyDict, value, combine, outDict, groups} = st
      val kCmp = #compare keyDict
      val touched =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (dcOld, dsOld) = getOpt (V9Oltp.Avl.find kCmp (acc, k), (0, 0.0))
          in
            V9Oltp.Avl.insert kCmp (acc, k, (dcOld + w, dsOld + Real.fromInt w * value a))
          end) V9Oltp.Avl.empty dR
      val (groups', outItems) =
        V9Oltp.Avl.foldl (fn (k, (dc, ds), (gAcc, oAcc)) =>
          let
            val (cOld, sOld) = getOpt (V9Oltp.Avl.find kCmp (gAcc, k), (0, 0.0))
            val cNew = cOld + dc
            val sNew = sOld + ds
            val gNext =
              if cNew = 0 andalso Real.== (sNew, 0.0) then V9Oltp.Avl.remove kCmp (gAcc, k)
              else V9Oltp.Avl.insert kCmp (gAcc, k, (cNew, sNew))
            val oNext =
              if cOld = cNew andalso Real.== (sOld, sNew) then oAcc
              else
                let
                  val o1 = if cOld <> 0 then (combine (k, cOld, sOld), ~1) :: oAcc else oAcc
                  val o2 = if cNew <> 0 then (combine (k, cNew, sNew), 1) :: o1 else o1
                in
                  o2
                end
          in
            (gNext, oNext)
          end) (groups, []) touched
      val st' = GroupCountSumRealState {
        key = key, keyDict = keyDict, value = value,
        combine = combine, outDict = outDict, groups = groups'
      }
    in
      (st', fromWeightedList outDict outItems)
    end

  datatype 'a distinct_state = DistinctState of {
    dict : 'a V9Rel.dict,
    counts : ('a, int) V9Oltp.Avl.tree
  }

  fun initDistinct (dict : 'a V9Rel.dict) (r0 : 'a zset) : 'a distinct_state * 'a zset =
    let
      val cmp = #compare dict
      val (counts0, outItems) =
        foldl (fn (r, w, (cAcc, oAcc)) =>
          if w = 0 then (cAcc, oAcc)
          else
            let
              val cAcc' = V9Oltp.Avl.insert cmp (cAcc, r, w)
              val oAcc' = if w > 0 then (r, 1) :: oAcc else oAcc
            in
              (cAcc', oAcc')
            end) (V9Oltp.Avl.empty, []) r0
    in
      (DistinctState {dict = dict, counts = counts0}, fromWeightedList dict outItems)
    end

  fun distinctDelta (DistinctState {dict, counts}, dR : 'a zset) : 'a distinct_state * 'a zset =
    let
      val cmp = #compare dict
      val (counts', outItems) =
        foldl (fn (r, dw, (cAcc, oAcc)) =>
          if dw = 0 then (cAcc, oAcc)
          else
            let
              val cOld = getOpt (V9Oltp.Avl.find cmp (cAcc, r), 0)
              val cNew = cOld + dw
              val cAcc' =
                if cNew = 0 then V9Oltp.Avl.remove cmp (cAcc, r)
                else V9Oltp.Avl.insert cmp (cAcc, r, cNew)
              val wOld = if cOld > 0 then 1 else 0
              val wNew = if cNew > 0 then 1 else 0
              val dOut = wNew - wOld
              val oAcc' = if dOut = 0 then oAcc else (r, dOut) :: oAcc
            in
              (cAcc', oAcc')
            end) (counts, []) dR
    in
      (DistinctState {dict = dict, counts = counts'}, fromWeightedList dict outItems)
    end
end
