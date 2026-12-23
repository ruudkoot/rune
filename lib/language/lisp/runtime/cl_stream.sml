(* All 7 ANSI Common Lisp stream classes and core I/O (`CL_STREAM`).

   Implements: CL_STREAM *)
structure ClStream :> CL_STREAM =
struct
  structure V = ClVal
  structure N = ClNum
  structure E = ClEqual
  structure C = ClControl
  structure A = ClArray

  fun streamErr (msg : string, strm : V.cl_stream) : 'a =
    C.error (C.makeSimpleCondition ("STREAM-ERROR", msg, [("STREAM", V.Stream strm)]))

  fun fileErr (msg : string, path : string) : 'a =
    C.error (C.makeSimpleCondition ("FILE-ERROR", msg, [("PATHNAME", V.Pathname (ClPathname.parseNamestring path))]))

  fun typeErr (msg : string, datum : V.cl_val, expected : string) : 'a =
    C.error (C.makeSimpleCondition ("TYPE-ERROR", msg,
      [("DATUM", datum), ("EXPECTED-TYPE", V.internCl expected)]))

  fun typeErrSpec (msg : string, datum : V.cl_val, expectedVal : V.cl_val) : 'a =
    C.error (C.makeSimpleCondition ("TYPE-ERROR", msg,
      [("DATUM", datum), ("EXPECTED-TYPE", expectedVal)]))

  fun inputStreamTypeSpec () : V.cl_val =
    V.smlToList [V.internCl "AND", V.internCl "STREAM",
      V.smlToList [V.internCl "SATISFIES", V.internCl "INPUT-STREAM-P"]]

  fun outputStreamTypeSpec () : V.cl_val =
    V.smlToList [V.internCl "AND", V.internCl "STREAM",
      V.smlToList [V.internCl "SATISFIES", V.internCl "OUTPUT-STREAM-P"]]

  (* ---- Internal metadata tables keyed by stream id ---- *)

  type gray_read_ops = {
    readChar : unit -> int option,
    unreadChar : int -> unit,
    peekChar : unit -> int option
  }
  type gray_read_ops_hook = exn -> gray_read_ops option
  type readtable_whitespace_hook = int -> bool

  val grayReadOpsHook : gray_read_ops_hook ref = ref (fn _ => NONE)
  val readtableWhitespaceHook : readtable_whitespace_hook ref =
    ref (fn cp => cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13 orelse cp = 12)

  type file_meta = {
    path : string,
    fd : Posix.IO.file_desc option ref,
    elemBits : int,
    signedP : bool,
    elemCharP : bool,
    externalFormat : string,
    deleteOnAbort : bool,
    backupPath : string option,
    inBuf : Word8Vector.vector ref,
    inPos : int ref,
    outBuf : Word8Array.array,
    outPos : int ref
  }

  val fileMetaTable : file_meta IntMap.map ref = ref IntMap.empty
  val strElemTable : V.cl_val IntMap.map ref = ref IntMap.empty
  (* For echo-stream: buffered `(codepoint, shouldEchoOnRead)` pairs. *)
  val echoBufTable : (int * bool) list ref IntMap.map ref = ref IntMap.empty
  (* For echo-stream: buffered `(byteVal, shouldEchoOnRead)` pairs. *)
  val echoByteBufTable : (IntInf.int * bool) list ref IntMap.map ref = ref IntMap.empty

  fun lookupFileMeta (id : int) : file_meta option =
    IntMap.find (!fileMetaTable, id)

  fun getEchoBuf (id : int) : (int * bool) list ref =
    case IntMap.find (!echoBufTable, id) of
      SOME r => r
    | NONE =>
        let val r = ref [] in
          echoBufTable := IntMap.insert (!echoBufTable, id, r);
          r
        end

  fun getEchoByteBuf (id : int) : (IntInf.int * bool) list ref =
    case IntMap.find (!echoByteBufTable, id) of
      SOME r => r
    | NONE =>
        let val r = ref [] in
          echoByteBufTable := IntMap.insert (!echoByteBufTable, id, r);
          r
        end

  fun makeStreamRec (dir, elemType, backing) : V.cl_stream =
    V.ClStream {
      id = V.freshObjId (),
      dir = dir,
      elemType = elemType,
      closed = ref false,
      unreadChars = ref [],
      unreadBytes = ref [],
      column = ref 0,
      backing = backing
    }

  val stdInStream : V.cl_stream = makeStreamRec (V.StreamIn, V.StreamChar, V.StreamStdIn)
  val stdOutStream : V.cl_stream = makeStreamRec (V.StreamOut, V.StreamChar, V.StreamStdOut)
  val stdErrStream : V.cl_stream = makeStreamRec (V.StreamOut, V.StreamChar, V.StreamStdErr)

  fun cellOfCl (name : string) : V.cl_val ClSym.cell =
    let val (s, _) = ClPackage.intern (V.pkgRegistry, name, ClPackage.clPackage V.pkgRegistry) in
      ClSym.setSpecial (s, true);
      ClSym.cellOf (V.symRegistry, s)
    end

  val stdInCell = cellOfCl "*STANDARD-INPUT*"
  val stdOutCell = cellOfCl "*STANDARD-OUTPUT*"
  val errOutCell = cellOfCl "*ERROR-OUTPUT*"
  val traceOutCell = cellOfCl "*TRACE-OUTPUT*"
  val debugIoCell = cellOfCl "*DEBUG-IO*"
  val queryIoCell = cellOfCl "*QUERY-IO*"
  val termIoCell = cellOfCl "*TERMINAL-IO*"

  val defaultTermIoStream : V.cl_stream =
    makeStreamRec (V.StreamInOut, V.StreamChar,
      V.StreamTwoWay {input = stdInStream, output = stdOutStream})

  fun resetStandardStreams () : unit =
    let
      fun bind (cell, v) = (ClSym.cellValRef cell := v; ClSym.cellBoundRef cell := true)
    in
      bind (stdInCell, V.Stream stdInStream);
      bind (stdOutCell, V.Stream stdOutStream);
      bind (errOutCell, V.Stream stdErrStream);
      bind (traceOutCell, V.Stream stdOutStream);
      bind (termIoCell, V.Stream defaultTermIoStream);
      bind (debugIoCell, V.Stream (makeStreamRec (V.StreamInOut, V.StreamChar, V.StreamSynonym termIoCell)));
      bind (queryIoCell, V.Stream (makeStreamRec (V.StreamInOut, V.StreamChar, V.StreamSynonym termIoCell)))
    end

  val () = resetStandardStreams ()

  fun resolveStreamCell (cell : V.cl_val ClSym.cell, fallback : V.cl_stream) : V.cl_stream =
    case !(ClSym.cellValRef cell) of
      V.Stream s => s
    | _ => fallback

  fun currentStandardInput () : V.cl_stream = resolveStreamCell (stdInCell, stdInStream)
  fun currentStandardOutput () : V.cl_stream = resolveStreamCell (stdOutCell, stdOutStream)
  fun currentErrorOutput () : V.cl_stream = resolveStreamCell (errOutCell, stdErrStream)
  fun currentTraceOutput () : V.cl_stream = resolveStreamCell (traceOutCell, stdOutStream)
  fun currentTerminalIo () : V.cl_stream = resolveStreamCell (termIoCell, defaultTermIoStream)
  fun currentDebugIo () : V.cl_stream = resolveStreamCell (debugIoCell, defaultTermIoStream)
  fun currentQueryIo () : V.cl_stream = resolveStreamCell (queryIoCell, defaultTermIoStream)

  fun derefSynonym (s as V.ClStream r : V.cl_stream) : V.cl_stream =
    case #backing r of
      V.StreamSynonym cell =>
        (case ClSpecial.getSpecialVal cell of
           SOME (V.Stream inner) => derefSynonym inner
         | _ => streamErr ("SYNONYM-STREAM symbol does not hold a stream", s))
    | _ => s

  fun checkOpen (s as V.ClStream r : V.cl_stream) : unit =
    if !(#closed r) then streamErr ("Stream is closed", s) else ()

  (* ---- Zero-fd placeholder SML streams for ClVal backing compatibility ---- *)

  fun dummyTextIn () : TextIO.instream =
    TextIO.mkInstream (TextIO.StreamIO.mkInstream (TextPrimIO.nullRd (), ""))

  fun dummyTextOut () : TextIO.outstream =
    TextIO.mkOutstream (TextIO.StreamIO.mkOutstream (TextPrimIO.nullWr (), IO.NO_BUF))

  fun dummyBinIn () : BinIO.instream =
    BinIO.mkInstream (BinIO.StreamIO.mkInstream (BinPrimIO.nullRd (), Word8Vector.fromList []))

  fun dummyBinOut () : BinIO.outstream =
    BinIO.mkOutstream (BinIO.StreamIO.mkOutstream (BinPrimIO.nullWr (), IO.NO_BUF))

  val defaultFilePerm =
    Posix.FileSys.S.flags [
      Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr,
      Posix.FileSys.S.irgrp, Posix.FileSys.S.iwgrp,
      Posix.FileSys.S.iroth, Posix.FileSys.S.iwoth
    ]

  fun openFileStreamOpts {
    path : string,
    dir : V.stream_dir,
    elemBits : int,
    signedP : bool,
    elemCharP : bool,
    ifExists : string,
    ifDoesNotExist : string,
    externalFormat : string
  } : V.cl_stream option =
    let
      val exists = OS.FileSys.access (path, []) handle OS.SysErr _ => false
      val isDir =
        if exists then (OS.FileSys.isDir path handle OS.SysErr _ => false)
        else false
      val effDoesNotExist =
        if ifDoesNotExist <> "DEFAULT" then ifDoesNotExist
        else
          case dir of
            V.StreamIn => "ERROR"
          | V.StreamProbe => "NIL"
          | _ =>
              if ifExists = "OVERWRITE" orelse ifExists = "APPEND" then "ERROR"
              else "CREATE"
      val effExists =
        if ifExists = "DEFAULT" then "NEW-VERSION" else ifExists

      fun makeBacking () =
        if elemCharP then
          case dir of
            V.StreamOut => V.StreamTextFileOut {path = path, outs = dummyTextOut ()}
          | _ => V.StreamTextFileIn {path = path, ins = dummyTextIn ()}
        else
          case dir of
            V.StreamOut => V.StreamBinFileOut {path = path, outs = dummyBinOut ()}
          | _ => V.StreamBinFileIn {path = path, ins = dummyBinIn ()}

      val elemTy =
        if elemCharP then V.StreamChar
        else if signedP then V.StreamS8
        else V.StreamU8

      fun registerMeta (fdOpt : Posix.IO.file_desc option, delAbort : bool, backup : string option, closedInit : bool) =
        let
          val strm as V.ClStream r = makeStreamRec (dir, elemTy, makeBacking ())
          val () = #closed r := closedInit
          val meta : file_meta = {
            path = path,
            fd = ref fdOpt,
            elemBits = if elemCharP then 0 else elemBits,
            signedP = signedP,
            elemCharP = elemCharP,
            externalFormat = externalFormat,
            deleteOnAbort = delAbort,
            backupPath = backup,
            inBuf = ref (Word8Vector.fromList []),
            inPos = ref 0,
            outBuf = Word8Array.array (if dir = V.StreamIn then 0 else 8192, 0w0),
            outPos = ref 0
          }
        in
          fileMetaTable := IntMap.insert (!fileMetaTable, #id r, meta);
          SOME strm
        end
    in
      case dir of
        V.StreamProbe =>
          if not exists then
            case effDoesNotExist of
              "NIL" => NONE
            | "CREATE" =>
                let
                  val fd =
                    Posix.FileSys.createf (path, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [], defaultFilePerm)
                    handle OS.SysErr (msg, _) => fileErr ("Cannot create file " ^ path ^ ": " ^ msg, path)
                in
                  (Posix.IO.close fd handle OS.SysErr _ => ());
                  registerMeta (NONE, false, NONE, true)
                end
            | _ => fileErr ("File does not exist: " ^ path, path)
          else
            registerMeta (NONE, false, NONE, true)
      | V.StreamIn =>
          if not exists then
            case effDoesNotExist of
              "NIL" => NONE
            | "CREATE" =>
                let
                  val fdW =
                    Posix.FileSys.createf (path, Posix.FileSys.O_WRONLY, Posix.FileSys.O.flags [], defaultFilePerm)
                    handle OS.SysErr (msg, _) => fileErr ("Cannot create file " ^ path ^ ": " ^ msg, path)
                  val () = Posix.IO.close fdW handle OS.SysErr _ => ()
                  val fd =
                    Posix.FileSys.openf (path, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
                    handle OS.SysErr (msg, _) => fileErr ("Cannot open input " ^ path ^ ": " ^ msg, path)
                in
                  registerMeta (SOME fd, true, NONE, false)
                end
            | _ => fileErr ("File does not exist: " ^ path, path)
          else if isDir then
            fileErr ("Cannot open directory for input: " ^ path, path)
          else
            let
              val fd =
                Posix.FileSys.openf (path, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
                handle OS.SysErr (msg, _) => fileErr ("Cannot open input " ^ path ^ ": " ^ msg, path)
            in
              registerMeta (SOME fd, false, NONE, false)
            end
      | _ =>
          let
            val openMode =
              case dir of
                V.StreamInOut => Posix.FileSys.O_RDWR
              | _ => Posix.FileSys.O_WRONLY
          in
            if isDir then
              fileErr ("Cannot open directory for output: " ^ path, path)
            else if exists then
              case effExists of
                "ERROR" => fileErr ("File already exists: " ^ path, path)
              | "NIL" => NONE
              | "OVERWRITE" =>
                  let
                    val fd =
                      Posix.FileSys.openf (path, openMode, Posix.FileSys.O.flags [])
                      handle OS.SysErr (msg, _) => fileErr ("Cannot open file " ^ path ^ ": " ^ msg, path)
                  in
                    registerMeta (SOME fd, false, NONE, false)
                  end
              | "APPEND" =>
                  let
                    val fd =
                      Posix.FileSys.openf (path, openMode, Posix.FileSys.O.flags [])
                      handle OS.SysErr (msg, _) => fileErr ("Cannot open file " ^ path ^ ": " ^ msg, path)
                    val _ = Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_END)
                      handle OS.SysErr _ => Position.fromInt 0
                  in
                    registerMeta (SOME fd, false, NONE, false)
                  end
              | "RENAME" =>
                  let
                    val bak = path ^ ".bak"
                    val () = (OS.FileSys.remove bak handle OS.SysErr _ => ())
                    val () =
                      OS.FileSys.rename {old = path, new = bak}
                      handle OS.SysErr (msg, _) => fileErr ("Cannot rename existing file " ^ path ^ ": " ^ msg, path)
                    val fd =
                      Posix.FileSys.createf (path, openMode, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], defaultFilePerm)
                      handle OS.SysErr (msg, _) => fileErr ("Cannot create file " ^ path ^ ": " ^ msg, path)
                  in
                    registerMeta (SOME fd, true, SOME bak, false)
                  end
              | "RENAME-AND-DELETE" =>
                  let
                    val tmpBak = path ^ ".tmp-del-bak"
                    val () = (OS.FileSys.remove tmpBak handle OS.SysErr _ => ())
                    val () =
                      OS.FileSys.rename {old = path, new = tmpBak}
                      handle OS.SysErr (msg, _) => fileErr ("Cannot rename existing file " ^ path ^ ": " ^ msg, path)
                    val fd =
                      Posix.FileSys.createf (path, openMode, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], defaultFilePerm)
                      handle OS.SysErr (msg, _) => fileErr ("Cannot create file " ^ path ^ ": " ^ msg, path)
                    val () = (OS.FileSys.remove tmpBak handle OS.SysErr _ => ())
                  in
                    registerMeta (SOME fd, true, NONE, false)
                  end
              | _ => (* :supersede, :new-version *)
                  let
                    val fd =
                      Posix.FileSys.createf (path, openMode, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], defaultFilePerm)
                      handle OS.SysErr (msg, _) => fileErr ("Cannot supersede file " ^ path ^ ": " ^ msg, path)
                  in
                    registerMeta (SOME fd, false, NONE, false)
                  end
            else
              case effDoesNotExist of
                "NIL" => NONE
              | "CREATE" =>
                  let
                    val fd =
                      Posix.FileSys.createf (path, openMode, Posix.FileSys.O.flags [Posix.FileSys.O.trunc], defaultFilePerm)
                      handle OS.SysErr (msg, _) => fileErr ("Cannot create file " ^ path ^ ": " ^ msg, path)
                  in
                    registerMeta (SOME fd, true, NONE, false)
                  end
              | _ => fileErr ("File does not exist: " ^ path, path)
          end
    end

  fun openFileStream (path : string, dir : V.stream_dir, binaryP : bool, ifExists : string, ifDoesNotExist : string) : V.cl_stream =
    case openFileStreamOpts {
           path = path,
           dir = dir,
           elemBits = if binaryP then 8 else 0,
           signedP = false,
           elemCharP = not binaryP,
           ifExists = ifExists,
           ifDoesNotExist = ifDoesNotExist,
           externalFormat = "UTF-8"
         } of
      SOME s => s
    | NONE => fileErr ("Cannot open file: " ^ path, path)

  fun makeStringInputStream (s : string, startIdx : int, endOpt : int option) : V.cl_stream =
    let
      val allCodes = Array.fromList (Utf8.explode s)
      val len = Array.length allCodes
      val endIdx = case endOpt of NONE => len | SOME e => e
    in
      if startIdx < 0 orelse endIdx < startIdx orelse endIdx > len then
        C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "make-string-input-stream: invalid bounds", []))
      else
        let
          val sliceLen = endIdx - startIdx
          val codes = Array.tabulate (sliceLen, fn i => Array.sub (allCodes, startIdx + i))
        in
          makeStreamRec (V.StreamIn, V.StreamChar,
            V.StreamStringIn {codes = codes, cursor = ref 0, endIdx = sliceLen})
        end
    end

  fun makeStringOutputStream () : V.cl_stream =
    makeStreamRec (V.StreamOut, V.StreamChar,
      V.StreamStringOut {chunks = ref [], len = ref 0})

  fun makeStringOutputStreamWithType (et : V.cl_val) : V.cl_stream =
    let
      val s as V.ClStream r = makeStringOutputStream ()
    in
      strElemTable := IntMap.insert (!strElemTable, #id r, et);
      s
    end

  fun getOutputStreamString (s as V.ClStream r : V.cl_stream) : string =
    case #backing r of
      V.StreamStringOut {chunks, len} =>
        let
          val chunkList = List.rev (!chunks)
          val totalLen = !len
          val () = chunks := []
          val () = len := 0
          val () = #column r := 0
          fun allAsciiChunks [] = true
            | allAsciiChunks (c :: rest) =
                List.all (fn cp => cp >= 0 andalso cp < 128) c andalso allAsciiChunks rest
        in
          if totalLen = 0 then ""
          else if allAsciiChunks chunkList then
            let
              val arr = Word8Array.array (totalLen, 0w0)
              fun fill ([], idx) = idx
                | fill (c :: rest, idx) =
                    let
                      fun fillChunk ([], i) = i
                        | fillChunk (cp :: cs, i) =
                            (Word8Array.update (arr, i, Word8.fromInt cp);
                             fillChunk (cs, i + 1))
                    in
                      fill (rest, fillChunk (c, idx))
                    end
              val _ = fill (chunkList, 0)
            in
              Byte.bytesToString (Word8Array.vector arr)
            end
          else
            let val cps = List.concat chunkList in
              String.concat (List.map Utf8.encode cps)
            end
        end
    | _ => typeErr ("get-output-stream-string: expected output string-stream", V.Stream s, "STRING-STREAM")

  fun makeSynonymStream (cell : V.cl_val ClSym.cell) : V.cl_stream =
    makeStreamRec (V.StreamInOut, V.StreamChar, V.StreamSynonym cell)

  fun inputStreamP (s as V.ClStream r : V.cl_stream) : bool =
    case #backing r of
      V.StreamSynonym _ => inputStreamP (derefSynonym s)
    | V.StreamBroadcast _ => false
    | V.StreamConcatenated _ => true
    | V.StreamTwoWay _ => true
    | V.StreamEcho _ => true
    | _ =>
        case #dir r of
          V.StreamIn => true
        | V.StreamInOut => true
        | _ => false

  fun outputStreamP (s as V.ClStream r : V.cl_stream) : bool =
    case #backing r of
      V.StreamSynonym _ => outputStreamP (derefSynonym s)
    | V.StreamBroadcast _ => true
    | V.StreamConcatenated _ => false
    | V.StreamTwoWay _ => true
    | V.StreamEcho _ => true
    | _ =>
        case #dir r of
          V.StreamOut => true
        | V.StreamInOut => true
        | _ => false

  fun makeBroadcastStream (streams : V.cl_stream list) : V.cl_stream =
    let
      val () = List.app (fn st =>
        if outputStreamP st then ()
        else typeErrSpec ("make-broadcast-stream: stream is not an output stream", V.Stream st, outputStreamTypeSpec ())) streams
    in
      makeStreamRec (V.StreamOut, V.StreamChar, V.StreamBroadcast streams)
    end

  fun makeConcatenatedStream (streams : V.cl_stream list) : V.cl_stream =
    let
      val () = List.app (fn st =>
        if inputStreamP st then ()
        else typeErrSpec ("make-concatenated-stream: stream is not an input stream", V.Stream st, inputStreamTypeSpec ())) streams
    in
      makeStreamRec (V.StreamIn, V.StreamChar, V.StreamConcatenated (ref streams))
    end

  fun makeTwoWayStream (inp : V.cl_stream, outp : V.cl_stream) : V.cl_stream =
    let
      val () = if inputStreamP inp then ()
               else typeErrSpec ("make-two-way-stream: first arg is not an input stream", V.Stream inp, inputStreamTypeSpec ())
      val () = if outputStreamP outp then ()
               else typeErrSpec ("make-two-way-stream: second arg is not an output stream", V.Stream outp, outputStreamTypeSpec ())
    in
      makeStreamRec (V.StreamInOut, V.StreamChar, V.StreamTwoWay {input = inp, output = outp})
    end

  fun makeEchoStream (inp : V.cl_stream, outp : V.cl_stream) : V.cl_stream =
    let
      val () = if inputStreamP inp then ()
               else typeErrSpec ("make-echo-stream: first arg is not an input stream", V.Stream inp, inputStreamTypeSpec ())
      val () = if outputStreamP outp then ()
               else typeErrSpec ("make-echo-stream: second arg is not an output stream", V.Stream outp, outputStreamTypeSpec ())
    in
      makeStreamRec (V.StreamInOut, V.StreamChar, V.StreamEcho {input = inp, output = outp})
    end

  (* ---- Composite accessors ---- *)

  fun synonymStreamSymbol (s as V.ClStream r : V.cl_stream) : V.cl_val =
    case #backing r of
      V.StreamSynonym cell => V.Sym cell
    | _ => typeErr ("synonym-stream-symbol: expected synonym-stream", V.Stream s, "SYNONYM-STREAM")

  fun broadcastStreamStreams (s as V.ClStream r : V.cl_stream) : V.cl_stream list =
    case #backing r of
      V.StreamBroadcast xs => xs
    | _ => typeErr ("broadcast-stream-streams: expected broadcast-stream", V.Stream s, "BROADCAST-STREAM")

  fun concatenatedStreamStreams (s as V.ClStream r : V.cl_stream) : V.cl_stream list =
    case #backing r of
      V.StreamConcatenated rxs => !rxs
    | _ => typeErr ("concatenated-stream-streams: expected concatenated-stream", V.Stream s, "CONCATENATED-STREAM")

  fun twoWayStreamInputStream (s as V.ClStream r : V.cl_stream) : V.cl_stream =
    case #backing r of
      V.StreamTwoWay {input, ...} => input
    | _ => typeErr ("two-way-stream-input-stream: expected two-way-stream", V.Stream s, "TWO-WAY-STREAM")

  fun twoWayStreamOutputStream (s as V.ClStream r : V.cl_stream) : V.cl_stream =
    case #backing r of
      V.StreamTwoWay {output, ...} => output
    | _ => typeErr ("two-way-stream-output-stream: expected two-way-stream", V.Stream s, "TWO-WAY-STREAM")

  fun echoStreamInputStream (s as V.ClStream r : V.cl_stream) : V.cl_stream =
    case #backing r of
      V.StreamEcho {input, ...} => input
    | _ => typeErr ("echo-stream-input-stream: expected echo-stream", V.Stream s, "ECHO-STREAM")

  fun echoStreamOutputStream (s as V.ClStream r : V.cl_stream) : V.cl_stream =
    case #backing r of
      V.StreamEcho {output, ...} => output
    | _ => typeErr ("echo-stream-output-stream: expected echo-stream", V.Stream s, "ECHO-STREAM")

  fun flushOutBufOnClose (meta : file_meta, fd : Posix.IO.file_desc) : unit =
    let
      val n = !(#outPos meta)
    in
      if n <= 0 then ()
      else
        let
          val vec = Word8ArraySlice.vector (Word8ArraySlice.slice (#outBuf meta, 0, SOME n))
          val () = #outPos meta := 0
          val total = Word8Vector.length vec
          fun lp off =
            if off >= total then ()
            else
              let val w = Posix.IO.writeVec (fd, Word8VectorSlice.slice (vec, off, NONE)) in
                if w <= 0 then () else lp (off + w)
              end
        in
          lp 0 handle OS.SysErr _ => ()
        end
    end

  fun closeStream (s as V.ClStream r : V.cl_stream, abortP : bool) : bool =
    let
      val wasOpen = not (!(#closed r))
    in
      #closed r := true;
      (case lookupFileMeta (#id r) of
         SOME meta =>
           (case !(#fd meta) of
              SOME fd =>
                (if abortP then #outPos meta := 0 else flushOutBufOnClose (meta, fd);
                 (Posix.IO.close fd handle OS.SysErr _ => ());
                 #fd meta := NONE;
                 if abortP then (
                   (if #deleteOnAbort meta then (OS.FileSys.remove (#path meta) handle OS.SysErr _ => ()) else ());
                   (case #backupPath meta of
                      SOME bp => (OS.FileSys.rename {old = bp, new = #path meta} handle OS.SysErr _ => ())
                    | NONE => ())
                 ) else ())
            | NONE => ())
       | NONE =>
           (case #backing r of
              V.StreamTextFileIn {ins, ...} => (TextIO.closeIn ins handle _ => ())
            | V.StreamTextFileOut {outs, ...} => (TextIO.closeOut outs handle _ => ())
            | V.StreamBinFileIn {ins, ...} => (BinIO.closeIn ins handle _ => ())
            | V.StreamBinFileOut {outs, ...} => (BinIO.closeOut outs handle _ => ())
            | _ => ()));
      wasOpen
    end

  fun openStreamP (V.ClStream r : V.cl_stream) : bool = not (!(#closed r))

  fun interactiveStreamP (s as V.ClStream r : V.cl_stream) : bool =
    case #backing r of
      V.StreamSynonym _ => interactiveStreamP (derefSynonym s)
    | V.StreamStdIn => true
    | V.StreamStdOut => false
    | V.StreamStdErr => false
    | V.StreamTwoWay {input, output} => interactiveStreamP input orelse interactiveStreamP output
    | V.StreamEcho {input, output} => interactiveStreamP input orelse interactiveStreamP output
    | _ => false

  fun streamElementType (s as V.ClStream r : V.cl_stream) : V.cl_val =
    case #backing r of
      V.StreamSynonym _ => streamElementType (derefSynonym s)
    | V.StreamBroadcast [] => V.tVal
    | V.StreamBroadcast xs => streamElementType (List.last xs)
    | V.StreamConcatenated rxs =>
        (case !rxs of
           [] => V.Nil
         | x :: _ => streamElementType x)
    | V.StreamTwoWay {input, ...} => streamElementType input
    | V.StreamEcho {input, ...} => streamElementType input
    | V.StreamStringOut _ =>
        (case IntMap.find (!strElemTable, #id r) of
           SOME et => et
         | NONE => V.internCl "CHARACTER")
    | _ =>
        (case lookupFileMeta (#id r) of
           SOME meta =>
             if #elemCharP meta then V.internCl "CHARACTER"
             else
               let val head = V.internCl (if #signedP meta then "SIGNED-BYTE" else "UNSIGNED-BYTE") in
                 V.Cons (ref head, ref (V.Cons (ref (V.Fixnum (#elemBits meta)), ref V.Nil)))
               end
         | NONE =>
             (case #elemType r of
                V.StreamChar => V.internCl "CHARACTER"
              | V.StreamU8 => V.Cons (ref (V.internCl "UNSIGNED-BYTE"), ref (V.Cons (ref (V.Fixnum 8), ref V.Nil)))
              | V.StreamS8 => V.Cons (ref (V.internCl "SIGNED-BYTE"), ref (V.Cons (ref (V.Fixnum 8), ref V.Nil)))))

  fun streamExternalFormat (s as V.ClStream r : V.cl_stream) : V.cl_val =
    case #backing r of
      V.StreamSynonym _ => streamExternalFormat (derefSynonym s)
    | V.StreamBroadcast [] => V.internKw "DEFAULT"
    | V.StreamBroadcast xs => streamExternalFormat (List.last xs)
    | V.StreamConcatenated rxs =>
        (case !rxs of
           [] => V.internKw "DEFAULT"
         | x :: _ => streamExternalFormat x)
    | V.StreamTwoWay {input, ...} => streamExternalFormat input
    | V.StreamEcho {input, ...} => streamExternalFormat input
    | _ =>
        case lookupFileMeta (#id r) of
          SOME meta => V.internKw (#externalFormat meta)
        | NONE => V.internKw "DEFAULT"

  (* ---- Low-level buffered Posix.IO helpers for FILE-STREAM ---- *)

  fun writeAllFd (fd : Posix.IO.file_desc, v : Word8Vector.vector, strm : V.cl_stream) : unit =
    let
      val total = Word8Vector.length v
      fun loop off =
        if off >= total then ()
        else
          let
            val slice = Word8VectorSlice.slice (v, off, NONE)
            val n =
              Posix.IO.writeVec (fd, slice)
              handle OS.SysErr (msg, _) => streamErr ("Write error: " ^ msg, strm)
          in
            if n <= 0 then streamErr ("Short write error", strm)
            else loop (off + n)
          end
    in
      loop 0
    end

  fun flushOutBuf (meta : file_meta, fd : Posix.IO.file_desc, strm : V.cl_stream) : unit =
    let
      val n = !(#outPos meta)
    in
      if n <= 0 then ()
      else
        let
          val vec = Word8ArraySlice.vector (Word8ArraySlice.slice (#outBuf meta, 0, SOME n))
        in
          #outPos meta := 0;
          writeAllFd (fd, vec, strm)
        end
    end

  fun writeOutVecMeta (meta : file_meta, fd : Posix.IO.file_desc, v : Word8Vector.vector, strm : V.cl_stream) : unit =
    let
      val cap = Word8Array.length (#outBuf meta)
      val len = Word8Vector.length v
      val pos = !(#outPos meta)
    in
      if cap = 0 orelse len >= cap then (
        flushOutBuf (meta, fd, strm);
        writeAllFd (fd, v, strm)
      ) else if pos + len > cap then (
        flushOutBuf (meta, fd, strm);
        Word8ArraySlice.copyVec {src = Word8VectorSlice.full v, dst = #outBuf meta, di = 0};
        #outPos meta := len
      ) else (
        Word8ArraySlice.copyVec {src = Word8VectorSlice.full v, dst = #outBuf meta, di = pos};
        #outPos meta := pos + len
      )
    end

  fun syncInBuf (meta : file_meta, fd : Posix.IO.file_desc) : unit =
    let
      val buf = !(#inBuf meta)
      val pos = !(#inPos meta)
      val rem = Word8Vector.length buf - pos
    in
      if rem > 0 then
        (ignore (Posix.IO.lseek (fd, Position.fromInt (~rem), Posix.IO.SEEK_CUR))
         handle OS.SysErr _ => ())
      else ();
      #inBuf meta := Word8Vector.fromList [];
      #inPos meta := 0
    end

  fun readOneByteMeta (meta : file_meta, fd : Posix.IO.file_desc, strm : V.cl_stream) : Word8.word option =
    let
      val buf = !(#inBuf meta)
      val pos = !(#inPos meta)
    in
      if pos < Word8Vector.length buf then (
        #inPos meta := pos + 1;
        SOME (Word8Vector.sub (buf, pos))
      ) else
        let
          val () = if !(#outPos meta) > 0 then flushOutBuf (meta, fd, strm) else ()
          val vec =
            Posix.IO.readVec (fd, 16384)
            handle OS.SysErr (msg, _) => streamErr ("Read error: " ^ msg, strm)
        in
          if Word8Vector.length vec = 0 then NONE
          else (
            #inBuf meta := vec;
            #inPos meta := 1;
            SOME (Word8Vector.sub (vec, 0))
          )
        end
    end

  fun unreadBytesMeta (meta : file_meta, bs : Word8.word list) : unit =
    case bs of
      [] => ()
    | _ =>
        let
          val buf = !(#inBuf meta)
          val pos = !(#inPos meta)
          val rem =
            if pos >= Word8Vector.length buf then Word8Vector.fromList []
            else Word8VectorSlice.vector (Word8VectorSlice.slice (buf, pos, NONE))
        in
          #inBuf meta := Word8Vector.concat [Word8Vector.fromList bs, rem];
          #inPos meta := 0
        end

  fun readCharMeta (meta : file_meta, fd : Posix.IO.file_desc, strm : V.cl_stream) : int option =
    case readOneByteMeta (meta, fd, strm) of
      NONE => NONE
    | SOME b0 =>
        if #externalFormat meta = "LATIN-1" orelse #externalFormat meta = "ISO-8859-1" then
          SOME (Word8.toInt b0)
        else
          let val i0 = Word8.toInt b0 in
            if i0 < 128 then SOME i0
            else
              case Utf8.leadWidth i0 of
                NONE => SOME Utf8.replacement
              | SOME w =>
                  let
                    fun readRest (k, acc) =
                      if k <= 0 then List.rev acc
                      else
                        case readOneByteMeta (meta, fd, strm) of
                          NONE => List.rev acc
                        | SOME b => readRest (k - 1, b :: acc)
                    val bs = b0 :: readRest (w - 1, [])
                    val s = Byte.bytesToString (Word8Vector.fromList bs)
                  in
                    case Utf8.decode (s, 0) of
                      SOME (cp, _) => SOME cp
                    | NONE =>
                        let
                          val (_, consumed) = Utf8.next (s, 0)
                          val extra =
                            if consumed < List.length bs then List.drop (bs, consumed)
                            else []
                        in
                          unreadBytesMeta (meta, extra);
                          SOME Utf8.replacement
                        end
                  end
          end

  fun encodeStrMeta (meta : file_meta, s : string, strm : V.cl_stream) : Word8Vector.vector =
    if #externalFormat meta = "LATIN-1" orelse #externalFormat meta = "ISO-8859-1" then
      let
        val cps = Utf8.explode s
        val bytes = List.map (fn cp =>
          if cp < 0 orelse cp > 255 then streamErr ("Character out of LATIN-1 range", strm)
          else Word8.fromInt cp) cps
      in
        Word8Vector.fromList bytes
      end
    else
      Byte.stringToBytes s

  fun encodeCpMeta (meta : file_meta, cp : int, strm : V.cl_stream) : Word8Vector.vector =
    if #externalFormat meta = "LATIN-1" orelse #externalFormat meta = "ISO-8859-1" then
      if cp < 0 orelse cp > 255 then streamErr ("Character out of LATIN-1 range", strm)
      else Word8Vector.fromList [Word8.fromInt cp]
    else
      Byte.stringToBytes (Utf8.encode cp)

  fun cpByteLenMeta (meta : file_meta, cp : int) : int =
    if #externalFormat meta = "LATIN-1" orelse #externalFormat meta = "ISO-8859-1" then 1
    else String.size (Utf8.encode cp)

  fun bytesPerElem (meta : file_meta) : int =
    if #elemCharP meta then 1
    else Int.max (1, (#elemBits meta + 7) div 8)

  (* ---- file-length, file-position, file-string-length ---- *)

  fun fileLength (s as V.ClStream r : V.cl_stream) : IntInf.int option =
    case #backing r of
      V.StreamSynonym _ => fileLength (derefSynonym s)
    | V.StreamBroadcast [] => SOME (IntInf.fromInt 0)
    | V.StreamBroadcast xs => fileLength (List.last xs)
    | _ =>
        case lookupFileMeta (#id r) of
          SOME meta =>
            (case !(#fd meta) of
               SOME fd =>
                 let
                   val () = if !(#outPos meta) > 0 then flushOutBuf (meta, fd, s) else ()
                   val st = Posix.FileSys.fstat fd
                     handle OS.SysErr (msg, _) => fileErr ("file-length failed: " ^ msg, #path meta)
                   val sz = IntInf.fromLarge (Position.toLarge (Posix.FileSys.ST.size st))
                   val bpe = IntInf.fromInt (bytesPerElem meta)
                 in
                   SOME (IntInf.quot (sz, bpe))
                 end
             | NONE =>
                 (* Closed file stream or :probe *)
                 (let
                    val sz = IntInf.fromLarge (Position.toLarge (OS.FileSys.fileSize (#path meta)))
                    val bpe = IntInf.fromInt (bytesPerElem meta)
                  in
                    SOME (IntInf.quot (sz, bpe))
                  end handle OS.SysErr _ => NONE))
        | NONE => typeErr ("file-length: expected file-stream", V.Stream s, "FILE-STREAM")

  fun filePositionGet (s as V.ClStream r : V.cl_stream) : IntInf.int option =
    case #backing r of
      V.StreamSynonym _ => filePositionGet (derefSynonym s)
    | V.StreamBroadcast [] => SOME (IntInf.fromInt 0)
    | V.StreamBroadcast xs => filePositionGet (List.last xs)
    | V.StreamStringIn {cursor, ...} =>
        SOME (IntInf.fromInt (Int.max (0, !cursor - List.length (!(#unreadChars r)))))
    | V.StreamStringOut {len, ...} =>
        SOME (IntInf.fromInt (!len))
    | _ =>
        case lookupFileMeta (#id r) of
          SOME meta =>
            (case !(#fd meta) of
               SOME fd =>
                 (let
                    val osOff = Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_CUR)
                    val rem = Int.max (0, Word8Vector.length (!(#inBuf meta)) - !(#inPos meta))
                    val unreadDelta =
                      if #elemCharP meta then
                        List.foldl (fn (cp, acc) => acc + cpByteLenMeta (meta, cp)) 0 (!(#unreadChars r))
                      else
                        List.length (!(#unreadBytes r))
                    val byteOff =
                      IntInf.+ (
                        IntInf.- (IntInf.fromLarge (Position.toLarge osOff),
                                  IntInf.fromInt (rem + unreadDelta)),
                        IntInf.fromInt (!(#outPos meta)))
                    val byteOff' = if IntInf.< (byteOff, IntInf.fromInt 0) then IntInf.fromInt 0 else byteOff
                    val bpe = IntInf.fromInt (bytesPerElem meta)
                  in
                    SOME (IntInf.quot (byteOff', bpe))
                  end handle OS.SysErr _ => NONE)
             | NONE => streamErr ("file-position: stream is closed", s))
        | NONE => NONE

  fun isKwName (v : V.cl_val, target : string) : bool =
    case V.resolveSym v of
      SOME sym => ClSym.isKeyword sym andalso ClSym.name sym = target
    | NONE => false

  fun filePositionSet (s as V.ClStream r : V.cl_stream, posSpec : V.cl_val) : bool =
    case #backing r of
      V.StreamSynonym _ => filePositionSet (derefSynonym s, posSpec)
    | V.StreamBroadcast xs =>
        List.foldl (fn (sub, acc) => filePositionSet (sub, posSpec) andalso acc) true xs
    | V.StreamStringIn {cursor, endIdx, ...} =>
        (checkOpen s;
         #unreadChars r := [];
         if isKwName (posSpec, "START") then (cursor := 0; true)
         else if isKwName (posSpec, "END") then (cursor := endIdx; true)
         else
           case posSpec of
             V.Fixnum n =>
               if n >= 0 andalso n <= endIdx then (cursor := n; true) else false
           | V.Bignum z =>
               let val endZ = IntInf.fromInt endIdx in
                 if IntInf.>= (z, IntInf.fromInt 0) andalso IntInf.<= (z, endZ) then
                   (cursor := IntInf.toInt z; true)
                 else false
               end
           | _ => typeErr ("file-position: invalid position spec", posSpec, "(OR (INTEGER 0) (MEMBER :START :END))"))
    | V.StreamStringOut {chunks, len} =>
        (checkOpen s;
         if isKwName (posSpec, "START") then (chunks := []; len := 0; #column r := 0; true)
         else if isKwName (posSpec, "END") then true
         else
           case posSpec of
             V.Fixnum 0 => (chunks := []; len := 0; #column r := 0; true)
           | V.Fixnum n => n = !len
           | _ => false)
    | _ =>
        case lookupFileMeta (#id r) of
          SOME meta =>
            (checkOpen s;
             case !(#fd meta) of
               SOME fd =>
                 let
                   val () = if !(#outPos meta) > 0 then flushOutBuf (meta, fd, s) else ()
                   val () = #unreadChars r := []
                   val () = #unreadBytes r := []
                   val () = #inBuf meta := Word8Vector.fromList []
                   val () = #inPos meta := 0
                   val bpe = IntInf.fromInt (bytesPerElem meta)
                 in
                   if isKwName (posSpec, "START") then
                     ((ignore (Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_SET)); true)
                      handle OS.SysErr _ => false)
                   else if isKwName (posSpec, "END") then
                     ((ignore (Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_END)); true)
                      handle OS.SysErr _ => false)
                   else
                     let
                       val idx =
                         case posSpec of
                           V.Fixnum n => IntInf.fromInt n
                         | V.Bignum z => z
                         | _ => typeErr ("file-position: invalid position spec", posSpec, "(OR (INTEGER 0) (MEMBER :START :END))")
                     in
                       if IntInf.< (idx, IntInf.fromInt 0) then false
                       else
                         let val targetBytes = Position.fromLarge (IntInf.toLarge (IntInf.* (idx, bpe))) in
                           (ignore (Posix.IO.lseek (fd, targetBytes, Posix.IO.SEEK_SET)); true)
                           handle OS.SysErr _ => false
                                | Overflow => false
                         end
                     end
                 end
             | NONE => streamErr ("file-position: stream is closed", s))
        | NONE => false

  fun fileStringLength (s as V.ClStream r : V.cl_stream, obj : V.cl_val) : IntInf.int option =
    case #backing r of
      V.StreamSynonym _ => fileStringLength (derefSynonym s, obj)
    | V.StreamBroadcast [] => SOME (IntInf.fromInt 1)
    | V.StreamBroadcast xs => fileStringLength (List.last xs, obj)
    | _ =>
        let
          val isLatin1 =
            case lookupFileMeta (#id r) of
              SOME meta =>
                if not (#elemCharP meta) then ~1
                else if #externalFormat meta = "LATIN-1" orelse #externalFormat meta = "ISO-8859-1" then 1
                else 0
            | NONE => 0
        in
          if isLatin1 < 0 then NONE
          else
            case obj of
              V.Char cp =>
                if isLatin1 = 1 then SOME (IntInf.fromInt 1)
                else SOME (IntInf.fromInt (String.size (Utf8.encode cp)))
            | V.Arr a =>
                if A.isString a then
                  if isLatin1 = 1 then SOME (IntInf.fromInt (A.length a))
                  else SOME (IntInf.fromInt (String.size (A.stringToUtf8 a)))
                else typeErr ("file-string-length: expected character or string", obj, "(OR CHARACTER STRING)")
            | _ => typeErr ("file-string-length: expected character or string", obj, "(OR CHARACTER STRING)")
        end

  (* ---- Character I/O ---- *)

  fun isWhitespace cp = cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13 orelse cp = 12

  fun readChar (s as V.ClStream r : V.cl_stream) : int option =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => readChar (derefSynonym s)
      | V.StreamTwoWay {input, ...} => readChar input
      | V.StreamEcho {input, output} =>
          let val eb = getEchoBuf (#id r) in
            case !eb of
              (cp, shouldEcho) :: rest =>
                (eb := rest;
                 if shouldEcho then writeChar (cp, output) else ();
                 SOME cp)
            | [] =>
                (case readChar input of
                   NONE => NONE
                 | SOME cp => (writeChar (cp, output); SOME cp))
          end
      | V.StreamConcatenated rxs =>
          (case !(#unreadChars r) of
             c :: rest => (#unreadChars r := rest; SOME c)
           | [] =>
               let
                 fun step () =
                   case !rxs of
                     [] => NONE
                   | cur :: rest =>
                       case readChar cur of
                         SOME cp => SOME cp
                       | NONE => (rxs := rest; step ())
               in
                 step ()
               end)
      | _ =>
          if not (inputStreamP s) then streamErr ("Not an input stream", s)
          else
            case !(#unreadChars r) of
              c :: rest => (#unreadChars r := rest; SOME c)
            | [] =>
                case #backing r of
                  V.StreamStdIn =>
                    (case TextIO.input1 TextIO.stdIn of
                       SOME ch => SOME (Char.ord ch)
                     | NONE => NONE)
                | V.StreamStringIn {codes, cursor, endIdx} =>
                    let val i = !cursor in
                      if i < endIdx then (cursor := i + 1; SOME (Array.sub (codes, i)))
                      else NONE
                    end
                | _ =>
                    (case lookupFileMeta (#id r) of
                       SOME meta =>
                         if not (#elemCharP meta) then
                           typeErr ("read-char: not a character stream", V.Stream s, "STREAM")
                         else
                           (case !(#fd meta) of
                              SOME fd => readCharMeta (meta, fd, s)
                            | NONE => streamErr ("Stream is closed", s))
                     | NONE =>
                         (case #backing r of
                            V.StreamTextFileIn {ins, ...} =>
                              (case TextIO.input1 ins of
                                 SOME ch => SOME (Char.ord ch)
                               | NONE => NONE)
                          | V.StreamGray ex =>
                              (case !grayReadOpsHook ex of
                                 SOME h => #readChar h ()
                               | NONE => streamErr ("read-char not supported on this stream", s))
                          | _ => streamErr ("read-char not supported on this stream", s)))
    end

  and writeChar (cp : int, s as V.ClStream r : V.cl_stream) : unit =
    let
      val () = checkOpen s
      fun bumpCol () = if cp = 10 then #column r := 0 else #column r := !(#column r) + 1
    in
      case #backing r of
        V.StreamSynonym _ => writeChar (cp, derefSynonym s)
      | V.StreamBroadcast xs => List.app (fn sub => writeChar (cp, sub)) xs
      | V.StreamTwoWay {output, ...} => writeChar (cp, output)
      | V.StreamEcho {output, ...} => writeChar (cp, output)
      | _ =>
          if not (outputStreamP s) then streamErr ("Not an output stream", s)
          else
            (case #backing r of
               V.StreamStdOut => (TextIO.output (TextIO.stdOut, Utf8.encode cp); bumpCol ())
             | V.StreamStdErr => (TextIO.output (TextIO.stdErr, Utf8.encode cp); bumpCol ())
             | V.StreamStringOut {chunks, len} =>
                 (chunks := [cp] :: (!chunks); len := !len + 1; bumpCol ())
             | _ =>
                 (case lookupFileMeta (#id r) of
                    SOME meta =>
                      if not (#elemCharP meta) then
                        typeErr ("write-char: not a character stream", V.Stream s, "STREAM")
                      else
                        (case !(#fd meta) of
                           SOME fd =>
                             (syncInBuf (meta, fd);
                              if cp < 128 andalso Word8Array.length (#outBuf meta) > 0 then
                                let
                                  val pos = !(#outPos meta)
                                  val cap = Word8Array.length (#outBuf meta)
                                in
                                  if pos >= cap then flushOutBuf (meta, fd, s) else ();
                                  let val p = !(#outPos meta) in
                                    Word8Array.update (#outBuf meta, p, Word8.fromInt cp);
                                    #outPos meta := p + 1
                                  end
                                end
                              else
                                writeOutVecMeta (meta, fd, encodeCpMeta (meta, cp, s), s);
                              bumpCol ())
                         | NONE => streamErr ("Stream is closed", s))
                  | NONE =>
                      (case #backing r of
                         V.StreamTextFileOut {outs, ...} =>
                           (TextIO.output (outs, Utf8.encode cp); bumpCol ())
                       | _ => streamErr ("write-char not supported on this stream", s))))
    end

  and unreadChar (cp : int, s as V.ClStream r : V.cl_stream) : unit =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => unreadChar (cp, derefSynonym s)
      | V.StreamTwoWay {input, ...} => unreadChar (cp, input)
      | V.StreamEcho _ =>
          let val eb = getEchoBuf (#id r) in
            eb := (cp, false) :: (!eb)
          end
      | V.StreamStringIn {codes, cursor, ...} =>
          if !cursor > 0 andalso Array.sub (codes, !cursor - 1) = cp then
            cursor := !cursor - 1
          else
            #unreadChars r := cp :: (!(#unreadChars r))
      | V.StreamGray ex =>
          (case !grayReadOpsHook ex of
             SOME h => #unreadChar h cp
           | NONE =>
               if not (inputStreamP s) then streamErr ("Not an input stream", s)
               else #unreadChars r := cp :: (!(#unreadChars r)))
      | _ =>
          if not (inputStreamP s) then streamErr ("Not an input stream", s)
          else #unreadChars r := cp :: (!(#unreadChars r))
    end

  and listen (s as V.ClStream r : V.cl_stream) : bool =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => listen (derefSynonym s)
      | V.StreamTwoWay {input, ...} => listen input
      | V.StreamEcho {input, ...} =>
          not (List.null (!(getEchoBuf (#id r)))) orelse listen input
      | V.StreamConcatenated rxs =>
          not (List.null (!(#unreadChars r))) orelse
          let
            fun check [] = false
              | check (x :: rest) =
                  if listen x then true else check rest
          in
            check (!rxs)
          end
      | _ =>
          if not (inputStreamP s) then streamErr ("Not an input stream", s)
          else if not (List.null (!(#unreadChars r))) then true
          else
            case #backing r of
              V.StreamStringIn {cursor, endIdx, ...} => !cursor < endIdx
            | V.StreamStdIn =>
                (case TextIO.canInput (TextIO.stdIn, 1) of
                   SOME n => n > 0
                 | NONE => false)
            | _ =>
                (case lookupFileMeta (#id r) of
                   SOME meta =>
                     if !(#inPos meta) < Word8Vector.length (!(#inBuf meta)) then true
                     else
                       (case !(#fd meta) of
                          SOME fd =>
                            (let
                               val st = Posix.FileSys.fstat fd
                             in
                               if Posix.FileSys.ST.isReg st then
                                 let
                                   val cur = Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_CUR)
                                   val sz = Posix.FileSys.ST.size st
                                 in
                                   Position.< (cur, sz)
                                 end
                               else
                                 (case OS.IO.pollDesc (Posix.FileSys.fdToIOD fd) of
                                    SOME pd => not (List.null (OS.IO.poll ([OS.IO.pollIn pd], SOME Time.zeroTime)))
                                  | NONE => false)
                             end handle OS.SysErr _ => false)
                        | NONE => false)
                 | NONE =>
                     (case #backing r of
                        V.StreamTextFileIn {ins, ...} =>
                          (case TextIO.canInput (ins, 1) of SOME n => n > 0 | NONE => false)
                      | _ => false))
    end

  and readCharNoHang (s as V.ClStream r : V.cl_stream) : {eof : bool, ch : int option} =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => readCharNoHang (derefSynonym s)
      | V.StreamTwoWay {input, ...} => readCharNoHang input
      | V.StreamEcho {input, output} =>
          let val eb = getEchoBuf (#id r) in
            case !eb of
              (cp, shouldEcho) :: rest =>
                (eb := rest;
                 if shouldEcho then writeChar (cp, output) else ();
                 {eof = false, ch = SOME cp})
            | [] =>
                let val res = readCharNoHang input in
                  case #ch res of
                    SOME cp => (writeChar (cp, output); res)
                  | NONE => res
                end
          end
      | V.StreamConcatenated rxs =>
          (case !(#unreadChars r) of
             c :: rest => (#unreadChars r := rest; {eof = false, ch = SOME c})
           | [] =>
               let
                 fun step () =
                   case !rxs of
                     [] => {eof = true, ch = NONE}
                   | cur :: rest =>
                       let val res = readCharNoHang cur in
                         if #eof res then (rxs := rest; step ())
                         else res
                       end
               in
                 step ()
               end)
      | _ =>
          if not (inputStreamP s) then streamErr ("Not an input stream", s)
          else if not (List.null (!(#unreadChars r))) then
            {eof = false, ch = readChar s}
          else
            case #backing r of
              V.StreamStringIn _ =>
                (case readChar s of
                   SOME cp => {eof = false, ch = SOME cp}
                 | NONE => {eof = true, ch = NONE})
            | V.StreamStdIn =>
                (case TextIO.canInput (TextIO.stdIn, 1) of
                   SOME 0 => {eof = false, ch = NONE}
                 | _ =>
                     (case readChar s of
                        SOME cp => {eof = false, ch = SOME cp}
                      | NONE => {eof = true, ch = NONE}))
            | _ =>
                (case lookupFileMeta (#id r) of
                   SOME meta =>
                     if !(#inPos meta) < Word8Vector.length (!(#inBuf meta)) then
                       (case readChar s of
                          SOME cp => {eof = false, ch = SOME cp}
                        | NONE => {eof = true, ch = NONE})
                     else
                       (case !(#fd meta) of
                          SOME fd =>
                            let
                              val readyOrReg =
                                (let val st = Posix.FileSys.fstat fd in
                                   if Posix.FileSys.ST.isReg st then true
                                   else
                                     case OS.IO.pollDesc (Posix.FileSys.fdToIOD fd) of
                                       SOME pd => not (List.null (OS.IO.poll ([OS.IO.pollIn pd], SOME Time.zeroTime)))
                                     | NONE => true
                                 end) handle OS.SysErr _ => true
                            in
                              if not readyOrReg then {eof = false, ch = NONE}
                              else
                                case readChar s of
                                  SOME cp => {eof = false, ch = SOME cp}
                                | NONE => {eof = true, ch = NONE}
                            end
                        | NONE => streamErr ("Stream is closed", s))
                 | NONE =>
                     (case readChar s of
                        SOME cp => {eof = false, ch = SOME cp}
                      | NONE => {eof = true, ch = NONE}))
    end

  and peekChar (peekType : V.cl_val, s as V.ClStream r : V.cl_stream) : int option =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => peekChar (peekType, derefSynonym s)
      | V.StreamTwoWay {input, ...} => peekChar (peekType, input)
      | V.StreamEcho {input, output} =>
          let
            val eb = getEchoBuf (#id r)
            fun nextPair () : (int * bool) option =
              case !eb of
                p :: rest => (eb := rest; SOME p)
              | [] =>
                  (case readChar input of
                     SOME cp => SOME (cp, true)
                   | NONE => NONE)
            fun skipWhile pred =
              case nextPair () of
                NONE => NONE
              | SOME (cp, shouldEcho) =>
                  if pred cp then (
                    if shouldEcho then writeChar (cp, output) else ();
                    skipWhile pred
                  ) else (
                    eb := (cp, shouldEcho) :: (!eb);
                    SOME cp
                  )
          in
            case peekType of
              V.Nil =>
                (case nextPair () of
                   NONE => NONE
                 | SOME (cp, shouldEcho) => (eb := (cp, shouldEcho) :: (!eb); SOME cp))
            | V.Char target => skipWhile (fn cp => cp <> target)
            | _ =>
                if V.isTruthy peekType then skipWhile (!readtableWhitespaceHook)
                else typeErr ("peek-char: invalid peek-type", peekType, "(OR BOOLEAN CHARACTER)")
          end
      | _ =>
          case peekType of
            V.Nil =>
              (case readChar s of
                 NONE => NONE
               | SOME cp => (unreadChar (cp, s); SOME cp))
          | V.Char target =>
              let
                fun lp () =
                  case readChar s of
                    NONE => NONE
                  | SOME cp =>
                      if cp = target then (unreadChar (cp, s); SOME cp)
                      else lp ()
              in
                lp ()
              end
          | _ =>
              if V.isTruthy peekType then
                let
                  fun lp () =
                    case readChar s of
                      NONE => NONE
                    | SOME cp =>
                        if not (!readtableWhitespaceHook cp) then (unreadChar (cp, s); SOME cp)
                        else lp ()
                in
                  lp ()
                end
              else typeErr ("peek-char: invalid peek-type", peekType, "(OR BOOLEAN CHARACTER)")
    end

  and readLine (s : V.cl_stream) : (string * bool) option =
    case readChar s of
      NONE => NONE
    | SOME first =>
        let
          fun lp (cp, acc) =
            if cp = 10 then (String.concat (List.rev acc), false)
            else
              case readChar s of
                NONE => (String.concat (List.rev (Utf8.encode cp :: acc)), true)
              | SOME nxt => lp (nxt, Utf8.encode cp :: acc)
        in
          SOME (lp (first, []))
        end

  and clearInput (s as V.ClStream r : V.cl_stream) : unit =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => clearInput (derefSynonym s)
      | V.StreamTwoWay {input, ...} => clearInput input
      | V.StreamEcho {input, ...} =>
          (getEchoBuf (#id r) := [];
           getEchoByteBuf (#id r) := [];
           clearInput input)
      | V.StreamConcatenated rxs =>
          (#unreadChars r := [];
           case !rxs of [] => () | cur :: _ => clearInput cur)
      | _ =>
          if not (inputStreamP s) then streamErr ("Not an input stream", s)
          else (#unreadChars r := []; #unreadBytes r := [])
    end

  and writeString (str : string, s as V.ClStream r : V.cl_stream) : unit =
    let
      val () = checkOpen s
      val slen = String.size str
      fun scanAscii (i, col) =
        if i >= slen then (true, col)
        else
          let val ord = Char.ord (String.sub (str, i)) in
            if ord >= 128 then (false, col)
            else scanAscii (i + 1, if ord = 10 then 0 else col + 1)
          end
      fun updateColFromStr () =
        let
          val (isAsc, nextCol) = scanAscii (0, !(#column r))
        in
          if isAsc then #column r := nextCol
          else
            let
              val cps = Utf8.explode str
              fun go ([], col) = col
                | go (10 :: rest, _) = go (rest, 0)
                | go (_ :: rest, col) = go (rest, col + 1)
            in
              #column r := go (cps, !(#column r))
            end
        end
    in
      case #backing r of
        V.StreamSynonym _ => writeString (str, derefSynonym s)
      | V.StreamBroadcast xs => List.app (fn sub => writeString (str, sub)) xs
      | V.StreamTwoWay {output, ...} => writeString (str, output)
      | V.StreamEcho {output, ...} => writeString (str, output)
      | _ =>
          if not (outputStreamP s) then streamErr ("Not an output stream", s)
          else
            case #backing r of
              V.StreamStdOut => (TextIO.output (TextIO.stdOut, str); updateColFromStr ())
            | V.StreamStdErr => (TextIO.output (TextIO.stdErr, str); updateColFromStr ())
            | V.StreamStringOut {chunks, len} =>
                let
                  val (isAsc, nextCol) = scanAscii (0, !(#column r))
                in
                  if isAsc then
                    let
                      fun collect (i, acc) =
                        if i < 0 then acc
                        else collect (i - 1, Char.ord (String.sub (str, i)) :: acc)
                    in
                      chunks := collect (slen - 1, []) :: (!chunks);
                      len := !len + slen;
                      #column r := nextCol
                    end
                  else
                    let val cps = Utf8.explode str in
                      chunks := cps :: (!chunks);
                      len := !len + List.length cps;
                      updateColFromStr ()
                    end
                end
            | _ =>
                (case lookupFileMeta (#id r) of
                   SOME meta =>
                     if not (#elemCharP meta) then
                       typeErr ("write-string: not a character stream", V.Stream s, "STREAM")
                     else
                       (case !(#fd meta) of
                          SOME fd =>
                            (syncInBuf (meta, fd);
                             let
                               val (isAsc, nextCol) = scanAscii (0, !(#column r))
                               val cap = Word8Array.length (#outBuf meta)
                             in
                               if isAsc andalso cap > 0 then
                                 let
                                   fun copyLoop off =
                                     if off >= slen then ()
                                     else
                                       let
                                         val pos = !(#outPos meta)
                                         val avail = cap - pos
                                       in
                                         if avail <= 0 then (flushOutBuf (meta, fd, s); copyLoop off)
                                         else
                                           let
                                             val chunk = Int.min (slen - off, avail)
                                             fun cpBytes i =
                                               if i >= chunk then ()
                                               else
                                                 (Word8Array.update (#outBuf meta, pos + i,
                                                    Word8.fromInt (Char.ord (String.sub (str, off + i))));
                                                  cpBytes (i + 1))
                                           in
                                             cpBytes 0;
                                             #outPos meta := pos + chunk;
                                             copyLoop (off + chunk)
                                           end
                                       end
                                 in
                                   copyLoop 0;
                                   #column r := nextCol
                                 end
                               else
                                 (writeOutVecMeta (meta, fd, encodeStrMeta (meta, str, s), s);
                                  updateColFromStr ())
                             end)
                        | NONE => streamErr ("Stream is closed", s))
                 | NONE =>
                     (case #backing r of
                        V.StreamTextFileOut {outs, ...} => (TextIO.output (outs, str); updateColFromStr ())
                      | _ => streamErr ("write-string not supported on this stream", s)))
    end

  and writeLine (str : string, s : V.cl_stream) : unit =
    (writeString (str, s); writeChar (10, s))

  and terpri (s : V.cl_stream) : unit = writeChar (10, s)

  and freshLine (s as V.ClStream r : V.cl_stream) : bool =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => freshLine (derefSynonym s)
      | V.StreamBroadcast [] => false
      | V.StreamBroadcast xs =>
          List.foldl (fn (sub, acc) => freshLine sub orelse acc) false xs
      | V.StreamTwoWay {output, ...} => freshLine output
      | V.StreamEcho {output, ...} => freshLine output
      | _ =>
          if not (outputStreamP s) then streamErr ("Not an output stream", s)
          else if !(#column r) = 0 then false
          else (terpri s; true)
    end

  and finishOutput (s as V.ClStream r : V.cl_stream) : unit =
    if !(#closed r) then ()
    else
      case #backing r of
        V.StreamSynonym _ => finishOutput (derefSynonym s)
      | V.StreamBroadcast xs => List.app finishOutput xs
      | V.StreamTwoWay {output, ...} => finishOutput output
      | V.StreamEcho {output, ...} => finishOutput output
      | V.StreamStdOut => TextIO.flushOut TextIO.stdOut
      | V.StreamStdErr => TextIO.flushOut TextIO.stdErr
      | V.StreamTextFileOut {outs, ...} => TextIO.flushOut outs
      | V.StreamBinFileOut {outs, ...} => BinIO.flushOut outs
      | _ =>
          (case lookupFileMeta (#id r) of
             SOME meta =>
               (case !(#fd meta) of
                  SOME fd => flushOutBuf (meta, fd, s)
                | NONE => ())
           | NONE => ())

  and forceOutput (s : V.cl_stream) : unit = finishOutput s

  and clearOutput (s as V.ClStream r : V.cl_stream) : unit =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => clearOutput (derefSynonym s)
      | V.StreamBroadcast xs => List.app clearOutput xs
      | V.StreamTwoWay {output, ...} => clearOutput output
      | V.StreamEcho {output, ...} => clearOutput output
      | _ =>
          (case lookupFileMeta (#id r) of
             SOME meta => #outPos meta := 0
           | NONE => ())
    end

  (* ---- Binary I/O ---- *)

  fun readByteInt (s as V.ClStream r : V.cl_stream) : IntInf.int option =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => readByteInt (derefSynonym s)
      | V.StreamTwoWay {input, ...} => readByteInt input
      | V.StreamEcho {input, output} =>
          let val eb = getEchoByteBuf (#id r) in
            case !eb of
              (v, shouldEcho) :: rest =>
                (eb := rest;
                 if shouldEcho then writeByteInt (v, output) else ();
                 SOME v)
            | [] =>
                (case readByteInt input of
                   NONE => NONE
                 | SOME v => (writeByteInt (v, output); SOME v))
          end
      | V.StreamConcatenated rxs =>
          let
            fun step () =
              case !rxs of
                [] => NONE
              | cur :: rest =>
                  case readByteInt cur of
                    SOME v => SOME v
                  | NONE => (rxs := rest; step ())
          in
            step ()
          end
      | _ =>
          if not (inputStreamP s) then streamErr ("Not an input stream", s)
          else
            case lookupFileMeta (#id r) of
              SOME meta =>
                if #elemCharP meta then
                  typeErr ("read-byte: not a binary stream", V.Stream s, "STREAM")
                else
                  (case !(#fd meta) of
                     SOME fd =>
                       let
                         val nBytes = bytesPerElem meta
                         val bits = #elemBits meta
                         fun readLe (i, shift, acc : IntInf.int) =
                           if i >= nBytes then SOME acc
                           else
                             case readOneByteMeta (meta, fd, s) of
                               NONE =>
                                 if i = 0 then NONE
                                 else streamErr ("Unexpected EOF mid-element in read-byte", s)
                             | SOME b =>
                                 let
                                   val bVal = IntInf.fromInt (Word8.toInt b)
                                   val term = IntInf.<< (bVal, Word.fromInt shift)
                                 in
                                   readLe (i + 1, shift + 8, IntInf.+ (acc, term))
                                 end
                       in
                         case readLe (0, 0, IntInf.fromInt 0) of
                           NONE => NONE
                         | SOME uval =>
                             if #signedP meta andalso bits > 0 then
                               let
                                 val signBit = IntInf.<< (IntInf.fromInt 1, Word.fromInt (bits - 1))
                                 val modulus = IntInf.<< (IntInf.fromInt 1, Word.fromInt bits)
                               in
                                 if IntInf.>= (uval, signBit) then SOME (IntInf.- (uval, modulus))
                                 else SOME uval
                               end
                             else SOME uval
                       end
                   | NONE => streamErr ("Stream is closed", s))
            | NONE =>
                (case #backing r of
                   V.StreamBinFileIn {ins, ...} =>
                     (case BinIO.input1 ins of
                        SOME w =>
                          let val n = Word8.toInt w in
                            case #elemType r of
                              V.StreamS8 => SOME (IntInf.fromInt (if n >= 128 then n - 256 else n))
                            | _ => SOME (IntInf.fromInt n)
                          end
                      | NONE => NONE)
                 | _ => typeErr ("read-byte: not a binary stream", V.Stream s, "STREAM"))
    end

  and writeByteInt (z : IntInf.int, s as V.ClStream r : V.cl_stream) : unit =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => writeByteInt (z, derefSynonym s)
      | V.StreamBroadcast xs => List.app (fn sub => writeByteInt (z, sub)) xs
      | V.StreamTwoWay {output, ...} => writeByteInt (z, output)
      | V.StreamEcho {output, ...} => writeByteInt (z, output)
      | _ =>
          if not (outputStreamP s) then streamErr ("Not an output stream", s)
          else
            case lookupFileMeta (#id r) of
              SOME meta =>
                if #elemCharP meta then
                  typeErr ("write-byte: not a binary stream", V.Stream s, "STREAM")
                else
                  (case !(#fd meta) of
                     SOME fd =>
                       let
                         val bits = #elemBits meta
                         val nBytes = bytesPerElem meta
                         val modulus = IntInf.<< (IntInf.fromInt 1, Word.fromInt bits)
                         val lo =
                           if #signedP meta then IntInf.~ (IntInf.<< (IntInf.fromInt 1, Word.fromInt (bits - 1)))
                           else IntInf.fromInt 0
                         val hi =
                           if #signedP meta then IntInf.<< (IntInf.fromInt 1, Word.fromInt (bits - 1))
                           else modulus
                         val () =
                           if IntInf.< (z, lo) orelse IntInf.>= (z, hi) then
                             typeErr ("write-byte: integer out of element-type range", V.intInfToVal z, "INTEGER")
                           else ()
                         val u = if IntInf.< (z, IntInf.fromInt 0) then IntInf.+ (z, modulus) else z
                         fun mkBytes (i, cur, acc) =
                           if i >= nBytes then Word8Vector.fromList (List.rev acc)
                           else
                             let
                               val low = IntInf.toInt (IntInf.andb (cur, IntInf.fromInt 255))
                               val rest = IntInf.~>> (cur, 0w8)
                             in
                               mkBytes (i + 1, rest, Word8.fromInt low :: acc)
                             end
                       in
                         syncInBuf (meta, fd);
                         writeOutVecMeta (meta, fd, mkBytes (0, u, []), s)
                       end
                   | NONE => streamErr ("Stream is closed", s))
            | NONE =>
                (case #backing r of
                   V.StreamBinFileOut {outs, ...} =>
                     let
                       val lo = case #elemType r of V.StreamS8 => ~128 | _ => 0
                       val hi = case #elemType r of V.StreamS8 => 128 | _ => 256
                     in
                       if IntInf.< (z, IntInf.fromInt lo) orelse IntInf.>= (z, IntInf.fromInt hi) then
                         typeErr ("write-byte: integer out of range", V.intInfToVal z, "INTEGER")
                       else
                         let val b = Word8.fromInt (IntInf.toInt (IntInf.andb (z, IntInf.fromInt 255))) in
                           BinIO.output1 (outs, b)
                         end
                     end
                 | _ => typeErr ("write-byte: not a binary stream", V.Stream s, "STREAM"))
    end

  fun readByte (s : V.cl_stream) : Word8.word option =
    case readByteInt s of
      NONE => NONE
    | SOME z => SOME (Word8.fromInt (IntInf.toInt (IntInf.andb (z, IntInf.fromInt 255))))

  fun writeByte (w : Word8.word, s : V.cl_stream) : unit =
    writeByteInt (IntInf.fromInt (Word8.toInt w), s)

  (* ---- Diagnostic formatter ---- *)

  fun fmtIntInf (z : IntInf.int) : string =
    if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
    else IntInf.toString z

  fun fmtInt (n : int) : string =
    fmtIntInf (IntInf.fromInt n)

  fun fmtClReal (r : V.cl_real) : string =
    case r of
      V.Fix n => fmtInt n
    | V.Big z => fmtIntInf z
    | V.Ratio q => fmtIntInf (Rational.num q) ^ "/" ^ fmtIntInf (Rational.den q)
    | V.SingleFloat f => N.formatReal (true, f)
    | V.DoubleFloat f => N.formatReal (false, f)

  fun formatSimple (v0 : V.cl_val) : string =
    let
      fun go (v : V.cl_val, visited : int list) : string =
        case v of
          V.Nil => "NIL"
        | V.Unbound => "#<UNBOUND>"
        | V.Fixnum n => fmtInt n
        | V.Bignum z => fmtIntInf z
        | V.Rat q => fmtIntInf (Rational.num q) ^ "/" ^ fmtIntInf (Rational.den q)
        | V.SFloat f => N.formatReal (true, f)
        | V.DFloat f => N.formatReal (false, f)
        | V.Complex (re, im) => "#C(" ^ fmtClReal re ^ " " ^ fmtClReal im ^ ")"
        | V.Char c =>
            if c = 10 then "#\\Newline"
            else if c = 32 then "#\\ "
            else if c >= 33 andalso c <= 126 then "#\\" ^ String.str (Char.chr c)
            else "#\\U+" ^ Int.fmt StringCvt.HEX c
        | V.Sym cell =>
            let
              val s = ClSym.cellSym cell
              val nm = ClSym.name s
            in
              if ClSym.isKeyword s then ":" ^ nm
              else case ClSym.homePkgId s of
                     NONE => "#:" ^ nm
                   | SOME _ => nm
            end
        | V.Pkg p =>
            "#<PACKAGE \"" ^ (case ClPackage.packageName p of SOME nm => nm | NONE => "<deleted>") ^ "\">"
        | V.HashTab _ => "#<HASH-TABLE>"
        | V.Pathname p => "#P\"" ^ ClPathname.namestring p ^ "\""
        | V.RandomState r => "#S(COMMON-LISP:RANDOM-STATE :STATE \"" ^ Random.toString (!r) ^ "\")"
        | V.Readtable _ => "#<READTABLE>"
        | V.Restart (V.ClRestart r) => "#<RESTART " ^ ClSym.name (#name r) ^ ">"
        | V.Stream _ => "#<STREAM>"
        | V.Fun (V.FunNamed (nm, _)) => "#<FUNCTION " ^ nm ^ ">"
        | V.Fun _ => "#<FUNCTION>"
        | V.Struct (V.ClStruct s) =>
            let val V.ClStructDesc d = #desc s in
              "#<STRUCT " ^ ClSym.name (#name d) ^ ">"
            end
        | V.Clos (V.ClClosInstance c) =>
            let val V.ClassWrapper w = !(#wrapper c) in
              "#<" ^ ClSym.name (#className w) ^ ">"
            end
        | V.Arr a =>
            if A.isString a then "\"" ^ String.toString (A.stringToUtf8 a) ^ "\""
            else if A.isBitVector a then
              let
                val n = A.length a
                val bits = List.tabulate (n, fn i =>
                  case A.rowMajorAref (a, i) of V.Fixnum 1 => #"1" | _ => #"0")
              in
                "#*" ^ String.implode bits
              end
            else if A.isVector a then
              let val id = V.objId v in
                if List.exists (fn x => x = id) visited then "#<CYCLE>"
                else
                  let
                    val vis' = id :: visited
                    val n = A.length a
                    val xs = List.tabulate (n, fn i => go (A.rowMajorAref (a, i), vis'))
                  in
                    "#(" ^ String.concatWith " " xs ^ ")"
                  end
              end
            else "#<ARRAY>"
        | V.Cons _ =>
            let val id = V.objId v in
              if List.exists (fn x => x = id) visited then "#<CYCLE>"
              else
                let
                  val vis' = id :: visited
                  fun walk (cur, acc) =
                    case cur of
                      V.Nil => "(" ^ String.concatWith " " (List.rev acc) ^ ")"
                    | V.Cons (ca, cd) =>
                        let
                          val aStr = go (!ca, vis')
                          val next = !cd
                          val nid = V.objId next
                        in
                          case next of
                            V.Cons _ =>
                              if List.exists (fn x => x = nid) vis' then
                                "(" ^ String.concatWith " " (List.rev (aStr :: acc)) ^ " . #<CYCLE>)"
                              else
                                walk (next, aStr :: acc)
                          | _ => walk (next, aStr :: acc)
                        end
                    | _ => "(" ^ String.concatWith " " (List.rev acc) ^ " . " ^ go (cur, vis') ^ ")"
                in
                  walk (v, [])
                end
            end
    in
      go (v0, [])
    end

  (* ---- Fast M6 reader/printer interfaces ---- *)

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

  fun openRawCharSource (s as V.ClStream r : V.cl_stream) : raw_char_source =
    let
      val () = checkOpen s
    in
      case #backing r of
        V.StreamSynonym _ => openRawCharSource (derefSynonym s)
      | V.StreamTwoWay {input, ...} => openRawCharSource input
      | V.StreamStringIn {codes, cursor, endIdx} =>
          RawCodeArray {
            codes = codes,
            cursor = cursor,
            endIdx = endIdx,
            unread = #unreadChars r
          }
      | _ =>
          if not (inputStreamP s) then streamErr ("Not an input stream", s)
          else
            case lookupFileMeta (#id r) of
              SOME meta =>
                if not (#elemCharP meta) then
                  typeErr ("read-char: not a character stream", V.Stream s, "STREAM")
                else
                  (case !(#fd meta) of
                     NONE => streamErr ("Stream is closed", s)
                   | SOME _ =>
                       let
                         val latin1 =
                           #externalFormat meta = "LATIN-1"
                           orelse #externalFormat meta = "ISO-8859-1"
                         fun refill () : bool =
                           case !(#fd meta) of
                             NONE => streamErr ("Stream is closed", s)
                           | SOME fd =>
                               let
                                 val () = if !(#outPos meta) > 0 then flushOutBuf (meta, fd, s) else ()
                                 val vec =
                                   Posix.IO.readVec (fd, 16384)
                                   handle OS.SysErr (msg, _) => streamErr ("Read error: " ^ msg, s)
                               in
                                 #inBuf meta := vec;
                                 #inPos meta := 0;
                                 Word8Vector.length vec > 0
                               end
                       in
                         RawBytes {
                           buf = #inBuf meta,
                           pos = #inPos meta,
                           unread = #unreadChars r,
                           latin1 = latin1,
                           refill = refill,
                           readSlow = fn () => readChar s,
                           unreadSlow = fn cp => unreadChar (cp, s)
                         }
                       end)
            | NONE =>
                RawCallbacks {
                  readChar = fn () => readChar s,
                  unreadChar = fn cp => unreadChar (cp, s),
                  peekChar = fn () => peekChar (V.Nil, s)
                }
    end

  fun streamColumn (s as V.ClStream r : V.cl_stream) : int =
    case #backing r of
      V.StreamSynonym _ => streamColumn (derefSynonym s)
    | V.StreamTwoWay {output, ...} => streamColumn output
    | V.StreamEcho {output, ...} => streamColumn output
    | V.StreamBroadcast [] => 0
    | V.StreamBroadcast xs => streamColumn (List.last xs)
    | _ => !(#column r)

  local
    exception FastWriteFallback

    fun isSimpleSymStart (c : char) : bool =
      (c >= #"A" andalso c <= #"Z") orelse c = #"*"

    fun isSimpleSymBody (c : char) : bool =
      (c >= #"A" andalso c <= #"Z")
      orelse (c >= #"0" andalso c <= #"9")
      orelse c = #"-" orelse c = #"*" orelse c = #"_"
      orelse c = #"/" orelse c = #"<" orelse c = #">"
      orelse c = #"=" orelse c = #"?" orelse c = #"!"

    fun isSimplePlainSymName (nm : string) : bool =
      let val n = String.size nm in
        if n = 0 then false
        else if not (isSimpleSymStart (String.sub (nm, 0))) then false
        else
          let
            fun lp i =
              if i >= n then true
              else if isSimpleSymBody (String.sub (nm, i)) then lp (i + 1)
              else false
          in
            lp 1
          end
      end

    fun isStructArr (a : V.cl_array) : bool =
      A.isVector a andalso A.length a > 0 andalso
      (case A.rowMajorAref (a, 0) of
         V.Sym cell => ClSym.name (ClSym.cellSym cell) = "%__RLISP-STRUCT-INSTANCE__"
       | _ => false)

    fun digitChar (d : int) : char =
      if d < 10 then Char.chr (48 + d) else Char.chr (55 + d)

    val clNilSym : ClSym.sym =
      let val (s, _) = ClPackage.intern (V.pkgRegistry, "NIL", ClPackage.clPackage V.pkgRegistry) in s end
  in
    fun writeObjectFast {
          obj : V.cl_val,
          escape : bool,
          readably : bool,
          base : int,
          radix : bool,
          caseMode : string,
          level : int option,
          length : int option,
          array : bool,
          gensym : bool,
          defaultFloat = _ : string,
          readBase : int,
          curPkg : ClPackage.package option
        } : string option =
      if readably orelse base < 2 orelse base > 36 then NONE
      else if escape andalso (caseMode <> "UPCASE" orelse base <> 10) then NONE
      else if (not escape) andalso caseMode <> "UPCASE" then NONE
      else
        let
          val effEscape = escape orelse readably
          val effArray = array orelse readably
          val effGensym = gensym orelse readably
          val effLevel = if readably then NONE else level
          val effLength = if readably then NONE else length

          val buf = ref (CharArray.array (128, #"\000"))
          val len = ref 0

          fun ensure (extra : int) : unit =
            let
              val cur = !buf
              val cap = CharArray.length cur
              val need = !len + extra
            in
              if need <= cap then ()
              else
                let
                  val newCap = Int.max (need, cap * 2)
                  val nxt = CharArray.array (newCap, #"\000")
                  fun copy i =
                    if i >= !len then ()
                    else (CharArray.update (nxt, i, CharArray.sub (cur, i)); copy (i + 1))
                in
                  copy 0;
                  buf := nxt
                end
            end

          fun addChar (c : char) : unit =
            (ensure 1;
             CharArray.update (!buf, !len, c);
             len := !len + 1)

          fun addStr (s : string) : unit =
            let val n = String.size s in
              if n = 0 then ()
              else
                (ensure n;
                 let
                   val arr = !buf
                   val baseOff = !len
                   fun lp i =
                     if i >= n then ()
                     else (CharArray.update (arr, baseOff + i, String.sub (s, i)); lp (i + 1))
                 in
                   lp 0;
                   len := baseOff + n
                 end)
            end

          fun emitRadixPrefix () : unit =
            if not radix then ()
            else if base = 2 then addStr "#b"
            else if base = 8 then addStr "#o"
            else if base = 16 then addStr "#x"
            else if base = 10 then ()
            else (addChar #"#"; emitPosInt (base, 10, []); addChar #"r")

          and emitPosInt (q : int, b : int, acc : char list) : unit =
            let
              val d = digitChar (q mod b)
              val q' = q div b
            in
              if q' = 0 then List.app addChar (d :: acc)
              else emitPosInt (q', b, d :: acc)
            end

          fun emitFixnum (n : int) : unit =
            (emitRadixPrefix ();
             if n = 0 then addChar #"0"
             else if n > 0 then emitPosInt (n, base, [])
             else
               let
                 fun lp (q, acc) =
                   let
                     val d = digitChar (~(Int.rem (q, base)))
                     val q' = Int.quot (q, base)
                   in
                     if q' = 0 then (addChar #"-"; List.app addChar (d :: acc))
                     else lp (q', d :: acc)
                   end
               in
                 lp (n, [])
               end;
             if radix andalso base = 10 then addChar #"." else ())

          fun emitIntInf (z : IntInf.int) : unit =
            let
              val zero = IntInf.fromInt 0
              val b = IntInf.fromInt base
              fun lp (q, acc) =
                let
                  val (q', rem) = IntInf.quotRem (q, b)
                  val d = digitChar (IntInf.toInt (IntInf.abs rem))
                in
                  if q' = zero then List.app addChar (d :: acc)
                  else lp (q', d :: acc)
                end
            in
              emitRadixPrefix ();
              if z = zero then addChar #"0"
              else if IntInf.< (z, zero) then (addChar #"-"; lp (z, []))
              else lp (z, []);
              if radix andalso base = 10 then addChar #"." else ()
            end

          fun symIsAccessible (s : ClSym.sym, nm : string) : bool =
            case curPkg of
              NONE => false
            | SOME pkg =>
                (case ClPackage.findSymbol (nm, pkg) of
                   SOME (found, _) => ClSym.equal (found, s)
                 | NONE => false)

          fun emitSym (s : ClSym.sym) : unit =
            let val nm = ClSym.name s in
              if not effEscape then addStr nm
              else if not (isSimplePlainSymName nm) then raise FastWriteFallback
              else if ClSym.isKeyword s then (addChar #":"; addStr nm)
              else
                case ClSym.homePkgId s of
                  NONE => (if effGensym then addStr "#:" else (); addStr nm)
                | SOME _ =>
                    if symIsAccessible (s, nm) then addStr nm
                    else raise FastWriteFallback
            end

          fun emitLevelTooDeep () = addChar #"#"

          fun levelExceeded (depth : int) : bool =
            case effLevel of
              NONE => false
            | SOME lim => depth >= lim

          fun lengthExceeded (idx : int) : bool =
            case effLength of
              NONE => false
            | SOME lim => idx >= lim

          fun go (v : V.cl_val, depth : int) : unit =
            if depth > 4096 then raise FastWriteFallback
            else
              case v of
                V.Nil =>
                  if not effEscape then addStr "NIL"
                  else if symIsAccessible (clNilSym, "NIL") then addStr "NIL"
                  else raise FastWriteFallback
              | V.Fixnum n => emitFixnum n
              | V.Bignum z => emitIntInf z
              | V.Sym cell => emitSym (ClSym.cellSym cell)
              | V.Char cp =>
                  if not effEscape then addStr (Utf8.encode cp)
                  else if cp = 10 then addStr "#\\Newline"
                  else if cp = 9 then addStr "#\\Tab"
                  else if cp >= 32 andalso cp <= 126 then
                    (addStr "#\\"; addChar (Char.chr cp))
                  else raise FastWriteFallback
              | V.Arr a =>
                  if not (A.isVector a) then raise FastWriteFallback
                  else if isStructArr a then raise FastWriteFallback
                  else if A.isString a then
                    if not effEscape then addStr (A.stringToUtf8 a)
                    else
                      let val n = A.length a in
                        addChar #"\"";
                        let
                          fun lp i =
                            if i >= n then ()
                            else
                              (case A.rowMajorAref (a, i) of
                                 V.Char cp =>
                                   if cp = 34 orelse cp = 92 then
                                     (addChar #"\\"; addChar (Char.chr cp))
                                   else if cp >= 32 andalso cp <= 126 then
                                     addChar (Char.chr cp)
                                   else addStr (Utf8.encode cp)
                               | _ => raise FastWriteFallback;
                               lp (i + 1))
                        in
                          lp 0
                        end;
                        addChar #"\""
                      end
                  else if A.isBitVector a then
                    if not effArray then raise FastWriteFallback
                    else
                      let val n = A.length a in
                        addStr "#*";
                        let
                          fun lp i =
                            if i >= n then ()
                            else
                              (case A.rowMajorAref (a, i) of
                                 V.Fixnum 1 => addChar #"1"
                               | _ => addChar #"0";
                               lp (i + 1))
                        in
                          lp 0
                        end
                      end
                  else if A.isVector a then
                    if not effArray then raise FastWriteFallback
                    else if levelExceeded depth then emitLevelTooDeep ()
                    else
                      let val n = A.length a in
                        addStr "#(";
                        let
                          fun lp i =
                            if i >= n then ()
                            else if lengthExceeded i then
                              (if i > 0 then addChar #" " else (); addStr "...")
                            else
                              (if i > 0 then addChar #" " else ();
                               go (A.rowMajorAref (a, i), depth + 1);
                               lp (i + 1))
                        in
                          lp 0
                        end;
                        addChar #")"
                      end
                  else raise FastWriteFallback
              | V.Cons _ =>
                  if levelExceeded depth then emitLevelTooDeep ()
                  else
                    (addChar #"(";
                     let
                       fun walk (cur, idx) =
                         case cur of
                           V.Cons (ca, cd) =>
                             if lengthExceeded idx then
                               (if idx > 0 then addChar #" " else (); addStr "...")
                             else
                               (if idx > 0 then addChar #" " else ();
                                go (!ca, depth + 1);
                                case !cd of
                                  V.Nil => ()
                                | nxt as V.Cons _ => walk (nxt, idx + 1)
                                | tail =>
                                    (addStr " . "; go (tail, depth + 1)))
                         | _ => raise FastWriteFallback
                     in
                       walk (v, 0)
                     end;
                     addChar #")")
              | _ => raise FastWriteFallback
        in
          (go (obj, 0);
           SOME (CharArraySlice.vector (CharArraySlice.slice (!buf, 0, SOME (!len)))))
          handle FastWriteFallback => NONE
        end
  end
end
