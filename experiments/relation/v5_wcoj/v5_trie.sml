(* CSR-style flat sorted multi-column trie (TrieRel) with O(1) openLevel/up,
   O(log n) galloping/binary seek, rangeLookup, and on-demand cached
   attribute-permutation tries for Leapfrog Triejoin (M6 / V5). *)
structure TrieRel =
struct
  exception TrieError of string

  type 'v trie = {
    arity : int,
    cmps : ('v * 'v -> order) vector,
    hashes : ('v -> word) vector,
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

  fun emptyTrie (cmps : ('v * 'v -> order) vector) (hashes : ('v -> word) vector) : 'v trie =
    let
      val ar = Vector.length cmps
      val levels = Vector.tabulate (ar, fn _ => Vector.fromList [])
      val offsets = Vector.tabulate (ar, fn d =>
        if d = 0 then Vector.fromList [0, 0] else Vector.fromList [0])
    in
      {arity = ar,
       cmps = cmps,
       hashes = hashes,
       hasEmpty = false,
       levels = levels,
       offsets = offsets,
       nrows = 0}
    end

  fun buildTrieFromSortedUnique (cmps : ('v * 'v -> order) vector)
                                (hashes : ('v -> word) vector)
                                (sorted : 'v vector vector) : 'v trie =
    let
      val ar = Vector.length cmps
      val n = Vector.length sorted
    in
      if n = 0 then emptyTrie cmps hashes
      else if ar = 0 then
        {arity = 0,
         cmps = cmps,
         hashes = hashes,
         hasEmpty = true,
         levels = Vector.fromList [],
         offsets = Vector.fromList [],
         nrows = 1}
      else
        let
          val row0 = Vector.sub (sorted, 0)
          val valDyns = Vector.tabulate (ar, fn d => DynArray.new (16, Vector.sub (row0, d)))
          val offDyns = Vector.tabulate (ar, fn _ => DynArray.new (16, 0))
          val () =
            let
              fun initD d =
                if d >= ar then ()
                else
                  (if d > 0 then DynArray.push (Vector.sub (offDyns, d), 0) else ();
                   DynArray.push (Vector.sub (valDyns, d), Vector.sub (row0, d));
                   initD (d + 1))
            in
              initD 0
            end
          fun findDiffCol (prev : 'v vector, cur : 'v vector) : int =
            let
              fun go d =
                if d >= ar then ar
                else
                  case Vector.sub (cmps, d) (Vector.sub (prev, d), Vector.sub (cur, d)) of
                    EQUAL => go (d + 1)
                  | _ => d
            in
              go 0
            end
          fun processRows (i : int, prev : 'v vector) : unit =
            if i >= n then ()
            else
              let
                val cur = Vector.sub (sorted, i)
                val diffCol = findDiffCol (prev, cur)
                fun pushFrom d =
                  if d >= ar then ()
                  else
                    (if d > diffCol then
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
            if d = 0 then
              Vector.fromList [0, Vector.length (Vector.sub (levels, 0))]
            else
              let
                val od = Vector.sub (offDyns, d)
              in
                DynArray.push (od, Vector.length (Vector.sub (levels, d)));
                DynArray.toVector od
              end)
        in
          {arity = ar,
           cmps = cmps,
           hashes = hashes,
           hasEmpty = false,
           levels = levels,
           offsets = offsets,
           nrows = n}
        end
    end

  fun fromSortedUniqueTrie (cmps : ('v * 'v -> order) vector)
                           (hashes : ('v -> word) vector)
                           (sorted : 'v vector vector) : 'v trie =
    buildTrieFromSortedUnique cmps hashes sorted

  fun dedupSortedArray (cmpRow : 'v vector * 'v vector -> order)
                       (arr : 'v vector array) : 'v vector vector =
    let
      val n = Array.length arr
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
              let
                val cur = Array.sub (arr, i)
              in
                case cmpRow (prev, cur) of
                  EQUAL => go (i + 1, prev)
                | _ => (DynArray.push (out, cur); go (i + 1, cur))
              end
        in
          go (1, first);
          DynArray.toVector out
        end
    end

  fun fromRowsTrie (cmps : ('v * 'v -> order) vector)
                   (hashes : ('v -> word) vector)
                   (rows : 'v vector list) : 'v trie =
    let
      val ar = Vector.length cmps
    in
      case rows of
        [] => emptyTrie cmps hashes
      | _ =>
          if ar = 0 then
            let
              val () =
                List.app (fn r =>
                  if Vector.length r <> 0 then raise TrieError "fromRowsTrie: row arity mismatch"
                  else ()) rows
            in
              {arity = 0,
               cmps = cmps,
               hashes = hashes,
               hasEmpty = true,
               levels = Vector.fromList [],
               offsets = Vector.fromList [],
               nrows = 1}
            end
          else
            let
              val () =
                List.app (fn r =>
                  if Vector.length r <> ar then raise TrieError "fromRowsTrie: row arity mismatch"
                  else ()) rows
              val arr = Array.fromList rows
              val cmpRow = compareRowWith cmps
              val () = ArraySort.sort cmpRow arr
              val uniqueVec = dedupSortedArray cmpRow arr
            in
              buildTrieFromSortedUnique cmps hashes uniqueVec
            end
    end

  fun trieArity (t : 'v trie) : int = #arity t
  fun trieSize (t : 'v trie) : int = #nrows t
  fun trieIsEmpty (t : 'v trie) : bool = #nrows t = 0
  fun trieOffsets (t : 'v trie) : int vector vector = #offsets t
  fun trieLevels (t : 'v trie) : 'v vector vector = #levels t

  fun trieToVectors (t : 'v trie) : 'v vector list =
    let
      val ar = #arity t
    in
      if #nrows t = 0 then []
      else if ar = 0 then
        if #hasEmpty t then [Vector.fromList []] else []
      else
        let
          val levels = #levels t
          val offsets = #offsets t
          val buf = Array.array (ar, Vector.sub (Vector.sub (levels, 0), 0))
          val acc = ref []
          fun dfs (d : int, pIdx : int) : unit =
            let
              val off = Vector.sub (offsets, d)
              val lo = Vector.sub (off, pIdx)
              val hi = Vector.sub (off, pIdx + 1)
              val lvl = Vector.sub (levels, d)
              fun loop i =
                if i >= hi then ()
                else
                  (Array.update (buf, d, Vector.sub (lvl, i));
                   if d = ar - 1 then
                     acc := Array.vector buf :: !acc
                   else
                     dfs (d + 1, i);
                   loop (i + 1))
            in
              loop lo
            end
        in
          dfs (0, 0);
          List.rev (!acc)
        end
    end

  fun trieToVectorArray (t : 'v trie) : 'v vector vector =
    Vector.fromList (trieToVectors t)

  (* ---- Cursor API (Veldhuizen ICDT 2014) ---- *)

  fun newCursor (t : 'v trie) : 'v cursor =
    let
      val ar = #arity t
    in
      {trie = t,
       depthRef = ref ~1,
       loStack = Array.array (ar, 0),
       hiStack = Array.array (ar, 0),
       posStack = Array.array (ar, 0)}
    end

  fun depth (c : 'v cursor) : int = !(#depthRef c)
  fun arity (c : 'v cursor) : int = #arity (#trie c)
  fun isEmptyCursor (c : 'v cursor) : bool = #nrows (#trie c) = 0

  fun openLevel (c : 'v cursor) : unit =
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

  fun up (c : 'v cursor) : unit =
    #depthRef c := !(#depthRef c) - 1

  fun atEnd (c : 'v cursor) : bool =
    let
      val d = !(#depthRef c)
    in
      Array.sub (#posStack c, d) >= Array.sub (#hiStack c, d)
    end

  fun key (c : 'v cursor) : 'v =
    let
      val d = !(#depthRef c)
      val pos = Array.sub (#posStack c, d)
    in
      Vector.sub (Vector.sub (#levels (#trie c), d), pos)
    end

  fun next (c : 'v cursor) : unit =
    let
      val d = !(#depthRef c)
    in
      Array.update (#posStack c, d, Array.sub (#posStack c, d) + 1)
    end

  fun childCount (c : 'v cursor) : int =
    let
      val d = !(#depthRef c)
    in
      Array.sub (#hiStack c, d) - Array.sub (#posStack c, d)
    end

  fun cmpAtDepth (c : 'v cursor) : 'v * 'v -> order =
    Vector.sub (#cmps (#trie c), !(#depthRef c))

  (* Galloping (exponential) + binary search lower_bound in [cur, hi) *)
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
                fun gallop (prev : int, step : int) : int * int =
                  let
                    val bound = cur + step
                  in
                    if bound >= hi then (prev + 1, hi)
                    else
                      case cmp (Vector.sub (lvl, bound), target) of
                        LESS => gallop (bound, step * 2)
                      | _ => (prev + 1, bound + 1)
                  end
                val (bLo, bHi) = gallop (cur, 1)
                fun bsearch (lo : int, rHi : int) : int =
                  if lo >= rHi then lo
                  else
                    let
                      val mid = lo + (rHi - lo) div 2
                    in
                      case cmp (Vector.sub (lvl, mid), target) of
                        LESS => bsearch (mid + 1, rHi)
                      | _ => bsearch (lo, mid)
                    end
                val found = bsearch (bLo, bHi)
              in
                Array.update (#posStack c, d, found)
              end
          | _ => ()
        end
    end

  fun trieMember (t : 'v trie, row : 'v vector) : bool =
    let
      val ar = #arity t
    in
      if Vector.length row <> ar then false
      else if #nrows t = 0 then false
      else if ar = 0 then #hasEmpty t
      else
        let
          val c = newCursor t
          fun go d =
            if d >= ar then true
            else
              let
                val () = openLevel c
                val target = Vector.sub (row, d)
                val () = seek (c, target)
              in
                if atEnd c then false
                else
                  case Vector.sub (#cmps t, d) (key c, target) of
                    EQUAL => go (d + 1)
                  | _ => false
              end
        in
          go 0
        end
    end

  fun triePrefixLookup (t : 'v trie, prefix : 'v list) : 'v vector list =
    let
      val ar = #arity t
      val plen = List.length prefix
    in
      if plen > ar then raise TrieError "triePrefixLookup: prefix longer than arity"
      else if #nrows t = 0 then []
      else if ar = 0 then
        if #hasEmpty t then [Vector.fromList []] else []
      else
        let
          val c = newCursor t
          fun descend (_, []) : bool = true
            | descend (d, x :: xs) =
                let
                  val () = openLevel c
                  val () = seek (c, x)
                in
                  if atEnd c then false
                  else
                    case Vector.sub (#cmps t, d) (key c, x) of
                      EQUAL => descend (d + 1, xs)
                    | _ => false
                end
        in
          if not (descend (0, prefix)) then []
          else if plen = ar then [Vector.fromList prefix]
          else
            let
              val buf = Array.array (ar, Vector.sub (Vector.sub (#levels t, 0), 0))
              fun fillPrefix (_, []) = ()
                | fillPrefix (i, x :: xs) = (Array.update (buf, i, x); fillPrefix (i + 1, xs))
              val () = fillPrefix (0, prefix)
              val acc = ref []
              fun collect d =
                let
                  val () = openLevel c
                  fun loop () =
                    if atEnd c then ()
                    else
                      (Array.update (buf, d, key c);
                       if d = ar - 1 then acc := Array.vector buf :: !acc
                       else collect (d + 1);
                       next c;
                       loop ())
                in
                  loop ();
                  up c
                end
            in
              collect plen;
              List.rev (!acc)
            end
        end
    end

  fun trieRangeLookup (t : 'v trie, loVal : 'v, hiVal : 'v) : 'v vector list =
    let
      val ar = #arity t
    in
      if ar = 0 then
        if #hasEmpty t then [Vector.fromList []] else []
      else if #nrows t = 0 then []
      else
        let
          val cmp0 = Vector.sub (#cmps t, 0)
        in
          case cmp0 (loVal, hiVal) of
            GREATER => []
          | _ =>
              let
                val c = newCursor t
                val () = openLevel c
                val () = seek (c, loVal)
                val buf = Array.array (ar, Vector.sub (Vector.sub (#levels t, 0), 0))
                val acc = ref []
                fun collectRest d =
                  let
                    val () = openLevel c
                    fun loop () =
                      if atEnd c then ()
                      else
                        (Array.update (buf, d, key c);
                         if d = ar - 1 then acc := Array.vector buf :: !acc
                         else collectRest (d + 1);
                         next c;
                         loop ())
                  in
                    loop ();
                    up c
                  end
                fun loop0 () =
                  if atEnd c then ()
                  else
                    let
                      val k = key c
                    in
                      case cmp0 (k, hiVal) of
                        GREATER => ()
                      | _ =>
                          (Array.update (buf, 0, k);
                           if ar = 1 then acc := Array.vector buf :: !acc
                           else collectRest 1;
                           next c;
                           loop0 ())
                    end
              in
                loop0 ();
                List.rev (!acc)
              end
        end
    end

  (* ---- Sorted merge set operations on tries ---- *)

  fun trieEqual (a : 'v trie, b : 'v trie) : bool =
    if #arity a <> #arity b orelse #nrows a <> #nrows b then false
    else if #arity a = 0 then #hasEmpty a = #hasEmpty b
    else
      let
        val cmpRow = compareRowWith (#cmps a)
        val va = trieToVectorArray a
        val vb = trieToVectorArray b
        val n = Vector.length va
        fun go i =
          if i >= n then true
          else
            case cmpRow (Vector.sub (va, i), Vector.sub (vb, i)) of
              EQUAL => go (i + 1)
            | _ => false
      in
        go 0
      end

  fun trieUnion (a : 'v trie, b : 'v trie) : 'v trie =
    if #arity a <> #arity b then raise TrieError "trieUnion: arity mismatch"
    else if #nrows a = 0 then b
    else if #nrows b = 0 then a
    else if #arity a = 0 then
      {arity = 0, cmps = #cmps a, hashes = #hashes a,
       hasEmpty = #hasEmpty a orelse #hasEmpty b,
       levels = Vector.fromList [], offsets = Vector.fromList [],
       nrows = if #hasEmpty a orelse #hasEmpty b then 1 else 0}
    else
      let
        val cmpRow = compareRowWith (#cmps a)
        val va = trieToVectorArray a
        val vb = trieToVectorArray b
        val na = Vector.length va
        val nb = Vector.length vb
        val out = DynArray.new (na + nb, Vector.sub (va, 0))
        fun merge (i, j) =
          if i >= na andalso j >= nb then ()
          else if i >= na then
            (DynArray.push (out, Vector.sub (vb, j)); merge (i, j + 1))
          else if j >= nb then
            (DynArray.push (out, Vector.sub (va, i)); merge (i + 1, j))
          else
            let
              val ra = Vector.sub (va, i)
              val rb = Vector.sub (vb, j)
            in
              case cmpRow (ra, rb) of
                LESS => (DynArray.push (out, ra); merge (i + 1, j))
              | GREATER => (DynArray.push (out, rb); merge (i, j + 1))
              | EQUAL => (DynArray.push (out, ra); merge (i + 1, j + 1))
            end
      in
        merge (0, 0);
        buildTrieFromSortedUnique (#cmps a) (#hashes a) (DynArray.toVector out)
      end

  fun trieDiff (a : 'v trie, b : 'v trie) : 'v trie =
    if #arity a <> #arity b then raise TrieError "trieDiff: arity mismatch"
    else if #nrows a = 0 orelse #nrows b = 0 then a
    else if #arity a = 0 then
      if #hasEmpty a andalso not (#hasEmpty b) then a
      else emptyTrie (#cmps a) (#hashes a)
    else
      let
        val cmpRow = compareRowWith (#cmps a)
        val va = trieToVectorArray a
        val vb = trieToVectorArray b
        val na = Vector.length va
        val nb = Vector.length vb
        val out = DynArray.new (na, Vector.sub (va, 0))
        fun go (i, j) =
          if i >= na then ()
          else if j >= nb then
            (DynArray.push (out, Vector.sub (va, i)); go (i + 1, j))
          else
            let
              val ra = Vector.sub (va, i)
              val rb = Vector.sub (vb, j)
            in
              case cmpRow (ra, rb) of
                LESS => (DynArray.push (out, ra); go (i + 1, j))
              | GREATER => go (i, j + 1)
              | EQUAL => go (i + 1, j + 1)
            end
      in
        go (0, 0);
        buildTrieFromSortedUnique (#cmps a) (#hashes a) (DynArray.toVector out)
      end

  fun trieInter (a : 'v trie, b : 'v trie) : 'v trie =
    if #arity a <> #arity b then raise TrieError "trieInter: arity mismatch"
    else if #nrows a = 0 orelse #nrows b = 0 then emptyTrie (#cmps a) (#hashes a)
    else if #arity a = 0 then
      if #hasEmpty a andalso #hasEmpty b then a
      else emptyTrie (#cmps a) (#hashes a)
    else
      let
        val cmpRow = compareRowWith (#cmps a)
        val va = trieToVectorArray a
        val vb = trieToVectorArray b
        val na = Vector.length va
        val nb = Vector.length vb
        val out = DynArray.new (Int.min (na, nb), Vector.sub (va, 0))
        fun go (i, j) =
          if i >= na orelse j >= nb then ()
          else
            let
              val ra = Vector.sub (va, i)
              val rb = Vector.sub (vb, j)
            in
              case cmpRow (ra, rb) of
                LESS => go (i + 1, j)
              | GREATER => go (i, j + 1)
              | EQUAL => (DynArray.push (out, ra); go (i + 1, j + 1))
            end
      in
        go (0, 0);
        buildTrieFromSortedUnique (#cmps a) (#hashes a) (DynArray.toVector out)
      end

  (* ---- TrieRel.t with cached on-demand attribute permutations ---- *)

  fun splitSchema (schema : (string * 'v OrdHash.t) list)
                  : string vector * 'v OrdHash.t vector * ('v * 'v -> order) vector * ('v -> word) vector =
    let
      val names = Vector.fromList (List.map #1 schema)
      val ords = Vector.fromList (List.map #2 schema)
      val cmps = Vector.map #compare ords
      val hashes = Vector.map #hash ords
    in
      (names, ords, cmps, hashes)
    end

  fun empty (schema : (string * 'v OrdHash.t) list) : 'v t =
    let
      val (names, ords, cmps, hashes) = splitSchema schema
    in
      {names = names,
       ordHashes = ords,
       base = emptyTrie cmps hashes,
       cache = ref []}
    end

  fun fromRows (schema : (string * 'v OrdHash.t) list) (rows : 'v vector list) : 'v t =
    let
      val (names, ords, cmps, hashes) = splitSchema schema
    in
      {names = names,
       ordHashes = ords,
       base = fromRowsTrie cmps hashes rows,
       cache = ref []}
    end

  fun fromList (schema : (string * 'v OrdHash.t) list) (rows : 'v list list) : 'v t =
    fromRows schema (List.map Vector.fromList rows)

  fun fromSortedUnique (schema : (string * 'v OrdHash.t) list) (rows : 'v vector list) : 'v t =
    let
      val (names, ords, cmps, hashes) = splitSchema schema
    in
      {names = names,
       ordHashes = ords,
       base = buildTrieFromSortedUnique cmps hashes (Vector.fromList rows),
       cache = ref []}
    end

  fun fromTrie (schema : (string * 'v OrdHash.t) list) (tr : 'v trie) : 'v t =
    let
      val (names, ords, _, _) = splitSchema schema
    in
      if Vector.length names <> #arity tr then
        raise TrieError "fromTrie: schema arity mismatch"
      else
        {names = names,
         ordHashes = ords,
         base = tr,
         cache = ref []}
    end

  fun baseTrie (rel : 'v t) : 'v trie = #base rel
  fun relArity (rel : 'v t) : int = #arity (#base rel)
  fun size (rel : 'v t) : int = #nrows (#base rel)
  fun isEmpty (rel : 'v t) : bool = #nrows (#base rel) = 0
  fun colNames (rel : 'v t) : string list = Vector.foldr (op ::) [] (#names rel)
  fun colOrds (rel : 'v t) : 'v OrdHash.t vector = #ordHashes rel
  fun toVectors (rel : 'v t) : 'v vector list = trieToVectors (#base rel)
  fun toList (rel : 'v t) : 'v list list =
    List.map (fn v => Vector.foldr (op ::) [] v) (toVectors rel)

  fun isIdentityPerm (ar : int, perm : int list) : bool =
    let
      fun go (i, []) = i = ar
        | go (i, p :: ps) = i = p andalso go (i + 1, ps)
    in
      go (0, perm)
    end

  fun permutedTrie (rel : 'v t) (perm : int list) : 'v trie =
    let
      val ar = relArity rel
      val () =
        List.app (fn idx =>
          if idx < 0 orelse idx >= ar then raise TrieError "permutedTrie: column index out of range"
          else ()) perm
    in
      if isIdentityPerm (ar, perm) then #base rel
      else
        case List.find (fn (p, _) => p = perm) (!(#cache rel)) of
          SOME (_, tr) => tr
        | NONE =>
            let
              val permVec = Vector.fromList perm
              val permLen = Vector.length permVec
              val ords = #ordHashes rel
              val cmps = Vector.map (fn idx => #compare (Vector.sub (ords, idx))) permVec
              val hashes = Vector.map (fn idx => #hash (Vector.sub (ords, idx))) permVec
              val baseRows = trieToVectors (#base rel)
              val permRows =
                List.map (fn r =>
                  Vector.tabulate (permLen, fn i => Vector.sub (r, Vector.sub (permVec, i))))
                  baseRows
              val tr = fromRowsTrie cmps hashes permRows
            in
              #cache rel := (perm, tr) :: !(#cache rel);
              tr
            end
    end

  fun cachedPermutations (rel : 'v t) : int list list =
    List.map #1 (!(#cache rel))

  fun member (rel : 'v t, row : 'v vector) : bool =
    trieMember (#base rel, row)

  fun unpermuteRow (perm : int list, ar : int, pRow : 'v vector) : 'v vector =
    let
      val arr = Array.array (ar, Vector.sub (pRow, 0))
      fun go (_, []) = ()
        | go (i, colIdx :: rest) =
            (Array.update (arr, colIdx, Vector.sub (pRow, i)); go (i + 1, rest))
    in
      go (0, perm);
      Array.vector arr
    end

  fun completePerm (ar : int, cols : int list) : int list =
    let
      val seen = Array.array (ar, false)
      val () = List.app (fn c =>
        if c < 0 orelse c >= ar then raise TrieError "lookupPrefix: column index out of range"
        else Array.update (seen, c, true)) cols
      fun rest i =
        if i >= ar then []
        else if Array.sub (seen, i) then rest (i + 1)
        else i :: rest (i + 1)
    in
      cols @ rest 0
    end

  fun lookupPrefix (rel : 'v t, cols : int list, prefix : 'v list) : 'v vector list =
    let
      val ar = relArity rel
      val () =
        if List.length cols <> List.length prefix then
          raise TrieError "lookupPrefix: cols/prefix length mismatch"
        else ()
    in
      if ar = 0 then
        if #hasEmpty (#base rel) then [Vector.fromList []] else []
      else
        let
          val perm = completePerm (ar, cols)
          val tr = permutedTrie rel perm
          val pMatches = triePrefixLookup (tr, prefix)
        in
          if isIdentityPerm (ar, perm) then pMatches
          else List.map (fn r => unpermuteRow (perm, ar, r)) pMatches
        end
    end

  fun rangeLookup (rel : 'v t, colIdx : int, loVal : 'v, hiVal : 'v) : 'v vector list =
    let
      val ar = relArity rel
    in
      if colIdx < 0 orelse colIdx >= ar then
        raise TrieError "rangeLookup: column index out of range"
      else
        let
          val perm = completePerm (ar, [colIdx])
          val tr = permutedTrie rel perm
          val pMatches = trieRangeLookup (tr, loVal, hiVal)
        in
          if isIdentityPerm (ar, perm) then pMatches
          else List.map (fn r => unpermuteRow (perm, ar, r)) pMatches
        end
    end

  fun union (a : 'v t, b : 'v t) : 'v t =
    {names = #names a,
     ordHashes = #ordHashes a,
     base = trieUnion (#base a, #base b),
     cache = ref []}

  fun diff (a : 'v t, b : 'v t) : 'v t =
    {names = #names a,
     ordHashes = #ordHashes a,
     base = trieDiff (#base a, #base b),
     cache = ref []}

  fun inter (a : 'v t, b : 'v t) : 'v t =
    {names = #names a,
     ordHashes = #ordHashes a,
     base = trieInter (#base a, #base b),
     cache = ref []}

  fun equal (a : 'v t, b : 'v t) : bool =
    trieEqual (#base a, #base b)

  fun projectPerm (rel : 'v t) (cols : int list) : 'v t =
    let
      val ar = relArity rel
      val () =
        List.app (fn c =>
          if c < 0 orelse c >= ar then raise TrieError "projectPerm: column index out of range"
          else ()) cols
      val names = Vector.fromList (List.map (fn c => Vector.sub (#names rel, c)) cols)
      val ords = Vector.fromList (List.map (fn c => Vector.sub (#ordHashes rel, c)) cols)
      val tr = permutedTrie rel cols
    in
      {names = names,
       ordHashes = ords,
       base = tr,
       cache = ref []}
    end
end
