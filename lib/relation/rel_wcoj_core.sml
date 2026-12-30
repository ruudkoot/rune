(* Internal CSR-flat sorted multi-column tries (`IntTrie` and generic `'v trie`)
   and Veldhuizen Leapfrog Triejoin (WCOJ) kernel shared by `RelExec` (`WcojNode`)
   and `RelWcoj` without pulling in `Rel.t` or Datalog. *)
structure RelWcojCore :>
sig
  type int_trie
  type int_atom
  type 'v trie
  type 'v atom

  val fromIntTuples : {arity : int, tuples : int vector list} -> int_trie
  val fromIntTupleVec : {arity : int, tuples : int vector vector} -> int_trie
  val toIntTuples : int_trie -> int vector list
  val intTrieSize : int_trie -> int
  val intTrieArity : int_trie -> int
  val permuteInt : int list * int_trie -> int_trie
  val intAtom : int_trie * string list -> int_atom
  val wcojInt : {vars : string list, atoms : int_atom list} -> int_trie
  val wcojIntCount : {vars : string list, atoms : int_atom list} -> int

  val fromTuples : {arity : int, ord : 'v OrdHash.t, tuples : 'v vector list} -> 'v trie
  val toTuples : 'v trie -> 'v vector list
  val trieSize : 'v trie -> int
  val trieArity : 'v trie -> int
  val permute : int list * 'v trie -> 'v trie
  val atom : 'v trie * string list -> 'v atom
  val wcoj : {vars : string list, atoms : 'v atom list} -> 'v trie
  val wcojCount : {vars : string list, atoms : 'v atom list} -> int

  val wcojCols : {atoms : (string list * RelCol.col_data list) list,
                  varOrder : string list} -> RelCol.col_data list

  val wcojExec : {vars : string list,
                  atoms : {cols : RelCol.col_data list,
                           colVars : (string * string) list} list,
                  outCols : {name : string, atomIdx : int, srcCol : string} list}
                 -> RelCol.col_data list
end =
struct
  (* ---- CSR-Flat Unboxed Int Trie ---- *)

  datatype int_trie = IntTrie of {
    arity : int,
    size : int,
    levels : {keys : int vector, offsets : int vector} vector,
    permCache : (int list * int_trie) list ref
  }

  datatype int_atom = IntAtom of {
    trie : int_trie,
    vars : string list
  }

  fun cmpIntVec (a : int vector, b : int vector) : order =
    let
      val n = Vector.length a
      fun loop i =
        if i >= n then EQUAL
        else
          case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun buildIntTrieFromSortedUnique (arity : int, uniqArr : int vector array, n : int) : int_trie =
    if arity = 0 then
      IntTrie {
        arity = 0,
        size = if n > 0 then 1 else 0,
        levels = Vector.fromList [],
        permCache = ref []
      }
    else if n = 0 then
      IntTrie {
        arity = arity,
        size = 0,
        levels = Vector.tabulate (arity, fn _ => {keys = Vector.fromList [], offsets = Vector.fromList []}),
        permCache = ref []
      }
    else
      let
        val keysArr = Array.array (arity, Vector.fromList [] : int vector)
        val offsArr = Array.array (arity, Vector.fromList [] : int vector)
        val spansRef : (int * int) vector ref = ref (Vector.fromList [(0, n)])

        fun buildLevel d =
          if d >= arity then ()
          else
            let
              val spans = !spansRef
              val nParents = Vector.length spans
              val keysDyn = DynArray.new (Int.min (n, 64), 0)
              val nextSpansDyn = DynArray.new (if d = arity - 1 then 1 else Int.min (n, 64), (0, 0))
              val parentOffsets =
                if d = 0 then Array.array (0, 0)
                else Array.array (nParents + 1, 0)

              fun processParent p =
                if p >= nParents then ()
                else
                  let
                    val (lo, hi) = Vector.sub (spans, p)
                    val () =
                      if d > 0 then Array.update (parentOffsets, p, DynArray.length keysDyn)
                      else ()
                    fun scanRun start =
                      if start >= hi then ()
                      else
                        let
                          val keyVal = Vector.sub (Array.sub (uniqArr, start), d)
                          fun findEnd i =
                            if i >= hi then i
                            else if Vector.sub (Array.sub (uniqArr, i), d) = keyVal then findEnd (i + 1)
                            else i
                          val endIdx = findEnd (start + 1)
                        in
                          DynArray.push (keysDyn, keyVal);
                          if d < arity - 1 then DynArray.push (nextSpansDyn, (start, endIdx)) else ();
                          scanRun endIdx
                        end
                  in
                    scanRun lo;
                    processParent (p + 1)
                  end

              val () = processParent 0
              val () =
                if d > 0 then
                  (Array.update (parentOffsets, nParents, DynArray.length keysDyn);
                   Array.update (offsArr, d - 1, Array.vector parentOffsets))
                else ()
              val () = Array.update (keysArr, d, DynArray.toVector keysDyn)
              val () = spansRef := DynArray.toVector nextSpansDyn
            in
              buildLevel (d + 1)
            end

        val () = buildLevel 0
        val levels =
          Vector.tabulate (arity, fn d =>
            {keys = Array.sub (keysArr, d), offsets = Array.sub (offsArr, d)})
        val sz = Vector.length (Array.sub (keysArr, arity - 1))
      in
        IntTrie {arity = arity, size = sz, levels = levels, permCache = ref []}
      end

  fun fromIntTupleVec {arity : int, tuples : int vector vector} : int_trie =
    let
      val _ = if arity < 0 then raise Size else ()
      val m = Vector.length tuples
      val _ =
        Vector.app (fn t =>
          if Vector.length t <> arity then
            raise Fail "RelWcojCore.fromIntTuples: tuple arity mismatch"
          else ()) tuples
    in
      if arity = 0 then
        IntTrie {
          arity = 0,
          size = if m > 0 then 1 else 0,
          levels = Vector.fromList [],
          permCache = ref []
        }
      else if m = 0 then
        buildIntTrieFromSortedUnique (arity, Array.fromList [], 0)
      else
        let
          val arr = Array.tabulate (m, fn i => Vector.sub (tuples, i))
          val () = ArraySort.sort cmpIntVec arr
          val uniqDyn = DynArray.new (Int.min (m, 64), Array.sub (arr, 0))
          val () = DynArray.push (uniqDyn, Array.sub (arr, 0))
          fun dedup i =
            if i >= m then ()
            else
              let
                val cur = Array.sub (arr, i)
                val prev = DynArray.sub (uniqDyn, DynArray.length uniqDyn - 1)
              in
                if cmpIntVec (prev, cur) <> EQUAL then DynArray.push (uniqDyn, cur) else ();
                dedup (i + 1)
              end
          val () = dedup 1
          val uLen = DynArray.length uniqDyn
          val uniqArr = Array.tabulate (uLen, fn i => DynArray.sub (uniqDyn, i))
        in
          buildIntTrieFromSortedUnique (arity, uniqArr, uLen)
        end
    end

  fun fromIntTuples {arity : int, tuples : int vector list} : int_trie =
    fromIntTupleVec {arity = arity, tuples = Vector.fromList tuples}

  fun intTrieSize (IntTrie r) : int = #size r
  fun intTrieArity (IntTrie r) : int = #arity r

  fun toIntTuples (IntTrie r) : int vector list =
    let
      val arity = #arity r
      val sz = #size r
      val levels = #levels r
    in
      if sz = 0 then []
      else if arity = 0 then [Vector.fromList []]
      else
        let
          val buf = Array.array (arity, 0)
          val acc = ref ([] : int vector list)
          fun dfs (d, lo, hi) =
            let
              val {keys, offsets} = Vector.sub (levels, d)
            in
              if d = arity - 1 then
                let
                  fun leafLoop i =
                    if i >= hi then ()
                    else
                      (Array.update (buf, d, Vector.sub (keys, i));
                       acc := Array.vector buf :: !acc;
                       leafLoop (i + 1))
                in
                  leafLoop lo
                end
              else
                let
                  fun nodeLoop i =
                    if i >= hi then ()
                    else
                      let
                        val cLo = Vector.sub (offsets, i)
                        val cHi = Vector.sub (offsets, i + 1)
                      in
                        Array.update (buf, d, Vector.sub (keys, i));
                        dfs (d + 1, cLo, cHi);
                        nodeLoop (i + 1)
                      end
                in
                  nodeLoop lo
                end
            end
          val rootLen = Vector.length (#keys (Vector.sub (levels, 0)))
          val () = dfs (0, 0, rootLen)
        in
          List.rev (!acc)
        end
    end

  fun validatePerm (arity : int, perm : int list) : int vector =
    let
      val pVec = Vector.fromList perm
      val _ =
        if Vector.length pVec <> arity then
          raise Fail "RelWcojCore.permute: permutation length mismatch"
        else ()
      val seen = Array.array (arity, false)
      val () =
        Vector.app (fn idx =>
          if idx < 0 orelse idx >= arity orelse Array.sub (seen, idx) then
            raise Fail "RelWcojCore.permute: invalid permutation"
          else
            Array.update (seen, idx, true)) pVec
    in
      pVec
    end

  fun isIdentityPerm (pVec : int vector) : bool =
    let
      val n = Vector.length pVec
      fun loop i =
        if i >= n then true
        else if Vector.sub (pVec, i) = i then loop (i + 1)
        else false
    in
      loop 0
    end

  fun permuteInt (perm : int list, tr as IntTrie r) : int_trie =
    let
      val arity = #arity r
      val pVec = validatePerm (arity, perm)
    in
      if isIdentityPerm pVec orelse #size r = 0 then tr
      else
        case List.find (fn (p, _) => p = perm) (!(#permCache r)) of
          SOME (_, cached) => cached
        | NONE =>
            let
              val ts = toIntTuples tr
              val permTs =
                List.map (fn t => Vector.tabulate (arity, fn j => Vector.sub (t, Vector.sub (pVec, j)))) ts
              val res = fromIntTuples {arity = arity, tuples = permTs}
            in
              #permCache r := (perm, res) :: !(#permCache r);
              res
            end
    end

  fun intAtom (tr : int_trie, vars : string list) : int_atom =
    if List.length vars <> intTrieArity tr then
      raise Fail "RelWcojCore.intAtom: variable count does not match trie arity"
    else
      IntAtom {trie = tr, vars = vars}

  (* ---- Generic CSR-Flat Sorted Trie ---- *)

  datatype 'v trie = GenTrie of {
    arity : int,
    size : int,
    ord : 'v OrdHash.t,
    levels : {keys : 'v vector, offsets : int vector} vector,
    permCache : (int list * 'v trie) list ref
  }

  datatype 'v atom = GenAtom of {
    trie : 'v trie,
    vars : string list
  }

  fun cmpGenVec (cmp : 'v * 'v -> order) (a : 'v vector, b : 'v vector) : order =
    let
      val n = Vector.length a
      fun loop i =
        if i >= n then EQUAL
        else
          case cmp (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun buildGenTrieFromSortedUnique (arity : int, ord : 'v OrdHash.t, uniqArr : 'v vector array, n : int) : 'v trie =
    if arity = 0 then
      GenTrie {
        arity = 0,
        size = if n > 0 then 1 else 0,
        ord = ord,
        levels = Vector.fromList [],
        permCache = ref []
      }
    else if n = 0 then
      GenTrie {
        arity = arity,
        size = 0,
        ord = ord,
        levels = Vector.tabulate (arity, fn _ => {keys = Vector.fromList [], offsets = Vector.fromList []}),
        permCache = ref []
      }
    else
      let
        val cmp = #compare ord
        val sample = Vector.sub (Array.sub (uniqArr, 0), 0)
        val keysArr = Array.array (arity, Vector.fromList [] : 'v vector)
        val offsArr = Array.array (arity, Vector.fromList [] : int vector)
        val spansRef : (int * int) vector ref = ref (Vector.fromList [(0, n)])

        fun buildLevel d =
          if d >= arity then ()
          else
            let
              val spans = !spansRef
              val nParents = Vector.length spans
              val keysDyn = DynArray.new (Int.min (n, 64), sample)
              val nextSpansDyn = DynArray.new (if d = arity - 1 then 1 else Int.min (n, 64), (0, 0))
              val parentOffsets =
                if d = 0 then Array.array (0, 0)
                else Array.array (nParents + 1, 0)

              fun processParent p =
                if p >= nParents then ()
                else
                  let
                    val (lo, hi) = Vector.sub (spans, p)
                    val () =
                      if d > 0 then Array.update (parentOffsets, p, DynArray.length keysDyn)
                      else ()
                    fun scanRun start =
                      if start >= hi then ()
                      else
                        let
                          val keyVal = Vector.sub (Array.sub (uniqArr, start), d)
                          fun findEnd i =
                            if i >= hi then i
                            else if cmp (Vector.sub (Array.sub (uniqArr, i), d), keyVal) = EQUAL then findEnd (i + 1)
                            else i
                          val endIdx = findEnd (start + 1)
                        in
                          DynArray.push (keysDyn, keyVal);
                          if d < arity - 1 then DynArray.push (nextSpansDyn, (start, endIdx)) else ();
                          scanRun endIdx
                        end
                  in
                    scanRun lo;
                    processParent (p + 1)
                  end

              val () = processParent 0
              val () =
                if d > 0 then
                  (Array.update (parentOffsets, nParents, DynArray.length keysDyn);
                   Array.update (offsArr, d - 1, Array.vector parentOffsets))
                else ()
              val () = Array.update (keysArr, d, DynArray.toVector keysDyn)
              val () = spansRef := DynArray.toVector nextSpansDyn
            in
              buildLevel (d + 1)
            end

        val () = buildLevel 0
        val levels =
          Vector.tabulate (arity, fn d =>
            {keys = Array.sub (keysArr, d), offsets = Array.sub (offsArr, d)})
        val sz = Vector.length (Array.sub (keysArr, arity - 1))
      in
        GenTrie {arity = arity, size = sz, ord = ord, levels = levels, permCache = ref []}
      end

  fun fromTupleVec {arity : int, ord : 'v OrdHash.t, tuples : 'v vector vector} : 'v trie =
    let
      val _ = if arity < 0 then raise Size else ()
      val m = Vector.length tuples
      val _ =
        Vector.app (fn t =>
          if Vector.length t <> arity then
            raise Fail "RelWcojCore.fromTuples: tuple arity mismatch"
          else ()) tuples
    in
      if arity = 0 then
        GenTrie {
          arity = 0,
          size = if m > 0 then 1 else 0,
          ord = ord,
          levels = Vector.fromList [],
          permCache = ref []
        }
      else if m = 0 then
        buildGenTrieFromSortedUnique (arity, ord, Array.fromList [], 0)
      else
        let
          val cmpV = cmpGenVec (#compare ord)
          val arr = Array.tabulate (m, fn i => Vector.sub (tuples, i))
          val () = ArraySort.sort cmpV arr
          val uniqDyn = DynArray.new (Int.min (m, 64), Array.sub (arr, 0))
          val () = DynArray.push (uniqDyn, Array.sub (arr, 0))
          fun dedup i =
            if i >= m then ()
            else
              let
                val cur = Array.sub (arr, i)
                val prev = DynArray.sub (uniqDyn, DynArray.length uniqDyn - 1)
              in
                if cmpV (prev, cur) <> EQUAL then DynArray.push (uniqDyn, cur) else ();
                dedup (i + 1)
              end
          val () = dedup 1
          val uLen = DynArray.length uniqDyn
          val uniqArr = Array.tabulate (uLen, fn i => DynArray.sub (uniqDyn, i))
        in
          buildGenTrieFromSortedUnique (arity, ord, uniqArr, uLen)
        end
    end

  fun fromTuples {arity : int, ord : 'v OrdHash.t, tuples : 'v vector list} : 'v trie =
    fromTupleVec {arity = arity, ord = ord, tuples = Vector.fromList tuples}

  fun trieSize (GenTrie r) : int = #size r
  fun trieArity (GenTrie r) : int = #arity r

  fun toTuples (GenTrie r) : 'v vector list =
    let
      val arity = #arity r
      val sz = #size r
      val levels = #levels r
    in
      if sz = 0 then []
      else if arity = 0 then [Vector.fromList []]
      else
        let
          val sample = Vector.sub (#keys (Vector.sub (levels, 0)), 0)
          val buf = Array.array (arity, sample)
          val acc = ref ([] : 'v vector list)
          fun dfs (d, lo, hi) =
            let
              val {keys, offsets} = Vector.sub (levels, d)
            in
              if d = arity - 1 then
                let
                  fun leafLoop i =
                    if i >= hi then ()
                    else
                      (Array.update (buf, d, Vector.sub (keys, i));
                       acc := Array.vector buf :: !acc;
                       leafLoop (i + 1))
                in
                  leafLoop lo
                end
              else
                let
                  fun nodeLoop i =
                    if i >= hi then ()
                    else
                      let
                        val cLo = Vector.sub (offsets, i)
                        val cHi = Vector.sub (offsets, i + 1)
                      in
                        Array.update (buf, d, Vector.sub (keys, i));
                        dfs (d + 1, cLo, cHi);
                        nodeLoop (i + 1)
                      end
                in
                  nodeLoop lo
                end
            end
          val rootLen = Vector.length (#keys (Vector.sub (levels, 0)))
          val () = dfs (0, 0, rootLen)
        in
          List.rev (!acc)
        end
    end

  fun permute (perm : int list, tr as GenTrie r) : 'v trie =
    let
      val arity = #arity r
      val pVec = validatePerm (arity, perm)
    in
      if isIdentityPerm pVec orelse #size r = 0 then tr
      else
        case List.find (fn (p, _) => p = perm) (!(#permCache r)) of
          SOME (_, cached) => cached
        | NONE =>
            let
              val ts = toTuples tr
              val permTs =
                List.map (fn t => Vector.tabulate (arity, fn j => Vector.sub (t, Vector.sub (pVec, j)))) ts
              val res = fromTuples {arity = arity, ord = #ord r, tuples = permTs}
            in
              #permCache r := (perm, res) :: !(#permCache r);
              res
            end
    end

  fun atom (tr : 'v trie, vars : string list) : 'v atom =
    if List.length vars <> trieArity tr then
      raise Fail "RelWcojCore.atom: variable count does not match trie arity"
    else
      GenAtom {trie = tr, vars = vars}

  (* ---- Shared Variable-Order & Atom Normalization Helpers ---- *)

  fun buildVarRankTable (vars : string list) : int StringTable.table * string vector =
    let
      val vVec = Vector.fromList vars
      val tbl = StringTable.new (Vector.length vVec * 2 + 4)
      val () =
        Vector.appi (fn (i, v) =>
          case StringTable.find (tbl, v) of
            SOME _ => raise Fail ("RelWcojCore.wcoj: duplicate variable '" ^ v ^ "' in varOrder")
          | NONE => StringTable.insert (tbl, v, i)) vVec
    in
      (tbl, vVec)
    end

  (* Returns (needsFilterOrProj, uniqueRanksInOrder, permIfOnlyReorder, eqGroups, projIdxs) *)
  fun analyzeAtomVars (rankTbl : int StringTable.table, atomVars : string list) =
    let
      val aVec = Vector.fromList atomVars
      val ar = Vector.length aVec
      val byRank = DynArray.new (ar, (0, 0))
      val droppedTbl : int list StringTable.table = StringTable.new (Int.max (4, ar * 2))
      val droppedOrder = ref ([] : string list)
      val () =
        Vector.appi (fn (pos, v) =>
          case StringTable.find (rankTbl, v) of
            SOME rk => DynArray.push (byRank, (rk, pos))
          | NONE =>
              (case StringTable.find (droppedTbl, v) of
                 NONE =>
                   (StringTable.insert (droppedTbl, v, [pos]);
                    droppedOrder := v :: !droppedOrder)
               | SOME ps =>
                   StringTable.insert (droppedTbl, v, pos :: ps))) aVec
      val keptCount = DynArray.length byRank
      val keptArr = Array.tabulate (keptCount, fn i => DynArray.sub (byRank, i))
      val () =
        ArraySort.sort (fn ((r1, p1), (r2, p2)) =>
          case Int.compare (r1, r2) of
            EQUAL => Int.compare (p1, p2)
          | ord => ord) keptArr

      val hasDropped = keptCount < ar
      val hasDup = ref false
      val isSortedPos = ref true
      val prevPos = ref ~1
      val uniqRanks = DynArray.new (keptCount, 0)
      val uniqPos = DynArray.new (keptCount, 0)
      val eqGroups : int list list ref = ref []

      val () =
        List.app (fn v =>
          case StringTable.find (droppedTbl, v) of
            SOME (ps as _ :: _ :: _) =>
              (hasDup := true;
               eqGroups := List.rev ps :: !eqGroups)
          | _ => ()) (!droppedOrder)

      fun collectGroups i =
        if i >= keptCount then ()
        else
          let
            val (rk, pos0) = Array.sub (keptArr, i)
            fun findEnd j =
              if j >= keptCount then j
              else if #1 (Array.sub (keptArr, j)) = rk then findEnd (j + 1)
              else j
            val jEnd = findEnd (i + 1)
          in
            DynArray.push (uniqRanks, rk);
            DynArray.push (uniqPos, pos0);
            if pos0 < !prevPos then isSortedPos := false else ();
            prevPos := pos0;
            if jEnd - i > 1 then
              (hasDup := true;
               eqGroups := List.tabulate (jEnd - i, fn k => #2 (Array.sub (keptArr, i + k))) :: !eqGroups)
            else ();
            collectGroups jEnd
          end
      val () = collectGroups 0
    in
      {
        hasDropped = hasDropped,
        hasDup = !hasDup,
        isSortedPos = !isSortedPos,
        uniqRanks = DynArray.toVector uniqRanks,
        uniqPos = DynArray.toVector uniqPos,
        eqGroups = !eqGroups
      }
    end

  (* ---- Veldhuizen Leapfrog Triejoin on IntTrie ---- *)

  fun gallopSeekInt (keys : int vector, pos : int, hi : int, target : int) : int =
    if pos >= hi then hi
    else if Vector.sub (keys, pos) >= target then pos
    else
      let
        fun exp (step, prev) =
          let val nxt = prev + step
          in
            if nxt >= hi then (prev, hi)
            else if Vector.sub (keys, nxt) >= target then (prev, nxt + 1)
            else exp (step * 2, nxt)
          end
        val (l0, r0) = exp (1, pos)
        fun bsearch (l, r) =
          if l >= r then l
          else
            let val mid = l + (r - l) div 2
            in
              if Vector.sub (keys, mid) < target then bsearch (mid + 1, r)
              else bsearch (l, mid)
            end
      in
        bsearch (l0 + 1, r0)
      end

  fun normalizeIntAtom (rankTbl : int StringTable.table) (IntAtom {trie, vars}) =
    let
      val info = analyzeAtomVars (rankTbl, vars)
    in
      if intTrieSize trie = 0 then
        (trie, #uniqRanks info)
      else if not (#hasDropped info) andalso not (#hasDup info) then
        let
          val perm = Vector.foldr (op ::) [] (#uniqPos info)
        in
          (permuteInt (perm, trie), #uniqRanks info)
        end
      else
        let
          val ts = toIntTuples trie
          val eqGroups = #eqGroups info
          val uniqPos = #uniqPos info
          val outArity = Vector.length uniqPos
          fun checkEq t =
            List.all (fn grp =>
              case grp of
                [] => true
              | p0 :: ps =>
                  let val v0 = Vector.sub (t, p0)
                  in List.all (fn p => Vector.sub (t, p) = v0) ps end) eqGroups
          val filtered =
            List.foldr (fn (t, acc) =>
              if checkEq t then
                Vector.tabulate (outArity, fn j => Vector.sub (t, Vector.sub (uniqPos, j))) :: acc
              else acc) [] ts
        in
          (fromIntTuples {arity = outArity, tuples = filtered}, #uniqRanks info)
        end
    end

  fun runWcojInt (vars : string list, atoms : int_atom list, onMatch : int array * int array -> unit) : unit =
    let
      val (rankTbl, varVec) = buildVarRankTable vars
      val nVars = Vector.length varVec
      val normAtoms = List.map (normalizeIntAtom rankTbl) atoms
      val anyEmpty = List.exists (fn (tr, _) => intTrieSize tr = 0) normAtoms
    in
      if anyEmpty then ()
      else if nVars = 0 then
        (if List.null normAtoms then () else ();
         onMatch (Array.array (0, 0), Array.array (0, 0)))
      else
        let
          val nAtoms = List.length normAtoms
          val atomVec = Vector.fromList normAtoms
          val covered = Array.array (nVars, false)
          val () =
            Vector.app (fn (_, rks) =>
              Vector.app (fn rk => Array.update (covered, rk, true)) rks) atomVec
          val () =
            Array.appi (fn (rk, b) =>
              if not b then
                raise Fail ("RelWcojCore.wcoj: variable '" ^ Vector.sub (varVec, rk) ^ "' appears in no atom")
              else ()) covered

          val loArr = Array.array (nAtoms, 0)
          val hiArr = Array.tabulate (nAtoms, fn i =>
            let
              val (IntTrie tr, _) = Vector.sub (atomVec, i)
            in
              if #arity tr = 0 then 1
              else Vector.length (#keys (Vector.sub (#levels tr, 0)))
            end)
          val lvlArr = Array.array (nAtoms, 0)
          val leafArr = Array.array (nAtoms, 0)
          val tupleBuf = Array.array (nVars, 0)

          val atomsAtDepth =
            Vector.tabulate (nVars, fn d =>
              let
                val dyn = DynArray.new (4, 0)
                fun collect i =
                  if i >= nAtoms then ()
                  else
                    let val (_, rks) = Vector.sub (atomVec, i)
                    in
                      if Vector.exists (fn r => r = d) rks then DynArray.push (dyn, i) else ();
                      collect (i + 1)
                    end
                val () = collect 0
              in
                DynArray.toVector dyn
              end)

          fun descendAtom (aIdx, pos) =
            let
              val (IntTrie tr, _) = Vector.sub (atomVec, aIdx)
              val lvl = Array.sub (lvlArr, aIdx)
              val ar = #arity tr
            in
              if lvl + 1 >= ar then
                (Array.update (leafArr, aIdx, pos);
                 Array.update (lvlArr, aIdx, ar))
              else
                let
                  val offs = #offsets (Vector.sub (#levels tr, lvl))
                in
                  Array.update (loArr, aIdx, Vector.sub (offs, pos));
                  Array.update (hiArr, aIdx, Vector.sub (offs, pos + 1));
                  Array.update (lvlArr, aIdx, lvl + 1)
                end
            end

          fun dfs d =
            if d >= nVars then
              onMatch (tupleBuf, leafArr)
            else
              let
                val parts = Vector.sub (atomsAtDepth, d)
                val k = Vector.length parts
              in
                if k = 1 then
                  let
                    val a = Vector.sub (parts, 0)
                    val (IntTrie tr, _) = Vector.sub (atomVec, a)
                    val lvl = Array.sub (lvlArr, a)
                    val keys = #keys (Vector.sub (#levels tr, lvl))
                    val savedLo = Array.sub (loArr, a)
                    val savedHi = Array.sub (hiArr, a)
                    fun loop pos =
                      if pos >= savedHi then ()
                      else
                        (Array.update (tupleBuf, d, Vector.sub (keys, pos));
                         descendAtom (a, pos);
                         dfs (d + 1);
                         Array.update (loArr, a, savedLo);
                         Array.update (hiArr, a, savedHi);
                         Array.update (lvlArr, a, lvl);
                         loop (pos + 1))
                  in
                    loop savedLo
                  end
                else
                  let
                    val saved =
                      Vector.tabulate (k, fn j =>
                        let
                          val a = Vector.sub (parts, j)
                          val (IntTrie tr, _) = Vector.sub (atomVec, a)
                          val lvl = Array.sub (lvlArr, a)
                          val keys = #keys (Vector.sub (#levels tr, lvl))
                          val lo = Array.sub (loArr, a)
                          val hi = Array.sub (hiArr, a)
                        in
                          (a, lvl, keys, lo, hi)
                        end)
                    val emptySpan = Vector.exists (fn (_, _, _, lo, hi) => lo >= hi) saved
                  in
                    if emptySpan then ()
                    else
                      let
                        (* leapfrogInit: sort participating iterators by initial key *)
                        val itArr =
                          Array.tabulate (k, fn j =>
                            let val (a, lvl, keys, lo, hi) = Vector.sub (saved, j)
                            in (a, lvl, keys, lo, hi, ref lo) end)
                        val () =
                          ArraySort.sort (fn ((_, _, k1, _, _, p1), (_, _, k2, _, _, p2)) =>
                            Int.compare (Vector.sub (k1, !p1), Vector.sub (k2, !p2))) itArr

                        fun keyAt idx =
                          let val (_, _, keys, _, _, posR) = Array.sub (itArr, idx)
                          in Vector.sub (keys, !posR) end

                        (* leapfrogSearch + leapfrogNext *)
                        fun search (p, xPrime) =
                          let
                            val x = keyAt p
                          in
                            if x = xPrime then
                              let
                                fun descendAll j =
                                  if j >= k then ()
                                  else
                                    let val (a, _, _, _, _, posR) = Array.sub (itArr, j)
                                    in descendAtom (a, !posR); descendAll (j + 1) end
                                fun restoreAll j =
                                  if j >= k then ()
                                  else
                                    let val (a, lvl, _, lo, hi, _) = Array.sub (itArr, j)
                                    in
                                      Array.update (loArr, a, lo);
                                      Array.update (hiArr, a, hi);
                                      Array.update (lvlArr, a, lvl);
                                      restoreAll (j + 1)
                                    end
                                val () = Array.update (tupleBuf, d, x)
                                val () = descendAll 0
                                val () = dfs (d + 1)
                                val () = restoreAll 0
                                (* leapfrogNext *)
                                val (_, _, _, _, hiP, posP) = Array.sub (itArr, p)
                                val nxtPos = !posP + 1
                              in
                                if nxtPos >= hiP then ()
                                else
                                  (posP := nxtPos;
                                   search ((p + 1) mod k, Vector.sub (#3 (Array.sub (itArr, p)), nxtPos)))
                              end
                            else
                              let
                                val (_, _, keysP, _, hiP, posP) = Array.sub (itArr, p)
                                val newPos = gallopSeekInt (keysP, !posP + 1, hiP, xPrime)
                              in
                                if newPos >= hiP then ()
                                else
                                  (posP := newPos;
                                   search ((p + 1) mod k, Vector.sub (keysP, newPos)))
                              end
                          end
                      in
                        search (0, keyAt (k - 1))
                      end
                  end
              end
        in
          dfs 0
        end
    end

  fun wcojIntCount {vars : string list, atoms : int_atom list} : int =
    let
      val cnt = ref 0
      val () = runWcojInt (vars, atoms, fn _ => cnt := !cnt + 1)
    in
      !cnt
    end

  fun wcojInt {vars : string list, atoms : int_atom list} : int_trie =
    let
      val nVars = List.length vars
      val dyn = DynArray.new (64, Vector.fromList [])
      val () = runWcojInt (vars, atoms, fn (buf, _) => DynArray.push (dyn, Array.vector buf))
    in
      fromIntTupleVec {arity = nVars, tuples = DynArray.toVector dyn}
    end

  (* ---- Veldhuizen Leapfrog Triejoin on Generic 'v Trie ---- *)

  fun gallopSeekGen (cmp : 'v * 'v -> order) (keys : 'v vector, pos : int, hi : int, target : 'v) : int =
    if pos >= hi then hi
    else if cmp (Vector.sub (keys, pos), target) <> LESS then pos
    else
      let
        fun exp (step, prev) =
          let val nxt = prev + step
          in
            if nxt >= hi then (prev, hi)
            else if cmp (Vector.sub (keys, nxt), target) <> LESS then (prev, nxt + 1)
            else exp (step * 2, nxt)
          end
        val (l0, r0) = exp (1, pos)
        fun bsearch (l, r) =
          if l >= r then l
          else
            let val mid = l + (r - l) div 2
            in
              if cmp (Vector.sub (keys, mid), target) = LESS then bsearch (mid + 1, r)
              else bsearch (l, mid)
            end
      in
        bsearch (l0 + 1, r0)
      end

  fun normalizeGenAtom (rankTbl : int StringTable.table) (GenAtom {trie as GenTrie tr, vars}) =
    let
      val info = analyzeAtomVars (rankTbl, vars)
    in
      if #size tr = 0 then
        (trie, #uniqRanks info)
      else if not (#hasDropped info) andalso not (#hasDup info) then
        let
          val perm = Vector.foldr (op ::) [] (#uniqPos info)
        in
          (permute (perm, trie), #uniqRanks info)
        end
      else
        let
          val ord = #ord tr
          val cmp = #compare ord
          val ts = toTuples trie
          val eqGroups = #eqGroups info
          val uniqPos = #uniqPos info
          val outArity = Vector.length uniqPos
          fun checkEq t =
            List.all (fn grp =>
              case grp of
                [] => true
              | p0 :: ps =>
                  let val v0 = Vector.sub (t, p0)
                  in List.all (fn p => cmp (Vector.sub (t, p), v0) = EQUAL) ps end) eqGroups
          val filtered =
            List.foldr (fn (t, acc) =>
              if checkEq t then
                Vector.tabulate (outArity, fn j => Vector.sub (t, Vector.sub (uniqPos, j))) :: acc
              else acc) [] ts
        in
          (fromTuples {arity = outArity, ord = ord, tuples = filtered}, #uniqRanks info)
        end
    end

  fun pickOrd (atoms : 'v atom list) : 'v OrdHash.t =
    case atoms of
      [] => raise Fail "RelWcojCore.wcoj: empty atom list requires at least one atom for OrdHash"
    | GenAtom {trie = GenTrie r, ...} :: _ => #ord r

  fun runWcojGen (vars : string list, atoms : 'v atom list, onMatch : 'v array * int array -> unit) : unit =
    let
      val (rankTbl, varVec) = buildVarRankTable vars
      val nVars = Vector.length varVec
      val normAtoms = List.map (normalizeGenAtom rankTbl) atoms
      val anyEmpty = List.exists (fn (tr, _) => trieSize tr = 0) normAtoms
    in
      if anyEmpty then ()
      else if nVars = 0 then
        onMatch (Array.fromList [], Array.array (0, 0))
      else
        let
          val ord = pickOrd atoms
          val cmp = #compare ord
          val nAtoms = List.length normAtoms
          val atomVec = Vector.fromList normAtoms
          val covered = Array.array (nVars, false)
          val () =
            Vector.app (fn (_, rks) =>
              Vector.app (fn rk => Array.update (covered, rk, true)) rks) atomVec
          val () =
            Array.appi (fn (rk, b) =>
              if not b then
                raise Fail ("RelWcojCore.wcoj: variable '" ^ Vector.sub (varVec, rk) ^ "' appears in no atom")
              else ()) covered

          fun findSample () =
            let
              fun go i =
                if i >= nAtoms then raise Fail "RelWcojCore.wcoj: internal empty sample"
                else
                  let val (GenTrie tr, _) = Vector.sub (atomVec, i)
                  in
                    if #arity tr > 0 andalso #size tr > 0 then
                      Vector.sub (#keys (Vector.sub (#levels tr, 0)), 0)
                    else go (i + 1)
                  end
            in
              go 0
            end

          val sample = findSample ()
          val loArr = Array.array (nAtoms, 0)
          val hiArr = Array.tabulate (nAtoms, fn i =>
            let
              val (GenTrie tr, _) = Vector.sub (atomVec, i)
            in
              if #arity tr = 0 then 1
              else Vector.length (#keys (Vector.sub (#levels tr, 0)))
            end)
          val lvlArr = Array.array (nAtoms, 0)
          val leafArr = Array.array (nAtoms, 0)
          val tupleBuf = Array.array (nVars, sample)

          val atomsAtDepth =
            Vector.tabulate (nVars, fn d =>
              let
                val dyn = DynArray.new (4, 0)
                fun collect i =
                  if i >= nAtoms then ()
                  else
                    let val (_, rks) = Vector.sub (atomVec, i)
                    in
                      if Vector.exists (fn r => r = d) rks then DynArray.push (dyn, i) else ();
                      collect (i + 1)
                    end
                val () = collect 0
              in
                DynArray.toVector dyn
              end)

          fun descendAtom (aIdx, pos) =
            let
              val (GenTrie tr, _) = Vector.sub (atomVec, aIdx)
              val lvl = Array.sub (lvlArr, aIdx)
              val ar = #arity tr
            in
              if lvl + 1 >= ar then
                (Array.update (leafArr, aIdx, pos);
                 Array.update (lvlArr, aIdx, ar))
              else
                let
                  val offs = #offsets (Vector.sub (#levels tr, lvl))
                in
                  Array.update (loArr, aIdx, Vector.sub (offs, pos));
                  Array.update (hiArr, aIdx, Vector.sub (offs, pos + 1));
                  Array.update (lvlArr, aIdx, lvl + 1)
                end
            end

          fun dfs d =
            if d >= nVars then
              onMatch (tupleBuf, leafArr)
            else
              let
                val parts = Vector.sub (atomsAtDepth, d)
                val k = Vector.length parts
              in
                if k = 1 then
                  let
                    val a = Vector.sub (parts, 0)
                    val (GenTrie tr, _) = Vector.sub (atomVec, a)
                    val lvl = Array.sub (lvlArr, a)
                    val keys = #keys (Vector.sub (#levels tr, lvl))
                    val savedLo = Array.sub (loArr, a)
                    val savedHi = Array.sub (hiArr, a)
                    fun loop pos =
                      if pos >= savedHi then ()
                      else
                        (Array.update (tupleBuf, d, Vector.sub (keys, pos));
                         descendAtom (a, pos);
                         dfs (d + 1);
                         Array.update (loArr, a, savedLo);
                         Array.update (hiArr, a, savedHi);
                         Array.update (lvlArr, a, lvl);
                         loop (pos + 1))
                  in
                    loop savedLo
                  end
                else
                  let
                    val saved =
                      Vector.tabulate (k, fn j =>
                        let
                          val a = Vector.sub (parts, j)
                          val (GenTrie tr, _) = Vector.sub (atomVec, a)
                          val lvl = Array.sub (lvlArr, a)
                          val keys = #keys (Vector.sub (#levels tr, lvl))
                          val lo = Array.sub (loArr, a)
                          val hi = Array.sub (hiArr, a)
                        in
                          (a, lvl, keys, lo, hi)
                        end)
                    val emptySpan = Vector.exists (fn (_, _, _, lo, hi) => lo >= hi) saved
                  in
                    if emptySpan then ()
                    else
                      let
                        val itArr =
                          Array.tabulate (k, fn j =>
                            let val (a, lvl, keys, lo, hi) = Vector.sub (saved, j)
                            in (a, lvl, keys, lo, hi, ref lo) end)
                        val () =
                          ArraySort.sort (fn ((_, _, k1, _, _, p1), (_, _, k2, _, _, p2)) =>
                            cmp (Vector.sub (k1, !p1), Vector.sub (k2, !p2))) itArr

                        fun keyAt idx =
                          let val (_, _, keys, _, _, posR) = Array.sub (itArr, idx)
                          in Vector.sub (keys, !posR) end

                        fun search (p, xPrime) =
                          let
                            val x = keyAt p
                          in
                            if cmp (x, xPrime) = EQUAL then
                              let
                                fun descendAll j =
                                  if j >= k then ()
                                  else
                                    let val (a, _, _, _, _, posR) = Array.sub (itArr, j)
                                    in descendAtom (a, !posR); descendAll (j + 1) end
                                fun restoreAll j =
                                  if j >= k then ()
                                  else
                                    let val (a, lvl, _, lo, hi, _) = Array.sub (itArr, j)
                                    in
                                      Array.update (loArr, a, lo);
                                      Array.update (hiArr, a, hi);
                                      Array.update (lvlArr, a, lvl);
                                      restoreAll (j + 1)
                                    end
                                val () = Array.update (tupleBuf, d, x)
                                val () = descendAll 0
                                val () = dfs (d + 1)
                                val () = restoreAll 0
                                val (_, _, keysP, _, hiP, posP) = Array.sub (itArr, p)
                                val nxtPos = !posP + 1
                              in
                                if nxtPos >= hiP then ()
                                else
                                  (posP := nxtPos;
                                   search ((p + 1) mod k, Vector.sub (keysP, nxtPos)))
                              end
                            else
                              let
                                val (_, _, keysP, _, hiP, posP) = Array.sub (itArr, p)
                                val newPos = gallopSeekGen cmp (keysP, !posP + 1, hiP, xPrime)
                              in
                                if newPos >= hiP then ()
                                else
                                  (posP := newPos;
                                   search ((p + 1) mod k, Vector.sub (keysP, newPos)))
                              end
                          end
                      in
                        search (0, keyAt (k - 1))
                      end
                  end
              end
        in
          dfs 0
        end
    end

  fun wcojCount {vars : string list, atoms : 'v atom list} : int =
    let
      val cnt = ref 0
      val () = runWcojGen (vars, atoms, fn _ => cnt := !cnt + 1)
    in
      !cnt
    end

  fun wcoj {vars : string list, atoms : 'v atom list} : 'v trie =
    let
      val ord = pickOrd atoms
      val nVars = List.length vars
      val dyn = DynArray.new (64, Vector.fromList [])
      val () = runWcojGen (vars, atoms, fn (buf, _) => DynArray.push (dyn, Array.vector buf))
    in
      fromTupleVec {arity = nVars, ord = ord, tuples = DynArray.toVector dyn}
    end

  (* ---- Columnar WCOJ Execution (CSR IntTrie Fast Path + Generic Key Fallback) ---- *)

  fun extractIntOrDateRaw (d : RelCol.col_data) : int vector option =
    case #repr (RelColInternal.inspect d) of
      RelColInternal.RInt v => SOME v
    | RelColInternal.RDate v => SOME v
    | _ => NONE

  fun isIntOrDateKind (k : RelCol.col_kind) : bool =
    case k of
      RelCol.KInt => true
    | RelCol.KDate => true
    | _ => false

  fun wcojExec {vars : string list,
                atoms : {cols : RelCol.col_data list,
                         colVars : (string * string) list} list,
                outCols : {name : string, atomIdx : int, srcCol : string} list}
               : RelCol.col_data list =
    let
      val (rankTbl, varVec) = buildVarRankTable vars
      val nVars = Vector.length varVec
      val nAtoms = List.length atoms
      val atomArr = Vector.fromList atoms

      (* Lookup table from column name -> col_data per atom *)
      val atomColTables =
        Vector.tabulate (nAtoms, fn i =>
          let
            val {cols, ...} = Vector.sub (atomArr, i)
            val tbl = StringTable.new (List.length cols * 2 + 4)
            val () = List.app (fn c => StringTable.insert (tbl, RelCol.dataName c, c)) cols
          in
            tbl
          end)

      fun atomRowCount i =
        case #cols (Vector.sub (atomArr, i)) of
          [] => 0
        | c :: _ => RelCol.dataLen c

      (* Map each atom's colVars to var ranks and check types *)
      val varPrismIds = Array.array (nVars, NONE : int option)
      val allIntOrDate = ref true

      val atomJoinSpecs =
        Vector.tabulate (nAtoms, fn i =>
          let
            val {colVars, ...} = Vector.sub (atomArr, i)
            val tbl = Vector.sub (atomColTables, i)
            val dummyCol = RelColInternal.makeAllNull (RelCol.any (RelCol.int ""), 0)
            val byRank = DynArray.new (Int.max (1, List.length colVars), (0, dummyCol))
            val () =
              List.app (fn (colName, varName) =>
                let
                  val colD =
                    case StringTable.find (tbl, colName) of
                      SOME c => c
                    | NONE => raise Fail ("RelWcojCore.wcojExec: missing column '" ^ colName ^ "'")
                  val rk =
                    case StringTable.find (rankTbl, varName) of
                      SOME r => r
                    | NONE => raise Fail ("RelWcojCore.wcojExec: unknown variable '" ^ varName ^ "'")
                  val pid = RelColInternal.dataPrismId colD
                  val () =
                    case Array.sub (varPrismIds, rk) of
                      NONE => Array.update (varPrismIds, rk, SOME pid)
                    | SOME p0 =>
                        if p0 <> pid then
                          raise RelCol.TypeMismatch ("RelWcojCore: variable '" ^ varName ^ "' type mismatch across atoms")
                        else ()
                  val () =
                    if isIntOrDateKind (RelCol.dataKind colD) then ()
                    else allIntOrDate := false
                in
                  DynArray.push (byRank, (rk, colD))
                end) colVars
            val arr = Array.tabulate (DynArray.length byRank, fn k => DynArray.sub (byRank, k))
            val () = ArraySort.sort (fn ((r1, _), (r2, _)) => Int.compare (r1, r2)) arr
            (* Separate unique join cols vs duplicate var assertions inside same atom *)
            val uniqColsDyn = DynArray.new (Int.max (1, Array.length arr), (0, dummyCol))
            val eqPairs = ref ([] : (RelCol.col_data * RelCol.col_data) list)
            fun groupRanks j =
              if j >= Array.length arr then ()
              else
                let
                  val (rk0, c0) = Array.sub (arr, j)
                  fun findEnd k =
                    if k >= Array.length arr then k
                    else if #1 (Array.sub (arr, k)) = rk0 then
                      (eqPairs := (c0, #2 (Array.sub (arr, k))) :: !eqPairs;
                       findEnd (k + 1))
                    else k
                  val kEnd = findEnd (j + 1)
                in
                  DynArray.push (uniqColsDyn, (rk0, c0));
                  groupRanks kEnd
                end
            val () = if Array.length arr > 0 then groupRanks 0 else ()
          in
            {
              joinCols = DynArray.toVector uniqColsDyn,
              eqPairs = !eqPairs
            }
          end)

      (* Verify every var in vars is covered by at least one atom *)
      val () =
        Array.appi (fn (rk, opt) =>
          case opt of
            NONE => raise Fail ("RelWcojCore.wcojExec: variable '" ^ Vector.sub (varVec, rk) ^ "' appears in no atom")
          | SOME _ => ()) varPrismIds

      fun gatherOutputs (pickIdxs : int vector vector) : RelCol.col_data list =
        List.map (fn {name, atomIdx, srcCol} =>
          let
            val tbl = Vector.sub (atomColTables, atomIdx)
            val d =
              case StringTable.find (tbl, srcCol) of
                SOME c => c
              | NONE => raise Fail ("RelWcojCore.wcojExec: missing output column '" ^ srcCol ^ "'")
          in
            RelColInternal.renameData (RelColInternal.gather (d, Vector.sub (pickIdxs, atomIdx)), name)
          end) outCols

      fun emptyOutputs () : RelCol.col_data list =
        gatherOutputs (Vector.tabulate (nAtoms, fn _ => Vector.fromList []))

      (* Filter valid non-null rows per atom satisfying self-equalities *)
      fun validRowsForAtom i =
        let
          val nr = atomRowCount i
          val {joinCols, eqPairs} = Vector.sub (atomJoinSpecs, i)
          val jCols = Vector.map #2 joinCols
          val anyAllNull = Vector.exists (fn c => RelCol.nullCount c = nr) jCols
        in
          if nr = 0 orelse anyAllNull then
            Vector.fromList []
          else
            let
              val noNulls = Vector.all (fn c => RelCol.nullCount c = 0) jCols
              val noEqPairs = List.null eqPairs
            in
              if noNulls andalso noEqPairs then
                Vector.tabulate (nr, fn r => r)
              else
                let
                  val dyn = DynArray.new (Int.min (nr, 64), 0)
                  fun rowOk r =
                    Vector.all (fn c => not (RelCol.isNullAt (c, r))) jCols
                    andalso List.all (fn (c1, c2) => RelColInternal.equalAt2v (c1, r, c2, r)) eqPairs
                  fun loop r =
                    if r >= nr then ()
                    else
                      (if rowOk r then DynArray.push (dyn, r) else ();
                       loop (r + 1))
                  val () = loop 0
                in
                  DynArray.toVector dyn
                end
            end
        end

      val validRowsPerAtom = Vector.tabulate (nAtoms, validRowsForAtom)
      val anyZeroValid = Vector.exists (fn v => Vector.length v = 0) validRowsPerAtom
    in
      if anyZeroValid then
        emptyOutputs ()
      else if nVars = 0 then
        (* Cartesian product of all atoms *)
        let
          val pickDyns = Vector.tabulate (nAtoms, fn _ => DynArray.new (16, 0))
          val curRow = Array.array (nAtoms, 0)
          fun cart i =
            if i >= nAtoms then
              Vector.appi (fn (a, d) => DynArray.push (d, Array.sub (curRow, a))) pickDyns
            else
              let
                val vr = Vector.sub (validRowsPerAtom, i)
                val len = Vector.length vr
                fun loop j =
                  if j >= len then ()
                  else (Array.update (curRow, i, Vector.sub (vr, j)); cart (i + 1); loop (j + 1))
              in
                loop 0
              end
          val () = cart 0
        in
          gatherOutputs (Vector.map DynArray.toVector pickDyns)
        end
      else if !allIntOrDate then
        (* ---- Fast Path: Unboxed CSR IntTrie ---- *)
        let
          val builtAtoms =
            Vector.tabulate (nAtoms, fn i =>
              let
                val {joinCols, ...} = Vector.sub (atomJoinSpecs, i)
                val ar = Vector.length joinCols
                val rks = Vector.map #1 joinCols
                val rawVecs =
                  Vector.map (fn (_, c) =>
                    case extractIntOrDateRaw c of
                      SOME v => v
                    | NONE => raise Fail "RelWcojCore: expected int/date raw vector") joinCols
                val valid = Vector.sub (validRowsPerAtom, i)
                val m = Vector.length valid
                val rowArr = Array.tabulate (m, fn k => Vector.sub (valid, k))
                fun cmpRow (r1, r2) =
                  let
                    fun go d =
                      if d >= ar then EQUAL
                      else
                        let val rv = Vector.sub (rawVecs, d)
                        in
                          case Int.compare (Vector.sub (rv, r1), Vector.sub (rv, r2)) of
                            EQUAL => go (d + 1)
                          | ord => ord
                        end
                  in
                    go 0
                  end
                val () = if ar > 0 then ArraySort.sort cmpRow rowArr else ()
                val sortedRows = Array.vector rowArr
              in
                if ar = 0 then
                  {
                    trie = IntTrie {arity = 0, size = 1, levels = Vector.fromList [], permCache = ref []},
                    ranks = rks,
                    sortedRows = sortedRows,
                    leafStart = Vector.fromList [0],
                    leafLen = Vector.fromList [m]
                  }
                else
                  let
                    val uniqTuplesDyn = DynArray.new (Int.min (m, 64), Vector.fromList [])
                    val leafStartDyn = DynArray.new (Int.min (m, 64), 0)
                    val leafLenDyn = DynArray.new (Int.min (m, 64), 0)
                    fun scan start =
                      if start >= m then ()
                      else
                        let
                          val r0 = Vector.sub (sortedRows, start)
                          fun findEnd j =
                            if j >= m then j
                            else if cmpRow (r0, Vector.sub (sortedRows, j)) = EQUAL then findEnd (j + 1)
                            else j
                          val endIdx = findEnd (start + 1)
                          val tup = Vector.tabulate (ar, fn d => Vector.sub (Vector.sub (rawVecs, d), r0))
                        in
                          DynArray.push (uniqTuplesDyn, tup);
                          DynArray.push (leafStartDyn, start);
                          DynArray.push (leafLenDyn, endIdx - start);
                          scan endIdx
                        end
                    val () = scan 0
                    val uLen = DynArray.length uniqTuplesDyn
                    val uniqArr = Array.tabulate (uLen, fn k => DynArray.sub (uniqTuplesDyn, k))
                    val tr = buildIntTrieFromSortedUnique (ar, uniqArr, uLen)
                  in
                    {
                      trie = tr,
                      ranks = rks,
                      sortedRows = sortedRows,
                      leafStart = DynArray.toVector leafStartDyn,
                      leafLen = DynArray.toVector leafLenDyn
                    }
                  end
              end)

          val loArr = Array.array (nAtoms, 0)
          val hiArr = Array.tabulate (nAtoms, fn i =>
            let val IntTrie tr = #trie (Vector.sub (builtAtoms, i))
            in if #arity tr = 0 then 1 else Vector.length (#keys (Vector.sub (#levels tr, 0))) end)
          val lvlArr = Array.array (nAtoms, 0)
          val leafArr = Array.array (nAtoms, 0)
          val pickDyns = Vector.tabulate (nAtoms, fn _ => DynArray.new (64, 0))
          val curPicks = Array.array (nAtoms, 0)

          fun emitLeaves aIdx =
            if aIdx >= nAtoms then
              Vector.appi (fn (a, d) => DynArray.push (d, Array.sub (curPicks, a))) pickDyns
            else
              let
                val ba = Vector.sub (builtAtoms, aIdx)
                val lf = Array.sub (leafArr, aIdx)
                val st = Vector.sub (#leafStart ba, lf)
                val len = Vector.sub (#leafLen ba, lf)
                val sRows = #sortedRows ba
                fun go k =
                  if k >= len then ()
                  else
                    (Array.update (curPicks, aIdx, Vector.sub (sRows, st + k));
                     emitLeaves (aIdx + 1);
                     go (k + 1))
              in
                go 0
              end

          val atomsAtDepth =
            Vector.tabulate (nVars, fn d =>
              let
                val dyn = DynArray.new (4, 0)
                fun collect i =
                  if i >= nAtoms then ()
                  else
                    let val rks = #ranks (Vector.sub (builtAtoms, i))
                    in
                      if Vector.exists (fn r => r = d) rks then DynArray.push (dyn, i) else ();
                      collect (i + 1)
                    end
                val () = collect 0
              in
                DynArray.toVector dyn
              end)

          fun descendAtom (aIdx, pos) =
            let
              val IntTrie tr = #trie (Vector.sub (builtAtoms, aIdx))
              val lvl = Array.sub (lvlArr, aIdx)
              val ar = #arity tr
            in
              if lvl + 1 >= ar then
                (Array.update (leafArr, aIdx, pos);
                 Array.update (lvlArr, aIdx, ar))
              else
                let
                  val offs = #offsets (Vector.sub (#levels tr, lvl))
                in
                  Array.update (loArr, aIdx, Vector.sub (offs, pos));
                  Array.update (hiArr, aIdx, Vector.sub (offs, pos + 1));
                  Array.update (lvlArr, aIdx, lvl + 1)
                end
            end

          fun dfs d =
            if d >= nVars then
              emitLeaves 0
            else
              let
                val parts = Vector.sub (atomsAtDepth, d)
                val k = Vector.length parts
              in
                if k = 1 then
                  let
                    val a = Vector.sub (parts, 0)
                    val IntTrie tr = #trie (Vector.sub (builtAtoms, a))
                    val lvl = Array.sub (lvlArr, a)
                    val keys = #keys (Vector.sub (#levels tr, lvl))
                    val savedLo = Array.sub (loArr, a)
                    val savedHi = Array.sub (hiArr, a)
                    fun loop pos =
                      if pos >= savedHi then ()
                      else
                        (descendAtom (a, pos);
                         dfs (d + 1);
                         Array.update (loArr, a, savedLo);
                         Array.update (hiArr, a, savedHi);
                         Array.update (lvlArr, a, lvl);
                         loop (pos + 1))
                  in
                    loop savedLo
                  end
                else
                  let
                    val saved =
                      Vector.tabulate (k, fn j =>
                        let
                          val a = Vector.sub (parts, j)
                          val IntTrie tr = #trie (Vector.sub (builtAtoms, a))
                          val lvl = Array.sub (lvlArr, a)
                          val keys = #keys (Vector.sub (#levels tr, lvl))
                          val lo = Array.sub (loArr, a)
                          val hi = Array.sub (hiArr, a)
                        in
                          (a, lvl, keys, lo, hi)
                        end)
                    val emptySpan = Vector.exists (fn (_, _, _, lo, hi) => lo >= hi) saved
                  in
                    if emptySpan then ()
                    else
                      let
                        val itArr =
                          Array.tabulate (k, fn j =>
                            let val (a, lvl, keys, lo, hi) = Vector.sub (saved, j)
                            in (a, lvl, keys, lo, hi, ref lo) end)
                        val () =
                          ArraySort.sort (fn ((_, _, k1, _, _, p1), (_, _, k2, _, _, p2)) =>
                            Int.compare (Vector.sub (k1, !p1), Vector.sub (k2, !p2))) itArr

                        fun keyAt idx =
                          let val (_, _, keys, _, _, posR) = Array.sub (itArr, idx)
                          in Vector.sub (keys, !posR) end

                        fun search (p, xPrime) =
                          let
                            val x = keyAt p
                          in
                            if x = xPrime then
                              let
                                fun descendAll j =
                                  if j >= k then ()
                                  else
                                    let val (a, _, _, _, _, posR) = Array.sub (itArr, j)
                                    in descendAtom (a, !posR); descendAll (j + 1) end
                                fun restoreAll j =
                                  if j >= k then ()
                                  else
                                    let val (a, lvl, _, lo, hi, _) = Array.sub (itArr, j)
                                    in
                                      Array.update (loArr, a, lo);
                                      Array.update (hiArr, a, hi);
                                      Array.update (lvlArr, a, lvl);
                                      restoreAll (j + 1)
                                    end
                                val () = descendAll 0
                                val () = dfs (d + 1)
                                val () = restoreAll 0
                                val (_, _, keysP, _, hiP, posP) = Array.sub (itArr, p)
                                val nxtPos = !posP + 1
                              in
                                if nxtPos >= hiP then ()
                                else
                                  (posP := nxtPos;
                                   search ((p + 1) mod k, Vector.sub (keysP, nxtPos)))
                              end
                            else
                              let
                                val (_, _, keysP, _, hiP, posP) = Array.sub (itArr, p)
                                val newPos = gallopSeekInt (keysP, !posP + 1, hiP, xPrime)
                              in
                                if newPos >= hiP then ()
                                else
                                  (posP := newPos;
                                   search ((p + 1) mod k, Vector.sub (keysP, newPos)))
                              end
                          end
                      in
                        search (0, keyAt (k - 1))
                      end
                  end
              end
          val () = dfs 0
        in
          gatherOutputs (Vector.map DynArray.toVector pickDyns)
        end
      else
        (* ---- Generic Columnar Key Trie (all other totally-ordered RelCol kinds) ---- *)
        let
          (* Each node key in the generic columnar trie stores (atomIdx, repRowIdx)
             for direct comparison via RelColInternal.cmpCross! *)
          type row_ref = int * int

          fun buildColTrieForAtom i =
            let
              val {joinCols, ...} = Vector.sub (atomJoinSpecs, i)
              val ar = Vector.length joinCols
              val rks = Vector.map #1 joinCols
              val cols = Vector.map #2 joinCols
              val valid = Vector.sub (validRowsPerAtom, i)
              val m = Vector.length valid
              val rowArr = Array.tabulate (m, fn k => Vector.sub (valid, k))
              fun cmpRow (r1, r2) =
                let
                  fun go d =
                    if d >= ar then EQUAL
                    else
                      case RelColInternal.cmpAt (Vector.sub (cols, d), r1, r2) of
                        EQUAL => go (d + 1)
                      | ord => ord
                in
                  go 0
                end
              val () = if ar > 0 then ArraySort.sort cmpRow rowArr else ()
              val sortedRows = Array.vector rowArr
            in
              if ar = 0 then
                {
                  arity = 0,
                  ranks = rks,
                  cols = cols,
                  levels = Vector.fromList [],
                  sortedRows = sortedRows,
                  leafStart = Vector.fromList [0],
                  leafLen = Vector.fromList [m]
                }
              else
                let
                  val repRowsDyn = DynArray.new (Int.min (m, 64), 0)
                  val leafStartDyn = DynArray.new (Int.min (m, 64), 0)
                  val leafLenDyn = DynArray.new (Int.min (m, 64), 0)
                  fun scan start =
                    if start >= m then ()
                    else
                      let
                        val r0 = Vector.sub (sortedRows, start)
                        fun findEnd j =
                          if j >= m then j
                          else if cmpRow (r0, Vector.sub (sortedRows, j)) = EQUAL then findEnd (j + 1)
                          else j
                        val endIdx = findEnd (start + 1)
                      in
                        DynArray.push (repRowsDyn, r0);
                        DynArray.push (leafStartDyn, start);
                        DynArray.push (leafLenDyn, endIdx - start);
                        scan endIdx
                      end
                  val () = scan 0
                  val uLen = DynArray.length repRowsDyn
                  val repRows = Array.tabulate (uLen, fn k => DynArray.sub (repRowsDyn, k))
                  val leafStart = DynArray.toVector leafStartDyn
                  val leafLen = DynArray.toVector leafLenDyn

                  val keysArr = Array.array (ar, Vector.fromList [] : int vector)
                  val offsArr = Array.array (ar, Vector.fromList [] : int vector)
                  val spansRef = ref (Vector.fromList [(0, uLen)])

                  fun buildLevel d =
                    if d >= ar then ()
                    else
                      let
                        val colD = Vector.sub (cols, d)
                        val spans = !spansRef
                        val nParents = Vector.length spans
                        val keysDyn = DynArray.new (Int.min (uLen, 64), 0)
                        val nextSpansDyn = DynArray.new (if d = ar - 1 then 1 else Int.min (uLen, 64), (0, 0))
                        val parentOffsets =
                          if d = 0 then Array.array (0, 0)
                          else Array.array (nParents + 1, 0)

                        fun processParent p =
                          if p >= nParents then ()
                          else
                            let
                              val (lo, hi) = Vector.sub (spans, p)
                              val () =
                                if d > 0 then Array.update (parentOffsets, p, DynArray.length keysDyn)
                                else ()
                              fun scanRun start =
                                if start >= hi then ()
                                else
                                  let
                                    val r0 = Array.sub (repRows, start)
                                    fun findRunEnd j =
                                      if j >= hi then j
                                      else if RelColInternal.cmpAt (colD, Array.sub (repRows, j), r0) = EQUAL then
                                        findRunEnd (j + 1)
                                      else j
                                    val endIdx = findRunEnd (start + 1)
                                  in
                                    DynArray.push (keysDyn, r0);
                                    if d < ar - 1 then DynArray.push (nextSpansDyn, (start, endIdx)) else ();
                                    scanRun endIdx
                                  end
                            in
                              scanRun lo;
                              processParent (p + 1)
                            end
                        val () = processParent 0
                        val () =
                          if d > 0 then
                            (Array.update (parentOffsets, nParents, DynArray.length keysDyn);
                             Array.update (offsArr, d - 1, Array.vector parentOffsets))
                          else ()
                        val () = Array.update (keysArr, d, DynArray.toVector keysDyn)
                        val () = spansRef := DynArray.toVector nextSpansDyn
                      in
                        buildLevel (d + 1)
                      end
                  val () = buildLevel 0
                  val levels =
                    Vector.tabulate (ar, fn d =>
                      {keys = Array.sub (keysArr, d), offsets = Array.sub (offsArr, d)})
                in
                  {
                    arity = ar,
                    ranks = rks,
                    cols = cols,
                    levels = levels,
                    sortedRows = sortedRows,
                    leafStart = leafStart,
                    leafLen = leafLen
                  }
                end
            end

          val builtAtoms = Vector.tabulate (nAtoms, buildColTrieForAtom)
          val loArr = Array.array (nAtoms, 0)
          val hiArr = Array.tabulate (nAtoms, fn i =>
            let val ba = Vector.sub (builtAtoms, i)
            in if #arity ba = 0 then 1 else Vector.length (#keys (Vector.sub (#levels ba, 0))) end)
          val lvlArr = Array.array (nAtoms, 0)
          val leafArr = Array.array (nAtoms, 0)
          val pickDyns = Vector.tabulate (nAtoms, fn _ => DynArray.new (64, 0))
          val curPicks = Array.array (nAtoms, 0)

          fun emitLeaves aIdx =
            if aIdx >= nAtoms then
              Vector.appi (fn (a, d) => DynArray.push (d, Array.sub (curPicks, a))) pickDyns
            else
              let
                val ba = Vector.sub (builtAtoms, aIdx)
                val lf = Array.sub (leafArr, aIdx)
                val st = Vector.sub (#leafStart ba, lf)
                val len = Vector.sub (#leafLen ba, lf)
                val sRows = #sortedRows ba
                fun go k =
                  if k >= len then ()
                  else
                    (Array.update (curPicks, aIdx, Vector.sub (sRows, st + k));
                     emitLeaves (aIdx + 1);
                     go (k + 1))
              in
                go 0
              end

          val atomsAtDepth =
            Vector.tabulate (nVars, fn d =>
              let
                val dyn = DynArray.new (4, 0)
                fun collect i =
                  if i >= nAtoms then ()
                  else
                    let val rks = #ranks (Vector.sub (builtAtoms, i))
                    in
                      if Vector.exists (fn r => r = d) rks then DynArray.push (dyn, i) else ();
                      collect (i + 1)
                    end
                val () = collect 0
              in
                DynArray.toVector dyn
              end)

          fun descendAtom (aIdx, pos) =
            let
              val ba = Vector.sub (builtAtoms, aIdx)
              val lvl = Array.sub (lvlArr, aIdx)
              val ar = #arity ba
            in
              if lvl + 1 >= ar then
                (Array.update (leafArr, aIdx, pos);
                 Array.update (lvlArr, aIdx, ar))
              else
                let
                  val offs = #offsets (Vector.sub (#levels ba, lvl))
                in
                  Array.update (loArr, aIdx, Vector.sub (offs, pos));
                  Array.update (hiArr, aIdx, Vector.sub (offs, pos + 1));
                  Array.update (lvlArr, aIdx, lvl + 1)
                end
            end

          fun gallopSeekCol (colP : RelCol.col_data, keysP : int vector, pos : int, hi : int,
                             targetCol : RelCol.col_data, targetRow : int) : int =
            if pos >= hi then hi
            else if RelColInternal.cmpCross (colP, Vector.sub (keysP, pos), targetCol, targetRow) <> LESS then pos
            else
              let
                fun exp (step, prev) =
                  let val nxt = prev + step
                  in
                    if nxt >= hi then (prev, hi)
                    else if RelColInternal.cmpCross (colP, Vector.sub (keysP, nxt), targetCol, targetRow) <> LESS then
                      (prev, nxt + 1)
                    else exp (step * 2, nxt)
                  end
                val (l0, r0) = exp (1, pos)
                fun bsearch (l, r) =
                  if l >= r then l
                  else
                    let val mid = l + (r - l) div 2
                    in
                      if RelColInternal.cmpCross (colP, Vector.sub (keysP, mid), targetCol, targetRow) = LESS then
                        bsearch (mid + 1, r)
                      else bsearch (l, mid)
                    end
              in
                bsearch (l0 + 1, r0)
              end

          fun dfs d =
            if d >= nVars then
              emitLeaves 0
            else
              let
                val parts = Vector.sub (atomsAtDepth, d)
                val k = Vector.length parts
              in
                if k = 1 then
                  let
                    val a = Vector.sub (parts, 0)
                    val ba = Vector.sub (builtAtoms, a)
                    val lvl = Array.sub (lvlArr, a)
                    val keys = #keys (Vector.sub (#levels ba, lvl))
                    val savedLo = Array.sub (loArr, a)
                    val savedHi = Array.sub (hiArr, a)
                    fun loop pos =
                      if pos >= savedHi then ()
                      else
                        (descendAtom (a, pos);
                         dfs (d + 1);
                         Array.update (loArr, a, savedLo);
                         Array.update (hiArr, a, savedHi);
                         Array.update (lvlArr, a, lvl);
                         loop (pos + 1))
                  in
                    loop savedLo
                  end
                else
                  let
                    val saved =
                      Vector.tabulate (k, fn j =>
                        let
                          val a = Vector.sub (parts, j)
                          val ba = Vector.sub (builtAtoms, a)
                          val lvl = Array.sub (lvlArr, a)
                          val col = Vector.sub (#cols ba, lvl)
                          val keys = #keys (Vector.sub (#levels ba, lvl))
                          val lo = Array.sub (loArr, a)
                          val hi = Array.sub (hiArr, a)
                        in
                          (a, lvl, col, keys, lo, hi)
                        end)
                    val emptySpan = Vector.exists (fn (_, _, _, _, lo, hi) => lo >= hi) saved
                  in
                    if emptySpan then ()
                    else
                      let
                        val itArr =
                          Array.tabulate (k, fn j =>
                            let val (a, lvl, col, keys, lo, hi) = Vector.sub (saved, j)
                            in (a, lvl, col, keys, lo, hi, ref lo) end)
                        val () =
                          ArraySort.sort (fn ((_, _, c1, k1, _, _, p1), (_, _, c2, k2, _, _, p2)) =>
                            RelColInternal.cmpCross (c1, Vector.sub (k1, !p1), c2, Vector.sub (k2, !p2))) itArr

                        fun refAt idx =
                          let val (_, _, col, keys, _, _, posR) = Array.sub (itArr, idx)
                          in (col, Vector.sub (keys, !posR)) end

                        fun search (p, (xCol, xRow)) =
                          let
                            val (cP, rP) = refAt p
                          in
                            if RelColInternal.cmpCross (cP, rP, xCol, xRow) = EQUAL then
                              let
                                fun descendAll j =
                                  if j >= k then ()
                                  else
                                    let val (a, _, _, _, _, _, posR) = Array.sub (itArr, j)
                                    in descendAtom (a, !posR); descendAll (j + 1) end
                                fun restoreAll j =
                                  if j >= k then ()
                                  else
                                    let val (a, lvl, _, _, lo, hi, _) = Array.sub (itArr, j)
                                    in
                                      Array.update (loArr, a, lo);
                                      Array.update (hiArr, a, hi);
                                      Array.update (lvlArr, a, lvl);
                                      restoreAll (j + 1)
                                    end
                                val () = descendAll 0
                                val () = dfs (d + 1)
                                val () = restoreAll 0
                                val (_, _, colP, keysP, _, hiP, posP) = Array.sub (itArr, p)
                                val nxtPos = !posP + 1
                              in
                                if nxtPos >= hiP then ()
                                else
                                  (posP := nxtPos;
                                   search ((p + 1) mod k, (colP, Vector.sub (keysP, nxtPos))))
                              end
                            else
                              let
                                val (_, _, colP, keysP, _, hiP, posP) = Array.sub (itArr, p)
                                val newPos = gallopSeekCol (colP, keysP, !posP + 1, hiP, xCol, xRow)
                              in
                                if newPos >= hiP then ()
                                else
                                  (posP := newPos;
                                   search ((p + 1) mod k, (colP, Vector.sub (keysP, newPos))))
                              end
                          end
                      in
                        search (0, refAt (k - 1))
                      end
                  end
              end
          val () = dfs 0
        in
          gatherOutputs (Vector.map DynArray.toVector pickDyns)
        end
    end

  fun wcojCols {atoms : (string list * RelCol.col_data list) list,
                varOrder : string list} : RelCol.col_data list =
    let
      val (rankTbl, _) = buildVarRankTable varOrder
      val execAtoms =
        List.map (fn (atomVars, cols) =>
          if List.length atomVars <> List.length cols then
            raise Fail "RelWcojCore.wcojCols: variable list length does not match column count"
          else
            let
              val colVars =
                ListPair.foldr (fn (v, c, acc) =>
                  case StringTable.find (rankTbl, v) of
                    SOME _ => (RelCol.dataName c, v) :: acc
                  | NONE => acc) [] (atomVars, cols)
            in
              {cols = cols, colVars = colVars}
            end) atoms

      (* Output columns: varOrder variables first (from first atom defining each var),
         followed by any extra payload columns not in varOrder. *)
      val varSourceTbl = StringTable.new (List.length varOrder * 2 + 4)
      val payloadSeen = StringTable.new 16
      val payloadColsRev = ref ([] : {name : string, atomIdx : int, srcCol : string} list)
      val () =
        let
          fun loopAtoms (_, []) = ()
            | loopAtoms (aIdx, (atomVars, cols) :: rest) =
                (ListPair.app (fn (v, c) =>
                   case StringTable.find (rankTbl, v) of
                     SOME _ =>
                       (case StringTable.find (varSourceTbl, v) of
                          SOME _ => ()
                        | NONE => StringTable.insert (varSourceTbl, v, (aIdx, RelCol.dataName c)))
                   | NONE =>
                       if StringTable.member (payloadSeen, v) then
                         raise Fail ("RelWcojCore.wcojCols: variable '" ^ v
                                     ^ "' appears in multiple positions and must be included in varOrder")
                       else
                         (StringTable.insert (payloadSeen, v, ());
                          payloadColsRev := {name = v, atomIdx = aIdx, srcCol = RelCol.dataName c} :: !payloadColsRev))
                 (atomVars, cols);
                 loopAtoms (aIdx + 1, rest))
        in
          loopAtoms (0, atoms)
        end

      val varOutCols =
        List.map (fn v =>
          case StringTable.find (varSourceTbl, v) of
            SOME (aIdx, srcCol) => {name = v, atomIdx = aIdx, srcCol = srcCol}
          | NONE => raise Fail ("RelWcojCore.wcojCols: variable '" ^ v ^ "' appears in no atom")) varOrder
      val outCols = varOutCols @ List.rev (!payloadColsRev)
    in
      wcojExec {vars = varOrder, atoms = execAtoms, outCols = outCols}
    end
end
