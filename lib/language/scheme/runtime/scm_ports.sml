(* Scheme I/O ports, transcoders (UTF-8, UTF-16 LE/BE/BOM, Latin-1, all 7 EOL
   styles, all 3 error modes), custom/bytevector/string/file/standard ports,
   positioning, and cycle-safe `write`/`write-shared`/`write-simple`/`display`
   formatting (docs/plans/language/scheme.md, M7).

   Area: Languages *)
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

(* Implements: SCM_PORTS *)
structure ScmPorts :> SCM_PORTS =
struct
  structure V = ScmVal
  structure R = ScmRecords
  structure N = ScmNum

  datatype 'a port_res =
      PortOk of 'a
    | PortErr of V.rtd * string * string * V.scm_val list

  datatype write_mode =
      ModeWrite
    | ModeWriteShared
    | ModeWriteSimple
    | ModeDisplay

  val latin1Codec = V.CodecLatin1
  val utf8Codec = V.CodecUtf8
  val utf16Codec = V.CodecUtf16
  val nativeEolStyle = V.EolLf
  val nativeTranscoder = V.Transcoder {
    codec = V.CodecUtf8,
    eolStyle = nativeEolStyle,
    errorMode = V.ErrReplace
  }

  fun makeTranscoder (codec, eolStyle, errorMode) =
    V.Transcoder {codec = codec, eolStyle = eolStyle, errorMode = errorMode}

  fun mkStdPort (id, name, dir, backing) : V.scm_val =
    V.Port (V.PortState {
      id = id,
      name = name,
      dir = dir,
      textual = true,
      closed = ref false,
      transcoder = SOME nativeTranscoder,
      bufferMode = ref V.BufLine,
      pos = ref 0,
      lookaheadBytes = ref [],
      lookaheadChars = ref [],
      pendingCR = ref false,
      backing = backing
    })

  val currentInputPort : V.scm_val ref =
    ref (mkStdPort (V.freshPortId (), "<stdin>", V.PortIn, V.BackStdIn))
  val currentOutputPort : V.scm_val ref =
    ref (mkStdPort (V.freshPortId (), "<stdout>", V.PortOut, V.BackStdOut))
  val currentErrorPort : V.scm_val ref =
    ref (mkStdPort (V.freshPortId (), "<stderr>", V.PortOut, V.BackStdErr))

  val transcriptOut : TextIO.outstream option ref = ref NONE

  fun transcriptOff () : unit =
    ((case !transcriptOut of
        SOME old => (TextIO.closeOut old handle IO.Io _ => ())
      | NONE => ());
     transcriptOut := NONE)

  fun transcriptOn (path : string) : unit port_res =
    (transcriptOff ();
     transcriptOut := SOME (TextIO.openOut path);
     PortOk ())
    handle IO.Io {name, ...} =>
      PortErr (R.rtdIo, "transcript-on", "cannot open transcript file: " ^ name, [V.makeStr (path, false)])

  fun resetStandardPorts () : unit =
    (transcriptOff ();
     currentInputPort := mkStdPort (V.freshPortId (), "<stdin>", V.PortIn, V.BackStdIn);
     currentOutputPort := mkStdPort (V.freshPortId (), "<stdout>", V.PortOut, V.BackStdOut);
     currentErrorPort := mkStdPort (V.freshPortId (), "<stderr>", V.PortOut, V.BackStdErr))

  fun portErr (rtd, who, msg, irs) = PortErr (rtd, who, msg, irs)
  fun assertErr (who, msg, irs) = PortErr (R.rtdAssertion, who, msg, irs)

  fun hasOpt (opts : string list, k : string) : bool =
    List.exists (fn x => x = k) opts

  fun openPosixFile (path : string, mode : Posix.FileSys.open_mode, opts : string list,
                     createIfMissing : bool, truncByDefault : bool) : Posix.IO.file_desc port_res =
    let
      val noCreate = hasOpt (opts, "no-create")
      val noFail = hasOpt (opts, "no-fail")
      val noTrunc = hasOpt (opts, "no-truncate")
      val perms = Posix.FileSys.S.flags [
        Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr,
        Posix.FileSys.S.irgrp, Posix.FileSys.S.iwgrp,
        Posix.FileSys.S.iroth, Posix.FileSys.S.iwoth
      ]
      val flagsList =
        (if truncByDefault andalso not noTrunc then [Posix.FileSys.O.trunc] else [])
        @ (if createIfMissing andalso not noCreate andalso not noFail then [Posix.FileSys.O.excl] else [])
      val flags = Posix.FileSys.O.flags flagsList
    in
      if not createIfMissing orelse noCreate then
        PortOk (Posix.FileSys.openf (path, mode, flags))
      else
        PortOk (Posix.FileSys.createf (path, mode, flags, perms))
    end
    handle OS.SysErr (msg, errOpt) =>
      let
        val rtd =
          case errOpt of
            SOME e =>
              if e = Posix.Error.noent then R.rtdIoFileDoesNotExist
              else if e = Posix.Error.exist then R.rtdIoFileAlreadyExists
              else if e = Posix.Error.acces orelse e = Posix.Error.perm then R.rtdIoFileProtection
              else if e = Posix.Error.rofs then R.rtdIoFileIsReadOnly
              else R.rtdIo
          | NONE => R.rtdIo
      in
        portErr (rtd, "open-file-port", msg ^ ": " ^ path, [V.makeStr (path, false)])
      end

  fun wrapFilePort (path : string, fd : Posix.IO.file_desc, dir : V.port_dir,
                    bufMode : V.buffer_mode, transOpt : V.transcoder option) : V.scm_val =
    let
      val binPort = V.PortState {
        id = V.freshPortId (),
        name = path,
        dir = dir,
        textual = false,
        closed = ref false,
        transcoder = NONE,
        bufferMode = ref bufMode,
        pos = ref 0,
        lookaheadBytes = ref [],
        lookaheadChars = ref [],
        pendingCR = ref false,
        backing = V.BackFile {fd = fd, path = path}
      }
    in
      case transOpt of
        NONE => V.Port binPort
      | SOME tr =>
          V.Port (V.PortState {
            id = V.freshPortId (),
            name = path,
            dir = dir,
            textual = true,
            closed = ref false,
            transcoder = SOME tr,
            bufferMode = ref bufMode,
            pos = ref 0,
            lookaheadBytes = ref [],
            lookaheadChars = ref [],
            pendingCR = ref false,
            backing = V.BackTranscoded {
              inner = binPort,
              transcoder = tr,
              utf16Little = ref NONE,
              pendingCR = ref false
            }
          })
    end

  fun openFileInputPort (path, opts, bufMode, transOpt) =
    case openPosixFile (path, Posix.FileSys.O_RDONLY, opts, false, false) of
      PortOk fd => PortOk (wrapFilePort (path, fd, V.PortIn, bufMode, transOpt))
    | PortErr e => PortErr e

  fun openFileOutputPort (path, opts, bufMode, transOpt) =
    case openPosixFile (path, Posix.FileSys.O_WRONLY, opts, true, true) of
      PortOk fd => PortOk (wrapFilePort (path, fd, V.PortOut, bufMode, transOpt))
    | PortErr e => PortErr e

  fun openFileInputOutputPort (path, opts, bufMode, transOpt) =
    case openPosixFile (path, Posix.FileSys.O_RDWR, opts, true, false) of
      PortOk fd => PortOk (wrapFilePort (path, fd, V.PortInOut, bufMode, transOpt))
    | PortErr e => PortErr e

  fun openBytevectorInputPort (bv : Word8Vector.vector, transOpt : V.transcoder option) : V.scm_val =
    let
      val binPort = V.PortState {
        id = V.freshPortId (),
        name = "<bytevector-input>",
        dir = V.PortIn,
        textual = false,
        closed = ref false,
        transcoder = NONE,
        bufferMode = ref V.BufBlock,
        pos = ref 0,
        lookaheadBytes = ref [],
        lookaheadChars = ref [],
        pendingCR = ref false,
        backing = V.BackBytesIn {bytes = bv, cursor = ref 0}
      }
    in
      case transOpt of
        NONE => V.Port binPort
      | SOME tr =>
          V.Port (V.PortState {
            id = V.freshPortId (),
            name = "<bytevector-input>",
            dir = V.PortIn,
            textual = true,
            closed = ref false,
            transcoder = SOME tr,
            bufferMode = ref V.BufBlock,
            pos = ref 0,
            lookaheadBytes = ref [],
            lookaheadChars = ref [],
            pendingCR = ref false,
            backing = V.BackTranscoded {
              inner = binPort,
              transcoder = tr,
              utf16Little = ref NONE,
              pendingCR = ref false
            }
          })
    end

  fun openBytevectorOutputPort (transOpt : V.transcoder option) : V.scm_val * (unit -> V.scm_val) =
    let
      val chunks : Word8Vector.vector list ref = ref []
      val lenRef : int ref = ref 0
      val binPort = V.PortState {
        id = V.freshPortId (),
        name = "<bytevector-output>",
        dir = V.PortOut,
        textual = false,
        closed = ref false,
        transcoder = NONE,
        bufferMode = ref V.BufBlock,
        pos = ref 0,
        lookaheadBytes = ref [],
        lookaheadChars = ref [],
        pendingCR = ref false,
        backing = V.BackBytesOut {chunks = chunks, len = lenRef}
      }
      val port =
        case transOpt of
          NONE => V.Port binPort
        | SOME tr =>
            V.Port (V.PortState {
              id = V.freshPortId (),
              name = "<bytevector-output>",
              dir = V.PortOut,
              textual = true,
              closed = ref false,
              transcoder = SOME tr,
              bufferMode = ref V.BufBlock,
              pos = ref 0,
              lookaheadBytes = ref [],
              lookaheadChars = ref [],
              pendingCR = ref false,
              backing = V.BackTranscoded {
                inner = binPort,
                transcoder = tr,
                utf16Little = ref NONE,
                pendingCR = ref false
              }
            })
      fun extract () =
        let
          val all = Word8Vector.concat (List.rev (!chunks))
          val arr = Word8Array.array (Word8Vector.length all, 0w0)
        in
          Word8Array.copyVec {src = all, dst = arr, di = 0};
          chunks := [];
          lenRef := 0;
          (case port of
             V.Port (V.PortState ps) => #pos ps := 0
           | _ => ());
          V.Bytevec (arr, true)
        end
    in
      (port, extract)
    end

  fun openStringInputPort (s : string) : V.scm_val =
    let
      val codes = Array.fromList (Utf8.explode s)
    in
      V.Port (V.PortState {
        id = V.freshPortId (),
        name = "<string-input>",
        dir = V.PortIn,
        textual = true,
        closed = ref false,
        transcoder = NONE,
        bufferMode = ref V.BufBlock,
        pos = ref 0,
        lookaheadBytes = ref [],
        lookaheadChars = ref [],
        pendingCR = ref false,
        backing = V.BackStrIn {codes = codes, cursor = ref 0}
      })
    end

  fun openStringOutputPort () : V.scm_val * (unit -> string) =
    let
      val chunks : int list list ref = ref []
      val lenRef : int ref = ref 0
      val port = V.Port (V.PortState {
        id = V.freshPortId (),
        name = "<string-output>",
        dir = V.PortOut,
        textual = true,
        closed = ref false,
        transcoder = NONE,
        bufferMode = ref V.BufBlock,
        pos = ref 0,
        lookaheadBytes = ref [],
        lookaheadChars = ref [],
        pendingCR = ref false,
        backing = V.BackStrOut {chunks = chunks, len = lenRef}
      })
      fun extract () =
        let
          val allCodes = List.concat (List.rev (!chunks))
        in
          chunks := [];
          lenRef := 0;
          (case port of
             V.Port (V.PortState ps) => #pos ps := 0
           | _ => ());
          Utf8.implode allCodes
        end
    in
      (port, extract)
    end

  fun mkCustomPort (name, dir, textual, backing) : V.scm_val =
    V.Port (V.PortState {
      id = V.freshPortId (),
      name = name,
      dir = dir,
      textual = textual,
      closed = ref false,
      transcoder = NONE,
      bufferMode = ref V.BufBlock,
      pos = ref 0,
      lookaheadBytes = ref [],
      lookaheadChars = ref [],
      pendingCR = ref false,
      backing = backing
    })

  fun makeCustomBinaryInputPort (id, readFn, getPos, setPos, closeFn) =
    mkCustomPort (id, V.PortIn, false, V.BackCustomBin (V.CustomPortOps {
      readFn = SOME readFn, writeFn = NONE, readStrFn = NONE, writeStrFn = NONE,
      getPosFn = getPos, setPosFn = setPos, closeFn = closeFn
    }))

  fun makeCustomBinaryOutputPort (id, writeFn, getPos, setPos, closeFn) =
    mkCustomPort (id, V.PortOut, false, V.BackCustomBin (V.CustomPortOps {
      readFn = NONE, writeFn = SOME writeFn, readStrFn = NONE, writeStrFn = NONE,
      getPosFn = getPos, setPosFn = setPos, closeFn = closeFn
    }))

  fun makeCustomBinaryInputOutputPort (id, readFn, writeFn, getPos, setPos, closeFn) =
    mkCustomPort (id, V.PortInOut, false, V.BackCustomBin (V.CustomPortOps {
      readFn = SOME readFn, writeFn = SOME writeFn, readStrFn = NONE, writeStrFn = NONE,
      getPosFn = getPos, setPosFn = setPos, closeFn = closeFn
    }))

  fun makeCustomTextualInputPort (id, readStrFn, getPos, setPos, closeFn) =
    mkCustomPort (id, V.PortIn, true, V.BackCustomTxt (V.CustomPortOps {
      readFn = NONE, writeFn = NONE, readStrFn = SOME readStrFn, writeStrFn = NONE,
      getPosFn = getPos, setPosFn = setPos, closeFn = closeFn
    }))

  fun makeCustomTextualOutputPort (id, writeStrFn, getPos, setPos, closeFn) =
    mkCustomPort (id, V.PortOut, true, V.BackCustomTxt (V.CustomPortOps {
      readFn = NONE, writeFn = NONE, readStrFn = NONE, writeStrFn = SOME writeStrFn,
      getPosFn = getPos, setPosFn = setPos, closeFn = closeFn
    }))

  fun makeCustomTextualInputOutputPort (id, readStrFn, writeStrFn, getPos, setPos, closeFn) =
    mkCustomPort (id, V.PortInOut, true, V.BackCustomTxt (V.CustomPortOps {
      readFn = NONE, writeFn = NONE, readStrFn = SOME readStrFn, writeStrFn = SOME writeStrFn,
      getPosFn = getPos, setPosFn = setPos, closeFn = closeFn
    }))

  fun transcodedPort (V.Port (bin as V.PortState b), tr : V.transcoder) : V.scm_val port_res =
        if #textual b then assertErr ("transcoded-port", "expected binary port", [V.Port bin])
        else if !(#closed b) then assertErr ("transcoded-port", "binary port is closed", [V.Port bin])
        else
          let
            val innerClone = V.PortState {
              id = #id b,
              name = #name b,
              dir = #dir b,
              textual = false,
              closed = ref false,
              transcoder = NONE,
              bufferMode = #bufferMode b,
              pos = #pos b,
              lookaheadBytes = ref (!(#lookaheadBytes b)),
              lookaheadChars = ref [],
              pendingCR = ref false,
              backing = #backing b
            }
            val () = #lookaheadBytes b := []
            val () = #closed b := true
          in
            PortOk (V.Port (V.PortState {
              id = V.freshPortId (),
              name = #name b,
              dir = #dir b,
              textual = true,
              closed = ref false,
              transcoder = SOME tr,
              bufferMode = #bufferMode b,
              pos = ref 0,
              lookaheadBytes = ref [],
              lookaheadChars = ref [],
              pendingCR = ref false,
              backing = V.BackTranscoded {
                inner = innerClone,
                transcoder = tr,
                utf16Little = ref NONE,
                pendingCR = ref false
              }
            }))
          end
    | transcodedPort (other, _) = assertErr ("transcoded-port", "expected binary port", [other])

  (* ---- Port predicates and properties ---- *)

  fun isPort (V.Port _) = true
    | isPort _ = false

  fun isInputPort (V.Port (V.PortState p)) = #dir p = V.PortIn orelse #dir p = V.PortInOut
    | isInputPort _ = false

  fun isOutputPort (V.Port (V.PortState p)) = #dir p = V.PortOut orelse #dir p = V.PortInOut
    | isOutputPort _ = false

  fun isBinaryPort (V.Port (V.PortState p)) = not (#textual p)
    | isBinaryPort _ = false

  fun isTextualPort (V.Port (V.PortState p)) = #textual p
    | isTextualPort _ = false

  fun isPortClosed (V.Port (V.PortState p)) = PortOk (!(#closed p))
    | isPortClosed other = assertErr ("port-closed?", "expected port", [other])

  fun portTranscoder (V.Port (V.PortState p)) = PortOk (#transcoder p)
    | portTranscoder other = assertErr ("port-transcoder", "expected port", [other])

  fun outputPortBufferMode (V.Port (V.PortState p)) =
        if #dir p = V.PortOut orelse #dir p = V.PortInOut then PortOk (!(#bufferMode p))
        else assertErr ("output-port-buffer-mode", "expected output port", [V.Port (V.PortState p)])
    | outputPortBufferMode other = assertErr ("output-port-buffer-mode", "expected output port", [other])

  fun backingHasPos (V.BackFile _) = true
    | backingHasPos (V.BackBytesIn _) = true
    | backingHasPos (V.BackBytesOut _) = true
    | backingHasPos (V.BackStrIn _) = true
    | backingHasPos (V.BackStrOut _) = true
    | backingHasPos (V.BackCustomBin (V.CustomPortOps ops)) = Option.isSome (#getPosFn ops)
    | backingHasPos (V.BackCustomTxt (V.CustomPortOps ops)) = Option.isSome (#getPosFn ops)
    | backingHasPos (V.BackTranscoded {inner = V.PortState ip, ...}) = backingHasPos (#backing ip)
    | backingHasPos _ = false

  fun backingHasSetPos (V.BackFile _) = true
    | backingHasSetPos (V.BackBytesIn _) = true
    | backingHasSetPos (V.BackStrIn _) = true
    | backingHasSetPos (V.BackCustomBin (V.CustomPortOps ops)) = Option.isSome (#setPosFn ops)
    | backingHasSetPos (V.BackCustomTxt (V.CustomPortOps ops)) = Option.isSome (#setPosFn ops)
    | backingHasSetPos (V.BackTranscoded {inner = V.PortState ip, ...}) = backingHasSetPos (#backing ip)
    | backingHasSetPos _ = false

  fun portHasPosition (V.Port (V.PortState p)) = backingHasPos (#backing p)
    | portHasPosition _ = false

  fun portHasSetPosition (V.Port (V.PortState p)) = backingHasSetPos (#backing p)
    | portHasSetPosition _ = false

  fun portPosition (V.Port (ps as V.PortState p)) =
        if !(#closed p) then assertErr ("port-position", "port is closed", [V.Port ps])
        else if not (backingHasPos (#backing p)) then
          assertErr ("port-position", "port does not support port-position", [V.Port ps])
        else
          (case #backing p of
             V.BackBytesIn {cursor, ...} =>
               PortOk (!cursor - List.length (!(#lookaheadBytes p)))
           | V.BackStrIn {cursor, ...} =>
               PortOk (!cursor - List.length (!(#lookaheadChars p)))
           | V.BackCustomBin (V.CustomPortOps ops) =>
               (case #getPosFn ops of
                  SOME f => PortOk (f ())
                | NONE => assertErr ("port-position", "unsupported", [V.Port ps]))
           | V.BackCustomTxt (V.CustomPortOps ops) =>
               (case #getPosFn ops of
                  SOME f => PortOk (f ())
                | NONE => assertErr ("port-position", "unsupported", [V.Port ps]))
           | V.BackFile {fd, ...} =>
               let
                 val cur = Position.toInt (Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_CUR))
               in
                 PortOk (cur - List.length (!(#lookaheadBytes p)))
               end
           | _ => PortOk (!(#pos p)))
    | portPosition other = assertErr ("port-position", "expected port", [other])

  fun setPortPosition (V.Port (ps as V.PortState p), pos : int) =
        if !(#closed p) then assertErr ("set-port-position!", "port is closed", [V.Port ps])
        else if pos < 0 then portErr (R.rtdIoInvalidPosition, "set-port-position!", "negative position", [V.Fix pos])
        else
          (case #backing p of
             V.BackBytesIn {bytes, cursor} =>
               if pos > Word8Vector.length bytes then
                 portErr (R.rtdIoInvalidPosition, "set-port-position!", "position out of range", [V.Fix pos])
               else
                 (cursor := pos; #lookaheadBytes p := []; #pos p := pos; PortOk ())
           | V.BackStrIn {codes, cursor} =>
               if pos > Array.length codes then
                 portErr (R.rtdIoInvalidPosition, "set-port-position!", "position out of range", [V.Fix pos])
               else
                 (cursor := pos; #lookaheadChars p := []; #pos p := pos; PortOk ())
           | V.BackFile {fd, ...} =>
               (ignore (Posix.IO.lseek (fd, Position.fromInt pos, Posix.IO.SEEK_SET));
                #lookaheadBytes p := [];
                #pos p := pos;
                PortOk ())
           | V.BackCustomBin (V.CustomPortOps ops) =>
               (case #setPosFn ops of
                  SOME f => (f pos; #lookaheadBytes p := []; #pos p := pos; PortOk ())
                | NONE => assertErr ("set-port-position!", "unsupported", [V.Port ps]))
           | V.BackCustomTxt (V.CustomPortOps ops) =>
               (case #setPosFn ops of
                  SOME f => (f pos; #lookaheadChars p := []; #pos p := pos; PortOk ())
                | NONE => assertErr ("set-port-position!", "unsupported", [V.Port ps]))
           | V.BackTranscoded {inner, utf16Little, pendingCR, ...} =>
               (case setPortPosition (V.Port inner, pos) of
                  PortOk () =>
                    (#lookaheadChars p := []; pendingCR := false; utf16Little := NONE; #pos p := pos; PortOk ())
                | PortErr e => PortErr e)
           | _ => assertErr ("set-port-position!", "port does not support set-port-position!", [V.Port ps]))
    | setPortPosition (other, _) = assertErr ("set-port-position!", "expected port", [other])

  fun closePort (V.Port (V.PortState p)) : unit port_res =
        if !(#closed p) then PortOk ()
        else
          let
            val () = #closed p := true
            val res =
              case #backing p of
                V.BackFile {fd, ...} => ((Posix.IO.close fd; PortOk ()) handle OS.SysErr (m, _) => portErr (R.rtdIo, "close-port", m, []))
              | V.BackCustomBin (V.CustomPortOps ops) =>
                  (case #closeFn ops of SOME f => (f (); PortOk ()) | NONE => PortOk ())
              | V.BackCustomTxt (V.CustomPortOps ops) =>
                  (case #closeFn ops of SOME f => (f (); PortOk ()) | NONE => PortOk ())
              | V.BackTranscoded {inner, ...} => closePort (V.Port inner)
              | _ => PortOk ()
          in
            res
          end
    | closePort other = assertErr ("close-port", "expected port", [other])

  fun flushOutputPort (V.Port (ps as V.PortState p)) : unit port_res =
        if !(#closed p) then PortOk ()
        else
          (case #backing p of
             V.BackStdOut =>
               (TextIO.flushOut TextIO.stdOut;
                (case !transcriptOut of SOME tr => TextIO.flushOut tr | NONE => ());
                PortOk ())
           | V.BackStdErr => (TextIO.flushOut TextIO.stdErr; PortOk ())
           | _ => PortOk ())
    | flushOutputPort other = assertErr ("flush-output-port", "expected port", [other])

  (* ---- Raw binary read / write ---- *)

  fun readRawByte (ps as V.PortState p) : Word8.word option port_res =
    if !(#closed p) then assertErr ("get-u8", "port is closed", [V.Port ps])
    else if #textual p then assertErr ("get-u8", "expected binary port", [V.Port ps])
    else if not (#dir p = V.PortIn orelse #dir p = V.PortInOut) then
      assertErr ("get-u8", "expected input port", [V.Port ps])
    else
      case !(#lookaheadBytes p) of
        b :: rest => (#lookaheadBytes p := rest; #pos p := !(#pos p) + 1; PortOk (SOME b))
      | [] =>
          case #backing p of
            V.BackStdIn =>
              (let val v = Posix.IO.readVec (Posix.FileSys.stdin, 1) in
                 if Word8Vector.length v = 0 then PortOk NONE
                 else (#pos p := !(#pos p) + 1; PortOk (SOME (Word8Vector.sub (v, 0))))
               end handle OS.SysErr (m, _) => portErr (R.rtdIoRead, "get-u8", m, [V.Port ps]))
          | V.BackFile {fd, ...} =>
              (let val v = Posix.IO.readVec (fd, 1) in
                 if Word8Vector.length v = 0 then PortOk NONE
                 else (#pos p := !(#pos p) + 1; PortOk (SOME (Word8Vector.sub (v, 0))))
               end handle OS.SysErr (m, _) => portErr (R.rtdIoRead, "get-u8", m, [V.Port ps]))
          | V.BackBytesIn {bytes, cursor} =>
              let val i = !cursor in
                if i >= Word8Vector.length bytes then PortOk NONE
                else (cursor := i + 1; #pos p := !(#pos p) + 1; PortOk (SOME (Word8Vector.sub (bytes, i))))
              end
          | V.BackCustomBin (V.CustomPortOps ops) =>
              (case #readFn ops of
                 NONE => assertErr ("get-u8", "custom port has no read procedure", [V.Port ps])
               | SOME f =>
                   let
                     val buf = Word8Array.array (1, 0w0)
                     val got = f (buf, 0, 1)
                   in
                     if got <= 0 then PortOk NONE
                     else (#pos p := !(#pos p) + 1; PortOk (SOME (Word8Array.sub (buf, 0))))
                   end)
          | _ => assertErr ("get-u8", "unsupported binary input backing", [V.Port ps])

  fun lookaheadU8 (V.Port (ps as V.PortState p)) =
        (case !(#lookaheadBytes p) of
           b :: _ => PortOk (V.Fix (Word8.toInt b))
         | [] =>
             case readRawByte ps of
               PortOk NONE => PortOk V.Eof
             | PortOk (SOME b) =>
                 (#lookaheadBytes p := [b];
                  #pos p := !(#pos p) - 1;
                  PortOk (V.Fix (Word8.toInt b)))
             | PortErr e => PortErr e)
    | lookaheadU8 other = assertErr ("lookahead-u8", "expected binary input port", [other])

  fun getU8 (V.Port ps) =
        (case readRawByte ps of
           PortOk NONE => PortOk V.Eof
         | PortOk (SOME b) => PortOk (V.Fix (Word8.toInt b))
         | PortErr e => PortErr e)
    | getU8 other = assertErr ("get-u8", "expected binary input port", [other])

  fun getBytevectorN (V.Port ps, n : int) =
        if n < 0 then assertErr ("get-bytevector-n", "negative count", [V.Fix n])
        else if n = 0 then PortOk (V.Bytevec (Word8Array.array (0, 0w0), true))
        else
          let
            val buf = Word8Array.array (n, 0w0)
            fun loop i =
              if i >= n then PortOk (V.Bytevec (buf, true))
              else
                case readRawByte ps of
                  PortOk (SOME b) => (Word8Array.update (buf, i, b); loop (i + 1))
                | PortOk NONE =>
                    if i = 0 then PortOk V.Eof
                    else
                      let val trimmed = Word8Array.array (i, 0w0) in
                        Word8Array.copy {src = buf, dst = trimmed, di = 0};
                        (* wait: ArraySlice copy only first i bytes *)
                        let
                          fun cp j = if j >= i then () else (Word8Array.update (trimmed, j, Word8Array.sub (buf, j)); cp (j + 1))
                        in
                          cp 0;
                          PortOk (V.Bytevec (trimmed, true))
                        end
                      end
                | PortErr e => PortErr e
          in
            loop 0
          end
    | getBytevectorN (other, _) = assertErr ("get-bytevector-n", "expected binary input port", [other])

  fun getBytevectorNMut (V.Port ps, arr : Word8Array.array, start : int, count : int) =
        if start < 0 orelse count < 0 orelse start + count > Word8Array.length arr then
          assertErr ("get-bytevector-n!", "bounds out of range", [])
        else if count = 0 then PortOk (V.Fix 0)
        else
          let
            fun loop i =
              if i >= count then PortOk (V.Fix i)
              else
                case readRawByte ps of
                  PortOk (SOME b) => (Word8Array.update (arr, start + i, b); loop (i + 1))
                | PortOk NONE => if i = 0 then PortOk V.Eof else PortOk (V.Fix i)
                | PortErr e => PortErr e
          in
            loop 0
          end
    | getBytevectorNMut (other, _, _, _) = assertErr ("get-bytevector-n!", "expected binary input port", [other])

  fun getBytevectorSome (V.Port (ps as V.PortState p)) =
        (case !(#lookaheadBytes p) of
           b :: rest =>
             (#lookaheadBytes p := rest;
              #pos p := !(#pos p) + 1;
              PortOk (V.Bytevec (Word8Array.array (1, b), true)))
         | [] =>
             case readRawByte ps of
               PortOk NONE => PortOk V.Eof
             | PortOk (SOME b) => PortOk (V.Bytevec (Word8Array.array (1, b), true))
             | PortErr e => PortErr e)
    | getBytevectorSome other = assertErr ("get-bytevector-some", "expected binary input port", [other])

  fun getBytevectorAll (V.Port ps) =
        let
          fun loop acc =
            case readRawByte ps of
              PortOk (SOME b) => loop (b :: acc)
            | PortOk NONE =>
                if List.null acc then PortOk V.Eof
                else
                  let
                    val bs = List.rev acc
                    val arr = Word8Array.array (List.length bs, 0w0)
                    fun fill (_, []) = ()
                      | fill (i, b :: rest) = (Word8Array.update (arr, i, b); fill (i + 1, rest))
                  in
                    fill (0, bs);
                    PortOk (V.Bytevec (arr, true))
                  end
            | PortErr e => PortErr e
        in
          loop []
        end
    | getBytevectorAll other = assertErr ("get-bytevector-all", "expected binary input port", [other])

  fun writeRawBytes (ps as V.PortState p, vec : Word8Vector.vector, start : int, count : int) : unit port_res =
    if !(#closed p) then assertErr ("put-bytevector", "port is closed", [V.Port ps])
    else if #textual p then assertErr ("put-bytevector", "expected binary port", [V.Port ps])
    else if not (#dir p = V.PortOut orelse #dir p = V.PortInOut) then
      assertErr ("put-bytevector", "expected output port", [V.Port ps])
    else if start < 0 orelse count < 0 orelse start + count > Word8Vector.length vec then
      assertErr ("put-bytevector", "bounds out of range", [])
    else if count = 0 then PortOk ()
    else
      case #backing p of
        V.BackStdOut =>
          let
            val sl = Word8VectorSlice.slice (vec, start, SOME count)
            val s = Byte.bytesToString (Word8VectorSlice.vector sl)
          in
            TextIO.output (TextIO.stdOut, s);
            (case !transcriptOut of SOME tr => TextIO.output (tr, s) | NONE => ());
            #pos p := !(#pos p) + count;
            PortOk ()
          end
      | V.BackStdErr =>
          let
            val sl = Word8VectorSlice.slice (vec, start, SOME count)
          in
            TextIO.output (TextIO.stdErr, Byte.bytesToString (Word8VectorSlice.vector sl));
            #pos p := !(#pos p) + count;
            PortOk ()
          end
      | V.BackFile {fd, ...} =>
          (let
             fun writeAll (off, left) =
               if left <= 0 then ()
               else
                 let
                   val sl = Word8VectorSlice.slice (vec, off, SOME left)
                   val n = Posix.IO.writeVec (fd, sl)
                 in
                   if n <= 0 then raise OS.SysErr ("short write", NONE)
                   else writeAll (off + n, left - n)
                 end
           in
             writeAll (start, count);
             #pos p := !(#pos p) + count;
             PortOk ()
           end handle OS.SysErr (m, _) => portErr (R.rtdIoWrite, "put-bytevector", m, [V.Port ps]))
      | V.BackBytesOut {chunks, len} =>
          let
            val sl = Word8VectorSlice.vector (Word8VectorSlice.slice (vec, start, SOME count))
          in
            chunks := sl :: !chunks;
            len := !len + count;
            #pos p := !(#pos p) + count;
            PortOk ()
          end
      | V.BackCustomBin (V.CustomPortOps ops) =>
          (case #writeFn ops of
             NONE => assertErr ("put-bytevector", "custom port has no write procedure", [V.Port ps])
           | SOME f =>
               let
                 fun writeAll (off, left) =
                   if left <= 0 then PortOk ()
                   else
                     let val n = f (vec, off, left) in
                       if n <= 0 then portErr (R.rtdIoWrite, "put-bytevector", "custom port wrote 0 bytes", [V.Port ps])
                       else (#pos p := !(#pos p) + n; writeAll (off + n, left - n))
                     end
               in
                 writeAll (start, count)
               end)
      | _ => assertErr ("put-bytevector", "unsupported binary output backing", [V.Port ps])

  fun putU8 (V.Port ps, b : int) =
        if b < 0 orelse b > 255 then assertErr ("put-u8", "octet out of range 0..255", [V.Fix b])
        else writeRawBytes (ps, Word8Vector.fromList [Word8.fromInt b], 0, 1)
    | putU8 (other, _) = assertErr ("put-u8", "expected binary output port", [other])

  fun putBytevector (V.Port ps, vec, start, count) = writeRawBytes (ps, vec, start, count)
    | putBytevector (other, _, _, _) = assertErr ("put-bytevector", "expected binary output port", [other])

  fun isU8Ready (V.Port (ps as V.PortState p)) =
        if !(#closed p) then assertErr ("u8-ready?", "port is closed", [V.Port ps])
        else if #textual p then assertErr ("u8-ready?", "expected binary port", [V.Port ps])
        else
          (case !(#lookaheadBytes p) of
             _ :: _ => PortOk true
           | [] =>
               case #backing p of
                 V.BackBytesIn _ => PortOk true
               | V.BackFile {fd, ...} =>
                   let
                     val pd = OS.IO.pollDesc (Posix.FileSys.fdToIOD fd)
                     val ready =
                       case pd of
                         NONE => true
                       | SOME desc =>
                           not (List.null (OS.IO.poll ([OS.IO.pollIn desc], SOME Time.zeroTime)))
                   in
                     PortOk ready
                   end
               | _ => PortOk true)
    | isU8Ready other = assertErr ("u8-ready?", "expected binary input port", [other])

  (* ---- Transcoded textual decoding (UTF-8 / UTF-16 LE/BE/BOM / Latin-1) & 7 EOL styles ---- *)

  fun unreadRawByte (V.PortState ip, b : Word8.word) : unit =
    (#lookaheadBytes ip := b :: !(#lookaheadBytes ip);
     #pos ip := !(#pos ip) - 1)

  fun decodeErrorAction (errMode : V.port_err_mode, portVal : V.scm_val, msg : string) : int option port_res =
    case errMode of
      V.ErrRaise => portErr (R.rtdIoDecoding, "get-char", msg, [portVal])
    | V.ErrReplace => PortOk (SOME 0xFFFD)
    | V.ErrIgnore => PortOk NONE

  fun decodeUtf8One (inner : V.port_state, errMode : V.port_err_mode, portVal : V.scm_val) : int option port_res =
    case readRawByte inner of
      PortErr e => PortErr e
    | PortOk NONE => PortOk NONE
    | PortOk (SOME b0) =>
        let
          val w0 = Word8.toInt b0
          fun retry () = decodeUtf8One (inner, errMode, portVal)
          fun bad msg =
            case decodeErrorAction (errMode, portVal, msg) of
              PortOk NONE => retry ()
            | res => res
          fun readCont (minNext, maxNext) : int option port_res =
            case readRawByte inner of
              PortErr e => PortErr e
            | PortOk NONE => PortOk (SOME ~1)
            | PortOk (SOME bx) =>
                let val wx = Word8.toInt bx in
                  if wx >= minNext andalso wx <= maxNext then PortOk (SOME wx)
                  else (unreadRawByte (inner, bx); PortOk (SOME ~1))
                end
        in
          if w0 < 0x80 then PortOk (SOME w0)
          else if w0 >= 0xC2 andalso w0 <= 0xDF then
            (case readCont (0x80, 0xBF) of
               PortErr e => PortErr e
             | PortOk NONE => PortOk NONE
             | PortOk (SOME ~1) => bad "truncated or invalid UTF-8 2-byte sequence"
             | PortOk (SOME w1) => PortOk (SOME ((w0 - 0xC0) * 64 + (w1 - 0x80))))
          else if w0 >= 0xE0 andalso w0 <= 0xEF then
            let
              val min1 = if w0 = 0xE0 then 0xA0 else 0x80
              val max1 = if w0 = 0xED then 0x9F else 0xBF
            in
              case readCont (min1, max1) of
                PortErr e => PortErr e
              | PortOk (SOME ~1) => bad "invalid UTF-8 3-byte sequence"
              | PortOk (SOME w1) =>
                  (case readCont (0x80, 0xBF) of
                     PortErr e => PortErr e
                   | PortOk (SOME ~1) => bad "invalid UTF-8 3-byte sequence"
                   | PortOk (SOME w2) =>
                       PortOk (SOME (((w0 - 0xE0) * 4096) + ((w1 - 0x80) * 64) + (w2 - 0x80)))
                   | PortOk NONE => bad "invalid UTF-8 3-byte sequence")
              | PortOk NONE => bad "invalid UTF-8 3-byte sequence"
            end
          else if w0 >= 0xF0 andalso w0 <= 0xF4 then
            let
              val min1 = if w0 = 0xF0 then 0x90 else 0x80
              val max1 = if w0 = 0xF4 then 0x8F else 0xBF
            in
              case readCont (min1, max1) of
                PortErr e => PortErr e
              | PortOk (SOME ~1) => bad "invalid UTF-8 4-byte sequence"
              | PortOk (SOME w1) =>
                  (case readCont (0x80, 0xBF) of
                     PortErr e => PortErr e
                   | PortOk (SOME ~1) => bad "invalid UTF-8 4-byte sequence"
                   | PortOk (SOME w2) =>
                       (case readCont (0x80, 0xBF) of
                          PortErr e => PortErr e
                        | PortOk (SOME ~1) => bad "invalid UTF-8 4-byte sequence"
                        | PortOk (SOME w3) =>
                            PortOk (SOME (((w0 - 0xF0) * 262144) + ((w1 - 0x80) * 4096)
                                          + ((w2 - 0x80) * 64) + (w3 - 0x80)))
                        | PortOk NONE => bad "invalid UTF-8 4-byte sequence")
                   | PortOk NONE => bad "invalid UTF-8 4-byte sequence")
              | PortOk NONE => bad "invalid UTF-8 4-byte sequence"
            end
          else
            bad "invalid UTF-8 leading byte"
        end

  fun decodeUtf16One (inner : V.port_state, utf16Little : bool option ref,
                      errMode : V.port_err_mode, portVal : V.scm_val) : int option port_res =
    let
      fun readUnit (isLE : bool) : (int * bool) option port_res =
        case readRawByte inner of
          PortErr e => PortErr e
        | PortOk NONE => PortOk NONE
        | PortOk (SOME b0) =>
            case readRawByte inner of
              PortErr e => PortErr e
            | PortOk NONE => PortOk (SOME (~1, true))
            | PortOk (SOME b1) =>
                let
                  val w0 = Word8.toInt b0
                  val w1 = Word8.toInt b1
                  val u = if isLE then w0 + w1 * 256 else w0 * 256 + w1
                in
                  PortOk (SOME (u, false))
                end
      fun bad msg =
        case decodeErrorAction (errMode, portVal, msg) of
          PortOk NONE => decodeUtf16One (inner, utf16Little, errMode, portVal)
        | res => res
      fun finishUnit (isLE : bool, u : int) : int option port_res =
        if u >= 0xD800 andalso u <= 0xDBFF then
          (case readUnit isLE of
             PortErr e => PortErr e
           | PortOk NONE => bad "lone high surrogate at EOF in UTF-16"
           | PortOk (SOME (_, true)) => bad "truncated UTF-16 low surrogate"
           | PortOk (SOME (u2, false)) =>
               if u2 >= 0xDC00 andalso u2 <= 0xDFFF then
                 PortOk (SOME (0x10000 + (u - 0xD800) * 1024 + (u2 - 0xDC00)))
               else
                 bad "invalid low surrogate in UTF-16")
        else if u >= 0xDC00 andalso u <= 0xDFFF then
          bad "unexpected low surrogate in UTF-16"
        else
          PortOk (SOME u)
    in
      case !utf16Little of
        SOME isLE =>
          (case readUnit isLE of
             PortErr e => PortErr e
           | PortOk NONE => PortOk NONE
           | PortOk (SOME (_, true)) => bad "odd byte count at EOF in UTF-16"
           | PortOk (SOME (u, false)) => finishUnit (isLE, u))
      | NONE =>
          (case readUnit false of
             PortErr e => PortErr e
           | PortOk NONE => (utf16Little := SOME false; PortOk NONE)
           | PortOk (SOME (_, true)) => (utf16Little := SOME false; bad "odd byte count at EOF in UTF-16")
           | PortOk (SOME (u, false)) =>
               if u = 0xFEFF then
                 (utf16Little := SOME false; decodeUtf16One (inner, utf16Little, errMode, portVal))
               else if u = 0xFFFE then
                 (utf16Little := SOME true; decodeUtf16One (inner, utf16Little, errMode, portVal))
               else
                 (utf16Little := SOME false; finishUnit (false, u)))
    end

  fun decodeCodePoint (inner : V.port_state, V.Transcoder tr, utf16Little : bool option ref,
                       portVal : V.scm_val) : int option port_res =
    case #codec tr of
      V.CodecLatin1 =>
        (case readRawByte inner of
           PortErr e => PortErr e
         | PortOk NONE => PortOk NONE
         | PortOk (SOME b) => PortOk (SOME (Word8.toInt b)))
    | V.CodecUtf8 => decodeUtf8One (inner, #errorMode tr, portVal)
    | V.CodecUtf16 => decodeUtf16One (inner, utf16Little, #errorMode tr, portVal)

  fun readRawChar (ps as V.PortState p) : int option port_res =
    if !(#closed p) then assertErr ("get-char", "port is closed", [V.Port ps])
    else if not (#textual p) then assertErr ("get-char", "expected textual port", [V.Port ps])
    else if not (#dir p = V.PortIn orelse #dir p = V.PortInOut) then
      assertErr ("get-char", "expected input port", [V.Port ps])
    else
      case !(#lookaheadChars p) of
        c :: rest => (#lookaheadChars p := rest; #pos p := !(#pos p) + 1; PortOk (SOME c))
      | [] =>
          case #backing p of
            V.BackStdIn =>
              (case TextIO.input1 TextIO.stdIn of
                 NONE => PortOk NONE
               | SOME c0 =>
                   let
                     val w0 = Char.ord c0
                   in
                     if w0 < 0x80 then (#pos p := !(#pos p) + 1; PortOk (SOME w0))
                     else
                       let
                         val need =
                           if w0 >= 0xC2 andalso w0 <= 0xDF then 1
                           else if w0 >= 0xE0 andalso w0 <= 0xEF then 2
                           else if w0 >= 0xF0 andalso w0 <= 0xF4 then 3
                           else 0
                         fun readMore (0, acc) = Byte.bytesToString (Word8Vector.fromList (List.rev acc))
                           | readMore (k, acc) =
                               case TextIO.input1 TextIO.stdIn of
                                 NONE => Byte.bytesToString (Word8Vector.fromList (List.rev acc))
                               | SOME cx => readMore (k - 1, Word8.fromInt (Char.ord cx) :: acc)
                         val s = readMore (need, [Word8.fromInt w0])
                         val cp = case Utf8.explode s of c :: _ => c | [] => 0xFFFD
                       in
                         #pos p := !(#pos p) + 1;
                         PortOk (SOME cp)
                       end
                   end)
          | V.BackStrIn {codes, cursor} =>
              let val i = !cursor in
                if i >= Array.length codes then PortOk NONE
                else (cursor := i + 1; #pos p := !(#pos p) + 1; PortOk (SOME (Array.sub (codes, i))))
              end
          | V.BackCustomTxt (V.CustomPortOps ops) =>
              (case #readStrFn ops of
                 NONE => assertErr ("get-char", "custom textual port has no read procedure", [V.Port ps])
               | SOME f =>
                   let
                     val arr = Array.array (1, 0)
                     val got = f (arr, 0, 1)
                   in
                     if got <= 0 then PortOk NONE
                     else (#pos p := !(#pos p) + 1; PortOk (SOME (Array.sub (arr, 0))))
                   end)
          | V.BackTranscoded {inner, transcoder as V.Transcoder tr, utf16Little, ...} =>
              let
                val eol = #eolStyle tr
                fun nextRaw () = decodeCodePoint (inner, transcoder, utf16Little, V.Port ps)
              in
                case nextRaw () of
                  PortErr e => PortErr e
                | PortOk NONE => PortOk NONE
                | PortOk (SOME cp) =>
                    let
                      val normalized =
                        case eol of
                          V.EolNone => PortOk (SOME cp)
                        | V.EolLf => PortOk (SOME cp)
                        | V.EolCr => PortOk (SOME (if cp = 13 then 10 else cp))
                        | V.EolNel => PortOk (SOME (if cp = 0x85 then 10 else cp))
                        | V.EolLs => PortOk (SOME (if cp = 0x2028 then 10 else cp))
                        | V.EolCrlf =>
                            if cp <> 13 then PortOk (SOME cp)
                            else
                              (case nextRaw () of
                                 PortErr e => PortErr e
                               | PortOk NONE => PortOk (SOME 13)
                               | PortOk (SOME 10) => PortOk (SOME 10)
                               | PortOk (SOME c2) =>
                                   (#lookaheadChars p := [c2]; PortOk (SOME 13)))
                        | V.EolCrnel =>
                            if cp <> 13 then PortOk (SOME (if cp = 0x85 then 10 else cp))
                            else
                              (case nextRaw () of
                                 PortErr e => PortErr e
                               | PortOk NONE => PortOk (SOME 13)
                               | PortOk (SOME 0x85) => PortOk (SOME 10)
                               | PortOk (SOME c2) =>
                                   (#lookaheadChars p := [c2]; PortOk (SOME 13)))
                    in
                      case normalized of
                        PortOk (SOME c) => (#pos p := !(#pos p) + 1; PortOk (SOME c))
                      | other => other
                    end
              end
          | _ => assertErr ("get-char", "unsupported textual input backing", [V.Port ps])

  fun lookaheadChar (V.Port (ps as V.PortState p)) =
        (case !(#lookaheadChars p) of
           c :: _ => PortOk (V.Char c)
         | [] =>
             case readRawChar ps of
               PortOk NONE => PortOk V.Eof
             | PortOk (SOME c) =>
                 (#lookaheadChars p := [c];
                  #pos p := !(#pos p) - 1;
                  PortOk (V.Char c))
             | PortErr e => PortErr e)
    | lookaheadChar other = assertErr ("lookahead-char", "expected textual input port", [other])

  fun getChar (V.Port ps) =
        (case readRawChar ps of
           PortOk NONE => PortOk V.Eof
         | PortOk (SOME c) => PortOk (V.Char c)
         | PortErr e => PortErr e)
    | getChar other = assertErr ("get-char", "expected textual input port", [other])

  fun getStringN (V.Port ps, n : int) =
        if n < 0 then assertErr ("get-string-n", "negative count", [V.Fix n])
        else if n = 0 then PortOk (V.Str (Array.array (0, 0), true))
        else
          let
            fun loop (0, acc) = PortOk (V.Str (Array.fromList (List.rev acc), true))
              | loop (k, acc) =
                  case readRawChar ps of
                    PortOk (SOME c) => loop (k - 1, c :: acc)
                  | PortOk NONE =>
                      if List.null acc then PortOk V.Eof
                      else PortOk (V.Str (Array.fromList (List.rev acc), true))
                  | PortErr e => PortErr e
          in
            loop (n, [])
          end
    | getStringN (other, _) = assertErr ("get-string-n", "expected textual input port", [other])

  fun getStringNMut (V.Port ps, arr : int array, start : int, count : int) =
        if start < 0 orelse count < 0 orelse start + count > Array.length arr then
          assertErr ("get-string-n!", "bounds out of range", [])
        else if count = 0 then PortOk (V.Fix 0)
        else
          let
            fun loop i =
              if i >= count then PortOk (V.Fix i)
              else
                case readRawChar ps of
                  PortOk (SOME c) => (Array.update (arr, start + i, c); loop (i + 1))
                | PortOk NONE => if i = 0 then PortOk V.Eof else PortOk (V.Fix i)
                | PortErr e => PortErr e
          in
            loop 0
          end
    | getStringNMut (other, _, _, _) = assertErr ("get-string-n!", "expected textual input port", [other])

  fun getStringAll (V.Port ps) =
        let
          fun loop acc =
            case readRawChar ps of
              PortOk (SOME c) => loop (c :: acc)
            | PortOk NONE =>
                if List.null acc then PortOk V.Eof
                else PortOk (V.Str (Array.fromList (List.rev acc), true))
            | PortErr e => PortErr e
        in
          loop []
        end
    | getStringAll other = assertErr ("get-string-all", "expected textual input port", [other])

  fun getLine (V.Port ps) =
        let
          fun loop acc =
            case readRawChar ps of
              PortOk NONE =>
                if List.null acc then PortOk V.Eof
                else PortOk (V.Str (Array.fromList (List.rev acc), true))
            | PortOk (SOME 10) => PortOk (V.Str (Array.fromList (List.rev acc), true))
            | PortOk (SOME c) => loop (c :: acc)
            | PortErr e => PortErr e
        in
          loop []
        end
    | getLine other = assertErr ("get-line", "expected textual input port", [other])

  fun encodeCodes (V.Transcoder tr, utf16Little : bool option ref, portVal : V.scm_val,
                   codes : int list) : Word8Vector.vector port_res =
    let
      val eol = #eolStyle tr
      val errMode = #errorMode tr
      val expanded =
        case eol of
          V.EolNone => codes
        | V.EolLf => codes
        | V.EolCr => List.map (fn 10 => 13 | c => c) codes
        | V.EolCrlf => List.concat (List.map (fn 10 => [13, 10] | c => [c]) codes)
        | V.EolNel => List.map (fn 10 => 0x85 | c => c) codes
        | V.EolCrnel => List.concat (List.map (fn 10 => [13, 0x85] | c => [c]) codes)
        | V.EolLs => List.map (fn 10 => 0x2028 | c => c) codes
    in
      case #codec tr of
        V.CodecUtf8 => PortOk (Byte.stringToBytes (Utf8.implode expanded))
      | V.CodecLatin1 =>
          let
            fun conv ([], acc) = PortOk (Word8Vector.fromList (List.rev acc))
              | conv (c :: rest, acc) =
                  if c >= 0 andalso c <= 255 then
                    conv (rest, Word8.fromInt c :: acc)
                  else
                    case errMode of
                      V.ErrIgnore => conv (rest, acc)
                    | V.ErrReplace => conv (rest, Word8.fromInt 63 :: acc)
                    | V.ErrRaise =>
                        portErr (R.rtdIoEncoding, "put-char",
                          "character not representable in latin-1", [portVal, V.Char c])
          in
            conv (expanded, [])
          end
      | V.CodecUtf16 =>
          let
            val isLE =
              case !utf16Little of
                SOME b => b
              | NONE => false
            fun pushUnit (u : int, acc) =
              let
                val hi = Word8.fromInt ((u div 256) mod 256)
                val lo = Word8.fromInt (u mod 256)
              in
                if isLE then hi :: lo :: acc else lo :: hi :: acc
              end
            fun conv ([], acc) = PortOk (Word8Vector.fromList (List.rev acc))
              | conv (c :: rest, acc) =
                  if c < 0x10000 then conv (rest, pushUnit (c, acc))
                  else
                    let
                      val v = c - 0x10000
                      val hiS = 0xD800 + (v div 1024)
                      val loS = 0xDC00 + (v mod 1024)
                    in
                      conv (rest, pushUnit (loS, pushUnit (hiS, acc)))
                    end
            val bomPrefix =
              case !utf16Little of
                SOME _ => []
              | NONE =>
                  (utf16Little := SOME false;
                   [Word8.fromInt 0xFE, Word8.fromInt 0xFF])
          in
            case conv (expanded, List.rev bomPrefix) of
              res => res
          end
    end

  fun writeRawCodes (ps as V.PortState p, codes : int list) : unit port_res =
    if !(#closed p) then assertErr ("put-string", "port is closed", [V.Port ps])
    else if not (#textual p) then assertErr ("put-string", "expected textual port", [V.Port ps])
    else if not (#dir p = V.PortOut orelse #dir p = V.PortInOut) then
      assertErr ("put-string", "expected output port", [V.Port ps])
    else if List.null codes then PortOk ()
    else
      case #backing p of
        V.BackStdOut =>
          let val s = Utf8.implode codes in
            TextIO.output (TextIO.stdOut, s);
            (case !transcriptOut of SOME tr => TextIO.output (tr, s) | NONE => ());
            #pos p := !(#pos p) + List.length codes;
            PortOk ()
          end
      | V.BackStdErr =>
          (TextIO.output (TextIO.stdErr, Utf8.implode codes);
           #pos p := !(#pos p) + List.length codes;
           PortOk ())
      | V.BackStrOut {chunks, len} =>
          (chunks := codes :: !chunks;
           len := !len + List.length codes;
           #pos p := !(#pos p) + List.length codes;
           PortOk ())
      | V.BackCustomTxt (V.CustomPortOps ops) =>
          (case #writeStrFn ops of
             NONE => assertErr ("put-string", "custom textual port has no write procedure", [V.Port ps])
           | SOME f =>
               let
                 val arr = Array.fromList codes
                 val n = Array.length arr
                 fun loop (off, left) =
                   if left <= 0 then PortOk ()
                   else
                     let val wrote = f (arr, off, left) in
                       if wrote <= 0 then portErr (R.rtdIoWrite, "put-string", "custom port wrote 0 chars", [V.Port ps])
                       else (#pos p := !(#pos p) + wrote; loop (off + wrote, left - wrote))
                     end
               in
                 loop (0, n)
               end)
      | V.BackTranscoded {inner, transcoder, utf16Little, ...} =>
          (case encodeCodes (transcoder, utf16Little, V.Port ps, codes) of
             PortErr e => PortErr e
           | PortOk bytes =>
               (case writeRawBytes (inner, bytes, 0, Word8Vector.length bytes) of
                  PortOk () => (#pos p := !(#pos p) + List.length codes; PortOk ())
                | PortErr e => PortErr e))
      | _ => assertErr ("put-string", "unsupported textual output backing", [V.Port ps])

  fun putChar (V.Port ps, cp : int) =
        if not (Utf8.isScalar cp) then assertErr ("put-char", "invalid Unicode scalar", [V.Fix cp])
        else writeRawCodes (ps, [cp])
    | putChar (other, _) = assertErr ("put-char", "expected textual output port", [other])

  fun putString (V.Port ps, arr : int array, start : int, count : int) =
        if start < 0 orelse count < 0 orelse start + count > Array.length arr then
          assertErr ("put-string", "bounds out of range", [])
        else
          let
            fun slice (i, acc) =
              if i < start then acc
              else slice (i - 1, Array.sub (arr, i) :: acc)
          in
            writeRawCodes (ps, slice (start + count - 1, []))
          end
    | putString (other, _, _, _) = assertErr ("put-string", "expected textual output port", [other])

  fun isCharReady (V.Port (ps as V.PortState p)) =
        if !(#closed p) then assertErr ("char-ready?", "port is closed", [V.Port ps])
        else if not (#textual p) then assertErr ("char-ready?", "expected textual port", [V.Port ps])
        else
          (case !(#lookaheadChars p) of
             _ :: _ => PortOk true
           | [] =>
               case #backing p of
                 V.BackTranscoded {inner, ...} => isU8Ready (V.Port inner)
               | _ => PortOk true)
    | isCharReady other = assertErr ("char-ready?", "expected textual input port", [other])

  fun isPortEof (p as V.Port (V.PortState ps)) =
        if #textual ps then
          (case lookaheadChar p of
             PortOk V.Eof => PortOk true
           | PortOk _ => PortOk false
           | PortErr e => PortErr e)
        else
          (case lookaheadU8 p of
             PortOk V.Eof => PortOk true
           | PortOk _ => PortOk false
           | PortErr e => PortErr e)
    | isPortEof other = assertErr ("port-eof?", "expected port", [other])

  (* ---- Cycle-safe value printer (`write` / `write-shared` / `write-simple` / `display`) ---- *)

  fun charName (cp : int) : string option =
    case cp of
      0 => SOME "null"
    | 7 => SOME "alarm"
    | 8 => SOME "backspace"
    | 9 => SOME "tab"
    | 10 => SOME "newline"
    | 11 => SOME "vtab"
    | 12 => SOME "page"
    | 13 => SOME "return"
    | 27 => SOME "escape"
    | 32 => SOME "space"
    | 127 => SOME "delete"
    | _ => NONE

  fun formatChar (mode : write_mode, cp : int) : string =
    case mode of
      ModeDisplay => Utf8.implode [cp]
    | _ =>
        case charName cp of
          SOME nm => "#\\" ^ nm
        | NONE =>
            if cp >= 33 andalso cp <= 126 then "#\\" ^ String.str (Char.chr cp)
            else "#\\x" ^ String.map Char.toLower (Int.fmt StringCvt.HEX cp)

  fun escapeString (s : string) : string =
    let
      val cps = Utf8.explode s
      fun esc cp =
        case cp of
          7 => "\\a"
        | 8 => "\\b"
        | 9 => "\\t"
        | 10 => "\\n"
        | 13 => "\\r"
        | 34 => "\\\""
        | 92 => "\\\\"
        | _ =>
            if cp < 32 orelse cp = 127 then
              "\\x" ^ String.map Char.toLower (Int.fmt StringCvt.HEX cp) ^ ";"
            else
              Utf8.implode [cp]
    in
      "\"" ^ String.concat (List.map esc cps) ^ "\""
    end

  fun formatValue (mode : write_mode) (v0 : V.scm_val) : string =
    let
      val isSharedMode = (mode = ModeWriteShared)
      val useCycles = (mode = ModeWrite orelse mode = ModeWriteShared)
      (* Count occurrences (or cycles) using purely local ephemeral buckets so
         `write`/`write-shared`/`display` retain zero global state in `V.objIdBuckets`. *)
      val localBucketCount = 256
      val localBuckets : (V.scm_val * int) list array =
        if useCycles then Array.array (localBucketCount, []) else Array.array (0, [])
      val nextLocalId = ref 1
      val counts : int IntMap.map ref = ref IntMap.empty
      val active : unit IntMap.map ref = ref IntMap.empty

      fun isCompound (V.Pair _) = true
        | isCompound (V.Vec _) = true
        | isCompound _ = false

      fun sameCompound (a : V.scm_val, b : V.scm_val) : bool =
        case (a, b) of
          (V.Pair (r1, _, _), V.Pair (r2, _, _)) => r1 = r2
        | (V.Vec (a1, _), V.Vec (a2, _)) => a1 = a2
        | _ => false

      fun shallowHint (v : V.scm_val) : int =
        case v of
          V.Fix n => n
        | V.Char c => c
        | V.Bool true => 1
        | V.Bool false => 0
        | V.Sym (id, _) => id
        | V.Str (arr, _) => Array.length arr + 3
        | V.Vec (arr, _) => Array.length arr + 5
        | V.Pair _ => 17
        | _ => V.objTag v

      fun compoundHint (v : V.scm_val) : int =
        case v of
          V.Pair (ca, cd, _) => Int.mod (Int.abs (shallowHint (!ca) * 31 + V.objTag (!cd)), localBucketCount)
        | V.Vec (arr, _) =>
            let val h0 = if Array.length arr > 0 then V.objTag (Array.sub (arr, 0)) else 0 in
              Int.mod (Int.abs (Array.length arr * 131 + h0), localBucketCount)
            end
        | _ => 0

      fun localIdOf (v : V.scm_val) : int =
        let
          val idx = compoundHint v
          val bucket = Array.sub (localBuckets, idx)
          fun search [] =
                let
                  val id = !nextLocalId
                  val () = nextLocalId := id + 1
                  val () = Array.update (localBuckets, idx, (v, id) :: bucket)
                in
                  id
                end
            | search ((x, id) :: rest) =
                if sameCompound (x, v) then id else search rest
        in
          search bucket
        end

      fun findLocalId (v : V.scm_val) : int option =
        let
          val idx = compoundHint v
          fun search [] = NONE
            | search ((x, id) :: rest) =
                if sameCompound (x, v) then SOME id else search rest
        in
          search (Array.sub (localBuckets, idx))
        end

      fun markScan (v : V.scm_val) : unit =
        if not (useCycles andalso isCompound v) then ()
        else
          let
            val id = localIdOf v
          in
            case IntMap.find (!counts, id) of
              SOME c =>
                if isSharedMode orelse Option.isSome (IntMap.find (!active, id)) then
                  counts := IntMap.insert (!counts, id, c + 1)
                else ()
            | NONE =>
                (counts := IntMap.insert (!counts, id, 1);
                 active := IntMap.insert (!active, id, ());
                 (case v of
                    V.Pair (ca, cd, _) => (markScan (!ca); markScan (!cd))
                  | V.Vec (arr, _) => Array.app markScan arr
                  | _ => ());
                 active := IntMap.remove (!active, id))
          end

      val () = if useCycles then markScan v0 else ()

      val labels : int IntMap.map ref = ref IntMap.empty
      val nextLbl = ref 0

      fun needsLabel (v : V.scm_val) : bool =
        useCycles andalso isCompound v andalso
        (case findLocalId v of
           SOME id =>
             (case IntMap.find (!counts, id) of
                SOME c => c > 1
              | NONE => false)
         | NONE => false)

      fun render (v : V.scm_val, trail : V.scm_val list) : string =
        case v of
          V.Nil => "()"
        | V.Bool true => "#t"
        | V.Bool false => "#f"
        | V.Void => "#<void>"
        | V.Eof => "#<eof>"
        | V.Uninit => "#<uninitialized>"
        | V.Char cp => formatChar (mode, cp)
        | V.Fix _ => (case N.numberToString (v, 10) of N.NumOk s => s | _ => "0")
        | V.Big _ => (case N.numberToString (v, 10) of N.NumOk s => s | _ => "0")
        | V.Rat _ => (case N.numberToString (v, 10) of N.NumOk s => s | _ => "0")
        | V.Flo _ => (case N.numberToString (v, 10) of N.NumOk s => s | _ => "0.0")
        | V.Comp _ => (case N.numberToString (v, 10) of N.NumOk s => s | _ => "0+0i")
        | V.Sym (_, s) => s
        | V.Str (arr, _) =>
            let val s = V.strToUtf8 arr in
              if mode = ModeDisplay then s else escapeString s
            end
        | V.Bytevec (arr, _) =>
            let
              val n = Word8Array.length arr
              val xs = List.tabulate (n, fn i => Int.toString (Word8.toInt (Word8Array.sub (arr, i))))
            in
              "#u8(" ^ String.concatWith " " xs ^ ")"
            end
        | V.Box r => "#<box " ^ render (!r, v :: trail) ^ ">"
        | V.Proc _ => "#<procedure>"
        | V.Cont _ => "#<continuation>"
        | V.Record (V.Rtd r, _) => "#<record:" ^ #name r ^ ">"
        | V.Cond _ => "#<condition>"
        | V.Port (V.PortState p) => "#<port:" ^ #name p ^ ">"
        | V.Promise _ => "#<promise>"
        | V.Param (id, _, _) => "#<parameter:" ^ Int.toString id ^ ">"
        | V.Hashtab _ => "#<hashtable>"
        | V.EnumSet _ => "#<enum-set>"
        | V.Env _ => "#<environment>"
        | V.Syntax _ => "#<syntax>"
        | V.MultiVal vec =>
            let val xs = Vector.foldr (fn (x, acc) => render (x, trail) :: acc) [] vec in
              "#<values " ^ String.concatWith " " xs ^ ">"
            end
        | _ =>
            if not useCycles andalso List.exists (fn x => V.eq (x, v)) trail then
              "#<cycle>"
            else if needsLabel v then
              let val id = localIdOf v in
                case IntMap.find (!labels, id) of
                  SOME lbl => "#" ^ Int.toString lbl ^ "#"
                | NONE =>
                    let
                      val lbl = !nextLbl
                      val () = nextLbl := lbl + 1
                      val () = labels := IntMap.insert (!labels, id, lbl)
                    in
                      "#" ^ Int.toString lbl ^ "=" ^ renderCompound (v, v :: trail)
                    end
              end
            else
              renderCompound (v, v :: trail)

      and renderCompound (v : V.scm_val, trail : V.scm_val list) : string =
        case v of
          V.Pair _ =>
            let
              fun walk (cur, acc) =
                case cur of
                  V.Nil => "(" ^ String.concatWith " " (List.rev acc) ^ ")"
                | V.Pair (ca, cd, _) =>
                    let
                      val aStr = render (!ca, trail)
                      val next = !cd
                      val acc' = aStr :: acc
                    in
                      if (useCycles andalso needsLabel next)
                         orelse (not useCycles andalso List.exists (fn x => V.eq (x, next)) trail) then
                        "(" ^ String.concatWith " " (List.rev acc') ^ " . " ^ render (next, trail) ^ ")"
                      else
                        walk (next, acc')
                    end
                | _ => "(" ^ String.concatWith " " (List.rev acc) ^ " . " ^ render (cur, trail) ^ ")"
            in
              walk (v, [])
            end
        | V.Vec (arr, _) =>
            let
              val xs = Array.foldr (fn (x, acc) => render (x, trail) :: acc) [] arr
            in
              "#(" ^ String.concatWith " " xs ^ ")"
            end
        | _ => V.formatSimple v
    in
      render (v0, [])
    end

  fun writeValue (mode : write_mode, v : V.scm_val, portVal : V.scm_val) : unit port_res =
    case portVal of
      V.Port ps => writeRawCodes (ps, Utf8.explode (formatValue mode v))
    | other => assertErr ("write", "expected textual output port", [other])
end
