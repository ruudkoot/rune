(* Bounded-memory TOML 1.1.0 / 1.0.0 streaming event parser, push decoder,
   and streaming event writer (docs/plans/lib/toml.md, M3). *)

(* Implements: TOML_STREAM *)
structure TomlStream :> TOML_STREAM =
struct
  datatype string_style = datatype TomlLexer.string_style
  datatype int_radix = datatype TomlLexer.int_radix
  datatype key_style = datatype TomlLexer.key_style
  type key_part = TomlLexer.key_part
  datatype event = datatype TomlLexer.event

  type reader = TomlParser.reader
  type push_decoder = TomlParser.push_decoder
  type writer = TomlEmitter.writer

  fun fromString cfg s =
    TomlParser.makeReader (TomlLexer.fromString cfg s)

  fun fromSubstring cfg ss =
    fromString cfg (Substring.string ss)

  fun fromBytes cfg bytes =
    fromString cfg (Byte.bytesToString bytes)

  fun fromChunks cfg refill =
    TomlParser.makeReader
      (TomlLexer.fromPull cfg (fn () =>
        case refill () of
          NONE => NONE
        | SOME sl => SOME (Byte.unpackStringVec sl)))

  fun fromBinStream cfg ins =
    let
      val maxB = Option.map IntInf.fromInt (#maxInputBytes (TomlConfig.limitsOf cfg))
      val pb = PullBuf.fromInstream {instream = ins, chunkSize = 16384, maxBytes = maxB}
    in
      TomlParser.makeReader
        (TomlLexer.fromPull cfg (fn () =>
          let
            val v =
              PullBuf.takeUpTo (pb, 16384)
              handle PullBuf.StreamLimitExceeded {limit} =>
                raise TomlPos.TomlError {
                  category = TomlPos.Limit,
                  code = "L001",
                  message = "input exceeds maxInputBytes limit (" ^ IntInf.toString limit ^ ")",
                  span = {source = TomlConfig.sourceNameOf cfg, startPos = TomlPos.start, endPos = TomlPos.start},
                  context = NONE
                }
          in
            if Word8Vector.length v = 0 then NONE else SOME (Byte.bytesToString v)
          end))
    end

  fun fromTextStream cfg ins =
    TomlParser.makeReader
      (TomlLexer.fromPull cfg (fn () =>
        let
          val s = TextIO.inputN (ins, 16384)
        in
          if String.size s = 0 then NONE else SOME s
        end))

  val next = TomlParser.next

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

  val pushDecoder = TomlParser.pushDecoder
  val feed = TomlParser.feed
  val finishPush = TomlParser.finishPush

  val writerToSink = TomlEmitter.makeWriter

  fun writerToTextStream opts outs =
    TomlEmitter.makeWriter opts (fn s => TextIO.output (outs, s))

  fun writerToBinStream opts outs =
    TomlEmitter.makeWriter opts (fn s => BinIO.output (outs, Byte.stringToBytes s))

  val writeEvent = TomlEmitter.writeEvent
  val finishWriter = TomlEmitter.finishWriter
end
