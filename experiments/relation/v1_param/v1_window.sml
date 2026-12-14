(* Tier 2 Explicit Ordered & Window Layer for V1 Parametric Record Relations:
   orderBy, head/tail/slice, partitionBy + window functions (rowNumber, rank,
   denseRank, lag, lead, cumsum, cumprod, cummin, cummax), count-based &
   range-based rolling statistics, and backward/forward/nearest asofJoin. *)
structure V1Window =
struct
  datatype asof_direction = Backward | Forward | Nearest

  datatype 'r ordered = Ordered of {
    name : string option,
    rows : 'r vector,
    columns : 'r V1Rel.col_desc list,
    fds : (string list * string list) list
  }

  type ('r, 'a) win_op = 'r vector -> 'a vector

  fun orderBy (cmp : 'r * 'r -> order) (rel : 'r V1Rel.rel) : 'r ordered =
    let
      val s = V1Rel.specOf rel
      val sorted = ListSort.sort cmp (V1Rel.toSortedList rel)
    in
      Ordered {
        name = #name s,
        rows = Vector.fromList sorted,
        columns = #columns s,
        fds = #fds s
      }
    end

  fun orderByDesc (get : 'r -> 'k, cmp : 'k * 'k -> order) (rel : 'r V1Rel.rel) : 'r ordered =
    orderBy (fn (a, b) => cmp (get b, get a)) rel

  fun fromOrderedList {name : string option, columns : 'r V1Rel.col_desc list, fds : (string list * string list) list}
                      (xs : 'r list) : 'r ordered =
    Ordered {
      name = name,
      rows = Vector.fromList xs,
      columns = columns,
      fds = fds
    }

  fun toOrderedList (Ordered {rows, ...} : 'r ordered) : 'r list =
    Vector.foldr (fn (r, acc) => r :: acc) [] rows

  fun toVector (Ordered {rows, ...} : 'r ordered) : 'r vector = rows

  fun length (Ordered {rows, ...} : 'r ordered) : int = Vector.length rows

  fun isEmpty (oRel : 'r ordered) : bool = length oRel = 0

  fun toRel (spec : 'r V1Rel.spec) (Ordered {rows, ...} : 'r ordered) : 'r V1Rel.rel =
    V1Rel.fromList spec (Vector.foldr (fn (r, acc) => r :: acc) [] rows)

  fun slice (start : int, len : int) (Ordered {name, rows, columns, fds} : 'r ordered) : 'r ordered =
    let
      val total = Vector.length rows
      val s0 = Int.max (0, Int.min (start, total))
      val avail = total - s0
      val l0 = Int.max (0, Int.min (len, avail))
      val rows' = Vector.tabulate (l0, fn i => Vector.sub (rows, s0 + i))
    in
      Ordered {name = name, rows = rows', columns = columns, fds = fds}
    end

  fun head (n : int) (oRel : 'r ordered) : 'r ordered =
    slice (0, Int.max (0, n)) oRel

  fun tail (n : int) (oRel : 'r ordered) : 'r ordered =
    let
      val total = length oRel
      val k = Int.max (0, Int.min (n, total))
    in
      slice (total - k, k) oRel
    end

  fun filter (pred : 'r -> bool) (Ordered {name, rows, columns, fds} : 'r ordered) : 'r ordered =
    let
      val kept =
        Vector.foldr (fn (r, acc) => if pred r then r :: acc else acc) [] rows
    in
      Ordered {name = name, rows = Vector.fromList kept, columns = columns, fds = fds}
    end

  fun map {columns : 'r2 V1Rel.col_desc list, f : 'r1 -> 'r2}
          (Ordered {name, rows, fds, ...} : 'r1 ordered) : 'r2 ordered =
    Ordered {
      name = name,
      rows = Vector.map f rows,
      columns = columns,
      fds = fds
    }

  fun reorder (cmp : 'r * 'r -> order) (Ordered {name, rows, columns, fds} : 'r ordered) : 'r ordered =
    Ordered {
      name = name,
      rows = VectorSort.sort cmp rows,
      columns = columns,
      fds = fds
    }

  fun hstack {columns : 'r3 V1Rel.col_desc list, combine : 'r1 * 'r2 -> 'r3}
             (Ordered {name, rows = r1, ...} : 'r1 ordered,
              Ordered {rows = r2, ...} : 'r2 ordered) : 'r3 ordered =
    let
      val n1 = Vector.length r1
      val n2 = Vector.length r2
    in
      if n1 <> n2 then
        raise V1Rel.SizeMismatch ("V1Window.hstack: size mismatch (" ^ Int.toString n1
                                  ^ " vs " ^ Int.toString n2 ^ ")")
      else
        Ordered {
          name = name,
          rows = Vector.tabulate (n1, fn i => combine (Vector.sub (r1, i), Vector.sub (r2, i))),
          columns = columns,
          fds = []
        }
    end

  (* ---- Partitioning ---- *)

  fun partitionVector (get : 'r -> 'k, oh : 'k OrdHash.t) (rows : 'r vector) : ('k * int list * 'r list) list =
    let
      val cmp = #compare oh
      val hash = #hash oh
      val eq = fn (a, b) => cmp (a, b) = EQUAL
      val n = Vector.length rows
      fun go (i, map, keysRev) =
        if i >= n then (map, List.rev keysRev)
        else
          let
            val r = Vector.sub (rows, i)
            val k = get r
            val _ = hash k
            val _ = cmp (k, k)
          in
            case V1Index.hashFind (eq, hash) (map, k) of
              NONE =>
                let
                  val m' = V1Index.hashInsertWith (eq, hash) (fn (_, x) => x) (map, k, ([i], [r]))
                in
                  go (i + 1, m', k :: keysRev)
                end
            | SOME _ =>
                let
                  val m' =
                    V1Index.hashInsertWith (eq, hash)
                      (fn (SOME (is, rs), ([ni], [nr])) => (ni :: is, nr :: rs)
                        | (_, x) => x)
                      (map, k, ([i], [r]))
                in
                  go (i + 1, m', keysRev)
                end
          end
      val (map, keys) = go (0, V1Index.emptyHashMap, [])
      val sortedKeys = ListSort.sort cmp keys
    in
      List.map (fn k =>
        case V1Index.hashFind (eq, hash) (map, k) of
          SOME (isRev, rsRev) => (k, List.rev isRev, List.rev rsRev)
        | NONE => (k, [], [])) sortedKeys
    end

  fun partitionOrdered {get : 'r -> 'k, ordHash : 'k OrdHash.t}
                       (Ordered {name, rows, columns, fds} : 'r ordered)
                       : ('k * 'r ordered) list =
    let
      val parts = partitionVector (get, ordHash) rows
    in
      List.map (fn (k, _, rs) =>
        (k, Ordered {name = name, rows = Vector.fromList rs, columns = columns, fds = fds})) parts
    end

  fun partitionBy {get : 'r -> 'k, ordHash : 'k OrdHash.t, order : 'r * 'r -> order}
                  (rel : 'r V1Rel.rel) : ('k * 'r ordered) list =
    let
      val s = V1Rel.specOf rel
      val parts = partitionVector (get, ordHash) (Vector.fromList (V1Rel.toSortedList rel))
    in
      List.map (fn (k, _, rs) =>
        (k, Ordered {
          name = #name s,
          rows = Vector.fromList (ListSort.sort order rs),
          columns = #columns s,
          fds = #fds s
        })) parts
    end

  (* ---- Window Operators ---- *)

  fun rowNumber (rows : 'r vector) : int vector =
    Vector.tabulate (Vector.length rows, fn i => i + 1)

  fun rank (cmp : 'r * 'r -> order) (rows : 'r vector) : int vector =
    let
      val n = Vector.length rows
    in
      if n = 0 then Vector.fromList []
      else
        let
          val arr = Array.array (n, 1)
          fun go (i, curRank) =
            if i >= n then ()
            else
              let
                val same = cmp (Vector.sub (rows, i - 1), Vector.sub (rows, i)) = EQUAL
                val r = if same then curRank else i + 1
              in
                Array.update (arr, i, r);
                go (i + 1, r)
              end
          val () = go (1, 1)
        in
          Array.vector arr
        end
    end

  fun denseRank (cmp : 'r * 'r -> order) (rows : 'r vector) : int vector =
    let
      val n = Vector.length rows
    in
      if n = 0 then Vector.fromList []
      else
        let
          val arr = Array.array (n, 1)
          fun go (i, curRank) =
            if i >= n then ()
            else
              let
                val same = cmp (Vector.sub (rows, i - 1), Vector.sub (rows, i)) = EQUAL
                val r = if same then curRank else curRank + 1
              in
                Array.update (arr, i, r);
                go (i + 1, r)
              end
          val () = go (1, 1)
        in
          Array.vector arr
        end
    end

  fun lag (k : int, get : 'r -> 'a) (rows : 'r vector) : 'a option vector =
    let
      val n = Vector.length rows
      val d = Int.max (0, k)
    in
      Vector.tabulate (n, fn i =>
        if i < d then NONE else SOME (get (Vector.sub (rows, i - d))))
    end

  fun lead (k : int, get : 'r -> 'a) (rows : 'r vector) : 'a option vector =
    let
      val n = Vector.length rows
      val d = Int.max (0, k)
    in
      Vector.tabulate (n, fn i =>
        if i + d >= n then NONE else SOME (get (Vector.sub (rows, i + d))))
    end

  fun cumsum (get : 'r -> real) (rows : 'r vector) : real vector =
    let
      val n = Vector.length rows
      val arr = Array.array (n, 0.0)
      fun go (i, acc) =
        if i >= n then ()
        else
          let val acc' = acc + get (Vector.sub (rows, i))
          in Array.update (arr, i, acc'); go (i + 1, acc') end
      val () = go (0, 0.0)
    in
      Array.vector arr
    end

  fun cumsumInt (get : 'r -> int) (rows : 'r vector) : int vector =
    let
      val n = Vector.length rows
      val arr = Array.array (n, 0)
      fun go (i, acc) =
        if i >= n then ()
        else
          let val acc' = acc + get (Vector.sub (rows, i))
          in Array.update (arr, i, acc'); go (i + 1, acc') end
      val () = go (0, 0)
    in
      Array.vector arr
    end

  fun cumprod (get : 'r -> real) (rows : 'r vector) : real vector =
    let
      val n = Vector.length rows
      val arr = Array.array (n, 1.0)
      fun go (i, acc) =
        if i >= n then ()
        else
          let val acc' = acc * get (Vector.sub (rows, i))
          in Array.update (arr, i, acc'); go (i + 1, acc') end
      val () = go (0, 1.0)
    in
      Array.vector arr
    end

  fun cumminBy (get : 'r -> 'a, cmp : 'a * 'a -> order) (rows : 'r vector) : 'a vector =
    let
      val n = Vector.length rows
    in
      if n = 0 then Vector.fromList []
      else
        let
          val x0 = get (Vector.sub (rows, 0))
          val arr = Array.array (n, x0)
          fun go (i, best) =
            if i >= n then ()
            else
              let
                val x = get (Vector.sub (rows, i))
                val best' = if cmp (x, best) = LESS then x else best
              in
                Array.update (arr, i, best');
                go (i + 1, best')
              end
          val () = go (1, x0)
        in
          Array.vector arr
        end
    end

  fun cummaxBy (get : 'r -> 'a, cmp : 'a * 'a -> order) (rows : 'r vector) : 'a vector =
    let
      val n = Vector.length rows
    in
      if n = 0 then Vector.fromList []
      else
        let
          val x0 = get (Vector.sub (rows, 0))
          val arr = Array.array (n, x0)
          fun go (i, best) =
            if i >= n then ()
            else
              let
                val x = get (Vector.sub (rows, i))
                val best' = if cmp (x, best) = GREATER then x else best
              in
                Array.update (arr, i, best');
                go (i + 1, best')
              end
          val () = go (1, x0)
        in
          Array.vector arr
        end
    end

  fun cummin (get : 'r -> real) : ('r, real) win_op =
    cumminBy (get, #compare OrdHash.realTotal)

  fun cummax (get : 'r -> real) : ('r, real) win_op =
    cummaxBy (get, #compare OrdHash.realTotal)

  (* ---- Rolling Window Operators (Count-Based & Range-Based) ---- *)

  fun sliceList (rows : 'r vector, lo : int, hi : int) : 'r list =
    let
      fun go (j, acc) =
        if j < lo then acc
        else go (j - 1, Vector.sub (rows, j) :: acc)
    in
      go (hi, [])
    end

  fun sliceRealVec (rows : 'r vector, get : 'r -> real, lo : int, hi : int) : real vector =
    Vector.tabulate (hi - lo + 1, fn k => get (Vector.sub (rows, lo + k)))

  fun rollingCountAgg {window : int, minPeriods : int, agg : ('r, 'a) V1Rel.Agg.agg}
                      (rows : 'r vector) : 'a option vector =
    let
      val n = Vector.length rows
      val w = Int.max (1, window)
      val mp = Int.max (1, minPeriods)
    in
      Vector.tabulate (n, fn i =>
        let
          val lo = Int.max (0, i - w + 1)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else SOME (V1Rel.Agg.run agg (sliceList (rows, lo, i)))
        end)
    end

  fun rollingCountSum {window : int, minPeriods : int, get : 'r -> real}
                      (rows : 'r vector) : real option vector =
    let
      val n = Vector.length rows
      val w = Int.max (1, window)
      val mp = Int.max (1, minPeriods)
    in
      Vector.tabulate (n, fn i =>
        let
          val lo = Int.max (0, i - w + 1)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else
            let
              fun sumLoop (j, acc) =
                if j > i then acc else sumLoop (j + 1, acc + get (Vector.sub (rows, j)))
            in
              SOME (sumLoop (lo, 0.0))
            end
        end)
    end

  fun rollingCountMean {window : int, minPeriods : int, get : 'r -> real}
                       (rows : 'r vector) : real option vector =
    let
      val n = Vector.length rows
      val w = Int.max (1, window)
      val mp = Int.max (1, minPeriods)
    in
      Vector.tabulate (n, fn i =>
        let
          val lo = Int.max (0, i - w + 1)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else SOME (#mean (Stats.summarize (sliceRealVec (rows, get, lo, i))))
        end)
    end

  fun rollingCountMin {window : int, minPeriods : int, get : 'r -> real}
                      (rows : 'r vector) : real option vector =
    let
      val n = Vector.length rows
      val w = Int.max (1, window)
      val mp = Int.max (1, minPeriods)
      val cmp = #compare OrdHash.realTotal
    in
      Vector.tabulate (n, fn i =>
        let
          val lo = Int.max (0, i - w + 1)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else
            let
              val x0 = get (Vector.sub (rows, lo))
              fun go (j, best) =
                if j > i then best
                else
                  let val x = get (Vector.sub (rows, j))
                  in go (j + 1, if cmp (x, best) = LESS then x else best) end
            in
              SOME (go (lo + 1, x0))
            end
        end)
    end

  fun rollingCountMax {window : int, minPeriods : int, get : 'r -> real}
                      (rows : 'r vector) : real option vector =
    let
      val n = Vector.length rows
      val w = Int.max (1, window)
      val mp = Int.max (1, minPeriods)
      val cmp = #compare OrdHash.realTotal
    in
      Vector.tabulate (n, fn i =>
        let
          val lo = Int.max (0, i - w + 1)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else
            let
              val x0 = get (Vector.sub (rows, lo))
              fun go (j, best) =
                if j > i then best
                else
                  let val x = get (Vector.sub (rows, j))
                  in go (j + 1, if cmp (x, best) = GREATER then x else best) end
            in
              SOME (go (lo + 1, x0))
            end
        end)
    end

  fun rollingCountStd {window : int, minPeriods : int, get : 'r -> real}
                      (rows : 'r vector) : real option vector =
    let
      val n = Vector.length rows
      val w = Int.max (1, window)
      val mp = Int.max (2, minPeriods)
    in
      Vector.tabulate (n, fn i =>
        let
          val lo = Int.max (0, i - w + 1)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else SOME (#sd (Stats.summarize (sliceRealVec (rows, get, lo, i))))
        end)
    end

  fun rangeBounds {time : 'r -> 't, inWindow : 't * 't -> bool} (rows : 'r vector) : int vector =
    let
      val n = Vector.length rows
      val arr = Array.array (n, 0)
      fun advanceLeft (l, ti) =
        if l >= n then l
        else if inWindow (time (Vector.sub (rows, l)), ti) then l
        else advanceLeft (l + 1, ti)
      fun go (i, l) =
        if i >= n then ()
        else
          let
            val l' = advanceLeft (l, time (Vector.sub (rows, i)))
          in
            Array.update (arr, i, l');
            go (i + 1, l')
          end
      val () = go (0, 0)
    in
      Array.vector arr
    end

  fun rollingRangeAgg {time : 'r -> 't, inWindow : 't * 't -> bool, minPeriods : int, agg : ('r, 'a) V1Rel.Agg.agg}
                      (rows : 'r vector) : 'a option vector =
    let
      val lefts = rangeBounds {time = time, inWindow = inWindow} rows
      val mp = Int.max (1, minPeriods)
    in
      Vector.tabulate (Vector.length rows, fn i =>
        let
          val lo = Vector.sub (lefts, i)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else SOME (V1Rel.Agg.run agg (sliceList (rows, lo, i)))
        end)
    end

  fun rollingRangeSum {time : 'r -> 't, inWindow : 't * 't -> bool, minPeriods : int, get : 'r -> real}
                      (rows : 'r vector) : real option vector =
    let
      val lefts = rangeBounds {time = time, inWindow = inWindow} rows
      val mp = Int.max (1, minPeriods)
    in
      Vector.tabulate (Vector.length rows, fn i =>
        let
          val lo = Vector.sub (lefts, i)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else
            let
              fun sumLoop (j, acc) =
                if j > i then acc else sumLoop (j + 1, acc + get (Vector.sub (rows, j)))
            in
              SOME (sumLoop (lo, 0.0))
            end
        end)
    end

  fun rollingRangeMean {time : 'r -> 't, inWindow : 't * 't -> bool, minPeriods : int, get : 'r -> real}
                       (rows : 'r vector) : real option vector =
    let
      val lefts = rangeBounds {time = time, inWindow = inWindow} rows
      val mp = Int.max (1, minPeriods)
    in
      Vector.tabulate (Vector.length rows, fn i =>
        let
          val lo = Vector.sub (lefts, i)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else SOME (#mean (Stats.summarize (sliceRealVec (rows, get, lo, i))))
        end)
    end

  fun rollingRangeMin {time : 'r -> 't, inWindow : 't * 't -> bool, minPeriods : int, get : 'r -> real}
                      (rows : 'r vector) : real option vector =
    let
      val lefts = rangeBounds {time = time, inWindow = inWindow} rows
      val mp = Int.max (1, minPeriods)
      val cmp = #compare OrdHash.realTotal
    in
      Vector.tabulate (Vector.length rows, fn i =>
        let
          val lo = Vector.sub (lefts, i)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else
            let
              val x0 = get (Vector.sub (rows, lo))
              fun go (j, best) =
                if j > i then best
                else
                  let val x = get (Vector.sub (rows, j))
                  in go (j + 1, if cmp (x, best) = LESS then x else best) end
            in
              SOME (go (lo + 1, x0))
            end
        end)
    end

  fun rollingRangeMax {time : 'r -> 't, inWindow : 't * 't -> bool, minPeriods : int, get : 'r -> real}
                      (rows : 'r vector) : real option vector =
    let
      val lefts = rangeBounds {time = time, inWindow = inWindow} rows
      val mp = Int.max (1, minPeriods)
      val cmp = #compare OrdHash.realTotal
    in
      Vector.tabulate (Vector.length rows, fn i =>
        let
          val lo = Vector.sub (lefts, i)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else
            let
              val x0 = get (Vector.sub (rows, lo))
              fun go (j, best) =
                if j > i then best
                else
                  let val x = get (Vector.sub (rows, j))
                  in go (j + 1, if cmp (x, best) = GREATER then x else best) end
            in
              SOME (go (lo + 1, x0))
            end
        end)
    end

  fun rollingRangeStd {time : 'r -> 't, inWindow : 't * 't -> bool, minPeriods : int, get : 'r -> real}
                      (rows : 'r vector) : real option vector =
    let
      val lefts = rangeBounds {time = time, inWindow = inWindow} rows
      val mp = Int.max (2, minPeriods)
    in
      Vector.tabulate (Vector.length rows, fn i =>
        let
          val lo = Vector.sub (lefts, i)
          val cnt = i - lo + 1
        in
          if cnt < mp then NONE
          else SOME (#sd (Stats.summarize (sliceRealVec (rows, get, lo, i))))
        end)
    end

  (* ---- Window Evaluators ---- *)

  fun evalWindow (opFn : ('r, 'a) win_op) (Ordered {rows, ...} : 'r ordered) : 'a vector =
    opFn rows

  fun window {winOp = opFn : ('r, 'a) win_op,
              columns : 'r2 V1Rel.col_desc list,
              combine : 'r * 'a -> 'r2}
             (Ordered {name, rows, fds, ...} : 'r ordered) : 'r2 ordered =
    let
      val vals = opFn rows
      val rows' =
        Vector.tabulate (Vector.length rows, fn i => combine (Vector.sub (rows, i), Vector.sub (vals, i)))
    in
      Ordered {name = name, rows = rows', columns = columns, fds = fds}
    end

  fun windowOver {partition = (getKey : 'r -> 'k, oh : 'k OrdHash.t),
                  winOp = opFn : ('r, 'a) win_op,
                  columns : 'r2 V1Rel.col_desc list,
                  combine : 'r * 'a -> 'r2}
                 (Ordered {name, rows, fds, ...} : 'r ordered) : 'r2 ordered =
    let
      val n = Vector.length rows
    in
      if n = 0 then Ordered {name = name, rows = Vector.fromList [], columns = columns, fds = fds}
      else
        let
          val parts = partitionVector (getKey, oh) rows
          val outArr : 'r2 option array = Array.array (n, NONE)
          fun runPart (_, idxs, rs) =
            let
              val rVec = Vector.fromList rs
              val resVec = opFn rVec
              fun scatter (j, []) = ()
                | scatter (j, origIdx :: rest) =
                    (Array.update (outArr, origIdx,
                       SOME (combine (Vector.sub (rVec, j), Vector.sub (resVec, j))));
                     scatter (j + 1, rest))
            in
              scatter (0, idxs)
            end
          val () = List.app runPart parts
          val rows' =
            Vector.tabulate (n, fn i =>
              case Array.sub (outArr, i) of
                SOME r => r
              | NONE => raise Fail "V1Window.windowOver: internal scatter miss")
        in
          Ordered {name = name, rows = rows', columns = columns, fds = fds}
        end
    end

  fun windowPartitions {winOp = opFn : ('r, 'a) win_op,
                        columns : 'r2 V1Rel.col_desc list,
                        combine : 'r * 'a -> 'r2}
                       (parts : ('k * 'r ordered) list) : 'r2 ordered =
    let
      val allRows =
        List.concat (List.map (fn (_, oRel) =>
          let
            val rows = toVector oRel
            val vals = opFn rows
          in
            List.tabulate (Vector.length rows, fn i => combine (Vector.sub (rows, i), Vector.sub (vals, i)))
          end) parts)
    in
      Ordered {
        name = NONE,
        rows = Vector.fromList allRows,
        columns = columns,
        fds = []
      }
    end

  (* ---- As-Of Join (Backward / Forward / Nearest with Tolerance) ---- *)

  fun asofJoin {direction : asof_direction,
                byLeft : 'r1 -> 'k,
                byRight : 'r2 -> 'k,
                byOrdHash : 'k OrdHash.t,
                timeLeft : 'r1 -> 't,
                timeRight : 'r2 -> 't,
                cmpTime : 't * 't -> order,
                distance : 't * 't -> real,
                tolerance : real option,
                columns : 'r3 V1Rel.col_desc list,
                combine : 'r1 * 'r2 option -> 'r3}
               (Ordered {name, rows = leftRows, ...} : 'r1 ordered,
                Ordered {rows = rightRows, ...} : 'r2 ordered) : 'r3 ordered =
    let
      val cmpKey = #compare byOrdHash
      val hashKey = #hash byOrdHash
      val eqKey = fn (a, b) => cmpKey (a, b) = EQUAL
      val rightGroupsRaw = partitionVector (byRight, byOrdHash) rightRows
      val rightByGroup =
        List.foldl (fn ((k, _, rs), m) =>
          let
            val sortedVec = VectorSort.sort (fn (a, b) => cmpTime (timeRight a, timeRight b)) (Vector.fromList rs)
          in
            V1Index.hashInsertWith (eqKey, hashKey) (fn (_, x) => x) (m, k, sortedVec)
          end) V1Index.emptyHashMap rightGroupsRaw

      fun withinTol (tl : 't, r2 : 'r2) : bool =
        case tolerance of
          NONE => true
        | SOME maxDist => distance (tl, timeRight r2) <= maxDist

      fun matchCandidate (tl : 't, vec : 'r2 vector) : 'r2 option =
        let
          val len = Vector.length vec
          fun cmpRowTime (r : 'r2, t : 't) : order = cmpTime (timeRight r, t)
        in
          if len = 0 then NONE
          else
            case direction of
              Backward =>
                let
                  val idx = BinarySearch.upperBound cmpRowTime (vec, tl) - 1
                in
                  if idx < 0 then NONE
                  else
                    let val cand = Vector.sub (vec, idx)
                    in if withinTol (tl, cand) then SOME cand else NONE end
                end
            | Forward =>
                let
                  val idx = BinarySearch.lowerBound cmpRowTime (vec, tl)
                in
                  if idx >= len then NONE
                  else
                    let val cand = Vector.sub (vec, idx)
                    in if withinTol (tl, cand) then SOME cand else NONE end
                end
            | Nearest =>
                let
                  val idxBef = BinarySearch.upperBound cmpRowTime (vec, tl) - 1
                  val idxAft = BinarySearch.lowerBound cmpRowTime (vec, tl)
                  val candOpt =
                    case (idxBef >= 0, idxAft < len) of
                      (false, false) => NONE
                    | (true, false) => SOME (Vector.sub (vec, idxBef))
                    | (false, true) => SOME (Vector.sub (vec, idxAft))
                    | (true, true) =>
                        let
                          val cBef = Vector.sub (vec, idxBef)
                          val cAft = Vector.sub (vec, idxAft)
                          val dBef = distance (tl, timeRight cBef)
                          val dAft = distance (tl, timeRight cAft)
                        in
                          if dBef <= dAft then SOME cBef else SOME cAft
                        end
                in
                  case candOpt of
                    NONE => NONE
                  | SOME cand => if withinTol (tl, cand) then SOME cand else NONE
                end
        end

      val outRows =
        Vector.map (fn r1 =>
          let
            val k = byLeft r1
            val _ = hashKey k
            val _ = cmpKey (k, k)
            val tl = timeLeft r1
            val matched =
              case V1Index.hashFind (eqKey, hashKey) (rightByGroup, k) of
                NONE => NONE
              | SOME rVec => matchCandidate (tl, rVec)
          in
            combine (r1, matched)
          end) leftRows
    in
      Ordered {
        name = name,
        rows = outRows,
        columns = columns,
        fds = []
      }
    end

  (* ---- Formatting, Canonical Parity, and REPL Printer ---- *)

  fun formatFd ((lhs, rhs) : string list * string list) : string =
    "{" ^ String.concatWith ", " lhs ^ "} -> {" ^ String.concatWith ", " rhs ^ "}"

  fun toTableFmtInput (Ordered {name, rows, columns, fds} : 'r ordered) : TableFmt.input =
    let
      val colMetas =
        List.map (fn c => {name = #name c, ty = #ty c, align = TableFmt.alignForType (#ty c)}) columns
      val cellRows =
        Vector.foldr (fn (r, acc) => List.map (fn c => #toText c r) columns :: acc) [] rows
    in
      {
        title = name,
        columns = colMetas,
        fds = List.map formatFd fds,
        keySummary = NONE,
        nrows = SOME (Vector.length rows),
        rows = cellRows
      }
    end

  fun toDoc (cfg : TableFmt.config) (oRel : 'r ordered) : TableFmt.role Pretty.doc =
    TableFmt.formatDoc cfg (toTableFmtInput oRel)

  fun format (cfg : TableFmt.config) (oRel : 'r ordered) : string =
    TableFmt.formatString cfg (toTableFmtInput oRel)

  fun toCanonical {workload : string} (Ordered {rows, columns, ...} : 'r ordered) : ParityHarness.table =
    case columns of
      [] => raise V1Rel.MissingColumn "V1Window.toCanonical: ordered relation has no column descriptors"
    | cols =>
        {
          variant = "V1",
          workload = workload,
          ordered = true,
          columns = List.map (fn c => (#name c, #ty c)) cols,
          rows = Vector.foldr (fn (r, acc) => List.map (fn c => #toCell c r) cols :: acc) [] rows
        }

  fun prettyOrdered (_ : int) () (oRel : 'a ordered) : Compiler.pretty =
    RelReplPrinter.formatTable TableFmt.defaultConfig (toTableFmtInput oRel)

  fun installPrinters () : unit =
    Compiler.addPrettyPrinter prettyOrdered
end
