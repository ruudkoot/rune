(* Incremental mutable sparse matrix builders (`CooBuilder`, `Dok`, `Lil`)
   producing immutable `SparseMat.t` matrices.

   Implements: SPARSE_BUILD *)
structure SparseBuild :> SPARSE_BUILD =
struct
  structure D = TensorDtype
  structure E = SparseError
  structure M = SparseMat
  structure S = SparseStorage

  datatype duplicate_policy =
      Sum
    | KeepLast
    | Reject

  structure CooBuilder =
  struct
    type 'a t = {
      dtype : 'a D.dtype,
      nrows : int,
      ncols : int,
      limits : E.limits,
      len : int ref,
      rows : int array ref,
      cols : int array ref,
      vals : 'a array ref
    }

    fun createWithLimits (lim : E.limits) (dt : 'a D.dtype) (nrows : int, ncols : int) : 'a t =
      let
        val () = S.validateShape lim (nrows, ncols)
      in
        {
          dtype = dt,
          nrows = nrows,
          ncols = ncols,
          limits = lim,
          len = ref 0,
          rows = ref (Array.array (0, 0)),
          cols = ref (Array.array (0, 0)),
          vals = ref (Array.array (0, D.zeroOf dt))
        }
      end

    fun create dt shp = createWithLimits E.defaultLimits dt shp

    fun reserve (b : 'a t, cap : int) : unit =
      if cap < 0 then
        E.fail E.InvalidOption ("reserve capacity must be non-negative, got " ^ Int.toString cap)
      else if cap > #maxNnz (#limits b) then
        E.fail E.LimitExceeded
          ("reserve capacity " ^ Int.toString cap ^ " exceeds maxNnz " ^ Int.toString (#maxNnz (#limits b)))
      else
        let
          val curCap = Array.length (!(#rows b))
        in
          if cap <= curCap then ()
          else
            let
              val n = !(#len b)
              val rOld = !(#rows b)
              val cOld = !(#cols b)
              val vOld = !(#vals b)
              val rNew = Array.array (cap, 0)
              val cNew = Array.array (cap, 0)
              val vNew = Array.array (cap, D.zeroOf (#dtype b))
              fun cp i =
                if i >= n then ()
                else
                  (Array.update (rNew, i, Array.sub (rOld, i));
                   Array.update (cNew, i, Array.sub (cOld, i));
                   Array.update (vNew, i, Array.sub (vOld, i));
                   cp (i + 1))
              val () = cp 0
            in
              #rows b := rNew;
              #cols b := cNew;
              #vals b := vNew
            end
        end

    fun push (b : 'a t, r : int, c : int, v : 'a) : unit =
      let
        val () =
          if r < 0 orelse r >= #nrows b orelse c < 0 orelse c >= #ncols b then
            E.fail E.IndexOutOfBounds
              ("CooBuilder.push index (" ^ Int.toString r ^ ", " ^ Int.toString c ^ ") out of bounds")
          else ()
        val n = !(#len b)
        val maxN = #maxNnz (#limits b)
        val () =
          if n >= maxN then
            E.fail E.LimitExceeded ("CooBuilder.push exceeds maxNnz " ^ Int.toString maxN)
          else ()
        val curCap = Array.length (!(#rows b))
        val () =
          if n >= curCap then
            let
              val nextCap = Int.min (maxN, if curCap = 0 then 16 else curCap * 2)
            in
              reserve (b, Int.max (nextCap, n + 1))
            end
          else ()
      in
        Array.update (!(#rows b), n, r);
        Array.update (!(#cols b), n, c);
        Array.update (!(#vals b), n, v);
        #len b := n + 1
      end

    fun pushMany (b : 'a t, xs : (int * int * 'a) list) : unit =
      let
        val needed = !(#len b) + List.length xs
        val () = if needed > Array.length (!(#rows b)) then reserve (b, needed) else ()
      in
        List.app (fn (r, c, v) => push (b, r, c, v)) xs
      end

    fun nnz (b : 'a t) : int = !(#len b)

    fun toCoo (b : 'a t) : 'a M.t =
      let
        val n = !(#len b)
        val rOld = !(#rows b)
        val cOld = !(#cols b)
        val vOld = !(#vals b)
        val rVec = Vector.tabulate (n, fn i => Array.sub (rOld, i))
        val cVec = Vector.tabulate (n, fn i => Array.sub (cOld, i))
        val vVec = Vector.tabulate (n, fn i => Array.sub (vOld, i))
      in
        M.fromCooWithLimits (#limits b) (#dtype b)
          {rows = #nrows b, cols = #ncols b, rowIdx = rVec, colIdx = cVec, values = vVec}
      end

    fun toCsr (policy : duplicate_policy) (b : 'a t) : 'a M.t =
      let
        val n = !(#len b)
        val dt = #dtype b
        val nrows = #nrows b
        val ncols = #ncols b
        val rOld = !(#rows b)
        val cOld = !(#cols b)
        val vOld = !(#vals b)
      in
        case policy of
          Sum => M.toCsr (toCoo b)
        | _ =>
            let
              (* Group by row, sort (col, seq) ascending, then resolve duplicates *)
              val counts = Array.array (nrows, 0)
              fun cnt i =
                if i >= n then ()
                else
                  let val r = Array.sub (rOld, i)
                  in Array.update (counts, r, Array.sub (counts, r) + 1); cnt (i + 1) end
              val () = cnt 0
              val rp = Array.array (nrows + 1, 0)
              val cursor = Array.array (nrows, 0)
              fun pref (r, acc) =
                if r >= nrows then Array.update (rp, nrows, acc)
                else (Array.update (rp, r, acc);
                      Array.update (cursor, r, acc);
                      pref (r + 1, acc + Array.sub (counts, r)))
              val () = pref (0, 0)
              val pairs = Array.array (n, (0, 0))
              fun scat i =
                if i >= n then ()
                else
                  let
                    val r = Array.sub (rOld, i)
                    val pos = Array.sub (cursor, r)
                  in
                    Array.update (cursor, r, pos + 1);
                    Array.update (pairs, pos, (Array.sub (cOld, i), i));
                    scat (i + 1)
                  end
              val () = scat 0
              fun sortPairSlice (lo, hi) =
                let
                  fun cmp ((c1, i1), (c2, i2)) = c1 < c2 orelse (c1 = c2 andalso i1 <= i2)
                  fun ins i =
                    if i >= hi then ()
                    else
                      let
                        val key = Array.sub (pairs, i)
                        fun sh j =
                          if j <= lo then Array.update (pairs, lo, key)
                          else
                            let val p = Array.sub (pairs, j - 1)
                            in if cmp (p, key) then Array.update (pairs, j, key)
                               else (Array.update (pairs, j, p); sh (j - 1))
                            end
                      in sh i; ins (i + 1) end
                  fun ms (l, r) =
                    if r - l <= 24 then ins l
                    else
                      let
                        val m = l + (r - l) div 2
                        val () = ms (l, m)
                        val () = ms (m, r)
                        val lv = Vector.tabulate (m - l, fn k => Array.sub (pairs, l + k))
                        val rv = Vector.tabulate (r - m, fn k => Array.sub (pairs, m + k))
                        val nl = Vector.length lv
                        val nr = Vector.length rv
                        fun mrg (il, ir, d) =
                          if il >= nl andalso ir >= nr then ()
                          else if il >= nl then (Array.update (pairs, d, Vector.sub (rv, ir)); mrg (il, ir + 1, d + 1))
                          else if ir >= nr then (Array.update (pairs, d, Vector.sub (lv, il)); mrg (il + 1, ir, d + 1))
                          else
                            let
                              val a = Vector.sub (lv, il)
                              val b' = Vector.sub (rv, ir)
                            in
                              if cmp (a, b') then (Array.update (pairs, d, a); mrg (il + 1, ir, d + 1))
                              else (Array.update (pairs, d, b'); mrg (il, ir + 1, d + 1))
                            end
                      in mrg (0, 0, l) end
                in
                  if hi - lo > 1 then ms (lo, hi) else ()
                end
              fun sortRows r =
                if r >= nrows then ()
                else (sortPairSlice (Array.sub (rp, r), Array.sub (rp, r + 1)); sortRows (r + 1))
              val () = sortRows 0
              val outRp = Array.array (nrows + 1, 0)
              val keptIdxs = ref ([] : int list)
              fun resolveRow (r, outPos) =
                if r >= nrows then Array.update (outRp, nrows, outPos)
                else
                  let
                    val () = Array.update (outRp, r, outPos)
                    val s = Array.sub (rp, r)
                    val e = Array.sub (rp, r + 1)
                    fun step (k, cntR) =
                      if k >= e then cntR
                      else
                        let
                          val (c, idx) = Array.sub (pairs, k)
                          fun findEnd kk =
                            if kk >= e then kk
                            else if #1 (Array.sub (pairs, kk)) = c then findEnd (kk + 1)
                            else kk
                          val nextK = findEnd (k + 1)
                        in
                          if nextK > k + 1 andalso policy = Reject then
                            E.fail E.InvalidFormat
                              ("duplicate coordinate (" ^ Int.toString r ^ ", " ^ Int.toString c
                               ^ ") rejected under Reject policy")
                          else
                            let val (_, lastIdx) = Array.sub (pairs, nextK - 1)
                            in keptIdxs := lastIdx :: !keptIdxs; step (nextK, cntR + 1) end
                        end
                  in
                    resolveRow (r + 1, outPos + step (s, 0))
                  end
              val () = resolveRow (0, 0)
              val idxs = List.rev (!keptIdxs)
              val outCi = Vector.fromList (List.map (fn i => Array.sub (cOld, i)) idxs)
              val outVals = Vector.fromList (List.map (fn i => Array.sub (vOld, i)) idxs)
            in
              M.fromCsrWithLimits (#limits b) dt {
                rows = nrows,
                cols = ncols,
                rowPtr = Array.vector outRp,
                colIdx = outCi,
                values = outVals
              }
            end
      end

    fun toCsc (policy : duplicate_policy) (b : 'a t) : 'a M.t =
      M.toCsc (toCsr policy b)

    fun toBsr (blockShape : int * int) (policy : duplicate_policy) (b : 'a t) : 'a M.t =
      M.toBsr blockShape (toCsr policy b)
  end

  structure Dok =
  struct
    type 'a bucket_entry = int * int * 'a

    type 'a t = {
      dtype : 'a D.dtype,
      nrows : int,
      ncols : int,
      zero : 'a,
      addOp : ('a * 'a -> 'a) option,
      buckets : 'a bucket_entry list array ref,
      count : int ref
    }

    fun hashKey (r : int, c : int) : Word.word =
      let
        (* 2654435761 and 2246822519 less 2^31, in the range of a word of 31
           bits: a product's low 31 bits are the same *)
        val h1 = Word.* (Word.fromInt r, 0w506952113)
        val h2 = Word.* (Word.fromInt c, 0w99338871)
      in
        Word.xorb (h1, Word.+ (h2, Word.>> (h1, 0w13)))
      end

    fun create (dt : 'a D.dtype) (nrows : int, ncols : int) : 'a t =
      let
        val () = S.validateShape E.defaultLimits (nrows, ncols)
        val addOpt =
          case D.ringOps dt of
            SOME rops => SOME (#add rops)
          | NONE => if D.id dt = D.Bool then SOME (#add (S.algOps dt)) else NONE
      in
        {
          dtype = dt,
          nrows = nrows,
          ncols = ncols,
          zero = D.zeroOf dt,
          addOp = addOpt,
          buckets = ref (Array.array (16, [])),
          count = ref 0
        }
      end

    fun checkIdx (d : 'a t, r : int, c : int) : unit =
      if r < 0 orelse r >= #nrows d orelse c < 0 orelse c >= #ncols d then
        E.fail E.IndexOutOfBounds
          ("Dok index (" ^ Int.toString r ^ ", " ^ Int.toString c ^ ") out of bounds")
      else ()

    fun rehash (d : 'a t) : unit =
      let
        val oldB = !(#buckets d)
        val oldCap = Array.length oldB
        val newCap = oldCap * 2
        val newB = Array.array (newCap, [])
        val mask = Word.fromInt (newCap - 1)
        fun moveBucket i =
          if i >= oldCap then ()
          else
            (List.app (fn entry as (r, c, _) =>
               let val slot = Word.toInt (Word.andb (hashKey (r, c), mask))
               in Array.update (newB, slot, entry :: Array.sub (newB, slot)) end) (Array.sub (oldB, i));
             moveBucket (i + 1))
        val () = moveBucket 0
      in
        #buckets d := newB
      end

    fun get (d : 'a t, r : int, c : int) : 'a =
      let
        val () = checkIdx (d, r, c)
        val b = !(#buckets d)
        val slot = Word.toInt (Word.andb (hashKey (r, c), Word.fromInt (Array.length b - 1)))
        fun find [] = #zero d
          | find ((rr, cc, v) :: rest) =
              if rr = r andalso cc = c then v else find rest
      in
        find (Array.sub (b, slot))
      end

    fun contains (d : 'a t, r : int, c : int) : bool =
      let
        val () = checkIdx (d, r, c)
        val b = !(#buckets d)
        val slot = Word.toInt (Word.andb (hashKey (r, c), Word.fromInt (Array.length b - 1)))
      in
        List.exists (fn (rr, cc, _) => rr = r andalso cc = c) (Array.sub (b, slot))
      end

    fun set (d : 'a t, r : int, c : int, v : 'a) : unit =
      let
        val () = checkIdx (d, r, c)
        val b = !(#buckets d)
        val cap = Array.length b
        val slot = Word.toInt (Word.andb (hashKey (r, c), Word.fromInt (cap - 1)))
        val bucket = Array.sub (b, slot)
        fun replace [] = (false, [])
          | replace ((e as (rr, cc, _)) :: rest) =
              if rr = r andalso cc = c then (true, (r, c, v) :: rest)
              else
                let val (found, rest') = replace rest
                in (found, e :: rest') end
        val (found, bucket') = replace bucket
      in
        if found then Array.update (b, slot, bucket')
        else
          let
            val n = !(#count d)
            val maxN = #maxNnz E.defaultLimits
            val () =
              if n >= maxN then
                E.fail E.LimitExceeded ("Dok.set exceeds maxNnz " ^ Int.toString maxN)
              else ()
          in
            Array.update (b, slot, (r, c, v) :: bucket);
            #count d := n + 1;
            if (n + 1) * 4 >= cap * 3 then rehash d else ()
          end
      end

    fun addTo (d : 'a t, r : int, c : int, v : 'a) : unit =
      let
        val () = checkIdx (d, r, c)
        val addFn =
          case #addOp d of
            SOME f => f
          | NONE => E.fail E.InvalidDtype ("Dok.addTo: dtype " ^ D.name (#dtype d) ^ " has no addition")
        val b = !(#buckets d)
        val cap = Array.length b
        val slot = Word.toInt (Word.andb (hashKey (r, c), Word.fromInt (cap - 1)))
        val bucket = Array.sub (b, slot)
        fun upd [] = (false, [])
          | upd ((e as (rr, cc, oldV)) :: rest) =
              if rr = r andalso cc = c then (true, (r, c, addFn (oldV, v)) :: rest)
              else
                let val (found, rest') = upd rest
                in (found, e :: rest') end
        val (found, bucket') = upd bucket
      in
        if found then Array.update (b, slot, bucket')
        else
          let
            val n = !(#count d)
            val maxN = #maxNnz E.defaultLimits
            val () =
              if n >= maxN then
                E.fail E.LimitExceeded ("Dok.addTo exceeds maxNnz " ^ Int.toString maxN)
              else ()
          in
            Array.update (b, slot, (r, c, v) :: bucket);
            #count d := n + 1;
            if (n + 1) * 4 >= cap * 3 then rehash d else ()
          end
      end

    fun delete (d : 'a t, r : int, c : int) : unit =
      let
        val () = checkIdx (d, r, c)
        val b = !(#buckets d)
        val slot = Word.toInt (Word.andb (hashKey (r, c), Word.fromInt (Array.length b - 1)))
        val bucket = Array.sub (b, slot)
        fun del [] = (false, [])
          | del ((e as (rr, cc, _)) :: rest) =
              if rr = r andalso cc = c then (true, rest)
              else
                let val (found, rest') = del rest
                in (found, e :: rest') end
        val (found, bucket') = del bucket
      in
        if found then (Array.update (b, slot, bucket'); #count d := !(#count d) - 1)
        else ()
      end

    fun nnz (d : 'a t) : int = !(#count d)

    fun toTripletsList (d : 'a t) : (int * int * 'a) list =
      let
        val b = !(#buckets d)
        val cap = Array.length b
        fun collect (i, acc) =
          if i >= cap then acc
          else collect (i + 1, Array.sub (b, i) @ acc)
      in
        collect (0, [])
      end

    fun toCsr (d : 'a t) : 'a M.t =
      M.fromTriplets (#dtype d) {rows = #nrows d, cols = #ncols d, entries = toTripletsList d}

    fun toCsc (d : 'a t) : 'a M.t =
      M.toCsc (toCsr d)

    fun toCoo (d : 'a t) : 'a M.t =
      let
        val entries = toTripletsList d
        val n = List.length entries
        val rArr = Array.array (n, 0)
        val cArr = Array.array (n, 0)
        val vArr = Array.array (n, #zero d)
        fun fill (_, []) = ()
          | fill (i, (r, c, v) :: rest) =
              (Array.update (rArr, i, r);
               Array.update (cArr, i, c);
               Array.update (vArr, i, v);
               fill (i + 1, rest))
        val () = fill (0, entries)
      in
        M.fromCoo (#dtype d) {
          rows = #nrows d,
          cols = #ncols d,
          rowIdx = Array.vector rArr,
          colIdx = Array.vector cArr,
          values = Array.vector vArr
        }
      end
  end

  structure Lil =
  struct
    type 'a t = {
      dtype : 'a D.dtype,
      nrows : int,
      ncols : int,
      zero : 'a,
      rowsData : (int * 'a) list array,
      count : int ref
    }

    fun create (dt : 'a D.dtype) (nrows : int, ncols : int) : 'a t =
      let
        val lim = E.defaultLimits
        val () = S.validateShape lim (nrows, ncols)
        val rowPtrBytes = IntInf.* (IntInf.fromInt nrows, IntInf.fromInt 8)
        val () =
          if IntInf.> (rowPtrBytes, #maxDenseBytes lim) then
            E.fail E.LimitExceeded "Lil.create rows exceed maxDenseBytes"
          else ()
      in
        {
          dtype = dt,
          nrows = nrows,
          ncols = ncols,
          zero = D.zeroOf dt,
          rowsData = Array.array (nrows, []),
          count = ref 0
        }
      end

    fun checkRow (l : 'a t, r : int) : unit =
      if r < 0 orelse r >= #nrows l then
        E.fail E.IndexOutOfBounds ("Lil row " ^ Int.toString r ^ " out of bounds")
      else ()

    fun checkIdx (l : 'a t, r : int, c : int) : unit =
      (checkRow (l, r);
       if c < 0 orelse c >= #ncols l then
         E.fail E.IndexOutOfBounds ("Lil col " ^ Int.toString c ^ " out of bounds")
       else ())

    fun get (l : 'a t, r : int, c : int) : 'a =
      let
        val () = checkIdx (l, r, c)
        fun find [] = #zero l
          | find ((col, v) :: rest) =
              if col = c then v
              else if col > c then #zero l
              else find rest
      in
        find (Array.sub (#rowsData l, r))
      end

    fun set (l : 'a t, r : int, c : int, v : 'a) : unit =
      let
        val () = checkIdx (l, r, c)
        val oldRow = Array.sub (#rowsData l, r)
        fun ins [] = (true, [(c, v)])
          | ins (xs as ((col, oldV) :: rest)) =
              if col = c then (false, (c, v) :: rest)
              else if col > c then (true, (c, v) :: xs)
              else
                let val (added, rest') = ins rest
                in (added, (col, oldV) :: rest') end
        val (added, newRow) = ins oldRow
      in
        if added then
          let
            val n = !(#count l)
            val maxN = #maxNnz E.defaultLimits
            val () =
              if n >= maxN then
                E.fail E.LimitExceeded ("Lil.set exceeds maxNnz " ^ Int.toString maxN)
              else ()
          in
            #count l := n + 1
          end
        else ();
        Array.update (#rowsData l, r, newRow)
      end

    fun rowEntries (l : 'a t, r : int) : (int * 'a) list =
      (checkRow (l, r); Array.sub (#rowsData l, r))

    fun setRow (l : 'a t, r : int, entries : (int * 'a) list) : unit =
      let
        val () = checkRow (l, r)
        val ncols = #ncols l
        val () =
          List.app (fn (c, _) =>
            if c < 0 orelse c >= ncols then
              E.fail E.IndexOutOfBounds ("Lil.setRow col " ^ Int.toString c ^ " out of bounds")
            else ()) entries
        (* Merge-sort ascending by (col, seq) so later entries win on duplicates *)
        fun tagSeq (_, []) = []
          | tagSeq (i, (c, v) :: rest) = (c, i, v) :: tagSeq (i + 1, rest)
        fun split ([], a, b) = (a, b)
          | split (x :: xs, a, b) = split (xs, b, x :: a)
        fun merge ([], ys) = ys
          | merge (xs, []) = xs
          | merge (x :: xs, y :: ys) =
              if #1 x < #1 y orelse (#1 x = #1 y andalso #2 x <= #2 y) then
                x :: merge (xs, y :: ys)
              else
                y :: merge (x :: xs, ys)
        fun msort [] = []
          | msort [x] = [x]
          | msort xs =
              let val (a, b) = split (xs, [], [])
              in merge (msort a, msort b) end
        fun dedupKeepLast [] = []
          | dedupKeepLast [(c, _, v)] = [(c, v)]
          | dedupKeepLast ((c1, _, v1) :: (rest as ((c2, _, _) :: _))) =
              if c1 = c2 then dedupKeepLast rest
              else (c1, v1) :: dedupKeepLast rest
        val sorted = dedupKeepLast (msort (tagSeq (0, entries)))
        val oldLen = List.length (Array.sub (#rowsData l, r))
        val newLen = List.length sorted
        val newNnz = !(#count l) - oldLen + newLen
        val maxN = #maxNnz E.defaultLimits
        val () =
          if newNnz > maxN then
            E.fail E.LimitExceeded ("Lil.setRow exceeds maxNnz " ^ Int.toString maxN)
          else ()
      in
        Array.update (#rowsData l, r, sorted);
        #count l := newNnz
      end

    fun nnz (l : 'a t) : int = !(#count l)

    fun toCsr (l : 'a t) : 'a M.t =
      let
        val nrows = #nrows l
        val n = !(#count l)
        val rp = Array.array (nrows + 1, 0)
        val ci = Array.array (n, 0)
        val vs = Array.array (n, #zero l)
        fun fill (r, pos) =
          if r >= nrows then Array.update (rp, nrows, pos)
          else
            let
              val () = Array.update (rp, r, pos)
              fun write ([], p) = p
                | write ((c, v) :: rest, p) =
                    (Array.update (ci, p, c);
                     Array.update (vs, p, v);
                     write (rest, p + 1))
            in
              fill (r + 1, write (Array.sub (#rowsData l, r), pos))
            end
        val () = fill (0, 0)
      in
        M.fromCsr (#dtype l) {
          rows = nrows,
          cols = #ncols l,
          rowPtr = Array.vector rp,
          colIdx = Array.vector ci,
          values = Array.vector vs
        }
      end

    fun toCsc (l : 'a t) : 'a M.t =
      M.toCsc (toCsr l)
  end
end
