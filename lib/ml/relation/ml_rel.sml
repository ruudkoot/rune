(* Zero-copy columnar DataFrame bridge between `lib/relation` (`Rel.t`) and
   `lib/ml`: feature extraction, mixed-type `RelColumnTransformer`, and
   attaching model outputs back onto `Rel.t`.

   Implements: ML_REL *)
structure MlRel :> ML_REL =
struct
  datatype col_transform =
      NumericScale
    | NumericImpute of MlPreproc.impute_strategy
    | OneHotEncode
    | OrdinalEncode
    | TargetEncode of real option
    | Passthrough
    | Drop

  datatype fitted_step =
      StepNumericScale of {
        colName : string,
        scaler : MlPreproc.standard_scaler
      }
    | StepNumericImpute of {
        colName : string,
        imputer : MlPreproc.simple_imputer
      }
    | StepOneHotNumeric of {
        colName : string,
        categories : RealVector.vector,
        nOut : int
      }
    | StepOneHotString of {
        colName : string,
        indexMap : int StringMap.map,
        nOut : int
      }
    | StepOrdinalNumeric of {
        colName : string,
        encoder : MlPreproc.ordinal_encoder
      }
    | StepOrdinalString of {
        colName : string,
        encoder : MlPreproc.label_encoder
      }
    | StepTargetNumeric of {
        colName : string,
        encoder : MlPreproc.target_encoder,
        nOut : int
      }
    | StepTargetString of {
        colName : string,
        indexMap : real StringMap.map,
        encoder : MlPreproc.target_encoder,
        nOut : int
      }
    | StepPassthrough of {
        colName : string
      }

  type rel_transformer = {
    steps : fitted_step vector,
    featureNames : string vector,
    nFeaturesOut : int
  }

  val nanVal : real = 0.0 / 0.0

  (* ---- General Validation Helpers ---- *)

  fun checkSampleLimit (nr : int) : unit =
    if nr <= 0 then
      MlError.fail (MlError.EmptyData, "relation has 0 rows")
    else if nr > #maxSamples MlError.defaultLimits then
      MlError.fail (MlError.LimitExceeded, "relation row count exceeds maxSamples")
    else ()

  fun checkFeatureLimit (p : int) : unit =
    if p <= 0 then
      MlError.fail (MlError.EmptyData, "feature list is empty")
    else if p > #maxFeatures MlError.defaultLimits then
      MlError.fail (MlError.LimitExceeded, "feature count exceeds maxFeatures")
    else ()

  fun checkMatrixBytes (nr : int, p : int) : unit =
    let
      val elemsInf = IntInf.* (IntInf.fromInt nr, IntInf.fromInt p)
      val bytesInf = IntInf.* (elemsInf, IntInf.fromInt 8)
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
    in
      if IntInf.> (elemsInf, maxIntInf)
         orelse IntInf.> (elemsInf, IntInf.fromInt RealArray.maxLen)
         orelse IntInf.> (bytesInf, #maxBytes MlError.defaultLimits) then
        MlError.fail (MlError.LimitExceeded, "materialized matrix exceeds maxBytes")
      else ()
    end

  fun requireColData (mRel : Rel.t, colName : string) : RelCol.col_data =
    if Rel.hasCol (mRel, colName) then Rel.colData (mRel, colName)
    else MlError.fail (MlError.InvalidInput, "column '" ^ colName ^ "' not found in relation")

  fun isNumericOrBoolKind (k : RelCol.col_kind) : bool =
    case k of
      RelCol.KReal => true
    | RelCol.KInt => true
    | RelCol.KInt64 => true
    | RelCol.KBool => true
    | _ => false

  fun normZero (x : real) : real =
    if Real.== (x, 0.0) then 0.0 else x

  fun fmtRealCat (x : real) : string =
    let
      val nx = normZero x
    in
      if Real.isNan nx then "NaN"
      else if not (Real.isFinite nx) then (if nx > 0.0 then "Inf" else "-Inf")
      else Real.fmt (StringCvt.GEN (SOME 17)) nx
    end

  fun checkNoInfInRealVec (colName : string, rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun lp i =
        if i >= n then ()
        else
          let val v = RealVector.sub (rv, i)
          in
            if Real.isNan v orelse Real.isFinite v then lp (i + 1)
            else MlError.fail (MlError.NonFiniteInput,
                   "column '" ^ colName ^ "' contains Inf")
          end
    in
      lp 0
    end

  (* ---- Numeric Column Extraction (Zero-Copy Fast Path Guarded by hasNulls) ---- *)

  fun extractNumericColRealVec (mRel : Rel.t, colName : string, nr : int) : RealVector.vector =
    let
      val cd = requireColData (mRel, colName)
      val kind = RelCol.dataKind cd
      val hasN = RelCol.hasNulls cd
    in
      case kind of
        RelCol.KReal =>
          if not hasN then
            (* Zero-copy O(1) fast path: guarded by not (RelCol.hasNulls cd) *)
            RelCol.toRealVector (RelCol.real colName) cd
          else
            let
              val c = RelCol.real colName
            in
              RealVector.tabulate (nr, fn r =>
                case RelCol.getOpt c (cd, r) of
                  NONE => nanVal
                | SOME v => v)
            end
      | RelCol.KInt =>
          if not hasN then
            let val iv = RelCol.toVector (RelCol.int colName) cd
            in RealVector.tabulate (nr, fn r => Real.fromInt (Vector.sub (iv, r))) end
          else
            let val c = RelCol.int colName
            in
              RealVector.tabulate (nr, fn r =>
                case RelCol.getOpt c (cd, r) of
                  NONE => nanVal
                | SOME v => Real.fromInt v)
            end
      | RelCol.KInt64 =>
          if not hasN then
            let val iv = RelCol.toVector (RelCol.int64 colName) cd
            in RealVector.tabulate (nr, fn r => Real.fromLargeInt (Int64.toLarge (Vector.sub (iv, r)))) end
          else
            let val c = RelCol.int64 colName
            in
              RealVector.tabulate (nr, fn r =>
                case RelCol.getOpt c (cd, r) of
                  NONE => nanVal
                | SOME v => Real.fromLargeInt (Int64.toLarge v))
            end
      | RelCol.KBool =>
          if not hasN then
            let val bv = RelCol.toVector (RelCol.bool colName) cd
            in RealVector.tabulate (nr, fn r => if Vector.sub (bv, r) then 1.0 else 0.0) end
          else
            let val c = RelCol.bool colName
            in
              RealVector.tabulate (nr, fn r =>
                case RelCol.getOpt c (cd, r) of
                  NONE => nanVal
                | SOME b => if b then 1.0 else 0.0)
            end
      | _ =>
          MlError.fail (MlError.InvalidInput,
            "unsupported column type " ^ RelCol.kindToString kind ^ " for numeric column '" ^ colName ^ "'")
    end

  fun extractColMatrix (mRel : Rel.t, colName : string, nr : int) : Tensor.f64 =
    let
      val rv = extractNumericColRealVec (mRel, colName, nr)
    in
      Tensor.fromRealVector ([nr, 1], rv)
    end

  fun toFeatureMatrix (cols : string list) (rel : Rel.t) : Tensor.f64 =
    let
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val p = List.length cols
      val () = checkSampleLimit nr
      val () = checkFeatureLimit p
      val () = checkMatrixBytes (nr, p)
    in
      case cols of
        [colName] =>
          extractColMatrix (mRel, colName, nr)
      | _ =>
          let
            val colVecs = Vector.fromList (List.map (fn nm => extractNumericColRealVec (mRel, nm, nr)) cols)
            val out = RealArray.array (nr * p, 0.0)
            fun fillRow r =
              if r >= nr then ()
              else
                let
                  val base = r * p
                  fun fillCol j =
                    if j >= p then ()
                    else
                      (RealArray.update (out, base + j, RealVector.sub (Vector.sub (colVecs, j), r));
                       fillCol (j + 1))
                in
                  fillCol 0;
                  fillRow (r + 1)
                end
            val () = fillRow 0
          in
            Tensor.fromRealVector ([nr, p], RealArray.vector out)
          end
    end

  (* ---- Supervised Dataset Extraction ---- *)

  fun extractClassStrings (mRel : Rel.t, target : string) : string vector =
    let
      val cd = requireColData (mRel, target)
      val kind = RelCol.dataKind cd
      val () =
        if RelCol.hasNulls cd then
          MlError.fail (MlError.InvalidLabel, "target column '" ^ target ^ "' contains null values")
        else ()
    in
      case kind of
        RelCol.KString => RelCol.toVector (RelCol.string target) cd
      | RelCol.KInt => Vector.map Int.toString (RelCol.toVector (RelCol.int target) cd)
      | RelCol.KInt64 => Vector.map Int64.toString (RelCol.toVector (RelCol.int64 target) cd)
      | RelCol.KBool => Vector.map (fn b => if b then "true" else "false") (RelCol.toVector (RelCol.bool target) cd)
      | _ =>
          MlError.fail (MlError.InvalidInput,
            "unsupported classification target type " ^ RelCol.kindToString kind ^ " for column '" ^ target ^ "'")
    end

  fun extractSupervisedClass {features : string list, target : string} (rel : Rel.t)
      : {x : Tensor.f64, y : Tensor.i64, labelEncoder : MlPreproc.label_encoder} =
    let
      val mRel = Rel.materialize rel
      val x = toFeatureMatrix features mRel
      val labelStrs = extractClassStrings (mRel, target)
      val le = MlPreproc.fitLabelEncoder labelStrs
      val y = MlPreproc.encodeLabels le labelStrs
    in
      {x = x, y = y, labelEncoder = le}
    end

  fun extractSupervisedReg {features : string list, target : string} (rel : Rel.t)
      : {x : Tensor.f64, y : Tensor.f64} =
    let
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val x = toFeatureMatrix features mRel
      val cd = requireColData (mRel, target)
      val kind = RelCol.dataKind cd
      val () =
        if not (isNumericOrBoolKind kind) then
          MlError.fail (MlError.InvalidInput,
            "unsupported regression target type " ^ RelCol.kindToString kind ^ " for column '" ^ target ^ "'")
        else if RelCol.hasNulls cd then
          MlError.fail (MlError.NonFiniteInput,
            "regression target column '" ^ target ^ "' contains null values")
        else ()
      val rv = extractNumericColRealVec (mRel, target, nr)
      val y = Tensor.fromRealVector ([nr], rv)
      val () = MlMatrix.validateTarget1d (nr, y)
    in
      {x = x, y = y}
    end

  (* ---- Mixed-Type RelColumnTransformer ---- *)

  fun bsearchReal (v : RealVector.vector, x : real) : int option =
    let
      val k = normZero x
      fun go (lo, hi) =
        if lo > hi then NONE
        else
          let val mid = lo + (hi - lo) div 2
          in
            case Real.compare (k, RealVector.sub (v, mid)) of
              EQUAL => SOME mid
            | LESS => go (lo, mid - 1)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, RealVector.length v - 1)
    end

  fun uniqueSortedStrings (xs : string list) : string vector =
    let
      val arr = Array.fromList xs
      val n = Array.length arr
      val () = ArraySort.sort String.compare arr
      fun dedup (i, prevOpt, accRev) =
        if i >= n then Vector.fromList (List.rev accRev)
        else
          let val s = Array.sub (arr, i)
          in
            case prevOpt of
              NONE => dedup (i + 1, SOME s, s :: accRev)
            | SOME p =>
                if s = p then dedup (i + 1, prevOpt, accRev)
                else dedup (i + 1, SOME s, s :: accRev)
          end
    in
      dedup (0, NONE, [])
    end

  fun collectNonNullFiniteReals (mRel : Rel.t, colName : string, nr : int) : RealVector.vector =
    let
      val rv = extractNumericColRealVec (mRel, colName, nr)
      fun lp (r, accRev) =
        if r >= nr then RealVector.fromList (List.rev accRev)
        else
          let val v = RealVector.sub (rv, r)
          in
            if Real.isNan v then lp (r + 1, accRev)
            else if Real.isFinite v then lp (r + 1, normZero v :: accRev)
            else MlError.fail (MlError.NonFiniteInput, "column '" ^ colName ^ "' contains Inf")
          end
    in
      lp (0, [])
    end

  fun formatNumericCatName (kind : RelCol.col_kind, v : real) : string =
    case kind of
      RelCol.KBool => if v > 0.5 then "true" else "false"
    | RelCol.KInt =>
        (Int.toString (Real.round v)
         handle Overflow => fmtRealCat v | Domain => fmtRealCat v)
    | RelCol.KInt64 =>
        (Int64.toString (Int64.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST v))
         handle Overflow => fmtRealCat v | Domain => fmtRealCat v)
    | _ => fmtRealCat v

  datatype target_kind =
      TargetClass of {y : Tensor.i64, classes : string vector}
    | TargetReg of Tensor.f64

  fun prepareTarget (mRel : Rel.t, tgtName : string, nr : int) : target_kind =
    let
      val cd = requireColData (mRel, tgtName)
      val kind = RelCol.dataKind cd
      val () =
        if RelCol.hasNulls cd then
          MlError.fail (MlError.InvalidInput, "target column '" ^ tgtName ^ "' contains null values")
        else ()
      fun fitClassTarget () =
        let
          val strs = extractClassStrings (mRel, tgtName)
          val le = MlPreproc.fitLabelEncoder strs
          val cls = MlPreproc.labelClasses le
          val () =
            if Vector.length cls < 2 then
              MlError.fail (MlError.InvalidLabel,
                "TargetEncode classification target '" ^ tgtName ^ "' requires >= 2 classes")
            else ()
          val y = MlPreproc.encodeLabels le strs
        in
          TargetClass {y = y, classes = cls}
        end
      fun fitRegTarget () =
        let
          val rv = extractNumericColRealVec (mRel, tgtName, nr)
          val y = Tensor.fromRealVector ([nr], rv)
          val () = MlMatrix.validateTarget1d (nr, y)
        in
          TargetReg y
        end
    in
      case kind of
        RelCol.KString => fitClassTarget ()
      | RelCol.KBool => fitClassTarget ()
      | RelCol.KReal => fitRegTarget ()
      | RelCol.KInt => fitRegTarget ()
      | RelCol.KInt64 => fitRegTarget ()
      | _ =>
          MlError.fail (MlError.InvalidInput,
            "unsupported TargetEncode target type " ^ RelCol.kindToString kind ^ " for column '" ^ tgtName ^ "'")
    end

  fun buildStringCodeMap (colName : string, cd : RelCol.col_data, nr : int)
      : real StringMap.map * RealVector.vector =
    let
      val optVec = RelCol.toOptVector (RelCol.string colName) cd
      val nonNulls =
        let
          fun lp (i, acc) =
            if i >= nr then acc
            else
              case Vector.sub (optVec, i) of
                NONE => lp (i + 1, acc)
              | SOME s => lp (i + 1, s :: acc)
        in lp (0, []) end
      val uniq = uniqueSortedStrings nonNulls
      val k = Vector.length uniq
      val () =
        if k > #maxClasses MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "categorical cardinality exceeds maxClasses")
        else ()
      val mp =
        let
          fun lp (i, m) =
            if i >= k then m
            else lp (i + 1, StringMap.insert (m, Vector.sub (uniq, i), Real.fromInt i))
        in lp (0, StringMap.empty) end
      val codes = RealVector.tabulate (nr, fn i =>
        case Vector.sub (optVec, i) of
          NONE => ~1.0
        | SOME s =>
            case StringMap.find (mp, s) of
              SOME c => c
            | NONE => ~2.0)
    in
      (mp, codes)
    end

  fun fitSingleStep (mRel : Rel.t, nr : int, tgtOpt : (string * target_kind) option,
                     colName : string, spec : col_transform)
      : fitted_step * string list =
    let
      val cd = requireColData (mRel, colName)
      val kind = RelCol.dataKind cd
    in
      case spec of
        Drop =>
          MlError.fail (MlError.InvalidConfig, "internal error: Drop passed to fitSingleStep")
      | Passthrough =>
          let
            val _ = extractNumericColRealVec (mRel, colName, nr)
          in
            (StepPassthrough {colName = colName}, [colName])
          end
      | NumericScale =>
          let
            val mat = extractColMatrix (mRel, colName, nr)
            val scaler = MlPreproc.fitStandardScaler MlPreproc.defaultStandardScalerConfig mat
          in
            (StepNumericScale {colName = colName, scaler = scaler}, [colName])
          end
      | NumericImpute strat =>
          let
            val mat = extractColMatrix (mRel, colName, nr)
            val imputer = MlPreproc.fitSimpleImputer {strategy = strat} mat
          in
            (StepNumericImpute {colName = colName, imputer = imputer}, [colName])
          end
      | OrdinalEncode =>
          if kind = RelCol.KString then
            let
              val () =
                if RelCol.hasNulls cd then
                  MlError.fail (MlError.InvalidInput,
                    "OrdinalEncode string column '" ^ colName ^ "' contains null values")
                else ()
              val strs = RelCol.toVector (RelCol.string colName) cd
              val le = MlPreproc.fitLabelEncoder strs
            in
              (StepOrdinalString {colName = colName, encoder = le}, [colName])
            end
          else
            let
              val mat = extractColMatrix (mRel, colName, nr)
              val enc = MlPreproc.fitOrdinalEncoder {handleUnknown = "error", unknownValue = NONE} mat
            in
              (StepOrdinalNumeric {colName = colName, encoder = enc}, [colName])
            end
      | OneHotEncode =>
          if kind = RelCol.KString then
            let
              val optVec = RelCol.toOptVector (RelCol.string colName) cd
              val nonNulls =
                let
                  fun lp (i, acc) =
                    if i >= nr then acc
                    else
                      case Vector.sub (optVec, i) of
                        NONE => lp (i + 1, acc)
                      | SOME s => lp (i + 1, s :: acc)
                in lp (0, []) end
              val uniq = uniqueSortedStrings nonNulls
              val k = Vector.length uniq
              val () =
                if k <= 0 then
                  MlError.fail (MlError.EmptyData,
                    "OneHotEncode column '" ^ colName ^ "' contains only null values")
                else if k > #maxFeatures MlError.defaultLimits then
                  MlError.fail (MlError.LimitExceeded,
                    "OneHotEncode cardinality exceeds maxFeatures")
                else ()
              val mp =
                let
                  fun lp (i, m) =
                    if i >= k then m
                    else lp (i + 1, StringMap.insert (m, Vector.sub (uniq, i), i))
                in lp (0, StringMap.empty) end
              val names = List.tabulate (k, fn i => colName ^ "_" ^ Vector.sub (uniq, i))
            in
              (StepOneHotString {colName = colName, indexMap = mp, nOut = k}, names)
            end
          else if isNumericOrBoolKind kind then
            let
              val nonNullFinite = collectNonNullFiniteReals (mRel, colName, nr)
              val m = RealVector.length nonNullFinite
              val () =
                if m <= 0 then
                  MlError.fail (MlError.EmptyData,
                    "OneHotEncode column '" ^ colName ^ "' contains only null/NaN values")
                else ()
              val enc = MlPreproc.fitOneHot {handleUnknown = "ignore"}
                          (Tensor.fromRealVector ([m, 1], nonNullFinite))
              val cats = Tensor.toRealVector (Vector.sub (MlPreproc.oneHotCategories enc, 0))
              val k = RealVector.length cats
              val names = List.tabulate (k, fn i =>
                colName ^ "_" ^ formatNumericCatName (kind, RealVector.sub (cats, i)))
            in
              (StepOneHotNumeric {colName = colName, categories = cats, nOut = k}, names)
            end
          else
            MlError.fail (MlError.InvalidInput,
              "unsupported OneHotEncode column type " ^ RelCol.kindToString kind ^ " for '" ^ colName ^ "'")
      | TargetEncode smoothOpt =>
          let
            val (_, tgtKind) =
              case tgtOpt of
                SOME tk => tk
              | NONE => MlError.fail (MlError.InvalidConfig,
                          "TargetEncode on column '" ^ colName ^ "' requires target = SOME colName")
            val cfg = {cv = 5, smooth = smoothOpt, seed = 0w42}
            fun fitOnMat (mat : Tensor.f64) : MlPreproc.target_encoder * string list =
              case tgtKind of
                TargetClass {y, classes} =>
                  let
                    val enc = MlPreproc.fitTargetEncoderClass cfg (mat, y)
                    val nT = #nTargets (MlPreproc.targetEncoderParams enc)
                    val names =
                      if nT = 1 then [colName]
                      else List.tabulate (nT, fn t => colName ^ "_" ^ Vector.sub (classes, t))
                  in
                    (enc, names)
                  end
              | TargetReg y =>
                  let
                    val enc = MlPreproc.fitTargetEncoderReg cfg (mat, y)
                  in
                    (enc, [colName])
                  end
          in
            if kind = RelCol.KString then
              let
                val (mp, codes) = buildStringCodeMap (colName, cd, nr)
                val mat = Tensor.fromRealVector ([nr, 1], codes)
                val (enc, names) = fitOnMat mat
              in
                (StepTargetString {colName = colName, indexMap = mp, encoder = enc, nOut = List.length names},
                 names)
              end
            else if isNumericOrBoolKind kind then
              let
                val mat = extractColMatrix (mRel, colName, nr)
                val (enc, names) = fitOnMat mat
              in
                (StepTargetNumeric {colName = colName, encoder = enc, nOut = List.length names},
                 names)
              end
            else
              MlError.fail (MlError.InvalidInput,
                "unsupported TargetEncode column type " ^ RelCol.kindToString kind ^ " for '" ^ colName ^ "'")
          end
    end

  fun fitRelTransformer {columns : (string * col_transform) list,
                         target : string option,
                         remainder : string}
                        (rel : Rel.t) : rel_transformer =
    let
      val () =
        if remainder <> "drop" andalso remainder <> "passthrough" then
          MlError.fail (MlError.InvalidConfig,
            "RelColumnTransformer remainder must be \"drop\" or \"passthrough\"")
        else ()
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val () = checkSampleLimit nr

      val seen =
        List.foldl (fn ((nm, _), mp) =>
          if StringMap.member (mp, nm) then
            MlError.fail (MlError.InvalidConfig,
              "duplicate column '" ^ nm ^ "' in RelColumnTransformer specification")
          else
            (ignore (requireColData (mRel, nm));
             StringMap.insert (mp, nm, ())))
          StringMap.empty columns

      val activeExplicit =
        List.filter (fn (_, t) => case t of Drop => false | _ => true) columns

      val needsTarget =
        List.exists (fn (_, t) => case t of TargetEncode _ => true | _ => false) activeExplicit

      val tgtPrepared =
        case target of
          NONE => NONE
        | SOME tgtName =>
            let
              val _ = requireColData (mRel, tgtName)
            in
              if needsTarget then SOME (tgtName, prepareTarget (mRel, tgtName, nr))
              else NONE
            end

      val remainderCols =
        if remainder = "drop" then []
        else
          List.foldr (fn (nm, acc) =>
            if StringMap.member (seen, nm) then acc
            else if (case target of SOME t => t = nm | NONE => false) then acc
            else (nm, Passthrough) :: acc)
            [] (Rel.colNames mRel)

      val allSpecs = activeExplicit @ remainderCols
      val () =
        if List.null allSpecs then
          MlError.fail (MlError.InvalidConfig, "RelColumnTransformer produces 0 output features")
        else ()

      val fittedPairs =
        List.map (fn (nm, tr) => fitSingleStep (mRel, nr, tgtPrepared, nm, tr)) allSpecs

      val steps = Vector.fromList (List.map #1 fittedPairs)
      val featNamesList = List.concat (List.map #2 fittedPairs)
      val nOut = List.length featNamesList
      val () =
        if nOut > #maxFeatures MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "RelColumnTransformer output features exceed maxFeatures")
        else ()
      val () = checkMatrixBytes (nr, nOut)
    in
      {
        steps = steps,
        featureNames = Vector.fromList featNamesList,
        nFeaturesOut = nOut
      }
    end

  fun transformSingleStep (mRel : Rel.t, nr : int, step : fitted_step) : int * RealVector.vector =
    case step of
      StepPassthrough {colName} =>
        (1, extractNumericColRealVec (mRel, colName, nr))
    | StepNumericScale {colName, scaler} =>
        let
          val mat = extractColMatrix (mRel, colName, nr)
          val out = MlPreproc.transformStandardScaler scaler mat
        in
          (1, Tensor.toRealVector (Tensor.contiguous out))
        end
    | StepNumericImpute {colName, imputer} =>
        let
          val mat = extractColMatrix (mRel, colName, nr)
          val out = MlPreproc.transformSimpleImputer imputer mat
        in
          (1, Tensor.toRealVector (Tensor.contiguous out))
        end
    | StepOrdinalNumeric {colName, encoder} =>
        let
          val mat = extractColMatrix (mRel, colName, nr)
          val out = MlPreproc.transformOrdinalEncoder encoder mat
        in
          (1, Tensor.toRealVector (Tensor.contiguous out))
        end
    | StepOrdinalString {colName, encoder} =>
        let
          val cd = requireColData (mRel, colName)
          val kind = RelCol.dataKind cd
          val () =
            if kind <> RelCol.KString then
              MlError.fail (MlError.InvalidInput,
                "expected string column '" ^ colName ^ "', got " ^ RelCol.kindToString kind)
            else if RelCol.hasNulls cd then
              MlError.fail (MlError.InvalidInput,
                "OrdinalEncode string column '" ^ colName ^ "' contains null values")
            else ()
          val strs = RelCol.toVector (RelCol.string colName) cd
          val codes = MlPreproc.encodeLabels encoder strs
          val cv = Tensor.toVector codes
        in
          (1, RealVector.tabulate (nr, fn r => Real.fromLargeInt (Int64.toLarge (Vector.sub (cv, r)))))
        end
    | StepOneHotNumeric {colName, categories, nOut} =>
        let
          val rv = extractNumericColRealVec (mRel, colName, nr)
          val () = checkNoInfInRealVec (colName, rv)
          val arr = RealArray.array (nr * nOut, 0.0)
          fun lp r =
            if r >= nr then ()
            else
              let val v = RealVector.sub (rv, r)
              in
                (if Real.isNan v then ()
                 else
                   case bsearchReal (categories, v) of
                     SOME idx => RealArray.update (arr, r * nOut + idx, 1.0)
                   | NONE => ());
                lp (r + 1)
              end
          val () = lp 0
        in
          (nOut, RealArray.vector arr)
        end
    | StepOneHotString {colName, indexMap, nOut} =>
        let
          val cd = requireColData (mRel, colName)
          val kind = RelCol.dataKind cd
          val () =
            if kind <> RelCol.KString then
              MlError.fail (MlError.InvalidInput,
                "expected string column '" ^ colName ^ "', got " ^ RelCol.kindToString kind)
            else ()
          val optVec = RelCol.toOptVector (RelCol.string colName) cd
          val arr = RealArray.array (nr * nOut, 0.0)
          fun lp r =
            if r >= nr then ()
            else
              (case Vector.sub (optVec, r) of
                 NONE => ()
               | SOME s =>
                   (case StringMap.find (indexMap, s) of
                      SOME idx => RealArray.update (arr, r * nOut + idx, 1.0)
                    | NONE => ());
               lp (r + 1))
          val () = lp 0
        in
          (nOut, RealArray.vector arr)
        end
    | StepTargetNumeric {colName, encoder, nOut} =>
        let
          val mat = extractColMatrix (mRel, colName, nr)
          val out = MlPreproc.transformTargetEncoder encoder mat
        in
          (nOut, Tensor.toRealVector (Tensor.contiguous out))
        end
    | StepTargetString {colName, indexMap, encoder, nOut} =>
        let
          val cd = requireColData (mRel, colName)
          val kind = RelCol.dataKind cd
          val () =
            if kind <> RelCol.KString then
              MlError.fail (MlError.InvalidInput,
                "expected string column '" ^ colName ^ "', got " ^ RelCol.kindToString kind)
            else ()
          val optVec = RelCol.toOptVector (RelCol.string colName) cd
          val codes = RealVector.tabulate (nr, fn r =>
            case Vector.sub (optVec, r) of
              NONE => ~1.0
            | SOME s =>
                case StringMap.find (indexMap, s) of
                  SOME c => c
                | NONE => ~2.0)
          val mat = Tensor.fromRealVector ([nr, 1], codes)
          val out = MlPreproc.transformTargetEncoder encoder mat
        in
          (nOut, Tensor.toRealVector (Tensor.contiguous out))
        end

  fun transformRelTransformer (tr : rel_transformer) (rel : Rel.t)
      : {x : Tensor.f64, featureNames : string vector} =
    let
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val () = checkSampleLimit nr
      val nOut = #nFeaturesOut tr
      val () = checkMatrixBytes (nr, nOut)
      val steps = #steps tr
      val nSteps = Vector.length steps
    in
      if nSteps = 1 then
        let
          val (w, rv) = transformSingleStep (mRel, nr, Vector.sub (steps, 0))
        in
          {x = Tensor.fromRealVector ([nr, w], rv), featureNames = #featureNames tr}
        end
      else
        let
          val blocks = Vector.tabulate (nSteps, fn s => transformSingleStep (mRel, nr, Vector.sub (steps, s)))
          val out = RealArray.array (nr * nOut, 0.0)
          fun copyStep (s, colOff) =
            if s >= nSteps then ()
            else
              let
                val (w, rv) = Vector.sub (blocks, s)
                fun rowLp r =
                  if r >= nr then ()
                  else
                    let
                      val srcBase = r * w
                      val dstBase = r * nOut + colOff
                      fun cLp c =
                        if c >= w then ()
                        else
                          (RealArray.update (out, dstBase + c, RealVector.sub (rv, srcBase + c));
                           cLp (c + 1))
                    in
                      cLp 0;
                      rowLp (r + 1)
                    end
              in
                rowLp 0;
                copyStep (s + 1, colOff + w)
              end
          val () = copyStep (0, 0)
        in
          {
            x = Tensor.fromRealVector ([nr, nOut], RealArray.vector out),
            featureNames = #featureNames tr
          }
        end
    end

  fun relTransformerFeatureNames (tr : rel_transformer) : string vector = #featureNames tr

  (* ---- Attaching ML Outputs Back onto `Rel.t` ---- *)

  fun checkDistinctNames (ctx : string, names : string list) : unit =
    let
      val _ =
        List.foldl (fn (nm, mp) =>
          if StringMap.member (mp, nm) then
            MlError.fail (MlError.InvalidConfig, ctx ^ ": duplicate column name '" ^ nm ^ "'")
          else StringMap.insert (mp, nm, ()))
          StringMap.empty names
    in
      ()
    end

  fun replaceOrAppendCols (rel : Rel.t, newCols : RelCol.col_data list) : Rel.t =
    let
      val mRel = Rel.materialize rel
      val existing = Rel.columns mRel
      val replaceMap =
        List.foldl (fn (cd, mp) => StringMap.insert (mp, RelCol.dataName cd, cd))
          StringMap.empty newCols
      val existingSet =
        List.foldl (fn (cd, mp) => StringMap.insert (mp, RelCol.dataName cd, ()))
          StringMap.empty existing
      val updatedExisting =
        List.map (fn cd =>
          case StringMap.find (replaceMap, RelCol.dataName cd) of
            SOME newCd => newCd
          | NONE => cd) existing
      val appended =
        List.filter (fn cd => not (StringMap.member (existingSet, RelCol.dataName cd))) newCols
      val outCols = updatedExisting @ appended
      val overwrittenNames =
        List.foldr (fn (cd, acc) =>
          let val nm = RelCol.dataName cd
          in if StringMap.member (existingSet, nm) then nm :: acc else acc end)
          [] newCols
      val outFds =
        if List.null overwrittenNames then Rel.fds mRel
        else
          let
            val overSet = FdSet.setFromList overwrittenNames
            val surviving =
              List.foldr (fn ({lhs, rhs}, acc) =>
                if not (List.null (FdSet.setToList (FdSet.setInter (lhs, overSet)))) then acc
                else
                  let val rhs' = FdSet.setDiff (rhs, overSet)
                  in if List.null (FdSet.setToList rhs') then acc else {lhs = lhs, rhs = rhs'} :: acc end)
                [] (FdSet.toList (Rel.fds mRel))
          in
            FdSet.fromList surviving
          end
    in
      Rel.fromColumnsRaw {
        columns = outCols,
        fds = outFds,
        rejectNaN = Rel.rejectNaN mRel
      }
    end

  fun checkVec1dLen (ctx : string, expected : int, sh : int list) : unit =
    case sh of
      [n] =>
        if n <> expected then
          MlError.fail (MlError.ShapeMismatch,
            ctx ^ ": expected length " ^ Int.toString expected ^ ", got " ^ Int.toString n)
        else ()
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          ctx ^ ": expected 1-D tensor, got rank " ^ Int.toString (List.length s))

  fun checkMat2dShape (ctx : string, expRows : int, expCols : int, sh : int list) : unit =
    case sh of
      [r, c] =>
        if r <> expRows orelse c <> expCols then
          MlError.fail (MlError.ShapeMismatch,
            ctx ^ ": expected shape [" ^ Int.toString expRows ^ ", " ^ Int.toString expCols ^
            "], got [" ^ Int.toString r ^ ", " ^ Int.toString c ^ "]")
        else ()
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          ctx ^ ": expected 2-D tensor, got rank " ^ Int.toString (List.length s))

  fun makeInt64ColData (colName : string, nr : int, t : Tensor.i64) : RelCol.col_data =
    let
      val () = checkVec1dLen ("attach Int64 column '" ^ colName ^ "'", nr, Tensor.shape t)
      val v = Tensor.toVector (Tensor.contiguous t)
    in
      RelCol.fromVector (RelCol.int64 colName) v
    end

  fun makeRealColData (colName : string, nr : int, t : Tensor.f64) : RelCol.col_data =
    let
      val () = checkVec1dLen ("attach real column '" ^ colName ^ "'", nr, Tensor.shape t)
      val rv = Tensor.toRealVector (Tensor.contiguous t)
    in
      RelCol.fromRealVector (RelCol.real colName) rv
    end

  fun makeRealColsFromMat (ctx : string, colNames : string list, nr : int, mat : Tensor.f64)
      : RelCol.col_data list =
    let
      val k = List.length colNames
      val () =
        if k <= 0 then
          MlError.fail (MlError.InvalidConfig, ctx ^ ": column name list must be non-empty")
        else ()
      val () = checkDistinctNames (ctx, colNames)
      val () = checkMat2dShape (ctx, nr, k, Tensor.shape mat)
      val rv = Tensor.toRealVector (Tensor.contiguous mat)
      fun buildCol (j, nm) =
        let
          val colVec = RealVector.tabulate (nr, fn r => RealVector.sub (rv, r * k + j))
        in
          RelCol.fromRealVector (RelCol.real nm) colVec
        end
      fun lp (_, [], acc) = List.rev acc
        | lp (j, nm :: nms, acc) = lp (j + 1, nms, buildCol (j, nm) :: acc)
    in
      lp (0, colNames, [])
    end

  fun attachPredictions (colName : string) (yPred : Tensor.i64) (rel : Rel.t) : Rel.t =
    let
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val cd = makeInt64ColData (colName, nr, yPred)
    in
      replaceOrAppendCols (mRel, [cd])
    end

  fun attachRegPredictions (colName : string) (yPred : Tensor.f64) (rel : Rel.t) : Rel.t =
    let
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val cd = makeRealColData (colName, nr, yPred)
    in
      replaceOrAppendCols (mRel, [cd])
    end

  fun attachProbabilities (colNames : string list) (proba : Tensor.f64) (rel : Rel.t) : Rel.t =
    let
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val cols = makeRealColsFromMat ("attachProbabilities", colNames, nr, proba)
    in
      replaceOrAppendCols (mRel, cols)
    end

  fun attachClusters (colName : string) (labels : Tensor.i64) (rel : Rel.t) : Rel.t =
    let
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val cd = makeInt64ColData (colName, nr, labels)
    in
      replaceOrAppendCols (mRel, [cd])
    end

  fun attachAnomalyScores {labelCol : string, scoreCol : string}
                          {labels : Tensor.i64, scores : Tensor.f64}
                          (rel : Rel.t) : Rel.t =
    let
      val () = checkDistinctNames ("attachAnomalyScores", [labelCol, scoreCol])
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val cLab = makeInt64ColData (labelCol, nr, labels)
      val cSco = makeRealColData (scoreCol, nr, scores)
    in
      replaceOrAppendCols (mRel, [cLab, cSco])
    end

  fun attachConformalIntervals {predCol : string, lowerCol : string, upperCol : string}
                               {pred : Tensor.f64, lower : Tensor.f64, upper : Tensor.f64}
                               (rel : Rel.t) : Rel.t =
    let
      val () = checkDistinctNames ("attachConformalIntervals", [predCol, lowerCol, upperCol])
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val cPred = makeRealColData (predCol, nr, pred)
      val cLo = makeRealColData (lowerCol, nr, lower)
      val cHi = makeRealColData (upperCol, nr, upper)
    in
      replaceOrAppendCols (mRel, [cPred, cLo, cHi])
    end

  fun attachEmbedding (colNames : string list) (emb : Tensor.f64) (rel : Rel.t) : Rel.t =
    let
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val cols = makeRealColsFromMat ("attachEmbedding", colNames, nr, emb)
    in
      replaceOrAppendCols (mRel, cols)
    end

  fun attachShapValues {prefix : string, featureNames : string list}
                       (expl : MlExplain.shap_explanation)
                       (rel : Rel.t) : Rel.t =
    let
      val mRel = Rel.materialize rel
      val nr = Rel.nrows mRel
      val p = List.length featureNames
      val () =
        if p <= 0 then
          MlError.fail (MlError.InvalidConfig, "attachShapValues: featureNames must be non-empty")
        else ()
      val () = checkDistinctNames ("attachShapValues", featureNames)
      val vals = #values expl
    in
      case Tensor.shape vals of
        [r, c] =>
          if r <> nr orelse c <> p then
            MlError.fail (MlError.ShapeMismatch,
              "attachShapValues: expected shape [" ^ Int.toString nr ^ ", " ^ Int.toString p ^
              "], got [" ^ Int.toString r ^ ", " ^ Int.toString c ^ "]")
          else
            let
              val colNames = List.map (fn nm => prefix ^ nm) featureNames
              val cols = makeRealColsFromMat ("attachShapValues", colNames, nr, vals)
            in
              replaceOrAppendCols (mRel, cols)
            end
      | [r, c, k] =>
          if r <> nr orelse c <> p orelse k < 1 then
            MlError.fail (MlError.ShapeMismatch,
              "attachShapValues: expected shape [" ^ Int.toString nr ^ ", " ^ Int.toString p ^
              ", k], got [" ^ Int.toString r ^ ", " ^ Int.toString c ^ ", " ^ Int.toString k ^ "]")
          else
            let
              val rv = Tensor.toRealVector (Tensor.contiguous vals)
              val featVec = Vector.fromList featureNames
              val colsRev = ref ([] : RelCol.col_data list)
              fun classLp cls =
                if cls >= k then ()
                else
                  let
                    fun featLp j =
                      if j >= p then ()
                      else
                        let
                          val colNm = prefix ^ Vector.sub (featVec, j) ^ "_c" ^ Int.toString cls
                          val colRv = RealVector.tabulate (nr, fn row =>
                            RealVector.sub (rv, (row * p + j) * k + cls))
                        in
                          colsRev := RelCol.fromRealVector (RelCol.real colNm) colRv :: !colsRev;
                          featLp (j + 1)
                        end
                  in
                    featLp 0;
                    classLp (cls + 1)
                  end
              val () = classLp 0
              val cols = List.rev (!colsRev)
              val () = checkDistinctNames ("attachShapValues", List.map RelCol.dataName cols)
            in
              replaceOrAppendCols (mRel, cols)
            end
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "attachShapValues: expected 2-D or 3-D SHAP values tensor, got rank " ^ Int.toString (List.length s))
    end
end
