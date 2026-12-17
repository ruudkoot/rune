(* SpreadsheetML Excel date serials (1900 incl. Lotus 1900-02-29 bug, 1904)
   and 4-section custom number-format compiler/formatter
   (docs/plans/lib/ooxml.md, M7).

   Implements: OOXML_NUM_FMT *)
structure OoxmlNumFmt :> OOXML_NUM_FMT =
struct
  datatype date_system = Date1900 | Date1904

  val epoch1899Dec30 = CivilDate.fromYmd {year = 1899, month = 12, day = 30}
  val epoch1899Dec31 = CivilDate.fromYmd {year = 1899, month = 12, day = 31}
  val epoch1900Mar01 = CivilDate.fromYmd {year = 1900, month = 3, day = 1}
  val epoch1904Jan01 = CivilDate.fromYmd {year = 1904, month = 1, day = 1}

  fun isLotusLeapBugSerial (sys : date_system) (serial : real) : bool =
    sys = Date1900 andalso Real.isFinite serial andalso Real.floor serial = 60

  fun serialToDateTime (sys : date_system) (serial : real) : DateTime.plain option =
    if not (Real.isFinite serial) then NONE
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

  datatype cond_op = CondLt | CondLe | CondGt | CondGe | CondEq | CondNe
  type condition = cond_op * real

  type section = {
    raw : string,
    cond : condition option,
    isDate : bool,
    isGeneral : bool,
    isTextOnly : bool
  }

  type compiled_format = {
    source : string,
    sections : section list
  }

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
            else if c = #"_" orelse c = #"*" then lp (i + 2, false, false, false)
            else (out := c :: !out; lp (i + 1, false, false, false))
          end
      val () = lp (0, 0 = 1, 0 = 1, 0 = 1)
    in String.implode (List.rev (!out)) end

  fun isDateFormat (code : string) : bool =
    let
      val firstSec = case splitSections code of x :: _ => x | [] => code
      val low = Ascii.toLower (stripQuotesAndBrackets firstSec)
      val hasElapsed =
        String.isSubstring "[h]" (Ascii.toLower firstSec)
        orelse String.isSubstring "[m]" (Ascii.toLower firstSec)
        orelse String.isSubstring "[s]" (Ascii.toLower firstSec)
    in
      hasElapsed
      orelse CharVector.exists (fn c => c = #"y" orelse c = #"d" orelse c = #"h" orelse c = #"s" orelse c = #"m") low
             andalso not (String.isSubstring "general" low)
             andalso not (CharVector.exists (fn c => c = #"#" orelse c = #"e") low)
    end

  fun parseCondBracket (inner : string) : condition option =
    let
      fun parseR s = Real.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim s))
      fun tryP (pref, opK) =
        if String.isPrefix pref inner then
          Option.map (fn v => (opK, v)) (parseR (String.extract (inner, String.size pref, NONE)))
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
      fun scan i =
        if i >= n then NONE
        else if String.sub (sec, i) = #"[" then
          let
            fun findEnd j = if j >= n then n else if String.sub (sec, j) = #"]" then j else findEnd (j + 1)
            val e = findEnd (i + 1)
            val inner = String.substring (sec, i + 1, e - i - 1)
          in
            case parseCondBracket inner of
              SOME c => SOME c
            | NONE => scan (e + 1)
          end
        else scan (i + 1)
    in scan 0 end

  fun compile (code : string) : compiled_format =
    let
      val rawSecs = splitSections code
      val secs =
        List.map
          (fn s =>
            let
              val trimmed = Ascii.trim s
              val low = Ascii.toLower trimmed
            in
              {
                raw = s,
                cond = extractCondition s,
                isDate = isDateFormat s,
                isGeneral = low = "" orelse low = "general",
                isTextOnly = CharVector.exists (fn c => c = #"@") (stripQuotesAndBrackets s)
              }
            end)
          rawSecs
    in
      {source = code, sections = secs}
    end

  fun checkCond ((opK, rhs) : condition, v : real) : bool =
    case opK of
      CondLt => v < rhs
    | CondLe => v <= rhs
    | CondGt => v > rhs
    | CondGe => v >= rhs
    | CondEq => Real.== (v, rhs)
    | CondNe => not (Real.== (v, rhs))

  fun fmtAsciiReal (r : real) : string =
    let
      val s = String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 12)) r)
    in s end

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

  fun formatDateSection (dateSystem : date_system, secStr : string, v : real) : string =
    let
      val hasAmPm =
        String.isSubstring "am/pm" (Ascii.toLower secStr) orelse String.isSubstring "a/p" (Ascii.toLower secStr)
      val (year, month, day, dowIdx, hour, minute, second) =
        if isLotusLeapBugSerial dateSystem v then
          let
            val frac = v - 60.0
            val secs = Real.round (frac * 86400.0)
          in (1900, 2, 29, 2, secs div 3600, (secs mod 3600) div 60, secs mod 60) end
        else
          case serialToDateTime dateSystem v of
            NONE => (1900, 1, 1, 0, 0, 0, 0)
          | SOME pl =>
              let
                val d = DateTime.plainDate pl
                val {year, month, day} = CivilDate.toYmd d
                val {hour, minute, second, ...} = TimeOfDay.toHmsNano (DateTime.plainTime pl)
                val wd = CivilDate.weekdayToIso (CivilDate.weekday d) - 1
              in (year, month, day, wd, hour, minute, second) end
      val dispHour =
        if not hasAmPm then hour
        else if hour = 0 then 12
        else if hour > 12 then hour - 12
        else hour
      val n = String.size secStr
      val outRev = ref ([] : string list)
      val sawHour = ref false

      fun countRun (i, c) =
        let val cl = Char.toLower c
            fun lp j = if j < n andalso Char.toLower (String.sub (secStr, j)) = cl then lp (j + 1) else j - i
        in lp i end

      fun nextIsSec i =
        let
          fun lp j =
            if j >= n then false
            else
              let val c = Char.toLower (String.sub (secStr, j))
              in
                if c = #"s" then true
                else if c = #"y" orelse c = #"d" orelse c = #"h" then false
                else lp (j + 1)
              end
        in lp i end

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
                  let val hrs = Real.floor (v * 24.0)
                  in sawHour := true; outRev := Int.toString hrs :: !outRev end
                else if inner = "m" orelse inner = "mm" then
                  let val mins = Real.floor (v * 1440.0)
                  in outRev := Int.toString mins :: !outRev end
                else if inner = "s" orelse inner = "ss" then
                  let val ss = Real.floor (v * 86400.0)
                  in outRev := Int.toString ss :: !outRev end
                else ();
                lp (b + 1)
              end
            else if c = #"_" andalso i + 1 < n then (outRev := " " :: !outRev; lp (i + 2))
            else if c = #"*" andalso i + 1 < n then lp (i + 2)
            else if i + 5 <= n andalso Ascii.toLower (String.substring (secStr, i, 5)) = "am/pm" then
              (outRev := (if hour < 12 then "AM" else "PM") :: !outRev; lp (i + 5))
            else if i + 3 <= n andalso Ascii.toLower (String.substring (secStr, i, 3)) = "a/p" then
              (outRev := (if hour < 12 then "A" else "P") :: !outRev; lp (i + 3))
            else
              case Char.toLower c of
                #"y" =>
                  let val k = countRun (i, c)
                  in outRev := (if k <= 2 then pad2 (year mod 100) else pad4 year) :: !outRev; lp (i + k) end
              | #"d" =>
                  let val k = countRun (i, c)
                  in
                    outRev := (case k of
                      1 => Int.toString day
                    | 2 => pad2 day
                    | 3 => Vector.sub (dowAbbr, dowIdx)
                    | _ => Vector.sub (dowWide, dowIdx)) :: !outRev;
                    lp (i + k)
                  end
              | #"h" =>
                  let val k = countRun (i, c)
                  in sawHour := true; outRev := (if k >= 2 then pad2 dispHour else Int.toString dispHour) :: !outRev; lp (i + k) end
              | #"s" =>
                  let val k = countRun (i, c)
                  in outRev := (if k >= 2 then pad2 second else Int.toString second) :: !outRev; lp (i + k) end
              | #"m" =>
                  let val k = countRun (i, c)
                      val isMin = !sawHour orelse nextIsSec (i + k)
                  in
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
              | _ => (outRev := String.str c :: !outRev; lp (i + 1))
          end
      val () = lp 0
    in String.concat (List.rev (!outRev)) end

  fun formatNumericSection (secStr : string, v : real, showMinus : bool) : string =
    let
      (* Extract leading/trailing literals and currency [$SYM-loc], detect %, commas, decimals, E+ *)
      val n = String.size secStr
      val prefixRev = ref ([] : string list)
      val suffixRev = ref ([] : string list)
      val sawNum = ref false
      val hasComma = ref false
      val hasPct = ref false
      val hasSci = ref false
      val sawDot = ref false
      val minIntZeros = ref 0
      val fracDigits = ref 0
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
              (sawNum := true; trailCommas := 0;
               if !sawDot then fracDigits := !fracDigits + 1
               else if c = #"0" then minIntZeros := !minIntZeros + 1
               else ();
               lp (i + 1))
            else if c = #"." then (sawNum := true; sawDot := true; lp (i + 1))
            else if c = #"," then
              (if !sawNum andalso not (!sawDot) then (hasComma := true; trailCommas := !trailCommas + 1) else pushLit ",";
               lp (i + 1))
            else if c = #"%" then (hasPct := true; pushLit "%"; lp (i + 1))
            else if (c = #"E" orelse c = #"e") andalso i + 1 < n
                    andalso (String.sub (secStr, i + 1) = #"+" orelse String.sub (secStr, i + 1) = #"-") then
              (hasSci := true; lp (n))
            else (pushLit (String.str c); lp (i + 1))
          end
      val () = lp 0

      val scaled0 = if !hasPct then v * 100.0 else v
      fun div1000 (0, x) = x | div1000 (k, x) = div1000 (k - 1, x / 1000.0)
      val scaled = div1000 (!trailCommas, Real.abs scaled0)
      val body =
        if not (!sawNum) then ""
        else if !hasSci then
          String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.SCI (SOME (!fracDigits))) scaled)
        else
          let
            val fixed = Real.fmt (StringCvt.FIX (SOME (!fracDigits))) scaled
            val (intPart0, fracPart) =
              case String.fields (fn c => c = #".") fixed of
                [ip, fp] => (ip, SOME fp)
              | _ => (fixed, NONE)
            val intPart1 =
              if String.size intPart0 < !minIntZeros then
                StringCvt.padLeft #"0" (!minIntZeros) intPart0
              else intPart0
            val intPart2 = if !hasComma andalso !trailCommas = 0 then addThousands intPart1 else intPart1
          in
            case fracPart of
              SOME fp => intPart2 ^ "." ^ fp
            | NONE => intPart2
          end
      val sign = if showMinus andalso v < 0.0 then "-" else ""
    in
      sign ^ String.concat (List.rev (!prefixRev)) ^ body ^ String.concat (List.rev (!suffixRev))
    end

  fun formatNumber {dateSystem} ({sections, ...} : compiled_format) (v : real) : string =
    let
      val (sec, showMinus) =
        case sections of
          [] => ({raw = "General", cond = NONE, isDate = false, isGeneral = true, isTextOnly = false}, true)
        | [s0] => (s0, true)
        | s0 :: s1 :: rest =>
            (case (#cond s0, #cond s1) of
               (SOME c0, _) =>
                 if checkCond (c0, v) then (s0, false)
                 else (case #cond s1 of
                         SOME c1 => if checkCond (c1, v) then (s1, false)
                                    else (case rest of s2 :: _ => (s2, true) | [] => (s1, true))
                       | NONE => (s1, true))
             | (NONE, _) =>
                 if v > 0.0 then (s0, false)
                 else if v < 0.0 then (s1, false)
                 else (case rest of s2 :: _ => (s2, false) | [] => (s0, false)))
    in
      if #isGeneral sec then fmtAsciiReal v
      else if #isDate sec then formatDateSection (dateSystem, #raw sec, v)
      else formatNumericSection (#raw sec, v, showMinus)
    end

  fun formatText ({sections, ...} : compiled_format) (txt : string) : string =
    let
      val textSecOpt =
        case sections of
          [_, _, _, s3] => SOME s3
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
                  else if c = #"[" then
                    let fun fb j = if j >= n then j else if String.sub (raw, j) = #"]" then j else fb (j + 1)
                    in lp (fb (i + 1) + 1) end
                  else (outRev := String.str c :: !outRev; lp (i + 1))
                end
            val () = lp 0
          in String.concat (List.rev (!outRev)) end
    end
end
