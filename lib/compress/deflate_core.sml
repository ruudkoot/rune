(* Shared internal RFC 1951 DEFLATE / Deflate64 compression and decompression engine. *)
structure DeflateCore =
struct
  datatype level = Store | Fast | Default | Best

  exception CompressError of {code : string, message : string, byteOffset : int}

  val defaultMaxOutput = 268435456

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
    maxOutput = SOME (IntInf.fromInt defaultMaxOutput),
    deflate64 = false
  }

  fun fail (code, message, byteOffset) =
    raise CompressError {code = code, message = message, byteOffset = byteOffset}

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
      val chunkIn = ref 0
      val chunkOut = ref 0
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

      val bigCap = 536870912
      val bigCapInf = IntInf.fromInt bigCap
      val remFast = ref (
        case maxOutput of
          NONE => 0
        | SOME lim =>
            let val r = IntInf.- (lim, !totalOut)
            in
              if IntInf.<= (r, 0) then 0
              else if IntInf.> (r, bigCapInf) then bigCap
              else IntInf.toInt r
            end)

      fun syncIn () =
        let val di = !chunkIn
        in
          if di <> 0 then
            (totalIn := IntInf.+ (!totalIn, IntInf.fromInt di);
             chunkIn := 0)
          else ()
        end

      fun syncOut () =
        let val do' = !chunkOut
        in
          if do' <> 0 then
            (totalOut := IntInf.+ (!totalOut, IntInf.fromInt do');
             chunkOut := 0)
          else ()
        end

      fun syncCounters () = (syncIn (); syncOut ())

      fun curByteOffset () =
        let
          val () = syncCounters ()
          val raw = IntInf.- (!totalIn, IntInf.fromInt (!bitCount div 8))
          val maxIntInf =
            case Int.maxInt of
              SOME m => IntInf.fromInt m
            | NONE => valOf (IntInf.fromString "2147483647")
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
              val () = syncCounters ()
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
            if addBytes <= !remFast then
              remFast := !remFast - addBytes
            else
              let
                val () = syncOut ()
                val remInf = IntInf.- (lim, !totalOut)
                val addInf = IntInf.fromInt addBytes
              in
                if IntInf.< (remInf, addInf) then
                  failInf ("OUTPUT-LIMIT", "decompressed output exceeds maxOutput limit")
                else
                  let val after = IntInf.- (remInf, addInf)
                  in
                    remFast := (if IntInf.> (after, bigCapInf) then bigCap else IntInf.toInt after)
                  end
              end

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
          chunkOut := !chunkOut + 1;
          if !outLen >= outBufCap then flushOut () else ()
        end

      fun emitCopy (matchLen, dist) =
        if dist <= 0 orelse dist > !winFilled then
          failInf ("INVALID-DIST", "back-reference distance exceeds output")
        else
          let
            val () = checkOutLimit matchLen
            fun copyRun (0, wp, srcIdx, ol) = (wp, srcIdx, ol)
              | copyRun (k, wp, srcIdx, ol) =
                  let val b = Word8Array.sub (win, srcIdx)
                  in
                    Word8Array.update (win, wp, b);
                    Word8Array.update (outBuf, ol, b);
                    copyRun (k - 1,
                             Word.toInt (Word.andb (Word.fromInt (wp + 1), winMask)),
                             Word.toInt (Word.andb (Word.fromInt (srcIdx + 1), winMask)),
                             ol + 1)
                  end
            fun go (0, _, _) = ()
              | go (k, wp, srcIdx) =
                  let
                    val ol0 = !outLen
                    val run = Int.min (k, outBufCap - ol0)
                    val (wp', srcIdx', ol') = copyRun (run, wp, srcIdx, ol0)
                  in
                    outLen := ol';
                    winPos := wp';
                    let val nf = !winFilled + run
                    in winFilled := (if nf > winSize then winSize else nf) end;
                    chunkOut := !chunkOut + run;
                    if ol' >= outBufCap then flushOut () else ();
                    go (k - run, wp', srcIdx')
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
            chunkIn := !chunkIn + 1;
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
             chunkIn := !chunkIn - whole)
          else ()
        end

      (* Decode one Huffman symbol without consuming bits if more input is needed.
         Returns SOME sym if decoded, or NONE if waiting for more input. *)
      fun tryDecodeSym ({primary, sub, empty, maxLen} : DeflateHuff.decode_table) : int option =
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
                  if !bitCount < maxLen then NONE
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

      fun huffLoop (bfinal, litTab, distTab) =
        case tryDecodeSym litTab of
          NONE => ()
        | SOME sym =>
            if sym < 256 then
              (emitByte (Word8.fromInt sym);
               huffLoop (bfinal, litTab, distTab))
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
                val matchLenOpt =
                  if extraL = 0 then SOME baseL
                  else
                    let val () = ensureBits extraL
                    in
                      if !bitCount < extraL then
                        (state := StHuffLenExtra {
                           bfinal = bfinal, litTab = litTab, distTab = distTab,
                           baseLen = baseL, extraBits = extraL
                         };
                         NONE)
                      else SOME (baseL + takeBits extraL)
                    end
              in
                case matchLenOpt of
                  NONE => ()
                | SOME matchLen =>
                    (case tryDecodeSym distTab of
                       NONE =>
                         state := StHuffDistSym {
                           bfinal = bfinal, litTab = litTab, distTab = distTab,
                           matchLen = matchLen
                         }
                     | SOME dsym =>
                         let val maxDsym = if deflate64 then 31 else 29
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
                                  huffLoop (bfinal, litTab, distTab))
                               else
                                 let val () = ensureBits extraD
                                 in
                                   if !bitCount < extraD then
                                     state := StHuffDistExtra {
                                       bfinal = bfinal, litTab = litTab, distTab = distTab,
                                       matchLen = matchLen, baseDist = baseD, extraBits = extraD
                                     }
                                   else
                                     (emitCopy (matchLen, baseD + takeBits extraD);
                                      huffLoop (bfinal, litTab, distTab))
                                 end
                             end
                         end)
              end
            else
              failInf ("INVALID-LEN", "invalid length symbol")

      and step () =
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
                    fun copyRun (0, p, wp, ol) = (p, wp, ol)
                      | copyRun (k, p, wp, ol) =
                          let val b = Word8Vector.sub (srcVec, p)
                          in
                            Word8Array.update (win, wp, b);
                            Word8Array.update (outBuf, ol, b);
                            copyRun (k - 1, p + 1,
                                     Word.toInt (Word.andb (Word.fromInt (wp + 1), winMask)),
                                     ol + 1)
                          end
                    fun copyLoop (0, _, _) = ()
                      | copyLoop (k, p, wp) =
                          let
                            val ol0 = !outLen
                            val run = Int.min (k, outBufCap - ol0)
                            val (p', wp', ol') = copyRun (run, p, wp, ol0)
                          in
                            pos := p';
                            winPos := wp';
                            outLen := ol';
                            let val nf = !winFilled + run
                            in winFilled := (if nf > winSize then winSize else nf) end;
                            chunkIn := !chunkIn + run;
                            chunkOut := !chunkOut + run;
                            if ol' >= outBufCap then flushOut () else ();
                            copyLoop (k - run, p', wp')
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
                  else if not deflate64 andalso numDist > 30 then
                    failInf ("INVALID-HUFFMAN", "HDIST exceeds 30")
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
            huffLoop (bfinal, litTab, distTab)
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
                          huffLoop (bfinal, litTab, distTab))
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
                  huffLoop (bfinal, litTab, distTab)
                end
            end

      val () = step ()
      val () = flushOut ()
      val () = syncCounters ()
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
    level : level,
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

  fun newDeflater (level : level) : deflater =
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
      val bw : DeflateHuff.bit_writer =
        {out = out, bitBuf = #bitBuf d, bitCount = #bitCount d}

      fun emitStoredRange (off, len, fin) =
        let
          val nlen = 65535 - len
        in
          DeflateHuff.writeBits (bw, if fin then 1 else 0, 1);
          DeflateHuff.writeBits (bw, 0, 2);
          DeflateHuff.alignByte bw;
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
        Store => emitStoredAll ()
      | lvl =>
          if rawLen = 0 then
            (DeflateHuff.writeBits (bw, if isFinal then 1 else 0, 1);
             DeflateHuff.writeBits (bw, 1, 2);
             DeflateHuff.writeBits (bw, Vector.sub (DeflateHuff.fixedLitCodes, 256),
                                    Vector.sub (DeflateHuff.fixedLitLens, 256)))
          else
            let
              val (maxChain, goodLen, useLazy) =
                case lvl of
                  Fast => (8, 32, false)
                | Default => (64, 128, false)
                | Best => (256, 258, true)
                | Store => (0, 0, false)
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
            in
              DeflateHuff.emitDeflateBlock {
                bw = bw,
                isFinal = isFinal,
                rawLen = rawLen,
                emitStored = emitStoredAll,
                tokLen = tokLen,
                tokVal = tokVal,
                tokCount = !tokCount,
                litFreq = litFreq,
                distFreq = distFreq
              }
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
                  Store => 65535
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
                   case #level d of
                     Store => (#winLen d := 0; #blockStart d := 0)
                   | _ =>
                       (#blockStart d := wl';
                        if wl' >= defBufCap then slideWindow d else ()))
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

  fun compress level input =
    let
      val d = newDeflater level
      val c1 = deflateChunk (d, Word8VectorSlice.full input)
      val c2 = finishDeflate d
    in
      if Word8Vector.length c1 = 0 then c2
      else Word8Vector.concat [c1, c2]
    end

  fun decompressSliceWith (maxOut : IntInf.int option) (sl : Word8VectorSlice.slice) =
    let
      val inf = newInflater {maxOutput = maxOut, deflate64 = false}
      val {out, consumed, finished} = inflateChunk (inf, sl)
      val () = if finished then () else finishInflate inf
    in
      {data = out, consumed = consumed}
    end

  fun decompressSlice (maxOut : int option) (sl : Word8VectorSlice.slice) =
    case maxOut of
      NONE => decompressSliceWith NONE sl
    | SOME m =>
        if m < 0 then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
        else decompressSliceWith (SOME (IntInf.fromInt m)) sl

  fun decompressWith (maxOut : IntInf.int option) (v : Word8Vector.vector) =
    #data (decompressSliceWith maxOut (Word8VectorSlice.full v))

  fun decompressWithLimit (maxOut : int option) (v : Word8Vector.vector) =
    #data (decompressSlice maxOut (Word8VectorSlice.full v))

  fun decompress v =
    decompressWith (SOME (IntInf.fromInt defaultMaxOutput)) v
end
