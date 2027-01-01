(* BinIO: the imperative binary streams (signature BIN_IO).

   Implements: BIN_IO

   Implements: IMPERATIVE_IO *)
structure BinIO =
struct
  (* "For binary streams, LINE_BUF mode should be treated as a synonym for
     BLOCK_BUF": no element is a newline.

     Implements: STREAM_IO where type vector = Word8Vector.vector where type
     elem = Word8.word where type reader = BinPrimIO.reader where type writer
     = BinPrimIO.writer where type pos = Position.int *)
  structure StreamIO =
    RuneStreamIOFn (structure PIO = BinPrimIO structure V = Word8Vector structure VS = Word8VectorSlice
                    structure A = Word8Array
                    val advance = SOME (fn (p, n) => Position.+ (p, Position.fromInt n))
                    val isNewline = fn (_ : Word8.word) => false)

  structure Imperative = RuneImperativeIOFn (structure SIO = StreamIO structure V = Word8Vector
                                             val chunk = StreamIO.chunk val past = StreamIO.past)

  type vector = Word8Vector.vector
  type elem = Word8.word
  type instream = Imperative.instream
  type outstream = Imperative.outstream

  val input = Imperative.input
  fun input1 strm = Imperative.input1With (RuneFile.zeroByte, strm)   (* no word constant: another compiler refuses one here *)
  val inputN = Imperative.inputN
  val inputAll = Imperative.inputAll
  val canInput = Imperative.canInput
  val lookahead = Imperative.lookahead
  val closeIn = Imperative.closeIn
  val endOfStream = Imperative.endOfStream
  val output = Imperative.output
  val output1 = Imperative.output1
  val flushOut = Imperative.flushOut
  val closeOut = Imperative.closeOut
  val getPosOut = Imperative.getPosOut
  val setPosOut = Imperative.setPosOut
  val mkInstream = Imperative.mkInstream
  val getInstream = Imperative.getInstream
  val setInstream = Imperative.setInstream
  val mkOutstream = Imperative.mkOutstream
  val getOutstream = Imperative.getOutstream
  val setOutstream = Imperative.setOutstream

  local
    fun closedIo (name, function) = raise IO.Io {name = name, function = function, cause = IO.ClosedStream}
    (* The file counts bytes in ints; a position of BinPrimIO is a Position.int. *)
    fun positions (fd, name, closed) =
      let
        val ({getPos, setPos, endPos, verifyPos}, remember) = RuneFile.positions (fd, name, closed)
        fun out f = fn () => Position.fromInt (f ())
      in
        ({getPos = Option.map out getPos,
          setPos = Option.map (fn f => fn p => f (Position.toInt p)) setPos,
          endPos = Option.map out endPos,
          verifyPos = Option.map out verifyPos}, remember)
      end
    (* The reader and the writer of a file of the VM, as in TextIO: the
       positions of the file when it has them; the writer writes through, the
       stream buffers in an array that the VM writes when the run ends. *)
    fun reader (fd, name) =
      let
        val closed = ref false
        val ({getPos, setPos, endPos, verifyPos}, remember) = positions (fd, name, closed)
        fun readVec n = if !closed then closedIo (name, "readVec") else Word8Vector.fromString (RuneFile.readVec fd n)
        val {readVecNB, block, canInput} = RuneFile.readsNB (fd, name, closed)
      in
        BinPrimIO.RD {name = name, chunkSize = RuneFile.chunkSize,
                      readVec = SOME readVec, readArr = NONE,
                      readVecNB = Option.map (fn f => Option.map Word8Vector.fromString o f) readVecNB, readArrNB = NONE,
                      block = block, canInput = canInput,
                      avail = fn () => if !closed then closedIo (name, "avail") else RuneFile.avail fd (),
                      getPos = getPos, setPos = setPos, endPos = endPos, verifyPos = verifyPos,
                      close = fn () => if !closed then () else (remember (); if RuneLock.set closed then () else RuneFile.close fd ()),
                      ioDesc = SOME (RuneIODesc.FD (RuneFile.descriptor fd))}
      end
    fun writer (fd, name) =
      let
        val closed = ref false
        val ({getPos, setPos, endPos, verifyPos}, remember) = positions (fd, name, closed)
        (* what writeString would raise, as the answer (the stream's device) *)
        fun write v = if !closed then closedIo (name, "writeVec") else RuneFile.write (fd, Word8Vector.toString v)
        fun writeVec sl =
          let val v = Word8VectorSlice.vector sl
          in (case write v of NONE => () | SOME e => raise e); RuneFile.flush fd (); Word8Vector.length v end
        val {writeVecNB, block, canOutput} = RuneFile.writesNB (fd, name, closed)
      in
        (BinPrimIO.WR {name = name, chunkSize = RuneFile.chunkSize,
                       writeVec = SOME writeVec, writeArr = NONE,
                       writeVecNB = Option.map (fn f => f o Word8Vector.toString o Word8VectorSlice.vector) writeVecNB,
                       writeArrNB = NONE, block = block, canOutput = canOutput,
                       getPos = getPos, setPos = setPos, endPos = endPos, verifyPos = verifyPos,
                       close = fn () => if !closed then () else (remember (); if RuneLock.set closed then () else RuneFile.close fd ()),
                       ioDesc = SOME (RuneIODesc.FD (RuneFile.descriptor fd))},
         write)
      end
    fun outstreamOf (fd, name) =
      let
        val (w, write) = writer (fd, name)
        val array = Word8Array.array (RuneFile.chunkSize, RuneFile.zeroByte)
        val waiting = ref 0 and room = ref ~1
      in
        RuneFile.buffer (fd, Word8Array.bytes array, waiting, room);
        mkOutstream (StreamIO.mkOutstreamFile (w, IO.BLOCK_BUF, {array = array, waiting = waiting, room = room, write = write,
                                                                 flush = RuneFile.flushed fd}))
      end
  in
    fun openIn name =
      mkInstream (StreamIO.mkInstream (reader (RuneFile.open' ("openIn", 0) name, name), Word8Vector.fromList []))
    fun openOut name =
      outstreamOf (RuneFile.open' ("openOut", 1) name, name)
    fun openAppend name =
      outstreamOf (RuneFile.open' ("openAppend", 2) name, name)
  end
end
