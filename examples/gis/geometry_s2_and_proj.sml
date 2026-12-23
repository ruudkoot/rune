(* Standalone Rune-only example: OGC planar geometry, topology & repair,
   S^2 spherical polar/antimeridian booleans, Karney geodesics & 3D frames,
   and multi-CRS PROJ pipelines including NTv2 shift-grid datum transforms. *)
structure GeometryS2AndProjExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("geometry_s2_and_proj failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun fmt4 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 4)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 4)) x

  fun mkRect (x0 : real, y0 : real, x1 : real, y1 : real) : GeoGeom.t =
    GeoGeom.polygon {
      exterior = Vector.fromList [
        GeoGeom.xy (x0, y0), GeoGeom.xy (x1, y0),
        GeoGeom.xy (x1, y1), GeoGeom.xy (x0, y1),
        GeoGeom.xy (x0, y0)
      ],
      holes = Vector.fromList []
    }

  fun run () : unit =
    let
      (* 1. OGC WKT/WKB/Polyline codecs, validity repair, polylabel, overlays & buffers *)
      val bowtie = Wkt.fromString "SRID=32631;POLYGON ((0 0, 10 10, 10 0, 0 10, 0 0))"
      val detail = GeoValid.isValidDetail bowtie
      val () = need (not (#valid detail), "bowtie must be invalid")
      val repaired = GeoValid.makeValid bowtie
      val () = need (GeoValid.isValid repaired andalso #srid repaired = SOME 32631,
                     "repaired bowtie must be valid with SRID 32631")

      val polyA = GeoGeom.withSrid (SOME 32631) (mkRect (0.0, 0.0, 6.0, 4.0))
      val polyB = GeoGeom.withSrid (SOME 32631) (mkRect (4.0, 1.0, 9.0, 5.0))
      val polyU = GeoOverlay.union (polyA, polyB)
      val polyI = GeoOverlay.intersection (polyA, polyB)
      val polyD = GeoOverlay.difference (polyA, polyB)
      val areaA = GeoTopo.area polyA
      val areaB = GeoTopo.area polyB
      val areaU = GeoTopo.area polyU
      val areaI = GeoTopo.area polyI
      val areaD = GeoTopo.area polyD
      val () = need (Real.abs ((areaU + areaI) - (areaA + areaB)) < 1.0e~9,
                     "planar boolean area identity failed")
      val () = need (Real.abs (areaD - (areaA - areaI)) < 1.0e~9,
                     "planar difference area identity failed")

      val de9im = GeoTopo.relate (polyA, polyB)
      val () = need (GeoTopo.relateMatch (de9im, "212101212"),
                     "unexpected DE-9IM matrix for overlapping polygons: " ^ GeoTopo.relateToString de9im)

      val prepA = GeoPrepared.prepare polyA
      val () = need (GeoPrepared.contains (prepA, GeoGeom.withSrid (SOME 32631) (GeoGeom.point (GeoGeom.xy (2.0, 2.0)))),
                     "prepared contains failed")

      val lShape = Wkt.fromString "POLYGON ((0 0, 10 0, 10 2, 2 2, 2 10, 0 10, 0 0))"
      val pole = Option.valOf (GeoTopo.polylabel (0.05, lShape))
      val () = need (GeoTopo.contains (lShape, GeoGeom.point pole),
                     "polylabel must lie inside concave L-polygon")

      val buffered = GeoBuffer.bufferWith (
        {quadrantSegments = 8, cap = GeoBuffer.CapRound, join = GeoBuffer.JoinRound, singleSided = false},
        1.5,
        GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (10.0, 0.0)]))
      val () = need (GeoValid.isValid buffered andalso GeoTopo.area buffered > 30.0,
                     "buffer area too small")

      val wkbRound = Wkb.decode (Wkb.encode repaired)
      val () = need (#srid wkbRound = SOME 32631 andalso GeoValid.isValid wkbRound,
                     "EWKB round-trip failed")

      val routePts = Vector.fromList [
        GeoGeom.xy (~122.4194, 37.7749),
        GeoGeom.xy (~122.4089, 37.7833),
        GeoGeom.xy (~122.3933, 37.7955)
      ]
      val p5 = Polyline.encode routePts
      val p6 = Polyline.encode6 routePts
      val dec6 = Polyline.decode6 p6
      val () = need (Vector.length dec6 = 3 andalso
                     GeoGeom.coordApproxEqual 1.0e~5 (Vector.sub (routePts, 1), Vector.sub (dec6, 1)),
                     "Polyline6 round-trip failed")

      (* 2. S^2 spherical booleans across the antimeridian & North Pole *)
      val fijiWest = GeoSphere.fromGeoGeom (mkRect (175.0, ~20.0, 180.0, ~15.0))
      val fijiEast = GeoSphere.fromGeoGeom (mkRect (~180.0, ~20.0, ~175.0, ~15.0))
      val fijiWhole = GeoSphere.union (fijiWest, fijiEast)
      val fijiCrossBand = GeoSphere.fromLoops (Vector.fromList [
        GeoSphere.loopFromPoints (Vector.fromList [
          GeoSphere.fromLonLatDeg (178.0, ~18.0),
          GeoSphere.fromLonLatDeg (~178.0, ~18.0),
          GeoSphere.fromLonLatDeg (~178.0, ~16.0),
          GeoSphere.fromLonLatDeg (178.0, ~16.0)
        ])
      ])
      val fijiInter = GeoSphere.intersection (fijiWhole, fijiCrossBand)
      val fijiUnion = GeoSphere.union (fijiWhole, fijiCrossBand)
      val sA = GeoSphere.areaSteradians fijiWhole
      val sB = GeoSphere.areaSteradians fijiCrossBand
      val sI = GeoSphere.areaSteradians fijiInter
      val sU = GeoSphere.areaSteradians fijiUnion
      val () = need (Real.abs ((sU + sI) - (sA + sB)) < 1.0e~10,
                     "S^2 antimeridian union/intersection identity failed")
      val () = need (GeoSphere.containsPoint (fijiCrossBand, GeoSphere.fromLonLatDeg (180.0, ~17.0)),
                     "S^2 antimeridian point-in-polygon failed")

      val polarPoly = GeoSphere.fromLoops (Vector.fromList [
        GeoSphere.loopFromPoints (Vector.fromList [
          GeoSphere.fromLonLatDeg (0.0, 82.0),
          GeoSphere.fromLonLatDeg (90.0, 82.0),
          GeoSphere.fromLonLatDeg (180.0, 82.0),
          GeoSphere.fromLonLatDeg (~90.0, 82.0)
        ])
      ])
      val () = need (GeoSphere.containsPoint (polarPoly, GeoSphere.fromLonLatDeg (0.0, 90.0)),
                     "S^2 North Pole containment failed")
      val rAuth = Geodesy.authalicRadius Geodesy.wgs84
      val polarKm2 = GeoSphere.areaSqMeters rAuth polarPoly / 1.0e6
      val () = need (polarKm2 > 1.5e6 andalso polarKm2 < 3.0e6,
                     "unexpected North Pole cap area")

      (* 3. Karney (2013) geodesics & 3D ECEF/ENU frames *)
      val inv = Geodesy.inverse Geodesy.wgs84 {
        lat1Deg = 51.5074, lon1Deg = ~0.1278,
        lat2Deg = 35.6762, lon2Deg = 139.6503
      }
      val dir = Geodesy.direct Geodesy.wgs84 {
        latDeg = 51.5074, lonDeg = ~0.1278,
        aziDeg = #azi1Deg inv, sMeters = #sMeters inv
      }
      val () = need (Real.abs (#latDeg dir - 35.6762) < 1.0e~9 andalso
                     Real.abs (#lonDeg dir - 139.6503) < 1.0e~9,
                     "Karney inverse/direct round-trip failed")
      val origin = {latDeg = 48.8566, lonDeg = 2.3522, altMeters = 35.0}
      val target = {latDeg = 48.8584, lonDeg = 2.2945, altMeters = 330.0}
      val ecef = Geodesy.geodeticToEcef Geodesy.wgs84 target
      val enu = Geodesy.ecefToEnu Geodesy.wgs84 origin ecef
      val ecefBack = Geodesy.enuToEcef Geodesy.wgs84 origin enu
      val targetBack = Geodesy.ecefToGeodetic Geodesy.wgs84 ecefBack
      val () = need (Real.abs (#latDeg targetBack - #latDeg target) < 1.0e~9 andalso
                     Real.abs (#altMeters targetBack - #altMeters target) < 1.0e~6,
                     "ECEF/ENU round-trip failed")

      (* 4. Multi-CRS PROJ pipelines + pure NTv2 shift-grid datum transform *)
      val utm31 = Crs.utmWgs84 (31, true)
      val trUtm = Proj.create (Crs.wgs84, utm31)
      val trInv = Proj.inverse trUtm
      val paris = GeoGeom.xy (2.3522, 48.8566)
      val parisUtm = Proj.transformCoord trUtm paris
      val parisBack = Proj.transformCoord trInv parisUtm
      val () = need (GeoGeom.coordApproxEqual 1.0e~8 (paris, parisBack),
                     "WGS84 <-> UTM31N round-trip failed")

      val eqEarth = Crs.fromEpsg 8857
      val tissot = Proj.tissotIndicatrix eqEarth (2.3522, 48.8566)
      val () = need (Real.abs (#areaScale tissot - 1.0) < 1.0e~5,
                     "Equal Earth must preserve area scale = 1.0")

      val shiftGrid = Proj.makeShiftGrid {
        lonMinDeg = ~10.0, latMinDeg = 45.0,
        dLonDeg = 20.0, dLatDeg = 10.0,
        cols = 2, rows = 2,
        dLonArcSec = Vector.fromList [3.6, 3.6, 3.6, 3.6],
        dLatArcSec = Vector.fromList [1.8, 1.8, 1.8, 1.8]
      }
      val customSrc = Crs.withShift (Crs.GridShift "DEMO_NTV2")
        (Crs.withAxisOrder Crs.LonLat Crs.wgs84)
      val gridProv = Proj.gridProviderFromList [("DEMO_NTV2", shiftGrid)]
      val trGrid = Proj.createWith {gridProvider = gridProv, epochYear = NONE} (customSrc, Crs.crs84)
      val shifted = Proj.transformCoord trGrid (GeoGeom.xy (2.0, 49.0))
      val () = need (Real.abs ((#x shifted - 2.0) * 3600.0 - 3.6) < 1.0e~6 andalso
                     Real.abs ((#y shifted - 49.0) * 3600.0 - 1.8) < 1.0e~6,
                     "NTv2 grid shift pipeline mismatch")

      val fijiCut = GeoOverlay.cutAntimeridian (mkRect (175.0, ~20.0, 185.0, ~15.0))
      val () = need (GeoGeom.partCount fijiCut = 2, "cutAntimeridian expected 2 parts")
    in
      print "Geometry, S^2 Spherical Booleans, Geodesy & PROJ Example\n";
      print ("  planar: repairedBowtieArea=" ^ fmt2 (GeoTopo.area repaired) ^
             " union=" ^ fmt2 areaU ^ " inter=" ^ fmt2 areaI ^
             " polylabel=(" ^ fmt2 (#x pole) ^ "," ^ fmt2 (#y pole) ^ ")" ^
             " polyline5=" ^ p5 ^ "\n");
      print ("  s2Sphere: antimeridianUnionSr=" ^ fmt4 sU ^
             " polarCapKm2=" ^ fmt2 polarKm2 ^
             " cutParts=" ^ Int.toString (GeoGeom.partCount fijiCut) ^ "\n");
      print ("  geodesy: London->Tokyo=" ^ fmt2 (#sMeters inv / 1000.0) ^ "km" ^
             " ENU=(" ^ fmt2 (#east enu) ^ "," ^ fmt2 (#north enu) ^ "," ^ fmt2 (#up enu) ^ ")m\n");
      print ("  proj: ParisUTM31N=(" ^ fmt2 (#x parisUtm) ^ "," ^ fmt2 (#y parisUtm) ^ ")m" ^
             " EqualEarthAreaScale=" ^ fmt4 (#areaScale tissot) ^
             " NTv2Shifted=(" ^ fmt4 (#x shifted) ^ "," ^ fmt4 (#y shifted) ^ ")deg\n")
    end
end

val () = GeometryS2AndProjExample.run ()
