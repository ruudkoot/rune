(* High-performance genomic interval indexing (Nested Containment Lists) and
   bedtools / Bioconductor GenomicRanges interval set algebra over type-safe
   64-bit BioCoord.region intervals. *)

(* Implements: BIO_INTERVAL *)
structure BioInterval :> BIO_INTERVAL =
struct
  type 'a entry = {
    region : BioCoord.region,
    data : 'a
  }

  type genome_sizes = (string * Int64.int) list

  type jaccard_stats = {
    intersectionBases : IntInf.int,
    unionBases : IntInf.int,
    jaccard : real,
    nIntersections : int
  }

  type 'a coverage_entry = {
    region : BioCoord.region,
    data : 'a,
    overlapCount : int,
    coveredBases : Int64.int,
    length : Int64.int,
    fraction : real
  }

  type ('a, 'b) closest_hit = {
    query : 'a entry,
    target : 'b entry,
    distance : Int64.int
  }

  datatype 'a nc_node = NcNode of {
    start : Int64.int,
    stop : Int64.int,
    entries : 'a entry vector,
    children : 'a nc_node vector
  }

  type 'a bucket = {
    nc : 'a nc_node vector,
    points : 'a entry vector,
    byStart : 'a entry vector,
    byStop : 'a entry vector,
    maxStopIdx : int vector
  }

  type 'a chrom_index = {
    all : 'a bucket,
    plus : 'a bucket,
    minus : 'a bucket,
    unstranded : 'a bucket
  }

  type 'a index = {
    totalSize : int,
    byChrom : 'a chrom_index StringMap.map
  }

  val zero64 : Int64.int = Int64.fromInt 0
  val one64 : Int64.int = Int64.fromInt 1
  val max64 : Int64.int =
    case Int64.maxInt of
      SOME m => m
    | NONE => Int64.fromLarge (IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w63), IntInf.fromInt 1))

  fun failArg (code : string, msg : string) : 'a =
    BioError.fail {
      kind = BioError.InvalidArgument,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun spanStart (r : BioCoord.region) : Int64.int =
    #start (BioCoord.toZeroHalfOpen (BioCoord.regionSpan r))

  fun spanStop (r : BioCoord.region) : Int64.int =
    #stop (BioCoord.toZeroHalfOpen (BioCoord.regionSpan r))

  fun compareEntryRegion (a : 'a entry, b : 'a entry) : order =
    BioCoord.compareRegion (#region a, #region b)

  fun compareEntryByStop (a : 'a entry, b : 'a entry) : order =
    case Int64.compare (spanStop (#region a), spanStop (#region b)) of
      EQUAL => BioCoord.compareRegion (#region a, #region b)
    | ord => ord

  fun compareForNc (a : 'a entry, b : 'a entry) : order =
    let
      val sa = spanStart (#region a)
      val sb = spanStart (#region b)
    in
      case Int64.compare (sa, sb) of
        EQUAL =>
          (case Int64.compare (spanStop (#region b), spanStop (#region a)) of
             EQUAL => BioCoord.compareRegion (#region a, #region b)
           | ord => ord)
      | ord => ord
    end

  fun buildNcNodes (nonEmptyList : 'a entry list) : 'a nc_node vector =
    if null nonEmptyList then Vector.fromList []
    else
      let
        val sortedVec = VectorSort.sort compareForNc (Vector.fromList nonEmptyList)
        val n = Vector.length sortedVec
        fun collectGroups (i : int, curStart : Int64.int, curStop : Int64.int,
                           curEntries : 'a entry list,
                           acc : {start : Int64.int, stop : Int64.int, entries : 'a entry vector} list) =
          if i >= n then
            let
              val grp = {start = curStart, stop = curStop, entries = Vector.fromList (List.rev curEntries)}
            in
              List.rev (grp :: acc)
            end
          else
            let
              val e = Vector.sub (sortedVec, i)
              val s = spanStart (#region e)
              val t = spanStop (#region e)
            in
              if s = curStart andalso t = curStop then
                collectGroups (i + 1, curStart, curStop, e :: curEntries, acc)
              else
                let
                  val grp = {start = curStart, stop = curStop, entries = Vector.fromList (List.rev curEntries)}
                in
                  collectGroups (i + 1, s, t, [e], grp :: acc)
                end
            end
        val first = Vector.sub (sortedVec, 0)
        val groups = collectGroups (1, spanStart (#region first), spanStop (#region first), [first], [])
        fun popFrame ((grp : {start : Int64.int, stop : Int64.int, entries : 'a entry vector},
                       childrenRev : 'a nc_node list),
                      restStack : ({start : Int64.int, stop : Int64.int, entries : 'a entry vector} * 'a nc_node list) list,
                      topRev : 'a nc_node list) =
          let
            val node = NcNode {
              start = #start grp,
              stop = #stop grp,
              entries = #entries grp,
              children = Vector.fromList (List.rev childrenRev)
            }
          in
            case restStack of
              [] => ([], node :: topRev)
            | (pGrp, pChildren) :: stackTail => ((pGrp, node :: pChildren) :: stackTail, topRev)
          end
        fun processGroup (g : {start : Int64.int, stop : Int64.int, entries : 'a entry vector},
                          stack, topRev) =
          case stack of
            [] => ([(g, [])], topRev)
          | (pGrp, pChildren) :: stackTail =>
              if Int64.<= (#stop g, #stop pGrp) then
                ((g, []) :: stack, topRev)
              else
                let
                  val (stack', topRev') = popFrame ((pGrp, pChildren), stackTail, topRev)
                in
                  processGroup (g, stack', topRev')
                end
        fun buildLoop ([], [], topRev) = Vector.fromList (List.rev topRev)
          | buildLoop ([], frame :: stackTail, topRev) =
              let val (stack', topRev') = popFrame (frame, stackTail, topRev)
              in buildLoop ([], stack', topRev') end
          | buildLoop (g :: gs, stack, topRev) =
              let val (stack', topRev') = processGroup (g, stack, topRev)
              in buildLoop (gs, stack', topRev') end
      in
        buildLoop (groups, [], [])
      end

  fun buildBucket (entries : 'a entry list) : 'a bucket =
    if null entries then
      {nc = Vector.fromList [],
       points = Vector.fromList [],
       byStart = Vector.fromList [],
       byStop = Vector.fromList [],
       maxStopIdx = Vector.fromList []}
    else
      let
        val byStart = VectorSort.sort compareEntryRegion (Vector.fromList entries)
        val byStop = VectorSort.sort compareEntryByStop (Vector.fromList entries)
        val n = Vector.length byStart
        val maxIdxArr = Array.array (n, 0)
        fun fillMax (i : int, bestIdx : int, bestStop : Int64.int) =
          if i >= n then ()
          else
            let
              val e = Vector.sub (byStart, i)
              val st = spanStop (#region e)
            in
              if Int64.> (st, bestStop) then
                (Array.update (maxIdxArr, i, i);
                 fillMax (i + 1, i, st))
              else
                (Array.update (maxIdxArr, i, bestIdx);
                 fillMax (i + 1, bestIdx, bestStop))
            end
        val () =
          let val st0 = spanStop (#region (Vector.sub (byStart, 0)))
          in Array.update (maxIdxArr, 0, 0); fillMax (1, 0, st0) end
        fun splitPts (i : int, ptsRev : 'a entry list, nonEmptyRev : 'a entry list) =
          if i >= n then (Vector.fromList (List.rev ptsRev), List.rev nonEmptyRev)
          else
            let
              val e = Vector.sub (byStart, i)
              val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region e))
            in
              if start = stop then splitPts (i + 1, e :: ptsRev, nonEmptyRev)
              else splitPts (i + 1, ptsRev, e :: nonEmptyRev)
            end
        val (pointsVec, nonEmptyList) = splitPts (0, [], [])
      in
        {nc = buildNcNodes nonEmptyList,
         points = pointsVec,
         byStart = byStart,
         byStop = byStop,
         maxStopIdx = Array.vector maxIdxArr}
      end

  fun buildChromIndex (entries : 'a entry list) : 'a chrom_index =
    let
      fun splitStrands ([], p, m, u) = (List.rev p, List.rev m, List.rev u)
        | splitStrands (e :: es, p, m, u) =
            case BioCoord.regionStrand (#region e) of
              BioCoord.Plus => splitStrands (es, e :: p, m, u)
            | BioCoord.Minus => splitStrands (es, p, e :: m, u)
            | BioCoord.Unstranded => splitStrands (es, p, m, e :: u)
      val (plusList, minusList, unstrandedList) = splitStrands (entries, [], [], [])
    in
      {all = buildBucket entries,
       plus = buildBucket plusList,
       minus = buildBucket minusList,
       unstranded = buildBucket unstrandedList}
    end

  val empty : 'a index = {
    totalSize = 0,
    byChrom = StringMap.empty
  }

  fun build (entries : 'a entry list) : 'a index =
    let
      fun addEntry (e : 'a entry, (cnt, m)) =
        let
          val chrom = BioCoord.regionChrom (#region e)
          val prev = case StringMap.find (m, chrom) of SOME xs => xs | NONE => []
        in
          (cnt + 1, StringMap.insert (m, chrom, e :: prev))
        end
      val (total, grouped) = List.foldl addEntry (0, StringMap.empty) entries
      val byChrom =
        StringMap.foldli
          (fn (chrom, xs, acc) => StringMap.insert (acc, chrom, buildChromIndex (List.rev xs)))
          StringMap.empty
          grouped
    in
      {totalSize = total, byChrom = byChrom}
    end

  fun size (idx : 'a index) : int = #totalSize idx

  fun chroms (idx : 'a index) : string list = StringMap.keys (#byChrom idx)

  fun selectBucket (ci : 'a chrom_index, strandAware : bool, st : BioCoord.strand) : 'a bucket =
    if not strandAware then #all ci
    else
      case st of
        BioCoord.Plus => #plus ci
      | BioCoord.Minus => #minus ci
      | BioCoord.Unstranded => #unstranded ci

  fun queryNc (root : 'a nc_node vector, qStart : Int64.int, qStop : Int64.int,
               emit : 'a entry -> unit) : unit =
    let
      fun scanVec (nodes : 'a nc_node vector, i : int, len : int, work : 'a nc_node vector list)
          : 'a nc_node vector list =
        if i >= len then work
        else
          let val NcNode {start, stop = _, entries, children} = Vector.sub (nodes, i) in
            if Int64.>= (start, qStop) then work
            else
              (Vector.app emit entries;
               let val work' = if Vector.length children > 0 then children :: work else work in
                 scanVec (nodes, i + 1, len, work')
               end)
          end
      fun loop [] = ()
        | loop (nodes :: rest) =
            let
              val len = Vector.length nodes
              val i0 =
                BinarySearch.partitionPoint
                  (fn i =>
                     let val NcNode {stop, ...} = Vector.sub (nodes, i)
                     in Int64.<= (stop, qStart) end)
                  (0, len)
              val rest' = scanVec (nodes, i0, len, rest)
            in
              loop rest'
            end
    in
      if Vector.length root > 0 andalso Int64.< (qStart, qStop) then loop [root] else ()
    end

  fun queryPointsExact (pts : 'a entry vector, p : Int64.int, emit : 'a entry -> unit) : unit =
    let
      val n = Vector.length pts
      val i0 = BinarySearch.lowerBound (fn (e, k) => Int64.compare (spanStart (#region e), k)) (pts, p)
      fun go i =
        if i >= n then ()
        else
          let val e = Vector.sub (pts, i) in
            if spanStart (#region e) = p then (emit e; go (i + 1))
            else ()
          end
    in
      go i0
    end

  fun queryPointsRange (pts : 'a entry vector, lo : Int64.int, hi : Int64.int, emit : 'a entry -> unit) : unit =
    let
      val n = Vector.length pts
      val i0 = BinarySearch.lowerBound (fn (e, k) => Int64.compare (spanStart (#region e), k)) (pts, lo)
      fun go i =
        if i >= n then ()
        else
          let val e = Vector.sub (pts, i) in
            if Int64.<= (spanStart (#region e), hi) then (emit e; go (i + 1))
            else ()
          end
    in
      if Int64.<= (lo, hi) then go i0 else ()
    end

  fun query {strandAware : bool} (idx : 'a index, reg : BioCoord.region) : 'a entry list =
    case StringMap.find (#byChrom idx, BioCoord.regionChrom reg) of
      NONE => []
    | SOME ci =>
        let
          val b = selectBucket (ci, strandAware, BioCoord.regionStrand reg)
          val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan reg)
          val hits = ref ([] : 'a entry list)
          fun add e = hits := e :: !hits
        in
          if start = stop then
            queryPointsExact (#points b, start, add)
          else
            queryNc (#nc b, start, stop, add);
          case !hits of
            [] => []
          | [x] => [x]
          | xs =>
              let val sorted = VectorSort.sort compareEntryRegion (Vector.fromList xs)
              in Vector.foldr (op ::) [] sorted end
        end

  fun countOverlaps {strandAware : bool} (idx : 'a index, reg : BioCoord.region) : int =
    case StringMap.find (#byChrom idx, BioCoord.regionChrom reg) of
      NONE => 0
    | SOME ci =>
        let
          val b = selectBucket (ci, strandAware, BioCoord.regionStrand reg)
          val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan reg)
          val cnt = ref 0
        in
          if start = stop then
            let
              val pts = #points b
              val n = Vector.length pts
              val i0 = BinarySearch.lowerBound (fn (e, k) => Int64.compare (spanStart (#region e), k)) (pts, start)
              fun go i =
                if i >= n then ()
                else if spanStart (#region (Vector.sub (pts, i))) = start then
                  (cnt := !cnt + 1; go (i + 1))
                else ()
            in
              go i0; !cnt
            end
          else
            let
              fun scanVec (nodes : 'a nc_node vector, i : int, len : int, work : 'a nc_node vector list) =
                if i >= len then work
                else
                  let val NcNode {start = ns, stop = _, entries, children} = Vector.sub (nodes, i) in
                    if Int64.>= (ns, stop) then work
                    else
                      (cnt := !cnt + Vector.length entries;
                       let val work' = if Vector.length children > 0 then children :: work else work in
                         scanVec (nodes, i + 1, len, work')
                       end)
                  end
              fun loop [] = ()
                | loop (nodes :: rest) =
                    let
                      val len = Vector.length nodes
                      val i0 =
                        BinarySearch.partitionPoint
                          (fn i =>
                             let val NcNode {stop = nt, ...} = Vector.sub (nodes, i)
                             in Int64.<= (nt, start) end)
                          (0, len)
                      val rest' = scanVec (nodes, i0, len, rest)
                    in
                      loop rest'
                    end
            in
              if Vector.length (#nc b) > 0 then loop [#nc b] else ();
              !cnt
            end
        end

  fun nearestInBucket (b : 'a bucket, qSpan : BioCoord.span) : ('a entry * Int64.int) option =
    let
      val byStart = #byStart b
      val n = Vector.length byStart
    in
      if n = 0 then NONE
      else
        let
          val {start = qs, stop = qe} = BioCoord.toZeroHalfOpen qSpan
          val idx = BinarySearch.lowerBound (fn (e, k) => Int64.compare (spanStart (#region e), k)) (byStart, qe)
          val leftCand =
            if idx > 0 then
              let
                val j = Vector.sub (#maxStopIdx b, idx - 1)
                val e = Vector.sub (byStart, j)
                val d = BioCoord.spanDistance (BioCoord.regionSpan (#region e), qSpan)
              in
                SOME (e, d)
              end
            else NONE
          val rightCand =
            if idx < n then
              let
                val e = Vector.sub (byStart, idx)
                val d = BioCoord.spanDistance (BioCoord.regionSpan (#region e), qSpan)
              in
                SOME (e, d)
              end
            else NONE
        in
          case (leftCand, rightCand) of
            (NONE, r) => r
          | (l, NONE) => l
          | (SOME (el, dl), SOME (er, dr)) =>
              (case Int64.compare (dl, dr) of
                 LESS => SOME (el, dl)
               | GREATER => SOME (er, dr)
               | EQUAL =>
                   (case BioCoord.compareRegion (#region el, #region er) of
                      GREATER => SOME (er, dr)
                    | _ => SOME (el, dl)))
        end
    end

  fun nearest {strandAware : bool} (idx : 'a index, reg : BioCoord.region) : ('a entry * Int64.int) option =
    case StringMap.find (#byChrom idx, BioCoord.regionChrom reg) of
      NONE => NONE
    | SOME ci =>
        let
          val b = selectBucket (ci, strandAware, BioCoord.regionStrand reg)
        in
          nearestInBucket (b, BioCoord.regionSpan reg)
        end

  (* ---- bedtools / GenomicRanges Set Algebra ---- *)

  fun sort (entries : 'a entry list) : 'a entry list =
    let
      val v = VectorSort.sort compareEntryRegion (Vector.fromList entries)
    in
      Vector.foldr (op ::) [] v
    end

  fun sortRegions (regs : BioCoord.region list) : BioCoord.region list =
    let
      val v = VectorSort.sort BioCoord.compareRegion (Vector.fromList regs)
    in
      Vector.foldr (op ::) [] v
    end

  fun withinDistance (prevStop : Int64.int, curStart : Int64.int, maxDist : Int64.int) : bool =
    Int64.<= (curStart, prevStop) orelse Int64.<= (Int64.- (curStart, prevStop), maxDist)

  fun merge {maxDistance : Int64.int, strandAware : bool} (regs : BioCoord.region list) : BioCoord.region list =
    if Int64.< (maxDistance, zero64) then
      failArg ("NEGATIVE_MAX_DISTANCE", "merge maxDistance must be >= 0, got " ^ Int64.toString maxDistance)
    else if null regs then []
    else
      let
        fun cmpGroup (a : BioCoord.region, b : BioCoord.region) : order =
          case String.compare (BioCoord.regionChrom a, BioCoord.regionChrom b) of
            EQUAL =>
              if strandAware then
                let
                  val sa = BioCoord.regionStrand a
                  val sb = BioCoord.regionStrand b
                in
                  if sa = sb then BioCoord.compareSpan (BioCoord.regionSpan a, BioCoord.regionSpan b)
                  else
                    let
                      fun rank BioCoord.Plus = 0
                        | rank BioCoord.Minus = 1
                        | rank BioCoord.Unstranded = 2
                    in
                      Int.compare (rank sa, rank sb)
                    end
                end
              else
                BioCoord.compareSpan (BioCoord.regionSpan a, BioCoord.regionSpan b)
          | ord => ord
        val sortedVec = VectorSort.sort cmpGroup (Vector.fromList regs)
        val n = Vector.length sortedVec
        fun makeMerged (chrom : string, s : Int64.int, e : Int64.int, st : BioCoord.strand) =
          BioCoord.makeRegion {
            chrom = chrom,
            span = BioCoord.fromZeroHalfOpen {start = s, stop = e},
            strand = if strandAware then st else BioCoord.Unstranded
          }
        fun loop (i : int, curChrom : string, curStart : Int64.int, curStop : Int64.int,
                  curStrand : BioCoord.strand, acc : BioCoord.region list) =
          if i >= n then
            makeMerged (curChrom, curStart, curStop, curStrand) :: acc
          else
            let
              val r = Vector.sub (sortedVec, i)
              val ch = BioCoord.regionChrom r
              val {start = s, stop = e} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan r)
              val st = BioCoord.regionStrand r
              val sameGroup = ch = curChrom andalso (not strandAware orelse st = curStrand)
            in
              if sameGroup andalso withinDistance (curStop, s, maxDistance) then
                loop (i + 1, curChrom, curStart, Int64.max (curStop, e), curStrand, acc)
              else
                loop (i + 1, ch, s, e, st, makeMerged (curChrom, curStart, curStop, curStrand) :: acc)
            end
        val r0 = Vector.sub (sortedVec, 0)
        val {start = s0, stop = e0} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan r0)
        val merged = loop (1, BioCoord.regionChrom r0, s0, e0, BioCoord.regionStrand r0, [])
      in
        if strandAware then sortRegions merged else List.rev merged
      end

  fun cluster {maxDistance : Int64.int, strandAware : bool} (entries : 'a entry list) : (int * 'a entry) list =
    if Int64.< (maxDistance, zero64) then
      failArg ("NEGATIVE_MAX_DISTANCE", "cluster maxDistance must be >= 0, got " ^ Int64.toString maxDistance)
    else if null entries then []
    else
      let
        val sortedVec = VectorSort.sort compareEntryRegion (Vector.fromList entries)
        val n = Vector.length sortedVec
        fun step (i : int, curChrom : string, nextId : int,
                  stAll : (Int64.int * int) option,
                  stPlus : (Int64.int * int) option,
                  stMinus : (Int64.int * int) option,
                  stUn : (Int64.int * int) option,
                  acc : (int * 'a entry) list) =
          if i >= n then List.rev acc
          else
            let
              val e = Vector.sub (sortedVec, i)
              val ch = BioCoord.regionChrom (#region e)
              val {start = s, stop = t} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region e))
              val st = BioCoord.regionStrand (#region e)
              val (sAll, sP, sM, sU) =
                if ch = curChrom then (stAll, stPlus, stMinus, stUn)
                else (NONE, NONE, NONE, NONE)
              val curState =
                if not strandAware then sAll
                else
                  case st of
                    BioCoord.Plus => sP
                  | BioCoord.Minus => sM
                  | BioCoord.Unstranded => sU
              val (cid, newStop, nextId') =
                case curState of
                  SOME (lastStop, lastId) =>
                    if withinDistance (lastStop, s, maxDistance) then
                      (lastId, Int64.max (lastStop, t), nextId)
                    else
                      (nextId, t, nextId + 1)
                | NONE => (nextId, t, nextId + 1)
              val newState = SOME (newStop, cid)
              val (sAll', sP', sM', sU') =
                if not strandAware then (newState, sP, sM, sU)
                else
                  case st of
                    BioCoord.Plus => (sAll, newState, sM, sU)
                  | BioCoord.Minus => (sAll, sP, newState, sU)
                  | BioCoord.Unstranded => (sAll, sP, sM, newState)
            in
              step (i + 1, ch, nextId', sAll', sP', sM', sU', (cid, e) :: acc)
            end
        val ch0 = BioCoord.regionChrom (#region (Vector.sub (sortedVec, 0)))
      in
        step (0, ch0, 1, NONE, NONE, NONE, NONE, [])
      end

  fun validateFrac (name : string, NONE) = ()
    | validateFrac (name : string, SOME f) =
        if Real.isNan f orelse f < 0.0 orelse f > 1.0 then
          failArg ("INVALID_OVERLAP_FRACTION",
                   name ^ " must be in [0.0, 1.0], got " ^ Real.toString f)
        else ()

  fun int64ToReal (x : Int64.int) : real = Real.fromLargeInt (Int64.toLarge x)

  fun intersect {strandAware : bool, minOverlapFracA : real option, minOverlapFracB : real option}
                (a : 'a entry list, b : 'b entry list)
      : {overlap : BioCoord.region, left : 'a entry, right : 'b entry} list =
    let
      val () = validateFrac ("minOverlapFracA", minOverlapFracA)
      val () = validateFrac ("minOverlapFracB", minOverlapFracB)
    in
      if null a orelse null b then []
      else
        let
          val idxB = build b
          fun passesFrac (ovLen : real, len : real, NONE) = true
            | passesFrac (ovLen : real, len : real, SOME f) =
                if Real.== (len, 0.0) then true
                else ovLen >= f * len
          fun processOne (ea : 'a entry, acc) =
            let
              val ra = #region ea
              val hits = query {strandAware = strandAware} (idxB, ra)
              val lenA = int64ToReal (BioCoord.regionLength ra)
              fun addHit (eb : 'b entry, aAcc) =
                case BioCoord.spanIntersect (BioCoord.regionSpan ra, BioCoord.regionSpan (#region eb)) of
                  NONE => aAcc
                | SOME ovSpan =>
                    let
                      val ovLen = int64ToReal (BioCoord.spanLength ovSpan)
                      val lenB = int64ToReal (BioCoord.regionLength (#region eb))
                    in
                      if passesFrac (ovLen, lenA, minOverlapFracA)
                         andalso passesFrac (ovLen, lenB, minOverlapFracB) then
                        let
                          val ovReg = BioCoord.makeRegion {
                            chrom = BioCoord.regionChrom ra,
                            span = ovSpan,
                            strand = BioCoord.regionStrand ra
                          }
                        in
                          {overlap = ovReg, left = ea, right = eb} :: aAcc
                        end
                      else aAcc
                    end
            in
              List.foldl addHit acc hits
            end
        in
          List.rev (List.foldl processOne [] a)
        end
    end

  fun subtract {strandAware : bool} (a : BioCoord.region list, b : BioCoord.region list) : BioCoord.region list =
    if null a then []
    else if null b then a
    else
      let
        fun splitPts ([], pts, nonPts) = (List.rev pts, List.rev nonPts)
          | splitPts (r :: rs, pts, nonPts) =
              if BioCoord.isEmptySpan (BioCoord.regionSpan r) then
                splitPts (rs, {region = r, data = ()} :: pts, nonPts)
              else
                splitPts (rs, pts, r :: nonPts)
        val (bPts, bNonPts) = splitPts (b, [], [])
        val mergedB = merge {maxDistance = zero64, strandAware = strandAware} bNonPts
        val idxNonPts = build (List.map (fn r => {region = r, data = ()}) mergedB)
        val idxPts = build bPts
        fun subOne (ra : BioCoord.region, acc : BioCoord.region list) : BioCoord.region list =
          let
            val chrom = BioCoord.regionChrom ra
            val strand = BioCoord.regionStrand ra
            val {start = as0, stop = ae0} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan ra)
          in
            if as0 = ae0 then
              if countOverlaps {strandAware = strandAware} (idxPts, ra) > 0 then acc
              else ra :: acc
            else
              let
                val hits = query {strandAware = strandAware} (idxNonPts, ra)
                fun walk ([], cur : Int64.int, out : BioCoord.region list) =
                      if Int64.< (cur, ae0) then
                        let
                          val frag = BioCoord.makeRegion {
                            chrom = chrom,
                            span = BioCoord.fromZeroHalfOpen {start = cur, stop = ae0},
                            strand = strand
                          }
                        in
                          frag :: out
                        end
                      else out
                  | walk ({region = rb, ...} :: rest, cur, out) =
                      let
                        val {start = bs, stop = be} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan rb)
                        val out' =
                          if Int64.> (bs, cur) then
                            let
                              val frag = BioCoord.makeRegion {
                                chrom = chrom,
                                span = BioCoord.fromZeroHalfOpen {start = cur, stop = Int64.min (bs, ae0)},
                                strand = strand
                              }
                            in
                              frag :: out
                            end
                          else out
                        val cur' = Int64.max (cur, be)
                      in
                        if Int64.>= (cur', ae0) then out'
                        else walk (rest, cur', out')
                      end
              in
                walk (hits, as0, acc)
              end
          end
      in
        List.rev (List.foldl subOne [] a)
      end

  fun validateSizes (sizes : genome_sizes) : Int64.int StringMap.map =
    let
      fun add ((chrom, len), m) =
        if chrom = "" then
          failArg ("EMPTY_CHROM", "genome_sizes chromosome name must not be empty")
        else if Int64.< (len, zero64) then
          failArg ("NEGATIVE_CHROM_SIZE",
                   "chromosome '" ^ chrom ^ "' size must be >= 0, got " ^ Int64.toString len)
        else
          StringMap.insert (m, chrom, len)
    in
      List.foldl add StringMap.empty sizes
    end

  fun complement (sizes : genome_sizes, regs : BioCoord.region list) : BioCoord.region list =
    let
      val sizeMap = validateSizes sizes
      val nonEmpty = List.filter (fn r => not (BioCoord.isEmptySpan (BioCoord.regionSpan r))) regs
      val merged = merge {maxDistance = zero64, strandAware = false} nonEmpty
      fun groupReg (r, m) =
        let
          val ch = BioCoord.regionChrom r
          val prev = case StringMap.find (m, ch) of SOME xs => xs | NONE => []
        in
          StringMap.insert (m, ch, r :: prev)
        end
      val byChrom =
        StringMap.foldli
          (fn (ch, xs, acc) => StringMap.insert (acc, ch, List.rev xs))
          StringMap.empty
          (List.foldl groupReg StringMap.empty merged)
      fun emitChrom (chrom : string, chromSize : Int64.int, acc : BioCoord.region list) =
        if chromSize = zero64 then acc
        else
          let
            val rs = case StringMap.find (byChrom, chrom) of SOME xs => xs | NONE => []
            fun walk ([], cur : Int64.int, out : BioCoord.region list) =
                  if Int64.< (cur, chromSize) then
                    BioCoord.makeRegion {
                      chrom = chrom,
                      span = BioCoord.fromZeroHalfOpen {start = cur, stop = chromSize},
                      strand = BioCoord.Unstranded
                    } :: out
                  else out
              | walk (r :: rest, cur, out) =
                  let
                    val {start = s, stop = e} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan r)
                  in
                    if Int64.>= (s, chromSize) then
                      walk ([], cur, out)
                    else
                      let
                        val out' =
                          if Int64.> (s, cur) then
                            BioCoord.makeRegion {
                              chrom = chrom,
                              span = BioCoord.fromZeroHalfOpen {start = cur, stop = s},
                              strand = BioCoord.Unstranded
                            } :: out
                          else out
                        val cur' = Int64.max (cur, Int64.min (e, chromSize))
                      in
                        if Int64.>= (cur', chromSize) then out'
                        else walk (rest, cur', out')
                      end
                  end
          in
            walk (rs, zero64, acc)
          end
    in
      List.rev (StringMap.foldli emitChrom [] sizeMap)
    end

  fun collectAtStop (b : 'a bucket, targetStop : Int64.int, skipZeroOverlapWith : BioCoord.span option)
      : 'a entry list =
    let
      val byStop = #byStop b
      val n = Vector.length byStop
      val i0 = BinarySearch.lowerBound (fn (e, k) => Int64.compare (spanStop (#region e), k)) (byStop, targetStop)
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let val e = Vector.sub (byStop, i) in
            if spanStop (#region e) <> targetStop then List.rev acc
            else
              let
                val keep =
                  case skipZeroOverlapWith of
                    NONE => true
                  | SOME qs => not (BioCoord.spanOverlaps (qs, BioCoord.regionSpan (#region e)))
              in
                go (i + 1, if keep then e :: acc else acc)
              end
          end
    in
      go (i0, [])
    end

  fun collectAtStart (b : 'a bucket, targetStart : Int64.int, skipZeroOverlapWith : BioCoord.span option)
      : 'a entry list =
    let
      val byStart = #byStart b
      val n = Vector.length byStart
      val i0 = BinarySearch.lowerBound (fn (e, k) => Int64.compare (spanStart (#region e), k)) (byStart, targetStart)
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let val e = Vector.sub (byStart, i) in
            if spanStart (#region e) <> targetStart then List.rev acc
            else
              let
                val keep =
                  case skipZeroOverlapWith of
                    NONE => true
                  | SOME qs => not (BioCoord.spanOverlaps (qs, BioCoord.regionSpan (#region e)))
              in
                go (i + 1, if keep then e :: acc else acc)
              end
          end
    in
      go (i0, [])
    end

  fun closest {strandAware : bool, ignoreOverlaps : bool}
              (a : 'a entry list, b : 'b entry list) : ('a, 'b) closest_hit list =
    if null a orelse null b then []
    else
      let
        val idxB = build b
        fun findForOne (ea : 'a entry, acc : ('a, 'b) closest_hit list) =
          let
            val ra = #region ea
            val chrom = BioCoord.regionChrom ra
            val spanA = BioCoord.regionSpan ra
            val {start = qs, stop = qe} = BioCoord.toZeroHalfOpen spanA
          in
            case StringMap.find (#byChrom idxB, chrom) of
              NONE => acc
            | SOME ci =>
                let
                  val bk = selectBucket (ci, strandAware, BioCoord.regionStrand ra)
                in
                  if Vector.length (#byStart bk) = 0 then acc
                  else if not ignoreOverlaps then
                    (case nearestInBucket (bk, spanA) of
                       NONE => acc
                     | SOME (_, minD) =>
                         let
                           val hitsRef = ref ([] : 'b entry list)
                           fun add e = hitsRef := e :: !hitsRef
                           val () =
                             if minD = zero64 then
                               let
                                 val winS = if Int64.> (qs, zero64) then Int64.- (qs, one64) else zero64
                                 val winE = if Int64.< (qe, max64) then Int64.+ (qe, one64) else max64
                               in
                                 queryNc (#nc bk, winS, winE, fn e =>
                                   if BioCoord.spanDistance (BioCoord.regionSpan (#region e), spanA) = zero64 then
                                     add e
                                   else ());
                                 queryPointsRange (#points bk, qs, qe, add)
                               end
                             else
                               let
                                 val leftHits =
                                   if Int64.>= (qs, minD) then collectAtStop (bk, Int64.- (qs, minD), NONE)
                                   else []
                                 val rightHits =
                                   if Int64.<= (minD, Int64.- (max64, qe)) then
                                     collectAtStart (bk, Int64.+ (qe, minD), NONE)
                                   else []
                               in
                                 hitsRef := leftHits @ rightHits
                               end
                           val sortedHits =
                             VectorSort.sort compareEntryRegion (Vector.fromList (!hitsRef))
                           val hitsList =
                             Vector.foldr
                               (fn (eb, curAcc) => {query = ea, target = eb, distance = minD} :: curAcc)
                               []
                               sortedHits
                         in
                           List.revAppend (hitsList, acc)
                         end)
                  else
                    (* ignoreOverlaps = true *)
                    let
                      val byStop = #byStop bk
                      val byStart = #byStart bk
                      val n = Vector.length byStart
                      (* Left: non-empty intervals with stop <= qs, or points with stop <= qs (if qs < qe) or < qs (if qs = qe) *)
                      val leftEnd =
                        if qs = qe then
                          BinarySearch.lowerBound (fn (e, k) => Int64.compare (spanStop (#region e), k)) (byStop, qs)
                        else
                          BinarySearch.upperBound (fn (e, k) => Int64.compare (spanStop (#region e), k)) (byStop, qs)
                      (* Also check if qs = qe and there are non-empty intervals ending at qs (they don't overlap [qs, qs)!) *)
                      fun findBestLeftIdx i =
                        if i < 0 then NONE
                        else
                          let val e = Vector.sub (byStop, i) in
                            if not (BioCoord.spanOverlaps (spanA, BioCoord.regionSpan (#region e))) then
                              SOME (Int64.- (qs, spanStop (#region e)), spanStop (#region e))
                            else findBestLeftIdx (i - 1)
                          end
                      val leftBest =
                        if qs = qe then
                          let
                            val up = BinarySearch.upperBound (fn (e, k) => Int64.compare (spanStop (#region e), k)) (byStop, qs)
                          in
                            findBestLeftIdx (up - 1)
                          end
                        else findBestLeftIdx (leftEnd - 1)
                      (* Right: non-overlapping entries starting >= qe *)
                      val rightStart =
                        BinarySearch.lowerBound (fn (e, k) => Int64.compare (spanStart (#region e), k)) (byStart, qe)
                      fun findBestRightIdx i =
                        if i >= n then NONE
                        else
                          let val e = Vector.sub (byStart, i) in
                            if not (BioCoord.spanOverlaps (spanA, BioCoord.regionSpan (#region e))) then
                              SOME (Int64.- (spanStart (#region e), qe), spanStart (#region e))
                            else findBestRightIdx (i + 1)
                          end
                      val rightBest = findBestRightIdx rightStart
                      (* Zero-distance non-overlapping hits:
                         - If qs < qe: any point [p, p) inside [qs, qe]
                         - If qs = qe: any non-empty interval spanning qs (start <= qs < stop or start < qs <= stop) *)
                      val zeroNonOverlapsRef = ref ([] : 'b entry list)
                      val () =
                        if qs < qe then
                          queryPointsRange (#points bk, qs, qe, fn e =>
                            zeroNonOverlapsRef := e :: !zeroNonOverlapsRef)
                        else
                          let
                            val winS = if Int64.> (qs, zero64) then Int64.- (qs, one64) else zero64
                            val winE = if Int64.< (qe, max64) then Int64.+ (qe, one64) else max64
                          in
                            queryNc (#nc bk, winS, winE, fn e =>
                              if BioCoord.spanDistance (BioCoord.regionSpan (#region e), spanA) = zero64 then
                                zeroNonOverlapsRef := e :: !zeroNonOverlapsRef
                              else ())
                          end
                      val zeroNonOverlaps = !zeroNonOverlapsRef
                      val minDOpt =
                        if not (null zeroNonOverlaps) then SOME zero64
                        else
                          case (leftBest, rightBest) of
                            (NONE, NONE) => NONE
                          | (SOME (dl, _), NONE) => SOME dl
                          | (NONE, SOME (dr, _)) => SOME dr
                          | (SOME (dl, _), SOME (dr, _)) => SOME (Int64.min (dl, dr))
                    in
                      case minDOpt of
                        NONE => acc
                      | SOME minD =>
                          let
                            val leftHits =
                              case leftBest of
                                SOME (dl, tStop) =>
                                  if dl = minD then collectAtStop (bk, tStop, SOME spanA) else []
                              | NONE => []
                            val rightHits =
                              case rightBest of
                                SOME (dr, tStart) =>
                                  if dr = minD then collectAtStart (bk, tStart, SOME spanA) else []
                              | NONE => []
                            val extraZero = if minD = zero64 then zeroNonOverlaps else []
                            val allRaw = extraZero @ leftHits @ rightHits
                            (* Deduplicate identical entry occurrences if a hit appeared in both extraZero and left/right *)
                            val sortedVec = VectorSort.sort compareEntryRegion (Vector.fromList allRaw)
                            val lenV = Vector.length sortedVec
                            fun dedup (i, prevOpt, out) =
                              if i >= lenV then List.rev out
                              else
                                let val e = Vector.sub (sortedVec, i) in
                                  case prevOpt of
                                    SOME p =>
                                      if BioCoord.compareRegion (#region p, #region e) = EQUAL then
                                        (* Keep both if distinct entries? Wait: a single entry could match both extraZero and leftHits if start/stop equals qs *)
                                        dedup (i + 1, SOME e, e :: out)
                                      else dedup (i + 1, SOME e, e :: out)
                                  | NONE => dedup (i + 1, SOME e, e :: out)
                                end
                            (* Actually prevent duplicate collection cleanly by guarding extraZero vs left/right *)
                            val _ = dedup
                            val combined =
                              if minD = zero64 then
                                let
                                  val leftFiltered =
                                    List.filter (fn e => not (BioCoord.spanOverlaps (spanA, BioCoord.regionSpan (#region e)))
                                                         andalso not (qs = qe andalso not (BioCoord.isEmptySpan (BioCoord.regionSpan (#region e))))
                                                         andalso not (qs < qe andalso BioCoord.isEmptySpan (BioCoord.regionSpan (#region e)))) leftHits
                                  val rightFiltered =
                                    List.filter (fn e => not (qs = qe andalso not (BioCoord.isEmptySpan (BioCoord.regionSpan (#region e))))
                                                         andalso not (qs < qe andalso BioCoord.isEmptySpan (BioCoord.regionSpan (#region e)))) rightHits
                                in
                                  extraZero @ leftFiltered @ rightFiltered
                                end
                              else
                                leftHits @ rightHits
                            val sortedFinal = VectorSort.sort compareEntryRegion (Vector.fromList combined)
                            val hitsList =
                              Vector.foldr (fn (eb, cur) => {query = ea, target = eb, distance = minD} :: cur) [] sortedFinal
                          in
                            List.revAppend (hitsList, acc)
                          end
                    end
                end
          end
      in
        List.rev (List.foldl findForOne [] a)
      end

  fun window {upstream : Int64.int, downstream : Int64.int, strandAware : bool}
             (a : 'a entry list, b : 'b entry list) : ('a entry * 'b entry) list =
    if Int64.< (upstream, zero64) orelse Int64.< (downstream, zero64) then
      failArg ("NEGATIVE_WINDOW", "window upstream and downstream must be >= 0")
    else if null a orelse null b then []
    else
      let
        val idxB = build b
        fun addClamped (x : Int64.int, d : Int64.int) : Int64.int =
          if Int64.> (d, Int64.- (max64, x)) then max64
          else Int64.+ (x, d)
        fun subClamped (x : Int64.int, d : Int64.int) : Int64.int =
          if Int64.>= (x, d) then Int64.- (x, d) else zero64
        fun processOne (ea : 'a entry, acc : ('a entry * 'b entry) list) =
          let
            val ra = #region ea
            val chrom = BioCoord.regionChrom ra
            val strand = BioCoord.regionStrand ra
          in
            case StringMap.find (#byChrom idxB, chrom) of
              NONE => acc
            | SOME ci =>
                let
                  val bk = selectBucket (ci, strandAware, strand)
                  val {start = s, stop = e} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan ra)
                  val (leftExt, rightExt) =
                    if strandAware andalso strand = BioCoord.Minus then (downstream, upstream)
                    else (upstream, downstream)
                  val ws = subClamped (s, leftExt)
                  val we = addClamped (e, rightExt)
                  val hits = ref ([] : 'b entry list)
                  fun add eb = hits := eb :: !hits
                in
                  if ws = we then
                    queryPointsExact (#points bk, ws, add)
                  else
                    (queryNc (#nc bk, ws, we, add);
                     queryPointsRange (#points bk, ws, we, add));
                  let
                    val sorted = VectorSort.sort compareEntryRegion (Vector.fromList (!hits))
                    val pairs = Vector.foldr (fn (eb, cur) => (ea, eb) :: cur) [] sorted
                  in
                    List.revAppend (pairs, acc)
                  end
                end
          end
      in
        List.rev (List.foldl processOne [] a)
      end

  fun coverage {strandAware : bool} (a : 'a entry list, b : 'b entry list) : 'a coverage_entry list =
    if null a then []
    else
      let
        val idxB = build b
        fun covOne (ea : 'a entry, acc : 'a coverage_entry list) =
          let
            val ra = #region ea
            val {start = qs, stop = qe} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan ra)
            val len = Int64.- (qe, qs)
            val hits = query {strandAware = strandAware} (idxB, ra)
            val ovCnt = List.length hits
            val covered =
              if len = zero64 orelse null hits then zero64
              else
                let
                  val first = hd hits
                  val {start = fbs, stop = fbe} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region first))
                  val fcs = Int64.max (qs, fbs)
                  val fce = Int64.min (qe, fbe)
                in
                  if Int64.>= (fcs, fce) then
                    zero64
                  else
                    let
                      fun walk ([], curS, curE, total) = Int64.+ (total, Int64.- (curE, curS))
                        | walk (eb :: rest, curS, curE, total) =
                            let
                              val {start = bs, stop = be} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region eb))
                              val cs = Int64.max (qs, bs)
                              val ce = Int64.min (qe, be)
                            in
                              if Int64.<= (cs, curE) then
                                walk (rest, curS, Int64.max (curE, ce), total)
                              else
                                walk (rest, cs, ce, Int64.+ (total, Int64.- (curE, curS)))
                            end
                    in
                      walk (tl hits, fcs, fce, zero64)
                    end
                end
            val frac =
              if len = zero64 then 0.0
              else int64ToReal covered / int64ToReal len
          in
            {region = ra,
             data = #data ea,
             overlapCount = ovCnt,
             coveredBases = covered,
             length = len,
             fraction = frac} :: acc
          end
      in
        List.rev (List.foldl covOne [] a)
      end

  fun jaccard {strandAware : bool} (a : BioCoord.region list, b : BioCoord.region list) : jaccard_stats =
    let
      val ma = merge {maxDistance = zero64, strandAware = strandAware}
                 (List.filter (fn r => not (BioCoord.isEmptySpan (BioCoord.regionSpan r))) a)
      val mb = merge {maxDistance = zero64, strandAware = strandAware}
                 (List.filter (fn r => not (BioCoord.isEmptySpan (BioCoord.regionSpan r))) b)
      fun sumLen (r, acc) = IntInf.+ (acc, Int64.toLarge (BioCoord.regionLength r))
      val sumA = List.foldl sumLen (IntInf.fromInt 0) ma
      val sumB = List.foldl sumLen (IntInf.fromInt 0) mb
      fun cmpGroupKey (ra : BioCoord.region, rb : BioCoord.region) : order =
        case String.compare (BioCoord.regionChrom ra, BioCoord.regionChrom rb) of
          EQUAL =>
            if strandAware then
              let
                fun rank BioCoord.Plus = 0
                  | rank BioCoord.Minus = 1
                  | rank BioCoord.Unstranded = 2
              in
                Int.compare (rank (BioCoord.regionStrand ra), rank (BioCoord.regionStrand rb))
              end
            else EQUAL
        | ord => ord
      fun sweep ([], _, interSum, interCnt) = (interSum, interCnt)
        | sweep (_, [], interSum, interCnt) = (interSum, interCnt)
        | sweep (ra :: ras, rb :: rbs, interSum, interCnt) =
            case cmpGroupKey (ra, rb) of
              LESS => sweep (ras, rb :: rbs, interSum, interCnt)
            | GREATER => sweep (ra :: ras, rbs, interSum, interCnt)
            | EQUAL =>
                let
                  val {start = as0, stop = ae0} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan ra)
                  val {start = bs0, stop = be0} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan rb)
                  val ovS = Int64.max (as0, bs0)
                  val ovE = Int64.min (ae0, be0)
                  val (interSum', interCnt') =
                    if Int64.< (ovS, ovE) then
                      (IntInf.+ (interSum, Int64.toLarge (Int64.- (ovE, ovS))), interCnt + 1)
                    else
                      (interSum, interCnt)
                in
                  if Int64.< (ae0, be0) then sweep (ras, rb :: rbs, interSum', interCnt')
                  else if Int64.< (be0, ae0) then sweep (ra :: ras, rbs, interSum', interCnt')
                  else sweep (ras, rbs, interSum', interCnt')
                end
      val (interBases, nInter) = sweep (ma, mb, IntInf.fromInt 0, 0)
      val unionBases = IntInf.- (IntInf.+ (sumA, sumB), interBases)
      val j =
        if IntInf.<= (unionBases, IntInf.fromInt 0) then 0.0
        else Real.fromLargeInt interBases / Real.fromLargeInt unionBases
    in
      {intersectionBases = interBases,
       unionBases = unionBases,
       jaccard = j,
       nIntersections = nInter}
    end

  fun lookupChromSize (sizeMap : Int64.int StringMap.map, chrom : string) : Int64.int =
    case StringMap.find (sizeMap, chrom) of
      SOME sz => sz
    | NONE => failArg ("UNKNOWN_CHROM", "chromosome '" ^ chrom ^ "' not present in genome_sizes")

  fun flank {sizes : genome_sizes, left : Int64.int, right : Int64.int, strandAware : bool}
            (regs : BioCoord.region list) : BioCoord.region list =
    if Int64.< (left, zero64) orelse Int64.< (right, zero64) then
      failArg ("NEGATIVE_FLANK", "flank left and right must be >= 0")
    else
      let
        val sizeMap = validateSizes sizes
        fun flankOne (r : BioCoord.region, acc : BioCoord.region list) =
          let
            val chrom = BioCoord.regionChrom r
            val strand = BioCoord.regionStrand r
            val chromSize = lookupChromSize (sizeMap, chrom)
            val {start = s, stop = e} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan r)
            val (l, rt) =
              if strandAware andalso strand = BioCoord.Minus then (right, left)
              else (left, right)
            val acc1 =
              if Int64.> (l, zero64) andalso Int64.> (s, zero64) then
                let
                  val ls = if Int64.>= (s, l) then Int64.- (s, l) else zero64
                  val le = Int64.min (chromSize, s)
                in
                  if Int64.< (ls, le) then
                    BioCoord.makeRegion {
                      chrom = chrom,
                      span = BioCoord.fromZeroHalfOpen {start = ls, stop = le},
                      strand = strand
                    } :: acc
                  else acc
                end
              else acc
            val acc2 =
              if Int64.> (rt, zero64) andalso Int64.< (e, chromSize) then
                let
                  val rs = Int64.max (zero64, e)
                  val re =
                    if Int64.> (rt, Int64.- (chromSize, e)) then chromSize
                    else Int64.+ (e, rt)
                in
                  if Int64.< (rs, re) then
                    BioCoord.makeRegion {
                      chrom = chrom,
                      span = BioCoord.fromZeroHalfOpen {start = rs, stop = re},
                      strand = strand
                    } :: acc1
                  else acc1
                end
              else acc1
          in
            acc2
          end
      in
        List.rev (List.foldl flankOne [] regs)
      end

  fun slop {sizes : genome_sizes, left : Int64.int, right : Int64.int, strandAware : bool}
           (regs : BioCoord.region list) : BioCoord.region list =
    if Int64.< (left, zero64) orelse Int64.< (right, zero64) then
      failArg ("NEGATIVE_SLOP", "slop left and right must be >= 0")
    else
      let
        val sizeMap = validateSizes sizes
        fun slopOne (r : BioCoord.region, acc : BioCoord.region list) =
          let
            val chrom = BioCoord.regionChrom r
            val strand = BioCoord.regionStrand r
            val chromSize = lookupChromSize (sizeMap, chrom)
            val {start = s, stop = e} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan r)
            val (l, rt) =
              if strandAware andalso strand = BioCoord.Minus then (right, left)
              else (left, right)
            val ns0 = if Int64.>= (s, l) then Int64.- (s, l) else zero64
            val ns = Int64.min (chromSize, ns0)
            val ne =
              if Int64.>= (e, chromSize) then chromSize
              else if Int64.> (rt, Int64.- (chromSize, e)) then chromSize
              else Int64.+ (e, rt)
          in
            if Int64.< (ns, ne) orelse (s = e andalso Int64.<= (s, chromSize) andalso ns = ne) then
              BioCoord.makeRegion {
                chrom = chrom,
                span = BioCoord.fromZeroHalfOpen {start = ns, stop = ne},
                strand = strand
              } :: acc
            else acc
          end
      in
        List.rev (List.foldl slopOne [] regs)
      end

  fun shift {sizes : genome_sizes, delta : Int64.int} (regs : BioCoord.region list) : BioCoord.region list =
    let
      val sizeMap = validateSizes sizes
      val deltaInf = Int64.toLarge delta
      val zeroInf = IntInf.fromInt 0
      fun shiftOne (r : BioCoord.region, acc : BioCoord.region list) =
        let
          val chrom = BioCoord.regionChrom r
          val strand = BioCoord.regionStrand r
          val chromSize = lookupChromSize (sizeMap, chrom)
          val szInf = Int64.toLarge chromSize
          val {start = s, stop = e} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan r)
          val s' = IntInf.+ (Int64.toLarge s, deltaInf)
          val e' = IntInf.+ (Int64.toLarge e, deltaInf)
        in
          if s = e then
            if IntInf.>= (s', zeroInf) andalso IntInf.<= (s', szInf) then
              BioCoord.makeRegion {
                chrom = chrom,
                span = BioCoord.pointZero (Int64.fromLarge s'),
                strand = strand
              } :: acc
            else acc
          else
            let
              val cs = IntInf.max (zeroInf, IntInf.min (szInf, s'))
              val ce = IntInf.max (zeroInf, IntInf.min (szInf, e'))
            in
              if IntInf.< (cs, ce) then
                BioCoord.makeRegion {
                  chrom = chrom,
                  span = BioCoord.fromZeroHalfOpen {
                    start = Int64.fromLarge cs,
                    stop = Int64.fromLarge ce
                  },
                  strand = strand
                } :: acc
              else acc
            end
        end
    in
      List.rev (List.foldl shiftOne [] regs)
    end

  fun tile {windowSize : Int64.int, stepSize : Int64.int} (sizes : genome_sizes) : BioCoord.region list =
    if Int64.<= (windowSize, zero64) orelse Int64.<= (stepSize, zero64) then
      failArg ("INVALID_TILE_SIZE", "tile windowSize and stepSize must be > 0")
    else
      let
        val _ = validateSizes sizes
        val winInf = Int64.toLarge windowSize
        val stepInf = Int64.toLarge stepSize
        fun tileChrom ((chrom, chromSize), acc) =
          let
            val szInf = Int64.toLarge chromSize
            fun loop (pos : IntInf.int, out : BioCoord.region list) =
              if IntInf.>= (pos, szInf) then out
              else
                let
                  val stop = IntInf.min (szInf, IntInf.+ (pos, winInf))
                  val reg = BioCoord.makeRegion {
                    chrom = chrom,
                    span = BioCoord.fromZeroHalfOpen {
                      start = Int64.fromLarge pos,
                      stop = Int64.fromLarge stop
                    },
                    strand = BioCoord.Unstranded
                  }
                in
                  loop (IntInf.+ (pos, stepInf), reg :: out)
                end
          in
            loop (IntInf.fromInt 0, acc)
          end
      in
        List.rev (List.foldl tileChrom [] sizes)
      end
end
