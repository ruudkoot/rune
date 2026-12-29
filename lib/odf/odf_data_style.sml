(* ODF Part 3 section 16.29 number:* Data Style Compiler & Formatter
   (docs/plans/lib/odf.md, M4).

   Implements: ODF_DATA_STYLE *)
structure OdfDataStyle :> ODF_DATA_STYLE =
struct
  datatype part =
      LitText of string
    | CurrencySym of string
    | NumSpec of {minInt : int, decPlaces : int option, grouping : bool, displayFactor : real option}
    | SciSpec of {minInt : int, decPlaces : int option, minExp : int}
    | YearSpec of {long : bool}
    | MonthSpec of {long : bool, textual : bool}
    | DaySpec of {long : bool}
    | DayOfWeekSpec of {long : bool}
    | QuarterSpec of {long : bool}
    | HoursSpec of {long : bool}
    | MinutesSpec of {long : bool}
    | SecondsSpec of {long : bool, decPlaces : int}
    | AmPmSpec
    | BoolSpec

  datatype ds_kind = DsNumber | DsCurrency | DsPercentage | DsDate | DsTime | DsBoolean | DsText

  type data_style = {
    name : string,
    kind : ds_kind,
    parts : part list
  }

  type registry = data_style StringMap.map

  val emptyRegistry : registry = StringMap.empty

  val maxMinIntDigits = 64
  val maxDecPlaces = 20
  val maxSecDecPlaces = 9
  val maxMinExpDigits = 16

  fun parseNonNegIntCapped (raw : string, maxVal : int) : int option =
    let
      val t = Ascii.trim raw
      val n = String.size t
      fun lp (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (t, i)
          in
            if not (Char.isDigit c) then NONE
            else
              let
                val d = Char.ord c - Char.ord #"0"
                val next =
                  if acc >= maxVal orelse d > maxVal orelse acc > (maxVal - d) div 10 then maxVal
                  else acc * 10 + d
              in lp (i + 1, next) end
          end
    in
      if n = 0 then NONE else lp (0, 0)
    end

  fun parseRealAscii (s : string) : real option =
    let
      val t = Ascii.trim s
      val n = String.size t
      fun scanDigits i =
        if i < n andalso Char.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
      val i0 =
        if n > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"+") then 1 else 0
      val i1 = scanDigits i0
      val hasInt = i1 > i0
      val (hasDot, i2, hasFrac) =
        if i1 < n andalso String.sub (t, i1) = #"." then
          let val j = scanDigits (i1 + 1)
          in (true, j, j > i1 + 1) end
        else (false, i1, false)
      val valid =
        if not (hasInt orelse hasFrac) then false
        else if i2 = n then true
        else if String.sub (t, i2) = #"e" orelse String.sub (t, i2) = #"E" then
          let
            val e0 =
              if i2 + 1 < n andalso (String.sub (t, i2 + 1) = #"-" orelse String.sub (t, i2 + 1) = #"+") then
                i2 + 2
              else i2 + 1
            val e1 = scanDigits e0
          in e1 > e0 andalso e1 = n end
        else false
    in
      if not valid then NONE
      else
        let
          val buf = CharBuf.new (n + 3)
          val () = if i0 = 1 andalso String.sub (t, 0) = #"-" then CharBuf.pushChar (buf, #"~") else ()
          val () =
            if hasInt then CharBuf.pushString (buf, String.substring (t, i0, i1 - i0))
            else CharBuf.pushChar (buf, #"0")
          val () =
            if hasDot then
              (CharBuf.pushChar (buf, #".");
               if hasFrac then CharBuf.pushString (buf, String.substring (t, i1 + 1, i2 - (i1 + 1)))
               else CharBuf.pushChar (buf, #"0"))
            else ()
          val () =
            if i2 < n then
              let val expStart = i2 + 1
              in
                CharBuf.pushChar (buf, #"e");
                if expStart < n andalso String.sub (t, expStart) = #"-" then
                  (CharBuf.pushChar (buf, #"~"); CharBuf.pushString (buf, String.extract (t, expStart + 1, NONE)))
                else if expStart < n andalso String.sub (t, expStart) = #"+" then
                  CharBuf.pushString (buf, String.extract (t, expStart + 1, NONE))
                else
                  CharBuf.pushString (buf, String.extract (t, expStart, NONE))
              end
            else ()
        in
          case Real.fromString (CharBuf.toString buf) of
            SOME r => if Real.isFinite r then SOME r else NONE
          | NONE => NONE
        end
    end

  fun nAttr (el, loc) = Xml.attrValQ (el, {uri = SOME OdfNs.nsNumber, localName = loc})
  fun nAttrIntCapped (el, loc, maxVal) =
    Option.mapPartial (fn s => parseNonNegIntCapped (s, maxVal)) (nAttr (el, loc))

  fun parseStyleEl (el : Xml.element) : data_style option =
    let
      val loc = #localName (#name el)
      val kindOpt =
        if #uri (#name el) <> SOME OdfNs.nsNumber then NONE
        else
          case loc of
            "number-style" => SOME DsNumber
          | "currency-style" => SOME DsCurrency
          | "percentage-style" => SOME DsPercentage
          | "date-style" => SOME DsDate
          | "time-style" => SOME DsTime
          | "boolean-style" => SOME DsBoolean
          | "text-style" => SOME DsText
          | _ => NONE
    in
      case (kindOpt, Xml.attrValQ (el, {uri = SOME OdfNs.nsStyle, localName = "name"})) of
        (SOME kind, SOME nm) =>
          let
            val parts =
              List.mapPartial (fn ch =>
                if #uri (#name ch) <> SOME OdfNs.nsNumber then NONE
                else
                  case #localName (#name ch) of
                    "text" => SOME (LitText (Xml.textContent ch))
                  | "currency-symbol" => SOME (CurrencySym (Xml.textContent ch))
                  | "number" =>
                      let
                        val df =
                          case Option.mapPartial parseRealAscii (nAttr (ch, "display-factor")) of
                            SOME r => if Real.!= (r, 0.0) then SOME r else NONE
                          | NONE => NONE
                      in
                        SOME (NumSpec {
                          minInt = Option.getOpt (nAttrIntCapped (ch, "min-integer-digits", maxMinIntDigits), 1),
                          decPlaces = nAttrIntCapped (ch, "decimal-places", maxDecPlaces),
                          grouping = nAttr (ch, "grouping") = SOME "true",
                          displayFactor = df
                        })
                      end
                  | "scientific-number" =>
                      SOME (SciSpec {
                        minInt = Option.getOpt (nAttrIntCapped (ch, "min-integer-digits", maxMinIntDigits), 1),
                        decPlaces = nAttrIntCapped (ch, "decimal-places", maxDecPlaces),
                        minExp = Option.getOpt (nAttrIntCapped (ch, "min-exponent-digits", maxMinExpDigits), 2)
                      })
                  | "year" => SOME (YearSpec {long = nAttr (ch, "style") = SOME "long"})
                  | "month" =>
                      SOME (MonthSpec {
                        long = nAttr (ch, "style") = SOME "long",
                        textual = nAttr (ch, "textual") = SOME "true"
                      })
                  | "day" => SOME (DaySpec {long = nAttr (ch, "style") = SOME "long"})
                  | "day-of-week" => SOME (DayOfWeekSpec {long = nAttr (ch, "style") = SOME "long"})
                  | "quarter" => SOME (QuarterSpec {long = nAttr (ch, "style") = SOME "long"})
                  | "hours" => SOME (HoursSpec {long = nAttr (ch, "style") = SOME "long"})
                  | "minutes" => SOME (MinutesSpec {long = nAttr (ch, "style") = SOME "long"})
                  | "seconds" =>
                      SOME (SecondsSpec {
                        long = nAttr (ch, "style") = SOME "long",
                        decPlaces = Option.getOpt (nAttrIntCapped (ch, "decimal-places", maxSecDecPlaces), 0)
                      })
                  | "am-pm" => SOME AmPmSpec
                  | "boolean" => SOME BoolSpec
                  | _ => NONE) (Xml.childElements el)
          in SOME {name = nm, kind = kind, parts = parts} end
      | _ => NONE
    end

  fun parseRegistry {stylesXml : Xml.document option, contentXml : Xml.document option} : registry =
    let
      val reg = ref StringMap.empty
      fun ingestContainer (cont : Xml.element) =
        List.app (fn ch =>
          case parseStyleEl ch of
            SOME ds => reg := StringMap.insert (!reg, #name ds, ds)
          | NONE => ()) (Xml.childElements cont)
      fun ingestDoc NONE = ()
        | ingestDoc (SOME d) =
            let val root = #root d
            in
              Option.app ingestContainer (Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "styles"}));
              Option.app ingestContainer (Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "automatic-styles"}))
            end
    in ingestDoc stylesXml; ingestDoc contentXml; !reg end

  fun find (reg : registry, nm : string) = StringMap.find (reg, nm)

  fun addThousandsSep (digits : string) : string =
    let
      val n = size digits
      fun loop (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let
            val rem = n - i
            val acc' = if i > 0 andalso rem mod 3 = 0 then #"," :: acc else acc
          in loop (i + 1, String.sub (digits, i) :: acc') end
    in loop (0, []) end

  fun formatNonFinite (r : real) : string =
    if Real.isNan r then "NaN"
    else if r < 0.0 then "-Infinity"
    else "Infinity"

  fun formatFixed (r : real, minInt : int, decOpt : int option, grouping : bool, dfOpt : real option) : string =
    if not (Real.isFinite r) then formatNonFinite r
    else
      let
        val v =
          case dfOpt of
            SOME df => r / df
          | NONE => r
      in
        if not (Real.isFinite v) then formatNonFinite v
        else
          let
            val neg = v < 0.0
            val a = Real.abs v
            val body =
              case decOpt of
                NONE => OdfUnit.formatReal a
              | SOME dp =>
                  let
                    val dp' = Int.min (maxDecPlaces, Int.max (0, dp))
                    val raw = String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.FIX (SOME dp')) a)
                    val rLen = String.size raw
                  in
                    if rLen > 0 andalso String.sub (raw, rLen - 1) = #"." then
                      String.substring (raw, 0, rLen - 1)
                    else raw
                  end
            val isSci = CharVector.exists (fn c => c = #"e" orelse c = #"E") body
          in
            if isSci then
              if neg andalso a > 0.0 then "-" ^ body else body
            else
              let
                val (intS, fracOpt) =
                  case String.fields (fn c => c = #".") body of
                    [i] => (i, NONE)
                  | i :: f :: _ => (i, SOME f)
                  | [] => ("0", NONE)
                val minInt' = Int.min (maxMinIntDigits, Int.max (0, minInt))
                val paddedInt =
                  if minInt' = 0 andalso intS = "0" andalso Option.isSome fracOpt then ""
                  else if CharVector.all Char.isDigit intS then StringCvt.padLeft #"0" minInt' intS
                  else intS
                val groupedInt =
                  if grouping andalso CharVector.all Char.isDigit paddedInt then addThousandsSep paddedInt
                  else paddedInt
                val full = case fracOpt of NONE => groupedInt | SOME f => groupedInt ^ "." ^ f
                val isAllZero = not (CharVector.exists (fn c => c >= #"1" andalso c <= #"9") full)
              in
                if neg andalso not isAllZero then "-" ^ full else full
              end
          end
      end

  fun formatScientific (r : real, decOpt : int option, minExp : int) : string =
    if not (Real.isFinite r) then formatNonFinite r
    else
      let
        val neg = r < 0.0
        val a = Real.abs r
        val dp = Int.min (maxDecPlaces, Int.max (0, Option.getOpt (decOpt, 2)))
        val raw = String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.SCI (SOME dp)) a)
        val formatted =
          case String.fields (fn c => c = #"E" orelse c = #"e") raw of
            [mant, expS] =>
              let
                val (eSign, eDigs) =
                  if String.size expS > 0 andalso String.sub (expS, 0) = #"-" then ("-", String.extract (expS, 1, NONE))
                  else if String.size expS > 0 andalso String.sub (expS, 0) = #"+" then ("+", String.extract (expS, 1, NONE))
                  else ("+", expS)
                val minE = Int.min (maxMinExpDigits, Int.max (1, minExp))
              in mant ^ "E" ^ eSign ^ StringCvt.padLeft #"0" minE eDigs end
          | _ => raw
        val isAllZero = Real.== (a, 0.0)
      in
        if neg andalso not isAllZero then "-" ^ formatted else formatted
      end

  fun formatNumber (ds : data_style) (x : real) : string =
    let
      val v = if #kind ds = DsPercentage then x * 100.0 else x
    in
      String.concat (List.map (fn p =>
        case p of
          LitText s => s
        | CurrencySym s => s
        | NumSpec {minInt, decPlaces, grouping, displayFactor} =>
            formatFixed (v, minInt, decPlaces, grouping, displayFactor)
        | SciSpec {decPlaces, minExp, ...} =>
            formatScientific (v, decPlaces, minExp)
        | _ => "") (#parts ds))
    end

  val shortMonths = Vector.fromList ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
  val longMonths = Vector.fromList ["", "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

  fun weekdayName (wd : CivilDate.weekday, long : bool) : string =
    case (wd, long) of
      (CivilDate.Mon, false) => "Mon" | (CivilDate.Mon, true) => "Monday"
    | (CivilDate.Tue, false) => "Tue" | (CivilDate.Tue, true) => "Tuesday"
    | (CivilDate.Wed, false) => "Wed" | (CivilDate.Wed, true) => "Wednesday"
    | (CivilDate.Thu, false) => "Thu" | (CivilDate.Thu, true) => "Thursday"
    | (CivilDate.Fri, false) => "Fri" | (CivilDate.Fri, true) => "Friday"
    | (CivilDate.Sat, false) => "Sat" | (CivilDate.Sat, true) => "Saturday"
    | (CivilDate.Sun, false) => "Sun" | (CivilDate.Sun, true) => "Sunday"

  fun quarterName (q : int, long : bool) : string =
    if not long then "Q" ^ Int.toString q
    else
      case q of
        1 => "1st quarter"
      | 2 => "2nd quarter"
      | 3 => "3rd quarter"
      | _ => "4th quarter"

  fun pad2 n = StringCvt.padLeft #"0" 2 (Int.toString n)

  fun formatSubSec (nanos : int, decPlaces : int) : string =
    let val dp = Int.min (maxSecDecPlaces, Int.max (0, decPlaces))
    in
      if dp <= 0 then ""
      else
        let
          val clamped = Int.min (999999999, Int.max (0, nanos))
          val f9 = StringCvt.padLeft #"0" 9 (Int.toString clamped)
        in "." ^ String.substring (f9, 0, dp) end
    end

  fun formatDate (ds : data_style) (p : DateTime.plain) : string =
    let
      val d = DateTime.plainDate p
      val t = DateTime.plainTime p
      val {year = yr, month = mo, day = dy} = CivilDate.toYmd d
      val yrInf = IntInf.fromInt yr
      val yrAbs = IntInf.abs yrInf
      val yrNeg = yr < 0
      val hr = TimeOfDay.hour t
      val mn = TimeOfDay.minute t
      val sc = TimeOfDay.second t
      val ns = TimeOfDay.nanosecond t
      val hasAmPm = List.exists (fn AmPmSpec => true | _ => false) (#parts ds)
      val hr12 = if hasAmPm then (let val h = hr mod 12 in if h = 0 then 12 else h end) else hr
    in
      String.concat (List.map (fn pt =>
        case pt of
          LitText s => s
        | YearSpec {long} =>
            if long then
              (if yrNeg then "-" else "") ^ StringCvt.padLeft #"0" 4 (IntInf.toString yrAbs)
            else
              pad2 (IntInf.toInt (IntInf.mod (yrAbs, IntInf.fromInt 100)))
        | MonthSpec {long, textual} =>
            if textual andalso mo >= 1 andalso mo <= 12 then
              Vector.sub (if long then longMonths else shortMonths, mo)
            else if long then pad2 mo else Int.toString mo
        | DaySpec {long} => if long then pad2 dy else Int.toString dy
        | DayOfWeekSpec {long} => weekdayName (CivilDate.weekday d, long)
        | QuarterSpec {long} => quarterName (CivilDate.quarter d, long)
        | HoursSpec {long} => if long then pad2 hr12 else Int.toString hr12
        | MinutesSpec {long} => if long then pad2 mn else Int.toString mn
        | SecondsSpec {long, decPlaces} =>
            (if long then pad2 sc else Int.toString sc) ^ formatSubSec (ns, decPlaces)
        | AmPmSpec => if hr < 12 then "AM" else "PM"
        | _ => "") (#parts ds))
    end

  fun formatDuration (ds : data_style) (dur : DateTime.duration) : string =
    let
      val totNs = DateTime.durationToTotalNanos dur
      val neg = IntInf.< (totNs, IntInf.fromInt 0)
      val absNs = IntInf.abs totNs
      val nsPerSec = IntInf.fromInt 1000000000
      val totSec = IntInf.div (absNs, nsPerSec)
      val remNs = IntInf.toInt (IntInf.mod (absNs, nsPerSec))
      val z3600 = IntInf.fromInt 3600
      val z60 = IntInf.fromInt 60
      val hrs = IntInf.div (totSec, z3600)
      val rem = IntInf.mod (totSec, z3600)
      val mins = IntInf.toInt (IntInf.div (rem, z60))
      val secs = IntInf.toInt (IntInf.mod (rem, z60))
      fun pad2Inf n =
        if IntInf.< (n, IntInf.fromInt 10) then "0" ^ IntInf.toString n else IntInf.toString n
      val body =
        String.concat (List.map (fn pt =>
          case pt of
            LitText s => s
          | HoursSpec {long} => if long then pad2Inf hrs else IntInf.toString hrs
          | MinutesSpec {long} => if long then pad2 mins else Int.toString mins
          | SecondsSpec {long, decPlaces} =>
              (if long then pad2 secs else Int.toString secs) ^ formatSubSec (remNs, decPlaces)
          | _ => "") (#parts ds))
    in
      if neg then "-" ^ body else body
    end

  fun formatBool (_ : data_style) (b : bool) : string =
    if b then "TRUE" else "FALSE"
end
