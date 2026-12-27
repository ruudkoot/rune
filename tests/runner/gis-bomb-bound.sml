(* M20 capped-heap bomb-resistance proof for lib/gis inside a hard 16 MiB VM
   heap cap (--heap-size 16777216 --heap-limit 16777216):
     1. wkt-bombs: WKT maxNestingDepth=64, maxInputBytes, maxCoords, NaN/Inf literals
     2. wkb-bombs: WKB maxNestingDepth=64 and 1e9 point/ring/part counts on tiny buffers
     3. dggs-grid-bombs: H3.polygonToCells / H3.gridDisk & S2Cell.coverPolygon maxGridCells
     4. overlay-buffer-nan-bombs: GeoOverlay maxOverlayNodes, GeoBuffer maxBufferSegments, NaN/Inf
     5. crs-wkt2-bombs: deep/cyclic WKT2/WKT1 CRS nesting and malformed CRS bombs *)
structure GisBombBound =
struct
  structure E = GisError
  structure G = GeoGeom
  structure L = GisLimits

  fun raisesGis (name : string, codes : E.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.GisError {code, ...} => List.exists (fn c => c = code) codes | _ => false
    }

  fun bytesOf (xs : int list) : Word8Vector.vector =
    Word8Vector.fromList (List.map Word8.fromInt xs)

  fun le32Bytes (w : Word32.word) : Word8Vector.vector =
    let
      fun b sh = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
    in
      Word8Vector.fromList [b 0w0, b 0w8, b 0w16, b 0w24]
    end

  fun testWktBombs () : bool =
    let
      val deepWkt =
        BombHarness.repeatStr ("GEOMETRYCOLLECTION (", 70)
        ^ "POINT (1 2)"
        ^ BombHarness.repeatStr (")", 70)
      val strictOpts : Wkt.parse_options = {
        limits = L.strict, arcSegments = 8, arcTolerance = NONE
      }
      val overBytes =
        "LINESTRING ("
        ^ BombHarness.repeatStr ("0 0,", 30000)
        ^ "1 1)"
      val tinyCoordLim : L.limits = {
        maxCoords = 16, maxRings = 16, maxParts = 16, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 4096, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
      val overCoords =
        "LINESTRING ("
        ^ BombHarness.repeatStr ("0 0,", 32)
        ^ "1 1)"
    in
      raisesGis ("wkt-depth-70", [E.LimitExceeded], fn () => Wkt.fromString deepWkt)
      andalso raisesGis ("wkt-bytes", [E.LimitExceeded], fn () => Wkt.fromStringWith strictOpts overBytes)
      andalso raisesGis ("wkt-coords", [E.LimitExceeded], fn () =>
        Wkt.fromStringWith {limits = tinyCoordLim, arcSegments = 8, arcTolerance = NONE} overCoords)
      andalso raisesGis ("wkt-nan", [E.InvalidWkt], fn () => Wkt.fromString "POINT (NaN 0)")
      andalso raisesGis ("wkt-inf", [E.InvalidWkt], fn () => Wkt.fromString "POINT (0 Inf)")
      andalso raisesGis ("wkt-ninf", [E.InvalidWkt], fn () => Wkt.fromString "POINT (-Infinity 0)")
    end

  fun testWkbBombs () : bool =
    let
      (* Tiny 9-byte buffers claiming 1e9 points / 1e9 rings / 0x80000000 parts *)
      val bogusLine = Word8Vector.concat [
        bytesOf [1], le32Bytes 0w2, le32Bytes 0w1000000000
      ]
      val bogusPoly = Word8Vector.concat [
        bytesOf [1], le32Bytes 0w3, le32Bytes 0w1000000000
      ]
      val bogusGc = Word8Vector.concat [
        bytesOf [1], le32Bytes 0w7, le32Bytes (0wx80000000 : Word32.word)
      ]
      (* Truncated 100k point count on 9-byte buffer *)
      val bogusTrunc = Word8Vector.concat [
        bytesOf [1], le32Bytes 0w2, le32Bytes 0w100000
      ]
      (* 70-deep nested GeometryCollection WKB (> maxNestingDepth = 64) *)
      val basePt = Wkb.encodeIso Wkb.LittleEndian (G.point (G.xy (1.0, 2.0)))
      val gcPrefix = Word8Vector.concat [bytesOf [1], le32Bytes 0w7, le32Bytes 0w1]
      fun wrapDeep (0, acc) = acc
        | wrapDeep (k, acc) = wrapDeep (k - 1, Word8Vector.concat [gcPrefix, acc])
      val deepWkb = wrapDeep (70, basePt)
    in
      raisesGis ("wkb-1e9-pts", [E.LimitExceeded, E.InvalidWkb], fn () => Wkb.decode bogusLine)
      andalso raisesGis ("wkb-1e9-rings", [E.LimitExceeded, E.InvalidWkb], fn () => Wkb.decode bogusPoly)
      andalso raisesGis ("wkb-0x80000000-parts", [E.LimitExceeded, E.InvalidWkb], fn () => Wkb.decode bogusGc)
      andalso raisesGis ("wkb-trunc-100k", [E.InvalidWkb], fn () => Wkb.decode bogusTrunc)
      andalso raisesGis ("wkb-depth-70", [E.LimitExceeded], fn () => Wkb.decode deepWkb)
    end

  fun testDggsGridBombs () : bool =
    let
      val bigPoly = Wkt.fromString "POLYGON ((-10 -10, 10 -10, 10 10, -10 10, -10 -10))"
      val medPoly = Wkt.fromString "POLYGON ((0 0, 0.25 0, 0.25 0.25, 0 0.25, 0 0))"
      val sf = H3.fromString "8928308280fffff"
      val s2Poly = S2Cell.cellPolygon (S2Cell.fromToken "1")
      val hugeCoverOpts : S2Cell.coverer_options = {
        minLevel = 0, maxLevel = 30, levelMod = 1, maxCells = 1000000
      }
      val fineExpandOpts : S2Cell.coverer_options = {
        minLevel = 8, maxLevel = 16, levelMod = 1, maxCells = 50000
      }
    in
      raisesGis ("h3-polygonToCells-defaults-res9", [E.LimitExceeded], fn () =>
        H3.polygonToCells (bigPoly, 9))
      andalso raisesGis ("h3-polygonToCells-defaults-res12", [E.LimitExceeded], fn () =>
        H3.polygonToCells (bigPoly, 12))
      andalso raisesGis ("h3-polygonToCells-strict-explosion", [E.LimitExceeded], fn () =>
        H3.polygonToCellsWith L.strict (medPoly, 9))
      andalso raisesGis ("h3-gridDisk-explosion", [E.LimitExceeded], fn () =>
        H3.gridDisk (sf, 1000))
      andalso raisesGis ("s2-coverPolygon-maxCells-bomb", [E.LimitExceeded], fn () =>
        S2Cell.coverPolygon hugeCoverOpts s2Poly)
      andalso raisesGis ("s2-coverPolygon-expansion-bomb", [E.LimitExceeded], fn () =>
        S2Cell.coverPolygonWith L.strict fineExpandOpts s2Poly)
    end

  fun testOverlayBufferNanBombs () : bool =
    let
      (* 12 x 12 crossing grid = 144 crossings > tight maxOverlayNodes = 64 *)
      val tightLim : L.limits = {
        maxCoords = 2048, maxRings = 64, maxParts = 64, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 65536, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
      fun mkGrid (isHoriz : bool) =
        let
          val lines = Vector.tabulate (12, fn i =>
            let val v = Real.fromInt (i * 2 + 1)
            in
              if isHoriz then Vector.fromList [G.xy (0.0, v), G.xy (25.0, v)]
              else Vector.fromList [G.xy (v, 0.0), G.xy (v, 25.0)]
            end)
        in
          G.multiLineString lines
        end
      val gH = mkGrid true
      val gV = mkGrid false

      val pt = G.point (G.xy (1.0, 2.0))
      val nanVal = Real.posInf - Real.posInf
      val nanPt = G.point (G.xy (nanVal, 0.0))
      val infPt = G.point (G.xy (0.0, Real.posInf))
      val nanValidity = GeoValid.isValidDetail nanPt
      val infValidity = GeoValid.isValidDetail infPt
    in
      raisesGis ("overlay-nodeWith-explosion", [E.LimitExceeded], fn () =>
        GeoOverlay.nodeWith tightLim (GeoOverlay.unionWith tightLim (gH, gV)))
      andalso raisesGis ("overlay-intersection-explosion", [E.LimitExceeded], fn () =>
        GeoOverlay.intersectionWith tightLim (gH, gV))
      andalso raisesGis ("buffer-maxBufferSegments", [E.LimitExceeded], fn () =>
        GeoBuffer.bufferWithLimits tightLim
          ({quadrantSegments = 32, cap = GeoBuffer.CapRound, join = GeoBuffer.JoinRound, singleSided = false},
           1.0, pt))
      andalso raisesGis ("buffer-defaults-huge-quadrantSegments", [E.LimitExceeded], fn () =>
        GeoBuffer.bufferWith
          ({quadrantSegments = 100000, cap = GeoBuffer.CapRound, join = GeoBuffer.JoinRound, singleSided = false},
           1.0, pt))
      andalso raisesGis ("buffer-posinf-dist", [E.InvalidGeometry], fn () =>
        GeoBuffer.buffer (Real.posInf, pt))
      andalso raisesGis ("buffer-nan-dist", [E.InvalidGeometry], fn () =>
        GeoBuffer.buffer (nanVal, pt))
      andalso G.isEmpty (GeoBuffer.buffer (1.0, nanPt))
      andalso not (#valid nanValidity)
      andalso #reason nanValidity = GeoValid.NonFiniteCoord
      andalso not (#valid infValidity)
      andalso #reason infValidity = GeoValid.NonFiniteCoord
    end

  fun testCrsWkt2Bombs () : bool =
    let
      val leafWkt2 = "GEOGCRS[\"x\",DATUM[\"d\",ELLIPSOID[\"e\",6378137,298.257]],CS[ellipsoidal,2]]"
      val deepWkt2 =
        BombHarness.repeatStr ("BOUNDCRS[SOURCECRS[", 70)
        ^ leafWkt2
        ^ BombHarness.repeatStr ("]]", 70)
      val deepWkt1 =
        BombHarness.repeatStr ("PROJCS[\"p\",", 70)
        ^ "GEOGCS[\"g\",DATUM[\"d\",SPHEROID[\"s\",6378137,298.257]],PRIMEM[\"Greenwich\",0],UNIT[\"degree\",0.0174532925199433]]"
        ^ BombHarness.repeatStr ("]", 70)
      val unclosedWkt2 = "GEOGCRS[\"unclosed" ^ BombHarness.repeatStr ("[", 80)
    in
      raisesGis ("crs-wkt2-depth-70", [E.LimitExceeded], fn () => Crs.fromWkt2 deepWkt2)
      andalso raisesGis ("crs-wkt1-depth-70", [E.LimitExceeded], fn () => Crs.fromWkt1 deepWkt1)
      andalso raisesGis ("crs-wkt2-unclosed", [E.InvalidCrs, E.LimitExceeded], fn () => Crs.fromWkt2 unclosedWkt2)
    end

  fun testLimitsB16 () : bool =
    let
      val zeroCoords : L.limits = {
        maxCoords = 0, maxRings = 16, maxParts = 16, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 1024, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }
      val negRings : L.limits = {
        maxCoords = 16, maxRings = ~1, maxParts = 16, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 1024, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }
      val zeroInputBytes : L.limits = {
        maxCoords = 16, maxRings = 16, maxParts = 16, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 0, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }
      val negOverlay : L.limits = {
        maxCoords = 16, maxRings = 16, maxParts = 16, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 1024, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = ~3
      }
      val twoPow31 = IntInf.<< (IntInf.fromInt 1, 0w31)
      val huge32GiB = IntInf.<< (IntInf.fromInt 1, 0w35)
      val pastUnlimited = IntInf.+ (#maxInputBytes L.unlimited, IntInf.fromInt 1)
      val () = L.checkInputBytes (L.unlimited, huge32GiB)
    in
      IntInf.> (#maxInputBytes L.unlimited, twoPow31)
      andalso raisesGis ("limits-validate-zero-maxCoords", [E.InvalidConfig], fn () => L.validate zeroCoords)
      andalso raisesGis ("limits-validate-neg-maxRings", [E.InvalidConfig], fn () => L.validate negRings)
      andalso raisesGis ("limits-validate-zero-maxInputBytes", [E.InvalidConfig], fn () => L.validate zeroInputBytes)
      andalso raisesGis ("limits-validate-neg-maxOverlayNodes", [E.InvalidConfig], fn () => L.validate negOverlay)
      andalso raisesGis ("limits-checkCoords-neg", [E.InvalidInput], fn () => L.checkCoords (L.defaults, ~1))
      andalso raisesGis ("limits-checkRings-neg", [E.InvalidInput], fn () => L.checkRings (L.defaults, ~5))
      andalso raisesGis ("limits-checkParts-neg", [E.InvalidInput], fn () => L.checkParts (L.defaults, ~1))
      andalso raisesGis ("limits-checkDepth-neg", [E.InvalidInput], fn () => L.checkDepth (L.defaults, ~1))
      andalso raisesGis ("limits-checkInputBytes-neg", [E.InvalidInput],
        fn () => L.checkInputBytes (L.defaults, IntInf.fromInt ~5))
      andalso raisesGis ("limits-checkCoords-zero-cap", [E.InvalidConfig], fn () => L.checkCoords (zeroCoords, 1))
      andalso raisesGis ("limits-checkInputBytes-zero-cap", [E.InvalidConfig],
        fn () => L.checkInputBytes (zeroInputBytes, IntInf.fromInt 1))
      andalso raisesGis ("limits-checkCoords-over-strict", [E.LimitExceeded],
        fn () => L.checkCoords (L.strict, #maxCoords L.strict + 1))
      andalso raisesGis ("limits-checkInputBytes-over-unlimited", [E.LimitExceeded],
        fn () => L.checkInputBytes (L.unlimited, pastUnlimited))
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "gis-bomb-bound",
      checks = [
        ("wkt-bombs", testWktBombs),
        ("wkb-bombs", testWkbBombs),
        ("dggs-grid-bombs", testDggsGridBombs),
        ("overlay-buffer-nan-bombs", testOverlayBufferNanBombs),
        ("crs-wkt2-bombs", testCrsWkt2Bombs),
        ("limits-b16-negative-and-huge", testLimitsB16)
      ]
    }
end

val () = GisBombBound.main ()
