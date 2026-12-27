(* TOML's four native temporal types bridged to lib/calendar (M1). *)

(* Implements: TOML_DATE_TIME *)
structure TomlDateTime :> TOML_DATE_TIME =
struct
  datatype offset_style =
      UtcZ
    | UnknownLocal
    | FixedOffset of int

  type offset_datetime = {
    instant : DateTime.instant,
    offset : offset_style
  }

  type local_datetime = DateTime.plain
  type local_date = CivilDate.t
  type local_time = TimeOfDay.t

  datatype temporal =
      OffsetDateTime of offset_datetime
    | LocalDateTime of local_datetime
    | LocalDate of local_date
    | LocalTime of local_time

  fun dtErr (cat, code, msg) =
    raise TomlPos.TomlError {
      category = cat,
      code = code,
      message = msg,
      span = TomlPos.emptySpan,
      context = NONE
    }

  fun offsetMinutes off =
    case off of
      UtcZ => 0
    | UnknownLocal => 0
    | FixedOffset m => m

  fun checkDateYear d =
    let
      val y = #year (CivilDate.toYmd d)
    in
      if y < 0 orelse y > 9999 then
        dtErr (TomlPos.DateTimeError, "DT01", "TOML date year must be in 0000..9999")
      else ()
    end

  fun checkOffset off =
    case off of
      UtcZ => ()
    | UnknownLocal => ()
    | FixedOffset m =>
        if m < ~1439 orelse m > 1439 then
          dtErr (TomlPos.DateTimeError, "DT02", "TOML timezone offset out of range (-23:59..+23:59)")
        else ()

  fun makeOffsetDateTime {date, time, offset} =
    let
      val () = checkDateYear date
      val () = checkOffset offset
      val plain = DateTime.makePlain (date, time)
      val offSec = offsetMinutes offset * 60
      val inst =
        DateTime.instantFromOffsetPlain (plain, offSec)
        handle CivilDate.CalendarError m => dtErr (TomlPos.DateTimeError, "DT03", m)
    in
      {instant = inst, offset = offset}
    end

  fun offsetToLocalPlain ({instant, offset} : offset_datetime) =
    (checkOffset offset;
     DateTime.instantToOffsetPlain (instant, offsetMinutes offset * 60))

  fun isDigit c = c >= #"0" andalso c <= #"9"
  fun digitVal c = Char.ord c - Char.ord #"0"

  fun parse2 (s, i) =
    if i + 2 > String.size s then NONE
    else
      let
        val c0 = String.sub (s, i)
        val c1 = String.sub (s, i + 1)
      in
        if isDigit c0 andalso isDigit c1 then SOME (digitVal c0 * 10 + digitVal c1)
        else NONE
      end

  fun parse4 (s, i) =
    if i + 4 > String.size s then NONE
    else
      let
        val c0 = String.sub (s, i)
        val c1 = String.sub (s, i + 1)
        val c2 = String.sub (s, i + 2)
        val c3 = String.sub (s, i + 3)
      in
        if isDigit c0 andalso isDigit c1 andalso isDigit c2 andalso isDigit c3 then
          SOME (((digitVal c0 * 10 + digitVal c1) * 10 + digitVal c2) * 10 + digitVal c3)
        else NONE
      end

  fun parseDateAt (s, i) : (CivilDate.t * int) =
    let
      val n = String.size s
      val () =
        if i + 10 > n orelse String.sub (s, i + 4) <> #"-" orelse String.sub (s, i + 7) <> #"-" then
          dtErr (TomlPos.DateTimeError, "DT04", "invalid TOML date syntax")
        else ()
    in
      case (parse4 (s, i), parse2 (s, i + 5), parse2 (s, i + 8)) of
        (SOME y, SOME m, SOME d) =>
          (case CivilDate.fromYmdOpt {year = y, month = m, day = d} of
             SOME cd => (cd, i + 10)
           | NONE => dtErr (TomlPos.DateTimeError, "DT05", "invalid Gregorian calendar date"))
      | _ => dtErr (TomlPos.DateTimeError, "DT04", "invalid TOML date digits")
    end

  (* Parses HH:MM[:SS[.frac]] starting at i; returns (TimeOfDay.t, nextIdx). *)
  fun parseTimeAt (ver : TomlConfig.version, s : string, i : int) : (TimeOfDay.t * int) =
    let
      val n = String.size s
      val () =
        if i + 5 > n orelse String.sub (s, i + 2) <> #":" then
          dtErr (TomlPos.DateTimeError, "DT06", "invalid TOML time syntax")
        else ()
      val (hh, mm) =
        case (parse2 (s, i), parse2 (s, i + 3)) of
          (SOME h, SOME m) => (h, m)
        | _ => dtErr (TomlPos.DateTimeError, "DT06", "invalid TOML time digits")
      val j = i + 5
      val (ss, ns, endIdx) =
        if j < n andalso String.sub (s, j) = #":" then
          let
            val sec =
              case parse2 (s, j + 1) of
                SOME v => v
              | NONE => dtErr (TomlPos.DateTimeError, "DT07", "invalid TOML time seconds")
            val k = j + 3
          in
            if k < n andalso String.sub (s, k) = #"." then
              let
                (* Require >= 1 fractional digit; keep first 9 digits, truncate rest! *)
                fun scanFrac (p, count, acc, scale) =
                  if p < n andalso isDigit (String.sub (s, p)) then
                    if count < 9 then
                      scanFrac (p + 1, count + 1, acc + digitVal (String.sub (s, p)) * scale, scale div 10)
                    else
                      scanFrac (p + 1, count + 1, acc, 0)
                  else
                    (count, acc, p)
                val (cnt, nano, pEnd) = scanFrac (k + 1, 0, 0, 100000000)
              in
                if cnt = 0 then
                  dtErr (TomlPos.DateTimeError, "DT08", "fractional second requires at least one digit")
                else
                  (sec, nano, pEnd)
              end
            else
              (sec, 0, k)
          end
        else
          (* Omitted seconds: allowed in TOML 1.1.0 only, and fractional part forbidden without seconds. *)
          if j < n andalso String.sub (s, j) = #"." then
            dtErr (TomlPos.DateTimeError, "DT08", "fractional seconds require explicit seconds")
          else
            case ver of
              TomlConfig.V1_1 => (0, 0, j)
            | TomlConfig.V1_0 =>
                dtErr (TomlPos.VersionError, "V101", "omitted seconds in time/datetime require TOML 1.1.0")
    in
      if hh > 23 orelse mm > 59 orelse ss > 59 then
        dtErr (TomlPos.DateTimeError, "DT09", "TOML time component out of range")
      else
        case TimeOfDay.fromHmsNanoOpt {hour = hh, minute = mm, second = ss, nanosecond = ns} of
          SOME t => (t, endIdx)
        | NONE => dtErr (TomlPos.DateTimeError, "DT09", "invalid TOML time")
    end

  fun parseOffsetAt (s : string, i : int) : (offset_style * int) =
    let
      val n = String.size s
    in
      if i >= n then dtErr (TomlPos.DateTimeError, "DT10", "missing timezone offset")
      else
        let
          val c = String.sub (s, i)
        in
          if c = #"Z" orelse c = #"z" then
            (UtcZ, i + 1)
          else if c = #"+" orelse c = #"-" then
            if i + 6 > n orelse String.sub (s, i + 3) <> #":" then
              dtErr (TomlPos.DateTimeError, "DT11", "invalid timezone offset syntax")
            else
              case (parse2 (s, i + 1), parse2 (s, i + 4)) of
                (SOME oh, SOME om) =>
                  if oh > 23 orelse om > 59 then
                    dtErr (TomlPos.DateTimeError, "DT12", "timezone offset out of range (00:00..23:59)")
                  else if c = #"-" andalso oh = 0 andalso om = 0 then
                    (UnknownLocal, i + 6)
                  else
                    let
                      val mins = oh * 60 + om
                    in
                      (FixedOffset (if c = #"-" then ~mins else mins), i + 6)
                    end
              | _ => dtErr (TomlPos.DateTimeError, "DT11", "invalid timezone offset digits")
          else
            dtErr (TomlPos.DateTimeError, "DT10", "expected Z or +/-HH:MM timezone offset")
        end
    end

  fun parseTemporal (ver : TomlConfig.version) (s : string) : temporal =
    let
      val n = String.size s
    in
      if n >= 5 andalso String.sub (s, 2) = #":" then
        let
          val (t, idx) = parseTimeAt (ver, s, 0)
        in
          if idx <> n then
            dtErr (TomlPos.DateTimeError, "DT13", "trailing characters after TOML local time")
          else
            LocalTime t
        end
      else if n >= 10 andalso String.sub (s, 4) = #"-" then
        let
          val (d, afterDate) = parseDateAt (s, 0)
        in
          if afterDate = n then
            LocalDate d
          else
            let
              val sep = String.sub (s, afterDate)
            in
              if sep <> #"T" andalso sep <> #"t" andalso sep <> #" " then
                dtErr (TomlPos.DateTimeError, "DT14", "invalid separator between date and time")
              else
                let
                  val (t, afterTime) = parseTimeAt (ver, s, afterDate + 1)
                in
                  if afterTime = n then
                    LocalDateTime (DateTime.makePlain (d, t))
                  else
                    let
                      val (off, afterOff) = parseOffsetAt (s, afterTime)
                    in
                      if afterOff <> n then
                        dtErr (TomlPos.DateTimeError, "DT15", "trailing characters after TOML offset date-time")
                      else
                        OffsetDateTime (makeOffsetDateTime {date = d, time = t, offset = off})
                    end
                end
            end
        end
      else
        dtErr (TomlPos.DateTimeError, "DT04", "invalid TOML temporal literal")
    end

  fun parseOffsetDateTime ver s =
    case parseTemporal ver s of
      OffsetDateTime dt => dt
    | _ => dtErr (TomlPos.DateTimeError, "DT16", "expected TOML offset date-time")

  fun parseLocalDateTime ver s =
    case parseTemporal ver s of
      LocalDateTime dt => dt
    | _ => dtErr (TomlPos.DateTimeError, "DT17", "expected TOML local date-time")

  fun parseLocalDate s =
    case parseTemporal TomlConfig.V1_1 s of
      LocalDate d => d
    | _ => dtErr (TomlPos.DateTimeError, "DT18", "expected TOML local date")

  fun parseLocalTime ver s =
    case parseTemporal ver s of
      LocalTime t => t
    | _ => dtErr (TomlPos.DateTimeError, "DT19", "expected TOML local time")

  fun pad2 n =
    if n < 10 then "0" ^ Int.toString n else Int.toString n

  fun pad4 n =
    let
      val s = Int.toString n
      val pad = 4 - String.size s
    in
      if pad <= 0 then s else CharVector.tabulate (pad, fn _ => #"0") ^ s
    end

  fun pad9 n =
    let
      val s = Int.toString n
      val pad = 9 - String.size s
    in
      if pad <= 0 then s else CharVector.tabulate (pad, fn _ => #"0") ^ s
    end

  fun formatFrac ns =
    if ns <= 0 then ""
    else
      let
        val raw = pad9 ns
        fun strip i =
          if i > 0 andalso String.sub (raw, i - 1) = #"0" then strip (i - 1) else i
        val len = strip (String.size raw)
      in
        "." ^ String.substring (raw, 0, len)
      end

  fun formatLocalDate d =
    let
      val {year, month, day} = CivilDate.toYmd d
      val () =
        if year < 0 orelse year > 9999 then
          dtErr (TomlPos.DateTimeError, "DT01", "TOML date year must be in 0000..9999")
        else ()
    in
      pad4 year ^ "-" ^ pad2 month ^ "-" ^ pad2 day
    end

  fun formatLocalTime t =
    let
      val {hour, minute, second, nanosecond} = TimeOfDay.toHmsNano t
    in
      pad2 hour ^ ":" ^ pad2 minute ^ ":" ^ pad2 second ^ formatFrac nanosecond
    end

  fun formatLocalDateTime p =
    formatLocalDate (DateTime.plainDate p) ^ "T" ^ formatLocalTime (DateTime.plainTime p)

  fun formatOffset off =
    (checkOffset off;
     case off of
       UtcZ => "Z"
     | UnknownLocal => "-00:00"
     | FixedOffset m =>
         let
           val sign = if m < 0 then "-" else "+"
           val am = if m < 0 then ~m else m
         in
           sign ^ pad2 (am div 60) ^ ":" ^ pad2 (am mod 60)
         end)

  fun formatOffsetDateTime (dt as {offset, ...} : offset_datetime) =
    let
      val plain = offsetToLocalPlain dt
    in
      formatLocalDateTime plain ^ formatOffset offset
    end

  fun formatTemporal t =
    case t of
      OffsetDateTime dt => formatOffsetDateTime dt
    | LocalDateTime p => formatLocalDateTime p
    | LocalDate d => formatLocalDate d
    | LocalTime tm => formatLocalTime tm

  fun compareOffsetStyle (a, b) =
    case (a, b) of
      (UtcZ, UtcZ) => EQUAL
    | (UtcZ, _) => LESS
    | (_, UtcZ) => GREATER
    | (UnknownLocal, UnknownLocal) => EQUAL
    | (UnknownLocal, _) => LESS
    | (_, UnknownLocal) => GREATER
    | (FixedOffset x, FixedOffset y) => Int.compare (x, y)

  fun equalOffset (a : offset_datetime, b : offset_datetime) =
    DateTime.compareInstant (#instant a, #instant b) = EQUAL
    andalso compareOffsetStyle (#offset a, #offset b) = EQUAL

  fun equalInstant (a : offset_datetime, b : offset_datetime) =
    DateTime.compareInstant (#instant a, #instant b) = EQUAL

  fun compareTemporal (a, b) =
    case (a, b) of
      (OffsetDateTime x, OffsetDateTime y) =>
        (case DateTime.compareInstant (#instant x, #instant y) of
           EQUAL => compareOffsetStyle (#offset x, #offset y)
         | ord => ord)
    | (OffsetDateTime _, _) => LESS
    | (_, OffsetDateTime _) => GREATER
    | (LocalDateTime x, LocalDateTime y) => DateTime.comparePlain (x, y)
    | (LocalDateTime _, _) => LESS
    | (_, LocalDateTime _) => GREATER
    | (LocalDate x, LocalDate y) => CivilDate.compare (x, y)
    | (LocalDate _, _) => LESS
    | (_, LocalDate _) => GREATER
    | (LocalTime x, LocalTime y) => TimeOfDay.compare (x, y)
end
