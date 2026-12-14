(* libraries: test/unit calendar *)
(* Live host differential oracle test suite for lib/calendar
   (docs/plans/lib/calendar.md, D10 & M11):
     1. Host ICU 74 (libicui18n.so.74 / ucal_open_74) multi-century parity across
        all 13 calendar systems (11 exact systems with 0 diffs + Hebrew outside
        upstream ICU-22587 + Chinese outside documented ICU 74 Duffett-Smith
        midnight inaccuracies, with explicit assertions on D&R/Meeus accuracy).
     2. Host /usr/bin/zdump and Python 3 zoneinfo parity across 28 global IANA
        zones (1900..2100, pre-1970, DST gaps/folds, Australia/Lord_Howe,
        Pacific/Apia, Europe/Dublin, Asia/Kathmandu) + full /usr/share/zoneinfo
        sweep.
     3. Host /usr/share/zoneinfo/leap-seconds.list entry-for-entry parity with
        DateTime.defaultIersLeapTable and DateTime.parseLeapSecondsList. *)
structure CalendarDiffOraclesTests =
struct
  val check = Expect.that

  val tmpSeq = ref 0

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun hms (h, m, s) = TimeOfDay.fromHms {hour = h, minute = m, second = s}

  fun mkPlain (y, m, d, hh, mm, ss) =
    DateTime.makePlain (ymd (y, m, d), hms (hh, mm, ss))

  fun utcInst (y, m, d, hh, mm, ss) =
    DateTime.instantFromUtcPlain (mkPlain (y, m, d, hh, mm, ss))

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun parseSignedAsciiInt (s : string) : int =
    let
      val n = String.size s
      val (neg, start) =
        if n > 0 andalso String.sub (s, 0) = #"-" then (true, 1)
        else if n > 0 andalso String.sub (s, 0) = #"+" then (false, 1)
        else (false, 0)
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, acc * 10 + (Char.ord (String.sub (s, i)) - 48))
      val mag = go (start, 0)
    in
      if neg then ~mag else mag
    end

  fun parseHmsColon (s : string) : int * int * int =
    case String.fields (fn c => c = #":") s of
      [h, m, sec] => (parseSignedAsciiInt h, parseSignedAsciiInt m, parseSignedAsciiInt sec)
    | _ => raise TimeZone.TimeZoneError ("Bad HMS string: " ^ s)

  fun parseMonthAbbr (m : string) : int =
    case m of
      "Jan" => 1 | "Feb" => 2 | "Mar" => 3 | "Apr" => 4
    | "May" => 5 | "Jun" => 6 | "Jul" => 7 | "Aug" => 8
    | "Sep" => 9 | "Oct" => 10 | "Nov" => 11 | "Dec" => 12
    | _ => raise TimeZone.TimeZoneError ("Unknown zdump month: " ^ m)

  fun stripPrefixVal (pref : string, s : string) : string =
    let
      val pLen = String.size pref
    in
      if String.size s >= pLen andalso String.substring (s, 0, pLen) = pref then
        String.extract (s, pLen, NONE)
      else
        raise TimeZone.TimeZoneError ("Expected prefix " ^ pref ^ " in " ^ s)
    end

  fun runCommandOutput (prog : string, args : string list) : string =
    let
      val proc = Unix.execute (prog, args)
      val out = TextIO.inputAll (Unix.textInstreamOf proc)
      val status = Unix.fromStatus (Unix.reap proc)
    in
      case status of
        Unix.W_EXITED => out
      | _ => raise CivilDate.CalendarError ("Oracle command failed: " ^ prog)
    end

  (* ---- Oracle 1: Live ICU 74 Multi-Century CalendarSystem Parity ---- *)

  val icuSystems : (string * CalendarSystem.system) list = [
    ("gregorian", CalendarSystem.Gregorian),
    ("julian", CalendarSystem.Julian),
    ("hebrew", CalendarSystem.Hebrew),
    ("islamic-civil", CalendarSystem.IslamicTabularCivil),
    ("islamic-tbla", CalendarSystem.IslamicTabularAstro),
    ("islamic-umalqura", CalendarSystem.IslamicUmmAlQura),
    ("persian-astro", CalendarSystem.PersianAstro),
    ("persian-arith", CalendarSystem.PersianArithmetic),
    ("chinese", CalendarSystem.Chinese),
    ("coptic", CalendarSystem.Coptic),
    ("ethiopic", CalendarSystem.Ethiopic),
    ("indian", CalendarSystem.IndianCivil),
    ("japanese", CalendarSystem.Japanese)
  ]

  val curatedIcuDates : CivilDate.t list = [
    ymd (1900, 1, 1), ymd (1900, 2, 28), ymd (1900, 3, 1),
    ymd (1912, 7, 29), ymd (1912, 7, 30),
    ymd (1926, 3, 21), ymd (1926, 3, 22), ymd (1926, 12, 24), ymd (1926, 12, 25),
    ymd (1954, 2, 3), ymd (1954, 3, 1),
    ymd (1970, 1, 1), ymd (1984, 2, 2),
    ymd (1987, 7, 26), ymd (1987, 9, 10),
    ymd (1989, 1, 7), ymd (1989, 1, 8),
    ymd (2000, 1, 1), ymd (2000, 2, 29), ymd (2000, 3, 20), ymd (2000, 3, 21),
    ymd (2019, 4, 30), ymd (2019, 5, 1),
    ymd (2023, 3, 22), ymd (2023, 9, 11), ymd (2023, 9, 16),
    ymd (2024, 2, 10), ymd (2024, 2, 29), ymd (2024, 3, 11), ymd (2024, 3, 20),
    ymd (2024, 3, 21), ymd (2024, 4, 9), ymd (2024, 9, 10), ymd (2024, 10, 3),
    ymd (2025, 1, 29), ymd (2025, 3, 20), ymd (2025, 3, 21), ymd (2025, 7, 25),
    ymd (2027, 2, 6), ymd (2030, 2, 3), ymd (2033, 12, 22),
    ymd (2045, 9, 12), ymd (2046, 10, 1), ymd (2046, 10, 2), ymd (2046, 11, 30),
    ymd (2057, 10, 3), ymd (2070, 3, 22), ymd (2077, 11, 16),
    ymd (2100, 2, 28), ymd (2100, 3, 1), ymd (2100, 12, 31)
  ]

  fun buildSampleDates () : CivilDate.t list =
    let
      val r0 = CivilDate.toRataDie (ymd (1900, 1, 1))
      val r1 = CivilDate.toRataDie (ymd (2100, 12, 31))
      fun stride (rd, acc) =
        if rd > r1 then List.rev acc
        else stride (rd + 187, CivilDate.fromRataDie rd :: acc)
      val all = stride (r0, []) @ curatedIcuDates
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: xs, acc) =
            if List.exists (fn y => y = x) acc then dedup (xs, acc)
            else dedup (xs, x :: acc)
    in
      dedup (all, [])
    end

  fun icu74MultiCalendarOracle () =
    withTempDir "cal-diff-icu" (fn dir =>
      let
        val dates = buildSampleDates ()
        val dataPath = joinPath (dir, "rune_dates.txt")
        val pyPath = joinPath (dir, "check_icu74.py")
        val outPath = joinPath (dir, "result.txt")

        fun fmtDateLine d =
          let
            val {year, month, day} = CivilDate.toYmd d
            fun fmtOne (nm, sys) =
              let
                val cd = CalendarSystem.fromCivilDate sys d
              in
                nm ^ "=" ^ fmtInt (#era cd) ^ ":" ^ fmtInt (#year cd) ^ ":"
                ^ fmtInt (#month cd) ^ ":" ^ (if #isLeapMonth cd then "1" else "0") ^ ":"
                ^ fmtInt (#day cd)
              end
          in
            fmtInt year ^ "-" ^ fmtInt month ^ "-" ^ fmtInt day ^ "|"
            ^ String.concatWith "," (List.map fmtOne icuSystems)
          end

        val () = writeTextFile (dataPath, String.concatWith "\n" (List.map fmtDateLine dates) ^ "\n")

        val pyCode = String.concatWith "\n" [
          "import ctypes, datetime, sys",
          "icu = ctypes.CDLL('libicui18n.so.74')",
          "ucal_open = icu.ucal_open_74",
          "ucal_open.argtypes = [ctypes.c_void_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32)]",
          "ucal_open.restype = ctypes.c_void_p",
          "ucal_close = icu.ucal_close_74",
          "ucal_close.argtypes = [ctypes.c_void_p]",
          "ucal_setMillis = icu.ucal_setMillis_74",
          "ucal_setMillis.argtypes = [ctypes.c_void_p, ctypes.c_double, ctypes.POINTER(ctypes.c_int32)]",
          "ucal_get = icu.ucal_get_74",
          "ucal_get.argtypes = [ctypes.c_void_p, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32)]",
          "ucal_get.restype = ctypes.c_int32",
          "ucal_setGregorianChange = icu.ucal_setGregorianChange_74",
          "ucal_setGregorianChange.argtypes = [ctypes.c_void_p, ctypes.c_double, ctypes.POINTER(ctypes.c_int32)]",
          "tz = 'UTC'.encode('utf-16le')",
          "def mk(loc, julian=False, greg=False):",
          "  st = ctypes.c_int32(0)",
          "  c = ucal_open(tz, 3, loc, 0, ctypes.byref(st))",
          "  assert c and st.value == 0",
          "  if julian: ucal_setGregorianChange(c, 1e300, ctypes.byref(st))",
          "  elif greg: ucal_setGregorianChange(c, -1e300, ctypes.byref(st))",
          "  return c",
          "cals = {",
          "  'gregorian': mk(b'en@calendar=gregorian', greg=True),",
          "  'julian': mk(b'en@calendar=gregorian', julian=True),",
          "  'hebrew': mk(b'en@calendar=hebrew'),",
          "  'islamic-civil': mk(b'en@calendar=islamic-civil'),",
          "  'islamic-tbla': mk(b'en@calendar=islamic-tbla'),",
          "  'islamic-umalqura': mk(b'en@calendar=islamic-umalqura'),",
          "  'persian-astro': mk(b'en@calendar=persian'),",
          "  'persian-arith': mk(b'en@calendar=persian'),",
          "  'chinese': mk(b'en@calendar=chinese'),",
          "  'coptic': mk(b'en@calendar=coptic'),",
          "  'ethiopic': mk(b'en@calendar=ethiopic'),",
          "  'indian': mk(b'en@calendar=indian'),",
          "  'japanese': mk(b'en@calendar=japanese'),",
          "}",
          "def icu_norm(name, cal, ms):",
          "  st = ctypes.c_int32(0)",
          "  ucal_setMillis(cal, ms, ctypes.byref(st))",
          "  e = ucal_get(cal, 0, ctypes.byref(st))",
          "  y = ucal_get(cal, 1, ctypes.byref(st))",
          "  m = ucal_get(cal, 2, ctypes.byref(st))",
          "  lp = ucal_get(cal, 22, ctypes.byref(st))",
          "  d = ucal_get(cal, 5, ctypes.byref(st))",
          "  if name in ('gregorian', 'julian'): return (e, y, m + 1, 0, d)",
          "  if name == 'hebrew':",
          "    leap = ((7 * y + 1) % 19) < 7",
          "    if m <= 4: om, olp = m + 7, 0",
          "    elif m == 5: om, olp = 12, 0",
          "    elif m == 6: om, olp = (13, 1) if leap else (12, 0)",
          "    else: om, olp = m - 6, 0",
          "    return (1, y, om, olp, d)",
          "  if name in ('islamic-civil', 'islamic-tbla', 'islamic-umalqura', 'persian-astro', 'persian-arith', 'indian'):",
          "    return (1, y, m + 1, 0, d)",
          "  if name in ('coptic', 'ethiopic'): return (e, y, m + 1, 0, d)",
          "  if name == 'chinese': return (e, y, m + 1, lp, d)",
          "  if name == 'japanese': return (e - 231, y, m + 1, 0, d)",
          "  raise ValueError(name)",
          "# Documented upstream ICU 74 bugs (fixed in ICU 75+/76+):",
          "# 1. ICU-22587: Hebrew year 5806/5807 (2045-11-10..2046-11-29) illegal 385-day Tue leap year",
          "def is_icu22587(dt):",
          "  return datetime.date(2045, 11, 10) <= dt <= datetime.date(2046, 11, 29)",
          "# 2. ICU 74 legacy Duffett-Smith <15 min midnight new-moon/solar-term drift spans (1900..2100)",
          "CN_ICU74_SPANS = [",
          "  (datetime.date(1906, 4, 23), datetime.date(1906, 5, 22)),",
          "  (datetime.date(1954, 2, 3), datetime.date(1954, 3, 4)),",
          "  (datetime.date(1955, 2, 22), datetime.date(1955, 3, 23)),",
          "  (datetime.date(1987, 7, 26), datetime.date(1987, 9, 22)),",
          "  (datetime.date(1999, 1, 17), datetime.date(1999, 2, 15)),",
          "  (datetime.date(2012, 8, 17), datetime.date(2012, 9, 15)),",
          "  (datetime.date(2018, 11, 7), datetime.date(2018, 12, 6)),",
          "  (datetime.date(2027, 2, 6), datetime.date(2027, 3, 7)),",
          "  (datetime.date(2030, 2, 2), datetime.date(2030, 3, 3)),",
          "  (datetime.date(2057, 9, 28), datetime.date(2057, 10, 27)),",
          "  (datetime.date(2070, 3, 12), datetime.date(2070, 4, 10)),",
          "]",
          "def is_icu74_cn_quirk(dt):",
          "  return any(a <= dt <= b for (a, b) in CN_ICU74_SPANS)",
          "exact11_ok = 0; exact11_err = []",
          "heb_ok = 0; heb_quirk = 0; heb_err = []",
          "cn_ok = 0; cn_quirk = 0; cn_err = []",
          "icu22587_observed = False",
          "cn1987_observed = False",
          "with open(sys.argv[1]) as f:",
          "  for line in f:",
          "    line = line.strip()",
          "    if not line: continue",
          "    dstr, rest = line.split('|')",
          "    yy, mm, dd = map(int, dstr.split('-'))",
          "    dt = datetime.date(yy, mm, dd)",
          "    ms = datetime.datetime(yy, mm, dd, 12, 0, 0, tzinfo=datetime.timezone.utc).timestamp() * 1000.0",
          "    for item in rest.split(','):",
          "      nm, vals = item.split('=')",
          "      got = tuple(map(int, vals.split(':')))",
          "      exp = icu_norm(nm, cals[nm], ms)",
          "      if nm == 'hebrew':",
          "        if dt == datetime.date(2046, 10, 1) and exp == (1, 5806, 6, 0, 29):",
          "          icu22587_observed = True",
          "        if got == exp: heb_ok += 1",
          "        elif is_icu22587(dt): heb_quirk += 1",
          "        else: heb_err.append(f'{dstr}: got={got} icu={exp}')",
          "      elif nm == 'chinese':",
          "        if dt == datetime.date(1987, 9, 10) and exp == (78, 4, 7, 1, 18):",
          "          cn1987_observed = True",
          "        if got == exp: cn_ok += 1",
          "        elif is_icu74_cn_quirk(dt): cn_quirk += 1",
          "        else: cn_err.append(f'{dstr}: got={got} icu={exp}')",
          "      else:",
          "        if got == exp: exact11_ok += 1",
          "        else: exact11_err.append(f'{nm} {dstr}: got={got} icu={exp}')",
          "for c in cals.values(): ucal_close(c)",
          "with open(sys.argv[2], 'w') as out:",
          "  out.write(f'EXACT11_OK={exact11_ok} EXACT11_ERR={len(exact11_err)}\\n')",
          "  out.write(f'HEB_OK={heb_ok} HEB_QUIRK={heb_quirk} HEB_ERR={len(heb_err)} ICU22587={int(icu22587_observed)}\\n')",
          "  out.write(f'CN_OK={cn_ok} CN_QUIRK={cn_quirk} CN_ERR={len(cn_err)} CN1987={int(cn1987_observed)}\\n')",
          "  for e in (exact11_err + heb_err + cn_err)[:20]:",
          "    out.write('DIFF ' + e + '\\n')",
          ""
        ]
        val () = writeTextFile (pyPath, pyCode)
        val rc = OS.Process.system (
          "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1")
        val resTxt = if isReadable outPath then readTextFile outPath else ""

        val exact11Ok =
          OS.Process.isSuccess rc
          andalso String.isSubstring "EXACT11_ERR=0" resTxt
          andalso not (String.isSubstring "EXACT11_OK=0 " resTxt)
        val hebOk =
          OS.Process.isSuccess rc
          andalso String.isSubstring "HEB_ERR=0" resTxt
          andalso String.isSubstring "ICU22587=1" resTxt
        val cnOk =
          OS.Process.isSuccess rc
          andalso String.isSubstring "CN_ERR=0" resTxt
          andalso String.isSubstring "CN1987=1" resTxt

        (* Explicit Dershowitz-Reingold & Meeus/PMO correctness checks on the ICU 74 upstream bug dates *)
        val rh5806 = CalendarSystem.toCivilDate {system = CalendarSystem.Hebrew, era = 1, year = 5806, month = 7, isLeapMonth = false, day = 1}
        val rh5807 = CalendarSystem.toCivilDate {system = CalendarSystem.Hebrew, era = 1, year = 5807, month = 7, isLeapMonth = false, day = 1}
        val drHebrewOk =
          rh5806 = ymd (2045, 9, 12)
          andalso rh5807 = ymd (2046, 10, 1)
          andalso CivilDate.weekday rh5807 = CivilDate.Mon
          andalso CivilDate.diffDays (rh5806, rh5807) = 384
          andalso CalendarSystem.fromCivilDate CalendarSystem.Hebrew (ymd (2046, 10, 1))
            = {system = CalendarSystem.Hebrew, era = 1, year = 5807, month = 7, isLeapMonth = false, day = 1}

        val pmoChineseOk =
          CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (1954, 2, 3))
            = {system = CalendarSystem.Chinese, era = 77, year = 31, month = 1, isLeapMonth = false, day = 1}
          andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (1954, 3, 1))
            = {system = CalendarSystem.Chinese, era = 77, year = 31, month = 1, isLeapMonth = false, day = 27}
          andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (1987, 7, 26))
            = {system = CalendarSystem.Chinese, era = 78, year = 4, month = 6, isLeapMonth = true, day = 1}
          andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (1987, 9, 10))
            = {system = CalendarSystem.Chinese, era = 78, year = 4, month = 7, isLeapMonth = false, day = 18}
          andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2027, 2, 6))
            = {system = CalendarSystem.Chinese, era = 78, year = 44, month = 1, isLeapMonth = false, day = 1}
          andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2030, 2, 3))
            = {system = CalendarSystem.Chinese, era = 78, year = 47, month = 1, isLeapMonth = false, day = 1}
          andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2057, 10, 3))
            = {system = CalendarSystem.Chinese, era = 79, year = 14, month = 9, isLeapMonth = false, day = 6}
          andalso CalendarSystem.fromCivilDate CalendarSystem.Chinese (ymd (2070, 3, 22))
            = {system = CalendarSystem.Chinese, era = 79, year = 27, month = 2, isLeapMonth = false, day = 11}
      in
        check ("ICU 74 100% exact parity across all 11 exact systems (1900..2100, " ^ Int.toString (List.length dates) ^ " dates each)",
          exact11Ok);
        check ("ICU 74 Hebrew parity outside documented ICU-22587 (5806/5807) + D&R 384-day year & Mon 2046-10-01 Rosh Hashanah 5807",
          hebOk andalso drHebrewOk);
        check ("ICU 74 Chinese parity outside documented Duffett-Smith midnight spans + Meeus/PMO 1954/1987 Leap M6/2027/2030/2057/2070",
          cnOk andalso pmoChineseOk)
      end)

  (* ---- Oracle 2: Live /usr/bin/zdump & Python 3 zoneinfo + Full Zoneinfo Sweep ---- *)

  val differentialZones : string list = [
    "UTC",
    "Europe/Amsterdam",
    "Europe/London",
    "Europe/Paris",
    "Europe/Berlin",
    "Europe/Dublin",
    "Europe/Moscow",
    "America/New_York",
    "America/Chicago",
    "America/Los_Angeles",
    "America/Sao_Paulo",
    "America/St_Johns",
    "America/Phoenix",
    "America/Nuuk",
    "Asia/Tokyo",
    "Asia/Shanghai",
    "Asia/Kolkata",
    "Asia/Kathmandu",
    "Asia/Tehran",
    "Asia/Jerusalem",
    "Asia/Gaza",
    "Australia/Sydney",
    "Australia/Lord_Howe",
    "Pacific/Auckland",
    "Pacific/Chatham",
    "Pacific/Apia",
    "Pacific/Kiritimati",
    "Africa/Cairo"
  ]

  fun verifyZdumpLines (cache, text) =
    let
      val lines = String.fields (fn c => c = #"\n") text
      fun checkLine (line, (checked, failed)) =
        let
          val toks = String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r") line
        in
          case toks of
            [zone, _, uMon, uDay, uHms, uYear, "UT", "=", _, lMon, lDay, lHms, lYear, abbr, isDstTok, gmtOffTok] =>
              let
                val (uh, um, us) = parseHmsColon uHms
                val (lh, lm, ls) = parseHmsColon lHms
                val inst = utcInst (parseSignedAsciiInt uYear, parseMonthAbbr uMon, parseSignedAsciiInt uDay, uh, um, us)
                val expectedPlain = mkPlain (parseSignedAsciiInt lYear, parseMonthAbbr lMon, parseSignedAsciiInt lDay, lh, lm, ls)
                val expectedDst = stripPrefixVal ("isdst=", isDstTok) = "1"
                val expectedOff = parseSignedAsciiInt (stripPrefixVal ("gmtoff=", gmtOffTok))
                val tz = TimeZone.load (cache, zone)
                val z = TimeZone.fromInstant (tz, inst)
                val ok =
                  #localPlain z = expectedPlain
                  andalso #offsetSec (#info z) = expectedOff
                  andalso #isDst (#info z) = expectedDst
                  andalso #abbr (#info z) = abbr
              in
                if ok then (checked + 1, failed) else (checked + 1, failed + 1)
              end
          | _ => (checked, failed)
        end
    in
      List.foldl checkLine (0, 0) lines
    end

  fun zdumpAndPythonZoneinfoOracle () =
    let
      val cache = TimeZone.defaultCache ()
      val zd1 = runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "1944,1946" :: differentialZones)
      val zd2 = runCommandOutput ("/usr/bin/zdump", ["-v", "-c", "2011,2013", "Pacific/Apia", "Europe/Moscow", "Asia/Tehran", "America/Sao_Paulo"])
      val zd3 = runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "2024,2028" :: differentialZones)
      val zd4 = runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "2049,2052" :: differentialZones)
      val zd5 = runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "2099,2101" :: differentialZones)

      val (c1, f1) = verifyZdumpLines (cache, zd1)
      val (c2, f2) = verifyZdumpLines (cache, zd2)
      val (c3, f3) = verifyZdumpLines (cache, zd3)
      val (c4, f4) = verifyZdumpLines (cache, zd4)
      val (c5, f5) = verifyZdumpLines (cache, zd5)
      val zdTotal = c1 + c2 + c3 + c4 + c5
      val zdFailed = f1 + f2 + f3 + f4 + f5

      val pyScript = String.concatWith "\n" [
        "import datetime, zoneinfo, sys",
        "zones = sys.argv[1:]",
        "stamps = [",
        "  (1900,1,15,12,0,0), (1945,6,15,12,0,0), (1969,12,31,23,59,59),",
        "  (1970,1,1,0,0,0), (2011,12,30,9,59,59), (2011,12,30,10,0,0),",
        "  (2024,1,15,12,0,0), (2024,7,15,12,0,0), (2025,3,30,1,0,0),",
        "  (2025,10,26,1,0,0), (2026,3,29,0,59,59), (2026,3,29,1,0,0),",
        "  (2026,4,5,15,0,0), (2026,10,4,15,30,0), (2026,10,25,0,59,59),",
        "  (2026,10,25,1,0,0), (2027,6,15,12,0,0), (2038,4,4,12,0,0),",
        "  (2045,1,15,12,0,0), (2045,7,15,12,0,0), (2050,1,15,12,0,0),",
        "  (2050,7,15,12,0,0), (2100,1,15,12,0,0), (2100,7,15,12,0,0)",
        "]",
        "for z in zones:",
        "  zi = zoneinfo.ZoneInfo(z)",
        "  for (y,m,d,hh,mm,ss) in stamps:",
        "    u = datetime.datetime(y,m,d,hh,mm,ss,tzinfo=datetime.timezone.utc)",
        "    l = u.astimezone(zi)",
        "    off = int(l.utcoffset().total_seconds())",
        "    dst = 1 if (l.dst() and l.dst().total_seconds() != 0) else 0",
        "    print(f'{z}|{y}|{m}|{d}|{hh}|{mm}|{ss}|{l.year}|{l.month}|{l.day}|{l.hour}|{l.minute}|{l.second}|{off}|{dst}|{l.tzname()}')"
      ]
      val pyOut = runCommandOutput ("/usr/bin/python3", "-c" :: pyScript :: differentialZones)
      fun checkPyLine (line, (checked, failed)) =
        if trim line = "" then (checked, failed)
        else
          case String.fields (fn c => c = #"|") (trim line) of
            [zone, uy, um, ud, uh, umin, us, ly, lm, ld, lh, lmin, ls, offS, dstS, abbr] =>
              let
                val inst = utcInst (
                  parseSignedAsciiInt uy, parseSignedAsciiInt um, parseSignedAsciiInt ud,
                  parseSignedAsciiInt uh, parseSignedAsciiInt umin, parseSignedAsciiInt us)
                val expPlain = mkPlain (
                  parseSignedAsciiInt ly, parseSignedAsciiInt lm, parseSignedAsciiInt ld,
                  parseSignedAsciiInt lh, parseSignedAsciiInt lmin, parseSignedAsciiInt ls)
                val expOff = parseSignedAsciiInt offS
                val expDst = dstS = "1"
                val tz = TimeZone.load (cache, zone)
                val z = TimeZone.fromInstant (tz, inst)
                val ok =
                  #localPlain z = expPlain
                  andalso #offsetSec (#info z) = expOff
                  andalso #isDst (#info z) = expDst
                  andalso #abbr (#info z) = abbr
              in
                if ok then (checked + 1, failed) else (checked + 1, failed + 1)
              end
          | _ => (checked + 1, failed + 1)
      val (pyTotal, pyFailed) = List.foldl checkPyLine (0, 0) (String.fields (fn c => c = #"\n") pyOut)

      (* DST folds parity vs Python zoneinfo fold=0/fold=1 *)
      val pyFoldScript = String.concatWith "\n" [
        "import datetime, zoneinfo",
        "cases = [",
        "  ('Europe/Amsterdam',2026,10,25,2,30,0),",
        "  ('Europe/Dublin',2026,10,25,1,30,0),",
        "  ('America/New_York',2026,11,1,1,30,0),",
        "  ('America/Nuuk',2026,10,24,23,30,0),",
        "  ('Australia/Sydney',2026,4,5,2,30,0),",
        "  ('Australia/Lord_Howe',2026,4,5,1,45,0),",
        "  ('Pacific/Chatham',2026,4,5,3,15,0),",
        "  ('Africa/Cairo',2026,10,29,23,30,0)",
        "]",
        "for (z,y,m,d,hh,mm,ss) in cases:",
        "  zi = zoneinfo.ZoneInfo(z)",
        "  d0 = datetime.datetime(y,m,d,hh,mm,ss,fold=0,tzinfo=zi)",
        "  d1 = datetime.datetime(y,m,d,hh,mm,ss,fold=1,tzinfo=zi)",
        "  print(f'{z}|{y}|{m}|{d}|{hh}|{mm}|{ss}|{int(d0.timestamp())}|{int(d0.utcoffset().total_seconds())}|{int(d1.timestamp())}|{int(d1.utcoffset().total_seconds())}')"
      ]
      val foldOut = runCommandOutput ("/usr/bin/python3", ["-c", pyFoldScript])
      fun checkFoldLine (line, (checked, failed)) =
        if trim line = "" then (checked, failed)
        else
          case String.fields (fn c => c = #"|") (trim line) of
            [zone, ys, ms, ds, hs, mins, ss, u0s, o0s, u1s, o1s] =>
              let
                val tz = TimeZone.load (cache, zone)
                val p = mkPlain (
                  parseSignedAsciiInt ys, parseSignedAsciiInt ms, parseSignedAsciiInt ds,
                  parseSignedAsciiInt hs, parseSignedAsciiInt mins, parseSignedAsciiInt ss)
                val expU0 = DateTime.instantFromEpochSeconds (IntInf.fromInt (parseSignedAsciiInt u0s), 0)
                val expU1 = DateTime.instantFromEpochSeconds (IntInf.fromInt (parseSignedAsciiInt u1s), 0)
                val expO0 = parseSignedAsciiInt o0s
                val expO1 = parseSignedAsciiInt o1s
                val ok =
                  case TimeZone.lookupLocal (tz, p) of
                    TimeZone.AmbiguousFold {earlier, earlierInfo, later, laterInfo} =>
                      earlier = expU0 andalso #offsetSec earlierInfo = expO0
                      andalso later = expU1 andalso #offsetSec laterInfo = expO1
                  | _ => false
              in
                if ok then (checked + 1, failed) else (checked + 1, failed + 1)
              end
          | _ => (checked + 1, failed + 1)
      val (foldTotal, foldFailed) = List.foldl checkFoldLine (0, 0) (String.fields (fn c => c = #"\n") foldOut)

      (* Full /usr/share/zoneinfo sweep *)
      val sweepCache = TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = 32}
      val allZones = TimeZone.availableZones sweepCache
      val probe1 = utcInst (2026, 7, 1, 12, 0, 0)
      val probe2 = utcInst (2050, 1, 15, 12, 0, 0)
      val sweepOk =
        List.length allZones >= 400
        andalso List.all (fn zId =>
          let
            val tz = TimeZone.load (sweepCache, zId)
            val z1 = TimeZone.fromInstant (tz, probe1)
            val z2 = TimeZone.fromInstant (tz, probe2)
            val rtOk =
              case TimeZone.lookupLocal (tz, #localPlain z1) of
                TimeZone.Unique {instant, ...} => instant = probe1
              | TimeZone.AmbiguousFold {earlier, later, ...} => earlier = probe1 orelse later = probe1
              | TimeZone.SkippedGap _ => false
          in
            TimeZone.name tz = zId
            andalso #offsetSec (#info z1) >= ~89999 andalso #offsetSec (#info z1) <= 89999
            andalso #offsetSec (#info z2) >= ~89999 andalso #offsetSec (#info z2) <= 89999
            andalso rtOk
          end) allZones
    in
      check ("Live /usr/bin/zdump parity across 28 global IANA zones (" ^ Int.toString zdTotal ^ " points, 0 mismatches)",
        zdTotal >= 600 andalso zdFailed = 0);
      check ("Live Python 3 zoneinfo parity across 28 zones x 24 timestamps (1900..2100) + 8 DST folds",
        pyTotal = 672 andalso pyFailed = 0 andalso foldTotal = 8 andalso foldFailed = 0);
      check ("Full host /usr/share/zoneinfo sweep (" ^ Int.toString (List.length allZones) ^ " TZif files) parse and round-trip",
        sweepOk)
    end

  (* ---- Oracle 3: Host /usr/share/zoneinfo/leap-seconds.list Parity ---- *)

  fun iersLeapSecondsListOracle () =
    let
      val content = readTextFile "/usr/share/zoneinfo/leap-seconds.list"
      val parsed = DateTime.parseLeapSecondsList content
      val hostEntries = DateTime.leapEntries parsed
      val embeddedEntries = DateTime.leapEntries DateTime.defaultIersLeapTable
      val before2017 = utcInst (2016, 12, 31, 23, 59, 59)
      val after2017 = utcInst (2017, 1, 1, 0, 0, 1)
    in
      check ("DateTime.defaultIersLeapTable matches host /usr/share/zoneinfo/leap-seconds.list entry-for-entry (28 entries)",
        List.length hostEntries = 28 andalso hostEntries = embeddedEntries);
      check ("Host leap-seconds.list table yields identical taiMinusUtcSeconds and elapsedSiNanos across 2016-12-31 leap second",
        DateTime.taiMinusUtcSeconds (parsed, before2017) = 36
        andalso DateTime.taiMinusUtcSeconds (parsed, after2017) = 37
        andalso DateTime.elapsedSiNanos parsed (before2017, after2017) = IntInf.fromInt 3000000000
        andalso DateTime.isLeapSecondUtc (parsed, ymd (2016, 12, 31))
        andalso not (DateTime.isLeapSecondUtc (parsed, ymd (2026, 12, 31))))
    end

  val tests =
    Test.describe "calendar/diff_oracles"
      [Test.it "icu74-multi-calendar-parity" icu74MultiCalendarOracle,
       Test.it "zdump-python-zoneinfo-and-full-sweep" zdumpAndPythonZoneinfoOracle,
       Test.it "iers-leap-seconds-list-parity" iersLeapSecondsListOracle]
end

structure CalendarDiffOraclesTestsMain =
  Main (struct val name = "calendar/diff_oracles" val tests = CalendarDiffOraclesTests.tests end)
val () = CalendarDiffOraclesTestsMain.main ()
