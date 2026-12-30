(* Shared resource and security limits presets and quota validators for
   Rune archive libraries.

   Implements: ARCHIVE_LIMITS *)
structure ArchiveLimits :> ARCHIVE_LIMITS =
struct
  type base_limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool
  }

  val oneKiB : IntInf.int = IntInf.fromInt 1024
  val oneMiB : IntInf.int = IntInf.fromInt (1024 * 1024)
  val sixteenMiB : IntInf.int = IntInf.fromInt (16 * 1024 * 1024)
  val sixtyFourMiB : IntInf.int = IntInf.fromInt (64 * 1024 * 1024)
  val twoFiftySixMiB : IntInf.int = IntInf.fromInt (256 * 1024 * 1024)
  val oneGiB : IntInf.int = IntInf.* (IntInf.fromInt 1024, oneMiB)
  val fourGiB : IntInf.int = IntInf.* (IntInf.fromInt 4096, oneMiB)

  val defaultBaseLimits : base_limits = {
    maxEntries = SOME 65535,
    maxEntryUncompressed = SOME twoFiftySixMiB,
    maxTotalUncompressed = SOME oneGiB,
    maxCompressionRatio = SOME 100,
    ratioMinBytes = oneMiB,
    allowPrefixBytes = true,
    allowTrailingBytes = true,
    allowDuplicateNames = false
  }

  val strictBaseLimits : base_limits = {
    maxEntries = SOME 65535,
    maxEntryUncompressed = SOME twoFiftySixMiB,
    maxTotalUncompressed = SOME oneGiB,
    maxCompressionRatio = SOME 100,
    ratioMinBytes = oneMiB,
    allowPrefixBytes = false,
    allowTrailingBytes = false,
    allowDuplicateNames = false
  }

  val lenientBaseLimits : base_limits = {
    maxEntries = SOME 262144,
    maxEntryUncompressed = SOME oneGiB,
    maxTotalUncompressed = SOME fourGiB,
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = oneMiB,
    allowPrefixBytes = true,
    allowTrailingBytes = true,
    allowDuplicateNames = true
  }

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1

  fun isRatioExceeded {maxRatio, ratioMinBytes, compressed, uncompressed} : bool =
    case maxRatio of
      NONE => false
    | SOME r =>
        if IntInf.< (uncompressed, zero) orelse IntInf.< (compressed, zero) then true
        else
          let
            val minB = if IntInf.< (ratioMinBytes, zero) then zero else ratioMinBytes
          in
            if IntInf.<= (uncompressed, minB) then false
            else if r <= 0 then true
            else
              let
                val denom = if IntInf.<= (compressed, zero) then one else compressed
                val cap = IntInf.* (IntInf.fromInt r, denom)
              in
                IntInf.> (uncompressed, cap)
              end
          end

  fun checkEntryCount {maxEntries, count, onExceeded} : unit =
    if count < 0 then
      (ignore (onExceeded "negative entry count"); raise Fail "negative entry count")
    else
      case maxEntries of
        NONE => ()
      | SOME m =>
          if count > m then
            (ignore (onExceeded ("entry count " ^ Int.toString count ^ " exceeds maxEntries " ^ Int.toString m));
             raise Fail "entry count limit exceeded")
          else ()

  fun checkEntrySize {maxEntryUncompressed, size, onExceeded} : unit =
    if IntInf.< (size, zero) then
      (ignore (onExceeded "negative entry size"); raise Fail "negative entry size")
    else
      case maxEntryUncompressed of
        NONE => ()
      | SOME m =>
          if IntInf.> (size, m) then
            (ignore (onExceeded ("entry size " ^ IntInf.toString size ^ " exceeds maxEntryUncompressed " ^ IntInf.toString m));
             raise Fail "entry size limit exceeded")
          else ()

  fun checkTotalSize {maxTotalUncompressed, total, onExceeded} : unit =
    if IntInf.< (total, zero) then
      (ignore (onExceeded "negative total size"); raise Fail "negative total size")
    else
      case maxTotalUncompressed of
        NONE => ()
      | SOME m =>
          if IntInf.> (total, m) then
            (ignore (onExceeded ("total size " ^ IntInf.toString total ^ " exceeds maxTotalUncompressed " ^ IntInf.toString m));
             raise Fail "total size limit exceeded")
          else ()

  fun checkCompressionRatio {maxRatio, ratioMinBytes, compressed, uncompressed, onExceeded} : unit =
    if isRatioExceeded {maxRatio = maxRatio, ratioMinBytes = ratioMinBytes,
                        compressed = compressed, uncompressed = uncompressed}
    then
      (ignore (onExceeded ("compression ratio exceeds maxCompressionRatio (" ^
                           IntInf.toString uncompressed ^ " from " ^
                           IntInf.toString compressed ^ " bytes)"));
       raise Fail "compression ratio limit exceeded")
    else ()
end
