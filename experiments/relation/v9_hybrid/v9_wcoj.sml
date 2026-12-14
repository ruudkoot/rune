(* CSR-flat sorted multi-column tries and Veldhuizen Leapfrog Triejoin
   (WCOJ) integrated with V9Rel over --experimental-records (_ordHash,
   #lab projections). Supports homogeneous unboxed tries, cyclic triangle /
   4-clique patterns, heterogeneous var_ty multi-way joins, and semi-naive
   graph reachability. *)
structure V9Wcoj =
struct
  exception JoinError of string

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

  type 'v trie_rel = {
    names : string vector,
    dicts : 'v V9Rel.dict vector,
    base : 'v trie,
    cache : (int list * 'v trie) list ref
  }

  type 'v atom = {
    rel : 'v trie_rel,
    vars : string list
  }

  fun atom (rel : 'v trie_rel, vars : string list) : 'v atom =
    {rel = rel, vars = vars}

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
      {arity = ar, cmps = cmps, hashes = hashes, hasEmpty = false,
       levels = levels, offsets = offsets, nrows = 0}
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
        {arity = 0, cmps = cmps, hashes = hashes, hasEmpty = true,
         levels = Vector.fromList [], offsets = Vector.fromList [], nrows = 1}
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
              let val od = Vector.sub (offDyns, d)
              in
                DynArray.push (od, Vector.length (Vector.sub (levels, d)));
                DynArray.toVector od
              end)
        in
          {arity = ar, cmps = cmps, hashes = hashes, hasEmpty = false,
           levels = levels, offsets = offsets, nrows = n}
        end
    end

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
              let val cur = Array.sub (arr, i)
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
    let val ar = Vector.length cmps
    in
      case rows of
        [] => emptyTrie cmps hashes
      | _ =>
          if ar = 0 then
            {arity = 0, cmps = cmps, hashes = hashes, hasEmpty = true,
             levels = Vector.fromList [], offsets = Vector.fromList [], nrows = 1}
          else
            let
              val () =
                List.app (fn r =>
                  if Vector.length r <> ar then raise JoinError "V9Wcoj: row arity mismatch"
                  else ()) rows
              val arr = Array.fromList rows
              val cmpRow = compareRowWith cmps
              val () = ArraySort.sort cmpRow arr
              val uniqueVec = dedupSortedArray cmpRow arr
            in
              buildTrieFromSortedUnique cmps hashes uniqueVec
            end
    end

  fun trieToVectors (t : 'v trie) : 'v vector list =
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
                   if d = ar - 1 then acc := Array.vector buf :: !acc
                   else dfs (d + 1, i);
                   loop (i + 1))
            in
              loop lo
            end
        in
          dfs (0, 0);
          List.rev (!acc)
        end
    end

  (* ---- Cursor API (Veldhuizen ICDT 2014) ---- *)

  fun newCursor (t : 'v trie) : 'v cursor =
    let val ar = #arity t
    in
      {trie = t, depthRef = ref ~1,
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
    let val d = !(#depthRef c)
    in Array.sub (#posStack c, d) >= Array.sub (#hiStack c, d) end

  fun key (c : 'v cursor) : 'v =
    let
      val d = !(#depthRef c)
      val pos = Array.sub (#posStack c, d)
    in
      Vector.sub (Vector.sub (#levels (#trie c), d), pos)
    end

  fun next (c : 'v cursor) : unit =
    let val d = !(#depthRef c)
    in Array.update (#posStack c, d, Array.sub (#posStack c, d) + 1) end

  (* Galloping + binary search lower_bound in [cur, hi) *)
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
                  let val bound = cur + step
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
                    let val mid = lo + (rHi - lo) div 2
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

  (* ---- TrieRel Constructors & Permutations ---- *)

  fun splitSchema (schema : (string * 'v V9Rel.dict) list) =
    let
      val names = Vector.fromList (List.map #1 schema)
      val dicts = Vector.fromList (List.map #2 schema)
      val cmps = Vector.map #compare dicts
      val hashes = Vector.map #hash dicts
    in
      (names, dicts, cmps, hashes)
    end

  fun fromRows (schema : (string * 'v V9Rel.dict) list) (rows : 'v vector list) : 'v trie_rel =
    let
      val (names, dicts, cmps, hashes) = splitSchema schema
    in
      {names = names, dicts = dicts, base = fromRowsTrie cmps hashes rows, cache = ref []}
    end

  fun fromSortedUnique (schema : (string * 'v V9Rel.dict) list) (rows : 'v vector list) : 'v trie_rel =
    let
      val (names, dicts, cmps, hashes) = splitSchema schema
    in
      {names = names, dicts = dicts,
       base = buildTrieFromSortedUnique cmps hashes (Vector.fromList rows),
       cache = ref []}
    end

  fun size (rel : 'v trie_rel) : int = #nrows (#base rel)
  fun relArity (rel : 'v trie_rel) : int = #arity (#base rel)
  fun toVectors (rel : 'v trie_rel) : 'v vector list = trieToVectors (#base rel)

  fun isIdentityPerm (ar : int, perm : int list) : bool =
    let
      fun go (i, []) = i = ar
        | go (i, p :: ps) = i = p andalso go (i + 1, ps)
    in
      go (0, perm)
    end

  fun permutedTrie (rel : 'v trie_rel) (perm : int list) : 'v trie =
    let
      val ar = relArity rel
      val () =
        List.app (fn idx =>
          if idx < 0 orelse idx >= ar then raise JoinError "V9Wcoj: permutation index out of range"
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
              val dicts = #dicts rel
              val cmps = Vector.map (fn idx => #compare (Vector.sub (dicts, idx))) permVec
              val hashes = Vector.map (fn idx => #hash (Vector.sub (dicts, idx))) permVec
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

  (* ---- Leapfrog Cursors & WCOJ Engine ---- *)

  fun sortCursors (cmp : 'v * 'v -> order) (arr : 'v cursor array) : unit =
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
                  case cmp (kx, key y) of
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

  fun leapfrogCursors (cmp : 'v * 'v -> order)
                      (arr : 'v cursor array)
                      (onMatch : 'v -> unit) : unit =
    let val k = Array.length arr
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
              val () = sortCursors cmp arr
              val pRef = ref 0
              val maxRef = ref (key (Array.sub (arr, k - 1)))
              fun search () : bool =
                let
                  val p = !pRef
                  val c = Array.sub (arr, p)
                  val x' = key c
                  val maxK = !maxRef
                in
                  case cmp (x', maxK) of
                    EQUAL => true
                  | _ =>
                      (seek (c, maxK);
                       if atEnd c then false
                       else (maxRef := key c; pRef := (p + 1) mod k; search ()))
                end
              fun loop () : unit =
                if search () then
                  let
                    val matchKey = !maxRef
                    val () = onMatch matchKey
                    val p = !pRef
                    val c = Array.sub (arr, p)
                  in
                    next c;
                    if atEnd c then ()
                    else (maxRef := key c; pRef := (p + 1) mod k; loop ())
                  end
                else ()
            in
              loop ()
            end
        end
    end

  fun planVarOrder (atoms : 'v atom list) : string list =
    let
      val stats : (string * int * int) list ref = ref []
      fun touch (v : string, sz : int) =
        let
          fun upd [] = [(v, 1, sz)]
            | upd ((name, cnt, minSz) :: rest) =
                if name = v then (name, cnt + 1, Int.min (minSz, sz)) :: rest
                else (name, cnt, minSz) :: upd rest
        in
          stats := upd (!stats)
        end
      val () =
        List.app (fn {rel, vars} =>
          let
            val sz = size rel
            val seen = ref []
          in
            List.app (fn v =>
              if List.exists (fn s => s = v) (!seen) then ()
              else (seen := v :: !seen; touch (v, sz))) vars
          end) atoms
      val cmpStat = fn ((n1, c1, s1), (n2, c2, s2)) =>
        case Int.compare (s1, s2) of
          EQUAL =>
            (case Int.compare (c2, c1) of
               EQUAL => String.compare (n1, n2)
             | ord => ord)
        | ord => ord
      val sorted = ListSort.sort cmpStat (!stats)
    in
      List.map #1 sorted
    end

  fun indexOfVar (v : string, vars : string list) : int option =
    let
      fun go (_, []) = NONE
        | go (i, x :: xs) = if x = v then SOME i else go (i + 1, xs)
    in
      go (0, vars)
    end

  fun checkNoDupVars (vars : string list) : unit =
    let
      fun go (_, []) = ()
        | go (seen, x :: xs) =
            if List.exists (fn y => y = x) seen then
              raise JoinError ("V9Wcoj: duplicate variable " ^ x)
            else go (x :: seen, xs)
    in
      go ([], vars)
    end

  type 'v prepared_atom = {
    depths : int list,
    trie : 'v trie,
    dictAtDepth : (int * 'v V9Rel.dict) list
  }

  fun prepareAtom (globalVars : string list) ({rel, vars = atomVars} : 'v atom) : 'v prepared_atom =
    let
      val ar = relArity rel
      val () =
        if List.length atomVars <> ar then
          raise JoinError ("V9Wcoj: atom variable count (" ^ Int.toString (List.length atomVars)
                           ^ ") <> relation arity (" ^ Int.toString ar ^ ")")
        else ()
      val dicts = #dicts rel
      val colInfos =
        let
          fun go (_, []) = []
            | go (ci, v :: vs) = (ci, v, indexOfVar (v, globalVars)) :: go (ci + 1, vs)
        in
          go (0, atomVars)
        end
      val hasUnbound = List.exists (fn (_, _, NONE) => true | _ => false) colInfos
      val distinctBound =
        let
          fun add (ci, d, acc) =
            if List.exists (fn (d', _) => d' = d) acc then acc else (d, ci) :: acc
          val raw =
            List.foldl (fn ((ci, _, optD), acc) =>
              case optD of NONE => acc | SOME d => add (ci, d, acc)) [] colInfos
        in
          ListSort.sort (fn ((d1, _), (d2, _)) => Int.compare (d1, d2)) raw
        end
      val hasRepeated =
        let
          fun countBound [] = 0
            | countBound ((_, _, SOME _) :: rest) = 1 + countBound rest
            | countBound (_ :: rest) = countBound rest
        in
          countBound colInfos <> List.length distinctBound
        end
    in
      if not hasUnbound andalso not hasRepeated then
        let
          val perm = List.map #2 distinctBound
          val depths = List.map #1 distinctBound
          val tr = permutedTrie rel perm
          val dictList = List.map (fn (d, ci) => (d, Vector.sub (dicts, ci))) distinctBound
        in
          {depths = depths, trie = tr, dictAtDepth = dictList}
        end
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
          fun rowSatisfiesEq (row : 'v vector) : bool =
            List.all (fn (_, cis) =>
              case cis of
                [] => true
              | c0 :: cs =>
                  let
                    val cmp = #compare (Vector.sub (dicts, c0))
                    val v0 = Vector.sub (row, c0)
                  in
                    List.all (fn c => cmp (v0, Vector.sub (row, c)) = EQUAL) cs
                  end) eqGroups
          val rawRows = toVectors rel
          val filtRows = if hasRepeated then List.filter rowSatisfiesEq rawRows else rawRows
          val permVec = Vector.fromList (List.map #2 distinctBound)
          val plen = Vector.length permVec
          val cmps = Vector.map (fn ci => #compare (Vector.sub (dicts, ci))) permVec
          val hashes = Vector.map (fn ci => #hash (Vector.sub (dicts, ci))) permVec
          val projRows =
            List.map (fn r =>
              Vector.tabulate (plen, fn i => Vector.sub (r, Vector.sub (permVec, i))))
              filtRows
          val tr = fromRowsTrie cmps hashes projRows
          val depths = List.map #1 distinctBound
          val dictList = List.map (fn (d, ci) => (d, Vector.sub (dicts, ci))) distinctBound
        in
          {depths = depths, trie = tr, dictAtDepth = dictList}
        end
    end

  fun wcojEngine ({vars, atoms} : {vars : string list, atoms : 'v atom list})
                 (onRow : 'v vector -> unit)
                 : (string * 'v V9Rel.dict) list =
    let
      val () = checkNoDupVars vars
      val m = List.length vars
      val prepared = List.map (prepareAtom vars) atoms
      val varDictsOpt = Array.array (m, NONE)
      val () =
        List.app (fn pa =>
          List.app (fn (d, dict) =>
            case Array.sub (varDictsOpt, d) of
              NONE => Array.update (varDictsOpt, d, SOME dict)
            | SOME _ => ()) (#dictAtDepth pa)) prepared
      val varArr = Vector.fromList vars
      val varDicts =
        Vector.tabulate (m, fn d =>
          case Array.sub (varDictsOpt, d) of
            SOME dict => dict
          | NONE => raise JoinError ("V9Wcoj: unbound variable " ^ Vector.sub (varArr, d)))
      val outSchema = List.tabulate (m, fn d => (Vector.sub (varArr, d), Vector.sub (varDicts, d)))
    in
      if List.null atoms then
        (if m = 0 then onRow (Vector.fromList []) else (); outSchema)
      else if List.exists (fn pa => #nrows (#trie pa) = 0) prepared then
        outSchema
      else if m = 0 then
        (onRow (Vector.fromList []); outSchema)
      else
        let
          val cursors = Array.fromList (List.map (fn pa => newCursor (#trie pa)) prepared)
          val depthLists = Array.array (m, [])
          val () =
            List.app (fn (ai, pa) =>
              let val c = Array.sub (cursors, ai)
              in
                List.app (fn d => Array.update (depthLists, d, c :: Array.sub (depthLists, d))) (#depths pa)
              end) (List.tabulate (List.length prepared, fn i => (i, List.nth (prepared, i))))
          val depthCursors =
            Vector.tabulate (m, fn d => Array.fromList (List.rev (Array.sub (depthLists, d))))
          val sampleVal =
            case List.find (fn pa =>
                   let val lvls = #levels (#trie pa)
                   in Vector.length lvls > 0 andalso Vector.length (Vector.sub (lvls, 0)) > 0 end) prepared of
              SOME pa => Vector.sub (Vector.sub (#levels (#trie pa), 0), 0)
            | NONE => raise JoinError "V9Wcoj: no non-empty trie level for sample value"
          val binding = Array.array (m, sampleVal)
          fun dfs (d : int) : unit =
            let
              val arr = Vector.sub (depthCursors, d)
              val len = Array.length arr
              val cmp = #compare (Vector.sub (varDicts, d))
              fun openAll i =
                if i >= len then () else (openLevel (Array.sub (arr, i)); openAll (i + 1))
              fun upAll i =
                if i >= len then () else (up (Array.sub (arr, i)); upAll (i + 1))
            in
              openAll 0;
              leapfrogCursors cmp arr (fn v =>
                (Array.update (binding, d, v);
                 if d = m - 1 then onRow (Array.vector binding)
                 else dfs (d + 1)));
              upAll 0
            end
        in
          dfs 0;
          outSchema
        end
    end

  fun wcojFold (q : {vars : string list, atoms : 'v atom list})
               (f : 'v vector * 'a -> 'a)
               (init : 'a) : 'a =
    let
      val acc = ref init
      val _ = wcojEngine q (fn row => acc := f (row, !acc))
    in
      !acc
    end

  fun wcojCount (q : {vars : string list, atoms : 'v atom list}) : int =
    let
      val cnt = ref 0
      val _ = wcojEngine q (fn _ => cnt := !cnt + 1)
    in
      !cnt
    end

  fun wcojRows (q : {vars : string list, atoms : 'v atom list}) : 'v vector list =
    let
      val acc = ref []
      val _ = wcojEngine q (fn row => acc := row :: !acc)
    in
      List.rev (!acc)
    end

  fun wcoj (q : {vars : string list, atoms : 'v atom list}) : 'v trie_rel =
    let
      val acc = ref []
      val outSchema = wcojEngine q (fn row => acc := row :: !acc)
    in
      fromSortedUnique outSchema (List.rev (!acc))
    end

  (* ---- Record & Relation Convenience Builders ---- *)

  fun fromPairs (d : 'v V9Rel.dict) (c1 : string, c2 : string) (pairs : ('v * 'v) list) : 'v trie_rel =
    fromRows [(c1, d), (c2, d)] (List.map (fn (a, b) => Vector.fromList [a, b]) pairs)

  fun fromTriples (d : 'v V9Rel.dict) (c1 : string, c2 : string, c3 : string)
                  (triples : ('v * 'v * 'v) list) : 'v trie_rel =
    fromRows [(c1, d), (c2, d), (c3, d)] (List.map (fn (a, b, c) => Vector.fromList [a, b, c]) triples)

  fun fromRecords (d : 'v V9Rel.dict) (cols : (string * ('r -> 'v)) list) (rows : 'r list) : 'v trie_rel =
    let
      val schema = List.map (fn (n, _) => (n, d)) cols
      val extractors = Vector.fromList (List.map #2 cols)
      val m = Vector.length extractors
      val vecs =
        List.map (fn r => Vector.tabulate (m, fn i => Vector.sub (extractors, i) r)) rows
    in
      fromRows schema vecs
    end

  fun fromRel2 (proj : 'r -> 'v * 'v) (d : 'v V9Rel.dict) (c1 : string, c2 : string)
               (rel : 'r V9Rel.rel) : 'v trie_rel =
    let
      val vec = V9Rel.toVector rel
      val rows = List.tabulate (Vector.length vec, fn i =>
        let val (a, b) = proj (Vector.sub (vec, i))
        in Vector.fromList [a, b] end)
    in
      fromRows [(c1, d), (c2, d)] rows
    end

  fun fromRel3 (proj : 'r -> 'v * 'v * 'v) (d : 'v V9Rel.dict) (c1 : string, c2 : string, c3 : string)
               (rel : 'r V9Rel.rel) : 'v trie_rel =
    let
      val vec = V9Rel.toVector rel
      val rows = List.tabulate (Vector.length vec, fn i =>
        let val (a, b, c) = proj (Vector.sub (vec, i))
        in Vector.fromList [a, b, c] end)
    in
      fromRows [(c1, d), (c2, d), (c3, d)] rows
    end

  fun toRel (build : 'v vector -> 'out) (spec : 'out V9Rel.spec) (tr : 'v trie_rel) : 'out V9Rel.rel =
    V9Rel.fromList spec (List.map build (toVectors tr))

  fun triangles {src : 'r -> 'v, dst : 'r -> 'v, dict : 'v V9Rel.dict,
                 spec : 'out V9Rel.spec, build : 'v * 'v * 'v -> 'out}
                (edges : 'r V9Rel.rel) : 'out V9Rel.rel =
    let
      val eTrie = fromRel2 (fn r => (src r, dst r)) dict ("src", "dst") edges
      val rows = wcojRows {
        vars = ["x", "y", "z"],
        atoms = [atom (eTrie, ["x", "y"]), atom (eTrie, ["y", "z"]), atom (eTrie, ["z", "x"])]
      }
      val outRows = List.map (fn v =>
        build (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2))) rows
    in
      V9Rel.fromList spec outRows
    end

  fun cliques4 {src : 'r -> 'v, dst : 'r -> 'v, dict : 'v V9Rel.dict,
                spec : 'out V9Rel.spec, build : 'v * 'v * 'v * 'v -> 'out}
               (edges : 'r V9Rel.rel) : 'out V9Rel.rel =
    let
      val eTrie = fromRel2 (fn r => (src r, dst r)) dict ("src", "dst") edges
      val rows = wcojRows {
        vars = ["a", "b", "c", "d"],
        atoms = [
          atom (eTrie, ["a", "b"]),
          atom (eTrie, ["a", "c"]),
          atom (eTrie, ["a", "d"]),
          atom (eTrie, ["b", "c"]),
          atom (eTrie, ["b", "d"]),
          atom (eTrie, ["c", "d"])
        ]
      }
      val outRows = List.map (fn v =>
        build (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), Vector.sub (v, 3))) rows
    in
      V9Rel.fromList spec outRows
    end

  (* ---- Heterogeneous Polymorphic WCOJ Adapters ---- *)

  type 'a var_ty = {
    dict : 'a V9Rel.dict,
    pack : 'a -> exn,
    unpack : exn -> 'a,
    exnDict : exn V9Rel.dict
  }

  fun mkVarTy (d : 'a V9Rel.dict) : 'a var_ty =
    let
      exception Wrap of 'a
      fun pack (x : 'a) : exn = Wrap x
      fun unpack (e : exn) : 'a =
        case e of
          Wrap x => x
        | _ => raise JoinError "V9Wcoj.var_ty: type mismatch during unwrap"
      val exnDict : exn V9Rel.dict = {
        compare = fn (e1, e2) =>
          (case (e1, e2) of
             (Wrap a, Wrap b) => #compare d (a, b)
           | _ => raise JoinError "V9Wcoj.var_ty: type mismatch during compare"),
        hash = fn e =>
          (case e of
             Wrap a => #hash d a
           | _ => raise JoinError "V9Wcoj.var_ty: type mismatch during hash"),
        show = fn e =>
          (case e of
             Wrap a => #show d a
           | _ => "<var_ty>")
      }
    in
      {dict = d, pack = pack, unpack = unpack, exnDict = exnDict}
    end

  fun adaptRel2 (t1 : 'a var_ty, t2 : 'b var_ty)
                (c1 : string, c2 : string)
                (f : 'r -> 'a * 'b)
                (rel : 'r V9Rel.rel) : exn trie_rel =
    let val vec = V9Rel.toVector rel
    in
      fromRows [(c1, #exnDict t1), (c2, #exnDict t2)]
        (List.tabulate (Vector.length vec, fn i =>
          let val (a, b) = f (Vector.sub (vec, i))
          in Vector.fromList [(#pack t1) a, (#pack t2) b] end))
    end

  fun adaptRel3 (t1 : 'a var_ty, t2 : 'b var_ty, t3 : 'c var_ty)
                (c1 : string, c2 : string, c3 : string)
                (f : 'r -> 'a * 'b * 'c)
                (rel : 'r V9Rel.rel) : exn trie_rel =
    let val vec = V9Rel.toVector rel
    in
      fromRows [(c1, #exnDict t1), (c2, #exnDict t2), (c3, #exnDict t3)]
        (List.tabulate (Vector.length vec, fn i =>
          let val (a, b, c) = f (Vector.sub (vec, i))
          in Vector.fromList [(#pack t1) a, (#pack t2) b, (#pack t3) c] end))
    end

  fun unadapt2 (t1 : 'a var_ty, t2 : 'b var_ty) (rel : exn trie_rel) : ('a * 'b) list =
    List.map (fn v =>
      ((#unpack t1) (Vector.sub (v, 0)), (#unpack t2) (Vector.sub (v, 1)))) (toVectors rel)

  fun unadapt3 (t1 : 'a var_ty, t2 : 'b var_ty, t3 : 'c var_ty) (rel : exn trie_rel) : ('a * 'b * 'c) list =
    List.map (fn v =>
      ((#unpack t1) (Vector.sub (v, 0)), (#unpack t2) (Vector.sub (v, 1)), (#unpack t3) (Vector.sub (v, 2))))
      (toVectors rel)

  fun unadapt4 (t1 : 'a var_ty, t2 : 'b var_ty, t3 : 'c var_ty, t4 : 'd var_ty)
               (rel : exn trie_rel) : ('a * 'b * 'c * 'd) list =
    List.map (fn v =>
      ((#unpack t1) (Vector.sub (v, 0)), (#unpack t2) (Vector.sub (v, 1)),
       (#unpack t3) (Vector.sub (v, 2)), (#unpack t4) (Vector.sub (v, 3))))
      (toVectors rel)

  (* ---- Semi-Naive Transitive Closure / Reachability ---- *)

  fun reach (d : 'v V9Rel.dict) (edges : ('v * 'v) list) : ('v * 'v) list =
    let
      val eTrie = fromPairs d ("src", "dst") edges
      fun step (curPairs : ('v * 'v) list, deltaPairs : ('v * 'v) list) : ('v * 'v) list =
        case deltaPairs of
          [] => curPairs
        | _ =>
            let
              val deltaTrie = fromPairs d ("x", "y") deltaPairs
              val curTrie = fromPairs d ("x", "z") curPairs
              val cand = wcojRows {
                vars = ["x", "y", "z"],
                atoms = [atom (deltaTrie, ["x", "y"]), atom (eTrie, ["y", "z"])]
              }
              val cmpPair = fn ((a1, b1), (a2, b2)) =>
                case #compare d (a1, a2) of
                  EQUAL => #compare d (b1, b2)
                | ord => ord
              (* Deduplicate new (x, z) not already in curTrie *)
              val newPairs =
                List.mapPartial (fn v =>
                  let
                    val x = Vector.sub (v, 0)
                    val z = Vector.sub (v, 2)
                    val c = newCursor (#base curTrie)
                    val () = openLevel c
                    val () = seek (c, x)
                    val inCur =
                      if atEnd c orelse #compare d (key c, x) <> EQUAL then false
                      else (openLevel c; seek (c, z);
                            not (atEnd c) andalso #compare d (key c, z) = EQUAL)
                  in
                    if inCur then NONE else SOME (x, z)
                  end) cand
            in
              case newPairs of
                [] => curPairs
              | _ =>
                  let
                    val arr = Array.fromList newPairs
                    val () = ArraySort.sort cmpPair arr
                    fun dedup (i, prevOpt, acc) =
                      if i >= Array.length arr then List.rev acc
                      else
                        let val p = Array.sub (arr, i)
                        in
                          case prevOpt of
                            SOME q => if cmpPair (p, q) = EQUAL then dedup (i + 1, prevOpt, acc)
                                      else dedup (i + 1, SOME p, p :: acc)
                          | NONE => dedup (i + 1, SOME p, p :: acc)
                        end
                    val uniqNew = dedup (0, NONE, [])
                    val allArr = Array.fromList (uniqNew @ curPairs)
                    val () = ArraySort.sort cmpPair allArr
                    val nextCur = Array.foldr op:: [] allArr
                  in
                    step (nextCur, uniqNew)
                  end
            end
      val initArr = Array.fromList edges
      val cmpPair = fn ((a1, b1), (a2, b2)) =>
        case #compare d (a1, a2) of EQUAL => #compare d (b1, b2) | ord => ord
      val () = ArraySort.sort cmpPair initArr
      fun dedupInit (i, prevOpt, acc) =
        if i >= Array.length initArr then List.rev acc
        else
          let val p = Array.sub (initArr, i)
          in
            case prevOpt of
              SOME q => if cmpPair (p, q) = EQUAL then dedupInit (i + 1, prevOpt, acc)
                        else dedupInit (i + 1, SOME p, p :: acc)
            | NONE => dedupInit (i + 1, SOME p, p :: acc)
          end
      val initUniq = dedupInit (0, NONE, [])
    in
      step (initUniq, initUniq)
    end
end
