(* V8Ivm: Persistent HAMT-backed DBSP Z-set incremental view maintenance engine
   (ZSet with integer weights, joinDelta, stepJoin, groupSumDelta,
   groupSumRealDelta, distinctDelta) for V8 (Pure SML '97). *)
structure V8Ivm =
struct
  type weight = int

  type 'r rel = {
    ord : 'r OrdHash.t,
    eq : 'r * 'r -> bool,
    hash : 'r -> word,
    map : ('r, int) V8Oltp.hash_map
  }

  fun mk (ord : 'r OrdHash.t, map : ('r, int) V8Oltp.hash_map) : 'r rel =
    {ord = ord, eq = OrdHash.equal ord, hash = #hash ord, map = map}

  fun empty (ord : 'r OrdHash.t) : 'r rel =
    mk (ord, V8Oltp.emptyHash)

  fun setWeight (eq, hash) (m : ('r, int) V8Oltp.hash_map, r : 'r, w : int) : ('r, int) V8Oltp.hash_map =
    if w = 0 then V8Oltp.hashRemove (eq, hash) (m, r)
    else V8Oltp.hashInsertWith (eq, hash) (fn (_, nv) => nv) (m, r, w)

  fun addWeight (eq, hash) (m : ('r, int) V8Oltp.hash_map, r : 'r, w : int) : ('r, int) V8Oltp.hash_map =
    if w = 0 then m
    else
      case V8Oltp.hashFind (eq, hash) (m, r) of
        NONE => V8Oltp.hashInsertWith (eq, hash) (fn (_, nv) => nv) (m, r, w)
      | SOME old =>
          let val w' = old + w
          in
            if w' = 0 then V8Oltp.hashRemove (eq, hash) (m, r)
            else V8Oltp.hashInsertWith (eq, hash) (fn (_, nv) => nv) (m, r, w')
          end

  fun singleton (ord : 'r OrdHash.t) (r : 'r, w : int) : 'r rel =
    mk (ord, setWeight (OrdHash.equal ord, #hash ord) (V8Oltp.emptyHash, r, w))

  fun singletonOne (ord : 'r OrdHash.t) (r : 'r) : 'r rel =
    singleton ord (r, 1)

  fun fromWeightedList (ord : 'r OrdHash.t) (items : ('r * int) list) : 'r rel =
    let
      val eq = OrdHash.equal ord
      val h = #hash ord
      val m = List.foldl (fn ((r, w), acc) => addWeight (eq, h) (acc, r, w)) V8Oltp.emptyHash items
    in
      {ord = ord, eq = eq, hash = h, map = m}
    end

  fun fromList (ord : 'r OrdHash.t) (items : 'r list) : 'r rel =
    let
      val eq = OrdHash.equal ord
      val h = #hash ord
      val m = List.foldl (fn (r, acc) => addWeight (eq, h) (acc, r, 1)) V8Oltp.emptyHash items
    in
      {ord = ord, eq = eq, hash = h, map = m}
    end

  fun toWeightedList ({map, ...} : 'r rel) : ('r * int) list =
    List.rev (V8Oltp.hashFold (fn (r, w, acc) => (r, w) :: acc) [] map)

  fun support ({map, ...} : 'r rel) : 'r list =
    List.rev (V8Oltp.hashFold (fn (r, _, acc) => r :: acc) [] map)

  fun supportSize ({map, ...} : 'r rel) : int = #size map
  fun isEmpty ({map, ...} : 'r rel) : bool = #size map = 0
  fun ordOf ({ord, ...} : 'r rel) : 'r OrdHash.t = ord

  fun weight ({eq, hash, map, ...} : 'r rel) (r : 'r) : int =
    case V8Oltp.hashFind (eq, hash) (map, r) of
      SOME w => w
    | NONE => 0

  fun member (rel : 'r rel) (r : 'r) : bool = weight rel r <> 0

  fun totalWeight ({map, ...} : 'r rel) : int =
    V8Oltp.hashFold (fn (_, w, acc) => acc + w) 0 map

  fun equal (r1 : 'r rel, r2 : 'r rel) : bool =
    if supportSize r1 <> supportSize r2 then false
    else
      V8Oltp.hashFold (fn (x, w1, ok) =>
        ok andalso weight r2 x = w1) true (#map r1)

  fun foldl (f : 'r * int * 'a -> 'a) (init : 'a) ({map, ...} : 'r rel) : 'a =
    V8Oltp.hashFold f init map

  fun app (f : 'r * int -> unit) ({map, ...} : 'r rel) : unit =
    V8Oltp.hashFold (fn (r, w, ()) => f (r, w)) () map

  fun add (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    let
      val eq = #eq r1
      val h = #hash r1
    in
      if #size (#map r1) <= #size (#map r2) then
        let val m = V8Oltp.hashFold (fn (r, w1, acc) => addWeight (eq, h) (acc, r, w1)) (#map r2) (#map r1)
        in {ord = #ord r1, eq = eq, hash = h, map = m} end
      else
        let val m = V8Oltp.hashFold (fn (r, w2, acc) => addWeight (eq, h) (acc, r, w2)) (#map r1) (#map r2)
        in {ord = #ord r1, eq = eq, hash = h, map = m} end
    end

  fun negate ({ord, eq, hash, map} : 'r rel) : 'r rel =
    let
      val m = V8Oltp.hashFold (fn (r, w, acc) =>
        V8Oltp.hashInsertWith (eq, hash) (fn (_, nv) => nv) (acc, r, ~w)) V8Oltp.emptyHash map
    in
      {ord = ord, eq = eq, hash = hash, map = m}
    end

  fun sub (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    let
      val eq = #eq r1
      val h = #hash r1
      val m = V8Oltp.hashFold (fn (r, w2, acc) => addWeight (eq, h) (acc, r, ~w2)) (#map r1) (#map r2)
    in
      {ord = #ord r1, eq = eq, hash = h, map = m}
    end

  fun scale (k : int) ({ord, eq, hash, map} : 'r rel) : 'r rel =
    if k = 0 then empty ord
    else
      let
        val m = V8Oltp.hashFold (fn (r, w, acc) => setWeight (eq, hash) (acc, r, k * w)) V8Oltp.emptyHash map
      in
        {ord = ord, eq = eq, hash = hash, map = m}
      end

  fun select (pred : 'r -> bool) ({ord, eq, hash, map} : 'r rel) : 'r rel =
    let
      val m = V8Oltp.hashFold (fn (r, w, acc) =>
        if pred r then V8Oltp.hashInsertWith (eq, hash) (fn (_, nv) => nv) (acc, r, w) else acc)
        V8Oltp.emptyHash map
    in
      {ord = ord, eq = eq, hash = hash, map = m}
    end

  fun map (outOrd : 'b OrdHash.t) (f : 'a -> 'b) ({map = m, ...} : 'a rel) : 'b rel =
    let
      val eq = OrdHash.equal outOrd
      val h = #hash outOrd
      val outMap = V8Oltp.hashFold (fn (a, wa, acc) => addWeight (eq, h) (acc, f a, wa)) V8Oltp.emptyHash m
    in
      {ord = outOrd, eq = eq, hash = h, map = outMap}
    end

  fun distinct ({ord, eq, hash, map} : 'r rel) : 'r rel =
    let
      val m = V8Oltp.hashFold (fn (r, w, acc) =>
        if w > 0 then V8Oltp.hashInsertWith (eq, hash) (fn (_, nv) => nv) (acc, r, 1) else acc)
        V8Oltp.emptyHash map
    in
      {ord = ord, eq = eq, hash = hash, map = m}
    end

  fun buildKeyIndex (keyFn : 'x -> 'k) (keyOrd : 'k OrdHash.t) (m : ('x, int) V8Oltp.hash_map)
                    : ('k, ('x * int) list) V8Oltp.hash_map =
    let
      val kEq = OrdHash.equal keyOrd
      val kH = #hash keyOrd
    in
      V8Oltp.hashFold (fn (x, w, acc) =>
        V8Oltp.hashInsertWith (kEq, kH)
          (fn (NONE, nv) => nv | (SOME old, nv) => nv @ old)
          (acc, keyFn x, [(x, w)])) V8Oltp.emptyHash m
    end

  fun equijoin {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyOrd : 'k OrdHash.t,
                combine : 'a * 'b -> 'c, outOrd : 'c OrdHash.t}
               (r1 : 'a rel, r2 : 'b rel) : 'c rel =
    let
      val kEq = OrdHash.equal keyOrd
      val kH = #hash keyOrd
      val outEq = OrdHash.equal outOrd
      val outH = #hash outOrd
      val outMap =
        if #size (#map r1) <= #size (#map r2) then
          let val idx1 = buildKeyIndex leftKey keyOrd (#map r1)
          in
            V8Oltp.hashFold (fn (b, wb, acc1) =>
              case V8Oltp.hashFind (kEq, kH) (idx1, rightKey b) of
                NONE => acc1
              | SOME ms =>
                  List.foldl (fn ((a, wa), acc2) =>
                    addWeight (outEq, outH) (acc2, combine (a, b), wa * wb)) acc1 ms)
              V8Oltp.emptyHash (#map r2)
          end
        else
          let val idx2 = buildKeyIndex rightKey keyOrd (#map r2)
          in
            V8Oltp.hashFold (fn (a, wa, acc1) =>
              case V8Oltp.hashFind (kEq, kH) (idx2, leftKey a) of
                NONE => acc1
              | SOME ms =>
                  List.foldl (fn ((b, wb), acc2) =>
                    addWeight (outEq, outH) (acc2, combine (a, b), wa * wb)) acc1 ms)
              V8Oltp.emptyHash (#map r1)
          end
    in
      {ord = outOrd, eq = outEq, hash = outH, map = outMap}
    end

  fun joinDelta spec (r, dr, s, ds) =
    add (add (equijoin spec (dr, s), equijoin spec (r, ds)), equijoin spec (dr, ds))

  (* ---- Stateful DBSP Incremental Operators ---- *)

  datatype ('a, 'b, 'k, 'c) join_state = JoinState of {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combine : 'a * 'b -> 'c,
    outOrd : 'c OrdHash.t,
    leftIdx : ('k, 'a rel) V8Oltp.hash_map,
    rightIdx : ('k, 'b rel) V8Oltp.hash_map
  }

  fun indexRelByKey (keyFn : 'x -> 'k) (keyOrd : 'k OrdHash.t) (xOrd : 'x OrdHash.t) (r : 'x rel)
                    : ('k, 'x rel) V8Oltp.hash_map =
    let
      val kEq = OrdHash.equal keyOrd
      val kH = #hash keyOrd
    in
      foldl (fn (x, w, acc) =>
        let
          val k = keyFn x
          val prev = case V8Oltp.hashFind (kEq, kH) (acc, k) of SOME sr => sr | NONE => empty xOrd
          val updated = add (prev, singleton xOrd (x, w))
        in
          if isEmpty updated then V8Oltp.hashRemove (kEq, kH) (acc, k)
          else V8Oltp.hashInsertWith (kEq, kH) (fn (_, nv) => nv) (acc, k, updated)
        end) V8Oltp.emptyHash r
    end

  fun applyDeltaToKeyIndex (keyFn : 'x -> 'k) (keyOrd : 'k OrdHash.t) (xOrd : 'x OrdHash.t)
                           (idx : ('k, 'x rel) V8Oltp.hash_map) (dRel : 'x rel)
                           : ('k, 'x rel) V8Oltp.hash_map =
    let
      val kEq = OrdHash.equal keyOrd
      val kH = #hash keyOrd
    in
      foldl (fn (x, w, acc) =>
        let
          val k = keyFn x
          val prev = case V8Oltp.hashFind (kEq, kH) (acc, k) of SOME sr => sr | NONE => empty xOrd
          val updated = add (prev, singleton xOrd (x, w))
        in
          if isEmpty updated then V8Oltp.hashRemove (kEq, kH) (acc, k)
          else V8Oltp.hashInsertWith (kEq, kH) (fn (_, nv) => nv) (acc, k, updated)
        end) idx dRel
    end

  fun joinDeltaAgainstIndex (keyFn : 'x -> 'k) (keyOrd : 'k OrdHash.t)
                            (combine : 'x * 'y -> 'c) (outOrd : 'c OrdHash.t)
                            (dx : 'x rel) (yIdx : ('k, 'y rel) V8Oltp.hash_map)
                            (flipMul : bool) : 'c rel =
    let
      val kEq = OrdHash.equal keyOrd
      val kH = #hash keyOrd
      val acc =
        foldl (fn (x, wx, acc1) =>
          case V8Oltp.hashFind (kEq, kH) (yIdx, keyFn x) of
            NONE => acc1
          | SOME bucket =>
              foldl (fn (y, wy, acc2) =>
                let val w = if flipMul then wy * wx else wx * wy
                in (combine (x, y), w) :: acc2 end) acc1 bucket) [] dx
    in
      fromWeightedList outOrd acc
    end

  fun initJoin {leftKey, rightKey, keyOrd, combine, outOrd} (r0 : 'a rel, s0 : 'b rel) =
    let
      val leftIdx = indexRelByKey leftKey keyOrd (ordOf r0) r0
      val rightIdx = indexRelByKey rightKey keyOrd (ordOf s0) s0
      val out0 = equijoin {
        leftKey = leftKey, rightKey = rightKey, keyOrd = keyOrd,
        combine = combine, outOrd = outOrd
      } (r0, s0)
      val st = JoinState {
        leftKey = leftKey, rightKey = rightKey, keyOrd = keyOrd,
        combine = combine, outOrd = outOrd,
        leftIdx = leftIdx, rightIdx = rightIdx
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
        leftKey = leftKey, rightKey = rightKey, keyOrd = keyOrd,
        combine = combine, outOrd = outOrd
      } (dL, dR)
      val dOut = add (add (dL_S, L_dR), dL_dR)
      val leftIdx' = applyDeltaToKeyIndex leftKey keyOrd (ordOf dL) leftIdx dL
      val rightIdx' = applyDeltaToKeyIndex rightKey keyOrd (ordOf dR) rightIdx dR
      val st' = JoinState {
        leftKey = leftKey, rightKey = rightKey, keyOrd = keyOrd,
        combine = combine, outOrd = outOrd,
        leftIdx = leftIdx', rightIdx = rightIdx'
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
    groups : ('k, int * int) V8Oltp.hash_map
  }

  fun initGroupSum {key, keyOrd, value, combine, outOrd} (r0 : 'a rel) =
    let
      val kEq = OrdHash.equal keyOrd
      val kH = #hash keyOrd
      val groups0 =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (cOld, sOld) = case V8Oltp.hashFind (kEq, kH) (acc, k) of SOME p => p | NONE => (0, 0)
            val cNew = cOld + w
            val sNew = sOld + w * value a
          in
            if cNew = 0 andalso sNew = 0 then V8Oltp.hashRemove (kEq, kH) (acc, k)
            else V8Oltp.hashInsertWith (kEq, kH) (fn (_, nv) => nv) (acc, k, (cNew, sNew))
          end) V8Oltp.emptyHash r0
      val outItems =
        V8Oltp.hashFold (fn (k, (cnt, sumVal), acc) =>
          if cnt <> 0 then (combine (k, sumVal), 1) :: acc else acc) [] groups0
      val st = GroupSumState {
        key = key, keyOrd = keyOrd, value = value, combine = combine, outOrd = outOrd, groups = groups0
      }
    in
      (st, fromWeightedList outOrd outItems)
    end

  fun groupSumDelta (GroupSumState st, dR : 'a rel) =
    let
      val {key, keyOrd, value, combine, outOrd, groups} = st
      val kEq = OrdHash.equal keyOrd
      val kH = #hash keyOrd
      val touched =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (dcOld, dsOld) = case V8Oltp.hashFind (kEq, kH) (acc, k) of SOME p => p | NONE => (0, 0)
          in
            V8Oltp.hashInsertWith (kEq, kH) (fn (_, nv) => nv) (acc, k, (dcOld + w, dsOld + w * value a))
          end) V8Oltp.emptyHash dR
      val (groups', outItems) =
        V8Oltp.hashFold (fn (k, (dc, ds), (gAcc, oAcc)) =>
          let
            val (cOld, sOld) = case V8Oltp.hashFind (kEq, kH) (gAcc, k) of SOME p => p | NONE => (0, 0)
            val cNew = cOld + dc
            val sNew = sOld + ds
            val gNext =
              if cNew = 0 andalso sNew = 0 then V8Oltp.hashRemove (kEq, kH) (gAcc, k)
              else V8Oltp.hashInsertWith (kEq, kH) (fn (_, nv) => nv) (gAcc, k, (cNew, sNew))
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
        key = key, keyOrd = keyOrd, value = value, combine = combine, outOrd = outOrd, groups = groups'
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
    groups : ('k, int * real) V8Oltp.hash_map
  }

  fun initGroupSumReal {key, keyOrd, value, combine, outOrd} (r0 : 'a rel) =
    let
      val kEq = OrdHash.equal keyOrd
      val kH = #hash keyOrd
      val groups0 =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (cOld, sOld) = case V8Oltp.hashFind (kEq, kH) (acc, k) of SOME p => p | NONE => (0, 0.0)
            val cNew = cOld + w
            val sNew = sOld + Real.fromInt w * value a
          in
            if cNew = 0 andalso Real.== (sNew, 0.0) then V8Oltp.hashRemove (kEq, kH) (acc, k)
            else V8Oltp.hashInsertWith (kEq, kH) (fn (_, nv) => nv) (acc, k, (cNew, sNew))
          end) V8Oltp.emptyHash r0
      val outItems =
        V8Oltp.hashFold (fn (k, (cnt, sumVal), acc) =>
          if cnt <> 0 then (combine (k, sumVal), 1) :: acc else acc) [] groups0
      val st = GroupSumRealState {
        key = key, keyOrd = keyOrd, value = value, combine = combine, outOrd = outOrd, groups = groups0
      }
    in
      (st, fromWeightedList outOrd outItems)
    end

  fun groupSumRealDelta (GroupSumRealState st, dR : 'a rel) =
    let
      val {key, keyOrd, value, combine, outOrd, groups} = st
      val kEq = OrdHash.equal keyOrd
      val kH = #hash keyOrd
      val touched =
        foldl (fn (a, w, acc) =>
          let
            val k = key a
            val (dcOld, dsOld) = case V8Oltp.hashFind (kEq, kH) (acc, k) of SOME p => p | NONE => (0, 0.0)
          in
            V8Oltp.hashInsertWith (kEq, kH) (fn (_, nv) => nv)
              (acc, k, (dcOld + w, dsOld + Real.fromInt w * value a))
          end) V8Oltp.emptyHash dR
      val (groups', outItems) =
        V8Oltp.hashFold (fn (k, (dc, ds), (gAcc, oAcc)) =>
          let
            val (cOld, sOld) = case V8Oltp.hashFind (kEq, kH) (gAcc, k) of SOME p => p | NONE => (0, 0.0)
            val cNew = cOld + dc
            val sNew = sOld + ds
            val gNext =
              if cNew = 0 andalso Real.== (sNew, 0.0) then V8Oltp.hashRemove (kEq, kH) (gAcc, k)
              else V8Oltp.hashInsertWith (kEq, kH) (fn (_, nv) => nv) (gAcc, k, (cNew, sNew))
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
        key = key, keyOrd = keyOrd, value = value, combine = combine, outOrd = outOrd, groups = groups'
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
