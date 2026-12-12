(* Cross-platform 64-bit random-access byte sources and seekable/streaming
   byte sinks over `Word8Vector` and standard Basis `BinPrimIO`.

   Implements: ZIP_SOURCE *)
structure ZipSource :> ZIP_SOURCE =
struct
  type source = {
    totalSize : IntInf.int,
    readAtFn : IntInf.int * int -> Word8Vector.vector,
    closeFn : unit -> unit,
    closed : bool ref
  }

  type sink = {
    pos : IntInf.int ref,
    writeFn : Word8VectorSlice.slice -> unit,
    seekAndWriteOpt : (IntInf.int * Word8VectorSlice.slice -> unit) option,
    flushFn : unit -> unit,
    closeFn : unit -> unit,
    closed : bool ref
  }

  fun ioErr (name, fnName, cause) =
    raise IO.Io {name = name, function = fnName, cause = cause}

  fun fromBytes (v : Word8Vector.vector) : source =
    let
      val n = Word8Vector.length v
      val nInf = IntInf.fromInt n
      fun readAtFn (off, len) =
        if IntInf.< (off, 0) orelse len < 0 then raise Subscript
        else if IntInf.>= (off, nInf) orelse len = 0 then Word8Vector.fromList []
        else
          let
            val offI = IntInf.toInt off
            val take = Int.min (len, n - offI)
          in
            Word8VectorSlice.vector (Word8VectorSlice.slice (v, offI, SOME take))
          end
    in
      {totalSize = nInf,
       readAtFn = readAtFn,
       closeFn = fn () => (),
       closed = ref false}
    end

  fun fromFile (path : string) : source =
    let
      val ins = BinIO.openIn path
      val (BinPrimIO.RD rd, _) = BinIO.StreamIO.getReader (BinIO.getInstream ins)
      val readVec =
        case #readVec rd of
          SOME f => f
        | NONE => (#close rd (); ioErr (path, "ZipSource.fromFile", IO.BlockingNotSupported))
      val setPos =
        case #setPos rd of
          SOME f => f
        | NONE => (#close rd (); ioErr (path, "ZipSource.fromFile", IO.RandomAccessNotSupported))
      val endPos =
        case #endPos rd of
          SOME f => f
        | NONE => (#close rd (); ioErr (path, "ZipSource.fromFile", IO.RandomAccessNotSupported))
      val totalSize = Position.toLarge (endPos ())
      val closed = ref false

      fun readAtFn (off, len) =
        if !closed then ioErr (path, "ZipSource.readAt", IO.ClosedStream)
        else if IntInf.< (off, 0) orelse len < 0 then raise Subscript
        else if IntInf.>= (off, totalSize) orelse len = 0 then Word8Vector.fromList []
        else
          let
            val avail = IntInf.- (totalSize, off)
            val want =
              if IntInf.< (avail, IntInf.fromInt len) then IntInf.toInt avail else len
            val () = setPos (Position.fromLarge off)
            fun loop (rem, acc) =
              if rem <= 0 then
                (case acc of
                   [] => Word8Vector.fromList []
                 | [only] => only
                 | xs => Word8Vector.concat (List.rev xs))
              else
                let val chunk = readVec (Int.min (rem, 65536))
                    val got = Word8Vector.length chunk
                in
                  if got = 0 then
                    (case acc of
                       [] => Word8Vector.fromList []
                     | [only] => only
                     | xs => Word8Vector.concat (List.rev xs))
                  else
                    loop (rem - got, chunk :: acc)
                end
          in
            loop (want, [])
          end

      fun closeFn () =
        if !closed then ()
        else (closed := true; #close rd ())
    in
      {totalSize = totalSize,
       readAtFn = readAtFn,
       closeFn = closeFn,
       closed = closed}
    end

  fun fromReader {size, readAt, close} : source =
    let
      val () = if IntInf.< (size, 0) then raise Subscript else ()
      val closed = ref false
      fun closeFn () =
        if !closed then ()
        else (closed := true; close ())
    in
      {totalSize = size,
       readAtFn = fn (off, len) =>
         if !closed then ioErr ("<reader>", "ZipSource.readAt", IO.ClosedStream)
         else if IntInf.< (off, 0) orelse len < 0 then raise Subscript
         else if len = 0 orelse IntInf.>= (off, size) then Word8Vector.fromList []
         else readAt (off, len),
       closeFn = closeFn,
       closed = closed}
    end

  fun size (src : source) : IntInf.int = #totalSize src

  fun readAt (src : source, off : IntInf.int, len : int) : Word8Vector.vector =
    #readAtFn src (off, len)

  fun readExact (src : source, off : IntInf.int, len : int) : Word8Vector.vector =
    let val v = readAt (src, off, len)
    in
      if Word8Vector.length v <> len then
        ioErr ("<zip-source>", "ZipSource.readExact", Fail "unexpected end of source")
      else v
    end

  fun closeSource (src : source) : unit = #closeFn src ()

  fun makeBytesSink (buf : ByteBuf.t) : sink * (unit -> Word8Vector.vector) =
    let
      val pos = ref (0 : IntInf.int)
      val closed = ref false
      fun writeFn sl =
        if !closed then ioErr ("<bytes>", "ZipSource.writeSlice", IO.ClosedStream)
        else
          (ByteBuf.pushSlice (buf, sl);
           pos := IntInf.+ (!pos, IntInf.fromInt (Word8VectorSlice.length sl)))
      fun seekAndWrite (off, sl) =
        if !closed then ioErr ("<bytes>", "ZipSource.patchAt", IO.ClosedStream)
        else
          let
            val n = Word8VectorSlice.length sl
            val offI = IntInf.toInt off
            val () =
              if offI < 0 orelse offI + n > ByteBuf.length buf then raise Subscript
              else ()
            fun cp i =
              if i >= n then ()
              else (ByteBuf.update (buf, offI + i, Word8VectorSlice.sub (sl, i)); cp (i + 1))
          in
            cp 0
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

  fun toBytes () = makeBytesSink (ByteBuf.new 4096)

  fun toBytesBounded maxBytes =
    makeBytesSink (ByteBuf.newBounded {initial = Int.min (4096, Int.max (0, maxBytes)), maxBytes = maxBytes})

  fun toFile (path : string) : sink =
    let
      val outs = BinIO.openOut path
      val (BinPrimIO.WR wr, _) = BinIO.StreamIO.getWriter (BinIO.getOutstream outs)
      val writeVec =
        case #writeVec wr of
          SOME f => f
        | NONE => (#close wr (); ioErr (path, "ZipSource.toFile", IO.BlockingNotSupported))
      val setPosOpt = #setPos wr
      val pos = ref (0 : IntInf.int)
      val closed = ref false

      fun writeAll sl =
        let
          val n = Word8VectorSlice.length sl
          fun go off =
            if off >= n then ()
            else
              let
                val sub = Word8VectorSlice.subslice (sl, off, NONE)
                val wrote = writeVec sub
              in
                if wrote <= 0 then ioErr (path, "ZipSource.writeSlice", Fail "short write")
                else go (off + wrote)
              end
        in
          go 0
        end

      fun writeFn sl =
        if !closed then ioErr (path, "ZipSource.writeSlice", IO.ClosedStream)
        else
          (writeAll sl;
           pos := IntInf.+ (!pos, IntInf.fromInt (Word8VectorSlice.length sl)))

      val seekAndWriteOpt =
        case setPosOpt of
          NONE => NONE
        | SOME setPos =>
            SOME (fn (off, sl) =>
              if !closed then ioErr (path, "ZipSource.patchAt", IO.ClosedStream)
              else
                (setPos (Position.fromLarge off);
                 writeAll sl;
                 setPos (Position.fromLarge (!pos))))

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
      val pos = ref (0 : IntInf.int)
      val closed = ref false
    in
      {pos = pos,
       writeFn = fn sl =>
         if !closed then ioErr ("<outstream>", "ZipSource.writeSlice", IO.ClosedStream)
         else
           (BinIO.output (out, Word8VectorSlice.vector sl);
            pos := IntInf.+ (!pos, IntInf.fromInt (Word8VectorSlice.length sl))),
       seekAndWriteOpt = NONE,
       flushFn = fn () => BinIO.flushOut out,
       closeFn = fn () => (if !closed then () else (closed := true; BinIO.flushOut out)),
       closed = closed}
    end

  fun toWriter {write, seekAndWrite, flush, close} : sink =
    let
      val pos = ref (0 : IntInf.int)
      val closed = ref false
    in
      {pos = pos,
       writeFn = fn sl =>
         if !closed then ioErr ("<writer>", "ZipSource.writeSlice", IO.ClosedStream)
         else
           (write sl;
            pos := IntInf.+ (!pos, IntInf.fromInt (Word8VectorSlice.length sl))),
       seekAndWriteOpt = seekAndWrite,
       flushFn = flush,
       closeFn = fn () => if !closed then () else (closed := true; flush (); close ()),
       closed = closed}
    end

  fun position (s : sink) : IntInf.int = !(#pos s)
  fun isSeekable (s : sink) : bool = Option.isSome (#seekAndWriteOpt s)
  fun writeSlice (s : sink, sl : Word8VectorSlice.slice) : unit = #writeFn s sl
  fun writeBytes (s : sink, v : Word8Vector.vector) : unit = #writeFn s (Word8VectorSlice.full v)

  fun patchAt (s : sink, off : IntInf.int, sl : Word8VectorSlice.slice) : unit =
    case #seekAndWriteOpt s of
      SOME f => f (off, sl)
    | NONE => ioErr ("<zip-sink>", "ZipSource.patchAt", IO.RandomAccessNotSupported)

  fun flushSink (s : sink) : unit = #flushFn s ()
  fun closeSink (s : sink) : unit = #closeFn s ()
end
