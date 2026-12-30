(* MacAddr: an address of IEEE 802 as its six bytes.

   Implements: MAC_ADDR *)
structure MacAddr :> MAC_ADDR =
struct
  datatype t = M of Word8Vector.vector

  fun fromBytes v = if Word8Vector.length v = 6 then SOME (M v) else NONE

  fun toBytes (M v) = v

  fun byteAt (s, i) =
    case (NetAddrText.hexValue (String.sub (s, i)), NetAddrText.hexValue (String.sub (s, i + 1))) of
      (SOME hi, SOME lo) => SOME (Word8.fromInt (hi * 16 + lo))
    | _ => NONE

  fun parsePairs (s, sep) =
    if String.sub (s, 2) = sep andalso String.sub (s, 5) = sep andalso String.sub (s, 8) = sep
       andalso String.sub (s, 11) = sep andalso String.sub (s, 14) = sep
    then
      case (byteAt (s, 0), byteAt (s, 3), byteAt (s, 6), byteAt (s, 9), byteAt (s, 12), byteAt (s, 15)) of
        (SOME b0, SOME b1, SOME b2, SOME b3, SOME b4, SOME b5) =>
          SOME (M (Word8Vector.fromList [b0, b1, b2, b3, b4, b5]))
      | _ => NONE
    else NONE

  fun parseDots s =
    if String.sub (s, 4) = #"." andalso String.sub (s, 9) = #"." then
      case (byteAt (s, 0), byteAt (s, 2), byteAt (s, 5), byteAt (s, 7), byteAt (s, 10), byteAt (s, 12)) of
        (SOME b0, SOME b1, SOME b2, SOME b3, SOME b4, SOME b5) =>
          SOME (M (Word8Vector.fromList [b0, b1, b2, b3, b4, b5]))
      | _ => NONE
    else NONE

  fun fromString s =
    case String.size s of
      17 =>
        (case String.sub (s, 2) of
           #":" => parsePairs (s, #":")
         | #"-" => parsePairs (s, #"-")
         | _ => NONE)
    | 14 => parseDots s
    | _ => NONE

  fun toString (M v) =
    let
      val digits = "0123456789abcdef"
      fun charAt i =
        if i mod 3 = 2 then #":"
        else
          let val b = Word8.toInt (Word8Vector.sub (v, i div 3))
          in String.sub (digits, if i mod 3 = 0 then b div 16 else b mod 16) end
    in CharVector.tabulate (17, charAt) end

  val broadcast = M (Word8Vector.tabulate (6, fn _ => 0wxFF))

  fun firstByte (M v) = Word8Vector.sub (v, 0)

  fun isMulticast m = Word8.andb (firstByte m, 0w1) <> 0w0

  fun isLocal m = Word8.andb (firstByte m, 0w2) <> 0w0

  fun compare (M v, M w) =
    let
      fun go i =
        if i = 6 then EQUAL
        else case Word8.compare (Word8Vector.sub (v, i), Word8Vector.sub (w, i)) of EQUAL => go (i + 1) | r => r
    in go 0 end
end
