(* Internal cross-validation and train/test index splitters shared across
   `MlPipe`, `MlPreproc`, `MlGbdt`, `MlSvm`, and `MlSelect`. *)
structure MlSplit =
struct
  type split_indices = {
    train : Tensor.i64,
    test : Tensor.i64
  }

  fun checkSplitAlloc (nFolds : int, nSamples : int) : unit =
    let
      val lim = MlError.defaultLimits
      val bytes = IntInf.* (IntInf.* (IntInf.fromInt nFolds, IntInf.fromInt nSamples), IntInf.fromInt 8)
    in
      if nFolds > #maxIter lim then
        MlError.fail (MlError.LimitExceeded, "split count exceeds maxIter")
      else if IntInf.> (bytes, #maxBytes lim) then
        MlError.fail (MlError.LimitExceeded, "split index buffers exceed maxBytes")
      else
        ()
    end

  fun mkI64 (xs : int list) : Tensor.i64 =
    Tensor.fromList TensorDtype.i64 ([List.length xs], List.map Int64.fromInt xs)

  fun mkI64Vec (xs : int vector) : Tensor.i64 =
    Tensor.fromVector TensorDtype.i64
      ([Vector.length xs], Vector.map Int64.fromInt xs)

  fun shuffleIntArray (arr : int array, g0 : Random.gen) : Random.gen =
    let
      val n = Array.length arr
      fun lp (i, g) =
        if i <= 0 then g
        else
          let
            val (w, g') = Random.below (Word64.fromInt (i + 1)) g
            val j = Word64.toInt w
            val tmp = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            lp (i - 1, g')
          end
    in
      lp (n - 1, g0)
    end

  fun bsearchI64 (v : Int64.int vector, x : Int64.int) : int =
    let
      fun go (lo, hi) =
        let
          val mid = lo + (hi - lo) div 2
        in
          case Int64.compare (x, Vector.sub (v, mid)) of
            EQUAL => mid
          | LESS => go (lo, mid - 1)
          | GREATER => go (mid + 1, hi)
        end
    in
      go (0, Vector.length v - 1)
    end

  fun kFold {nSamples : int, nSplits : int, shuffle : bool, seed : Word64.word}
      : split_indices vector =
    let
      val () =
        if nSplits < 2 then
          MlError.fail (MlError.InvalidConfig, "nSplits must be >= 2")
        else if nSamples < nSplits then
          MlError.fail (MlError.InvalidConfig,
            "nSamples (" ^ Int.toString nSamples ^ ") must be >= nSplits (" ^
            Int.toString nSplits ^ ")")
        else if nSamples > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nSamples exceeds maxSamples")
        else
          checkSplitAlloc (nSplits, nSamples)
      val idxArr = Array.tabulate (nSamples, fn i => i)
      val _ = if shuffle then shuffleIntArray (idxArr, Random.fromSeed seed) else Random.fromSeed seed
      val baseSz = nSamples div nSplits
      val rem = nSamples mod nSplits
      fun foldBounds (f : int) : int * int =
        let
          val start = f * baseSz + Int.min (f, rem)
          val sz = baseSz + (if f < rem then 1 else 0)
        in
          (start, start + sz)
        end
    in
      Vector.tabulate (nSplits, fn f =>
        let
          val (lo, hi) = foldBounds f
          val testLen = hi - lo
          val trainLen = nSamples - testLen
          val testVec = Vector.tabulate (testLen, fn j => Array.sub (idxArr, lo + j))
          val trainVec = Vector.tabulate (trainLen, fn j =>
            if j < lo then Array.sub (idxArr, j)
            else Array.sub (idxArr, j + testLen))
        in
          {train = mkI64Vec trainVec, test = mkI64Vec testVec}
        end)
    end

  fun stratifiedKFold {y : Tensor.i64, nSplits : int, shuffle : bool, seed : Word64.word}
      : split_indices vector =
    let
      val nSamples =
        case Tensor.shape y of
          [n] =>
            if n <= 0 then MlError.fail (MlError.EmptyData, "y is empty")
            else n
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "y must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        if nSplits < 2 then
          MlError.fail (MlError.InvalidConfig, "nSplits must be >= 2")
        else if nSamples < nSplits then
          MlError.fail (MlError.InvalidConfig, "nSamples must be >= nSplits")
        else
          checkSplitAlloc (nSplits, nSamples)
      val {classes, ...} = MlMatrix.validateLabels (nSamples, y)
      val cv = Tensor.toVector classes
      val k = Vector.length cv
      val yv = Tensor.toVector y
      val buckets = Array.array (k, [] : int list)
      val () =
        let
          fun lp i =
            if i >= nSamples then ()
            else
              let
                val c = bsearchI64 (cv, Vector.sub (yv, i))
              in
                Array.update (buckets, c, i :: Array.sub (buckets, c));
                lp (i + 1)
              end
        in
          lp 0
        end
      val foldTests = Array.array (nSplits, [] : int list)
      val cursor = ref 0
      val g0 = Random.fromSeed seed
      val _ =
        let
          fun lpC (c, g) =
            if c >= k then g
            else
              let
                val idxs = List.rev (Array.sub (buckets, c))
                val arr = Array.fromList idxs
                val g' = if shuffle then shuffleIntArray (arr, g) else g
                val m = Array.length arr
                fun assign i =
                  if i >= m then ()
                  else
                    let
                      val f = !cursor
                    in
                      cursor := (f + 1) mod nSplits;
                      Array.update (foldTests, f, Array.sub (arr, i) :: Array.sub (foldTests, f));
                      assign (i + 1)
                    end
              in
                assign 0;
                lpC (c + 1, g')
              end
        in
          lpC (0, g0)
        end
      val foldOf = Array.array (nSamples, 0)
      val () =
        let
          fun lpF f =
            if f >= nSplits then ()
            else
              (List.app (fn idx => Array.update (foldOf, idx, f)) (Array.sub (foldTests, f));
               lpF (f + 1))
        in
          lpF 0
        end
    in
      Vector.tabulate (nSplits, fn f =>
        let
          fun collect (i, trRev, teRev) =
            if i >= nSamples then (List.rev trRev, List.rev teRev)
            else if Array.sub (foldOf, i) = f then collect (i + 1, trRev, i :: teRev)
            else collect (i + 1, i :: trRev, teRev)
          val (tr, te) = collect (0, [], [])
        in
          {train = mkI64 tr, test = mkI64 te}
        end)
    end

  fun groupKFold {groups : Tensor.i64, nSplits : int} : split_indices vector =
    let
      val nSamples =
        case Tensor.shape groups of
          [n] =>
            if n <= 0 then MlError.fail (MlError.EmptyData, "groups is empty")
            else n
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "groups must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        if nSplits < 2 then MlError.fail (MlError.InvalidConfig, "nSplits must be >= 2")
        else ()
      val {classes = uniqGroups, ...} = MlMatrix.validateLabels (nSamples, groups)
      val nGroups = Tensor.size uniqGroups
      val () =
        if nGroups < nSplits then
          MlError.fail (MlError.InvalidConfig,
            "number of groups (" ^ Int.toString nGroups ^ ") must be >= nSplits (" ^
            Int.toString nSplits ^ ")")
        else
          checkSplitAlloc (nSplits, nSamples)
      val ugv = Tensor.toVector uniqGroups
      val gv = Tensor.toVector groups
      val groupMembers = Array.array (nGroups, [] : int list)
      val () =
        let
          fun lp i =
            if i >= nSamples then ()
            else
              let val gi = bsearchI64 (ugv, Vector.sub (gv, i))
              in
                Array.update (groupMembers, gi, i :: Array.sub (groupMembers, gi));
                lp (i + 1)
              end
        in
          lp 0
        end
      val gArr = Array.tabulate (nGroups, fn gi =>
        let val ms = List.rev (Array.sub (groupMembers, gi))
        in (List.length ms, gi, ms) end)
      val () = ArraySort.sort (fn ((s1, g1, _), (s2, g2, _)) =>
        case Int.compare (s2, s1) of EQUAL => Int.compare (g1, g2) | ord => ord) gArr
      val foldCounts = Array.array (nSplits, 0)
      val foldOf = Array.array (nSamples, 0)
      val () =
        let
          fun minFold (f, bestF, bestC) =
            if f >= nSplits then bestF
            else
              let val c = Array.sub (foldCounts, f)
              in if c < bestC then minFold (f + 1, f, c) else minFold (f + 1, bestF, bestC) end
          fun lp idx =
            if idx >= nGroups then ()
            else
              let
                val (sz, _, ms) = Array.sub (gArr, idx)
                val f = minFold (1, 0, Array.sub (foldCounts, 0))
              in
                Array.update (foldCounts, f, Array.sub (foldCounts, f) + sz);
                List.app (fn sampleIdx => Array.update (foldOf, sampleIdx, f)) ms;
                lp (idx + 1)
              end
        in
          lp 0
        end
    in
      Vector.tabulate (nSplits, fn f =>
        let
          fun collect (i, trRev, teRev) =
            if i >= nSamples then (List.rev trRev, List.rev teRev)
            else if Array.sub (foldOf, i) = f then collect (i + 1, trRev, i :: teRev)
            else collect (i + 1, i :: trRev, teRev)
          val (tr, te) = collect (0, [], [])
        in
          {train = mkI64 tr, test = mkI64 te}
        end)
    end

  fun stratifiedGroupKFold {y : Tensor.i64, groups : Tensor.i64, nSplits : int,
                            shuffle : bool, seed : Word64.word} : split_indices vector =
    let
      val nSamples =
        case Tensor.shape y of
          [n] =>
            if n <= 0 then MlError.fail (MlError.EmptyData, "y is empty")
            else n
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "y must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        case Tensor.shape groups of
          [m] =>
            if m <> nSamples then
              MlError.fail (MlError.ShapeMismatch, "y and groups lengths do not match")
            else ()
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "groups must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        if nSplits < 2 then MlError.fail (MlError.InvalidConfig, "nSplits must be >= 2")
        else ()
      val {classes, counts = classCounts} = MlMatrix.validateLabels (nSamples, y)
      val {classes = uniqGroups, ...} = MlMatrix.validateLabels (nSamples, groups)
      val nClasses = Tensor.size classes
      val nGroups = Tensor.size uniqGroups
      val () =
        if nGroups < nSplits then
          MlError.fail (MlError.InvalidConfig,
            "number of groups (" ^ Int.toString nGroups ^ ") must be >= nSplits")
        else
          checkSplitAlloc (nSplits, nSamples)
      val cv = Tensor.toVector classes
      val cc = Tensor.toVector classCounts
      val ugv = Tensor.toVector uniqGroups
      val yv = Tensor.toVector y
      val gv = Tensor.toVector groups
      val groupMembers = Array.array (nGroups, [] : int list)
      val groupClsCnts = Array.tabulate (nGroups, fn _ => Array.array (nClasses, 0))
      val () =
        let
          fun lp i =
            if i >= nSamples then ()
            else
              let
                val gi = bsearchI64 (ugv, Vector.sub (gv, i))
                val ci = bsearchI64 (cv, Vector.sub (yv, i))
                val gc = Array.sub (groupClsCnts, gi)
              in
                Array.update (groupMembers, gi, i :: Array.sub (groupMembers, gi));
                Array.update (gc, ci, Array.sub (gc, ci) + 1);
                lp (i + 1)
              end
        in
          lp 0
        end
      val groupSizes = Array.tabulate (nGroups, fn gi => List.length (Array.sub (groupMembers, gi)))
      val groupOrder = Array.tabulate (nGroups, fn gi => gi)
      val () =
        if shuffle then
          ignore (shuffleIntArray (groupOrder, Random.fromSeed seed))
        else
          ArraySort.sort (fn (g1, g2) =>
            let
              val s1 = Array.sub (groupSizes, g1)
              val s2 = Array.sub (groupSizes, g2)
            in
              case Int.compare (s2, s1) of EQUAL => Int.compare (g1, g2) | ord => ord
            end) groupOrder
      val foldClsCnts = Array.tabulate (nSplits, fn _ => Array.array (nClasses, 0))
      val foldSizes = Array.array (nSplits, 0)
      val targetClassPerFold = Array.tabulate (nClasses, fn ci =>
        Real.fromLargeInt (Int64.toLarge (Vector.sub (cc, ci))) / Real.fromInt nSplits)
      val foldOf = Array.array (nSamples, 0)
      fun scoreAddGroup (f : int, gc : int array) : real =
        let
          val fc = Array.sub (foldClsCnts, f)
          fun lp (ci, acc) =
            if ci >= nClasses then acc
            else
              let
                val g = Array.sub (gc, ci)
              in
                if g = 0 then lp (ci + 1, acc)
                else
                  let
                    val rg = Real.fromInt g
                    val tgt = Array.sub (targetClassPerFold, ci)
                    val cur = Real.fromInt (Array.sub (fc, ci)) - tgt
                  in
                    lp (ci + 1, acc + rg * (2.0 * cur + rg))
                  end
              end
        in
          lp (0, 0.0)
        end
      val () =
        let
          fun lp idx =
            if idx >= nGroups then ()
            else
              let
                val gi = Array.sub (groupOrder, idx)
                val ms = Array.sub (groupMembers, gi)
                val gc = Array.sub (groupClsCnts, gi)
                fun pickFold (f, bestF, bestScore, bestSz) =
                  if f >= nSplits then bestF
                  else
                    let
                      val sc = scoreAddGroup (f, gc)
                      val sz = Array.sub (foldSizes, f)
                    in
                      if sc < bestScore orelse (Real.== (sc, bestScore) andalso sz < bestSz) then
                        pickFold (f + 1, f, sc, sz)
                      else
                        pickFold (f + 1, bestF, bestScore, bestSz)
                    end
                val bestF = pickFold (1, 0, scoreAddGroup (0, gc), Array.sub (foldSizes, 0))
                val fc = Array.sub (foldClsCnts, bestF)
                fun addC ci =
                  if ci >= nClasses then ()
                  else (Array.update (fc, ci, Array.sub (fc, ci) + Array.sub (gc, ci)); addC (ci + 1))
              in
                addC 0;
                Array.update (foldSizes, bestF, Array.sub (foldSizes, bestF) + Array.sub (groupSizes, gi));
                List.app (fn sIdx => Array.update (foldOf, sIdx, bestF)) ms;
                lp (idx + 1)
              end
        in
          lp 0
        end
    in
      Vector.tabulate (nSplits, fn f =>
        let
          fun collect (i, trRev, teRev) =
            if i >= nSamples then (List.rev trRev, List.rev teRev)
            else if Array.sub (foldOf, i) = f then collect (i + 1, trRev, i :: teRev)
            else collect (i + 1, i :: trRev, teRev)
          val (tr, te) = collect (0, [], [])
        in
          {train = mkI64 tr, test = mkI64 te}
        end)
    end

  fun repeatedKFold {nSamples : int, nSplits : int, nRepeats : int, seed : Word64.word}
      : split_indices vector =
    let
      val () =
        if nRepeats < 1 then MlError.fail (MlError.InvalidConfig, "nRepeats must be >= 1")
        else if nSplits < 2 then MlError.fail (MlError.InvalidConfig, "nSplits must be >= 2")
        else if nSamples < nSplits then
          MlError.fail (MlError.InvalidConfig,
            "nSamples (" ^ Int.toString nSamples ^ ") must be >= nSplits (" ^
            Int.toString nSplits ^ ")")
        else if nSamples > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nSamples exceeds maxSamples")
        else
          let
            val lim = MlError.defaultLimits
            val totalFolds = IntInf.* (IntInf.fromInt nSplits, IntInf.fromInt nRepeats)
            val bytes = IntInf.* (IntInf.* (totalFolds, IntInf.fromInt nSamples), IntInf.fromInt 8)
          in
            if IntInf.> (totalFolds, IntInf.fromInt (#maxIter lim))
               orelse IntInf.> (bytes, #maxBytes lim) then
              MlError.fail (MlError.LimitExceeded, "repeatedKFold exceeds resource limits")
            else ()
          end
      val g0 = Random.fromSeed seed
      fun lp (r, g, accRev) =
        if r >= nRepeats then
          Vector.concat (List.rev accRev)
        else
          let
            val (w, g') = Random.word64 g
            val folds = kFold {nSamples = nSamples, nSplits = nSplits, shuffle = true, seed = w}
          in
            lp (r + 1, g', folds :: accRev)
          end
    in
      lp (0, g0, [])
    end

  fun repeatedStratifiedKFold {y : Tensor.i64, nSplits : int, nRepeats : int, seed : Word64.word}
      : split_indices vector =
    let
      val nSamples =
        case Tensor.shape y of
          [n] =>
            if n <= 0 then MlError.fail (MlError.EmptyData, "y is empty")
            else n
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "y must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        if nRepeats < 1 then MlError.fail (MlError.InvalidConfig, "nRepeats must be >= 1")
        else if nSplits < 2 then MlError.fail (MlError.InvalidConfig, "nSplits must be >= 2")
        else if nSamples < nSplits then MlError.fail (MlError.InvalidConfig, "nSamples must be >= nSplits")
        else
          let
            val lim = MlError.defaultLimits
            val totalFolds = IntInf.* (IntInf.fromInt nSplits, IntInf.fromInt nRepeats)
            val bytes = IntInf.* (IntInf.* (totalFolds, IntInf.fromInt nSamples), IntInf.fromInt 8)
          in
            if IntInf.> (totalFolds, IntInf.fromInt (#maxIter lim))
               orelse IntInf.> (bytes, #maxBytes lim) then
              MlError.fail (MlError.LimitExceeded, "repeatedStratifiedKFold exceeds resource limits")
            else ()
          end
      val g0 = Random.fromSeed seed
      fun lp (r, g, accRev) =
        if r >= nRepeats then
          Vector.concat (List.rev accRev)
        else
          let
            val (w, g') = Random.word64 g
            val folds = stratifiedKFold {y = y, nSplits = nSplits, shuffle = true, seed = w}
          in
            lp (r + 1, g', folds :: accRev)
          end
    in
      lp (0, g0, [])
    end

  fun leaveOneOut (nSamples : int) : split_indices vector =
    let
      val () =
        if nSamples < 2 then
          MlError.fail (MlError.InvalidConfig, "leaveOneOut requires nSamples >= 2")
        else if nSamples > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nSamples exceeds maxSamples")
        else
          checkSplitAlloc (nSamples, nSamples)
    in
      Vector.tabulate (nSamples, fn i =>
        let
          val te = mkI64 [i]
          val trVec = Vector.tabulate (nSamples - 1, fn j => if j < i then j else j + 1)
        in
          {train = mkI64Vec trVec, test = te}
        end)
    end

  fun leaveOneGroupOut (groups : Tensor.i64) : split_indices vector =
    let
      val nSamples =
        case Tensor.shape groups of
          [n] =>
            if n <= 0 then MlError.fail (MlError.EmptyData, "groups is empty")
            else n
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "groups must be 1-D, got rank " ^ Int.toString (List.length s))
      val {classes = uniqGroups, ...} = MlMatrix.validateLabels (nSamples, groups)
      val nGroups = Tensor.size uniqGroups
      val () =
        if nGroups < 2 then
          MlError.fail (MlError.InvalidConfig, "leaveOneGroupOut requires >= 2 distinct groups")
        else
          checkSplitAlloc (nGroups, nSamples)
      val ugv = Tensor.toVector uniqGroups
      val gv = Tensor.toVector groups
    in
      Vector.tabulate (nGroups, fn gi =>
        let
          val gVal = Vector.sub (ugv, gi)
          fun collect (i, trRev, teRev) =
            if i >= nSamples then (List.rev trRev, List.rev teRev)
            else if Vector.sub (gv, i) = gVal then collect (i + 1, trRev, i :: teRev)
            else collect (i + 1, i :: trRev, teRev)
          val (tr, te) = collect (0, [], [])
        in
          {train = mkI64 tr, test = mkI64 te}
        end)
    end

  fun shuffleSplit {nSamples : int, nSplits : int, testSize : real, seed : Word64.word}
      : split_indices vector =
    let
      val () =
        if nSamples < 2 then MlError.fail (MlError.InvalidConfig, "nSamples must be >= 2")
        else if nSplits < 1 then MlError.fail (MlError.InvalidConfig, "nSplits must be >= 1")
        else if not (Real.isFinite testSize) orelse testSize <= 0.0 orelse testSize >= 1.0 then
          MlError.fail (MlError.InvalidConfig, "testSize must be finite in (0, 1)")
        else if nSamples > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nSamples exceeds maxSamples")
        else
          checkSplitAlloc (nSplits, nSamples)
      val nTest = Int.max (1, Int.min (nSamples - 1, Real.round (testSize * Real.fromInt nSamples)))
      val nTrain = nSamples - nTest
      val g0 = Random.fromSeed seed
      fun build (s, g, accRev) =
        if s >= nSplits then Vector.fromList (List.rev accRev)
        else
          let
            val arr = Array.tabulate (nSamples, fn i => i)
            val g' = shuffleIntArray (arr, g)
            val te = Vector.tabulate (nTest, fn j => Array.sub (arr, j))
            val tr = Vector.tabulate (nTrain, fn j => Array.sub (arr, nTest + j))
          in
            build (s + 1, g', {train = mkI64Vec tr, test = mkI64Vec te} :: accRev)
          end
    in
      build (0, g0, [])
    end

  fun stratifiedShuffleSplitOnce (yv : Int64.int vector, testSize : real,
                                  shuffle : bool, g0 : Random.gen) : split_indices * Random.gen =
    let
      val nSamples = Vector.length yv
      val nTest = Int.max (1, Int.min (nSamples - 1, Real.round (testSize * Real.fromInt nSamples)))
      val classes = VectorSort.sortUnique Int64.compare yv
      val k = Vector.length classes
      val buckets = Array.array (k, [] : int list)
      val () =
        let
          fun lp i =
            if i >= nSamples then ()
            else
              let val c = bsearchI64 (classes, Vector.sub (yv, i))
              in
                Array.update (buckets, c, i :: Array.sub (buckets, c));
                lp (i + 1)
              end
        in
          lp 0
        end
      val kPerClass = Array.tabulate (k, fn c =>
        let
          val m = List.length (Array.sub (buckets, c))
          val ideal = testSize * Real.fromInt m
        in
          Int.min (m, Real.floor ideal)
        end)
      val sumK =
        let
          fun lp (c, acc) = if c >= k then acc else lp (c + 1, acc + Array.sub (kPerClass, c))
        in
          lp (0, 0)
        end
      (* Adjust counts via largest remainders so total test count = nTest *)
      val remArr = Array.tabulate (k, fn c =>
        let
          val m = List.length (Array.sub (buckets, c))
          val ideal = testSize * Real.fromInt m
          val taken = Array.sub (kPerClass, c)
        in
          (ideal - Real.fromInt taken, m, c)
        end)
      val () = ArraySort.sort (fn ((r1, _, c1), (r2, _, c2)) =>
        case Real.compare (r2, r1) of EQUAL => Int.compare (c1, c2) | ord => ord) remArr
      val () =
        let
          val diff = nTest - sumK
          fun addRem (i, need) =
            if need <= 0 orelse i >= k then ()
            else
              let
                val (_, m, c) = Array.sub (remArr, i)
                val cur = Array.sub (kPerClass, c)
              in
                if cur < m then
                  (Array.update (kPerClass, c, cur + 1);
                   addRem (i + 1, need - 1))
                else
                  addRem (i + 1, need)
              end
          fun subRem (i, excess) =
            if excess <= 0 orelse i < 0 then ()
            else
              let
                val (_, _, c) = Array.sub (remArr, i)
                val cur = Array.sub (kPerClass, c)
              in
                if cur > 0 then
                  (Array.update (kPerClass, c, cur - 1);
                   subRem (i - 1, excess - 1))
                else
                  subRem (i - 1, excess)
              end
        in
          if diff > 0 then addRem (0, diff)
          else if diff < 0 then subRem (k - 1, ~diff)
          else ()
        end
      val trRev = ref ([] : int list)
      val teRev = ref ([] : int list)
      val gOut =
        let
          fun lpC (c, g) =
            if c >= k then g
            else
              let
                val arr = Array.fromList (List.rev (Array.sub (buckets, c)))
                val g' = if shuffle then shuffleIntArray (arr, g) else g
                val m = Array.length arr
                val kt = Array.sub (kPerClass, c)
                fun takeTest i =
                  if i >= kt then ()
                  else (teRev := Array.sub (arr, i) :: !teRev; takeTest (i + 1))
                fun takeTrain i =
                  if i >= m then ()
                  else (trRev := Array.sub (arr, i) :: !trRev; takeTrain (i + 1))
              in
                takeTest 0;
                takeTrain kt;
                lpC (c + 1, g')
              end
        in
          lpC (0, g0)
        end
      val teArr = Array.fromList (List.rev (!teRev))
      val trArr = Array.fromList (List.rev (!trRev))
      val gFinal =
        if shuffle then
          let
            val g1 = shuffleIntArray (teArr, gOut)
          in
            shuffleIntArray (trArr, g1)
          end
        else
          gOut
    in
      ({train = mkI64Vec (Array.vector trArr), test = mkI64Vec (Array.vector teArr)}, gFinal)
    end

  fun stratifiedShuffleSplit {y : Tensor.i64, nSplits : int, testSize : real, seed : Word64.word}
      : split_indices vector =
    let
      val nSamples =
        case Tensor.shape y of
          [n] =>
            if n < 2 then MlError.fail (MlError.InvalidConfig, "nSamples must be >= 2")
            else n
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "y must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        if nSplits < 1 then MlError.fail (MlError.InvalidConfig, "nSplits must be >= 1")
        else if not (Real.isFinite testSize) orelse testSize <= 0.0 orelse testSize >= 1.0 then
          MlError.fail (MlError.InvalidConfig, "testSize must be finite in (0, 1)")
        else
          checkSplitAlloc (nSplits, nSamples)
      val _ = MlMatrix.validateLabels (nSamples, y)
      val yv = Tensor.toVector y
      val g0 = Random.fromSeed seed
      fun build (s, g, accRev) =
        if s >= nSplits then Vector.fromList (List.rev accRev)
        else
          let
            val (sp, g') = stratifiedShuffleSplitOnce (yv, testSize, true, g)
          in
            build (s + 1, g', sp :: accRev)
          end
    in
      build (0, g0, [])
    end

  fun timeSeriesSplit {nSamples : int, nSplits : int, maxTrainSize : int option,
                       gap : int, testSize : int option} : split_indices vector =
    let
      val () =
        if nSplits < 1 then MlError.fail (MlError.InvalidConfig, "nSplits must be >= 1")
        else if gap < 0 then MlError.fail (MlError.InvalidConfig, "gap must be >= 0")
        else if nSamples < nSplits + 1 then
          MlError.fail (MlError.InvalidConfig, "nSamples must be >= nSplits + 1")
        else if nSamples > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nSamples exceeds maxSamples")
        else
          checkSplitAlloc (nSplits, nSamples)
      val tSize =
        case testSize of
          SOME ts =>
            if ts < 1 then MlError.fail (MlError.InvalidConfig, "testSize must be >= 1")
            else ts
        | NONE => nSamples div (nSplits + 1)
      val () =
        if tSize < 1 then MlError.fail (MlError.InvalidConfig, "computed testSize < 1")
        else
          (case maxTrainSize of
             SOME m =>
               if m < 1 then MlError.fail (MlError.InvalidConfig, "maxTrainSize must be >= 1")
               else ()
           | NONE => ())
      val totalTestInf = IntInf.* (IntInf.fromInt nSplits, IntInf.fromInt tSize)
      val firstTrainEndInf = IntInf.- (IntInf.- (IntInf.fromInt nSamples, totalTestInf), IntInf.fromInt gap)
      val () =
        if IntInf.<= (firstTrainEndInf, IntInf.fromInt 0) then
          MlError.fail (MlError.InvalidConfig,
            "too many splits or gap for nSamples=" ^ Int.toString nSamples)
        else
          ()
    in
      Vector.tabulate (nSplits, fn i =>
        let
          val testStart = nSamples - (nSplits - i) * tSize
          val trainEnd = testStart - gap
          val trainStart =
            case maxTrainSize of
              SOME m => Int.max (0, trainEnd - m)
            | NONE => 0
          val tr = Vector.tabulate (trainEnd - trainStart, fn j => trainStart + j)
          val te = Vector.tabulate (tSize, fn j => testStart + j)
        in
          {train = mkI64Vec tr, test = mkI64Vec te}
        end)
    end

  fun trainTestIndices {nSamples : int, testSize : real, stratify : Tensor.i64 option,
                        shuffle : bool, seed : Word64.word} : split_indices =
    let
      val () =
        if nSamples < 2 then MlError.fail (MlError.InvalidConfig, "nSamples must be >= 2")
        else if not (Real.isFinite testSize) orelse testSize <= 0.0 orelse testSize >= 1.0 then
          MlError.fail (MlError.InvalidConfig, "testSize must be finite in (0, 1)")
        else if nSamples > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nSamples exceeds maxSamples")
        else
          ()
    in
      case stratify of
        NONE =>
          let
            val nTest = Int.max (1, Int.min (nSamples - 1, Real.round (testSize * Real.fromInt nSamples)))
            val nTrain = nSamples - nTest
          in
            if shuffle then
              let
                val arr = Array.tabulate (nSamples, fn i => i)
                val _ = shuffleIntArray (arr, Random.fromSeed seed)
                val tr = Vector.tabulate (nTrain, fn j => Array.sub (arr, j))
                val te = Vector.tabulate (nTest, fn j => Array.sub (arr, nTrain + j))
              in
                {train = mkI64Vec tr, test = mkI64Vec te}
              end
            else
              let
                val tr = Vector.tabulate (nTrain, fn j => j)
                val te = Vector.tabulate (nTest, fn j => nTrain + j)
              in
                {train = mkI64Vec tr, test = mkI64Vec te}
              end
          end
      | SOME y =>
          let
            val _ = MlMatrix.validateLabels (nSamples, y)
            val yv = Tensor.toVector y
            val (sp, _) = stratifiedShuffleSplitOnce (yv, testSize, shuffle, Random.fromSeed seed)
          in
            sp
          end
    end
end
