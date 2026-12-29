(* Bounded-memory multi-dialect INI pull reader, 1-byte-chunk-invariant pure
   push decoder, and symmetric streaming writer (docs/plans/lib/ini.md, M3). *)

(* Implements: INI_STREAM *)
structure IniStream :> INI_STREAM =
struct
  datatype array_key = datatype IniLexer.array_key
  datatype event = datatype IniParser.event

  type push_decoder = IniParser.state

  fun pushDecoder cfg = IniParser.init cfg
  fun feed (dec, slice) = IniParser.feed (dec, slice)
  fun finishPush dec = IniParser.finish dec

  type reader = {
    refill : unit -> Word8VectorSlice.slice option,
    state : push_decoder ref,
    queue : (event * IniPos.span) list ref,
    eof : bool ref
  }

  fun fromChunks (cfg : IniConfig.config) (refill : unit -> Word8VectorSlice.slice option) : reader = {
    refill = refill,
    state = ref (IniParser.init cfg),
    queue = ref [],
    eof = ref false
  }

  fun fromBytes (cfg : IniConfig.config) (bytes : Word8Vector.vector) : reader =
    let
      val sent = ref false
    in
      fromChunks cfg (fn () =>
        if !sent then NONE
        else (sent := true; SOME (Word8VectorSlice.full bytes)))
    end

  fun fromString (cfg : IniConfig.config) (s : string) : reader =
    fromBytes cfg (Byte.stringToBytes s)

  fun fromSubstring (cfg : IniConfig.config) (ss : Substring.substring) : reader =
    fromString cfg (Substring.string ss)

  fun fromBinStream (cfg : IniConfig.config) (ins : BinIO.instream) : reader =
    let
      val maxB = Option.map IntInf.fromInt (#maxInputBytes (IniConfig.limitsOf cfg))
      val pb = PullBuf.fromInstream {instream = ins, chunkSize = 65536, maxBytes = maxB}
    in
      fromChunks cfg (fn () =>
        let
          val chunk =
            PullBuf.takeUpTo (pb, 65536)
            handle PullBuf.StreamLimitExceeded {limit} =>
              raise IniPos.IniError {
                category = IniPos.Limit,
                code = "L001",
                message = "input size exceeds maxInputBytes (" ^ IntInf.toString limit ^ ")",
                span = {source = IniConfig.sourceNameOf cfg, startPos = IniPos.start, endPos = IniPos.start},
                context = NONE
              }
        in
          if Word8Vector.length chunk = 0 then NONE else SOME (Word8VectorSlice.full chunk)
        end)
    end

  fun fromTextStream (cfg : IniConfig.config) (ins : TextIO.instream) : reader =
    fromChunks cfg (fn () =>
      let val chunk = TextIO.inputN (ins, 65536)
      in if String.size chunk = 0 then NONE else SOME (Word8VectorSlice.full (Byte.stringToBytes chunk)) end)

  fun next (r : reader) : (event * IniPos.span) option =
    let
      fun pump () =
        case !(#queue r) of
          x :: xs => (#queue r := xs; SOME x)
        | [] =>
            if !(#eof r) then NONE
            else
              case (#refill r) () of
                SOME slice =>
                  let val (evs, st1) = IniParser.feed (!(#state r), slice)
                  in
                    #state r := st1;
                    #queue r := evs;
                    pump ()
                  end
              | NONE =>
                  let val evs = IniParser.finish (!(#state r))
                  in
                    #eof r := true;
                    #queue r := evs;
                    pump ()
                  end
    in
      pump ()
    end

  fun fold f init r =
    let
      fun loop acc =
        case next r of
          NONE => acc
        | SOME (ev, sp) => loop (f (ev, sp, acc))
    in
      loop init
    end

  fun app f r =
    let
      fun loop () =
        case next r of
          NONE => ()
        | SOME pair => (f pair; loop ())
    in
      loop ()
    end

  fun toList r =
    List.rev (fold (fn (ev, sp, acc) => (ev, sp) :: acc) [] r)

  (* ---- Symmetric bounded-memory streaming writer ---- *)
  type writer = {
    opts : IniConfig.emit_config,
    emitStr : string -> unit,
    onFinish : unit -> unit,
    pendingEol : bool ref,
    hasEmittedSection : bool ref,
    hasEmittedAny : bool ref,
    finished : bool ref
  }

  fun writerToSink (opts : IniConfig.emit_config) (sink : string -> unit) : writer = {
    opts = opts,
    emitStr = sink,
    onFinish = fn () => (),
    pendingEol = ref false,
    hasEmittedSection = ref false,
    hasEmittedAny = ref false,
    finished = ref false
  }

  fun writerToTextStream (opts : IniConfig.emit_config) (outs : TextIO.outstream) : writer =
    writerToSink opts (fn s => TextIO.output (outs, s))

  fun writerToBinStream (opts : IniConfig.emit_config) (outs : BinIO.outstream) : writer =
    let
      val rawScheme =
        case #encoding opts of
          Encoding.Utf16 => Encoding.Utf16BE
        | Encoding.Utf32 => Encoding.Utf32BE
        | s => s
      val bomWritten = ref false
      fun ensureBom () =
        if not (!bomWritten) then
          (bomWritten := true;
           if #emitBom opts then BinIO.output (outs, IniInput.bomBytes rawScheme) else ())
        else ()
      fun sink s =
        let
          val () = ensureBom ()
          val bytes = IniInput.encodeWithBom (rawScheme, false, s)
        in
          BinIO.output (outs, bytes)
        end
    in
      {
        opts = opts,
        emitStr = sink,
        onFinish = ensureBom,
        pendingEol = ref false,
        hasEmittedSection = ref false,
        hasEmittedAny = ref false,
        finished = ref false
      }
    end

  fun flushPendingEol (w : writer) : unit =
    if !(#pendingEol w) then
      (#emitStr w (#lineEnding (#opts w)); #pendingEol w := false)
    else ()

  fun writeEvent (w : writer, ev : event) : unit =
    let
      val opts = #opts w
      val eol = #lineEnding opts
      val emit = #emitStr w
      val () =
        if !(#finished w) then IniEmitter.serErr ("SE10", "cannot write event after EndDocument")
        else ()
    in
      case ev of
        StartDocument _ => ()
      | EndDocument =>
          (flushPendingEol w; (#onFinish w) (); #finished w := true)
      | BlankLine =>
          (flushPendingEol w; emit eol; #hasEmittedAny w := true)
      | Comment {prefix, text, inline} =>
          let
            val () = IniInput.validateUtf8 (NONE, text)
          in
            if inline then
              if IniEmitter.hasControlBreak text then
                IniEmitter.serErr ("SE12", "inline comment cannot contain newline or NUL")
              else if !(#pendingEol w) then
                (emit (" " ^ String.str prefix ^ text ^ eol); #pendingEol w := false)
              else
                (emit (String.str prefix ^ text ^ eol); #hasEmittedAny w := true)
            else
              let
                val () = flushPendingEol w
                val () =
                  if CharVector.exists (fn c => c = #"\000") text then
                    IniEmitter.serErr ("SE12", "comment cannot contain NUL")
                  else ()
                val lines = IniEmitter.splitLines text
              in
                List.app (fn ln => emit (String.str prefix ^ ln ^ eol)) lines;
                #hasEmittedAny w := true
              end
          end
      | SectionHeader {name, subsection, ...} =>
          let
            val () = flushPendingEol w
            val () =
              if !(#hasEmittedAny w) andalso #blankLineBetweenSections opts then emit eol else ()
            val hdr = IniEmitter.formatSectionHeader (opts, name, subsection)
          in
            emit hdr;
            #pendingEol w := true;
            #hasEmittedSection w := true;
            #hasEmittedAny w := true
          end
      | Entry {key, arrayKey, delimiter, value, ...} =>
          let
            val () = flushPendingEol w
            val d = #dialect opts
            val forbidRoot =
              d = IniConfig.Python orelse d = IniConfig.Git
              orelse d = IniConfig.Freedesktop orelse d = IniConfig.Systemd
            val () =
              if not (!(#hasEmittedSection w)) andalso forbidRoot then
                IniEmitter.serErr ("SE11", "dialect forbids root entries before first section")
              else ()
            val line = IniEmitter.formatEntryLine (opts, key, arrayKey, delimiter, value)
          in
            emit line;
            #pendingEol w := true;
            #hasEmittedAny w := true
          end
    end

  fun finishWriter (w : writer) : unit =
    (flushPendingEol w; (#onFinish w) (); #finished w := true)
end
