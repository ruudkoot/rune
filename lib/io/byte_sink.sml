(* Sequential and seekable byte sinks with bounded in-memory buffers and
   fixed-memory range copying (promoted from `lib/archive` `ArchiveIo`).

   Implements: BYTE_SINK *)
structure ByteSink :> BYTE_SINK =
struct
  type sink = {
    pos : IntInf.int ref,
    writeFn : Word8VectorSlice.slice -> unit,
    seekAndWriteOpt : (IntInf.int * Word8VectorSlice.slice -> unit) option,
    flushFn : unit -> unit,
    closeFn : unit -> unit,
    closed : bool ref
  }

  exception CapacityExceeded

  val zero : IntInf.int = IntInf.fromInt 0
  val copyChunkSize : int = 65536
  val copyChunkInf : IntInf.int = IntInf.fromInt copyChunkSize

  fun ioErr (name : string, fnName : string, cause : exn) : 'a =
    raise IO.Io {name = name, function = fnName, cause = cause}

  fun makeBytesSink (buf : ByteBuf.t) : sink * (unit -> Word8Vector.vector) =
    let
      val pos = ref zero
      val closed = ref false

      fun writeFn (sl : Word8VectorSlice.slice) : unit =
        if !closed then ioErr ("<bytes>", "ByteSink.writeSlice", IO.ClosedStream)
        else
          ((ByteBuf.pushSlice (buf, sl);
            pos := IntInf.+ (!pos, IntInf.fromInt (Word8VectorSlice.length sl)))
           handle ByteBuf.CapacityExceeded => raise CapacityExceeded)

      fun seekAndWrite (off : IntInf.int, sl : Word8VectorSlice.slice) : unit =
        if !closed then ioErr ("<bytes>", "ByteSink.patchAt", IO.ClosedStream)
        else
          let
            val n = Word8VectorSlice.length sl
            val curLenInf = IntInf.fromInt (ByteBuf.length buf)
          in
            if IntInf.< (off, zero) orelse IntInf.> (IntInf.+ (off, IntInf.fromInt n), curLenInf) then
              raise Subscript
            else
              let
                val offI = IntInf.toInt off
                fun cp i =
                  if i >= n then ()
                  else (ByteBuf.update (buf, offI + i, Word8VectorSlice.sub (sl, i)); cp (i + 1))
              in
                cp 0
              end
          end

      val s : sink = {
        pos = pos,
        writeFn = writeFn,
        seekAndWriteOpt = SOME seekAndWrite,
        flushFn = fn () => (),
        closeFn = fn () => closed := true,
        closed = closed
      }
    in
      (s, fn () => ByteBuf.toVector buf)
    end

  fun toBytes () : sink * (unit -> Word8Vector.vector) =
    makeBytesSink (ByteBuf.new 4096)

  fun toBytesBounded (maxBytes : int) : sink * (unit -> Word8Vector.vector) =
    if maxBytes < 0 then raise Domain
    else
      makeBytesSink
        (ByteBuf.newBounded {initial = Int.min (4096, maxBytes), maxBytes = maxBytes})

  fun toFile (path : string) : sink =
    let
      val outs = BinIO.openOut path
      val (rawWr, _) =
        BinIO.StreamIO.getWriter (BinIO.getOutstream outs)
        handle e => ((BinIO.closeOut outs handle _ => ()); raise e)
      val BinPrimIO.WR wr = BinPrimIO.augmentWriter rawWr
      val writeVec =
        case #writeVec wr of
          SOME f => f
        | NONE =>
            ((#close wr () handle _ => ());
             ioErr (path, "ByteSink.toFile", IO.BlockingNotSupported))
      val setPosOpt = #setPos wr
      val pos = ref zero
      val closed = ref false

      fun writeAll (updatePos : bool, sl : Word8VectorSlice.slice) : unit =
        let
          val n = Word8VectorSlice.length sl
          fun go off =
            if off >= n then ()
            else
              let
                val sub = Word8VectorSlice.subslice (sl, off, NONE)
                val wrote = writeVec sub
              in
                if wrote <= 0 then ioErr (path, "ByteSink.writeSlice", Fail "short write")
                else
                  let
                    val step = Int.min (wrote, n - off)
                  in
                    if updatePos then pos := IntInf.+ (!pos, IntInf.fromInt step) else ();
                    go (off + step)
                  end
              end
        in
          go 0
        end

      fun writeFn (sl : Word8VectorSlice.slice) : unit =
        if !closed then ioErr (path, "ByteSink.writeSlice", IO.ClosedStream)
        else writeAll (true, sl)

      val seekAndWriteOpt =
        case setPosOpt of
          NONE => NONE
        | SOME setPos =>
            SOME (fn (off : IntInf.int, sl : Word8VectorSlice.slice) =>
              if !closed then ioErr (path, "ByteSink.patchAt", IO.ClosedStream)
              else
                let
                  val n = Word8VectorSlice.length sl
                  val curPos = !pos
                in
                  if IntInf.< (off, zero) orelse IntInf.> (IntInf.+ (off, IntInf.fromInt n), curPos) then
                    raise Subscript
                  else if n = 0 then ()
                  else
                    let
                      val restorePos = Position.fromLarge (IntInf.toLarge curPos)
                    in
                      (setPos (Position.fromLarge (IntInf.toLarge off));
                       writeAll (false, sl);
                       setPos restorePos)
                      handle ex =>
                        ((setPos restorePos handle _ => ());
                         raise ex)
                    end
                end)

      fun closeFn () =
        if !closed then ()
        else (closed := true; #close wr ())
    in
      {pos = pos,
       writeFn = writeFn,
       seekAndWriteOpt = seekAndWriteOpt,
       flushFn = fn () => (),
       closeFn = closeFn,
       closed = closed}
    end

  fun toOutstream (out : BinIO.outstream) : sink =
    let
      val pos = ref zero
      val closed = ref false
    in
      {pos = pos,
       writeFn = fn sl =>
         if !closed then ioErr ("<outstream>", "ByteSink.writeSlice", IO.ClosedStream)
         else
           let
             val (vec, start, len) = Word8VectorSlice.base sl
           in
             if len > 0 then
               let
                 val v =
                   if start = 0 andalso len = Word8Vector.length vec then vec
                   else Word8VectorSlice.vector sl
               in
                 BinIO.output (out, v);
                 pos := IntInf.+ (!pos, IntInf.fromInt len)
               end
             else ()
           end,
       seekAndWriteOpt = NONE,
       flushFn = fn () => if !closed then () else BinIO.flushOut out,
       closeFn = fn () =>
         if !closed then ()
         else (closed := true; BinIO.flushOut out),
       closed = closed}
    end

  fun toWriter {write : Word8VectorSlice.slice -> unit,
                seekAndWrite : (IntInf.int * Word8VectorSlice.slice -> unit) option,
                flush : unit -> unit,
                close : unit -> unit} : sink =
    let
      val pos = ref zero
      val closed = ref false
      val seekOpt =
        case seekAndWrite of
          NONE => NONE
        | SOME f =>
            SOME (fn (off : IntInf.int, sl : Word8VectorSlice.slice) =>
              if !closed then ioErr ("<writer>", "ByteSink.patchAt", IO.ClosedStream)
              else if IntInf.< (off, zero) then raise Subscript
              else f (off, sl))
    in
      {pos = pos,
       writeFn = fn sl =>
         if !closed then ioErr ("<writer>", "ByteSink.writeSlice", IO.ClosedStream)
         else
           (write sl;
            pos := IntInf.+ (!pos, IntInf.fromInt (Word8VectorSlice.length sl))),
       seekAndWriteOpt = seekOpt,
       flushFn = fn () => if !closed then () else flush (),
       closeFn = fn () =>
         if !closed then ()
         else
           (closed := true;
            (flush () before close ())
            handle ex => ((close () handle _ => ()); raise ex)),
       closed = closed}
    end

  fun position (s : sink) : IntInf.int = !(#pos s)

  fun isSeekable (s : sink) : bool = Option.isSome (#seekAndWriteOpt s)

  fun writeSlice (s : sink, sl : Word8VectorSlice.slice) : unit =
    #writeFn s sl

  fun writeBytes (s : sink, v : Word8Vector.vector) : unit =
    #writeFn s (Word8VectorSlice.full v)

  fun writeString (s : sink, text : string) : unit =
    writeBytes (s, Byte.stringToBytes text)

  fun patchAt (s : sink, off : IntInf.int, sl : Word8VectorSlice.slice) : unit =
    case #seekAndWriteOpt s of
      SOME f => f (off, sl)
    | NONE => ioErr ("<byte-sink>", "ByteSink.patchAt", IO.RandomAccessNotSupported)

  fun flush (s : sink) : unit = #flushFn s ()

  fun close (s : sink) : unit = #closeFn s ()

  fun copyRange {src : ByteSource.source,
                 offset : IntInf.int,
                 length : IntInf.int,
                 dst : sink} : unit =
    let
      val () =
        if !(#closed dst) then ioErr ("<byte-sink>", "ByteSink.copyRange", IO.ClosedStream)
        else ()
      val () = if IntInf.< (offset, zero) orelse IntInf.< (length, zero) then raise Subscript else ()
      val () =
        if IntInf.<= (length, zero) then ignore (ByteSource.readExact (src, offset, 0))
        else ()
      fun loop (off : IntInf.int, rem : IntInf.int) : unit =
        if IntInf.<= (rem, zero) then ()
        else
          let
            val take =
              if IntInf.< (rem, copyChunkInf) then IntInf.toInt rem else copyChunkSize
            val chunk = ByteSource.readExact (src, off, take)
          in
            writeBytes (dst, chunk);
            loop (IntInf.+ (off, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take))
          end
    in
      loop (offset, length)
    end
end
