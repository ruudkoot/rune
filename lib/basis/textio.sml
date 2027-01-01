(* TextIO: text files and the standard streams, read and written a
   character, a line or a string at a time: the imperative text streams of
   TEXT_IO.

   Implements: TEXT_IO where type StreamIO.vector = CharVector.vector where
   type StreamIO.elem = Char.char where type StreamIO.substring =
   Substring.substring where type StreamIO.reader = TextPrimIO.reader where
   type StreamIO.writer = TextPrimIO.writer where type StreamIO.pos =
   TextPrimIO.pos

   Implements: IMPERATIVE_IO *)
structure TextIO =
struct
  local
    structure SI =
      RuneStreamIOFn (structure PIO = TextPrimIO structure V = CharVector structure VS = CharVectorSlice
                      structure A = CharArray
                      val advance = SOME RuneTextPos.advance
                      val isNewline = fn c => c = #"\n")
  in
    (* TextIO.StreamIO: the functional text streams under `TextIO`, with the
       operations on lines and substrings of TEXT_STREAM_IO.

       Implements: TEXT_STREAM_IO where type vector = CharVector.vector where
       type elem = Char.char where type substring = Substring.substring where
       type reader = TextPrimIO.reader where type writer = TextPrimIO.writer
       where type pos = TextPrimIO.pos

       Implements: STREAM_IO *)
    structure StreamIO =
    struct
      open SI

      type substring = Substring.substring

      (* "ln returns all characters from the current position up to and
         including the next newline (#"\n") character. If it detects an
         end-of-stream before the next newline, it returns the characters
         read appended with a newline. [...] If the current stream position
         is the end-of-stream, then it returns NONE." The line that ends at
         an end-of-stream leaves the stream after it. *)
      fun inputLine strm =
        let
          (* the place after the first newline from i, or 0 *)
          fun after (v, i) =
            if i >= size v then 0 else if String.sub (v, i) = #"\n" then i + 1 else after (v, i + 1)
          fun go (strm, acc) =
            case chunk (strm, "inputLine") of
              NONE =>
                (case acc of
                   [] => NONE
                 | _ => SOME (String.concat (List.rev ("\n" :: acc)), #2 (input strm)))
            | SOME (v, i, strm) =>
                case after (v, i) of
                  0 => go (past (strm, size v), String.extract (v, i, NONE) :: acc)
                | k =>
                    let val l = String.extract (v, i, SOME (k - i))
                    in SOME (case acc of [] => l | _ => String.concat (List.rev (l :: acc)), past (strm, k)) end
        in go (strm, []) end

      (* "This is equivalent to: output (strm, Substring.string ss)" *)
      fun outputSubstr (strm, ss) = output (strm, Substring.string ss)
    end
  end

  structure Imperative = RuneImperativeIOFn (structure SIO = StreamIO structure V = CharVector
                                             val chunk = StreamIO.chunk val past = StreamIO.past)

  type vector = string
  type elem = char
  type substring = Substring.substring
  type instream = Imperative.instream
  type outstream = Imperative.outstream

  val input = Imperative.input
  fun input1 strm = Imperative.input1With (#"\000", strm)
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
    (* The file counts bytes; a position of TextPrimIO is abstract. *)
    fun positions (fd, name, closed) =
      let
        val ({getPos, setPos, endPos, verifyPos}, remember) = RuneFile.positions (fd, name, closed)
        fun out f = fn () => RuneTextPos.fromInt (f ())
      in
        ({getPos = Option.map out getPos,
          setPos = Option.map (fn f => fn p => f (RuneTextPos.toInt p)) setPos,
          endPos = Option.map out endPos,
          verifyPos = Option.map out verifyPos}, remember)
      end
    (* A file of the VM as a reader, with the positions of the file when it
       has them; "Further operations on the reader (besides close and
       getPos) raise" Io with the cause ClosedStream. *)
    fun reader (fd, name) =
      let
        val closed = ref false
        val ({getPos, setPos, endPos, verifyPos}, remember) = positions (fd, name, closed)
        fun readVec n = if !closed then closedIo (name, "readVec") else RuneFile.readVec fd n
        val {readVecNB, block, canInput} = RuneFile.readsNB (fd, name, closed)
      in
        TextPrimIO.RD {name = name, chunkSize = RuneFile.chunkSize,
                       readVec = SOME readVec, readArr = NONE,
                       readVecNB = readVecNB, readArrNB = NONE, block = block, canInput = canInput,
                       avail = fn () => if !closed then closedIo (name, "avail") else RuneFile.avail fd (),
                       getPos = getPos, setPos = setPos, endPos = endPos, verifyPos = verifyPos,
                       close = fn () => if !closed then () else (remember (); if RuneLock.set closed then () else RuneFile.close fd ()),
                       ioDesc = SOME (RuneIODesc.FD (RuneFile.descriptor fd))}
      end
    (* A file of the VM as a writer, which writes through, and what the
       stream over it writes with (streamio_fn.sml, device). *)
    fun writer (fd, name) =
      let
        val closed = ref false
        val ({getPos, setPos, endPos, verifyPos}, remember) = positions (fd, name, closed)
        (* what writeString would raise, as the answer (the stream's device) *)
        fun write s = if !closed then closedIo (name, "writeVec") else RuneFile.write (fd, s)
        fun put c = if !closed then closedIo (name, "writeVec") else RuneFile.put (fd, c)
        fun writeVec sl =
          let val s = CharVectorSlice.vector sl
          in (case write s of NONE => () | SOME e => raise e); RuneFile.flush fd (); size s end
        val {writeVecNB, block, canOutput} = RuneFile.writesNB (fd, name, closed)
      in
        (TextPrimIO.WR {name = name, chunkSize = RuneFile.chunkSize,
                        writeVec = SOME writeVec, writeArr = NONE,
                        writeVecNB = Option.map (fn f => f o CharVectorSlice.vector) writeVecNB, writeArrNB = NONE,
                        block = block, canOutput = canOutput,
                        getPos = getPos, setPos = setPos, endPos = endPos, verifyPos = verifyPos,
                        close = fn () => if !closed then () else (remember (); if RuneLock.set closed then () else RuneFile.close fd ()),
                        ioDesc = SOME (RuneIODesc.FD (RuneFile.descriptor fd))},
         {write = write, put = put, flush = RuneFile.flush fd})
      end
    fun instreamOf (fd, name) = mkInstream (StreamIO.mkInstream (reader (fd, name), ""))
    (* "When opening a stream for writing, the stream will be block buffered
       by default, unless the underlying file is associated with an
       interactive or terminal device (i.e., the kind of the underlying
       iodesc is OS.IO.Kind.tty), in which case the stream will be line
       buffered." The VM keeps the block of a standard stream, and the stream
       nothing, so that what a program writes through print and through a
       stream reaches the file in the order it was written; the stream keeps
       the block of a file it opened, in an array that the VM writes when the
       run ends (RuneFile.buffer). *)
    fun modeOf fd =
      (if RuneIODesc.kind (RuneIODesc.FD (RuneFile.descriptor fd)) = RuneIODesc.Kind.tty then IO.LINE_BUF
       else IO.BLOCK_BUF)
      handle _ => IO.BLOCK_BUF
    fun standardOut (fd, name, mode) =
      let val (w, device) = writer (fd, name)
      in mkOutstream (StreamIO.mkOutstreamOver (w, mode, device)) end
    fun outstreamOf (fd, name) =
      let
        val (w, {write, ...}) = writer (fd, name)
        val array = CharArray.array (RuneFile.chunkSize, #"\000")
        val waiting = ref 0 and room = ref ~1
      in
        RuneFile.buffer (fd, CharArray.bytes array, waiting, room);
        mkOutstream (StreamIO.mkOutstreamFile (w, modeOf fd, {array = array, waiting = waiting, room = room, write = write,
                                                              flush = RuneFile.flushed fd}))
      end
  in
    fun openIn name = instreamOf (RuneFile.open' ("openIn", 0) name, name)
    fun openOut name = outstreamOf (RuneFile.open' ("openOut", 1) name, name)
    fun openAppend name = outstreamOf (RuneFile.open' ("openAppend", 2) name, name)
    fun openString s = mkInstream (StreamIO.mkInstream (TextPrimIO.openVector s, ""))

    val stdIn = instreamOf (0, "<stdIn>")
    val stdOut = standardOut (1, "<stdOut>", modeOf 1)
    (* "stdErr is initially unbuffered" *)
    val stdErr = standardOut (2, "<stdErr>", IO.NO_BUF)
  end

  fun inputLine strm =
    let
      (* "" for none, which no line is *)
      val l =
        if !RuneLock.fibers then Imperative.shared (strm, fn s => getOpt (StreamIO.inputLine s, ("", s)))
        else case StreamIO.inputLine (getInstream strm) of SOME (l, s) => (setInstream (strm, s); l) | NONE => ""
    in if size l = 0 then NONE else SOME l end

  fun outputSubstr (strm, ss) = output (strm, Substring.string ss)

  (* "print s = (output (stdOut, s); flushOut stdOut)" *)
  fun print s = (output (stdOut, s); flushOut stdOut)
  val () = RunePrint.print := print

  (* The scanner reads from the functional stream and the imperative one is
     left where it stopped. *)
  fun scanStream scan strm =
    Imperative.shared (strm, fn s => case scan StreamIO.input1 s of SOME (v, rest) => (SOME v, rest) | NONE => (NONE, s))
end
