(* Internal shared hex helpers for lib/digest (not used by sha256.sml so
   sha256.sml remains standalone for BUILDER_LIB_SRCS). *)
structure DigestUtil =
struct
  (* Parse 64-bit constants at runtime so SML/NJ 110.99.9 32-bit does not
     corrupt bits 30 and 31 of the low half via compile-time literal folding. *)
  fun fromHex64 (s : string) : Word64.word =
    case StringCvt.scanString (Word64.scan StringCvt.HEX) s of
      SOME w => w
    | NONE => 0w0

  val hexDigits = "0123456789abcdef"

  fun toHex (v : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length v
    in
      CharVector.tabulate (2 * n, fn i =>
        let
          val b = Word8.toInt (Word8Vector.sub (v, i div 2))
          val nibble = if i mod 2 = 0 then b div 16 else b mod 16
        in
          String.sub (hexDigits, nibble)
        end)
    end
end
