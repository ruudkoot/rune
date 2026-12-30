(* YAML 1.2.2 and opt-in YAML 1.1 schemas & safe quoting (docs/plans/lib/yaml.md, M1). *)

(* Implements: YAML_SCHEMA *)
structure YamlSchema :> YAML_SCHEMA =
struct
  datatype scalar_style =
      Plain
    | SingleQuoted
    | DoubleQuoted
    | Literal
    | Folded

  datatype chomp =
      Clip
    | Strip
    | Keep

  datatype collection_style =
      Block
    | Flow

  datatype schema_kind =
      Failsafe
    | Json
    | Core
    | Yaml1_1

  datatype tag_kind =
      NullTag
    | BoolTag
    | IntTag
    | FloatTag
    | StrTag
    | BinaryTag
    | TimestampTag
    | SeqTag
    | MapTag
    | MergeTag
    | SetTag
    | OmapTag
    | PairsTag
    | CustomTag of string

  datatype resolved_scalar =
      ResolvedNull
    | ResolvedBool of bool
    | ResolvedInt of IntInf.int
    | ResolvedFloat of real
    | ResolvedStr of string
    | ResolvedBytes of Word8Vector.vector
    | ResolvedDate of CivilDate.t
    | ResolvedPlainDateTime of DateTime.plain
    | ResolvedZonedDateTime of {instant : DateTime.instant, offsetSec : int}
    | ResolvedMerge

  type schema = {
    name : string,
    resolvePlain : string -> tag_kind * resolved_scalar,
    resolveExplicit : string * string -> tag_kind * resolved_scalar
  }

  val nullTagUri = "tag:yaml.org,2002:null"
  val boolTagUri = "tag:yaml.org,2002:bool"
  val intTagUri = "tag:yaml.org,2002:int"
  val floatTagUri = "tag:yaml.org,2002:float"
  val strTagUri = "tag:yaml.org,2002:str"
  val seqTagUri = "tag:yaml.org,2002:seq"
  val mapTagUri = "tag:yaml.org,2002:map"
  val binaryTagUri = "tag:yaml.org,2002:binary"
  val timestampTagUri = "tag:yaml.org,2002:timestamp"
  val mergeTagUri = "tag:yaml.org,2002:merge"
  val setTagUri = "tag:yaml.org,2002:set"
  val omapTagUri = "tag:yaml.org,2002:omap"
  val pairsTagUri = "tag:yaml.org,2002:pairs"

  val nanReal : real = 0.0 / 0.0

  fun schemaError (code, msg) =
    raise YamlPos.YamlError {
      category = YamlPos.Schema,
      code = code,
      message = msg,
      span = YamlPos.emptySpan,
      context = NONE
    }

  fun classifyTag uri =
    if uri = nullTagUri then NullTag
    else if uri = boolTagUri then BoolTag
    else if uri = intTagUri then IntTag
    else if uri = floatTagUri then FloatTag
    else if uri = strTagUri then StrTag
    else if uri = binaryTagUri then BinaryTag
    else if uri = timestampTagUri then TimestampTag
    else if uri = seqTagUri then SeqTag
    else if uri = mapTagUri then MapTag
    else if uri = mergeTagUri then MergeTag
    else if uri = setTagUri then SetTag
    else if uri = omapTagUri then OmapTag
    else if uri = pairsTagUri then PairsTag
    else CustomTag uri

  (* ---- Numeric parsing helpers ---- *)

  fun isOctDigit c = c >= #"0" andalso c <= #"7"
  fun isBinDigit c = c = #"0" orelse c = #"1"

  fun parseRadixDigits (s : string, start : int, radix : int, allowUnderscore : bool) : IntInf.int option =
    let
      val n = String.size s
      val base = IntInf.fromInt radix
      fun digitOf c =
        case radix of
          2 => if c = #"0" then SOME 0 else if c = #"1" then SOME 1 else NONE
        | 8 => if isOctDigit c then SOME (Char.ord c - Char.ord #"0") else NONE
        | 10 => if Ascii.isDigit c then SOME (Char.ord c - Char.ord #"0") else NONE
        | 16 => Ascii.hexVal c
        | _ => NONE
      fun loop (i, acc, sawDigit) =
        if i >= n then
          if sawDigit then SOME acc else NONE
        else
          let val c = String.sub (s, i) in
            if allowUnderscore andalso c = #"_" then
              loop (i + 1, acc, sawDigit)
            else
              case digitOf c of
                SOME d => loop (i + 1, IntInf.+ (IntInf.* (acc, base), IntInf.fromInt d), true)
              | NONE => NONE
          end
    in
      if start >= n then NONE else loop (start, IntInf.fromInt 0, false)
    end

  fun parseCoreInt (s : string) : IntInf.int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else if n >= 3 andalso String.sub (s, 0) = #"0" andalso String.sub (s, 1) = #"o" then
        parseRadixDigits (s, 2, 8, false)
      else if n >= 3 andalso String.sub (s, 0) = #"0" andalso String.sub (s, 1) = #"x" then
        parseRadixDigits (s, 2, 16, false)
      else
        let
          val (neg, start) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          case parseRadixDigits (s, start, 10, false) of
            SOME v => SOME (if neg then IntInf.~ v else v)
          | NONE => NONE
        end
    end

  fun parseJsonInt (s : string) : IntInf.int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            if String.sub (s, 0) = #"-" then (true, 1) else (false, 0)
        in
          if start >= n then NONE
          else if String.sub (s, start) = #"0" then
            if start + 1 = n then SOME (IntInf.fromInt 0) else NONE
          else if Ascii.isDigit (String.sub (s, start)) then
            case parseRadixDigits (s, start, 10, false) of
              SOME v => SOME (if neg then IntInf.~ v else v)
            | NONE => NONE
          else NONE
        end
    end

  fun parseRealString (s : string) : real option =
    let
      val n = String.size s
      val cb = CharBuf.new (n + 2)
      val start =
        if n > 0 andalso String.sub (s, 0) = #"+" then 1
        else if n > 0 andalso String.sub (s, 0) = #"-" then (CharBuf.pushChar (cb, #"-"); 1)
        else 0
      (* Normalize ".5" -> "0.5" and "1." / "1.e5" -> "1.0" / "1.0e5" so SML
         Real.fromString (IEEEReal.scanNumeral) always consumes the full float
         including any exponent following a trailing decimal point. *)
      fun loop i =
        if i >= n then CharBuf.toString cb
        else
          let val c = String.sub (s, i) in
            if c = #"." then
              (if i = start then CharBuf.pushChar (cb, #"0") else ();
               CharBuf.pushChar (cb, #".");
               if i + 1 >= n orelse not (Ascii.isDigit (String.sub (s, i + 1))) then
                 CharBuf.pushChar (cb, #"0")
               else ();
               loop (i + 1))
            else
              (CharBuf.pushChar (cb, c); loop (i + 1))
          end
    in
      Real.fromString (loop start)
    end

  fun parseCoreFloat (allowIntForm : bool) (s : string) : real option =
    if s = ".inf" orelse s = ".Inf" orelse s = ".INF"
       orelse s = "+.inf" orelse s = "+.Inf" orelse s = "+.INF" then
      SOME Real.posInf
    else if s = "-.inf" orelse s = "-.Inf" orelse s = "-.INF" then
      SOME Real.negInf
    else if s = ".nan" orelse s = ".NaN" orelse s = ".NAN" then
      SOME nanReal
    else
      let
        val n = String.size s
        fun scanDigits i =
          if i < n andalso Ascii.isDigit (String.sub (s, i)) then scanDigits (i + 1) else i
        fun checkExp i =
          if i = n then true
          else if String.sub (s, i) = #"e" orelse String.sub (s, i) = #"E" then
            let
              val j =
                if i + 1 < n andalso (String.sub (s, i + 1) = #"+" orelse String.sub (s, i + 1) = #"-") then
                  i + 2
                else i + 1
              val k = scanDigits j
            in
              k > j andalso k = n
            end
          else false
        val start =
          if n > 0 andalso (String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"+") then 1 else 0
        val valid =
          if start >= n then false
          else if String.sub (s, start) = #"." then
            let
              val k = scanDigits (start + 1)
            in
              k > start + 1 andalso checkExp k
            end
          else
            let
              val d1 = scanDigits start
            in
              if d1 = start then false
              else if d1 = n then allowIntForm
              else if String.sub (s, d1) = #"." then
                let val d2 = scanDigits (d1 + 1) in checkExp d2 end
              else if String.sub (s, d1) = #"e" orelse String.sub (s, d1) = #"E" then
                checkExp d1
              else false
            end
      in
        if valid then parseRealString s else NONE
      end

  fun parseJsonFloat (allowIntForm : bool) (s : string) : real option =
    let
      val n = String.size s
      fun scanDigits i =
        if i < n andalso Ascii.isDigit (String.sub (s, i)) then scanDigits (i + 1) else i
      val start = if n > 0 andalso String.sub (s, 0) = #"-" then 1 else 0
      val intEnd =
        if start >= n then ~1
        else if String.sub (s, start) = #"0" then start + 1
        else if Ascii.isDigit (String.sub (s, start)) then scanDigits start
        else ~1
    in
      if intEnd < 0 then NONE
      else
        let
          val (hasFrac, afterFrac) =
            if intEnd < n andalso String.sub (s, intEnd) = #"." then
              let val k = scanDigits (intEnd + 1) in
                if k > intEnd + 1 then (true, k) else (false, ~1)
              end
            else (false, intEnd)
        in
          if afterFrac < 0 then NONE
          else
            let
              val (hasExp, afterExp) =
                if afterFrac < n andalso (String.sub (s, afterFrac) = #"e" orelse String.sub (s, afterFrac) = #"E") then
                  let
                    val j =
                      if afterFrac + 1 < n andalso (String.sub (s, afterFrac + 1) = #"+" orelse String.sub (s, afterFrac + 1) = #"-") then
                        afterFrac + 2
                      else afterFrac + 1
                    val k = scanDigits j
                  in
                    if k > j then (true, k) else (false, ~1)
                  end
                else (false, afterFrac)
            in
              if (hasFrac orelse hasExp orelse allowIntForm) andalso afterExp = n then parseRealString s
              else NONE
            end
        end
    end

  fun stripUnderscores (s : string) : string =
    String.translate (fn #"_" => "" | c => String.str c) s

  fun parseSexagesimalInt (s : string, start : int, neg : bool) : IntInf.int option =
    let
      val parts = String.fields (fn c => c = #":") (String.extract (s, start, NONE))
    in
      case parts of
        [] => NONE
      | [_] => NONE
      | first :: rest =>
          let
            val n1 = String.size first
            val okFirst =
              n1 >= 1 andalso Ascii.isDigit (String.sub (first, 0))
              andalso String.sub (first, 0) <> #"0"
            fun checkRest [] acc = SOME (if neg then IntInf.~ acc else acc)
              | checkRest (p :: ps) acc =
                  let val m = String.size p in
                    if m = 1 andalso Ascii.isDigit (String.sub (p, 0)) then
                      let val d = Char.ord (String.sub (p, 0)) - Char.ord #"0" in
                        checkRest ps (IntInf.+ (IntInf.* (acc, IntInf.fromInt 60), IntInf.fromInt d))
                      end
                    else if m = 2 andalso String.sub (p, 0) >= #"0" andalso String.sub (p, 0) <= #"5"
                            andalso Ascii.isDigit (String.sub (p, 1)) then
                      let
                        val d = (Char.ord (String.sub (p, 0)) - Char.ord #"0") * 10
                                + (Char.ord (String.sub (p, 1)) - Char.ord #"0")
                      in
                        checkRest ps (IntInf.+ (IntInf.* (acc, IntInf.fromInt 60), IntInf.fromInt d))
                      end
                    else NONE
                  end
          in
            if not okFirst then NONE
            else
              case parseRadixDigits (first, 0, 10, true) of
                SOME v => checkRest rest v
              | NONE => NONE
          end
    end

  fun parseYaml11Int (s : string) : IntInf.int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun applySign NONE = NONE
            | applySign (SOME v) = SOME (if neg then IntInf.~ v else v)
        in
          if start >= n then NONE
          else if start + 2 <= n andalso String.sub (s, start) = #"0" andalso String.sub (s, start + 1) = #"b" then
            applySign (parseRadixDigits (s, start + 2, 2, true))
          else if start + 2 <= n andalso String.sub (s, start) = #"0" andalso String.sub (s, start + 1) = #"o" then
            applySign (parseRadixDigits (s, start + 2, 8, true))
          else if start + 2 <= n andalso String.sub (s, start) = #"0" andalso String.sub (s, start + 1) = #"x" then
            applySign (parseRadixDigits (s, start + 2, 16, true))
          else if String.sub (s, start) = #"0" then
            if start + 1 = n then SOME (IntInf.fromInt 0)
            else applySign (parseRadixDigits (s, start + 1, 8, true))
          else if Ascii.isDigit (String.sub (s, start)) then
            if CharVector.exists (fn c => c = #":") (String.extract (s, start, NONE)) then
              parseSexagesimalInt (s, start, neg)
            else
              applySign (parseRadixDigits (s, start, 10, true))
          else NONE
        end
    end

  fun parseSexagesimalFloat (s : string, start : int, neg : bool) : real option =
    let
      val body = String.extract (s, start, NONE)
      fun findDot i =
        if i >= String.size body then NONE
        else if String.sub (body, i) = #"." then SOME i
        else findDot (i + 1)
    in
      case findDot 0 of
        NONE => NONE
      | SOME dotIdx =>
          let
            val intPart = String.substring (body, 0, dotIdx)
            val fracPart = String.extract (body, dotIdx + 1, NONE)
            val fracClean = stripUnderscores fracPart
            val fracOk = CharVector.all Ascii.isDigit fracClean
          in
            if not fracOk orelse String.size intPart = 0 then NONE
            else
              case parseSexagesimalInt (intPart, 0, false) of
                NONE => NONE
              | SOME whole =>
                  let
                    val fracStr = if String.size fracClean = 0 then "0.0" else "0." ^ fracClean
                  in
                    case parseRealString fracStr of
                      NONE => NONE
                    | SOME fv =>
                        let val total = Real.fromLargeInt whole + fv in
                          SOME (if neg then Real.~ total else total)
                        end
                  end
          end
    end

  fun parseYaml11Float (allowIntForm : bool) (s : string) : real option =
    if s = ".inf" orelse s = ".Inf" orelse s = ".INF"
       orelse s = "+.inf" orelse s = "+.Inf" orelse s = "+.INF" then
      SOME Real.posInf
    else if s = "-.inf" orelse s = "-.Inf" orelse s = "-.INF" then
      SOME Real.negInf
    else if s = ".nan" orelse s = ".NaN" orelse s = ".NAN" then
      SOME nanReal
    else
      let
        val n = String.size s
        val (neg, start) =
          if n > 0 andalso String.sub (s, 0) = #"-" then (true, 1)
          else if n > 0 andalso String.sub (s, 0) = #"+" then (false, 1)
          else (false, 0)
        fun scanDigitsUnderscore i =
          if i < n andalso (Ascii.isDigit (String.sub (s, i)) orelse String.sub (s, i) = #"_") then
            scanDigitsUnderscore (i + 1)
          else i
        fun scanPlainDigits i =
          if i < n andalso Ascii.isDigit (String.sub (s, i)) then scanPlainDigits (i + 1) else i
        fun checkExpStrict i =
          if i = n then true
          else if String.sub (s, i) = #"e" orelse String.sub (s, i) = #"E" then
            let
              val j =
                if i + 1 < n andalso (String.sub (s, i + 1) = #"+" orelse String.sub (s, i + 1) = #"-") then
                  i + 2
                else i + 1
              val k = scanPlainDigits j
            in
              k > j andalso k = n
            end
          else false
      in
        if start >= n then NONE
        else if CharVector.exists (fn c => c = #":") (String.extract (s, start, NONE)) then
          parseSexagesimalFloat (s, start, neg)
        else
          let
            val first = String.sub (s, start)
            val valid =
              if first = #"." then
                (* Leading dot must be followed immediately by a digit, never '_' *)
                start + 1 < n andalso Ascii.isDigit (String.sub (s, start + 1))
                andalso checkExpStrict (scanDigitsUnderscore (start + 1))
              else if Ascii.isDigit first then
                let
                  val d1 = scanDigitsUnderscore (start + 1)
                in
                  if d1 = n then allowIntForm
                  else if String.sub (s, d1) = #"." then
                    checkExpStrict (scanDigitsUnderscore (d1 + 1))
                  else if String.sub (s, d1) = #"e" orelse String.sub (s, d1) = #"E" then
                    (* Reject trailing underscore immediately before exponent e.g. 1_e5 *)
                    String.sub (s, d1 - 1) <> #"_" andalso checkExpStrict d1
                  else false
                end
              else false
          in
            if valid then parseCoreFloat allowIntForm (stripUnderscores s)
            else NONE
          end
      end

  (* ---- YAML 1.1 timestamp parser & formatter over lib/calendar ---- *)

  fun parseDigitsIn (s : string, i : int, minLen : int, maxLen : int) : (int * int) option =
    let
      val n = String.size s
      fun loop (j, acc, cnt) =
        if j < n andalso cnt < maxLen andalso Ascii.isDigit (String.sub (s, j)) then
          loop (j + 1, acc * 10 + (Char.ord (String.sub (s, j)) - Char.ord #"0"), cnt + 1)
        else
          if cnt >= minLen then SOME (acc, j) else NONE
    in
      loop (i, 0, 0)
    end

  fun parseTimestamp (s : string) : resolved_scalar option =
    let
      val n = String.size s
      fun expectChar (i, c) = i < n andalso String.sub (s, i) = c
      fun skipSpaces i =
        if i < n andalso (String.sub (s, i) = #" " orelse String.sub (s, i) = #"\t") then
          skipSpaces (i + 1)
        else i
    in
      if n < 8 then NONE
      else
        case parseDigitsIn (s, 0, 4, 4) of
          NONE => NONE
        | SOME (year, i1) =>
            if not (expectChar (i1, #"-")) then NONE
            else
              case parseDigitsIn (s, i1 + 1, 1, 2) of
                NONE => NONE
              | SOME (month, i2) =>
                  if not (expectChar (i2, #"-")) then NONE
                  else
                    case parseDigitsIn (s, i2 + 1, 1, 2) of
                      NONE => NONE
                    | SOME (day, i3) =>
                        let
                          val isCanonicalDate =
                            i3 = n andalso (i2 - (i1 + 1) = 2) andalso (i3 - (i2 + 1) = 2)
                        in
                          case CivilDate.fromYmdOpt {year = year, month = month, day = day} of
                            NONE => NONE
                          | SOME civilDate =>
                              if i3 = n then
                                if isCanonicalDate then SOME (ResolvedDate civilDate) else NONE
                              else
                                let
                                  val sep = String.sub (s, i3)
                                  val timeStart =
                                    if sep = #"T" orelse sep = #"t" then i3 + 1
                                    else if sep = #" " orelse sep = #"\t" then skipSpaces (i3 + 1)
                                    else ~1
                                in
                                  if timeStart < 0 orelse timeStart >= n then NONE
                                  else
                                    case parseDigitsIn (s, timeStart, 1, 2) of
                                      NONE => NONE
                                    | SOME (hour, i4) =>
                                        if not (expectChar (i4, #":")) then NONE
                                        else
                                          case parseDigitsIn (s, i4 + 1, 2, 2) of
                                            NONE => NONE
                                          | SOME (minute, i5) =>
                                              if not (expectChar (i5, #":")) then NONE
                                              else
                                                case parseDigitsIn (s, i5 + 1, 2, 2) of
                                                  NONE => NONE
                                                | SOME (second, i6) =>
                                                    let
                                                      val (nanos, i7) =
                                                        if expectChar (i6, #".") then
                                                          let
                                                            fun scanFrac (j, acc, digits) =
                                                              if j < n andalso Ascii.isDigit (String.sub (s, j)) then
                                                                if digits < 9 then
                                                                  scanFrac (j + 1, acc * 10 + (Char.ord (String.sub (s, j)) - Char.ord #"0"), digits + 1)
                                                                else
                                                                  scanFrac (j + 1, acc, digits)
                                                              else
                                                                let
                                                                  fun scale (v, d) =
                                                                    if d >= 9 then v else scale (v * 10, d + 1)
                                                                in
                                                                  if j = i6 + 1 then (~1, j)
                                                                  else (scale (acc, digits), j)
                                                                end
                                                          in
                                                            scanFrac (i6 + 1, 0, 0)
                                                          end
                                                        else (0, i6)
                                                    in
                                                      if nanos < 0 then NONE
                                                      else
                                                        case TimeOfDay.fromHmsNanoOpt {
                                                               hour = hour, minute = minute,
                                                               second = second, nanosecond = nanos
                                                             } of
                                                          NONE => NONE
                                                        | SOME tod =>
                                                            let
                                                              val plain = DateTime.makePlain (civilDate, tod)
                                                              val tzStart = skipSpaces i7
                                                            in
                                                              if tzStart = n then
                                                                if i7 = n then SOME (ResolvedPlainDateTime plain)
                                                                else NONE
                                                              else
                                                                let val tc = String.sub (s, tzStart) in
                                                                  if tc = #"Z" orelse tc = #"z" then
                                                                    if tzStart + 1 = n then
                                                                      SOME (ResolvedZonedDateTime {
                                                                        instant = DateTime.instantFromUtcPlain plain,
                                                                        offsetSec = 0
                                                                      })
                                                                    else NONE
                                                                  else if tc = #"+" orelse tc = #"-" then
                                                                    let val sign = if tc = #"-" then ~1 else 1 in
                                                                      case parseDigitsIn (s, tzStart + 1, 1, 2) of
                                                                        NONE => NONE
                                                                      | SOME (offH, i8) =>
                                                                          if offH > 23 then NONE
                                                                          else
                                                                            let
                                                                              val (offM, i9) =
                                                                                if expectChar (i8, #":") then
                                                                                  case parseDigitsIn (s, i8 + 1, 2, 2) of
                                                                                    SOME (m, j) => (m, j)
                                                                                  | NONE => (~1, i8)
                                                                                else (0, i8)
                                                                            in
                                                                              if offM < 0 orelse offM > 59 orelse i9 <> n then NONE
                                                                              else
                                                                                let val offSec = sign * (offH * 3600 + offM * 60) in
                                                                                  SOME (ResolvedZonedDateTime {
                                                                                    instant = DateTime.instantFromOffsetPlain (plain, offSec),
                                                                                    offsetSec = offSec
                                                                                  })
                                                                                end
                                                                            end
                                                                    end
                                                                  else NONE
                                                                end
                                                            end
                                                    end
                                end
                        end
    end

  fun pad2 n = if n < 10 then "0" ^ Int.toString n else Int.toString n

  fun formatTimestamp rs =
    case rs of
      ResolvedDate d => CalendarFormat.toIsoDate d
    | ResolvedPlainDateTime p => CalendarFormat.toIsoPlain p
    | ResolvedZonedDateTime {instant, offsetSec} =>
        if offsetSec = 0 then
          CalendarFormat.toRfc3339Utc instant
        else
          let
            val plain = DateTime.instantToOffsetPlain (instant, offsetSec)
            val sign = if offsetSec < 0 then "-" else "+"
            val absSec = Int.abs offsetSec
            val hh = absSec div 3600
            val mm = (absSec mod 3600) div 60
          in
            CalendarFormat.toIsoPlain plain ^ sign ^ pad2 hh ^ ":" ^ pad2 mm
          end
    | _ => raise Domain

  (* ---- Schema resolution functions ---- *)

  fun resolveExplicitCommon (allowYaml11 : bool) (uri : string, v : string) : tag_kind * resolved_scalar =
    case classifyTag uri of
      NullTag =>
        if v = "" orelse v = "~" orelse v = "null" orelse v = "Null" orelse v = "NULL" then
          (NullTag, ResolvedNull)
        else
          schemaError ("S001", "invalid !!null scalar: " ^ v)
    | BoolTag =>
        if v = "true" orelse v = "True" orelse v = "TRUE" then (BoolTag, ResolvedBool true)
        else if v = "false" orelse v = "False" orelse v = "FALSE" then (BoolTag, ResolvedBool false)
        else if allowYaml11 andalso (v = "y" orelse v = "Y" orelse v = "yes" orelse v = "Yes" orelse v = "YES"
                                     orelse v = "on" orelse v = "On" orelse v = "ON") then
          (BoolTag, ResolvedBool true)
        else if allowYaml11 andalso (v = "n" orelse v = "N" orelse v = "no" orelse v = "No" orelse v = "NO"
                                     orelse v = "off" orelse v = "Off" orelse v = "OFF") then
          (BoolTag, ResolvedBool false)
        else
          schemaError ("S002", "invalid !!bool scalar: " ^ v)
    | IntTag =>
        let
          val parsed = if allowYaml11 then parseYaml11Int v else parseCoreInt v
        in
          case parsed of
            SOME i => (IntTag, ResolvedInt i)
          | NONE => schemaError ("S003", "invalid !!int scalar: " ^ v)
        end
    | FloatTag =>
        let
          val parsed = if allowYaml11 then parseYaml11Float true v else parseCoreFloat true v
        in
          case parsed of
            SOME f => (FloatTag, ResolvedFloat f)
          | NONE => schemaError ("S004", "invalid !!float scalar: " ^ v)
        end
    | StrTag => (StrTag, ResolvedStr v)
    | BinaryTag =>
        if allowYaml11 then
          (case Base64.decodeWith {
                  alphabet = Base64.Standard,
                  acceptBothAlphabets = false,
                  ignoreWhitespace = true,
                  requirePadding = true,
                  strictPadBits = true
                } v of
             SOME bytes => (BinaryTag, ResolvedBytes bytes)
           | NONE => schemaError ("S005", "invalid !!binary base64 scalar"))
        else (BinaryTag, ResolvedStr v)
    | TimestampTag =>
        if allowYaml11 then
          (case parseTimestamp v of
             SOME ts => (TimestampTag, ts)
           | NONE => schemaError ("S006", "invalid !!timestamp scalar: " ^ v))
        else (TimestampTag, ResolvedStr v)
    | MergeTag =>
        if allowYaml11 then
          if v = "<<" then (MergeTag, ResolvedMerge)
          else schemaError ("S007", "invalid !!merge scalar: " ^ v)
        else (MergeTag, ResolvedStr v)
    | kind => (kind, ResolvedStr v)

  fun resolvePlainCore (v : string) : tag_kind * resolved_scalar =
    if v = "" orelse v = "~" orelse v = "null" orelse v = "Null" orelse v = "NULL" then
      (NullTag, ResolvedNull)
    else if v = "true" orelse v = "True" orelse v = "TRUE" then
      (BoolTag, ResolvedBool true)
    else if v = "false" orelse v = "False" orelse v = "FALSE" then
      (BoolTag, ResolvedBool false)
    else
      case parseCoreInt v of
        SOME i => (IntTag, ResolvedInt i)
      | NONE =>
          (case parseCoreFloat false v of
             SOME f => (FloatTag, ResolvedFloat f)
           | NONE => (StrTag, ResolvedStr v))

  fun resolvePlainJson (v : string) : tag_kind * resolved_scalar =
    if v = "null" then (NullTag, ResolvedNull)
    else if v = "true" then (BoolTag, ResolvedBool true)
    else if v = "false" then (BoolTag, ResolvedBool false)
    else
      case parseJsonInt v of
        SOME i => (IntTag, ResolvedInt i)
      | NONE =>
          (case parseJsonFloat false v of
             SOME f => (FloatTag, ResolvedFloat f)
           | NONE => schemaError ("S008", "unresolvable plain scalar in JSON schema: " ^ v))

  fun resolvePlainYaml11 (v : string) : tag_kind * resolved_scalar =
    if v = "<<" then (MergeTag, ResolvedMerge)
    else if v = "" orelse v = "~" orelse v = "null" orelse v = "Null" orelse v = "NULL" then
      (NullTag, ResolvedNull)
    else if v = "true" orelse v = "True" orelse v = "TRUE"
            orelse v = "y" orelse v = "Y" orelse v = "yes" orelse v = "Yes" orelse v = "YES"
            orelse v = "on" orelse v = "On" orelse v = "ON" then
      (BoolTag, ResolvedBool true)
    else if v = "false" orelse v = "False" orelse v = "FALSE"
            orelse v = "n" orelse v = "N" orelse v = "no" orelse v = "No" orelse v = "NO"
            orelse v = "off" orelse v = "Off" orelse v = "OFF" then
      (BoolTag, ResolvedBool false)
    else
      case parseYaml11Int v of
        SOME i => (IntTag, ResolvedInt i)
      | NONE =>
          (case parseYaml11Float false v of
             SOME f => (FloatTag, ResolvedFloat f)
           | NONE =>
               (case parseTimestamp v of
                  SOME ts => (TimestampTag, ts)
                | NONE => (StrTag, ResolvedStr v)))

  val failsafe : schema = {
    name = "failsafe",
    resolvePlain = fn v => (StrTag, ResolvedStr v),
    resolveExplicit = fn (uri, v) =>
      if uri = strTagUri then (StrTag, ResolvedStr v)
      else (classifyTag uri, ResolvedStr v)
  }

  val json : schema = {
    name = "json",
    resolvePlain = resolvePlainJson,
    resolveExplicit = fn (uri, v) =>
      case classifyTag uri of
        NullTag => if v = "null" then (NullTag, ResolvedNull)
                   else schemaError ("S001", "invalid JSON !!null scalar: " ^ v)
      | BoolTag => if v = "true" then (BoolTag, ResolvedBool true)
                   else if v = "false" then (BoolTag, ResolvedBool false)
                   else schemaError ("S002", "invalid JSON !!bool scalar: " ^ v)
      | IntTag => (case parseJsonInt v of
                     SOME i => (IntTag, ResolvedInt i)
                   | NONE => schemaError ("S003", "invalid JSON !!int scalar: " ^ v))
      | FloatTag => (case parseJsonFloat true v of
                       SOME f => (FloatTag, ResolvedFloat f)
                     | NONE => schemaError ("S004", "invalid JSON !!float scalar: " ^ v))
      | StrTag => (StrTag, ResolvedStr v)
      | other => resolveExplicitCommon false (uri, v)
  }

  val core : schema = {
    name = "core",
    resolvePlain = resolvePlainCore,
    resolveExplicit = resolveExplicitCommon false
  }

  val yaml11 : schema = {
    name = "yaml1.1",
    resolvePlain = resolvePlainYaml11,
    resolveExplicit = resolveExplicitCommon true
  }

  fun fromKind k =
    case k of
      Failsafe => failsafe
    | Json => json
    | Core => core
    | Yaml1_1 => yaml11

  fun custom {name = n, base, resolvePlain = rp, resolveExplicit = re} : schema = {
    name = n,
    resolvePlain = fn v =>
      (case rp v of
         SOME res => res
       | NONE => #resolvePlain base v),
    resolveExplicit = fn (uri, v) =>
      (case re (uri, v) of
         SOME res => (classifyTag uri, res)
       | NONE => #resolveExplicit base (uri, v))
  }

  fun name (s : schema) = #name s

  fun resolveScalar (s : schema) {tag, style, value} =
    case tag of
      SOME uri =>
        if uri = "!" then (StrTag, ResolvedStr value)
        else #resolveExplicit s (uri, value)
    | NONE =>
        (case style of
           Plain => #resolvePlain s value
         | _ => (StrTag, ResolvedStr value))

  (* ---- Plain-scalar lexical safety & quoting checks ---- *)

  fun isFlowIndicator c =
    c = #"," orelse c = #"[" orelse c = #"]" orelse c = #"{" orelse c = #"}"

  fun isPlainLexicallySafe (inFlow : bool, s : string) : bool =
    let
      val n = String.size s
    in
      if n = 0 then false
      else if s = "---" orelse s = "..." then false
      else
        let
          val c0 = String.sub (s, 0)
          val cLast = String.sub (s, n - 1)
          val badStart =
            c0 = #" " orelse c0 = #"\t" orelse c0 = #"#" orelse c0 = #"&"
            orelse c0 = #"*" orelse c0 = #"!" orelse c0 = #"|" orelse c0 = #">"
            orelse c0 = #"'" orelse c0 = #"\"" orelse c0 = #"%" orelse c0 = #"@"
            orelse c0 = #"`" orelse isFlowIndicator c0
            orelse ((c0 = #"-" orelse c0 = #"?" orelse c0 = #":")
                    andalso (n = 1 orelse String.sub (s, 1) = #" " orelse String.sub (s, 1) = #"\t"
                             orelse (inFlow andalso isFlowIndicator (String.sub (s, 1)))))
          val badEnd = cLast = #" " orelse cLast = #"\t" orelse cLast = #":"
          fun scan i =
            if i >= n then true
            else
              let val b = Char.ord (String.sub (s, i)) in
                if b < 0x20 orelse b = 0x7F then false
                else if b < 0x80 then
                  let val c = String.sub (s, i) in
                    if inFlow andalso isFlowIndicator c then false
                    else if c = #":" andalso i + 1 < n
                            andalso (String.sub (s, i + 1) = #" " orelse String.sub (s, i + 1) = #"\t"
                                     orelse (inFlow andalso isFlowIndicator (String.sub (s, i + 1)))) then false
                    else if c = #"#" andalso i > 0
                            andalso (String.sub (s, i - 1) = #" " orelse String.sub (s, i - 1) = #"\t") then false
                    else scan (i + 1)
                  end
                else
                  case Utf8.decode (s, i) of
                    NONE => false
                  | SOME (cp, len) =>
                      (* Reject C1 controls, BOM, NEL, LS, PS, and non-printable U+FFFE/U+FFFF in plain scalars *)
                      if (cp >= 0x80 andalso cp <= 0x9F)
                         orelse cp = 0xFEFF orelse cp = 0x2028 orelse cp = 0x2029
                         orelse cp = 0xFFFE orelse cp = 0xFFFF then false
                      else scan (i + len)
              end
        in
          (not badStart) andalso (not badEnd) andalso scan 0
        end
    end

  fun isSafePlain (s : schema) {inFlow, value} : bool =
    if not (isPlainLexicallySafe (inFlow, value)) then false
    else
      (case #resolvePlain s value of
         (StrTag, ResolvedStr v) => v = value
       | _ => false)
      handle YamlPos.YamlError _ => false

  fun needsQuoting (s : schema) {inFlow, safeForYaml11, value} : bool =
    if not (isSafePlain s {inFlow = inFlow, value = value}) then true
    else if safeForYaml11 andalso not (isSafePlain yaml11 {inFlow = inFlow, value = value}) then true
    else false
end
