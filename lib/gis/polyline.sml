(* Google Encoded Polyline (precision 5) and Valhalla/OSRM Polyline6 codec (docs/plans/lib/gis.md, M3).

   Implements: POLYLINE *)
structure Polyline :> POLYLINE =
struct
  structure G = GeoGeom

  fun pow10Real (p : int) : real =
    let
      fun loop (0, acc) = acc
        | loop (k, acc) = loop (k - 1, acc * 10.0)
    in
      loop (p, 1.0)
    end

  fun checkPrecision (p : int) =
    if p < 0 orelse p > 8 then
      GisError.failDetail (GisError.FormatError,
        "polyline precision must be in 0..8", Int.toString p)
    else ()

  fun encodeSigned (delta : IntInf.int, buf : CharBuf.t) =
    let
      val zero : IntInf.int = 0
      val v0 =
        if delta < zero then IntInf.~ (delta * 2) - 1
        else delta * 2
      val c32 : IntInf.int = 32
      fun loop v =
        if v >= c32 then
          let
            val chunk = IntInf.toInt (v mod c32)
          in
            CharBuf.pushChar (buf, Char.chr (chunk + 32 + 63));
            loop (v div c32)
          end
        else
          CharBuf.pushChar (buf, Char.chr (IntInf.toInt v + 63))
    in
      loop v0
    end

  fun roundScaled (x : real, scale : real) : IntInf.int =
    let
      val scaled = x * scale
    in
      if not (Real.isFinite scaled) orelse Real.abs scaled > 4.5e18 then
        GisError.fail (GisError.InvalidGeometry, "coordinate exceeds polyline 64-bit scaled range")
      else
        (Real.toLargeInt IEEEReal.TO_NEAREST scaled
         handle Overflow =>
           GisError.fail (GisError.InvalidGeometry, "coordinate exceeds polyline scaled range")
              | Domain =>
           GisError.fail (GisError.InvalidGeometry, "non-finite coordinate in Polyline.encode"))
    end

  fun encodeWithPrecision (p : int) (coords : G.coord vector) : string =
    let
      val _ = checkPrecision p
      val scale = pow10Real p
      val n = Vector.length coords
      val initCap = if n > 10922 then 65536 else Int.max (16, n * 6)
      val buf = CharBuf.new initCap
      fun loop (i, prevLat, prevLon) =
        if i >= n then CharBuf.toString buf
        else
          let
            val c = Vector.sub (coords, i)
            val _ =
              if Real.isFinite (#x c) andalso Real.isFinite (#y c) then ()
              else GisError.fail (GisError.InvalidGeometry, "non-finite coordinate in Polyline.encode")
            val latI = roundScaled (#y c, scale)
            val lonI = roundScaled (#x c, scale)
            val dLat = latI - prevLat
            val dLon = lonI - prevLon
          in
            encodeSigned (dLat, buf);
            encodeSigned (dLon, buf);
            loop (i + 1, latI, lonI)
          end
    in
      loop (0, 0, 0)
    end

  fun decodeDelta (s : string, len : int, idx : int) : IntInf.int * int =
    let
      fun loop (i, shift, acc : IntInf.int) =
        if i >= len then
          GisError.fail (GisError.FormatError, "truncated polyline encoding")
        else if shift > 60 then
          GisError.fail (GisError.FormatError, "polyline varint exceeds 64-bit range")
        else
          let
            val code = Char.ord (String.sub (s, i)) - 63
          in
            if code < 0 orelse code > 63 then
              GisError.failDetail (GisError.FormatError,
                "invalid character in polyline string", "offset " ^ Int.toString i)
            else if shift = 60 andalso code >= 16 then
              GisError.fail (GisError.FormatError, "polyline varint exceeds 64-bit range")
            else
              let
                val chunk = IntInf.fromInt (code mod 32)
                val nextAcc = acc + IntInf.<< (chunk, Word.fromInt shift)
              in
                if code >= 32 then
                  loop (i + 1, shift + 5, nextAcc)
                else
                  let
                    val two : IntInf.int = 2
                    val delta =
                      if nextAcc mod two = 1 then IntInf.~ ((nextAcc + 1) div two)
                      else nextAcc div two
                  in
                    (delta, i + 1)
                  end
              end
          end
    in
      loop (idx, 0, 0)
    end

  fun decodeWith (limits : GisLimits.limits) (p : int) (s : string) : G.coord vector =
    let
      val _ = GisLimits.validate limits
      val _ = checkPrecision p
      val len = String.size s
      val _ = GisLimits.checkInputBytes (limits, IntInf.fromInt len)
      val scale = pow10Real p
      fun loop (i, latAcc : IntInf.int, lonAcc : IntInf.int, count, revPts) =
        if i >= len then Vector.fromList (List.rev revPts)
        else
          let
            val _ = GisLimits.checkCoords (limits, count + 1)
            val (dLat, i1) = decodeDelta (s, len, i)
            val (dLon, i2) = decodeDelta (s, len, i1)
            val lat = latAcc + dLat
            val lon = lonAcc + dLon
            val x = Real.fromLargeInt lon / scale
            val y = Real.fromLargeInt lat / scale
            val _ =
              if Real.isFinite x andalso Real.isFinite y then ()
              else GisError.fail (GisError.FormatError, "polyline accumulated coordinate overflow")
            val c = G.xy (x, y)
          in
            loop (i2, lat, lon, count + 1, c :: revPts)
          end
    in
      loop (0, 0, 0, 0, [])
    end

  fun decodeWithPrecision p s = decodeWith GisLimits.defaults p s

  fun encode coords = encodeWithPrecision 5 coords
  fun decode s = decodeWithPrecision 5 s

  fun encode6 coords = encodeWithPrecision 6 coords
  fun decode6 s = decodeWithPrecision 6 s

  fun encodeGeom p (g : G.t) : string =
    case #geom g of
      G.LineString cs => encodeWithPrecision p cs
    | _ => GisError.fail (GisError.InvalidGeometry, "Polyline.encodeGeom requires a LineString geometry")

  fun decodeToGeom p s : G.t =
    G.lineString (decodeWithPrecision p s)
end
