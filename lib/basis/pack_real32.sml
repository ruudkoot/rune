(* PackReal32Big and PackReal32Little: the 4 bytes of IEEE 754 binary32,
   most significant byte first (big) or last. The bits are worked out from the
   value (a binary64 that binary32 represents) with toManExp, so a NaN is
   packed as the quiet NaN of its sign. *)
functor RunePackReal32Fn (val isBigEndian : bool) =
struct
  type real = Real32.real
  val bytesPerElem = 4
  val isBigEndian = isBigEndian
  local
    structure W = RunePackWordFn (val bytesPerElem = 4 val isBigEndian = isBigEndian)
    val bits = Word32.fromLarge   (* no constant of Word32.word: another compiler refuses one *)
    val signMask : Word32.word = Word32.<< (bits 0w1, 0w31)
    fun toBits (r : real) : Word32.word =
      let
        val x = Real32.toLarge r
        val body : Word32.word =
          if Real.isNan x then bits 0wx7FC00000
          else if not (Real.isFinite x) then bits 0wx7F800000
          else if Real.== (x, 0.0) then bits 0w0
          else
            let val {man, exp} = Real.toManExp (Real.abs x)   (* 1/2 <= man < 1 *)
            in
              if exp >= ~125 then
                Word32.orb (Word32.<< (Word32.fromInt (exp + 126), 0w23),
                            Word32.fromInt (Real.trunc (Real.fromManExp {man = man, exp = 24}) - 8388608))
              else Word32.fromInt (Real.trunc (Real.fromManExp {man = Real.abs x, exp = 149}))
            end
      in if Real.signBit x then Word32.orb (signMask, body) else body end
    fun fromBits (w : Word32.word) : real =
      let
        val e = Word32.toInt (Word32.andb (Word32.>> (w, 0w23), bits 0wxFF))
        val f = Word32.toInt (Word32.andb (w, bits 0wx7FFFFF))
        val a =
          if e = 255 then (if f = 0 then Real.posInf else Real.- (Real.posInf, Real.posInf))   (* a NaN of either sign *)
          else if e = 0 then Real.fromManExp {man = Real.fromInt f, exp = ~149}
          else Real.fromManExp {man = Real.fromInt (f + 8388608), exp = e - 150}
        val x = Real.copySign (a, if Word32.andb (w, signMask) = bits 0w0 then 1.0 else ~1.0)
      in Real32.fromLarge IEEEReal.TO_NEAREST x end   (* exact *)
  in
    fun toBytes r =
      let val a = Word8Array.array (4, Word8.fromInt 0)
      in W.update (a, 0, Word32.toLarge (toBits r)); Word8Array.vector a end
    (* "Subscript if the argument vector does not have length at least
       bytesPerElem; otherwise the first bytesPerElem bytes are used" *)
    fun fromBytes v = fromBits (Word32.fromLarge (W.subVec (v, 0)))
    fun subVec (v, i) = fromBits (Word32.fromLarge (W.subVec (v, i)))
    fun subArr (a, i) = fromBits (Word32.fromLarge (W.subArr (a, i)))
    fun update (a, i, r) = W.update (a, i, Word32.toLarge (toBits r))
  end
end

(* PackReal32Big: `Real32` reals as the 4 bytes of IEEE 754 binary32, the
   most significant byte first.

   Implements: PACK_REAL where type real = Real32.real

   Status: optional *)
structure PackReal32Big = RunePackReal32Fn (val isBigEndian = true)
(* PackReal32Little: `Real32` reals as the 4 bytes of IEEE 754 binary32, the
   least significant byte first.

   Implements: PACK_REAL where type real = Real32.real

   Status: optional *)
structure PackReal32Little = RunePackReal32Fn (val isBigEndian = false)
