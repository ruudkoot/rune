(* The header of a .vo: the magic word and a number of four bytes, the highest
   first.

   Implements: ROCQ_VO *)
structure RocqVo : ROCQ_VO =
struct
  fun recognise start = String.isPrefix "Coq!" start

  fun version start =
    if recognise start andalso String.size start >= 8 then
      let
        fun byte i = Word32.fromInt (Char.ord (String.sub (start, 4 + i)))
        val word = List.foldl (fn (i, w) => Word32.orb (Word32.<< (w, 0w8), byte i)) 0w0 [0, 1, 2, 3]
      in
        SOME (Word32.toInt word) handle Overflow => NONE
      end
    else NONE

  fun release v =
    String.concatWith "." (map Int.toString [v div 10000, v div 100 mod 100, v mod 100])
end
