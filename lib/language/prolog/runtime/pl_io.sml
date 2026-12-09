(* ISO/IEC 13211-1 Clauses 8.11-8.14 stream manager and term I/O
   (pl_io_sig.sml).

   Implements: PL_IO *)
structure PlIo : PL_IO =
struct
  type stream_id = int

  datatype io_mode = ModeRead | ModeWrite | ModeAppend
  datatype stream_type = TypeText | TypeBinary
  datatype eof_action = EofError | EofCode | EofReset
  datatype eof_state = EofNot | EofAt | EofPast

  type position = {
    byteOffset : int,
    charCount : int,
    lineCount : int,
    linePos : int
  }

  type open_opts = {
    streamType : stream_type,
    alias : string option,
    eofAction : eof_action,
    reposition : bool
  }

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

  type read_result = {
    term : PlTerm.term,
    variables : PlTerm.term list,
    variableNames : (string * PlTerm.term) list,
    singletons : (string * PlTerm.term) list
  }

  type write_opts = {
    quoted : bool,
    ignoreOps : bool,
    numbervars : bool,
    maxDepth : int option,
    variableNames : (string * PlTerm.term) list,
    opTable : PlOp.table
  }

  exception IoError of PlTerm.term

  val defaultOpenOpts : open_opts = {
    streamType = TypeText,
    alias = NONE,
    eofAction = EofCode,
    reposition = true
  }

  val defaultWriteOpts : write_opts = {
    quoted = false,
    ignoreOps = false,
    numbervars = false,
    maxDepth = NONE,
    variableNames = [],
    opTable = PlOp.iso
  }

  val userInputId = 0
  val userOutputId = 1
  val userErrorId = 2

  fun streamTerm (id : stream_id) : PlTerm.term =
    PlTerm.Blob (PlTerm.blobStream, id)

  (* ---- ISO error builders ---- *)

  fun atomT (st : PlTerm.state, name : string) : PlTerm.term =
    PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, name))

  fun str1 (st : PlTerm.state, name : string, a1 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 1)
    in
      PlTerm.Str1 (fid, a1)
    end

  fun str2 (st : PlTerm.state, name : string, a1 : PlTerm.term, a2 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 2)
    in
      PlTerm.Str2 (fid, a1, a2)
    end

  fun str3 (st : PlTerm.state, name : string, a1 : PlTerm.term, a2 : PlTerm.term, a3 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 3)
    in
      PlTerm.Str3 (fid, a1, a2, a3)
    end

  fun mkErr (st : PlTerm.state, err : PlTerm.term, ctx : string) : PlTerm.term =
    str2 (st, "error", err, atomT (st, ctx))

  fun errInst (st, ctx) =
    raise IoError (mkErr (st, atomT (st, "instantiation_error"), ctx))

  fun errType (st, expected, culprit, ctx) =
    raise IoError (mkErr (st, str2 (st, "type_error", atomT (st, expected), culprit), ctx))

  fun errDomain (st, dom, culprit, ctx) =
    raise IoError (mkErr (st, str2 (st, "domain_error", atomT (st, dom), culprit), ctx))

  fun errExistence (st, obj, culprit, ctx) =
    raise IoError (mkErr (st, str2 (st, "existence_error", atomT (st, obj), culprit), ctx))

  fun errPermission (st, oper, ptype, culprit, ctx) =
    raise IoError (mkErr (st, str3 (st, "permission_error", atomT (st, oper), atomT (st, ptype), culprit), ctx))

  fun errRepresentation (st, flag, ctx) =
    raise IoError (mkErr (st, str1 (st, "representation_error", atomT (st, flag)), ctx))

  fun errSyntax (st, kind, ctx) =
    raise IoError (mkErr (st, str1 (st, "syntax_error", atomT (st, kind)), ctx))

  (* ---- Stream backend representation ---- *)

  datatype backend =
      BkStdIn
    | BkStdOut
    | BkStdErr
    | BkFileIn of {
        rd : BinPrimIO.reader,
        buf : string ref,
        bufPos : int ref
      }
    | BkFileOut of {
        wr : BinPrimIO.writer
      }
    | BkStringIn of {
        data : string,
        cursor : int ref
      }
    | BkStringOut of {
        buf : Word8Array.array ref,
        len : int ref,
        cursor : int ref
      }

  type stream_entry = {
    id : stream_id,
    fileName : string option,
    mode : io_mode,
    streamType : stream_type,
    eofAction : eof_action,
    reposition : bool,
    isStandard : bool,
    closed : bool ref,
    eofState : eof_state ref,
    byteOffset : int ref,
    charCount : int ref,
    lineCount : int ref,
    linePos : int ref,
    peekBuf : int list ref,
    backend : backend
  }

  type state = {
    streams : stream_entry option array ref,
    nextId : int ref,
    aliases : (string * stream_id) list ref,
    curIn : stream_id ref,
    curOut : stream_id ref
  }

  fun growStreams (io : state, needed : int) : unit =
    let
      val old = !(#streams io)
      val n = Array.length old
    in
      if needed < n then ()
      else
        let
          fun nextSize sz = if needed < sz then sz else nextSize (sz * 2)
          val sz = nextSize (if n < 16 then 16 else n)
          val arr = Array.array (sz, NONE)
          fun copy i =
            if i >= n then ()
            else (Array.update (arr, i, Array.sub (old, i)); copy (i + 1))
        in
          copy 0;
          #streams io := arr
        end
    end

  fun allocStream (io : state, mkEntry : stream_id -> stream_entry) : stream_id =
    let
      val id = !(#nextId io)
      val () = #nextId io := id + 1
      val () = growStreams (io, id)
      val entry = mkEntry id
    in
      Array.update (!(#streams io), id, SOME entry);
      id
    end

  fun findAlias (io : state, name : string) : stream_id option =
    let
      fun go [] = NONE
        | go ((a, id) :: rest) = if a = name then SOME id else go rest
    in
      go (!(#aliases io))
    end

  fun aliasesOf (io : state, id : stream_id) : string list =
    let
      fun go ([], acc) = List.rev acc
        | go ((a, i) :: rest, acc) =
            if i = id then go (rest, a :: acc) else go (rest, acc)
    in
      go (!(#aliases io), [])
    end

  fun removeAliasesOf (io : state, id : stream_id) : unit =
    #aliases io := List.filter (fn (_, i) => i <> id) (!(#aliases io))

  fun registerAlias (plSt : PlTerm.state, io : state, name : string, id : stream_id, ctx : string) : unit =
    case findAlias (io, name) of
      SOME _ =>
        errPermission (plSt, "open", "source_sink", str1 (plSt, "alias", atomT (plSt, name)), ctx)
    | NONE =>
        #aliases io := !(#aliases io) @ [(name, id)]

  fun getEntryOpt (io : state, id : stream_id) : stream_entry option =
    let
      val arr = !(#streams io)
    in
      if id < 0 orelse id >= Array.length arr then NONE
      else
        case Array.sub (arr, id) of
          SOME e => if !(#closed e) then NONE else SOME e
        | NONE => NONE
    end

  fun getEntry (plSt : PlTerm.state, io : state, id : stream_id, ctx : string) : stream_entry =
    case getEntryOpt (io, id) of
      SOME e => e
    | NONE => errExistence (plSt, "stream", streamTerm id, ctx)

  fun create () : state =
    let
      val io : state = {
        streams = ref (Array.array (16, NONE)),
        nextId = ref 0,
        aliases = ref [],
        curIn = ref userInputId,
        curOut = ref userOutputId
      }
      val _ = allocStream (io, fn id => {
        id = id,
        fileName = SOME "user_input",
        mode = ModeRead,
        streamType = TypeText,
        eofAction = EofReset,
        reposition = false,
        isStandard = true,
        closed = ref false,
        eofState = ref EofNot,
        byteOffset = ref 0,
        charCount = ref 0,
        lineCount = ref 1,
        linePos = ref 0,
        peekBuf = ref [],
        backend = BkStdIn
      })
      val _ = allocStream (io, fn id => {
        id = id,
        fileName = SOME "user_output",
        mode = ModeWrite,
        streamType = TypeText,
        eofAction = EofCode,
        reposition = false,
        isStandard = true,
        closed = ref false,
        eofState = ref EofNot,
        byteOffset = ref 0,
        charCount = ref 0,
        lineCount = ref 1,
        linePos = ref 0,
        peekBuf = ref [],
        backend = BkStdOut
      })
      val _ = allocStream (io, fn id => {
        id = id,
        fileName = SOME "user_error",
        mode = ModeWrite,
        streamType = TypeText,
        eofAction = EofCode,
        reposition = false,
        isStandard = true,
        closed = ref false,
        eofState = ref EofNot,
        byteOffset = ref 0,
        charCount = ref 0,
        lineCount = ref 1,
        linePos = ref 0,
        peekBuf = ref [],
        backend = BkStdErr
      })
      val () = #aliases io := [
        ("user_input", userInputId),
        ("user_output", userOutputId),
        ("user_error", userErrorId)
      ]
    in
      io
    end

  fun currentInput (io : state) : stream_id = !(#curIn io)
  fun currentOutput (io : state) : stream_id = !(#curOut io)

  fun isInputMode ModeRead = true
    | isInputMode _ = false

  fun setCurrentInput (plSt : PlTerm.state, io : state, id : stream_id) : unit =
    let
      val e = getEntry (plSt, io, id, "set_input/1")
    in
      if isInputMode (#mode e) then #curIn io := id
      else errPermission (plSt, "input", "stream", streamTerm id, "set_input/1")
    end

  fun setCurrentOutput (plSt : PlTerm.state, io : state, id : stream_id) : unit =
    let
      val e = getEntry (plSt, io, id, "set_output/1")
    in
      if not (isInputMode (#mode e)) then #curOut io := id
      else errPermission (plSt, "output", "stream", streamTerm id, "set_output/1")
    end

  fun resolveStream (plSt : PlTerm.state, io : state, t : PlTerm.term, ctx : string) : stream_id =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (plSt, ctx)
    | PlTerm.Blob (k, id) =>
        if k = PlTerm.blobStream then
          (ignore (getEntry (plSt, io, id, ctx)); id)
        else
          errDomain (plSt, "stream_or_alias", PlTerm.Blob (k, id), ctx)
    | PlTerm.Atom aid =>
        let
          val name = PlTerm.atomName (PlTerm.atoms plSt, aid)
        in
          case findAlias (io, name) of
            SOME id => (ignore (getEntry (plSt, io, id, ctx)); id)
          | NONE => errExistence (plSt, "stream", PlTerm.Atom aid, ctx)
        end
    | other => errDomain (plSt, "stream_or_alias", other, ctx)

  fun allStreams (io : state) : stream_id list =
    let
      val arr = !(#streams io)
      val n = !(#nextId io)
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          case Array.sub (arr, i) of
            SOME e =>
              if !(#closed e) then go (i + 1, acc)
              else go (i + 1, #id e :: acc)
          | NONE => go (i + 1, acc)
    in
      go (0, [])
    end

  (* ---- Opening and closing ---- *)

  fun checkAliasFree (plSt : PlTerm.state, io : state, aliasOpt : string option, ctx : string) : unit =
    case aliasOpt of
      NONE => ()
    | SOME a =>
        (case findAlias (io, a) of
           SOME _ => errPermission (plSt, "open", "source_sink", str1 (plSt, "alias", atomT (plSt, a)), ctx)
         | NONE => ())

  fun openFile (plSt : PlTerm.state, io : state, path : string, mode : io_mode, opts : open_opts) : stream_id =
    let
      val () = checkAliasFree (plSt, io, #alias opts, "open/4")
      val (backend, canReposition, initOffset) =
        case mode of
          ModeRead =>
            let
              val ins =
                BinIO.openIn path
                handle IO.Io _ => errExistence (plSt, "source_sink", atomT (plSt, path), "open/4")
              val (rd as BinPrimIO.RD {setPos, ...}, initVec) =
                BinIO.StreamIO.getReader (BinIO.getInstream ins)
              val initStr = Byte.bytesToString initVec
              val repos = #reposition opts andalso Option.isSome setPos
            in
              (BkFileIn {rd = rd, buf = ref initStr, bufPos = ref 0}, repos, 0)
            end
        | ModeWrite =>
            let
              val outs =
                BinIO.openOut path
                handle IO.Io _ => errPermission (plSt, "open", "source_sink", atomT (plSt, path), "open/4")
              val (wr as BinPrimIO.WR {setPos, ...}, _) =
                BinIO.StreamIO.getWriter (BinIO.getOutstream outs)
              val repos = #reposition opts andalso Option.isSome setPos
            in
              (BkFileOut {wr = wr}, repos, 0)
            end
        | ModeAppend =>
            let
              val outs =
                BinIO.openAppend path
                handle IO.Io _ => errPermission (plSt, "open", "source_sink", atomT (plSt, path), "open/4")
              val (wr as BinPrimIO.WR {getPos, setPos, ...}, _) =
                BinIO.StreamIO.getWriter (BinIO.getOutstream outs)
              val off =
                case getPos of
                  SOME f => (Position.toInt (f ()) handle _ => 0)
                | NONE => 0
              val repos = #reposition opts andalso Option.isSome setPos
            in
              (BkFileOut {wr = wr}, repos, off)
            end
      val id = allocStream (io, fn sid => {
        id = sid,
        fileName = SOME path,
        mode = mode,
        streamType = #streamType opts,
        eofAction = #eofAction opts,
        reposition = canReposition,
        isStandard = false,
        closed = ref false,
        eofState = ref EofNot,
        byteOffset = ref initOffset,
        charCount = ref 0,
        lineCount = ref 1,
        linePos = ref 0,
        peekBuf = ref [],
        backend = backend
      })
      val () =
        case #alias opts of
          SOME a => registerAlias (plSt, io, a, id, "open/4")
        | NONE => ()
    in
      id
    end

  fun openStringIn (plSt : PlTerm.state, io : state, content : string, opts : open_opts) : stream_id =
    let
      val () = checkAliasFree (plSt, io, #alias opts, "open/4")
      val id = allocStream (io, fn sid => {
        id = sid,
        fileName = NONE,
        mode = ModeRead,
        streamType = #streamType opts,
        eofAction = #eofAction opts,
        reposition = #reposition opts,
        isStandard = false,
        closed = ref false,
        eofState = ref EofNot,
        byteOffset = ref 0,
        charCount = ref 0,
        lineCount = ref 1,
        linePos = ref 0,
        peekBuf = ref [],
        backend = BkStringIn {data = content, cursor = ref 0}
      })
      val () =
        case #alias opts of
          SOME a => registerAlias (plSt, io, a, id, "open/4")
        | NONE => ()
    in
      id
    end

  fun openStringOut (plSt : PlTerm.state, io : state, opts : open_opts) : stream_id =
    let
      val () = checkAliasFree (plSt, io, #alias opts, "open/4")
      val id = allocStream (io, fn sid => {
        id = sid,
        fileName = NONE,
        mode = ModeWrite,
        streamType = #streamType opts,
        eofAction = #eofAction opts,
        reposition = #reposition opts,
        isStandard = false,
        closed = ref false,
        eofState = ref EofNot,
        byteOffset = ref 0,
        charCount = ref 0,
        lineCount = ref 1,
        linePos = ref 0,
        peekBuf = ref [],
        backend = BkStringOut {buf = ref (Word8Array.array (64, 0w0)), len = ref 0, cursor = ref 0}
      })
      val () =
        case #alias opts of
          SOME a => registerAlias (plSt, io, a, id, "open/4")
        | NONE => ()
    in
      id
    end

  fun getStringOut (io : state, id : stream_id) : string =
    let
      val arr = !(#streams io)
    in
      if id < 0 orelse id >= Array.length arr then raise Subscript
      else
        case Array.sub (arr, id) of
          SOME e =>
            (case #backend e of
               BkStringOut {buf, len, ...} =>
                 let
                   val b = !buf
                   val n = !len
                 in
                   CharVector.tabulate (n, fn i => Char.chr (Word8.toInt (Word8Array.sub (b, i))))
                 end
             | _ => raise Subscript)
        | NONE => raise Subscript
    end

  fun flushBackend (e : stream_entry) : unit =
    case #backend e of
      BkStdOut => TextIO.flushOut TextIO.stdOut
    | BkStdErr => TextIO.flushOut TextIO.stdErr
    | BkFileOut _ => () (* BinPrimIO writer flushes on every writeVec *)
    | BkStringOut _ => ()
    | _ => ()

  fun flushOutput (plSt : PlTerm.state, io : state, id : stream_id) : unit =
    let
      val e = getEntry (plSt, io, id, "flush_output/1")
    in
      if isInputMode (#mode e) then
        errPermission (plSt, "output", "stream", streamTerm id, "flush_output/1")
      else
        flushBackend e
    end

  fun flushAll (io : state) : unit =
    List.app (fn id =>
      case getEntryOpt (io, id) of
        SOME e => if isInputMode (#mode e) then () else (flushBackend e handle _ => ())
      | NONE => ())
      (allStreams io)

  fun close (plSt : PlTerm.state, io : state, id : stream_id, force : bool) : unit =
    let
      val e = getEntry (plSt, io, id, "close/2")
    in
      if #isStandard e then
        (* ISO 8.11.6: closing standard user streams is a safe no-op (flush only). *)
        (flushBackend e handle _ => ())
      else
        let
          val () =
            if not (isInputMode (#mode e)) then
              (flushBackend e handle ex => if force then () else raise ex)
            else ()
          val () =
            (case #backend e of
               BkFileIn {rd = BinPrimIO.RD {close = cl, ...}, ...} => cl ()
             | BkFileOut {wr = BinPrimIO.WR {close = cl, ...}, ...} => cl ()
             | _ => ())
            handle _ => if force then () else ()
          val () = #closed e := true
          val () = removeAliasesOf (io, id)
          val () = if !(#curIn io) = id then #curIn io := userInputId else ()
          val () = if !(#curOut io) = id then #curOut io := userOutputId else ()
        in
          ()
        end
    end

  (* ---- Low-level raw byte reading and writing ---- *)

  fun pullOneByte (e : stream_entry) : int option =
    case #backend e of
      BkStdIn =>
        (case TextIO.input1 TextIO.stdIn of
           SOME c => SOME (Char.ord c)
         | NONE => NONE)
    | BkStringIn {data, cursor} =>
        let val p = !cursor in
          if p >= String.size data then NONE
          else (cursor := p + 1; SOME (Char.ord (String.sub (data, p))))
        end
    | BkFileIn {rd = BinPrimIO.RD {readVec, ...}, buf, bufPos} =>
        let
          val s = !buf
          val p = !bufPos
        in
          if p < String.size s then
            (bufPos := p + 1; SOME (Char.ord (String.sub (s, p))))
          else
            case readVec of
              NONE => NONE
            | SOME rf =>
                let
                  val chunk = Byte.bytesToString (rf 4096)
                in
                  if String.size chunk = 0 then NONE
                  else (buf := chunk; bufPos := 1; SOME (Char.ord (String.sub (chunk, 0))))
                end
        end
    | _ => NONE

  fun ensurePeekBytes (e : stream_entry, count : int) : int list =
    let
      val cur = !(#peekBuf e)
      val len = List.length cur
      fun fill (n, accRev) =
        if n >= count then List.rev accRev
        else
          case pullOneByte e of
            NONE => List.rev accRev
          | SOME b => fill (n + 1, b :: accRev)
    in
      if len >= count then cur
      else
        let
          val filled = fill (len, List.rev cur)
        in
          #peekBuf e := filled;
          filled
        end
    end

  fun dropPeekBytes (e : stream_entry, n : int) : unit =
    let
      fun drop (0, xs) = xs
        | drop (_, []) = []
        | drop (k, _ :: xs) = drop (k - 1, xs)
    in
      #peekBuf e := drop (n, !(#peekBuf e))
    end

  fun writeRawBytes (plSt : PlTerm.state, e : stream_entry, s : string, ctx : string) : unit =
    let
      val n = String.size s
    in
      if n = 0 then ()
      else
        case #backend e of
          BkStdOut => TextIO.output (TextIO.stdOut, s)
        | BkStdErr => TextIO.output (TextIO.stdErr, s)
        | BkFileOut {wr = BinPrimIO.WR {writeVec, ...}} =>
            (case writeVec of
               SOME wf =>
                 let
                   val v = Byte.stringToBytes s
                   val sl = Word8VectorSlice.full v
                 in
                   ignore (wf sl)
                   handle IO.Io _ => errPermission (plSt, "output", "stream", streamTerm (#id e), ctx)
                 end
             | NONE => errPermission (plSt, "output", "stream", streamTerm (#id e), ctx))
        | BkStringOut {buf, len, cursor} =>
            let
              val cur = !cursor
              val need = cur + n
              val arr0 = !buf
              val cap0 = Word8Array.length arr0
              val arr =
                if need <= cap0 then arr0
                else
                  let
                    fun nextCap c = if need <= c then c else nextCap (c * 2)
                    val nc = nextCap (if cap0 < 64 then 64 else cap0)
                    val a' = Word8Array.array (nc, 0w0)
                    val oldLen = !len
                    fun cp i =
                      if i >= oldLen then ()
                      else (Word8Array.update (a', i, Word8Array.sub (arr0, i)); cp (i + 1))
                  in
                    cp 0;
                    buf := a';
                    a'
                  end
              fun writeLoop i =
                if i >= n then ()
                else
                  (Word8Array.update (arr, cur + i, Word8.fromInt (Char.ord (String.sub (s, i))));
                   writeLoop (i + 1))
            in
              writeLoop 0;
              cursor := need;
              if need > !len then len := need else ()
            end
        | _ => errPermission (plSt, "output", "stream", streamTerm (#id e), ctx)
    end

  (* ---- Stream positioning & properties ---- *)

  fun getPosition (plSt : PlTerm.state, io : state, id : stream_id) : position =
    let
      val e = getEntry (plSt, io, id, "stream_property/2")
    in
      {byteOffset = !(#byteOffset e),
       charCount = !(#charCount e),
       lineCount = !(#lineCount e),
       linePos = !(#linePos e)}
    end

  fun setPosition (plSt : PlTerm.state, io : state, id : stream_id, pos : position) : unit =
    let
      val e = getEntry (plSt, io, id, "set_stream_position/2")
      val () =
        if not (#reposition e) then
          errPermission (plSt, "reposition", "stream", streamTerm id, "set_stream_position/2")
        else ()
      val target = #byteOffset pos
      val () =
        if target < 0 then
          errDomain (plSt, "stream_position", positionToTerm (plSt, pos), "set_stream_position/2")
        else ()
      val () =
        case #backend e of
          BkStringIn {data, cursor} =>
            let val clamped = if target > String.size data then String.size data else target in
              cursor := clamped
            end
        | BkStringOut {len, cursor, ...} =>
            let val clamped = if target > !len then !len else target in
              cursor := clamped
            end
        | BkFileIn {rd = BinPrimIO.RD {setPos, ...}, buf, bufPos} =>
            (case setPos of
               SOME sf =>
                 (sf (Position.fromInt target)
                  handle _ => errPermission (plSt, "reposition", "stream", streamTerm id, "set_stream_position/2");
                  buf := "";
                  bufPos := 0)
             | NONE => errPermission (plSt, "reposition", "stream", streamTerm id, "set_stream_position/2"))
        | BkFileOut {wr = BinPrimIO.WR {setPos, ...}} =>
            (case setPos of
               SOME sf =>
                 (sf (Position.fromInt target)
                  handle _ => errPermission (plSt, "reposition", "stream", streamTerm id, "set_stream_position/2"))
             | NONE => errPermission (plSt, "reposition", "stream", streamTerm id, "set_stream_position/2"))
        | _ => errPermission (plSt, "reposition", "stream", streamTerm id, "set_stream_position/2")
    in
      #peekBuf e := [];
      #eofState e := EofNot;
      #byteOffset e := target;
      #charCount e := #charCount pos;
      #lineCount e := #lineCount pos;
      #linePos e := #linePos pos
    end

  and positionToTerm (plSt : PlTerm.state, pos : position) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms plSt, "$stream_position")
      val fid = PlTerm.internFunctor (PlTerm.functors plSt, aid, 4)
    in
      PlTerm.Str (fid, Vector.fromList [
        PlTerm.Int (IntInf.fromInt (#charCount pos)),
        PlTerm.Int (IntInf.fromInt (#lineCount pos)),
        PlTerm.Int (IntInf.fromInt (#linePos pos)),
        PlTerm.Int (IntInf.fromInt (#byteOffset pos))
      ])
    end

  fun termToPosition (plSt : PlTerm.state, t : PlTerm.term, ctx : string) : position =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (plSt, ctx)
    | PlTerm.Str (fid, args) =>
        let
          val (aid, ar) = PlTerm.functorInfo (PlTerm.functors plSt, fid)
          val name = PlTerm.atomName (PlTerm.atoms plSt, aid)
        in
          if name = "$stream_position" andalso ar = 4 andalso Vector.length args = 4 then
            case (PlTerm.deref (Vector.sub (args, 0)),
                  PlTerm.deref (Vector.sub (args, 1)),
                  PlTerm.deref (Vector.sub (args, 2)),
                  PlTerm.deref (Vector.sub (args, 3))) of
              (PlTerm.Int cc, PlTerm.Int lc, PlTerm.Int lp, PlTerm.Int bo) =>
                {charCount = IntInf.toInt cc,
                 lineCount = IntInf.toInt lc,
                 linePos = IntInf.toInt lp,
                 byteOffset = IntInf.toInt bo}
            | _ => errDomain (plSt, "stream_position", t, ctx)
          else
            errDomain (plSt, "stream_position", t, ctx)
        end
    | other => errDomain (plSt, "stream_position", other, ctx)

  fun atEndOfStreamNonBlocking (e : stream_entry) : eof_state =
    if not (isInputMode (#mode e)) then EofNot
    else
      case !(#eofState e) of
        EofPast => EofPast
      | _ =>
          (case !(#peekBuf e) of
             _ :: _ => EofNot
           | [] =>
               (case #backend e of
                  BkStdIn =>
                    (case (TextIO.canInput (TextIO.stdIn, 1) handle IO.Io _ => NONE) of
                       SOME 0 => EofAt
                     | SOME _ => EofNot
                     | NONE => EofNot)
                | _ =>
                    (case ensurePeekBytes (e, 1) of
                       [] => EofAt
                     | _ => EofNot)))

  fun atEndOfStream (plSt : PlTerm.state, io : state, id : stream_id) : eof_state =
    let
      val e = getEntry (plSt, io, id, "at_end_of_stream/1")
    in
      atEndOfStreamNonBlocking e
    end

  fun streamProperties (plSt : PlTerm.state, io : state, id : stream_id) : stream_prop list =
    let
      val e = getEntry (plSt, io, id, "stream_property/2")
      val pos = getPosition (plSt, io, id)
      val eof = if isInputMode (#mode e) then atEndOfStreamNonBlocking e else EofNot
      val base =
        (case #fileName e of SOME f => [PropFileName f] | NONE => [])
        @ [PropMode (#mode e),
           if isInputMode (#mode e) then PropInput else PropOutput]
        @ List.map PropAlias (aliasesOf (io, id))
        @ [PropPosition pos,
           PropEndOfStream eof,
           PropEofAction (#eofAction e),
           PropReposition (#reposition e),
           PropType (#streamType e)]
    in
      base
    end

  (* ---- Byte and Unicode character I/O ---- *)

  fun checkInputStream (plSt : PlTerm.state, io : state, id : stream_id,
                        wantType : stream_type, ctx : string) : stream_entry =
    let
      val e = getEntry (plSt, io, id, ctx)
    in
      if not (isInputMode (#mode e)) then
        errPermission (plSt, "input", "stream", streamTerm id, ctx)
      else if #streamType e <> wantType then
        errPermission (plSt, "input",
          case wantType of TypeText => "binary_stream" | TypeBinary => "text_stream",
          streamTerm id, ctx)
      else e
    end

  fun checkOutputStream (plSt : PlTerm.state, io : state, id : stream_id,
                         wantType : stream_type, ctx : string) : stream_entry =
    let
      val e = getEntry (plSt, io, id, ctx)
    in
      if isInputMode (#mode e) then
        errPermission (plSt, "output", "stream", streamTerm id, ctx)
      else if #streamType e <> wantType then
        errPermission (plSt, "output",
          case wantType of TypeText => "binary_stream" | TypeBinary => "text_stream",
          streamTerm id, ctx)
      else e
    end

  fun checkPastEof (plSt : PlTerm.state, e : stream_entry, ctx : string) : bool =
    case !(#eofState e) of
      EofPast =>
        (case #eofAction e of
           EofError => errPermission (plSt, "input", "past_end_of_stream", streamTerm (#id e), ctx)
         | EofCode => true
         | EofReset => (#eofState e := EofNot; false))
    | _ => false

  fun getByte (plSt : PlTerm.state, io : state, id : stream_id) : int =
    let
      val e = checkInputStream (plSt, io, id, TypeBinary, "get_byte/2")
    in
      if checkPastEof (plSt, e, "get_byte/2") then ~1
      else
        case ensurePeekBytes (e, 1) of
          [] => (#eofState e := EofPast; ~1)
        | b :: _ =>
            (dropPeekBytes (e, 1);
             #byteOffset e := !(#byteOffset e) + 1;
             #charCount e := !(#charCount e) + 1;
             b)
    end

  fun peekByte (plSt : PlTerm.state, io : state, id : stream_id) : int =
    let
      val e = checkInputStream (plSt, io, id, TypeBinary, "peek_byte/2")
    in
      if checkPastEof (plSt, e, "peek_byte/2") then ~1
      else
        case ensurePeekBytes (e, 1) of
          [] => ~1
        | b :: _ => b
    end

  fun putByte (plSt : PlTerm.state, io : state, id : stream_id, b : int) : unit =
    let
      val e = checkOutputStream (plSt, io, id, TypeBinary, "put_byte/2")
    in
      if b < 0 orelse b > 255 then
        errType (plSt, "byte", PlTerm.Int (IntInf.fromInt b), "put_byte/2")
      else
        (writeRawBytes (plSt, e, String.str (Char.chr b), "put_byte/2");
         #byteOffset e := !(#byteOffset e) + 1;
         #charCount e := !(#charCount e) + 1)
    end

  fun utf8LeadLen (b0 : int) : int =
    if b0 < 0x80 then 1
    else if b0 >= 0xC2 andalso b0 <= 0xDF then 2
    else if b0 >= 0xE0 andalso b0 <= 0xEF then 3
    else if b0 >= 0xF0 andalso b0 <= 0xF4 then 4
    else ~1

  fun decodeNextUtf8 (plSt : PlTerm.state, e : stream_entry, consume : bool, ctx : string) : int =
    if checkPastEof (plSt, e, ctx) then ~1
    else
      case ensurePeekBytes (e, 1) of
        [] =>
          (if consume then #eofState e := EofPast else ();
           ~1)
      | b0 :: _ =>
          let
            val wantLen = utf8LeadLen b0
          in
            if wantLen < 0 then errRepresentation (plSt, "character", ctx)
            else if wantLen = 1 then
              (if consume then
                 (dropPeekBytes (e, 1);
                  #byteOffset e := !(#byteOffset e) + 1;
                  #charCount e := !(#charCount e) + 1;
                  if b0 = 10 then (#lineCount e := !(#lineCount e) + 1; #linePos e := 0)
                  else #linePos e := !(#linePos e) + 1)
               else ();
               b0)
            else
              let
                val bs = ensurePeekBytes (e, wantLen)
                fun take (0, _, acc) = List.rev acc
                  | take (_, [], acc) = List.rev acc
                  | take (k, x :: xs, acc) = take (k - 1, xs, Char.chr x :: acc)
                val chars = take (wantLen, bs, [])
                val s = String.implode chars
              in
                if List.length chars < wantLen then
                  errRepresentation (plSt, "character", ctx)
                else
                  case Utf8.decode (s, 0) of
                    SOME (cp, w) =>
                      (if consume then
                         (dropPeekBytes (e, w);
                          #byteOffset e := !(#byteOffset e) + w;
                          #charCount e := !(#charCount e) + 1;
                          if cp = 10 then (#lineCount e := !(#lineCount e) + 1; #linePos e := 0)
                          else #linePos e := !(#linePos e) + 1)
                       else ();
                       cp)
                  | NONE => errRepresentation (plSt, "character", ctx)
              end
          end

  fun getCode (plSt : PlTerm.state, io : state, id : stream_id) : int =
    let
      val e = checkInputStream (plSt, io, id, TypeText, "get_code/2")
    in
      decodeNextUtf8 (plSt, e, true, "get_code/2")
    end

  fun peekCode (plSt : PlTerm.state, io : state, id : stream_id) : int =
    let
      val e = checkInputStream (plSt, io, id, TypeText, "peek_code/2")
    in
      decodeNextUtf8 (plSt, e, false, "peek_code/2")
    end

  fun getChar (plSt : PlTerm.state, io : state, id : stream_id) : string =
    let
      val e = checkInputStream (plSt, io, id, TypeText, "get_char/2")
      val cp = decodeNextUtf8 (plSt, e, true, "get_char/2")
    in
      if cp < 0 then "end_of_file" else Utf8.encode cp
    end

  fun peekChar (plSt : PlTerm.state, io : state, id : stream_id) : string =
    let
      val e = checkInputStream (plSt, io, id, TypeText, "peek_char/2")
      val cp = decodeNextUtf8 (plSt, e, false, "peek_char/2")
    in
      if cp < 0 then "end_of_file" else Utf8.encode cp
    end

  fun putCode (plSt : PlTerm.state, io : state, id : stream_id, cp : int) : unit =
    let
      val e = checkOutputStream (plSt, io, id, TypeText, "put_code/2")
    in
      if not (Utf8.isScalar cp) then
        errRepresentation (plSt, "character_code", "put_code/2")
      else
        let
          val encoded = Utf8.encode cp
        in
          writeRawBytes (plSt, e, encoded, "put_code/2");
          #byteOffset e := !(#byteOffset e) + String.size encoded;
          #charCount e := !(#charCount e) + 1;
          if cp = 10 then (#lineCount e := !(#lineCount e) + 1; #linePos e := 0)
          else #linePos e := !(#linePos e) + 1
        end
    end

  fun putChar (plSt : PlTerm.state, io : state, id : stream_id, ch : string) : unit =
    let
      val e = checkOutputStream (plSt, io, id, TypeText, "put_char/2")
    in
      case Utf8.decode (ch, 0) of
        SOME (cp, w) =>
          if w = String.size ch then
            (writeRawBytes (plSt, e, ch, "put_char/2");
             #byteOffset e := !(#byteOffset e) + w;
             #charCount e := !(#charCount e) + 1;
             if cp = 10 then (#lineCount e := !(#lineCount e) + 1; #linePos e := 0)
             else #linePos e := !(#linePos e) + 1)
          else
            errType (plSt, "character", atomT (plSt, ch), "put_char/2")
      | NONE => errType (plSt, "character", atomT (plSt, ch), "put_char/2")
    end

  fun putString (plSt : PlTerm.state, io : state, id : stream_id, s : string) : unit =
    let
      val e = checkOutputStream (plSt, io, id, TypeText, "write_term/3")
      val n = String.size s
      fun countLoop i =
        if i >= n then ()
        else
          let
            val (cp, w) = Utf8.next (s, i)
          in
            #charCount e := !(#charCount e) + 1;
            if cp = 10 then (#lineCount e := !(#lineCount e) + 1; #linePos e := 0)
            else #linePos e := !(#linePos e) + 1;
            countLoop (i + w)
          end
    in
      writeRawBytes (plSt, e, s, "write_term/3");
      #byteOffset e := !(#byteOffset e) + n;
      countLoop 0
    end

  (* ---- PlAst <-> PlTerm conversion (with cycle safety) ---- *)

  fun sortDictPairs (pairs : (int * PlTerm.term) list) : (int * PlTerm.term) vector =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge ((k1, v1) :: xs, (k2, v2) :: ys) =
            if k1 <= k2 then (k1, v1) :: merge (xs, (k2, v2) :: ys)
            else (k2, v2) :: merge ((k1, v1) :: xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort xs =
            let
              fun split ([], a, b) = (a, b)
                | split (x :: rest, a, b) = split (rest, b, x :: a)
              val (l, r) = split (xs, [], [])
            in
              merge (msort l, msort r)
            end
    in
      Vector.fromList (msort pairs)
    end

  fun astToTerm (plSt : PlTerm.state, ast : PlAst.term) : read_result =
    let
      val named : (string * PlTerm.term * int ref) list ref = ref []
      val allVars : PlTerm.term list ref = ref []

      fun lookupNamed name =
        let
          fun go [] = NONE
            | go ((n, v, cnt) :: rest) =
                if n = name then SOME (v, cnt) else go rest
        in
          go (!named)
        end

      fun conv t =
        case t of
          PlAst.Anon _ =>
            let val v = PlTerm.freshVar plSt in
              allVars := v :: !allVars;
              v
            end
        | PlAst.Var (name, _) =>
            (case lookupNamed name of
               SOME (v, cnt) => (cnt := !cnt + 1; v)
             | NONE =>
                 let val v = PlTerm.freshVar plSt in
                   named := (name, v, ref 1) :: !named;
                   allVars := v :: !allVars;
                   v
                 end)
        | PlAst.Atom (name, _) =>
            PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms plSt, name))
        | PlAst.Int (z, _) => PlTerm.Int z
        | PlAst.Float (r, _) => PlTerm.Float r
        | PlAst.Rat ((p, q), _) =>
            let val r = Rational.make (p, q) in
              if Rational.isInt r then PlTerm.Int (Rational.num r)
              else PlTerm.Rat (Rational.num r, Rational.den r)
            end
        | PlAst.String (s, _) => PlTerm.String s
        | PlAst.Compound (".", [h, tl], _) =>
            PlTerm.List (conv h, conv tl)
        | PlAst.Compound (name, args, _) =>
            let
              val aid = PlTerm.internAtom (PlTerm.atoms plSt, name)
              val ar = List.length args
              val fid = PlTerm.internFunctor (PlTerm.functors plSt, aid, ar)
              val cargs = List.map conv args
            in
              PlTerm.mkStr (fid, Vector.fromList cargs)
            end
        | PlAst.Dict (tagAst, kvs, _) =>
            let
              val tagT = conv tagAst
              val pairs = List.map (fn (k, v) =>
                (PlTerm.internAtom (PlTerm.atoms plSt, k), conv v)) kvs
            in
              PlTerm.Dict (tagT, ref (sortDictPairs pairs))
            end

      val term = conv ast
      val namedInOrder = List.rev (!named)
      val varNames = List.map (fn (n, v, _) => (n, v)) namedInOrder
      val singletons =
        List.mapPartial (fn (n, v, cnt) =>
          if !cnt = 1 andalso String.size n > 0 andalso String.sub (n, 0) <> #"_" then
            SOME (n, v)
          else NONE) namedInOrder
    in
      {term = term,
       variables = List.rev (!allVars),
       variableNames = varNames,
       singletons = singletons}
    end

  fun numbervarName (z : IntInf.int) : string =
    let
      val z26 = IntInf.fromInt 26
      val (q, r) = IntInf.quotRem (z, z26)
      val letter = String.str (Char.chr (65 + IntInf.toInt r))
    in
      if q = IntInf.fromInt 0 then letter
      else letter ^ IntInf.toString q
    end

  fun derefLastVar (t : PlTerm.term) : PlTerm.term =
    case t of
      PlTerm.Var cell =>
        (case !cell of
           PlTerm.Bound (v as PlTerm.Var _) => derefLastVar v
         | _ => t)
    | _ => t

  fun termToAst (plSt : PlTerm.state, root : PlTerm.term, opts : write_opts) : PlAst.term =
    let
      val ns = PlSource.noSpan
      val saved : (PlTerm.binding ref * PlTerm.binding) list ref = ref []

      fun restoreAll [] = ()
        | restoreAll ((c, b) :: rest) = (c := b; restoreAll rest)

      (* Build cell -> user name map from variableNames option *)
      val nameMap : (PlTerm.binding ref * string) list =
        List.mapPartial (fn (nm, vt) =>
          case PlTerm.deref vt of
            PlTerm.Var cell => SOME (cell, nm)
          | _ => NONE) (#variableNames opts)

      fun lookupVarName cell =
        let
          fun go [] = NONE
            | go ((c, nm) :: rest) = if c = cell then SOME nm else go rest
        in
          go nameMap
        end

      fun depthExceeded d =
        case #maxDepth opts of
          NONE => false
        | SOME lim => d >= lim

      fun atomStr aid =
        PlTerm.atomName (PlTerm.atoms plSt, aid)
        handle Subscript => "<atom#" ^ Int.toString aid ^ ">"

      fun functorName fid =
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors plSt, fid)
        in atomStr aid end
        handle Subscript => "<functor#" ^ Int.toString fid ^ ">"

      fun checkNumbervar (name, args) =
        if #numbervars opts andalso name = "$VAR" then
          case args of
            [a] =>
              (case PlTerm.deref a of
                 PlTerm.Int z =>
                   if IntInf.>= (z, IntInf.fromInt 0) then
                     SOME (PlAst.Var (numbervarName z, ns))
                   else NONE
               | _ => NONE)
          | _ => NONE
        else NONE

      fun go (depth : int) (t : PlTerm.term) : PlAst.term =
        case derefLastVar t of
          PlTerm.Var cell =>
            (case !cell of
               PlTerm.Unbound (idx, ~1, _) =>
                 PlAst.Atom ("<cycle#" ^ Int.toString idx ^ ">", ns)
             | PlTerm.Unbound (vid, _, _) =>
                 (case lookupVarName cell of
                    SOME nm => PlAst.Var (nm, ns)
                  | NONE => PlAst.Var ("_" ^ Int.toString vid, ns))
             | old as PlTerm.Bound inner =>
                 let
                   val idx = List.length (!saved)
                   val () = saved := (cell, old) :: !saved
                   val () = cell := PlTerm.Unbound (idx, ~1, PlTerm.AttrNil)
                   val res = go depth inner
                 in
                   cell := old;
                   res
                 end)
        | PlTerm.Atom aid => PlAst.Atom (atomStr aid, ns)
        | PlTerm.Int z => PlAst.Int (z, ns)
        | PlTerm.Float r => PlAst.Float (r, ns)
        | PlTerm.Rat (p, q) => PlAst.Rat ((p, q), ns)
        | PlTerm.String s => PlAst.String (s, ns)
        | PlTerm.Blob (k, h) =>
            let
              val label =
                if k = PlTerm.blobStream then "<stream>(" ^ Int.toString h ^ ")"
                else "<blob:" ^ Int.toString k ^ ":" ^ Int.toString h ^ ">"
            in
              PlAst.Atom (label, ns)
            end
        | PlTerm.List (h, tl) =>
            if depthExceeded depth then PlAst.Atom ("...", ns)
            else PlAst.Compound (".", [go (depth + 1) h, go (depth + 1) tl], ns)
        | PlTerm.Str1 (fid, a1) =>
            let val nm = functorName fid in
              case checkNumbervar (nm, [a1]) of
                SOME v => v
              | NONE =>
                  if depthExceeded depth then PlAst.Atom ("...", ns)
                  else PlAst.Compound (nm, [go (depth + 1) a1], ns)
            end
        | PlTerm.Str2 (fid, a1, a2) =>
            if depthExceeded depth then PlAst.Atom ("...", ns)
            else PlAst.Compound (functorName fid, [go (depth + 1) a1, go (depth + 1) a2], ns)
        | PlTerm.Str3 (fid, a1, a2, a3) =>
            if depthExceeded depth then PlAst.Atom ("...", ns)
            else PlAst.Compound (functorName fid, [go (depth + 1) a1, go (depth + 1) a2, go (depth + 1) a3], ns)
        | PlTerm.Str (fid, args) =>
            let
              val nm = functorName fid
              val argList = Vector.foldr op :: [] args
            in
              case checkNumbervar (nm, argList) of
                SOME v => v
              | NONE =>
                  if depthExceeded depth then PlAst.Atom ("...", ns)
                  else PlAst.Compound (nm, List.map (go (depth + 1)) argList, ns)
            end
        | PlTerm.Dict (tag, kvsRef) =>
            if depthExceeded depth then PlAst.Atom ("...", ns)
            else
              let
                val tagAst = go (depth + 1) tag
                val rawPairs =
                  Vector.foldr (fn ((ka, v), acc) => (atomStr ka, go (depth + 1) v) :: acc) [] (!kvsRef)
                fun mergeStr ([], ys) = ys
                  | mergeStr (xs, []) = xs
                  | mergeStr ((p1 as (k1, _)) :: xs, (p2 as (k2, _)) :: ys) =
                      if String.compare (k1, k2) <> GREATER then p1 :: mergeStr (xs, p2 :: ys)
                      else p2 :: mergeStr (p1 :: xs, ys)
                fun sortStr [] = []
                  | sortStr [x] = [x]
                  | sortStr xs =
                      let
                        fun split ([], a, b) = (a, b)
                          | split (x :: rest, a, b) = split (rest, b, x :: a)
                        val (l, r) = split (xs, [], [])
                      in
                        mergeStr (sortStr l, sortStr r)
                      end
              in
                PlAst.Dict (tagAst, sortStr rawPairs, ns)
              end

      val res = (go 0 root) handle ex => (restoreAll (!saved); raise ex)
    in
      restoreAll (!saved);
      res
    end

  fun formatTerm (plSt : PlTerm.state, term : PlTerm.term, opts : write_opts) : string =
    let
      val ast = termToAst (plSt, term, opts)
      val printOpts : PlPrint.options = {
        quoted = #quoted opts,
        ignoreOps = #ignoreOps opts,
        numbervars = #numbervars opts,
        maxDepth = #maxDepth opts,
        opTable = #opTable opts
      }
    in
      PlPrint.showTerm printOpts ast
    end

  fun writeTerm (plSt : PlTerm.state, io : state, id : stream_id,
                 term : PlTerm.term, opts : write_opts) : unit =
    let
      val s = formatTerm (plSt, term, opts)
    in
      putString (plSt, io, id, s)
    end

  (* ---- Stream term-chunk reader for read_term/2,3 ---- *)

  fun isLayoutCp (cp : int) : bool =
    cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13 orelse cp = 11 orelse cp = 12
    orelse (cp >= 0 andalso cp < 32)

  fun isGraphicCp (cp : int) : bool =
    cp = 35 orelse cp = 36 orelse cp = 38 orelse cp = 42 orelse cp = 43
    orelse cp = 45 orelse cp = 46 orelse cp = 47 orelse cp = 58 orelse cp = 60
    orelse cp = 61 orelse cp = 62 orelse cp = 63 orelse cp = 64 orelse cp = 94
    orelse cp = 126 orelse cp = 92

  fun isIdentCont (cp : int) : bool =
    (cp >= 48 andalso cp <= 57) orelse (cp >= 65 andalso cp <= 90)
    orelse (cp >= 97 andalso cp <= 122) orelse cp = 95

  (* Reads one full-stop-terminated Prolog term from text input stream `e`
     returning `NONE` at EOF (only layout/comments remaining) or `SOME chunk`. *)
  fun readTermChunk (plSt : PlTerm.state, e : stream_entry,
                     lcfg : PlLexer.config, ctx : string) : string option =
    let
      fun conv cp =
        if #charConversion lcfg then PlLexer.lookupCharConv (#charConvTable lcfg, cp)
        else cp

      fun peek () = decodeNextUtf8 (plSt, e, false, ctx)
      fun next () = decodeNextUtf8 (plSt, e, true, ctx)

      fun pushCp (cp, acc) = Utf8.encode cp :: acc

      fun skipLineComment (acc, keep) =
        let val cp = next () in
          if cp < 0 then acc
          else if cp = 10 then (if keep then pushCp (cp, acc) else acc)
          else skipLineComment (if keep then pushCp (cp, acc) else acc, keep)
        end

      fun skipBlockComment (acc, keep) =
        let val cp = next () in
          if cp < 0 then errSyntax (plSt, "unterminated_comment", ctx)
          else if cp = 42 then (* '*' *)
            let val p = peek () in
              if p = 47 then (* '/' *)
                let val _ = next () in
                  if keep then pushCp (47, pushCp (42, acc)) else acc
                end
              else skipBlockComment (if keep then pushCp (42, acc) else acc, keep)
            end
          else skipBlockComment (if keep then pushCp (cp, acc) else acc, keep)
        end

      (* Find first non-layout/non-comment character, distinguishing EOF. *)
      fun findStart () =
        let val raw = peek () in
          if raw < 0 then (ignore (next ()); NONE)
          else
            let val cp = conv raw in
              if isLayoutCp cp then (ignore (next ()); findStart ())
              else if cp = 37 then
                (ignore (next ()); ignore (skipLineComment ([], false)); findStart ())
              else if cp = 47 then
                let
                  val _ = next ()
                  val raw2 = peek ()
                in
                  if raw2 >= 0 andalso conv raw2 = 42 then
                    (ignore (next ()); ignore (skipBlockComment ([], false)); findStart ())
                  else SOME [Utf8.encode raw]
                end
              else SOME []
            end
        end

      fun readQuoted (quoteCp : int, acc : string list) : string list =
        let val raw = next () in
          if raw < 0 then acc
          else if raw = 92 andalso #characterEscapes lcfg then (* '\\' *)
            let
              val acc1 = pushCp (raw, acc)
              val esc = next ()
            in
              if esc < 0 then acc1
              else readQuoted (quoteCp, pushCp (esc, acc1))
            end
          else if raw = quoteCp then
            let
              val acc1 = pushCp (raw, acc)
              val nxt = peek ()
            in
              if nxt = quoteCp then
                let val _ = next () in
                  readQuoted (quoteCp, pushCp (quoteCp, acc1))
                end
              else acc1
            end
          else readQuoted (quoteCp, pushCp (raw, acc))
        end

      fun readGraphic (firstRaw : int, firstConv : int, initCnt : int, acc : string list) : string list * bool =
        let
          fun loop (count, acc0) =
            let val raw = peek () in
              if raw < 0 then (count, acc0)
              else
                let val cp = conv raw in
                  if isGraphicCp cp then
                    (ignore (next ()); loop (count + 1, pushCp (raw, acc0)))
                  else (count, acc0)
                end
            end
          val (cnt, acc1) = loop (initCnt, pushCp (firstRaw, acc))
        in
          if cnt = 1 andalso firstConv = 46 then (* standalone '.' *)
            let val rawNxt = peek () in
              if rawNxt < 0 then (acc1, true)
              else
                let val nxtConv = conv rawNxt in
                  if isLayoutCp nxtConv then
                    (ignore (next ()); (acc1, true))
                  else if nxtConv = 37 then
                    (acc1, true)
                  else
                    (acc1, false)
                end
            end
          else (acc1, false)
        end

      (* Read body after start; prevZero tracks 0'c character-code literals. *)
      fun readBody (acc : string list, prevZero : bool, prevGraphic : bool) : string =
        let val raw = next () in
          if raw < 0 then String.concat (List.rev acc)
          else
            let val cp = conv raw in
              if prevZero andalso raw = 39 then (* 0'c char-code literal *)
                let
                  val acc1 = pushCp (raw, acc)
                  val c1 = next ()
                in
                  if c1 < 0 then String.concat (List.rev acc1)
                  else if c1 = 92 andalso #characterEscapes lcfg then
                    let
                      val acc2 = pushCp (c1, acc1)
                      val c2 = next ()
                    in
                      if c2 < 0 then String.concat (List.rev acc2)
                      else if c2 = 120 orelse (c2 >= 48 andalso c2 <= 55) then
                        (* \xHEX\ or \OCT\ — consume until closing '\' *)
                        let
                          fun readUntilBackslash a =
                            let val ch = next () in
                              if ch < 0 then a
                              else if ch = 92 then pushCp (ch, a)
                              else readUntilBackslash (pushCp (ch, a))
                            end
                        in
                          readBody (readUntilBackslash (pushCp (c2, acc2)), false, false)
                        end
                      else readBody (pushCp (c2, acc2), false, false)
                    end
                  else if c1 = 39 then
                    (* 0'' — ISO doubled quote char code *)
                    let
                      val acc2 = pushCp (c1, acc1)
                      val p = peek ()
                    in
                      if p = 39 then (ignore (next ()); readBody (pushCp (39, acc2), false, false))
                      else readBody (acc2, false, false)
                    end
                  else readBody (pushCp (c1, acc1), false, false)
                end
              else if cp = 39 orelse cp = 34 orelse cp = 96 then (* single, double, or back quote *)
                let val acc1 = readQuoted (raw, pushCp (raw, acc)) in
                  readBody (acc1, false, false)
                end
              else if cp = 37 then (* '%' line comment *)
                let val acc1 = skipLineComment (pushCp (raw, acc), true) in
                  readBody (acc1, false, false)
                end
              else if cp = 47 andalso not prevGraphic then (* possible '/*' block comment *)
                let val p = peek () in
                  if p >= 0 andalso conv p = 42 then
                    let
                      val _ = next ()
                      val acc1 = skipBlockComment (pushCp (42, pushCp (raw, acc)), true)
                    in
                      readBody (acc1, false, false)
                    end
                  else
                    let val (acc1, done) = readGraphic (raw, cp, 1, acc) in
                      if done then String.concat (List.rev acc1)
                      else readBody (acc1, false, false)
                    end
                end
              else if isGraphicCp cp then
                let
                  val initCnt = if prevGraphic then 2 else 1
                  val (acc1, done) = readGraphic (raw, cp, initCnt, acc)
                in
                  if done then String.concat (List.rev acc1)
                  else readBody (acc1, false, false)
                end
              else if cp = 48 then (* '0', check if standalone digit '0' for 0'c *)
                let
                  val isStandaloneZero =
                    case acc of
                      [] => true
                    | prev :: _ =>
                        if String.size prev = 1 then
                          not (isIdentCont (Char.ord (String.sub (prev, 0))))
                        else true
                in
                  readBody (pushCp (raw, acc), isStandaloneZero, false)
                end
              else
                readBody (pushCp (raw, acc), false, false)
            end
        end
    in
      case findStart () of
        NONE => NONE
      | SOME [slash] => SOME (readBody ([slash], false, true))
      | SOME initAcc => SOME (readBody (initAcc, false, false))
    end

  fun readTerm (plSt : PlTerm.state, io : state, id : stream_id,
                pState : PlParser.state) : read_result =
    let
      val e = checkInputStream (plSt, io, id, TypeText, "read_term/3")
      val sName = case #fileName e of SOME f => f | NONE => "<stream>"
    in
      case readTermChunk (plSt, e, #lexer pState, "read_term/3") of
        NONE =>
          {term = atomT (plSt, "end_of_file"),
           variables = [],
           variableNames = [],
           singletons = []}
      | SOME chunk =>
          let
            val ast =
              PlParser.parseTerm (pState, sName, chunk)
              handle PlSource.SyntaxError {kind, ...} =>
                errSyntax (plSt, kind, "read_term/3")
          in
            astToTerm (plSt, ast)
          end
    end
end
