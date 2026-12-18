(* Hex: fast hexadecimal byte and digit codecs using direct CharArray/Word8Array
   loops and a 256-entry decode lookup table.

   Implements: HEX *)
structure Hex :> HEX =
struct
  val lowerDigits : string = "0123456789abcdef"
  val upperDigits : string = "0123456789ABCDEF"

  val hexValTbl : int vector =
    Vector.tabulate (256, fn code =>
      if code >= 48 andalso code <= 57 then code - 48
      else if code >= 97 andalso code <= 102 then code - 97 + 10
      else if code >= 65 andalso code <= 70 then code - 65 + 10
      else ~1)

  val emptyVec : Word8Vector.vector = Word8Vector.fromList []

  fun digitVal (c : char) : int option =
    let
      val v = Vector.sub (hexValTbl, Char.ord c)
    in
      if v < 0 then NONE else SOME v
    end

  fun isDigit (c : char) : bool =
    Vector.sub (hexValTbl, Char.ord c) >= 0

  fun encodeVecWith (digits : string, v : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length v
    in
      if n = 0 then ""
      else if n > CharArray.maxLen div 2 then raise Size
      else
        let
          val arr = CharArray.array (n * 2, #"0")
          fun go (i, j) =
            if i >= n then CharArray.vector arr
            else
              let
                val b = Word8.toInt (Word8Vector.sub (v, i))
              in
                CharArray.update (arr, j, String.sub (digits, b div 16));
                CharArray.update (arr, j + 1, String.sub (digits, b mod 16));
                go (i + 1, j + 2)
              end
        in
          go (0, 0)
        end
    end

  fun encodeStringWith (digits : string, s : string) : string =
    let
      val n = String.size s
    in
      if n = 0 then ""
      else if n > CharArray.maxLen div 2 then raise Size
      else
        let
          val arr = CharArray.array (n * 2, #"0")
          fun go (i, j) =
            if i >= n then CharArray.vector arr
            else
              let
                val b = Char.ord (String.sub (s, i))
              in
                CharArray.update (arr, j, String.sub (digits, b div 16));
                CharArray.update (arr, j + 1, String.sub (digits, b mod 16));
                go (i + 1, j + 2)
              end
        in
          go (0, 0)
        end
    end

  fun encode (v : Word8Vector.vector) : string =
    encodeVecWith (lowerDigits, v)

  fun encodeUpper (v : Word8Vector.vector) : string =
    encodeVecWith (upperDigits, v)

  fun encodeString (s : string) : string =
    encodeStringWith (lowerDigits, s)

  fun encodeStringUpper (s : string) : string =
    encodeStringWith (upperDigits, s)

  fun decode (h : string) : Word8Vector.vector option =
    let
      val n = String.size h
    in
      if n = 0 then SOME emptyVec
      else if n mod 2 <> 0 then NONE
      else
        let
          val d0 = Vector.sub (hexValTbl, Char.ord (String.sub (h, 0)))
          val d1 = Vector.sub (hexValTbl, Char.ord (String.sub (h, 1)))
        in
          if d0 < 0 orelse d1 < 0 then NONE
          else
            let
              val outLen = n div 2
              val arr = Word8Array.array (outLen, 0w0)
              val () = Word8Array.update (arr, 0, Word8.fromInt (d0 * 16 + d1))
              fun go (i, oPos) =
                if i >= n then SOME (Word8Array.vector arr)
                else
                  let
                    val hi = Vector.sub (hexValTbl, Char.ord (String.sub (h, i)))
                    val lo = Vector.sub (hexValTbl, Char.ord (String.sub (h, i + 1)))
                  in
                    if hi < 0 orelse lo < 0 then NONE
                    else (
                      Word8Array.update (arr, oPos, Word8.fromInt (hi * 16 + lo));
                      go (i + 2, oPos + 1)
                    )
                  end
            in
              go (2, 1)
            end
        end
    end

  fun decodeString (h : string) : string option =
    Option.map Byte.bytesToString (decode h)
end
