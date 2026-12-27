(* Streaming XML 1.0 (Fifth Edition) and XML 1.1 (Second Edition) pull
   reader, pure incremental push decoder and symmetric streaming writer
   (docs/plans/lib/xml.md, M4/M5/M6/M8). *)
structure XmlStreamCore =
struct
  type ns_decl = {prefix : string option, uri : string}

  type raw_attr = {
    name : XmlName.qname,
    value : string,
    attrType : XmlDtd.attr_type,
    specified : bool
  }

  datatype event =
      XmlDecl of {
        version : XmlName.version,
        encoding : string option,
        standalone : bool option
      }
    | Doctype of {
        name : string,
        publicId : string option,
        systemId : string option,
        dtd : XmlDtd.dtd
      }
    | StartElement of {
        name : XmlName.qname,
        namespaces : ns_decl list,
        attributes : raw_attr list,
        empty : bool
      }
    | EndElement of XmlName.qname
    | Characters of {text : string, ignorable : bool, cdata : bool}
    | Comment of string
    | PI of {target : string, data : string}
    | UnexpandedEntity of string

  type write_options = {
    version : XmlName.version,
    writeXmlDecl : bool,
    encoding : Encoding.scheme,
    emptyElementSyntax : bool
  }

  val defaultWriteOptions : write_options = {
    version = XmlName.V1_0,
    writeXmlDecl = false,
    encoding = Encoding.Utf8,
    emptyElementSyntax = true
  }

  (* ---- Shared serialization escaping & validation helpers ---- *)

  fun serError code msg =
    XmlPos.XmlError {
      category = XmlPos.Serialization,
      code = code,
      message = msg,
      span = XmlPos.emptySpan,
      context = NONE
    }

  fun hexRef cp = "&#x" ^ Int.fmt StringCvt.HEX cp ^ ";"

  fun isXml11SpecialEscape (ver, cp) =
    ver = XmlName.V1_1 andalso (XmlName.isRestrictedChar (XmlName.V1_1, cp) orelse cp = 0x85 orelse cp = 0x2028)

  fun validateTextChars (ver : XmlName.version, s : string) : unit =
    let
      val n = size s
      fun loop i =
        if i >= n then ()
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b < 0x80 then
              if XmlName.isChar (ver, b) then loop (i + 1)
              else raise serError "SER-CHAR" ("illegal XML character U+" ^ Int.fmt StringCvt.HEX b)
            else
              case Utf8.decode (s, i) of
                NONE => raise serError "SER-UTF8" "invalid UTF-8 string passed to XML serializer"
              | SOME (cp, len) =>
                  if XmlName.isChar (ver, cp) then loop (i + len)
                  else raise serError "SER-CHAR" ("illegal XML character U+" ^ Int.fmt StringCvt.HEX cp)
          end
    in
      loop 0
    end

  fun escapeTextWithState (ver : XmlName.version, escapeNonAscii : bool, initBrackets : int, s : string) : string * int =
    let
      val n = size s
      val acc = ref ([] : string list)
      fun emitSlice (a, b) = if b > a then acc := String.substring (s, a, b - a) :: !acc else ()
      fun emit t = acc := t :: !acc
      fun loop (i, seg, brackets) =
        if i >= n then
          if seg = 0 andalso null (!acc) then (s, brackets)
          else (emitSlice (seg, n); (String.concat (List.rev (!acc)), brackets))
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b < 0x80 then
              if b >= 0x20 andalso b < 0x7F andalso b <> 0x3C andalso b <> 0x26 andalso b <> 0x5D andalso (b <> 0x3E orelse brackets < 2) then
                loop (i + 1, seg, 0)
              else if b = 0x3C then (* < *)
                (emitSlice (seg, i); emit "&lt;"; loop (i + 1, i + 1, 0))
              else if b = 0x26 then (* & *)
                (emitSlice (seg, i); emit "&amp;"; loop (i + 1, i + 1, 0))
              else if b = 0x0D then (* \r *)
                (emitSlice (seg, i); emit "&#xD;"; loop (i + 1, i + 1, 0))
              else if b = 0x5D then (* ] *)
                loop (i + 1, seg, if brackets >= 2 then 2 else brackets + 1)
              else if b = 0x3E andalso brackets >= 2 then
                (emitSlice (seg, i); emit "&gt;"; loop (i + 1, i + 1, 0))
              else if not (XmlName.isChar (ver, b)) then
                raise serError "SER-CHAR" ("illegal XML character U+" ^ Int.fmt StringCvt.HEX b)
              else if isXml11SpecialEscape (ver, b) then
                (emitSlice (seg, i); emit (hexRef b); loop (i + 1, i + 1, 0))
              else
                loop (i + 1, seg, 0)
            else
              case Utf8.decode (s, i) of
                NONE => raise serError "SER-UTF8" "invalid UTF-8 string in text"
              | SOME (cp, len) =>
                  if not (XmlName.isChar (ver, cp)) then
                    raise serError "SER-CHAR" ("illegal XML character U+" ^ Int.fmt StringCvt.HEX cp)
                  else if escapeNonAscii orelse isXml11SpecialEscape (ver, cp) then
                    (emitSlice (seg, i); emit (hexRef cp); loop (i + len, i + len, 0))
                  else
                    loop (i + len, seg, 0)
          end
    in
      loop (0, 0, initBrackets)
    end

  fun escapeText (ver : XmlName.version, escapeNonAscii : bool, s : string) : string =
    #1 (escapeTextWithState (ver, escapeNonAscii, 0, s))

  fun escapeAttr (ver : XmlName.version, escapeNonAscii : bool, s : string) : string =
    let
      val n = size s
      val acc = ref ([] : string list)
      fun emitSlice (a, b) = if b > a then acc := String.substring (s, a, b - a) :: !acc else ()
      fun emit t = acc := t :: !acc
      fun loop (i, seg) =
        if i >= n then
          if seg = 0 andalso null (!acc) then s
          else (emitSlice (seg, n); String.concat (List.rev (!acc)))
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b < 0x80 then
              if b >= 0x20 andalso b < 0x7F andalso b <> 0x3C andalso b <> 0x26 andalso b <> 0x22 then
                loop (i + 1, seg)
              else if b = 0x3C then (emitSlice (seg, i); emit "&lt;"; loop (i + 1, i + 1))
              else if b = 0x26 then (emitSlice (seg, i); emit "&amp;"; loop (i + 1, i + 1))
              else if b = 0x22 then (emitSlice (seg, i); emit "&quot;"; loop (i + 1, i + 1))
              else if b = 0x09 then (emitSlice (seg, i); emit "&#x9;"; loop (i + 1, i + 1))
              else if b = 0x0A then (emitSlice (seg, i); emit "&#xA;"; loop (i + 1, i + 1))
              else if b = 0x0D then (emitSlice (seg, i); emit "&#xD;"; loop (i + 1, i + 1))
              else if not (XmlName.isChar (ver, b)) then
                raise serError "SER-CHAR" ("illegal XML character U+" ^ Int.fmt StringCvt.HEX b)
              else if isXml11SpecialEscape (ver, b) then
                (emitSlice (seg, i); emit (hexRef b); loop (i + 1, i + 1))
              else
                loop (i + 1, seg)
            else
              case Utf8.decode (s, i) of
                NONE => raise serError "SER-UTF8" "invalid UTF-8 string in attribute"
              | SOME (cp, len) =>
                  if not (XmlName.isChar (ver, cp)) then
                    raise serError "SER-CHAR" ("illegal XML character U+" ^ Int.fmt StringCvt.HEX cp)
                  else if escapeNonAscii orelse isXml11SpecialEscape (ver, cp) then
                    (emitSlice (seg, i); emit (hexRef cp); loop (i + len, i + len))
                  else
                    loop (i + len, seg)
          end
    in
      loop (0, 0)
    end

  fun validateRawChars (ver : XmlName.version, s : string) : unit =
    let
      val n = size s
      fun loop i =
        if i >= n then ()
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b < 0x80 then
              if XmlName.isChar (ver, b) andalso not (XmlName.isRestrictedChar (ver, b)) then loop (i + 1)
              else raise serError "SER-CHAR" ("illegal raw XML character U+" ^ Int.fmt StringCvt.HEX b)
            else
              case Utf8.decode (s, i) of
                NONE => raise serError "SER-UTF8" "invalid UTF-8 string passed to XML serializer"
              | SOME (cp, len) =>
                  if XmlName.isChar (ver, cp) andalso not (XmlName.isRestrictedChar (ver, cp)) then loop (i + len)
                  else raise serError "SER-CHAR" ("illegal raw XML character U+" ^ Int.fmt StringCvt.HEX cp)
          end
    in
      loop 0
    end

  fun validateEncName (e : string) : unit =
    if XmlInput.isValidEncName e then ()
    else raise serError "SER-ENCODING" ("invalid XML encoding name '" ^ e ^ "'")

  fun quoteLiteral (ver : XmlName.version, s : string) : string =
    let
      val () = validateRawChars (ver, s)
    in
      if not (CharVector.exists (fn c => c = #"\"") s) then "\"" ^ s ^ "\""
      else if not (CharVector.exists (fn c => c = #"'") s) then "'" ^ s ^ "'"
      else raise serError "SER-LITERAL" "literal contains both '\"' and '''"
    end

  fun quotePubid (p : string) : string =
    let
      val () =
        if CharVector.all XmlDtdParse.isPubidChar p then ()
        else raise serError "SER-PUBID" "illegal character in DOCTYPE public identifier"
    in
      if not (CharVector.exists (fn c => c = #"\"") p) then "\"" ^ p ^ "\""
      else if not (CharVector.exists (fn c => c = #"'") p) then "'" ^ p ^ "'"
      else raise serError "SER-PUBID" "public identifier contains both '\"' and '''"
    end

  fun validateComment (ver : XmlName.version, body : string) : unit =
    let
      val () = validateRawChars (ver, body)
      val n = size body
      fun check i =
        if i >= n then ()
        else if String.sub (body, i) = #"-" then
          if i + 1 = n then raise serError "SER-COMMENT" "XML comment cannot end with '-'"
          else if String.sub (body, i + 1) = #"-" then
            raise serError "SER-COMMENT" "XML comment cannot contain '--'"
          else check (i + 1)
        else check (i + 1)
    in
      check 0
    end

  fun validatePI (ver : XmlName.version, target : string, data : string) : unit =
    let
      val () =
        if not (XmlName.isName target) then
          raise serError "SER-PI" ("invalid PI target '" ^ target ^ "'")
        else if Ascii.eqIgnoreCase (target, "xml") then
          raise serError "SER-PI" "PI target 'xml' is reserved"
        else ()
      val () = validateRawChars (ver, data)
      val () =
        if String.isSubstring "?>" data then
          raise serError "SER-PI" "PI data cannot contain '?>'"
        else ()
    in () end

  fun validateQName (q : XmlName.qname) : string =
    let
      val qstr = XmlName.qualifiedName q
    in
      case #prefix q of
        SOME p =>
          if XmlName.isNCName p andalso XmlName.isNCName (#localName q) then qstr
          else raise serError "SER-NAME" ("invalid prefixed QName '" ^ qstr ^ "'")
      | NONE =>
          if XmlName.isName (#localName q) then qstr
          else raise serError "SER-NAME" ("invalid XML name '" ^ qstr ^ "'")
    end

  (* ---- Pure incremental parser state ---- *)

  datatype doc_phase =
      PhaseProlog
    | PhaseContent
    | PhaseEpilog

  datatype doctype_sub =
      DtOuter of char option
    | DtSubNormal
    | DtSubDecl of char option
    | DtSubComment
    | DtSubPI

  datatype lex_mode =
      LexNormal
    | LexLt
    | LexBang of string
    | LexStartTag of {accRev : string list, len : int, quote : char option}
    | LexEndTag of {accRev : string list, len : int}
    | LexComment of {accRev : string list, len : int}
    | LexPI of {accRev : string list, len : int}
    | LexCData
    | LexRef of {accRev : string list, len : int}
    | LexDoctype of {accRev : string list, len : int, sub : doctype_sub}

  type ns_scope = {
    defaultNs : string option,
    prefixes : string option XmlMap.map
  }

  type open_elem = {
    rawName : string,
    qname : XmlName.qname,
    nsScope : ns_scope,
    elemDecl : XmlDtdCore.elem_decl option,
    dfaState : int
  }

  type ent_frame = {
    name : string,
    text : string,
    idx : int,
    ver : XmlName.version,
    startDepth : int,
    baseUri : string option
  }

  type push_decoder = {
    cfg : XmlConfig.config,
    input : XmlInput.stream,
    headerDone : bool,
    docVer : XmlName.version,
    standalone : bool option,
    phase : doc_phase,
    sawDoctype : bool,
    doctypeName : string option,
    dtd : XmlDtdCore.dtd_data,
    elemStack : open_elem list,
    elemDepth : int,
    nsScope : ns_scope,
    entStack : ent_frame list,
    entDepth : int,
    buf : string,
    idx : int,
    pos : XmlPos.pos,
    tokStart : XmlPos.pos,
    mode : lex_mode,
    pendingTextRev : string list,
    pendingTextLen : int,
    pendingTextStart : XmlPos.pos option,
    pendingTextCdata : bool,
    pendingTextIgnorable : bool,
    seenIds : unit XmlMap.map,
    pendingIdRefs : (string * XmlPos.span) list,
    expCount : int,
    expBytes : int,
    fragmentMode : bool,
    finished : bool
  }

  val initialNsScope : ns_scope = {
    defaultNs = NONE,
    prefixes = XmlMap.insert (XmlMap.empty, "xml", SOME XmlName.xmlNamespace)
  }

  fun mkDecoder (cfg : XmlConfig.config, fragMode : bool) : push_decoder = {
    cfg = cfg,
    input = XmlInput.init {
      kind = if fragMode then XmlInput.ExtDecl else XmlInput.DocDecl,
      vmode = XmlConfig.versionModeOf cfg,
      transportEnc = XmlConfig.encodingOf cfg,
      source = XmlConfig.sourceNameOf cfg,
      stack = [],
      maxInputBytes = Option.map IntInf.fromInt (#maxInputBytes (XmlConfig.limitsOf cfg))
    },
    headerDone = false,
    docVer = XmlName.V1_0,
    standalone = NONE,
    phase = if fragMode then PhaseContent else PhaseProlog,
    sawDoctype = false,
    doctypeName = NONE,
    dtd = XmlDtdCore.emptyData,
    elemStack = [],
    elemDepth = 0,
    nsScope = initialNsScope,
    entStack = [],
    entDepth = 0,
    buf = "",
    idx = 0,
    pos = XmlPos.start,
    tokStart = XmlPos.start,
    mode = LexNormal,
    pendingTextRev = [],
    pendingTextLen = 0,
    pendingTextStart = NONE,
    pendingTextCdata = false,
    pendingTextIgnorable = false,
    seenIds = XmlMap.empty,
    pendingIdRefs = [],
    expCount = 0,
    expBytes = 0,
    fragmentMode = fragMode,
    finished = false
  }

  fun pushDecoder cfg = mkDecoder (cfg, false)

  fun entityNamesOf (st : push_decoder) =
    List.map #name (#entStack st)

  fun curVerOf (st : push_decoder) =
    case #entStack st of
      [] => #docVer st
    | f :: _ => #ver f

  fun curBaseOf (st : push_decoder) =
    case #entStack st of
      [] => XmlConfig.baseUriOf (#cfg st)
    | f :: _ => #baseUri f

  fun curEntFloor (st : push_decoder) =
    case #entStack st of
      [] => 0
    | f :: _ => #startDepth f

  fun raiseErr (st : push_decoder, cat, code, msg, spStart, spEnd) =
    raise XmlPos.XmlError {
      category = cat,
      code = code,
      message = msg,
      span = {source = XmlConfig.sourceNameOf (#cfg st), startPos = spStart, endPos = spEnd},
      context =
        case entityNamesOf st of
          [] => NONE
        | xs => SOME ("in entity " ^ String.concatWith " -> " xs)
    }

  fun advancePos (p : XmlPos.pos, s : string, a : int, b : int) : XmlPos.pos =
    if a >= b then p
    else
      let
        fun loop (i, line, col) =
          if i >= b then
            {byteOffset = IntInf.+ (#byteOffset p, IntInf.fromInt (b - a)),
             bitOffset = 0,
             line = line, column = col}
          else
            let val byte = Char.ord (String.sub (s, i))
            in
              if byte = 0x0A then loop (i + 1, line + 1, 1)
              else if byte < 0x80 then loop (i + 1, line, col + 1)
              else if byte >= 0xC0 then loop (i + 1, line, col + 1)
              else loop (i + 1, line, col) (* UTF-8 continuation byte *)
            end
      in
        loop (a, #line p, #column p)
      end

  fun isAllXmlSpace (s : string) : bool =
    let
      val n = size s
      fun loop i =
        if i >= n then true
        else
          let val c = String.sub (s, i)
          in (c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") andalso loop (i + 1) end
    in
      loop 0
    end

  fun checkTokenLimit (st : push_decoder, newLen : int) =
    case #maxTokenBytes (XmlConfig.limitsOf (#cfg st)) of
      SOME lim =>
        if newLen > lim then
          raiseErr (st, XmlPos.Limit, "LIMIT-TOKEN-BYTES",
            "XML token length exceeded maxTokenBytes limit", #tokStart st, #pos st)
        else ()
    | NONE => ()

  (* Update helpers for push_decoder *)
  fun withBuf (st : push_decoder, buf, idx, pos, mode) : push_decoder = {
    cfg = #cfg st, input = #input st, headerDone = #headerDone st,
    docVer = #docVer st, standalone = #standalone st, phase = #phase st,
    sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
    elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
    entStack = #entStack st, entDepth = #entDepth st,
    buf = buf, idx = idx, pos = pos, tokStart = #tokStart st, mode = mode,
    pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
    pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
    pendingTextIgnorable = #pendingTextIgnorable st,
    seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
    expCount = #expCount st, expBytes = #expBytes st,
    fragmentMode = #fragmentMode st, finished = #finished st
  }

  (* Step an active stream (either top of entStack or main buf).
     We represent the currently active buffer uniformly! *)
  fun activeBuffer (st : push_decoder) : string * int * bool =
    case #entStack st of
      [] => (#buf st, #idx st, false)
    | f :: _ => (#text f, #idx f, true)

  fun setActiveIdx (st : push_decoder, newIdx : int, newPos : XmlPos.pos, newMode : lex_mode) : push_decoder =
    case #entStack st of
      [] => withBuf (st, #buf st, newIdx, newPos, newMode)
    | f :: rest =>
        let
          val f' : ent_frame = {
            name = #name f, text = #text f, idx = newIdx,
            ver = #ver f, startDepth = #startDepth f, baseUri = #baseUri f
          }
        in
          {cfg = #cfg st, input = #input st, headerDone = #headerDone st,
           docVer = #docVer st, standalone = #standalone st, phase = #phase st,
           sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
           elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
           entStack = f' :: rest, entDepth = #entDepth st,
           buf = #buf st, idx = #idx st, pos = #pos st, tokStart = #tokStart st, mode = newMode,
           pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
           pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
           pendingTextIgnorable = #pendingTextIgnorable st,
           seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
           expCount = #expCount st, expBytes = #expBytes st,
           fragmentMode = #fragmentMode st, finished = #finished st}
        end

  fun setActiveTokStart (st : push_decoder, tokStart : XmlPos.pos) : push_decoder =
    {cfg = #cfg st, input = #input st, headerDone = #headerDone st,
     docVer = #docVer st, standalone = #standalone st, phase = #phase st,
     sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
     elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
     entStack = #entStack st, entDepth = #entDepth st,
     buf = #buf st, idx = #idx st, pos = #pos st, tokStart = tokStart, mode = #mode st,
     pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
     pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
     pendingTextIgnorable = #pendingTextIgnorable st,
     seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
     expCount = #expCount st, expBytes = #expBytes st,
     fragmentMode = #fragmentMode st, finished = #finished st}

  fun flushPendingText (st : push_decoder, evsRev : (event * XmlPos.span) list)
      : push_decoder * (event * XmlPos.span) list =
    case #pendingTextRev st of
      [] => (st, evsRev)
    | parts =>
        let
          val txt = String.concat (List.rev parts)
          val spStart = case #pendingTextStart st of SOME p => p | NONE => #pos st
          val sp : XmlPos.span = {source = XmlConfig.sourceNameOf (#cfg st), startPos = spStart, endPos = #pos st}
          val ev = Characters {text = txt, ignorable = #pendingTextIgnorable st, cdata = #pendingTextCdata st}
          val st' = {
            cfg = #cfg st, input = #input st, headerDone = #headerDone st,
            docVer = #docVer st, standalone = #standalone st, phase = #phase st,
            sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
            elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
            entStack = #entStack st, entDepth = #entDepth st,
            buf = #buf st, idx = #idx st, pos = #pos st, tokStart = #tokStart st, mode = #mode st,
            pendingTextRev = [], pendingTextLen = 0, pendingTextStart = NONE,
            pendingTextCdata = false, pendingTextIgnorable = false,
            seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
            expCount = #expCount st, expBytes = #expBytes st,
            fragmentMode = #fragmentMode st, finished = #finished st
          }
        in
          if size txt = 0 then (st', evsRev) else (st', (ev, sp) :: evsRev)
        end

  (* Emit text chunk inside element content, enforcing DTD content-model rules
     (EMPTY, ChildrenSpec ignorable whitespace, standalone="yes") and XML 1.1
     normalization checking. *)
  fun emitText (st : push_decoder, txt : string, isCdata : bool, fromCharRef : bool,
                spStart : XmlPos.pos, spEnd : XmlPos.pos, evsRev : (event * XmlPos.span) list)
      : push_decoder * (event * XmlPos.span) list =
    if size txt = 0 then (st, evsRev)
    else
      let
        val cfg = #cfg st
        val validating = XmlConfig.validationOf cfg = XmlConfig.Validating
        val ver = curVerOf st
        val () =
          if not fromCharRef then
            XmlDtdParse.checkFullNormalization (XmlConfig.checkNormalizationOf cfg, ver, txt,
              XmlConfig.sourceNameOf cfg, spStart, entityNamesOf st)
          else ()
        val isWs = isAllXmlSpace txt
        val ignorable =
          case #elemStack st of
            [] =>
              if #fragmentMode st then false
              else if isCdata orelse fromCharRef orelse not isWs then
                raiseErr (st, XmlPos.WellFormedness, "WFC-PROLOG-TEXT",
                  "character data is not allowed outside the root element", spStart, spEnd)
              else true
          | top :: _ =>
              (case #elemDecl top of
                 NONE => false
               | SOME decl =>
                   (case #spec decl of
                      XmlDtdCore.EmptySpec =>
                        if validating then
                          raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                            "character data is not allowed inside EMPTY element '" ^ #rawName top ^ "'",
                            spStart, spEnd)
                        else false
                    | XmlDtdCore.ChildrenSpec _ =>
                        if isWs andalso not isCdata andalso not fromCharRef then
                          let
                            val () =
                              if validating andalso #standalone st = SOME true andalso #external decl then
                                raiseErr (st, XmlPos.Validity, "VC-STANDALONE",
                                  "standalone document has ignorable whitespace in externally declared element-only element '" ^
                                  #rawName top ^ "'", spStart, spEnd)
                              else ()
                          in true end
                        else if validating then
                          raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                            "non-whitespace text (or CDATA/char-ref) not allowed in element-only element '" ^
                            #rawName top ^ "'", spStart, spEnd)
                        else false
                    | _ => false))
      in
        if null (#elemStack st) andalso not (#fragmentMode st) then
          (* Prolog/epilog whitespace: valid, ignored by Infoset *)
          (st, evsRev)
        else if XmlConfig.coalesceTextOf cfg then
          let
            val newLen = #pendingTextLen st + size txt
            val () = checkTokenLimit (st, newLen)
            val st' = {
              cfg = #cfg st, input = #input st, headerDone = #headerDone st,
              docVer = #docVer st, standalone = #standalone st, phase = #phase st,
              sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
              elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
              entStack = #entStack st, entDepth = #entDepth st,
              buf = #buf st, idx = #idx st, pos = #pos st, tokStart = #tokStart st, mode = #mode st,
              pendingTextRev = txt :: #pendingTextRev st,
              pendingTextLen = newLen,
              pendingTextStart = case #pendingTextStart st of NONE => SOME spStart | x => x,
              pendingTextCdata = #pendingTextCdata st orelse isCdata,
              pendingTextIgnorable =
                case #pendingTextRev st of
                  [] => ignorable
                | _ => #pendingTextIgnorable st andalso ignorable,
              seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
              expCount = #expCount st, expBytes = #expBytes st,
              fragmentMode = #fragmentMode st, finished = #finished st
            }
          in
            (st', evsRev)
          end
        else
          let
            val sp : XmlPos.span = {source = XmlConfig.sourceNameOf cfg, startPos = spStart, endPos = spEnd}
          in
            (st, (Characters {text = txt, ignorable = ignorable, cdata = isCdata}, sp) :: evsRev)
          end
      end

  (* Parse a complete start tag body (between '<' and '>'), updating namespaces,
     DTD validation, xml:id, and element stack. *)
  fun handleStartTag (st0 : push_decoder, body : string, spStart : XmlPos.pos, spEnd : XmlPos.pos,
                      evsRev0 : (event * XmlPos.span) list)
      : push_decoder * (event * XmlPos.span) list =
    let
      val (st, evsRev1) = flushPendingText (st0, evsRev0)
      val cfg = #cfg st
      val validating = XmlConfig.validationOf cfg = XmlConfig.Validating
      val namespaces = XmlConfig.namespacesOf cfg
      val checkNsUris = XmlConfig.checkNamespaceUrisOf cfg
      val xmlIdEnabled = XmlConfig.xmlIdOf cfg
      val limits = XmlConfig.limitsOf cfg
      val ver = curVerOf st
      val dtd = #dtd st

      val () =
        if #phase st = PhaseEpilog andalso not (#fragmentMode st) then
          raiseErr (st, XmlPos.WellFormedness, "WFC-EXTRA-ROOT",
            "extra root element after document element closed", spStart, spEnd)
        else ()

      val n = size body
      val (isEmpty, endLimit) =
        if n > 0 andalso String.sub (body, n - 1) = #"/" then (true, n - 1)
        else (false, n)

      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun skipSp i = if i < endLimit andalso isSp (String.sub (body, i)) then skipSp (i + 1) else i

      fun readNameAt i =
        if i >= endLimit then
          raiseErr (st, XmlPos.WellFormedness, "WFC-STAG", "expected Name in start tag", spStart, spEnd)
        else
          case Utf8.decode (body, i) of
            NONE => raiseErr (st, XmlPos.Encoding, "ENC-UTF8", "invalid UTF-8 in start tag", spStart, spEnd)
          | SOME (cp, len) =>
              if not (XmlName.isNameStartChar cp) then
                raiseErr (st, XmlPos.WellFormedness, "WFC-STAG", "invalid NameStartChar in start tag", spStart, spEnd)
              else
                let
                  fun scan j =
                    if j >= endLimit then j
                    else
                      case Utf8.decode (body, j) of
                        NONE => raiseErr (st, XmlPos.Encoding, "ENC-UTF8", "invalid UTF-8 in name", spStart, spEnd)
                      | SOME (c, l) => if XmlName.isNameChar c then scan (j + l) else j
                  val jEnd = scan (i + len)
                  val nm = String.substring (body, i, jEnd - i)
                  val () =
                    XmlDtdParse.checkFullNormalization (XmlConfig.checkNormalizationOf cfg, ver, nm,
                      XmlConfig.sourceNameOf cfg, spStart, entityNamesOf st)
                in
                  (nm, jEnd)
                end

      val (rawElemName, iAfterName) = readNameAt 0

      (* Parse raw attributes *)
      fun readAttrs (i, count, seenRaw, accRev) =
        let val iSp = skipSp i
        in
          if iSp >= endLimit then List.rev accRev
          else if iSp = i then
            raiseErr (st, XmlPos.WellFormedness, "WFC-STAG-SPACE",
              "missing whitespace between attributes in start tag", spStart, spEnd)
          else
            let
              val () =
                case #maxAttributes limits of
                  SOME lim =>
                    if count + 1 > lim then
                      raiseErr (st, XmlPos.Limit, "LIMIT-ATTRIBUTES", "attribute count exceeded maxAttributes", spStart, spEnd)
                    else ()
                | NONE => ()
              val (aname, i1) = readNameAt iSp
              val () =
                case XmlMap.find (seenRaw, aname) of
                  SOME _ =>
                    raiseErr (st, XmlPos.WellFormedness, "WFC-UNIQUE-ATT-SPEC",
                      "duplicate attribute '" ^ aname ^ "' on element '" ^ rawElemName ^ "'", spStart, spEnd)
                | NONE => ()
              val i2 = skipSp i1
              val () =
                if i2 >= endLimit orelse String.sub (body, i2) <> #"=" then
                  raiseErr (st, XmlPos.WellFormedness, "WFC-STAG-EQ",
                    "expected '=' after attribute name '" ^ aname ^ "'", spStart, spEnd)
                else ()
              val i3 = skipSp (i2 + 1)
              val () =
                if i3 >= endLimit then
                  raiseErr (st, XmlPos.WellFormedness, "WFC-STAG-VAL",
                    "expected quoted value for attribute '" ^ aname ^ "'", spStart, spEnd)
                else ()
              val q = String.sub (body, i3)
              val () =
                if q <> #"\"" andalso q <> #"'" then
                  raiseErr (st, XmlPos.WellFormedness, "WFC-STAG-QUOTE",
                    "attribute value for '" ^ aname ^ "' must be quoted", spStart, spEnd)
                else ()
              fun scanVal j =
                if j >= endLimit then
                  raiseErr (st, XmlPos.WellFormedness, "WFC-STAG-VAL",
                    "unterminated attribute value for '" ^ aname ^ "'", spStart, spEnd)
                else
                  let val c = String.sub (body, j)
                  in
                    if c = q then (String.substring (body, i3 + 1, j - (i3 + 1)), j + 1)
                    else if c = #"<" then
                      raiseErr (st, XmlPos.WellFormedness, "WFC-NO-LT-IN-ATTVALUE",
                        "'<' is forbidden in attribute values", spStart, spEnd)
                    else scanVal (j + 1)
                  end
              val (rawVal, iNext) = scanVal (i3 + 1)
            in
              readAttrs (iNext, count + 1, XmlMap.insert (seenRaw, aname, ()), (aname, rawVal) :: accRev)
            end
        end

      val rawAttrs = readAttrs (iAfterName, 0, XmlMap.empty, [])

      (* Check element depth limit *)
      val newDepth = #elemDepth st + 1
      val () =
        case #maxElementDepth limits of
          SOME lim =>
            if newDepth > lim then
              raiseErr (st, XmlPos.Limit, "LIMIT-ELEMENT-DEPTH", "element nesting depth exceeded", spStart, spEnd)
            else ()
        | NONE => ()

      (* Validate root name vs DOCTYPE and parent content model *)
      val updatedElemStackParent =
        case #elemStack st of
          [] =>
            let
              val () =
                if validating andalso not (#fragmentMode st) then
                  case #doctypeName st of
                    NONE =>
                      raiseErr (st, XmlPos.Validity, "VC-ROOT-DOCTYPE",
                        "validating parser requires a DOCTYPE declaration", spStart, spEnd)
                  | SOME dtName =>
                      if dtName <> rawElemName then
                        raiseErr (st, XmlPos.Validity, "VC-ROOT-ELEMENT-TYPE",
                          "root element '" ^ rawElemName ^ "' does not match DOCTYPE '" ^ dtName ^ "'",
                          spStart, spEnd)
                      else ()
                else ()
            in [] end
        | top :: rest =>
            let
              val nextDfaState =
                if not validating then #dfaState top
                else
                  case #elemDecl top of
                    NONE => #dfaState top
                  | SOME pdecl =>
                      (case #spec pdecl of
                         XmlDtdCore.EmptySpec =>
                           raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                             "child element '" ^ rawElemName ^ "' not allowed in EMPTY element '" ^ #rawName top ^ "'",
                             spStart, spEnd)
                       | XmlDtdCore.AnySpec => #dfaState top
                       | XmlDtdCore.MixedSpec allowed =>
                           if List.exists (fn a => a = rawElemName) allowed then #dfaState top
                           else
                             raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                               "child element '" ^ rawElemName ^ "' not allowed in Mixed element '" ^ #rawName top ^ "'",
                               spStart, spEnd)
                       | XmlDtdCore.ChildrenSpec _ =>
                           (case #dfa pdecl of
                              NONE => #dfaState top
                            | SOME dfa =>
                                (case XmlDtdCore.stepDfa (dfa, #dfaState top, rawElemName) of
                                   SOME nextS => nextS
                                 | NONE =>
                                     raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                                       "unexpected child element '" ^ rawElemName ^ "' in '" ^ #rawName top ^ "'",
                                       spStart, spEnd))))
              val top' : open_elem = {
                rawName = #rawName top, qname = #qname top, nsScope = #nsScope top,
                elemDecl = #elemDecl top, dfaState = nextDfaState
              }
            in
              top' :: rest
            end

      val elemDeclOpt = XmlDtdCore.findElement (dtd, rawElemName)
      val () =
        if validating andalso not (isSome elemDeclOpt) then
          raiseErr (st, XmlPos.Validity, "VC-ELEM-DECLARED",
            "undeclared element '" ^ rawElemName ^ "'", spStart, spEnd)
        else ()

      val attlist = XmlDtdCore.findAttlist (dtd, rawElemName)
      val hasAttlist = XmlMap.size attlist > 0
      val expCountRef = ref (#expCount st)
      val expBytesRef = ref (#expBytes st)
      val seenIdsRef = ref (#seenIds st)
      val pendingIdRefsRef = ref (#pendingIdRefs st)
      val spHere : XmlPos.span = {source = XmlConfig.sourceNameOf cfg, startPos = spStart, endPos = spEnd}

      fun registerId (idVal : string) =
        case XmlMap.find (!seenIdsRef, idVal) of
          SOME _ =>
            raiseErr (st, XmlPos.Validity, "VC-ID-UNIQUE",
              "duplicate ID value '" ^ idVal ^ "'", spStart, spEnd)
        | NONE => seenIdsRef := XmlMap.insert (!seenIdsRef, idVal, ())

      (* Normalize specified attributes *)
      val allRawAttrs =
        if not hasAttlist andalso not validating then
          if null rawAttrs then []
          else
            List.map
              (fn (aname, rawVal) =>
                let
                  val isXmlIdAttr = xmlIdEnabled andalso aname = "xml:id"
                  val declaredType = if isXmlIdAttr then XmlDtdCore.Id else XmlDtdCore.CData
                  val (normVal, _, _) =
                    XmlDtdParse.normalizeAttrValue {
                      cfg = cfg, ver = ver, dtd = dtd, raw = rawVal, attrType = declaredType,
                      standalone = #standalone st, source = XmlConfig.sourceNameOf cfg,
                      pos = spStart, stack = entityNamesOf st,
                      expCount = expCountRef, expBytes = expBytesRef
                    }
                  val () =
                    if isXmlIdAttr then
                      if not (XmlName.isNCName normVal) then
                        raiseErr (st, XmlPos.Validity, "XMLID-INVALID",
                          "xml:id value '" ^ normVal ^ "' is not a valid NCName", spStart, spEnd)
                      else registerId normVal
                    else ()
                in
                  (aname, normVal, declaredType, true)
                end)
              rawAttrs
        else
          let
            val specMapRef = ref (XmlMap.empty : unit XmlMap.map)
            val normalizedSpecAttrs =
              List.map
                (fn (aname, rawVal) =>
                  let
                    val () = specMapRef := XmlMap.insert (!specMapRef, aname, ())
                    val defOpt = XmlMap.find (attlist, aname)
                    val isXmlIdAttr = xmlIdEnabled andalso aname = "xml:id"
                    val () =
                      if isXmlIdAttr then
                        case defOpt of
                          SOME def =>
                            if #attrType def <> XmlDtdCore.Id then
                              raiseErr (st, XmlPos.Validity, "XMLID-DECL-TYPE",
                                "xml:id attribute declared in DTD must have type ID", spStart, spEnd)
                            else ()
                        | NONE => ()
                      else ()
                    val declaredType =
                      if isXmlIdAttr then XmlDtdCore.Id
                      else
                        case defOpt of
                          SOME def => #attrType def
                        | NONE => XmlDtdCore.CData
                    val (normVal, nonCdataChanged, _) =
                      XmlDtdParse.normalizeAttrValue {
                        cfg = cfg, ver = ver, dtd = dtd, raw = rawVal, attrType = declaredType,
                        standalone = #standalone st, source = XmlConfig.sourceNameOf cfg,
                        pos = spStart, stack = entityNamesOf st,
                        expCount = expCountRef, expBytes = expBytesRef
                      }
                    val idRegisteredRef = ref false
                    val () =
                      if validating then
                        case defOpt of
                          NONE =>
                            raiseErr (st, XmlPos.Validity, "VC-ATTR-DECLARED",
                              "undeclared attribute '" ^ aname ^ "' on element '" ^ rawElemName ^ "'",
                              spStart, spEnd)
                        | SOME def =>
                            let
                              val () =
                                if #standalone st = SOME true andalso #external def andalso nonCdataChanged then
                                  raiseErr (st, XmlPos.Validity, "VC-STANDALONE",
                                    "standalone document relies on external ATTLIST normalization for '" ^ aname ^ "'",
                                    spStart, spEnd)
                                else ()
                              val () =
                                case #defaultDecl def of
                                  XmlDtdCore.Fixed fv =>
                                    if normVal <> fv then
                                      raiseErr (st, XmlPos.Validity, "VC-FIXED-ATTR",
                                        "attribute '" ^ aname ^ "' must equal #FIXED value '" ^ fv ^ "'",
                                        spStart, spEnd)
                                    else ()
                                | _ => ()
                              val () =
                                XmlDtdParse.validateAttrValueSyntax {
                                  dtd = dtd, attrType = #attrType def, value = normVal,
                                  namespaces = namespaces, checkRefs = true,
                                  source = XmlConfig.sourceNameOf cfg,
                                  pos = spStart, stack = entityNamesOf st
                                }
                              val () =
                                case #attrType def of
                                  XmlDtdCore.Id => (registerId normVal; idRegisteredRef := true)
                                | XmlDtdCore.IdRef => pendingIdRefsRef := (normVal, spHere) :: !pendingIdRefsRef
                                | XmlDtdCore.IdRefs =>
                                    List.app (fn tok => pendingIdRefsRef := (tok, spHere) :: !pendingIdRefsRef)
                                      (XmlDtdParse.splitSpaces normVal)
                                | _ => ()
                            in () end
                      else ()
                    val finalType = if isXmlIdAttr then XmlDtdCore.Id else declaredType
                    val () =
                      if isXmlIdAttr then
                        (* xml:id 1.0 section 4: check NCName & ID uniqueness when xmlId is active *)
                        if not (XmlName.isNCName normVal) then
                          raiseErr (st, XmlPos.Validity, "XMLID-INVALID",
                            "xml:id value '" ^ normVal ^ "' is not a valid NCName", spStart, spEnd)
                        else if not (!idRegisteredRef) then registerId normVal
                        else ()
                      else ()
                  in
                    (aname, normVal, finalType, true)
                  end)
                rawAttrs

            (* Synthesize DTD defaulted / #FIXED attributes and enforce #REQUIRED *)
            val totalAttrCountRef = ref (List.length normalizedSpecAttrs)
            fun accountDefaultAttr (aname, def : XmlDtdCore.attr_def, v : string) =
              let
                val nextCount = !totalAttrCountRef + 1
                val () = totalAttrCountRef := nextCount
                val () =
                  case #maxAttributes limits of
                    SOME lim =>
                      if nextCount > lim then
                        raiseErr (st, XmlPos.Limit, "LIMIT-ATTRIBUTES",
                          "attribute count (including DTD defaults) exceeded maxAttributes", spStart, spEnd)
                      else ()
                  | NONE => ()
                val added = size v
                val () =
                  case #maxExpandedBytes limits of
                    SOME lim =>
                      if added > lim - !expBytesRef then
                        raiseErr (st, XmlPos.Limit, "LIMIT-EXPANDED-BYTES",
                          "DTD default attribute expansion exceeded maxExpandedBytes", spStart, spEnd)
                      else expBytesRef := !expBytesRef + added
                  | NONE => expBytesRef := !expBytesRef + added
                val isXmlIdDef = xmlIdEnabled andalso aname = "xml:id"
                val () =
                  if isXmlIdDef then
                    if #attrType def <> XmlDtdCore.Id then
                      raiseErr (st, XmlPos.Validity, "XMLID-DECL-TYPE",
                        "xml:id attribute declared in DTD must have type ID", spStart, spEnd)
                    else if not (XmlName.isNCName v) then
                      raiseErr (st, XmlPos.Validity, "XMLID-INVALID",
                        "xml:id value '" ^ v ^ "' is not a valid NCName", spStart, spEnd)
                    else registerId v
                  else ()
              in () end

            val defaultedAttrs =
              if not hasAttlist then []
              else
                XmlMap.foldli
                  (fn (aname, def : XmlDtdCore.attr_def, acc) =>
                    case XmlMap.find (!specMapRef, aname) of
                      SOME _ => acc
                    | NONE =>
                        (case #defaultDecl def of
                           XmlDtdCore.Required =>
                             if validating then
                               raiseErr (st, XmlPos.Validity, "VC-REQUIRED-ATTR",
                                 "missing #REQUIRED attribute '" ^ aname ^ "' on element '" ^ rawElemName ^ "'",
                                 spStart, spEnd)
                             else acc
                         | XmlDtdCore.Implied => acc
                         | XmlDtdCore.Default v =>
                             let
                               val () = accountDefaultAttr (aname, def, v)
                               val () =
                                 if validating andalso #standalone st = SOME true andalso #external def then
                                   raiseErr (st, XmlPos.Validity, "VC-STANDALONE",
                                     "standalone document relies on external default attribute '" ^ aname ^ "'",
                                     spStart, spEnd)
                                 else ()
                               val () =
                                 if validating then
                                   (XmlDtdParse.validateAttrValueSyntax {
                                      dtd = dtd, attrType = #attrType def, value = v,
                                      namespaces = namespaces, checkRefs = true,
                                      source = XmlConfig.sourceNameOf cfg,
                                      pos = spStart, stack = entityNamesOf st
                                    };
                                    case #attrType def of
                                      XmlDtdCore.IdRef => pendingIdRefsRef := (v, spHere) :: !pendingIdRefsRef
                                    | XmlDtdCore.IdRefs =>
                                        List.app (fn tok => pendingIdRefsRef := (tok, spHere) :: !pendingIdRefsRef)
                                          (XmlDtdParse.splitSpaces v)
                                    | _ => ())
                                 else ()
                             in
                               (aname, v, #attrType def, false) :: acc
                             end
                         | XmlDtdCore.Fixed v =>
                             let
                               val () = accountDefaultAttr (aname, def, v)
                               val () =
                                 if validating andalso #standalone st = SOME true andalso #external def then
                                   raiseErr (st, XmlPos.Validity, "VC-STANDALONE",
                                     "standalone document relies on external #FIXED attribute '" ^ aname ^ "'",
                                     spStart, spEnd)
                                 else ()
                               val () =
                                 if validating then
                                   (XmlDtdParse.validateAttrValueSyntax {
                                      dtd = dtd, attrType = #attrType def, value = v,
                                      namespaces = namespaces, checkRefs = true,
                                      source = XmlConfig.sourceNameOf cfg,
                                      pos = spStart, stack = entityNamesOf st
                                    };
                                    case #attrType def of
                                      XmlDtdCore.IdRef => pendingIdRefsRef := (v, spHere) :: !pendingIdRefsRef
                                    | XmlDtdCore.IdRefs =>
                                        List.app (fn tok => pendingIdRefsRef := (tok, spHere) :: !pendingIdRefsRef)
                                          (XmlDtdParse.splitSpaces v)
                                    | _ => ())
                                 else ()
                             in
                               (aname, v, #attrType def, false) :: acc
                             end))
                  [] attlist
          in
            if null defaultedAttrs then normalizedSpecAttrs
            else normalizedSpecAttrs @ List.rev defaultedAttrs
          end

      (* Namespaces two-pass resolution *)
      val (newScope, elemQName, nsDecls, finalAttrs) =
        if not namespaces then
          let
            val eq : XmlName.qname = {uri = NONE, localName = rawElemName, prefix = NONE}
            val fas =
              List.map
                (fn (aname, v, ty, spec) =>
                  {name = {uri = NONE, localName = aname, prefix = NONE},
                   value = v, attrType = ty, specified = spec})
                allRawAttrs
          in
            (#nsScope st, eq, [], fas)
          end
        else
          let
            val uriSyntax = if #docVer st = XmlName.V1_1 then Uri.Rfc3987 else Uri.Rfc3986
            fun checkNsUri u =
              if checkNsUris andalso size u > 0 andalso not (Uri.isValid (uriSyntax, u)) then
                raiseErr (st, XmlPos.Namespace, "NSC-URI-SYNTAX",
                  "invalid namespace URI/IRI '" ^ u ^ "'", spStart, spEnd)
              else ()

            (* Pass 1: collect xmlns and xmlns:* declarations *)
            fun pass1 ([], defNs, prefMap, nsRev, ordRev) =
                  ({defaultNs = defNs, prefixes = prefMap} : ns_scope, List.rev nsRev, List.rev ordRev)
              | pass1 ((aname, v, ty, spec) :: rest, defNs, prefMap, nsRev, ordRev) =
                  if aname = "xmlns" then
                    let
                      val () =
                        if v = XmlName.xmlNamespace orelse v = XmlName.xmlnsNamespace then
                          raiseErr (st, XmlPos.Namespace, "NSC-RESERVED-URI",
                            "cannot bind default namespace to reserved URI '" ^ v ^ "'", spStart, spEnd)
                        else checkNsUri v
                      val defNs' = if size v = 0 then NONE else SOME v
                      val decl : ns_decl = {prefix = NONE, uri = v}
                    in
                      pass1 (rest, defNs', prefMap, decl :: nsRev, ordRev)
                    end
                  else if String.isPrefix "xmlns:" aname then
                    let
                      val p = String.extract (aname, 6, NONE)
                      val () =
                        if not (XmlName.isNCName p) then
                          raiseErr (st, XmlPos.Namespace, "NSC-PREFIX-NCNAME",
                            "namespace prefix '" ^ p ^ "' is not an NCName", spStart, spEnd)
                        else if p = "xmlns" then
                          raiseErr (st, XmlPos.Namespace, "NSC-RESERVED-XMLNS",
                            "prefix 'xmlns' must not be declared", spStart, spEnd)
                        else if p = "xml" then
                          if v <> XmlName.xmlNamespace then
                            raiseErr (st, XmlPos.Namespace, "NSC-RESERVED-XML",
                              "prefix 'xml' may only be bound to '" ^ XmlName.xmlNamespace ^ "'",
                              spStart, spEnd)
                          else ()
                        else if v = XmlName.xmlNamespace orelse v = XmlName.xmlnsNamespace then
                          raiseErr (st, XmlPos.Namespace, "NSC-RESERVED-URI",
                            "prefix '" ^ p ^ "' cannot be bound to reserved URI '" ^ v ^ "'",
                            spStart, spEnd)
                        else if size v = 0 then
                          if #docVer st = XmlName.V1_0 then
                            raiseErr (st, XmlPos.Namespace, "NSC-NS10-UNDECLARE",
                              "Namespaces 1.0 forbids undeclaring prefix '" ^ p ^ "' with empty URI",
                              spStart, spEnd)
                          else ()
                        else checkNsUri v
                      val binding = if size v = 0 then NONE else SOME v
                      val prefMap' = XmlMap.insert (prefMap, p, binding)
                      val decl : ns_decl = {prefix = SOME p, uri = v}
                    in
                      pass1 (rest, defNs, prefMap', decl :: nsRev, ordRev)
                    end
                  else
                    pass1 (rest, defNs, prefMap, nsRev, (aname, v, ty, spec) :: ordRev)

            val (scope', nsDecls, ordRawAttrs) =
              pass1 (allRawAttrs, #defaultNs (#nsScope st), #prefixes (#nsScope st), [], [])

            fun lookupPrefix p =
              if p = "xmlns" then
                raiseErr (st, XmlPos.Namespace, "NSC-RESERVED-XMLNS",
                  "prefix 'xmlns' cannot be used on elements or attributes", spStart, spEnd)
              else
                case XmlMap.find (#prefixes scope', p) of
                  SOME (SOME u) => u
                | _ =>
                    raiseErr (st, XmlPos.Namespace, "NSC-PREFIX-DECLARED",
                      "undeclared namespace prefix '" ^ p ^ "'", spStart, spEnd)

            (* Pass 2: expand element QName and ordinary attribute QNames *)
            val elemQ =
              case XmlName.splitQName rawElemName of
                NONE =>
                  raiseErr (st, XmlPos.Namespace, "NSC-QNAME",
                    "element name '" ^ rawElemName ^ "' is not a valid QName", spStart, spEnd)
              | SOME (NONE, loc) =>
                  {uri = #defaultNs scope', localName = loc, prefix = NONE}
              | SOME (SOME p, loc) =>
                  {uri = SOME (lookupPrefix p), localName = loc, prefix = SOME p}

            fun expandAttrs ([], seenExp, accRev) = List.rev accRev
              | expandAttrs ((aname, v, ty, spec) :: rest, seenExp, accRev) =
                  let
                    val aq : XmlName.qname =
                      case XmlName.splitQName aname of
                        NONE =>
                          raiseErr (st, XmlPos.Namespace, "NSC-QNAME",
                            "attribute name '" ^ aname ^ "' is not a valid QName", spStart, spEnd)
                      | SOME (NONE, loc) =>
                          {uri = NONE, localName = loc, prefix = NONE}
                      | SOME (SOME p, loc) =>
                          {uri = SOME (lookupPrefix p), localName = loc, prefix = SOME p}
                    val expKey =
                      (case #uri aq of SOME u => "1:" ^ u | NONE => "0:") ^ "\000" ^ #localName aq
                    val () =
                      case XmlMap.find (seenExp, expKey) of
                        SOME _ =>
                          raiseErr (st, XmlPos.Namespace, "NSC-ATTRS-UNIQUE",
                            "duplicate expanded attribute name '{" ^
                            (case #uri aq of SOME u => u | NONE => "") ^ "}" ^ #localName aq ^ "'",
                            spStart, spEnd)
                      | NONE => ()
                    val ra : raw_attr = {name = aq, value = v, attrType = ty, specified = spec}
                  in
                    expandAttrs (rest, XmlMap.insert (seenExp, expKey, ()), ra :: accRev)
                  end

            val fas = expandAttrs (ordRawAttrs, XmlMap.empty, [])
          in
            (scope', elemQ, nsDecls, fas)
          end

      (* If empty element <e/>, validate empty content immediately! *)
      val () =
        if isEmpty andalso validating then
          case elemDeclOpt of
            SOME decl =>
              (case #spec decl of
                 XmlDtdCore.ChildrenSpec _ =>
                   (case #dfa decl of
                      SOME dfa =>
                        if XmlDtdCore.isAccepting (dfa, 0) then ()
                        else
                          raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                            "empty element '" ^ rawElemName ^ "' does not satisfy content model",
                            spStart, spEnd)
                    | NONE => ())
               | _ => ())
          | NONE => ()
        else ()

      val startEv = StartElement {name = elemQName, namespaces = nsDecls, attributes = finalAttrs, empty = isEmpty}
      val evsRev2 =
        if isEmpty then (EndElement elemQName, spHere) :: (startEv, spHere) :: evsRev1
        else (startEv, spHere) :: evsRev1

      val (nextStack, nextDepth, nextScope, nextPhase) =
        if isEmpty then
          let
            val ph =
              if null updatedElemStackParent andalso not (#fragmentMode st) then PhaseEpilog
              else PhaseContent
          in
            (updatedElemStackParent, #elemDepth st, #nsScope st, ph)
          end
        else
          let
            val frame : open_elem = {
              rawName = rawElemName, qname = elemQName, nsScope = #nsScope st,
              elemDecl = elemDeclOpt, dfaState = 0
            }
          in
            (frame :: updatedElemStackParent, #elemDepth st + 1, newScope, PhaseContent)
          end

      val st' : push_decoder = {
        cfg = #cfg st, input = #input st, headerDone = #headerDone st,
        docVer = #docVer st, standalone = #standalone st, phase = nextPhase,
        sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
        elemStack = nextStack, elemDepth = nextDepth, nsScope = nextScope,
        entStack = #entStack st, entDepth = #entDepth st,
        buf = #buf st, idx = #idx st, pos = #pos st, tokStart = #tokStart st, mode = LexNormal,
        pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
        pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
        pendingTextIgnorable = #pendingTextIgnorable st,
        seenIds = !seenIdsRef, pendingIdRefs = !pendingIdRefsRef,
        expCount = !expCountRef, expBytes = !expBytesRef,
        fragmentMode = #fragmentMode st, finished = #finished st
      }
    in
      (st', evsRev2)
    end

  fun handleEndTag (st0 : push_decoder, body : string, spStart : XmlPos.pos, spEnd : XmlPos.pos,
                    evsRev0 : (event * XmlPos.span) list)
      : push_decoder * (event * XmlPos.span) list =
    let
      val (st, evsRev1) = flushPendingText (st0, evsRev0)
      val cfg = #cfg st
      val validating = XmlConfig.validationOf cfg = XmlConfig.Validating
      val n = size body
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun trimEnd i = if i > 0 andalso isSp (String.sub (body, i - 1)) then trimEnd (i - 1) else i
      val nameEnd = trimEnd n
      val rawName = String.substring (body, 0, nameEnd)
      val () =
        if not (XmlName.isName rawName) then
          raiseErr (st, XmlPos.WellFormedness, "WFC-ETAG",
            "invalid end-tag name '" ^ rawName ^ "'", spStart, spEnd)
        else ()
    in
      case #elemStack st of
        [] =>
          raiseErr (st, XmlPos.WellFormedness, "WFC-ETAG-MISMATCH",
            "unexpected closing tag '</" ^ rawName ^ ">' with no open element", spStart, spEnd)
      | top :: rest =>
          let
            val () =
              if #elemDepth st <= curEntFloor st then
                raiseErr (st, XmlPos.WellFormedness, "WFC-ENTITY-BALANCE",
                  "end tag '</" ^ rawName ^ ">' closes element opened outside entity", spStart, spEnd)
              else if #rawName top <> rawName then
                raiseErr (st, XmlPos.WellFormedness, "WFC-ETAG-MISMATCH",
                  "mismatched closing tag '</" ^ rawName ^ ">' for '<" ^ #rawName top ^ ">'", spStart, spEnd)
              else ()
            val () =
              if validating then
                case #elemDecl top of
                  SOME decl =>
                    (case #spec decl of
                       XmlDtdCore.ChildrenSpec _ =>
                         (case #dfa decl of
                            SOME dfa =>
                              if XmlDtdCore.isAccepting (dfa, #dfaState top) then ()
                              else
                                raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                                  "element '" ^ rawName ^ "' ended prematurely (incomplete content model)",
                                  spStart, spEnd)
                          | NONE => ())
                     | _ => ())
                | NONE => ()
              else ()
            val sp : XmlPos.span = {source = XmlConfig.sourceNameOf cfg, startPos = spStart, endPos = spEnd}
            val nextPhase =
              if null rest andalso not (#fragmentMode st) then PhaseEpilog else PhaseContent
            val st' : push_decoder = {
              cfg = #cfg st, input = #input st, headerDone = #headerDone st,
              docVer = #docVer st, standalone = #standalone st, phase = nextPhase,
              sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
              elemStack = rest, elemDepth = #elemDepth st - 1, nsScope = #nsScope top,
              entStack = #entStack st, entDepth = #entDepth st,
              buf = #buf st, idx = #idx st, pos = #pos st, tokStart = #tokStart st, mode = LexNormal,
              pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
              pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
              pendingTextIgnorable = #pendingTextIgnorable st,
              seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
              expCount = #expCount st, expBytes = #expBytes st,
              fragmentMode = #fragmentMode st, finished = #finished st
            }
          in
            (st', (EndElement (#qname top), sp) :: evsRev1)
          end
    end

  fun handleComment (st0 : push_decoder, body : string, spStart : XmlPos.pos, spEnd : XmlPos.pos,
                     evsRev0 : (event * XmlPos.span) list)
      : push_decoder * (event * XmlPos.span) list =
    let
      val (st, evsRev1) = flushPendingText (st0, evsRev0)
      val cfg = #cfg st
      val n = size body
      val () =
        if n > 0 andalso String.sub (body, n - 1) = #"-" then
          raiseErr (st, XmlPos.WellFormedness, "WFC-COMMENT",
            "XML comment cannot end with '--->'", spStart, spEnd)
        else if String.isSubstring "--" body then
          raiseErr (st, XmlPos.WellFormedness, "WFC-COMMENT",
            "'--' is forbidden inside XML comments", spStart, spEnd)
        else ()
      val () =
        if XmlConfig.validationOf cfg = XmlConfig.Validating then
          case #elemStack st of
            top :: _ =>
              (case #elemDecl top of
                 SOME decl =>
                   if #spec decl = XmlDtdCore.EmptySpec then
                     raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                       "comment is not allowed inside EMPTY element '" ^ #rawName top ^ "'",
                       spStart, spEnd)
                   else ()
               | NONE => ())
          | [] => ()
        else ()
      val sp : XmlPos.span = {source = XmlConfig.sourceNameOf cfg, startPos = spStart, endPos = spEnd}
      val evsRev2 = if XmlConfig.reportCommentsOf cfg then (Comment body, sp) :: evsRev1 else evsRev1
    in
      (st, evsRev2)
    end

  fun handlePI (st0 : push_decoder, body : string, spStart : XmlPos.pos, spEnd : XmlPos.pos,
                evsRev0 : (event * XmlPos.span) list)
      : push_decoder * (event * XmlPos.span) list =
    let
      val (st, evsRev1) = flushPendingText (st0, evsRev0)
      val cfg = #cfg st
      val n = size body
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun findSp i = if i >= n orelse isSp (String.sub (body, i)) then i else findSp (i + 1)
      val tEnd = findSp 0
      val target = String.substring (body, 0, tEnd)
      val () =
        if not (XmlName.isName target) then
          raiseErr (st, XmlPos.WellFormedness, "WFC-PI-TARGET",
            "invalid PI target '" ^ target ^ "'", spStart, spEnd)
        else if Ascii.eqIgnoreCase (target, "xml") then
          raiseErr (st, XmlPos.WellFormedness, "WFC-PI-TARGET",
            "PI target 'xml' is reserved (XMLDecl allowed only at start of document)", spStart, spEnd)
        else if XmlConfig.namespacesOf cfg andalso not (XmlName.isNCName target) then
          raiseErr (st, XmlPos.Namespace, "NSC-PI-TARGET",
            "PI target '" ^ target ^ "' must be an NCName", spStart, spEnd)
        else ()
      val () =
        XmlDtdParse.checkFullNormalization (XmlConfig.checkNormalizationOf cfg, curVerOf st, target,
          XmlConfig.sourceNameOf cfg, spStart, entityNamesOf st)
      fun skipSp i = if i < n andalso isSp (String.sub (body, i)) then skipSp (i + 1) else i
      val data = if tEnd >= n then "" else String.extract (body, skipSp tEnd, NONE)
      val () =
        if XmlConfig.validationOf cfg = XmlConfig.Validating then
          case #elemStack st of
            top :: _ =>
              (case #elemDecl top of
                 SOME decl =>
                   if #spec decl = XmlDtdCore.EmptySpec then
                     raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                       "processing instruction is not allowed inside EMPTY element '" ^ #rawName top ^ "'",
                       spStart, spEnd)
                   else ()
               | NONE => ())
          | [] => ()
        else ()
      val sp : XmlPos.span = {source = XmlConfig.sourceNameOf cfg, startPos = spStart, endPos = spEnd}
      val evsRev2 =
        if XmlConfig.reportPIsOf cfg then (PI {target = target, data = data}, sp) :: evsRev1
        else evsRev1
    in
      (st, evsRev2)
    end

  fun handleRef (st0 : push_decoder, body : string, spStart : XmlPos.pos, spEnd : XmlPos.pos,
                 evsRev0 : (event * XmlPos.span) list)
      : push_decoder * (event * XmlPos.span) list =
    let
      val cfg = #cfg st0
      val ver = curVerOf st0
      val () =
        if null (#elemStack st0) andalso not (#fragmentMode st0) then
          raiseErr (st0, XmlPos.WellFormedness, "WFC-PROLOG-REF",
            "reference '&" ^ body ^ ";' is not allowed outside the root element", spStart, spEnd)
        else if XmlConfig.validationOf cfg = XmlConfig.Validating then
          case #elemStack st0 of
            top :: _ =>
              (case #elemDecl top of
                 SOME decl =>
                   if #spec decl = XmlDtdCore.EmptySpec then
                     raiseErr (st0, XmlPos.Validity, "VC-ELEM-VALID",
                       "reference '&" ^ body ^ ";' is not allowed inside EMPTY element '" ^ #rawName top ^ "'",
                       spStart, spEnd)
                   else ()
               | NONE => ())
          | [] => ()
        else ()
    in
      if size body > 0 andalso String.sub (body, 0) = #"#" then
        let
          val (isHex, digits) =
            if size body >= 2 andalso String.sub (body, 1) = #"x" then
              (true, String.extract (body, 2, NONE))
            else
              (false, String.extract (body, 1, NONE))
          val (_, utf8) =
            XmlDtdParse.decodeCharRef (ver, digits, isHex,
              XmlConfig.sourceNameOf cfg, spStart, entityNamesOf st0)
        in
          emitText (st0, utf8, false, true, spStart, spEnd, evsRev0)
        end
      else
        let
          val () =
            if not (XmlName.isName body) then
              raiseErr (st0, XmlPos.WellFormedness, "WFC-REF",
                "invalid entity reference name '" ^ body ^ "'", spStart, spEnd)
            else if XmlConfig.namespacesOf cfg andalso not (XmlName.isNCName body) then
              raiseErr (st0, XmlPos.Namespace, "NSC-ENTITY-NAME",
                "entity reference name '" ^ body ^ "' must be an NCName", spStart, spEnd)
            else if List.exists (fn f => #name f = body) (#entStack st0) then
              raiseErr (st0, XmlPos.WellFormedness, "WFC-NO-RECURSION",
                "recursive entity reference '&" ^ body ^ ";'", spStart, spEnd)
            else ()

          val validating = XmlConfig.validationOf cfg = XmlConfig.Validating
          val limits = XmlConfig.limitsOf cfg

          fun pushEntityFrame (entText : string, entVer : XmlName.version, entBase : string option) =
            let
              val depth = #entDepth st0 + 1
              val () =
                case #maxEntityDepth limits of
                  SOME lim =>
                    if depth > lim then
                      raiseErr (st0, XmlPos.Limit, "LIMIT-ENTITY-DEPTH",
                        "entity nesting depth exceeded", spStart, spEnd)
                    else ()
                | NONE => ()
              val nc = #expCount st0 + 1
              val () =
                case #maxEntityExpansions limits of
                  SOME lim =>
                    if nc > lim then
                      raiseErr (st0, XmlPos.Limit, "LIMIT-ENTITY-EXPANSIONS",
                        "entity expansion count exceeded", spStart, spEnd)
                    else ()
                | NONE => ()
              val addedBytes = size entText
              val nb =
                case #maxExpandedBytes limits of
                  SOME lim =>
                    if addedBytes > lim - #expBytes st0 then
                      raiseErr (st0, XmlPos.Limit, "LIMIT-EXPANDED-BYTES",
                        "expanded entity byte limit exceeded", spStart, spEnd)
                    else #expBytes st0 + addedBytes
                | NONE => #expBytes st0 + addedBytes
              val frame : ent_frame = {
                name = body, text = entText, idx = 0, ver = entVer,
                startDepth = #elemDepth st0, baseUri = entBase
              }
              val st' : push_decoder = {
                cfg = #cfg st0, input = #input st0, headerDone = #headerDone st0,
                docVer = #docVer st0, standalone = #standalone st0, phase = #phase st0,
                sawDoctype = #sawDoctype st0, doctypeName = #doctypeName st0, dtd = #dtd st0,
                elemStack = #elemStack st0, elemDepth = #elemDepth st0, nsScope = #nsScope st0,
                entStack = frame :: #entStack st0, entDepth = depth,
                buf = #buf st0, idx = #idx st0, pos = #pos st0, tokStart = #tokStart st0, mode = LexNormal,
                pendingTextRev = #pendingTextRev st0, pendingTextLen = #pendingTextLen st0,
                pendingTextStart = #pendingTextStart st0, pendingTextCdata = #pendingTextCdata st0,
                pendingTextIgnorable = #pendingTextIgnorable st0,
                seenIds = #seenIds st0, pendingIdRefs = #pendingIdRefs st0,
                expCount = nc, expBytes = nb,
                fragmentMode = #fragmentMode st0, finished = #finished st0
              }
            in
              (st', evsRev0)
            end
        in
          case XmlDtdCore.findGeneralEntity (#dtd st0, body) of
            SOME (XmlDtdCore.InternalEntity {value, external}) =>
              let
                val () =
                  if external andalso #standalone st0 = SOME true then
                    raiseErr (st0, XmlPos.WellFormedness, "WFC-ENTITY-DECLARED",
                      "standalone document references externally declared entity '&" ^ body ^ ";'",
                      spStart, spEnd)
                  else ()
              in
                pushEntityFrame (value, #docVer st0, curBaseOf st0)
              end
          | SOME (XmlDtdCore.UnparsedEntity _) =>
              raiseErr (st0, XmlPos.WellFormedness, "WFC-PARSED-ENTITY",
                "unparsed entity '&" ^ body ^ ";' cannot be referenced in content", spStart, spEnd)
          | SOME (XmlDtdCore.ExternalEntity {publicId, systemId, baseUri = entBase, external}) =>
              let
                val () =
                  if external andalso #standalone st0 = SOME true then
                    raiseErr (st0, XmlPos.WellFormedness, "WFC-ENTITY-DECLARED",
                      "standalone document references externally declared entity '&" ^ body ^ ";'",
                      spStart, spEnd)
                  else ()
                val resolvedSys = XmlDtdParse.resolveSystemId (entBase, systemId)
              in
                case XmlConfig.resolverOf cfg of
                  XmlConfig.Custom f =>
                    (case f {publicId = publicId, systemId = resolvedSys, baseUri = entBase} of
                       SOME inp =>
                         let
                           val maxIn = Option.map IntInf.fromInt (#maxInputBytes (XmlConfig.limitsOf cfg))
                           val (bytes, encOpt, subSys) =
                             case inp of
                               XmlConfig.Bytes {bytes, encoding, systemId = s} => (bytes, encoding, s)
                             | XmlConfig.Stream {stream, close, encoding, systemId = s} =>
                                 (XmlInput.readAllBinStream (stream, close, maxIn, s, body :: entityNamesOf st0),
                                  encoding, s)
                           val nextBase = case subSys of SOME s => SOME s | NONE => SOME resolvedSys
                           val (decl, text) =
                             XmlInput.decodeExternalBytes {
                               bytes = bytes, transportEnc = encOpt,
                               vmode = XmlConfig.versionModeOf cfg,
                               docVer = #docVer st0,
                               maxInputBytes = maxIn,
                               source = nextBase, stack = body :: entityNamesOf st0
                             }
                         in
                           pushEntityFrame (text, #version decl, nextBase)
                         end
                     | NONE =>
                         if validating then
                           raiseErr (st0, XmlPos.ExternalEntity, "EXT-ENTITY-UNRESOLVED",
                             "external entity '&" ^ body ^ ";' could not be resolved", spStart, spEnd)
                         else
                           let
                             val (st1, evsRev1) = flushPendingText (st0, evsRev0)
                             val sp : XmlPos.span = {source = XmlConfig.sourceNameOf cfg, startPos = spStart, endPos = spEnd}
                           in
                             (st1, (UnexpandedEntity body, sp) :: evsRev1)
                           end)
                | _ =>
                    if validating then
                      raiseErr (st0, XmlPos.ExternalEntity, "EXT-ENTITY-DENIED",
                        "external entity '&" ^ body ^ ";' blocked by resolver policy", spStart, spEnd)
                    else
                      let
                        val (st1, evsRev1) = flushPendingText (st0, evsRev0)
                        val sp : XmlPos.span = {source = XmlConfig.sourceNameOf cfg, startPos = spStart, endPos = spEnd}
                      in
                        (st1, (UnexpandedEntity body, sp) :: evsRev1)
                      end
              end
          | NONE =>
              (case XmlDtdParse.predefinedEntity (cfg, body) of
                 SOME v =>
                   let
                     val st1 =
                       if size v > size body + 2 then
                         let
                           val added = size v
                           val nb =
                             case #maxExpandedBytes limits of
                               SOME lim =>
                                 if added > lim - #expBytes st0 then
                                   raiseErr (st0, XmlPos.Limit, "LIMIT-EXPANDED-BYTES",
                                     "expanded entity byte limit exceeded", spStart, spEnd)
                                 else #expBytes st0 + added
                             | NONE => #expBytes st0 + added
                         in
                           {cfg = #cfg st0, input = #input st0, headerDone = #headerDone st0,
                            docVer = #docVer st0, standalone = #standalone st0, phase = #phase st0,
                            sawDoctype = #sawDoctype st0, doctypeName = #doctypeName st0, dtd = #dtd st0,
                            elemStack = #elemStack st0, elemDepth = #elemDepth st0, nsScope = #nsScope st0,
                            entStack = #entStack st0, entDepth = #entDepth st0,
                            buf = #buf st0, idx = #idx st0, pos = #pos st0, tokStart = #tokStart st0, mode = #mode st0,
                            pendingTextRev = #pendingTextRev st0, pendingTextLen = #pendingTextLen st0,
                            pendingTextStart = #pendingTextStart st0, pendingTextCdata = #pendingTextCdata st0,
                            pendingTextIgnorable = #pendingTextIgnorable st0,
                            seenIds = #seenIds st0, pendingIdRefs = #pendingIdRefs st0,
                            expCount = #expCount st0, expBytes = nb,
                            fragmentMode = #fragmentMode st0, finished = #finished st0}
                         end
                       else st0
                   in
                     emitText (st1, v, false, true, spStart, spEnd, evsRev0)
                   end
               | NONE =>
                   if validating then
                     raiseErr (st0, XmlPos.Validity, "VC-ENTITY-DECLARED",
                       "undeclared entity '&" ^ body ^ ";'", spStart, spEnd)
                   else if #standalone st0 = SOME true
                           orelse (XmlDtdCore.allProcessedOf (#dtd st0)
                                   andalso not (#hasExternalSubset (#dtd st0))
                                   andalso not (#sawParamEntityRef (#dtd st0)))
                   then
                     raiseErr (st0, XmlPos.WellFormedness, "WFC-ENTITY-DECLARED",
                       "undeclared entity '&" ^ body ^ ";'", spStart, spEnd)
                   else
                     let
                       val (st1, evsRev1) = flushPendingText (st0, evsRev0)
                       val sp : XmlPos.span = {source = XmlConfig.sourceNameOf cfg, startPos = spStart, endPos = spEnd}
                     in
                       (st1, (UnexpandedEntity body, sp) :: evsRev1)
                     end)
        end
    end

  fun handleDoctype (st0 : push_decoder, rawAfterKw : string, spStart : XmlPos.pos, spEnd : XmlPos.pos,
                     evsRev0 : (event * XmlPos.span) list)
      : push_decoder * (event * XmlPos.span) list =
    let
      val (st, evsRev1) = flushPendingText (st0, evsRev0)
      val cfg = #cfg st
      val () =
        if #phase st <> PhaseProlog orelse #fragmentMode st then
          raiseErr (st, XmlPos.WellFormedness, "WFC-DOCTYPE-POS",
            "DOCTYPE declaration is allowed only in the document prolog", spStart, spEnd)
        else if #sawDoctype st then
          raiseErr (st, XmlPos.WellFormedness, "WFC-DOCTYPE-DUP",
            "multiple DOCTYPE declarations are forbidden", spStart, spEnd)
        else ()
      val expCountRef = ref (#expCount st)
      val expBytesRef = ref (#expBytes st)
      val res =
        XmlDtdParse.parseDoctype {
          cfg = cfg, docVer = #docVer st, standalone = #standalone st,
          raw = rawAfterKw, baseUri = XmlConfig.baseUriOf cfg,
          source = XmlConfig.sourceNameOf cfg, pos = spStart,
          expCount = expCountRef, expBytes = expBytesRef
        }
      val sp : XmlPos.span = {source = XmlConfig.sourceNameOf cfg, startPos = spStart, endPos = spEnd}
      val ev = Doctype {
        name = #name res,
        publicId = #publicId res,
        systemId = #systemId res,
        dtd = XmlDtdRep.wrap (#dtd res)
      }
      val evsRev1b =
        if XmlConfig.reportPIsOf cfg then
          List.foldl (fn (piData, acc) => (PI piData, sp) :: acc) evsRev1 (#dtdPIs res)
        else evsRev1
      val evsRev2 = if XmlConfig.reportDtdOf cfg then (ev, sp) :: evsRev1b else evsRev1b
      val st' : push_decoder = {
        cfg = #cfg st, input = #input st, headerDone = #headerDone st,
        docVer = #docVer st, standalone = #standalone st, phase = #phase st,
        sawDoctype = true, doctypeName = SOME (#name res), dtd = #dtd res,
        elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
        entStack = #entStack st, entDepth = #entDepth st,
        buf = #buf st, idx = #idx st, pos = #pos st, tokStart = #tokStart st, mode = LexNormal,
        pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
        pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
        pendingTextIgnorable = #pendingTextIgnorable st,
        seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
        expCount = !expCountRef, expBytes = !expBytesRef,
        fragmentMode = #fragmentMode st, finished = #finished st
      }
    in
      (st', evsRev2)
    end

  (* Pop completed entity frames, checking section 4.3.2 synchronous balance! *)
  fun popFinishedEntities (st : push_decoder) : push_decoder =
    case #entStack st of
      [] => st
    | f :: rest =>
        if #idx f < size (#text f) then st
        else
          let
            val () =
              if #elemDepth st <> #startDepth f then
                raiseErr (st, XmlPos.WellFormedness, "WFC-ENTITY-BALANCE",
                  "entity '&" ^ #name f ^ ";' has unclosed element(s)", #pos st, #pos st)
              else if #mode st <> LexNormal then
                raiseErr (st, XmlPos.WellFormedness, "WFC-ENTITY-BALANCE",
                  "entity '&" ^ #name f ^ ";' ended inside incomplete markup", #pos st, #pos st)
              else ()
            val st' : push_decoder = {
              cfg = #cfg st, input = #input st, headerDone = #headerDone st,
              docVer = #docVer st, standalone = #standalone st, phase = #phase st,
              sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
              elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
              entStack = rest, entDepth = #entDepth st - 1,
              buf = #buf st, idx = #idx st, pos = #pos st, tokStart = #tokStart st, mode = #mode st,
              pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
              pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
              pendingTextIgnorable = #pendingTextIgnorable st,
              seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
              expCount = #expCount st, expBytes = #expBytes st,
              fragmentMode = #fragmentMode st, finished = #finished st
            }
          in
            popFinishedEntities st'
          end

  (* Core streaming lexer/parser loop processing all available normalized text. *)
  fun runLoop (st0 : push_decoder, isEof : bool, evsRev0 : (event * XmlPos.span) list)
      : push_decoder * (event * XmlPos.span) list =
    let
      val st = popFinishedEntities st0
      val (curBuf, curIdx, inEnt) = activeBuffer st
      val n = size curBuf
      val availEof = isEof orelse inEnt
      fun adv (a, b) = if inEnt then #pos st else advancePos (#pos st, curBuf, a, b)
    in
      if curIdx >= n then
        if inEnt then runLoop (popFinishedEntities st, isEof, evsRev0)
        else (st, evsRev0)
      else
        case #mode st of
          LexNormal =>
            let
              val c0 = String.sub (curBuf, curIdx)
            in
              if c0 = #"<" then
                if curIdx + 1 < n then
                  let val c1 = String.sub (curBuf, curIdx + 1)
                  in
                    if c1 = #"/" then
                      let
                        val p0 = #pos st
                        val p2 : XmlPos.pos = {
                          byteOffset = IntInf.+ (#byteOffset p0, 2),
                          bitOffset = 0,
                          line = #line p0,
                          column = #column p0 + 2
                        }
                        val st1 = setActiveTokStart (setActiveIdx (st, curIdx + 2, p2, LexEndTag {accRev = [], len = 0}), p0)
                      in
                        runLoop (st1, isEof, evsRev0)
                      end
                    else if c1 <> #"?" andalso c1 <> #"!" then
                      let
                        val p0 = #pos st
                        val p1 : XmlPos.pos = {
                          byteOffset = IntInf.+ (#byteOffset p0, 1),
                          bitOffset = 0,
                          line = #line p0,
                          column = #column p0 + 1
                        }
                        val st1 = setActiveTokStart (setActiveIdx (st, curIdx + 1, p1, LexStartTag {accRev = [], len = 0, quote = NONE}), p0)
                      in
                        runLoop (st1, isEof, evsRev0)
                      end
                    else
                      let
                        val p1 = adv (curIdx, curIdx + 1)
                        val st1 = setActiveTokStart (setActiveIdx (st, curIdx + 1, p1, LexLt), #pos st)
                      in
                        runLoop (st1, isEof, evsRev0)
                      end
                  end
                else
                  let
                    val p1 = adv (curIdx, curIdx + 1)
                    val st1 = setActiveTokStart (setActiveIdx (st, curIdx + 1, p1, LexLt), #pos st)
                  in
                    runLoop (st1, isEof, evsRev0)
                  end
              else if c0 = #"&" then
                let
                  val p1 = adv (curIdx, curIdx + 1)
                  val st1 = setActiveTokStart (setActiveIdx (st, curIdx + 1, p1, LexRef {accRev = [], len = 0}), #pos st)
                in
                  runLoop (st1, isEof, evsRev0)
                end
              else
                (* Fast scan of character data until '<', '&', or ']]>' (watching trailing ']' at chunk boundary). *)
                let
                  fun scan (i, brackets) =
                    if i >= n then (i, brackets)
                    else
                      let val c = String.sub (curBuf, i)
                      in
                        if c = #"<" orelse c = #"&" then (i, 0)
                        else if c = #"]" then scan (i + 1, brackets + 1)
                        else if c = #">" andalso brackets >= 2 then
                          raiseErr (st, XmlPos.WellFormedness, "WFC-CDATA-END",
                            "']]>' is forbidden in ordinary character data",
                            adv (curIdx, i - 2), adv (curIdx, i + 1))
                        else scan (i + 1, 0)
                      end
                  val (stopIdx, trailBr) = scan (curIdx, 0)
                  val keepBack = if stopIdx = n andalso not availEof andalso trailBr > 0 then Int.min (2, trailBr) else 0
                  val emitEnd = stopIdx - keepBack
                in
                  if emitEnd = curIdx then
                    (* Only 1-2 trailing ']' at chunk end; wait for next chunk *)
                    (st, evsRev0)
                  else
                    let
                      val seg = String.substring (curBuf, curIdx, emitEnd - curIdx)
                      val p1 = adv (curIdx, emitEnd)
                      val st1 = setActiveIdx (st, emitEnd, p1, LexNormal)
                      val (st2, evsRev1) = emitText (st1, seg, false, false, #pos st, p1, evsRev0)
                    in
                      runLoop (st2, isEof, evsRev1)
                    end
                end
            end

        | LexLt =>
            let
              val c = String.sub (curBuf, curIdx)
              val p1 = adv (curIdx, curIdx + 1)
            in
              if c = #"/" then
                runLoop (setActiveIdx (st, curIdx + 1, p1, LexEndTag {accRev = [], len = 0}), isEof, evsRev0)
              else if c = #"?" then
                runLoop (setActiveIdx (st, curIdx + 1, p1, LexPI {accRev = [], len = 0}), isEof, evsRev0)
              else if c = #"!" then
                runLoop (setActiveIdx (st, curIdx + 1, p1, LexBang ""), isEof, evsRev0)
              else
                runLoop (setActiveIdx (st, curIdx, #pos st, LexStartTag {accRev = [], len = 0, quote = NONE}), isEof, evsRev0)
            end

        | LexBang prefix =>
            let
              val c = String.sub (curBuf, curIdx)
              val p1 = adv (curIdx, curIdx + 1)
              val s = prefix ^ String.str c
            in
              if s = "--" then
                runLoop (setActiveIdx (st, curIdx + 1, p1, LexComment {accRev = [], len = 0}), isEof, evsRev0)
              else if s = "[CDATA[" then
                if null (#elemStack st) andalso not (#fragmentMode st) then
                  raiseErr (st, XmlPos.WellFormedness, "WFC-PROLOG-CDATA",
                    "CDATA section is not allowed outside the root element", #tokStart st, p1)
                else
                  let
                    val () =
                      if XmlConfig.validationOf (#cfg st) = XmlConfig.Validating then
                        case #elemStack st of
                          top :: _ =>
                            (case #elemDecl top of
                               SOME decl =>
                                 (case #spec decl of
                                    XmlDtdCore.EmptySpec =>
                                      raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                                        "CDATA section is not allowed inside EMPTY element '" ^ #rawName top ^ "'",
                                        #tokStart st, p1)
                                  | XmlDtdCore.ChildrenSpec _ =>
                                      raiseErr (st, XmlPos.Validity, "VC-ELEM-VALID",
                                        "CDATA section is not allowed inside element-only element '" ^ #rawName top ^ "'",
                                        #tokStart st, p1)
                                  | _ => ())
                             | NONE => ())
                        | [] => ()
                      else ()
                  in
                    runLoop (setActiveIdx (st, curIdx + 1, p1, LexCData), isEof, evsRev0)
                  end
              else if s = "DOCTYPE" then
                runLoop (setActiveIdx (st, curIdx + 1, p1, LexDoctype {accRev = [], len = 0, sub = DtOuter NONE}), isEof, evsRev0)
              else if String.isPrefix s "--" orelse String.isPrefix s "[CDATA[" orelse String.isPrefix s "DOCTYPE" then
                runLoop (setActiveIdx (st, curIdx + 1, p1, LexBang s), isEof, evsRev0)
              else
                raiseErr (st, XmlPos.WellFormedness, "WFC-MARKUP",
                  "unrecognized markup '<!" ^ s ^ "'", #tokStart st, p1)
            end

        | LexStartTag {accRev, len, quote} =>
            let
              fun scan (i, qOpt) =
                if i >= n then (NONE, qOpt)
                else
                  let val c = String.sub (curBuf, i)
                  in
                    case qOpt of
                      NONE =>
                        if c = #">" then (SOME i, NONE)
                        else if c = #"\"" orelse c = #"'" then scan (i + 1, SOME c)
                        else if c = #"<" then
                          raiseErr (st, XmlPos.WellFormedness, "WFC-STAG",
                            "unexpected '<' inside start tag", #tokStart st, adv (curIdx, i + 1))
                        else scan (i + 1, NONE)
                    | SOME q =>
                        if c = q then scan (i + 1, NONE)
                        else if c = #"<" then
                          raiseErr (st, XmlPos.WellFormedness, "WFC-NO-LT-IN-ATTVALUE",
                            "'<' is forbidden in attribute values", #tokStart st, adv (curIdx, i + 1))
                        else scan (i + 1, qOpt)
                  end
            in
              case scan (curIdx, quote) of
                (NONE, qOpt') =>
                  let
                    val seg = String.extract (curBuf, curIdx, NONE)
                    val newLen = len + size seg
                    val () = checkTokenLimit (st, newLen)
                    val p1 = adv (curIdx, n)
                    val st1 = setActiveIdx (st, n, p1, LexStartTag {accRev = seg :: accRev, len = newLen, quote = qOpt'})
                  in
                    runLoop (st1, isEof, evsRev0)
                  end
              | (SOME gtIdx, _) =>
                  let
                    val seg = String.substring (curBuf, curIdx, gtIdx - curIdx)
                    val newLen = len + size seg
                    val () = checkTokenLimit (st, newLen)
                    val body = if null accRev then seg else String.concat (List.rev (seg :: accRev))
                    val p1 = adv (curIdx, gtIdx + 1)
                    val st1 = setActiveIdx (st, gtIdx + 1, p1, LexNormal)
                    val (st2, evsRev1) = handleStartTag (st1, body, #tokStart st, p1, evsRev0)
                  in
                    runLoop (st2, isEof, evsRev1)
                  end
            end

        | LexEndTag {accRev, len} =>
            let
              fun scan i =
                if i >= n then NONE
                else if String.sub (curBuf, i) = #">" then SOME i
                else scan (i + 1)
            in
              case scan curIdx of
                NONE =>
                  let
                    val seg = String.extract (curBuf, curIdx, NONE)
                    val newLen = len + size seg
                    val () = checkTokenLimit (st, newLen)
                    val p1 = adv (curIdx, n)
                    val st1 = setActiveIdx (st, n, p1, LexEndTag {accRev = seg :: accRev, len = newLen})
                  in
                    runLoop (st1, isEof, evsRev0)
                  end
              | SOME gtIdx =>
                  let
                    val seg = String.substring (curBuf, curIdx, gtIdx - curIdx)
                    val newLen = len + size seg
                    val () = checkTokenLimit (st, newLen)
                    val body = if null accRev then seg else String.concat (List.rev (seg :: accRev))
                    val p1 = adv (curIdx, gtIdx + 1)
                    val st1 = setActiveIdx (st, gtIdx + 1, p1, LexNormal)
                    val (st2, evsRev1) = handleEndTag (st1, body, #tokStart st, p1, evsRev0)
                  in
                    runLoop (st2, isEof, evsRev1)
                  end
            end

        | LexComment {accRev, len} =>
            (* Keep up to 2 trailing '-' in buffer across chunks so '-->' is never missed! *)
            let
              fun scan i =
                if i + 2 >= n then NONE
                else if String.sub (curBuf, i) = #"-"
                        andalso String.sub (curBuf, i + 1) = #"-"
                        andalso String.sub (curBuf, i + 2) = #">" then SOME i
                else scan (i + 1)
            in
              case scan curIdx of
                SOME endIdx =>
                  let
                    val seg = String.substring (curBuf, curIdx, endIdx - curIdx)
                    val newLen = len + size seg
                    val () = checkTokenLimit (st, newLen)
                    val body = if null accRev then seg else String.concat (List.rev (seg :: accRev))
                    val p1 = adv (curIdx, endIdx + 3)
                    val st1 = setActiveIdx (st, endIdx + 3, p1, LexNormal)
                    val (st2, evsRev1) = handleComment (st1, body, #tokStart st, p1, evsRev0)
                  in
                    runLoop (st2, isEof, evsRev1)
                  end
              | NONE =>
                  let
                    val keep = if availEof then 0 else Int.min (2, n - curIdx)
                    val takeEnd = n - keep
                  in
                    if takeEnd <= curIdx then (st, evsRev0)
                    else
                      let
                        val seg = String.substring (curBuf, curIdx, takeEnd - curIdx)
                        val newLen = len + size seg
                        val () = checkTokenLimit (st, newLen)
                        val p1 = adv (curIdx, takeEnd)
                        val st1 = setActiveIdx (st, takeEnd, p1, LexComment {accRev = seg :: accRev, len = newLen})
                      in
                        runLoop (st1, isEof, evsRev0)
                      end
                  end
            end

        | LexPI {accRev, len} =>
            let
              fun scan i =
                if i + 1 >= n then NONE
                else if String.sub (curBuf, i) = #"?" andalso String.sub (curBuf, i + 1) = #">" then SOME i
                else scan (i + 1)
            in
              case scan curIdx of
                SOME endIdx =>
                  let
                    val seg = String.substring (curBuf, curIdx, endIdx - curIdx)
                    val newLen = len + size seg
                    val () = checkTokenLimit (st, newLen)
                    val body = if null accRev then seg else String.concat (List.rev (seg :: accRev))
                    val p1 = adv (curIdx, endIdx + 2)
                    val st1 = setActiveIdx (st, endIdx + 2, p1, LexNormal)
                    val (st2, evsRev1) = handlePI (st1, body, #tokStart st, p1, evsRev0)
                  in
                    runLoop (st2, isEof, evsRev1)
                  end
              | NONE =>
                  let
                    val keep = if availEof then 0 else Int.min (1, n - curIdx)
                    val takeEnd = n - keep
                  in
                    if takeEnd <= curIdx then (st, evsRev0)
                    else
                      let
                        val seg = String.substring (curBuf, curIdx, takeEnd - curIdx)
                        val newLen = len + size seg
                        val () = checkTokenLimit (st, newLen)
                        val p1 = adv (curIdx, takeEnd)
                        val st1 = setActiveIdx (st, takeEnd, p1, LexPI {accRev = seg :: accRev, len = newLen})
                      in
                        runLoop (st1, isEof, evsRev0)
                      end
                  end
            end

        | LexCData =>
            let
              fun scan i =
                if i + 2 >= n then NONE
                else if String.sub (curBuf, i) = #"]"
                        andalso String.sub (curBuf, i + 1) = #"]"
                        andalso String.sub (curBuf, i + 2) = #">" then SOME i
                else scan (i + 1)
            in
              case scan curIdx of
                SOME endIdx =>
                  let
                    val seg = String.substring (curBuf, curIdx, endIdx - curIdx)
                    val p1 = adv (curIdx, endIdx + 3)
                    val st1 = setActiveIdx (st, endIdx + 3, p1, LexNormal)
                    val (st2, evsRev1) = emitText (st1, seg, true, false, #pos st, p1, evsRev0)
                  in
                    runLoop (st2, isEof, evsRev1)
                  end
              | NONE =>
                  let
                    val keep = if availEof then 0 else Int.min (2, n - curIdx)
                    val takeEnd = n - keep
                  in
                    if takeEnd <= curIdx then (st, evsRev0)
                    else
                      let
                        val seg = String.substring (curBuf, curIdx, takeEnd - curIdx)
                        val p1 = adv (curIdx, takeEnd)
                        val st1 = setActiveIdx (st, takeEnd, p1, LexCData)
                        val (st2, evsRev1) = emitText (st1, seg, true, false, #pos st, p1, evsRev0)
                      in
                        runLoop (st2, isEof, evsRev1)
                      end
                  end
            end

        | LexRef {accRev, len} =>
            let
              fun scan i =
                if i >= n then NONE
                else
                  let val c = String.sub (curBuf, i)
                  in
                    if c = #";" then SOME i
                    else if c = #"<" orelse c = #"&" orelse c = #" " orelse c = #"\n" orelse c = #"\t" orelse c = #"\r" then
                      raiseErr (st, XmlPos.WellFormedness, "WFC-REF",
                        "unterminated or invalid character/entity reference", #tokStart st, adv (curIdx, i + 1))
                    else scan (i + 1)
                  end
            in
              case scan curIdx of
                NONE =>
                  let
                    val seg = String.extract (curBuf, curIdx, NONE)
                    val newLen = len + size seg
                    val () = checkTokenLimit (st, newLen)
                    val p1 = adv (curIdx, n)
                    val st1 = setActiveIdx (st, n, p1, LexRef {accRev = seg :: accRev, len = newLen})
                  in
                    runLoop (st1, isEof, evsRev0)
                  end
              | SOME semiIdx =>
                  let
                    val seg = String.substring (curBuf, curIdx, semiIdx - curIdx)
                    val newLen = len + size seg
                    val () = checkTokenLimit (st, newLen)
                    val body = if null accRev then seg else String.concat (List.rev (seg :: accRev))
                    val p1 = adv (curIdx, semiIdx + 1)
                    val st1 = setActiveIdx (st, semiIdx + 1, p1, LexNormal)
                    val (st2, evsRev1) = handleRef (st1, body, #tokStart st, p1, evsRev0)
                  in
                    runLoop (st2, isEof, evsRev1)
                  end
            end

        | LexDoctype {accRev, len, sub} =>
            (* Need up to 4 chars lookahead in DtSubNormal (for "<!--"), 3 in DtSubComment ("-->"),
               2 in DtSubPI ("?>"). Keep up to 3 trailing bytes when not EOF! *)
            let
              fun scan (i, sMode) =
                if i >= n then (NONE, i, sMode)
                else
                  case sMode of
                    DtOuter qOpt =>
                      let val c = String.sub (curBuf, i)
                      in
                        case qOpt of
                          SOME q => scan (i + 1, DtOuter (if c = q then NONE else qOpt))
                        | NONE =>
                            if c = #"\"" orelse c = #"'" then scan (i + 1, DtOuter (SOME c))
                            else if c = #"[" then scan (i + 1, DtSubNormal)
                            else if c = #">" then (SOME i, i + 1, DtOuter NONE)
                            else scan (i + 1, DtOuter NONE)
                      end
                  | DtSubNormal =>
                      let val c = String.sub (curBuf, i)
                      in
                        if c = #"]" then scan (i + 1, DtOuter NONE)
                        else if c = #"<" then
                          if i + 1 >= n andalso not availEof then (NONE, i, DtSubNormal)
                          else if i + 1 < n andalso String.sub (curBuf, i + 1) = #"?" then
                            scan (i + 2, DtSubPI)
                          else if i + 1 < n andalso String.sub (curBuf, i + 1) = #"!" then
                            if i + 3 >= n andalso not availEof then (NONE, i, DtSubNormal)
                            else if i + 3 < n andalso String.sub (curBuf, i + 2) = #"-"
                                    andalso String.sub (curBuf, i + 3) = #"-" then
                              scan (i + 4, DtSubComment)
                            else
                              scan (i + 2, DtSubDecl NONE)
                          else scan (i + 1, DtSubNormal)
                        else scan (i + 1, DtSubNormal)
                      end
                  | DtSubDecl qOpt =>
                      let val c = String.sub (curBuf, i)
                      in
                        case qOpt of
                          SOME q => scan (i + 1, DtSubDecl (if c = q then NONE else qOpt))
                        | NONE =>
                            if c = #"\"" orelse c = #"'" then scan (i + 1, DtSubDecl (SOME c))
                            else if c = #">" then scan (i + 1, DtSubNormal)
                            else scan (i + 1, DtSubDecl NONE)
                      end
                  | DtSubComment =>
                      if i + 2 >= n then
                        if availEof then (NONE, n, DtSubComment) else (NONE, i, DtSubComment)
                      else if String.sub (curBuf, i) = #"-"
                              andalso String.sub (curBuf, i + 1) = #"-"
                              andalso String.sub (curBuf, i + 2) = #">" then
                        scan (i + 3, DtSubNormal)
                      else scan (i + 1, DtSubComment)
                  | DtSubPI =>
                      if i + 1 >= n then
                        if availEof then (NONE, n, DtSubPI) else (NONE, i, DtSubPI)
                      else if String.sub (curBuf, i) = #"?" andalso String.sub (curBuf, i + 1) = #">" then
                        scan (i + 2, DtSubNormal)
                      else scan (i + 1, DtSubPI)
            in
              case scan (curIdx, sub) of
                (SOME gtIdx, nextI, _) =>
                  let
                    val seg = String.substring (curBuf, curIdx, nextI - curIdx)
                    val newLen = len + size seg
                    val () = checkTokenLimit (st, newLen)
                    val fullRaw = String.concat (List.rev (seg :: accRev))
                    val p1 = adv (curIdx, nextI)
                    val st1 = setActiveIdx (st, nextI, p1, LexNormal)
                    val (st2, evsRev1) = handleDoctype (st1, fullRaw, #tokStart st, p1, evsRev0)
                  in
                    runLoop (st2, isEof, evsRev1)
                  end
              | (NONE, stopI, sMode') =>
                  if stopI <= curIdx then (st, evsRev0)
                  else
                    let
                      val seg = String.substring (curBuf, curIdx, stopI - curIdx)
                      val newLen = len + size seg
                      val () = checkTokenLimit (st, newLen)
                      val p1 = adv (curIdx, stopI)
                      val st1 = setActiveIdx (st, stopI, p1, LexDoctype {accRev = seg :: accRev, len = newLen, sub = sMode'})
                    in
                      runLoop (st1, isEof, evsRev0)
                    end
            end
    end

  fun compactAndAppend (buf : string, idx : int, extra : string) : string * int =
    if idx >= size buf then (extra, 0)
    else if size extra = 0 then (buf, idx)
    else (String.extract (buf, idx, NONE) ^ extra, 0)

  fun feed (st : push_decoder, slice : Word8VectorSlice.slice) : (event * XmlPos.span) list * push_decoder =
    if #finished st then
      raiseErr (st, XmlPos.WellFormedness, "WFC-AFTER-EOF", "data fed after finishPush", #pos st, #pos st)
    else
      case XmlInput.feed (#input st, slice) of
        XmlInput.NeedMore inp' =>
          ([], {cfg = #cfg st, input = inp', headerDone = #headerDone st,
                docVer = #docVer st, standalone = #standalone st, phase = #phase st,
                sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
                elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
                entStack = #entStack st, entDepth = #entDepth st,
                buf = #buf st, idx = #idx st, pos = #pos st, tokStart = #tokStart st, mode = #mode st,
                pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
                pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
                pendingTextIgnorable = #pendingTextIgnorable st,
                seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
                expCount = #expCount st, expBytes = #expBytes st,
                fragmentMode = #fragmentMode st, finished = false})
      | XmlInput.HeaderAndText {decl, bodyStartPos, text, stream = inp'} =>
          let
            val declEvs =
              if #hasDecl decl andalso not (#fragmentMode st) then
                let
                  val sp : XmlPos.span = {
                    source = XmlConfig.sourceNameOf (#cfg st),
                    startPos = XmlPos.start,
                    endPos = bodyStartPos
                  }
                in
                  [(XmlDecl {version = #version decl, encoding = #encoding decl, standalone = #standalone decl}, sp)]
                end
              else []
            val st1 : push_decoder = {
              cfg = #cfg st, input = inp', headerDone = true,
              docVer = #version decl, standalone = #standalone decl, phase = #phase st,
              sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
              elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
              entStack = #entStack st, entDepth = #entDepth st,
              buf = text, idx = 0, pos = bodyStartPos, tokStart = bodyStartPos, mode = #mode st,
              pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
              pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
              pendingTextIgnorable = #pendingTextIgnorable st,
              seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
              expCount = #expCount st, expBytes = #expBytes st,
              fragmentMode = #fragmentMode st, finished = false
            }
            val (st2, evsRev) = runLoop (st1, false, declEvs)
          in
            (List.rev evsRev, st2)
          end
      | XmlInput.MoreText {text, stream = inp'} =>
          let
            val (buf', idx') = compactAndAppend (#buf st, #idx st, text)
            val st1 : push_decoder = {
              cfg = #cfg st, input = inp', headerDone = #headerDone st,
              docVer = #docVer st, standalone = #standalone st, phase = #phase st,
              sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
              elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
              entStack = #entStack st, entDepth = #entDepth st,
              buf = buf', idx = idx', pos = #pos st, tokStart = #tokStart st, mode = #mode st,
              pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
              pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
              pendingTextIgnorable = #pendingTextIgnorable st,
              seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
              expCount = #expCount st, expBytes = #expBytes st,
              fragmentMode = #fragmentMode st, finished = false
            }
            val (st2, evsRev) = runLoop (st1, false, [])
          in
            (List.rev evsRev, st2)
          end

  fun finishPush (st : push_decoder) : (event * XmlPos.span) list =
    let
      val (st1, evsRev0) =
        case XmlInput.finish (#input st) of
          XmlInput.HeaderAndText {decl, bodyStartPos, text, stream = inp'} =>
            let
              val declEvs =
                if #hasDecl decl andalso not (#fragmentMode st) then
                  let val sp : XmlPos.span = {source = XmlConfig.sourceNameOf (#cfg st), startPos = XmlPos.start, endPos = bodyStartPos}
                  in [(XmlDecl {version = #version decl, encoding = #encoding decl, standalone = #standalone decl}, sp)] end
                else []
              val s : push_decoder = {
                cfg = #cfg st, input = inp', headerDone = true,
                docVer = #version decl, standalone = #standalone decl, phase = #phase st,
                sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
                elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
                entStack = #entStack st, entDepth = #entDepth st,
                buf = text, idx = 0, pos = bodyStartPos, tokStart = bodyStartPos, mode = #mode st,
                pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
                pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
                pendingTextIgnorable = #pendingTextIgnorable st,
                seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
                expCount = #expCount st, expBytes = #expBytes st,
                fragmentMode = #fragmentMode st, finished = true
              }
            in (s, declEvs) end
        | XmlInput.MoreText {text, stream = inp'} =>
            let
              val (buf', idx') = compactAndAppend (#buf st, #idx st, text)
              val s : push_decoder = {
                cfg = #cfg st, input = inp', headerDone = #headerDone st,
                docVer = #docVer st, standalone = #standalone st, phase = #phase st,
                sawDoctype = #sawDoctype st, doctypeName = #doctypeName st, dtd = #dtd st,
                elemStack = #elemStack st, elemDepth = #elemDepth st, nsScope = #nsScope st,
                entStack = #entStack st, entDepth = #entDepth st,
                buf = buf', idx = idx', pos = #pos st, tokStart = #tokStart st, mode = #mode st,
                pendingTextRev = #pendingTextRev st, pendingTextLen = #pendingTextLen st,
                pendingTextStart = #pendingTextStart st, pendingTextCdata = #pendingTextCdata st,
                pendingTextIgnorable = #pendingTextIgnorable st,
                seenIds = #seenIds st, pendingIdRefs = #pendingIdRefs st,
                expCount = #expCount st, expBytes = #expBytes st,
                fragmentMode = #fragmentMode st, finished = true
              }
            in (s, []) end
        | XmlInput.NeedMore _ =>
            raiseErr (st, XmlPos.WellFormedness, "WFC-EOF", "empty or incomplete XML input", XmlPos.start, XmlPos.start)

      val (st2, evsRev1) = runLoop (st1, true, evsRev0)
      val (st3, evsRev2) = flushPendingText (st2, evsRev1)

      val () =
        case #mode st3 of
          LexNormal => ()
        | _ =>
            raiseErr (st3, XmlPos.WellFormedness, "WFC-EOF",
              "unexpected end of XML document inside incomplete markup", #tokStart st3, #pos st3)

      val () =
        case #elemStack st3 of
          [] => ()
        | top :: _ =>
            raiseErr (st3, XmlPos.WellFormedness, "WFC-UNCLOSED-ELEMENT",
              "unclosed element '<" ^ #rawName top ^ ">' at end of document", #pos st3, #pos st3)

      val () =
        if not (#fragmentMode st3) andalso #phase st3 <> PhaseEpilog then
          raiseErr (st3, XmlPos.WellFormedness, "WFC-NO-ROOT",
            "XML document has no root element", #pos st3, #pos st3)
        else ()

      val () =
        if XmlConfig.validationOf (#cfg st3) = XmlConfig.Validating then
          List.app
            (fn (refId, sp) =>
              case XmlMap.find (#seenIds st3, refId) of
                SOME _ => ()
              | NONE =>
                  raise XmlPos.XmlError {
                    category = XmlPos.Validity,
                    code = "VC-IDREF",
                    message = "IDREF '" ^ refId ^ "' does not match any ID in the document",
                    span = sp,
                    context = NONE
                  })
            (List.rev (#pendingIdRefs st3))
        else ()
    in
      List.rev evsRev2
    end

  (* ---- Pull reader layered directly over push_decoder ---- *)

  type reader = {
    state : push_decoder ref,
    queue : (event * XmlPos.span) list ref,
    refill : unit -> Word8VectorSlice.slice option,
    eof : bool ref
  }

  fun fromChunks (cfg : XmlConfig.config) (refill : unit -> Word8VectorSlice.slice option) : reader = {
    state = ref (pushDecoder cfg),
    queue = ref [],
    refill = refill,
    eof = ref false
  }

  val chunkSize = 16384

  fun fromBytes (cfg : XmlConfig.config) (bv : Word8Vector.vector) : reader =
    let
      val len = Word8Vector.length bv
      val pos = ref 0
      fun refill () =
        let val p = !pos
        in
          if p >= len then NONE
          else
            let val take = Int.min (chunkSize, len - p)
            in pos := p + take; SOME (Word8VectorSlice.slice (bv, p, SOME take)) end
        end
    in
      fromChunks cfg refill
    end

  fun fromString (cfg : XmlConfig.config) (s : string) : reader =
    let
      val len = size s
      val pos = ref 0
      fun refill () =
        let val p = !pos
        in
          if p >= len then NONE
          else
            let
              val take = Int.min (chunkSize, len - p)
              val sub = String.substring (s, p, take)
            in
              pos := p + take;
              SOME (Word8VectorSlice.full (Byte.stringToBytes sub))
            end
        end
    in
      fromChunks cfg refill
    end

  fun fromSubstring (cfg : XmlConfig.config) (ss : Substring.substring) : reader =
    let
      val (base, start, len) = Substring.base ss
      val pos = ref 0
      fun refill () =
        let val p = !pos
        in
          if p >= len then NONE
          else
            let
              val take = Int.min (chunkSize, len - p)
              val sub = String.substring (base, start + p, take)
            in
              pos := p + take;
              SOME (Word8VectorSlice.full (Byte.stringToBytes sub))
            end
        end
    in
      fromChunks cfg refill
    end

  fun fromBinStream (cfg : XmlConfig.config) (ins : BinIO.instream) : reader =
    let
      val maxBytes = Option.map IntInf.fromInt (#maxInputBytes (XmlConfig.limitsOf cfg))
      val pb = PullBuf.fromInstream {instream = ins, chunkSize = chunkSize, maxBytes = maxBytes}
      fun refill () =
        let
          val v = PullBuf.takeUpTo (pb, chunkSize)
            handle PullBuf.StreamLimitExceeded {limit} =>
              raise XmlPos.XmlError {
                category = XmlPos.Limit,
                code = "LIMIT-INPUT-BYTES",
                message = "XML input length exceeded maxInputBytes limit of " ^ IntInf.toString limit ^ " bytes",
                span = XmlPos.spanAt (XmlConfig.sourceNameOf cfg, {byteOffset = limit, bitOffset = 0, line = 0, column = 0}),
                context = NONE
              }
        in
          if Word8Vector.length v = 0 then NONE else SOME (Word8VectorSlice.full v)
        end
    in
      fromChunks cfg refill
    end

  fun fromTextStream (cfg : XmlConfig.config) (ins : TextIO.instream) : reader =
    let
      fun refill () =
        let val s = TextIO.inputN (ins, chunkSize)
        in if size s = 0 then NONE else SOME (Word8VectorSlice.full (Byte.stringToBytes s)) end
    in
      fromChunks cfg refill
    end

  fun next (r : reader) : (event * XmlPos.span) option =
    case !(#queue r) of
      ev :: rest => (#queue r := rest; SOME ev)
    | [] =>
        if !(#eof r) then NONE
        else
          (case (#refill r) () of
             SOME sl =>
               let val (evs, st') = feed (!(#state r), sl)
               in
                 #state r := st';
                 case evs of
                   [] => next r
                 | ev :: rest => (#queue r := rest; SOME ev)
               end
           | NONE =>
               let val evs = finishPush (!(#state r))
               in
                 #eof r := true;
                 case evs of
                   [] => NONE
                 | ev :: rest => (#queue r := rest; SOME ev)
               end)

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
    case next r of
      NONE => ()
    | SOME pair => (f pair; app f r)

  fun toList r =
    List.rev (fold (fn (ev, sp, acc) => (ev, sp) :: acc) [] r)

  (* Fragment helper for Xml.parseFragment *)
  fun parseFragmentEvents (cfg : XmlConfig.config) (s : string) : (event * XmlPos.span) list =
    let
      val d0 = mkDecoder (cfg, true)
      val (evs1, d1) = feed (d0, Word8VectorSlice.full (Byte.stringToBytes s))
      val evs2 = finishPush d1
    in
      evs1 @ evs2
    end

  (* ---- Bounded-memory streaming writer ---- *)

  datatype pending_open =
      NoOpen
    | OpenPending of {qname : XmlName.qname, qstr : string}

  type writer = {
    opts : write_options,
    emit : string -> unit,
    wroteDecl : bool ref,
    wroteAny : bool ref,
    sawDoctype : bool ref,
    sawRoot : bool ref,
    closedRoot : bool ref,
    stack : (XmlName.qname * string) list ref,
    pending : pending_open ref,
    trailingBrackets : int ref
  }

  fun writerToSink (opts : write_options) (emit : string -> unit) : writer =
    let
      val w : writer = {
        opts = opts, emit = emit,
        wroteDecl = ref false, wroteAny = ref false, sawDoctype = ref false,
        sawRoot = ref false, closedRoot = ref false,
        stack = ref [], pending = ref NoOpen, trailingBrackets = ref 0
      }
      val () =
        if #writeXmlDecl opts then
          let
            val vstr = case #version opts of XmlName.V1_0 => "1.0" | XmlName.V1_1 => "1.1"
            val encStr = Encoding.name (#encoding opts)
          in
            #wroteDecl w := true;
            #wroteAny w := true;
            emit ("<?xml version=\"" ^ vstr ^ "\" encoding=\"" ^ encStr ^ "\"?>")
          end
        else ()
    in
      w
    end

  fun writerToTextStream (opts : write_options) (outs : TextIO.outstream) : writer =
    writerToSink opts (fn s => TextIO.output (outs, s))

  fun writerToByteSink (opts : write_options) (emitBytes : Word8VectorSlice.slice -> unit) : writer =
    let
      val enc = #encoding opts
      val bomWritten = ref false
      fun emitVec bv =
        if Word8Vector.length bv = 0 then ()
        else emitBytes (Word8VectorSlice.full bv)
      fun writeBomIfNeeded () =
        if !bomWritten then ()
        else
          (bomWritten := true;
           case enc of
             Encoding.Utf16 => emitVec (Encoding.bomBytes Encoding.BomUtf16BE)
           | Encoding.Utf16BE => emitVec (Encoding.bomBytes Encoding.BomUtf16BE)
           | Encoding.Utf16LE => emitVec (Encoding.bomBytes Encoding.BomUtf16LE)
           | Encoding.Utf32 => emitVec (Encoding.bomBytes Encoding.BomUtf32BE)
           | Encoding.Utf32BE => emitVec (Encoding.bomBytes Encoding.BomUtf32BE)
           | Encoding.Utf32LE => emitVec (Encoding.bomBytes Encoding.BomUtf32LE)
           | _ => ())
      val encForChunk =
        case enc of
          Encoding.Utf16 => Encoding.Utf16BE
        | Encoding.Utf32 => Encoding.Utf32BE
        | s => s
      fun emitUtf8Ascii s =
        let
          val n = size s
          fun allAscii i =
            if i >= n then true
            else if Char.ord (String.sub (s, i)) < 128 then allAscii (i + 1)
            else false
        in
          if n = 0 then ()
          else if allAscii 0 then emitBytes (Word8VectorSlice.full (Byte.stringToBytes s))
          else emitVec (Encoding.encodeString (Encoding.Utf8, s))
        end
      fun emit s =
        if encForChunk = Encoding.Utf8 then emitUtf8Ascii s
        else
          (writeBomIfNeeded ();
           emitVec (Encoding.encodeString (encForChunk, s)))
    in
      writerToSink opts emit
    end

  fun writerToBinStream (opts : write_options) (outs : BinIO.outstream) : writer =
    writerToByteSink opts (fn sl => BinIO.output (outs, Word8VectorSlice.vector sl))

  fun closePendingStart (w : writer) =
    case !(#pending w) of
      NoOpen => ()
    | OpenPending _ => (#emit w ">"; #pending w := NoOpen)

  fun writeEvent (w : writer, ev : event) : unit =
    let
      val ver = #version (#opts w)
      val escNonAscii = (#encoding (#opts w) = Encoding.Ascii)
      val emit = #emit w
    in
      case ev of
        XmlDecl {version, encoding, standalone} =>
          if !(#wroteDecl w) then ()
          else if !(#wroteAny w) orelse !(#sawRoot w) then
            raise serError "SER-XMLDECL" "XML declaration must appear at start of document"
          else
            let
              val vstr = case version of XmlName.V1_0 => "1.0" | XmlName.V1_1 => "1.1"
              val encPart =
                case encoding of
                  SOME e => (validateEncName e; " encoding=\"" ^ e ^ "\"")
                | NONE => ""
              val sdPart =
                case standalone of
                  SOME true => " standalone=\"yes\""
                | SOME false => " standalone=\"no\""
                | NONE => ""
            in
              #wroteDecl w := true;
              #wroteAny w := true;
              emit ("<?xml version=\"" ^ vstr ^ "\"" ^ encPart ^ sdPart ^ "?>")
            end
      | Doctype {name, publicId, systemId, ...} =>
          let
            val () = if !(#sawRoot w) then raise serError "SER-DOCTYPE" "DOCTYPE after root element" else ()
            val () = if !(#sawDoctype w) then raise serError "SER-DOCTYPE" "duplicate DOCTYPE declaration" else ()
            val () = if not (XmlName.isName name) then raise serError "SER-NAME" "invalid DOCTYPE name" else ()
            val ext =
              case (publicId, systemId) of
                (SOME p, SOME s) => " PUBLIC " ^ quotePubid p ^ " " ^ quoteLiteral (ver, s)
              | (NONE, SOME s) => " SYSTEM " ^ quoteLiteral (ver, s)
              | _ => ""
          in
            #sawDoctype w := true;
            #wroteAny w := true;
            emit ("<!DOCTYPE " ^ name ^ ext ^ ">")
          end
      | StartElement {name, namespaces, attributes, ...} =>
          let
            val () = #trailingBrackets w := 0
            val () = closePendingStart w
            val () =
              if !(#closedRoot w) then
                raise serError "SER-ROOT" "cannot start second root element"
              else ()
            val () = #sawRoot w := true
            val () = #wroteAny w := true
            val qstr = validateQName name
            val () =
              if null namespaces andalso null attributes then
                emit ("<" ^ qstr)
              else
                let
                  val buf = CharBuf.new 128
                  val () = CharBuf.pushChar (buf, #"<")
                  val () = CharBuf.pushString (buf, qstr)
                  val seenNames = ref (XmlMap.empty : unit XmlMap.map)
                  fun addAttr (aname, aval) =
                    case XmlMap.find (!seenNames, aname) of
                      SOME _ =>
                        raise serError "SER-DUP-ATTR" ("duplicate attribute '" ^ aname ^ "'")
                    | NONE =>
                        let
                          val esc = escapeAttr (ver, escNonAscii, aval)
                        in
                          seenNames := XmlMap.insert (!seenNames, aname, ());
                          CharBuf.pushChar (buf, #" ");
                          CharBuf.pushString (buf, aname);
                          CharBuf.pushString (buf, "=\"");
                          CharBuf.pushString (buf, esc);
                          CharBuf.pushChar (buf, #"\"")
                        end
                  val () =
                    List.app
                      (fn {prefix, uri} =>
                        case prefix of
                          NONE => addAttr ("xmlns", uri)
                        | SOME p =>
                            if not (XmlName.isNCName p) orelse p = "xmlns" then
                              raise serError "SER-NAME" ("invalid namespace prefix '" ^ p ^ "'")
                            else addAttr ("xmlns:" ^ p, uri))
                      namespaces
                  val () =
                    List.app
                      (fn {name = aq, value, ...} =>
                        addAttr (validateQName aq, value))
                      attributes
                in
                  emit (CharBuf.toString buf)
                end
            val () = #stack w := (name, qstr) :: !(#stack w)
            val () = #pending w := OpenPending {qname = name, qstr = qstr}
          in () end
      | EndElement qname =>
          ( #trailingBrackets w := 0;
            case !(#stack w) of
             [] => raise serError "SER-UNBALANCED" "EndElement with no open StartElement"
           | (openQ, openStr) :: rest =>
               let
                 val qstr = validateQName qname
                 val () =
                   if openStr <> qstr orelse not (XmlName.equalExpanded (openQ, qname)) then
                     raise serError "SER-MISMATCH"
                       ("EndElement '" ^ qstr ^ "' does not match StartElement '" ^ openStr ^ "'")
                   else ()
                 val () =
                   case !(#pending w) of
                     OpenPending _ =>
                       (#pending w := NoOpen;
                        if #emptyElementSyntax (#opts w) then emit "/>"
                        else emit ("></" ^ openStr ^ ">"))
                   | NoOpen => emit ("</" ^ openStr ^ ">")
                 val () = #stack w := rest
                 val () = if null rest then #closedRoot w := true else ()
               in () end)
      | Characters {text, ...} =>
          let
            val () =
              if null (!(#stack w)) then
                raise serError "SER-PROLOG-TEXT" "Characters outside root element"
              else ()
            val () = closePendingStart w
          in
            if size text > 0 then
              let val (esc, br) = escapeTextWithState (ver, escNonAscii, !(#trailingBrackets w), text)
              in #trailingBrackets w := br; emit esc end
            else ()
          end
      | Comment body =>
          let
            val () = #trailingBrackets w := 0
            val () = closePendingStart w
            val () = validateComment (ver, body)
            val () = #wroteAny w := true
          in
            emit ("<!--" ^ body ^ "-->")
          end
      | PI {target, data} =>
          let
            val () = #trailingBrackets w := 0
            val () = closePendingStart w
            val () = validatePI (ver, target, data)
            val () = #wroteAny w := true
          in
            if size data = 0 then emit ("<?" ^ target ^ "?>")
            else emit ("<?" ^ target ^ " " ^ data ^ "?>")
          end
      | UnexpandedEntity name =>
          let
            val () = #trailingBrackets w := 0
            val () = closePendingStart w
            val () =
              if not (XmlName.isName name) then
                raise serError "SER-NAME" ("invalid entity reference name '" ^ name ^ "'")
              else ()
            val () = #wroteAny w := true
          in
            emit ("&" ^ name ^ ";")
          end
    end

  fun finishWriter (w : writer) : unit =
    (closePendingStart w;
     if not (!(#sawRoot w)) then
       raise serError "SER-NO-ROOT" "finished XML stream without writing a root element"
     else
       case !(#stack w) of
         [] => ()
       | (_, openStr) :: _ =>
           raise serError "SER-UNCLOSED" ("unclosed element '<" ^ openStr ^ ">' at finishWriter"))
end

(* Implements: XML_STREAM *)
structure XmlStream :> XML_STREAM =
struct
  type ns_decl = XmlStreamCore.ns_decl
  type raw_attr = XmlStreamCore.raw_attr
  datatype event = datatype XmlStreamCore.event
  type reader = XmlStreamCore.reader
  type push_decoder = XmlStreamCore.push_decoder
  type writer = XmlStreamCore.writer
  type write_options = XmlStreamCore.write_options

  val fromString = XmlStreamCore.fromString
  val fromSubstring = XmlStreamCore.fromSubstring
  val fromBytes = XmlStreamCore.fromBytes
  val fromBinStream = XmlStreamCore.fromBinStream
  val fromTextStream = XmlStreamCore.fromTextStream
  val fromChunks = XmlStreamCore.fromChunks
  val next = XmlStreamCore.next
  val fold = XmlStreamCore.fold
  val app = XmlStreamCore.app
  val toList = XmlStreamCore.toList

  val pushDecoder = XmlStreamCore.pushDecoder
  val feed = XmlStreamCore.feed
  val finishPush = XmlStreamCore.finishPush

  val defaultWriteOptions = XmlStreamCore.defaultWriteOptions
  val writerToSink = XmlStreamCore.writerToSink
  val writerToTextStream = XmlStreamCore.writerToTextStream
  val writerToBinStream = XmlStreamCore.writerToBinStream
  val writerToByteSink = XmlStreamCore.writerToByteSink
  val writeEvent = XmlStreamCore.writeEvent
  val finishWriter = XmlStreamCore.finishWriter
end
