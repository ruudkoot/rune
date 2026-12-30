(* libraries: test/unit calendar *)
(* TimeZone unit tests and live zdump + Python zoneinfo differential verification
   (docs/plans/lib/calendar.md, M3). *)
structure CalendarTimeZoneTests =
struct
  val check = Expect.that

  fun raisesTzError f =
    (ignore (f ()); false) handle TimeZone.TimeZoneError _ => true

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun hms (h, m, s) = TimeOfDay.fromHms {hour = h, minute = m, second = s}

  fun hmsn (h, m, s, n) =
    TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = n}

  fun mkPlain (y, m, d, hh, mm, ss) =
    DateTime.makePlain (ymd (y, m, d), hms (hh, mm, ss))

  fun mkPlainNano (y, m, d, hh, mm, ss, ns) =
    DateTime.makePlain (ymd (y, m, d), hmsn (hh, mm, ss, ns))

  fun utcInst (y, m, d, hh, mm, ss) =
    DateTime.instantFromUtcPlain (mkPlain (y, m, d, hh, mm, ss))

  fun utcInstNano (y, m, d, hh, mm, ss, ns) =
    DateTime.instantFromUtcPlain (mkPlainNano (y, m, d, hh, mm, ss, ns))

  (* ---- Binary TZif Encoder Helpers for Synthetic v1/v2/v3 & Bomb Tests ---- *)

  fun u32Bytes n =
    let
      val b0 = Word8.fromInt ((n div 16777216) mod 256)
      val b1 = Word8.fromInt ((n div 65536) mod 256)
      val b2 = Word8.fromInt ((n div 256) mod 256)
      val b3 = Word8.fromInt (n mod 256)
    in
      [b0, b1, b2, b3]
    end

  fun i32Bytes n =
    let
      val u = if n < 0 then n + 4294967296 else n
    in
      u32Bytes u
    end

  fun i64BytesBig n =
    let
      val pow64 = IntInf.pow (IntInf.fromInt 2, 64)
      val pow32 = IntInf.fromInt 4294967296
      val u = if IntInf.< (n, IntInf.fromInt 0) then IntInf.+ (n, pow64) else n
      val (hi, lo) = IntInf.divMod (u, pow32)
    in
      u32Bytes (IntInf.toInt hi) @ u32Bytes (IntInf.toInt lo)
    end

  fun strBytes s =
    List.tabulate (String.size s, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))

  fun zeroBytes n =
    List.tabulate (n, fn _ => 0wx00 : Word8.word)

  fun tzifHeaderBytes (verByte, isut, isstd, leap, timec, typec, charc) =
    strBytes "TZif"
    @ [Word8.fromInt verByte]
    @ zeroBytes 15
    @ u32Bytes isut
    @ u32Bytes isstd
    @ u32Bytes leap
    @ u32Bytes timec
    @ u32Bytes typec
    @ u32Bytes charc

  fun ttinfoBytes (utoff, isdst, desig) =
    i32Bytes utoff @ [Word8.fromInt isdst, Word8.fromInt desig]

  fun buildSyntheticV1 (trans : (int * int) list, tts : (int * int * int) list, abbrevs : string) =
    let
      val timec = List.length trans
      val typec = List.length tts
      val charc = String.size abbrevs
      val hdr = tzifHeaderBytes (0, 0, 0, 0, timec, typec, charc)
      val tBytes = List.concat (List.map (fn (t, _) => i32Bytes t) trans)
      val idxBytes = List.map (fn (_, idx) => Word8.fromInt idx) trans
      val ttBytes = List.concat (List.map ttinfoBytes tts)
      val abBytes = strBytes abbrevs
    in
      Word8Vector.fromList (hdr @ tBytes @ idxBytes @ ttBytes @ abBytes)
    end

  fun buildSyntheticV2Or3
        (verByte, trans64 : (IntInf.int * int) list, tts : (int * int * int) list, abbrevs : string, footer : string) =
    let
      val v1Hdr = tzifHeaderBytes (verByte, 0, 0, 0, 0, 1, 4)
      val v1Body = ttinfoBytes (0, 0, 0) @ strBytes "UTC" @ [0wx00]
      val timec = List.length trans64
      val typec = List.length tts
      val charc = String.size abbrevs
      val v2Hdr = tzifHeaderBytes (verByte, 0, 0, 0, timec, typec, charc)
      val tBytes = List.concat (List.map (fn (t, _) => i64BytesBig t) trans64)
      val idxBytes = List.map (fn (_, idx) => Word8.fromInt idx) trans64
      val ttBytes = List.concat (List.map ttinfoBytes tts)
      val abBytes = strBytes abbrevs
      val footerBytes = [0wx0A] @ strBytes footer @ [0wx0A]
    in
      Word8Vector.fromList (v1Hdr @ v1Body @ v2Hdr @ tBytes @ idxBytes @ ttBytes @ abBytes @ footerBytes)
    end

  (* ---- Test Group 1: UTC & Fixed Offsets ---- *)

  fun utcAndFixedOffsetTests () =
    let
      val ep = DateTime.unixEpochInstant
      val tzPlus1 = TimeZone.fixedOffset 3600
      val tzMinus5 = TimeZone.fixedOffset ~18000
      val tzIndia = TimeZone.fixedOffset 19800
      val tzNepal = TimeZone.fixedOffset 20700
      val tzWithSecs = TimeZone.fixedOffset 3661
      val tzZero = TimeZone.fixedOffset 0
      val tzMax = TimeZone.fixedOffset 86399
      val tzMin = TimeZone.fixedOffset ~86399
      val p = mkPlain (2026, 6, 15, 14, 30, 0)
    in
      (* Signature doc Example checks *)
      check ("doc Example: utc offsetAt unixEpochInstant",
        #offsetSec (TimeZone.offsetAt (TimeZone.utc, ep)) = 0
        andalso not (#isDst (TimeZone.offsetAt (TimeZone.utc, ep))));
      check ("doc Example: fixedOffset 3600 offsetAt unixEpochInstant",
        #offsetSec (TimeZone.offsetAt (tzPlus1, ep)) = 3600);

      check ("utc metadata and zero transitions",
        TimeZone.name TimeZone.utc = "UTC"
        andalso #abbr (TimeZone.offsetAt (TimeZone.utc, ep)) = "UTC"
        andalso TimeZone.nextTransition (TimeZone.utc, ep) = NONE
        andalso TimeZone.prevTransition (TimeZone.utc, ep) = NONE);
      check ("fixedOffset canonical names and offsets",
        TimeZone.name tzZero = "+00:00"
        andalso TimeZone.name tzPlus1 = "+01:00"
        andalso TimeZone.name tzMinus5 = "-05:00"
        andalso TimeZone.name tzIndia = "+05:30"
        andalso TimeZone.name tzNepal = "+05:45"
        andalso TimeZone.name tzWithSecs = "+01:01:01"
        andalso TimeZone.name tzMax = "+23:59:59"
        andalso TimeZone.name tzMin = "-23:59:59"
        andalso #offsetSec (TimeZone.offsetAt (tzMinus5, ep)) = ~18000
        andalso #offsetSec (TimeZone.offsetAt (tzNepal, ep)) = 20700
        andalso not (#isDst (TimeZone.offsetAt (tzPlus1, ep)))
        andalso TimeZone.nextTransition (tzPlus1, ep) = NONE
        andalso TimeZone.prevTransition (tzPlus1, ep) = NONE);
      check ("fixedOffset lookupLocal always Unique",
        case TimeZone.lookupLocal (tzPlus1, p) of
          TimeZone.Unique {instant, info} =>
            instant = utcInst (2026, 6, 15, 13, 30, 0)
            andalso #offsetSec info = 3600
        | _ => false);
      check ("fixedOffset rejects out-of-bounds offsets",
        raisesTzError (fn () => TimeZone.fixedOffset 86400)
        andalso raisesTzError (fn () => TimeZone.fixedOffset ~86400)
        andalso raisesTzError (fn () => TimeZone.fixedOffset 1000000))
    end

  (* ---- Test Group 2: POSIX.1-2017 & RFC 8536 v3 TZ Rules ---- *)

  fun posixTzRuleTests () =
    let
      val ep = DateTime.unixEpochInstant
      (* Sign inversion verification *)
      val estFixed = TimeZone.fromPosixTz ("EST", "EST5")
      val cetFixed = TimeZone.fromPosixTz ("CET", "CET-1")
      val nepalFixed = TimeZone.fromPosixTz ("Nepal", "<+0545>-5:45")
      val argFixed = TimeZone.fromPosixTz ("Arg", "<-03>3")
      val secFixed = TimeZone.fromPosixTz ("Sec", "FOO-0:30:15")

      (* Northern Hemisphere Mm.w.d *)
      val cetRule = TimeZone.fromPosixTz ("CET-Rule", "CET-1CEST,M3.5.0,M10.5.0/3")
      val estRule = TimeZone.fromPosixTz ("EST-Rule", "EST5EDT,M3.2.0,M11.1.0")

      (* Southern Hemisphere Mm.w.d *)
      val lordHowe = TimeZone.fromPosixTz ("LordHowe", "<+1030>-10:30<+11>-11,M10.1.0,M4.1.0")
      val chatham = TimeZone.fromPosixTz ("Chatham", "<+1245>-12:45<+1345>,M9.5.0/2:45,M4.1.0/3:45")

      (* Negative DST rule (Ireland vanguard style) *)
      val dublinNeg = TimeZone.fromPosixTz ("DublinNeg", "IST-1GMT0,M10.5.0,M3.5.0/1")

      (* RFC 8536 v3 extended hours: negative, 24, 26, 50, extreme +/-167:59:59 *)
      val nuuk = TimeZone.fromPosixTz ("Nuuk", "<-02>2<-01>,M3.5.0/-1,M10.5.0/0")
      val cairo = TimeZone.fromPosixTz ("Cairo", "EET-2EEST,M4.5.5/0,M10.5.4/24")
      val gaza = TimeZone.fromPosixTz ("Gaza", "EET-2EEST,M3.4.4/50,M10.4.4/50")
      val extremePos = TimeZone.fromPosixTz ("ExtPos", "STD0DST-1,M3.1.0/+167:59:59,M10.1.0/-167:59:59")

      (* Jn (1..365 ignoring Feb 29) and n (0..365 counting Feb 29) *)
      val jRule = TimeZone.fromPosixTz ("JRule", "STD0DST-1,J60/2,J305/2")
      val nRule = TimeZone.fromPosixTz ("NRule", "STD0DST-1,59/2,304/2")

      (* Permanent DST rules *)
      val permDst1 = TimeZone.fromPosixTz ("PermDst1", "EST5EDT,0/0,J365/25")
      val permDst2 = TimeZone.fromPosixTz ("PermDst2", "EST5EDT,J1/0,J365/25")
    in
      check ("POSIX sign convention: EST5 = -18000, CET-1 = +3600, quoted offsets",
        #offsetSec (TimeZone.offsetAt (estFixed, ep)) = ~18000
        andalso #abbr (TimeZone.offsetAt (estFixed, ep)) = "EST"
        andalso #offsetSec (TimeZone.offsetAt (cetFixed, ep)) = 3600
        andalso #offsetSec (TimeZone.offsetAt (nepalFixed, ep)) = 20700
        andalso #abbr (TimeZone.offsetAt (nepalFixed, ep)) = "+0545"
        andalso #offsetSec (TimeZone.offsetAt (argFixed, ep)) = ~10800
        andalso #abbr (TimeZone.offsetAt (argFixed, ep)) = "-03"
        andalso #offsetSec (TimeZone.offsetAt (secFixed, ep)) = 1815);

      check ("Northern Hemisphere CET/EST default DST (+3600) and transitions in 2026 & 2050",
        #offsetSec (TimeZone.offsetAt (cetRule, utcInst (2026, 3, 29, 0, 59, 59))) = 3600
        andalso #offsetSec (TimeZone.offsetAt (cetRule, utcInst (2026, 3, 29, 1, 0, 0))) = 7200
        andalso #isDst (TimeZone.offsetAt (cetRule, utcInst (2026, 3, 29, 1, 0, 0)))
        andalso #offsetSec (TimeZone.offsetAt (cetRule, utcInst (2026, 10, 25, 0, 59, 59))) = 7200
        andalso #offsetSec (TimeZone.offsetAt (cetRule, utcInst (2026, 10, 25, 1, 0, 0))) = 3600
        andalso #offsetSec (TimeZone.offsetAt (estRule, utcInst (2050, 3, 13, 6, 59, 59))) = ~18000
        andalso #offsetSec (TimeZone.offsetAt (estRule, utcInst (2050, 3, 13, 7, 0, 0))) = ~14400);

      check ("Southern Hemisphere Lord Howe (30m DST) and Chatham (+12:45/+13:45)",
        #offsetSec (TimeZone.offsetAt (lordHowe, utcInst (2026, 1, 15, 0, 0, 0))) = 39600
        andalso #isDst (TimeZone.offsetAt (lordHowe, utcInst (2026, 1, 15, 0, 0, 0)))
        andalso #offsetSec (TimeZone.offsetAt (lordHowe, utcInst (2026, 4, 4, 14, 59, 59))) = 39600
        andalso #offsetSec (TimeZone.offsetAt (lordHowe, utcInst (2026, 4, 4, 15, 0, 0))) = 37800
        andalso #offsetSec (TimeZone.offsetAt (lordHowe, utcInst (2026, 10, 3, 15, 29, 59))) = 37800
        andalso #offsetSec (TimeZone.offsetAt (lordHowe, utcInst (2026, 10, 3, 15, 30, 0))) = 39600
        andalso #offsetSec (TimeZone.offsetAt (chatham, utcInst (2026, 4, 4, 13, 59, 59))) = 49500
        andalso #offsetSec (TimeZone.offsetAt (chatham, utcInst (2026, 4, 4, 14, 0, 0))) = 45900
        andalso #offsetSec (TimeZone.offsetAt (chatham, utcInst (2026, 9, 26, 13, 59, 59))) = 45900
        andalso #offsetSec (TimeZone.offsetAt (chatham, utcInst (2026, 9, 26, 14, 0, 0))) = 49500);

      check ("Negative DST rule (IST-1GMT0,M10.5.0,M3.5.0/1): winter GMT dst=true, summer IST dst=false, gap/fold",
        #offsetSec (TimeZone.offsetAt (dublinNeg, utcInst (2026, 1, 15, 12, 0, 0))) = 0
        andalso #isDst (TimeZone.offsetAt (dublinNeg, utcInst (2026, 1, 15, 12, 0, 0)))
        andalso #abbr (TimeZone.offsetAt (dublinNeg, utcInst (2026, 1, 15, 12, 0, 0))) = "GMT"
        andalso #offsetSec (TimeZone.offsetAt (dublinNeg, utcInst (2026, 7, 15, 12, 0, 0))) = 3600
        andalso not (#isDst (TimeZone.offsetAt (dublinNeg, utcInst (2026, 7, 15, 12, 0, 0))))
        andalso #abbr (TimeZone.offsetAt (dublinNeg, utcInst (2026, 7, 15, 12, 0, 0))) = "IST"
        andalso (case TimeZone.lookupLocal (dublinNeg, mkPlain (2026, 3, 29, 1, 30, 0)) of
                  TimeZone.SkippedGap {gapSeconds = 3600, ...} => true
                | _ => false)
        andalso (case TimeZone.lookupLocal (dublinNeg, mkPlain (2026, 10, 25, 1, 30, 0)) of
                  TimeZone.AmbiguousFold {earlierInfo, laterInfo, ...} =>
                    #offsetSec earlierInfo = 3600 andalso #offsetSec laterInfo = 0
                | _ => false));

      check ("RFC 8536 v3 extended transition hours (-1, 24, 50, +/-167:59:59)",
        #offsetSec (TimeZone.offsetAt (nuuk, utcInst (2026, 3, 29, 0, 59, 59))) = ~7200
        andalso #offsetSec (TimeZone.offsetAt (nuuk, utcInst (2026, 3, 29, 1, 0, 0))) = ~3600
        andalso #offsetSec (TimeZone.offsetAt (cairo, utcInst (2026, 10, 29, 20, 59, 59))) = 10800
        andalso #offsetSec (TimeZone.offsetAt (cairo, utcInst (2026, 10, 29, 21, 0, 0))) = 7200
        andalso #offsetSec (TimeZone.offsetAt (gaza, utcInst (2050, 3, 26, 0, 0, 0))) = 10800
        andalso #offsetSec (TimeZone.offsetAt (extremePos, utcInst (2026, 6, 1, 0, 0, 0))) = 3600
        andalso #offsetSec (TimeZone.offsetAt (extremePos, utcInst (2026, 1, 1, 0, 0, 0))) = 0);

      (* J60 is ALWAYS March 1 in both leap (2024) and common (2025) years;
         0-based 59 is Feb 29 in leap year 2024 and March 1 in common year 2025. *)
      check ("Jn (ignores Feb 29) vs n (counts Feb 29) in leap 2024 and common 2025",
        #offsetSec (TimeZone.offsetAt (jRule, utcInst (2024, 2, 29, 12, 0, 0))) = 0
        andalso #offsetSec (TimeZone.offsetAt (jRule, utcInst (2024, 3, 1, 1, 59, 59))) = 0
        andalso #offsetSec (TimeZone.offsetAt (jRule, utcInst (2024, 3, 1, 2, 0, 0))) = 3600
        andalso #offsetSec (TimeZone.offsetAt (jRule, utcInst (2025, 3, 1, 2, 0, 0))) = 3600
        andalso #offsetSec (TimeZone.offsetAt (nRule, utcInst (2024, 2, 29, 1, 59, 59))) = 0
        andalso #offsetSec (TimeZone.offsetAt (nRule, utcInst (2024, 2, 29, 2, 0, 0))) = 3600
        andalso #offsetSec (TimeZone.offsetAt (nRule, utcInst (2025, 2, 28, 23, 59, 59))) = 0
        andalso #offsetSec (TimeZone.offsetAt (nRule, utcInst (2025, 3, 1, 2, 0, 0))) = 3600);

      check ("Permanent DST rules (0/0,J365/25 and J1/0,J365/25)",
        #offsetSec (TimeZone.offsetAt (permDst1, utcInst (2024, 1, 1, 0, 0, 0))) = ~14400
        andalso #isDst (TimeZone.offsetAt (permDst1, utcInst (2025, 7, 1, 0, 0, 0)))
        andalso TimeZone.nextTransition (permDst1, ep) = NONE
        andalso TimeZone.prevTransition (permDst1, ep) = NONE
        andalso #offsetSec (TimeZone.offsetAt (permDst2, utcInst (2026, 12, 31, 23, 59, 59))) = ~14400
        andalso TimeZone.nextTransition (permDst2, ep) = NONE);

      let
        (* Overlapping non-leap DST intervals with a 1-hour STD gap on leap-year Dec 31 23:00Z,
           including an 8-year leap gap across non-leap century year 2100. *)
        val leapGapRule = TimeZone.fromPosixTz ("LeapGap", "STD0DST-1,0/0,365/24")
        val leapOnlyDst = TimeZone.fromPosixTz ("LeapOnly", "STD0DST-1,59/0,J60/1")
      in
        check ("Overlapping POSIX DST interval coalescing & 8-year leap-gap transitions",
          #offsetSec (TimeZone.offsetAt (leapGapRule, utcInst (2023, 12, 31, 23, 30, 0))) = 3600
          andalso #offsetSec (TimeZone.offsetAt (leapGapRule, utcInst (2024, 12, 31, 22, 59, 59))) = 3600
          andalso #offsetSec (TimeZone.offsetAt (leapGapRule, utcInst (2024, 12, 31, 23, 0, 0))) = 0
          andalso #offsetSec (TimeZone.offsetAt (leapGapRule, utcInst (2025, 1, 1, 0, 0, 0))) = 3600
          andalso (case TimeZone.nextTransition (leapGapRule, utcInst (2023, 6, 1, 0, 0, 0)) of
                     SOME tr => #at tr = utcInst (2024, 12, 31, 23, 0, 0)
                                andalso #offsetSec (#beforeInfo tr) = 3600
                                andalso #offsetSec (#afterInfo tr) = 0
                   | NONE => false)
          andalso (case TimeZone.nextTransition (leapGapRule, utcInst (2097, 1, 1, 0, 30, 0)) of
                     SOME tr => #at tr = utcInst (2104, 12, 31, 23, 0, 0)
                   | NONE => false)
          andalso (case TimeZone.prevTransition (leapGapRule, utcInst (2104, 12, 31, 22, 30, 0)) of
                     SOME tr => #at tr = utcInst (2097, 1, 1, 0, 0, 0)
                   | NONE => false)
          andalso #offsetSec (TimeZone.offsetAt (leapOnlyDst, utcInst (2023, 3, 1, 0, 0, 0))) = 0
          andalso #offsetSec (TimeZone.offsetAt (leapOnlyDst, utcInst (2024, 2, 29, 12, 0, 0))) = 3600
          andalso (case TimeZone.nextTransition (leapOnlyDst, utcInst (2097, 1, 1, 0, 0, 0)) of
                     SOME tr => #at tr = utcInst (2104, 2, 29, 0, 0, 0)
                   | NONE => false))
      end;

      check ("Malformed POSIX TZ rules rejected with TimeZoneError",
        List.all (fn bad => raisesTzError (fn () => TimeZone.fromPosixTz ("bad", bad))) [
          "",
          "UTC",
          "AB5",
          "<>0",
          "<+1>0",
          "<+04",
          "<+04/5>0",
          "EST25",
          "EST5:60",
          "EST5:00:60",
          "EST999999999999999999999",
          "EST5EDT",
          "EST5EDT4",
          "EST5EDT,M3.2.0",
          "EST5EDT,M3.2.0,M11.1.0,extra",
          "EST5EDT,M3.2.0,M11.1.0/",
          "EST5EDT,J0/2,J300/2",
          "EST5EDT,J366/2,J300/2",
          "EST5EDT,366/2,300/2",
          "EST5EDT,M0.1.0,M11.1.0",
          "EST5EDT,M13.1.0,M11.1.0",
          "EST5EDT,M3.0.0,M11.1.0",
          "EST5EDT,M3.6.0,M11.1.0",
          "EST5EDT,M3.1.7,M11.1.0",
          "EST5EDT,M3.2.0/168,M11.1.0",
          "EST5EDT,M3.2.0/-168,M11.1.0",
          "EST5EDT,M3.2.0/2:60,M11.1.0",
          "UTC0extra"
        ])
    end

  (* ---- Test Group 3: Synthetic TZif v1/v2/v3 & Malformed DoS Hardening ---- *)

  fun tzifBinaryAndBombTests () =
    let
      (* Synthetic TZif v1: ttinfo[0] is DST, ttinfo[1] is non-DST (initialInfo per RFC 8536 3.2),
         suffix-shared abbreviation pool "LMT\0AHST\0HDT\0" where "HST" starts at byte 5. *)
      val abPool = "LMT\000AHST\000HDT\000"
      val v1Bytes = buildSyntheticV1 (
        [(1000, 0), (5000, 2)],
        [(~32400, 1, 9), (~36000, 0, 4), (~36000, 0, 5)],
        abPool)
      val tzV1 = TimeZone.fromTzifBytes ("Synth/V1", v1Bytes)

      (* Synthetic TZif v2 with empty footer \n\n (falls back to last transition ttinfo) *)
      val v2EmptyFooterBytes = buildSyntheticV2Or3 (
        50,
        [(IntInf.fromInt 100000, 1)],
        [(3600, 0, 0), (7200, 1, 4)],
        "CET\000CEST\000",
        "")
      val tzV2Empty = TimeZone.fromTzifBytes ("Synth/V2Empty", v2EmptyFooterBytes)

      (* Synthetic TZif v3 with 64-bit pre-1970 and post-2038 transitions + v3 footer
         (2049-07-01T00:00:00Z = 2508681600 is in EEST +10800 under the footer, matching ttinfo[1]). *)
      val tPre1970 = IntInf.fromInt ~2500000000
      val tPost2038 = IntInf.fromInt 2508681600
      val v3Bytes = buildSyntheticV2Or3 (
        51,
        [(tPre1970, 0), (tPost2038, 1)],
        [(7200, 0, 0), (10800, 1, 4)],
        "EET\000EEST\000",
        "EET-2EEST,M3.4.4/50,M10.4.4/50")
      val tzV3 = TimeZone.fromTzifBytes ("Synth/V3", v3Bytes)

      (* Malformed / adversarial DoS payloads *)
      val bombTooShort = Word8Vector.fromList (strBytes "TZif2")
      val bombBadMagic = Word8Vector.fromList (strBytes "NOPE" @ zeroBytes 40)
      val bombBadVer = Word8Vector.fromList (tzifHeaderBytes (52, 0, 0, 0, 0, 1, 4) @ ttinfoBytes (0, 0, 0) @ strBytes "UTC\000")
      (* Billion-transition DoS claim inside tiny 44-byte header *)
      val bombBillionTrans = Word8Vector.fromList (tzifHeaderBytes (50, 0, 0, 0, 1000000000, 1, 4))
      val bombZeroTypes = Word8Vector.fromList (tzifHeaderBytes (0, 0, 0, 0, 0, 0, 4))
      val bombZeroChars = Word8Vector.fromList (tzifHeaderBytes (0, 0, 0, 0, 0, 1, 0))
      val bombHugeTypes = Word8Vector.fromList (tzifHeaderBytes (0, 0, 0, 0, 0, 50000, 4))
      val bombHugeChars = Word8Vector.fromList (tzifHeaderBytes (0, 0, 0, 0, 0, 1, 100000))
      val bombHugeLeaps = Word8Vector.fromList (tzifHeaderBytes (0, 0, 0, 50000, 0, 1, 4))
      val bombBadIsstd = Word8Vector.fromList (tzifHeaderBytes (0, 0, 2, 0, 0, 1, 4) @ ttinfoBytes (0, 0, 0) @ strBytes "UTC\000" @ [0wx00, 0wx00])
      val bombBadIsstdVal = Word8Vector.fromList (tzifHeaderBytes (0, 0, 1, 0, 0, 1, 4) @ ttinfoBytes (0, 0, 0) @ strBytes "UTC\000" @ [0wx02])
      val bombBadIsutVal = Word8Vector.fromList (tzifHeaderBytes (0, 1, 0, 0, 0, 1, 4) @ ttinfoBytes (0, 0, 0) @ strBytes "UTC\000" @ [0wx02])
      val bombTruncV1 = Word8Vector.fromList (tzifHeaderBytes (0, 0, 0, 0, 2, 1, 4) @ zeroBytes 5)
      val bombTrailV1 = Word8Vector.fromList (tzifHeaderBytes (0, 0, 0, 0, 0, 1, 4) @ ttinfoBytes (0, 0, 0) @ strBytes "UTC\000" @ [0wx42])
      val bombUnsorted = buildSyntheticV1 ([(5000, 0), (5000, 0)], [(0, 0, 0)], "UTC\000")
      val bombDecreasing = buildSyntheticV1 ([(5000, 0), (1000, 0)], [(0, 0, 0)], "UTC\000")
      val bombBadTypeIdx = buildSyntheticV1 ([(1000, 1)], [(0, 0, 0)], "UTC\000")
      val bombBadIsdst = buildSyntheticV1 ([], [(0, 2, 0)], "UTC\000")
      val bombBadUtoffMin = buildSyntheticV1 ([], [(~2147483648, 0, 0)], "UTC\000")
      val bombBadDesigIdx = buildSyntheticV1 ([], [(0, 0, 4)], "UTC\000")
      val bombNoNulAbbr = buildSyntheticV1 ([], [(0, 0, 0)], "UTCX")
      val bombBadFooter = buildSyntheticV2Or3 (50, [], [(0, 0, 0)], "UTC\000", "NOT_A_VALID_TZ")
      val bombNoNewlineFooter =
        let
          val v1Hdr = tzifHeaderBytes (50, 0, 0, 0, 0, 1, 4)
          val v1Body = ttinfoBytes (0, 0, 0) @ strBytes "UTC\000"
        in
          Word8Vector.fromList (v1Hdr @ v1Body @ v1Hdr @ v1Body @ strBytes "UTC0")
        end
    in
      check ("TZif v1 initialInfo (first non-DST) and suffix-shared abbreviations",
        #abbr (TimeZone.offsetAt (tzV1, DateTime.instantFromEpochSeconds (IntInf.fromInt 0, 0))) = "AHST"
        andalso #offsetSec (TimeZone.offsetAt (tzV1, DateTime.instantFromEpochSeconds (IntInf.fromInt 0, 0))) = ~36000
        andalso #abbr (TimeZone.offsetAt (tzV1, DateTime.instantFromEpochSeconds (IntInf.fromInt 1000, 0))) = "HDT"
        andalso #isDst (TimeZone.offsetAt (tzV1, DateTime.instantFromEpochSeconds (IntInf.fromInt 1000, 0)))
        andalso #abbr (TimeZone.offsetAt (tzV1, DateTime.instantFromEpochSeconds (IntInf.fromInt 5000, 0))) = "HST"
        andalso #offsetSec (TimeZone.offsetAt (tzV1, DateTime.instantFromEpochSeconds (IntInf.fromInt 999999, 0))) = ~36000);

      check ("TZif v2 empty footer falls back to final ttinfo",
        #offsetSec (TimeZone.offsetAt (tzV2Empty, DateTime.instantFromEpochSeconds (IntInf.fromInt 50000, 0))) = 3600
        andalso #offsetSec (TimeZone.offsetAt (tzV2Empty, DateTime.instantFromEpochSeconds (IntInf.fromInt 100000, 0))) = 7200
        andalso #offsetSec (TimeZone.offsetAt (tzV2Empty, utcInst (2099, 1, 1, 0, 0, 0))) = 7200
        andalso TimeZone.nextTransition (tzV2Empty, utcInst (2026, 1, 1, 0, 0, 0)) = NONE);

      check ("TZif v3 64-bit signed pre-1970 & post-2038 transitions + v3 extended footer",
        #offsetSec (TimeZone.offsetAt (tzV3, DateTime.instantFromEpochSeconds (IntInf.- (tPre1970, IntInf.fromInt 1), 0))) = 7200
        andalso #offsetSec (TimeZone.offsetAt (tzV3, DateTime.instantFromEpochSeconds (tPost2038, 0))) = 10800
        andalso #offsetSec (TimeZone.offsetAt (tzV3, utcInst (2060, 7, 1, 12, 0, 0))) = 10800
        andalso #offsetSec (TimeZone.offsetAt (tzV3, utcInst (2060, 1, 1, 12, 0, 0))) = 7200);

      check ("All malformed & DoS-bomb TZif payloads rejected pre-allocation with TimeZoneError",
        List.all (fn bytes => raisesTzError (fn () => TimeZone.fromTzifBytes ("Bomb", bytes))) [
          Word8Vector.fromList [],
          bombTooShort,
          bombBadMagic,
          bombBadVer,
          bombBillionTrans,
          bombZeroTypes,
          bombZeroChars,
          bombHugeTypes,
          bombHugeChars,
          bombHugeLeaps,
          bombBadIsstd,
          bombBadIsstdVal,
          bombBadIsutVal,
          bombTruncV1,
          bombTrailV1,
          bombUnsorted,
          bombDecreasing,
          bombBadTypeIdx,
          bombBadIsdst,
          bombBadUtoffMin,
          bombBadDesigIdx,
          bombNoNulAbbr,
          bombBadFooter,
          bombNoNewlineFooter
        ])
    end

  (* ---- Test Group 4: TC39 Temporal Disambiguation & RFC 9557 Offset Conflicts ---- *)

  fun dstDisambiguationAndOffsetConflictTests () =
    let
      val cache = TimeZone.defaultCache ()
      val ams = TimeZone.load (cache, "Europe/Amsterdam")
      val lordHowe = TimeZone.load (cache, "Australia/Lord_Howe")
      val apia = TimeZone.load (cache, "Pacific/Apia")

      (* Europe/Amsterdam 2026-03-29 spring-forward gap 02:00 -> 03:00 *)
      val amsGap = mkPlain (2026, 3, 29, 2, 30, 0)
      val amsBeforeGap = mkPlainNano (2026, 3, 29, 1, 59, 59, 999999999)
      val amsGapStart = mkPlain (2026, 3, 29, 2, 0, 0)
      val amsGapEndNano = mkPlainNano (2026, 3, 29, 2, 59, 59, 999999999)
      val amsAfterGap = mkPlain (2026, 3, 29, 3, 0, 0)

      (* Europe/Amsterdam 2026-10-25 fall-back fold 02:00..02:59:59 *)
      val amsFold = mkPlain (2026, 10, 25, 2, 30, 0)
      val amsBeforeFold = mkPlainNano (2026, 10, 25, 1, 59, 59, 999999999)
      val amsFoldStart = mkPlain (2026, 10, 25, 2, 0, 0)
      val amsFoldEndNano = mkPlainNano (2026, 10, 25, 2, 59, 59, 999999999)
      val amsAfterFold = mkPlain (2026, 10, 25, 3, 0, 0)

      (* Australia/Lord_Howe 30-minute gap & fold *)
      val lhGap = mkPlain (2026, 10, 4, 2, 15, 0)
      val lhFold = mkPlain (2026, 4, 5, 1, 45, 0)

      (* Pacific/Apia 2011-12-30 skipped 24-hour day *)
      val apiaSkip = mkPlain (2011, 12, 30, 12, 0, 0)
      val apiaSkipStart = mkPlain (2011, 12, 30, 0, 0, 0)
      val apiaSkipEnd = mkPlainNano (2011, 12, 30, 23, 59, 59, 999999999)

      (* Europe/Amsterdam historic 1937-07-01 28-second gap (+01:19:32 -> +01:20:00)
         and 1940-05-16 100-minute gap (+00:20:00 -> +02:00:00) *)
      val ams1937Gap = mkPlain (1937, 7, 1, 0, 0, 14)
      val ams1940Gap = mkPlain (1940, 5, 16, 1, 0, 0)

      val summerPlain = mkPlain (2026, 7, 1, 12, 0, 0)
    in
      check ("Europe/Amsterdam spring-forward gap lookup & exact nanosecond boundaries",
        (case TimeZone.lookupLocal (ams, amsBeforeGap) of
          TimeZone.Unique {info, ...} => #offsetSec info = 3600
        | _ => false)
        andalso (case TimeZone.lookupLocal (ams, amsGapStart) of
                  TimeZone.SkippedGap {gapSeconds = 3600, ...} => true
                | _ => false)
        andalso (case TimeZone.lookupLocal (ams, amsGap) of
                  TimeZone.SkippedGap {beforeInfo, afterInfo, gapSeconds, transitionAt} =>
                    #offsetSec beforeInfo = 3600
                    andalso #offsetSec afterInfo = 7200
                    andalso gapSeconds = 3600
                    andalso transitionAt = utcInst (2026, 3, 29, 1, 0, 0)
                | _ => false)
        andalso (case TimeZone.lookupLocal (ams, amsGapEndNano) of
                  TimeZone.SkippedGap {gapSeconds = 3600, ...} => true
                | _ => false)
        andalso (case TimeZone.lookupLocal (ams, amsAfterGap) of
                  TimeZone.Unique {instant, info} =>
                    instant = utcInst (2026, 3, 29, 1, 0, 0) andalso #offsetSec info = 7200
                | _ => false));

      check ("Europe/Amsterdam gap resolveLocal across all 4 TC39 Temporal disambiguation modes",
        let
          val zCompat = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (ams, amsGap)
          val zLater = TimeZone.resolveLocal TimeZone.DisambiguateLater (ams, amsGap)
          val zEarlier = TimeZone.resolveLocal TimeZone.DisambiguateEarlier (ams, amsGap)
        in
          #localPlain zCompat = mkPlain (2026, 3, 29, 3, 30, 0)
          andalso #offsetSec (#info zCompat) = 7200
          andalso #instant zCompat = utcInst (2026, 3, 29, 1, 30, 0)
          andalso #instant zLater = #instant zCompat
          andalso #localPlain zEarlier = mkPlain (2026, 3, 29, 1, 30, 0)
          andalso #offsetSec (#info zEarlier) = 3600
          andalso #instant zEarlier = utcInst (2026, 3, 29, 0, 30, 0)
          andalso raisesTzError (fn () => TimeZone.resolveLocal TimeZone.DisambiguateReject (ams, amsGap))
        end);

      check ("Europe/Amsterdam fall-back fold lookup & exact nanosecond boundaries",
        (case TimeZone.lookupLocal (ams, amsBeforeFold) of
          TimeZone.Unique {info, ...} => #offsetSec info = 7200
        | _ => false)
        andalso (case TimeZone.lookupLocal (ams, amsFoldStart) of
                  TimeZone.AmbiguousFold {earlier, later, ...} =>
                    earlier = utcInst (2026, 10, 25, 0, 0, 0)
                    andalso later = utcInst (2026, 10, 25, 1, 0, 0)
                | _ => false)
        andalso (case TimeZone.lookupLocal (ams, amsFold) of
                  TimeZone.AmbiguousFold {earlier, earlierInfo, later, laterInfo} =>
                    earlier = utcInst (2026, 10, 25, 0, 30, 0)
                    andalso #offsetSec earlierInfo = 7200
                    andalso #abbr earlierInfo = "CEST"
                    andalso later = utcInst (2026, 10, 25, 1, 30, 0)
                    andalso #offsetSec laterInfo = 3600
                    andalso #abbr laterInfo = "CET"
                | _ => false)
        andalso (case TimeZone.lookupLocal (ams, amsFoldEndNano) of
                  TimeZone.AmbiguousFold _ => true
                | _ => false)
        andalso (case TimeZone.lookupLocal (ams, amsAfterFold) of
                  TimeZone.Unique {instant, info} =>
                    instant = utcInst (2026, 10, 25, 2, 0, 0) andalso #offsetSec info = 3600
                | _ => false));

      check ("Europe/Amsterdam fold resolveLocal across all 4 TC39 Temporal disambiguation modes",
        let
          val zCompat = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (ams, amsFold)
          val zEarlier = TimeZone.resolveLocal TimeZone.DisambiguateEarlier (ams, amsFold)
          val zLater = TimeZone.resolveLocal TimeZone.DisambiguateLater (ams, amsFold)
        in
          #instant zCompat = utcInst (2026, 10, 25, 0, 30, 0)
          andalso #offsetSec (#info zCompat) = 7200
          andalso #instant zEarlier = #instant zCompat
          andalso #instant zLater = utcInst (2026, 10, 25, 1, 30, 0)
          andalso #offsetSec (#info zLater) = 3600
          andalso raisesTzError (fn () => TimeZone.resolveLocal TimeZone.DisambiguateReject (ams, amsFold))
        end);

      check ("lookupLocal at minDate/maxDate out-of-range UTC instant raises CalendarError",
        raisesCalendarError (fn () =>
          TimeZone.lookupLocal (ams, DateTime.makePlain (CivilDate.minDate, TimeOfDay.midnight)))
        andalso raisesCalendarError (fn () =>
          TimeZone.lookupLocal (
            TimeZone.load (cache, "America/New_York"),
            DateTime.makePlain (CivilDate.maxDate, TimeOfDay.maxTime))));

      check ("Australia/Lord_Howe 30-minute DST gap and fold",
        (case TimeZone.lookupLocal (lordHowe, lhGap) of
          TimeZone.SkippedGap {gapSeconds = 1800, ...} => true
        | _ => false)
        andalso #localPlain (TimeZone.resolveLocal TimeZone.DisambiguateCompatible (lordHowe, lhGap))
                = mkPlain (2026, 10, 4, 2, 45, 0)
        andalso #localPlain (TimeZone.resolveLocal TimeZone.DisambiguateEarlier (lordHowe, lhGap))
                = mkPlain (2026, 10, 4, 1, 45, 0)
        andalso (case TimeZone.lookupLocal (lordHowe, lhFold) of
                  TimeZone.AmbiguousFold {earlierInfo, laterInfo, ...} =>
                    #offsetSec earlierInfo = 39600 andalso #offsetSec laterInfo = 37800
                | _ => false));

      check ("Pacific/Apia 2011-12-30 24-hour skipped day (gapSeconds = 86400)",
        (case TimeZone.lookupLocal (apia, apiaSkip) of
          TimeZone.SkippedGap {beforeInfo, afterInfo, gapSeconds, transitionAt} =>
            #offsetSec beforeInfo = ~36000
            andalso #offsetSec afterInfo = 50400
            andalso gapSeconds = 86400
            andalso transitionAt = utcInst (2011, 12, 30, 10, 0, 0)
        | _ => false)
        andalso (case TimeZone.lookupLocal (apia, apiaSkipStart) of
                  TimeZone.SkippedGap {gapSeconds = 86400, ...} => true
                | _ => false)
        andalso (case TimeZone.lookupLocal (apia, apiaSkipEnd) of
                  TimeZone.SkippedGap {gapSeconds = 86400, ...} => true
                | _ => false)
        andalso #localPlain (TimeZone.resolveLocal TimeZone.DisambiguateCompatible (apia, apiaSkip))
                = mkPlain (2011, 12, 31, 12, 0, 0)
        andalso #localPlain (TimeZone.resolveLocal TimeZone.DisambiguateEarlier (apia, apiaSkip))
                = mkPlain (2011, 12, 29, 12, 0, 0)
        andalso raisesTzError (fn () => TimeZone.resolveLocal TimeZone.DisambiguateReject (apia, apiaSkip)));

      check ("Europe/Amsterdam historic 1937 28-second gap and 1940 100-minute gap",
        (case TimeZone.lookupLocal (ams, ams1937Gap) of
          TimeZone.SkippedGap {beforeInfo, afterInfo, gapSeconds, ...} =>
            #offsetSec beforeInfo = 4772
            andalso #offsetSec afterInfo = 4800
            andalso gapSeconds = 28
        | _ => false)
        andalso (case TimeZone.lookupLocal (ams, ams1940Gap) of
                  TimeZone.SkippedGap {beforeInfo, afterInfo, gapSeconds, ...} =>
                    #offsetSec beforeInfo = 1200
                    andalso #offsetSec afterInfo = 7200
                    andalso gapSeconds = 6000
                | _ => false));

      check ("RFC 9557 resolveWithOffset across all 4 offset_conflict policies",
        let
          (* Agreeing explicit offsets on fold select exact occurrence even under DisambiguateReject *)
          val zFoldCest =
            TimeZone.resolveWithOffset (TimeZone.OffsetReject, TimeZone.DisambiguateReject) (ams, amsFold, 7200)
          val zFoldCet =
            TimeZone.resolveWithOffset (TimeZone.OffsetReject, TimeZone.DisambiguateReject) (ams, amsFold, 3600)
          (* Conflict on unique summer time: explicit +00:00 vs zone +02:00 *)
          val zUse =
            TimeZone.resolveWithOffset (TimeZone.OffsetUseInstant, TimeZone.DisambiguateReject) (ams, summerPlain, 0)
          val zWall =
            TimeZone.resolveWithOffset (TimeZone.OffsetPreferWall, TimeZone.DisambiguateCompatible) (ams, summerPlain, 0)
          val zClipUnique =
            TimeZone.resolveWithOffset (TimeZone.OffsetClip, TimeZone.DisambiguateReject) (ams, summerPlain, 0)
          (* Conflict on spring-forward gap: 02:30+01:00 -> 01:30Z -> 03:30+02:00 *)
          val zClipGap =
            TimeZone.resolveWithOffset (TimeZone.OffsetClip, TimeZone.DisambiguateReject) (ams, amsGap, 3600)
          val zWallGapEarlier =
            TimeZone.resolveWithOffset (TimeZone.OffsetPreferWall, TimeZone.DisambiguateEarlier) (ams, amsGap, 3600)
          (* Conflict on fold: explicit +00:00 disagrees with both +02:00 and +01:00 *)
          val zWallFoldLater =
            TimeZone.resolveWithOffset (TimeZone.OffsetPreferWall, TimeZone.DisambiguateLater) (ams, amsFold, 0)
        in
          #instant zFoldCest = utcInst (2026, 10, 25, 0, 30, 0)
          andalso #instant zFoldCet = utcInst (2026, 10, 25, 1, 30, 0)
          andalso raisesTzError (fn () =>
            TimeZone.resolveWithOffset (TimeZone.OffsetReject, TimeZone.DisambiguateCompatible) (ams, summerPlain, 0))
          andalso #instant zUse = utcInst (2026, 7, 1, 12, 0, 0)
          andalso #localPlain zUse = mkPlain (2026, 7, 1, 14, 0, 0)
          andalso #localPlain zWall = summerPlain
          andalso #instant zWall = utcInst (2026, 7, 1, 10, 0, 0)
          andalso #localPlain zClipUnique = summerPlain
          andalso #instant zClipUnique = utcInst (2026, 7, 1, 10, 0, 0)
          andalso #instant zClipGap = utcInst (2026, 3, 29, 1, 30, 0)
          andalso #localPlain zClipGap = mkPlain (2026, 3, 29, 3, 30, 0)
          andalso #localPlain zWallGapEarlier = mkPlain (2026, 3, 29, 1, 30, 0)
          andalso raisesTzError (fn () =>
            TimeZone.resolveWithOffset (TimeZone.OffsetPreferWall, TimeZone.DisambiguateReject) (ams, amsGap, 3600))
          andalso #instant zWallFoldLater = utcInst (2026, 10, 25, 1, 30, 0)
          andalso raisesTzError (fn () =>
            TimeZone.resolveWithOffset (TimeZone.OffsetUseInstant, TimeZone.DisambiguateCompatible) (ams, summerPlain, 90000))
        end)
    end

  (* ---- Test Group 5: Zoned Arithmetic & Transition Stepping ---- *)

  fun zonedArithmeticAndTransitionsTests () =
    let
      val cache = TimeZone.defaultCache ()
      val ams = TimeZone.load (cache, "Europe/Amsterdam")
      val ny = TimeZone.load (cache, "America/New_York")
      val lordHowe = TimeZone.load (cache, "Australia/Lord_Howe")
      val tokyo = TimeZone.load (cache, "Asia/Tokyo")

      val oneDayDur = DateTime.durationFromSeconds (IntInf.fromInt 86400)
      val oneDayPer = {years = 0, months = 0, weeks = 0, days = 1}

      val beforeSpring = TimeZone.resolveLocal TimeZone.DisambiguateReject (ams, mkPlain (2026, 3, 28, 9, 0, 0))
      val springByDur = TimeZone.zonedAddDuration (beforeSpring, oneDayDur)
      val springByPer = TimeZone.zonedAddPeriod (CivilDate.ConstrainEndOfMonth, TimeZone.DisambiguateCompatible) (beforeSpring, oneDayPer)

      val beforeFall = TimeZone.resolveLocal TimeZone.DisambiguateReject (ams, mkPlain (2026, 10, 24, 9, 0, 0))
      val fallByDur = TimeZone.zonedAddDuration (beforeFall, oneDayDur)
      val fallByPer = TimeZone.zonedAddPeriod (CivilDate.ConstrainEndOfMonth, TimeZone.DisambiguateCompatible) (beforeFall, oneDayPer)

      val beforeGap230 = TimeZone.resolveLocal TimeZone.DisambiguateReject (ams, mkPlain (2026, 3, 28, 2, 30, 0))
      val intoGapPer = TimeZone.zonedAddPeriod (CivilDate.ConstrainEndOfMonth, TimeZone.DisambiguateCompatible) (beforeGap230, oneDayPer)

      val nySameInst = TimeZone.withZoneSameInstant (beforeSpring, ny)
      val nySameLocal = TimeZone.withZoneSameLocal TimeZone.DisambiguateCompatible (beforeSpring, ny)

      (* Transition stepping across TZif -> POSIX footer handoff in 2037..2040 *)
      val t2037Start = utcInst (2037, 1, 1, 0, 0, 0)
      fun collectNextN (tz, cur, 0, acc) = List.rev acc
        | collectNextN (tz, cur, k, acc) =
            case TimeZone.nextTransition (tz, cur) of
              NONE => List.rev acc
            | SOME tr => collectNextN (tz, #at tr, k - 1, tr :: acc)
      val amsNext8 = collectNextN (ams, t2037Start, 8, [])

      (* Verify Australia/Lord_Howe skips dummy 2038-01-19 no-op sentinel forward and backward *)
      val lhNov2037 = utcInst (2037, 11, 1, 0, 0, 0)
      val lhFeb2038 = utcInst (2038, 2, 1, 0, 0, 0)
      val lhNextAfterNov2037 = TimeZone.nextTransition (lordHowe, lhNov2037)
      val lhPrevBeforeFeb2038 = TimeZone.prevTransition (lordHowe, lhFeb2038)

      (* Sub-second nanosecond precision around transition boundary *)
      val amsSpringAt = utcInst (2026, 3, 29, 1, 0, 0)
      val amsSpringMinus1ns = utcInstNano (2026, 3, 29, 0, 59, 59, 999999999)
      val amsSpringPlus1ns = utcInstNano (2026, 3, 29, 1, 0, 0, 1)
    in
      check ("zonedAddDuration (24h elapsed -> 10:00) vs zonedAddPeriod (1 cal day -> 09:00, 23h elapsed) across spring-forward",
        #localPlain springByDur = mkPlain (2026, 3, 29, 10, 0, 0)
        andalso #localPlain springByPer = mkPlain (2026, 3, 29, 9, 0, 0)
        andalso DateTime.instantDiff (#instant beforeSpring, #instant springByPer)
                = DateTime.durationFromSeconds (IntInf.fromInt (23 * 3600)));

      check ("zonedAddDuration (24h -> 08:00) vs zonedAddPeriod (1 cal day -> 09:00, 25h elapsed) across fall-back",
        #localPlain fallByDur = mkPlain (2026, 10, 25, 8, 0, 0)
        andalso #localPlain fallByPer = mkPlain (2026, 10, 25, 9, 0, 0)
        andalso DateTime.instantDiff (#instant beforeFall, #instant fallByPer)
                = DateTime.durationFromSeconds (IntInf.fromInt (25 * 3600)));

      check ("zonedAddPeriod landing in spring-forward gap uses disambiguation",
        #localPlain intoGapPer = mkPlain (2026, 3, 29, 3, 30, 0)
        andalso raisesTzError (fn () =>
          TimeZone.zonedAddPeriod (CivilDate.ConstrainEndOfMonth, TimeZone.DisambiguateReject) (beforeGap230, oneDayPer)));

      check ("withZoneSameInstant, withZoneSameLocal, compareZonedInstant",
        #instant nySameInst = #instant beforeSpring
        andalso TimeZone.compareZonedInstant (beforeSpring, nySameInst) = EQUAL
        andalso #localPlain nySameInst = mkPlain (2026, 3, 28, 4, 0, 0)
        andalso #localPlain nySameLocal = #localPlain beforeSpring
        andalso TimeZone.compareZonedInstant (beforeSpring, nySameLocal) = LESS);

      check ("nextTransition seamlessly crosses 2037 TZif table into 2038..2040 POSIX footer",
        List.length amsNext8 = 8
        andalso List.all (fn tr => #offsetSec (#beforeInfo tr) <> #offsetSec (#afterInfo tr)) amsNext8
        andalso #at (List.nth (amsNext8, 0)) = utcInst (2037, 3, 29, 1, 0, 0)
        andalso #at (List.nth (amsNext8, 1)) = utcInst (2037, 10, 25, 1, 0, 0)
        andalso #at (List.nth (amsNext8, 2)) = utcInst (2038, 3, 28, 1, 0, 0)
        andalso #at (List.nth (amsNext8, 3)) = utcInst (2038, 10, 31, 1, 0, 0));

      check ("Australia/Lord_Howe skips dummy 2038-01-19 sentinel in nextTransition & prevTransition",
        (case lhNextAfterNov2037 of
          SOME tr =>
            #at tr = utcInst (2038, 4, 3, 15, 0, 0)
            andalso #offsetSec (#beforeInfo tr) = 39600
            andalso #offsetSec (#afterInfo tr) = 37800
        | NONE => false)
        andalso (case lhPrevBeforeFeb2038 of
                  SOME tr =>
                    #at tr = utcInst (2037, 10, 3, 15, 30, 0)
                    andalso #offsetSec (#beforeInfo tr) = 37800
                    andalso #offsetSec (#afterInfo tr) = 39600
                | NONE => false));

      check ("Asia/Tokyo has no transitions after 1951",
        TimeZone.nextTransition (tokyo, DateTime.unixEpochInstant) = NONE
        andalso Option.isSome (TimeZone.prevTransition (tokyo, DateTime.unixEpochInstant)));

      check ("Sub-second nanosecond precision on nextTransition / prevTransition",
        (case TimeZone.nextTransition (ams, amsSpringMinus1ns) of
          SOME tr => #at tr = amsSpringAt
        | NONE => false)
        andalso (case TimeZone.prevTransition (ams, amsSpringMinus1ns) of
                  SOME tr => #at tr = utcInst (2025, 10, 26, 1, 0, 0)
                | NONE => false)
        andalso (case TimeZone.prevTransition (ams, amsSpringAt) of
                  SOME tr => #at tr = amsSpringAt
                | NONE => false)
        andalso (case TimeZone.nextTransition (ams, amsSpringAt) of
                  SOME tr => #at tr = utcInst (2026, 10, 25, 1, 0, 0)
                | NONE => false)
        andalso (case TimeZone.prevTransition (ams, amsSpringPlus1ns) of
                  SOME tr => #at tr = amsSpringAt
                | NONE => false)
        andalso (case TimeZone.nextTransition (ams, amsSpringPlus1ns) of
                  SOME tr => #at tr = utcInst (2026, 10, 25, 1, 0, 0)
                | NONE => false))
    end

  (* ---- Test Group 6: LRU Cache, Path-Traversal Security & availableZones ---- *)

  fun cacheSecurityAndAvailableZonesTests () =
    let
      val offlineCache = TimeZone.createCache {zoneinfoDir = "/nonexistent/rune_zoneinfo_dir", maxEntries = 2}
      val smallCache = TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = 3}
      val defCache = TimeZone.defaultCache ()
      val zones = TimeZone.availableZones defCache

      fun isStrictlySorted [] = true
        | isStrictlySorted [_] = true
        | isStrictlySorted (a :: (rest as b :: _)) =
            String.compare (a, b) = LESS andalso isStrictlySorted rest

      fun hasPrefix (s, pref) =
        String.size s >= String.size pref
        andalso String.substring (s, 0, String.size pref) = pref

      fun hasSuffix (s, suf) =
        String.size s >= String.size suf
        andalso String.substring (s, String.size s - String.size suf, String.size suf) = suf

      fun isForbiddenListing z =
        hasPrefix (z, "posix/")
        orelse hasPrefix (z, "right/")
        orelse hasSuffix (z, ".tab")
        orelse hasSuffix (z, ".list")
        orelse hasSuffix (z, ".zi")
        orelse z = "leapseconds"
        orelse z = "localtime"
        orelse z = "posixrules"
        orelse z = "SECURITY"

      (* Exercise bounded LRU cache beyond capacity (3) *)
      val lruOrder = [
        "Europe/Amsterdam", "America/New_York", "Asia/Tokyo",
        "Europe/Amsterdam", "Australia/Sydney", "Pacific/Apia",
        "Europe/London", "America/Los_Angeles", "Europe/Amsterdam"
      ]
      val loadedOk =
        List.all (fn z => TimeZone.name (TimeZone.load (smallCache, z)) = z) lruOrder

      (* Regression check for LruCacheFn capacity=1 and capacity=2 eviction,
         recency promotion, and lookup correctness against defCache. *)
      val cap1Cache = TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = 1}
      val cap2Cache = TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = 2}
      val probeJuly = utcInst (2024, 7, 1, 12, 0, 0)
      fun matchesDef cache z =
        let
          val tz = TimeZone.load (cache, z)
          val refTz = TimeZone.load (defCache, z)
          val e1 = TimeZone.fromInstant (tz, DateTime.unixEpochInstant)
          val e2 = TimeZone.fromInstant (refTz, DateTime.unixEpochInstant)
          val j1 = TimeZone.fromInstant (tz, probeJuly)
          val j2 = TimeZone.fromInstant (refTz, probeJuly)
        in
          TimeZone.name tz = z
          andalso #info e1 = #info e2
          andalso #localPlain e1 = #localPlain e2
          andalso #info j1 = #info j2
          andalso #localPlain j1 = #localPlain j2
        end
      val evictionSeq = [
        "Europe/Amsterdam", "America/New_York", "Europe/Amsterdam",
        "Asia/Tokyo", "Australia/Sydney", "America/New_York",
        "Pacific/Apia", "Europe/London", "Europe/Amsterdam",
        "America/Los_Angeles", "Asia/Tokyo", "UTC"
      ]
      val cap1Ok = List.all (matchesDef cap1Cache) evictionSeq
      val cap2Ok = List.all (matchesDef cap2Cache) evictionSeq
    in
      check ("createCache rejects non-positive maxEntries",
        raisesTzError (fn () => TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = 0})
        andalso raisesTzError (fn () => TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = ~5}));

      check ("Offline cache supports UTC, Etc/UTC, GMT, Z and rejects missing host zones",
        TimeZone.name (TimeZone.load (offlineCache, "UTC")) = "UTC"
        andalso TimeZone.name (TimeZone.load (offlineCache, "Etc/UTC")) = "Etc/UTC"
        andalso #abbr (TimeZone.offsetAt (TimeZone.load (offlineCache, "GMT"), DateTime.unixEpochInstant)) = "GMT"
        andalso #offsetSec (TimeZone.offsetAt (TimeZone.load (offlineCache, "Z"), DateTime.unixEpochInstant)) = 0
        andalso raisesTzError (fn () => TimeZone.load (offlineCache, "Europe/Amsterdam")));

      check ("Path traversal, NUL, empty, directory, and missing zone IDs rejected",
        List.all (fn bad => raisesTzError (fn () => TimeZone.load (defCache, bad))) [
          "",
          "/",
          "/etc/passwd",
          "../etc/passwd",
          "Europe/../UTC",
          "./UTC",
          "Europe//Amsterdam",
          "Europe/Amsterdam/",
          "Europe\\Amsterdam",
          "UTC\000extra",
          "Europe",
          "Europe/No_Such_Zone_999",
          "zone.tab"
        ]);

      check ("Bounded LRU cache handles eviction and reloads cleanly",
        loadedOk andalso cap1Ok andalso cap2Ok);

      check ("availableZones returns >= 400 sorted canonical IDs excluding metadata/posix/right",
        List.length zones >= 400
        andalso isStrictlySorted zones
        andalso not (List.exists isForbiddenListing zones)
        andalso List.exists (fn z => z = "Europe/Amsterdam") zones
        andalso List.exists (fn z => z = "America/New_York") zones
        andalso List.exists (fn z => z = "Australia/Lord_Howe") zones
        andalso List.exists (fn z => z = "Pacific/Apia") zones
        andalso List.exists (fn z => z = "UTC") zones)
    end

  (* ---- Test Group 7: Live Differential Parity vs zdump & Python 3 zoneinfo ---- *)

  val differentialZones = [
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

  fun runCommandOutput (prog, args) =
    let
      val proc = Unix.execute (prog, args)
      val out = TextIO.inputAll (Unix.textInstreamOf proc)
      val status = Unix.fromStatus (Unix.reap proc)
    in
      case status of
        Unix.W_EXITED => out
      | _ => raise TimeZone.TimeZoneError ("Oracle command failed: " ^ prog)
    end

  fun parseMonthAbbr m =
    case m of
      "Jan" => 1 | "Feb" => 2 | "Mar" => 3 | "Apr" => 4
    | "May" => 5 | "Jun" => 6 | "Jul" => 7 | "Aug" => 8
    | "Sep" => 9 | "Oct" => 10 | "Nov" => 11 | "Dec" => 12
    | _ => raise TimeZone.TimeZoneError ("Unknown zdump month: " ^ m)

  fun parseSignedAsciiInt s =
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

  fun parseHmsColon s =
    case String.fields (fn c => c = #":") s of
      [h, m, sec] => (parseSignedAsciiInt h, parseSignedAsciiInt m, parseSignedAsciiInt sec)
    | _ => raise TimeZone.TimeZoneError ("Bad HMS string: " ^ s)

  fun stripPrefixVal (pref, s) =
    let
      val pLen = String.size pref
    in
      if String.size s >= pLen andalso String.substring (s, 0, pLen) = pref then
        String.extract (s, pLen, NONE)
      else
        raise TimeZone.TimeZoneError ("Expected prefix " ^ pref ^ " in " ^ s)
    end

  fun verifyZdumpLines (cache, text) =
    let
      val lines = String.fields (fn c => c = #"\n") text
      fun checkLine (line, (checked, failed, firstErr)) =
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
                if ok then (checked + 1, failed, firstErr)
                else
                  let
                    val msg =
                      case firstErr of
                        SOME _ => firstErr
                      | NONE => SOME ("zdump mismatch on: " ^ line)
                  in
                    (checked + 1, failed + 1, msg)
                  end
              end
          | _ => (checked, failed, firstErr)
        end
    in
      List.foldl checkLine (0, 0, NONE) lines
    end

  fun liveDifferentialZdumpAndPythonTests () =
    let
      val cache = TimeZone.defaultCache ()

      (* Oracle 1: Live /usr/bin/zdump across historical (1944-1946), 2011-2013 (Apia skipped day),
         modern (2024-2028), post-2038 (2049-2052), and century-boundary (2099-2101) windows. *)
      val zdOut1 = runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "1944,1946" :: differentialZones)
      val zdOut2 = runCommandOutput ("/usr/bin/zdump", ["-v", "-c", "2011,2013", "Pacific/Apia", "Europe/Moscow", "Asia/Tehran", "America/Sao_Paulo"])
      val zdOut3 = runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "2024,2028" :: differentialZones)
      val zdOut4 = runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "2049,2052" :: differentialZones)
      val zdOut5 = runCommandOutput ("/usr/bin/zdump", "-v" :: "-c" :: "2099,2101" :: differentialZones)

      val (z1, f1, e1) = verifyZdumpLines (cache, zdOut1)
      val (z2, f2, e2) = verifyZdumpLines (cache, zdOut2)
      val (z3, f3, e3) = verifyZdumpLines (cache, zdOut3)
      val (z4, f4, e4) = verifyZdumpLines (cache, zdOut4)
      val (z5, f5, e5) = verifyZdumpLines (cache, zdOut5)
      val zdTotal = z1 + z2 + z3 + z4 + z5
      val zdFailed = f1 + f2 + f3 + f4 + f5
      val _ = ignore (e1, e2, e3, e4, e5)

      (* Oracle 2: Live Python 3 zoneinfo across all 28 zones x 24 timestamps
         (pre-1970: 1900, 1945, 1969; modern: 1970, 2011, 2024..2027; future POSIX: 2038, 2045, 2050, 2100). *)
      val pyScript =
        "import datetime, zoneinfo, sys\n"
        ^ "zones = sys.argv[1:]\n"
        ^ "stamps = [\n"
        ^ "  (1900,1,15,12,0,0), (1945,6,15,12,0,0), (1969,12,31,23,59,59),\n"
        ^ "  (1970,1,1,0,0,0), (2011,12,30,9,59,59), (2011,12,30,10,0,0),\n"
        ^ "  (2024,1,15,12,0,0), (2024,7,15,12,0,0), (2025,3,30,1,0,0),\n"
        ^ "  (2025,10,26,1,0,0), (2026,3,29,0,59,59), (2026,3,29,1,0,0),\n"
        ^ "  (2026,4,5,15,0,0), (2026,10,4,15,30,0), (2026,10,25,0,59,59),\n"
        ^ "  (2026,10,25,1,0,0), (2027,6,15,12,0,0), (2038,4,4,12,0,0),\n"
        ^ "  (2045,1,15,12,0,0), (2045,7,15,12,0,0), (2050,1,15,12,0,0),\n"
        ^ "  (2050,7,15,12,0,0), (2100,1,15,12,0,0), (2100,7,15,12,0,0)\n"
        ^ "]\n"
        ^ "for z in zones:\n"
        ^ "  zi = zoneinfo.ZoneInfo(z)\n"
        ^ "  for (y,m,d,hh,mm,ss) in stamps:\n"
        ^ "    u = datetime.datetime(y,m,d,hh,mm,ss,tzinfo=datetime.timezone.utc)\n"
        ^ "    l = u.astimezone(zi)\n"
        ^ "    off = int(l.utcoffset().total_seconds())\n"
        ^ "    dst = 1 if (l.dst() and l.dst().total_seconds() != 0) else 0\n"
        ^ "    print(f'{z}|{y}|{m}|{d}|{hh}|{mm}|{ss}|{l.year}|{l.month}|{l.day}|{l.hour}|{l.minute}|{l.second}|{off}|{dst}|{l.tzname()}')\n"

      val pyOut = runCommandOutput ("/usr/bin/python3", "-c" :: pyScript :: differentialZones)
      val pyLines = String.fields (fn c => c = #"\n") pyOut
      fun checkPyLine (line, (checked, failed)) =
        if line = "" then (checked, failed)
        else
          case String.fields (fn c => c = #"|") line of
            [zone, uy, um, ud, uh, umin, us, ly, lm, ld, lh, lmin, ls, offS, dstS, abbr] =>
              let
                val inst = utcInst (
                  parseSignedAsciiInt uy, parseSignedAsciiInt um, parseSignedAsciiInt ud,
                  parseSignedAsciiInt uh, parseSignedAsciiInt umin, parseSignedAsciiInt us)
                val expectedPlain = mkPlain (
                  parseSignedAsciiInt ly, parseSignedAsciiInt lm, parseSignedAsciiInt ld,
                  parseSignedAsciiInt lh, parseSignedAsciiInt lmin, parseSignedAsciiInt ls)
                val expectedOff = parseSignedAsciiInt offS
                val expectedDst = dstS = "1"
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
          | _ => (checked + 1, failed + 1)

      val (pyTotal, pyFailed) = List.foldl checkPyLine (0, 0) pyLines

      (* Oracle 3: Live Python 3 zoneinfo fold=0 vs fold=1 parity across 8 DST folds
         (Northern, Southern, 30-min Lord Howe, +12:45 Chatham, -1h Nuuk, 24h Cairo, Dublin, NY). *)
      val pyFoldScript =
        "import datetime, zoneinfo\n"
        ^ "cases = [\n"
        ^ "  ('Europe/Amsterdam',2026,10,25,2,30,0),\n"
        ^ "  ('Europe/Dublin',2026,10,25,1,30,0),\n"
        ^ "  ('America/New_York',2026,11,1,1,30,0),\n"
        ^ "  ('America/Nuuk',2026,10,24,23,30,0),\n"
        ^ "  ('Australia/Sydney',2026,4,5,2,30,0),\n"
        ^ "  ('Australia/Lord_Howe',2026,4,5,1,45,0),\n"
        ^ "  ('Pacific/Chatham',2026,4,5,3,15,0),\n"
        ^ "  ('Africa/Cairo',2026,10,29,23,30,0)\n"
        ^ "]\n"
        ^ "for (z,y,m,d,hh,mm,ss) in cases:\n"
        ^ "  zi = zoneinfo.ZoneInfo(z)\n"
        ^ "  d0 = datetime.datetime(y,m,d,hh,mm,ss,fold=0,tzinfo=zi)\n"
        ^ "  d1 = datetime.datetime(y,m,d,hh,mm,ss,fold=1,tzinfo=zi)\n"
        ^ "  o0 = int(d0.utcoffset().total_seconds())\n"
        ^ "  o1 = int(d1.utcoffset().total_seconds())\n"
        ^ "  u0 = int(d0.timestamp())\n"
        ^ "  u1 = int(d1.timestamp())\n"
        ^ "  print(f'{z}|{y}|{m}|{d}|{hh}|{mm}|{ss}|{u0}|{o0}|{u1}|{o1}')\n"
      val pyFoldOut = runCommandOutput ("/usr/bin/python3", ["-c", pyFoldScript])
      val pyFoldLines = String.fields (fn c => c = #"\n") pyFoldOut
      fun checkFoldLine (line, (checked, failed)) =
        if line = "" then (checked, failed)
        else
          case String.fields (fn c => c = #"|") line of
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
                      earlier = expU0
                      andalso #offsetSec earlierInfo = expO0
                      andalso later = expU1
                      andalso #offsetSec laterInfo = expO1
                  | _ => false
              in
                if ok then (checked + 1, failed) else (checked + 1, failed + 1)
              end
          | _ => (checked + 1, failed + 1)
      val (foldTotal, foldFailed) = List.foldl checkFoldLine (0, 0) pyFoldLines

      (* Stress sweep: load and evaluate EVERY zone in /usr/share/zoneinfo via bounded LRU cache *)
      val sweepCache = TimeZone.createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = 32}
      val allZones = TimeZone.availableZones sweepCache
      val probeInst = utcInst (2026, 7, 1, 12, 0, 0)
      val probeFuture = utcInst (2050, 1, 15, 12, 0, 0)
      fun verifyOneZone zId =
        let
          val tz = TimeZone.load (sweepCache, zId)
          val z1 = TimeZone.fromInstant (tz, probeInst)
          val z2 = TimeZone.fromInstant (tz, probeFuture)
          val roundOk =
            case TimeZone.lookupLocal (tz, #localPlain z1) of
              TimeZone.Unique {instant, ...} => instant = probeInst
            | TimeZone.AmbiguousFold {earlier, later, ...} =>
                earlier = probeInst orelse later = probeInst
            | TimeZone.SkippedGap _ => false
        in
          TimeZone.name tz = zId
          andalso #offsetSec (#info z1) >= ~89999
          andalso #offsetSec (#info z1) <= 89999
          andalso #offsetSec (#info z2) >= ~89999
          andalso #offsetSec (#info z2) <= 89999
          andalso roundOk
        end
      val allZonesOk = List.all verifyOneZone allZones
    in
      check ("Live /usr/bin/zdump parity across 28 IANA zones (1944-2101): " ^ Int.toString zdTotal ^ " transition points, 0 mismatches",
        zdTotal >= 600 andalso zdFailed = 0);
      check ("Live Python 3 zoneinfo parity across 28 IANA zones x 24 timestamps (1900-2100): " ^ Int.toString pyTotal ^ " points, 0 mismatches",
        pyTotal = 672 andalso pyFailed = 0);
      check ("Live Python 3 zoneinfo fold=0/fold=1 parity across 8 global DST folds",
        foldTotal = 8 andalso foldFailed = 0);
      check ("Full host /usr/share/zoneinfo sweep (" ^ Int.toString (List.length allZones) ^ " TZif files) parse + round-trip cleanly",
        List.length allZones >= 400 andalso allZonesOk)
    end

  val tests =
    Test.describe "calendar/timezone_tzif"
      [Test.it "utc-and-fixed-offsets" utcAndFixedOffsetTests,
       Test.it "posix-tz-rules" posixTzRuleTests,
       Test.it "tzif-v1-v2-v3-and-dos-hardening" tzifBinaryAndBombTests,
       Test.it "dst-disambiguation-and-offset-conflict" dstDisambiguationAndOffsetConflictTests,
       Test.it "zoned-arithmetic-and-transitions" zonedArithmeticAndTransitionsTests,
       Test.it "lru-cache-security-and-available-zones" cacheSecurityAndAvailableZonesTests,
       Test.it "live-differential-zdump-and-python-zoneinfo" liveDifferentialZdumpAndPythonTests]
end

structure CalendarTimeZoneTestsMain =
  Main (struct val name = "calendar/timezone_tzif" val tests = CalendarTimeZoneTests.tests end)
val () = CalendarTimeZoneTestsMain.main ()
