(* Scheme I/O ports, transcoders (UTF-8, UTF-16 LE/BE/BOM, Latin-1, all 7 EOL
   styles, all 3 error modes), custom/bytevector/string/file/standard ports,
   positioning, and cycle-safe `write`/`write-shared`/`write-simple`/`display`
   formatting (docs/plans/language/scheme.md, M7).

   Area: Compiler and languages *)
signature SCM_PORTS =
sig
  (* Result of a port I/O operation: either a value or structured I/O error details. *)
  datatype 'a port_res =
      PortOk of 'a
    | PortErr of ScmVal.rtd * string * string * ScmVal.scm_val list

  (* Output serialization mode for Scheme value printers. *)
  datatype write_mode =
      ModeWrite
    | ModeWriteShared
    | ModeWriteSimple
    | ModeDisplay

  (* ---- Transcoders ---- *)

  (* ISO-8859-1 (Latin-1) byte codec. *)
  val latin1Codec : ScmVal.port_codec

  (* UTF-8 byte codec. *)
  val utf8Codec : ScmVal.port_codec

  (* UTF-16 byte codec with BOM detection. *)
  val utf16Codec : ScmVal.port_codec

  (* Default host end-of-line normalization style. *)
  val nativeEolStyle : ScmVal.port_eol

  (* Default host textual transcoder (UTF-8, native EOL, replace errors). *)
  val nativeTranscoder : ScmVal.transcoder

  (* `makeTranscoder (codec, eol, errMode)` constructs a port transcoder. *)
  val makeTranscoder : ScmVal.port_codec * ScmVal.port_eol * ScmVal.port_err_mode -> ScmVal.transcoder

  (* ---- Standard & file/memory/custom ports ---- *)

  (* Mutable cell holding the active `current-input-port`. *)
  val currentInputPort : ScmVal.scm_val ref

  (* Mutable cell holding the active `current-output-port`. *)
  val currentOutputPort : ScmVal.scm_val ref

  (* Mutable cell holding the active `current-error-port`. *)
  val currentErrorPort : ScmVal.scm_val ref

  (* `resetStandardPorts ()` resets standard ports to stdin, stdout, stderr. *)
  val resetStandardPorts : unit -> unit

  (* `openFileInputPort (path, opts, bufMode, transOpt)` opens a file for reading. *)
  val openFileInputPort : string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -> ScmVal.scm_val port_res

  (* `openFileOutputPort (path, opts, bufMode, transOpt)` opens a file for writing. *)
  val openFileOutputPort : string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -> ScmVal.scm_val port_res

  (* `openFileInputOutputPort (path, opts, bufMode, transOpt)` opens a file for read/write. *)
  val openFileInputOutputPort : string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -> ScmVal.scm_val port_res

  (* `openBytevectorInputPort (bv, transOpt)` opens an input port over bytes `bv`. *)
  val openBytevectorInputPort : Word8Vector.vector * ScmVal.transcoder option -> ScmVal.scm_val

  (* `openBytevectorOutputPort transOpt` opens an accumulating bytevector output port. *)
  val openBytevectorOutputPort : ScmVal.transcoder option -> ScmVal.scm_val * (unit -> ScmVal.scm_val)

  (* `openStringInputPort s` opens a textual input port reading UTF-8 string `s`. *)
  val openStringInputPort : string -> ScmVal.scm_val

  (* `openStringOutputPort ()` opens a string output port and returns its extractor. *)
  val openStringOutputPort : unit -> ScmVal.scm_val * (unit -> string)

  (* `makeCustomBinaryInputPort (id, readFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port. *)
  val makeCustomBinaryInputPort : string * (Word8Array.array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val

  (* `makeCustomBinaryOutputPort (id, writeFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port. *)
  val makeCustomBinaryOutputPort : string * (Word8Vector.vector * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val

  (* `makeCustomBinaryInputOutputPort (id, readFn, writeFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port. *)
  val makeCustomBinaryInputOutputPort : string * (Word8Array.array * int * int -> int) * (Word8Vector.vector * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val

  (* `makeCustomTextualInputPort (id, readFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port. *)
  val makeCustomTextualInputPort : string * (int array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val

  (* `makeCustomTextualOutputPort (id, writeFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port. *)
  val makeCustomTextualOutputPort : string * (int array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val

  (* `makeCustomTextualInputOutputPort (id, readFn, writeFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port. *)
  val makeCustomTextualInputOutputPort : string * (int array * int * int -> int) * (int array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val

  (* `transcodedPort (binPort, trans)` wraps binary port `binPort` with transcoder `trans`. *)
  val transcodedPort : ScmVal.scm_val * ScmVal.transcoder -> ScmVal.scm_val port_res

  (* ---- Port predicates, positioning & control ---- *)

  (* `isPort v` tests whether `v` is a Scheme port. *)
  val isPort : ScmVal.scm_val -> bool

  (* `isInputPort v` tests whether `v` is an input port. *)
  val isInputPort : ScmVal.scm_val -> bool

  (* `isOutputPort v` tests whether `v` is an output port. *)
  val isOutputPort : ScmVal.scm_val -> bool

  (* `isBinaryPort v` tests whether `v` is a binary port. *)
  val isBinaryPort : ScmVal.scm_val -> bool

  (* `isTextualPort v` tests whether `v` is a textual port. *)
  val isTextualPort : ScmVal.scm_val -> bool

  (* `isPortClosed p` returns whether port `p` has been closed. *)
  val isPortClosed : ScmVal.scm_val -> bool port_res

  (* `portTranscoder p` returns the transcoder of `p`, or `NONE` for binary ports. *)
  val portTranscoder : ScmVal.scm_val -> ScmVal.transcoder option port_res

  (* `outputPortBufferMode p` returns the buffer mode of output port `p`. *)
  val outputPortBufferMode : ScmVal.scm_val -> ScmVal.buffer_mode port_res

  (* `portHasPosition p` tests whether `p` supports querying its position. *)
  val portHasPosition : ScmVal.scm_val -> bool

  (* `portHasSetPosition p` tests whether `p` supports seeking to a position. *)
  val portHasSetPosition : ScmVal.scm_val -> bool

  (* `portPosition p` returns the current byte or character offset of `p`. *)
  val portPosition : ScmVal.scm_val -> int port_res

  (* `setPortPosition (p, pos)` seeks `p` to position `pos`. *)
  val setPortPosition : ScmVal.scm_val * int -> unit port_res

  (* `closePort p` flushes and closes `p`. *)
  val closePort : ScmVal.scm_val -> unit port_res

  (* `flushOutputPort p` flushes any buffered output on `p`. *)
  val flushOutputPort : ScmVal.scm_val -> unit port_res

  (* `transcriptOn path` opens transcript mirroring of standard output to `path`. *)
  val transcriptOn : string -> unit port_res

  (* `transcriptOff ()` closes any active transcript file. *)
  val transcriptOff : unit -> unit

  (* ---- Binary I/O ---- *)

  (* `getU8 p` reads and consumes the next byte (or `Eof`) from binary input port `p`. *)
  val getU8 : ScmVal.scm_val -> ScmVal.scm_val port_res

  (* `lookaheadU8 p` peeks the next byte (or `Eof`) on binary input port `p`. *)
  val lookaheadU8 : ScmVal.scm_val -> ScmVal.scm_val port_res

  (* `getBytevectorN (p, n)` reads up to `n` bytes from binary input port `p`. *)
  val getBytevectorN : ScmVal.scm_val * int -> ScmVal.scm_val port_res

  (* `getBytevectorNMut (p, arr, start, count)` reads into `arr` at `start`. *)
  val getBytevectorNMut : ScmVal.scm_val * Word8Array.array * int * int -> ScmVal.scm_val port_res

  (* `getBytevectorSome p` reads one or more available bytes from `p`. *)
  val getBytevectorSome : ScmVal.scm_val -> ScmVal.scm_val port_res

  (* `getBytevectorAll p` reads all remaining bytes until EOF from `p`. *)
  val getBytevectorAll : ScmVal.scm_val -> ScmVal.scm_val port_res

  (* `putU8 (p, b)` writes octet `b` to binary output port `p`. *)
  val putU8 : ScmVal.scm_val * int -> unit port_res

  (* `putBytevector (p, vec, start, count)` writes a slice of `vec` to `p`. *)
  val putBytevector : ScmVal.scm_val * Word8Vector.vector * int * int -> unit port_res

  (* `isU8Ready p` tests whether a byte can be read from `p` without blocking. *)
  val isU8Ready : ScmVal.scm_val -> bool port_res

  (* ---- Textual I/O & value formatting ---- *)

  (* `getChar p` reads and consumes the next character (or `Eof`) from textual port `p`. *)
  val getChar : ScmVal.scm_val -> ScmVal.scm_val port_res

  (* `lookaheadChar p` peeks the next character (or `Eof`) on textual port `p`. *)
  val lookaheadChar : ScmVal.scm_val -> ScmVal.scm_val port_res

  (* `getStringN (p, n)` reads up to `n` characters from textual input port `p`. *)
  val getStringN : ScmVal.scm_val * int -> ScmVal.scm_val port_res

  (* `getStringNMut (p, arr, start, count)` reads up to `count` characters into `arr`. *)
  val getStringNMut : ScmVal.scm_val * int array * int * int -> ScmVal.scm_val port_res

  (* `getStringAll p` reads all remaining characters until EOF from `p`. *)
  val getStringAll : ScmVal.scm_val -> ScmVal.scm_val port_res

  (* `getLine p` reads the next line (excluding EOL) or `Eof` from textual port `p`. *)
  val getLine : ScmVal.scm_val -> ScmVal.scm_val port_res

  (* `putChar (p, cp)` writes Unicode scalar `cp` to textual output port `p`. *)
  val putChar : ScmVal.scm_val * int -> unit port_res

  (* `putString (p, arr, start, count)` writes a slice of scalar array `arr` to `p`. *)
  val putString : ScmVal.scm_val * int array * int * int -> unit port_res

  (* `isCharReady p` tests whether a character can be read from `p` without blocking. *)
  val isCharReady : ScmVal.scm_val -> bool port_res

  (* `isPortEof p` tests whether the next read on `p` would yield EOF. *)
  val isPortEof : ScmVal.scm_val -> bool port_res

  (* `formatValue (mode, v)` renders `v` as a string using `mode` (with datum labels on cycles). *)
  val formatValue : write_mode -> ScmVal.scm_val -> string

  (* `writeValue (mode, v, p)` writes `v` formatted in `mode` to textual output port `p`. *)
  val writeValue : write_mode * ScmVal.scm_val * ScmVal.scm_val -> unit port_res
end
