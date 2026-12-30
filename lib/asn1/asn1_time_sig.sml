(* Strict ITU-T X.690 and X.680:2008+ ASN.1 temporal codecs over `lib/calendar`.

   Covers `UTCTime`, `GeneralizedTime`, `TIME`, `DATE`, `TIME-OF-DAY`,
   `DATE-TIME`, and `DURATION` values bridged directly to `lib/calendar`.

   Area: Data formats *)
signature ASN1_TIME =
sig
  (* Time zone offset representation preserved for BER round-tripping. *)
  datatype zone =
      Utc                  (* Trailing `Z` (required by DER/CER). *)
    | OffsetMinutes of int (* Explicit `+/-HHMM` offset in minutes (BER only). *)
    | Local                (* Floating local time with no zone designator (`GeneralizedTime` BER only). *)

  (* Decoded `UTCTime` bridged to `lib/calendar`. *)
  type utc_time = {
    date : CivilDate.t,
    time : TimeOfDay.t,
    hasSeconds : bool,
    zone : zone
  }

  (* Decoded `GeneralizedTime` bridged to `lib/calendar`. *)
  type generalized_time = {
    date : CivilDate.t,
    time : TimeOfDay.t,
    fracDigits : string option, (* Preserves exact fractional precision beyond ns if any. *)
    zone : zone
  }

  (* `parseUtcTime cfg s` parses a `UTCTime` string under `cfg` (enforcing DER
     seconds + `Z` when `rule = Der | Cer`, using `utcTimePivot` for 2-digit years).

     Raises: `Asn1Pos.Asn1Error` (`Content` or `Canonical`) on invalid syntax or date.

     Example: `CivilDate.toYmd (#date (Asn1Time.parseUtcTime Asn1Config.der "261212103000Z")) = {year = 2026, month = 12, day = 12}` *)
  val parseUtcTime : Asn1Config.config -> string -> utc_time

  (* `formatUtcTimeDer u` formats `u` in strict canonical DER `YYMMDDhhmmssZ` UTC form.

     Raises: `Asn1Pos.Asn1Error` (`Serialization`) if the UTC year falls outside 1950..2049. *)
  val formatUtcTimeDer : utc_time -> string

  (* `formatUtcTimeBer u` formats `u` preserving `hasSeconds` and `zone`. *)
  val formatUtcTimeBer : utc_time -> string

  (* `utcTimeFromInstant inst` constructs a canonical UTC `utc_time` from a `DateTime.instant`. *)
  val utcTimeFromInstant : DateTime.instant -> utc_time

  (* `utcTimeToInstant u` converts `u` to an exact `lib/calendar` `DateTime.instant`. *)
  val utcTimeToInstant : utc_time -> DateTime.instant

  (* `parseGeneralizedTime cfg s` parses a `GeneralizedTime` string under `cfg`
     (enforcing DER `YYYYMMDDhhmmss[.f...]Z` with no trailing fractional zeros).

     Raises: `Asn1Pos.Asn1Error` (`Content` or `Canonical`) on invalid syntax or non-DER form. *)
  val parseGeneralizedTime : Asn1Config.config -> string -> generalized_time

  (* `formatGeneralizedTimeDer g` formats `g` in strict canonical DER `YYYYMMDDhhmmss[.f...]Z`.

     Raises: `Asn1Pos.Asn1Error` (`Serialization`) if `zone = Local` or year outside `0000..9999`. *)
  val formatGeneralizedTimeDer : generalized_time -> string

  (* `formatGeneralizedTimeBer g` formats `g` preserving `zone` and precision. *)
  val formatGeneralizedTimeBer : generalized_time -> string

  (* `generalizedTimeFromInstant inst` constructs a canonical UTC `generalized_time`. *)
  val generalizedTimeFromInstant : DateTime.instant -> generalized_time

  (* `generalizedTimeToInstant g` converts `g` to `SOME instant`, or `NONE` if `zone = Local`. *)
  val generalizedTimeToInstant : generalized_time -> DateTime.instant option

  (* `generalizedTimeToPlain g` projects the wall-clock `DateTime.plain` of `g`. *)
  val generalizedTimeToPlain : generalized_time -> DateTime.plain

  (* ---- ITU-T X.680:2008+ ISO 8601 Temporal Types (tags 14, 31-34) ---- *)

  (* `parseDate s` parses an X.680 `DATE` (`YYYY-MM-DD`) into `CivilDate.t`.

     Raises: `Asn1Pos.Asn1Error` (`Content`) on invalid syntax or date. *)
  val parseDate : string -> CivilDate.t

  (* `formatDate d` formats `d` as X.680 `DATE` (`YYYY-MM-DD`). *)
  val formatDate : CivilDate.t -> string

  (* `parseTimeOfDay s` parses an X.680 `TIME-OF-DAY` (`HH:MM:SS[.fff]`) into `TimeOfDay.t`.

     Raises: `Asn1Pos.Asn1Error` (`Content`) on invalid syntax or time. *)
  val parseTimeOfDay : string -> TimeOfDay.t

  (* `formatTimeOfDay t` formats `t` as X.680 `TIME-OF-DAY`. *)
  val formatTimeOfDay : TimeOfDay.t -> string

  (* `parseDateTime s` parses an X.680 `DATE-TIME` (`YYYY-MM-DDTHH:MM:SS[.fff]`) into `DateTime.plain`.

     Raises: `Asn1Pos.Asn1Error` (`Content`) on invalid syntax. *)
  val parseDateTime : string -> DateTime.plain

  (* `formatDateTime p` formats `p` as X.680 `DATE-TIME`. *)
  val formatDateTime : DateTime.plain -> string

  (* `parseDuration s` parses an X.680 `DURATION` (ISO 8601 `P...`) into `DateTime.duration`.

     Raises: `Asn1Pos.Asn1Error` (`Content`) on invalid duration syntax. *)
  val parseDuration : string -> DateTime.duration

  (* `formatDuration d` formats `d` as ISO 8601 `DURATION`. *)
  val formatDuration : DateTime.duration -> string

  (* `compareUtcTime (a, b)` orders two `utc_time` values chronologically. *)
  val compareUtcTime : utc_time * utc_time -> order

  (* `compareGeneralizedTime (a, b)` orders two `generalized_time` values deterministically. *)
  val compareGeneralizedTime : generalized_time * generalized_time -> order
end
