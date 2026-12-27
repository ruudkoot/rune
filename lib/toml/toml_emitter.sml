(* Shared TOML lexical formatting primitives and streaming event writer (M3/M5). *)

structure TomlEmitter =
struct
  fun serErr (code, msg) =
    raise TomlPos.TomlError {
      category = TomlPos.Serialization,
      code = code,
      message = msg,
      span = TomlPos.emptySpan,
      context = NONE
    }

  fun isBareKey (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then true
        else
          let
            val c = String.sub (s, i)
            val ok =
              (c >= #"A" andalso c <= #"Z")
              orelse (c >= #"a" andalso c <= #"z")
              orelse (c >= #"0" andalso c <= #"9")
              orelse c = #"_" orelse c = #"-"
          in
            ok andalso loop (i + 1)
          end
    in
      n > 0 andalso loop 0
    end

  val hexChars = "0123456789ABCDEF"

  fun hex2 n =
    String.implode [String.sub (hexChars, (n div 16) mod 16), String.sub (hexChars, n mod 16)]

  fun hex4 n =
    String.implode [
      String.sub (hexChars, (n div 4096) mod 16),
      String.sub (hexChars, (n div 256) mod 16),
      String.sub (hexChars, (n div 16) mod 16),
      String.sub (hexChars, n mod 16)
    ]

  fun validateUtf8 (s : string) : unit =
    if Utf8.isValid s then ()
    else
      raise TomlPos.TomlError {
        category = TomlPos.Utf8,
        code = "U004",
        message = "string contains ill-formed UTF-8 bytes",
        span = TomlPos.emptySpan,
        context = NONE
      }

  fun validateCommentText (allowNewlines : bool) (s : string) : unit =
    let
      val () = validateUtf8 s
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let
            val c = String.sub (s, i)
            val ord = Char.ord c
          in
            if ord < 0x80 then
              if c = #"\n" then
                if allowNewlines then loop (i + 1)
                else
                  raise TomlPos.TomlError {
                    category = TomlPos.ControlChar,
                    code = "C002",
                    message = "newline is not allowed in single-line TOML comment",
                    span = TomlPos.emptySpan,
                    context = NONE
                  }
              else if c = #"\r" then
                raise TomlPos.TomlError {
                  category = TomlPos.ControlChar,
                  code = "C001",
                  message = "CR (U+000D) is not allowed in TOML comment",
                  span = TomlPos.emptySpan,
                  context = NONE
                }
              else if (ord >= 0x00 andalso ord <= 0x08)
                      orelse (ord >= 0x0B andalso ord <= 0x1F)
                      orelse ord = 0x7F then
                raise TomlPos.TomlError {
                  category = TomlPos.ControlChar,
                  code = "C002",
                  message = "control character is not allowed in TOML comment",
                  span = TomlPos.emptySpan,
                  context = NONE
                }
              else loop (i + 1)
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun formatBasicString (ver : TomlConfig.version) (s : string) : string =
    let
      val () = validateUtf8 s
      val n = String.size s
      val buf = CharBuf.new (n + 8)
      val () = CharBuf.pushChar (buf, #"\"")
      fun loop i =
        if i >= n then ()
        else
          let
            val c = String.sub (s, i)
            val ord = Char.ord c
          in
            if ord < 0x80 then
              (case c of
                 #"\"" => CharBuf.pushString (buf, "\\\"")
               | #"\\" => CharBuf.pushString (buf, "\\\\")
               | #"\008" => CharBuf.pushString (buf, "\\b")
               | #"\t" => CharBuf.pushString (buf, "\\t")
               | #"\n" => CharBuf.pushString (buf, "\\n")
               | #"\012" => CharBuf.pushString (buf, "\\f")
               | #"\r" => CharBuf.pushString (buf, "\\r")
               | #"\027" =>
                   (case ver of
                      TomlConfig.V1_1 => CharBuf.pushString (buf, "\\e")
                    | TomlConfig.V1_0 => CharBuf.pushString (buf, "\\u001B"))
               | _ =>
                   if ord < 0x20 orelse ord = 0x7F then
                     CharBuf.pushString (buf, "\\u" ^ hex4 ord)
                   else
                     CharBuf.pushChar (buf, c);
               loop (i + 1))
            else
              case Utf8.decode (s, i) of
                SOME (_, len) =>
                  (CharBuf.pushSubstring (buf, Substring.substring (s, i, len));
                   loop (i + len))
              | NONE => serErr ("E101", "ill-formed UTF-8 in string")
          end
      val () = loop 0
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  fun canBeLiteralString (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then true
        else
          let
            val c = String.sub (s, i)
            val ord = Char.ord c
          in
            if c = #"'" then false
            else if ord < 0x80 then
              if (ord >= 0x00 andalso ord <= 0x08)
                 orelse (ord >= 0x0A andalso ord <= 0x1F)
                 orelse ord = 0x7F then false
              else loop (i + 1)
            else loop (i + 1)
          end
    in
      Utf8.isValid s andalso loop 0
    end

  fun canBeMultilineLiteral (s : string) : bool =
    let
      val n = String.size s
      fun loop (i, qRun) =
        if i >= n then qRun <= 2
        else
          let
            val c = String.sub (s, i)
            val ord = Char.ord c
          in
            if c = #"'" then
              if qRun + 1 >= 3 then false else loop (i + 1, qRun + 1)
            else if ord < 0x80 then
              if (ord >= 0x00 andalso ord <= 0x08)
                 orelse (ord >= 0x0B andalso ord <= 0x1F)
                 orelse ord = 0x7F then false
              else loop (i + 1, 0)
            else loop (i + 1, 0)
          end
    in
      Utf8.isValid s andalso loop (0, 0)
    end

  fun formatMultilineBasicString (ver : TomlConfig.version, nl : string) (s : string) : string =
    let
      val () = validateUtf8 s
      val n = String.size s
      val buf = CharBuf.new (n + 12)
      val () = CharBuf.pushString (buf, "\"\"\"" ^ nl)
      fun loop (i, qRun) =
        if i >= n then ()
        else
          let
            val c = String.sub (s, i)
            val ord = Char.ord c
          in
            if c = #"\"" then
              (* Escape quote if 2 quotes already preceded it or at end before closing """ *)
              if qRun >= 2 orelse i + 1 = n then
                (CharBuf.pushString (buf, "\\\""); loop (i + 1, 0))
              else
                (CharBuf.pushChar (buf, #"\""); loop (i + 1, qRun + 1))
            else if c = #"\\" then
              (CharBuf.pushString (buf, "\\\\"); loop (i + 1, 0))
            else if c = #"\n" then
              (CharBuf.pushString (buf, nl); loop (i + 1, 0))
            else if c = #"\t" then
              (CharBuf.pushChar (buf, #"\t"); loop (i + 1, 0))
            else if c = #"\008" then
              (CharBuf.pushString (buf, "\\b"); loop (i + 1, 0))
            else if c = #"\012" then
              (CharBuf.pushString (buf, "\\f"); loop (i + 1, 0))
            else if c = #"\r" then
              (CharBuf.pushString (buf, "\\r"); loop (i + 1, 0))
            else if c = #"\027" then
              ((case ver of
                  TomlConfig.V1_1 => CharBuf.pushString (buf, "\\e")
                | TomlConfig.V1_0 => CharBuf.pushString (buf, "\\u001B"));
               loop (i + 1, 0))
            else if ord < 0x20 orelse ord = 0x7F then
              (CharBuf.pushString (buf, "\\u" ^ hex4 ord); loop (i + 1, 0))
            else if ord < 0x80 then
              (CharBuf.pushChar (buf, c); loop (i + 1, 0))
            else
              case Utf8.decode (s, i) of
                SOME (_, len) =>
                  (CharBuf.pushSubstring (buf, Substring.substring (s, i, len));
                   loop (i + len, 0))
              | NONE => serErr ("E101", "ill-formed UTF-8 in string")
          end
      val () = loop (0, 0)
      val () = CharBuf.pushString (buf, "\"\"\"")
    in
      CharBuf.toString buf
    end

  fun formatStringWithStyle (ver : TomlConfig.version, nl : string, style : TomlLexer.string_style, s : string) : string =
    case style of
      TomlLexer.Basic => formatBasicString ver s
    | TomlLexer.Literal =>
        if canBeLiteralString s then "'" ^ s ^ "'"
        else formatBasicString ver s
    | TomlLexer.MultilineBasic => formatMultilineBasicString (ver, nl) s
    | TomlLexer.MultilineLiteral =>
        if canBeMultilineLiteral s then
          "'''" ^ nl ^ (if nl = "\n" then s else String.translate (fn #"\n" => nl | c => String.str c) s) ^ "'''"
        else formatMultilineBasicString (ver, nl) s

  fun formatAutoString (opts : TomlConfig.emit_config) (s : string) : string =
    let
      val hasNewline = CharVector.exists (fn c => c = #"\n") s
    in
      if #multilineStrings opts andalso hasNewline then
        formatMultilineBasicString (#version opts, #lineEnding opts) s
      else
        formatBasicString (#version opts) s
    end

  fun formatKey (s : string) : string =
    if isBareKey s then s
    else formatBasicString TomlConfig.V1_0 s

  fun formatKeyPart ({name, style} : TomlLexer.key_part) : string =
    case style of
      TomlLexer.BareKey => if isBareKey name then name else formatBasicString TomlConfig.V1_0 name
    | TomlLexer.BasicKey => formatBasicString TomlConfig.V1_0 name
    | TomlLexer.LiteralKey =>
        if canBeLiteralString name then "'" ^ name ^ "'"
        else formatBasicString TomlConfig.V1_0 name

  fun formatDottedKey (ks : string list) : string =
    String.concatWith "." (List.map formatKey ks)

  fun formatKeyParts (ks : TomlLexer.key_part list) : string =
    String.concatWith "." (List.map formatKeyPart ks)

  fun formatIntRadix (radix : TomlLexer.int_radix, v : IntInf.int) : string =
    let
      fun toAsciiSign s =
        if String.size s > 0 andalso String.sub (s, 0) = #"~" then
          "-" ^ String.extract (s, 1, NONE)
        else s
    in
      if IntInf.< (v, IntInf.fromInt 0) then
        toAsciiSign (IntInf.toString v)
      else
        case radix of
          TomlLexer.Decimal => toAsciiSign (IntInf.toString v)
        | TomlLexer.Hex => "0x" ^ IntInf.fmt StringCvt.HEX v
        | TomlLexer.Octal => "0o" ^ IntInf.fmt StringCvt.OCT v
        | TomlLexer.Binary => "0b" ^ IntInf.fmt StringCvt.BIN v
    end

  fun formatInt (v : IntInf.int) : string =
    formatIntRadix (TomlLexer.Decimal, v)

  fun formatFloat (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if Real.signBit x then "-inf" else "inf"
    else if Real.== (x, 0.0) then
      if Real.signBit x then "-0.0" else "0.0"
    else
      let
        val raw = Real.fmt (StringCvt.GEN (SOME 17)) x
        val norm = String.translate (fn #"~" => "-" | c => String.str c) raw
        val hasDotOrExp =
          CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") norm
      in
        if hasDotOrExp then norm else norm ^ ".0"
      end

  (* ---- Streaming TOML event writer ---- *)
  datatype wframe =
      WTopExpectVal
    | WArray of bool (* true = already wrote >= 1 element *)
    | WInline of bool * bool (* (wrote >= 1 entry, expecting val) *)

  type writer = {
    opts : TomlConfig.emit_config,
    sink : string -> unit,
    started : bool ref,
    finished : bool ref,
    pendingNl : bool ref,
    stack : wframe list ref
  }

  fun makeWriter (opts : TomlConfig.emit_config) (sink : string -> unit) : writer =
    {opts = opts, sink = sink, started = ref false, finished = ref false, pendingNl = ref false, stack = ref []}

  fun flushPendingNl (w : writer) : unit =
    if !(#pendingNl w) then
      (#sink w (#lineEnding (#opts w));
       #pendingNl w := false)
    else ()

  fun writeEvent (w : writer, ev : TomlLexer.event) : unit =
    let
      val nl = #lineEnding (#opts w)
      val out = #sink w
      val () = if !(#finished w) then serErr ("W001", "cannot write event after DocumentEnd") else ()

      fun beforeValue () =
        case !(#stack w) of
          WTopExpectVal :: rest => (#stack w := rest; true)
        | WArray hasElem :: rest =>
            (if hasElem then out ", " else ();
             #stack w := WArray true :: rest;
             false)
        | WInline (hasElem, true) :: rest =>
            (#stack w := WInline (hasElem, false) :: rest;
             false)
        | _ => serErr ("W002", "unexpected value event in current writer state")

      fun afterScalar (topVal : bool) =
        if topVal then #pendingNl w := true else ()
    in
      case ev of
        TomlLexer.DocumentStart =>
          if !(#started w) then serErr ("W003", "duplicate DocumentStart event")
          else #started w := true
      | TomlLexer.DocumentEnd =>
          if not (List.null (!(#stack w))) then serErr ("W004", "unclosed container at DocumentEnd")
          else (flushPendingNl w; #finished w := true)
      | TomlLexer.TableHeader ks =>
          if not (List.null (!(#stack w))) then serErr ("W005", "TableHeader only valid at top level")
          else if List.null ks then serErr ("W010", "empty key list in TableHeader")
          else (flushPendingNl w; out ("[" ^ formatKeyParts ks ^ "]"); #pendingNl w := true)
      | TomlLexer.ArrayTableHeader ks =>
          if not (List.null (!(#stack w))) then serErr ("W005", "ArrayTableHeader only valid at top level")
          else if List.null ks then serErr ("W010", "empty key list in ArrayTableHeader")
          else (flushPendingNl w; out ("[[" ^ formatKeyParts ks ^ "]]"); #pendingNl w := true)
      | TomlLexer.Key ks =>
          if List.null ks then serErr ("W010", "empty key list in Key event")
          else
            (case !(#stack w) of
               [] => (flushPendingNl w; out (formatKeyParts ks ^ " = "); #stack w := [WTopExpectVal])
             | WInline (hasElem, false) :: rest =>
                 (if hasElem then out ", " else ();
                  out (formatKeyParts ks ^ " = ");
                  #stack w := WInline (true, true) :: rest)
             | _ => serErr ("W006", "unexpected Key event in current writer state"))
      | TomlLexer.BoolVal b =>
          let val top = beforeValue ()
          in out (if b then "true" else "false"); afterScalar top end
      | TomlLexer.IntVal {value, radix, ...} =>
          let val top = beforeValue ()
          in out (formatIntRadix (radix, value)); afterScalar top end
      | TomlLexer.FloatVal {raw} =>
          if not (TomlLexer.isValidTomlFloatRaw raw) then
            serErr ("W011", "invalid TOML float literal in FloatVal: " ^ raw)
          else
            let val top = beforeValue ()
            in out raw; afterScalar top end
      | TomlLexer.StringVal {value, style} =>
          let val top = beforeValue ()
          in out (formatStringWithStyle (#version (#opts w), nl, style, value)); afterScalar top end
      | TomlLexer.TemporalVal t =>
          let val top = beforeValue ()
          in out (TomlDateTime.formatTemporal t); afterScalar top end
      | TomlLexer.ArrayStart =>
          let val top = beforeValue ()
          in
            out "[";
            if top then #stack w := WArray false :: WTopExpectVal :: !(#stack w)
            else #stack w := WArray false :: !(#stack w)
          end
      | TomlLexer.ArrayEnd =>
          (case !(#stack w) of
             WArray _ :: WTopExpectVal :: rest => (out "]"; #pendingNl w := true; #stack w := rest)
           | WArray _ :: rest => (out "]"; #stack w := rest)
           | _ => serErr ("W007", "unexpected ArrayEnd event"))
      | TomlLexer.InlineTableStart =>
          let val top = beforeValue ()
          in
            out "{";
            if top then #stack w := WInline (false, false) :: WTopExpectVal :: !(#stack w)
            else #stack w := WInline (false, false) :: !(#stack w)
          end
      | TomlLexer.InlineTableEnd =>
          (case !(#stack w) of
             WInline (_, false) :: WTopExpectVal :: rest => (out "}"; #pendingNl w := true; #stack w := rest)
           | WInline (_, false) :: rest => (out "}"; #stack w := rest)
           | _ => serErr ("W008", "unexpected InlineTableEnd event"))
      | TomlLexer.Comment {text, inline} =>
          let
            val () = validateCommentText false text
          in
            if inline andalso !(#pendingNl w) then
              (out (" #" ^ text ^ nl); #pendingNl w := false)
            else
              let
                val () = flushPendingNl w
                val inInline =
                  case !(#stack w) of
                    WInline _ :: _ => true
                  | _ => false
              in
                if inInline andalso #version (#opts w) = TomlConfig.V1_0 then
                  raise TomlPos.TomlError {
                    category = TomlPos.VersionError,
                    code = "V105",
                    message = "comments inside inline tables require TOML 1.1.0",
                    span = TomlPos.emptySpan,
                    context = NONE
                  }
                else
                  out ("#" ^ text ^ nl)
              end
          end
    end

  fun finishWriter (w : writer) : unit =
    if not (List.null (!(#stack w))) then
      serErr ("W009", "unfinished container when finishing TOML writer")
    else
      (flushPendingNl w; #finished w := true)
end
