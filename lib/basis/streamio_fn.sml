(* The functional streams of one element type (signature STREAM_IO).

   An instream is a position in a chain of segments that the reader fills in
   as they are wanted: each segment is a non-empty chunk or the end of the
   stream, and the chain goes on after an end of stream, because a file may
   grow. So two streams that share a segment read the same elements, and
   reading twice from one stream gives the same result twice. A segment
   records where it starts in the reader, when the reader tells positions;
   a position is the offset of an element, as for the files of the VM.

   An outstream buffers what the mode asks for and hands the rest to its
   writer. Two are not in STREAM_IO. One that mkOutstreamOver makes, for a
   standard stream, hands everything to the VM at once, whose buffer print
   shares, and asks the VM to flush where the mode says so. One that
   mkOutstreamFile makes, for a file the library opened, buffers in an array,
   which the VM knows of and writes (RuneFile.buffer). The writer of either,
   which getWriter returns, writes through.

   isNewline tells the element at which LINE_BUF flushes; "For binary
   streams, LINE_BUF mode should be treated as a synonym for BLOCK_BUF".

   Several fibers may use one stream. What the reader of an instream gives is
   read by one of them, and the others have it too, for a lock is held while
   a segment is filled in; an outstream's buffer is changed and written under
   a lock, so that each output is whole in it, but for the one whose buffer
   is the VM's, which takes each output whole by itself. A lock is held while
   its fiber waits for the file, and the others wait for the lock. A program
   that has spawned no fiber takes none (RuneLock). *)
functor RuneStreamIOFn (structure PIO : PRIM_IO
                        structure V : MONO_VECTOR where type elem = PIO.elem where type vector = PIO.vector
                        structure VS : MONO_VECTOR_SLICE where type elem = PIO.elem
                                       where type vector = PIO.vector where type slice = PIO.vector_slice
                        structure A : MONO_ARRAY where type elem = PIO.elem where type vector = PIO.vector
                        (* where a position lands after so many elements.
                           The positions of a reader are of any type, so the
                           one who knows them says how to count in them; with
                           NONE, filePosIn asks the reader instead, by
                           reading the elements again. *)
                        val advance : (PIO.pos * int -> PIO.pos) option
                        val isNewline : PIO.elem -> bool) =
struct
  type elem = PIO.elem
  type vector = PIO.vector
  type reader = PIO.reader
  type writer = PIO.writer
  type pos = PIO.pos

  fun ioError (name, function, cause) = raise IO.Io {name = name, function = function, cause = cause}
  (* the user's interrupt (Runtime.catchInterrupt), which is the program's
     and not the reader's, though it may come in a read *)
  val isInterrupt = _prim "rt_interrupt_is" : exn -> bool
  (* guarded (name, function) f x: f x, with what the reader or writer raises
     reported as the cause of Io ("the underlying exception is caught and
     propagated up as the cause component of the IO.Io exception value"),
     but the interrupt, which goes on as it is. *)
  fun guarded (name, function) f x =
    f x handle e as IO.Io _ => raise e | e => if isInterrupt e then raise e else ioError (name, function, e)

  (* ---- input ---- *)
  datatype segment = Unread | Chunk of vector * pos option * segment ref | Eos of pos option * segment ref

  (* The reader as given (for getReader) and with what augmentReader adds
     (for reading); active is false once the stream is truncated or closed. *)
  datatype instream = In of {segment : segment ref, offset : int, state : state}
  withtype state = {reader : reader, augmented : reader, active : bool ref, closed : bool ref, lock : RuneLock.lock}

  fun readerName (PIO.RD {name, ...}) = name
  (* here getPos: where the reader is, if it can tell; a reader that has
     getPos may still not know (a pipe), and then the chunk it reads next has
     no position. *)
  fun here (SOME getPos) = (SOME (getPos ()) handle _ => NONE)
    | here NONE = NONE

  (* The segment at s, read from the reader when it is not there yet. The
     stream of a truncated or closed stream ends there. *)
  fun force (s : segment ref, state : state, function) =
    case !s of
      Unread =>
        if !RuneLock.fibers then RuneLock.holding (#lock state, fn () => fill (s, state, function))
        else fill (s, state, function)
    | got => got
  and fill (s, {augmented, active, ...}, function) =
    case !s of
      Unread =>
        if not (!active) then (s := Eos (NONE, ref Unread); !s)
        else
          let
            val PIO.RD {readVec, getPos, chunkSize, name, ...} = augmented
            val p = here getPos
            val v =
              case readVec of
                SOME f => guarded (name, function) f (if chunkSize < 1 then 1 else chunkSize)
              | NONE => ioError (name, function, IO.BlockingNotSupported)
          in
            s := (if V.length v = 0 then Eos (p, ref Unread) else Chunk (v, p, ref Unread));
            !s
          end
    | got => got

  fun mkInstream (reader, v) =
    let
      val augmented = PIO.augmentReader reader
      val PIO.RD {getPos, ...} = augmented
      (* the elements of v were read from the reader just before it is at *)
      val start =
        if V.length v = 0 then NONE
        else case (getPos, advance) of
               (SOME f, SOME adv) => (SOME (adv (f (), ~(V.length v))) handle _ => NONE)
             | _ => NONE
      val first = ref (if V.length v = 0 then Unread else Chunk (v, start, ref Unread))
    in
      In {segment = first, offset = 0,
          state = {reader = reader, augmented = augmented, active = ref true, closed = ref false, lock = RuneLock.lock ()}}
    end

  (* "marks the stream closed, and closes the underlying reader"; "one can
     close a truncated or terminated string" *)
  fun closeIn (In {state = {reader = PIO.RD {close, name, ...}, active, closed, ...}, ...}) =
    if RuneLock.set closed then () else (active := false; guarded (name, "closeIn") close ())

  (* "marks the input stream f as truncated and returns the underlying reader
     along with any unconsumed data from its buffer. [...] The function raises
     the exception Io if f is closed or truncated." *)
  fun getReader (In {segment, offset, state = {reader, active, lock, ...}}) =
    let
      fun rest (s, off, acc) =
        case !s of
          Chunk (v, _, next) => rest (next, 0, VS.vector (VS.slice (v, off, NONE)) :: acc)
        | _ => V.concat (List.rev acc)
    in
      RuneLock.holding (lock, fn () =>
        if not (!active) then ioError (readerName reader, "getReader", IO.ClosedStream)
        else (active := false; (reader, rest (segment, offset, []))))
    end

  fun endOfStream (In {segment, offset, state}) =
    case force (segment, state, "endOfStream") of
      Chunk (v, _, next) =>
        if offset >= V.length v then endOfStream (In {segment = next, offset = 0, state = state}) else false
    | _ => true

  (* what is left of a chunk from offset: the chunk itself, not a copy, when
     that is all of it, for a vector does not change *)
  fun rest (v, offset) = if offset = 0 then v else VS.vector (VS.slice (v, offset, NONE))

  (* input: the rest of the chunk, or "" at the end of the stream, which it
     passes: "the stream f' is immediately past the next end-of-stream".
     inputFor is it for an operation made of it, whose name an Io gives. *)
  fun inputFor (strm as In {segment, offset, state}, function) =
    case force (segment, state, function) of
      Chunk (v, _, next) =>
        if offset >= V.length v then inputFor (In {segment = next, offset = 0, state = state}, function)
        else (rest (v, offset), In {segment = next, offset = 0, state = state})
    | Eos (_, next) => (V.fromList [], In {segment = next, offset = 0, state = state})
    | Unread => (V.fromList [], strm)
  fun input strm = inputFor (strm, "input")

  fun input1 (In {segment, offset, state}) =
    case force (segment, state, "input1") of
      Chunk (v, _, next) =>
        if offset >= V.length v then input1 (In {segment = next, offset = 0, state = state})
        else SOME (V.sub (v, offset), In {segment = segment, offset = offset + 1, state = state})
    | _ => NONE

  (* For the imperative streams (RuneImperativeIOFn) and inputLine, not in
     STREAM_IO: the chunk that has the next element, where that is in it, and
     the stream there, for the operation named; and that stream offset
     elements into its chunk. *)
  fun chunk (strm as In {segment, offset, state}, function) =
    case force (segment, state, function) of
      Chunk (v, _, next) =>
        if offset >= V.length v then chunk (In {segment = next, offset = 0, state = state}, function)
        else SOME (v, offset, strm)
    | _ => NONE
  fun past (In {segment, state, ...}, offset) = In {segment = segment, offset = offset, state = state}

  (* "If fewer than n elements are available before the next end-of-stream,
     it returns all of the elements up to that end-of-stream", and then the
     stream after it, as inputAll does (allAndN); n elements that end at an
     end-of-stream leave the stream before it. *)
  fun inputN (strm, n) =
    if n < 0 then raise Size
    else
      let
        fun go (strm as In {segment, offset, state}, left, acc) =
          if left = 0 then (V.concat (List.rev acc), strm)
          else
            case force (segment, state, "inputN") of
              Chunk (v, _, next) =>
                let val have = V.length v - offset
                in
                  if have <= 0 then go (In {segment = next, offset = 0, state = state}, left, acc)
                  else if have <= left then
                    go (In {segment = next, offset = 0, state = state}, left - have,
                        rest (v, offset) :: acc)
                  else
                    (V.concat (List.rev (VS.vector (VS.slice (v, offset, SOME left)) :: acc)),
                     In {segment = segment, offset = offset + left, state = state})
                end
            | Eos (_, next) => (V.concat (List.rev acc), In {segment = next, offset = 0, state = state})
            | Unread => (V.concat (List.rev acc), strm)
      in go (strm, n, []) end

  fun inputAll strm =
    let
      fun go (strm, acc) =
        let val (v, strm') = inputFor (strm, "inputAll")
        in if V.length v = 0 then (V.concat (List.rev acc), strm') else go (strm', v :: acc) end
    in go (strm, []) end

  (* What can be had without waiting: what has been read already, then what
     readVecNB gives, which the stream keeps ("Such a lookahead commits the
     stream to the characters read by readVecNB"), or else what the reader
     says it has. Where another fiber waits for the reader just now, there is
     nothing to be had of it. *)
  datatype looked = Filled | Has of int | Nothing
  fun canInput (In {segment, offset, state}, n) =
    if n < 0 then raise Size
    else if n = 0 then SOME 0
    else
      let
        val {augmented = PIO.RD {readVecNB, avail, getPos, chunkSize, name, ...}, active, lock, ...} = state
        fun look s =
          case !s of
            Unread =>
              (case readVecNB of
                 SOME f =>
                   let val p = here getPos
                   in
                     case guarded (name, "canInput") f (if chunkSize < 1 then 1 else chunkSize) of
                       NONE => Nothing
                     | SOME v => (s := (if V.length v = 0 then Eos (p, ref Unread) else Chunk (v, p, ref Unread)); Filled)
                   end
               | NONE => case guarded (name, "canInput") avail () of SOME k => Has k | NONE => Nothing)
          | _ => Filled
        fun ready (s, off, acc) =
          if acc >= n then SOME n
          else
            case !s of
              Chunk (v, _, next) => ready (next, 0, acc + V.length v - off)
            | Eos _ => SOME acc
            | Unread =>
                if not (!active) then SOME acc
                else
                  case RuneLock.trying (lock, fn () => look s, Nothing) of
                    Filled => ready (s, 0, acc)
                  | Has k => SOME (if k > n - acc then n else acc + k)
                  | Nothing => if acc = 0 then NONE else SOME acc
      in ready (segment, offset, 0) end

  (* "returns the primitive-level reader position that corresponds to the
     next element to be read from the buffered stream f. This raises the
     exception Io if the stream does not support the operation, or if f has
     been truncated." *)
  fun filePosIn (In {segment, offset, state = {augmented as PIO.RD {getPos, name, ...}, active, lock, ...}}) =
    if not (!active) then ioError (name, "filePosIn", IO.ClosedStream)
    else
      case (getPos, !segment) of
        (NONE, _) => ioError (name, "filePosIn", IO.RandomAccessNotSupported)
      | (_, Chunk (_, SOME p, _)) =>
          if offset = 0 then p
          else
            (case advance of
               SOME adv => adv (p, offset)
               (* No arithmetic on this position: put the reader back at the
                  start of the chunk, read the elements again, and ask it
                  where it is, as MLton's functor does. "This raises the
                  exception Io if the stream does not support the
                  operation": a reader without these three does not. *)
             | NONE =>
                 (case augmented of
                    PIO.RD {readVec = SOME readVec, getPos = SOME getPos, setPos = SOME setPos, ...} =>
                      RuneLock.holding (lock, guarded (name, "filePosIn")
                        (fn () =>
                           let
                             val was = getPos ()
                             (* readVec may give fewer than it is asked for *)
                             fun over 0 = getPos ()
                               | over k =
                                 case V.length (readVec k) of
                                   0 => raise Fail "the elements before the position are gone"
                                 | got => over (k - got)
                             val now = (setPos p; over offset) handle e => (setPos was; raise e)
                           in setPos was; now end))
                  | _ => ioError (name, "filePosIn", IO.RandomAccessNotSupported)))
      | (_, Eos (SOME p, _)) => p
      | (SOME f, Unread) => guarded (name, "filePosIn") f ()
      | _ => ioError (name, "filePosIn", IO.RandomAccessNotSupported)

  (* ---- output ---- *)
  datatype status = Active | Terminated | Closed
  (* device: what is behind the stream.
     Vm, a file whose buffer is the VM's (mkOutstreamOver): its write
     answers what the writer would raise, as the cause of the Io that output
     raises, rather than raising it, so that an output pushes no handler
     (docs/plans/performance.md, M5: output1 was 37 times MLton); its put
     does the same for one element, which output1 hands it with no vector
     made (ir-and-optimization M10: output1 was 23.7 times MLton).
     File, a file whose buffer is the stream's (mkOutstreamFile): elements 0
     to !waiting - 1 of the array wait to be written, and an output adds to
     them and looks no further as long as !waiting stays within !room: the
     array's length in BLOCK_BUF, and ~1 where every output has to look, in
     another mode, once the stream is terminated or closed, or once the
     program has spawned a fiber, when every output takes the lock. The VM
     knows of room too, and makes it ~1 at the first spawn. Its write is
     past the buffer, and its flush writes the buffer.
     Writer, a program's own writer: the stream keeps vectors in buffer, and
     after them the first count elements of few, which output1 gave. *)
  datatype device =
    Vm of {write : vector -> exn option, put : elem -> exn option, flush : unit -> unit}
  | File of {array : A.array, waiting : int ref, room : int ref, write : vector -> exn option, flush : unit -> exn option}
  | Writer of {few : A.array option ref, count : int ref}
  datatype outstream =
    Out of {writer : writer, augmented : writer, mode : IO.buffer_mode ref,
            buffer : vector list ref, buffered : int ref, status : status ref,
            device : device, held : int option ref, lock : RuneLock.lock}
  type out_pos = {stream : outstream, position : pos}

  fun writerName (PIO.WR {name, ...}) = name

  (* writeAll (writer, v, function): all of v; "If flushing finds that it can
     do only a partial write [...], then the stream function must adjust the
     stream's buffer for the items written and then try again." A writer is
     to block "until at least one element is accepted": one that takes none
     cannot, and would be tried for ever. *)
  fun writeAll (PIO.WR {writeVec, name, ...}, v, function) =
    case writeVec of
      NONE => ioError (name, function, IO.BlockingNotSupported)
    | SOME f =>
        let
          fun go i =
            if i >= V.length v then ()
            else
              case guarded (name, function) f (VS.slice (v, i, NONE)) of
                0 => ioError (name, function, IO.BlockingNotSupported)
              | k => go (i + k)
        in go 0 end

  (* the elements of few among the vectors *)
  fun gather (Out {device = Writer {few = ref (SOME a), count}, buffer, ...}) =
        if !count = 0 then ()
        else (buffer := (if !count = A.length a then A.vector a else V.tabulate (!count, fn i => A.sub (a, i))) :: !buffer; count := 0)
    | gather _ = ()

  (* What the buffer holds goes to the writer; it is emptied first, so that
     nothing is written twice if the writer fails. A stream with an empty
     buffer has nothing for RuneExit to flush. *)
  fun flushBuffer (strm as Out {augmented, buffer, buffered, held, ...}, function) =
    (gather strm;
     case !buffer of
       [] => ()
     | chunks =>
         (buffer := []; buffered := 0;
          case !held of SOME id => (RuneExit.release id; held := NONE) | NONE => ();
          writeAll (augmented, V.concat (List.rev chunks), function)))

  fun flushAll (strm as Out {device, writer, ...}, function) =
    case device of
      Vm {flush, ...} => guarded (writerName writer, function) flush ()
    | File {flush, ...} => (case flush () of NONE => () | SOME cause => ioError (writerName writer, function, cause))
    | Writer _ => flushBuffer (strm, function)

  fun mkOutstreamWith (writer, mode, device) =
    Out {writer = writer, augmented = PIO.augmentWriter writer, mode = ref mode, buffer = ref [],
         buffered = ref 0, status = ref Active, device = device, held = ref NONE, lock = RuneLock.lock ()}
  fun mkOutstream (writer, mode) = mkOutstreamWith (writer, mode, Writer {few = ref NONE, count = ref 0})
  (* A stream over a file of the VM: write hands a vector to the VM, put an
     element, flush makes the VM write what it holds. Not in STREAM_IO. *)
  fun mkOutstreamOver (writer, mode, device) = mkOutstreamWith (writer, mode, Vm device)
  (* every output to look first, or not, as the mode and the status say *)
  fun setRoom (Out {device = File {array, room, ...}, mode, status, ...}) =
        room := (if !status = Active andalso !mode = IO.BLOCK_BUF andalso not (!RuneLock.fibers) then A.length array else ~1)
    | setRoom _ = ()
  (* A stream over a file with a buffer of its own, the array; waiting and
     room are what the VM was told of with it. Not in STREAM_IO. *)
  fun mkOutstreamFile (writer, mode, file) =
    let val strm = mkOutstreamWith (writer, mode, File file) in setRoom strm; strm end
  (* f () by one fiber at a time, but of a stream whose buffer is the VM's *)
  fun alone (Out {device = Vm _, ...}, f) = f ()
    | alone (Out {lock, ...}, f) = RuneLock.holding (lock, f)

  fun hasNewline v = V.exists isNewline v

  (* an output to a file whose buffer is the VM's *)
  fun outputOver (Out {writer, mode, status, ...}, {write, put = _, flush}, v, function) =
    if !status <> Active then ioError (writerName writer, function, IO.ClosedStream)
    else
      ((case write v of NONE => () | SOME cause => ioError (writerName writer, function, cause));
       case !mode of
         IO.NO_BUF => guarded (writerName writer, function) flush ()
       | IO.LINE_BUF => if hasNewline v then guarded (writerName writer, function) flush () else ()
       | IO.BLOCK_BUF => ())

  (* the stream has something for RuneExit to flush *)
  fun hold (strm as Out {held, ...}) =
    case !held of
      NONE => held := SOME (RuneExit.hold (fn () => flushBuffer (strm, "flushOut")))
    | SOME _ => ()

  (* an output to another, by the one fiber that has the stream's lock *)
  fun outputInto (strm as Out {writer, augmented, mode, buffer, buffered, status, device, ...}, v, function) =
    if !status <> Active then ioError (writerName writer, function, IO.ClosedStream)
    else
      case device of
        Vm over => outputOver (strm, over, v, function)
      | File {array, waiting, write, ...} =>
          let
            val n = V.length v
            fun done NONE = () | done (SOME cause) = ioError (writerName writer, function, cause)
          in
            if !waiting + n > A.length array then flushAll (strm, function) else ();
            if n >= A.length array then done (write v)
            else (A.copyVec {src = v, dst = array, di = !waiting}; waiting := !waiting + n);
            case !mode of
              IO.NO_BUF => flushAll (strm, function)
            | IO.LINE_BUF => if hasNewline v then flushAll (strm, function) else ()
            | IO.BLOCK_BUF => ()
          end
      | Writer _ =>
          let
            val PIO.WR {chunkSize, ...} = augmented
            fun keep () = (gather strm; buffer := v :: !buffer; buffered := !buffered + V.length v; hold strm)
          in
            case !mode of
              IO.NO_BUF => (flushBuffer (strm, function); writeAll (augmented, v, function))
            | IO.LINE_BUF => (keep (); if hasNewline v orelse !buffered >= chunkSize then flushBuffer (strm, function) else ())
            | IO.BLOCK_BUF => (keep (); if !buffered >= chunkSize then flushBuffer (strm, function) else ())
          end
  fun outputWith (strm, v, function) =
    if !RuneLock.fibers then alone (strm, fn () => outputInto (strm, v, function)) else outputInto (strm, v, function)
  (* one element into the array of a stream on a file, by the same *)
  fun output1Into (strm as Out {writer, mode, status, ...}, array, waiting, e) =
    if !status <> Active then ioError (writerName writer, "output1", IO.ClosedStream)
    else
      (if !waiting >= A.length array then flushAll (strm, "output1") else ();
       A.update (array, !waiting, e);
       waiting := !waiting + 1;
       case !mode of
         IO.NO_BUF => flushAll (strm, "output1")
       | IO.LINE_BUF => if isNewline e then flushAll (strm, "output1") else ()
       | IO.BLOCK_BUF => ())

  (* one into few, by the same, where nothing is to be written for it *)
  fun output1Few (strm as Out {augmented = PIO.WR {chunkSize, ...}, mode, status, buffered, ...}, few, count, e) =
    if !status <> Active orelse !mode = IO.NO_BUF orelse (!mode = IO.LINE_BUF andalso isNewline e) then
      outputInto (strm, V.fromList [e], "output1")
    else
      let
        val a =
          case !few of
            SOME a => a
          | NONE => let val a = A.array (Int.max (1, Int.min (chunkSize, 4096)), e) in few := SOME a; a end
      in
        if !count >= A.length a then gather strm else ();
        A.update (a, !count, e);
        count := !count + 1;
        buffered := !buffered + 1;
        hold strm;
        if !buffered >= chunkSize then flushBuffer (strm, "output1") else ()
      end

  fun output (strm as Out {device, ...}, v) =
    case device of
      File {array, waiting, room, ...} =>
        let val at = !waiting val next = at + V.length v
        in
          if next <= !room then (A.copyVec {src = v, dst = array, di = at}; waiting := next)
          else outputWith (strm, v, "output")
        end
    | Vm over => outputOver (strm, over, v, "output")
    | Writer _ => outputWith (strm, v, "output")
  (* a stream over a file of the VM hands the element to the VM as it is *)
  fun output1 (strm as Out {writer, mode, status, device, ...}, e) =
    case device of
      File {array, waiting, room, ...} =>
        let val at = !waiting
        in
          if at < !room then (A.update (array, at, e); waiting := at + 1)
          else if !RuneLock.fibers then alone (strm, fn () => output1Into (strm, array, waiting, e))
          else output1Into (strm, array, waiting, e)
        end
    | Vm {put, flush, ...} =>
        if !status <> Active then ioError (writerName writer, "output1", IO.ClosedStream)
        else
          ((case put e of NONE => () | SOME cause => ioError (writerName writer, "output1", cause));
           case !mode of
             IO.NO_BUF => guarded (writerName writer, "output1") flush ()
           | IO.LINE_BUF => if isNewline e then guarded (writerName writer, "output1") flush () else ()
           | IO.BLOCK_BUF => ())
    | Writer {few, count} =>
        if !RuneLock.fibers then alone (strm, fn () => output1Few (strm, few, count, e)) else output1Few (strm, few, count, e)

  (* "flushes any output in f's buffer to the underlying writer; it is a
     no-op on terminated streams" *)
  fun flushOut (strm as Out {status, ...}) =
    alone (strm, fn () => if !status = Active then flushAll (strm, "flushOut") else ())

  (* "flushes f's buffers, marks the stream closed, and closes the underlying
     writer. This operation has no effect if f is already closed. Note that
     if f is terminated, no flushing will occur." A failed flush leaves the
     stream open. *)
  fun closeOut (strm as Out {writer = PIO.WR {close, name, ...}, status, ...}) =
    alone (strm, fn () =>
      case !status of
        Closed => ()
      | Terminated => (status := Closed; guarded (name, "closeOut") close ())
      | Active => (flushAll (strm, "closeOut"); status := Closed; setRoom strm; guarded (name, "closeOut") close ()))

  (* "Setting the buffer mode to IO.NO_BUF causes any buffered output to be
     flushed. [...] Switching the mode between IO.LINE_BUF and IO.BLOCK_BUF
     should not cause flushing." *)
  fun setBufferMode (strm as Out {mode, status, ...}, m) =
    alone (strm, fn () =>
      (if m = IO.NO_BUF andalso !status = Active then flushAll (strm, "setBufferMode") else ();
       mode := m; setRoom strm))
  fun getBufferMode (Out {mode, ...}) = !mode

  (* "flushes the stream f, marks it as being terminated and returns the
     underlying writer and the stream's buffer mode. This raises the
     exception Io if f is closed, or if the flushing fails." *)
  fun getWriter (strm as Out {writer, mode, status, ...}) =
    alone (strm, fn () =>
      case !status of
        Closed => ioError (writerName writer, "getWriter", IO.ClosedStream)
      | Terminated => (writer, !mode)
      | Active => (flushAll (strm, "getWriter"); status := Terminated; setRoom strm; (writer, !mode)))

  (* "This raises the exception Io if the stream does not support the
     operation, if any implicit flushing fails, or if f is terminated." *)
  fun getPosOut (strm as Out {writer = PIO.WR {getPos, name, ...}, status, ...}) =
    alone (strm, fn () =>
      if !status <> Active then ioError (name, "getPosOut", IO.ClosedStream)
      else
        case getPos of
          SOME f => (flushAll (strm, "getPosOut"); {stream = strm, position = guarded (name, "getPosOut") f ()})
        | NONE => ioError (name, "getPosOut", IO.RandomAccessNotSupported))

  (* "flushes the output buffer of the stream underlying opos, sets the
     current position of the stream to the position recorded in opos, and
     returns the stream" *)
  fun setPosOut {stream = strm as Out {writer = PIO.WR {setPos, name, ...}, status, ...}, position} =
    alone (strm, fn () =>
      if !status <> Active then ioError (name, "setPosOut", IO.ClosedStream)
      else
        case setPos of
          SOME f => (flushAll (strm, "setPosOut"); guarded (name, "setPosOut") f position; strm)
        | NONE => ioError (name, "setPosOut", IO.RandomAccessNotSupported))

  fun filePosOut ({position, ...} : out_pos) = position
end
