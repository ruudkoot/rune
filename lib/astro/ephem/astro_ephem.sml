(* Multi-backend Solar System ephemeris engine: fast built-in ERFA Epv00,
   full untruncated IMCCE VSOP87 + full untruncated ELP2000-82B, O(1)-memory
   pure-SML JPL NAIF SPICE DAF/SPK & JPL DE binary readers, PCK/LSK text
   kernels, physical ephemerides, and observational phenomena.

   Implements: ASTRO_EPHEM *)
structure AstroEphem :> ASTRO_EPHEM =
struct
  datatype body =
      SolarSystemBarycenter
    | MercuryBarycenter
    | VenusBarycenter
    | EarthMoonBarycenter
    | MarsBarycenter
    | JupiterBarycenter
    | SaturnBarycenter
    | UranusBarycenter
    | NeptuneBarycenter
    | PlutoBarycenter
    | Sun
    | Mercury
    | Venus
    | Earth
    | Moon
    | Mars
    | Jupiter
    | Saturn
    | Uranus
    | Neptune
    | Pluto
    | NaifId of int

  type state_km = {
    posKm : AstroConst.vec3,
    velKmS : AstroConst.vec3
  }

  datatype light_time_mode =
      Geometric
    | LightTime
    | Apparent

  type spk_segment_info = {
    targetId : int,
    centerId : int,
    frameId : int,
    dataType : int,
    startEtSec : real,
    stopEtSec : real,
    descriptor : string
  }

  type spk_segment_rec = {
    info : spk_segment_info,
    beginAddr : int,
    endAddr : int
  }

  type spk_kernel = {
    src : ByteSource.source,
    order : Binary.order,
    fileSize : IntInf.int,
    closed : bool ref,
    segments : spk_segment_rec vector
  }

  type jpl_de_info = {
    deNumber : int,
    startJd : real,
    stopJd : real,
    stepDays : real,
    auKm : real,
    emrat : real
  }

  type jpl_de_kernel = {
    src : ByteSource.source,
    order : Binary.order,
    fileSize : IntInf.int,
    closed : bool ref,
    info : jpl_de_info,
    recBytes : int,
    nBlocks : int,
    ipt : (int * int * int) vector
  }

  datatype tk_value =
      TkReals of real vector
    | TkStrings of string vector

  type text_kernel = (string * tk_value) list

  datatype provider =
      BuiltInEpv00
    | BuiltInFull
    | SpkStack of spk_kernel list
    | JplDe of jpl_de_kernel

  type physical_ephem = {
    elongation : AstroConst.angle,
    phaseAngle : AstroConst.angle,
    illuminatedFraction : real,
    angularDiameter : AstroConst.angle,
    apparentMag : real option
  }

  datatype horizon =
      StandardRefracted
    | CivilTwilight
    | NauticalTwilight
    | AstronomicalTwilight
    | CustomAltitude of AstroConst.angle

  datatype event_kind = Rise | UpperTransit | Set | LowerTransit

  type rise_set_event = {
    kind : event_kind,
    time : AstroTime.t,
    azimuth : AstroConst.angle,
    altitude : AstroConst.angle
  }

  datatype moon_phase = NewMoon | FirstQuarter | FullMoon | LastQuarter

  datatype eclipse_kind =
      SolarTotal
    | SolarAnnular
    | SolarHybrid
    | SolarPartial
    | LunarTotal
    | LunarPartial
    | LunarPenumbral

  type eclipse_event = {
    kind : eclipse_kind,
    greatestTime : AstroTime.t,
    magnitude : real,
    gamma : real,
    durationSec : real option
  }

  (* ---- Constants & Error Helpers ---- *)

  val pi = AstroConst.pi
  val twoPi = AstroConst.twoPi
  val halfPi = 0.5 * pi
  val degToRad = AstroConst.degToRad
  val radToDeg = AstroConst.radToDeg
  val arcsecToRad = AstroConst.arcsecToRad
  val masToRad = AstroConst.masToRad
  val dj00 = AstroConst.j2000Jd
  val djy = AstroConst.julianYearDays
  val djc = AstroConst.julianCenturyDays
  val djm = 365250.0
  val daySec = AstroConst.secondsPerDay
  val auKm = AstroConst.auMeters / 1000.0
  val cKmS = AstroConst.c / 1000.0
  val pcToAu = AstroConst.pcMeters / AstroConst.auMeters
  val erfaSrs = (2.0 * AstroConst.gmSun) / (AstroConst.c * AstroConst.c * AstroConst.auMeters)
  val wfSiderealRadS = (twoPi * 1.00273781191135448) / daySec
  val earthMoonRatio = 81.30056907419062
  val moonEmbFactor = 1.0 / (1.0 + earthMoonRatio)
  val ln10 = Math.ln 10.0

  val earthEqRadiusKm = AstroConst.earthRadiusWgs84 / 1000.0
  val sunRadiusKm = AstroConst.solarRadius / 1000.0
  val moonRadiusKm = 1737.4

  fun fail (code, ctx, msg) =
    raise AstroError.Error {code = code, context = ctx, message = msg}

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun singularErr (ctx, msg) = fail (AstroError.SingularTransform, ctx, msg)
  fun unsupportedErr (ctx, msg) = fail (AstroError.UnsupportedFeature, ctx, msg)
  fun missingErr (ctx, msg) = fail (AstroError.MissingData, ctx, msg)

  fun formatErr (ctx, msg) = fail (AstroError.FormatError, ctx, msg)
  fun limitErr (ctx, msg) = fail (AstroError.LimitExceeded, ctx, msg)
  fun outOfRangeErr (ctx, msg) = fail (AstroError.OutOfRange, ctx, msg)
  fun ioErr (ctx, msg) = fail (AstroError.IoError, ctx, msg)

  fun ensureFinite (ctx, name, r) =
    if Real.isFinite r then r
    else invalidArg (ctx, name ^ " must be finite")

  fun hypot2 (a, b) =
    let
      val aa = Real.abs a
      val ab = Real.abs b
      val m = Real.max (aa, ab)
    in
      if not (Real.isFinite m) then aa + ab
      else if Real.== (m, 0.0) then 0.0
      else
        let
          val ra = aa / m
          val rb = ab / m
        in
          m * Math.sqrt (ra * ra + rb * rb)
        end
    end

  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val cache = ref NONE
    in
      fn () =>
        case !cache of
          SOME v => v
        | NONE =>
            let
              val v = build ()
            in
              cache := SOME v;
              v
            end
    end

  fun toTdbPair (timeCtx, tm) =
    if AstroTime.scaleOf tm = AstroTime.TDB then AstroTime.toJd2 tm
    else AstroTime.toJd2 (AstroTime.convert timeCtx AstroTime.TDB tm)

  (* ---- NAIF ID Mapping & M5 Kernel Stubs ---- *)

  fun bodyToNaifId b =
    case b of
      SolarSystemBarycenter => 0
    | MercuryBarycenter => 1
    | VenusBarycenter => 2
    | EarthMoonBarycenter => 3
    | MarsBarycenter => 4
    | JupiterBarycenter => 5
    | SaturnBarycenter => 6
    | UranusBarycenter => 7
    | NeptuneBarycenter => 8
    | PlutoBarycenter => 9
    | Sun => 10
    | Mercury => 199
    | Venus => 299
    | Earth => 399
    | Moon => 301
    | Mars => 499
    | Jupiter => 599
    | Saturn => 699
    | Uranus => 799
    | Neptune => 899
    | Pluto => 999
    | NaifId id => id

  fun normalizeBody b =
    case b of
      NaifId 0 => SolarSystemBarycenter
    | NaifId 1 => MercuryBarycenter
    | NaifId 2 => VenusBarycenter
    | NaifId 3 => EarthMoonBarycenter
    | NaifId 4 => MarsBarycenter
    | NaifId 5 => JupiterBarycenter
    | NaifId 6 => SaturnBarycenter
    | NaifId 7 => UranusBarycenter
    | NaifId 8 => NeptuneBarycenter
    | NaifId 9 => PlutoBarycenter
    | NaifId 10 => Sun
    | NaifId 199 => Mercury
    | NaifId 299 => Venus
    | NaifId 399 => Earth
    | NaifId 301 => Moon
    | NaifId 499 => Mars
    | NaifId 599 => Jupiter
    | NaifId 699 => Saturn
    | NaifId 799 => Uranus
    | NaifId 899 => Neptune
    | NaifId 999 => Pluto
    | _ => b

  (* ---- NAIF SPICE Text Kernels (PCK / LSK) ---- *)

  fun trimAsciiRight (s : string) : string =
    let
      fun loop i =
        if i <= 0 then ""
        else
          let val c = String.sub (s, i - 1)
          in if c = #" " orelse c = #"\000" orelse c = #"\r" orelse c = #"\n" orelse c = #"\t"
             then loop (i - 1)
             else String.substring (s, 0, i)
          end
    in
      loop (size s)
    end

  fun trimAscii (s : string) : string =
    let
      val n = size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun left i = if i < n andalso isWs (String.sub (s, i)) then left (i + 1) else i
      fun right i = if i > 0 andalso isWs (String.sub (s, i - 1)) then right (i - 1) else i
      val l = left 0
      val r = right n
    in
      if r <= l then "" else String.substring (s, l, r - l)
    end

  fun toUpperAscii (s : string) : string =
    CharVector.map Char.toUpper s

  fun parseStrictInt (ctx : string, tok : string) : int =
    let
      val n = size tok
      val _ = if n = 0 then formatErr (ctx, "empty integer literal") else ()
      val (startIdx, neg) =
        case String.sub (tok, 0) of
          #"+" => (1, false)
        | #"-" => (1, true)
        | _ => (0, false)
      val _ = if startIdx >= n then formatErr (ctx, "invalid integer literal: " ^ tok) else ()
      fun allDigits i =
        if i >= n then true
        else Char.isDigit (String.sub (tok, i)) andalso allDigits (i + 1)
      val _ = if allDigits startIdx then () else formatErr (ctx, "invalid integer literal: " ^ tok)
      val digits = String.extract (tok, startIdx, NONE)
      val smlStr = if neg then "~" ^ digits else digits
    in
      (case Int.fromString smlStr of
         SOME v => v
       | NONE => formatErr (ctx, "invalid integer literal: " ^ tok))
      handle Overflow => formatErr (ctx, "integer overflow: " ^ tok)
    end

  fun parseStrictReal (ctx : string, tok : string) : real =
    let
      val n = size tok
      val _ = if n = 0 then formatErr (ctx, "empty numeric literal") else ()
      val (i0, neg) =
        case String.sub (tok, 0) of
          #"+" => (1, false)
        | #"-" => (1, true)
        | _ => (0, false)
      fun scanDigits i =
        if i < n andalso Char.isDigit (String.sub (tok, i)) then scanDigits (i + 1) else i
      val i1 = scanDigits i0
      val intLen = i1 - i0
      val (hasDot, i2, fracLen) =
        if i1 < n andalso String.sub (tok, i1) = #"." then
          let val j = scanDigits (i1 + 1) in (true, j, j - (i1 + 1)) end
        else
          (false, i1, 0)
      val _ =
        if intLen = 0 andalso fracLen = 0 then
          formatErr (ctx, "invalid numeric literal: " ^ tok)
        else ()
      val (expStr, iEnd) =
        if i2 < n andalso
           (let val c = String.sub (tok, i2) in c = #"e" orelse c = #"E" orelse c = #"d" orelse c = #"D" end)
        then
          let
            val (e0, eNeg) =
              if i2 + 1 < n then
                case String.sub (tok, i2 + 1) of
                  #"+" => (i2 + 2, false)
                | #"-" => (i2 + 2, true)
                | _ => (i2 + 1, false)
              else formatErr (ctx, "missing exponent in numeric literal: " ^ tok)
            val e1 = scanDigits e0
            val _ = if e1 = e0 then formatErr (ctx, "missing exponent digits in numeric literal: " ^ tok) else ()
            val eDigits = String.substring (tok, e0, e1 - e0)
          in
            ((if eNeg then "E~" else "E") ^ eDigits, e1)
          end
        else ("", i2)
      val _ = if iEnd = n then () else formatErr (ctx, "trailing characters in numeric literal: " ^ tok)
      val intPart = if intLen = 0 then "0" else String.substring (tok, i0, intLen)
      val fracPart =
        if not hasDot then ""
        else if fracLen = 0 then ".0"
        else "." ^ String.substring (tok, i1 + 1, fracLen)
      val norm = (if neg then "~" else "") ^ intPart ^ fracPart ^ expStr
    in
      case Real.fromString norm of
        SOME r =>
          if Real.isFinite r then r
          else formatErr (ctx, "non-finite numeric value: " ^ tok)
      | NONE => formatErr (ctx, "invalid numeric value in text kernel: " ^ tok)
    end

  fun parseMonthName (ctx : string, m : string) : int =
    case toUpperAscii m of
      "JAN" => 1 | "FEB" => 2 | "MAR" => 3 | "APR" => 4
    | "MAY" => 5 | "JUN" => 6 | "JUL" => 7 | "AUG" => 8
    | "SEP" => 9 | "OCT" => 10 | "NOV" => 11 | "DEC" => 12
    | _ => parseStrictInt (ctx, m)

  fun parseNaifDateToEt (ctx : string, tok : string) : real =
    let
      val body = String.extract (tok, 1, NONE)
      val up = toUpperAscii body
    in
      if size up >= 2 andalso String.substring (up, 0, 2) = "JD" then
        let
          val numStr = String.extract (body, 2, NONE)
          val jd = parseStrictReal (ctx, numStr)
          val et = (jd - dj00) * daySec
        in
          if Real.isFinite et then et
          else formatErr (ctx, "non-finite @JD date: " ^ tok)
        end
      else
        let
          fun splitDateTime s =
            let
              val n = size s
              fun findT i =
                if i >= n then NONE
                else if String.sub (s, i) = #"T" orelse String.sub (s, i) = #"t" then SOME i
                else findT (i + 1)
            in
              case findT 0 of
                SOME idx => (String.substring (s, 0, idx), String.extract (s, idx + 1, NONE))
              | NONE =>
                  let
                    val parts = String.fields (fn c => c = #"-") s
                  in
                    case parts of
                      [y, m, d] => (y ^ "-" ^ m ^ "-" ^ d, "")
                    | [y, m, d, hms] => (y ^ "-" ^ m ^ "-" ^ d, hms)
                    | _ => formatErr (ctx, "invalid NAIF date literal: " ^ tok)
                  end
            end
          val (dPart, tPart) = splitDateTime body
          val dFields = String.fields (fn c => c = #"-") dPart
          val (year, month, day) =
            case dFields of
              [ys, ms, ds] =>
                (parseStrictInt (ctx, ys), parseMonthName (ctx, ms), parseStrictInt (ctx, ds))
            | _ => formatErr (ctx, "invalid date part in " ^ tok)
          val (hour, minute, second) =
            if tPart = "" then (0, 0, 0.0)
            else
              case String.fields (fn c => c = #":") tPart of
                [hs, ms, ss] =>
                  (parseStrictInt (ctx, hs), parseStrictInt (ctx, ms), parseStrictReal (ctx, ss))
              | [hs, ms] =>
                  (parseStrictInt (ctx, hs), parseStrictInt (ctx, ms), 0.0)
              | _ => formatErr (ctx, "invalid time part in " ^ tok)
          val tm =
            AstroTime.fromYmdHms (AstroTime.TDB, {
              year = year, month = month, day = day,
              hour = hour, minute = minute, second = second
            })
            handle AstroError.Error _ => formatErr (ctx, "invalid NAIF date value: " ^ tok)
          val (jd1, jd2) = AstroTime.toJd2 tm
          val et = ((jd1 - dj00) + jd2) * daySec
        in
          if Real.isFinite et then et
          else formatErr (ctx, "non-finite NAIF date: " ^ tok)
        end
    end

  fun parseNaifReal (ctx : string, tok : string) : real =
    if size tok > 0 andalso String.sub (tok, 0) = #"@" then
      parseNaifDateToEt (ctx, tok)
    else
      parseStrictReal (ctx, tok)

  fun parseTextKernel (lim : AstroLimits.t) (text : string) : text_kernel =
    let
      val ctx = "AstroEphem.parseTextKernel"
      val _ = AstroLimits.validate lim
      val _ =
        if IntInf.fromInt (size text) > #maxFileBytes lim then
          limitErr (ctx, "text kernel exceeds maxFileBytes")
        else ()

      val lines = String.fields (fn c => c = #"\n") text
      fun collectDataLines (lst, inData, acc) =
        case lst of
          [] => String.concatWith "\n" (List.rev acc)
        | raw :: rest =>
            let
              val trimmed = trimAscii raw
            in
              if trimmed = "\\begindata" then collectDataLines (rest, true, acc)
              else if trimmed = "\\begintext" then collectDataLines (rest, false, acc)
              else if inData then collectDataLines (rest, true, raw :: acc)
              else collectDataLines (rest, false, acc)
            end

      val dataText = collectDataLines (lines, false, [])
      val n = size dataText

      datatype tk_tok =
          TkEq
        | TkPlusEq
        | TkLParen
        | TkRParen
        | TkComma
        | TkStr of string
        | TkAtom of string

      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun skipWs i = if i < n andalso isWs (String.sub (dataText, i)) then skipWs (i + 1) else i

      fun readQuoted (i, acc) =
        if i >= n then formatErr (ctx, "unterminated string literal in text kernel")
        else
          let val c = String.sub (dataText, i) in
            if c = #"'" then
              if i + 1 < n andalso String.sub (dataText, i + 1) = #"'" then
                readQuoted (i + 2, #"'" :: acc)
              else
                (String.implode (List.rev acc), i + 1)
            else if c = #"\n" orelse c = #"\r" then
              formatErr (ctx, "newline inside string literal in text kernel")
            else
              readQuoted (i + 1, c :: acc)
          end

      fun isSpecial c = isWs c orelse c = #"=" orelse c = #"(" orelse c = #")" orelse c = #"," orelse c = #"'"

      fun readWord (i, acc) =
        if i >= n then (String.implode (List.rev acc), i)
        else
          let val c = String.sub (dataText, i) in
            if isSpecial c then (String.implode (List.rev acc), i)
            else if c = #"+" andalso i + 1 < n andalso String.sub (dataText, i + 1) = #"=" andalso null acc then
              ("+=", i + 2)
            else if c = #"+" andalso i + 1 < n andalso String.sub (dataText, i + 1) = #"=" then
              (String.implode (List.rev acc), i)
            else readWord (i + 1, c :: acc)
          end

      fun tokenize (i, acc) =
        let val i0 = skipWs i in
          if i0 >= n then List.rev acc
          else
            let val c = String.sub (dataText, i0) in
              if c = #"=" then tokenize (i0 + 1, TkEq :: acc)
              else if c = #"(" then tokenize (i0 + 1, TkLParen :: acc)
              else if c = #")" then tokenize (i0 + 1, TkRParen :: acc)
              else if c = #"," then tokenize (i0 + 1, TkComma :: acc)
              else if c = #"'" then
                let val (s, i1) = readQuoted (i0 + 1, [])
                in tokenize (i1, TkStr s :: acc) end
              else
                let val (w, i1) = readWord (i0, []) in
                  if w = "+=" then tokenize (i1, TkPlusEq :: acc)
                  else tokenize (i1, TkAtom w :: acc)
                end
            end
        end

      val toks = tokenize (0, [])

      val maxItems = #maxTableRows lim
      val totalItems = ref 0
      fun bumpCount k =
        if k > maxItems - !totalItems then limitErr (ctx, "text kernel exceeds maxTableRows")
        else totalItems := !totalItems + k

      datatype scalar = SReal of real | SStr of string
      datatype tk_acc = AccReals of real list | AccStrings of string list

      fun parseListItems (ts, acc) =
        case ts of
          [] => formatErr (ctx, "unterminated '(' in text kernel")
        | TkRParen :: rest => (List.rev acc, rest)
        | TkComma :: rest => parseListItems (rest, acc)
        | TkStr s :: rest => (bumpCount 1; parseListItems (rest, SStr s :: acc))
        | TkAtom a :: rest => (bumpCount 1; parseListItems (rest, SReal (parseNaifReal (ctx, a)) :: acc))
        | _ => formatErr (ctx, "unexpected token inside '( ... )' in text kernel")

      fun scalarsToTkAcc items =
        case items of
          [] => formatErr (ctx, "empty vector assignment in text kernel")
        | SReal _ :: _ =>
            let
              val rsRev = List.foldl (fn (SReal r, acc) => r :: acc
                                       | (SStr _, _) => formatErr (ctx, "mixed string and numeric array")) [] items
            in
              AccReals rsRev
            end
        | SStr _ :: _ =>
            let
              val ssRev = List.foldl (fn (SStr s, acc) => s :: acc
                                       | (SReal _, _) => formatErr (ctx, "mixed string and numeric array")) [] items
            in
              AccStrings ssRev
            end

      fun parseRhs ts =
        case ts of
          TkLParen :: rest =>
            let val (items, rest') = parseListItems (rest, [])
            in (scalarsToTkAcc items, rest') end
        | TkStr s :: rest => (bumpCount 1; (AccStrings [s], rest))
        | TkAtom a :: rest => (bumpCount 1; (AccReals [parseNaifReal (ctx, a)], rest))
        | _ => formatErr (ctx, "expected assignment value in text kernel")

      fun bindVar (env : (string * tk_acc) list, name : string, isAppend : bool, v : tk_acc) : (string * tk_acc) list =
        let
          fun mergeVal (oldV, newV) =
            case (oldV, newV) of
              (AccReals aRev, AccReals bRev) => AccReals (bRev @ aRev)
            | (AccStrings aRev, AccStrings bRev) => AccStrings (bRev @ aRev)
            | _ => formatErr (ctx, "type mismatch appending to variable " ^ name)
          fun update [] = [(name, v)]
            | update ((k, oldV) :: rest) =
                if k = name then
                  (k, if isAppend then mergeVal (oldV, v) else v) :: rest
                else
                  (k, oldV) :: update rest
        in
          update env
        end

      fun parseStmts (ts, env) =
        case ts of
          [] => env
        | TkAtom name :: TkEq :: rest =>
            let val (v, rest') = parseRhs rest
            in parseStmts (rest', bindVar (env, name, false, v)) end
        | TkAtom name :: TkPlusEq :: rest =>
            let val (v, rest') = parseRhs rest
            in parseStmts (rest', bindVar (env, name, true, v)) end
        | _ => formatErr (ctx, "malformed assignment in text kernel")

      fun finalize (name, accV) =
        case accV of
          AccReals rsRev => (name, TkReals (Vector.fromList (List.rev rsRev)))
        | AccStrings ssRev => (name, TkStrings (Vector.fromList (List.rev ssRev)))
    in
      List.map finalize (parseStmts (toks, []))
    end

  fun textKernelReals (k : text_kernel, name : string) : real vector option =
    case List.find (fn (n, _) => n = name) k of
      SOME (_, TkReals v) => SOME v
    | _ => NONE

  fun textKernelStrings (k : text_kernel, name : string) : string vector option =
    case List.find (fn (n, _) => n = name) k of
      SOME (_, TkStrings v) => SOME v
    | _ => NONE

  (* ---- NAIF SPICE DAF / SPK O(1)-Memory Binary Reader ---- *)

  fun readSourceExact (ctx : string, src : ByteSource.source, off : IntInf.int, len : int) : Word8Vector.vector =
    if len < 0 orelse off < 0 then formatErr (ctx, "negative binary read offset or length")
    else
      ByteSource.readExact (src, off, len)
      handle IO.Io _ => formatErr (ctx, "unexpected EOF reading binary kernel")
           | Subscript => formatErr (ctx, "out-of-bounds read in binary kernel")

  fun readDafDoubles (ctx : string, src : ByteSource.source, ord : Binary.order, fileSize : IntInf.int,
                      wordAddr1 : int, count : int) : real vector =
    if wordAddr1 < 1 orelse count < 0 orelse count > 1048576 then
      formatErr (ctx, "invalid DAF double read range")
    else
      let
        val offBytes = IntInf.fromInt (wordAddr1 - 1) * IntInf.fromInt 8
        val byteLen = count * 8
      in
        if offBytes + IntInf.fromInt byteLen > fileSize then
          outOfRangeErr (ctx, "DAF double address exceeds file size")
        else
          let
            val bytes = readSourceExact (ctx, src, offBytes, byteLen)
          in
            Vector.tabulate (count, fn i => BinaryFloat.getF64 ord (bytes, i * 8))
          end
      end

  fun readDafDouble1 (ctx, src, ord, fileSize, wordAddr1) : real =
    Vector.sub (readDafDoubles (ctx, src, ord, fileSize, wordAddr1, 1), 0)

  fun exactIntFromReal (ctx : string, x : real) : int =
    if not (Real.isFinite x) then formatErr (ctx, "non-finite integer field in DAF/SPK")
    else
      let
        val r = Real.realRound x
      in
        if Real.abs (x - r) > 1.0e~6 then formatErr (ctx, "non-integer count in DAF/SPK")
        else (Real.floor r handle Overflow => formatErr (ctx, "integer field overflow in DAF/SPK"))
      end

  datatype rb_color = RbR | RbB
  datatype 'a rb_tree = RbE | RbT of rb_color * 'a rb_tree * 'a * 'a rb_tree

  fun rbMember cmp (x, t) =
    case t of
      RbE => false
    | RbT (_, l, y, r) =>
        (case cmp (x, y) of
           LESS => rbMember cmp (x, l)
         | GREATER => rbMember cmp (x, r)
         | EQUAL => true)

  fun rbBalance t =
    case t of
      (RbB, RbT (RbR, RbT (RbR, a, x, b), y, c), z, d) =>
        RbT (RbR, RbT (RbB, a, x, b), y, RbT (RbB, c, z, d))
    | (RbB, RbT (RbR, a, x, RbT (RbR, b, y, c)), z, d) =>
        RbT (RbR, RbT (RbB, a, x, b), y, RbT (RbB, c, z, d))
    | (RbB, a, x, RbT (RbR, RbT (RbR, b, y, c), z, d)) =>
        RbT (RbR, RbT (RbB, a, x, b), y, RbT (RbB, c, z, d))
    | (RbB, a, x, RbT (RbR, b, y, RbT (RbR, c, z, d))) =>
        RbT (RbR, RbT (RbB, a, x, b), y, RbT (RbB, c, z, d))
    | (c, a, x, b) => RbT (c, a, x, b)

  fun rbInsert cmp (x, s) =
    let
      fun ins RbE = RbT (RbR, RbE, x, RbE)
        | ins (RbT (c, l, y, r)) =
            (case cmp (x, y) of
               LESS => rbBalance (c, ins l, y, r)
             | GREATER => rbBalance (c, l, y, ins r)
             | EQUAL => RbT (c, l, y, r))
    in
      case ins s of
        RbT (_, l, y, r) => RbT (RbB, l, y, r)
      | RbE => RbE
    end

  fun ensureFiniteState (ctx : string, st : state_km) : state_km =
    let
      val p = #posKm st
      val v = #velKmS st
    in
      if Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p)
         andalso Real.isFinite (#x v) andalso Real.isFinite (#y v) andalso Real.isFinite (#z v)
      then st
      else formatErr (ctx, "non-finite state vector in binary ephemeris")
    end

  fun openSpk (lim : AstroLimits.t) (src : ByteSource.source) : spk_kernel =
    let
      val ctx = "AstroEphem.openSpk"
      val _ = AstroLimits.validate lim
      val fileSize = ByteSource.size src
      val _ =
        if fileSize < IntInf.fromInt 1024 then
          formatErr (ctx, "SPK file smaller than 1024-byte DAF file record")
        else ()
      val hdr = readSourceExact (ctx, src, IntInf.fromInt 0, 1024)
      val locidw = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (hdr, 0, SOME 8)))
      val _ =
        if String.isPrefix "DAF/SPK" locidw then ()
        else formatErr (ctx, "invalid DAF/SPK ID word: " ^ trimAsciiRight locidw)
      val locfmt = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (hdr, 88, SOME 8)))
      val ord =
        if locfmt = "LTL-IEEE" then Binary.LittleEndian
        else if locfmt = "BIG-IEEE" then Binary.BigEndian
        else if trimAsciiRight locfmt = "" then
          let
            val ndL = Int32.toInt (Binary.getI32LE (hdr, 8))
            val niL = Int32.toInt (Binary.getI32LE (hdr, 12))
            val ndB = Int32.toInt (Binary.getI32BE (hdr, 8))
            val niB = Int32.toInt (Binary.getI32BE (hdr, 12))
          in
            if ndL = 2 andalso niL = 6 then Binary.LittleEndian
            else if ndB = 2 andalso niB = 6 then Binary.BigEndian
            else formatErr (ctx, "cannot detect DAF endianness")
          end
        else unsupportedErr (ctx, "unsupported DAF binary format: " ^ trimAsciiRight locfmt)

      val nd = Int32.toInt (Binary.getI32 ord (hdr, 8))
      val ni = Int32.toInt (Binary.getI32 ord (hdr, 12))
      val _ =
        if nd = 2 andalso ni = 6 then ()
        else formatErr (ctx, "unexpected SPK ND/NI summary layout")
      val fward = Int32.toInt (Binary.getI32 ord (hdr, 76))
      val maxSegs = #maxSpkSegments lim
      val maxHopsInf = IntInf.+ (IntInf.fromInt maxSegs, IntInf.fromInt 16)

      fun walkRecords (recNo : int, hops : int, visited : int rb_tree, segAcc : spk_segment_rec list, segCount : int) =
        if recNo = 0 then Vector.fromList (List.rev segAcc)
        else if recNo < 2 orelse IntInf.fromInt hops > maxHopsInf then
          formatErr (ctx, "invalid or cyclic DAF summary record link")
        else if rbMember Int.compare (recNo, visited) then
          formatErr (ctx, "cycle detected in DAF summary record chain")
        else
          let
            val sumOff = IntInf.fromInt (recNo - 1) * IntInf.fromInt 1024
            val nameOff = IntInf.fromInt recNo * IntInf.fromInt 1024
            val _ =
              if nameOff + IntInf.fromInt 1024 > fileSize then
                formatErr (ctx, "DAF summary/name record exceeds file size")
              else ()
            val sumBytes = readSourceExact (ctx, src, sumOff, 1024)
            val nameBytes = readSourceExact (ctx, src, nameOff, 1024)
            val nextRec = exactIntFromReal (ctx, BinaryFloat.getF64 ord (sumBytes, 0))
            val nsum = exactIntFromReal (ctx, BinaryFloat.getF64 ord (sumBytes, 16))
            val _ =
              if nsum < 0 orelse nsum > 25 then
                formatErr (ctx, "invalid DAF summary count in record")
              else ()
            val _ =
              if nsum > maxSegs - segCount then
                limitErr (ctx, "SPK segment count exceeds maxSpkSegments")
              else ()
            val newSegCount = segCount + nsum

            fun readSegs (i, acc) =
              if i >= nsum then acc
              else
                let
                  val sOff = 24 + i * 40
                  val startEt = BinaryFloat.getF64 ord (sumBytes, sOff)
                  val stopEt = BinaryFloat.getF64 ord (sumBytes, sOff + 8)
                  val targetId = Int32.toInt (Binary.getI32 ord (sumBytes, sOff + 16))
                  val centerId = Int32.toInt (Binary.getI32 ord (sumBytes, sOff + 20))
                  val frameId = Int32.toInt (Binary.getI32 ord (sumBytes, sOff + 24))
                  val dataType = Int32.toInt (Binary.getI32 ord (sumBytes, sOff + 28))
                  val beginAddr = Int32.toInt (Binary.getI32 ord (sumBytes, sOff + 32))
                  val endAddr = Int32.toInt (Binary.getI32 ord (sumBytes, sOff + 36))
                  val _ =
                    if not (Real.isFinite startEt) orelse not (Real.isFinite stopEt) orelse startEt > stopEt then
                      formatErr (ctx, "invalid SPK segment epoch bounds")
                    else if beginAddr < 1 orelse beginAddr > endAddr then
                      formatErr (ctx, "invalid SPK segment DAF address bounds")
                    else if IntInf.fromInt endAddr * IntInf.fromInt 8 > fileSize then
                      outOfRangeErr (ctx, "SPK segment endAddr exceeds file size")
                    else ()
                  val desc = trimAsciiRight (Byte.bytesToString (
                    Word8VectorSlice.vector (Word8VectorSlice.slice (nameBytes, i * 40, SOME 40))))
                  val seg : spk_segment_rec = {
                    info = {
                      targetId = targetId,
                      centerId = centerId,
                      frameId = frameId,
                      dataType = dataType,
                      startEtSec = startEt,
                      stopEtSec = stopEt,
                      descriptor = desc
                    },
                    beginAddr = beginAddr,
                    endAddr = endAddr
                  }
                in
                  readSegs (i + 1, seg :: acc)
                end

            val segAcc' = readSegs (0, segAcc)
          in
            walkRecords (nextRec, hops + 1, rbInsert Int.compare (recNo, visited), segAcc', newSegCount)
          end

      val segments =
        if fward = 0 then Vector.fromList []
        else walkRecords (fward, 0, RbE, [], 0)
    in
      {
        src = src,
        order = ord,
        fileSize = fileSize,
        closed = ref false,
        segments = segments
      }
    end

  fun spkSegments (k : spk_kernel) : spk_segment_info list =
    Vector.foldr (fn (s, acc) => #info s :: acc) [] (#segments k)

  fun closeSpk (k : spk_kernel) : unit =
    if !(#closed k) then ()
    else (
      #closed k := true;
      ByteSource.close (#src k)
    )

  (* ---- SPK Segment Evaluators (Types 1, 2, 3, 5, 8, 9, 12, 13, 20, 21) ---- *)

  fun clampInt (lo : int, hi : int, x : int) : int =
    if x < lo then lo else if x > hi then hi else x

  fun evalChebPosVel (coeffs : real vector, off : int, ncoeff : int, tau : real, radiusSec : real) : real * real =
    let
      fun loop (k, tPrev, tCur, uPrev, uCur, pSum, vSum) =
        if k >= ncoeff then (pSum, vSum / radiusSec)
        else
          let
            val ck = Vector.sub (coeffs, off + k)
          in
            if k = 0 then
              loop (1, 0.0, 1.0, 0.0, 0.0, pSum + ck, vSum)
            else if k = 1 then
              loop (2, 1.0, tau, 0.0, 1.0, pSum + ck * tau, vSum + ck)
            else
              let
                val tNext = 2.0 * tau * tCur - tPrev
                val uNext = 2.0 * tCur + 2.0 * tau * uCur - uPrev
              in
                loop (k + 1, tCur, tNext, uCur, uNext, pSum + ck * tNext, vSum + ck * uNext)
              end
          end
    in
      loop (0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0)
    end

  fun evalChebValOnly (coeffs : real vector, off : int, ncoeff : int, tau : real) : real =
    let
      fun loop (k, tPrev, tCur, sum) =
        if k >= ncoeff then sum
        else
          let
            val ck = Vector.sub (coeffs, off + k)
          in
            if k = 0 then loop (1, 0.0, 1.0, sum + ck)
            else if k = 1 then loop (2, 1.0, tau, sum + ck * tau)
            else
              let val tNext = 2.0 * tau * tCur - tPrev
              in loop (k + 1, tCur, tNext, sum + ck * tNext) end
          end
    in
      loop (0, 0.0, 1.0, 0.0)
    end

  fun evalChebIntegralFromMid (coeffs : real vector, off : int, ncoeff : int, tau : real) : real =
    let
      val m = ncoeff + 1
      val tTau = Array.array (m, 0.0)
      val tZero = Array.array (m, 0.0)
      fun fill (arr, x) =
        let
          val _ = if m > 0 then Array.update (arr, 0, 1.0) else ()
          val _ = if m > 1 then Array.update (arr, 1, x) else ()
          fun go k =
            if k >= m then ()
            else (
              Array.update (arr, k, 2.0 * x * Array.sub (arr, k - 1) - Array.sub (arr, k - 2));
              go (k + 1)
            )
        in
          go 2
        end
      val _ = fill (tTau, tau)
      val _ = fill (tZero, 0.0)
      fun sumK (k, acc) =
        if k >= ncoeff then acc
        else
          let
            val ck = Vector.sub (coeffs, off + k)
            val term =
              if k = 0 then tau
              else if k = 1 then 0.25 * (Array.sub (tTau, 2) - Array.sub (tZero, 2))
              else
                0.5 * (
                  (Array.sub (tTau, k + 1) - Array.sub (tZero, k + 1)) / Real.fromInt (k + 1) -
                  (Array.sub (tTau, k - 1) - Array.sub (tZero, k - 1)) / Real.fromInt (k - 1)
                )
          in
            sumK (k + 1, acc + ck * term)
          end
    in
      sumK (0, 0.0)
    end

  fun stumpffCS (z : real) : real * real =
    if z > 1.0e~6 then
      let
        val sz = Math.sqrt z
      in
        ((1.0 - Math.cos sz) / z, (sz - Math.sin sz) / (z * sz))
      end
    else if z < ~1.0e~6 then
      let
        val nz = ~z
        val sz = Real.min (Math.sqrt nz, 700.0)
      in
        ((Math.cosh sz - 1.0) / (sz * sz), (Math.sinh sz - sz) / (sz * sz * sz))
      end
    else
      (
        0.5 - z * (1.0 / 24.0 - z * (1.0 / 720.0 - z / 40320.0)),
        1.0 / 6.0 - z * (1.0 / 120.0 - z * (1.0 / 5040.0 - z / 362880.0))
      )

  fun propagateTwoBodyKm (ctx : string, mu : real, st0 as {posKm = r0, velKmS = v0} : state_km, dtSec0 : real) : state_km =
    let
      val _ = ensureFiniteState (ctx, st0)
      val _ =
        if not (Real.isFinite mu) orelse mu <= 0.0 orelse not (Real.isFinite dtSec0) then
          formatErr (ctx, "invalid two-body propagation parameters in SPK Type 5")
        else ()
    in
      if Real.== (dtSec0, 0.0) then st0
      else
        let
          val r0Mag = AstroConst.vecNorm r0
          val _ =
            if not (Real.isFinite r0Mag) orelse r0Mag <= 0.0 then
              formatErr (ctx, "degenerate position vector in SPK Type 5")
            else ()
          val v0Sq = AstroConst.vecDot (v0, v0)
          val vr0 = AstroConst.vecDot (r0, v0) / r0Mag
          val alpha = 2.0 / r0Mag - v0Sq / mu
          val sqrtMu = Math.sqrt mu
          val dtSec =
            if alpha > 1.0e~12 then
              let
                val period = twoPi / (sqrtMu * alpha * Math.sqrt alpha)
              in
                if Real.isFinite period andalso period > 0.0 andalso Real.abs dtSec0 > 0.5 * period then
                  let
                    val q = Real.realRound (dtSec0 / period)
                  in
                    if Real.isFinite q then dtSec0 - q * period else dtSec0
                  end
                else dtSec0
              end
            else dtSec0
          val chiInit =
            if alpha > 1.0e~9 then sqrtMu * alpha * dtSec
            else
              let
                val raw = sqrtMu * dtSec / r0Mag
              in
                if Real.abs raw > 10.0 then (if dtSec >= 0.0 then 10.0 else ~10.0) else raw
              end
          fun solve (iter, chi) =
            if iter >= 50 then chi
            else
              let
                val chi2 = chi * chi
                val z = alpha * chi2
                val (c, s) = stumpffCS z
                val rvr = r0Mag * vr0 / sqrtMu
                val oneMinusAR = 1.0 - alpha * r0Mag
                val fv = rvr * chi2 * c + oneMinusAR * chi2 * chi * s + r0Mag * chi - sqrtMu * dtSec
                val fp = rvr * chi * (1.0 - z * s) + oneMinusAR * chi2 * c + r0Mag
                val fpp = rvr * (1.0 - z * c) + oneMinusAR * chi * (1.0 - z * s)
                val disc = Math.sqrt (Real.max (0.0, 16.0 * fp * fp - 20.0 * fv * fpp))
                val denom = if fp >= 0.0 then fp + disc else fp - disc
              in
                if not (Real.isFinite fv) orelse not (Real.isFinite denom) then
                  formatErr (ctx, "two-body propagation diverged in SPK Type 5")
                else if Real.abs fv <= 1.0e~14 * Real.max (1.0, r0Mag) orelse Real.== (denom, 0.0) then chi
                else
                  let
                    val dChi = ~5.0 * fv / denom
                    val chiNext = chi + dChi
                  in
                    if Real.abs dChi <= 1.0e~13 * Real.max (1.0, Real.abs chiNext) then chiNext
                    else solve (iter + 1, chiNext)
                  end
              end
          val chi = solve (0, chiInit)
          val chi2 = chi * chi
          val z = alpha * chi2
          val (c, s) = stumpffCS z
          val f = 1.0 - (chi2 / r0Mag) * c
          val g = dtSec - (chi2 * chi / sqrtMu) * s
          val r = AstroConst.vecAdd (AstroConst.vecScale (f, r0), AstroConst.vecScale (g, v0))
          val rMag = AstroConst.vecNorm r
          val _ =
            if not (Real.isFinite rMag) orelse rMag <= 0.0 then
              formatErr (ctx, "degenerate propagated radius in SPK Type 5")
            else ()
          val fdot = (sqrtMu / (rMag * r0Mag)) * chi * (z * s - 1.0)
          val gdot = 1.0 - (chi2 / rMag) * c
          val v = AstroConst.vecAdd (AstroConst.vecScale (fdot, r0), AstroConst.vecScale (gdot, v0))
        in
          ensureFiniteState (ctx, {posKm = r, velKmS = v})
        end
    end

  fun binarySearchFirstGe (ctx, src, ord, fileSize, epochBaseAddr : int, n : int, et : real) : int =
    if n <= 1 then 0
    else
      let
        fun search (lo, hi) =
          if lo >= hi then lo
          else
            let
              val mid = lo + (hi - lo) div 2
              val eMid = readDafDouble1 (ctx, src, ord, fileSize, epochBaseAddr + mid)
            in
              if eMid >= et then search (lo, mid)
              else search (mid + 1, hi)
            end
        val idx = search (0, n - 1)
      in
        clampInt (0, n - 1, idx)
      end

  fun evalMdaRecord (ctx : string, mdaVec : real vector, dlSize : int, et : real) : state_km =
    let
      val tl = Vector.sub (mdaVec, 0)
      val delta = et - tl
      val _ =
        if not (Real.isFinite tl) orelse not (Real.isFinite delta) then
          formatErr (ctx, "non-finite epoch in SPK Type 1/21 record")
        else ()
      val kqmax1 = exactIntFromReal (ctx, Vector.sub (mdaVec, 4 * dlSize + 7))
      val _ =
        if kqmax1 < 1 orelse kqmax1 > dlSize + 1 then
          formatErr (ctx, "invalid KQMAX1 in SPK Type 1/21 record")
        else ()
      val kq0 = exactIntFromReal (ctx, Vector.sub (mdaVec, 4 * dlSize + 8))
      val kq1 = exactIntFromReal (ctx, Vector.sub (mdaVec, 4 * dlSize + 9))
      val kq2 = exactIntFromReal (ctx, Vector.sub (mdaVec, 4 * dlSize + 10))
      fun checkKq kq =
        if kq < 0 orelse kq > dlSize orelse kq >= kqmax1 then
          formatErr (ctx, "invalid KQ in SPK Type 1/21 record")
        else ()
      val _ = (checkKq kq0; checkKq kq1; checkKq kq2)
      fun axisKq i = case i of 0 => kq0 | 1 => kq1 | _ => kq2
      val mq2 = kqmax1 - 2
      val fc = Array.array (dlSize + 2, 0.0)
      val wc = Array.array (dlSize + 2, 0.0)
      val w = Array.array (dlSize + 2, 0.0)
      val _ = Array.update (fc, 1, 1.0)
      fun initFcWc (j, tp) =
        if j > mq2 then ()
        else
          let
            val gj = Vector.sub (mdaVec, j)
            val _ =
              if not (Real.isFinite gj) orelse Real.== (gj, 0.0) then
                formatErr (ctx, "invalid or zero stepsize in SPK Type 1/21")
              else ()
          in
            Array.update (fc, j + 1, tp / gj);
            Array.update (wc, j, delta / gj);
            initFcWc (j + 1, delta + gj)
          end
      val _ = initFcWc (1, delta)
      fun initW j =
        if j > kqmax1 then ()
        else (Array.update (w, j, 1.0 / Real.fromInt j); initW (j + 1))
      val _ = initW 1

      fun loopKs (ks, jx) =
        if ks < 2 then (ks, jx)
        else
          let
            val ks1 = ks - 1
            val jx' = jx + 1
            fun inner j =
              if j > jx' then ()
              else (
                Array.update (w, j + ks,
                  Array.sub (fc, j + 1) * Array.sub (w, j + ks1) - Array.sub (wc, j) * Array.sub (w, j + ks));
                inner (j + 1)
              )
            val _ = inner 1
          in
            loopKs (ks1, jx')
          end
      val (ksPos, jxFinal) = loopKs (kqmax1 - 1, 0)

      fun evalPosComp i =
        let
          val refPos = Vector.sub (mdaVec, dlSize + 1 + 2 * i)
          val refVel = Vector.sub (mdaVec, dlSize + 2 + 2 * i)
          val kq = axisKq i
          val dtBase = dlSize + 7 + i * dlSize
          fun sumDt (j, acc) =
            if j < 1 then acc
            else sumDt (j - 1, acc + Vector.sub (mdaVec, dtBase + j - 1) * Array.sub (w, j + ksPos))
        in
          refPos + delta * (refVel + delta * sumDt (kq, 0.0))
        end

      val px = evalPosComp 0
      val py = evalPosComp 1
      val pz = evalPosComp 2

      val _ =
        let
          val ks1 = ksPos - 1
          fun inner j =
            if j > jxFinal then ()
            else (
              Array.update (w, j + ksPos,
                Array.sub (fc, j + 1) * Array.sub (w, j + ks1) - Array.sub (wc, j) * Array.sub (w, j + ksPos));
              inner (j + 1)
            )
        in
          inner 1
        end
      val ksVel = ksPos - 1

      fun evalVelComp i =
        let
          val refVel = Vector.sub (mdaVec, dlSize + 2 + 2 * i)
          val kq = axisKq i
          val dtBase = dlSize + 7 + i * dlSize
          fun sumDt (j, acc) =
            if j < 1 then acc
            else sumDt (j - 1, acc + Vector.sub (mdaVec, dtBase + j - 1) * Array.sub (w, j + ksVel))
        in
          refVel + delta * sumDt (kq, 0.0)
        end
    in
      ensureFiniteState (ctx, {
        posKm = AstroConst.vec3 (px, py, pz),
        velKmS = AstroConst.vec3 (evalVelComp 0, evalVelComp 1, evalVelComp 2)
      })
    end

  fun lagrangeInterp (ts : real vector, ys : real vector, t : real) : real =
    let
      val ctx = "AstroEphem.lagrangeInterp"
      val _ = if not (Real.isFinite t) then formatErr (ctx, "non-finite epoch") else ()
      val n = Vector.length ts
      fun outer (i, acc) =
        if i >= n then acc
        else
          let
            val ti = Vector.sub (ts, i)
            val yi = Vector.sub (ys, i)
            val _ =
              if not (Real.isFinite ti) orelse not (Real.isFinite yi) then
                formatErr (ctx, "non-finite table value in SPK Lagrange segment")
              else ()
            fun prod (j, p) =
              if j >= n then p
              else if i = j then prod (j + 1, p)
              else
                let
                  val tj = Vector.sub (ts, j)
                  val denom = ti - tj
                  val _ =
                    if not (Real.isFinite tj) orelse not (Real.isFinite denom)
                       orelse Real.== (ti, tj) orelse Real.== (denom, 0.0)
                    then formatErr (ctx, "duplicate or non-finite timestamps in SPK Lagrange segment")
                    else ()
                in
                  prod (j + 1, p * ((t - tj) / denom))
                end
          in
            outer (i + 1, acc + yi * prod (0, 1.0))
          end
      val res = outer (0, 0.0)
      val _ =
        if not (Real.isFinite res) then
          formatErr (ctx, "non-finite interpolation result in SPK Lagrange segment")
        else ()
    in
      res
    end

  fun hermiteInterp (ts : real vector, ys : real vector, dys : real vector, t : real) : real * real =
    let
      val ctx = "AstroEphem.hermiteInterp"
      val _ = if not (Real.isFinite t) then formatErr (ctx, "non-finite epoch") else ()
      val w = Vector.length ts
      val m = 2 * w
      val z = Array.array (m, 0.0)
      val c = Array.array (m, 0.0)
      fun init i =
        if i >= w then ()
        else
          let
            val ti = Vector.sub (ts, i)
            val yi = Vector.sub (ys, i)
            val dyi = Vector.sub (dys, i)
            val _ =
              if not (Real.isFinite ti) orelse not (Real.isFinite yi) orelse not (Real.isFinite dyi) then
                formatErr (ctx, "non-finite table value in SPK Hermite segment")
              else ()
          in
            Array.update (z, 2 * i, ti);
            Array.update (z, 2 * i + 1, ti);
            Array.update (c, 2 * i, yi);
            Array.update (c, 2 * i + 1, yi);
            init (i + 1)
          end
      val _ = init 0
      fun pass1 k =
        if k <= 0 then ()
        else (
          if k mod 2 = 1 then Array.update (c, k, Vector.sub (dys, k div 2))
          else
            let
              val denom = Array.sub (z, k) - Array.sub (z, k - 1)
              val _ =
                if not (Real.isFinite denom) orelse Real.== (denom, 0.0) then
                  formatErr (ctx, "duplicate or non-finite timestamps in SPK Hermite segment")
                else ()
            in
              Array.update (c, k, (Array.sub (c, k) - Array.sub (c, k - 1)) / denom)
            end;
          pass1 (k - 1)
        )
      val _ = pass1 (m - 1)
      fun passJ j =
        if j >= m then ()
        else
          let
            fun inner k =
              if k < j then ()
              else
                let
                  val denom = Array.sub (z, k) - Array.sub (z, k - j)
                  val _ =
                    if not (Real.isFinite denom) orelse Real.== (denom, 0.0) then
                      formatErr (ctx, "duplicate or non-finite timestamps in SPK Hermite segment")
                    else ()
                in
                  Array.update (c, k, (Array.sub (c, k) - Array.sub (c, k - 1)) / denom);
                  inner (k - 1)
                end
          in
            inner (m - 1);
            passJ (j + 1)
          end
      val _ = passJ 2
      fun horner (k, v, dv) =
        if k < 0 then (v, dv)
        else
          let val dt = t - Array.sub (z, k)
          in horner (k - 1, v * dt + Array.sub (c, k), dv * dt + v) end
      val (v, dv) = horner (m - 2, Array.sub (c, m - 1), 0.0)
      val _ =
        if not (Real.isFinite v) orelse not (Real.isFinite dv) then
          formatErr (ctx, "non-finite interpolation result in SPK Hermite segment")
        else ()
    in
      (v, dv)
    end

  fun safeFloorClamp (ctx : string, u : real, lo : int, hi : int) : int =
    if not (Real.isFinite u) then formatErr (ctx, "non-finite interpolation index")
    else if u <= Real.fromInt lo then lo
    else if u >= Real.fromInt hi then hi
    else clampInt (lo, hi, Real.floor u)

  fun safeRoundClamp (ctx : string, u : real, lo : int, hi : int) : int =
    if not (Real.isFinite u) then formatErr (ctx, "non-finite interpolation index")
    else if u <= Real.fromInt lo then lo
    else if u >= Real.fromInt hi then hi
    else clampInt (lo, hi, Real.floor (Real.realRound u))

  fun centeredWindowStart (ctx : string, u : real, w : int, n : int) : int =
    if w mod 2 = 0 then
      let val iLo = safeFloorClamp (ctx, u, 0, n - 1)
      in clampInt (0, n - w, iLo - (w div 2) + 1) end
    else
      let val iMid = safeRoundClamp (ctx, u, 0, n - 1)
      in clampInt (0, n - w, iMid - (w div 2)) end

  fun evalSpkSegment (k : spk_kernel, seg : spk_segment_rec, et : real) : state_km =
    let
      val ctx = "AstroEphem.evalSpkSegment"
      val src = #src k
      val ord = #order k
      val fs = #fileSize k
      val bAddr = #beginAddr seg
      val eAddr = #endAddr seg
      val segLenInf = IntInf.+ (IntInf.- (IntInf.fromInt eAddr, IntInf.fromInt bAddr), IntInf.fromInt 1)
      val dtype = #dataType (#info seg)
      fun readAt (addr, cnt) = readDafDoubles (ctx, src, ord, fs, addr, cnt)
      fun requireMinLen (minL : int) =
        if IntInf.< (segLenInf, IntInf.fromInt minL) then
          formatErr (ctx, "SPK segment too short for type " ^ Int.toString dtype)
        else ()
      fun validDirCount (ndir : IntInf.int, n : int) : bool =
        let
          val nInf = IntInf.fromInt n
          val d1 = IntInf.div (IntInf.- (nInf, IntInf.fromInt 1), IntInf.fromInt 100)
          val d2 = IntInf.div (nInf, IntInf.fromInt 100)
        in
          ndir = d1 orelse ndir = d2
        end
    in
      case dtype of
        1 =>
          let
            val _ = requireMinLen 73
            val n = exactIntFromReal (ctx, readDafDouble1 (ctx, src, ord, fs, eAddr))
            val _ =
              if n < 1 orelse IntInf.> (IntInf.fromInt n, segLenInf) then
                formatErr (ctx, "corrupt SPK Type 1 segment directory")
              else ()
            val nInf = IntInf.fromInt n
            val ndir = IntInf.- (segLenInf, IntInf.+ (IntInf.* (IntInf.fromInt 72, nInf), IntInf.fromInt 1))
            val _ =
              if not (validDirCount (ndir, n)) then
                formatErr (ctx, "corrupt SPK Type 1 segment directory")
              else ()
            val idx = binarySearchFirstGe (ctx, src, ord, fs, bAddr + 71 * n, n, et)
            val recVec = readAt (bAddr + 71 * idx, 71)
          in
            evalMdaRecord (ctx, recVec, 15, et)
          end
      | 21 =>
          let
            val _ = requireMinLen 18
            val tail = readAt (eAddr - 1, 2)
            val dlSize = exactIntFromReal (ctx, Vector.sub (tail, 0))
            val n = exactIntFromReal (ctx, Vector.sub (tail, 1))
            val _ =
              if dlSize < 1 orelse dlSize > 100 orelse n < 1 orelse IntInf.> (IntInf.fromInt n, segLenInf) then
                formatErr (ctx, "corrupt SPK Type 21 segment directory")
              else ()
            val recSiz = 4 * dlSize + 11
            val nInf = IntInf.fromInt n
            val ndir = IntInf.- (segLenInf, IntInf.+ (IntInf.* (nInf, IntInf.fromInt (recSiz + 1)), IntInf.fromInt 2))
            val _ =
              if not (validDirCount (ndir, n)) then
                formatErr (ctx, "corrupt SPK Type 21 segment directory")
              else ()
            val idx = binarySearchFirstGe (ctx, src, ord, fs, bAddr + n * recSiz, n, et)
            val recVec = readAt (bAddr + recSiz * idx, recSiz)
          in
            evalMdaRecord (ctx, recVec, dlSize, et)
          end
      | 2 =>
          let
            val _ = requireMinLen 9
            val tail = readAt (eAddr - 3, 4)
            val initEt = Vector.sub (tail, 0)
            val intLen = Vector.sub (tail, 1)
            val rsize = exactIntFromReal (ctx, Vector.sub (tail, 2))
            val n = exactIntFromReal (ctx, Vector.sub (tail, 3))
            val _ =
              if not (Real.isFinite initEt) orelse not (Real.isFinite intLen) orelse intLen <= 0.0
                 orelse rsize < 5 orelse rsize > 2 + 3 * 256 orelse (rsize - 2) mod 3 <> 0
                 orelse n < 1 orelse IntInf.> (IntInf.fromInt n, segLenInf)
                 orelse IntInf.+ (IntInf.* (IntInf.fromInt n, IntInf.fromInt rsize), IntInf.fromInt 4) <> segLenInf
              then formatErr (ctx, "corrupt SPK Type 2 segment directory")
              else ()
            val ncoeff = (rsize - 2) div 3
            val idx = safeFloorClamp (ctx, (et - initEt) / intLen, 0, n - 1)
            val recVec = readAt (bAddr + idx * rsize, rsize)
            val mid = Vector.sub (recVec, 0)
            val radius = Vector.sub (recVec, 1)
            val _ =
              if not (Real.isFinite mid) orelse not (Real.isFinite radius) orelse radius <= 0.0 then
                formatErr (ctx, "non-positive or non-finite radius in SPK Type 2")
              else ()
            val tau = (et - mid) / radius
            val _ = if Real.isFinite tau then () else formatErr (ctx, "non-finite Chebyshev tau in SPK Type 2")
            val (px, vx) = evalChebPosVel (recVec, 2, ncoeff, tau, radius)
            val (py, vy) = evalChebPosVel (recVec, 2 + ncoeff, ncoeff, tau, radius)
            val (pz, vz) = evalChebPosVel (recVec, 2 + 2 * ncoeff, ncoeff, tau, radius)
          in
            ensureFiniteState (ctx, {posKm = AstroConst.vec3 (px, py, pz), velKmS = AstroConst.vec3 (vx, vy, vz)})
          end
      | 3 =>
          let
            val _ = requireMinLen 12
            val tail = readAt (eAddr - 3, 4)
            val initEt = Vector.sub (tail, 0)
            val intLen = Vector.sub (tail, 1)
            val rsize = exactIntFromReal (ctx, Vector.sub (tail, 2))
            val n = exactIntFromReal (ctx, Vector.sub (tail, 3))
            val _ =
              if not (Real.isFinite initEt) orelse not (Real.isFinite intLen) orelse intLen <= 0.0
                 orelse rsize < 8 orelse rsize > 2 + 6 * 256 orelse (rsize - 2) mod 6 <> 0
                 orelse n < 1 orelse IntInf.> (IntInf.fromInt n, segLenInf)
                 orelse IntInf.+ (IntInf.* (IntInf.fromInt n, IntInf.fromInt rsize), IntInf.fromInt 4) <> segLenInf
              then formatErr (ctx, "corrupt SPK Type 3 segment directory")
              else ()
            val ncoeff = (rsize - 2) div 6
            val idx = safeFloorClamp (ctx, (et - initEt) / intLen, 0, n - 1)
            val recVec = readAt (bAddr + idx * rsize, rsize)
            val mid = Vector.sub (recVec, 0)
            val radius = Vector.sub (recVec, 1)
            val _ =
              if not (Real.isFinite mid) orelse not (Real.isFinite radius) orelse radius <= 0.0 then
                formatErr (ctx, "non-positive or non-finite radius in SPK Type 3")
              else ()
            val tau = (et - mid) / radius
            val _ = if Real.isFinite tau then () else formatErr (ctx, "non-finite Chebyshev tau in SPK Type 3")
          in
            ensureFiniteState (ctx, {
              posKm = AstroConst.vec3 (
                evalChebValOnly (recVec, 2, ncoeff, tau),
                evalChebValOnly (recVec, 2 + ncoeff, ncoeff, tau),
                evalChebValOnly (recVec, 2 + 2 * ncoeff, ncoeff, tau)
              ),
              velKmS = AstroConst.vec3 (
                evalChebValOnly (recVec, 2 + 3 * ncoeff, ncoeff, tau),
                evalChebValOnly (recVec, 2 + 4 * ncoeff, ncoeff, tau),
                evalChebValOnly (recVec, 2 + 5 * ncoeff, ncoeff, tau)
              )
            })
          end
      | 5 =>
          let
            val _ = requireMinLen 9
            val tail = readAt (eAddr - 1, 2)
            val gm = Vector.sub (tail, 0)
            val n = exactIntFromReal (ctx, Vector.sub (tail, 1))
            val _ =
              if not (Real.isFinite gm) orelse gm <= 0.0 orelse n < 1 orelse IntInf.> (IntInf.fromInt n, segLenInf) then
                formatErr (ctx, "corrupt SPK Type 5 segment directory")
              else ()
            val ndir = IntInf.- (segLenInf, IntInf.+ (IntInf.* (IntInf.fromInt 7, IntInf.fromInt n), IntInf.fromInt 2))
            val _ =
              if not (validDirCount (ndir, n)) then
                formatErr (ctx, "corrupt SPK Type 5 segment directory")
              else ()
            fun readState idx =
              let val v = readAt (bAddr + 6 * idx, 6) in
                {
                  posKm = AstroConst.vec3 (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2)),
                  velKmS = AstroConst.vec3 (Vector.sub (v, 3), Vector.sub (v, 4), Vector.sub (v, 5))
                }
              end
            val epAddr = bAddr + 6 * n
            val idx = binarySearchFirstGe (ctx, src, ord, fs, epAddr, n, et)
            val eIdx = readDafDouble1 (ctx, src, ord, fs, epAddr + idx)
            val _ =
              if Real.isFinite eIdx then ()
              else formatErr (ctx, "non-finite epoch in SPK Type 5 segment")
          in
            if n = 1 then
              propagateTwoBodyKm (ctx, gm, readState 0, et - eIdx)
            else if idx = 0 andalso et <= eIdx then
              propagateTwoBodyKm (ctx, gm, readState 0, et - eIdx)
            else if idx = n - 1 andalso et >= eIdx then
              propagateTwoBodyKm (ctx, gm, readState (n - 1), et - eIdx)
            else
              let
                val i0 =
                  if et < eIdx andalso idx > 0 then idx - 1
                  else if idx >= n - 1 then n - 2
                  else idx
                val i1 = i0 + 1
                val t0 = readDafDouble1 (ctx, src, ord, fs, epAddr + i0)
                val t1 = readDafDouble1 (ctx, src, ord, fs, epAddr + i1)
                val _ =
                  if Real.isFinite t0 andalso Real.isFinite t1 then ()
                  else formatErr (ctx, "non-finite epoch bracket in SPK Type 5 segment")
                val s0 = propagateTwoBodyKm (ctx, gm, readState i0, et - t0)
                val s1 = propagateTwoBodyKm (ctx, gm, readState i1, et - t1)
                val span = t1 - t0
              in
                if span <= 0.0 then s0
                else
                  let
                    val u = (et - t0) / span
                    val w = 0.5 + 0.5 * Math.cos (pi * u)
                    val dw = ~0.5 * (pi / span) * Math.sin (pi * u)
                    val pDiff = AstroConst.vecSub (#posKm s0, #posKm s1)
                  in
                    ensureFiniteState (ctx, {
                      posKm = AstroConst.vecAdd (AstroConst.vecScale (w, #posKm s0), AstroConst.vecScale (1.0 - w, #posKm s1)),
                      velKmS = AstroConst.vecAdd (
                        AstroConst.vecAdd (AstroConst.vecScale (w, #velKmS s0), AstroConst.vecScale (1.0 - w, #velKmS s1)),
                        AstroConst.vecScale (dw, pDiff))
                    })
                  end
              end
          end
      | 8 =>
          let
            val _ = requireMinLen 10
            val tail = readAt (eAddr - 3, 4)
            val startEt = Vector.sub (tail, 0)
            val stepEt = Vector.sub (tail, 1)
            val deg = exactIntFromReal (ctx, Vector.sub (tail, 2))
            val n = exactIntFromReal (ctx, Vector.sub (tail, 3))
            val _ =
              if not (Real.isFinite startEt) orelse not (Real.isFinite stepEt) orelse stepEt <= 0.0
                 orelse deg < 0 orelse deg > 63 orelse n < deg + 1 orelse IntInf.> (IntInf.fromInt n, segLenInf)
                 orelse IntInf.+ (IntInf.* (IntInf.fromInt 6, IntInf.fromInt n), IntInf.fromInt 4) <> segLenInf
              then formatErr (ctx, "corrupt SPK Type 8 segment directory")
              else ()
            val w = deg + 1
            val first = centeredWindowStart (ctx, (et - startEt) / stepEt, w, n)
            val stVec = readAt (bAddr + 6 * first, 6 * w)
            val ts = Vector.tabulate (w, fn i => startEt + Real.fromInt (first + i) * stepEt)
            fun comp c =
              let val ys = Vector.tabulate (w, fn i => Vector.sub (stVec, 6 * i + c))
              in lagrangeInterp (ts, ys, et) end
          in
            {
              posKm = AstroConst.vec3 (comp 0, comp 1, comp 2),
              velKmS = AstroConst.vec3 (comp 3, comp 4, comp 5)
            }
          end
      | 9 =>
          let
            val _ = requireMinLen 9
            val tail = readAt (eAddr - 1, 2)
            val deg = exactIntFromReal (ctx, Vector.sub (tail, 0))
            val n = exactIntFromReal (ctx, Vector.sub (tail, 1))
            val _ =
              if deg < 0 orelse deg > 63 orelse n < deg + 1 orelse IntInf.> (IntInf.fromInt n, segLenInf) then
                formatErr (ctx, "corrupt SPK Type 9 segment directory")
              else ()
            val w = deg + 1
            val ndir = IntInf.- (segLenInf, IntInf.+ (IntInf.* (IntInf.fromInt 7, IntInf.fromInt n), IntInf.fromInt 2))
            val _ =
              if not (validDirCount (ndir, n)) then
                formatErr (ctx, "corrupt SPK Type 9 segment directory")
              else ()
            val epAddr = bAddr + 6 * n
            val idx = binarySearchFirstGe (ctx, src, ord, fs, epAddr, n, et)
            val first = clampInt (0, n - w, idx - (w div 2))
            val ts = readAt (epAddr + first, w)
            val stVec = readAt (bAddr + 6 * first, 6 * w)
            fun comp c =
              let val ys = Vector.tabulate (w, fn i => Vector.sub (stVec, 6 * i + c))
              in lagrangeInterp (ts, ys, et) end
          in
            {
              posKm = AstroConst.vec3 (comp 0, comp 1, comp 2),
              velKmS = AstroConst.vec3 (comp 3, comp 4, comp 5)
            }
          end
      | 12 =>
          let
            val _ = requireMinLen 10
            val tail = readAt (eAddr - 3, 4)
            val startEt = Vector.sub (tail, 0)
            val stepEt = Vector.sub (tail, 1)
            val deg = exactIntFromReal (ctx, Vector.sub (tail, 2))
            val n = exactIntFromReal (ctx, Vector.sub (tail, 3))
            val _ =
              if not (Real.isFinite startEt) orelse not (Real.isFinite stepEt) orelse stepEt <= 0.0
                 orelse deg < 1 orelse deg > 63 orelse (deg + 1) mod 2 <> 0
                 orelse n < (deg + 1) div 2 orelse IntInf.> (IntInf.fromInt n, segLenInf)
                 orelse IntInf.+ (IntInf.* (IntInf.fromInt 6, IntInf.fromInt n), IntInf.fromInt 4) <> segLenInf
              then formatErr (ctx, "corrupt SPK Type 12 segment directory")
              else ()
            val w = (deg + 1) div 2
            val first = centeredWindowStart (ctx, (et - startEt) / stepEt, w, n)
            val stVec = readAt (bAddr + 6 * first, 6 * w)
            val ts = Vector.tabulate (w, fn i => startEt + Real.fromInt (first + i) * stepEt)
            fun comp c =
              let
                val ys = Vector.tabulate (w, fn i => Vector.sub (stVec, 6 * i + c))
                val dys = Vector.tabulate (w, fn i => Vector.sub (stVec, 6 * i + 3 + c))
              in
                hermiteInterp (ts, ys, dys, et)
              end
            val (px, vx) = comp 0
            val (py, vy) = comp 1
            val (pz, vz) = comp 2
          in
            {posKm = AstroConst.vec3 (px, py, pz), velKmS = AstroConst.vec3 (vx, vy, vz)}
          end
      | 13 =>
          let
            val _ = requireMinLen 9
            val tail = readAt (eAddr - 1, 2)
            val deg = exactIntFromReal (ctx, Vector.sub (tail, 0))
            val n = exactIntFromReal (ctx, Vector.sub (tail, 1))
            val _ =
              if deg < 1 orelse deg > 63 orelse (deg + 1) mod 2 <> 0
                 orelse n < (deg + 1) div 2 orelse IntInf.> (IntInf.fromInt n, segLenInf)
              then formatErr (ctx, "corrupt SPK Type 13 segment directory")
              else ()
            val w = (deg + 1) div 2
            val ndir = IntInf.- (segLenInf, IntInf.+ (IntInf.* (IntInf.fromInt 7, IntInf.fromInt n), IntInf.fromInt 2))
            val _ =
              if not (validDirCount (ndir, n)) then
                formatErr (ctx, "corrupt SPK Type 13 segment directory")
              else ()
            val epAddr = bAddr + 6 * n
            val idx = binarySearchFirstGe (ctx, src, ord, fs, epAddr, n, et)
            val first = clampInt (0, n - w, idx - (w div 2))
            val ts = readAt (epAddr + first, w)
            val stVec = readAt (bAddr + 6 * first, 6 * w)
            fun comp c =
              let
                val ys = Vector.tabulate (w, fn i => Vector.sub (stVec, 6 * i + c))
                val dys = Vector.tabulate (w, fn i => Vector.sub (stVec, 6 * i + 3 + c))
              in
                hermiteInterp (ts, ys, dys, et)
              end
            val (px, vx) = comp 0
            val (py, vy) = comp 1
            val (pz, vz) = comp 2
          in
            {posKm = AstroConst.vec3 (px, py, pz), velKmS = AstroConst.vec3 (vx, vy, vz)}
          end
      | 20 =>
          let
            val _ = requireMinLen 13
            val tail = readAt (eAddr - 6, 7)
            val dscale = Vector.sub (tail, 0)
            val tscale = Vector.sub (tail, 1)
            val initJd = Vector.sub (tail, 2)
            val initFr = Vector.sub (tail, 3)
            val intLen = Vector.sub (tail, 4)
            val rsize = exactIntFromReal (ctx, Vector.sub (tail, 5))
            val n = exactIntFromReal (ctx, Vector.sub (tail, 6))
            val _ =
              if not (Real.isFinite dscale) orelse not (Real.isFinite tscale)
                 orelse not (Real.isFinite initJd) orelse not (Real.isFinite initFr)
                 orelse not (Real.isFinite intLen)
                 orelse dscale <= 0.0 orelse tscale <= 0.0 orelse intLen <= 0.0
                 orelse rsize < 6 orelse rsize > 3 * 257 orelse rsize mod 3 <> 0
                 orelse n < 1 orelse IntInf.> (IntInf.fromInt n, segLenInf)
                 orelse IntInf.+ (IntInf.* (IntInf.fromInt n, IntInf.fromInt rsize), IntInf.fromInt 7) <> segLenInf
              then formatErr (ctx, "corrupt SPK Type 20 segment directory")
              else ()
            val ncoeff = (rsize div 3) - 1
            val etDays = (dj00 - initJd) + (et / daySec - initFr)
            val idx = safeFloorClamp (ctx, etDays / intLen, 0, n - 1)
            val midDays = (Real.fromInt idx + 0.5) * intLen
            val halfSpanDays = 0.5 * intLen
            val tau = (etDays - midDays) / halfSpanDays
            val _ = if Real.isFinite tau then () else formatErr (ctx, "non-finite Chebyshev tau in SPK Type 20")
            val halfSpanTu = (halfSpanDays * daySec) / tscale
            val velScale = dscale / tscale
            val recVec = readAt (bAddr + idx * rsize, rsize)
            val stride = ncoeff + 1
            fun comp i =
              let
                val off = i * stride
                val vUnit = evalChebValOnly (recVec, off, ncoeff, tau)
                val pMid = Vector.sub (recVec, off + ncoeff)
                val pUnit = pMid + halfSpanTu * evalChebIntegralFromMid (recVec, off, ncoeff, tau)
              in
                (pUnit * dscale, vUnit * velScale)
              end
            val (px, vx) = comp 0
            val (py, vy) = comp 1
            val (pz, vz) = comp 2
          in
            ensureFiniteState (ctx, {posKm = AstroConst.vec3 (px, py, pz), velKmS = AstroConst.vec3 (vx, vy, vz)})
          end
      | _ => unsupportedErr (ctx, "unsupported SPK data type " ^ Int.toString dtype)
    end

  (* ---- JPL DE Binary Ephemeris O(1)-Memory Reader ---- *)

  fun openJplDe (lim : AstroLimits.t) (src : ByteSource.source) : jpl_de_kernel =
    let
      val ctx = "AstroEphem.openJplDe"
      val _ = AstroLimits.validate lim
      val fileSize = ByteSource.size src
      val _ =
        if fileSize < IntInf.fromInt 2856 then
          formatErr (ctx, "JPL DE file smaller than header record")
        else ()
      val hdr1 = readSourceExact (ctx, src, IntInf.fromInt 0, 2856)

      fun tryOrder ord =
        let
          val startJd = BinaryFloat.getF64 ord (hdr1, 2652)
          val stopJd = BinaryFloat.getF64 ord (hdr1, 2660)
          val stepDays = BinaryFloat.getF64 ord (hdr1, 2668)
          val ncon = Int32.toInt (Binary.getI32 ord (hdr1, 2676))
          val au = BinaryFloat.getF64 ord (hdr1, 2680)
          val emrat = BinaryFloat.getF64 ord (hdr1, 2688)
          val numde = Int32.toInt (Binary.getI32 ord (hdr1, 2840))
          val ipt0 = Int32.toInt (Binary.getI32 ord (hdr1, 2696))
        in
          Real.isFinite startJd andalso Real.isFinite stopJd andalso Real.isFinite stepDays
          andalso Real.isFinite au andalso Real.isFinite emrat
          andalso startJd < stopJd andalso stepDays > 0.0 andalso stepDays <= 256.0
          andalso ncon >= 0 andalso ncon <= 4096
          andalso au >= 1.49e8 andalso au <= 1.50e8
          andalso emrat >= 80.0 andalso emrat <= 83.0
          andalso numde >= 100 andalso numde <= 9999
          andalso ipt0 = 3
        end

      val ord =
        if tryOrder Binary.LittleEndian then Binary.LittleEndian
        else if tryOrder Binary.BigEndian then Binary.BigEndian
        else formatErr (ctx, "invalid or unrecognized JPL DE binary header")

      val startJd = BinaryFloat.getF64 ord (hdr1, 2652)
      val stopJd = BinaryFloat.getF64 ord (hdr1, 2660)
      val stepDays = BinaryFloat.getF64 ord (hdr1, 2668)
      val ncon = Int32.toInt (Binary.getI32 ord (hdr1, 2676))
      val au = BinaryFloat.getF64 ord (hdr1, 2680)
      val emrat = BinaryFloat.getF64 ord (hdr1, 2688)
      val numde = Int32.toInt (Binary.getI32 ord (hdr1, 2840))

      fun readIpt3 (bytes, byteOff) =
        (
          Int32.toInt (Binary.getI32 ord (bytes, byteOff)),
          Int32.toInt (Binary.getI32 ord (bytes, byteOff + 4)),
          Int32.toInt (Binary.getI32 ord (bytes, byteOff + 8))
        )

      val iptBase = List.tabulate (12, fn i => readIpt3 (hdr1, 2696 + i * 12))
      val ipt12 = readIpt3 (hdr1, 2844)
      val extraIpts =
        if ncon > 400 then
          let
            val extOff = 2856 + 6 * (ncon - 400)
          in
            if IntInf.fromInt (extOff + 24) <= fileSize then
              let
                val extBytes = readSourceExact (ctx, src, IntInf.fromInt extOff, 24)
              in
                [readIpt3 (extBytes, 0), readIpt3 (extBytes, 12)]
              end
            else []
          end
        else []

      val allIpt = Vector.fromList (iptBase @ [ipt12] @ extraIpts)

      fun maxEnd1 (i, acc) =
        if i >= Vector.length allIpt then acc
        else
          let
            val (off1, ncf, nsub) = Vector.sub (allIpt, i)
            val ncomp = if i = 11 then 2 else if i = 14 then 1 else 3
          in
            if off1 <= 0 orelse ncf <= 0 orelse nsub <= 0 then maxEnd1 (i + 1, acc)
            else if ncf > 256 orelse nsub > 256 orelse off1 > 131072 then
              limitErr (ctx, "JPL DE Chebyshev table bounds exceed safety limit")
            else
              let
                val end1 = off1 + ncomp * ncf * nsub - 1
              in
                if end1 > 131072 then
                  limitErr (ctx, "oversized JPL DE record length")
                else maxEnd1 (i + 1, Int.max (acc, end1))
              end
          end

      val ncoeff = maxEnd1 (0, 0)
      val recBytes = ncoeff * 8
      val _ =
        if recBytes < 2856 then
          formatErr (ctx, "invalid JPL DE record length smaller than header")
        else if IntInf.fromInt recBytes > #maxFileBytes lim orelse recBytes > 1048576 then
          limitErr (ctx, "oversized JPL DE record length")
        else ()

      val spanBlocks = (stopJd - startJd) / stepDays
      val _ =
        if not (Real.isFinite spanBlocks) orelse spanBlocks <= 0.0 orelse spanBlocks > 1.0e8 then
          formatErr (ctx, "invalid JPL DE block span")
        else ()
      val nBlocks = Real.ceil spanBlocks
      val _ =
        if nBlocks < 1 orelse fileSize < IntInf.fromInt 2 * IntInf.fromInt recBytes then
          formatErr (ctx, "truncated JPL DE file")
        else ()
    in
      {
        src = src,
        order = ord,
        fileSize = fileSize,
        closed = ref false,
        info = {
          deNumber = numde,
          startJd = startJd,
          stopJd = stopJd,
          stepDays = stepDays,
          auKm = au,
          emrat = emrat
        },
        recBytes = recBytes,
        nBlocks = nBlocks,
        ipt = Vector.fromList iptBase
      }
    end

  fun jplDeInfo (k : jpl_de_kernel) = #info k

  fun closeJplDe (k : jpl_de_kernel) : unit =
    if !(#closed k) then ()
    else (
      #closed k := true;
      ByteSource.close (#src k)
    )

  fun evalJplDeBody (k : jpl_de_kernel, bodyIdx : int, tdb1 : real, tdb2 : real) : state_km =
    let
      val ctx = "AstroEphem.evalJplDe"
      val _ = if !(#closed k) then ioErr (ctx, "JPL DE kernel is closed") else ()
      val info = #info k
      val dtStart = (tdb1 - #startJd info) + tdb2
      val dtStop = (tdb1 - #stopJd info) + tdb2
      val _ =
        if dtStart < ~1.0e~9 orelse dtStop > 1.0e~9 then
          outOfRangeErr (ctx, "epoch outside JPL DE ephemeris span")
        else ()
      val dtClamped = Real.max (0.0, dtStart)
      val blk = safeFloorClamp (ctx, dtClamped / #stepDays info, 0, #nBlocks k - 1)
      val recOff = IntInf.fromInt (2 + blk) * IntInf.fromInt (#recBytes k)
      val _ =
        if recOff + IntInf.fromInt (#recBytes k) > #fileSize k then
          outOfRangeErr (ctx, "JPL DE block exceeds file size")
        else ()
      val recBytes = readSourceExact (ctx, #src k, recOff, #recBytes k)
      val ord = #order k
      val t0 = BinaryFloat.getF64 ord (recBytes, 0)
      val t1 = BinaryFloat.getF64 ord (recBytes, 8)
      val (off1, ncf, nsub) = Vector.sub (#ipt k, bodyIdx)
      val _ =
        if off1 < 3 orelse ncf < 1 orelse nsub < 1 then
          missingErr (ctx, "body series absent in JPL DE file")
        else ()
      val blockLen = t1 - t0
      val _ =
        if not (Real.isFinite t0) orelse not (Real.isFinite t1)
           orelse not (Real.isFinite blockLen) orelse blockLen <= 0.0 then
          formatErr (ctx, "invalid JPL DE block time bounds")
        else ()
      val subDays = blockLen / Real.fromInt nsub
      val _ =
        if not (Real.isFinite subDays) orelse subDays <= 0.0 then
          formatErr (ctx, "invalid JPL DE sub-interval span")
        else ()
      val dtBlk = (tdb1 - t0) + tdb2
      val _ =
        if not (Real.isFinite dtBlk) orelse dtBlk < ~1.0e~6 orelse dtBlk > blockLen + 1.0e~6 then
          formatErr (ctx, "JPL DE block epoch mismatch")
        else ()
      val sub = safeFloorClamp (ctx, dtBlk / subDays, 0, nsub - 1)
      val subStart = t0 + Real.fromInt sub * subDays
      val tau = 2.0 * (((tdb1 - subStart) + tdb2) / subDays) - 1.0
      val _ = if Real.isFinite tau then () else formatErr (ctx, "non-finite Chebyshev tau in JPL DE block")
      val halfSubSec = 0.5 * subDays * daySec
      val subByteBase = (off1 - 1 + sub * 3 * ncf) * 8
      val coeffs = Vector.tabulate (3 * ncf, fn i =>
        BinaryFloat.getF64 ord (recBytes, subByteBase + i * 8))
      val (px, vx) = evalChebPosVel (coeffs, 0, ncf, tau, halfSubSec)
      val (py, vy) = evalChebPosVel (coeffs, ncf, ncf, tau, halfSubSec)
      val (pz, vz) = evalChebPosVel (coeffs, 2 * ncf, ncf, tau, halfSubSec)
    in
      ensureFiniteState (ctx, {posKm = AstroConst.vec3 (px, py, pz), velKmS = AstroConst.vec3 (vx, vy, vz)})
    end

  (* ---- ERFA iauEpv00 (Simon et al. 1994 / VSOP2000) ---- *)

  type epv_term = {a : real, b : real, c : real}

  val epv00DataB64 : string =
    String.concat [
      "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"
    ]

  val epv00TablesThunk : unit -> epv_term vector vector =
    once (fn () =>
      let
        val v =
          case Base64.decode epv00DataB64 of
            SOME bytes => bytes
          | NONE => raise Fail "AstroEphem: invalid epv00 Base64 payload"
        val counts = Vector.tabulate (18, fn k =>
          Int32.toInt (Binary.getI32LE (v, k * 4)))
        val off = ref 72
        fun readTerm _ : epv_term =
          let
            val p = !off
          in
            off := p + 24;
            {
              a = BinaryFloat.getF64LE (v, p),
              b = BinaryFloat.getF64LE (v, p + 8),
              c = BinaryFloat.getF64LE (v, p + 16)
            }
          end
      in
        Vector.tabulate (18, fn k =>
          Vector.tabulate (Vector.sub (counts, k), readTerm))
      end)

  fun epv00Pair (tdb1 : real, tdb2 : real) : {heliocentric : AstroConst.pv3, barycentric : AstroConst.pv3} =
    let
      val tables = epv00TablesThunk ()
      val t = ((tdb1 - dj00) + tdb2) / djy
      val t2 = t * t

      fun sumT0 (vec, xyz0, xyzd0) =
        let
          val n = Vector.length vec
          fun go (j, xyz, xyzd) =
            if j >= n then (xyz, xyzd)
            else
              let
                val {a, b, c} = Vector.sub (vec, j)
                val p = b + c * t
              in
                go (j + 1, xyz + a * Math.cos p, xyzd - a * c * Math.sin p)
              end
        in
          go (0, xyz0, xyzd0)
        end

      fun sumT1 (vec, xyz0, xyzd0) =
        let
          val n = Vector.length vec
          fun go (j, xyz, xyzd) =
            if j >= n then (xyz, xyzd)
            else
              let
                val {a, b, c} = Vector.sub (vec, j)
                val ct = c * t
                val p = b + ct
                val cp = Math.cos p
              in
                go (j + 1, xyz + a * t * cp, xyzd + a * (cp - ct * Math.sin p))
              end
        in
          go (0, xyz0, xyzd0)
        end

      fun sumT2 (vec, xyz0, xyzd0) =
        let
          val n = Vector.length vec
          fun go (j, xyz, xyzd) =
            if j >= n then (xyz, xyzd)
            else
              let
                val {a, b, c} = Vector.sub (vec, j)
                val ct = c * t
                val p = b + ct
                val cp = Math.cos p
              in
                go (j + 1, xyz + a * t2 * cp, xyzd + a * t * (2.0 * cp - ct * Math.sin p))
              end
        in
          go (0, xyz0, xyzd0)
        end

      fun evalComp i =
        let
          val (x0, dx0) = sumT0 (Vector.sub (tables, i), 0.0, 0.0)
          val (x1, dx1) = sumT1 (Vector.sub (tables, 3 + i), x0, dx0)
          val (xh, dxh) = sumT2 (Vector.sub (tables, 6 + i), x1, dx1)
          val (y0, dy0) = sumT0 (Vector.sub (tables, 9 + i), xh, dxh)
          val (y1, dy1) = sumT1 (Vector.sub (tables, 12 + i), y0, dy0)
          val (xb, dxb) = sumT2 (Vector.sub (tables, 15 + i), y1, dy1)
        in
          (xh, dxh / djy, xb, dxb / djy)
        end

      val (ph0, vh0, pb0, vb0) = evalComp 0
      val (ph1, vh1, pb1, vb1) = evalComp 1
      val (ph2, vh2, pb2, vb2) = evalComp 2

      val am12 =  0.000000211284
      val am13 = ~0.000000091603
      val am21 = ~0.000000230286
      val am22 =  0.917482137087
      val am23 = ~0.397776982902
      val am32 =  0.397776982902
      val am33 =  0.917482137087

      fun rot (x, y, z) =
        AstroConst.vec3 (
          x + am12 * y + am13 * z,
          am21 * x + am22 * y + am23 * z,
          am32 * y + am33 * z
        )
      val ph = rot (ph0, ph1, ph2)
      val vh = rot (vh0, vh1, vh2)
      val pb = rot (pb0, pb1, pb2)
      val vb = rot (vb0, vb1, vb2)
      fun vecFinite ({x, y, z} : AstroConst.vec3) =
        Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z
      val _ =
        if vecFinite ph andalso vecFinite vh andalso vecFinite pb andalso vecFinite vb then ()
        else outOfRangeErr ("AstroEphem.epv00", "epoch outside valid numerical range for epv00")
    in
      {
        heliocentric = {pos = ph, vel = vh},
        barycentric = {pos = pb, vel = vb}
      }
    end

  fun epv00 tdb =
    let
      val (tdb1, tdb2) = toTdbPair (AstroTime.defaultContext, tdb)
    in
      epv00Pair (tdb1, tdb2)
    end

  (* ---- VSOP87E Dynamical Ecliptic J2000 -> ICRS Matrix ---- *)

  fun rv2m ({x, y, z} : AstroConst.vec3) : AstroConst.mat3 =
    let
      val phi = Math.sqrt (x * x + y * y + z * z)
      val s = Math.sin phi
      val c = Math.cos phi
      val f = 1.0 - c
      val (nx, ny, nz) =
        if phi > 0.0 then (x / phi, y / phi, z / phi)
        else (0.0, 0.0, 0.0)
    in
      {
        r00 = nx * nx * f + c,      r01 = nx * ny * f + nz * s, r02 = nx * nz * f - ny * s,
        r10 = ny * nx * f - nz * s, r11 = ny * ny * f + c,      r12 = ny * nz * f + nx * s,
        r20 = nz * nx * f + ny * s, r21 = nz * ny * f - nx * s, r22 = nz * nz * f + c
      }
    end

  (* ERFA iauFk5hip: orientation of FK5 relative to ICRS at J2000.0 *)
  val fk5HipMat : AstroConst.mat3 =
    rv2m (AstroConst.vec3 (~19.9 * masToRad, ~9.1 * masToRad, 22.9 * masToRad))

  (* IMCCE VSOP87E dynamical ecliptic J2000 -> FK5 J2000 *)
  val vsopToFk5Mat : AstroConst.mat3 = {
    r00 =  1.000000000000, r01 =  0.000000440360, r02 = ~0.000000190919,
    r10 = ~0.000000479966, r11 =  0.917482137087, r12 = ~0.397776982902,
    r20 =  0.000000000000, r21 =  0.397776982902, r22 =  0.917482137087
  }

  val vsopToIcrsMat : AstroConst.mat3 =
    AstroConst.mat3Mul (AstroConst.mat3Transpose fk5HipMat, vsopToFk5Mat)

  (* ---- VSOP87E Full Evaluation ---- *)

  fun evalVsop87eIcrsKm (b : AstroVsop87Data.body, tdb1 : real, tdb2 : real) : state_km =
    let
      val series = AstroVsop87Data.series b
      val t = ((tdb1 - dj00) + tdb2) / djm
      val t2 = t * t
      val t3 = t2 * t
      val t4 = t3 * t
      val t5 = t4 * t
      val _ =
        if Real.isFinite t andalso Real.isFinite t5 then ()
        else outOfRangeErr ("AstroEphem.evalVsop87e", "epoch outside valid numerical range for VSOP87E")
      val tpow = Vector.fromList [1.0, t, t2, t3, t4, t5]

      fun evalCoord ic =
        let
          val alphas = Vector.sub (series, ic)
          fun loopAlpha (it, pAcc, vAcc) =
            if it >= 6 then (pAcc, vAcc / djm)
            else
              let
                val terms = Vector.sub (alphas, it)
                val n = Vector.length terms
                fun loopTerms (j, sp, sv) =
                  if j >= n then (sp, sv)
                  else
                    let
                      val {a, b = ph, c} = Vector.sub (terms, j)
                      val ang = ph + c * t
                      val ca = Math.cos ang
                      val sa = Math.sin ang
                    in
                      loopTerms (j + 1, sp + a * ca, sv - a * c * sa)
                    end
                val (sp, sv) = loopTerms (0, 0.0, 0.0)
                val tp = Vector.sub (tpow, it)
                val p' = pAcc + tp * sp
                val v' =
                  if it = 0 then vAcc + tp * sv
                  else vAcc + tp * sv + Real.fromInt it * Vector.sub (tpow, it - 1) * sp
              in
                loopAlpha (it + 1, p', v')
              end
        in
          loopAlpha (0, 0.0, 0.0)
        end

      val (x, vx) = evalCoord 0
      val (y, vy) = evalCoord 1
      val (z, vz) = evalCoord 2
      val pvAu = AstroConst.mat3ApplyPv (vsopToIcrsMat, {
        pos = AstroConst.vec3 (x, y, z),
        vel = AstroConst.vec3 (vx, vy, vz)
      })
      val posKm = AstroConst.vecScale (auKm, #pos pvAu)
      val velKmS = AstroConst.vecScale (auKm / daySec, #vel pvAu)
      val _ =
        if Real.isFinite (#x posKm) andalso Real.isFinite (#y posKm) andalso Real.isFinite (#z posKm)
           andalso Real.isFinite (#x velKmS) andalso Real.isFinite (#y velKmS) andalso Real.isFinite (#z velKmS)
        then ()
        else outOfRangeErr ("AstroEphem.evalVsop87e", "non-finite VSOP87E state at extreme epoch")
    in
      {posKm = posKm, velKmS = velKmS}
    end

  (* ---- ELP2000-82B Full Evaluation (Chapront-Touze & Chapront 1983, 1988) ---- *)

  val elpRad : real = 648000.0 / pi
  val elpAth : real = 384747.9806743165
  val elpA0  : real = 384747.9806448954
  val elpAm  : real = 0.074801329518
  val elpAlpha : real = 0.002571881335
  val elpDtasm : real = (2.0 * elpAlpha) / (3.0 * elpAm)

  val elpW1 : real vector = Vector.fromList [
    (218.0 + 18.0 / 60.0 + 59.95571 / 3600.0) * degToRad,
    1732559343.73604 / elpRad,
    ~5.8883 / elpRad,
    0.6604e~2 / elpRad,
    ~0.3169e~4 / elpRad
  ]
  val elpW2 : real vector = Vector.fromList [
    (83.0 + 21.0 / 60.0 + 11.67475 / 3600.0) * degToRad,
    14643420.2632 / elpRad,
    ~38.2776 / elpRad,
    ~0.45047e~1 / elpRad,
    0.21301e~3 / elpRad
  ]
  val elpW3 : real vector = Vector.fromList [
    (125.0 + 2.0 / 60.0 + 40.39816 / 3600.0) * degToRad,
    ~6967919.3622 / elpRad,
    6.3622 / elpRad,
    0.7625e~2 / elpRad,
    ~0.3586e~4 / elpRad
  ]
  val elpEart : real vector = Vector.fromList [
    (100.0 + 27.0 / 60.0 + 59.22059 / 3600.0) * degToRad,
    129597742.2758 / elpRad,
    ~0.0202 / elpRad,
    0.9e~5 / elpRad,
    0.15e~6 / elpRad
  ]
  val elpPeri : real vector = Vector.fromList [
    (102.0 + 56.0 / 60.0 + 14.42753 / 3600.0) * degToRad,
    1161.2283 / elpRad,
    0.5327 / elpRad,
    ~0.138e~3 / elpRad,
    0.0
  ]
  val elpPrecess : real = 5029.0966 / elpRad

  val elpPlan0 : real vector = Vector.fromList [
    (252.0 + 15.0 / 60.0 + 3.25986 / 3600.0) * degToRad,
    (181.0 + 58.0 / 60.0 + 47.28305 / 3600.0) * degToRad,
    Vector.sub (elpEart, 0),
    (355.0 + 25.0 / 60.0 + 59.78866 / 3600.0) * degToRad,
    (34.0 + 21.0 / 60.0 + 5.34212 / 3600.0) * degToRad,
    (50.0 + 4.0 / 60.0 + 38.89694 / 3600.0) * degToRad,
    (314.0 + 3.0 / 60.0 + 18.01841 / 3600.0) * degToRad,
    (304.0 + 20.0 / 60.0 + 55.19575 / 3600.0) * degToRad
  ]
  val elpPlan1 : real vector = Vector.fromList [
    538101628.68898 / elpRad,
    210664136.43355 / elpRad,
    Vector.sub (elpEart, 1),
    68905077.59284 / elpRad,
    10925660.42861 / elpRad,
    4399609.65932 / elpRad,
    1542481.19393 / elpRad,
    786550.32074 / elpRad
  ]

  val elpDelNu : real = 0.55604 / elpRad / Vector.sub (elpW1, 1)
  val elpDelE  : real = 0.01789 / elpRad
  val elpDelG  : real = ~0.08066 / elpRad
  val elpDelNp : real = ~0.06424 / elpRad / Vector.sub (elpW1, 1)
  val elpDelEp : real = ~0.12879 / elpRad

  val elpDel1 : real vector = Vector.tabulate (5, fn k =>
    (if k = 0 then pi else 0.0) + Vector.sub (elpW1, k) - Vector.sub (elpEart, k))
  val elpDel2 : real vector = Vector.tabulate (5, fn k =>
    Vector.sub (elpEart, k) - Vector.sub (elpPeri, k))
  val elpDel3 : real vector = Vector.tabulate (5, fn k =>
    Vector.sub (elpW1, k) - Vector.sub (elpW2, k))
  val elpDel4 : real vector = Vector.tabulate (5, fn k =>
    Vector.sub (elpW1, k) - Vector.sub (elpW3, k))

  val elpZeta0 : real = Vector.sub (elpW1, 0)
  val elpZeta1 : real = Vector.sub (elpW1, 1) + elpPrecess

  fun evalElp2000IcrsKm (tdb1 : real, tdb2 : real) : state_km =
    let
      val ctx = "AstroEphem.evalElp2000"
      val t = ((tdb1 - dj00) + tdb2) / djc
      val t2 = t * t
      val t3 = t2 * t
      val t4 = t3 * t
      val _ =
        if Real.isFinite t andalso Real.isFinite t4 then ()
        else outOfRangeErr (ctx, "epoch outside valid numerical range for ELP2000-82B")

      val lp1 = 0.10180391e~4
      val lp2 = 0.47020439e~6
      val lp3 = ~0.5417367e~9
      val lp4 = ~0.2507948e~11
      val lp5 = 0.463486e~14
      val lq1 = ~0.113469002e~3
      val lq2 = 0.12372674e~6
      val lq3 = 0.1265417e~8
      val lq4 = ~0.1371808e~11
      val lq5 = ~0.320334e~14

      val pw = (lp1 + lp2 * t + lp3 * t2 + lp4 * t3 + lp5 * t4) * t
      val dpw = lp1 + 2.0 * lp2 * t + 3.0 * lp3 * t2 + 4.0 * lp4 * t3 + 5.0 * lp5 * t4
      val qw = (lq1 + lq2 * t + lq3 * t2 + lq4 * t3 + lq5 * t4) * t
      val dqw = lq1 + 2.0 * lq2 * t + 3.0 * lq3 * t2 + 4.0 * lq4 * t3 + 5.0 * lq5 * t4
      val pqRadicand = 1.0 - pw * pw - qw * qw
      val _ =
        if Real.isFinite pqRadicand andalso pqRadicand > 1.0e~12 then ()
        else outOfRangeErr (ctx, "epoch outside ELP2000-82B Laskar precession validity domain")

      val d1_0 = Vector.sub (elpDel1, 0)
      val d1_1 = Vector.sub (elpDel1, 1)
      val d1_2 = Vector.sub (elpDel1, 2)
      val d1_3 = Vector.sub (elpDel1, 3)
      val d1_4 = Vector.sub (elpDel1, 4)
      val d2_0 = Vector.sub (elpDel2, 0)
      val d2_1 = Vector.sub (elpDel2, 1)
      val d2_2 = Vector.sub (elpDel2, 2)
      val d2_3 = Vector.sub (elpDel2, 3)
      val d2_4 = Vector.sub (elpDel2, 4)
      val d3_0 = Vector.sub (elpDel3, 0)
      val d3_1 = Vector.sub (elpDel3, 1)
      val d3_2 = Vector.sub (elpDel3, 2)
      val d3_3 = Vector.sub (elpDel3, 3)
      val d3_4 = Vector.sub (elpDel3, 4)
      val d4_0 = Vector.sub (elpDel4, 0)
      val d4_1 = Vector.sub (elpDel4, 1)
      val d4_2 = Vector.sub (elpDel4, 2)
      val d4_3 = Vector.sub (elpDel4, 3)
      val d4_4 = Vector.sub (elpDel4, 4)

      val d1T = d1_0 + t * (d1_1 + t * (d1_2 + t * (d1_3 + t * d1_4)))
      val d2T = d2_0 + t * (d2_1 + t * (d2_2 + t * (d2_3 + t * d2_4)))
      val d3T = d3_0 + t * (d3_1 + t * (d3_2 + t * (d3_3 + t * d3_4)))
      val d4T = d4_0 + t * (d4_1 + t * (d4_2 + t * (d4_3 + t * d4_4)))
      val dd1T = d1_1 + t * (2.0 * d1_2 + t * (3.0 * d1_3 + t * 4.0 * d1_4))
      val dd2T = d2_1 + t * (2.0 * d2_2 + t * (3.0 * d2_3 + t * 4.0 * d2_4))
      val dd3T = d3_1 + t * (2.0 * d3_2 + t * (3.0 * d3_3 + t * 4.0 * d3_4))
      val dd4T = d4_1 + t * (2.0 * d4_2 + t * (3.0 * d4_3 + t * 4.0 * d4_4))

      val d1Lin = d1_0 + d1_1 * t
      val d2Lin = d2_0 + d2_1 * t
      val d3Lin = d3_0 + d3_1 * t
      val d4Lin = d4_0 + d4_1 * t
      val zetaLin = elpZeta0 + elpZeta1 * t

      val p1_0 = Vector.sub (elpPlan1, 0)
      val p1_1 = Vector.sub (elpPlan1, 1)
      val p1_2 = Vector.sub (elpPlan1, 2)
      val p1_3 = Vector.sub (elpPlan1, 3)
      val p1_4 = Vector.sub (elpPlan1, 4)
      val p1_5 = Vector.sub (elpPlan1, 5)
      val p1_6 = Vector.sub (elpPlan1, 6)
      val p1_7 = Vector.sub (elpPlan1, 7)

      val pt0 = Vector.sub (elpPlan0, 0) + p1_0 * t
      val pt1 = Vector.sub (elpPlan0, 1) + p1_1 * t
      val pt2 = Vector.sub (elpPlan0, 2) + p1_2 * t
      val pt3 = Vector.sub (elpPlan0, 3) + p1_3 * t
      val pt4 = Vector.sub (elpPlan0, 4) + p1_4 * t
      val pt5 = Vector.sub (elpPlan0, 5) + p1_5 * t
      val pt6 = Vector.sub (elpPlan0, 6) + p1_6 * t
      val pt7 = Vector.sub (elpPlan0, 7) + p1_7 * t

      val delCorr = elpDelNp - elpAm * elpDelNu

      fun evalMain (ific, iv) =
        let
          val terms = AstroElp2000Data.mainSeries ific
          val n = Vector.length terms
          val off0 = if iv = 2 then halfPi else 0.0
          val isDist = ific = 3
          fun go (j, rAcc, drAcc) =
            if j >= n then (rAcc, drAcc)
            else
              let
                val tm = Vector.sub (terms, j)
                val i1 = Real.fromInt (#i1 tm)
                val i2 = Real.fromInt (#i2 tm)
                val i3 = Real.fromInt (#i3 tm)
                val i4 = Real.fromInt (#i4 tm)
                val tgv = #b1 tm + elpDtasm * #b5 tm
                val c0 = if isDist then #a tm - 2.0 * #a tm * elpDelNu / 3.0 else #a tm
                val x = c0 + tgv * delCorr + #b2 tm * elpDelG + #b3 tm * elpDelE + #b4 tm * elpDelEp
                val y = off0 + i1 * d1T + i2 * d2T + i3 * d3T + i4 * d4T
                val dydt = i1 * dd1T + i2 * dd2T + i3 * dd3T + i4 * dd4T
                val sy = Math.sin y
                val cy = Math.cos y
              in
                go (j + 1, rAcc + x * sy, drAcc + x * cy * dydt)
              end
        in
          go (0, 0.0, 0.0)
        end

      fun evalPert (ific, tPow, rAcc0, drAcc0) =
        let
          val terms = AstroElp2000Data.pertSeries ific
          val n = Vector.length terms
          fun go (j, rAcc, drAcc) =
            if j >= n then (rAcc, drAcc)
            else
              let
                val tm = Vector.sub (terms, j)
                val iz = Real.fromInt (#iz tm)
                val i1 = Real.fromInt (#i1 tm)
                val i2 = Real.fromInt (#i2 tm)
                val i3 = Real.fromInt (#i3 tm)
                val i4 = Real.fromInt (#i4 tm)
                val amp = #amp tm
                val y = #pha tm * degToRad + iz * zetaLin + i1 * d1Lin + i2 * d2Lin + i3 * d3Lin + i4 * d4Lin
                val y1 = iz * elpZeta1 + i1 * d1_1 + i2 * d2_1 + i3 * d3_1 + i4 * d4_1
                val sy = Math.sin y
                val cy = Math.cos y
              in
                case tPow of
                  0 => go (j + 1, rAcc + amp * sy, drAcc + amp * cy * y1)
                | 1 => go (j + 1, rAcc + amp * t * sy, drAcc + amp * (sy + t * cy * y1))
                | _ => go (j + 1, rAcc + amp * t2 * sy, drAcc + amp * (2.0 * t * sy + t2 * cy * y1))
              end
        in
          go (0, rAcc0, drAcc0)
        end

      fun evalPlan (ific, tPow, rAcc0, drAcc0) =
        let
          val terms = AstroElp2000Data.planSeries ific
          val n = Vector.length terms
          val isTable1 = ific < 16
          fun go (j, rAcc, drAcc) =
            if j >= n then (rAcc, drAcc)
            else
              let
                val tm = Vector.sub (terms, j)
                val f1 = Real.fromInt (#i1 tm)
                val f2 = Real.fromInt (#i2 tm)
                val f3 = Real.fromInt (#i3 tm)
                val f4 = Real.fromInt (#i4 tm)
                val f5 = Real.fromInt (#i5 tm)
                val f6 = Real.fromInt (#i6 tm)
                val f7 = Real.fromInt (#i7 tm)
                val f8 = Real.fromInt (#i8 tm)
                val f9 = Real.fromInt (#i9 tm)
                val f10 = Real.fromInt (#i10 tm)
                val f11 = Real.fromInt (#i11 tm)
                val amp = #amp tm
                val (ySum, y1Sum) =
                  if isTable1 then
                    (
                      f9 * d1Lin + f10 * d3Lin + f11 * d4Lin
                      + f1 * pt0 + f2 * pt1 + f3 * pt2 + f4 * pt3
                      + f5 * pt4 + f6 * pt5 + f7 * pt6 + f8 * pt7,
                      f9 * d1_1 + f10 * d3_1 + f11 * d4_1
                      + f1 * p1_0 + f2 * p1_1 + f3 * p1_2 + f4 * p1_3
                      + f5 * p1_4 + f6 * p1_5 + f7 * p1_6 + f8 * p1_7
                    )
                  else
                    (
                      f8 * d1Lin + f9 * d2Lin + f10 * d3Lin + f11 * d4Lin
                      + f1 * pt0 + f2 * pt1 + f3 * pt2 + f4 * pt3
                      + f5 * pt4 + f6 * pt5 + f7 * pt6,
                      f8 * d1_1 + f9 * d2_1 + f10 * d3_1 + f11 * d4_1
                      + f1 * p1_0 + f2 * p1_1 + f3 * p1_2 + f4 * p1_3
                      + f5 * p1_4 + f6 * p1_5 + f7 * p1_6
                    )
                val y = #pha tm * degToRad + ySum
                val sy = Math.sin y
                val cy = Math.cos y
              in
                case tPow of
                  0 => go (j + 1, rAcc + amp * sy, drAcc + amp * cy * y1Sum)
                | _ => go (j + 1, rAcc + amp * t * sy, drAcc + amp * (sy + t * cy * y1Sum))
              end
        in
          go (0, rAcc0, drAcc0)
        end

      fun evalCoord iv =
        let
          val base = iv + 1
          val (r0, dr0) = evalMain (base, iv)
          val (r1, dr1) = evalPert (base + 3, 0, r0, dr0)
          val (r2, dr2) = evalPert (base + 6, 1, r1, dr1)
          val (r3, dr3) = evalPlan (base + 9, 0, r2, dr2)
          val (r4, dr4) = evalPlan (base + 12, 1, r3, dr3)
          val (r5, dr5) = evalPlan (base + 15, 0, r4, dr4)
          val (r6, dr6) = evalPlan (base + 18, 1, r5, dr5)
          val (r7, dr7) = evalPert (base + 21, 0, r6, dr6)
          val (r8, dr8) = evalPert (base + 24, 1, r7, dr7)
          val (r9, dr9) = evalPert (base + 27, 0, r8, dr8)
          val (r10, dr10) = evalPert (base + 30, 0, r9, dr9)
        in
          evalPert (base + 33, 2, r10, dr10)
        end

      val (rLon, drLon) = evalCoord 0
      val (rLat, drLat) = evalCoord 1
      val (rDist, drDist) = evalCoord 2

      val lon =
        rLon / elpRad + Vector.sub (elpW1, 0) + Vector.sub (elpW1, 1) * t
        + Vector.sub (elpW1, 2) * t2 + Vector.sub (elpW1, 3) * t3 + Vector.sub (elpW1, 4) * t4
      val dlon =
        drLon / elpRad + Vector.sub (elpW1, 1)
        + 2.0 * Vector.sub (elpW1, 2) * t + 3.0 * Vector.sub (elpW1, 3) * t2
        + 4.0 * Vector.sub (elpW1, 4) * t3
      val lat = rLat / elpRad
      val dlat = drLat / elpRad
      val dist = rDist * elpA0 / elpAth
      val ddist = drDist * elpA0 / elpAth

      val cb = Math.cos lat
      val sb = Math.sin lat
      val cl = Math.cos lon
      val sl = Math.sin lon
      val x1 = dist * cb * cl
      val x2 = dist * cb * sl
      val x3 = dist * sb
      val dx1 = ddist * cb * cl - dist * sb * cl * dlat - dist * cb * sl * dlon
      val dx2 = ddist * cb * sl - dist * sb * sl * dlat + dist * cb * cl * dlon
      val dx3 = ddist * sb + dist * cb * dlat

      val sRad = Math.sqrt pqRadicand
      val ra = 2.0 * sRad
      val dra = ~2.0 * (pw * dpw + qw * dqw) / sRad

      val m00 = 1.0 - 2.0 * pw * pw
      val m01 = 2.0 * pw * qw
      val m02 = pw * ra
      val m10 = m01
      val m11 = 1.0 - 2.0 * qw * qw
      val m12 = ~qw * ra
      val m20 = ~m02
      val m21 = ~m12
      val m22 = m00 + m11 - 1.0

      val dm00 = ~4.0 * pw * dpw
      val dm01 = 2.0 * (dpw * qw + pw * dqw)
      val dm02 = dpw * ra + pw * dra
      val dm10 = dm01
      val dm11 = ~4.0 * qw * dqw
      val dm12 = ~(dqw * ra + qw * dra)
      val dm20 = ~dm02
      val dm21 = ~dm12
      val dm22 = dm00 + dm11

      val rx = m00 * x1 + m01 * x2 + m02 * x3
      val ry = m10 * x1 + m11 * x2 + m12 * x3
      val rz = m20 * x1 + m21 * x2 + m22 * x3

      val centSec = djc * daySec
      val vx = (m00 * dx1 + m01 * dx2 + m02 * dx3 + dm00 * x1 + dm01 * x2 + dm02 * x3) / centSec
      val vy = (m10 * dx1 + m11 * dx2 + m12 * dx3 + dm10 * x1 + dm11 * x2 + dm12 * x3) / centSec
      val vz = (m20 * dx1 + m21 * dx2 + m22 * dx3 + dm20 * x1 + dm21 * x2 + dm22 * x3) / centSec

      val pvIcrs = AstroConst.mat3ApplyPv (vsopToIcrsMat, {
        pos = AstroConst.vec3 (rx, ry, rz),
        vel = AstroConst.vec3 (vx, vy, vz)
      })
      val posKm = #pos pvIcrs
      val velKmS = #vel pvIcrs
      val _ =
        if Real.isFinite (#x posKm) andalso Real.isFinite (#y posKm) andalso Real.isFinite (#z posKm)
           andalso Real.isFinite (#x velKmS) andalso Real.isFinite (#y velKmS) andalso Real.isFinite (#z velKmS)
        then ()
        else outOfRangeErr (ctx, "non-finite ELP2000-82B state at extreme epoch")
    in
      {posKm = posKm, velKmS = velKmS}
    end

  (* ---- Meeus Ch. 37 Pluto (Table 37.A, 43 Terms) ---- *)

  val plutoTerms : (int * int * int * real * real * real * real * real * real) vector =
    Vector.fromList [
      (0, 0,  1, ~19799805.0,  19850055.0, ~5452852.0, ~14974862.0,  66865439.0,  68951812.0),
      (0, 0,  2,    897144.0,  ~4954829.0,  3527812.0,   1672790.0, ~11827535.0,   ~332538.0),
      (0, 0,  3,    611149.0,   1211027.0, ~1050748.0,    327647.0,   1593179.0,  ~1438890.0),
      (0, 0,  4,   ~341243.0,   ~189585.0,   178690.0,   ~292153.0,    ~18444.0,    483220.0),
      (0, 0,  5,    129287.0,    ~34992.0,    18650.0,    100340.0,    ~65977.0,    ~85431.0),
      (0, 0,  6,    ~38164.0,     30893.0,   ~30697.0,    ~25823.0,     31174.0,     ~6032.0),
      (0, 1, ~1,     20442.0,     ~9987.0,     4878.0,     11248.0,     ~5794.0,     22161.0),
      (0, 1,  0,     ~4063.0,     ~5071.0,      226.0,       ~64.0,      4601.0,      4032.0),
      (0, 1,  1,     ~6016.0,     ~3336.0,     2030.0,      ~836.0,     ~1729.0,       234.0),
      (0, 1,  2,     ~3956.0,      3039.0,       69.0,      ~604.0,      ~415.0,       702.0),
      (0, 1,  3,      ~667.0,      3572.0,     ~247.0,      ~567.0,       239.0,       723.0),
      (0, 2, ~2,      1276.0,       501.0,      ~57.0,         1.0,        67.0,       ~67.0),
      (0, 2, ~1,      1152.0,      ~917.0,     ~122.0,       175.0,      1034.0,      ~451.0),
      (0, 2,  0,       630.0,     ~1277.0,      ~49.0,      ~164.0,      ~129.0,       504.0),
      (1, ~1, 0,      2571.0,      ~459.0,     ~197.0,       199.0,       480.0,      ~231.0),
      (1, ~1, 1,       899.0,     ~1449.0,      ~25.0,       217.0,         2.0,      ~441.0),
      (1, 0, ~3,     ~1016.0,      1043.0,      589.0,      ~248.0,     ~3359.0,       265.0),
      (1, 0, ~2,     ~2343.0,     ~1012.0,     ~269.0,       711.0,      7856.0,     ~7832.0),
      (1, 0, ~1,      7042.0,       788.0,      185.0,       193.0,        36.0,     45763.0),
      (1, 0,  0,      1199.0,      ~338.0,      315.0,       807.0,      8663.0,      8547.0),
      (1, 0,  1,       418.0,       ~67.0,     ~130.0,       ~43.0,      ~809.0,      ~769.0),
      (1, 0,  2,       120.0,      ~274.0,        5.0,         3.0,       263.0,      ~144.0),
      (1, 0,  3,       ~60.0,      ~159.0,        2.0,        17.0,      ~126.0,        32.0),
      (1, 0,  4,       ~82.0,       ~29.0,        2.0,         5.0,       ~35.0,       ~16.0),
      (1, 1, ~3,       ~36.0,       ~20.0,        2.0,         3.0,       ~19.0,        ~4.0),
      (1, 1, ~2,       ~40.0,         7.0,        3.0,         1.0,       ~15.0,         8.0),
      (1, 1, ~1,       ~14.0,        22.0,        2.0,        ~1.0,        ~4.0,        12.0),
      (1, 1,  0,         4.0,        13.0,        1.0,        ~1.0,         5.0,         6.0),
      (1, 1,  1,         5.0,         2.0,        0.0,        ~1.0,         3.0,         1.0),
      (1, 1,  3,        ~1.0,         0.0,        0.0,         0.0,         6.0,        ~2.0),
      (2, 0, ~6,         2.0,         0.0,        0.0,        ~2.0,         2.0,         2.0),
      (2, 0, ~5,        ~4.0,         5.0,        2.0,         2.0,        ~2.0,        ~2.0),
      (2, 0, ~4,         4.0,        ~7.0,       ~7.0,         0.0,        14.0,        13.0),
      (2, 0, ~3,        14.0,        24.0,       10.0,        ~8.0,       ~63.0,        13.0),
      (2, 0, ~2,       ~49.0,       ~34.0,       ~3.0,        20.0,       136.0,      ~236.0),
      (2, 0, ~1,       163.0,       ~48.0,        6.0,         5.0,       273.0,      1065.0),
      (2, 0,  0,         9.0,       ~24.0,       ~2.0,        ~1.0,       251.0,       149.0),
      (2, 0,  1,        ~4.0,         1.0,        0.0,         0.0,       ~25.0,        ~9.0),
      (2, 0,  2,        ~3.0,         1.0,        0.0,        ~1.0,         9.0,        ~2.0),
      (2, 0,  3,         1.0,         3.0,        0.0,         0.0,        ~8.0,         7.0),
      (3, 0, ~2,        ~3.0,        ~1.0,        0.0,         1.0,         2.0,       ~10.0),
      (3, 0, ~1,         5.0,        ~3.0,       ~1.0,         0.0,        19.0,        35.0),
      (3, 0,  0,         0.0,         0.0,        1.0,         0.0,       ~10.0,         2.0)
    ]

  fun evalPlutoHelioIcrsKm (tdb1 : real, tdb2 : real) : state_km =
    let
      val t = ((tdb1 - dj00) + tdb2) / djc
      val j0 = 34.35 * degToRad
      val j1 = 3034.9057 * degToRad
      val s0 = 50.08 * degToRad
      val s1 = 1222.1138 * degToRad
      val p0 = 238.96 * degToRad
      val p1 = 144.9600 * degToRad
      val jAng = j0 + j1 * t
      val sAng = s0 + s1 * t
      val pAng = p0 + p1 * t

      val n = Vector.length plutoTerms
      fun loop (idx, sl, dsl, sb, dsb, sr, dsr) =
        if idx >= n then (sl, dsl, sb, dsb, sr, dsr)
        else
          let
            val (ij, is, ip, a, b, c, d, e, f) = Vector.sub (plutoTerms, idx)
            val fij = Real.fromInt ij
            val fis = Real.fromInt is
            val fip = Real.fromInt ip
            val ang = fij * jAng + fis * sAng + fip * pAng
            val dang = fij * j1 + fis * s1 + fip * p1
            val sa = Math.sin ang
            val ca = Math.cos ang
          in
            loop (
              idx + 1,
              sl + a * sa + b * ca,
              dsl + (a * ca - b * sa) * dang,
              sb + c * sa + d * ca,
              dsb + (c * ca - d * sa) * dang,
              sr + e * sa + f * ca,
              dsr + (e * ca - f * sa) * dang
            )
          end
      val (sl, dsl, sb, dsb, sr, dsr) = loop (0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
      val lon = (238.958116 + 144.9600341 * t + sl * 1.0e~6) * degToRad
      val dlon = (144.9600341 + dsl * 1.0e~6) * degToRad
      val lat = (~3.908239 + sb * 1.0e~6) * degToRad
      val dlat = (dsb * 1.0e~6) * degToRad
      val rAu = 40.7241346 + sr * 1.0e~7
      val drAu = dsr * 1.0e~7

      val cb = Math.cos lat
      val sbv = Math.sin lat
      val cl = Math.cos lon
      val slv = Math.sin lon
      val x = rAu * cb * cl
      val y = rAu * cb * slv
      val z = rAu * sbv
      val centDays = djc
      val vx = (drAu * cb * cl - rAu * sbv * cl * dlat - rAu * cb * slv * dlon) / centDays
      val vy = (drAu * cb * slv - rAu * sbv * slv * dlat + rAu * cb * cl * dlon) / centDays
      val vz = (drAu * sbv + rAu * cb * dlat) / centDays

      val pvIcrs = AstroConst.mat3ApplyPv (vsopToIcrsMat, {
        pos = AstroConst.vec3 (x, y, z),
        vel = AstroConst.vec3 (vx, vy, vz)
      })
      val posKm = AstroConst.vecScale (auKm, #pos pvIcrs)
      val velKmS = AstroConst.vecScale (auKm / daySec, #vel pvIcrs)
      val _ =
        if Real.isFinite (#x posKm) andalso Real.isFinite (#y posKm) andalso Real.isFinite (#z posKm)
           andalso Real.isFinite (#x velKmS) andalso Real.isFinite (#y velKmS) andalso Real.isFinite (#z velKmS)
        then ()
        else outOfRangeErr ("AstroEphem.evalPluto", "non-finite Pluto state at extreme epoch")
    in
      {posKm = posKm, velKmS = velKmS}
    end

  (* ---- Unified Barycentric State Lookup ---- *)

  fun addState (a : state_km, b : state_km) : state_km =
    {
      posKm = AstroConst.vecAdd (#posKm a, #posKm b),
      velKmS = AstroConst.vecAdd (#velKmS a, #velKmS b)
    }

  fun subState (a : state_km, b : state_km) : state_km =
    {
      posKm = AstroConst.vecSub (#posKm a, #posKm b),
      velKmS = AstroConst.vecSub (#velKmS a, #velKmS b)
    }

  fun scaleState (s : real, a : state_km) : state_km =
    {
      posKm = AstroConst.vecScale (s, #posKm a),
      velKmS = AstroConst.vecScale (s, #velKmS a)
    }

  val zeroState : state_km = {
    posKm = AstroConst.vec3 (0.0, 0.0, 0.0),
    velKmS = AstroConst.vec3 (0.0, 0.0, 0.0)
  }

  (* Standish (1982) / NAIF SPICE chgirf B1950 (FK4) -> J2000 (FK5) position matrix *)
  val fk4ToFk5Mat : AstroConst.mat3 = {
    r00 =  0.9999256795, r01 = ~0.0111814828, r02 = ~0.0048590038,
    r10 =  0.0111814828, r11 =  0.9999374849, r12 = ~0.0000271557,
    r20 =  0.0048590039, r21 = ~0.0000271771, r22 =  0.9999881946
  }

  val eclipJ2000ToJ2000Mat : AstroConst.mat3 =
    AstroConst.mat3RotX (AstroConst.arcsec (~84381.448))

  val b1950ToIcrsMat : AstroConst.mat3 =
    AstroConst.mat3Mul (AstroConst.mat3Transpose fk5HipMat, fk4ToFk5Mat)

  fun spkFrameToIcrs (ctx : string, frameId : int, st : state_km) : state_km =
    case frameId of
      1 => st
    | 17 =>
        {
          posKm = AstroConst.mat3Apply (eclipJ2000ToJ2000Mat, #posKm st),
          velKmS = AstroConst.mat3Apply (eclipJ2000ToJ2000Mat, #velKmS st)
        }
    | 2 =>
        {
          posKm = AstroConst.mat3Apply (b1950ToIcrsMat, #posKm st),
          velKmS = AstroConst.mat3Apply (b1950ToIcrsMat, #velKmS st)
        }
    | _ => unsupportedErr (ctx, "unsupported SPK reference frame ID " ^ Int.toString frameId)

  fun cmpIntPair ((a1, b1), (a2, b2)) =
    case Int.compare (a1, a2) of
      EQUAL => Int.compare (b1, b2)
    | ord => ord

  fun spkBfsPath (ks : spk_kernel list, targetId : int, observerId : int, et : real)
      : (int * spk_kernel * spk_segment_rec) list option =
    let
      val ctx = "AstroEphem.stateRelative"
      val _ =
        List.app (fn k =>
          if !(#closed k) then ioErr (ctx, "SPK kernel is closed") else ()) ks
    in
      if targetId = observerId then SOME []
      else if not (Real.isFinite et) then NONE
      else
        let
          fun collectKernel (k : spk_kernel, acc, seenPairs) =
            let
              val segs = #segments k
              fun loop (i, a, sp) =
                if i < 0 then (a, sp)
                else
                  let
                    val seg = Vector.sub (segs, i)
                    val info = #info seg
                    val tgt = #targetId info
                    val ctr = #centerId info
                  in
                    if et >= #startEtSec info andalso et <= #stopEtSec info
                       andalso not (rbMember cmpIntPair ((tgt, ctr), sp))
                    then loop (i - 1, (k, seg) :: a, rbInsert cmpIntPair ((tgt, ctr), sp))
                    else loop (i - 1, a, sp)
                  end
            in
              loop (Vector.length segs - 1, acc, seenPairs)
            end

          val (activeRev, _) = List.foldl (fn (k, (a, sp)) => collectKernel (k, a, sp)) ([], RbE) ks
          val active = List.rev activeRev

          (* BFS from observerId to targetId using O(1) two-list FIFO queue and O(log V) RB visited set *)
          fun bfs (qFront : (int * (int * spk_kernel * spk_segment_rec) list) list,
                   qBack : (int * (int * spk_kernel * spk_segment_rec) list) list,
                   visited : int rb_tree) =
            case qFront of
              [] =>
                (case qBack of
                   [] => NONE
                 | _ => bfs (List.rev qBack, [], visited))
            | (node, pathRev) :: qRest =>
                if node = targetId then SOME (List.rev pathRev)
                else
                  let
                    fun expand ([], qbAcc, visAcc) = (qbAcc, visAcc)
                      | expand ((k, seg) :: rest, qbAcc, visAcc) =
                          let
                            val info = #info seg
                            val t = #targetId info
                            val c = #centerId info
                          in
                            if c = node andalso not (rbMember Int.compare (t, visAcc)) then
                              expand (rest, (t, (1, k, seg) :: pathRev) :: qbAcc, rbInsert Int.compare (t, visAcc))
                            else if t = node andalso not (rbMember Int.compare (c, visAcc)) then
                              expand (rest, (c, (~1, k, seg) :: pathRev) :: qbAcc, rbInsert Int.compare (c, visAcc))
                            else
                              expand (rest, qbAcc, visAcc)
                          end
                    val (qbNext, visNext) = expand (active, qBack, visited)
                  in
                    bfs (qRest, qbNext, visNext)
                  end
        in
          bfs ([(observerId, [])], [], rbInsert Int.compare (observerId, RbE))
        end
    end

  fun spkBfsChain (ks : spk_kernel list, targetId : int, observerId : int, et : real) : state_km option =
    let
      val ctx = "AstroEphem.stateRelative"
    in
      case spkBfsPath (ks, targetId, observerId, et) of
        NONE => NONE
      | SOME steps =>
          let
            val total = List.foldl (fn ((sign, k, seg), acc) =>
              let
                val stRaw = evalSpkSegment (k, seg, et)
                val st = spkFrameToIcrs (ctx, #frameId (#info seg), stRaw)
              in
                if sign > 0 then addState (acc, st) else subState (acc, st)
              end) zeroState steps
          in
            SOME total
          end
    end

  fun spkChainState (ks : spk_kernel list, targetId : int, observerId : int, tdb1 : real, tdb2 : real) : state_km =
    let
      val et = ((tdb1 - dj00) + tdb2) * daySec
    in
      case spkBfsChain (ks, targetId, observerId, et) of
        SOME st => st
      | NONE =>
          missingErr ("AstroEphem.stateRelative",
            "no SPK segment chain connecting NAIF " ^ Int.toString targetId ^
            " to " ^ Int.toString observerId ^ " at requested epoch")
    end

  fun spkConnected (ks : spk_kernel list, aId : int, bId : int, et : real) : bool =
    if aId = bId then true
    else Option.isSome (spkBfsPath (ks, aId, bId, et))

  fun spkRootForPair (ks : spk_kernel list, targetId : int, observerId : int, tdb1 : real, tdb2 : real) : int =
    let
      val et = ((tdb1 - dj00) + tdb2) * daySec
    in
      if spkConnected (ks, observerId, 0, et) andalso spkConnected (ks, targetId, 0, et) then 0
      else observerId
    end

  fun barycentricStateKm (prov : provider, target : body, tdb1 : real, tdb2 : real) : state_km =
    let
      val b = normalizeBody target
    in
      case prov of
        BuiltInEpv00 =>
          (case b of
             SolarSystemBarycenter => zeroState
           | Earth =>
               let
                 val {barycentric, ...} = epv00Pair (tdb1, tdb2)
               in
                 {
                   posKm = AstroConst.vecScale (auKm, #pos barycentric),
                   velKmS = AstroConst.vecScale (auKm / daySec, #vel barycentric)
                 }
               end
           | EarthMoonBarycenter =>
               let
                 val {barycentric, ...} = epv00Pair (tdb1, tdb2)
               in
                 {
                   posKm = AstroConst.vecScale (auKm, #pos barycentric),
                   velKmS = AstroConst.vecScale (auKm / daySec, #vel barycentric)
                 }
               end
           | Sun =>
               let
                 val {heliocentric, barycentric} = epv00Pair (tdb1, tdb2)
                 val sunPosAu = AstroConst.vecSub (#pos barycentric, #pos heliocentric)
                 val sunVelAuD = AstroConst.vecSub (#vel barycentric, #vel heliocentric)
               in
                 {
                   posKm = AstroConst.vecScale (auKm, sunPosAu),
                   velKmS = AstroConst.vecScale (auKm / daySec, sunVelAuD)
                 }
               end
           | _ => unsupportedErr ("AstroEphem.stateRelative", "BuiltInEpv00 supports Sun, Earth, EarthMoonBarycenter, and SolarSystemBarycenter only"))
      | BuiltInFull =>
          (case b of
             SolarSystemBarycenter => zeroState
           | Sun => evalVsop87eIcrsKm (AstroVsop87Data.Sun, tdb1, tdb2)
           | Mercury => evalVsop87eIcrsKm (AstroVsop87Data.Mercury, tdb1, tdb2)
           | MercuryBarycenter => evalVsop87eIcrsKm (AstroVsop87Data.Mercury, tdb1, tdb2)
           | Venus => evalVsop87eIcrsKm (AstroVsop87Data.Venus, tdb1, tdb2)
           | VenusBarycenter => evalVsop87eIcrsKm (AstroVsop87Data.Venus, tdb1, tdb2)
           | Earth => evalVsop87eIcrsKm (AstroVsop87Data.Earth, tdb1, tdb2)
           | Moon =>
               let
                 val ear = evalVsop87eIcrsKm (AstroVsop87Data.Earth, tdb1, tdb2)
                 val moonGeo = evalElp2000IcrsKm (tdb1, tdb2)
               in
                 addState (ear, moonGeo)
               end
           | EarthMoonBarycenter =>
               let
                 val ear = evalVsop87eIcrsKm (AstroVsop87Data.Earth, tdb1, tdb2)
                 val moonGeo = evalElp2000IcrsKm (tdb1, tdb2)
               in
                 addState (ear, scaleState (moonEmbFactor, moonGeo))
               end
           | Mars => evalVsop87eIcrsKm (AstroVsop87Data.Mars, tdb1, tdb2)
           | MarsBarycenter => evalVsop87eIcrsKm (AstroVsop87Data.Mars, tdb1, tdb2)
           | Jupiter => evalVsop87eIcrsKm (AstroVsop87Data.Jupiter, tdb1, tdb2)
           | JupiterBarycenter => evalVsop87eIcrsKm (AstroVsop87Data.Jupiter, tdb1, tdb2)
           | Saturn => evalVsop87eIcrsKm (AstroVsop87Data.Saturn, tdb1, tdb2)
           | SaturnBarycenter => evalVsop87eIcrsKm (AstroVsop87Data.Saturn, tdb1, tdb2)
           | Uranus => evalVsop87eIcrsKm (AstroVsop87Data.Uranus, tdb1, tdb2)
           | UranusBarycenter => evalVsop87eIcrsKm (AstroVsop87Data.Uranus, tdb1, tdb2)
           | Neptune => evalVsop87eIcrsKm (AstroVsop87Data.Neptune, tdb1, tdb2)
           | NeptuneBarycenter => evalVsop87eIcrsKm (AstroVsop87Data.Neptune, tdb1, tdb2)
           | Pluto =>
               addState (
                 evalVsop87eIcrsKm (AstroVsop87Data.Sun, tdb1, tdb2),
                 evalPlutoHelioIcrsKm (tdb1, tdb2))
           | PlutoBarycenter =>
               addState (
                 evalVsop87eIcrsKm (AstroVsop87Data.Sun, tdb1, tdb2),
                 evalPlutoHelioIcrsKm (tdb1, tdb2))
           | NaifId _ => unsupportedErr ("AstroEphem.stateRelative", "unsupported NAIF body ID for BuiltInFull"))
      | SpkStack ks => spkChainState (ks, bodyToNaifId target, 0, tdb1, tdb2)
      | JplDe k =>
          (case b of
             SolarSystemBarycenter => zeroState
           | Mercury => evalJplDeBody (k, 0, tdb1, tdb2)
           | MercuryBarycenter => evalJplDeBody (k, 0, tdb1, tdb2)
           | Venus => evalJplDeBody (k, 1, tdb1, tdb2)
           | VenusBarycenter => evalJplDeBody (k, 1, tdb1, tdb2)
           | EarthMoonBarycenter => evalJplDeBody (k, 2, tdb1, tdb2)
           | Mars => evalJplDeBody (k, 3, tdb1, tdb2)
           | MarsBarycenter => evalJplDeBody (k, 3, tdb1, tdb2)
           | Jupiter => evalJplDeBody (k, 4, tdb1, tdb2)
           | JupiterBarycenter => evalJplDeBody (k, 4, tdb1, tdb2)
           | Saturn => evalJplDeBody (k, 5, tdb1, tdb2)
           | SaturnBarycenter => evalJplDeBody (k, 5, tdb1, tdb2)
           | Uranus => evalJplDeBody (k, 6, tdb1, tdb2)
           | UranusBarycenter => evalJplDeBody (k, 6, tdb1, tdb2)
           | Neptune => evalJplDeBody (k, 7, tdb1, tdb2)
           | NeptuneBarycenter => evalJplDeBody (k, 7, tdb1, tdb2)
           | Pluto => evalJplDeBody (k, 8, tdb1, tdb2)
           | PlutoBarycenter => evalJplDeBody (k, 8, tdb1, tdb2)
           | Sun => evalJplDeBody (k, 10, tdb1, tdb2)
           | Earth =>
               let
                 val emb = evalJplDeBody (k, 2, tdb1, tdb2)
                 val moonGeo = evalJplDeBody (k, 9, tdb1, tdb2)
                 val emrat = #emrat (#info k)
               in
                 subState (emb, scaleState (1.0 / (1.0 + emrat), moonGeo))
               end
           | Moon =>
               let
                 val emb = evalJplDeBody (k, 2, tdb1, tdb2)
                 val moonGeo = evalJplDeBody (k, 9, tdb1, tdb2)
                 val emrat = #emrat (#info k)
               in
                 addState (emb, scaleState (emrat / (1.0 + emrat), moonGeo))
               end
           | NaifId _ => unsupportedErr ("AstroEphem.stateRelative", "unsupported NAIF body ID for JplDe"))
    end

  fun stateRelativeToRoot (prov : provider, rootId : int, target : body, tdb1 : real, tdb2 : real) : state_km =
    case prov of
      SpkStack ks => spkChainState (ks, bodyToNaifId target, rootId, tdb1, tdb2)
    | _ => barycentricStateKm (prov, target, tdb1, tdb2)

  (* ---- Relativistic Aberration & Solar Deflection ---- *)

  (* ERFA iauLd: gravitational light deflection by the Sun for finite-distance bodies.
     p = unit(obs -> tgt), q = unit(sun -> tgt), e = unit(sun -> obs), emAu = |obs - sun| in AU. *)
  fun ldSun (p, q, e, emAu) =
    let
      val dlim = 1.0e~6 / Real.max (emAu * emAu, 1.0)
      val qpe = AstroConst.vecAdd (q, e)
      val qdqpe = AstroConst.vecDot (q, qpe)
      val w = (erfaSrs / emAu) / Real.max (qdqpe, dlim)
      val p1 = AstroConst.vecAdd (p, AstroConst.vecScale (w, AstroConst.vecCross (p, AstroConst.vecCross (e, q))))
      val (u, _) = AstroConst.vecUnit p1
    in
      u
    end

  fun ab (pnat, vBeta, sAu, bm1) =
    let
      val pdv = AstroConst.vecDot (pnat, vBeta)
      val w1 = 1.0 + pdv / (1.0 + bm1)
      val w2 = if sAu > 0.0 then erfaSrs / sAu else 0.0
      val term1 = AstroConst.vecScale (bm1, pnat)
      val term2 = AstroConst.vecScale (w1, vBeta)
      val term3 = AstroConst.vecScale (w2, AstroConst.vecSub (vBeta, AstroConst.vecScale (pdv, pnat)))
      val (ppr, _) = AstroConst.vecUnit (AstroConst.vecAdd (term1, AstroConst.vecAdd (term2, term3)))
    in
      ppr
    end

  fun applyApparentToState (prov : provider, rootId : int, target : body, obsState : state_km, relState : state_km, tdb1 : real, tdb2 : real) : state_km =
    let
      val distKm = AstroConst.vecNorm (#posKm relState)
    in
      if distKm <= 0.0 then relState
      else
        let
          val u0 = AstroConst.vecScale (1.0 / distKm, #posKm relState)
          val tgtNorm = normalizeBody target
          val (u1, sunDistAu) =
            case tgtNorm of
              Sun => (u0, 0.0)
            | SolarSystemBarycenter => (u0, 0.0)
            | _ =>
                let
                  val sunOpt =
                    (SOME (stateRelativeToRoot (prov, rootId, Sun, tdb1, tdb2)))
                    handle AstroError.Error {code = AstroError.MissingData, ...} => NONE
                in
                  case sunOpt of
                    NONE => (u0, 0.0)
                  | SOME sunState =>
                      let
                        val eVec = AstroConst.vecSub (#posKm obsState, #posKm sunState)
                        val eKm = AstroConst.vecNorm eVec
                        val qVec = AstroConst.vecAdd (#posKm relState, eVec)
                        val qKm = AstroConst.vecNorm qVec
                      in
                        if eKm > 1000.0 andalso qKm > 1000.0 then
                          let
                            val eAu = eKm / auKm
                            val eh = AstroConst.vecScale (1.0 / eKm, eVec)
                            val qh = AstroConst.vecScale (1.0 / qKm, qVec)
                          in
                            (ldSun (u0, qh, eh, eAu), eAu)
                          end
                        else (u0, 0.0)
                      end
                end
          val vBeta = AstroConst.vecScale (1.0 / cKmS, #velKmS obsState)
          val v2 = AstroConst.vecDot (vBeta, vBeta)
          val bm1 = Math.sqrt (Real.max (0.0, 1.0 - v2))
          val uApp = ab (u1, vBeta, sunDistAu, bm1)
        in
          {
            posKm = AstroConst.vecScale (distKm, uApp),
            velKmS = #velKmS relState
          }
        end
    end

  (* ---- State Relative & Sky Position ---- *)

  fun solveLightTimeTargetRoot (prov : provider, rootId : int, target : body, obsPosKm : AstroConst.vec3, tdbObs : AstroTime.t) : state_km * real =
    let
      val ctx = "AstroEphem.solveLightTime"
      fun iter (k, lt) =
        let
          val tEmit = AstroTime.addSeconds (tdbObs, ~lt)
          val (e1, e2) = AstroTime.toJd2 tEmit
          val tgt = stateRelativeToRoot (prov, rootId, target, e1, e2)
          val d = AstroConst.vecNorm (AstroConst.vecSub (#posKm tgt, obsPosKm))
          val ltNew = d / cKmS
          val _ =
            if Real.isFinite ltNew then ()
            else invalidArg (ctx, "non-finite light-time distance")
        in
          if k <= 1 orelse Real.abs (ltNew - lt) <= 1.0e~12 then (tgt, ltNew)
          else iter (k - 1, ltNew)
        end
    in
      iter (10, 0.0)
    end

  fun solveLightTimeTarget (prov : provider, target : body, obsPosKm : AstroConst.vec3, tdbObs : AstroTime.t) : state_km * real =
    solveLightTimeTargetRoot (prov, 0, target, obsPosKm, tdbObs)

  fun stateRelative prov {target, observer, time, mode} =
    let
      val tdbTime =
        if AstroTime.scaleOf time = AstroTime.TDB then time
        else AstroTime.convert AstroTime.defaultContext AstroTime.TDB time
      val (tdb1, tdb2) = AstroTime.toJd2 tdbTime
      val tgtNorm = normalizeBody target
      val obsNorm = normalizeBody observer
    in
      case prov of
        SpkStack ks =>
          let
            val tgtId = bodyToNaifId target
            val obsId = bodyToNaifId observer
          in
            case mode of
              Geometric =>
                let
                  val rel = spkChainState (ks, tgtId, obsId, tdb1, tdb2)
                  val lt = AstroConst.vecNorm (#posKm rel) / cKmS
                in
                  {state = rel, lightTimeSec = lt}
                end
            | LightTime =>
                let
                  val rootId = spkRootForPair (ks, tgtId, obsId, tdb1, tdb2)
                  val obsState = spkChainState (ks, obsId, rootId, tdb1, tdb2)
                  val (tgtState, lt) = solveLightTimeTargetRoot (prov, rootId, target, #posKm obsState, tdbTime)
                in
                  {state = subState (tgtState, obsState), lightTimeSec = lt}
                end
            | Apparent =>
                let
                  val rootId = spkRootForPair (ks, tgtId, obsId, tdb1, tdb2)
                  val obsState = spkChainState (ks, obsId, rootId, tdb1, tdb2)
                  val (tgtState, lt) = solveLightTimeTargetRoot (prov, rootId, target, #posKm obsState, tdbTime)
                  val relLt = subState (tgtState, obsState)
                  val relApp = applyApparentToState (prov, rootId, target, obsState, relLt, tdb1, tdb2)
                in
                  {state = relApp, lightTimeSec = lt}
                end
          end
      | _ =>
          (case (prov, mode, tgtNorm, obsNorm) of
             (BuiltInFull, Geometric, Moon, Earth) =>
               let
                 val rel = evalElp2000IcrsKm (tdb1, tdb2)
               in
                 {state = rel, lightTimeSec = AstroConst.vecNorm (#posKm rel) / cKmS}
               end
           | (BuiltInFull, Geometric, Earth, Moon) =>
               let
                 val rel = scaleState (~1.0, evalElp2000IcrsKm (tdb1, tdb2))
               in
                 {state = rel, lightTimeSec = AstroConst.vecNorm (#posKm rel) / cKmS}
               end
           | (JplDe k, Geometric, Moon, Earth) =>
               let
                 val rel = evalJplDeBody (k, 9, tdb1, tdb2)
               in
                 {state = rel, lightTimeSec = AstroConst.vecNorm (#posKm rel) / cKmS}
               end
           | (JplDe k, Geometric, Earth, Moon) =>
               let
                 val rel = scaleState (~1.0, evalJplDeBody (k, 9, tdb1, tdb2))
               in
                 {state = rel, lightTimeSec = AstroConst.vecNorm (#posKm rel) / cKmS}
               end
           | _ =>
               let
                 val obsState = barycentricStateKm (prov, observer, tdb1, tdb2)
               in
                 case mode of
                   Geometric =>
                     let
                       val tgtState = barycentricStateKm (prov, target, tdb1, tdb2)
                       val rel = subState (tgtState, obsState)
                       val lt = AstroConst.vecNorm (#posKm rel) / cKmS
                     in
                       {state = rel, lightTimeSec = lt}
                     end
                 | LightTime =>
                     let
                       val (tgtState, lt) = solveLightTimeTargetRoot (prov, 0, target, #posKm obsState, tdbTime)
                       val rel = subState (tgtState, obsState)
                     in
                       {state = rel, lightTimeSec = lt}
                     end
                 | Apparent =>
                     let
                       val (tgtState, lt) = solveLightTimeTargetRoot (prov, 0, target, #posKm obsState, tdbTime)
                       val relLt = subState (tgtState, obsState)
                       val relApp = applyApparentToState (prov, 0, target, obsState, relLt, tdb1, tdb2)
                     in
                       {state = relApp, lightTimeSec = lt}
                     end
               end)
    end

  fun observerStateGcrsKm (prov : provider, rootId : int, obsCtx : AstroFrame.obs_context, tdb1 : real, tdb2 : real) : state_km =
    let
      val earthBase = stateRelativeToRoot (prov, rootId, Earth, tdb1, tdb2)
    in
      case #location obsCtx of
        NONE => earthBase
      | SOME loc =>
          let
            val rItrsKm = AstroConst.vecScale (0.001, AstroFrame.geodeticToItrs loc)
            val omega = AstroConst.vec3 (0.0, 0.0, wfSiderealRadS)
            val vItrsKmS = AstroConst.vecCross (omega, rItrsKm)
            val c2tT = AstroConst.mat3Transpose (AstroFrame.c2tMatrix obsCtx)
            val topoOffset : state_km = {
              posKm = AstroConst.mat3Apply (c2tT, rItrsKm),
              velKmS = AstroConst.mat3Apply (c2tT, vItrsKmS)
            }
          in
            addState (earthBase, topoOffset)
          end
    end

  fun computeObsToTargetState (prov : provider, obsCtx : AstroFrame.obs_context, mode : light_time_mode, target : body)
      : state_km * state_km * real * real * real =
    let
      val ctx = "AstroEphem.skyPosition"
      val tdbTime =
        if AstroTime.scaleOf (#time obsCtx) = AstroTime.TDB then #time obsCtx
        else AstroTime.convert (#timeCtx obsCtx) AstroTime.TDB (#time obsCtx)
      val (tdb1, tdb2) = AstroTime.toJd2 tdbTime
      val rootId =
        case prov of
          SpkStack ks => spkRootForPair (ks, bodyToNaifId target, 399, tdb1, tdb2)
        | _ => 0
      val obsState = observerStateGcrsKm (prov, rootId, obsCtx, tdb1, tdb2)
      val (relState, lt) =
        case mode of
          Geometric =>
            let
              val tgtState = stateRelativeToRoot (prov, rootId, target, tdb1, tdb2)
              val rel = subState (tgtState, obsState)
            in
              (rel, AstroConst.vecNorm (#posKm rel) / cKmS)
            end
        | LightTime =>
            let
              val (tgtState, lt0) = solveLightTimeTargetRoot (prov, rootId, target, #posKm obsState, tdbTime)
            in
              (subState (tgtState, obsState), lt0)
            end
        | Apparent =>
            let
              val (tgtState, lt0) = solveLightTimeTargetRoot (prov, rootId, target, #posKm obsState, tdbTime)
              val relLt = subState (tgtState, obsState)
            in
              (applyApparentToState (prov, rootId, target, obsState, relLt, tdb1, tdb2), lt0)
            end
      val distKm = AstroConst.vecNorm (#posKm relState)
      val _ = if distKm <= 0.0 then singularErr (ctx, "observer coincides with target body") else ()
    in
      (obsState, relState, lt, tdb1, tdb2)
    end

  fun skyPosition prov obsCtx mode target =
    let
      val (_, relState, lt, _, _) = computeObsToTargetState (prov, obsCtx, mode, target)
      val (u, distKm) = AstroConst.vecUnit (#posKm relState)
      val {lon, lat} = AstroConst.unitToSpherical u
      val distAu = distKm / auKm
    in
      {
        coord = {
          frame = AstroFrame.GCRS,
          lon = lon,
          lat = lat,
          distancePc = SOME (distAu / pcToAu)
        },
        distanceAu = distAu,
        lightTimeSec = lt
      }
    end

  (* ---- Physical Ephemerides ---- *)

  fun bodyRadiusKm b =
    case normalizeBody b of
      Sun => SOME sunRadiusKm
    | Mercury => SOME 2439.7
    | MercuryBarycenter => SOME 2439.7
    | Venus => SOME 6051.8
    | VenusBarycenter => SOME 6051.8
    | Earth => SOME 6371.0
    | Moon => SOME moonRadiusKm
    | Mars => SOME 3389.5
    | MarsBarycenter => SOME 3389.5
    | Jupiter => SOME 69911.0
    | JupiterBarycenter => SOME 69911.0
    | Saturn => SOME 58232.0
    | SaturnBarycenter => SOME 58232.0
    | Uranus => SOME 25362.0
    | UranusBarycenter => SOME 25362.0
    | Neptune => SOME 24622.0
    | NeptuneBarycenter => SOME 24622.0
    | Pluto => SOME 1188.3
    | PlutoBarycenter => SOME 1188.3
    | _ => NONE

  fun log10 x = Math.ln x / ln10

  fun evalPoly (x : real, coeffs : real list) : real =
    List.foldr (fn (c, acc) => c + x * acc) 0.0 coeffs

  fun saturnRingTiltSinB (sunToSat : AstroConst.vec3, satToObs : AstroConst.vec3) : real =
    let
      (* Saturn IAU 2015 north pole at J2000: alpha0 = 40.589 deg, delta0 = 83.537 deg.
         Both Sun and observer must be on the same side of the ring plane (satToSun . pole and satToObs . pole same sign). *)
      val pole = AstroConst.sphericalToUnit {
        lon = AstroConst.deg 40.589,
        lat = AstroConst.deg 83.537
      }
      val (uSunToSat, _) = AstroConst.vecUnit sunToSat
      val (uObs, _) = AstroConst.vecUnit satToObs
      val bSun = ~(AstroConst.vecDot (uSunToSat, pole))
      val bObs = AstroConst.vecDot (uObs, pole)
    in
      if bSun * bObs <= 0.0 then 0.0
      else Math.sqrt (Real.abs (bSun * bObs))
    end

  fun computeApparentMag (b : body, rAu : real, deltaAu : real, phaseDeg : real, sunToTgt : AstroConst.vec3, tgtToObs : AstroConst.vec3) : real option =
    let
      val normB = normalizeBody b
    in
      case normB of
        Sun => SOME (~26.74 + 5.0 * log10 deltaAu)
      | Moon =>
          let
            val p4 = phaseDeg * phaseDeg * phaseDeg * phaseDeg
          in
            SOME (0.21 + 5.0 * log10 (rAu * deltaAu) + 0.026 * phaseDeg + 4.0e~9 * p4)
          end
      | Mercury =>
          let
            val phi = evalPoly (phaseDeg, [0.0, 6.3280e~2, ~1.6336e~3, 3.3644e~5, ~3.4265e~7, 1.6893e~9, ~3.0334e~12])
          in
            SOME (~0.613 + 5.0 * log10 (rAu * deltaAu) + phi)
          end
      | MercuryBarycenter => computeApparentMag (Mercury, rAu, deltaAu, phaseDeg, sunToTgt, tgtToObs)
      | Venus =>
          if phaseDeg >= 163.7 then
            (* Mallama & Hilton (2018) forward-scattering branch for 163.7 <= phase <= 179 deg *)
            SOME (236.05828 + 5.0 * log10 (rAu * deltaAu) - 2.81914 * phaseDeg + 8.39034e~3 * phaseDeg * phaseDeg)
          else
            let
              val phi = evalPoly (phaseDeg, [0.0, ~1.044e~3, 3.687e~4, ~2.814e~6, 8.938e~9])
            in
              SOME (~4.384 + 5.0 * log10 (rAu * deltaAu) + phi)
            end
      | VenusBarycenter => computeApparentMag (Venus, rAu, deltaAu, phaseDeg, sunToTgt, tgtToObs)
      | Mars =>
          let
            val phi = 0.02267 * phaseDeg - 0.0001302 * phaseDeg * phaseDeg
          in
            SOME (~1.601 + 5.0 * log10 (rAu * deltaAu) + phi)
          end
      | MarsBarycenter => computeApparentMag (Mars, rAu, deltaAu, phaseDeg, sunToTgt, tgtToObs)
      | Jupiter =>
          let
            val phi = ~3.7e~4 * phaseDeg + 6.16e~4 * phaseDeg * phaseDeg
          in
            SOME (~9.395 + 5.0 * log10 (rAu * deltaAu) + phi)
          end
      | JupiterBarycenter => computeApparentMag (Jupiter, rAu, deltaAu, phaseDeg, sunToTgt, tgtToObs)
      | Saturn =>
          let
            val sinB = saturnRingTiltSinB (sunToTgt, tgtToObs)
            val ringCorr = ~2.60 * sinB + 1.25 * sinB * sinB
            val phi = 0.044 * phaseDeg
          in
            SOME (~8.914 + 5.0 * log10 (rAu * deltaAu) + ringCorr + phi)
          end
      | SaturnBarycenter => computeApparentMag (Saturn, rAu, deltaAu, phaseDeg, sunToTgt, tgtToObs)
      | Uranus =>
          SOME (~7.110 + 5.0 * log10 (rAu * deltaAu) + 6.587e~3 * phaseDeg)
      | UranusBarycenter => computeApparentMag (Uranus, rAu, deltaAu, phaseDeg, sunToTgt, tgtToObs)
      | Neptune =>
          SOME (~7.00 + 5.0 * log10 (rAu * deltaAu) + 7.944e~3 * phaseDeg)
      | NeptuneBarycenter => computeApparentMag (Neptune, rAu, deltaAu, phaseDeg, sunToTgt, tgtToObs)
      | Pluto =>
          SOME (~1.00 + 5.0 * log10 (rAu * deltaAu) + 0.041 * phaseDeg)
      | PlutoBarycenter => computeApparentMag (Pluto, rAu, deltaAu, phaseDeg, sunToTgt, tgtToObs)
      | _ => NONE
    end

  fun vecAngleRad (a : AstroConst.vec3, b : AstroConst.vec3) : real =
    let
      val na = AstroConst.vecNorm a
      val nb = AstroConst.vecNorm b
    in
      if na <= 0.0 orelse nb <= 0.0 then 0.0
      else
        let
          val ua = AstroConst.vecScale (1.0 / na, a)
          val ub = AstroConst.vecScale (1.0 / nb, b)
          val c = AstroConst.vecNorm (AstroConst.vecCross (ua, ub))
          val d = AstroConst.vecDot (ua, ub)
        in
          Math.atan2 (c, d)
        end
    end

  fun physicalEphem prov obsCtx target =
    let
      val (obsState, relObsTgt, lt, tdb1, tdb2) = computeObsToTargetState (prov, obsCtx, LightTime, target)
      val obsToTgt = #posKm relObsTgt
      val distKm = AstroConst.vecNorm obsToTgt
      val deltaAu = distKm / auKm
      val normTgt = normalizeBody target
      val angDiamRad =
        case bodyRadiusKm target of
          SOME rKm => 2.0 * Math.atan2 (rKm, distKm)
        | NONE => 0.0
    in
      if normTgt = Sun then
        {
          elongation = AstroConst.rad 0.0,
          phaseAngle = AstroConst.rad 0.0,
          illuminatedFraction = 1.0,
          angularDiameter = AstroConst.rad angDiamRad,
          apparentMag = computeApparentMag (Sun, 1.0, deltaAu, 0.0, obsToTgt, AstroConst.vecScale (~1.0, obsToTgt))
        }
      else
        let
          val rootId =
            case prov of
              SpkStack ks => spkRootForPair (ks, bodyToNaifId target, 399, tdb1, tdb2)
            | _ => 0
          val tdbTime = AstroTime.fromJd2 (AstroTime.TDB, tdb1, tdb2)
          val tEmit = AstroTime.addSeconds (tdbTime, ~lt)
          val (e1, e2) = AstroTime.toJd2 tEmit
          val tgtPos = AstroConst.vecAdd (#posKm obsState, obsToTgt)
          val sunAtObs = stateRelativeToRoot (prov, rootId, Sun, tdb1, tdb2)
          val sunAtEmit = stateRelativeToRoot (prov, rootId, Sun, e1, e2)
          val obsToSun = AstroConst.vecSub (#posKm sunAtObs, #posKm obsState)
          val el = vecAngleRad (obsToSun, obsToTgt)
          val tgtToSun = AstroConst.vecSub (#posKm sunAtEmit, tgtPos)
          val tgtToObs = AstroConst.vecScale (~1.0, obsToTgt)
          val ph = vecAngleRad (tgtToSun, tgtToObs)
          val illum = 0.5 * (1.0 + Math.cos ph)
          val sunToTgt = AstroConst.vecSub (tgtPos, #posKm sunAtEmit)
          val rSunTgtAu = AstroConst.vecNorm sunToTgt / auKm
          val appMag =
            if rSunTgtAu > 0.0 then
              computeApparentMag (target, rSunTgtAu, deltaAu, ph * radToDeg, sunToTgt, tgtToObs)
            else NONE
        in
          {
            elongation = AstroConst.rad el,
            phaseAngle = AstroConst.rad ph,
            illuminatedFraction = illum,
            angularDiameter = AstroConst.rad angDiamRad,
            apparentMag = appMag
          }
        end
    end

  (* ---- Root-Finding Utilities via Optimize.brent / Optimize.brentMin ---- *)

  fun brentRoot (f : real -> real, a0 : real, b0 : real, tol : real, maxIter : int) : real =
    let
      val fa0 = f a0
      val fb0 = f b0
    in
      if Real.== (fa0, 0.0) then a0
      else if Real.== (fb0, 0.0) then b0
      else if fa0 * fb0 > 0.0 then 0.5 * (a0 + b0)
      else #root (Optimize.brent {f = f, a = a0, b = b0, tol = tol, maxIter = maxIter})
    end

  fun brentMinimize (f : real -> real, ax : real, bx : real, tol : real, maxIter : int) : real * real =
    let
      val r = Optimize.brentMin {f = f, a = ax, b = bx, tol = tol, maxIter = maxIter}
    in
      (#argMin r, #value r)
    end

  (* ---- Rise / Set / Transit ---- *)

  fun topocentricAltAzHa (prov : provider, obsCtx : AstroFrame.obs_context, loc : AstroFrame.earth_location, target : body, tm : AstroTime.t)
      : {altGeomRad : real, azRad : real, haRad : real, distKm : real} =
    let
      val ctxT : AstroFrame.obs_context = {
        time = tm,
        timeCtx = #timeCtx obsCtx,
        location = SOME loc,
        weather = AstroFrame.vacuumWeather,
        nutation = #nutation obsCtx
      }
      val (_, relState, _, _, _) = computeObsToTargetState (prov, ctxT, Apparent, target)
      val (uGcrs, distKm) = AstroConst.vecUnit (#posKm relState)
      val uItrs = AstroConst.mat3Apply (AstroFrame.c2tMatrix ctxT, uGcrs)
      val elong = AstroConst.toRad (#lon loc)
      val phi = AstroConst.toRad (#lat loc)
      val uHd = AstroConst.mat3Apply (AstroConst.mat3RotZ (AstroConst.rad elong), uItrs)
      val ha = AstroConst.toRad (AstroConst.wrapPi (AstroConst.rad (Math.atan2 (~(#y uHd), #x uHd))))
      val sp = Math.sin phi
      val cp = Math.cos phi
      val xa = ~sp * #x uHd + cp * #z uHd
      val ya = #y uHd
      val za = cp * #x uHd + sp * #z uHd
      val rAz = hypot2 (xa, ya)
      val az =
        if Real.== (rAz, 0.0) then 0.0
        else AstroConst.toRad (AstroConst.wrap2Pi (AstroConst.rad (Math.atan2 (ya, xa))))
      val alt = Math.atan2 (za, rAz)
    in
      {altGeomRad = alt, azRad = az, haRad = ha, distKm = distKm}
    end

  fun targetAltitudeRad (hor : horizon, b : body, distKm : real) : real =
    case hor of
      StandardRefracted =>
        (case normalizeBody b of
           Sun => (~50.0 / 60.0) * degToRad
         | Moon => (~34.0 / 60.0) * degToRad - Math.atan2 (moonRadiusKm, distKm)
         | _ => (~34.0 / 60.0) * degToRad)
    | CivilTwilight => ~6.0 * degToRad
    | NauticalTwilight => ~12.0 * degToRad
    | AstronomicalTwilight => ~18.0 * degToRad
    | CustomAltitude a => AstroConst.toRad a

  fun mergeSortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split lst =
        case lst of
          [] => ([], [])
        | [x] => ([x], [])
        | x :: y :: rest =>
            let val (l, r) = split rest
            in (x :: l, y :: r) end
      fun merge (xs, ys) =
        case (xs, ys) of
          ([], _) => ys
        | (_, []) => xs
        | (x :: xt, y :: yt) =>
            if cmp (x, y) = GREATER then y :: merge (xs, yt)
            else x :: merge (xt, ys)
      fun sort lst =
        case lst of
          [] => []
        | [x] => [x]
        | _ =>
            let val (l, r) = split lst
            in merge (sort l, sort r) end
    in
      sort xs
    end

  fun findRiseSetTransit prov obsCtx {body, horizon, start, stop} =
    let
      val ctx = "AstroEphem.findRiseSetTransit"
      val loc =
        case #location obsCtx of
          SOME l => l
        | NONE => missingErr (ctx, "observer earth_location is required")
      val timeCtx = #timeCtx obsCtx
      val spanSec = AstroTime.diffSeconds timeCtx (stop, start)
      val _ =
        if not (Real.isFinite spanSec) then invalidArg (ctx, "non-finite time bounds")
        else if spanSec < 0.0 then invalidArg (ctx, "start must be <= stop")
        else ()
    in
      if Real.== (spanSec, 0.0) then []
      else
        let
          val stepSec =
            if spanSec >= 600.0 then 600.0
            else Real.max (1.0, spanSec / 20.0)
          val rawSteps = spanSec / stepSec
          val _ =
            if not (Real.isFinite rawSteps) orelse rawSteps > 1000000.0 then
              limitErr (ctx, "search window exceeds maximum rise/set step limit")
            else ()
          val nSteps = Real.ceil rawSteps
          val dt = spanSec / Real.fromInt nSteps

          fun evalAtSec s =
            let
              val tm = AstroTime.addSeconds (start, s)
              val res = topocentricAltAzHa (prov, obsCtx, loc, body, tm)
              val h0 = targetAltitudeRad (horizon, body, #distKm res)
            in
              (s, tm, res, #altGeomRad res - h0)
            end

          fun wrapPiVal x = AstroConst.toRad (AstroConst.wrapPi (AstroConst.rad x))

          fun buildEvent (kind, sRoot) =
            let
              val tm = AstroTime.addSeconds (start, sRoot)
              val res = topocentricAltAzHa (prov, obsCtx, loc, body, tm)
            in
              (sRoot, {
                kind = kind,
                time = tm,
                azimuth = AstroConst.rad (#azRad res),
                altitude = AstroConst.rad (#altGeomRad res)
              })
            end

          fun scan (i, prevSample, acc) =
            if i >= nSteps then acc
            else
              let
                val (s0, _, r0, f0) = prevSample
                val s1 = if i + 1 = nSteps then spanSec else Real.fromInt (i + 1) * dt
                val curSample as (_, _, r1, f1) = evalAtSec s1
                val isLast = (i + 1 = nSteps)

                val acc1 =
                  if (f0 <= 0.0 andalso f1 > 0.0) orelse (isLast andalso f0 < 0.0 andalso Real.== (f1, 0.0)) then
                    let
                      val sRoot = brentRoot (fn s => #4 (evalAtSec s), s0, s1, 1.0e~4, 40)
                    in
                      buildEvent (Rise, sRoot) :: acc
                    end
                  else if (f0 >= 0.0 andalso f1 < 0.0) orelse (isLast andalso f0 > 0.0 andalso Real.== (f1, 0.0)) then
                    let
                      val sRoot = brentRoot (fn s => #4 (evalAtSec s), s0, s1, 1.0e~4, 40)
                    in
                      buildEvent (Set, sRoot) :: acc
                    end
                  else acc

                val ha0 = #haRad r0
                val ha1 = #haRad r1
                val acc2 =
                  if ((ha0 <= 0.0 andalso ha1 > 0.0) orelse (isLast andalso ha0 < 0.0 andalso Real.== (ha1, 0.0)))
                     andalso Real.abs (ha1 - ha0) < halfPi
                  then
                    let
                      val sRoot = brentRoot (fn s => #haRad (#3 (evalAtSec s)), s0, s1, 1.0e~4, 40)
                    in
                      buildEvent (UpperTransit, sRoot) :: acc1
                    end
                  else acc1

                val lha0 = wrapPiVal (ha0 - pi)
                val lha1 = wrapPiVal (ha1 - pi)
                val acc3 =
                  if ((lha0 <= 0.0 andalso lha1 > 0.0) orelse (isLast andalso lha0 < 0.0 andalso Real.== (lha1, 0.0)))
                     andalso Real.abs (lha1 - lha0) < halfPi
                  then
                    let
                      val sRoot = brentRoot (fn s => wrapPiVal (#haRad (#3 (evalAtSec s)) - pi), s0, s1, 1.0e~4, 40)
                    in
                      buildEvent (LowerTransit, sRoot) :: acc2
                    end
                  else acc2
              in
                scan (i + 1, curSample, acc3)
              end

          val rawEvents = scan (0, evalAtSec 0.0, [])
          val sorted = mergeSortBy (fn ((a, _), (b, _)) => Real.compare (a, b)) rawEvents
        in
          List.map #2 sorted
        end
    end

  (* ---- Lunar Phases ---- *)

  fun trueEclipticMatrix (timeCtx : AstroTime.context, tm : AstroTime.t) : AstroConst.mat3 =
    let
      val tt =
        if AstroTime.scaleOf tm = AstroTime.TT then tm
        else AstroTime.convert timeCtx AstroTime.TT tm
      val (tt1, tt2) = AstroTime.toJd2 tt
      val t = ((tt1 - dj00) + tt2) / djc
      val gamb = AstroConst.rad ((~0.052928 + (10.556378 + (0.4932044 + (~0.00031238 + (~0.000002788 + 0.0000000260 * t) * t) * t) * t) * t) * arcsecToRad)
      val phib = AstroConst.rad ((84381.412819 + (~46.811016 + (0.0511268 + (0.00053289 + (~0.000000440 + (~0.0000000176) * t) * t) * t) * t) * t) * arcsecToRad)
      val psib = (~0.041775 + (5038.481484 + (1.5584175 + (~0.00018522 + (~0.000026452 + (~0.0000000148) * t) * t) * t) * t) * t) * arcsecToRad
      val {dPsi, ...} = AstroFrame.nutation (AstroFrame.Iau2006_2000A, tt)
      val psi = psib + AstroConst.toRad dPsi
      val r0 = AstroConst.mat3RotZ gamb
      val r1 = AstroConst.mat3Mul (AstroConst.mat3RotX phib, r0)
    in
      AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.rad (~psi)), r1)
    end

  fun moonSunEclLonDiffRad (prov : provider, timeCtx : AstroTime.context, tm : AstroTime.t) : real =
    let
      val obsCtx : AstroFrame.obs_context = {
        time = tm,
        timeCtx = timeCtx,
        location = NONE,
        weather = AstroFrame.vacuumWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val (_, moonRel, _, _, _) = computeObsToTargetState (prov, obsCtx, Apparent, Moon)
      val (_, sunRel, _, _, _) = computeObsToTargetState (prov, obsCtx, Apparent, Sun)
      val eclMat = trueEclipticMatrix (timeCtx, tm)
      val mEcl = AstroConst.mat3Apply (eclMat, #posKm moonRel)
      val sEcl = AstroConst.mat3Apply (eclMat, #posKm sunRel)
      val mLon = Math.atan2 (#y mEcl, #x mEcl)
      val sLon = Math.atan2 (#y sEcl, #x sEcl)
    in
      mLon - sLon
    end

  fun nextMoonPhase prov timeCtx {phase, after} =
    let
      val targetRad =
        case phase of
          NewMoon => 0.0
        | FirstQuarter => halfPi
        | FullMoon => pi
        | LastQuarter => 1.5 * pi
      fun phaseErr days =
        let
          val tm = AstroTime.addDays (after, days)
          val d = moonSunEclLonDiffRad (prov, timeCtx, tm) - targetRad
        in
          AstroConst.toRad (AstroConst.wrapPi (AstroConst.rad d))
        end
      val e0 = phaseErr 0.0
    in
      if Real.abs e0 <= 1.0e~10 then after
      else
        let
          val stepDays = 0.5
          fun scan (dPrev, ePrev) =
            if dPrev > 36.0 then
              fail (AstroError.ConvergenceFailure, "AstroEphem.nextMoonPhase", "failed to bracket lunar phase within 36 days")
            else
              let
                val dNext = dPrev + stepDays
                val eNext = phaseErr dNext
              in
                if ePrev <= 0.0 andalso eNext >= 0.0 andalso (eNext - ePrev) < pi then
                  let
                    val rootDays = brentRoot (phaseErr, dPrev, dNext, 1.0e~10, 50)
                  in
                    AstroTime.addDays (after, Real.max (0.0, rootDays))
                  end
                else scan (dNext, eNext)
              end
        in
          scan (0.0, e0)
        end
    end

  (* ---- Solar & Lunar Eclipses (3D Shadow-Cone Geometry) ---- *)

  fun besselianAxisAndMoon (prov : provider, timeCtx : AstroTime.context, tm : AstroTime.t) =
    let
      val obsCtx : AstroFrame.obs_context = {
        time = tm,
        timeCtx = timeCtx,
        location = NONE,
        weather = AstroFrame.vacuumWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val tdbTime =
        if AstroTime.scaleOf tm = AstroTime.TDB then tm
        else AstroTime.convert timeCtx AstroTime.TDB tm
      val (tdb1, tdb2) = AstroTime.toJd2 tdbTime
      val earth = barycentricStateKm (prov, Earth, tdb1, tdb2)
      val (sunTgt, _) = solveLightTimeTarget (prov, Sun, #posKm earth, tdbTime)
      val (moonTgt, _) = solveLightTimeTarget (prov, Moon, #posKm earth, tdbTime)
      val rS = AstroConst.vecSub (#posKm sunTgt, #posKm earth)
      val vS = AstroConst.vecSub (#velKmS sunTgt, #velKmS earth)
      val rM = AstroConst.vecSub (#posKm moonTgt, #posKm earth)
      val vM = AstroConst.vecSub (#velKmS moonTgt, #velKmS earth)
      val c2i = AstroFrame.c2iMatrix obsCtx
      val poleGcrs = AstroConst.mat3Apply (AstroConst.mat3Transpose c2i, AstroConst.vec3 (0.0, 0.0, 1.0))
    in
      {rS = rS, vS = vS, rM = rM, vM = vM, poleGcrs = poleGcrs}
    end

  fun solarShadowCoords (prov, timeCtx, tm) =
    let
      val {rS, vS, rM, vM, poleGcrs} = besselianAxisAndMoon (prov, timeCtx, tm)
      val g = AstroConst.vecSub (rS, rM)
      val (aAxis, gDist) = AstroConst.vecUnit g
      val zM = AstroConst.vecDot (rM, aAxis)
      val zS = AstroConst.vecDot (rS, aAxis)
      val dVec = AstroConst.vecSub (rM, AstroConst.vecScale (zM, aAxis))
      val dKm = AstroConst.vecNorm dVec
      val iAxis0 = AstroConst.vecCross (poleGcrs, aAxis)
      val (iAxis, _) = AstroConst.vecUnit iAxis0
      val jAxis = AstroConst.vecCross (aAxis, iAxis)
      val xRe = AstroConst.vecDot (rM, iAxis) / earthEqRadiusKm
      val yRe = AstroConst.vecDot (rM, jAxis) / earthEqRadiusKm
      (* Exact Besselian fundamental-plane shadow velocity: d(rM - zM * aAxis)/dt projected onto (i, j) *)
      val ratio = zM / gDist
      val vShadow = AstroConst.vecSub (
        AstroConst.vecScale (1.0 + ratio, vM),
        AstroConst.vecScale (ratio, vS))
      val vxRe = AstroConst.vecDot (vShadow, iAxis) / earthEqRadiusKm
      val vyRe = AstroConst.vecDot (vShadow, jAxis) / earthEqRadiusKm
    in
      {
        dKm = dKm,
        xRe = xRe,
        yRe = yRe,
        vxRe = vxRe,
        vyRe = vyRe,
        zM = zM,
        zS = zS,
        gDist = gDist,
        aAxis = aAxis,
        iAxis = iAxis,
        jAxis = jAxis,
        poleGcrs = poleGcrs
      }
    end

  fun evaluateSolarEclipse (prov : provider, timeCtx : AstroTime.context, nmTime : AstroTime.t) : eclipse_event option =
    let
      val c0 = solarShadowCoords (prov, timeCtx, nmTime)
    in
      if #dKm c0 > 3.0 * earthEqRadiusKm * 4.0 then NONE
      else
        let
          fun distSqDays d =
            let
              val tm = AstroTime.addDays (nmTime, d)
              val c = solarShadowCoords (prov, timeCtx, tm)
            in
              #xRe c * #xRe c + #yRe c * #yRe c
            end
          val (dMin, _) = brentMinimize (distSqDays, ~0.25, 0.25, 1.0e~9, 45)
          val tMax = AstroTime.addDays (nmTime, dMin)
          val c = solarShadowCoords (prov, timeCtx, tMax)
          val absGamma = hypot2 (#xRe c, #yRe c)
          val gamma = if #yRe c < 0.0 then ~absGamma else absGamma

          (* NASA/Espenak lunar radius factors for penumbra and umbra *)
          val rMoonPen = 0.2725076 * earthEqRadiusKm
          val rMoonUmb = 0.2722810 * earthEqRadiusKm
          val g = #gDist c
          val sinF1 = (sunRadiusKm + rMoonPen) / g
          val cosF1 = Math.sqrt (Real.max (0.0, 1.0 - sinF1 * sinF1))
          val tanF1 = sinF1 / cosF1
          val sinF2 = (sunRadiusKm - rMoonUmb) / g
          val cosF2 = Math.sqrt (Real.max (0.0, 1.0 - sinF2 * sinF2))
          val tanF2 = sinF2 / cosF2

          val l1 = (rMoonPen / cosF1 + #zM c * tanF1) / earthEqRadiusKm
          val l2 = (#zM c * tanF2 - rMoonUmb / cosF2) / earthEqRadiusKm
          val limbRe = 0.9972
        in
          if absGamma >= limbRe + l1 then NONE
          else if absGamma < limbRe then
            let
              val rhoZ = Math.sqrt (Real.max (0.0, 1.0 - absGamma * absGamma))
              val l2Surf = l2 - rhoZ * tanF2
              val kind =
                if l2 < 0.0 then SolarTotal
                else if l2Surf < 0.0 then SolarHybrid
                else SolarAnnular
              val zMSurf = #zM c - rhoZ * earthEqRadiusKm
              val zSSurf = #zS c - rhoZ * earthEqRadiusKm
              val mag =
                if zMSurf > 0.0 andalso zSSurf > 0.0 then
                  (rMoonUmb / zMSurf) / (sunRadiusKm / zSSurf)
                else 0.0
              (* Exact 3D rotational velocity of Earth's surface at greatest eclipse point *)
              val rSurf = AstroConst.vecAdd (
                AstroConst.vecAdd (
                  AstroConst.vecScale (#xRe c, #iAxis c),
                  AstroConst.vecScale (#yRe c, #jAxis c)),
                AstroConst.vecScale (rhoZ, #aAxis c))
              val vSurf = AstroConst.vecCross (AstroConst.vecScale (wfSiderealRadS, #poleGcrs c), rSurf)
              val vsx = AstroConst.vecDot (vSurf, #iAxis c)
              val vsy = AstroConst.vecDot (vSurf, #jAxis c)
              val relSpeedReS = hypot2 (#vxRe c - vsx, #vyRe c - vsy)
              val dur =
                if relSpeedReS > 1.0e~9 then SOME (2.0 * Real.abs l2Surf / relSpeedReS)
                else NONE
            in
              SOME {
                kind = kind,
                greatestTime = tMax,
                magnitude = mag,
                gamma = gamma,
                durationSec = dur
              }
            end
          else if l2 < 0.0 andalso absGamma < limbRe - l2 then
            let
              val mag =
                (rMoonUmb / #zM c) / (sunRadiusKm / #zS c)
            in
              SOME {
                kind = SolarTotal,
                greatestTime = tMax,
                magnitude = mag,
                gamma = gamma,
                durationSec = NONE
              }
            end
          else if l2 > 0.0 andalso absGamma < limbRe + l2 then
            let
              val mag =
                (rMoonUmb / #zM c) / (sunRadiusKm / #zS c)
            in
              SOME {
                kind = SolarAnnular,
                greatestTime = tMax,
                magnitude = mag,
                gamma = gamma,
                durationSec = NONE
              }
            end
          else
            let
              val mag = (l1 + limbRe - absGamma) / (l1 + l2)
            in
              SOME {
                kind = SolarPartial,
                greatestTime = tMax,
                magnitude = Real.max (0.0, mag),
                gamma = gamma,
                durationSec = NONE
              }
            end
        end
    end

  fun lunarShadowCoords (prov, timeCtx, tm) =
    let
      val {rS, vS, rM, vM, poleGcrs} = besselianAxisAndMoon (prov, timeCtx, tm)
      val (aAxis, dSun) = AstroConst.vecUnit (AstroConst.vecScale (~1.0, rS))
      val dMoonAlong = AstroConst.vecDot (rM, aAxis)
      val dVec = AstroConst.vecSub (rM, AstroConst.vecScale (dMoonAlong, aAxis))
      val dKm = AstroConst.vecNorm dVec
      val iAxis0 = AstroConst.vecCross (poleGcrs, aAxis)
      val (iAxis, _) = AstroConst.vecUnit iAxis0
      val jAxis = AstroConst.vecCross (aAxis, iAxis)
      val yKm = AstroConst.vecDot (rM, jAxis)
      val vRel = AstroConst.vecSub (vM, AstroConst.vecScale (~(dMoonAlong / dSun), vS))
      val vPerp = AstroConst.vecNorm (AstroConst.vecSub (vRel, AstroConst.vecScale (AstroConst.vecDot (vRel, aAxis), aAxis)))
    in
      {
        dKm = dKm,
        yKm = yKm,
        dMoon = dMoonAlong,
        dSun = dSun,
        vPerp = vPerp
      }
    end

  fun evaluateLunarEclipse (prov : provider, timeCtx : AstroTime.context, fmTime : AstroTime.t) : eclipse_event option =
    let
      val c0 = lunarShadowCoords (prov, timeCtx, fmTime)
    in
      if #dKm c0 > 40000.0 then NONE
      else
        let
          fun distSqDays d =
            let
              val tm = AstroTime.addDays (fmTime, d)
              val c = lunarShadowCoords (prov, timeCtx, tm)
            in
              #dKm c * #dKm c
            end
          val (dMin, _) = brentMinimize (distSqDays, ~0.25, 0.25, 1.0e~9, 45)
          val tMax = AstroTime.addDays (fmTime, dMin)
          val c = lunarShadowCoords (prov, timeCtx, tMax)
          val dKm = #dKm c
          val absGamma = dKm / earthEqRadiusKm
          val gamma = if #yKm c < 0.0 then ~absGamma else absGamma
          val rEarthEff = 1.012 * earthEqRadiusKm
          val rPen = rEarthEff + #dMoon c * (sunRadiusKm + rEarthEff) / #dSun c
          val rUmb = rEarthEff - #dMoon c * (sunRadiusKm - rEarthEff) / #dSun c
          val vPerp = #vPerp c
          fun chordDur limitR =
            if dKm >= limitR orelse vPerp <= 1.0e~9 then NONE
            else SOME (2.0 * Math.sqrt (limitR * limitR - dKm * dKm) / vPerp)
        in
          if dKm >= rPen + moonRadiusKm then NONE
          else if dKm <= rUmb - moonRadiusKm then
            SOME {
              kind = LunarTotal,
              greatestTime = tMax,
              magnitude = (rUmb + moonRadiusKm - dKm) / (2.0 * moonRadiusKm),
              gamma = gamma,
              durationSec = chordDur (rUmb - moonRadiusKm)
            }
          else if dKm < rUmb + moonRadiusKm then
            SOME {
              kind = LunarPartial,
              greatestTime = tMax,
              magnitude = (rUmb + moonRadiusKm - dKm) / (2.0 * moonRadiusKm),
              gamma = gamma,
              durationSec = chordDur (rUmb + moonRadiusKm)
            }
          else
            SOME {
              kind = LunarPenumbral,
              greatestTime = tMax,
              magnitude = (rPen + moonRadiusKm - dKm) / (2.0 * moonRadiusKm),
              gamma = gamma,
              durationSec = chordDur (rPen + moonRadiusKm)
            }
        end
    end

  fun findEclipses prov timeCtx {start, stop} =
    let
      val ctx = "AstroEphem.findEclipses"
      val spanDays = AstroTime.diffDays timeCtx (stop, start)
      val _ =
        if not (Real.isFinite spanDays) then invalidArg (ctx, "non-finite time bounds")
        else if spanDays < 0.0 then invalidArg (ctx, "start must be <= stop")
        else if spanDays > 3652500.0 then limitErr (ctx, "eclipse search window exceeds 10,000-year limit")
        else ()
      val scanStart = AstroTime.addDays (start, ~1.0)
      val scanStop = AstroTime.addDays (stop, 1.0)
      fun inWindow tm =
        AstroTime.compare timeCtx (tm, start) <> LESS andalso
        AstroTime.compare timeCtx (tm, stop) <> GREATER

      fun collect (phase, evalFn, cur, acc) =
        if AstroTime.compare timeCtx (cur, scanStop) = GREATER then acc
        else
          let
            val pTime = nextMoonPhase prov timeCtx {phase = phase, after = cur}
          in
            if AstroTime.compare timeCtx (pTime, scanStop) = GREATER then acc
            else
              let
                val acc' =
                  case evalFn (prov, timeCtx, pTime) of
                    SOME ev => if inWindow (#greatestTime ev) then ev :: acc else acc
                  | NONE => acc
              in
                collect (phase, evalFn, AstroTime.addDays (pTime, 20.0), acc')
              end
          end

      val solars = collect (NewMoon, evaluateSolarEclipse, scanStart, [])
      val lunars = collect (FullMoon, evaluateLunarEclipse, scanStart, [])
    in
      mergeSortBy
        (fn (a, b) => AstroTime.compare timeCtx (#greatestTime a, #greatestTime b))
        (solars @ lunars)
    end

  (* ---- Barycentric & Heliocentric Radial Velocity / Time Corrections ---- *)

  fun toTdbTime (obsCtx : AstroFrame.obs_context) =
    let
      val tm = #time obsCtx
    in
      if AstroTime.scaleOf tm = AstroTime.TDB then tm
      else AstroTime.convert (#timeCtx obsCtx) AstroTime.TDB tm
    end

  fun barycentricVelCorr prov obsCtx target =
    let
      val tdbTime = toTdbTime obsCtx
      val {state = earthState, ...} = stateRelative prov {
        target = Earth,
        observer = SolarSystemBarycenter,
        time = tdbTime,
        mode = Geometric
      }
    in
      AstroSpec.barycentricVelCorrFromState {
        earthBaryState = {posKm = #posKm earthState, velKmS = #velKmS earthState}
      } obsCtx target
    end

  fun heliocentricVelCorr prov obsCtx target =
    let
      val tdbTime = toTdbTime obsCtx
      val {state = earthState, ...} = stateRelative prov {
        target = Earth,
        observer = Sun,
        time = tdbTime,
        mode = Geometric
      }
    in
      AstroSpec.heliocentricVelCorrFromState {
        earthHelioState = {posKm = #posKm earthState, velKmS = #velKmS earthState}
      } obsCtx target
    end

  fun barycentricTimeCorr prov obsCtx target =
    let
      val tdbTime = toTdbTime obsCtx
      val {state = earthState, ...} = stateRelative prov {
        target = Earth,
        observer = SolarSystemBarycenter,
        time = tdbTime,
        mode = Geometric
      }
      val {state = sunState, ...} = stateRelative prov {
        target = Sun,
        observer = SolarSystemBarycenter,
        time = tdbTime,
        mode = Geometric
      }
    in
      AstroSpec.barycentricTimeCorrFromState {
        earthBaryPosKm = #posKm earthState,
        sunBaryPosKm = #posKm sunState
      } obsCtx target
    end
end
