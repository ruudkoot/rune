(* Unified Unicode UTS #35 CLDR / JSR-310 and Unix strftime custom format
   compiler, multi-calendar pretty-printer and parser, and fast-path ISO 8601,
   RFC 3339, and RFC 9557 IXDTF codecs (docs/plans/lib/calendar.md, M9). *)

(* Implements: CALENDAR_FORMAT *)
structure CalendarFormat :> CALENDAR_FORMAT =
struct
  type locale = {
    tag : string,
    weekdaysWide : string vector,
    weekdaysAbbr : string vector,
    weekdaysNarrow : string vector,
    monthsWide : CalendarSystem.system -> string vector,
    monthsAbbr : CalendarSystem.system -> string vector,
    quartersWide : string vector,
    quartersAbbr : string vector,
    eraName : CalendarSystem.system * int -> string,
    leapMonthPrefix : string,
    amPm : string * string
  }

  datatype offset_style =
      OffZNoColon
    | OffZColon
    | OffIsoZ of int
    | OffIsoNoZ of int
    | OffGmt

  datatype token =
      Lit of string
    | Era of int
    | YearOfEra of int
    | SignedYear of int
    | IsoWeekYear of int
    | Quarter of int
    | Month of int
    | IsoWeek of int
    | DayOfMonth of int
    | DayOfMonthSpace
    | DayOfYear of int
    | WeekdayText of int
    | WeekdayIso of int
    | WeekdaySun0
    | Hour24 of int
    | Hour12 of int
    | Hour0To11 of int
    | Hour1To24 of int
    | AmPm
    | Minute of int
    | Second of int
    | FracSecond of int
    | NanoOfSecond of int
    | Offset of offset_style
    | ZoneAbbr
    | ZoneId

  type pattern = token vector

  type rfc9557_value = {
    zoned : TimeZone.zoned,
    calendar : CalendarSystem.system option
  }

  (* ---- Security & DoS Caps ---- *)

  val maxPatternChars = 4096
  val maxPatternTokens = 1024
  val maxInputChars = 4096
  val maxFracDigits = 64
  val maxIntDigits = 24
  val maxAnnotations = 32
  val maxAnnotationLen = 128
  val maxZoneIdLen = 255
  val maxZoneAbbrLen = 32

  val nanosPerSec = TimeOfDay.nanosPerSecond
  val nanosPerMin = TimeOfDay.nanosPerMinute
  val nanosPerHour = TimeOfDay.nanosPerHour
  val nanosPerDay = TimeOfDay.nanosPerDay

  val zeroBig = IntInf.fromInt 0
  val tenBig = IntInf.fromInt 10
  val nanosPerSecBig = IntInf.fromInt nanosPerSec
  val nanosPerMinBig = IntInf.fromInt nanosPerMin
  val nanosPerHourBig = IntInf.fromInt nanosPerHour
  val nanosPerDayBig = IntInf.fromInt nanosPerDay
  val sevenBig = IntInf.fromInt 7

  fun fmtErr msg = raise CivilDate.CalendarError ("CalendarFormat: " ^ msg)

  (* ---- Basic Character & Integer Helpers ---- *)

  val isAsciiDigit = Ascii.isDigit

  fun isAsciiLower c = c >= #"a" andalso c <= #"z"

  val isAsciiAlpha = Ascii.isAlpha

  val isAsciiAlnum = Ascii.isAlphaNum

  fun isSafeZoneChar c =
    isAsciiAlnum c
    orelse c = #"_"
    orelse c = #"+"
    orelse c = #"-"
    orelse c = #"."
    orelse c = #"/"

  fun isZoneAbbrChar c =
    isAsciiAlnum c orelse c = #"+" orelse c = #"-"

  fun digitVal c = Char.ord c - 48

  val toLowerChar = Ascii.toLowerChar

  fun padZero (width, n) =
    let
      val s = IntInf.toString (IntInf.abs (IntInf.fromInt n))
      val pad = width - String.size s
    in
      if pad <= 0 then s
      else CharVector.tabulate (pad, fn _ => #"0") ^ s
    end

  fun padZeroBig (width, n) =
    let
      val s = IntInf.toString (IntInf.abs n)
      val pad = width - String.size s
    in
      if pad <= 0 then s
      else CharVector.tabulate (pad, fn _ => #"0") ^ s
    end

  fun pad2 n = padZero (2, n)

  fun pad4 n = padZero (4, n)

  fun formatSignedPadded (width, n) =
    if n < 0 then
      "-" ^ padZeroBig (width, IntInf.~ (IntInf.fromInt n))
    else
      padZero (width, n)

  fun pow10 0 = 1
    | pow10 k = 10 * pow10 (k - 1)

  fun formatMinimalFrac ns =
    if ns <= 0 then ""
    else
      let
        val full = padZero (9, ns)
        fun trimRight i =
          if i > 0 andalso String.sub (full, i - 1) = #"0" then
            trimRight (i - 1)
          else
            i
        val stop = trimRight 9
      in
        "." ^ String.substring (full, 0, stop)
      end

  fun vectorSubFallback (v, idx, fallback) =
    if idx >= 0 andalso idx < Vector.length v then Vector.sub (v, idx)
    else fallback

  fun firstCharString s =
    if String.size s > 0 then String.substring (s, 0, 1) else ""

  fun bigToInt msg x =
    IntInf.toInt x
    handle Overflow => fmtErr msg

  (* ---- Built-in Locales ---- *)

  val weekdaysWideEn =
    Vector.fromList ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

  val weekdaysAbbrEn =
    Vector.fromList ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

  val weekdaysNarrowEn =
    Vector.fromList ["M", "T", "W", "T", "F", "S", "S"]

  val quartersWideEn =
    Vector.fromList ["1st quarter", "2nd quarter", "3rd quarter", "4th quarter"]

  val quartersAbbrEn =
    Vector.fromList ["Q1", "Q2", "Q3", "Q4"]

  val gregorianMonthsWide =
    Vector.fromList [
      "January", "February", "March", "April", "May", "June",
      "July", "August", "September", "October", "November", "December"
    ]

  val gregorianMonthsAbbr =
    Vector.fromList [
      "Jan", "Feb", "Mar", "Apr", "May", "Jun",
      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    ]

  (* Ecclesiastical 1..13 numbering matching CalendarSystem.Hebrew:
     1=Nisan .. 6=Elul, 7=Tishrei .. 12=Adar/Adar I, 13=Adar II. *)
  val hebrewMonthsWide =
    Vector.fromList [
      "Nisan", "Iyyar", "Sivan", "Tammuz", "Av", "Elul",
      "Tishrei", "Cheshvan", "Kislev", "Tevet", "Shevat", "Adar", "Adar II"
    ]

  val hebrewMonthsAbbr =
    Vector.fromList [
      "Nis", "Iyy", "Siv", "Tam", "Av", "Elu",
      "Tis", "Che", "Kis", "Tev", "She", "Adar", "Adar II"
    ]

  val islamicMonthsWide =
    Vector.fromList [
      "Muharram", "Safar", "Rabi al-Awwal", "Rabi al-Thani",
      "Jumada al-Ula", "Jumada al-Akhirah", "Rajab", "Shaban",
      "Ramadan", "Shawwal", "Dhu al-Qadah", "Dhu al-Hijjah"
    ]

  val islamicMonthsAbbr =
    Vector.fromList [
      "Muh", "Saf", "Rab I", "Rab II",
      "Jum I", "Jum II", "Raj", "Sha",
      "Ram", "Shaw", "Dhu Q", "Dhu H"
    ]

  val persianMonthsWide =
    Vector.fromList [
      "Farvardin", "Ordibehesht", "Khordad", "Tir", "Mordad", "Shahrivar",
      "Mehr", "Aban", "Azar", "Dey", "Bahman", "Esfand"
    ]

  val persianMonthsAbbr =
    Vector.fromList [
      "Far", "Ord", "Kho", "Tir", "Mor", "Sha",
      "Meh", "Aba", "Aza", "Dey", "Bah", "Esf"
    ]

  val chineseMonthsWide =
    Vector.tabulate (12, fn i => "Month " ^ Int.toString (i + 1))

  val chineseMonthsAbbr =
    Vector.tabulate (12, fn i => "M" ^ Int.toString (i + 1))

  val copticMonthsWide =
    Vector.fromList [
      "Tout", "Baba", "Hator", "Kiahk", "Toba", "Amshir",
      "Baramhat", "Baramouda", "Bashans", "Paona", "Epep", "Mesra", "Nasie"
    ]

  val copticMonthsAbbr =
    Vector.fromList [
      "Tou", "Bab", "Hat", "Kia", "Tob", "Ams",
      "Bht", "Bmd", "Bsh", "Pao", "Epe", "Mes", "Nas"
    ]

  val ethiopicMonthsWide =
    Vector.fromList [
      "Meskerem", "Tekemt", "Hedar", "Tahsas", "Ter", "Yekatit",
      "Megabit", "Miazia", "Genbot", "Sene", "Hamle", "Nehasse", "Pagume"
    ]

  val ethiopicMonthsAbbr =
    Vector.fromList [
      "Mes", "Tek", "Hed", "Tah", "Ter", "Yek",
      "Meg", "Mia", "Gen", "Sen", "Ham", "Neh", "Pag"
    ]

  val indianMonthsWide =
    Vector.fromList [
      "Chaitra", "Vaisakha", "Jyaistha", "Asadha", "Sravana", "Bhadra",
      "Asvina", "Kartika", "Agrahayana", "Pausa", "Magha", "Phalguna"
    ]

  val indianMonthsAbbr =
    Vector.fromList [
      "Cha", "Vai", "Jya", "Asa", "Sra", "Bha",
      "Asv", "Kar", "Agr", "Pau", "Mag", "Pha"
    ]

  val isoWeekMonths =
    Vector.tabulate (53, fn i => "W" ^ pad2 (i + 1))

  fun builtinMonthsWide sys =
    case sys of
      CalendarSystem.Gregorian => gregorianMonthsWide
    | CalendarSystem.Julian => gregorianMonthsWide
    | CalendarSystem.JulianGregorian _ => gregorianMonthsWide
    | CalendarSystem.IsoWeek => isoWeekMonths
    | CalendarSystem.Fiscal _ => gregorianMonthsWide
    | CalendarSystem.Hebrew => hebrewMonthsWide
    | CalendarSystem.IslamicTabularCivil => islamicMonthsWide
    | CalendarSystem.IslamicTabularAstro => islamicMonthsWide
    | CalendarSystem.IslamicUmmAlQura => islamicMonthsWide
    | CalendarSystem.PersianAstro => persianMonthsWide
    | CalendarSystem.PersianArithmetic => persianMonthsWide
    | CalendarSystem.Chinese => chineseMonthsWide
    | CalendarSystem.Coptic => copticMonthsWide
    | CalendarSystem.Ethiopic => ethiopicMonthsWide
    | CalendarSystem.IndianCivil => indianMonthsWide
    | CalendarSystem.Japanese => gregorianMonthsWide

  fun builtinMonthsAbbr sys =
    case sys of
      CalendarSystem.Gregorian => gregorianMonthsAbbr
    | CalendarSystem.Julian => gregorianMonthsAbbr
    | CalendarSystem.JulianGregorian _ => gregorianMonthsAbbr
    | CalendarSystem.IsoWeek => isoWeekMonths
    | CalendarSystem.Fiscal _ => gregorianMonthsAbbr
    | CalendarSystem.Hebrew => hebrewMonthsAbbr
    | CalendarSystem.IslamicTabularCivil => islamicMonthsAbbr
    | CalendarSystem.IslamicTabularAstro => islamicMonthsAbbr
    | CalendarSystem.IslamicUmmAlQura => islamicMonthsAbbr
    | CalendarSystem.PersianAstro => persianMonthsAbbr
    | CalendarSystem.PersianArithmetic => persianMonthsAbbr
    | CalendarSystem.Chinese => chineseMonthsAbbr
    | CalendarSystem.Coptic => copticMonthsAbbr
    | CalendarSystem.Ethiopic => ethiopicMonthsAbbr
    | CalendarSystem.IndianCivil => indianMonthsAbbr
    | CalendarSystem.Japanese => gregorianMonthsAbbr

  fun builtinEraName (sys, era) =
    case sys of
      CalendarSystem.Gregorian =>
        if era = 0 then "BCE" else if era = 1 then "CE" else "Era " ^ Int.toString era
    | CalendarSystem.Julian =>
        if era = 0 then "BCE" else if era = 1 then "CE" else "Era " ^ Int.toString era
    | CalendarSystem.JulianGregorian _ =>
        if era = 0 then "BCE" else if era = 1 then "CE" else "Era " ^ Int.toString era
    | CalendarSystem.IsoWeek =>
        if era = 0 then "BCE" else if era = 1 then "CE" else "Era " ^ Int.toString era
    | CalendarSystem.Fiscal _ =>
        if era = 0 then "BCE" else if era = 1 then "FY" else "FY " ^ Int.toString era
    | CalendarSystem.Hebrew =>
        if era = 0 then "BAM" else "AM"
    | CalendarSystem.IslamicTabularCivil =>
        if era = 0 then "BH" else "AH"
    | CalendarSystem.IslamicTabularAstro =>
        if era = 0 then "BH" else "AH"
    | CalendarSystem.IslamicUmmAlQura =>
        if era = 0 then "BH" else "AH"
    | CalendarSystem.PersianAstro =>
        if era = 0 then "BSH" else "SH"
    | CalendarSystem.PersianArithmetic =>
        if era = 0 then "BSH" else "SH"
    | CalendarSystem.Chinese =>
        "Cycle " ^ Int.toString era
    | CalendarSystem.Coptic =>
        if era = 0 then "BAM" else "AM"
    | CalendarSystem.Ethiopic =>
        if era = 0 then "BAM" else "AM"
    | CalendarSystem.IndianCivil =>
        if era = 0 then "BSE" else "SE"
    | CalendarSystem.Japanese =>
        (case era of
           0 => "Pre-Meiji"
         | 1 => "Meiji"
         | 2 => "Taisho"
         | 3 => "Showa"
         | 4 => "Heisei"
         | 5 => "Reiwa"
         | _ => "Era " ^ Int.toString era)

  val isoLocale : locale = {
    tag = "iso",
    weekdaysWide = weekdaysWideEn,
    weekdaysAbbr = weekdaysAbbrEn,
    weekdaysNarrow = weekdaysNarrowEn,
    monthsWide = builtinMonthsWide,
    monthsAbbr = builtinMonthsAbbr,
    quartersWide = quartersWideEn,
    quartersAbbr = quartersAbbrEn,
    eraName = builtinEraName,
    leapMonthPrefix = "Leap ",
    amPm = ("AM", "PM")
  }

  val enUsLocale : locale = {
    tag = "en-US",
    weekdaysWide = weekdaysWideEn,
    weekdaysAbbr = weekdaysAbbrEn,
    weekdaysNarrow = weekdaysNarrowEn,
    monthsWide = builtinMonthsWide,
    monthsAbbr = builtinMonthsAbbr,
    quartersWide = quartersWideEn,
    quartersAbbr = quartersAbbrEn,
    eraName = builtinEraName,
    leapMonthPrefix = "Leap ",
    amPm = ("AM", "PM")
  }

  (* ---- Pattern Compilers (CLDR & strftime) ---- *)

  fun pushToken (tok, (count, revAcc)) =
    case (tok, revAcc) of
      (Lit "", _) => (count, revAcc)
    | (Lit s2, Lit s1 :: rest) => (count, Lit (s1 ^ s2) :: rest)
    | _ =>
        if count >= maxPatternTokens then
          fmtErr "pattern exceeds maximum token count"
        else
          (count + 1, tok :: revAcc)

  fun pushTokens ([], st) = st
    | pushTokens (t :: ts, st) = pushTokens (ts, pushToken (t, st))

  fun compileCldrLetter (ch, n) =
    case ch of
      #"G" =>
        if n <= 5 then Era n
        else fmtErr "compileCldr: too many G era symbols"
    | #"y" =>
        if n <= 9 then YearOfEra n
        else fmtErr "compileCldr: too many y year symbols"
    | #"u" =>
        if n <= 9 then SignedYear n
        else fmtErr "compileCldr: too many u year symbols"
    | #"Y" =>
        if n <= 9 then IsoWeekYear n
        else fmtErr "compileCldr: too many Y week-year symbols"
    | #"Q" =>
        if n <= 5 then Quarter n
        else fmtErr "compileCldr: too many Q quarter symbols"
    | #"q" =>
        if n <= 5 then Quarter n
        else fmtErr "compileCldr: too many q quarter symbols"
    | #"M" =>
        if n <= 5 then Month n
        else fmtErr "compileCldr: too many M month symbols"
    | #"L" =>
        if n <= 5 then Month n
        else fmtErr "compileCldr: too many L month symbols"
    | #"w" =>
        if n <= 2 then IsoWeek n
        else fmtErr "compileCldr: too many w week symbols"
    | #"d" =>
        if n <= 2 then DayOfMonth n
        else fmtErr "compileCldr: too many d day symbols"
    | #"D" =>
        if n <= 3 then DayOfYear n
        else fmtErr "compileCldr: too many D day-of-year symbols"
    | #"E" =>
        if n <= 3 then WeekdayText 3
        else if n = 4 then WeekdayText 4
        else if n = 5 then WeekdayText 5
        else fmtErr "compileCldr: too many E weekday symbols"
    | #"e" =>
        if n <= 2 then WeekdayIso n
        else if n = 3 then WeekdayText 3
        else if n = 4 then WeekdayText 4
        else if n = 5 then WeekdayText 5
        else fmtErr "compileCldr: too many e weekday symbols"
    | #"c" =>
        if n <= 2 then WeekdayIso n
        else if n = 3 then WeekdayText 3
        else if n = 4 then WeekdayText 4
        else if n = 5 then WeekdayText 5
        else fmtErr "compileCldr: too many c weekday symbols"
    | #"H" =>
        if n <= 2 then Hour24 n
        else fmtErr "compileCldr: too many H hour symbols"
    | #"h" =>
        if n <= 2 then Hour12 n
        else fmtErr "compileCldr: too many h hour symbols"
    | #"K" =>
        if n <= 2 then Hour0To11 n
        else fmtErr "compileCldr: too many K hour symbols"
    | #"k" =>
        if n <= 2 then Hour1To24 n
        else fmtErr "compileCldr: too many k hour symbols"
    | #"a" =>
        if n <= 4 then AmPm
        else fmtErr "compileCldr: too many a period symbols"
    | #"m" =>
        if n <= 2 then Minute n
        else fmtErr "compileCldr: too many m minute symbols"
    | #"s" =>
        if n <= 2 then Second n
        else fmtErr "compileCldr: too many s second symbols"
    | #"S" =>
        if n <= 9 then FracSecond n
        else fmtErr "compileCldr: too many S fractional-second symbols"
    | #"n" =>
        if n <= 9 then NanoOfSecond n
        else fmtErr "compileCldr: too many n nanosecond symbols"
    | #"Z" =>
        if n <= 3 then Offset OffZNoColon
        else if n = 4 then Offset OffGmt
        else if n = 5 then Offset (OffIsoZ 5)
        else fmtErr "compileCldr: too many Z offset symbols"
    | #"X" =>
        if n <= 5 then Offset (OffIsoZ n)
        else fmtErr "compileCldr: too many X offset symbols"
    | #"x" =>
        if n <= 5 then Offset (OffIsoNoZ n)
        else fmtErr "compileCldr: too many x offset symbols"
    | #"O" =>
        if n = 1 orelse n = 4 then Offset OffGmt
        else fmtErr "compileCldr: unsupported O offset width"
    | #"z" =>
        if n <= 4 then ZoneAbbr
        else fmtErr "compileCldr: too many z zone symbols"
    | #"V" =>
        if n = 2 then ZoneId
        else fmtErr "compileCldr: V zone ID must be written VV"
    | _ =>
        fmtErr ("compileCldr: unknown pattern letter '" ^ String.str ch ^ "'")

  fun compileCldr pat : pattern =
    let
      val len = String.size pat
      val () =
        if len > maxPatternChars then
          fmtErr "compileCldr: pattern exceeds maximum length"
        else ()

      fun scanQuoted (i, chars) =
        if i >= len then
          fmtErr "compileCldr: unterminated quoted literal"
        else
          let
            val c = String.sub (pat, i)
          in
            if c = #"'" then
              if i + 1 < len andalso String.sub (pat, i + 1) = #"'" then
                scanQuoted (i + 2, #"'" :: chars)
              else
                (i + 1, String.implode (List.rev chars))
            else
              scanQuoted (i + 1, c :: chars)
          end

      fun scanRun (i, ch, n) =
        if i < len andalso String.sub (pat, i) = ch then
          scanRun (i + 1, ch, n + 1)
        else
          (i, n)

      fun loop (i, st) =
        if i >= len then
          Vector.fromList (List.rev (#2 st))
        else
          let
            val c = String.sub (pat, i)
          in
            if c = #"'" then
              if i + 1 < len andalso String.sub (pat, i + 1) = #"'" then
                loop (i + 2, pushToken (Lit "'", st))
              else
                let
                  val (nextI, lit) = scanQuoted (i + 1, [])
                in
                  loop (nextI, pushToken (Lit lit, st))
                end
            else if isAsciiAlpha c then
              let
                val (nextI, count) = scanRun (i + 1, c, 1)
                val tok = compileCldrLetter (c, count)
              in
                loop (nextI, pushToken (tok, st))
              end
            else
              let
                fun scanLit j =
                  if j < len then
                    let
                      val cj = String.sub (pat, j)
                    in
                      if cj = #"'" orelse isAsciiAlpha cj then j
                      else scanLit (j + 1)
                    end
                  else
                    j
                val nextI = scanLit (i + 1)
                val lit = String.substring (pat, i, nextI - i)
              in
                loop (nextI, pushToken (Lit lit, st))
              end
          end
    in
      loop (0, (0, []))
    end

  fun compileStrftime pat : pattern =
    let
      val len = String.size pat
      val () =
        if len > maxPatternChars then
          fmtErr "compileStrftime: pattern exceeds maximum length"
        else ()

      fun loop (i, st) =
        if i >= len then
          Vector.fromList (List.rev (#2 st))
        else if String.sub (pat, i) = #"%" then
          if i + 1 >= len then
            fmtErr "compileStrftime: dangling '%' at end of pattern"
          else
            let
              val c = String.sub (pat, i + 1)
            in
              case c of
                #"%" => loop (i + 2, pushToken (Lit "%", st))
              | #"n" => loop (i + 2, pushToken (Lit "\n", st))
              | #"t" => loop (i + 2, pushToken (Lit "\t", st))
              | #"Y" => loop (i + 2, pushToken (SignedYear 4, st))
              | #"y" => loop (i + 2, pushToken (SignedYear 2, st))
              | #"m" => loop (i + 2, pushToken (Month 2, st))
              | #"d" => loop (i + 2, pushToken (DayOfMonth 2, st))
              | #"e" => loop (i + 2, pushToken (DayOfMonthSpace, st))
              | #"H" => loop (i + 2, pushToken (Hour24 2, st))
              | #"I" => loop (i + 2, pushToken (Hour12 2, st))
              | #"M" => loop (i + 2, pushToken (Minute 2, st))
              | #"S" => loop (i + 2, pushToken (Second 2, st))
              | #"f" => loop (i + 2, pushToken (FracSecond 6, st))
              | #"N" => loop (i + 2, pushToken (FracSecond 9, st))
              | #"p" => loop (i + 2, pushToken (AmPm, st))
              | #"a" => loop (i + 2, pushToken (WeekdayText 3, st))
              | #"A" => loop (i + 2, pushToken (WeekdayText 4, st))
              | #"b" => loop (i + 2, pushToken (Month 3, st))
              | #"h" => loop (i + 2, pushToken (Month 3, st))
              | #"B" => loop (i + 2, pushToken (Month 4, st))
              | #"j" => loop (i + 2, pushToken (DayOfYear 3, st))
              | #"u" => loop (i + 2, pushToken (WeekdayIso 1, st))
              | #"w" => loop (i + 2, pushToken (WeekdaySun0, st))
              | #"V" => loop (i + 2, pushToken (IsoWeek 2, st))
              | #"G" => loop (i + 2, pushToken (IsoWeekYear 4, st))
              | #"q" => loop (i + 2, pushToken (Quarter 1, st))
              | #"z" => loop (i + 2, pushToken (Offset OffZNoColon, st))
              | #"Z" => loop (i + 2, pushToken (ZoneAbbr, st))
              | #"F" =>
                  loop (i + 2, pushTokens ([SignedYear 4, Lit "-", Month 2, Lit "-", DayOfMonth 2], st))
              | #"T" =>
                  loop (i + 2, pushTokens ([Hour24 2, Lit ":", Minute 2, Lit ":", Second 2], st))
              | #":" =>
                  if i + 2 < len andalso String.sub (pat, i + 2) = #"z" then
                    loop (i + 3, pushToken (Offset OffZColon, st))
                  else
                    fmtErr "compileStrftime: unsupported '%:' directive"
              | _ =>
                  fmtErr ("compileStrftime: unsupported directive '%" ^ String.str c ^ "'")
            end
        else
          let
            fun scanLit j =
              if j < len andalso String.sub (pat, j) <> #"%" then scanLit (j + 1)
              else j
            val nextI = scanLit (i + 1)
            val lit = String.substring (pat, i, nextI - i)
          in
            loop (nextI, pushToken (Lit lit, st))
          end
    in
      loop (0, (0, []))
    end

  (* ---- Offset Formatting Helper ---- *)

  fun formatOffset (style, offsetSec) =
    let
      val sign = if offsetSec < 0 then "-" else "+"
      val mag = IntInf.abs (IntInf.fromInt offsetSec)
      val h = IntInf.toInt (IntInf.div (mag, IntInf.fromInt 3600))
      val rem = IntInf.toInt (IntInf.mod (mag, IntInf.fromInt 3600))
      val m = rem div 60
      val s = rem mod 60
      fun fmtNoColon (allowShortH, includeSecIfNonZero) =
        if allowShortH andalso m = 0 andalso s = 0 then
          sign ^ pad2 h
        else if includeSecIfNonZero andalso s <> 0 then
          sign ^ pad2 h ^ pad2 m ^ pad2 s
        else
          sign ^ pad2 h ^ pad2 m
      fun fmtColon (includeSecIfNonZero) =
        if includeSecIfNonZero andalso s <> 0 then
          sign ^ pad2 h ^ ":" ^ pad2 m ^ ":" ^ pad2 s
        else
          sign ^ pad2 h ^ ":" ^ pad2 m
    in
      case style of
        OffZNoColon => fmtNoColon (false, true)
      | OffZColon => fmtColon true
      | OffIsoZ w =>
          if offsetSec = 0 then "Z"
          else
            (case w of
               1 => fmtNoColon (true, false)
             | 2 => fmtNoColon (false, false)
             | 3 => fmtColon true
             | 4 => fmtNoColon (false, true)
             | _ => fmtColon true)
      | OffIsoNoZ w =>
          (case w of
             1 => fmtNoColon (true, false)
           | 2 => fmtNoColon (false, false)
           | 3 => fmtColon true
           | 4 => fmtNoColon (false, true)
           | _ => fmtColon true)
      | OffGmt =>
          if offsetSec = 0 then "GMT"
          else "GMT" ^ fmtColon true
    end

  (* ---- Unified Pattern Formatter ---- *)

  type format_ctx = {
    system : CalendarSystem.system,
    era : int,
    yearOfEra : int,
    signedYear : int,
    isoWeekYear : int,
    isoWeek : int,
    quarter : int,
    month : int,
    isLeapMonth : bool,
    isHebrewLeapYear : bool,
    day : int,
    dayOfYear : unit -> int,
    weekday : CivilDate.weekday,
    hour : int,
    minute : int,
    second : int,
    nanosecond : int,
    offsetSec : int,
    zoneAbbr : string,
    zoneId : string
  }

  fun formatMonthText (loc : locale, ctx : format_ctx, wide : bool, narrow : bool) =
    let
      val sys = #system ctx
      val m = #month ctx
      val tbl = if wide orelse narrow then #monthsWide loc sys else #monthsAbbr loc sys
      val base = vectorSubFallback (tbl, m - 1, Int.toString m)
      val named =
        case sys of
          CalendarSystem.Hebrew =>
            if m = 12 andalso #isHebrewLeapYear ctx then
              base ^ " I"
            else
              base
        | _ =>
            if #isLeapMonth ctx then
              #leapMonthPrefix loc ^ base
            else
              base
    in
      if narrow then
        if #isLeapMonth ctx andalso sys <> CalendarSystem.Hebrew then
          #leapMonthPrefix loc ^ firstCharString base
        else
          firstCharString named
      else
        named
    end

  fun renderToken (loc : locale, ctx : format_ctx, tok : token) =
    case tok of
      Lit s => s
    | Era w =>
        let
          val name = #eraName loc (#system ctx, #era ctx)
        in
          if w = 5 then firstCharString name else name
        end
    | YearOfEra w =>
        let
          val y = #yearOfEra ctx
        in
          if w = 2 then
            pad2 (IntInf.toInt (IntInf.mod (IntInf.abs (IntInf.fromInt y), IntInf.fromInt 100)))
          else
            formatSignedPadded (w, y)
        end
    | SignedYear w =>
        let
          val y = #signedYear ctx
        in
          if w = 2 then
            pad2 (IntInf.toInt (IntInf.mod (IntInf.abs (IntInf.fromInt y), IntInf.fromInt 100)))
          else
            formatSignedPadded (w, y)
        end
    | IsoWeekYear w =>
        let
          val wy = #isoWeekYear ctx
        in
          if w = 2 then
            pad2 (IntInf.toInt (IntInf.mod (IntInf.abs (IntInf.fromInt wy), IntInf.fromInt 100)))
          else
            formatSignedPadded (w, wy)
        end
    | Quarter w =>
        let
          val q = #quarter ctx
        in
          case w of
            1 => Int.toString q
          | 2 => pad2 q
          | 3 => vectorSubFallback (#quartersAbbr loc, q - 1, "Q" ^ Int.toString q)
          | 4 => vectorSubFallback (#quartersWide loc, q - 1, "Q" ^ Int.toString q)
          | _ => Int.toString q
        end
    | Month w =>
        let
          val m = #month ctx
        in
          case w of
            1 => Int.toString m
          | 2 => pad2 m
          | 3 => formatMonthText (loc, ctx, false, false)
          | 4 => formatMonthText (loc, ctx, true, false)
          | _ => formatMonthText (loc, ctx, true, true)
        end
    | IsoWeek w =>
        if w = 2 then pad2 (#isoWeek ctx) else Int.toString (#isoWeek ctx)
    | DayOfMonth w =>
        if w = 2 then pad2 (#day ctx) else Int.toString (#day ctx)
    | DayOfMonthSpace =>
        let
          val d = #day ctx
        in
          if d >= 0 andalso d < 10 then " " ^ Int.toString d else Int.toString d
        end
    | DayOfYear w =>
        padZero (w, (#dayOfYear ctx) ())
    | WeekdayText w =>
        let
          val idx = CivilDate.weekdayToIso (#weekday ctx) - 1
        in
          if w = 3 then vectorSubFallback (#weekdaysAbbr loc, idx, "")
          else if w = 4 then vectorSubFallback (#weekdaysWide loc, idx, "")
          else vectorSubFallback (#weekdaysNarrow loc, idx, "")
        end
    | WeekdayIso w =>
        let
          val iso = CivilDate.weekdayToIso (#weekday ctx)
        in
          if w = 2 then pad2 iso else Int.toString iso
        end
    | WeekdaySun0 =>
        Int.toString (CivilDate.weekdayToIso (#weekday ctx) mod 7)
    | Hour24 w =>
        if w = 2 then pad2 (#hour ctx) else Int.toString (#hour ctx)
    | Hour12 w =>
        let
          val h12 =
            case #hour ctx mod 12 of
              0 => 12
            | v => v
        in
          if w = 2 then pad2 h12 else Int.toString h12
        end
    | Hour0To11 w =>
        let
          val h0 = #hour ctx mod 12
        in
          if w = 2 then pad2 h0 else Int.toString h0
        end
    | Hour1To24 w =>
        let
          val h24 = if #hour ctx = 0 then 24 else #hour ctx
        in
          if w = 2 then pad2 h24 else Int.toString h24
        end
    | AmPm =>
        let
          val (am, pm) = #amPm loc
        in
          if #hour ctx < 12 then am else pm
        end
    | Minute w =>
        if w = 2 then pad2 (#minute ctx) else Int.toString (#minute ctx)
    | Second w =>
        if w = 2 then pad2 (#second ctx) else Int.toString (#second ctx)
    | FracSecond w =>
        String.substring (padZero (9, #nanosecond ctx), 0, w)
    | NanoOfSecond w =>
        padZero (w, #nanosecond ctx)
    | Offset style =>
        formatOffset (style, #offsetSec ctx)
    | ZoneAbbr =>
        #zoneAbbr ctx
    | ZoneId =>
        #zoneId ctx

  fun renderPattern (loc : locale, pat : pattern, ctx : format_ctx) =
    let
      val n = Vector.length pat
      fun go (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else go (i + 1, renderToken (loc, ctx, Vector.sub (pat, i)) :: acc)
    in
      go (0, [])
    end

  fun calQuarter (sys, month) =
    case sys of
      CalendarSystem.IsoWeek =>
        if month <= 13 then 1
        else if month <= 26 then 2
        else if month <= 39 then 3
        else 4
    | CalendarSystem.Hebrew =>
        if month >= 7 andalso month <= 9 then 1
        else if month >= 10 then 2
        else if month <= 3 then 3
        else 4
    | CalendarSystem.Coptic =>
        if month <= 3 then 1
        else if month <= 6 then 2
        else if month <= 9 then 3
        else 4
    | CalendarSystem.Ethiopic =>
        if month <= 3 then 1
        else if month <= 6 then 2
        else if month <= 9 then 3
        else 4
    | _ =>
        let
          val q = ((month - 1) div 3) + 1
        in
          if q < 1 then 1 else if q > 4 then 4 else q
        end

  fun calSignedYear (sys, era, year) =
    case sys of
      CalendarSystem.IsoWeek => year
    | CalendarSystem.Fiscal _ => year
    | CalendarSystem.Chinese => year
    | CalendarSystem.Japanese => year
    | _ => if era = 0 andalso year >= 1 then 1 - year else year

  fun ctxFromCivilDateTime (d, t, offsetSec, zoneAbbr, zoneId) : format_ctx =
    let
      val {year = ay, month, day} = CivilDate.toYmd d
      val (era, yoe) = if ay >= 1 then (1, ay) else (0, 1 - ay)
      val {weekYear, week, weekday} = CivilDate.toIsoWeek d
      val {hour, minute, second, nanosecond} = TimeOfDay.toHmsNano t
    in
      {
        system = CalendarSystem.Gregorian,
        era = era,
        yearOfEra = yoe,
        signedYear = ay,
        isoWeekYear = weekYear,
        isoWeek = week,
        quarter = CivilDate.quarter d,
        month = month,
        isLeapMonth = false,
        isHebrewLeapYear = false,
        day = day,
        dayOfYear = fn () => #dayOfYear (CivilDate.toOrdinal d),
        weekday = weekday,
        hour = hour,
        minute = minute,
        second = second,
        nanosecond = nanosecond,
        offsetSec = offsetSec,
        zoneAbbr = zoneAbbr,
        zoneId = zoneId
      }
    end

  fun formatCivilDate (loc, pat) d =
    renderPattern (loc, pat, ctxFromCivilDateTime (d, TimeOfDay.midnight, 0, "", ""))

  fun formatCalDate (loc, pat) (cd : CalendarSystem.cal_date) =
    let
      val sys = #system cd
      val era = #era cd
      val year = #year cd
      val month = #month cd
      val isLeapMonth = #isLeapMonth cd
      val day = #day cd
      val civil = CalendarSystem.toCivilDate cd
      val iw = CivilDate.toIsoWeek civil
      val (iwy, iww) =
        case sys of
          CalendarSystem.IsoWeek => (year, month)
        | _ => (#weekYear iw, #week iw)
      val hebrewLeap =
        case sys of
          CalendarSystem.Hebrew => CalendarSystem.isLeapYear (CalendarSystem.Hebrew, era, year)
        | _ => false
      fun computeDoy () =
        case DateRange.bounds (CalendarSystem.bucketRange (CalendarSystem.bucketOf (sys, CalendarSystem.GrainYear) civil)) of
          SOME {first, ...} => CivilDate.diffDays (first, civil) + 1
        | NONE => 1
      val ctx : format_ctx = {
        system = sys,
        era = era,
        yearOfEra = year,
        signedYear = calSignedYear (sys, era, year),
        isoWeekYear = iwy,
        isoWeek = iww,
        quarter = calQuarter (sys, month),
        month = month,
        isLeapMonth = isLeapMonth,
        isHebrewLeapYear = hebrewLeap,
        day = day,
        dayOfYear = computeDoy,
        weekday = #weekday iw,
        hour = 0,
        minute = 0,
        second = 0,
        nanosecond = 0,
        offsetSec = 0,
        zoneAbbr = "",
        zoneId = ""
      }
    in
      renderPattern (loc, pat, ctx)
    end

  fun formatBucket (loc, pat) b =
    let
      val {system, grain, era, year, index, isLeap} = CalendarSystem.bucketParts b
      val firstDate =
        case DateRange.bounds (CalendarSystem.bucketRange b) of
          SOME {first, ...} => first
        | NONE => CivilDate.unixEpoch
      val firstCdOpt =
        case grain of
          CalendarSystem.GrainEra => NONE
        | _ => SOME (CalendarSystem.fromCivilDate system firstDate)
      val iw = CivilDate.toIsoWeek firstDate
      val effYear =
        case grain of
          CalendarSystem.GrainEra => 0
        | _ => year
      val effMonth =
        case grain of
          CalendarSystem.GrainMonth => index
        | CalendarSystem.GrainEra => 1
        | _ =>
            (case firstCdOpt of
               SOME cd => #month cd
             | NONE => 1)
      val effLeapMonth =
        case grain of
          CalendarSystem.GrainMonth =>
            (case system of
               CalendarSystem.IsoWeek => false
             | _ => isLeap)
        | CalendarSystem.GrainDay =>
            (case firstCdOpt of
               SOME cd => #isLeapMonth cd
             | NONE => false)
        | _ => false
      val effQuarter =
        case grain of
          CalendarSystem.GrainQuarter => index
        | CalendarSystem.GrainHalfYear => index
        | CalendarSystem.GrainMonth => calQuarter (system, index)
        | CalendarSystem.GrainEra => 1
        | _ => calQuarter (system, effMonth)
      val (effIwy, effIww) =
        case grain of
          CalendarSystem.GrainWeek => (effYear, index)
        | CalendarSystem.GrainMonth =>
            (case system of
               CalendarSystem.IsoWeek => (effYear, index)
             | _ => (#weekYear iw, #week iw))
        | _ => (#weekYear iw, #week iw)
      val effDay =
        case firstCdOpt of
          SOME cd => #day cd
        | NONE => 1
      val hebrewLeap =
        case (system, grain) of
          (CalendarSystem.Hebrew, CalendarSystem.GrainEra) => false
        | (CalendarSystem.Hebrew, _) => CalendarSystem.isLeapYear (CalendarSystem.Hebrew, era, effYear)
        | _ => false
      fun computeDoy () =
        case grain of
          CalendarSystem.GrainDay => index
        | CalendarSystem.GrainEra => 1
        | _ =>
            (case DateRange.bounds (CalendarSystem.bucketRange (CalendarSystem.bucketOf (system, CalendarSystem.GrainYear) firstDate)) of
               SOME {first, ...} => CivilDate.diffDays (first, firstDate) + 1
             | NONE => 1)
      val ctx : format_ctx = {
        system = system,
        era = era,
        yearOfEra = effYear,
        signedYear = calSignedYear (system, era, effYear),
        isoWeekYear = effIwy,
        isoWeek = effIww,
        quarter = effQuarter,
        month = effMonth,
        isLeapMonth = effLeapMonth,
        isHebrewLeapYear = hebrewLeap,
        day = effDay,
        dayOfYear = computeDoy,
        weekday = #weekday iw,
        hour = 0,
        minute = 0,
        second = 0,
        nanosecond = 0,
        offsetSec = 0,
        zoneAbbr = "",
        zoneId = ""
      }
    in
      renderPattern (loc, pat, ctx)
    end

  fun formatTimeOfDay (loc, pat) t =
    renderPattern (loc, pat, ctxFromCivilDateTime (CivilDate.unixEpoch, t, 0, "", ""))

  fun formatPlainDateTime (loc, pat) p =
    renderPattern (loc, pat, ctxFromCivilDateTime (DateTime.plainDate p, DateTime.plainTime p, 0, "", ""))

  fun formatInstant (loc, pat) inst =
    let
      val p = DateTime.instantToUtcPlain inst
    in
      renderPattern (loc, pat, ctxFromCivilDateTime (DateTime.plainDate p, DateTime.plainTime p, 0, "UTC", "UTC"))
    end

  fun formatZoned (loc, pat) (z : TimeZone.zoned) =
    let
      val p = #localPlain z
      val info = #info z
    in
      renderPattern (
        loc,
        pat,
        ctxFromCivilDateTime (
          DateTime.plainDate p,
          DateTime.plainTime p,
          #offsetSec info,
          #abbr info,
          TimeZone.name (#zone z)))
    end

  (* ---- Leap-Second Validation & Resolution Helpers ---- *)

  fun resolveTimeLeapOnly (mode, h, m, s, ns) =
    if s < 60 then
      (TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = ns}, 0)
    else if s = 60 then
      case mode of
        DateTime.RejectLeapSecond =>
          fmtErr "leap second :60 rejected by RejectLeapSecond policy"
      | DateTime.ValidateIersTable =>
          fmtErr "ValidateIersTable requires a UTC date and offset to verify :60"
      | DateTime.ClampTo59_999999999 =>
          (TimeOfDay.fromHmsNano {hour = h, minute = m, second = 59, nanosecond = 999999999}, 0)
      | DateTime.RollToNextSecond =>
          let
            val t59 = TimeOfDay.fromHms {hour = h, minute = m, second = 59}
            val {time, dayCarry} = TimeOfDay.addNanosWrap (t59, nanosPerSecBig)
          in
            (time, dayCarry)
          end
    else
      fmtErr ("second out of range: " ^ Int.toString s)

  fun resolvePlainLeapOnly (mode, d, h, m, s, ns) =
    let
      val (t, carry) = resolveTimeLeapOnly (mode, h, m, s, ns)
      val d' = if carry = 0 then d else CivilDate.addDays (d, carry)
    in
      DateTime.makePlain (d', t)
    end

  fun isValidIersUtcLeap (leapTable, d, h, m, offsetSec) =
    let
      val p59 = DateTime.makePlain (d, TimeOfDay.fromHms {hour = h, minute = m, second = 59})
      val baseInst = DateTime.instantFromOffsetPlain (p59, offsetSec)
      val utcP = DateTime.instantToUtcPlain baseInst
      val utcD = DateTime.plainDate utcP
      val utcT = DateTime.plainTime utcP
    in
      TimeOfDay.hour utcT = 23
      andalso TimeOfDay.minute utcT = 59
      andalso TimeOfDay.second utcT = 59
      andalso DateTime.isLeapSecondUtc (leapTable, utcD)
    end

  fun resolveInstantWithLeap (mode, leapTable, d, h, m, s, ns, offsetSec) =
    if s < 60 then
      let
        val p = DateTime.makePlain (d, TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = ns})
      in
        DateTime.instantFromOffsetPlain (p, offsetSec)
      end
    else if s = 60 then
      case mode of
        DateTime.RejectLeapSecond =>
          fmtErr "leap second :60 rejected by RejectLeapSecond policy"
      | DateTime.ClampTo59_999999999 =>
          let
            val p59 = DateTime.makePlain (d, TimeOfDay.fromHmsNano {hour = h, minute = m, second = 59, nanosecond = 999999999})
          in
            DateTime.instantFromOffsetPlain (p59, offsetSec)
          end
      | DateTime.RollToNextSecond =>
          let
            val p59 = DateTime.makePlain (d, TimeOfDay.fromHms {hour = h, minute = m, second = 59})
            val baseInst = DateTime.instantFromOffsetPlain (p59, offsetSec)
          in
            DateTime.instantAdd (baseInst, DateTime.durationFromSeconds (IntInf.fromInt 1))
          end
      | DateTime.ValidateIersTable =>
          if isValidIersUtcLeap (leapTable, d, h, m, offsetSec) then
            let
              val p59 = DateTime.makePlain (d, TimeOfDay.fromHmsNano {hour = h, minute = m, second = 59, nanosecond = 999999999})
            in
              DateTime.instantFromOffsetPlain (p59, offsetSec)
            end
          else
            fmtErr "leap second :60 is not a valid IERS UTC leap second"
    else
      fmtErr ("second out of range: " ^ Int.toString s)

  (* ---- Unified Pattern Parser ---- *)

  type parsed_fields = {
    era : int option,
    yearOfEra : int option,
    signedYear : int option,
    isoWeekYear : int option,
    quarter : int option,
    month : int option,
    isoWeek : int option,
    day : int option,
    dayOfYear : int option,
    weekdays : CivilDate.weekday list option,
    hour24 : int option,
    hour12 : int option,
    isPm : bool option,
    minute : int option,
    second : int option,
    nanosecond : int option,
    offsetSec : int option,
    offsetWasZ : bool,
    zoneAbbr : string option,
    zoneId : string option
  }

  val emptyFields : parsed_fields = {
    era = NONE,
    yearOfEra = NONE,
    signedYear = NONE,
    isoWeekYear = NONE,
    quarter = NONE,
    month = NONE,
    isoWeek = NONE,
    day = NONE,
    dayOfYear = NONE,
    weekdays = NONE,
    hour24 = NONE,
    hour12 = NONE,
    isPm = NONE,
    minute = NONE,
    second = NONE,
    nanosecond = NONE,
    offsetSec = NONE,
    offsetWasZ = false,
    zoneAbbr = NONE,
    zoneId = NONE
  }

  fun setOptInt (label, oldOpt, v) =
    case oldOpt of
      NONE => SOME v
    | SOME prev =>
        if prev = v then oldOpt
        else fmtErr ("conflicting parsed values for " ^ label)

  fun setOptBool (label, oldOpt, v) =
    case oldOpt of
      NONE => SOME v
    | SOME prev =>
        if prev = v then oldOpt
        else fmtErr ("conflicting parsed values for " ^ label)

  fun setOptStr (label, oldOpt, v) =
    case oldOpt of
      NONE => SOME v
    | SOME prev =>
        if prev = v then oldOpt
        else fmtErr ("conflicting parsed values for " ^ label)

  fun intersectWeekdays (oldOpt, cands) =
    case oldOpt of
      NONE => SOME cands
    | SOME prev =>
        let
          val inter = List.filter (fn w => List.exists (fn x => x = w) cands) prev
        in
          case inter of
            [] => fmtErr "conflicting parsed weekday values"
          | _ => SOME inter
        end

  fun pivotTwoDigitYear yy =
    if yy >= 69 then 1900 + yy else 2000 + yy

  fun isNumericToken tok =
    case tok of
      YearOfEra _ => true
    | SignedYear _ => true
    | IsoWeekYear _ => true
    | Quarter w => w <= 2 orelse w = 5
    | Month w => w <= 2
    | IsoWeek _ => true
    | DayOfMonth _ => true
    | DayOfYear _ => true
    | WeekdayIso _ => true
    | WeekdaySun0 => true
    | Hour24 _ => true
    | Hour12 _ => true
    | Hour0To11 _ => true
    | Hour1To24 _ => true
    | Minute _ => true
    | Second _ => true
    | FracSecond _ => true
    | NanoOfSecond _ => true
    | _ => false

  fun parseUnsignedBounded (text, len, pos, minDigits, maxDigits) =
    let
      fun loop (i, count, acc) =
        if i < len andalso count < maxDigits andalso isAsciiDigit (String.sub (text, i)) then
          loop (i + 1, count + 1, IntInf.+ (IntInf.* (acc, tenBig), IntInf.fromInt (digitVal (String.sub (text, i)))))
        else
          (i, count, acc)
      val (endPos, count, acc) = loop (pos, 0, zeroBig)
    in
      if count < minDigits then NONE
      else SOME (endPos, count, acc)
    end

  fun parseSignedBounded (text, len, pos, allowSign, minDigits, maxDigits) =
    let
      val (neg, startPos) =
        if allowSign andalso pos < len then
          case String.sub (text, pos) of
            #"-" => (true, pos + 1)
          | #"+" => (false, pos + 1)
          | _ => (false, pos)
        else
          (false, pos)
    in
      case parseUnsignedBounded (text, len, startPos, minDigits, maxDigits) of
        NONE => NONE
      | SOME (endPos, _, mag) =>
          let
            val signed = if neg then IntInf.~ mag else mag
          in
            SOME (endPos, bigToInt "parsed integer overflows int" signed)
          end
    end

  fun matchLiteralExact (text, len, pos, lit) =
    let
      val m = String.size lit
      fun go k =
        if k >= m then true
        else if String.sub (text, pos + k) = String.sub (lit, k) then go (k + 1)
        else false
    in
      pos + m <= len andalso go 0
    end

  fun matchLiteralCI (text, len, pos, lit) =
    let
      val m = String.size lit
      fun go k =
        if k >= m then true
        else if toLowerChar (String.sub (text, pos + k)) = toLowerChar (String.sub (lit, k)) then go (k + 1)
        else false
    in
      pos + m <= len andalso go 0
    end

  fun sortByLenDesc xs =
    ListSort.sort (fn ((a, _), (b, _)) => Int.compare (String.size b, String.size a)) xs

  fun matchLongestCandidate (text, len, pos, candidates) =
    let
      val sorted = sortByLenDesc candidates
      fun find [] = NONE
        | find ((s, v) :: rest) =
            if String.size s > 0 andalso matchLiteralCI (text, len, pos, s) then
              SOME (pos + String.size s, v)
            else
              find rest
    in
      find sorted
    end

  fun parseOffsetWithStyle (text, len, pos, style, allowOptSecNoColon) =
    let
      fun parseTwo (p) =
        if p + 2 <= len andalso isAsciiDigit (String.sub (text, p)) andalso isAsciiDigit (String.sub (text, p + 1)) then
          SOME (digitVal (String.sub (text, p)) * 10 + digitVal (String.sub (text, p + 1)))
        else NONE

      fun buildOffset (neg, hh, mm, ss, nextPos) =
        if hh > 23 orelse mm > 59 orelse ss > 59 then NONE
        else
          let
            val mag = hh * 3600 + mm * 60 + ss
          in
            SOME (nextPos, if neg then ~mag else mag, false)
          end

      fun parseNumeric (p, requireColon, allowShortH, allowSecNoColon) =
        if p >= len then NONE
        else
          let
            val signOpt =
              case String.sub (text, p) of
                #"+" => SOME false
              | #"-" => SOME true
              | _ => NONE
          in
            case signOpt of
              NONE => NONE
            | SOME neg =>
                (case parseTwo (p + 1) of
                   NONE => NONE
                 | SOME hh =>
                     let
                       val p1 = p + 3
                     in
                       if requireColon then
                         if p1 < len andalso String.sub (text, p1) = #":" then
                           case parseTwo (p1 + 1) of
                             NONE => NONE
                           | SOME mm =>
                               let
                                 val p2 = p1 + 3
                               in
                                 if p2 < len andalso String.sub (text, p2) = #":" then
                                   case parseTwo (p2 + 1) of
                                     SOME ss => buildOffset (neg, hh, mm, ss, p2 + 3)
                                   | NONE => NONE
                                 else
                                   buildOffset (neg, hh, mm, 0, p2)
                               end
                         else if allowShortH then
                           buildOffset (neg, hh, 0, 0, p1)
                         else
                           NONE
                       else
                         case parseTwo p1 of
                           SOME mm =>
                             let
                               val p2 = p1 + 2
                             in
                               if allowSecNoColon then
                                 case parseTwo p2 of
                                   SOME ss => buildOffset (neg, hh, mm, ss, p2 + 2)
                                 | NONE => buildOffset (neg, hh, mm, 0, p2)
                               else
                                 buildOffset (neg, hh, mm, 0, p2)
                             end
                         | NONE =>
                             if allowShortH then
                               buildOffset (neg, hh, 0, 0, p1)
                             else
                               NONE
                     end)
          end
    in
      case style of
        OffZNoColon => parseNumeric (pos, false, false, allowOptSecNoColon)
      | OffZColon => parseNumeric (pos, true, false, false)
      | OffIsoZ w =>
          if pos < len andalso (String.sub (text, pos) = #"Z" orelse String.sub (text, pos) = #"z") then
            SOME (pos + 1, 0, true)
          else if w = 1 then
            parseNumeric (pos, false, true, false)
          else if w = 2 then
            parseNumeric (pos, false, false, false)
          else if w = 4 then
            parseNumeric (pos, false, false, allowOptSecNoColon)
          else
            parseNumeric (pos, true, false, false)
      | OffIsoNoZ w =>
          if w = 1 then
            parseNumeric (pos, false, true, false)
          else if w = 2 then
            parseNumeric (pos, false, false, false)
          else if w = 4 then
            parseNumeric (pos, false, false, allowOptSecNoColon)
          else
            parseNumeric (pos, true, false, false)
      | OffGmt =>
          if matchLiteralCI (text, len, pos, "GMT") then
            let
              val p1 = pos + 3
            in
              if p1 < len andalso (String.sub (text, p1) = #"+" orelse String.sub (text, p1) = #"-") then
                parseNumeric (p1, true, true, false)
              else
                SOME (p1, 0, false)
            end
          else
            NONE
    end

  fun parseFixedOffsetZoneStr s =
    let
      val len = String.size s
    in
      case parseOffsetWithStyle (s, len, 0, OffZColon, false) of
        SOME (endPos, offSec, _) =>
          if endPos = len then SOME (TimeZone.fixedOffset offSec) else NONE
      | NONE => NONE
    end

  fun loadOrFixedZone (cache, zid) =
    if String.size zid > 0 andalso (String.sub (zid, 0) = #"+" orelse String.sub (zid, 0) = #"-") then
      case parseFixedOffsetZoneStr zid of
        SOME tz => tz
      | NONE => raise TimeZone.TimeZoneError ("TimeZone: invalid fixed offset zone: " ^ zid)
    else
      TimeZone.load (cache, zid)

  fun parsePatternFields (loc : locale, pat : pattern, text : string) : parsed_fields =
    let
      val len = String.size text
      val () =
        if len > maxInputChars then
          fmtErr "input text exceeds maximum length"
        else ()
      val tokCount = Vector.length pat

      fun nextIsNumeric idx =
        idx + 1 < tokCount andalso isNumericToken (Vector.sub (pat, idx + 1))

      fun canFollowAt (idx, ep) =
        if idx + 1 >= tokCount then ep = len
        else
          case Vector.sub (pat, idx + 1) of
            Lit s => matchLiteralExact (text, len, ep, s)
          | _ => true

      val stepsLeft = ref 4096

      fun go (idx, pos, f : parsed_fields) : parsed_fields option =
        let
          val rem = !stepsLeft
        in
          if rem <= 0 then
            fmtErr "pattern parsing exceeded backtracking step budget"
          else (
            stepsLeft := rem - 1;
            if idx >= tokCount then
              if pos = len then SOME f else NONE
            else
              let
                val tok = Vector.sub (pat, idx)
                val adjNum = nextIsNumeric idx
              in
            case tok of
              Lit s =>
                if matchLiteralExact (text, len, pos, s) then
                  go (idx + 1, pos + String.size s, f)
                else
                  NONE
            | Era w =>
                let
                  val e0 = #eraName loc (CalendarSystem.Gregorian, 0)
                  val e1 = #eraName loc (CalendarSystem.Gregorian, 1)
                  val cands =
                    if w = 5 then
                      [(firstCharString e0, 0), (firstCharString e1, 1)]
                    else
                      [(e0, 0), (e1, 1)]
                in
                  case matchLongestCandidate (text, len, pos, cands) of
                    NONE => NONE
                  | SOME (nextPos, eVal) =>
                      go (idx + 1, nextPos, {
                        era = setOptInt ("era", #era f, eVal),
                        yearOfEra = #yearOfEra f,
                        signedYear = #signedYear f,
                        isoWeekYear = #isoWeekYear f,
                        quarter = #quarter f,
                        month = #month f,
                        isoWeek = #isoWeek f,
                        day = #day f,
                        dayOfYear = #dayOfYear f,
                        weekdays = #weekdays f,
                        hour24 = #hour24 f,
                        hour12 = #hour12 f,
                        isPm = #isPm f,
                        minute = #minute f,
                        second = #second f,
                        nanosecond = #nanosecond f,
                        offsetSec = #offsetSec f,
                        offsetWasZ = #offsetWasZ f,
                        zoneAbbr = #zoneAbbr f,
                        zoneId = #zoneId f
                      })
                end
            | YearOfEra w =>
                let
                  val (minD, maxD) =
                    if w = 2 then (2, 2)
                    else if w = 1 then (1, if adjNum then 4 else 10)
                    else if adjNum then (w, w)
                    else (w, 10)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, mag) =>
                      let
                        val raw = bigToInt "year overflows int" mag
                        val y = if w = 2 then pivotTwoDigitYear raw else raw
                      in
                        go (idx + 1, nextPos, {
                          era = #era f,
                          yearOfEra = setOptInt ("yearOfEra", #yearOfEra f, y),
                          signedYear = #signedYear f,
                          isoWeekYear = #isoWeekYear f,
                          quarter = #quarter f,
                          month = #month f,
                          isoWeek = #isoWeek f,
                          day = #day f,
                          dayOfYear = #dayOfYear f,
                          weekdays = #weekdays f,
                          hour24 = #hour24 f,
                          hour12 = #hour12 f,
                          isPm = #isPm f,
                          minute = #minute f,
                          second = #second f,
                          nanosecond = #nanosecond f,
                          offsetSec = #offsetSec f,
                          offsetWasZ = #offsetWasZ f,
                          zoneAbbr = #zoneAbbr f,
                          zoneId = #zoneId f
                        })
                      end
                end
            | SignedYear w =>
                let
                  val (allowS, minD, maxD) =
                    if w = 2 then (false, 2, 2)
                    else if w = 1 then (true, 1, if adjNum then 4 else 10)
                    else if adjNum then (true, w, w)
                    else (true, w, 10)
                in
                  case parseSignedBounded (text, len, pos, allowS, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, raw) =>
                      let
                        val y = if w = 2 then pivotTwoDigitYear raw else raw
                      in
                        go (idx + 1, nextPos, {
                          era = #era f,
                          yearOfEra = #yearOfEra f,
                          signedYear = setOptInt ("signedYear", #signedYear f, y),
                          isoWeekYear = #isoWeekYear f,
                          quarter = #quarter f,
                          month = #month f,
                          isoWeek = #isoWeek f,
                          day = #day f,
                          dayOfYear = #dayOfYear f,
                          weekdays = #weekdays f,
                          hour24 = #hour24 f,
                          hour12 = #hour12 f,
                          isPm = #isPm f,
                          minute = #minute f,
                          second = #second f,
                          nanosecond = #nanosecond f,
                          offsetSec = #offsetSec f,
                          offsetWasZ = #offsetWasZ f,
                          zoneAbbr = #zoneAbbr f,
                          zoneId = #zoneId f
                        })
                      end
                end
            | IsoWeekYear w =>
                let
                  val (allowS, minD, maxD) =
                    if w = 2 then (false, 2, 2)
                    else if w = 1 then (true, 1, if adjNum then 4 else 10)
                    else if adjNum then (true, w, w)
                    else (true, w, 10)
                in
                  case parseSignedBounded (text, len, pos, allowS, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, raw) =>
                      let
                        val wy = if w = 2 then pivotTwoDigitYear raw else raw
                      in
                        go (idx + 1, nextPos, {
                          era = #era f,
                          yearOfEra = #yearOfEra f,
                          signedYear = #signedYear f,
                          isoWeekYear = setOptInt ("isoWeekYear", #isoWeekYear f, wy),
                          quarter = #quarter f,
                          month = #month f,
                          isoWeek = #isoWeek f,
                          day = #day f,
                          dayOfYear = #dayOfYear f,
                          weekdays = #weekdays f,
                          hour24 = #hour24 f,
                          hour12 = #hour12 f,
                          isPm = #isPm f,
                          minute = #minute f,
                          second = #second f,
                          nanosecond = #nanosecond f,
                          offsetSec = #offsetSec f,
                          offsetWasZ = #offsetWasZ f,
                          zoneAbbr = #zoneAbbr f,
                          zoneId = #zoneId f
                        })
                      end
                end
            | Quarter w =>
                let
                  val parsedOpt =
                    if w = 1 orelse w = 5 then
                      case parseUnsignedBounded (text, len, pos, 1, 1) of
                        NONE => NONE
                      | SOME (np, _, v) => SOME (np, IntInf.toInt v)
                    else if w = 2 then
                      case parseUnsignedBounded (text, len, pos, 2, 2) of
                        NONE => NONE
                      | SOME (np, _, v) => SOME (np, IntInf.toInt v)
                    else
                      let
                        val tbl = if w = 3 then #quartersAbbr loc else #quartersWide loc
                        val cands = List.tabulate (Vector.length tbl, fn k => (Vector.sub (tbl, k), k + 1))
                      in
                        matchLongestCandidate (text, len, pos, cands)
                      end
                in
                  case parsedOpt of
                    NONE => NONE
                  | SOME (nextPos, q) =>
                      if q < 1 orelse q > 4 then NONE
                      else
                        go (idx + 1, nextPos, {
                          era = #era f,
                          yearOfEra = #yearOfEra f,
                          signedYear = #signedYear f,
                          isoWeekYear = #isoWeekYear f,
                          quarter = setOptInt ("quarter", #quarter f, q),
                          month = #month f,
                          isoWeek = #isoWeek f,
                          day = #day f,
                          dayOfYear = #dayOfYear f,
                          weekdays = #weekdays f,
                          hour24 = #hour24 f,
                          hour12 = #hour12 f,
                          isPm = #isPm f,
                          minute = #minute f,
                          second = #second f,
                          nanosecond = #nanosecond f,
                          offsetSec = #offsetSec f,
                          offsetWasZ = #offsetWasZ f,
                          zoneAbbr = #zoneAbbr f,
                          zoneId = #zoneId f
                        })
                end
            | Month w =>
                let
                  val parsedOpt =
                    if w = 1 then
                      case parseUnsignedBounded (text, len, pos, 1, 2) of
                        NONE => NONE
                      | SOME (np, _, v) => SOME (np, IntInf.toInt v)
                    else if w = 2 then
                      case parseUnsignedBounded (text, len, pos, 2, 2) of
                        NONE => NONE
                      | SOME (np, _, v) => SOME (np, IntInf.toInt v)
                    else
                      let
                        val tbl =
                          if w = 3 then #monthsAbbr loc CalendarSystem.Gregorian
                          else #monthsWide loc CalendarSystem.Gregorian
                        val cands =
                          List.tabulate (
                            Vector.length tbl,
                            fn k =>
                              let
                                val s = Vector.sub (tbl, k)
                              in
                                (if w = 5 then firstCharString s else s, k + 1)
                              end)
                      in
                        matchLongestCandidate (text, len, pos, cands)
                      end
                in
                  case parsedOpt of
                    NONE => NONE
                  | SOME (nextPos, m) =>
                      if m < 1 orelse m > 12 then NONE
                      else
                        go (idx + 1, nextPos, {
                          era = #era f,
                          yearOfEra = #yearOfEra f,
                          signedYear = #signedYear f,
                          isoWeekYear = #isoWeekYear f,
                          quarter = #quarter f,
                          month = setOptInt ("month", #month f, m),
                          isoWeek = #isoWeek f,
                          day = #day f,
                          dayOfYear = #dayOfYear f,
                          weekdays = #weekdays f,
                          hour24 = #hour24 f,
                          hour12 = #hour12 f,
                          isPm = #isPm f,
                          minute = #minute f,
                          second = #second f,
                          nanosecond = #nanosecond f,
                          offsetSec = #offsetSec f,
                          offsetWasZ = #offsetWasZ f,
                          zoneAbbr = #zoneAbbr f,
                          zoneId = #zoneId f
                        })
                end
            | IsoWeek w =>
                let
                  val (minD, maxD) = if w = 2 then (2, 2) else (1, 2)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val wk = IntInf.toInt v
                      in
                        if wk < 1 orelse wk > 53 then NONE
                        else
                          go (idx + 1, nextPos, {
                            era = #era f,
                            yearOfEra = #yearOfEra f,
                            signedYear = #signedYear f,
                            isoWeekYear = #isoWeekYear f,
                            quarter = #quarter f,
                            month = #month f,
                            isoWeek = setOptInt ("isoWeek", #isoWeek f, wk),
                            day = #day f,
                            dayOfYear = #dayOfYear f,
                            weekdays = #weekdays f,
                            hour24 = #hour24 f,
                            hour12 = #hour12 f,
                            isPm = #isPm f,
                            minute = #minute f,
                            second = #second f,
                            nanosecond = #nanosecond f,
                            offsetSec = #offsetSec f,
                            offsetWasZ = #offsetWasZ f,
                            zoneAbbr = #zoneAbbr f,
                            zoneId = #zoneId f
                          })
                      end
                end
            | DayOfMonth w =>
                let
                  val (minD, maxD) = if w = 2 then (2, 2) else (1, 2)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val d = IntInf.toInt v
                      in
                        if d < 1 orelse d > 31 then NONE
                        else
                          go (idx + 1, nextPos, {
                            era = #era f,
                            yearOfEra = #yearOfEra f,
                            signedYear = #signedYear f,
                            isoWeekYear = #isoWeekYear f,
                            quarter = #quarter f,
                            month = #month f,
                            isoWeek = #isoWeek f,
                            day = setOptInt ("day", #day f, d),
                            dayOfYear = #dayOfYear f,
                            weekdays = #weekdays f,
                            hour24 = #hour24 f,
                            hour12 = #hour12 f,
                            isPm = #isPm f,
                            minute = #minute f,
                            second = #second f,
                            nanosecond = #nanosecond f,
                            offsetSec = #offsetSec f,
                            offsetWasZ = #offsetWasZ f,
                            zoneAbbr = #zoneAbbr f,
                            zoneId = #zoneId f
                          })
                      end
                end
            | DayOfMonthSpace =>
                let
                  val parsedOpt =
                    if pos < len andalso String.sub (text, pos) = #" " then
                      parseUnsignedBounded (text, len, pos + 1, 1, 1)
                    else
                      parseUnsignedBounded (text, len, pos, 1, 2)
                in
                  case parsedOpt of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val d = IntInf.toInt v
                      in
                        if d < 1 orelse d > 31 then NONE
                        else
                          go (idx + 1, nextPos, {
                            era = #era f,
                            yearOfEra = #yearOfEra f,
                            signedYear = #signedYear f,
                            isoWeekYear = #isoWeekYear f,
                            quarter = #quarter f,
                            month = #month f,
                            isoWeek = #isoWeek f,
                            day = setOptInt ("day", #day f, d),
                            dayOfYear = #dayOfYear f,
                            weekdays = #weekdays f,
                            hour24 = #hour24 f,
                            hour12 = #hour12 f,
                            isPm = #isPm f,
                            minute = #minute f,
                            second = #second f,
                            nanosecond = #nanosecond f,
                            offsetSec = #offsetSec f,
                            offsetWasZ = #offsetWasZ f,
                            zoneAbbr = #zoneAbbr f,
                            zoneId = #zoneId f
                          })
                      end
                end
            | DayOfYear w =>
                let
                  val (minD, maxD) =
                    if w = 3 then (3, 3)
                    else if w = 2 then (2, if adjNum then 2 else 3)
                    else (1, 3)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val doy = IntInf.toInt v
                      in
                        if doy < 1 orelse doy > 366 then NONE
                        else
                          go (idx + 1, nextPos, {
                            era = #era f,
                            yearOfEra = #yearOfEra f,
                            signedYear = #signedYear f,
                            isoWeekYear = #isoWeekYear f,
                            quarter = #quarter f,
                            month = #month f,
                            isoWeek = #isoWeek f,
                            day = #day f,
                            dayOfYear = setOptInt ("dayOfYear", #dayOfYear f, doy),
                            weekdays = #weekdays f,
                            hour24 = #hour24 f,
                            hour12 = #hour12 f,
                            isPm = #isPm f,
                            minute = #minute f,
                            second = #second f,
                            nanosecond = #nanosecond f,
                            offsetSec = #offsetSec f,
                            offsetWasZ = #offsetWasZ f,
                            zoneAbbr = #zoneAbbr f,
                            zoneId = #zoneId f
                          })
                      end
                end
            | WeekdayText w =>
                let
                  val tbl =
                    if w = 3 then #weekdaysAbbr loc
                    else if w = 4 then #weekdaysWide loc
                    else #weekdaysNarrow loc
                  val indexed =
                    List.tabulate (
                      Int.min (7, Vector.length tbl),
                      fn k => (Vector.sub (tbl, k), CivilDate.weekdayFromIso (k + 1)))
                  val matched =
                    if w = 5 then
                      let
                        val hits =
                          List.filter
                            (fn (s, _) => String.size s > 0 andalso matchLiteralCI (text, len, pos, s))
                            indexed
                      in
                        case hits of
                          [] => NONE
                        | (s0, _) :: _ => SOME (pos + String.size s0, List.map #2 hits)
                      end
                    else
                      case matchLongestCandidate (text, len, pos, indexed) of
                        NONE => NONE
                      | SOME (np, wd) => SOME (np, [wd])
                in
                  case matched of
                    NONE => NONE
                  | SOME (nextPos, wds) =>
                      go (idx + 1, nextPos, {
                        era = #era f,
                        yearOfEra = #yearOfEra f,
                        signedYear = #signedYear f,
                        isoWeekYear = #isoWeekYear f,
                        quarter = #quarter f,
                        month = #month f,
                        isoWeek = #isoWeek f,
                        day = #day f,
                        dayOfYear = #dayOfYear f,
                        weekdays = intersectWeekdays (#weekdays f, wds),
                        hour24 = #hour24 f,
                        hour12 = #hour12 f,
                        isPm = #isPm f,
                        minute = #minute f,
                        second = #second f,
                        nanosecond = #nanosecond f,
                        offsetSec = #offsetSec f,
                        offsetWasZ = #offsetWasZ f,
                        zoneAbbr = #zoneAbbr f,
                        zoneId = #zoneId f
                      })
                end
            | WeekdayIso w =>
                let
                  val (minD, maxD) = if w = 2 then (2, 2) else (1, 1)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val n = IntInf.toInt v
                      in
                        if n < 1 orelse n > 7 then NONE
                        else
                          go (idx + 1, nextPos, {
                            era = #era f,
                            yearOfEra = #yearOfEra f,
                            signedYear = #signedYear f,
                            isoWeekYear = #isoWeekYear f,
                            quarter = #quarter f,
                            month = #month f,
                            isoWeek = #isoWeek f,
                            day = #day f,
                            dayOfYear = #dayOfYear f,
                            weekdays = intersectWeekdays (#weekdays f, [CivilDate.weekdayFromIso n]),
                            hour24 = #hour24 f,
                            hour12 = #hour12 f,
                            isPm = #isPm f,
                            minute = #minute f,
                            second = #second f,
                            nanosecond = #nanosecond f,
                            offsetSec = #offsetSec f,
                            offsetWasZ = #offsetWasZ f,
                            zoneAbbr = #zoneAbbr f,
                            zoneId = #zoneId f
                          })
                      end
                end
            | WeekdaySun0 =>
                (case parseUnsignedBounded (text, len, pos, 1, 1) of
                   NONE => NONE
                 | SOME (nextPos, _, v) =>
                     let
                       val n = IntInf.toInt v
                     in
                       if n < 0 orelse n > 6 then NONE
                       else
                         let
                           val wd = CivilDate.weekdayFromIso (if n = 0 then 7 else n)
                         in
                           go (idx + 1, nextPos, {
                             era = #era f,
                             yearOfEra = #yearOfEra f,
                             signedYear = #signedYear f,
                             isoWeekYear = #isoWeekYear f,
                             quarter = #quarter f,
                             month = #month f,
                             isoWeek = #isoWeek f,
                             day = #day f,
                             dayOfYear = #dayOfYear f,
                             weekdays = intersectWeekdays (#weekdays f, [wd]),
                             hour24 = #hour24 f,
                             hour12 = #hour12 f,
                             isPm = #isPm f,
                             minute = #minute f,
                             second = #second f,
                             nanosecond = #nanosecond f,
                             offsetSec = #offsetSec f,
                             offsetWasZ = #offsetWasZ f,
                             zoneAbbr = #zoneAbbr f,
                             zoneId = #zoneId f
                           })
                         end
                     end)
            | Hour24 w =>
                let
                  val (minD, maxD) = if w = 2 then (2, 2) else (1, 2)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val h = IntInf.toInt v
                      in
                        if h < 0 orelse h > 23 then NONE
                        else
                          go (idx + 1, nextPos, {
                            era = #era f,
                            yearOfEra = #yearOfEra f,
                            signedYear = #signedYear f,
                            isoWeekYear = #isoWeekYear f,
                            quarter = #quarter f,
                            month = #month f,
                            isoWeek = #isoWeek f,
                            day = #day f,
                            dayOfYear = #dayOfYear f,
                            weekdays = #weekdays f,
                            hour24 = setOptInt ("hour", #hour24 f, h),
                            hour12 = #hour12 f,
                            isPm = #isPm f,
                            minute = #minute f,
                            second = #second f,
                            nanosecond = #nanosecond f,
                            offsetSec = #offsetSec f,
                            offsetWasZ = #offsetWasZ f,
                            zoneAbbr = #zoneAbbr f,
                            zoneId = #zoneId f
                          })
                      end
                end
            | Hour1To24 w =>
                let
                  val (minD, maxD) = if w = 2 then (2, 2) else (1, 2)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val h = IntInf.toInt v
                      in
                        if h < 1 orelse h > 24 then NONE
                        else
                          let
                            val h24 = if h = 24 then 0 else h
                          in
                            go (idx + 1, nextPos, {
                              era = #era f,
                              yearOfEra = #yearOfEra f,
                              signedYear = #signedYear f,
                              isoWeekYear = #isoWeekYear f,
                              quarter = #quarter f,
                              month = #month f,
                              isoWeek = #isoWeek f,
                              day = #day f,
                              dayOfYear = #dayOfYear f,
                              weekdays = #weekdays f,
                              hour24 = setOptInt ("hour", #hour24 f, h24),
                              hour12 = #hour12 f,
                              isPm = #isPm f,
                              minute = #minute f,
                              second = #second f,
                              nanosecond = #nanosecond f,
                              offsetSec = #offsetSec f,
                              offsetWasZ = #offsetWasZ f,
                              zoneAbbr = #zoneAbbr f,
                              zoneId = #zoneId f
                            })
                          end
                      end
                end
            | Hour12 w =>
                let
                  val (minD, maxD) = if w = 2 then (2, 2) else (1, 2)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val h = IntInf.toInt v
                      in
                        if h < 1 orelse h > 12 then NONE
                        else
                          let
                            val h0 = if h = 12 then 0 else h
                          in
                            go (idx + 1, nextPos, {
                              era = #era f,
                              yearOfEra = #yearOfEra f,
                              signedYear = #signedYear f,
                              isoWeekYear = #isoWeekYear f,
                              quarter = #quarter f,
                              month = #month f,
                              isoWeek = #isoWeek f,
                              day = #day f,
                              dayOfYear = #dayOfYear f,
                              weekdays = #weekdays f,
                              hour24 = #hour24 f,
                              hour12 = setOptInt ("hour12", #hour12 f, h0),
                              isPm = #isPm f,
                              minute = #minute f,
                              second = #second f,
                              nanosecond = #nanosecond f,
                              offsetSec = #offsetSec f,
                              offsetWasZ = #offsetWasZ f,
                              zoneAbbr = #zoneAbbr f,
                              zoneId = #zoneId f
                            })
                          end
                      end
                end
            | Hour0To11 w =>
                let
                  val (minD, maxD) = if w = 2 then (2, 2) else (1, 2)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val h0 = IntInf.toInt v
                      in
                        if h0 < 0 orelse h0 > 11 then NONE
                        else
                          go (idx + 1, nextPos, {
                            era = #era f,
                            yearOfEra = #yearOfEra f,
                            signedYear = #signedYear f,
                            isoWeekYear = #isoWeekYear f,
                            quarter = #quarter f,
                            month = #month f,
                            isoWeek = #isoWeek f,
                            day = #day f,
                            dayOfYear = #dayOfYear f,
                            weekdays = #weekdays f,
                            hour24 = #hour24 f,
                            hour12 = setOptInt ("hour12", #hour12 f, h0),
                            isPm = #isPm f,
                            minute = #minute f,
                            second = #second f,
                            nanosecond = #nanosecond f,
                            offsetSec = #offsetSec f,
                            offsetWasZ = #offsetWasZ f,
                            zoneAbbr = #zoneAbbr f,
                            zoneId = #zoneId f
                          })
                      end
                end
            | AmPm =>
                let
                  val (am, pm) = #amPm loc
                in
                  case matchLongestCandidate (text, len, pos, [(am, false), (pm, true)]) of
                    NONE => NONE
                  | SOME (nextPos, pmFlag) =>
                      go (idx + 1, nextPos, {
                        era = #era f,
                        yearOfEra = #yearOfEra f,
                        signedYear = #signedYear f,
                        isoWeekYear = #isoWeekYear f,
                        quarter = #quarter f,
                        month = #month f,
                        isoWeek = #isoWeek f,
                        day = #day f,
                        dayOfYear = #dayOfYear f,
                        weekdays = #weekdays f,
                        hour24 = #hour24 f,
                        hour12 = #hour12 f,
                        isPm = setOptBool ("amPm", #isPm f, pmFlag),
                        minute = #minute f,
                        second = #second f,
                        nanosecond = #nanosecond f,
                        offsetSec = #offsetSec f,
                        offsetWasZ = #offsetWasZ f,
                        zoneAbbr = #zoneAbbr f,
                        zoneId = #zoneId f
                      })
                end
            | Minute w =>
                let
                  val (minD, maxD) = if w = 2 then (2, 2) else (1, 2)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val m = IntInf.toInt v
                      in
                        if m < 0 orelse m > 59 then NONE
                        else
                          go (idx + 1, nextPos, {
                            era = #era f,
                            yearOfEra = #yearOfEra f,
                            signedYear = #signedYear f,
                            isoWeekYear = #isoWeekYear f,
                            quarter = #quarter f,
                            month = #month f,
                            isoWeek = #isoWeek f,
                            day = #day f,
                            dayOfYear = #dayOfYear f,
                            weekdays = #weekdays f,
                            hour24 = #hour24 f,
                            hour12 = #hour12 f,
                            isPm = #isPm f,
                            minute = setOptInt ("minute", #minute f, m),
                            second = #second f,
                            nanosecond = #nanosecond f,
                            offsetSec = #offsetSec f,
                            offsetWasZ = #offsetWasZ f,
                            zoneAbbr = #zoneAbbr f,
                            zoneId = #zoneId f
                          })
                      end
                end
            | Second w =>
                let
                  val (minD, maxD) = if w = 2 then (2, 2) else (1, 2)
                in
                  case parseUnsignedBounded (text, len, pos, minD, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val s = IntInf.toInt v
                      in
                        if s < 0 orelse s > 60 then NONE
                        else
                          go (idx + 1, nextPos, {
                            era = #era f,
                            yearOfEra = #yearOfEra f,
                            signedYear = #signedYear f,
                            isoWeekYear = #isoWeekYear f,
                            quarter = #quarter f,
                            month = #month f,
                            isoWeek = #isoWeek f,
                            day = #day f,
                            dayOfYear = #dayOfYear f,
                            weekdays = #weekdays f,
                            hour24 = #hour24 f,
                            hour12 = #hour12 f,
                            isPm = #isPm f,
                            minute = #minute f,
                            second = setOptInt ("second", #second f, s),
                            nanosecond = #nanosecond f,
                            offsetSec = #offsetSec f,
                            offsetWasZ = #offsetWasZ f,
                            zoneAbbr = #zoneAbbr f,
                            zoneId = #zoneId f
                          })
                      end
                end
            | FracSecond w =>
                (case parseUnsignedBounded (text, len, pos, w, w) of
                   NONE => NONE
                 | SOME (nextPos, _, v) =>
                     let
                       val ns = IntInf.toInt v * pow10 (9 - w)
                     in
                       go (idx + 1, nextPos, {
                         era = #era f,
                         yearOfEra = #yearOfEra f,
                         signedYear = #signedYear f,
                         isoWeekYear = #isoWeekYear f,
                         quarter = #quarter f,
                         month = #month f,
                         isoWeek = #isoWeek f,
                         day = #day f,
                         dayOfYear = #dayOfYear f,
                         weekdays = #weekdays f,
                         hour24 = #hour24 f,
                         hour12 = #hour12 f,
                         isPm = #isPm f,
                         minute = #minute f,
                         second = #second f,
                         nanosecond = setOptInt ("nanosecond", #nanosecond f, ns),
                         offsetSec = #offsetSec f,
                         offsetWasZ = #offsetWasZ f,
                         zoneAbbr = #zoneAbbr f,
                         zoneId = #zoneId f
                       })
                     end)
            | NanoOfSecond w =>
                let
                  val maxD = if w >= 2 andalso adjNum then w else 9
                in
                  case parseUnsignedBounded (text, len, pos, w, maxD) of
                    NONE => NONE
                  | SOME (nextPos, _, v) =>
                      let
                        val ns = IntInf.toInt v
                      in
                        if ns < 0 orelse ns >= nanosPerSec then NONE
                        else
                          go (idx + 1, nextPos, {
                            era = #era f,
                            yearOfEra = #yearOfEra f,
                            signedYear = #signedYear f,
                            isoWeekYear = #isoWeekYear f,
                            quarter = #quarter f,
                            month = #month f,
                            isoWeek = #isoWeek f,
                            day = #day f,
                            dayOfYear = #dayOfYear f,
                            weekdays = #weekdays f,
                            hour24 = #hour24 f,
                            hour12 = #hour12 f,
                            isPm = #isPm f,
                            minute = #minute f,
                            second = #second f,
                            nanosecond = setOptInt ("nanosecond", #nanosecond f, ns),
                            offsetSec = #offsetSec f,
                            offsetWasZ = #offsetWasZ f,
                            zoneAbbr = #zoneAbbr f,
                            zoneId = #zoneId f
                          })
                      end
                end
            | Offset style =>
                (case parseOffsetWithStyle (text, len, pos, style, not adjNum) of
                   NONE => NONE
                 | SOME (nextPos, offSec, wasZ) =>
                     go (idx + 1, nextPos, {
                       era = #era f,
                       yearOfEra = #yearOfEra f,
                       signedYear = #signedYear f,
                       isoWeekYear = #isoWeekYear f,
                       quarter = #quarter f,
                       month = #month f,
                       isoWeek = #isoWeek f,
                       day = #day f,
                       dayOfYear = #dayOfYear f,
                       weekdays = #weekdays f,
                       hour24 = #hour24 f,
                       hour12 = #hour12 f,
                       isPm = #isPm f,
                       minute = #minute f,
                       second = #second f,
                       nanosecond = #nanosecond f,
                       offsetSec = setOptInt ("offsetSec", #offsetSec f, offSec),
                       offsetWasZ = #offsetWasZ f orelse wasZ,
                       zoneAbbr = #zoneAbbr f,
                       zoneId = #zoneId f
                     }))
            | ZoneAbbr =>
                let
                  fun scan i =
                    if i < len andalso i - pos < maxZoneAbbrLen andalso isZoneAbbrChar (String.sub (text, i)) then
                      scan (i + 1)
                    else
                      i
                  val maxEnd = scan pos
                  val startEnd =
                    if idx + 1 >= tokCount then
                      if maxEnd = len then len else pos
                    else
                      maxEnd
                  fun tryEnd ep =
                    if ep <= pos then NONE
                    else if not (canFollowAt (idx, ep)) then tryEnd (ep - 1)
                    else
                      let
                        val ab = String.substring (text, pos, ep - pos)
                        val f' = {
                          era = #era f,
                          yearOfEra = #yearOfEra f,
                          signedYear = #signedYear f,
                          isoWeekYear = #isoWeekYear f,
                          quarter = #quarter f,
                          month = #month f,
                          isoWeek = #isoWeek f,
                          day = #day f,
                          dayOfYear = #dayOfYear f,
                          weekdays = #weekdays f,
                          hour24 = #hour24 f,
                          hour12 = #hour12 f,
                          isPm = #isPm f,
                          minute = #minute f,
                          second = #second f,
                          nanosecond = #nanosecond f,
                          offsetSec = #offsetSec f,
                          offsetWasZ = #offsetWasZ f,
                          zoneAbbr = setOptStr ("zoneAbbr", #zoneAbbr f, ab),
                          zoneId = #zoneId f
                        }
                      in
                        case go (idx + 1, ep, f') of
                          SOME res => SOME res
                        | NONE =>
                            if idx + 1 >= tokCount then NONE
                            else tryEnd (ep - 1)
                      end
                in
                  tryEnd startEnd
                end
            | ZoneId =>
                let
                  fun scan i =
                    if i < len andalso i - pos < maxZoneIdLen andalso isSafeZoneChar (String.sub (text, i)) then
                      scan (i + 1)
                    else
                      i
                  val maxEnd = scan pos
                  val startEnd =
                    if idx + 1 >= tokCount then
                      if maxEnd = len then len else pos
                    else
                      maxEnd
                  fun tryEnd ep =
                    if ep <= pos then NONE
                    else if not (canFollowAt (idx, ep)) then tryEnd (ep - 1)
                    else
                      let
                        val zid = String.substring (text, pos, ep - pos)
                        val f' = {
                          era = #era f,
                          yearOfEra = #yearOfEra f,
                          signedYear = #signedYear f,
                          isoWeekYear = #isoWeekYear f,
                          quarter = #quarter f,
                          month = #month f,
                          isoWeek = #isoWeek f,
                          day = #day f,
                          dayOfYear = #dayOfYear f,
                          weekdays = #weekdays f,
                          hour24 = #hour24 f,
                          hour12 = #hour12 f,
                          isPm = #isPm f,
                          minute = #minute f,
                          second = #second f,
                          nanosecond = #nanosecond f,
                          offsetSec = #offsetSec f,
                          offsetWasZ = #offsetWasZ f,
                          zoneAbbr = #zoneAbbr f,
                          zoneId = setOptStr ("zoneId", #zoneId f, zid)
                        }
                      in
                        case go (idx + 1, ep, f') of
                          SOME res => SOME res
                        | NONE =>
                            if idx + 1 >= tokCount then NONE
                            else tryEnd (ep - 1)
                      end
                in
                  tryEnd startEnd
                end
          end)
        end
    in
      case go (0, 0, emptyFields) of
        SOME fields => fields
      | NONE => fmtErr ("input does not match pattern: " ^ text)
    end

  fun resolveParsedDate (f : parsed_fields) : CivilDate.t =
    let
      val astroYearOpt =
        case (#signedYear f, #yearOfEra f, #era f) of
          (SOME sy, SOME ye, eraOpt) =>
            let
              val expYe = if sy >= 1 then sy else 1 - sy
              val expEra = if sy >= 1 then 1 else 0
            in
              if expYe <> ye then
                fmtErr "signed year conflicts with year of era"
              else
                case eraOpt of
                  SOME e => if e = expEra then SOME sy else fmtErr "era conflicts with signed year"
                | NONE => SOME sy
            end
        | (SOME sy, NONE, SOME e) =>
            let
              val expEra = if sy >= 1 then 1 else 0
            in
              if e = expEra then SOME sy else fmtErr "era conflicts with signed year"
            end
        | (SOME sy, NONE, NONE) => SOME sy
        | (NONE, SOME ye, SOME 0) =>
            if ye < 1 then fmtErr "year of era must be >= 1"
            else SOME (1 - ye)
        | (NONE, SOME ye, SOME 1) =>
            if ye < 1 then fmtErr "year of era must be >= 1"
            else SOME ye
        | (NONE, SOME _, SOME _) => fmtErr "invalid era"
        | (NONE, SOME ye, NONE) =>
            if ye < 1 then fmtErr "year of era must be >= 1 (use 'u' for astronomical year 0)"
            else SOME ye
        | (NONE, NONE, _) => NONE

      val d =
        case (astroYearOpt, #month f, #day f, #dayOfYear f, #isoWeekYear f, #isoWeek f, #weekdays f) of
          (SOME y, SOME m, SOME day, _, _, _, _) =>
            CivilDate.fromYmd {year = y, month = m, day = day}
        | (SOME y, NONE, NONE, SOME doy, _, _, _) =>
            CivilDate.fromOrdinal {year = y, dayOfYear = doy}
        | (_, _, _, _, SOME wy, SOME wk, SOME [wd]) =>
            CivilDate.fromIsoWeek {weekYear = wy, week = wk, weekday = wd}
        | _ =>
            fmtErr "pattern does not supply enough date fields"

      val () =
        case #dayOfYear f of
          NONE => ()
        | SOME doy =>
            if #dayOfYear (CivilDate.toOrdinal d) = doy then ()
            else fmtErr "day of year conflicts with calendar date"

      val () =
        case #isoWeekYear f of
          NONE => ()
        | SOME wy =>
            if #weekYear (CivilDate.toIsoWeek d) = wy then ()
            else fmtErr "ISO week-year conflicts with calendar date"

      val () =
        case #isoWeek f of
          NONE => ()
        | SOME wk =>
            if #week (CivilDate.toIsoWeek d) = wk then ()
            else fmtErr "ISO week conflicts with calendar date"

      val () =
        case #weekdays f of
          NONE => ()
        | SOME wds =>
            let
              val actual = CivilDate.weekday d
            in
              if List.exists (fn w => w = actual) wds then ()
              else fmtErr "weekday conflicts with calendar date"
            end

      val () =
        case #quarter f of
          NONE => ()
        | SOME q =>
            if CivilDate.quarter d = q then ()
            else fmtErr "quarter conflicts with calendar date"
    in
      d
    end

  fun resolveParsedTimeRaw (f : parsed_fields, requireAny : bool) : int * int * int * int =
    let
      val hasAny =
        Option.isSome (#hour24 f)
        orelse Option.isSome (#hour12 f)
        orelse Option.isSome (#minute f)
        orelse Option.isSome (#second f)
        orelse Option.isSome (#nanosecond f)
      val () =
        if requireAny andalso not hasAny then
          fmtErr "pattern does not supply time fields"
        else ()
      val h =
        case (#hour24 f, #hour12 f, #isPm f) of
          (SOME h24, SOME h0, pmOpt) =>
            if h24 mod 12 <> h0 then
              fmtErr "24-hour and 12-hour fields conflict"
            else
              (case pmOpt of
                 SOME pm => if (h24 >= 12) = pm then h24 else fmtErr "AM/PM conflicts with 24-hour field"
               | NONE => h24)
        | (SOME h24, NONE, SOME pm) =>
            if (h24 >= 12) = pm then h24 else fmtErr "AM/PM conflicts with 24-hour field"
        | (SOME h24, NONE, NONE) => h24
        | (NONE, SOME h0, SOME true) => h0 + 12
        | (NONE, SOME h0, _) => h0
        | (NONE, NONE, _) => 0
      val m = Option.getOpt (#minute f, 0)
      val s = Option.getOpt (#second f, 0)
      val ns = Option.getOpt (#nanosecond f, 0)
    in
      (h, m, s, ns)
    end

  fun parseCivilDate (loc, pat) text =
    let
      val fields = parsePatternFields (loc, pat, text)
    in
      resolveParsedDate fields
    end

  fun parseTimeOfDay (loc, pat, leapMode) text =
    let
      val fields = parsePatternFields (loc, pat, text)
      val (h, m, s, ns) = resolveParsedTimeRaw (fields, true)
      val (t, _) = resolveTimeLeapOnly (leapMode, h, m, s, ns)
    in
      t
    end

  fun parsePlainDateTime (loc, pat, leapMode) text =
    let
      val fields = parsePatternFields (loc, pat, text)
      val d = resolveParsedDate fields
      val (h, m, s, ns) = resolveParsedTimeRaw (fields, false)
    in
      resolvePlainLeapOnly (leapMode, d, h, m, s, ns)
    end

  fun parseZoned {locale, pattern, cache, leapMode, leapTable, disambiguation} text =
    let
      val fields = parsePatternFields (locale, pattern, text)
      val d = resolveParsedDate fields
      val (h, m, s, ns) = resolveParsedTimeRaw (fields, false)
    in
      case (#zoneId fields, #offsetSec fields, #zoneAbbr fields) of
        (SOME zid, SOME offSec, _) =>
          let
            val tz = loadOrFixedZone (cache, zid)
          in
            if s < 60 then
              let
                val p = DateTime.makePlain (d, TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = ns})
              in
                if #offsetWasZ fields then
                  TimeZone.fromInstant (tz, DateTime.instantFromUtcPlain p)
                else
                  TimeZone.resolveWithOffset (TimeZone.OffsetReject, disambiguation) (tz, p, offSec)
              end
            else
              let
                val inst = resolveInstantWithLeap (leapMode, leapTable, d, h, m, s, ns, offSec)
              in
                if #offsetWasZ fields then
                  TimeZone.fromInstant (tz, inst)
                else
                  let
                    val p59 = DateTime.makePlain (d, TimeOfDay.fromHms {hour = h, minute = m, second = 59})
                    val _ = TimeZone.resolveWithOffset (TimeZone.OffsetReject, disambiguation) (tz, p59, offSec)
                  in
                    TimeZone.fromInstant (tz, inst)
                  end
              end
          end
      | (SOME zid, NONE, _) =>
          let
            val tz = loadOrFixedZone (cache, zid)
          in
            if s < 60 then
              let
                val p = DateTime.makePlain (d, TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = ns})
              in
                TimeZone.resolveLocal disambiguation (tz, p)
              end
            else
              let
                val p59 = DateTime.makePlain (d, TimeOfDay.fromHms {hour = h, minute = m, second = 59})
                val z59 = TimeZone.resolveLocal disambiguation (tz, p59)
                val offSec = #offsetSec (#info z59)
                val inst = resolveInstantWithLeap (leapMode, leapTable, d, h, m, s, ns, offSec)
              in
                TimeZone.fromInstant (tz, inst)
              end
          end
      | (NONE, SOME offSec, abbrOpt) =>
          let
            val tz =
              if offSec = 0 andalso (#offsetWasZ fields orelse abbrOpt = SOME "UTC" orelse abbrOpt = SOME "Z") then
                TimeZone.utc
              else
                TimeZone.fixedOffset offSec
            val inst = resolveInstantWithLeap (leapMode, leapTable, d, h, m, s, ns, offSec)
          in
            TimeZone.fromInstant (tz, inst)
          end
      | (NONE, NONE, SOME abbr) =>
          let
            val tz = loadOrFixedZone (cache, abbr)
          in
            if s < 60 then
              let
                val p = DateTime.makePlain (d, TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = ns})
              in
                TimeZone.resolveLocal disambiguation (tz, p)
              end
            else
              let
                val p59 = DateTime.makePlain (d, TimeOfDay.fromHms {hour = h, minute = m, second = 59})
                val z59 = TimeZone.resolveLocal disambiguation (tz, p59)
                val offSec = #offsetSec (#info z59)
                val inst = resolveInstantWithLeap (leapMode, leapTable, d, h, m, s, ns, offSec)
              in
                TimeZone.fromInstant (tz, inst)
              end
          end
      | (NONE, NONE, NONE) =>
          fmtErr "parseZoned: pattern contains no time zone or UTC offset"
    end

  (* ---- Fast-Path Standards Codecs (ISO 8601, RFC 3339, RFC 9557 IXDTF) ---- *)

  fun toIsoDate d =
    let
      val {year, month, day} = CivilDate.toYmd d
      val yStr =
        if year >= 0 andalso year <= 9999 then
          pad4 year
        else if year < 0 then
          "-" ^ padZeroBig (6, IntInf.~ (IntInf.fromInt year))
        else
          "+" ^ padZero (6, year)
    in
      yStr ^ "-" ^ pad2 month ^ "-" ^ pad2 day
    end

  fun parseIsoDatePrefix (text, len, pos) =
    if pos >= len then
      fmtErr "expected ISO 8601 date"
    else
      let
        val (hasSign, neg, yStart) =
          case String.sub (text, pos) of
            #"+" => (true, false, pos + 1)
          | #"-" => (true, true, pos + 1)
          | _ => (false, false, pos)
        val (minY, maxY) = if hasSign then (4, 10) else (4, 4)
        val (yEnd, yDigits, yMag) =
          case parseUnsignedBounded (text, len, yStart, minY, maxY) of
            SOME triple => triple
          | NONE => fmtErr "invalid ISO 8601 year"
        val () =
          if not hasSign andalso yDigits <> 4 then
            fmtErr "unsigned ISO 8601 year must have exactly 4 digits"
          else if not hasSign andalso yEnd < len andalso isAsciiDigit (String.sub (text, yEnd)) then
            fmtErr "extended ISO 8601 year requires leading '+' or '-'"
          else if neg andalso yMag = zeroBig then
            fmtErr "negative zero year -0000 is not valid in ISO 8601"
          else ()
        val year = bigToInt "ISO 8601 year out of range" (if neg then IntInf.~ yMag else yMag)
        val () =
          if yEnd + 6 > len
             orelse String.sub (text, yEnd) <> #"-"
             orelse String.sub (text, yEnd + 3) <> #"-" then
            fmtErr "invalid ISO 8601 date separators"
          else ()
        val month =
          case parseUnsignedBounded (text, len, yEnd + 1, 2, 2) of
            SOME (ep, _, v) =>
              if ep = yEnd + 3 then IntInf.toInt v else fmtErr "invalid ISO 8601 month"
          | NONE => fmtErr "invalid ISO 8601 month"
        val day =
          case parseUnsignedBounded (text, len, yEnd + 4, 2, 2) of
            SOME (ep, _, v) =>
              if ep = yEnd + 6 then IntInf.toInt v else fmtErr "invalid ISO 8601 day"
          | NONE => fmtErr "invalid ISO 8601 day"
        val d = CivilDate.fromYmd {year = year, month = month, day = day}
      in
        (yEnd + 6, d)
      end

  fun fromIsoDate text =
    let
      val len = String.size text
      val () =
        if len > maxInputChars then fmtErr "fromIsoDate: input exceeds maximum length" else ()
      val (nextPos, d) = parseIsoDatePrefix (text, len, 0)
    in
      if nextPos <> len then
        fmtErr "fromIsoDate: unexpected trailing characters"
      else
        d
    end

  fun toIsoTime t =
    let
      val {hour, minute, second, nanosecond} = TimeOfDay.toHmsNano t
    in
      pad2 hour ^ ":" ^ pad2 minute ^ ":" ^ pad2 second ^ formatMinimalFrac nanosecond
    end

  fun parseFracDigits (text, len, pos) =
    let
      fun loop (i, count, nsAcc) =
        if i < len andalso isAsciiDigit (String.sub (text, i)) then
          if count >= maxFracDigits then
            fmtErr "fractional seconds exceed maximum allowed digits"
          else
            let
              val d = digitVal (String.sub (text, i))
              val nsNext =
                if count < 9 then nsAcc + d * pow10 (8 - count)
                else nsAcc
            in
              loop (i + 1, count + 1, nsNext)
            end
        else
          (i, count, nsAcc)
      val (endPos, count, ns) = loop (pos, 0, 0)
    in
      if count = 0 then fmtErr "expected at least one fractional second digit"
      else (endPos, ns)
    end

  fun parseTimePrefix (text, len, pos, requireSeconds, allowComma) =
    let
      fun readTwo p label =
        if p + 2 <= len andalso isAsciiDigit (String.sub (text, p)) andalso isAsciiDigit (String.sub (text, p + 1)) then
          digitVal (String.sub (text, p)) * 10 + digitVal (String.sub (text, p + 1))
        else
          fmtErr ("invalid " ^ label)
      val h = readTwo pos "hour"
      val () =
        if pos + 2 >= len orelse String.sub (text, pos + 2) <> #":" then
          fmtErr "expected ':' after hour"
        else ()
      val m = readTwo (pos + 3) "minute"
      val () =
        if h > 23 orelse m > 59 then
          fmtErr "hour or minute out of range"
        else ()
      val pAfterM = pos + 5
    in
      if pAfterM < len andalso String.sub (text, pAfterM) = #":" then
        let
          val s = readTwo (pAfterM + 1) "second"
          val () =
            if s > 60 then fmtErr "second out of range" else ()
          val pAfterS = pAfterM + 3
        in
          if pAfterS < len andalso
             (String.sub (text, pAfterS) = #"." orelse (allowComma andalso String.sub (text, pAfterS) = #",")) then
            let
              val (pAfterF, ns) = parseFracDigits (text, len, pAfterS + 1)
            in
              (pAfterF, h, m, s, ns)
            end
          else
            (pAfterS, h, m, s, 0)
        end
      else if requireSeconds then
        fmtErr "expected ':SS' seconds field"
      else
        (pAfterM, h, m, 0, 0)
    end

  fun fromIsoTime mode text =
    let
      val len = String.size text
      val () =
        if len > maxInputChars then fmtErr "fromIsoTime: input exceeds maximum length" else ()
      val (nextPos, h, m, s, ns) = parseTimePrefix (text, len, 0, false, true)
      val () =
        if nextPos <> len then fmtErr "fromIsoTime: unexpected trailing characters" else ()
      val (t, _) = resolveTimeLeapOnly (mode, h, m, s, ns)
    in
      t
    end

  fun toIsoPlain p =
    toIsoDate (DateTime.plainDate p) ^ "T" ^ toIsoTime (DateTime.plainTime p)

  fun fromIsoPlain mode text =
    let
      val len = String.size text
      val () =
        if len > maxInputChars then fmtErr "fromIsoPlain: input exceeds maximum length" else ()
      val (pSep, d) = parseIsoDatePrefix (text, len, 0)
      val () =
        if pSep >= len then fmtErr "fromIsoPlain: missing date-time separator"
        else
          let
            val sep = String.sub (text, pSep)
          in
            if sep = #"T" orelse sep = #"t" orelse sep = #" " then ()
            else fmtErr "fromIsoPlain: expected 'T', 't', or space separator"
          end
      val (nextPos, h, m, s, ns) = parseTimePrefix (text, len, pSep + 1, false, true)
      val () =
        if nextPos <> len then fmtErr "fromIsoPlain: unexpected trailing characters" else ()
    in
      resolvePlainLeapOnly (mode, d, h, m, s, ns)
    end

  fun toRfc3339Utc inst =
    toIsoPlain (DateTime.instantToUtcPlain inst) ^ "Z"

  fun toRfc3339Zoned (z : TimeZone.zoned) =
    toIsoPlain (#localPlain z) ^ formatOffset (OffZColon, #offsetSec (#info z))

  fun parseRfc3339Prefix (text, len, pos) =
    let
      val (pSep, d) = parseIsoDatePrefix (text, len, pos)
      val () =
        if pSep >= len then fmtErr "RFC 3339: missing date-time separator"
        else
          let
            val sep = String.sub (text, pSep)
          in
            if sep = #"T" orelse sep = #"t" orelse sep = #" " then ()
            else fmtErr "RFC 3339: expected 'T', 't', or space separator"
          end
      val (pOff, h, m, s, ns) = parseTimePrefix (text, len, pSep + 1, true, false)
      val (pAfterOff, offsetSec, isZ) =
        if pOff >= len then
          fmtErr "RFC 3339: missing UTC offset or 'Z'"
        else
          case String.sub (text, pOff) of
            #"Z" => (pOff + 1, 0, true)
          | #"z" => (pOff + 1, 0, true)
          | _ =>
              (case parseOffsetWithStyle (text, len, pOff, OffZColon, false) of
                 SOME (np, off, _) => (np, off, false)
               | NONE => fmtErr "RFC 3339: invalid numeric UTC offset")
    in
      (pAfterOff, d, h, m, s, ns, offsetSec, isZ)
    end

  fun fromRfc3339 {leapMode, leapTable} text =
    let
      val len = String.size text
      val () =
        if len > maxInputChars then fmtErr "fromRfc3339: input exceeds maximum length" else ()
      val (nextPos, d, h, m, s, ns, offsetSec, _) = parseRfc3339Prefix (text, len, 0)
      val () =
        if nextPos <> len then fmtErr "fromRfc3339: unexpected trailing characters" else ()
    in
      resolveInstantWithLeap (leapMode, leapTable, d, h, m, s, ns, offsetSec)
    end

  fun toRfc9557 {zoned, calendar} =
    let
      val base = toRfc3339Zoned zoned
      val tzPart = "[" ^ TimeZone.name (#zone zoned) ^ "]"
      val calPart =
        case calendar of
          NONE => ""
        | SOME sys => "[u-ca=" ^ CalendarSystem.systemId sys ^ "]"
    in
      base ^ tzPart ^ calPart
    end

  fun isValidRfc9557Key key =
    let
      val n = String.size key
      fun checkRest i =
        if i >= n then true
        else
          let
            val c = String.sub (key, i)
          in
            if isAsciiLower c orelse isAsciiDigit c orelse c = #"_" orelse c = #"-" then
              checkRest (i + 1)
            else
              false
          end
    in
      n >= 1
      andalso n <= maxAnnotationLen
      andalso (isAsciiLower (String.sub (key, 0)) orelse String.sub (key, 0) = #"_")
      andalso checkRest 1
    end

  fun isValidRfc9557Value v =
    let
      val n = String.size v
      fun check i =
        if i >= n then true
        else
          let
            val c = String.sub (v, i)
          in
            if isAsciiAlnum c orelse c = #"-" then check (i + 1)
            else false
          end
    in
      n >= 1
      andalso n <= maxAnnotationLen
      andalso String.sub (v, 0) <> #"-"
      andalso String.sub (v, n - 1) <> #"-"
      andalso check 0
    end

  fun indexOfChar (s, ch, startPos, stopPos) =
    let
      fun go i =
        if i >= stopPos then NONE
        else if String.sub (s, i) = ch then SOME i
        else go (i + 1)
    in
      go startPos
    end

  fun fromRfc9557 {cache, leapMode, leapTable, offsetConflict, disambiguation} text : rfc9557_value =
    let
      val len = String.size text
      val () =
        if len > maxInputChars then fmtErr "fromRfc9557: input exceeds maximum length" else ()
      val (pAnn, d, h, m, s, ns, offsetSec, isZ) = parseRfc3339Prefix (text, len, 0)

      fun parseAnnotations (pos, count, sawAnyTag, tzOpt, calOpt) =
        if pos >= len then
          (tzOpt, calOpt)
        else if String.sub (text, pos) <> #"[" then
          fmtErr "fromRfc9557: expected '[' annotation or end of input"
        else if count >= maxAnnotations then
          fmtErr "fromRfc9557: too many suffix annotations"
        else
          let
            val closePos =
              case indexOfChar (text, #"]", pos + 1, len) of
                SOME cp => cp
              | NONE => fmtErr "fromRfc9557: unterminated '[' annotation"
            val () =
              if closePos = pos + 1 then
                fmtErr "fromRfc9557: empty '[]' annotation"
              else ()
            val (critical, bodyStart) =
              if String.sub (text, pos + 1) = #"!" then (true, pos + 2)
              else (false, pos + 1)
            val () =
              if bodyStart >= closePos then
                fmtErr "fromRfc9557: empty annotation after '!'"
              else ()
          in
            case indexOfChar (text, #"=", bodyStart, closePos) of
              NONE =>
                if sawAnyTag orelse Option.isSome tzOpt then
                  fmtErr "fromRfc9557: duplicate or misplaced time-zone annotation"
                else
                  let
                    val tzStr = String.substring (text, bodyStart, closePos - bodyStart)
                    val tz = loadOrFixedZone (cache, tzStr)
                  in
                    parseAnnotations (closePos + 1, count + 1, false, SOME tz, calOpt)
                  end
            | SOME eqPos =>
                let
                  val key = String.substring (text, bodyStart, eqPos - bodyStart)
                  val value = String.substring (text, eqPos + 1, closePos - (eqPos + 1))
                  val () =
                    if not (isValidRfc9557Key key) then
                      fmtErr ("fromRfc9557: invalid suffix tag key '" ^ key ^ "'")
                    else if not (isValidRfc9557Value value) then
                      fmtErr ("fromRfc9557: invalid suffix tag value '" ^ value ^ "'")
                    else ()
                in
                  if key = "u-ca" then
                    case CalendarSystem.systemFromId value of
                      NONE =>
                        fmtErr ("fromRfc9557: unknown calendar system in u-ca='" ^ value ^ "'")
                    | SOME sys =>
                        (case calOpt of
                           NONE =>
                             parseAnnotations (closePos + 1, count + 1, true, tzOpt, SOME sys)
                         | SOME _ =>
                             if critical then
                               fmtErr "fromRfc9557: duplicate critical u-ca calendar annotation"
                             else
                               parseAnnotations (closePos + 1, count + 1, true, tzOpt, calOpt))
                  else if critical then
                    fmtErr ("fromRfc9557: unsupported critical suffix tag '!" ^ key ^ "=" ^ value ^ "'")
                  else
                    parseAnnotations (closePos + 1, count + 1, true, tzOpt, calOpt)
                end
          end

      val (tzOpt, calOpt) = parseAnnotations (pAnn, 0, false, NONE, NONE)

      val z =
        case tzOpt of
          NONE =>
            let
              val tz = if isZ then TimeZone.utc else TimeZone.fixedOffset offsetSec
              val inst = resolveInstantWithLeap (leapMode, leapTable, d, h, m, s, ns, offsetSec)
            in
              TimeZone.fromInstant (tz, inst)
            end
        | SOME tz =>
            if s < 60 then
              let
                val p = DateTime.makePlain (d, TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = ns})
              in
                if isZ then
                  TimeZone.fromInstant (tz, DateTime.instantFromUtcPlain p)
                else
                  TimeZone.resolveWithOffset (offsetConflict, disambiguation) (tz, p, offsetSec)
              end
            else if s = 60 then
              case leapMode of
                DateTime.RejectLeapSecond =>
                  fmtErr "fromRfc9557: leap second :60 rejected by RejectLeapSecond policy"
              | _ =>
                  let
                    val p59 = DateTime.makePlain (d, TimeOfDay.fromHms {hour = h, minute = m, second = 59})
                    val z59 =
                      if isZ then
                        TimeZone.fromInstant (tz, DateTime.instantFromUtcPlain p59)
                      else
                        TimeZone.resolveWithOffset (offsetConflict, disambiguation) (tz, p59, offsetSec)
                  in
                    case leapMode of
                      DateTime.ClampTo59_999999999 =>
                        TimeZone.zonedAddDuration (z59, DateTime.durationFromNanos (IntInf.fromInt 999999999))
                    | DateTime.RollToNextSecond =>
                        TimeZone.zonedAddDuration (z59, DateTime.durationFromSeconds (IntInf.fromInt 1))
                    | DateTime.ValidateIersTable =>
                        let
                          val utcP = DateTime.instantToUtcPlain (#instant z59)
                          val utcD = DateTime.plainDate utcP
                          val utcT = DateTime.plainTime utcP
                        in
                          if TimeOfDay.hour utcT = 23
                             andalso TimeOfDay.minute utcT = 59
                             andalso TimeOfDay.second utcT = 59
                             andalso DateTime.isLeapSecondUtc (leapTable, utcD) then
                            TimeZone.zonedAddDuration (z59, DateTime.durationFromNanos (IntInf.fromInt 999999999))
                          else
                            fmtErr "fromRfc9557: leap second :60 is not a valid IERS UTC leap second"
                        end
                    | DateTime.RejectLeapSecond =>
                        fmtErr "fromRfc9557: leap second :60 rejected by RejectLeapSecond policy"
                  end
            else
              fmtErr "fromRfc9557: second out of range"
    in
      {zoned = z, calendar = calOpt}
    end

  (* ---- ISO 8601 Duration & Period Codecs ---- *)

  fun durationToIso8601 dur =
    let
      val totalNs = DateTime.durationToTotalNanos dur
    in
      if totalNs = zeroBig then
        "PT0S"
      else
        let
          val (neg, absNs) =
            if IntInf.< (totalNs, zeroBig) then (true, IntInf.~ totalNs)
            else (false, totalNs)
          val (daysBig, remDayBig) = IntInf.divMod (absNs, nanosPerDayBig)
          val remDay = IntInf.toInt remDayBig
          val hours = remDay div nanosPerHour
          val remH = remDay mod nanosPerHour
          val mins = remH div nanosPerMin
          val remM = remH mod nanosPerMin
          val secs = remM div nanosPerSec
          val ns = remM mod nanosPerSec
          val prefix = if neg then "-P" else "P"
          val dPart = if daysBig <> zeroBig then IntInf.toString daysBig ^ "D" else ""
          val hasTime = hours <> 0 orelse mins <> 0 orelse secs <> 0 orelse ns <> 0
          val tPart =
            if not hasTime then ""
            else
              "T"
              ^ (if hours <> 0 then Int.toString hours ^ "H" else "")
              ^ (if mins <> 0 then Int.toString mins ^ "M" else "")
              ^ (if secs <> 0 orelse ns <> 0 then Int.toString secs ^ formatMinimalFrac ns ^ "S" else "")
        in
          prefix ^ dPart ^ tPart
        end
    end

  fun durationFromIso8601 text =
    let
      val len = String.size text
      val () =
        if len > maxInputChars then fmtErr "durationFromIso8601: input exceeds maximum length" else ()
      val (neg, p0) =
        if len = 0 then fmtErr "durationFromIso8601: empty duration"
        else
          case String.sub (text, 0) of
            #"-" => (true, 1)
          | #"+" => (false, 1)
          | _ => (false, 0)
      val () =
        if p0 >= len orelse String.sub (text, p0) <> #"P" then
          fmtErr "durationFromIso8601: expected 'P'"
        else ()

      (* Date stage: 0=start, 1=after W, 2=after D *)
      fun parseDatePart (pos, stage, anyComp, accNs) =
        if pos >= len then
          (pos, false, anyComp, accNs)
        else if String.sub (text, pos) = #"T" then
          (pos + 1, true, anyComp, accNs)
        else
          case parseUnsignedBounded (text, len, pos, 1, maxIntDigits) of
            NONE => fmtErr "durationFromIso8601: expected numeric duration component"
          | SOME (ep, _, mag) =>
              if ep >= len then
                fmtErr "durationFromIso8601: missing unit designator"
              else
                case String.sub (text, ep) of
                  #"Y" => fmtErr "durationFromIso8601: calendar 'Y' designator not allowed in exact duration"
                | #"M" => fmtErr "durationFromIso8601: calendar 'M' designator not allowed in exact duration"
                | #"W" =>
                    if stage >= 1 then fmtErr "durationFromIso8601: duplicate or out-of-order 'W'"
                    else parseDatePart (ep + 1, 1, true, IntInf.+ (accNs, IntInf.* (IntInf.* (mag, sevenBig), nanosPerDayBig)))
                | #"D" =>
                    if stage >= 2 then fmtErr "durationFromIso8601: duplicate or out-of-order 'D'"
                    else parseDatePart (ep + 1, 2, true, IntInf.+ (accNs, IntInf.* (mag, nanosPerDayBig)))
                | _ =>
                    fmtErr "durationFromIso8601: unexpected date unit designator"

      (* Time stage: 0=start, 1=after H, 2=after M, 3=after S *)
      fun parseTimePart (pos, stage, anyTime, accNs) =
        if pos >= len then
          if not anyTime then fmtErr "durationFromIso8601: empty time part after 'T'"
          else accNs
        else
          case parseUnsignedBounded (text, len, pos, 1, maxIntDigits) of
            NONE => fmtErr "durationFromIso8601: expected numeric time component"
          | SOME (ep, _, mag) =>
              if ep >= len then
                fmtErr "durationFromIso8601: missing time unit designator"
              else
                let
                  val c = String.sub (text, ep)
                in
                  if c = #"." orelse c = #"," then
                    if stage >= 3 then fmtErr "durationFromIso8601: duplicate 'S'"
                    else
                      let
                        val (pAfterF, fracNs) = parseFracDigits (text, len, ep + 1)
                      in
                        if pAfterF < len andalso String.sub (text, pAfterF) = #"S" then
                          let
                            val sNs = IntInf.+ (IntInf.* (mag, nanosPerSecBig), IntInf.fromInt fracNs)
                          in
                            parseTimePart (pAfterF + 1, 3, true, IntInf.+ (accNs, sNs))
                          end
                        else
                          fmtErr "durationFromIso8601: fractional component must end with 'S'"
                      end
                  else
                    case c of
                      #"H" =>
                        if stage >= 1 then fmtErr "durationFromIso8601: duplicate or out-of-order 'H'"
                        else parseTimePart (ep + 1, 1, true, IntInf.+ (accNs, IntInf.* (mag, nanosPerHourBig)))
                    | #"M" =>
                        if stage >= 2 then fmtErr "durationFromIso8601: duplicate or out-of-order 'M'"
                        else parseTimePart (ep + 1, 2, true, IntInf.+ (accNs, IntInf.* (mag, nanosPerMinBig)))
                    | #"S" =>
                        if stage >= 3 then fmtErr "durationFromIso8601: duplicate or out-of-order 'S'"
                        else parseTimePart (ep + 1, 3, true, IntInf.+ (accNs, IntInf.* (mag, nanosPerSecBig)))
                    | _ =>
                        fmtErr "durationFromIso8601: unexpected time unit designator"
                end

      val (pNext, hasT, anyDate, dateNs) = parseDatePart (p0 + 1, 0, false, zeroBig)
      val totalAbsNs =
        if hasT then parseTimePart (pNext, 0, false, dateNs)
        else if not anyDate then fmtErr "durationFromIso8601: empty duration after 'P'"
        else dateNs
      val signedNs = if neg then IntInf.~ totalAbsNs else totalAbsNs
    in
      DateTime.durationFromNanos signedNs
    end

  fun periodToIso8601 ({years, months, weeks, days} : CivilDate.period) =
    if years = 0 andalso months = 0 andalso weeks = 0 andalso days = 0 then
      "P0D"
    else
      let
        val allNonPos = years <= 0 andalso months <= 0 andalso weeks <= 0 andalso days <= 0
        fun fmtComp (v, suffix) =
          if v = 0 then ""
          else if allNonPos then
            IntInf.toString (IntInf.abs (IntInf.fromInt v)) ^ suffix
          else if v < 0 then
            "-" ^ IntInf.toString (IntInf.abs (IntInf.fromInt v)) ^ suffix
          else
            Int.toString v ^ suffix
        val prefix = if allNonPos then "-P" else "P"
      in
        prefix
        ^ fmtComp (years, "Y")
        ^ fmtComp (months, "M")
        ^ fmtComp (weeks, "W")
        ^ fmtComp (days, "D")
      end

  fun periodFromIso8601 text : CivilDate.period =
    let
      val len = String.size text
      val () =
        if len > maxInputChars then fmtErr "periodFromIso8601: input exceeds maximum length" else ()
      val (outerNeg, p0) =
        if len = 0 then fmtErr "periodFromIso8601: empty period"
        else
          case String.sub (text, 0) of
            #"-" => (true, 1)
          | #"+" => (false, 1)
          | _ => (false, 0)
      val () =
        if p0 >= len orelse String.sub (text, p0) <> #"P" then
          fmtErr "periodFromIso8601: expected 'P'"
        else ()

      (* stage: 0=start, 1=after Y, 2=after M, 3=after W, 4=after D *)
      fun loop (pos, stage, anyComp, y, m, w, d) =
        if pos >= len then
          if not anyComp then fmtErr "periodFromIso8601: empty period after 'P'"
          else {years = y, months = m, weeks = w, days = d}
        else
          let
            val (compNeg, numPos) =
              case String.sub (text, pos) of
                #"-" => (true, pos + 1)
              | #"+" => (false, pos + 1)
              | _ => (false, pos)
          in
            case parseUnsignedBounded (text, len, numPos, 1, maxIntDigits) of
              NONE => fmtErr "periodFromIso8601: expected numeric period component"
            | SOME (ep, _, mag) =>
                if ep >= len then
                  fmtErr "periodFromIso8601: missing period designator"
                else
                  let
                    val neg = (outerNeg <> compNeg)
                    val signedBig = if neg then IntInf.~ mag else mag
                    val v = bigToInt "periodFromIso8601: component overflows int" signedBig
                  in
                    case String.sub (text, ep) of
                      #"Y" =>
                        if stage >= 1 then fmtErr "periodFromIso8601: duplicate or out-of-order 'Y'"
                        else loop (ep + 1, 1, true, v, m, w, d)
                    | #"M" =>
                        if stage >= 2 then fmtErr "periodFromIso8601: duplicate or out-of-order 'M'"
                        else loop (ep + 1, 2, true, y, v, w, d)
                    | #"W" =>
                        if stage >= 3 then fmtErr "periodFromIso8601: duplicate or out-of-order 'W'"
                        else loop (ep + 1, 3, true, y, m, v, d)
                    | #"D" =>
                        if stage >= 4 then fmtErr "periodFromIso8601: duplicate or out-of-order 'D'"
                        else loop (ep + 1, 4, true, y, m, w, v)
                    | _ =>
                        fmtErr "periodFromIso8601: unexpected designator (expected Y, M, W, or D)"
                  end
          end
    in
      loop (p0 + 1, 0, false, 0, 0, 0, 0)
    end

  (* ---- RFC 9110 section 5.6.7 HTTP-Date Codecs ---- *)

  val httpMonths = Vector.fromList ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

  fun httpPad2 n = if n < 10 then "0" ^ Int.toString n else Int.toString n
  fun httpPad4 n =
    if n < 10 then "000" ^ Int.toString n
    else if n < 100 then "00" ^ Int.toString n
    else if n < 1000 then "0" ^ Int.toString n
    else Int.toString n

  fun httpDayName wd =
    case wd of
      CivilDate.Mon => "Mon" | CivilDate.Tue => "Tue" | CivilDate.Wed => "Wed"
    | CivilDate.Thu => "Thu" | CivilDate.Fri => "Fri" | CivilDate.Sat => "Sat"
    | CivilDate.Sun => "Sun"

  fun toHttpDate (inst : DateTime.instant) : string =
    let
      val p = DateTime.instantToUtcPlain inst
      val d = DateTime.plainDate p
      val t = DateTime.plainTime p
      val {year, month, day} = CivilDate.toYmd d
      val () =
        if year < 0 orelse year > 9999 then
          fmtErr ("toHttpDate: year out of RFC 9110 IMF-fixdate range 0000..9999: " ^ Int.toString year)
        else ()
      val {hour, minute, second, ...} = TimeOfDay.toHmsNano t
      val wd = #weekday (CivilDate.toIsoWeek d)
    in
      httpDayName wd ^ ", "
      ^ httpPad2 day ^ " "
      ^ Vector.sub (httpMonths, month - 1) ^ " "
      ^ httpPad4 year ^ " "
      ^ httpPad2 hour ^ ":" ^ httpPad2 minute ^ ":" ^ httpPad2 second ^ " GMT"
    end

  fun parseHttpMonth s =
    case s of
      "Jan" => SOME 1 | "Feb" => SOME 2 | "Mar" => SOME 3 | "Apr" => SOME 4
    | "May" => SOME 5 | "Jun" => SOME 6 | "Jul" => SOME 7 | "Aug" => SOME 8
    | "Sep" => SOME 9 | "Oct" => SOME 10 | "Nov" => SOME 11 | "Dec" => SOME 12
    | _ => NONE

  fun parseExactDigits (s : string, exactLen : int) : int option =
    if String.size s <> exactLen then NONE
    else if not (CharVector.all Char.isDigit s) then NONE
    else Int.fromString s

  fun parseHmsStrict (s : string) : (int * int * int) option =
    if String.size s <> 8 orelse String.sub (s, 2) <> #":" orelse String.sub (s, 5) <> #":" then NONE
    else
      case (parseExactDigits (String.substring (s, 0, 2), 2),
            parseExactDigits (String.substring (s, 3, 2), 2),
            parseExactDigits (String.substring (s, 6, 2), 2)) of
        (SOME h, SOME m, SOME sec) =>
          if h >= 0 andalso h <= 23 andalso m >= 0 andalso m <= 59 andalso sec >= 0 andalso sec <= 59 then SOME (h, m, sec)
          else NONE
      | _ => NONE

  fun buildHttpInstant (y, m, d, hh, mm, ss) : DateTime.instant option =
    (let
       val cd = CivilDate.fromYmd {year = y, month = m, day = d}
       val tod = TimeOfDay.fromHms {hour = hh, minute = mm, second = ss}
     in SOME (DateTime.instantFromUtcPlain (DateTime.makePlain (cd, tod))) end)
    handle _ => NONE

  fun trimHttpWs (s : string) : string =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t"
      fun lo i = if i < n andalso isWs (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isWs (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun fromHttpDate (raw : string) : DateTime.instant option =
    if String.size raw > maxInputChars then NONE
    else
      let
        val s = trimHttpWs raw
        val n = String.size s
      fun isDay3 x = List.exists (fn d => d = x) ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
      fun isDayFull x = List.exists (fn d => d = x) ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    in
      (* 1. IMF-fixdate: "Sun, 06 Nov 1994 08:49:37 GMT" (exact 29 chars) *)
      if n = 29 andalso String.sub (s, 3) = #"," andalso String.sub (s, 4) = #" "
         andalso String.sub (s, 7) = #" " andalso String.sub (s, 11) = #" "
         andalso String.sub (s, 16) = #" " andalso String.extract (s, 25, NONE) = " GMT"
         andalso isDay3 (String.substring (s, 0, 3)) then
        (case (parseExactDigits (String.substring (s, 5, 2), 2),
               parseHttpMonth (String.substring (s, 8, 3)),
               parseExactDigits (String.substring (s, 12, 4), 4),
               parseHmsStrict (String.substring (s, 17, 8))) of
           (SOME dd, SOME mm, SOME yy, SOME (h, mi, sec)) => buildHttpInstant (yy, mm, dd, h, mi, sec)
         | _ => NONE)
      else
        (* 2. Obsolete RFC 850: "Sunday, 06-Nov-94 08:49:37 GMT" *)
        case String.tokens (fn c => c = #" ") s of
          [dayComma, dmy, hms, "GMT"] =>
            if String.size dayComma >= 2 andalso String.sub (dayComma, String.size dayComma - 1) = #","
               andalso isDayFull (String.substring (dayComma, 0, String.size dayComma - 1)) then
              (case String.fields (fn c => c = #"-") dmy of
                 [ddS, monS, yyS] =>
                   (case (parseExactDigits (ddS, 2), parseHttpMonth monS, parseExactDigits (yyS, 2), parseHmsStrict hms) of
                      (SOME dd, SOME mm, SOME yy2, SOME (h, mi, sec)) =>
                        let val yFull = if yy2 >= 70 then 1900 + yy2 else 2000 + yy2
                        in buildHttpInstant (yFull, mm, dd, h, mi, sec) end
                    | _ => NONE)
               | _ => NONE)
            else NONE
        (* 3. ANSI C asctime(): "Sun Nov  6 08:49:37 1994" *)
        | [day3, monS, ddS, hms, yyS] =>
            if isDay3 day3 andalso (String.size ddS = 1 orelse String.size ddS = 2) andalso CharVector.all Char.isDigit ddS then
              (case (parseHttpMonth monS, Int.fromString ddS, parseHmsStrict hms, parseExactDigits (yyS, 4)) of
                 (SOME mm, SOME dd, SOME (h, mi, sec), SOME yy) => buildHttpInstant (yy, mm, dd, h, mi, sec)
               | _ => NONE)
            else NONE
        | _ => NONE
    end
end
