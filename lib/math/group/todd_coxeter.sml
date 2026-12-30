(* Havas/ACE-style Todd-Coxeter coset enumeration (Magma V2.30 Chapter `H80`)
   with HLT, Felsch, and Hybrid strategies, coincidence processing, Sims table
   standardization, Schreier transversals, right-action permutation conversion,
   and Sims' Low-Index Subgroups backtrack search.

   Implements: TODD_COXETER where type fp_group = FpGroup.t and type word = FreeGroup.word and type perm_group = PermGroup.t *)
structure ToddCoxeter :>
  TODD_COXETER
    where type fp_group = FpGroup.t
    and type word = FreeGroup.word
    and type perm_group = PermGroup.t =
struct
  structure E = MathError
  structure FG = FreeGroup
  structure FPG = FpGroup
  structure PG = PermGroup

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  type fp_group = FPG.t
  type word = FG.word
  type perm_group = PG.t

  datatype strategy =
      Hlt
    | Felsch
    | Hybrid

  type coset_table = {
    numCosets : int,
    numGens : int,
    image : int vector vector,
    invImage : int vector vector
  }

  type partial_state = {
    definedCosets : int,
    activeCosets : int,
    maxCosetsReached : int
  }

  type enum_opts = {
    strategy : strategy,
    standardize : bool
  }

  type low_index_opts = {
    minIndex : int,
    maxIndex : int,
    normalOnly : bool
  }

  type low_index_entry = {
    index : int,
    subgroupGens : word list,
    cosetTable : coset_table,
    isNormal : bool
  }

  (* ---- Column / relator helpers ---- *)

  fun letterToCol (x : int) : int =
    if x > 0 then 2 * (x - 1) else 2 * (~x - 1) + 1

  fun invCol (c : int) : int =
    if c mod 2 = 0 then c + 1 else c - 1

  fun invertColVec (w : int vector) : int vector =
    let
      val len = Vector.length w
    in
      Vector.tabulate (len, fn i => invCol (Vector.sub (w, len - 1 - i)))
    end

  fun rotateColVec (w : int vector, shift : int) : int vector =
    let
      val len = Vector.length w
    in
      Vector.tabulate (len, fn i => Vector.sub (w, (i + shift) mod len))
    end

  fun cmpIntVec (a : int vector, b : int vector) : order =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      case Int.compare (la, lb) of
        EQUAL =>
          let
            fun go i =
              if i >= la then EQUAL
              else
                case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun wordToCols (w : word) : int vector =
    Vector.map letterToCol (FG.toRaw w)

  fun cyclicReduceCols (w : int vector) : int vector =
    let
      val len = Vector.length w
      val half = len div 2
      fun cancel k =
        if k >= half then k
        else if Vector.sub (w, k) = invCol (Vector.sub (w, len - 1 - k)) then cancel (k + 1)
        else k
      val k = cancel 0
    in
      Vector.tabulate (len - 2 * k, fn i => Vector.sub (w, k + i))
    end

  (* Build Felsch cyclic-shift index: relsByFirst[col] = distinct cyclic shifts of r and r^-1 starting with col. *)
  fun buildFelschIndex (cols : int, rels : int vector list) : int vector list vector * int list =
    let
      val len1 =
        ListSort.sortUnique Int.compare
          (List.foldl
            (fn (r, acc) =>
              if Vector.length r = 1 then
                let val c = Vector.sub (r, 0) in c :: invCol c :: acc end
              else acc)
            [] rels)
      val buckets = Array.array (cols, [])
      fun addShift (v : int vector) : unit =
        if Vector.length v < 2 then ()
        else
          let
            val first = Vector.sub (v, 0)
          in
            Array.update (buckets, first, v :: Array.sub (buckets, first))
          end
      fun addRel (r : int vector) : unit =
        let
          val len = Vector.length r
          val ir = invertColVec r
          fun go i =
            if i >= len then ()
            else
              (addShift (rotateColVec (r, i));
               addShift (rotateColVec (ir, i));
               go (i + 1))
        in
          if len >= 2 then go 0 else ()
        end
      val () = List.app addRel rels
    in
      (Vector.tabulate (cols, fn c => ListSort.sortUnique cmpIntVec (Array.sub (buckets, c))),
       len1)
    end

  (* ---- Table validation, trace, standardization, transversal, and coset action ---- *)

  fun validateTableShape (oper : string, tbl : coset_table) : unit =
    let
      val m = #numCosets tbl
      val n = #numGens tbl
    in
      if m < 1 orelse n < 0 then
        E.raiseError (E.Domain, oper, "invalid coset table dimensions")
      else if Vector.length (#image tbl) <> m orelse Vector.length (#invImage tbl) <> m then
        E.raiseError (E.Domain, oper, "coset table row count mismatch")
      else
        let
          fun checkRow c =
            if c >= m then ()
            else if Vector.length (Vector.sub (#image tbl, c)) <> n
                    orelse Vector.length (Vector.sub (#invImage tbl, c)) <> n then
              E.raiseError (E.Domain, oper, "coset table column count mismatch")
            else checkRow (c + 1)
        in
          checkRow 0
        end
    end

  fun validateCompleteTable (oper : string, tbl : coset_table) : unit =
    let
      val () = validateTableShape (oper, tbl)
      val m = #numCosets tbl
      val n = #numGens tbl
      fun checkEntry (c, g) =
        if c >= m then ()
        else if g >= n then checkEntry (c + 1, 0)
        else
          let
            val d = Vector.sub (Vector.sub (#image tbl, c), g)
            val e = Vector.sub (Vector.sub (#invImage tbl, c), g)
          in
            if d < 0 orelse d >= m orelse e < 0 orelse e >= m then
              E.raiseError (E.Domain, oper, "coset table is incomplete or has out-of-range entry")
            else if Vector.sub (Vector.sub (#invImage tbl, d), g) <> c
                    orelse Vector.sub (Vector.sub (#image tbl, e), g) <> c then
              E.raiseError (E.Domain, oper, "coset table image and invImage are inconsistent")
            else
              checkEntry (c, g + 1)
          end
    in
      checkEntry (0, 0)
    end

  fun traceWord (tbl : coset_table, startCoset : int, w : word) : int option =
    let
      val m = #numCosets tbl
      val n = #numGens tbl
      val raw = FG.toRaw w
      val len = Vector.length raw
      fun go (i, c) =
        if i >= len then SOME c
        else
          let
            val x = Vector.sub (raw, i)
          in
            if x > 0 andalso x <= n then
              let val nxt = Vector.sub (Vector.sub (#image tbl, c), x - 1)
              in if nxt < 0 orelse nxt >= m then NONE else go (i + 1, nxt) end
            else if x < 0 andalso ~x <= n then
              let val nxt = Vector.sub (Vector.sub (#invImage tbl, c), ~x - 1)
              in if nxt < 0 orelse nxt >= m then NONE else go (i + 1, nxt) end
            else NONE
          end
    in
      if startCoset < 0 orelse startCoset >= m then NONE
      else if Vector.length (#image tbl) <> m orelse Vector.length (#invImage tbl) <> m then NONE
      else go (0, startCoset)
    end

  fun isStandard (tbl : coset_table) : bool =
    let
      val m = #numCosets tbl
      val n = #numGens tbl
    in
      if m < 1 orelse n < 0
         orelse Vector.length (#image tbl) <> m
         orelse Vector.length (#invImage tbl) <> m then false
      else
        let
          val seen = Array.array (m, false)
          val () = Array.update (seen, 0, true)
          fun visit (d : int, nextId : int) : int option =
            if d < 0 then SOME nextId
            else if d >= m then NONE
            else if Array.sub (seen, d) then SOME nextId
            else if d = nextId then
              (Array.update (seen, d, true); SOME (nextId + 1))
            else NONE
          fun scan (c, g, nextId) =
            if c >= m then nextId = m
            else if c >= nextId then false
            else if g >= n then scan (c + 1, 0, nextId)
            else
              let
                val d1 = Vector.sub (Vector.sub (#image tbl, c), g)
                val d2 = Vector.sub (Vector.sub (#invImage tbl, c), g)
              in
                case visit (d1, nextId) of
                  NONE => false
                | SOME next1 =>
                    (case visit (d2, next1) of
                       NONE => false
                     | SOME next2 => scan (c, g + 1, next2))
              end
        in
          scan (0, 0, 1)
        end
    end

  fun standardize (tbl : coset_table) : coset_table =
    let
      val () = validateTableShape ("ToddCoxeter.standardize", tbl)
      val m = #numCosets tbl
      val n = #numGens tbl
      val oldToNew = Array.array (m, ~1)
      val newToOld = Array.array (m, ~1)
      val () = Array.update (oldToNew, 0, 0)
      val () = Array.update (newToOld, 0, 0)

      fun assign (oldC : int, nextId : int) : int =
        if oldC < 0 orelse oldC >= m then nextId
        else if Array.sub (oldToNew, oldC) <> ~1 then nextId
        else
          (Array.update (oldToNew, oldC, nextId);
           Array.update (newToOld, nextId, oldC);
           nextId + 1)

      fun bfs (curNew : int, nextId : int) : int =
        if curNew >= m then nextId
        else if curNew >= nextId then
          (* Disconnected component fallback: pick smallest unassigned old coset *)
          let
            fun findUnassigned i =
              if i >= m then nextId
              else if Array.sub (oldToNew, i) = ~1 then assign (i, nextId)
              else findUnassigned (i + 1)
            val next1 = findUnassigned 0
          in
            if next1 = nextId then nextId else bfs (curNew, next1)
          end
        else
          let
            val oldC = Array.sub (newToOld, curNew)
            fun scanG (g, nid) =
              if g >= n then nid
              else
                let
                  val nid1 = assign (Vector.sub (Vector.sub (#image tbl, oldC), g), nid)
                  val nid2 = assign (Vector.sub (Vector.sub (#invImage tbl, oldC), g), nid1)
                in
                  scanG (g + 1, nid2)
                end
            val nextId' = scanG (0, nextId)
          in
            bfs (curNew + 1, nextId')
          end

      val _ = bfs (0, 1)
      fun mapEntry v = if v < 0 orelse v >= m then ~1 else Array.sub (oldToNew, v)
      val newImg =
        Vector.tabulate (m, fn newC =>
          let val oldC = Array.sub (newToOld, newC)
          in Vector.tabulate (n, fn g => mapEntry (Vector.sub (Vector.sub (#image tbl, oldC), g)))
          end)
      val newInv =
        Vector.tabulate (m, fn newC =>
          let val oldC = Array.sub (newToOld, newC)
          in Vector.tabulate (n, fn g => mapEntry (Vector.sub (Vector.sub (#invImage tbl, oldC), g)))
          end)
    in
      {numCosets = m, numGens = n, image = newImg, invImage = newInv}
    end

  fun cosetRepresentatives (tbl : coset_table) : word vector =
    let
      val () = validateCompleteTable ("ToddCoxeter.cosetRepresentatives", tbl)
      val m = #numCosets tbl
      val n = #numGens tbl
      val fg = FG.make n
      val visited = Array.array (m, false)
      val reps = Array.array (m, FG.identity fg)
      val () = Array.update (visited, 0, true)

      fun bfs (q, count) =
        case Queue.dequeue q of
          NONE => count
        | SOME (c, q1) =>
            let
              val repC = Array.sub (reps, c)
              fun scanG (g, qa, cnt) =
                if g >= n then (qa, cnt)
                else
                  let
                    val d1 = Vector.sub (Vector.sub (#image tbl, c), g)
                    val (qa1, cnt1) =
                      if not (Array.sub (visited, d1)) then
                        (Array.update (visited, d1, true);
                         Array.update (reps, d1, FG.mul (repC, FG.generator (fg, g + 1)));
                         (Queue.enqueue (qa, d1), cnt + 1))
                      else (qa, cnt)
                    val d2 = Vector.sub (Vector.sub (#invImage tbl, c), g)
                    val (qa2, cnt2) =
                      if not (Array.sub (visited, d2)) then
                        (Array.update (visited, d2, true);
                         Array.update (reps, d2, FG.mul (repC, FG.inv (FG.generator (fg, g + 1))));
                         (Queue.enqueue (qa1, d2), cnt1 + 1))
                      else (qa1, cnt1)
                  in
                    scanG (g + 1, qa2, cnt2)
                  end
              val (q2, count') = scanG (0, q1, count)
            in
              bfs (q2, count')
            end

      val reached = bfs (Queue.enqueue (Queue.empty, 0), 1)
    in
      if reached <> m then
        E.raiseError
          (E.Domain, "ToddCoxeter.cosetRepresentatives",
           "coset table is not transitive (disconnected cosets)")
      else
        Vector.tabulate (m, fn i => Array.sub (reps, i))
    end

  fun cosetAction (tbl : coset_table) : {permGroup : perm_group, genImages : Perm.t vector} =
    let
      val () = validateCompleteTable ("ToddCoxeter.cosetAction", tbl)
      val m = #numCosets tbl
      val n = #numGens tbl
      val genImages =
        Vector.tabulate (n, fn g =>
          Perm.fromImages (Vector.tabulate (m, fn c =>
            Vector.sub (Vector.sub (#image tbl, c), g) + 1)))
      val genList = Vector.foldr (op ::) [] genImages
      val pg = PG.fromGens GroupBudget.default (m, genList)
    in
      {permGroup = pg, genImages = genImages}
    end

  (* ---- Todd-Coxeter enumeration (Hlt, Felsch, Hybrid) ---- *)

  fun enumerate (bdg : budget) (opts : enum_opts) (g : fp_group, subGens : word list)
      : (coset_table, partial_state) E.decision =
    let
      val fg = FPG.freeGroup g
      val n = FG.rank fg
      val maxC = #maxCosets bdg
      val () =
        List.app
          (fn h =>
            (ignore (FG.fromRaw (fg, FG.toRaw h)))
            handle E.Error {kind, msg, ...} =>
              E.raiseError (kind, "ToddCoxeter.enumerate", msg))
          subGens
    in
      if maxC < 1 then
        E.Undetermined
          {reason = "maxCosets budget must be >= 1",
           partial = {definedCosets = 0, activeCosets = 0, maxCosetsReached = 0}}
      else if n = 0 then
        E.Decided {
          numCosets = 1,
          numGens = 0,
          image = Vector.fromList [Vector.fromList []],
          invImage = Vector.fromList [Vector.fromList []]
        }
      else
        let
          val cols = 2 * n
          val rawRels =
            List.foldr
              (fn (r, acc) =>
                let val rc = cyclicReduceCols (wordToCols r)
                in if Vector.length rc = 0 then acc else rc :: acc end)
              [] (FPG.relators g)
          val subCols =
            List.foldr
              (fn (h, acc) =>
                let val hc = wordToCols h
                in if Vector.length hc = 0 then acc else hc :: acc end)
              [] subGens
          val (felschIdx, len1Cols) = buildFelschIndex (cols, rawRels)
          val maxTotalDefs = Int.max (4 * maxC, maxC + 1024)
          val initCap = Int.min (Int.max (64, Int.min (maxC + 1, 256)), maxTotalDefs + 1)

          (* stateArr: 0=cap, 1=nextId, 2=active, 3=defined, 4=maxReached, 5=aborted *)
          val stateArr = Array.array (6, 0)
          val () = Array.update (stateArr, 0, initCap)
          val () = Array.update (stateArr, 1, 1)
          val () = Array.update (stateArr, 2, 1)
          val () = Array.update (stateArr, 3, 1)
          val () = Array.update (stateArr, 4, 1)

          val tblBox = Array.array (1, Array.array (initCap * cols, ~1))
          val parBox = Array.array (1, Array.tabulate (initCap, fn i => i))
          val dedBox = Array.array (1, Queue.empty : (int * int) Queue.t)

          fun getT (c, col) = Array.sub (Array.sub (tblBox, 0), c * cols + col)
          fun setT (c, col, v) = Array.update (Array.sub (tblBox, 0), c * cols + col, v)
          fun getPar c = Array.sub (Array.sub (parBox, 0), c)
          fun setPar (c, v) = Array.update (Array.sub (parBox, 0), c, v)
          fun pushDed (c, col) =
            Array.update (dedBox, 0, Queue.enqueue (Array.sub (dedBox, 0), (c, col)))
          fun popDed () =
            case Queue.dequeue (Array.sub (dedBox, 0)) of
              NONE => NONE
            | SOME (item, q') => (Array.update (dedBox, 0, q'); SOME item)

          fun findRep c =
            let
              val p = getPar c
            in
              if p = c then c
              else
                let
                  val r = findRep p
                  val () = setPar (c, r)
                in
                  r
                end
            end

          fun isLive c = getPar c = c

          fun recordEdge (a, col, b, recordDed : bool) : unit =
            (setT (a, col, b);
             setT (b, invCol col, a);
             if recordDed then pushDed (a, col) else ())

          fun applyLen1 (c : int, recordDed : bool) : unit =
            List.app
              (fn col =>
                if getT (c, col) = ~1 andalso getT (c, invCol col) = ~1 then
                  recordEdge (c, col, c, recordDed)
                else ())
              len1Cols

          fun growIfNeeded () : bool =
            let
              val cap = Array.sub (stateArr, 0)
              val nextId = Array.sub (stateArr, 1)
              val active = Array.sub (stateArr, 2)
            in
              if active >= maxC then false
              else if nextId >= maxTotalDefs then false
              else if nextId < cap then true
              else
                let
                  val newCap = Int.min (cap * 2, maxTotalDefs + 1)
                  val oldT = Array.sub (tblBox, 0)
                  val oldP = Array.sub (parBox, 0)
                  val newT = Array.tabulate (newCap * cols, fn idx =>
                    if idx < cap * cols then Array.sub (oldT, idx) else ~1)
                  val newP = Array.tabulate (newCap, fn i =>
                    if i < cap then Array.sub (oldP, i) else i)
                  val () = Array.update (tblBox, 0, newT)
                  val () = Array.update (parBox, 0, newP)
                  val () = Array.update (stateArr, 0, newCap)
                in
                  true
                end
            end

          fun defineCoset (recordDed : bool) : int option =
            if not (growIfNeeded ()) then
              (Array.update (stateArr, 5, 1); NONE)
            else
              let
                val d = Array.sub (stateArr, 1)
                val act' = Array.sub (stateArr, 2) + 1
                val () = Array.update (stateArr, 1, d + 1)
                val () = Array.update (stateArr, 2, act')
                val () = Array.update (stateArr, 3, Array.sub (stateArr, 3) + 1)
                val () =
                  if act' > Array.sub (stateArr, 4) then
                    Array.update (stateArr, 4, act')
                  else ()
                val () = setPar (d, d)
                val () = applyLen1 (d, recordDed)
              in
                SOME d
              end

          fun merge (c1 : int, c2 : int, q : int Queue.t) : int Queue.t =
            let
              val r1 = findRep c1
              val r2 = findRep c2
            in
              if r1 = r2 then q
              else
                let
                  val (lo, hi) = if r1 < r2 then (r1, r2) else (r2, r1)
                  val () = setPar (hi, lo)
                  val () = Array.update (stateArr, 2, Array.sub (stateArr, 2) - 1)
                in
                  Queue.enqueue (q, hi)
                end
            end

          fun processCoincidences (recordDed : bool) (q : int Queue.t) : unit =
            case Queue.dequeue q of
              NONE => ()
            | SOME (gamma, q1) =>
                let
                  fun scanCol (x, qa) =
                    if x >= cols then qa
                    else
                      let
                        val delta = getT (gamma, x)
                      in
                        if delta = ~1 then scanCol (x + 1, qa)
                        else
                          let
                            val ix = invCol x
                            val () = setT (gamma, x, ~1)
                            val () = setT (delta, ix, ~1)
                            val mu = findRep gamma
                            val nu = findRep delta
                            val tMu = getT (mu, x)
                          in
                            if tMu <> ~1 then
                              scanCol (x + 1, merge (tMu, nu, qa))
                            else
                              let
                                val tNu = getT (nu, ix)
                              in
                                if tNu <> ~1 then
                                  scanCol (x + 1, merge (tNu, mu, qa))
                                else
                                  (recordEdge (mu, x, nu, recordDed);
                                   scanCol (x + 1, qa))
                              end
                          end
                      end
                  val q2 = scanCol (0, q1)
                in
                  processCoincidences recordDed q2
                end

          (* Pure scan (no coset definitions): yields deductions or coincidences. *)
          fun scanOnly (recordDed : bool) (startC : int, w : int vector) : unit =
            let
              val len = Vector.length w
              val c0 = findRep startC
            in
              if len = 0 then ()
              else
                let
                  fun fwd (i, f) =
                    if i >= len then (i, f)
                    else
                      let val nxt = getT (f, Vector.sub (w, i))
                      in if nxt = ~1 then (i, f) else fwd (i + 1, nxt) end
                  val (i, f) = fwd (0, c0)
                in
                  if i = len then
                    if f <> c0 then
                      processCoincidences recordDed (merge (f, c0, Queue.empty))
                    else ()
                  else
                    let
                      fun bwd (j, b) =
                        if j < i then (j, b)
                        else
                          let val nxt = getT (b, invCol (Vector.sub (w, j)))
                          in if nxt = ~1 then (j, b) else bwd (j - 1, nxt) end
                      val (j, b) = bwd (len - 1, c0)
                    in
                      if j < i then
                        processCoincidences recordDed (merge (f, b, Queue.empty))
                      else if j = i then
                        recordEdge (f, Vector.sub (w, i), b, recordDed)
                      else ()
                    end
                end
            end

          fun drainDeductions () : unit =
            case popDed () of
              NONE => ()
            | SOME (a, col) =>
                let
                  val ra = findRep a
                  val b = getT (ra, col)
                in
                  if b = ~1 then drainDeductions ()
                  else
                    let
                      val rb = findRep b
                      val () =
                        List.app (fn w => scanOnly true (ra, w))
                          (Vector.sub (felschIdx, col))
                      val () =
                        List.app (fn w => scanOnly true (rb, w))
                          (Vector.sub (felschIdx, invCol col))
                    in
                      drainDeductions ()
                    end
                end

          fun scanAndFill (recordDed : bool) (startC : int, w : int vector) : bool =
            let
              val len = Vector.length w
              fun loop c0 =
                if len = 0 then true
                else
                  let
                    fun fwd (i, f) =
                      if i >= len then (i, f)
                      else
                        let val nxt = getT (f, Vector.sub (w, i))
                        in if nxt = ~1 then (i, f) else fwd (i + 1, nxt) end
                    val (i, f) = fwd (0, c0)
                  in
                    if i = len then
                      if f <> c0 then
                        (processCoincidences recordDed (merge (f, c0, Queue.empty)); true)
                      else true
                    else
                      let
                        fun bwd (j, b) =
                          if j < i then (j, b)
                          else
                            let val nxt = getT (b, invCol (Vector.sub (w, j)))
                            in if nxt = ~1 then (j, b) else bwd (j - 1, nxt) end
                        val (j, b) = bwd (len - 1, c0)
                      in
                        if j < i then
                          (processCoincidences recordDed (merge (f, b, Queue.empty)); true)
                        else if j = i then
                          (recordEdge (f, Vector.sub (w, i), b, recordDed); true)
                        else
                          case defineCoset recordDed of
                            NONE => false
                          | SOME d =>
                              (recordEdge (f, Vector.sub (w, i), d, recordDed);
                               loop (findRep c0))
                      end
                  end
            in
              loop (findRep startC)
            end

          fun scanAllSub (recordDed : bool) [] = true
            | scanAllSub recordDed (h :: rest) =
                scanAndFill recordDed (0, h)
                andalso (if recordDed then drainDeductions () else ();
                         scanAllSub recordDed rest)

          (* Strategy 1: Pure HLT *)
          fun runHlt () : bool =
            let
              val () = applyLen1 (0, false)
              fun scanRels (c, []) = true
                | scanRels (c, r :: rest) =
                    if not (isLive c) then true
                    else scanAndFill false (c, r) andalso scanRels (c, rest)
              fun closeRow (c, col) =
                if col >= cols orelse not (isLive c) then true
                else if getT (c, col) <> ~1 then closeRow (c, col + 1)
                else
                  case defineCoset false of
                    NONE => false
                  | SOME d => (recordEdge (c, col, d, false); closeRow (c, col + 1))
              fun loop c =
                if c >= Array.sub (stateArr, 1) then true
                else if not (isLive c) then loop (c + 1)
                else if not (scanRels (c, rawRels)) then false
                else if not (closeRow (c, 0)) then false
                else loop (c + 1)
            in
              scanAllSub false subCols andalso loop 0
            end

          (* Strategy 2: Pure Felsch *)
          fun runFelsch () : bool =
            let
              val () = applyLen1 (0, true)
              fun findEmpty (c, col) =
                if c >= Array.sub (stateArr, 1) then NONE
                else if not (isLive c) then findEmpty (c + 1, 0)
                else if col >= cols then findEmpty (c + 1, 0)
                else if getT (c, col) = ~1 then SOME (c, col)
                else findEmpty (c, col + 1)
              fun loop scanRow =
                let
                  val () = drainDeductions ()
                in
                  case findEmpty (scanRow, 0) of
                    NONE => true
                  | SOME (c, col) =>
                      (case defineCoset true of
                         NONE => false
                       | SOME d =>
                           (recordEdge (c, col, d, true);
                            loop c))
                end
            in
              scanAllSub true subCols andalso loop 0
            end

          (* Strategy 3: Hybrid (HLT batch scanning interleaved with Felsch deduction draining) *)
          fun runHybrid () : bool =
            let
              val () = applyLen1 (0, true)
              fun scanRels (c, []) = true
                | scanRels (c, r :: rest) =
                    if not (isLive c) then true
                    else scanAndFill true (c, r) andalso (drainDeductions (); scanRels (c, rest))
              fun closeRow (c, col) =
                if col >= cols orelse not (isLive c) then true
                else if getT (c, col) <> ~1 then closeRow (c, col + 1)
                else
                  case defineCoset true of
                    NONE => false
                  | SOME d =>
                      (recordEdge (c, col, d, true);
                       drainDeductions ();
                       closeRow (c, col + 1))
              fun loop c =
                if c >= Array.sub (stateArr, 1) then true
                else if not (isLive c) then loop (c + 1)
                else if not (scanRels (c, rawRels)) then false
                else if not (closeRow (c, 0)) then false
                else loop (c + 1)
            in
              scanAllSub true subCols andalso loop 0
            end

          val ok =
            case #strategy opts of
              Hlt => runHlt ()
            | Felsch => runFelsch ()
            | Hybrid => runHybrid ()
        in
          if not ok orelse Array.sub (stateArr, 5) <> 0 then
            E.Undetermined
              {reason = "Todd-Coxeter enumeration exceeded maxCosets budget ("
                        ^ Int.toString maxC ^ ")",
               partial = {
                 definedCosets = Array.sub (stateArr, 3),
                 activeCosets = Array.sub (stateArr, 2),
                 maxCosetsReached = Array.sub (stateArr, 4)
               }}
          else
            let
              val nextId = Array.sub (stateArr, 1)
              val remap = Array.array (nextId, ~1)
              fun assign (c, idx) =
                if c >= nextId then idx
                else if isLive c then
                  (Array.update (remap, c, idx); assign (c + 1, idx + 1))
                else assign (c + 1, idx)
              val numC = assign (0, 0)
              val liveIds = Array.array (numC, 0)
              fun fillLive c =
                if c >= nextId then ()
                else
                  let val ni = Array.sub (remap, c)
                  in
                    if ni >= 0 then Array.update (liveIds, ni, c) else ();
                    fillLive (c + 1)
                  end
              val () = fillLive 0
              val img =
                Vector.tabulate (numC, fn i =>
                  let val oldC = Array.sub (liveIds, i)
                  in Vector.tabulate (n, fn gIdx =>
                       Array.sub (remap, findRep (getT (oldC, 2 * gIdx))))
                  end)
              val invImg =
                Vector.tabulate (numC, fn i =>
                  let val oldC = Array.sub (liveIds, i)
                  in Vector.tabulate (n, fn gIdx =>
                       Array.sub (remap, findRep (getT (oldC, 2 * gIdx + 1))))
                  end)
              val rawTable : coset_table = {
                numCosets = numC,
                numGens = n,
                image = img,
                invImage = invImg
              }
              val finalTable =
                if #standardize opts then standardize rawTable else rawTable
            in
              E.Decided finalTable
            end
        end
    end

  fun index (bdg : budget) (g : fp_group, subGens : word list) : (int, partial_state) E.decision =
    case enumerate bdg {strategy = Hybrid, standardize = false} (g, subGens) of
      E.Undetermined u => E.Undetermined u
    | E.Decided tbl => E.Decided (#numCosets tbl)

  (* ---- Sims Low-Index Subgroups backtrack search ---- *)

  fun extractSchreierSubgroupGens (fg : FG.t, tbl : coset_table) : word list =
    let
      val m = #numCosets tbl
      val n = #numGens tbl
      val visited = Array.array (m, false)
      val reps = Array.array (m, FG.identity fg)
      val isTree = Array.tabulate (m, fn _ => Array.array (n, false))
      val () = Array.update (visited, 0, true)

      fun bfs q =
        case Queue.dequeue q of
          NONE => ()
        | SOME (c, q1) =>
            let
              val repC = Array.sub (reps, c)
              fun scanG (gIdx, qa) =
                if gIdx >= n then qa
                else
                  let
                    val d1 = Vector.sub (Vector.sub (#image tbl, c), gIdx)
                    val qa1 =
                      if not (Array.sub (visited, d1)) then
                        (Array.update (visited, d1, true);
                         Array.update (reps, d1, FG.mul (repC, FG.generator (fg, gIdx + 1)));
                         Array.update (Array.sub (isTree, c), gIdx, true);
                         Queue.enqueue (qa, d1))
                      else qa
                    val d2 = Vector.sub (Vector.sub (#invImage tbl, c), gIdx)
                    val qa2 =
                      if not (Array.sub (visited, d2)) then
                        (Array.update (visited, d2, true);
                         Array.update (reps, d2, FG.mul (repC, FG.inv (FG.generator (fg, gIdx + 1))));
                         Array.update (Array.sub (isTree, d2), gIdx, true);
                         Queue.enqueue (qa1, d2))
                      else qa1
                  in
                    scanG (gIdx + 1, qa2)
                  end
            in
              bfs (scanG (0, q1))
            end

      val () = bfs (Queue.enqueue (Queue.empty, 0))

      fun collect (c, gIdx, acc) =
        if c >= m then acc
        else if gIdx >= n then collect (c + 1, 0, acc)
        else if Array.sub (Array.sub (isTree, c), gIdx) then collect (c, gIdx + 1, acc)
        else
          let
            val d = Vector.sub (Vector.sub (#image tbl, c), gIdx)
            val sWord =
              FG.mul (FG.mul (Array.sub (reps, c), FG.generator (fg, gIdx + 1)),
                      FG.inv (Array.sub (reps, d)))
          in
            if FG.isIdentity sWord then collect (c, gIdx + 1, acc)
            else collect (c, gIdx + 1, sWord :: acc)
          end

      val raw = collect (0, 0, [])
    in
      ListSort.sortUnique (fn (u, v) => cmpIntVec (FG.toRaw u, FG.toRaw v)) raw
    end

  fun lowIndexSubgroups (bdg : budget) (opts : low_index_opts) (g : fp_group)
      : (low_index_entry list, int) E.decision =
    let
      val minIdx = #minIndex opts
      val maxIdx = #maxIndex opts
      val normalOnly = #normalOnly opts
      val () =
        if minIdx < 1 orelse maxIdx < minIdx then
          E.raiseError
            (E.Domain, "ToddCoxeter.lowIndexSubgroups",
             "require 1 <= minIndex <= maxIndex, got minIndex="
             ^ Int.toString minIdx ^ ", maxIndex=" ^ Int.toString maxIdx)
        else ()
      val fg = FPG.freeGroup g
      val n = FG.rank fg
      val maxCosets = #maxCosets bdg
      val maxNodes = #maxBacktrackNodes bdg
      val maxSubs = #maxSubgroups bdg
    in
      if maxIdx > maxCosets then
        E.Undetermined
          {reason = "maxIndex " ^ Int.toString maxIdx
                    ^ " exceeds maxCosets budget (" ^ Int.toString maxCosets ^ ")",
           partial = 0}
      else if maxSubs < 0 orelse maxNodes < 0 then
        E.Undetermined {reason = "negative subgroup or backtrack budget", partial = 0}
      else if n = 0 then
        let
          val tbl : coset_table = {
            numCosets = 1,
            numGens = 0,
            image = Vector.fromList [Vector.fromList []],
            invImage = Vector.fromList [Vector.fromList []]
          }
          val entry : low_index_entry = {
            index = 1,
            subgroupGens = [],
            cosetTable = tbl,
            isNormal = true
          }
        in
          if minIdx <= 1 andalso 1 <= maxIdx then
            if maxSubs < 1 then
              E.Undetermined {reason = "maxSubgroups budget exceeded", partial = 0}
            else
              E.Decided [entry]
          else
            E.Decided []
        end
      else
        let
          val cols = 2 * n
          val rawRels =
            List.foldr
              (fn (r, acc) =>
                let val rc = cyclicReduceCols (wordToCols r)
                in if Vector.length rc = 0 then acc else rc :: acc end)
              [] (FPG.relators g)
          val (felschIdx, len1Cols) = buildFelschIndex (cols, rawRels)

          (* Compare re-rooted standard table starting at startC vs original table T (size curM x cols).
             Returns LESS if re-rooted table is strictly smaller (non-canonical!),
                     GREATER if strictly larger,
                     EQUAL if identical on all currently defined entries (or complete automorphism). *)
          fun compareStandardFrom (arr : int array, curM : int, startC : int) : order =
            let
              val mu = Array.array (curM, ~1)
              val nu = Array.array (curM, ~1)
              val () = Array.update (mu, startC, 0)
              val () = Array.update (nu, 0, startC)
              fun scan (alpha, x, nextNew) =
                if alpha >= curM then EQUAL
                else if alpha >= nextNew then EQUAL
                else if x >= cols then scan (alpha + 1, 0, nextNew)
                else
                  let
                    val origImg = Array.sub (arr, alpha * cols + x)
                    val beta = Array.sub (nu, alpha)
                    val altImg = Array.sub (arr, beta * cols + x)
                  in
                    if origImg = ~1 orelse altImg = ~1 then EQUAL
                    else
                      let
                        val m0 = Array.sub (mu, altImg)
                        val (mappedAlt, nextNew') =
                          if m0 <> ~1 then (m0, nextNew)
                          else
                            (Array.update (mu, altImg, nextNew);
                             Array.update (nu, nextNew, altImg);
                             (nextNew, nextNew + 1))
                      in
                        case Int.compare (mappedAlt, origImg) of
                          EQUAL => scan (alpha, x + 1, nextNew')
                        | ord => ord
                      end
                  end
            in
              scan (0, 0, 1)
            end

          (* Check symmetry-breaking pruning on partial or complete table. *)
          fun checkCanonicity (arr : int array, curM : int) : bool * bool =
            let
              fun go (c, allEq) =
                if c >= curM then (true, allEq)
                else
                  case compareStandardFrom (arr, curM, c) of
                    LESS => (false, false)
                  | GREATER =>
                      if normalOnly then (false, false)
                      else go (c + 1, false)
                  | EQUAL => go (c + 1, allEq)
            in
              go (1, true)
            end

          (* Propagate Felsch deductions on flat table arr (curM rows x cols); return false on contradiction. *)
          fun propagate (arr : int array, initDed : (int * int) Queue.t) : bool =
            let
              fun scanShift (startC : int, w : int vector, q : (int * int) Queue.t)
                  : (int * int) Queue.t option =
                let
                  val len = Vector.length w
                  fun fwd (i, f) =
                    if i >= len then (i, f)
                    else
                      let val nxt = Array.sub (arr, f * cols + Vector.sub (w, i))
                      in if nxt = ~1 then (i, f) else fwd (i + 1, nxt) end
                  val (i, f) = fwd (0, startC)
                in
                  if i = len then
                    if f = startC then SOME q else NONE
                  else
                    let
                      fun bwd (j, b) =
                        if j < i then (j, b)
                        else
                          let val nxt = Array.sub (arr, b * cols + invCol (Vector.sub (w, j)))
                          in if nxt = ~1 then (j, b) else bwd (j - 1, nxt) end
                      val (j, b) = bwd (len - 1, startC)
                    in
                      if j < i then NONE
                      else if j = i then
                        let
                          val col = Vector.sub (w, i)
                          val icol = invCol col
                          val curF = Array.sub (arr, f * cols + col)
                          val curB = Array.sub (arr, b * cols + icol)
                        in
                          if curF <> ~1 andalso curF <> b then NONE
                          else if curB <> ~1 andalso curB <> f then NONE
                          else if curF = b andalso curB = f then SOME q
                          else
                            (Array.update (arr, f * cols + col, b);
                             Array.update (arr, b * cols + icol, f);
                             SOME (Queue.enqueue (q, (f, col))))
                        end
                      else SOME q
                    end
                end

              fun applyList (_, [], q) = SOME q
                | applyList (c, w :: rest, q) =
                    (case scanShift (c, w, q) of
                       NONE => NONE
                     | SOME q' => applyList (c, rest, q'))

              fun drain q =
                case Queue.dequeue q of
                  NONE => true
                | SOME ((a, col), q1) =>
                    let
                      val b = Array.sub (arr, a * cols + col)
                    in
                      if b = ~1 then drain q1
                      else
                        case applyList (a, Vector.sub (felschIdx, col), q1) of
                          NONE => false
                        | SOME q2 =>
                            (case applyList (b, Vector.sub (felschIdx, invCol col), q2) of
                               NONE => false
                             | SOME q3 => drain q3)
                    end
            in
              drain initDed
            end

          fun verifyAllRels (arr : int array, curM : int) : bool =
            let
              fun traceC (c, w) =
                let
                  val len = Vector.length w
                  fun go (i, cur) =
                    if i >= len then cur = c
                    else
                      let val nxt = Array.sub (arr, cur * cols + Vector.sub (w, i))
                      in if nxt < 0 then false else go (i + 1, nxt) end
                in
                  go (0, c)
                end
              fun checkC c =
                if c >= curM then true
                else List.all (fn r => traceC (c, r)) rawRels andalso checkC (c + 1)
            in
              checkC 0
            end

          fun arrayToTable (arr : int array, curM : int) : coset_table =
            {
              numCosets = curM,
              numGens = n,
              image = Vector.tabulate (curM, fn c =>
                Vector.tabulate (n, fn gIdx => Array.sub (arr, c * cols + 2 * gIdx))),
              invImage = Vector.tabulate (curM, fn c =>
                Vector.tabulate (n, fn gIdx => Array.sub (arr, c * cols + 2 * gIdx + 1)))
            }

          fun findFirstEmpty (arr : int array, curM : int) : (int * int) option =
            let
              val total = curM * cols
              fun go idx =
                if idx >= total then NONE
                else if Array.sub (arr, idx) = ~1 then SOME (idx div cols, idx mod cols)
                else go (idx + 1)
            in
              go 0
            end

          fun setLen1On (arr : int array, c : int, q : (int * int) Queue.t)
              : (int * int) Queue.t option =
            let
              fun go ([], qa) = SOME qa
                | go (col :: rest, qa) =
                    let
                      val icol = invCol col
                      val cur1 = Array.sub (arr, c * cols + col)
                      val cur2 = Array.sub (arr, c * cols + icol)
                    in
                      if (cur1 <> ~1 andalso cur1 <> c) orelse (cur2 <> ~1 andalso cur2 <> c) then
                        NONE
                      else if cur1 = c andalso cur2 = c then
                        go (rest, qa)
                      else
                        (Array.update (arr, c * cols + col, c);
                         Array.update (arr, c * cols + icol, c);
                         go (rest, Queue.enqueue (qa, (c, col))))
                    end
            in
              go (len1Cols, q)
            end

          datatype search_res =
              Ok of int * low_index_entry list
            | Stopped of string * int

          fun search (arr : int array, curM : int, nodes : int, found : low_index_entry list,
                      numFound : int) : search_res =
            if nodes > maxNodes then
              Stopped ("lowIndexSubgroups exceeded maxBacktrackNodes budget ("
                       ^ Int.toString maxNodes ^ ")", numFound)
            else
              case findFirstEmpty (arr, curM) of
                NONE =>
                  if curM < minIdx then Ok (nodes, found)
                  else if not (verifyAllRels (arr, curM)) then Ok (nodes, found)
                  else
                    let
                      val (isCanon, isNorm) = checkCanonicity (arr, curM)
                    in
                      if not isCanon then Ok (nodes, found)
                      else if numFound + 1 > maxSubs then
                        Stopped ("lowIndexSubgroups exceeded maxSubgroups budget ("
                                 ^ Int.toString maxSubs ^ ")", numFound)
                      else
                        let
                          val tbl = arrayToTable (arr, curM)
                          val entry : low_index_entry = {
                            index = curM,
                            subgroupGens = extractSchreierSubgroupGens (fg, tbl),
                            cosetTable = tbl,
                            isNormal = isNorm
                          }
                        in
                          Ok (nodes, entry :: found)
                        end
                    end
              | SOME (alpha, col) =>
                  let
                    val icol = invCol col
                    val maxBeta = if curM < maxIdx then curM else curM - 1

                    fun tryBeta (beta : int, curNodes : int, curFound : low_index_entry list,
                                 curNum : int) : search_res =
                      if beta > maxBeta then Ok (curNodes, curFound)
                      else if beta < curM andalso Array.sub (arr, beta * cols + icol) <> ~1 then
                        tryBeta (beta + 1, curNodes, curFound, curNum)
                      else
                        let
                          val nextNodes = curNodes + 1
                        in
                          if nextNodes > maxNodes then
                            Stopped ("lowIndexSubgroups exceeded maxBacktrackNodes budget ("
                                     ^ Int.toString maxNodes ^ ")", curNum)
                          else
                            let
                              val nextM = if beta = curM then curM + 1 else curM
                              val nextArr =
                                Array.tabulate (nextM * cols, fn idx =>
                                  if idx < curM * cols then Array.sub (arr, idx) else ~1)
                              val () = Array.update (nextArr, alpha * cols + col, beta)
                              val () = Array.update (nextArr, beta * cols + icol, alpha)
                              val q0 = Queue.enqueue (Queue.empty, (alpha, col))
                              val q1Opt =
                                if beta = curM then setLen1On (nextArr, beta, q0)
                                else SOME q0
                            in
                              case q1Opt of
                                NONE => tryBeta (beta + 1, nextNodes, curFound, curNum)
                              | SOME q1 =>
                                  if not (propagate (nextArr, q1)) then
                                    tryBeta (beta + 1, nextNodes, curFound, curNum)
                                  else
                                    let
                                      val (isCanon, _) = checkCanonicity (nextArr, nextM)
                                    in
                                      if not isCanon then
                                        tryBeta (beta + 1, nextNodes, curFound, curNum)
                                      else
                                        case search (nextArr, nextM, nextNodes, curFound, curNum) of
                                          Stopped s => Stopped s
                                        | Ok (nodesAfter, foundAfter) =>
                                            tryBeta (beta + 1, nodesAfter, foundAfter,
                                                     List.length foundAfter)
                                    end
                            end
                        end
                  in
                    tryBeta (0, nodes, found, numFound)
                  end

          val rootArr = Array.array (cols, ~1)
        in
          case setLen1On (rootArr, 0, Queue.empty) of
            NONE => E.Decided []
          | SOME qInit =>
              if not (propagate (rootArr, qInit)) then E.Decided []
              else
                case search (rootArr, 1, 1, [], 0) of
                  Stopped (reason, cnt) =>
                    E.Undetermined {reason = reason, partial = cnt}
                | Ok (_, entriesRev) =>
                    let
                      fun cmpEntry (e1 : low_index_entry, e2 : low_index_entry) : order =
                        case Int.compare (#index e1, #index e2) of
                          EQUAL =>
                            let
                              val im1 = #image (#cosetTable e1)
                              val im2 = #image (#cosetTable e2)
                              val m = #index e1
                              fun go c =
                                if c >= m then EQUAL
                                else
                                  case cmpIntVec (Vector.sub (im1, c), Vector.sub (im2, c)) of
                                    EQUAL => go (c + 1)
                                  | ord => ord
                            in
                              go 0
                            end
                        | ord => ord
                    in
                      E.Decided (ListSort.sort cmpEntry (List.rev entriesRev))
                    end
        end
    end
end
