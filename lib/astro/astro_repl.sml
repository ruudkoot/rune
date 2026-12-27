(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for core
   `lib/astro` opaque types.

   Implements: ASTRO_REPL *)
structure AstroRepl :> ASTRO_REPL =
struct
  type print_options = {
    ascii : bool,
    maxItems : int,
    precision : int
  }

  val defaultOptions : print_options = {
    ascii = false,
    maxItems = 12,
    precision = 3
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  fun textNode (s : string) : Compiler.pretty =
    let
      val w = DisplayWidth.columns s
    in
      if w = String.size s then Compiler.PrettyString s
      else Compiler.PrettyStringWithWidth (s, w)
    end

  fun block (roleOpt : string option, items : Compiler.pretty list) : Compiler.pretty =
    let
      val ctx =
        case roleOpt of
          NONE => []
        | SOME r => [Compiler.ContextProperty ("role", r)]
    in
      Compiler.PrettyBlock (0, false, ctx, items)
    end

  fun leaf (roleOpt : string option, s : string) : Compiler.pretty =
    block (roleOpt, [textNode s])

  val dots : Compiler.pretty =
    leaf (SOME "repl.ui", "...")

  fun fmtFixed (dec : int, x : real) : string =
    if Real.isNan x then "NaN"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-Inf" else "Inf"
    else
      let
        val d = Int.max (0, Int.min (12, dec))
        val y = if Real.abs x < 0.5e~12 then 0.0 else x
        val s = Real.fmt (StringCvt.FIX (SOME d)) y
      in
        String.map (fn #"~" => #"-" | c => c) s
      end

  fun sepStr (opts : print_options) : string =
    if #ascii opts then " | " else " \194\183 "

  fun degSuffix (opts : print_options) : string =
    if #ascii opts then " deg" else "\194\176"

  fun prettyAngle (depth : int) () (a : AstroConst.angle) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val deg = AstroConst.toDeg a
      in
        leaf (SOME "syn.number", fmtFixed (#precision opts, deg) ^ degSuffix opts)
      end

  fun prettyTime (depth : int) () (tm : AstroTime.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val sc = AstroTime.scaleToString (AstroTime.scaleOf tm)
        val jd = AstroTime.toJd tm
        val isoOpt =
          (case AstroTime.scaleOf tm of
             AstroTime.UTC => SOME (AstroTime.toIsoUtc (Int.min (6, Int.max (0, #precision opts))) tm)
           | _ => NONE)
          handle AstroError.Error _ => NONE
        val body =
          case isoOpt of
            SOME iso => sc ^ " " ^ iso ^ sepStr opts ^ "JD=" ^ fmtFixed (6, jd)
          | NONE => sc ^ " JD=" ^ fmtFixed (6, jd)
      in
        leaf (NONE, "AstroTime(" ^ body ^ ")")
      end

  fun prettyEopTable (depth : int) () (_ : AstroTime.eop_table) : Compiler.pretty =
    if depth <= 0 then dots
    else leaf (SOME "syn.type", "<AstroTime.eop_table>")

  fun prettySgp4Sat (depth : int) () (sat : AstroOrbit.sgp4_sat) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val regime = if AstroOrbit.isDeepSpace sat then "SDP4" else "SGP4"
      in
        leaf (NONE, "Sgp4Sat(regime=" ^ regime ^ ")")
      end

  fun projName (p : Wcs.projection) : string =
    case p of
      Wcs.AZP => "AZP" | Wcs.SZP => "SZP" | Wcs.TAN => "TAN" | Wcs.STG => "STG"
    | Wcs.SIN => "SIN" | Wcs.ARC => "ARC" | Wcs.ZPN => "ZPN" | Wcs.ZEA => "ZEA"
    | Wcs.AIR => "AIR" | Wcs.CYP => "CYP" | Wcs.CEA => "CEA" | Wcs.CAR => "CAR"
    | Wcs.MER => "MER" | Wcs.SFL => "SFL" | Wcs.PAR => "PAR" | Wcs.MOL => "MOL"
    | Wcs.AIT => "AIT" | Wcs.COP => "COP" | Wcs.COE => "COE" | Wcs.COD => "COD"
    | Wcs.COO => "COO" | Wcs.BON => "BON" | Wcs.PCO => "PCO" | Wcs.TSC => "TSC"
    | Wcs.CSC => "CSC" | Wcs.QSC => "QSC" | Wcs.HPX => "HPX" | Wcs.XPH => "XPH"

  fun frameName (f : AstroFrame.frame) : string =
    case f of
      AstroFrame.ICRS => "ICRS"
    | AstroFrame.GCRS => "GCRS"
    | AstroFrame.CIRS => "CIRS"
    | AstroFrame.TIRS => "TIRS"
    | AstroFrame.ITRS => "ITRS"
    | AstroFrame.HADec => "HADec"
    | AstroFrame.AltAz => "AltAz"
    | AstroFrame.Galactic => "Galactic"
    | AstroFrame.Supergalactic => "Supergalactic"
    | AstroFrame.GeocentricMeanEcliptic _ => "GeocentricMeanEcliptic"
    | AstroFrame.GeocentricTrueEcliptic _ => "GeocentricTrueEcliptic"
    | AstroFrame.HeliocentricMeanEcliptic _ => "HeliocentricMeanEcliptic"
    | AstroFrame.BarycentricMeanEcliptic _ => "BarycentricMeanEcliptic"
    | AstroFrame.FK5 _ => "FK5"
    | AstroFrame.FK4 _ => "FK4"

  fun prettyWcs (depth : int) () (w : Wcs.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val n = Wcs.naxis w
        val projPart =
          case Wcs.celestialProjection w of
            SOME p => ["proj=" ^ projName p]
          | NONE => []
        val framePart =
          case Wcs.celestialFrame w of
            SOME f => ["frame=" ^ frameName f]
          | NONE => []
        val scalePart =
          let
            val (sx, sy) = Wcs.pixelScaleArcsec w
          in
            ["scale=(" ^ fmtFixed (#precision opts, sx) ^ ", "
             ^ fmtFixed (#precision opts, sy) ^ ")\"/px"]
          end
          handle AstroError.Error _ => []
        val parts = ["naxis=" ^ Int.toString n] @ projPart @ framePart @ scalePart
      in
        leaf (NONE, "Wcs(" ^ String.concatWith (sepStr opts) parts ^ ")")
      end

  fun prettySmoc (depth : int) () (m : AstroMoc.smoc) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val ord = AstroMoc.smocMaxOrder m
        val fracPct = AstroMoc.smocSkyFraction m * 100.0
        val nCells = Vector.length (AstroMoc.smocToUniqs m)
        val parts = [
          "order=" ^ Int.toString ord,
          "sky=" ^ fmtFixed (#precision opts, fracPct) ^ "%",
          "cells=" ^ Int.toString nCells
        ]
      in
        leaf (NONE, "SMOC(" ^ String.concatWith (sepStr opts) parts ^ ")")
      end

  fun previewString (maxChars : int, s : string) : string =
    let
      val cap = Int.max (12, maxChars)
    in
      if String.size s <= cap then s
      else String.substring (s, 0, cap) ^ "..."
    end

  fun prettyTmoc (depth : int) () (m : AstroMoc.tmoc) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val txt = AstroMoc.tmocToAscii m
        val body =
          if txt = "" then "empty"
          else previewString (Int.max (24, #maxItems opts * 4), txt)
      in
        leaf (NONE, "TMOC(" ^ body ^ ")")
      end

  fun prettyStmoc (depth : int) () (_ : AstroMoc.stmoc) : Compiler.pretty =
    if depth <= 0 then dots
    else leaf (SOME "syn.type", "<AstroMoc.stmoc>")

  fun prettyCosmo (depth : int) () (c : AstroCosmo.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val p = AstroCosmo.paramsOf c
        val ok0 = AstroCosmo.omegaK0 c
        val prec = Int.max (2, #precision opts)
        val nm = if #name p = "" then "FLRW" else "\"" ^ #name p ^ "\""
        val parts = [
          nm,
          "H0=" ^ fmtFixed (2, #h0 p),
          "Om0=" ^ fmtFixed (prec, #omegaM0 p),
          "Ode0=" ^ fmtFixed (prec, #omegaDe0 p),
          "Ok0=" ^ fmtFixed (prec, ok0)
        ]
      in
        leaf (NONE, "Cosmo(" ^ String.concatWith (sepStr opts) parts ^ ")")
      end

  fun prettyEpsf (depth : int) () (_ : AstroPhot.epsf) : Compiler.pretty =
    if depth <= 0 then dots
    else leaf (SOME "syn.type", "<AstroPhot.epsf>")

  fun prettyQuadIndex (depth : int) () (idx : AstroSolve.quad_index) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val info = AstroSolve.indexInfo idx
        val nm = if #name info = "" then "unnamed" else "\"" ^ #name info ^ "\""
        val parts = [
          nm,
          #format info,
          "nside=" ^ Int.toString (#healpixNside info),
          "stars=" ^ Int.toString (#starCount info),
          "quads=" ^ Int.toString (#quadCount info)
        ]
      in
        leaf (NONE, "QuadIndex(" ^ String.concatWith (sepStr opts) parts ^ ")")
      end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyAngle;
     Compiler.addPrettyPrinter prettyTime;
     Compiler.addPrettyPrinter prettyEopTable;
     Compiler.addPrettyPrinter prettySgp4Sat;
     Compiler.addPrettyPrinter prettyWcs;
     Compiler.addPrettyPrinter prettySmoc;
     Compiler.addPrettyPrinter prettyTmoc;
     Compiler.addPrettyPrinter prettyStmoc;
     Compiler.addPrettyPrinter prettyCosmo;
     Compiler.addPrettyPrinter prettyEpsf;
     Compiler.addPrettyPrinter prettyQuadIndex)

  val () = installPrinters ()
end
