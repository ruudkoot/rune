(* IVOA MOC 2.0 (Multi-Order Coverage) spatial (`SMOC`), temporal (`TMOC`), and
   space-time (`STMOC`) sky/time coverage maps with O(n+m) set algebra and
   lossless ASCII, JSON (`lib/json`), and FITS `NUNIQ` (`Fits`) codecs.

   Implements: ASTRO_MOC *)
structure AstroMoc :> ASTRO_MOC =
struct
  type interval = Word64.word * Word64.word
  type smoc = interval vector
  type tmoc = interval vector

  type st_seg = {
    lo : Word64.word,
    hi : Word64.word,
    space : smoc
  }
  type stmoc = st_seg vector

  val maxSmocOrder : int = 29
  val maxTmocOrder : int = 61
  val npix29 : Word64.word = 0wx3000000000000000 (* 12 * 4^29 *)
  val maxTick61 : Word64.word = 0wx2000000000000000 (* 2^61 microseconds *)
  val usPerDayReal : real = 86400000000.0
  val usPerHalfDayInf : IntInf.int = 43200000000

  fun fail (code, ctx, msg) =
    raise AstroError.AstroError {
      code = code,
      context = ctx,
      message = msg
    }

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun outOfRange (ctx, msg) = fail (AstroError.OutOfRange, ctx, msg)
  fun formatErr (ctx, msg) = fail (AstroError.FormatError, ctx, msg)
  fun limitErr (ctx, msg) = fail (AstroError.LimitExceeded, ctx, msg)

  (* ---- Generic Interval Algebra (O(n log n) normalize, O(n + m) set ops) ---- *)

  fun cmpInterval ((a1, a2) : interval, (b1, b2) : interval) : order =
    case Word64.compare (a1, b1) of
      EQUAL => Word64.compare (a2, b2)
    | ord => ord

  fun normalizeIntervals (v : interval vector) : interval vector =
    if Vector.length v = 0 then v
    else
      let
        val sorted = VectorSort.sort cmpInterval v
        val n = Vector.length sorted
        fun loop (i, curLo, curHi, acc) =
          if i >= n then Vector.fromList (List.rev ((curLo, curHi) :: acc))
          else
            let
              val (lo, hi) = Vector.sub (sorted, i)
            in
              if Word64.>= (lo, hi) then loop (i + 1, curLo, curHi, acc)
              else if Word64.<= (lo, curHi) then
                let val hi' = if Word64.> (hi, curHi) then hi else curHi
                in loop (i + 1, curLo, hi', acc) end
              else
                loop (i + 1, lo, hi, (curLo, curHi) :: acc)
            end
        fun findFirst i =
          if i >= n then Vector.fromList []
          else
            let val (lo, hi) = Vector.sub (sorted, i)
            in
              if Word64.< (lo, hi) then loop (i + 1, lo, hi, [])
              else findFirst (i + 1)
            end
      in
        findFirst 0
      end

  fun pushMerged (acc : interval list, lo : Word64.word, hi : Word64.word) : interval list =
    if Word64.>= (lo, hi) then acc
    else
      case acc of
        [] => [(lo, hi)]
      | (pLo, pHi) :: rest =>
          if Word64.<= (lo, pHi) then
            (pLo, if Word64.> (hi, pHi) then hi else pHi) :: rest
          else
            (lo, hi) :: acc

  fun unionIntervals (a : interval vector, b : interval vector) : interval vector =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun step (ia, ib, acc) =
        if ia >= na andalso ib >= nb then Vector.fromList (List.rev acc)
        else if ia >= na then
          let val (lo, hi) = Vector.sub (b, ib)
          in step (ia, ib + 1, pushMerged (acc, lo, hi)) end
        else if ib >= nb then
          let val (lo, hi) = Vector.sub (a, ia)
          in step (ia + 1, ib, pushMerged (acc, lo, hi)) end
        else
          let
            val (aLo, aHi) = Vector.sub (a, ia)
            val (bLo, bHi) = Vector.sub (b, ib)
          in
            if Word64.<= (aLo, bLo) then
              step (ia + 1, ib, pushMerged (acc, aLo, aHi))
            else
              step (ia, ib + 1, pushMerged (acc, bLo, bHi))
          end
    in
      step (0, 0, [])
    end

  fun intersectIntervals (a : interval vector, b : interval vector) : interval vector =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun step (ia, ib, acc) =
        if ia >= na orelse ib >= nb then Vector.fromList (List.rev acc)
        else
          let
            val (aLo, aHi) = Vector.sub (a, ia)
            val (bLo, bHi) = Vector.sub (b, ib)
            val lo = if Word64.> (aLo, bLo) then aLo else bLo
            val hi = if Word64.< (aHi, bHi) then aHi else bHi
            val acc' = if Word64.< (lo, hi) then (lo, hi) :: acc else acc
          in
            if Word64.<= (aHi, bHi) then step (ia + 1, ib, acc')
            else step (ia, ib + 1, acc')
          end
    in
      step (0, 0, [])
    end

  fun diffIntervals (a : interval vector, b : interval vector) : interval vector =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun step (ia, ib, curLo, curHi, acc) =
        if ia >= na then Vector.fromList (List.rev acc)
        else if ib >= nb then
          let
            val acc' = if Word64.< (curLo, curHi) then (curLo, curHi) :: acc else acc
            val ia' = ia + 1
          in
            if ia' >= na then Vector.fromList (List.rev acc')
            else
              let val (nLo, nHi) = Vector.sub (a, ia')
              in step (ia', ib, nLo, nHi, acc') end
          end
        else
          let
            val (bLo, bHi) = Vector.sub (b, ib)
          in
            if Word64.<= (bHi, curLo) then
              step (ia, ib + 1, curLo, curHi, acc)
            else if Word64.>= (bLo, curHi) then
              let
                val acc' = if Word64.< (curLo, curHi) then (curLo, curHi) :: acc else acc
                val ia' = ia + 1
              in
                if ia' >= na then Vector.fromList (List.rev acc')
                else
                  let val (nLo, nHi) = Vector.sub (a, ia')
                  in step (ia', ib, nLo, nHi, acc') end
              end
            else
              let
                val acc' = if Word64.< (curLo, bLo) then (curLo, bLo) :: acc else acc
              in
                if Word64.< (bHi, curHi) then
                  step (ia, ib + 1, bHi, curHi, acc')
                else
                  let val ia' = ia + 1 in
                    if ia' >= na then Vector.fromList (List.rev acc')
                    else
                      let val (nLo, nHi) = Vector.sub (a, ia')
                      in step (ia', ib, nLo, nHi, acc') end
                  end
              end
          end
    in
      if na = 0 then a
      else
        let val (a0, a1) = Vector.sub (a, 0)
        in step (0, 0, a0, a1, []) end
    end

  fun containsPoint (v : interval vector, x : Word64.word) : bool =
    let
      val n = Vector.length v
      fun bsearch (lo, hi) =
        if lo >= hi then false
        else
          let
            val mid = lo + (hi - lo) div 2
            val (a, b) = Vector.sub (v, mid)
          in
            if Word64.< (x, a) then bsearch (lo, mid)
            else if Word64.>= (x, b) then bsearch (mid + 1, hi)
            else true
          end
    in
      bsearch (0, n)
    end

  fun ctz64 (w : Word64.word) : int =
    if w = 0w0 then 64
    else
      let
        fun loop (x, n) =
          if Word64.andb (x, 0w1) = 0w1 then n
          else loop (Word64.>> (x, 0w1), n + 1)
      in
        loop (w, 0)
      end

  (* ---- SMOC Construction & Set Algebra ---- *)

  val emptySmoc : smoc = Vector.fromList []
  val fullSkySmoc : smoc = Vector.fromList [(0w0, npix29)]

  fun npixAtOrder (ord : int) : Word64.word =
    Word64.* (0w12, Word64.<< (0w1, Word.fromInt (2 * ord)))

  fun smocFromCells {maxOrder : int, cells : (int * Healpix.pix) vector} : smoc =
    let
      val ctx = "AstroMoc.smocFromCells"
      val () =
        if maxOrder < 0 orelse maxOrder > maxSmocOrder then
          outOfRange (ctx, "maxOrder must be in [0, 29]")
        else ()
      val ranges = Vector.map (fn (ord, p) =>
        let
          val () =
            if ord < 0 orelse ord > maxOrder then
              outOfRange (ctx, "cell order out of [0, maxOrder]")
            else ()
          val np = npixAtOrder ord
          val () =
            if Word64.>= (p, np) then
              outOfRange (ctx, "HEALPix pixel index out of bounds for order")
            else ()
          val sh = Word.fromInt (2 * (maxSmocOrder - ord))
        in
          (Word64.<< (p, sh), Word64.<< (Word64.+ (p, 0w1), sh))
        end) cells
    in
      normalizeIntervals ranges
    end

  fun smocFromUniqs (lim : AstroError.limits) (uniqs : Healpix.uniq vector) : smoc =
    let
      val ctx = "AstroMoc.smocFromUniqs"
      val () = AstroError.validateLimits lim
      val n = Vector.length uniqs
      val () =
        if n > #maxMocRanges lim then
          limitErr (ctx, "UNIQ cell count exceeds limits.maxMocRanges")
        else ()
      val ranges = Vector.map (fn u =>
        let
          val (ord, p) = Healpix.fromUniq u
          val sh = Word.fromInt (2 * (maxSmocOrder - ord))
        in
          (Word64.<< (p, sh), Word64.<< (Word64.+ (p, 0w1), sh))
        end) uniqs
      val norm = normalizeIntervals ranges
      val () =
        if Vector.length norm > #maxMocRanges lim then
          limitErr (ctx, "normalized MOC range count exceeds limits.maxMocRanges")
        else ()
    in
      norm
    end

  fun smocFromCone {order : int, lon : AstroConst.angle, lat : AstroConst.angle, radius : AstroConst.angle} : smoc =
    let
      val ctx = "AstroMoc.smocFromCone"
      val () =
        if order < 0 orelse order > maxSmocOrder then
          outOfRange (ctx, "order must be in [0, 29]")
        else ()
      val nside = Healpix.orderToNside order
      val center = AstroConst.sphericalToUnit {lon = lon, lat = lat}
      val rad = AstroConst.toRad radius
      val pixs = Healpix.queryDisc (Healpix.Nested, nside) {center = center, radiusRad = rad, inclusive = true}
      val sh = Word.fromInt (2 * (maxSmocOrder - order))
    in
      normalizeIntervals (Vector.map (fn p =>
        (Word64.<< (p, sh), Word64.<< (Word64.+ (p, 0w1), sh))) pixs)
    end

  fun smocFromPolygon {order : int, vertices : AstroConst.vec3 vector} : smoc =
    let
      val ctx = "AstroMoc.smocFromPolygon"
      val () =
        if order < 0 orelse order > maxSmocOrder then
          outOfRange (ctx, "order must be in [0, 29]")
        else ()
      val nside = Healpix.orderToNside order
      val pixs = Healpix.queryPolygon (Healpix.Nested, nside) {vertices = vertices, inclusive = true}
      val sh = Word.fromInt (2 * (maxSmocOrder - order))
    in
      normalizeIntervals (Vector.map (fn p =>
        (Word64.<< (p, sh), Word64.<< (Word64.+ (p, 0w1), sh))) pixs)
    end

  fun smocMaxOrder (m : smoc) : int =
    Vector.foldl (fn ((lo, hi), mx) =>
      let
        val tzL = if lo = 0w0 then 58 else Int.min (58, ctz64 lo)
        val tzH = if hi = 0w0 then 58 else Int.min (58, ctz64 hi)
        val ord = maxSmocOrder - (Int.min (tzL, tzH) div 2)
      in
        Int.max (mx, Int.max (0, ord))
      end) 0 m

  fun smocSkyFraction (m : smoc) : real =
    let
      val tot = Vector.foldl (fn ((lo, hi), acc : IntInf.int) =>
        IntInf.+ (acc, Word64.toLargeInt (Word64.- (hi, lo)))) 0 m
    in
      Real.fromLargeInt tot / Real.fromLargeInt (Word64.toLargeInt npix29)
    end

  fun smocContains (m : smoc, {lon : AstroConst.angle, lat : AstroConst.angle}) : bool =
    let
      val nside29 = Healpix.orderToNside maxSmocOrder
      val p29 = Healpix.lonLat2pix (Healpix.Nested, nside29) {lon = lon, lat = lat}
    in
      containsPoint (m, p29)
    end

  fun smocUnion (a : smoc, b : smoc) : smoc = unionIntervals (a, b)
  fun smocIntersection (a : smoc, b : smoc) : smoc = intersectIntervals (a, b)
  fun smocDifference (a : smoc, b : smoc) : smoc = diffIntervals (a, b)
  fun smocSymmetricDiff (a : smoc, b : smoc) : smoc =
    unionIntervals (diffIntervals (a, b), diffIntervals (b, a))
  fun smocComplement (m : smoc) : smoc = diffIntervals (fullSkySmoc, m)

  fun smocDegrade (newOrder : int, m : smoc) : smoc =
    let
      val ctx = "AstroMoc.smocDegrade"
      val () =
        if newOrder < 0 orelse newOrder > maxSmocOrder then
          outOfRange (ctx, "newOrder must be in [0, 29]")
        else ()
      val sh = Word.fromInt (2 * (maxSmocOrder - newOrder))
      val step = Word64.<< (0w1, sh)
      val stepM1 = Word64.- (step, 0w1)
      val mask = Word64.notb stepM1
      val degraded = Vector.map (fn (lo, hi) =>
        let
          val lo' = Word64.andb (lo, mask)
          val hi' = Word64.andb (Word64.+ (hi, stepM1), mask)
        in
          (lo', if Word64.> (hi', npix29) then npix29 else hi')
        end) m
    in
      normalizeIntervals degraded
    end

  fun decomposeSmocCells (m : smoc) : (int * Healpix.pix) list =
    let
      fun emitInterval ((lo0, hi0), acc) =
        let
          fun loop (lo : Word64.word, acc0) =
            if Word64.>= (lo, hi0) then acc0
            else
              let
                val tz = if lo = 0w0 then 58 else Int.min (58, ctz64 lo)
                val startOrd = Int.max (0, maxSmocOrder - (tz div 2))
                fun findOrd k =
                  let
                    val sh = Word.fromInt (2 * (maxSmocOrder - k))
                    val sz = Word64.<< (0w1, sh)
                  in
                    if Word64.<= (Word64.+ (lo, sz), hi0) then (k, sh, sz)
                    else findOrd (k + 1)
                  end
                val (ord, sh, sz) = findOrd startOrd
                val pix = Word64.>> (lo, sh)
              in
                loop (Word64.+ (lo, sz), (ord, pix) :: acc0)
              end
        in
          loop (lo0, acc)
        end
    in
      List.rev (Vector.foldl emitInterval [] m)
    end

  fun smocToUniqs (m : smoc) : Healpix.uniq vector =
    let
      val cells = decomposeSmocCells m
      val uniqs = Vector.fromList (List.map Healpix.toUniq cells)
    in
      VectorSort.sort Word64.compare uniqs
    end

  (* ---- TMOC & STMOC ---- *)

  val emptyTmoc : tmoc = Vector.fromList []

  fun timeToTick61 (ctx : string, tm : AstroTime.t) : Word64.word =
    let
      val tcb = AstroTime.convert AstroTime.defaultContext AstroTime.TCB tm
      val (jd1, jd2) = AstroTime.toJd2 tcb
      val halfDays = Real.toLargeInt IEEEReal.TO_NEAREST (jd1 * 2.0)
      val us1 = IntInf.* (halfDays, usPerHalfDayInf)
      val us2 = Real.toLargeInt IEEEReal.TO_NEGINF (jd2 * usPerDayReal)
      val us = IntInf.+ (us1, us2)
    in
      if us < 0 orelse us >= Word64.toLargeInt maxTick61 then
        outOfRange (ctx, "time outside TMOC [0, 2^61) microsecond JD TCB range")
      else
        Word64.fromLargeInt us
    end

  fun tmocFromIntervals {order : int, intervals : (AstroTime.t * AstroTime.t) list} : tmoc =
    let
      val ctx = "AstroMoc.tmocFromIntervals"
      val () =
        if order < 0 orelse order > maxTmocOrder then
          outOfRange (ctx, "TMOC order must be in [0, 61]")
        else ()
      val sh = Word.fromInt (maxTmocOrder - order)
      val step = Word64.<< (0w1, sh)
      val stepM1 = Word64.- (step, 0w1)
      val mask = Word64.notb stepM1
      val raw = List.mapPartial (fn (t0, t1) =>
        let
          val u0 = timeToTick61 (ctx, t0)
          val u1 = timeToTick61 (ctx, t1)
        in
          if Word64.> (u0, u1) then
            invalidArg (ctx, "TMOC interval start > stop")
          else if u0 = u1 then NONE
          else
            let
              val lo = Word64.andb (u0, mask)
              val hi0 = Word64.andb (Word64.+ (u1, stepM1), mask)
              val hi = if Word64.> (hi0, maxTick61) then maxTick61 else hi0
            in
              SOME (lo, hi)
            end
        end) intervals
    in
      normalizeIntervals (Vector.fromList raw)
    end

  fun tmocContains (m : tmoc, tm : AstroTime.t) : bool =
    let
      val u = timeToTick61 ("AstroMoc.tmocContains", tm)
    in
      containsPoint (m, u)
    end

  fun tmocUnion (a : tmoc, b : tmoc) : tmoc = unionIntervals (a, b)
  fun tmocIntersection (a : tmoc, b : tmoc) : tmoc = intersectIntervals (a, b)
  fun tmocDifference (a : tmoc, b : tmoc) : tmoc = diffIntervals (a, b)

  fun sameSmoc (a : smoc, b : smoc) : bool =
    Vector.length a = Vector.length b
    andalso Vector.foldli (fn (i, p, ok) => ok andalso p = Vector.sub (b, i)) true a

  fun pushStSeg (acc : st_seg list, lo : Word64.word, hi : Word64.word, sp : smoc) : st_seg list =
    if Word64.>= (lo, hi) orelse Vector.length sp = 0 then acc
    else
      case acc of
        [] => [{lo = lo, hi = hi, space = sp}]
      | (prev as {lo = pLo, hi = pHi, space = pSp}) :: rest =>
          if pHi = lo andalso sameSmoc (pSp, sp) then
            {lo = pLo, hi = hi, space = pSp} :: rest
          else
            {lo = lo, hi = hi, space = sp} :: prev :: rest

  fun combineStmoc (comb : smoc * smoc -> smoc) (a : stmoc, b : stmoc) : stmoc =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun minW (x, y) = if Word64.< (x, y) then x else y
      fun maxW (x, y) = if Word64.> (x, y) then x else y
      fun step (ia, ib, curT, acc) =
        if ia >= na andalso ib >= nb then
          Vector.fromList (List.rev acc)
        else
          let
            val aActive = ia < na
            val bActive = ib < nb
            val nextStart =
              if not aActive then #lo (Vector.sub (b, ib))
              else if not bActive then #lo (Vector.sub (a, ia))
              else
                let
                  val sa = Vector.sub (a, ia)
                  val sb = Vector.sub (b, ib)
                in
                  if Word64.> (#lo sa, curT) andalso Word64.> (#lo sb, curT) then
                    minW (#lo sa, #lo sb)
                  else curT
                end
            val t0 = maxW (curT, nextStart)
            (* Determine end of elementary slice [t0, t1) *)
            val t1A =
              if aActive then
                let val sa = Vector.sub (a, ia)
                in if Word64.<= (#lo sa, t0) then #hi sa else #lo sa end
              else maxTick61
            val t1B =
              if bActive then
                let val sb = Vector.sub (b, ib)
                in if Word64.<= (#lo sb, t0) then #hi sb else #lo sb end
              else maxTick61
            val t1 = minW (t1A, t1B)
            val spA =
              if aActive andalso Word64.<= (#lo (Vector.sub (a, ia)), t0) then
                #space (Vector.sub (a, ia))
              else emptySmoc
            val spB =
              if bActive andalso Word64.<= (#lo (Vector.sub (b, ib)), t0) then
                #space (Vector.sub (b, ib))
              else emptySmoc
            val sp = comb (spA, spB)
            val acc' = pushStSeg (acc, t0, t1, sp)
            val ia' = if aActive andalso Word64.<= (#hi (Vector.sub (a, ia)), t1) then ia + 1 else ia
            val ib' = if bActive andalso Word64.<= (#hi (Vector.sub (b, ib)), t1) then ib + 1 else ib
          in
            step (ia', ib', t1, acc')
          end
    in
      step (0, 0, 0w0, [])
    end

  fun stmocUnion (a : stmoc, b : stmoc) : stmoc = combineStmoc smocUnion (a, b)
  fun stmocIntersection (a : stmoc, b : stmoc) : stmoc = combineStmoc smocIntersection (a, b)

  fun stmocFromPairs (pairs : (tmoc * smoc) list) : stmoc =
    let
      val singles = List.map (fn (tm, sp) =>
        if Vector.length tm = 0 orelse Vector.length sp = 0 then Vector.fromList []
        else Vector.map (fn (lo, hi) => {lo = lo, hi = hi, space = sp}) tm) pairs
      fun mergeAll [] = Vector.fromList []
        | mergeAll [x] = x
        | mergeAll xs =
            let
              val half = List.length xs div 2
              val left = List.take (xs, half)
              val right = List.drop (xs, half)
            in
              stmocUnion (mergeAll left, mergeAll right)
            end
    in
      mergeAll singles
    end

  fun stmocQuerySpace (st : stmoc, tm : AstroTime.t) : smoc =
    let
      val u = timeToTick61 ("AstroMoc.stmocQuerySpace", tm)
      val n = Vector.length st
      fun bsearch (lo, hi) =
        if lo >= hi then emptySmoc
        else
          let
            val mid = lo + (hi - lo) div 2
            val seg = Vector.sub (st, mid)
          in
            if Word64.< (u, #lo seg) then bsearch (lo, mid)
            else if Word64.>= (u, #hi seg) then bsearch (mid + 1, hi)
            else #space seg
          end
    in
      bsearch (0, n)
    end

  fun stmocQueryTime (st : stmoc, pt : {lon : AstroConst.angle, lat : AstroConst.angle}) : tmoc =
    let
      val acc = Vector.foldl (fn ({lo, hi, space}, lst) =>
        if smocContains (space, pt) then pushMerged (lst, lo, hi)
        else lst) [] st
    in
      Vector.fromList (List.rev acc)
    end

  (* ---- IVOA MOC 2.0 Codecs (ASCII, JSON, FITS) ---- *)

  fun parseNonNegIntInf (ctx : string, s : string) : IntInf.int =
    let
      val n = String.size s
      val () = if n = 0 then formatErr (ctx, "expected unsigned integer") else ()
      fun loop (i, acc : IntInf.int) =
        if i >= n then acc
        else
          let val c = String.sub (s, i) in
            if c >= #"0" andalso c <= #"9" then
              loop (i + 1, IntInf.+ (IntInf.* (acc, 10), IntInf.fromInt (Char.ord c - Char.ord #"0")))
            else
              formatErr (ctx, "invalid integer token: " ^ s)
          end
    in
      loop (0, 0)
    end

  fun smocFromAscii (lim : AstroError.limits) (text : string) : smoc =
    let
      val ctx = "AstroMoc.smocFromAscii"
      val () = AstroError.validateLimits lim
      val maxRanges = #maxMocRanges lim
      val maxRangesInf = IntInf.fromInt maxRanges
      val toks = String.tokens Ascii.isSpace text
      val curOrder : int option ref = ref NONE
      val rangeCount = ref 0
      val acc : interval list ref = ref []

      fun addCellOrRange (ord : int, tok : string) =
        if tok = "" then ()
        else
          let
            val npixOrdInf = Word64.toLargeInt (npixAtOrder ord)
            val (loInf, hiInf) =
              case String.fields (fn c => c = #"-") tok of
                [single] =>
                  let val p = parseNonNegIntInf (ctx, single)
                  in (p, p) end
              | [aStr, bStr] =>
                  let
                    val a = parseNonNegIntInf (ctx, aStr)
                    val b = parseNonNegIntInf (ctx, bStr)
                  in
                    if b < a then formatErr (ctx, "descending range in SMOC ASCII: " ^ tok)
                    else (a, b)
                  end
              | _ => formatErr (ctx, "malformed range token in SMOC ASCII: " ^ tok)
            val () =
              if hiInf >= npixOrdInf then
                outOfRange (ctx, "SMOC pixel index exceeds 12 * 4^order")
              else ()
            val () = (
              rangeCount := !rangeCount + 1;
              if !rangeCount > maxRanges then
                limitErr (ctx, "SMOC range count exceeds limits.maxMocRanges")
              else ()
            )
            val span = IntInf.+ (IntInf.- (hiInf, loInf), 1)
            val () =
              if span > maxRangesInf then
                limitErr (ctx, "SMOC range span exceeds limits.maxMocRanges")
              else ()
            val sh = Word.fromInt (2 * (maxSmocOrder - ord))
            val lo29 = Word64.<< (Word64.fromLargeInt loInf, sh)
            val hi29 = Word64.<< (Word64.+ (Word64.fromLargeInt hiInf, 0w1), sh)
          in
            acc := (lo29, hi29) :: (!acc)
          end

      fun processTok tok =
        case String.fields (fn c => c = #"/") tok of
          [single] =>
            (case !curOrder of
               NONE => formatErr (ctx, "SMOC cell without preceding order/: " ^ tok)
             | SOME ord => addCellOrRange (ord, single))
        | [ordRaw, rest] =>
            let
              val ordClean =
                if String.size ordRaw > 0 andalso (String.sub (ordRaw, 0) = #"s" orelse String.sub (ordRaw, 0) = #"S") then
                  String.extract (ordRaw, 1, NONE)
                else if String.size ordRaw > 0 andalso (String.sub (ordRaw, 0) = #"t" orelse String.sub (ordRaw, 0) = #"T") then
                  formatErr (ctx, "unexpected TMOC prefix 't' in smocFromAscii: " ^ tok)
                else ordRaw
              val ordInf = parseNonNegIntInf (ctx, ordClean)
              val () =
                if ordInf > IntInf.fromInt maxSmocOrder then
                  outOfRange (ctx, "SMOC order exceeds 29")
                else ()
              val ord = IntInf.toInt ordInf
            in
              curOrder := SOME ord;
              addCellOrRange (ord, rest)
            end
        | _ => formatErr (ctx, "malformed '/' in SMOC ASCII token: " ^ tok)

      val () = List.app processTok toks
    in
      normalizeIntervals (Vector.fromList (!acc))
    end

  fun groupRuns (cells : (int * Word64.word) list) : (int * (Word64.word * Word64.word) list) list =
    let
      fun finishOrd (ord, lo, hi, runsRev, groupsRev) =
        (ord, List.rev ((lo, hi) :: runsRev)) :: groupsRev
      fun step ([], curOpt, groupsRev) =
            (case curOpt of
               NONE => List.rev groupsRev
             | SOME (ord, lo, hi, runsRev) => List.rev (finishOrd (ord, lo, hi, runsRev, groupsRev)))
        | step ((ord, p) :: rest, NONE, groupsRev) =
            step (rest, SOME (ord, p, p, []), groupsRev)
        | step ((ord, p) :: rest, SOME (cOrd, lo, hi, runsRev), groupsRev) =
            if ord = cOrd andalso p = Word64.+ (hi, 0w1) then
              step (rest, SOME (cOrd, lo, p, runsRev), groupsRev)
            else if ord = cOrd then
              step (rest, SOME (cOrd, p, p, (lo, hi) :: runsRev), groupsRev)
            else
              step (rest, SOME (ord, p, p, []), finishOrd (cOrd, lo, hi, runsRev, groupsRev))
    in
      step (cells, NONE, [])
    end

  fun cmpOrderPix ((o1, p1) : int * Word64.word, (o2, p2) : int * Word64.word) : order =
    case Int.compare (o1, o2) of
      EQUAL => Word64.compare (p1, p2)
    | ord => ord

  fun smocToAscii (m : smoc) : string =
    let
      val cells = ListSort.sort cmpOrderPix (decomposeSmocCells m)
      val groups = groupRuns cells
      fun fmtRun (lo, hi) =
        if lo = hi then Word64.fmt StringCvt.DEC lo
        else Word64.fmt StringCvt.DEC lo ^ "-" ^ Word64.fmt StringCvt.DEC hi
      fun fmtGroup (ord, runs) =
        Int.toString ord ^ "/" ^ String.concatWith " " (List.map fmtRun runs)
    in
      String.concatWith " " (List.map fmtGroup groups)
    end

  fun smocFromJson (lim : AstroError.limits) (v : Json.value) : smoc =
    let
      val ctx = "AstroMoc.smocFromJson"
      val () = AstroError.validateLimits lim
      val maxRanges = #maxMocRanges lim
      val members =
        case Json.toObject v of
          SOME ms => ms
        | NONE => formatErr (ctx, "SMOC JSON must be an object mapping orders to pixel arrays")
      (* Pre-check total count before allocating intervals *)
      val totalCount = List.foldl (fn ((_, arrVal), acc) =>
        case Json.toArray arrVal of
          SOME xs => acc + List.length xs
        | NONE => formatErr (ctx, "SMOC JSON order entry must be an array")) 0 members
      val () =
        if totalCount > maxRanges then
          limitErr (ctx, "SMOC JSON pixel count exceeds limits.maxMocRanges")
        else ()
      val acc : interval list ref = ref []
      val () = List.app (fn (ordStr, arrVal) =>
        let
          val ordInf = parseNonNegIntInf (ctx, ordStr)
          val () =
            if ordInf > IntInf.fromInt maxSmocOrder then
              outOfRange (ctx, "SMOC JSON order exceeds 29")
            else ()
          val ord = IntInf.toInt ordInf
          val npixOrdInf = Word64.toLargeInt (npixAtOrder ord)
          val sh = Word.fromInt (2 * (maxSmocOrder - ord))
          val xs = Option.valOf (Json.toArray arrVal)
        in
          List.app (fn elem =>
            case Json.toIntInf elem of
              SOME pInf =>
                if pInf < 0 orelse pInf >= npixOrdInf then
                  outOfRange (ctx, "SMOC JSON pixel index out of range for order")
                else
                  let
                    val p = Word64.fromLargeInt pInf
                  in
                    acc := (Word64.<< (p, sh), Word64.<< (Word64.+ (p, 0w1), sh)) :: (!acc)
                  end
            | NONE => formatErr (ctx, "SMOC JSON pixel must be an integer")) xs
        end) members
    in
      normalizeIntervals (Vector.fromList (!acc))
    end

  fun smocToJson (m : smoc) : Json.value =
    let
      val cells = ListSort.sort cmpOrderPix (decomposeSmocCells m)
      fun groupByOrd ([], curOpt, acc) =
            (case curOpt of
               NONE => List.rev acc
             | SOME (ord, pixsRev) => List.rev ((Int.toString ord, Json.Array (List.rev pixsRev)) :: acc))
        | groupByOrd ((ord, p) :: rest, NONE, acc) =
            groupByOrd (rest, SOME (ord, [Json.intInf (Word64.toLargeInt p)]), acc)
        | groupByOrd ((ord, p) :: rest, SOME (cOrd, pixsRev), acc) =
            let
              val j = Json.intInf (Word64.toLargeInt p)
            in
              if ord = cOrd then
                groupByOrd (rest, SOME (cOrd, j :: pixsRev), acc)
              else
                groupByOrd (rest, SOME (ord, [j]), (Int.toString cOrd, Json.Array (List.rev pixsRev)) :: acc)
            end
    in
      Json.Object (groupByOrd (cells, NONE, []))
    end

  fun smocFromFits (hdu : Fits.hdu) : smoc =
    let
      val ctx = "AstroMoc.smocFromFits"
      val tbl =
        case #data hdu of
          Fits.TableData t => t
        | _ => formatErr (ctx, "SMOC FITS HDU must be a BINTABLE")
      val colName =
        case FitsTable.columnIndex (tbl, "NUNIQ") of
          SOME _ => "NUNIQ"
        | NONE =>
            (case FitsTable.columnIndex (tbl, "UNIQ") of
               SOME _ => "UNIQ"
             | NONE => fail (AstroError.MissingData, ctx, "missing NUNIQ column in SMOC FITS table"))
      val raw = FitsTable.getInt64s (tbl, colName)
      val uniqs = Vector.map (fn opt =>
        case opt of
          NONE => formatErr (ctx, "null value in SMOC NUNIQ column")
        | SOME u =>
            if u < 4 then formatErr (ctx, "invalid NUNIQ value < 4 in SMOC FITS table")
            else Word64.fromLargeInt (Int64.toLarge u)) raw
    in
      smocFromUniqs AstroError.defaultLimits uniqs
    end

  fun smocToFits (m : smoc) : Fits.hdu =
    let
      val uniqs = smocToUniqs m
      val maxOrd = smocMaxOrder m
      val useInt32 = maxOrd <= 13
      val sp : FitsTable.column_spec = {
        name = "NUNIQ",
        colType = if useInt32 then FitsTable.ColInt32 else FitsTable.ColInt64,
        repeat = FitsTable.Fixed 1,
        tdim = NONE,
        unit = NONE,
        tscale = NONE,
        tzero = NONE,
        tnull = NONE,
        tdisp = NONE,
        comment = SOME "HEALPix NUNIQ index"
      }
      val cells = Vector.map (fn u =>
        let
          val iv = Word64.toLargeInt u
        in
          if useInt32 then
            FitsTable.Int32Cell (Vector.fromList [Int32.fromLarge iv])
          else
            FitsTable.Int64Cell (Vector.fromList [Int64.fromLarge iv])
        end) uniqs
      val tbl = FitsTable.fromColumns [{spec = sp, cells = cells}]
      val h0 = Fits.emptyHeader
      val h1 = Fits.setCard (h0, "PIXTYPE", Fits.ValString "HEALPIX", SOME "HEALPix pixelization")
      val h2 = Fits.setCard (h1, "ORDERING", Fits.ValString "NUNIQ", SOME "NUNIQ coding")
      val h3 = Fits.setCard (h2, "COORDSYS", Fits.ValString "C", SOME "ICRS equatorial")
      val h4 = Fits.setCard (h3, "MOCORDER", Fits.ValInt (IntInf.fromInt maxOrd), SOME "Maximum MOC order")
      val h5 = Fits.setCard (h4, "MOCDIM", Fits.ValString "SPACE", SOME "IVOA MOC 2.0 spatial coverage")
      val h6 = Fits.setCard (h5, "MOCVERS", Fits.ValString "2.0", SOME "IVOA MOC version")
    in
      Fits.binTableHdu (SOME "MOC", h6, tbl)
    end

  fun tmocFromAscii (lim : AstroError.limits) (text : string) : tmoc =
    let
      val ctx = "AstroMoc.tmocFromAscii"
      val () = AstroError.validateLimits lim
      val maxRanges = #maxMocRanges lim
      val maxRangesInf = IntInf.fromInt maxRanges
      val toks = String.tokens Ascii.isSpace text
      val curOrder : int option ref = ref NONE
      val rangeCount = ref 0
      val acc : interval list ref = ref []

      fun addCellOrRange (ord : int, tok : string) =
        if tok = "" then ()
        else
          let
            val nCellsInf = IntInf.<< (1, Word.fromInt ord)
            val (loInf, hiInf) =
              case String.fields (fn c => c = #"-") tok of
                [single] =>
                  let val p = parseNonNegIntInf (ctx, single)
                  in (p, p) end
              | [aStr, bStr] =>
                  let
                    val a = parseNonNegIntInf (ctx, aStr)
                    val b = parseNonNegIntInf (ctx, bStr)
                  in
                    if b < a then formatErr (ctx, "descending range in TMOC ASCII: " ^ tok)
                    else (a, b)
                  end
              | _ => formatErr (ctx, "malformed range token in TMOC ASCII: " ^ tok)
            val () =
              if hiInf >= nCellsInf then
                outOfRange (ctx, "TMOC cell index exceeds 2^order")
              else ()
            val () = (
              rangeCount := !rangeCount + 1;
              if !rangeCount > maxRanges then
                limitErr (ctx, "TMOC range count exceeds limits.maxMocRanges")
              else ()
            )
            val span = IntInf.+ (IntInf.- (hiInf, loInf), 1)
            val () =
              if span > maxRangesInf then
                limitErr (ctx, "TMOC range span exceeds limits.maxMocRanges")
              else ()
            val sh = Word.fromInt (maxTmocOrder - ord)
            val lo61 = Word64.<< (Word64.fromLargeInt loInf, sh)
            val hi61 = Word64.<< (Word64.+ (Word64.fromLargeInt hiInf, 0w1), sh)
          in
            acc := (lo61, hi61) :: (!acc)
          end

      fun processTok tok =
        case String.fields (fn c => c = #"/") tok of
          [single] =>
            (case !curOrder of
               NONE => formatErr (ctx, "TMOC cell without preceding t<order>/: " ^ tok)
             | SOME ord => addCellOrRange (ord, single))
        | [ordRaw, rest] =>
            let
              val ordClean =
                if String.size ordRaw > 0 andalso (String.sub (ordRaw, 0) = #"t" orelse String.sub (ordRaw, 0) = #"T") then
                  String.extract (ordRaw, 1, NONE)
                else if String.size ordRaw > 0 andalso (String.sub (ordRaw, 0) = #"s" orelse String.sub (ordRaw, 0) = #"S") then
                  formatErr (ctx, "unexpected SMOC prefix 's' in tmocFromAscii: " ^ tok)
                else
                  (case !curOrder of
                     SOME _ => ordRaw
                   | NONE => formatErr (ctx, "TMOC ASCII order must start with 't': " ^ tok))
              val ordInf = parseNonNegIntInf (ctx, ordClean)
              val () =
                if ordInf > IntInf.fromInt maxTmocOrder then
                  outOfRange (ctx, "TMOC order exceeds 61")
                else ()
              val ord = IntInf.toInt ordInf
            in
              curOrder := SOME ord;
              addCellOrRange (ord, rest)
            end
        | _ => formatErr (ctx, "malformed '/' in TMOC ASCII token: " ^ tok)

      val () = List.app processTok toks
    in
      normalizeIntervals (Vector.fromList (!acc))
    end

  fun decomposeTmocCells (m : tmoc) : (int * Word64.word) list =
    let
      fun emitInterval ((lo0, hi0), acc) =
        let
          fun loop (lo : Word64.word, acc0) =
            if Word64.>= (lo, hi0) then acc0
            else
              let
                val tz = if lo = 0w0 then maxTmocOrder else Int.min (maxTmocOrder, ctz64 lo)
                val startOrd = Int.max (0, maxTmocOrder - tz)
                fun findOrd k =
                  let
                    val sh = Word.fromInt (maxTmocOrder - k)
                    val sz = Word64.<< (0w1, sh)
                  in
                    if Word64.<= (Word64.+ (lo, sz), hi0) then (k, sh, sz)
                    else findOrd (k + 1)
                  end
                val (ord, sh, sz) = findOrd startOrd
                val pix = Word64.>> (lo, sh)
              in
                loop (Word64.+ (lo, sz), (ord, pix) :: acc0)
              end
        in
          loop (lo0, acc)
        end
    in
      List.rev (Vector.foldl emitInterval [] m)
    end

  fun tmocToAscii (m : tmoc) : string =
    let
      val cells = ListSort.sort cmpOrderPix (decomposeTmocCells m)
      val groups = groupRuns cells
      fun fmtRun (lo, hi) =
        if lo = hi then Word64.fmt StringCvt.DEC lo
        else Word64.fmt StringCvt.DEC lo ^ "-" ^ Word64.fmt StringCvt.DEC hi
      fun fmtGroup (ord, runs) =
        "t" ^ Int.toString ord ^ "/" ^ String.concatWith " " (List.map fmtRun runs)
    in
      String.concatWith " " (List.map fmtGroup groups)
    end
end
