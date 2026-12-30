(* Bounded-memory RFC 8259 / JSONC / JSON5 streaming parser, NDJSON and
   RFC 7464 reader, pure incremental push decoder, and streaming writer. *)

(* Implements: JSON_STREAM *)
structure JsonStream :> JSON_STREAM =
struct
  datatype comment_kind = LineComment | BlockComment

  datatype stream_mode = SingleValue | Ndjson | Rfc7464Seq

  datatype event =
      NullVal
    | BoolVal of bool
    | NumberVal of string
    | StringVal of string
    | ArrayStart
    | ArrayEnd
    | ObjectStart
    | ObjectKey of string
    | ObjectEnd
    | Comment of {kind : comment_kind, text : string}

  (* ---- Explicit O(depth) container stack parser ---- *)

  datatype expect =
      RootStart
    | RootDone
    | RsExpectStart
    | ArrFirst
    | ArrAfterVal
    | ArrAfterComma
    | ObjFirstKey
    | ObjAfterKey
    | ObjExpectVal
    | ObjAfterVal
    | ObjAfterComma

  datatype frame =
      FArr of int   (* item count so far *)
    | FObj of int   (* member count so far *)

  datatype push_decoder = PDec of {
    cfg : JsonConfig.config,
    mode : stream_mode,
    lex : JsonLexer.state,
    expect : expect,
    stack : frame list,
    depth : int,
    finished : bool
  }

  fun fail (cat, code, msg, sp) =
    raise JsonPos.JsonError {
      category = cat,
      code = code,
      message = msg,
      span = sp,
      context = NONE
    }

  fun pushDecoderMode (mode : stream_mode) (cfg : JsonConfig.config) : push_decoder =
    PDec {
      cfg = cfg,
      mode = mode,
      lex = JsonLexer.init (cfg, mode = Rfc7464Seq),
      expect = case mode of Rfc7464Seq => RsExpectStart | _ => RootStart,
      stack = [],
      depth = 0,
      finished = false
    }

  fun pushDecoder cfg = pushDecoderMode SingleValue cfg

  fun mapCommentKind JsonLexer.LineComment = LineComment
    | mapCommentKind JsonLexer.BlockComment = BlockComment

  fun allowTrailingComma cfg =
    case JsonConfig.dialectOf cfg of
      JsonConfig.Rfc8259 => false
    | JsonConfig.Jsonc => true
    | JsonConfig.Json5 => true

  fun checkDepth (cfg, newDepth, sp) =
    case #maxDepth (JsonConfig.limitsOf cfg) of
      SOME lim =>
        if newDepth > lim then
          fail (JsonPos.Limit, "E_MAX_DEPTH",
                "nesting depth exceeds maxDepth limit (" ^ Int.toString lim ^ ")", sp)
        else ()
    | NONE => ()

  fun checkArrayItems (cfg, count, sp) =
    case #maxArrayItems (JsonConfig.limitsOf cfg) of
      SOME lim =>
        if count > lim then
          fail (JsonPos.Limit, "E_MAX_ARRAY_ITEMS",
                "array exceeds maxArrayItems limit (" ^ Int.toString lim ^ ")", sp)
        else ()
    | NONE => ()

  fun checkObjectMembers (cfg, count, sp) =
    case #maxObjectMembers (JsonConfig.limitsOf cfg) of
      SOME lim =>
        if count > lim then
          fail (JsonPos.Limit, "E_MAX_OBJECT_MEMBERS",
                "object exceeds maxObjectMembers limit (" ^ Int.toString lim ^ ")", sp)
        else ()
    | NONE => ()

  fun afterValue (mode, stack) =
    case stack of
      [] =>
        (case mode of
           SingleValue => RootDone
         | Ndjson => RootStart
         | Rfc7464Seq => RsExpectStart)
    | FArr _ :: _ => ArrAfterVal
    | FObj _ :: _ => ObjAfterVal

  fun bumpArrayCount (cfg, FArr c :: rest, sp) =
        let val c' = c + 1
            val () = checkArrayItems (cfg, c', sp)
        in FArr c' :: rest end
    | bumpArrayCount (_, stack, _) = stack

  datatype one_step =
      Emit of event * JsonPos.span * push_decoder
    | Skip of push_decoder
    | Wait of push_decoder
    | Done of push_decoder

  fun stepOnce (dec as PDec st) : one_step =
    if #finished st then Done dec
    else
      case JsonLexer.nextToken (#lex st) of
        JsonLexer.NeedMore lex' =>
          Wait (PDec {cfg = #cfg st, mode = #mode st, lex = lex',
                      expect = #expect st, stack = #stack st,
                      depth = #depth st, finished = false})
      | JsonLexer.Tok (tok, sp, lex') =>
          let
            val cfg = #cfg st
            val mode = #mode st
            val stack = #stack st
            val depth = #depth st
            val expect = #expect st
            fun mk (exp', stk', dep', fin') =
              PDec {cfg = cfg, mode = mode, lex = lex', expect = exp',
                    stack = stk', depth = dep', finished = fin'}
            fun startValue () =
              let val stk1 = case expect of
                               ArrFirst => bumpArrayCount (cfg, stack, sp)
                             | ArrAfterComma => bumpArrayCount (cfg, stack, sp)
                             | _ => stack
              in
                case tok of
                  JsonLexer.TNull => Emit (NullVal, sp, mk (afterValue (mode, stk1), stk1, depth, false))
                | JsonLexer.TBool b => Emit (BoolVal b, sp, mk (afterValue (mode, stk1), stk1, depth, false))
                | JsonLexer.TNumber s => Emit (NumberVal s, sp, mk (afterValue (mode, stk1), stk1, depth, false))
                | JsonLexer.TString s => Emit (StringVal s, sp, mk (afterValue (mode, stk1), stk1, depth, false))
                | JsonLexer.TLBracket =>
                    let val d' = depth + 1
                        val () = checkDepth (cfg, d', sp)
                    in Emit (ArrayStart, sp, mk (ArrFirst, FArr 0 :: stk1, d', false)) end
                | JsonLexer.TLBrace =>
                    let val d' = depth + 1
                        val () = checkDepth (cfg, d', sp)
                    in Emit (ObjectStart, sp, mk (ObjFirstKey, FObj 0 :: stk1, d', false)) end
                | JsonLexer.TEof =>
                    fail (JsonPos.Syntax, "E_EOF", "unexpected end of input while expecting a value", sp)
                | _ =>
                    fail (JsonPos.Syntax, "E_VALUE", "expected a JSON value", sp)
              end
          in
            case tok of
              JsonLexer.TComment (ck, txt) =>
                if JsonConfig.reportCommentsOf cfg then
                  Emit (Comment {kind = mapCommentKind ck, text = txt}, sp, mk (expect, stack, depth, false))
                else
                  Skip (mk (expect, stack, depth, false))
            | _ =>
                (case expect of
                   RsExpectStart =>
                     (case tok of
                        JsonLexer.TRs => Skip (mk (RootStart, [], 0, false))
                      | JsonLexer.TEof => Done (mk (RootDone, [], 0, true))
                      | _ => fail (JsonPos.Syntax, "E_RS",
                                   "expected RFC 7464 record separator (0x1E)", sp))
                 | RootStart =>
                     (case tok of
                        JsonLexer.TEof =>
                          (case mode of
                             SingleValue =>
                               fail (JsonPos.Syntax, "E_EMPTY", "empty JSON input", sp)
                           | Ndjson => Done (mk (RootDone, [], 0, true))
                           | Rfc7464Seq =>
                               fail (JsonPos.Syntax, "E_EMPTY_RECORD",
                                     "empty RFC 7464 record after 0x1E", sp))
                      | JsonLexer.TRs =>
                          (* Consecutive 0x1E in RFC 7464: treat empty record as syntax error *)
                          fail (JsonPos.Syntax, "E_EMPTY_RECORD",
                                "empty RFC 7464 record between record separators", sp)
                      | _ => startValue ())
                 | RootDone =>
                     (case tok of
                        JsonLexer.TEof => Done (mk (RootDone, [], 0, true))
                      | _ => fail (JsonPos.Syntax, "E_TRAILING", "unexpected trailing token after root value", sp))
                 | ArrFirst =>
                     (case tok of
                        JsonLexer.TRBracket =>
                          (case stack of
                             FArr _ :: rest =>
                               Emit (ArrayEnd, sp, mk (afterValue (mode, rest), rest, depth - 1, false))
                           | _ => fail (JsonPos.Syntax, "E_RBRACKET", "unexpected ']'", sp))
                      | _ => startValue ())
                 | ArrAfterVal =>
                     (case tok of
                        JsonLexer.TComma => Skip (mk (ArrAfterComma, stack, depth, false))
                      | JsonLexer.TRBracket =>
                          (case stack of
                             FArr _ :: rest =>
                               Emit (ArrayEnd, sp, mk (afterValue (mode, rest), rest, depth - 1, false))
                           | _ => fail (JsonPos.Syntax, "E_RBRACKET", "unexpected ']'", sp))
                      | _ => fail (JsonPos.Syntax, "E_ARRAY_SEP", "expected ',' or ']' in array", sp))
                 | ArrAfterComma =>
                     (case tok of
                        JsonLexer.TRBracket =>
                          if allowTrailingComma cfg then
                            (case stack of
                               FArr _ :: rest =>
                                 Emit (ArrayEnd, sp, mk (afterValue (mode, rest), rest, depth - 1, false))
                             | _ => fail (JsonPos.Syntax, "E_RBRACKET", "unexpected ']'", sp))
                          else
                            fail (JsonPos.Syntax, "E_TRAILING_COMMA",
                                  "trailing comma in array is not allowed in strict RFC 8259 JSON", sp)
                      | _ => startValue ())
                 | ObjFirstKey =>
                     (case tok of
                        JsonLexer.TRBrace =>
                          (case stack of
                             FObj _ :: rest =>
                               Emit (ObjectEnd, sp, mk (afterValue (mode, rest), rest, depth - 1, false))
                           | _ => fail (JsonPos.Syntax, "E_RBRACE", "unexpected '}'", sp))
                      | JsonLexer.TString k =>
                          (case stack of
                             FObj c :: rest =>
                               let val c' = c + 1
                                   val () = checkObjectMembers (cfg, c', sp)
                               in Emit (ObjectKey k, sp, mk (ObjAfterKey, FObj c' :: rest, depth, false)) end
                           | _ => fail (JsonPos.Syntax, "E_KEY", "unexpected object key", sp))
                      | JsonLexer.TIdent k =>
                          (case stack of
                             FObj c :: rest =>
                               let val c' = c + 1
                                   val () = checkObjectMembers (cfg, c', sp)
                               in Emit (ObjectKey k, sp, mk (ObjAfterKey, FObj c' :: rest, depth, false)) end
                           | _ => fail (JsonPos.Syntax, "E_KEY", "unexpected object key", sp))
                      | JsonLexer.TBool b =>
                          if JsonConfig.dialectOf cfg = JsonConfig.Json5 then
                            let val k = if b then "true" else "false"
                            in
                              case stack of
                                FObj c :: rest =>
                                  let val c' = c + 1
                                      val () = checkObjectMembers (cfg, c', sp)
                                  in Emit (ObjectKey k, sp, mk (ObjAfterKey, FObj c' :: rest, depth, false)) end
                              | _ => fail (JsonPos.Syntax, "E_KEY", "unexpected object key", sp)
                            end
                          else fail (JsonPos.Syntax, "E_KEY", "expected object property name string or '}'", sp)
                      | JsonLexer.TNull =>
                          if JsonConfig.dialectOf cfg = JsonConfig.Json5 then
                            (case stack of
                               FObj c :: rest =>
                                 let val c' = c + 1
                                     val () = checkObjectMembers (cfg, c', sp)
                                 in Emit (ObjectKey "null", sp, mk (ObjAfterKey, FObj c' :: rest, depth, false)) end
                             | _ => fail (JsonPos.Syntax, "E_KEY", "unexpected object key", sp))
                          else fail (JsonPos.Syntax, "E_KEY", "expected object property name string or '}'", sp)
                      | JsonLexer.TNumber s =>
                          if JsonConfig.dialectOf cfg = JsonConfig.Json5 andalso (s = "Infinity" orelse s = "NaN") then
                            (case stack of
                               FObj c :: rest =>
                                 let val c' = c + 1
                                     val () = checkObjectMembers (cfg, c', sp)
                                 in Emit (ObjectKey s, sp, mk (ObjAfterKey, FObj c' :: rest, depth, false)) end
                             | _ => fail (JsonPos.Syntax, "E_KEY", "unexpected object key", sp))
                          else fail (JsonPos.Syntax, "E_KEY", "expected object property name string or '}'", sp)
                      | _ => fail (JsonPos.Syntax, "E_KEY", "expected object property name string or '}'", sp))
                 | ObjAfterKey =>
                     (case tok of
                        JsonLexer.TColon => Skip (mk (ObjExpectVal, stack, depth, false))
                      | _ => fail (JsonPos.Syntax, "E_COLON", "expected ':' after object key", sp))
                 | ObjExpectVal => startValue ()
                 | ObjAfterVal =>
                     (case tok of
                        JsonLexer.TComma => Skip (mk (ObjAfterComma, stack, depth, false))
                      | JsonLexer.TRBrace =>
                          (case stack of
                             FObj _ :: rest =>
                               Emit (ObjectEnd, sp, mk (afterValue (mode, rest), rest, depth - 1, false))
                           | _ => fail (JsonPos.Syntax, "E_RBRACE", "unexpected '}'", sp))
                      | _ => fail (JsonPos.Syntax, "E_OBJECT_SEP", "expected ',' or '}' in object", sp))
                 | ObjAfterComma =>
                     (case tok of
                        JsonLexer.TRBrace =>
                          if allowTrailingComma cfg then
                            (case stack of
                               FObj _ :: rest =>
                                 Emit (ObjectEnd, sp, mk (afterValue (mode, rest), rest, depth - 1, false))
                             | _ => fail (JsonPos.Syntax, "E_RBRACE", "unexpected '}'", sp))
                          else
                            fail (JsonPos.Syntax, "E_TRAILING_COMMA",
                                  "trailing comma in object is not allowed in strict RFC 8259 JSON", sp)
                      | JsonLexer.TString k =>
                          (case stack of
                             FObj c :: rest =>
                               let val c' = c + 1
                                   val () = checkObjectMembers (cfg, c', sp)
                               in Emit (ObjectKey k, sp, mk (ObjAfterKey, FObj c' :: rest, depth, false)) end
                           | _ => fail (JsonPos.Syntax, "E_KEY", "unexpected object key", sp))
                      | JsonLexer.TIdent k =>
                          (case stack of
                             FObj c :: rest =>
                               let val c' = c + 1
                                   val () = checkObjectMembers (cfg, c', sp)
                               in Emit (ObjectKey k, sp, mk (ObjAfterKey, FObj c' :: rest, depth, false)) end
                           | _ => fail (JsonPos.Syntax, "E_KEY", "unexpected object key", sp))
                      | JsonLexer.TBool b =>
                          if JsonConfig.dialectOf cfg = JsonConfig.Json5 then
                            let val k = if b then "true" else "false"
                            in
                              case stack of
                                FObj c :: rest =>
                                  let val c' = c + 1
                                      val () = checkObjectMembers (cfg, c', sp)
                                  in Emit (ObjectKey k, sp, mk (ObjAfterKey, FObj c' :: rest, depth, false)) end
                              | _ => fail (JsonPos.Syntax, "E_KEY", "unexpected object key", sp)
                            end
                          else fail (JsonPos.Syntax, "E_KEY", "expected object property name string after ','", sp)
                      | JsonLexer.TNull =>
                          if JsonConfig.dialectOf cfg = JsonConfig.Json5 then
                            (case stack of
                               FObj c :: rest =>
                                 let val c' = c + 1
                                     val () = checkObjectMembers (cfg, c', sp)
                                 in Emit (ObjectKey "null", sp, mk (ObjAfterKey, FObj c' :: rest, depth, false)) end
                             | _ => fail (JsonPos.Syntax, "E_KEY", "unexpected object key", sp))
                          else fail (JsonPos.Syntax, "E_KEY", "expected object property name string after ','", sp)
                      | JsonLexer.TNumber s =>
                          if JsonConfig.dialectOf cfg = JsonConfig.Json5 andalso (s = "Infinity" orelse s = "NaN") then
                            (case stack of
                               FObj c :: rest =>
                                 let val c' = c + 1
                                     val () = checkObjectMembers (cfg, c', sp)
                                 in Emit (ObjectKey s, sp, mk (ObjAfterKey, FObj c' :: rest, depth, false)) end
                             | _ => fail (JsonPos.Syntax, "E_KEY", "unexpected object key", sp))
                          else fail (JsonPos.Syntax, "E_KEY", "expected object property name string after ','", sp)
                      | _ => fail (JsonPos.Syntax, "E_KEY", "expected object property name string after ','", sp)))
          end

  fun drain (dec, acc) =
    case stepOnce dec of
      Emit (ev, sp, dec') => drain (dec', (ev, sp) :: acc)
    | Skip dec' => drain (dec', acc)
    | Wait dec' => (List.rev acc, dec')
    | Done dec' => (List.rev acc, dec')

  fun feed (PDec st, slice : Word8VectorSlice.slice) : (event * JsonPos.span) list * push_decoder =
    let
      val chunk = Byte.bytesToString (Word8VectorSlice.vector slice)
      val lex' = JsonLexer.feedBytes (#lex st, chunk)
      val dec1 = PDec {cfg = #cfg st, mode = #mode st, lex = lex',
                       expect = #expect st, stack = #stack st,
                       depth = #depth st, finished = #finished st}
    in
      drain (dec1, [])
    end

  fun finishPush (PDec st) : (event * JsonPos.span) list =
    let
      val lex' = JsonLexer.markEof (#lex st)
      val dec1 = PDec {cfg = #cfg st, mode = #mode st, lex = lex',
                       expect = #expect st, stack = #stack st,
                       depth = #depth st, finished = #finished st}
      val (evs, _) = drain (dec1, [])
    in
      evs
    end

  (* ---- Pull reader (constant-memory over chunk refills) ---- *)

  datatype reader = Reader of {
    dec : push_decoder ref,
    refill : unit -> Word8VectorSlice.slice option,
    eofSent : bool ref
  }

  fun fromChunksMode (mode : stream_mode) (cfg : JsonConfig.config)
      (refill : unit -> Word8VectorSlice.slice option) : reader =
    Reader {
      dec = ref (pushDecoderMode mode cfg),
      refill = refill,
      eofSent = ref false
    }

  fun fromChunks cfg refill = fromChunksMode SingleValue cfg refill

  fun fromStringMode mode cfg s =
    let
      val done = ref false
      val bytes = Byte.stringToBytes s
      fun refill () =
        if !done then NONE
        else (done := true; SOME (Word8VectorSlice.full bytes))
    in
      fromChunksMode mode cfg refill
    end

  fun fromString cfg s = fromStringMode SingleValue cfg s

  fun fromSubstring cfg ss = fromString cfg (Substring.string ss)

  fun fromBytes cfg bytes =
    let
      val done = ref false
      fun refill () =
        if !done then NONE
        else (done := true; SOME (Word8VectorSlice.full bytes))
    in
      fromChunksMode SingleValue cfg refill
    end

  fun fromBinStream cfg ins =
    let
      fun mkReader (pb : PullBuf.t) =
        let
          fun refill () =
            let
              val v =
                PullBuf.takeUpTo (pb, 16384)
                handle PullBuf.StreamLimitExceeded {limit} =>
                  raise JsonPos.JsonError {
                    category = JsonPos.Limit,
                    code = "E_MAX_INPUT_BYTES",
                    message = "input exceeds maxInputBytes limit (" ^ IntInf.toString limit ^ ")",
                    span = {source = JsonConfig.sourceNameOf cfg, startPos = JsonPos.start, endPos = JsonPos.start},
                    context = NONE
                  }
            in if Word8Vector.length v = 0 then NONE else SOME (Word8VectorSlice.full v) end
        in
          fromChunksMode SingleValue cfg refill
        end
    in
      case #maxInputBytes (JsonConfig.limitsOf cfg) of
        SOME m =>
          if m < 0 then
            fromChunksMode SingleValue cfg (fn () =>
              raise JsonPos.JsonError {
                category = JsonPos.Limit,
                code = "E_MAX_INPUT_BYTES",
                message = "input exceeds maxInputBytes limit (" ^ Int.toString m ^ ")",
                span = {source = JsonConfig.sourceNameOf cfg, startPos = JsonPos.start, endPos = JsonPos.start},
                context = NONE
              })
          else mkReader (PullBuf.fromInstream {instream = ins, chunkSize = 16384, maxBytes = SOME (IntInf.fromInt m)})
      | NONE => mkReader (PullBuf.fromInstream {instream = ins, chunkSize = 16384, maxBytes = NONE})
    end

  fun fromTextStream cfg ins =
    let
      fun refill () =
        let val s = TextIO.inputN (ins, 16384)
        in if size s = 0 then NONE else SOME (Word8VectorSlice.full (Byte.stringToBytes s)) end
    in
      fromChunksMode SingleValue cfg refill
    end

  fun next (r as Reader {dec, refill, eofSent}) : (event * JsonPos.span) option =
    case stepOnce (!dec) of
      Emit (ev, sp, dec') => (dec := dec'; SOME (ev, sp))
    | Skip dec' => (dec := dec'; next r)
    | Done dec' => (dec := dec'; NONE)
    | Wait dec' =>
        let
          val () = dec := dec'
        in
          if !eofSent then NONE
          else
            case refill () of
              SOME sl =>
                let
                  val PDec st = !dec
                  val chunk = Byte.bytesToString (Word8VectorSlice.vector sl)
                  val lex' = JsonLexer.feedBytes (#lex st, chunk)
                in
                  dec := PDec {cfg = #cfg st, mode = #mode st, lex = lex',
                               expect = #expect st, stack = #stack st,
                               depth = #depth st, finished = #finished st};
                  next r
                end
            | NONE =>
                let
                  val () = eofSent := true
                  val PDec st = !dec
                  val lex' = JsonLexer.markEof (#lex st)
                in
                  dec := PDec {cfg = #cfg st, mode = #mode st, lex = lex',
                               expect = #expect st, stack = #stack st,
                               depth = #depth st, finished = #finished st};
                  next r
                end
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
        | SOME p => (f p; loop ())
    in
      loop ()
    end

  fun toList r = List.rev (fold (fn (ev, sp, acc) => (ev, sp) :: acc) [] r)

  (* ---- Symmetric bounded-memory streaming writer ---- *)

  datatype wframe =
      WArr of int
    | WObj of int * bool  (* count, expectingValue *)

  datatype writer = Writer of {
    opts : JsonConfig.emit_config,
    sink : string -> unit,
    stack : wframe list ref,
    depth : int ref,
    wroteRoot : bool ref,
    finished : bool ref
  }

  fun writerToSink opts sink =
    Writer {opts = opts, sink = sink, stack = ref [], depth = ref 0, wroteRoot = ref false, finished = ref false}

  fun writerToTextStream opts outs =
    writerToSink opts (fn s => TextIO.output (outs, s))

  fun writerToBinStream opts outs =
    writerToSink opts (fn s => BinIO.output (outs, Byte.stringToBytes s))

  fun serFail msg =
    raise JsonPos.JsonError {
      category = JsonPos.Serialization,
      code = "E_SERIALIZE",
      message = msg,
      span = JsonPos.emptySpan,
      context = NONE
    }

  fun writeIndent (opts : JsonConfig.emit_config, sink, depth) =
    case #indent opts of
      NONE => ()
    | SOME rawStep =>
        let val step = Int.max (0, rawStep)
            val total = if depth <= 0 then 0 else step * depth
        in
          sink (#lineEnding opts);
          if total > 0 then sink (CharVector.tabulate (total, fn _ => #" ")) else ()
        end

  fun writeEvent (Writer {opts, sink, stack, depth, wroteRoot, finished}, ev) : unit =
    let
      val () = if !finished then serFail "cannot write to a finished writer" else ()
      val escOpts = {canonical = #canonical opts, asciiOnly = #asciiOnly opts, latin1Fallback = false}
      val useTrailing = #trailingComma opts andalso not (#canonical opts)
      fun beforeValue () =
        case !stack of
          [] =>
            if !wroteRoot then serFail "root value already written"
            else wroteRoot := true
        | WArr c :: rest =>
            (if c > 0 then sink "," else ();
             writeIndent (opts, sink, !depth);
             stack := WArr (c + 1) :: rest)
        | WObj (c, true) :: rest =>
            stack := WObj (c, false) :: rest
        | WObj (_, false) :: _ =>
            serFail "expected ObjectKey or ObjectEnd inside object"
    in
      case ev of
        Comment {kind, text} =>
          let
            val () =
              if #canonical opts then serFail "comments are not allowed in canonical JSON"
              else if not (Utf8.isValid text) then
                raise JsonPos.JsonError {
                  category = JsonPos.Utf8,
                  code = "E_UTF8",
                  message = "invalid UTF-8 byte sequence in JSON comment",
                  span = JsonPos.emptySpan,
                  context = NONE
                }
              else ()
          in
            case kind of
              LineComment =>
                if CharVector.exists (fn c => c = #"\n" orelse c = #"\r") text then
                  serFail "line comment cannot contain newline characters"
                else (sink "//"; sink text; sink (#lineEnding opts))
            | BlockComment =>
                if String.isSubstring "*/" text then
                  serFail "block comment cannot contain '*/'"
                else (sink "/*"; sink text; sink "*/")
          end
      | NullVal => (beforeValue (); sink "null")
      | BoolVal b => (beforeValue (); sink (if b then "true" else "false"))
      | NumberVal s =>
          let
            val out =
              if #canonical opts then
                (case JsonUtil.canonicalizeNumber s of
                   SOME c => c
                 | NONE => serFail ("non-canonical number '" ^ s ^ "'"))
              else if JsonUtil.isValidRfcNumber s then s
              else serFail ("invalid JSON number '" ^ s ^ "'")
          in
            beforeValue (); sink out
          end
      | StringVal s =>
          let val escaped = JsonUtil.escapeString escOpts s
          in beforeValue (); sink escaped end
      | ArrayStart =>
          (beforeValue ();
           sink "[";
           stack := WArr 0 :: (!stack);
           depth := !depth + 1)
      | ArrayEnd =>
          (case !stack of
             WArr c :: rest =>
               let val d' = !depth - 1
               in
                 if c > 0 andalso useTrailing then sink "," else ();
                 if c > 0 then writeIndent (opts, sink, d') else ();
                 sink "]";
                 stack := rest;
                 depth := d'
               end
           | _ => serFail "unexpected ArrayEnd")
      | ObjectStart =>
          (beforeValue ();
           sink "{";
           stack := WObj (0, false) :: (!stack);
           depth := !depth + 1)
      | ObjectKey k =>
          (case !stack of
             WObj (c, false) :: rest =>
               let val escaped = JsonUtil.escapeString escOpts k
               in
                 if c > 0 then sink "," else ();
                 writeIndent (opts, sink, !depth);
                 sink escaped;
                 sink (if Option.isSome (#indent opts) then ": " else ":");
                 stack := WObj (c + 1, true) :: rest
               end
           | _ => serFail "unexpected ObjectKey")
      | ObjectEnd =>
          (case !stack of
             WObj (c, false) :: rest =>
               let val d' = !depth - 1
               in
                 if c > 0 andalso useTrailing then sink "," else ();
                 if c > 0 then writeIndent (opts, sink, d') else ();
                 sink "}";
                 stack := rest;
                 depth := d'
               end
           | WObj (_, true) :: _ => serFail "missing value after ObjectKey before ObjectEnd"
           | _ => serFail "unexpected ObjectEnd")
    end

  fun finishWriter (Writer {stack, wroteRoot, finished, ...}) : unit =
    if !finished then ()
    else if not (List.null (!stack)) then
      serFail "unclosed array or object at finishWriter"
    else if not (!wroteRoot) then
      serFail "empty JSON stream at finishWriter"
    else
      finished := true
end
