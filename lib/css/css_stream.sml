(* Implements: CSS_STREAM *)
structure CssStream :> CSS_STREAM =
struct
  datatype event =
      StartRule of {selectors : string}
    | EndRule
    | StartAtRule of {name : string, prelude : string}
    | EndAtRule of {name : string}
    | AtRuleStatement of {name : string, prelude : string}
    | Declaration of {name : string, value : string, important : bool}

  datatype stack_frame =
      RuleFrame
    | AtFrame of {name : string, nestedRules : bool}

  type push_decoder = {
    cfg : CssConfig.config,
    offset : IntInf.int,
    line : int,
    col : int,
    startPos : SourcePos.pos option,
    inComment : bool,
    commentStar : bool,
    slashPending : bool,
    inQuote : char option,
    escaped : bool,
    parenDepth : int,
    brackDepth : int,
    ruleCount : int,
    selCount : int,
    stack : stack_frame list,
    buf : char list (* reversed accumulated chars of current prelude/declaration *)
  }

  fun streamFail (cfg : CssConfig.config, cat, code, msg, p : SourcePos.pos) =
    raise CssPos.CssError {
      category = cat,
      code = code,
      message = msg,
      span = SourcePos.spanAt (CssConfig.sourceNameOf cfg, p),
      context = NONE
    }

  fun pushDecoder cfg : push_decoder = {
    cfg = cfg,
    offset = IntInf.fromInt 0,
    line = 1,
    col = 1,
    startPos = NONE,
    inComment = false,
    commentStar = false,
    slashPending = false,
    inQuote = NONE,
    escaped = false,
    parenDepth = 0,
    brackDepth = 0,
    ruleCount = 0,
    selCount = 0,
    stack = [],
    buf = []
  }

  fun bufString revChars = Ascii.trim (String.implode (List.rev revChars))

  fun splitAtHead s =
    let
      val n = size s
      fun isName c = Ascii.isAlphaNum c orelse c = #"-" orelse c = #"_"
      fun lp i =
        if i >= n then i
        else if isName (String.sub (s, i)) then lp (i + 1)
        else i
      val start = if n > 0 andalso String.sub (s, 0) = #"@" then 1 else 0
      val e = lp start
      val name = Ascii.toLower (String.substring (s, start, e - start))
      val prelude = Ascii.trim (String.substring (s, e, n - e))
    in
      (name, prelude)
    end

  fun parseDeclString (raw : string) : event option =
    let
      val n = size raw
      fun findColon i =
        if i >= n then NONE
        else
          let val c = String.sub (raw, i)
          in
            if c = #":" then SOME i
            else if c = #"\"" orelse c = #"'" orelse c = #"(" orelse c = #"[" then NONE
            else findColon (i + 1)
          end
    in
      case findColon 0 of
          NONE => NONE
        | SOME cPos =>
            let
              val prop = Ascii.trim (String.substring (raw, 0, cPos))
              val rhs = Ascii.trim (String.substring (raw, cPos + 1, n - cPos - 1))
            in
              if prop = "" then NONE
              else
                case CssSyntax.parseDeclarations raw of
                    d :: _ => SOME (Declaration {
                      name = prop,
                      value = CssSyntax.formatValues (#value d),
                      important = #important d
                    })
                  | [] => SOME (Declaration {name = prop, value = rhs, important = false})
            end
    end

  fun inRuleMode stack =
    case stack of
        RuleFrame :: _ => true
      | AtFrame {nestedRules = false, ...} :: _ => true
      | _ => false

  fun countCommas s =
    let
      val n = size s
      fun lp i c =
        if i >= n then c
        else lp (i + 1) (if String.sub (s, i) = #"," then c + 1 else c)
    in
      if Ascii.trim s = "" then 0 else lp 0 1
    end

  fun feed (d0 : push_decoder, slice : Word8VectorSlice.slice) =
    let
      val (vec, base, slen) = Word8VectorSlice.base slice
      val endIdx = base + slen
      val cfg = #cfg d0
      val lims = CssConfig.limitsOf cfg
      val strict = CssConfig.errorRecoveryOf cfg = CssConfig.Strict

      fun checkInput (off : IntInf.int, p : SourcePos.pos) =
        case #maxInputBytes lims of
            SOME m => if IntInf.> (off, IntInf.fromInt m) then
                        streamFail (cfg, CssPos.Limit, "E_MAX_INPUT", "CSS stream exceeds maxInputBytes", p)
                      else ()
          | NONE => ()

      fun checkDepth (depth : int, p : SourcePos.pos) =
        case #maxDepth lims of
            SOME m => if depth > m then
                        streamFail (cfg, CssPos.Limit, "E_MAX_DEPTH", "CSS nesting exceeds maxDepth", p)
                      else ()
          | NONE => ()

      fun bumpRule (rc : int, p : SourcePos.pos) =
        let val rc' = rc + 1
        in
          case #maxRules lims of
              SOME m => if rc' > m then
                          streamFail (cfg, CssPos.Limit, "E_MAX_RULES", "CSS rules exceed maxRules", p)
                        else rc'
            | NONE => rc'
        end

      fun bumpSel (sc : int, txt : string, p : SourcePos.pos) =
        let val sc' = sc + countCommas txt
        in
          case #maxSelectors lims of
              SOME m => if sc' > m then
                          streamFail (cfg, CssPos.Limit, "E_MAX_SELECTORS", "CSS selectors exceed maxSelectors", p)
                        else sc'
            | NONE => sc'
        end

      fun spanFrom (spOpt, endPos) =
        case spOpt of
            SOME sp => {source = CssConfig.sourceNameOf cfg, startPos = sp, endPos = endPos}
          | NONE => SourcePos.spanAt (CssConfig.sourceNameOf cfg, endPos)

      fun advancePos (c : char, off : IntInf.int, ln : int, col : int) =
        let val off' = IntInf.+ (off, IntInf.fromInt 1)
        in
          if c = #"\n" then (off', ln + 1, 1)
          else (off', ln, col + 1)
        end

      fun loop (idx : int, d : push_decoder, evsRev) =
        if idx >= endIdx then (List.rev evsRev, d)
        else
          let
            val c = chr (Word8.toInt (Word8Vector.sub (vec, idx)))
            val curPos : SourcePos.pos = {byteOffset = #offset d, bitOffset = 0, line = #line d, column = #col d}
            val (off', ln', col') = advancePos (c, #offset d, #line d, #col d)
            val () = checkInput (off', curPos)
          in
            if #inComment d then
              if #commentStar d andalso c = #"/" then
                loop (idx + 1, {
                  cfg = cfg, offset = off', line = ln', col = col',
                  startPos = #startPos d, inComment = false, commentStar = false,
                  slashPending = false,
                  inQuote = NONE, escaped = false, parenDepth = #parenDepth d,
                  brackDepth = #brackDepth d, ruleCount = #ruleCount d,
                  selCount = #selCount d, stack = #stack d, buf = #buf d
                }, evsRev)
              else
                loop (idx + 1, {
                  cfg = cfg, offset = off', line = ln', col = col',
                  startPos = #startPos d, inComment = true, commentStar = (c = #"*"),
                  slashPending = false,
                  inQuote = NONE, escaped = false, parenDepth = #parenDepth d,
                  brackDepth = #brackDepth d, ruleCount = #ruleCount d,
                  selCount = #selCount d, stack = #stack d, buf = #buf d
                }, evsRev)
            else if isSome (#inQuote d) then
              let
                val q = valOf (#inQuote d)
                val (inQ', esc', buf') =
                  if #escaped d then (SOME q, false, c :: #buf d)
                  else if c = #"\\" then (SOME q, true, c :: #buf d)
                  else if c = q orelse c = #"\n" orelse c = #"\r" then (NONE, false, c :: #buf d)
                  else (SOME q, false, c :: #buf d)
              in
                loop (idx + 1, {
                  cfg = cfg, offset = off', line = ln', col = col',
                  startPos = #startPos d, inComment = false, commentStar = false,
                  slashPending = false,
                  inQuote = inQ', escaped = esc', parenDepth = #parenDepth d,
                  brackDepth = #brackDepth d, ruleCount = #ruleCount d,
                  selCount = #selCount d, stack = #stack d, buf = buf'
                }, evsRev)
              end
            else if #escaped d then
              loop (idx + 1, {
                cfg = cfg, offset = off', line = ln', col = col',
                startPos = #startPos d, inComment = false, commentStar = false,
                slashPending = false,
                inQuote = NONE, escaped = false, parenDepth = #parenDepth d,
                brackDepth = #brackDepth d, ruleCount = #ruleCount d,
                selCount = #selCount d, stack = #stack d, buf = c :: #buf d
              }, evsRev)
            else if #slashPending d andalso c = #"*" then
              let
                val buf' = case #buf d of #"/" :: rest => rest | other => other
                val sp' = if null buf' then NONE else #startPos d
              in
                loop (idx + 1, {
                  cfg = cfg, offset = off', line = ln', col = col',
                  startPos = sp', inComment = true, commentStar = false,
                  slashPending = false,
                  inQuote = NONE, escaped = false, parenDepth = #parenDepth d,
                  brackDepth = #brackDepth d, ruleCount = #ruleCount d,
                  selCount = #selCount d, stack = #stack d, buf = buf'
                }, evsRev)
              end
            else if c = #"\\" then
              let val sp0 = case #startPos d of SOME s => SOME s | NONE => SOME curPos
              in
                loop (idx + 1, {
                  cfg = cfg, offset = off', line = ln', col = col',
                  startPos = sp0, inComment = false, commentStar = false,
                  slashPending = false,
                  inQuote = NONE, escaped = true, parenDepth = #parenDepth d,
                  brackDepth = #brackDepth d, ruleCount = #ruleCount d,
                  selCount = #selCount d, stack = #stack d, buf = c :: #buf d
                }, evsRev)
              end
            else if c = #"\"" orelse c = #"'" then
              let val sp0 = case #startPos d of SOME s => SOME s | NONE => SOME curPos
              in
                loop (idx + 1, {
                  cfg = cfg, offset = off', line = ln', col = col',
                  startPos = sp0, inComment = false, commentStar = false,
                  slashPending = false,
                  inQuote = SOME c, escaped = false, parenDepth = #parenDepth d,
                  brackDepth = #brackDepth d, ruleCount = #ruleCount d,
                  selCount = #selCount d, stack = #stack d, buf = c :: #buf d
                }, evsRev)
              end
            else if c = #"(" then
              let
                val pd' = #parenDepth d + 1
                val () = checkDepth (length (#stack d) + pd' + #brackDepth d, curPos)
                val sp0 = case #startPos d of SOME s => SOME s | NONE => SOME curPos
              in
                loop (idx + 1, {
                  cfg = cfg, offset = off', line = ln', col = col',
                  startPos = sp0, inComment = false, commentStar = false,
                  slashPending = false,
                  inQuote = NONE, escaped = false, parenDepth = pd',
                  brackDepth = #brackDepth d, ruleCount = #ruleCount d,
                  selCount = #selCount d, stack = #stack d, buf = c :: #buf d
                }, evsRev)
              end
            else if c = #")" then
              loop (idx + 1, {
                cfg = cfg, offset = off', line = ln', col = col',
                startPos = #startPos d, inComment = false, commentStar = false,
                slashPending = false,
                inQuote = NONE, escaped = false, parenDepth = Int.max (0, #parenDepth d - 1),
                brackDepth = #brackDepth d, ruleCount = #ruleCount d,
                selCount = #selCount d, stack = #stack d, buf = c :: #buf d
              }, evsRev)
            else if c = #"[" then
              let
                val bd' = #brackDepth d + 1
                val () = checkDepth (length (#stack d) + #parenDepth d + bd', curPos)
                val sp0 = case #startPos d of SOME s => SOME s | NONE => SOME curPos
              in
                loop (idx + 1, {
                  cfg = cfg, offset = off', line = ln', col = col',
                  startPos = sp0, inComment = false, commentStar = false,
                  slashPending = false,
                  inQuote = NONE, escaped = false, parenDepth = #parenDepth d,
                  brackDepth = bd', ruleCount = #ruleCount d,
                  selCount = #selCount d, stack = #stack d, buf = c :: #buf d
                }, evsRev)
              end
            else if c = #"]" then
              loop (idx + 1, {
                cfg = cfg, offset = off', line = ln', col = col',
                startPos = #startPos d, inComment = false, commentStar = false,
                slashPending = false,
                inQuote = NONE, escaped = false, parenDepth = #parenDepth d,
                brackDepth = Int.max (0, #brackDepth d - 1), ruleCount = #ruleCount d,
                selCount = #selCount d, stack = #stack d, buf = c :: #buf d
              }, evsRev)
            else if #parenDepth d = 0 andalso #brackDepth d = 0 andalso c = #"{" then
              let
                val txt = bufString (#buf d)
                val sp = spanFrom (#startPos d, curPos)
                val rc' = bumpRule (#ruleCount d, curPos)
                val () = checkDepth (length (#stack d) + 1, curPos)
              in
                if String.isPrefix "@" txt then
                  let
                    val (atName, pre) = splitAtHead txt
                    val nested =
                      atName = "media" orelse atName = "supports" orelse atName = "layer"
                      orelse atName = "container" orelse atName = "scope" orelse atName = "document"
                    val ev = StartAtRule {name = atName, prelude = pre}
                    val fr = AtFrame {name = atName, nestedRules = nested}
                  in
                    loop (idx + 1, {
                      cfg = cfg, offset = off', line = ln', col = col',
                      startPos = NONE, inComment = false, commentStar = false,
                      slashPending = false,
                      inQuote = NONE, escaped = false, parenDepth = 0, brackDepth = 0,
                      ruleCount = rc', selCount = #selCount d,
                      stack = fr :: #stack d, buf = []
                    }, (ev, sp) :: evsRev)
                  end
                else
                  let
                    val () =
                      if strict then
                        ((ignore (CssSelect.parse txt))
                         handle CssSelect.SelectorError msg =>
                           streamFail (cfg, CssPos.Selector, "E_SELECTOR", msg, curPos))
                      else ()
                    val sc' = bumpSel (#selCount d, txt, curPos)
                    val ev = StartRule {selectors = txt}
                  in
                    loop (idx + 1, {
                      cfg = cfg, offset = off', line = ln', col = col',
                      startPos = NONE, inComment = false, commentStar = false,
                      slashPending = false,
                      inQuote = NONE, escaped = false, parenDepth = 0, brackDepth = 0,
                      ruleCount = rc', selCount = sc',
                      stack = RuleFrame :: #stack d, buf = []
                    }, (ev, sp) :: evsRev)
                  end
              end
            else if #parenDepth d = 0 andalso #brackDepth d = 0 andalso c = #";" then
              let
                val txt = bufString (#buf d)
                val sp = spanFrom (#startPos d, curPos)
              in
                if inRuleMode (#stack d) then
                  let
                    val evsRev' =
                      if txt = "" then evsRev
                      else
                        case parseDeclString txt of
                            SOME ev => (ev, sp) :: evsRev
                          | NONE => evsRev
                  in
                    loop (idx + 1, {
                      cfg = cfg, offset = off', line = ln', col = col',
                      startPos = NONE, inComment = false, commentStar = false,
                      slashPending = false,
                      inQuote = NONE, escaped = false, parenDepth = 0, brackDepth = 0,
                      ruleCount = #ruleCount d, selCount = #selCount d,
                      stack = #stack d, buf = []
                    }, evsRev')
                  end
                else if String.isPrefix "@" txt then
                  let
                    val (atName, pre) = splitAtHead txt
                    val rc' = bumpRule (#ruleCount d, curPos)
                    val ev = AtRuleStatement {name = atName, prelude = pre}
                  in
                    loop (idx + 1, {
                      cfg = cfg, offset = off', line = ln', col = col',
                      startPos = NONE, inComment = false, commentStar = false,
                      slashPending = false,
                      inQuote = NONE, escaped = false, parenDepth = 0, brackDepth = 0,
                      ruleCount = rc', selCount = #selCount d,
                      stack = #stack d, buf = []
                    }, (ev, sp) :: evsRev)
                  end
                else
                  loop (idx + 1, {
                    cfg = cfg, offset = off', line = ln', col = col',
                    startPos = NONE, inComment = false, commentStar = false,
                    slashPending = false,
                    inQuote = NONE, escaped = false, parenDepth = 0, brackDepth = 0,
                    ruleCount = #ruleCount d, selCount = #selCount d,
                    stack = #stack d, buf = []
                  }, evsRev)
              end
            else if #parenDepth d = 0 andalso #brackDepth d = 0 andalso c = #"}" then
              let
                val txt = bufString (#buf d)
                val sp = spanFrom (#startPos d, curPos)
                val spEnd = SourcePos.spanAt (CssConfig.sourceNameOf cfg, curPos)
              in
                case #stack d of
                    RuleFrame :: rest =>
                      let
                        val evsRev1 =
                          if txt = "" then evsRev
                          else
                            case parseDeclString txt of
                                SOME ev => (ev, sp) :: evsRev
                              | NONE => evsRev
                      in
                        loop (idx + 1, {
                          cfg = cfg, offset = off', line = ln', col = col',
                          startPos = NONE, inComment = false, commentStar = false,
                          slashPending = false,
                          inQuote = NONE, escaped = false, parenDepth = 0, brackDepth = 0,
                          ruleCount = #ruleCount d, selCount = #selCount d,
                          stack = rest, buf = []
                        }, (EndRule, spEnd) :: evsRev1)
                      end
                  | AtFrame {name, nestedRules} :: rest =>
                      let
                        val evsRev1 =
                          if nestedRules orelse txt = "" then evsRev
                          else
                            case parseDeclString txt of
                                SOME ev => (ev, sp) :: evsRev
                              | NONE => evsRev
                      in
                        loop (idx + 1, {
                          cfg = cfg, offset = off', line = ln', col = col',
                          startPos = NONE, inComment = false, commentStar = false,
                          slashPending = false,
                          inQuote = NONE, escaped = false, parenDepth = 0, brackDepth = 0,
                          ruleCount = #ruleCount d, selCount = #selCount d,
                          stack = rest, buf = []
                        }, (EndAtRule {name = name}, spEnd) :: evsRev1)
                      end
                  | [] =>
                      if strict then
                        streamFail (cfg, CssPos.Syntax, "E_UNEXPECTED_RBRACE", "unexpected '}'", curPos)
                      else
                        loop (idx + 1, {
                          cfg = cfg, offset = off', line = ln', col = col',
                          startPos = NONE, inComment = false, commentStar = false,
                          slashPending = false,
                          inQuote = NONE, escaped = false, parenDepth = 0, brackDepth = 0,
                          ruleCount = #ruleCount d, selCount = #selCount d,
                          stack = [], buf = []
                        }, evsRev)
              end
            else
              let
                val sp0 =
                  case #startPos d of
                      SOME s => SOME s
                    | NONE => if Ascii.isSpace c then NONE else SOME curPos
              in
                loop (idx + 1, {
                  cfg = cfg, offset = off', line = ln', col = col',
                  startPos = sp0, inComment = false, commentStar = false,
                  slashPending = (c = #"/"),
                  inQuote = NONE, escaped = false, parenDepth = #parenDepth d,
                  brackDepth = #brackDepth d, ruleCount = #ruleCount d,
                  selCount = #selCount d, stack = #stack d,
                  buf = if isSome sp0 then c :: #buf d else #buf d
                }, evsRev)
              end
          end
    in
      loop (base, d0, [])
    end

  fun finishPush (d : push_decoder) =
    let
      val cfg = #cfg d
      val strict = CssConfig.errorRecoveryOf cfg = CssConfig.Strict
      val endPos : SourcePos.pos = {byteOffset = #offset d, bitOffset = 0, line = #line d, column = #col d}
      val sp = SourcePos.spanAt (CssConfig.sourceNameOf cfg, endPos)
      val txt = bufString (#buf d)
      val () =
        if strict then
          if isSome (#inQuote d) then
            streamFail (cfg, CssPos.Lexical, "E_UNCLOSED_STRING", "unclosed CSS string at EOF", endPos)
          else if #inComment d then
            streamFail (cfg, CssPos.Lexical, "E_UNCLOSED_COMMENT", "unclosed CSS comment at EOF", endPos)
          else if #parenDepth d > 0 orelse #brackDepth d > 0 then
            streamFail (cfg, CssPos.Syntax, "E_UNCLOSED_BLOCK", "unclosed CSS delimiter at EOF", endPos)
          else if not (null (#stack d)) then
            streamFail (cfg, CssPos.Syntax, "E_UNCLOSED_BLOCK", "unclosed CSS block at EOF", endPos)
          else ()
        else ()
      val tailEvs =
        if txt <> "" andalso String.isPrefix "@" txt andalso null (#stack d) then
          let val (atName, pre) = splitAtHead txt
          in [(AtRuleStatement {name = atName, prelude = pre}, sp)] end
        else if txt <> "" andalso inRuleMode (#stack d) then
          (case parseDeclString txt of SOME ev => [(ev, sp)] | NONE => [])
        else []
      fun closeStack ([], acc) = List.rev acc
        | closeStack (RuleFrame :: rest, acc) = closeStack (rest, (EndRule, sp) :: acc)
        | closeStack (AtFrame {name, ...} :: rest, acc) = closeStack (rest, (EndAtRule {name = name}, sp) :: acc)
    in
      tailEvs @ closeStack (#stack d, [])
    end

  (* ---- Pull Reader Backed by PullBuf ---- *)

  type reader = {
    pb : PullBuf.t,
    dec : push_decoder ref,
    queue : (event * CssPos.span) list ref,
    finished : bool ref
  }

  fun fromChunks cfg nextChunk : reader =
    let
      val maxB = Option.map IntInf.fromInt (#maxInputBytes (CssConfig.limitsOf cfg))
      val pb = PullBuf.fromChunks {nextChunk = nextChunk, maxBytes = maxB}
    in
      {pb = pb, dec = ref (pushDecoder cfg), queue = ref [], finished = ref false}
    end

  fun fromBytes cfg bv : reader =
    let
      val maxB = Option.map IntInf.fromInt (#maxInputBytes (CssConfig.limitsOf cfg))
      val sent = ref false
      fun nextC () =
        if !sent then NONE
        else (sent := true; if Word8Vector.length bv = 0 then NONE else SOME (Word8VectorSlice.full bv))
      val pb = PullBuf.fromChunks {nextChunk = nextC, maxBytes = maxB}
    in
      {pb = pb, dec = ref (pushDecoder cfg), queue = ref [], finished = ref false}
    end

  fun fromString cfg s = fromBytes cfg (Byte.stringToBytes s)

  fun fromBinStream cfg ins : reader =
    let
      val maxB = Option.map IntInf.fromInt (#maxInputBytes (CssConfig.limitsOf cfg))
      val pb = PullBuf.fromInstream {instream = ins, chunkSize = 16384, maxBytes = maxB}
    in
      {pb = pb, dec = ref (pushDecoder cfg), queue = ref [], finished = ref false}
    end

  fun next (r as {pb, dec, queue, finished} : reader) =
    case !queue of
        ev :: rest => (queue := rest; SOME ev)
      | [] =>
          if !finished then NONE
          else
            let
              val curDec = !dec
              val chunk =
                (PullBuf.takeUpTo (pb, 16384))
                handle PullBuf.StreamLimitExceeded _ =>
                  streamFail (#cfg curDec, CssPos.Limit, "E_MAX_INPUT", "CSS stream exceeds maxInputBytes",
                              {byteOffset = #offset curDec, bitOffset = 0, line = #line curDec, column = #col curDec})
            in
              if Word8Vector.length chunk = 0 then
                let
                  val () = finished := true
                  val evs = finishPush curDec
                in
                  case evs of
                      [] => NONE
                    | ev :: rest => (queue := rest; SOME ev)
                end
              else
                let
                  val (evs, dec') = feed (curDec, Word8VectorSlice.full chunk)
                  val () = dec := dec'
                in
                  case evs of
                      [] => next r
                    | ev :: rest => (queue := rest; SOME ev)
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
          | SOME (ev, sp) => (f (ev, sp); loop ())
    in
      loop ()
    end

  fun toList r = List.rev (fold (fn (ev, sp, acc) => (ev, sp) :: acc) [] r)

  (* ---- Symmetric Streaming Writer ---- *)

  datatype wframe = WRule | WAt of string

  type writer = {
    cfg : CssConfig.config,
    sink : Word8Vector.vector -> unit,
    stack : wframe list ref
  }

  fun writerToSink cfg sink : writer = {
    cfg = cfg,
    sink = sink,
    stack = ref []
  }

  fun writerToBinStream cfg outs =
    writerToSink cfg (fn bv => BinIO.output (outs, bv))

  fun writeEvent ({sink, stack, ...} : writer, ev) =
    let
      fun emit s = sink (Byte.stringToBytes s)
    in
      case ev of
          StartRule {selectors} =>
            (stack := WRule :: !stack;
             emit (selectors ^ " {\n"))
        | EndRule =>
            (case !stack of
                 WRule :: rest => (stack := rest; emit "}\n")
               | _ => raise CssPos.CssError {
                        category = CssPos.Serialization, code = "E_UNBALANCED_RULE",
                        message = "EndRule without matching StartRule",
                        span = CssPos.emptySpan, context = NONE
                      })
        | StartAtRule {name, prelude} =>
            (stack := WAt name :: !stack;
             emit ("@" ^ name ^ (if prelude = "" then "" else " " ^ prelude) ^ " {\n"))
        | EndAtRule {name} =>
            (case !stack of
                 WAt openName :: rest =>
                   if Ascii.toLower openName = Ascii.toLower name then
                     (stack := rest; emit "}\n")
                   else
                     raise CssPos.CssError {
                       category = CssPos.Serialization, code = "E_UNBALANCED_AT",
                       message = "EndAtRule '@" ^ name ^ "' does not match StartAtRule '@" ^ openName ^ "'",
                       span = CssPos.emptySpan, context = NONE
                     }
               | _ => raise CssPos.CssError {
                        category = CssPos.Serialization, code = "E_UNBALANCED_AT",
                        message = "EndAtRule '@" ^ name ^ "' without matching StartAtRule",
                        span = CssPos.emptySpan, context = NONE
                      })
        | AtRuleStatement {name, prelude} =>
            emit ("@" ^ name ^ (if prelude = "" then "" else " " ^ prelude) ^ ";\n")
        | Declaration {name, value, important} =>
            emit ("  " ^ name ^ ": " ^ value ^ (if important then " !important" else "") ^ ";\n")
    end

  fun finishWriter ({stack, ...} : writer) =
    if null (!stack) then ()
    else
      raise CssPos.CssError {
        category = CssPos.Serialization,
        code = "E_UNCLOSED_WRITER",
        message = "unclosed CSS rule or at-rule in writer",
        span = CssPos.emptySpan,
        context = NONE
      }
end
