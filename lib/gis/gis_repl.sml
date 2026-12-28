(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `GeoGeom.geom`, `Crs.t`, `Proj.t`, `Proj.shift_grid`, `GeoPrepared.t`,
   `S2Cell.t`, `H3.t`, `'a GeoIndex.t`, and `'a GeoIndex.sphere_index`.

   Implements: GIS_REPL *)
structure GisRepl :> GIS_REPL =
struct
  type print_options = {
    precision : int,
    maxCoords : int,
    maxWidth : int,
    showSrid : bool,
    showDetails : bool
  }

  val defaultOptions : print_options = {
    precision = 6,
    maxCoords = 16,
    maxWidth = 80,
    showSrid = true,
    showDetails = true
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : print_options) : int =
    Int.max (20, Int.min (#maxWidth opts, !Compiler.lineLength))

  fun renderDoc (doc : unit Pretty.doc) : Compiler.pretty =
    PrettyRepl.unitDocToPrettyWith (effWidth (!replOptions)) doc

  fun fmtFixed (dec : int) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val p = Int.max (0, Int.min (12, dec))
        val y = if Real.abs x < 0.5e~14 then 0.0 else x
        val s = Real.fmt (StringCvt.FIX (SOME p)) y
      in
        String.map (fn #"~" => #"-" | c => c) s
      end

  fun fmtBBox (prec : int) (bOpt : GeoGeom.bbox option) : string =
    case bOpt of
      NONE => "empty"
    | SOME b =>
        "[" ^ fmtFixed prec (#minX b) ^ ", " ^ fmtFixed prec (#minY b)
        ^ ", " ^ fmtFixed prec (#maxX b) ^ ", " ^ fmtFixed prec (#maxY b) ^ "]"

  fun geomSummary (opts : print_options) (g : GeoGeom.t) : unit Pretty.doc =
    let
      val nCoords = GeoGeom.coordCount g
      val cap = Int.max (0, #maxCoords opts)
      val w = effWidth opts
    in
      if nCoords <= cap then
        (Wkt.toDoc {
           precision = Int.max (1, Int.min (15, #precision opts)),
           ewkt = #showSrid opts,
           prettyWidth = SOME w
         } g
         handle GisError.GisError _ =>
           Pretty.text (
             GeoGeom.geomTypeName g ^ "(coords=" ^ Int.toString nCoords
             ^ ", parts=" ^ Int.toString (GeoGeom.partCount g) ^ ")"))
      else
        let
          val sridPart =
            if #showSrid opts then
              (case #srid g of
                SOME s => "SRID=" ^ String.map (fn #"~" => #"-" | c => c) (Int.toString s) ^ ";"
              | NONE => "")
            else ""
          val bboxPart =
            if #showDetails opts then
              ", bbox=" ^ fmtBBox (#precision opts) (GeoGeom.envelope g)
            else ""
        in
          Pretty.text (
            sridPart ^ GeoGeom.geomTypeName g
            ^ "(coords=" ^ Int.toString nCoords
            ^ ", parts=" ^ Int.toString (GeoGeom.partCount g)
            ^ bboxPart ^ ")")
        end
    end

  fun inferDim (g : GeoGeom.geom) : GeoGeom.dim =
    let
      fun joinDim (a : GeoGeom.dim, b : GeoGeom.dim) : GeoGeom.dim =
        let
          val hasZ = GeoGeom.hasZ a orelse GeoGeom.hasZ b
          val hasM = GeoGeom.hasM a orelse GeoGeom.hasM b
        in
          case (hasZ, hasM) of
            (false, false) => GeoGeom.XY
          | (true, false) => GeoGeom.XYZ
          | (false, true) => GeoGeom.XYM
          | (true, true) => GeoGeom.XYZM
        end
      fun fromCoords v =
        Vector.foldl (fn (c, acc) => joinDim (acc, GeoGeom.coordDim c)) GeoGeom.XY v
      fun fromPoly {exterior, holes} =
        Vector.foldl (fn (h, acc) => joinDim (acc, fromCoords h)) (fromCoords exterior) holes
    in
      case g of
        GeoGeom.Point NONE => GeoGeom.XY
      | GeoGeom.Point (SOME c) => GeoGeom.coordDim c
      | GeoGeom.LineString cs => fromCoords cs
      | GeoGeom.Polygon NONE => GeoGeom.XY
      | GeoGeom.Polygon (SOME p) => fromPoly p
      | GeoGeom.MultiPoint cs => fromCoords cs
      | GeoGeom.MultiLineString ls =>
          Vector.foldl (fn (l, acc) => joinDim (acc, fromCoords l)) GeoGeom.XY ls
      | GeoGeom.MultiPolygon ps =>
          Vector.foldl (fn (p, acc) => joinDim (acc, fromPoly p)) GeoGeom.XY ps
      | GeoGeom.GeometryCollection gs =>
          Vector.foldl (fn (sub, acc) => joinDim (acc, inferDim sub)) GeoGeom.XY gs
    end

  fun prettyGeoGeom (depth : int) () (g : GeoGeom.t) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (geomSummary (!replOptions) g)

  fun prettyGeom (depth : int) () (g : GeoGeom.geom) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val wrapped = GeoGeom.empty (inferDim g) g
      in
        renderDoc (geomSummary {
          precision = #precision opts,
          maxCoords = #maxCoords opts,
          maxWidth = #maxWidth opts,
          showSrid = false,
          showDetails = #showDetails opts
        } wrapped)
      end

  fun prettyCrs (depth : int) () (c : Crs.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val authStr =
          case Crs.authority c of
            SOME {authority, code} => " [" ^ authority ^ ":" ^ Int.toString code ^ "]"
          | NONE => ""
        val kindStr =
          if Crs.isGeographic c then "Geographic"
          else if Crs.isProjected c then "Projected"
          else if Crs.isGeocentric c then "Geocentric"
          else if Crs.isCompound c then "Compound"
          else if Crs.isVertical c then "Vertical"
          else "Engineering"
        val unitPart =
          if #showDetails opts then
            ", unit=" ^ #name (Crs.unit c)
          else ""
      in
        renderDoc (Pretty.text ("CRS(\"" ^ Crs.name c ^ "\"" ^ authStr ^ ", " ^ kindStr ^ unitPart ^ ")"))
      end

  fun prettyProj (depth : int) () (tr : Proj.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val srcStr =
          case Proj.sourceCrs tr of
            SOME c => (case Crs.epsgCode c of SOME code => "EPSG:" ^ Int.toString code | NONE => Crs.name c)
          | NONE => "<pipeline>"
        val dstStr =
          case Proj.targetCrs tr of
            SOME c => (case Crs.epsgCode c of SOME code => "EPSG:" ^ Int.toString code | NONE => Crs.name c)
          | NONE => "<pipeline>"
        val nSteps = List.length (Proj.steps tr)
      in
        renderDoc (Pretty.text (
          "Proj(" ^ srcStr ^ " -> " ^ dstStr ^ ", steps=" ^ Int.toString nSteps ^ ")"))
      end

  fun prettyShiftGrid (depth : int) () (grid : Proj.shift_grid) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val info = Proj.shiftGridInfo grid
      in
        renderDoc (Pretty.text (
          "ShiftGrid(\"" ^ #name info ^ "\", "
          ^ Int.toString (#cols info) ^ "x" ^ Int.toString (#rows info)
          ^ ", subgrids=" ^ Int.toString (#subGridCount info) ^ ")"))
      end

  fun prettyPrepared (depth : int) () (p : GeoPrepared.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val g = GeoPrepared.geometry p
        val opts = !replOptions
      in
        renderDoc (Pretty.text (
          "Prepared(" ^ GeoGeom.geomTypeName g
          ^ ", coords=" ^ Int.toString (GeoGeom.coordCount g)
          ^ ", bbox=" ^ fmtBBox (#precision opts) (GeoGeom.envelope g) ^ ")"))
      end

  fun prettyS2Cell (depth : int) () (c : S2Cell.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      renderDoc (Pretty.text (
        "S2Cell(" ^ S2Cell.toToken c ^ ", level=" ^ Int.toString (S2Cell.level c) ^ ")"))

  fun prettyH3 (depth : int) () (h : H3.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      renderDoc (Pretty.text (
        "H3(" ^ H3.toString h ^ ", res=" ^ Int.toString (H3.getResolution h) ^ ")"))

  fun prettyGeoIndex (depth : int) (showVal : 'a * int -> Compiler.pretty) (idx : 'a GeoIndex.t) : Compiler.pretty =
    let val _ = showVal
    in
      if depth <= 0 then dots
      else
        let val opts = !replOptions
        in
          renderDoc (Pretty.text (
            "GeoIndex(size=" ^ Int.toString (GeoIndex.size idx)
            ^ ", bounds=" ^ fmtBBox (#precision opts) (GeoIndex.bounds idx) ^ ")"))
        end
    end

  fun prettySphereIndex (depth : int) (showVal : 'a * int -> Compiler.pretty) (idx : 'a GeoIndex.sphere_index) : Compiler.pretty =
    let val _ = showVal
    in
      if depth <= 0 then dots
      else
        renderDoc (Pretty.text ("SphereIndex(size=" ^ Int.toString (GeoIndex.sphereSize idx) ^ ")"))
    end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyGeom;
     Compiler.addPrettyPrinter prettyCrs;
     Compiler.addPrettyPrinter prettyProj;
     Compiler.addPrettyPrinter prettyShiftGrid;
     Compiler.addPrettyPrinter prettyPrepared;
     Compiler.addPrettyPrinter prettyS2Cell;
     Compiler.addPrettyPrinter prettyH3;
     Compiler.addPrettyPrinter prettyGeoIndex;
     Compiler.addPrettyPrinter prettySphereIndex)

  val () = installPrinters ()
end
