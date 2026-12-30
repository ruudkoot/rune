(* Unit-tagged columnar DataFrames and unit-aligned relational operations
   bridging `lib/units` and `lib/relation` (`Rel.t`, `RelCol.col`).

   Implements: UNIT_REL *)
structure UnitRel :> UNIT_REL =
struct
  type unit_schema = Unit.t StringMap.map

  type t = {
    rel : Rel.t,
    schema : unit_schema
  }

  (* ---- Internal Helpers ---- *)

  fun ensureLinearUnit (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ =>
        UnitError.fail (UnitError.AffineScaleError,
          opName ^ " does not accept affine unit " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " does not accept logarithmic unit " ^ Unit.symbol u)
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then
          UnitError.fail (UnitError.AffineScaleError,
            opName ^ " does not accept affine unit " ^ Unit.symbol u)
        else
          UnitError.fail (UnitError.LogScaleError,
            opName ^ " does not accept special non-linear unit " ^ Unit.symbol u)

  fun ensureFiniteReal (opName : string, x : real) : real =
    if Real.isFinite x then x
    else UnitError.fail (UnitError.Overflow, opName ^ " produced or received non-finite value")

  fun compileLinearScale (scale : Unit.factor) : real -> real =
    let
      val s = Unit.factorToReal scale
      val invR = Unit.factorToReal (Unit.factorInv scale)
    in
      if Real.== (s, 1.0) then (fn x => x)
      else if Unit.factorIsExact scale
              andalso Real.isFinite invR
              andalso invR >= 2.0
              andalso invR <= 9007199254740992.0
              andalso Real.== (Real.realTrunc invR, invR) then
        (fn x => x / invR)
      else
        (fn x => s * x)
    end

  fun ensureKRealCol (opName : string, col : real RelCol.col) : unit =
    case RelCol.kind col of
      RelCol.KReal => ()
    | k =>
        UnitError.fail (UnitError.InvalidArgument,
          opName ^ ": column handle '" ^ RelCol.name col ^ "' has kind "
          ^ RelCol.kindToString k ^ ", expected real")

  fun requireColData (opName : string, ur : t, col : real RelCol.col) : RelCol.col_data * Unit.t =
    let
      val () = ensureKRealCol (opName, col)
      val nm = RelCol.name col
      val () =
        if Rel.hasCol (#rel ur, nm) then ()
        else
          UnitError.fail (UnitError.InvalidArgument,
            opName ^ ": column '" ^ nm ^ "' does not exist in relation")
      val u =
        case StringMap.find (#schema ur, nm) of
          SOME unitVal => unitVal
        | NONE =>
            UnitError.fail (UnitError.InvalidArgument,
              opName ^ ": column '" ^ nm ^ "' has no unit binding in schema")
      val d = Rel.colData (#rel ur, nm)
      val () =
        case RelCol.dataKind d of
          RelCol.KReal => ()
        | k =>
            UnitError.fail (UnitError.InvalidArgument,
              opName ^ ": column '" ^ nm ^ "' has kind " ^ RelCol.kindToString k
              ^ ", expected real")
    in
      (d, u)
    end

  fun toOptVecChecked (opName : string, col : real RelCol.col, d : RelCol.col_data)
        : real option vector =
    RelCol.toOptVector col d
    handle RelCol.TypeMismatch msg =>
      UnitError.fail (UnitError.InvalidArgument, opName ^ ": " ^ msg)

  fun neumaierSumNonNull (v : real option vector) : real * int =
    let
      val n = Vector.length v
      fun loop (i, s, c, cnt) =
        if i >= n then (ensureFiniteReal ("UnitRel", s + c), cnt)
        else
          case Vector.sub (v, i) of
            NONE => loop (i + 1, s, c, cnt)
          | SOME x =>
              let
                val _ = ensureFiniteReal ("UnitRel", x)
                val t = s + x
                val c' =
                  if Real.abs s >= Real.abs x then c + ((s - t) + x)
                  else c + ((x - t) + s)
              in
                loop (i + 1, t, c', cnt + 1)
              end
    in
      loop (0, 0.0, 0.0, 0)
    end

  (* ---- Schema Management ---- *)

  val emptySchema : unit_schema = StringMap.empty

  fun bindUnit (colName : string, u : Unit.t, schema : unit_schema) : unit_schema =
    StringMap.insert (schema, colName, u)

  fun unbindUnit (colName : string, schema : unit_schema) : unit_schema =
    StringMap.remove (schema, colName)

  fun lookupUnit (schema : unit_schema, colName : string) : Unit.t option =
    StringMap.find (schema, colName)

  fun schemaBindings (schema : unit_schema) : (string * Unit.t) list =
    StringMap.toList schema

  (* ---- Construction & Extraction ---- *)

  fun attach (r : Rel.t, schema : unit_schema) : t =
    let
      val () =
        StringMap.appi (fn (colName, _) =>
          if Rel.hasCol (r, colName) then ()
          else
            UnitError.fail (UnitError.InvalidArgument,
              "UnitRel.attach: bound column '" ^ colName ^ "' does not exist in relation"))
          schema
    in
      {rel = r, schema = schema}
    end

  fun rel (ur : t) : Rel.t = #rel ur

  fun schema (ur : t) : unit_schema = #schema ur

  fun fromQuantityVec (col : real RelCol.col, qv : QuantityVec.t) : t =
    let
      val () = ensureKRealCol ("UnitRel.fromQuantityVec", col)
      val cd = RelCol.fromRealVector col (QuantityVec.toVector qv)
      val r = Rel.fromColumns [cd]
      val sch = StringMap.singleton (RelCol.name col, QuantityVec.unit qv)
    in
      {rel = r, schema = sch}
    end

  fun toQuantityVec (ur : t, col : real RelCol.col) : QuantityVec.t =
    let
      val (d, u) = requireColData ("UnitRel.toQuantityVec", ur, col)
      val () = ensureLinearUnit ("UnitRel.toQuantityVec", u)
      val () =
        if RelCol.hasNulls d then
          UnitError.fail (UnitError.InvalidArgument,
            "UnitRel.toQuantityVec: column '" ^ RelCol.name col
            ^ "' contains null values; use toQuantities instead")
        else ()
      val rv =
        RelCol.toRealVector col d
        handle RelCol.TypeMismatch msg =>
          UnitError.fail (UnitError.InvalidArgument, "UnitRel.toQuantityVec: " ^ msg)
        | RelCol.NullValue msg =>
            UnitError.fail (UnitError.InvalidArgument, "UnitRel.toQuantityVec: " ^ msg)
    in
      QuantityVec.fromVector (rv, u)
    end

  fun toQuantities (ur : t, col : real RelCol.col) : Quantity.t option vector =
    let
      val (d, u) = requireColData ("UnitRel.toQuantities", ur, col)
      val () = ensureLinearUnit ("UnitRel.toQuantities", u)
      val optVec = toOptVecChecked ("UnitRel.toQuantities", col, d)
    in
      Vector.map (Option.map (fn x => Quantity.make (x, u))) optVec
    end

  (* ---- Unit-Checked Column Transformations & Joins ---- *)

  fun convertColWith (policy : UnitConvert.policy)
        (ur : t, col : real RelCol.col, dst : Unit.t) : t =
    let
      val (_, src) = requireColData ("UnitRel.convertCol", ur, col)
      val convPlan = UnitConvert.plan {src = src, dst = dst, policy = policy}
      val colExpr = RelExpr.col col
      val newExpr =
        if Unit.sameUnit (src, dst) then
          RelExpr.mapOpt (Option.map (fn x =>
            ensureFiniteReal ("UnitRel.convertCol", x))) colExpr
        else
          case convPlan of
            UnitConvert.ConvLinear {scale} =>
              let
                val applyScale = compileLinearScale scale
              in
                RelExpr.mapOpt (Option.map (fn x =>
                  ensureFiniteReal ("UnitRel.convertCol",
                    applyScale (ensureFiniteReal ("UnitRel.convertCol", x))))) colExpr
              end
          | UnitConvert.ConvAffine {scale, offset} =>
              let
                val applyScale = compileLinearScale scale
                val oVal = Unit.factorToReal offset
              in
                RelExpr.mapOpt (Option.map (fn x =>
                  ensureFiniteReal ("UnitRel.convertCol",
                    applyScale (ensureFiniteReal ("UnitRel.convertCol", x)) + oVal))) colExpr
              end
          | UnitConvert.ConvNonLinear {forward, ...} =>
              RelExpr.mapOpt (Option.map (fn x =>
                ensureFiniteReal ("UnitRel.convertCol",
                  forward (ensureFiniteReal ("UnitRel.convertCol", x))))) colExpr
      val rel' = Rel.materialize (Rel.withCol (col, newExpr) (#rel ur))
      val sch' = StringMap.insert (#schema ur, RelCol.name col, dst)
    in
      {rel = rel', schema = sch'}
    end

  fun convertCol (ur : t, col : real RelCol.col, dst : Unit.t) : t =
    convertColWith UnitConvert.defaultPolicy (ur, col, dst)

  fun deriveAdd {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} : t =
    let
      val () = ensureKRealCol ("UnitRel.deriveAdd", dst)
      val (_, uL) = requireColData ("UnitRel.deriveAdd", ur, left)
      val (_, uR) = requireColData ("UnitRel.deriveAdd", ur, right)
      val () = ensureLinearUnit ("UnitRel.deriveAdd", uL)
      val () = ensureLinearUnit ("UnitRel.deriveAdd", uR)
      val applyScaleR =
        if Unit.sameUnit (uR, uL) then (fn y => y)
        else
          case UnitConvert.plan {src = uR, dst = uL, policy = UnitConvert.defaultPolicy} of
            UnitConvert.ConvLinear {scale} => compileLinearScale scale
          | _ =>
              UnitError.fail (UnitError.AffineScaleError,
                "UnitRel.deriveAdd requires linear conversion")
      val expr =
        RelExpr.map2Opt (fn (optL, optR) =>
          case (optL, optR) of
            (SOME x, SOME y) =>
              let
                val fx = ensureFiniteReal ("UnitRel.deriveAdd", x)
                val fy = ensureFiniteReal ("UnitRel.deriveAdd",
                  applyScaleR (ensureFiniteReal ("UnitRel.deriveAdd", y)))
              in
                SOME (ensureFiniteReal ("UnitRel.deriveAdd", fx + fy))
              end
          | _ => NONE) (RelExpr.col left, RelExpr.col right)
      val rel' = Rel.materialize (Rel.withCol (dst, expr) (#rel ur))
      val sch' = StringMap.insert (#schema ur, RelCol.name dst, uL)
    in
      {rel = rel', schema = sch'}
    end

  fun deriveSub {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} : t =
    let
      val () = ensureKRealCol ("UnitRel.deriveSub", dst)
      val (_, uL) = requireColData ("UnitRel.deriveSub", ur, left)
      val (_, uR) = requireColData ("UnitRel.deriveSub", ur, right)
      val () = ensureLinearUnit ("UnitRel.deriveSub", uL)
      val () = ensureLinearUnit ("UnitRel.deriveSub", uR)
      val applyScaleR =
        if Unit.sameUnit (uR, uL) then (fn y => y)
        else
          case UnitConvert.plan {src = uR, dst = uL, policy = UnitConvert.defaultPolicy} of
            UnitConvert.ConvLinear {scale} => compileLinearScale scale
          | _ =>
              UnitError.fail (UnitError.AffineScaleError,
                "UnitRel.deriveSub requires linear conversion")
      val expr =
        RelExpr.map2Opt (fn (optL, optR) =>
          case (optL, optR) of
            (SOME x, SOME y) =>
              let
                val fx = ensureFiniteReal ("UnitRel.deriveSub", x)
                val fy = ensureFiniteReal ("UnitRel.deriveSub",
                  applyScaleR (ensureFiniteReal ("UnitRel.deriveSub", y)))
              in
                SOME (ensureFiniteReal ("UnitRel.deriveSub", fx - fy))
              end
          | _ => NONE) (RelExpr.col left, RelExpr.col right)
      val rel' = Rel.materialize (Rel.withCol (dst, expr) (#rel ur))
      val sch' = StringMap.insert (#schema ur, RelCol.name dst, uL)
    in
      {rel = rel', schema = sch'}
    end

  fun deriveMul {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} : t =
    let
      val () = ensureKRealCol ("UnitRel.deriveMul", dst)
      val (_, uL) = requireColData ("UnitRel.deriveMul", ur, left)
      val (_, uR) = requireColData ("UnitRel.deriveMul", ur, right)
      val () = ensureLinearUnit ("UnitRel.deriveMul", uL)
      val () = ensureLinearUnit ("UnitRel.deriveMul", uR)
      val uDst = Unit.mul (uL, uR)
      val expr =
        RelExpr.map2Opt (fn (optL, optR) =>
          case (optL, optR) of
            (SOME x, SOME y) =>
              SOME (ensureFiniteReal ("UnitRel.deriveMul",
                ensureFiniteReal ("UnitRel.deriveMul", x) * ensureFiniteReal ("UnitRel.deriveMul", y)))
          | _ => NONE) (RelExpr.col left, RelExpr.col right)
      val rel' = Rel.materialize (Rel.withCol (dst, expr) (#rel ur))
      val sch' = StringMap.insert (#schema ur, RelCol.name dst, uDst)
    in
      {rel = rel', schema = sch'}
    end

  fun deriveDiv {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} : t =
    let
      val () = ensureKRealCol ("UnitRel.deriveDiv", dst)
      val (_, uL) = requireColData ("UnitRel.deriveDiv", ur, left)
      val (_, uR) = requireColData ("UnitRel.deriveDiv", ur, right)
      val () = ensureLinearUnit ("UnitRel.deriveDiv", uL)
      val () = ensureLinearUnit ("UnitRel.deriveDiv", uR)
      val uDst = Unit.divOp (uL, uR)
      val expr =
        RelExpr.map2Opt (fn (optL, optR) =>
          case (optL, optR) of
            (SOME x, SOME y) =>
              let
                val _ = ensureFiniteReal ("UnitRel.deriveDiv", x)
                val _ = ensureFiniteReal ("UnitRel.deriveDiv", y)
              in
                if Real.== (y, 0.0) then
                  UnitError.fail (UnitError.Overflow, "UnitRel.deriveDiv: division by zero")
                else
                  SOME (ensureFiniteReal ("UnitRel.deriveDiv", x / y))
              end
          | _ => NONE) (RelExpr.col left, RelExpr.col right)
      val rel' = Rel.materialize (Rel.withCol (dst, expr) (#rel ur))
      val sch' = StringMap.insert (#schema ur, RelCol.name dst, uDst)
    in
      {rel = rel', schema = sch'}
    end

  fun alignJoin {left : t, right : t, leftKey : real RelCol.col, rightKey : real RelCol.col} : t =
    let
      val (_, uL) = requireColData ("UnitRel.alignJoin", left, leftKey)
      val (_, uR) = requireColData ("UnitRel.alignJoin", right, rightKey)
      val _ = UnitConvert.plan {src = uR, dst = uL, policy = UnitConvert.defaultPolicy}
      val lkName = RelCol.name leftKey
      val rkName = RelCol.name rightKey
      val () =
        List.app (fn rn =>
          if (lkName = rkName andalso rn = rkName) then ()
          else if Rel.hasCol (#rel left, rn) then
            UnitError.fail (UnitError.InvalidArgument,
              "UnitRel.alignJoin: conflicting column '" ^ rn
              ^ "' exists in both left and right relations")
          else ()) (Rel.colNames (#rel right))
      val rightAligned = convertCol (right, rightKey, uL)
      val joinedRel =
        if lkName = rkName then
          Rel.materialize (Rel.equijoin [RelCol.any leftKey] (#rel left, #rel rightAligned))
        else
          Rel.materialize (Rel.equijoinOn [(lkName, rkName)] (#rel left, #rel rightAligned))
      val mergedSchema =
        StringMap.unionWith (fn (uLeft, _) => uLeft) (#schema left, #schema rightAligned)
    in
      {rel = joinedRel, schema = mergedSchema}
    end

  fun sumCol (ur : t, col : real RelCol.col) : Quantity.t =
    let
      val (d, u) = requireColData ("UnitRel.sumCol", ur, col)
      val () = ensureLinearUnit ("UnitRel.sumCol", u)
      val optVec = toOptVecChecked ("UnitRel.sumCol", col, d)
      val (total, cnt) = neumaierSumNonNull optVec
    in
      if cnt = 0 then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitRel.sumCol: column '" ^ RelCol.name col ^ "' has no non-null entries")
      else
        Quantity.make (total, u)
    end

  fun meanCol (ur : t, col : real RelCol.col) : Quantity.t =
    let
      val (d, u) = requireColData ("UnitRel.meanCol", ur, col)
      val () = ensureLinearUnit ("UnitRel.meanCol", u)
      val optVec = toOptVecChecked ("UnitRel.meanCol", col, d)
      val n = Vector.length optVec
      val avg =
        let
          val (total, cnt) = neumaierSumNonNull optVec
        in
          if cnt = 0 then
            UnitError.fail (UnitError.InvalidArgument,
              "UnitRel.meanCol: column '" ^ RelCol.name col ^ "' has no non-null entries")
          else
            ensureFiniteReal ("UnitRel.meanCol", total / Real.fromInt cnt)
        end
        handle UnitError.Error {code = UnitError.Overflow, ...} =>
          let
            fun findMax (i, m, cnt) =
              if i >= n then (m, cnt)
              else
                case Vector.sub (optVec, i) of
                  NONE => findMax (i + 1, m, cnt)
                | SOME x =>
                    let val _ = ensureFiniteReal ("UnitRel.meanCol", x)
                    in findMax (i + 1, Real.max (m, Real.abs x), cnt + 1) end
            val (maxAbs, cnt) = findMax (0, 0.0, 0)
            fun loop (i, s, c) =
              if i >= n then
                ensureFiniteReal ("UnitRel.meanCol", maxAbs * ((s + c) / Real.fromInt cnt))
              else
                case Vector.sub (optVec, i) of
                  NONE => loop (i + 1, s, c)
                | SOME x =>
                    let
                      val y = x / maxAbs
                      val t = s + y
                      val c' =
                        if Real.abs s >= Real.abs y then c + ((s - t) + y)
                        else c + ((y - t) + s)
                    in
                      loop (i + 1, t, c')
                    end
          in
            if cnt = 0 then
              UnitError.fail (UnitError.InvalidArgument,
                "UnitRel.meanCol: column '" ^ RelCol.name col ^ "' has no non-null entries")
            else if Real.== (maxAbs, 0.0) then 0.0
            else loop (0, 0.0, 0.0)
          end
    in
      Quantity.make (avg, u)
    end

  (* ---- CF / UDUNITS Metadata & Pretty Formatting ---- *)

  fun fromUdunitsMeta (pairs : (string * string) list) : unit_schema =
    List.foldl (fn ((colName, udunitsSpec), acc) =>
      let
        val u =
          case Udunits.parse udunitsSpec of
            Udunits.UdUnit parsedU => parsedU
          | Udunits.UdTimeRef tref => #unit tref
      in
        StringMap.insert (acc, colName, u)
      end) emptySchema pairs

  fun toUdunitsMeta (schema : unit_schema) : (string * string) list =
    List.map (fn (colName, u) => (colName, Udunits.format u)) (schemaBindings schema)

  fun tildeToMinus (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun formatRealCell (cfg : UnitFormat.fmt_config, x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else if Real.== (x, 0.0) then "0"
    else
      case #sigDigits cfg of
        NONE => tildeToMinus (Real.toString x)
      | SOME k =>
          let
            val d = Int.max (1, Int.min (17, k))
          in
            tildeToMinus (Real.fmt (StringCvt.GEN (SOME d)) x)
          end

  fun showCell (cfg : UnitFormat.fmt_config, d : RelCol.col_data, rowIdx : int) : string =
    if RelCol.isNullAt (d, rowIdx) then "NULL"
    else
      case RelCol.dataKind d of
        RelCol.KReal =>
          let
            val rc = RelCol.real (RelCol.dataName d)
          in
            formatRealCell (cfg, RelCol.get rc (d, rowIdx))
          end
      | _ => RelCol.showAt (d, rowIdx)

  fun padRight (s : string, width : int) : string =
    let
      val n = String.size s
    in
      if n >= width then s
      else s ^ CharVector.tabulate (width - n, fn _ => #" ")
    end

  fun repeatDash (n : int) : string =
    CharVector.tabulate (Int.max (1, n), fn _ => #"-")

  fun pretty {maxRows : int, fmtConfig : UnitFormat.fmt_config} (ur : t) : unit Pretty.doc =
    if maxRows < 0 then
      UnitError.fail (UnitError.InvalidArgument,
        "UnitRel.pretty: maxRows must be >= 0, got " ^ Int.toString maxRows)
    else
      let
        val r = #rel ur
        val cols = Rel.columns r
      in
        if List.null cols then Pretty.text "(empty relation)"
        else
          let
            val totalRows = Rel.nrows r
            val shownRows = Int.min (maxRows, totalRows)
            val headers =
              List.map (fn d =>
                let
                  val nm = RelCol.dataName d
                in
                  case StringMap.find (#schema ur, nm) of
                    NONE => nm
                  | SOME u => nm ^ " (" ^ UnitFormat.formatUnit fmtConfig u ^ ")"
                end) cols
            val grid =
              List.tabulate (shownRows, fn i =>
                List.map (fn d => showCell (fmtConfig, d, i)) cols)
            val initWidths = List.map String.size headers
            val widths =
              List.foldl (fn (rowCells, ws) =>
                ListPair.map (fn (cell, w) => Int.max (w, String.size cell)) (rowCells, ws))
                initWidths grid
            fun formatRow (cells : string list) : unit Pretty.doc =
              let
                val padded = ListPair.map padRight (cells, widths)
              in
                Pretty.text (String.concatWith " | " padded)
              end
            val headerDoc = formatRow headers
            val sepDoc =
              Pretty.text (String.concatWith "-+-" (List.map repeatDash widths))
            val revRowDocs =
              List.foldl (fn (rowCells, acc) => formatRow rowCells :: acc) [] grid
            val revLines =
              if shownRows < totalRows then
                Pretty.text ("... (" ^ Int.toString (totalRows - shownRows) ^ " more rows)")
                :: revRowDocs
              else revRowDocs
            val allLines = headerDoc :: sepDoc :: List.rev revLines
            fun interleaveHardlines [] = []
              | interleaveHardlines (d0 :: rest) =
                  let
                    fun loop ([], acc) = List.rev acc
                      | loop (d :: ds, acc) = loop (ds, d :: Pretty.hardline :: acc)
                  in
                    loop (rest, [d0])
                  end
          in
            Pretty.concat (interleaveHardlines allLines)
          end
      end
end
