(* Functional dependency algebra: Armstrong axioms, O(|F| + |U|) Beeri-Bernstein
   attribute closure, canonical cover, Lucchesi-Osborn candidate-key synthesis,
   BCNF/3NF verification, and Darwen (1998) algebraic FD propagation.

   Implements: FD_SET *)
structure FdSet :> FD_SET =
struct
  type attr = string
  type attr_set = string list

  type fd = {
    lhs : attr_set,
    rhs : attr_set
  }

  (* Canonical representation:
     - Sorted ascending by `lhs` (`cmpAttrSet`),
     - No duplicate `lhs`,
     - Every `rhs` is non-empty and disjoint from `lhs`. *)
  type t = fd list

  datatype select_hint =
      ConstEq of attr
    | AttrEq of attr * attr

  val maxExactProjectAttrs : int = 24

  (* ---- Attribute Set Operations (Sorted Ascending String Lists) ---- *)

  val setEmpty : attr_set = []

  fun setFromList (xs : attr list) : attr_set =
    ListSort.sortUnique String.compare xs

  fun setToList (s : attr_set) : attr list = s

  fun setMember ([] : attr_set, _ : attr) : bool = false
    | setMember (x :: xs, a) =
        case String.compare (a, x) of
          LESS => false
        | EQUAL => true
        | GREATER => setMember (xs, a)

  fun setUnion (xs : attr_set, ys : attr_set) : attr_set =
    ListSort.mergeUnique String.compare (xs, ys)

  fun setInter ([] : attr_set, _ : attr_set) : attr_set = []
    | setInter (_, []) = []
    | setInter (xs as x :: xr, ys as y :: yr) =
        case String.compare (x, y) of
          LESS => setInter (xr, ys)
        | EQUAL => x :: setInter (xr, yr)
        | GREATER => setInter (xs, yr)

  fun setDiff ([] : attr_set, _ : attr_set) : attr_set = []
    | setDiff (xs, []) = xs
    | setDiff (xs as x :: xr, ys as y :: yr) =
        case String.compare (x, y) of
          LESS => x :: setDiff (xr, ys)
        | EQUAL => setDiff (xr, yr)
        | GREATER => setDiff (xs, yr)

  fun setSubset ([] : attr_set, _ : attr_set) : bool = true
    | setSubset (_ :: _, []) = false
    | setSubset (xs as x :: xr, ys as y :: yr) =
        case String.compare (x, y) of
          LESS => false
        | EQUAL => setSubset (xr, yr)
        | GREATER => setSubset (xs, yr)

  fun setEqual ([] : attr_set, [] : attr_set) : bool = true
    | setEqual (x :: xr, y :: yr) = x = y andalso setEqual (xr, yr)
    | setEqual _ = false

  fun cmpAttrSet ([] : attr_set, [] : attr_set) : order = EQUAL
    | cmpAttrSet ([], _) = LESS
    | cmpAttrSet (_, []) = GREATER
    | cmpAttrSet (x :: xr, y :: yr) =
        case String.compare (x, y) of
          EQUAL => cmpAttrSet (xr, yr)
        | ord => ord

  fun deleteAttr (s : attr_set, a : attr) : attr_set =
    setDiff (s, [a])

  (* ---- FD Construction & Canonicalization ---- *)

  val empty : t = []

  fun isEmpty (fds : t) : bool = List.null fds

  fun canonicalizePairs (raw : fd list) : t =
    let
      val nonTrivial =
        List.foldr
          (fn ({lhs, rhs}, acc) =>
             let
               val r = setDiff (rhs, lhs)
             in
               if List.null r then acc
               else {lhs = lhs, rhs = r} :: acc
             end)
          []
          raw
      val sorted =
        ListSort.sort (fn (a, b) => cmpAttrSet (#lhs a, #lhs b)) nonTrivial
      fun merge [] = []
        | merge [x] = [x]
        | merge (x :: y :: rest) =
            if setEqual (#lhs x, #lhs y) then
              merge ({lhs = #lhs x, rhs = setUnion (#rhs x, #rhs y)} :: rest)
            else
              x :: merge (y :: rest)
    in
      merge sorted
    end

  fun fromList (fds : fd list) : t = canonicalizePairs fds

  fun toList (fds : t) : fd list = fds

  fun fromKeys {universe : attr_set, keys : attr_set list} : t =
    let
      val pairs =
        List.map (fn k => {lhs = k, rhs = setDiff (universe, k)}) keys
    in
      canonicalizePairs pairs
    end

  (* ---- O(|F| + |U|) Beeri-Bernstein Linear Attribute Closure ---- *)

  fun closure (fds : t, xs : attr_set) : attr_set =
    if List.null fds then xs
    else
      let
        val m = List.length fds
        val attrNames : string DynArray.t = DynArray.new (16, "")
        val attrIds : int StringTable.table = StringTable.new 32

        fun intern (a : attr) : int =
          case StringTable.find (attrIds, a) of
            SOME id => id
          | NONE =>
              let
                val id = DynArray.length attrNames
              in
                DynArray.push (attrNames, a);
                StringTable.insert (attrIds, a, id);
                id
              end

        val xsIds = List.map intern xs
        val fdIds =
          List.map
            (fn {lhs, rhs} => (List.map intern lhs, List.map intern rhs))
            fds

        val nAttr = DynArray.length attrNames
        val counts = Array.array (m, 0)
        val rhsArr = Array.array (m, [] : int list)
        val depOf = Array.array (nAttr, [] : int list)
        val inClos = Array.array (nAttr, false)
        val zeroLhsRhs : int list ref = ref []

        fun setupFds (_, []) = ()
          | setupFds (j, (lIds, rIds) :: rest) =
              let
                val c = List.length lIds
              in
                Array.update (counts, j, c);
                Array.update (rhsArr, j, rIds);
                if c = 0 then
                  zeroLhsRhs := rIds @ !zeroLhsRhs
                else
                  List.app
                    (fn aid =>
                       Array.update (depOf, aid, j :: Array.sub (depOf, aid)))
                    lIds;
                setupFds (j + 1, rest)
              end

        val () = setupFds (0, fdIds)

        val work : int list ref = ref []

        fun addId (id : int) : unit =
          if Array.sub (inClos, id) then ()
          else (Array.update (inClos, id, true); work := id :: !work)

        val () = List.app addId xsIds
        val () = List.app addId (!zeroLhsRhs)

        fun loop () =
          case !work of
            [] => ()
          | aid :: rest =>
              let
                val () = work := rest
                val deps = Array.sub (depOf, aid)
                fun visit [] = ()
                  | visit (j :: js) =
                      let
                        val c = Array.sub (counts, j) - 1
                      in
                        Array.update (counts, j, c);
                        if c = 0 then List.app addId (Array.sub (rhsArr, j))
                        else ();
                        visit js
                      end
              in
                visit deps;
                loop ()
              end

        val () = loop ()

        fun collect (i, acc) =
          if i < 0 then acc
          else if Array.sub (inClos, i) then
            collect (i - 1, DynArray.sub (attrNames, i) :: acc)
          else
            collect (i - 1, acc)
      in
        ListSort.sort String.compare (collect (nAttr - 1, []))
      end

  fun implies (fds : t, {lhs, rhs} : fd) : bool =
    setSubset (rhs, closure (fds, lhs))

  fun impliesAll (f1 : t, f2 : t) : bool =
    List.all (fn fd => implies (f1, fd)) f2

  fun equivalent (f1 : t, f2 : t) : bool =
    impliesAll (f1, f2) andalso impliesAll (f2, f1)

  (* ---- Canonical Cover ---- *)

  fun canonicalCover (fds : t) : t =
    if List.null fds then empty
    else
      let
        (* Step 1: decompose into unit-RHS rules (lhs, b) *)
        val unitRules : (attr_set * attr) list =
          List.foldr
            (fn ({lhs, rhs}, acc) =>
               List.foldr
                 (fn (b, acc2) => (lhs, b) :: acc2)
                 acc
                 rhs)
            []
            fds

        fun toFds rules =
          List.map (fn (l, b) => {lhs = l, rhs = [b]}) rules

        (* Step 2: eliminate extraneous LHS attributes.
           Replacing `(l, b)` with `(l \ {a}, b)` whenever `fds |= (l \ {a}) -> b`
           preserves `F^+` identically, and closure monotonicity guarantees an
           attribute that cannot be dropped from `curL` cannot be dropped from any
           subset of `curL`, so one pass against canonical `fds` is exact. *)
        fun reduceRule (l, b) =
          let
            fun tryDrop ([], curL) = curL
              | tryDrop (a :: rest, curL) =
                  let
                    val candL = deleteAttr (curL, a)
                  in
                    if setMember (closure (fds, candL), b) then
                      tryDrop (rest, candL)
                    else
                      tryDrop (rest, curL)
                  end
          in
            (tryDrop (l, l), b)
          end

        val reduced = List.map reduceRule unitRules

        (* Deduplicate unit rules after LHS minimization *)
        val deduped =
          let
            fun cmpRule ((l1, b1), (l2, b2)) =
              case cmpAttrSet (l1, l2) of
                EQUAL => String.compare (b1, b2)
              | ord => ord
          in
            ListSort.sortUnique cmpRule reduced
          end

        (* Step 3: eliminate redundant rules *)
        fun pruneRedundant ([], keptRev) = List.rev keptRev
          | pruneRedundant ((l, b) :: rest, keptRev) =
              let
                val without = toFds (List.revAppend (keptRev, rest))
              in
                if setMember (closure (without, l), b) then
                  pruneRedundant (rest, keptRev)
                else
                  pruneRedundant (rest, (l, b) :: keptRev)
              end

        val minimalUnits = pruneRedundant (deduped, [])
      in
        canonicalizePairs (toFds minimalUnits)
      end

  (* ---- Candidate Keys (Lucchesi-Osborn) & Normal Forms ---- *)

  fun isSuperkey ({universe, fds} : {universe : attr_set, fds : t}, xs : attr_set) : bool =
    setSubset (universe, closure (fds, xs))

  (* Forward declaration helper for projection onto universe if needed *)
  fun allAttrsInFds (fds : t) : attr_set =
    List.foldl
      (fn ({lhs, rhs}, acc) => setUnion (setUnion (lhs, rhs), acc))
      setEmpty
      fds

  (* ---- Darwen (1998) Projection (defined before candidateKeys so indirect FDs work too) ---- *)

  fun propagateProject {universe : attr_set, keep : attr_set, fds : t} : t =
    if List.null fds orelse List.null keep then empty
    else
      let
        val constAttrs = setInter (closure (fds, setEmpty), keep)
        val outInit : fd list =
          if List.null constAttrs then []
          else [{lhs = setEmpty, rhs = constAttrs}]
      in
        if setEqual (constAttrs, keep) then
          canonicalizePairs outInit
        else
          let
            val allLhs =
              List.foldl (fn (fd, acc) => setUnion (#lhs fd, acc)) setEmpty fds
            val usefulLhs = setDiff (setInter (keep, allLhs), constAttrs)
            val m = List.length keep

            fun boundedFallback () =
              let
                val uList = usefulLhs
                val out : fd list ref = ref outInit
                val pairBudget = 4096
                val pairCount = ref 0

                fun addClosure lhs =
                  let
                    val c = setInter (closure (fds, lhs), keep)
                    val rhs = setDiff (c, lhs)
                  in
                    if List.null rhs then ()
                    else out := {lhs = lhs, rhs = rhs} :: !out
                  end

                (* Singletons *)
                val () = List.app (fn a => addClosure [a]) uList

                (* Pairs (bounded to avoid O(m^2 * |F|) blowup on very wide schemas) *)
                fun doPairs [] = ()
                  | doPairs (a :: rest) =
                      if !pairCount >= pairBudget then ()
                      else
                        let
                          fun step [] = ()
                            | step (b :: bs) =
                                if !pairCount >= pairBudget then ()
                                else (pairCount := !pairCount + 1; addClosure [a, b]; step bs)
                        in
                          step rest;
                          doPairs rest
                        end
                val () = doPairs uList

                (* Original FDs whose LHS lies inside keep (preserves composite keys > 24 cols) *)
                val () =
                  List.app
                    (fn {lhs, rhs = _} =>
                       if setSubset (lhs, keep) then addClosure lhs else ())
                    fds
              in
                canonicalCover (canonicalizePairs (!out))
              end
          in
            if m > maxExactProjectAttrs then
              boundedFallback ()
            else
              let
                (* Exact BFS lattice cover over bitmasks of `usefulLhs` (k <= 24) *)
                val uVec = Vector.fromList usefulLhs
                val k = Vector.length uVec
                val keepVec = Vector.fromList keep
                val keepLen = Vector.length keepVec

                (* Map attribute -> bit in keepVec (0..keepLen-1) *)
                val keepBitTbl : int StringTable.table = StringTable.new (keepLen * 2 + 1)
                val () =
                  Vector.appi (fn (i, a) => StringTable.insert (keepBitTbl, a, i)) keepVec

                fun setToKeepMask (s : attr_set) : word =
                  List.foldl
                    (fn (a, w) =>
                       case StringTable.find (keepBitTbl, a) of
                         SOME idx => Word.orb (w, Word.<< (0w1, Word.fromInt idx))
                       | NONE => w)
                    0w0
                    s

                val fullKeepMask : word =
                  Word.- (Word.<< (0w1, Word.fromInt keepLen), 0w1)

                (* Bit index in uVec -> bit in keepVec *)
                val uToKeepBit : word vector =
                  Vector.tabulate (k, fn i =>
                    case StringTable.find (keepBitTbl, Vector.sub (uVec, i)) of
                      SOME idx => Word.<< (0w1, Word.fromInt idx)
                    | NONE => 0w0)

                fun maskToAttrList (mask : word) : attr_set =
                  let
                    fun go (i, acc) =
                      if i < 0 then acc
                      else if Word.andb (mask, Word.<< (0w1, Word.fromInt i)) <> 0w0 then
                        go (i - 1, Vector.sub (uVec, i) :: acc)
                      else
                        go (i - 1, acc)
                  in
                    go (k - 1, [])
                  end

                val out : fd list ref = ref outInit
                val stateBudget = 250000
                val visited = ref 0
                val overflowed = ref false

                (* Map mask -> closure keepMask for current level *)
                val levelMap : word IntTable.table ref = ref (IntTable.new 32)
                val frontier : (word * int) list ref = ref []

                (* Seed size 1 *)
                fun initSize1 i =
                  if i >= k then ()
                  else
                    let
                      val mask = Word.<< (0w1, Word.fromInt i)
                      val lhs = [Vector.sub (uVec, i)]
                      val c = setInter (closure (fds, lhs), keep)
                      val cMask = setToKeepMask c
                      val rhs = setDiff (c, lhs)
                    in
                      visited := !visited + 1;
                      if not (List.null rhs) then
                        out := {lhs = lhs, rhs = rhs} :: !out
                      else ();
                      if cMask <> fullKeepMask then
                        (IntTable.insert (!levelMap, Word.toInt mask, cMask);
                         frontier := (mask, i) :: !frontier)
                      else ();
                      initSize1 (i + 1)
                    end

                val () = initSize1 0

                fun subsetBits (mask : word) : (int * word) list =
                  let
                    fun go (i, acc) =
                      if i >= k then acc
                      else
                        let
                          val b = Word.<< (0w1, Word.fromInt i)
                        in
                          if Word.andb (mask, b) <> 0w0 then go (i + 1, (i, b) :: acc)
                          else go (i + 1, acc)
                        end
                  in
                    go (0, [])
                  end

                fun allSubsetsSurviveAndNonRedundant (mask : word, prevMap : word IntTable.table) : bool =
                  let
                    fun check [] = true
                      | check ((uIdx, b) :: rest) =
                          let
                            val sub = Word.xorb (mask, b)
                          in
                            case IntTable.find (prevMap, Word.toInt sub) of
                              NONE => false
                            | SOME subCMask =>
                                (* Check if the dropped attribute is already in sub's closure! *)
                                let
                                  val kBit = Vector.sub (uToKeepBit, uIdx)
                                in
                                  if Word.andb (subCMask, kBit) <> 0w0 then false
                                  else check rest
                                end
                          end
                  in
                    check (subsetBits mask)
                  end

                fun bfs () =
                  if List.null (!frontier) orelse !overflowed then ()
                  else
                    let
                      val prevFrontier = List.rev (!frontier)
                      val prevMap = !levelMap
                      val nextMap = IntTable.new (List.length prevFrontier * 2 + 16)
                      val nextFrontier : (word * int) list ref = ref []

                      fun expandItem (prevMask, maxIdx) =
                        let
                          fun tryBit j =
                            if j >= k orelse !overflowed then ()
                            else if !visited >= stateBudget then
                              overflowed := true
                            else
                              let
                                val candMask = Word.orb (prevMask, Word.<< (0w1, Word.fromInt j))
                              in
                                if allSubsetsSurviveAndNonRedundant (candMask, prevMap) then
                                  let
                                    val lhs = maskToAttrList candMask
                                    val c = setInter (closure (fds, lhs), keep)
                                    val cMask = setToKeepMask c
                                    val rhs = setDiff (c, lhs)
                                  in
                                    visited := !visited + 1;
                                    if not (List.null rhs) then
                                      out := {lhs = lhs, rhs = rhs} :: !out
                                    else ();
                                    if cMask <> fullKeepMask then
                                      (IntTable.insert (nextMap, Word.toInt candMask, cMask);
                                       nextFrontier := (candMask, j) :: !nextFrontier)
                                    else ()
                                  end
                                else ();
                                tryBit (j + 1)
                              end
                        in
                          tryBit (maxIdx + 1)
                        end
                    in
                      List.app expandItem prevFrontier;
                      levelMap := nextMap;
                      frontier := !nextFrontier;
                      bfs ()
                    end

                val () = bfs ()
              in
                if !overflowed then
                  let
                    (* Ensure all original FDs within keep are also covered before canonicalizing *)
                    val () =
                      List.app
                        (fn {lhs, rhs = _} =>
                           if setSubset (lhs, keep) then
                             let
                               val c = setInter (closure (fds, lhs), keep)
                               val rhs = setDiff (c, lhs)
                             in
                               if List.null rhs then ()
                               else out := {lhs = lhs, rhs = rhs} :: !out
                             end
                           else ())
                        fds
                  in
                    canonicalCover (canonicalizePairs (!out))
                  end
                else
                  canonicalCover (canonicalizePairs (!out))
              end
          end
      end

  fun candidateKeys {universe : attr_set, fds : t, maxKeys : int} : attr_set list =
    if maxKeys <= 0 then []
    else if List.null universe then [setEmpty]
    else
      let
        val allFdAttrs = allAttrsInFds fds
        val projFds =
          if setSubset (allFdAttrs, universe) then canonicalCover fds
          else propagateProject {universe = setUnion (universe, allFdAttrs), keep = universe, fds = fds}
        val constAttrs = setInter (closure (projFds, setEmpty), universe)
      in
        if setEqual (constAttrs, universe) then
          [setEmpty]
        else
          let
            val allRhs =
              List.foldl (fn ({rhs, ...}, acc) => setUnion (rhs, acc)) setEmpty projFds
            val core = setDiff (setDiff (universe, allRhs), constAttrs)
            val workUniverse = setDiff (universe, constAttrs)

            fun minimize (s : attr_set) : attr_set =
              let
                fun tryDrop ([], cur) = cur
                  | tryDrop (a :: rest, cur) =
                      if setMember (core, a) then tryDrop (rest, cur)
                      else
                        let
                          val cand = deleteAttr (cur, a)
                        in
                          if isSuperkey ({universe = universe, fds = projFds}, cand) then
                            tryDrop (rest, cand)
                          else
                            tryDrop (rest, cur)
                        end
              in
                tryDrop (s, s)
              end

            val unitRules : (attr_set * attr) list =
              List.foldr
                (fn ({lhs, rhs}, acc) =>
                   let
                     val lhs' = setDiff (lhs, constAttrs)
                   in
                     List.foldr (fn (b, a2) => (lhs', b) :: a2) acc rhs
                   end)
                []
                projFds

            val k0 = minimize workUniverse
            val found : attr_set list ref = ref [k0]
            val foundCount : int ref = ref 1
            val q : attr_set Queue.t ref = ref (Queue.fromList [k0])

            fun containsAnyFound (s : attr_set) : bool =
              List.exists (fn k => setSubset (k, s)) (!found)

            fun loop () =
              if !foundCount >= maxKeys then ()
              else
                case Queue.dequeue (!q) of
                  NONE => ()
                | SOME (k, qRest) =>
                    let
                      val () = q := qRest
                      fun stepRules [] = ()
                        | stepRules ((lhs, b) :: rest) =
                            if !foundCount >= maxKeys then ()
                            else if not (setMember (k, b)) then
                              stepRules rest
                            else
                              let
                                val s = setUnion (lhs, deleteAttr (k, b))
                              in
                                if not (containsAnyFound s)
                                   andalso isSuperkey ({universe = universe, fds = projFds}, s) then
                                  let
                                    val kNew = minimize s
                                  in
                                    if not (containsAnyFound kNew) then
                                      (found := kNew :: !found;
                                       foundCount := !foundCount + 1;
                                       q := Queue.enqueue (!q, kNew))
                                    else ();
                                    stepRules rest
                                  end
                                else
                                  stepRules rest
                              end
                    in
                      stepRules unitRules;
                      loop ()
                    end

            val () = loop ()
          in
            ListSort.sort cmpAttrSet (!found)
          end
      end

  fun restrictToUniverse (universe : attr_set, fds : t) : t =
    let
      val allFdAttrs = allAttrsInFds fds
    in
      if setSubset (allFdAttrs, universe) then fds
      else propagateProject {universe = setUnion (universe, allFdAttrs), keep = universe, fds = fds}
    end

  fun isBcnf {universe : attr_set, fds : t} : bool =
    let
      val fds' = restrictToUniverse (universe, fds)
    in
      List.all
        (fn {lhs, rhs} =>
           let
             val rhsNonTrivial = setDiff (rhs, lhs)
           in
             List.null rhsNonTrivial
             orelse isSuperkey ({universe = universe, fds = fds'}, lhs)
           end)
        fds'
    end

  fun is3nf {universe : attr_set, fds : t} : bool =
    let
      val fds' = restrictToUniverse (universe, fds)
      val nonBcnfRhs : attr_set list =
        List.foldr
          (fn ({lhs, rhs}, acc) =>
             let
               val rhsNonTrivial = setDiff (rhs, lhs)
             in
               if List.null rhsNonTrivial
                  orelse isSuperkey ({universe = universe, fds = fds'}, lhs) then
                 acc
               else
                 rhsNonTrivial :: acc
             end)
          []
          fds'
    in
      if List.null nonBcnfRhs then true
      else
        let
          val keys = candidateKeys {universe = universe, fds = fds', maxKeys = 10000}
          val primes = List.foldl setUnion setEmpty keys
        in
          List.all (fn rhsNT => setSubset (rhsNT, primes)) nonBcnfRhs
        end
    end

  (* ---- Remaining Darwen (1998) Algebraic Propagation Operators ---- *)

  fun propagateSelect (fds : t, hints : select_hint list) : t =
    let
      val extra =
        List.foldr
          (fn (ConstEq a, acc) =>
                {lhs = setEmpty, rhs = [a]} :: acc
            | (AttrEq (a, b), acc) =>
                if a = b then acc
                else {lhs = [a], rhs = [b]} :: {lhs = [b], rhs = [a]} :: acc)
          []
          hints
    in
      canonicalizePairs (fds @ extra)
    end

  fun propagateExtend {fds : t, deps : attr_set, newAttr : attr} : t =
    canonicalizePairs ({lhs = deps, rhs = [newAttr]} :: fds)

  fun propagateRename {fds : t, mapping : (attr * attr) list} : t =
    if List.null mapping orelse List.null fds then fds
    else
      let
        val tbl : attr StringTable.table = StringTable.new (List.length mapping * 2 + 4)
        val () = List.app (fn (oldN, newN) => StringTable.insert (tbl, oldN, newN)) mapping
        fun ren a =
          case StringTable.find (tbl, a) of
            SOME b => b
          | NONE => a
        fun renSet s = setFromList (List.map ren s)
      in
        canonicalizePairs
          (List.map (fn {lhs, rhs} => {lhs = renSet lhs, rhs = renSet rhs}) fds)
      end

  fun propagateJoin {left : t, right : t, eqPairs : (attr * attr) list} : t =
    let
      val eqFds =
        List.foldr
          (fn ((lAttr, rAttr), acc) =>
             if lAttr = rAttr then acc
             else {lhs = [lAttr], rhs = [rAttr]} :: {lhs = [rAttr], rhs = [lAttr]} :: acc)
          []
          eqPairs
    in
      canonicalizePairs (left @ right @ eqFds)
    end

  fun propagateUnion {universe = _ : attr_set, left = _ : t, right = _ : t} : t =
    empty

  fun propagateGroup {universe : attr_set, by : attr_set, aggs : attr_set, fds : t} : t =
    let
      val projFds = propagateProject {universe = universe, keep = by, fds = fds}
    in
      canonicalizePairs ({lhs = by, rhs = aggs} :: projFds)
    end

  fun propagateLeftJoin {left : t, leftAttrs : attr_set} : t =
    let
      val restricted =
        List.foldr
          (fn ({lhs, rhs}, acc) =>
             if setSubset (lhs, leftAttrs) then
               let
                 val rhs' = setInter (rhs, leftAttrs)
               in
                 if List.null rhs' then acc
                 else {lhs = lhs, rhs = rhs'} :: acc
               end
             else
               acc)
          []
          left
    in
      canonicalizePairs restricted
    end

  (* ---- Empirical Row Verification ---- *)

  fun verifyOnRows {fds : t, get : 'r * attr -> string} (rows : 'r list) : (fd * 'r * 'r) option =
    if List.null fds then NONE
    else
      case rows of
        [] => NONE
      | [_] => NONE
      | _ =>
          let
            fun encodeVals (r : 'r, attrs : attr list) : string =
              String.concat
                (List.map
                   (fn a =>
                      let
                        val v = get (r, a)
                      in
                        Int.toString (String.size v) ^ ":" ^ v
                      end)
                   attrs)

            fun checkFd (fd as {lhs, rhs} : fd) : (fd * 'r * 'r) option =
              let
                val tbl : ('r * string list) StringTable.table =
                  StringTable.new (Int.min (List.length rows * 2 + 4, 4096))
                fun visit [] = NONE
                  | visit (r :: rest) =
                      let
                        val k = encodeVals (r, lhs)
                        val rVals = List.map (fn b => get (r, b)) rhs
                      in
                        case StringTable.find (tbl, k) of
                          NONE => (StringTable.insert (tbl, k, (r, rVals)); visit rest)
                        | SOME (r1, rVals1) =>
                            if rVals = rVals1 then visit rest
                            else SOME (fd, r1, r)
                      end
              in
                visit rows
              end

            fun checkAll [] = NONE
              | checkAll (fd :: rest) =
                  case checkFd fd of
                    SOME v => SOME v
                  | NONE => checkAll rest
          in
            checkAll fds
          end
end
