(* YAML 1.2.2 / 1.1 streaming LL(1) event parser & official yaml-test-suite
   `.event` format serializer/parser (docs/plans/lib/yaml.md, M3). *)
structure YamlParser =
struct
  type version = {major : int, minor : int}
  type tag_directive = {handleName : string, prefix : string}

  datatype event =
      StreamStart of {encoding : Encoding.scheme}
    | StreamEnd
    | DocumentStart of {
        version : version option,
        tags : tag_directive list,
        implicit : bool
      }
    | DocumentEnd of {implicit : bool}
    | Alias of string
    | Scalar of {
        anchor : string option,
        tag : string option,
        value : string,
        style : YamlSchema.scalar_style,
        chomp : YamlSchema.chomp,
        plainImplicit : bool,
        quotedImplicit : bool
      }
    | SequenceStart of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        implicit : bool
      }
    | SequenceEnd
    | MappingStart of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        implicit : bool
      }
    | MappingEnd
    | Comment of {text : string, inline : bool}

  datatype pstate =
      ParseStreamStart
    | ParseImplicitDocumentStart
    | ParseDocumentStart
    | ParseDocumentContent
    | ParseDocumentEnd
    | ParseBlockNode
    | ParseBlockNodeOrIndentlessSeq
    | ParseFlowNode
    | ParseBlockSeqFirstEntry
    | ParseBlockSeqEntry
    | ParseIndentlessSeqEntry
    | ParseBlockMapFirstKey
    | ParseBlockMapKey
    | ParseBlockMapValue
    | ParseFlowSeqFirstEntry
    | ParseFlowSeqEntry
    | ParseFlowSeqEntryMapKey
    | ParseFlowSeqEntryMapEmptyKey
    | ParseFlowSeqEntryMapValue
    | ParseFlowSeqEntryMapEnd
    | ParseFlowMapFirstKey
    | ParseFlowMapKey
    | ParseFlowMapValue
    | ParseFlowMapEmptyValue
    | ParseEnd

  type state = {
    source : string option,
    maxDocuments : int option,
    docCount : int,
    curState : pstate,
    states : pstate list,
    marks : YamlPos.pos list,
    tagDirectives : (string * string) list,
    docHadExplicitEnd : bool,
    pendingComments : (event * YamlPos.span) list
  }

  type parser = {
    scanner : YamlScanner.scanner,
    pst : state ref
  }

  val defaultTagDirectives : (string * string) list = [
    ("!", "!"),
    ("!!", "tag:yaml.org,2002:")
  ]

  fun initState (cfg : YamlConfig.config) : state = {
    source = YamlConfig.sourceNameOf cfg,
    maxDocuments = #maxDocuments (YamlConfig.limitsOf cfg),
    docCount = 0,
    curState = ParseStreamStart,
    states = [],
    marks = [],
    tagDirectives = defaultTagDirectives,
    docHadExplicitEnd = true,
    pendingComments = []
  }

  fun new (cfg : YamlConfig.config, sc : YamlScanner.scanner) : parser =
    {scanner = sc, pst = ref (initState cfg)}

  fun getState (p : parser) = !(#pst p)
  fun setState (p : parser, st : state) = #pst p := st

  fun parseError (sp : YamlPos.span, cat : YamlPos.error_category, code : string, msg : string) =
    raise YamlPos.YamlError {
      category = cat,
      code = code,
      message = msg,
      span = sp,
      context = NONE
    }

  fun setNext (p : parser, nextSt : pstate) =
    let val s = !(#pst p) in
      #pst p := {
        source = #source s, maxDocuments = #maxDocuments s, docCount = #docCount s,
        curState = nextSt, states = #states s, marks = #marks s,
        tagDirectives = #tagDirectives s, docHadExplicitEnd = #docHadExplicitEnd s,
        pendingComments = #pendingComments s
      }
    end

  fun pushState (p : parser, st : pstate) =
    let val s = !(#pst p) in
      #pst p := {
        source = #source s, maxDocuments = #maxDocuments s, docCount = #docCount s,
        curState = #curState s, states = st :: #states s, marks = #marks s,
        tagDirectives = #tagDirectives s, docHadExplicitEnd = #docHadExplicitEnd s,
        pendingComments = #pendingComments s
      }
    end

  fun popState (p : parser) : pstate =
    let val s = !(#pst p) in
      case #states s of
        st :: rest =>
          (#pst p := {
             source = #source s, maxDocuments = #maxDocuments s, docCount = #docCount s,
             curState = st, states = rest, marks = #marks s,
             tagDirectives = #tagDirectives s, docHadExplicitEnd = #docHadExplicitEnd s,
             pendingComments = #pendingComments s
           };
           st)
      | [] => (setNext (p, ParseEnd); ParseEnd)
    end

  fun pushMark (p : parser, pos : YamlPos.pos) =
    let val s = !(#pst p) in
      #pst p := {
        source = #source s, maxDocuments = #maxDocuments s, docCount = #docCount s,
        curState = #curState s, states = #states s, marks = pos :: #marks s,
        tagDirectives = #tagDirectives s, docHadExplicitEnd = #docHadExplicitEnd s,
        pendingComments = #pendingComments s
      }
    end

  fun popMark (p : parser) : YamlPos.pos =
    let val s = !(#pst p) in
      case #marks s of
        m :: rest =>
          (#pst p := {
             source = #source s, maxDocuments = #maxDocuments s, docCount = #docCount s,
             curState = #curState s, states = #states s, marks = rest,
             tagDirectives = #tagDirectives s, docHadExplicitEnd = #docHadExplicitEnd s,
             pendingComments = #pendingComments s
           };
           m)
      | [] => YamlPos.start
    end

  fun setTagDirectives (p : parser, dirs : (string * string) list, explicitEnd : bool) =
    let val s = !(#pst p) in
      #pst p := {
        source = #source s, maxDocuments = #maxDocuments s, docCount = #docCount s,
        curState = #curState s, states = #states s, marks = #marks s,
        tagDirectives = dirs, docHadExplicitEnd = explicitEnd,
        pendingComments = #pendingComments s
      }
    end

  fun incDocCount (p : parser, sp : YamlPos.span) =
    let
      val s = !(#pst p)
      val next = #docCount s + 1
      val () =
        case #maxDocuments s of
          SOME lim =>
            if next > lim then
              parseError (sp, YamlPos.Limit, "L006",
                          "document count exceeds maxDocuments limit (" ^ Int.toString lim ^ ")")
            else ()
        | NONE => ()
    in
      #pst p := {
        source = #source s, maxDocuments = #maxDocuments s, docCount = next,
        curState = #curState s, states = #states s, marks = #marks s,
        tagDirectives = #tagDirectives s, docHadExplicitEnd = #docHadExplicitEnd s,
        pendingComments = #pendingComments s
      }
    end

  fun enqueueComment (p : parser, ev : event * YamlPos.span) =
    let val s = !(#pst p) in
      #pst p := {
        source = #source s, maxDocuments = #maxDocuments s, docCount = #docCount s,
        curState = #curState s, states = #states s, marks = #marks s,
        tagDirectives = #tagDirectives s, docHadExplicitEnd = #docHadExplicitEnd s,
        pendingComments = #pendingComments s @ [ev]
      }
    end

  fun dequeueComment (p : parser) : (event * YamlPos.span) option =
    let val s = !(#pst p) in
      case #pendingComments s of
        [] => NONE
      | ev :: rest =>
          (#pst p := {
             source = #source s, maxDocuments = #maxDocuments s, docCount = #docCount s,
             curState = #curState s, states = #states s, marks = #marks s,
             tagDirectives = #tagDirectives s, docHadExplicitEnd = #docHadExplicitEnd s,
             pendingComments = rest
           };
           SOME ev)
    end

  fun peekNonComment (p : parser) : YamlScanner.spanned_token =
    let val sc = #scanner p in
      case YamlScanner.peekToken sc of
        (YamlScanner.Comment c, sp) =>
          (ignore (YamlScanner.consumeToken sc);
           enqueueComment (p, (Comment c, sp));
           peekNonComment p)
      | tok => tok
    end

  fun endPointSpan (sp : YamlPos.span) : YamlPos.span =
    {source = #source sp, startPos = #endPos sp, endPos = #endPos sp}

  fun startPointSpan (sp : YamlPos.span) : YamlPos.span =
    {source = #source sp, startPos = #startPos sp, endPos = #startPos sp}

  fun emptyScalarEvent (anchor : string option, tag : string option, sp : YamlPos.span) : event * YamlPos.span =
    let
      val plainImp = case tag of NONE => true | SOME "!" => true | _ => false
    in
      (Scalar {
        anchor = anchor,
        tag = tag,
        value = "",
        style = YamlSchema.Plain,
        chomp = YamlSchema.Clip,
        plainImplicit = plainImp,
        quotedImplicit = false
      }, sp)
    end

  fun emptyScalarAfter (sp : YamlPos.span) : event * YamlPos.span =
    emptyScalarEvent (NONE, NONE, endPointSpan sp)

  fun emptyScalarBefore (sp : YamlPos.span) : event * YamlPos.span =
    emptyScalarEvent (NONE, NONE, startPointSpan sp)

  fun resolveTag (p : parser, handleName : string, suffix : string, sp : YamlPos.span) : string =
    if handleName = "" then suffix (* verbatim !<uri> *)
    else if handleName = "!" andalso suffix = "" then "!" (* non-specific '!' *)
    else
      let
        val dirs = #tagDirectives (!(#pst p))
        fun find [] = NONE
          | find ((h, pref) :: rest) = if h = handleName then SOME pref else find rest
      in
        case find dirs of
          SOME pref => pref ^ suffix
        | NONE => parseError (sp, YamlPos.Tag, "T010", "undefined tag handle '" ^ handleName ^ "'")
      end

  fun processDirectives (p : parser) : version option * tag_directive list =
    let
      val sc = #scanner p
      val verRef = ref (NONE : version option)
      val customTagsRev = ref ([] : tag_directive list)
      val seenHandles = ref ([] : string list)
      fun loop () =
        case #1 (peekNonComment p) of
          YamlScanner.VersionDirective (maj, min) =>
            let val (_, sp) = YamlScanner.consumeToken sc in
              case !verRef of
                SOME _ => parseError (sp, YamlPos.Directive, "D014", "duplicate %YAML directive")
              | NONE => (verRef := SOME {major = maj, minor = min}; loop ())
            end
        | YamlScanner.TagDirective (h, pref) =>
            let val (_, sp) = YamlScanner.consumeToken sc in
              if List.exists (fn x => x = h) (!seenHandles) then
                parseError (sp, YamlPos.Directive, "D015", "duplicate %TAG directive for handle '" ^ h ^ "'")
              else
                (seenHandles := h :: !seenHandles;
                 customTagsRev := {handleName = h, prefix = pref} :: !customTagsRev;
                 loop ())
            end
        | YamlScanner.ReservedDirective _ =>
            (ignore (YamlScanner.consumeToken sc); loop ())
        | _ => ()
      val () = loop ()
      val customTags = List.rev (!customTagsRev)
      val customPairs = List.map (fn {handleName, prefix} => (handleName, prefix)) customTags
      val merged =
        customPairs
        @ List.filter (fn (h, _) => not (List.exists (fn x => x = h) (!seenHandles))) defaultTagDirectives
      val () = setTagDirectives (p, merged, #docHadExplicitEnd (!(#pst p)))
    in
      (!verRef, customTags)
    end

  fun peekSkipComments (p : parser) : (event * YamlPos.span) option =
    let val sc = #scanner p in
      case YamlScanner.peekToken sc of
        (YamlScanner.Comment c, sp) =>
          (ignore (YamlScanner.consumeToken sc); SOME (Comment c, sp))
      | _ => NONE
    end

  fun parseNode (p : parser, isBlock : bool, indentlessSeq : bool) : event * YamlPos.span =
    let
      val sc = #scanner p
      val (tok0, sp0) = peekNonComment p
    in
      case tok0 of
        YamlScanner.Alias name =>
          let val (_, sp) = YamlScanner.consumeToken sc in
            ignore (popState p);
            (Alias name, sp)
          end
      | _ =>
          let
            val anchorRef = ref (NONE : string option)
            val tagRef = ref (NONE : (string * string * YamlPos.span) option)
            val startPosRef = ref (#startPos sp0)
            val endPosRef = ref (#endPos sp0)
            val sawProp = ref false

            fun readProps () =
              case peekNonComment p of
                (YamlScanner.Anchor name, sp) =>
                  (case !anchorRef of
                     SOME _ => parseError (sp, YamlPos.Anchor, "A002", "duplicate anchor on node")
                   | NONE =>
                       (ignore (YamlScanner.consumeToken sc);
                        if not (!sawProp) then startPosRef := #startPos sp else ();
                        sawProp := true;
                        anchorRef := SOME name;
                        endPosRef := #endPos sp;
                        readProps ()))
              | (YamlScanner.Tag (h, suf), sp) =>
                  (case !tagRef of
                     SOME _ => parseError (sp, YamlPos.Tag, "T011", "duplicate tag on node")
                   | NONE =>
                       (ignore (YamlScanner.consumeToken sc);
                        if not (!sawProp) then startPosRef := #startPos sp else ();
                        sawProp := true;
                        tagRef := SOME (h, suf, sp);
                        endPosRef := #endPos sp;
                        readProps ()))
              | _ => ()
            val () = readProps ()

            val resolvedTag =
              case !tagRef of
                NONE => NONE
              | SOME (h, suf, sp) => SOME (resolveTag (p, h, suf, sp))

            val (tok, sp) = peekNonComment p
            val src = #source (!(#pst p))
            val fullSpan =
              if !sawProp then {source = src, startPos = !startPosRef, endPos = #endPos sp}
              else sp
          in
            if indentlessSeq andalso (case tok of YamlScanner.BlockEntry => true | _ => false) then
              let
                val implicit = case resolvedTag of NONE => true | SOME "!" => true | _ => false
              in
                setNext (p, ParseIndentlessSeqEntry);
                (SequenceStart {
                  anchor = !anchorRef,
                  tag = resolvedTag,
                  style = YamlSchema.Block,
                  implicit = implicit
                }, fullSpan)
              end
            else
              case tok of
                YamlScanner.Alias _ =>
                  parseError (sp, YamlPos.Alias, "A003", "alias cannot have anchor or tag properties")
              | YamlScanner.Scalar {value, style, chomp, plainImplicit, quotedImplicit} =>
                  let
                    val (_, ssp) = YamlScanner.consumeToken sc
                    val () = ignore (popState p)
                    val (pImp, qImp) =
                      case resolvedTag of
                        NONE => (plainImplicit, quotedImplicit)
                      | SOME "!" => (false, true)
                      | SOME _ => (false, false)
                    val evSpan =
                      if !sawProp then {source = src, startPos = !startPosRef, endPos = #endPos ssp}
                      else ssp
                  in
                    (Scalar {
                      anchor = !anchorRef,
                      tag = resolvedTag,
                      value = value,
                      style = style,
                      chomp = chomp,
                      plainImplicit = pImp,
                      quotedImplicit = qImp
                    }, evSpan)
                  end
              | YamlScanner.FlowSequenceStart =>
                  let
                    val (_, ssp) = YamlScanner.consumeToken sc
                    val implicit = case resolvedTag of NONE => true | SOME "!" => true | _ => false
                    val evSpan =
                      if !sawProp then {source = src, startPos = !startPosRef, endPos = #endPos ssp}
                      else ssp
                  in
                    setNext (p, ParseFlowSeqFirstEntry);
                    (SequenceStart {
                      anchor = !anchorRef,
                      tag = resolvedTag,
                      style = YamlSchema.Flow,
                      implicit = implicit
                    }, evSpan)
                  end
              | YamlScanner.FlowMappingStart =>
                  let
                    val (_, ssp) = YamlScanner.consumeToken sc
                    val implicit = case resolvedTag of NONE => true | SOME "!" => true | _ => false
                    val evSpan =
                      if !sawProp then {source = src, startPos = !startPosRef, endPos = #endPos ssp}
                      else ssp
                  in
                    setNext (p, ParseFlowMapFirstKey);
                    (MappingStart {
                      anchor = !anchorRef,
                      tag = resolvedTag,
                      style = YamlSchema.Flow,
                      implicit = implicit
                    }, evSpan)
                  end
              | YamlScanner.BlockSequenceStart =>
                  if isBlock then
                    let
                      val (_, ssp) = YamlScanner.consumeToken sc
                      val implicit = case resolvedTag of NONE => true | SOME "!" => true | _ => false
                      val evSpan =
                        if !sawProp then {source = src, startPos = !startPosRef, endPos = #endPos ssp}
                        else ssp
                    in
                      setNext (p, ParseBlockSeqFirstEntry);
                      (SequenceStart {
                        anchor = !anchorRef,
                        tag = resolvedTag,
                        style = YamlSchema.Block,
                        implicit = implicit
                      }, evSpan)
                    end
                  else
                    parseError (sp, YamlPos.Syntax, "Y003", "unexpected block sequence in flow context")
              | YamlScanner.BlockMappingStart =>
                  if isBlock then
                    let
                      val (_, ssp) = YamlScanner.consumeToken sc
                      val implicit = case resolvedTag of NONE => true | SOME "!" => true | _ => false
                      val evSpan =
                        if !sawProp then {source = src, startPos = !startPosRef, endPos = #endPos ssp}
                        else ssp
                    in
                      setNext (p, ParseBlockMapFirstKey);
                      (MappingStart {
                        anchor = !anchorRef,
                        tag = resolvedTag,
                        style = YamlSchema.Block,
                        implicit = implicit
                      }, evSpan)
                    end
                  else
                    parseError (sp, YamlPos.Syntax, "Y004", "unexpected block mapping in flow context")
              | _ =>
                  if !sawProp then
                    let
                      val evSpan = {source = src, startPos = !startPosRef, endPos = !endPosRef}
                    in
                      ignore (popState p);
                      emptyScalarEvent (!anchorRef, resolvedTag, evSpan)
                    end
                  else
                    parseError (sp, YamlPos.Syntax, "Y005", "expected node content")
          end
    end

  fun step (p : parser) : (event * YamlPos.span) option =
    let
      val sc = #scanner p
      val cur = #curState (!(#pst p))
    in
      case dequeueComment p of
        SOME ev => SOME ev
      | NONE =>
          if cur = ParseEnd then NONE
          else
            case peekSkipComments p of
              SOME ev => SOME ev
            | NONE =>
                case cur of
                  ParseEnd => NONE
                | ParseStreamStart =>
                    (case YamlScanner.consumeToken sc of
                       (YamlScanner.StreamStart enc, sp) =>
                         (setNext (p, ParseImplicitDocumentStart);
                          SOME (StreamStart {encoding = enc}, sp))
                     | (_, sp) => parseError (sp, YamlPos.Syntax, "Y006", "expected stream start"))

                | ParseImplicitDocumentStart =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.VersionDirective _ => (setNext (p, ParseDocumentStart); step p)
                      | YamlScanner.TagDirective _ => (setNext (p, ParseDocumentStart); step p)
                      | YamlScanner.ReservedDirective _ => (setNext (p, ParseDocumentStart); step p)
                      | YamlScanner.DocumentStart => (setNext (p, ParseDocumentStart); step p)
                      | YamlScanner.DocumentEnd => (setNext (p, ParseDocumentStart); step p)
                      | YamlScanner.StreamEnd =>
                          let val (_, esp) = YamlScanner.consumeToken sc in
                            setNext (p, ParseEnd);
                            SOME (StreamEnd, esp)
                          end
                      | _ =>
                          (incDocCount (p, sp);
                           setTagDirectives (p, defaultTagDirectives, false);
                           pushState (p, ParseDocumentEnd);
                           setNext (p, ParseBlockNode);
                           SOME (DocumentStart {version = NONE, tags = [], implicit = true}, sp))
                    end

                | ParseDocumentStart =>
                    let
                      (* Skip extra '...' document-end markers between documents *)
                      fun skipExtraEnds () =
                        case peekNonComment p of
                          (YamlScanner.DocumentEnd, _) =>
                            (ignore (YamlScanner.consumeToken sc);
                             setTagDirectives (p, defaultTagDirectives, true);
                             skipExtraEnds ())
                        | _ => ()
                      val () = skipExtraEnds ()
                      val (tok, sp) = peekNonComment p
                      fun handleDirectives () =
                        let
                          val () =
                            if not (#docHadExplicitEnd (!(#pst p))) then
                              parseError (sp, YamlPos.Directive, "D016",
                                          "directive without preceding '...' document end")
                            else ()
                          val (ver, tags) = processDirectives p
                          val (t2, sp2) = peekNonComment p
                        in
                          case t2 of
                            YamlScanner.DocumentStart =>
                              let val (_, dsp) = YamlScanner.consumeToken sc in
                                incDocCount (p, dsp);
                                pushState (p, ParseDocumentEnd);
                                setNext (p, ParseDocumentContent);
                                SOME (DocumentStart {version = ver, tags = tags, implicit = false},
                                      {source = #source sp, startPos = #startPos sp, endPos = #endPos dsp})
                              end
                          | _ => parseError (sp2, YamlPos.Directive, "D017", "expected '---' after directive")
                        end
                    in
                      case tok of
                        YamlScanner.StreamEnd =>
                          let val (_, esp) = YamlScanner.consumeToken sc in
                            setNext (p, ParseEnd);
                            SOME (StreamEnd, esp)
                          end
                      | YamlScanner.VersionDirective _ => handleDirectives ()
                      | YamlScanner.TagDirective _ => handleDirectives ()
                      | YamlScanner.ReservedDirective _ => handleDirectives ()
                      | YamlScanner.DocumentStart =>
                          let val (_, dsp) = YamlScanner.consumeToken sc in
                            incDocCount (p, dsp);
                            setTagDirectives (p, defaultTagDirectives, false);
                            pushState (p, ParseDocumentEnd);
                            setNext (p, ParseDocumentContent);
                            SOME (DocumentStart {version = NONE, tags = [], implicit = false}, dsp)
                          end
                      | _ =>
                          (* Bare document after '...' *)
                          if #docHadExplicitEnd (!(#pst p)) then
                            (incDocCount (p, sp);
                             setTagDirectives (p, defaultTagDirectives, false);
                             pushState (p, ParseDocumentEnd);
                             setNext (p, ParseBlockNode);
                             SOME (DocumentStart {version = NONE, tags = [], implicit = true}, sp))
                          else
                            parseError (sp, YamlPos.Syntax, "Y007", "expected '---' or '...' between documents")
                    end

                | ParseDocumentContent =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.VersionDirective _ =>
                          (ignore (popState p); SOME (emptyScalarBefore sp))
                      | YamlScanner.TagDirective _ =>
                          (ignore (popState p); SOME (emptyScalarBefore sp))
                      | YamlScanner.ReservedDirective _ =>
                          (ignore (popState p); SOME (emptyScalarBefore sp))
                      | YamlScanner.DocumentStart =>
                          (ignore (popState p); SOME (emptyScalarBefore sp))
                      | YamlScanner.DocumentEnd =>
                          (ignore (popState p); SOME (emptyScalarBefore sp))
                      | YamlScanner.StreamEnd =>
                          (ignore (popState p); SOME (emptyScalarBefore sp))
                      | _ => SOME (parseNode (p, true, false))
                    end

                | ParseDocumentEnd =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.DocumentEnd =>
                          let val (_, esp) = YamlScanner.consumeToken sc in
                            setTagDirectives (p, defaultTagDirectives, true);
                            setNext (p, ParseDocumentStart);
                            SOME (DocumentEnd {implicit = false}, esp)
                          end
                      | _ =>
                          (setTagDirectives (p, defaultTagDirectives, false);
                           setNext (p, ParseDocumentStart);
                           SOME (DocumentEnd {implicit = true}, sp))
                    end

                | ParseBlockNode => SOME (parseNode (p, true, false))
                | ParseBlockNodeOrIndentlessSeq => SOME (parseNode (p, true, true))
                | ParseFlowNode => SOME (parseNode (p, false, false))

                | ParseBlockSeqFirstEntry =>
                    let val (_, sp) = peekNonComment p in
                      pushMark (p, #startPos sp);
                      setNext (p, ParseBlockSeqEntry);
                      step p
                    end

                | ParseBlockSeqEntry =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.BlockEntry =>
                          let
                            val (_, bsp) = YamlScanner.consumeToken sc
                            val (nextTok, _) = peekNonComment p
                          in
                            case nextTok of
                              YamlScanner.BlockEntry => SOME (emptyScalarAfter bsp)
                            | YamlScanner.BlockEnd => SOME (emptyScalarAfter bsp)
                            | _ =>
                                (pushState (p, ParseBlockSeqEntry);
                                 SOME (parseNode (p, true, false)))
                          end
                      | YamlScanner.BlockEnd =>
                          let
                            val (_, esp) = YamlScanner.consumeToken sc
                            val _ = popMark p
                          in
                            ignore (popState p);
                            SOME (SequenceEnd, esp)
                          end
                      | _ => parseError (sp, YamlPos.Syntax, "Y008", "expected '-' or end of block sequence")
                    end

                | ParseIndentlessSeqEntry =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.BlockEntry =>
                          let
                            val (_, bsp) = YamlScanner.consumeToken sc
                            val (nextTok, _) = peekNonComment p
                          in
                            case nextTok of
                              YamlScanner.BlockEntry => SOME (emptyScalarAfter bsp)
                            | YamlScanner.Key => SOME (emptyScalarAfter bsp)
                            | YamlScanner.Value => SOME (emptyScalarAfter bsp)
                            | YamlScanner.BlockEnd => SOME (emptyScalarAfter bsp)
                            | _ =>
                                (pushState (p, ParseIndentlessSeqEntry);
                                 SOME (parseNode (p, true, false)))
                          end
                      | _ =>
                          (ignore (popState p);
                           SOME (SequenceEnd, sp))
                    end

                | ParseBlockMapFirstKey =>
                    let val (_, sp) = peekNonComment p in
                      pushMark (p, #startPos sp);
                      setNext (p, ParseBlockMapKey);
                      step p
                    end

                | ParseBlockMapKey =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.Key =>
                          let
                            val (_, ksp) = YamlScanner.consumeToken sc
                            val (nextTok, _) = peekNonComment p
                          in
                            case nextTok of
                              YamlScanner.Key => (setNext (p, ParseBlockMapValue); SOME (emptyScalarAfter ksp))
                            | YamlScanner.Value => (setNext (p, ParseBlockMapValue); SOME (emptyScalarAfter ksp))
                            | YamlScanner.BlockEnd => (setNext (p, ParseBlockMapValue); SOME (emptyScalarAfter ksp))
                            | _ =>
                                (pushState (p, ParseBlockMapValue);
                                 SOME (parseNode (p, true, true)))
                          end
                      | YamlScanner.Value =>
                          (setNext (p, ParseBlockMapValue);
                           SOME (emptyScalarBefore sp))
                      | YamlScanner.BlockEnd =>
                          let
                            val (_, esp) = YamlScanner.consumeToken sc
                            val _ = popMark p
                          in
                            ignore (popState p);
                            SOME (MappingEnd, esp)
                          end
                      | _ => parseError (sp, YamlPos.Syntax, "Y009", "expected mapping key or end of block mapping")
                    end

                | ParseBlockMapValue =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.Value =>
                          let
                            val (_, vsp) = YamlScanner.consumeToken sc
                            val (nextTok, _) = peekNonComment p
                          in
                            case nextTok of
                              YamlScanner.Key => (setNext (p, ParseBlockMapKey); SOME (emptyScalarAfter vsp))
                            | YamlScanner.Value => (setNext (p, ParseBlockMapKey); SOME (emptyScalarAfter vsp))
                            | YamlScanner.BlockEnd => (setNext (p, ParseBlockMapKey); SOME (emptyScalarAfter vsp))
                            | _ =>
                                (pushState (p, ParseBlockMapKey);
                                 SOME (parseNode (p, true, true)))
                          end
                      | _ =>
                          (setNext (p, ParseBlockMapKey);
                           SOME (emptyScalarBefore sp))
                    end

                | ParseFlowSeqFirstEntry =>
                    let val (_, sp) = peekNonComment p in
                      pushMark (p, #startPos sp);
                      setNext (p, ParseFlowSeqEntry);
                      let val (tok, _) = peekNonComment p in
                        case tok of
                          YamlScanner.FlowSequenceEnd =>
                            let val (_, esp) = YamlScanner.consumeToken sc in
                              ignore (popMark p);
                              ignore (popState p);
                              SOME (SequenceEnd, esp)
                            end
                        | YamlScanner.Key =>
                            (setNext (p, ParseFlowSeqEntryMapKey);
                             SOME (MappingStart {
                               anchor = NONE, tag = NONE,
                               style = YamlSchema.Flow, implicit = true
                             }, sp))
                        | YamlScanner.Value =>
                            (setNext (p, ParseFlowSeqEntryMapEmptyKey);
                             SOME (MappingStart {
                               anchor = NONE, tag = NONE,
                               style = YamlSchema.Flow, implicit = true
                             }, sp))
                        | _ =>
                            (pushState (p, ParseFlowSeqEntry);
                             SOME (parseNode (p, false, false)))
                      end
                    end

                | ParseFlowSeqEntry =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.FlowSequenceEnd =>
                          let val (_, esp) = YamlScanner.consumeToken sc in
                            ignore (popMark p);
                            ignore (popState p);
                            SOME (SequenceEnd, esp)
                          end
                      | YamlScanner.FlowEntry =>
                          let
                            val _ = YamlScanner.consumeToken sc
                            val (nextTok, nsp) = peekNonComment p
                          in
                            case nextTok of
                              YamlScanner.FlowSequenceEnd =>
                                let val (_, esp) = YamlScanner.consumeToken sc in
                                  ignore (popMark p);
                                  ignore (popState p);
                                  SOME (SequenceEnd, esp)
                                end
                            | YamlScanner.Key =>
                                (setNext (p, ParseFlowSeqEntryMapKey);
                                 SOME (MappingStart {
                                   anchor = NONE, tag = NONE,
                                   style = YamlSchema.Flow, implicit = true
                                 }, nsp))
                            | YamlScanner.Value =>
                                (setNext (p, ParseFlowSeqEntryMapEmptyKey);
                                 SOME (MappingStart {
                                   anchor = NONE, tag = NONE,
                                   style = YamlSchema.Flow, implicit = true
                                 }, nsp))
                            | _ =>
                                (pushState (p, ParseFlowSeqEntry);
                                 SOME (parseNode (p, false, false)))
                          end
                      | _ => parseError (sp, YamlPos.Syntax, "Y010", "expected ',' or ']' in flow sequence")
                    end

                | ParseFlowSeqEntryMapKey =>
                    let
                      val (_, ksp) = YamlScanner.consumeToken sc (* consume Key *)
                      val (nextTok, _) = peekNonComment p
                    in
                      case nextTok of
                        YamlScanner.Value => (setNext (p, ParseFlowSeqEntryMapValue); SOME (emptyScalarAfter ksp))
                      | YamlScanner.FlowEntry => (setNext (p, ParseFlowSeqEntryMapValue); SOME (emptyScalarAfter ksp))
                      | YamlScanner.FlowSequenceEnd => (setNext (p, ParseFlowSeqEntryMapValue); SOME (emptyScalarAfter ksp))
                      | _ =>
                          (pushState (p, ParseFlowSeqEntryMapValue);
                           SOME (parseNode (p, false, false)))
                    end

                | ParseFlowSeqEntryMapEmptyKey =>
                    let val (_, sp) = peekNonComment p in
                      setNext (p, ParseFlowSeqEntryMapValue);
                      SOME (emptyScalarBefore sp)
                    end

                | ParseFlowSeqEntryMapValue =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.Value =>
                          let
                            val (_, vsp) = YamlScanner.consumeToken sc
                            val (nextTok, _) = peekNonComment p
                          in
                            case nextTok of
                              YamlScanner.FlowEntry => (setNext (p, ParseFlowSeqEntryMapEnd); SOME (emptyScalarAfter vsp))
                            | YamlScanner.FlowSequenceEnd => (setNext (p, ParseFlowSeqEntryMapEnd); SOME (emptyScalarAfter vsp))
                            | _ =>
                                (pushState (p, ParseFlowSeqEntryMapEnd);
                                 SOME (parseNode (p, false, false)))
                          end
                      | _ =>
                          (setNext (p, ParseFlowSeqEntryMapEnd);
                           SOME (emptyScalarBefore sp))
                    end

                | ParseFlowSeqEntryMapEnd =>
                    let val (_, sp) = peekNonComment p in
                      setNext (p, ParseFlowSeqEntry);
                      SOME (MappingEnd, sp)
                    end

                | ParseFlowMapFirstKey =>
                    let val (_, sp) = peekNonComment p in
                      pushMark (p, #startPos sp);
                      setNext (p, ParseFlowMapKey);
                      let val (tok, _) = peekNonComment p in
                        case tok of
                          YamlScanner.FlowMappingEnd =>
                            let val (_, esp) = YamlScanner.consumeToken sc in
                              ignore (popMark p);
                              ignore (popState p);
                              SOME (MappingEnd, esp)
                            end
                        | YamlScanner.Key =>
                            let
                              val (_, ksp) = YamlScanner.consumeToken sc
                              val (nt, _) = peekNonComment p
                            in
                              case nt of
                                YamlScanner.Value => (setNext (p, ParseFlowMapValue); SOME (emptyScalarAfter ksp))
                              | YamlScanner.FlowEntry => (setNext (p, ParseFlowMapValue); SOME (emptyScalarAfter ksp))
                              | YamlScanner.FlowMappingEnd => (setNext (p, ParseFlowMapValue); SOME (emptyScalarAfter ksp))
                              | _ => (pushState (p, ParseFlowMapValue); SOME (parseNode (p, false, false)))
                            end
                        | YamlScanner.Value =>
                            (setNext (p, ParseFlowMapValue); SOME (emptyScalarBefore sp))
                        | _ =>
                            (pushState (p, ParseFlowMapEmptyValue);
                             SOME (parseNode (p, false, false)))
                      end
                    end

                | ParseFlowMapKey =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.FlowMappingEnd =>
                          let val (_, esp) = YamlScanner.consumeToken sc in
                            ignore (popMark p);
                            ignore (popState p);
                            SOME (MappingEnd, esp)
                          end
                      | YamlScanner.FlowEntry =>
                          let
                            val _ = YamlScanner.consumeToken sc
                            val (nextTok, nsp) = peekNonComment p
                          in
                            case nextTok of
                              YamlScanner.FlowMappingEnd =>
                                let val (_, esp) = YamlScanner.consumeToken sc in
                                  ignore (popMark p);
                                  ignore (popState p);
                                  SOME (MappingEnd, esp)
                                end
                            | YamlScanner.Key =>
                                let
                                  val (_, ksp) = YamlScanner.consumeToken sc
                                  val (nt, _) = peekNonComment p
                                in
                                  case nt of
                                    YamlScanner.Value => (setNext (p, ParseFlowMapValue); SOME (emptyScalarAfter ksp))
                                  | YamlScanner.FlowEntry => (setNext (p, ParseFlowMapValue); SOME (emptyScalarAfter ksp))
                                  | YamlScanner.FlowMappingEnd => (setNext (p, ParseFlowMapValue); SOME (emptyScalarAfter ksp))
                                  | _ => (pushState (p, ParseFlowMapValue); SOME (parseNode (p, false, false)))
                                end
                            | YamlScanner.Value =>
                                (setNext (p, ParseFlowMapValue); SOME (emptyScalarBefore nsp))
                            | _ =>
                                (pushState (p, ParseFlowMapEmptyValue);
                                 SOME (parseNode (p, false, false)))
                          end
                      | _ => parseError (sp, YamlPos.Syntax, "Y011", "expected ',' or '}' in flow mapping")
                    end

                | ParseFlowMapValue =>
                    let val (tok, sp) = peekNonComment p in
                      case tok of
                        YamlScanner.Value =>
                          let
                            val (_, vsp) = YamlScanner.consumeToken sc
                            val (nt, _) = peekNonComment p
                          in
                            case nt of
                              YamlScanner.FlowEntry => (setNext (p, ParseFlowMapKey); SOME (emptyScalarAfter vsp))
                            | YamlScanner.FlowMappingEnd => (setNext (p, ParseFlowMapKey); SOME (emptyScalarAfter vsp))
                            | _ => (pushState (p, ParseFlowMapKey); SOME (parseNode (p, false, false)))
                          end
                      | _ =>
                          (setNext (p, ParseFlowMapKey);
                           SOME (emptyScalarBefore sp))
                    end

                | ParseFlowMapEmptyValue =>
                    let val (_, sp) = peekNonComment p in
                      setNext (p, ParseFlowMapKey);
                      SOME (emptyScalarBefore sp)
                    end
    end

  (* ---- Official yaml-test-suite `.event` format encoder & parser ---- *)

  fun escapeTestEventValue (s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString cb
        else
          let val c = String.sub (s, i) in
            (case c of
               #"\\" => CharBuf.pushString (cb, "\\\\")
             | #"\n" => CharBuf.pushString (cb, "\\n")
             | #"\r" => CharBuf.pushString (cb, "\\r")
             | #"\t" => CharBuf.pushString (cb, "\\t")
             | #"\008" => CharBuf.pushString (cb, "\\b")
             | #"\000" => CharBuf.pushString (cb, "\\0")
             | _ => CharBuf.pushChar (cb, c));
            loop (i + 1)
          end
    in
      loop 0
    end

  fun unescapeTestEventValue (s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString cb
        else if String.sub (s, i) = #"\\" andalso i + 1 < n then
          let val c = String.sub (s, i + 1) in
            (case c of
               #"\\" => CharBuf.pushChar (cb, #"\\")
             | #"n" => CharBuf.pushChar (cb, #"\n")
             | #"r" => CharBuf.pushChar (cb, #"\r")
             | #"t" => CharBuf.pushChar (cb, #"\t")
             | #"b" => CharBuf.pushChar (cb, #"\008")
             | #"0" => CharBuf.pushChar (cb, #"\000")
             | _ => (CharBuf.pushChar (cb, #"\\"); CharBuf.pushChar (cb, c)));
            loop (i + 2)
          end
        else (CharBuf.pushChar (cb, String.sub (s, i)); loop (i + 1))
    in
      loop 0
    end

  fun propsSuffix (anchor : string option, tag : string option) : string =
    (case anchor of SOME a => " &" ^ a | NONE => "")
    ^ (case tag of SOME t => " <" ^ t ^ ">" | NONE => "")

  fun toTestEvents (evs : event list) : string =
    let
      val cb = CharBuf.new 128
      fun emitLine line = (CharBuf.pushString (cb, line); CharBuf.pushChar (cb, #"\n"))
      fun one ev =
        case ev of
          StreamStart _ => emitLine "+STR"
        | StreamEnd => emitLine "-STR"
        | DocumentStart {implicit, ...} =>
            emitLine (if implicit then "+DOC" else "+DOC ---")
        | DocumentEnd {implicit} =>
            emitLine (if implicit then "-DOC" else "-DOC ...")
        | SequenceStart {anchor, tag, style, ...} =>
            let val flow = case style of YamlSchema.Flow => " []" | YamlSchema.Block => "" in
              emitLine ("+SEQ" ^ flow ^ propsSuffix (anchor, tag))
            end
        | SequenceEnd => emitLine "-SEQ"
        | MappingStart {anchor, tag, style, ...} =>
            let val flow = case style of YamlSchema.Flow => " {}" | YamlSchema.Block => "" in
              emitLine ("+MAP" ^ flow ^ propsSuffix (anchor, tag))
            end
        | MappingEnd => emitLine "-MAP"
        | Alias name => emitLine ("=ALI *" ^ name)
        | Scalar {anchor, tag, value, style, ...} =>
            let
              val ind =
                case style of
                  YamlSchema.Plain => ":"
                | YamlSchema.SingleQuoted => "'"
                | YamlSchema.DoubleQuoted => "\""
                | YamlSchema.Literal => "|"
                | YamlSchema.Folded => ">"
            in
              emitLine ("=VAL" ^ propsSuffix (anchor, tag) ^ " " ^ ind ^ escapeTestEventValue value)
            end
        | Comment _ => ()
    in
      List.app one evs;
      CharBuf.toString cb
    end

  fun parseTestEvents (text : string) : event list =
    let
      val rawLines = String.fields (fn c => c = #"\n") text
      fun stripCr s =
        if String.size s > 0 andalso String.sub (s, String.size s - 1) = #"\r" then
          String.substring (s, 0, String.size s - 1)
        else s
      fun parseProps (rest : string) : string option * string option * string =
        let
          fun skipSp s =
            if String.size s > 0 andalso String.sub (s, 0) = #" " then
              skipSp (String.extract (s, 1, NONE))
            else s
          val s0 = skipSp rest
          val (anc, s1) =
            if String.size s0 > 0 andalso String.sub (s0, 0) = #"&" then
              let
                fun findSp i =
                  if i >= String.size s0 orelse String.sub (s0, i) = #" " then i
                  else findSp (i + 1)
                val k = findSp 1
              in
                (SOME (String.substring (s0, 1, k - 1)), skipSp (String.extract (s0, k, NONE)))
              end
            else (NONE, s0)
          val (tag, s2) =
            if String.size s1 > 0 andalso String.sub (s1, 0) = #"<" then
              let
                fun findGt i =
                  if i >= String.size s1 then i
                  else if String.sub (s1, i) = #">" then i
                  else findGt (i + 1)
                val k = findGt 1
              in
                if k < String.size s1 then
                  (SOME (String.substring (s1, 1, k - 1)), skipSp (String.extract (s1, k + 1, NONE)))
                else
                  parseError (YamlPos.emptySpan, YamlPos.Syntax, "E101", "unterminated tag in test.event")
              end
            else (NONE, s1)
        in
          (anc, tag, s2)
        end

      fun parseLine (lineNo, raw, acc) =
        let
          val line = stripCr raw
          val p : YamlPos.pos = {byteOffset = IntInf.fromInt 0, bitOffset = 0, line = lineNo, column = 1}
          val sp = {source = NONE, startPos = p, endPos = p}
        in
          if String.size line = 0 then acc
          else if line = "+STR" then StreamStart {encoding = Encoding.Utf8} :: acc
          else if line = "-STR" then StreamEnd :: acc
          else if line = "+DOC" then DocumentStart {version = NONE, tags = [], implicit = true} :: acc
          else if line = "+DOC ---" then DocumentStart {version = NONE, tags = [], implicit = false} :: acc
          else if line = "-DOC" then DocumentEnd {implicit = true} :: acc
          else if line = "-DOC ..." then DocumentEnd {implicit = false} :: acc
          else if line = "-SEQ" then SequenceEnd :: acc
          else if line = "-MAP" then MappingEnd :: acc
          else if String.isPrefix "+SEQ" line then
            let
              val tail = String.extract (line, 4, NONE)
              val (style, rest) =
                if String.isPrefix " []" tail then (YamlSchema.Flow, String.extract (tail, 3, NONE))
                else (YamlSchema.Block, tail)
              val (anc, tag, _) = parseProps rest
              val imp = case tag of NONE => true | SOME "!" => true | _ => false
            in
              SequenceStart {anchor = anc, tag = tag, style = style, implicit = imp} :: acc
            end
          else if String.isPrefix "+MAP" line then
            let
              val tail = String.extract (line, 4, NONE)
              val (style, rest) =
                if String.isPrefix " {}" tail then (YamlSchema.Flow, String.extract (tail, 3, NONE))
                else (YamlSchema.Block, tail)
              val (anc, tag, _) = parseProps rest
              val imp = case tag of NONE => true | SOME "!" => true | _ => false
            in
              MappingStart {anchor = anc, tag = tag, style = style, implicit = imp} :: acc
            end
          else if String.isPrefix "=ALI *" line then
            Alias (String.extract (line, 6, NONE)) :: acc
          else if String.isPrefix "=VAL" line then
            let
              val tail = String.extract (line, 4, NONE)
              val (anc, tag, rest) = parseProps tail
            in
              if String.size rest = 0 then
                parseError (sp, YamlPos.Syntax, "E102", "missing scalar style in =VAL line")
              else
                let
                  val style =
                    case String.sub (rest, 0) of
                      #":" => YamlSchema.Plain
                    | #"'" => YamlSchema.SingleQuoted
                    | #"\"" => YamlSchema.DoubleQuoted
                    | #"|" => YamlSchema.Literal
                    | #">" => YamlSchema.Folded
                    | _ => parseError (sp, YamlPos.Syntax, "E103", "invalid scalar style in =VAL line")
                  val value = unescapeTestEventValue (String.extract (rest, 1, NONE))
                  val (pImp, qImp) =
                    case tag of
                      NONE =>
                        (case style of YamlSchema.Plain => (true, false) | _ => (false, true))
                    | SOME "!" => (false, true)
                    | SOME _ => (false, false)
                in
                  Scalar {
                    anchor = anc, tag = tag, value = value, style = style,
                    chomp = YamlSchema.Clip, plainImplicit = pImp, quotedImplicit = qImp
                  } :: acc
                end
            end
          else
            parseError (sp, YamlPos.Syntax, "E104", "unrecognized test.event line: " ^ line)
        end

      fun loop (_, [], acc) = List.rev acc
        | loop (n, l :: ls, acc) = loop (n + 1, ls, parseLine (n, l, acc))
    in
      loop (1, rawLines, [])
    end
end
