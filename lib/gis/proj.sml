(* Pure-SML PROJ engine: 40 forward/inverse map projections, 3/7/14-parameter
   time-dependent Helmert and Molodensky datum transforms, NTv2 `.gsb` binary
   shift-grid evaluation, composable pipelines, and Tissot distortion metrics
   for `lib/gis` (docs/plans/lib/gis.md, M7).

   Implements: PROJ *)
structure Proj :> PROJ =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure D = Geodesy
  structure C = Crs
  structure B = Binary
  structure BF = BinaryFloat
  structure Sp = Special

  fun failDomain msg = E.fail (E.ProjectionDomain, msg)
  fun failDatum msg = E.fail (E.DatumUnsupported, msg)
  fun failFormat msg = E.fail (E.FormatError, msg)
  fun failCrs msg = E.fail (E.InvalidCrs, msg)

  val pi = Math.pi
  val halfPi = 0.5 * pi
  val twoPi = 2.0 * pi
  val degToRad = pi / 180.0
  val radToDeg = 180.0 / pi
  val arcsecToRad = pi / 648000.0
  val radToArcsec = 648000.0 / pi
  val eps12 = 1.0e~12

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun wrapLonRad dlam =
    let
      val d = Real.rem (dlam, twoPi)
    in
      if d > pi then d - twoPi
      else if d <= ~pi then d + twoPi
      else d
    end

  fun wrapLonDeg dlon =
    let
      val d = Real.rem (dlon, 360.0)
    in
      if d > 180.0 then d - 360.0
      else if d <= ~180.0 then d + 360.0
      else d
    end

  fun safeAsin x =
    if Real.abs x <= 1.0 then Math.asin x
    else if Real.abs x <= 1.0 + 1.0e~12 then Math.asin (clamp (~1.0, 1.0, x))
    else failDomain "arcsin argument out of [-1, 1]"

  fun safeAcos x =
    if Real.abs x <= 1.0 then Math.acos x
    else if Real.abs x <= 1.0 + 1.0e~12 then Math.acos (clamp (~1.0, 1.0, x))
    else failDomain "arccos argument out of [-1, 1]"

  fun asinh x =
    let
      val y = Real.abs x
      val r =
        if y >= 1.0e8 then Math.ln y + Math.ln 2.0
        else Sp.log1p (y + (y * y) / (1.0 + Math.sqrt (1.0 + y * y)))
    in
      Real.copySign (r, x)
    end

  fun atanh x =
    if Real.abs x >= 1.0 then failDomain "atanh singularity"
    else 0.5 * (Sp.log1p x - Sp.log1p (~x))

  fun checkFinite2 (a, b, msg) =
    if Real.isFinite a andalso Real.isFinite b then ()
    else failDomain msg

  fun checkLatDeg latDeg =
    if Real.isFinite latDeg andalso Real.abs latDeg <= 90.0 then ()
    else failDomain "latitude out of [-90, 90]"

  (* ---- Ellipsoidal auxiliary functions ---- *)

  fun ellipConsts (ell : D.ellipsoid) =
    let
      val a = #a ell
      val f = D.flattening ell
      val _ =
        if not (Real.isFinite a) orelse a <= 0.0
           orelse not (Real.isFinite f) orelse 1.0 - f <= 0.0
        then failDomain "degenerate ellipsoid"
        else ()
      val e2 = D.eccentricitySq ell
      val e = Math.sqrt e2
      val b = D.semiMinor ell
      val ep2 = D.secondEccentricitySq ell
    in
      {a = a, b = b, f = f, e = e, e2 = e2, ep2 = ep2}
    end

  fun checkParams (params : C.proj_params) =
    let
      val okFinite =
        Real.isFinite (#lat0Deg params) andalso Real.isFinite (#lon0Deg params)
        andalso Real.isFinite (#lat1Deg params) andalso Real.isFinite (#lat2Deg params)
        andalso Real.isFinite (#k0 params) andalso Real.isFinite (#x0 params)
        andalso Real.isFinite (#y0 params) andalso Real.isFinite (#aziDeg params)
        andalso Real.isFinite (#rectifiedGridAngleDeg params)
        andalso Real.isFinite (#heightMeters params)
    in
      if not okFinite then failDomain "non-finite projection parameter"
      else if #k0 params <= 0.0 then failDomain "projection scale factor k0 must be positive"
      else if Real.abs (#lat0Deg params) > 90.0
              orelse Real.abs (#lat1Deg params) > 90.0
              orelse Real.abs (#lat2Deg params) > 90.0
      then failDomain "projection latitude parameter out of [-90, 90]"
      else ()
    end

  (* Meridional distance M(phi) from equator *)
  fun meridionalArc (ell : D.ellipsoid, phi) =
    let
      val e2 = D.eccentricitySq ell
      val e4 = e2 * e2
      val e6 = e4 * e2
      val c0 = 1.0 - e2 / 4.0 - 3.0 * e4 / 64.0 - 5.0 * e6 / 256.0
      val c2 = 3.0 * e2 / 8.0 + 3.0 * e4 / 32.0 + 45.0 * e6 / 1024.0
      val c4 = 15.0 * e4 / 256.0 + 45.0 * e6 / 1024.0
      val c6 = 35.0 * e6 / 3072.0
    in
      #a ell * (c0 * phi - c2 * Math.sin (2.0 * phi) +
                c4 * Math.sin (4.0 * phi) - c6 * Math.sin (6.0 * phi))
    end

  (* Inverse meridional arc M -> phi (footprint latitude) *)
  fun invMeridionalArc (ell : D.ellipsoid, m) =
    let
      val e2 = D.eccentricitySq ell
      val e4 = e2 * e2
      val e6 = e4 * e2
      val c0 = 1.0 - e2 / 4.0 - 3.0 * e4 / 64.0 - 5.0 * e6 / 256.0
      val mu = m / (#a ell * c0)
      val e1 = (1.0 - Math.sqrt (1.0 - e2)) / (1.0 + Math.sqrt (1.0 - e2))
      val e12 = e1 * e1
      val e13 = e12 * e1
      val e14 = e13 * e1
      val j1 = 3.0 * e1 / 2.0 - 27.0 * e13 / 32.0
      val j2 = 21.0 * e12 / 16.0 - 55.0 * e14 / 32.0
      val j3 = 151.0 * e13 / 96.0
      val j4 = 1097.0 * e14 / 512.0
      val phi0 = clamp (~halfPi, halfPi,
        mu + j1 * Math.sin (2.0 * mu) + j2 * Math.sin (4.0 * mu) +
        j3 * Math.sin (6.0 * mu) + j4 * Math.sin (8.0 * mu))
      fun polish (0, phi) = phi
        | polish (k, phi) =
            let
              val sp = Math.sin phi
              val dm = meridionalArc (ell, phi) - m
              val dmdphi = #a ell * (1.0 - e2) / Math.pow (1.0 - e2 * sp * sp, 1.5)
              val phi' = clamp (~halfPi, halfPi, phi - dm / dmdphi)
            in
              polish (k - 1, phi')
            end
    in
      polish (3, phi0)
    end

  (* Conformal t = tan(pi/4 - phi/2) / ((1 - e sin phi)/(1 + e sin phi))^(e/2) *)
  fun tsfn (e, phi) =
    let
      val sinp = Math.sin phi
      val c = e * sinp
      val base = Math.tan (0.5 * (halfPi - phi))
    in
      if Real.== (e, 0.0) then base
      else base / Math.pow ((1.0 - c) / (1.0 + c), 0.5 * e)
    end

  (* Isometric latitude psi = -ln(tsfn) *)
  fun isometricLat (e, phi) =
    let
      val sinp = Math.sin phi
    in
      if Real.abs sinp >= 1.0 - 1.0e~15 then failDomain "isometric latitude singular at pole"
      else atanh sinp - e * atanh (e * sinp)
    end

  (* Inverse isometric latitude psi -> phi via Newton-Raphson *)
  fun invIsometricLat (e, psi) =
    let
      val expPsi = Math.exp psi
      val phi0 = 2.0 * Math.atan expPsi - halfPi
      fun iter (0, phi) = phi
        | iter (k, phi) =
            let
              val sinp = Math.sin phi
              val cosp = Math.cos phi
              val c = e * sinp
              val fval = atanh sinp - e * atanh c - psi
              val df = (1.0 - e * e) / (cosp * (1.0 - c * c))
              val phi' = clamp (~halfPi + 1.0e~14, halfPi - 1.0e~14, phi - fval / df)
            in
              if Real.abs (phi' - phi) < 1.0e~14 then phi'
              else iter (k - 1, phi')
            end
    in
      if Real.== (e, 0.0) then phi0
      else iter (12, phi0)
    end

  (* Inverse tsfn: t -> phi *)
  fun invTsfn (e, t) =
    if t <= 0.0 then halfPi
    else invIsometricLat (e, ~(Math.ln t))

  (* Conformal latitude chi(phi) and inverse phi(chi), safe at poles *)
  fun conformalLat (e, phi) =
    if phi >= halfPi - 1.0e~14 then halfPi
    else if phi <= ~halfPi + 1.0e~14 then ~halfPi
    else 2.0 * Math.atan (Math.exp (isometricLat (e, phi))) - halfPi

  fun invConformalLat (e, chi) =
    if chi >= halfPi - 1.0e~14 then halfPi
    else if chi <= ~halfPi + 1.0e~14 then ~halfPi
    else invIsometricLat (e, atanh (Math.sin chi))

  (* Authalic q(phi) = (1 - e^2) * (sin/(1 - e^2 sin^2) - (1/(2e)) ln((1-e sin)/(1+e sin))) *)
  fun qfn (e, e2, phi) =
    let
      val s = Math.sin phi
    in
      if e < 1.0e~12 then 2.0 * s
      else
        let val es = e * s in
          (1.0 - e2) * (s / (1.0 - es * es) - (0.5 / e) * Math.ln ((1.0 - es) / (1.0 + es)))
        end
    end

  fun invQfn (e, e2, q) =
    let
      val qp = qfn (e, e2, halfPi)
      val sinb = clamp (~1.0, 1.0, q / qp)
      val phi0 = safeAsin sinb
      fun iter (0, phi) = phi
        | iter (k, phi) =
            let
              val s = Math.sin phi
              val c = Math.cos phi
              val om = 1.0 - e2 * s * s
              val dphi = (om * om / (2.0 * c)) *
                (q / (1.0 - e2) - s / om + (0.5 / e) * Math.ln ((1.0 - e * s) / (1.0 + e * s)))
              val phi' = clamp (~halfPi, halfPi, phi + dphi)
            in
              if Real.abs dphi < 1.0e~13 then phi'
              else iter (k - 1, phi')
            end
    in
      if e < 1.0e~12 then safeAsin (0.5 * q)
      else if Real.abs q >= Real.abs qp - 1.0e~12 then Real.copySign (halfPi, q)
      else iter (15, phi0)
    end

  fun mfn (e2, phi) =
    let val s = Math.sin phi in
      Math.cos phi / Math.sqrt (1.0 - e2 * s * s)
    end

  (* ---- Shift Grids and NTv2 .gsb parser ---- *)

  datatype shift_grid = ShiftGrid of {
    name : string,
    lonMinDeg : real,
    latMinDeg : real,
    dLonDeg : real,
    dLatDeg : real,
    cols : int,
    rows : int,
    dLonArcSec : real vector,
    dLatArcSec : real vector,
    subGrids : shift_grid list
  }

  type grid_provider = string -> shift_grid option

  val emptyGridProvider : grid_provider = fn _ => NONE

  fun gridProviderFromList entries name =
    case List.find (fn (k, _) => k = name) entries of
      SOME (_, g) => SOME g
    | NONE => NONE

  fun makeShiftGridWithSubgrids {name, lonMinDeg, latMinDeg, dLonDeg, dLatDeg,
                                 cols, rows, dLonArcSec, dLatArcSec, subGrids} =
    let
      val _ =
        if not (Real.isFinite lonMinDeg andalso Real.isFinite latMinDeg
                andalso Real.isFinite dLonDeg andalso Real.isFinite dLatDeg)
           orelse dLonDeg <= 0.0 orelse dLatDeg <= 0.0
        then failDatum "shift grid origin/step must be finite and positive"
        else ()
      val _ =
        if cols < 2 orelse rows < 2 then failDatum "shift grid must be at least 2x2"
        else ()
      val _ =
        if cols > #maxGridCells L.defaults orelse rows > #maxGridCells L.defaults
           orelse IntInf.> (IntInf.* (IntInf.fromInt cols, IntInf.fromInt rows),
                            IntInf.fromInt (#maxGridCells L.defaults))
        then E.fail (E.LimitExceeded, "shift grid cell count exceeds maxGridCells")
        else ()
      val expected = cols * rows
      val _ =
        if Vector.length dLonArcSec <> expected orelse Vector.length dLatArcSec <> expected
        then failDatum "shift grid vector length does not match cols * rows"
        else ()
      val _ =
        if not (Vector.all Real.isFinite dLonArcSec andalso Vector.all Real.isFinite dLatArcSec)
        then failDatum "non-finite shift value in shift grid"
        else ()
    in
      ShiftGrid {
        name = name,
        lonMinDeg = lonMinDeg,
        latMinDeg = latMinDeg,
        dLonDeg = dLonDeg,
        dLatDeg = dLatDeg,
        cols = cols,
        rows = rows,
        dLonArcSec = dLonArcSec,
        dLatArcSec = dLatArcSec,
        subGrids = subGrids
      }
    end

  fun makeShiftGrid {lonMinDeg, latMinDeg, dLonDeg, dLatDeg, cols, rows, dLonArcSec, dLatArcSec} =
    makeShiftGridWithSubgrids {
      name = "custom",
      lonMinDeg = lonMinDeg, latMinDeg = latMinDeg,
      dLonDeg = dLonDeg, dLatDeg = dLatDeg,
      cols = cols, rows = rows,
      dLonArcSec = dLonArcSec, dLatArcSec = dLatArcSec,
      subGrids = []
    }

  fun shiftGridInfo (ShiftGrid r) = {
    name = #name r,
    lonMinDeg = #lonMinDeg r,
    latMinDeg = #latMinDeg r,
    dLonDeg = #dLonDeg r,
    dLatDeg = #dLatDeg r,
    cols = #cols r,
    rows = #rows r,
    subGridCount = List.length (#subGrids r)
  }

  fun evalSingleGrid (ShiftGrid g) (lonDeg, latDeg) =
    if not (Real.isFinite lonDeg andalso Real.isFinite latDeg) then NONE
    else
    let
      val cols = #cols g
      val rows = #rows g
      val lonMax = #lonMinDeg g + Real.fromInt (cols - 1) * #dLonDeg g
      val latMax = #latMinDeg g + Real.fromInt (rows - 1) * #dLatDeg g
      val eps = 1.0e~10
    in
      if lonDeg < #lonMinDeg g - eps orelse lonDeg > lonMax + eps
         orelse latDeg < #latMinDeg g - eps orelse latDeg > latMax + eps
      then NONE
      else
        let
          val fx = clamp (0.0, Real.fromInt (cols - 1), (lonDeg - #lonMinDeg g) / #dLonDeg g)
          val fy = clamp (0.0, Real.fromInt (rows - 1), (latDeg - #latMinDeg g) / #dLatDeg g)
          val c0 = Int.min (cols - 2, Real.floor fx)
          val r0 = Int.min (rows - 2, Real.floor fy)
          val tx = fx - Real.fromInt c0
          val ty = fy - Real.fromInt r0
          fun interp vec =
            let
              val v00 = Vector.sub (vec, r0 * cols + c0)
              val v10 = Vector.sub (vec, r0 * cols + c0 + 1)
              val v01 = Vector.sub (vec, (r0 + 1) * cols + c0)
              val v11 = Vector.sub (vec, (r0 + 1) * cols + c0 + 1)
              val a = v00 * (1.0 - tx) + v10 * tx
              val b = v01 * (1.0 - tx) + v11 * tx
            in
              a * (1.0 - ty) + b * ty
            end
        in
          SOME (interp (#dLonArcSec g), interp (#dLatArcSec g))
        end
    end

  fun evalShiftGrid (grid as ShiftGrid g) pt =
    let
      fun tryChildren [] = evalSingleGrid grid pt
        | tryChildren (child :: rest) =
            (case evalShiftGrid child pt of
              SOME res => SOME res
            | NONE => tryChildren rest)
    in
      tryChildren (#subGrids g)
    end

  (* NTv2 .gsb parser (supporting LE & BE and hierarchical parent/child sub-grids) *)
  fun parseNtv2Gsb bytes =
    let
      val n = Word8Vector.length bytes
      val _ = L.checkInputBytes (L.defaults, IntInf.fromInt n)
      val _ = if n < 176 then failFormat "NTv2 .gsb file truncated before overview header" else ()
      fun trimAscii8 off =
        let
          val chars = List.tabulate (8, fn i => Char.chr (B.getU8 (bytes, off + i)))
          fun dropNull c = if c = #"\000" then #" " else c
        in
          Ascii.trim (String.implode (List.map dropNull chars))
        end
      val rec0Tag = trimAscii8 0
      val _ = if rec0Tag <> "NUM_OREC" then failFormat "missing NUM_OREC header in NTv2 .gsb" else ()
      val numOrecLe = Int32.toInt (B.getI32LE (bytes, 8))
      val numOrecBe = Int32.toInt (B.getI32BE (bytes, 8))
      val ord =
        if numOrecLe >= 11 andalso numOrecLe <= 64 then B.LittleEndian
        else if numOrecBe >= 11 andalso numOrecBe <= 64 then B.BigEndian
        else failFormat "cannot determine NTv2 .gsb byte order from NUM_OREC"
      fun readInt32 off = Int32.toInt (B.getI32 ord (bytes, off + 8))
      fun readF64 off = BF.getF64 ord (bytes, off + 8)
      fun readF32At off = BF.getF32 ord (bytes, off)
      val numOrec = readInt32 0
      val _ = if numOrec <> 11 then failFormat "unexpected NUM_OREC count in NTv2 .gsb" else ()
      val numSrec = readInt32 16
      val _ = if numSrec <> 11 then failFormat "unexpected NUM_SREC count in NTv2 .gsb" else ()
      val numFile = readInt32 32
      val _ = if numFile < 1 orelse numFile > 4096 then failFormat "invalid NUM_FILE in NTv2 .gsb" else ()
      val gsType = Ascii.toUpper (trimAscii8 56)
      val unitToArcSec =
        if gsType = "SECONDS" orelse gsType = "" then 1.0
        else if gsType = "MINUTES" then 60.0
        else if gsType = "DEGREES" then 3600.0
        else failDatum ("unsupported NTv2 GS_TYPE: " ^ gsType)

      val maxCellsInf = IntInf.fromInt (#maxGridCells L.defaults)

      fun readSubgrid (off, idx, totalCells, seenNames, acc) =
        if idx >= numFile then List.rev acc
        else
          let
            val _ = if off + 176 > n then failFormat "NTv2 subgrid header truncated" else ()
            val subName = trimAscii8 (off + 8)
            val parentName = trimAscii8 (off + 24)
            val _ =
              if subName = "" orelse subName = "NONE" then
                failFormat "invalid NTv2 SUB_NAME"
              else if StringSet.member (seenNames, subName) then
                failFormat "duplicate subgrid name in NTv2 .gsb"
              else ()
            val sLat = readF64 (off + 64) * unitToArcSec
            val nLat = readF64 (off + 80) * unitToArcSec
            val eLongWest = readF64 (off + 96) * unitToArcSec
            val wLongWest = readF64 (off + 112) * unitToArcSec
            val latInc = readF64 (off + 128) * unitToArcSec
            val lonInc = readF64 (off + 144) * unitToArcSec
            val gsCount = readInt32 (off + 160)
            val _ =
              if gsCount < 0 orelse gsCount > #maxGridCells L.defaults
              then E.fail (E.LimitExceeded, "NTv2 subgrid GS_COUNT exceeds maxGridCells")
              else ()
            val totalCells' = IntInf.+ (totalCells, IntInf.fromInt gsCount)
            val _ =
              if IntInf.> (totalCells', maxCellsInf)
              then E.fail (E.LimitExceeded, "NTv2 total cell count exceeds maxGridCells")
              else ()
            val _ =
              if not (Real.isFinite sLat andalso Real.isFinite nLat
                      andalso Real.isFinite eLongWest andalso Real.isFinite wLongWest
                      andalso Real.isFinite latInc andalso Real.isFinite lonInc)
                 orelse latInc <= 0.0 orelse lonInc <= 0.0
              then failFormat "invalid NTv2 subgrid bounds or spacing"
              else ()
            val rowsF = (nLat - sLat) / latInc
            val colsF = (wLongWest - eLongWest) / lonInc
            val _ =
              if not (Real.isFinite rowsF andalso Real.isFinite colsF)
                 orelse rowsF < 1.0 orelse colsF < 1.0
                 orelse rowsF > 1.0e9 orelse colsF > 1.0e9
              then failFormat "invalid NTv2 subgrid dimensions"
              else ()
            val rows = (Real.round rowsF handle Overflow => failFormat "NTv2 rows overflow") + 1
            val cols = (Real.round colsF handle Overflow => failFormat "NTv2 cols overflow") + 1
            val _ =
              if rows < 2 orelse cols < 2
                 orelse IntInf.* (IntInf.fromInt rows, IntInf.fromInt cols) <> IntInf.fromInt gsCount
              then failFormat "NTv2 GS_COUNT disagrees with rows * cols"
              else ()
            val dataOff = off + 176
            val neededBytes = IntInf.* (IntInf.fromInt gsCount, IntInf.fromInt 16)
            val remBytes = IntInf.fromInt (n - dataOff)
            val _ = if IntInf.> (neededBytes, remBytes) then failFormat "NTv2 subgrid data truncated" else ()
            (* NTv2 node (r, c) has c=0 at E_LONG (eastmost) going West; we flip columns to east-positive *)
            val dLonArr = Array.array (gsCount, 0.0)
            val dLatArr = Array.array (gsCount, 0.0)
            fun fillNode i =
              if i >= gsCount then ()
              else
                let
                  val noff = dataOff + i * 16
                  val latSh = readF32At noff * unitToArcSec
                  val lonWestSh = readF32At (noff + 4) * unitToArcSec
                  val _ =
                    if not (Real.isFinite latSh andalso Real.isFinite lonWestSh)
                    then failFormat "non-finite shift value in NTv2 .gsb"
                    else ()
                  val r = i div cols
                  val cWest = i mod cols
                  val cEast = cols - 1 - cWest
                  val dstIdx = r * cols + cEast
                in
                  Array.update (dLatArr, dstIdx, latSh);
                  Array.update (dLonArr, dstIdx, ~lonWestSh);
                  fillNode (i + 1)
                end
            val () = fillNode 0
            val grid = makeShiftGridWithSubgrids {
              name = subName,
              lonMinDeg = ~wLongWest / 3600.0,
              latMinDeg = sLat / 3600.0,
              dLonDeg = lonInc / 3600.0,
              dLatDeg = latInc / 3600.0,
              cols = cols,
              rows = rows,
              dLonArcSec = Array.vector dLonArr,
              dLatArcSec = Array.vector dLatArr,
              subGrids = []
            }
          in
            readSubgrid (dataOff + gsCount * 16, idx + 1, totalCells',
                         StringSet.add (seenNames, subName),
                         (subName, parentName, grid) :: acc)
          end

      val flat = readSubgrid (176, 0, IntInf.fromInt 0, StringSet.empty, [])
      fun attachChildren (depth, visited, pname, ShiftGrid pg) =
        let
          val _ = L.checkDepth (L.defaults, depth)
          fun buildChild (sn, pn, cg) =
            if pn = pname then
              if StringSet.member (visited, sn) then
                failFormat "cyclic subgrid parent chain in NTv2 .gsb"
              else
                SOME (attachChildren (depth + 1, StringSet.add (visited, sn), sn, cg))
            else NONE
          val childPairs = List.mapPartial buildChild flat
          val directChildren = List.map #1 childPairs
          val attachedCount = List.foldl (fn ((_, cnt), acc) => acc + cnt) 1 childPairs
          val tree = ShiftGrid {
            name = #name pg,
            lonMinDeg = #lonMinDeg pg,
            latMinDeg = #latMinDeg pg,
            dLonDeg = #dLonDeg pg,
            dLatDeg = #dLatDeg pg,
            cols = #cols pg,
            rows = #rows pg,
            dLonArcSec = #dLonArcSec pg,
            dLatArcSec = #dLatArcSec pg,
            subGrids = directChildren
          }
        in
          (tree, attachedCount)
        end
      val rootPairs =
        List.mapPartial (fn (sn, pn, g) =>
          if pn = "" orelse pn = "NONE" then
            SOME (attachChildren (1, StringSet.singleton sn, sn, g))
          else NONE) flat
      val totalAttached = List.foldl (fn ((_, cnt), acc) => acc + cnt) 0 rootPairs
      val _ =
        if List.null rootPairs orelse totalAttached <> numFile then
          failFormat "cyclic or orphaned subgrid parent chain in NTv2 .gsb"
        else ()
      val roots = List.map #1 rootPairs
    in
      case roots of
        [root] => root
      | r :: rest =>
          let val ShiftGrid rg = r in
            ShiftGrid {
              name = #name rg, lonMinDeg = #lonMinDeg rg, latMinDeg = #latMinDeg rg,
              dLonDeg = #dLonDeg rg, dLatDeg = #dLatDeg rg,
              cols = #cols rg, rows = #rows rg,
              dLonArcSec = #dLonArcSec rg, dLatArcSec = #dLatArcSec rg,
              subGrids = #subGrids rg @ rest
            }
          end
      | [] => failFormat "no subgrids in NTv2 .gsb"
    end

  (* ---- Robinson cubic spline table ---- *)

  local
    val robX = Vector.fromList [
      1.0000, 0.9986, 0.9954, 0.9900, 0.9822, 0.9730, 0.9600, 0.9427, 0.9216, 0.8962,
      0.8679, 0.8350, 0.7986, 0.7597, 0.7186, 0.6732, 0.6213, 0.5722, 0.5322
    ]
    val robY = Vector.fromList [
      0.0000, 0.0620, 0.1240, 0.1860, 0.2480, 0.3100, 0.3720, 0.4340, 0.4958, 0.5571,
      0.6176, 0.6769, 0.7346, 0.7903, 0.8435, 0.8936, 0.9394, 0.9761, 1.0000
    ]
    (* Natural cubic spline on uniform grid h = 5.0 deg, n = 19 knots *)
    fun buildNaturalSpline (ys : real vector) =
      let
        val n = Vector.length ys
        val h = 5.0
        val a = Array.tabulate (n - 1, fn i => 0.0)
        val b = Array.tabulate (n, fn _ => 2.0)
        val c = Array.tabulate (n - 1, fn _ => 0.5)
        val d = Array.tabulate (n, fn _ => 0.0)
        val () =
          Array.modifyi (fn (i, _) =>
            if i = 0 orelse i = n - 1 then 0.0
            else
              let
                val y0 = Vector.sub (ys, i - 1)
                val y1 = Vector.sub (ys, i)
                val y2 = Vector.sub (ys, i + 1)
              in
                1.5 * ((y2 - y1) - (y1 - y0)) / (h * h)
              end) d
        val () =
          let
            fun setup i =
              if i >= n - 1 then ()
              else (Array.update (a, i, 0.5); setup (i + 1))
          in
            setup 1;
            Array.update (c, 0, 0.0);
            Array.update (a, n - 2, 0.0)
          end
        (* Thomas algorithm *)
        val () =
          let
            fun fwd i =
              if i >= n then ()
              else
                let
                  val w = Array.sub (a, i - 1) / Array.sub (b, i - 1)
                in
                  Array.update (b, i, Array.sub (b, i) - w * Array.sub (c, i - 1));
                  Array.update (d, i, Array.sub (d, i) - w * Array.sub (d, i - 1));
                  fwd (i + 1)
                end
          in
            fwd 1
          end
        val m = Array.array (n, 0.0)
        val () = Array.update (m, n - 1, Array.sub (d, n - 1) / Array.sub (b, n - 1))
        val () =
          let
            fun bwd i =
              if i < 0 then ()
              else
                (Array.update (m, i,
                   (Array.sub (d, i) - Array.sub (c, i) * Array.sub (m, i + 1)) / Array.sub (b, i));
                 bwd (i - 1))
          in
            bwd (n - 2)
          end
      in
        Vector.tabulate (n - 1, fn i =>
          let
            val y0 = Vector.sub (ys, i)
            val y1 = Vector.sub (ys, i + 1)
            val m0 = Array.sub (m, i)
            val m1 = Array.sub (m, i + 1)
            val c0 = y0
            val c1 = (y1 - y0) / h - h * (2.0 * m0 + m1) / 3.0
            val c2 = m0
            val c3 = (m1 - m0) / (3.0 * h)
          in
            (c0, c1, c2, c3)
          end)
      end
    val splineX = buildNaturalSpline robX
    val splineY = buildNaturalSpline robY
  in
    fun evalRobSpline (sp, degAbs) =
      let
        val idx = Int.min (17, Int.max (0, Real.floor (degAbs / 5.0)))
        val t = degAbs - Real.fromInt idx * 5.0
        val (c0, c1, c2, c3) = Vector.sub (sp, idx)
      in
        (c0 + t * (c1 + t * (c2 + t * c3)),
         c1 + t * (2.0 * c2 + 3.0 * c3 * t))
      end
    fun robXOf degAbs = #1 (evalRobSpline (splineX, degAbs))
    fun robYAndDeriv degAbs = evalRobSpline (splineY, degAbs)
  end

  (* ---- Projection forward & inverse kernels ---- *)

  fun krugerAlpha n =
    let
      val n2 = n * n
      val n3 = n2 * n
      val n4 = n2 * n2
      val n5 = n4 * n
      val n6 = n3 * n3
    in
      ( 0.5 * n - 2.0/3.0 * n2 + 5.0/16.0 * n3 + 41.0/180.0 * n4 - 127.0/288.0 * n5 + 7891.0/37800.0 * n6,
        13.0/48.0 * n2 - 3.0/5.0 * n3 + 557.0/1440.0 * n4 + 281.0/630.0 * n5 - 1983433.0/1935360.0 * n6,
        61.0/240.0 * n3 - 103.0/140.0 * n4 + 15061.0/26880.0 * n5 + 167603.0/181440.0 * n6,
        49561.0/161280.0 * n4 - 179.0/168.0 * n5 + 6601661.0/7257600.0 * n6,
        34729.0/80640.0 * n5 - 3418889.0/1995840.0 * n6,
        212378941.0/319334400.0 * n6 )
    end

  fun krugerBeta n =
    let
      val n2 = n * n
      val n3 = n2 * n
      val n4 = n2 * n2
      val n5 = n4 * n
      val n6 = n3 * n3
    in
      ( 0.5 * n - 2.0/3.0 * n2 + 37.0/96.0 * n3 - 1.0/360.0 * n4 - 81.0/512.0 * n5 + 96199.0/604800.0 * n6,
        1.0/48.0 * n2 + 1.0/15.0 * n3 - 437.0/1440.0 * n4 + 46.0/105.0 * n5 - 1118711.0/3870720.0 * n6,
        17.0/480.0 * n3 - 37.0/840.0 * n4 - 209.0/4480.0 * n5 + 5569.0/90720.0 * n6,
        4397.0/161280.0 * n4 - 11.0/504.0 * n5 - 830251.0/7257600.0 * n6,
        4583.0/161280.0 * n5 - 108847.0/3991680.0 * n6,
        20648693.0/638668800.0 * n6 )
    end

  fun krugerRectRadius (a, n) =
    let val n2 = n * n val n4 = n2 * n2 val n6 = n4 * n2 in
      (a / (1.0 + n)) * (1.0 + n2 / 4.0 + n4 / 64.0 + n6 / 256.0)
    end

  fun sinh x = 0.5 * (Math.exp x - Math.exp (~x))
  fun cosh x = 0.5 * (Math.exp x + Math.exp (~x))

  fun sumKruger ((c1, c2, c3, c4, c5, c6), xi, eta, sgn) =
    let
      val cs = [c1, c2, c3, c4, c5, c6]
      fun loop (_, [], dxi, deta) = (dxi, deta)
        | loop (j, c :: rest, dxi, deta) =
            let
              val jj = Real.fromInt (2 * j)
              val sx = Math.sin (jj * xi)
              val cx = Math.cos (jj * xi)
              val se = sinh (jj * eta)
              val ce = cosh (jj * eta)
            in
              loop (j + 1, rest, dxi + sgn * c * sx * ce, deta + sgn * c * cx * se)
            end
    in
      loop (1, cs, 0.0, 0.0)
    end

  fun tmercXi0 (ell, phi0) =
    let
      val f = D.flattening ell
      val n = f / (2.0 - f)
      val e = Math.sqrt (D.eccentricitySq ell)
      val alpha = krugerAlpha n
    in
      if Real.abs phi0 < 1.0e~15 then 0.0
      else if Real.abs (Real.abs phi0 - halfPi) < 1.0e~12 then Real.copySign (halfPi, phi0)
      else
        let
          val tau = Math.tan phi0
          val sigVal = if Real.== (e, 0.0) then 0.0
                       else sinh (e * atanh (e * tau / Math.sqrt (1.0 + tau * tau)))
          val taup = tau * Math.sqrt (1.0 + sigVal * sigVal) - sigVal * Math.sqrt (1.0 + tau * tau)
          val xip = Math.atan taup
          val (dxi, _) = sumKruger (alpha, xip, 0.0, 1.0)
        in
          xip + dxi
        end
    end

  fun tmercForward (ell, params : C.proj_params) (lonDeg, latDeg) =
    let
      val _ = checkFinite2 (lonDeg, latDeg, "non-finite coords")
      val _ = checkLatDeg latDeg
      val _ = checkParams params
      val {a, f, e, ...} = ellipConsts ell
      val phi0 = #lat0Deg params * degToRad
      val lam0 = #lon0Deg params * degToRad
      val phi = latDeg * degToRad
      val dlam = wrapLonRad (lonDeg * degToRad - lam0)
      val _ =
        if Real.abs dlam > 85.0 * degToRad andalso Real.abs phi < 89.0 * degToRad
        then failDomain "Transverse Mercator longitude > 85 deg from central meridian"
        else ()
      val n = f / (2.0 - f)
      val A = krugerRectRadius (a, n)
      val alpha = krugerAlpha n
      val xi0 = tmercXi0 (ell, phi0)
      val cdl = Math.cos dlam
      val sdl = Math.sin dlam
    in
      if Real.abs (Real.abs phi - halfPi) < 1.0e~12 then
        (#x0 params, #y0 params + #k0 params * A * (tmercXi0 (ell, phi) - xi0))
      else
        let
          val tau = Math.tan phi
          val sigVal = if Real.== (e, 0.0) then 0.0
                       else sinh (e * atanh (e * tau / Math.sqrt (1.0 + tau * tau)))
          val taup = tau * Math.sqrt (1.0 + sigVal * sigVal) - sigVal * Math.sqrt (1.0 + tau * tau)
          val xip = Math.atan2 (taup, cdl)
          val etap = asinh (sdl / Sp.hypot (taup, cdl))
          val (dxi, deta) = sumKruger (alpha, xip, etap, 1.0)
          val x = #x0 params + #k0 params * A * (etap + deta)
          val y = #y0 params + #k0 params * A * (xip + dxi - xi0)
          val _ = checkFinite2 (x, y, "Transverse Mercator overflow")
        in
          (x, y)
        end
    end

  fun tmercInverse (ell, params : C.proj_params) (x, y) =
    let
      val _ = checkFinite2 (x, y, "non-finite projected coords")
      val _ = checkParams params
      val {a, f, e, e2, ...} = ellipConsts ell
      val n = f / (2.0 - f)
      val A = krugerRectRadius (a, n)
      val beta = krugerBeta n
      val phi0 = #lat0Deg params * degToRad
      val xi0 = tmercXi0 (ell, phi0)
      val xi = (y - #y0 params) / (#k0 params * A) + xi0
      val eta = (x - #x0 params) / (#k0 params * A)
      val etaLim = if Real.== (e, 0.0) then 3.5 else 3.0
      val _ = if Real.abs eta > etaLim orelse Real.abs xi > 2.5 then failDomain "tmerc inverse out of domain" else ()
      val (dxi, deta) = sumKruger (beta, xi, eta, ~1.0)
      val xip = xi + dxi
      val etap = eta + deta
      val sh = sinh etap
      val cx = Math.cos xip
      val sx = Math.sin xip
      val h = Sp.hypot (sh, cx)
    in
      if h < 1.0e~14 then
        (wrapLonDeg (#lon0Deg params), Real.copySign (90.0, sx))
      else
        let
          val taup = sx / h
          val dlam = Math.atan2 (sh, cx)
          fun solveTau (0, tau) = tau
            | solveTau (k, tau) =
                let
                  val sigVal = sinh (e * atanh (e * tau / Math.sqrt (1.0 + tau * tau)))
                  val tau1 = tau * Math.sqrt (1.0 + sigVal * sigVal) - sigVal * Math.sqrt (1.0 + tau * tau)
                  val num = (tau1 - taup) * (1.0 + (1.0 - e2) * tau * tau)
                  val den = (1.0 - e2) * Math.sqrt (1.0 + tau * tau) * Math.sqrt (1.0 + tau1 * tau1)
                  val tau' = tau - num / den
                in
                  if Real.abs (tau' - tau) < 1.0e~14 then tau'
                  else solveTau (k - 1, tau')
                end
          val tau = if Real.== (e, 0.0) then taup else solveTau (8, taup)
          val phi = Math.atan tau
          val lamDeg = wrapLonDeg (#lon0Deg params + dlam * radToDeg)
          val latDeg = clamp (~90.0, 90.0, phi * radToDeg)
        in
          (lamDeg, latDeg)
        end
    end

  (* Goode Homolosine 12-zone constants *)
  val ighPhiJoin = 0.7109888814838439  (* exact seam where cos(phi) = 2*sqrt(2)/pi * cos(theta) *)
  val ighYOffset = 0.0528035273685410  (* Mollweide y(phi_join)/R - phi_join *)

  fun mollweideTheta phi =
    if Real.abs (Real.abs phi - halfPi) < 1.0e~13 then Real.copySign (halfPi, phi)
    else
      let
        val target = pi * Math.sin phi
        fun iter (0, th) = th
          | iter (k, th) =
              let
                val f = 2.0 * th + Math.sin (2.0 * th) - target
                val df = 2.0 * (1.0 + Math.cos (2.0 * th))
                val d = if Real.abs df < 1.0e~14 then 0.0 else f / df
                val th' = clamp (~halfPi, halfPi, th - d)
              in
                if Real.abs d < 1.0e~13 then th' else iter (k - 1, th')
              end
      in
        iter (20, phi)
      end

  fun solveWagner (cp, phi) =
    let
      val target = cp * Math.sin phi
      fun iter (0, th) = th
        | iter (k, th) =
            let
              val f = 2.0 * th + Math.sin (2.0 * th) - target
              val df = 2.0 * (1.0 + Math.cos (2.0 * th))
              val d = if Real.abs df < 1.0e~14 then 0.0 else f / df
              val th' = th - d
            in
              if Real.abs d < 1.0e~13 then th' else iter (k - 1, th')
            end
    in
      iter (20, 0.7 * phi)
    end

  (* Aitoff and Winkel Tripel analytic Jacobian + damped Newton inverse *)
  fun aitoffFwdSphere (lam, phi) =
    let
      val halfL = 0.5 * lam
      val cphi = Math.cos phi
      val sphi = Math.sin phi
      val ca = clamp (~1.0, 1.0, cphi * Math.cos halfL)
      val alpha = safeAcos ca
      val sincA = if alpha < 1.0e~8 then 1.0 else Math.sin alpha / alpha
      val x = 2.0 * cphi * Math.sin halfL / sincA
      val y = sphi / sincA
    in
      (x, y)
    end

  fun wintriFwdSphere (phi1, lam, phi) =
    let
      val (ax, ay) = aitoffFwdSphere (lam, phi)
      val ex = lam * Math.cos phi1
      val ey = phi
    in
      (0.5 * (ax + ex), 0.5 * (ay + ey))
    end

  fun newton2dInverse (evalFn, xTarget, yTarget, lamInit, phiInit) =
    let
      val h = 1.0e~6
      fun err (l, p) =
        let val (fx, fy) = evalFn (l, p)
        in (fx - xTarget, fy - yTarget) end
      fun iter (0, l, p) =
            let val (ex, ey) = err (l, p) in
              if Sp.hypot (ex, ey) < 1.0e~7 then (l, p)
              else failDomain "2D inverse projection did not converge (outside domain)"
            end
        | iter (k, l, p) =
            let
              val (ex, ey) = err (l, p)
              val nrm = Sp.hypot (ex, ey)
            in
              if nrm < 1.0e~12 then (l, p)
              else
                let
                  val pLo = clamp (~halfPi + 1.0e~7, halfPi - 1.0e~7, p)
                  val (fx1, fy1) = evalFn (l + h, pLo)
                  val (fx0, fy0) = evalFn (l - h, pLo)
                  val (gx1, gy1) = evalFn (l, clamp (~halfPi, halfPi, pLo + h))
                  val (gx0, gy0) = evalFn (l, clamp (~halfPi, halfPi, pLo - h))
                  val dp2 = clamp (~halfPi, halfPi, pLo + h) - clamp (~halfPi, halfPi, pLo - h)
                  val j11 = (fx1 - fx0) / (2.0 * h)
                  val j21 = (fy1 - fy0) / (2.0 * h)
                  val j12 = (gx1 - gx0) / dp2
                  val j22 = (gy1 - gy0) / dp2
                  val det = j11 * j22 - j12 * j21
                  val _ = if Real.abs det < 1.0e~14 then failDomain "singular Jacobian in inverse projection" else ()
                  val dl = ~(j22 * ex - j12 * ey) / det
                  val dp = ~(~j21 * ex + j11 * ey) / det
                  fun damp (s, m) =
                    if m <= 0 then (l + s * dl, clamp (~halfPi, halfPi, p + s * dp))
                    else
                      let
                        val l' = clamp (~pi - 0.05, pi + 0.05, l + s * dl)
                        val p' = clamp (~halfPi, halfPi, p + s * dp)
                        val (ex', ey') = err (l', p')
                      in
                        if Sp.hypot (ex', ey') < nrm then (l', p')
                        else damp (0.5 * s, m - 1)
                      end
                  val (l', p') = damp (1.0, 8)
                in
                  iter (k - 1, l', p')
                end
            end
    in
      iter (35, lamInit, phiInit)
    end

  (* ---- Forward & inverse implementation across all 40 methods ---- *)

  fun forward (ell, method, params : C.proj_params) (lonDeg, latDeg) =
    let
      val _ = checkFinite2 (lonDeg, latDeg, "non-finite input coordinate")
      val _ = checkLatDeg latDeg
      val _ = checkParams params
      val {a, b, f, e, e2, ep2} = ellipConsts ell
      val _ = (b, f, ep2)
      val phi0 = #lat0Deg params * degToRad
      val lam0 = #lon0Deg params * degToRad
      val phi1 = #lat1Deg params * degToRad
      val phi2 = #lat2Deg params * degToRad
      val k0 = #k0 params
      val x0 = #x0 params
      val y0 = #y0 params
      val phi = latDeg * degToRad
      val dlam = wrapLonRad (lonDeg * degToRad - lam0)
      val rq = D.authalicRadius ell
      val qp = qfn (e, e2, halfPi)
    in
      case method of
        C.TransverseMercator => tmercForward (ell, params) (lonDeg, latDeg)

      | C.WebMercator =>
          if Real.abs latDeg > 89.999999 then failDomain "WebMercator singular near poles"
          else (x0 + a * dlam, y0 + a * Math.ln (Math.tan (0.25 * pi + 0.5 * phi)))

      | C.Mercator =>
          if Real.abs latDeg > 89.999999 then failDomain "Mercator singular near poles"
          else
            let
              val k =
                if Real.abs (#lat1Deg params) > 1.0e~12 then mfn (e2, phi1)
                else k0
              val _ = if Real.abs k < 1.0e~12 then failDomain "Mercator singular at polar standard parallel" else ()
            in
              (x0 + a * k * dlam, y0 + a * k * isometricLat (e, phi))
            end

      | C.LambertConformalConic =>
          let
            val p1 = if Real.== (phi1, 0.0) andalso Real.== (phi2, 0.0) then phi0 else phi1
            val p2 = if Real.== (phi2, 0.0) then p1 else phi2
            val _ =
              if Real.abs (Real.abs p1 - halfPi) < 1.0e~10
                 orelse Real.abs (Real.abs p2 - halfPi) < 1.0e~10
              then failDomain "LCC singular at polar standard parallel"
              else ()
            val m1 = mfn (e2, p1)
            val t1 = tsfn (e, p1)
            val n =
              if Real.abs (p1 - p2) < 1.0e~11 then Math.sin p1
              else
                let val m2 = mfn (e2, p2) val t2 = tsfn (e, p2) in
                  (Math.ln m1 - Math.ln m2) / (Math.ln t1 - Math.ln t2)
                end
          in
            if Real.abs n < 1.0e~10 then
              if Real.abs latDeg > 89.999999 orelse Real.abs (#lat0Deg params) > 89.999999 then
                failDomain "LCC cylindrical limit singular near poles"
              else
                let
                  val k = m1 * k0
                  val psi0 = if Real.abs phi0 < 1.0e~15 then 0.0 else isometricLat (e, phi0)
                in
                  (x0 + a * k * dlam, y0 + a * k * (isometricLat (e, phi) - psi0))
                end
            else
              let
                val _ =
                  if (n > 0.0 andalso (phi < ~halfPi + 1.0e~10 orelse phi0 < ~halfPi + 1.0e~10))
                     orelse (n < 0.0 andalso (phi > halfPi - 1.0e~10 orelse phi0 > halfPi - 1.0e~10))
                  then failDomain "LCC singular at opposite pole"
                  else ()
                val fFac = (m1 * k0) / (n * Math.pow (t1, n))
                val t0 = if Real.abs (Real.abs phi0 - halfPi) < 1.0e~12 then 0.0
                         else tsfn (e, phi0)
                val rho0 = if Real.== (t0, 0.0) then 0.0
                           else a * fFac * Math.pow (t0, n)
                val t = if Real.abs (Real.abs phi - halfPi) < 1.0e~12 then 0.0
                        else tsfn (e, phi)
                val rho = if Real.== (t, 0.0) then 0.0 else a * fFac * Math.pow (t, n)
                val theta = n * dlam
              in
                (x0 + rho * Math.sin theta, y0 + rho0 - rho * Math.cos theta)
              end
          end

      | C.AlbersEqualArea =>
          let
            val p1 = phi1
            val p2 = phi2
            val m1 = mfn (e2, p1)
            val q1 = qfn (e, e2, p1)
            val q0 = qfn (e, e2, phi0)
            val q = qfn (e, e2, phi)
            val n =
              if Real.abs (p1 - p2) < 1.0e~11 then Math.sin p1
              else
                let val m2 = mfn (e2, p2) val q2 = qfn (e, e2, p2) in
                  (m1 * m1 - m2 * m2) / (q2 - q1)
                end
          in
            if Real.abs n < 1.0e~10 then
              if Real.abs m1 < 1.0e~12 then failDomain "AlbersEqualArea singular standard parallels"
              else (x0 + a * m1 * dlam, y0 + 0.5 * a * (q - q0) / m1)
            else
              let
                val cCap = m1 * m1 + n * q1
                val rho0 = a * Math.sqrt (Real.max (0.0, cCap - n * q0)) / n
                val arg = cCap - n * q
                val _ = if arg < ~1.0e~12 then failDomain "Albers domain error" else ()
                val rho = a * Math.sqrt (Real.max (0.0, arg)) / n
                val theta = n * dlam
              in
                (x0 + rho * Math.sin theta, y0 + rho0 - rho * Math.cos theta)
              end
          end

      | C.PolarStereographic =>
          let
            val south = #south params orelse #lat0Deg params < 0.0
            val sgn = if south then ~1.0 else 1.0
            val phiC = sgn * phi
            val _ = if phiC < ~halfPi + 1.0e~10 then failDomain "PolarStereographic singular at opposite pole" else ()
            val t = tsfn (e, phiC)
            val hasTs = Real.abs (#lat1Deg params) > 1.0e~12 andalso Real.abs (Real.abs (#lat1Deg params) - 90.0) > 1.0e~12
            val rho =
              if hasTs then
                let
                  val pTs = Real.abs phi1
                  val mTs = mfn (e2, pTs)
                  val tTs = tsfn (e, pTs)
                in
                  a * mTs * t / tTs
                end
              else
                let
                  val c0 = Math.sqrt (Math.pow (1.0 + e, 1.0 + e) * Math.pow (1.0 - e, 1.0 - e))
                in
                  2.0 * a * k0 * t / c0
                end
            val dl = sgn * dlam
          in
            (x0 + sgn * rho * Math.sin dl, y0 - sgn * rho * Math.cos dl)
          end

      | C.Stereographic =>
          let
            val chi0 = conformalLat (e, phi0)
            val chi = conformalLat (e, phi)
            val cosChi0 = Math.cos chi0
            val sinChi0 = Math.sin chi0
            val cosChi = Math.cos chi
            val sinChi = Math.sin chi
            val cdl = Math.cos dlam
            val sdl = Math.sin dlam
            val denom = 1.0 + sinChi0 * sinChi + cosChi0 * cosChi * cdl
            val _ = if denom < 1.0e~12 then failDomain "Stereographic antipodal singularity" else ()
            val m0 = mfn (e2, phi0)
            val bigA =
              if Real.abs cosChi0 < 1.0e~12 then
                2.0 * a * k0 / Math.sqrt (Math.pow (1.0 + e, 1.0 + e) * Math.pow (1.0 - e, 1.0 - e))
              else
                2.0 * a * k0 * m0 / cosChi0
            val g = bigA / denom
          in
            (x0 + g * cosChi * sdl, y0 + g * (cosChi0 * sinChi - sinChi0 * cosChi * cdl))
          end

      | C.ObliqueStereographic =>
          if Real.abs (Real.abs phi0 - halfPi) < 1.0e~10 then
            forward (ell, C.PolarStereographic, {
              lat0Deg = #lat0Deg params,
              lon0Deg = #lon0Deg params,
              lat1Deg = 0.0,
              lat2Deg = 0.0,
              k0 = #k0 params,
              x0 = #x0 params,
              y0 = #y0 params,
              aziDeg = #aziDeg params,
              rectifiedGridAngleDeg = #rectifiedGridAngleDeg params,
              heightMeters = #heightMeters params,
              south = phi0 < 0.0,
              zone = #zone params,
              noUoff = #noUoff params,
              sweep = #sweep params
            }) (lonDeg, latDeg)
          else
          let
            val n = Math.sqrt (1.0 + e2 * Math.pow (Math.cos phi0, 4.0) / (1.0 - e2))
            val rSph = a * Math.sqrt (1.0 - e2) / (1.0 - e2 * Math.sin phi0 * Math.sin phi0)
            val sinPhi0 = Math.sin phi0
            val sinChi0 = sinPhi0 / n
            val chi0 = safeAsin sinChi0
            val cosChi0 = Math.cos chi0
            val w1 = Math.pow ((1.0 + sinPhi0) / (1.0 - sinPhi0) *
              Math.pow ((1.0 - e * sinPhi0) / (1.0 + e * sinPhi0), e), n)
            val cFac = ((n + sinPhi0) / (n - sinPhi0)) / w1
            val sinPhi = Math.sin phi
            val w =
              if Real.abs (Real.abs phi - halfPi) < 1.0e~12 then
                if phi > 0.0 then Real.posInf else 0.0
              else
                cFac * Math.pow ((1.0 + sinPhi) / (1.0 - sinPhi) *
                  Math.pow ((1.0 - e * sinPhi) / (1.0 + e * sinPhi), e), n)
            val (sinChi, cosChi) =
              if not (Real.isFinite w) then (1.0, 0.0)
              else if Real.== (w, 0.0) then (~1.0, 0.0)
              else ((w - 1.0) / (w + 1.0), 2.0 * Math.sqrt w / (w + 1.0))
            val bigLam = n * dlam
            val cL = Math.cos bigLam
            val sL = Math.sin bigLam
            val denom = 1.0 + sinChi0 * sinChi + cosChi0 * cosChi * cL
            val _ = if denom < 1.0e~12 then failDomain "ObliqueStereographic antipodal singularity" else ()
            val g = 2.0 * rSph * k0 / denom
          in
            (x0 + g * cosChi * sL, y0 + g * (cosChi0 * sinChi - sinChi0 * cosChi * cL))
          end

      | C.LambertAzimuthalEqualArea =>
          let
            val sinB0 = clamp (~1.0, 1.0, qfn (e, e2, phi0) / qp)
            val beta0 = safeAsin sinB0
            val cosB0 = Math.cos beta0
            val sinB = clamp (~1.0, 1.0, qfn (e, e2, phi) / qp)
            val beta = safeAsin sinB
            val cosB = Math.cos beta
            val cdl = Math.cos dlam
            val sdl = Math.sin dlam
            val denom = 1.0 + sinB0 * sinB + cosB0 * cosB * cdl
            val _ = if denom < 1.0e~12 then failDomain "LAEA antipodal singularity" else ()
            val bFac = rq * Math.sqrt (2.0 / denom)
            val dFac = if Real.abs cosB0 < 1.0e~12 then 1.0
                       else a * mfn (e2, phi0) / (rq * cosB0)
          in
            (x0 + bFac * dFac * cosB * sdl,
             y0 + (bFac / dFac) * (cosB0 * sinB - sinB0 * cosB * cdl))
          end

      | C.CylindricalEqualArea =>
          let
            val k = mfn (e2, phi1)
            val _ = if Real.abs k < 1.0e~12 then failDomain "CylindricalEqualArea singular at polar standard parallel" else ()
            val q = qfn (e, e2, phi)
          in
            (x0 + a * k * dlam, y0 + 0.5 * a * q / k)
          end

      | C.GallPeters =>
          let
            val k = mfn (e2, 45.0 * degToRad)
            val q = qfn (e, e2, phi)
          in
            (x0 + a * k * dlam, y0 + 0.5 * a * q / k)
          end

      | C.Behrmann =>
          let
            val k = mfn (e2, 30.0 * degToRad)
            val q = qfn (e, e2, phi)
          in
            (x0 + a * k * dlam, y0 + 0.5 * a * q / k)
          end

      | C.ObliqueMercator =>
          let
            val _ =
              if Real.abs (Real.abs phi0 - halfPi) < 1.0e~10
              then failDomain "ObliqueMercator singular at polar origin"
              else ()
            val azi = #aziDeg params * degToRad
            val gamma = (if Real.== (#rectifiedGridAngleDeg params, 0.0) andalso not (Real.== (#aziDeg params, 0.0))
                         then #aziDeg params else #rectifiedGridAngleDeg params) * degToRad
            val sinPhi0 = Math.sin phi0
            val cosPhi0 = Math.cos phi0
            val bCap = Math.sqrt (1.0 + e2 * Math.pow (cosPhi0, 4.0) / (1.0 - e2))
            val aCap = a * bCap * k0 * Math.sqrt (1.0 - e2) / (1.0 - e2 * sinPhi0 * sinPhi0)
            val t0 = tsfn (e, phi0)
            val dCap = bCap * Math.sqrt (1.0 - e2) / (cosPhi0 * Math.sqrt (1.0 - e2 * sinPhi0 * sinPhi0))
            val d2 = Real.max (1.0, dCap * dCap)
            val fCap = (if phi0 >= 0.0 then dCap + Math.sqrt (d2 - 1.0) else dCap - Math.sqrt (d2 - 1.0))
            val eCap = fCap * Math.pow (t0, bCap)
            val gCap = 0.5 * (fCap - 1.0 / fCap)
            val gamma0 = safeAsin (Math.sin azi / dCap)
            val lamC = lam0 - (if Real.abs gCap < 1.0e~15 then 0.0 else safeAsin (gCap * Math.tan gamma0) / bCap)
            val uC =
              if #noUoff params then 0.0
              else (aCap / bCap) * Math.atan2 (Math.sqrt (d2 - 1.0), Math.cos azi) * (if phi0 < 0.0 then ~1.0 else 1.0)
            val (uVal, uProj) =
              if Real.abs (Real.abs phi - halfPi) < 1.0e~12 then
                let
                  val sgnP = if phi > 0.0 then 1.0 else ~1.0
                in
                  (sgnP * Math.sin gamma0, (aCap / bCap) * (sgnP * halfPi) - uC)
                end
              else
                let
                  val t = tsfn (e, phi)
                  val q = eCap / Math.pow (t, bCap)
                  val s = 0.5 * (q - 1.0 / q)
                  val tU = 0.5 * (q + 1.0 / q)
                  val dlC = bCap * wrapLonRad (lonDeg * degToRad - lamC)
                  val v = Math.sin dlC
                  val uv = (~v * Math.cos gamma0 + s * Math.sin gamma0) / tU
                  val up = (aCap / bCap) * Math.atan2 (s * Math.cos gamma0 + v * Math.sin gamma0,
                                                       Math.cos dlC) - uC
                in
                  (uv, up)
                end
            val _ = if Real.abs uVal >= 1.0 - 1.0e~12 then failDomain "ObliqueMercator singular" else ()
            val vProj = (aCap / (2.0 * bCap)) * Math.ln ((1.0 - uVal) / (1.0 + uVal))
            val cg = Math.cos gamma
            val sg = Math.sin gamma
          in
            (x0 + vProj * cg + uProj * sg, y0 + uProj * cg - vProj * sg)
          end

      | C.SwissObliqueMercator =>
          let
            val _ =
              if Real.abs (Real.abs phi0 - halfPi) < 1.0e~10
              then failDomain "SwissObliqueMercator singular at polar origin"
              else ()
            val sinPhi0 = Math.sin phi0
            val cosPhi0 = Math.cos phi0
            val c = Math.sqrt (1.0 + e2 * Math.pow (cosPhi0, 4.0) / (1.0 - e2))
            val rSph = a * Math.sqrt (1.0 - e2) / (1.0 - e2 * sinPhi0 * sinPhi0)
            val phiC = safeAsin (sinPhi0 / c)
            val alpha = Math.ln (Math.tan (0.25 * pi + 0.5 * phiC)) -
                        c * (Math.ln (Math.tan (0.25 * pi + 0.5 * phi0)) - 0.5 * e * Math.ln ((1.0 + e * sinPhi0) / (1.0 - e * sinPhi0)))
            val bAngle =
              if Real.abs (Real.abs phi - halfPi) < 1.0e~12 then
                Real.copySign (halfPi, phi)
              else
                let
                  val sinP = Math.sin phi
                  val sVal = c * (Math.ln (Math.tan (0.25 * pi + 0.5 * phi)) - 0.5 * e * Math.ln ((1.0 + e * sinP) / (1.0 - e * sinP))) + alpha
                in
                  2.0 * Math.atan (Math.exp sVal) - halfPi
                end
            val lAngle = c * dlam
            val bBar = safeAsin (Math.cos phiC * Math.sin bAngle - Math.sin phiC * Math.cos bAngle * Math.cos lAngle)
            val _ =
              if Real.abs (Real.abs bBar - halfPi) < 1.0e~12
              then failDomain "SwissObliqueMercator singular"
              else ()
            val lBar = Math.atan2 (Math.cos bAngle * Math.sin lAngle,
                                   Math.sin phiC * Math.sin bAngle + Math.cos phiC * Math.cos bAngle * Math.cos lAngle)
          in
            (x0 + k0 * rSph * lBar, y0 + k0 * rSph * Math.ln (Math.tan (0.25 * pi + 0.5 * bBar)))
          end

      | C.CassiniSoldner =>
          let
            val m = meridionalArc (ell, phi)
            val m0 = meridionalArc (ell, phi0)
            val sinP = Math.sin phi
            val cosP = Math.cos phi
            val tanP = if Real.abs cosP < 1.0e~12 then 0.0 else sinP / cosP
            val nu = a / Math.sqrt (1.0 - e2 * sinP * sinP)
            val a1 = dlam * cosP
            val t = tanP * tanP
            val c = ep2 * cosP * cosP
            val a2 = a1 * a1
            val x = x0 + nu * (a1 - t * a2 * a1 / 6.0 - (8.0 - t + 8.0 * c) * t * a2 * a2 * a1 / 120.0)
            val y = y0 + (m - m0) + nu * tanP * (0.5 * a2 + (5.0 - t + 6.0 * c) * a2 * a2 / 24.0)
          in
            (x, y)
          end

      | C.Polyconic =>
          let
            val m = meridionalArc (ell, phi)
            val m0 = meridionalArc (ell, phi0)
          in
            if Real.abs phi < 1.0e~10 then
              (x0 + a * dlam, y0 + m - m0)
            else
              let
                val sinP = Math.sin phi
                val nu = a / Math.sqrt (1.0 - e2 * sinP * sinP)
                val cotP = Math.cos phi / sinP
                val eAng = dlam * sinP
              in
                (x0 + nu * cotP * Math.sin eAng,
                 y0 + (m - m0) + nu * cotP * (1.0 - Math.cos eAng))
              end
          end

      | C.EquidistantConic =>
          let
            val p1 = phi1
            val p2 = phi2
            val m1 = mfn (e2, p1)
            val g1 = meridionalArc (ell, p1)
            val g0 = meridionalArc (ell, phi0)
            val g = meridionalArc (ell, phi)
            val n =
              if Real.abs (p1 - p2) < 1.0e~11 then Math.sin p1
              else
                let val m2 = mfn (e2, p2) val g2 = meridionalArc (ell, p2) in
                  (a * (m1 - m2)) / (g2 - g1)
                end
          in
            if Real.abs n < 1.0e~10 then
              (x0 + a * m1 * dlam, y0 + g - g0)
            else
              let
                val capG = m1 / n + g1 / a
                val rho0 = a * capG - g0
                val rho = a * capG - g
                val theta = n * dlam
              in
                (x0 + rho * Math.sin theta, y0 + rho0 - rho * Math.cos theta)
              end
          end

      | C.Krovak =>
          let
            val p0 = if Real.== (phi0, 0.0) then 49.5 * degToRad else phi0
            val _ =
              if Real.abs (Real.abs p0 - halfPi) < 1.0e~10
              then failDomain "Krovak singular at polar origin"
              else ()
            val l0 = if Real.== (lam0, 0.0) then 24.83333333333333 * degToRad else lam0
            val dlK = wrapLonRad (l0 - lonDeg * degToRad)
            val sinP0 = Math.sin p0
            val cosP0 = Math.cos p0
            val bigB = Math.sqrt (1.0 + e2 * Math.pow (cosP0, 4.0) / (1.0 - e2))
            val rSph = a * Math.sqrt (1.0 - e2) / (1.0 - e2 * sinP0 * sinP0)
            val g0 = safeAsin (sinP0 / bigB)
            val t0 = Math.tan (0.25 * pi + 0.5 * p0) * Math.pow ((1.0 + e * sinP0) / (1.0 - e * sinP0), ~0.5 * e)
            val kFac = Math.tan (0.25 * pi + 0.5 * g0) / Math.pow (t0, bigB)
            val s0 = 78.5 * degToRad
            val nCone = Math.sin s0
            val rho0 = k0 * rSph / Math.tan s0
            val alphaQ = (if Real.== (#aziDeg params, 0.0) then 30.28813975277778 else #aziDeg params) * degToRad
            val uSph =
              if Real.abs (Real.abs phi - halfPi) < 1.0e~12 then
                Real.copySign (halfPi, phi)
              else
                let
                  val sinP = Math.sin phi
                  val tP = Math.tan (0.25 * pi + 0.5 * phi) * Math.pow ((1.0 + e * sinP) / (1.0 - e * sinP), ~0.5 * e)
                in
                  2.0 * Math.atan (kFac * Math.pow (tP, bigB)) - halfPi
                end
            val vSph = bigB * dlK
            val s = safeAsin (Math.cos alphaQ * Math.sin uSph + Math.sin alphaQ * Math.cos uSph * Math.cos vSph)
            val _ = if s <= ~halfPi + 1.0e~12 then failDomain "Krovak singular at antipode" else ()
            val d = Math.atan2 (Math.cos uSph * Math.sin vSph,
                                Math.cos alphaQ * Math.cos uSph * Math.cos vSph - Math.sin alphaQ * Math.sin uSph)
            val theta = nCone * d
            val rho = rho0 * Math.pow (Math.tan (0.25 * pi + 0.5 * s0) / Math.tan (0.25 * pi + 0.5 * s), nCone)
            val xp = rho * Math.sin theta
            val yp = rho * Math.cos theta
          in
            if #south params then (x0 + xp, y0 + yp)
            else (x0 - xp, y0 - yp)
          end

      | C.Sinusoidal =>
          let
            val sinP = Math.sin phi
            val nu = a / Math.sqrt (1.0 - e2 * sinP * sinP)
          in
            (x0 + nu * Math.cos phi * dlam, y0 + meridionalArc (ell, phi))
          end

      | C.Equirectangular =>
          let
            val c1 = Math.cos phi1
            val _ = if Real.abs c1 < 1.0e~12 then failDomain "Equirectangular singular at polar standard parallel" else ()
          in
            (x0 + a * dlam * c1, y0 + a * (phi - phi0))
          end

      | C.EqualEarth =>
          let
            val sinB = clamp (~1.0, 1.0, qfn (e, e2, phi) / qp)
            val sinTh = clamp (~1.0, 1.0, 0.5 * Math.sqrt 3.0 * sinB)
            val th = Math.asin sinTh
            val th2 = th * th
            val th6 = th2 * th2 * th2
            val th8 = th6 * th2
            val a1 = 1.340264
            val a2 = ~0.081106
            val a3 = 0.000893
            val a4 = 0.003796
            val x = x0 + rq * (2.0 * Math.sqrt 3.0 * dlam * Math.cos th) /
                         (3.0 * (a1 + 3.0 * a2 * th2 + 7.0 * a3 * th6 + 9.0 * a4 * th8))
            val y = y0 + rq * th * (a1 + a2 * th2 + a3 * th6 + a4 * th8)
          in
            (x, y)
          end

      | C.NaturalEarth =>
          let
            val p2 = phi * phi
            val p4 = p2 * p2
            val p6 = p4 * p2
            val p8 = p4 * p4
            val p10 = p4 * p6
            val lFac = 0.870700 - 0.131979 * p2 - 0.013791 * p4 + 0.003971 * p10 - 0.001529 * p6 * p6
            val dFac = phi * (1.007226 + 0.015085 * p2 - 0.044475 * p6 + 0.028874 * p8 - 0.005916 * p10)
          in
            (x0 + a * lFac * dlam, y0 + a * dFac)
          end

      | C.Robinson =>
          let
            val absDeg = clamp (0.0, 90.0, Real.abs latDeg)
            val rx = robXOf absDeg
            val (ry, _) = robYAndDeriv absDeg
            val sgn = if latDeg < 0.0 then ~1.0 else 1.0
          in
            (x0 + a * 0.8487 * dlam * rx, y0 + a * 1.3523 * sgn * ry)
          end

      | C.WinkelTripel =>
          let
            val p1 = if Real.== (#lat1Deg params, 0.0) then Math.acos (2.0 / pi) else phi1
            val (wx, wy) = wintriFwdSphere (p1, dlam, phi)
          in
            (x0 + a * wx, y0 + a * wy)
          end

      | C.Mollweide =>
          let
            val sinB = clamp (~1.0, 1.0, qfn (e, e2, phi) / qp)
            val beta = safeAsin sinB
            val th = mollweideTheta beta
          in
            (x0 + rq * (2.0 * Math.sqrt 2.0 / pi) * dlam * Math.cos th,
             y0 + rq * Math.sqrt 2.0 * Math.sin th)
          end

      | C.EckertIV =>
          let
            val cVal = (2.0 + 0.5 * pi) * Math.sin phi
            fun iter (0, th) = th
              | iter (k, th) =
                  let
                    val st = Math.sin th
                    val ct = Math.cos th
                    val f = th + st * ct + 2.0 * st - cVal
                    val df = 2.0 * ct * (1.0 + ct)
                    val d = if Real.abs df < 1.0e~14 then 0.0 else f / df
                    val th' = clamp (~halfPi, halfPi, th - d)
                  in
                    if Real.abs d < 1.0e~13 then th' else iter (k - 1, th')
                  end
            val th =
              if Real.abs (Real.abs phi - halfPi) < 1.0e~13 then Real.copySign (halfPi, phi)
              else iter (20, 0.5 * phi)
          in
            (x0 + a * (2.0 / Math.sqrt (pi * (4.0 + pi))) * dlam * (1.0 + Math.cos th),
             y0 + a * 2.0 * Math.sqrt (pi / (4.0 + pi)) * Math.sin th)
          end

      | C.EckertVI =>
          let
            val cVal = (1.0 + 0.5 * pi) * Math.sin phi
            fun iter (0, th) = th
              | iter (k, th) =
                  let
                    val f = th + Math.sin th - cVal
                    val df = 1.0 + Math.cos th
                    val d = if Real.abs df < 1.0e~14 then 0.0 else f / df
                    val th' = clamp (~halfPi, halfPi, th - d)
                  in
                    if Real.abs d < 1.0e~13 then th' else iter (k - 1, th')
                  end
            val th = iter (20, phi)
            val den = Math.sqrt (2.0 + pi)
          in
            (x0 + a * dlam * (1.0 + Math.cos th) / den,
             y0 + a * 2.0 * th / den)
          end

      | C.WagnerIV =>
          let
            val cp = 2.0 * pi / 3.0 + 0.5 * Math.sqrt 3.0
            val th = solveWagner (cp, phi)
          in
            (x0 + a * 0.8630951398862577 * dlam * Math.cos th,
             y0 + a * 1.5654814159993375 * Math.sin th)
          end

      | C.WagnerVII =>
          let
            val s = 0.90630778703664996 * Math.sin phi
            val cpsi = Math.sqrt (Real.max (0.0, 1.0 - s * s))
            val l3 = dlam / 3.0
            val dFac = Math.sqrt (2.0 / (1.0 + cpsi * Math.cos l3))
          in
            (x0 + a * 2.66723 * dFac * cpsi * Math.sin l3,
             y0 + a * 1.24104 * dFac * s)
          end

      | C.Hammer =>
          let
            val hl = 0.5 * dlam
            val cphi = Math.cos phi
            val dFac = Math.sqrt (2.0 / (1.0 + cphi * Math.cos hl))
          in
            (x0 + a * 2.0 * dFac * cphi * Math.sin hl,
             y0 + a * dFac * Math.sin phi)
          end

      | C.Aitoff =>
          let val (ax, ay) = aitoffFwdSphere (dlam, phi) in
            (x0 + a * ax, y0 + a * ay)
          end

      | C.KavrayskiyVII =>
          let val root = Math.sqrt (Real.max (0.0, (pi * pi) / 3.0 - phi * phi)) in
            (x0 + a * (1.5 * dlam / pi) * root, y0 + a * phi)
          end

      | C.Bonne =>
          let
            val p1 = if Real.== (#lat1Deg params, 0.0) then 40.0 * degToRad else phi1
          in
            if Real.abs p1 < 1.0e~10 then
              forward (ell, C.Sinusoidal, params) (lonDeg, latDeg)
            else
              let
                val m1 = mfn (e2, p1)
                val g1 = meridionalArc (ell, p1)
                val g = meridionalArc (ell, phi)
                val m = mfn (e2, phi)
                val cot1 = a * m1 / Math.sin p1
                val rho = cot1 + g1 - g
                val eAng = if Real.abs rho < 1.0e~12 then 0.0 else a * m * dlam / rho
              in
                (x0 + rho * Math.sin eAng, y0 + cot1 - rho * Math.cos eAng)
              end
          end

      | C.VanDerGrinten =>
          if Real.abs phi < 1.0e~12 then (x0 + a * dlam, y0)
          else if Real.abs dlam < 1.0e~12 orelse Real.abs (Real.abs phi - halfPi) < 1.0e~12 then
            let
              val th = safeAsin (Real.abs (2.0 * phi / pi))
              val signP = if phi < 0.0 then ~1.0 else 1.0
            in
              (x0, y0 + signP * pi * a * Math.tan (0.5 * th))
            end
          else
            let
              val th = safeAsin (Real.abs (2.0 * phi / pi))
              val aCap = 0.5 * Real.abs (pi / dlam - dlam / pi)
              val sTh = Math.sin th
              val cTh = Math.cos th
              val gCap = cTh / (sTh + cTh - 1.0)
              val pCap = gCap * (2.0 / sTh - 1.0)
              val p2 = pCap * pCap
              val u = p2 + 1.0 - 2.0 * gCap
              val v = p2 - gCap * gCap
              val (xAbs, yAbs) =
                if aCap > 1.0 then
                  let
                    val invA = 1.0 / aCap
                    val invA2 = invA * invA
                    val rad = Math.sqrt (Real.max (0.0, u + v * invA2))
                    val denom = 1.0 + p2 * invA2
                    val pMinusRad = (2.0 * gCap - 1.0 - v * invA2) / (pCap + rad)
                    val xa =
                      if p2 >= gCap then pi * a * v * invA / (pCap * rad + (p2 - gCap))
                      else pi * a * invA * ((gCap - p2) + pCap * rad) / denom
                    val ya = pi * a * (pMinusRad + pCap * gCap * invA2) / denom
                  in
                    (xa, ya)
                  end
                else
                  let
                    val a2 = aCap * aCap
                    val rad = Math.sqrt (Real.max (0.0, a2 * u + v))
                    val denom = p2 + a2
                    val xa =
                      if p2 >= gCap then pi * a * v / (pCap * rad + aCap * (p2 - gCap))
                      else pi * a * (aCap * (gCap - p2) + pCap * rad) / denom
                    val ya = pi * a * (pCap * (a2 + gCap) - aCap * rad) / denom
                  in
                    (xa, ya)
                  end
              val sx = if dlam < 0.0 then ~1.0 else 1.0
              val sy = if phi < 0.0 then ~1.0 else 1.0
            in
              (x0 + sx * xAbs, y0 + sy * yAbs)
            end

      | C.Orthographic =>
          let
            val s0 = Math.sin phi0
            val c0 = Math.cos phi0
            val s = Math.sin phi
            val c = Math.cos phi
            val cdl = Math.cos dlam
            val cosC = s0 * s + c0 * c * cdl
            val _ = if cosC < ~1.0e~12 then failDomain "Orthographic far hemisphere" else ()
          in
            (x0 + a * c * Math.sin dlam, y0 + a * (c0 * s - s0 * c * cdl))
          end

      | C.Gnomonic =>
          let
            val s0 = Math.sin phi0
            val c0 = Math.cos phi0
            val s = Math.sin phi
            val c = Math.cos phi
            val cdl = Math.cos dlam
            val cosC = s0 * s + c0 * c * cdl
            val _ = if cosC <= 1.0e~8 then failDomain "Gnomonic point at or beyond horizon" else ()
          in
            (x0 + a * c * Math.sin dlam / cosC, y0 + a * (c0 * s - s0 * c * cdl) / cosC)
          end

      | C.AzimuthalEquidistant =>
          let
            val inv = D.inverse ell {
              lat1Deg = #lat0Deg params, lon1Deg = #lon0Deg params,
              lat2Deg = latDeg, lon2Deg = lonDeg
            }
            val az = #azi1Deg inv * degToRad
            val s = #sMeters inv
          in
            (x0 + s * Math.sin az, y0 + s * Math.cos az)
          end

      | C.VerticalPerspective =>
          let
            val h = if #heightMeters params <= 0.0 then 35785831.0 else #heightMeters params
            val pVal = 1.0 + h / a
            val s0 = Math.sin phi0
            val c0 = Math.cos phi0
            val s = Math.sin phi
            val c = Math.cos phi
            val cdl = Math.cos dlam
            val cosC = s0 * s + c0 * c * cdl
            val _ = if cosC < 1.0 / pVal - 1.0e~12 then failDomain "VerticalPerspective point not visible" else ()
            val kFac = (pVal - 1.0) / (pVal - cosC)
          in
            (x0 + a * kFac * c * Math.sin dlam, y0 + a * kFac * (c0 * s - s0 * c * cdl))
          end

      | C.Geostationary =>
          let
            val h = if #heightMeters params <= 0.0 then 35785831.0 else #heightMeters params
            val rEq = a
            val rPol = b
            val rG = rEq + h
            val phiC = Math.atan ((1.0 - e2) * Math.tan phi)
            val cosPc = Math.cos phiC
            val sinPc = Math.sin phiC
            val rC = rPol / Math.sqrt (1.0 - e2 * cosPc * cosPc)
            val vx = rG - rC * cosPc * Math.cos dlam
            val vy = ~rC * cosPc * Math.sin dlam
            val vz = rC * sinPc
            (* Exact ellipsoidal horizon visibility check: rG * sx - rEq^2 >= 0 *)
            val vis = rG * (rG - vx) - rEq * rEq
            val _ = if vis < ~1.0e~9 then failDomain "Geostationary point outside Earth disk" else ()
            val sweepX = (#sweep params = SOME "x")
            val (ax, ay) =
              if sweepX then
                (Math.atan2 (vy, vx), ~(Math.atan2 (vz, Sp.hypot (vx, vy))))
              else
                (Math.atan2 (vy, Sp.hypot (vx, vz)), ~(Math.atan2 (vz, vx)))
          in
            (x0 - h * ax, y0 - h * ay)
          end

      | C.GoodeHomolosine =>
          let
            val lonD = wrapLonDeg (lonDeg - #lon0Deg params)
            val (cmDeg, _) =
              if latDeg >= 0.0 then
                if lonD <= ~40.0 then (~100.0, ~40.0) else (30.0, 180.0)
              else
                if lonD <= ~100.0 then (~160.0, ~100.0)
                else if lonD <= ~20.0 then (~60.0, ~20.0)
                else if lonD <= 80.0 then (20.0, 80.0)
                else (140.0, 180.0)
            val cmRad = cmDeg * degToRad
            val dl = (lonD - cmDeg) * degToRad
          in
            if Real.abs phi <= ighPhiJoin then
              (x0 + a * (cmRad + dl * Math.cos phi), y0 + a * phi)
            else
              let
                val th = mollweideTheta phi
                val x = x0 + a * (cmRad + (2.0 * Math.sqrt 2.0 / pi) * dl * Math.cos th)
                val yRaw = a * Math.sqrt 2.0 * Math.sin th
                val y = y0 + (if phi >= 0.0 then yRaw - a * ighYOffset else yRaw + a * ighYOffset)
              in
                (x, y)
              end
          end
    end

  (* ---- Inverse projection kernels ---- *)

  and inverseProj (ell, method, params : C.proj_params) (x, y) =
    let
      val _ = checkFinite2 (x, y, "non-finite projected coordinates")
      val _ = checkParams params
      val {a, b, f, e, e2, ep2} = ellipConsts ell
      val _ = (b, f, ep2)
      val phi0 = #lat0Deg params * degToRad
      val lam0 = #lon0Deg params * degToRad
      val phi1 = #lat1Deg params * degToRad
      val phi2 = #lat2Deg params * degToRad
      val k0 = #k0 params
      val x0 = #x0 params
      val y0 = #y0 params
      val dx = x - x0
      val dy = y - y0
      val rq = D.authalicRadius ell
      val qp = qfn (e, e2, halfPi)
      fun outDeg (lam, phi) =
        let
          val _ = checkFinite2 (lam, phi, "inverse projection non-finite result")
        in
          (wrapLonDeg (lam * radToDeg), clamp (~90.0, 90.0, phi * radToDeg))
        end
    in
      case method of
        C.TransverseMercator => tmercInverse (ell, params) (x, y)

      | C.WebMercator =>
          let
            val lam = lam0 + dx / a
            val phi = 2.0 * Math.atan (Math.exp (dy / a)) - halfPi
          in
            outDeg (lam, phi)
          end

      | C.Mercator =>
          let
            val k = if Real.abs (#lat1Deg params) > 1.0e~12 then mfn (e2, phi1) else k0
            val _ = if Real.abs k < 1.0e~12 then failDomain "Mercator singular at polar standard parallel" else ()
            val lam = lam0 + dx / (a * k)
            val phi = invIsometricLat (e, dy / (a * k))
          in
            outDeg (lam, phi)
          end

      | C.LambertConformalConic =>
          let
            val p1 = if Real.== (phi1, 0.0) andalso Real.== (phi2, 0.0) then phi0 else phi1
            val p2 = if Real.== (phi2, 0.0) then p1 else phi2
            val _ =
              if Real.abs (Real.abs p1 - halfPi) < 1.0e~10
                 orelse Real.abs (Real.abs p2 - halfPi) < 1.0e~10
              then failDomain "LCC singular at polar standard parallel"
              else ()
            val m1 = mfn (e2, p1)
            val t1 = tsfn (e, p1)
            val n =
              if Real.abs (p1 - p2) < 1.0e~11 then Math.sin p1
              else
                let val m2 = mfn (e2, p2) val t2 = tsfn (e, p2) in
                  (Math.ln m1 - Math.ln m2) / (Math.ln t1 - Math.ln t2)
                end
          in
            if Real.abs n < 1.0e~10 then
              if Real.abs (#lat0Deg params) > 89.999999 then
                failDomain "LCC cylindrical limit singular near poles"
              else
                let
                  val k = m1 * k0
                  val psi0 = if Real.abs phi0 < 1.0e~15 then 0.0 else isometricLat (e, phi0)
                  val lam = lam0 + dx / (a * k)
                  val phi = invIsometricLat (e, dy / (a * k) + psi0)
                in
                  outDeg (lam, phi)
                end
            else
              let
                val _ =
                  if (n > 0.0 andalso phi0 < ~halfPi + 1.0e~10)
                     orelse (n < 0.0 andalso phi0 > halfPi - 1.0e~10)
                  then failDomain "LCC origin at opposite pole"
                  else ()
                val fFac = (m1 * k0) / (n * Math.pow (t1, n))
                val t0 = if Real.abs (Real.abs phi0 - halfPi) < 1.0e~12 then 0.0
                         else tsfn (e, phi0)
                val rho0 = if Real.== (t0, 0.0) then 0.0
                           else a * fFac * Math.pow (t0, n)
                val yd = rho0 - dy
                val sgn = if n < 0.0 then ~1.0 else 1.0
                val rho = sgn * Sp.hypot (dx, yd)
              in
                if Real.abs rho < 1.0e~12 then
                  (wrapLonDeg (#lon0Deg params), if n > 0.0 then 90.0 else ~90.0)
                else
                  let
                    val t = Math.pow (rho / (a * fFac), 1.0 / n)
                    val theta = Math.atan2 (sgn * dx, sgn * yd)
                    val lam = lam0 + theta / n
                    val phi = invTsfn (e, t)
                  in
                    outDeg (lam, phi)
                  end
              end
          end

      | C.AlbersEqualArea =>
          let
            val p1 = phi1
            val p2 = phi2
            val m1 = mfn (e2, p1)
            val q1 = qfn (e, e2, p1)
            val q0 = qfn (e, e2, phi0)
            val n =
              if Real.abs (p1 - p2) < 1.0e~11 then Math.sin p1
              else
                let val m2 = mfn (e2, p2) val q2 = qfn (e, e2, p2) in
                  (m1 * m1 - m2 * m2) / (q2 - q1)
                end
          in
            if Real.abs n < 1.0e~10 then
              if Real.abs m1 < 1.0e~12 then failDomain "AlbersEqualArea singular standard parallels"
              else
                let
                  val q = q0 + 2.0 * dy * m1 / a
                  val _ = if Real.abs q > Real.abs qp + 1.0e~9 then failDomain "Albers inverse out of domain" else ()
                in
                  outDeg (lam0 + dx / (a * m1), invQfn (e, e2, clamp (~qp, qp, q)))
                end
            else
              let
                val cCap = m1 * m1 + n * q1
                val rho0 = a * Math.sqrt (Real.max (0.0, cCap - n * q0)) / n
                val yd = rho0 - dy
                val sgn = if n < 0.0 then ~1.0 else 1.0
                val rho = Sp.hypot (dx, yd)
                val q = (cCap - (rho * n / a) * (rho * n / a)) / n
                val _ = if Real.abs q > Real.abs qp + 1.0e~9 then failDomain "Albers inverse out of domain" else ()
                val theta = if Real.abs rho < 1.0e~12 then 0.0 else Math.atan2 (sgn * dx, sgn * yd)
                val lam = lam0 + theta / n
                val phi = invQfn (e, e2, clamp (~qp, qp, q))
              in
                outDeg (lam, phi)
              end
          end

      | C.PolarStereographic =>
          let
            val south = #south params orelse #lat0Deg params < 0.0
            val sgn = if south then ~1.0 else 1.0
            val rho = Sp.hypot (dx, dy)
            val hasTs = Real.abs (#lat1Deg params) > 1.0e~12 andalso Real.abs (Real.abs (#lat1Deg params) - 90.0) > 1.0e~12
            val t =
              if hasTs then
                let
                  val pTs = Real.abs phi1
                  val mTs = mfn (e2, pTs)
                  val tTs = tsfn (e, pTs)
                in
                  rho * tTs / (a * mTs)
                end
              else
                let
                  val c0 = Math.sqrt (Math.pow (1.0 + e, 1.0 + e) * Math.pow (1.0 - e, 1.0 - e))
                in
                  rho * c0 / (2.0 * a * k0)
                end
            val phiC = invTsfn (e, t)
            val lam =
              if Real.abs rho < 1.0e~12 then lam0
              else lam0 + sgn * Math.atan2 (sgn * dx, ~(sgn * dy))
          in
            outDeg (lam, sgn * phiC)
          end

      | C.Stereographic =>
          let
            val rho = Sp.hypot (dx, dy)
          in
            if Real.abs rho < 1.0e~12 then outDeg (lam0, phi0)
            else
              let
                val chi0 = conformalLat (e, phi0)
                val cosChi0 = Math.cos chi0
                val sinChi0 = Math.sin chi0
                val m0 = mfn (e2, phi0)
                val bigA = if Real.abs cosChi0 < 1.0e~12 then 2.0 * a * k0 / Math.sqrt (Math.pow (1.0 + e, 1.0 + e) * Math.pow (1.0 - e, 1.0 - e))
                           else 2.0 * a * k0 * m0 / cosChi0
                val ce = 2.0 * Math.atan (rho / bigA)
                val sinCe = Math.sin ce
                val cosCe = Math.cos ce
                val sinChi = cosCe * sinChi0 + (dy * sinCe * cosChi0 / rho)
                val chi = safeAsin sinChi
                val lam = lam0 + Math.atan2 (dx * sinCe, rho * cosChi0 * cosCe - dy * sinChi0 * sinCe)
                val phi = invConformalLat (e, chi)
              in
                outDeg (lam, phi)
              end
          end

      | C.ObliqueStereographic =>
          if Real.abs (Real.abs phi0 - halfPi) < 1.0e~10 then
            inverseProj (ell, C.PolarStereographic, {
              lat0Deg = #lat0Deg params,
              lon0Deg = #lon0Deg params,
              lat1Deg = 0.0,
              lat2Deg = 0.0,
              k0 = #k0 params,
              x0 = #x0 params,
              y0 = #y0 params,
              aziDeg = #aziDeg params,
              rectifiedGridAngleDeg = #rectifiedGridAngleDeg params,
              heightMeters = #heightMeters params,
              south = phi0 < 0.0,
              zone = #zone params,
              noUoff = #noUoff params,
              sweep = #sweep params
            }) (x, y)
          else
          let
            val rho = Sp.hypot (dx, dy)
          in
            if Real.abs rho < 1.0e~12 then outDeg (lam0, phi0)
            else
              let
                val n = Math.sqrt (1.0 + e2 * Math.pow (Math.cos phi0, 4.0) / (1.0 - e2))
                val rSph = a * Math.sqrt (1.0 - e2) / (1.0 - e2 * Math.sin phi0 * Math.sin phi0)
                val sinPhi0 = Math.sin phi0
                val sinChi0 = sinPhi0 / n
                val chi0 = safeAsin sinChi0
                val cosChi0 = Math.cos chi0
                val w1 = Math.pow ((1.0 + sinPhi0) / (1.0 - sinPhi0) *
                  Math.pow ((1.0 - e * sinPhi0) / (1.0 + e * sinPhi0), e), n)
                val cFac = ((n + sinPhi0) / (n - sinPhi0)) / w1
                val i = 2.0 * Math.atan (rho / (2.0 * rSph * k0))
                val sinI = Math.sin i
                val cosI = Math.cos i
                val sinChi = cosI * sinChi0 + (dy * sinI * cosChi0 / rho)
                val bigLam = Math.atan2 (dx * sinI, rho * cosChi0 * cosI - dy * sinChi0 * sinI)
                val lam = lam0 + bigLam / n
                val phi =
                  if Real.abs sinChi >= 1.0 - 1.0e~14 then
                    Real.copySign (halfPi, sinChi)
                  else
                    let
                      val psiTarget = (Math.ln ((1.0 + sinChi) / (1.0 - sinChi)) - Math.ln cFac) / (2.0 * n)
                    in
                      invIsometricLat (e, psiTarget)
                    end
              in
                outDeg (lam, phi)
              end
          end

      | C.LambertAzimuthalEqualArea =>
          let
            val sinB0 = clamp (~1.0, 1.0, qfn (e, e2, phi0) / qp)
            val beta0 = safeAsin sinB0
            val cosB0 = Math.cos beta0
            val dFac = if Real.abs cosB0 < 1.0e~12 then 1.0
                       else a * mfn (e2, phi0) / (rq * cosB0)
            val xd = dx / dFac
            val yd = dy * dFac
            val rho = Sp.hypot (xd, yd)
          in
            if Real.abs rho < 1.0e~12 then outDeg (lam0, phi0)
            else
              let
                val sCe = rho / (2.0 * rq)
                val _ = if sCe > 1.0 + 1.0e~9 then failDomain "LAEA inverse out of disk" else ()
                val ce = 2.0 * safeAsin (clamp (~1.0, 1.0, sCe))
                val cosCe = Math.cos ce
                val sinCe = Math.sin ce
                val sinB = cosCe * sinB0 + (yd * sinCe * cosB0 / rho)
                val lam = lam0 + Math.atan2 (xd * sinCe, rho * cosB0 * cosCe - yd * sinB0 * sinCe)
                val phi = invQfn (e, e2, clamp (~qp, qp, qp * sinB))
              in
                outDeg (lam, phi)
              end
          end

      | C.CylindricalEqualArea =>
          let
            val k = mfn (e2, phi1)
            val _ = if Real.abs k < 1.0e~12 then failDomain "CylindricalEqualArea singular at polar standard parallel" else ()
            val q = 2.0 * dy * k / a
            val _ = if Real.abs q > Real.abs qp + 1.0e~9 then failDomain "CEA inverse |y| out of bounds" else ()
          in
            outDeg (lam0 + dx / (a * k), invQfn (e, e2, clamp (~qp, qp, q)))
          end

      | C.GallPeters =>
          let
            val k = mfn (e2, 45.0 * degToRad)
            val q = 2.0 * dy * k / a
            val _ = if Real.abs q > Real.abs qp + 1.0e~9 then failDomain "GallPeters inverse |y| out of bounds" else ()
          in
            outDeg (lam0 + dx / (a * k), invQfn (e, e2, clamp (~qp, qp, q)))
          end

      | C.Behrmann =>
          let
            val k = mfn (e2, 30.0 * degToRad)
            val q = 2.0 * dy * k / a
            val _ = if Real.abs q > Real.abs qp + 1.0e~9 then failDomain "Behrmann inverse |y| out of bounds" else ()
          in
            outDeg (lam0 + dx / (a * k), invQfn (e, e2, clamp (~qp, qp, q)))
          end

      | C.ObliqueMercator =>
          let
            val _ =
              if Real.abs (Real.abs phi0 - halfPi) < 1.0e~10
              then failDomain "ObliqueMercator singular at polar origin"
              else ()
            val azi = #aziDeg params * degToRad
            val gamma = (if Real.== (#rectifiedGridAngleDeg params, 0.0) andalso not (Real.== (#aziDeg params, 0.0))
                         then #aziDeg params else #rectifiedGridAngleDeg params) * degToRad
            val sinPhi0 = Math.sin phi0
            val cosPhi0 = Math.cos phi0
            val bCap = Math.sqrt (1.0 + e2 * Math.pow (cosPhi0, 4.0) / (1.0 - e2))
            val aCap = a * bCap * k0 * Math.sqrt (1.0 - e2) / (1.0 - e2 * sinPhi0 * sinPhi0)
            val t0 = tsfn (e, phi0)
            val dCap = bCap * Math.sqrt (1.0 - e2) / (cosPhi0 * Math.sqrt (1.0 - e2 * sinPhi0 * sinPhi0))
            val d2 = Real.max (1.0, dCap * dCap)
            val fCap = if phi0 >= 0.0 then dCap + Math.sqrt (d2 - 1.0) else dCap - Math.sqrt (d2 - 1.0)
            val eCap = fCap * Math.pow (t0, bCap)
            val gCap = 0.5 * (fCap - 1.0 / fCap)
            val gamma0 = safeAsin (Math.sin azi / dCap)
            val lamC = lam0 - (if Real.abs gCap < 1.0e~15 then 0.0 else safeAsin (gCap * Math.tan gamma0) / bCap)
            val uC =
              if #noUoff params then 0.0
              else (aCap / bCap) * Math.atan2 (Math.sqrt (d2 - 1.0), Math.cos azi) * (if phi0 < 0.0 then ~1.0 else 1.0)
            val cg = Math.cos gamma
            val sg = Math.sin gamma
            val vProj = dx * cg - dy * sg
            val uProj = dy * cg + dx * sg + uC
            val q = Math.exp (~bCap * vProj / aCap)
            val s = 0.5 * (q - 1.0 / q)
            val tU = 0.5 * (q + 1.0 / q)
            val v = Math.sin (bCap * uProj / aCap)
            val uVal = (v * Math.cos gamma0 + s * Math.sin gamma0) / tU
            val t =
              if Real.abs (Real.abs uVal - 1.0) < 1.0e~12 then 0.0
              else Math.pow (eCap / Math.sqrt ((1.0 + uVal) / (1.0 - uVal)), 1.0 / bCap)
            val phi = if Real.== (t, 0.0) then Real.copySign (halfPi, uVal) else invTsfn (e, t)
            val lam = lamC - Math.atan2 (s * Math.cos gamma0 - v * Math.sin gamma0,
                                         Math.cos (bCap * uProj / aCap)) / bCap
          in
            outDeg (lam, phi)
          end

      | C.SwissObliqueMercator =>
          let
            val _ =
              if Real.abs (Real.abs phi0 - halfPi) < 1.0e~10
              then failDomain "SwissObliqueMercator singular at polar origin"
              else ()
            val sinPhi0 = Math.sin phi0
            val cosPhi0 = Math.cos phi0
            val c = Math.sqrt (1.0 + e2 * Math.pow (cosPhi0, 4.0) / (1.0 - e2))
            val rSph = a * Math.sqrt (1.0 - e2) / (1.0 - e2 * sinPhi0 * sinPhi0)
            val phiC = safeAsin (sinPhi0 / c)
            val alpha = Math.ln (Math.tan (0.25 * pi + 0.5 * phiC)) -
                        c * (Math.ln (Math.tan (0.25 * pi + 0.5 * phi0)) - 0.5 * e * Math.ln ((1.0 + e * sinPhi0) / (1.0 - e * sinPhi0)))
            val lBar = dx / (k0 * rSph)
            val bBar = 2.0 * Math.atan (Math.exp (dy / (k0 * rSph))) - halfPi
            val bAngle = safeAsin (Math.cos phiC * Math.sin bBar + Math.sin phiC * Math.cos bBar * Math.cos lBar)
            val lAngle = Math.atan2 (Math.cos bBar * Math.sin lBar,
                                     Math.cos phiC * Math.cos bBar * Math.cos lBar - Math.sin phiC * Math.sin bBar)
            val lam = lam0 + lAngle / c
            val phi =
              if Real.abs (Real.abs bAngle - halfPi) < 1.0e~12 then
                Real.copySign (halfPi, bAngle)
              else
                let
                  val sVal = Math.ln (Math.tan (0.25 * pi + 0.5 * bAngle))
                  val psi = (sVal - alpha) / c
                in
                  invIsometricLat (e, psi)
                end
          in
            outDeg (lam, phi)
          end

      | C.CassiniSoldner =>
          let
            val m0 = meridionalArc (ell, phi0)
            val m1 = m0 + dy
            val phi1p = invMeridionalArc (ell, m1)
            val sinP1 = Math.sin phi1p
            val cosP1 = Math.cos phi1p
            val tanP1 = if Real.abs cosP1 < 1.0e~12 then 0.0 else sinP1 / cosP1
            val nu1 = a / Math.sqrt (1.0 - e2 * sinP1 * sinP1)
            val rho1 = a * (1.0 - e2) / Math.pow (1.0 - e2 * sinP1 * sinP1, 1.5)
            val d1 = dx / nu1
            val d2 = d1 * d1
            val t1 = tanP1 * tanP1
            val phi = phi1p - (nu1 * tanP1 / rho1) * (0.5 * d2 - (1.0 + 3.0 * t1) * d2 * d2 / 24.0)
            val lam =
              if Real.abs cosP1 < 1.0e~12 then lam0
              else lam0 + (d1 - t1 * d2 * d1 / 3.0 + (1.0 + 3.0 * t1) * t1 * d2 * d2 * d1 / 15.0) / cosP1
          in
            outDeg (lam, phi)
          end

      | C.Polyconic =>
          let
            val m0 = meridionalArc (ell, phi0)
            val mTarget = m0 + dy
            val mMax = meridionalArc (ell, halfPi)
          in
            if Real.abs mTarget < 1.0e~10 then outDeg (lam0 + dx / a, 0.0)
            else if Real.abs dx < 1.0e~10 andalso Real.abs (Real.abs mTarget - mMax) < 1.0e~8 then
              outDeg (lam0, Real.copySign (halfPi, mTarget))
            else
              let
                val bSq = (dx * dx + mTarget * mTarget) / (a * a)
                val bVal = mTarget / a
                fun iter (0, phi) = phi
                  | iter (k, phi) =
                      let
                        val sp = Math.sin phi
                        val cp = Math.cos phi
                        val tp = sp / cp
                        val w = Math.sqrt (1.0 - e2 * sp * sp)
                        val ma = meridionalArc (ell, phi) / a
                        val mp = (1.0 - e2) / (w * w * w)
                        val cVal = w * tp
                        val dCdPhi = (w / (cp * cp)) - (e2 * sp * sp) / w
                        val ma2 = ma * ma
                        val qTerm = ma2 - 2.0 * bVal * ma + bSq
                        val num = (ma - bVal) + 0.5 * cVal * qTerm
                        val den = mp * (1.0 + cVal * (ma - bVal)) + 0.5 * dCdPhi * qTerm
                      in
                        if Real.abs den < 1.0e~15 then phi
                        else
                          let
                            val dphi = num / den
                            val phi' = clamp (~halfPi + 1.0e~9, halfPi - 1.0e~9, phi - dphi)
                          in
                            if Real.abs dphi < 1.0e~13 then phi' else iter (k - 1, phi')
                          end
                      end
                val phi = iter (20, clamp (~1.4, 1.4, bVal))
                val dlam =
                  if Real.abs phi < 1.0e~10 then dx / a
                  else
                    let
                      val sp = Math.sin phi
                      val nu = a / Math.sqrt (1.0 - e2 * sp * sp)
                      val cotP = Math.cos phi / sp
                      val mPhi = meridionalArc (ell, phi)
                      val sgn = if phi < 0.0 then ~1.0 else 1.0
                      val eAng = Math.atan2 (sgn * dx, sgn * (nu * cotP - (mTarget - mPhi)))
                    in
                      eAng / sp
                    end
              in
                outDeg (lam0 + dlam, phi)
              end
          end

      | C.EquidistantConic =>
          let
            val p1 = phi1
            val p2 = phi2
            val m1 = mfn (e2, p1)
            val g1 = meridionalArc (ell, p1)
            val g0 = meridionalArc (ell, phi0)
            val n =
              if Real.abs (p1 - p2) < 1.0e~11 then Math.sin p1
              else
                let val m2 = mfn (e2, p2) val g2 = meridionalArc (ell, p2) in
                  (a * (m1 - m2)) / (g2 - g1)
                end
          in
            if Real.abs n < 1.0e~10 then
              outDeg (lam0 + dx / (a * m1), invMeridionalArc (ell, g0 + dy))
            else
              let
                val capG = m1 / n + g1 / a
                val rho0 = a * capG - g0
                val yd = rho0 - dy
                val sgn = if n < 0.0 then ~1.0 else 1.0
                val rho = sgn * Sp.hypot (dx, yd)
                val g = a * capG - rho
                val phi = invMeridionalArc (ell, g)
                val theta = if Real.abs rho < 1.0e~12 then 0.0 else Math.atan2 (sgn * dx, sgn * yd)
                val lam = lam0 + theta / n
              in
                outDeg (lam, phi)
              end
          end

      | C.Krovak =>
          let
            val p0 = if Real.== (phi0, 0.0) then 49.5 * degToRad else phi0
            val _ =
              if Real.abs (Real.abs p0 - halfPi) < 1.0e~10
              then failDomain "Krovak singular at polar origin"
              else ()
            val l0 = if Real.== (lam0, 0.0) then 24.83333333333333 * degToRad else lam0
            val sinP0 = Math.sin p0
            val cosP0 = Math.cos p0
            val bigB = Math.sqrt (1.0 + e2 * Math.pow (cosP0, 4.0) / (1.0 - e2))
            val rSph = a * Math.sqrt (1.0 - e2) / (1.0 - e2 * sinP0 * sinP0)
            val g0 = safeAsin (sinP0 / bigB)
            val t0 = Math.tan (0.25 * pi + 0.5 * p0) * Math.pow ((1.0 + e * sinP0) / (1.0 - e * sinP0), ~0.5 * e)
            val kFac = Math.tan (0.25 * pi + 0.5 * g0) / Math.pow (t0, bigB)
            val s0 = 78.5 * degToRad
            val nCone = Math.sin s0
            val rho0 = k0 * rSph / Math.tan s0
            val alphaQ = (if Real.== (#aziDeg params, 0.0) then 30.28813975277778 else #aziDeg params) * degToRad
            val (xp, yp) = if #south params then (dx, dy) else (~dx, ~dy)
            val rho = Sp.hypot (xp, yp)
          in
            if Real.abs rho < 1.0e~12 then outDeg (l0, 90.0 * degToRad)
            else
              let
                val theta = Math.atan2 (xp, yp)
                val d = theta / nCone
                val s = 2.0 * Math.atan (Math.tan (0.25 * pi + 0.5 * s0) / Math.pow (rho / rho0, 1.0 / nCone)) - halfPi
                val uSph = safeAsin (Math.cos alphaQ * Math.sin s - Math.sin alphaQ * Math.cos s * Math.cos d)
                val vSph = Math.atan2 (Math.cos s * Math.sin d,
                                       Math.cos alphaQ * Math.cos s * Math.cos d + Math.sin alphaQ * Math.sin s)
                val lam = l0 - vSph / bigB
                val phi =
                  if Real.abs (Real.abs uSph - halfPi) < 1.0e~12 then
                    Real.copySign (halfPi, uSph)
                  else
                    let
                      val tTarget = Math.pow (Math.tan (0.25 * pi + 0.5 * uSph) / kFac, 1.0 / bigB)
                    in
                      invTsfn (e, 1.0 / tTarget)
                    end
              in
                outDeg (lam, phi)
              end
          end

      | C.Sinusoidal =>
          let
            val phi = invMeridionalArc (ell, dy)
            val _ = if Real.abs (Real.abs phi - halfPi) < 1.0e~10 then () else ()
            val sinP = Math.sin phi
            val nu = a / Math.sqrt (1.0 - e2 * sinP * sinP)
            val cosP = Math.cos phi
            val lam = if Real.abs cosP < 1.0e~12 then lam0 else lam0 + dx / (nu * cosP)
            val _ = if Real.abs (lam - lam0) > pi + 1.0e~7 then failDomain "Sinusoidal inverse outside map" else ()
          in
            outDeg (lam, phi)
          end

      | C.Equirectangular =>
          let
            val c1 = Math.cos phi1
            val _ = if Real.abs c1 < 1.0e~12 then failDomain "Equirectangular singular at polar standard parallel" else ()
            val phi = phi0 + dy / a
            val _ = if Real.abs phi > halfPi + 1.0e~9 then failDomain "Equirectangular inverse |y| out of bounds" else ()
          in
            outDeg (lam0 + dx / (a * c1), clamp (~halfPi, halfPi, phi))
          end

      | C.EqualEarth =>
          let
            val a1 = 1.340264
            val a2 = ~0.081106
            val a3 = 0.000893
            val a4 = 0.003796
            val yNorm = dy / rq
            val _ = if Real.abs yNorm > 1.3173627591574131 + 1.0e~9 then failDomain "EqualEarth inverse |y| out of bounds" else ()
            fun iter (0, th) = th
              | iter (k, th) =
                  let
                    val th2 = th * th
                    val th6 = th2 * th2 * th2
                    val th8 = th6 * th2
                    val f = th * (a1 + a2 * th2 + a3 * th6 + a4 * th8) - yNorm
                    val df = a1 + 3.0 * a2 * th2 + 7.0 * a3 * th6 + 9.0 * a4 * th8
                    val d = f / df
                    val th' = clamp (~halfPi, halfPi, th - d)
                  in
                    if Real.abs d < 1.0e~13 then th' else iter (k - 1, th')
                  end
            val th = iter (15, clamp (~1.05, 1.05, yNorm / a1))
            val th2 = th * th
            val th6 = th2 * th2 * th2
            val th8 = th6 * th2
            val dFac = a1 + 3.0 * a2 * th2 + 7.0 * a3 * th6 + 9.0 * a4 * th8
            val dlam = 3.0 * dx * dFac / (rq * 2.0 * Math.sqrt 3.0 * Math.cos th)
            val _ = if Real.abs dlam > pi + 1.0e~7 then failDomain "EqualEarth inverse |x| out of bounds" else ()
            val sinB = 2.0 * Math.sin th / Math.sqrt 3.0
            val _ = if Real.abs sinB > 1.0 + 1.0e~9 then failDomain "EqualEarth inverse sinB out of bounds" else ()
            val phi = invQfn (e, e2, clamp (~qp, qp, qp * sinB))
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.NaturalEarth =>
          let
            val yNorm = dy / a
            val _ = if Real.abs yNorm > 1.4223905067305960 + 1.0e~9 then failDomain "NaturalEarth inverse |y| out of bounds" else ()
            fun iter (0, phi) = phi
              | iter (k, phi) =
                  let
                    val p2 = phi * phi
                    val p4 = p2 * p2
                    val p6 = p4 * p2
                    val p8 = p4 * p4
                    val p10 = p4 * p6
                    val f = phi * (1.007226 + 0.015085 * p2 - 0.044475 * p6 + 0.028874 * p8 - 0.005916 * p10) - yNorm
                    val df = 1.007226 + 3.0 * 0.015085 * p2 - 7.0 * 0.044475 * p6 + 9.0 * 0.028874 * p8 - 11.0 * 0.005916 * p10
                    val d = f / df
                    val phi' = clamp (~halfPi, halfPi, phi - d)
                  in
                    if Real.abs d < 1.0e~13 then phi' else iter (k - 1, phi')
                  end
            val phi = iter (20, clamp (~halfPi, halfPi, yNorm))
            val p2 = phi * phi
            val p4 = p2 * p2
            val p6 = p4 * p2
            val p10 = p4 * p6
            val lFac = 0.870700 - 0.131979 * p2 - 0.013791 * p4 + 0.003971 * p10 - 0.001529 * p6 * p6
            val dlam = dx / (a * lFac)
            val _ = if Real.abs dlam > pi + 1.0e~7 then failDomain "NaturalEarth inverse |x| out of bounds" else ()
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.Robinson =>
          let
            val yAbs = Real.abs (dy / (a * 1.3523))
            val _ = if yAbs > 1.0 + 1.0e~9 then failDomain "Robinson inverse |y| out of bounds" else ()
            val yTarget = clamp (0.0, 1.0, yAbs)
            fun iter (0, deg) = deg
              | iter (k, deg) =
                  let
                    val (yv, dyv) = robYAndDeriv deg
                  in
                    if Real.abs dyv < 1.0e~14 then deg
                    else
                      let
                        val d = (yv - yTarget) / dyv
                        val deg' = clamp (0.0, 90.0, deg - d)
                      in
                        if Real.abs d < 1.0e~12 then deg' else iter (k - 1, deg')
                      end
                  end
            val degAbs = iter (15, clamp (0.0, 90.0, yTarget * 90.0))
            val rx = robXOf degAbs
            val dlam = dx / (a * 0.8487 * rx)
            val _ = if Real.abs dlam > pi + 1.0e~7 then failDomain "Robinson inverse |x| out of bounds" else ()
            val phi = (if dy < 0.0 then ~degAbs else degAbs) * degToRad
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.WinkelTripel =>
          let
            val p1 = if Real.== (#lat1Deg params, 0.0) then Math.acos (2.0 / pi) else phi1
            val xt = dx / a
            val yt = dy / a
            val (dlam, phi) = newton2dInverse (fn (l, p) => wintriFwdSphere (p1, l, p),
              xt, yt, clamp (~pi, pi, xt / (0.5 * (Math.cos p1 + 1.0))), clamp (~halfPi, halfPi, yt))
            val _ = if Real.abs dlam > pi + 1.0e~6 then failDomain "WinkelTripel inverse outside map" else ()
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.Mollweide =>
          let
            val sinTh = dy / (rq * Math.sqrt 2.0)
            val _ = if Real.abs sinTh > 1.0 + 1.0e~9 then failDomain "Mollweide inverse |y| out of bounds" else ()
            val th = safeAsin (clamp (~1.0, 1.0, sinTh))
            val cosTh = Math.cos th
            val dlam = if Real.abs cosTh < 1.0e~12 then 0.0 else pi * dx / (2.0 * Math.sqrt 2.0 * rq * cosTh)
            val _ = if Real.abs dlam > pi + 1.0e~7 then failDomain "Mollweide inverse |x| out of bounds" else ()
            val sinB = clamp (~1.0, 1.0, (2.0 * th + Math.sin (2.0 * th)) / pi)
            val phi = invQfn (e, e2, clamp (~qp, qp, qp * sinB))
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.EckertIV =>
          let
            val sinTh = dy / (2.0 * a * Math.sqrt (pi / (4.0 + pi)))
            val _ = if Real.abs sinTh > 1.0 + 1.0e~9 then failDomain "EckertIV inverse |y| out of bounds" else ()
            val th = safeAsin (clamp (~1.0, 1.0, sinTh))
            val cosTh = Math.cos th
            val dlam = dx / (a * (2.0 / Math.sqrt (pi * (4.0 + pi))) * (1.0 + cosTh))
            val _ = if Real.abs dlam > pi + 1.0e~7 then failDomain "EckertIV inverse |x| out of bounds" else ()
            val phi = safeAsin ((th + sinTh * cosTh + 2.0 * sinTh) / (2.0 + 0.5 * pi))
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.EckertVI =>
          let
            val den = Math.sqrt (2.0 + pi)
            val th = 0.5 * dy * den / a
            val _ = if Real.abs th > halfPi + 1.0e~9 then failDomain "EckertVI inverse |y| out of bounds" else ()
            val thC = clamp (~halfPi, halfPi, th)
            val dlam = dx * den / (a * (1.0 + Math.cos thC))
            val _ = if Real.abs dlam > pi + 1.0e~7 then failDomain "EckertVI inverse |x| out of bounds" else ()
            val phi = safeAsin ((thC + Math.sin thC) / (1.0 + 0.5 * pi))
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.WagnerIV =>
          let
            val cp = 2.0 * pi / 3.0 + 0.5 * Math.sqrt 3.0
            val sinTh = dy / (a * 1.5654814159993375)
            val _ = if Real.abs sinTh > Math.sqrt 3.0 * 0.5 + 1.0e~9 then failDomain "WagnerIV inverse |y| out of bounds" else ()
            val th = safeAsin (clamp (~1.0, 1.0, sinTh))
            val dlam = dx / (a * 0.8630951398862577 * Math.cos th)
            val _ = if Real.abs dlam > pi + 1.0e~7 then failDomain "WagnerIV inverse |x| out of bounds" else ()
            val phi = safeAsin ((2.0 * th + Math.sin (2.0 * th)) / cp)
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.WagnerVII =>
          let
            val u = dx / (a * 2.66723)
            val v = dy / (a * 1.24104)
            val r2 = u * u + v * v
            val _ = if r2 >= 4.0 then failDomain "WagnerVII inverse outside domain" else ()
            val c = 1.0 - 0.5 * r2
            val dFac = 1.0 / Math.sqrt (1.0 - 0.25 * r2)
            val sinP = (v / dFac) / 0.90630778703664996
            val _ = if Real.abs sinP > 1.0 + 1.0e~9 then failDomain "WagnerVII inverse latitude out of bounds" else ()
            val phi = safeAsin (clamp (~1.0, 1.0, sinP))
            val dlam = 3.0 * Math.atan2 (u / dFac, c)
            val _ = if Real.abs dlam > pi + 1.0e~7 then failDomain "WagnerVII inverse |x| out of bounds" else ()
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.Hammer =>
          let
            val xx = dx / (4.0 * a)
            val yy = dy / (2.0 * a)
            val z2 = 1.0 - xx * xx - yy * yy
            val _ = if z2 < 0.5 - 1.0e~9 then failDomain "Hammer inverse outside ellipse" else ()
            val z = Math.sqrt (Real.max (0.0, z2))
            val lam = lam0 + 2.0 * Math.atan2 (z * dx, 2.0 * a * (2.0 * z2 - 1.0))
            val phi = safeAsin (z * dy / a)
          in
            outDeg (lam, phi)
          end

      | C.Aitoff =>
          let
            val xt = dx / a
            val yt = dy / a
            val _ = if (xt / pi) * (xt / pi) + (yt / halfPi) * (yt / halfPi) > 1.0 + 1.0e~6
                    then failDomain "Aitoff inverse outside ellipse" else ()
            val (dlam, phi) = newton2dInverse (aitoffFwdSphere, xt, yt,
              clamp (~pi, pi, xt), clamp (~halfPi, halfPi, yt))
            val _ = if Real.abs dlam > pi + 1.0e~6 then failDomain "Aitoff inverse outside map" else ()
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.KavrayskiyVII =>
          let
            val phi = dy / a
            val _ = if Real.abs phi > halfPi + 1.0e~9 then failDomain "KavrayskiyVII inverse |y| out of bounds" else ()
            val phiC = clamp (~halfPi, halfPi, phi)
            val root = Math.sqrt (Real.max (1.0e~15, (pi * pi) / 3.0 - phiC * phiC))
            val dlam = dx / (a * (1.5 / pi) * root)
            val _ = if Real.abs dlam > pi + 1.0e~7 then failDomain "KavrayskiyVII inverse |x| out of bounds" else ()
          in
            outDeg (lam0 + dlam, phiC)
          end

      | C.Bonne =>
          let
            val p1 = if Real.== (#lat1Deg params, 0.0) then 40.0 * degToRad else phi1
          in
            if Real.abs p1 < 1.0e~10 then
              inverseProj (ell, C.Sinusoidal, params) (x, y)
            else
              let
                val m1 = mfn (e2, p1)
                val g1 = meridionalArc (ell, p1)
                val cot1 = a * m1 / Math.sin p1
                val yd = cot1 - dy
                val sgn = if p1 < 0.0 then ~1.0 else 1.0
                val rho = sgn * Sp.hypot (dx, yd)
                val g = cot1 + g1 - rho
                val phi = invMeridionalArc (ell, g)
                val m = mfn (e2, phi)
                val eAng = if Real.abs rho < 1.0e~12 then 0.0 else Math.atan2 (sgn * dx, sgn * yd)
                val dlam = if Real.abs m < 1.0e~12 then 0.0 else rho * eAng / (a * m)
                val _ = if Real.abs dlam > pi + 1.0e~7 then failDomain "Bonne inverse outside map" else ()
              in
                outDeg (lam0 + dlam, phi)
              end
          end

      | C.VanDerGrinten =>
          let
            val xN = dx / (pi * a)
            val yN = dy / (pi * a)
            val r2 = xN * xN + yN * yN
            val _ = if r2 > 1.0 + 1.0e~6 then failDomain "VanDerGrinten inverse outside circle" else ()
          in
            if Real.abs yN < 1.0e~12 then outDeg (lam0 + dx / a, 0.0)
            else if Real.abs xN < 1.0e~12 then
              let val phi = 0.5 * pi * Real.copySign (Math.sin (2.0 * Math.atan (Real.abs yN)), yN) in
                outDeg (lam0, phi)
              end
            else
              let
                val x2 = xN * xN
                val y2 = yN * yN
                val c1 = ~(Real.abs yN) * (1.0 + r2)
                val c2 = c1 - 2.0 * y2 + x2
                val c3 = ~2.0 * c1 + 1.0 + 2.0 * y2 + r2 * r2
                val d = y2 / c3 + (2.0 * c2 * c2 * c2 / (c3 * c3 * c3) - 9.0 * c1 * c2 / (c3 * c3)) / 27.0
                val a1 = (c1 - c2 * c2 / (3.0 * c3)) / c3
                val m1 = 2.0 * Math.sqrt (Real.max (0.0, ~a1 / 3.0))
                val th1 = (1.0 / 3.0) * safeAcos (3.0 * d / (a1 * m1))
                val phi = Real.copySign (pi * (~m1 * Math.cos (th1 + pi / 3.0) - c2 / (3.0 * c3)), yN)
                val oneMinusR2 = 1.0 - r2
                val root = Sp.hypot (oneMinusR2, 2.0 * xN)
                val dlam =
                  if oneMinusR2 >= 0.0 then pi * (2.0 * xN) / (oneMinusR2 + root)
                  else pi * (r2 - 1.0 + root) / (2.0 * xN)
              in
                outDeg (lam0 + dlam, phi)
              end
          end

      | C.Orthographic =>
          let
            val rho = Sp.hypot (dx, dy)
            val _ = if rho > a + 1.0e~6 then failDomain "Orthographic inverse outside disk" else ()
          in
            if Real.abs rho < 1.0e~12 then outDeg (lam0, phi0)
            else
              let
                val sinC = clamp (~1.0, 1.0, rho / a)
                val cosC = Math.sqrt (Real.max (0.0, 1.0 - sinC * sinC))
                val s0 = Math.sin phi0
                val c0 = Math.cos phi0
                val phi = safeAsin (cosC * s0 + dy * sinC * c0 / rho)
                val lam = lam0 + Math.atan2 (dx * sinC, rho * c0 * cosC - dy * s0 * sinC)
              in
                outDeg (lam, phi)
              end
          end

      | C.Gnomonic =>
          let
            val rho = Sp.hypot (dx, dy)
          in
            if Real.abs rho < 1.0e~12 then outDeg (lam0, phi0)
            else
              let
                val c = Math.atan (rho / a)
                val sinC = Math.sin c
                val cosC = Math.cos c
                val s0 = Math.sin phi0
                val c0 = Math.cos phi0
                val phi = safeAsin (cosC * s0 + dy * sinC * c0 / rho)
                val lam = lam0 + Math.atan2 (dx * sinC, rho * c0 * cosC - dy * s0 * sinC)
              in
                outDeg (lam, phi)
              end
          end

      | C.AzimuthalEquidistant =>
          let
            val s = Sp.hypot (dx, dy)
          in
            if Real.abs s < 1.0e~12 then (#lon0Deg params, #lat0Deg params)
            else
              let
                val azDeg = Math.atan2 (dx, dy) * radToDeg
                val res = D.direct ell {
                  latDeg = #lat0Deg params, lonDeg = #lon0Deg params,
                  aziDeg = azDeg, sMeters = s
                }
              in
                (#lonDeg res, #latDeg res)
              end
          end

      | C.VerticalPerspective =>
          let
            val h = if #heightMeters params <= 0.0 then 35785831.0 else #heightMeters params
            val pVal = 1.0 + h / a
            val rho = Sp.hypot (dx, dy)
          in
            if Real.abs rho < 1.0e~12 then outDeg (lam0, phi0)
            else
              let
                val rMax = a * Math.sqrt ((pVal - 1.0) / (pVal + 1.0))
                val _ = if rho > rMax + 1.0e~5 then failDomain "VerticalPerspective outside disk" else ()
                (* Exact spherical ray intersection *)
                val u = pVal - 1.0
                val r2 = (rho / a) * (rho / a)
                val disc = u * u - r2 * (pVal * pVal - 1.0)
                val _ = if disc < ~1.0e~9 then failDomain "VerticalPerspective outside horizon" else ()
                val k = (pVal * r2 + u * Math.sqrt (Real.max (0.0, disc))) / (u * u + r2)
                val cosC = clamp (~1.0, 1.0, k)
                val sinC = Math.sqrt (Real.max (0.0, 1.0 - cosC * cosC))
                val s0 = Math.sin phi0
                val c0 = Math.cos phi0
                val phi = safeAsin (cosC * s0 + dy * sinC * c0 / rho)
                val lam = lam0 + Math.atan2 (dx * sinC, rho * c0 * cosC - dy * s0 * sinC)
              in
                outDeg (lam, phi)
              end
          end

      | C.Geostationary =>
          let
            val h = if #heightMeters params <= 0.0 then 35785831.0 else #heightMeters params
            val rEq = a
            val rPol = b
            val rG = rEq + h
            val ax = ~(dx / h)
            val ay = ~(dy / h)
            val _ =
              if Real.abs ax >= halfPi orelse Real.abs ay >= halfPi
              then failDomain "Geostationary ray outside forward hemisphere"
              else ()
            val sweepX = (#sweep params = SOME "x")
            (* Ray: (rG - t*vx, t*vy, t*vz) intersecting (x/a)^2 + (y/a)^2 + (z/b)^2 = 1 *)
            val (vx, vy, vz) =
              if sweepX then
                (Math.cos ay * Math.cos ax, Math.cos ay * Math.sin ax, ~(Math.sin ay))
              else
                (Math.cos ax * Math.cos ay, Math.sin ax, ~(Math.cos ax * Math.sin ay))
            val ratio2 = (rEq * rEq) / (rPol * rPol)
            val qa = vx * vx + vy * vy + ratio2 * vz * vz
            val qb = ~2.0 * rG * vx
            val qc = rG * rG - rEq * rEq
            val det = qb * qb - 4.0 * qa * qc
            val _ = if det < 0.0 then failDomain "Geostationary ray misses Earth" else ()
            val sn = (~qb - Math.sqrt det) / (2.0 * qa)
            val _ = if sn <= 0.0 then failDomain "Geostationary ray misses Earth" else ()
            val s1 = rG - sn * vx
            val s2 = ~(sn * vy)
            val s3 = sn * vz
            val dlam = Math.atan2 (s2, s1)
            val phi = Math.atan (ratio2 * s3 / Sp.hypot (s1, s2))
          in
            outDeg (lam0 + dlam, phi)
          end

      | C.GoodeHomolosine =>
          let
            val yNorm = dy / a
            val xNorm = dx / a
            val yMax = Math.sqrt 2.0 - ighYOffset
            val _ = if Real.abs yNorm > yMax + 1.0e~6 then failDomain "GoodeHomolosine inverse |y| out of bounds" else ()
            val zones =
              if yNorm >= 0.0 then
                [(~100.0, ~180.0, ~40.0), (30.0, ~40.0, 180.0)]
              else
                [(~160.0, ~180.0, ~100.0), (~60.0, ~100.0, ~20.0),
                 (20.0, ~20.0, 80.0), (140.0, 80.0, 180.0)]
            val (cmDeg, loDeg, hiDeg) =
              case List.find (fn (_, lo, hi) =>
                xNorm >= lo * degToRad - 1.0e~9 andalso xNorm <= hi * degToRad + 1.0e~9) zones of
                SOME z => z
              | NONE => failDomain "GoodeHomolosine inverse x outside lobes"
            val cmRad = cmDeg * degToRad
            val xOff = xNorm - cmRad
          in
            if Real.abs yNorm <= ighPhiJoin then
              let
                val phi = yNorm
                val dl = xOff / Math.cos phi
                val lonD = cmDeg + dl * radToDeg
                val _ = if lonD < loDeg - 1.0e~6 orelse lonD > hiDeg + 1.0e~6
                        then failDomain "GoodeHomolosine point inside ocean gore"
                        else ()
              in
                outDeg (lam0 + lonD * degToRad, phi)
              end
            else
              let
                val yM = if yNorm >= 0.0 then yNorm + ighYOffset else yNorm - ighYOffset
                val th = safeAsin (clamp (~1.0, 1.0, yM / Math.sqrt 2.0))
                val cosTh = Math.cos th
                val dl = if Real.abs cosTh < 1.0e~12 then 0.0 else pi * xOff / (2.0 * Math.sqrt 2.0 * cosTh)
                val phi = safeAsin (clamp (~1.0, 1.0, (2.0 * th + Math.sin (2.0 * th)) / pi))
                val lonD = cmDeg + dl * radToDeg
                val _ = if lonD < loDeg - 1.0e~6 orelse lonD > hiDeg + 1.0e~6
                        then failDomain "GoodeHomolosine point inside ocean gore"
                        else ()
              in
                outDeg (lam0 + lonD * degToRad, phi)
              end
          end
    end

  (* ---- Pipelines & datum steps ---- *)

  datatype step =
      AxisSwap
    | UnitScale of real
    | UnitScale3D of real * real
    | PrimeMeridianShift of real
    | GeodeticToGeocentric of D.ellipsoid
    | GeocentricToGeodetic of D.ellipsoid
    | Helmert3 of {dx : real, dy : real, dz : real}
    | Helmert7 of {
        dx : real, dy : real, dz : real,
        rx : real, ry : real, rz : real,
        ds : real
      }
    | Helmert7Inverse of {
        dx : real, dy : real, dz : real,
        rx : real, ry : real, rz : real,
        ds : real
      }
    | Helmert14 of {
        dx : real, dy : real, dz : real,
        rx : real, ry : real, rz : real,
        ds : real,
        ddx : real, ddy : real, ddz : real,
        drx : real, dry : real, drz : real,
        dds : real,
        epoch0 : real,
        targetEpoch : real
      }
    | Helmert14Inverse of {
        dx : real, dy : real, dz : real,
        rx : real, ry : real, rz : real,
        ds : real,
        ddx : real, ddy : real, ddz : real,
        drx : real, dry : real, drz : real,
        dds : real,
        epoch0 : real,
        targetEpoch : real
      }
    | Molodensky of {
        src : D.ellipsoid,
        dst : D.ellipsoid,
        dx : real,
        dy : real,
        dz : real,
        abridged : bool
      }
    | GridShiftForward of shift_grid
    | GridShiftInverse of shift_grid
    | ProjForward of {
        ellipsoid : D.ellipsoid,
        method : C.proj_method,
        params : C.proj_params
      }
    | ProjInverse of {
        ellipsoid : D.ellipsoid,
        method : C.proj_method,
        params : C.proj_params
      }

  datatype t = Pipe of {
    source : C.t option,
    target : C.t option,
    steps : step list
  }

  fun pipelineWith {source, target, steps} =
    Pipe {source = source, target = target, steps = steps}

  fun pipeline steps =
    Pipe {source = NONE, target = NONE, steps = steps}

  fun steps (Pipe r) = #steps r
  fun sourceCrs (Pipe r) = #source r
  fun targetCrs (Pipe r) = #target r

  fun invertStep st =
    case st of
      AxisSwap => AxisSwap
    | UnitScale s => UnitScale (1.0 / s)
    | UnitScale3D (sh, sv) => UnitScale3D (1.0 / sh, 1.0 / sv)
    | PrimeMeridianShift d => PrimeMeridianShift (~d)
    | GeodeticToGeocentric e => GeocentricToGeodetic e
    | GeocentricToGeodetic e => GeodeticToGeocentric e
    | Helmert3 {dx, dy, dz} => Helmert3 {dx = ~dx, dy = ~dy, dz = ~dz}
    | Helmert7 r => Helmert7Inverse r
    | Helmert7Inverse r => Helmert7 r
    | Helmert14 r => Helmert14Inverse r
    | Helmert14Inverse r => Helmert14 r
    | Molodensky {src, dst, dx, dy, dz, abridged} =>
        Molodensky {src = dst, dst = src, dx = ~dx, dy = ~dy, dz = ~dz, abridged = abridged}
    | GridShiftForward g => GridShiftInverse g
    | GridShiftInverse g => GridShiftForward g
    | ProjForward r => ProjInverse r
    | ProjInverse r => ProjForward r

  fun inverse (Pipe r) =
    Pipe {
      source = #target r,
      target = #source r,
      steps = List.rev (List.map invertStep (#steps r))
    }

  (* ---- Step execution ---- *)

  fun applyHelmert7 (dx, dy, dz, rxArcSec, ryArcSec, rzArcSec, dsPpm, x, y, z) =
    let
      val rx = rxArcSec * arcsecToRad
      val ry = ryArcSec * arcsecToRad
      val rz = rzArcSec * arcsecToRad
      val sc = 1.0 + dsPpm * 1.0e~6
      val x' = dx + sc * (x - rz * y + ry * z)
      val y' = dy + sc * (rz * x + y - rx * z)
      val z' = dz + sc * (~ry * x + rx * y + z)
    in
      (x', y', z')
    end

  fun applyHelmert7Inv (dx, dy, dz, rxArcSec, ryArcSec, rzArcSec, dsPpm, xp, yp, zp) =
    let
      val rx = rxArcSec * arcsecToRad
      val ry = ryArcSec * arcsecToRad
      val rz = rzArcSec * arcsecToRad
      val sc = 1.0 + dsPpm * 1.0e~6
      val _ = if Real.abs sc < 1.0e~12 then failDatum "degenerate Helmert scale factor" else ()
      val ux = (xp - dx) / sc
      val uy = (yp - dy) / sc
      val uz = (zp - dz) / sc
      val rDotU = rx * ux + ry * uy + rz * uz
      val det = 1.0 + rx * rx + ry * ry + rz * rz
      val x = (ux + rz * uy - ry * uz + rx * rDotU) / det
      val y = (~rz * ux + uy + rx * uz + ry * rDotU) / det
      val z = (ry * ux - rx * uy + uz + rz * rDotU) / det
    in
      (x, y, z)
    end

  fun applyMolodensky (src : D.ellipsoid, dst : D.ellipsoid, dx, dy, dz, abridged, lonDeg, latDeg, h) =
    let
      val _ = checkLatDeg latDeg
      val phi = latDeg * degToRad
      val lam = lonDeg * degToRad
      val sinP = Math.sin phi
      val cosP = Math.cos phi
      val sinL = Math.sin lam
      val cosL = Math.cos lam
      val e2 = D.eccentricitySq src
      val f = D.flattening src
      val a = #a src
      val da = #a dst - a
      val df = D.flattening dst - f
      val w = Math.sqrt (1.0 - e2 * sinP * sinP)
      val rn = a / w
      val rm = a * (1.0 - e2) / (w * w * w)
      val dPhi =
        if abridged then
          (~dx * sinP * cosL - dy * sinP * sinL + dz * cosP +
           ((a * df + f * da) * Math.sin (2.0 * phi))) / rm
        else
          (~dx * sinP * cosL - dy * sinP * sinL + dz * cosP +
           da * (rn * e2 * sinP * cosP) / a +
           df * (rm / (1.0 - f) + rn * (1.0 - f)) * sinP * cosP) / (rm + h)
      val dLam =
        if Real.abs cosP < 1.0e~12 then 0.0
        else (~dx * sinL + dy * cosL) / ((if abridged then rn else rn + h) * cosP)
      val dH =
        if abridged then
          dx * cosP * cosL + dy * cosP * sinL + dz * sinP + (a * df + f * da) * sinP * sinP - da
        else
          dx * cosP * cosL + dy * cosP * sinL + dz * sinP - da * (a / rn) + df * (1.0 - f) * rn * sinP * sinP
    in
      (wrapLonDeg (lonDeg + dLam * radToDeg), clamp (~90.0, 90.0, latDeg + dPhi * radToDeg), h + dH)
    end

  fun applyStep st (c : G.coord) : G.coord =
    let
      val zVal = Option.getOpt (#z c, 0.0)
      fun keepZ (x, y) = {x = x, y = y, z = #z c, m = #m c}
      fun setZ (x, y, z) = {x = x, y = y, z = SOME z, m = #m c}
    in
      case st of
        AxisSwap => {x = #y c, y = #x c, z = #z c, m = #m c}
      | UnitScale s => {x = #x c * s, y = #y c * s, z = #z c, m = #m c}
      | UnitScale3D (sh, sv) =>
          {x = #x c * sh, y = #y c * sh, z = Option.map (fn z => z * sv) (#z c), m = #m c}
      | PrimeMeridianShift d => keepZ (wrapLonDeg (#x c + d), #y c)
      | GeodeticToGeocentric ell =>
          let val e = D.geodeticToEcef ell {latDeg = #y c, lonDeg = #x c, altMeters = zVal} in
            setZ (#x e, #y e, #z e)
          end
      | GeocentricToGeodetic ell =>
          let val g = D.ecefToGeodetic ell {x = #x c, y = #y c, z = zVal} in
            case #z c of
              SOME _ => setZ (#lonDeg g, #latDeg g, #altMeters g)
            | NONE => keepZ (#lonDeg g, #latDeg g)
          end
      | Helmert3 {dx, dy, dz} =>
          setZ (#x c + dx, #y c + dy, zVal + dz)
      | Helmert7 {dx, dy, dz, rx, ry, rz, ds} =>
          let val (x', y', z') = applyHelmert7 (dx, dy, dz, rx, ry, rz, ds, #x c, #y c, zVal) in
            setZ (x', y', z')
          end
      | Helmert7Inverse {dx, dy, dz, rx, ry, rz, ds} =>
          let val (x', y', z') = applyHelmert7Inv (dx, dy, dz, rx, ry, rz, ds, #x c, #y c, zVal) in
            setZ (x', y', z')
          end
      | Helmert14 r =>
          let
            val dt = #targetEpoch r - #epoch0 r
            val (x', y', z') = applyHelmert7 (
              #dx r + #ddx r * dt, #dy r + #ddy r * dt, #dz r + #ddz r * dt,
              #rx r + #drx r * dt, #ry r + #dry r * dt, #rz r + #drz r * dt,
              #ds r + #dds r * dt, #x c, #y c, zVal)
          in
            setZ (x', y', z')
          end
      | Helmert14Inverse r =>
          let
            val dt = #targetEpoch r - #epoch0 r
            val (x', y', z') = applyHelmert7Inv (
              #dx r + #ddx r * dt, #dy r + #ddy r * dt, #dz r + #ddz r * dt,
              #rx r + #drx r * dt, #ry r + #dry r * dt, #rz r + #drz r * dt,
              #ds r + #dds r * dt, #x c, #y c, zVal)
          in
            setZ (x', y', z')
          end
      | Molodensky {src, dst, dx, dy, dz, abridged} =>
          let val (lo', la', h') = applyMolodensky (src, dst, dx, dy, dz, abridged, #x c, #y c, zVal) in
            case #z c of SOME _ => setZ (lo', la', h') | NONE => keepZ (lo', la')
          end
      | GridShiftForward grid =>
          (case evalShiftGrid grid (#x c, #y c) of
            SOME (dLonSec, dLatSec) =>
              keepZ (wrapLonDeg (#x c + dLonSec / 3600.0), clamp (~90.0, 90.0, #y c + dLatSec / 3600.0))
          | NONE => failDatum ("coordinate outside shift grid bounds: " ^ #name (shiftGridInfo grid)))
      | GridShiftInverse grid =>
          let
            val lonTarget = #x c
            val latTarget = #y c
            fun iter (0, lon, lat) = keepZ (lon, lat)
              | iter (k, lon, lat) =
                  case evalShiftGrid grid (lon, lat) of
                    NONE => failDatum ("coordinate outside shift grid bounds during inverse: " ^ #name (shiftGridInfo grid))
                  | SOME (dLonSec, dLatSec) =>
                      let
                        val errLon = wrapLonDeg ((lon + dLonSec / 3600.0) - lonTarget)
                        val errLat = (lat + dLatSec / 3600.0) - latTarget
                        val lon' = wrapLonDeg (lon - errLon)
                        val lat' = clamp (~90.0, 90.0, lat - errLat)
                      in
                        if Real.abs errLon < 1.0e~12 andalso Real.abs errLat < 1.0e~12 then
                          keepZ (lon', lat')
                        else
                          iter (k - 1, lon', lat')
                      end
          in
            iter (12, lonTarget, latTarget)
          end
      | ProjForward {ellipsoid, method, params} =>
          keepZ (forward (ellipsoid, method, params) (#x c, #y c))
      | ProjInverse {ellipsoid, method, params} =>
          keepZ (inverseProj (ellipsoid, method, params) (#x c, #y c))
    end

  fun transformCoord (Pipe {steps = sts, ...}) c =
    List.foldl (fn (st, acc) => applyStep st acc) c sts

  fun transform tr cs = Vector.map (transformCoord tr) cs

  fun inverseTransform tr cs = transform (inverse tr) cs

  (* ---- Pipeline construction between CRSs ---- *)

  fun extractHoriz crs =
    case C.kind crs of
      C.Compound {horizontal, ...} => horizontal
    | _ => crs

  fun sameEllipsoid (e1 : D.ellipsoid, e2 : D.ellipsoid) =
    Real.abs (#a e1 - #a e2) < 1.0e~9 andalso Real.abs (#invF e1 - #invF e2) < 1.0e~9

  fun sameShift (s1, s2) =
    case (s1, s2) of
      (C.NoShift, C.NoShift) => true
    | (C.Helmert3 a, C.Helmert3 b) =>
        Real.abs (#dx a - #dx b) < 1.0e~9 andalso Real.abs (#dy a - #dy b) < 1.0e~9
        andalso Real.abs (#dz a - #dz b) < 1.0e~9
    | (C.Helmert7 a, C.Helmert7 b) =>
        Real.abs (#dx a - #dx b) < 1.0e~9 andalso Real.abs (#dy a - #dy b) < 1.0e~9
        andalso Real.abs (#dz a - #dz b) < 1.0e~9 andalso Real.abs (#rx a - #rx b) < 1.0e~9
        andalso Real.abs (#ry a - #ry b) < 1.0e~9 andalso Real.abs (#rz a - #rz b) < 1.0e~9
        andalso Real.abs (#ds a - #ds b) < 1.0e~9
    | (C.Helmert14 a, C.Helmert14 b) =>
        Real.abs (#dx a - #dx b) < 1.0e~9 andalso Real.abs (#dy a - #dy b) < 1.0e~9
        andalso Real.abs (#dz a - #dz b) < 1.0e~9 andalso Real.abs (#rx a - #rx b) < 1.0e~9
        andalso Real.abs (#ry a - #ry b) < 1.0e~9 andalso Real.abs (#rz a - #rz b) < 1.0e~9
        andalso Real.abs (#ds a - #ds b) < 1.0e~9 andalso Real.abs (#ddx a - #ddx b) < 1.0e~9
        andalso Real.abs (#ddy a - #ddy b) < 1.0e~9 andalso Real.abs (#ddz a - #ddz b) < 1.0e~9
        andalso Real.abs (#drx a - #drx b) < 1.0e~9 andalso Real.abs (#dry a - #dry b) < 1.0e~9
        andalso Real.abs (#drz a - #drz b) < 1.0e~9 andalso Real.abs (#dds a - #dds b) < 1.0e~9
        andalso Real.abs (#epochYear a - #epochYear b) < 1.0e~9
    | (C.GridShift g1, C.GridShift g2) => g1 = g2
    | _ => false

  fun shiftStepsToWgs84 (d : C.datum, gridProv : grid_provider, epochOpt : real option) =
    let
      val ell = #ellipsoid d
      fun helmertFromShift sh =
        case sh of
          C.NoShift => []
        | C.Helmert3 {dx, dy, dz} =>
            [GeodeticToGeocentric ell, Helmert3 {dx = dx, dy = dy, dz = dz}, GeocentricToGeodetic D.wgs84]
        | C.Helmert7 {dx, dy, dz, rx, ry, rz, ds} =>
            [GeodeticToGeocentric ell, Helmert7 {dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds}, GeocentricToGeodetic D.wgs84]
        | C.Helmert14 r =>
            let val t = Option.getOpt (epochOpt, #epochYear r) in
              [GeodeticToGeocentric ell,
               Helmert14 {
                 dx = #dx r, dy = #dy r, dz = #dz r, rx = #rx r, ry = #ry r, rz = #rz r, ds = #ds r,
                 ddx = #ddx r, ddy = #ddy r, ddz = #ddz r, drx = #drx r, dry = #dry r, drz = #drz r, dds = #dds r,
                 epoch0 = #epochYear r, targetEpoch = t
               },
               GeocentricToGeodetic D.wgs84]
            end
        | C.GridShift gname =>
            (case gridProv gname of
              SOME grid =>
                if sameEllipsoid (ell, D.wgs84) then [GridShiftForward grid]
                else [GridShiftForward grid]
            | NONE => failDatum ("missing shift grid: " ^ gname))
    in
      case #gridHint d of
        SOME gname =>
          (case gridProv gname of
            SOME grid => [GridShiftForward grid]
          | NONE => helmertFromShift (#shift d))
      | NONE => helmertFromShift (#shift d)
    end

  fun createWithOptions {gridProvider, epochYear, alwaysXy} (src0, dst0) =
    let
      val src = extractHoriz src0
      val dst = extractHoriz dst0
      fun checkDomainCompat () =
        case (C.kind src, C.kind dst) of
          (C.Vertical _, C.Vertical _) => ()
        | (C.Engineering _, C.Engineering _) => ()
        | (C.Vertical _, _) => failCrs "cannot transform Vertical CRS to horizontal CRS"
        | (_, C.Vertical _) => failCrs "cannot transform horizontal CRS to Vertical CRS"
        | (C.Engineering _, _) => failCrs "cannot transform Engineering CRS to geodetic CRS"
        | (_, C.Engineering _) => failCrs "cannot transform geodetic CRS to Engineering CRS"
        | _ => ()
      val () = checkDomainCompat ()
    in
      case (C.kind src, C.kind dst) of
        (C.Vertical a, C.Vertical b) =>
          let val ratio = #toBaseFactor (#unit a) / #toBaseFactor (#unit b) in
            pipelineWith {source = SOME src0, target = SOME dst0,
              steps = if Real.abs (ratio - 1.0) < 1.0e~12 then [] else [UnitScale3D (1.0, ratio)]}
          end
      | (C.Engineering a, C.Engineering b) =>
          let val ratio = #toBaseFactor (#unit a) / #toBaseFactor (#unit b) in
            pipelineWith {source = SOME src0, target = SOME dst0,
              steps = if Real.abs (ratio - 1.0) < 1.0e~12 then [] else [UnitScale ratio]}
          end
      | _ =>
          let
            val srcSwapIn = if not alwaysXy andalso C.isLatLonOrder (C.axisOrder src) then [AxisSwap] else []
            val dstSwapOut = if not alwaysXy andalso C.isLatLonOrder (C.axisOrder dst) then [AxisSwap] else []
            (* Step 1: source -> geodetic degrees on source datum *)
            val (srcDat, srcToGeog) =
              case C.kind src of
                C.Geographic2D {datum = d, unit = u, ...} =>
                  let
                    val factor = #toBaseFactor u / degToRad
                    val uStep = if Real.abs (factor - 1.0) < 1.0e~12 then [] else [UnitScale factor]
                    val pm = #lonDeg (#primeMeridian d)
                    val pmStep = if Real.abs pm < 1.0e~12 then [] else [PrimeMeridianShift pm]
                  in
                    (d, uStep @ pmStep)
                  end
              | C.Geographic3D {datum = d, unit = u, zUnit, ...} =>
                  let
                    val factor = #toBaseFactor u / degToRad
                    val zf = #toBaseFactor zUnit
                    val uStep = if Real.abs (factor - 1.0) < 1.0e~12 andalso Real.abs (zf - 1.0) < 1.0e~12 then []
                                else [UnitScale3D (factor, zf)]
                    val pm = #lonDeg (#primeMeridian d)
                    val pmStep = if Real.abs pm < 1.0e~12 then [] else [PrimeMeridianShift pm]
                  in
                    (d, uStep @ pmStep)
                  end
              | C.Geocentric {datum = d, unit = u, ...} =>
                  let
                    val f = #toBaseFactor u
                    val uStep = if Real.abs (f - 1.0) < 1.0e~12 then [] else [UnitScale3D (f, f)]
                    val pm = #lonDeg (#primeMeridian d)
                    val pmStep = if Real.abs pm < 1.0e~12 then [] else [PrimeMeridianShift pm]
                  in
                    (d, uStep @ [GeocentricToGeodetic (#ellipsoid d)] @ pmStep)
                  end
              | C.Projected {baseCrs = d, method, params, unit = u, ...} =>
                  let
                    val f = #toBaseFactor u
                    val uStep = if Real.abs (f - 1.0) < 1.0e~12 then [] else [UnitScale f]
                    val pm = #lonDeg (#primeMeridian d)
                    val pmStep = if Real.abs pm < 1.0e~12 then [] else [PrimeMeridianShift pm]
                  in
                    (d, uStep @ [ProjInverse {ellipsoid = #ellipsoid d, method = method, params = params}] @ pmStep)
                  end
              | _ => failCrs "unsupported source CRS kind"

            (* Step 3: geodetic degrees on target datum -> target CRS *)
            val (dstDat, geogToDst) =
              case C.kind dst of
                C.Geographic2D {datum = d, unit = u, ...} =>
                  let
                    val factor = degToRad / #toBaseFactor u
                    val uStep = if Real.abs (factor - 1.0) < 1.0e~12 then [] else [UnitScale factor]
                    val pm = #lonDeg (#primeMeridian d)
                    val pmStep = if Real.abs pm < 1.0e~12 then [] else [PrimeMeridianShift (~pm)]
                  in
                    (d, pmStep @ uStep)
                  end
              | C.Geographic3D {datum = d, unit = u, zUnit, ...} =>
                  let
                    val factor = degToRad / #toBaseFactor u
                    val zf = 1.0 / #toBaseFactor zUnit
                    val uStep = if Real.abs (factor - 1.0) < 1.0e~12 andalso Real.abs (zf - 1.0) < 1.0e~12 then []
                                else [UnitScale3D (factor, zf)]
                    val pm = #lonDeg (#primeMeridian d)
                    val pmStep = if Real.abs pm < 1.0e~12 then [] else [PrimeMeridianShift (~pm)]
                  in
                    (d, pmStep @ uStep)
                  end
              | C.Geocentric {datum = d, unit = u, ...} =>
                  let
                    val f = 1.0 / #toBaseFactor u
                    val uStep = if Real.abs (f - 1.0) < 1.0e~12 then [] else [UnitScale3D (f, f)]
                    val pm = #lonDeg (#primeMeridian d)
                    val pmStep = if Real.abs pm < 1.0e~12 then [] else [PrimeMeridianShift (~pm)]
                  in
                    (d, pmStep @ [GeodeticToGeocentric (#ellipsoid d)] @ uStep)
                  end
              | C.Projected {baseCrs = d, method, params, unit = u, ...} =>
                  let
                    val f = 1.0 / #toBaseFactor u
                    val uStep = if Real.abs (f - 1.0) < 1.0e~12 then [] else [UnitScale f]
                    val pm = #lonDeg (#primeMeridian d)
                    val pmStep = if Real.abs pm < 1.0e~12 then [] else [PrimeMeridianShift (~pm)]
                  in
                    (d, pmStep @ [ProjForward {ellipsoid = #ellipsoid d, method = method, params = params}] @ uStep)
                  end
              | _ => failCrs "unsupported target CRS kind"

            (* Step 2: datum shift srcDat <-> dstDat via WGS 84 *)
            val datumSteps =
              if sameEllipsoid (#ellipsoid srcDat, #ellipsoid dstDat)
                 andalso sameShift (#shift srcDat, #shift dstDat)
                 andalso #gridHint srcDat = #gridHint dstDat
              then []
              else
                let
                  val toWgs = shiftStepsToWgs84 (srcDat, gridProvider, epochYear)
                  val fromWgs = List.rev (List.map invertStep (shiftStepsToWgs84 (dstDat, gridProvider, epochYear)))
                  val ellBridge =
                    if List.null toWgs andalso List.null fromWgs andalso not (sameEllipsoid (#ellipsoid srcDat, #ellipsoid dstDat))
                    then [GeodeticToGeocentric (#ellipsoid srcDat), GeocentricToGeodetic (#ellipsoid dstDat)]
                    else []
                in
                  toWgs @ ellBridge @ fromWgs
                end
          in
            pipelineWith {
              source = SOME src0,
              target = SOME dst0,
              steps = srcSwapIn @ srcToGeog @ datumSteps @ geogToDst @ dstSwapOut
            }
          end
    end

  fun createWith {gridProvider, epochYear} (src, dst) =
    createWithOptions {gridProvider = gridProvider, epochYear = epochYear, alwaysXy = true} (src, dst)

  fun create (src, dst) =
    createWithOptions {gridProvider = emptyGridProvider, epochYear = NONE, alwaysXy = true} (src, dst)

  (* ---- Geometry transformation with optional adaptive segment densification ---- *)

  fun densifySeg (tr, tol, maxSub, bumpCoord, a : G.coord, b : G.coord, pa : G.coord, pb : G.coord, depth, acc) =
    if depth >= maxSub then (bumpCoord (); pb :: acc)
    else
      let
        fun midOpt (NONE, _) = NONE
          | midOpt (_, NONE) = NONE
          | midOpt (SOME u, SOME v) = SOME (0.5 * (u + v))
        val midSrc : G.coord = {
          x = 0.5 * (#x a + #x b),
          y = 0.5 * (#y a + #y b),
          z = midOpt (#z a, #z b),
          m = midOpt (#m a, #m b)
        }
        val midProj = transformCoord tr midSrc
        val chordX = 0.5 * (#x pa + #x pb)
        val chordY = 0.5 * (#y pa + #y pb)
        val err = Sp.hypot (#x midProj - chordX, #y midProj - chordY)
      in
        if err <= tol then (bumpCoord (); pb :: acc)
        else
          let
            val acc1 = densifySeg (tr, tol, maxSub, bumpCoord, a, midSrc, pa, midProj, depth + 1, acc)
          in
            densifySeg (tr, tol, maxSub, bumpCoord, midSrc, b, midProj, pb, depth + 1, acc1)
          end
      end

  fun transformSeq (tr, tolOpt, maxSub, bumpCoord, cs : G.coord vector) =
    let
      val n = Vector.length cs
    in
      case tolOpt of
        NONE => Vector.map (transformCoord tr) cs
      | SOME tol =>
          if n = 0 then cs
          else if n = 1 then
            (bumpCoord (); Vector.map (transformCoord tr) cs)
          else
            let
              val p0 = transformCoord tr (Vector.sub (cs, 0))
              val () = bumpCoord ()
              fun loop (i, prevSrc, prevDst, acc) =
                if i >= n then Vector.fromList (List.rev acc)
                else
                  let
                    val curSrc = Vector.sub (cs, i)
                    val curDst = transformCoord tr curSrc
                    val acc' = densifySeg (tr, tol, maxSub, bumpCoord, prevSrc, curSrc, prevDst, curDst, 0, acc)
                  in
                    loop (i + 1, curSrc, curDst, acc')
                  end
            in
              loop (1, Vector.sub (cs, 0), p0, [p0])
            end
    end

  fun transformGeomWith {densifyMaxErrorMeters, maxSubdivisions} tr (g : G.t) : G.t =
    let
      val () =
        case densifyMaxErrorMeters of
          NONE => ()
        | SOME tol =>
            if not (Real.isFinite tol) orelse tol <= 0.0 then
              E.failDetail (E.InvalidInput, "densifyMaxErrorMeters must be finite and positive", Real.toString tol)
            else ()
      val maxSub = Int.max (0, Int.min (12, maxSubdivisions))
      val coordCount = ref 0
      val coordCap = #maxCoords L.defaults
      fun bumpCoord () =
        let val cur = !coordCount in
          if cur >= coordCap then E.fail (E.LimitExceeded, "densified geometry exceeds maxCoords")
          else coordCount := cur + 1
        end
      val targetSrid =
        case targetCrs tr of
          SOME tc => C.epsgCode tc
        | NONE => #srid g
      fun xfPoly {exterior, holes} = {
        exterior = transformSeq (tr, densifyMaxErrorMeters, maxSub, bumpCoord, exterior),
        holes = Vector.map (fn r => transformSeq (tr, densifyMaxErrorMeters, maxSub, bumpCoord, r)) holes
      }
      fun xfPayload gm =
        case gm of
          G.Point NONE => G.Point NONE
        | G.Point (SOME c) => G.Point (SOME (transformCoord tr c))
        | G.LineString cs => G.LineString (transformSeq (tr, densifyMaxErrorMeters, maxSub, bumpCoord, cs))
        | G.Polygon NONE => G.Polygon NONE
        | G.Polygon (SOME p) => G.Polygon (SOME (xfPoly p))
        | G.MultiPoint cs => G.MultiPoint (Vector.map (transformCoord tr) cs)
        | G.MultiLineString ls => G.MultiLineString (Vector.map (fn l => transformSeq (tr, densifyMaxErrorMeters, maxSub, bumpCoord, l)) ls)
        | G.MultiPolygon ps => G.MultiPolygon (Vector.map xfPoly ps)
        | G.GeometryCollection gs => G.GeometryCollection (Vector.map xfPayload gs)
    in
      G.make targetSrid (#dim g) (xfPayload (#geom g))
    end

  fun transformGeom tr g =
    transformGeomWith {densifyMaxErrorMeters = NONE, maxSubdivisions = 0} tr g

  (* ---- Differential distortion metrics (Snyder Ch. 4) ---- *)

  fun partialDerivs (ell, method, params : C.proj_params, lonBase, latClamped, dDeg) =
    let
      val dRad = dDeg * degToRad
      val (x0, y0) = forward (ell, method, params) (lonBase, latClamped)
      fun tryFwd pt =
        SOME (forward (ell, method, params) pt)
        handle E.GisError {code = E.ProjectionDomain, ...} => NONE
      val dLonRel = wrapLonDeg (lonBase - #lon0Deg params)
      val (dxDl, dyDl) =
        if dLonRel > 180.0 - 2.0 * dDeg then
          let val (xL1, yL1) = forward (ell, method, params) (lonBase - dDeg, latClamped) in
            ((x0 - xL1) / dRad, (y0 - yL1) / dRad)
          end
        else if dLonRel < ~180.0 + 2.0 * dDeg then
          let val (xL2, yL2) = forward (ell, method, params) (lonBase + dDeg, latClamped) in
            ((xL2 - x0) / dRad, (yL2 - y0) / dRad)
          end
        else
          case (tryFwd (lonBase - dDeg, latClamped), tryFwd (lonBase + dDeg, latClamped)) of
            (SOME (xL1, yL1), SOME (xL2, yL2)) => ((xL2 - xL1) / (2.0 * dRad), (yL2 - yL1) / (2.0 * dRad))
          | (SOME (xL1, yL1), NONE) => ((x0 - xL1) / dRad, (y0 - yL1) / dRad)
          | (NONE, SOME (xL2, yL2)) => ((xL2 - x0) / dRad, (yL2 - y0) / dRad)
          | (NONE, NONE) => failDomain "scaleFactors cannot differentiate longitude at domain boundary"
      val (dxDp, dyDp) =
        case (tryFwd (lonBase, latClamped - dDeg), tryFwd (lonBase, latClamped + dDeg)) of
          (SOME (xP1, yP1), SOME (xP2, yP2)) => ((xP2 - xP1) / (2.0 * dRad), (yP2 - yP1) / (2.0 * dRad))
        | (SOME (xP1, yP1), NONE) => ((x0 - xP1) / dRad, (y0 - yP1) / dRad)
        | (NONE, SOME (xP2, yP2)) => ((xP2 - x0) / dRad, (yP2 - y0) / dRad)
        | (NONE, NONE) => failDomain "scaleFactors cannot differentiate latitude at domain boundary"
    in
      (dxDl, dyDl, dxDp, dyDp)
    end

  fun scaleFactors crs (lonDeg, latDeg) =
    let
      val _ = checkFinite2 (lonDeg, latDeg, "non-finite coordinates")
      val _ = checkLatDeg latDeg
      val hCrs = extractHoriz crs
    in
      case C.kind hCrs of
        C.Geographic2D _ =>
          {h = 1.0, k = 1.0, s = 1.0, angularDistortionRad = 0.0, meridianConvergenceRad = 0.0}
      | C.Geographic3D _ =>
          {h = 1.0, k = 1.0, s = 1.0, angularDistortionRad = 0.0, meridianConvergenceRad = 0.0}
      | C.Projected {baseCrs, method, params, ...} =>
          let
            val ell = #ellipsoid baseCrs
            val a = #a ell
            val e2 = D.eccentricitySq ell
            val latClamped = clamp (~89.999, 89.999, latDeg)
            val phi = latClamped * degToRad
            val sinP = Math.sin phi
            val cosP = Math.cos phi
            val w2 = 1.0 - e2 * sinP * sinP
            val mRad = a * (1.0 - e2) / (w2 * Math.sqrt w2)
            val rPar = a * cosP / Math.sqrt w2
            val dDeg = 1.0e~5
            val lon0Shift = #lonDeg (#primeMeridian baseCrs)
            val (dxDl, dyDl, dxDp, dyDp) = partialDerivs (ell, method, params, lonDeg - lon0Shift, latClamped, dDeg)
            val h = Sp.hypot (dxDp, dyDp) / mRad
            val k = Sp.hypot (dxDl, dyDl) / rPar
            val s = Real.abs (dxDl * dyDp - dxDp * dyDl) / (mRad * rPar)
            val ap = Math.sqrt (Real.max (0.0, h * h + k * k + 2.0 * s))
            val bp = Math.sqrt (Real.max (0.0, h * h + k * k - 2.0 * s))
            val semiMaj = 0.5 * (ap + bp)
            val semiMin = 0.5 * (ap - bp)
            val angDist =
              if semiMaj + semiMin < 1.0e~15 then 0.0
              else 2.0 * safeAsin (clamp (0.0, 1.0, (semiMaj - semiMin) / (semiMaj + semiMin)))
            val conv = Math.atan2 (~dxDp, dyDp)
          in
            {h = h, k = k, s = s, angularDistortionRad = angDist, meridianConvergenceRad = conv}
          end
      | _ => failCrs "scaleFactors requires a Geographic or Projected CRS"
    end

  fun tissotIndicatrix crs (lonDeg, latDeg) =
    let
      val _ = checkFinite2 (lonDeg, latDeg, "non-finite coordinates")
      val _ = checkLatDeg latDeg
      val hCrs = extractHoriz crs
    in
      case C.kind hCrs of
        C.Geographic2D _ =>
          {semiMajor = 1.0, semiMinor = 1.0, areaScale = 1.0, maxAngularDistortionDeg = 0.0, azimuthRad = 0.0}
      | C.Geographic3D _ =>
          {semiMajor = 1.0, semiMinor = 1.0, areaScale = 1.0, maxAngularDistortionDeg = 0.0, azimuthRad = 0.0}
      | C.Projected {baseCrs, method, params, ...} =>
          let
            val ell = #ellipsoid baseCrs
            val a = #a ell
            val e2 = D.eccentricitySq ell
            val latClamped = clamp (~89.999, 89.999, latDeg)
            val phi = latClamped * degToRad
            val sinP = Math.sin phi
            val cosP = Math.cos phi
            val w2 = 1.0 - e2 * sinP * sinP
            val mRad = a * (1.0 - e2) / (w2 * Math.sqrt w2)
            val rPar = a * cosP / Math.sqrt w2
            val dDeg = 1.0e~5
            val lon0Shift = #lonDeg (#primeMeridian baseCrs)
            val (dxDl, dyDl, dxDp, dyDp) = partialDerivs (ell, method, params, lonDeg - lon0Shift, latClamped, dDeg)
            (* Normalized Jacobian J in local tangent-plane metres *)
            val j11 = dxDl / rPar
            val j21 = dyDl / rPar
            val j12 = dxDp / mRad
            val j22 = dyDp / mRad
            (* B = J J^T = [[b11, b12], [b12, b22]] *)
            val b11 = j11 * j11 + j12 * j12
            val b22 = j21 * j21 + j22 * j22
            val b12 = j11 * j21 + j12 * j22
            val tr = b11 + b22
            val disc = Math.sqrt (Real.max (0.0, (b11 - b22) * (b11 - b22) + 4.0 * b12 * b12))
            val l1 = 0.5 * (tr + disc)
            val l2 = 0.5 * (tr - disc)
            val semiMaj = Math.sqrt (Real.max (0.0, l1))
            val semiMin = Math.sqrt (Real.max (0.0, l2))
            val areaScale = Real.abs (j11 * j22 - j12 * j21)
            val angDeg =
              if semiMaj + semiMin < 1.0e~15 then 0.0
              else 2.0 * safeAsin (clamp (0.0, 1.0, (semiMaj - semiMin) / (semiMaj + semiMin))) * radToDeg
            val az = if disc < 1.0e~14 then 0.0 else 0.5 * Math.atan2 (2.0 * b12, b11 - b22)
          in
            {semiMajor = semiMaj, semiMinor = semiMin, areaScale = areaScale,
             maxAngularDistortionDeg = angDeg, azimuthRad = az}
          end
      | _ => failCrs "tissotIndicatrix requires a Geographic or Projected CRS"
    end
end
