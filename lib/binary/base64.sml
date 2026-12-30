(* Base64: RFC 4648 Base64 and Base64url encoding and decoding with
   precomputed 256-entry decode tables and configurable strictness.

   Implements: BASE64 *)
structure Base64 :> BASE64 =
struct
  datatype alphabet = Standard | UrlSafe

  type decode_opts = {
    alphabet : alphabet,
    acceptBothAlphabets : bool,
    ignoreWhitespace : bool,
    requirePadding : bool,
    strictPadBits : bool
  }

  val standardStrict : decode_opts = {
    alphabet = Standard,
    acceptBothAlphabets = false,
    ignoreWhitespace = true,
    requirePadding = true,
    strictPadBits = true
  }

  val standardLenient : decode_opts = {
    alphabet = Standard,
    acceptBothAlphabets = true,
    ignoreWhitespace = true,
    requirePadding = false,
    strictPadBits = false
  }

  val urlSafe : decode_opts = {
    alphabet = UrlSafe,
    acceptBothAlphabets = false,
    ignoreWhitespace = false,
    requirePadding = false,
    strictPadBits = true
  }

  val stdAlphabet : string =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

  val urlAlphabet : string =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

  (* Decode table entries:
       0..63 = valid 6-bit value
       ~1    = invalid character
       ~2    = padding '='
       ~3    = ASCII whitespace (SP, HTAB, LF, CR) *)
  fun makeTable (allowStd : bool, allowUrl : bool) : int vector =
    Vector.tabulate (256, fn code =>
      if code >= 65 andalso code <= 90 then code - 65
      else if code >= 97 andalso code <= 122 then code - 97 + 26
      else if code >= 48 andalso code <= 57 then code - 48 + 52
      else if code = 43 andalso allowStd then 62
      else if code = 47 andalso allowStd then 63
      else if code = 45 andalso allowUrl then 62
      else if code = 95 andalso allowUrl then 63
      else if code = 61 then ~2
      else if code = 32 orelse code = 9 orelse code = 10 orelse code = 13 then ~3
      else ~1)

  val stdTable : int vector = makeTable (true, false)
  val urlTable : int vector = makeTable (false, true)
  val bothTable : int vector = makeTable (true, true)

  val emptyVec : Word8Vector.vector = Word8Vector.fromList []

  fun encodeWith ({alphabet, pad} : {alphabet : alphabet, pad : bool})
                 (v : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length v
    in
      if n = 0 then ""
      else
        let
          val full = n div 3
          val rem = n mod 3
          val tailLen = if rem = 0 then 0 else if pad then 4 else rem + 1
          val () =
            if full > (CharArray.maxLen - tailLen) div 4 then raise Size else ()
          val outLen = full * 4 + tailLen
          val tbl =
            case alphabet of
              Standard => stdAlphabet
            | UrlSafe => urlAlphabet
          val arr = CharArray.array (outLen, #"=")
          val fullBytes = full * 3
          fun go (i, j) =
            if i >= fullBytes then ()
            else
              let
                val b0 = Word8.toInt (Word8Vector.sub (v, i))
                val b1 = Word8.toInt (Word8Vector.sub (v, i + 1))
                val b2 = Word8.toInt (Word8Vector.sub (v, i + 2))
              in
                CharArray.update (arr, j, String.sub (tbl, b0 div 4));
                CharArray.update (arr, j + 1, String.sub (tbl, (b0 mod 4) * 16 + b1 div 16));
                CharArray.update (arr, j + 2, String.sub (tbl, (b1 mod 16) * 4 + b2 div 64));
                CharArray.update (arr, j + 3, String.sub (tbl, b2 mod 64));
                go (i + 3, j + 4)
              end
          val () = go (0, 0)
          val jTail = full * 4
          val () =
            if rem = 1 then
              let
                val b0 = Word8.toInt (Word8Vector.sub (v, fullBytes))
              in
                CharArray.update (arr, jTail, String.sub (tbl, b0 div 4));
                CharArray.update (arr, jTail + 1, String.sub (tbl, (b0 mod 4) * 16))
              end
            else if rem = 2 then
              let
                val b0 = Word8.toInt (Word8Vector.sub (v, fullBytes))
                val b1 = Word8.toInt (Word8Vector.sub (v, fullBytes + 1))
              in
                CharArray.update (arr, jTail, String.sub (tbl, b0 div 4));
                CharArray.update (arr, jTail + 1, String.sub (tbl, (b0 mod 4) * 16 + b1 div 16));
                CharArray.update (arr, jTail + 2, String.sub (tbl, (b1 mod 16) * 4))
              end
            else ()
        in
          CharArray.vector arr
        end
    end

  fun encode (v : Word8Vector.vector) : string =
    encodeWith {alphabet = Standard, pad = true} v

  fun decodeWith ({alphabet, acceptBothAlphabets, ignoreWhitespace,
                   requirePadding, strictPadBits} : decode_opts)
                 (s : string) : Word8Vector.vector option =
    let
      val n = String.size s
      val tbl =
        if acceptBothAlphabets then bothTable
        else
          case alphabet of
            Standard => stdTable
          | UrlSafe => urlTable

      fun trimStart i =
        if i >= n then n
        else if Vector.sub (tbl, Char.ord (String.sub (s, i))) = ~3 then trimStart (i + 1)
        else i

      fun trimStop j =
        if j <= 0 then 0
        else if Vector.sub (tbl, Char.ord (String.sub (s, j - 1))) = ~3 then trimStop (j - 1)
        else j

      val start = if ignoreWhitespace then trimStart 0 else 0
      val stop = if ignoreWhitespace then trimStop n else n
    in
      if start >= stop then SOME emptyVec
      else if not ignoreWhitespace
              andalso ((requirePadding andalso (stop - start) mod 4 <> 0)
                       orelse (stop - start) mod 4 = 1) then
        NONE
      else if Vector.sub (tbl, Char.ord (String.sub (s, start))) < 0 then
        NONE
      else
        let
          val rem = stop - start
          val remMod = rem mod 4
          val maxOut =
            (rem div 4) * 3
            + (if remMod = 3 then 2 else if remMod = 2 then 1 else 0)
          val outArr = Word8Array.array (maxOut, 0w0)

          fun finish (outLen : int) : Word8Vector.vector option =
            if outLen = maxOut then SOME (Word8Array.vector outArr)
            else SOME (Word8ArraySlice.vector (Word8ArraySlice.slice (outArr, 0, SOME outLen)))

          fun onlyWsFrom idx =
            if idx >= stop then true
            else if ignoreWhitespace
                    andalso Vector.sub (tbl, Char.ord (String.sub (s, idx))) = ~3 then
              onlyWsFrom (idx + 1)
            else false

          fun expectSecondEq idx =
            if idx >= stop then false
            else
              let
                val code = Vector.sub (tbl, Char.ord (String.sub (s, idx)))
              in
                if code = ~2 then onlyWsFrom (idx + 1)
                else if code = ~3 andalso ignoreWhitespace then expectSecondEq (idx + 1)
                else false
              end

          fun fast (i, oPos) =
            if i <= stop - 4 then
              let
                val v0 = Vector.sub (tbl, Char.ord (String.sub (s, i)))
                val v1 = Vector.sub (tbl, Char.ord (String.sub (s, i + 1)))
                val v2 = Vector.sub (tbl, Char.ord (String.sub (s, i + 2)))
                val v3 = Vector.sub (tbl, Char.ord (String.sub (s, i + 3)))
              in
                if v0 >= 0 andalso v1 >= 0 andalso v2 >= 0 andalso v3 >= 0 then (
                  Word8Array.update (outArr, oPos, Word8.fromInt (v0 * 4 + v1 div 16));
                  Word8Array.update (outArr, oPos + 1, Word8.fromInt ((v1 mod 16) * 16 + v2 div 4));
                  Word8Array.update (outArr, oPos + 2, Word8.fromInt ((v2 mod 4) * 64 + v3));
                  fast (i + 4, oPos + 3)
                ) else
                  slow (i, oPos, 0, 0)
              end
            else
              slow (i, oPos, 0, 0)

          and slow (i, oPos, phase, acc) =
            if i >= stop then
              case phase of
                0 => finish oPos
              | 1 => NONE
              | 2 =>
                  if requirePadding then NONE
                  else if strictPadBits andalso (acc mod 16) <> 0 then NONE
                  else (
                    Word8Array.update (outArr, oPos, Word8.fromInt (acc div 16));
                    finish (oPos + 1)
                  )
              | _ =>
                  if requirePadding then NONE
                  else if strictPadBits andalso (acc mod 4) <> 0 then NONE
                  else (
                    Word8Array.update (outArr, oPos, Word8.fromInt (acc div 1024));
                    Word8Array.update (outArr, oPos + 1, Word8.fromInt ((acc div 4) mod 256));
                    finish (oPos + 2)
                  )
            else
              let
                val v = Vector.sub (tbl, Char.ord (String.sub (s, i)))
              in
                if v >= 0 then
                  case phase of
                    0 => slow (i + 1, oPos, 1, v)
                  | 1 => slow (i + 1, oPos, 2, acc * 64 + v)
                  | 2 => slow (i + 1, oPos, 3, acc * 64 + v)
                  | _ =>
                      let
                        val triple = acc * 64 + v
                      in
                        Word8Array.update (outArr, oPos, Word8.fromInt (triple div 65536));
                        Word8Array.update (outArr, oPos + 1, Word8.fromInt ((triple div 256) mod 256));
                        Word8Array.update (outArr, oPos + 2, Word8.fromInt (triple mod 256));
                        fast (i + 1, oPos + 3)
                      end
                else if v = ~3 then
                  if ignoreWhitespace then slow (i + 1, oPos, phase, acc)
                  else NONE
                else if v = ~2 then
                  case phase of
                    2 =>
                      if strictPadBits andalso (acc mod 16) <> 0 then NONE
                      else if expectSecondEq (i + 1) then (
                        Word8Array.update (outArr, oPos, Word8.fromInt (acc div 16));
                        finish (oPos + 1)
                      ) else NONE
                  | 3 =>
                      if strictPadBits andalso (acc mod 4) <> 0 then NONE
                      else if onlyWsFrom (i + 1) then (
                        Word8Array.update (outArr, oPos, Word8.fromInt (acc div 1024));
                        Word8Array.update (outArr, oPos + 1, Word8.fromInt ((acc div 4) mod 256));
                        finish (oPos + 2)
                      ) else NONE
                  | _ => NONE
                else
                  NONE
              end
        in
          fast (start, 0)
        end
    end

  fun decode (s : string) : Word8Vector.vector option =
    decodeWith standardStrict s

  fun encodeString (s : string) : string =
    encode (Byte.stringToBytes s)

  fun decodeString (s : string) : string option =
    Option.map Byte.bytesToString (decode s)
end
