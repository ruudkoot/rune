(* Pure Standard ML ARJ-PROTECT (`"PSigx\0"` trailer and standalone `.xrj`)
   dual-parity error-correcting recovery records (docs/plans/lib/arj.md, M6).

   Implements: ARJ_PROTECT *)
structure ArjProtect :> ARJ_PROTECT =
struct
  type limits = {
    maxProtectionBlocks : int,
    maxRecoverBytes : IntInf.int
  }

  val defaultLimits : limits = {
    maxProtectionBlocks = 4096,
    maxRecoverBytes = IntInf.fromInt (256 * 1024 * 1024)
  }

  type info = {
    signatureOffset : IntInf.int,
    dataOffset : IntInf.int,
    totalBlocks : int,
    sectorSize : int,
    protectedArchiveSize : IntInf.int,
    protectionBytes : IntInf.int
  }

  datatype verify_status =
      Intact
    | DamagedRecoverable of {damagedSectors : int}
    | DamagedUnrecoverable of string
    | NoProtectionRecord

  type recovery_report = {
    repaired : bool,
    sectorsRecovered : int,
    originalSize : IntInf.int
  }

  exception ProtectError of string

  (* Exact ARJ-PROTECT constants matching open-source ARJ 3.10.22 recovery.c *)
  val sectorSize = 1024
  val protpadSize = 1031 (* smallest prime > 1024 *)
  val pad1Size = 11      (* protpadSize + 4 - sectorSize *)
  val pad2Size = 36      (* (pad1Size << 1) + 14 *)
  val maxSections = 494  (* (sectorSize - pad2Size) >> 1 *)
  val protSig : Word8Vector.vector = Word8Vector.fromList [0wx50, 0wx53, 0wx69, 0wx67, 0wx78, 0wx00] (* "PSigx\0" *)

  (* Matches arj/recovery.c crc16_for_block using Crc16Ccitt (0x1021) + 0xAAAA *)
  fun crc16Block (arr : Word8Array.array, off : int, len : int) : Word32.word =
    if len < 2 then
      let
        fun loop (i, acc) =
          if i >= len then Word32.xorb (acc, 0wxAAAA)
          else
            let
              val b = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, off + i)))
              val shifted = Word32.andb (Word32.orb (Word32.<< (acc, 0w8), b), 0wxFFFF)
            in
              loop (i + 1, shifted)
            end
      in
        loop (0, 0w0)
      end
    else
      let
        val ccitt = Crc16Ccitt.updateArraySlice (Crc16Ccitt.init, Word8ArraySlice.slice (arr, off, SOME (len - 2)))
        val bLast2 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, off + len - 2)))
        val bLast1 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, off + len - 1)))
        val tail16 = Word32.orb (Word32.<< (bLast2, 0w8), bLast1)
      in
        Word32.xorb (Word32.xorb (ccitt, tail16), 0wxAAAA)
      end

  (* Raw uninverted CRC-32 accumulation matching arj/recovery.c crc32term *)
  fun rawCrc32Arr (initCrc : Word32.word, arr : Word8Array.array, off : int, len : int) : Word32.word =
    Crc32.updateArraySlice (initCrc, Word8ArraySlice.slice (arr, off, SOME len))

  fun rawCrc32Vec (initCrc : Word32.word, vec : Word8Vector.vector, off : int, len : int) : Word32.word =
    Crc32.updateSlice (initCrc, Word8VectorSlice.slice (vec, off, SOME len))

  fun sectorCheckWord (arr : Word8Array.array, off : int) : Word32.word =
    let val c16 = crc16Block (arr, off, sectorSize)
    in rawCrc32Arr (c16, arr, off, sectorSize) end

  fun putU16LEArr (a : Word8Array.array, off : int, v : int) =
    (Word8Array.update (a, off, Word8.fromInt (v mod 256));
     Word8Array.update (a, off + 1, Word8.fromInt ((v div 256) mod 256)))

  fun putU32LEArr (a : Word8Array.array, off : int, w : Word32.word) =
    (Word8Array.update (a, off, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF))));
     Word8Array.update (a, off + 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
     Word8Array.update (a, off + 2, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
     Word8Array.update (a, off + 3, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF)))))

  fun getU16LEArr (a : Word8Array.array, off : int) : int =
    Word8.toInt (Word8Array.sub (a, off)) + 256 * Word8.toInt (Word8Array.sub (a, off + 1))

  fun getU32LEArr (a : Word8Array.array, off : int) : Word32.word =
    Word32.orb (Word32.fromInt (Word8.toInt (Word8Array.sub (a, off))),
    Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Array.sub (a, off + 1))), 0w8),
    Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Array.sub (a, off + 2))), 0w16),
                Word32.<< (Word32.fromInt (Word8.toInt (Word8Array.sub (a, off + 3))), 0w24))))

  (* Locate last valid "PSigx\0" signature followed by a valid 1024-byte recovery header *)
  fun findProtSigInVec (v : Word8Vector.vector) : info option =
    let
      val n = Word8Vector.length v
      fun checkAt sigOff =
        let val dataOff = sigOff + 6
        in
          if dataOff + sectorSize > n then NONE
          else
            let
              fun parsePad padOff =
                if padOff + sectorSize > n then NONE
                else
                  let
                    val storedCrc = Binary.getU32LE (v, padOff)
                    val calcCrc = rawCrc32Vec (Crc32.init, v, padOff + 4, sectorSize - 4)
                    val magic = Binary.getU16LE (v, padOff + 4)
                  in
                    if storedCrc = calcCrc andalso magic = 0x1111 then
                      let
                        val tb = Binary.getU16LE (v, padOff + 6)
                        val ss = Binary.getU16LE (v, padOff + 8)
                        val origSz = Word32.toLargeInt (Binary.getU32LE (v, padOff + 10))
                      in
                        if tb > 0 andalso ss = sectorSize then
                          SOME {
                            signatureOffset = IntInf.fromInt sigOff,
                            dataOffset = IntInf.fromInt dataOff,
                            totalBlocks = tb,
                            sectorSize = ss,
                            protectedArchiveSize = origSz,
                            protectionBytes = IntInf.fromInt (n - dataOff)
                          }
                        else NONE
                      end
                    else NONE
                  end
            in
              case parsePad dataOff of
                SOME inf => SOME inf
              | NONE =>
                  (* Fallback to copy #3 if block 0's primary pad is damaged *)
                  let
                    val remBytes = n - dataOff
                  in
                    if remBytes >= 4 * sectorSize andalso remBytes mod (4 * sectorSize) = 0 then
                      let val tbGuess = remBytes div (4 * sectorSize)
                      in parsePad (dataOff + 3 * tbGuess * sectorSize) end
                    else NONE
                  end
            end
        end
      fun matchesSig i =
        Word8Vector.sub (v, i) = 0wx50 andalso
        Word8Vector.sub (v, i + 1) = 0wx53 andalso
        Word8Vector.sub (v, i + 2) = 0wx69 andalso
        Word8Vector.sub (v, i + 3) = 0wx67 andalso
        Word8Vector.sub (v, i + 4) = 0wx78 andalso
        Word8Vector.sub (v, i + 5) = 0wx00
      (* Scan backward from end so we find the trailing protection record first *)
      fun scan i =
        if i < 0 then NONE
        else if matchesSig i then
          (case checkAt i of SOME inf => SOME inf | NONE => scan (i - 1))
        else scan (i - 1)
    in
      if n < 6 + sectorSize then NONE else scan (n - 6 - sectorSize)
    end

  fun inspectBytes (v : Word8Vector.vector) : info option = findProtSigInVec v

  fun inspectSource (src : ByteSource.source) : info option =
    let
      val sz = ByteSource.size src
    in
      if IntInf.< (sz, IntInf.fromInt (6 + sectorSize)) then NONE
      else
        let
          (* Check tail up to 16 MiB *)
          val winLen = IntInf.toInt (IntInf.min (sz, IntInf.fromInt (16 * 1024 * 1024)))
          val winStart = IntInf.- (sz, IntInf.fromInt winLen)
          val tail = ByteSource.readExact (src, winStart, winLen)
        in
          case findProtSigInVec tail of
            NONE => NONE
          | SOME inf =>
              SOME {
                signatureOffset = IntInf.+ (winStart, #signatureOffset inf),
                dataOffset = IntInf.+ (winStart, #dataOffset inf),
                totalBlocks = #totalBlocks inf,
                sectorSize = #sectorSize inf,
                protectedArchiveSize = #protectedArchiveSize inf,
                protectionBytes = #protectionBytes inf
              }
        end
    end

  fun calcTotalBlocks (fileSize : int, factor : int) : int =
    let
      val () = if factor < 1 orelse factor > 10 then raise ProtectError "protection factor must be in 1..10" else ()
      val base = ((fileSize div sectorSize) div maxSections) + 1
    in
      factor * base
    end

  fun createProtectionBytes {archiveBytes : Word8Vector.vector, factor : int} : Word8Vector.vector =
    let
      val fileSize = Word8Vector.length archiveBytes
      val totalBlocks = calcTotalBlocks (fileSize, factor)
      val outBytes = Word8Array.array (4 * totalBlocks * sectorSize, 0w0)
      val protpad = Word8Array.array (protpadSize, 0w0)
      val protpadR = Word8Array.array (protpadSize, 0w0)
      val singlePad = Word8Array.array (sectorSize, 0w0)
      val singlePadR = Word8Array.array (sectorSize, 0w0)
      val bck = Word8Array.array (protpadSize, 0w0)

      fun zeroArr (a, len) =
        let fun lp i = if i >= len then () else (Word8Array.update (a, i, 0w0); lp (i + 1))
        in lp 0 end

      fun buildBlock curBlock =
        if curBlock >= totalBlocks then ()
        else
          let
            val () = zeroArr (protpad, protpadSize)
            val () = zeroArr (protpadR, protpadSize)
            val () = zeroArr (singlePad, sectorSize)
            val () = zeroArr (singlePadR, sectorSize)

            fun walkSections (secIdx, off) =
              if off >= fileSize then ()
              else
                let
                  val take = Int.min (sectorSize, fileSize - off)
                  val () = Word8Array.update (bck, 0, 0w0)
                  fun cpIn i =
                    if i >= take then ()
                    else (Word8Array.update (bck, 1 + i, Word8Vector.sub (archiveBytes, off + i)); cpIn (i + 1))
                  fun zeroTail i =
                    if i >= protpadSize then ()
                    else (Word8Array.update (bck, i, 0w0); zeroTail (i + 1))
                  val () = cpIn 0
                  val () = zeroTail (take + 1)

                  fun xorLoop i =
                    if i >= protpadSize then ()
                    else
                      let
                        val v0 = Word8Array.sub (bck, i)
                        val vr = Word8Array.sub (bck, (i + secIdx) mod protpadSize)
                      in
                        Word8Array.update (protpad, i, Word8.xorb (Word8Array.sub (protpad, i), v0));
                        Word8Array.update (protpadR, i, Word8.xorb (Word8Array.sub (protpadR, i), vr));
                        xorLoop (i + 1)
                      end
                  val () = xorLoop 0

                  val chk = sectorCheckWord (bck, 1)
                  val padCtr = (pad1Size * 2) + (secIdx * 2) + 10
                  val () = if padCtr + 1 >= sectorSize then raise ProtectError "protection stripe overflow" else ()
                  val () = putU16LEArr (singlePad, padCtr, Word32.toInt (Word32.andb (chk, 0wxFFFF)))
                  val () = putU16LEArr (singlePadR, padCtr, Word32.toInt (Word32.andb (Word32.>> (chk, 0w16), 0wxFFFF)))
                in
                  walkSections (secIdx + 1, off + totalBlocks * sectorSize)
                end

            val () = walkSections (0, curBlock * sectorSize)

            (* Copy tail pad1Size bytes of protpad/protpadR into singlePad/singlePadR *)
            fun cpTail i =
              if i >= pad1Size then ()
              else
                let
                  val srcIdx = protpadSize - pad1Size + i
                  val b0 = Word8Array.sub (protpad, srcIdx)
                  val br = Word8Array.sub (protpadR, srcIdx)
                in
                  Word8Array.update (singlePad, 10 + i, b0);
                  Word8Array.update (singlePadR, 10 + i, b0);
                  Word8Array.update (singlePad, 10 + pad1Size + i, br);
                  Word8Array.update (singlePadR, 10 + pad1Size + i, br);
                  cpTail (i + 1)
                end
            val () = cpTail 0

            val () = putU16LEArr (singlePad, 0, 0x1111)
            val () = putU16LEArr (singlePadR, 0, 0x1111)
            val () = putU16LEArr (singlePad, 2, totalBlocks)
            val () = putU16LEArr (singlePadR, 2, totalBlocks)
            val () = putU16LEArr (singlePad, 4, sectorSize)
            val () = putU16LEArr (singlePadR, 4, sectorSize)
            val () = putU32LEArr (singlePad, 6, Word32.fromInt fileSize)
            val () = putU32LEArr (singlePadR, 6, Word32.fromInt fileSize)

            fun writeStripe (stripeIdx, srcArr) =
              let
                val dstOff = (curBlock + stripeIdx * totalBlocks) * sectorSize
                fun cp i =
                  if i >= sectorSize - 4 then ()
                  else (Word8Array.update (outBytes, dstOff + 4 + i, Word8Array.sub (srcArr, i)); cp (i + 1))
                val () = cp 0
                val crc = rawCrc32Arr (Crc32.init, outBytes, dstOff + 4, sectorSize - 4)
              in
                putU32LEArr (outBytes, dstOff, crc)
              end
          in
            writeStripe (0, singlePad);
            writeStripe (1, protpad);
            writeStripe (2, protpadR);
            writeStripe (3, singlePadR);
            buildBlock (curBlock + 1)
          end
      val () = buildBlock 0
    in
      Word8Array.vector outBytes
    end

  (* Update Main Header PROT_FLAG (0x08), protectionFactor, and basic header CRC-32 *)
  fun patchMainHeaderProt (v : Word8Vector.vector, setFlag : bool, factor : int, protPos : int) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      fun findMain i =
        if i + 38 > n then NONE
        else if Binary.getU16LE (v, i) = ArjFormat.headerId then
          let val bSz = Binary.getU16LE (v, i + 2)
          in
            if bSz >= 30 andalso bSz <= 2600 andalso i + 4 + bSz + 4 <= n
               andalso Word8.toInt (Word8Vector.sub (v, i + 10)) = 2
               andalso Binary.getU32LE (v, i + 4 + bSz) = Crc32.computeSlice (Word8VectorSlice.slice (v, i + 4, SOME bSz))
            then SOME (i, bSz)
            else findMain (i + 1)
          end
        else findMain (i + 1)
    in
      case findMain 0 of
        NONE => v
      | SOME (mOff, bSz) =>
          let
            val arr = Word8Array.tabulate (n, fn i => Word8Vector.sub (v, i))
            val firstSz = Word8.toInt (Word8Array.sub (arr, mOff + 4))
            val fl0 = Word8Array.sub (arr, mOff + 8)
            val fl1 = if setFlag then Word8.orb (fl0, 0wx08) else Word8.andb (fl0, 0wxF7)
            val () = Word8Array.update (arr, mOff + 8, fl1)
            val () =
              if setFlag then putU32LEArr (arr, mOff + 24, Word32.fromInt protPos)
              else putU32LEArr (arr, mOff + 24, 0w0)
            val () =
              if firstSz >= 34 then
                Word8Array.update (arr, mOff + 34, Word8.fromInt (if setFlag then factor else 0))
              else ()
            val newCrc = Crc32.finish (rawCrc32Arr (Crc32.init, arr, mOff + 4, bSz))
            val () = putU32LEArr (arr, mOff + 4 + bSz, newCrc)
          in
            Word8Array.vector arr
          end
    end

  fun stripBytes (v : Word8Vector.vector) : Word8Vector.vector =
    case findProtSigInVec v of
      NONE => v
    | SOME inf =>
        let
          val baseLen = IntInf.toInt (#signatureOffset inf)
          val base = Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME baseLen))
        in
          patchMainHeaderProt (base, false, 0, 0)
        end

  fun attachBytes {archiveBytes : Word8Vector.vector, factor : int} : Word8Vector.vector =
    let
      val clean = stripBytes archiveBytes
      val patched = patchMainHeaderProt (clean, true, factor, Word8Vector.length clean)
      val xrj = createProtectionBytes {archiveBytes = patched, factor = factor}
    in
      Word8Vector.concat [patched, protSig, xrj]
    end

  fun recoverCore (lims : limits, archiveBytes : Word8Vector.vector,
                   externalXrj : Word8Vector.vector option, doRepair : bool)
      : Word8Vector.vector * recovery_report * verify_status =
    let
      val (archData, xrjData, xrjOff, isEmbedded) =
        case externalXrj of
          SOME x => (archiveBytes, x, 0, false)
        | NONE =>
            (case findProtSigInVec archiveBytes of
               NONE => (archiveBytes, Word8Vector.fromList [], 0, false)
             | SOME inf =>
                 let val sOff = IntInf.toInt (#signatureOffset inf)
                 in (Word8VectorSlice.vector (Word8VectorSlice.slice (archiveBytes, 0, SOME sOff)),
                     archiveBytes, IntInf.toInt (#dataOffset inf), true) end)
      val xrjLen = Word8Vector.length xrjData - xrjOff
    in
      if xrjLen < sectorSize then
        (archiveBytes, {repaired = false, sectorsRecovered = 0, originalSize = IntInf.fromInt (Word8Vector.length archiveBytes)},
         NoProtectionRecord)
      else
        let
          (* Parse total_blocks & orig_ifile_size from primary or backup pad *)
          fun readHeaderPad padOff =
            if padOff + sectorSize > Word8Vector.length xrjData then NONE
            else
              let
                val storedCrc = Binary.getU32LE (xrjData, padOff)
                val calcCrc = rawCrc32Vec (Crc32.init, xrjData, padOff + 4, sectorSize - 4)
                val magic = Binary.getU16LE (xrjData, padOff + 4)
              in
                if storedCrc = calcCrc andalso magic = 0x1111 then
                  SOME (Binary.getU16LE (xrjData, padOff + 6),
                        Word32.toLargeInt (Binary.getU32LE (xrjData, padOff + 10)))
                else NONE
              end
          val hdrOpt =
            case readHeaderPad xrjOff of
              SOME x => SOME x
            | NONE =>
                if xrjLen >= 4 * sectorSize andalso xrjLen mod (4 * sectorSize) = 0 then
                  readHeaderPad (xrjOff + 3 * (xrjLen div (4 * sectorSize)) * sectorSize)
                else NONE
        in
          case hdrOpt of
            NONE =>
              (archiveBytes, {repaired = false, sectorsRecovered = 0, originalSize = IntInf.fromInt (Word8Vector.length archData)},
               DamagedUnrecoverable "ARJ-PROTECT header blocks damaged")
          | SOME (totalBlocks, origSizeInf) =>
              let
                val () =
                  if totalBlocks <= 0 orelse totalBlocks > #maxProtectionBlocks lims then
                    raise ProtectError ("ARJ-PROTECT totalBlocks exceeds limit: " ^ Int.toString totalBlocks)
                  else ()
                val () =
                  if IntInf.< (origSizeInf, IntInf.fromInt 0) orelse IntInf.> (origSizeInf, #maxRecoverBytes lims) then
                    raise ProtectError "ARJ-PROTECT original archive size exceeds maxRecoverBytes"
                  else ()
                val maxCapacityByBlocks =
                  IntInf.* (IntInf.* (IntInf.fromInt totalBlocks, IntInf.fromInt maxSections), IntInf.fromInt sectorSize)
                val () =
                  if IntInf.> (origSizeInf, maxCapacityByBlocks) then
                    raise ProtectError "ARJ-PROTECT totalBlocks too small for protected archive size"
                  else ()
                val origSize =
                  IntInf.toInt origSizeInf
                  handle Overflow => raise ProtectError "ARJ-PROTECT original archive size exceeds host int"
                val needXrjInf =
                  IntInf.* (IntInf.* (IntInf.fromInt 4, IntInf.fromInt totalBlocks), IntInf.fromInt sectorSize)
                val () =
                  if IntInf.< (IntInf.fromInt xrjLen, needXrjInf) then
                    raise ProtectError "truncated ARJ-PROTECT recovery data"
                  else ()

                val work = Word8Array.array (origSize, 0w0)
                val archLen = Word8Vector.length archData
                val copyN = Int.min (archLen, origSize)
                fun cpInit i =
                  if i >= copyN then ()
                  else (Word8Array.update (work, i, Word8Vector.sub (archData, i)); cpInit (i + 1))
                val () = cpInit 0

                val singlePad = Word8Array.array (sectorSize, 0w0)
                val singlePadR = Word8Array.array (sectorSize, 0w0)
                val protpad = Word8Array.array (protpadSize, 0w0)
                val protpadR = Word8Array.array (protpadSize, 0w0)
                val bck = Word8Array.array (protpadSize, 0w0)

                val totalDamaged = ref 0
                val unrecErr = ref (NONE : string option)

                fun copyStripe (srcOff, dstArr) =
                  let fun lp i = if i >= sectorSize then () else (Word8Array.update (dstArr, i, Word8Vector.sub (xrjData, srcOff + i)); lp (i + 1))
                  in lp 0 end

                fun processStream curStream =
                  if curStream >= totalBlocks orelse Option.isSome (!unrecErr) then ()
                  else
                    let
                      val off0 = xrjOff + curStream * sectorSize
                      val off1 = xrjOff + (curStream + totalBlocks) * sectorSize
                      val off2 = xrjOff + (curStream + 2 * totalBlocks) * sectorSize
                      val off3 = xrjOff + (curStream + 3 * totalBlocks) * sectorSize

                      val () = copyStripe (off0, singlePad)
                      val ok0 = getU32LEArr (singlePad, 0) = rawCrc32Arr (Crc32.init, singlePad, 4, sectorSize - 4)
                      val () = copyStripe (off3, singlePadR)
                      val ok3 = getU32LEArr (singlePadR, 0) = rawCrc32Arr (Crc32.init, singlePadR, 4, sectorSize - 4)
                    in
                      if not ok0 andalso not ok3 then
                        unrecErr := SOME "both ARJ-PROTECT CRC directory blocks damaged"
                      else
                        let
                          val dmgLevel = if not ok0 then 2 else if not ok3 then 1 else 0
                          (* Shift singlePad/singlePadR down by 14 bytes matching recovery.c *)
                          fun shift14 i =
                            if i >= sectorSize - 14 then ()
                            else
                              (Word8Array.update (singlePad, i, Word8Array.sub (singlePad, i + 14));
                               Word8Array.update (singlePadR, i, Word8Array.sub (singlePadR, i + 14));
                               shift14 (i + 1))
                          val () = shift14 0

                          val () = copyStripe (off1, protpad)
                          val okP = getU32LEArr (protpad, 0) = rawCrc32Arr (Crc32.init, protpad, 4, sectorSize - 4)
                          val () =
                            if okP then
                              let
                                fun sh i = if i >= sectorSize - 4 then () else (Word8Array.update (protpad, i, Word8Array.sub (protpad, i + 4)); sh (i + 1))
                                fun tl i =
                                  if i >= pad1Size then ()
                                  else
                                    (Word8Array.update (protpad, protpadSize - pad1Size + i,
                                       Word8Array.sub (if dmgLevel = 2 then singlePadR else singlePad, i));
                                     tl (i + 1))
                              in sh 0; tl 0 end
                            else ()

                          val () = copyStripe (off2, protpadR)
                          val okPR = getU32LEArr (protpadR, 0) = rawCrc32Arr (Crc32.init, protpadR, 4, sectorSize - 4)
                          val () =
                            if okPR then
                              let
                                fun sh i = if i >= sectorSize - 4 then () else (Word8Array.update (protpadR, i, Word8Array.sub (protpadR, i + 4)); sh (i + 1))
                                fun tl i =
                                  if i >= pad1Size then ()
                                  else
                                    (Word8Array.update (protpadR, protpadSize - pad1Size + i,
                                       Word8Array.sub (if dmgLevel = 2 then singlePadR else singlePad, pad1Size + i));
                                     tl (i + 1))
                              in sh 0; tl 0 end
                            else ()

                          val bad1 = ref ~1
                          val bad1Sz = ref 0
                          val bad2 = ref ~1
                          val bad2Sz = ref 0

                          fun scanSec (secIdx, off) =
                            if off >= origSize orelse Option.isSome (!unrecErr) then ()
                            else if secIdx >= maxSections then
                              unrecErr := SOME "ARJ-PROTECT stripe section count exceeds maximum"
                            else
                              let
                                val take = Int.min (sectorSize, origSize - off)
                                val () = Word8Array.update (bck, 0, 0w0)
                                fun cp i =
                                  if i >= take then ()
                                  else (Word8Array.update (bck, 1 + i, Word8Array.sub (work, off + i)); cp (i + 1))
                                fun zt i =
                                  if i >= protpadSize then ()
                                  else (Word8Array.update (bck, i, 0w0); zt (i + 1))
                                val () = cp 0
                                val () = zt (take + 1)
                                val chk = sectorCheckWord (bck, 1)
                                val padPos = pad1Size * 2 + secIdx * 2
                                val badLo = (dmgLevel = 0 orelse dmgLevel = 1) andalso
                                  getU16LEArr (singlePad, padPos) <> Word32.toInt (Word32.andb (chk, 0wxFFFF))
                                val badHi = (dmgLevel = 0 orelse dmgLevel = 2) andalso
                                  getU16LEArr (singlePadR, padPos) <> Word32.toInt (Word32.andb (Word32.>> (chk, 0w16), 0wxFFFF))
                              in
                                if badLo orelse badHi then
                                  (totalDamaged := !totalDamaged + 1;
                                   if !bad1 = ~1 then (bad1 := secIdx; bad1Sz := take)
                                   else if !bad2 = ~1 then (bad2 := secIdx; bad2Sz := take)
                                   else unrecErr := SOME "more than 2 damaged sectors in one ARJ-PROTECT stripe")
                                else
                                  let
                                    fun xorIn i =
                                      if i >= protpadSize then ()
                                      else
                                        (Word8Array.update (protpad, i, Word8.xorb (Word8Array.sub (protpad, i), Word8Array.sub (bck, i)));
                                         Word8Array.update (protpadR, i, Word8.xorb (Word8Array.sub (protpadR, i), Word8Array.sub (bck, (i + secIdx) mod protpadSize)));
                                         xorIn (i + 1))
                                  in
                                    xorIn 0
                                  end;
                                scanSec (secIdx + 1, off + totalBlocks * sectorSize)
                              end

                          val () = scanSec (0, curStream * sectorSize)

                          fun writeBack (secIdx, sz, srcArr, srcOff) =
                            if not doRepair then ()
                            else
                              let
                                val dst = (curStream + secIdx * totalBlocks) * sectorSize
                                fun cp i =
                                  if i >= sz then ()
                                  else (Word8Array.update (work, dst + i, Word8Array.sub (srcArr, srcOff + i)); cp (i + 1))
                              in
                                cp 0
                              end
                        in
                          if Option.isSome (!unrecErr) then ()
                          else if !bad1 = ~1 then ()
                          else if not okP andalso not okPR then
                            unrecErr := SOME "both ARJ-PROTECT parity stripes damaged"
                          else if !bad2 = ~1 then
                            (* 1 damaged sector in this stripe *)
                            if okP then
                              writeBack (!bad1, !bad1Sz, protpad, 1)
                            else
                              let
                                val s1 = !bad1
                                fun unrot i =
                                  if i >= protpadSize then ()
                                  else
                                    (Word8Array.update (bck, i, Word8Array.sub (protpadR, (i + protpadSize - s1) mod protpadSize));
                                     unrot (i + 1))
                              in
                                unrot 1;
                                writeBack (s1, !bad1Sz, bck, 1)
                              end
                          else if not okP orelse not okPR then
                            unrecErr := SOME "2 damaged sectors require both intact parity stripes"
                          else
                            (* 2 damaged sectors in this stripe: exact prime-1031 cyclic chain solver *)
                            let
                              val s1 = !bad1
                              val s2 = !bad2
                              val diff = s2 - s1
                              val () = Word8Array.update (bck, 0, 0w0)
                              fun solve (step, cur) =
                                if step >= protpadSize then ()
                                else
                                  let
                                    val nxt = (cur + diff) mod protpadSize
                                    val v = Word8.xorb (Word8.xorb (Word8Array.sub (bck, cur), Word8Array.sub (protpad, cur)),
                                                        Word8Array.sub (protpadR, (cur + protpadSize - s1) mod protpadSize))
                                  in
                                    Word8Array.update (bck, nxt, v);
                                    solve (step + 1, nxt)
                                  end
                              val () = solve (1, 0)
                              val () = writeBack (s2, !bad2Sz, bck, 1)
                              fun xorS1 i =
                                if i >= protpadSize then ()
                                else (Word8Array.update (bck, i, Word8.xorb (Word8Array.sub (bck, i), Word8Array.sub (protpad, i))); xorS1 (i + 1))
                              val () = xorS1 1
                            in
                              writeBack (s1, !bad1Sz, bck, 1)
                            end;
                          processStream (curStream + 1)
                        end
                    end

                val () = processStream 0
              in
                case !unrecErr of
                  SOME msg =>
                    (archiveBytes, {repaired = false, sectorsRecovered = 0, originalSize = origSizeInf},
                     DamagedUnrecoverable msg)
                | NONE =>
                    let
                      val dmg = !totalDamaged
                      val sizeChanged = archLen <> origSize
                    in
                      if dmg = 0 andalso not sizeChanged then
                        (archiveBytes, {repaired = false, sectorsRecovered = 0, originalSize = origSizeInf}, Intact)
                      else if not doRepair then
                        (archiveBytes, {repaired = false, sectorsRecovered = dmg, originalSize = origSizeInf},
                         DamagedRecoverable {damagedSectors = dmg})
                      else
                        let
                          val repairedBase = Word8Array.vector work
                          val finalBytes =
                            if isEmbedded then
                              let
                                val baseBlocks = ((origSize div sectorSize) div maxSections) + 1
                                val factor = Int.max (1, Int.min (10, totalBlocks div baseBlocks))
                                val freshXrj = createProtectionBytes {archiveBytes = repairedBase, factor = factor}
                              in
                                Word8Vector.concat [repairedBase, protSig, freshXrj]
                              end
                            else repairedBase
                        in
                          (finalBytes,
                           {repaired = true, sectorsRecovered = dmg, originalSize = origSizeInf},
                           DamagedRecoverable {damagedSectors = dmg})
                        end
                    end
              end
        end
    end

  fun verifyBytes (lims : limits) {archiveBytes, externalXrj} : verify_status =
    #3 (recoverCore (lims, archiveBytes, externalXrj, false))

  fun recoverBytes (lims : limits) {archiveBytes, externalXrj} : Word8Vector.vector * recovery_report =
    let val (bytes, rep, st) = recoverCore (lims, archiveBytes, externalXrj, true)
    in
      case st of
        NoProtectionRecord => raise ProtectError "no ARJ-PROTECT recovery record found"
      | DamagedUnrecoverable msg => raise ProtectError msg
      | _ => (bytes, rep)
    end

  fun readFileAll (path : string) : Word8Vector.vector =
    FileIo.readBytes path

  fun recoverFile (lims : limits) {archivePath, externalXrjPath, outPath} : recovery_report =
    let
      val aBytes = readFileAll archivePath
      val xOpt = Option.map readFileAll externalXrjPath
      val (repairedBytes, rep) = recoverBytes lims {archiveBytes = aBytes, externalXrj = xOpt}
      val () = FileIo.writeBytesAtomic (outPath, repairedBytes)
    in
      rep
    end
end
