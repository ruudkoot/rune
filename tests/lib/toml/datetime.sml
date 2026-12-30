(* libraries: test/unit calendar toml *)
(* Native TOML temporal types over lib/calendar (docs/plans/lib/toml.md, M9). *)
structure TomlDateTimeTest =
struct
  val check = Expect.that

  fun raisesCat cat f =
    (ignore (f ()); false)
    handle TomlPos.TomlError e => #category e = cat

  val tests = [
    Test.it "offset date-time: Z, -00:00, fixed offset, lowercase t/z, space sep" (fn () =>
      let
        val dt1 = TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 "1979-05-27T07:32:00Z"
        val dt2 = TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 "1979-05-27T00:32:00-07:00"
        val dt3 = TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 "1979-05-27 07:32:00-00:00"
        val dt4 = TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 "1979-05-27t07:32:00z"
      in
        check ("dt1=dt2 instant", TomlDateTime.equalInstant (dt1, dt2));
        check ("dt1<>dt2 strict offset", not (TomlDateTime.equalOffset (dt1, dt2)));
        check ("dt1=dt4 strict", TomlDateTime.equalOffset (dt1, dt4));
        check ("-00:00 formatted", TomlDateTime.formatOffsetDateTime dt3 = "1979-05-27T07:32:00-00:00");
        check ("-07:00 formatted", TomlDateTime.formatOffsetDateTime dt2 = "1979-05-27T00:32:00-07:00");
        check ("Z formatted", TomlDateTime.formatOffsetDateTime dt1 = "1979-05-27T07:32:00Z");
        check ("dt1=dt3 instant", TomlDateTime.equalInstant (dt1, dt3))
      end),

    Test.it "sub-nanosecond truncation (never rounding)" (fn () =>
      let
        val t1 = TomlDateTime.parseLocalTime TomlConfig.V1_1 "00:32:00.12345678999999"
        val t2 = TomlDateTime.parseLocalTime TomlConfig.V1_1 "00:32:00.5"
        val t3 = TomlDateTime.parseLocalTime TomlConfig.V1_1 "00:32:00.000"
      in
        check ("truncated not rounded", TimeOfDay.nanosecond t1 = 123456789);
        check ("format 9 digits", TomlDateTime.formatLocalTime t1 = "00:32:00.123456789");
        check ("half second", TimeOfDay.nanosecond t2 = 500000000 andalso TomlDateTime.formatLocalTime t2 = "00:32:00.5");
        check ("zero frac omitted", TomlDateTime.formatLocalTime t3 = "00:32:00")
      end),

    Test.it "proleptic Gregorian leap years including year 0000" (fn () =>
      let
        val d0 = TomlDateTime.parseLocalDate "0000-02-29"
        val d2000 = TomlDateTime.parseLocalDate "2000-02-29"
        val d9999 = TomlDateTime.parseLocalDate "9999-12-31"
      in
        check ("0000-02-29 formatted", TomlDateTime.formatLocalDate d0 = "0000-02-29");
        check ("2000-02-29 ymd", CivilDate.toYmd d2000 = {year = 2000, month = 2, day = 29});
        check ("9999-12-31", TomlDateTime.formatLocalDate d9999 = "9999-12-31");
        check ("1900-02-29 rejected", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.parseLocalDate "1900-02-29"));
        check ("2025-02-29 rejected", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.parseLocalDate "2025-02-29"));
        check ("year 10000 rejected on format", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.formatLocalDate (CivilDate.fromYmd {year = 10000, month = 1, day = 1})))
      end),

    Test.it "TOML 1.1.0 optional seconds vs TOML 1.0.0 rejection & invalid syntax" (fn () =>
      let
        val lt = TomlDateTime.parseLocalTime TomlConfig.V1_1 "07:32"
        val ldt = TomlDateTime.parseLocalDateTime TomlConfig.V1_1 "1979-05-27 07:32"
        val odt = TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 "1979-05-27 07:32-07:00"
      in
        check ("lt 07:32 -> 07:32:00", TomlDateTime.formatLocalTime lt = "07:32:00");
        check ("ldt 07:32", TomlDateTime.formatLocalDateTime ldt = "1979-05-27T07:32:00");
        check ("odt 07:32", TomlDateTime.formatOffsetDateTime odt = "1979-05-27T07:32:00-07:00");
        check ("1.0 rejects omitted sec time", raisesCat TomlPos.VersionError (fn () => TomlDateTime.parseLocalTime TomlConfig.V1_0 "07:32"));
        check ("1.0 rejects omitted sec odt", raisesCat TomlPos.VersionError (fn () => TomlDateTime.parseOffsetDateTime TomlConfig.V1_0 "1979-05-27T07:32Z"));
        check ("leap sec :60 rejected", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.parseLocalTime TomlConfig.V1_1 "23:59:60"));
        check ("frac without sec rejected", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.parseLocalTime TomlConfig.V1_1 "07:32.5"));
        check ("trailing dot rejected", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.parseLocalTime TomlConfig.V1_1 "07:32:00."));
        check ("offset +24:00 rejected", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 "1979-05-27T07:32:00+24:00"));
        check ("tab separator rejected", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.parseLocalDateTime TomlConfig.V1_1 "1979-05-27\t07:32:00"))
      end),

    Test.it "total ordering across all four temporal kinds" (fn () =>
      let
        val a = TomlDateTime.OffsetDateTime (TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 "2026-01-01T00:00:00Z")
        val b = TomlDateTime.LocalDateTime (TomlDateTime.parseLocalDateTime TomlConfig.V1_1 "2026-01-01T00:00:00")
        val c = TomlDateTime.LocalDate (TomlDateTime.parseLocalDate "2026-01-01")
        val d = TomlDateTime.LocalTime (TomlDateTime.parseLocalTime TomlConfig.V1_1 "00:00:00")
      in
        check ("a < b", TomlDateTime.compareTemporal (a, b) = LESS);
        check ("b < c", TomlDateTime.compareTemporal (b, c) = LESS);
        check ("c < d", TomlDateTime.compareTemporal (c, d) = LESS);
        check ("d > a", TomlDateTime.compareTemporal (d, a) = GREATER)
      end),

    Test.it "regression: invalid direct FixedOffset rejected on format and projection" (fn () =>
      let
        val okDt = TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 "2020-01-01T00:00:00Z"
        val badHi = {instant = #instant okDt, offset = TomlDateTime.FixedOffset 1440}
        val badLo = {instant = #instant okDt, offset = TomlDateTime.FixedOffset ~1440}
        val maxPos = TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 "2020-01-01T00:00:00+23:59"
        val maxNeg = TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 "2020-01-01T00:00:00-23:59"
      in
        check ("FixedOffset 1440 rejected on format", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.formatOffsetDateTime badHi));
        check ("FixedOffset ~1440 rejected on format", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.formatOffsetDateTime badLo));
        check ("FixedOffset 1440 rejected on offsetToLocalPlain", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.offsetToLocalPlain badHi));
        check ("+23:59 round-trip", TomlDateTime.formatOffsetDateTime maxPos = "2020-01-01T00:00:00+23:59");
        check ("-23:59 round-trip", TomlDateTime.formatOffsetDateTime maxNeg = "2020-01-01T00:00:00-23:59");
        check ("24:00:00 rejected", raisesCat TomlPos.DateTimeError (fn () => TomlDateTime.parseLocalTime TomlConfig.V1_1 "24:00:00"));
        check ("TomlBuild.offsetDateTime eagerly validates offset",
          raisesCat TomlPos.DateTimeError (fn () => TomlBuild.offsetDateTime badHi));
        check ("TomlBuild.localDateTime eagerly validates year <= 9999",
          raisesCat TomlPos.DateTimeError (fn () =>
            TomlBuild.localDateTime (DateTime.makePlain (CivilDate.fromYmd {year = 10000, month = 1, day = 1}, TimeOfDay.midnight))))
      end)
  ]

  val suite = Test.describe "toml/datetime" tests
end

structure TomlDateTimeMain = Main (struct val name = "toml/datetime" val tests = TomlDateTimeTest.suite end)
val () = TomlDateTimeMain.main ()
