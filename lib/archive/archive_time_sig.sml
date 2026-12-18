(* Archive timestamp codecs bridging MS-DOS 16/32-bit timestamps, Windows
   NTFS 100-ns FILETIME ticks, and unsigned 32-bit Unix epoch seconds directly
   to `lib/calendar`.

   Area: Compression and archives *)
signature ARCHIVE_TIME =
sig
  (* MS-DOS epoch `1980-01-01 00:00:00`. *)
  val dosEpoch : DateTime.plain

  (* `decodeDosDateTime {dosDate, dosTime}` decodes MS-DOS 16-bit date and time to `DateTime.plain` (clamping invalid calendar fields safely). *)
  val decodeDosDateTime : {dosDate : int, dosTime : int} -> DateTime.plain

  (* `encodeDosDateTime plain` packs `plain` into `{dosDate, dosTime}`, clamping to `1980-01-01 00:00:00 .. 2107-12-31 23:59:58`.

     Example: `decodeDosDateTime (encodeDosDateTime dosEpoch) = dosEpoch` *)
  val encodeDosDateTime : DateTime.plain -> {dosDate : int, dosTime : int}

  (* `decodeDosPacked32 w` unpacks an ARJ/DOS 32-bit timestamp `(dosDate << 16) | dosTime` (returning `NONE` when `w = 0w0`). *)
  val decodeDosPacked32 : Word32.word -> DateTime.plain option

  (* `encodeDosPacked32 plain` packs `plain` into a 32-bit ARJ/DOS timestamp `(dosDate << 16) | dosTime`.

     Example: `decodeDosPacked32 (encodeDosPacked32 dosEpoch) = SOME dosEpoch` *)
  val encodeDosPacked32 : DateTime.plain -> Word32.word

  (* `ntfsTicksToInstant ticks` converts Windows FILETIME 100-ns ticks since `1601-01-01T00:00:00Z` to `DateTime.instant`. *)
  val ntfsTicksToInstant : IntInf.int -> DateTime.instant

  (* `instantToNtfsTicks inst` converts `DateTime.instant` to Windows FILETIME 100-ns ticks.

     Example: `ntfsTicksToInstant (instantToNtfsTicks DateTime.unixEpochInstant) = DateTime.unixEpochInstant` *)
  val instantToNtfsTicks : DateTime.instant -> IntInf.int

  (* `unixU32ToInstant w` converts an unsigned 32-bit Unix epoch second value (`0..4294967295`, `1970..2106`) to `DateTime.instant` (returning `NONE` for `0w0`). *)
  val unixU32ToInstant : Word32.word -> DateTime.instant option

  (* `instantToUnixU32 inst` converts `DateTime.instant` to unsigned 32-bit Unix epoch seconds (clamped to `0..0xFFFFFFFF`).

     Example: `unixU32ToInstant (instantToUnixU32 (DateTime.instantFromEpochSeconds (IntInf.fromInt 1234567890, 0))) = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1234567890, 0))` *)
  val instantToUnixU32 : DateTime.instant -> Word32.word
end
