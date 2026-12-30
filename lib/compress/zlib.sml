(* RFC 1950 ZLIB compression and decompression over Deflate and Adler32.

   Implements: ZLIB *)
structure Zlib :> ZLIB =
struct
  type header = {
    windowBits : int,
    flevel : int,
    hasDict : bool
  }

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun inspectHeader v =
    if Word8Vector.length v < 2 then NONE
    else
      let
        val cmf = Word8.toInt (Word8Vector.sub (v, 0))
        val flg = Word8.toInt (Word8Vector.sub (v, 1))
        val cm = cmf mod 16
        val cinfo = cmf div 16
        val fdict = (flg div 32) mod 2
        val flevel = (flg div 64) mod 4
      in
        if cm = 8 andalso cinfo <= 7 andalso (cmf * 256 + flg) mod 31 = 0 then
          SOME {windowBits = cinfo + 8, flevel = flevel, hasDict = (fdict = 1)}
        else
          NONE
      end

  fun compress level data =
    let
      val cmf = 120 (* 0x78: CM = 8, CINFO = 7 (32 KiB window) *)
      val flevel =
        case level of
          Deflate.Store => 0
        | Deflate.Fast => 1
        | Deflate.Default => 2
        | Deflate.Best => 3
      val flgBase = flevel * 64
      val rem = (cmf * 256 + flgBase) mod 31
      val fcheck = if rem = 0 then 0 else 31 - rem
      val flg = flgBase + fcheck

      val body = Deflate.compress level data
      val adler = Adler32.compute data
      val out = ByteBuf.new (Word8Vector.length body + 6)
    in
      ByteBuf.pushIntByte (out, cmf);
      ByteBuf.pushIntByte (out, flg);
      ByteBuf.pushBytes (out, body);
      ByteBuf.pushU32BE (out, adler);
      ByteBuf.toVector out
    end

  fun clampOff (n : IntInf.int) : int =
    if IntInf.< (n, 0) then 0
    else
      case Int.maxInt of
        SOME m => if IntInf.> (n, IntInf.fromInt m) then m else IntInf.toInt n
      | NONE => IntInf.toInt n

  fun decompressWith (maxOut : IntInf.int option) v =
    let
      val () =
        case maxOut of
          SOME m =>
            if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()
      val n = Word8Vector.length v
      val () =
        if n < 2 then fail ("TRUNCATED", "truncated zlib header", 0)
        else ()
      val cmf = Word8.toInt (Word8Vector.sub (v, 0))
      val flg = Word8.toInt (Word8Vector.sub (v, 1))
      val cm = cmf mod 16
      val cinfo = cmf div 16
      val fdict = (flg div 32) mod 2
      val () =
        if cm <> 8 then fail ("ZLIB-HEADER", "unsupported zlib compression method", 0)
        else if cinfo > 7 then fail ("ZLIB-HEADER", "invalid zlib window size", 0)
        else if (cmf * 256 + flg) mod 31 <> 0 then
          fail ("ZLIB-HEADER", "invalid zlib header checksum", 1)
        else if fdict = 1 then
          fail ("ZLIB-FDICT", "preset zlib dictionary is not supported", 1)
        else ()
      val {data, consumed} =
        Deflate.decompressSliceWith maxOut (Word8VectorSlice.slice (v, 2, NONE))
        handle Deflate.CompressError {code, message, byteOffset} =>
          fail (code, message, byteOffset + 2)
      val trlPos = 2 + consumed
      val () =
        if trlPos + 4 > n then
          fail ("TRUNCATED", "truncated zlib Adler-32 trailer", trlPos)
        else ()
      val expected = Binary.getU32BE (v, trlPos)
      val actual = Adler32.compute data
      val () =
        if actual <> expected then
          fail ("ZLIB-CHECKSUM", "zlib Adler-32 checksum mismatch", trlPos)
        else ()
    in
      data
    end

  fun decompressWithLimit (maxOut : int option) v =
    case maxOut of
      NONE => decompressWith NONE v
    | SOME m =>
        if m < 0 then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
        else decompressWith (SOME (IntInf.fromInt m)) v

  fun decompress v =
    decompressWith (SOME (IntInf.fromInt Deflate.defaultMaxOutput)) v

  (* ---- Constant-Memory Streaming ZLIB ---- *)

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  datatype inf_stage =
      InfHdr
    | InfBody
    | InfTrailer
    | InfDone
    | InfFailed of {code : string, message : string, byteOffset : int}

  type inflater = {
    stage : inf_stage ref,
    hdrBuf : Word8Array.array,
    hdrLen : int ref,
    trlBuf : Word8Array.array,
    trlLen : int ref,
    defl : DeflateStream.inflater,
    adler : Word32.word ref,
    totalIn : IntInf.int ref
  }

  fun newInflater {maxOutput} : inflater = {
    stage = ref InfHdr,
    hdrBuf = Word8Array.array (2, 0w0),
    hdrLen = ref 0,
    trlBuf = Word8Array.array (4, 0w0),
    trlLen = ref 0,
    defl = DeflateStream.newInflater {maxOutput = maxOutput, deflate64 = false},
    adler = ref Adler32.init,
    totalIn = ref (IntInf.fromInt 0)
  }

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    let
      val len = Word8VectorSlice.length sl
      fun failInf (code, msg, off) =
        (#stage inf := InfFailed {code = code, message = msg, byteOffset = off};
         fail (code, msg, off))
      fun emitWrapped s =
        if Word8VectorSlice.length s > 0 then
          (#adler inf := Adler32.updateSlice (!(#adler inf), s);
           emit s)
        else ()
      fun step pos =
        case !(#stage inf) of
          InfFailed {code, message, byteOffset} => fail (code, message, byteOffset)
        | InfDone => pos
        | _ =>
          if pos >= len then pos
          else
            case !(#stage inf) of
              InfFailed {code, message, byteOffset} => fail (code, message, byteOffset)
            | InfDone => pos
            | InfHdr =>
                let
                  val b = Word8VectorSlice.sub (sl, pos)
                  val hl = !(#hdrLen inf)
                  val () = Word8Array.update (#hdrBuf inf, hl, b)
                  val () = #hdrLen inf := hl + 1
                  val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
                in
                  if hl + 1 = 2 then
                    let
                      val cmf = Word8.toInt (Word8Array.sub (#hdrBuf inf, 0))
                      val flg = Word8.toInt (Word8Array.sub (#hdrBuf inf, 1))
                      val cm = cmf mod 16
                      val cinfo = cmf div 16
                      val fdict = (flg div 32) mod 2
                    in
                      if cm <> 8 then failInf ("ZLIB-HEADER", "unsupported zlib compression method", 0)
                      else if cinfo > 7 then failInf ("ZLIB-HEADER", "invalid zlib window size", 0)
                      else if (cmf * 256 + flg) mod 31 <> 0 then failInf ("ZLIB-HEADER", "invalid zlib header checksum", 1)
                      else if fdict = 1 then failInf ("ZLIB-FDICT", "preset zlib dictionary is not supported", 1)
                      else (#stage inf := InfBody; step (pos + 1))
                    end
                  else step (pos + 1)
                end
            | InfBody =>
                let
                  val sub = Word8VectorSlice.subslice (sl, pos, NONE)
                  val {consumed, finished} =
                    DeflateStream.inflateInto (#defl inf, sub, emitWrapped)
                    handle Deflate.CompressError {code, message, byteOffset} =>
                      failInf (code, message, clampOff (IntInf.+ (IntInf.fromInt byteOffset, IntInf.fromInt 2)))
                  val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt consumed)
                in
                  if finished then (#stage inf := InfTrailer; step (pos + consumed))
                  else pos + consumed
                end
            | InfTrailer =>
                let
                  val b = Word8VectorSlice.sub (sl, pos)
                  val tl = !(#trlLen inf)
                  val () = Word8Array.update (#trlBuf inf, tl, b)
                  val () = #trlLen inf := tl + 1
                  val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
                in
                  if tl + 1 = 4 then
                    let
                      val tv = Word8Array.vector (#trlBuf inf)
                      val exp = Binary.getU32BE (tv, 0)
                    in
                      if !(#adler inf) <> exp then
                        failInf ("ZLIB-CHECKSUM", "zlib Adler-32 checksum mismatch",
                                 clampOff (IntInf.- (!(#totalIn inf), IntInf.fromInt 4)))
                      else (#stage inf := InfDone; pos + 1)
                    end
                  else step (pos + 1)
                end
      val consumed = step 0
      val finished = case !(#stage inf) of InfDone => true | _ => false
    in
      {consumed = consumed, finished = finished}
    end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    let
      val outAcc = ref ([] : Word8Vector.vector list)
      fun emit s =
        if Word8VectorSlice.length s > 0 then
          outAcc := Word8VectorSlice.vector s :: !outAcc
        else ()
      val {consumed, finished} = inflateInto (inf, sl, emit)
    in
      {out = Word8Vector.concat (List.rev (!outAcc)), consumed = consumed, finished = finished}
    end

  fun inflaterStats (inf : inflater) : stats =
    let val ds = DeflateStream.inflaterStats (#defl inf)
    in
      {totalIn = !(#totalIn inf),
       totalOut = #totalOut ds,
       finished = (case !(#stage inf) of InfDone => true | _ => false)}
    end

  fun finishInflate (inf : inflater) =
    case !(#stage inf) of
      InfDone => ()
    | InfFailed {code, message, byteOffset} => fail (code, message, byteOffset)
    | _ => fail ("TRUNCATED", "truncated zlib stream", clampOff (!(#totalIn inf)))

  type deflater = {
    hdrSent : bool ref,
    level : Deflate.level,
    defl : DeflateStream.deflater,
    adler : Word32.word ref,
    done : bool ref
  }

  fun newDeflater level : deflater = {
    hdrSent = ref false,
    level = level,
    defl = DeflateStream.newDeflater level,
    adler = ref Adler32.init,
    done = ref false
  }

  fun deflaterStats (d : deflater) : stats =
    let
      val ds = DeflateStream.deflaterStats (#defl d)
      val overhead = (if !(#hdrSent d) then 2 else 0) + (if !(#done d) then 4 else 0)
    in
      {totalIn = #totalIn ds,
       totalOut = IntInf.+ (#totalOut ds, IntInf.fromInt overhead),
       finished = !(#done d)}
    end

  fun zlibHeaderBytes level =
    let
      val cmf = 120
      val flevel = case level of Deflate.Store => 0 | Deflate.Fast => 1 | Deflate.Default => 2 | Deflate.Best => 3
      val flgBase = flevel * 64
      val rem = (cmf * 256 + flgBase) mod 31
      val flg = flgBase + (if rem = 0 then 0 else 31 - rem)
    in Word8Vector.fromList [Word8.fromInt cmf, Word8.fromInt flg] end

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) =
    if !(#done d) then fail ("ZLIB-FINISHED", "zlib deflater already finished", 0)
    else
      let
        val hdr = if !(#hdrSent d) then Word8Vector.fromList [] else (#hdrSent d := true; zlibHeaderBytes (#level d))
        val () = if Word8VectorSlice.length sl > 0 then #adler d := Adler32.updateSlice (!(#adler d), sl) else ()
        val body = DeflateStream.deflateChunk (#defl d, sl)
      in if Word8Vector.length hdr = 0 then body else Word8Vector.concat [hdr, body] end

  fun finishDeflate (d : deflater) =
    if !(#done d) then fail ("ZLIB-FINISHED", "zlib deflater already finished", 0)
    else
      let
        val () = #done d := true
        val hdr = if !(#hdrSent d) then Word8Vector.fromList [] else (#hdrSent d := true; zlibHeaderBytes (#level d))
        val tail = DeflateStream.finishDeflate (#defl d)
        val trl = ByteBuf.new 4
        val () = ByteBuf.pushU32BE (trl, !(#adler d))
      in Word8Vector.concat [hdr, tail, ByteBuf.toVector trl] end
end
