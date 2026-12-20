(* ISO/IEC 13211-1 Clauses 8.11-8.14 stream manager, UTF-8 character/byte I/O,
   and `read_term`/`write_term` integration (docs/plans/language/prolog.md, M11).

   Manages standard streams (`user_input`, `user_output`, `user_error`),
   disk file streams via `BinIO`, and repositionable in-memory string streams
   keyed by integer ids represented in Prolog as `PlTerm.Blob (PlTerm.blobStream, id)`.
   Supports full Unicode scalar values `0..0x10FFFF` via `Utf8`, cycle-safe
   `write_term`, and live-operator `read_term` via `PlParser` and `PlPrint`.

   Area: Compiler and languages *)
signature PL_IO =
sig
  (* ---- Types and exceptions ---- *)

  (* Unique integer identifier of a stream entry in a `state`. *)
  type stream_id = int

  (* Open mode of a stream (`open/3,4`). *)
  datatype io_mode =
      ModeRead    (* input stream *)
    | ModeWrite   (* output stream, truncating or creating the target *)
    | ModeAppend  (* output stream, appending to the end *)

  (* Element representation of a stream. *)
  datatype stream_type =
      TypeText    (* UTF-8 encoded Unicode character stream *)
    | TypeBinary  (* raw octet (`0..255`) stream *)

  (* Behavior on reading past end-of-stream (`eof_action` option). *)
  datatype eof_action =
      EofError  (* throw `permission_error(input, past_end_of_stream, S)` *)
    | EofCode   (* return `-1` / `end_of_file` repeatedly *)
    | EofReset  (* reset end-of-stream state and retry *)

  (* Current end-of-stream position state (`end_of_stream` property). *)
  datatype eof_state =
      EofNot   (* data may still be available *)
    | EofAt    (* positioned directly at end-of-stream *)
    | EofPast  (* a read has already moved past end-of-stream *)

  (* Stream position snapshot tracking byte offset, character count, and line/column. *)
  type position = {
    byteOffset : int,  (* 0-based byte offset from start of stream *)
    charCount : int,   (* 0-based count of characters or bytes processed *)
    lineCount : int,   (* 1-based line number *)
    linePos : int      (* 0-based character offset on the current line *)
  }

  (* Options for opening a stream (`open/4`). *)
  type open_opts = {
    streamType : stream_type,
    alias : string option,
    eofAction : eof_action,
    reposition : bool
  }

  (* ISO stream property returned by `streamProperties`. *)
  datatype stream_prop =
      PropFileName of string
    | PropMode of io_mode
    | PropInput
    | PropOutput
    | PropAlias of string
    | PropPosition of position
    | PropEndOfStream of eof_state
    | PropEofAction of eof_action
    | PropReposition of bool
    | PropType of stream_type

  (* Result of reading one Prolog term via `readTerm`. *)
  type read_result = {
    term : PlTerm.term,                             (* parsed term, or `end_of_file` atom *)
    variables : PlTerm.term list,                   (* distinct variables in occurrence order *)
    variableNames : (string * PlTerm.term) list,    (* named `Name = Var` bindings *)
    singletons : (string * PlTerm.term) list        (* named non-underscore singleton bindings *)
  }

  (* Options for formatting and writing a Prolog term (`write_term/2,3`). *)
  type write_opts = {
    quoted : bool,
    ignoreOps : bool,
    numbervars : bool,
    maxDepth : int option,
    variableNames : (string * PlTerm.term) list,
    opTable : PlOp.table
  }

  (* Mutable stream manager holding open streams, aliases, and current streams. *)
  type state

  (* Raised on any ISO I/O, stream, permission, representation, or syntax error,
     carrying the ISO `error(ErrorTerm, ImpDef)` term. *)
  exception IoError of PlTerm.term

  (* ---- Stream manager lifecycle ---- *)

  (* Default `open/4` options: text stream, no alias, `EofCode`, repositionable. *)
  val defaultOpenOpts : open_opts

  (* Default `write_term/3` options: unquoted, operators active, `PlOp.iso`. *)
  val defaultWriteOpts : write_opts

  (* `create ()` creates a fresh stream manager with `user_input`, `user_output`,
     and `user_error` registered. *)
  val create : unit -> state

  (* `userInputId` is the reserved stream id (`0`) of `user_input`. *)
  val userInputId : stream_id

  (* `userOutputId` is the reserved stream id (`1`) of `user_output`. *)
  val userOutputId : stream_id

  (* `userErrorId` is the reserved stream id (`2`) of `user_error`. *)
  val userErrorId : stream_id

  (* `streamTerm id` wraps stream id `id` as `PlTerm.Blob (PlTerm.blobStream, id)`. *)
  val streamTerm : stream_id -> PlTerm.term

  (* `currentInput io` returns the stream id of the current input stream. *)
  val currentInput : state -> stream_id

  (* `currentOutput io` returns the stream id of the current output stream. *)
  val currentOutput : state -> stream_id

  (* `setCurrentInput (plSt, io, id)` sets the current input stream to open input stream `id`.

     Raises: `IoError` if `id` is closed or not an input stream. *)
  val setCurrentInput : PlTerm.state * state * stream_id -> unit

  (* `setCurrentOutput (plSt, io, id)` sets the current output stream to open output stream `id`.

     Raises: `IoError` if `id` is closed or not an output stream. *)
  val setCurrentOutput : PlTerm.state * state * stream_id -> unit

  (* `resolveStream (plSt, io, term, ctx)` resolves a stream handle blob or alias atom to its `stream_id`.

     Raises: `IoError` on unbound variable, wrong type, or unknown/closed stream. *)
  val resolveStream : PlTerm.state * state * PlTerm.term * string -> stream_id

  (* `allStreams io` lists all currently open stream ids in ascending order. *)
  val allStreams : state -> stream_id list

  (* ---- Opening, closing, flushing, and positioning ---- *)

  (* `openFile (plSt, io, path, mode, opts)` opens disk file `path` and returns its stream id.

     Raises: `IoError` if the file cannot be opened or the alias is already in use. *)
  val openFile : PlTerm.state * state * string * io_mode * open_opts -> stream_id

  (* `openStringIn (plSt, io, content, opts)` opens a repositionable in-memory input stream over `content`.

     Raises: `IoError` if the requested alias is already in use. *)
  val openStringIn : PlTerm.state * state * string * open_opts -> stream_id

  (* `openStringOut (plSt, io, opts)` opens a repositionable in-memory output stream.

     Raises: `IoError` if the requested alias is already in use. *)
  val openStringOut : PlTerm.state * state * open_opts -> stream_id

  (* `getStringOut (io, id)` returns the accumulated bytes of in-memory output stream `id`.

     Raises: `Subscript` if `id` is not an in-memory output stream. *)
  val getStringOut : state * stream_id -> string

  (* `close (plSt, io, id, force)` closes stream `id` and frees its aliases.

     Standard streams (`user_input`, `user_output`, `user_error`) remain open per ISO 8.11.6.
     Raises: `IoError` if `id` does not exist or fails to flush when `force = false`. *)
  val close : PlTerm.state * state * stream_id * bool -> unit

  (* `flushOutput (plSt, io, id)` flushes buffered output on stream `id`.

     Raises: `IoError` if `id` is closed or not an output stream. *)
  val flushOutput : PlTerm.state * state * stream_id -> unit

  (* `flushAll io` flushes all open output streams, ignoring errors. *)
  val flushAll : state -> unit

  (* `atEndOfStream (plSt, io, id)` inspects the `eof_state` of input stream `id`.

     Raises: `IoError` if `id` is closed or not an input stream. *)
  val atEndOfStream : PlTerm.state * state * stream_id -> eof_state

  (* `getPosition (plSt, io, id)` returns the current `position` of stream `id`.

     Raises: `IoError` if `id` is closed. *)
  val getPosition : PlTerm.state * state * stream_id -> position

  (* `setPosition (plSt, io, id, pos)` seeks repositionable stream `id` to `pos`.

     Raises: `IoError` if `id` is closed or not repositionable. *)
  val setPosition : PlTerm.state * state * stream_id * position -> unit

  (* `streamProperties (plSt, io, id)` returns all ISO properties of open stream `id`.

     Raises: `IoError` if `id` is closed. *)
  val streamProperties : PlTerm.state * state * stream_id -> stream_prop list

  (* `positionToTerm (plSt, pos)` encodes `pos` as `'$stream_position'(Chars, Line, Col, Byte)`. *)
  val positionToTerm : PlTerm.state * position -> PlTerm.term

  (* `termToPosition (plSt, term, ctx)` decodes a stream position term back to `position`.

     Raises: `IoError` if `term` is unbound or not a valid stream position term. *)
  val termToPosition : PlTerm.state * PlTerm.term * string -> position

  (* ---- Byte and Unicode character I/O ---- *)

  (* `getByte (plSt, io, id)` reads one byte (`0..255`) or `~1` at EOF from binary input stream `id`.

     Raises: `IoError` if `id` is closed, not binary input, or past EOF under `EofError`. *)
  val getByte : PlTerm.state * state * stream_id -> int

  (* `peekByte (plSt, io, id)` peeks the next byte (`0..255`) or `~1` at EOF without consuming it.

     Raises: `IoError` if `id` is closed, not binary input, or past EOF under `EofError`. *)
  val peekByte : PlTerm.state * state * stream_id -> int

  (* `putByte (plSt, io, id, b)` writes byte `b` (`0..255`) to binary output stream `id`.

     Raises: `IoError` if `id` is closed, not binary output, or `b` is outside `0..255`. *)
  val putByte : PlTerm.state * state * stream_id * int -> unit

  (* `getCode (plSt, io, id)` reads one Unicode scalar code point or `~1` at EOF from text input `id`.

     Raises: `IoError` on closed/non-text stream, invalid UTF-8, or past EOF under `EofError`. *)
  val getCode : PlTerm.state * state * stream_id -> int

  (* `peekCode (plSt, io, id)` peeks the next Unicode scalar code point or `~1` without consuming it.

     Raises: `IoError` on closed/non-text stream, invalid UTF-8, or past EOF under `EofError`. *)
  val peekCode : PlTerm.state * state * stream_id -> int

  (* `getChar (plSt, io, id)` reads one UTF-8 character string or `"end_of_file"` from text input `id`.

     Raises: `IoError` on closed/non-text stream, invalid UTF-8, or past EOF under `EofError`. *)
  val getChar : PlTerm.state * state * stream_id -> string

  (* `peekChar (plSt, io, id)` peeks the next UTF-8 character string or `"end_of_file"` without consuming it.

     Raises: `IoError` on closed/non-text stream, invalid UTF-8, or past EOF under `EofError`. *)
  val peekChar : PlTerm.state * state * stream_id -> string

  (* `putCode (plSt, io, id, cp)` encodes and writes Unicode scalar `cp` to text output stream `id`.

     Raises: `IoError` if `id` is not text output or `cp` is not a Unicode scalar value. *)
  val putCode : PlTerm.state * state * stream_id * int -> unit

  (* `putChar (plSt, io, id, ch)` writes single-character string `ch` to text output stream `id`.

     Raises: `IoError` if `id` is not text output or `ch` is not a single Unicode scalar. *)
  val putChar : PlTerm.state * state * stream_id * string -> unit

  (* `putString (plSt, io, id, s)` writes UTF-8 text string `s` to text output stream `id`.

     Raises: `IoError` if `id` is closed or not text output. *)
  val putString : PlTerm.state * state * stream_id * string -> unit

  (* ---- Term I/O (`read_term` and `write_term`) ---- *)

  (* `astToTerm (plSt, ast)` converts a parsed `PlAst.term` to a `PlTerm.term` with variable tables. *)
  val astToTerm : PlTerm.state * PlAst.term -> read_result

  (* `termToAst (plSt, term, opts)` converts a `PlTerm.term` to a `PlAst.term` safely on cyclic terms. *)
  val termToAst : PlTerm.state * PlTerm.term * write_opts -> PlAst.term

  (* `formatTerm (plSt, term, opts)` formats `term` as a Prolog string under `opts`, handling cycles. *)
  val formatTerm : PlTerm.state * PlTerm.term * write_opts -> string

  (* `readTerm (plSt, io, id, parserState)` reads and parses the next Prolog term from text input `id`.

     Raises: `IoError` on stream, permission, or ISO syntax errors. *)
  val readTerm : PlTerm.state * state * stream_id * PlParser.state -> read_result

  (* `writeTerm (plSt, io, id, term, opts)` formats and writes `term` to text output stream `id`.

     Raises: `IoError` if `id` is closed or not text output. *)
  val writeTerm : PlTerm.state * state * stream_id * PlTerm.term * write_opts -> unit
end
