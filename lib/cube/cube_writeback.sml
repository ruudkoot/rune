(* Immutable persistent what-if scenario overlays and SSAS/XMLA UPDATE CUBE
   splashing/allocation engine.

   Implements: CUBE_WRITEBACK *)
structure CubeWriteback :> CUBE_WRITEBACK =
struct
  (* ---- Types & Exceptions ---- *)

  type leaf_coord = string * (string * CubeDim.member_id) list

  exception WritebackError of string

  (* ---- Coordinate Normalization & Persistent Map ---- *)

  fun compareDimPair ((d1 : string, m1 : CubeDim.member_id),
                      (d2 : string, m2 : CubeDim.member_id)) : order =
    case String.compare (d1, d2) of
      EQUAL => Int.compare (m1, m2)
    | ord => ord

  fun normalizeCoord ((meas, dims) : leaf_coord) : leaf_coord =
    (meas, ListSort.sort compareDimPair dims)

  fun compareCoordList ([], []) = EQUAL
    | compareCoordList ([], _ :: _) = LESS
    | compareCoordList (_ :: _, []) = GREATER
    | compareCoordList (x :: xs, y :: ys) =
        case compareDimPair (x, y) of
          EQUAL => compareCoordList (xs, ys)
        | ord => ord

  structure CoordKey =
  struct
    type ord_key = leaf_coord

    fun compare ((m1, d1) : leaf_coord, (m2, d2) : leaf_coord) : order =
      case String.compare (m1, m2) of
        EQUAL => compareCoordList (d1, d2)
      | ord => ord
  end

  structure CoordMap = OrdMapFn (CoordKey)

  type scenario = {
    name : string,
    deltas : CubeVal.cell_val CoordMap.map
  }

  type alloc_result = {
    scenario : scenario,
    leavesUpdated : int,
    targetDelta : CubeVal.cell_val,
    allocatedSum : CubeVal.cell_val
  }

  (* ---- General Helpers ---- *)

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

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun left i =
        if i < n andalso Char.isSpace (String.sub (s, i)) then left (i + 1)
        else i
      fun right j =
        if j > 0 andalso Char.isSpace (String.sub (s, j - 1)) then right (j - 1)
        else j
      val l = left 0
      val r = right n
    in
      if l >= r then "" else String.substring (s, l, r - l)
    end

  fun formatCoords (dims : (string * CubeDim.member_id) list) : string =
    String.concatWith ","
      (List.map (fn (d, id) => d ^ "=" ^ tildeToMinus (Int.toString id)) dims)

  fun isZeroDelta (v : CubeVal.cell_val) : bool =
    case v of
      CubeVal.Empty => true
    | CubeVal.VInt64 i => i = (0 : Int64.int)
    | CubeVal.VRational q => Rational.isZero q
    | CubeVal.VReal r => Real.isFinite r andalso Real.== (r, 0.0)
    | _ => false

  fun addChecked (ctx : string, a : CubeVal.cell_val, b : CubeVal.cell_val) : CubeVal.cell_val =
    let
      val sum = CubeVal.add (a, b)
    in
      case sum of
        CubeVal.VError e =>
          raise WritebackError (ctx ^ ": " ^ CubeVal.errorTag e)
      | _ => sum
    end

  fun applyDeltaToMap (m : CubeVal.cell_val CoordMap.map,
                       coord : leaf_coord,
                       delta : CubeVal.cell_val) : CubeVal.cell_val CoordMap.map =
    if isZeroDelta delta then m
    else
      let
        val combined =
          case CoordMap.find (m, coord) of
            NONE => delta
          | SOME existing => addChecked ("Accumulating writeback delta", existing, delta)
      in
        if isZeroDelta combined then CoordMap.remove (m, coord)
        else CoordMap.insert (m, coord, combined)
      end

  (* ---- Scenario Lifecycle ---- *)

  fun empty (nm : string) : scenario =
    {name = nm, deltas = CoordMap.empty}

  fun name (sc : scenario) : string =
    #name sc

  fun fork (newName : string, sc : scenario) : scenario =
    {name = newName, deltas = #deltas sc}

  fun deltaCount (sc : scenario) : int =
    CoordMap.numItems (#deltas sc)

  fun lookupDelta (sc : scenario, coord : leaf_coord) : CubeVal.cell_val =
    case CoordMap.find (#deltas sc, normalizeCoord coord) of
      SOME v => v
    | NONE => CubeVal.Empty

  fun allDeltas (sc : scenario) : (leaf_coord * CubeVal.cell_val) list =
    CoordMap.listItemsi (#deltas sc)

  (* ---- Numeric Extraction for Allocation ---- *)

  fun toRationalOrRaise (ctx : string, allowEmpty : bool, v : CubeVal.cell_val) : Rational.t =
    case v of
      CubeVal.Empty =>
        if allowEmpty then Rational.zero
        else raise WritebackError (ctx ^ " must be numeric (got Empty)")
    | CubeVal.VInt64 i => Rational.fromIntInf (Int64.toLarge i)
    | CubeVal.VRational q => q
    | CubeVal.VReal r =>
        (case Rational.fromRealExact r of
           SOME q => q
         | NONE => raise WritebackError (ctx ^ " must be finite"))
    | CubeVal.VError e =>
        raise WritebackError (ctx ^ " is an error: " ^ CubeVal.errorTag e)
    | _ =>
        raise WritebackError (ctx ^ " must be numeric")

  fun toRealOrRaise (ctx : string, allowEmpty : bool, v : CubeVal.cell_val) : real =
    case v of
      CubeVal.Empty =>
        if allowEmpty then 0.0
        else raise WritebackError (ctx ^ " must be numeric (got Empty)")
    | CubeVal.VReal r =>
        if Real.isFinite r then r
        else raise WritebackError (ctx ^ " must be finite")
    | CubeVal.VRational q =>
        let val r = Rational.toReal q
        in
          if Real.isFinite r then r
          else raise WritebackError (ctx ^ " overflows IEEE-754 real")
        end
    | CubeVal.VInt64 i => Real.fromLargeInt (Int64.toLarge i)
    | CubeVal.VError e =>
        raise WritebackError (ctx ^ " is an error: " ^ CubeVal.errorTag e)
    | _ =>
        raise WritebackError (ctx ^ " must be numeric")

  (* ---- Allocation Engine ---- *)

  fun checkLeafCount (leaves : 'a list, maxLeaves : int) : int =
    if maxLeaves <= 0 then
      raise WritebackError ("Writeback leaf count exceeds maxLeaves (" ^ Int.toString maxLeaves ^ ")")
    else
      let
        fun loop ([], n) =
              if n = 0 then
                raise WritebackError "Cannot allocate writeback across empty leaf list"
              else n
          | loop (_ :: rest, n) =
              if n >= maxLeaves then
                raise WritebackError ("Writeback leaf count exceeds maxLeaves (" ^ Int.toString maxLeaves ^ ")")
              else loop (rest, n + 1)
      in
        loop (leaves, 0)
      end

  fun isWeightedMode (m : MdxAst.alloc_mode) : bool =
    case m of
      MdxAst.UseWeightedAllocation => true
    | MdxAst.UseWeightedIncrement => true
    | _ => false

  fun allocateRationalLike (allocMode : MdxAst.alloc_mode,
                            currQ : Rational.t,
                            targetQ : Rational.t,
                            k : int,
                            leaves : (leaf_coord * CubeVal.cell_val * CubeVal.cell_val option) list)
                           : Rational.t * (leaf_coord * Rational.t) list =
    let
      val deltaQ = Rational.- (targetQ, currQ)
      val kQ = Rational.fromInt k
      val weighted = isWeightedMode allocMode

      val parsed =
        List.map (fn (coord, baseVal, weightOpt) =>
          let
            val nc = normalizeCoord coord
            val vQ = toRationalOrRaise ("Leaf base value", true, baseVal)
            val wQ =
              if not weighted then Rational.zero
              else
                case weightOpt of
                  SOME w => toRationalOrRaise ("Leaf weight", true, w)
                | NONE => vQ
          in
            (nc, vQ, wQ)
          end) leaves

      val totalW =
        if not weighted then Rational.zero
        else
          List.foldl (fn ((_, _, wQ), acc) => Rational.+ (wQ, acc)) Rational.zero parsed

      val () =
        if weighted andalso Rational.isZero totalW then
          raise WritebackError "Total weight is zero in weighted writeback allocation"
        else ()

      val perLeaf =
        List.map (fn (nc, vQ, wQ) =>
          let
            val dQ =
              case allocMode of
                MdxAst.UseEqualAllocation =>
                  Rational.- (Rational./ (targetQ, kQ), vQ)
              | MdxAst.UseEqualIncrement =>
                  Rational./ (deltaQ, kQ)
              | MdxAst.UseWeightedAllocation =>
                  Rational.- (Rational.* (targetQ, Rational./ (wQ, totalW)), vQ)
              | MdxAst.UseWeightedIncrement =>
                  Rational.* (deltaQ, Rational./ (wQ, totalW))
          in
            (nc, dQ)
          end) parsed
    in
      (deltaQ, perLeaf)
    end

  fun allocateReal (allocMode : MdxAst.alloc_mode,
                    currentTotal : CubeVal.cell_val,
                    targetValue : CubeVal.cell_val,
                    k : int,
                    leaves : (leaf_coord * CubeVal.cell_val * CubeVal.cell_val option) list,
                    sc : scenario) : alloc_result =
    let
      val currR = toRealOrRaise ("Current total", true, currentTotal)
      val targetR = toRealOrRaise ("Target value", false, targetValue)
      val deltaR = targetR - currR
      val () =
        if not (Real.isFinite deltaR) then
          raise WritebackError "Overflow computing real writeback delta"
        else ()
      val kR = Real.fromInt k
      val weighted = isWeightedMode allocMode

      val parsed =
        List.map (fn (coord, baseVal, weightOpt) =>
          let
            val nc = normalizeCoord coord
            val vR = toRealOrRaise ("Leaf base value", true, baseVal)
            val wR =
              if not weighted then 0.0
              else
                case weightOpt of
                  SOME w => toRealOrRaise ("Leaf weight", true, w)
                | NONE => vR
          in
            (nc, vR, wR)
          end) leaves

      val totalW =
        if not weighted then 0.0
        else
          List.foldl (fn ((_, _, wR), acc) => wR + acc) 0.0 parsed

      val () =
        if weighted andalso (not (Real.isFinite totalW) orelse Real.== (totalW, 0.0)) then
          raise WritebackError "Total weight is zero or non-finite in weighted writeback allocation"
        else ()

      val (deltasRev, sumR) =
        List.foldl (fn ((nc, vR, wR), (acc, sAcc)) =>
          let
            val dR =
              case allocMode of
                MdxAst.UseEqualAllocation => (targetR / kR) - vR
              | MdxAst.UseEqualIncrement => deltaR / kR
              | MdxAst.UseWeightedAllocation => (targetR * (wR / totalW)) - vR
              | MdxAst.UseWeightedIncrement => deltaR * (wR / totalW)
          in
            if not (Real.isFinite dR) then
              raise WritebackError "Overflow in real leaf allocation"
            else
              ((nc, dR) :: acc, sAcc + dR)
          end) ([], 0.0) parsed

      val () =
        if not (Real.isFinite sumR) then
          raise WritebackError "Overflow in real allocated sum"
        else ()

      val newMap =
        List.foldl (fn ((nc, dR), m) =>
          applyDeltaToMap (m, nc, CubeVal.VReal dR))
          (#deltas sc) (List.rev deltasRev)
    in
      {
        scenario = {name = #name sc, deltas = newMap},
        leavesUpdated = k,
        targetDelta = CubeVal.VReal deltaR,
        allocatedSum = CubeVal.VReal sumR
      }
    end

  fun allocateInt64 (allocMode : MdxAst.alloc_mode,
                     currentTotal : CubeVal.cell_val,
                     targetValue : CubeVal.cell_val,
                     k : int,
                     leaves : (leaf_coord * CubeVal.cell_val * CubeVal.cell_val option) list,
                     sc : scenario) : alloc_result =
    let
      val currQ = toRationalOrRaise ("Current total", true, currentTotal)
      val targetQ = toRationalOrRaise ("Target value", false, targetValue)
      val (deltaQ, exactPairs) = allocateRationalLike (allocMode, currQ, targetQ, k, leaves)

      (* Hamilton / largest-remainder integer rounding conserving exact integer sum *)
      val exactSumQ =
        List.foldl (fn ((_, q), acc) => Rational.+ (q, acc)) Rational.zero exactPairs
      val targetIntSum = Rational.round exactSumQ

      fun decompose (idx, (nc, q), (acc, fSum)) =
        let
          val fl = Rational.floor q
          val rem = Rational.- (q, Rational.fromIntInf fl)
        in
          ((idx, nc, fl, rem) :: acc, IntInf.+ (fSum, fl))
        end

      fun buildDecomp (_, [], acc, fSum) = (List.rev acc, fSum)
        | buildDecomp (i, x :: xs, acc, fSum) =
            let val (acc', fSum') = decompose (i, x, (acc, fSum))
            in buildDecomp (i + 1, xs, acc', fSum') end

      val (items, floorSum) = buildDecomp (0, exactPairs, [], IntInf.fromInt 0)
      val remNeededBig = IntInf.- (targetIntSum, floorSum)
      val remNeeded =
        (IntInf.toInt remNeededBig)
        handle General.Overflow =>
          raise WritebackError "Integer remainder overflow in PrecInt64 writeback allocation"

      fun cmpByRem ((i1, c1, _, r1), (i2, c2, _, r2)) : order =
        case Rational.compare (r2, r1) of
          EQUAL =>
            (case CoordKey.compare (c1, c2) of
               EQUAL => Int.compare (i1, i2)
             | ord => ord)
        | ord => ord

      val sortedForRem = ListSort.sort cmpByRem items

      fun assignBonus (_, [], acc) = acc
        | assignBonus (remLeft, (idx, nc, fl, _) :: rest, acc) =
            let
              val dBig = if remLeft > 0 then IntInf.+ (fl, IntInf.fromInt 1) else fl
              val d64 =
                (Int64.fromLarge dBig)
                handle General.Overflow =>
                  raise WritebackError "Int64 overflow in writeback leaf delta"
            in
              assignBonus (if remLeft > 0 then remLeft - 1 else 0, rest, (idx, nc, d64) :: acc)
            end

      val assigned = assignBonus (remNeeded, sortedForRem, [])
      val inOrder = ListSort.sort (fn ((i1, _, _), (i2, _, _)) => Int.compare (i1, i2)) assigned

      val (newMap, sumBig) =
        List.foldl (fn ((_, nc, d64), (m, sAcc)) =>
          (applyDeltaToMap (m, nc, CubeVal.VInt64 d64),
           IntInf.+ (sAcc, Int64.toLarge d64)))
          (#deltas sc, IntInf.fromInt 0) inOrder

      val sum64 =
        (Int64.fromLarge sumBig)
        handle General.Overflow =>
          raise WritebackError "Int64 overflow in writeback allocatedSum"

      val targetDeltaVal =
        if Rational.isInt deltaQ then
          (CubeVal.VInt64 (Int64.fromLarge (Rational.num deltaQ))
           handle General.Overflow => CubeVal.VRational deltaQ)
        else
          CubeVal.VRational deltaQ
    in
      {
        scenario = {name = #name sc, deltas = newMap},
        leavesUpdated = k,
        targetDelta = targetDeltaVal,
        allocatedSum = CubeVal.VInt64 sum64
      }
    end

  fun allocateRational (allocMode : MdxAst.alloc_mode,
                        currentTotal : CubeVal.cell_val,
                        targetValue : CubeVal.cell_val,
                        k : int,
                        leaves : (leaf_coord * CubeVal.cell_val * CubeVal.cell_val option) list,
                        sc : scenario) : alloc_result =
    let
      val currQ = toRationalOrRaise ("Current total", true, currentTotal)
      val targetQ = toRationalOrRaise ("Target value", false, targetValue)
      val (deltaQ, perLeaf) = allocateRationalLike (allocMode, currQ, targetQ, k, leaves)

      val (newMap, sumQ) =
        List.foldl (fn ((nc, dQ), (m, sAcc)) =>
          (applyDeltaToMap (m, nc, CubeVal.VRational dQ),
           Rational.+ (sAcc, dQ)))
          (#deltas sc, Rational.zero) perLeaf
    in
      {
        scenario = {name = #name sc, deltas = newMap},
        leavesUpdated = k,
        targetDelta = CubeVal.VRational deltaQ,
        allocatedSum = CubeVal.VRational sumQ
      }
    end

  fun allocate {allocMode, precision, currentTotal, targetValue, leaves, maxLeaves} (sc : scenario) : alloc_result =
    let
      val k = checkLeafCount (leaves, maxLeaves)
    in
      case precision of
        CubeSchema.PrecRational =>
          allocateRational (allocMode, currentTotal, targetValue, k, leaves, sc)
      | CubeSchema.PrecReal =>
          allocateReal (allocMode, currentTotal, targetValue, k, leaves, sc)
      | CubeSchema.PrecInt64 =>
          allocateInt64 (allocMode, currentTotal, targetValue, k, leaves, sc)
    end

  (* ---- Scenario Algebra & Relational / SQLite Export ---- *)

  fun merge {name : string, base : scenario, overlay : scenario} : scenario =
    let
      val combined =
        CoordMap.unionWith
          (fn (v1, v2) => addChecked ("Merging writeback scenarios", v1, v2))
          (#deltas base, #deltas overlay)
      val pruned = CoordMap.filter (fn v => not (isZeroDelta v)) combined
    in
      {name = name, deltas = pruned}
    end

  fun toRel (sc : scenario) : Rel.t =
    let
      val entries = allDeltas sc
      val scName = #name sc
      val colScenario = RelCol.string "scenario"
      val colMeasure = RelCol.string "measure"
      val colCoords = RelCol.string "coords"
      val colDeltaReal = RelCol.real "delta_real"
      val colDeltaStr = RelCol.string "delta_str"
    in
      if List.null entries then
        Rel.empty [
          RelCol.any colScenario,
          RelCol.any colMeasure,
          RelCol.any colCoords,
          RelCol.any colDeltaReal,
          RelCol.any colDeltaStr
        ]
      else
        let
          val scenarios = List.map (fn _ => scName) entries
          val measures = List.map (fn ((m, _), _) => m) entries
          val coords = List.map (fn ((_, ds), _) => formatCoords ds) entries
          val deltaReals = List.map (fn (_, v) => CubeVal.toRealOpt v) entries
          val deltaStrs = List.map (fn (_, v) => CubeVal.toString v) entries
        in
          Rel.fromColumns [
            RelCol.fromList colScenario scenarios,
            RelCol.fromList colMeasure measures,
            RelCol.fromList colCoords coords,
            RelCol.fromOptList colDeltaReal deltaReals,
            RelCol.fromList colDeltaStr deltaStrs
          ]
        end
    end

  fun diff (scA : scenario, scB : scenario) : Rel.t =
    let
      val allKeysMap =
        CoordMap.unionWith (fn (v1, _) => v1) (#deltas scA, #deltas scB)
      val keys = CoordMap.listKeys allKeysMap

      val colMeasure = RelCol.string "measure"
      val colCoords = RelCol.string "coords"
      val colDeltaAReal = RelCol.real "delta_a_real"
      val colDeltaAStr = RelCol.string "delta_a_str"
      val colDeltaBReal = RelCol.real "delta_b_real"
      val colDeltaBStr = RelCol.string "delta_b_str"
      val colDiffReal = RelCol.real "diff_real"
      val colDiffStr = RelCol.string "diff_str"

      val diffRows =
        List.foldl (fn (k, acc) =>
          let
            val dA = lookupDelta (scA, k)
            val dB = lookupDelta (scB, k)
          in
            if CubeVal.equal (dA, dB) then acc
            else
              let val dDiff = CubeVal.sub (dB, dA)
              in (k, dA, dB, dDiff) :: acc
              end
          end) [] keys
      val orderedRows = List.rev diffRows
    in
      if List.null orderedRows then
        Rel.empty [
          RelCol.any colMeasure,
          RelCol.any colCoords,
          RelCol.any colDeltaAReal,
          RelCol.any colDeltaAStr,
          RelCol.any colDeltaBReal,
          RelCol.any colDeltaBStr,
          RelCol.any colDiffReal,
          RelCol.any colDiffStr
        ]
      else
        let
          val measures = List.map (fn ((m, _), _, _, _) => m) orderedRows
          val coords = List.map (fn ((_, ds), _, _, _) => formatCoords ds) orderedRows
          val aReals = List.map (fn (_, dA, _, _) => CubeVal.toRealOpt dA) orderedRows
          val aStrs = List.map (fn (_, dA, _, _) => CubeVal.toString dA) orderedRows
          val bReals = List.map (fn (_, _, dB, _) => CubeVal.toRealOpt dB) orderedRows
          val bStrs = List.map (fn (_, _, dB, _) => CubeVal.toString dB) orderedRows
          val diffReals = List.map (fn (_, _, _, dd) => CubeVal.toRealOpt dd) orderedRows
          val diffStrs = List.map (fn (_, _, _, dd) => CubeVal.toString dd) orderedRows
        in
          Rel.fromColumns [
            RelCol.fromList colMeasure measures,
            RelCol.fromList colCoords coords,
            RelCol.fromOptList colDeltaAReal aReals,
            RelCol.fromList colDeltaAStr aStrs,
            RelCol.fromOptList colDeltaBReal bReals,
            RelCol.fromList colDeltaBStr bStrs,
            RelCol.fromOptList colDiffReal diffReals,
            RelCol.fromList colDiffStr diffStrs
          ]
        end
    end

  fun quoteSqliteIdent (s : string) : string =
    let
      val pieces = String.fields (fn c => c = #"\"") s
    in
      "\"" ^ String.concatWith "\"\"" pieces ^ "\""
    end

  fun commitToSqlite {db : Sqlite.db, tableName : string, scenario : scenario} : unit =
    let
      val () =
        if trimAscii tableName = "" then
          raise WritebackError "Writeback SQLite table name must not be empty"
        else if CharVector.exists (fn c => c = #"\000") tableName then
          raise WritebackError "Writeback SQLite table name must not contain NUL byte"
        else ()
      val tblQ = quoteSqliteIdent tableName
      val createSql =
        "CREATE TABLE IF NOT EXISTS " ^ tblQ ^ " (" ^
        "scenario TEXT NOT NULL, " ^
        "measure TEXT NOT NULL, " ^
        "coords TEXT NOT NULL, " ^
        "delta_real REAL, " ^
        "delta_str TEXT NOT NULL)"
      val insertSql =
        "INSERT INTO " ^ tblQ ^
        " (scenario, measure, coords, delta_real, delta_str) VALUES (?, ?, ?, ?, ?)"
      val entries = allDeltas scenario
      val scName = #name scenario
    in
      Sqlite.withTransaction db SqliteSql.TxImmediate (fn txDb =>
        (Sqlite.exec (txDb, createSql);
         if List.null entries then ()
         else
           Sqlite.withStmt (txDb, insertSql) (fn st =>
             List.app (fn ((meas, dims), delta) =>
               (Sqlite.reset st;
                Sqlite.bindText (st, 1, scName);
                Sqlite.bindText (st, 2, meas);
                Sqlite.bindText (st, 3, formatCoords dims);
                (case CubeVal.toRealOpt delta of
                   SOME r =>
                     if Real.isFinite r then Sqlite.bindReal (st, 4, r)
                     else Sqlite.bindNull (st, 4)
                 | NONE => Sqlite.bindNull (st, 4));
                Sqlite.bindText (st, 5, CubeVal.toString delta);
                ignore (Sqlite.step st))) entries)))
    end
end
