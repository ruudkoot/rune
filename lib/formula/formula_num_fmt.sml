(* Shared ECMA-376 / Excel 4-section `FORMAT_STRING` compiler and formatter
   with exact `IntInf` decimal formatting and Lotus 1900 serial dates.

   Implements: FORMULA_NUM_FMT *)
structure FormulaNumFmt :> FORMULA_NUM_FMT =
struct
  datatype date_system = Date1900 | Date1904

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z2 = IntInf.fromInt 2
  val z10 = IntInf.fromInt 10
  val z86400 = IntInf.fromInt 86400
  val z3600 = IntInf.fromInt 3600
  val z60 = IntInf.fromInt 60

  val maxFormatDigits = 100
  val maxPow10Exp = 600

  val epoch1899Dec30 = CivilDate.fromYmd {year = 1899, month = 12, day = 30}
  val epoch1899Dec31 = CivilDate.fromYmd {year = 1899, month = 12, day = 31}
  val epoch1900Mar01 = CivilDate.fromYmd {year = 1900, month = 3, day = 1}
  val epoch1904Jan01 = CivilDate.fromYmd {year = 1904, month = 1, day = 1}

  fun isLotusLeapBugSerial (sys : date_system) (serial : real) : bool =
    sys = Date1900
    andalso Real.isFinite serial
    andalso Real.>= (serial, 60.0)
    andalso Real.< (serial, 61.0)

  fun serialToDateTime (sys : date_system) (serial : real) : DateTime.plain option =
    if not (Real.isFinite serial) orelse Real.abs serial > 1.0e8 then NONE
    else
      let
        val days = Real.floor serial
        val frac = serial - Real.fromInt days
        val totalSecs = Real.round (frac * 86400.0)
        val (extraDay, secs) = if totalSecs >= 86400 then (1, totalSecs - 86400) else (0, totalSecs)
        val effDays = days + extraDay
        val h = secs div 3600
        val m = (secs mod 3600) div 60
        val s = secs mod 60
        val tod = TimeOfDay.fromHms {hour = h, minute = m, second = s}
      in
        case sys of
          Date1900 =>
            if effDays < 1 orelse effDays = 60 then NONE
            else if effDays < 60 then SOME (DateTime.makePlain (CivilDate.addDays (epoch1899Dec31, effDays), tod))
            else SOME (DateTime.makePlain (CivilDate.addDays (epoch1899Dec30, effDays), tod))
        | Date1904 =>
            if effDays < 0 then NONE
            else SOME (DateTime.makePlain (CivilDate.addDays (epoch1904Jan01, effDays), tod))
      end

  fun dateTimeToSerial (sys : date_system) (pl : DateTime.plain) : real =
    let
      val d = DateTime.plainDate pl
      val tod = DateTime.plainTime pl
      val {hour, minute, second, nanosecond} = TimeOfDay.toHmsNano tod
      val frac = (Real.fromInt (hour * 3600 + minute * 60 + second) + Real.fromInt nanosecond / 1.0e9) / 86400.0
      val dayNum =
        case sys of
          Date1900 =>
            if CivilDate.compare (d, epoch1900Mar01) = LESS then
              CivilDate.diffDays (epoch1899Dec31, d)
            else
              CivilDate.diffDays (epoch1899Dec30, d)
        | Date1904 => CivilDate.diffDays (epoch1904Jan01, d)
    in
      Real.fromInt dayNum + frac
    end

  fun builtinCode (id : int) : string option =
    case id of
      0 => SOME "General"
    | 1 => SOME "0"
    | 2 => SOME "0.00"
    | 3 => SOME "#,##0"
    | 4 => SOME "#,##0.00"
    | 9 => SOME "0%"
    | 10 => SOME "0.00%"
    | 11 => SOME "0.00E+00"
    | 12 => SOME "# ?/?"
    | 13 => SOME "# ??/??"
    | 14 => SOME "mm-dd-yy"
    | 15 => SOME "d-mmm-yy"
    | 16 => SOME "d-mmm"
    | 17 => SOME "mmm-yy"
    | 18 => SOME "h:mm AM/PM"
    | 19 => SOME "h:mm:ss AM/PM"
    | 20 => SOME "h:mm"
    | 21 => SOME "h:mm:ss"
    | 22 => SOME "m/d/yy h:mm"
    | 37 => SOME "#,##0 ;(#,##0)"
    | 38 => SOME "#,##0 ;[Red](#,##0)"
    | 39 => SOME "#,##0.00;(#,##0.00)"
    | 40 => SOME "#,##0.00;[Red](#,##0.00)"
    | 45 => SOME "mm:ss"
    | 46 => SOME "[h]:mm:ss"
    | 47 => SOME "mmss.0"
    | 48 => SOME "##0.0E+0"
    | 49 => SOME "@"
    | _ => NONE

  (* Value represented is (-1)^neg * digits * 10^(-scale); scale may be negative. *)
  type exact_dec = {
    neg : bool,
    digits : IntInf.int,
    scale : int
  }

  datatype cond_op = CondLt | CondLe | CondGt | CondGe | CondEq | CondNe
  type condition = cond_op * exact_dec

  type num_plan = {
    prefix : string,
    suffix : string,
    sawNum : bool,
    hasThousandsComma : bool,
    pctCount : int,
    hasSci : bool,
    sciUpper : bool,
    sciAlwaysPlus : bool,
    expDigits : int,
    sawDot : bool,
    minIntZeros : int,
    intDigitCount : int,
    fracZeroCount : int,
    fracDigitCount : int,
    fracIsHash : bool vector,
    trailCommas : int
  }

  type section = {
    raw : string,
    cond : condition option,
    isDate : bool,
    isGeneral : bool,
    isTextOnly : bool,
    numPlan : num_plan
  }

  type compiled_format = {
    source : string,
    sections : section list
  }

  fun pow10 (k : int) : IntInf.int =
    if k <= 0 then z1 else IntInf.pow (z10, Int.min (k, maxPow10Exp))

  fun normalizeDec (sign : int, mantissa : IntInf.int, scale : int) : exact_dec =
    if IntInf.compare (mantissa, z0) = EQUAL orelse sign = 0 then
      {neg = false, digits = z0, scale = 0}
    else
      let
        val isNeg = (sign < 0) <> (IntInf.< (mantissa, z0))
        val m = IntInf.abs mantissa
      in
        {neg = isNeg, digits = m, scale = scale}
      end

  fun compareDigitStrings (sa : string, sb : string) : order =
    let
      val na = String.size sa
      val nb = String.size sb
      val m = Int.max (na, nb)
      fun lp i =
        if i >= m then EQUAL
        else
          let
            val ca = if i < na then String.sub (sa, i) else #"0"
            val cb = if i < nb then String.sub (sb, i) else #"0"
          in
            case Char.compare (ca, cb) of
              EQUAL => lp (i + 1)
            | ord => ord
          end
    in lp 0 end

  fun compareDec (a : exact_dec, b : exact_dec) : order =
    case (IntInf.compare (#digits a, z0) = EQUAL, IntInf.compare (#digits b, z0) = EQUAL) of
      (true, true) => EQUAL
    | (true, false) => if #neg b then GREATER else LESS
    | (false, true) => if #neg a then LESS else GREATER
    | (false, false) =>
        if #neg a <> #neg b then (if #neg a then LESS else GREATER)
        else
          let
            val sa = IntInf.toString (#digits a)
            val sb = IntInf.toString (#digits b)
            val ea = IntInf.- (IntInf.fromInt (String.size sa - 1), IntInf.fromInt (#scale a))
            val eb = IntInf.- (IntInf.fromInt (String.size sb - 1), IntInf.fromInt (#scale b))
            val magOrd =
              case IntInf.compare (ea, eb) of
                EQUAL => compareDigitStrings (sa, sb)
              | ord => ord
          in
            if #neg a then
              (case magOrd of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
            else magOrd
          end

  fun parseSignedExpClamped (s : string, maxAbs : int) : int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, i0) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun lp (i, acc) =
            if i >= n then
              if i = i0 then NONE
              else SOME (if neg then ~acc else acc)
            else
              let val c = String.sub (s, i)
              in
                if Char.isDigit c then
                  let val d = Char.ord c - Char.ord #"0"
                      val next = if acc >= maxAbs then maxAbs else Int.min (maxAbs, acc * 10 + d)
                  in lp (i + 1, next) end
                else NONE
              end
        in lp (i0, 0) end
    end

  fun parseDecString (raw : string) : exact_dec option =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, i0) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun readDigits (i, acc) =
            if i >= n then (i, acc)
            else
              let val c = String.sub (s, i)
              in
                if Char.isDigit c then
                  readDigits (i + 1, IntInf.+ (IntInf.* (acc, z10), IntInf.fromInt (Char.ord c - Char.ord #"0")))
                else (i, acc)
              end
          val (i1, intDigs) = readDigits (i0, z0)
          val (i2, allDigs, fracLen) =
            if i1 < n andalso String.sub (s, i1) = #"." then
              let
                val (j, d) = readDigits (i1 + 1, intDigs)
              in (j, d, j - (i1 + 1)) end
            else (i1, intDigs, 0)
        in
          if i2 = i0 orelse (i1 = i0 andalso fracLen = 0) then NONE
          else if i2 = n then
            SOME (normalizeDec (if neg then ~1 else 1, allDigs, fracLen))
          else
            let val c = String.sub (s, i2)
            in
              if (c = #"e" orelse c = #"E") andalso i2 + 1 < n then
                case parseSignedExpClamped (String.extract (s, i2 + 1, NONE), 1000000) of
                  SOME e => SOME (normalizeDec (if neg then ~1 else 1, allDigs, fracLen - e))
                | NONE => NONE
              else NONE
            end
        end
    end

  fun realToDec (r : real) : exact_dec =
    let
      val {sign, digits, exp, ...} = Real.toDecimal r
      val k = List.length digits
    in
      if k = 0 then {neg = false, digits = z0, scale = 0}
      else
        let
          val mag = List.foldl (fn (d, acc) => IntInf.+ (IntInf.* (acc, z10), IntInf.fromInt d)) z0 digits
          val p = exp - k
        in
          normalizeDec (if sign then ~1 else 1, mag, ~p)
        end
    end

  fun decToReal (d : exact_dec) : real =
    if IntInf.compare (#digits d, z0) = EQUAL then 0.0
    else
      let
        val sa = IntInf.toString (#digits d)
        val len = String.size sa
        val e0 = IntInf.- (IntInf.fromInt (len - 1), IntInf.fromInt (#scale d))
      in
        if IntInf.> (e0, IntInf.fromInt 310) then
          if #neg d then Real.negInf else Real.posInf
        else if IntInf.< (e0, IntInf.fromInt (~330)) then 0.0
        else
          let
            val k = Int.min (len, 25)
            val prefix = String.substring (sa, 0, k)
            val expInt = IntInf.toInt (IntInf.- (e0, IntInf.fromInt (k - 1)))
            val expStr =
              if expInt = 0 then ""
              else if expInt < 0 then "e~" ^ Int.toString (~expInt)
              else "e" ^ Int.toString expInt
            val s = (if #neg d then "~" else "") ^ prefix ^ expStr
          in
            Option.getOpt (Real.fromString s, 0.0)
          end
      end

  fun splitSections (s : string) : string list =
    let
      val n = String.size s
      fun lp (i, start, inQ, esc, acc) =
        if i >= n then List.rev (String.substring (s, start, n - start) :: acc)
        else if esc then lp (i + 1, start, inQ, false, acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\\" andalso not inQ then lp (i + 1, start, inQ, true, acc)
            else if c = #"\"" then lp (i + 1, start, not inQ, false, acc)
            else if c = #";" andalso not inQ then lp (i + 1, i + 1, false, false, String.substring (s, start, i - start) :: acc)
            else lp (i + 1, start, inQ, false, acc)
          end
    in lp (0, 0, false, false, []) end

  fun stripQuotesAndBrackets (s : string) : string =
    let
      val n = String.size s
      val out = ref ([] : char list)
      fun lp (i, inQ, inB, esc) =
        if i >= n then ()
        else if esc then lp (i + 1, inQ, inB, false)
        else
          let val c = String.sub (s, i)
          in
            if inQ then lp (i + 1, c <> #"\"", false, false)
            else if inB then lp (i + 1, false, c <> #"]", false)
            else if c = #"\\" then lp (i + 1, false, false, true)
            else if c = #"\"" then lp (i + 1, true, false, false)
            else if c = #"[" then lp (i + 1, false, true, false)
            else if (c = #"_" orelse c = #"*") andalso i + 1 < n then lp (i + 2, false, false, false)
            else (out := c :: !out; lp (i + 1, false, false, false))
          end
      val () = lp (0, false, false, false)
    in String.implode (List.rev (!out)) end

  fun hasElapsedBracket (s : string) : bool =
    let
      val n = String.size s
      fun lp (i, inQ, esc) =
        if i >= n then false
        else if esc then lp (i + 1, inQ, false)
        else
          let val c = String.sub (s, i)
          in
            if inQ then lp (i + 1, c <> #"\"", false)
            else if c = #"\\" then lp (i + 1, false, true)
            else if c = #"\"" then lp (i + 1, true, false)
            else if c = #"[" then
              let
                fun findB j = if j >= n then n else if String.sub (s, j) = #"]" then j else findB (j + 1)
                val b = findB (i + 1)
                val inner = Ascii.toLower (String.substring (s, i + 1, b - i - 1))
              in
                if inner = "h" orelse inner = "hh" orelse inner = "m"
                   orelse inner = "mm" orelse inner = "s" orelse inner = "ss" then true
                else lp (b + 1, false, false)
              end
            else lp (i + 1, false, false)
          end
    in lp (0, false, false) end

  fun isDateFormat (code : string) : bool =
    let
      val firstSec = case splitSections code of x :: _ => x | [] => code
      val low = Ascii.toLower (stripQuotesAndBrackets firstSec)
    in
      hasElapsedBracket firstSec
      orelse (CharVector.exists (fn c => c = #"y" orelse c = #"d" orelse c = #"h" orelse c = #"s" orelse c = #"m") low
              andalso not (String.isSubstring "general" low)
              andalso not (CharVector.exists (fn c => c = #"#" orelse c = #"e") low))
    end

  fun parseCondBracket (inner : string) : condition option =
    let
      fun tryP (pref, opK) =
        if String.isPrefix pref inner then
          Option.map (fn v => (opK, v)) (parseDecString (String.extract (inner, String.size pref, NONE)))
        else NONE
    in
      case tryP ("<=", CondLe) of SOME r => SOME r | NONE =>
      case tryP (">=", CondGe) of SOME r => SOME r | NONE =>
      case tryP ("<>", CondNe) of SOME r => SOME r | NONE =>
      case tryP ("<", CondLt)  of SOME r => SOME r | NONE =>
      case tryP (">", CondGt)  of SOME r => SOME r | NONE =>
      tryP ("=", CondEq)
    end

  fun extractCondition (sec : string) : condition option =
    let
      val n = String.size sec
      fun scan (i, inQ, esc) =
        if i >= n then NONE
        else if esc then scan (i + 1, inQ, false)
        else
          let val c = String.sub (sec, i)
          in
            if inQ then scan (i + 1, c <> #"\"", false)
            else if c = #"\\" then scan (i + 1, false, true)
            else if c = #"\"" then scan (i + 1, true, false)
            else if c = #"[" then
              let
                fun findEnd j = if j >= n then n else if String.sub (sec, j) = #"]" then j else findEnd (j + 1)
                val e = findEnd (i + 1)
                val inner = String.substring (sec, i + 1, e - i - 1)
              in
                case parseCondBracket inner of
                  SOME cond => SOME cond
                | NONE => scan (e + 1, false, false)
              end
            else scan (i + 1, false, false)
          end
    in scan (0, false, false) end

  fun compileNumPlan (secStr : string) : num_plan =
    let
      val n = String.size secStr
      val prefixRev = ref ([] : string list)
      val suffixRev = ref ([] : string list)
      val sawNum = ref false
      val hasThousandsComma = ref false
      val pctCount = ref 0
      val hasSci = ref false
      val sciUpper = ref true
      val sciAlwaysPlus = ref true
      val expDigits = ref 0
      val sawDot = ref false
      val minIntZeros = ref 0
      val intDigitCount = ref 0
      val fracZeroCount = ref 0
      val fracDigitCount = ref 0
      val fracIsHashRev = ref ([] : bool list)
      val trailCommas = ref 0

      fun pushLit s = if !sawNum then suffixRev := s :: !suffixRev else prefixRev := s :: !prefixRev

      fun lp i =
        if i >= n then ()
        else
          let val c = String.sub (secStr, i)
          in
            if c = #"\\" andalso i + 1 < n then (pushLit (String.str (String.sub (secStr, i + 1))); lp (i + 2))
            else if c = #"\"" then
              let fun findQ j = if j >= n then j else if String.sub (secStr, j) = #"\"" then j else findQ (j + 1)
                  val q = findQ (i + 1)
              in pushLit (String.substring (secStr, i + 1, q - i - 1)); lp (q + 1) end
            else if c = #"[" then
              let fun findB j = if j >= n then j else if String.sub (secStr, j) = #"]" then j else findB (j + 1)
                  val b = findB (i + 1)
                  val inner = String.substring (secStr, i + 1, b - i - 1)
              in
                if String.size inner >= 2 andalso String.sub (inner, 0) = #"$" then
                  let
                    val sym =
                      case String.fields (fn x => x = #"-") (String.extract (inner, 1, NONE)) of
                        x :: _ => x | [] => ""
                  in if size sym > 0 then pushLit sym else () end
                else ();
                lp (b + 1)
              end
            else if c = #"_" andalso i + 1 < n then (pushLit " "; lp (i + 2))
            else if c = #"*" andalso i + 1 < n then lp (i + 2)
            else if c = #"0" orelse c = #"#" orelse c = #"?" then
              (sawNum := true;
               if !sawDot then
                 (if !fracDigitCount < maxFormatDigits then
                    (fracDigitCount := !fracDigitCount + 1;
                     fracIsHashRev := (c = #"#") :: !fracIsHashRev;
                     if c = #"0" orelse c = #"?" then fracZeroCount := !fracZeroCount + 1 else ())
                  else ())
               else
                 (if !trailCommas > 0 then (hasThousandsComma := true; trailCommas := 0) else ();
                  if !intDigitCount < maxFormatDigits then
                    (intDigitCount := !intDigitCount + 1;
                     if c = #"0" then minIntZeros := !minIntZeros + 1 else ())
                  else ());
               lp (i + 1))
            else if c = #"." then (sawNum := true; sawDot := true; lp (i + 1))
            else if c = #"," then
              (if !sawNum andalso not (!sawDot) then
                 (if !trailCommas < maxFormatDigits then trailCommas := !trailCommas + 1 else ())
               else pushLit ",";
               lp (i + 1))
            else if c = #"%" then
              (if !pctCount < maxFormatDigits then pctCount := !pctCount + 1 else ();
               pushLit "%";
               lp (i + 1))
            else if (c = #"E" orelse c = #"e") andalso i + 1 < n
                    andalso (String.sub (secStr, i + 1) = #"+" orelse String.sub (secStr, i + 1) = #"-") then
              let
                fun countExp (j, cnt) =
                  if j < n andalso (let val ch = String.sub (secStr, j) in ch = #"0" orelse ch = #"#" orelse ch = #"?" end)
                  then countExp (j + 1, cnt + 1)
                  else (j, cnt)
                val (nextI, dcnt) = countExp (i + 2, 0)
              in
                hasSci := true;
                sciUpper := (c = #"E");
                sciAlwaysPlus := (String.sub (secStr, i + 1) = #"+");
                expDigits := Int.min (20, Int.max (1, dcnt));
                lp nextI
              end
            else (pushLit (String.str c); lp (i + 1))
          end
      val () = lp 0
    in
      {
        prefix = String.concat (List.rev (!prefixRev)),
        suffix = String.concat (List.rev (!suffixRev)),
        sawNum = !sawNum,
        hasThousandsComma = !hasThousandsComma,
        pctCount = !pctCount,
        hasSci = !hasSci,
        sciUpper = !sciUpper,
        sciAlwaysPlus = !sciAlwaysPlus,
        expDigits = !expDigits,
        sawDot = !sawDot,
        minIntZeros = !minIntZeros,
        intDigitCount = !intDigitCount,
        fracZeroCount = !fracZeroCount,
        fracDigitCount = !fracDigitCount,
        fracIsHash = Vector.fromList (List.rev (!fracIsHashRev)),
        trailCommas = !trailCommas
      }
    end

  fun compileSection (isSingleEmpty : bool) (s : string) : section =
    let
      val trimmed = Ascii.trim s
      val low = Ascii.toLower trimmed
    in
      {
        raw = s,
        cond = extractCondition s,
        isDate = isDateFormat s,
        isGeneral = low = "general" orelse (isSingleEmpty andalso low = ""),
        isTextOnly = CharVector.exists (fn c => c = #"@") (stripQuotesAndBrackets s),
        numPlan = compileNumPlan s
      }
    end

  fun compile (code : string) : compiled_format =
    let
      val rawSecs = splitSections code
      val isSingle = List.length rawSecs <= 1
    in
      {source = code, sections = List.map (compileSection isSingle) rawSecs}
    end

  fun checkCond ((opK, rhs) : condition, v : exact_dec) : bool =
    let val ord = compareDec (v, rhs)
    in
      case opK of
        CondLt => ord = LESS
      | CondLe => ord <> GREATER
      | CondGt => ord = GREATER
      | CondGe => ord <> LESS
      | CondEq => ord = EQUAL
      | CondNe => ord <> EQUAL
    end

  fun fmtAsciiReal (r : real) : string =
    let val r0 = if Real.isFinite r andalso Real.== (r, 0.0) then 0.0 else r
    in String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 12)) r0) end

  fun fmtSciFallback (neg : bool, sa : string, e0 : IntInf.int) : string =
    let
      val signStr = if neg then "-" else ""
      val lead = String.substring (sa, 0, 1)
      val rest0 = String.extract (sa, 1, NONE)
      val maxMant = Int.min (String.size rest0, 14)
      val rest1 = String.substring (rest0, 0, maxMant)
      fun trimEnd i =
        if i <= 0 then 0
        else if String.sub (rest1, i - 1) = #"0" then trimEnd (i - 1)
        else i
      val keep = trimEnd (String.size rest1)
      val mant = if keep = 0 then lead else lead ^ "." ^ String.substring (rest1, 0, keep)
      val expSign = if IntInf.< (e0, z0) then "-" else "+"
      val expDigs = IntInf.toString (IntInf.abs e0)
    in
      signStr ^ mant ^ "E" ^ expSign ^ expDigs
    end

  fun fmtGeneralDec (d : exact_dec) : string =
    if IntInf.compare (#digits d, z0) = EQUAL then "0"
    else
      let
        val signStr = if #neg d then "-" else ""
        val sa = IntInf.toString (#digits d)
        val len = String.size sa
        val sc = #scale d
        val e0 = IntInf.- (IntInf.fromInt (len - 1), IntInf.fromInt sc)
      in
        if sc = 0 then signStr ^ sa
        else if sc < 0 then
          let val zeros = ~sc
          in
            if zeros <= 300 then signStr ^ sa ^ CharVector.tabulate (zeros, fn _ => #"0")
            else fmtSciFallback (#neg d, sa, e0)
          end
        else if sc < len then
          let
            val ipStr = String.substring (sa, 0, len - sc)
            val fpRaw = String.substring (sa, len - sc, sc)
            fun trimRight j =
              if j <= 0 then 0
              else if String.sub (fpRaw, j - 1) = #"0" then trimRight (j - 1)
              else j
            val keep = trimRight sc
          in
            if keep = 0 then signStr ^ ipStr
            else signStr ^ ipStr ^ "." ^ String.substring (fpRaw, 0, keep)
          end
        else if sc <= 300 then
          let
            val padZeros = CharVector.tabulate (sc - len, fn _ => #"0")
            val fpRaw = padZeros ^ sa
            fun trimRight j =
              if j <= 0 then 0
              else if String.sub (fpRaw, j - 1) = #"0" then trimRight (j - 1)
              else j
            val keep = trimRight (String.size fpRaw)
          in
            if keep = 0 then "0"
            else signStr ^ "0." ^ String.substring (fpRaw, 0, keep)
          end
        else fmtSciFallback (#neg d, sa, e0)
      end

  fun addThousands (digits : string) : string =
    let
      val n = String.size digits
      fun lp (i, acc) =
        if i < 0 then String.implode acc
        else
          let
            val fromRight = n - 1 - i
            val acc' = if fromRight > 0 andalso fromRight mod 3 = 0 then #"," :: acc else acc
          in lp (i - 1, String.sub (digits, i) :: acc') end
    in lp (n - 1, []) end

  val monthAbbr = Vector.fromList ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
  val monthWide = Vector.fromList ["January","February","March","April","May","June","July","August","September","October","November","December"]
  val dowAbbr = Vector.fromList ["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]
  val dowWide = Vector.fromList ["Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday"]

  fun pad2 n = if n < 10 then "0" ^ Int.toString n else Int.toString n
  fun pad4 n = StringCvt.padLeft #"0" 4 (Int.toString n)

  fun detectFracSecDigits (secStr : string) : int =
    let
      val n = String.size secStr
      fun countZeros (j, acc) =
        if j < n andalso String.sub (secStr, j) = #"0" then countZeros (j + 1, acc + 1) else acc
      fun lp (i, inQ, esc, best) =
        if i >= n then Int.min (3, best)
        else if esc then lp (i + 1, inQ, false, best)
        else
          let val c = String.sub (secStr, i)
          in
            if inQ then lp (i + 1, c <> #"\"", false, best)
            else if c = #"\\" then lp (i + 1, false, true, best)
            else if c = #"\"" then lp (i + 1, true, false, best)
            else if c = #"[" then
              let fun fb j = if j >= n then n else if String.sub (secStr, j) = #"]" then j else fb (j + 1)
              in lp (fb (i + 1) + 1, false, false, best) end
            else if c = #"." then
              let val z = countZeros (i + 1, 0)
              in lp (i + 1 + z, false, false, Int.max (best, z)) end
            else lp (i + 1, false, false, best)
          end
    in lp (0, false, false, 0) end

  fun formatDateSection (dateSystem : date_system, secStr : string, v : real) : string =
    let
      val isElapsed = hasElapsedBracket secStr
    in
      if not (Real.isFinite v) orelse Real.abs v > 1.0e8 then "###"
      else if v < 0.0 andalso not isElapsed then "###"
      else
        let
          val isNegElapsed = v < 0.0
          val vAbs = if isNegElapsed then ~v else v
          val fracDigits = detectFracSecDigits secStr
          val subScale =
            case fracDigits of
              0 => 1
            | 1 => 10
            | 2 => 100
            | _ => 1000
          val dayUnits = 86400 * subScale
          val days0 = Real.floor vAbs
          val frac0 = vAbs - Real.fromInt days0
          val scaledSecs0 = Real.round (frac0 * Real.fromInt dayUnits)
          val (extraDay, remUnits) =
            if scaledSecs0 >= dayUnits then (1, scaledSecs0 - dayUnits)
            else if scaledSecs0 < 0 then (0, 0)
            else (0, scaledSecs0)
          val effDays = days0 + extraDay
          val daySecs = remUnits div subScale
          val subSec = remUnits mod subScale
          val hour = daySecs div 3600
          val minute = (daySecs mod 3600) div 60
          val second = daySecs mod 60
          val totalWholeSecs = IntInf.+ (IntInf.* (IntInf.fromInt effDays, z86400), IntInf.fromInt daySecs)

          val (year, month, day, dowIdx) =
            case dateSystem of
              Date1900 =>
                if effDays = 0 then (1900, 1, 0, 6)
                else if effDays = 60 then (1900, 2, 29, 2)
                else
                  let
                    val d =
                      if effDays < 60 then CivilDate.addDays (epoch1899Dec31, effDays)
                      else CivilDate.addDays (epoch1899Dec30, effDays)
                    val {year, month, day} = CivilDate.toYmd d
                    val wd = CivilDate.weekdayToIso (CivilDate.weekday d) - 1
                  in (year, month, day, wd) end
            | Date1904 =>
                let
                  val d = CivilDate.addDays (epoch1904Jan01, effDays)
                  val {year, month, day} = CivilDate.toYmd d
                  val wd = CivilDate.weekdayToIso (CivilDate.weekday d) - 1
                in (year, month, day, wd) end

          val strippedLow = Ascii.toLower (stripQuotesAndBrackets secStr)
          val hasAmPm =
            String.isSubstring "am/pm" strippedLow orelse String.isSubstring "a/p" strippedLow
          val dispHour =
            if not hasAmPm then hour
            else if hour = 0 then 12
            else if hour > 12 then hour - 12
            else hour

          val n = String.size secStr
          val outRev = ref ([] : string list)
          val sawHour = ref false
          val sawSec = ref false

          fun countRun (i, c) =
            let val cl = Char.toLower c
                fun lp j = if j < n andalso Char.toLower (String.sub (secStr, j)) = cl then lp (j + 1) else j - i
            in lp i end

          fun nextIsSec startI =
            let
              fun lp (j, inQ, esc) =
                if j >= n then false
                else if esc then lp (j + 1, inQ, false)
                else
                  let val c = String.sub (secStr, j)
                  in
                    if inQ then lp (j + 1, c <> #"\"", false)
                    else if c = #"\\" then lp (j + 1, false, true)
                    else if c = #"\"" then lp (j + 1, true, false)
                    else if c = #"[" then
                      let fun fb k = if k >= n then n else if String.sub (secStr, k) = #"]" then k else fb (k + 1)
                          val b = fb (j + 1)
                          val inner = Ascii.toLower (String.substring (secStr, j + 1, b - j - 1))
                      in
                        if inner = "s" orelse inner = "ss" then true
                        else lp (b + 1, false, false)
                      end
                    else
                      case Char.toLower c of
                        #"s" => true
                      | #"y" => false
                      | #"d" => false
                      | #"h" => false
                      | _ => lp (j + 1, false, false)
                  end
            in lp (startI, false, false) end

          fun fmtElapsed (q : IntInf.int, minW : int) : string =
            StringCvt.padLeft #"0" minW (IntInf.toString q)

          fun lp i =
            if i >= n then ()
            else
              let val c = String.sub (secStr, i)
              in
                if c = #"\\" andalso i + 1 < n then
                  (outRev := String.str (String.sub (secStr, i + 1)) :: !outRev; lp (i + 2))
                else if c = #"\"" then
                  let
                    fun findQ j = if j >= n then j else if String.sub (secStr, j) = #"\"" then j else findQ (j + 1)
                    val q = findQ (i + 1)
                  in outRev := String.substring (secStr, i + 1, q - i - 1) :: !outRev; lp (q + 1) end
                else if c = #"[" then
                  let
                    fun findB j = if j >= n then j else if String.sub (secStr, j) = #"]" then j else findB (j + 1)
                    val b = findB (i + 1)
                    val inner = Ascii.toLower (String.substring (secStr, i + 1, b - i - 1))
                  in
                    if inner = "h" orelse inner = "hh" then
                      (sawHour := true; sawSec := false;
                       outRev := fmtElapsed (IntInf.quot (totalWholeSecs, z3600), String.size inner) :: !outRev)
                    else if inner = "m" orelse inner = "mm" then
                      (sawSec := false;
                       outRev := fmtElapsed (IntInf.quot (totalWholeSecs, z60), String.size inner) :: !outRev)
                    else if inner = "s" orelse inner = "ss" then
                      (sawSec := true;
                       outRev := fmtElapsed (totalWholeSecs, String.size inner) :: !outRev)
                    else ();
                    lp (b + 1)
                  end
                else if c = #"_" andalso i + 1 < n then (outRev := " " :: !outRev; lp (i + 2))
                else if c = #"*" andalso i + 1 < n then lp (i + 2)
                else if c = #"." andalso !sawSec andalso i + 1 < n andalso String.sub (secStr, i + 1) = #"0" then
                  let
                    fun countZ j = if j < n andalso String.sub (secStr, j) = #"0" then countZ (j + 1) else j - (i + 1)
                    val k = countZ (i + 1)
                    val shownK = Int.min (3, k)
                    val rawSub = StringCvt.padLeft #"0" fracDigits (Int.toString subSec)
                    val fracOut =
                      if shownK <= String.size rawSub then String.substring (rawSub, 0, shownK)
                      else rawSub ^ CharVector.tabulate (shownK - String.size rawSub, fn _ => #"0")
                    val extraZeros = if k > shownK then CharVector.tabulate (k - shownK, fn _ => #"0") else ""
                  in
                    sawSec := false;
                    outRev := ("." ^ fracOut ^ extraZeros) :: !outRev;
                    lp (i + 1 + k)
                  end
                else if i + 5 <= n andalso Ascii.toLower (String.substring (secStr, i, 5)) = "am/pm" then
                  (sawSec := false; outRev := (if hour < 12 then "AM" else "PM") :: !outRev; lp (i + 5))
                else if i + 3 <= n andalso Ascii.toLower (String.substring (secStr, i, 3)) = "a/p" then
                  (sawSec := false; outRev := (if hour < 12 then "A" else "P") :: !outRev; lp (i + 3))
                else
                  case Char.toLower c of
                    #"y" =>
                      let val k = countRun (i, c)
                      in sawSec := false; outRev := (if k <= 2 then pad2 (year mod 100) else pad4 year) :: !outRev; lp (i + k) end
                  | #"d" =>
                      let val k = countRun (i, c)
                      in
                        sawSec := false;
                        outRev := (case k of
                          1 => Int.toString day
                        | 2 => pad2 day
                        | 3 => Vector.sub (dowAbbr, dowIdx)
                        | _ => Vector.sub (dowWide, dowIdx)) :: !outRev;
                        lp (i + k)
                      end
                  | #"h" =>
                      let val k = countRun (i, c)
                      in sawHour := true; sawSec := false;
                         outRev := (if k >= 2 then pad2 dispHour else Int.toString dispHour) :: !outRev;
                         lp (i + k) end
                  | #"s" =>
                      let val k = countRun (i, c)
                      in sawSec := true;
                         outRev := (if k >= 2 then pad2 second else Int.toString second) :: !outRev;
                         lp (i + k) end
                  | #"m" =>
                      let val k = countRun (i, c)
                          val isMin = !sawHour orelse nextIsSec (i + k)
                      in
                        sawSec := false;
                        if isMin then
                          (sawHour := false; outRev := (if k >= 2 then pad2 minute else Int.toString minute) :: !outRev)
                        else
                          outRev := (case k of
                            1 => Int.toString month
                          | 2 => pad2 month
                          | 3 => Vector.sub (monthAbbr, month - 1)
                          | _ => Vector.sub (monthWide, month - 1)) :: !outRev;
                        lp (i + k)
                      end
                  | _ => (sawSec := false; outRev := String.str c :: !outRev; lp (i + 1))
              end
          val () = lp 0
          val body = String.concat (List.rev (!outRev))
        in
          if isNegElapsed then "-" ^ body else body
        end
    end

  fun roundScaledDecInf (digits : IntInf.int, scale : IntInf.int, fracPlaces : int) : IntInf.int =
    if IntInf.compare (digits, z0) = EQUAL then z0
    else
      let
        val shift = IntInf.- (scale, IntInf.fromInt fracPlaces)
      in
        if IntInf.compare (shift, z0) = EQUAL then digits
        else if IntInf.> (shift, z0) then
          let
            val nd = IntInf.fromInt (String.size (IntInf.toString digits))
          in
            if IntInf.> (shift, IntInf.+ (nd, z1)) then z0
            else
              let
                val k = IntInf.toInt shift
                val d = IntInf.pow (z10, k)
                val (q, rem) = IntInf.quotRem (digits, d)
              in
                if IntInf.>= (IntInf.* (rem, z2), d) then IntInf.+ (q, z1) else q
              end
          end
        else
          let val k = IntInf.toInt (IntInf.~ shift)
          in IntInf.* (digits, pow10 k) end
      end

  fun floorLog10DecInf (digits : IntInf.int, scale : IntInf.int) : IntInf.int =
    IntInf.- (IntInf.fromInt (String.size (IntInf.toString digits) - 1), scale)

  fun formatFracDigits (fracPart : IntInf.int, plan : num_plan) : string =
    let
      val ft = #fracDigitCount plan
    in
      if ft = 0 then ""
      else
        let
          val raw = StringCvt.padLeft #"0" ft (IntInf.toString fracPart)
          val hashVec = #fracIsHash plan
          fun lastKeep idx =
            if idx < 0 then ~1
            else if Vector.sub (hashVec, idx) andalso String.sub (raw, idx) = #"0" then
              lastKeep (idx - 1)
            else idx
          val keepEnd = lastKeep (ft - 1)
        in
          if keepEnd < 0 then ""
          else String.substring (raw, 0, keepEnd + 1)
        end
    end

  fun formatNumericDec (plan : num_plan, dec : exact_dec, showMinus : bool) : string =
    let
      val digits = #digits dec
      val effScale = IntInf.+ (IntInf.fromInt (#scale dec),
                               IntInf.fromInt (3 * #trailCommas plan - 2 * #pctCount plan))
      val isZ = IntInf.compare (digits, z0) = EQUAL
      val (isRoundedZero, body) =
        if not (#sawNum plan) then (false, "")
        else if #hasSci plan then
          let
            val intGroup = if #intDigitCount plan > 1 then #intDigitCount plan else 1
            val intGroupInf = IntInf.fromInt intGroup
            val (eAdj, mScale) =
              if isZ then (z0, z0)
              else
                let
                  val e0 = floorLog10DecInf (digits, effScale)
                  val adj = if intGroup = 1 then e0 else IntInf.- (e0, IntInf.mod (e0, intGroupInf))
                in (adj, IntInf.+ (effScale, adj)) end
            val rounded0 = roundScaledDecInf (digits, mScale, #fracDigitCount plan)
            val tenPow = pow10 (#fracDigitCount plan)
            val overflowLimit = IntInf.* (pow10 intGroup, tenPow)
            val (finalRounded, finalE) =
              if not isZ andalso IntInf.>= (rounded0, overflowLimit) then
                (roundScaledDecInf (digits, IntInf.+ (mScale, intGroupInf), #fracDigitCount plan),
                 IntInf.+ (eAdj, intGroupInf))
              else (rounded0, eAdj)
            val (ip, fp) = IntInf.quotRem (finalRounded, tenPow)
            val ipStr0 = if IntInf.compare (ip, z0) = EQUAL then "" else IntInf.toString ip
            val ipStr =
              if String.size ipStr0 < #minIntZeros plan then
                StringCvt.padLeft #"0" (#minIntZeros plan) ipStr0
              else if ipStr0 = "" andalso #minIntZeros plan = 0 andalso #fracDigitCount plan = 0 then "0"
              else ipStr0
            val fpStr = formatFracDigits (fp, plan)
            val mantStr =
              if #sawDot plan andalso fpStr <> "" then ipStr ^ "." ^ fpStr
              else ipStr
            val expChar = if #sciUpper plan then "E" else "e"
            val expSign = if IntInf.< (finalE, z0) then "-" else if #sciAlwaysPlus plan then "+" else ""
            val expStr = StringCvt.padLeft #"0" (#expDigits plan) (IntInf.toString (IntInf.abs finalE))
          in
            (IntInf.compare (finalRounded, z0) = EQUAL, mantStr ^ expChar ^ expSign ^ expStr)
          end
        else if not isZ andalso IntInf.< (effScale, IntInf.fromInt (~(maxPow10Exp - maxFormatDigits))) then
          let
            val sa = IntInf.toString digits
            val e0 = floorLog10DecInf (digits, effScale)
          in
            (false, fmtSciFallback (false, sa, e0))
          end
        else
          let
            val rounded = roundScaledDecInf (digits, effScale, #fracDigitCount plan)
            val tenPow = pow10 (#fracDigitCount plan)
            val (ip, fp) = IntInf.quotRem (rounded, tenPow)
            val ipStr0 = if IntInf.compare (ip, z0) = EQUAL then "" else IntInf.toString ip
            val ipStr1 =
              if String.size ipStr0 < #minIntZeros plan then
                StringCvt.padLeft #"0" (#minIntZeros plan) ipStr0
              else ipStr0
            val ipStr2 =
              if #hasThousandsComma plan andalso ipStr1 <> "" then
                addThousands ipStr1
              else ipStr1
            val fpStr = formatFracDigits (fp, plan)
            val full =
              if #sawDot plan andalso fpStr <> "" then ipStr2 ^ "." ^ fpStr
              else ipStr2
          in
            (IntInf.compare (rounded, z0) = EQUAL, full)
          end
      val signStr = if showMinus andalso #neg dec andalso not isRoundedZero then "-" else ""
    in
      signStr ^ #prefix plan ^ body ^ #suffix plan
    end

  val generalSection : section = compileSection true "General"

  fun isPureTextSection (s : section) : bool =
    #isTextOnly s andalso not (#sawNum (#numPlan s)) andalso not (#isDate s) andalso not (isSome (#cond s))

  fun selectSection (sections : section list, dec : exact_dec) : section * bool =
    case sections of
      [] => (generalSection, true)
    | [s0] => (s0, true)
    | [s0, s1] =>
        (case (#cond s0, #cond s1) of
           (SOME c0, _) =>
             if checkCond (c0, dec) then (s0, false)
             else
               (case #cond s1 of
                  SOME c1 => if checkCond (c1, dec) then (s1, false) else (generalSection, true)
                | NONE => (s1, true))
         | (NONE, SOME c1) =>
             if checkCond (c1, dec) then (s1, false) else (s0, true)
         | (NONE, NONE) =>
             if isPureTextSection s1 then (s0, true)
             else if #neg dec then (s1, false)
             else (s0, false))
    | s0 :: s1 :: rest =>
        (case (#cond s0, #cond s1) of
           (SOME c0, _) =>
             if checkCond (c0, dec) then (s0, false)
             else
               (case #cond s1 of
                  SOME c1 =>
                    if checkCond (c1, dec) then (s1, false)
                    else
                      (case rest of
                         s2 :: _ => if isPureTextSection s2 then (generalSection, true) else (s2, true)
                       | [] => (generalSection, true))
                | NONE => (s1, true))
         | (NONE, SOME c1) =>
             if checkCond (c1, dec) then (s1, false)
             else (s0, true)
         | (NONE, NONE) =>
             let val isZero = IntInf.compare (#digits dec, z0) = EQUAL
             in
               if not (#neg dec) andalso not isZero then (s0, false)
               else if #neg dec then (s1, false)
               else (case rest of s2 :: _ => (s2, false) | [] => (s0, false))
             end)

  fun formatReal {dateSystem} ({sections, ...} : compiled_format) (v : real) : string =
    if not (Real.isFinite v) then fmtAsciiReal v
    else
      let
        val dec = realToDec v
        val (sec, showMinus) = selectSection (sections, dec)
      in
        if #isGeneral sec then
          fmtAsciiReal (if showMinus then v else Real.abs v)
        else if #isDate sec then formatDateSection (dateSystem, #raw sec, v)
        else formatNumericDec (#numPlan sec, dec, showMinus)
      end

  fun formatDecimal {dateSystem} ({sections, ...} : compiled_format) {sign, mantissa, scale} : string =
    let
      val dec = normalizeDec (sign, mantissa, scale)
      val (sec, showMinus) = selectSection (sections, dec)
    in
      if #isGeneral sec then
        fmtGeneralDec (if showMinus then dec else {neg = false, digits = #digits dec, scale = #scale dec})
      else if #isDate sec then formatDateSection (dateSystem, #raw sec, decToReal dec)
      else formatNumericDec (#numPlan sec, dec, showMinus)
    end

  fun formatText ({sections, ...} : compiled_format) (txt : string) : string =
    let
      val textSecOpt =
        case sections of
          _ :: _ :: _ :: s3 :: _ => SOME s3
        | _ => List.find #isTextOnly sections
    in
      case textSecOpt of
        NONE => txt
      | SOME s =>
          let
            val raw = #raw s
            val n = String.size raw
            val outRev = ref ([] : string list)
            fun lp i =
              if i >= n then ()
              else
                let val c = String.sub (raw, i)
                in
                  if c = #"@" then (outRev := txt :: !outRev; lp (i + 1))
                  else if c = #"\"" then
                    let fun fq j = if j >= n then j else if String.sub (raw, j) = #"\"" then j else fq (j + 1)
                        val q = fq (i + 1)
                    in outRev := String.substring (raw, i + 1, q - i - 1) :: !outRev; lp (q + 1) end
                  else if c = #"\\" andalso i + 1 < n then (outRev := String.str (String.sub (raw, i + 1)) :: !outRev; lp (i + 2))
                  else if c = #"_" andalso i + 1 < n then (outRev := " " :: !outRev; lp (i + 2))
                  else if c = #"*" andalso i + 1 < n then lp (i + 2)
                  else if c = #"[" then
                    let fun fb j = if j >= n then j else if String.sub (raw, j) = #"]" then j else fb (j + 1)
                    in lp (fb (i + 1) + 1) end
                  else (outRev := String.str c :: !outRev; lp (i + 1))
                end
            val () = lp 0
          in String.concat (List.rev (!outRev)) end
    end
end
