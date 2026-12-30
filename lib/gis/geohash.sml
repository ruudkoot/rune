(* Base32 and 64-bit integer Geohash spatial encoding, neighbors, hierarchy,
   and polygon covering for `lib/gis` (docs/plans/lib/gis.md, M8).

   Implements: GEOHASH *)
structure Geohash :> GEOHASH =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure P = GeoPrepared

  datatype direction =
      N
    | NE
    | E
    | SE
    | S
    | SW
    | W
    | NW

  type decoded = {
    lonDeg : real,
    latDeg : real,
    lonErrDeg : real,
    latErrDeg : real,
    bbox : G.bbox
  }

  type neighbors_record = {
    n : string,
    ne : string,
    e : string,
    se : string,
    s : string,
    sw : string,
    w : string,
    nw : string
  }

  val base32Alphabet = "0123456789bcdefghjkmnpqrstuvwxyz"
  val maxPrecision = 18
  val maxWordPrecision = 12

  fun failCell msg = E.fail (E.InvalidGridCell, msg)
  fun failGeom msg = E.fail (E.InvalidGeometry, msg)

  val decodeTable : int vector =
    let
      val arr = Array.array (256, ~1)
      fun fill i =
        if i >= 32 then ()
        else
          let
            val ch = String.sub (base32Alphabet, i)
            val ordL = Char.ord ch
            val ordU = Char.ord (Char.toUpper ch)
          in
            Array.update (arr, ordL, i);
            Array.update (arr, ordU, i);
            fill (i + 1)
          end
    in
      fill 0;
      Array.vector arr
    end

  fun charVal ch =
    let val c = Char.ord ch
    in if c < 0 orelse c >= 256 then ~1 else Vector.sub (decodeTable, c) end

  fun checkPrecision p =
    if p < 1 orelse p > maxPrecision then
      failCell ("geohash precision must be in 1..18, got " ^ Int.toString p)
    else ()

  fun checkBitDepth bits =
    if bits < 1 orelse bits > 64 then
      failCell ("geohash bitDepth must be in 1..64, got " ^ Int.toString bits)
    else ()

  fun wrapLon lon =
    let
      val r = Real.rem (lon + 180.0, 360.0)
      val r' = if r < 0.0 then r + 360.0 else r
      val w = r' - 180.0
    in
      if Real.== (w, ~180.0) andalso lon > 0.0 then 180.0 else w
    end

  fun checkLonLat (lon, lat) =
    if not (Real.isFinite lon) orelse not (Real.isFinite lat) then
      failCell "non-finite coordinate in Geohash"
    else if lat < ~90.0 orelse lat > 90.0 then
      failCell ("latitude out of [-90, 90]: " ^ Real.toString lat)
    else
      (wrapLon lon, lat)

  fun validateHash (h : string) : int =
    let
      val n = String.size h
      val _ =
        if n < 1 orelse n > maxPrecision then
          failCell ("geohash length must be in 1..18, got " ^ Int.toString n)
        else ()
      fun loop i =
        if i >= n then n
        else if charVal (String.sub (h, i)) < 0 then
          failCell ("invalid geohash character at offset " ^ Int.toString i)
        else loop (i + 1)
    in
      loop 0
    end

  fun isValid (h : string) : bool =
    let
      val n = String.size h
      fun loop i =
        if i >= n then true
        else if charVal (String.sub (h, i)) < 0 then false
        else loop (i + 1)
    in
      n >= 1 andalso n <= maxPrecision andalso loop 0
    end

  fun encode precision (lonDeg, latDeg) =
    let
      val _ = checkPrecision precision
      val (lon, lat) = checkLonLat (lonDeg, latDeg)
      val buf = CharBuf.new precision
      fun step (bitIdx, evenBit, chVal, lonLo, lonHi, latLo, latHi) =
        if CharBuf.length buf >= precision then CharBuf.toString buf
        else
          let
            val (bit, lonLo', lonHi', latLo', latHi') =
              if evenBit then
                let val mid = 0.5 * (lonLo + lonHi)
                in
                  if lon >= mid then (1, mid, lonHi, latLo, latHi)
                  else (0, lonLo, mid, latLo, latHi)
                end
              else
                let val mid = 0.5 * (latLo + latHi)
                in
                  if lat >= mid then (1, lonLo, lonHi, mid, latHi)
                  else (0, lonLo, lonHi, latLo, mid)
                end
            val chVal' = chVal * 2 + bit
            val bitIdx' = bitIdx + 1
          in
            if bitIdx' = 5 then
              (CharBuf.pushChar (buf, String.sub (base32Alphabet, chVal'));
               step (0, not evenBit, 0, lonLo', lonHi', latLo', latHi'))
            else
              step (bitIdx', not evenBit, chVal', lonLo', lonHi', latLo', latHi')
          end
    in
      step (0, true, 0, ~180.0, 180.0, ~90.0, 90.0)
    end

  fun bounds (h : string) : G.bbox =
    let
      val n = validateHash h
      fun stepChar (i, evenBit, lonLo, lonHi, latLo, latHi) =
        if i >= n then
          {minX = lonLo, minY = latLo, maxX = lonHi, maxY = latHi}
        else
          let
            val v = charVal (String.sub (h, i))
            fun stepBits (b, eb, xLo, xHi, yLo, yHi) =
              if b < 0 then stepChar (i + 1, eb, xLo, xHi, yLo, yHi)
              else
                let
                  val isOne = (v div (case b of 4 => 16 | 3 => 8 | 2 => 4 | 1 => 2 | _ => 1)) mod 2 = 1
                in
                  if eb then
                    let val mid = 0.5 * (xLo + xHi)
                    in
                      if isOne then stepBits (b - 1, not eb, mid, xHi, yLo, yHi)
                      else stepBits (b - 1, not eb, xLo, mid, yLo, yHi)
                    end
                  else
                    let val mid = 0.5 * (yLo + yHi)
                    in
                      if isOne then stepBits (b - 1, not eb, xLo, xHi, mid, yHi)
                      else stepBits (b - 1, not eb, xLo, xHi, yLo, mid)
                    end
                end
          in
            stepBits (4, evenBit, lonLo, lonHi, latLo, latHi)
          end
    in
      stepChar (0, true, ~180.0, 180.0, ~90.0, 90.0)
    end

  fun decodeFromBbox (b : G.bbox) : decoded =
    let
      val lonErr = 0.5 * (#maxX b - #minX b)
      val latErr = 0.5 * (#maxY b - #minY b)
    in
      {
        lonDeg = 0.5 * (#minX b + #maxX b),
        latDeg = 0.5 * (#minY b + #maxY b),
        lonErrDeg = lonErr,
        latErrDeg = latErr,
        bbox = b
      }
    end

  fun decode h = decodeFromBbox (bounds h)

  fun decodePoint h =
    let val d = decode h
    in (#lonDeg d, #latDeg d) end

  fun parent h =
    let val n = validateHash h
    in
      if n <= 1 then failCell "length-1 geohash has no parent"
      else String.map Char.toLower (String.substring (h, 0, n - 1))
    end

  fun children h =
    let val n = validateHash h
    in
      if n >= maxPrecision then
        failCell "geohash already at maximum precision 18"
      else
        let
          val prefix = String.map Char.toLower h
        in
          Vector.tabulate (32, fn i => prefix ^ String.str (String.sub (base32Alphabet, i)))
        end
    end

  (* Grid index arithmetic for exact neighbor calculations without FP drift. *)
  fun gridDims precision =
    let
      val totalBits = 5 * precision
      val lonBits = (totalBits + 1) div 2
      val latBits = totalBits div 2
    in
      (lonBits, latBits)
    end

  fun hashToGrid (h : string) : int * IntInf.int * IntInf.int =
    let
      val n = validateHash h
      fun loop (i, evenBit, ix : IntInf.int, iy : IntInf.int) =
        if i >= n then (n, ix, iy)
        else
          let
            val v = charVal (String.sub (h, i))
            fun bits (b, eb, x, y) =
              if b < 0 then loop (i + 1, eb, x, y)
              else
                let
                  val mask = case b of 4 => 16 | 3 => 8 | 2 => 4 | 1 => 2 | _ => 1
                  val bit = IntInf.fromInt ((v div mask) mod 2)
                in
                  if eb then bits (b - 1, not eb, IntInf.+ (IntInf.* (x, 2), bit), y)
                  else bits (b - 1, not eb, x, IntInf.+ (IntInf.* (y, 2), bit))
                end
          in
            bits (4, evenBit, ix, iy)
          end
    in
      loop (0, true, 0, 0)
    end

  fun gridToHash (precision : int, ix : IntInf.int, iy : IntInf.int) : string =
    let
      val (lonBits, latBits) = gridDims precision
      val totalBits = 5 * precision
      val buf = CharBuf.new precision
      fun step (k, lonRem, latRem, chVal, cnt) =
        if k >= totalBits then CharBuf.toString buf
        else
          let
            val isLon = (k mod 2 = 0)
            val (bit, lonRem', latRem') =
              if isLon then
                let
                  val shift = Word.fromInt (lonRem - 1)
                  val b = IntInf.toInt (IntInf.andb (IntInf.~>> (ix, shift), 1))
                in
                  (b, lonRem - 1, latRem)
                end
              else
                let
                  val shift = Word.fromInt (latRem - 1)
                  val b = IntInf.toInt (IntInf.andb (IntInf.~>> (iy, shift), 1))
                in
                  (b, lonRem, latRem - 1)
                end
            val chVal' = chVal * 2 + bit
            val cnt' = cnt + 1
          in
            if cnt' = 5 then
              (CharBuf.pushChar (buf, String.sub (base32Alphabet, chVal'));
               step (k + 1, lonRem', latRem', 0, 0))
            else
              step (k + 1, lonRem', latRem', chVal', cnt')
          end
    in
      step (0, lonBits, latBits, 0, 0)
    end

  fun dirDelta dir =
    case dir of
      N  => (0, 1)
    | NE => (1, 1)
    | E  => (1, 0)
    | SE => (1, ~1)
    | S  => (0, ~1)
    | SW => (~1, ~1)
    | W  => (~1, 0)
    | NW => (~1, 1)

  fun neighbor (h, dir) =
    let
      val (n, ix, iy) = hashToGrid h
      val (lonBits, latBits) = gridDims n
      val nx = IntInf.<< (1, Word.fromInt lonBits)
      val ny = IntInf.<< (1, Word.fromInt latBits)
      val (dx, dy) = dirDelta dir
      val ix0 = IntInf.mod (IntInf.+ (ix, IntInf.fromInt dx), nx)
      val iy0 = IntInf.+ (iy, IntInf.fromInt dy)
      val (ixFinal, iyFinal) =
        if iy0 < 0 then
          (* Reflect across South Pole and flip longitude 180 deg *)
          (IntInf.mod (IntInf.+ (ix0, IntInf.div (nx, 2)), nx),
           IntInf.- (~1, iy0))
        else if iy0 >= ny then
          (* Reflect across North Pole and flip longitude 180 deg *)
          (IntInf.mod (IntInf.+ (ix0, IntInf.div (nx, 2)), nx),
           IntInf.- (IntInf.* (ny, 2) - 1, iy0))
        else
          (ix0, iy0)
    in
      gridToHash (n, ixFinal, iyFinal)
    end

  fun neighbors h =
    {
      n = neighbor (h, N),
      ne = neighbor (h, NE),
      e = neighbor (h, E),
      se = neighbor (h, SE),
      s = neighbor (h, S),
      sw = neighbor (h, SW),
      w = neighbor (h, W),
      nw = neighbor (h, NW)
    }

  (* ---- 64-bit integer Geohash ---- *)

  fun encodeInt bitDepth (lonDeg, latDeg) =
    let
      val _ = checkBitDepth bitDepth
      val (lon, lat) = checkLonLat (lonDeg, latDeg)
      fun step (k, evenBit, acc : Word64.word, lonLo, lonHi, latLo, latHi) =
        if k >= bitDepth then acc
        else if evenBit then
          let val mid = 0.5 * (lonLo + lonHi)
          in
            if lon >= mid then
              step (k + 1, false, Word64.orb (Word64.<< (acc, 0w1), 0w1), mid, lonHi, latLo, latHi)
            else
              step (k + 1, false, Word64.<< (acc, 0w1), lonLo, mid, latLo, latHi)
          end
        else
          let val mid = 0.5 * (latLo + latHi)
          in
            if lat >= mid then
              step (k + 1, true, Word64.orb (Word64.<< (acc, 0w1), 0w1), lonLo, lonHi, mid, latHi)
            else
              step (k + 1, true, Word64.<< (acc, 0w1), lonLo, lonHi, latLo, mid)
          end
    in
      step (0, true, 0w0, ~180.0, 180.0, ~90.0, 90.0)
    end

  fun boundsInt bitDepth (code : Word64.word) : G.bbox =
    let
      val _ = checkBitDepth bitDepth
      fun step (k, evenBit, lonLo, lonHi, latLo, latHi) =
        if k >= bitDepth then
          {minX = lonLo, minY = latLo, maxX = lonHi, maxY = latHi}
        else
          let
            val shift = Word.fromInt (bitDepth - 1 - k)
            val isOne = Word64.andb (Word64.>> (code, shift), 0w1) = 0w1
          in
            if evenBit then
              let val mid = 0.5 * (lonLo + lonHi)
              in
                if isOne then step (k + 1, false, mid, lonHi, latLo, latHi)
                else step (k + 1, false, lonLo, mid, latLo, latHi)
              end
            else
              let val mid = 0.5 * (latLo + latHi)
              in
                if isOne then step (k + 1, true, lonLo, lonHi, mid, latHi)
                else step (k + 1, true, lonLo, lonHi, latLo, mid)
              end
          end
    in
      step (0, true, ~180.0, 180.0, ~90.0, 90.0)
    end

  fun decodeInt bitDepth code = decodeFromBbox (boundsInt bitDepth code)

  fun decodeIntPoint bitDepth code =
    let val d = decodeInt bitDepth code
    in (#lonDeg d, #latDeg d) end

  fun toWord64 (h : string) : Word64.word =
    let
      val n = validateHash h
      val _ =
        if n > maxWordPrecision then
          failCell ("geohash length for toWord64 must be <= 12, got " ^ Int.toString n)
        else ()
      fun loop (i, acc : Word64.word) =
        if i >= n then acc
        else
          let val v = Word64.fromInt (charVal (String.sub (h, i)))
          in loop (i + 1, Word64.orb (Word64.<< (acc, 0w5), v)) end
    in
      loop (0, 0w0)
    end

  fun fromWord64 precision (code : Word64.word) : string =
    let
      val _ =
        if precision < 1 orelse precision > maxWordPrecision then
          failCell ("geohash precision for fromWord64 must be in 1..12, got " ^ Int.toString precision)
        else ()
      val buf = CharBuf.new precision
      fun loop i =
        if i >= precision then CharBuf.toString buf
        else
          let
            val shift = Word.fromInt ((precision - 1 - i) * 5)
            val idx = Word64.toInt (Word64.andb (Word64.>> (code, shift), 0wx1F))
          in
            CharBuf.pushChar (buf, String.sub (base32Alphabet, idx));
            loop (i + 1)
          end
    in
      loop 0
    end

  (* ---- Covering bbox / polygon ---- *)

  fun bboxCellPoly (srid : int option) (b : G.bbox) : G.t =
    let
      val ring = Vector.fromList [
        G.xy (#minX b, #minY b),
        G.xy (#maxX b, #minY b),
        G.xy (#maxX b, #maxY b),
        G.xy (#minX b, #maxY b),
        G.xy (#minX b, #minY b)
      ]
    in
      G.withSrid srid (G.polygon {exterior = ring, holes = Vector.fromList []})
    end

  fun coverBboxWith (lim : L.limits) (precision : int) (b : G.bbox) : string vector =
    let
      val _ = L.validate lim
      val _ = checkPrecision precision
      val _ =
        if Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
           andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
           andalso #minX b <= #maxX b andalso #minY b <= #maxY b
        then ()
        else failGeom "invalid bounding box in Geohash.coverBbox"
      val minLat = Real.max (~90.0, #minY b)
      val maxLat = Real.min (90.0, #maxY b)
      val minLon = Real.max (~180.0, #minX b)
      val maxLon = Real.min (180.0, #maxX b)
    in
      if minLat > maxLat orelse minLon > maxLon then Vector.fromList []
      else
        let
          val sw = encode precision (minLon, minLat)
          val ne = encode precision (maxLon, maxLat)
          val (_, ix0, iy0) = hashToGrid sw
          val (_, ix1, iy1) = hashToGrid ne
          val cols = IntInf.+ (IntInf.- (ix1, ix0), 1)
          val rows = IntInf.+ (IntInf.- (iy1, iy0), 1)
          val total = IntInf.* (cols, rows)
          val cap = IntInf.fromInt (#maxGridCells lim)
          val _ =
            if IntInf.> (total, cap) then
              E.failDetail (E.LimitExceeded, "maxGridCells limit exceeded in Geohash cover",
                IntInf.toString total ^ " > " ^ Int.toString (#maxGridCells lim))
            else ()
          fun buildRow (y, x, acc) =
            if IntInf.> (x, ix1) then acc
            else buildRow (y, IntInf.+ (x, 1), gridToHash (precision, x, y) :: acc)
          fun buildAll (y, acc) =
            if IntInf.> (y, iy1) then Vector.fromList (List.rev acc)
            else buildAll (IntInf.+ (y, 1), buildRow (y, ix0, acc))
        in
          buildAll (iy0, [])
        end
    end

  fun coverBbox precision b = coverBboxWith L.defaults precision b

  fun coverPolygonWith (lim : L.limits) (precision : int, g : G.t) : string vector =
    let
      val _ = L.validate lim
      val _ = checkPrecision precision
    in
      case G.envelope g of
        NONE => Vector.fromList []
      | SOME env =>
          let
            val candidates = coverBboxWith lim precision env
            val prep = P.prepare g
            val srid = #srid g
            val n = Vector.length candidates
            fun filter (i, acc) =
              if i >= n then Vector.fromList (List.rev acc)
              else
                let
                  val h = Vector.sub (candidates, i)
                  val cellG = bboxCellPoly srid (bounds h)
                in
                  if P.intersects (prep, cellG) then filter (i + 1, h :: acc)
                  else filter (i + 1, acc)
                end
          in
            filter (0, [])
          end
    end

  fun coverPolygon (precision, g) = coverPolygonWith L.defaults (precision, g)
end
