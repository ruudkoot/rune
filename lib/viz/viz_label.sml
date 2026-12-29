(* Shared 2D collision-free label placement solver using `Geom2dSpatial` R-tree
   queries and deterministic greedy + simulated-annealing refinement
   (docs/plans/lib/lib-refactor4.md, D11, M7).

   Implements: VIZ_LABEL *)
structure VizLabel :> VIZ_LABEL =
struct
  structure G2 = Geom2d
  structure GS = Geom2dSpatial

  type candidate = {
    origin : G2.point,
    bbox : G2.box,
    penalty : real
  }

  type item = {
    id : int,
    priority : real,
    candidates : candidate vector
  }

  type placement = {
    id : int,
    candidateIndex : int,
    origin : G2.point,
    bbox : G2.box
  }

  type options = {
    obstacles : G2.box vector,
    bounds : G2.box option,
    paddingPt : real,
    annealIterations : int,
    seed : Word64.word,
    allowDrop : bool
  }

  val defaultOptions : options = {
    obstacles = Vector.fromList [],
    bounds = NONE,
    paddingPt = 2.0,
    annealIterations = 200,
    seed = (0wx6A09E667F3BCC909 : Word64.word),
    allowDrop = true
  }

  fun isFiniteBox (b : G2.box) : bool =
    Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
    andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)

  fun normBox (b : G2.box) : G2.box = {
    minX = Real.min (#minX b, #maxX b),
    minY = Real.min (#minY b, #maxY b),
    maxX = Real.max (#minX b, #maxX b),
    maxY = Real.max (#minY b, #maxY b)
  }

  fun clampArea (x : real) : real =
    if not (Real.isFinite x) then 1.0e12
    else if x <= 0.0 then 0.0
    else Real.min (1.0e12, x)

  fun overlapArea (a : G2.box, b : G2.box) : real =
    let
      val ox = Real.min (#maxX a, #maxX b) - Real.max (#minX a, #minX b)
      val oy = Real.min (#maxY a, #maxY b) - Real.max (#minY a, #minY b)
    in
      if ox > 0.0 andalso oy > 0.0 then clampArea (ox * oy) else 0.0
    end

  fun boxesConflict (a : G2.box, b : G2.box) : bool =
    let
      val xOk =
        if #maxX b > #minX b andalso #maxX a > #minX a then
          #minX a < #maxX b andalso #maxX a > #minX b
        else if #maxX a > #minX a then
          #minX a < #minX b andalso #maxX a > #minX b
        else if #maxX b > #minX b then
          #minX b < #minX a andalso #maxX b > #minX a
        else
          Real.== (#minX a, #minX b)
      val yOk =
        if #maxY b > #minY b andalso #maxY a > #minY a then
          #minY a < #maxY b andalso #maxY a > #minY b
        else if #maxY a > #minY a then
          #minY a < #minY b andalso #maxY a > #minY b
        else if #maxY b > #minY b then
          #minY b < #minY a andalso #maxY b > #minY a
        else
          Real.== (#minY a, #minY b)
    in
      xOk andalso yOk
    end

  fun conflictArea (a : G2.box, b : G2.box) : real =
    if not (boxesConflict (a, b)) then 0.0
    else
      let val area = overlapArea (a, b)
      in
        if area > 0.0 then area
        else
          let
            val ox = Real.max (1.0, Real.min (#maxX a, #maxX b) - Real.max (#minX a, #minX b))
            val oy = Real.max (1.0, Real.min (#maxY a, #maxY b) - Real.max (#minY a, #minY b))
          in
            clampArea (ox * oy)
          end
      end

  fun insideBounds (boundsOpt : G2.box option, b : G2.box) : bool =
    case boundsOpt of
      NONE => true
    | SOME bd =>
        #minX b >= #minX bd andalso #maxX b <= #maxX bd
        andalso #minY b >= #minY bd andalso #maxY b <= #maxY bd

  fun oobArea (boundsOpt : G2.box option, b : G2.box) : real =
    case boundsOpt of
      NONE => 0.0
    | SOME bd =>
        let
          val bw = #maxX b - #minX b
          val bh = #maxY b - #minY b
          val bArea = clampArea (Real.max (0.0, bw) * Real.max (0.0, bh))
          val inArea = overlapArea (bd, b)
          val diff = Real.max (0.0, bArea - inArea)
        in
          if diff > 0.0 then diff
          else if insideBounds (boundsOpt, b) then 0.0
          else
            let
              val dx = Real.max (0.0, #minX bd - #minX b) + Real.max (0.0, #maxX b - #maxX bd)
              val dy = Real.max (0.0, #minY bd - #minY b) + Real.max (0.0, #maxY b - #maxY bd)
            in
              clampArea (dx + dy + 1.0)
            end
        end

  type prep_cand = {
    candIdx : int,
    origin : G2.point,
    bbox : G2.box,
    padSelf : G2.box,
    padObs : G2.box,
    penalty : real
  }

  type prep_item = {
    id : int,
    origIdx : int,
    priority : real,
    cands : prep_cand vector
  }

  fun place (opts : options) (items : item vector) : placement list =
    let
      val nRaw = Vector.length items
    in
      if nRaw = 0 then []
      else
        let
          val pad =
            if Real.isFinite (#paddingPt opts) andalso #paddingPt opts >= 0.0 then
              Real.min (1.0e6, #paddingPt opts)
            else 0.0
          val halfPad = 0.5 * pad
          val boundsOpt =
            case #bounds opts of
              NONE => NONE
            | SOME bd => if isFiniteBox bd then SOME (normBox bd) else NONE

          (* Build R-tree over finite obstacle boxes *)
          val obsList =
            let
              val obsV = #obstacles opts
              val len = Vector.length obsV
              fun collect (i, acc) =
                if i >= len then List.rev acc
                else
                  let val b = Vector.sub (obsV, i)
                  in
                    if isFiniteBox b then collect (i + 1, normBox b :: acc)
                    else collect (i + 1, acc)
                  end
            in
              collect (0, [])
            end
          val obsVec = Vector.fromList obsList
          val obsRt =
            GS.bulkLoadRtree
              (Vector.tabulate (Vector.length obsVec, fn i => (i, Vector.sub (obsVec, i))))

          (* Prepare valid items and filter valid candidates *)
          val prepList =
            let
              fun collect (i, acc) =
                if i >= nRaw then acc
                else
                  let
                    val it = Vector.sub (items, i)
                    val cs = #candidates it
                    val nc = Vector.length cs
                    fun collectCands (k, cAcc) =
                      if k >= nc then List.rev cAcc
                      else
                        let val c = Vector.sub (cs, k)
                        in
                          if G2.isFinitePoint (#origin c) andalso isFiniteBox (#bbox c) then
                            let
                              val nb = normBox (#bbox c)
                              val pSelf = G2.padBox halfPad nb
                              val pObs = G2.padBox pad nb
                            in
                              if isFiniteBox pSelf andalso isFiniteBox pObs then
                                let
                                  val pen =
                                    if Real.isFinite (#penalty c) then
                                      Real.max (~1.0e12, Real.min (1.0e12, #penalty c))
                                    else 1.0e12
                                  val pc : prep_cand = {
                                    candIdx = k,
                                    origin = #origin c,
                                    bbox = nb,
                                    padSelf = pSelf,
                                    padObs = pObs,
                                    penalty = pen
                                  }
                                in
                                  collectCands (k + 1, pc :: cAcc)
                                end
                              else collectCands (k + 1, cAcc)
                            end
                          else collectCands (k + 1, cAcc)
                        end
                    val validCands = collectCands (0, [])
                  in
                    if List.null validCands then collect (i + 1, acc)
                    else
                      let
                        val prio = if Real.isFinite (#priority it) then #priority it else ~1.0e30
                        val pi : prep_item = {
                          id = #id it,
                          origIdx = i,
                          priority = prio,
                          cands = Vector.fromList validCands
                        }
                      in
                        collect (i + 1, pi :: acc)
                      end
                  end
            in
              collect (0, [])
            end

          (* Sort descending by priority, breaking ties deterministically by id then original index *)
          val sortedItems =
            ListSort.sort (fn (a : prep_item, b : prep_item) =>
              case Real.compare (#priority b, #priority a) of
                EQUAL =>
                  (case Int.compare (#id a, #id b) of
                     EQUAL => Int.compare (#origIdx a, #origIdx b)
                   | ord => ord)
              | ord => ord) prepList
          val itemVec = Vector.fromList sortedItems
          val m = Vector.length itemVec
        in
          if m = 0 then []
          else
            let
              fun obsOverlapArea (pc : prep_cand) : real =
                let
                  val hits = GS.queryRtreeBox (obsRt, #padObs pc)
                in
                  List.foldl (fn (oi, acc) =>
                    acc + conflictArea (#padObs pc, Vector.sub (obsVec, oi))) 0.0 hits
                end

              fun hasObsConflict (pc : prep_cand) : bool =
                let
                  val hits = GS.queryRtreeBox (obsRt, #padObs pc)
                in
                  List.exists (fn oi =>
                    boxesConflict (#padObs pc, Vector.sub (obsVec, oi))) hits
                end

              fun labelOverlapArea (rt : GS.rtree, boxes : G2.box array,
                                    skipIdx : int, padSelf : G2.box) : real =
                let
                  val hits = GS.queryRtreeBox (rt, padSelf)
                in
                  List.foldl (fn (j, acc) =>
                    if j = skipIdx then acc
                    else acc + conflictArea (padSelf, Array.sub (boxes, j))) 0.0 hits
                end

              fun hasLabelConflict (rt : GS.rtree, boxes : G2.box array,
                                    skipIdx : int, padSelf : G2.box) : bool =
                let
                  val hits = GS.queryRtreeBox (rt, padSelf)
                in
                  List.exists (fn j =>
                    j <> skipIdx andalso boxesConflict (padSelf, Array.sub (boxes, j))) hits
                end

              fun isClean (rt : GS.rtree, boxes : G2.box array, skipIdx : int, pc : prep_cand) : bool =
                insideBounds (boundsOpt, #bbox pc)
                andalso not (hasObsConflict pc)
                andalso not (hasLabelConflict (rt, boxes, skipIdx, #padSelf pc))

              fun candCost (rt : GS.rtree, boxes : G2.box array, skipIdx : int,
                            lblWeight : real, pc : prep_cand) : real =
                #penalty pc
                + 100.0 * oobArea (boundsOpt, #bbox pc)
                + 60.0 * obsOverlapArea pc
                + lblWeight * labelOverlapArea (rt, boxes, skipIdx, #padSelf pc)

              val slots = Array.array (m, 0)
              val dummyBox : G2.box = {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
              val curBoxes = Array.array (m, dummyBox)
              val initRtR = ref GS.emptyRtree

              (* Phase 1: Greedy priority initialization *)
              fun greedyInit i =
                if i >= m then ()
                else
                  let
                    val cs = #cands (Vector.sub (itemVec, i))
                    val nc = Vector.length cs
                    fun pickBest (k, bestK, bestC) =
                      if k >= nc then bestK
                      else
                        let
                          val c = candCost (!initRtR, curBoxes, i, 25.0, Vector.sub (cs, k))
                        in
                          if c < bestC then pickBest (k + 1, k, c)
                          else pickBest (k + 1, bestK, bestC)
                        end
                    val chosen = pickBest (1, 0, candCost (!initRtR, curBoxes, i, 25.0, Vector.sub (cs, 0)))
                    val chosenBox = #padSelf (Vector.sub (cs, chosen))
                  in
                    Array.update (slots, i, chosen);
                    Array.update (curBoxes, i, chosenBox);
                    initRtR := GS.insertRtree (!initRtR, i, chosenBox);
                    greedyInit (i + 1)
                  end
              val () = greedyInit 0

              (* Phase 2: Optional deterministic simulated annealing refinement *)
              val nIter = Int.max (0, Int.min (10000, #annealIterations opts))
              val hasMultiCand =
                Vector.exists (fn pi : prep_item => Vector.length (#cands pi) > 1) itemVec

              val () =
                if nIter > 0 andalso hasMultiCand then
                  let
                    val rtR = ref (!initRtR)
                    fun singleEnergy (i : int, slotIdx : int) : real =
                      let
                        val pc = Vector.sub (#cands (Vector.sub (itemVec, i)), slotIdx)
                      in
                        candCost (!rtR, curBoxes, i, 50.0, pc)
                      end
                    fun totalEnergy () : real =
                      let
                        fun loop (i, acc) =
                          if i >= m then acc
                          else
                            let
                              val pc = Vector.sub (#cands (Vector.sub (itemVec, i)), Array.sub (slots, i))
                              val base =
                                #penalty pc
                                + 100.0 * oobArea (boundsOpt, #bbox pc)
                                + 60.0 * obsOverlapArea pc
                              val hits = GS.queryRtreeBox (!rtR, #padSelf pc)
                              val lbl =
                                List.foldl (fn (j, s) =>
                                  if j > i then s + conflictArea (#padSelf pc, Array.sub (curBoxes, j))
                                  else s) 0.0 hits
                            in
                              loop (i + 1, acc + base + 50.0 * lbl)
                            end
                      in
                        loop (0, 0.0)
                      end
                    val curE = ref (totalEnergy ())
                    val bestE = ref (!curE)
                    val bestSlots = Array.tabulate (m, fn i => Array.sub (slots, i))

                    fun anneal (iter, rng, temp) =
                      if iter >= nIter then ()
                      else
                        let
                          val (idx, rng1) = Random.int (0, m - 1) rng
                          val cs = #cands (Vector.sub (itemVec, idx))
                          val nc = Vector.length cs
                        in
                          if nc <= 1 then anneal (iter + 1, rng1, temp * 0.985)
                          else
                            let
                              val oldSlot = Array.sub (slots, idx)
                              val (newSlot, rng2) = Random.int (0, nc - 1) rng1
                            in
                              if newSlot = oldSlot then anneal (iter + 1, rng2, temp * 0.985)
                              else
                                let
                                  val eOld = singleEnergy (idx, oldSlot)
                                  val eNew = singleEnergy (idx, newSlot)
                                  val dE = eNew - eOld
                                  val (u, rng3) = Random.real rng2
                                  val accept =
                                    Real.isFinite dE
                                    andalso (dE <= 0.0
                                             orelse (temp > 1.0e~6 andalso u < Math.exp (~dE / temp)))
                                in
                                  if accept then
                                    let
                                      val oldBox = Array.sub (curBoxes, idx)
                                      val newBox = #padSelf (Vector.sub (cs, newSlot))
                                    in
                                      Array.update (slots, idx, newSlot);
                                      Array.update (curBoxes, idx, newBox);
                                      rtR := GS.insertRtree (GS.deleteRtree (!rtR, idx, oldBox), idx, newBox);
                                      curE := !curE + dE;
                                      if !curE < !bestE then
                                        (bestE := !curE;
                                         Array.modifyi (fn (i, _) => Array.sub (slots, i)) bestSlots)
                                      else ()
                                    end
                                  else ();
                                  anneal (iter + 1, rng3, temp * 0.985)
                                end
                            end
                        end
                    val () = anneal (0, Random.fromSeed (#seed opts), 40.0)
                  in
                    Array.modifyi (fn (i, _) => Array.sub (bestSlots, i)) slots
                  end
                else ()

              (* Phase 3: Conflict-free finalization in descending priority order *)
              val acceptedRtR = ref GS.emptyRtree
              val acceptedBoxes = Array.array (m, dummyBox)
              val allowDrop = #allowDrop opts

              fun finalize (i : int, acc : placement list) : placement list =
                if i >= m then acc
                else
                  let
                    val pi = Vector.sub (itemVec, i)
                    val cs = #cands pi
                    val nc = Vector.length cs
                    val chosenSlot = Array.sub (slots, i)
                    val c0 = Vector.sub (cs, chosenSlot)
                    val cleanOpt =
                      if isClean (!acceptedRtR, acceptedBoxes, i, c0) then SOME c0
                      else
                        let
                          fun findBestClean (k, bestOpt : prep_cand option) =
                            if k >= nc then bestOpt
                            else
                              let val ck = Vector.sub (cs, k)
                              in
                                if isClean (!acceptedRtR, acceptedBoxes, i, ck) then
                                  case bestOpt of
                                    NONE => findBestClean (k + 1, SOME ck)
                                  | SOME prev =>
                                      if #penalty ck < #penalty prev then
                                        findBestClean (k + 1, SOME ck)
                                      else findBestClean (k + 1, bestOpt)
                                else findBestClean (k + 1, bestOpt)
                              end
                        in
                          findBestClean (0, NONE)
                        end
                    val pickedOpt =
                      case cleanOpt of
                        SOME c => SOME c
                      | NONE =>
                          if allowDrop then NONE
                          else
                            let
                              val cost0 = candCost (!acceptedRtR, acceptedBoxes, i, 25.0, c0)
                              fun findMinCost (k, bestC, bestCost) =
                                if k >= nc then bestC
                                else
                                  let
                                    val ck = Vector.sub (cs, k)
                                    val c = candCost (!acceptedRtR, acceptedBoxes, i, 25.0, ck)
                                  in
                                    if c < bestCost then findMinCost (k + 1, ck, c)
                                    else findMinCost (k + 1, bestC, bestCost)
                                  end
                            in
                              SOME (findMinCost (0, c0, cost0))
                            end
                  in
                    case pickedOpt of
                      NONE => finalize (i + 1, acc)
                    | SOME c =>
                        let
                          val () = Array.update (acceptedBoxes, i, #padSelf c)
                          val () = acceptedRtR := GS.insertRtree (!acceptedRtR, i, #padSelf c)
                          val pl : placement = {
                            id = #id pi,
                            candidateIndex = #candIdx c,
                            origin = #origin c,
                            bbox = #bbox c
                          }
                        in
                          finalize (i + 1, pl :: acc)
                        end
                  end
              val placed = finalize (0, [])
            in
              ListSort.sort (fn (a : placement, b : placement) => Int.compare (#id a, #id b)) placed
            end
        end
    end
end
