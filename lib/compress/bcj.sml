(* Pure Standard ML reversible pre-compression executable and signal filters
   (7z and XZ BCJ x86/ARM/ARMThumb/ARM64/PPC/SPARC/IA64/RISC-V, Delta,
   Swap2/Swap4, and 4-stream BCJ2) (docs/plans/lib/7zip.md, M3).

   Implements: BCJ *)
structure Bcj :> BCJ =
struct
  datatype filter =
      X86
    | Arm
    | ArmThumb
    | Arm64
    | PowerPc
    | Sparc
    | Ia64
    | RiscV
    | Delta of int
    | Swap2
    | Swap4

  type bcj2_streams = {
    main : Word8Vector.vector,
    call : Word8Vector.vector,
    jump : Word8Vector.vector,
    range : Word8Vector.vector
  }

  fun fail (code, msg) =
    raise Deflate.CompressError {code = code, message = msg, byteOffset = 0}

  fun w8ToW32 (b : Word8.word) : Word32.word =
    Word32.fromLargeWord (Word8.toLargeWord b)

  fun w32ToW8 (w : Word32.word) : Word8.word =
    Word8.fromLargeWord (Word32.toLargeWord (Word32.andb (w, 0wxFF)))

  val getU32LE = Binary.getU32LEArr

  val setU32LE = Binary.setU32LE

  val getU32BE = Binary.getU32BEArr

  val setU32BE = Binary.setU32BE

  (* ---- 1. x86 BCJ (LZMA SDK Bra86.c) ---- *)

  val kMaskAllowed : bool vector = Vector.fromList [true, true, true, false, true, false, false, false]
  val kMaskBitNum  : int vector  = Vector.fromList [0, 1, 2, 2, 3, 3, 3, 3]

  fun test86MsByte (b : Word8.word) = b = 0w0 orelse b = 0wxFF

  fun convertX86 (a : Word8Array.array, size : int, ip0 : Word32.word, maskR : Word32.word ref, encoding : bool) : int =
    if size < 5 then 0
    else
      let
        val limit = size - 5
        val mask = ref (!maskR)
        val prevPos = ref (~1)
        fun loop pos =
          if pos > limit then pos
          else
            let val b0 = Word8Array.sub (a, pos)
            in
              if b0 <> 0wxE8 andalso b0 <> 0wxE9 then loop (pos + 1)
              else
                let
                  val d = pos - !prevPos
                  val () =
                    if d > 3 then mask := 0w0
                    else mask := Word32.andb (Word32.<< (!mask, Word.fromInt (d - 1)), 0w7)
                  val m = Word32.toInt (!mask)
                  val skip =
                    if m <> 0 then
                      let val b = Word8Array.sub (a, pos + 4 - Vector.sub (kMaskBitNum, m))
                      in not (Vector.sub (kMaskAllowed, m)) orelse test86MsByte b end
                    else false
                in
                  if skip then
                    (prevPos := pos;
                     mask := Word32.orb (Word32.<< (!mask, 0w1), 0w1);
                     loop (pos + 1))
                  else
                    let
                      val b4 = Word8Array.sub (a, pos + 4)
                    in
                      if not (test86MsByte b4) then
                        (prevPos := pos;
                         mask := Word32.orb (Word32.<< (!mask, 0w1), 0w1);
                         loop (pos + 1))
                      else
                        let
                          val src0 = getU32LE (a, pos + 1)
                          val curIp = Word32.+ (ip0, Word32.fromInt (pos + 5))
                          fun adjust (src : Word32.word) : Word32.word =
                            let
                              val dest = if encoding then Word32.+ (curIp, src) else Word32.- (src, curIp)
                            in
                              if !mask = 0w0 then dest
                              else
                                let
                                  val shift = 24 - Vector.sub (kMaskBitNum, Word32.toInt (!mask)) * 8
                                  val testB = w32ToW8 (Word32.>> (dest, Word.fromInt shift))
                                in
                                  if not (test86MsByte testB) then dest
                                  else
                                    let val xorMask = Word32.- (Word32.<< (0w1, Word.fromInt (shift + 8)), 0w1)
                                    in adjust (Word32.xorb (dest, xorMask)) end
                                end
                            end
                          val dest0 = adjust src0
                          val dest =
                            if Word32.andb (dest0, 0wx01000000) <> 0w0 then
                              Word32.orb (Word32.andb (dest0, 0wx00FFFFFF), 0wxFF000000)
                            else
                              Word32.andb (dest0, 0wx00FFFFFF)
                        in
                          setU32LE (a, pos + 1, dest);
                          prevPos := pos + 4;
                          mask := 0w0;
                          loop (pos + 5)
                        end
                    end
                end
            end
        val processed = loop 0
        val d = processed - !prevPos
        val () =
          if d > 3 then maskR := 0w0
          else maskR := Word32.<< (!mask, Word.fromInt (d - 1))
      in processed end

  (* ---- 2. ARM 32-bit LE BL (Bra.c ARM_Convert) ---- *)

  fun convertArm (a : Word8Array.array, size : int, ip0 : Word32.word, encoding : bool) : int =
    let
      val lim = (size div 4) * 4
      fun lp i =
        if i >= lim then lim
        else
          (if Word8Array.sub (a, i + 3) = 0wxEB then
             let
               val src = Word32.<< (Word32.orb (w8ToW32 (Word8Array.sub (a, i)),
                         Word32.orb (Word32.<< (w8ToW32 (Word8Array.sub (a, i + 1)), 0w8),
                                     Word32.<< (w8ToW32 (Word8Array.sub (a, i + 2)), 0w16))), 0w2)
               val ip = Word32.+ (ip0, Word32.fromInt (i + 8))
               val dest = Word32.>> (if encoding then Word32.+ (ip, src) else Word32.- (src, ip), 0w2)
             in
               Word8Array.update (a, i, w32ToW8 dest);
               Word8Array.update (a, i + 1, w32ToW8 (Word32.>> (dest, 0w8)));
               Word8Array.update (a, i + 2, w32ToW8 (Word32.>> (dest, 0w16)))
             end
           else ();
           lp (i + 4))
    in lp 0 end

  (* ---- 3. ARM Thumb-2 BL (Bra.c ARMT_Convert) ---- *)

  fun convertArmThumb (a : Word8Array.array, size : int, ip0 : Word32.word, encoding : bool) : int =
    if size < 4 then 0
    else
      let
        val lim = size - 4
        fun lp i =
          if i > lim then i
          else
            let
              val b1 = Word8Array.sub (a, i + 1)
              val b3 = Word8Array.sub (a, i + 3)
            in
              if Word8.andb (b1, 0wxF8) = 0wxF0 andalso Word8.andb (b3, 0wxF8) = 0wxF8 then
                let
                  val b0 = Word8Array.sub (a, i)
                  val b2 = Word8Array.sub (a, i + 2)
                  val src =
                    Word32.<< (
                      Word32.orb (Word32.<< (w8ToW32 (Word8.andb (b1, 0w7)), 0w19),
                      Word32.orb (Word32.<< (w8ToW32 b0, 0w11),
                      Word32.orb (Word32.<< (w8ToW32 (Word8.andb (b3, 0w7)), 0w8),
                                  w8ToW32 b2))), 0w1)
                  val ip = Word32.+ (ip0, Word32.fromInt (i + 4))
                  val dest = Word32.>> (if encoding then Word32.+ (ip, src) else Word32.- (src, ip), 0w1)
                in
                  Word8Array.update (a, i + 1, Word8.orb (0wxF0, w32ToW8 (Word32.andb (Word32.>> (dest, 0w19), 0w7))));
                  Word8Array.update (a, i, w32ToW8 (Word32.>> (dest, 0w11)));
                  Word8Array.update (a, i + 3, Word8.orb (0wxF8, w32ToW8 (Word32.andb (Word32.>> (dest, 0w8), 0w7))));
                  Word8Array.update (a, i + 2, w32ToW8 dest);
                  lp (i + 4)
                end
              else lp (i + 2)
            end
      in lp 0 end

  (* ---- 4. ARM64 BL/ADRP (7-Zip 23.00 / XZ 5.4 ARM64_Convert) ---- *)

  fun convertArm64 (a : Word8Array.array, size : int, ip0 : Word32.word, encoding : bool) : int =
    let
      val lim = (size div 4) * 4
      fun lp i =
        if i >= lim then lim
        else
          let
            val instr = getU32LE (a, i)
            val pc = Word32.+ (ip0, Word32.fromInt i)
          in
            if Word32.>> (instr, 0w26) = 0wx25 then
              (* BL: opcode 100101 in bits 31..26 *)
              let
                val pcDiv4 = Word32.>> (pc, 0w2)
                val dest = if encoding then Word32.+ (instr, pcDiv4) else Word32.- (instr, pcDiv4)
                val outInstr = Word32.orb (0wx94000000, Word32.andb (dest, 0wx03FFFFFF))
              in setU32LE (a, i, outInstr); lp (i + 4) end
            else if Word32.andb (instr, 0wx9F000000) = 0wx90000000 then
              (* ADRP: op=1, bits 28..24 = 10000 *)
              let
                val src = Word32.orb (Word32.andb (Word32.>> (instr, 0w29), 0w3),
                                      Word32.andb (Word32.>> (instr, 0w3), 0wx001FFFFC))
                val check = Word32.+ (src, 0wx00020000)
              in
                if Word32.andb (check, 0wx001C0000) = 0w0 then
                  let
                    val pcPage = Word32.>> (pc, 0w12)
                    val dest0 = if encoding then Word32.+ (src, pcPage) else Word32.- (src, pcPage)
                    val dest = Word32.andb (dest0, 0wx0003FFFF)
                    val destSigned =
                      if Word32.andb (dest, 0wx00020000) <> 0w0 then Word32.orb (dest, 0wx001C0000)
                      else dest
                    val outInstr =
                      Word32.orb (Word32.andb (instr, 0wx9F00001F),
                      Word32.orb (Word32.<< (Word32.andb (destSigned, 0w3), 0w29),
                                  Word32.<< (Word32.andb (destSigned, 0wx001FFFFC), 0w3)))
                  in setU32LE (a, i, outInstr); lp (i + 4) end
                else lp (i + 4)
              end
            else lp (i + 4)
          end
    in lp 0 end

  (* ---- 5. PowerPC BE branch (Bra.c PPC_Convert) ---- *)

  fun convertPpc (a : Word8Array.array, size : int, ip0 : Word32.word, encoding : bool) : int =
    let
      val lim = (size div 4) * 4
      fun lp i =
        if i >= lim then lim
        else
          let val b0 = Word8Array.sub (a, i)
              val b3 = Word8Array.sub (a, i + 3)
          in
            if Word8.>> (b0, 0w2) = 0wx12 andalso Word8.andb (b3, 0w3) = 0w1 then
              let
                val w = getU32BE (a, i)
                val src = Word32.andb (w, 0wx03FFFFFC)
                val ip = Word32.+ (ip0, Word32.fromInt i)
                val dest = if encoding then Word32.+ (ip, src) else Word32.- (src, ip)
                val outW = Word32.orb (0wx48000001, Word32.andb (dest, 0wx03FFFFFC))
              in setU32BE (a, i, outW); lp (i + 4) end
            else lp (i + 4)
          end
    in lp 0 end

  (* ---- 6. SPARC BE CALL (Bra.c SPARC_Convert) ---- *)

  fun convertSparc (a : Word8Array.array, size : int, ip0 : Word32.word, encoding : bool) : int =
    let
      val lim = (size div 4) * 4
      fun lp i =
        if i >= lim then lim
        else
          let val b0 = Word8Array.sub (a, i)
              val b1 = Word8Array.sub (a, i + 1)
          in
            if (b0 = 0wx40 andalso Word8.andb (b1, 0wxC0) = 0w0) orelse
               (b0 = 0wx7F andalso Word8.andb (b1, 0wxC0) = 0wxC0) then
              let
                val w = getU32BE (a, i)
                val src = Word32.<< (w, 0w2)
                val ip = Word32.+ (ip0, Word32.fromInt i)
                val dest0 = if encoding then Word32.+ (ip, src) else Word32.- (src, ip)
                val dest1 = Word32.>> (dest0, 0w2)
                val sign = Word32.- (0w0, Word32.andb (Word32.>> (dest1, 0w22), 0w1))
                val outW = Word32.orb (Word32.orb (Word32.andb (Word32.<< (sign, 0w22), 0wx3FFFFFFF),
                                                   Word32.andb (dest1, 0wx003FFFFF)),
                                       0wx40000000)
              in setU32BE (a, i, outW); lp (i + 4) end
            else lp (i + 4)
          end
    in lp 0 end

  (* ---- 7. IA64 Itanium bundle (BraIA64.c IA64_Convert) ---- *)

  val ia64BranchTable : int vector = Vector.fromList [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    4, 4, 6, 6, 0, 0, 7, 7, 4, 4, 0, 0, 4, 4, 0, 0
  ]

  fun convertIa64 (a : Word8Array.array, size : int, ip0 : Word32.word, encoding : bool) : int =
    let
      val lim = (size div 16) * 16
      fun lp i =
        if i >= lim then lim
        else
          let
            val mask = Vector.sub (ia64BranchTable, Word8.toInt (Word8.andb (Word8Array.sub (a, i), 0wx1F)))
            fun doSlot slot =
              if Word.andb (Word.>> (Word.fromInt mask, Word.fromInt slot), 0w1) = 0w0 then ()
              else
                let
                  val bitPos = slot * 41 + 5
                  val bytePos = bitPos div 8
                  val bitRes = bitPos mod 8
                  fun load8 (k, acc) =
                    if k >= 6 then acc
                    else
                      let val b = Word64.fromLargeWord (Word8.toLargeWord (Word8Array.sub (a, i + bytePos + k)))
                      in load8 (k + 1, Word64.orb (acc, Word64.<< (b, Word.fromInt (k * 8)))) end
                  val instNorm = Word64.>> (load8 (0, 0w0), Word.fromInt bitRes)
                  val opTop = Word64.andb (Word64.>> (instNorm, 0w37), 0wxF)
                  val b9 = Word64.andb (Word64.>> (instNorm, 0w9), 0w7)
                in
                  if opTop = 0w5 andalso b9 = 0w0 then
                    let
                      val src0 = Word64.andb (Word64.>> (instNorm, 0w13), 0wxFFFFF)
                      val src1 = Word64.orb (src0, Word64.<< (Word64.andb (Word64.>> (instNorm, 0w36), 0w1), 0w20))
                      val src = Word32.fromLargeWord (Word64.toLargeWord (Word64.<< (src1, 0w4)))
                      val ip = Word32.+ (ip0, Word32.fromInt i)
                      val dest32 = if encoding then Word32.+ (ip, src) else Word32.- (src, ip)
                      val dest = Word64.>> (Word64.fromLargeWord (Word32.toLargeWord dest32), 0w4)
                      val inst1 = Word64.andb (instNorm, Word64.notb (Word64.<< (0wxFFFFF, 0w13)))
                      val inst2 = Word64.orb (inst1, Word64.<< (Word64.andb (dest, 0wxFFFFF), 0w13))
                      val inst3 = Word64.andb (inst2, Word64.notb (Word64.<< (0w1, 0w36)))
                      val inst4 = Word64.orb (inst3, Word64.<< (Word64.andb (Word64.>> (dest, 0w20), 0w1), 0w36))
                      val lowKeep = Word64.andb (load8 (0, 0w0), Word64.- (Word64.<< (0w1, Word.fromInt bitRes), 0w1))
                      val full = Word64.orb (lowKeep, Word64.<< (inst4, Word.fromInt bitRes))
                      fun store6 k =
                        if k >= 6 then ()
                        else
                          let val v = Word8.fromLargeWord (Word64.toLargeWord (Word64.andb (Word64.>> (full, Word.fromInt (k * 8)), 0wxFF)))
                          in Word8Array.update (a, i + bytePos + k, v); store6 (k + 1) end
                    in store6 0 end
                  else ()
                end
          in
            if mask <> 0 then (doSlot 0; doSlot 1; doSlot 2) else ();
            lp (i + 16)
          end
    in lp 0 end

  (* ---- 8. RISC-V JAL/AUIPC (7-Zip 24.05 / XZ 5.6 RISCV_Convert, 0BSD) ---- *)

  fun convertRiscV (a : Word8Array.array, size : int, ip0 : Word32.word, encoding : bool) : int =
    if size < 8 then 0
    else
      let
        val lim = size - 8
        fun decLoop i =
          if i > lim then i
          else
            let val b0 = w8ToW32 (Word8Array.sub (a, i))
            in
              if b0 = 0wxEF then
                let val b1 = w8ToW32 (Word8Array.sub (a, i + 1))
                in
                  if Word32.andb (b1, 0wx0D) <> 0w0 then decLoop (i + 2)
                  else
                    let
                      val b2 = w8ToW32 (Word8Array.sub (a, i + 2))
                      val b3 = w8ToW32 (Word8Array.sub (a, i + 3))
                      val addr0 = Word32.orb (Word32.<< (Word32.andb (b1, 0wxF0), 0w13),
                                  Word32.orb (Word32.<< (b2, 0w9), Word32.<< (b3, 0w1)))
                      val addr = Word32.- (addr0, Word32.+ (ip0, Word32.fromInt i))
                    in
                      Word8Array.update (a, i + 1, w32ToW8 (Word32.orb (Word32.andb (b1, 0wx0F), Word32.andb (Word32.>> (addr, 0w8), 0wxF0))));
                      Word8Array.update (a, i + 2, w32ToW8 (Word32.orb (Word32.andb (Word32.>> (addr, 0w16), 0wx0F),
                                                            Word32.orb (Word32.andb (Word32.>> (addr, 0w7), 0wx10),
                                                                        Word32.andb (Word32.<< (addr, 0w4), 0wxE0)))));
                      Word8Array.update (a, i + 3, w32ToW8 (Word32.orb (Word32.andb (Word32.>> (addr, 0w4), 0wx7F),
                                                                        Word32.andb (Word32.>> (addr, 0w13), 0wx80))));
                      decLoop (i + 4)
                    end
                end
              else if Word32.andb (b0, 0wx7F) = 0wx17 then
                let val inst = getU32LE (a, i)
                in
                  if Word32.andb (inst, 0wxE80) <> 0w0 then
                    let val inst2 = getU32LE (a, i + 4)
                    in
                      if Word32.andb (Word32.xorb (Word32.<< (inst, 0w8), Word32.- (inst2, 0w3)), 0wxF8003) <> 0w0 then
                        decLoop (i + 6)
                      else
                        let
                          val addr = Word32.+ (Word32.andb (inst, 0wxFFFFF000), Word32.>> (inst2, 0w20))
                          val o1 = Word32.orb (0wx117, Word32.<< (inst2, 0w12))
                        in setU32LE (a, i, o1); setU32LE (a, i + 4, addr); decLoop (i + 8) end
                    end
                  else
                    let val rs1 = Word32.>> (inst, 0w27)
                    in
                      if Word32.>= (Word32.<< (Word32.- (inst, 0wx3117), 0w18), Word32.andb (rs1, 0wx1D)) then
                        decLoop (i + 4)
                      else
                        let
                          val addr = Word32.- (getU32BE (a, i + 4), Word32.+ (ip0, Word32.fromInt i))
                          val o2 = Word32.orb (Word32.>> (inst, 0w12), Word32.<< (addr, 0w20))
                          val o1 = Word32.orb (0wx17, Word32.orb (Word32.<< (rs1, 0w7), Word32.andb (Word32.+ (addr, 0wx800), 0wxFFFFF000)))
                        in setU32LE (a, i, o1); setU32LE (a, i + 4, o2); decLoop (i + 8) end
                    end
                end
              else decLoop (i + 2)
            end

        fun encLoop i =
          if i > lim then i
          else
            let val b0 = w8ToW32 (Word8Array.sub (a, i))
            in
              if b0 = 0wxEF then
                let val b1 = w8ToW32 (Word8Array.sub (a, i + 1))
                in
                  if Word32.andb (b1, 0wx0D) <> 0w0 then encLoop (i + 2)
                  else
                    let
                      val b2 = w8ToW32 (Word8Array.sub (a, i + 2))
                      val b3 = w8ToW32 (Word8Array.sub (a, i + 3))
                      val addr0 =
                        Word32.orb (Word32.<< (Word32.andb (b1, 0wxF0), 0w8),
                        Word32.orb (Word32.<< (Word32.andb (b2, 0wx0F), 0w16),
                        Word32.orb (Word32.<< (Word32.andb (b2, 0wx10), 0w7),
                        Word32.orb (Word32.>> (Word32.andb (b2, 0wxE0), 0w4),
                        Word32.orb (Word32.<< (Word32.andb (b3, 0wx7F), 0w4),
                                    Word32.<< (Word32.andb (b3, 0wx80), 0w13))))))
                      val addr = Word32.+ (addr0, Word32.+ (ip0, Word32.fromInt i))
                    in
                      Word8Array.update (a, i + 1, w32ToW8 (Word32.orb (Word32.andb (b1, 0wx0F), Word32.andb (Word32.>> (addr, 0w13), 0wxF0))));
                      Word8Array.update (a, i + 2, w32ToW8 (Word32.>> (addr, 0w9)));
                      Word8Array.update (a, i + 3, w32ToW8 (Word32.>> (addr, 0w1)));
                      encLoop (i + 4)
                    end
                end
              else if Word32.andb (b0, 0wx7F) = 0wx17 then
                let val inst = getU32LE (a, i)
                in
                  if Word32.andb (inst, 0wxE80) <> 0w0 then
                    let val inst2 = getU32LE (a, i + 4)
                    in
                      if Word32.andb (Word32.xorb (Word32.<< (inst, 0w8), Word32.- (inst2, 0w3)), 0wxF8003) <> 0w0 then
                        encLoop (i + 6)
                      else
                        let
                          val imm12 = Word32.>> (inst2, 0w20)
                          val sImm = if Word32.>= (imm12, 0wx800) then Word32.orb (imm12, 0wxFFFFF000) else imm12
                          val addr = Word32.+ (Word32.+ (Word32.andb (inst, 0wxFFFFF000), sImm),
                                               Word32.+ (ip0, Word32.fromInt i))
                          val o1 = Word32.orb (0wx117, Word32.<< (inst2, 0w12))
                        in setU32LE (a, i, o1); setU32BE (a, i + 4, addr); encLoop (i + 8) end
                    end
                  else
                    let val fakeRd = Word32.>> (inst, 0w27)
                    in
                      if Word32.>= (Word32.<< (Word32.- (inst, 0wx3117), 0w18), Word32.andb (fakeRd, 0wx1D)) then
                        encLoop (i + 4)
                      else
                        let
                          val addr = getU32LE (a, i + 4)
                          val o2 = Word32.orb (Word32.>> (inst, 0w12), Word32.<< (addr, 0w20))
                          val o1 = Word32.orb (0wx17, Word32.orb (Word32.<< (fakeRd, 0w7), Word32.andb (addr, 0wxFFFFF000)))
                        in setU32LE (a, i, o1); setU32LE (a, i + 4, o2); encLoop (i + 8) end
                    end
                end
              else encLoop (i + 2)
            end
      in if encoding then encLoop 0 else decLoop 0 end

  (* ---- 9. Delta & Swap2 / Swap4 ---- *)

  fun convertDelta (a : Word8Array.array, size : int, dist : int, hist : Word8Array.array, posR : int ref, encoding : bool) : int =
    let
      fun lp i =
        if i >= size then size
        else
          let
            val hp = !posR
            val prevIdx = (hp - dist + 256) mod 256
            val prevB = Word8Array.sub (hist, prevIdx)
            val curB = Word8Array.sub (a, i)
          in
            if encoding then
              (Word8Array.update (hist, hp, curB);
               Word8Array.update (a, i, Word8.- (curB, prevB)))
            else
              let val orig = Word8.+ (curB, prevB)
              in Word8Array.update (hist, hp, orig); Word8Array.update (a, i, orig) end;
            posR := (hp + 1) mod 256;
            lp (i + 1)
          end
    in lp 0 end

  fun convertSwap2 (a : Word8Array.array, size : int) : int =
    let
      val lim = (size div 2) * 2
      fun lp i =
        if i >= lim then lim
        else
          let val b0 = Word8Array.sub (a, i)
              val b1 = Word8Array.sub (a, i + 1)
          in Word8Array.update (a, i, b1); Word8Array.update (a, i + 1, b0); lp (i + 2) end
    in lp 0 end

  fun convertSwap4 (a : Word8Array.array, size : int) : int =
    let
      val lim = (size div 4) * 4
      fun lp i =
        if i >= lim then lim
        else
          let val b0 = Word8Array.sub (a, i)
              val b1 = Word8Array.sub (a, i + 1)
              val b2 = Word8Array.sub (a, i + 2)
              val b3 = Word8Array.sub (a, i + 3)
          in
            Word8Array.update (a, i, b3);
            Word8Array.update (a, i + 1, b2);
            Word8Array.update (a, i + 2, b1);
            Word8Array.update (a, i + 3, b0);
            lp (i + 4)
          end
    in lp 0 end

  (* ---- Streaming Single-Stream Filter Wrapper ---- *)

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  type state = {
    filter : filter,
    encoding : bool,
    ip : Word32.word ref,
    x86Mask : Word32.word ref,
    deltaHist : Word8Array.array,
    deltaPos : int ref,
    tail : Word8Vector.vector ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newState (f : filter, startOff : Word32.word, enc : bool) : state =
    let
      val () =
        case f of
          Delta d => if d < 1 orelse d > 256 then fail ("BCJ-PARAM", "Delta distance must be 1..256") else ()
        | _ => ()
    in
      {filter = f,
       encoding = enc,
       ip = ref startOff,
       x86Mask = ref 0w0,
       deltaHist = Word8Array.array (256, 0w0),
       deltaPos = ref 0,
       tail = ref (Word8Vector.fromList []),
       totalIn = ref 0,
       totalOut = ref 0,
       finished = ref false}
    end

  fun stateStats (st : state) : stats =
    {totalIn = !(#totalIn st), totalOut = !(#totalOut st), finished = !(#finished st)}

  fun newEncoder (f, startOff) = newState (f, startOff, true)
  fun newDecoder (f, startOff) = newState (f, startOff, false)

  fun processChunk (st : state, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished st) then
      fail ("BCJ-FINISHED", "processChunk called after finish")
    else
      let
        val prev = !(#tail st)
        val pLen = Word8Vector.length prev
        val sLen = Word8VectorSlice.length sl
        val total = pLen + sLen
      in
        if total = 0 then Word8Vector.fromList []
        else
          let
            val arr = Word8Array.array (total, 0w0)
            val () = if pLen > 0 then Word8Array.copyVec {src = prev, dst = arr, di = 0} else ()
            val () = if sLen > 0 then Word8ArraySlice.copyVec {src = sl, dst = arr, di = pLen} else ()
            val ip = !(#ip st)
            val enc = #encoding st
            val processed =
              case #filter st of
                X86 => convertX86 (arr, total, ip, #x86Mask st, enc)
              | Arm => convertArm (arr, total, ip, enc)
              | ArmThumb => convertArmThumb (arr, total, ip, enc)
              | Arm64 => convertArm64 (arr, total, ip, enc)
              | PowerPc => convertPpc (arr, total, ip, enc)
              | Sparc => convertSparc (arr, total, ip, enc)
              | Ia64 => convertIa64 (arr, total, ip, enc)
              | RiscV => convertRiscV (arr, total, ip, enc)
              | Delta d => convertDelta (arr, total, d, #deltaHist st, #deltaPos st, enc)
              | Swap2 => convertSwap2 (arr, total)
              | Swap4 => convertSwap4 (arr, total)
            val () = #ip st := Word32.+ (ip, Word32.fromInt processed)
            val rem = total - processed
            val () =
              #tail st :=
                (if rem <= 0 then Word8Vector.fromList []
                 else Word8ArraySlice.vector (Word8ArraySlice.slice (arr, processed, SOME rem)))
            val () = #totalIn st := IntInf.+ (!(#totalIn st), IntInf.fromInt sLen)
            val () = #totalOut st := IntInf.+ (!(#totalOut st), IntInf.fromInt (Int.max (0, processed)))
          in
            if processed <= 0 then Word8Vector.fromList []
            else Word8ArraySlice.vector (Word8ArraySlice.slice (arr, 0, SOME processed))
          end
      end

  fun finish (st : state) : Word8Vector.vector =
    let val t = !(#tail st)
    in
      #tail st := Word8Vector.fromList [];
      #finished st := true;
      #totalOut st := IntInf.+ (!(#totalOut st), IntInf.fromInt (Word8Vector.length t));
      t
    end

  fun runAll (f, startOff, enc, data) =
    let
      val st = newState (f, startOff, enc)
      val a = processChunk (st, Word8VectorSlice.full data)
      val b = finish st
    in
      if Word8Vector.length b = 0 then a
      else if Word8Vector.length a = 0 then b
      else Word8Vector.concat [a, b]
    end

  fun encode (f, startOff) data = runAll (f, startOff, true, data)
  fun decode (f, startOff) data = runAll (f, startOff, false, data)

  (* ===================================================================== *)
  (* 4-Stream BCJ2 (7z Method 03 03 01 1B, LZMA SDK C/Bcj2.c)              *)
  (* ===================================================================== *)

  val bcj2TopValue : Word32.word = 0wx01000000

  fun isJcc (b0 : Word8.word, b1 : Word8.word) : bool =
    b0 = 0wx0F andalso Word8.andb (b1, 0wxF0) = 0wx80

  fun isJ (b0 : Word8.word, b1 : Word8.word) : bool =
    Word8.andb (b1, 0wxFE) = 0wxE8 orelse isJcc (b0, b1)

  fun bcj2ProbIndex (prevByte : Word8.word, b : Word8.word) : int =
    if b = 0wxE8 then 2 + Word8.toInt prevByte
    else if b = 0wxE9 then 1
    else 0

  fun decodeBcj2 {streams = {main, call, jump, range = rcVec} : bcj2_streams,
                  outSize : IntInf.int, maxOutput : IntInf.int option} : Word8Vector.vector =
    let
      val () = if IntInf.< (outSize, IntInf.fromInt 0) then fail ("INVALID-LIMIT", "negative BCJ2 outSize") else ()
      val () =
        case maxOutput of
          SOME m =>
            if IntInf.< (m, IntInf.fromInt 0) then fail ("INVALID-LIMIT", "negative BCJ2 maxOutput")
            else if IntInf.> (outSize, m) then fail ("OUTPUT-LIMIT", "BCJ2 outSize exceeds maxOutput")
            else ()
        | NONE => ()
      val mainLen = Word8Vector.length main
      val callLen = Word8Vector.length call
      val jumpLen = Word8Vector.length jump
      val maxPossibleOut =
        IntInf.+ (IntInf.+ (IntInf.fromInt mainLen, IntInf.fromInt callLen), IntInf.fromInt jumpLen)
      val () =
        if IntInf.> (outSize, maxPossibleOut) then
          fail ("TRUNCATED", "BCJ2 outSize exceeds input stream lengths")
        else if IntInf.> (outSize, IntInf.fromInt Word8Array.maxLen) then
          fail ("OUTPUT-LIMIT", "BCJ2 outSize exceeds maximum array length")
        else ()
    in
      if outSize = IntInf.fromInt 0 then Word8Vector.fromList []
      else
        let
          val target = IntInf.toInt outSize
          val rcLen = Word8Vector.length rcVec
          val () = if rcLen < 5 then fail ("TRUNCATED", "truncated BCJ2 range stream") else ()
          val () = if Word8Vector.sub (rcVec, 0) <> 0w0 then fail ("BCJ2-STREAM", "non-zero BCJ2 range lead byte") else ()
          val rcPos = ref 5
          val rcRange = ref (0wxFFFFFFFF : Word32.word)
          val rcCode = ref (Binary.getU32BE (rcVec, 1))
          val probs = Array.array (258, 1024)

          fun rcDecodeBit idx =
            let
              val p = Array.sub (probs, idx)
              val bound = Word32.* (Word32.>> (!rcRange, 0w11), Word32.fromInt p)
              val bit =
                if Word32.< (!rcCode, bound) then
                  (rcRange := bound; Array.update (probs, idx, p + ((2048 - p) div 32)); 0)
                else
                  (rcRange := Word32.- (!rcRange, bound);
                   rcCode := Word32.- (!rcCode, bound);
                   Array.update (probs, idx, p - (p div 32));
                   1)
              val () =
                if Word32.< (!rcRange, bcj2TopValue) then
                  if !rcPos >= rcLen then fail ("TRUNCATED", "truncated BCJ2 range stream")
                  else
                    (rcRange := Word32.<< (!rcRange, 0w8);
                     rcCode := Word32.orb (Word32.<< (!rcCode, 0w8), w8ToW32 (Word8Vector.sub (rcVec, !rcPos)));
                     rcPos := !rcPos + 1)
                else ()
            in bit end

          val mPos = ref 0
          val cPos = ref 0
          val jPos = ref 0
          val out = Word8Array.array (target, 0w0)
          val oPos = ref 0
          val prevByte = ref (0w0 : Word8.word)

          fun takeMain () =
            if !mPos >= mainLen then fail ("TRUNCATED", "truncated BCJ2 main stream")
            else let val b = Word8Vector.sub (main, !mPos) in mPos := !mPos + 1; b end

          fun takeDest4 isCall =
            if isCall then
              if !cPos + 4 > callLen then fail ("TRUNCATED", "truncated BCJ2 call stream")
              else let val v = Binary.getU32BE (call, !cPos) in cPos := !cPos + 4; v end
            else
              if !jPos + 4 > jumpLen then fail ("TRUNCATED", "truncated BCJ2 jump stream")
              else let val v = Binary.getU32BE (jump, !jPos) in jPos := !jPos + 4; v end

          fun loop () =
            if !oPos >= target then ()
            else
              let
                val b = takeMain ()
                val op0 = !oPos
                val pb = !prevByte
                val () = Word8Array.update (out, op0, b)
                val () = oPos := op0 + 1
                val () = prevByte := b
              in
                if !oPos >= target then ()
                else if isJ (pb, b) then
                  let val bit = rcDecodeBit (bcj2ProbIndex (pb, b))
                  in
                    if bit = 1 then
                      if !oPos + 4 > target then
                        fail ("BCJ2-STREAM", "BCJ2 converted jump/call exceeds outSize")
                      else
                        let
                          val absDest = takeDest4 (b = 0wxE8)
                          val curEnd = Word32.fromInt (!oPos + 4)
                          val rel = Word32.- (absDest, curEnd)
                          fun emit4 k =
                            if k >= 4 then ()
                            else
                              let val bk = w32ToW8 (Word32.>> (rel, Word.fromInt (k * 8)))
                              in Word8Array.update (out, !oPos, bk); oPos := !oPos + 1; prevByte := bk; emit4 (k + 1) end
                        in emit4 0; loop () end
                    else loop ()
                  end
                else loop ()
              end
          val () = loop ()
          val () =
            if !rcCode <> 0w0 then
              fail ("BCJ2-STREAM", "non-zero BCJ2 range coder state at end of stream")
            else ()
        in Word8Array.vector out end
    end

  fun encodeBcj2 (data : Word8Vector.vector) : bcj2_streams =
    let
      val n = Word8Vector.length data
      val mainBuf = ByteBuf.new (Int.max (16, n))
      val callBuf = ByteBuf.new 64
      val jumpBuf = ByteBuf.new 64
      val rcBuf = ByteBuf.new 64
      val low = ref (0w0 : Word64.word)
      val range = ref (0wxFFFFFFFF : Word32.word)
      val cache = ref (0w0 : Word8.word)
      val cacheSize = ref 1
      val probs = Array.array (258, 1024)

      fun shiftLow () =
        let
          val lo32 = Word64.andb (!low, 0wxFFFFFFFF)
          val hi = Word64.toInt (Word64.>> (!low, 0w32))
        in
          if Word64.< (lo32, 0wxFF000000) orelse hi <> 0 then
            let
              val firstByte = Word8.fromInt ((Word8.toInt (!cache) + hi) mod 256)
              val fillByte = if hi <> 0 then 0wx00 else 0wxFF
              fun fill 0 = () | fill k = (ByteBuf.pushByte (rcBuf, fillByte); fill (k - 1))
            in
              ByteBuf.pushByte (rcBuf, firstByte);
              fill (!cacheSize - 1);
              cache := Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (lo32, 0w24), 0wxFF)));
              cacheSize := 1
            end
          else cacheSize := !cacheSize + 1;
          low := Word64.<< (Word64.andb (!low, 0wx00FFFFFF), 0w8)
        end

      fun rcEncodeBit (idx, bit) =
        let
          val p = Array.sub (probs, idx)
          val bound = Word32.* (Word32.>> (!range, 0w11), Word32.fromInt p)
        in
          if bit = 0 then
            (range := bound; Array.update (probs, idx, p + ((2048 - p) div 32)))
          else
            (low := Word64.+ (!low, Word64.fromLarge (Word32.toLarge bound));
             range := Word32.- (!range, bound);
             Array.update (probs, idx, p - (p div 32)));
          if Word32.< (!range, bcj2TopValue) then (range := Word32.<< (!range, 0w8); shiftLow ()) else ()
        end

      fun loop (i, prevB) =
        if i >= n then ()
        else
          let
            val b = Word8Vector.sub (data, i)
            val () = ByteBuf.pushByte (mainBuf, b)
          in
            if isJ (prevB, b) andalso i + 1 < n then
              if i + 4 >= n then
                (rcEncodeBit (bcj2ProbIndex (prevB, b), 0); loop (i + 1, b))
              else
                let
                  val rel = Binary.getU32LE (data, i + 1)
                  val absDest = Word32.+ (rel, Word32.fromInt (i + 5))
                  val () = rcEncodeBit (bcj2ProbIndex (prevB, b), 1)
                  val () =
                    if b = 0wxE8 then ByteBuf.pushU32BE (callBuf, absDest)
                    else ByteBuf.pushU32BE (jumpBuf, absDest)
                in
                  loop (i + 5, Word8Vector.sub (data, i + 4))
                end
            else loop (i + 1, b)
          end
      val () = loop (0, 0w0)
      val () = (shiftLow (); shiftLow (); shiftLow (); shiftLow (); shiftLow ())
    in
      {main = ByteBuf.toVector mainBuf,
       call = ByteBuf.toVector callBuf,
       jump = ByteBuf.toVector jumpBuf,
       range = ByteBuf.toVector rcBuf}
    end
end
