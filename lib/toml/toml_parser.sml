(* LL(1) streaming TOML 1.1.0 & 1.0.0 pull reader and pure incremental push decoder (M3). *)

structure TomlParser =
struct
  datatype frame =
      TopExpectVal
    | TopExpectEol
    | ArrayExpectValOrEnd
    | ArrayExpectCommaOrEnd
    | InlineExpectFirstKeyOrEnd
    | InlineExpectNextKey
    | InlineExpectVal
    | InlineExpectCommaOrEnd

  type state = {
    started : bool,
    done : bool,
    stack : frame list,
    depth : int,
    arrayItems : int
  }

  val initState : state = {
    started = false,
    done = false,
    stack = [],
    depth = 0,
    arrayItems = 0
  }

  fun isV1_1 (cfg : TomlConfig.config) =
    case TomlConfig.versionOf cfg of
      TomlConfig.V1_1 => true
    | TomlConfig.V1_0 => false

  fun checkDepth (inp : TomlLexer.input, startP : TomlPos.pos, depth : int) : unit =
    case #maxDepth (TomlConfig.limitsOf (#cfg inp)) of
      SOME m =>
        if depth >= m then
          TomlLexer.failAt (inp, startP, TomlPos.Limit, "L007", "nesting depth exceeds maxDepth limit")
        else ()
    | NONE => ()

  fun checkArrayItem (inp : TomlLexer.input, startP : TomlPos.pos, count : int) : int =
    let
      val next = count + 1
    in
      case #maxArrayItems (TomlConfig.limitsOf (#cfg inp)) of
        SOME m =>
          if next > m then
            TomlLexer.failAt (inp, startP, TomlPos.Limit, "L008", "array element count exceeds maxArrayItems limit")
          else next
      | NONE => next
    end

  (* Skips [ \t] and LF/CRLF; if '#' is hit, either returns SOME comment event
     (when reportComments = true) or skips the comment and continues looping. *)
  fun skipWsNlComments (inp : TomlLexer.input, isInline : bool) : (TomlLexer.event * TomlPos.span) option =
    let
      val report = TomlConfig.reportCommentsOf (#cfg inp)
      fun loop () =
        (TomlLexer.skipWs inp;
         if TomlLexer.consumeNewline inp then loop ()
         else
           case TomlLexer.peek inp of
             SOME #"#" =>
               let
                 val (txt, sp) = TomlLexer.scanComment (inp, isInline)
               in
                 if report then SOME (TomlLexer.Comment {text = txt, inline = isInline}, sp)
                 else loop ()
               end
           | _ => NONE)
    in
      loop ()
    end

  fun parseValue (inp : TomlLexer.input, afterFrame : frame, rest : frame list, st : state) : (TomlLexer.event * TomlPos.span * state) =
    let
      val startP = TomlLexer.curPos inp
    in
      case TomlLexer.peek inp of
        NONE => TomlLexer.failAt (inp, startP, TomlPos.Syntax, "V001", "expected value before end of input")
      | SOME #"[" =>
          (checkDepth (inp, startP, #depth st);
           ignore (TomlLexer.advanceAscii inp);
           (TomlLexer.ArrayStart, TomlLexer.makeSpan (inp, startP),
            {started = true, done = false, stack = ArrayExpectValOrEnd :: afterFrame :: rest,
             depth = #depth st + 1, arrayItems = #arrayItems st}))
      | SOME #"{" =>
          (checkDepth (inp, startP, #depth st);
           ignore (TomlLexer.advanceAscii inp);
           (TomlLexer.InlineTableStart, TomlLexer.makeSpan (inp, startP),
            {started = true, done = false, stack = InlineExpectFirstKeyOrEnd :: afterFrame :: rest,
             depth = #depth st + 1, arrayItems = #arrayItems st}))
      | SOME #"\"" =>
          let
            val (s, style, sp) = TomlLexer.scanString inp
          in
            (TomlLexer.StringVal {value = s, style = style}, sp,
             {started = true, done = false, stack = afterFrame :: rest,
              depth = #depth st, arrayItems = #arrayItems st})
          end
      | SOME #"'" =>
          let
            val (s, style, sp) = TomlLexer.scanString inp
          in
            (TomlLexer.StringVal {value = s, style = style}, sp,
             {started = true, done = false, stack = afterFrame :: rest,
              depth = #depth st, arrayItems = #arrayItems st})
          end
      | SOME _ =>
          let
            val (ev, sp) = TomlLexer.scanRawValue inp
          in
            (ev, sp,
             {started = true, done = false, stack = afterFrame :: rest,
              depth = #depth st, arrayItems = #arrayItems st})
          end
    end

  (* Steps one event from inp & st. Returns NONE only when done = true. *)
  fun step (inp : TomlLexer.input, st : state) : (TomlLexer.event * TomlPos.span * state) option =
    if #done st then NONE
    else if not (#started st) then
      let
        val () = TomlLexer.consumeBomIfNeeded inp
        val p = TomlLexer.curPos inp
        val sp = {source = TomlConfig.sourceNameOf (#cfg inp), startPos = p, endPos = p}
      in
        SOME (TomlLexer.DocumentStart, sp,
              {started = true, done = false, stack = [], depth = 0, arrayItems = 0})
      end
    else
      let
        val cfg = #cfg inp
        val report = TomlConfig.reportCommentsOf cfg
        val v11 = isV1_1 cfg

        fun loop (st : state) : (TomlLexer.event * TomlPos.span * state) option =
          case #stack st of
            [] =>
              (case skipWsNlComments (inp, false) of
                 SOME (ev, sp) => SOME (ev, sp, st)
               | NONE =>
                   let
                     val startP = TomlLexer.curPos inp
                   in
                     case TomlLexer.peek inp of
                       NONE =>
                         let
                           val sp = TomlLexer.makeSpan (inp, startP)
                         in
                           SOME (TomlLexer.DocumentEnd, sp,
                                 {started = true, done = true, stack = [], depth = 0, arrayItems = #arrayItems st})
                         end
                     | SOME #"[" =>
                         (case TomlLexer.peekAt (inp, 1) of
                            SOME #"[" =>
                              let
                                val _ = TomlLexer.advanceAscii inp
                                val _ = TomlLexer.advanceAscii inp
                                val () = TomlLexer.skipWs inp
                                val (keys, _) = TomlLexer.scanDottedKey inp
                                val () = TomlLexer.skipWs inp
                                val () =
                                  case (TomlLexer.peek inp, TomlLexer.peekAt (inp, 1)) of
                                    (SOME #"]", SOME #"]") =>
                                      (ignore (TomlLexer.advanceAscii inp); ignore (TomlLexer.advanceAscii inp))
                                  | _ => TomlLexer.failHere (inp, TomlPos.Syntax, "H001", "expected ']]' to close array-of-tables header")
                              in
                                SOME (TomlLexer.ArrayTableHeader keys, TomlLexer.makeSpan (inp, startP),
                                      {started = true, done = false, stack = [TopExpectEol], depth = #depth st, arrayItems = #arrayItems st})
                              end
                          | _ =>
                              let
                                val _ = TomlLexer.advanceAscii inp
                                val () = TomlLexer.skipWs inp
                                val (keys, _) = TomlLexer.scanDottedKey inp
                                val () = TomlLexer.skipWs inp
                                val () =
                                  case TomlLexer.peek inp of
                                    SOME #"]" => ignore (TomlLexer.advanceAscii inp)
                                  | _ => TomlLexer.failHere (inp, TomlPos.Syntax, "H002", "expected ']' to close table header")
                              in
                                SOME (TomlLexer.TableHeader keys, TomlLexer.makeSpan (inp, startP),
                                      {started = true, done = false, stack = [TopExpectEol], depth = #depth st, arrayItems = #arrayItems st})
                              end)
                     | SOME _ =>
                         let
                           val (keys, sp) = TomlLexer.scanDottedKey inp
                           val () = TomlLexer.skipWs inp
                           val () =
                             case TomlLexer.peek inp of
                               SOME #"=" => ignore (TomlLexer.advanceAscii inp)
                             | _ => TomlLexer.failHere (inp, TomlPos.Syntax, "K004", "expected '=' after key")
                         in
                           SOME (TomlLexer.Key keys, sp,
                                 {started = true, done = false, stack = [TopExpectVal], depth = #depth st, arrayItems = #arrayItems st})
                         end
                   end)

          | TopExpectEol :: rest =>
              let
                val () = TomlLexer.skipWs inp
              in
                case TomlLexer.peek inp of
                  NONE => loop {started = true, done = false, stack = rest, depth = #depth st, arrayItems = #arrayItems st}
                | SOME #"#" =>
                    let
                      val (txt, sp) = TomlLexer.scanComment (inp, true)
                    in
                      if report then SOME (TomlLexer.Comment {text = txt, inline = true}, sp, st)
                      else loop st
                    end
                | SOME _ =>
                    if TomlLexer.consumeNewline inp then
                      loop {started = true, done = false, stack = rest, depth = #depth st, arrayItems = #arrayItems st}
                    else
                      TomlLexer.failHere (inp, TomlPos.Syntax, "E003", "expected newline, comment, or EOF after statement")
              end

          | TopExpectVal :: rest =>
              (TomlLexer.skipWs inp;
               SOME (parseValue (inp, TopExpectEol, rest, st)))

          | ArrayExpectValOrEnd :: rest =>
              (case skipWsNlComments (inp, false) of
                 SOME (ev, sp) => SOME (ev, sp, st)
               | NONE =>
                   let
                     val startP = TomlLexer.curPos inp
                   in
                     case TomlLexer.peek inp of
                       SOME #"]" =>
                         (ignore (TomlLexer.advanceAscii inp);
                          SOME (TomlLexer.ArrayEnd, TomlLexer.makeSpan (inp, startP),
                                {started = true, done = false, stack = rest, depth = #depth st - 1, arrayItems = #arrayItems st}))
                     | NONE =>
                         TomlLexer.failAt (inp, startP, TomlPos.Syntax, "A001", "unterminated array")
                     | SOME _ =>
                         let
                           val newCount = checkArrayItem (inp, startP, #arrayItems st)
                           val st2 = {started = true, done = false, stack = #stack st, depth = #depth st, arrayItems = newCount}
                         in
                           SOME (parseValue (inp, ArrayExpectCommaOrEnd, rest, st2))
                         end
                   end)

          | ArrayExpectCommaOrEnd :: rest =>
              (case skipWsNlComments (inp, false) of
                 SOME (ev, sp) => SOME (ev, sp, st)
               | NONE =>
                   let
                     val startP = TomlLexer.curPos inp
                   in
                     case TomlLexer.peek inp of
                       SOME #"," =>
                         (ignore (TomlLexer.advanceAscii inp);
                          loop {started = true, done = false, stack = ArrayExpectValOrEnd :: rest, depth = #depth st, arrayItems = #arrayItems st})
                     | SOME #"]" =>
                         (ignore (TomlLexer.advanceAscii inp);
                          SOME (TomlLexer.ArrayEnd, TomlLexer.makeSpan (inp, startP),
                                {started = true, done = false, stack = rest, depth = #depth st - 1, arrayItems = #arrayItems st}))
                     | NONE =>
                         TomlLexer.failAt (inp, startP, TomlPos.Syntax, "A001", "unterminated array")
                     | SOME _ =>
                         TomlLexer.failAt (inp, startP, TomlPos.Syntax, "A002", "expected ',' or ']' in array")
                   end)

          | InlineExpectFirstKeyOrEnd :: rest =>
              let
                val commentOpt =
                  if v11 then skipWsNlComments (inp, false)
                  else (TomlLexer.skipWs inp; NONE)
              in
                case commentOpt of
                  SOME (ev, sp) => SOME (ev, sp, st)
                | NONE =>
                    let
                      val startP = TomlLexer.curPos inp
                    in
                      case TomlLexer.peek inp of
                        SOME #"}" =>
                          (ignore (TomlLexer.advanceAscii inp);
                           SOME (TomlLexer.InlineTableEnd, TomlLexer.makeSpan (inp, startP),
                                 {started = true, done = false, stack = rest, depth = #depth st - 1, arrayItems = #arrayItems st}))
                      | SOME #"\n" =>
                          TomlLexer.failAt (inp, startP, TomlPos.VersionError, "V104", "newlines inside inline tables require TOML 1.1.0")
                      | SOME #"\r" =>
                          (case TomlLexer.peekAt (inp, 1) of
                             SOME #"\n" =>
                               TomlLexer.failAt (inp, startP, TomlPos.VersionError, "V104", "newlines inside inline tables require TOML 1.1.0")
                           | _ =>
                               TomlLexer.failAt (inp, startP, TomlPos.ControlChar, "C001", "bare CR in inline table is not allowed"))
                      | SOME #"#" =>
                          TomlLexer.failAt (inp, startP, TomlPos.VersionError, "V105", "comments inside inline tables require TOML 1.1.0")
                      | NONE =>
                          TomlLexer.failAt (inp, startP, TomlPos.Syntax, "I001", "unterminated inline table")
                      | SOME _ =>
                          let
                            val (keys, sp) = TomlLexer.scanDottedKey inp
                            val () = TomlLexer.skipWs inp
                            val () =
                              case TomlLexer.peek inp of
                                SOME #"=" => ignore (TomlLexer.advanceAscii inp)
                              | _ => TomlLexer.failHere (inp, TomlPos.Syntax, "K004", "expected '=' after key in inline table")
                          in
                            SOME (TomlLexer.Key keys, sp,
                                  {started = true, done = false, stack = InlineExpectVal :: rest, depth = #depth st, arrayItems = #arrayItems st})
                          end
                    end
              end

          | InlineExpectNextKey :: rest =>
              let
                val commentOpt =
                  if v11 then skipWsNlComments (inp, false)
                  else (TomlLexer.skipWs inp; NONE)
              in
                case commentOpt of
                  SOME (ev, sp) => SOME (ev, sp, st)
                | NONE =>
                    let
                      val startP = TomlLexer.curPos inp
                    in
                      case TomlLexer.peek inp of
                        SOME #"}" =>
                          if v11 then
                            (ignore (TomlLexer.advanceAscii inp);
                             SOME (TomlLexer.InlineTableEnd, TomlLexer.makeSpan (inp, startP),
                                   {started = true, done = false, stack = rest, depth = #depth st - 1, arrayItems = #arrayItems st}))
                          else
                            TomlLexer.failAt (inp, startP, TomlPos.VersionError, "V106", "trailing comma in inline table requires TOML 1.1.0")
                      | SOME #"\n" =>
                          TomlLexer.failAt (inp, startP, TomlPos.VersionError, "V104", "newlines inside inline tables require TOML 1.1.0")
                      | SOME #"\r" =>
                          (case TomlLexer.peekAt (inp, 1) of
                             SOME #"\n" =>
                               TomlLexer.failAt (inp, startP, TomlPos.VersionError, "V104", "newlines inside inline tables require TOML 1.1.0")
                           | _ =>
                               TomlLexer.failAt (inp, startP, TomlPos.ControlChar, "C001", "bare CR in inline table is not allowed"))
                      | SOME #"#" =>
                          TomlLexer.failAt (inp, startP, TomlPos.VersionError, "V105", "comments inside inline tables require TOML 1.1.0")
                      | NONE =>
                          TomlLexer.failAt (inp, startP, TomlPos.Syntax, "I001", "unterminated inline table")
                      | SOME _ =>
                          let
                            val (keys, sp) = TomlLexer.scanDottedKey inp
                            val () = TomlLexer.skipWs inp
                            val () =
                              case TomlLexer.peek inp of
                                SOME #"=" => ignore (TomlLexer.advanceAscii inp)
                              | _ => TomlLexer.failHere (inp, TomlPos.Syntax, "K004", "expected '=' after key in inline table")
                          in
                            SOME (TomlLexer.Key keys, sp,
                                  {started = true, done = false, stack = InlineExpectVal :: rest, depth = #depth st, arrayItems = #arrayItems st})
                          end
                    end
              end

          | InlineExpectVal :: rest =>
              (TomlLexer.skipWs inp;
               SOME (parseValue (inp, InlineExpectCommaOrEnd, rest, st)))

          | InlineExpectCommaOrEnd :: rest =>
              let
                val commentOpt =
                  if v11 then skipWsNlComments (inp, false)
                  else (TomlLexer.skipWs inp; NONE)
              in
                case commentOpt of
                  SOME (ev, sp) => SOME (ev, sp, st)
                | NONE =>
                    let
                      val startP = TomlLexer.curPos inp
                    in
                      case TomlLexer.peek inp of
                        SOME #"," =>
                          (ignore (TomlLexer.advanceAscii inp);
                           loop {started = true, done = false, stack = InlineExpectNextKey :: rest, depth = #depth st, arrayItems = #arrayItems st})
                      | SOME #"}" =>
                          (ignore (TomlLexer.advanceAscii inp);
                           SOME (TomlLexer.InlineTableEnd, TomlLexer.makeSpan (inp, startP),
                                 {started = true, done = false, stack = rest, depth = #depth st - 1, arrayItems = #arrayItems st}))
                      | SOME #"\n" =>
                          TomlLexer.failAt (inp, startP, TomlPos.VersionError, "V104", "newlines inside inline tables require TOML 1.1.0")
                      | SOME #"\r" =>
                          (case TomlLexer.peekAt (inp, 1) of
                             SOME #"\n" =>
                               TomlLexer.failAt (inp, startP, TomlPos.VersionError, "V104", "newlines inside inline tables require TOML 1.1.0")
                           | _ =>
                               TomlLexer.failAt (inp, startP, TomlPos.ControlChar, "C001", "bare CR in inline table is not allowed"))
                      | SOME #"#" =>
                          TomlLexer.failAt (inp, startP, TomlPos.VersionError, "V105", "comments inside inline tables require TOML 1.1.0")
                      | NONE =>
                          TomlLexer.failAt (inp, startP, TomlPos.Syntax, "I001", "unterminated inline table")
                      | SOME _ =>
                          TomlLexer.failAt (inp, startP, TomlPos.Syntax, "I002", "expected ',' or '}' in inline table")
                    end
              end
      in
        loop st
      end

  (* ---- Pull reader ---- *)
  type reader = {
    inp : TomlLexer.input,
    st : state ref
  }

  fun makeReader (inp : TomlLexer.input) : reader =
    {inp = inp, st = ref initState}

  fun next (r : reader) : (TomlLexer.event * TomlPos.span) option =
    case step (#inp r, !(#st r)) of
      NONE => NONE
    | SOME (ev, sp, nextSt) =>
        (#st r := nextSt; SOME (ev, sp))

  (* ---- Pure incremental push decoder ---- *)
  type push_decoder = {
    cfg : TomlConfig.config,
    pending : string,
    baseOffset : int,
    line : int,
    col : int,
    bomChecked : bool,
    totalRead : int,
    st : state
  }

  fun pushDecoder (cfg : TomlConfig.config) : push_decoder =
    {
      cfg = cfg,
      pending = "",
      baseOffset = 0,
      line = 1,
      col = 1,
      bomChecked = false,
      totalRead = 0,
      st = initState
    }

  fun runPush (dec : push_decoder, extra : string, isEof : bool) : ((TomlLexer.event * TomlPos.span) list * push_decoder) =
    let
      val newTotal = #totalRead dec + String.size extra
      val lim = TomlConfig.limitsOf (#cfg dec)
      val () =
        case #maxInputBytes lim of
          SOME m =>
            if newTotal > m then
              raise TomlPos.TomlError {
                category = TomlPos.Limit,
                code = "L001",
                message = "input exceeds maxInputBytes limit",
                span = {source = TomlConfig.sourceNameOf (#cfg dec),
                        startPos = {byteOffset = IntInf.fromInt (#baseOffset dec), bitOffset = 0, line = #line dec, column = #col dec},
                        endPos = {byteOffset = IntInf.fromInt (#baseOffset dec), bitOffset = 0, line = #line dec, column = #col dec}},
                context = NONE
              }
            else ()
        | NONE => ()
      val combined =
        if String.size (#pending dec) = 0 then extra
        else if String.size extra = 0 then #pending dec
        else #pending dec ^ extra
      val inp = TomlLexer.fromPushState (#cfg dec, combined, #baseOffset dec, #line dec, #col dec, #bomChecked dec, isEof, newTotal)
      (* Save before every step so NeedMore restores the last committed checkpoint! *)
      fun loopSafe (curSt, acc) =
        let
          val cp = TomlLexer.save inp
          val res =
            SOME (step (inp, curSt))
            handle TomlLexer.NeedMore => (TomlLexer.restore (inp, cp); NONE)
        in
          case res of
            NONE => (List.rev acc, curSt)
          | SOME NONE => (List.rev acc, curSt)
          | SOME (SOME (ev, sp, nextSt)) => loopSafe (nextSt, (ev, sp) :: acc)
        end
      val (evs, finalSt) = loopSafe (#st dec, [])
      val consumed = !(#pos inp)
      val bufLen = String.size combined
      val rem = if consumed >= bufLen then "" else String.substring (combined, consumed, bufLen - consumed)
      val nextDec : push_decoder = {
        cfg = #cfg dec,
        pending = rem,
        baseOffset = #baseOffset dec + consumed,
        line = !(#line inp),
        col = !(#col inp),
        bomChecked = !(#bomChecked inp),
        totalRead = newTotal,
        st = finalSt
      }
    in
      (evs, nextDec)
    end

  fun feed (dec : push_decoder, slice : Word8VectorSlice.slice) : ((TomlLexer.event * TomlPos.span) list * push_decoder) =
    runPush (dec, Byte.unpackStringVec slice, false)

  fun finishPush (dec : push_decoder) : (TomlLexer.event * TomlPos.span) list =
    let
      val (evs, _) = runPush (dec, "", true)
    in
      evs
    end
end
