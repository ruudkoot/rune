(* Bounded-memory YAML 1.2.2 streaming event emitter and safe scalar formatter
   (docs/plans/lib/yaml.md, M3/M5). *)
structure YamlEmitter =
struct
  datatype ctx =
      CtxStream
    | CtxDocument
    | CtxBlockSeq of {indent : int, count : int}
    | CtxBlockMap of {indent : int, expectKey : bool, count : int, complexKey : bool}
    | CtxFlowSeq of {count : int}
    | CtxFlowMap of {expectKey : bool, count : int}

  type writer = {
    opts : YamlConfig.emit_config,
    sink : string -> unit,
    stack : ctx list ref,
    docsWritten : int ref,
    finished : bool ref
  }

  fun serError (code : string, msg : string) =
    raise YamlPos.YamlError {
      category = YamlPos.Serialization,
      code = code,
      message = msg,
      span = YamlPos.emptySpan,
      context = NONE
    }

  fun spaces n =
    if n <= 0 then ""
    else CharVector.tabulate (n, fn _ => #" ")

  fun hexDigit n =
    String.sub ("0123456789ABCDEF", n mod 16)

  fun hexPad (width : int, n : int) : string =
    let
      fun loop (0, _, acc) = String.implode acc
        | loop (k, v, acc) = loop (k - 1, v div 16, hexDigit (v mod 16) :: acc)
    in
      loop (width, n, [])
    end

  fun formatDoubleQuoted (s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new (n + 8)
      val () = CharBuf.pushChar (cb, #"\"")
      fun loop i =
        if i >= n then (CharBuf.pushChar (cb, #"\""); CharBuf.toString cb)
        else
          let val b = Char.ord (String.sub (s, i)) in
            if b < 0x80 then
              (case b of
                 0x00 => CharBuf.pushString (cb, "\\0")
               | 0x07 => CharBuf.pushString (cb, "\\a")
               | 0x08 => CharBuf.pushString (cb, "\\b")
               | 0x09 => CharBuf.pushString (cb, "\\t")
               | 0x0A => CharBuf.pushString (cb, "\\n")
               | 0x0B => CharBuf.pushString (cb, "\\v")
               | 0x0C => CharBuf.pushString (cb, "\\f")
               | 0x0D => CharBuf.pushString (cb, "\\r")
               | 0x1B => CharBuf.pushString (cb, "\\e")
               | 0x22 => CharBuf.pushString (cb, "\\\"")
               | 0x5C => CharBuf.pushString (cb, "\\\\")
               | _ =>
                   if b < 0x20 orelse b = 0x7F then
                     CharBuf.pushString (cb, "\\x" ^ hexPad (2, b))
                   else
                     CharBuf.pushChar (cb, Char.chr b);
               loop (i + 1))
            else
              case Utf8.decode (s, i) of
                NONE => (CharBuf.pushString (cb, "\\x" ^ hexPad (2, b)); loop (i + 1))
              | SOME (cp, len) =>
                  (if cp = 0x85 then CharBuf.pushString (cb, "\\N")
                   else if cp = 0xA0 then CharBuf.pushString (cb, "\\_")
                   else if cp = 0x2028 then CharBuf.pushString (cb, "\\L")
                   else if cp = 0x2029 then CharBuf.pushString (cb, "\\P")
                   else if (cp >= 0x80 andalso cp <= 0x9F) orelse cp = 0xFEFF
                           orelse cp = 0xFFFE orelse cp = 0xFFFF then
                     CharBuf.pushString (cb, "\\u" ^ hexPad (4, cp))
                   else
                     CharBuf.pushString (cb, String.substring (s, i, len));
                   loop (i + len))
          end
    in
      loop 0
    end

  fun canSingleQuote (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then true
        else
          let val b = Char.ord (String.sub (s, i)) in
            if b < 0x20 orelse b = 0x7F then false
            else if b < 0x80 then loop (i + 1)
            else
              case Utf8.decode (s, i) of
                NONE => false
              | SOME (cp, len) =>
                  if (cp >= 0x80 andalso cp <= 0x9F) orelse cp = 0xFEFF
                     orelse cp = 0x2028 orelse cp = 0x2029
                     orelse cp = 0xFFFE orelse cp = 0xFFFF then false
                  else loop (i + len)
          end
    in
      loop 0
    end

  fun formatSingleQuoted (s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new (n + 4)
      val () = CharBuf.pushChar (cb, #"'")
      fun loop i =
        if i >= n then (CharBuf.pushChar (cb, #"'"); CharBuf.toString cb)
        else
          let val c = String.sub (s, i) in
            if c = #"'" then CharBuf.pushString (cb, "''")
            else CharBuf.pushChar (cb, c);
            loop (i + 1)
          end
    in
      loop 0
    end

  fun canLiteralBlock (s : string) : bool =
    let
      val n = String.size s
      val hasNonNl = ref false
      fun loop i =
        if i >= n then !hasNonNl
        else
          let val b = Char.ord (String.sub (s, i)) in
            if b = 0x0A then loop (i + 1)
            else if b = 0x09 orelse (b >= 0x20 andalso b <= 0x7E) then
              (hasNonNl := true; loop (i + 1))
            else if b < 0x80 then false
            else
              case Utf8.decode (s, i) of
                NONE => false
              | SOME (cp, len) =>
                  if (cp >= 0x80 andalso cp <= 0x9F) orelse cp = 0xFEFF
                     orelse cp = 0x2028 orelse cp = 0x2029
                     orelse cp = 0xFFFE orelse cp = 0xFFFF then false
                  else (hasNonNl := true; loop (i + len))
          end
    in
      n > 0 andalso loop 0
    end

  fun formatLiteralBlock (s : string, baseIndent : int, stepIndent : int, eol : string) : string =
    let
      val n = String.size s
      val trailingNls =
        let
          fun count i acc =
            if i >= 0 andalso String.sub (s, i) = #"\n" then count (i - 1) (acc + 1) else acc
        in count (n - 1) 0 end
      val chompInd =
        if trailingNls = 0 then "-"
        else if trailingNls = 1 then ""
        else "+"
      (* Strip one trailing newline when trailingNls >= 1 because the enclosing
         document/collection emits the final line break after this scalar. *)
      val body =
        if trailingNls >= 1 then String.substring (s, 0, n - 1)
        else s
      val lines = String.fields (fn c => c = #"\n") body
      val needExplicitIndent =
        let
          fun check [] = false
            | check (l :: ls) =
                if String.size l = 0 then check ls
                else String.sub (l, 0) = #" "
        in check lines end
      val relStep = Int.max (1, Int.min (9, stepIndent))
      val indHeader = if needExplicitIndent then Int.toString relStep else ""
      val contentIndent = baseIndent + (if needExplicitIndent then relStep else Int.max (1, stepIndent))
      val pref = spaces contentIndent
      val cb = CharBuf.new (n + 32)
      val () = CharBuf.pushString (cb, "|" ^ indHeader ^ chompInd)
      fun emitLines [] = ()
        | emitLines (l :: ls) =
            (CharBuf.pushString (cb, eol);
             if String.size l > 0 then (CharBuf.pushString (cb, pref); CharBuf.pushString (cb, l))
             else ();
             emitLines ls)
      val () = emitLines lines
    in
      CharBuf.toString cb
    end

  fun formatTag (tag : string) : string =
    if tag = "!" then "!"
    else if String.isPrefix "tag:yaml.org,2002:" tag then
      "!!" ^ String.extract (tag, 18, NONE)
    else if String.size tag > 0 andalso String.sub (tag, 0) = #"!" then
      tag
    else
      "!<" ^ tag ^ ">"

  fun formatProps (anchor : string option, tag : string option) : string =
    let
      val a = case anchor of SOME nm => "&" ^ nm | NONE => ""
      val t = case tag of SOME tg => formatTag tg | NONE => ""
    in
      if String.size a > 0 andalso String.size t > 0 then a ^ " " ^ t
      else a ^ t
    end

  fun formatScalar (opts : YamlConfig.emit_config, inFlow : bool, baseIndent : int,
                    style : YamlSchema.scalar_style, value : string,
                    plainImplicit : bool, tag : string option) : string =
    let
      val eol = #lineEnding opts
      val stepInd = Int.max (1, #indent opts)
      val safe11 = #safeForYaml11 opts
      val hasNewline = CharVector.exists (fn c => c = #"\n") value
      fun hasFlowInd s =
        CharVector.exists (fn c => c = #"," orelse c = #"[" orelse c = #"]" orelse c = #"{" orelse c = #"}") s
    in
      case style of
        YamlSchema.DoubleQuoted => formatDoubleQuoted value
      | YamlSchema.SingleQuoted =>
          if canSingleQuote value andalso not hasNewline then formatSingleQuoted value
          else formatDoubleQuoted value
      | YamlSchema.Literal =>
          if not inFlow andalso canLiteralBlock value then formatLiteralBlock (value, baseIndent, stepInd, eol)
          else formatDoubleQuoted value
      | YamlSchema.Folded =>
          if not inFlow andalso canLiteralBlock value then formatLiteralBlock (value, baseIndent, stepInd, eol)
          else formatDoubleQuoted value
      | YamlSchema.Plain =>
          if String.size value = 0 then
            if plainImplicit andalso not (isSome tag) then "null" else "\"\""
          else if (case tag of SOME _ => false | NONE => plainImplicit)
                  andalso not (YamlSchema.needsQuoting YamlSchema.core {inFlow = inFlow, safeForYaml11 = safe11, value = value}) then
            value
          else if plainImplicit andalso not hasNewline
                  andalso (value = "null" orelse value = "true" orelse value = "false"
                           orelse (case YamlSchema.resolveScalar YamlSchema.core {tag = NONE, style = YamlSchema.Plain, value = value} of
                                     (YamlSchema.StrTag, _) =>
                                       not (YamlSchema.needsQuoting YamlSchema.core {inFlow = inFlow, safeForYaml11 = safe11, value = value})
                                   | _ => not (inFlow andalso hasFlowInd value))) then
            value
          else if not inFlow andalso hasNewline andalso canLiteralBlock value then
            formatLiteralBlock (value, baseIndent, stepInd, eol)
          else if canSingleQuote value andalso not hasNewline
                  andalso not (CharVector.exists (fn c => c = #"'") value) then
            formatSingleQuoted value
          else
            formatDoubleQuoted value
    end

  fun newWriter (opts : YamlConfig.emit_config, sink : string -> unit) : writer =
    {
      opts = opts,
      sink = sink,
      stack = ref [CtxStream],
      docsWritten = ref 0,
      finished = ref false
    }

  fun emit (w : writer, s : string) = #sink w s
  fun eolOf (w : writer) = #lineEnding (#opts w)
  fun stepIndent (w : writer) = Int.max (1, #indent (#opts w))

  fun isInFlow (stack : ctx list) : bool =
    case stack of
      CtxFlowSeq _ :: _ => true
    | CtxFlowMap _ :: _ => true
    | _ => false

  fun curIndent (stack : ctx list) : int =
    case stack of
      CtxBlockSeq {indent, ...} :: _ => indent
    | CtxBlockMap {indent, ...} :: _ => indent
    | _ => 0

  (* Emit container prefix before a node (bullet '-', comma ',', key indent, or value ': ') *)
  fun prepareNode (w : writer, isCollection : bool, isFlowCol : bool) : bool * int =
    let
      val eol = eolOf w
      val indStep = stepIndent w
    in
      case !(#stack w) of
        CtxDocument :: rest =>
          (#stack w := CtxDocument :: rest; (false, 0))
      | CtxBlockSeq {indent, count} :: rest =>
          (if count > 0 then emit (w, eol) else ();
           emit (w, spaces indent ^ "-");
           if isCollection andalso not isFlowCol then emit (w, eol) else emit (w, " ");
           #stack w := CtxBlockSeq {indent = indent, count = count + 1} :: rest;
           (false, indent + indStep))
      | CtxBlockMap {indent, expectKey, count, complexKey} :: rest =>
          if expectKey then
            (if count > 0 then emit (w, eol) else ();
             emit (w, spaces indent);
             if isCollection then
               (emit (w, "? ");
                if not isFlowCol then emit (w, eol) else ();
                #stack w := CtxBlockMap {indent = indent, expectKey = false, count = count + 1, complexKey = true} :: rest;
                (false, indent + indStep))
             else
               (#stack w := CtxBlockMap {indent = indent, expectKey = false, count = count + 1, complexKey = false} :: rest;
                (false, indent)))
          else
            (if complexKey then
               (emit (w, eol ^ spaces indent ^ ":");
                if isCollection andalso not isFlowCol then emit (w, eol) else emit (w, " "))
             else
               (emit (w, ":");
                if isCollection andalso not isFlowCol then emit (w, eol) else emit (w, " "));
             #stack w := CtxBlockMap {indent = indent, expectKey = true, count = count, complexKey = false} :: rest;
             (false, indent + indStep))
      | CtxFlowSeq {count} :: rest =>
          (if count > 0 then emit (w, ", ") else ();
           #stack w := CtxFlowSeq {count = count + 1} :: rest;
           (true, 0))
      | CtxFlowMap {expectKey, count} :: rest =>
          if expectKey then
            (if count > 0 then emit (w, ", ") else ();
             #stack w := CtxFlowMap {expectKey = false, count = count + 1} :: rest;
             (true, 0))
          else
            (emit (w, ": ");
             #stack w := CtxFlowMap {expectKey = true, count = count} :: rest;
             (true, 0))
      | _ => serError ("E201", "cannot emit YAML node outside document")
    end

  fun writeEvent (w : writer, ev : YamlParser.event) : unit =
    if !(#finished w) then serError ("E202", "writer already finished")
    else
      let val eol = eolOf w in
        case ev of
          YamlParser.StreamStart _ => ()
        | YamlParser.StreamEnd => #finished w := true
        | YamlParser.DocumentStart {version, tags, implicit} =>
            let
              val n = !(#docsWritten w)
              val () = if n > 0 then emit (w, eol) else ()
              val hasDir = isSome version orelse not (null tags)
              val () =
                case version of
                  SOME {major, minor} => emit (w, "%YAML " ^ Int.toString major ^ "." ^ Int.toString minor ^ eol)
                | NONE => ()
              val () =
                List.app (fn {handleName, prefix} =>
                  emit (w, "%TAG " ^ handleName ^ " " ^ prefix ^ eol)) tags
              val needStart = hasDir orelse not implicit orelse #explicitStart (#opts w) orelse n > 0
              val () = if needStart then emit (w, "---" ^ eol) else ()
            in
              #docsWritten w := n + 1;
              #stack w := CtxDocument :: !(#stack w)
            end
        | YamlParser.DocumentEnd {implicit} =>
            (case !(#stack w) of
               CtxDocument :: rest =>
                 (#stack w := rest;
                  emit (w, eol);
                  if (not implicit) orelse #explicitEnd (#opts w) then
                    emit (w, "..." ^ eol)
                  else ())
             | _ => serError ("E203", "unexpected DocumentEnd"))
        | YamlParser.Alias name =>
            let val _ = prepareNode (w, false, true) in
              emit (w, "*" ^ name)
            end
        | YamlParser.Scalar {anchor, tag, value, style, plainImplicit, ...} =>
            let
              val props = formatProps (anchor, tag)
              val isBlockKey =
                case !(#stack w) of
                  CtxBlockMap {expectKey = true, ...} :: _ => true
                | _ => false
              val parentIndent =
                case !(#stack w) of
                  CtxBlockSeq {indent, ...} :: _ => indent
                | CtxBlockMap {indent, ...} :: _ => indent
                | _ => 0
              val isBlockStyle = (style = YamlSchema.Literal orelse style = YamlSchema.Folded)
              val hasNl = CharVector.exists (fn c => c = #"\n") value
              val needExplicitKey =
                isBlockKey
                andalso (String.size value > 900 orelse String.size props + String.size value > 950
                         orelse (isBlockStyle andalso canLiteralBlock value))
              val (inFlow, _) =
                if needExplicitKey then
                  (case !(#stack w) of
                     CtxBlockMap {indent, count, ...} :: rest =>
                       (if count > 0 then emit (w, eol) else ();
                        emit (w, spaces indent ^ "? ");
                        #stack w := CtxBlockMap {indent = indent, expectKey = false, count = count + 1, complexKey = true} :: rest;
                        (false, indent))
                   | _ => prepareNode (w, false, true))
                else
                  prepareNode (w, false, true)
              val () = if String.size props > 0 then emit (w, props ^ " ") else ()
              (* Single-line simple keys must never emit multiline block scalars *)
              val effStyle =
                if isBlockKey andalso not needExplicitKey andalso (isBlockStyle orelse hasNl) then
                  YamlSchema.DoubleQuoted
                else style
              val rendered =
                formatScalar (#opts w, inFlow orelse (isBlockKey andalso not needExplicitKey),
                              parentIndent, effStyle, value, plainImplicit, tag)
            in
              emit (w, rendered)
            end
        | YamlParser.SequenceStart {anchor, tag, style, ...} =>
            let
              val forceFlow =
                isInFlow (!(#stack w)) orelse style = YamlSchema.Flow
                orelse (case #flowLevel (#opts w) of
                          SOME lvl => List.length (!(#stack w)) - 1 >= lvl
                        | NONE => false)
              val props = formatProps (anchor, tag)
              val (_, nextIndent) = prepareNode (w, true, forceFlow)
            in
              if forceFlow then
                (if String.size props > 0 then emit (w, props ^ " ") else ();
                 emit (w, "[");
                 #stack w := CtxFlowSeq {count = 0} :: !(#stack w))
              else
                (if String.size props > 0 then emit (w, spaces nextIndent ^ props ^ eol) else ();
                 #stack w := CtxBlockSeq {indent = nextIndent, count = 0} :: !(#stack w))
            end
        | YamlParser.SequenceEnd =>
            (case !(#stack w) of
               CtxFlowSeq _ :: rest => (#stack w := rest; emit (w, "]"))
             | CtxBlockSeq {indent, count} :: rest =>
                 (#stack w := rest;
                  if count = 0 then emit (w, spaces indent ^ "[]") else ())
             | _ => serError ("E204", "unexpected SequenceEnd"))
        | YamlParser.MappingStart {anchor, tag, style, ...} =>
            let
              val forceFlow =
                isInFlow (!(#stack w)) orelse style = YamlSchema.Flow
                orelse (case #flowLevel (#opts w) of
                          SOME lvl => List.length (!(#stack w)) - 1 >= lvl
                        | NONE => false)
              val props = formatProps (anchor, tag)
              val (_, nextIndent) = prepareNode (w, true, forceFlow)
            in
              if forceFlow then
                (if String.size props > 0 then emit (w, props ^ " ") else ();
                 emit (w, "{");
                 #stack w := CtxFlowMap {expectKey = true, count = 0} :: !(#stack w))
              else
                (if String.size props > 0 then emit (w, spaces nextIndent ^ props ^ eol) else ();
                 #stack w := CtxBlockMap {indent = nextIndent, expectKey = true, count = 0, complexKey = false} :: !(#stack w))
            end
        | YamlParser.MappingEnd =>
            (case !(#stack w) of
               CtxFlowMap {expectKey = true, ...} :: rest => (#stack w := rest; emit (w, "}"))
             | CtxBlockMap {indent, expectKey = true, count, ...} :: rest =>
                 (#stack w := rest;
                  if count = 0 then emit (w, spaces indent ^ "{}") else ())
             | _ => serError ("E205", "unexpected MappingEnd"))
        | YamlParser.Comment {text, inline} =>
            if inline then emit (w, " #" ^ text)
            else emit (w, spaces (curIndent (!(#stack w))) ^ "#" ^ text ^ eol)
      end

  fun finishWriter (w : writer) : unit =
    case !(#stack w) of
      [CtxStream] => #finished w := true
    | _ => serError ("E206", "unfinished YAML document or collection on finishWriter")
end
