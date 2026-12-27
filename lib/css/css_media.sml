(* Media Queries Level 4 parser, three-valued evaluator, and formatter
   (docs/plans/lib/svg.md, M5). *)

(* Implements: CSS_MEDIA *)
structure CssMedia :> CSS_MEDIA =
struct
  datatype color_scheme = Light | Dark
  datatype media_type = MediaAll | MediaScreen | MediaPrint | MediaOther of string

  type env = {
    mediaType : media_type,
    widthPx : real,
    heightPx : real,
    resolutionDpi : real,
    colorScheme : color_scheme,
    reducedMotion : bool
  }

  val defaultEnv : env = {
    mediaType = MediaScreen,
    widthPx = 800.0,
    heightPx = 600.0,
    resolutionDpi = 96.0,
    colorScheme = Light,
    reducedMotion = false
  }

  datatype cmp_op = CmpLt | CmpLe | CmpGt | CmpGe | CmpEq

  datatype feature =
      FBoolean of string
    | FPlain of string * CssSyntax.component_value list
    | FRange1 of {name : string, op_ : cmp_op, rhs : CssSyntax.component_value list}
    | FRange2 of {
        lhs : CssSyntax.component_value list,
        op1 : cmp_op,
        name : string,
        op2 : cmp_op,
        rhs : CssSyntax.component_value list
      }

  datatype cond =
      CNot of cond
    | CAnd of cond list
    | COr of cond list
    | CFeature of feature
    | CUnknown of string

  datatype media_query =
      MQInvalid
    | MQTyped of {negated : bool, only : bool, mtype : media_type, cond : cond option}
    | MQCond of cond

  type query_list = media_query list

  (* ---- Small helpers ---- *)

  val asciiLower = Ascii.toLower

  fun isWsCv (CssSyntax.Token CssSyntax.Whitespace) = true
    | isWsCv _ = false

  fun dropWs [] = []
    | dropWs (cv :: rest) = if isWsCv cv then dropWs rest else cv :: rest

  fun trimWs cvs = List.rev (dropWs (List.rev (dropWs cvs)))

  fun splitTopCommas (cvs : CssSyntax.component_value list) : CssSyntax.component_value list list =
    let
      fun loop ([], curRev, accRev) = List.rev (List.rev curRev :: accRev)
        | loop (CssSyntax.Token CssSyntax.Comma :: rest, curRev, accRev) =
            loop (rest, [], List.rev curRev :: accRev)
        | loop (cv :: rest, curRev, accRev) = loop (rest, cv :: curRev, accRev)
    in
      loop (cvs, [], [])
    end

  fun isReservedMediaType (lo : string) : bool =
    lo = "only" orelse lo = "not" orelse lo = "and" orelse lo = "or" orelse lo = "layer"

  fun parseMediaType (s : string) : media_type option =
    let val lo = asciiLower s
    in
      if isReservedMediaType lo then NONE
      else if lo = "all" then SOME MediaAll
      else if lo = "screen" then SOME MediaScreen
      else if lo = "print" then SOME MediaPrint
      else SOME (MediaOther lo)
    end

  fun flipOp (op_ : cmp_op) : cmp_op =
    case op_ of
      CmpLt => CmpGt
    | CmpLe => CmpGe
    | CmpGt => CmpLt
    | CmpGe => CmpLe
    | CmpEq => CmpEq

  fun isLtLike CmpLt = true
    | isLtLike CmpLe = true
    | isLtLike _ = false

  fun isGtLike CmpGt = true
    | isGtLike CmpGe = true
    | isGtLike _ = false

  fun cmpOpToString (op_ : cmp_op) : string =
    case op_ of
      CmpLt => "<"
    | CmpLe => "<="
    | CmpGt => ">"
    | CmpGe => ">="
    | CmpEq => "="

  (* Split a ParenBlock interior by comparison operators (<, <=, >, >=, =). *)
  fun splitRangeOps (cvs : CssSyntax.component_value list)
      : (CssSyntax.component_value list * (cmp_op * CssSyntax.component_value list) list) =
    let
      fun loop (ts, curRev, opsRev) =
        case ts of
          [] => (List.rev curRev, List.rev opsRev)
        | CssSyntax.Token (CssSyntax.Delim #"<") :: CssSyntax.Token (CssSyntax.Delim #"=") :: rest =>
            loop (rest, [], (CmpLe, List.rev curRev) :: opsRev)
        | CssSyntax.Token (CssSyntax.Delim #">") :: CssSyntax.Token (CssSyntax.Delim #"=") :: rest =>
            loop (rest, [], (CmpGe, List.rev curRev) :: opsRev)
        | CssSyntax.Token (CssSyntax.Delim #"<") :: rest =>
            loop (rest, [], (CmpLt, List.rev curRev) :: opsRev)
        | CssSyntax.Token (CssSyntax.Delim #">") :: rest =>
            loop (rest, [], (CmpGt, List.rev curRev) :: opsRev)
        | CssSyntax.Token (CssSyntax.Delim #"=") :: rest =>
            loop (rest, [], (CmpEq, List.rev curRev) :: opsRev)
        | cv :: rest => loop (rest, cv :: curRev, opsRev)
      val (lastSeg, revPairs) = loop (cvs, [], [])
      (* revPairs holds (op, segBeforeOp) in forward order; shift segments so result
         is (firstSeg, [(op1, seg2), (op2, seg3), ...]). *)
      fun build [] = (trimWs lastSeg, [])
        | build [(op1, seg1)] = (trimWs seg1, [(op1, trimWs lastSeg)])
        | build ((op1, seg1) :: rest) =
            let
              fun chain (prevOp, [(opK, segK)]) = [(prevOp, trimWs segK), (opK, trimWs lastSeg)]
                | chain (prevOp, (opK, segK) :: more) = (prevOp, trimWs segK) :: chain (opK, more)
                | chain (prevOp, []) = [(prevOp, trimWs lastSeg)]
            in
              (trimWs seg1, chain (op1, rest))
            end
    in
      build revPairs
    end

  fun singleIdent (cvs : CssSyntax.component_value list) : string option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Ident s)] => SOME (asciiLower s)
    | _ => NONE

  fun isRangeFeatureName (lo : string) : bool =
    lo = "width" orelse lo = "height" orelse lo = "aspect-ratio" orelse lo = "resolution"

  (* ---- Condition and query parser ---- *)

  fun parseFeature (inner : CssSyntax.component_value list) : cond =
    let
      val trimmed = trimWs inner
    in
      case trimmed of
        [] => CUnknown ""
      | [CssSyntax.Token (CssSyntax.Ident name)] =>
          CFeature (FBoolean (asciiLower name))
      | CssSyntax.Token (CssSyntax.Ident name) :: rest =>
          (case dropWs rest of
             CssSyntax.Token CssSyntax.Colon :: valCvs =>
               let val v = trimWs valCvs
               in
                 if List.null v then CUnknown (CssSyntax.formatValues trimmed)
                 else CFeature (FPlain (asciiLower name, v))
               end
           | _ => parseRangeFeature trimmed)
      | _ => parseRangeFeature trimmed
    end

  and parseRangeFeature (trimmed : CssSyntax.component_value list) : cond =
    case splitRangeOps trimmed of
      (seg1, [(op1, seg2)]) =>
        if List.null seg1 orelse List.null seg2 then
          CUnknown (CssSyntax.formatValues trimmed)
        else
          (case (singleIdent seg1, singleIdent seg2) of
             (SOME name, _) =>
               if isRangeFeatureName name then
                 CFeature (FRange1 {name = name, op_ = op1, rhs = seg2})
               else CUnknown (CssSyntax.formatValues trimmed)
           | (_, SOME name) =>
               if isRangeFeatureName name then
                 CFeature (FRange1 {name = name, op_ = flipOp op1, rhs = seg1})
               else CUnknown (CssSyntax.formatValues trimmed)
           | _ => CUnknown (CssSyntax.formatValues trimmed))
    | (seg1, [(op1, seg2), (op2, seg3)]) =>
        if List.null seg1 orelse List.null seg2 orelse List.null seg3 then
          CUnknown (CssSyntax.formatValues trimmed)
        else
          (case singleIdent seg2 of
             SOME name =>
               if isRangeFeatureName name
                  andalso ((isLtLike op1 andalso isLtLike op2)
                           orelse (isGtLike op1 andalso isGtLike op2))
               then
                 CFeature (FRange2 {
                   lhs = seg1,
                   op1 = op1,
                   name = name,
                   op2 = op2,
                   rhs = seg3
                 })
               else CUnknown (CssSyntax.formatValues trimmed)
           | NONE => CUnknown (CssSyntax.formatValues trimmed))
    | _ => CUnknown (CssSyntax.formatValues trimmed)

  val maxMediaDepth = 128

  fun parseInParens (depth : int, cv : CssSyntax.component_value) : cond option =
    if depth > maxMediaDepth then NONE
    else
      case cv of
        CssSyntax.ParenBlock inner =>
          let val trimmed = trimWs inner
          in
            case parseCondition (depth + 1, true, trimmed) of
              SOME c => SOME c
            | NONE => SOME (parseFeature trimmed)
          end
      | _ => NONE

  and parseCondition (depth : int, allowOr : bool, cvs : CssSyntax.component_value list) : cond option =
    if depth > maxMediaDepth then NONE
    else
      case dropWs cvs of
        [] => NONE
      | CssSyntax.Token (CssSyntax.Ident kw) :: rest =>
          if asciiLower kw = "not" then
            (case dropWs rest of
               [p] => Option.map CNot (parseInParens (depth + 1, p))
             | _ => NONE)
          else NONE
      | first :: rest =>
          (case parseInParens (depth + 1, first) of
             NONE => NONE
           | SOME c0 =>
               (case dropWs rest of
                  [] => SOME c0
                | CssSyntax.Token (CssSyntax.Ident kw) :: afterKw =>
                    let val lo = asciiLower kw
                    in
                      if lo = "and" then
                        parseChain (depth, "and", afterKw, [c0])
                      else if lo = "or" andalso allowOr then
                        parseChain (depth, "or", afterKw, [c0])
                      else NONE
                    end
                | _ => NONE))

  and parseChain (depth : int, opWord : string, cvs : CssSyntax.component_value list, accRev : cond list)
      : cond option =
    case dropWs cvs of
      [] => NONE
    | item :: rest =>
        (case parseInParens (depth + 1, item) of
           NONE => NONE
         | SOME c =>
             let val acc' = c :: accRev
             in
               case dropWs rest of
                 [] =>
                   let val cs = List.rev acc'
                   in SOME (if opWord = "and" then CAnd cs else COr cs) end
               | CssSyntax.Token (CssSyntax.Ident kw) :: afterKw =>
                   if asciiLower kw = opWord then parseChain (depth, opWord, afterKw, acc')
                   else NONE
               | _ => NONE
             end)

  fun parseOneQuery (cvs : CssSyntax.component_value list) : media_query =
    let
      val ts = trimWs cvs
      fun parseTyped (negated, only, mtype, rest) =
        case dropWs rest of
          [] => MQTyped {negated = negated, only = only, mtype = mtype, cond = NONE}
        | CssSyntax.Token (CssSyntax.Ident kw) :: afterAnd =>
            if asciiLower kw = "and" then
              (case parseCondition (0, false, afterAnd) of
                 SOME c => MQTyped {negated = negated, only = only, mtype = mtype, cond = SOME c}
               | NONE => MQInvalid)
            else MQInvalid
        | _ => MQInvalid
    in
      case ts of
        [] => MQInvalid
      | CssSyntax.Token (CssSyntax.Ident kw) :: rest =>
          let val lo = asciiLower kw
          in
            if lo = "not" then
              (case dropWs rest of
                 CssSyntax.Token (CssSyntax.Ident mt) :: rest2 =>
                   (case parseMediaType mt of
                      SOME t => parseTyped (true, false, t, rest2)
                    | NONE => MQInvalid)
               | _ =>
                   (case parseCondition (0, true, ts) of
                      SOME c => MQCond c
                    | NONE => MQInvalid))
            else if lo = "only" then
              (case dropWs rest of
                 CssSyntax.Token (CssSyntax.Ident mt) :: rest2 =>
                   (case parseMediaType mt of
                      SOME t => parseTyped (false, true, t, rest2)
                    | NONE => MQInvalid)
               | _ => MQInvalid)
            else
              (case parseMediaType kw of
                 SOME t => parseTyped (false, false, t, rest)
               | NONE => MQInvalid)
          end
      | _ =>
          (case parseCondition (0, true, ts) of
             SOME c => MQCond c
           | NONE => MQInvalid)
    end

  fun parse (cvs : CssSyntax.component_value list) : query_list =
    let val trimmed = trimWs cvs
    in
      if List.null trimmed then []
      else List.map parseOneQuery (splitTopCommas trimmed)
    end

  fun parseString (src : string) : query_list =
    parse (CssSyntax.parseComponentValues src)

  (* ---- Three-valued Kleene evaluation ---- *)

  datatype tri = TTrue | TFalse | TUnknown

  fun triOfBool true = TTrue
    | triOfBool false = TFalse

  fun triNot TTrue = TFalse
    | triNot TFalse = TTrue
    | triNot TUnknown = TUnknown

  fun triAnd (TFalse, _) = TFalse
    | triAnd (_, TFalse) = TFalse
    | triAnd (TTrue, TTrue) = TTrue
    | triAnd _ = TUnknown

  fun triOr (TTrue, _) = TTrue
    | triOr (_, TTrue) = TTrue
    | triOr (TFalse, TFalse) = TFalse
    | triOr _ = TUnknown

  fun mediaResolveEnv (env : env) : CssValue.resolve_env = {
    dpi = #resolutionDpi env,
    fontSizePx = 16.0,
    rootFontSizePx = 16.0,
    viewportWidthPx = #widthPx env,
    viewportHeightPx = #heightPx env,
    percentBasePx = #widthPx env
  }

  fun parseRatio (cvs : CssSyntax.component_value list) : real option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Number {value = n, ...})] =>
        if Real.isFinite n andalso n >= 0.0 then SOME n else NONE
    | [CssSyntax.Token (CssSyntax.Number {value = a, ...}),
       CssSyntax.Token (CssSyntax.Delim #"/"),
       CssSyntax.Token (CssSyntax.Number {value = b, ...})] =>
        if Real.isFinite a andalso Real.isFinite b andalso a >= 0.0 andalso b > 0.0
        then SOME (a / b)
        else NONE
    | _ =>
        let
          val nonWs = List.filter (fn cv => not (isWsCv cv)) (trimWs cvs)
        in
          case nonWs of
            [CssSyntax.Token (CssSyntax.Number {value = a, ...}),
             CssSyntax.Token (CssSyntax.Delim #"/"),
             CssSyntax.Token (CssSyntax.Number {value = b, ...})] =>
              if Real.isFinite a andalso Real.isFinite b andalso a >= 0.0 andalso b > 0.0
              then SOME (a / b)
              else NONE
          | _ => NONE
        end

  fun compareReals (lhs : real, op_ : cmp_op, rhs : real) : bool =
    let val eps = 1e~9
    in
      case op_ of
        CmpLt => lhs < rhs - eps
      | CmpLe => lhs <= rhs + eps
      | CmpGt => lhs > rhs + eps
      | CmpGe => lhs >= rhs - eps
      | CmpEq => Real.abs (lhs - rhs) <= 1e~6
    end

  fun calcHasPercent (e : CssValue.calc_expr) : bool =
    case e of
      CssValue.CalcLen (_, CssValue.Percent) => true
    | CssValue.CalcNum _ => false
    | CssValue.CalcLen _ => false
    | CssValue.CalcAngle _ => false
    | CssValue.CalcAdd (a, b) => calcHasPercent a orelse calcHasPercent b
    | CssValue.CalcSub (a, b) => calcHasPercent a orelse calcHasPercent b
    | CssValue.CalcMul (a, b) => calcHasPercent a orelse calcHasPercent b
    | CssValue.CalcDiv (a, b) => calcHasPercent a orelse calcHasPercent b
    | CssValue.CalcMin es => List.exists calcHasPercent es
    | CssValue.CalcMax es => List.exists calcHasPercent es
    | CssValue.CalcClamp (lo, v, hi) =>
        calcHasPercent lo orelse calcHasPercent v orelse calcHasPercent hi

  fun lengthHasPercent (len : CssValue.length) : bool =
    case len of
      CssValue.ZeroLen => false
    | CssValue.DimLen (_, CssValue.Percent) => true
    | CssValue.DimLen _ => false
    | CssValue.CalcLength e => calcHasPercent e

  datatype metric_res =
      MetricOk of real * real
    | MetricFalse
    | MetricUnknown

  fun resolveFeatureMetric (env : env, name : string, valCvs : CssSyntax.component_value list)
      : metric_res =
    case name of
      "width" =>
        (case CssValue.parseLength valCvs of
           SOME len =>
             if lengthHasPercent len then MetricUnknown
             else
               (case CssValue.resolveLengthPx (mediaResolveEnv env) len of
                  SOME target => MetricOk (#widthPx env, target)
                | NONE => MetricUnknown)
         | NONE => MetricUnknown)
    | "height" =>
        (case CssValue.parseLength valCvs of
           SOME len =>
             if lengthHasPercent len then MetricUnknown
             else
               (case CssValue.resolveLengthPx (mediaResolveEnv env) len of
                  SOME target => MetricOk (#heightPx env, target)
                | NONE => MetricUnknown)
         | NONE => MetricUnknown)
    | "aspect-ratio" =>
        (case parseRatio valCvs of
           NONE => MetricUnknown
         | SOME target =>
             if #heightPx env <= 0.0 then MetricFalse
             else MetricOk (#widthPx env / #heightPx env, target))
    | "resolution" =>
        (case CssValue.parseResolutionDpi valCvs of
           SOME target => MetricOk (#resolutionDpi env, target)
         | NONE => MetricUnknown)
    | _ => MetricUnknown

  fun evalFeature (env : env) (feat : feature) : tri =
    case feat of
      FBoolean name =>
        (case name of
           "width" => triOfBool (#widthPx env > 0.0)
         | "height" => triOfBool (#heightPx env > 0.0)
         | "aspect-ratio" => triOfBool (#widthPx env > 0.0 andalso #heightPx env > 0.0)
         | "resolution" => triOfBool (#resolutionDpi env > 0.0)
         | "prefers-color-scheme" => TTrue
         | "prefers-reduced-motion" => triOfBool (#reducedMotion env)
         | "orientation" => triOfBool (#widthPx env > 0.0 andalso #heightPx env > 0.0)
         | _ => TUnknown)
    | FPlain (name, valCvs) =>
        (case name of
           "width" => evalMetricCmp (env, "width", CmpEq, valCvs)
         | "min-width" => evalMetricCmp (env, "width", CmpGe, valCvs)
         | "max-width" => evalMetricCmp (env, "width", CmpLe, valCvs)
         | "height" => evalMetricCmp (env, "height", CmpEq, valCvs)
         | "min-height" => evalMetricCmp (env, "height", CmpGe, valCvs)
         | "max-height" => evalMetricCmp (env, "height", CmpLe, valCvs)
         | "aspect-ratio" => evalMetricCmp (env, "aspect-ratio", CmpEq, valCvs)
         | "min-aspect-ratio" => evalMetricCmp (env, "aspect-ratio", CmpGe, valCvs)
         | "max-aspect-ratio" => evalMetricCmp (env, "aspect-ratio", CmpLe, valCvs)
         | "resolution" => evalMetricCmp (env, "resolution", CmpEq, valCvs)
         | "min-resolution" => evalMetricCmp (env, "resolution", CmpGe, valCvs)
         | "max-resolution" => evalMetricCmp (env, "resolution", CmpLe, valCvs)
         | "prefers-color-scheme" =>
             (case singleIdent valCvs of
                SOME "light" => triOfBool (#colorScheme env = Light)
              | SOME "dark" => triOfBool (#colorScheme env = Dark)
              | _ => TUnknown)
         | "prefers-reduced-motion" =>
             (case singleIdent valCvs of
                SOME "reduce" => triOfBool (#reducedMotion env)
              | SOME "no-preference" => triOfBool (not (#reducedMotion env))
              | _ => TUnknown)
         | "orientation" =>
             (case singleIdent valCvs of
                SOME "portrait" => triOfBool (#heightPx env >= #widthPx env)
              | SOME "landscape" => triOfBool (#widthPx env > #heightPx env)
              | _ => TUnknown)
         | _ => TUnknown)
    | FRange1 {name, op_, rhs} => evalMetricCmp (env, name, op_, rhs)
    | FRange2 {lhs, op1, name, op2, rhs} =>
        (case (resolveFeatureMetric (env, name, lhs), resolveFeatureMetric (env, name, rhs)) of
           (MetricOk (actual, loVal), MetricOk (_, hiVal)) =>
             triOfBool (compareReals (loVal, op1, actual) andalso compareReals (actual, op2, hiVal))
         | (MetricUnknown, _) => TUnknown
         | (_, MetricUnknown) => TUnknown
         | _ => TFalse)

  and evalMetricCmp (env : env, name : string, op_ : cmp_op, valCvs : CssSyntax.component_value list) : tri =
    case resolveFeatureMetric (env, name, valCvs) of
      MetricOk (actual, target) => triOfBool (compareReals (actual, op_, target))
    | MetricFalse => TFalse
    | MetricUnknown => TUnknown

  fun evalCond (env : env) (c : cond) : tri =
    case c of
      CNot inner => triNot (evalCond env inner)
    | CAnd cs => List.foldl (fn (x, acc) => triAnd (acc, evalCond env x)) TTrue cs
    | COr cs => List.foldl (fn (x, acc) => triOr (acc, evalCond env x)) TFalse cs
    | CFeature f => evalFeature env f
    | CUnknown _ => TUnknown

  fun matchMediaType (envType : media_type, queryType : media_type) : bool =
    case (envType, queryType) of
      (_, MediaAll) => true
    | (MediaAll, _) => true
    | (MediaScreen, MediaScreen) => true
    | (MediaPrint, MediaPrint) => true
    | (MediaOther a, MediaOther b) => asciiLower a = asciiLower b
    | _ => false

  fun evalOne (env : env) (q : media_query) : bool =
    case q of
      MQInvalid => false
    | MQCond c => evalCond env c = TTrue
    | MQTyped {negated, mtype, cond, ...} =>
        let
          val mtTri = triOfBool (matchMediaType (#mediaType env, mtype))
          val cTri = case cond of NONE => TTrue | SOME c => evalCond env c
          val combined = triAnd (mtTri, cTri)
          val finalTri = if negated then triNot combined else combined
        in
          finalTri = TTrue
        end

  fun eval (env : env) (qs : query_list) : bool =
    case qs of
      [] => true
    | _ => List.exists (evalOne env) qs

  (* ---- Formatting ---- *)

  fun fmtMediaType (mt : media_type) : string =
    case mt of
      MediaAll => "all"
    | MediaScreen => "screen"
    | MediaPrint => "print"
    | MediaOther s => s

  fun fmtFeature (f : feature) : string =
    case f of
      FBoolean name => "(" ^ name ^ ")"
    | FPlain (name, valCvs) => "(" ^ name ^ ": " ^ CssSyntax.formatValues valCvs ^ ")"
    | FRange1 {name, op_, rhs} =>
        "(" ^ name ^ " " ^ cmpOpToString op_ ^ " " ^ CssSyntax.formatValues rhs ^ ")"
    | FRange2 {lhs, op1, name, op2, rhs} =>
        "(" ^ CssSyntax.formatValues lhs ^ " " ^ cmpOpToString op1 ^ " "
        ^ name ^ " " ^ cmpOpToString op2 ^ " " ^ CssSyntax.formatValues rhs ^ ")"

  fun fmtCondChild (c : cond) : string =
    case c of
      CFeature f => fmtFeature f
    | CUnknown s => "(" ^ s ^ ")"
    | _ => "(" ^ fmtCond c ^ ")"

  and fmtCond (c : cond) : string =
    case c of
      CNot inner => "not " ^ fmtCondChild inner
    | CAnd cs => String.concatWith " and " (List.map fmtCondChild cs)
    | COr cs => String.concatWith " or " (List.map fmtCondChild cs)
    | CFeature f => fmtFeature f
    | CUnknown s => "(" ^ s ^ ")"

  fun fmtOne (q : media_query) : string =
    case q of
      MQInvalid => "not all"
    | MQCond c => fmtCond c
    | MQTyped {negated, only, mtype, cond} =>
        let
          val pfx =
            if negated then "not "
            else if only then "only "
            else ""
          val mt = fmtMediaType mtype
        in
          case cond of
            NONE => pfx ^ mt
          | SOME c => pfx ^ mt ^ " and " ^ fmtCond c
        end

  fun toString (qs : query_list) : string =
    String.concatWith ", " (List.map fmtOne qs)
end
