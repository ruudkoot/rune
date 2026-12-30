(* Bounded-memory YAML 1.2.2 / 1.1 streaming reader, pure incremental push
   decoder, streaming writer, and test.event codec (docs/plans/lib/yaml.md, M3). *)

(* Implements: YAML_STREAM *)
structure YamlStream :> YAML_STREAM =
struct
  type version = YamlParser.version
  type tag_directive = YamlParser.tag_directive

  datatype event = datatype YamlParser.event

  type reader = {
    parser : YamlParser.parser,
    eof : bool ref
  }

  fun fromString (cfg : YamlConfig.config) (s : string) : reader =
    let
      val () = YamlInput.checkStringConfig (cfg, s)
      val enc = case YamlConfig.encodingOf cfg of SOME e => e | NONE => Encoding.Utf8
      (* Strip leading UTF-8 BOM if present at byte 0 *)
      val text =
        if String.size s >= 3
           andalso Char.ord (String.sub (s, 0)) = 0xEF
           andalso Char.ord (String.sub (s, 1)) = 0xBB
           andalso Char.ord (String.sub (s, 2)) = 0xBF then
          String.extract (s, 3, NONE)
        else s
      val sc = YamlScanner.newFromString (cfg, enc, text)
    in
      {parser = YamlParser.new (cfg, sc), eof = ref false}
    end

  fun fromSubstring (cfg : YamlConfig.config) (ss : Substring.substring) : reader =
    fromString cfg (Substring.string ss)

  fun fromChunks (cfg : YamlConfig.config) (refillBytes : unit -> Word8VectorSlice.slice option) : reader =
    let
      val decRef = ref (YamlInput.newDecoder cfg)
      val doneRef = ref false
      val encRef = ref Encoding.Utf8
      val initBuf = CharBuf.new 64

      (* Pull enough initial chunks to resolve encoding via BOM / section 5.2 *)
      fun prime () =
        case refillBytes () of
          NONE =>
            let val (txt, sch) = YamlInput.finishBytes (!decRef) in
              encRef := sch;
              doneRef := true;
              CharBuf.pushString (initBuf, txt)
            end
        | SOME slice =>
            let val (txt, schOpt, dec') = YamlInput.feedBytes (!decRef, slice) in
              decRef := dec';
              CharBuf.pushString (initBuf, txt);
              case schOpt of
                SOME sch => encRef := sch
              | NONE => prime ()
            end
      val () = prime ()

      fun refillText () : string option =
        if !doneRef then NONE
        else
          case refillBytes () of
            NONE =>
              let val (txt, _) = YamlInput.finishBytes (!decRef) in
                doneRef := true;
                if String.size txt = 0 then NONE else SOME txt
              end
          | SOME slice =>
              let val (txt, _, dec') = YamlInput.feedBytes (!decRef, slice) in
                decRef := dec';
                if String.size txt = 0 then refillText () else SOME txt
              end

      val sc =
        if !doneRef then
          YamlScanner.newFromString (cfg, !encRef, CharBuf.toString initBuf)
        else
          YamlScanner.newPull (cfg, !encRef, CharBuf.toString initBuf, refillText)
    in
      {parser = YamlParser.new (cfg, sc), eof = ref false}
    end

  fun fromBytes (cfg : YamlConfig.config) (bytes : Word8Vector.vector) : reader =
    let
      val sent = ref false
    in
      fromChunks cfg (fn () =>
        if !sent then NONE
        else (sent := true; SOME (Word8VectorSlice.full bytes)))
    end

  fun fromBinStream (cfg : YamlConfig.config) (ins : BinIO.instream) : reader =
    let
      val maxB = Option.map IntInf.fromInt (#maxInputBytes (YamlConfig.limitsOf cfg))
      val pb = PullBuf.fromInstream {instream = ins, chunkSize = 16384, maxBytes = maxB}
    in
      fromChunks cfg (fn () =>
        let
          val v =
            PullBuf.takeUpTo (pb, 16384)
            handle PullBuf.StreamLimitExceeded {limit} =>
              raise YamlPos.YamlError {
                category = YamlPos.Limit,
                code = "L001",
                message = "input exceeds maxInputBytes limit (" ^ IntInf.toString limit ^ ")",
                span = {source = YamlConfig.sourceNameOf cfg, startPos = YamlPos.start, endPos = YamlPos.start},
                context = NONE
              }
        in
          if Word8Vector.length v = 0 then NONE else SOME (Word8VectorSlice.full v)
        end)
    end

  fun fromTextStream (cfg : YamlConfig.config) (ins : TextIO.instream) : reader =
    fromChunks cfg (fn () =>
      let val s = TextIO.inputN (ins, 16384) in
        if String.size s = 0 then NONE else SOME (Word8VectorSlice.full (Byte.stringToBytes s))
      end)

  fun next (r : reader) : (event * YamlPos.span) option =
    if !(#eof r) then NONE
    else
      case YamlParser.step (#parser r) of
        NONE => (#eof r := true; NONE)
      | SOME ev => SOME ev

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
        | SOME (ev, sp) => (f (ev, sp); loop ())
    in
      loop ()
    end

  fun toList r =
    List.rev (fold (fn (ev, sp, acc) => (ev, sp) :: acc) [] r)

  (* ---- Pure incremental push decoder ---- *)

  datatype push_phase =
      PushSniffing of YamlInput.decoder
    | PushActive of {
        input : YamlInput.decoder,
        scanState : YamlScanner.state,
        parseState : YamlParser.state
      }

  type push_decoder = {
    cfg : YamlConfig.config,
    phase : push_phase
  }

  fun pushDecoder (cfg : YamlConfig.config) : push_decoder =
    {cfg = cfg, phase = PushSniffing (YamlInput.newDecoder cfg)}

  fun drainPush (scanSt0 : YamlScanner.state, parseSt0 : YamlParser.state)
      : (event * YamlPos.span) list * YamlScanner.state * YamlParser.state =
    let
      val sc = {st = ref scanSt0, refill = NONE}
      val p = {scanner = sc, pst = ref parseSt0}
      fun loop acc =
        let
          val savedScan = YamlScanner.getState sc
          val savedParse = YamlParser.getState p
        in
          case (SOME (YamlParser.step p) handle YamlScanner.NeedMoreInput => NONE) of
            NONE => (List.rev acc, savedScan, savedParse)
          | SOME NONE => (List.rev acc, YamlScanner.getState sc, YamlParser.getState p)
          | SOME (SOME ev) => loop (ev :: acc)
        end
    in
      loop []
    end

  fun feed (dec : push_decoder, slice : Word8VectorSlice.slice)
      : (event * YamlPos.span) list * push_decoder =
    case #phase dec of
      PushSniffing inp0 =>
        let val (txt, schOpt, inp1) = YamlInput.feedBytes (inp0, slice) in
          case schOpt of
            NONE => ([], {cfg = #cfg dec, phase = PushSniffing inp1})
          | SOME enc =>
              let
                val scanSt0 = YamlScanner.initState (#cfg dec, enc, txt, false)
                val parseSt0 = YamlParser.initState (#cfg dec)
                val (evs, scanSt1, parseSt1) = drainPush (scanSt0, parseSt0)
              in
                (evs, {cfg = #cfg dec, phase = PushActive {input = inp1, scanState = scanSt1, parseState = parseSt1}})
              end
        end
    | PushActive {input = inp0, scanState = sc0, parseState = ps0} =>
        let
          val (txt, _, inp1) = YamlInput.feedBytes (inp0, slice)
          val sc1 = YamlScanner.appendChunk (sc0, txt, false)
          val (evs, sc2, ps2) = drainPush (sc1, ps0)
        in
          (evs, {cfg = #cfg dec, phase = PushActive {input = inp1, scanState = sc2, parseState = ps2}})
        end

  fun finishPush (dec : push_decoder) : (event * YamlPos.span) list =
    case #phase dec of
      PushSniffing inp0 =>
        let
          val (txt, enc) = YamlInput.finishBytes inp0
          val scanSt0 = YamlScanner.initState (#cfg dec, enc, txt, true)
          val parseSt0 = YamlParser.initState (#cfg dec)
          val (evs, _, _) = drainPush (scanSt0, parseSt0)
        in
          evs
        end
    | PushActive {input = inp0, scanState = sc0, parseState = ps0} =>
        let
          val (txt, _) = YamlInput.finishBytes inp0
          val sc1 = YamlScanner.appendChunk (sc0, txt, true)
          val (evs, _, _) = drainPush (sc1, ps0)
        in
          evs
        end

  (* ---- Streaming writer ---- *)

  type writer = YamlEmitter.writer

  fun writerToSink opts sink = YamlEmitter.newWriter (opts, sink)

  fun writerToTextStream opts outs =
    YamlEmitter.newWriter (opts, fn s => TextIO.output (outs, s))

  fun writerToBinStream opts outs =
    let
      val enc = #encoding opts
      (* Emit BOM at most once for unspecified-endian UTF-16/UTF-32 streams so
         chunked streaming writes never inject mid-stream BOMs. *)
      val (chunkEnc, pendingBom) =
        case enc of
          Encoding.Utf16 => (Encoding.Utf16BE, ref (SOME Encoding.BomUtf16BE))
        | Encoding.Utf32 => (Encoding.Utf32BE, ref (SOME Encoding.BomUtf32BE))
        | _ => (enc, ref NONE)
    in
      YamlEmitter.newWriter (opts, fn s =>
        (case !pendingBom of
           SOME b => (pendingBom := NONE; BinIO.output (outs, Encoding.bomBytes b))
         | NONE => ();
         BinIO.output (outs, Encoding.encodeString (chunkEnc, s))))
    end

  val writeEvent = YamlEmitter.writeEvent
  val finishWriter = YamlEmitter.finishWriter

  (* ---- Official yaml-test-suite `.event` format codec ---- *)

  val toTestEvents = YamlParser.toTestEvents
  val parseTestEvents = YamlParser.parseTestEvents
end
