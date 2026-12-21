(* PackWord<N>Big and PackWord<N>Little: words of N bits in the bytes of
   Word8 vectors and arrays, most significant byte first (big) or last. *)
functor RunePackWordFn (val bytesPerElem : int val isBigEndian : bool) =
struct
  val bytesPerElem = bytesPerElem
  val isBigEndian = isBigEndian
  local
    (* a word of N bits is a LargeWord.word (Word64), in which 64 bits fit;
       a shift's count is a Word.word *)
    val bits = Word.fromInt (Int.* (8, bytesPerElem))
    (* the primitives read and write element i of the bytes, the width
       bytesPerElem, plus 16 where the most significant byte comes first:
       "Subscript if i < 0 or if length < bytesPerElem * (i + 1)" *)
    val form = if isBigEndian then Int.+ (bytesPerElem, 16) else bytesPerElem
    val subString = _prim "string_sub_word" : string * int * int -> LargeWord.word
    val subBytes = _prim "bytes_sub_word" : RuneBytes.bytes * int * int -> LargeWord.word
    val updateBytes = _prim "bytes_update_word" : RuneBytes.bytes * int * int * LargeWord.word -> unit
    (* "extends the sign bit (most significant bit)" *)
    fun extend w =
      if Word.>= (bits, Word.fromInt LargeWord.wordSize) then w
      else if LargeWord.andb (w, LargeWord.<< (0w1, Word.- (bits, 0w1))) <> 0w0
      then LargeWord.orb (w, LargeWord.notb (LargeWord.- (LargeWord.<< (0w1, bits), 0w1)))
      else w
  in
    fun subVec (v, i) = subString (Word8Vector.toString v, i, form)
    fun subVecX (v, i) = extend (subVec (v, i))
    fun subArr (a, i) = subBytes (Word8Array.bytes a, i, form)
    fun subArrX (a, i) = extend (subArr (a, i))
    (* "stores the bytesPerElem low-order bytes of the word w" *)
    fun update (a, i, w) = updateBytes (Word8Array.bytes a, i, form, w)
  end
end

(* PackWord16Big: words of 16 bits as 2 bytes of `Word8` vectors and
   arrays, the most significant byte first.

   Implements: PACK_WORD

   Status: optional *)
structure PackWord16Big = RunePackWordFn (val bytesPerElem = 2 val isBigEndian = true)
(* PackWord16Little: words of 16 bits as 2 bytes of `Word8` vectors and
   arrays, the least significant byte first.

   Implements: PACK_WORD

   Status: optional *)
structure PackWord16Little = RunePackWordFn (val bytesPerElem = 2 val isBigEndian = false)
(* PackWord32Big: words of 32 bits as 4 bytes of `Word8` vectors and
   arrays, the most significant byte first.

   Implements: PACK_WORD

   Status: optional *)
structure PackWord32Big = RunePackWordFn (val bytesPerElem = 4 val isBigEndian = true)
(* PackWord32Little: words of 32 bits as 4 bytes of `Word8` vectors and
   arrays, the least significant byte first.

   Implements: PACK_WORD

   Status: optional *)
structure PackWord32Little = RunePackWordFn (val bytesPerElem = 4 val isBigEndian = false)
(* PackWord64Big: words of 64 bits as 8 bytes of `Word8` vectors and
   arrays, the most significant byte first.

   Implements: PACK_WORD

   Status: optional *)
structure PackWord64Big = RunePackWordFn (val bytesPerElem = 8 val isBigEndian = true)
(* PackWord64Little: words of 64 bits as 8 bytes of `Word8` vectors and
   arrays, the least significant byte first.

   Implements: PACK_WORD

   Status: optional *)
structure PackWord64Little = RunePackWordFn (val bytesPerElem = 8 val isBigEndian = false)
