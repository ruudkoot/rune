(* ITU-T T.81 sequential DCT (SOF0/SOF1), progressive DCT (SOF2 decode and
   encode across all 4 scan types), and lossless spatial DPCM (SOF3 Annex H)
   scan engines. *)
structure JpegProg =
struct
  type frame_comp = {
    id : int,
    h : int,
    v : int,
    tq : int
  }

  type scan_comp = {
    compIdx : int,
    td : int,
    ta : int
  }

  type scan_spec = {
    comps : int list,
    ss : int,
    se : int,
    ah : int,
    al : int
  }

  (* ---- Sequential DCT block & scan decoding (SOF0 / SOF1) ---- *)

  fun decodeSeqBlock (dcTbl : JpegHuff.dec_table, acTbl : JpegHuff.dec_table,
                      br : JpegBits.bit_reader, dcPred : int ref,
                      blk : int array) : unit =
    let
      fun zero i = if i >= 64 then () else (Array.update (blk, i, 0); zero (i + 1))
      val () = zero 0
      val t = JpegHuff.decode (dcTbl, br)
      val () =
        if t > 15 then
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                         "DC Huffman category exceeds 15")
        else ()
      val diff = if t = 0 then 0 else JpegHuff.extend (JpegBits.readBits (br, t), t)
      val dc = !dcPred + diff
      val () =
        if dc < ~32768 orelse dc > 32767 then
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                         "DC coefficient out of 16-bit range")
        else ()
      val () = dcPred := dc
      val () = Array.update (blk, 0, dc)

      fun acLoop k =
        if k > 63 then ()
        else
          let
            val rs = JpegHuff.decode (acTbl, br)
            val r = rs div 16
            val s = rs mod 16
          in
            if s = 0 then
              if r = 15 then acLoop (k + 16)
              else ()
            else
              let val k2 = k + r
              in
                if k2 > 63 then
                  JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                                 "AC coefficient index exceeds 63")
                else
                  let val v = JpegHuff.extend (JpegBits.readBits (br, s), s)
                  in
                    Array.update (blk, Vector.sub (JpegDct.zigzagToNatural, k2), v);
                    acLoop (k2 + 1)
                  end
              end
          end
    in
      acLoop 1
    end

  fun runIdct (useFloat : bool, blk : int array, coff : int, quant : int vector,
               precision : int, plane : int array, outOff : int, outStride : int,
               wsInt : int array, wsReal : real array) : unit =
    if useFloat then
      JpegDct.idctFloat (blk, coff, quant, precision, plane, outOff, outStride, wsReal)
    else
      JpegDct.idctLlm (blk, coff, quant, precision, plane, outOff, outStride, wsInt)

  fun decodeSequentialScan (
    width : int, height : int, precision : int,
    maxH : int, maxV : int,
    frameComps : frame_comp vector,
    scanComps : scan_comp vector,
    dcTbls : JpegHuff.dec_table vector,
    acTbls : JpegHuff.dec_table vector,
    quants : int vector vector,
    restartInterval : int,
    useFloat : bool,
    br : JpegBits.bit_reader,
    planes : int array vector,
    planeStrides : int vector
  ) : unit =
    let
      val ns = Vector.length scanComps
      val blk = Array.array (64, 0)
      val wsInt = Array.array (64, 0)
      val wsReal = Array.array (64, 0.0)
      val dcPreds = Vector.tabulate (ns, fn _ => ref 0)
      val mcuCount = ref 0
      val rstIdx = ref 0

      fun checkRestart () =
        if restartInterval > 0 andalso !mcuCount > 0 andalso (!mcuCount mod restartInterval = 0) then (
          JpegBits.consumeRestart (br, !rstIdx);
          rstIdx := !rstIdx + 1;
          Vector.app (fn r => r := 0) dcPreds
        ) else ()
    in
      if ns = 1 then
        let
          val sc = Vector.sub (scanComps, 0)
          val ci = #compIdx sc
          val fc = Vector.sub (frameComps, ci)
          val compW = (width * (#h fc) + maxH - 1) div maxH
          val compH = (height * (#v fc) + maxV - 1) div maxV
          val blocksW = (compW + 7) div 8
          val blocksH = (compH + 7) div 8
          val dcTbl = Vector.sub (dcTbls, 0)
          val acTbl = Vector.sub (acTbls, 0)
          val quant = Vector.sub (quants, 0)
          val pred = Vector.sub (dcPreds, 0)
          val plane = Vector.sub (planes, ci)
          val stride = Vector.sub (planeStrides, ci)

          fun row by =
            if by >= blocksH then ()
            else
              let
                fun col bx =
                  if bx >= blocksW then ()
                  else (
                    checkRestart ();
                    decodeSeqBlock (dcTbl, acTbl, br, pred, blk);
                    runIdct (useFloat, blk, 0, quant, precision, plane,
                             (by * 8) * stride + bx * 8, stride, wsInt, wsReal);
                    mcuCount := !mcuCount + 1;
                    col (bx + 1)
                  )
              in
                col 0;
                row (by + 1)
              end
        in
          row 0
        end
      else
        let
          val mcuCols = (width + 8 * maxH - 1) div (8 * maxH)
          val mcuRows = (height + 8 * maxV - 1) div (8 * maxV)

          fun mcuRow my =
            if my >= mcuRows then ()
            else
              let
                fun mcuCol mx =
                  if mx >= mcuCols then ()
                  else (
                    checkRestart ();
                    let
                      fun compLoop s =
                        if s >= ns then ()
                        else
                          let
                            val sc = Vector.sub (scanComps, s)
                            val ci = #compIdx sc
                            val fc = Vector.sub (frameComps, ci)
                            val hi = #h fc
                            val vi = #v fc
                            val dcTbl = Vector.sub (dcTbls, s)
                            val acTbl = Vector.sub (acTbls, s)
                            val quant = Vector.sub (quants, s)
                            val pred = Vector.sub (dcPreds, s)
                            val plane = Vector.sub (planes, ci)
                            val stride = Vector.sub (planeStrides, ci)
                            fun bvLoop bv =
                              if bv >= vi then ()
                              else
                                let
                                  val py = (my * vi + bv) * 8
                                  fun bhLoop bh =
                                    if bh >= hi then ()
                                    else
                                      let val px = (mx * hi + bh) * 8
                                      in
                                        decodeSeqBlock (dcTbl, acTbl, br, pred, blk);
                                        runIdct (useFloat, blk, 0, quant, precision, plane,
                                                 py * stride + px, stride, wsInt, wsReal);
                                        bhLoop (bh + 1)
                                      end
                                in
                                  bhLoop 0;
                                  bvLoop (bv + 1)
                                end
                          in
                            bvLoop 0;
                            compLoop (s + 1)
                          end
                    in
                      compLoop 0;
                      mcuCount := !mcuCount + 1;
                      mcuCol (mx + 1)
                    end
                  )
              in
                mcuCol 0;
                mcuRow (my + 1)
              end
        in
          mcuRow 0
        end
    end

  (* Sequential DCT scan when SOF height = 0 (height determined by trailing DNL). *)
  fun decodeSequentialDnlScan (
    width : int, precision : int,
    maxH : int, maxV : int,
    maxHeight : int, maxPixels : int,
    frameComps : frame_comp vector,
    scanComps : scan_comp vector,
    dcTbls : JpegHuff.dec_table vector,
    acTbls : JpegHuff.dec_table vector,
    quants : int vector vector,
    restartInterval : int,
    useFloat : bool,
    br : JpegBits.bit_reader
  ) : int * (int array * int) option vector =
    let
      val nComp = Vector.length frameComps
      val ns = Vector.length scanComps
      val mcuCols = (width + 8 * maxH - 1) div (8 * maxH)
      val blk = Array.array (64, 0)
      val wsInt = Array.array (64, 0)
      val wsReal = Array.array (64, 0.0)
      val dcPreds = Vector.tabulate (ns, fn _ => ref 0)
      val mcuCount = ref 0
      val rstIdx = ref 0

      fun checkRestart () =
        if restartInterval > 0 andalso !mcuCount > 0 andalso (!mcuCount mod restartInterval = 0) then (
          JpegBits.consumeRestart (br, !rstIdx);
          rstIdx := !rstIdx + 1;
          Vector.app (fn r => r := 0) dcPreds
        ) else ()

      fun allocFullPlane (stripSz : int, numStrips : int) : int array =
        let
          val total = JpegSample.safeMulChecked (
            stripSz, numStrips, Array.maxLen, "DNL plane exceeds maximum array length")
        in
          Array.array (total, 0)
        end
    in
      if ns = 1 then
        (* Non-interleaved DNL scan: MCU is a single 8x8 block in raster order *)
        let
          val sc = Vector.sub (scanComps, 0)
          val ci = #compIdx sc
          val fc = Vector.sub (frameComps, ci)
          val hi = #h fc
          val vi = #v fc
          val compW = (width * hi + maxH - 1) div maxH
          val blocksW = (compW + 7) div 8
          val stride = Int.max (blocksW * 8, mcuCols * hi * 8)
          val stripSz = JpegSample.safeMulChecked (stride, 8, Array.maxLen, "DNL row strip exceeds max array length")
          val dcTbl = Vector.sub (dcTbls, 0)
          val acTbl = Vector.sub (acTbls, 0)
          val quant = Vector.sub (quants, 0)
          val pred = Vector.sub (dcPreds, 0)

          fun decodeBlockRow (by : int, accRows : int array list) : int * int array list =
            if by > 0 andalso JpegBits.atScanEnd br then (by, List.rev accRows)
            else
              let
                val rowTopY = (by * 8 * maxV) div vi
                val () =
                  if rowTopY >= maxHeight then
                    JpegBits.fail (JpegBits.ELimitExceeded, SOME (JpegBits.brPos br),
                                   "DNL scan height exceeds maxHeight limit")
                  else if maxPixels <= 0 orelse width > maxPixels div Int.max (1, rowTopY + 1) then
                    JpegBits.fail (JpegBits.ELimitExceeded, SOME (JpegBits.brPos br),
                                   "DNL scan pixel count exceeds maxPixels limit")
                  else ()
                val strip = Array.array (stripSz, 0)
                fun col bx =
                  if bx >= blocksW then ()
                  else (
                    checkRestart ();
                    decodeSeqBlock (dcTbl, acTbl, br, pred, blk);
                    runIdct (useFloat, blk, 0, quant, precision, strip,
                             bx * 8, stride, wsInt, wsReal);
                    mcuCount := !mcuCount + 1;
                    col (bx + 1)
                  )
                val () = col 0
              in
                decodeBlockRow (by + 1, strip :: accRows)
              end

          val (blocksH, strips) = decodeBlockRow (0, [])
          val full = allocFullPlane (stripSz, blocksH)
          fun copyStrip (rowIdx, []) = ()
            | copyStrip (rowIdx, st :: rest) =
                let
                  val dstOff = rowIdx * stripSz
                  fun cp i =
                    if i >= stripSz then ()
                    else (Array.update (full, dstOff + i, Array.sub (st, i)); cp (i + 1))
                in
                  cp 0;
                  copyStrip (rowIdx + 1, rest)
                end
          val () = copyStrip (0, strips)
          val outPlanes = Vector.tabulate (nComp, fn k =>
            if k = ci then SOME (full, stride) else NONE)
        in
          (blocksH, outPlanes)
        end
      else
        let
          val strides = Vector.tabulate (nComp, fn ci => mcuCols * (#h (Vector.sub (frameComps, ci))) * 8)
          val inScan = Array.array (nComp, false)
          val () = Vector.app (fn sc => Array.update (inScan, #compIdx sc, true)) scanComps

          fun decodeRow (my : int, accRows : int array option vector list) : int * int array option vector list =
            if my > 0 andalso JpegBits.atScanEnd br then (my, List.rev accRows)
            else
              let
                val rowTopY = my * 8 * maxV
                val () =
                  if rowTopY >= maxHeight then
                    JpegBits.fail (JpegBits.ELimitExceeded, SOME (JpegBits.brPos br),
                                   "DNL scan height exceeds maxHeight limit")
                  else if maxPixels <= 0 orelse width > maxPixels div Int.max (1, rowTopY + 1) then
                    JpegBits.fail (JpegBits.ELimitExceeded, SOME (JpegBits.brPos br),
                                   "DNL scan pixel count exceeds maxPixels limit")
                  else ()
                val strip = Vector.tabulate (nComp, fn ci =>
                  if not (Array.sub (inScan, ci)) then NONE
                  else
                    let
                      val fc = Vector.sub (frameComps, ci)
                      val sw = Vector.sub (strides, ci)
                      val sh = (#v fc) * 8
                      val sz = JpegSample.safeMulChecked (sw, sh, Array.maxLen, "DNL MCU strip exceeds max array length")
                    in
                      SOME (Array.array (sz, 0))
                    end)
                fun mcuCol mx =
                  if mx >= mcuCols then ()
                  else (
                    checkRestart ();
                    let
                      fun compLoop s =
                        if s >= ns then ()
                        else
                          let
                            val sc = Vector.sub (scanComps, s)
                            val ci = #compIdx sc
                            val fc = Vector.sub (frameComps, ci)
                            val hi = #h fc
                            val vi = #v fc
                            val dcTbl = Vector.sub (dcTbls, s)
                            val acTbl = Vector.sub (acTbls, s)
                            val quant = Vector.sub (quants, s)
                            val pred = Vector.sub (dcPreds, s)
                            val plane = valOf (Vector.sub (strip, ci))
                            val stride = Vector.sub (strides, ci)
                            fun bvLoop bv =
                              if bv >= vi then ()
                              else
                                let
                                  val py = bv * 8
                                  fun bhLoop bh =
                                    if bh >= hi then ()
                                    else
                                      let val px = (mx * hi + bh) * 8
                                      in
                                        decodeSeqBlock (dcTbl, acTbl, br, pred, blk);
                                        runIdct (useFloat, blk, 0, quant, precision, plane,
                                                 py * stride + px, stride, wsInt, wsReal);
                                        bhLoop (bh + 1)
                                      end
                                in
                                  bhLoop 0;
                                  bvLoop (bv + 1)
                                end
                          in
                            bvLoop 0;
                            compLoop (s + 1)
                          end
                    in
                      compLoop 0;
                      mcuCount := !mcuCount + 1;
                      mcuCol (mx + 1)
                    end
                  )
                val () = mcuCol 0
              in
                decodeRow (my + 1, strip :: accRows)
              end

          val (mcuRows, strips) = decodeRow (0, [])
          val outPlanes = Vector.tabulate (nComp, fn ci =>
            if not (Array.sub (inScan, ci)) then NONE
            else
              let
                val fc = Vector.sub (frameComps, ci)
                val sw = Vector.sub (strides, ci)
                val stripH = (#v fc) * 8
                val stripSz = sw * stripH
                val full = allocFullPlane (stripSz, mcuRows)
                fun copyStrip (rowIdx, []) = ()
                  | copyStrip (rowIdx, st :: rest) =
                      let
                        val src = valOf (Vector.sub (st, ci))
                        val dstOff = rowIdx * stripSz
                        fun cp i =
                          if i >= stripSz then ()
                          else (Array.update (full, dstOff + i, Array.sub (src, i)); cp (i + 1))
                      in
                        cp 0;
                        copyStrip (rowIdx + 1, rest)
                      end
              in
                copyStrip (0, strips);
                SOME (full, sw)
              end)
        in
          (mcuRows, outPlanes)
        end
    end

  (* ---- Progressive DCT (SOF2) decoding across all 4 scan types ---- *)

  fun decodeProgressiveScan (
    width : int, height : int,
    maxH : int, maxV : int,
    frameComps : frame_comp vector,
    scanComps : scan_comp vector,
    ss : int, se : int, ah : int, al : int,
    dcTblOpts : JpegHuff.dec_table option vector,
    acTblOpts : JpegHuff.dec_table option vector,
    restartInterval : int,
    br : JpegBits.bit_reader,
    compCoeffs : int array vector,
    compBlockStrides : int vector
  ) : unit =
    let
      val ns = Vector.length scanComps
      val () =
        if ss < 0 orelse se < ss orelse se > 63 orelse ah < 0 orelse ah > 13 orelse al < 0 orelse al > 13 then
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                         "invalid progressive scan spectral/approximation bounds")
        else if ah > 0 andalso ah <> al + 1 then
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                         "progressive refinement scan must refine one bit at a time (Ah = Al + 1)")
        else if ss = 0 andalso se <> 0 then
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                         "progressive DC scan must have Se = 0")
        else if ss > 0 andalso ns <> 1 then
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                         "progressive AC scan must contain exactly 1 component")
        else ()

      val mcuCols = (width + 8 * maxH - 1) div (8 * maxH)
      val mcuRows = (height + 8 * maxV - 1) div (8 * maxV)
      val mcuCount = ref 0
      val rstIdx = ref 0
      val eobrun = ref 0
      val dcPreds = Vector.tabulate (ns, fn _ => ref 0)

      fun checkRestart () =
        if restartInterval > 0 andalso !mcuCount > 0 andalso (!mcuCount mod restartInterval = 0) then (
          JpegBits.consumeRestart (br, !rstIdx);
          rstIdx := !rstIdx + 1;
          eobrun := 0;
          Vector.app (fn r => r := 0) dcPreds
        ) else ()

      fun requireDc s =
        case Vector.sub (dcTblOpts, s) of
          SOME t => t
        | NONE =>
            JpegBits.fail (JpegBits.EInvalidHuffmanTable, SOME (JpegBits.brPos br),
                           "missing DC Huffman table for progressive scan")

      fun requireAc s =
        case Vector.sub (acTblOpts, s) of
          SOME t => t
        | NONE =>
            JpegBits.fail (JpegBits.EInvalidHuffmanTable, SOME (JpegBits.brPos br),
                           "missing AC Huffman table for progressive scan")
    in
      if ss = 0 then
        (* DC scan: initial (ah = 0) or refinement (ah > 0), interleaved or non-interleaved *)
        let
          val isRefine = ah > 0
          val bitVal = JpegBits.pow2 al
          val dcTbls =
            if isRefine then Vector.fromList []
            else Vector.tabulate (ns, requireDc)

          fun doDcBlock (s : int, ci : int, blkIdx : int) : unit =
            let
              val coeffs = Vector.sub (compCoeffs, ci)
              val off = blkIdx * 64
            in
              if isRefine then
                if JpegBits.readBit br = 1 then
                  Array.update (coeffs, off, Array.sub (coeffs, off) + bitVal)
                else ()
              else
                let
                  val dcTbl = Vector.sub (dcTbls, s)
                  val pred = Vector.sub (dcPreds, s)
                  val t = JpegHuff.decode (dcTbl, br)
                  val () =
                    if t > 15 then
                      JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                                     "progressive DC category exceeds 15")
                    else ()
                  val diff = if t = 0 then 0 else JpegHuff.extend (JpegBits.readBits (br, t), t)
                  val dc = !pred + diff
                  val shifted = JpegBits.shiftLeftSigned (dc, al)
                  val () =
                    if dc < ~32768 orelse dc > 32767 orelse shifted < ~32768 orelse shifted > 32767 then
                      JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                                     "progressive DC coefficient out of 16-bit range")
                    else ()
                in
                  pred := dc;
                  Array.update (coeffs, off, shifted)
                end
            end
        in
          if ns = 1 then
            let
              val sc = Vector.sub (scanComps, 0)
              val ci = #compIdx sc
              val fc = Vector.sub (frameComps, ci)
              val compW = (width * (#h fc) + maxH - 1) div maxH
              val compH = (height * (#v fc) + maxV - 1) div maxV
              val blocksW = (compW + 7) div 8
              val blocksH = (compH + 7) div 8
              val stride = Vector.sub (compBlockStrides, ci)
              fun row by =
                if by >= blocksH then ()
                else
                  let
                    fun col bx =
                      if bx >= blocksW then ()
                      else (
                        checkRestart ();
                        doDcBlock (0, ci, by * stride + bx);
                        mcuCount := !mcuCount + 1;
                        col (bx + 1)
                      )
                  in col 0; row (by + 1) end
            in
              row 0
            end
          else
            let
              fun mcuRow my =
                if my >= mcuRows then ()
                else
                  let
                    fun mcuCol mx =
                      if mx >= mcuCols then ()
                      else (
                        checkRestart ();
                        let
                          fun compLoop s =
                            if s >= ns then ()
                            else
                              let
                                val sc = Vector.sub (scanComps, s)
                                val ci = #compIdx sc
                                val fc = Vector.sub (frameComps, ci)
                                val hi = #h fc
                                val vi = #v fc
                                val stride = Vector.sub (compBlockStrides, ci)
                                fun bvLoop bv =
                                  if bv >= vi then ()
                                  else
                                    let
                                      val by = my * vi + bv
                                      fun bhLoop bh =
                                        if bh >= hi then ()
                                        else (
                                          doDcBlock (s, ci, by * stride + (mx * hi + bh));
                                          bhLoop (bh + 1)
                                        )
                                    in bhLoop 0; bvLoop (bv + 1) end
                              in bvLoop 0; compLoop (s + 1) end
                        in
                          compLoop 0;
                          mcuCount := !mcuCount + 1;
                          mcuCol (mx + 1)
                        end
                      )
                  in mcuCol 0; mcuRow (my + 1) end
            in
              mcuRow 0
            end
        end
      else
        (* AC scan (Ns = 1): initial (ah = 0) or refinement (ah > 0) *)
        let
          val sc = Vector.sub (scanComps, 0)
          val ci = #compIdx sc
          val fc = Vector.sub (frameComps, ci)
          val compW = (width * (#h fc) + maxH - 1) div maxH
          val compH = (height * (#v fc) + maxV - 1) div maxV
          val blocksW = (compW + 7) div 8
          val blocksH = (compH + 7) div 8
          val stride = Vector.sub (compBlockStrides, ci)
          val coeffs = Vector.sub (compCoeffs, ci)
          val acTbl = requireAc 0
          val p1 = JpegBits.pow2 al
          val m1 = ~p1

          fun decodeAcInitialBlock (off : int) : unit =
            if !eobrun > 0 then eobrun := !eobrun - 1
            else
              let
                fun kLoop k =
                  if k > se then ()
                  else
                    let
                      val rs = JpegHuff.decode (acTbl, br)
                      val r = rs div 16
                      val s = rs mod 16
                    in
                      if s = 0 then
                        if r = 15 then kLoop (k + 16)
                        else
                          let
                            val extra = if r > 0 then JpegBits.readBits (br, r) else 0
                          in
                            eobrun := JpegBits.pow2 r + extra - 1
                          end
                      else
                        let val k2 = k + r
                        in
                          if k2 > se then
                            JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                                           "progressive AC initial coefficient index past Se")
                          else
                            let
                              val v = JpegHuff.extend (JpegBits.readBits (br, s), s)
                              val shifted = JpegBits.shiftLeftSigned (v, al)
                              val () =
                                if shifted < ~32768 orelse shifted > 32767 then
                                  JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                                                 "progressive AC coefficient out of 16-bit range")
                                else ()
                            in
                              Array.update (coeffs, off + Vector.sub (JpegDct.zigzagToNatural, k2),
                                            shifted);
                              kLoop (k2 + 1)
                            end
                        end
                    end
              in
                kLoop ss
              end

          fun refineNonZero (off : int, k : int) : unit =
            let
              val idx = off + Vector.sub (JpegDct.zigzagToNatural, k)
              val c = Array.sub (coeffs, idx)
            in
              if c <> 0 then
                if JpegBits.readBit br = 1 then
                  Array.update (coeffs, idx, if c > 0 then c + p1 else c + m1)
                else ()
              else ()
            end

          fun decodeAcRefineBlock (off : int) : unit =
            let
              fun outerLoop k =
                if k > se then k
                else
                  let
                    val rs = JpegHuff.decode (acTbl, br)
                    val r = rs div 16
                    val s = rs mod 16
                  in
                    if s <> 0 then
                      let
                        val () =
                          if s <> 1 then
                            JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                                           "progressive AC refinement symbol must have s = 1")
                          else ()
                        val newVal = if JpegBits.readBit br = 1 then p1 else m1
                        fun findZero (kk, remZeros) =
                          if kk > se then
                            JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                                           "progressive AC refinement zero run past Se")
                          else
                            let
                              val idx = off + Vector.sub (JpegDct.zigzagToNatural, kk)
                              val c = Array.sub (coeffs, idx)
                            in
                              if c <> 0 then (
                                if JpegBits.readBit br = 1 then
                                  Array.update (coeffs, idx, if c > 0 then c + p1 else c + m1)
                                else ();
                                findZero (kk + 1, remZeros)
                              ) else if remZeros = 0 then (
                                Array.update (coeffs, idx, newVal);
                                kk + 1
                              ) else
                                findZero (kk + 1, remZeros - 1)
                            end
                        val nextK = findZero (k, r)
                      in
                        outerLoop nextK
                      end
                    else if r <> 15 then
                      let
                        val extra = if r > 0 then JpegBits.readBits (br, r) else 0
                      in
                        eobrun := JpegBits.pow2 r + extra;
                        k
                      end
                    else
                      (* ZRL: skip 16 zeros while refining every nonzero encountered *)
                      let
                        fun skipZrl (kk, remZeros) =
                          if remZeros <= 0 then kk
                          else if kk > se then
                            JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                                           "progressive AC refinement ZRL past Se")
                          else
                            let
                              val idx = off + Vector.sub (JpegDct.zigzagToNatural, kk)
                              val c = Array.sub (coeffs, idx)
                            in
                              if c <> 0 then (
                                if JpegBits.readBit br = 1 then
                                  Array.update (coeffs, idx, if c > 0 then c + p1 else c + m1)
                                else ();
                                skipZrl (kk + 1, remZeros)
                              ) else
                                skipZrl (kk + 1, remZeros - 1)
                            end
                        val nextK = skipZrl (k, 16)
                      in
                        outerLoop nextK
                      end
                  end

              val kAfter = if !eobrun = 0 then outerLoop ss else ss
            in
              if !eobrun > 0 then (
                let
                  fun tail k =
                    if k > se then ()
                    else (refineNonZero (off, k); tail (k + 1))
                in
                  tail kAfter
                end;
                eobrun := !eobrun - 1
              ) else ()
            end

          fun row by =
            if by >= blocksH then ()
            else
              let
                fun col bx =
                  if bx >= blocksW then ()
                  else
                    let val off = (by * stride + bx) * 64
                    in
                      checkRestart ();
                      if ah = 0 then decodeAcInitialBlock off
                      else decodeAcRefineBlock off;
                      mcuCount := !mcuCount + 1;
                      col (bx + 1)
                    end
              in col 0; row (by + 1) end
        in
          row 0
        end
    end

  (* Final IDCT pass after all SOF2 progressive scans complete. *)
  fun idctProgressiveCoeffs (
    mcuCols : int, mcuRows : int, precision : int,
    frameComps : frame_comp vector,
    quants : int vector vector,
    useFloat : bool,
    compCoeffs : int array vector,
    compBlockStrides : int vector
  ) : int array vector * int vector =
    let
      val nComp = Vector.length frameComps
      val wsInt = Array.array (64, 0)
      val wsReal = Array.array (64, 0.0)
      val strides = Vector.tabulate (nComp, fn ci =>
        mcuCols * (#h (Vector.sub (frameComps, ci))) * 8)
      val planes = Vector.tabulate (nComp, fn ci =>
        let
          val fc = Vector.sub (frameComps, ci)
          val bw = mcuCols * (#h fc)
          val bh = mcuRows * (#v fc)
          val stride = Vector.sub (strides, ci)
          val planeSz = JpegSample.safeMulChecked (stride, bh * 8, Array.maxLen,
                                                   "progressive IDCT plane exceeds maximum array length")
          val plane = Array.array (planeSz, 0)
          val coeffs = Vector.sub (compCoeffs, ci)
          val bStride = Vector.sub (compBlockStrides, ci)
          val quant = Vector.sub (quants, ci)
          fun row by =
            if by >= bh then ()
            else
              let
                fun col bx =
                  if bx >= bw then ()
                  else (
                    runIdct (useFloat, coeffs, (by * bStride + bx) * 64, quant,
                             precision, plane, (by * 8) * stride + bx * 8, stride,
                             wsInt, wsReal);
                    col (bx + 1)
                  )
              in col 0; row (by + 1) end
        in
          row 0;
          plane
        end)
    in
      (planes, strides)
    end

  (* ---- Baseline (SOF0) & Progressive (SOF2) Encoding ---- *)

  fun incFreq (freq : int array, sym : int) : unit =
    Array.update (freq, sym, Array.sub (freq, sym) + 1)

  (* Encode (or count frequencies for) a Baseline SOF0 interleaved scan. *)
  fun encodeSeqBlock (
    coeffs : int array,
    off : int,
    pred : int ref,
    dcEnc : JpegHuff.enc_table,
    acEnc : JpegHuff.enc_table,
    bw : JpegBits.bit_writer
  ) : unit =
    let
      val dc = Array.sub (coeffs, off)
      val diff = dc - !pred
      val () = pred := dc
      val (dcCat, dcBits) = JpegHuff.encodeCategory diff
      val () = (
        JpegHuff.encodeSym (dcEnc, bw, dcCat);
        if dcCat > 0 then JpegBits.bwWriteBits (bw, dcBits, dcCat) else ()
      )

      fun findLast k =
        if k < 1 then 0
        else if Array.sub (coeffs, off + Vector.sub (JpegDct.zigzagToNatural, k)) <> 0 then k
        else findLast (k - 1)
      val lastNz = findLast 63

      fun emitAcSym (sym : int, bits : int, nbits : int) : unit = (
        JpegHuff.encodeSym (acEnc, bw, sym);
        if nbits > 0 then JpegBits.bwWriteBits (bw, bits, nbits) else ()
      )

      fun acLoop (k : int, zeroRun : int) : unit =
        if k > lastNz then
          if lastNz < 63 then emitAcSym (0x00, 0, 0) else ()
        else
          let val v = Array.sub (coeffs, off + Vector.sub (JpegDct.zigzagToNatural, k))
          in
            if v = 0 then acLoop (k + 1, zeroRun + 1)
            else
              let
                fun emitZrl r =
                  if r < 16 then r
                  else (emitAcSym (0xF0, 0, 0); emitZrl (r - 16))
                val r = emitZrl zeroRun
                val (s, b) = JpegHuff.encodeCategory v
              in
                emitAcSym (r * 16 + s, b, s);
                acLoop (k + 1, 0)
              end
          end
    in
      acLoop (1, 0)
    end

  fun encodeBaselineScan (
    mcuCols : int, mcuRows : int,
    frameComps : frame_comp vector,
    compCoeffs : int array vector,
    compBlockStrides : int vector,
    dcTblIds : int vector,
    acTblIds : int vector,
    restartInterval : int,
    countOnly : bool,
    dcFreqs : int array vector,
    acFreqs : int array vector,
    dcEncs : JpegHuff.enc_table vector,
    acEncs : JpegHuff.enc_table vector,
    bwOpt : JpegBits.bit_writer option
  ) : unit =
    let
      val nComp = Vector.length frameComps
      val dcPreds = Vector.tabulate (nComp, fn _ => ref 0)
      val mcuCount = ref 0
      val rstIdx = ref 0

      fun encodeBlock (ci : int, off : int) : unit =
        let
          val coeffs = Vector.sub (compCoeffs, ci)
          val pred = Vector.sub (dcPreds, ci)
          val td = Vector.sub (dcTblIds, ci)
          val ta = Vector.sub (acTblIds, ci)
        in
          if not countOnly then
            encodeSeqBlock (
              coeffs, off, pred,
              Vector.sub (dcEncs, td), Vector.sub (acEncs, ta), valOf bwOpt)
          else
            let
              val dc = Array.sub (coeffs, off)
              val diff = dc - !pred
              val () = pred := dc
              val (dcCat, _) = JpegHuff.encodeCategory diff
              val () = incFreq (Vector.sub (dcFreqs, td), dcCat)

              fun findLast k =
                if k < 1 then 0
                else if Array.sub (coeffs, off + Vector.sub (JpegDct.zigzagToNatural, k)) <> 0 then k
                else findLast (k - 1)
              val lastNz = findLast 63

              fun acLoop (k : int, zeroRun : int) : unit =
                if k > lastNz then
                  if lastNz < 63 then incFreq (Vector.sub (acFreqs, ta), 0x00) else ()
                else
                  let val v = Array.sub (coeffs, off + Vector.sub (JpegDct.zigzagToNatural, k))
                  in
                    if v = 0 then acLoop (k + 1, zeroRun + 1)
                    else
                      let
                        fun emitZrl r =
                          if r < 16 then r
                          else (incFreq (Vector.sub (acFreqs, ta), 0xF0); emitZrl (r - 16))
                        val r = emitZrl zeroRun
                        val (s, _) = JpegHuff.encodeCategory v
                      in
                        incFreq (Vector.sub (acFreqs, ta), r * 16 + s);
                        acLoop (k + 1, 0)
                      end
                  end
            in
              acLoop (1, 0)
            end
        end

      fun checkRestart () =
        if restartInterval > 0 andalso !mcuCount > 0 andalso (!mcuCount mod restartInterval = 0) then (
          Vector.app (fn r => r := 0) dcPreds;
          if countOnly then ()
          else JpegBits.bwEmitRestart (valOf bwOpt, !rstIdx);
          rstIdx := !rstIdx + 1
        ) else ()

      fun mcuRow my =
        if my >= mcuRows then ()
        else
          let
            fun mcuCol mx =
              if mx >= mcuCols then ()
              else (
                checkRestart ();
                let
                  fun compLoop ci =
                    if ci >= nComp then ()
                    else
                      let
                        val fc = Vector.sub (frameComps, ci)
                        val hi = #h fc
                        val vi = #v fc
                        val stride = Vector.sub (compBlockStrides, ci)
                        fun bvLoop bv =
                          if bv >= vi then ()
                          else
                            let
                              val by = my * vi + bv
                              fun bhLoop bh =
                                if bh >= hi then ()
                                else (
                                  encodeBlock (ci, (by * stride + (mx * hi + bh)) * 64);
                                  bhLoop (bh + 1)
                                )
                            in bhLoop 0; bvLoop (bv + 1) end
                      in bvLoop 0; compLoop (ci + 1) end
                in
                  compLoop 0;
                  mcuCount := !mcuCount + 1;
                  mcuCol (mx + 1)
                end
              )
          in mcuCol 0; mcuRow (my + 1) end
    in
      mcuRow 0;
      if countOnly then () else JpegBits.bwFlush (valOf bwOpt)
    end

  (* Standard IJG progressive scan script (10 scans for 3-component YCbCr). *)
  fun progressiveScript (nComp : int) : scan_spec list =
    case nComp of
      1 => [
        {comps = [0], ss = 0, se = 0, ah = 0, al = 1},
        {comps = [0], ss = 1, se = 5, ah = 0, al = 2},
        {comps = [0], ss = 6, se = 63, ah = 0, al = 2},
        {comps = [0], ss = 1, se = 63, ah = 2, al = 1},
        {comps = [0], ss = 0, se = 0, ah = 1, al = 0},
        {comps = [0], ss = 1, se = 63, ah = 1, al = 0}
      ]
    | 3 => [
        {comps = [0, 1, 2], ss = 0, se = 0, ah = 0, al = 1},
        {comps = [0], ss = 1, se = 5, ah = 0, al = 2},
        {comps = [2], ss = 1, se = 63, ah = 0, al = 1},
        {comps = [1], ss = 1, se = 63, ah = 0, al = 1},
        {comps = [0], ss = 6, se = 63, ah = 0, al = 2},
        {comps = [0], ss = 1, se = 63, ah = 2, al = 1},
        {comps = [0, 1, 2], ss = 0, se = 0, ah = 1, al = 0},
        {comps = [2], ss = 1, se = 63, ah = 1, al = 0},
        {comps = [1], ss = 1, se = 63, ah = 1, al = 0},
        {comps = [0], ss = 1, se = 63, ah = 1, al = 0}
      ]
    | 4 => [
        {comps = [0, 1, 2, 3], ss = 0, se = 0, ah = 0, al = 1},
        {comps = [0], ss = 1, se = 5, ah = 0, al = 2},
        {comps = [0], ss = 6, se = 63, ah = 0, al = 2},
        {comps = [0], ss = 1, se = 63, ah = 2, al = 1},
        {comps = [1], ss = 1, se = 63, ah = 0, al = 1},
        {comps = [2], ss = 1, se = 63, ah = 0, al = 1},
        {comps = [3], ss = 1, se = 63, ah = 0, al = 1},
        {comps = [0, 1, 2, 3], ss = 0, se = 0, ah = 1, al = 0},
        {comps = [1], ss = 1, se = 63, ah = 1, al = 0},
        {comps = [2], ss = 1, se = 63, ah = 1, al = 0},
        {comps = [3], ss = 1, se = 63, ah = 1, al = 0},
        {comps = [0], ss = 1, se = 63, ah = 1, al = 0}
      ]
    | _ =>
        JpegBits.fail (JpegBits.EUnsupportedImageLayout, NONE,
                       "unsupported progressive component count")

  fun eobRunBits (n : int) : int * int =
    (* For n >= 1, find r in 0..14 with 2^r <= n < 2^(r+1), return (r, n - 2^r). *)
    let
      fun findR (r, p) =
        if p * 2 > n then (r, n - p)
        else findR (r + 1, p * 2)
    in
      findR (0, 1)
    end

  (* Encode (or count frequencies for) a single SOF2 progressive scan. *)
  fun encodeProgressiveScan (
    width : int, height : int,
    maxH : int, maxV : int,
    mcuCols : int, mcuRows : int,
    frameComps : frame_comp vector,
    compCoeffs : int array vector,
    compBlockStrides : int vector,
    spec : scan_spec,
    tblIds : int vector,
    restartInterval : int,
    useEobN : bool,
    countOnly : bool,
    freqs : int array vector,
    encs : JpegHuff.enc_table vector,
    bwOpt : JpegBits.bit_writer option
  ) : unit =
    let
      val compsV = Vector.fromList (#comps spec)
      val ns = Vector.length compsV
      val ss = #ss spec
      val se = #se spec
      val ah = #ah spec
      val al = #al spec
      val shiftDiv = JpegBits.pow2 al
      val mcuCount = ref 0
      val rstIdx = ref 0
      val dcPreds = Vector.tabulate (ns, fn _ => ref 0)
      val eobrun = ref 0
      val maxEob = if useEobN then 32767 else 1
      (* Pending refinement bits accumulated across an EOB run (stored reversed). *)
      val eobCorrRev : int list ref = ref []

      fun emitSym (tblIdx : int, sym : int) : unit =
        if countOnly then incFreq (Vector.sub (freqs, tblIdx), sym)
        else JpegHuff.encodeSym (Vector.sub (encs, tblIdx), valOf bwOpt, sym)

      fun emitBits (bits : int, nbits : int) : unit =
        if countOnly orelse nbits <= 0 then ()
        else JpegBits.bwWriteBits (valOf bwOpt, bits, nbits)

      fun emitCorrBitsRev (bitsRev : int list) : unit =
        if countOnly then ()
        else
          let val bw = valOf bwOpt
          in List.app (fn b => JpegBits.bwWriteBits (bw, b, 1)) (List.rev bitsRev) end

      fun flushEob (tblIdx : int) : unit =
        let val n = !eobrun
        in
          if n <= 0 then ()
          else
            let val (r, extra) = eobRunBits n
            in
              emitSym (tblIdx, r * 16);
              if r > 0 then emitBits (extra, r) else ();
              emitCorrBitsRev (!eobCorrRev);
              eobrun := 0;
              eobCorrRev := []
            end
        end

      fun checkRestart (tblIdxForEob : int) : unit =
        if restartInterval > 0 andalso !mcuCount > 0 andalso (!mcuCount mod restartInterval = 0) then (
          if ss > 0 then flushEob tblIdxForEob else ();
          Vector.app (fn r => r := 0) dcPreds;
          if countOnly then ()
          else JpegBits.bwEmitRestart (valOf bwOpt, !rstIdx);
          rstIdx := !rstIdx + 1
        ) else ()
    in
      if ss = 0 then
        (* DC initial (ah = 0) or DC refinement (ah > 0) *)
        let
          fun doDcBlock (s : int, ci : int, blkIdx : int) : unit =
            let
              val coeffs = Vector.sub (compCoeffs, ci)
              val rawDc = Array.sub (coeffs, blkIdx * 64)
            in
              if ah = 0 then
                let
                  val shifted = Int.div (rawDc, shiftDiv)
                  val pred = Vector.sub (dcPreds, s)
                  val diff = shifted - !pred
                  val () = pred := shifted
                  val (cat, bits) = JpegHuff.encodeCategory diff
                  val tid = Vector.sub (tblIds, s)
                in
                  emitSym (tid, cat);
                  if cat > 0 then emitBits (bits, cat) else ()
                end
              else
                let val bit = (Int.div (rawDc, shiftDiv)) mod 2
                in emitBits (bit, 1) end
            end
        in
          if ns = 1 then
            let
              val ci = Vector.sub (compsV, 0)
              val fc = Vector.sub (frameComps, ci)
              val compW = (width * (#h fc) + maxH - 1) div maxH
              val compH = (height * (#v fc) + maxV - 1) div maxV
              val blocksW = (compW + 7) div 8
              val blocksH = (compH + 7) div 8
              val stride = Vector.sub (compBlockStrides, ci)
              fun row by =
                if by >= blocksH then ()
                else
                  let
                    fun col bx =
                      if bx >= blocksW then ()
                      else (
                        checkRestart 0;
                        doDcBlock (0, ci, by * stride + bx);
                        mcuCount := !mcuCount + 1;
                        col (bx + 1)
                      )
                  in col 0; row (by + 1) end
            in
              row 0;
              if countOnly then () else JpegBits.bwFlush (valOf bwOpt)
            end
          else
            let
              fun mcuRow my =
                if my >= mcuRows then ()
                else
                  let
                    fun mcuCol mx =
                      if mx >= mcuCols then ()
                      else (
                        checkRestart 0;
                        let
                          fun compLoop s =
                            if s >= ns then ()
                            else
                              let
                                val ci = Vector.sub (compsV, s)
                                val fc = Vector.sub (frameComps, ci)
                                val hi = #h fc
                                val vi = #v fc
                                val stride = Vector.sub (compBlockStrides, ci)
                                fun bvLoop bv =
                                  if bv >= vi then ()
                                  else
                                    let
                                      val by = my * vi + bv
                                      fun bhLoop bh =
                                        if bh >= hi then ()
                                        else (
                                          doDcBlock (s, ci, by * stride + (mx * hi + bh));
                                          bhLoop (bh + 1)
                                        )
                                    in bhLoop 0; bvLoop (bv + 1) end
                              in bvLoop 0; compLoop (s + 1) end
                        in
                          compLoop 0;
                          mcuCount := !mcuCount + 1;
                          mcuCol (mx + 1)
                        end
                      )
                  in mcuCol 0; mcuRow (my + 1) end
            in
              mcuRow 0;
              if countOnly then () else JpegBits.bwFlush (valOf bwOpt)
            end
        end
      else
        (* AC initial (ah = 0) or AC refinement (ah > 0), Ns = 1 *)
        let
          val ci = Vector.sub (compsV, 0)
          val fc = Vector.sub (frameComps, ci)
          val tid = Vector.sub (tblIds, 0)
          val compW = (width * (#h fc) + maxH - 1) div maxH
          val compH = (height * (#v fc) + maxV - 1) div maxV
          val blocksW = (compW + 7) div 8
          val blocksH = (compH + 7) div 8
          val stride = Vector.sub (compBlockStrides, ci)
          val coeffs = Vector.sub (compCoeffs, ci)

          fun encodeAcInitialBlock (off : int) : unit =
            let
              fun coeffAt k =
                let
                  val raw = Array.sub (coeffs, off + Vector.sub (JpegDct.zigzagToNatural, k))
                  (* Sign-magnitude shift right by Al per T.81 G.1.2.2 *)
                in
                  if raw < 0 then ~((~raw) div shiftDiv)
                  else raw div shiftDiv
                end

              fun findLast k =
                if k < ss then 0
                else if coeffAt k <> 0 then k
                else findLast (k - 1)
              val lastNz = findLast se
            in
              if lastNz = 0 then (
                eobrun := !eobrun + 1;
                if !eobrun >= maxEob then flushEob tid else ()
              ) else (
                flushEob tid;
                let
                  fun loop (k : int, zeroRun : int) : unit =
                    if k > lastNz then
                      if lastNz < se then (
                        eobrun := !eobrun + 1;
                        if !eobrun >= maxEob then flushEob tid else ()
                      ) else ()
                    else
                      let val v = coeffAt k
                      in
                        if v = 0 then loop (k + 1, zeroRun + 1)
                        else
                          let
                            fun emitZrl r =
                              if r < 16 then r
                              else (emitSym (tid, 0xF0); emitZrl (r - 16))
                            val r = emitZrl zeroRun
                            val (s, bits) = JpegHuff.encodeCategory v
                          in
                            emitSym (tid, r * 16 + s);
                            emitBits (bits, s);
                            loop (k + 1, 0)
                          end
                      end
                in
                  loop (ss, 0)
                end
              )
            end

          fun encodeAcRefineBlock (off : int) : unit =
            let
              fun magSignAt k =
                let
                  val raw = Array.sub (coeffs, off + Vector.sub (JpegDct.zigzagToNatural, k))
                  val absR = if raw < 0 then ~raw else raw
                  val mag = absR div shiftDiv
                in
                  (mag, raw > 0)
                end

              (* Find last NEWLY nonzero coefficient (mag = 1) in ss..se *)
              fun findLastNew k =
                if k < ss then 0
                else
                  let val (mag, _) = magSignAt k
                  in if mag = 1 then k else findLastNew (k - 1) end
              val eob = findLastNew se

              fun loop (k : int, zeroRun : int, corrRev : int list) : int list =
                if k > se then corrRev
                else
                  let val (mag, isPos) = magSignAt k
                  in
                    if k <= eob then
                      if mag = 0 then
                        let val zr = zeroRun + 1
                        in
                          if zr = 16 then (
                            flushEob tid;
                            emitSym (tid, 0xF0);
                            emitCorrBitsRev corrRev;
                            loop (k + 1, 0, [])
                          ) else
                            loop (k + 1, zr, corrRev)
                        end
                      else if mag >= 2 then
                        loop (k + 1, zeroRun, (mag mod 2) :: corrRev)
                      else (
                        (* mag = 1: newly nonzero *)
                        flushEob tid;
                        emitSym (tid, zeroRun * 16 + 1);
                        emitBits (if isPos then 1 else 0, 1);
                        emitCorrBitsRev corrRev;
                        loop (k + 1, 0, [])
                      )
                    else
                      (* k > eob: only collect correction bits for previously nonzero coeffs *)
                      if mag >= 2 then loop (k + 1, zeroRun, (mag mod 2) :: corrRev)
                      else loop (k + 1, zeroRun, corrRev)
                  end

              val tailCorrRev = loop (ss, 0, [])
            in
              if eob < se then (
                (* Append tailCorrRev (oldest first) onto eobCorrRev *)
                eobCorrRev := List.foldl (fn (b, acc) => b :: acc) (!eobCorrRev) (List.rev tailCorrRev);
                eobrun := !eobrun + 1;
                if !eobrun >= maxEob then flushEob tid else ()
              ) else ()
            end

          fun row by =
            if by >= blocksH then ()
            else
              let
                fun col bx =
                  if bx >= blocksW then ()
                  else
                    let val off = (by * stride + bx) * 64
                    in
                      checkRestart tid;
                      if ah = 0 then encodeAcInitialBlock off
                      else encodeAcRefineBlock off;
                      mcuCount := !mcuCount + 1;
                      col (bx + 1)
                    end
              in col 0; row (by + 1) end
        in
          row 0;
          flushEob tid;
          if countOnly then () else JpegBits.bwFlush (valOf bwOpt)
        end
    end

  (* ---- Lossless Spatial DPCM (SOF3, ITU-T T.81 Annex H) decoding ---- *)

  fun predictLossless (predSel : int, ra : int, rb : int, rc : int) : int =
    case predSel of
      1 => ra
    | 2 => rb
    | 3 => rc
    | 4 => ra + rb - rc
    | 5 => ra + Int.div (rb - rc, 2)
    | 6 => rb + Int.div (ra - rc, 2)
    | 7 => Int.div (ra + rb, 2)
    | _ =>
        JpegBits.fail (JpegBits.EInvalidScan, NONE,
                       "invalid SOF3 lossless predictor: " ^ Int.toString predSel)

  fun decodeLosslessDiff (dcTbl : JpegHuff.dec_table, br : JpegBits.bit_reader) : int =
    let val ssss = JpegHuff.decode (dcTbl, br)
    in
      if ssss = 0 then 0
      else if ssss = 16 then 32768
      else if ssss > 16 then
        JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                       "SOF3 lossless Huffman category exceeds 16")
      else JpegHuff.extend (JpegBits.readBits (br, ssss), ssss)
    end

  fun decodeLosslessScan (
    width : int, height : int, precision : int,
    maxH : int, maxV : int,
    frameComps : frame_comp vector,
    scanComps : scan_comp vector,
    ss : int, se : int, ah : int, al : int,
    dcTbls : JpegHuff.dec_table vector,
    restartInterval : int,
    br : JpegBits.bit_reader,
    planes : int array vector,
    planeStrides : int vector
  ) : unit =
    let
      val () =
        if ss < 1 orelse ss > 7 then
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                         "SOF3 lossless predictor Ss must be in 1..7")
        else if se <> 0 orelse ah <> 0 then
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                         "SOF3 lossless scan requires Se = 0 and Ah = 0")
        else if al < 0 orelse al >= precision then
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                         "SOF3 point transform Pt must be in 0..P-1")
        else ()
      val ns = Vector.length scanComps
      val initPred = JpegBits.pow2 (precision - al - 1)
      val ptScale = JpegBits.pow2 al
      val modMask = JpegBits.pow2 precision
      val mcuCount = ref 0
      val rstIdx = ref 0
      (* Track per-scan-component restart state: first sample & first row in interval *)
      val rstStartY = Vector.tabulate (ns, fn _ => ref 0)
      val isFirstInInterval = Vector.tabulate (ns, fn _ => ref true)

      fun decodeSample (s : int, ci : int, x : int, y : int, stride : int) : unit =
        let
          val plane = Vector.sub (planes, ci)
          val dcTbl = Vector.sub (dcTbls, s)
          val firstRef = Vector.sub (isFirstInInterval, s)
          val startYRef = Vector.sub (rstStartY, s)
          val px =
            if !firstRef then (
              firstRef := false;
              startYRef := y;
              initPred
            ) else if y = !startYRef then
              Array.sub (plane, y * stride + (x - 1))
            else if x = 0 then
              Array.sub (plane, (y - 1) * stride)
            else
              let
                val ra = Array.sub (plane, y * stride + (x - 1))
                val rb = Array.sub (plane, (y - 1) * stride + x)
                val rc = Array.sub (plane, (y - 1) * stride + (x - 1))
              in
                predictLossless (ss, ra, rb, rc)
              end
          val diff = decodeLosslessDiff (dcTbl, br)
          val raw = (px + diff) mod 65536
        in
          Array.update (plane, y * stride + x, raw)
        end

      fun checkRestart () =
        if restartInterval > 0 andalso !mcuCount > 0 andalso (!mcuCount mod restartInterval = 0) then (
          JpegBits.consumeRestart (br, !rstIdx);
          rstIdx := !rstIdx + 1;
          Vector.app (fn r => r := true) isFirstInInterval
        ) else ()

      val () =
        if ns = 1 then
          let
            val sc = Vector.sub (scanComps, 0)
            val ci = #compIdx sc
            val fc = Vector.sub (frameComps, ci)
            val compW = (width * (#h fc) + maxH - 1) div maxH
            val compH = (height * (#v fc) + maxV - 1) div maxV
            val stride = Vector.sub (planeStrides, ci)
            fun row y =
              if y >= compH then ()
              else
                let
                  fun col x =
                    if x >= compW then ()
                    else (
                      checkRestart ();
                      decodeSample (0, ci, x, y, stride);
                      mcuCount := !mcuCount + 1;
                      col (x + 1)
                    )
                in col 0; row (y + 1) end
          in
            row 0
          end
        else
          let
            val mcuCols = (width + maxH - 1) div maxH
            val mcuRows = (height + maxV - 1) div maxV
            fun mcuRow my =
              if my >= mcuRows then ()
              else
                let
                  fun mcuCol mx =
                    if mx >= mcuCols then ()
                    else (
                      checkRestart ();
                      let
                        fun compLoop s =
                          if s >= ns then ()
                          else
                            let
                              val sc = Vector.sub (scanComps, s)
                              val ci = #compIdx sc
                              val fc = Vector.sub (frameComps, ci)
                              val hi = #h fc
                              val vi = #v fc
                              val stride = Vector.sub (planeStrides, ci)
                              fun dyLoop dy =
                                if dy >= vi then ()
                                else
                                  let
                                    val y = my * vi + dy
                                    fun dxLoop dx =
                                      if dx >= hi then ()
                                      else (
                                        decodeSample (s, ci, mx * hi + dx, y, stride);
                                        dxLoop (dx + 1)
                                      )
                                  in dxLoop 0; dyLoop (dy + 1) end
                            in dyLoop 0; compLoop (s + 1) end
                      in
                        compLoop 0;
                        mcuCount := !mcuCount + 1;
                        mcuCol (mx + 1)
                      end
                    )
                in mcuCol 0; mcuRow (my + 1) end
          in
            mcuRow 0
          end

      (* Apply point transform shift << Pt after prediction completes *)
      fun applyPt s =
        if s >= ns then ()
        else
          let
            val sc = Vector.sub (scanComps, s)
            val ci = #compIdx sc
            val plane = Vector.sub (planes, ci)
            val plen = Array.length plane
            fun loop i =
              if i >= plen then ()
              else (
                Array.update (plane, i, (Array.sub (plane, i) * ptScale) mod modMask);
                loop (i + 1)
              )
          in
            if al > 0 orelse precision < 16 then loop 0 else ();
            applyPt (s + 1)
          end
    in
      applyPt 0
    end
end
