(* WHATWG HTML Living Standard section 13.2.5 tokenizer state machine, push decoder and
   pull reader, shared by HtmlStream (streaming tokenization) and HtmlTree,
   which drives the tokenizer state from tree construction (section 13.2.6) through the
   synchronous sink of `drive`. Internal to the library. *)

structure HtmlTokenizer =
struct
  datatype initial_state =
      DataState
    | RcdataState
    | RawtextState
    | ScriptDataState
    | PlaintextState
    | CdataSectionState

  datatype token_mode =
      TrackContext
    | RawSpec of {
        initialState : initial_state,
        lastStartTag : string option,
        allowCdata : bool
      }

  type raw_attr = {name : string, value : string}

  datatype token =
      Doctype of {
        name : string option,
        publicId : string option,
        systemId : string option,
        forceQuirks : bool
      }
    | StartTag of {
        name : string,
        attributes : raw_attr list,
        selfClosing : bool
      }
    | EndTag of {
        name : string,
        attributes : raw_attr list,
        selfClosing : bool
      }
    | Comment of string
    | ProcessingInstruction of {target : string, data : string}
    | Characters of string
    | Eof

  datatype state =
      S_Data
    | S_Rcdata
    | S_Rawtext
    | S_ScriptData
    | S_Plaintext
    | S_TagOpen
    | S_EndTagOpen
    | S_TagName
    | S_RcdataLessThanSign
    | S_RcdataEndTagOpen
    | S_RcdataEndTagName
    | S_RawtextLessThanSign
    | S_RawtextEndTagOpen
    | S_RawtextEndTagName
    | S_ScriptDataLessThanSign
    | S_ScriptDataEndTagOpen
    | S_ScriptDataEndTagName
    | S_ScriptDataEscapeStart
    | S_ScriptDataEscapeStartDash
    | S_ScriptDataEscaped
    | S_ScriptDataEscapedDash
    | S_ScriptDataEscapedDashDash
    | S_ScriptDataEscapedLessThanSign
    | S_ScriptDataEscapedEndTagOpen
    | S_ScriptDataEscapedEndTagName
    | S_ScriptDataDoubleEscapeStart
    | S_ScriptDataDoubleEscaped
    | S_ScriptDataDoubleEscapedDash
    | S_ScriptDataDoubleEscapedDashDash
    | S_ScriptDataDoubleEscapedLessThanSign
    | S_ScriptDataDoubleEscapeEnd
    | S_BeforeAttributeName
    | S_AttributeName
    | S_AfterAttributeName
    | S_BeforeAttributeValue
    | S_AttributeValueDoubleQuoted
    | S_AttributeValueSingleQuoted
    | S_AttributeValueUnquoted
    | S_AfterAttributeValueQuoted
    | S_SelfClosingStartTag
    | S_BogusComment
    | S_ProcessingInstructionOpen
    | S_ProcessingInstructionTarget
    | S_AfterProcessingInstructionTarget
    | S_ProcessingInstructionData
    | S_ProcessingInstructionQuestionable
    | S_MarkupDeclarationOpen
    | S_CommentStart
    | S_CommentStartDash
    | S_Comment
    | S_CommentLessThanSign
    | S_CommentLessThanSignBang
    | S_CommentLessThanSignBangDash
    | S_CommentLessThanSignBangDashDash
    | S_CommentEndDash
    | S_CommentEnd
    | S_CommentEndBang
    | S_Doctype
    | S_BeforeDoctypeName
    | S_DoctypeName
    | S_AfterDoctypeName
    | S_AfterDoctypePublicKeyword
    | S_BeforeDoctypePublicId
    | S_DoctypePublicIdDoubleQuoted
    | S_DoctypePublicIdSingleQuoted
    | S_AfterDoctypePublicId
    | S_BetweenDoctypePublicAndSystemIds
    | S_AfterDoctypeSystemKeyword
    | S_BeforeDoctypeSystemId
    | S_DoctypeSystemIdDoubleQuoted
    | S_DoctypeSystemIdSingleQuoted
    | S_AfterDoctypeSystemId
    | S_BogusDoctype
    | S_CdataSection
    | S_CdataSectionBracket
    | S_CdataSectionEnd
    | S_CharacterReference
    | S_NamedCharacterReference
    | S_AmbiguousAmpersand
    | S_NumericCharacterReference
    | S_HexCharacterReferenceStart
    | S_DecCharacterReferenceStart
    | S_HexCharacterReference
    | S_DecCharacterReference
    | S_NumericCharacterReferenceEnd

  fun stateFromInitial s =
    case s of
        DataState => S_Data
      | RcdataState => S_Rcdata
      | RawtextState => S_Rawtext
      | ScriptDataState => S_ScriptData
      | PlaintextState => S_Plaintext
      | CdataSectionState => S_CdataSection

  val isAlpha = Ascii.isAlpha
  val isDigit = Ascii.isDigit
  val isHexDigit = Ascii.isHexDigit
  fun hexVal c = Option.getOpt (Ascii.hexVal c, 0)
  val toLowerChar = Ascii.toLowerChar
  val toLowerStr = Ascii.toLower

  fun isWhitespace c =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\f"

  type push_decoder = {
    cfg : HtmlConfig.config,
    mode : token_mode,
    byteDecoder : Encoding.decoder ref,
    enc : Encoding.scheme ref,
    state : state ref,
    returnState : state ref,
    pos : HtmlPos.pos ref,
    spanStart : HtmlPos.pos ref,
    sawCR : bool ref,
    pendingTokens : (token * HtmlPos.span) list ref,
    errors : HtmlPos.error list ref,
    errorCount : int ref,
    curTagName : CharBuf.t,
    curIsEndTag : bool ref,
    curAttrs : (string * string) list ref,
    curAttrCount : int ref,
    curAttrName : CharBuf.t,
    curAttrVal : CharBuf.t,
    curSelfClosing : bool ref,
    curComment : CharBuf.t,
    curDoctypeName : CharBuf.t,
    curHasDoctypeName : bool ref,
    curPublicId : CharBuf.t,
    curHasPublicId : bool ref,
    curSystemId : CharBuf.t,
    curHasSystemId : bool ref,
    curForceQuirks : bool ref,
    tempBuffer : CharBuf.t,
    charBuf : CharBuf.t,
    numRefCode : int ref,
    lastStartTag : string option ref,
    allowCdata : bool ref,
    inHead : bool ref,
    bytesProcessed : IntInf.int ref,
    sink : (token * HtmlPos.span -> unit) option ref
  }

  fun cloneBuf (b : CharBuf.t) : CharBuf.t =
    let
      val n = CharBuf.length b
      val b' = CharBuf.new (Int.max (32, n))
      val () = if n > 0 then CharBuf.pushString (b', CharBuf.toString b) else ()
    in
      b'
    end

  fun cloneDecoder (dec : push_decoder) : push_decoder =
    {
      cfg = #cfg dec,
      mode = #mode dec,
      byteDecoder = ref (!(#byteDecoder dec)),
      enc = ref (!(#enc dec)),
      state = ref (!(#state dec)),
      returnState = ref (!(#returnState dec)),
      pos = ref (!(#pos dec)),
      spanStart = ref (!(#spanStart dec)),
      sawCR = ref (!(#sawCR dec)),
      pendingTokens = ref (!(#pendingTokens dec)),
      errors = ref (!(#errors dec)),
      errorCount = ref (!(#errorCount dec)),
      curTagName = cloneBuf (#curTagName dec),
      curIsEndTag = ref (!(#curIsEndTag dec)),
      curAttrs = ref (!(#curAttrs dec)),
      curAttrCount = ref (!(#curAttrCount dec)),
      curAttrName = cloneBuf (#curAttrName dec),
      curAttrVal = cloneBuf (#curAttrVal dec),
      curSelfClosing = ref (!(#curSelfClosing dec)),
      curComment = cloneBuf (#curComment dec),
      curDoctypeName = cloneBuf (#curDoctypeName dec),
      curHasDoctypeName = ref (!(#curHasDoctypeName dec)),
      curPublicId = cloneBuf (#curPublicId dec),
      curHasPublicId = ref (!(#curHasPublicId dec)),
      curSystemId = cloneBuf (#curSystemId dec),
      curHasSystemId = ref (!(#curHasSystemId dec)),
      curForceQuirks = ref (!(#curForceQuirks dec)),
      tempBuffer = cloneBuf (#tempBuffer dec),
      charBuf = cloneBuf (#charBuf dec),
      numRefCode = ref (!(#numRefCode dec)),
      lastStartTag = ref (!(#lastStartTag dec)),
      allowCdata = ref (!(#allowCdata dec)),
      inHead = ref (!(#inHead dec)),
      bytesProcessed = ref (!(#bytesProcessed dec)),
      sink = ref (!(#sink dec))
    }

  fun makeSpan (src, p1, p2) : HtmlPos.span =
    {source = src, startPos = p1, endPos = p2}

  fun initialDecoder (cfg : HtmlConfig.config, mode : token_mode) : push_decoder =
    let
      val enc = case HtmlConfig.encodingOf cfg of
                    SOME e => e
                  | NONE => HtmlConfig.fallbackEncodingOf cfg
      val byteDec = Encoding.decoderWith (enc, Encoding.Replace)
      val (initState, lTag, cdata) =
        case mode of
            TrackContext => (S_Data, NONE, false)
          | RawSpec {initialState, lastStartTag, allowCdata} =>
              (stateFromInitial initialState, lastStartTag, allowCdata)
    in
      {
        cfg = cfg,
        mode = mode,
        byteDecoder = ref byteDec,
        enc = ref enc,
        state = ref initState,
        returnState = ref S_Data,
        pos = ref HtmlPos.start,
        spanStart = ref HtmlPos.start,
        sawCR = ref false,
        pendingTokens = ref [],
        errors = ref [],
        errorCount = ref 0,
        curTagName = CharBuf.new 32,
        curIsEndTag = ref false,
        curAttrs = ref [],
        curAttrCount = ref 0,
        curAttrName = CharBuf.new 32,
        curAttrVal = CharBuf.new 64,
        curSelfClosing = ref false,
        curComment = CharBuf.new 64,
        curDoctypeName = CharBuf.new 32,
        curHasDoctypeName = ref false,
        curPublicId = CharBuf.new 64,
        curHasPublicId = ref false,
        curSystemId = CharBuf.new 64,
        curHasSystemId = ref false,
        curForceQuirks = ref false,
        tempBuffer = CharBuf.new 32,
        charBuf = CharBuf.new 256,
        numRefCode = ref 0,
        lastStartTag = ref lTag,
        allowCdata = ref cdata,
        inHead = ref false,
        bytesProcessed = ref (IntInf.fromInt 0),
        sink = ref NONE
      }
    end

  fun pushDecoder cfg = initialDecoder (cfg, TrackContext)
  fun pushDecoderWith cfg mode = initialDecoder (cfg, mode)

  fun checkTokenBytes (dec : push_decoder, b : CharBuf.t, extra : int) : unit =
    case #maxTokenBytes (HtmlConfig.limitsOf (#cfg dec)) of
        SOME maxB =>
          if CharBuf.length b + extra > maxB then
            raise HtmlPos.HtmlError {
              category = HtmlPos.Limit,
              code = "max-token-bytes-exceeded",
              message = "maximum token byte size exceeded (" ^ Int.toString maxB ^ ")",
              span = makeSpan (HtmlConfig.sourceNameOf (#cfg dec), !(#spanStart dec), !(#pos dec)),
              context = NONE
            }
          else ()
      | NONE => ()

  fun pushCharBuf (dec : push_decoder, b : CharBuf.t, c : char) : unit =
    (checkTokenBytes (dec, b, 1); CharBuf.pushChar (b, c))

  fun pushStrBuf (dec : push_decoder, b : CharBuf.t, s : string) : unit =
    (checkTokenBytes (dec, b, String.size s); CharBuf.pushString (b, s))

  fun setCharBuf (dec : push_decoder, b : CharBuf.t, c : char) : unit =
    (CharBuf.clear b; checkTokenBytes (dec, b, 1); CharBuf.pushChar (b, c))

  fun setStrBuf (dec : push_decoder, b : CharBuf.t, s : string) : unit =
    (CharBuf.clear b; checkTokenBytes (dec, b, String.size s); CharBuf.pushString (b, s))

  fun pushCpBuf (dec : push_decoder, b : CharBuf.t, cp : int) : unit =
    if cp < 128 then pushCharBuf (dec, b, chr cp)
    else pushStrBuf (dec, b, Utf8.encode cp)

  fun checkInputBytes (dec : push_decoder) : unit =
    case #maxInputBytes (HtmlConfig.limitsOf (#cfg dec)) of
        SOME maxB =>
          if !(#bytesProcessed dec) > IntInf.fromInt maxB then
            raise HtmlPos.HtmlError {
              category = HtmlPos.Limit,
              code = "max-input-bytes-exceeded",
              message = "maximum input byte size exceeded (" ^ Int.toString maxB ^ ")",
              span = makeSpan (HtmlConfig.sourceNameOf (#cfg dec), !(#pos dec), !(#pos dec)),
              context = NONE
            }
          else ()
      | NONE => ()

  fun addError (dec : push_decoder, code, msg) : unit =
    let
      val p = !(#pos dec)
      val sp = makeSpan (HtmlConfig.sourceNameOf (#cfg dec), p, p)
      val err : HtmlPos.error = {
        category = HtmlPos.Tokenize,
        code = code,
        message = msg,
        span = sp,
        context = NONE
      }
    in
      if HtmlConfig.strictErrorsOf (#cfg dec) then
        raise HtmlPos.HtmlError err
      else if HtmlConfig.collectErrorsOf (#cfg dec) then
        let
          val maxErrs = #maxErrors (HtmlConfig.limitsOf (#cfg dec))
        in
          case maxErrs of
              SOME m =>
                if !(#errorCount dec) >= m then
                  raise HtmlPos.HtmlError {
                    category = HtmlPos.Limit,
                    code = "max-errors-exceeded",
                    message = "maximum parse errors exceeded",
                    span = sp,
                    context = NONE
                  }
                else
                  (#errors dec := err :: !(#errors dec);
                   #errorCount dec := !(#errorCount dec) + 1)
            | NONE =>
                (#errors dec := err :: !(#errors dec);
                 #errorCount dec := !(#errorCount dec) + 1)
        end
      else ()
    end

  (* Hands a token to the driving sink, or queues it for `feed`. *)
  fun deliver (dec : push_decoder, item : token * HtmlPos.span) : unit =
    case !(#sink dec) of
        SOME f => f item
      | NONE => #pendingTokens dec := item :: !(#pendingTokens dec)

  fun flushChars (dec : push_decoder) : unit =
    let val b = #charBuf dec in
      if CharBuf.isEmpty b then ()
      else
        let
          val tok = Characters (CharBuf.toString b)
          val sp = makeSpan (HtmlConfig.sourceNameOf (#cfg dec), !(#spanStart dec), !(#pos dec))
        in
          CharBuf.clear b;
          #spanStart dec := !(#pos dec);
          deliver (dec, (tok, sp))
        end
    end

  fun appendChar (dec : push_decoder, c : char) : unit =
    let val b = #charBuf dec in
      if CharBuf.isEmpty b then #spanStart dec := !(#pos dec) else ();
      pushCharBuf (dec, b, c)
    end

  fun appendString (dec : push_decoder, strVal : string) : unit =
    let val b = #charBuf dec in
      if CharBuf.isEmpty b then #spanStart dec := !(#pos dec) else ();
      pushStrBuf (dec, b, strVal)
    end

  fun emitToken (dec : push_decoder, tok : token) : unit =
    let
      val () = flushChars dec
      val sp = makeSpan (HtmlConfig.sourceNameOf (#cfg dec), !(#spanStart dec), !(#pos dec))
    in
      #spanStart dec := !(#pos dec);
      deliver (dec, (tok, sp))
    end

  fun commitCurrentAttr (dec : push_decoder) : unit =
    if CharBuf.isEmpty (#curAttrName dec) then ()
    else
      let
        val () =
          case #maxAttributes (HtmlConfig.limitsOf (#cfg dec)) of
              SOME maxA =>
                if !(#curAttrCount dec) >= maxA then
                  raise HtmlPos.HtmlError {
                    category = HtmlPos.Limit,
                    code = "max-attributes-exceeded",
                    message = "maximum attribute count exceeded (" ^ Int.toString maxA ^ ")",
                    span = makeSpan (HtmlConfig.sourceNameOf (#cfg dec), !(#spanStart dec), !(#pos dec)),
                    context = NONE
                  }
                else ()
            | NONE => ()
        val name = CharBuf.toString (#curAttrName dec)
        val value = CharBuf.toString (#curAttrVal dec)
      in
        #curAttrs dec := (name, value) :: !(#curAttrs dec);
        #curAttrCount dec := !(#curAttrCount dec) + 1;
        CharBuf.clear (#curAttrName dec);
        CharBuf.clear (#curAttrVal dec)
      end

  fun finishTagToken (dec : push_decoder) : unit =
    let
      val () = commitCurrentAttr dec
      val rawAttrs = List.rev (!(#curAttrs dec))
      fun filterDup ([], _, acc, dup) = (List.rev acc, dup)
        | filterDup ((name, value) :: rest, seen, acc, dup) =
            if StringSet.member (seen, name) then
              filterDup (rest, seen, acc, true)
            else
              filterDup (rest, StringSet.add (seen, name), {name = name, value = value} :: acc, dup)
      val (attrs, hadDup) = filterDup (rawAttrs, StringSet.empty, [], false)
      val () = if hadDup then addError (dec, "duplicate-attribute", "duplicate attribute name") else ()
      val tagName = CharBuf.toString (#curTagName dec)
      val isEnd = !(#curIsEndTag dec)
      val tok =
        if isEnd then
          EndTag {name = tagName, attributes = attrs, selfClosing = !(#curSelfClosing dec)}
        else
          StartTag {name = tagName, attributes = attrs, selfClosing = !(#curSelfClosing dec)}

      (* The next state and the last start tag are settled before the token is
         delivered, so a driving sink (tree construction) can override the
         state the tokenizer continues in (WHATWG section 13.2.6). *)
      val () =
        if tagName = "head" then #inHead dec := not isEnd
        else if tagName = "body" andalso not isEnd then #inHead dec := false
        else ()

      val nextState =
        case #mode dec of
            TrackContext =>
              if not isEnd then
                if HtmlTables.isScriptElement tagName then S_ScriptData
                else if HtmlTables.isRcdataElement tagName then S_Rcdata
                else if HtmlTables.isRawTextElement tagName orelse (tagName = "noscript" andalso HtmlConfig.scriptingOf (#cfg dec)) then S_Rawtext
                else if HtmlTables.isPlaintextElement tagName then S_Plaintext
                else S_Data
              else S_Data
          | _ => S_Data
    in
      #state dec := nextState;
      CharBuf.clear (#curTagName dec);
      #curIsEndTag dec := false;
      #curAttrs dec := [];
      #curAttrCount dec := 0;
      CharBuf.clear (#curAttrName dec);
      CharBuf.clear (#curAttrVal dec);
      #curSelfClosing dec := false;
      CharBuf.clear (#tempBuffer dec);
      if not isEnd then #lastStartTag dec := SOME tagName else ();
      emitToken (dec, tok)
    end

  fun isAppropriateEndTag (dec : push_decoder) : bool =
    case !(#lastStartTag dec) of
        SOME lTag => toLowerStr (CharBuf.toString (#curTagName dec)) = toLowerStr lTag
      | NONE => false

  (* Appends code point `cp` as script data text: NULL becomes U+FFFD with an
     `unexpected-null-character` error (WHATWG 13.2.5.20 to 13.2.5.28). *)
  fun appendScriptCp (dec : push_decoder, cp : int) : unit =
    if cp = 0 then
      (addError (dec, "unexpected-null-character", "null character");
       appendString (dec, "\239\191\189"))
    else if cp < 128 then appendChar (dec, chr cp)
    else appendString (dec, Utf8.encode cp)

  (* Appends code point `cp` into a DOCTYPE CharBuf with `maxTokenBytes` check:
     NULL becomes U+FFFD with an `unexpected-null-character` error (WHATWG
     13.2.5.54 to 13.2.5.67). *)
  fun pushDtCp (dec : push_decoder, buf : CharBuf.t, cp : int) : unit =
    if cp = 0 then
      (addError (dec, "unexpected-null-character", "null character in doctype");
       pushStrBuf (dec, buf, "\239\191\189"))
    else pushCpBuf (dec, buf, cp)

  fun resetDoctype (dec : push_decoder) : unit =
    (CharBuf.clear (#curDoctypeName dec);
     #curHasDoctypeName dec := false;
     CharBuf.clear (#curPublicId dec);
     #curHasPublicId dec := false;
     CharBuf.clear (#curSystemId dec);
     #curHasSystemId dec := false;
     #curForceQuirks dec := false;
     CharBuf.clear (#tempBuffer dec))

  fun currentDoctype (dec : push_decoder, fq : bool) : token =
    Doctype {
      name = if !(#curHasDoctypeName dec) then SOME (CharBuf.toString (#curDoctypeName dec)) else NONE,
      publicId = if !(#curHasPublicId dec) then SOME (CharBuf.toString (#curPublicId dec)) else NONE,
      systemId = if !(#curHasSystemId dec) then SOME (CharBuf.toString (#curSystemId dec)) else NONE,
      forceQuirks = fq
    }

  fun clearTagAttrs (dec : push_decoder) : unit =
    (#curAttrs dec := [];
     #curAttrCount dec := 0;
     CharBuf.clear (#curAttrName dec);
     CharBuf.clear (#curAttrVal dec);
     #curSelfClosing dec := false)

  (* Emits the processing instruction token of the target in `curTagName` and
     the data in `curComment`. *)
  fun emitProcessingInstruction (dec : push_decoder) : unit =
    let
      val tok = ProcessingInstruction {target = CharBuf.toString (#curTagName dec), data = CharBuf.toString (#curComment dec)}
    in
      CharBuf.clear (#curTagName dec);
      CharBuf.clear (#curComment dec);
      emitToken (dec, tok)
    end

  (* Step the state machine on a single Unicode code point.
     Returns reconsumeFlag. *)
  fun step (dec : push_decoder, cp : int) : bool =
    let
      val ch = if cp >= 0 andalso cp < 128 then chr cp else #"\000"
      val isEof = cp < 0
    in
      case !(#state dec) of
          S_Data =>
            if isEof then
              (emitToken (dec, Eof); false)
            else if ch = #"&" then
              (#returnState dec := S_Data; #state dec := S_CharacterReference; false)
            else if ch = #"<" then
              (#state dec := S_TagOpen; #spanStart dec := !(#pos dec); false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null character in data");
               appendChar (dec, #"\000"); false)
            else
              (if cp < 128 then appendChar (dec, ch) else appendString (dec, Utf8.encode cp); false)

        | S_Rcdata =>
            if isEof then
              (emitToken (dec, Eof); false)
            else if ch = #"&" then
              (#returnState dec := S_Rcdata; #state dec := S_CharacterReference; false)
            else if ch = #"<" then
              (#state dec := S_RcdataLessThanSign; false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null character in rcdata");
               appendString (dec, "\239\191\189"); false)
            else
              (if cp < 128 then appendChar (dec, ch) else appendString (dec, Utf8.encode cp); false)

        | S_Rawtext =>
            if isEof then
              (emitToken (dec, Eof); false)
            else if ch = #"<" then
              (#state dec := S_RawtextLessThanSign; false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null character in rawtext");
               appendString (dec, "\239\191\189"); false)
            else
              (if cp < 128 then appendChar (dec, ch) else appendString (dec, Utf8.encode cp); false)

        | S_ScriptData =>
            if isEof then
              (emitToken (dec, Eof); false)
            else if ch = #"<" then
              (#state dec := S_ScriptDataLessThanSign; false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null character in script");
               appendString (dec, "\239\191\189"); false)
            else
              (if cp < 128 then appendChar (dec, ch) else appendString (dec, Utf8.encode cp); false)

        | S_Plaintext =>
            if isEof then
              (emitToken (dec, Eof); false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null character in plaintext");
               appendString (dec, "\239\191\189"); false)
            else
              (if cp < 128 then appendChar (dec, ch) else appendString (dec, Utf8.encode cp); false)

        | S_TagOpen =>
            if isEof then
              (addError (dec, "eof-before-tag-name", "EOF before tag name");
               appendChar (dec, #"<");
               emitToken (dec, Eof); false)
            else if ch = #"!" then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_MarkupDeclarationOpen; false)
            else if ch = #"/" then
              (#state dec := S_EndTagOpen; false)
            else if isAlpha ch then
              (#state dec := S_TagName;
               setCharBuf (dec, #curTagName dec, toLowerChar ch);
               #curIsEndTag dec := false;
               #curAttrs dec := [];
               #curAttrCount dec := 0;
               CharBuf.clear (#curAttrName dec);
               CharBuf.clear (#curAttrVal dec);
               #curSelfClosing dec := false; false)
            else if ch = #"?" then
              (CharBuf.clear (#tempBuffer dec);
               #state dec := S_ProcessingInstructionOpen; false)
            else
              (addError (dec, "invalid-first-character-of-tag-name", "invalid first char of tag name");
               appendChar (dec, #"<");
               #state dec := S_Data; true)

        | S_EndTagOpen =>
            if isEof then
              (addError (dec, "eof-before-tag-name", "EOF before end tag name");
               appendString (dec, "</");
               emitToken (dec, Eof); false)
            else if ch = #">" then
              (addError (dec, "missing-end-tag-name", "missing end tag name");
               #state dec := S_Data; false)
            else if isAlpha ch then
              (#state dec := S_TagName;
               setCharBuf (dec, #curTagName dec, toLowerChar ch);
               #curIsEndTag dec := true;
               #curAttrs dec := [];
               #curAttrCount dec := 0;
               CharBuf.clear (#curAttrName dec);
               CharBuf.clear (#curAttrVal dec);
               #curSelfClosing dec := false; false)
            else
              (addError (dec, "invalid-first-character-of-tag-name", "invalid char after end tag");
               #state dec := S_BogusComment;
               CharBuf.clear (#curComment dec); true)

        | S_TagName =>
            if isEof then
              (addError (dec, "eof-in-tag", "EOF in tag name");
               emitToken (dec, Eof); false)
            else if isWhitespace ch then
              (#state dec := S_BeforeAttributeName; false)
            else if ch = #"/" then
              (#state dec := S_SelfClosingStartTag; false)
            else if ch = #">" then
              (finishTagToken dec; false)
            else if isAlpha ch then
              (pushCharBuf (dec, #curTagName dec, toLowerChar ch); false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null character in tag name");
               pushStrBuf (dec, #curTagName dec, "\239\191\189"); false)
            else
              (pushCpBuf (dec, #curTagName dec, cp); false)

        | S_RcdataLessThanSign =>
            if ch = #"/" then
              (#state dec := S_RcdataEndTagOpen; CharBuf.clear (#tempBuffer dec); false)
            else
              (appendChar (dec, #"<"); #state dec := S_Rcdata; true)

        | S_RcdataEndTagOpen =>
            if isAlpha ch then
              (#state dec := S_RcdataEndTagName;
               setCharBuf (dec, #curTagName dec, toLowerChar ch);
               #curIsEndTag dec := true;
               clearTagAttrs dec;
               setCharBuf (dec, #tempBuffer dec, ch); false)
            else
              (appendString (dec, "</"); #state dec := S_Rcdata; true)

        | S_RcdataEndTagName =>
            if isAlpha ch then
              (pushCharBuf (dec, #curTagName dec, toLowerChar ch);
               pushCharBuf (dec, #tempBuffer dec, ch); false)
            else if isAppropriateEndTag dec andalso isWhitespace ch then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_BeforeAttributeName; false)
            else if isAppropriateEndTag dec andalso ch = #"/" then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_SelfClosingStartTag; false)
            else if isAppropriateEndTag dec andalso ch = #">" then
              (finishTagToken dec; false)
            else
              (appendString (dec, "</" ^ CharBuf.toString (#tempBuffer dec));
               CharBuf.clear (#tempBuffer dec); #state dec := S_Rcdata; true)

        | S_RawtextLessThanSign =>
            if ch = #"/" then
              (#state dec := S_RawtextEndTagOpen; CharBuf.clear (#tempBuffer dec); false)
            else
              (appendChar (dec, #"<"); #state dec := S_Rawtext; true)

        | S_RawtextEndTagOpen =>
            if isAlpha ch then
              (#state dec := S_RawtextEndTagName;
               setCharBuf (dec, #curTagName dec, toLowerChar ch);
               #curIsEndTag dec := true;
               clearTagAttrs dec;
               setCharBuf (dec, #tempBuffer dec, ch); false)
            else
              (appendString (dec, "</"); #state dec := S_Rawtext; true)

        | S_RawtextEndTagName =>
            if isAlpha ch then
              (pushCharBuf (dec, #curTagName dec, toLowerChar ch);
               pushCharBuf (dec, #tempBuffer dec, ch); false)
            else if isAppropriateEndTag dec andalso isWhitespace ch then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_BeforeAttributeName; false)
            else if isAppropriateEndTag dec andalso ch = #"/" then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_SelfClosingStartTag; false)
            else if isAppropriateEndTag dec andalso ch = #">" then
              (finishTagToken dec; false)
            else
              (appendString (dec, "</" ^ CharBuf.toString (#tempBuffer dec));
               CharBuf.clear (#tempBuffer dec); #state dec := S_Rawtext; true)

        | S_ScriptDataLessThanSign =>
            if ch = #"/" then
              (#state dec := S_ScriptDataEndTagOpen; CharBuf.clear (#tempBuffer dec); false)
            else if ch = #"!" then
              (appendString (dec, "<!"); #state dec := S_ScriptDataEscapeStart; false)
            else
              (appendChar (dec, #"<"); #state dec := S_ScriptData; true)

        | S_ScriptDataEndTagOpen =>
            if isAlpha ch then
              (#state dec := S_ScriptDataEndTagName;
               setCharBuf (dec, #curTagName dec, toLowerChar ch);
               #curIsEndTag dec := true;
               clearTagAttrs dec;
               setCharBuf (dec, #tempBuffer dec, ch); false)
            else
              (appendString (dec, "</"); #state dec := S_ScriptData; true)

        | S_ScriptDataEndTagName =>
            if isAlpha ch then
              (pushCharBuf (dec, #curTagName dec, toLowerChar ch);
               pushCharBuf (dec, #tempBuffer dec, ch); false)
            else if isAppropriateEndTag dec andalso isWhitespace ch then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_BeforeAttributeName; false)
            else if isAppropriateEndTag dec andalso ch = #"/" then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_SelfClosingStartTag; false)
            else if isAppropriateEndTag dec andalso ch = #">" then
              (finishTagToken dec; false)
            else
              (appendString (dec, "</" ^ CharBuf.toString (#tempBuffer dec));
               CharBuf.clear (#tempBuffer dec); #state dec := S_ScriptData; true)

        | S_ScriptDataEscapeStart =>
            if ch = #"-" then
              (appendChar (dec, #"-"); #state dec := S_ScriptDataEscapeStartDash; false)
            else
              (#state dec := S_ScriptData; true)

        | S_ScriptDataEscapeStartDash =>
            if ch = #"-" then
              (appendChar (dec, #"-"); #state dec := S_ScriptDataEscapedDashDash; false)
            else
              (#state dec := S_ScriptData; true)

        | S_ScriptDataEscaped =>
            if isEof then
              (addError (dec, "eof-in-script-html-comment-like-text", "EOF in script comment");
               emitToken (dec, Eof); false)
            else if ch = #"-" then
              (appendChar (dec, #"-"); #state dec := S_ScriptDataEscapedDash; false)
            else if ch = #"<" then
              (#state dec := S_ScriptDataEscapedLessThanSign; false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null character");
               appendString (dec, "\239\191\189"); false)
            else
              (if cp < 128 then appendChar (dec, ch) else appendString (dec, Utf8.encode cp); false)

        | S_ScriptDataEscapedDash =>
            if isEof then
              (addError (dec, "eof-in-script-html-comment-like-text", "EOF in script comment");
               emitToken (dec, Eof); false)
            else if ch = #"-" then
              (appendChar (dec, #"-"); #state dec := S_ScriptDataEscapedDashDash; false)
            else if ch = #"<" then
              (#state dec := S_ScriptDataEscapedLessThanSign; false)
            else
              (appendScriptCp (dec, cp); #state dec := S_ScriptDataEscaped; false)

        | S_ScriptDataEscapedDashDash =>
            if isEof then
              (addError (dec, "eof-in-script-html-comment-like-text", "EOF in script comment");
               emitToken (dec, Eof); false)
            else if ch = #"-" then
              (appendChar (dec, #"-"); false)
            else if ch = #"<" then
              (#state dec := S_ScriptDataEscapedLessThanSign; false)
            else if ch = #">" then
              (appendChar (dec, #">"); #state dec := S_ScriptData; false)
            else
              (appendScriptCp (dec, cp); #state dec := S_ScriptDataEscaped; false)

        | S_ScriptDataEscapedLessThanSign =>
            if ch = #"/" then
              (#state dec := S_ScriptDataEscapedEndTagOpen; CharBuf.clear (#tempBuffer dec); false)
            else if isAlpha ch then
              (appendString (dec, "<" ^ str ch);
               #state dec := S_ScriptDataDoubleEscapeStart;
               setCharBuf (dec, #tempBuffer dec, toLowerChar ch); false)
            else
              (appendChar (dec, #"<"); #state dec := S_ScriptDataEscaped; true)

        | S_ScriptDataEscapedEndTagOpen =>
            if isAlpha ch then
              (#state dec := S_ScriptDataEscapedEndTagName;
               setCharBuf (dec, #curTagName dec, toLowerChar ch);
               #curIsEndTag dec := true;
               clearTagAttrs dec;
               setCharBuf (dec, #tempBuffer dec, ch); false)
            else
              (appendString (dec, "</"); #state dec := S_ScriptDataEscaped; true)

        | S_ScriptDataEscapedEndTagName =>
            if isAlpha ch then
              (pushCharBuf (dec, #curTagName dec, toLowerChar ch);
               pushCharBuf (dec, #tempBuffer dec, ch); false)
            else if isAppropriateEndTag dec andalso isWhitespace ch then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_BeforeAttributeName; false)
            else if isAppropriateEndTag dec andalso ch = #"/" then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_SelfClosingStartTag; false)
            else if isAppropriateEndTag dec andalso ch = #">" then
              (finishTagToken dec; false)
            else
              (appendString (dec, "</" ^ CharBuf.toString (#tempBuffer dec));
               CharBuf.clear (#tempBuffer dec); #state dec := S_ScriptDataEscaped; true)

        | S_ScriptDataDoubleEscapeStart =>
            if isWhitespace ch orelse ch = #"/" orelse ch = #">" then
              let val st = if CharBuf.toString (#tempBuffer dec) = "script" then S_ScriptDataDoubleEscaped else S_ScriptDataEscaped
              in CharBuf.clear (#tempBuffer dec); appendChar (dec, ch); #state dec := st; false end
            else if isAlpha ch then
              (appendChar (dec, ch); pushCharBuf (dec, #tempBuffer dec, toLowerChar ch); false)
            else
              (CharBuf.clear (#tempBuffer dec); #state dec := S_ScriptDataEscaped; true)

        | S_ScriptDataDoubleEscaped =>
            if isEof then
              (addError (dec, "eof-in-script-html-comment-like-text", "EOF in double escaped script");
               emitToken (dec, Eof); false)
            else if ch = #"-" then
              (appendChar (dec, #"-"); #state dec := S_ScriptDataDoubleEscapedDash; false)
            else if ch = #"<" then
              (appendChar (dec, #"<"); #state dec := S_ScriptDataDoubleEscapedLessThanSign; false)
            else
              (appendScriptCp (dec, cp); false)

        | S_ScriptDataDoubleEscapedDash =>
            if isEof then
              (addError (dec, "eof-in-script-html-comment-like-text", "EOF in double escaped script");
               emitToken (dec, Eof); false)
            else if ch = #"-" then
              (appendChar (dec, #"-"); #state dec := S_ScriptDataDoubleEscapedDashDash; false)
            else if ch = #"<" then
              (appendChar (dec, #"<"); #state dec := S_ScriptDataDoubleEscapedLessThanSign; false)
            else
              (appendScriptCp (dec, cp); #state dec := S_ScriptDataDoubleEscaped; false)

        | S_ScriptDataDoubleEscapedDashDash =>
            if isEof then
              (addError (dec, "eof-in-script-html-comment-like-text", "EOF in double escaped script");
               emitToken (dec, Eof); false)
            else if ch = #"-" then
              (appendChar (dec, #"-"); false)
            else if ch = #"<" then
              (appendChar (dec, #"<"); #state dec := S_ScriptDataDoubleEscapedLessThanSign; false)
            else if ch = #">" then
              (appendChar (dec, #">"); #state dec := S_ScriptData; false)
            else
              (appendScriptCp (dec, cp); #state dec := S_ScriptDataDoubleEscaped; false)

        | S_ScriptDataDoubleEscapedLessThanSign =>
            if ch = #"/" then
              (appendChar (dec, #"/"); #state dec := S_ScriptDataDoubleEscapeEnd; CharBuf.clear (#tempBuffer dec); false)
            else
              (#state dec := S_ScriptDataDoubleEscaped; true)

        | S_ScriptDataDoubleEscapeEnd =>
            if isWhitespace ch orelse ch = #"/" orelse ch = #">" then
              let val st = if CharBuf.toString (#tempBuffer dec) = "script" then S_ScriptDataEscaped else S_ScriptDataDoubleEscaped
              in CharBuf.clear (#tempBuffer dec); appendChar (dec, ch); #state dec := st; false end
            else if isAlpha ch then
              (appendChar (dec, ch); pushCharBuf (dec, #tempBuffer dec, toLowerChar ch); false)
            else
              (CharBuf.clear (#tempBuffer dec); #state dec := S_ScriptDataDoubleEscaped; true)

        | S_BeforeAttributeName =>
            if isEof orelse ch = #"/" orelse ch = #">" then
              (#state dec := S_AfterAttributeName; true)
            else if isWhitespace ch then
              false
            else if ch = #"=" then
              (commitCurrentAttr dec;
               addError (dec, "unexpected-equals-sign-before-attribute-name", "unexpected = before attr");
               #state dec := S_AttributeName;
               setCharBuf (dec, #curAttrName dec, #"=");
               CharBuf.clear (#curAttrVal dec); false)
            else
              (commitCurrentAttr dec;
               #state dec := S_AttributeName;
               CharBuf.clear (#curAttrName dec);
               CharBuf.clear (#curAttrVal dec); true)

        | S_AttributeName =>
            if isEof orelse isWhitespace ch orelse ch = #"/" orelse ch = #">" then
              (#state dec := S_AfterAttributeName; true)
            else if ch = #"=" then
              (#state dec := S_BeforeAttributeValue; false)
            else if isAlpha ch then
              (pushCharBuf (dec, #curAttrName dec, toLowerChar ch); false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null character in attr name");
               pushStrBuf (dec, #curAttrName dec, "\239\191\189"); false)
            else if ch = #"\"" orelse ch = #"'" orelse ch = #"<" then
              (addError (dec, "unexpected-character-in-attribute-name", "unexpected char in attr name");
               pushCharBuf (dec, #curAttrName dec, ch); false)
            else
              (pushCpBuf (dec, #curAttrName dec, cp); false)

        | S_AfterAttributeName =>
            if isWhitespace ch then
              false
            else if ch = #"/" then
              (commitCurrentAttr dec; #state dec := S_SelfClosingStartTag; false)
            else if ch = #"=" then
              (#state dec := S_BeforeAttributeValue; false)
            else if ch = #">" then
              (finishTagToken dec; false)
            else if isEof then
              (addError (dec, "eof-in-tag", "EOF in tag"); emitToken (dec, Eof); false)
            else
              (commitCurrentAttr dec;
               #state dec := S_AttributeName;
               CharBuf.clear (#curAttrName dec);
               CharBuf.clear (#curAttrVal dec); true)

        | S_BeforeAttributeValue =>
            if isWhitespace ch then
              false
            else if ch = #"\"" then
              (#state dec := S_AttributeValueDoubleQuoted; false)
            else if ch = #"'" then
              (#state dec := S_AttributeValueSingleQuoted; false)
            else if ch = #">" then
              (addError (dec, "missing-attribute-value", "missing attribute value");
               finishTagToken dec; false)
            else
              (#state dec := S_AttributeValueUnquoted; true)

        | S_AttributeValueDoubleQuoted =>
            if isEof then
              (addError (dec, "eof-in-tag", "EOF in attr value"); emitToken (dec, Eof); false)
            else if ch = #"\"" then
              (commitCurrentAttr dec; #state dec := S_AfterAttributeValueQuoted; false)
            else if ch = #"&" then
              (#returnState dec := S_AttributeValueDoubleQuoted; #state dec := S_CharacterReference; false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null in attr value");
               pushStrBuf (dec, #curAttrVal dec, "\239\191\189"); false)
            else
              (pushCpBuf (dec, #curAttrVal dec, cp); false)

        | S_AttributeValueSingleQuoted =>
            if isEof then
              (addError (dec, "eof-in-tag", "EOF in attr value"); emitToken (dec, Eof); false)
            else if ch = #"'" then
              (commitCurrentAttr dec; #state dec := S_AfterAttributeValueQuoted; false)
            else if ch = #"&" then
              (#returnState dec := S_AttributeValueSingleQuoted; #state dec := S_CharacterReference; false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null in attr value");
               pushStrBuf (dec, #curAttrVal dec, "\239\191\189"); false)
            else
              (pushCpBuf (dec, #curAttrVal dec, cp); false)

        | S_AttributeValueUnquoted =>
            if isWhitespace ch then
              (commitCurrentAttr dec; #state dec := S_BeforeAttributeName; false)
            else if ch = #"&" then
              (#returnState dec := S_AttributeValueUnquoted; #state dec := S_CharacterReference; false)
            else if ch = #">" then
              (commitCurrentAttr dec; finishTagToken dec; false)
            else if isEof then
              (addError (dec, "eof-in-tag", "EOF in attr value"); emitToken (dec, Eof); false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null in attr value");
               pushStrBuf (dec, #curAttrVal dec, "\239\191\189"); false)
            else if ch = #"\"" orelse ch = #"'" orelse ch = #"<" orelse ch = #"=" orelse ch = #"`" then
              (addError (dec, "unexpected-character-in-unquoted-attribute-value", "unexpected char in unquoted attr");
               pushCharBuf (dec, #curAttrVal dec, ch); false)
            else
              (pushCpBuf (dec, #curAttrVal dec, cp); false)

        | S_AfterAttributeValueQuoted =>
            if isWhitespace ch then
              (#state dec := S_BeforeAttributeName; false)
            else if ch = #"/" then
              (#state dec := S_SelfClosingStartTag; false)
            else if ch = #">" then
              (finishTagToken dec; false)
            else if isEof then
              (addError (dec, "eof-in-tag", "EOF in tag"); emitToken (dec, Eof); false)
            else
              (addError (dec, "missing-whitespace-between-attributes", "missing whitespace between attributes");
               #state dec := S_BeforeAttributeName; true)

        | S_SelfClosingStartTag =>
            if ch = #">" then
              (#curSelfClosing dec := true; finishTagToken dec; false)
            else if isEof then
              (addError (dec, "eof-in-tag", "EOF in tag"); emitToken (dec, Eof); false)
            else
              (addError (dec, "unexpected-solidus-in-tag", "unexpected solidus");
               #state dec := S_BeforeAttributeName; true)

        | S_BogusComment =>
            if isEof then
              (emitToken (dec, Comment (CharBuf.toString (#curComment dec))); emitToken (dec, Eof); false)
            else if ch = #">" then
              (emitToken (dec, Comment (CharBuf.toString (#curComment dec)));
               #state dec := S_Data; CharBuf.clear (#curComment dec); false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null in comment");
               pushStrBuf (dec, #curComment dec, "\239\191\189"); false)
            else
              (pushCpBuf (dec, #curComment dec, cp); false)

        (* 13.2.5.72 to 13.2.5.76. The target is kept in `curTagName` and the
           data in `curComment`, which no other state uses meanwhile. *)
        | S_ProcessingInstructionOpen =>
            if isAlpha ch orelse ch = #"_" then
              (#state dec := S_ProcessingInstructionTarget; true)
            else if isEof then
              (addError (dec, "eof-in-processing-instruction", "EOF in processing instruction");
               emitToken (dec, Eof); false)
            else
              (addError (dec, "invalid-first-character-of-processing-instruction-target", "invalid first character of processing instruction target");
               setStrBuf (dec, #curComment dec, "?" ^ CharBuf.toString (#tempBuffer dec));
               CharBuf.clear (#tempBuffer dec);
               #state dec := S_BogusComment; true)

        | S_ProcessingInstructionTarget =>
            if isEof then
              (addError (dec, "eof-in-processing-instruction", "EOF in processing instruction");
               emitToken (dec, Eof); false)
            else if isAlpha ch orelse isDigit ch orelse ch = #"-" orelse ch = #"_" then
              (pushCharBuf (dec, #tempBuffer dec, ch); false)
            else if isWhitespace ch orelse ch = #"?" orelse ch = #">" then
              let
                val target = CharBuf.toString (#tempBuffer dec)
                val lowered = toLowerStr target
              in
                CharBuf.clear (#tempBuffer dec);
                if lowered = "xml" orelse lowered = "xml-stylesheet" then
                  (addError (dec, "disallowed-processing-instruction-target", "disallowed processing instruction target");
                   setStrBuf (dec, #curComment dec, "?" ^ target);
                   #state dec := S_BogusComment; true)
                else
                  (setStrBuf (dec, #curTagName dec, target);
                   CharBuf.clear (#curComment dec);
                   #state dec := S_AfterProcessingInstructionTarget; true)
              end
            else
              (addError (dec, "invalid-processing-instruction-target", "invalid processing instruction target");
               setStrBuf (dec, #curComment dec, "?" ^ CharBuf.toString (#tempBuffer dec));
               CharBuf.clear (#tempBuffer dec);
               #state dec := S_BogusComment; true)

        | S_AfterProcessingInstructionTarget =>
            if isWhitespace ch then false
            else (#state dec := S_ProcessingInstructionData; true)

        | S_ProcessingInstructionData =>
            if isEof then
              (addError (dec, "eof-in-processing-instruction", "EOF in processing instruction");
               CharBuf.clear (#curTagName dec); CharBuf.clear (#curComment dec);
               emitToken (dec, Eof); false)
            else if ch = #"?" then
              (#state dec := S_ProcessingInstructionQuestionable; false)
            else if ch = #">" then
              (emitProcessingInstruction dec; #state dec := S_Data; false)
            else if cp = 0 then
              (* The data state of the standard appends the character as it
                 is; the web-platform-tests case processing-instruction-parsing
                 and the input stream rules (NULL is replaced "for security
                 reasons") give U+FFFD. *)
              (addError (dec, "unexpected-null-character", "null character in processing instruction");
               pushStrBuf (dec, #curComment dec, "\239\191\189"); false)
            else
              (pushCpBuf (dec, #curComment dec, cp); false)

        | S_ProcessingInstructionQuestionable =>
            if isEof then
              (addError (dec, "eof-in-processing-instruction", "EOF in processing instruction");
               CharBuf.clear (#curTagName dec); CharBuf.clear (#curComment dec);
               emitToken (dec, Eof); false)
            else if ch = #">" then
              (emitProcessingInstruction dec; #state dec := S_Data; false)
            else
              (pushCharBuf (dec, #curComment dec, #"?");
               #state dec := S_ProcessingInstructionData; true)

        | S_MarkupDeclarationOpen =>
            (* The spec looks ahead without consuming: `--`, `DOCTYPE` (ASCII
               case-insensitive) or `[CDATA[` (case-sensitive). On a mismatch
               the characters looked at become the bogus comment's data. *)
            if ch = #"-" andalso (CharBuf.isEmpty (#tempBuffer dec) orelse CharBuf.toString (#tempBuffer dec) = "-") then
              if CharBuf.toString (#tempBuffer dec) = "-" then
                (#state dec := S_CommentStart; CharBuf.clear (#tempBuffer dec); CharBuf.clear (#curComment dec); false)
              else
                (setCharBuf (dec, #tempBuffer dec, #"-"); false)
            else if not isEof andalso (ch = #"[" orelse isAlpha ch) andalso CharBuf.toString (#tempBuffer dec) <> "-" then
              let
                val () = pushCharBuf (dec, #tempBuffer dec, ch)
                val buf = CharBuf.toString (#tempBuffer dec)
              in
                if toLowerStr buf = "doctype" then
                  (#state dec := S_Doctype; CharBuf.clear (#tempBuffer dec); false)
                else if buf = "[CDATA[" then
                  (* A driving sink must have seen every earlier token before it
                     decides whether CDATA is allowed here. *)
                  (if Option.isSome (!(#sink dec)) then flushChars dec else ();
                   if !(#allowCdata dec) then
                     (#state dec := S_CdataSection; CharBuf.clear (#tempBuffer dec); false)
                   else
                     (addError (dec, "cdata-in-html-content", "cdata in html");
                      #state dec := S_BogusComment; setStrBuf (dec, #curComment dec, "[CDATA["); CharBuf.clear (#tempBuffer dec); false))
                else if String.isPrefix (toLowerStr buf) "doctype" orelse String.isPrefix buf "[CDATA[" then
                  false
                else
                  (addError (dec, "incorrectly-opened-comment", "incorrect comment opening");
                   #state dec := S_BogusComment;
                   setStrBuf (dec, #curComment dec, String.substring (buf, 0, size buf - 1));
                   CharBuf.clear (#tempBuffer dec); true)
              end
            else
              (addError (dec, "incorrectly-opened-comment", "incorrect comment opening");
               #state dec := S_BogusComment; setStrBuf (dec, #curComment dec, CharBuf.toString (#tempBuffer dec)); CharBuf.clear (#tempBuffer dec); true)

        | S_CommentStart =>
            if ch = #"-" then
              (#state dec := S_CommentStartDash; false)
            else if ch = #">" then
              (addError (dec, "abrupt-closing-of-empty-comment", "abrupt empty comment closing");
               emitToken (dec, Comment "");
               #state dec := S_Data; false)
            else
              (#state dec := S_Comment; true)

        | S_CommentStartDash =>
            if ch = #"-" then
              (#state dec := S_CommentEnd; false)
            else if ch = #">" then
              (addError (dec, "abrupt-closing-of-empty-comment", "abrupt empty comment closing");
               emitToken (dec, Comment "");
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-comment", "EOF in comment");
               emitToken (dec, Comment (CharBuf.toString (#curComment dec)));
               emitToken (dec, Eof); false)
            else
              (pushCharBuf (dec, #curComment dec, #"-");
               #state dec := S_Comment; true)

        | S_Comment =>
            if isEof then
              (addError (dec, "eof-in-comment", "EOF in comment");
               emitToken (dec, Comment (CharBuf.toString (#curComment dec)));
               emitToken (dec, Eof); false)
            else if ch = #"<" then
              (pushCharBuf (dec, #curComment dec, #"<");
               #state dec := S_CommentLessThanSign; false)
            else if ch = #"-" then
              (#state dec := S_CommentEndDash; false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null in comment");
               pushStrBuf (dec, #curComment dec, "\239\191\189"); false)
            else
              (pushCpBuf (dec, #curComment dec, cp); false)

        | S_CommentLessThanSign =>
            if ch = #"!" then
              (pushCharBuf (dec, #curComment dec, #"!");
               #state dec := S_CommentLessThanSignBang; false)
            else if ch = #"<" then
              (pushCharBuf (dec, #curComment dec, #"<"); false)
            else
              (#state dec := S_Comment; true)

        | S_CommentLessThanSignBang =>
            if ch = #"-" then
              (#state dec := S_CommentLessThanSignBangDash; false)
            else
              (#state dec := S_Comment; true)

        | S_CommentLessThanSignBangDash =>
            if ch = #"-" then
              (#state dec := S_CommentLessThanSignBangDashDash; false)
            else
              (#state dec := S_CommentEndDash; true)

        | S_CommentLessThanSignBangDashDash =>
            if ch = #">" orelse isEof then
              (#state dec := S_CommentEnd; true)
            else
              (addError (dec, "nested-comment", "nested comment");
               #state dec := S_CommentEnd; true)

        | S_CommentEndDash =>
            if ch = #"-" then
              (#state dec := S_CommentEnd; false)
            else if isEof then
              (addError (dec, "eof-in-comment", "EOF in comment");
               emitToken (dec, Comment (CharBuf.toString (#curComment dec)));
               emitToken (dec, Eof); false)
            else
              (pushCharBuf (dec, #curComment dec, #"-");
               #state dec := S_Comment; true)

        | S_CommentEnd =>
            if ch = #">" then
              (emitToken (dec, Comment (CharBuf.toString (#curComment dec)));
               #state dec := S_Data; CharBuf.clear (#curComment dec); false)
            else if ch = #"!" then
              (#state dec := S_CommentEndBang; false)
            else if ch = #"-" then
              (pushCharBuf (dec, #curComment dec, #"-"); false)
            else if isEof then
              (addError (dec, "eof-in-comment", "EOF in comment");
               emitToken (dec, Comment (CharBuf.toString (#curComment dec)));
               emitToken (dec, Eof); false)
            else
              (pushStrBuf (dec, #curComment dec, "--");
               #state dec := S_Comment; true)

        | S_CommentEndBang =>
            if ch = #"-" then
              (pushStrBuf (dec, #curComment dec, "--!");
               #state dec := S_CommentEndDash; false)
            else if ch = #">" then
              (addError (dec, "incorrectly-closed-comment", "incorrect comment closing");
               emitToken (dec, Comment (CharBuf.toString (#curComment dec)));
               #state dec := S_Data; CharBuf.clear (#curComment dec); false)
            else if isEof then
              (addError (dec, "eof-in-comment", "EOF in comment");
               emitToken (dec, Comment (CharBuf.toString (#curComment dec)));
               emitToken (dec, Eof); false)
            else
              (pushStrBuf (dec, #curComment dec, "--!");
               #state dec := S_Comment; true)

        | S_Doctype =>
            if isWhitespace ch then
              (resetDoctype dec; #state dec := S_BeforeDoctypeName; false)
            else if ch = #">" then
              (resetDoctype dec; #state dec := S_BeforeDoctypeName; true)
            else if isEof then
              (resetDoctype dec;
               addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, Doctype {name = NONE, publicId = NONE, systemId = NONE, forceQuirks = true});
               emitToken (dec, Eof); false)
            else
              (resetDoctype dec;
               addError (dec, "missing-whitespace-before-doctype-name", "missing whitespace");
               #state dec := S_BeforeDoctypeName; true)

        | S_BeforeDoctypeName =>
            if isWhitespace ch then
              false
            else if isAlpha ch then
              (resetDoctype dec;
               #curHasDoctypeName dec := true;
               pushCharBuf (dec, #curDoctypeName dec, toLowerChar ch);
               #state dec := S_DoctypeName; false)
            else if ch = #">" then
              (resetDoctype dec;
               addError (dec, "missing-doctype-name", "missing doctype name");
               emitToken (dec, Doctype {name = NONE, publicId = NONE, systemId = NONE, forceQuirks = true});
               #state dec := S_Data; false)
            else if isEof then
              (resetDoctype dec;
               addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, Doctype {name = NONE, publicId = NONE, systemId = NONE, forceQuirks = true});
               emitToken (dec, Eof); false)
            else
              (resetDoctype dec;
               #curHasDoctypeName dec := true;
               pushDtCp (dec, #curDoctypeName dec, cp);
               #state dec := S_DoctypeName; false)

        | S_DoctypeName =>
            if isWhitespace ch then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_AfterDoctypeName; false)
            else if ch = #">" then
              (emitToken (dec, currentDoctype (dec, !(#curForceQuirks dec)));
               #state dec := S_Data; false)
            else if isAlpha ch then
              (pushCharBuf (dec, #curDoctypeName dec, toLowerChar ch); false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (pushDtCp (dec, #curDoctypeName dec, cp); false)

        | S_AfterDoctypeName =>
            if not (CharBuf.isEmpty (#tempBuffer dec)) then
              if isAlpha ch then
                let
                  val () = pushCharBuf (dec, #tempBuffer dec, toLowerChar ch)
                  val buf = CharBuf.toString (#tempBuffer dec)
                in
                  if buf = "public" then
                    (#state dec := S_AfterDoctypePublicKeyword; CharBuf.clear (#tempBuffer dec); false)
                  else if buf = "system" then
                    (#state dec := S_AfterDoctypeSystemKeyword; CharBuf.clear (#tempBuffer dec); false)
                  else if String.isPrefix buf "public" orelse String.isPrefix buf "system" then
                    false
                  else
                    (CharBuf.clear (#tempBuffer dec);
                     addError (dec, "invalid-character-sequence-after-doctype-name", "invalid char after doctype name");
                     #curForceQuirks dec := true;
                     #state dec := S_BogusDoctype; true)
                end
              else
                (CharBuf.clear (#tempBuffer dec);
                 addError (dec, "invalid-character-sequence-after-doctype-name", "invalid char after doctype name");
                 #curForceQuirks dec := true;
                 #state dec := S_BogusDoctype; true)
            else if isWhitespace ch then
              false
            else if ch = #">" then
              (emitToken (dec, currentDoctype (dec, !(#curForceQuirks dec)));
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else if isAlpha ch andalso (toLowerChar ch = #"p" orelse toLowerChar ch = #"s") then
              (pushCharBuf (dec, #tempBuffer dec, toLowerChar ch); false)
            else
              (addError (dec, "invalid-character-sequence-after-doctype-name", "invalid char after doctype name");
               #curForceQuirks dec := true;
               #state dec := S_BogusDoctype; true)

        | S_AfterDoctypePublicKeyword =>
            if isWhitespace ch then
              (#state dec := S_BeforeDoctypePublicId; false)
            else if ch = #"\"" then
              (addError (dec, "missing-whitespace-after-doctype-public-keyword", "missing whitespace");
               #curHasPublicId dec := true; CharBuf.clear (#curPublicId dec);
               #state dec := S_DoctypePublicIdDoubleQuoted; false)
            else if ch = #"'" then
              (addError (dec, "missing-whitespace-after-doctype-public-keyword", "missing whitespace");
               #curHasPublicId dec := true; CharBuf.clear (#curPublicId dec);
               #state dec := S_DoctypePublicIdSingleQuoted; false)
            else if ch = #">" then
              (addError (dec, "missing-doctype-public-identifier", "missing public id");
               emitToken (dec, currentDoctype (dec, true));
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (addError (dec, "missing-quote-before-doctype-public-identifier", "missing quote");
               #curForceQuirks dec := true;
               #state dec := S_BogusDoctype; true)

        | S_BeforeDoctypePublicId =>
            if isWhitespace ch then
              false
            else if ch = #"\"" then
              (#curHasPublicId dec := true; CharBuf.clear (#curPublicId dec);
               #state dec := S_DoctypePublicIdDoubleQuoted; false)
            else if ch = #"'" then
              (#curHasPublicId dec := true; CharBuf.clear (#curPublicId dec);
               #state dec := S_DoctypePublicIdSingleQuoted; false)
            else if ch = #">" then
              (addError (dec, "missing-doctype-public-identifier", "missing public id");
               emitToken (dec, currentDoctype (dec, true));
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (addError (dec, "missing-quote-before-doctype-public-identifier", "missing quote");
               #curForceQuirks dec := true;
               #state dec := S_BogusDoctype; true)

        | S_DoctypePublicIdDoubleQuoted =>
            if ch = #"\"" then
              (#state dec := S_AfterDoctypePublicId; false)
            else if ch = #">" then
              (addError (dec, "abrupt-doctype-public-identifier", "abrupt doctype public id");
               emitToken (dec, currentDoctype (dec, true));
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (pushDtCp (dec, #curPublicId dec, cp); false)

        | S_DoctypePublicIdSingleQuoted =>
            if ch = #"'" then
              (#state dec := S_AfterDoctypePublicId; false)
            else if ch = #">" then
              (addError (dec, "abrupt-doctype-public-identifier", "abrupt doctype public id");
               emitToken (dec, currentDoctype (dec, true));
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (pushDtCp (dec, #curPublicId dec, cp); false)

        | S_AfterDoctypePublicId =>
            if isWhitespace ch then
              (#state dec := S_BetweenDoctypePublicAndSystemIds; false)
            else if ch = #">" then
              (emitToken (dec, currentDoctype (dec, !(#curForceQuirks dec)));
               #state dec := S_Data; false)
            else if ch = #"\"" then
              (addError (dec, "missing-whitespace-between-doctype-public-and-system-identifiers", "missing whitespace");
               #curHasSystemId dec := true; CharBuf.clear (#curSystemId dec);
               #state dec := S_DoctypeSystemIdDoubleQuoted; false)
            else if ch = #"'" then
              (addError (dec, "missing-whitespace-between-doctype-public-and-system-identifiers", "missing whitespace");
               #curHasSystemId dec := true; CharBuf.clear (#curSystemId dec);
               #state dec := S_DoctypeSystemIdSingleQuoted; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (addError (dec, "missing-quote-before-doctype-system-identifier", "missing quote");
               #curForceQuirks dec := true;
               #state dec := S_BogusDoctype; true)

        | S_BetweenDoctypePublicAndSystemIds =>
            if isWhitespace ch then
              false
            else if ch = #">" then
              (emitToken (dec, currentDoctype (dec, !(#curForceQuirks dec)));
               #state dec := S_Data; false)
            else if ch = #"\"" then
              (#curHasSystemId dec := true; CharBuf.clear (#curSystemId dec);
               #state dec := S_DoctypeSystemIdDoubleQuoted; false)
            else if ch = #"'" then
              (#curHasSystemId dec := true; CharBuf.clear (#curSystemId dec);
               #state dec := S_DoctypeSystemIdSingleQuoted; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (addError (dec, "missing-quote-before-doctype-system-identifier", "missing quote");
               #curForceQuirks dec := true;
               #state dec := S_BogusDoctype; true)

        | S_AfterDoctypeSystemKeyword =>
            if isWhitespace ch then
              (#state dec := S_BeforeDoctypeSystemId; false)
            else if ch = #"\"" then
              (addError (dec, "missing-whitespace-after-doctype-system-keyword", "missing whitespace");
               #curHasSystemId dec := true; CharBuf.clear (#curSystemId dec);
               #state dec := S_DoctypeSystemIdDoubleQuoted; false)
            else if ch = #"'" then
              (addError (dec, "missing-whitespace-after-doctype-system-keyword", "missing whitespace");
               #curHasSystemId dec := true; CharBuf.clear (#curSystemId dec);
               #state dec := S_DoctypeSystemIdSingleQuoted; false)
            else if ch = #">" then
              (addError (dec, "missing-doctype-system-identifier", "missing system id");
               emitToken (dec, currentDoctype (dec, true));
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (addError (dec, "missing-quote-before-doctype-system-identifier", "missing quote");
               #curForceQuirks dec := true;
               #state dec := S_BogusDoctype; true)

        | S_BeforeDoctypeSystemId =>
            if isWhitespace ch then
              false
            else if ch = #"\"" then
              (#curHasSystemId dec := true; CharBuf.clear (#curSystemId dec);
               #state dec := S_DoctypeSystemIdDoubleQuoted; false)
            else if ch = #"'" then
              (#curHasSystemId dec := true; CharBuf.clear (#curSystemId dec);
               #state dec := S_DoctypeSystemIdSingleQuoted; false)
            else if ch = #">" then
              (addError (dec, "missing-doctype-system-identifier", "missing system id");
               emitToken (dec, currentDoctype (dec, true));
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (addError (dec, "missing-quote-before-doctype-system-identifier", "missing quote");
               #curForceQuirks dec := true;
               #state dec := S_BogusDoctype; true)

        | S_DoctypeSystemIdDoubleQuoted =>
            if ch = #"\"" then
              (#state dec := S_AfterDoctypeSystemId; false)
            else if ch = #">" then
              (addError (dec, "abrupt-doctype-system-identifier", "abrupt system id");
               emitToken (dec, currentDoctype (dec, true));
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (pushDtCp (dec, #curSystemId dec, cp); false)

        | S_DoctypeSystemIdSingleQuoted =>
            if ch = #"'" then
              (#state dec := S_AfterDoctypeSystemId; false)
            else if ch = #">" then
              (addError (dec, "abrupt-doctype-system-identifier", "abrupt system id");
               emitToken (dec, currentDoctype (dec, true));
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (pushDtCp (dec, #curSystemId dec, cp); false)

        | S_AfterDoctypeSystemId =>
            if isWhitespace ch then
              false
            else if ch = #">" then
              (emitToken (dec, currentDoctype (dec, !(#curForceQuirks dec)));
               #state dec := S_Data; false)
            else if isEof then
              (addError (dec, "eof-in-doctype", "EOF in doctype");
               emitToken (dec, currentDoctype (dec, true));
               emitToken (dec, Eof); false)
            else
              (addError (dec, "unexpected-character-after-doctype-system-identifier", "unexpected char after system id");
               #state dec := S_BogusDoctype; true)

        | S_BogusDoctype =>
            if ch = #">" then
              (emitToken (dec, currentDoctype (dec, !(#curForceQuirks dec)));
               #state dec := S_Data; false)
            else if cp = 0 then
              (addError (dec, "unexpected-null-character", "null character in bogus doctype"); false)
            else if isEof then
              (emitToken (dec, currentDoctype (dec, !(#curForceQuirks dec)));
               emitToken (dec, Eof); false)
            else
              false

        | S_CdataSection =>
            if isEof then
              (addError (dec, "eof-in-cdata", "EOF in CDATA"); emitToken (dec, Eof); false)
            else if ch = #"]" then
              (#state dec := S_CdataSectionBracket; false)
            else
              (if cp < 128 then appendChar (dec, ch) else appendString (dec, Utf8.encode cp); false)

        | S_CdataSectionBracket =>
            if ch = #"]" then
              (#state dec := S_CdataSectionEnd; false)
            else
              (appendChar (dec, #"]"); #state dec := S_CdataSection; true)

        | S_CdataSectionEnd =>
            if ch = #">" then
              (#state dec := S_Data; false)
            else if ch = #"]" then
              (appendChar (dec, #"]"); false)
            else
              (appendString (dec, "]]"); #state dec := S_CdataSection; true)

        | S_CharacterReference =>
            if ch = #"#" then
              (#state dec := S_NumericCharacterReference; CharBuf.clear (#tempBuffer dec); false)
            else if isAlpha ch orelse isDigit ch then
              (#state dec := S_NamedCharacterReference; setCharBuf (dec, #tempBuffer dec, ch); false)
            else
              let val targetState = !(#returnState dec)
                  fun appendAmp () =
                    case targetState of
                        S_AttributeValueDoubleQuoted => pushStrBuf (dec, #curAttrVal dec, "&")
                      | S_AttributeValueSingleQuoted => pushStrBuf (dec, #curAttrVal dec, "&")
                      | S_AttributeValueUnquoted => pushStrBuf (dec, #curAttrVal dec, "&")
                      | _ => appendChar (dec, #"&")
              in
                appendAmp ();
                #state dec := targetState; true
              end

        | S_NamedCharacterReference =>
            let
              val currentBuf = CharBuf.toString (#tempBuffer dec)
              val targetState = !(#returnState dec)
              val inAttr =
                case targetState of
                    S_AttributeValueDoubleQuoted => true
                  | S_AttributeValueSingleQuoted => true
                  | S_AttributeValueUnquoted => true
                  | _ => false

              fun appendTarget s =
                case targetState of
                    S_AttributeValueDoubleQuoted => pushStrBuf (dec, #curAttrVal dec, s)
                  | S_AttributeValueSingleQuoted => pushStrBuf (dec, #curAttrVal dec, s)
                  | S_AttributeValueUnquoted => pushStrBuf (dec, #curAttrVal dec, s)
                  | _ => appendString (dec, s)
            in
              if ch = #";" then
                case Entities.lookup currentBuf of
                    SOME repl =>
                      (appendTarget repl; #state dec := targetState; CharBuf.clear (#tempBuffer dec); false)
                  | NONE =>
                      (case Entities.matchHtmlPrefix (currentBuf ^ ";", 0) of
                           SOME m =>
                             let
                               val full = currentBuf ^ ";"
                               val rest = String.extract (full, #consumed m, NONE)
                             in
                               if #terminated m then appendTarget (#value m ^ rest)
                               else
                                 let
                                   (* 13.2.5.73: the character after the match, here
                                      alphanumeric or the ';' *)
                                   val next = if #consumed m < size full then String.sub (full, #consumed m) else #";"
                                 in
                                   if inAttr andalso (next = #"=" orelse isAlpha next orelse isDigit next) then
                                     appendTarget ("&" ^ full)
                                   else
                                     (addError (dec, "missing-semicolon-after-character-reference", "missing ;");
                                      appendTarget (#value m ^ rest))
                                 end;
                               #state dec := targetState; CharBuf.clear (#tempBuffer dec); false
                             end
                         | NONE =>
                             (case Entities.lookupHtmlLegacy currentBuf of
                                  SOME repl =>
                                    (appendTarget repl; #state dec := targetState; CharBuf.clear (#tempBuffer dec); false)
                                | NONE =>
                                    (addError (dec, "unknown-named-character-reference", "unknown entity");
                                     appendTarget ("&" ^ currentBuf ^ ";");
                                     #state dec := targetState; CharBuf.clear (#tempBuffer dec); false)))
              else if isAlpha ch orelse isDigit ch then
                (pushCharBuf (dec, #tempBuffer dec, ch); false)
              else
                case Entities.matchHtmlPrefix (currentBuf, 0) of
                    SOME m =>
                      let
                        (* 13.2.5.73: the character after the match *)
                        val next = if #consumed m < size currentBuf then String.sub (currentBuf, #consumed m) else ch
                      in
                      if inAttr andalso not (#terminated m) andalso (next = #"=" orelse isAlpha next orelse isDigit next) then
                        (appendTarget ("&" ^ currentBuf);
                         #state dec := targetState; CharBuf.clear (#tempBuffer dec); true)
                      else
                        let
                          val matchedVal = #value m
                          val remainder = String.extract (currentBuf, #consumed m, NONE)
                        in
                          if not (#terminated m) then
                            addError (dec, "missing-semicolon-after-character-reference", "missing ;")
                          else ();
                          appendTarget (matchedVal ^ remainder);
                          #state dec := targetState; CharBuf.clear (#tempBuffer dec); true
                        end
                      end
                  | NONE =>
                      case Entities.lookupHtmlLegacy currentBuf of
                          SOME repl =>
                            if inAttr andalso (ch = #"=" orelse isAlpha ch orelse isDigit ch) then
                              (appendTarget ("&" ^ currentBuf);
                               #state dec := targetState; CharBuf.clear (#tempBuffer dec); true)
                            else
                              (addError (dec, "missing-semicolon-after-character-reference", "missing ;");
                               appendTarget repl;
                               #state dec := targetState; CharBuf.clear (#tempBuffer dec); true)
                        | NONE =>
                            let
                              val () = appendTarget ("&" ^ currentBuf)
                              val nextSt = if inAttr andalso (isAlpha ch orelse isDigit ch) then S_AmbiguousAmpersand else targetState
                            in
                              #state dec := nextSt; CharBuf.clear (#tempBuffer dec); true
                            end
            end

        | S_AmbiguousAmpersand =>
            if isAlpha ch orelse isDigit ch then
              let
                val targetState = !(#returnState dec)
                fun appendTarget s =
                  case targetState of
                      S_AttributeValueDoubleQuoted => pushStrBuf (dec, #curAttrVal dec, s)
                    | S_AttributeValueSingleQuoted => pushStrBuf (dec, #curAttrVal dec, s)
                    | S_AttributeValueUnquoted => pushStrBuf (dec, #curAttrVal dec, s)
                    | _ => appendString (dec, s)
              in
                appendTarget (str ch); false
              end
            else if ch = #";" then
              (addError (dec, "unknown-named-character-reference", "unknown named reference");
               #state dec := !(#returnState dec); false)
            else
              (#state dec := !(#returnState dec); true)

        | S_NumericCharacterReference =>
            if ch = #"x" orelse ch = #"X" then
              (#state dec := S_HexCharacterReferenceStart; #numRefCode dec := 0; setCharBuf (dec, #tempBuffer dec, ch); false)
            else
              (#state dec := S_DecCharacterReferenceStart; #numRefCode dec := 0; true)

        | S_HexCharacterReferenceStart =>
            if isHexDigit ch then
              (CharBuf.clear (#tempBuffer dec); #state dec := S_HexCharacterReference; true)
            else
              let
                val targetState = !(#returnState dec)
                fun appendTarget s =
                  case targetState of
                      S_AttributeValueDoubleQuoted => pushStrBuf (dec, #curAttrVal dec, s)
                    | S_AttributeValueSingleQuoted => pushStrBuf (dec, #curAttrVal dec, s)
                    | S_AttributeValueUnquoted => pushStrBuf (dec, #curAttrVal dec, s)
                    | _ => appendString (dec, s)
              in
                addError (dec, "absence-of-digits-in-numeric-character-reference", "missing hex digits");
                appendTarget ("&#" ^ CharBuf.toString (#tempBuffer dec));
                CharBuf.clear (#tempBuffer dec);
                #state dec := targetState; true
              end

        | S_DecCharacterReferenceStart =>
            if isDigit ch then
              (#state dec := S_DecCharacterReference; true)
            else
              let
                val targetState = !(#returnState dec)
                fun appendTarget s =
                  case targetState of
                      S_AttributeValueDoubleQuoted => pushStrBuf (dec, #curAttrVal dec, s)
                    | S_AttributeValueSingleQuoted => pushStrBuf (dec, #curAttrVal dec, s)
                    | S_AttributeValueUnquoted => pushStrBuf (dec, #curAttrVal dec, s)
                    | _ => appendString (dec, s)
              in
                addError (dec, "absence-of-digits-in-numeric-character-reference", "missing digits");
                appendTarget "&#";
                #state dec := targetState; true
              end

        | S_HexCharacterReference =>
            if isHexDigit ch then
              (* past U+10FFFF the value only has to stay out of range *)
              ((if !(#numRefCode dec) > 0x10FFFF then ()
                else #numRefCode dec := !(#numRefCode dec) * 16 + hexVal ch); false)
            else if ch = #";" then
              (#state dec := S_NumericCharacterReferenceEnd; false)
            else
              (addError (dec, "missing-semicolon-after-character-reference", "missing ;");
               #state dec := S_NumericCharacterReferenceEnd; true)

        | S_DecCharacterReference =>
            if isDigit ch then
              ((if !(#numRefCode dec) > 0x10FFFF then ()
                else #numRefCode dec := !(#numRefCode dec) * 10 + (ord ch - ord #"0")); false)
            else if ch = #";" then
              (#state dec := S_NumericCharacterReferenceEnd; false)
            else
              (addError (dec, "missing-semicolon-after-character-reference", "missing ;");
               #state dec := S_NumericCharacterReferenceEnd; true)

        | S_NumericCharacterReferenceEnd =>
            let
              val code = !(#numRefCode dec)
              val targetState = !(#returnState dec)
              val finalCp =
                if code = 0 then
                  (addError (dec, "null-character-reference", "null char ref"); 0xFFFD)
                else if code > 0x10FFFF then
                  (addError (dec, "character-reference-outside-unicode-range", "char ref outside range"); 0xFFFD)
                else if HtmlInput.isSurrogate code then
                  (addError (dec, "surrogate-character-reference", "surrogate ref"); 0xFFFD)
                else if HtmlInput.isNonCharacter code then
                  (addError (dec, "noncharacter-character-reference", "noncharacter ref"); code)
                else if code = 0x0D orelse HtmlInput.isControl code then
                  let
                    val () = addError (dec, "control-character-reference", "control char ref")
                  in
                    case HtmlTables.lookupWindows1252 code of SOME r => r | NONE => code
                  end
                else code

              val replStr = Utf8.encode finalCp
              fun appendTarget s =
                case targetState of
                    S_AttributeValueDoubleQuoted => pushStrBuf (dec, #curAttrVal dec, s)
                  | S_AttributeValueSingleQuoted => pushStrBuf (dec, #curAttrVal dec, s)
                  | S_AttributeValueUnquoted => pushStrBuf (dec, #curAttrVal dec, s)
                  | _ => appendString (dec, s)
            in
              appendTarget replStr;
              #state dec := targetState; true
            end
    end

  fun stepCodepoint (dec : push_decoder, cp : int) : unit =
    let
      fun run c =
        if step (dec, c) then run c else ()
    in
      run cp
    end

  fun feedDecodedString (dec : push_decoder, text : string) : unit =
    let
      val n = size text
      fun advanceAsciiRun (runLen : int) : unit =
        let val p = !(#pos dec)
        in
          #pos dec := {
            byteOffset = IntInf.+ (#byteOffset p, IntInf.fromInt runLen),
            bitOffset = 0,
            line = #line p,
            column = #column p + runLen
          };
          #sawCR dec := false
        end

      fun scanDoubleQuoted (j : int) : int =
        if j >= n then j
        else
          let val ch = String.sub (text, j); val oc = ord ch
          in if oc >= 0x20 andalso oc <= 0x7E andalso ch <> #"\"" andalso ch <> #"&" then scanDoubleQuoted (j + 1) else j end

      fun scanSingleQuoted (j : int) : int =
        if j >= n then j
        else
          let val ch = String.sub (text, j); val oc = ord ch
          in if oc >= 0x20 andalso oc <= 0x7E andalso ch <> #"'" andalso ch <> #"&" then scanSingleQuoted (j + 1) else j end

      fun scanComment (j : int) : int =
        if j >= n then j
        else
          let val ch = String.sub (text, j); val oc = ord ch
          in if oc >= 0x20 andalso oc <= 0x7E andalso ch <> #"<" andalso ch <> #"-" then scanComment (j + 1) else j end

      fun scanData (j : int) : int =
        if j >= n then j
        else
          let val ch = String.sub (text, j); val oc = ord ch
          in if oc >= 0x20 andalso oc <= 0x7E andalso ch <> #"<" andalso ch <> #"&" then scanData (j + 1) else j end

      fun loop i =
        if i >= n then ()
        else
          let
            val fastEnd =
              case !(#state dec) of
                S_AttributeValueDoubleQuoted =>
                  let val j = scanDoubleQuoted i
                  in
                    if j > i then
                      let val runLen = j - i
                      in
                        checkTokenBytes (dec, #curAttrVal dec, runLen);
                        CharBuf.pushSubstring (#curAttrVal dec, Substring.substring (text, i, runLen));
                        advanceAsciiRun runLen;
                        j
                      end
                    else i
                  end
              | S_AttributeValueSingleQuoted =>
                  let val j = scanSingleQuoted i
                  in
                    if j > i then
                      let val runLen = j - i
                      in
                        checkTokenBytes (dec, #curAttrVal dec, runLen);
                        CharBuf.pushSubstring (#curAttrVal dec, Substring.substring (text, i, runLen));
                        advanceAsciiRun runLen;
                        j
                      end
                    else i
                  end
              | S_Comment =>
                  let val j = scanComment i
                  in
                    if j > i then
                      let val runLen = j - i
                      in
                        checkTokenBytes (dec, #curComment dec, runLen);
                        CharBuf.pushSubstring (#curComment dec, Substring.substring (text, i, runLen));
                        advanceAsciiRun runLen;
                        j
                      end
                    else i
                  end
              | S_Data =>
                  let val j = scanData i
                  in
                    if j > i then
                      let
                        val runLen = j - i
                        val b = #charBuf dec
                      in
                        if CharBuf.isEmpty b then #spanStart dec := !(#pos dec) else ();
                        checkTokenBytes (dec, b, runLen);
                        CharBuf.pushSubstring (b, Substring.substring (text, i, runLen));
                        advanceAsciiRun runLen;
                        j
                      end
                    else i
                  end
              | _ => i
          in
            if fastEnd > i then loop fastEnd
            else
              let val c = String.sub (text, i) in
                if c = #"\r" then
                  let
                    val nextIsLf = (i + 1 < n andalso String.sub (text, i + 1) = #"\n")
                    val skip = if nextIsLf then 2 else 1
                    val p = !(#pos dec)
                    val pNext = {byteOffset = #byteOffset p + IntInf.fromInt skip, bitOffset = 0, line = #line p + 1, column = 1}
                  in
                    #pos dec := pNext;
                    #sawCR dec := not nextIsLf;
                    stepCodepoint (dec, ord #"\n");
                    loop (i + skip)
                  end
                else if c = #"\n" then
                  if !(#sawCR dec) then
                    let
                      val p = !(#pos dec)
                      val pNext = {byteOffset = #byteOffset p + 1, bitOffset = 0, line = #line p, column = #column p}
                    in
                      #pos dec := pNext;
                      #sawCR dec := false;
                      loop (i + 1)
                    end
                  else
                    let
                      val p = !(#pos dec)
                      val pNext = {byteOffset = #byteOffset p + 1, bitOffset = 0, line = #line p + 1, column = 1}
                    in
                      #pos dec := pNext;
                      #sawCR dec := false;
                      stepCodepoint (dec, ord #"\n");
                      loop (i + 1)
                    end
                else
                  let
                    val oc = ord c
                  in
                    if oc < 0x80 then
                      let
                        val p = !(#pos dec)
                        val pNext = {byteOffset = IntInf.+ (#byteOffset p, 1), bitOffset = 0, line = #line p, column = #column p + 1}
                      in
                        #pos dec := pNext;
                        #sawCR dec := false;
                        stepCodepoint (dec, oc);
                        loop (i + 1)
                      end
                    else
                      let
                        val (cp, width) =
                          case Utf8.decode (text, i) of
                              SOME (v, w) => (v, w)
                            | NONE => (Utf8.replacement, 1)
                        val p = !(#pos dec)
                        val pNext = HtmlInput.advancePosCp (p, cp, width)
                      in
                        #pos dec := pNext;
                        #sawCR dec := false;
                        stepCodepoint (dec, cp);
                        loop (i + width)
                      end
                  end
              end
          end
    in
      loop 0
    end

  fun feed (dec : push_decoder, slice : Word8VectorSlice.slice) : (token * HtmlPos.span) list * push_decoder =
    let
      val dec' = cloneDecoder dec
      val () = #bytesProcessed dec' := !(#bytesProcessed dec') + IntInf.fromInt (Word8VectorSlice.length slice)
      val () = checkInputBytes dec'
      val (chunkText, nextByteDec) = Encoding.decodeChunk (! (#byteDecoder dec'), slice)
      val () = #byteDecoder dec' := nextByteDec
      val () = #pendingTokens dec' := []
      val () = feedDecodedString (dec', chunkText)
      val tokens = List.rev (! (#pendingTokens dec'))
      val () = #pendingTokens dec' := []
    in
      (tokens, dec')
    end

  fun finishPush (dec : push_decoder) : (token * HtmlPos.span) list * HtmlPos.error list =
    let
      val dec' = cloneDecoder dec
      val tailText = Encoding.finishDecode (! (#byteDecoder dec'))
      val () = #pendingTokens dec' := []
      val () = feedDecodedString (dec', tailText)
      val () = stepCodepoint (dec', ~1)
      val () = flushChars dec'
      val tokens = List.rev (! (#pendingTokens dec'))
      val errs = List.rev (! (#errors dec'))
    in
      (tokens, errs)
    end

  (* ---- Pull Reader ---- *)

  datatype reader_state =
      Active of {
        decoder : push_decoder,
        buffered : (token * HtmlPos.span) list,
        getChunk : unit -> Word8VectorSlice.slice option,
        finished : bool,
        finalErrors : HtmlPos.error list
      }

  type reader = reader_state ref

  fun fromChunks cfg getChunk =
    ref (Active {
      decoder = pushDecoder cfg,
      buffered = [],
      getChunk = getChunk,
      finished = false,
      finalErrors = []
    })

  fun fromBytes cfg bytes =
    let
      val () =
        case #maxInputBytes (HtmlConfig.limitsOf cfg) of
            SOME maxB =>
              if IntInf.fromInt (Word8Vector.length bytes) > IntInf.fromInt maxB then
                raise HtmlPos.HtmlError {
                  category = HtmlPos.Limit,
                  code = "max-input-bytes-exceeded",
                  message = "maximum input byte size exceeded (" ^ Int.toString maxB ^ ")",
                  span = HtmlPos.spanAt (HtmlConfig.sourceNameOf cfg, HtmlPos.start),
                  context = NONE
                }
              else ()
          | NONE => ()
      val sniffRes = HtmlEncoding.sniff (cfg, bytes)
      val enc = #encoding sniffRes
      val skip = #skipBytes sniffRes
      val effectiveBytes =
        if skip > 0 then
          Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, skip, NONE))
        else bytes
      val byteDec = Encoding.decoderWith (enc, Encoding.Replace)
      val delivered = ref false
      fun getChunk () =
        if !delivered then NONE
        else (delivered := true; SOME (Word8VectorSlice.full effectiveBytes))
      val dec = pushDecoderWith cfg TrackContext
      val () = #byteDecoder dec := byteDec
      val () = #enc dec := enc
    in
      ref (Active {
        decoder = dec,
        buffered = [],
        getChunk = getChunk,
        finished = false,
        finalErrors = []
      })
    end

  fun fromStringWith cfg mode strVal =
    let
      val delivered = ref false
      val bytes = Byte.stringToBytes strVal
      fun getChunk () =
        if !delivered then NONE
        else (delivered := true; SOME (Word8VectorSlice.full bytes))
    in
      ref (Active {
        decoder = pushDecoderWith cfg mode,
        buffered = [],
        getChunk = getChunk,
        finished = false,
        finalErrors = []
      })
    end

  fun fromString cfg strVal = fromStringWith cfg TrackContext strVal

  fun fromSubstring cfg ss = fromString cfg (Substring.string ss)

  fun fromBinStream cfg strm =
    let
      val maxBytes = Option.map IntInf.fromInt (#maxInputBytes (HtmlConfig.limitsOf cfg))
      val pb = PullBuf.fromInstream {instream = strm, chunkSize = 4096, maxBytes = maxBytes}
      fun getChunk () =
        let
          val v =
            PullBuf.takeUpTo (pb, 4096)
            handle PullBuf.StreamLimitExceeded {limit} =>
              raise HtmlPos.HtmlError {
                category = HtmlPos.Limit,
                code = "max-input-bytes-exceeded",
                message = "maximum input byte size exceeded (" ^ IntInf.toString limit ^ ")",
                span = HtmlPos.spanAt (HtmlConfig.sourceNameOf cfg, HtmlPos.start),
                context = NONE
              }
        in
          if Word8Vector.length v = 0 then NONE
          else SOME (Word8VectorSlice.full v)
        end
    in
      fromChunks cfg getChunk
    end

  fun fromTextStream cfg strm =
    let
      fun getChunk () =
        let val s = TextIO.inputN (strm, 4096) in
          if size s = 0 then NONE
          else SOME (Word8VectorSlice.full (Byte.stringToBytes s))
        end
    in
      fromChunks cfg getChunk
    end

  fun next (r : reader) : (token * HtmlPos.span) option =
    case !r of
        Active {buffered = t :: ts, decoder, getChunk, finished, finalErrors} =>
          (r := Active {buffered = ts, decoder = decoder, getChunk = getChunk,
                        finished = finished, finalErrors = finalErrors};
           SOME t)
      | Active {buffered = [], decoder, getChunk, finished = true, finalErrors} =>
          NONE
      | Active {buffered = [], decoder, getChunk, finished = false, finalErrors} =>
          case getChunk () of
              SOME sl =>
                let
                  val (toks, nextDec) = feed (decoder, sl)
                in
                  r := Active {buffered = toks, decoder = nextDec, getChunk = getChunk,
                               finished = false, finalErrors = finalErrors};
                  next r
                end
            | NONE =>
                let
                  val (toks, errs) = finishPush decoder
                in
                  r := Active {buffered = toks, decoder = decoder, getChunk = getChunk,
                               finished = true, finalErrors = errs};
                  next r
                end

  fun errors (r : reader) : HtmlPos.error list =
    case !r of
        Active {decoder, finished, finalErrors, ...} =>
          if finished then finalErrors else List.rev (! (#errors decoder))

  fun fold f init r =
    case next r of
        SOME (tok, sp) => fold f (f (tok, sp, init)) r
      | NONE => init

  fun app f r =
    case next r of
        SOME item => (f item; app f r)
      | NONE => ()

  (* ---- Driven tokenization (tree construction steers the tokenizer) ---- *)

  (* What the sink may do before the tokenizer reads its next character. *)
  type control = {
    setState : initial_state -> unit,
    setAllowCdata : bool -> unit
  }

  (* The input of a driven run: an already decoded UTF-8 string, or bytes with
     the encoding chosen by sniffing and the number of BOM bytes to skip. *)
  datatype drive_input =
      DriveString of string
    | DriveBytes of {bytes : Word8Vector.vector, encoding : Encoding.scheme, skipBytes : int}

  (* `drive (cfg, initial, input, sink)` tokenizes `input` from state `initial`,
     handing every token to `sink ctl` the moment it is emitted, and returns
     the tokenizer's parse errors. The last token is `Eof`. *)
  fun drive (cfg : HtmlConfig.config, initial : initial_state, input : drive_input,
             sink : control -> token * HtmlPos.span -> unit) : HtmlPos.error list =
    let
      val dec = initialDecoder (cfg, RawSpec {initialState = initial, lastStartTag = NONE, allowCdata = false})
      val ctl : control = {
        setState = fn s => #state dec := stateFromInitial s,
        setAllowCdata = fn b => #allowCdata dec := b
      }
      val () = #sink dec := SOME (sink ctl)
      val () =
        case input of
            DriveString s =>
              (let
                 val totalBytes = String.size s
               in
                 #enc dec := Encoding.Utf8;
                 #bytesProcessed dec := IntInf.fromInt totalBytes;
                 checkInputBytes dec;
                 if Utf8.isValid s then
                   feedDecodedString (dec, s)
                 else
                   let
                     val sl = Word8VectorSlice.full (Byte.stringToBytes s)
                     val (text, byteDec) = Encoding.decodeChunk (Encoding.decoderWith (Encoding.Utf8, Encoding.Replace), sl)
                   in
                     feedDecodedString (dec, text);
                     feedDecodedString (dec, Encoding.finishDecode byteDec)
                   end
               end)
          | DriveBytes {bytes, encoding, skipBytes} =>
              let
                val totalBytes = Word8Vector.length bytes
                val sl = Word8VectorSlice.slice (bytes, skipBytes, NONE)
                val () = #enc dec := encoding
                val () = #bytesProcessed dec := IntInf.fromInt totalBytes
                val () = checkInputBytes dec
                val (text, byteDec) = Encoding.decodeChunk (Encoding.decoderWith (encoding, Encoding.Replace), sl)
              in
                feedDecodedString (dec, text);
                feedDecodedString (dec, Encoding.finishDecode byteDec)
              end
      val () = stepCodepoint (dec, ~1)
      val () = flushChars dec
    in
      List.rev (!(#errors dec))
    end

end
