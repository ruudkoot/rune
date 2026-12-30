(* CSS Values and Units Level 3 and Level 4: units, calc/min/max/clamp
   parser and dimensional evaluator, URL/color/number-list parsers, and
   shorthand expansion (docs/plans/lib/svg.md, M4). *)

(* Implements: CSS_VALUE *)
structure CssValue : CSS_VALUE =
struct
  datatype length_unit =
      Px | Pt | Pc | Mm | Cm | In | Q
    | Em | Ex | Ch | Rem | Lh
    | Vw | Vh | Vmin | Vmax
    | Percent

  datatype angle_unit = Deg | Grad | Rad | Turn
  datatype time_unit = Sec | Ms
  datatype freq_unit = Hz | KHz
  datatype res_unit = Dpi | Dpcm | Dppx

  datatype css_wide = Initial | Inherit | Unset | Revert

  datatype calc_expr =
      CalcNum of real
    | CalcLen of real * length_unit
    | CalcAngle of real * angle_unit
    | CalcAdd of calc_expr * calc_expr
    | CalcSub of calc_expr * calc_expr
    | CalcMul of calc_expr * calc_expr
    | CalcDiv of calc_expr * calc_expr
    | CalcMin of calc_expr list
    | CalcMax of calc_expr list
    | CalcClamp of calc_expr * calc_expr * calc_expr

  datatype length =
      ZeroLen
    | DimLen of real * length_unit
    | CalcLength of calc_expr

  type resolve_env = {
    dpi : real,
    fontSizePx : real,
    rootFontSizePx : real,
    viewportWidthPx : real,
    viewportHeightPx : real,
    percentBasePx : real
  }

  val defaultEnv : resolve_env = {
    dpi = 96.0,
    fontSizePx = 16.0,
    rootFontSizePx = 16.0,
    viewportWidthPx = 800.0,
    viewportHeightPx = 600.0,
    percentBasePx = 100.0
  }

  (* ---- Small helpers ---- *)

  val asciiLower = Ascii.toLower

  fun isWsCv (CssSyntax.Token CssSyntax.Whitespace) = true
    | isWsCv _ = false

  fun dropWs [] = []
    | dropWs (cv :: rest) = if isWsCv cv then dropWs rest else cv :: rest

  fun trimWs cvs = List.rev (dropWs (List.rev (dropWs cvs)))

  fun formatReal (x : real) : string =
    if not (Real.isFinite x) then "0"
    else if Real.== (x, 0.0) then "0"
    else
      let
        val neg = x < 0.0
        val ax = if neg then ~x else x
        val sign = if neg then "-" else ""
        val rounded = Real.realRound ax
        val nearInt = Real.abs (ax - rounded) <= 1e~12 andalso ax < 1e15
      in
        if nearInt then
          let val s = Real.fmt (StringCvt.FIX (SOME 0)) rounded
          in if s = "0" then "0" else sign ^ s end
        else
          let
            val s = Real.fmt (StringCvt.FIX (SOME 6)) ax
            fun trimTrailing str =
              let
                val len = String.size str
                fun hasDot i = i < len andalso (String.sub (str, i) = #"." orelse hasDot (i + 1))
                fun strip i =
                  if i <= 0 then 0
                  else if String.sub (str, i - 1) = #"0" then strip (i - 1)
                  else if String.sub (str, i - 1) = #"." then i - 1
                  else i
              in
                if hasDot 0 then String.substring (str, 0, strip len) else str
              end
            val t = trimTrailing s
          in
            if t = "0" orelse t = "" then "0" else sign ^ t
          end
      end

  fun parseLengthUnit (u : string) : length_unit option =
    case asciiLower u of
      "px" => SOME Px
    | "pt" => SOME Pt
    | "pc" => SOME Pc
    | "mm" => SOME Mm
    | "cm" => SOME Cm
    | "in" => SOME In
    | "q" => SOME Q
    | "em" => SOME Em
    | "ex" => SOME Ex
    | "ch" => SOME Ch
    | "rem" => SOME Rem
    | "lh" => SOME Lh
    | "vw" => SOME Vw
    | "vh" => SOME Vh
    | "vmin" => SOME Vmin
    | "vmax" => SOME Vmax
    | _ => NONE

  fun lengthUnitName (u : length_unit) : string =
    case u of
      Px => "px"
    | Pt => "pt"
    | Pc => "pc"
    | Mm => "mm"
    | Cm => "cm"
    | In => "in"
    | Q => "q"
    | Em => "em"
    | Ex => "ex"
    | Ch => "ch"
    | Rem => "rem"
    | Lh => "lh"
    | Vw => "vw"
    | Vh => "vh"
    | Vmin => "vmin"
    | Vmax => "vmax"
    | Percent => "%"

  fun parseAngleUnit (u : string) : angle_unit option =
    case asciiLower u of
      "deg" => SOME Deg
    | "grad" => SOME Grad
    | "rad" => SOME Rad
    | "turn" => SOME Turn
    | _ => NONE

  fun angleUnitName (u : angle_unit) : string =
    case u of
      Deg => "deg"
    | Grad => "grad"
    | Rad => "rad"
    | Turn => "turn"

  fun parseTimeUnit (u : string) : time_unit option =
    case asciiLower u of
      "s" => SOME Sec
    | "ms" => SOME Ms
    | _ => NONE

  fun parseResUnit (u : string) : res_unit option =
    case asciiLower u of
      "dpi" => SOME Dpi
    | "dpcm" => SOME Dpcm
    | "dppx" => SOME Dppx
    | "x" => SOME Dppx
    | _ => NONE

  fun parseCssWide (cvs : CssSyntax.component_value list) : css_wide option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Ident s)] =>
        (case asciiLower s of
           "initial" => SOME Initial
         | "inherit" => SOME Inherit
         | "unset" => SOME Unset
         | "revert" => SOME Revert
         | _ => NONE)
    | _ => NONE

  (* ---- Recursive-descent calc/min/max/clamp parser ---- *)

  val maxCalcDepth = 128

  fun splitTopCommas (cvs : CssSyntax.component_value list) : CssSyntax.component_value list list =
    let
      fun loop ([], curRev, accRev) = List.rev (List.rev curRev :: accRev)
        | loop (CssSyntax.Token CssSyntax.Comma :: rest, curRev, accRev) =
            loop (rest, [], List.rev curRev :: accRev)
        | loop (cv :: rest, curRev, accRev) = loop (rest, cv :: curRev, accRev)
    in
      loop (cvs, [], [])
    end

  fun parseCalcExprAll (depth : int, cvs : CssSyntax.component_value list) : calc_expr option =
    if depth > maxCalcDepth then NONE
    else
      case parseCalcSum (depth, dropWs cvs) of
        SOME (e, rest) =>
          if List.null (dropWs rest) then SOME e else NONE
      | NONE => NONE

  and parseCalcSum (depth : int, cvs : CssSyntax.component_value list)
      : (calc_expr * CssSyntax.component_value list) option =
    case parseCalcProd (depth, cvs) of
      NONE => NONE
    | SOME (lhs, rest0) =>
        let
          fun loop (acc, ts) =
            case ts of
              (* CSS Values 3/4 requires whitespace on both sides of binary + and -
                 (allowing multiple consecutive whitespace tokens split by comments). *)
              CssSyntax.Token CssSyntax.Whitespace :: ts1 =>
                (case dropWs ts1 of
                   CssSyntax.Token (CssSyntax.Delim #"+") :: CssSyntax.Token CssSyntax.Whitespace :: after =>
                     (case parseCalcProd (depth, dropWs after) of
                        NONE => NONE
                      | SOME (rhs, rest') => loop (CalcAdd (acc, rhs), rest'))
                 | CssSyntax.Token (CssSyntax.Delim #"-") :: CssSyntax.Token CssSyntax.Whitespace :: after =>
                     (case parseCalcProd (depth, dropWs after) of
                        NONE => NONE
                      | SOME (rhs, rest') => loop (CalcSub (acc, rhs), rest'))
                 | _ => SOME (acc, ts))
            | _ => SOME (acc, ts)
        in
          loop (lhs, rest0)
        end

  and parseCalcProd (depth : int, cvs : CssSyntax.component_value list)
      : (calc_expr * CssSyntax.component_value list) option =
    case parseCalcAtom (depth, dropWs cvs) of
      NONE => NONE
    | SOME (lhs, rest0) =>
        let
          fun loop (acc, ts) =
            case dropWs ts of
              CssSyntax.Token (CssSyntax.Delim #"*") :: after =>
                (case parseCalcAtom (depth, dropWs after) of
                   NONE => NONE
                 | SOME (rhs, rest') => loop (CalcMul (acc, rhs), rest'))
            | CssSyntax.Token (CssSyntax.Delim #"/") :: after =>
                (case parseCalcAtom (depth, dropWs after) of
                   NONE => NONE
                 | SOME (rhs, rest') => loop (CalcDiv (acc, rhs), rest'))
            | _ => SOME (acc, ts)
        in
          loop (lhs, rest0)
        end

  and parseCalcAtom (depth : int, cvs : CssSyntax.component_value list)
      : (calc_expr * CssSyntax.component_value list) option =
    if depth > maxCalcDepth then NONE
    else
      case cvs of
        CssSyntax.Token (CssSyntax.Number {value, ...}) :: rest =>
          if Real.isFinite value then SOME (CalcNum value, rest) else NONE
      | CssSyntax.Token (CssSyntax.Percentage {value, ...}) :: rest =>
          if Real.isFinite value then SOME (CalcLen (value, Percent), rest) else NONE
      | CssSyntax.Token (CssSyntax.Dimension {value, unit, ...}) :: rest =>
          if not (Real.isFinite value) then NONE
          else
            (case parseLengthUnit unit of
               SOME lu => SOME (CalcLen (value, lu), rest)
             | NONE =>
                 (case parseAngleUnit unit of
                    SOME au => SOME (CalcAngle (value, au), rest)
                  | NONE => NONE))
      | CssSyntax.ParenBlock inner :: rest =>
          (case parseCalcExprAll (depth + 1, inner) of
             SOME e => SOME (e, rest)
           | NONE => NONE)
      | CssSyntax.FunctionBlock {name, args} :: rest =>
          (case parseMathFunction (depth + 1, name, args) of
             SOME e => SOME (e, rest)
           | NONE => NONE)
      | _ => NONE

  and parseMathFunction (depth : int, name : string, args : CssSyntax.component_value list) : calc_expr option =
    if depth > maxCalcDepth then NONE
    else
      let
        fun parseArgList xs =
          let
            fun go ([], accRev) = SOME (List.rev accRev)
              | go (seg :: rest, accRev) =
                  (case parseCalcExprAll (depth + 1, seg) of
                     NONE => NONE
                   | SOME e => go (rest, e :: accRev))
          in
            case xs of
              [] => NONE
            | _ => go (xs, [])
          end
      in
        case asciiLower name of
          "calc" => parseCalcExprAll (depth + 1, args)
        | "min" =>
            (case parseArgList (splitTopCommas args) of
               SOME (es as (_ :: _)) => SOME (CalcMin es)
             | _ => NONE)
        | "max" =>
            (case parseArgList (splitTopCommas args) of
               SOME (es as (_ :: _)) => SOME (CalcMax es)
             | _ => NONE)
        | "clamp" =>
            (case parseArgList (splitTopCommas args) of
               SOME [lo, v, hi] => SOME (CalcClamp (lo, v, hi))
             | _ => NONE)
        | _ => NONE
      end

  (* ---- Dimensional calc evaluation ---- *)

  datatype eval_val =
      ValNum of real
    | ValLen of real
    | ValAngle of real

  fun lengthUnitToPx (env : resolve_env) (v : real, u : length_unit) : real =
    let
      val dpi = #dpi env
      val fs = #fontSizePx env
      val rfs = #rootFontSizePx env
      val vw = #viewportWidthPx env
      val vh = #viewportHeightPx env
      val pb = #percentBasePx env
    in
      case u of
        Px => v
      | In => v * dpi
      | Cm => v * dpi / 2.54
      | Mm => v * dpi / 25.4
      | Q => v * dpi / 101.6
      | Pt => v * dpi / 72.0
      | Pc => v * dpi / 6.0
      | Em => v * fs
      | Ex => v * 0.5 * fs
      | Ch => v * 0.5 * fs
      | Rem => v * rfs
      | Lh => v * 1.2 * fs
      | Vw => v * vw / 100.0
      | Vh => v * vh / 100.0
      | Vmin => v * Real.min (vw, vh) / 100.0
      | Vmax => v * Real.max (vw, vh) / 100.0
      | Percent => v * pb / 100.0
    end

  fun angleUnitToDeg (v : real, u : angle_unit) : real =
    case u of
      Deg => v
    | Grad => v * 0.9
    | Rad => v * (180.0 / Math.pi)
    | Turn => v * 360.0

  fun finiteVal (v : eval_val) : eval_val option =
    let
      val x =
        case v of
          ValNum r => r
        | ValLen r => r
        | ValAngle r => r
    in
      if Real.isFinite x then SOME v else NONE
    end

  fun combineSameDim (f : real * real -> real) (a : eval_val, b : eval_val) : eval_val option =
    case (a, b) of
      (ValNum x, ValNum y) => finiteVal (ValNum (f (x, y)))
    | (ValLen x, ValLen y) => finiteVal (ValLen (f (x, y)))
    | (ValAngle x, ValAngle y) => finiteVal (ValAngle (f (x, y)))
    | _ => NONE

  fun evalCalc (env : resolve_env) (expr : calc_expr) : eval_val option =
    case expr of
      CalcNum x => finiteVal (ValNum x)
    | CalcLen (x, u) => finiteVal (ValLen (lengthUnitToPx env (x, u)))
    | CalcAngle (x, u) => finiteVal (ValAngle (angleUnitToDeg (x, u)))
    | CalcAdd (a, b) =>
        (case (evalCalc env a, evalCalc env b) of
           (SOME va, SOME vb) => combineSameDim (op +) (va, vb)
         | _ => NONE)
    | CalcSub (a, b) =>
        (case (evalCalc env a, evalCalc env b) of
           (SOME va, SOME vb) => combineSameDim (op -) (va, vb)
         | _ => NONE)
    | CalcMul (a, b) =>
        (case (evalCalc env a, evalCalc env b) of
           (SOME (ValNum x), SOME (ValNum y)) => finiteVal (ValNum (x * y))
         | (SOME (ValNum x), SOME (ValLen y)) => finiteVal (ValLen (x * y))
         | (SOME (ValLen x), SOME (ValNum y)) => finiteVal (ValLen (x * y))
         | (SOME (ValNum x), SOME (ValAngle y)) => finiteVal (ValAngle (x * y))
         | (SOME (ValAngle x), SOME (ValNum y)) => finiteVal (ValAngle (x * y))
         | _ => NONE)
    | CalcDiv (a, b) =>
        (case (evalCalc env a, evalCalc env b) of
           (SOME va, SOME (ValNum y)) =>
             if Real.== (y, 0.0) then NONE
             else
               (case va of
                  ValNum x => finiteVal (ValNum (x / y))
                | ValLen x => finiteVal (ValLen (x / y))
                | ValAngle x => finiteVal (ValAngle (x / y)))
         | _ => NONE)
    | CalcMin es =>
        (case es of
           [] => NONE
         | e :: rest =>
             let
               fun foldMin ([], acc) = SOME acc
                 | foldMin (x :: xs, acc) =
                     (case evalCalc env x of
                        NONE => NONE
                      | SOME vx =>
                          (case combineSameDim Real.min (acc, vx) of
                             NONE => NONE
                           | SOME m => foldMin (xs, m)))
             in
               case evalCalc env e of
                 NONE => NONE
               | SOME v0 => foldMin (rest, v0)
             end)
    | CalcMax es =>
        (case es of
           [] => NONE
         | e :: rest =>
             let
               fun foldMax ([], acc) = SOME acc
                 | foldMax (x :: xs, acc) =
                     (case evalCalc env x of
                        NONE => NONE
                      | SOME vx =>
                          (case combineSameDim Real.max (acc, vx) of
                             NONE => NONE
                           | SOME m => foldMax (xs, m)))
             in
               case evalCalc env e of
                 NONE => NONE
               | SOME v0 => foldMax (rest, v0)
             end)
    | CalcClamp (lo, v, hi) =>
        (case (evalCalc env lo, evalCalc env v, evalCalc env hi) of
           (SOME vlo, SOME vv, SOME vhi) =>
             (case combineSameDim Real.min (vv, vhi) of
                NONE => NONE
              | SOME capped => combineSameDim Real.max (vlo, capped))
         | _ => NONE)

  (* ---- Public length, angle, time, resolution, url, color, number-list API ---- *)

  datatype dim_kind = DimNum | DimLenKind | DimAngleKind

  fun inferCalcDim (expr : calc_expr) : dim_kind option =
    case expr of
      CalcNum _ => SOME DimNum
    | CalcLen _ => SOME DimLenKind
    | CalcAngle _ => SOME DimAngleKind
    | CalcAdd (a, b) =>
        (case (inferCalcDim a, inferCalcDim b) of
           (SOME da, SOME db) => if da = db then SOME da else NONE
         | _ => NONE)
    | CalcSub (a, b) =>
        (case (inferCalcDim a, inferCalcDim b) of
           (SOME da, SOME db) => if da = db then SOME da else NONE
         | _ => NONE)
    | CalcMul (a, b) =>
        (case (inferCalcDim a, inferCalcDim b) of
           (SOME DimNum, SOME d) => SOME d
         | (SOME d, SOME DimNum) => SOME d
         | _ => NONE)
    | CalcDiv (a, b) =>
        (case (inferCalcDim a, inferCalcDim b) of
           (SOME d, SOME DimNum) => SOME d
         | _ => NONE)
    | CalcMin es => inferSameList es
    | CalcMax es => inferSameList es
    | CalcClamp (lo, v, hi) => inferSameList [lo, v, hi]

  and inferSameList (es : calc_expr list) : dim_kind option =
    case es of
      [] => NONE
    | e :: rest =>
        (case inferCalcDim e of
           NONE => NONE
         | SOME d0 =>
             if List.all (fn x => inferCalcDim x = SOME d0) rest then SOME d0
             else NONE)

  fun parseLength (cvs : CssSyntax.component_value list) : length option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Number {value, ...})] =>
        if Real.== (value, 0.0) then SOME ZeroLen else NONE
    | [CssSyntax.Token (CssSyntax.Percentage {value, ...})] =>
        if Real.isFinite value then SOME (DimLen (value, Percent)) else NONE
    | [CssSyntax.Token (CssSyntax.Dimension {value, unit, ...})] =>
        if not (Real.isFinite value) then NONE
        else Option.map (fn u => DimLen (value, u)) (parseLengthUnit unit)
    | [CssSyntax.FunctionBlock {name, args}] =>
        (case parseMathFunction (0, name, args) of
           SOME e =>
             if inferCalcDim e = SOME DimLenKind then SOME (CalcLength e) else NONE
         | NONE => NONE)
    | _ => NONE

  fun parseLengthOrNumber (cvs : CssSyntax.component_value list) : length option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Number {value, ...})] =>
        if not (Real.isFinite value) then NONE
        else if Real.== (value, 0.0) then SOME ZeroLen
        else SOME (DimLen (value, Px))
    | _ => parseLength cvs

  fun resolveLengthPx (env : resolve_env) (len : length) : real option =
    case len of
      ZeroLen => SOME 0.0
    | DimLen (v, u) =>
        let val px = lengthUnitToPx env (v, u)
        in if Real.isFinite px then SOME px else NONE end
    | CalcLength expr =>
        (case evalCalc env expr of
           SOME (ValLen px) => if Real.isFinite px then SOME px else NONE
         | _ => NONE)

  fun formatCalcInner (prec : int) (expr : calc_expr) : string =
    let
      fun wrap (myPrec, s) = if myPrec < prec then "(" ^ s ^ ")" else s
    in
      case expr of
        CalcNum x => formatReal x
      | CalcLen (x, u) => formatReal x ^ lengthUnitName u
      | CalcAngle (x, u) => formatReal x ^ angleUnitName u
      | CalcAdd (a, b) =>
          wrap (1, formatCalcInner 1 a ^ " + " ^ formatCalcInner 1 b)
      | CalcSub (a, b) =>
          wrap (1, formatCalcInner 1 a ^ " - " ^ formatCalcInner 2 b)
      | CalcMul (a, b) =>
          wrap (2, formatCalcInner 2 a ^ " * " ^ formatCalcInner 2 b)
      | CalcDiv (a, b) =>
          wrap (2, formatCalcInner 2 a ^ " / " ^ formatCalcInner 3 b)
      | CalcMin es =>
          "min(" ^ String.concatWith ", " (List.map (formatCalcInner 0) es) ^ ")"
      | CalcMax es =>
          "max(" ^ String.concatWith ", " (List.map (formatCalcInner 0) es) ^ ")"
      | CalcClamp (lo, v, hi) =>
          "clamp(" ^ formatCalcInner 0 lo ^ ", " ^ formatCalcInner 0 v
          ^ ", " ^ formatCalcInner 0 hi ^ ")"
    end

  fun formatLength (len : length) : string =
    case len of
      ZeroLen => "0"
    | DimLen (v, u) => formatReal v ^ lengthUnitName u
    | CalcLength (CalcMin es) => formatCalcInner 0 (CalcMin es)
    | CalcLength (CalcMax es) => formatCalcInner 0 (CalcMax es)
    | CalcLength (CalcClamp (lo, v, hi)) => formatCalcInner 0 (CalcClamp (lo, v, hi))
    | CalcLength expr => "calc(" ^ formatCalcInner 0 expr ^ ")"

  fun parseAngleDeg (cvs : CssSyntax.component_value list) : real option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Dimension {value, unit, ...})] =>
        if not (Real.isFinite value) then NONE
        else Option.map (fn u => angleUnitToDeg (value, u)) (parseAngleUnit unit)
    | [CssSyntax.FunctionBlock {name, args}] =>
        (case parseMathFunction (0, name, args) of
           SOME e =>
             (case evalCalc defaultEnv e of
                SOME (ValAngle deg) => if Real.isFinite deg then SOME deg else NONE
              | _ => NONE)
         | NONE => NONE)
    | _ => NONE

  fun parseTimeSec (cvs : CssSyntax.component_value list) : real option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Dimension {value, unit, ...})] =>
        if not (Real.isFinite value) then NONE
        else
          (case parseTimeUnit unit of
             SOME Sec => SOME value
           | SOME Ms => SOME (value / 1000.0)
           | NONE => NONE)
    | _ => NONE

  fun parseResolutionDpi (cvs : CssSyntax.component_value list) : real option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Dimension {value, unit, ...})] =>
        if not (Real.isFinite value) orelse value < 0.0 then NONE
        else
          (case parseResUnit unit of
             SOME Dpi => SOME value
           | SOME Dpcm => SOME (value * 2.54)
           | SOME Dppx => SOME (value * 96.0)
           | NONE => NONE)
    | _ => NONE

  fun parseUrl (cvs : CssSyntax.component_value list) : string option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Url u)] => SOME u
    | [CssSyntax.FunctionBlock {name, args}] =>
        if asciiLower name = "url" then
          (case trimWs args of
             [CssSyntax.Token (CssSyntax.String u)] => SOME u
           | _ => NONE)
        else NONE
    | _ => NONE

  fun parseColor (cvs : CssSyntax.component_value list) : Color.t option =
    let val trimmed = trimWs cvs
    in
      if List.null trimmed then NONE
      else Color.parse (CssSyntax.formatValues trimmed)
    end

  fun parseNumberList (cvs : CssSyntax.component_value list) : real list option =
    let
      val trimmed = trimWs cvs
      fun loop ([], accRev) = SOME (List.rev accRev)
        | loop (CssSyntax.Token (CssSyntax.Number {value, ...}) :: rest, accRev) =
            if not (Real.isFinite value) then NONE
            else
              (case dropWs rest of
                 [] => SOME (List.rev (value :: accRev))
               | CssSyntax.Token CssSyntax.Comma :: afterComma =>
                   let val afterWs = dropWs afterComma
                   in
                     if List.null afterWs then NONE
                     else loop (afterWs, value :: accRev)
                   end
               | other => loop (other, value :: accRev))
        | loop _ = NONE
    in
      loop (trimmed, [])
    end

  (* ---- Shorthand expansion ---- *)

  fun containsVar (cvs : CssSyntax.component_value list) : bool =
    List.exists (fn cv =>
      case cv of
        CssSyntax.FunctionBlock {name, args} =>
          asciiLower name = "var" orelse containsVar args
      | CssSyntax.ParenBlock inner => containsVar inner
      | CssSyntax.BracketBlock inner => containsVar inner
      | CssSyntax.CurlyBlock inner => containsVar inner
      | CssSyntax.Token _ => false) cvs

  fun nonWsItems (cvs : CssSyntax.component_value list) : CssSyntax.component_value list =
    List.filter (fn cv => not (isWsCv cv)) cvs

  fun mkDecl (name : string, value : CssSyntax.component_value list, important : bool)
      : CssSyntax.declaration =
    {name = name, value = value, important = important}

  fun expandFourSides (topN, rightN, bottomN, leftN) (decl : CssSyntax.declaration)
      : CssSyntax.declaration list =
    let
      val items = nonWsItems (#value decl)
      val imp = #important decl
      fun mk (t, r, b, l) =
        [mkDecl (topN, [t], imp),
         mkDecl (rightN, [r], imp),
         mkDecl (bottomN, [b], imp),
         mkDecl (leftN, [l], imp)]
    in
      case items of
        [a] => mk (a, a, a, a)
      | [a, b] => mk (a, b, a, b)
      | [a, b, c] => mk (a, b, c, b)
      | [a, b, c, d] => mk (a, b, c, d)
      | _ => [decl]
    end

  fun isBorderStyleKw (s : string) : bool =
    case asciiLower s of
      "none" => true
    | "hidden" => true
    | "dotted" => true
    | "dashed" => true
    | "solid" => true
    | "double" => true
    | "groove" => true
    | "ridge" => true
    | "inset" => true
    | "outset" => true
    | _ => false

  fun isBorderWidthKw (s : string) : bool =
    case asciiLower s of
      "thin" => true
    | "medium" => true
    | "thick" => true
    | _ => false

  fun expandBorder (decl : CssSyntax.declaration) : CssSyntax.declaration list =
    let
      val imp = #important decl
      fun expandAll (w, st, col) =
        [mkDecl ("border-top-width", w, imp),
         mkDecl ("border-right-width", w, imp),
         mkDecl ("border-bottom-width", w, imp),
         mkDecl ("border-left-width", w, imp),
         mkDecl ("border-top-style", st, imp),
         mkDecl ("border-right-style", st, imp),
         mkDecl ("border-bottom-style", st, imp),
         mkDecl ("border-left-style", st, imp),
         mkDecl ("border-top-color", col, imp),
         mkDecl ("border-right-color", col, imp),
         mkDecl ("border-bottom-color", col, imp),
         mkDecl ("border-left-color", col, imp)]
    in
      case parseCssWide (#value decl) of
        SOME _ =>
          let val v = trimWs (#value decl)
          in expandAll (v, v, v) end
      | NONE =>
          let
            val items = nonWsItems (#value decl)
            fun classify ([], wOpt, sOpt, cOpt) =
                  let
                    val w = Option.getOpt (wOpt, [CssSyntax.Token (CssSyntax.Ident "medium")])
                    val st = Option.getOpt (sOpt, [CssSyntax.Token (CssSyntax.Ident "none")])
                    val col = Option.getOpt (cOpt, [CssSyntax.Token (CssSyntax.Ident "currentcolor")])
                  in
                    SOME (expandAll (w, st, col))
                  end
              | classify (cv :: rest, wOpt, sOpt, cOpt) =
                  let
                    val isSt =
                      case cv of
                        CssSyntax.Token (CssSyntax.Ident s) => isBorderStyleKw s
                      | _ => false
                    val isW =
                      (case cv of
                         CssSyntax.Token (CssSyntax.Ident s) => isBorderWidthKw s
                       | _ =>
                           (case parseLength [cv] of
                              SOME ZeroLen => true
                            | SOME (DimLen (v, u)) => u <> Percent andalso v >= 0.0
                            | SOME (CalcLength _) => true
                            | NONE => false))
                    val isCol =
                      (case cv of
                         CssSyntax.Token (CssSyntax.Ident s) => asciiLower s = "currentcolor"
                       | _ => false)
                      orelse Option.isSome (parseColor [cv])
                  in
                    if isSt andalso not (Option.isSome sOpt) then
                      classify (rest, wOpt, SOME [cv], cOpt)
                    else if isW andalso not (Option.isSome wOpt) then
                      classify (rest, SOME [cv], sOpt, cOpt)
                    else if isCol andalso not (Option.isSome cOpt) then
                      classify (rest, wOpt, sOpt, SOME [cv])
                    else NONE
                  end
          in
            if List.null items orelse List.length items > 3 then [decl]
            else
              case classify (items, NONE, NONE, NONE) of
                SOME ds => ds
              | NONE => [decl]
          end
    end

  fun isFontSizeKw (s : string) : bool =
    case asciiLower s of
      "xx-small" => true
    | "x-small" => true
    | "small" => true
    | "medium" => true
    | "large" => true
    | "x-large" => true
    | "xx-large" => true
    | "xxx-large" => true
    | "smaller" => true
    | "larger" => true
    | _ => false

  fun isNonNegLengthCv (cv : CssSyntax.component_value) : bool =
    case parseLength [cv] of
      SOME ZeroLen => true
    | SOME (DimLen (v, _)) => v >= 0.0
    | SOME (CalcLength _) => true
    | NONE => false

  fun isFontSizeCv (cv : CssSyntax.component_value) : bool =
    case cv of
      CssSyntax.Token (CssSyntax.Ident s) => isFontSizeKw s
    | _ => isNonNegLengthCv cv

  fun isLineHeightCv (cv : CssSyntax.component_value) : bool =
    case cv of
      CssSyntax.Token (CssSyntax.Ident s) => asciiLower s = "normal"
    | CssSyntax.Token (CssSyntax.Number {value, ...}) =>
        Real.isFinite value andalso value >= 0.0
    | _ => isNonNegLengthCv cv

  fun expandFont (decl : CssSyntax.declaration) : CssSyntax.declaration list =
    let
      val imp = #important decl
      val norm = [CssSyntax.Token (CssSyntax.Ident "normal")]
    in
      case parseCssWide (#value decl) of
        SOME _ =>
          let val v = trimWs (#value decl)
          in
            [mkDecl ("font-style", v, imp),
             mkDecl ("font-variant", v, imp),
             mkDecl ("font-weight", v, imp),
             mkDecl ("font-size", v, imp),
             mkDecl ("line-height", v, imp),
             mkDecl ("font-family", v, imp)]
          end
      | NONE =>
          let
            fun usedSlots (stOpt, varOpt, wtOpt, normals) =
              (if Option.isSome stOpt then 1 else 0)
              + (if Option.isSome varOpt then 1 else 0)
              + (if Option.isSome wtOpt then 1 else 0)
              + normals
            fun scanPrefix (cvs, stOpt, varOpt, wtOpt, normals) =
              case dropWs cvs of
                [] => NONE
              | cv :: rest =>
                  if isFontSizeCv cv then
                    SOME (stOpt, varOpt, wtOpt, cv, rest)
                  else if usedSlots (stOpt, varOpt, wtOpt, normals) >= 3 then NONE
                  else
                    (case cv of
                       CssSyntax.Token (CssSyntax.Ident s) =>
                         (case asciiLower s of
                            "normal" => scanPrefix (rest, stOpt, varOpt, wtOpt, normals + 1)
                          | "italic" =>
                              if Option.isSome stOpt then NONE
                              else scanPrefix (rest, SOME [cv], varOpt, wtOpt, normals)
                          | "oblique" =>
                              if Option.isSome stOpt then NONE
                              else scanPrefix (rest, SOME [cv], varOpt, wtOpt, normals)
                          | "small-caps" =>
                              if Option.isSome varOpt then NONE
                              else scanPrefix (rest, stOpt, SOME [cv], wtOpt, normals)
                          | "bold" =>
                              if Option.isSome wtOpt then NONE
                              else scanPrefix (rest, stOpt, varOpt, SOME [cv], normals)
                          | "bolder" =>
                              if Option.isSome wtOpt then NONE
                              else scanPrefix (rest, stOpt, varOpt, SOME [cv], normals)
                          | "lighter" =>
                              if Option.isSome wtOpt then NONE
                              else scanPrefix (rest, stOpt, varOpt, SOME [cv], normals)
                          | _ => NONE)
                     | CssSyntax.Token (CssSyntax.Number {value, ...}) =>
                         if Option.isSome wtOpt orelse not (Real.isFinite value)
                            orelse value < 1.0 orelse value > 1000.0
                         then NONE
                         else scanPrefix (rest, stOpt, varOpt, SOME [cv], normals)
                     | _ => NONE)
          in
            case scanPrefix (#value decl, NONE, NONE, NONE, 0) of
              NONE => [decl]
            | SOME (stOpt, varOpt, wtOpt, sizeCv, afterSize) =>
                let
                  val (lhOpt, familyCvs) =
                    case dropWs afterSize of
                      CssSyntax.Token (CssSyntax.Delim #"/") :: afterSlash =>
                        (case dropWs afterSlash of
                           lhCv :: famRest =>
                             if isLineHeightCv lhCv then (SOME [lhCv], trimWs famRest)
                             else (NONE, [])
                         | [] => (NONE, []))
                    | famRest => (SOME norm, trimWs famRest)
                in
                  case (lhOpt, familyCvs) of
                    (SOME lh, _ :: _) =>
                      [mkDecl ("font-style", Option.getOpt (stOpt, norm), imp),
                       mkDecl ("font-variant", Option.getOpt (varOpt, norm), imp),
                       mkDecl ("font-weight", Option.getOpt (wtOpt, norm), imp),
                       mkDecl ("font-size", [sizeCv], imp),
                       mkDecl ("line-height", lh, imp),
                       mkDecl ("font-family", familyCvs, imp)]
                  | _ => [decl]
                end
          end
    end

  fun expandShorthand (decl : CssSyntax.declaration) : CssSyntax.declaration list =
    if containsVar (#value decl) then [decl]
    else
      let
        val lo = asciiLower (#name decl)
        val imp = #important decl
      in
        case lo of
          "marker" =>
            let val v = trimWs (#value decl)
            in
              if List.null v then [decl]
              else
                [mkDecl ("marker-start", v, imp),
                 mkDecl ("marker-mid", v, imp),
                 mkDecl ("marker-end", v, imp)]
            end
        | "overflow" =>
            (case nonWsItems (#value decl) of
               [v] =>
                 [mkDecl ("overflow-x", [v], imp),
                  mkDecl ("overflow-y", [v], imp)]
             | [vx, vy] =>
                 [mkDecl ("overflow-x", [vx], imp),
                  mkDecl ("overflow-y", [vy], imp)]
             | _ => [decl])
        | "margin" =>
            expandFourSides ("margin-top", "margin-right", "margin-bottom", "margin-left") decl
        | "padding" =>
            expandFourSides ("padding-top", "padding-right", "padding-bottom", "padding-left") decl
        | "border-width" =>
            expandFourSides
              ("border-top-width", "border-right-width", "border-bottom-width", "border-left-width")
              decl
        | "border-style" =>
            expandFourSides
              ("border-top-style", "border-right-style", "border-bottom-style", "border-left-style")
              decl
        | "border-color" =>
            expandFourSides
              ("border-top-color", "border-right-color", "border-bottom-color", "border-left-color")
              decl
        | "border" => expandBorder decl
        | "font" => expandFont decl
        | _ => [decl]
      end
end
