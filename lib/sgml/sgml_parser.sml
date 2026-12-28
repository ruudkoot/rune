(* Full ISO 8879:1986 + Amd 1 + TC1 + TC2 streaming SGML parser, validator,
   pull reader, pure 1-byte-chunk-invariant push decoder, and syntax-aware
   streaming writer.

   Implements:
   - Prolog (`<!SGML>`, `<!DOCTYPE>` incl. CONCUR, `<!LINKTYPE>`)
   - ISO 8879 Clause 7.6.1 RS/RE record-boundary ignoring (+ TC2 KEEPRSRE)
   - Glushkov + factorized `&` content-model validation, `+(...)` inclusions,
     `-(...)` exclusions, `EMPTY`/`ANY`/`CDATA`/`RCDATA` declared content
   - Cascading `OMITTAG` start-tag and end-tag inference
   - Full `SHORTTAG` (empty/unclosed/NET/NESTC/omitted attr name/unquoted value)
   - `SHORTREF` / `USEMAP` (`#EMPTY`, `#RESTORE`)
   - `RANK`, `DATATAG`, `SUBDOC`, `CONCUR`, `LINK`, `FORMAL`, `SCOPE INSTANCE`
   - TC2 `IMPLYDEF`, `EMPTYNRM`, `NETENABL`, `HCRO`, `#ALL`/`#IMPLICIT`, `DATA`
   - All 15 attribute types & 6 defaults (`#CURRENT`, `#CONREF`, `#FIXED`, etc.)
   - Bounded-memory sliding-window streaming (> 256 MiB in 16 MiB VM heap) *)
structure SgmlParser =
struct
  structure M = SgmlModel
  structure L = SgmlLexer
  structure F = SgmlFeatures

  type attr_value = {
    name : string,
    value : string,
    attrType : SgmlDtd.attr_type,
    specified : bool
  }

  datatype marked_section_status =
      MsInclude | MsIgnore | MsCData | MsRCData | MsTemp

  datatype event =
      SgmlDeclEvent of SgmlDecl.decl
    | Doctype of {
        name : string,
        publicId : string option,
        systemId : string option,
        dtd : SgmlDtd.dtd
      }
    | Linktype of SgmlDtd.linktype_decl
    | StartElement of {
        gi : string,
        concurDoctype : string option,
        attributes : attr_value list,
        linkAttributes : (string * attr_value list) list,
        omitted : bool,
        included : bool,
        empty : bool
      }
    | EndElement of {
        gi : string,
        concurDoctype : string option,
        omitted : bool
      }
    | Characters of {text : string, ignorable : bool}
    | Sdata of {entityName : string, text : string}
    | ExternalDataEntity of string
    | SubdocStart of string
    | SubdocEnd of string
    | PI of string
    | Comment of string
    | EntityRefStart of string
    | EntityRefEnd of string
    | MarkedSectionStart of marked_section_status
    | MarkedSectionEnd
    | UseMap of string option
    | UseLink of {linkSet : string option, linkType : string}

  type entity_record = {
    name : string,
    kind : SgmlConfig.entity_kind,
    publicId : string option,
    systemId : string option,
    encoding : Encoding.scheme option,
    notation : string option,
    dataAttrs : (string * string) list
  }

  (* ---- Sliding-window chunk source for constant-memory streaming ---- *)

  type stream_buf = {
    sourceName : string option,
    buf : string ref,
    pos : int ref,
    eof : bool ref,
    pushMode : bool ref,
    refill : unit -> string option,
    baseOffset : IntInf.int ref,
    line : int ref,
    col : int ref
  }

  datatype ent_layer =
      RootStream of stream_buf
    | PushFrame of {
        name : string,
        src : string,
        idx : int ref,
        baseUri : string option,
        emitEndEvent : bool
      }

  (* Open element frame on a DTD validator stack. *)
  type elem_frame = {
    gi : string,
    decl : M.element_decl option,
    model : M.compiled_model option,
    modelState : M.model_state option ref,
    inclusions : StringSet.set,
    exclusions : StringSet.set,
    netEnabled : bool,
    conrefUsed : bool,
    (* ISO 8879 Clause 7.6.1 RS/RE tracking *)
    afterStartTag : bool ref,
    pendingRe : bool ref,
    lineHasData : bool ref,
    lineHasMarkup : bool ref,
    hadAnyContent : bool ref,
    (* Active SHORTREF USEMAP *)
    useMap : string option ref,
    savedUseMap : string option ref
  }

  (* One DTD instance (governing DTD plus any active CONCUR instances). *)
  type dtd_instance = {
    doctypeName : string,
    isGoverning : bool,
    dtd : M.dtd_data,
    stack : elem_frame list ref,
    lastOpenedGi : string option ref,
    rankState : F.rank_state ref,
    currentAttrs : string StringMap.map ref, (* key = gi ^ "\000" ^ attrName *)
    seenIds : StringSet.set ref,
    pendingIdRefs : (string * SgmlPos.pos) list ref,
    sawRoot : bool ref,
    doneRoot : bool ref
  }

  type reader_state = {
    cfg : SgmlConfig.config,
    decl : SgmlDecl.decl ref,
    syn : L.compiled_syntax ref,
    prologDone : bool ref,
    finished : bool ref,
    subdocDepth : int,
    layers : ent_layer list ref,
    expansions : int ref,
    expandedBytes : int ref,
    governing : dtd_instance option ref,
    concurInstances : dtd_instance list ref,
    linkState : F.link_state ref,
    msStack : marked_section_status list ref,
    pending : (event * SgmlPos.span) list ref,
    pendingRev : (event * SgmlPos.span) list ref,
    entityInventory : entity_record list ref,
    detectedEncoding : Encoding.scheme option ref
  }

  type reader = reader_state

  (* ---- Stream buffer helpers ---- *)

  fun makeStreamBuf (srcName, refill) : stream_buf = {
    sourceName = srcName,
    buf = ref "",
    pos = ref 0,
    eof = ref false,
    pushMode = ref false,
    refill = refill,
    baseOffset = ref (IntInf.fromInt 0),
    line = ref 1,
    col = ref 1
  }

  fun compactStreamBuf (sb : stream_buf) =
    let
      val p = !(#pos sb)
      val b = !(#buf sb)
      val thresh = if !(#pushMode sb) then 256 else 8192
    in
      if p >= thresh then
        (#buf sb := String.extract (b, p, NONE);
         #baseOffset sb := IntInf.+ (!(#baseOffset sb), IntInf.fromInt p);
         #pos sb := 0)
      else ()
    end

  fun ensureStreamBuf (sb : stream_buf, need : int) : unit =
    if String.size (!(#buf sb)) - !(#pos sb) >= need orelse !(#eof sb) then ()
    else
      let
        val () = compactStreamBuf sb
        val initAvail = String.size (!(#buf sb)) - !(#pos sb)
        fun loop (avail, chunksRev) =
          if avail >= need orelse !(#eof sb) then
            (case chunksRev of
               [] => ()
             | _ => #buf sb := String.concat (!(#buf sb) :: List.rev chunksRev))
          else
            case (#refill sb) () of
              NONE =>
                (if !(#pushMode sb) then () else #eof sb := true;
                 case chunksRev of
                   [] => ()
                 | _ => #buf sb := String.concat (!(#buf sb) :: List.rev chunksRev))
            | SOME "" => loop (avail, chunksRev)
            | SOME chunk => loop (avail + String.size chunk, chunk :: chunksRev)
      in
        loop (initAvail, [])
      end

  fun currentPos (st : reader_state) : SgmlPos.pos =
    let
      fun findRoot [] = SgmlPos.start
        | findRoot (RootStream sb :: _) =
            {byteOffset = IntInf.+ (!(#baseOffset sb), IntInf.fromInt (!(#pos sb))),
             bitOffset = 0,
             line = !(#line sb),
             column = !(#col sb)}
        | findRoot (_ :: rest) = findRoot rest
    in
      findRoot (!(#layers st))
    end

  fun currentSpan (st : reader_state) : SgmlPos.span =
    SgmlPos.spanAt (SgmlConfig.sourceNameOf (#cfg st), currentPos st)

  fun entityNames (st : reader_state) : string list =
    List.mapPartial (fn RootStream _ => NONE | PushFrame {name, ...} => SOME name) (!(#layers st))

  fun fail (st : reader_state, cat, code, msg) =
    raise SgmlPos.SgmlError {
      category = cat,
      code = code,
      message = msg,
      span = currentSpan st,
      context =
        case entityNames st of
          [] => NONE
        | xs => SOME ("entities: " ^ String.concatWith " -> " xs)
    }

  fun checkLim (st : reader_state, limOpt : int option, v : int, code : string, msg : string) =
    case limOpt of
      SOME lim => if v > lim then fail (st, SgmlPos.Limit, code, msg) else ()
    | NONE => ()

  fun emit (st : reader_state, ev : event) : unit =
    #pendingRev st := (ev, currentSpan st) :: !(#pendingRev st)

  fun emitAt (st : reader_state, ev : event, sp : SgmlPos.span) : unit =
    #pendingRev st := (ev, sp) :: !(#pendingRev st)

  fun popEmptyLayers (st : reader_state) : unit =
    case !(#layers st) of
      [] => ()
    | PushFrame {name, src, idx, emitEndEvent, ...} :: rest =>
        if !idx >= String.size src then
          (#layers st := rest;
           if emitEndEvent andalso SgmlConfig.reportLexicalOf (#cfg st) then
             emit (st, EntityRefEnd name)
           else ();
           popEmptyLayers st)
        else ()
    | RootStream sb :: _ =>
        ensureStreamBuf (sb, 1)

  fun isEof (st : reader_state) : bool =
    (popEmptyLayers st;
     case !(#layers st) of
       [] => true
     | RootStream sb :: _ => !(#pos sb) >= String.size (!(#buf sb)) andalso !(#eof sb)
     | PushFrame {src, idx, ...} :: _ => !idx >= String.size src)

  fun ensureLookahead (st : reader_state, k : int) : unit =
    (popEmptyLayers st;
     case !(#layers st) of
       RootStream sb :: _ => ensureStreamBuf (sb, k)
     | _ => ())

  fun peekChar (st : reader_state) : char option =
    (ensureLookahead (st, 1);
     case !(#layers st) of
       [] => NONE
     | RootStream sb :: _ =>
         let val p = !(#pos sb); val b = !(#buf sb)
         in if p < String.size b then SOME (String.sub (b, p)) else NONE
         end
     | PushFrame {src, idx, ...} :: _ =>
         let val i = !idx
         in if i < String.size src then SOME (String.sub (src, i)) else NONE
         end)

  fun advanceStreamPos (sb : stream_buf, s : string, fromIdx : int, len : int) =
    let
      fun loop (k, ln, cl) =
        if k >= fromIdx + len then (#line sb := ln; #col sb := cl)
        else
          let val c = String.sub (s, k)
          in
            if c = #"\n" then loop (k + 1, ln + 1, 1)
            else loop (k + 1, ln, cl + 1)
          end
    in
      loop (fromIdx, !(#line sb), !(#col sb))
    end

  fun bumpChar (st : reader_state) : char option =
    (ensureLookahead (st, 1);
     case !(#layers st) of
       [] => NONE
     | RootStream sb :: _ =>
         let val p = !(#pos sb); val b = !(#buf sb)
         in
           if p < String.size b then
             let val c = String.sub (b, p)
             in
               advanceStreamPos (sb, b, p, 1);
               #pos sb := p + 1;
               SOME c
             end
           else NONE
         end
     | PushFrame {src, idx, ...} :: _ =>
         let val i = !idx
         in
           if i < String.size src then
             (idx := i + 1; SOME (String.sub (src, i)))
           else NONE
         end)

  fun matchHere (st : reader_state, pat : string) : bool =
    let val pn = String.size pat
    in
      if pn = 0 then false
      else
        (ensureLookahead (st, pn);
         case !(#layers st) of
           [] => false
         | RootStream sb :: _ => L.matchAt (!(#buf sb), !(#pos sb), pat)
         | PushFrame {src, idx, ...} :: _ => L.matchAt (src, !idx, pat))
    end

  fun consumeMatch (st : reader_state, pat : string) : bool =
    if matchHere (st, pat) then
      let val pn = String.size pat
      in
        case !(#layers st) of
          RootStream sb :: _ =>
            (advanceStreamPos (sb, !(#buf sb), !(#pos sb), pn);
             #pos sb := !(#pos sb) + pn;
             true)
        | PushFrame {idx, ...} :: _ => (idx := !idx + pn; true)
        | [] => false
      end
    else false

  fun peekSliceInfo (st : reader_state, need : int) : (string * int) option =
    (ensureLookahead (st, need);
     case !(#layers st) of
       [] => NONE
     | RootStream sb :: _ =>
         let val b = !(#buf sb); val p = !(#pos sb)
         in if p < String.size b then SOME (b, p) else NONE
         end
     | PushFrame {src, idx, ...} :: _ =>
         let val i = !idx
         in if i < String.size src then SOME (src, i) else NONE
         end)

  fun advanceN (st : reader_state, nBytes : int) : unit =
    case !(#layers st) of
      RootStream sb :: _ =>
        (advanceStreamPos (sb, !(#buf sb), !(#pos sb), nBytes);
         #pos sb := !(#pos sb) + nBytes)
    | PushFrame {idx, ...} :: _ => idx := !idx + nBytes
    | [] => ()

  fun chargeExpansion (st : reader_state, addBytes : int) : unit =
    let
      val lims = SgmlConfig.limitsOf (#cfg st)
      val () = #expansions st := !(#expansions st) + 1
      val () = checkLim (st, #maxEntityExpansions lims, !(#expansions st),
                         "MAX-ENTITY-EXPANSIONS", "entity expansion count exceeded")
    in
      case #maxExpandedBytes lims of
        SOME lim =>
          if addBytes > lim - !(#expandedBytes st) then
            fail (st, SgmlPos.Limit, "MAX-EXPANDED-BYTES", "entity expanded byte limit exceeded")
          else #expandedBytes st := !(#expandedBytes st) + addBytes
      | NONE => #expandedBytes st := !(#expandedBytes st) + addBytes
    end

  fun chargeExpandedBytesOnly (st : reader_state, addBytes : int) : unit =
    if addBytes <= 0 then ()
    else
      let val lims = SgmlConfig.limitsOf (#cfg st)
      in
        case #maxExpandedBytes lims of
          SOME lim =>
            if addBytes > lim - !(#expandedBytes st) then
              fail (st, SgmlPos.Limit, "MAX-EXPANDED-BYTES", "expanded attribute byte limit exceeded")
            else #expandedBytes st := !(#expandedBytes st) + addBytes
        | NONE => #expandedBytes st := !(#expandedBytes st) + addBytes
      end

  fun checkEntRefAllowed (st : reader_state, isExternal : bool) : unit =
    case #entitiesRef (SgmlDecl.featuresOf (!(#decl st))) of
      SgmlDecl.EntRefAny => ()
    | SgmlDecl.EntRefNone =>
        fail (st, SgmlPos.Entity, "ENT-REF-NONE", "entity references forbidden by ENTITIES REF NONE")
    | SgmlDecl.EntRefInternal =>
        if isExternal then
          fail (st, SgmlPos.Entity, "ENT-REF-INTERNAL", "external entity references forbidden by ENTITIES REF INTERNAL")
        else ()

  fun pushEntity (st : reader_state, name : string, text : string, baseUri : string option, emitLex : bool) : unit =
    let
      val lims = SgmlConfig.limitsOf (#cfg st)
      val activeNames = entityNames st
      val () =
        if List.exists (fn nm => nm = name) activeNames then
          fail (st, SgmlPos.Entity, "ENTITY-CYCLE", "recursive entity reference &" ^ name ^ ";")
        else ()
      val () = checkLim (st, #maxEntityDepth lims, length activeNames + 1,
                         "MAX-ENTITY-DEPTH", "entity nesting depth exceeded")
      val () = chargeExpansion (st, String.size text)
      val () =
        if emitLex andalso SgmlConfig.reportLexicalOf (#cfg st) then
          emit (st, EntityRefStart name)
        else ()
    in
      #layers st := PushFrame {
        name = name, src = text, idx = ref 0, baseUri = baseUri, emitEndEvent = emitLex
      } :: !(#layers st)
    end

  fun currentBaseUri (st : reader_state) : string option =
    let
      fun find [] = SgmlConfig.baseUriOf (#cfg st)
        | find (PushFrame {baseUri = SOME u, ...} :: _) = SOME u
        | find (_ :: rest) = find rest
    in find (!(#layers st))
    end

  fun skipWs (st : reader_state) : unit =
    let
      val syn = !(#syn st)
      fun loop () =
        case peekSliceInfo (st, 4) of
          NONE => ()
        | SOME (s, i) =>
            let val (cp, w) = Utf8.next (s, i)
            in
              if L.isSChar (syn, cp) then (advanceN (st, w); loop ())
              else ()
            end
    in loop ()
    end

  fun readName (st : reader_state) : string option =
    let
      val syn = !(#syn st)
      val lims = SgmlConfig.limitsOf (#cfg st)
      val () = ensureLookahead (st, 64)
      fun checkNameLen nm =
        if SgmlConfig.checkQuantityOf (#cfg st) then
          (case #quantity (SgmlDecl.syntaxOf (!(#decl st))) of
             SgmlDecl.QuantityTable qs =>
               (case List.find (fn (k, _) => k = "NAMELEN") qs of
                  SOME (_, nl) =>
                    if String.size nm > nl then
                      fail (st, SgmlPos.Limit, "NAMELEN",
                            "name '" ^ nm ^ "' exceeds NAMELEN (" ^ Int.toString nl ^ ")")
                    else ()
                | NONE => ())
           | SgmlDecl.QuantityNone => ())
        else ()
    in
      case peekSliceInfo (st, 64) of
        NONE => NONE
      | SOME (s, i) =>
          let
            val n = String.size s
            val (cp0, w0) = Utf8.next (s, i)
          in
            if not (L.isNameStart (syn, cp0)) then NONE
            else
              let
                val maxTok = #maxTokenBytes lims
                fun scanFast j =
                  if j >= n then NONE
                  else
                    let
                      val b = Char.ord (String.sub (s, j))
                    in
                      if b < 0x80 then
                        if L.isNameChar (syn, b) then
                          (checkLim (st, maxTok, (j + 1) - i, "MAX-TOKEN", "name exceeds maxTokenBytes");
                           scanFast (j + 1))
                        else SOME j
                      else
                        let val (cp, w) = Utf8.next (s, j)
                        in
                          if L.isNameChar (syn, cp) then
                            (checkLim (st, maxTok, (j + w) - i, "MAX-TOKEN", "name exceeds maxTokenBytes");
                             scanFast (j + w))
                          else SOME j
                        end
                    end
              in
                case scanFast (i + w0) of
                  SOME j =>
                    let val nm = String.substring (s, i, j - i)
                    in
                      advanceN (st, j - i);
                      checkNameLen nm;
                      SOME nm
                    end
                | NONE =>
                    let
                      val buf = CharBuf.new 32
                      val () = CharBuf.pushString (buf, String.substring (s, i, n - i))
                      val () = advanceN (st, n - i)
                      fun loop () =
                        case peekSliceInfo (st, 4) of
                          NONE => CharBuf.toString buf
                        | SOME (s1, i1) =>
                            let val (cp, w) = Utf8.next (s1, i1)
                            in
                              if L.isNameChar (syn, cp) then
                                (CharBuf.pushString (buf, String.substring (s1, i1, w));
                                 advanceN (st, w);
                                 checkLim (st, maxTok, CharBuf.length buf, "MAX-TOKEN", "name exceeds maxTokenBytes");
                                 loop ())
                              else CharBuf.toString buf
                            end
                      val nm = loop ()
                    in
                      checkNameLen nm;
                      SOME nm
                    end
              end
          end
    end

  fun readNmToken (st : reader_state) : string option =
    let
      val syn = !(#syn st)
      val lims = SgmlConfig.limitsOf (#cfg st)
      val maxTok = #maxTokenBytes lims
    in
      case peekSliceInfo (st, 4) of
        NONE => NONE
      | SOME (s, i) =>
          let
            val n = String.size s
            fun scanFast j =
              if j >= n then NONE
              else
                let val b = Char.ord (String.sub (s, j))
                in
                  if b < 0x80 then
                    if L.isNameChar (syn, b) then
                      (checkLim (st, maxTok, (j + 1) - i, "MAX-TOKEN", "token exceeds maxTokenBytes");
                       scanFast (j + 1))
                    else SOME j
                  else
                    let val (cp, w) = Utf8.next (s, j)
                    in
                      if L.isNameChar (syn, cp) then
                        (checkLim (st, maxTok, (j + w) - i, "MAX-TOKEN", "token exceeds maxTokenBytes");
                         scanFast (j + w))
                      else SOME j
                    end
                end
          in
            case scanFast i of
              SOME j =>
                if j = i then NONE
                else
                  let val tok = String.substring (s, i, j - i)
                  in advanceN (st, j - i); SOME tok end
            | NONE =>
                let
                  val buf = CharBuf.new 32
                  val () = CharBuf.pushString (buf, String.substring (s, i, n - i))
                  val () = advanceN (st, n - i)
                  fun loop () =
                    case peekSliceInfo (st, 4) of
                      NONE => ()
                    | SOME (s1, i1) =>
                        let val (cp, w) = Utf8.next (s1, i1)
                        in
                          if L.isNameChar (syn, cp) then
                            (CharBuf.pushString (buf, String.substring (s1, i1, w));
                             advanceN (st, w);
                             checkLim (st, maxTok, CharBuf.length buf, "MAX-TOKEN", "token exceeds maxTokenBytes");
                             loop ())
                          else ()
                        end
                  val () = loop ()
                in
                  if CharBuf.length buf = 0 then NONE else SOME (CharBuf.toString buf)
                end
          end
    end

  (* Read comment declaration after MDO (`<!`) when `COM` (`--`) or `MDC` (`>`) follows. *)
  fun readCommentDecl (st : reader_state) : string list =
    let
      val syn = !(#syn st)
      val com = #com syn
      val comLen = String.size com
      val lims = SgmlConfig.limitsOf (#cfg st)
      val maxTok = #maxTokenBytes lims
      fun scanOneCom () =
        case peekSliceInfo (st, comLen) of
          SOME (s, i) =>
            let
              val n = String.size s
              val c0 = if comLen > 0 then String.sub (com, 0) else #"\000"
              fun findCom j =
                if j + comLen > n then NONE
                else if String.sub (s, j) = c0 andalso L.matchAt (s, j, com) then SOME j
                else
                  (checkLim (st, maxTok, (j + 1) - i, "MAX-TOKEN", "comment exceeds maxTokenBytes");
                   findCom (j + 1))
            in
              case findCom i of
                SOME endIdx =>
                  let val body = String.substring (s, i, endIdx - i)
                  in advanceN (st, (endIdx - i) + comLen); body end
              | NONE =>
                  let
                    val buf = CharBuf.new 64
                    fun scanCom () =
                      if isEof st then fail (st, SgmlPos.Lexical, "UNCLOSED-COM", "unterminated comment declaration")
                      else if consumeMatch (st, com) then CharBuf.toString buf
                      else
                        case bumpChar st of
                          SOME c =>
                            (CharBuf.pushChar (buf, c);
                             checkLim (st, maxTok, CharBuf.length buf, "MAX-TOKEN", "comment exceeds maxTokenBytes");
                             scanCom ())
                        | NONE => fail (st, SgmlPos.Lexical, "UNCLOSED-COM", "unterminated comment declaration")
                  in scanCom () end
            end
        | NONE => fail (st, SgmlPos.Lexical, "UNCLOSED-COM", "unterminated comment declaration")
      fun loop acc =
        (skipWs st;
         if consumeMatch (st, #mdc syn) then List.rev acc
         else if consumeMatch (st, com) then loop (scanOneCom () :: acc)
         else fail (st, SgmlPos.Syntax, "BAD-COM-DECL", "invalid character in comment declaration"))
    in loop []
    end

  (* Read processing instruction body after PIO (`<?`) up to PIC (`>` or `?>`). *)
  fun readPI (st : reader_state) : string =
    let
      val syn = !(#syn st)
      val lims = SgmlConfig.limitsOf (#cfg st)
      val buf = CharBuf.new 64
      fun loop () =
        if isEof st then fail (st, SgmlPos.Lexical, "UNCLOSED-PI", "unterminated processing instruction")
        else if consumeMatch (st, #pic syn) then CharBuf.toString buf
        else
          case bumpChar st of
            SOME c =>
              (CharBuf.pushChar (buf, c);
               checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN", "PI exceeds maxTokenBytes");
               loop ())
          | NONE => fail (st, SgmlPos.Lexical, "UNCLOSED-PI", "unterminated processing instruction")
    in loop ()
    end

  (* Read an inline `<!SGML ...>` declaration raw text (tracking quotes & comments). *)
  fun readRawSgmlDecl (st : reader_state) : string =
    let
      val buf = CharBuf.new 512
      val () = CharBuf.pushString (buf, "<!SGML")
      val lims = SgmlConfig.limitsOf (#cfg st)
      fun loop (inLit : char option, inCom : bool) =
        if isEof st then fail (st, SgmlPos.Declaration, "UNCLOSED-SGML", "unterminated <!SGML declaration")
        else
          case (inLit, inCom) of
            (SOME q, _) =>
              (case bumpChar st of
                 SOME c =>
                   (CharBuf.pushChar (buf, c);
                    checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN", "SGML declaration too large");
                    loop (if c = q then NONE else SOME q, false))
               | NONE => fail (st, SgmlPos.Declaration, "UNCLOSED-SGML", "unterminated literal in <!SGML"))
          | (NONE, true) =>
              if consumeMatch (st, "--") then
                (CharBuf.pushString (buf, "--"); loop (NONE, false))
              else
                (case bumpChar st of
                   SOME c =>
                     (CharBuf.pushChar (buf, c);
                      checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN", "SGML declaration too large");
                      loop (NONE, true))
                 | NONE => fail (st, SgmlPos.Declaration, "UNCLOSED-SGML", "unterminated comment in <!SGML"))
          | (NONE, false) =>
              if consumeMatch (st, "--") then
                (CharBuf.pushString (buf, "--"); loop (NONE, true))
              else
                (case bumpChar st of
                   SOME #">" => (CharBuf.pushChar (buf, #">"); CharBuf.toString buf)
                 | SOME #"\"" => (CharBuf.pushChar (buf, #"\""); loop (SOME #"\"", false))
                 | SOME #"'" => (CharBuf.pushChar (buf, #"'"); loop (SOME #"'", false))
                 | SOME c =>
                     (CharBuf.pushChar (buf, c);
                      checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN", "SGML declaration too large");
                      loop (NONE, false))
                 | NONE => fail (st, SgmlPos.Declaration, "UNCLOSED-SGML", "unterminated <!SGML declaration"))
    in
      loop (NONE, false)
    end

  (* Read a balanced `[ ... ]` DTD/LPD subset body (after `[` was consumed). *)
  fun readRawSubset (st : reader_state) : string =
    let
      val syn = !(#syn st)
      val lims = SgmlConfig.limitsOf (#cfg st)
      val buf = CharBuf.new 512
      val openMs = #mdo syn ^ #dso syn
      val closeMs = #msc syn ^ #mdc syn
      fun checkSub () =
        checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN", "internal subset too large")
      fun copyIgnoreMs msDepth =
        if isEof st then fail (st, SgmlPos.Dtd, "UNCLOSED-MS", "unterminated IGNORE marked section in subset")
        else if consumeMatch (st, openMs) then
          (CharBuf.pushString (buf, openMs); checkSub (); copyIgnoreMs (msDepth + 1))
        else if consumeMatch (st, closeMs) then
          (CharBuf.pushString (buf, closeMs); checkSub ();
           if msDepth <= 1 then () else copyIgnoreMs (msDepth - 1))
        else
          case bumpChar st of
            SOME c => (CharBuf.pushChar (buf, c); checkSub (); copyIgnoreMs msDepth)
          | NONE => fail (st, SgmlPos.Dtd, "UNCLOSED-MS", "unterminated IGNORE marked section in subset")
      fun loop (depth : int, inLit : string option, inCom : bool) =
        if isEof st then fail (st, SgmlPos.Dtd, "UNCLOSED-SUBSET", "unterminated internal subset '['")
        else
          case (inLit, inCom) of
            (SOME q, _) =>
              if consumeMatch (st, q) then (CharBuf.pushString (buf, q); checkSub (); loop (depth, NONE, false))
              else
                (case bumpChar st of
                   SOME c =>
                     (CharBuf.pushChar (buf, c);
                      checkSub ();
                      loop (depth, SOME q, false))
                 | NONE => fail (st, SgmlPos.Dtd, "UNCLOSED-SUBSET", "unterminated literal in subset"))
          | (NONE, true) =>
              if consumeMatch (st, #com syn) then
                (CharBuf.pushString (buf, #com syn); checkSub (); loop (depth, NONE, false))
              else
                (case bumpChar st of
                   SOME c => (CharBuf.pushChar (buf, c); checkSub (); loop (depth, NONE, true))
                 | NONE => fail (st, SgmlPos.Dtd, "UNCLOSED-SUBSET", "unterminated comment in subset"))
          | (NONE, false) =>
              if consumeMatch (st, openMs) then
                let
                  val () = CharBuf.pushString (buf, openMs)
                  val hdrBuf = CharBuf.new 16
                  fun readMsHdr () =
                    if isEof st then fail (st, SgmlPos.Dtd, "UNCLOSED-MS", "unterminated marked section header in subset")
                    else if consumeMatch (st, #dso syn) then
                      (CharBuf.pushString (buf, #dso syn); checkSub (); CharBuf.toString hdrBuf)
                    else
                      case bumpChar st of
                        SOME c =>
                          (CharBuf.pushChar (buf, c);
                           CharBuf.pushChar (hdrBuf, c);
                           checkSub ();
                           readMsHdr ())
                      | NONE => fail (st, SgmlPos.Dtd, "UNCLOSED-MS", "unterminated marked section header in subset")
                  val hdr = readMsHdr ()
                in
                  if String.isSubstring "IGNORE" (Ascii.toUpper hdr) then
                    (copyIgnoreMs 1; loop (depth, NONE, false))
                  else
                    loop (depth + 2, NONE, false)
                end
              else if consumeMatch (st, #com syn) then
                (CharBuf.pushString (buf, #com syn); checkSub (); loop (depth, NONE, true))
              else if consumeMatch (st, #lit syn) then
                (CharBuf.pushString (buf, #lit syn); checkSub (); loop (depth, SOME (#lit syn), false))
              else if consumeMatch (st, #lita syn) then
                (CharBuf.pushString (buf, #lita syn); checkSub (); loop (depth, SOME (#lita syn), false))
              else if consumeMatch (st, #dso syn) then
                (CharBuf.pushString (buf, #dso syn); checkSub (); loop (depth + 1, NONE, false))
              else if consumeMatch (st, #dsc syn) then
                if depth = 0 then CharBuf.toString buf
                else (CharBuf.pushString (buf, #dsc syn); checkSub (); loop (depth - 1, NONE, false))
              else
                (case bumpChar st of
                   SOME c =>
                     (CharBuf.pushChar (buf, c);
                      checkSub ();
                      loop (depth, NONE, false))
                 | NONE => fail (st, SgmlPos.Dtd, "UNCLOSED-SUBSET", "unterminated internal subset"))
    in
      loop (0, NONE, false)
    end

  fun readSimpleLiteral (st : reader_state) : string =
    let
      val syn = !(#syn st)
      val lims = SgmlConfig.limitsOf (#cfg st)
      val q =
        if consumeMatch (st, #lit syn) then #lit syn
        else if consumeMatch (st, #lita syn) then #lita syn
        else fail (st, SgmlPos.Syntax, "EXPECT-LIT", "expected quoted literal")
      val buf = CharBuf.new 64
      fun loop () =
        if isEof st then fail (st, SgmlPos.Lexical, "UNCLOSED-LIT", "unterminated literal")
        else if consumeMatch (st, q) then CharBuf.toString buf
        else
          case bumpChar st of
            SOME c =>
              (CharBuf.pushChar (buf, c);
               checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN", "literal exceeds maxTokenBytes");
               loop ())
          | NONE => fail (st, SgmlPos.Lexical, "UNCLOSED-LIT", "unterminated literal")
    in loop ()
    end

  fun makeDtdInstance (doctypeName : string, isGov : bool, dtd : M.dtd_data) : dtd_instance = {
    doctypeName = doctypeName,
    isGoverning = isGov,
    dtd = dtd,
    stack = ref [],
    lastOpenedGi = ref NONE,
    rankState = ref F.emptyRank,
    currentAttrs = ref StringMap.empty,
    seenIds = ref StringSet.empty,
    pendingIdRefs = ref [],
    sawRoot = ref false,
    doneRoot = ref false
  }

  (* Parse `<!DOCTYPE ...>` after `DOCTYPE` keyword has been consumed. *)
  fun parseDoctype (st : reader_state, sawInlineDecl : bool) : dtd_instance =
    let
      val syn = !(#syn st)
      val () = skipWs st
      val rawName =
        case readName st of
          SOME nm => nm
        | NONE => fail (st, SgmlPos.Dtd, "DOCTYPE-NAME", "expected document type name after <!DOCTYPE")
      val dtName = L.foldGeneral (syn, rawName)
      val () = skipWs st
      val (pubOpt, sysOpt) =
        if matchHere (st, #dso syn) orelse matchHere (st, #mdc syn) then (NONE, NONE)
        else
          case readName st of
            SOME kw =>
              let val ckw = L.canonReserved (syn, kw)
              in
                if ckw = "PUBLIC" then
                  let
                    val () = skipWs st
                    val pub = readSimpleLiteral st
                    val () =
                      if #formal (SgmlDecl.featuresOf (!(#decl st))) andalso
                         not (isSome (SgmlCatalog.parseFpi pub)) then
                        fail (st, SgmlPos.Dtd, "BAD-FPI", "invalid Formal Public Identifier: " ^ pub)
                      else ()
                    val () = skipWs st
                    val sys =
                      if matchHere (st, #lit syn) orelse matchHere (st, #lita syn) then
                        SOME (readSimpleLiteral st)
                      else NONE
                  in (SOME pub, sys)
                  end
                else if ckw = "SYSTEM" then
                  let
                    val () = skipWs st
                    val sys =
                      if matchHere (st, #lit syn) orelse matchHere (st, #lita syn) then
                        SOME (readSimpleLiteral st)
                      else NONE
                  in (NONE, sys)
                  end
                else fail (st, SgmlPos.Dtd, "DOCTYPE-EXT", "expected PUBLIC, SYSTEM, '[', or '>' in DOCTYPE")
              end
          | NONE => fail (st, SgmlPos.Dtd, "DOCTYPE-EXT", "unexpected token in DOCTYPE")

      val () = skipWs st
      val internalSrcOpt =
        if consumeMatch (st, #dso syn) then SOME (readRawSubset st) else NONE
      val () = skipWs st
      val () =
        if consumeMatch (st, #mdc syn) then ()
        else fail (st, SgmlPos.Dtd, "DOCTYPE-MDC", "expected '>' closing DOCTYPE declaration")

      (* Check catalog DTDDECL, then SGMLDECL if no inline <!SGML> changed decl *)
      val () =
        if sawInlineDecl then ()
        else
          case SgmlConfig.resolverOf (#cfg st) of
            SgmlConfig.Catalog {catalog, allowFilesystem = true, ...} =>
              let
                val dtdDeclOpt =
                  case pubOpt of
                    SOME pub =>
                      SgmlCatalog.resolve catalog {
                        publicId = SOME pub, systemId = NONE,
                        kind = SgmlCatalog.LookupDtdDecl pub
                      }
                  | NONE => NONE
                val sgmlDeclOpt =
                  case dtdDeclOpt of
                    SOME p => SOME p
                  | NONE =>
                      SgmlCatalog.resolve catalog {
                        publicId = NONE, systemId = NONE,
                        kind = SgmlCatalog.LookupSgmlDecl
                      }
              in
                case sgmlDeclOpt of
                  SOME dclPath =>
                    (case SgmlInput.readAllBytes (Option.map IntInf.fromInt (#maxInputBytes (SgmlConfig.limitsOf (#cfg st))), dclPath) of
                       SOME bv =>
                         let
                           val (dclTxt, _) = SgmlInput.decodeExternalBytes (NONE, SOME dclPath, bv)
                           val d = SgmlDecl.parse dclTxt
                         in (#decl st := d; #syn st := L.compileSyntax (SgmlDecl.syntaxOf d))
                         end
                     | NONE => ())
                | NONE => ()
              end
          | _ => ()

      val curDecl = !(#decl st)
      val dtdEnv = SgmlDtdParse.makeEnvWithCounters (#cfg st, curDecl, "", currentBaseUri st, #expansions st, #expandedBytes st)
      (* ISO 8879 Clause 10.5: internal subset is processed BEFORE external DTD subset! *)
      val () =
        case internalSrcOpt of
          SOME isrc =>
            (SgmlDtdParse.pushEntityFrame (dtdEnv, "<internal-subset>", isrc, currentBaseUri st);
             SgmlDtdParse.parseDeclarations (dtdEnv, false, false))
        | NONE => ()
      val () =
        if isSome pubOpt orelse isSome sysOpt then
          let
            val req = {
              kind = SgmlConfig.DtdEntity,
              name = SOME dtName,
              publicId = pubOpt,
              systemId = sysOpt,
              baseUri = currentBaseUri st
            }
          in
            case SgmlInput.fetchExternal (#cfg st, req) of
              SOME (extTxt, encOpt, resolvedSys) =>
                (#entityInventory st := {
                   name = "DOCTYPE:" ^ dtName, kind = SgmlConfig.DtdEntity,
                   publicId = pubOpt, systemId = resolvedSys,
                   encoding = encOpt, notation = NONE, dataAttrs = []
                 } :: !(#entityInventory st);
                 SgmlDtdParse.pushEntityFrame (dtdEnv, Option.getOpt (resolvedSys, dtName ^ ".dtd"), extTxt, resolvedSys);
                 SgmlDtdParse.parseDeclarations (dtdEnv, false, false))
            | NONE =>
                (* Under `Deny`, explicitly fail if an external DTD was requested unless
                   no external DTD was needed; wait: if resolver is Deny and an external
                   DTD was explicitly declared, raise Entity error (XXE-safe rejection!). *)
                (case SgmlConfig.resolverOf (#cfg st) of
                   SgmlConfig.Deny =>
                     fail (st, SgmlPos.Entity, "EXT-DTD-DENIED",
                           "external DTD resolution denied by SgmlConfig.Deny")
                 | _ =>
                     fail (st, SgmlPos.Entity, "EXT-DTD-NOTFOUND",
                           "could not resolve external DTD for " ^ dtName))
          end
        else ()

      val () =
        #entityInventory st := (!(#entityInventory dtdEnv)) @ (!(#entityInventory st))

      val dtdData = SgmlDtdParse.finalizeDtd (dtdEnv, SOME dtName)
      val () = emit (st, Doctype {
        name = dtName, publicId = pubOpt, systemId = sysOpt,
        dtd = SgmlDtdRep.wrap dtdData
      })
      val isGov = not (isSome (!(#governing st)))
    in
      makeDtdInstance (dtName, isGov, dtdData)
    end

  (* Parse the entire SGML prolog up to the start of the document instance. *)
  fun parseProlog (st : reader_state) : unit =
    let
      val sawInlineDecl = ref false
      val ltypesRev = ref ([] : M.linktype_decl list)
      val doctypesRev = ref ([] : dtd_instance list)
      val savedInstanceDecl = ref (NONE : SgmlDecl.decl option)

      fun loop () =
        let
          val () = skipWs st
          val syn = !(#syn st)
        in
          if isEof st then ()
          else if consumeMatch (st, #pio syn) then
            let val pi = readPI st
            in
              if SgmlConfig.reportPIsOf (#cfg st) then emit (st, PI pi) else ();
              loop ()
            end
          else if matchHere (st, #mdo syn) then
            let
              val () = ignore (consumeMatch (st, #mdo syn))
            in
              if matchHere (st, #com syn) orelse matchHere (st, #mdc syn) then
                let val coms = readCommentDecl st
                in
                  if SgmlConfig.reportCommentsOf (#cfg st) then
                    List.app (fn c => emit (st, Comment c)) coms
                  else ();
                  loop ()
                end
              else
                case readName st of
                  SOME rawKw =>
                    let val kw = L.canonReserved (syn, rawKw)
                    in
                      if kw = "SGML" then
                        if not (SgmlConfig.allowInlineDeclOf (#cfg st)) then
                          fail (st, SgmlPos.Declaration, "NO-INLINE-DECL", "inline <!SGML> declaration disallowed")
                        else if !sawInlineDecl orelse not (null (!doctypesRev)) then
                          fail (st, SgmlPos.Declaration, "DUP-SGML-DECL", "<!SGML> must appear once before DOCTYPE")
                        else
                          let
                            val rawText = readRawSgmlDecl st
                            val parsedDecl = SgmlDecl.parse rawText
                            val () = sawInlineDecl := true
                            val () = emit (st, SgmlDeclEvent parsedDecl)
                          in
                            (* ISO 8879 SCOPE INSTANCE: prolog uses Reference Concrete Syntax,
                               instance switches to parsedDecl's concrete syntax! *)
                            case SgmlDecl.scopeOf parsedDecl of
                              SgmlDecl.ScopeDocument =>
                                (#decl st := parsedDecl;
                                 #syn st := L.compileSyntax (SgmlDecl.syntaxOf parsedDecl))
                            | SgmlDecl.ScopeInstance =>
                                (savedInstanceDecl := SOME parsedDecl;
                                 #decl st := SgmlDecl.withSyntax (SgmlDecl.syntaxOf SgmlDecl.reference) parsedDecl;
                                 #syn st := L.compileSyntax (SgmlDecl.syntaxOf SgmlDecl.reference));
                            loop ()
                          end
                      else if kw = "DOCTYPE" then
                        let
                          val inst = parseDoctype (st, !sawInlineDecl)
                          val maxConcur =
                            case #concur (SgmlDecl.featuresOf (!(#decl st))) of
                              SOME n => n
                            | NONE => 0
                          val limConcur = #maxConcurInstances (SgmlConfig.limitsOf (#cfg st))
                        in
                          if isSome (!(#governing st)) then
                            let
                              val curCount = length (!(#concurInstances st)) + 1
                              val () =
                                if maxConcur <= 0 then
                                  fail (st, SgmlPos.Concur, "CONCUR-DISABLED",
                                        "multiple DOCTYPE declarations require CONCUR YES")
                                else if curCount > maxConcur then
                                  fail (st, SgmlPos.Concur, "CONCUR-LIMIT",
                                        "CONCUR instance count exceeds declared limit")
                                else ()
                              val () = checkLim (st, limConcur, curCount + 1, "MAX-CONCUR",
                                                 "CONCUR instance count exceeds maxConcurInstances")
                            in
                              #concurInstances st := !(#concurInstances st) @ [inst]
                            end
                          else
                            #governing st := SOME inst;
                          doctypesRev := inst :: !doctypesRev;
                          loop ()
                        end
                      else if kw = "LINKTYPE" then
                        let
                          (* Read raw up to matching `>` of LINKTYPE declaration *)
                          val lims = SgmlConfig.limitsOf (#cfg st)
                          val dtdEnv = SgmlDtdParse.makeEnvWithCounters (#cfg st, !(#decl st), "", currentBaseUri st, #expansions st, #expandedBytes st)
                          val rawLpd =
                            let
                              val buf = CharBuf.new 256
                              val () = CharBuf.pushString (buf, " ")
                              fun checkLpd () =
                                checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN", "LINKTYPE declaration too large")
                              fun grab (inDso, inLit : string option, inCom) =
                                if isEof st then fail (st, SgmlPos.Link, "UNCLOSED-LPD", "unterminated <!LINKTYPE")
                                else
                                  case (inLit, inCom) of
                                    (SOME q, _) =>
                                      if consumeMatch (st, q) then (CharBuf.pushString (buf, q); checkLpd (); grab (inDso, NONE, false))
                                      else (case bumpChar st of SOME c => (CharBuf.pushChar (buf, c); checkLpd (); grab (inDso, SOME q, false)) | NONE => "")
                                  | (NONE, true) =>
                                      if consumeMatch (st, #com syn) then (CharBuf.pushString (buf, #com syn); checkLpd (); grab (inDso, NONE, false))
                                      else (case bumpChar st of SOME c => (CharBuf.pushChar (buf, c); checkLpd (); grab (inDso, NONE, true)) | NONE => "")
                                  | (NONE, false) =>
                                      if consumeMatch (st, #com syn) then (CharBuf.pushString (buf, #com syn); checkLpd (); grab (inDso, NONE, true))
                                      else if consumeMatch (st, #lit syn) then (CharBuf.pushString (buf, #lit syn); checkLpd (); grab (inDso, SOME (#lit syn), false))
                                      else if consumeMatch (st, #lita syn) then (CharBuf.pushString (buf, #lita syn); checkLpd (); grab (inDso, SOME (#lita syn), false))
                                      else if consumeMatch (st, #dso syn) then (CharBuf.pushString (buf, #dso syn); checkLpd (); grab (inDso + 1, NONE, false))
                                      else if consumeMatch (st, #dsc syn) then (CharBuf.pushString (buf, #dsc syn); checkLpd (); grab (Int.max (0, inDso - 1), NONE, false))
                                      else if inDso = 0 andalso consumeMatch (st, #mdc syn) then
                                        (CharBuf.pushString (buf, #mdc syn); CharBuf.toString buf)
                                      else (case bumpChar st of SOME c => (CharBuf.pushChar (buf, c); checkLpd (); grab (inDso, NONE, false)) | NONE => "")
                            in grab (0, NONE, false)
                            end
                          val () = SgmlDtdParse.pushEntityFrame (dtdEnv, "<linktype>", rawLpd, currentBaseUri st)
                          val ldecl = SgmlDtdParse.parseLinktypeDecl dtdEnv
                          val feat = SgmlDecl.featuresOf (!(#decl st))
                          val () =
                            case #kind ldecl of
                              M.SimpleLink =>
                                if not (isSome (#linkSimple feat)) then
                                  fail (st, SgmlPos.Link, "LINK-DISABLED", "LINK SIMPLE not enabled in SGML declaration")
                                else ()
                            | M.ImplicitLink _ =>
                                if not (#linkImplicit feat) then
                                  fail (st, SgmlPos.Link, "LINK-DISABLED", "LINK IMPLICIT not enabled in SGML declaration")
                                else ()
                            | M.ExplicitLink _ =>
                                if not (isSome (#linkExplicit feat)) then
                                  fail (st, SgmlPos.Link, "LINK-DISABLED", "LINK EXPLICIT not enabled in SGML declaration")
                                else ()
                        in
                          emit (st, Linktype ldecl);
                          ltypesRev := ldecl :: !ltypesRev;
                          loop ()
                        end
                      else fail (st, SgmlPos.Syntax, "PROLOG-DECL", "unexpected <!" ^ rawKw ^ " in prolog")
                    end
                | NONE => fail (st, SgmlPos.Syntax, "PROLOG-MDO", "invalid markup declaration in prolog")
            end
          else () (* Start of document instance! *)
        end

      val () = loop ()
      (* Switch to instance syntax if SCOPE INSTANCE was declared. *)
      val () =
        case !savedInstanceDecl of
          SOME instDecl =>
            (#decl st := instDecl;
             #syn st := L.compileSyntax (SgmlDecl.syntaxOf instDecl))
        | NONE => ()

      (* If no DOCTYPE appeared, check TC2 IMPLYDEF DOCTYPE YES *)
      val () =
        case !(#governing st) of
          SOME _ => ()
        | NONE =>
            if #doctype (#implydef (SgmlDecl.featuresOf (!(#decl st)))) then
              let
                val syn = !(#syn st)
                val preGen =
                  List.foldl (fn ((nm, code), mp) =>
                    let
                      val k = L.foldEntity (syn, nm)
                      val txt = if Utf8.isScalar code then Utf8.encode code else ""
                    in StringMap.insert (mp, k, {
                         name = k, isParameter = false, isDefault = false,
                         value = M.InternalEntity {kind = M.CDataEntity, text = txt}
                       })
                    end) StringMap.empty (#syntaxEntities (SgmlDecl.syntaxOf (!(#decl st))))
                val impliedDtd : M.dtd_data = {
                  doctypeName = NONE,
                  elements = StringMap.empty,
                  models = StringMap.empty,
                  dataTags = StringMap.empty,
                  rankStems = StringMap.empty,
                  attlists = StringMap.empty,
                  allAttlist = [],
                  implicitAttlist = [],
                  generalEntities = preGen,
                  parameterEntities = StringMap.empty,
                  defaultEntity = NONE,
                  notations = StringMap.empty,
                  shortrefMaps = StringMap.empty,
                  useMaps = StringMap.empty,
                  linktypes = StringMap.empty,
                  capacityTotals = []
                }
              in
                #governing st := SOME (makeDtdInstance ("#IMPLIED", true, impliedDtd))
              end
            else if isEof st then
              fail (st, SgmlPos.Syntax, "EMPTY-DOC", "end of document in prolog")
            else
              fail (st, SgmlPos.Dtd, "NO-DOCTYPE", "missing DOCTYPE declaration (IMPLYDEF DOCTYPE NO)")

      (* Attach parsed LPDs onto governing DTD and initialize active link engine. *)
      val lts = List.rev (!ltypesRev)
      val () =
        if not (null lts) then
          #linkState st := F.initLinks (lts, SgmlConfig.activeLinktypesOf (#cfg st))
        else ()
      val () =
        case (!(#governing st), lts) of
          (SOME gov, _ :: _) =>
            let
              val ltMap = List.foldl (fn (lt : M.linktype_decl, m) =>
                StringMap.insert (m, #name lt, lt)) (#linktypes (#dtd gov)) lts
              val d0 = #dtd gov
              val d1 : M.dtd_data = {
                doctypeName = #doctypeName d0, elements = #elements d0,
                models = #models d0, dataTags = #dataTags d0, rankStems = #rankStems d0,
                attlists = #attlists d0, allAttlist = #allAttlist d0,
                implicitAttlist = #implicitAttlist d0,
                generalEntities = #generalEntities d0,
                parameterEntities = #parameterEntities d0,
                defaultEntity = #defaultEntity d0, notations = #notations d0,
                shortrefMaps = #shortrefMaps d0, useMaps = #useMaps d0,
                linktypes = ltMap, capacityTotals = #capacityTotals d0
              }
            in
              #governing st := SOME {
                doctypeName = #doctypeName gov, isGoverning = true, dtd = d1,
                stack = #stack gov, lastOpenedGi = #lastOpenedGi gov,
                rankState = #rankState gov, currentAttrs = #currentAttrs gov,
                seenIds = #seenIds gov, pendingIdRefs = #pendingIdRefs gov,
                sawRoot = #sawRoot gov, doneRoot = #doneRoot gov
              }
            end
        | _ => ()
      val () = #prologDone st := true
    in
      ()
    end

  (* ---- Attribute normalization, defaulting, and validation ---- *)

  fun collapseSpaces (s : string) : string =
    let
      val n = String.size s
      fun isClean (i, prevSp) =
        if i >= n then true
        else
          let val c = String.sub (s, i)
          in
            if c = #"\t" orelse c = #"\r" orelse c = #"\n" then false
            else if c = #" " then
              if i = 0 orelse i = n - 1 orelse prevSp then false
              else isClean (i + 1, true)
            else isClean (i + 1, false)
          end
    in
      if n = 0 orelse isClean (0, false) then s
      else
        let
          val buf = CharBuf.new n
          fun loop (i, inSp, started) =
            if i >= n then CharBuf.toString buf
            else
              let val c = String.sub (s, i)
              in
                if c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n" then
                  loop (i + 1, true, started)
                else
                  (if inSp andalso started then CharBuf.pushChar (buf, #" ") else ();
                   CharBuf.pushChar (buf, c);
                   loop (i + 1, false, true))
              end
        in loop (0, false, false)
        end
    end

  fun normalizeCDataAttr (s : string) : string =
    let
      val n = String.size s
      fun isClean i =
        if i >= n then true
        else
          let val c = String.sub (s, i)
          in
            if c = #"\r" orelse c = #"\n" orelse c = #"\t" then false
            else isClean (i + 1)
          end
    in
      if isClean 0 then s
      else
        let
          val buf = CharBuf.new n
          fun loop i =
            if i >= n then CharBuf.toString buf
            else
              let val c = String.sub (s, i)
              in
                if c = #"\r" orelse c = #"\n" orelse c = #"\t" then CharBuf.pushChar (buf, #" ")
                else CharBuf.pushChar (buf, c);
                loop (i + 1)
              end
        in loop 0
        end
    end

  fun validateAttrToken (st : reader_state, inst : dtd_instance, atype : M.attr_type, rawVal : string) : string =
    let
      val syn = !(#syn st)
      val dtd = #dtd inst
      fun normTok () = L.foldGeneral (syn, collapseSpaces rawVal)
      fun checkAll (pred, code, desc) =
        let
          val v = normTok ()
          val toks = String.tokens (fn c => c = #" ") v
        in
          if null toks orelse not (List.all pred toks) then
            fail (st, SgmlPos.Validity, code, "invalid " ^ desc ^ " attribute value '" ^ rawVal ^ "'")
          else v
        end
      fun isSingleName s =
        String.size s > 0 andalso
        let val (cp0, _) = Utf8.next (s, 0)
        in L.isNameStart (syn, cp0) andalso
           (case L.scanName (syn, s, 0) of SOME (_, j) => j = String.size s | NONE => false)
        end
      fun isSingleNmtoken s =
        String.size s > 0 andalso
        (case L.scanNmToken (syn, s, 0) of SOME (_, j) => j = String.size s | NONE => false)
      fun isNumber s = String.size s > 0 andalso CharVector.all Ascii.isDigit s
      fun isNutoken s =
        String.size s > 0 andalso Ascii.isDigit (String.sub (s, 0)) andalso isSingleNmtoken s
    in
      case atype of
        M.CData => rawVal
      | M.DataNotation _ => rawVal
      | M.Id =>
          let
            val v = normTok ()
            val () = if not (isSingleName v) then fail (st, SgmlPos.Validity, "ATTR-ID", "invalid ID '" ^ v ^ "'") else ()
            val () =
              if StringSet.member (!(#seenIds inst), v) then
                fail (st, SgmlPos.Validity, "DUP-ID", "duplicate ID '" ^ v ^ "'")
              else #seenIds inst := StringSet.add (!(#seenIds inst), v)
          in v
          end
      | M.IdRef =>
          let
            val v = normTok ()
            val () = if not (isSingleName v) then fail (st, SgmlPos.Validity, "ATTR-IDREF", "invalid IDREF '" ^ v ^ "'") else ()
            val () = #pendingIdRefs inst := (v, currentPos st) :: !(#pendingIdRefs inst)
          in v
          end
      | M.IdRefs =>
          let
            val v = checkAll (isSingleName, "ATTR-IDREFS", "IDREFS")
            val toks = String.tokens (fn c => c = #" ") v
            val () = List.app (fn t => #pendingIdRefs inst := (t, currentPos st) :: !(#pendingIdRefs inst)) toks
          in v
          end
      | M.Name =>
          let val v = normTok ()
          in if isSingleName v then v else fail (st, SgmlPos.Validity, "ATTR-NAME", "invalid NAME '" ^ v ^ "'")
          end
      | M.Names => checkAll (isSingleName, "ATTR-NAMES", "NAMES")
      | M.Nmtoken =>
          let val v = normTok ()
          in if isSingleNmtoken v then v else fail (st, SgmlPos.Validity, "ATTR-NMTOKEN", "invalid NMTOKEN '" ^ v ^ "'")
          end
      | M.Nmtokens => checkAll (isSingleNmtoken, "ATTR-NMTOKENS", "NMTOKENS")
      | M.Number =>
          let val v = normTok ()
          in if isNumber v then v else fail (st, SgmlPos.Validity, "ATTR-NUMBER", "invalid NUMBER '" ^ v ^ "'")
          end
      | M.Numbers => checkAll (isNumber, "ATTR-NUMBERS", "NUMBERS")
      | M.Nutoken =>
          let val v = normTok ()
          in if isNutoken v then v else fail (st, SgmlPos.Validity, "ATTR-NUTOKEN", "invalid NUTOKEN '" ^ v ^ "'")
          end
      | M.Nutokens => checkAll (isNutoken, "ATTR-NUTOKENS", "NUTOKENS")
      | M.Entity =>
          let
            val v = L.foldEntity (syn, collapseSpaces rawVal)
          in
            if StringMap.member (#generalEntities dtd, v) then v
            else fail (st, SgmlPos.Validity, "ATTR-ENTITY", "undeclared ENTITY attribute value '" ^ v ^ "'")
          end
      | M.Entities =>
          let
            val v = collapseSpaces rawVal
            val toks = List.map (fn t => L.foldEntity (syn, t)) (String.tokens (fn c => c = #" ") v)
          in
            if null toks orelse not (List.all (fn t => StringMap.member (#generalEntities dtd, t)) toks) then
              fail (st, SgmlPos.Validity, "ATTR-ENTITIES", "invalid ENTITIES attribute value '" ^ rawVal ^ "'")
            else String.concatWith " " toks
          end
      | M.NotationAttr allowed =>
          let val v = normTok ()
          in
            if List.exists (fn a => a = v) allowed then v
            else fail (st, SgmlPos.Validity, "ATTR-NOTATION", "invalid NOTATION value '" ^ v ^ "'")
          end
      | M.NameTokenGroup allowed =>
          let val v = normTok ()
          in
            if List.exists (fn a => a = v) allowed then v
            else fail (st, SgmlPos.Validity, "ATTR-ENUM", "value '" ^ v ^ "' not in declared token group")
          end
    end

  (* Expand general entity references inside DTD attribute defaults (`Default`/`Fixed`)
     with full cycle, depth, expansion-count, expanded-bytes, and token-size guards. *)
  fun expandAttrDefault (st : reader_state, inst : dtd_instance, rawVal : string) : string =
    let
      val syn = !(#syn st)
      val ero = #ero syn
    in
      if not (String.isSubstring ero rawVal) then rawVal
      else
        let
          val feat = SgmlDecl.featuresOf (!(#decl st))
          val lims = SgmlConfig.limitsOf (#cfg st)
          val dtd = #dtd inst
          val eroLen = String.size ero
          val refc = #refc syn
          val refcLen = String.size refc
          val buf = CharBuf.new (String.size rawVal)
          fun run (src : string, active : string list) : unit =
            let
              val n = String.size src
              fun loop i =
                if i >= n then ()
                else if L.matchAt (src, i, ero) then
                  (case L.scanName (syn, src, i + eroLen) of
                     SOME (rawEnt, j) =>
                       let
                         val hasRefc = L.matchAt (src, j, refc)
                         val j' = if hasRefc then j + refcLen else j
                         val ename = L.foldEntity (syn, rawEnt)
                         val edOpt =
                           case StringMap.find (#generalEntities dtd, ename) of
                             SOME e => SOME e
                           | NONE => #defaultEntity dtd
                       in
                         case edOpt of
                           SOME {value = M.InternalEntity {kind = M.CDataEntity, text}, ...} =>
                             (checkEntRefAllowed (st, false);
                              chargeExpansion (st, String.size text);
                              CharBuf.pushString (buf, text);
                              checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN",
                                        "default attribute exceeds maxTokenBytes");
                              loop j')
                         | SOME {value = M.InternalEntity {kind = M.SDataEntity, text}, ...} =>
                             (checkEntRefAllowed (st, false);
                              chargeExpansion (st, String.size text);
                              CharBuf.pushString (buf, text);
                              checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN",
                                        "default attribute exceeds maxTokenBytes");
                              loop j')
                         | SOME {value = M.InternalEntity {text, ...}, ...} =>
                             (checkEntRefAllowed (st, false);
                              if List.exists (fn nm => nm = ename) active then
                                fail (st, SgmlPos.Entity, "ENTITY-CYCLE",
                                      "recursive entity reference &" ^ ename ^ "; in attribute default")
                              else ();
                              checkLim (st, #maxEntityDepth lims, length active + 1,
                                        "MAX-ENTITY-DEPTH", "entity nesting depth exceeded in attribute default");
                              chargeExpansion (st, String.size text);
                              run (text, ename :: active);
                              loop j')
                         | SOME {value = M.ExternalEntity _, ...} =>
                             fail (st, SgmlPos.Entity, "EXT-ENT-IN-ATTR",
                                   "external entity &" ^ rawEnt ^ "; not allowed in attribute default")
                         | NONE =>
                             if #entity (#implydef feat) orelse not hasRefc then
                               (CharBuf.pushString (buf, ero);
                                CharBuf.pushString (buf, rawEnt);
                                if hasRefc then CharBuf.pushString (buf, refc) else ();
                                checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN",
                                          "default attribute exceeds maxTokenBytes");
                                loop j')
                             else
                               fail (st, SgmlPos.Entity, "UNDEF-ENT",
                                     "undeclared entity &" ^ rawEnt ^ "; in attribute default")
                       end
                   | NONE =>
                       (CharBuf.pushString (buf, ero);
                        checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN",
                                  "default attribute exceeds maxTokenBytes");
                        loop (i + eroLen)))
                else
                  (CharBuf.pushChar (buf, String.sub (src, i));
                   checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN",
                             "default attribute exceeds maxTokenBytes");
                   loop (i + 1))
            in
              loop 0
            end
        in
          run (rawVal, []);
          CharBuf.toString buf
        end
    end

  fun resolveAttributes (st : reader_state, inst : dtd_instance, gi : string,
                         rawSpecs : (string option * string) list)
      : attr_value list * bool * string option =
    let
      val syn = !(#syn st)
      val dtd = #dtd inst
      val feat = SgmlDecl.featuresOf (!(#decl st))
      val adecls =
        let
          val base =
            case StringMap.find (#attlists dtd, gi) of
              SOME xs => xs
            | NONE => #implicitAttlist dtd
        in SgmlDtdParse.mergeAttlists (base, #allAttlist dtd)
        end

      (* Match omitted-name attributes (e.g. `<td nowrap>`) against declared enumerations. *)
      fun resolveOneSpec (nameOpt, rawVal) : string * string =
        case nameOpt of
          SOME nm => (L.foldGeneral (syn, nm), rawVal)
        | NONE =>
            if not (#attrOmitName (#shorttag feat)) then
              fail (st, SgmlPos.Syntax, "OMITNAME-OFF", "omitted attribute name not enabled")
            else
              let
                val tok = L.foldGeneral (syn, rawVal)
                fun matches (ad : M.attr_decl) =
                  case #attrType ad of
                    M.NameTokenGroup vs => List.exists (fn v => v = tok) vs
                  | M.NotationAttr vs => List.exists (fn v => v = tok) vs
                  | _ => false
              in
                case List.find matches adecls of
                  SOME ad => (#name ad, tok)
                | NONE =>
                    if #attlist (#implydef feat) then (tok, tok)
                    else fail (st, SgmlPos.Validity, "UNDECL-ATTR-TOK",
                               "cannot resolve minimized attribute value '" ^ rawVal ^ "' on " ^ gi)
              end

      val specPairs = List.map resolveOneSpec rawSpecs
      (* Check duplicates *)
      val specMap =
        List.foldl (fn ((k, v), mp) =>
          if StringMap.member (mp, k) then
            fail (st, SgmlPos.Validity, "DUP-ATTR", "duplicate attribute '" ^ k ^ "' on " ^ gi)
          else StringMap.insert (mp, k, v)) StringMap.empty specPairs

      val conrefRef = ref false
      val idValRef = ref (NONE : string option)
      val curKey = fn an => gi ^ "\000" ^ an

      fun buildDeclAttr (ad : M.attr_decl) : attr_value option =
        let
          val an = #name ad
          val at = #attrType ad
        in
          case StringMap.find (specMap, an) of
            SOME rawV =>
              let
                val v = validateAttrToken (st, inst, at, rawV)
                val () =
                  case #default ad of
                    M.Fixed fv =>
                      let
                        val expFv = expandAttrDefault (st, inst, fv)
                        val normFv =
                          case at of
                            M.CData => normalizeCDataAttr expFv
                          | M.DataNotation _ => normalizeCDataAttr expFv
                          | _ => L.foldGeneral (syn, collapseSpaces expFv)
                      in
                        if v <> normFv then
                          fail (st, SgmlPos.Validity, "FIXED-MISMATCH",
                                "attribute '" ^ an ^ "' has #FIXED value '" ^ fv ^ "', got '" ^ v ^ "'")
                        else ()
                      end
                  | M.Current =>
                      #currentAttrs inst := StringMap.insert (!(#currentAttrs inst), curKey an, v)
                  | M.ConRef => conrefRef := true
                  | _ => ()
                val () = if at = M.Id then idValRef := SOME v else ()
              in
                SOME {name = an, value = v, attrType = at, specified = true}
              end
          | NONE =>
              (case #default ad of
                 M.Required =>
                   fail (st, SgmlPos.Validity, "MISSING-REQUIRED",
                         "missing #REQUIRED attribute '" ^ an ^ "' on " ^ gi)
               | M.Implied => NONE
               | M.ConRef => NONE
               | M.Current =>
                   (case StringMap.find (!(#currentAttrs inst), curKey an) of
                      SOME prev => SOME {name = an, value = prev, attrType = at, specified = false}
                    | NONE =>
                        fail (st, SgmlPos.Validity, "MISSING-CURRENT",
                              "missing initial #CURRENT attribute '" ^ an ^ "' on " ^ gi))
               | M.Default dv =>
                   let
                     val expDv = expandAttrDefault (st, inst, dv)
                     val nv =
                       case at of
                         M.CData => normalizeCDataAttr expDv
                       | M.DataNotation _ => normalizeCDataAttr expDv
                       | _ => L.foldGeneral (syn, collapseSpaces expDv)
                     val () = chargeExpandedBytesOnly (st, String.size nv)
                   in SOME {name = an, value = nv, attrType = at, specified = false}
                   end
               | M.Fixed fv =>
                   let
                     val expFv = expandAttrDefault (st, inst, fv)
                     val nv =
                       case at of
                         M.CData => normalizeCDataAttr expFv
                       | M.DataNotation _ => normalizeCDataAttr expFv
                       | _ => L.foldGeneral (syn, collapseSpaces expFv)
                     val () = chargeExpandedBytesOnly (st, String.size nv)
                   in SOME {name = an, value = nv, attrType = at, specified = false}
                   end)
        end

      val declaredAttrs = List.mapPartial buildDeclAttr adecls
      (* Check any undeclared specified attributes *)
      val extraAttrs =
        List.mapPartial (fn (k, rawV) =>
          if List.exists (fn (ad : M.attr_decl) => #name ad = k) adecls then NONE
          else if #attlist (#implydef feat) orelse #validity feat = SgmlDecl.ValidityNoAssert then
            SOME {name = k, value = rawV, attrType = M.CData, specified = true}
          else
            fail (st, SgmlPos.Validity, "UNDECL-ATTR",
                  "undeclared attribute '" ^ k ^ "' on element " ^ gi)) specPairs
    in
      (declaredAttrs @ extraAttrs, !conrefRef, !idValRef)
    end

  (* ---- Clause 7.6.1 RS/RE flushing helpers ---- *)

  fun flushPendingRe (st : reader_state, inst : dtd_instance) : unit =
    case !(#stack inst) of
      [] => ()
    | f :: _ =>
        if !(#pendingRe f) then
          (#pendingRe f := false;
           if #isGoverning inst then
             emit (st, Characters {text = "\n", ignorable = false})
           else ())
        else ()

  fun isElementOnlyFrame (f : elem_frame) : bool =
    case #decl f of
      SOME {content = M.ModelSpec {model, ...}, ...} =>
        let
          fun hasPc p =
            case p of
              M.PcDataCp => true
            | M.SeqCp ps => List.exists hasPc ps
            | M.ChoiceCp ps => List.exists hasPc ps
            | M.AndCp ps => List.exists hasPc ps
            | M.OptCp q => hasPc q
            | M.StarCp q => hasPc q
            | M.PlusCp q => hasPc q
            | _ => false
        in not (hasPc model)
        end
    | SOME {content = M.EmptySpec, ...} => true
    | _ => false

  (* ---- Element Open / Close + OMITTAG Inference ---- *)

  fun canOmitStart (dtd : M.dtd_data, gi : string) : bool =
    case StringMap.find (#elements dtd, gi) of
      SOME {startMin = M.OmissibleTag, ...} =>
        let
          val adecls = Option.getOpt (StringMap.find (#attlists dtd, gi), [])
          val hasReq = List.exists (fn (ad : M.attr_decl) => #default ad = M.Required) adecls
        in not hasReq
        end
    | _ => false

  fun canOmitEnd (f : elem_frame) : bool =
    case #decl f of
      SOME {endMin = M.OmissibleTag, ...} => true
    | _ => false

  fun frameIsAccepting (f : elem_frame) : bool =
    if #conrefUsed f then not (!(#hadAnyContent f))
    else
      case (#model f, !(#modelState f)) of
        (SOME cm, SOME ms) => M.isAccepting (cm, ms)
      | _ => true

  fun closeTopElement (st : reader_state, inst : dtd_instance, omitted : bool) : unit =
    case !(#stack inst) of
      [] => fail (st, SgmlPos.Validity, "EXTRA-ENDTAG", "unexpected end-tag with no open element")
    | f :: rest =>
        let
          (* Clause 7.6.1: pending RE right before end-tag is ignored (discarded)! *)
          val () = #pendingRe f := false
          val () =
            if not (frameIsAccepting f) andalso
               #validity (SgmlDecl.featuresOf (!(#decl st))) = SgmlDecl.ValidityType then
              fail (st, SgmlPos.Validity, "INCOMPLETE-CONTENT",
                    "content model of element " ^ #gi f ^ " incomplete at end-tag")
            else ()
          val () = #stack inst := rest
          val () =
            if null rest then #doneRoot inst := true else ()
          val concurTag = if #isGoverning inst then NONE else SOME (#doctypeName inst)
        in
          emit (st, EndElement {gi = #gi f, concurDoctype = concurTag, omitted = omitted})
        end

  (* Find a deterministic omitted start-tag path from current frame to accept `targetTok`
     per ISO 8879 Clause 7.3.1 (unique contextually-required element).
     Cycle-guarded by `visited`. *)
  fun findOmittedStartChain (st : reader_state, inst : dtd_instance, targetTok : string,
                             f : elem_frame, visited : string list) : string list option =
    if not (#omittag (SgmlDecl.featuresOf (!(#decl st)))) then NONE
    else
      case (#model f, !(#modelState f)) of
        (SOME cm, SOME ms) =>
          (case M.uniqueRequiredToken (cm, ms) of
             SOME cand =>
               if List.exists (fn v => v = cand) visited orelse
                  StringSet.member (#exclusions f, cand) orelse
                  not (canOmitStart (#dtd inst, cand)) then NONE
               else
                 (* Check if opening `cand` accepts `targetTok` directly or transitively! *)
                 (case StringMap.find (#elements (#dtd inst), cand) of
                    SOME ed =>
                      (case #content ed of
                         M.AnySpec => SOME [cand]
                       | M.CDataSpec => if targetTok = M.pcdataTok then SOME [cand] else NONE
                       | M.RCDataSpec => if targetTok = M.pcdataTok then SOME [cand] else NONE
                       | M.EmptySpec => NONE
                       | M.ModelSpec {exclusions, inclusions, ...} =>
                           let
                             val excl = StringSet.union (#exclusions f, StringSet.fromList exclusions)
                             val incl = StringSet.union (#inclusions f, StringSet.fromList inclusions)
                           in
                             if StringSet.member (excl, targetTok) then NONE
                             else
                               case StringMap.find (#models (#dtd inst), cand) of
                                 SOME ccm =>
                                   let val cms = M.initState ccm
                                   in
                                     if isSome (M.stepModel (ccm, cms, targetTok)) orelse
                                        (targetTok <> M.pcdataTok andalso StringSet.member (incl, targetTok)) then
                                       SOME [cand]
                                     else
                                       let
                                         val fakeFrame : elem_frame = {
                                           gi = cand, decl = SOME ed, model = SOME ccm,
                                           modelState = ref (SOME cms),
                                           inclusions = incl, exclusions = excl,
                                           netEnabled = false, conrefUsed = false,
                                           afterStartTag = ref true, pendingRe = ref false,
                                           lineHasData = ref false, lineHasMarkup = ref false,
                                           hadAnyContent = ref false,
                                           useMap = ref NONE, savedUseMap = ref NONE
                                         }
                                       in
                                         Option.map (fn tail => cand :: tail)
                                           (findOmittedStartChain (st, inst, targetTok, fakeFrame, cand :: visited))
                                       end
                                   end
                               | NONE => NONE
                           end)
                  | NONE => NONE)
           | NONE => NONE)
      | _ => NONE

  fun openElement (st : reader_state, inst : dtd_instance, rawGi : string,
                   rawAttrs : (string option * string) list,
                   omitted : bool, netEnabled : bool, immedEmpty : bool) : unit =
    let
      val dtd = #dtd inst
      val feat = SgmlDecl.featuresOf (!(#decl st))
      val lims = SgmlConfig.limitsOf (#cfg st)
      val gi0 = if #rank feat then F.resolveRankGi (dtd, !(#rankState inst), rawGi) else rawGi
      val () = #rankState inst := F.recordRank (dtd, !(#rankState inst), gi0)
      val () = #lastOpenedGi inst := SOME gi0

      (* Check if root element itself was omitted (e.g. HTML 4.01 starting with `<TITLE>` or `<P>`)! *)
      val () =
        if null (!(#stack inst)) andalso not (!(#sawRoot inst)) then
          case #doctypeName dtd of
            SOME rootGi =>
              if gi0 <> rootGi andalso #omittag feat andalso canOmitStart (dtd, rootGi) then
                openElement (st, inst, rootGi, [], true, false, false)
              else ()
          | NONE => ()
        else ()

      (* Validate against parent content model, performing OMITTAG start/end inference if needed! *)
      fun fitIntoParent () : bool (* isIncluded *) =
        case !(#stack inst) of
          [] =>
            if !(#doneRoot inst) then
              fail (st, SgmlPos.Validity, "EXTRA-ROOT", "unexpected element " ^ gi0 ^ " after root element")
            else
              (case #doctypeName dtd of
                 SOME rootGi =>
                   if gi0 <> rootGi andalso #validity feat = SgmlDecl.ValidityType
                      andalso #element (#implydef feat) = SgmlDecl.ImplyElemNo then
                     fail (st, SgmlPos.Validity, "ROOT-MISMATCH",
                           "root element " ^ gi0 ^ " does not match DOCTYPE " ^ rootGi)
                   else false
               | NONE => false)
        | pf :: _ =>
            let
              val () =
                if #conrefUsed pf then
                  fail (st, SgmlPos.Validity, "CONREF-NONEMPTY",
                        "element " ^ #gi pf ^ " has #CONREF attribute and must be empty")
                else ()
            in
              if StringSet.member (#exclusions pf, gi0) then
                (* Excluded here -- maybe parent can be closed via OMITTAG! *)
                if #omittag feat andalso canOmitEnd pf andalso frameIsAccepting pf then
                  (closeTopElement (st, inst, true); fitIntoParent ())
                else
                  fail (st, SgmlPos.Validity, "EXCLUDED-ELEM",
                        "element " ^ gi0 ^ " is excluded inside " ^ #gi pf)
              else
                case (#model pf, !(#modelState pf)) of
                  (SOME cm, SOME ms) =>
                    (case M.stepModel (cm, ms, gi0) of
                       SOME ms' =>
                         (flushPendingRe (st, inst);
                          #afterStartTag pf := false;
                          #lineHasData pf := true;
                          #hadAnyContent pf := true;
                          #modelState pf := SOME ms';
                          false)
                     | NONE =>
                         if StringSet.member (#inclusions pf, gi0) then
                           (* Inclusion: allowed without advancing parent content model;
                              counts as non-data markup for Clause 7.6.1 RS/RE! *)
                           (#lineHasMarkup pf := true; true)
                         else
                           (case findOmittedStartChain (st, inst, gi0, pf, [#gi pf]) of
                              SOME chain =>
                                (List.app (fn oGi => openElement (st, inst, oGi, [], true, false, false)) chain;
                                 fitIntoParent ())
                            | NONE =>
                                if #omittag feat andalso canOmitEnd pf andalso frameIsAccepting pf then
                                  (closeTopElement (st, inst, true); fitIntoParent ())
                                else if #validity feat = SgmlDecl.ValidityNoAssert then
                                  (flushPendingRe (st, inst); #afterStartTag pf := false; #hadAnyContent pf := true; false)
                                else
                                  fail (st, SgmlPos.Validity, "CONTENT-MODEL",
                                        "element " ^ gi0 ^ " not allowed in content of " ^ #gi pf)))
                | _ =>
                    (* ANY or IMPLYDEF *)
                    (case #decl pf of
                       SOME {content = M.EmptySpec, ...} =>
                         fail (st, SgmlPos.Validity, "EMPTY-NONEMPTY",
                               "element " ^ #gi pf ^ " is declared EMPTY")
                     | _ =>
                         (flushPendingRe (st, inst);
                          #afterStartTag pf := false;
                          #lineHasData pf := true;
                          #hadAnyContent pf := true;
                          false))
            end

      val isIncluded = fitIntoParent ()
      val () = checkLim (st, #maxElementDepth lims, length (!(#stack inst)) + 1,
                         "MAX-ELEM-DEPTH", "element nesting depth exceeded")
      val () = checkLim (st, #maxAttributes lims, length rawAttrs,
                         "MAX-ATTRS", "attribute count exceeded")

      val edeclOpt = StringMap.find (#elements dtd, gi0)
      val () =
        case edeclOpt of
          SOME _ => ()
        | NONE =>
            if #element (#implydef feat) <> SgmlDecl.ImplyElemNo orelse
               #validity feat = SgmlDecl.ValidityNoAssert then ()
            else
              fail (st, SgmlPos.Validity, "UNDECL-ELEM", "undeclared element " ^ gi0)

      val (attrs, conrefUsed, idValOpt) = resolveAttributes (st, inst, gi0, rawAttrs)
      val () = checkLim (st, #maxAttributes lims, length attrs,
                         "MAX-ATTRS", "attribute count exceeded")

      (* Apply active LINK LPDs *)
      val (linkAttrPairs, _ (* explicitResOpt *), nextLinkState) =
        if #isGoverning inst andalso not (null (!(#linkState st))) then
          F.applyLinkOnStart (!(#linkState st), gi0, idValOpt)
        else ([], NONE, !(#linkState st))
      val () = #linkState st := nextLinkState
      val linkAttrsFormatted =
        List.map (fn (ltName, kvs) =>
          (ltName, List.map (fn (k, v) =>
            {name = k, value = v, attrType = M.CData, specified = true}) kvs)) linkAttrPairs

      val isDeclaredEmpty =
        case edeclOpt of
          SOME {content = M.EmptySpec, ...} => true
        | _ => false
      val isEmptyNow = immedEmpty orelse (isDeclaredEmpty andalso not (#emptynrm feat)) orelse conrefUsed

      val () = #sawRoot inst := true
      val concurTag = if #isGoverning inst then NONE else SOME (#doctypeName inst)
      val () = emit (st, StartElement {
        gi = gi0,
        concurDoctype = concurTag,
        attributes = attrs,
        linkAttributes = linkAttrsFormatted,
        omitted = omitted,
        included = isIncluded,
        empty = isEmptyNow
      })
    in
      if isEmptyNow then
        let
          val () =
            if immedEmpty andalso not isDeclaredEmpty andalso not conrefUsed
               andalso #validity feat = SgmlDecl.ValidityType then
              (case StringMap.find (#models dtd, gi0) of
                 SOME cm =>
                   if M.isAccepting (cm, M.initState cm) then ()
                   else fail (st, SgmlPos.Validity, "INCOMPLETE-CONTENT",
                              "empty element <" ^ gi0 ^ "/> does not satisfy required content model")
               | NONE => ())
            else ()
        in
          emit (st, EndElement {gi = gi0, concurDoctype = concurTag, omitted = isDeclaredEmpty andalso not immedEmpty});
          if null (!(#stack inst)) then #doneRoot inst := true else ()
        end
      else
        let
          val (parIncl, parExcl, parMap) =
            case !(#stack inst) of
              [] => (StringSet.empty, StringSet.empty, NONE)
            | pf :: _ => (#inclusions pf, #exclusions pf, !(#useMap pf))
          val (ownIncl, ownExcl) =
            case edeclOpt of
              SOME {content = M.ModelSpec {inclusions, exclusions, ...}, ...} =>
                (StringSet.fromList inclusions, StringSet.fromList exclusions)
            | _ => (StringSet.empty, StringSet.empty)
          val modelOpt = StringMap.find (#models dtd, gi0)
          val initMs = Option.map M.initState modelOpt
          val boundMap =
            case StringMap.find (#useMaps dtd, gi0) of
              SOME "#EMPTY" => NONE
            | SOME m => SOME m
            | NONE => parMap
          val frame : elem_frame = {
            gi = gi0,
            decl = edeclOpt,
            model = modelOpt,
            modelState = ref initMs,
            inclusions = StringSet.union (parIncl, ownIncl),
            exclusions = StringSet.union (parExcl, ownExcl),
            netEnabled = netEnabled,
            conrefUsed = conrefUsed,
            afterStartTag = ref true,
            pendingRe = ref false,
            lineHasData = ref false,
            lineHasMarkup = ref false,
            hadAnyContent = ref false,
            useMap = ref boundMap,
            savedUseMap = ref parMap
          }
        in
          #stack inst := frame :: !(#stack inst)
        end
    end

  fun closeNamedElement (st : reader_state, inst : dtd_instance, rawGi : string) : unit =
    let
      val feat = SgmlDecl.featuresOf (!(#decl st))
      val gi =
        if #rank feat then
          (* Match rank stem against nearest open element with that stem! *)
          (case List.find (fn f =>
             #gi f = rawGi orelse
             (case #decl f of SOME {rankStem = SOME rs, ...} => rs = rawGi | _ => false)) (!(#stack inst)) of
             SOME f => #gi f
           | NONE => rawGi)
        else rawGi
      fun unwind () =
        case !(#stack inst) of
          [] => fail (st, SgmlPos.Validity, "UNMATCHED-ENDTAG", "end-tag </" ^ gi ^ "> has no matching open element")
        | f :: _ =>
            if #gi f = gi then
              closeTopElement (st, inst, false)
            else if #omittag feat andalso canOmitEnd f andalso frameIsAccepting f then
              (closeTopElement (st, inst, true); unwind ())
            else
              fail (st, SgmlPos.Validity, "MISMATCH-ENDTAG",
                    "expected end-tag </" ^ #gi f ^ ">, got </" ^ gi ^ ">")
    in
      unwind ()
    end

  (* Emit a chunk of character data into the governing DTD (validating `#PCDATA`
     and triggering `OMITTAG` inference when non-whitespace appears in
     element-only content, plus `DATATAG` template splitting when active!). *)
  fun handleDataText (st : reader_state, inst : dtd_instance, text : string, fromCharRef : bool) : unit =
    if String.size text = 0 then ()
    else
      let
        val feat = SgmlDecl.featuresOf (!(#decl st))
        val isAllSpace = CharVector.all (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") text

        fun acceptPcData () =
          case !(#stack inst) of
            [] =>
              if isAllSpace then ()
              else if #omittag feat then
                (case #doctypeName (#dtd inst) of
                   SOME rootGi =>
                     if canOmitStart (#dtd inst, rootGi) then
                       (openElement (st, inst, rootGi, [], true, false, false); acceptPcData ())
                     else fail (st, SgmlPos.Validity, "TEXT-OUTSIDE-ROOT", "character data outside root element")
                 | NONE => fail (st, SgmlPos.Validity, "TEXT-OUTSIDE-ROOT", "character data outside root element"))
              else fail (st, SgmlPos.Validity, "TEXT-OUTSIDE-ROOT", "character data outside root element")
          | f :: rest =>
              let
                val isElemOnly = isElementOnlyFrame f
              in
                if isElemOnly andalso isAllSpace andalso not fromCharRef then
                  (* Ignorable whitespace in element-only content: do not emit as PCDATA *)
                  ()
                else
                  let
                    val accepted =
                      case (#model f, !(#modelState f)) of
                        (SOME cm, SOME ms) =>
                          (case M.stepModel (cm, ms, M.pcdataTok) of
                             SOME ms' => (#modelState f := SOME ms'; true)
                           | NONE => false)
                      | _ =>
                          (case #decl f of
                             SOME {content = M.EmptySpec, ...} => false
                           | _ => true)
                  in
                    if accepted then
                      (flushPendingRe (st, inst);
                       #afterStartTag f := false;
                       #lineHasData f := true;
                       #hadAnyContent f := true;
                       (* Check DATATAG template match if feature is enabled! *)
                       case (if #datatag feat then rest else []) of
                         pf :: _ =>
                           (case F.findDataTag (#dtd inst, #gi pf, #gi f, text, 0) of
                              SOME (midx, mlen, _) =>
                                let
                                  val beforeAndTag = String.substring (text, 0, midx + mlen)
                                  val after = String.extract (text, midx + mlen, NONE)
                                in
                                  emit (st, Characters {text = beforeAndTag, ignorable = false});
                                  closeTopElement (st, inst, true);
                                  if String.size after > 0 then handleDataText (st, inst, after, false) else ()
                                end
                            | NONE => emit (st, Characters {text = text, ignorable = false}))
                       | [] => emit (st, Characters {text = text, ignorable = false}))
                    else
                      (case findOmittedStartChain (st, inst, M.pcdataTok, f, [#gi f]) of
                         SOME chain =>
                           (List.app (fn oGi => openElement (st, inst, oGi, [], true, false, false)) chain;
                            acceptPcData ())
                       | NONE =>
                           if #omittag feat andalso canOmitEnd f andalso frameIsAccepting f then
                             (closeTopElement (st, inst, true); acceptPcData ())
                           else if #validity feat = SgmlDecl.ValidityNoAssert then
                             (flushPendingRe (st, inst); #afterStartTag f := false; #hadAnyContent f := true;
                              emit (st, Characters {text = text, ignorable = false}))
                           else
                             fail (st, SgmlPos.Validity, "NO-PCDATA",
                                   "character data not allowed in element " ^ #gi f))
                  end
              end
      in
        acceptPcData ();
        if #isGoverning inst then
          List.app (fn ci =>
            case !(#stack ci) of
              cf :: _ =>
                (case (#model cf, !(#modelState cf)) of
                   (SOME cm, SOME ms) =>
                     (case M.stepModel (cm, ms, M.pcdataTok) of
                        SOME ms' => #modelState cf := SOME ms'
                      | NONE => ())
                 | _ => ())
            | [] => ()) (!(#concurInstances st))
        else ()
      end

  (* Handle a physical record-end (`\r\n`, `\n`, or `\r`) per ISO 8879 Clause 7.6.1! *)
  fun handleRecordEnd (st : reader_state, inst : dtd_instance) : unit =
    let
      val feat = SgmlDecl.featuresOf (!(#decl st))
    in
      if #keepRsRe feat then
        handleDataText (st, inst, "\n", true)
      else
        case !(#stack inst) of
          [] => ()
        | f :: _ =>
            if isElementOnlyFrame f then
              (#lineHasData f := false; #lineHasMarkup f := false)
            else if !(#afterStartTag f) then
              (* Clause 7.6.1: first RE immediately after start-tag is IGNORED *)
              (#afterStartTag f := false; #lineHasData f := false; #lineHasMarkup f := false)
            else if !(#lineHasMarkup f) andalso not (!(#lineHasData f)) then
              (* Markup-only record: ignore RE (preserving any prior pendingRe!) *)
              #lineHasMarkup f := false
            else
              (if !(#pendingRe f) then
                 emit (st, Characters {text = "\n", ignorable = false})
               else ();
               #pendingRe f := true;
               #lineHasData f := false;
               #lineHasMarkup f := false)
    end

  (* ---- Attribute value & Start-tag / End-tag Parsing ---- *)

  fun readAttrValue (st : reader_state, inst : dtd_instance) : string =
    let
      val syn = !(#syn st)
      val feat = SgmlDecl.featuresOf (!(#decl st))
      val lims = SgmlConfig.limitsOf (#cfg st)
      val () = skipWs st
    in
      if matchHere (st, #lit syn) orelse matchHere (st, #lita syn) then
        let
          val q = if consumeMatch (st, #lit syn) then #lit syn else (ignore (consumeMatch (st, #lita syn)); #lita syn)
          val startDepth = length (!(#layers st))
          val buf = CharBuf.new 32
          fun checkTok () =
            checkLim (st, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN", "attribute literal exceeds maxTokenBytes")
          fun loop () =
            if isEof st then fail (st, SgmlPos.Lexical, "UNCLOSED-ATTR", "unterminated attribute value literal")
            else if length (!(#layers st)) = startDepth andalso consumeMatch (st, q) then
              CharBuf.toString buf
            else if matchHere (st, #cro syn) then
              (case peekSliceInfo (st, 64) of
                 SOME (s, i) =>
                   let
                     val (isHex, startDig) =
                       case #hcro syn of
                         SOME h => if L.matchAt (s, i, h) then (true, i + String.size h) else (false, i + String.size (#cro syn))
                       | NONE => (false, i + String.size (#cro syn))
                   in
                     case L.parseCharRef (syn, s, startDig, isHex) of
                       SOME (cp, j) =>
                         (advanceN (st, j - i);
                          if Utf8.isScalar cp then CharBuf.pushString (buf, Utf8.encode cp)
                          else fail (st, SgmlPos.Lexical, "BAD-CHARREF",
                                     "invalid character reference code " ^ Int.toString cp ^ " in attribute");
                          checkTok ();
                          loop ())
                     | NONE =>
                         (ignore (bumpChar st);
                          CharBuf.pushChar (buf, String.sub (s, i));
                          checkTok ();
                          loop ())
                   end
               | NONE => CharBuf.toString buf)
            else if consumeMatch (st, #ero syn) then
              (case readName st of
                 SOME rawEnt =>
                   let
                     val hasRefc = consumeMatch (st, #refc syn)
                     val ename = L.foldEntity (syn, rawEnt)
                     val dtd = #dtd inst
                     val edOpt =
                       case StringMap.find (#generalEntities dtd, ename) of
                         SOME e => SOME e
                       | NONE => #defaultEntity dtd
                   in
                     case edOpt of
                       SOME {value = M.InternalEntity {kind = M.CDataEntity, text}, ...} =>
                         (checkEntRefAllowed (st, false);
                          chargeExpansion (st, String.size text);
                          CharBuf.pushString (buf, text);
                          checkTok ();
                          loop ())
                     | SOME {value = M.InternalEntity {kind = M.SDataEntity, text}, ...} =>
                         (checkEntRefAllowed (st, false);
                          chargeExpansion (st, String.size text);
                          CharBuf.pushString (buf, text);
                          checkTok ();
                          loop ())
                     | SOME {value = M.InternalEntity {text, ...}, ...} =>
                         (checkEntRefAllowed (st, false);
                          pushEntity (st, ename, text, currentBaseUri st, false);
                          loop ())
                     | SOME {value = M.ExternalEntity _, ...} =>
                         fail (st, SgmlPos.Entity, "EXT-ENT-IN-ATTR",
                               "external entity &" ^ rawEnt ^ "; not allowed in attribute value")
                     | NONE =>
                         (* Undeclared entity inside attribute literal: in SGML, `&foo`
                            without matching entity in HTML attributes like URLs stays literal
                            if not followed by `;` or when IMPLYDEF ENTITY YES. *)
                         if #entity (#implydef feat) orelse not hasRefc then
                           (CharBuf.pushString (buf, #ero syn);
                            CharBuf.pushString (buf, rawEnt);
                            if hasRefc then CharBuf.pushString (buf, #refc syn) else ();
                            checkTok ();
                            loop ())
                         else
                           fail (st, SgmlPos.Entity, "UNDEF-ENT", "undeclared entity &" ^ rawEnt ^ "; in attribute")
                   end
               | NONE =>
                   (CharBuf.pushString (buf, #ero syn);
                    checkTok ();
                    loop ()))
            else if consumeMatch (st, "\r\n") orelse consumeMatch (st, "\n")
                    orelse consumeMatch (st, "\r") orelse consumeMatch (st, "\t") then
              (CharBuf.pushChar (buf, #" ");
               checkTok ();
               loop ())
            else
              case peekSliceInfo (st, 4) of
                SOME (s, i) =>
                  let
                    val (cp, w) = Utf8.next (s, i)
                    val () =
                      if SgmlInput.isNonSgmlChar (!(#decl st), cp) then
                        fail (st, SgmlPos.Lexical, "NON-SGML-CHAR",
                              "non-SGML character U+" ^ Int.fmt StringCvt.HEX cp ^ " in attribute value")
                      else ()
                  in
                    CharBuf.pushString (buf, String.substring (s, i, w));
                    advanceN (st, w);
                    checkTok ();
                    loop ()
                  end
              | NONE => fail (st, SgmlPos.Lexical, "UNCLOSED-ATTR", "unterminated attribute literal")
        in loop ()
        end
      else if #attrValue (#shorttag feat) then
        (* Unquoted attribute value token *)
        case readNmToken st of
          SOME tok => tok
        | NONE => fail (st, SgmlPos.Syntax, "ATTR-VAL", "expected attribute value")
      else
        fail (st, SgmlPos.Syntax, "UNQUOTED-ATTR", "unquoted attribute values require SHORTTAG ATTRIB VALUE YES")
    end

  (* Parse CONCUR document type qualification `<(d1|d2)gi>` if present right after `<` or `</`. *)
  fun parseConcurTargets (st : reader_state) : string list option =
    let val syn = !(#syn st)
    in
      if isSome (#concur (SgmlDecl.featuresOf (!(#decl st)))) andalso consumeMatch (st, #grpo syn) then
        let
          fun loop acc =
            (skipWs st;
             case readName st of
               SOME nm =>
                 let
                   val fnm = L.foldGeneral (syn, nm)
                   val () = skipWs st
                 in
                   if consumeMatch (st, #orDelim syn) orelse consumeMatch (st, #seq syn) then
                     loop (fnm :: acc)
                   else if consumeMatch (st, #grpc syn) then
                     SOME (List.rev (fnm :: acc))
                   else fail (st, SgmlPos.Concur, "CONCUR-QUAL", "expected '|' or ')' in CONCUR qualifier")
                 end
             | NONE => fail (st, SgmlPos.Concur, "CONCUR-QUAL", "expected DOCTYPE name in CONCUR qualifier"))
        in loop []
        end
      else NONE
    end

  fun selectInstances (st : reader_state, targetsOpt : string list option) : dtd_instance list =
    let
      val all =
        (case !(#governing st) of SOME g => [g] | NONE => []) @ (!(#concurInstances st))
    in
      case targetsOpt of
        NONE =>
          (case !(#governing st) of SOME g => [g] | NONE => [])
      | SOME tgts =>
          List.filter (fn inst => List.exists (fn t => t = #doctypeName inst) tgts) all
    end

  fun parseStartTag (st : reader_state) : unit =
    let
      val syn = !(#syn st)
      val feat = SgmlDecl.featuresOf (!(#decl st))
      val concurOpt = parseConcurTargets st
      val targetInsts = selectInstances (st, concurOpt)
      val gov = case targetInsts of g :: _ => g | [] => fail (st, SgmlPos.Syntax, "NO-DTD", "no active DTD")

      (* Empty start-tag `<>` (SHORTTAG STARTTAG EMPTY YES) *)
      val gi =
        if matchHere (st, #tagc syn) then
          if #startEmpty (#shorttag feat) then
            (case !(#lastOpenedGi gov) of
               SOME prev => prev
             | NONE => fail (st, SgmlPos.Syntax, "EMPTY-STAG", "empty start-tag <> with no prior element"))
          else fail (st, SgmlPos.Syntax, "EMPTY-STAG-OFF", "empty start-tag <> not enabled")
        else
          case readName st of
            SOME nm => L.foldGeneral (syn, nm)
          | NONE => fail (st, SgmlPos.Syntax, "STAG-NAME", "expected element name after start-tag open")

      val nestcStr = Option.getOpt (#nestc syn, "")
      val hasNestc = isSome (#nestc syn) andalso String.size nestcStr > 0

      fun readAttrs acc =
        (skipWs st;
         if consumeMatch (st, #tagc syn) then (List.rev acc, false, false)
         else if hasNestc andalso matchHere (st, nestcStr ^ #net syn) then
           let
             val () =
               if #startNetenabl (#shorttag feat) = SgmlDecl.NetNone then
                 fail (st, SgmlPos.Syntax, "NET-OFF", "NET-enabling start-tag not enabled")
               else ()
             val () = ignore (consumeMatch (st, nestcStr ^ #net syn))
           in (List.rev acc, false, true)
           end
         else if not hasNestc andalso #startNetenabl (#shorttag feat) = SgmlDecl.NetImmed
                 andalso consumeMatch (st, #net syn ^ #net syn) then
           (List.rev acc, false, true)
         else if not hasNestc andalso #startNetenabl (#shorttag feat) = SgmlDecl.NetAll
                 andalso consumeMatch (st, #net syn) then
           (List.rev acc, true, false)
         else if matchHere (st, #stago syn) orelse matchHere (st, #etago syn) then
           (* Unclosed start-tag `<a<b` *)
           if #startUnclosed (#shorttag feat) then (List.rev acc, false, false)
           else fail (st, SgmlPos.Syntax, "UNCLOSED-STAG-OFF", "unclosed start-tag not enabled")
         else
           case readNmToken st of
             SOME tok =>
               let val () = skipWs st
               in
                 if consumeMatch (st, #vi syn) then
                   let val v = readAttrValue (st, gov)
                   in readAttrs ((SOME tok, v) :: acc)
                   end
                 else
                   readAttrs ((NONE, tok) :: acc)
               end
           | NONE => fail (st, SgmlPos.Syntax, "STAG-ATTR", "unexpected character in start-tag of " ^ gi))

      val (rawAttrs, netEn, immedEmpty) = readAttrs []
    in
      List.app (fn inst => openElement (st, inst, gi, rawAttrs, false, netEn, immedEmpty)) targetInsts
    end

  fun parseEndTag (st : reader_state) : unit =
    let
      val syn = !(#syn st)
      val feat = SgmlDecl.featuresOf (!(#decl st))
      val concurOpt = parseConcurTargets st
      val targetInsts = selectInstances (st, concurOpt)
      val () =
        if isSome concurOpt andalso null targetInsts then
          fail (st, SgmlPos.Concur, "CONCUR-TARGET", "CONCUR qualifier matches no active DOCTYPE")
        else ()
      val isEmpty =
        matchHere (st, #tagc syn) orelse matchHere (st, #stago syn) orelse matchHere (st, #etago syn)
    in
      if isEmpty then
        let
          val () =
            if not (#endEmpty (#shorttag feat)) then
              fail (st, SgmlPos.Syntax, "EMPTY-ETAG-OFF", "empty end-tag </> not enabled")
            else ()
          val _ =
            if consumeMatch (st, #tagc syn) then ()
            else if #endUnclosed (#shorttag feat) then ()
            else fail (st, SgmlPos.Syntax, "UNCLOSED-ETAG-OFF", "unclosed end-tag not enabled")
        in
          List.app (fn inst => closeTopElement (st, inst, false)) targetInsts
        end
      else
        let
          val rawGi =
            case readName st of
              SOME nm => L.foldGeneral (syn, nm)
            | NONE => fail (st, SgmlPos.Syntax, "ETAG-NAME", "expected element name in end-tag")
          val () = skipWs st
          val () =
            if consumeMatch (st, #tagc syn) then ()
            else if (matchHere (st, #stago syn) orelse matchHere (st, #etago syn)) andalso #endUnclosed (#shorttag feat) then ()
            else fail (st, SgmlPos.Syntax, "ETAG-CLOSE", "expected '>' closing end-tag </" ^ rawGi ^ ">")
        in
          List.app (fn inst => closeNamedElement (st, inst, rawGi)) targetInsts
        end
    end

  (* ---- Entity expansion inside instance content ---- *)

  fun expandGeneralEntity (st : reader_state, inst : dtd_instance, rawName : string, hasRefc : bool) : unit =
    let
      val syn = !(#syn st)
      val feat = SgmlDecl.featuresOf (!(#decl st))
      val dtd = #dtd inst
      val ename = L.foldEntity (syn, rawName)
      val edeclOpt =
        case StringMap.find (#generalEntities dtd, ename) of
          SOME e => SOME e
        | NONE => #defaultEntity dtd
    in
      case edeclOpt of
        NONE =>
          if #entity (#implydef feat) orelse not hasRefc then
            handleDataText (st, inst, #ero syn ^ rawName, false)
          else
            fail (st, SgmlPos.Entity, "UNDEF-ENT", "undeclared general entity &" ^ rawName ^ ";")
      | SOME ed =>
          (case #value ed of
             M.InternalEntity {kind = M.GeneralText, text} =>
               (checkEntRefAllowed (st, false);
                pushEntity (st, ename, text, currentBaseUri st, true))
           | M.InternalEntity {kind = M.CDataEntity, text} =>
               (checkEntRefAllowed (st, false);
                chargeExpansion (st, String.size text);
                handleDataText (st, inst, text, true))
           | M.InternalEntity {kind = M.SDataEntity, text} =>
               (checkEntRefAllowed (st, false);
                chargeExpansion (st, String.size text);
                flushPendingRe (st, inst);
                (case !(#stack inst) of
                   f :: _ => (#afterStartTag f := false; #lineHasData f := true; #hadAnyContent f := true)
                 | [] => ());
                emit (st, Sdata {entityName = ename, text = text}))
           | M.InternalEntity {kind = M.PIEntity, text} =>
               (checkEntRefAllowed (st, false);
                chargeExpansion (st, String.size text);
                (case !(#stack inst) of f :: _ => #lineHasMarkup f := true | [] => ());
                if SgmlConfig.reportPIsOf (#cfg st) then emit (st, PI text) else ())
           | M.InternalEntity {kind = M.StartTagEntity, text} =>
               (checkEntRefAllowed (st, false);
                pushEntity (st, ename, #stago syn ^ text ^ #tagc syn, currentBaseUri st, true))
           | M.InternalEntity {kind = M.EndTagEntity, text} =>
               (checkEntRefAllowed (st, false);
                pushEntity (st, ename, #etago syn ^ text ^ #tagc syn, currentBaseUri st, true))
           | M.InternalEntity {kind = M.MSEntity, text} =>
               (checkEntRefAllowed (st, false);
                pushEntity (st, ename, #mdo syn ^ #dso syn ^ text ^ #msc syn ^ #mdc syn, currentBaseUri st, true))
           | M.InternalEntity {kind = M.MDEntity, text} =>
               (checkEntRefAllowed (st, false);
                pushEntity (st, ename, #mdo syn ^ text ^ #mdc syn, currentBaseUri st, true))
           | M.ExternalEntity {extId = {publicId, systemId}, kind = M.ParsedExternal, ...} =>
               let
                 val () = checkEntRefAllowed (st, true)
                 val req = {
                   kind = SgmlConfig.GeneralEntity,
                   name = SOME ename, publicId = publicId, systemId = systemId,
                   baseUri = currentBaseUri st
                 }
               in
                 case SgmlInput.fetchExternal (#cfg st, req) of
                   SOME (txt, encOpt, resolvedSys) =>
                     (#entityInventory st := {
                        name = ename, kind = SgmlConfig.GeneralEntity,
                        publicId = publicId, systemId = resolvedSys,
                        encoding = encOpt, notation = NONE, dataAttrs = []
                      } :: !(#entityInventory st);
                      pushEntity (st, ename, txt, resolvedSys, true))
                 | NONE =>
                     fail (st, SgmlPos.Entity, "EXT-ENT-FAIL",
                           "could not resolve external general entity &" ^ ename ^ ";")
               end
           | M.ExternalEntity {extId = {publicId, systemId}, kind = M.SubdocExternal, ...} =>
               let
                 val () = checkEntRefAllowed (st, true)
                 val maxSub =
                   case #subdoc feat of
                     SOME n => n
                   | NONE => fail (st, SgmlPos.Entity, "SUBDOC-OFF", "SUBDOC feature not enabled")
                 val limSub = #maxSubdocDepth (SgmlConfig.limitsOf (#cfg st))
                 val nextDepth = #subdocDepth st + 1
                 val () =
                   if nextDepth > maxSub then
                     fail (st, SgmlPos.Limit, "SUBDOC-DEPTH", "SUBDOC nesting exceeds declared limit")
                   else ()
                 val () = checkLim (st, limSub, nextDepth, "MAX-SUBDOC", "SUBDOC depth exceeds maxSubdocDepth")
                 val req = {
                   kind = SgmlConfig.SubdocEntity,
                   name = SOME ename, publicId = publicId, systemId = systemId,
                   baseUri = currentBaseUri st
                 }
               in
                 case SgmlInput.fetchExternal (#cfg st, req) of
                   SOME (subTxt, encOpt, resolvedSys) =>
                     let
                       val () = chargeExpansion (st, String.size subTxt)
                       val () = #entityInventory st := {
                         name = ename, kind = SgmlConfig.SubdocEntity,
                         publicId = publicId, systemId = resolvedSys,
                         encoding = encOpt, notation = NONE, dataAttrs = []
                       } :: !(#entityInventory st)
                       val subCfg = SgmlConfig.withBaseUri resolvedSys (#cfg st)
                       val subReader =
                         createReaderFromStringShared (subCfg, subTxt, nextDepth, #expansions st, #expandedBytes st)
                       val () = flushPendingRe (st, inst)
                       val () = emit (st, SubdocStart ename)
                       val subEvs = drainAll subReader
                       val () = List.app (fn (ev, sp) => emitAt (st, ev, sp)) subEvs
                       val () = #entityInventory st := (!(#entityInventory subReader)) @ (!(#entityInventory st))
                       val () = emit (st, SubdocEnd ename)
                     in ()
                     end
                 | NONE =>
                     fail (st, SgmlPos.Entity, "SUBDOC-FAIL", "could not resolve SUBDOC entity &" ^ ename ^ ";")
               end
           | M.ExternalEntity {extId = {publicId, systemId}, kind = M.NDataExternal notn, dataAttrs} =>
               (checkEntRefAllowed (st, true);
                chargeExpansion (st, 0);
                #entityInventory st := {
                  name = ename, kind = SgmlConfig.DataEntity,
                  publicId = publicId, systemId = systemId,
                  encoding = NONE, notation = SOME notn, dataAttrs = dataAttrs
                } :: !(#entityInventory st);
                flushPendingRe (st, inst);
                emit (st, ExternalDataEntity ename))
           | M.ExternalEntity {extId = {publicId, systemId}, kind = M.CDataExternal notn, dataAttrs} =>
               (checkEntRefAllowed (st, true);
                chargeExpansion (st, 0);
                #entityInventory st := {
                  name = ename, kind = SgmlConfig.DataEntity,
                  publicId = publicId, systemId = systemId,
                  encoding = NONE, notation = SOME notn, dataAttrs = dataAttrs
                } :: !(#entityInventory st);
                flushPendingRe (st, inst);
                emit (st, ExternalDataEntity ename))
           | M.ExternalEntity {extId = {publicId, systemId}, kind = M.SDataExternal notn, dataAttrs} =>
               (checkEntRefAllowed (st, true);
                chargeExpansion (st, 0);
                #entityInventory st := {
                  name = ename, kind = SgmlConfig.DataEntity,
                  publicId = publicId, systemId = systemId,
                  encoding = NONE, notation = SOME notn, dataAttrs = dataAttrs
                } :: !(#entityInventory st);
                flushPendingRe (st, inst);
                emit (st, ExternalDataEntity ename)))
    end

  (* ---- Step the document instance by one logical token/chunk ---- *)

  and stepInstance (st : reader_state) : unit =
    let
      val syn = !(#syn st)
      val feat = SgmlDecl.featuresOf (!(#decl st))
      val gov =
        case !(#governing st) of
          SOME g => g
        | NONE => fail (st, SgmlPos.Syntax, "NO-DTD", "missing governing DTD")

      (* Check if inside CDATA or RCDATA declared content OR CDATA/RCDATA marked section! *)
      val curContentMode =
        case !(#msStack st) of
          MsCData :: _ => "MS-CDATA"
        | MsRCData :: _ => "MS-RCDATA"
        | _ =>
            (case !(#stack gov) of
               f :: _ =>
                 (case #decl f of
                    SOME {content = M.CDataSpec, ...} => "ELEM-CDATA"
                  | SOME {content = M.RCDataSpec, ...} => "ELEM-RCDATA"
                  | _ => "NORMAL")
             | [] => "NORMAL")

      val netActive =
        case !(#stack gov) of
          f :: _ => #netEnabled f
        | [] => false

      (* Check if top frame has an active SHORTREF map (pre-sorted longest-first in DTD) *)
      val activeShortrefs : (string * string) list =
        if curContentMode <> "NORMAL" then []
        else
          case !(#stack gov) of
            f :: _ =>
              (case !(#useMap f) of
                 NONE => []
               | SOME mname =>
                   (case StringMap.find (#shortrefMaps (#dtd gov), mname) of
                      SOME {mappings, ...} => mappings
                    | NONE => []))
          | [] => []

      fun markLineMarkup () =
        case !(#stack gov) of
          f :: _ => #lineHasMarkup f := true
        | [] => ()

      fun tryShortref () : bool =
        let
          fun loop [] = false
            | loop ((delim, entName) :: rest) =
                if consumeMatch (st, delim) then
                  (expandGeneralEntity (st, gov, entName, true); true)
                else loop rest
        in loop activeShortrefs
        end

      fun isEtagoFollowedByClose () : bool =
        if not (matchHere (st, #etago syn)) then false
        else
          let val elen = String.size (#etago syn)
          in
            case peekSliceInfo (st, elen + 4) of
              SOME (s, i) =>
                let val after = i + elen
                in
                  if after >= String.size s then false
                  else if L.matchAt (s, after, #tagc syn) then true
                  else
                    let val (cp, _) = Utf8.next (s, after)
                    in L.isNameStart (syn, cp)
                    end
                end
            | NONE => false
          end

      fun finalizeEof () : unit =
        let
          fun closeAll (inst : dtd_instance) =
            let
              fun unwind () =
                case !(#stack inst) of
                  [] => ()
                | f :: _ =>
                    if #omittag feat andalso canOmitEnd f andalso frameIsAccepting f then
                      (closeTopElement (st, inst, true); unwind ())
                    else
                      fail (st, SgmlPos.Validity, "UNCLOSED-ELEM",
                            "unclosed element <" ^ #gi f ^ "> at end of document")
              val () = unwind ()
              val () =
                if not (!(#sawRoot inst)) then
                  fail (st, SgmlPos.Validity, "NO-ROOT", "document contains no root element")
                else ()
              val () =
                if #validity feat = SgmlDecl.ValidityType then
                  List.app (fn (idref, _) =>
                    if StringSet.member (!(#seenIds inst), idref) then ()
                    else fail (st, SgmlPos.Validity, "UNRESOLVED-IDREF",
                               "IDREF '" ^ idref ^ "' does not match any ID in document"))
                    (!(#pendingIdRefs inst))
                else ()
            in ()
            end
          val () =
            if not (null (!(#msStack st))) then
              fail (st, SgmlPos.Syntax, "UNCLOSED-MS", "unterminated marked section at EOF")
            else ()
          val () = closeAll gov
          val () = List.app closeAll (!(#concurInstances st))
          val () = #finished st := true
        in ()
        end
    in
      if isEof st then finalizeEof ()
      (* 1. Marked section close `]]>` when inside a marked section *)
      else if not (null (!(#msStack st))) andalso consumeMatch (st, #msc syn ^ #mdc syn) then
        (#msStack st := tl (!(#msStack st));
         if SgmlConfig.reportLexicalOf (#cfg st) then emit (st, MarkedSectionEnd) else ())
      (* 2. CDATA / RCDATA declared content or marked section scanning *)
      else if curContentMode = "MS-CDATA" orelse curContentMode = "ELEM-CDATA" then
        if curContentMode = "ELEM-CDATA" andalso isEtagoFollowedByClose () then
          (ignore (consumeMatch (st, #etago syn)); parseEndTag st)
        else if curContentMode = "ELEM-CDATA" andalso netActive andalso consumeMatch (st, #net syn) then
          closeTopElement (st, gov, false)
        else if consumeMatch (st, "\r\n") orelse consumeMatch (st, "\n") orelse consumeMatch (st, "\r") then
          handleRecordEnd (st, gov)
        else
          let
            val buf = CharBuf.new 128
            fun scanCdata () =
              if CharBuf.length buf >= 4096 orelse isEof st then ()
              else if curContentMode = "MS-CDATA" andalso matchHere (st, #msc syn ^ #mdc syn) then ()
              else if curContentMode = "ELEM-CDATA" andalso isEtagoFollowedByClose () then ()
              else if curContentMode = "ELEM-CDATA" andalso netActive andalso matchHere (st, #net syn) then ()
              else if matchHere (st, "\r") orelse matchHere (st, "\n") then ()
              else
                case bumpChar st of
                  SOME c => (CharBuf.pushChar (buf, c); scanCdata ())
                | NONE => ()
            val () = scanCdata ()
          in
            handleDataText (st, gov, CharBuf.toString buf, true)
          end
      (* 3. RCDATA (expands char refs and general entities; no start-tags!) *)
      else if curContentMode = "MS-RCDATA" orelse curContentMode = "ELEM-RCDATA" then
        if curContentMode = "ELEM-RCDATA" andalso isEtagoFollowedByClose () then
          (ignore (consumeMatch (st, #etago syn)); parseEndTag st)
        else if curContentMode = "ELEM-RCDATA" andalso netActive andalso consumeMatch (st, #net syn) then
          closeTopElement (st, gov, false)
        else if consumeMatch (st, "\r\n") orelse consumeMatch (st, "\n") orelse consumeMatch (st, "\r") then
          handleRecordEnd (st, gov)
        else if matchHere (st, #cro syn) then
          scanCharRefInContent (st, gov)
        else if matchHere (st, #ero syn) then
          scanEntityRefInContent (st, gov)
        else
          let
            val buf = CharBuf.new 128
            fun scanRcdata () =
              if CharBuf.length buf >= 4096 orelse isEof st then ()
              else if curContentMode = "MS-RCDATA" andalso matchHere (st, #msc syn ^ #mdc syn) then ()
              else if curContentMode = "ELEM-RCDATA" andalso isEtagoFollowedByClose () then ()
              else if curContentMode = "ELEM-RCDATA" andalso netActive andalso matchHere (st, #net syn) then ()
              else if matchHere (st, #cro syn) orelse matchHere (st, #ero syn)
                      orelse matchHere (st, "\r") orelse matchHere (st, "\n") then ()
              else
                case bumpChar st of
                  SOME c => (CharBuf.pushChar (buf, c); scanRcdata ())
                | NONE => ()
            val () = scanRcdata ()
          in
            handleDataText (st, gov, CharBuf.toString buf, true)
          end
      (* 4. Normal content mode *)
      else if netActive andalso consumeMatch (st, #net syn) then
        closeTopElement (st, gov, false)
      else if consumeMatch (st, #etago syn) then
        parseEndTag st
      else if consumeMatch (st, #pio syn) then
        let val pi = readPI st
        in
          markLineMarkup ();
          if SgmlConfig.reportPIsOf (#cfg st) then emit (st, PI pi) else ()
        end
      else if consumeMatch (st, #mdo syn) then
        if consumeMatch (st, #dso syn) then
          (markLineMarkup (); parseMarkedSectionInstance st)
        else if matchHere (st, #com syn) orelse matchHere (st, #mdc syn) then
          let val coms = readCommentDecl st
          in
            markLineMarkup ();
            if SgmlConfig.reportCommentsOf (#cfg st) then
              List.app (fn c => emit (st, Comment c)) coms
            else ()
          end
        else
          (case readName st of
             SOME rawKw =>
               let val kw = L.canonReserved (syn, rawKw)
               in
                 if kw = "USEMAP" then
                   let
                     val () = skipWs st
                     val mapOpt =
                       if consumeMatch (st, #rni syn) then
                         let val rkw = Option.map (fn w => L.canonReserved (syn, w)) (readName st)
                         in
                           case rkw of
                             SOME "EMPTY" => NONE
                           | SOME "RESTORE" =>
                               (case !(#stack gov) of
                                  f :: _ => !(#savedUseMap f)
                                | [] => NONE)
                           | _ => fail (st, SgmlPos.Syntax, "USEMAP", "invalid #keyword in USEMAP")
                         end
                       else
                         Option.map (fn w => L.foldGeneral (syn, w)) (readName st)
                     val () = skipWs st
                     val () =
                       if consumeMatch (st, #mdc syn) then ()
                       else fail (st, SgmlPos.Syntax, "USEMAP-MDC", "expected '>' closing USEMAP")
                     val () =
                       case !(#stack gov) of
                         f :: _ => (#useMap f := mapOpt; #lineHasMarkup f := true)
                       | [] => ()
                   in emit (st, UseMap mapOpt)
                   end
                 else if kw = "USELINK" then
                   let
                     val () = skipWs st
                     val setOpt =
                       if consumeMatch (st, #rni syn) then
                         Option.map (fn w => "#" ^ L.canonReserved (syn, w)) (readName st)
                       else Option.map (fn w => L.foldGeneral (syn, w)) (readName st)
                     val () = skipWs st
                     val ltName =
                       case readName st of
                         SOME w => L.foldGeneral (syn, w)
                       | NONE => fail (st, SgmlPos.Link, "USELINK", "expected linktype name in USELINK")
                     val () = skipWs st
                     val () =
                       if consumeMatch (st, #mdc syn) then ()
                       else fail (st, SgmlPos.Link, "USELINK-MDC", "expected '>' closing USELINK")
                     val () = markLineMarkup ()
                     val () = #linkState st := F.setUseLink (!(#linkState st), ltName, setOpt)
                   in emit (st, UseLink {linkSet = setOpt, linkType = ltName})
                   end
                 else fail (st, SgmlPos.Syntax, "INST-DECL", "unexpected <!" ^ rawKw ^ " in document instance")
               end
           | NONE => fail (st, SgmlPos.Syntax, "INST-MDO", "invalid markup declaration in instance"))
      else if matchHere (st, #stago syn) then
        let
          (* Check whether STAGO is actually a start-tag (`<name`, `<>`, `<(concur)`) or literal `<` *)
          val slen = String.size (#stago syn)
          val isTag =
            case peekSliceInfo (st, slen + 4) of
              SOME (s, i) =>
                let val after = i + slen
                in
                  if after >= String.size s then false
                  else if L.matchAt (s, after, #tagc syn) then true
                  else if isSome (#concur feat) andalso L.matchAt (s, after, #grpo syn) then true
                  else
                    let val (cp, _) = Utf8.next (s, after)
                    in L.isNameStart (syn, cp)
                    end
                end
            | NONE => false
        in
          if isTag then (ignore (consumeMatch (st, #stago syn)); parseStartTag st)
          else (ignore (consumeMatch (st, #stago syn)); handleDataText (st, gov, #stago syn, false))
        end
      else if matchHere (st, #cro syn) then
        scanCharRefInContent (st, gov)
      else if matchHere (st, #ero syn) then
        scanEntityRefInContent (st, gov)
      else if not (null activeShortrefs) andalso tryShortref () then
        ()
      else if consumeMatch (st, "\r\n") orelse consumeMatch (st, "\n") orelse consumeMatch (st, "\r") then
        handleRecordEnd (st, gov)
      else
        (* Fast scan plain character data chunk up to 4096 bytes or any markup/shortref/newline *)
        let
          val srFirstChars =
            if null activeShortrefs then []
            else List.mapPartial (fn (d, _) => if String.size d > 0 then SOME (String.sub (d, 0)) else NONE) activeShortrefs
          val stago0 = String.sub (#stago syn, 0)
          val etago0 = String.sub (#etago syn, 0)
          val mdo0 = String.sub (#mdo syn, 0)
          val pio0 = String.sub (#pio syn, 0)
          val ero0 = String.sub (#ero syn, 0)
          val cro0 = String.sub (#cro syn, 0)
          val net0 = String.sub (#net syn, 0)
          val msc0 = String.sub (#msc syn, 0)
          val hasMs = not (null (!(#msStack st)))
          val decl = !(#decl st)

          fun inList (c, xs) =
            case xs of
              [] => false
            | x :: rest => c = x orelse inList (c, rest)

          fun isStopChar c =
            c = #"\r" orelse c = #"\n" orelse c = stago0 orelse c = etago0
            orelse c = mdo0 orelse c = pio0 orelse c = ero0 orelse c = cro0
            orelse (netActive andalso c = net0)
            orelse (hasMs andalso c = msc0)
            orelse (not (null srFirstChars) andalso inList (c, srFirstChars))

          fun slowScanText initSeg =
            let
              val buf = CharBuf.new 128
              val () = if String.size initSeg > 0 then CharBuf.pushString (buf, initSeg) else ()
              fun scanText () =
                if CharBuf.length buf >= 4096 orelse isEof st then ()
                else
                  case peekSliceInfo (st, 4) of
                    NONE => ()
                  | SOME (s, i) =>
                      let
                        val c = String.sub (s, i)
                      in
                        if isStopChar c andalso CharBuf.length buf > 0 then ()
                        else
                          let
                            val (cp, w) = Utf8.next (s, i)
                            val () =
                              if SgmlInput.isNonSgmlChar (decl, cp) then
                                fail (st, SgmlPos.Lexical, "NON-SGML-CHAR",
                                      "non-SGML character U+" ^ Int.fmt StringCvt.HEX cp ^ " in document")
                              else ()
                          in
                            CharBuf.pushString (buf, String.substring (s, i, w));
                            advanceN (st, w);
                            if isStopChar c then () else scanText ()
                          end
                      end
              val () = scanText ()
            in
              CharBuf.toString buf
            end

          val textStr =
            case peekSliceInfo (st, 4) of
              NONE => ""
            | SOME (s, i) =>
                let
                  val n = String.size s
                  val maxJ = Int.min (n, i + 4096)
                  val c0 = String.sub (s, i)
                in
                  if isStopChar c0 then
                    let
                      val (cp0, w0) = Utf8.next (s, i)
                      val () =
                        if SgmlInput.isNonSgmlChar (decl, cp0) then
                          fail (st, SgmlPos.Lexical, "NON-SGML-CHAR",
                                "non-SGML character U+" ^ Int.fmt StringCvt.HEX cp0 ^ " in document")
                        else ()
                      val seg = String.substring (s, i, w0)
                    in
                      advanceN (st, w0);
                      seg
                    end
                  else
                    let
                      fun fastAscii j =
                        if j >= maxJ then (j, j = n)
                        else
                          let
                            val c = String.sub (s, j)
                            val b = Char.ord c
                          in
                            if b < 0x80 then
                              if isStopChar c then (j, false)
                              else if SgmlInput.isNonSgmlChar (decl, b) then
                                (advanceN (st, j - i);
                                 fail (st, SgmlPos.Lexical, "NON-SGML-CHAR",
                                       "non-SGML character U+" ^ Int.fmt StringCvt.HEX b ^ " in document"))
                              else fastAscii (j + 1)
                            else
                              let
                                val (cp, w) = Utf8.next (s, j)
                              in
                                if SgmlInput.isNonSgmlChar (decl, cp) then
                                  (advanceN (st, j - i);
                                   fail (st, SgmlPos.Lexical, "NON-SGML-CHAR",
                                         "non-SGML character U+" ^ Int.fmt StringCvt.HEX cp ^ " in document"))
                                else if j + w > maxJ then (j, j + w > n)
                                else fastAscii (j + w)
                              end
                          end
                      val (stopJ, hitBufEnd) = fastAscii i
                      val seg = String.substring (s, i, stopJ - i)
                    in
                      advanceN (st, stopJ - i);
                      if hitBufEnd andalso stopJ - i < 4096 then slowScanText seg
                      else seg
                    end
                end
        in
          handleDataText (st, gov, textStr, false)
        end
    end

  and scanCharRefInContent (st : reader_state, inst : dtd_instance) : unit =
    let
      val syn = !(#syn st)
      val croLen = String.size (#cro syn)
    in
      case peekSliceInfo (st, 64) of
        SOME (s, i) =>
          let
            val (isHex, startDig) =
              case #hcro syn of
                SOME h =>
                  if L.matchAt (s, i, h) then (true, i + String.size h)
                  else (false, i + croLen)
              | NONE => (false, i + croLen)
          in
            case L.parseCharRef (syn, s, startDig, isHex) of
              SOME (cp, j) =>
                (advanceN (st, j - i);
                 if not (Utf8.isScalar cp) then
                   fail (st, SgmlPos.Lexical, "BAD-CHARREF", "invalid character reference code " ^ Int.toString cp)
                 else
                   let
                     val txt =
                       if cp = #re syn then "\n"
                       else if cp = #rs syn then ""
                       else Utf8.encode cp
                   in
                     if String.size txt > 0 then handleDataText (st, inst, txt, true) else ()
                   end)
            | NONE =>
                (advanceN (st, croLen);
                 handleDataText (st, inst, #cro syn, false))
          end
      | NONE => ()
    end

  and scanEntityRefInContent (st : reader_state, inst : dtd_instance) : unit =
    let
      val syn = !(#syn st)
      val () = ignore (consumeMatch (st, #ero syn))
    in
      case readName st of
        SOME rawName =>
          let
            val hasRefc = consumeMatch (st, #refc syn)
            val ename = L.foldEntity (syn, rawName)
            val isDeclared =
              StringMap.member (#generalEntities (#dtd inst), ename)
              orelse isSome (#defaultEntity (#dtd inst))
            val () =
              if not hasRefc andalso isDeclared then
                ignore (consumeMatch (st, "\r\n") orelse consumeMatch (st, "\n") orelse consumeMatch (st, "\r"))
              else ()
          in
            expandGeneralEntity (st, inst, rawName, hasRefc)
          end
      | NONE =>
          handleDataText (st, inst, #ero syn, false)
    end

  and parseMarkedSectionInstance (st : reader_state) : unit =
    let
      val syn = !(#syn st)
      val lims = SgmlConfig.limitsOf (#cfg st)
      val maxMs = Option.getOpt (#maxElementDepth lims, 256)
      val () =
        if length (!(#msStack st)) >= maxMs then
          fail (st, SgmlPos.Limit, "MAX-MS-DEPTH", "marked section nesting depth exceeded")
        else ()
      val gov = case !(#governing st) of SOME g => g | NONE => fail (st, SgmlPos.Syntax, "NO-DTD", "no DTD")
      fun isValidStatusKw k =
        k = "INCLUDE" orelse k = "IGNORE" orelse k = "CDATA" orelse k = "RCDATA" orelse k = "TEMP"
      fun readStatus acc =
        (skipWs st;
         if consumeMatch (st, #dso syn) then acc
         else if consumeMatch (st, #pero syn) then
           (* Parameter entity inside marked section status keyword *)
           (case readName st of
              SOME peRaw =>
                let
                  val _ = consumeMatch (st, #refc syn)
                  val peName = L.foldEntity (syn, peRaw)
                in
                  checkEntRefAllowed (st, false);
                  case StringMap.find (#parameterEntities (#dtd gov), peName) of
                    SOME {value = M.InternalEntity {text, ...}, ...} =>
                      (pushEntity (st, "%" ^ peName, text, currentBaseUri st, false);
                       readStatus acc)
                  | _ => fail (st, SgmlPos.Entity, "UNDEF-PE", "undeclared parameter entity %" ^ peRaw ^ ";")
                end
            | NONE => fail (st, SgmlPos.Syntax, "MS-STATUS", "invalid marked section status"))
         else
           case readName st of
             SOME w =>
               let
                 val kw = L.canonReserved (syn, w)
                 val () =
                   if isValidStatusKw kw then ()
                   else fail (st, SgmlPos.Syntax, "MS-STATUS", "invalid marked section status keyword: " ^ w)
               in readStatus (kw :: acc)
               end
           | NONE => fail (st, SgmlPos.Syntax, "MS-STATUS", "expected status keyword or '[' in marked section"))

      val kws = readStatus []
      val status =
        if List.exists (fn k => k = "IGNORE") kws then MsIgnore
        else if List.exists (fn k => k = "CDATA") kws then MsCData
        else if List.exists (fn k => k = "RCDATA") kws then MsRCData
        else if List.exists (fn k => k = "TEMP") kws then MsTemp
        else MsInclude

      val () =
        if SgmlConfig.reportLexicalOf (#cfg st) then emit (st, MarkedSectionStart status) else ()
    in
      case status of
        MsIgnore =>
          let
            fun skipIgn depth =
              if isEof st then fail (st, SgmlPos.Syntax, "UNCLOSED-MS", "unterminated IGNORE marked section")
              else if consumeMatch (st, #mdo syn ^ #dso syn) then skipIgn (depth + 1)
              else if consumeMatch (st, #msc syn ^ #mdc syn) then
                if depth <= 1 then
                  if SgmlConfig.reportLexicalOf (#cfg st) then emit (st, MarkedSectionEnd) else ()
                else skipIgn (depth - 1)
              else (ignore (bumpChar st); skipIgn depth)
          in skipIgn 1
          end
      | _ => #msStack st := status :: !(#msStack st)
    end

  and createReaderFromChunksShared (cfg : SgmlConfig.config, refillStr : unit -> string option,
                                    encOpt : Encoding.scheme option, subdocDepth : int,
                                    expRef : int ref, expBytesRef : int ref) : reader_state =
    let
      val d0 = SgmlConfig.declOf cfg
      val sb = makeStreamBuf (SgmlConfig.sourceNameOf cfg, refillStr)
      val syn = L.compileSyntax (SgmlDecl.syntaxOf d0)
    in
      {
        cfg = cfg,
        decl = ref d0,
        syn = ref syn,
        prologDone = ref false,
        finished = ref false,
        subdocDepth = subdocDepth,
        layers = ref [RootStream sb],
        expansions = expRef,
        expandedBytes = expBytesRef,
        governing = ref NONE,
        concurInstances = ref [],
        linkState = ref [],
        msStack = ref [],
        pending = ref [],
        pendingRev = ref [],
        entityInventory = ref [{
          name = Option.getOpt (SgmlConfig.sourceNameOf cfg, "<document>"),
          kind = SgmlConfig.DocumentEntity,
          publicId = NONE,
          systemId = SgmlConfig.baseUriOf cfg,
          encoding = encOpt,
          notation = NONE,
          dataAttrs = []
        }],
        detectedEncoding = ref encOpt
      }
    end

  and createReaderFromChunks (cfg : SgmlConfig.config, refillStr : unit -> string option,
                              encOpt : Encoding.scheme option, subdocDepth : int) : reader_state =
    createReaderFromChunksShared (cfg, refillStr, encOpt, subdocDepth, ref 0, ref 0)

  and createReaderFromStringShared (cfg : SgmlConfig.config, s : string, subdocDepth : int,
                                    expRef : int ref, expBytesRef : int ref) : reader_state =
    let
      val srcOpt = SgmlConfig.sourceNameOf cfg
      val () =
        case #maxInputBytes (SgmlConfig.limitsOf cfg) of
          SOME lim =>
            if String.size s > lim then
              raise SgmlInput.mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
                "SGML input length exceeded maxInputBytes limit",
                srcOpt, {byteOffset = IntInf.fromInt (String.size s), bitOffset = 0, line = 0, column = 0}, [])
            else ()
        | NONE => ()
      val () = SgmlInput.validateUtf8 (srcOpt, s)
      val sent = ref false
      fun refill () = if !sent then NONE else (sent := true; SOME s)
    in
      createReaderFromChunksShared (cfg, refill, SOME Encoding.Utf8, subdocDepth, expRef, expBytesRef)
    end

  and createReaderFromString (cfg : SgmlConfig.config, s : string, subdocDepth : int) : reader_state =
    createReaderFromStringShared (cfg, s, subdocDepth, ref 0, ref 0)

  and nextRaw (st : reader_state) : (event * SgmlPos.span) option =
    case !(#pending st) of
      x :: rest => (#pending st := rest; SOME x)
    | [] =>
        if not (null (!(#pendingRev st))) then
          (#pending st := List.rev (!(#pendingRev st));
           #pendingRev st := [];
           nextRaw st)
        else if !(#finished st) then NONE
        else
          (if not (!(#prologDone st)) then parseProlog st
           else stepInstance st;
           nextRaw st)

  and next (st : reader_state) : (event * SgmlPos.span) option =
    if not (SgmlConfig.coalesceTextOf (#cfg st)) then nextRaw st
    else
      case nextRaw st of
        NONE => NONE
      | SOME (Characters {text = t1, ignorable = ig1}, sp1) =>
          let
            val buf = CharBuf.new (String.size t1)
            val () = CharBuf.pushString (buf, t1)
            fun gather (endSp, igAcc) =
              case nextRaw st of
                SOME (Characters {text = t2, ignorable = ig2}, sp2) =>
                  if ig2 = igAcc then
                    (CharBuf.pushString (buf, t2); gather (SgmlPos.spanBetween (sp1, sp2), igAcc))
                  else
                    (#pending st := (Characters {text = t2, ignorable = ig2}, sp2) :: !(#pending st);
                     (Characters {text = CharBuf.toString buf, ignorable = igAcc}, endSp))
              | SOME other =>
                  (#pending st := other :: !(#pending st);
                   (Characters {text = CharBuf.toString buf, ignorable = igAcc}, endSp))
              | NONE => (Characters {text = CharBuf.toString buf, ignorable = igAcc}, endSp)
          in
            SOME (gather (sp1, ig1))
          end
      | other => other

  and drainAll (st : reader_state) : (event * SgmlPos.span) list =
    let
      fun loop acc =
        case next st of
          NONE => List.rev acc
        | SOME x => loop (x :: acc)
    in loop []
    end

  (* ---- Public streaming constructors ---- *)

  fun fromString cfg s = createReaderFromString (cfg, s, 0)

  fun fromSubstring cfg ss = fromString cfg (Substring.string ss)

  fun fromBytes cfg bv =
    let
      val srcOpt = SgmlConfig.sourceNameOf cfg
      val () =
        case #maxInputBytes (SgmlConfig.limitsOf cfg) of
          SOME lim =>
            if Word8Vector.length bv > lim then
              raise SgmlInput.mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
                "SGML input length exceeded maxInputBytes limit",
                srcOpt, {byteOffset = IntInf.fromInt (Word8Vector.length bv), bitOffset = 0, line = 0, column = 0}, [])
            else ()
        | NONE => ()
      val (text, scheme, _) = SgmlInput.decodeBytesWithMeta (SgmlConfig.encodingOf cfg, srcOpt, bv)
      val sent = ref false
      fun refill () = if !sent then NONE else (sent := true; SOME text)
    in
      createReaderFromChunks (cfg, refill, SOME scheme, 0)
    end

  fun resolveBomScheme (encOpt : Encoding.scheme option, bs : Word8.word list)
      : Encoding.scheme * Word8.word list =
    let
      val sl = Word8VectorSlice.full (Word8Vector.fromList bs)
    in
      case encOpt of
        SOME forced =>
          (case Encoding.sniffBom sl of
             SOME (Encoding.BomUtf8, n) =>
               if forced = Encoding.Utf8 then (forced, List.drop (bs, n))
               else (forced, bs)
           | SOME (Encoding.BomUtf16BE, n) =>
               if forced = Encoding.Utf16 then (forced, bs)
               else if forced = Encoding.Utf16BE then (forced, List.drop (bs, n))
               else (forced, bs)
           | SOME (Encoding.BomUtf16LE, n) =>
               if forced = Encoding.Utf16 orelse forced = Encoding.Utf16LE then
                 (Encoding.Utf16LE, List.drop (bs, n))
               else (forced, bs)
           | SOME (Encoding.BomUtf32BE, n) =>
               if forced = Encoding.Utf32 then (forced, bs)
               else if forced = Encoding.Utf32BE then (forced, List.drop (bs, n))
               else (forced, bs)
           | SOME (Encoding.BomUtf32LE, n) =>
               if forced = Encoding.Utf32 orelse forced = Encoding.Utf32LE then
                 (Encoding.Utf32LE, List.drop (bs, n))
               else (forced, bs)
           | NONE => (forced, bs))
      | NONE =>
          (case Encoding.sniffBom sl of
             SOME (Encoding.BomUtf8, n) => (Encoding.Utf8, List.drop (bs, n))
           | SOME (Encoding.BomUtf16BE, _) => (Encoding.Utf16, bs)
           | SOME (Encoding.BomUtf16LE, n) => (Encoding.Utf16LE, List.drop (bs, n))
           | SOME (Encoding.BomUtf32BE, _) => (Encoding.Utf32, bs)
           | SOME (Encoding.BomUtf32LE, n) => (Encoding.Utf32LE, List.drop (bs, n))
           | NONE => (Encoding.Utf8, bs))
    end

  fun fromChunks (cfg : SgmlConfig.config) (refillBytes : unit -> Word8VectorSlice.slice option) : reader =
    let
      val decRef = ref (NONE : Encoding.decoder option)
      val bomBuf = ref ([] : Word8.word list)
      val bomDone = ref false
      val srcEof = ref false
      val detectedScheme = ref (SgmlConfig.encodingOf cfg)
      val srcOpt = SgmlConfig.sourceNameOf cfg
      val maxBytesOpt = Option.map IntInf.fromInt (#maxInputBytes (SgmlConfig.limitsOf cfg))
      val totalBytes = ref (IntInf.fromInt 0)

      fun checkBytesLimit nAdd =
        let
          val nextTot = IntInf.+ (!totalBytes, IntInf.fromInt nAdd)
        in
          totalBytes := nextTot;
          case maxBytesOpt of
            SOME lim =>
              if IntInf.> (nextTot, lim) then
                raise SgmlInput.mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
                  "SGML input length exceeded maxInputBytes limit",
                  srcOpt, {byteOffset = nextTot, bitOffset = 0, line = 0, column = 0}, [])
              else ()
          | NONE => ()
        end

      fun startDecoder (scheme, remBytes) =
        let
          val d0 = Encoding.decoder scheme
          val () = detectedScheme := SOME scheme
          val (s, d1) =
            Encoding.decodeChunk (d0, Word8VectorSlice.full (Word8Vector.fromList remBytes))
            handle Encoding.EncodingError {offset, message, ...} =>
              raise SgmlInput.mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                                       {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, [])
        in
          bomDone := true;
          decRef := SOME d1;
          s
        end

      fun resolveBom (bs : Word8.word list) : string =
        startDecoder (resolveBomScheme (SgmlConfig.encodingOf cfg, bs))

      fun refillStr () : string option =
        if !srcEof then NONE
        else
          case refillBytes () of
            NONE =>
              (srcEof := true;
               if not (!bomDone) then
                 let
                   val s1 = resolveBom (!bomBuf)
                   val s2 =
                     case !decRef of
                       SOME d =>
                         (Encoding.finishDecode d
                          handle Encoding.EncodingError {offset, message, ...} =>
                            raise SgmlInput.mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                                                     {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, []))
                     | NONE => ""
                   val full = s1 ^ s2
                 in if full = "" then NONE else SOME full
                 end
               else
                 case !decRef of
                   SOME d =>
                     let
                       val tail =
                         Encoding.finishDecode d
                         handle Encoding.EncodingError {offset, message, ...} =>
                           raise SgmlInput.mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                                                    {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, [])
                     in if tail = "" then NONE else SOME tail
                     end
                 | NONE => NONE)
          | SOME slice =>
              let val slen = Word8VectorSlice.length slice
              in
                if slen = 0 then refillStr ()
                else
                  (checkBytesLimit slen;
                   if not (!bomDone) then
                     let
                       val more = Word8VectorSlice.foldr (op ::) [] slice
                       val combined = (!bomBuf) @ more
                     in
                       if length combined < 4 then
                         (bomBuf := combined; refillStr ())
                       else
                         let val txt = resolveBom combined
                         in if txt = "" then refillStr () else SOME txt
                         end
                     end
                   else
                     (case !decRef of
                        SOME d =>
                          let
                            val (txt, d') =
                              Encoding.decodeChunk (d, slice)
                              handle Encoding.EncodingError {offset, message, ...} =>
                                raise SgmlInput.mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                                                         {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, [])
                          in
                            decRef := SOME d';
                            if txt = "" then refillStr () else SOME txt
                          end
                      | NONE => NONE))
              end
    in
      createReaderFromChunks (cfg, refillStr, !detectedScheme, 0)
    end

  fun fromBinStream cfg ins =
    let
      val maxBytes = Option.map IntInf.fromInt (#maxInputBytes (SgmlConfig.limitsOf cfg))
      val pb = PullBuf.fromInstream {instream = ins, chunkSize = 8192, maxBytes = maxBytes}
      val srcOpt = SgmlConfig.sourceNameOf cfg
    in
      fromChunks cfg (fn () =>
        let
          val v = PullBuf.takeUpTo (pb, 8192)
            handle PullBuf.StreamLimitExceeded {limit} =>
              raise SgmlInput.mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
                "SGML input length exceeded maxInputBytes limit of " ^ IntInf.toString limit ^ " bytes",
                srcOpt, {byteOffset = limit, bitOffset = 0, line = 0, column = 0}, [])
        in
          if Word8Vector.length v = 0 then NONE else SOME (Word8VectorSlice.full v)
        end)
    end

  fun fromTextStream cfg ins =
    let
      val srcOpt = SgmlConfig.sourceNameOf cfg
      val maxBytesOpt = Option.map IntInf.fromInt (#maxInputBytes (SgmlConfig.limitsOf cfg))
      val totalBytes = ref (IntInf.fromInt 0)
      val decRef = ref (Encoding.decoder Encoding.Utf8)
      val eofRef = ref false
      fun refill () =
        if !eofRef then NONE
        else
          let val s = TextIO.inputN (ins, 8192)
          in
            if s = "" then
              (eofRef := true;
               let
                 val tail =
                   Encoding.finishDecode (!decRef)
                   handle Encoding.EncodingError {offset, message, ...} =>
                     raise SgmlInput.mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                                              {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, [])
               in if tail = "" then NONE else SOME tail
               end)
            else
              let
                val nextTot = IntInf.+ (!totalBytes, IntInf.fromInt (String.size s))
                val () = totalBytes := nextTot
                val () =
                  case maxBytesOpt of
                    SOME lim =>
                      if IntInf.> (nextTot, lim) then
                        raise SgmlInput.mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
                          "SGML input length exceeded maxInputBytes limit of " ^ IntInf.toString lim ^ " bytes",
                          srcOpt, {byteOffset = nextTot, bitOffset = 0, line = 0, column = 0}, [])
                      else ()
                  | NONE => ()
                val sl = Word8VectorSlice.full (Byte.stringToBytes s)
                val (txt, d') =
                  Encoding.decodeChunk (!decRef, sl)
                  handle Encoding.EncodingError {offset, message, ...} =>
                    raise SgmlInput.mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                                             {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, [])
                val () = decRef := d'
              in
                if txt = "" then refill () else SOME txt
              end
          end
    in
      createReaderFromChunks (cfg, refill, SOME Encoding.Utf8, 0)
    end

  fun fold f init r =
    let
      fun loop acc =
        case next r of
          NONE => acc
        | SOME (ev, sp) => loop (f (ev, sp, acc))
    in loop init
    end

  fun app f r =
    let
      fun loop () =
        case next r of
          NONE => ()
        | SOME (ev, sp) => (f (ev, sp); loop ())
    in loop ()
    end

  fun toList r = drainAll r

  (* ---- Bounded-memory 1-byte-chunk-invariant incremental push decoder ---- *)

  type push_decoder = {
    cfg : SgmlConfig.config,
    sb : stream_buf,
    st : reader_state,
    inputBytes : IntInf.int ref,
    bomDone : bool ref,
    bomBuf : Word8.word list ref,
    encDec : Encoding.decoder option ref,
    pendingChar : (string list * bool * SgmlPos.span) option ref,
    finished : bool ref
  }

  fun pushDecoder cfg : push_decoder =
    let
      val sb = makeStreamBuf (SgmlConfig.sourceNameOf cfg, fn () => NONE)
      val () = #pushMode sb := true
      val d0 = SgmlConfig.declOf cfg
      val syn = L.compileSyntax (SgmlDecl.syntaxOf d0)
      val encOpt = SgmlConfig.encodingOf cfg
      val st : reader_state = {
        cfg = cfg,
        decl = ref d0,
        syn = ref syn,
        prologDone = ref false,
        finished = ref false,
        subdocDepth = 0,
        layers = ref [RootStream sb],
        expansions = ref 0,
        expandedBytes = ref 0,
        governing = ref NONE,
        concurInstances = ref [],
        linkState = ref [],
        msStack = ref [],
        pending = ref [],
        pendingRev = ref [],
        entityInventory = ref [{
          name = Option.getOpt (SgmlConfig.sourceNameOf cfg, "<document>"),
          kind = SgmlConfig.DocumentEntity,
          publicId = NONE,
          systemId = SgmlConfig.baseUriOf cfg,
          encoding = encOpt,
          notation = NONE,
          dataAttrs = []
        }],
        detectedEncoding = ref encOpt
      }
    in
      {
        cfg = cfg,
        sb = sb,
        st = st,
        inputBytes = ref (IntInf.fromInt 0),
        bomDone = ref false,
        bomBuf = ref [],
        encDec = ref NONE,
        pendingChar = ref NONE,
        finished = ref false
      }
    end

  fun findSubFrom (s : string, i : int, pat : string) : int option =
    let
      val n = String.size s
      val np = String.size pat
      fun loop k =
        if k + np > n then NONE
        else if L.matchAt (s, k, pat) then SOME k
        else loop (k + 1)
    in
      if np = 0 then SOME i else loop i
    end

  fun findCommentDeclEnd (s : string, i : int, syn : L.compiled_syntax) : int option =
    let
      val n = String.size s
      val mdoLen = String.size (#mdo syn)
      val comLen = String.size (#com syn)
      val mdcLen = String.size (#mdc syn)
      fun skipWs i = if i < n andalso Ascii.isSpace (String.sub (s, i)) then skipWs (i + 1) else i
      fun loop (k, inCom) =
        if k >= n then NONE
        else if inCom then
          if L.matchAt (s, k, #com syn) then loop (k + comLen, false)
          else loop (k + 1, true)
        else
          let val k1 = skipWs k
          in
            if k1 >= n then NONE
            else if L.matchAt (s, k1, #mdc syn) then SOME (k1 + mdcLen)
            else if L.matchAt (s, k1, #com syn) then loop (k1 + comLen, true)
            else loop (k1 + 1, false)
          end
    in
      loop (i + mdoLen, false)
    end

  fun findDeclEnd (s : string, i : int, syn : L.compiled_syntax) : int option =
    let
      val n = String.size s
      val mdoLen = String.size (#mdo syn)
      val comLen = String.size (#com syn)
      val mdcLen = String.size (#mdc syn)
      val lit = #lit syn
      val lita = #lita syn
      val dso = #dso syn
      val dsc = #dsc syn
      fun skipQuoted (k, q) =
        let val ql = String.size q
        in
          if k >= n then NONE
          else if L.matchAt (s, k, q) then SOME (k + ql)
          else skipQuoted (k + 1, q)
        end
      fun loop (k, subsetDepth, inCom) =
        if k >= n then NONE
        else if inCom then
          if L.matchAt (s, k, #com syn) then loop (k + comLen, subsetDepth, false)
          else loop (k + 1, subsetDepth, true)
        else if subsetDepth > 0 andalso L.matchAt (s, k, #com syn) then
          loop (k + comLen, subsetDepth, true)
        else if L.matchAt (s, k, lit) then
          (case skipQuoted (k + String.size lit, lit) of SOME k' => loop (k', subsetDepth, false) | NONE => NONE)
        else if L.matchAt (s, k, lita) then
          (case skipQuoted (k + String.size lita, lita) of SOME k' => loop (k', subsetDepth, false) | NONE => NONE)
        else if L.matchAt (s, k, dso) then
          loop (k + String.size dso, subsetDepth + 1, false)
        else if subsetDepth > 0 andalso L.matchAt (s, k, dsc) then
          loop (k + String.size dsc, subsetDepth - 1, false)
        else if subsetDepth = 0 andalso L.matchAt (s, k, #mdc syn) then
          SOME (k + mdcLen)
        else
          loop (k + 1, subsetDepth, false)
    in
      loop (i + mdoLen, 0, false)
    end

  fun findStartTagEnd (s : string, afterStago : int, syn : L.compiled_syntax) : bool =
    let
      val n = String.size s
      val lit = #lit syn
      val lita = #lita syn
      fun skipQuoted (k, q) =
        let val ql = String.size q
        in
          if k >= n then NONE
          else if L.matchAt (s, k, q) then SOME (k + ql)
          else skipQuoted (k + 1, q)
        end
      fun loop k =
        if k >= n then false
        else if L.matchAt (s, k, #tagc syn) then true
        else if L.matchAt (s, k, #stago syn) then true
        else if L.matchAt (s, k, #net syn) then true
        else if L.matchAt (s, k, lit) then
          (case skipQuoted (k + String.size lit, lit) of SOME k' => loop k' | NONE => false)
        else if L.matchAt (s, k, lita) then
          (case skipQuoted (k + String.size lita, lita) of SOME k' => loop k' | NONE => false)
        else loop (k + 1)
    in
      loop afterStago
    end

  fun findNestedIgnoreMsEnd (s : string, i : int, syn : L.compiled_syntax) : int option =
    let
      val n = String.size s
      val openMs = #mdo syn ^ #dso syn
      val closeMs = #msc syn ^ #mdc syn
      fun loop (k, depth) =
        if k >= n then NONE
        else if L.matchAt (s, k, openMs) then loop (k + String.size openMs, depth + 1)
        else if L.matchAt (s, k, closeMs) then
          if depth <= 1 then SOME (k + String.size closeMs)
          else loop (k + String.size closeMs, depth - 1)
        else loop (k + 1, depth)
    in
      loop (i, 1)
    end

  fun canRunProlog (s : string, i : int, syn : L.compiled_syntax) : bool =
    let
      val n = String.size s
      fun skipWs k = if k < n andalso Ascii.isSpace (String.sub (s, k)) then skipWs (k + 1) else k
      fun loop k =
        let val k1 = skipWs k
        in
          if k1 >= n then false
          else if L.matchAt (s, k1, #pio syn) then
            (case findSubFrom (s, k1 + String.size (#pio syn), #pic syn) of
               SOME j => loop (j + String.size (#pic syn))
             | NONE => false)
          else if L.matchAt (s, k1, #mdo syn) then
            if k1 + String.size (#mdo syn) >= n then false
            else if L.matchAt (s, k1 + String.size (#mdo syn), #com syn)
                    orelse L.matchAt (s, k1 + String.size (#mdo syn), #mdc syn) then
              (case findCommentDeclEnd (s, k1, syn) of SOME j => loop j | NONE => false)
            else
              (case findDeclEnd (s, k1, syn) of SOME j => loop j | NONE => false)
          else if L.matchAt (s, k1, #stago syn) then
            k1 + String.size (#stago syn) < n
          else
            true
        end
    in
      loop i
    end

  fun canStepPush (st : reader_state, sb : stream_buf) : bool =
    if !(#finished st) then false
    else if not (!(#prologDone st)) then
      let
        val s = !(#buf sb)
        val i = !(#pos sb)
      in
        canRunProlog (s, i, !(#syn st))
      end
    else
      case !(#layers st) of
        [] => false
      | PushFrame _ :: _ => true
      | RootStream _ :: _ =>
          let
            val s = !(#buf sb)
            val i = !(#pos sb)
            val n = String.size s
            val avail = n - i
            val syn = !(#syn st)
            val mdoLen = String.size (#mdo syn)
            val pioLen = String.size (#pio syn)
            val stagoLen = String.size (#stago syn)
            val etagoLen = String.size (#etago syn)
            val msClose = #msc syn ^ #mdc syn
            val inMsCdataOrRcdata =
              (case !(#msStack st) of
                 MsCData :: _ => true
               | MsRCData :: _ => true
               | _ => false) orelse
              (case !(#governing st) of
                 NONE => false
               | SOME gov =>
                   (case !(#stack gov) of
                      f :: _ =>
                        (case #decl f of
                           SOME {content = M.CDataSpec, ...} => true
                         | SOME {content = M.RCDataSpec, ...} => true
                         | _ => false)
                    | [] => false))
            val hasActiveShortrefs =
              case !(#governing st) of
                NONE => false
              | SOME gov =>
                  (case !(#stack gov) of
                     f :: _ =>
                       (case !(#useMap f) of
                          NONE => false
                        | SOME nm =>
                            (case StringMap.find (#shortrefMaps (#dtd gov), nm) of
                               SOME {mappings = [], ...} => false
                             | SOME _ => true
                             | NONE => false))
                   | [] => false)
          in
            if avail = 0 then false
            else if inMsCdataOrRcdata then
              avail >= 4160
              orelse isSome (findSubFrom (s, i, msClose))
              orelse (case findSubFrom (s, i, #etago syn) of
                        SOME j => isSome (findSubFrom (s, j + etagoLen, #tagc syn))
                      | NONE => false)
              orelse (String.sub (s, i) = #"\n")
              orelse (String.sub (s, i) = #"\r" andalso avail >= 2)
            else if L.matchAt (s, i, #mdo syn ^ #dso syn) then
              (case findSubFrom (s, i + mdoLen + String.size (#dso syn), #dso syn) of
                 NONE => false
               | SOME j =>
                   let
                     val kwHdr = String.substring (s, i + mdoLen + String.size (#dso syn),
                                                   j - (i + mdoLen + String.size (#dso syn)))
                   in
                     if String.isSubstring "IGNORE" (Ascii.toUpper kwHdr)
                        orelse String.isSubstring (#pero syn) kwHdr then
                       isSome (findNestedIgnoreMsEnd (s, j + String.size (#dso syn), syn))
                     else true
                   end)
            else if L.matchAt (s, i, #mdo syn ^ #com syn)
                    orelse L.matchAt (s, i, #mdo syn ^ #mdc syn) then
              isSome (findCommentDeclEnd (s, i, syn))
            else if L.matchAt (s, i, #mdo syn) then
              avail >= mdoLen + 2 andalso isSome (findDeclEnd (s, i, syn))
            else if L.matchAt (s, i, #pio syn) then
              isSome (findSubFrom (s, i + pioLen, #pic syn))
            else if L.matchAt (s, i, #etago syn) then
              isSome (findSubFrom (s, i + etagoLen, #tagc syn))
              orelse isSome (findSubFrom (s, i + etagoLen, #stago syn))
              orelse isSome (findSubFrom (s, i + etagoLen, #etago syn))
            else if L.matchAt (s, i, #stago syn) then
              if avail <= stagoLen then false
              else if L.matchAt (s, i + stagoLen, #tagc syn) then true
              else if L.matchAt (s, i + stagoLen, #grpo syn) then findStartTagEnd (s, i + stagoLen, syn)
              else
                let val (cp, _) = Utf8.next (s, i + stagoLen)
                in
                  if L.isNameStart (syn, cp) then findStartTagEnd (s, i + stagoLen, syn)
                  else true
                end
            else if L.matchAt (s, i, #cro syn) orelse L.matchAt (s, i, #ero syn) then
              let
                val pfxLen =
                  if L.matchAt (s, i, #cro syn) then String.size (#cro syn)
                  else String.size (#ero syn)
              in
                avail >= 64
                orelse isSome (findSubFrom (s, i + pfxLen, #refc syn))
                orelse (avail > pfxLen + 1 andalso
                        let
                          val lastCh = String.sub (s, n - 1)
                        in
                          lastCh <> #"\r" andalso not (L.isNameChar (syn, Char.ord lastCh))
                        end)
              end
            else if String.sub (s, i) = #"\n" then true
            else if String.sub (s, i) = #"\r" then avail >= 2
            else
              let
                val lastCh = String.sub (s, n - 1)
                val maxStartDelim =
                  Int.max (String.size (#stago syn),
                    Int.max (String.size (#etago syn),
                      Int.max (String.size (#mdo syn),
                        Int.max (String.size (#pio syn),
                          Int.max (String.size (#ero syn), String.size (#cro syn))))))
                fun isPartialPrefix pat =
                  let val pn = String.size pat
                  in pn > avail andalso avail > 0 andalso L.matchAt (pat, 0, String.substring (s, i, avail))
                  end
              in
                if avail < maxStartDelim andalso
                   (isPartialPrefix (#stago syn) orelse isPartialPrefix (#etago syn)
                    orelse isPartialPrefix (#mdo syn) orelse isPartialPrefix (#pio syn)
                    orelse isPartialPrefix (#ero syn) orelse isPartialPrefix (#cro syn)
                    orelse (not (null (!(#msStack st))) andalso isPartialPrefix msClose)) then
                  false
                else if lastCh = #"\r" andalso avail < 2 then false
                else if lastCh = #"]" andalso not (null (!(#msStack st))) andalso avail < 4 then false
                else if hasActiveShortrefs andalso avail < 16 then false
                else true
              end
          end

  fun drainPendingPush (pd : push_decoder, allowFlushChar : bool) : (event * SgmlPos.span) list =
    let
      val st = #st pd
      val coal = SgmlConfig.coalesceTextOf (#cfg pd)
      val outRev = ref ([] : (event * SgmlPos.span) list)
      val pChar = #pendingChar pd

      fun flushChar () =
        case !pChar of
          NONE => ()
        | SOME (tsRev, ig, sp) =>
            (pChar := NONE;
             outRev := (Characters {text = String.concat (List.rev tsRev), ignorable = ig}, sp) :: !outRev)

      fun pushEv (ev, sp) =
        if not coal then outRev := (ev, sp) :: !outRev
        else
          case (ev, !pChar) of
            (Characters {text = t2, ignorable = ig2}, SOME (tsRev, ig1, sp1)) =>
              if ig1 = ig2 then pChar := SOME (t2 :: tsRev, ig1, SgmlPos.spanBetween (sp1, sp))
              else (flushChar (); pChar := SOME ([t2], ig2, sp))
          | (Characters {text = t2, ignorable = ig2}, NONE) =>
              pChar := SOME ([t2], ig2, sp)
          | _ => (flushChar (); outRev := (ev, sp) :: !outRev)

      fun pullPending () =
        case !(#pending st) of
          ev :: rest => (#pending st := rest; pushEv ev; pullPending ())
        | [] =>
            if not (null (!(#pendingRev st))) then
              (#pending st := List.rev (!(#pendingRev st));
               #pendingRev st := [];
               pullPending ())
            else ()

      val () = pullPending ()
      val () =
        while canStepPush (st, #sb pd) do
          (if not (!(#prologDone st)) then parseProlog st
           else stepInstance st;
           compactStreamBuf (#sb pd);
           pullPending ())
      val () = if allowFlushChar then flushChar () else ()
    in
      List.rev (!outRev)
    end

  fun feed (pd : push_decoder, slice : Word8VectorSlice.slice) : (event * SgmlPos.span) list * push_decoder =
    if !(#finished pd) then
      raise SgmlInput.mkError (SgmlPos.Syntax, "AFTER-EOF", "data fed to pushDecoder after finishPush",
                               SgmlConfig.sourceNameOf (#cfg pd), SgmlPos.start, [])
    else
      let
        val cfg = #cfg pd
        val srcOpt = SgmlConfig.sourceNameOf cfg
        val slen = Word8VectorSlice.length slice
        val nextTot = IntInf.+ (!(#inputBytes pd), IntInf.fromInt slen)
        val () = #inputBytes pd := nextTot
        val () =
          case #maxInputBytes (SgmlConfig.limitsOf cfg) of
            SOME lim =>
              if IntInf.> (nextTot, IntInf.fromInt lim) then
                raise SgmlInput.mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
                  "SGML input length exceeded maxInputBytes limit of " ^ Int.toString lim ^ " bytes",
                  srcOpt, {byteOffset = nextTot, bitOffset = 0, line = 0, column = 0}, [])
              else ()
          | NONE => ()
      in
        if slen = 0 then ([], pd)
        else
          let
            fun startDec (scheme, remBytes) =
              let
                val d0 = Encoding.decoder scheme
                val () = #detectedEncoding (#st pd) := SOME scheme
                val (s, d1) =
                  Encoding.decodeChunk (d0, Word8VectorSlice.full (Word8Vector.fromList remBytes))
                  handle Encoding.EncodingError {offset, message, ...} =>
                    raise SgmlInput.mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                                             {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, [])
              in
                #bomDone pd := true;
                #encDec pd := SOME d1;
                s
              end

            fun resolveBom (bs : Word8.word list) : string =
              startDec (resolveBomScheme (SgmlConfig.encodingOf cfg, bs))

            val txt =
              if not (!(#bomDone pd)) then
                let
                  val more = Word8VectorSlice.foldr (op ::) [] slice
                  val combined = (!(#bomBuf pd)) @ more
                in
                  if length combined < 4 then
                    (#bomBuf pd := combined; "")
                  else
                    (#bomBuf pd := []; resolveBom combined)
                end
              else
                case !(#encDec pd) of
                  SOME d =>
                    let
                      val (s, d') =
                        Encoding.decodeChunk (d, slice)
                        handle Encoding.EncodingError {offset, message, ...} =>
                          raise SgmlInput.mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                                                   {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, [])
                    in
                      #encDec pd := SOME d';
                      s
                    end
                | NONE => ""
            val sb = #sb pd
            val () =
              if txt <> "" then #buf sb := !(#buf sb) ^ txt else ()
            val evs = drainPendingPush (pd, false)
          in
            (evs, pd)
          end
      end

  fun finishPush (pd : push_decoder) : (event * SgmlPos.span) list =
    if !(#finished pd) then []
    else
      let
        val () = #finished pd := true
        val cfg = #cfg pd
        val srcOpt = SgmlConfig.sourceNameOf cfg
        val sb = #sb pd
        val () = #pushMode sb := false

        fun startDec (scheme, remBytes) =
          let
            val d0 = Encoding.decoder scheme
            val () = #detectedEncoding (#st pd) := SOME scheme
            val (s, d1) =
              Encoding.decodeChunk (d0, Word8VectorSlice.full (Word8Vector.fromList remBytes))
              handle Encoding.EncodingError {offset, message, ...} =>
                raise SgmlInput.mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                                         {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, [])
          in
            #bomDone pd := true;
            #encDec pd := SOME d1;
            s
          end

        val s1 =
          if not (!(#bomDone pd)) then
            let
              val bs = !(#bomBuf pd)
              val () = #bomBuf pd := []
            in
              startDec (resolveBomScheme (SgmlConfig.encodingOf cfg, bs))
            end
          else ""

        val s2 =
          case !(#encDec pd) of
            SOME d =>
              (Encoding.finishDecode d
               handle Encoding.EncodingError {offset, message, ...} =>
                 raise SgmlInput.mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                                          {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, []))
          | NONE => ""

        val () = #buf sb := !(#buf sb) ^ s1 ^ s2
        val st = #st pd
        val coal = SgmlConfig.coalesceTextOf cfg
        val outRev = ref ([] : (event * SgmlPos.span) list)
        val pChar = #pendingChar pd

        fun flushChar () =
          case !pChar of
            NONE => ()
          | SOME (tsRev, ig, sp) =>
              (pChar := NONE;
               outRev := (Characters {text = String.concat (List.rev tsRev), ignorable = ig}, sp) :: !outRev)

        fun pushEv (ev, sp) =
          if not coal then outRev := (ev, sp) :: !outRev
          else
            case (ev, !pChar) of
              (Characters {text = t2, ignorable = ig2}, SOME (tsRev, ig1, sp1)) =>
                if ig1 = ig2 then pChar := SOME (t2 :: tsRev, ig1, SgmlPos.spanBetween (sp1, sp))
                else (flushChar (); pChar := SOME ([t2], ig2, sp))
            | (Characters {text = t2, ignorable = ig2}, NONE) =>
                pChar := SOME ([t2], ig2, sp)
            | _ => (flushChar (); outRev := (ev, sp) :: !outRev)

        fun pullAll () =
          case nextRaw st of
            NONE => ()
          | SOME ev => (pushEv ev; pullAll ())
      in
        pullAll ();
        flushChar ();
        List.rev (!outRev)
      end

  (* ---- Symmetric syntax-aware streaming writer ---- *)

  type write_options = {
    decl : SgmlDecl.decl,
    writeDecl : bool,
    encoding : Encoding.scheme
  }

  val defaultWriteOptions : write_options = {
    decl = SgmlDecl.basic,
    writeDecl = false,
    encoding = Encoding.Utf8
  }

  type writer = {
    opts : write_options,
    syn : L.compiled_syntax,
    emitStr : string -> unit,
    stack : string list ref,
    sawRoot : bool ref,
    wroteDecl : bool ref
  }

  fun writeErr (code, msg) =
    raise SgmlInput.mkError (SgmlPos.Serialization, code, msg, NONE, SgmlPos.start, [])

  fun writerToSink (opts : write_options) (emitStr : string -> unit) : writer =
    let
      val syn = L.compileSyntax (SgmlDecl.syntaxOf (#decl opts))
      val wrote = ref false
      val () =
        if #writeDecl opts then
          (emitStr (SgmlDecl.toString (#decl opts) ^ "\n"); wrote := true)
        else ()
    in
      {opts = opts, syn = syn, emitStr = emitStr, stack = ref [], sawRoot = ref false, wroteDecl = wrote}
    end

  fun writerToTextStream opts outs =
    writerToSink opts (fn s => TextIO.output (outs, s))

  fun writerToBinStream opts outs =
    writerToSink opts (fn s =>
      let val bv = Encoding.encodeString (#encoding opts, s)
      in BinIO.output (outs, bv)
      end)

  fun escapeText (syn : L.compiled_syntax, s : string) : string =
    let
      val buf = CharBuf.new (String.size s)
      val n = String.size s
      val stago = #stago syn
      val ero = #ero syn
      val msClose = #msc syn ^ #mdc syn
      fun loop i =
        if i >= n then CharBuf.toString buf
        else if L.matchAt (s, i, stago) then
          (CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord (String.sub (stago, 0))) ^ #refc syn);
           loop (i + 1))
        else if L.matchAt (s, i, ero) then
          (CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord (String.sub (ero, 0))) ^ #refc syn);
           loop (i + 1))
        else if L.matchAt (s, i, msClose) then
          (CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord (String.sub (msClose, 0))) ^ #refc syn);
           loop (i + 1))
        else (CharBuf.pushChar (buf, String.sub (s, i)); loop (i + 1))
    in loop 0
    end

  fun escapeAttrVal (syn : L.compiled_syntax, s : string) : string =
    let
      val lit = #lit syn
      val lita = #lita syn
      val useLita = String.isSubstring lit s andalso not (String.isSubstring lita s)
      val q = if useLita then lita else lit
      val buf = CharBuf.new (String.size s + 2)
      val () = CharBuf.pushString (buf, q)
      val n = String.size s
      fun loop i =
        if i >= n then (CharBuf.pushString (buf, q); CharBuf.toString buf)
        else if L.matchAt (s, i, q) then
          (CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord (String.sub (q, 0))) ^ #refc syn);
           loop (i + String.size q))
        else if L.matchAt (s, i, #ero syn) then
          (CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord (String.sub (#ero syn, 0))) ^ #refc syn);
           loop (i + String.size (#ero syn)))
        else if L.matchAt (s, i, #cro syn) then
          (CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord (String.sub (#cro syn, 0))) ^ #refc syn);
           loop (i + 1))
        else
          let val c = String.sub (s, i)
          in
            if c = #"\t" orelse c = #"\n" orelse c = #"\r" then
              CharBuf.pushString (buf, #cro syn ^ Int.toString (Char.ord c) ^ #refc syn)
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
    in loop 0
    end

  fun writeEvent (w : writer, ev : event) : unit =
    let
      val syn = #syn w
      val out = #emitStr w
      fun qExt s = escapeAttrVal (syn, s)
    in
      case ev of
        SgmlDeclEvent d =>
          if not (!(#wroteDecl w)) then
            (out (SgmlDecl.toString d ^ "\n"); #wroteDecl w := true)
          else ()
      | Doctype {name, publicId, systemId, ...} =>
          (out (#mdo syn ^ "DOCTYPE " ^ name);
           (case (publicId, systemId) of
              (SOME p, SOME s) => out (" PUBLIC " ^ qExt p ^ " " ^ qExt s)
            | (SOME p, NONE) => out (" PUBLIC " ^ qExt p)
            | (NONE, SOME s) => out (" SYSTEM " ^ qExt s)
            | (NONE, NONE) => ());
           out (#mdc syn ^ "\n"))
      | Linktype _ => ()
      | StartElement {gi, attributes, empty, ...} =>
          let
            val () = #sawRoot w := true
            val () = out (#stago syn ^ gi)
            val () = List.app (fn a =>
              if #specified a then
                out (" " ^ #name a ^ #vi syn ^ escapeAttrVal (syn, #value a))
              else ()) attributes
            val () = out (#tagc syn)
          in
            if empty then () else #stack w := gi :: !(#stack w)
          end
      | EndElement {gi, omitted, ...} =>
          (case !(#stack w) of
             [] => if omitted then () else writeErr ("UNBALANCED-END", "unmatched EndElement " ^ gi)
           | top :: rest =>
               if top = gi then
                 (#stack w := rest; out (#etago syn ^ gi ^ #tagc syn))
               else if omitted then ()
               else writeErr ("MISMATCH-END", "expected EndElement " ^ top ^ ", got " ^ gi))
      | Characters {text, ...} => out (escapeText (syn, text))
      | Sdata {entityName, ...} => out (#ero syn ^ entityName ^ #refc syn)
      | ExternalDataEntity name => out (#ero syn ^ name ^ #refc syn)
      | SubdocStart name => out (#ero syn ^ name ^ #refc syn)
      | SubdocEnd _ => ()
      | PI data =>
          if String.isSubstring (#pic syn) data then
            writeErr ("BAD-PI", "PI cannot contain '" ^ #pic syn ^ "'")
          else out (#pio syn ^ data ^ #pic syn)
      | Comment data =>
          if String.isSubstring (#com syn) data then
            writeErr ("BAD-COMMENT", "comment cannot contain '" ^ #com syn ^ "'")
          else out (#mdo syn ^ #com syn ^ data ^ #com syn ^ #mdc syn)
      | EntityRefStart _ => ()
      | EntityRefEnd _ => ()
      | MarkedSectionStart _ => ()
      | MarkedSectionEnd => ()
      | UseMap NONE => out (#mdo syn ^ "USEMAP #EMPTY" ^ #mdc syn)
      | UseMap (SOME m) => out (#mdo syn ^ "USEMAP " ^ m ^ #mdc syn)
      | UseLink {linkSet, linkType} =>
          out (#mdo syn ^ "USELINK " ^ Option.getOpt (linkSet, "#INITIAL") ^ " " ^ linkType ^ #mdc syn)
    end

  fun finishWriter (w : writer) : unit =
    if not (!(#sawRoot w)) then
      writeErr ("NO-ROOT", "writer finished without writing a root element")
    else
      case !(#stack w) of
        [] => ()
      | top :: _ => writeErr ("UNCLOSED", "writer finished with unclosed element " ^ top)
end
