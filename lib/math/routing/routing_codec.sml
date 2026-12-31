(* Pure zero-I/O string parsers and formatters for TSPLIB, CVRPLIB, Solomon,
   Li-Lim, TSPTW, PDTSP, CARP, and canonical routing solutions.

   Implements: ROUTING_CODEC *)
structure RoutingCodec :> ROUTING_CODEC =
struct
  structure E = RoutingError
  structure L = RoutingLimits
  structure I = RoutingIndex
  structure M = RoutingModel
  structure Sol = RoutingSolver

  val z0 : IntInf.int = IntInf.fromInt 0

  type parsed_solution = {
    routes : int list vector,
    reportedCost : IntInf.int option
  }

  (* ---- String and Numeric Helpers ---- *)

  fun checkBytes (lim : L.t, text : string) : unit =
    let val () = L.validate lim
    in
      if IntInf.> (IntInf.fromInt (String.size text), #maxBytes lim) then
        E.fail (E.LimitExceeded, "codec input exceeds RoutingLimits.maxBytes")
      else ()
    end

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun left i =
        if i < n andalso Char.isSpace (String.sub (s, i)) then left (i + 1) else i
      fun right i =
        if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then right (i - 1) else i
      val l = left 0
      val r = right n
    in
      if l >= r then "" else String.substring (s, l, r - l)
    end

  fun upper (s : string) : string = String.map Char.toUpper s

  fun splitLines (s : string) : string list =
    String.fields (fn c => c = #"\n") (String.translate (fn #"\r" => "" | c => String.str c) s)

  fun splitTokens (s : string) : string list =
    String.tokens (fn c => Char.isSpace c orelse c = #"," orelse c = #"(" orelse c = #")") s

  fun parseInt (ctx : string, s : string) : int =
    let val norm = String.map (fn #"-" => #"~" | c => c) (trim s)
    in
      case Int.fromString norm of
        SOME v => v
      | NONE => E.fail (E.CodecError, ctx ^ ": expected integer, got '" ^ s ^ "'")
    end

  fun parseInf (ctx : string, s : string) : IntInf.int =
    let val norm = String.map (fn #"-" => #"~" | c => c) (trim s)
    in
      case IntInf.fromString norm of
        SOME v => v
      | NONE => E.fail (E.CodecError, ctx ^ ": expected integer, got '" ^ s ^ "'")
    end

  fun parseReal (ctx : string, s : string) : real =
    let val norm = String.map (fn #"-" => #"~" | c => c) (trim s)
    in
      case Real.fromString norm of
        SOME v =>
          if Real.isFinite v then v
          else E.fail (E.CodecError, ctx ^ ": non-finite number '" ^ s ^ "'")
      | NONE => E.fail (E.CodecError, ctx ^ ": expected real, got '" ^ s ^ "'")
    end

  fun nint (x : real) : IntInf.int =
    Real.toLargeInt IEEEReal.TO_NEGINF (x + 0.5)

  fun ceilInf (x : real) : IntInf.int =
    Real.toLargeInt IEEEReal.TO_POSINF x

  fun splitColon (line : string) : (string * string) option =
    let
      val n = String.size line
      fun find i =
        if i >= n then NONE
        else if String.sub (line, i) = #":" then
          SOME (upper (trim (String.substring (line, 0, i))),
                trim (String.substring (line, i + 1, n - i - 1)))
        else find (i + 1)
    in
      find 0
    end

  (* ---- Distance Metrics (Exact TSPLIB Formulas) ---- *)

  val pi : real = 3.14159265358979323846

  fun geoRad (x : real) : real =
    let
      val deg = Real.fromInt (Real.trunc x)
      val min = x - deg
    in
      pi * (deg + 5.0 * min / 3.0) / 180.0
    end

  fun distFromCoords (wt : string, (x1, y1) : real * real, (x2, y2) : real * real) : IntInf.int =
    let
      val dx = x1 - x2
      val dy = y1 - y2
    in
      if wt = "EUC_2D" then nint (Math.sqrt (dx * dx + dy * dy))
      else if wt = "CEIL_2D" then ceilInf (Math.sqrt (dx * dx + dy * dy))
      else if wt = "ATT" then
        let
          val rij = Math.sqrt ((dx * dx + dy * dy) / 10.0)
          val tij = Real.toLargeInt IEEEReal.TO_NEGINF (rij + 0.5)
        in
          if Real.fromLargeInt tij < rij then IntInf.+ (tij, IntInf.fromInt 1) else tij
        end
      else if wt = "GEO" then
        let
          val lat1 = geoRad x1 val lon1 = geoRad y1
          val lat2 = geoRad x2 val lon2 = geoRad y2
          val q1 = Math.cos (lon1 - lon2)
          val q2 = Math.cos (lat1 - lat2)
          val q3 = Math.cos (lat1 + lat2)
          val arg = Real.max (~1.0, Real.min (1.0, 0.5 * ((1.0 + q1) * q2 - (1.0 - q1) * q3)))
          val rrr = 6378.388
        in
          Real.toLargeInt IEEEReal.TO_NEGINF (rrr * Math.acos arg + 1.0)
        end
      else E.fail (E.CodecError, "unsupported TSPLIB EDGE_WEIGHT_TYPE '" ^ wt ^ "'")
    end

  fun buildExplicitMatrix (n : int, fmt : string, vals : IntInf.int vector) : IntInf.int vector =
    let
      val mat = Array.array (n * n, z0)
      val len = Vector.length vals
      val pos = ref 0
      fun nextVal () =
        if !pos >= len then E.fail (E.CodecError, "EXPLICIT matrix has too few entries")
        else let val v = Vector.sub (vals, !pos) in pos := !pos + 1; v end
      fun setBoth (i, j, v) =
        (Array.update (mat, i * n + j, v); Array.update (mat, j * n + i, v))
      val () =
        if fmt = "FULL_MATRIX" orelse fmt = "" then
          let
            fun lpI i = if i >= n then () else
              let fun lpJ j = if j >= n then () else (Array.update (mat, i * n + j, nextVal ()); lpJ (j + 1))
              in lpJ 0; lpI (i + 1) end
          in lpI 0 end
        else if fmt = "UPPER_ROW" then
          let
            fun lpI i = if i >= n then () else
              let fun lpJ j = if j >= n then () else (setBoth (i, j, nextVal ()); lpJ (j + 1))
              in lpJ (i + 1); lpI (i + 1) end
          in lpI 0 end
        else if fmt = "UPPER_DIAG_ROW" then
          let
            fun lpI i = if i >= n then () else
              let fun lpJ j = if j >= n then () else (setBoth (i, j, nextVal ()); lpJ (j + 1))
              in lpJ i; lpI (i + 1) end
          in lpI 0 end
        else if fmt = "LOWER_ROW" then
          let
            fun lpI i = if i >= n then () else
              let fun lpJ j = if j >= i then () else (setBoth (i, j, nextVal ()); lpJ (j + 1))
              in lpJ 0; lpI (i + 1) end
          in lpI 0 end
        else if fmt = "LOWER_DIAG_ROW" then
          let
            fun lpI i = if i >= n then () else
              let fun lpJ j = if j > i then () else (setBoth (i, j, nextVal ()); lpJ (j + 1))
              in lpJ 0; lpI (i + 1) end
          in lpI 0 end
        else if fmt = "UPPER_COL" then
          let
            fun lpJ j = if j >= n then () else
              let fun lpI i = if i >= j then () else (setBoth (i, j, nextVal ()); lpI (i + 1))
              in lpI 0; lpJ (j + 1) end
          in lpJ 0 end
        else if fmt = "UPPER_DIAG_COL" then
          let
            fun lpJ j = if j >= n then () else
              let fun lpI i = if i > j then () else (setBoth (i, j, nextVal ()); lpI (i + 1))
              in lpI 0; lpJ (j + 1) end
          in lpJ 0 end
        else if fmt = "LOWER_COL" then
          let
            fun lpJ j = if j >= n then () else
              let fun lpI i = if i >= n then () else (setBoth (i, j, nextVal ()); lpI (i + 1))
              in lpI (j + 1); lpJ (j + 1) end
          in lpJ 0 end
        else if fmt = "LOWER_DIAG_COL" then
          let
            fun lpJ j = if j >= n then () else
              let fun lpI i = if i >= n then () else (setBoth (i, j, nextVal ()); lpI (i + 1))
              in lpI j; lpJ (j + 1) end
          in lpJ 0 end
        else E.fail (E.CodecError, "unsupported TSPLIB EDGE_WEIGHT_FORMAT '" ^ fmt ^ "'")
    in
      Array.vector mat
    end

  fun makeMatrixArcFn (idx : I.t, n : int, mat : IntInf.int vector) : int * int -> IntInf.int =
    fn (fromIdx, toIdx) =>
      let
        val u = I.indexToNode (idx, fromIdx)
        val v = I.indexToNode (idx, toIdx)
      in
        Vector.sub (mat, u * n + v)
      end

  fun makeCoordArcFn (idx : I.t, wt : string, coords : (real * real) vector) : int * int -> IntInf.int =
    fn (fromIdx, toIdx) =>
      let
        val u = I.indexToNode (idx, fromIdx)
        val v = I.indexToNode (idx, toIdx)
      in
        if u = v then z0
        else distFromCoords (wt, Vector.sub (coords, u), Vector.sub (coords, v))
      end

  (* ---- Shared TSPLIB / CVRPLIB Section Parser ---- *)

  datatype tsplib_sec = SecHeader | SecCoords | SecWeights | SecDemands | SecDepots | SecSkip

  type tsplib_parsed = {
    name : string,
    dim : int,
    capacity : IntInf.int option,
    wt : string,
    wf : string,
    coords : (real * real) vector option,
    weights : IntInf.int vector option,
    demands : IntInf.int vector option,
    depot : int
  }

  fun parseTsplibCore (lim : L.t, text : string) : tsplib_parsed =
    let
      val () = checkBytes (lim, text)
      val lines = splitLines text
      val nameRef = ref "tsplib"
      val dimRef = ref ~1
      val capRef = ref (NONE : IntInf.int option)
      val wtRef = ref "EUC_2D"
      val wfRef = ref ""
      val secRef = ref SecHeader
      val coordLines = ref ([] : (int * real * real) list)
      val weightToks = ref ([] : IntInf.int list)
      val demandLines = ref ([] : (int * IntInf.int) list)
      val depotsRev = ref ([] : int list)

      fun checkDim () =
        let val n = !dimRef
        in
          if n <= 0 then E.fail (E.CodecError, "TSPLIB missing positive DIMENSION")
          else if n > #maxNodes lim then E.fail (E.LimitExceeded, "TSPLIB DIMENSION exceeds maxNodes")
          else n
        end

      fun processLine raw =
        let val s = trim raw
        in
          if s = "" then ()
          else
            let val u = upper s
            in
              if u = "EOF" then secRef := SecSkip
              else if u = "NODE_COORD_SECTION" then (ignore (checkDim ()); secRef := SecCoords)
              else if u = "EDGE_WEIGHT_SECTION" then (ignore (checkDim ()); secRef := SecWeights)
              else if u = "DEMAND_SECTION" then (ignore (checkDim ()); secRef := SecDemands)
              else if u = "DEPOT_SECTION" then (ignore (checkDim ()); secRef := SecDepots)
              else if u = "DISPLAY_DATA_SECTION" orelse u = "TOUR_SECTION" then secRef := SecSkip
              else
                case !secRef of
                  SecHeader =>
                    (case splitColon s of
                       SOME ("NAME", v) => nameRef := v
                     | SOME ("DIMENSION", v) =>
                         let val n = parseInt ("DIMENSION", v)
                         in
                           if n <= 0 then E.fail (E.CodecError, "DIMENSION must be positive")
                           else if n > #maxNodes lim then E.fail (E.LimitExceeded, "DIMENSION exceeds maxNodes")
                           else dimRef := n
                         end
                     | SOME ("CAPACITY", v) => capRef := SOME (parseInf ("CAPACITY", v))
                     | SOME ("EDGE_WEIGHT_TYPE", v) => wtRef := upper v
                     | SOME ("EDGE_WEIGHT_FORMAT", v) => wfRef := upper v
                     | _ => ())
                | SecCoords =>
                    (case splitTokens s of
                       idS :: xS :: yS :: _ =>
                         coordLines := (parseInt ("NODE_COORD", idS), parseReal ("x", xS), parseReal ("y", yS)) :: !coordLines
                     | _ => E.fail (E.CodecError, "malformed NODE_COORD_SECTION line: " ^ s))
                | SecWeights =>
                    List.app (fn tok => weightToks := parseInf ("EDGE_WEIGHT", tok) :: !weightToks) (splitTokens s)
                | SecDemands =>
                    (case splitTokens s of
                       idS :: dS :: _ =>
                         demandLines := (parseInt ("DEMAND", idS), parseInf ("demand", dS)) :: !demandLines
                     | _ => E.fail (E.CodecError, "malformed DEMAND_SECTION line: " ^ s))
                | SecDepots =>
                    List.app (fn tok =>
                      let val d = parseInt ("DEPOT", tok)
                      in if d >= 1 then depotsRev := d :: !depotsRev else () end) (splitTokens s)
                | SecSkip => ()
            end
        end
      val () = List.app processLine lines
      val n = checkDim ()

      val coordsOpt =
        if List.null (!coordLines) then NONE
        else
          let
            val arr = Array.array (n, (0.0, 0.0))
            val () =
              List.app (fn (id, x, y) =>
                let val i = id - 1
                in
                  if i < 0 orelse i >= n then E.fail (E.CodecError, "coordinate node id out of range")
                  else Array.update (arr, i, (x, y))
                end) (!coordLines)
          in SOME (Array.vector arr) end

      val weightsOpt =
        if !wtRef = "EXPLICIT" then
          SOME (buildExplicitMatrix (n, !wfRef, Vector.fromList (List.rev (!weightToks))))
        else NONE

      val demandsOpt =
        if List.null (!demandLines) then NONE
        else
          let
            val arr = Array.array (n, z0)
            val () =
              List.app (fn (id, d) =>
                let val i = id - 1
                in
                  if i < 0 orelse i >= n then E.fail (E.CodecError, "demand node id out of range")
                  else Array.update (arr, i, d)
                end) (!demandLines)
          in SOME (Array.vector arr) end

      val depotIdx =
        case List.rev (!depotsRev) of
          d :: _ =>
            if d - 1 >= 0 andalso d - 1 < n then d - 1
            else E.fail (E.CodecError, "depot node id out of range")
        | [] => 0
    in
      {
        name = !nameRef,
        dim = n,
        capacity = !capRef,
        wt = !wtRef,
        wf = !wfRef,
        coords = coordsOpt,
        weights = weightsOpt,
        demands = demandsOpt,
        depot = depotIdx
      }
    end

  (* ---- 1. TSPLIB ---- *)

  fun parseTsplib (lim : L.t) (text : string) : M.t =
    let
      val p = parseTsplibCore (lim, text)
      val n = #dim p
      val idx = I.createWithLimits lim {
        numNodes = n,
        numVehicles = 1,
        starts = Vector.fromList [#depot p],
        ends = Vector.fromList [#depot p]
      }
      val arcFn =
        case (#weights p, #coords p) of
          (SOME mat, _) => makeMatrixArcFn (idx, n, mat)
        | (NONE, SOME cs) => makeCoordArcFn (idx, #wt p, cs)
        | (NONE, NONE) => E.fail (E.CodecError, "TSPLIB instance has neither coordinates nor explicit weights")
      val m0 = M.emptyWithLimits lim idx
      val m1 = M.withName (#name p, m0)
      val m2 = M.setArcCostEvaluatorOfAllVehicles arcFn m1
    in
      case #coords p of
        SOME cs => M.setCoordinates cs m2
      | NONE => m2
    end

  (* ---- 2. CVRPLIB ---- *)

  fun inferVehiclesFromName (name : string) : int option =
    let
      val s = upper name
      val n = String.size s
      fun scan i =
        if i + 2 >= n then NONE
        else if String.sub (s, i) = #"-" andalso String.sub (s, i + 1) = #"K" then
          let
            fun digits j =
              if j < n andalso Char.isDigit (String.sub (s, j)) then digits (j + 1) else j
            val e = digits (i + 2)
          in
            if e > i + 2 then Int.fromString (String.substring (s, i + 2, e - (i + 2)))
            else scan (i + 1)
          end
        else scan (i + 1)
    in
      scan 0
    end

  fun parseCvrplib (lim : L.t) (vehOpt : int option) (text : string) : M.t =
    let
      val p = parseTsplibCore (lim, text)
      val n = #dim p
      val cap =
        case #capacity p of
          SOME c => if IntInf.> (c, z0) then c else E.fail (E.CodecError, "CVRPLIB CAPACITY must be positive")
        | NONE => E.fail (E.CodecError, "CVRPLIB missing CAPACITY header")
      val demands =
        case #demands p of
          SOME ds => ds
        | NONE => E.fail (E.CodecError, "CVRPLIB missing DEMAND_SECTION")
      val totalDem = Vector.foldl IntInf.+ z0 demands
      val nv =
        case vehOpt of
          SOME k => k
        | NONE =>
            (case inferVehiclesFromName (#name p) of
               SOME k => k
             | NONE =>
                 let val minV = IntInf.toInt (IntInf.div (IntInf.+ (totalDem, IntInf.- (cap, IntInf.fromInt 1)), cap))
                 in Int.max (1, minV + 1) end)
      val idx = I.createWithLimits lim {
        numNodes = n,
        numVehicles = nv,
        starts = Vector.tabulate (nv, fn _ => #depot p),
        ends = Vector.tabulate (nv, fn _ => #depot p)
      }
      val arcFn =
        case (#weights p, #coords p) of
          (SOME mat, _) => makeMatrixArcFn (idx, n, mat)
        | (NONE, SOME cs) => makeCoordArcFn (idx, #wt p, cs)
        | (NONE, NONE) => E.fail (E.CodecError, "CVRPLIB missing coordinates and weights")
      fun capTransit (fromIdx, _) = Vector.sub (demands, I.indexToNode (idx, fromIdx))
      val m0 = M.withName (#name p, M.emptyWithLimits lim idx)
      val m1 = M.setArcCostEvaluatorOfAllVehicles arcFn m0
      val m2 =
        case #coords p of
          SOME cs => M.setCoordinates cs m1
        | NONE => m1
    in
      M.addDimension {
        name = "Capacity",
        transit = capTransit,
        slackMax = z0,
        capacity = cap,
        fixStartCumulToZero = true
      } m2
    end

  (* ---- 3. Solomon VRPTW ---- *)

  fun parseSolomon (lim : L.t) (text : string) : M.t =
    let
      val () = checkBytes (lim, text)
      val lines = List.filter (fn s => s <> "") (List.map trim (splitLines text))
      val name = case lines of h :: _ => h | [] => E.fail (E.CodecError, "empty Solomon input")
      (* Find VEHICLE header line and read next numeric pair; find CUSTOMER header and read 7-column rows *)
      fun findSection (tag, []) = []
        | findSection (tag, h :: t) =
            if String.isSubstring tag (upper h) then t else findSection (tag, t)
      val afterVeh = findSection ("VEHICLE", lines)
      fun firstNumPair [] = E.fail (E.CodecError, "Solomon missing NUMBER CAPACITY values")
        | firstNumPair (h :: t) =
            (case splitTokens h of
               a :: b :: _ =>
                 if Char.isDigit (String.sub (a, 0)) then
                   (parseInt ("Solomon vehicles", a), parseInf ("Solomon capacity", b))
                 else firstNumPair t
             | _ => firstNumPair t)
      val (nv, cap) = firstNumPair afterVeh
      val afterCust = findSection ("CUSTOMER", lines)
      fun parseRows ([], acc) = List.rev acc
        | parseRows (h :: t, acc) =
            (case splitTokens h of
               idS :: xS :: yS :: demS :: rdyS :: dueS :: srvS :: _ =>
                 if Char.isDigit (String.sub (idS, 0)) then
                   parseRows (t,
                     (parseInt ("id", idS), parseReal ("x", xS), parseReal ("y", yS),
                      parseInf ("demand", demS), parseInf ("ready", rdyS),
                      parseInf ("due", dueS), parseInf ("service", srvS)) :: acc)
                 else parseRows (t, acc)
             | _ => parseRows (t, acc))
      val rows = parseRows (afterCust, [])
      val n = List.length rows
      val () =
        if n < 2 then E.fail (E.CodecError, "Solomon requires at least depot + 1 customer")
        else if n > #maxNodes lim then E.fail (E.LimitExceeded, "Solomon node count exceeds maxNodes")
        else ()
      val coords = Vector.fromList (List.map (fn (_, x, y, _, _, _, _) => (x, y)) rows)
      val demands = Vector.fromList (List.map (fn (_, _, _, d, _, _, _) => d) rows)
      val readys = Vector.fromList (List.map (fn (_, _, _, _, r, _, _) => r) rows)
      val dues = Vector.fromList (List.map (fn (_, _, _, _, _, u, _) => u) rows)
      val services = Vector.fromList (List.map (fn (_, _, _, _, _, _, s) => s) rows)
      val horizon = Vector.foldl (fn (u, a) => if IntInf.> (u, a) then u else a) z0 dues
      val idx = I.createWithLimits lim {
        numNodes = n,
        numVehicles = nv,
        starts = Vector.tabulate (nv, fn _ => 0),
        ends = Vector.tabulate (nv, fn _ => 0)
      }
      val distFn = makeCoordArcFn (idx, "EUC_2D", coords)
      fun capTransit (fromIdx, _) = Vector.sub (demands, I.indexToNode (idx, fromIdx))
      fun timeTransit (fromIdx, toIdx) =
        IntInf.+ (Vector.sub (services, I.indexToNode (idx, fromIdx)), distFn (fromIdx, toIdx))
      val m0 = M.withName (name, M.emptyWithLimits lim idx)
      val m1 = M.setCoordinates coords (M.setArcCostEvaluatorOfAllVehicles distFn m0)
      val m2 = M.addDimension {
        name = "Capacity", transit = capTransit, slackMax = z0, capacity = cap, fixStartCumulToZero = true
      } m1
      val m3 = M.addDimension {
        name = "Time", transit = timeTransit, slackMax = horizon, capacity = horizon, fixStartCumulToZero = false
      } m2
      val ni = I.numIndices idx
      fun setWins (i, m) =
        if i >= ni then m
        else
          let val node = I.indexToNode (idx, i)
          in setWins (i + 1, M.setCumulRange ("Time", i, Vector.sub (readys, node), Vector.sub (dues, node)) m) end
    in
      setWins (0, m3)
    end

  (* ---- 4. Li-Lim PDPTW ---- *)

  fun parseLiLim (lim : L.t) (text : string) : M.t =
    let
      val () = checkBytes (lim, text)
      val lines = List.filter (fn s => s <> "") (List.map trim (splitLines text))
      val (nv, cap, speed, restLines) =
        case lines of
          h :: t =>
            (case splitTokens h of
               vS :: cS :: spS :: _ =>
                 (parseInt ("LiLim vehicles", vS), parseInf ("LiLim capacity", cS),
                  Real.max (1.0, parseReal ("LiLim speed", spS)), t)
             | vS :: cS :: [] =>
                 (parseInt ("LiLim vehicles", vS), parseInf ("LiLim capacity", cS), 1.0, t)
             | _ => E.fail (E.CodecError, "malformed Li-Lim header"))
        | [] => E.fail (E.CodecError, "empty Li-Lim input")
      fun parseRows ([], acc) = List.rev acc
        | parseRows (h :: t, acc) =
            (case splitTokens h of
               idS :: xS :: yS :: demS :: rdyS :: dueS :: srvS :: pS :: dS :: _ =>
                 parseRows (t,
                   (parseInt ("id", idS), parseReal ("x", xS), parseReal ("y", yS),
                    parseInf ("demand", demS), parseInf ("ready", rdyS),
                    parseInf ("due", dueS), parseInf ("service", srvS),
                    parseInt ("pickupIdx", pS), parseInt ("deliveryIdx", dS)) :: acc)
             | _ => E.fail (E.CodecError, "malformed Li-Lim row: " ^ h))
      val rows = parseRows (restLines, [])
      val n = List.length rows
      val () =
        if n < 2 then E.fail (E.CodecError, "Li-Lim requires depot + visits")
        else if n > #maxNodes lim then E.fail (E.LimitExceeded, "Li-Lim node count exceeds maxNodes")
        else ()
      val coords = Vector.fromList (List.map (fn (_, x, y, _, _, _, _, _, _) => (x, y)) rows)
      val demands = Vector.fromList (List.map (fn (_, _, _, d, _, _, _, _, _) => d) rows)
      val readys = Vector.fromList (List.map (fn (_, _, _, _, r, _, _, _, _) => r) rows)
      val dues = Vector.fromList (List.map (fn (_, _, _, _, _, u, _, _, _) => u) rows)
      val services = Vector.fromList (List.map (fn (_, _, _, _, _, _, s, _, _) => s) rows)
      val horizon = Vector.foldl (fn (u, a) => if IntInf.> (u, a) then u else a) z0 dues
      val idx = I.createWithLimits lim {
        numNodes = n,
        numVehicles = nv,
        starts = Vector.tabulate (nv, fn _ => 0),
        ends = Vector.tabulate (nv, fn _ => 0)
      }
      fun distFn (fromIdx, toIdx) =
        let
          val u = I.indexToNode (idx, fromIdx)
          val v = I.indexToNode (idx, toIdx)
        in
          if u = v then z0
          else
            let
              val (x1, y1) = Vector.sub (coords, u)
              val (x2, y2) = Vector.sub (coords, v)
              val dx = x1 - x2
              val dy = y1 - y2
            in
              nint (Math.sqrt (dx * dx + dy * dy) / speed)
            end
        end
      fun capTransit (fromIdx, _) = Vector.sub (demands, I.indexToNode (idx, fromIdx))
      fun timeTransit (fromIdx, toIdx) =
        IntInf.+ (Vector.sub (services, I.indexToNode (idx, fromIdx)), distFn (fromIdx, toIdx))
      val m0 = M.withName ("lilim", M.emptyWithLimits lim idx)
      val m1 = M.setCoordinates coords (M.setArcCostEvaluatorOfAllVehicles distFn m0)
      val m2 = M.addDimension {
        name = "Capacity", transit = capTransit, slackMax = z0, capacity = cap, fixStartCumulToZero = true
      } m1
      val m3 = M.addDimension {
        name = "Time", transit = timeTransit, slackMax = horizon, capacity = horizon, fixStartCumulToZero = false
      } m2
      val ni = I.numIndices idx
      fun setWins (i, m) =
        if i >= ni then m
        else
          let val node = I.indexToNode (idx, i)
          in setWins (i + 1, M.setCumulRange ("Time", i, Vector.sub (readys, node), Vector.sub (dues, node)) m) end
      val m4 = setWins (0, m3)
      (* Register pickup-and-delivery pairs *)
      val m5 =
        List.foldl (fn ((nodeId, _, _, _, _, _, _, pIdx, dIdx), m) =>
          if nodeId > 0 andalso pIdx = 0 andalso dIdx > 0 andalso dIdx < n then
            case (I.nodeToIndex (idx, nodeId), I.nodeToIndex (idx, dIdx)) of
              (SOME pI, SOME dI) =>
                M.addPickupAndDelivery {pickup = pI, delivery = dI, policy = M.PdNoOrder} m
            | _ => m
          else m) m4 rows
    in
      m5
    end

  (* ---- 5. TSPTW ---- *)

  fun parseTsptw (lim : L.t) (text : string) : M.t =
    let
      val () = checkBytes (lim, text)
      val lines =
        List.filter (fn s => s <> "" andalso String.sub (s, 0) <> #"#") (List.map trim (splitLines text))
      val () = if List.null lines then E.fail (E.CodecError, "empty TSPTW input") else ()
      val firstToks = splitTokens (hd lines)
    in
      if List.length firstToks = 1 then
        (* Explicit distance matrix format: n, n x n matrix rows, n window lines "ready due" *)
        let
          val n = parseInt ("TSPTW n", hd firstToks)
          val () =
            if n < 2 then E.fail (E.CodecError, "TSPTW n must be >= 2")
            else if n > #maxNodes lim then E.fail (E.LimitExceeded, "TSPTW n exceeds maxNodes")
            else ()
          val allNums =
            List.concat (List.map (fn l => List.map (fn tok => parseInf ("TSPTW", tok)) (splitTokens l)) (tl lines))
          val need = n * n + 2 * n
          val () =
            if List.length allNums < need then
              E.fail (E.CodecError, "TSPTW explicit input truncated")
            else ()
          val mat = Vector.fromList (List.take (allNums, n * n))
          val winFlat = Vector.fromList (List.drop (allNums, n * n))
          val readys = Vector.tabulate (n, fn i => Vector.sub (winFlat, 2 * i))
          val dues = Vector.tabulate (n, fn i => Vector.sub (winFlat, 2 * i + 1))
          val horizon = Vector.foldl (fn (u, a) => if IntInf.> (u, a) then u else a) z0 dues
          val idx = I.createWithLimits lim {
            numNodes = n, numVehicles = 1, starts = Vector.fromList [0], ends = Vector.fromList [0]
          }
          val arcFn = makeMatrixArcFn (idx, n, mat)
          val m0 = M.withName ("tsptw", M.emptyWithLimits lim idx)
          val m1 = M.setArcCostEvaluatorOfAllVehicles arcFn m0
          val m2 = M.addDimension {
            name = "Time", transit = arcFn, slackMax = horizon, capacity = horizon, fixStartCumulToZero = false
          } m1
          val ni = I.numIndices idx
          fun setW (i, m) =
            if i >= ni then m
            else
              let val nd = I.indexToNode (idx, i)
              in setW (i + 1, M.setCumulRange ("Time", i, Vector.sub (readys, nd), Vector.sub (dues, nd)) m) end
        in
          setW (0, m2)
        end
      else
        (* Coordinate tabular TSPTW: rows "id x y [demand] ready due [service]" *)
        let
          fun parseRow l =
            case splitTokens l of
              _ :: xS :: yS :: _ :: rdyS :: dueS :: srvS :: _ =>
                SOME (parseReal ("x", xS), parseReal ("y", yS),
                      parseInf ("ready", rdyS), parseInf ("due", dueS), parseInf ("service", srvS))
            | _ :: xS :: yS :: rdyS :: dueS :: [] =>
                SOME (parseReal ("x", xS), parseReal ("y", yS),
                      parseInf ("ready", rdyS), parseInf ("due", dueS), z0)
            | _ => NONE
          val rows = List.mapPartial parseRow lines
          val n = List.length rows
          val () =
            if n < 2 then E.fail (E.CodecError, "TSPTW requires at least 2 nodes")
            else if n > #maxNodes lim then E.fail (E.LimitExceeded, "TSPTW exceeds maxNodes")
            else ()
          val coords = Vector.fromList (List.map (fn (x, y, _, _, _) => (x, y)) rows)
          val readys = Vector.fromList (List.map (fn (_, _, r, _, _) => r) rows)
          val dues = Vector.fromList (List.map (fn (_, _, _, u, _) => u) rows)
          val srvs = Vector.fromList (List.map (fn (_, _, _, _, s) => s) rows)
          val horizon = Vector.foldl (fn (u, a) => if IntInf.> (u, a) then u else a) z0 dues
          val idx = I.createWithLimits lim {
            numNodes = n, numVehicles = 1, starts = Vector.fromList [0], ends = Vector.fromList [0]
          }
          val distFn = makeCoordArcFn (idx, "EUC_2D", coords)
          fun timeFn (a, b) = IntInf.+ (Vector.sub (srvs, I.indexToNode (idx, a)), distFn (a, b))
          val m0 = M.setCoordinates coords (M.setArcCostEvaluatorOfAllVehicles distFn (M.withName ("tsptw", M.emptyWithLimits lim idx)))
          val m1 = M.addDimension {
            name = "Time", transit = timeFn, slackMax = horizon, capacity = horizon, fixStartCumulToZero = false
          } m0
          val ni = I.numIndices idx
          fun setW (i, m) =
            if i >= ni then m
            else
              let val nd = I.indexToNode (idx, i)
              in setW (i + 1, M.setCumulRange ("Time", i, Vector.sub (readys, nd), Vector.sub (dues, nd)) m) end
        in
          setW (0, m1)
        end
    end

  (* ---- 6. PDTSP ---- *)

  fun parsePdtsp (lim : L.t) (text : string) : M.t =
    let
      val () = checkBytes (lim, text)
      val lines = List.filter (fn s => s <> "" andalso String.sub (s, 0) <> #"#") (List.map trim (splitLines text))
      val (n, rowsRaw) =
        case lines of
          h :: t =>
            (case splitTokens h of
               [nS] => (parseInt ("PDTSP n", nS), t)
             | _ => (List.length lines, lines))
        | [] => E.fail (E.CodecError, "empty PDTSP input")
      val () =
        if n < 2 then E.fail (E.CodecError, "PDTSP requires at least 2 nodes")
        else if n > #maxNodes lim then E.fail (E.LimitExceeded, "PDTSP exceeds maxNodes")
        else ()
      val rows =
        List.map (fn l =>
          case splitTokens l of
            idS :: xS :: yS :: pS :: dS :: _ =>
              (parseInt ("id", idS), parseReal ("x", xS), parseReal ("y", yS),
               parseInt ("pickup", pS), parseInt ("delivery", dS))
          | _ => E.fail (E.CodecError, "malformed PDTSP row: " ^ l)) rowsRaw
      val () = if List.length rows <> n then E.fail (E.CodecError, "PDTSP row count mismatch") else ()
      val coords = Vector.fromList (List.map (fn (_, x, y, _, _) => (x, y)) rows)
      val idx = I.createWithLimits lim {
        numNodes = n, numVehicles = 1, starts = Vector.fromList [0], ends = Vector.fromList [0]
      }
      val distFn = makeCoordArcFn (idx, "EUC_2D", coords)
      val m0 = M.setCoordinates coords (M.setArcCostEvaluatorOfAllVehicles distFn (M.withName ("pdtsp", M.emptyWithLimits lim idx)))
    in
      List.foldl (fn ((id, _, _, pIdx, dIdx), m) =>
        if id > 0 andalso pIdx = 0 andalso dIdx > 0 andalso dIdx < n then
          case (I.nodeToIndex (idx, id), I.nodeToIndex (idx, dIdx)) of
            (SOME pI, SOME dI) => M.addPickupAndDelivery {pickup = pI, delivery = dI, policy = M.PdNoOrder} m
          | _ => m
        else m) m0 rows
    end

  (* ---- 7. CARP (Capacitated Arc Routing Problem) ---- *)

  fun parseCarp (lim : L.t) (text : string) : M.t =
    let
      val () = checkBytes (lim, text)
      val lines = splitLines text
      val nameRef = ref "carp"
      val nVertsRef = ref 0
      val nvRef = ref 1
      val capRef = ref z0
      val depotRef = ref 1
      val modeRef = ref 0 (* 0=header, 1=req edges, 2=non-req edges *)
      val reqEdgesRev = ref ([] : (int * int * IntInf.int * IntInf.int) list)
      val allEdgesRev = ref ([] : (int * int * IntInf.int) list)

      fun parseEdgeLine (isReq : bool, s : string) =
        let
          (* Typical CARP line: "( 1, 2) coste 5 demanda 3" or "1 2 5 3" *)
          val toks = splitTokens s
          val nums =
            List.mapPartial (fn tok =>
              let val norm = String.map (fn #"-" => #"~" | c => c) tok
              in IntInf.fromString norm end) toks
        in
          if isReq then
            (case nums of
               u :: v :: c :: d :: _ =>
                 let val ui = IntInf.toInt u - 1 val vi = IntInf.toInt v - 1
                 in
                   reqEdgesRev := (ui, vi, c, d) :: !reqEdgesRev;
                   allEdgesRev := (ui, vi, c) :: !allEdgesRev
                 end
             | _ => ())
          else
            (case nums of
               u :: v :: c :: _ =>
                 allEdgesRev := (IntInf.toInt u - 1, IntInf.toInt v - 1, c) :: !allEdgesRev
             | _ => ())
        end

      fun proc raw =
        let val s = trim raw
        in
          if s = "" then ()
          else
            let val u = upper s
            in
              if String.isPrefix "LISTA_ARISTAS_REQ" u then modeRef := 1
              else if String.isPrefix "LISTA_ARISTAS_NOREQ" u then modeRef := 2
              else if String.isPrefix "DEPOSITO" u then
                (case splitColon s of
                   SOME (_, v) => depotRef := parseInt ("CARP DEPOSITO", v)
                 | NONE => ())
              else if !modeRef = 0 then
                (case splitColon s of
                   SOME ("NOMBRE", v) => nameRef := v
                 | SOME ("NAME", v) => nameRef := v
                 | SOME ("VERTICES", v) => nVertsRef := parseInt ("CARP VERTICES", v)
                 | SOME ("VEHICULOS", v) => nvRef := parseInt ("CARP VEHICULOS", v)
                 | SOME ("CAPACIDAD", v) => capRef := parseInf ("CARP CAPACIDAD", v)
                 | _ => ())
              else if !modeRef = 1 then parseEdgeLine (true, s)
              else parseEdgeLine (false, s)
            end
        end
      val () = List.app proc lines
      val nV = !nVertsRef
      val reqs = Vector.fromList (List.rev (!reqEdgesRev))
      val nReq = Vector.length reqs
      val () =
        if nV <= 0 orelse nReq <= 0 then E.fail (E.CodecError, "CARP missing vertices or required edges")
        else if nV > #maxNodes lim orelse nReq + 1 > #maxNodes lim then
          E.fail (E.LimitExceeded, "CARP size exceeds maxNodes")
        else if IntInf.<= (!capRef, z0) then E.fail (E.CodecError, "CARP CAPACIDAD must be positive")
        else ()
      val depotV = !depotRef - 1
      val () =
        if depotV < 0 orelse depotV >= nV then E.fail (E.CodecError, "CARP depot out of range") else ()

      (* Floyd-Warshall all-pairs shortest path on underlying undirected road graph *)
      val big = IntInf.pow (IntInf.fromInt 10, 15)
      val dist = Array.array (nV * nV, big)
      val () =
        let fun lp i = if i >= nV then () else (Array.update (dist, i * nV + i, z0); lp (i + 1))
        in lp 0 end
      val () =
        List.app (fn (u, v, c) =>
          if u >= 0 andalso u < nV andalso v >= 0 andalso v < nV then
            (if IntInf.< (c, Array.sub (dist, u * nV + v)) then Array.update (dist, u * nV + v, c) else ();
             if IntInf.< (c, Array.sub (dist, v * nV + u)) then Array.update (dist, v * nV + u, c) else ())
          else ()) (!allEdgesRev)
      val () =
        let
          fun lpK k = if k >= nV then () else
            let
              fun lpI i = if i >= nV then () else
                let
                  val dik = Array.sub (dist, i * nV + k)
                  fun lpJ j = if j >= nV then () else
                    let val alt = IntInf.+ (dik, Array.sub (dist, k * nV + j))
                    in
                      if IntInf.< (alt, Array.sub (dist, i * nV + j)) then
                        Array.update (dist, i * nV + j, alt)
                      else ();
                      lpJ (j + 1)
                    end
                in lpJ 0; lpI (i + 1) end
            in lpI 0; lpK (k + 1) end
        in lpK 0 end

      (* Reduction to CVRP: node 0 = depot, nodes 1..nReq = required edges *)
      val numNodes = nReq + 1
      val nv = Int.max (1, !nvRef)
      val idx = I.createWithLimits lim {
        numNodes = numNodes,
        numVehicles = nv,
        starts = Vector.tabulate (nv, fn _ => 0),
        ends = Vector.tabulate (nv, fn _ => 0)
      }
      fun sp (u, v) = Array.sub (dist, u * nV + v)
      fun arcFn (fromIdx, toIdx) =
        let
          val a = I.indexToNode (idx, fromIdx)
          val b = I.indexToNode (idx, toIdx)
        in
          if a = 0 andalso b = 0 then z0
          else if a = 0 then
            let val (u2, v2, c2, _) = Vector.sub (reqs, b - 1)
            in IntInf.+ (IntInf.min (sp (depotV, u2), sp (depotV, v2)), c2) end
          else if b = 0 then
            let val (u1, v1, _, _) = Vector.sub (reqs, a - 1)
            in IntInf.min (sp (u1, depotV), sp (v1, depotV)) end
          else
            let
              val (u1, v1, _, _) = Vector.sub (reqs, a - 1)
              val (u2, v2, c2, _) = Vector.sub (reqs, b - 1)
              val dMin =
                IntInf.min (IntInf.min (sp (u1, u2), sp (u1, v2)),
                            IntInf.min (sp (v1, u2), sp (v1, v2)))
            in IntInf.+ (dMin, c2) end
        end
      fun capTransit (fromIdx, _) =
        let val a = I.indexToNode (idx, fromIdx)
        in if a = 0 then z0 else #4 (Vector.sub (reqs, a - 1)) end
      val m0 = M.setArcCostEvaluatorOfAllVehicles arcFn (M.withName (!nameRef, M.emptyWithLimits lim idx))
    in
      M.addDimension {
        name = "Capacity", transit = capTransit, slackMax = z0, capacity = !capRef, fixStartCumulToZero = true
      } m0
    end

  (* ---- 8. Canonical Solution Formatter & Parser ---- *)

  fun formatSolution (model : M.t, sol : Sol.solution) : string =
    let
      val idx = M.index model
      val buf = CharBuf.new 256
      val routes = #routes sol
      val nv = Vector.length routes
      val routeNum = ref 1
      fun emitV v =
        if v >= nv then ()
        else
          let val vis = Vector.sub (routes, v)
          in
            if not (List.null vis) then
              (CharBuf.pushString (buf, "Route #" ^ Int.toString (!routeNum) ^ ":");
               List.app (fn i => CharBuf.pushString (buf, " " ^ Int.toString (I.indexToNode (idx, i)))) vis;
               CharBuf.pushChar (buf, #"\n");
               routeNum := !routeNum + 1)
            else ();
            emitV (v + 1)
          end
      val () = emitV 0
      val () = CharBuf.pushString (buf, "Cost " ^ IntInf.toString (#totalCost sol) ^ "\n")
    in
      CharBuf.toString buf
    end

  fun parseSolution (lim : L.t) (idx : I.t) (text : string) : parsed_solution =
    let
      val () = checkBytes (lim, text)
      val nv = I.numVehicles idx
      val routesArr = Array.array (nv, [] : int list)
      val nextVeh = ref 0
      val costOpt = ref (NONE : IntInf.int option)

      fun procLine raw =
        let val s = trim raw
        in
          if s = "" then ()
          else
            let val u = upper s
            in
              if String.isPrefix "ROUTE" u then
                (case splitColon s of
                   NONE => E.fail (E.CodecError, "malformed Route line: " ^ s)
                 | SOME (_, rhs) =>
                     let
                       val v = !nextVeh
                       val () =
                         if v >= nv then
                           E.fail (E.CodecError, "solution contains more routes than numVehicles")
                         else ()
                       val toks = splitTokens rhs
                       val idxs =
                         List.map (fn tok =>
                           let val nd = parseInt ("route node", tok)
                           in
                             case I.nodeToIndex (idx, nd) of
                               SOME i =>
                                 if I.isVisit (idx, i) then i
                                 else E.fail (E.InvalidNode, "node " ^ Int.toString nd ^ " is a depot, not a visit")
                             | NONE => E.fail (E.InvalidNode, "node " ^ Int.toString nd ^ " has no visit index")
                           end) toks
                     in
                       Array.update (routesArr, v, idxs);
                       nextVeh := v + 1
                     end)
              else if String.isPrefix "COST" u then
                (case splitTokens s of
                   _ :: cS :: _ => costOpt := SOME (parseInf ("Cost", cS))
                 | _ => E.fail (E.CodecError, "malformed Cost line: " ^ s))
              else ()
            end
        end
      val () = List.app procLine (splitLines text)
    in
      {routes = Array.vector routesArr, reportedCost = !costOpt}
    end
end
