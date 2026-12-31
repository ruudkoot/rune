(* The imperative streams of one element type: a cell holding a functional
   stream, which every operation replaces by what it has left (signature
   IMPERATIVE_IO).

   Several fibers may read one stream: what an operation has left takes the
   place of the stream it began from and of no other, and where another fiber
   has read meanwhile, the operation is done again from where that one
   stopped. The functional stream keeps what was read, so each element is
   given once, and an operation gives what is one piece of the stream. *)
functor RuneImperativeIOFn (structure SIO : STREAM_IO
                            structure V : MONO_VECTOR where type elem = SIO.elem
                                           where type vector = SIO.vector) =
struct
  type elem = SIO.elem
  type vector = SIO.vector
  structure StreamIO = SIO

  (* Abstract, as the specification has them: a program cannot write = between
     two streams, though they are cells. *)
  abstype instream = InStream of SIO.instream ref
  and outstream = OutStream of SIO.outstream ref
  with
    fun mkInstream s = InStream (ref s)
    fun getInstream (InStream r) = !r
    fun setInstream (InStream r, s) = r := s
    fun mkOutstream s = OutStream (ref s)
    (* "flushes strm and returns the underlying StreamIO output stream" *)
    fun getOutstream (OutStream r) = (SIO.flushOut (!r); !r)
    (* "flushes the stream underlying strm, and then assigns a new low-level
       stream strm' to it" *)
    fun setOutstream (OutStream r, s) = (SIO.flushOut (!r); r := s)

    (* f gives a value and the stream after it *)
    fun shared (r, f) = RuneLock.change (r, fn s => let val (v, s) = f s in (s, v) end)
    fun input (InStream r) =
      if !RuneLock.fibers then shared (r, SIO.input) else let val (v, s) = SIO.input (!r) in r := s; v end
    fun inputN (InStream r, n) =
      if !RuneLock.fibers then shared (r, fn s => SIO.inputN (s, n)) else let val (v, s) = SIO.inputN (!r, n) in r := s; v end
    fun inputAll (InStream r) =
      if !RuneLock.fibers then shared (r, SIO.inputAll) else let val (v, s) = SIO.inputAll (!r) in r := s; v end

    (* "After a call to input1 returning NONE to indicate an end-of-stream, the
       input stream should be positioned after the end-of-stream", as
       StreamIO.inputN (f, 1) leaves it. *)
    fun input1 (InStream r) =
      let val v = shared (r, fn s => SIO.inputN (s, 1)) in if V.length v = 0 then NONE else SOME (V.sub (v, 0)) end
    (* The same, for who has an element, any one, to give in the place of none:
       so there is one place that makes the option, and who takes it apart at
       once has none made. *)
    fun input1With (any, InStream r) =
      let
        fun taken () =
          let
            val t = RuneLock.ticket r
            val s = RuneLock.value t
            val (some, e, s) = case SIO.input1 s of SOME (e, s) => (true, e, s) | NONE => (false, any, #2 (SIO.inputN (s, 1)))
          in if RuneLock.swap (r, t, s) then (some, e) else taken () end
        val (some, e) =
          if !RuneLock.fibers then taken ()
          else
            case SIO.input1 (!r) of
              SOME (e, s) => (r := s; (true, e))
            | NONE => (r := #2 (SIO.inputN (!r, 1)); (false, any))
      in if some then SOME e else NONE end

    fun lookahead (InStream r) =
      case SIO.input1 (!r) of SOME (e, _) => SOME e | NONE => NONE

    fun canInput (InStream r, n) = SIO.canInput (!r, n)

    (* "closeIn must also replace the functional stream with an empty stream":
       what was read ahead is dropped, also where the reader's close raises.
       After StreamIO.closeIn, the stream ends where what was read ahead ends. *)
    fun closeIn (InStream r) =
      let
        fun drain s =
          let val (v, s') = SIO.input s
          in if V.length v = 0 andalso SIO.endOfStream s' then s' else drain s' end
        fun dropped () = shared (r, fn s => ((), drain s))
      in SIO.closeIn (!r) handle e => (dropped (); raise e); dropped () end
    fun endOfStream (InStream r) = SIO.endOfStream (!r)

    fun output (OutStream r, v) = SIO.output (!r, v)
    fun output1 (OutStream r, e) = SIO.output1 (!r, e)
    fun flushOut (OutStream r) = SIO.flushOut (!r)
    fun closeOut (OutStream r) = SIO.closeOut (!r)
    fun getPosOut (OutStream r) = SIO.getPosOut (!r)
    fun setPosOut (OutStream r, p) = r := SIO.setPosOut p

    (* the cell of a stream, for what the library adds to these *)
    fun cell (InStream r) = r
  end
end
