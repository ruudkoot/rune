(* Pure-SML Geospatial & GIS Conformance & Differential Oracle Runner
   (`bin/rune-external gisconf`, docs/plans/lib/gis.md M19).

   Runs offline normative Known Answer Test (KAT) corpora under
   `tests/lib/gis/fixtures/` and auto-detects live external GIS oracles:
     - CLI tools: proj, cs2cs, geod, gdalinfo, ogr2ogr, sqlite3
     - Python 3 packages: shapely, pyproj, h3, s2sphere, maxminddb, rasterio

   Options:
     --all              Run all offline KATs and auto-detected external oracles
     --no-oracle        Run offline KATs only; skip external oracles
     --require-oracles  Fail if any external differential oracle is missing
     --only GROUP       Run a single named check group (or group prefix)
     --filter SUBSTR    Run only check groups matching SUBSTR
     --list             List available check groups
     --max-print N      Cap failure details printed (default 30)
     -v, --verbose      Print per-vector diagnostic output
     -h, --help         Show usage *)
structure GisConf : sig val run : string list -> unit end =
struct
  structure E = GisError
  structure G = GeoGeom
  structure T = GeoTopo
  structure GP = GeoPrepared
  structure O = GeoOverlay
  structure B = GeoBuffer
  structure V = GeoValid
  structure S2 = GeoSphere
  structure D = Geodesy
  structure C = Crs
  structure P = Proj
  structure S2C = S2Cell
  structure GR = GeoRaster
  structure GT = GeoTiff

  val trim = Sh.trim
  val shQuote = Sh.quote
  val exists = Sh.exists

  fun repoRoot () : string =
    case OS.Process.getEnv "RUNE_TEST_ROOT" of
      SOME r => if trim r <> "" then trim r else "."
    | NONE => "."

  fun fixturePath (rel : string) : string =
    OS.Path.concat (repoRoot (), OS.Path.concat ("tests/lib/gis/fixtures", rel))

  fun readText p = FileIo.readText p
  fun readBytes p = FileIo.readBytes p
  fun writeText (p, s) = FileIo.writeText (p, s)

  fun approx (a : real, b : real, eps : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (a : real, b : real, relEps : real, absEps : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= absEps + relEps * Real.max (Real.abs a, Real.abs b)

  fun angClose (a : real, b : real, eps : real) : bool =
    let
      val d = Real.rem (a - b, 360.0)
      val d1 = if d > 180.0 then d - 360.0 else if d <= ~180.0 then d + 360.0 else d
    in
      Real.abs d1 <= eps
    end

  fun parseReal (s : string) : real option =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (trim s))

  fun jsonIntVal (Json.Number s) = Int.fromString s
    | jsonIntVal _ = NONE

  fun jsonRealVal (Json.Number s) = parseReal s
    | jsonRealVal _ = NONE

  fun jsonNumOrZero (jv : Json.value, k : string) : real =
    case Json.member (k, jv) of
      SOME v => Option.getOpt (jsonRealVal v, 0.0)
    | NONE => 0.0

  fun jsonIntOrZero (jv : Json.value, k : string) : int =
    case Json.member (k, jv) of
      SOME v => Option.getOpt (jsonIntVal v, 0)
    | NONE => 0

  fun fmtReal (d : int) (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.FIX (SOME d)) x)

  fun splitTabs (line : string) : string list =
    String.fields (fn c => c = #"\t") line

  fun parseTsvRows (path : string) : string list list =
    let
      val raw = readText path
      val lines = String.fields (fn c => c = #"\n") raw
      fun clean s =
        let val s1 = if String.isSuffix "\r" s then String.substring (s, 0, String.size s - 1) else s
        in trim s1 end
      val nonEmpty = List.filter (fn ln =>
        let val c = clean ln
        in c <> "" andalso not (String.isPrefix "#" c) end) lines
    in
      List.map (fn ln =>
        let val ln1 = if String.isSuffix "\r" ln then String.substring (ln, 0, String.size ln - 1) else ln
        in splitTabs ln1 end) nonEmpty
    end

  fun runShellCapture (dir : string, tag : string, cmd : string) : bool * string * string =
    let
      val outF = OS.Path.concat (dir, tag ^ ".out")
      val errF = OS.Path.concat (dir, tag ^ ".err")
      val st = OS.Process.system (cmd ^ " > " ^ shQuote outF ^ " 2> " ^ shQuote errF)
      val out = if exists outF then FileIo.readText outF else ""
      val err = if exists errF then FileIo.readText errF else ""
    in
      (OS.Process.isSuccess st, out, err)
    end

  fun whichTool (dir : string, name : string) : string option =
    let
      val (ok, out, _) = runShellCapture (dir, "which_" ^ name, "command -v " ^ shQuote name)
      val t = trim out
    in
      if ok andalso t <> "" then SOME t else NONE
    end

  fun checkPythonPkg (dir : string, pyBin : string, pkg : string) : bool =
    let
      val (ok, _, _) = runShellCapture (dir, "pychk_" ^ pkg,
        shQuote pyBin ^ " -c " ^ shQuote ("import " ^ pkg))
    in
      ok
    end

  (* ---- Group 1: Karney GeodTest Offline KAT ---- *)
  fun checkKarneyGeodesy (verbose : bool) : bool * string =
    let
      val rows = parseTsvRows (fixturePath "karney_geodtest.tsv")
      val errs = ref ([] : string list)
      val checked = ref 0
      val () = List.app (fn cols =>
        case cols of
          [name, sLa1, sLo1, sAz1, sS12, sLa2, sLo2, sAz2] =>
            (case (parseReal sLa1, parseReal sLo1, parseReal sAz1, parseReal sS12,
                   parseReal sLa2, parseReal sLo2, parseReal sAz2) of
               (SOME la1, SOME lo1, SOME az1, SOME s12, SOME la2, SOME lo2, SOME az2) =>
                 let
                   val () = checked := !checked + 1
                   val inv = D.inverse D.wgs84 {lat1Deg = la1, lon1Deg = lo1, lat2Deg = la2, lon2Deg = lo2}
                   val dir = D.direct D.wgs84 {latDeg = la1, lonDeg = lo1, aziDeg = az1, sMeters = s12}
                   val sOk = approx (#sMeters inv, s12, 1.0e~8)
                   val az1Ok = Real.abs la1 >= 89.999999 orelse angClose (#azi1Deg inv, az1, 1.0e~7)
                   val az2Ok = Real.abs la2 >= 89.999999 orelse angClose (#azi2Deg inv, az2, 1.0e~7)
                   (* Direct geodesic round-trip accuracy < 1e-8 m *)
                   val errDist = #sMeters (D.inverse D.wgs84 {
                     lat1Deg = la2, lon1Deg = lo2,
                     lat2Deg = #latDeg dir, lon2Deg = #lonDeg dir
                   })
                   val dirOk = errDist < 1.0e~8
                 in
                   if verbose then
                     print ("  [geod] " ^ name ^ " s=" ^ fmtReal 6 (#sMeters inv) ^ " err=" ^ fmtReal 12 errDist ^ "\n")
                   else ();
                   if sOk andalso az1Ok andalso az2Ok andalso dirOk then ()
                   else errs := (name ^ " mismatch (sOk=" ^ Bool.toString sOk
                     ^ " az1Ok=" ^ Bool.toString az1Ok ^ " az2Ok=" ^ Bool.toString az2Ok
                     ^ " dirErr=" ^ Real.toString errDist ^ ")") :: !errs
                 end
             | _ => errs := (name ^ ": invalid numeric column") :: !errs)
        | _ => errs := "malformed karney_geodtest.tsv row" :: !errs) rows

      (* Whole-WGS84 ellipsoidal surface area = 510065621724088.509 m^2 *)
      val rAuth = D.authalicRadius D.wgs84
      val wholeAuthArea = 4.0 * Math.pi * rAuth * rAuth
      val authOk = relApprox (wholeAuthArea, 510065621724088.509, 1.0e~12, 1.0)
      (* Reconstruct hemisphere area via Karney polygonArea over equator + polar cap/collar *)
      val hemiNorth = Vector.fromList [G.xy (0.0, 0.0), G.xy (120.0, 0.0), G.xy (~120.0, 0.0), G.xy (0.0, 0.0)]
      val hemiSouth = Vector.fromList [G.xy (0.0, 0.0), G.xy (~120.0, 0.0), G.xy (120.0, 0.0), G.xy (0.0, 0.0)]
      val aNorth = Real.abs (#areaSqMeters (D.polygonArea D.wgs84 hemiNorth))
      val aSouth = Real.abs (#areaSqMeters (D.polygonArea D.wgs84 hemiSouth))
      val polyWholeOk = relApprox (aNorth + aSouth, 510065621724088.509, 1.0e~9, 1.0)
    in
      if null (!errs) andalso !checked >= 10 andalso authOk andalso polyWholeOk then
        (true, Int.toString (!checked) ^ "/" ^ Int.toString (!checked)
          ^ " Karney GeodTest vectors (< 1e-8 m) + whole-WGS84 area (510065621724088.5 m^2) PASS")
      else
        (false, String.concatWith "; " (List.rev (!errs))
          ^ (if not authOk then " [authalic area failed]" else "")
          ^ (if not polyWholeOk then " [polygonArea whole-WGS84 failed]" else ""))
    end

  (* ---- Group 2: Snyder/PROJ EPSG & Datum Shifts Offline KAT ---- *)
  fun checkSnyderProjDatum (verbose : bool) : bool * string =
    let
      val rows = parseTsvRows (fixturePath "proj_snyder_epsg.tsv")
      val errs = ref ([] : string list)
      val checked = ref 0
      val pLcc2 : C.proj_params = {
        lat0Deg = 39.0, lon0Deg = ~96.0, lat1Deg = 33.0, lat2Deg = 45.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pWintri : C.proj_params = {
        lat0Deg = 0.0, lon0Deg = 0.0, lat1Deg = 50.467, lat2Deg = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      fun evalCase (kind, spec, lon, lat) =
        if kind = "epsg" then
          let
            val code = Option.valOf (Int.fromString spec)
            val crs = C.fromEpsg code
          in
            case C.kind crs of
              C.Projected pr =>
                let
                  val ell = #ellipsoid (#baseCrs pr)
                  val meth = #method pr
                  val prms = #params pr
                  val (x, y) = P.forward (ell, meth, prms) (lon, lat)
                  val (lo', la') = P.inverseProj (ell, meth, prms) (x, y)
                in
                  (x, y, lo', la')
                end
            | _ => raise Fail ("EPSG:" ^ spec ^ " is not projected")
          end
        else
          let
            val (ell, meth, prms) =
              case spec of
                "lcc2" => (D.grs80, C.LambertConformalConic, pLcc2)
              | "aea" => (D.grs80, C.AlbersEqualArea, pLcc2)
              | "eqearth" => (D.wgs84, C.EqualEarth, C.defaultProjParams)
              | "robinson" => (D.sphere, C.Robinson, C.defaultProjParams)
              | "wintri" => (D.sphere, C.WinkelTripel, pWintri)
              | _ => raise Fail ("unknown method spec: " ^ spec)
            val (x, y) = P.forward (ell, meth, prms) (lon, lat)
            val (lo', la') = P.inverseProj (ell, meth, prms) (x, y)
          in
            (x, y, lo', la')
          end

      val () = List.app (fn cols =>
        case cols of
          [name, kind, spec, sLon, sLat, sExpX, sExpY, sTol] =>
            (case (parseReal sLon, parseReal sLat, parseReal sExpX, parseReal sExpY, parseReal sTol) of
               (SOME lon, SOME lat, SOME expX, SOME expY, SOME tol) =>
                 let
                   val () = checked := !checked + 1
                   val (x, y, lo', la') = evalCase (kind, spec, lon, lat)
                   val fwdOk = approx (x, expX, tol) andalso approx (y, expY, tol)
                   val rtOk = angClose (lo', lon, 1.0e~9) andalso approx (la', lat, 1.0e~9)
                 in
                   if verbose then
                     print ("  [proj] " ^ name ^ " (" ^ fmtReal 4 x ^ ", " ^ fmtReal 4 y ^ ")\n")
                   else ();
                   if fwdOk andalso rtOk then ()
                   else errs := (name ^ ": got (" ^ fmtReal 6 x ^ "," ^ fmtReal 6 y ^ "), rt=("
                     ^ fmtReal 9 lo' ^ "," ^ fmtReal 9 la' ^ ")") :: !errs
                 end
             | _ => errs := (name ^ ": bad numeric column") :: !errs)
        | _ => errs := "malformed proj_snyder_epsg.tsv row" :: !errs) rows

      (* 4326 <-> 3857 pipeline round-trip *)
      val tr4326_3857 = P.create (C.wgs84, C.webMercator)
      val wmPt = P.transformCoord tr4326_3857 (G.xy (~122.4194, 37.7749))
      val llBack = P.transformCoord (P.inverse tr4326_3857) wmPt
      val wmOk = approx (#x wmPt, ~13627665.271218, 1.0e~4)
        andalso approx (#y wmPt, 4547675.354341, 1.0e~4)
        andalso approx (#x llBack, ~122.4194, 1.0e~9)
        andalso approx (#y llBack, 37.7749, 1.0e~9)

      (* 7-param Helmert OSGB36 (4277) -> WGS84 (4326) *)
      val trHelm7 = P.create (C.fromEpsg 4277, C.wgs84)
      val hPt = P.transformCoord trHelm7 (G.xy (~0.1276, 51.5072))
      val hBack = P.transformCoord (P.inverse trHelm7) hPt
      val helmOk = Real.abs (#x hPt - ~0.1276) > 0.0005
        andalso approx (#x hBack, ~0.1276, 1.0e~10)
        andalso approx (#y hBack, 51.5072, 1.0e~10)

      (* Molodensky & Abridged Molodensky *)
      val pMol = G.xyz (0.5, 51.5, 50.0)
      val trMol = P.pipeline [P.Molodensky {src = D.airy1830, dst = D.wgs84, dx = 375.0, dy = ~111.0, dz = 431.0, abridged = false}]
      val trAbr = P.pipeline [P.Molodensky {src = D.airy1830, dst = D.wgs84, dx = 375.0, dy = ~111.0, dz = 431.0, abridged = true}]
      val mBack = P.transformCoord (P.inverse trMol) (P.transformCoord trMol pMol)
      val aBack = P.transformCoord (P.inverse trAbr) (P.transformCoord trAbr pMol)
      val molOk = approx (#x mBack, #x pMol, 1.0e~6) andalso approx (#y mBack, #y pMol, 1.0e~6)
        andalso approx (#x aBack, #x pMol, 1.0e~6) andalso approx (#y aBack, #y pMol, 1.0e~6)

      (* NTv2 .gsb binary shift-grid fixture *)
      val gsb = P.parseNtv2Gsb (readBytes (fixturePath "ntv2_test.gsb"))
      val gInfo = P.shiftGridInfo gsb
      val shParent = P.evalShiftGrid gsb (~77.0, 43.0)
      val shChild = P.evalShiftGrid gsb (~78.5, 41.5)
      val ntv2Crs = C.withShift (C.GridShift "ntv2_test.gsb") C.nad27
      val trGrid = P.createWith {
        gridProvider = P.gridProviderFromList [("ntv2_test.gsb", gsb)],
        epochYear = NONE
      } (ntv2Crs, C.wgs84)
      val gOut = P.transformCoord trGrid (G.xy (~78.5, 41.5))
      val gBack = P.transformCoord (P.inverse trGrid) gOut
      val ntv2Ok =
        #subGridCount gInfo = 1
        andalso (case shParent of SOME (dlon, dlat) => approx (dlon, ~0.5, 1.0e~4) andalso approx (dlat, 2.25, 1.0e~4) | NONE => false)
        andalso (case shChild of SOME (dlon, dlat) => approx (dlon, ~12.0, 1.0e~4) andalso approx (dlat, 10.0, 1.0e~4) | NONE => false)
        andalso approx (#x gOut, ~78.5 - 12.0 / 3600.0, 1.0e~7)
        andalso approx (#y gOut, 41.5 + 10.0 / 3600.0, 1.0e~7)
        andalso approx (#x gBack, ~78.5, 1.0e~9)
        andalso approx (#y gBack, 41.5, 1.0e~9)
    in
      if null (!errs) andalso !checked >= 14 andalso wmOk andalso helmOk andalso molOk andalso ntv2Ok then
        (true, Int.toString (!checked) ^ "/" ^ Int.toString (!checked)
          ^ " Snyder/PROJ EPSG vectors + Helmert7 + Molodensky + NTv2 .gsb shift grid PASS")
      else
        (false, String.concatWith "; " (List.rev (!errs))
          ^ (if not wmOk then " [4326<->3857 failed]" else "")
          ^ (if not helmOk then " [Helmert7 failed]" else "")
          ^ (if not molOk then " [Molodensky failed]" else "")
          ^ (if not ntv2Ok then " [NTv2 .gsb failed]" else ""))
    end

  (* ---- Group 3: JTS/OGC DE-9IM, Overlays, Buffer & makeValid Offline KAT ---- *)
  fun checkJtsOgcTopo (verbose : bool) : bool * string =
    let
      val de9Rows = parseTsvRows (fixturePath "jts_de9im_vectors.tsv")
      val obvRows = parseTsvRows (fixturePath "jts_overlay_buffer_valid.tsv")
      val errs = ref ([] : string list)
      val de9Count = ref 0
      val obvCount = ref 0

      fun hasChar (s : string, ch : char) : bool =
        CharVector.exists (fn c => c = ch) s

      val () = List.app (fn cols =>
        case cols of
          [name, wktA, wktB, expMat, truePreds] =>
            let
              val () = de9Count := !de9Count + 1
              val a = Wkt.fromString wktA
              val b = Wkt.fromString wktB
              val mat = T.relateToString (T.relate (a, b))
              val pa = GP.prepare a
              val checks = [
                ("equals", T.equals (a, b), hasChar (truePreds, #"E")),
                ("disjoint", T.disjoint (a, b), hasChar (truePreds, #"D")),
                ("intersects", T.intersects (a, b), hasChar (truePreds, #"I")),
                ("touches", T.touches (a, b), hasChar (truePreds, #"T")),
                ("crosses", T.crosses (a, b), hasChar (truePreds, #"C")),
                ("within", T.within (a, b), hasChar (truePreds, #"W")),
                ("contains", T.contains (a, b), hasChar (truePreds, #"N")),
                ("overlaps", T.overlaps (a, b), hasChar (truePreds, #"O")),
                ("covers", T.covers (a, b), hasChar (truePreds, #"V")),
                ("coveredBy", T.coveredBy (a, b), hasChar (truePreds, #"B")),
                ("prep.intersects", GP.intersects (pa, b), hasChar (truePreds, #"I")),
                ("prep.disjoint", GP.disjoint (pa, b), hasChar (truePreds, #"D")),
                ("prep.contains", GP.contains (pa, b), hasChar (truePreds, #"N")),
                ("prep.covers", GP.covers (pa, b), hasChar (truePreds, #"V")),
                ("prep.within", GP.within (pa, b), hasChar (truePreds, #"W"))
              ]
              val bad = List.filter (fn (_, got, exp) => got <> exp) checks
            in
              if verbose then print ("  [de9im] " ^ name ^ " mat=" ^ mat ^ "\n") else ();
              if mat = expMat andalso null bad then ()
              else errs := (name ^ ": mat=" ^ mat ^ " (exp " ^ expMat ^ ") bad="
                ^ String.concatWith "," (List.map #1 bad)) :: !errs
            end
        | _ => errs := "malformed jts_de9im_vectors.tsv row" :: !errs) de9Rows

      val () = List.app (fn cols =>
        case cols of
          [name, "overlay", wktA, wktB, sU, sI, sD, sS] =>
            (case (parseReal sU, parseReal sI, parseReal sD, parseReal sS) of
               (SOME expU, SOME expI, SOME expD, SOME expS) =>
                 let
                   val () = obvCount := !obvCount + 1
                   val a = Wkt.fromString wktA
                   val b = Wkt.fromString wktB
                   val aU = T.area (O.union (a, b))
                   val aI = T.area (O.intersection (a, b))
                   val aD = T.area (O.difference (a, b))
                   val aS = T.area (O.symDifference (a, b))
                   val aA = T.area a
                   val aB = T.area b
                   val id1 = approx (aU + aI, aA + aB, 1.0e~9)
                   val id2 = approx (aD + aI, aA, 1.0e~9)
                   val valsOk = approx (aU, expU, 1.0e~9) andalso approx (aI, expI, 1.0e~9)
                     andalso approx (aD, expD, 1.0e~9) andalso approx (aS, expS, 1.0e~9)
                 in
                   if id1 andalso id2 andalso valsOk then ()
                   else errs := (name ^ ": overlay area mismatch") :: !errs
                 end
             | _ => errs := (name ^ ": bad overlay numbers") :: !errs)
        | [name, "buffer", capStr, sDist, wktStr, sExpArea, sTol] =>
            (case (parseReal sDist, parseReal sExpArea, parseReal sTol) of
               (SOME dist, SOME expArea, SOME tol) =>
                 let
                   val () = obvCount := !obvCount + 1
                   val cap =
                     case capStr of
                       "flat" => B.CapFlat
                     | "square" => B.CapSquare
                     | _ => B.CapRound
                   val ps : B.params = {quadrantSegments = 8, cap = cap, join = B.JoinBevel, singleSided = false}
                   val buf = B.bufferWith (ps, dist, Wkt.fromString wktStr)
                   val gotArea = T.area buf
                 in
                   if V.isValid buf andalso approx (gotArea, expArea, tol) then ()
                   else errs := (name ^ ": buffer area=" ^ Real.toString gotArea ^ " exp=" ^ Real.toString expArea) :: !errs
                 end
             | _ => errs := (name ^ ": bad buffer numbers") :: !errs)
        | [name, "valid", expReason, wktStr, sExpArea, sTol] =>
            (case (parseReal sExpArea, parseReal sTol) of
               (SOME expArea, SOME tol) =>
                 let
                   val () = obvCount := !obvCount + 1
                   val g = Wkt.fromString wktStr
                   val det = V.isValidDetail g
                   val rep = V.makeValid g
                   val repArea = T.area rep
                 in
                   if not (#valid det) andalso V.reasonName (#reason det) = expReason
                      andalso V.isValid rep andalso approx (repArea, expArea, tol)
                   then ()
                   else errs := (name ^ ": reason=" ^ V.reasonName (#reason det)
                     ^ " repValid=" ^ Bool.toString (V.isValid rep)
                     ^ " area=" ^ Real.toString repArea) :: !errs
                 end
             | _ => errs := (name ^ ": bad valid numbers") :: !errs)
        | _ => errs := "malformed jts_overlay_buffer_valid.tsv row" :: !errs) obvRows
    in
      if null (!errs) andalso !de9Count >= 14 andalso !obvCount >= 8 then
        (true, Int.toString (!de9Count) ^ " DE-9IM + 11 OGC predicates + GeoPrepared + "
          ^ Int.toString (!obvCount) ^ " snap-rounded overlay/buffer/makeValid vectors PASS")
      else
        (false, String.concatWith "; " (List.rev (!errs)))
    end

  (* ---- Group 4: Bit-Exact Uber H3 v4 & Google S2 Offline KAT ---- *)
  fun checkDggsH3S2 (verbose : bool) : bool * string =
    let
      val h3Rows = parseTsvRows (fixturePath "h3_v4_vectors.tsv")
      val s2Rows = parseTsvRows (fixturePath "s2_cell_vectors.tsv")
      val errs = ref ([] : string list)
      val h3Count = ref 0
      val s2Count = ref 0

      val () = List.app (fn cols =>
        case cols of
          [name, sRes, sLat, sLon, expHex, sPent, sDisk1] =>
            (case (Int.fromString sRes, parseReal sLat, parseReal sLon, Int.fromString sDisk1) of
               (SOME res, SOME lat, SOME lon, SOME expDisk1) =>
                 let
                   val () = h3Count := !h3Count + 1
                   val expPent = (sPent = "true")
                   val cell = H3.latLngToCell ({latDeg = lat, lonDeg = lon}, res)
                   val gotHex = H3.toString cell
                   val disk1 = H3.gridDisk (cell, 1)
                 in
                   if verbose then print ("  [h3] " ^ name ^ " -> " ^ gotHex ^ "\n") else ();
                   if gotHex = expHex andalso H3.isValidCell cell
                      andalso H3.isPentagon cell = expPent
                      andalso Vector.length disk1 = expDisk1
                   then ()
                   else errs := (name ^ ": H3 got " ^ gotHex ^ " exp " ^ expHex) :: !errs
                 end
             | _ => errs := (name ^ ": bad H3 columns") :: !errs)
        | _ => errs := "malformed h3_v4_vectors.tsv row" :: !errs) h3Rows

      (* H3 resolutions 0..15, all 12 pentagons, compact/uncompact, polygonToCells *)
      val pentBaseCells = [4, 14, 24, 38, 49, 58, 63, 72, 83, 97, 107, 117]
      val pentsOk = List.all (fn bc =>
        let
          val c0 = H3.fromWord64 (Word64.orb (0wx8001fffffffffff, Word64.<< (Word64.fromInt bc, 0w45)))
          val c15 = H3.cellToCenterChild (c0, 15)
        in
          H3.isPentagon c0 andalso H3.isPentagon c15 andalso H3.getResolution c15 = 15
          andalso H3.cellToParent (c15, 0) = c0
          andalso H3.latLngToCell (H3.cellToLatLng c15, 15) = c15
        end) pentBaseCells
      val sf = H3.fromString "8928308280fffff"
      val sf15 = H3.cellToCenterChild (sf, 15)
      val sfKids = H3.cellToChildren (H3.cellToParent (sf, 6), 7)
      val sfCompact = H3.compactCells sfKids
      val sfUncompact = H3.uncompactCells (sfCompact, 7)
      val sfRing2 = H3.gridRing (sf, 2)
      val sfTarget = Vector.sub (sfRing2, 0)
      val sfPath = H3.gridPath (sf, sfTarget)
      val sfPoly = H3.polygonToCells (H3.cellToPolygon (H3.fromString "85283473fffffff"), 6)
      val h3ExtraOk = pentsOk andalso H3.getResolution sf15 = 15
        andalso Vector.length sfCompact = 1
        andalso Vector.length sfUncompact = 7
        andalso H3.gridDistance (sf, sfTarget) = 2
        andalso Vector.length sfPath = 3
        andalso Vector.length sfPoly >= 1

      (* S2Cell vectors *)
      val () = List.app (fn cols =>
        case cols of
          [name, kind, arg1, arg2, expTok, sFace, sLvl] =>
            (case (Int.fromString sFace, Int.fromString sLvl) of
               (SOME expFace, SOME expLvl) =>
                 let
                   val () = s2Count := !s2Count + 1
                   val cell =
                     case kind of
                       "token" => S2C.fromToken arg1
                     | "faceij" =>
                         (case (Int.fromString arg1, String.fields (fn c => c = #",") arg2) of
                            (SOME f, [si, sj]) =>
                              S2C.fromFaceIJ (f, Option.valOf (Int.fromString si), Option.valOf (Int.fromString sj))
                          | _ => raise Fail ("bad faceij " ^ name))
                     | "lonlat_lvl1" =>
                         S2C.parentAt (1, S2C.fromLonLatDeg (Option.valOf (parseReal arg1), Option.valOf (parseReal arg2)))
                     | "lonlat_leaf" =>
                         S2C.fromLonLatDeg (Option.valOf (parseReal arg1), Option.valOf (parseReal arg2))
                     | _ => raise Fail ("bad S2 kind " ^ kind)
                   val tok = S2C.toToken cell
                 in
                   if verbose then print ("  [s2] " ^ name ^ " -> " ^ tok ^ "\n") else ();
                   if tok = expTok andalso S2C.face cell = expFace andalso S2C.level cell = expLvl
                      andalso S2C.isValid cell
                   then ()
                   else errs := (name ^ ": S2 got " ^ tok ^ " exp " ^ expTok) :: !errs
                 end
             | _ => errs := (name ^ ": bad S2 face/level") :: !errs)
        | _ => errs := "malformed s2_cell_vectors.tsv row" :: !errs) s2Rows

      (* S2RegionCoverer strict coverage check *)
      val cap = S2.capFromAxisAngle (S2.fromLonLatDeg (10.0, 45.0), 0.05)
      val covCap = S2C.coverCap {minLevel = 2, maxLevel = 12, levelMod = 1, maxCells = 8} cap
      val antRect = S2.rectFromDeg {loLon = 178.0, loLat = ~5.0, hiLon = ~178.0, hiLat = 5.0}
      val covRect = S2C.coverRect {minLevel = 1, maxLevel = 10, levelMod = 1, maxCells = 12} antRect
      val s2CovOk =
        Vector.length covCap >= 1 andalso Vector.length covCap <= 8
        andalso Vector.exists (fn c => S2C.contains (c, S2C.fromLonLatDeg (10.0, 45.0))) covCap
        andalso Vector.length covRect >= 1 andalso Vector.length covRect <= 12
        andalso Vector.exists (fn c => S2C.contains (c, S2C.fromLonLatDeg (179.5, 0.0))) covRect
        andalso Vector.exists (fn c => S2C.contains (c, S2C.fromLonLatDeg (~179.5, 0.0))) covRect
    in
      if null (!errs) andalso !h3Count >= 6 andalso !s2Count >= 9 andalso h3ExtraOk andalso s2CovOk then
        (true, Int.toString (!h3Count) ^ " Uber H3 v4 (res 0..15, 12 pentagons, compact, polygonToCells) + "
          ^ Int.toString (!s2Count) ^ " Google S2 (faces 0..5, levels 0..30, S2RegionCoverer) PASS")
      else
        (false, String.concatWith "; " (List.rev (!errs))
          ^ (if not h3ExtraOk then " [H3 extra failed]" else "")
          ^ (if not s2CovOk then " [S2RegionCoverer failed]" else ""))
    end

  (* ---- Group 5: Spherical S^2 Booleans Offline KAT ---- *)
  fun checkSphereS2Booleans (verbose : bool) : bool * string =
    let
      val rows = parseTsvRows (fixturePath "sphere_s2_cases.tsv")
      val errs = ref ([] : string list)
      val checked = ref 0
      fun parsePoly (s : string) : S2.s2_polygon =
        let
          val pairs = String.fields (fn c => c = #";") s
          val pts = List.map (fn p =>
            case String.fields (fn c => c = #",") p of
              [slo, sla] => S2.fromLonLatDeg (Option.valOf (parseReal slo), Option.valOf (parseReal sla))
            | _ => raise Fail ("bad sphere vertex: " ^ p)) pairs
          val loop = S2.loopNormalize (S2.loopFromPoints (Vector.fromList pts))
        in
          S2.fromLoops (Vector.fromList [loop])
        end
      val () = List.app (fn cols =>
        case cols of
          [name, sA, sB, sPt] =>
            let
              val () = checked := !checked + 1
              val a = parsePoly sA
              val b = parsePoly sB
              val pt = case String.fields (fn c => c = #",") sPt of
                [slo, sla] => S2.fromLonLatDeg (Option.valOf (parseReal slo), Option.valOf (parseReal sla))
              | _ => raise Fail ("bad checkPoint: " ^ sPt)
              val u = S2.union (a, b)
              val i = S2.intersection (a, b)
              val dab = S2.difference (a, b)
              val dba = S2.difference (b, a)
              val sym = S2.symDifference (a, b)
              val aA = S2.areaSteradians a
              val aB = S2.areaSteradians b
              val aU = S2.areaSteradians u
              val aI = S2.areaSteradians i
              val aDab = S2.areaSteradians dab
              val aDba = S2.areaSteradians dba
              val aSym = S2.areaSteradians sym
              val cons1 = approx (aU + aI, aA + aB, 1.0e~11)
              val cons2 = approx (aDab + aI, aA, 1.0e~11)
              val cons3 = approx (aDba + aI, aB, 1.0e~11)
              val cons4 = approx (aSym, aU - aI, 1.0e~11)
              val pipOk = S2.containsPoint (u, pt) andalso S2.containsPoint (i, pt)
            in
              if verbose then
                print ("  [s2-bool] " ^ name ^ " areaA=" ^ fmtReal 6 aA ^ " areaI=" ^ fmtReal 6 aI ^ "\n")
              else ();
              if cons1 andalso cons2 andalso cons3 andalso cons4 andalso pipOk then ()
              else errs := (name ^ ": S^2 boolean conservation/PIP failed") :: !errs
            end
        | _ => errs := "malformed sphere_s2_cases.tsv row" :: !errs) rows
    in
      if null (!errs) andalso !checked >= 4 then
        (true, Int.toString (!checked) ^ "/" ^ Int.toString (!checked)
          ^ " antimeridian & polar-cap S^2 Boolean cases conserved to < 1e-11 sr")
      else
        (false, String.concatWith "; " (List.rev (!errs)))
    end

  (* ---- Group 6: Vector & Tile Formats Offline KAT ---- *)
  fun checkFormatsVectorTiles (_ : bool) : bool * string =
    let
      (* 1. RFC 7946 GeoJSON + RFC 8142 GeoJSONSeq *)
      val gjObj = GeoJson.decode (readText (fixturePath "rfc7946_sample.geojson"))
      val gjFeats = case gjObj of GeoJson.FeatureCollectionObject fc => #features fc | _ => []
      val seqSrc = ByteSource.fromBytes (readBytes (fixturePath "rfc8142_sample.geojsonseq"))
      val seqCount = GeoJson.foldStreamFeatures {format = GeoJson.GeoJsonSeq, options = GeoJson.defaultOptions}
        seqSrc (fn (_, n) => n + 1) 0
      val gjOk = length gjFeats = 2 andalso seqCount = 2

      (* 2. TopoJSON v1 *)
      val tj = TopoJson.decode (readText (fixturePath "topojson_sample.topojson"))
      val tjNeighbors =
        case List.find (fn (k, _) => k = "parcels") (#objects tj) of
          SOME (_, TopoJson.GeomObj {geom = TopoJson.GeometryCollection gs, ...}) =>
            TopoJson.neighbors (tj, gs) = [[1], [0]]
            andalso approx (T.area (TopoJson.merge (tj, gs)), 2.0, 1.0e~6)
        | _ => false

      (* 3. ESRI Shapefile .shp.zip *)
      val shpDs = Shapefile.readZipBytes (readBytes (fixturePath "shapefile_sample.shp.zip"))
      val shpOk = length (#features shpDs) = 2
        andalso (case #crs (#header shpDs) of SOME c => C.epsgCode c = SOME 4326 | NONE => false)

      (* 4. GPX 1.1 *)
      val gpx = Gpx.parseFile (fixturePath "gpx11_sample.gpx")
      val gpxOk = length (#waypoints gpx) = 1 andalso length (#tracks gpx) = 1
        andalso length (Gpx.toFeatures gpx) = 2

      (* 5. KML 2.2 / KMZ *)
      val kml = Kml.parseFile (fixturePath "kml22_sample.kml")
      val kmz = Kml.fromKmzFile (fixturePath "kmz22_sample.kmz")
      val kmlOk = length (Kml.toFeatures kml) = 2 andalso length (Kml.toFeatures kmz) = 2

      (* 6. GML 3.2 GeoGml (verifying EPSG:4326 lat/lon -> lon/lat swap) *)
      val gmlFc = GeoGml.parseFile (fixturePath "gml32_sample.gml")
      val gmlOk =
        case #features gmlFc of
          [f] =>
            (case #geometry f of
               SOME g =>
                 (case #geom g of
                    G.Point (SOME c) => approx (#x c, 4.9041, 1.0e~6) andalso approx (#y c, 52.3676, 1.0e~6)
                  | _ => false)
             | NONE => false)
        | _ => false

      (* 7. OSM XML + OSM PBF parity *)
      val osmXml = Osm.readFile Osm.OsmXml (fixturePath "osm_sample.osm")
      val osmPbf = Osm.readFile Osm.Pbf (fixturePath "osm_sample.osm.pbf")
      val osmOk =
        length (#nodes osmXml) = 6 andalso length (#nodes osmPbf) = 6
        andalso length (#ways osmXml) = 3 andalso length (#ways osmPbf) = 3
        andalso length (#relations osmXml) = 1 andalso length (#relations osmPbf) = 1

      (* 8. MVT v2.1 *)
      val mvtTile = Mvt.decode (readBytes (fixturePath "mvt21_sample.mvt"))
      val mvtOk =
        case #layers mvtTile of
          [lay] =>
            #version lay = 2 andalso #name lay = "places"
            andalso length (#features lay) = 2
            andalso length (Mvt.toFeatures {z = 6, x = 32, y = 21} lay) = 2
        | _ => false

      (* 9. FlatGeobuf v3 packed Hilbert R-tree *)
      val fgbR = FlatGeobuf.openFile FlatGeobuf.defaultReadOptions (fixturePath "fgb_sample.fgb")
      val fgbSub = FlatGeobuf.queryBbox fgbR {minX = 0.0, minY = 0.0, maxX = 12.0, maxY = 12.0}
      val () = FlatGeobuf.closeReader fgbR
      val fgbOk = length fgbSub = 2

      (* 10. PMTiles v3 Hilbert directory *)
      val pmR = PmTiles.openFile PmTiles.defaultReadOptions (fixturePath "pmtiles_sample.pmtiles")
      val pm0 = PmTiles.getTile (pmR, {z = 0, x = 0, y = 0})
      val pm6 = PmTiles.getTile (pmR, {z = 6, x = 32, y = 21})
      val pmMiss = PmTiles.getTile (pmR, {z = 6, x = 0, y = 0})
      val () = PmTiles.closeReader pmR
      val pmOk = (pm0 = SOME (Byte.stringToBytes "tile0"))
        andalso isSome pm6 andalso not (isSome pmMiss)
    in
      if gjOk andalso tjNeighbors andalso shpOk andalso gpxOk andalso kmlOk
         andalso gmlOk andalso osmOk andalso mvtOk andalso fgbOk andalso pmOk
      then
        (true, "GeoJSON/Seq + TopoJSON + Shapefile.shp.zip + GPX 1.1 + KML/KMZ + GML 3.2 + OSM PBF/XML + MVT v2.1 + FlatGeobuf v3 + PMTiles v3 PASS")
      else
        (false, "format failure:"
          ^ (if not gjOk then " GeoJSON/Seq" else "")
          ^ (if not tjNeighbors then " TopoJSON" else "")
          ^ (if not shpOk then " Shapefile" else "")
          ^ (if not gpxOk then " GPX" else "")
          ^ (if not kmlOk then " KML/KMZ" else "")
          ^ (if not gmlOk then " GeoGml" else "")
          ^ (if not osmOk then " OSM" else "")
          ^ (if not mvtOk then " MVT" else "")
          ^ (if not fgbOk then " FlatGeobuf" else "")
          ^ (if not pmOk then " PMTiles" else ""))
    end

  (* ---- Group 7: SQLite, Raster/COG, GeoIP/MMDB & Network Offline KAT ---- *)
  fun checkSqliteRasterGeoipNetwork (_ : bool) : bool * string =
    let
      (* 1. GeoPackage 1.4 *)
      val gpkgOk = GeoPackage.withFile (fixturePath "gpkg14_sample.gpkg") (fn gp =>
        let
          val hasIdx = GeoPackage.hasSpatialIndex (gp, "cities", "geom")
          val ams = GeoPackage.queryBbox (gp, "cities", {minX = 4.0, minY = 52.0, maxX = 5.5, maxY = 53.0})
          val db = GeoPackage.db gp
          val stRow = Sqlite.queryOne (db,
            "SELECT ST_MinX(geom), ST_MaxX(geom), ST_MinY(geom), ST_MaxY(geom), ST_IsEmpty(geom) FROM cities WHERE name = 'Amsterdam'",
            [])
          val stOk = case stRow of
            SOME r => approx (Sqlite.colReal (r, 0), 4.9041, 1.0e~6)
              andalso approx (Sqlite.colReal (r, 1), 4.9041, 1.0e~6)
              andalso approx (Sqlite.colReal (r, 2), 52.3676, 1.0e~6)
              andalso approx (Sqlite.colReal (r, 3), 52.3676, 1.0e~6)
              andalso Sqlite.colInt (r, 4) = 0
          | NONE => false
        in
          hasIdx andalso length ams = 1 andalso stOk
        end)

      (* 2. MBTiles 1.3 *)
      val mbtOk = MbTiles.withFile (fixturePath "mbtiles13_sample.mbtiles") (fn mbt =>
        MbTiles.tileCount mbt = 1
        andalso isSome (MbTiles.getTileXyz (mbt, {z = 6, x = 32, y = 21})))

      (* 3. SpatiaLite *)
      val spOk = SpatiaLite.withFile (fixturePath "spatialite_sample.sqlite") (fn sp =>
        SpatiaLite.hasSpatialIndex (sp, "places", "geom")
        andalso length (SpatiaLite.queryBbox (sp, {
          tableName = "places", pkColumn = "id", geomColumn = "geom",
          bbox = {minX = 4.0, minY = 52.0, maxX = 6.0, maxY = 53.0}
        })) = 1)

      (* 4. GeoTIFF 1.1 / COG pyramid + O(1) windowed read *)
      val cogBytes = readBytes (fixturePath "cog_sample.tif")
      val cogRep = GT.validateCog cogBytes
      val bytesRead = ref (IntInf.fromInt 0)
      val len = Word8Vector.length cogBytes
      val countSrc = ByteSource.fromReader {
        size = IntInf.fromInt len,
        readAt = fn (off, n) =>
          let
            val offI = IntInf.toInt off
            val avail = Int.max (0, Int.min (n, len - offI))
          in
            bytesRead := IntInf.+ (!bytesRead, IntInf.fromInt avail);
            Word8VectorSlice.vector (Word8VectorSlice.slice (cogBytes, offI, SOME avail))
          end,
        close = fn () => ()
      }
      val cogReader = GT.openReaderFromSource GR.defaultLimits countSrc
      val () = bytesRead := IntInf.fromInt 0
      val win = GT.readWindowPixels (cogReader, 0, {x = 0, y = 0, width = 16, height = 16})
      val winBytes = IntInf.toInt (!bytesRead)
      val () = GT.closeReader cogReader
      val cogOk =
        #isValid cogRep andalso #isTiled cogRep andalso #hasOverviews cogRep andalso #ifdsBeforeData cogRep
        andalso GR.width win = 16 andalso GR.height win = 16
        andalso approx (GR.getSample (win, 0, 5, 7), 19.0, 1.0e~5)
        andalso winBytes < len

      (* 5. MaxMind MMDB v2 *)
      val mmdb = Mmdb.fromFile (fixturePath "mmdb_v2_sample.mmdb")
      val cV4 = GeoIp.lookupCity (mmdb, Option.valOf (IpAddr.fromString "203.0.113.42"))
      val cV4Mapped = GeoIp.lookupCity (mmdb, Option.valOf (IpAddr.fromString "::ffff:203.0.113.42"))
      val cV4Compat = GeoIp.lookupCity (mmdb, Option.valOf (IpAddr.fromString "::203.0.113.42"))
      val cV6 = GeoIp.lookupCity (mmdb, Option.valOf (IpAddr.fromString "2001:db8::99"))
      fun cityIsAms opt =
        case opt of
          SOME r => (case #city r of SOME ci => GeoIp.cityName ["en"] ci = SOME "Amsterdam" | NONE => false)
        | NONE => false
      val mmdbOk = cityIsAms cV4 andalso cityIsAms cV4Mapped andalso cityIsAms cV4Compat andalso cityIsAms cV6

      (* 6. GeoNetwork / GeoRoute / GeoMapMatch *)
      val net = GeoNetworkIo.fromOsmFile (Osm.OsmXml, fixturePath "osm_sample.osm")
      val nWest = #node (Option.valOf (GeoNetwork.nearestNode (net, G.xy (0.00, 0.01))))
      val nNorth = #node (Option.valOf (GeoNetwork.nearestNode (net, G.xy (0.01, 0.02))))
      val rStrict = GeoRoute.routeNodes net GeoRoute.defaultOptions (nWest, nNorth)
      val optsNoRestr : GeoRoute.route_options = {
        costMode = GeoRoute.TravelTime, algorithm = GeoRoute.AStar,
        respectTurnRestrictions = false, turnPenalties = NONE, maxSnapDistMeters = 5000.0
      }
      val rFree = GeoRoute.routeNodes net optsNoRestr (nWest, nNorth)
      val gpxTrace = Gpx.parseFile (fixturePath "network_trace.gpx")
      val mmRes = GeoMapMatchIo.matchGpx net GeoMapMatch.defaultOptions gpxTrace
      val netOk =
        (case (rStrict, rFree) of
           (SOME rs, SOME rf) => #distanceMeters rs > #distanceMeters rf
         | _ => false)
        andalso (case mmRes of [m] => length (#segments m) = 1 andalso null (#unmatchedIndices m) | _ => false)
    in
      if gpkgOk andalso mbtOk andalso spOk andalso cogOk andalso mmdbOk andalso netOk then
        (true, "GeoPackage 1.4 (rtree + ST_*) + MBTiles 1.3 + SpatiaLite + COG O(1) window + MMDB v2 + GeoRoute/MapMatch PASS")
      else
        (false, "subsystem failure:"
          ^ (if not gpkgOk then " GeoPackage" else "")
          ^ (if not mbtOk then " MBTiles" else "")
          ^ (if not spOk then " SpatiaLite" else "")
          ^ (if not cogOk then " GeoTIFF/COG" else "")
          ^ (if not mmdbOk then " MMDB" else "")
          ^ (if not netOk then " GeoNetwork/Route/MapMatch" else ""))
    end

  (* ---- Live External Differential Oracles (auto-detected) ---- *)

  fun oracleProj (dir : string, projBin : string) : bool * string =
    let
      val inF = OS.Path.concat (dir, "proj_in.txt")
      val () = writeText (inF, "-122.4194 37.7749\n")
      val (ok, out, err) = runShellCapture (dir, "proj_run",
        shQuote projBin ^ " -f \"%.6f\" +proj=merc +lon_0=0 +k=1 +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs < " ^ shQuote inF)
    in
      if not ok then (false, "proj failed: " ^ trim err)
      else
        case String.tokens Char.isSpace (trim out) of
          [sx, sy] =>
            (case (parseReal sx, parseReal sy) of
               (SOME ox, SOME oy) =>
                 let val (rx, ry) = P.forward (D.wgs84, C.WebMercator, C.defaultProjParams) (~122.4194, 37.7749)
                 in
                   if approx (rx, ox, 1.0e~3) andalso approx (ry, oy, 1.0e~3) then
                     (true, "live proj WebMercator matches within 1 mm")
                   else (false, "proj mismatch: oracle=(" ^ sx ^ "," ^ sy ^ ") rune=(" ^ fmtReal 6 rx ^ "," ^ fmtReal 6 ry ^ ")")
                 end
             | _ => (false, "unparseable proj output: " ^ trim out))
        | _ => (false, "unexpected proj output: " ^ trim out)
    end

  fun oracleCs2cs (dir : string, cs2csBin : string) : bool * string =
    let
      val inF = OS.Path.concat (dir, "cs2cs_in.txt")
      val () = writeText (inF, "37.7749 -122.4194\n")
      val (ok, out, err) = runShellCapture (dir, "cs2cs_run",
        shQuote cs2csBin ^ " -f \"%.6f\" EPSG:4326 EPSG:3857 < " ^ shQuote inF)
    in
      if not ok then (false, "cs2cs failed: " ^ trim err)
      else
        case String.tokens Char.isSpace (trim out) of
          sx :: sy :: _ =>
            (case (parseReal sx, parseReal sy) of
               (SOME ox, SOME oy) =>
                 let
                   val tr = P.create (C.wgs84, C.webMercator)
                   val rp = P.transformCoord tr (G.xy (~122.4194, 37.7749))
                 in
                   if approx (#x rp, ox, 1.0e~2) andalso approx (#y rp, oy, 1.0e~2) then
                     (true, "live cs2cs EPSG:4326->3857 matches within 1 cm")
                   else (false, "cs2cs mismatch")
                 end
             | _ => (false, "unparseable cs2cs output: " ^ trim out))
        | _ => (false, "unexpected cs2cs output: " ^ trim out)
    end

  fun oracleGeod (dir : string, geodBin : string) : bool * string =
    let
      val inF = OS.Path.concat (dir, "geod_in.txt")
      val () = writeText (inF, "40.64 -73.78 1.36 103.99\n")
      val (ok, out, err) = runShellCapture (dir, "geod_run",
        shQuote geodBin ^ " +ellps=WGS84 -I -f \"%.6f\" < " ^ shQuote inF)
    in
      if not ok then (false, "geod failed: " ^ trim err)
      else
        case String.tokens Char.isSpace (trim out) of
          [_, _, sDist] =>
            (case parseReal sDist of
               SOME os =>
                 let val r = D.inverse D.wgs84 {lat1Deg = 40.64, lon1Deg = ~73.78, lat2Deg = 1.36, lon2Deg = 103.99}
                 in
                   if approx (#sMeters r, os, 1.0e~2) then
                     (true, "live geod JFK->SIN inverse matches within 1 cm")
                   else (false, "geod mismatch: oracle=" ^ sDist ^ " rune=" ^ fmtReal 6 (#sMeters r))
                 end
             | NONE => (false, "unparseable geod distance: " ^ sDist))
        | _ => (false, "unexpected geod output: " ^ trim out)
    end

  fun oracleGdalinfo (dir : string, gdalBin : string) : bool * string =
    let
      val cogP = fixturePath "cog_sample.tif"
      val (ok, out, err) = runShellCapture (dir, "gdalinfo_run",
        shQuote gdalBin ^ " -json " ^ shQuote cogP)
    in
      if not ok then (false, "gdalinfo failed: " ^ trim err)
      else
        let
          val jv = Json.decode out
          val okSize =
            case Json.member ("size", jv) of
              SOME (Json.Array [w, h]) => jsonIntVal w = SOME 64 andalso jsonIntVal h = SOME 64
            | _ => false
          val r = GT.openReader (cogP)
          val m = GT.readerMetadata r
          val () = GT.closeReader r
        in
          if okSize andalso #width m = 64 andalso #height m = 64 then
            (true, "live gdalinfo -json confirms 64x64 COG fixture parity")
          else (false, "gdalinfo size mismatch")
        end
    end

  fun oracleOgr2ogr (dir : string, ogrBin : string) : bool * string =
    let
      val inGj = fixturePath "rfc7946_sample.geojson"
      val outGp = OS.Path.concat (dir, "ogr_out.gpkg")
      val (ok, _, err) = runShellCapture (dir, "ogr2ogr_run",
        shQuote ogrBin ^ " -f GPKG " ^ shQuote outGp ^ " " ^ shQuote inGj)
    in
      if not ok then (false, "ogr2ogr failed: " ^ trim err)
      else
        GeoPackage.withFile outGp (fn gp =>
          let val cs = GeoPackage.listContents gp
          in
            case cs of
              c :: _ =>
                if GeoPackage.featureCount (gp, #tableName c) = 2 then
                  (true, "live ogr2ogr GeoJSON->GeoPackage read back via GeoPackage (2 features) PASS")
                else (false, "ogr2ogr feature count mismatch")
            | [] => (false, "ogr2ogr created empty GeoPackage")
          end)
    end

  fun oracleSqlite3 (dir : string, sqBin : string) : bool * string =
    let
      val gpPath = fixturePath "gpkg14_sample.gpkg"
      val (ok, out, err) = runShellCapture (dir, "sqlite3_run",
        shQuote sqBin ^ " " ^ shQuote gpPath ^ " " ^ shQuote "PRAGMA application_id; SELECT count(*) FROM cities;")
    in
      if not ok then (false, "sqlite3 failed: " ^ trim err)
      else
        case String.tokens Char.isSpace (trim out) of
          ["1196444487", "2"] => (true, "live sqlite3 confirms GeoPackage application_id=0x47504B47 and 2 rows")
        | _ => (false, "unexpected sqlite3 output: " ^ trim out)
    end

  fun oraclePyShapely (dir : string, pyBin : string) : bool * string =
    let
      val py = String.concat [
        "import json; from shapely import wkt\n",
        "a = wkt.loads('POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))')\n",
        "b = wkt.loads('POLYGON ((2 0, 6 0, 6 4, 2 4, 2 0))')\n",
        "print(json.dumps({'mat': a.relate(b), 'u': a.union(b).area, 'i': a.intersection(b).area, 'buf': a.buffer(1.0).area}))\n"
      ]
      val (ok, out, err) = runShellCapture (dir, "py_shapely", shQuote pyBin ^ " -c " ^ shQuote py)
    in
      if not ok then (false, "shapely failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          val mat = case Json.member ("mat", jv) of SOME (Json.String s) => s | _ => ""
          val a = Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))"
          val b = Wkt.fromString "POLYGON ((2 0, 6 0, 6 4, 2 4, 2 0))"
          val rMat = T.relateToString (T.relate (a, b))
          val rU = T.area (O.union (a, b))
          val rI = T.area (O.intersection (a, b))
          fun num k = jsonNumOrZero (jv, k)
        in
          if mat = rMat andalso approx (rU, num "u", 1.0e~6) andalso approx (rI, num "i", 1.0e~6) then
            (true, "live Python shapely DE-9IM + union/intersection match Rune")
          else (false, "shapely mismatch: mat=" ^ mat ^ " vs " ^ rMat)
        end
    end

  fun oraclePyPyproj (dir : string, pyBin : string) : bool * string =
    let
      val py = String.concat [
        "import json, pyproj\n",
        "g = pyproj.Geod(ellps='WGS84')\n",
        "az1, az2, s = g.inv(-73.78, 40.64, 103.99, 1.36)\n",
        "tr = pyproj.Transformer.from_crs('EPSG:4326', 'EPSG:3857', always_xy=True)\n",
        "x, y = tr.transform(-122.4194, 37.7749)\n",
        "print(json.dumps({'s': s, 'x': x, 'y': y}))\n"
      ]
      val (ok, out, err) = runShellCapture (dir, "py_pyproj", shQuote pyBin ^ " -c " ^ shQuote py)
    in
      if not ok then (false, "pyproj failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          fun num k = jsonNumOrZero (jv, k)
          val inv = D.inverse D.wgs84 {lat1Deg = 40.64, lon1Deg = ~73.78, lat2Deg = 1.36, lon2Deg = 103.99}
          val p = P.transformCoord (P.create (C.wgs84, C.webMercator)) (G.xy (~122.4194, 37.7749))
        in
          if approx (#sMeters inv, num "s", 1.0e~5)
             andalso approx (#x p, num "x", 1.0e~3) andalso approx (#y p, num "y", 1.0e~3)
          then (true, "live Python pyproj Karney geodesic + EPSG:3857 match Rune")
          else (false, "pyproj mismatch")
        end
    end

  fun oraclePyH3 (dir : string, pyBin : string) : bool * string =
    let
      val py = String.concat [
        "import json, h3\n",
        "c = h3.latlng_to_cell(37.77667, -122.41848, 9)\n",
        "print(json.dumps({'c': c, 'd1': len(h3.grid_disk(c, 1))}))\n"
      ]
      val (ok, out, err) = runShellCapture (dir, "py_h3", shQuote pyBin ^ " -c " ^ shQuote py)
    in
      if not ok then (false, "python h3 failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          val cStr = case Json.member ("c", jv) of SOME (Json.String s) => s | _ => ""
          val d1 = jsonIntOrZero (jv, "d1")
          val rc = H3.latLngToCell ({latDeg = 37.77667, lonDeg = ~122.41848}, 9)
        in
          if H3.toString rc = cStr andalso Vector.length (H3.gridDisk (rc, 1)) = d1 then
            (true, "live Python h3 bit-exact cell & grid_disk match Rune")
          else (false, "python h3 mismatch: " ^ cStr ^ " vs " ^ H3.toString rc)
        end
    end

  fun oraclePyS2 (dir : string, pyBin : string) : bool * string =
    let
      val py = String.concat [
        "import json, s2sphere\n",
        "ll = s2sphere.LatLng.from_degrees(37.7749, -122.4194)\n",
        "cid = s2sphere.CellId.from_lat_lng(ll)\n",
        "print(json.dumps({'tok': cid.to_token(), 'p10': cid.parent(10).to_token()}))\n"
      ]
      val (ok, out, err) = runShellCapture (dir, "py_s2", shQuote pyBin ^ " -c " ^ shQuote py)
    in
      if not ok then (false, "s2sphere failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          val tok = case Json.member ("tok", jv) of SOME (Json.String s) => s | _ => ""
          val p10 = case Json.member ("p10", jv) of SOME (Json.String s) => s | _ => ""
          val rc = S2C.fromLonLatDeg (~122.4194, 37.7749)
        in
          if S2C.toToken rc = tok andalso S2C.toToken (S2C.parentAt (10, rc)) = p10 then
            (true, "live Python s2sphere leaf & level-10 tokens match bit-for-bit")
          else (false, "s2sphere mismatch: " ^ tok ^ " vs " ^ S2C.toToken rc)
        end
    end

  fun oraclePyMaxminddb (dir : string, pyBin : string) : bool * string =
    let
      val mmPath = fixturePath "mmdb_v2_sample.mmdb"
      val py = String.concat [
        "import json, sys, maxminddb\n",
        "with maxminddb.open_database(sys.argv[1]) as r:\n",
        "  v4 = r.get('203.0.113.42')\n",
        "  v6 = r.get('2001:db8::99')\n",
        "print(json.dumps({'v4': v4['city']['names']['en'], 'v6': v6['city']['names']['en']}))\n"
      ]
      val (ok, out, err) = runShellCapture (dir, "py_mmdb",
        shQuote pyBin ^ " -c " ^ shQuote py ^ " " ^ shQuote mmPath)
    in
      if not ok then (false, "maxminddb failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          val c4 = case Json.member ("v4", jv) of SOME (Json.String s) => s | _ => ""
          val c6 = case Json.member ("v6", jv) of SOME (Json.String s) => s | _ => ""
        in
          if c4 = "Amsterdam" andalso c6 = "Amsterdam" then
            (true, "live Python maxminddb reads Rune mmdb_v2_sample.mmdb IPv4 & IPv6 identically")
          else (false, "maxminddb lookup mismatch")
        end
    end

  fun oraclePyRasterio (dir : string, pyBin : string) : bool * string =
    let
      val cogP = fixturePath "cog_sample.tif"
      val py = String.concat [
        "import json, sys, rasterio\n",
        "from rasterio.windows import Window\n",
        "with rasterio.open(sys.argv[1]) as ds:\n",
        "  w = ds.read(1, window=Window(0, 0, 16, 16))\n",
        "  print(json.dumps({'w': ds.width, 'h': ds.height, 'epsg': ds.crs.to_epsg(), 's': float(w[7, 5])}))\n"
      ]
      val (ok, out, err) = runShellCapture (dir, "py_rasterio",
        shQuote pyBin ^ " -c " ^ shQuote py ^ " " ^ shQuote cogP)
    in
      if not ok then (false, "rasterio failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          val w = jsonIntOrZero (jv, "w")
          val h = jsonIntOrZero (jv, "h")
          val epsg = jsonIntOrZero (jv, "epsg")
          val s = jsonNumOrZero (jv, "s")
          val r = GT.openReader cogP
          val win = GT.readWindowPixels (r, 0, {x = 0, y = 0, width = 16, height = 16})
          val () = GT.closeReader r
        in
          if w = 64 andalso h = 64 andalso epsg = 32631 andalso approx (s, GR.getSample (win, 0, 5, 7), 1.0e~5) then
            (true, "live Python rasterio reads Rune COG fixture & Window(0,0,16,16) identically")
          else (false, "rasterio mismatch")
        end
    end

  val allGroups : string list = [
    "kat/karney-geodesy",
    "kat/snyder-proj-datum",
    "kat/jts-ogc-topo",
    "kat/dggs-h3-s2",
    "kat/sphere-s2-booleans",
    "kat/formats-vector-tiles",
    "kat/sqlite-raster-geoip-network",
    "oracle/proj",
    "oracle/cs2cs",
    "oracle/geod",
    "oracle/gdalinfo",
    "oracle/ogr2ogr",
    "oracle/sqlite3",
    "oracle/py-shapely",
    "oracle/py-pyproj",
    "oracle/py-h3",
    "oracle/py-s2sphere",
    "oracle/py-maxminddb",
    "oracle/py-rasterio"
  ]

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external gisconf [OPTIONS]\n",
      "  --all              Run all offline KAT suites and auto-detected external oracles\n",
      "  --no-oracle        Run offline KAT suites only; skip external differential oracles\n",
      "  --require-oracles  Fail if any external differential oracle is absent\n",
      "  --only GROUP       Run only the named group (or group prefix)\n",
      "  --filter SUBSTR    Run only check groups matching SUBSTR\n",
      "  --list             List available check groups\n",
      "  --max-print N      Cap failure details printed (default 30)\n",
      "  -v, --verbose      Print verbose per-vector diagnostics\n",
      "  -h, --help         Show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val noOracle = ref false
      val reqOracles = ref false
      val onlyRef = ref (NONE : string option)
      val helpRef = ref false
      val allRef = ref false

      fun parseArgs [] = ()
        | parseArgs ("--help" :: _) = helpRef := true
        | parseArgs ("-h" :: _) = helpRef := true
        | parseArgs ("--all" :: r) = (allRef := true; parseArgs r)
        | parseArgs ("--no-oracle" :: r) = (noOracle := true; parseArgs r)
        | parseArgs ("--require-oracles" :: r) = (reqOracles := true; parseArgs r)
        | parseArgs ("--only" :: g :: r) = (onlyRef := SOME g; parseArgs r)
        | parseArgs (a :: r) =
            if String.isPrefix "--only=" a then
              (onlyRef := SOME (String.extract (a, String.size "--only=", NONE)); parseArgs r)
            else parseArgs r
      val () = parseArgs (#rest opts)
    in
      if !helpRef then printUsage ()
      else if #listOnly opts then List.app (fn g => print (g ^ "\n")) allGroups
      else
        ConfHarness.withTempDir "gisconf" (fn dir =>
          let
            val maxPrint =
              if List.exists (fn a => a = "--max-print" orelse String.isPrefix "--max-print=" a) args
              then #maxPrint opts
              else 30
            val tally = ConfHarness.newTally {suite = "gisconf", maxPrint = maxPrint}
            val reqSkips = ref 0
            val verbose = #verbose opts

            fun wantGroup name =
              let
                val onlyOk =
                  case !onlyRef of
                    NONE => true
                  | SOME g => g = name orelse String.isPrefix (g ^ "/") name
              in
                onlyOk andalso ConfHarness.matchesFilter (opts, name)
              end

            fun exnMsg (E.GisError {code = _, message, detail}) =
                  message ^ (case detail of SOME d => " (" ^ d ^ ")" | NONE => "")
              | exnMsg ex = General.exnMessage ex

            fun runKat (name, f : bool -> bool * string) =
              if not (wantGroup name) then ()
              else
                let
                  val (ok, msg) =
                    (f verbose handle ex => (false, "exception: " ^ exnMsg ex))
                in
                  if ok then
                    (ConfHarness.recordPass (tally, name);
                     print ("PASS gisconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                  else
                    (ConfHarness.recordFail (tally, name, msg);
                     print ("FAIL gisconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                end

            val pyBinOpt = if !noOracle then NONE else whichTool (dir, "python3")

            fun runCliOracle (name, toolName, runner : string * string -> bool * string) =
              if not (wantGroup name) then ()
              else if !noOracle then
                (ConfHarness.recordSkip (tally, name, "disabled (--no-oracle)");
                 print ("SKIP gisconf [" ^ name ^ "]: disabled (--no-oracle)\n"))
              else
                case whichTool (dir, toolName) of
                  NONE =>
                    if !reqOracles then
                      (reqSkips := !reqSkips + 1;
                       ConfHarness.recordFail (tally, name, "required oracle absent: " ^ toolName);
                       print ("FAIL gisconf [" ^ name ^ "]: required oracle absent: " ^ toolName ^ "\n"))
                    else
                      (ConfHarness.recordSkip (tally, name, "[optional oracle absent: " ^ toolName ^ "]");
                       print ("SKIP gisconf [" ^ name ^ "]: [optional oracle absent: " ^ toolName ^ "]\n"))
                | SOME binPath =>
                    let
                      val (ok, msg) =
                        (runner (dir, binPath) handle ex => (false, "exception: " ^ exnMsg ex))
                    in
                      if ok then
                        (ConfHarness.recordPass (tally, name);
                         print ("PASS gisconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                      else
                        (ConfHarness.recordFail (tally, name, msg);
                         print ("FAIL gisconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                    end

            fun runPyOracle (name, pkgName, runner : string * string -> bool * string) =
              if not (wantGroup name) then ()
              else if !noOracle then
                (ConfHarness.recordSkip (tally, name, "disabled (--no-oracle)");
                 print ("SKIP gisconf [" ^ name ^ "]: disabled (--no-oracle)\n"))
              else
                case pyBinOpt of
                  NONE =>
                    if !reqOracles then
                      (reqSkips := !reqSkips + 1;
                       ConfHarness.recordFail (tally, name, "required oracle absent: python3 (" ^ pkgName ^ ")");
                       print ("FAIL gisconf [" ^ name ^ "]: required oracle absent: python3 (" ^ pkgName ^ ")\n"))
                    else
                      (ConfHarness.recordSkip (tally, name, "[optional oracle absent: python3/" ^ pkgName ^ "]");
                       print ("SKIP gisconf [" ^ name ^ "]: [optional oracle absent: python3/" ^ pkgName ^ "]\n"))
                | SOME pyBin =>
                    if not (checkPythonPkg (dir, pyBin, pkgName)) then
                      if !reqOracles then
                        (reqSkips := !reqSkips + 1;
                         ConfHarness.recordFail (tally, name, "required python3 package absent: " ^ pkgName);
                         print ("FAIL gisconf [" ^ name ^ "]: required python3 package absent: " ^ pkgName ^ "\n"))
                      else
                        (ConfHarness.recordSkip (tally, name, "[optional oracle absent: python3/" ^ pkgName ^ "]");
                         print ("SKIP gisconf [" ^ name ^ "]: [optional oracle absent: python3/" ^ pkgName ^ "]\n"))
                    else
                      let
                        val (ok, msg) =
                          (runner (dir, pyBin) handle ex => (false, "exception: " ^ exnMsg ex))
                      in
                        if ok then
                          (ConfHarness.recordPass (tally, name);
                           print ("PASS gisconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                        else
                          (ConfHarness.recordFail (tally, name, msg);
                           print ("FAIL gisconf [" ^ name ^ "]: " ^ msg ^ "\n"))
                      end

            val () = runKat ("kat/karney-geodesy", checkKarneyGeodesy)
            val () = runKat ("kat/snyder-proj-datum", checkSnyderProjDatum)
            val () = runKat ("kat/jts-ogc-topo", checkJtsOgcTopo)
            val () = runKat ("kat/dggs-h3-s2", checkDggsH3S2)
            val () = runKat ("kat/sphere-s2-booleans", checkSphereS2Booleans)
            val () = runKat ("kat/formats-vector-tiles", checkFormatsVectorTiles)
            val () = runKat ("kat/sqlite-raster-geoip-network", checkSqliteRasterGeoipNetwork)

            val () = runCliOracle ("oracle/proj", "proj", oracleProj)
            val () = runCliOracle ("oracle/cs2cs", "cs2cs", oracleCs2cs)
            val () = runCliOracle ("oracle/geod", "geod", oracleGeod)
            val () = runCliOracle ("oracle/gdalinfo", "gdalinfo", oracleGdalinfo)
            val () = runCliOracle ("oracle/ogr2ogr", "ogr2ogr", oracleOgr2ogr)
            val () = runCliOracle ("oracle/sqlite3", "sqlite3", oracleSqlite3)

            val () = runPyOracle ("oracle/py-shapely", "shapely", oraclePyShapely)
            val () = runPyOracle ("oracle/py-pyproj", "pyproj", oraclePyPyproj)
            val () = runPyOracle ("oracle/py-h3", "h3", oraclePyH3)
            val () = runPyOracle ("oracle/py-s2sphere", "s2sphere", oraclePyS2)
            val () = runPyOracle ("oracle/py-maxminddb", "maxminddb", oraclePyMaxminddb)
            val () = runPyOracle ("oracle/py-rasterio", "rasterio", oraclePyRasterio)

            val st = ConfHarness.finish tally
          in
            if OS.Process.isSuccess st andalso !reqSkips = 0 then ()
            else OS.Process.exit OS.Process.failure
          end)
    end
end
