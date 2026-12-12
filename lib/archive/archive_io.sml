(* Cross-platform 64-bit random-access byte sources, seekable/streaming byte
   sinks, zero-allocation raw range copying, and crash-atomic file replacement.

   Implements: ARCHIVE_IO *)
structure ArchiveIo :> ARCHIVE_IO =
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

  val atomicSeq = ref 0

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
        | NONE => (#close rd (); ioErr (path, "ArchiveIo.fromFile", IO.BlockingNotSupported))
      val setPos =
        case #setPos rd of
          SOME f => f
        | NONE => (#close rd (); ioErr (path, "ArchiveIo.fromFile", IO.RandomAccessNotSupported))
      val endPos =
        case #endPos rd of
          SOME f => f
        | NONE => (#close rd (); ioErr (path, "ArchiveIo.fromFile", IO.RandomAccessNotSupported))
      val totalSize = Position.toLarge (endPos ())
      val closed = ref false

      fun readAtFn (off, len) =
        if !closed then ioErr (path, "ArchiveIo.readAt", IO.ClosedStream)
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
                let
                  val chunk = readVec (Int.min (rem, 65536))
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
         if !closed then ioErr ("<reader>", "ArchiveIo.readAt", IO.ClosedStream)
         else if IntInf.< (off, 0) orelse len < 0 then raise Subscript
         else if len = 0 orelse IntInf.>= (off, size) then Word8Vector.fromList []
         else readAt (off, len),
       closeFn = closeFn,
       closed = closed}
    end

  fun concatSources (srcs : source list) : source =
    let
      fun build ([], acc, cur) = (Vector.fromList (List.rev acc), cur)
        | build (s :: rest, acc, cur) =
            let val sz = #totalSize s
            in build (rest, (cur, sz, s) :: acc, IntInf.+ (cur, sz)) end
      val (vols, totalSz) = build (srcs, [], IntInf.fromInt 0)
      val numVols = Vector.length vols
      val closed = ref false

      fun findVol (off : IntInf.int) : int =
        let
          fun bs (lo, hi) =
            if lo >= hi then lo
            else
              let
                val mid = (lo + hi) div 2
                val (vStart, vLen, _) = Vector.sub (vols, mid)
                val vEnd = IntInf.+ (vStart, vLen)
              in
                if IntInf.< (off, vStart) then bs (lo, mid - 1)
                else if IntInf.>= (off, vEnd) then bs (mid + 1, hi)
                else mid
              end
        in bs (0, numVols - 1) end

      fun readAtFn (off, len) =
        if !closed then ioErr ("<concat>", "ArchiveIo.readAt", IO.ClosedStream)
        else if IntInf.< (off, 0) orelse len < 0 then raise Subscript
        else if numVols = 0 orelse IntInf.>= (off, totalSz) orelse len = 0 then Word8Vector.fromList []
        else
          let
            fun collect (vi, curOff, rem, acc) =
              if rem <= 0 orelse vi >= numVols then
                (case acc of
                   [] => Word8Vector.fromList []
                 | [one] => one
                 | xs => Word8Vector.concat (List.rev xs))
              else
                let
                  val (vStart, vLen, vSrc) = Vector.sub (vols, vi)
                  val localOff = IntInf.- (curOff, vStart)
                  val avail = IntInf.- (vLen, localOff)
                in
                  if IntInf.<= (avail, IntInf.fromInt 0) then collect (vi + 1, curOff, rem, acc)
                  else
                    let
                      val want = if IntInf.< (avail, IntInf.fromInt rem) then IntInf.toInt avail else rem
                      val chunk = (#readAtFn vSrc) (localOff, want)
                      val got = Word8Vector.length chunk
                    in
                      if got = 0 then collect (vi + 1, IntInf.+ (vStart, vLen), rem, acc)
                      else collect (vi + 1, IntInf.+ (curOff, IntInf.fromInt got), rem - got, chunk :: acc)
                    end
                end
          in
            collect (findVol off, off, len, [])
          end

      fun closeFn () =
        if !closed then ()
        else (closed := true; Vector.app (fn (_, _, s) => (#closeFn s) ()) vols)
    in
      {totalSize = totalSz,
       readAtFn = readAtFn,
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
        ioErr ("<archive-source>", "ArchiveIo.readExact", Fail "unexpected end of source")
      else v
    end

  fun closeSource (src : source) : unit = #closeFn src ()

  fun makeBytesSink (buf : ByteBuf.t) : sink * (unit -> Word8Vector.vector) =
    let
      val pos = ref (0 : IntInf.int)
      val closed = ref false
      fun writeFn sl =
        if !closed then ioErr ("<bytes>", "ArchiveIo.writeSlice", IO.ClosedStream)
        else
          (ByteBuf.pushSlice (buf, sl);
           pos := IntInf.+ (!pos, IntInf.fromInt (Word8VectorSlice.length sl)))
      fun seekAndWrite (off, sl) =
        if !closed then ioErr ("<bytes>", "ArchiveIo.patchAt", IO.ClosedStream)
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
        | NONE => (#close wr (); ioErr (path, "ArchiveIo.toFile", IO.BlockingNotSupported))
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
                if wrote <= 0 then ioErr (path, "ArchiveIo.writeSlice", Fail "short write")
                else go (off + wrote)
              end
        in
          go 0
        end

      fun writeFn sl =
        if !closed then ioErr (path, "ArchiveIo.writeSlice", IO.ClosedStream)
        else
          (writeAll sl;
           pos := IntInf.+ (!pos, IntInf.fromInt (Word8VectorSlice.length sl)))

      val seekAndWriteOpt =
        case setPosOpt of
          NONE => NONE
        | SOME setPos =>
            SOME (fn (off, sl) =>
              if !closed then ioErr (path, "ArchiveIo.patchAt", IO.ClosedStream)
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
         if !closed then ioErr ("<outstream>", "ArchiveIo.writeSlice", IO.ClosedStream)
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
         if !closed then ioErr ("<writer>", "ArchiveIo.writeSlice", IO.ClosedStream)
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
    | NONE => ioErr ("<archive-sink>", "ArchiveIo.patchAt", IO.RandomAccessNotSupported)

  fun flushSink (s : sink) : unit = #flushFn s ()
  fun closeSink (s : sink) : unit = #closeFn s ()

  fun copyRange {src : source, offset : IntInf.int, length : IntInf.int, dst : sink} : unit =
    let
      val () = if IntInf.< (offset, 0) orelse IntInf.< (length, 0) then raise Subscript else ()
      fun loop (off, rem) =
        if IntInf.<= (rem, 0) then ()
        else
          let
            val take = if IntInf.< (rem, IntInf.fromInt 65536) then IntInf.toInt rem else 65536
            val chunk = readExact (src, off, take)
          in
            writeBytes (dst, chunk);
            loop (IntInf.+ (off, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take))
          end
    in
      loop (offset, length)
    end

  fun withAtomicFile (targetPath : string) (f : sink -> 'a) : 'a =
    let
      val {dir, file} = OS.Path.splitDirFile targetPath
      val seq = !atomicSeq
      val () = atomicSeq := seq + 1
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val tmpName = "." ^ file ^ ".tmp." ^ pid ^ "." ^ Int.toString seq
      val tmpPath = if dir = "" then tmpName else OS.Path.joinDirFile {dir = dir, file = tmpName}
      val sink = toFile tmpPath
      val res =
        (let val r = f sink
         in
           flushSink sink;
           closeSink sink;
           OS.FileSys.rename {old = tmpPath, new = targetPath};
           r
         end)
        handle ex =>
          (closeSink sink handle _ => ();
           (OS.FileSys.remove tmpPath handle _ => ());
           raise ex)
    in
      res
    end
end
