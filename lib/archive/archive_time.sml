(* Archive timestamp codecs bridging MS-DOS, NTFS FILETIME, and unsigned
   32-bit Unix epoch seconds to `lib/calendar`.

   Implements: ARCHIVE_TIME *)
structure ArchiveTime :> ARCHIVE_TIME =
struct
  val dosEpoch : DateTime.plain =
    DateTime.makePlain (CivilDate.fromYmd {year = 1980, month = 1, day = 1}, TimeOfDay.midnight)

  fun clamp (lo, hi, v) = if v < lo then lo else if v > hi then hi else v

  fun decodeDosDateTime {dosDate, dosTime} : DateTime.plain =
    let
      val wDate = Word.fromInt dosDate
      val wTime = Word.fromInt dosTime
      val year = 1980 + Word.toInt (Word.andb (Word.>> (wDate, 0w9), 0w127))
      val month = clamp (1, 12, Word.toInt (Word.andb (Word.>> (wDate, 0w5), 0w15)))
      val maxDay = CivilDate.daysInMonth (year, month)
      val day = clamp (1, maxDay, Word.toInt (Word.andb (wDate, 0w31)))
      val hour = clamp (0, 23, Word.toInt (Word.andb (Word.>> (wTime, 0w11), 0w31)))
      val minute = clamp (0, 59, Word.toInt (Word.andb (Word.>> (wTime, 0w5), 0w63)))
      val second = clamp (0, 58, 2 * Word.toInt (Word.andb (wTime, 0w31)))
      val d = CivilDate.fromYmd {year = year, month = month, day = day}
      val t = TimeOfDay.fromHms {hour = hour, minute = minute, second = second}
    in
      DateTime.makePlain (d, t)
    end

  fun encodeDosDateTime (p : DateTime.plain) : {dosDate : int, dosTime : int} =
    let
      val {year, month, day} = CivilDate.toYmd (DateTime.plainDate p)
      val {hour, minute, second, ...} = TimeOfDay.toHmsNano (DateTime.plainTime p)
      val (y, mo, da, h, mi, s) =
        if year < 1980 then (1980, 1, 1, 0, 0, 0)
        else if year > 2107 then (2107, 12, 31, 23, 59, 58)
        else (year, month, day, hour, minute, second)
      val dosDate = (y - 1980) * 512 + mo * 32 + da
      val dosTime = h * 2048 + mi * 32 + (s div 2)
    in
      {dosDate = dosDate, dosTime = dosTime}
    end

  fun decodeDosPacked32 (w : Word32.word) : DateTime.plain option =
    if w = 0w0 then NONE
    else
      let
        val dosDate = Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFFFF))
        val dosTime = Word32.toInt (Word32.andb (w, 0wxFFFF))
      in
        SOME (decodeDosDateTime {dosDate = dosDate, dosTime = dosTime})
      end

  fun encodeDosPacked32 (p : DateTime.plain) : Word32.word =
    let
      val {dosDate, dosTime} = encodeDosDateTime p
    in
      Word32.orb (Word32.<< (Word32.fromInt dosDate, 0w16), Word32.fromInt dosTime)
    end

  val ntfsEpochDeltaTicks : IntInf.int =
    IntInf.* (IntInf.fromInt 11644473600, IntInf.fromInt 10000000)

  fun ntfsTicksToInstant (ticks : IntInf.int) : DateTime.instant =
    let
      val deltaTicks = IntInf.- (ticks, ntfsEpochDeltaTicks)
      val nanos = IntInf.* (deltaTicks, IntInf.fromInt 100)
    in
      DateTime.instantFromEpochNanos nanos
    end

  fun instantToNtfsTicks (inst : DateTime.instant) : IntInf.int =
    let
      val nanos = DateTime.instantToEpochNanos inst
      val ticks = IntInf.div (nanos, IntInf.fromInt 100)
    in
      IntInf.+ (ticks, ntfsEpochDeltaTicks)
    end

  val maxU32Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)

  fun unixU32ToInstant (w : Word32.word) : DateTime.instant option =
    if w = 0w0 then NONE
    else SOME (DateTime.instantFromEpochSeconds (Word32.toLargeInt w, 0))

  fun instantToUnixU32 (inst : DateTime.instant) : Word32.word =
    let
      val (secs, _) = DateTime.instantToEpochSeconds inst
    in
      if IntInf.<= (secs, IntInf.fromInt 0) then 0w0
      else if IntInf.>= (secs, maxU32Inf) then 0wxFFFFFFFF
      else Word32.fromLargeInt secs
    end
end
