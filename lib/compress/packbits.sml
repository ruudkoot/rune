(* TIFF 6.0 PackBits and PDF RunLengthDecode run-length codec.

   Implements: PACK_BITS *)
structure PackBits :> PACK_BITS =
struct
  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun compressCore (appendEod, data) =
    let
      val n = Word8Vector.length data
      val initCap = Int.max (16, n + (n div 128) + 2)
      val out = ByteBuf.new initCap

      fun runLengthAt i =
        let
          val b = Word8Vector.sub (data, i)
          val lim = Int.min (n, i + 128)
          fun go j =
            if j < lim andalso Word8Vector.sub (data, j) = b then go (j + 1)
            else j - i
        in
          go (i + 1)
        end

      fun hasRun3 i =
        i + 2 < n andalso
        let val b = Word8Vector.sub (data, i)
        in Word8Vector.sub (data, i + 1) = b andalso Word8Vector.sub (data, i + 2) = b end

      fun hasRun2 i =
        i + 1 < n andalso Word8Vector.sub (data, i) = Word8Vector.sub (data, i + 1)

      fun encode i =
        if i >= n then ()
        else
          let
            val r = runLengthAt i
          in
            if r >= 3 orelse (r = 2 andalso (i + 2 = n orelse hasRun2 (i + 2))) then
              (ByteBuf.pushIntByte (out, 257 - r);
               ByteBuf.pushByte (out, Word8Vector.sub (data, i));
               encode (i + r))
            else
              let
                val lim = Int.min (n, i + 128)
                fun scanLit j =
                  if j >= lim then j
                  else if j > i andalso hasRun3 j then j
                  else scanLit (j + 1)
                val stop = scanLit (i + 1)
                val litLen = stop - i
              in
                ByteBuf.pushIntByte (out, litLen - 1);
                ByteBuf.pushSlice (out, Word8VectorSlice.slice (data, i, SOME litLen));
                encode stop
              end
          end

      val () = encode 0
      val () = if appendEod then ByteBuf.pushByte (out, 0wx80) else ()
    in
      ByteBuf.toVector out
    end

  fun compress data = compressCore (false, data)

  fun compressPdfRunLength data = compressCore (true, data)

  fun decompressWith {eodOn128, maxOutput} data =
    let
      val () =
        case maxOutput of
          SOME m =>
            if m < 0 then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()

      val n = Word8Vector.length data
      val initCap =
        let
          val guess = Int.max (16, Int.min (65536, n * 2))
        in
          case maxOutput of
            SOME m => Int.min (guess, m)
          | NONE => guess
        end
      val out =
        case maxOutput of
          SOME m => ByteBuf.newBounded {initial = initCap, maxBytes = m}
        | NONE => ByteBuf.new initCap

      fun decode i =
        if i >= n then ()
        else
          let
            val b = Word8.toInt (Word8Vector.sub (data, i))
          in
            if b <= 127 then
              let
                val litLen = b + 1
              in
                if i + 1 + litLen > n then
                  fail ("TRUNCATED", "truncated PackBits literal run", i)
                else
                  (ByteBuf.pushSlice (out, Word8VectorSlice.slice (data, i + 1, SOME litLen))
                   handle ByteBuf.CapacityExceeded =>
                     fail ("OUTPUT-LIMIT", "PackBits output exceeds maxOutput limit", i);
                   decode (i + 1 + litLen))
              end
            else if b = 128 then
              if eodOn128 then ()
              else decode (i + 1)
            else
              let
                val runLen = 257 - b
              in
                if i + 1 >= n then
                  fail ("TRUNCATED", "truncated PackBits repeat run", i)
                else
                  let
                    val v = Word8Vector.sub (data, i + 1)
                  in
                    (ByteBuf.reserve (out, runLen);
                     ByteBuf.pushByte (out, v);
                     if runLen > 1 then ByteBuf.copySelf (out, 1, runLen - 1) else ())
                    handle ByteBuf.CapacityExceeded =>
                      fail ("OUTPUT-LIMIT", "PackBits output exceeds maxOutput limit", i);
                    decode (i + 2)
                  end
              end
          end

      val () = decode 0
    in
      ByteBuf.toVector out
    end

  fun decompress data =
    decompressWith {eodOn128 = false, maxOutput = SOME Deflate.defaultMaxOutput} data

  fun decompressPdfRunLength data =
    decompressWith {eodOn128 = true, maxOutput = SOME Deflate.defaultMaxOutput} data

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  type decode_options = {
    eodOn128 : bool,
    maxOutput : IntInf.int option
  }

  val defaultDecodeOptions : decode_options = {
    eodOn128 = false,
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)
  }

  datatype inf_stage =
      PbCmd
    | PbLit of int
    | PbRepeat of int
    | PbDone
    | PbFailed of {code : string, message : string, byteOffset : int}

  type inflater = {
    eodOn128 : bool,
    maxOutput : IntInf.int option,
    stage : inf_stage ref,
    outBuf : Word8Array.array,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref
  }

  val pbOutCap = 4096

  fun clampOff (t : IntInf.int) : int =
    if IntInf.< (t, 0) then 0
    else
      case Int.maxInt of
        SOME m => if IntInf.> (t, IntInf.fromInt m) then m else IntInf.toInt t
      | NONE => IntInf.toInt t

  fun newInflater ({eodOn128, maxOutput} : decode_options) : inflater =
    let
      val () =
        case maxOutput of
          SOME m => if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0) else ()
        | NONE => ()
    in
      {eodOn128 = eodOn128,
       maxOutput = maxOutput,
       stage = ref PbCmd,
       outBuf = Word8Array.array (pbOutCap, 0w0),
       totalIn = ref 0,
       totalOut = ref 0}
    end

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf),
     totalOut = !(#totalOut inf),
     finished = (case !(#stage inf) of PbDone => true | _ => false)}

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    case !(#stage inf) of
      PbFailed {code, message, byteOffset} => fail (code, message, byteOffset)
    | PbDone => {consumed = 0, finished = true}
    | _ =>
      let
        val (srcVec, baseOff, sliceLen) = Word8VectorSlice.base sl
        val stopOff = baseOff + sliceLen
        val pos = ref baseOff
        val outPos = ref 0
        val chunkOut = ref 0
        val outBuf = #outBuf inf
        val maxOutput = #maxOutput inf

        fun syncOut () =
          let val d = !chunkOut
          in
            if d <> 0 then
              (#totalOut inf := IntInf.+ (!(#totalOut inf), IntInf.fromInt d);
               chunkOut := 0)
            else ()
          end

        fun curOff () = clampOff (!(#totalIn inf))

        fun failInf (code, msg) =
          let
            val () = syncOut ()
            val off = curOff ()
          in
            #stage inf := PbFailed {code = code, message = msg, byteOffset = off};
            fail (code, msg, off)
          end

        fun flushOut () =
          let val n = !outPos
          in
            if n > 0 then
              let
                val () = syncOut ()
                val v = Word8ArraySlice.vector (Word8ArraySlice.slice (outBuf, 0, SOME n))
              in outPos := 0; emit (Word8VectorSlice.full v) end
            else ()
          end

        fun checkAdd need =
          case maxOutput of
            NONE => ()
          | SOME m =>
              let val cur = IntInf.+ (!(#totalOut inf), IntInf.fromInt (!chunkOut))
              in
                if IntInf.> (IntInf.+ (cur, IntInf.fromInt need), m) then
                  failInf ("OUTPUT-LIMIT", "PackBits output exceeds maxOutput limit")
                else ()
              end

        fun emitRun (b, cnt) =
          let
            val () = checkAdd cnt
            fun go 0 = ()
              | go k =
                  let
                    val op0 = !outPos
                    val run = Int.min (k, pbOutCap - op0)
                    fun fill j =
                      if j >= run then ()
                      else (Word8Array.update (outBuf, op0 + j, b); fill (j + 1))
                  in
                    fill 0;
                    outPos := op0 + run;
                    chunkOut := !chunkOut + run;
                    if op0 + run >= pbOutCap then flushOut () else ();
                    go (k - run)
                  end
          in
            go cnt
          end

        fun step () =
          if !pos >= stopOff then ()
          else
            case !(#stage inf) of
              PbFailed {code, message, byteOffset} => fail (code, message, byteOffset)
            | PbDone => ()
            | PbCmd =>
                let
                  val b = Word8.toInt (Word8Vector.sub (srcVec, !pos))
                in
                  pos := !pos + 1;
                  #totalIn inf := IntInf.+ (!(#totalIn inf), 1);
                  if b <= 127 then (#stage inf := PbLit (b + 1); step ())
                  else if b = 128 then
                    if #eodOn128 inf then #stage inf := PbDone
                    else step ()
                  else (#stage inf := PbRepeat (257 - b); step ())
                end
            | PbLit rem =>
                let
                  val take = Int.min (rem, stopOff - !pos)
                  val () = checkAdd take
                  fun copyLit (0, _) = ()
                    | copyLit (k, p) =
                        let
                          val op0 = !outPos
                          val run = Int.min (k, pbOutCap - op0)
                          fun cp j =
                            if j >= run then ()
                            else (Word8Array.update (outBuf, op0 + j, Word8Vector.sub (srcVec, p + j)); cp (j + 1))
                        in
                          cp 0;
                          outPos := op0 + run;
                          chunkOut := !chunkOut + run;
                          pos := p + run;
                          #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt run);
                          if op0 + run >= pbOutCap then flushOut () else ();
                          copyLit (k - run, p + run)
                        end
                in
                  copyLit (take, !pos);
                  if take = rem then (#stage inf := PbCmd; step ())
                  else #stage inf := PbLit (rem - take)
                end
            | PbRepeat cnt =>
                let
                  val b = Word8Vector.sub (srcVec, !pos)
                in
                  pos := !pos + 1;
                  #totalIn inf := IntInf.+ (!(#totalIn inf), 1);
                  emitRun (b, cnt);
                  #stage inf := PbCmd;
                  step ()
                end

        val () = step ()
        val () = flushOut ()
        val () = syncOut ()
        val finished = case !(#stage inf) of PbDone => true | _ => false
      in
        {consumed = !pos - baseOff, finished = finished}
      end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    let
      val chunks = ref ([] : Word8Vector.vector list)
      fun emit s = if Word8VectorSlice.length s > 0 then chunks := Word8VectorSlice.vector s :: !chunks else ()
      val {consumed, finished} = inflateInto (inf, sl, emit)
      val out =
        case !chunks of
          [] => Word8Vector.fromList []
        | [only] => only
        | xs => Word8Vector.concat (List.rev xs)
    in
      {out = out, consumed = consumed, finished = finished}
    end

  fun finishInflate (inf : inflater) =
    case !(#stage inf) of
      PbFailed {code, message, byteOffset} => fail (code, message, byteOffset)
    | PbLit _ => fail ("TRUNCATED", "truncated PackBits literal run", clampOff (!(#totalIn inf)))
    | PbRepeat _ => fail ("TRUNCATED", "truncated PackBits repeat run", clampOff (!(#totalIn inf)))
    | _ => #stage inf := PbDone

  fun decompressBounded (opts : decode_options) (data : Word8Vector.vector) =
    let
      val inf = newInflater opts
      val {out, ...} = inflateChunk (inf, Word8VectorSlice.full data)
      val () = finishInflate inf
    in
      out
    end

  type deflater = {
    eodOn128 : bool,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newDeflater {eodOn128 : bool} : deflater =
    {eodOn128 = eodOn128, totalIn = ref 0, totalOut = ref 0, finished = ref false}

  fun deflaterStats (d : deflater) : stats =
    {totalIn = !(#totalIn d), totalOut = !(#totalOut d), finished = !(#finished d)}

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) =
    if !(#finished d) then fail ("PACKBITS-FINISHED", "deflateChunk called after finishDeflate", 0)
    else
      let
        val v = Word8VectorSlice.vector sl
        val out = compressCore (false, v)
      in
        #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt (Word8Vector.length v));
        #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out));
        out
      end

  fun finishDeflate (d : deflater) =
    if !(#finished d) then fail ("PACKBITS-FINISHED", "finishDeflate called twice", 0)
    else
      let
        val out = if #eodOn128 d then Word8Vector.fromList [0wx80] else Word8Vector.fromList []
      in
        #finished d := true;
        #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out));
        out
      end
end
