(* V8Wcoj: Worst-Case Optimal Join (CSR Trie + Veldhuizen Leapfrog Triejoin)
   integrated over V8Col columns, with an unboxed monomorphic int specialization
   and generic polymorphic 'v Trie + exn heterogeneous support (Pure SML '97). *)
structure V8Wcoj =
struct
  exception WcojError of string

  (* ================================================================ *)
  (* Unboxed Monomorphic Int CSR Trie & Leapfrog Engine               *)
  (* ================================================================ *)

  structure IntTrie =
  struct
    type trie = {
      arity : int,
      hasEmpty : bool,
      levels : int vector vector,
      offsets : int vector vector,
      nrows : int
    }

    type cursor = {
      trie : trie,
      depthRef : int ref,
      loStack : int array,
      hiStack : int array,
      posStack : int array
    }

    val emptyTrie : int -> trie = fn ar =>
      {arity = ar,
       hasEmpty = false,
       levels = Vector.tabulate (ar, fn _ => Vector.fromList []),
       offsets = Vector.tabulate (ar, fn d =>
         if d = 0 then Vector.fromList [0, 0] else Vector.fromList [0]),
       nrows = 0}

    fun buildFromSortedUnique (ar : int) (sorted : int vector vector) : trie =
      let
        val n = Vector.length sorted
      in
        if n = 0 then emptyTrie ar
        else if ar = 0 then
          {arity = 0, hasEmpty = true,
           levels = Vector.fromList [], offsets = Vector.fromList [], nrows = 1}
        else
          let
            val row0 = Vector.sub (sorted, 0)
            val valDyns = Vector.tabulate (ar, fn d => DynArray.new (Int.max (16, n div 4), Vector.sub (row0, d)))
            val offDyns = Vector.tabulate (ar, fn _ => DynArray.new (Int.max (16, n div 4), 0))
            val () =
              let
                fun initD d =
                  if d >= ar then ()
                  else (
                    if d > 0 then DynArray.push (Vector.sub (offDyns, d), 0) else ();
                    DynArray.push (Vector.sub (valDyns, d), Vector.sub (row0, d));
                    initD (d + 1)
                  )
              in
                initD 0
              end
            fun findDiff (prev : int vector, cur : int vector) : int =
              let
                fun go d =
                  if d >= ar then ar
                  else if Vector.sub (prev, d) = Vector.sub (cur, d) then go (d + 1)
                  else d
              in
                go 0
              end
            fun process (i, prev) =
              if i >= n then ()
              else
                let
                  val cur = Vector.sub (sorted, i)
                  val diffCol = findDiff (prev, cur)
                  fun pushFrom d =
                    if d >= ar then ()
                    else (
                      if d > diffCol then
                        DynArray.push (Vector.sub (offDyns, d), DynArray.length (Vector.sub (valDyns, d)))
                      else ();
                      DynArray.push (Vector.sub (valDyns, d), Vector.sub (cur, d));
                      pushFrom (d + 1)
                    )
                in
                  if diffCol < ar then pushFrom diffCol else ();
                  process (i + 1, cur)
                end
            val () = process (1, row0)
            val levels = Vector.tabulate (ar, fn d => DynArray.toVector (Vector.sub (valDyns, d)))
            val offsets = Vector.tabulate (ar, fn d =>
              if d = 0 then Vector.fromList [0, Vector.length (Vector.sub (levels, 0))]
              else
                let val od = Vector.sub (offDyns, d)
                in DynArray.push (od, Vector.length (Vector.sub (levels, d)));
                   DynArray.toVector od
                end)
          in
            {arity = ar, hasEmpty = false, levels = levels, offsets = offsets, nrows = n}
          end
      end

    fun compareIntVec (ar : int) (a : int vector, b : int vector) : order =
      let
        fun go d =
          if d >= ar then EQUAL
          else
            let val x = Vector.sub (a, d) val y = Vector.sub (b, d)
            in if x < y then LESS else if x > y then GREATER else go (d + 1) end
      in
        go 0
      end

    fun fromColPerm (cols : int vector list, nrows : int, perm : int list) : trie =
      let
        val ar = List.length perm
      in
        if nrows = 0 then emptyTrie ar
        else if ar = 0 then
          {arity = 0, hasEmpty = true,
           levels = Vector.fromList [], offsets = Vector.fromList [], nrows = 1}
        else
          let
            val permCols = Vector.fromList (List.map (fn ci => List.nth (cols, ci)) perm)
            val arr = Array.tabulate (nrows, fn r => r)
            fun cmpRow (r1, r2) =
              let
                fun go d =
                  if d >= ar then EQUAL
                  else
                    let
                      val cv = Vector.sub (permCols, d)
                      val x = Vector.sub (cv, r1)
                      val y = Vector.sub (cv, r2)
                    in
                      if x < y then LESS else if x > y then GREATER else go (d + 1)
                    end
              in
                go 0
              end
            val () = ArraySort.sort cmpRow arr
            val valDyns = Vector.tabulate (ar, fn _ => DynArray.new (Int.max (16, nrows div 2), 0))
            val offDyns = Vector.tabulate (ar, fn _ => DynArray.new (Int.max (16, nrows div 2), 0))
            val r0 = Array.sub (arr, 0)
            val () =
              let
                fun initD d =
                  if d >= ar then ()
                  else (
                    if d > 0 then DynArray.push (Vector.sub (offDyns, d), 0) else ();
                    DynArray.push (Vector.sub (valDyns, d), Vector.sub (Vector.sub (permCols, d), r0));
                    initD (d + 1)
                  )
              in
                initD 0
              end
            val uniqCnt = ref 1
            fun findDiff (prevR, curR) =
              let
                fun go d =
                  if d >= ar then ar
                  else
                    let val cv = Vector.sub (permCols, d)
                    in if Vector.sub (cv, prevR) = Vector.sub (cv, curR) then go (d + 1) else d end
              in
                go 0
              end
            fun process (i, prevR) =
              if i >= nrows then ()
              else
                let
                  val curR = Array.sub (arr, i)
                  val diffCol = findDiff (prevR, curR)
                  fun pushFrom d =
                    if d >= ar then ()
                    else (
                      if d > diffCol then
                        DynArray.push (Vector.sub (offDyns, d), DynArray.length (Vector.sub (valDyns, d)))
                      else ();
                      DynArray.push (Vector.sub (valDyns, d), Vector.sub (Vector.sub (permCols, d), curR));
                      pushFrom (d + 1)
                    )
                in
                  if diffCol < ar then (uniqCnt := !uniqCnt + 1; pushFrom diffCol) else ();
                  process (i + 1, curR)
                end
            val () = process (1, r0)
            val levels = Vector.tabulate (ar, fn d => DynArray.toVector (Vector.sub (valDyns, d)))
            val offsets = Vector.tabulate (ar, fn d =>
              if d = 0 then Vector.fromList [0, Vector.length (Vector.sub (levels, 0))]
              else
                let val od = Vector.sub (offDyns, d)
                in DynArray.push (od, Vector.length (Vector.sub (levels, d)));
                   DynArray.toVector od
                end)
          in
            {arity = ar, hasEmpty = false, levels = levels, offsets = offsets, nrows = !uniqCnt}
          end
      end

    fun newCursor (t : trie) : cursor =
      let val ar = #arity t
      in
        {trie = t,
         depthRef = ref ~1,
         loStack = Array.array (ar, 0),
         hiStack = Array.array (ar, 0),
         posStack = Array.array (ar, 0)}
      end

    fun openLevel (c : cursor) : unit =
      let
        val d = !(#depthRef c) + 1
        val t = #trie c
        val p = if d = 0 then 0 else Array.sub (#posStack c, d - 1)
        val off = Vector.sub (#offsets t, d)
        val lo = Vector.sub (off, p)
        val hi = Vector.sub (off, p + 1)
      in
        Array.update (#loStack c, d, lo);
        Array.update (#hiStack c, d, hi);
        Array.update (#posStack c, d, lo);
        #depthRef c := d
      end

    fun up (c : cursor) : unit =
      #depthRef c := !(#depthRef c) - 1

    fun atEnd (c : cursor) : bool =
      let val d = !(#depthRef c)
      in Array.sub (#posStack c, d) >= Array.sub (#hiStack c, d) end

    fun key (c : cursor) : int =
      let val d = !(#depthRef c)
          val pos = Array.sub (#posStack c, d)
      in Vector.sub (Vector.sub (#levels (#trie c), d), pos) end

    fun next (c : cursor) : unit =
      let val d = !(#depthRef c)
      in Array.update (#posStack c, d, Array.sub (#posStack c, d) + 1) end

    fun seek (c : cursor, target : int) : unit =
      let
        val d = !(#depthRef c)
        val cur = Array.sub (#posStack c, d)
        val hi = Array.sub (#hiStack c, d)
      in
        if cur >= hi then ()
        else
          let
            val lvl = Vector.sub (#levels (#trie c), d)
          in
            if Vector.sub (lvl, cur) >= target then ()
            else
              let
                fun gallop (prev, step) =
                  let val bound = cur + step
                  in
                    if bound >= hi then (prev + 1, hi)
                    else if Vector.sub (lvl, bound) < target then gallop (bound, step * 2)
                    else (prev + 1, bound + 1)
                  end
                val (lo0, hi0) = gallop (cur, 1)
                fun bsearch (lo, hiB) =
                  if lo >= hiB then lo
                  else
                    let val mid = Int.quot (lo + hiB, 2)
                    in if Vector.sub (lvl, mid) < target then bsearch (mid + 1, hiB)
                       else bsearch (lo, mid)
                    end
                val pos' = bsearch (lo0, hi0)
              in
                Array.update (#posStack c, d, pos')
              end
          end
      end

    fun sortCursors (arr : cursor array) : unit =
      let
        val n = Array.length arr
        fun ins i =
          if i >= n then ()
          else
            let
              val x = Array.sub (arr, i)
              val kx = key x
              fun shift j =
                if j <= 0 then Array.update (arr, 0, x)
                else
                  let val y = Array.sub (arr, j - 1)
                  in
                    if kx < key y then (Array.update (arr, j, y); shift (j - 1))
                    else Array.update (arr, j, x)
                  end
            in
              shift i;
              ins (i + 1)
            end
      in
        ins 1
      end

    fun leapfrogCursors (arr : cursor array) (onMatch : int -> unit) : unit =
      let
        val k = Array.length arr
      in
        if k = 0 then ()
        else
          let
            fun anyEnd i =
              if i >= k then false
              else if atEnd (Array.sub (arr, i)) then true
              else anyEnd (i + 1)
          in
            if anyEnd 0 then ()
            else if k = 1 then
              let
                val c = Array.sub (arr, 0)
                fun loop1 () =
                  if atEnd c then ()
                  else (onMatch (key c); next c; loop1 ())
              in
                loop1 ()
              end
            else
              let
                val () = sortCursors arr
                val pRef = ref 0
                val maxRef = ref (key (Array.sub (arr, k - 1)))
                fun search () : bool =
                  let
                    val p = !pRef
                    val c = Array.sub (arr, p)
                    val x' = key c
                    val maxK = !maxRef
                  in
                    if x' = maxK then true
                    else (
                      seek (c, maxK);
                      if atEnd c then false
                      else (
                        maxRef := key c;
                        pRef := (p + 1) mod k;
                        search ()
                      )
                    )
                  end
                fun loop () : unit =
                  if search () then
                    let
                      val matchK = !maxRef
                      val () = onMatch matchK
                      val p = !pRef
                      val c = Array.sub (arr, p)
                    in
                      next c;
                      if atEnd c then ()
                      else (
                        maxRef := key c;
                        pRef := (p + 1) mod k;
                        loop ()
                      )
                    end
                  else ()
              in
                loop ()
              end
          end
      end

    fun wcojEngine {vars : string list, atoms : (int vector list * int * string list) list}
                   (onRow : int array -> unit) : unit =
      let
        val m = List.length vars
        fun indexOfVar (v, vs) =
          let fun go (_, []) = NONE | go (i, x :: xs) = if x = v then SOME i else go (i + 1, xs)
          in go (0, vs) end
        fun prepare (cols, nrows, atomVars) =
          let
            val colInfos =
              let fun go (_, []) = [] | go (ci, v :: vs) = (ci, v, indexOfVar (v, vars)) :: go (ci + 1, vs)
              in go (0, atomVars) end
            val hasUnbound = List.exists (fn (_, _, NONE) => true | _ => false) colInfos
            val distinctBound =
              let
                fun add (_, d, ci, acc) =
                  if List.exists (fn (d', _) => d' = d) acc then acc else (d, ci) :: acc
                val raw = List.foldl (fn ((ci, _, SOME d), acc) => add (ci, d, ci, acc)
                                      | (_, acc) => acc) [] colInfos
              in
                ListSort.sort (fn ((d1, _), (d2, _)) => Int.compare (d1, d2)) raw
              end
            val countBound = List.length (List.filter (fn (_, _, SOME _) => true | _ => false) colInfos)
            val hasRepeated = countBound <> List.length distinctBound
          in
            if not hasRepeated andalso not hasUnbound then
              let
                val tr = fromColPerm (cols, nrows, List.map #2 distinctBound)
              in
                (List.map #1 distinctBound, tr)
              end
            else
              (* Filter repeated vars for equality and project *)
              let
                val eqGroups =
                  let
                    fun addGrp (ci, v, []) = [(v, [ci])]
                      | addGrp (ci, v, (v', cis) :: rest) =
                          if v = v' then (v', ci :: cis) :: rest else (v', cis) :: addGrp (ci, v, rest)
                    val grps = List.foldl (fn ((ci, v, _), acc) => addGrp (ci, v, acc)) [] colInfos
                  in
                    List.filter (fn (_, cis) => List.length cis > 1) grps
                  end
                val colsVec = Vector.fromList cols
                val keptRows =
                  if not hasRepeated then Vector.tabulate (nrows, fn i => i)
                  else
                    let
                      val acc = DynArray.new (Int.max (8, nrows), 0)
                      fun ok r =
                        List.all (fn (_, cis) =>
                          case cis of
                            [] => true
                          | c0 :: cs =>
                              let val v0 = Vector.sub (Vector.sub (colsVec, c0), r)
                              in List.all (fn c => Vector.sub (Vector.sub (colsVec, c), r) = v0) cs end) eqGroups
                      fun go r = if r >= nrows then () else (if ok r then DynArray.push (acc, r) else (); go (r + 1))
                    in
                      go 0;
                      DynArray.toVector acc
                    end
                val nKept = Vector.length keptRows
                val permCols = List.map (fn (_, ci) =>
                  let val cv = Vector.sub (colsVec, ci)
                  in Vector.tabulate (nKept, fn k => Vector.sub (cv, Vector.sub (keptRows, k))) end) distinctBound
                val idPerm = List.tabulate (List.length distinctBound, fn i => i)
                val tr = fromColPerm (permCols, nKept, idPerm)
              in
                (List.map #1 distinctBound, tr)
              end
          end
        val prepared = List.map prepare atoms
        val boundMask = Array.array (m, false)
        val () =
          List.app (fn (ds, _) => List.app (fn d => Array.update (boundMask, d, true)) ds) prepared
        val () =
          let
            fun checkBound (_, []) = ()
              | checkBound (d, v :: vs) =
                  if Array.sub (boundMask, d) then checkBound (d + 1, vs)
                  else raise WcojError ("unbound variable: " ^ v)
          in
            checkBound (0, vars)
          end
      in
        if List.null atoms then ()
        else if List.exists (fn (_, tr) => #nrows tr = 0) prepared then ()
        else if m = 0 then onRow (Array.array (0, 0))
        else
          let
            val cursors = Array.fromList (List.map (fn (_, tr) => newCursor tr) prepared)
            val depthLists = Array.array (m, [])
            val () =
              List.app (fn (ai, (ds, _)) =>
                let val c = Array.sub (cursors, ai)
                in List.app (fn d => Array.update (depthLists, d, c :: Array.sub (depthLists, d))) ds end)
                (List.tabulate (List.length prepared, fn i => (i, List.nth (prepared, i))))
            val depthCursors = Vector.tabulate (m, fn d => Array.fromList (List.rev (Array.sub (depthLists, d))))
            val binding = Array.array (m, 0)
            fun dfs d =
              let
                val arr = Vector.sub (depthCursors, d)
                val len = Array.length arr
                fun openAll i = if i >= len then () else (openLevel (Array.sub (arr, i)); openAll (i + 1))
                fun upAll i = if i >= len then () else (up (Array.sub (arr, i)); upAll (i + 1))
              in
                openAll 0;
                leapfrogCursors arr (fn v =>
                  (Array.update (binding, d, v);
                   if d = m - 1 then onRow binding else dfs (d + 1)));
                upAll 0
              end
          in
            dfs 0
          end
      end
  end

  (* ================================================================ *)
  (* Generic Polymorphic CSR Trie & Lftj Engine                       *)
  (* ================================================================ *)

  structure Trie =
  struct
    type 'v trie = {
      arity : int,
      cmps : ('v * 'v -> order) vector,
      hasEmpty : bool,
      levels : 'v vector vector,
      offsets : int vector vector,
      nrows : int
    }

    type 'v cursor = {
      trie : 'v trie,
      depthRef : int ref,
      loStack : int array,
      hiStack : int array,
      posStack : int array
    }

    type 'v t = {
      names : string vector,
      ordHashes : 'v OrdHash.t vector,
      base : 'v trie,
      cache : (int list * 'v trie) list ref
    }

    fun compareRowWith (cmps : ('v * 'v -> order) vector) (a : 'v vector, b : 'v vector) : order =
      let
        val ar = Vector.length cmps
        fun go i =
          if i >= ar then EQUAL
          else
            case Vector.sub (cmps, i) (Vector.sub (a, i), Vector.sub (b, i)) of
              EQUAL => go (i + 1)
            | ord => ord
      in
        go 0
      end

    fun emptyTrie (cmps : ('v * 'v -> order) vector) : 'v trie =
      let val ar = Vector.length cmps
      in
        {arity = ar,
         cmps = cmps,
         hasEmpty = false,
         levels = Vector.tabulate (ar, fn _ => Vector.fromList []),
         offsets = Vector.tabulate (ar, fn d =>
           if d = 0 then Vector.fromList [0, 0] else Vector.fromList [0]),
         nrows = 0}
      end

    fun buildTrieFromSortedUnique (cmps : ('v * 'v -> order) vector)
                                  (sorted : 'v vector vector) : 'v trie =
      let
        val ar = Vector.length cmps
        val n = Vector.length sorted
      in
        if n = 0 then emptyTrie cmps
        else if ar = 0 then
          {arity = 0, cmps = cmps, hasEmpty = true,
           levels = Vector.fromList [], offsets = Vector.fromList [], nrows = 1}
        else
          let
            val row0 = Vector.sub (sorted, 0)
            val valDyns = Vector.tabulate (ar, fn d => DynArray.new (16, Vector.sub (row0, d)))
            val offDyns = Vector.tabulate (ar, fn _ => DynArray.new (16, 0))
            val () =
              let fun initD d =
                    if d >= ar then ()
                    else (if d > 0 then DynArray.push (Vector.sub (offDyns, d), 0) else ();
                          DynArray.push (Vector.sub (valDyns, d), Vector.sub (row0, d));
                          initD (d + 1))
              in initD 0 end
            fun findDiffCol (prev, cur) =
              let fun go d =
                    if d >= ar then ar
                    else case Vector.sub (cmps, d) (Vector.sub (prev, d), Vector.sub (cur, d)) of
                           EQUAL => go (d + 1) | _ => d
              in go 0 end
            fun processRows (i, prev) =
              if i >= n then ()
              else
                let
                  val cur = Vector.sub (sorted, i)
                  val diffCol = findDiffCol (prev, cur)
                  fun pushFrom d =
                    if d >= ar then ()
                    else (if d > diffCol then
                            DynArray.push (Vector.sub (offDyns, d), DynArray.length (Vector.sub (valDyns, d)))
                          else ();
                          DynArray.push (Vector.sub (valDyns, d), Vector.sub (cur, d));
                          pushFrom (d + 1))
                in
                  if diffCol < ar then pushFrom diffCol else ();
                  processRows (i + 1, cur)
                end
            val () = processRows (1, row0)
            val levels = Vector.tabulate (ar, fn d => DynArray.toVector (Vector.sub (valDyns, d)))
            val offsets = Vector.tabulate (ar, fn d =>
              if d = 0 then Vector.fromList [0, Vector.length (Vector.sub (levels, 0))]
              else
                let val od = Vector.sub (offDyns, d)
                in DynArray.push (od, Vector.length (Vector.sub (levels, d)));
                   DynArray.toVector od
                end)
          in
            {arity = ar, cmps = cmps, hasEmpty = false, levels = levels, offsets = offsets, nrows = n}
          end
      end

    fun dedupSortedArray (cmpRow : 'v vector * 'v vector -> order) (arr : 'v vector array) : 'v vector vector =
      let val n = Array.length arr
      in
        if n = 0 then Vector.fromList []
        else
          let
            val first = Array.sub (arr, 0)
            val out = DynArray.new (n, first)
            val () = DynArray.push (out, first)
            fun go (i, prev) =
              if i >= n then ()
              else
                let val cur = Array.sub (arr, i)
                in case cmpRow (prev, cur) of
                     EQUAL => go (i + 1, prev)
                   | _ => (DynArray.push (out, cur); go (i + 1, cur))
                end
          in
            go (1, first);
            DynArray.toVector out
          end
      end

    fun fromRowsTrie (cmps : ('v * 'v -> order) vector) (rows : 'v vector list) : 'v trie =
      let val ar = Vector.length cmps
      in
        case rows of
          [] => emptyTrie cmps
        | _ =>
            if ar = 0 then
              {arity = 0, cmps = cmps, hasEmpty = true,
               levels = Vector.fromList [], offsets = Vector.fromList [], nrows = 1}
            else
              let
                val arr = Array.fromList rows
                val cmpRow = compareRowWith cmps
              in
                ArraySort.sort cmpRow arr;
                buildTrieFromSortedUnique cmps (dedupSortedArray cmpRow arr)
              end
      end

    fun fromRows (schema : (string * 'v OrdHash.t) list) (rows : 'v vector list) : 'v t =
      let
        val names = Vector.fromList (List.map #1 schema)
        val ohs = Vector.fromList (List.map #2 schema)
        val cmps = Vector.map #compare ohs
      in
        {names = names, ordHashes = ohs, base = fromRowsTrie cmps rows, cache = ref []}
      end

    fun size (t : 'v t) : int = #nrows (#base t)

    fun toVectorsTrie (t : 'v trie) : 'v vector list =
      let val ar = #arity t
      in
        if #nrows t = 0 then []
        else if ar = 0 then if #hasEmpty t then [Vector.fromList []] else []
        else
          let
            val levels = #levels t
            val offsets = #offsets t
            val buf = Array.array (ar, Vector.sub (Vector.sub (levels, 0), 0))
            val acc = ref []
            fun dfs (d, pIdx) =
              let
                val off = Vector.sub (offsets, d)
                val lo = Vector.sub (off, pIdx)
                val hi = Vector.sub (off, pIdx + 1)
                val lvl = Vector.sub (levels, d)
                fun loop i =
                  if i >= hi then ()
                  else (
                    Array.update (buf, d, Vector.sub (lvl, i));
                    if d = ar - 1 then acc := Array.vector buf :: !acc else dfs (d + 1, i);
                    loop (i + 1)
                  )
              in
                loop lo
              end
          in
            dfs (0, 0);
            List.rev (!acc)
          end
      end

    fun toVectors (t : 'v t) : 'v vector list = toVectorsTrie (#base t)

    fun permutedTrie (t : 'v t) (perm : int list) : 'v trie =
      let
        val idPerm = List.tabulate (Vector.length (#names t), fn i => i)
      in
        if perm = idPerm then #base t
        else
          case List.find (fn (p, _) => p = perm) (!(#cache t)) of
            SOME (_, tr) => tr
          | NONE =>
              let
                val permVec = Vector.fromList perm
                val cmps = Vector.map (fn ci => #compare (Vector.sub (#ordHashes t, ci))) permVec
                val raw = toVectorsTrie (#base t)
                val plen = Vector.length permVec
                val permRows = List.map (fn r =>
                  Vector.tabulate (plen, fn i => Vector.sub (r, Vector.sub (permVec, i)))) raw
                val tr = fromRowsTrie cmps permRows
              in
                #cache t := (perm, tr) :: !(#cache t);
                tr
              end
      end

    fun newCursor (t : 'v trie) : 'v cursor =
      let val ar = #arity t
      in
        {trie = t,
         depthRef = ref ~1,
         loStack = Array.array (ar, 0),
         hiStack = Array.array (ar, 0),
         posStack = Array.array (ar, 0)}
      end

    fun openLevel (c : 'v cursor) : unit =
      let
        val d = !(#depthRef c) + 1
        val t = #trie c
        val p = if d = 0 then 0 else Array.sub (#posStack c, d - 1)
        val off = Vector.sub (#offsets t, d)
      in
        Array.update (#loStack c, d, Vector.sub (off, p));
        Array.update (#hiStack c, d, Vector.sub (off, p + 1));
        Array.update (#posStack c, d, Vector.sub (off, p));
        #depthRef c := d
      end

    fun up (c : 'v cursor) : unit = #depthRef c := !(#depthRef c) - 1
    fun atEnd (c : 'v cursor) : bool =
      let val d = !(#depthRef c)
      in Array.sub (#posStack c, d) >= Array.sub (#hiStack c, d) end
    fun key (c : 'v cursor) : 'v =
      let val d = !(#depthRef c)
      in Vector.sub (Vector.sub (#levels (#trie c), d), Array.sub (#posStack c, d)) end
    fun next (c : 'v cursor) : unit =
      let val d = !(#depthRef c)
      in Array.update (#posStack c, d, Array.sub (#posStack c, d) + 1) end

    fun seek (c : 'v cursor, target : 'v) : unit =
      let
        val d = !(#depthRef c)
        val cur = Array.sub (#posStack c, d)
        val hi = Array.sub (#hiStack c, d)
      in
        if cur >= hi then ()
        else
          let
            val lvl = Vector.sub (#levels (#trie c), d)
            val cmp = Vector.sub (#cmps (#trie c), d)
          in
            case cmp (Vector.sub (lvl, cur), target) of
              LESS =>
                let
                  fun gallop (prev, step) =
                    let val bound = cur + step
                    in
                      if bound >= hi then (prev + 1, hi)
                      else case cmp (Vector.sub (lvl, bound), target) of
                             LESS => gallop (bound, step * 2)
                           | _ => (prev + 1, bound + 1)
                    end
                  val (lo0, hi0) = gallop (cur, 1)
                  fun bsearch (lo, hiB) =
                    if lo >= hiB then lo
                    else
                      let val mid = Int.quot (lo + hiB, 2)
                      in case cmp (Vector.sub (lvl, mid), target) of
                           LESS => bsearch (mid + 1, hiB)
                         | _ => bsearch (lo, mid)
                      end
                in
                  Array.update (#posStack c, d, bsearch (lo0, hi0))
                end
            | _ => ()
          end
      end
  end

  type 'v atom = {rel : 'v Trie.t, vars : string list}
  fun atom (rel : 'v Trie.t, vars : string list) : 'v atom = {rel = rel, vars = vars}

  fun sortCursors (cmp : 'v * 'v -> order) (arr : 'v Trie.cursor array) : unit =
    let
      val n = Array.length arr
      fun ins i =
        if i >= n then ()
        else
          let
            val x = Array.sub (arr, i)
            val kx = Trie.key x
            fun shift j =
              if j <= 0 then Array.update (arr, 0, x)
              else
                let val y = Array.sub (arr, j - 1)
                in case cmp (kx, Trie.key y) of
                     LESS => (Array.update (arr, j, y); shift (j - 1))
                   | _ => Array.update (arr, j, x)
                end
          in
            shift i;
            ins (i + 1)
          end
    in
      ins 1
    end

  fun leapfrogCursors (cmp : 'v * 'v -> order) (arr : 'v Trie.cursor array) (onMatch : 'v -> unit) : unit =
    let val k = Array.length arr
    in
      if k = 0 then ()
      else
        let
          fun anyEnd i =
            if i >= k then false
            else if Trie.atEnd (Array.sub (arr, i)) then true
            else anyEnd (i + 1)
        in
          if anyEnd 0 then ()
          else if k = 1 then
            let val c = Array.sub (arr, 0)
                fun loop1 () = if Trie.atEnd c then () else (onMatch (Trie.key c); Trie.next c; loop1 ())
            in loop1 () end
          else
            let
              val () = sortCursors cmp arr
              val pRef = ref 0
              val maxRef = ref (Trie.key (Array.sub (arr, k - 1)))
              fun search () : bool =
                let val p = !pRef val c = Array.sub (arr, p) val maxK = !maxRef
                in
                  case cmp (Trie.key c, maxK) of
                    EQUAL => true
                  | _ => (
                      Trie.seek (c, maxK);
                      if Trie.atEnd c then false
                      else (maxRef := Trie.key c; pRef := (p + 1) mod k; search ())
                    )
                end
              fun loop () =
                if search () then
                  let val p = !pRef val c = Array.sub (arr, p)
                  in
                    onMatch (!maxRef);
                    Trie.next c;
                    if Trie.atEnd c then ()
                    else (maxRef := Trie.key c; pRef := (p + 1) mod k; loop ())
                  end
                else ()
            in
              loop ()
            end
        end
    end

  fun wcojEngine ({vars, atoms} : {vars : string list, atoms : 'v atom list})
                 (onRow : 'v vector -> unit) : (string * 'v OrdHash.t) list =
    let
      val m = List.length vars
      fun indexOfVar (v, vs) =
        let fun go (_, []) = NONE | go (i, x :: xs) = if x = v then SOME i else go (i + 1, xs)
        in go (0, vs) end
      fun prepare ({rel, vars = atomVars} : 'v atom) =
        let
          val ar = Vector.length (#names rel)
          val () = if List.length atomVars <> ar then raise WcojError "atom arity mismatch" else ()
          val ords = #ordHashes rel
          val colInfos =
            let fun go (_, []) = [] | go (ci, v :: vs) = (ci, v, indexOfVar (v, vars)) :: go (ci + 1, vs)
            in go (0, atomVars) end
          val hasUnbound = List.exists (fn (_, _, NONE) => true | _ => false) colInfos
          val distinctBound =
            let
              fun add (d, ci, acc) =
                if List.exists (fn (d', _) => d' = d) acc then acc else (d, ci) :: acc
              val raw = List.foldl (fn ((ci, _, SOME d), acc) => add (d, ci, acc) | (_, acc) => acc) [] colInfos
            in
              ListSort.sort (fn ((d1, _), (d2, _)) => Int.compare (d1, d2)) raw
            end
          val countBound = List.length (List.filter (fn (_, _, SOME _) => true | _ => false) colInfos)
          val hasRepeated = countBound <> List.length distinctBound
        in
          if not hasUnbound andalso not hasRepeated then
            {depths = List.map #1 distinctBound,
             trie = Trie.permutedTrie rel (List.map #2 distinctBound),
             ordAtDepth = List.map (fn (d, ci) => (d, Vector.sub (ords, ci))) distinctBound}
          else
            let
              val eqGroups =
                let
                  fun addGrp (ci, v, []) = [(v, [ci])]
                    | addGrp (ci, v, (v', cis) :: rest) =
                        if v = v' then (v', ci :: cis) :: rest else (v', cis) :: addGrp (ci, v, rest)
                  val grps = List.foldl (fn ((ci, v, _), acc) => addGrp (ci, v, acc)) [] colInfos
                in
                  List.filter (fn (_, cis) => List.length cis > 1) grps
                end
              fun rowOk row =
                List.all (fn (_, cis) =>
                  case cis of
                    [] => true
                  | c0 :: cs =>
                      let val cmp = #compare (Vector.sub (ords, c0))
                          val v0 = Vector.sub (row, c0)
                      in List.all (fn c => cmp (v0, Vector.sub (row, c)) = EQUAL) cs end) eqGroups
              val rawRows = Trie.toVectors rel
              val filtRows = if hasRepeated then List.filter rowOk rawRows else rawRows
              val permVec = Vector.fromList (List.map #2 distinctBound)
              val plen = Vector.length permVec
              val cmps = Vector.map (fn ci => #compare (Vector.sub (ords, ci))) permVec
              val projRows = List.map (fn r =>
                Vector.tabulate (plen, fn i => Vector.sub (r, Vector.sub (permVec, i)))) filtRows
              val tr = Trie.fromRowsTrie cmps projRows
            in
              {depths = List.map #1 distinctBound,
               trie = tr,
               ordAtDepth = List.map (fn (d, ci) => (d, Vector.sub (ords, ci))) distinctBound}
            end
        end
      val prepared = List.map prepare atoms
      val varOrdsOpt = Array.array (m, NONE)
      val () = List.app (fn pa =>
        List.app (fn (d, oh) =>
          case Array.sub (varOrdsOpt, d) of NONE => Array.update (varOrdsOpt, d, SOME oh) | SOME _ => ())
          (#ordAtDepth pa)) prepared
      val varArr = Vector.fromList vars
      val varOrds = Vector.tabulate (m, fn d =>
        case Array.sub (varOrdsOpt, d) of
          SOME oh => oh
        | NONE => raise WcojError ("unbound variable: " ^ Vector.sub (varArr, d)))
      val outSchema = List.tabulate (m, fn d => (Vector.sub (varArr, d), Vector.sub (varOrds, d)))
    in
      if List.null atoms then (if m = 0 then onRow (Vector.fromList []) else (); outSchema)
      else if List.exists (fn pa => #nrows (#trie pa) = 0) prepared then outSchema
      else if m = 0 then (onRow (Vector.fromList []); outSchema)
      else
        let
          val cursors = Array.fromList (List.map (fn pa => Trie.newCursor (#trie pa)) prepared)
          val depthLists = Array.array (m, [])
          val () =
            List.app (fn (ai, pa) =>
              let val c = Array.sub (cursors, ai)
              in List.app (fn d => Array.update (depthLists, d, c :: Array.sub (depthLists, d))) (#depths pa) end)
              (List.tabulate (List.length prepared, fn i => (i, List.nth (prepared, i))))
          val depthCursors = Vector.tabulate (m, fn d => Array.fromList (List.rev (Array.sub (depthLists, d))))
          val sampleVal =
            let
              fun findSample [] = raise WcojError "no non-empty trie level for sample value"
                | findSample (pa :: rest) =
                    let val lvls = #levels (#trie pa)
                    in
                      if Vector.length lvls > 0 andalso Vector.length (Vector.sub (lvls, 0)) > 0 then
                        Vector.sub (Vector.sub (lvls, 0), 0)
                      else findSample rest
                    end
            in
              findSample prepared
            end
          val binding = Array.array (m, sampleVal)
          fun dfs d =
            let
              val arr = Vector.sub (depthCursors, d)
              val len = Array.length arr
              val cmp = #compare (Vector.sub (varOrds, d))
              fun openAll i = if i >= len then () else (Trie.openLevel (Array.sub (arr, i)); openAll (i + 1))
              fun upAll i = if i >= len then () else (Trie.up (Array.sub (arr, i)); upAll (i + 1))
            in
              openAll 0;
              leapfrogCursors cmp arr (fn v =>
                (Array.update (binding, d, v);
                 if d = m - 1 then onRow (Array.vector binding) else dfs (d + 1)));
              upAll 0
            end
        in
          dfs 0;
          outSchema
        end
    end

  fun wcojFold q f init =
    let val acc = ref init
        val _ = wcojEngine q (fn r => acc := f (r, !acc))
    in !acc end

  fun wcojCount q =
    let val cnt = ref 0
        val _ = wcojEngine q (fn _ => cnt := !cnt + 1)
    in !cnt end

  fun wcojRows q =
    let val acc = ref []
        val _ = wcojEngine q (fn r => acc := r :: !acc)
    in List.rev (!acc) end

  fun wcoj q =
    let
      val acc = ref []
      val outSchema = wcojEngine q (fn r => acc := r :: !acc)
      val cmps = Vector.fromList (List.map (#compare o #2) outSchema)
      val tr = Trie.buildTrieFromSortedUnique cmps (Vector.fromList (List.rev (!acc)))
    in
      {names = Vector.fromList (List.map #1 outSchema),
       ordHashes = Vector.fromList (List.map #2 outSchema),
       base = tr,
       cache = ref []}
    end

  fun fromPairs (oh : 'v OrdHash.t) (c1 : string, c2 : string) (pairs : ('v * 'v) list) : 'v Trie.t =
    Trie.fromRows [(c1, oh), (c2, oh)] (List.map (fn (a, b) => Vector.fromList [a, b]) pairs)

  fun fromIntPairs (c1 : string, c2 : string) (pairs : (int * int) list) : int vector list * int =
    let
      val n = List.length pairs
      val arr1 = Array.array (n, 0)
      val arr2 = Array.array (n, 0)
      fun fill (_, []) = ()
        | fill (i, (a, b) :: rest) =
            (Array.update (arr1, i, a); Array.update (arr2, i, b); fill (i + 1, rest))
    in
      fill (0, pairs);
      ([Array.vector arr1, Array.vector arr2], n)
    end

  fun wcojInt {vars : string list, atoms : (int vector list * int * string list) list}
              : V8Col.col_data list * int =
    let
      val m = List.length vars
      val outCols = Array.tabulate (m, fn _ => DynArray.new (16, 0))
      val cnt = ref 0
      val () = IntTrie.wcojEngine {vars = vars, atoms = atoms} (fn binding =>
        let
          fun pushCol d =
            if d >= m then ()
            else (DynArray.push (Array.sub (outCols, d), Array.sub (binding, d)); pushCol (d + 1))
        in
          cnt := !cnt + 1;
          pushCol 0
        end)
      val colDatas = List.tabulate (m, fn d =>
        V8Col.ofIntVector (List.nth (vars, d)) (DynArray.toVector (Array.sub (outCols, d))))
    in
      (colDatas, !cnt)
    end

  (* ---- Bridge directly over V8Col.col_data lists ---- *)

  fun wcojColumns {vars : string list, atoms : (V8Col.col_data list * int * string list) list}
                  : V8Col.col_data list * int =
    let
      val allIntNoNulls =
        List.all (fn (cds, _, _) =>
          List.all (fn cd =>
            not (V8Col.hasNulls cd) andalso
            (case V8Col.dataStore cd of V8Col.SInt _ => true | V8Col.SDate _ => true | _ => false)) cds)
          atoms
    in
      if allIntNoNulls then
        let
          val intAtoms = List.map (fn (cds, nr, avars) =>
            let
              val vecs = List.map (fn cd =>
                case V8Col.dataStore cd of
                  V8Col.SInt v => v
                | V8Col.SDate v => v
                | _ => raise WcojError "expected int vector") cds
            in
              (vecs, nr, avars)
            end) atoms
        in
          wcojInt {vars = vars, atoms = intAtoms}
        end
      else
        (* Generic cell-based WCOJ over ParityHarness.cell or V8Col boxes *)
        let
          fun cdOrdHash (cd : V8Col.col_data) : ParityHarness.cell OrdHash.t =
            {compare = ParityHarness.compareCell,
             hash = fn ParityHarness.CNull => V8Col.nullHash
                     | ParityHarness.CInt x => V8Col.hashIntRaw (IntInf.toInt x handle Overflow => 0)
                     | ParityHarness.CReal r => #hash OrdHash.realTotal r
                     | ParityHarness.CBool b => #hash OrdHash.bool b
                     | ParityHarness.CStr s => #hash OrdHash.string s
                     | ParityHarness.CDate d => V8Col.hashIntRaw d,
             show = ParityHarness.showCell}
          val tries = List.map (fn (cds, nr, avars) =>
            let
              val sch = ListPair.mapEq (fn (cd, v) => (v, cdOrdHash cd)) (cds, avars)
              val rows = List.tabulate (nr, fn r =>
                Vector.fromList (List.map (fn cd => V8Col.toCellAt (cd, r)) cds))
            in
              atom (Trie.fromRows sch rows, avars)
            end) atoms
          val outRows = wcojRows {vars = vars, atoms = tries}
          val nrOut = List.length outRows
          val rowArr = Array.fromList outRows
          val m = List.length vars
          (* Infer output column kinds from first matching atom column for each var *)
          fun findSampleCol vName =
            let
              fun scanAtoms [] = NONE
                | scanAtoms ((cds, _, avars) :: rest) =
                    let
                      fun scanPairs ([], []) = scanAtoms rest
                        | scanPairs (cd :: cRest, av :: vRest) =
                            if av = vName then SOME cd else scanPairs (cRest, vRest)
                        | scanPairs _ = scanAtoms rest
                    in
                      scanPairs (cds, avars)
                    end
            in
              scanAtoms atoms
            end
          fun buildOutCol (vi, vName) =
            let
              val kd = case findSampleCol vName of SOME cd => V8Col.dataKind cd | NONE => V8Col.KString
            in
              case kd of
                V8Col.KInt =>
                  V8Col.tabulateOpt (V8Col.int vName) nrOut (fn r =>
                    case Vector.sub (Array.sub (rowArr, r), vi) of
                      ParityHarness.CInt x => SOME (IntInf.toInt x) | _ => NONE)
              | V8Col.KInt64 =>
                  V8Col.tabulateOpt (V8Col.int64 vName) nrOut (fn r =>
                    case Vector.sub (Array.sub (rowArr, r), vi) of
                      ParityHarness.CInt x => SOME (Int64.fromLarge x) | _ => NONE)
              | V8Col.KReal =>
                  V8Col.tabulateOpt (V8Col.real vName) nrOut (fn r =>
                    case Vector.sub (Array.sub (rowArr, r), vi) of
                      ParityHarness.CReal x => SOME x | _ => NONE)
              | V8Col.KBool =>
                  V8Col.tabulateOpt (V8Col.bool vName) nrOut (fn r =>
                    case Vector.sub (Array.sub (rowArr, r), vi) of
                      ParityHarness.CBool b => SOME b | _ => NONE)
              | V8Col.KDate =>
                  V8Col.tabulateOpt (V8Col.date vName) nrOut (fn r =>
                    case Vector.sub (Array.sub (rowArr, r), vi) of
                      ParityHarness.CDate d => SOME (CivilDate.fromRataDie d) | _ => NONE)
              | _ =>
                  V8Col.tabulateOpt (V8Col.string vName) nrOut (fn r =>
                    case Vector.sub (Array.sub (rowArr, r), vi) of
                      ParityHarness.CNull => NONE
                    | ParityHarness.CStr s => SOME s
                    | c => SOME (ParityHarness.showCell c))
            end
          val outCols = List.tabulate (m, fn vi => buildOutCol (vi, List.nth (vars, vi)))
        in
          (outCols, nrOut)
        end
    end
end
