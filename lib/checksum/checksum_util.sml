(* Internal 64-bit hex constant parser for 32-bit SML/NJ portability. *)
structure ChecksumUtil =
struct
  (* Parse 64-bit constants at runtime so SML/NJ 110.99.9 32-bit does not
     corrupt bits 30 and 31 of the low half via compile-time literal folding. *)
  fun fromHex64 (s : string) : Word64.word =
    case StringCvt.scanString (Word64.scan StringCvt.HEX) s of
      SOME w => w
    | NONE => raise Fail ("ChecksumUtil.fromHex64: invalid hex: " ^ s)
end
