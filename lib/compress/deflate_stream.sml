(* Constant-memory streaming RFC 1951 DEFLATE compression and decompression,
   plus opt-in PKWARE Enhanced Deflate (Deflate64, ZIP Method 9) decode.

   Implements: DEFLATE_STREAM *)
structure DeflateStream :> DEFLATE_STREAM =
struct
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  type inflate_options = {
    maxOutput : IntInf.int option,
    deflate64 : bool
  }

  val defaultInflateOptions : inflate_options = {
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
    deflate64 = false
  }

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun tableErrToMsg DeflateHuff.Oversubscribed = "oversubscribed Huffman tree"
    | tableErrToMsg DeflateHuff.Incomplete = "incomplete Huffman tree"
    | tableErrToMsg DeflateHuff.EmptyTree = "empty Huffman tree"
    | tableErrToMsg DeflateHuff.InvalidLength = "invalid Huffman code length"

  val distBase64 : int vector = Vector.fromList [
    1, 2, 3, 4, 5, 7, 9, 13,
    17, 25, 33, 49, 65, 97, 129, 193,
    257, 385, 513, 769, 1025, 1537, 2049, 3073,
    4097, 6145, 8193, 12289, 16385, 24577, 32769, 49153
  ]

  val distExtra64 : int vector = Vector.fromList [
    0, 0, 0, 0, 1, 1, 2, 2,
    3, 3, 4, 4, 5, 5, 6, 6,
    7, 7, 8, 8, 9, 9, 10, 10,
    11, 11, 12, 12, 13, 13, 14, 14
  ]

  (* ---- Streaming Inflater ---- *)

  datatype inf_state =
      StBlockHeader
    | StStoredLen of bool
    | StStoredData of {bfinal : bool, rem : int}
    | StDynCounts of bool
    | StDynClLens of {bfinal : bool, numLit : int, numDist : int, numCl : int, idx : int, clLens : int array}
    | StDynTreeLens of {
        bfinal : bool, numLit : int, numDist : int,
        clTab : DeflateHuff.decode_table, total : int, idx : int,
        allLens : int array, pendingRle : int option
      }
    | StHuffSym of {bfinal : bool, litTab : DeflateHuff.decode_table, distTab : DeflateHuff.decode_table}
    | StHuffLenExtra of {
        bfinal : bool, litTab : DeflateHuff.decode_table, distTab : DeflateHuff.decode_table,
        baseLen : int, extraBits : int
      }
    | StHuffDistSym of {
        bfinal : bool, litTab : DeflateHuff.decode_table, distTab : DeflateHuff.decode_table,
        matchLen : int
      }
    | StHuffDistExtra of {
        bfinal : bool, litTab : DeflateHuff.decode_table, distTab : DeflateHuff.decode_table,
        matchLen : int, baseDist : int, extraBits : int
      }
    | StFinished
    | StFailed of {code : string, message : string, byteOffset : int}

  type inflater = {
    maxOutput : IntInf.int option,
    deflate64 : bool,
    winSize : int,
    winMask : Word.word,
    win : Word8Array.array,
    winPos : int ref,
    winFilled : int ref,
    outBuf : Word8Array.array,
    bitBuf : Word64.word ref,
    bitCount : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    state : inf_state ref
  }

  val outBufCap = 32768

  fun newInflater ({maxOutput, deflate64} : inflate_options) : inflater =
    let
      val () =
        case maxOutput of
          SOME m =>
            if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()
      val winSize = if deflate64 then 65536 else 32768
      val winMask = Word.fromInt (winSize - 1)
    in
      {maxOutput = maxOutput,
       deflate64 = deflate64,
       winSize = winSize,
       winMask = winMask,
       win = Word8Array.array (winSize, 0w0),
       winPos = ref 0,
       winFilled = ref 0,
       outBuf = Word8Array.array (outBufCap, 0w0),
       bitBuf = ref 0w0,
       bitCount = ref 0,
       totalIn = ref 0,
       totalOut = ref 0,
       state = ref StBlockHeader}
    end

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf),
     totalOut = !(#totalOut inf),
     finished = (case !(#state inf) of StFinished => true | _ => false)}

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit)
      : {consumed : int, finished : bool} =
    let
      val (srcVec, baseOff, sliceLen) = Word8VectorSlice.base sl
      val stopOff = baseOff + sliceLen
      val pos = ref baseOff
      val outLen = ref 0
      val win = #win inf
      val winSize = #winSize inf
      val winMask = #winMask inf
      val winPos = #winPos inf
      val winFilled = #winFilled inf
      val outBuf = #outBuf inf
      val bitBuf = #bitBuf inf
      val bitCount = #bitCount inf
      val totalIn = #totalIn inf
      val totalOut = #totalOut inf
      val state = #state inf
      val maxOutput = #maxOutput inf
      val deflate64 = #deflate64 inf

      fun curByteOffset () =
        let
          val raw = IntInf.- (!totalIn, IntInf.fromInt (!bitCount div 8))
          val maxIntInf =
            case Int.maxInt of
              SOME m => IntInf.fromInt m
            | NONE => IntInf.fromInt 2147483647
        in
          if IntInf.< (raw, 0) then 0
          else if IntInf.> (raw, maxIntInf) then IntInf.toInt maxIntInf
          else IntInf.toInt raw
        end

      fun flushOut () =
        let val n = !outLen
        in
          if n > 0 then
            let
              val vec = Word8ArraySlice.vector (Word8ArraySlice.slice (outBuf, 0, SOME n))
            in
              outLen := 0;
              emit (Word8VectorSlice.full vec)
            end
          else ()
        end

      fun failInf (code, msg) =
        let
          val off = curByteOffset ()
        in
          state := StFailed {code = code, message = msg, byteOffset = off};
          fail (code, msg, off)
        end

      fun checkOutLimit addBytes =
        case maxOutput of
          NONE => ()
        | SOME lim =>
            if IntInf.> (IntInf.+ (!totalOut, IntInf.fromInt addBytes), lim) then
              failInf ("OUTPUT-LIMIT", "decompressed output exceeds maxOutput limit")
            else ()

      fun emitByte (b : Word8.word) =
        let
          val () = checkOutLimit 1
          val wp = !winPos
          val ol = !outLen
        in
          Word8Array.update (win, wp, b);
          winPos := Word.toInt (Word.andb (Word.fromInt (wp + 1), winMask));
          if !winFilled < winSize then winFilled := !winFilled + 1 else ();
          Word8Array.update (outBuf, ol, b);
          outLen := ol + 1;
          totalOut := IntInf.+ (!totalOut, 1);
          if !outLen >= outBufCap then flushOut () else ()
        end

      fun emitCopy (matchLen, dist) =
        if dist <= 0 orelse dist > !winFilled then
          failInf ("INVALID-DIST", "back-reference distance exceeds output")
        else
          let
            val () = checkOutLimit matchLen
            fun go (0, wp, srcIdx) =
                  (winPos := wp;
                   let val nf = !winFilled + matchLen
                   in winFilled := (if nf > winSize then winSize else nf) end;
                   totalOut := IntInf.+ (!totalOut, IntInf.fromInt matchLen))
              | go (k, wp, srcIdx) =
                  let
                    val b = Word8Array.sub (win, srcIdx)
                    val ol = !outLen
                  in
                    Word8Array.update (win, wp, b);
                    Word8Array.update (outBuf, ol, b);
                    outLen := ol + 1;
                    if !outLen >= outBufCap then flushOut () else ();
                    go (k - 1,
                        Word.toInt (Word.andb (Word.fromInt (wp + 1), winMask)),
                        Word.toInt (Word.andb (Word.fromInt (srcIdx + 1), winMask)))
                  end
            val wp0 = !winPos
            val src0 = Word.toInt (Word.andb (Word.fromInt (wp0 + winSize - dist), winMask))
          in
            go (matchLen, wp0, src0)
          end

      fun ensureBits n =
        if !bitCount >= n orelse !pos >= stopOff then ()
        else
          let
            val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (srcVec, !pos)))
          in
            bitBuf := Word64.orb (!bitBuf, Word64.<< (b, Word.fromInt (!bitCount)));
            bitCount := !bitCount + 8;
            pos := !pos + 1;
            totalIn := IntInf.+ (!totalIn, 1);
            ensureBits n
          end

      fun takeBits n =
        let
          val mask = Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1)
          val v = Word64.toInt (Word64.andb (!bitBuf, mask))
        in
          bitBuf := Word64.>> (!bitBuf, Word.fromInt n);
          bitCount := !bitCount - n;
          v
        end

      fun alignDropSubByte () =
        let val drop = !bitCount mod 8
        in
          if drop > 0 then
            (bitBuf := Word64.>> (!bitBuf, Word.fromInt drop);
             bitCount := !bitCount - drop)
          else ()
        end

      fun returnUnusedBytesToSlice () =
        let
          val () = alignDropSubByte ()
          val whole = !bitCount div 8
        in
          if whole > 0 then
            (bitBuf := 0w0;
             bitCount := 0;
             pos := !pos - whole;
             totalIn := IntInf.- (!totalIn, IntInf.fromInt whole))
          else ()
        end

      (* Decode one Huffman symbol without consuming bits if more input is needed.
         Returns SOME sym if decoded, or NONE if waiting for more input. *)
      fun tryDecodeSym ({primary, sub, empty} : DeflateHuff.decode_table) : int option =
        if empty then
          failInf ("INVALID-HUFFMAN", "symbol decoded from empty Huffman tree")
        else
          let
            val () = ensureBits 9
          in
            if !bitCount = 0 then NONE
            else
              let
                val idx = Word64.toInt (Word64.andb (!bitBuf, 0w511))
                val entry = Vector.sub (primary, idx)
              in
                if entry > 0 then
                  let val len = entry mod 16
                  in
                    if len > !bitCount then NONE
                    else
                      (bitBuf := Word64.>> (!bitBuf, Word.fromInt len);
                       bitCount := !bitCount - len;
                       SOME (entry div 16))
                  end
                else if entry = 0 then
                  if !bitCount < 9 then NONE
                  else failInf ("INVALID-HUFFMAN", "invalid Huffman code")
                else
                  let
                    val raw = ~(entry + 1)
                    val subBits = raw mod 16
                    val subOff = raw div 16
                    val () = ensureBits (9 + subBits)
                  in
                    if !bitCount <= 9 then NONE
                    else
                      let
                        val subMask = Word64.- (Word64.<< (0w1, Word.fromInt subBits), 0w1)
                        val subIdx = Word64.toInt (Word64.andb (Word64.>> (!bitBuf, 0w9), subMask))
                        val subEntry = Vector.sub (sub, subOff + subIdx)
                      in
                        if subEntry = 0 then
                          if !bitCount < 9 + subBits then NONE
                          else failInf ("INVALID-HUFFMAN", "invalid long Huffman code")
                        else
                          let val len = subEntry mod 16
                          in
                            if len > !bitCount then NONE
                            else
                              (bitBuf := Word64.>> (!bitBuf, Word.fromInt len);
                               bitCount := !bitCount - len;
                               SOME (subEntry div 16))
                          end
                      end
                  end
              end
          end

      fun step () =
        case !state of
          StFailed {code, message, byteOffset} => fail (code, message, byteOffset)
        | StFinished => ()
        | StBlockHeader =>
            let val () = ensureBits 3
            in
              if !bitCount < 3 then ()
              else
                let
                  val bfinal = (takeBits 1 = 1)
                  val btype = takeBits 2
                in
                  case btype of
                    0 =>
                      (alignDropSubByte ();
                       state := StStoredLen bfinal;
                       step ())
                  | 1 =>
                      (state := StHuffSym {
                         bfinal = bfinal,
                         litTab = DeflateHuff.fixedLitTable,
                         distTab = DeflateHuff.fixedDistTable
                       };
                       step ())
                  | 2 =>
                      (state := StDynCounts bfinal;
                       step ())
                  | _ => failInf ("INVALID-BTYPE", "reserved deflate block type 11")
                end
            end
        | StStoredLen bfinal =>
            let val () = ensureBits 32
            in
              if !bitCount < 32 then ()
              else
                let
                  val len = takeBits 16
                  val nlen = takeBits 16
                in
                  if len + nlen <> 65535 then
                    failInf ("BAD-NLEN", "stored block LEN/NLEN mismatch")
                  else if len = 0 then
                    (if bfinal then (returnUnusedBytesToSlice (); state := StFinished)
                     else (state := StBlockHeader; step ()))
                  else
                    (state := StStoredData {bfinal = bfinal, rem = len};
                     step ())
                end
            end
        | StStoredData {bfinal, rem} =>
            (* First drain any whole bytes sitting in bitBuf *)
            if rem > 0 andalso !bitCount >= 8 then
              let
                val b = Word8.fromInt (takeBits 8)
                val () = emitByte b
              in
                if rem = 1 then
                  if bfinal then (returnUnusedBytesToSlice (); state := StFinished)
                  else (state := StBlockHeader; step ())
                else
                  (state := StStoredData {bfinal = bfinal, rem = rem - 1};
                   step ())
              end
            else
              let
                val avail = stopOff - !pos
                val take = Int.min (rem, avail)
              in
                if take = 0 then ()
                else
                  let
                    val () = checkOutLimit take
                    fun copyLoop (0, p, wp) =
                          (pos := p;
                           winPos := wp;
                           let val nf = !winFilled + take
                           in winFilled := (if nf > winSize then winSize else nf) end;
                           totalIn := IntInf.+ (!totalIn, IntInf.fromInt take);
                           totalOut := IntInf.+ (!totalOut, IntInf.fromInt take))
                      | copyLoop (k, p, wp) =
                          let
                            val b = Word8Vector.sub (srcVec, p)
                            val ol = !outLen
                          in
                            Word8Array.update (win, wp, b);
                            Word8Array.update (outBuf, ol, b);
                            outLen := ol + 1;
                            if !outLen >= outBufCap then flushOut () else ();
                            copyLoop (k - 1, p + 1,
                                      Word.toInt (Word.andb (Word.fromInt (wp + 1), winMask)))
                          end
                    val () = copyLoop (take, !pos, !winPos)
                    val rem' = rem - take
                  in
                    if rem' = 0 then
                      if bfinal then (returnUnusedBytesToSlice (); state := StFinished)
                      else (state := StBlockHeader; step ())
                    else
                      (state := StStoredData {bfinal = bfinal, rem = rem'};
                       step ())
                  end
              end
        | StDynCounts bfinal =>
            let val () = ensureBits 14
            in
              if !bitCount < 14 then ()
              else
                let
                  val numLit = takeBits 5 + 257
                  val numDist = takeBits 5 + 1
                  val numCl = takeBits 4 + 4
                in
                  if numLit > 286 then
                    failInf ("INVALID-HUFFMAN", "HLIT exceeds 286")
                  else
                    (state := StDynClLens {
                       bfinal = bfinal, numLit = numLit, numDist = numDist,
                       numCl = numCl, idx = 0, clLens = Array.array (19, 0)
                     };
                     step ())
                end
            end
        | StDynClLens {bfinal, numLit, numDist, numCl, idx, clLens} =>
            if idx >= numCl then
              case DeflateHuff.buildDecodeTable {
                     lens = clLens, start = 0, count = 19, maxBits = 7,
                     allowEmpty = false, allowIncompleteSingle = false
                   } of
                DeflateHuff.Err e => failInf ("INVALID-HUFFMAN", "code-length tree: " ^ tableErrToMsg e)
              | DeflateHuff.Ok clTab =>
                  let val total = numLit + numDist
                  in
                    state := StDynTreeLens {
                      bfinal = bfinal, numLit = numLit, numDist = numDist,
                      clTab = clTab, total = total, idx = 0,
                      allLens = Array.array (total, 0), pendingRle = NONE
                    };
                    step ()
                  end
            else
              let val () = ensureBits 3
              in
                if !bitCount < 3 then ()
                else
                  (Array.update (clLens, Vector.sub (DeflateHuff.codeLenOrder, idx), takeBits 3);
                   state := StDynClLens {
                     bfinal = bfinal, numLit = numLit, numDist = numDist,
                     numCl = numCl, idx = idx + 1, clLens = clLens
                   };
                   step ())
              end
        | StDynTreeLens {bfinal, numLit, numDist, clTab, total, idx, allLens, pendingRle} =>
            if idx >= total then
              if Array.sub (allLens, 256) = 0 then
                failInf ("INVALID-HUFFMAN", "missing end-of-block symbol 256")
              else
                let
                  val litTab =
                    case DeflateHuff.buildDecodeTable {
                           lens = allLens, start = 0, count = numLit, maxBits = 15,
                           allowEmpty = false, allowIncompleteSingle = true
                         } of
                      DeflateHuff.Ok t => t
                    | DeflateHuff.Err e =>
                        failInf ("INVALID-HUFFMAN", "literal/length tree: " ^ tableErrToMsg e)
                  val distTab =
                    case DeflateHuff.buildDecodeTable {
                           lens = allLens, start = numLit, count = numDist, maxBits = 15,
                           allowEmpty = true, allowIncompleteSingle = true
                         } of
                      DeflateHuff.Ok t => t
                    | DeflateHuff.Err e =>
                        failInf ("INVALID-HUFFMAN", "distance tree: " ^ tableErrToMsg e)
                in
                  state := StHuffSym {bfinal = bfinal, litTab = litTab, distTab = distTab};
                  step ()
                end
            else
              (case pendingRle of
                 SOME 16 =>
                   let val () = ensureBits 2
                   in
                     if !bitCount < 2 then ()
                     else
                       let
                         val rep = takeBits 2 + 3
                         val prev = Array.sub (allLens, idx - 1)
                       in
                         if idx + rep > total then
                           failInf ("INVALID-HUFFMAN", "code-length repeat exceeds alphabet")
                         else
                           let
                             fun fill k =
                               if k >= rep then ()
                               else (Array.update (allLens, idx + k, prev); fill (k + 1))
                           in
                             fill 0;
                             state := StDynTreeLens {
                               bfinal = bfinal, numLit = numLit, numDist = numDist,
                               clTab = clTab, total = total, idx = idx + rep,
                               allLens = allLens, pendingRle = NONE
                             };
                             step ()
                           end
                       end
                   end
               | SOME 17 =>
                   let val () = ensureBits 3
                   in
                     if !bitCount < 3 then ()
                     else
                       let val rep = takeBits 3 + 3
                       in
                         if idx + rep > total then
                           failInf ("INVALID-HUFFMAN", "zero repeat 17 exceeds alphabet")
                         else
                           (state := StDynTreeLens {
                              bfinal = bfinal, numLit = numLit, numDist = numDist,
                              clTab = clTab, total = total, idx = idx + rep,
                              allLens = allLens, pendingRle = NONE
                            };
                            step ())
                       end
                   end
               | SOME 18 =>
                   let val () = ensureBits 7
                   in
                     if !bitCount < 7 then ()
                     else
                       let val rep = takeBits 7 + 11
                       in
                         if idx + rep > total then
                           failInf ("INVALID-HUFFMAN", "zero repeat 18 exceeds alphabet")
                         else
                           (state := StDynTreeLens {
                              bfinal = bfinal, numLit = numLit, numDist = numDist,
                              clTab = clTab, total = total, idx = idx + rep,
                              allLens = allLens, pendingRle = NONE
                            };
                            step ())
                       end
                   end
               | SOME _ => failInf ("INVALID-HUFFMAN", "invalid code-length symbol")
               | NONE =>
                   (case tryDecodeSym clTab of
                      NONE => ()
                    | SOME sym =>
                        if sym <= 15 then
                          (Array.update (allLens, idx, sym);
                           state := StDynTreeLens {
                             bfinal = bfinal, numLit = numLit, numDist = numDist,
                             clTab = clTab, total = total, idx = idx + 1,
                             allLens = allLens, pendingRle = NONE
                           };
                           step ())
                        else if sym = 16 then
                          if idx = 0 then
                            failInf ("INVALID-HUFFMAN", "repeat code 16 with no previous length")
                          else
                            (state := StDynTreeLens {
                               bfinal = bfinal, numLit = numLit, numDist = numDist,
                               clTab = clTab, total = total, idx = idx,
                               allLens = allLens, pendingRle = SOME 16
                             };
                             step ())
                        else if sym = 17 orelse sym = 18 then
                          (state := StDynTreeLens {
                             bfinal = bfinal, numLit = numLit, numDist = numDist,
                             clTab = clTab, total = total, idx = idx,
                             allLens = allLens, pendingRle = SOME sym
                           };
                           step ())
                        else
                          failInf ("INVALID-HUFFMAN", "invalid code-length symbol")))
        | StHuffSym {bfinal, litTab, distTab} =>
            (case tryDecodeSym litTab of
               NONE => ()
             | SOME sym =>
                 if sym < 256 then
                   (emitByte (Word8.fromInt sym);
                    step ())
                 else if sym = 256 then
                   if bfinal then
                     (returnUnusedBytesToSlice ();
                      state := StFinished)
                   else
                     (state := StBlockHeader;
                      step ())
                 else if sym <= 285 then
                   let
                     val (baseL, extraL) =
                       if sym = 285 andalso deflate64 then (3, 16)
                       else
                         let val li = sym - 257
                         in (Vector.sub (DeflateHuff.lenBase, li),
                             Vector.sub (DeflateHuff.lenExtra, li)) end
                   in
                     if extraL = 0 then
                       (state := StHuffDistSym {
                          bfinal = bfinal, litTab = litTab, distTab = distTab,
                          matchLen = baseL
                        };
                        step ())
                     else
                       (state := StHuffLenExtra {
                          bfinal = bfinal, litTab = litTab, distTab = distTab,
                          baseLen = baseL, extraBits = extraL
                        };
                        step ())
                   end
                 else
                   failInf ("INVALID-LEN", "invalid length symbol"))
        | StHuffLenExtra {bfinal, litTab, distTab, baseLen, extraBits} =>
            let val () = ensureBits extraBits
            in
              if !bitCount < extraBits then ()
              else
                let val ml = baseLen + takeBits extraBits
                in
                  state := StHuffDistSym {
                    bfinal = bfinal, litTab = litTab, distTab = distTab,
                    matchLen = ml
                  };
                  step ()
                end
            end
        | StHuffDistSym {bfinal, litTab, distTab, matchLen} =>
            (case tryDecodeSym distTab of
               NONE => ()
             | SOME dsym =>
                 let
                   val maxDsym = if deflate64 then 31 else 29
                 in
                   if dsym > maxDsym then
                     failInf ("INVALID-DIST", "invalid distance symbol")
                   else
                     let
                       val baseD = Vector.sub (distBase64, dsym)
                       val extraD = Vector.sub (distExtra64, dsym)
                     in
                       if extraD = 0 then
                         (emitCopy (matchLen, baseD);
                          state := StHuffSym {bfinal = bfinal, litTab = litTab, distTab = distTab};
                          step ())
                       else
                         (state := StHuffDistExtra {
                            bfinal = bfinal, litTab = litTab, distTab = distTab,
                            matchLen = matchLen, baseDist = baseD, extraBits = extraD
                          };
                          step ())
                     end
                 end)
        | StHuffDistExtra {bfinal, litTab, distTab, matchLen, baseDist, extraBits} =>
            let val () = ensureBits extraBits
            in
              if !bitCount < extraBits then ()
              else
                let val d = baseDist + takeBits extraBits
                in
                  emitCopy (matchLen, d);
                  state := StHuffSym {bfinal = bfinal, litTab = litTab, distTab = distTab};
                  step ()
                end
            end

      val () = step ()
      val () = flushOut ()
      val finished = (case !state of StFinished => true | _ => false)
    in
      {consumed = !pos - baseOff, finished = finished}
    end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    let
      val chunks = ref ([] : Word8Vector.vector list)
      fun emit s =
        if Word8VectorSlice.length s > 0 then
          chunks := Word8VectorSlice.vector s :: !chunks
        else ()
      val {consumed, finished} = inflateInto (inf, sl, emit)
      val out =
        case !chunks of
          [] => Word8Vector.fromList []
        | [only] => only
        | xs => Word8Vector.concat (List.rev xs)
    in
      {out = out, consumed = consumed, finished = finished}
    end

  fun finishInflate (inf : inflater) : unit =
    case !(#state inf) of
      StFinished => ()
    | StFailed {code, message, byteOffset} => fail (code, message, byteOffset)
    | _ =>
        let
          val raw = !(#totalIn inf)
          val off =
            case Int.maxInt of
              SOME m => if IntInf.> (raw, IntInf.fromInt m) then m else IntInf.toInt raw
            | NONE => IntInf.toInt raw
        in
          fail ("TRUNCATED", "unexpected end of deflate stream", off)
        end

  fun decompressDeflate64Slice (maxOut : IntInf.int option) (sl : Word8VectorSlice.slice) =
    let
      val inf = newInflater {maxOutput = maxOut, deflate64 = true}
      val {out, consumed, finished} = inflateChunk (inf, sl)
      val () = if finished then () else finishInflate inf
    in
      {data = out, consumed = consumed}
    end

  (* ---- Streaming Deflater ---- *)

  type deflater = {
    level : Deflate.level,
    win : Word8Array.array,
    winLen : int ref,
    blockStart : int ref,
    head : int array,
    prev : int array,
    bitBuf : Word32.word ref,
    bitCount : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  val defWinSize = 32768
  val defBufCap = 65536
  val defHashSize = 32768

  fun newDeflater (level : Deflate.level) : deflater =
    {level = level,
     win = Word8Array.array (defBufCap, 0w0),
     winLen = ref 0,
     blockStart = ref 0,
     head = Array.array (defHashSize, ~1),
     prev = Array.array (defWinSize, ~1),
     bitBuf = ref 0w0,
     bitCount = ref 0,
     totalIn = ref 0,
     totalOut = ref 0,
     finished = ref false}

  fun deflaterStats (d : deflater) : stats =
    {totalIn = !(#totalIn d),
     totalOut = !(#totalOut d),
     finished = !(#finished d)}

  fun emitDeflateBlock (d : deflater, out : ByteBuf.t, rawEnd : int, isFinal : bool) : unit =
    let
      val win = #win d
      val rawStart = !(#blockStart d)
      val rawLen = rawEnd - rawStart
      val bitBuf = #bitBuf d
      val bitCount = #bitCount d

      fun flushBits () =
        if !bitCount >= 8 then
          (ByteBuf.pushByte (out, Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
           bitBuf := Word32.>> (!bitBuf, 0w8);
           bitCount := !bitCount - 8;
           flushBits ())
        else ()

      fun writeBits (v, n) =
        if n <= 0 then ()
        else
          (bitBuf := Word32.orb (!bitBuf, Word32.<< (Word32.fromInt v, Word.fromInt (!bitCount)));
           bitCount := !bitCount + n;
           flushBits ())

      fun alignByte () =
        if !bitCount > 0 then
          (ByteBuf.pushByte (out, Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
           bitBuf := 0w0;
           bitCount := 0)
        else ()

      fun emitStoredRange (off, len, fin) =
        let
          val nlen = 65535 - len
        in
          writeBits (if fin then 1 else 0, 1);
          writeBits (0, 2);
          alignByte ();
          ByteBuf.pushU16LE (out, len);
          ByteBuf.pushU16LE (out, nlen);
          if len > 0 then
            let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (win, off, SOME len))
            in ByteBuf.pushBytes (out, v) end
          else ()
        end

      fun emitStoredAll () =
        if rawLen = 0 then emitStoredRange (rawStart, 0, isFinal)
        else
          let
            fun go off =
              let
                val rem = rawEnd - off
                val take = Int.min (65535, rem)
                val last = (off + take >= rawEnd)
              in
                emitStoredRange (off, take, isFinal andalso last);
                if last then () else go (off + take)
              end
          in
            go rawStart
          end
    in
      case #level d of
        Deflate.Store => emitStoredAll ()
      | lvl =>
          if rawLen = 0 then
            (writeBits (if isFinal then 1 else 0, 1);
             writeBits (1, 2);
             writeBits (Vector.sub (DeflateHuff.fixedLitCodes, 256),
                        Vector.sub (DeflateHuff.fixedLitLens, 256)))
          else
            let
              val (maxChain, goodLen, useLazy) =
                case lvl of
                  Deflate.Fast => (8, 32, false)
                | Deflate.Default => (64, 128, false)
                | Deflate.Best => (256, 258, true)
                | Deflate.Store => (0, 0, false)
              val head = #head d
              val prev = #prev d
              val tokLen = Array.array (rawLen + 1, 0)
              val tokVal = Array.array (rawLen + 1, 0)
              val tokCount = ref 0
              val litFreq = Array.array (286, 0)
              val distFreq = Array.array (30, 0)

              fun byteAt i = Word8.toInt (Word8Array.sub (win, i))

              fun hash3 i =
                let
                  val w0 = Word.fromInt (byteAt i)
                  val w1 = Word.fromInt (byteAt (i + 1))
                  val w2 = Word.fromInt (byteAt (i + 2))
                  val h = Word.xorb (Word.xorb (Word.<< (w0, 0w10), Word.<< (w1, 0w5)), w2)
                in
                  Word.toInt (Word.andb (h, 0w32767))
                end

              fun insertPos p =
                if p + 2 >= rawEnd then ()
                else
                  let
                    val h = hash3 p
                    val slot = p mod defWinSize
                    val old = Array.sub (head, h)
                  in
                    Array.update (prev, slot, old);
                    Array.update (head, h, p)
                  end

              fun findMatch p =
                if p + 2 >= rawEnd then (0, 0)
                else
                  let
                    val h = hash3 p
                    val maxLen = Int.min (258, rawEnd - p)
                    val b0 = Word8Array.sub (win, p)
                    val b1 = Word8Array.sub (win, p + 1)
                    val b2 = Word8Array.sub (win, p + 2)
                    fun measure (c, k) =
                      if k >= maxLen then maxLen
                      else if Word8Array.sub (win, c + k) = Word8Array.sub (win, p + k) then
                        measure (c, k + 1)
                      else k
                    fun walk (cand, steps, bestLen, bestDist) =
                      if cand < 0 orelse steps >= maxChain orelse p - cand > defWinSize then
                        (bestLen, bestDist)
                      else
                        let
                          val nextCand = Array.sub (prev, cand mod defWinSize)
                          val (bl', bd') =
                            if bestLen >= 3 andalso
                               Word8Array.sub (win, cand + bestLen) <> Word8Array.sub (win, p + bestLen) then
                              (bestLen, bestDist)
                            else if Word8Array.sub (win, cand) = b0 andalso
                                    Word8Array.sub (win, cand + 1) = b1 andalso
                                    Word8Array.sub (win, cand + 2) = b2 then
                              let val ml = measure (cand, 3)
                              in if ml > bestLen then (ml, p - cand) else (bestLen, bestDist) end
                            else
                              (bestLen, bestDist)
                        in
                          if bl' >= maxLen orelse bl' >= goodLen orelse nextCand >= cand then
                            (bl', bd')
                          else
                            walk (nextCand, steps + 1, bl', bd')
                        end
                  in
                    walk (Array.sub (head, h), 0, 0, 0)
                  end

              fun pushLit b =
                let val idx = !tokCount
                in
                  Array.update (tokLen, idx, 0);
                  Array.update (tokVal, idx, b);
                  tokCount := idx + 1;
                  Array.update (litFreq, b, Array.sub (litFreq, b) + 1)
                end

              fun pushMatch (ml, dist) =
                let
                  val idx = !tokCount
                  val lsym = Vector.sub (DeflateHuff.lenToSym, ml)
                  val dsym = DeflateHuff.distToSym dist
                in
                  Array.update (tokLen, idx, ml);
                  Array.update (tokVal, idx, dist);
                  tokCount := idx + 1;
                  Array.update (litFreq, lsym, Array.sub (litFreq, lsym) + 1);
                  Array.update (distFreq, dsym, Array.sub (distFreq, dsym) + 1)
                end

              fun insertSpan (p, n) =
                let
                  fun go k = if k >= n then () else (insertPos (p + k); go (k + 1))
                in
                  go 0
                end

              fun scan p =
                if p >= rawEnd then ()
                else
                  let
                    val (ml, dist) = findMatch p
                    val () = insertPos p
                  in
                    if ml >= 3 then
                      if useLazy andalso ml < goodLen andalso p + 1 < rawEnd then
                        let val (ml2, _) = findMatch (p + 1)
                        in
                          if ml2 > ml + 1 then
                            (pushLit (byteAt p); scan (p + 1))
                          else
                            (pushMatch (ml, dist);
                             insertSpan (p + 1, ml - 1);
                             scan (p + ml))
                        end
                      else
                        (pushMatch (ml, dist);
                         insertSpan (p + 1, ml - 1);
                         scan (p + ml))
                    else
                      (pushLit (byteAt p); scan (p + 1))
                  end

              val () = scan rawStart
              val () = Array.update (litFreq, 256, 1)

              fun emitTokens (litLensFn, litCodesFn, distLensFn, distCodesFn) =
                let
                  val cnt = !tokCount
                  fun go i =
                    if i >= cnt then ()
                    else
                      let
                        val tl = Array.sub (tokLen, i)
                        val tv = Array.sub (tokVal, i)
                      in
                        if tl = 0 then
                          writeBits (litCodesFn tv, litLensFn tv)
                        else
                          let
                            val lsym = Vector.sub (DeflateHuff.lenToSym, tl)
                            val li = lsym - 257
                            val lextra = Vector.sub (DeflateHuff.lenExtra, li)
                            val lbase = Vector.sub (DeflateHuff.lenBase, li)
                            val dsym = DeflateHuff.distToSym tv
                            val dextra = Vector.sub (DeflateHuff.distExtra, dsym)
                            val dbase = Vector.sub (DeflateHuff.distBase, dsym)
                          in
                            writeBits (litCodesFn lsym, litLensFn lsym);
                            if lextra > 0 then writeBits (tl - lbase, lextra) else ();
                            writeBits (distCodesFn dsym, distLensFn dsym);
                            if dextra > 0 then writeBits (tv - dbase, dextra) else ()
                          end;
                        go (i + 1)
                      end
                  val () = go 0
                in
                  writeBits (litCodesFn 256, litLensFn 256)
                end

              val padBits = (8 - ((!bitCount + 3) mod 8)) mod 8
              val storedBits =
                if rawLen <= 65535 then 3 + padBits + 32 + 8 * rawLen
                else 1000000000

              fun sumExtra () =
                let
                  fun sl (i, a) =
                    if i >= 29 then a
                    else sl (i + 1, a + Array.sub (litFreq, 257 + i) * Vector.sub (DeflateHuff.lenExtra, i))
                  fun sd (i, a) =
                    if i >= 30 then a
                    else sd (i + 1, a + Array.sub (distFreq, i) * Vector.sub (DeflateHuff.distExtra, i))
                in
                  sl (0, 0) + sd (0, 0)
                end
              val extraTotal = sumExtra ()

              fun payloadBits (llFn, dlFn) =
                let
                  fun sl (i, a) =
                    if i >= 286 then a
                    else let val f = Array.sub (litFreq, i)
                         in sl (i + 1, if f > 0 then a + f * llFn i else a) end
                  fun sd (i, a) =
                    if i >= 30 then a
                    else let val f = Array.sub (distFreq, i)
                         in sd (i + 1, if f > 0 then a + f * dlFn i else a) end
                in
                  sl (0, 0) + sd (0, 0) + extraTotal
                end

              val fixedBits =
                3 + payloadBits (fn i => Vector.sub (DeflateHuff.fixedLitLens, i), fn _ => 5)

              val litLens = DeflateHuff.buildCodeLengths (litFreq, 15)
              val distLens = DeflateHuff.buildCodeLengths (distFreq, 15)

              fun trimLen (arr, minKeep, i) =
                if i < minKeep then minKeep
                else if Array.sub (arr, i) > 0 then i + 1
                else trimLen (arr, minKeep, i - 1)

              val numLit = trimLen (litLens, 257, 285)
              val numDist = trimLen (distLens, 1, 29)
              val totalCodes = numLit + numDist
              val combined = Array.tabulate (totalCodes, fn i =>
                if i < numLit then Array.sub (litLens, i) else Array.sub (distLens, i - numLit))

              val rleSym = Array.array (totalCodes, 0)
              val rleExt = Array.array (totalCodes, 0)
              val rleExtBits = Array.array (totalCodes, 0)
              val rleCount = ref 0
              val clFreq = Array.array (19, 0)
              val rleExtraSum = ref 0

              fun addRle (sym, ext, ebits) =
                let val idx = !rleCount
                in
                  Array.update (rleSym, idx, sym);
                  Array.update (rleExt, idx, ext);
                  Array.update (rleExtBits, idx, ebits);
                  rleCount := idx + 1;
                  Array.update (clFreq, sym, Array.sub (clFreq, sym) + 1);
                  rleExtraSum := !rleExtraSum + ebits
                end

              fun encodeRle i =
                if i >= totalCodes then ()
                else
                  let
                    val v = Array.sub (combined, i)
                    fun runLen j =
                      if j < totalCodes andalso Array.sub (combined, j) = v then runLen (j + 1)
                      else j - i
                    val r = runLen (i + 1)
                  in
                    if v = 0 then
                      let
                        fun ez rem =
                          if rem >= 11 then
                            let val take = Int.min (138, rem)
                            in addRle (18, take - 11, 7); ez (rem - take) end
                          else if rem >= 3 then addRle (17, rem - 3, 3)
                          else if rem > 0 then (addRle (0, 0, 0); ez (rem - 1))
                          else ()
                      in ez r end
                    else
                      let
                        val () = addRle (v, 0, 0)
                        fun enz rem =
                          if rem >= 3 then
                            let val take = Int.min (6, rem)
                            in addRle (16, take - 3, 2); enz (rem - take) end
                          else if rem > 0 then (addRle (v, 0, 0); enz (rem - 1))
                          else ()
                      in enz (r - 1) end;
                    encodeRle (i + r)
                  end
              val () = encodeRle 0

              val clLens = DeflateHuff.buildCodeLengths (clFreq, 7)
              fun countActiveCl (i, acc) =
                if i >= 19 then acc
                else countActiveCl (i + 1, if Array.sub (clLens, i) > 0 then acc + 1 else acc)
              val () =
                if countActiveCl (0, 0) = 1 then
                  let
                    val other = if Array.sub (clLens, 0) = 0 then 0 else 1
                  in
                    Array.update (clLens, other, 1)
                  end
                else ()

              fun trimCl i =
                if i < 4 then 4
                else if Array.sub (clLens, Vector.sub (DeflateHuff.codeLenOrder, i)) > 0 then i + 1
                else trimCl (i - 1)
              val numCl = trimCl 18

              fun clPayloadBits (i, acc) =
                if i >= 19 then acc
                else clPayloadBits (i + 1, acc + Array.sub (clFreq, i) * Array.sub (clLens, i))

              val dynBits =
                3 + 14 + 3 * numCl + clPayloadBits (0, 0) + !rleExtraSum +
                payloadBits (fn i => Array.sub (litLens, i), fn i => Array.sub (distLens, i))

              val finalBit = if isFinal then 1 else 0
            in
              if storedBits <= fixedBits andalso storedBits <= dynBits then
                emitStoredAll ()
              else if fixedBits <= dynBits then
                (writeBits (finalBit, 1);
                 writeBits (1, 2);
                 emitTokens (
                   fn i => Vector.sub (DeflateHuff.fixedLitLens, i),
                   fn i => Vector.sub (DeflateHuff.fixedLitCodes, i),
                   fn _ => 5,
                   fn i => Vector.sub (DeflateHuff.fixedDistCodes, i)))
              else
                let
                  val clCodes = DeflateHuff.buildEncodeCodes (clLens, 7)
                  val litCodes = DeflateHuff.buildEncodeCodes (litLens, 15)
                  val distCodes = DeflateHuff.buildEncodeCodes (distLens, 15)
                  fun emitClHdr i =
                    if i >= numCl then ()
                    else
                      (writeBits (Array.sub (clLens, Vector.sub (DeflateHuff.codeLenOrder, i)), 3);
                       emitClHdr (i + 1))
                  fun emitRle i =
                    if i >= !rleCount then ()
                    else
                      let
                        val sym = Array.sub (rleSym, i)
                        val eb = Array.sub (rleExtBits, i)
                      in
                        writeBits (Array.sub (clCodes, sym), Array.sub (clLens, sym));
                        if eb > 0 then writeBits (Array.sub (rleExt, i), eb) else ();
                        emitRle (i + 1)
                      end
                in
                  writeBits (finalBit, 1);
                  writeBits (2, 2);
                  writeBits (numLit - 257, 5);
                  writeBits (numDist - 1, 5);
                  writeBits (numCl - 4, 4);
                  emitClHdr 0;
                  emitRle 0;
                  emitTokens (
                    fn i => Array.sub (litLens, i),
                    fn i => Array.sub (litCodes, i),
                    fn i => Array.sub (distLens, i),
                    fn i => Array.sub (distCodes, i))
                end
            end
    end

  fun slideWindow (d : deflater) : unit =
    let
      val win = #win d
      val wl = !(#winLen d)
      val head = #head d
      val prev = #prev d
    in
      if wl >= defBufCap then
        let
          fun cp i =
            if i >= defWinSize then ()
            else (Word8Array.update (win, i, Word8Array.sub (win, i + defWinSize)); cp (i + 1))
          val () = cp 0
          fun shiftArr (arr, n, i) =
            if i >= n then ()
            else
              let val v = Array.sub (arr, i)
              in
                Array.update (arr, i, if v >= defWinSize then v - defWinSize else ~1);
                shiftArr (arr, n, i + 1)
              end
          val () = shiftArr (head, defHashSize, 0)
          val () = shiftArr (prev, defWinSize, 0)
        in
          #winLen d := wl - defWinSize;
          #blockStart d := !(#blockStart d) - defWinSize
        end
      else ()
    end

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished d) then
      fail ("DEFLATE-FINISHED", "deflateChunk called after finishDeflate", 0)
    else
      let
        val (srcVec, baseOff, sliceLen) = Word8VectorSlice.base sl
        val out = ByteBuf.new (Int.max (64, sliceLen div 2 + 32))
        val win = #win d
        val () = #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt sliceLen)

        fun feed off =
          if off >= baseOff + sliceLen then ()
          else
            let
              val wl = !(#winLen d)
              val room = defBufCap - wl
              val rem = (baseOff + sliceLen) - off
              val blockLim =
                case #level d of
                  Deflate.Store => 65535
                | _ => 32768
              val blockRem = Int.max (1, blockLim - (wl - !(#blockStart d)))
              val take = Int.min (Int.min (room, rem), blockRem)
              fun cp k =
                if k >= take then ()
                else
                  (Word8Array.update (win, wl + k, Word8Vector.sub (srcVec, off + k));
                   cp (k + 1))
              val () = cp 0
              val wl' = wl + take
              val () = #winLen d := wl'
              val () =
                if wl' - !(#blockStart d) >= blockLim then
                  (emitDeflateBlock (d, out, wl', false);
                   #blockStart d := wl';
                   if wl' >= defBufCap then slideWindow d else ())
                else if wl' >= defBufCap then
                  (emitDeflateBlock (d, out, wl', false);
                   #blockStart d := wl';
                   slideWindow d)
                else ()
            in
              feed (off + take)
            end

        val () = feed baseOff
        val vec = ByteBuf.toVector out
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length vec))
      in
        vec
      end

  fun flushDeflate (d : deflater) : Word8Vector.vector =
    if !(#finished d) then
      fail ("DEFLATE-FINISHED", "flushDeflate called after finishDeflate", 0)
    else
      let
        val out = ByteBuf.new 256
        val wl = !(#winLen d)
        val bs = !(#blockStart d)
        val () =
          if wl > bs then
            (emitDeflateBlock (d, out, wl, false);
             #blockStart d := wl;
             if wl >= defBufCap then slideWindow d else ())
          else ()
        (* Emit a 0-length non-final stored block to byte-align (Z_SYNC_FLUSH) *)
        val bitBuf = #bitBuf d
        val bitCount = #bitCount d
        fun flushBits () =
          if !bitCount >= 8 then
            (ByteBuf.pushByte (out, Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
             bitBuf := Word32.>> (!bitBuf, 0w8);
             bitCount := !bitCount - 8;
             flushBits ())
          else ()
        val () =
          (bitBuf := Word32.orb (!bitBuf, Word32.<< (0w0, Word.fromInt (!bitCount)));
           bitCount := !bitCount + 3;
           flushBits ();
           if !bitCount > 0 then
             (ByteBuf.pushByte (out, Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
              bitBuf := 0w0;
              bitCount := 0)
           else ();
           ByteBuf.pushU16LE (out, 0);
           ByteBuf.pushU16LE (out, 65535))
        val vec = ByteBuf.toVector out
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length vec))
      in
        vec
      end

  fun finishDeflate (d : deflater) : Word8Vector.vector =
    if !(#finished d) then
      fail ("DEFLATE-FINISHED", "finishDeflate called twice", 0)
    else
      let
        val out = ByteBuf.new 256
        val wl = !(#winLen d)
        val () = emitDeflateBlock (d, out, wl, true)
        val () = #blockStart d := wl
        val () =
          if !(#bitCount d) > 0 then
            (ByteBuf.pushByte (out, Word8.fromInt (Word32.toInt (Word32.andb (!(#bitBuf d), 0wxFF))));
             #bitBuf d := 0w0;
             #bitCount d := 0)
          else ()
        val () = #finished d := true
        val vec = ByteBuf.toVector out
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length vec))
      in
        vec
      end
end
