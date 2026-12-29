(* ITU-T T.4 (Group 3 1D/2D), Modified Huffman 1D (CCITTRLE), and ITU-T T.6
   (Group 4 MMR) bilevel facsimile codec.

   Implements: CCITT *)
structure Ccitt :> CCITT =
struct
  datatype mode =
      ModifiedHuffman1D
    | Group3_1D
    | Group3_2D of int
    | Group4

  type params = {
    mode : mode,
    columns : int,
    rows : int option,
    blackIs1 : bool,
    endOfLine : bool,
    encodedByteAlign : bool,
    endOfBlock : bool,
    lsbFirst : bool,
    maxOutput : int option
  }

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun defaultGroup4 {columns, rows} : params = {
    mode = Group4,
    columns = columns,
    rows = rows,
    blackIs1 = false,
    endOfLine = false,
    encodedByteAlign = false,
    endOfBlock = true,
    lsbFirst = false,
    maxOutput = SOME Deflate.defaultMaxOutput
  }

  fun defaultGroup3 {columns, rows} : params = {
    mode = Group3_1D,
    columns = columns,
    rows = rows,
    blackIs1 = false,
    endOfLine = true,
    encodedByteAlign = false,
    endOfBlock = true,
    lsbFirst = false,
    maxOutput = SOME Deflate.defaultMaxOutput
  }

  (* ---- Shared 2D changing-element helpers (0 = white, 1 = black) ---- *)

  fun findNextChange (arr, cols, start, curColor) =
    let
      fun go i =
        if i >= cols then cols
        else if Array.sub (arr, i) <> curColor then i
        else go (i + 1)
    in
      go start
    end

  (* b1: first changing element on ref strictly to the right of a0 and of
     opposite color to color (the color of a0). Imaginary pixel -1 is white. *)
  fun findB1 (refArr, cols, a0, color) =
    if a0 < 0 then
      (* a0 = -1 is white; find first pixel >= 0 of opposite color (black) *)
      findNextChange (refArr, cols, 0, color)
    else if a0 >= cols then
      cols
    else if Array.sub (refArr, a0) = color then
      findNextChange (refArr, cols, a0 + 1, color)
    else
      let
        val samePos = findNextChange (refArr, cols, a0 + 1, 1 - color)
      in
        if samePos >= cols then cols
        else findNextChange (refArr, cols, samePos + 1, color)
      end

  (* b2: next changing element on ref strictly to the right of b1. *)
  fun findB2 (refArr, cols, b1, color) =
    if b1 >= cols then cols
    else findNextChange (refArr, cols, b1 + 1, 1 - color)

  fun validateCommon (mode, columns, rows) =
    (if columns <= 0 then
       fail ("CCITT-PARAM", "columns must be positive", 0)
     else ();
     case rows of
       SOME r =>
         if r < 0 then fail ("CCITT-PARAM", "rows must be non-negative", 0)
         else ()
     | NONE => ();
     case mode of
       Group3_2D k =>
         if k <= 0 then fail ("CCITT-PARAM", "Group3_2D K parameter must be positive", 0)
         else ()
     | _ => ())

  (* ---- Encoder ---- *)

  val maxRowBytes = 1048576

  fun encode (p : params) data =
    let
      val {mode, columns, rows, blackIs1, endOfLine, encodedByteAlign,
           endOfBlock, lsbFirst, maxOutput = _} = p
      val () = validateCommon (mode, columns, rows)
      val rowBytesInf =
        IntInf.div (IntInf.+ (IntInf.fromInt columns, IntInf.fromInt 7), IntInf.fromInt 8)
      val () =
        if IntInf.> (rowBytesInf, IntInf.fromInt maxRowBytes)
           orelse IntInf.> (rowBytesInf, IntInf.fromInt Word8Array.maxLen) then
          fail ("OUTPUT-LIMIT", "CCITT scanline exceeds maximum buffer size", 0)
        else ()
      val inLen = Word8Vector.length data
      val () =
        if IntInf.> (rowBytesInf, IntInf.fromInt inLen) then
          if inLen = 0 then ()
          else fail ("CCITT-PARAM", "input length is not a multiple of scanline byte width", 0)
        else ()
      val rowBytes = IntInf.toInt rowBytesInf
      val () =
        if inLen mod rowBytes <> 0 then
          fail ("CCITT-PARAM", "input length is not a multiple of scanline byte width", 0)
        else ()
      val numRows = inLen div rowBytes
      val () =
        case rows of
          SOME r =>
            if r <> numRows then
              fail ("CCITT-PARAM", "input row count does not match rows parameter", 0)
            else ()
        | NONE => ()

      val initCap = Int.max (32, inLen + 32)
      val out = ByteBuf.new initCap

      fun emitByte rawByte =
        let
          val b =
            if lsbFirst then Binary.reverseBitsByte (Word8.fromInt rawByte)
            else Word8.fromInt rawByte
        in
          ByteBuf.pushByte (out, b)
        end

      val bitBuf = ref 0
      val bitCnt = ref 0

      fun putBits (bits, len) =
        let
          fun go (k, mask) =
            if k <= 0 then ()
            else
              let
                val bit = if (bits div mask) mod 2 = 1 then 1 else 0
                val nb = !bitBuf * 2 + bit
                val nc = !bitCnt + 1
              in
                if nc = 8 then
                  (emitByte nb;
                   bitBuf := 0;
                   bitCnt := 0)
                else
                  (bitBuf := nb;
                   bitCnt := nc);
                go (k - 1, mask div 2)
              end
          fun pow2 (0, acc) = acc
            | pow2 (m, acc) = pow2 (m - 1, acc * 2)
        in
          if len <= 0 then ()
          else go (len, pow2 (len - 1, 1))
        end

      fun putCode ({bits, len} : CcittTables.code) = putBits (bits, len)

      fun alignZero () =
        if !bitCnt > 0 then
          putBits (0, 8 - !bitCnt)
        else ()

      (* Emit fill zeros so that writing a 12-bit EOL finishes on a byte boundary. *)
      fun putEolAligned () =
        let
          val pad = (12 - !bitCnt) mod 8
        in
          if pad > 0 then putBits (0, pad) else ();
          putCode CcittTables.eolCode
        end

      fun putRun (color, runLen) =
        let
          val makeupTab = if color = 0 then CcittTables.whiteMakeup else CcittTables.blackMakeup
          val termTab = if color = 0 then CcittTables.whiteTerm else CcittTables.blackTerm
          fun emitRem rem =
            if rem >= 2560 then
              (putCode (Vector.sub (makeupTab, 39));
               emitRem (rem - 2560))
            else if rem >= 64 then
              let
                val q = rem div 64
              in
                putCode (Vector.sub (makeupTab, q - 1));
                emitRem (rem - q * 64)
              end
            else
              putCode (Vector.sub (termTab, rem))
        in
          emitRem runLen
        end

      val refArr = Array.array (if numRows = 0 then 0 else columns, 0)
      val curArr = Array.array (if numRows = 0 then 0 else columns, 0)

      fun unpackRow rowIdx =
        let
          val base = rowIdx * rowBytes
          fun fillByte bi =
            if bi >= rowBytes then ()
            else
              let
                val bv = Word8.toInt (Word8Vector.sub (data, base + bi))
                val colBase = bi * 8
                fun fillBits (bitIdx, shiftVal) =
                  if bitIdx >= 8 orelse colBase + bitIdx >= columns then ()
                  else
                    let
                      val rawBit = (bv div shiftVal) mod 2
                      val px = if blackIs1 then rawBit else (1 - rawBit)
                    in
                      Array.update (curArr, colBase + bitIdx, px);
                      fillBits (bitIdx + 1, shiftVal div 2)
                    end
              in
                fillBits (0, 128);
                fillByte (bi + 1)
              end
        in
          fillByte 0
        end

      fun copyCurToRef () =
        let
          fun go i =
            if i >= columns then ()
            else (Array.update (refArr, i, Array.sub (curArr, i)); go (i + 1))
        in
          go 0
        end

      fun encode1DRow () =
        let
          fun go (col, color) =
            if col >= columns then ()
            else
              let
                val next = findNextChange (curArr, columns, col, color)
              in
                putRun (color, next - col);
                go (next, 1 - color)
              end
        in
          go (0, 0)
        end

      fun encode2DRow () =
        let
          fun go (a0, color) =
            if a0 >= columns then ()
            else
              let
                val a0Pos = if a0 < 0 then 0 else a0
                val a1 = findNextChange (curArr, columns, a0Pos, color)
                val b1 = findB1 (refArr, columns, a0, color)
                val b2 = findB2 (refArr, columns, b1, color)
              in
                if b2 < a1 then
                  (putCode CcittTables.modePass;
                   go (b2, color))
                else
                  let val d = a1 - b1
                  in
                    if d >= ~3 andalso d <= 3 then
                      (case d of
                         0 => putCode CcittTables.modeV0
                       | 1 => putCode CcittTables.modeVR1
                       | 2 => putCode CcittTables.modeVR2
                       | 3 => putCode CcittTables.modeVR3
                       | ~1 => putCode CcittTables.modeVL1
                       | ~2 => putCode CcittTables.modeVL2
                       | _ => putCode CcittTables.modeVL3;
                       go (a1, 1 - color))
                    else
                      let
                        val a2 =
                          if a1 >= columns then columns
                          else findNextChange (curArr, columns, a1 + 1, 1 - color)
                      in
                        putCode CcittTables.modeHoriz;
                        putRun (color, a1 - a0Pos);
                        putRun (1 - color, a2 - a1);
                        go (a2, color)
                      end
                  end
              end
        in
          go (~1, 0)
        end

      fun emitRtc (count, withTagOne) =
        let
          fun go 0 = ()
            | go k =
                (if encodedByteAlign andalso endOfLine then putEolAligned ()
                 else putCode CcittTables.eolCode;
                 if withTagOne then putBits (1, 1) else ();
                 go (k - 1))
        in
          go count
        end

      val () =
        case mode of
          ModifiedHuffman1D =>
            let
              fun loop r =
                if r >= numRows then ()
                else
                  (unpackRow r;
                   encode1DRow ();
                   alignZero ();
                   loop (r + 1))
            in
              loop 0
            end
        | Group3_1D =>
            let
              fun loop r =
                if r >= numRows then ()
                else
                  (unpackRow r;
                   if endOfLine then
                     if encodedByteAlign then putEolAligned ()
                     else putCode CcittTables.eolCode
                   else if encodedByteAlign andalso r > 0 then
                     alignZero ()
                   else ();
                   encode1DRow ();
                   loop (r + 1))
              val () = loop 0
              val () =
                if endOfBlock then
                  (if encodedByteAlign andalso not endOfLine then alignZero () else ();
                   emitRtc (6, false))
                else ()
            in
              alignZero ()
            end
        | Group3_2D kFactor =>
            let
              fun loop r =
                if r >= numRows then ()
                else
                  (unpackRow r;
                   if encodedByteAlign then putEolAligned ()
                   else putCode CcittTables.eolCode;
                   if r mod kFactor = 0 then
                     (putBits (1, 1);
                      encode1DRow ())
                   else
                     (putBits (0, 1);
                      encode2DRow ());
                   copyCurToRef ();
                   loop (r + 1))
              val () = loop 0
              val () = if endOfBlock then emitRtc (6, true) else ()
            in
              alignZero ()
            end
        | Group4 =>
            let
              fun loop r =
                if r >= numRows then ()
                else
                  (if r > 0 andalso encodedByteAlign then alignZero () else ();
                   unpackRow r;
                   encode2DRow ();
                   copyCurToRef ();
                   loop (r + 1))
              val () = loop 0
              val () =
                if endOfBlock then
                  (if encodedByteAlign then alignZero () else ();
                   putCode CcittTables.eolCode;
                   putCode CcittTables.eolCode)
                else ()
            in
              alignZero ()
            end
    in
      ByteBuf.toVector out
    end

  (* ---- Decoder ---- *)

  datatype trie_res = TSym of int | TEol | TEofZeros | TEofTrunc | TBad
  datatype eol_res = GotEol | EolEofZeros | EolFail
  datatype row_res = RowOk | RowEol | RowEofZeros

  fun getPx (arr : Word8Array.array, col : int) : int =
    let
      val b = Word8Array.sub (arr, col div 8)
      val sh = Word.fromInt (7 - (col mod 8))
    in
      Word8.toInt (Word8.andb (Word8.>> (b, sh), 0w1))
    end

  fun findNextChangeBits (arr : Word8Array.array, cols : int, start : int, curColor : int) : int =
    if start >= cols then cols
    else
      let
        val skipByte = if curColor = 0 then (0w0 : Word8.word) else 0wxFF
        fun scanPx i =
          if i >= cols then cols
          else if (i mod 8 = 0) andalso (i + 8 <= cols) andalso Word8Array.sub (arr, i div 8) = skipByte then
            scanByte ((i div 8) + 1)
          else if getPx (arr, i) <> curColor then i
          else scanPx (i + 1)
        and scanByte bi =
          let val base = bi * 8
          in
            if base >= cols then cols
            else if base + 8 <= cols andalso Word8Array.sub (arr, bi) = skipByte then
              scanByte (bi + 1)
            else scanPx base
          end
      in
        scanPx start
      end

  fun findB1Bits (refArr : Word8Array.array, cols : int, a0 : int, color : int) : int =
    if a0 < 0 then
      findNextChangeBits (refArr, cols, 0, color)
    else if a0 >= cols then
      cols
    else if getPx (refArr, a0) = color then
      findNextChangeBits (refArr, cols, a0 + 1, color)
    else
      let
        val samePos = findNextChangeBits (refArr, cols, a0 + 1, 1 - color)
      in
        if samePos >= cols then cols
        else findNextChangeBits (refArr, cols, samePos + 1, color)
      end

  fun findB2Bits (refArr : Word8Array.array, cols : int, b1 : int, color : int) : int =
    if b1 >= cols then cols
    else findNextChangeBits (refArr, cols, b1 + 1, 1 - color)

  fun decodeWithInf (maxOutputInf : IntInf.int option) (p : params) data =
    let
      val {mode, columns, rows, blackIs1, endOfLine, encodedByteAlign,
           endOfBlock, lsbFirst, maxOutput = _} = p
      val () = validateCommon (mode, columns, rows)
      val () =
        case maxOutputInf of
          SOME m =>
            if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()
      val rowBytesInf =
        IntInf.div (IntInf.+ (IntInf.fromInt columns, IntInf.fromInt 7), IntInf.fromInt 8)
      val inLen = Word8Vector.length data
    in
      if rows = SOME 0 orelse (rows = NONE andalso inLen = 0) then
        Word8Vector.fromList []
      else
        let
          val () =
            case rows of
              SOME r =>
                let
                  val totalBytesInf = IntInf.* (IntInf.fromInt r, rowBytesInf)
                  val () =
                    case maxOutputInf of
                      SOME m =>
                        if IntInf.> (totalBytesInf, m) then
                          fail ("OUTPUT-LIMIT", "CCITT output size exceeds maxOutput limit", 0)
                        else ()
                    | NONE => ()
                  val () =
                    if IntInf.> (rowBytesInf, IntInf.fromInt maxRowBytes)
                       orelse IntInf.> (rowBytesInf, IntInf.fromInt Word8Array.maxLen) then
                      fail ("OUTPUT-LIMIT", "CCITT scanline exceeds maximum buffer size", 0)
                    else ()
                in
                  if inLen = 0 then
                    fail ("TRUNCATED", "truncated CCITT stream", 0)
                  else ()
                end
            | NONE =>
                (if IntInf.> (rowBytesInf, IntInf.fromInt maxRowBytes)
                    orelse IntInf.> (rowBytesInf, IntInf.fromInt Word8Array.maxLen) then
                   fail ("OUTPUT-LIMIT", "CCITT scanline exceeds maximum buffer size", 0)
                 else ();
                 case maxOutputInf of
                   SOME m =>
                     if IntInf.> (m, IntInf.fromInt 0) andalso IntInf.> (rowBytesInf, m) then
                       fail ("OUTPUT-LIMIT", "CCITT scanline exceeds maxOutput limit", 0)
                     else ()
                 | NONE => ())
          val maxOutput =
            case maxOutputInf of
              NONE => NONE
            | SOME m =>
                case Int.maxInt of
                  SOME hi => if IntInf.> (m, IntInf.fromInt hi) then SOME hi else SOME (IntInf.toInt m)
                | NONE => SOME (IntInf.toInt m)
          val rowBytes = IntInf.toInt rowBytesInf
          val bytePos = ref 0
            val curByte = ref 0
            val bitsLeft = ref 0

            fun saveState () = (!bytePos, !curByte, !bitsLeft)
            fun restoreState (bp, cb, bl) =
              (bytePos := bp; curByte := cb; bitsLeft := bl)

            fun byteOffset () =
              if !bitsLeft = 0 then !bytePos else !bytePos - 1

            fun atByteEof () = !bitsLeft = 0 andalso !bytePos >= inLen

            fun alignByte () = bitsLeft := 0

            fun readBit () =
              let
                val bl = !bitsLeft
              in
                if bl = 0 then
                  if !bytePos >= inLen then ~1
                  else
                    let
                      val raw = Word8Vector.sub (data, !bytePos)
                      val b =
                        if lsbFirst then Word8.toInt (Binary.reverseBitsByte raw)
                        else Word8.toInt raw
                    in
                      bytePos := !bytePos + 1;
                      if b >= 128 then
                        (curByte := (b - 128) * 2;
                         bitsLeft := 7;
                         1)
                      else
                        (curByte := b * 2;
                         bitsLeft := 7;
                         0)
                    end
                else
                  let val cb = !curByte
                  in
                    bitsLeft := bl - 1;
                    if cb >= 128 then (curByte := (cb - 128) * 2; 1)
                    else (curByte := cb * 2; 0)
                  end
              end

            fun decodeTrie ({left, right, value} : CcittTables.trie) =
              let
                fun walk (node, sawOne) =
                  let val bit = readBit ()
                  in
                    if bit < 0 then
                      if sawOne then TEofTrunc else TEofZeros
                    else
                      let
                        val next =
                          if bit = 0 then Vector.sub (left, node)
                          else Vector.sub (right, node)
                      in
                        if next < 0 then TBad
                        else
                          let val v = Vector.sub (value, next)
                          in
                            if v = CcittTables.valInternal then
                              walk (next, sawOne orelse bit = 1)
                            else if v = CcittTables.valEol then TEol
                            else TSym v
                          end
                      end
                  end
              in
                walk (0, false)
              end

            fun readEolMin minZeros =
              let
                fun go z =
                  let val bit = readBit ()
                  in
                    if bit < 0 then EolEofZeros
                    else if bit = 0 then go (z + 1)
                    else if z >= minZeros then GotEol
                    else EolFail
                  end
              in
                go 0
              end

            fun readEol () = readEolMin 11

            val initCap =
              let
                val guess =
                  case rows of
                    SOME r =>
                      let
                        val capGuess =
                          if r > 65536 div rowBytes then 65536
                          else r * rowBytes
                      in
                        Int.max (16, capGuess)
                      end
                  | NONE => Int.max (64, Int.min (65536, inLen * 4))
              in
                case maxOutput of
                  SOME m => Int.min (guess, m)
                | NONE => guess
              end
            val out =
              case maxOutput of
                SOME m => ByteBuf.newBounded {initial = initCap, maxBytes = m}
              | NONE => ByteBuf.new initCap

            val needsRef =
              case mode of
                Group3_2D _ => true
              | Group4 => true
              | _ => false
            val refArr = Word8Array.array (if needsRef then rowBytes else 0, 0w0)
            val curArr = Word8Array.array (rowBytes, 0w0)

            fun fillSpan (start, count, color) =
              if count <= 0 then ()
              else
                let
                  val stop = start + count
                  val sb = start div 8
                  val eb = (stop - 1) div 8
                  val startBit = start mod 8
                  val endBit = (stop - 1) mod 8
                  val maskHi = Word8.>> (0wxFF, Word.fromInt startBit)
                  val maskLo = Word8.<< (0wxFF, Word.fromInt (7 - endBit))
                  fun applyMask (bi, m) =
                    let
                      val old = Word8Array.sub (curArr, bi)
                      val next = if color = 1 then Word8.orb (old, m) else Word8.andb (old, Word8.notb m)
                    in
                      Word8Array.update (curArr, bi, next)
                    end
                  val fillByte = if color = 1 then (0wxFF : Word8.word) else 0w0
                  fun fillMid bi =
                    if bi >= eb then ()
                    else (Word8Array.update (curArr, bi, fillByte); fillMid (bi + 1))
                in
                  if sb = eb then
                    applyMask (sb, Word8.andb (maskHi, maskLo))
                  else
                    (applyMask (sb, maskHi);
                     fillMid (sb + 1);
                     applyMask (eb, maskLo))
                end

            fun copyCurToRef () =
              if needsRef then Word8Array.copy {src = curArr, dst = refArr, di = 0}
              else ()

            val tailBits = columns mod 8
            val lastMask =
              if tailBits = 0 then (0wxFF : Word8.word)
              else Word8.<< (0wxFF, Word.fromInt (8 - tailBits))

            fun packCurRow () =
              let
                val () =
                  ByteBuf.reserve (out, rowBytes)
                  handle ByteBuf.CapacityExceeded =>
                    fail ("OUTPUT-LIMIT", "CCITT output exceeds maxOutput limit", byteOffset ())
                fun go bi =
                  if bi >= rowBytes then ()
                  else
                    let
                      val rawB = Word8Array.sub (curArr, bi)
                      val polarityB = if blackIs1 then rawB else Word8.xorb (rawB, 0wxFF)
                      val outB = if bi = rowBytes - 1 then Word8.andb (polarityB, lastMask) else polarityB
                    in
                      ByteBuf.pushByte (out, outB);
                      go (bi + 1)
                    end
              in
                go 0
              end

            fun decodeRun (color, remaining) =
              let
                val trie = if color = 0 then CcittTables.whiteTrie else CcittTables.blackTrie
                fun go acc =
                  case decodeTrie trie of
                    TSym v =>
                      let val total = acc + v
                      in
                        if total > remaining then
                          fail ("CCITT-OVERFLOW", "CCITT run length exceeds scanline width", byteOffset ())
                        else if v >= 64 then go total
                        else total
                      end
                  | TEol => fail ("CCITT-ROW", "unexpected EOL inside CCITT scanline", byteOffset ())
                  | TEofZeros => fail ("TRUNCATED", "unexpected end of CCITT run", byteOffset ())
                  | TEofTrunc => fail ("TRUNCATED", "truncated CCITT Huffman code", byteOffset ())
                  | TBad => fail ("CCITT-CODE", "invalid CCITT Huffman code", byteOffset ())
              in
                go 0
              end

            fun decode1DRow allowLeadingEol =
              let
                fun restRuns (col, color) =
                  if col >= columns then ()
                  else
                    let
                      val r = decodeRun (color, columns - col)
                    in
                      fillSpan (col, r, color);
                      restRuns (col + r, 1 - color)
                    end
              in
                case decodeTrie CcittTables.whiteTrie of
                  TEol =>
                    if allowLeadingEol then RowEol
                    else fail ("CCITT-CODE", "unexpected EOL in 1D scanline", byteOffset ())
                | TEofZeros => RowEofZeros
                | TEofTrunc => fail ("TRUNCATED", "truncated CCITT Huffman code", byteOffset ())
                | TBad => fail ("CCITT-CODE", "invalid CCITT Huffman code", byteOffset ())
                | TSym v =>
                    let
                      val firstLen =
                        if v > columns then
                          fail ("CCITT-OVERFLOW", "CCITT run length exceeds scanline width", byteOffset ())
                        else if v >= 64 then
                          v + decodeRun (0, columns - v)
                        else v
                    in
                      fillSpan (0, firstLen, 0);
                      restRuns (firstLen, 1);
                      RowOk
                    end
              end

            fun decode2DRow allowLeadingEol =
              let
                fun loop (a0, color) =
                  if a0 >= columns then RowOk
                  else
                    let
                      val a0Pos = if a0 < 0 then 0 else a0
                      val b1 = findB1Bits (refArr, columns, a0, color)
                      val b2 = findB2Bits (refArr, columns, b1, color)
                    in
                      case decodeTrie CcittTables.mode2DTrie of
                        TEofZeros =>
                          if a0 < 0 then RowEofZeros
                          else fail ("TRUNCATED", "truncated 2D CCITT scanline", byteOffset ())
                      | TEofTrunc =>
                          fail ("TRUNCATED", "truncated 2D CCITT code", byteOffset ())
                      | TBad =>
                          fail ("CCITT-CODE", "invalid 2D CCITT code", byteOffset ())
                      | TEol =>
                          if a0 < 0 andalso allowLeadingEol then RowEol
                          else fail ("CCITT-BAD-2D", "unexpected EOL inside 2D CCITT scanline", byteOffset ())
                      | TSym s =>
                          if s = CcittTables.symPass then
                            if b2 <= a0Pos then
                              fail ("CCITT-BAD-2D", "invalid CCITT Pass mode position", byteOffset ())
                            else
                              (fillSpan (a0Pos, b2 - a0Pos, color);
                               loop (b2, color))
                          else if s = CcittTables.symHoriz then
                            let
                              val r1 = decodeRun (color, columns - a0Pos)
                              val r2 = decodeRun (1 - color, columns - a0Pos - r1)
                            in
                              if r1 + r2 = 0 then
                                fail ("CCITT-BAD-2D", "empty CCITT Horizontal mode runs", byteOffset ())
                              else
                                (fillSpan (a0Pos, r1, color);
                                 fillSpan (a0Pos + r1, r2, 1 - color);
                                 loop (a0Pos + r1 + r2, color))
                            end
                          else if s = CcittTables.symUncomp then
                            fail ("CCITT-UNSUPPORTED", "CCITT uncompressed mode extension is not supported", byteOffset ())
                          else
                            let
                              val d =
                                if s = CcittTables.symV0 then 0
                                else if s = CcittTables.symVR1 then 1
                                else if s = CcittTables.symVR2 then 2
                                else if s = CcittTables.symVR3 then 3
                                else if s = CcittTables.symVL1 then ~1
                                else if s = CcittTables.symVL2 then ~2
                                else ~3
                              val a1 = b1 + d
                            in
                              if a1 < a0Pos orelse a1 > columns orelse (a0 >= 0 andalso a1 <= a0) then
                                fail ("CCITT-BAD-2D", "CCITT Vertical mode out of range", byteOffset ())
                              else
                                (fillSpan (a0Pos, a1 - a0Pos, color);
                                 loop (a1, 1 - color))
                            end
                    end
              in
                loop (~1, 0)
              end

            fun doneRows rowIdx =
              case rows of
                SOME r => rowIdx >= r
              | NONE => false

            fun onEarlyEnd msg =
              case rows of
                NONE => ()
              | SOME _ => fail ("TRUNCATED", msg, byteOffset ())

            fun onBlockEnd () =
              if endOfBlock then ()
              else onEarlyEnd "unexpected RTC/EOFB before requested row count"

            val () =
              case mode of
                ModifiedHuffman1D =>
                  let
                    fun loop rowIdx =
                      if doneRows rowIdx then ()
                      else if atByteEof () then
                        onEarlyEnd "truncated ModifiedHuffman1D stream"
                      else
                        case decode1DRow false of
                          RowOk =>
                            (packCurRow ();
                             alignByte ();
                             loop (rowIdx + 1))
                        | RowEofZeros => onEarlyEnd "truncated ModifiedHuffman1D stream"
                        | RowEol => fail ("CCITT-CODE", "unexpected EOL in ModifiedHuffman1D", byteOffset ())
                  in
                    loop 0
                  end
              | Group3_1D =>
                  if endOfLine then
                    let
                      fun loop rowIdx =
                        if doneRows rowIdx then ()
                        else
                          case readEol () of
                            EolEofZeros => onEarlyEnd "truncated Group 3 1D stream"
                          | EolFail => fail ("CCITT-EOL", "missing EOL in Group 3 1D stream", byteOffset ())
                          | GotEol =>
                              case decode1DRow true of
                                RowOk =>
                                  (packCurRow ();
                                   loop (rowIdx + 1))
                              | RowEol => onBlockEnd ()
                              | RowEofZeros => onEarlyEnd "truncated Group 3 1D stream after EOL"
                    in
                      loop 0
                    end
                  else
                    let
                      (* Consume optional leading EOL before row 0 if present. *)
                      val st0 = saveState ()
                      val () =
                        case readEol () of
                          GotEol => ()
                        | _ => restoreState st0
                      fun loop rowIdx =
                        if doneRows rowIdx then ()
                        else
                          let
                            val () = if rowIdx > 0 andalso encodedByteAlign then alignByte () else ()
                          in
                            if atByteEof () then
                              onEarlyEnd "truncated Group 3 1D stream"
                            else
                              case decode1DRow true of
                                RowOk =>
                                  (packCurRow ();
                                   loop (rowIdx + 1))
                              | RowEofZeros => onEarlyEnd "truncated Group 3 1D stream"
                              | RowEol =>
                                  let val st = saveState ()
                                  in
                                    case readEol () of
                                      GotEol => onBlockEnd ()
                                    | EolEofZeros => onBlockEnd ()
                                    | EolFail =>
                                        (restoreState st;
                                         case decode1DRow false of
                                           RowOk => (packCurRow (); loop (rowIdx + 1))
                                         | RowEofZeros => onEarlyEnd "truncated Group 3 1D stream"
                                         | RowEol => onBlockEnd ())
                                  end
                          end
                    in
                      loop 0
                    end
              | Group3_2D _ =>
                  let
                    fun loop rowIdx =
                      if doneRows rowIdx then ()
                      else
                        case readEol () of
                          EolEofZeros => onEarlyEnd "truncated Group 3 2D stream"
                        | EolFail => fail ("CCITT-EOL", "missing EOL in Group 3 2D stream", byteOffset ())
                        | GotEol =>
                            let val tag = readBit ()
                            in
                              if tag < 0 then
                                onEarlyEnd "truncated Group 3 2D tag bit"
                              else if tag = 1 then
                                case decode1DRow true of
                                  RowOk =>
                                    (packCurRow ();
                                     copyCurToRef ();
                                     loop (rowIdx + 1))
                                | RowEol => onBlockEnd ()
                                | RowEofZeros => onEarlyEnd "truncated Group 3 2D 1D-row"
                              else
                                (* Check for plain 6*EOL RTC where first 0 of 2nd EOL was read as tag = 0 *)
                                let val st = saveState ()
                                in
                                  case readEolMin 10 of
                                    GotEol => onBlockEnd ()
                                  | EolEofZeros => onEarlyEnd "truncated Group 3 2D 2D-row"
                                  | EolFail =>
                                      (restoreState st;
                                       case decode2DRow true of
                                         RowOk =>
                                           (packCurRow ();
                                            copyCurToRef ();
                                            loop (rowIdx + 1))
                                       | RowEol => onBlockEnd ()
                                       | RowEofZeros => onEarlyEnd "truncated Group 3 2D 2D-row")
                                end
                            end
                  in
                    loop 0
                  end
              | Group4 =>
                  let
                    fun loop rowIdx =
                      if doneRows rowIdx then ()
                      else
                        let
                          val () = if rowIdx > 0 andalso encodedByteAlign then alignByte () else ()
                        in
                          if atByteEof () then
                            onEarlyEnd "truncated Group 4 stream"
                          else
                            case decode2DRow true of
                              RowOk =>
                                (packCurRow ();
                                 copyCurToRef ();
                                 loop (rowIdx + 1))
                            | RowEofZeros => onEarlyEnd "truncated Group 4 stream"
                            | RowEol =>
                                (case readEol () of
                                   GotEol => onBlockEnd ()
                                 | _ => fail ("CCITT-EOL", "malformed Group 4 EOFB marker", byteOffset ()))
                        end
                  in
                    loop 0
                  end
          in
            ByteBuf.toVector out
          end
    end

  fun decode (p : params) data =
    let
      val lim =
        case #maxOutput p of
          NONE => NONE
        | SOME m => SOME (IntInf.fromInt m)
    in
      decodeWithInf lim p data
    end

  val decompressWith = decodeWithInf
end
