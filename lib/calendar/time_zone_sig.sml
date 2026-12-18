(* Pure-SML IANA RFC 8536 TZif (v1/v2/v3) and POSIX.1-2017 TZ rule engine with
   TC39 Temporal DST disambiguation and ZonedDateTime arithmetic.

   Area: Mathematics, time, and finance *)
signature TIME_ZONE =
sig
  (* Immutable compiled time zone (UTC, fixed east-of-UTC offset, POSIX rule, or RFC 8536 TZif table). *)
  type t

  (* Raised on malformed TZif payloads, invalid POSIX TZ rules, missing zone files, or rejected gaps/folds. *)
  exception TimeZoneError of string

  (* Policy for resolving skipped DST spring-forward gaps and ambiguous fall-back folds (TC39 Temporal). *)
  datatype disambiguation =
      DisambiguateCompatible (* Earlier offset for fold, later (shifted forward) for gap. *)
    | DisambiguateEarlier    (* Earlier offset for both fold and gap. *)
    | DisambiguateLater      (* Later offset for both fold and gap. *)
    | DisambiguateReject     (* Raise `TimeZoneError` on any gap or fold. *)

  (* Policy when parsing a timestamp whose explicit offset disagrees with its named IANA time zone (RFC 9557). *)
  datatype offset_conflict =
      OffsetReject     (* Raise `TimeZoneError` when explicit offset disagrees with zone offset. *)
    | OffsetUseInstant (* Trust the explicit offset instant and project into the named zone. *)
    | OffsetPreferWall (* Re-resolve the wall-clock reading in the named zone using disambiguation. *)
    | OffsetClip       (* Preserve wall clock when valid for the zone, else fall back to explicit offset instant. *)

  (* Offset metadata in effect at a particular instant. *)
  type offset_info = {
    offsetSec : int, (* East of UTC in seconds (`+3600 = UTC+01:00`). *)
    abbr : string,   (* Short time-zone abbreviation (for example `"CET"`, `"CEST"`, or `"UTC"`). *)
    isDst : bool     (* `true` when daylight saving time is in effect. *)
  }

  (* Single UTC offset transition. *)
  type transition = {
    at : DateTime.instant,   (* Exact UTC instant at which `afterInfo` takes effect. *)
    beforeInfo : offset_info, (* Offset metadata immediately prior to `at`. *)
    afterInfo : offset_info  (* Offset metadata starting at `at`. *)
  }

  (* Result of mapping a civil wall-clock `DateTime.plain` into a time zone. *)
  datatype local_lookup =
      Unique of {instant : DateTime.instant, info : offset_info} (* Wall-clock time maps unambiguously to one instant. *)
    | AmbiguousFold of {
        earlier : DateTime.instant, earlierInfo : offset_info,
        later : DateTime.instant, laterInfo : offset_info
      } (* Wall-clock time occurs twice across a fall-back transition. *)
    | SkippedGap of {
        beforeInfo : offset_info,
        afterInfo : offset_info,
        gapSeconds : int,
        transitionAt : DateTime.instant
      } (* Wall-clock time falls inside a skipped spring-forward transition. *)

  (* Timezone-aware date-time binding an unambiguous instant to a zone and its local reading. *)
  type zoned = {
    instant : DateTime.instant,
    zone : t,
    localPlain : DateTime.plain,
    info : offset_info
  }

  (* Bounded LRU cache for host `/usr/share/zoneinfo` TZif lookups. *)
  type tz_cache

  (* The built-in UTC time zone (`offsetSec = 0`, `isDst = false`).

     Example: `#offsetSec (offsetAt (utc, DateTime.unixEpochInstant)) = 0 andalso not (#isDst (offsetAt (utc, DateTime.unixEpochInstant)))` *)
  val utc : t

  (* `fixedOffset offsetSec` creates a fixed ISO east-of-UTC offset zone (`+3600 = UTC+01:00`).

     Raises: `TimeZoneError` if `offsetSec` lies outside valid bounds.

     Example: `#offsetSec (offsetAt (fixedOffset 3600, DateTime.unixEpochInstant)) = 3600` *)
  val fixedOffset : int -> t

  (* `name tz` returns the canonical identifier of `tz`. *)
  val name : t -> string

  (* `fromTzifBytes (id, bytes)` compiles an RFC 8536 TZif v1/v2/v3 binary payload named `id`.

     Raises: `TimeZoneError` on malformed, truncated, unsorted, or out-of-bounds payloads. *)
  val fromTzifBytes : string * Word8Vector.vector -> t

  (* `fromPosixTz (id, rule)` compiles a POSIX.1-2017 TZ rule string named `id`.

     Raises: `TimeZoneError` if `rule` is syntactically invalid. *)
  val fromPosixTz : string * string -> t

  (* `createCache {zoneinfoDir, maxEntries}` creates a bounded LRU zoneinfo cache rooted at `zoneinfoDir`.

     Raises: `TimeZoneError` if `maxEntries <= 0`. *)
  val createCache : {zoneinfoDir : string, maxEntries : int} -> tz_cache

  (* `defaultCache ()` returns a bounded LRU cache targeting `/usr/share/zoneinfo`. *)
  val defaultCache : unit -> tz_cache

  (* `load (cache, id)` loads and caches IANA time zone `id` from `cache`.

     Raises: `TimeZoneError` on invalid zone names, path traversal, missing files, or malformed TZif data. *)
  val load : tz_cache * string -> t

  (* `availableZones cache` lists available zone identifiers under the cache's zoneinfo directory. *)
  val availableZones : tz_cache -> string list

  (* `offsetAt (tz, inst)` returns the `offset_info` active in `tz` at UTC instant `inst`. *)
  val offsetAt : t * DateTime.instant -> offset_info

  (* `nextTransition (tz, inst)` returns the first offset transition strictly after `inst`, if any. *)
  val nextTransition : t * DateTime.instant -> transition option

  (* `prevTransition (tz, inst)` returns the latest offset transition at or before `inst`, if any. *)
  val prevTransition : t * DateTime.instant -> transition option

  (* `lookupLocal (tz, plain)` classifies wall-clock `plain` in `tz` as `Unique`, `AmbiguousFold`, or `SkippedGap`. *)
  val lookupLocal : t * DateTime.plain -> local_lookup

  (* `fromInstant (tz, inst)` projects UTC instant `inst` into a `zoned` reading in `tz`. *)
  val fromInstant : t * DateTime.instant -> zoned

  (* `resolveLocal mode (tz, plain)` resolves wall-clock `plain` in `tz` using DST disambiguation `mode`.

     Raises: `TimeZoneError` if `mode` is `DisambiguateReject` on a gap or fold. *)
  val resolveLocal : disambiguation -> t * DateTime.plain -> zoned

  (* `resolveWithOffset (conflict, disamb) (tz, plain, offsetSec)` resolves `plain` with explicit `offsetSec` in `tz`.

     Raises: `TimeZoneError` if `conflict` or `disamb` rejects the input. *)
  val resolveWithOffset : offset_conflict * disambiguation -> t * DateTime.plain * int -> zoned

  (* `zonedAddDuration (z, dur)` advances `z` by exact elapsed duration `dur` on the UTC timeline. *)
  val zonedAddDuration : zoned * DateTime.duration -> zoned

  (* `zonedAddPeriod (roll, disamb) (z, per)` adds calendar period `per` to `#localPlain z` and re-resolves in `#zone z`. *)
  val zonedAddPeriod : CivilDate.roll_month_mode * disambiguation -> zoned * CivilDate.period -> zoned

  (* `withZoneSameInstant (z, tz)` re-projects `#instant z` into time zone `tz`. *)
  val withZoneSameInstant : zoned * t -> zoned

  (* `withZoneSameLocal disamb (z, tz)` re-interprets `#localPlain z` in time zone `tz` using `disamb`. *)
  val withZoneSameLocal : disambiguation -> zoned * t -> zoned

  (* `compareZonedInstant (a, b)` orders two zoned date-times by their underlying UTC instants. *)
  val compareZonedInstant : zoned * zoned -> order
end
