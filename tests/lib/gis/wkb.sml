(* libraries: test/unit binary gis *)
(* Unit tests for Wkb (ISO WKB, PostGIS EWKB, GeoPackage WKB & pre-alloc security) (docs/plans/lib/gis.md, M3). *)
structure GisWkbTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure BB = ByteBuf

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun isLimitOrInvalid (E.GisError {code = E.LimitExceeded, ...}) = true
    | isLimitOrInvalid (E.GisError {code = E.InvalidWkb, ...}) = true
    | isLimitOrInvalid _ = false

  fun testIsoAndEwkbRoundtrips () =
    let
      val geoms = [
        G.empty G.XY (G.Point NONE),
        G.empty G.XYZ (G.Point NONE),
        G.point (G.xy (~122.4194, 37.7749)),
        G.point (G.xyz (1.0, 2.0, 3.0)),
        G.point (G.xym (1.0, 2.0, 4.0)),
        G.point (G.xyzm (1.0, 2.0, 3.0, 4.0)),
        G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (3.0, 4.0)]),
        G.polygon {
          exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0)],
          holes = Vector.fromList [Vector.fromList [G.xy (2.0, 2.0), G.xy (2.0, 4.0), G.xy (4.0, 4.0), G.xy (4.0, 2.0), G.xy (2.0, 2.0)]]
        },
        G.multiPoint (Vector.fromList [G.xy (1.0, 2.0), G.xy (3.0, 4.0)]),
        G.multiLineString (Vector.fromList [Vector.fromList [G.xy (0.0, 0.0), G.xy (1.0, 1.0)]]),
        G.multiPolygon (Vector.fromList [{
          exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (2.0, 0.0), G.xy (2.0, 2.0), G.xy (0.0, 2.0), G.xy (0.0, 0.0)],
          holes = Vector.fromList []
        }]),
        G.geometryCollection (Vector.fromList [G.point (G.xy (1.0, 2.0)), G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (5.0, 5.0)])])
      ]
    in
      List.app (fn g =>
        let
          val le = Wkb.encodeIso Wkb.LittleEndian g
          val be = Wkb.encodeIso Wkb.BigEndian g
          val gLe = Wkb.decode le
          val gBe = Wkb.decode be
          val gs = G.withSrid (SOME 4326) g
          val ewLe = Wkb.encodeEwkb Wkb.LittleEndian gs
          val ewBe = Wkb.encodeEwkb Wkb.BigEndian gs
        in
          check ("ISO WKB LE roundtrip " ^ G.geomTypeName g, G.equalsExact 0.0 (g, gLe));
          check ("ISO WKB BE roundtrip " ^ G.geomTypeName g, G.equalsExact 0.0 (g, gBe));
          check ("EWKB LE roundtrip " ^ G.geomTypeName g, G.equalsExact 0.0 (gs, Wkb.decode ewLe));
          check ("EWKB BE roundtrip " ^ G.geomTypeName g, G.equalsExact 0.0 (gs, Wkb.decode ewBe))
        end) geoms
    end

  fun testGeoPackageAndCurves () =
    let
      val p4d = G.withSrid (SOME 4326) (G.lineString (Vector.fromList [
        G.xyzm (1.0, 2.0, 10.0, 100.0),
        G.xyzm (5.0, 6.0, 20.0, 200.0)
      ]))
      val gpkgLe = Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = true} p4d
      val gpkgBe = Wkb.encodeGeoPackage {order = Wkb.BigEndian, includeEnvelope = true} p4d
      val decLe = Wkb.decodeGeoPackage gpkgLe
      val decBe = Wkb.decodeGeoPackage gpkgBe
      val emptyGp = Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = true}
        (G.withSrid (SOME 4326) (G.empty G.XY (G.Point NONE)))
      val decEmpty = Wkb.decodeGeoPackage emptyGp

      (* Hand-craft ISO WKB CircularString (type 8) in LE: (0,0), (1,1), (2,0) *)
      val csBuf = BB.new 64
      val _ = (
        BB.pushByte (csBuf, 0wx01);
        BB.pushU32LE (csBuf, 0w8);
        BB.pushU32LE (csBuf, 0w3);
        BB.pushF64LE (csBuf, 0.0); BB.pushF64LE (csBuf, 0.0);
        BB.pushF64LE (csBuf, 1.0); BB.pushF64LE (csBuf, 1.0);
        BB.pushF64LE (csBuf, 2.0); BB.pushF64LE (csBuf, 0.0)
      )
      val csGeom = Wkb.decode (BB.toVector csBuf)

      (* Raw WKB Point with single NaN coordinate (NaN, 1.0) must stay Point (SOME _) for GeoValid *)
      val nanBuf = BB.new 32
      val _ = (
        BB.pushByte (nanBuf, 0wx01);
        BB.pushU32LE (nanBuf, 0w1);
        BB.pushF64LE (nanBuf, Real.posInf - Real.posInf);
        BB.pushF64LE (nanBuf, 1.0)
      )
      val nanGeom = Wkb.decode (BB.toVector nanBuf)
    in
      check ("GeoPackage LE srid/empty/geom",
        #srid decLe = 4326 andalso not (#empty decLe) andalso G.equalsExact 0.0 (p4d, #geom decLe));
      check ("GeoPackage BE srid/envelope/z/m ranges",
        #srid decBe = 4326
        andalso (case #envelope decBe of SOME b => Real.== (#minX b, 1.0) andalso Real.== (#maxY b, 6.0) | NONE => false)
        andalso (case #zRange decBe of SOME (a, b) => Real.== (a, 10.0) andalso Real.== (b, 20.0) | NONE => false)
        andalso (case #mRange decBe of SOME (a, b) => Real.== (a, 100.0) andalso Real.== (b, 200.0) | NONE => false));
      check ("Wkb.decode handles GeoPackage header transparently",
        G.equalsExact 0.0 (p4d, Wkb.decode gpkgLe));
      check ("GeoPackage empty flag set and no envelope",
        #empty decEmpty andalso not (isSome (#envelope decEmpty)) andalso G.isEmpty (#geom decEmpty));
      check ("ISO WKB CircularString linearizes cleanly",
        G.geomTypeName csGeom = "LineString" andalso G.coordCount csGeom >= 17);
      check ("Single-NaN point stays non-empty so GeoValid can inspect it",
        case #geom nanGeom of
          G.Point (SOME c) => Real.isNan (#x c) andalso Real.== (#y c, 1.0)
        | _ => false)
    end

  fun testSecurityAndPreAllocationBombs () =
    let
      (* Bogus LineString claiming 1,000,000,000 points on a 9-byte buffer *)
      val bogusLine = BB.new 16
      val _ = (BB.pushByte (bogusLine, 0wx01); BB.pushU32LE (bogusLine, 0w2); BB.pushU32LE (bogusLine, 0wx3B9ACA00))

      (* Bogus LineString claiming 100,000 points (within maxCoords!) on a 9-byte buffer *)
      val bogusTruncLine = BB.new 16
      val _ = (BB.pushByte (bogusTruncLine, 0wx01); BB.pushU32LE (bogusTruncLine, 0w2); BB.pushU32LE (bogusTruncLine, 0wx000186A0))

      (* Bogus Polygon claiming 1,000,000,000 rings on a 9-byte buffer *)
      val bogusPoly = BB.new 16
      val _ = (BB.pushByte (bogusPoly, 0wx01); BB.pushU32LE (bogusPoly, 0w3); BB.pushU32LE (bogusPoly, 0wx3B9ACA00))

      (* Bogus GeometryCollection claiming 0x80000000 parts (tests 31-bit u32ToInt) *)
      val bogusGc = BB.new 16
      val _ = (BB.pushByte (bogusGc, 0wx01); BB.pushU32LE (bogusGc, 0w7); BB.pushU32LE (bogusGc, 0wx80000000))

      (* Bad GeoPackage envelope indicator = 5 *)
      val badGp = Word8Vector.fromList [0wx47, 0wx50, 0wx00, 0wx0B, 0wx00, 0wx00, 0wx00, 0wx00]

      (* Wrong child type inside MultiPoint (Polygon instead of Point) *)
      val badMp = BB.new 32
      val _ = (
        BB.pushByte (badMp, 0wx01); BB.pushU32LE (badMp, 0w4); BB.pushU32LE (badMp, 0w1);
        BB.pushByte (badMp, 0wx01); BB.pushU32LE (badMp, 0w3); BB.pushU32LE (badMp, 0w0)
      )

      (* Nesting depth > 64 *)
      fun mkDeepGc 0 =
            let val b = BB.new 32
            in BB.pushByte (b, 0wx01); BB.pushU32LE (b, 0w7); BB.pushU32LE (b, 0w0); BB.toVector b end
        | mkDeepGc k =
            let
              val inner = mkDeepGc (k - 1)
              val b = BB.new (9 + Word8Vector.length inner)
            in
              BB.pushByte (b, 0wx01); BB.pushU32LE (b, 0w7); BB.pushU32LE (b, 0w1);
              BB.pushBytes (b, inner);
              BB.toVector b
            end
    in
      raises ("1e9 point count bomb rejected before allocation", isLimitOrInvalid, fn () =>
        ignore (Wkb.decode (BB.toVector bogusLine)));
      raises ("100k truncated point count bomb rejected before allocation", isCode E.InvalidWkb, fn () =>
        ignore (Wkb.decode (BB.toVector bogusTruncLine)));
      raises ("1e9 ring count bomb rejected before allocation", isLimitOrInvalid, fn () =>
        ignore (Wkb.decode (BB.toVector bogusPoly)));
      raises ("0x80000000 part count bomb rejected cleanly", isCode E.LimitExceeded, fn () =>
        ignore (Wkb.decode (BB.toVector bogusGc)));
      raises ("invalid GeoPackage envelope indicator 5", isCode E.InvalidWkb, fn () =>
        ignore (Wkb.decodeGeoPackage badGp));
      raises ("wrong child geometry type inside MultiPoint", isCode E.InvalidWkb, fn () =>
        ignore (Wkb.decode (BB.toVector badMp)));
      raises ("deep GeometryCollection exceeds maxNestingDepth", isCode E.LimitExceeded, fn () =>
        ignore (Wkb.decode (mkDeepGc 70)));
      (* CircularString arc linearization enforcing maxCoords *)
      let
        val csBuf = BB.new 64
        val _ = (
          BB.pushByte (csBuf, 0wx01);
          BB.pushU32LE (csBuf, 0w8);
          BB.pushU32LE (csBuf, 0w3);
          BB.pushF64LE (csBuf, 0.0); BB.pushF64LE (csBuf, 0.0);
          BB.pushF64LE (csBuf, 1.0); BB.pushF64LE (csBuf, 1.0);
          BB.pushF64LE (csBuf, 2.0); BB.pushF64LE (csBuf, 0.0)
        )
        val tinyLim : GisLimits.limits = {
          maxCoords = 8, maxRings = 1, maxParts = 8, maxNestingDepth = 8,
          maxInputBytes = IntInf.fromInt 4096, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
        }
        (* CurvePolygon (type 10) with 2 rings against maxRings = 1 *)
        val cpBuf = BB.new 128
        fun pushRing () = (
          BB.pushByte (cpBuf, 0wx01); BB.pushU32LE (cpBuf, 0w2); BB.pushU32LE (cpBuf, 0w4);
          BB.pushF64LE (cpBuf, 0.0); BB.pushF64LE (cpBuf, 0.0);
          BB.pushF64LE (cpBuf, 1.0); BB.pushF64LE (cpBuf, 0.0);
          BB.pushF64LE (cpBuf, 1.0); BB.pushF64LE (cpBuf, 1.0);
          BB.pushF64LE (cpBuf, 0.0); BB.pushF64LE (cpBuf, 0.0)
        )
        val _ = (
          BB.pushByte (cpBuf, 0wx01); BB.pushU32LE (cpBuf, 0w10); BB.pushU32LE (cpBuf, 0w2);
          pushRing (); pushRing ()
        )
        (* EWKB 3D MultiPoint emits EWKB child type 0x80000001 instead of ISO 1001 *)
        val mp3d = G.withSrid (SOME 4326) (G.multiPoint (Vector.fromList [G.xyz (1.0, 2.0, 3.0)]))
        val ewBytes = Wkb.encodeEwkb Wkb.LittleEndian mp3d
        val childType = Binary.getU32LE (ewBytes, 14)
      in
        raises ("WKB CircularString linearization enforces maxCoords", isCode E.LimitExceeded, fn () =>
          ignore (Wkb.decodeWith {limits = tinyLim, arcSegments = 16, arcTolerance = NONE} (BB.toVector csBuf)));
        raises ("WKB CurvePolygon enforces maxRings", isCode E.LimitExceeded, fn () =>
          ignore (Wkb.decodeWith {limits = tinyLim, arcSegments = 4, arcTolerance = NONE} (BB.toVector cpBuf)));
        check ("EWKB 3D MultiPoint emits EWKB child type code 0x80000001",
          childType = 0wx80000001 andalso G.equalsExact 0.0 (mp3d, Wkb.decode ewBytes))
      end
    end

  val tests =
    Test.describe "gis/wkb"
      [Test.it "iso-and-ewkb-roundtrips" testIsoAndEwkbRoundtrips,
       Test.it "geopackage-and-curves" testGeoPackageAndCurves,
       Test.it "security-and-preallocation-bombs" testSecurityAndPreAllocationBombs]
end

structure GisWkbMain = Main (struct val name = "gis/wkb" val tests = GisWkbTests.tests end)
val () = GisWkbMain.main ()
