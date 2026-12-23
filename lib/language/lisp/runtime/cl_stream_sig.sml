(* All 7 ANSI Common Lisp stream classes (`FILE-STREAM`, `STRING-STREAM`,
   `SYNONYM-STREAM`, `BROADCAST-STREAM`, `CONCATENATED-STREAM`,
   `TWO-WAY-STREAM`, `ECHO-STREAM`), Gray stream hook, and core I/O
   operations (docs/plans/language/lisp.md, M7, M22).

   Area: Compiler and languages *)
signature CL_STREAM =
sig
  (* ---- Standard streams and lifecycle ---- *)

  (* Global `*STANDARD-INPUT*` stream value. *)
  val stdInStream : ClVal.cl_stream

  (* Global `*STANDARD-OUTPUT*` stream value. *)
  val stdOutStream : ClVal.cl_stream

  (* Global `*ERROR-OUTPUT*` stream value. *)
  val stdErrStream : ClVal.cl_stream

  (* `resetStandardStreams ()` resets standard stream symbols in `ClVal.symRegistry`. *)
  val resetStandardStreams : unit -> unit

  (* `currentStandardInput ()` resolves the active `*STANDARD-INPUT*` stream. *)
  val currentStandardInput : unit -> ClVal.cl_stream

  (* `currentStandardOutput ()` resolves the active `*STANDARD-OUTPUT*` stream. *)
  val currentStandardOutput : unit -> ClVal.cl_stream

  (* `currentErrorOutput ()` resolves the active `*ERROR-OUTPUT*` stream. *)
  val currentErrorOutput : unit -> ClVal.cl_stream

  (* `currentTraceOutput ()` resolves the active `*TRACE-OUTPUT*` stream. *)
  val currentTraceOutput : unit -> ClVal.cl_stream

  (* `currentTerminalIo ()` resolves the active `*TERMINAL-IO*` stream. *)
  val currentTerminalIo : unit -> ClVal.cl_stream

  (* `currentDebugIo ()` resolves the active `*DEBUG-IO*` stream. *)
  val currentDebugIo : unit -> ClVal.cl_stream

  (* `currentQueryIo ()` resolves the active `*QUERY-IO*` stream. *)
  val currentQueryIo : unit -> ClVal.cl_stream

  (* ---- Stream constructors and lifecycle ---- *)

  (* `openFileStream (path, dir, binaryP, ifExists, ifDoesNotExist)` opens a file stream. *)
  val openFileStream : string * ClVal.stream_dir * bool * string * string -> ClVal.cl_stream

  (* `openFileStreamOpts opts` opens a `FILE-STREAM` with full ANSI keyword options,
     returning `NONE` when `:if-exists nil` or `:if-does-not-exist nil` declines opening. *)
  val openFileStreamOpts : {
    path : string,
    dir : ClVal.stream_dir,
    elemBits : int,
    signedP : bool,
    elemCharP : bool,
    ifExists : string,
    ifDoesNotExist : string,
    externalFormat : string
  } -> ClVal.cl_stream option

  (* `makeStringInputStream (s, startIdx, endOpt)` creates an input `STRING-STREAM`. *)
  val makeStringInputStream : string * int * int option -> ClVal.cl_stream

  (* `makeStringOutputStream ()` creates a buffered output `STRING-STREAM`. *)
  val makeStringOutputStream : unit -> ClVal.cl_stream

  (* `makeStringOutputStreamWithType et` creates an output `STRING-STREAM` recording element type `et`. *)
  val makeStringOutputStreamWithType : ClVal.cl_val -> ClVal.cl_stream

  (* `getOutputStreamString strm` extracts and clears accumulated output of a string output stream. *)
  val getOutputStreamString : ClVal.cl_stream -> string

  (* `makeSynonymStream symCell` creates a `SYNONYM-STREAM` delegating to `symCell`. *)
  val makeSynonymStream : ClVal.cl_val ClSym.cell -> ClVal.cl_stream

  (* `makeBroadcastStream streams` creates a `BROADCAST-STREAM` fanning output to `streams`. *)
  val makeBroadcastStream : ClVal.cl_stream list -> ClVal.cl_stream

  (* `makeConcatenatedStream streams` creates a `CONCATENATED-STREAM` reading `streams` in sequence. *)
  val makeConcatenatedStream : ClVal.cl_stream list -> ClVal.cl_stream

  (* `makeTwoWayStream (inp, outp)` creates a bidirectional `TWO-WAY-STREAM`. *)
  val makeTwoWayStream : ClVal.cl_stream * ClVal.cl_stream -> ClVal.cl_stream

  (* `makeEchoStream (inp, outp)` creates an `ECHO-STREAM` echoing reads from `inp` to `outp`. *)
  val makeEchoStream : ClVal.cl_stream * ClVal.cl_stream -> ClVal.cl_stream

  (* `closeStream (strm, abortP)` closes `strm`, returning `true` if previously open. *)
  val closeStream : ClVal.cl_stream * bool -> bool

  (* ---- Composite stream accessors ---- *)

  (* `synonymStreamSymbol strm` returns the symbol referenced by `SYNONYM-STREAM` `strm`. *)
  val synonymStreamSymbol : ClVal.cl_stream -> ClVal.cl_val

  (* `broadcastStreamStreams strm` returns the component output streams of `BROADCAST-STREAM` `strm`. *)
  val broadcastStreamStreams : ClVal.cl_stream -> ClVal.cl_stream list

  (* `concatenatedStreamStreams strm` returns the remaining unread input streams of `CONCATENATED-STREAM` `strm`. *)
  val concatenatedStreamStreams : ClVal.cl_stream -> ClVal.cl_stream list

  (* `twoWayStreamInputStream strm` returns the input component of `TWO-WAY-STREAM` `strm`. *)
  val twoWayStreamInputStream : ClVal.cl_stream -> ClVal.cl_stream

  (* `twoWayStreamOutputStream strm` returns the output component of `TWO-WAY-STREAM` `strm`. *)
  val twoWayStreamOutputStream : ClVal.cl_stream -> ClVal.cl_stream

  (* `echoStreamInputStream strm` returns the input component of `ECHO-STREAM` `strm`. *)
  val echoStreamInputStream : ClVal.cl_stream -> ClVal.cl_stream

  (* `echoStreamOutputStream strm` returns the output component of `ECHO-STREAM` `strm`. *)
  val echoStreamOutputStream : ClVal.cl_stream -> ClVal.cl_stream

  (* ---- Predicates and stream properties ---- *)

  (* `inputStreamP strm` returns `true` iff `strm` supports input operations. *)
  val inputStreamP : ClVal.cl_stream -> bool

  (* `outputStreamP strm` returns `true` iff `strm` supports output operations. *)
  val outputStreamP : ClVal.cl_stream -> bool

  (* `openStreamP strm` returns `true` iff `strm` has not been closed. *)
  val openStreamP : ClVal.cl_stream -> bool

  (* `interactiveStreamP strm` returns `true` iff `strm` is interactive. *)
  val interactiveStreamP : ClVal.cl_stream -> bool

  (* `streamElementType strm` returns the ANSI element type specifier for `strm`. *)
  val streamElementType : ClVal.cl_stream -> ClVal.cl_val

  (* `streamExternalFormat strm` returns the ANSI external format designator for `strm`. *)
  val streamExternalFormat : ClVal.cl_stream -> ClVal.cl_val

  (* `fileLength strm` returns the element length of `strm` or `NONE` if indeterminate. *)
  val fileLength : ClVal.cl_stream -> IntInf.int option

  (* `filePositionGet strm` returns the current element position of `strm` or `NONE`. *)
  val filePositionGet : ClVal.cl_stream -> IntInf.int option

  (* `filePositionSet (strm, posSpec)` moves `strm` to `:start`, `:end`, or an integer index. *)
  val filePositionSet : ClVal.cl_stream * ClVal.cl_val -> bool

  (* `fileStringLength (strm, charOrStr)` returns the position delta for writing `charOrStr` to `strm`. *)
  val fileStringLength : ClVal.cl_stream * ClVal.cl_val -> IntInf.int option

  (* ---- Character and binary I/O ---- *)

  (* `readChar strm` reads one Unicode codepoint or returns `NONE` at EOF. *)
  val readChar : ClVal.cl_stream -> int option

  (* `readCharNoHang strm` reads an immediately available codepoint without blocking. *)
  val readCharNoHang : ClVal.cl_stream -> {eof : bool, ch : int option}

  (* `unreadChar (ch, strm)` pushes codepoint `ch` back onto `strm`'s input buffer. *)
  val unreadChar : int * ClVal.cl_stream -> unit

  (* `peekChar (peekType, strm)` inspects the next character without consuming it. *)
  val peekChar : ClVal.cl_val * ClVal.cl_stream -> int option

  (* `readLine strm` reads up to newline, returning `SOME (line, missingNewlineP)` or `NONE` at EOF. *)
  val readLine : ClVal.cl_stream -> (string * bool) option

  (* `listen strm` returns `true` iff an input character is immediately available. *)
  val listen : ClVal.cl_stream -> bool

  (* `clearInput strm` clears any buffered lookahead input on `strm`. *)
  val clearInput : ClVal.cl_stream -> unit

  (* `writeChar (ch, strm)` writes Unicode codepoint `ch` to `strm`. *)
  val writeChar : int * ClVal.cl_stream -> unit

  (* `writeString (s, strm)` writes UTF-8 string `s` to `strm`. *)
  val writeString : string * ClVal.cl_stream -> unit

  (* `writeLine (s, strm)` writes `s` followed by newline to `strm`. *)
  val writeLine : string * ClVal.cl_stream -> unit

  (* `terpri strm` writes a newline character to `strm`. *)
  val terpri : ClVal.cl_stream -> unit

  (* `freshLine strm` writes a newline only if `strm` is not already at column 0. *)
  val freshLine : ClVal.cl_stream -> bool

  (* `finishOutput strm` flushes buffered output synchronously. *)
  val finishOutput : ClVal.cl_stream -> unit

  (* `forceOutput strm` initiates flushing of buffered output. *)
  val forceOutput : ClVal.cl_stream -> unit

  (* `clearOutput strm` clears buffered output if applicable. *)
  val clearOutput : ClVal.cl_stream -> unit

  (* `readByte strm` reads one unsigned byte from binary `strm` or `NONE` at EOF. *)
  val readByte : ClVal.cl_stream -> Word8.word option

  (* `writeByte (b, strm)` writes one unsigned byte `b` to binary `strm`. *)
  val writeByte : Word8.word * ClVal.cl_stream -> unit

  (* `readByteInt strm` reads an integer element respecting `strm`'s signedness and bit width. *)
  val readByteInt : ClVal.cl_stream -> IntInf.int option

  (* `writeByteInt (z, strm)` writes integer `z` respecting `strm`'s signedness and bit width. *)
  val writeByteInt : IntInf.int * ClVal.cl_stream -> unit

  (* ---- Simple runtime diagnostic value formatter ---- *)

  (* `formatSimple v` formats `v` safely (cycle-aware) for diagnostics and base printing. *)
  val formatSimple : ClVal.cl_val -> string

  (* Character input operations record supplied for a `StreamGray` carrier. *)
  type gray_read_ops = {
    readChar : unit -> int option,
    unreadChar : int -> unit,
    peekChar : unit -> int option
  }

  (* Callback type supplying character input ops for `StreamGray` carriers. *)
  type gray_read_ops_hook = exn -> gray_read_ops option

  (* Hook allowing `ClEvalBridge` to supply character input ops for `StreamGray` carriers. *)
  val grayReadOpsHook : gray_read_ops_hook ref

  (* Callback type testing whether a codepoint has whitespace syntax in `*READTABLE*`. *)
  type readtable_whitespace_hook = int -> bool

  (* Hook allowing `ClEvalBridge` to query whitespace syntax in `*READTABLE*` for `PEEK-CHAR`. *)
  val readtableWhitespaceHook : readtable_whitespace_hook ref

  (* ---- Fast M6 reader/printer interfaces ---- *)

  (* Raw character input carrier exposing internal stream buffers for fast scanning. *)
  datatype raw_char_source =
    RawBytes of {
      buf : Word8Vector.vector ref,
      pos : int ref,
      unread : int list ref,
      latin1 : bool,
      refill : unit -> bool,
      readSlow : unit -> int option,
      unreadSlow : int -> unit
    }
  | RawCodeArray of {
      codes : int array,
      cursor : int ref,
      endIdx : int,
      unread : int list ref
    }
  | RawCallbacks of {
      readChar : unit -> int option,
      unreadChar : int -> unit,
      peekChar : unit -> int option
    }

  (* `openRawCharSource strm` validates open input stream `strm` and returns a
     direct buffer-backed `raw_char_source` for fast character scanning. *)
  val openRawCharSource : ClVal.cl_stream -> raw_char_source

  (* `streamColumn strm` returns the tracked 0-based output column of `strm`. *)
  val streamColumn : ClVal.cl_stream -> int

  (* `writeObjectFast opts` serializes `obj` directly without pretty-printing or
     circularity tracking, returning `NONE` when Lisp fallback is required. *)
  val writeObjectFast : {
    obj : ClVal.cl_val,
    escape : bool,
    readably : bool,
    base : int,
    radix : bool,
    caseMode : string,
    level : int option,
    length : int option,
    array : bool,
    gensym : bool,
    defaultFloat : string,
    readBase : int,
    curPkg : ClPackage.package option
  } -> string option
end
