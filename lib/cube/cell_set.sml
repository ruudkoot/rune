(* Multi-axis N-dimensional OLAP query result tensor (`CellSet.t`), execution
   telemetry, and export bridges to `Rel.t` and `Json.value`.

   Implements: CELL_SET *)
structure CellSet :> CELL_SET =
struct
  (* ---- Types & Exceptions ---- *)

  type axis_pos = {
    ordinal : int,
    members : CubeDim.member_info list
  }

  type axis = {
    axisId : MdxAst.axis_id,
    hierarchies : string list,
    positions : axis_pos vector
  }

  type cell = {
    ordinal : int,
    coords : int list,
    value : CubeVal.cell_val,
    formatted : string,
    formatString : string option,
    solveOrder : int
  }

  type exec_stats = {
    molapHits : int,
    rolapRelBatches : int,
    rolapSqliteBatches : int,
    sqliteRowsFetched : int,
    calcPasses : int,
    cellsEvaluated : int,
    cellsNonEmpty : int,
    pushedSqls : string list
  }

  type t = {
    cubeName : string,
    slicer : CubeDim.member_info list,
    axes : axis vector,
    axisLens : int vector,
    strides : int vector,
    cells : cell vector,
    nonEmptyCnt : int,
    stats : exec_stats
  }

  exception CellBounds of string

  (* ---- Construction & Accessors ---- *)

  fun make {
    cubeName : string,
    slicer : CubeDim.member_info list,
    axes : axis vector,
    cells : cell vector,
    stats : exec_stats
  } : t =
    let
      val nAxes = Vector.length axes
      val axisLens = Vector.map (fn ax => Vector.length (#positions ax)) axes
      val expectedInf =
        Vector.foldl (fn (len, acc) => IntInf.* (acc, IntInf.fromInt len)) (IntInf.fromInt 1) axisLens
      val expectedCount =
        (if nAxes = 0 then 1
         else IntInf.toInt expectedInf)
        handle General.Overflow =>
          raise CellBounds "CellSet.make: axis product exceeds int range"
      val actualCount = Vector.length cells
      val () =
        if actualCount <> expectedCount then
          raise CellBounds ("CellSet.make: expected " ^ Int.toString expectedCount
                            ^ " cells, got " ^ Int.toString actualCount)
        else ()
      val stridesArr = Array.array (nAxes, 1)
      val () =
        let
          fun fill (i, acc) =
            if i >= nAxes then ()
            else
              let
                val len = Vector.sub (axisLens, i)
                val () = Array.update (stridesArr, i, acc)
                val nextAcc =
                  if expectedCount = 0 orelse len = 0 then 0
                  else acc * len
              in
                fill (i + 1, nextAcc)
              end
        in
          fill (0, 1)
        end
      val nonEmptyCnt =
        Vector.foldl (fn (c : cell, acc) =>
          if CubeVal.isEmpty (#value c) then acc else acc + 1) 0 cells
    in
      {
        cubeName = cubeName,
        slicer = slicer,
        axes = axes,
        axisLens = axisLens,
        strides = Array.vector stridesArr,
        cells = cells,
        nonEmptyCnt = nonEmptyCnt,
        stats = stats
      }
    end

  fun cubeName (cs : t) : string = #cubeName cs

  fun slicer (cs : t) : CubeDim.member_info list = #slicer cs

  fun axisCount (cs : t) : int = Vector.length (#axes cs)

  fun axes (cs : t) : axis vector = #axes cs

  fun axisAt (cs : t, i : int) : axis =
    let val axs = #axes cs
    in
      if i < 0 orelse i >= Vector.length axs then
        raise CellBounds ("axisAt: axis index " ^ Int.toString i
                          ^ " out of range [0, " ^ Int.toString (Vector.length axs) ^ ")")
      else
        Vector.sub (axs, i)
    end

  fun cellCount (cs : t) : int = Vector.length (#cells cs)

  fun nonEmptyCount (cs : t) : int = #nonEmptyCnt cs

  fun cellByOrdinal (cs : t, ord : int) : cell =
    let val csVec = #cells cs
    in
      if ord < 0 orelse ord >= Vector.length csVec then
        raise CellBounds ("cellByOrdinal: ordinal " ^ Int.toString ord
                          ^ " out of range [0, " ^ Int.toString (Vector.length csVec) ^ ")")
      else
        Vector.sub (csVec, ord)
    end

  fun cellAt (cs : t, coords : int list) : cell =
    let
      val nAxes = Vector.length (#axes cs)
      val lens = #axisLens cs
      val strides = #strides cs
      fun computeOrd (idx, [], ord) =
            if idx = nAxes then ord
            else raise CellBounds ("cellAt: expected " ^ Int.toString nAxes
                                   ^ " coordinates, got " ^ Int.toString idx)
        | computeOrd (idx, c :: rest, ord) =
            if idx >= nAxes then
              raise CellBounds ("cellAt: too many coordinates (expected "
                                ^ Int.toString nAxes ^ ")")
            else
              let val len = Vector.sub (lens, idx)
              in
                if c < 0 orelse c >= len then
                  raise CellBounds ("cellAt: coordinate " ^ Int.toString c
                                    ^ " at axis " ^ Int.toString idx
                                    ^ " out of range [0, " ^ Int.toString len ^ ")")
                else
                  computeOrd (idx + 1, rest, ord + c * Vector.sub (strides, idx))
              end
      val ord = computeOrd (0, coords, 0)
    in
      cellByOrdinal (cs, ord)
    end

  fun valueAt (cs : t, coords : int list) : CubeVal.cell_val =
    #value (cellAt (cs, coords))

  fun stats (cs : t) : exec_stats = #stats cs

  (* ---- Ecosystem Export Bridges ---- *)

  fun makeUniqueColName (base : string, aIdx : int, hIdx : int, used : StringSet.set) : string * StringSet.set =
    let
      val initial =
        if base = "" then "axis" ^ Int.toString aIdx ^ "_hier" ^ Int.toString hIdx
        else base
      val cand1 =
        if not (StringSet.member (used, initial)) then initial
        else
          let val withAxis = "axis" ^ Int.toString aIdx ^ "_" ^ initial
          in
            if not (StringSet.member (used, withAxis)) then withAxis
            else
              let
                val withBoth = "axis" ^ Int.toString aIdx ^ "_" ^ Int.toString hIdx ^ "_" ^ initial
                fun probe k =
                  let val nm = withBoth ^ "_" ^ Int.toString k
                  in if StringSet.member (used, nm) then probe (k + 1) else nm
                  end
              in
                if not (StringSet.member (used, withBoth)) then withBoth
                else probe 1
              end
          end
    in
      (cand1, StringSet.add (used, cand1))
    end

  fun toRel (cs : t) : Rel.t =
    let
      val axs = #axes cs
      val lens = #axisLens cs
      val strides = #strides cs
      val cells = #cells cs
      val nAxes = Vector.length axs
      val nCells = Vector.length cells

      val reserved = StringSet.fromList ["value", "formatted", "value_str", "solve_order"]

      (* Prepare hierarchy metadata and pre-indexed member-name vectors per axis *)
      fun collectAxes (aIdx, used, accCols) =
        if aIdx >= nAxes then List.rev accCols
        else
          let
            val ax = Vector.sub (axs, aIdx)
            val positions = #positions ax
            val rawHiers =
              case #hierarchies ax of
                [] =>
                  if Vector.length positions > 0 then
                    List.map (fn (m : CubeDim.member_info) =>
                      "[" ^ #dimName m ^ "].[" ^ #hierName m ^ "]")
                      (#members (Vector.sub (positions, 0)))
                  else []
              | hs => hs
            val posNames =
              Vector.map (fn (pos : axis_pos) =>
                Vector.fromList (List.map (fn (m : CubeDim.member_info) => #name m) (#members pos)))
                positions
            fun addHiers ([], _, u, cols) = (u, cols)
              | addHiers (hName :: hs, hIdx, u, cols) =
                  let
                    val (colName, u') = makeUniqueColName (hName, aIdx, hIdx, u)
                    val entry = (colName, aIdx, hIdx, posNames)
                  in
                    addHiers (hs, hIdx + 1, u', entry :: cols)
                  end
            val (used', accCols') = addHiers (rawHiers, 0, used, accCols)
          in
            collectAxes (aIdx + 1, used', accCols')
          end

      val hierEntries = collectAxes (0, reserved, [])

      val hierCols =
        List.map (fn (colName, aIdx, hIdx, posNames) =>
          let
            val len = Vector.sub (lens, aIdx)
            val stride = Vector.sub (strides, aIdx)
            val c = RelCol.string colName
          in
            RelCol.tabulate c nCells (fn ord =>
              let
                val posIdx = (ord div stride) mod len
                val mNames = Vector.sub (posNames, posIdx)
              in
                if hIdx < Vector.length mNames then Vector.sub (mNames, hIdx)
                else ""
              end)
          end) hierEntries

      val valueCol =
        RelCol.tabulateOpt (RelCol.real "value") nCells (fn ord =>
          CubeVal.toRealOpt (#value (Vector.sub (cells, ord))))

      val formattedCol =
        RelCol.tabulate (RelCol.string "formatted") nCells (fn ord =>
          #formatted (Vector.sub (cells, ord)))

      val valueStrCol =
        RelCol.tabulate (RelCol.string "value_str") nCells (fn ord =>
          CubeVal.toString (#value (Vector.sub (cells, ord))))

      val solveOrderCol =
        RelCol.tabulate (RelCol.int "solve_order") nCells (fn ord =>
          #solveOrder (Vector.sub (cells, ord)))
    in
      Rel.fromColumns (hierCols @ [valueCol, formattedCol, valueStrCol, solveOrderCol])
    end

  fun tildeToMinus (s : string) : string =
    let
      val n = String.size s
      fun hasTilde i =
        if i >= n then false
        else if String.sub (s, i) = #"~" then true
        else hasTilde (i + 1)
    in
      if not (hasTilde 0) then s
      else String.translate (fn #"~" => "-" | c => String.str c) s
    end

  fun realToJson (r : real) : Json.value =
    if Real.isNan r orelse not (Real.isFinite r) then
      Json.String (CubeVal.toString (CubeVal.VReal r))
    else if Real.== (r, 0.0) then
      Json.Number "0"
    else
      let
        val s = tildeToMinus (Real.toString r)
        val n = String.size s
      in
        if n > 0 andalso String.sub (s, n - 1) = #"." then
          Json.Number (s ^ "0")
        else
          Json.Number s
      end

  fun cellValToJson (v : CubeVal.cell_val) : Json.value =
    case v of
      CubeVal.Empty => Json.Null
    | CubeVal.VBool b => Json.Bool b
    | CubeVal.VInt64 i => Json.intInf (Int64.toLarge i)
    | CubeVal.VRational q =>
        if Rational.isInt q then Json.intInf (Rational.num q)
        else realToJson (Rational.toReal q)
    | CubeVal.VReal r => realToJson r
    | CubeVal.VString s => Json.String s
    | CubeVal.VDate d => Json.String (CalendarFormat.toIsoDate d)
    | CubeVal.VError e => Json.String (CubeVal.errorTag e)

  fun axisIdToString (id : MdxAst.axis_id) : string =
    case id of
      MdxAst.AxisColumns => "COLUMNS"
    | MdxAst.AxisRows => "ROWS"
    | MdxAst.AxisPages => "PAGES"
    | MdxAst.AxisChapters => "CHAPTERS"
    | MdxAst.AxisSections => "SECTIONS"
    | MdxAst.AxisNum n => "AXIS(" ^ Int.toString n ^ ")"

  fun memberToJson (m : CubeDim.member_info) : Json.value =
    Json.Object [
      ("id", Json.int (#id m)),
      ("dimName", Json.String (#dimName m)),
      ("hierName", Json.String (#hierName m)),
      ("levelName", Json.String (#levelName m)),
      ("levelDepth", Json.int (#levelDepth m)),
      ("name", Json.String (#name m)),
      ("uniqueName", Json.String (#uniqueName m)),
      ("key", Json.String (CubeDim.memberKeyToString (#key m))),
      ("isAll", Json.Bool (#isAll m)),
      ("isLeaf", Json.Bool (#isLeaf m))
    ]

  fun posToJson (pos : axis_pos) : Json.value =
    Json.Object [
      ("ordinal", Json.int (#ordinal pos)),
      ("members", Json.Array (List.map memberToJson (#members pos)))
    ]

  fun axisToJson (ax : axis) : Json.value =
    Json.Object [
      ("ordinal", Json.int (MdxAst.axisOrdinal (#axisId ax))),
      ("axisId", Json.String (axisIdToString (#axisId ax))),
      ("hierarchies", Json.Array (List.map Json.String (#hierarchies ax))),
      ("positions", Json.Array (Vector.foldr (fn (p, acc) => posToJson p :: acc) [] (#positions ax)))
    ]

  fun cellToJson (c : cell) : Json.value =
    Json.Object [
      ("ordinal", Json.int (#ordinal c)),
      ("coords", Json.Array (List.map Json.int (#coords c))),
      ("value", cellValToJson (#value c)),
      ("valueStr", Json.String (CubeVal.toString (#value c))),
      ("formatted", Json.String (#formatted c)),
      ("formatString",
       case #formatString c of
         NONE => Json.Null
       | SOME s => Json.String s),
      ("solveOrder", Json.int (#solveOrder c))
    ]

  fun statsToJson (st : exec_stats) : Json.value =
    Json.Object [
      ("molapHits", Json.int (#molapHits st)),
      ("rolapRelBatches", Json.int (#rolapRelBatches st)),
      ("rolapSqliteBatches", Json.int (#rolapSqliteBatches st)),
      ("sqliteRowsFetched", Json.int (#sqliteRowsFetched st)),
      ("calcPasses", Json.int (#calcPasses st)),
      ("cellsEvaluated", Json.int (#cellsEvaluated st)),
      ("cellsNonEmpty", Json.int (#cellsNonEmpty st)),
      ("pushedSqls", Json.Array (List.map Json.String (#pushedSqls st)))
    ]

  fun toJson (cs : t) : Json.value =
    Json.Object [
      ("cubeName", Json.String (#cubeName cs)),
      ("slicer", Json.Array (List.map memberToJson (#slicer cs))),
      ("axes", Json.Array (Vector.foldr (fn (ax, acc) => axisToJson ax :: acc) [] (#axes cs))),
      ("cells", Json.Array (Vector.foldr (fn (c, acc) => cellToJson c :: acc) [] (#cells cs))),
      ("stats", statsToJson (#stats cs))
    ]
end
