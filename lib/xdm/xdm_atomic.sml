(* XSD 1.1 Part 2 built-in atomic types, 7-property proleptic Gregorian
   date/time & duration arithmetic, F&O 3.1 casting, and exact op:same-key
   equivalence (docs/plans/lib/xml-part2.md, M4). *)

(* Implements: XDM_ATOMIC *)
structure XdmAtomic :> XDM_ATOMIC =
struct
  val xsNamespace = "http://www.w3.org/2001/XMLSchema"

  type date_time = {
    year : IntInf.int option,
    month : int option,
    day : int option,
    hour : int option,
    minute : int option,
    second : XdmDecimal.decimal option,
    tzMinutes : int option
  }

  type duration = {
    months : IntInf.int,
    seconds : XdmDecimal.decimal
  }

  datatype builtin_type =
      AnyAtomicType
    | UntypedAtomic
    | String | NormalizedString | Token | Language
    | Nmtoken | Name | NCName | Id | IdRef | Entity
    | Boolean
    | Decimal | Integer
    | NonPositiveInteger | NegativeInteger | Long | Int | Short | Byte
    | NonNegativeInteger | UnsignedLong | UnsignedInt | UnsignedShort | UnsignedByte | PositiveInteger
    | Float
    | Double
    | Duration | YearMonthDuration | DayTimeDuration
    | DateTime | DateTimeStamp | Date | Time
    | GYearMonth | GYear | GMonthDay | GDay | GMonth
    | HexBinary | Base64Binary
    | AnyURI
    | QName
    | Notation

  datatype primitive_val =
      AUntyped of string
    | AString of string
    | ABool of bool
    | ADecimal of XdmDecimal.decimal
    | AInteger of IntInf.int
    | AFloat of Real32.real
    | ADouble of real
    | ADuration of duration
    | ADateTime of date_time
    | ADate of date_time
    | ATime of date_time
    | AGYearMonth of date_time
    | AGYear of date_time
    | AGMonthDay of date_time
    | AGDay of date_time
    | AGMonth of date_time
    | AHexBinary of Word8Vector.vector
    | ABase64Binary of Word8Vector.vector
    | AAnyURI of string
    | AQName of XmlName.qname
    | ANotation of XmlName.qname

  type atomic = {
    builtin : builtin_type,
    typeName : XmlName.qname option,
    value : primitive_val
  }

  exception CastError of {code : string, message : string}

  fun fail (code : string, msg : string) =
    raise CastError {code = code, message = msg}

  (* ---- Built-in type names and subtype hierarchy ---- *)

  fun builtinName t =
    case t of
      AnyAtomicType => "anyAtomicType"
    | UntypedAtomic => "untypedAtomic"
    | String => "string"
    | NormalizedString => "normalizedString"
    | Token => "token"
    | Language => "language"
    | Nmtoken => "NMTOKEN"
    | Name => "Name"
    | NCName => "NCName"
    | Id => "ID"
    | IdRef => "IDREF"
    | Entity => "ENTITY"
    | Boolean => "boolean"
    | Decimal => "decimal"
    | Integer => "integer"
    | NonPositiveInteger => "nonPositiveInteger"
    | NegativeInteger => "negativeInteger"
    | Long => "long"
    | Int => "int"
    | Short => "short"
    | Byte => "byte"
    | NonNegativeInteger => "nonNegativeInteger"
    | UnsignedLong => "unsignedLong"
    | UnsignedInt => "unsignedInt"
    | UnsignedShort => "unsignedShort"
    | UnsignedByte => "unsignedByte"
    | PositiveInteger => "positiveInteger"
    | Float => "float"
    | Double => "double"
    | Duration => "duration"
    | YearMonthDuration => "yearMonthDuration"
    | DayTimeDuration => "dayTimeDuration"
    | DateTime => "dateTime"
    | DateTimeStamp => "dateTimeStamp"
    | Date => "date"
    | Time => "time"
    | GYearMonth => "gYearMonth"
    | GYear => "gYear"
    | GMonthDay => "gMonthDay"
    | GDay => "gDay"
    | GMonth => "gMonth"
    | HexBinary => "hexBinary"
    | Base64Binary => "base64Binary"
    | AnyURI => "anyURI"
    | QName => "QName"
    | Notation => "NOTATION"

  fun builtinFromName s =
    case s of
      "anyAtomicType" => SOME AnyAtomicType
    | "untypedAtomic" => SOME UntypedAtomic
    | "string" => SOME String
    | "normalizedString" => SOME NormalizedString
    | "token" => SOME Token
    | "language" => SOME Language
    | "NMTOKEN" => SOME Nmtoken
    | "Name" => SOME Name
    | "NCName" => SOME NCName
    | "ID" => SOME Id
    | "IDREF" => SOME IdRef
    | "ENTITY" => SOME Entity
    | "boolean" => SOME Boolean
    | "decimal" => SOME Decimal
    | "integer" => SOME Integer
    | "nonPositiveInteger" => SOME NonPositiveInteger
    | "negativeInteger" => SOME NegativeInteger
    | "long" => SOME Long
    | "int" => SOME Int
    | "short" => SOME Short
    | "byte" => SOME Byte
    | "nonNegativeInteger" => SOME NonNegativeInteger
    | "unsignedLong" => SOME UnsignedLong
    | "unsignedInt" => SOME UnsignedInt
    | "unsignedShort" => SOME UnsignedShort
    | "unsignedByte" => SOME UnsignedByte
    | "positiveInteger" => SOME PositiveInteger
    | "float" => SOME Float
    | "double" => SOME Double
    | "duration" => SOME Duration
    | "yearMonthDuration" => SOME YearMonthDuration
    | "dayTimeDuration" => SOME DayTimeDuration
    | "dateTime" => SOME DateTime
    | "dateTimeStamp" => SOME DateTimeStamp
    | "date" => SOME Date
    | "time" => SOME Time
    | "gYearMonth" => SOME GYearMonth
    | "gYear" => SOME GYear
    | "gMonthDay" => SOME GMonthDay
    | "gDay" => SOME GDay
    | "gMonth" => SOME GMonth
    | "hexBinary" => SOME HexBinary
    | "base64Binary" => SOME Base64Binary
    | "anyURI" => SOME AnyURI
    | "QName" => SOME QName
    | "NOTATION" => SOME Notation
    | _ => NONE

  fun parentType t =
    case t of
      AnyAtomicType => NONE
    | UntypedAtomic => SOME AnyAtomicType
    | String => SOME AnyAtomicType
    | NormalizedString => SOME String
    | Token => SOME NormalizedString
    | Language => SOME Token
    | Nmtoken => SOME Token
    | Name => SOME Token
    | NCName => SOME Name
    | Id => SOME NCName
    | IdRef => SOME NCName
    | Entity => SOME NCName
    | Boolean => SOME AnyAtomicType
    | Decimal => SOME AnyAtomicType
    | Integer => SOME Decimal
    | NonPositiveInteger => SOME Integer
    | NegativeInteger => SOME NonPositiveInteger
    | Long => SOME Integer
    | Int => SOME Long
    | Short => SOME Int
    | Byte => SOME Short
    | NonNegativeInteger => SOME Integer
    | UnsignedLong => SOME NonNegativeInteger
    | UnsignedInt => SOME UnsignedLong
    | UnsignedShort => SOME UnsignedInt
    | UnsignedByte => SOME UnsignedShort
    | PositiveInteger => SOME NonNegativeInteger
    | Float => SOME AnyAtomicType
    | Double => SOME AnyAtomicType
    | Duration => SOME AnyAtomicType
    | YearMonthDuration => SOME Duration
    | DayTimeDuration => SOME Duration
    | DateTime => SOME AnyAtomicType
    | DateTimeStamp => SOME DateTime
    | Date => SOME AnyAtomicType
    | Time => SOME AnyAtomicType
    | GYearMonth => SOME AnyAtomicType
    | GYear => SOME AnyAtomicType
    | GMonthDay => SOME AnyAtomicType
    | GDay => SOME AnyAtomicType
    | GMonth => SOME AnyAtomicType
    | HexBinary => SOME AnyAtomicType
    | Base64Binary => SOME AnyAtomicType
    | AnyURI => SOME AnyAtomicType
    | QName => SOME AnyAtomicType
    | Notation => SOME AnyAtomicType

  fun isSubtypeOf (sub : builtin_type, sup : builtin_type) : bool =
    if sub = sup then true
    else
      case parentType sub of
        NONE => false
      | SOME p => isSubtypeOf (p, sup)

  fun isIntegerType t = isSubtypeOf (t, Integer)
  fun isStringType t = isSubtypeOf (t, String)

  (* ---- Integer bounds ---- *)

  val iZero = IntInf.fromInt 0
  val iOne = IntInf.fromInt 1
  val iFive = IntInf.fromInt 5
  val iTen = IntInf.fromInt 10
  val iTwelve = IntInf.fromInt 12
  val iSixty = IntInf.fromInt 60
  val i3600 = IntInf.fromInt 3600
  val i86400 = IntInf.fromInt 86400

  val minLong = valOf (IntInf.fromString "~9223372036854775808")
  val maxLong = valOf (IntInf.fromString "9223372036854775807")
  val minInt32 = valOf (IntInf.fromString "~2147483648")
  val maxInt32 = valOf (IntInf.fromString "2147483647")
  val minShort = IntInf.fromInt ~32768
  val maxShort = IntInf.fromInt 32767
  val minByte = IntInf.fromInt ~128
  val maxByte = IntInf.fromInt 127
  val maxULong = valOf (IntInf.fromString "18446744073709551615")
  val maxUInt32 = valOf (IntInf.fromString "4294967295")
  val maxUShort = IntInf.fromInt 65535
  val maxUByte = IntInf.fromInt 255

  fun checkIntegerBounds (code : string, t : builtin_type, n : IntInf.int) : unit =
    let
      val ok =
        case t of
          Integer => true
        | NonPositiveInteger => IntInf.<= (n, iZero)
        | NegativeInteger => IntInf.< (n, iZero)
        | Long => IntInf.>= (n, minLong) andalso IntInf.<= (n, maxLong)
        | Int => IntInf.>= (n, minInt32) andalso IntInf.<= (n, maxInt32)
        | Short => IntInf.>= (n, minShort) andalso IntInf.<= (n, maxShort)
        | Byte => IntInf.>= (n, minByte) andalso IntInf.<= (n, maxByte)
        | NonNegativeInteger => IntInf.>= (n, iZero)
        | PositiveInteger => IntInf.> (n, iZero)
        | UnsignedLong => IntInf.>= (n, iZero) andalso IntInf.<= (n, maxULong)
        | UnsignedInt => IntInf.>= (n, iZero) andalso IntInf.<= (n, maxUInt32)
        | UnsignedShort => IntInf.>= (n, iZero) andalso IntInf.<= (n, maxUShort)
        | UnsignedByte => IntInf.>= (n, iZero) andalso IntInf.<= (n, maxUByte)
        | _ => false
    in
      if ok then ()
      else fail (code, "integer value out of range for xs:" ^ builtinName t)
    end

  (* ---- Whitespace helpers ---- *)

  fun isXmlSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  val isAsciiDigit = Ascii.isDigit
  val isAsciiAlpha = Ascii.isAlpha
  val isAsciiAlphaNum = Ascii.isAlphaNum

  fun wsReplace (s : string) : string =
    CharVector.map (fn c => if isXmlSpace c then #" " else c) s

  fun wsCollapse (s : string) : string =
    let
      val n = size s
      fun loop (i, inWs, started, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            if isXmlSpace c then loop (i + 1, true, started, acc)
            else
              let val acc' = if inWs andalso started then c :: #" " :: acc else c :: acc
              in loop (i + 1, false, true, acc') end
          end
    in
      loop (0, false, false, [])
    end

  fun isValidLanguage (s : string) : bool = Bcp47.isXsdLanguage s

  fun validateStringSubtype (t : builtin_type, s : string) : string =
    case t of
      String => s
    | NormalizedString => wsReplace s
    | Token => wsCollapse s
    | Language =>
        let val c = wsCollapse s
        in if isValidLanguage c then c else fail ("FORG0001", "invalid xs:language: " ^ s) end
    | Nmtoken =>
        let val c = wsCollapse s
        in if XmlName.isNmtoken c then c else fail ("FORG0001", "invalid xs:NMTOKEN: " ^ s) end
    | Name =>
        let val c = wsCollapse s
        in if XmlName.isName c then c else fail ("FORG0001", "invalid xs:Name: " ^ s) end
    | NCName =>
        let val c = wsCollapse s
        in if XmlName.isNCName c then c else fail ("FORG0001", "invalid xs:NCName: " ^ s) end
    | Id =>
        let val c = wsCollapse s
        in if XmlName.isNCName c then c else fail ("FORG0001", "invalid xs:ID: " ^ s) end
    | IdRef =>
        let val c = wsCollapse s
        in if XmlName.isNCName c then c else fail ("FORG0001", "invalid xs:IDREF: " ^ s) end
    | Entity =>
        let val c = wsCollapse s
        in if XmlName.isNCName c then c else fail ("FORG0001", "invalid xs:ENTITY: " ^ s) end
    | _ => s

  (* ---- Proleptic Gregorian Calendar (XSD 1.1: year 0000 is valid leap year) ---- *)

  fun isLeapYear (y : IntInf.int) : bool =
    IntInf.sign (IntInf.mod (y, IntInf.fromInt 400)) = 0 orelse
    (IntInf.sign (IntInf.mod (y, IntInf.fromInt 4)) = 0 andalso
     IntInf.sign (IntInf.mod (y, IntInf.fromInt 100)) <> 0)

  fun daysInMonth (y : IntInf.int, m : int) : int =
    case m of
      1 => 31
    | 2 => if isLeapYear y then 29 else 28
    | 3 => 31
    | 4 => 30
    | 5 => 31
    | 6 => 30
    | 7 => 31
    | 8 => 31
    | 9 => 30
    | 10 => 31
    | 11 => 30
    | 12 => 31
    | _ => 0

  (* Howard Hinnant exact proleptic Gregorian day number since 0000-03-01 *)
  fun ymdToDayNum (y : IntInf.int, m : int, d : int) : IntInf.int =
    let
      val y' = if m <= 2 then IntInf.- (y, iOne) else y
      val era = IntInf.div (y', IntInf.fromInt 400)
      val yoe = IntInf.toInt (IntInf.- (y', IntInf.* (era, IntInf.fromInt 400)))
      val mp = if m > 2 then m - 3 else m + 9
      val doy = (153 * mp + 2) div 5 + d - 1
      val doe = yoe * 365 + yoe div 4 - yoe div 100 + doy
    in
      IntInf.+ (IntInf.* (era, IntInf.fromInt 146097), IntInf.fromInt doe)
    end

  fun dayNumToYmd (z : IntInf.int) : IntInf.int * int * int =
    let
      val era = IntInf.div (z, IntInf.fromInt 146097)
      val doe = IntInf.toInt (IntInf.- (z, IntInf.* (era, IntInf.fromInt 146097)))
      val yoe = (doe - doe div 1460 + doe div 36524 - doe div 146096) div 365
      val y = IntInf.+ (IntInf.fromInt yoe, IntInf.* (era, IntInf.fromInt 400))
      val doy = doe - (365 * yoe + yoe div 4 - yoe div 100)
      val mp = (5 * doy + 2) div 153
      val d = doy - (153 * mp + 2) div 5 + 1
      val m = if mp < 10 then mp + 3 else mp - 9
      val y' = if m <= 2 then IntInf.+ (y, iOne) else y
    in
      (y', m, d)
    end

  (* ---- Date/Time lexical parsing ---- *)

  fun parseFixed2 (s : string, i : int) : int option =
    if i + 2 > size s then NONE
    else
      let
        val c0 = String.sub (s, i)
        val c1 = String.sub (s, i + 1)
      in
        if isAsciiDigit c0 andalso isAsciiDigit c1 then
          SOME ((Char.ord c0 - Char.ord #"0") * 10 + (Char.ord c1 - Char.ord #"0"))
        else NONE
      end

  fun parseYearAt (s : string, i : int) : (IntInf.int * int) option =
    let
      val n = size s
      val (neg, start) =
        if i < n andalso String.sub (s, i) = #"-" then (true, i + 1) else (false, i)
      fun scan j =
        if j < n andalso isAsciiDigit (String.sub (s, j)) then scan (j + 1) else j
      val stop = scan start
      val len = stop - start
    in
      if len < 4 then NONE
      else if len > 4 andalso String.sub (s, start) = #"0" then NONE
      else if len > 20 then
        fail ("FODT0001", "year value exceeds supported precision")
      else
        case IntInf.fromString (String.substring (s, start, len)) of
          NONE => NONE
        | SOME yMag => SOME (if neg then IntInf.~ yMag else yMag, stop)
    end

  fun parseTzAt (s : string, i : int) : int option option =
    (* NONE = syntax error; SOME NONE = no tz; SOME (SOME mins) = valid tz *)
    let val n = size s
    in
      if i = n then SOME NONE
      else if String.sub (s, i) = #"Z" andalso i + 1 = n then SOME (SOME 0)
      else if (String.sub (s, i) = #"+" orelse String.sub (s, i) = #"-") andalso i + 6 = n then
        let val sign = if String.sub (s, i) = #"-" then ~1 else 1
        in
          if String.sub (s, i + 3) <> #":" then NONE
          else
            case (parseFixed2 (s, i + 1), parseFixed2 (s, i + 4)) of
              (SOME hh, SOME mm) =>
                if (hh >= 0 andalso hh <= 13 andalso mm >= 0 andalso mm <= 59) orelse
                   (hh = 14 andalso mm = 0)
                then SOME (SOME (sign * (hh * 60 + mm)))
                else NONE
            | _ => NONE
        end
      else NONE
    end

  fun parseTimeAt (s : string, i : int) : (int * int * XdmDecimal.decimal * bool * int) option =
    (* returns (hh, mm, sec, is24, nextPos) *)
    let val n = size s
    in
      if i + 8 > n then NONE
      else if String.sub (s, i + 2) <> #":" orelse String.sub (s, i + 5) <> #":" then NONE
      else
        case (parseFixed2 (s, i), parseFixed2 (s, i + 3), parseFixed2 (s, i + 6)) of
          (SOME hh, SOME mm, SOME ssInt) =>
            let
              val p0 = i + 8
              val (secOpt, p1) =
                if p0 < n andalso String.sub (s, p0) = #"." then
                  let
                    fun scan j =
                      if j < n andalso isAsciiDigit (String.sub (s, j)) then scan (j + 1) else j
                    val stop = scan (p0 + 1)
                  in
                    if stop = p0 + 1 then (NONE, stop)
                    else
                      let
                        val fracStr = String.substring (s, p0, stop - p0)
                        val parsedSec =
                          XdmDecimal.fromString (Int.toString ssInt ^ fracStr)
                          handle XdmDecimal.DecimalOverflow =>
                            fail ("FODT0001", "fractional seconds precision overflow")
                      in
                        (parsedSec, stop)
                      end
                  end
                else (SOME (XdmDecimal.fromInt ssInt), p0)
            in
              case secOpt of
                NONE => NONE
              | SOME sec =>
                  if hh = 24 then
                    if mm = 0 andalso XdmDecimal.compare (sec, XdmDecimal.zero) = EQUAL then
                      SOME (0, 0, XdmDecimal.zero, true, p1)
                    else NONE
                  else if hh >= 0 andalso hh <= 23 andalso mm >= 0 andalso mm <= 59 andalso
                          ssInt >= 0 andalso ssInt <= 59
                  then SOME (hh, mm, sec, false, p1)
                  else NONE
            end
        | _ => NONE
    end

  fun parseDateTimeLex (requireTz : bool, raw : string) : date_time =
    let
      val s = wsCollapse raw
      val n = size s
      fun bad () = fail ("FORG0001", "invalid xs:dateTime: " ^ raw)
    in
      case parseYearAt (s, 0) of
        NONE => bad ()
      | SOME (y, p1) =>
          if p1 + 6 >= n orelse String.sub (s, p1) <> #"-" orelse
             String.sub (s, p1 + 3) <> #"-" orelse String.sub (s, p1 + 6) <> #"T"
          then bad ()
          else
            case (parseFixed2 (s, p1 + 1), parseFixed2 (s, p1 + 4)) of
              (SOME mo, SOME da) =>
                if mo < 1 orelse mo > 12 orelse da < 1 orelse da > daysInMonth (y, mo) then bad ()
                else
                  (case parseTimeAt (s, p1 + 7) of
                     NONE => bad ()
                   | SOME (hh, mm, sec, is24, p2) =>
                       (case parseTzAt (s, p2) of
                          NONE => bad ()
                        | SOME tz =>
                            if requireTz andalso not (isSome tz) then
                              fail ("FORG0001", "xs:dateTimeStamp requires an explicit timezone: " ^ raw)
                            else
                              let
                                val (y', mo', da') =
                                  if is24 then dayNumToYmd (IntInf.+ (ymdToDayNum (y, mo, da), iOne))
                                  else (y, mo, da)
                              in
                                {year = SOME y', month = SOME mo', day = SOME da',
                                 hour = SOME hh, minute = SOME mm, second = SOME sec,
                                 tzMinutes = tz}
                              end))
            | _ => bad ()
    end

  fun parseDateLex (raw : string) : date_time =
    let
      val s = wsCollapse raw
      val n = size s
      fun bad () = fail ("FORG0001", "invalid xs:date: " ^ raw)
    in
      case parseYearAt (s, 0) of
        NONE => bad ()
      | SOME (y, p1) =>
          if p1 + 6 > n orelse String.sub (s, p1) <> #"-" orelse String.sub (s, p1 + 3) <> #"-"
          then bad ()
          else
            case (parseFixed2 (s, p1 + 1), parseFixed2 (s, p1 + 4), parseTzAt (s, p1 + 6)) of
              (SOME mo, SOME da, SOME tz) =>
                if mo < 1 orelse mo > 12 orelse da < 1 orelse da > daysInMonth (y, mo) then bad ()
                else
                  {year = SOME y, month = SOME mo, day = SOME da,
                   hour = NONE, minute = NONE, second = NONE, tzMinutes = tz}
            | _ => bad ()
    end

  fun parseTimeLex (raw : string) : date_time =
    let
      val s = wsCollapse raw
      fun bad () = fail ("FORG0001", "invalid xs:time: " ^ raw)
    in
      case parseTimeAt (s, 0) of
        NONE => bad ()
      | SOME (hh, mm, sec, _, p1) =>
          (case parseTzAt (s, p1) of
             NONE => bad ()
           | SOME tz =>
               {year = NONE, month = NONE, day = NONE,
                hour = SOME hh, minute = SOME mm, second = SOME sec, tzMinutes = tz})
    end

  fun parseGYearMonthLex (raw : string) : date_time =
    let
      val s = wsCollapse raw
      val n = size s
      fun bad () = fail ("FORG0001", "invalid xs:gYearMonth: " ^ raw)
    in
      case parseYearAt (s, 0) of
        NONE => bad ()
      | SOME (y, p1) =>
          if p1 + 3 > n orelse String.sub (s, p1) <> #"-" then bad ()
          else
            case (parseFixed2 (s, p1 + 1), parseTzAt (s, p1 + 3)) of
              (SOME mo, SOME tz) =>
                if mo < 1 orelse mo > 12 then bad ()
                else
                  {year = SOME y, month = SOME mo, day = NONE,
                   hour = NONE, minute = NONE, second = NONE, tzMinutes = tz}
            | _ => bad ()
    end

  fun parseGYearLex (raw : string) : date_time =
    let
      val s = wsCollapse raw
      fun bad () = fail ("FORG0001", "invalid xs:gYear: " ^ raw)
    in
      case parseYearAt (s, 0) of
        NONE => bad ()
      | SOME (y, p1) =>
          (case parseTzAt (s, p1) of
             NONE => bad ()
           | SOME tz =>
               {year = SOME y, month = NONE, day = NONE,
                hour = NONE, minute = NONE, second = NONE, tzMinutes = tz})
    end

  fun parseGMonthDayLex (raw : string) : date_time =
    let
      val s = wsCollapse raw
      val n = size s
      fun bad () = fail ("FORG0001", "invalid xs:gMonthDay: " ^ raw)
    in
      if n < 7 orelse String.sub (s, 0) <> #"-" orelse String.sub (s, 1) <> #"-" orelse
         String.sub (s, 4) <> #"-"
      then bad ()
      else
        case (parseFixed2 (s, 2), parseFixed2 (s, 5), parseTzAt (s, 7)) of
          (SOME mo, SOME da, SOME tz) =>
            if mo < 1 orelse mo > 12 orelse da < 1 orelse da > daysInMonth (IntInf.fromInt 2000, mo)
            then bad ()
            else
              {year = NONE, month = SOME mo, day = SOME da,
               hour = NONE, minute = NONE, second = NONE, tzMinutes = tz}
        | _ => bad ()
    end

  fun parseGDayLex (raw : string) : date_time =
    let
      val s = wsCollapse raw
      val n = size s
      fun bad () = fail ("FORG0001", "invalid xs:gDay: " ^ raw)
    in
      if n < 5 orelse String.sub (s, 0) <> #"-" orelse String.sub (s, 1) <> #"-" orelse
         String.sub (s, 2) <> #"-"
      then bad ()
      else
        case (parseFixed2 (s, 3), parseTzAt (s, 5)) of
          (SOME da, SOME tz) =>
            if da < 1 orelse da > 31 then bad ()
            else
              {year = NONE, month = NONE, day = SOME da,
               hour = NONE, minute = NONE, second = NONE, tzMinutes = tz}
        | _ => bad ()
    end

  fun parseGMonthLex (raw : string) : date_time =
    let
      val s = wsCollapse raw
      val n = size s
      fun bad () = fail ("FORG0001", "invalid xs:gMonth: " ^ raw)
    in
      if n < 4 orelse String.sub (s, 0) <> #"-" orelse String.sub (s, 1) <> #"-"
      then bad ()
      else
        case (parseFixed2 (s, 2), parseTzAt (s, 4)) of
          (SOME mo, SOME tz) =>
            if mo < 1 orelse mo > 12 then bad ()
            else
              {year = NONE, month = SOME mo, day = NONE,
               hour = NONE, minute = NONE, second = NONE, tzMinutes = tz}
        | _ => bad ()
    end

  (* ---- Duration lexical parsing ---- *)

  fun parseDurationLex (kind : builtin_type, raw : string) : duration =
    let
      val s = wsCollapse raw
      val n = size s
      fun bad () = fail ("FORG0001", "invalid xs:" ^ builtinName kind ^ ": " ^ raw)
      val (neg, p0) =
        if n > 0 andalso String.sub (s, 0) = #"-" then (true, 1) else (false, 0)
    in
      if p0 >= n orelse String.sub (s, p0) <> #"P" then bad ()
      else
        let
          fun scanInt i =
            let
              fun go j =
                if j < n andalso isAsciiDigit (String.sub (s, j)) then go (j + 1) else j
              val stop = go i
              fun skipZ k =
                if k < stop andalso String.sub (s, k) = #"0" then skipZ (k + 1) else k
            in
              if stop = i then NONE
              else
                let val nz = skipZ i
                in
                  if stop - nz > 30 then
                    fail ("FODT0002", "duration integer component overflow")
                  else if nz = stop then SOME (iZero, stop)
                  else
                    case IntInf.fromString (String.substring (s, nz, stop - nz)) of
                      NONE => NONE
                    | SOME v => SOME (v, stop)
                end
            end
          fun scanDec i =
            let
              fun go j =
                if j < n andalso isAsciiDigit (String.sub (s, j)) then go (j + 1) else j
              val p1 = go i
              fun parseD sub =
                XdmDecimal.fromString sub
                handle XdmDecimal.DecimalOverflow =>
                  fail ("FODT0002", "duration seconds precision overflow")
            in
              if p1 = i then NONE
              else if p1 < n andalso String.sub (s, p1) = #"." then
                let val p2 = go (p1 + 1)
                in
                  if p2 = p1 + 1 then NONE
                  else
                    case parseD (String.substring (s, i, p2 - i)) of
                      NONE => NONE
                    | SOME d => SOME (d, p2)
                end
              else
                case parseD (String.substring (s, i, p1 - i)) of
                  NONE => NONE
                | SOME d => SOME (d, p1)
            end
          (* State ranks: 0=start, 1=after Y, 2=after M, 3=after D, 4=after T, 5=after H, 6=after TM, 7=after S *)
          fun loop (i, rank, sawAny, sawTime, monthsAcc, secsAcc) =
            if i = n then
              if not sawAny then bad ()
              else if rank >= 4 andalso not sawTime then bad ()
              else
                let
                  val m = if neg then IntInf.~ monthsAcc else monthsAcc
                  val sc = if neg then XdmDecimal.neg secsAcc else secsAcc
                in
                  {months = m, seconds = sc}
                end
            else if String.sub (s, i) = #"T" then
              if rank >= 4 orelse kind = YearMonthDuration then bad ()
              else loop (i + 1, 4, sawAny, false, monthsAcc, secsAcc)
            else if rank >= 4 then
              (* Time part: H, M, S *)
              case scanDec i of
                NONE => bad ()
              | SOME (d, j) =>
                  if j >= n then bad ()
                  else
                    let val tag = String.sub (s, j)
                    in
                      if tag = #"S" andalso rank < 7 then
                        loop (j + 1, 7, true, true, monthsAcc, XdmDecimal.add (secsAcc, d))
                      else if tag = #"H" andalso rank < 5 then
                        (case scanInt i of
                           SOME (h, jh) =>
                             if jh = j then
                               let val hSec = XdmDecimal.fromIntInf (IntInf.* (h, i3600))
                               in loop (j + 1, 5, true, true, monthsAcc, XdmDecimal.add (secsAcc, hSec)) end
                             else bad ()
                         | NONE => bad ())
                      else if tag = #"M" andalso rank < 6 then
                        (case scanInt i of
                           SOME (m, jm) =>
                             if jm = j then
                               let val mSec = XdmDecimal.fromIntInf (IntInf.* (m, iSixty))
                               in loop (j + 1, 6, true, true, monthsAcc, XdmDecimal.add (secsAcc, mSec)) end
                             else bad ()
                         | NONE => bad ())
                      else bad ()
                    end
            else
              (* Date part: Y, M, D *)
              case scanInt i of
                NONE => bad ()
              | SOME (v, j) =>
                  if j >= n then bad ()
                  else
                    case String.sub (s, j) of
                      #"Y" =>
                        if rank < 1 andalso kind <> DayTimeDuration then
                          loop (j + 1, 1, true, sawTime, IntInf.+ (monthsAcc, IntInf.* (v, iTwelve)), secsAcc)
                        else bad ()
                    | #"M" =>
                        if rank < 2 andalso kind <> DayTimeDuration then
                          loop (j + 1, 2, true, sawTime, IntInf.+ (monthsAcc, v), secsAcc)
                        else bad ()
                    | #"D" =>
                        if rank < 3 andalso kind <> YearMonthDuration then
                          let val dSec = XdmDecimal.fromIntInf (IntInf.* (v, i86400))
                          in loop (j + 1, 3, true, sawTime, monthsAcc, XdmDecimal.add (secsAcc, dSec)) end
                        else bad ()
                    | _ => bad ()
        in
          loop (p0 + 1, 0, false, false, iZero, XdmDecimal.zero)
        end
    end

  (* ---- Float & Double lexical parsing and canonical formatting ---- *)

  fun isValidXsdFloatLex (s : string) : bool =
    let
      val n = size s
      val pos0 =
        if n > 0 andalso (String.sub (s, 0) = #"+" orelse String.sub (s, 0) = #"-") then 1 else 0
      fun scanDigits i =
        if i < n andalso isAsciiDigit (String.sub (s, i)) then scanDigits (i + 1) else i
      val pos1 = scanDigits pos0
      val (pos2, hasFrac) =
        if pos1 < n andalso String.sub (s, pos1) = #"." then
          let val p = scanDigits (pos1 + 1)
          in (p, p > pos1 + 1) end
        else (pos1, false)
      val hasInt = pos1 > pos0
    in
      if not (hasInt orelse hasFrac) then false
      else if pos2 = n then true
      else if String.sub (s, pos2) = #"e" orelse String.sub (s, pos2) = #"E" then
        let
          val e0 =
            if pos2 + 1 < n andalso
               (String.sub (s, pos2 + 1) = #"+" orelse String.sub (s, pos2 + 1) = #"-")
            then pos2 + 2 else pos2 + 1
          val e1 = scanDigits e0
        in
          e1 > e0 andalso e1 = n
        end
      else false
    end

  (* SML Real.scan stops before '.' if no fractional digit follows (e.g. "1.e2"),
     so insert '0' after a trailing dot before end-of-string or 'e'/'E'. *)
  fun normalizeXsdFloatForScan (s : string) : string =
    let
      val n = size s
      fun findDot i =
        if i >= n then NONE
        else if String.sub (s, i) = #"." then SOME i
        else findDot (i + 1)
    in
      case findDot 0 of
        NONE => s
      | SOME dot =>
          if dot + 1 >= n then s ^ "0"
          else
            let val nxt = String.sub (s, dot + 1)
            in
              if nxt = #"e" orelse nxt = #"E" then
                String.substring (s, 0, dot + 1) ^ "0" ^ String.extract (s, dot + 1, NONE)
              else s
            end
    end

  fun parseDoubleLex (raw : string) : real =
    let val s = wsCollapse raw
    in
      if s = "INF" orelse s = "+INF" then Real.posInf
      else if s = "-INF" then Real.negInf
      else if s = "NaN" then Real./ (0.0, 0.0)
      else if not (isValidXsdFloatLex s) then
        fail ("FORG0001", "invalid xs:double: " ^ raw)
      else
        case Real.fromString (normalizeXsdFloatForScan s) of
          NONE => fail ("FORG0001", "invalid xs:double: " ^ raw)
        | SOME r =>
            if Real.== (r, 0.0) andalso size s > 0 andalso String.sub (s, 0) = #"-" then
              Real.~ 0.0
            else r
    end

  fun parseFloatLex (raw : string) : Real32.real =
    let val s = wsCollapse raw
    in
      if s = "INF" orelse s = "+INF" then Real32.posInf
      else if s = "-INF" then Real32.negInf
      else if s = "NaN" then Real32./ (Real32.fromInt 0, Real32.fromInt 0)
      else if not (isValidXsdFloatLex s) then
        fail ("FORG0001", "invalid xs:float: " ^ raw)
      else
        case Real32.fromString (normalizeXsdFloatForScan s) of
          NONE => fail ("FORG0001", "invalid xs:float: " ^ raw)
        | SOME r =>
            if Real32.== (r, Real32.fromInt 0) andalso size s > 0 andalso String.sub (s, 0) = #"-" then
              Real32.~ (Real32.fromInt 0)
            else r
    end

  fun intToAscii (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun formatDecimalApproxXPath ({sign, digits, exp, ...} : IEEEReal.decimal_approx) : string =
    let
      fun stripTrailingZero ds =
        let
          fun drop [] = []
            | drop (0 :: rest) = drop rest
            | drop xs = xs
        in
          List.rev (drop (List.rev ds))
        end
      val ds = stripTrailingZero digits
      val signStr = if sign then "-" else ""
      fun digitChar d = Char.chr (Char.ord #"0" + d)
      val dStr = String.implode (List.map digitChar ds)
      val len = size dStr
    in
      if len = 0 then if sign then "-0" else "0"
      else if exp >= ~5 andalso exp <= 6 then
        (* Fixed decimal notation without scientific notation *)
        if exp >= len then
          signStr ^ dStr ^ String.implode (List.tabulate (exp - len, fn _ => #"0"))
        else if exp > 0 then
          signStr ^ String.substring (dStr, 0, exp) ^ "." ^ String.extract (dStr, exp, NONE)
        else
          signStr ^ "0." ^ String.implode (List.tabulate (~exp, fn _ => #"0")) ^ dStr
      else
        (* Scientific notation: d1(.d2...dn)?Eexp' *)
        let
          val headStr = String.substring (dStr, 0, 1)
          val tailStr = if len > 1 then "." ^ String.extract (dStr, 1, NONE) else ""
          val sciExp = exp - 1
        in
          signStr ^ headStr ^ tailStr ^ "E" ^ intToAscii sciExp
        end
    end

  fun formatDoubleCanonical (r : real) : string =
    if Real.isNan r then "NaN"
    else if not (Real.isFinite r) then if Real.signBit r then "-INF" else "INF"
    else if Real.== (r, 0.0) then if Real.signBit r then "-0" else "0"
    else formatDecimalApproxXPath (Real.toDecimal r)

  fun formatFloatCanonical (r : Real32.real) : string =
    if Real32.isNan r then "NaN"
    else if not (Real32.isFinite r) then if Real32.signBit r then "-INF" else "INF"
    else if Real32.== (r, Real32.fromInt 0) then if Real32.signBit r then "-0" else "0"
    else formatDecimalApproxXPath (Real32.toDecimal r)

  fun real32ToDecimal (r : Real32.real) : XdmDecimal.decimal option =
    if not (Real32.isFinite r) then NONE
    else if Real32.== (r, Real32.fromInt 0) then SOME XdmDecimal.zero
    else
      let
        val {sign, digits, exp, ...} = Real32.toDecimal r
        fun digitChar d = Char.chr (Char.ord #"0" + d)
        val ds = String.implode (List.map digitChar digits)
        val len = size ds
        val signStr = if sign then "-" else ""
        val decStr =
          if len = 0 then "0"
          else if exp >= len then
            signStr ^ ds ^ String.implode (List.tabulate (exp - len, fn _ => #"0"))
          else if exp > 0 then
            signStr ^ String.substring (ds, 0, exp) ^ "." ^ String.extract (ds, exp, NONE)
          else
            signStr ^ "0." ^ String.implode (List.tabulate (~exp, fn _ => #"0")) ^ ds
      in
        XdmDecimal.fromString decStr
      end

  (* ---- HexBinary and Base64Binary ---- *)

  fun parseHexBinary (raw : string) : Word8Vector.vector =
    case Hex.decode (wsCollapse raw) of
      SOME bv => bv
    | NONE => fail ("FORG0001", "invalid xs:hexBinary: " ^ raw)

  fun formatHexBinary (bv : Word8Vector.vector) : string =
    Hex.encodeUpper bv

  fun parseBase64Binary (raw : string) : Word8Vector.vector =
    case Base64.decode raw of
      SOME bv => bv
    | NONE => fail ("FORG0001", "invalid xs:base64Binary: " ^ raw)

  fun formatBase64Binary (bv : Word8Vector.vector) : string =
    Base64.encode bv

  (* ---- Integer lexical parsing ---- *)

  fun parseIntegerLex (t : builtin_type, raw : string) : IntInf.int =
    let
      val s = wsCollapse raw
      val n = size s
      fun bad () = fail ("FORG0001", "invalid xs:" ^ builtinName t ^ ": " ^ raw)
    in
      if n = 0 then bad ()
      else
        let
          val (neg, p0) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun allDigits i =
            if i >= n then true
            else isAsciiDigit (String.sub (s, i)) andalso allDigits (i + 1)
          fun skipZeros i =
            if i < n andalso String.sub (s, i) = #"0" then skipZeros (i + 1) else i
          fun isBoundedIntType ty =
            case ty of
              Long => true | Int => true | Short => true | Byte => true
            | UnsignedLong => true | UnsignedInt => true | UnsignedShort => true | UnsignedByte => true
            | _ => false
        in
          if p0 >= n orelse not (allDigits p0) then bad ()
          else
            let
              val nz = skipZeros p0
              val sigLen = n - nz
            in
              if sigLen = 0 then (checkIntegerBounds ("FORG0001", t, iZero); iZero)
              else if isBoundedIntType t andalso sigLen > 20 then
                fail ("FORG0001", "integer value out of range for xs:" ^ builtinName t)
              else if sigLen > 100000 then
                fail ("FOCA0003", "integer lexical representation exceeds precision limit")
              else
                case IntInf.fromString (String.extract (s, nz, NONE)) of
                  NONE => bad ()
                | SOME vMag =>
                    let val v = if neg then IntInf.~ vMag else vMag
                    in checkIntegerBounds ("FORG0001", t, v); v end
            end
        end
    end

  (* ---- mkAtomic & parseLexical ---- *)

  fun isValidTzOpt (tz : int option) : bool =
    case tz of
      NONE => true
    | SOME m => m >= ~840 andalso m <= 840

  fun isValidTimeParts (hh : int, mm : int, sec : XdmDecimal.decimal) : bool =
    hh >= 0 andalso hh <= 23 andalso mm >= 0 andalso mm <= 59 andalso
    XdmDecimal.compare (sec, XdmDecimal.zero) <> LESS andalso
    XdmDecimal.compare (sec, XdmDecimal.fromInt 60) = LESS

  fun checkStringSubtypeExact (t : builtin_type, s : string) : unit =
    let
      val ok =
        case t of
          String => true
        | NormalizedString => s = wsReplace s
        | Token => s = wsCollapse s
        | Language => s = wsCollapse s andalso isValidLanguage s
        | Nmtoken => s = wsCollapse s andalso XmlName.isNmtoken s
        | Name => s = wsCollapse s andalso XmlName.isName s
        | NCName => s = wsCollapse s andalso XmlName.isNCName s
        | Id => s = wsCollapse s andalso XmlName.isNCName s
        | IdRef => s = wsCollapse s andalso XmlName.isNCName s
        | Entity => s = wsCollapse s andalso XmlName.isNCName s
        | _ => false
    in
      if ok then ()
      else fail ("FORG0001", "invalid value for xs:" ^ builtinName t ^ ": " ^ s)
    end

  fun mkAtomic (t : builtin_type, v : primitive_val) : atomic =
    let
      val ok =
        case (t, v) of
          (UntypedAtomic, AUntyped _) => true
        | (Boolean, ABool _) => true
        | (Decimal, ADecimal _) => true
        | (Float, AFloat _) => true
        | (Double, ADouble _) => true
        | (Duration, ADuration {months, seconds}) =>
            let
              val ms = IntInf.sign months
              val ss =
                case XdmDecimal.compare (seconds, XdmDecimal.zero) of
                  LESS => ~1 | EQUAL => 0 | GREATER => 1
            in
              if (ms > 0 andalso ss < 0) orelse (ms < 0 andalso ss > 0) then
                fail ("FORG0001", "xs:duration cannot mix positive and negative components")
              else true
            end
        | (YearMonthDuration, ADuration {seconds, ...}) =>
            XdmDecimal.compare (seconds, XdmDecimal.zero) = EQUAL
        | (DayTimeDuration, ADuration {months, ...}) => IntInf.sign months = 0
        | (DateTime, ADateTime {year = SOME y, month = SOME mo, day = SOME da,
                                hour = SOME hh, minute = SOME mm, second = SOME sec, tzMinutes}) =>
            mo >= 1 andalso mo <= 12 andalso da >= 1 andalso da <= daysInMonth (y, mo) andalso
            isValidTimeParts (hh, mm, sec) andalso isValidTzOpt tzMinutes
        | (DateTimeStamp, ADateTime {year = SOME y, month = SOME mo, day = SOME da,
                                     hour = SOME hh, minute = SOME mm, second = SOME sec,
                                     tzMinutes = SOME tz}) =>
            mo >= 1 andalso mo <= 12 andalso da >= 1 andalso da <= daysInMonth (y, mo) andalso
            isValidTimeParts (hh, mm, sec) andalso tz >= ~840 andalso tz <= 840
        | (Date, ADate {year = SOME y, month = SOME mo, day = SOME da, tzMinutes, ...}) =>
            mo >= 1 andalso mo <= 12 andalso da >= 1 andalso da <= daysInMonth (y, mo) andalso
            isValidTzOpt tzMinutes
        | (Time, ATime {hour = SOME hh, minute = SOME mm, second = SOME sec, tzMinutes, ...}) =>
            isValidTimeParts (hh, mm, sec) andalso isValidTzOpt tzMinutes
        | (GYearMonth, AGYearMonth {year = SOME _, month = SOME mo, tzMinutes, ...}) =>
            mo >= 1 andalso mo <= 12 andalso isValidTzOpt tzMinutes
        | (GYear, AGYear {year = SOME _, tzMinutes, ...}) =>
            isValidTzOpt tzMinutes
        | (GMonthDay, AGMonthDay {month = SOME mo, day = SOME da, tzMinutes, ...}) =>
            mo >= 1 andalso mo <= 12 andalso da >= 1 andalso da <= daysInMonth (IntInf.fromInt 2000, mo) andalso
            isValidTzOpt tzMinutes
        | (GDay, AGDay {day = SOME da, tzMinutes, ...}) =>
            da >= 1 andalso da <= 31 andalso isValidTzOpt tzMinutes
        | (GMonth, AGMonth {month = SOME mo, tzMinutes, ...}) =>
            mo >= 1 andalso mo <= 12 andalso isValidTzOpt tzMinutes
        | (HexBinary, AHexBinary _) => true
        | (Base64Binary, ABase64Binary _) => true
        | (AnyURI, AAnyURI _) => true
        | (QName, AQName _) => true
        | (Notation, ANotation _) => true
        | (_, AString s) =>
            if isStringType t then (checkStringSubtypeExact (t, s); true)
            else false
        | (_, AInteger n) =>
            if isIntegerType t then (checkIntegerBounds ("FORG0001", t, n); true)
            else false
        | _ => false
    in
      if ok then {builtin = t, typeName = NONE, value = v}
      else fail ("XPTY0004", "incompatible payload for xs:" ^ builtinName t)
    end

  fun parseLexical (t : builtin_type, raw : string) : atomic =
    case t of
      AnyAtomicType => fail ("XPST0080", "cannot parse abstract xs:anyAtomicType")
    | Notation => fail ("XPST0080", "cannot construct xs:NOTATION directly")
    | UntypedAtomic => {builtin = UntypedAtomic, typeName = NONE, value = AUntyped raw}
    | Boolean =>
        let val c = wsCollapse raw
        in
          if c = "true" orelse c = "1" then
            {builtin = Boolean, typeName = NONE, value = ABool true}
          else if c = "false" orelse c = "0" then
            {builtin = Boolean, typeName = NONE, value = ABool false}
          else fail ("FORG0001", "invalid xs:boolean: " ^ raw)
        end
    | Decimal =>
        (let val dOpt = XdmDecimal.fromString raw
         in
           case dOpt of
             SOME d => {builtin = Decimal, typeName = NONE, value = ADecimal d}
           | NONE => fail ("FORG0001", "invalid xs:decimal: " ^ raw)
         end handle XdmDecimal.DecimalOverflow =>
               fail ("FOCA0001", "decimal overflow: " ^ raw))
    | Float => {builtin = Float, typeName = NONE, value = AFloat (parseFloatLex raw)}
    | Double => {builtin = Double, typeName = NONE, value = ADouble (parseDoubleLex raw)}
    | Duration => {builtin = Duration, typeName = NONE, value = ADuration (parseDurationLex (Duration, raw))}
    | YearMonthDuration =>
        {builtin = YearMonthDuration, typeName = NONE, value = ADuration (parseDurationLex (YearMonthDuration, raw))}
    | DayTimeDuration =>
        {builtin = DayTimeDuration, typeName = NONE, value = ADuration (parseDurationLex (DayTimeDuration, raw))}
    | DateTime => {builtin = DateTime, typeName = NONE, value = ADateTime (parseDateTimeLex (false, raw))}
    | DateTimeStamp => {builtin = DateTimeStamp, typeName = NONE, value = ADateTime (parseDateTimeLex (true, raw))}
    | Date => {builtin = Date, typeName = NONE, value = ADate (parseDateLex raw)}
    | Time => {builtin = Time, typeName = NONE, value = ATime (parseTimeLex raw)}
    | GYearMonth => {builtin = GYearMonth, typeName = NONE, value = AGYearMonth (parseGYearMonthLex raw)}
    | GYear => {builtin = GYear, typeName = NONE, value = AGYear (parseGYearLex raw)}
    | GMonthDay => {builtin = GMonthDay, typeName = NONE, value = AGMonthDay (parseGMonthDayLex raw)}
    | GDay => {builtin = GDay, typeName = NONE, value = AGDay (parseGDayLex raw)}
    | GMonth => {builtin = GMonth, typeName = NONE, value = AGMonth (parseGMonthLex raw)}
    | HexBinary => {builtin = HexBinary, typeName = NONE, value = AHexBinary (parseHexBinary raw)}
    | Base64Binary => {builtin = Base64Binary, typeName = NONE, value = ABase64Binary (parseBase64Binary raw)}
    | AnyURI => {builtin = AnyURI, typeName = NONE, value = AAnyURI (wsCollapse raw)}
    | QName =>
        let val c = wsCollapse raw
        in
          if XmlName.isNCName c then
            {builtin = QName, typeName = NONE,
             value = AQName {uri = NONE, localName = c, prefix = NONE}}
          else fail ("FORG0001", "cannot parse prefixed or invalid xs:QName without namespace context: " ^ raw)
        end
    | _ =>
        if isStringType t then
          {builtin = t, typeName = NONE, value = AString (validateStringSubtype (t, raw))}
        else if isIntegerType t then
          {builtin = t, typeName = NONE, value = AInteger (parseIntegerLex (t, raw))}
        else fail ("FORG0001", "unsupported built-in type: " ^ builtinName t)

  (* ---- Canonical string formatting ---- *)

  fun pad2 (n : int) : string =
    if n < 10 then "0" ^ Int.toString n else Int.toString n

  fun formatYear (y : IntInf.int) : string =
    let
      val neg = IntInf.sign y < 0
      val s = IntInf.toString (IntInf.abs y)
      val padded =
        if size s < 4 then String.implode (List.tabulate (4 - size s, fn _ => #"0")) ^ s
        else s
    in
      if neg then "-" ^ padded else padded
    end

  fun formatSecond (sec : XdmDecimal.decimal) : string =
    let
      val s = XdmDecimal.toString sec
      val n = size s
      fun findDot i =
        if i >= n then NONE
        else if String.sub (s, i) = #"." then SOME i
        else findDot (i + 1)
    in
      case findDot 0 of
        NONE => if size s = 1 then "0" ^ s else s
      | SOME idx =>
          let
            val intPart = String.substring (s, 0, idx)
            val fracPart = String.extract (s, idx, NONE)
            val intPad = if size intPart = 1 then "0" ^ intPart else intPart
          in
            intPad ^ fracPart
          end
    end

  fun formatTz (tz : int option) : string =
    case tz of
      NONE => ""
    | SOME 0 => "Z"
    | SOME mins =>
        let
          val signStr = if mins < 0 then "-" else "+"
          val a = if mins < 0 then ~mins else mins
        in
          signStr ^ pad2 (a div 60) ^ ":" ^ pad2 (a mod 60)
        end

  fun formatDuration (kind : builtin_type, {months, seconds} : duration) : string =
    let
      val mSign = IntInf.sign months
      val sSign =
        case XdmDecimal.compare (seconds, XdmDecimal.zero) of
          LESS => ~1
        | EQUAL => 0
        | GREATER => 1
    in
      if mSign = 0 andalso sSign = 0 then
        if kind = YearMonthDuration then "P0M" else "PT0S"
      else
        let
          val neg = mSign < 0 orelse (mSign = 0 andalso sSign < 0)
          val absM = IntInf.abs months
          val absS = XdmDecimal.abs seconds
          val (yrs, remM) = IntInf.quotRem (absM, iTwelve)
          val wholeSec = XdmDecimal.toIntInfTrunc absS
          val fracSec = XdmDecimal.sub (absS, XdmDecimal.fromIntInf wholeSec)
          val (days, rem1) = IntInf.quotRem (wholeSec, i86400)
          val (hrs, rem2) = IntInf.quotRem (rem1, i3600)
          val (mins, secInt) = IntInf.quotRem (rem2, iSixty)
          val secDec = XdmDecimal.add (XdmDecimal.fromIntInf secInt, fracSec)
          val yPart = if IntInf.sign yrs > 0 then IntInf.toString yrs ^ "Y" else ""
          val moPart = if IntInf.sign remM > 0 then IntInf.toString remM ^ "M" else ""
          val dPart = if IntInf.sign days > 0 then IntInf.toString days ^ "D" else ""
          val hPart = if IntInf.sign hrs > 0 then IntInf.toString hrs ^ "H" else ""
          val miPart = if IntInf.sign mins > 0 then IntInf.toString mins ^ "M" else ""
          val sPart =
            if XdmDecimal.compare (secDec, XdmDecimal.zero) <> EQUAL then
              XdmDecimal.toString secDec ^ "S"
            else ""
          val timePart =
            if size hPart + size miPart + size sPart > 0 then "T" ^ hPart ^ miPart ^ sPart
            else ""
        in
          (if neg then "-" else "") ^ "P" ^ yPart ^ moPart ^ dPart ^ timePart
        end
    end

  fun intInfToAscii (n : IntInf.int) : string =
    if IntInf.sign n < 0 then "-" ^ IntInf.toString (IntInf.abs n)
    else IntInf.toString n

  fun canonicalString ({builtin, value, ...} : atomic) : string =
    case value of
      AUntyped s => s
    | AString s => s
    | ABool true => "true"
    | ABool false => "false"
    | ADecimal d => XdmDecimal.toString d
    | AInteger n => intInfToAscii n
    | AFloat f => formatFloatCanonical f
    | ADouble d => formatDoubleCanonical d
    | ADuration dur => formatDuration (builtin, dur)
    | ADateTime dt =>
        formatYear (valOf (#year dt)) ^ "-" ^ pad2 (valOf (#month dt)) ^ "-" ^
        pad2 (valOf (#day dt)) ^ "T" ^ pad2 (valOf (#hour dt)) ^ ":" ^
        pad2 (valOf (#minute dt)) ^ ":" ^ formatSecond (valOf (#second dt)) ^
        formatTz (#tzMinutes dt)
    | ADate dt =>
        formatYear (valOf (#year dt)) ^ "-" ^ pad2 (valOf (#month dt)) ^ "-" ^
        pad2 (valOf (#day dt)) ^ formatTz (#tzMinutes dt)
    | ATime dt =>
        pad2 (valOf (#hour dt)) ^ ":" ^ pad2 (valOf (#minute dt)) ^ ":" ^
        formatSecond (valOf (#second dt)) ^ formatTz (#tzMinutes dt)
    | AGYearMonth dt =>
        formatYear (valOf (#year dt)) ^ "-" ^ pad2 (valOf (#month dt)) ^
        formatTz (#tzMinutes dt)
    | AGYear dt =>
        formatYear (valOf (#year dt)) ^ formatTz (#tzMinutes dt)
    | AGMonthDay dt =>
        "--" ^ pad2 (valOf (#month dt)) ^ "-" ^ pad2 (valOf (#day dt)) ^
        formatTz (#tzMinutes dt)
    | AGDay dt =>
        "---" ^ pad2 (valOf (#day dt)) ^ formatTz (#tzMinutes dt)
    | AGMonth dt =>
        "--" ^ pad2 (valOf (#month dt)) ^ formatTz (#tzMinutes dt)
    | AHexBinary bv => formatHexBinary bv
    | ABase64Binary bv => formatBase64Binary bv
    | AAnyURI s => s
    | AQName q => XmlName.qualifiedName q
    | ANotation q => XmlName.qualifiedName q

  (* ---- F&O 3.1 section 19 casting matrix ---- *)

  fun castBuiltin (a as {builtin = src, value = v, ...} : atomic, target : builtin_type) : atomic =
    if target = AnyAtomicType orelse target = Notation then
      fail ("XPST0080", "cannot cast to xs:" ^ builtinName target)
    else if target = UntypedAtomic then
      {builtin = UntypedAtomic, typeName = NONE, value = AUntyped (canonicalString a)}
    else if isStringType target then
      {builtin = target, typeName = NONE, value = AString (validateStringSubtype (target, canonicalString a))}
    else if src = UntypedAtomic orelse isStringType src then
      if src = UntypedAtomic andalso target = QName then
        fail ("XPTY0004", "cannot cast xs:untypedAtomic to xs:QName")
      else
        parseLexical (target, canonicalString a)
    else if target = Boolean then
      (case v of
         ABool b => {builtin = Boolean, typeName = NONE, value = ABool b}
       | AInteger n => {builtin = Boolean, typeName = NONE, value = ABool (IntInf.sign n <> 0)}
       | ADecimal d =>
           {builtin = Boolean, typeName = NONE,
            value = ABool (XdmDecimal.compare (d, XdmDecimal.zero) <> EQUAL)}
       | AFloat f =>
           {builtin = Boolean, typeName = NONE,
            value = ABool (not (Real32.isNan f) andalso not (Real32.== (f, Real32.fromInt 0)))}
       | ADouble d =>
           {builtin = Boolean, typeName = NONE,
            value = ABool (not (Real.isNan d) andalso not (Real.== (d, 0.0)))}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:boolean"))
    else if target = Decimal then
      (case v of
         ADecimal d => {builtin = Decimal, typeName = NONE, value = ADecimal d}
       | AInteger n => {builtin = Decimal, typeName = NONE, value = ADecimal (XdmDecimal.fromIntInf n)}
       | ABool b => {builtin = Decimal, typeName = NONE, value = ADecimal (if b then XdmDecimal.one else XdmDecimal.zero)}
       | AFloat f =>
           (case real32ToDecimal f of
              SOME d => {builtin = Decimal, typeName = NONE, value = ADecimal d}
            | NONE => fail ("FOCA0002", "cannot cast NaN or INF xs:float to xs:decimal"))
       | ADouble d =>
           (case XdmDecimal.fromReal d of
              SOME dec => {builtin = Decimal, typeName = NONE, value = ADecimal dec}
            | NONE => fail ("FOCA0002", "cannot cast NaN or INF xs:double to xs:decimal"))
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:decimal"))
    else if isIntegerType target then
      let
        val n =
          case v of
            AInteger i => i
          | ADecimal d => XdmDecimal.toIntInfTrunc d
          | ABool b => if b then iOne else iZero
          | AFloat f =>
              if not (Real32.isFinite f) then
                fail ("FOCA0002", "cannot cast NaN or INF xs:float to xs:" ^ builtinName target)
              else Real32.toLargeInt IEEEReal.TO_ZERO f
          | ADouble d =>
              if not (Real.isFinite d) then
                fail ("FOCA0002", "cannot cast NaN or INF xs:double to xs:" ^ builtinName target)
              else Real.toLargeInt IEEEReal.TO_ZERO d
          | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:" ^ builtinName target)
      in
        checkIntegerBounds ("FOCA0003", target, n);
        {builtin = target, typeName = NONE, value = AInteger n}
      end
    else if target = Float then
      (case v of
         AFloat f => {builtin = Float, typeName = NONE, value = AFloat f}
       | ADouble d => {builtin = Float, typeName = NONE, value = AFloat (Real32.fromLarge IEEEReal.TO_NEAREST d)}
       | ADecimal d => {builtin = Float, typeName = NONE, value = AFloat (XdmDecimal.toReal32 d)}
       | AInteger n => {builtin = Float, typeName = NONE, value = AFloat (Real32.fromLargeInt n)}
       | ABool b => {builtin = Float, typeName = NONE, value = AFloat (Real32.fromInt (if b then 1 else 0))}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:float"))
    else if target = Double then
      (case v of
         ADouble d => {builtin = Double, typeName = NONE, value = ADouble d}
       | AFloat f => {builtin = Double, typeName = NONE, value = ADouble (Real32.toLarge f)}
       | ADecimal d => {builtin = Double, typeName = NONE, value = ADouble (XdmDecimal.toReal d)}
       | AInteger n => {builtin = Double, typeName = NONE, value = ADouble (Real.fromLargeInt n)}
       | ABool b => {builtin = Double, typeName = NONE, value = ADouble (if b then 1.0 else 0.0)}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:double"))
    else if target = Duration then
      (case v of
         ADuration dur => {builtin = Duration, typeName = NONE, value = ADuration dur}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:duration"))
    else if target = YearMonthDuration then
      (case v of
         ADuration {months, ...} =>
           {builtin = YearMonthDuration, typeName = NONE,
            value = ADuration {months = months, seconds = XdmDecimal.zero}}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:yearMonthDuration"))
    else if target = DayTimeDuration then
      (case v of
         ADuration {seconds, ...} =>
           {builtin = DayTimeDuration, typeName = NONE,
            value = ADuration {months = iZero, seconds = seconds}}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:dayTimeDuration"))
    else if target = DateTime orelse target = DateTimeStamp then
      let
        val dt =
          case v of
            ADateTime d => d
          | ADate d =>
              {year = #year d, month = #month d, day = #day d,
               hour = SOME 0, minute = SOME 0, second = SOME XdmDecimal.zero,
               tzMinutes = #tzMinutes d}
          | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:" ^ builtinName target)
      in
        if target = DateTimeStamp andalso not (isSome (#tzMinutes dt)) then
          fail ("FORG0001", "xs:dateTimeStamp requires an explicit timezone")
        else
          {builtin = target, typeName = NONE, value = ADateTime dt}
      end
    else if target = Date then
      (case v of
         ADate d => {builtin = Date, typeName = NONE, value = ADate d}
       | ADateTime d =>
           {builtin = Date, typeName = NONE,
            value = ADate {year = #year d, month = #month d, day = #day d,
                           hour = NONE, minute = NONE, second = NONE,
                           tzMinutes = #tzMinutes d}}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:date"))
    else if target = Time then
      (case v of
         ATime d => {builtin = Time, typeName = NONE, value = ATime d}
       | ADateTime d =>
           {builtin = Time, typeName = NONE,
            value = ATime {year = NONE, month = NONE, day = NONE,
                           hour = #hour d, minute = #minute d, second = #second d,
                           tzMinutes = #tzMinutes d}}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:time"))
    else if target = GYearMonth then
      (case v of
         AGYearMonth d => {builtin = GYearMonth, typeName = NONE, value = AGYearMonth d}
       | ADateTime d =>
           {builtin = GYearMonth, typeName = NONE,
            value = AGYearMonth {year = #year d, month = #month d, day = NONE,
                                 hour = NONE, minute = NONE, second = NONE,
                                 tzMinutes = #tzMinutes d}}
       | ADate d =>
           {builtin = GYearMonth, typeName = NONE,
            value = AGYearMonth {year = #year d, month = #month d, day = NONE,
                                 hour = NONE, minute = NONE, second = NONE,
                                 tzMinutes = #tzMinutes d}}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:gYearMonth"))
    else if target = GYear then
      (case v of
         AGYear d => {builtin = GYear, typeName = NONE, value = AGYear d}
       | ADateTime d =>
           {builtin = GYear, typeName = NONE,
            value = AGYear {year = #year d, month = NONE, day = NONE,
                            hour = NONE, minute = NONE, second = NONE,
                            tzMinutes = #tzMinutes d}}
       | ADate d =>
           {builtin = GYear, typeName = NONE,
            value = AGYear {year = #year d, month = NONE, day = NONE,
                            hour = NONE, minute = NONE, second = NONE,
                            tzMinutes = #tzMinutes d}}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:gYear"))
    else if target = GMonthDay then
      (case v of
         AGMonthDay d => {builtin = GMonthDay, typeName = NONE, value = AGMonthDay d}
       | ADateTime d =>
           {builtin = GMonthDay, typeName = NONE,
            value = AGMonthDay {year = NONE, month = #month d, day = #day d,
                                hour = NONE, minute = NONE, second = NONE,
                                tzMinutes = #tzMinutes d}}
       | ADate d =>
           {builtin = GMonthDay, typeName = NONE,
            value = AGMonthDay {year = NONE, month = #month d, day = #day d,
                                hour = NONE, minute = NONE, second = NONE,
                                tzMinutes = #tzMinutes d}}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:gMonthDay"))
    else if target = GDay then
      (case v of
         AGDay d => {builtin = GDay, typeName = NONE, value = AGDay d}
       | ADateTime d =>
           {builtin = GDay, typeName = NONE,
            value = AGDay {year = NONE, month = NONE, day = #day d,
                           hour = NONE, minute = NONE, second = NONE,
                           tzMinutes = #tzMinutes d}}
       | ADate d =>
           {builtin = GDay, typeName = NONE,
            value = AGDay {year = NONE, month = NONE, day = #day d,
                           hour = NONE, minute = NONE, second = NONE,
                           tzMinutes = #tzMinutes d}}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:gDay"))
    else if target = GMonth then
      (case v of
         AGMonth d => {builtin = GMonth, typeName = NONE, value = AGMonth d}
       | ADateTime d =>
           {builtin = GMonth, typeName = NONE,
            value = AGMonth {year = NONE, month = #month d, day = NONE,
                             hour = NONE, minute = NONE, second = NONE,
                             tzMinutes = #tzMinutes d}}
       | ADate d =>
           {builtin = GMonth, typeName = NONE,
            value = AGMonth {year = NONE, month = #month d, day = NONE,
                             hour = NONE, minute = NONE, second = NONE,
                             tzMinutes = #tzMinutes d}}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:gMonth"))
    else if target = HexBinary then
      (case v of
         AHexBinary bv => {builtin = HexBinary, typeName = NONE, value = AHexBinary bv}
       | ABase64Binary bv => {builtin = HexBinary, typeName = NONE, value = AHexBinary bv}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:hexBinary"))
    else if target = Base64Binary then
      (case v of
         ABase64Binary bv => {builtin = Base64Binary, typeName = NONE, value = ABase64Binary bv}
       | AHexBinary bv => {builtin = Base64Binary, typeName = NONE, value = ABase64Binary bv}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:base64Binary"))
    else if target = AnyURI then
      (case v of
         AAnyURI s => {builtin = AnyURI, typeName = NONE, value = AAnyURI s}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:anyURI"))
    else if target = QName then
      (case v of
         AQName q => {builtin = QName, typeName = NONE, value = AQName q}
       | _ => fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:QName"))
    else
      fail ("XPTY0004", "cannot cast xs:" ^ builtinName src ^ " to xs:" ^ builtinName target)

  (* ---- Date/Time and Duration arithmetic & comparison ---- *)

  fun instantSeconds (dt : date_time, effectiveTz : int) : XdmDecimal.decimal =
    let
      val y = Option.getOpt (#year dt, IntInf.fromInt 1972)
      val mo = Option.getOpt (#month dt, 1)
      val da = Option.getOpt (#day dt, 1)
      val hh = Option.getOpt (#hour dt, 0)
      val mm = Option.getOpt (#minute dt, 0)
      val sec = Option.getOpt (#second dt, XdmDecimal.zero)
      val dayNum = ymdToDayNum (y, mo, da)
      val wholeSec =
        IntInf.+ (IntInf.* (dayNum, i86400),
          IntInf.- (IntInf.fromInt (hh * 3600 + mm * 60),
                    IntInf.fromInt (effectiveTz * 60)))
    in
      XdmDecimal.add (XdmDecimal.fromIntInf wholeSec, sec)
    end

  fun compareDates (a : date_time, b : date_time, implicitTz : int option) : order option =
    case (#tzMinutes a, #tzMinutes b) of
      (SOME ta, SOME tb) =>
        SOME (XdmDecimal.compare (instantSeconds (a, ta), instantSeconds (b, tb)))
    | (NONE, NONE) =>
        SOME (XdmDecimal.compare (instantSeconds (a, 0), instantSeconds (b, 0)))
    | (SOME ta, NONE) =>
        (case implicitTz of
           SOME tz => SOME (XdmDecimal.compare (instantSeconds (a, ta), instantSeconds (b, tz)))
         | NONE =>
             let
               val sa = instantSeconds (a, ta)
               (* b could have tz in [-840, +840], so UTC(b) in [local(b) - 840m, local(b) + 840m] *)
               val sbMin = instantSeconds (b, 840)
               val sbMax = instantSeconds (b, ~840)
             in
               if XdmDecimal.compare (sa, sbMin) = LESS then SOME LESS
               else if XdmDecimal.compare (sa, sbMax) = GREATER then SOME GREATER
               else NONE
             end)
    | (NONE, SOME tb) =>
        (case implicitTz of
           SOME tz => SOME (XdmDecimal.compare (instantSeconds (a, tz), instantSeconds (b, tb)))
         | NONE =>
             let
               val saMin = instantSeconds (a, 840)
               val saMax = instantSeconds (a, ~840)
               val sb = instantSeconds (b, tb)
             in
               if XdmDecimal.compare (saMax, sb) = LESS then SOME LESS
               else if XdmDecimal.compare (saMin, sb) = GREATER then SOME GREATER
               else NONE
             end)

  fun addDurationToDateTime (dt : date_time, dur : duration) : date_time =
    case (#year dt, #month dt, #day dt) of
      (SOME y, SOME mo, SOME da) =>
        let
          (* Step 1: add months with carry into year *)
          val totalM0 = IntInf.+ (IntInf.fromInt (mo - 1), #months dur)
          val (yCarry, newMo0) = IntInf.divMod (totalM0, iTwelve)
          val newY0 = IntInf.+ (y, yCarry)
          val newMo = IntInf.toInt newMo0 + 1
          (* Step 2: pin day to end of resulting month (XSD 1.1 Appendix E) *)
          val maxD = daysInMonth (newY0, newMo)
          val pinnedDay = Int.min (da, maxD)
          (* Step 3: add seconds with day carry *)
          val hasTime = isSome (#hour dt)
          val baseSec =
            if hasTime then
              XdmDecimal.add
                (XdmDecimal.fromInt (Option.getOpt (#hour dt, 0) * 3600 +
                                     Option.getOpt (#minute dt, 0) * 60),
                 Option.getOpt (#second dt, XdmDecimal.zero))
            else XdmDecimal.zero
          val totSec = XdmDecimal.add (baseSec, #seconds dur)
          val wholeS = XdmDecimal.floor totSec
          val fracS = XdmDecimal.sub (totSec, XdmDecimal.fromIntInf wholeS)
          val (dayCarry, remS) = IntInf.divMod (wholeS, i86400)
          val (finalY, finalMo, finalDa) =
            dayNumToYmd (IntInf.+ (ymdToDayNum (newY0, newMo, pinnedDay), dayCarry))
        in
          if hasTime then
            let
              val remI = IntInf.toInt remS
              val hh = remI div 3600
              val mm = (remI mod 3600) div 60
              val ss = XdmDecimal.add (XdmDecimal.fromInt (remI mod 60), fracS)
            in
              {year = SOME finalY, month = SOME finalMo, day = SOME finalDa,
               hour = SOME hh, minute = SOME mm, second = SOME ss,
               tzMinutes = #tzMinutes dt}
            end
          else
            {year = SOME finalY, month = SOME finalMo, day = SOME finalDa,
             hour = NONE, minute = NONE, second = NONE,
             tzMinutes = #tzMinutes dt}
        end
    | _ =>
        (* Time-only value: wrap seconds modulo 86400 *)
        let
          val baseSec =
            XdmDecimal.add
              (XdmDecimal.fromInt (Option.getOpt (#hour dt, 0) * 3600 +
                                   Option.getOpt (#minute dt, 0) * 60),
               Option.getOpt (#second dt, XdmDecimal.zero))
          val totSec = XdmDecimal.add (baseSec, #seconds dur)
          val wholeS = XdmDecimal.floor totSec
          val fracS = XdmDecimal.sub (totSec, XdmDecimal.fromIntInf wholeS)
          val remS = IntInf.toInt (IntInf.mod (wholeS, i86400))
          val hh = remS div 3600
          val mm = (remS mod 3600) div 60
          val ss = XdmDecimal.add (XdmDecimal.fromInt (remS mod 60), fracS)
        in
          {year = NONE, month = NONE, day = NONE,
           hour = SOME hh, minute = SOME mm, second = SOME ss,
           tzMinutes = #tzMinutes dt}
        end

  fun subDateTimes (a : date_time, b : date_time, implicitTz : int option) : duration =
    let
      val tzDef = Option.getOpt (implicitTz, 0)
      val ta = Option.getOpt (#tzMinutes a, tzDef)
      val tb = Option.getOpt (#tzMinutes b, tzDef)
      val diff = XdmDecimal.sub (instantSeconds (a, ta), instantSeconds (b, tb))
    in
      {months = iZero, seconds = diff}
    end

  fun addDurations (a : duration, b : duration) : duration =
    {months = IntInf.+ (#months a, #months b),
     seconds = XdmDecimal.add (#seconds a, #seconds b)}

  fun subDurations (a : duration, b : duration) : duration =
    {months = IntInf.- (#months a, #months b),
     seconds = XdmDecimal.sub (#seconds a, #seconds b)}

  fun negDuration ({months, seconds} : duration) : duration =
    {months = IntInf.~ months, seconds = XdmDecimal.neg seconds}

  (* Extract (sign: ~1|0|1, normalized unsigned decimal digits, scale >= 0) directly
     from XdmDecimal.toString without round-tripping through IntInf.fromString. *)
  fun decimalToDigits (d : XdmDecimal.decimal) : int * string * int =
    let
      val s = XdmDecimal.toString d
      val n = size s
    in
      if s = "0" then (0, "0", 0)
      else
        let
          val (sgn, start) =
            if n > 0 andalso String.sub (s, 0) = #"-" then (~1, 1) else (1, 0)
          fun findDot i =
            if i >= n then NONE
            else if String.sub (s, i) = #"." then SOME i
            else findDot (i + 1)
          fun skipZeros (str, i, len) =
            if i < len andalso String.sub (str, i) = #"0" then skipZeros (str, i + 1, len)
            else i
        in
          case findDot start of
            NONE => (sgn, String.extract (s, start, NONE), 0)
          | SOME dot =>
              let
                val intPart = String.substring (s, start, dot - start)
                val fracPart = String.extract (s, dot + 1, NONE)
                val scale = size fracPart
              in
                if intPart = "0" then
                  let val nz = skipZeros (fracPart, 0, scale)
                  in (sgn, String.extract (fracPart, nz, NONE), scale) end
                else
                  (sgn, intPart ^ fracPart, scale)
              end
        end
    end

  (* Exact single-step XPath round(num / den) with ties toward +infinity (den > 0). *)
  fun xpathRoundFrac (num : IntInf.int, den : IntInf.int) : IntInf.int =
    let
      val sgn = IntInf.sign num
    in
      if sgn = 0 then iZero
      else
        let
          val (qMag, r) = IntInf.quotRem (IntInf.abs num, den)
          val twoR = IntInf.* (IntInf.fromInt 2, r)
        in
          if sgn > 0 then
            if IntInf.compare (twoR, den) <> LESS then IntInf.+ (qMag, iOne) else qMag
          else
            let val qNeg = IntInf.~ qMag
            in
              if IntInf.compare (twoR, den) = GREATER then IntInf.- (qNeg, iOne) else qNeg
            end
        end
    end

  fun mulDuration ({months, seconds} : duration, factor : real) : duration =
    if Real.isNan factor then
      fail ("FOCA0005", "cannot multiply duration by NaN")
    else if not (Real.isFinite factor) then
      fail ("FODT0002", "cannot multiply duration by infinity")
    else
      case XdmDecimal.fromReal factor of
        NONE => fail ("FODT0002", "invalid duration multiplier")
      | SOME df =>
          (let
             val mProd = XdmDecimal.mul (XdmDecimal.fromIntInf months, df)
             val mRes = XdmDecimal.toIntInfTrunc (XdmDecimal.round (mProd, 0))
             val sRes = XdmDecimal.mul (seconds, df)
           in
             {months = mRes, seconds = sRes}
           end
           handle XdmDecimal.DecimalOverflow =>
             fail ("FODT0002", "duration multiplication overflow"))

  fun divDuration ({months, seconds} : duration, divisor : real) : duration =
    if Real.isNan divisor then
      fail ("FOCA0005", "cannot divide duration by NaN")
    else if Real.== (divisor, 0.0) then
      fail ("FODT0002", "cannot divide duration by zero")
    else if not (Real.isFinite divisor) then
      {months = iZero, seconds = XdmDecimal.zero}
    else
      case XdmDecimal.fromReal divisor of
        NONE => fail ("FODT0002", "invalid duration divisor")
      | SOME df =>
          (let
             val (dfSgn, dfDigits, dfScale) = decimalToDigits df
             val uDf = valOf (IntInf.fromString dfDigits)
             val scaledM = IntInf.* (months, IntInf.pow (iTen, dfScale))
             val signedNum = if dfSgn < 0 then IntInf.~ scaledM else scaledM
             val mRes = xpathRoundFrac (signedNum, uDf)
             val sRes = XdmDecimal.divWithPrecision 18 (seconds, df)
           in
             {months = mRes, seconds = sRes}
           end
           handle XdmDecimal.DecimalOverflow =>
             fail ("FODT0002", "duration division overflow"))

  (* ---- Exact numeric comparison & op:same-key ---- *)

  fun flipOrder LESS = GREATER
    | flipOrder EQUAL = EQUAL
    | flipOrder GREATER = LESS

  (* Compare rInt * 10^(-rScale) vs unsigned decimal uStr * 10^(-uScale) where
     rInt > 0, uStr has no leading zeros, rScale >= 0, uScale >= 0.
     O(max(size rStr, size uStr)) with zero giant pow(10, uScale) allocations. *)
  fun compareScaledPos (rInt : IntInf.int, rScale : int, uStr : string, uScale : int) : order =
    let
      val rStr = IntInf.toString rInt
      val lr = size rStr
      val lu = size uStr
      val rLen = IntInf.+ (IntInf.fromInt lr, IntInf.fromInt uScale)
      val uLen = IntInf.+ (IntInf.fromInt lu, IntInf.fromInt rScale)
    in
      case IntInf.compare (rLen, uLen) of
        LESS => LESS
      | GREATER => GREATER
      | EQUAL =>
          let
            val maxL = Int.max (lr, lu)
            fun loop i =
              if i >= maxL then EQUAL
              else
                let
                  val cr = if i < lr then String.sub (rStr, i) else #"0"
                  val cu = if i < lu then String.sub (uStr, i) else #"0"
                in
                  case Char.compare (cr, cu) of
                    EQUAL => loop (i + 1)
                  | ord => ord
                end
          in
            loop 0
          end
    end

  fun compareFiniteRealDigits (r : real, uSign : int, uStr : string, uScale : int) : order =
    if Real.== (r, 0.0) then
      if uSign = 0 then EQUAL else if uSign > 0 then LESS else GREATER
    else if uSign = 0 then
      if Real.signBit r then LESS else GREATER
    else if Real.signBit r andalso uSign > 0 then LESS
    else if not (Real.signBit r) andalso uSign < 0 then GREATER
    else
      let
        val isNeg = Real.signBit r
        val absR = Real.abs r
        val {man, exp} = Real.toManExp absR
        val m0 = Real.toLargeInt IEEEReal.TO_ZERO (Real.fromManExp {man = man, exp = 53})
        val e0 = exp - 53
        val iTwo = IntInf.fromInt 2
        fun stripPow2 (m, e) =
          if IntInf.sign (IntInf.rem (m, iTwo)) = 0 then
            stripPow2 (IntInf.quot (m, iTwo), e + 1)
          else (m, e)
        val (m, e) = stripPow2 (m0, e0)
        val magCmp =
          if e >= 0 then
            compareScaledPos (IntInf.<< (m, Word.fromInt e), 0, uStr, uScale)
          else
            let val rScale = ~e
            in compareScaledPos (IntInf.* (m, IntInf.pow (iFive, rScale)), rScale, uStr, uScale) end
      in
        if isNeg then flipOrder magCmp else magCmp
      end

  datatype num_rep =
      NInt of IntInf.int
    | NDec of XdmDecimal.decimal
    | NReal of real

  fun toNumRep (v : primitive_val) : num_rep option =
    case v of
      AInteger n => SOME (NInt n)
    | ADecimal d => SOME (NDec d)
    | AFloat f => SOME (NReal (Real32.toLarge f))
    | ADouble d => SOME (NReal d)
    | _ => NONE

  fun compareNumRep (a : num_rep, b : num_rep) : order option =
    case (a, b) of
      (NInt x, NInt y) => SOME (IntInf.compare (x, y))
    | (NDec x, NDec y) => SOME (XdmDecimal.compare (x, y))
    | (NInt x, NDec y) => SOME (XdmDecimal.compare (XdmDecimal.fromIntInf x, y))
    | (NDec x, NInt y) => SOME (XdmDecimal.compare (x, XdmDecimal.fromIntInf y))
    | (NReal x, NReal y) =>
        if Real.isNan x orelse Real.isNan y then NONE
        else SOME (Real.compare (x, y))
    | (NReal r, NInt n) =>
        if Real.isNan r then NONE
        else if not (Real.isFinite r) then SOME (if Real.signBit r then LESS else GREATER)
        else
          let
            val sgn = IntInf.sign n
            val uStr = if sgn = 0 then "0" else IntInf.toString (IntInf.abs n)
          in
            SOME (compareFiniteRealDigits (r, sgn, uStr, 0))
          end
    | (NInt n, NReal r) =>
        Option.map flipOrder (compareNumRep (NReal r, NInt n))
    | (NReal r, NDec d) =>
        if Real.isNan r then NONE
        else if not (Real.isFinite r) then SOME (if Real.signBit r then LESS else GREATER)
        else
          let val (sgn, uStr, s) = decimalToDigits d
          in SOME (compareFiniteRealDigits (r, sgn, uStr, s)) end
    | (NDec d, NReal r) =>
        Option.map flipOrder (compareNumRep (NReal r, NDec d))

  fun compareNumericExact (a : atomic, b : atomic) : order option =
    case (toNumRep (#value a), toNumRep (#value b)) of
      (SOME na, SOME nb) => compareNumRep (na, nb)
    | _ => NONE

  fun keyGroup (v : primitive_val) : int =
    case v of
      AUntyped _ => 1
    | AString _ => 1
    | AAnyURI _ => 1
    | AInteger _ => 2
    | ADecimal _ => 2
    | AFloat _ => 2
    | ADouble _ => 2
    | ABool _ => 3
    | ADateTime _ => 4
    | ADate _ => 5
    | ATime _ => 6
    | AGYearMonth _ => 7
    | AGYear _ => 8
    | AGMonthDay _ => 9
    | AGDay _ => 10
    | AGMonth _ => 11
    | ADuration _ => 12
    | AHexBinary _ => 13
    | ABase64Binary _ => 14
    | AQName _ => 15
    | ANotation _ => 16

  fun compareDateKey (a : date_time, b : date_time) : order =
    case (#tzMinutes a, #tzMinutes b) of
      (NONE, SOME _) => LESS
    | (SOME _, NONE) => GREATER
    | (NONE, NONE) => XdmDecimal.compare (instantSeconds (a, 0), instantSeconds (b, 0))
    | (SOME ta, SOME tb) => XdmDecimal.compare (instantSeconds (a, ta), instantSeconds (b, tb))

  fun compareBytes (a : Word8Vector.vector, b : Word8Vector.vector) : order =
    let
      val na = Word8Vector.length a
      val nb = Word8Vector.length b
      val nMin = Int.min (na, nb)
      fun loop i =
        if i >= nMin then Int.compare (na, nb)
        else
          case Word8.compare (Word8Vector.sub (a, i), Word8Vector.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun stringKeyPayload v =
    case v of
      AUntyped s => s
    | AString s => s
    | AAnyURI s => s
    | _ => ""

  fun isNumNan (NReal r) = Real.isNan r
    | isNumNan _ = false

  fun compareSameKey (a : atomic, b : atomic) : order =
    let
      val va = #value a
      val vb = #value b
      val ga = keyGroup va
      val gb = keyGroup vb
    in
      if ga <> gb then Int.compare (ga, gb)
      else
        case ga of
          1 => String.compare (stringKeyPayload va, stringKeyPayload vb)
        | 2 =>
            let
              val na = valOf (toNumRep va)
              val nb = valOf (toNumRep vb)
            in
              case (isNumNan na, isNumNan nb) of
                (true, true) => EQUAL
              | (true, false) => LESS
              | (false, true) => GREATER
              | (false, false) => valOf (compareNumRep (na, nb))
            end
        | 3 =>
            (case (va, vb) of
               (ABool x, ABool y) =>
                 if x = y then EQUAL else if y then LESS else GREATER
             | _ => EQUAL)
        | 4 => (case (va, vb) of (ADateTime x, ADateTime y) => compareDateKey (x, y) | _ => EQUAL)
        | 5 => (case (va, vb) of (ADate x, ADate y) => compareDateKey (x, y) | _ => EQUAL)
        | 6 => (case (va, vb) of (ATime x, ATime y) => compareDateKey (x, y) | _ => EQUAL)
        | 7 => (case (va, vb) of (AGYearMonth x, AGYearMonth y) => compareDateKey (x, y) | _ => EQUAL)
        | 8 => (case (va, vb) of (AGYear x, AGYear y) => compareDateKey (x, y) | _ => EQUAL)
        | 9 => (case (va, vb) of (AGMonthDay x, AGMonthDay y) => compareDateKey (x, y) | _ => EQUAL)
        | 10 => (case (va, vb) of (AGDay x, AGDay y) => compareDateKey (x, y) | _ => EQUAL)
        | 11 => (case (va, vb) of (AGMonth x, AGMonth y) => compareDateKey (x, y) | _ => EQUAL)
        | 12 =>
            (case (va, vb) of
               (ADuration x, ADuration y) =>
                 (case IntInf.compare (#months x, #months y) of
                    EQUAL => XdmDecimal.compare (#seconds x, #seconds y)
                  | ord => ord)
             | _ => EQUAL)
        | 13 => (case (va, vb) of (AHexBinary x, AHexBinary y) => compareBytes (x, y) | _ => EQUAL)
        | 14 => (case (va, vb) of (ABase64Binary x, ABase64Binary y) => compareBytes (x, y) | _ => EQUAL)
        | 15 => (case (va, vb) of (AQName x, AQName y) => XmlName.compareExpanded (x, y) | _ => EQUAL)
        | 16 => (case (va, vb) of (ANotation x, ANotation y) => XmlName.compareExpanded (x, y) | _ => EQUAL)
        | _ => EQUAL
    end

  fun sameKey (a : atomic, b : atomic) : bool =
    compareSameKey (a, b) = EQUAL
end
