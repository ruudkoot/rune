(* MacAddr: an address of IEEE 802 as its six bytes.

   Implements: MAC_ADDR *)
structure MacAddr :> MAC_ADDR =
struct
  datatype t = M of Word8Vector.vector

  fun fromBytes v = if Word8Vector.length v = 6 then SOME (M v) else NONE

  fun toBytes (M v) = v

  (* the value of a run of hexadecimal digits *)
  fun hexValue s =
    if s = "" orelse not (CharVector.all Char.isHexDigit s) then NONE
    else SOME (CharVector.foldl (fn (c, n) => n * 16 + valOf (NetAddrText.hexValue c)) 0 s)

  (* the bytes that the groups of `digits` hexadecimal digits each write *)
  fun groups (fields, digits) =
    if List.all (fn f => String.size f = digits) fields then
      let
        val values = List.mapPartial hexValue fields
        fun bytes v = if digits = 4 then [Word8.fromInt (v div 256), Word8.fromInt (v mod 256)] else [Word8.fromInt v]
      in
        if List.length values = List.length fields then fromBytes (Word8Vector.fromList (List.concat (List.map bytes values)))
        else NONE
      end
    else NONE

  fun fromString s =
    let fun on c = String.fields (fn d => d = c) s
    in
      case (on #":", on #"-", on #".") of
        (fs as [_, _, _, _, _, _], [_], [_]) => groups (fs, 2)
      | ([_], fs as [_, _, _, _, _, _], [_]) => groups (fs, 2)
      | ([_], [_], fs as [_, _, _]) => groups (fs, 4)
      | _ => NONE
    end

  fun toString (M v) =
    String.concatWith ":" (List.tabulate (6, fn i =>
      let val b = Word8.toInt (Word8Vector.sub (v, i))
      in String.str (String.sub ("0123456789abcdef", b div 16)) ^ String.str (String.sub ("0123456789abcdef", b mod 16)) end))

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
