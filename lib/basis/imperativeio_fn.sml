(* The imperative streams of one element type: a cell holding a functional
   stream, which every operation replaces by what it has left (signature
   IMPERATIVE_IO).

   Several fibers may read one stream: what an operation has left takes the
   place of the stream it began from and of no other, and where another fiber
   has read meanwhile, the operation is done again from where that one
   stopped. The functional stream keeps what was read, so each element is
   given once, and an operation gives what is one piece of the stream.

   chunk (s, function) is, of a stream that is made of chunks and has one left,
   the chunk that it is in, where in it, and the stream itself there, and an Io
   of it names that function; past (s, i) is that stream i elements into the
   chunk. *)
functor RuneImperativeIOFn (structure SIO : STREAM_IO
                            structure V : MONO_VECTOR where type elem = SIO.elem
                                           where type vector = SIO.vector
                            val chunk : SIO.instream * string -> (SIO.vector * int * SIO.instream) option
                            val past : SIO.instream * int -> SIO.instream) =
struct
  type elem = SIO.elem
  type vector = SIO.vector
  structure StreamIO = SIO

  (* Abstract, as the specification has them: a program cannot write = between
     two streams, though they are cells. *)
  abstype instream = InStream of rest ref
  and outstream = OutStream of SIO.outstream ref
  (* What is left of a stream: a functional stream, or, where input1 reads,
     what its chunk holds from next on and what follows that, so that an
     element costs no stream of its own. next moves only while the program has
     no fiber but one; after that a Within is as good as a Stream, and is
     replaced by one. *)
  and rest = Stream of SIO.instream | Within of {chunk : vector, next : int ref, stream : SIO.instream}
  with
    fun left (Stream s) = s
      | left (Within {next, stream, ...}) = past (stream, !next)
    fun mkInstream s = InStream (ref (Stream s))
    fun getInstream (InStream r) = left (!r)
    fun setInstream (InStream r, s) = r := Stream s
    fun mkOutstream s = OutStream (ref s)
    (* "flushes strm and returns the underlying StreamIO output stream" *)
    fun getOutstream (OutStream r) = (SIO.flushOut (!r); !r)
    (* "flushes the stream underlying strm, and then assigns a new low-level
       stream strm' to it" *)
    fun setOutstream (OutStream r, s) = (SIO.flushOut (!r); r := s)

    (* f gives a value and the stream after it *)
    fun shared (InStream r, f) = RuneLock.change (r, fn rest => let val (v, s) = f (left rest) in (Stream s, v) end)
    fun input (strm as InStream r) =
      if !RuneLock.fibers then shared (strm, SIO.input)
      else let val (v, s) = SIO.input (left (!r)) in r := Stream s; v end
    fun inputN (strm as InStream r, n) =
      if !RuneLock.fibers then shared (strm, fn s => SIO.inputN (s, n))
      else let val (v, s) = SIO.inputN (left (!r), n) in r := Stream s; v end
    fun inputAll (strm as InStream r) =
      if !RuneLock.fibers then shared (strm, SIO.inputAll)
      else let val (v, s) = SIO.inputAll (left (!r)) in r := Stream s; v end

    (* "After a call to input1 returning NONE to indicate an end-of-stream, the
       input stream should be positioned after the end-of-stream", as
       StreamIO.inputN (f, 1) leaves it. *)
    fun input1 strm =
      shared (strm, fn s => case SIO.input1 s of SOME (e, s) => (SOME e, s) | NONE => (NONE, #2 (SIO.inputN (s, 1))))
    (* The same, for who has an element, any one, to give in the place of none:
       so there is one place that makes the option, and who takes it apart at
       once has none made. *)
    fun input1With (any, InStream r) =
      let
        fun one s = case SIO.input1 s of SOME (e, s) => (true, e, s) | NONE => (false, any, #2 (SIO.inputN (s, 1)))
        fun taken () =
          let
            val t = RuneLock.ticket r
            val (some, e, s) = one (left (RuneLock.value t))
          in if RuneLock.swap (r, t, Stream s) then (some, e) else taken () end
        fun next () =
          let val s = left (!r)
          in
            case chunk (s, "input1") of
              SOME (v, i, stream) => (r := Within {chunk = v, next = ref (i + 1), stream = stream}; (true, V.sub (v, i)))
            | NONE => let val (some, e, s) = one s in r := Stream s; (some, e) end
          end
        val (some, e) =
          if !RuneLock.fibers then taken ()
          else
            case !r of
              Within {chunk = v, next = at, ...} =>
                let val i = !at in if i < V.length v then (at := i + 1; (true, V.sub (v, i))) else next () end
            | Stream _ => next ()
      in if some then SOME e else NONE end

    (* where the piece that input1 is in has more, that is the answer *)
    fun lookahead (InStream r) =
      let fun after s = case SIO.input1 s of SOME (e, _) => SOME e | NONE => NONE
      in
        case !r of
          Within {chunk = v, next, stream} => let val i = !next in if i < V.length v then SOME (V.sub (v, i)) else after (past (stream, i)) end
        | Stream s => after s
      end

    fun canInput (InStream r, n) = SIO.canInput (left (!r), n)

    (* "closeIn must also replace the functional stream with an empty stream":
       what was read ahead is dropped, also where the reader's close raises.
       After StreamIO.closeIn, the stream ends where what was read ahead ends. *)
    fun closeIn (strm as InStream r) =
      let
        fun drain s =
          let val (v, s') = SIO.input s
          in if V.length v = 0 andalso SIO.endOfStream s' then s' else drain s' end
        fun dropped () = shared (strm, fn s => ((), drain s))
      in SIO.closeIn (left (!r)) handle e => (dropped (); raise e); dropped () end
    fun endOfStream (InStream r) =
      case !r of
        Within {chunk = v, next, stream} => let val i = !next in i >= V.length v andalso SIO.endOfStream (past (stream, i)) end
      | Stream s => SIO.endOfStream s

    fun output (OutStream r, v) = SIO.output (!r, v)
    fun output1 (OutStream r, e) = SIO.output1 (!r, e)
    fun flushOut (OutStream r) = SIO.flushOut (!r)
    fun closeOut (OutStream r) = SIO.closeOut (!r)
    fun getPosOut (OutStream r) = SIO.getPosOut (!r)
    fun setPosOut (OutStream r, p) = r := SIO.setPosOut p
  end
end
