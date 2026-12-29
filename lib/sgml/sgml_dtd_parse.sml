(* Full ISO 8879 DTD & LPD (Link Process Definition) parser with parameter
   entity expansion stack, marked sections, SHORTREF/USEMAP, RANK, DATATAG,
   #ALL/#IMPLICIT/#NOTATION attlists, and Clause 13.2 CAPACITY accounting. *)
structure SgmlDtdParse =
struct
  structure M = SgmlModel
  structure L = SgmlLexer

  type ent_frame = {
    name : string,
    src : string,
    idx : int,
    baseUri : string option
  }

  type parse_env = {
    cfg : SgmlConfig.config,
    decl : SgmlDecl.decl,
    syn : L.compiled_syntax,
    frames : ent_frame list ref,
    expansions : int ref,
    expandedBytes : int ref,
    elements : M.element_decl StringMap.map ref,
    models : M.compiled_model StringMap.map ref,
    dataTags : (string * string list) list StringMap.map ref,
    rankStems : (string * string) list StringMap.map ref,
    attlists : M.attr_decl list StringMap.map ref,
    allAttlist : M.attr_decl list ref,
    implicitAttlist : M.attr_decl list ref,
    generalEntities : M.entity_decl StringMap.map ref,
    parameterEntities : M.entity_decl StringMap.map ref,
    defaultEntity : M.entity_decl option ref,
    notations : M.notation_decl StringMap.map ref,
    notationAttrs : M.attr_decl list StringMap.map ref,
    shortrefMaps : M.shortref_map StringMap.map ref,
    useMaps : string StringMap.map ref,
    linktypes : M.linktype_decl StringMap.map ref,
    capElem : int ref,
    capEnt : int ref,
    capEntCh : int ref,
    capAtt : int ref,
    capAttCh : int ref,
    capGrp : int ref,
    capNot : int ref,
    capMap : int ref,
    capLk : int ref,
    entityInventory : ({
      name : string,
      kind : SgmlConfig.entity_kind,
      publicId : string option,
      systemId : string option,
      encoding : Encoding.scheme option,
      notation : string option,
      dataAttrs : (string * string) list
    }) list ref
  }

  fun dtdErr (env : parse_env, cat, code, msg) =
    let
      val stack = List.map #name (!(#frames env))
      val srcOpt = case !(#frames env) of f :: _ => SOME (#name f) | [] => NONE
      val off = case !(#frames env) of f :: _ => #idx f | [] => 0
    in
      raise SgmlPos.SgmlError {
        category = cat,
        code = code,
        message = msg,
        span = SgmlPos.spanAt (srcOpt, {byteOffset = IntInf.fromInt off, bitOffset = 0, line = 1, column = 1}),
        context =
          case stack of
            [] => NONE
          | xs => SOME ("entities: " ^ String.concatWith " -> " xs)
      }
    end

  fun checkLimit (env : parse_env, limOpt : int option, cur : int, code : string, msg : string) =
    case limOpt of
      SOME lim => if cur > lim then dtdErr (env, SgmlPos.Limit, code, msg) else ()
    | NONE => ()

  fun popEmptyFrames (env : parse_env) =
    case !(#frames env) of
      [] => ()
    | f :: rest =>
        if #idx f >= String.size (#src f) then
          (#frames env := rest; popEmptyFrames env)
        else ()

  fun isEof (env : parse_env) : bool =
    (popEmptyFrames env; null (!(#frames env)))

  fun peekChar (env : parse_env) : char option =
    (popEmptyFrames env;
     case !(#frames env) of
       [] => NONE
     | f :: _ => SOME (String.sub (#src f, #idx f)))

  fun bumpChar (env : parse_env) : char option =
    (popEmptyFrames env;
     case !(#frames env) of
       [] => NONE
     | {name, src, idx, baseUri} :: rest =>
         (#frames env := {name = name, src = src, idx = idx + 1, baseUri = baseUri} :: rest;
          SOME (String.sub (src, idx))))

  fun matchHere (env : parse_env, pat : string) : bool =
    (popEmptyFrames env;
     case !(#frames env) of
       [] => false
     | f :: _ => L.matchAt (#src f, #idx f, pat))

  fun consumeMatch (env : parse_env, pat : string) : bool =
    if matchHere (env, pat) then
      (case !(#frames env) of
         {name, src, idx, baseUri} :: rest =>
           (#frames env := {name = name, src = src, idx = idx + String.size pat, baseUri = baseUri} :: rest;
            true)
       | [] => false)
    else false

  fun pushEntityFrame (env : parse_env, name : string, src : string, baseUri : string option) =
    let
      val lims = SgmlConfig.limitsOf (#cfg env)
      val curFrames = !(#frames env)
      val srcLen = String.size src
      val () =
        if List.exists (fn f => #name f = name) curFrames then
          dtdErr (env, SgmlPos.Entity, "ENTITY-CYCLE", "recursive parameter entity %" ^ name ^ ";")
        else ()
      val () = checkLimit (env, #maxEntityDepth lims, length curFrames + 1,
                           "MAX-ENTITY-DEPTH", "parameter entity nesting depth exceeded")
      val () = #expansions env := !(#expansions env) + 1
      val () = checkLimit (env, #maxEntityExpansions lims, !(#expansions env),
                           "MAX-ENTITY-EXPANSIONS", "parameter entity expansion count exceeded")
      val () =
        case #maxExpandedBytes lims of
          SOME lim =>
            if srcLen > lim - !(#expandedBytes env) then
              dtdErr (env, SgmlPos.Limit, "MAX-EXPANDED-BYTES",
                      "parameter entity expanded byte limit exceeded")
            else #expandedBytes env := !(#expandedBytes env) + srcLen
        | NONE => #expandedBytes env := !(#expandedBytes env) + srcLen
    in
      #frames env := {name = name, src = src, idx = 0, baseUri = baseUri} :: curFrames
    end

  fun currentBaseUri (env : parse_env) : string option =
    case !(#frames env) of
      f :: _ =>
        (case #baseUri f of
           SOME u => SOME u
         | NONE => SgmlConfig.baseUriOf (#cfg env))
    | [] => SgmlConfig.baseUriOf (#cfg env)

  fun expandParameterEntity (env : parse_env, rawName : string) : unit =
    let
      val syn = #syn env
      val feat = SgmlDecl.featuresOf (#decl env)
      val () =
        if #entitiesRef feat = SgmlDecl.EntRefNone then
          dtdErr (env, SgmlPos.Entity, "ENT-REF-NONE",
                  "entity references forbidden by ENTITIES REF NONE: %" ^ rawName ^ ";")
        else ()
      val name = L.foldEntity (syn, rawName)
    in
      case StringMap.find (!(#parameterEntities env), name) of
        NONE =>
          dtdErr (env, SgmlPos.Entity, "UNDEF-PE", "undeclared parameter entity %" ^ rawName ^ ";")
      | SOME edecl =>
          (case #value edecl of
             M.InternalEntity {text, ...} =>
               pushEntityFrame (env, "%" ^ name, text, currentBaseUri env)
           | M.ExternalEntity {extId = {publicId, systemId}, ...} =>
               let
                 val () =
                   if #entitiesRef feat = SgmlDecl.EntRefInternal then
                     dtdErr (env, SgmlPos.Entity, "ENT-REF-INTERNAL",
                             "external entity references forbidden by ENTITIES REF INTERNAL: %" ^ name ^ ";")
                   else ()
                 val req = {
                   kind = SgmlConfig.ParameterEntity,
                   name = SOME name,
                   publicId = publicId,
                   systemId = systemId,
                   baseUri = currentBaseUri env
                 }
               in
                 case SgmlInput.fetchExternal (#cfg env, req) of
                   SOME (txt, encOpt, resolvedSys) =>
                     (#entityInventory env := {
                        name = "%" ^ name, kind = SgmlConfig.ParameterEntity,
                        publicId = publicId, systemId = resolvedSys,
                        encoding = encOpt, notation = NONE, dataAttrs = []
                      } :: !(#entityInventory env);
                      pushEntityFrame (env, "%" ^ name, txt, resolvedSys))
                 | NONE =>
                     (* Under `Deny`, explicitly fail on external PE fetch when DTD needs it. *)
                     dtdErr (env, SgmlPos.Entity, "EXT-PE-DENIED",
                             "could not resolve external parameter entity %" ^ name ^ ";")
               end)
    end

  fun tryReadPer (env : parse_env) : bool =
    let val syn = #syn env
    in
      if matchHere (env, #pero syn) then
        case !(#frames env) of
          {name, src, idx, baseUri} :: rest =>
            let
              val afterPero = idx + String.size (#pero syn)
            in
              case L.scanName (syn, src, afterPero) of
                SOME (nm, j) =>
                  let
                    val j' =
                      if L.matchAt (src, j, #refc syn) then j + String.size (#refc syn)
                      else if j < String.size src andalso
                              (String.sub (src, j) = #"\n" orelse String.sub (src, j) = #"\r") then
                        if String.sub (src, j) = #"\r" andalso j + 1 < String.size src
                           andalso String.sub (src, j + 1) = #"\n" then j + 2
                        else j + 1
                      else j
                  in
                    #frames env := {name = name, src = src, idx = j', baseUri = baseUri} :: rest;
                    expandParameterEntity (env, nm);
                    true
                  end
              | NONE => false
            end
        | [] => false
      else false
    end

  fun skipCommentInline (env : parse_env) : bool =
    let val syn = #syn env
    in
      if consumeMatch (env, #com syn) then
        let
          fun loop () =
            if isEof env then dtdErr (env, SgmlPos.Dtd, "UNCLOSED-COM", "unterminated -- comment in DTD")
            else if consumeMatch (env, #com syn) then ()
            else (ignore (bumpChar env); loop ())
        in (loop (); true)
        end
      else false
    end

  (* Skip DTD separator whitespace, parameter entity refs, and inline `-- ... --` comments. *)
  fun skipDs (env : parse_env, allowComments : bool) : unit =
    let
      val syn = #syn env
      fun loop () =
        (popEmptyFrames env;
         case !(#frames env) of
           [] => ()
         | {src, idx, ...} :: _ =>
             let val (cp, w) = Utf8.next (src, idx)
             in
               if L.isSChar (syn, cp) then
                 (case !(#frames env) of
                    {name, src = s, idx = i, baseUri} :: rest =>
                      (#frames env := {name = name, src = s, idx = i + w, baseUri = baseUri} :: rest;
                       loop ())
                  | [] => ())
               else if tryReadPer env then loop ()
               else if allowComments andalso skipCommentInline env then loop ()
               else ()
             end)
    in
      loop ()
    end

  (* Read a parameter literal ("..." or '...') expanding %pe; and &#n; references. *)
  fun readParamLiteral (env : parse_env, expandPe : bool) : string =
    let
      val syn = #syn env
      val lims = SgmlConfig.limitsOf (#cfg env)
      val qDelim =
        if consumeMatch (env, #lit syn) then #lit syn
        else if consumeMatch (env, #lita syn) then #lita syn
        else dtdErr (env, SgmlPos.Dtd, "EXPECT-LIT", "expected quoted literal in DTD")
      val startDepth = length (!(#frames env))
      val buf = CharBuf.new 32
      fun checkTok () =
        checkLimit (env, #maxTokenBytes lims, CharBuf.length buf, "MAX-TOKEN", "DTD literal exceeds maxTokenBytes")
      fun loop () =
        (popEmptyFrames env;
         if null (!(#frames env)) then
           dtdErr (env, SgmlPos.Dtd, "UNCLOSED-LIT", "unterminated literal in DTD")
         else if length (!(#frames env)) = startDepth andalso consumeMatch (env, qDelim) then
           CharBuf.toString buf
         else if expandPe andalso tryReadPer env then
           loop ()
         else if matchHere (env, #cro syn) then
           (case !(#frames env) of
              {name, src, idx, baseUri} :: rest =>
                let
                  val afterCro = idx + String.size (#cro syn)
                  val (isHex, startDig) =
                    case #hcro syn of
                      SOME h =>
                        if L.matchAt (src, idx, h) then (true, idx + String.size h)
                        else (false, afterCro)
                    | NONE => (false, afterCro)
                in
                  case L.parseCharRef (syn, src, startDig, isHex) of
                    SOME (cp, j) =>
                      (#frames env := {name = name, src = src, idx = j, baseUri = baseUri} :: rest;
                       if Utf8.isScalar cp then CharBuf.pushString (buf, Utf8.encode cp)
                       else dtdErr (env, SgmlPos.Lexical, "BAD-CHARREF",
                                    "invalid character reference code in DTD literal");
                       checkTok ();
                       loop ())
                  | NONE =>
                      (ignore (bumpChar env);
                       CharBuf.pushChar (buf, String.sub (src, idx));
                       checkTok ();
                       loop ())
                end
            | [] => CharBuf.toString buf)
         else
           case bumpChar env of
             SOME c => (CharBuf.pushChar (buf, c); checkTok (); loop ())
           | NONE => dtdErr (env, SgmlPos.Dtd, "UNCLOSED-LIT", "unterminated literal in DTD"))
    in
      loop ()
    end

  fun readName (env : parse_env) : string =
    let val syn = #syn env
    in
      skipDs (env, true);
      case !(#frames env) of
        [] => dtdErr (env, SgmlPos.Dtd, "EOF", "unexpected EOF expecting name in DTD")
      | {name, src, idx, baseUri} :: rest =>
          (case L.scanName (syn, src, idx) of
             SOME (nm, j) =>
               (#frames env := {name = name, src = src, idx = j, baseUri = baseUri} :: rest;
                nm)
           | NONE => dtdErr (env, SgmlPos.Dtd, "EXPECT-NAME", "expected name in DTD"))
    end

  fun readNmToken (env : parse_env) : string =
    let val syn = #syn env
    in
      skipDs (env, true);
      case !(#frames env) of
        [] => dtdErr (env, SgmlPos.Dtd, "EOF", "unexpected EOF expecting name token in DTD")
      | {name, src, idx, baseUri} :: rest =>
          (case L.scanNmToken (syn, src, idx) of
             SOME (nm, j) =>
               (#frames env := {name = name, src = src, idx = j, baseUri = baseUri} :: rest;
                nm)
           | NONE => dtdErr (env, SgmlPos.Dtd, "EXPECT-NMTOKEN", "expected name token in DTD"))
    end

  fun readRniKeyword (env : parse_env) : string option =
    let val syn = #syn env
    in
      skipDs (env, true);
      if consumeMatch (env, #rni syn) then
        SOME (L.canonReserved (syn, readName env))
      else NONE
    end

  (* Read a single name or parenthesized name group `(a | b | c)` (also
     supporting RANK stems `(h 1 | h 2)` returning `(gi, rankStemOpt, rankSuffixOpt)`). *)
  fun readElementNames (env : parse_env) : (string * string option * string option) list =
    let
      val syn = #syn env
      fun readOptionalRankSuffix () =
        (skipDs (env, true);
         case !(#frames env) of
           {src, idx, ...} :: _ =>
             if #rank (SgmlDecl.featuresOf (#decl env)) andalso
                idx < String.size src andalso Ascii.isDigit (String.sub (src, idx)) then
               SOME (readNmToken env)
             else NONE
         | [] => NONE)
      fun readOneRanked () =
        let
          val nm = L.foldGeneral (syn, readName env)
        in
          case readOptionalRankSuffix () of
            SOME suf => (nm ^ suf, SOME nm, SOME suf)
          | NONE => (nm, NONE, NONE)
        end
    in
      skipDs (env, true);
      if consumeMatch (env, #grpo syn) then
        let
          fun loop acc =
            let
              val () = skipDs (env, true)
              val item = readOneRanked ()
              val () = skipDs (env, true)
            in
              if consumeMatch (env, #orDelim syn) orelse
                 consumeMatch (env, #seq syn) orelse
                 consumeMatch (env, #andDelim syn) then
                loop (item :: acc)
              else if consumeMatch (env, #grpc syn) then
                let val base = List.rev (item :: acc)
                in
                  (* ISO 8879 Clause 11.2.1 [120] ranked group: `(h | s) 1` *)
                  case readOptionalRankSuffix () of
                    SOME suf => List.map (fn (nm, _, _) => (nm ^ suf, SOME nm, SOME suf)) base
                  | NONE => base
                end
              else
                dtdErr (env, SgmlPos.Dtd, "NAME-GROUP", "expected connector or ')' in name group")
            end
        in loop []
        end
      else [readOneRanked ()]
    end

  fun readNameOrTokenGroup (env : parse_env, allowNmTokens : bool) : string list =
    let val syn = #syn env
    in
      skipDs (env, true);
      if consumeMatch (env, #grpo syn) then
        let
          fun loop acc =
            let
              val () = skipDs (env, true)
              val tok = L.foldGeneral (syn, if allowNmTokens then readNmToken env else readName env)
              val () = skipDs (env, true)
            in
              if consumeMatch (env, #orDelim syn) orelse
                 consumeMatch (env, #seq syn) orelse
                 consumeMatch (env, #andDelim syn) then
                loop (tok :: acc)
              else if consumeMatch (env, #grpc syn) then
                List.rev (tok :: acc)
              else
                dtdErr (env, SgmlPos.Dtd, "TOKEN-GROUP", "expected separator or ')' in token group")
            end
        in loop []
        end
      else [L.foldGeneral (syn, if allowNmTokens then readNmToken env else readName env)]
    end

  fun readContentModel (env : parse_env, depth : int) : M.content_particle =
    let
      val syn = #syn env
      fun applyOcc p =
        if consumeMatch (env, #opt syn) then M.OptCp p
        else if consumeMatch (env, #rep syn) then M.StarCp p
        else if matchHere (env, #plus syn) andalso not (matchHere (env, #plus syn ^ #grpo syn)) then
          (ignore (consumeMatch (env, #plus syn)); M.PlusCp p)
        else p

      fun readAtom d =
        let
          val () =
            if d > 128 then dtdErr (env, SgmlPos.Limit, "MODEL-DEPTH", "content model group nesting too deep")
            else ()
        in
        (skipDs (env, true);
         if consumeMatch (env, #grpo syn) then
           let
             val () = #capGrp env := !(#capGrp env) + 1
             val first = readAtom (d + 1)
             fun loop (connOpt : string option, acc) =
               let
                 val () = skipDs (env, true)
               in
                 if consumeMatch (env, #grpc syn) then
                   let
                     val items = List.rev acc
                     val grp =
                       case (connOpt, items) of
                         (_, [single]) => single
                       | (SOME "SEQ", xs) => M.SeqCp xs
                       | (SOME "OR", xs) => M.ChoiceCp xs
                       | (SOME "AND", xs) => M.AndCp xs
                       | _ => M.SeqCp items
                   in applyOcc grp
                   end
                 else
                   let
                     val thisConn =
                       if consumeMatch (env, #seq syn) then "SEQ"
                       else if consumeMatch (env, #orDelim syn) then "OR"
                       else if consumeMatch (env, #andDelim syn) then "AND"
                       else dtdErr (env, SgmlPos.Dtd, "MODEL-CONN", "expected connector (',' | '|' | '&') or ')' in content model")
                     val () =
                       case connOpt of
                         NONE => ()
                       | SOME prev =>
                           if prev = thisConn then ()
                           else dtdErr (env, SgmlPos.Dtd, "MIXED-CONN", "cannot mix connectors in one content-model group")
                     val nextItem = readAtom (d + 1)
                   in
                     loop (SOME thisConn, nextItem :: acc)
                   end
               end
           in
             loop (NONE, [first])
           end
         else if consumeMatch (env, #dtgo syn) then
           (* DATATAG group: `[ gi , ( "t1" | "t2" ) ]` per ISO 8879 Clause 11.2.4.1 *)
           let
             val () = skipDs (env, true)
             val gi = L.foldGeneral (syn, readName env)
             val () = skipDs (env, true)
             val _ = consumeMatch (env, #seq syn)
             val () = skipDs (env, true)
             val templates =
               if consumeMatch (env, #grpo syn) then
                 let
                   fun readT acc =
                     let
                       val () = skipDs (env, true)
                       val t = readParamLiteral (env, true)
                       val () = skipDs (env, true)
                     in
                       if consumeMatch (env, #orDelim syn) then readT (t :: acc)
                       else if consumeMatch (env, #grpc syn) then List.rev (t :: acc)
                       else dtdErr (env, SgmlPos.Dtd, "DATATAG", "expected '|' or ')' in data tag template group")
                     end
                 in readT []
                 end
               else [readParamLiteral (env, true)]
             val () = skipDs (env, true)
             val () =
               if consumeMatch (env, #dtgc syn) then ()
               else dtdErr (env, SgmlPos.Dtd, "DATATAG", "expected ']' closing data tag group")
           in
             applyOcc (M.DataTagCp {gi = gi, templates = templates})
           end
         else if consumeMatch (env, #rni syn) then
           let val kw = L.canonReserved (syn, readName env)
           in
             if kw = "PCDATA" then applyOcc M.PcDataCp
             else dtdErr (env, SgmlPos.Dtd, "MODEL-RNI", "unexpected #" ^ kw ^ " in content model")
           end
         else
           let val gi = L.foldGeneral (syn, readName env)
           in applyOcc (M.NameCp gi)
           end)
        end
    in
      readAtom depth
    end

  fun parseElementDecl (env : parse_env) : unit =
    let
      val syn = #syn env
      val names = readElementNames env
      val () = skipDs (env, true)
      (* Optional tag minimization indicators (`-` or `O`) *)
      fun readTagMin () =
        let
          val () = skipDs (env, true)
        in
          if consumeMatch (env, #minus syn) then SOME M.RequiredTag
          else
            case !(#frames env) of
              {name, src, idx, baseUri} :: rest =>
                (case L.scanName (syn, src, idx) of
                   SOME (w, j) =>
                     if L.canonReserved (syn, w) = "O" then
                       (#frames env := {name = name, src = src, idx = j, baseUri = baseUri} :: rest;
                        SOME M.OmissibleTag)
                     else NONE
                 | NONE => NONE)
            | [] => NONE
        end
      val (startMin, endMin) =
        case readTagMin () of
          SOME sm =>
            (case readTagMin () of
               SOME em => (sm, em)
             | NONE => dtdErr (env, SgmlPos.Dtd, "TAG-MIN", "expected end-tag minimization indicator"))
        | NONE => (M.RequiredTag, M.RequiredTag)

      val () = skipDs (env, true)
      val contentSpec =
        if matchHere (env, #grpo syn) then
          let
            val model = readContentModel (env, 0)
            fun readExclIncl (inclAcc, exclAcc) =
              let val () = skipDs (env, true)
              in
                if consumeMatch (env, #plus syn) then
                  readExclIncl (inclAcc @ readNameOrTokenGroup (env, false), exclAcc)
                else if matchHere (env, #minus syn) andalso not (matchHere (env, #com syn)) then
                  (ignore (consumeMatch (env, #minus syn));
                   readExclIncl (inclAcc, exclAcc @ readNameOrTokenGroup (env, false)))
                else (inclAcc, exclAcc)
              end
            val (inclusions, exclusions) = readExclIncl ([], [])
          in
            M.ModelSpec {model = model, inclusions = inclusions, exclusions = exclusions}
          end
        else
          let val kw = L.canonReserved (syn, readName env)
          in
            if kw = "EMPTY" then M.EmptySpec
            else if kw = "ANY" then M.AnySpec
            else if kw = "CDATA" then M.CDataSpec
            else if kw = "RCDATA" then M.RCDataSpec
            else dtdErr (env, SgmlPos.Dtd, "CONTENT-KW", "invalid declared content keyword " ^ kw)
          end

      val () = skipDs (env, true)
      val () =
        if consumeMatch (env, #mdc syn) then ()
        else dtdErr (env, SgmlPos.Dtd, "EXPECT-MDC", "expected '>' closing ELEMENT declaration")

      val maxStates = #maxDtdStates (SgmlConfig.limitsOf (#cfg env))
      val compiledOpt =
        case contentSpec of
          M.ModelSpec {model, ...} =>
            (case M.compileModel (maxStates, model) of
               M.ModelOk cm => SOME (cm, M.collectDataTags model)
             | M.ModelAmbiguous tok =>
                 dtdErr (env, SgmlPos.Dtd, "AMBIG-MODEL",
                         "ambiguous content model (ISO 8879 11.2.4.3) on token " ^ tok)
             | M.ModelTooLarge n =>
                 dtdErr (env, SgmlPos.Limit, "MAX-DTD-STATES",
                         "content model size " ^ Int.toString n ^ " exceeds maxDtdStates"))
        | _ => NONE

      fun register (gi, stemOpt, sufOpt) =
        if StringMap.member (!(#elements env), gi) then ()
        else
          let
            val decl : M.element_decl = {
              gi = gi, rankStem = stemOpt, rankSuffix = sufOpt,
              startMin = startMin, endMin = endMin, content = contentSpec
            }
          in
            #capElem env := !(#capElem env) + 1;
            #elements env := StringMap.insert (!(#elements env), gi, decl);
            (case compiledOpt of
               SOME (cm, dts) =>
                 (#models env := StringMap.insert (!(#models env), gi, cm);
                  if null dts then ()
                  else #dataTags env := StringMap.insert (!(#dataTags env), gi, dts))
             | NONE => ());
            (case (stemOpt, sufOpt) of
               (SOME st, SOME sf) =>
                 let
                   val prev = Option.getOpt (StringMap.find (!(#rankStems env), st), [])
                 in #rankStems env := StringMap.insert (!(#rankStems env), st, prev @ [(gi, sf)])
                 end
             | _ => ())
          end
    in
      List.app register names
    end

  fun mergeAttlists (existing : M.attr_decl list, added : M.attr_decl list) : M.attr_decl list =
    let
      val seen0 =
        List.foldl (fn (a : M.attr_decl, s) => StringSet.add (s, #name a)) StringSet.empty existing
      fun loop ([], _, accRev) = existing @ List.rev accRev
        | loop (a :: rest, seen, accRev) =
            if StringSet.member (seen, #name a) then loop (rest, seen, accRev)
            else loop (rest, StringSet.add (seen, #name a), a :: accRev)
    in
      if null added then existing
      else if null existing then loop (added, StringSet.empty, [])
      else loop (added, seen0, [])
    end

  fun parseAttlistDecl (env : parse_env) : unit =
    let
      val syn = #syn env
      datatype target =
          ElemTargets of string list
        | NotationTargets of string list
        | AllTarget
        | ImplicitTarget

      val () = skipDs (env, true)
      val tgt =
        case readRniKeyword env of
          SOME "NOTATION" => NotationTargets (readNameOrTokenGroup (env, false))
        | SOME "ALL" => AllTarget
        | SOME "IMPLICIT" => ImplicitTarget
        | SOME kw => dtdErr (env, SgmlPos.Dtd, "ATTLIST-TGT", "unexpected #" ^ kw ^ " in ATTLIST")
        | NONE => ElemTargets (readNameOrTokenGroup (env, false))

      fun readAttrs acc =
        let val () = skipDs (env, true)
        in
          if consumeMatch (env, #mdc syn) then List.rev acc
          else
            let
              val aname = L.foldGeneral (syn, readName env)
              val () = skipDs (env, true)
              val atype =
                if matchHere (env, #grpo syn) then
                  M.NameTokenGroup (readNameOrTokenGroup (env, true))
                else
                  let val kw = L.canonReserved (syn, readName env)
                  in
                    case kw of
                      "CDATA" => M.CData
                    | "ENTITY" => M.Entity
                    | "ENTITIES" => M.Entities
                    | "ID" => M.Id
                    | "IDREF" => M.IdRef
                    | "IDREFS" => M.IdRefs
                    | "NAME" => M.Name
                    | "NAMES" => M.Names
                    | "NMTOKEN" => M.Nmtoken
                    | "NMTOKENS" => M.Nmtokens
                    | "NUMBER" => M.Number
                    | "NUMBERS" => M.Numbers
                    | "NUTOKEN" => M.Nutoken
                    | "NUTOKENS" => M.Nutokens
                    | "NOTATION" => M.NotationAttr (readNameOrTokenGroup (env, false))
                    | "DATA" => M.DataNotation (L.foldGeneral (syn, readName env))
                    | _ => dtdErr (env, SgmlPos.Dtd, "ATTR-TYPE", "unknown attribute type " ^ kw)
                  end
              val () = skipDs (env, true)
              val defDecl =
                case readRniKeyword env of
                  SOME "REQUIRED" => M.Required
                | SOME "IMPLIED" => M.Implied
                | SOME "CURRENT" => M.Current
                | SOME "CONREF" => M.ConRef
                | SOME "FIXED" =>
                    let
                      val () = skipDs (env, true)
                      val v =
                        if matchHere (env, #lit syn) orelse matchHere (env, #lita syn) then
                          readParamLiteral (env, false)
                        else readNmToken env
                    in M.Fixed v
                    end
                | SOME kw => dtdErr (env, SgmlPos.Dtd, "ATTR-DEF", "unexpected #" ^ kw ^ " in attribute default")
                | NONE =>
                    let
                      val v =
                        if matchHere (env, #lit syn) orelse matchHere (env, #lita syn) then
                          readParamLiteral (env, false)
                        else readNmToken env
                    in M.Default v
                    end
              val adecl : M.attr_decl = {name = aname, attrType = atype, default = defDecl}
            in
              #capAtt env := !(#capAtt env) + 1;
              #capAttCh env := !(#capAttCh env) + String.size aname;
              readAttrs (adecl :: acc)
            end
        end

      val attrs = readAttrs []
    in
      case tgt of
        ElemTargets gis =>
          List.app (fn gi =>
            let val cur = Option.getOpt (StringMap.find (!(#attlists env), gi), [])
            in #attlists env := StringMap.insert (!(#attlists env), gi, mergeAttlists (cur, attrs))
            end) gis
      | NotationTargets nms =>
          List.app (fn nm =>
            let val cur = Option.getOpt (StringMap.find (!(#notationAttrs env), nm), [])
            in #notationAttrs env := StringMap.insert (!(#notationAttrs env), nm, mergeAttlists (cur, attrs))
            end) nms
      | AllTarget => #allAttlist env := mergeAttlists (!(#allAttlist env), attrs)
      | ImplicitTarget => #implicitAttlist env := mergeAttlists (!(#implicitAttlist env), attrs)
    end

  fun parseExternalId (env : parse_env) : M.external_id =
    let
      val syn = #syn env
      val kw = L.canonReserved (syn, readName env)
    in
      if kw = "PUBLIC" then
        let
          val () = skipDs (env, true)
          val pub = readParamLiteral (env, false)
          val () =
            if #formal (SgmlDecl.featuresOf (#decl env)) andalso not (isSome (SgmlCatalog.parseFpi pub)) then
              dtdErr (env, SgmlPos.Dtd, "BAD-FPI", "invalid Formal Public Identifier: " ^ pub)
            else ()
          val () = skipDs (env, true)
          val sysOpt =
            if matchHere (env, #lit syn) orelse matchHere (env, #lita syn) then
              SOME (readParamLiteral (env, false))
            else NONE
        in {publicId = SOME pub, systemId = sysOpt}
        end
      else if kw = "SYSTEM" then
        let
          val () = skipDs (env, true)
          val sysOpt =
            if matchHere (env, #lit syn) orelse matchHere (env, #lita syn) then
              SOME (readParamLiteral (env, false))
            else NONE
        in {publicId = NONE, systemId = sysOpt}
        end
      else dtdErr (env, SgmlPos.Dtd, "EXT-ID", "expected PUBLIC or SYSTEM, got " ^ kw)
    end

  fun parseEntityDecl (env : parse_env) : unit =
    let
      val syn = #syn env
      val () = skipDs (env, true)
      val isParam =
        if matchHere (env, #pero syn) then
          (case !(#frames env) of
             {src, idx, ...} :: _ =>
               let
                 val after = idx + String.size (#pero syn)
               in
                 if after < String.size src andalso L.isSChar (syn, Char.ord (String.sub (src, after))) then
                   (ignore (consumeMatch (env, #pero syn)); true)
                 else false
               end
           | [] => false)
        else false

      val () = skipDs (env, true)
      val (isDef, ename) =
        case readRniKeyword env of
          SOME "DEFAULT" => (true, "#DEFAULT")
        | SOME kw => dtdErr (env, SgmlPos.Dtd, "ENT-NAME", "unexpected #" ^ kw ^ " in ENTITY declaration")
        | NONE => (false, L.foldEntity (syn, readName env))

      val () = skipDs (env, true)
      val value =
        if matchHere (env, #lit syn) orelse matchHere (env, #lita syn) then
          M.InternalEntity {kind = M.GeneralText, text = readParamLiteral (env, true)}
        else
          let
            val kw = L.canonReserved (syn, readName env)
            fun readIntKind k =
              (skipDs (env, true);
               M.InternalEntity {kind = k, text = readParamLiteral (env, true)})
          in
            case kw of
              "CDATA" => readIntKind M.CDataEntity
            | "SDATA" => readIntKind M.SDataEntity
            | "PI" => readIntKind M.PIEntity
            | "STARTTAG" => readIntKind M.StartTagEntity
            | "ENDTAG" => readIntKind M.EndTagEntity
            | "MS" => readIntKind M.MSEntity
            | "MD" => readIntKind M.MDEntity
            | "PUBLIC" =>
                let
                  val () = skipDs (env, true)
                  val pub = readParamLiteral (env, false)
                  val () =
                    if #formal (SgmlDecl.featuresOf (#decl env)) andalso not (isSome (SgmlCatalog.parseFpi pub)) then
                      dtdErr (env, SgmlPos.Dtd, "BAD-FPI", "invalid Formal Public Identifier: " ^ pub)
                    else ()
                  val () = skipDs (env, true)
                  val sysOpt =
                    if matchHere (env, #lit syn) orelse matchHere (env, #lita syn) then
                      SOME (readParamLiteral (env, false))
                    else NONE
                  val () = skipDs (env, true)
                  val (ekind, dataAttrs) = parseExtEntitySuffix env
                in M.ExternalEntity {extId = {publicId = SOME pub, systemId = sysOpt},
                                     kind = ekind, dataAttrs = dataAttrs}
                end
            | "SYSTEM" =>
                let
                  val () = skipDs (env, true)
                  val sysOpt =
                    if matchHere (env, #lit syn) orelse matchHere (env, #lita syn) then
                      SOME (readParamLiteral (env, false))
                    else NONE
                  val () = skipDs (env, true)
                  val (ekind, dataAttrs) = parseExtEntitySuffix env
                in M.ExternalEntity {extId = {publicId = NONE, systemId = sysOpt},
                                     kind = ekind, dataAttrs = dataAttrs}
                end
            | _ => dtdErr (env, SgmlPos.Dtd, "ENT-VAL", "unexpected keyword " ^ kw ^ " in ENTITY declaration")
          end

      val () = skipDs (env, true)
      val () =
        if consumeMatch (env, #mdc syn) then ()
        else dtdErr (env, SgmlPos.Dtd, "EXPECT-MDC", "expected '>' closing ENTITY declaration")

      val edecl : M.entity_decl = {
        name = ename, isParameter = isParam, isDefault = isDef, value = value
      }
      val () = #capEnt env := !(#capEnt env) + 1
      val () =
        case value of
          M.InternalEntity {text, ...} => #capEntCh env := !(#capEntCh env) + String.size text
        | _ => ()
    in
      if isDef then
        (case !(#defaultEntity env) of
           NONE => #defaultEntity env := SOME edecl
         | SOME _ => ())
      else if isParam then
        (* First declaration wins per ISO 8879 Clause 10.5. *)
        if StringMap.member (!(#parameterEntities env), ename) then ()
        else #parameterEntities env := StringMap.insert (!(#parameterEntities env), ename, edecl)
      else
        if StringMap.member (!(#generalEntities env), ename) then ()
        else #generalEntities env := StringMap.insert (!(#generalEntities env), ename, edecl)
    end

  and parseExtEntitySuffix (env : parse_env) : M.external_entity_kind * (string * string) list =
    let
      val syn = #syn env
      fun readDataAttrs () =
        (skipDs (env, true);
         if consumeMatch (env, #dso syn) then
           let
             fun loop acc =
               (skipDs (env, true);
                if consumeMatch (env, #dsc syn) then List.rev acc
                else
                  let
                    val k = L.foldGeneral (syn, readName env)
                    val () = skipDs (env, true)
                    val _ = consumeMatch (env, #vi syn)
                    val () = skipDs (env, true)
                    val v =
                      if matchHere (env, #lit syn) orelse matchHere (env, #lita syn) then
                        readParamLiteral (env, false)
                      else readNmToken env
                  in loop ((k, v) :: acc)
                  end)
           in loop []
           end
         else [])
    in
      if matchHere (env, #mdc syn) then (M.ParsedExternal, [])
      else
        let val kw = L.canonReserved (syn, readName env)
        in
          case kw of
            "SUBDOC" => (M.SubdocExternal, [])
          | "NDATA" =>
              let val notn = L.foldGeneral (syn, readName env)
              in (M.NDataExternal notn, readDataAttrs ())
              end
          | "CDATA" =>
              let val notn = L.foldGeneral (syn, readName env)
              in (M.CDataExternal notn, readDataAttrs ())
              end
          | "SDATA" =>
              let val notn = L.foldGeneral (syn, readName env)
              in (M.SDataExternal notn, readDataAttrs ())
              end
          | _ => dtdErr (env, SgmlPos.Dtd, "EXT-ENT-KIND", "unexpected external entity keyword " ^ kw)
        end
    end

  fun parseNotationDecl (env : parse_env) : unit =
    let
      val syn = #syn env
      val nm = L.foldGeneral (syn, readName env)
      val () = skipDs (env, true)
      val {publicId, systemId} = parseExternalId env
      val () = skipDs (env, true)
      val () =
        if consumeMatch (env, #mdc syn) then ()
        else dtdErr (env, SgmlPos.Dtd, "EXPECT-MDC", "expected '>' closing NOTATION declaration")
      val () = #capNot env := !(#capNot env) + 1
    in
      if StringMap.member (!(#notations env), nm) then ()
      else
        #notations env := StringMap.insert (!(#notations env), nm, {
          name = nm, publicId = publicId, systemId = systemId, dataAttrDecls = []
        })
    end

  fun parseShortrefDecl (env : parse_env) : unit =
    let
      val syn = #syn env
      val mapName = L.foldGeneral (syn, readName env)
      fun loop acc =
        (skipDs (env, true);
         if consumeMatch (env, #mdc syn) then List.rev acc
         else
           let
             val delim = readParamLiteral (env, false)
             val () = skipDs (env, true)
             val entName = L.foldEntity (syn, readName env)
           in loop ((delim, entName) :: acc)
           end)
      (* Pre-sort longest-first for greedy shortref matching in instance content. *)
      val mappings =
        ListSort.sort (fn ((a, _), (b, _)) => Int.compare (String.size b, String.size a)) (loop [])
      val () = #capMap env := !(#capMap env) + 1
    in
      #shortrefMaps env := StringMap.insert (!(#shortrefMaps env), mapName, {
        name = mapName, mappings = mappings
      })
    end

  fun parseUsemapDecl (env : parse_env) : unit =
    let
      val syn = #syn env
      val () = skipDs (env, true)
      val mapName =
        case readRniKeyword env of
          SOME "EMPTY" => "#EMPTY"
        | SOME kw => dtdErr (env, SgmlPos.Dtd, "USEMAP", "unexpected #" ^ kw ^ " in USEMAP")
        | NONE => L.foldGeneral (syn, readName env)
      val gis = readNameOrTokenGroup (env, false)
      val () = skipDs (env, true)
      val () =
        if consumeMatch (env, #mdc syn) then ()
        else dtdErr (env, SgmlPos.Dtd, "EXPECT-MDC", "expected '>' closing USEMAP declaration")
    in
      List.app (fn gi =>
        #useMaps env := StringMap.insert (!(#useMaps env), gi, mapName)) gis
    end

  fun parseMarkedSectionDtd (env : parse_env, stopAtDsc : bool, msDepth : int) : unit =
    let
      val syn = #syn env
      val maxMs = Option.getOpt (#maxElementDepth (SgmlConfig.limitsOf (#cfg env)), 256)
      val () =
        if msDepth >= maxMs then
          dtdErr (env, SgmlPos.Limit, "MAX-MS-DEPTH", "marked section nesting depth exceeded in DTD")
        else ()
      fun isValidStatusKw k =
        k = "INCLUDE" orelse k = "IGNORE" orelse k = "CDATA" orelse k = "RCDATA" orelse k = "TEMP"
      (* Collect status keywords (`INCLUDE`, `IGNORE`, `CDATA`, `RCDATA`, `TEMP`),
         expanding %pe; references! Precedence: IGNORE > CDATA > RCDATA > INCLUDE/TEMP. *)
      fun readStatus acc =
        (skipDs (env, false);
         if consumeMatch (env, #dso syn) then acc
         else
           let
             val kw = L.canonReserved (syn, readName env)
             val () =
               if isValidStatusKw kw then ()
               else dtdErr (env, SgmlPos.Dtd, "MS-STATUS", "invalid marked section status keyword: " ^ kw)
           in readStatus (kw :: acc)
           end)
      val kws = readStatus []
      val isIgnore = List.exists (fn k => k = "IGNORE") kws
      fun skipIgnored depth =
        if isEof env then
          dtdErr (env, SgmlPos.Dtd, "UNCLOSED-MS", "unterminated IGNORE marked section in DTD")
        else if consumeMatch (env, #mdo syn ^ #dso syn) then
          skipIgnored (depth + 1)
        else if consumeMatch (env, #msc syn ^ #mdc syn) then
          if depth <= 1 then () else skipIgnored (depth - 1)
        else
          (ignore (bumpChar env); skipIgnored depth)
    in
      if isIgnore then skipIgnored 1
      else parseDeclarationsDepth (env, stopAtDsc, true, msDepth + 1)
    end

  and parseDeclarationsDepth (env : parse_env, stopAtDsc : bool, stopAtMsEnd : bool, msDepth : int) : unit =
    let
      val syn = #syn env
      fun loop () =
        let val () = skipDs (env, false)
        in
          if isEof env then
            if stopAtMsEnd then
              dtdErr (env, SgmlPos.Dtd, "UNCLOSED-MS", "unterminated INCLUDE marked section in DTD")
            else ()
          else if stopAtMsEnd andalso consumeMatch (env, #msc syn ^ #mdc syn) then ()
          else if stopAtDsc andalso matchHere (env, #dsc syn) then ()
          else if consumeMatch (env, #pio syn) then
            let
              fun skipPi () =
                if isEof env then dtdErr (env, SgmlPos.Dtd, "UNCLOSED-PI", "unterminated PI in DTD")
                else if consumeMatch (env, #pic syn) then ()
                else (ignore (bumpChar env); skipPi ())
            in (skipPi (); loop ())
            end
          else if consumeMatch (env, #mdo syn) then
            if consumeMatch (env, #dso syn) then
              (parseMarkedSectionDtd (env, stopAtDsc, msDepth); loop ())
            else if consumeMatch (env, #mdc syn) then
              loop () (* Empty comment declaration `<!>` *)
            else if matchHere (env, #com syn) then
              let
                fun skipComDecl () =
                  (skipDs (env, true);
                   if consumeMatch (env, #mdc syn) then ()
                   else dtdErr (env, SgmlPos.Dtd, "COM-DECL", "invalid comment declaration in DTD"))
              in (skipComDecl (); loop ())
              end
            else
              let val kw = L.canonReserved (syn, readName env)
              in
                (case kw of
                   "ELEMENT" => parseElementDecl env
                 | "ATTLIST" => parseAttlistDecl env
                 | "ENTITY" => parseEntityDecl env
                 | "NOTATION" => parseNotationDecl env
                 | "SHORTREF" => parseShortrefDecl env
                 | "USEMAP" => parseUsemapDecl env
                 | "LINK" => ignore (parseLinkRuleDecl env)
                 | "IDLINK" => ignore (parseLinkRuleDecl env)
                 | "USELINK" =>
                     let
                       fun skipToMdc () =
                         (skipDs (env, true);
                          if consumeMatch (env, #mdc syn) then ()
                          else if isEof env then dtdErr (env, SgmlPos.Dtd, "EOF", "unterminated USELINK")
                          else (ignore (bumpChar env); skipToMdc ()))
                     in skipToMdc ()
                     end
                 | _ => dtdErr (env, SgmlPos.Dtd, "UNKNOWN-DECL", "unknown DTD declaration <!" ^ kw));
                loop ()
              end
          else
            dtdErr (env, SgmlPos.Dtd, "DTD-SYNTAX", "unexpected character in DTD subset")
        end
    in
      loop ()
    end

  and parseDeclarations (env : parse_env, stopAtDsc : bool, stopAtMsEnd : bool) : unit =
    parseDeclarationsDepth (env, stopAtDsc, stopAtMsEnd, 0)

  and parseLinkRuleDecl (env : parse_env) : (string * M.link_rule list) =
    let
      val syn = #syn env
      val setName =
        (skipDs (env, true);
         case readRniKeyword env of
           SOME kw => "#" ^ kw
         | NONE => L.foldGeneral (syn, readName env))
      fun readRules acc =
        (skipDs (env, true);
         if consumeMatch (env, #mdc syn) then List.rev acc
         else
           let
             val srcGi = L.foldGeneral (syn, readName env)
             val () = skipDs (env, true)
             val attrs =
               if consumeMatch (env, #dso syn) then
                 let
                   fun readAs aacc =
                     (skipDs (env, true);
                      if consumeMatch (env, #dsc syn) then List.rev aacc
                      else
                        let
                          val an = L.foldGeneral (syn, readName env)
                          val () = skipDs (env, true)
                          val _ = consumeMatch (env, #vi syn)
                          val () = skipDs (env, true)
                          val av =
                            if matchHere (env, #lit syn) orelse matchHere (env, #lita syn) then
                              readParamLiteral (env, false)
                            else readNmToken env
                        in readAs ((an, av) :: aacc)
                        end)
                 in readAs []
                 end
               else []
             val () = skipDs (env, true)
             val resGi =
               if matchHere (env, #mdc syn) then NONE
               else if matchHere (env, #rni syn) then
                 (case readRniKeyword env of
                    SOME "IMPLIED" => NONE
                  | SOME "USELINK" => NONE
                  | SOME "POSTLINK" => NONE
                  | _ => NONE)
               else
                 let
                   (* In explicit link, a result GI follows; in implicit link,
                      next token is another source GI unless inside explicit LPD. *)
                   val w = L.foldGeneral (syn, readName env)
                 in SOME w
                 end
             val rule : M.link_rule = {
               sourceGi = srcGi, resultGi = resGi,
               linkAttrs = attrs, postLinkSet = NONE
             }
           in
             #capLk env := !(#capLk env) + 1;
             readRules (rule :: acc)
           end)
    in
      (setName, readRules [])
    end

  fun parseLinktypeDecl (env : parse_env) : M.linktype_decl =
    let
      val syn = #syn env
      val lname = L.foldGeneral (syn, readName env)
      val () = skipDs (env, true)
      val kindKw = L.canonReserved (syn, readName env)
      val kind =
        if kindKw = "SIMPLE" then
          (skipDs (env, true); ignore (readRniKeyword env); M.SimpleLink)
        else if kindKw = "IMPLICIT" then
          let
            val () = skipDs (env, true)
            val src = L.foldGeneral (syn, readName env)
            val () = skipDs (env, true)
            val _ = readRniKeyword env (* #IMPLIED *)
          in M.ImplicitLink {sourceDoctype = src}
          end
        else if kindKw = "EXPLICIT" then
          let
            val () = skipDs (env, true)
            val src = L.foldGeneral (syn, readName env)
            val () = skipDs (env, true)
            val res = L.foldGeneral (syn, readName env)
          in M.ExplicitLink {sourceDoctype = src, resultDoctype = res}
          end
        else
          (* Shorthand `<!LINKTYPE name src #IMPLIED [...]>` -> implicit *)
          (skipDs (env, true);
           case readRniKeyword env of
             SOME "IMPLIED" => M.ImplicitLink {sourceDoctype = kindKw}
           | _ => M.ExplicitLink {sourceDoctype = kindKw, resultDoctype = L.foldGeneral (syn, readName env)})

      val () = skipDs (env, true)
      (* Optional external LPD subset *)
      val extOpt =
        if matchHere (env, #dso syn) orelse matchHere (env, #mdc syn) then NONE
        else SOME (parseExternalId env)

      val linkSetsRev = ref ([] : (string * M.link_rule list) list)
      val idLinksRev = ref ([] : (string * M.link_rule list) list)
      val attlistsRev = ref ([] : (string * M.attr_decl list) list)

      fun readLinkAttrsInline () =
        (skipDs (env, true);
         if consumeMatch (env, #dso syn) then
           let
             fun loop acc =
               (skipDs (env, true);
                if consumeMatch (env, #dsc syn) then List.rev acc
                else
                  let
                    val an = L.foldGeneral (syn, readName env)
                    val () = skipDs (env, true)
                    val av =
                      if consumeMatch (env, #vi syn) then
                        (skipDs (env, true);
                         if matchHere (env, #lit syn) orelse matchHere (env, #lita syn) then
                           readParamLiteral (env, false)
                         else readNmToken env)
                      else an
                  in loop ((an, av) :: acc)
                  end)
           in loop []
           end
         else [])

      fun readLpdRuleList isExplicit =
        let
          fun loop acc =
            (skipDs (env, true);
             if consumeMatch (env, #mdc syn) then List.rev acc
             else
               let
                 val srcGi = L.foldGeneral (syn, readName env)
                 val srcAttrs = readLinkAttrsInline ()
                 val () = skipDs (env, true)
                 val (resGi, resAttrs) =
                   if isExplicit then
                     (case readRniKeyword env of
                        SOME "IMPLIED" => (NONE, srcAttrs)
                      | _ =>
                          let
                            val rg = L.foldGeneral (syn, readName env)
                            val ra = readLinkAttrsInline ()
                          in (SOME rg, srcAttrs @ ra)
                          end)
                   else (NONE, srcAttrs)
                 val () = skipDs (env, true)
                 val postSet =
                   case readRniKeyword env of
                     SOME "USELINK" =>
                       (skipDs (env, true);
                        case readRniKeyword env of
                          SOME kw => SOME ("#" ^ kw)
                        | NONE => SOME (L.foldGeneral (syn, readName env)))
                   | SOME "POSTLINK" =>
                       (skipDs (env, true);
                        case readRniKeyword env of
                          SOME kw => SOME ("#" ^ kw)
                        | NONE => SOME (L.foldGeneral (syn, readName env)))
                   | _ => NONE
               in
                 #capLk env := !(#capLk env) + 1;
                 loop ({sourceGi = srcGi, resultGi = resGi,
                        linkAttrs = resAttrs, postLinkSet = postSet} :: acc)
               end)
        in loop []
        end

      val isExplicit = case kind of M.ExplicitLink _ => true | _ => false

      fun parseLpdDecls () =
        let
          fun loop () =
            (skipDs (env, true);
             if isEof env orelse matchHere (env, #dsc syn) then ()
             else if consumeMatch (env, #mdo syn) then
               if consumeMatch (env, #mdc syn) then loop ()
               else if matchHere (env, #com syn) then
                 (skipDs (env, true); ignore (consumeMatch (env, #mdc syn)); loop ())
               else
                 let val kw = L.canonReserved (syn, readName env)
                 in
                   (case kw of
                      "LINK" =>
                        let
                          val () = skipDs (env, true)
                          val setNm =
                            case readRniKeyword env of
                              SOME k => "#" ^ k
                            | NONE => L.foldGeneral (syn, readName env)
                          val rules = readLpdRuleList isExplicit
                        in linkSetsRev := (setNm, rules) :: !linkSetsRev
                        end
                    | "IDLINK" =>
                        let
                          fun readIdLoop acc =
                            (skipDs (env, true);
                             if consumeMatch (env, #mdc syn) then acc
                             else
                               let
                                 val idVal = L.foldGeneral (syn, readName env)
                                 val () = skipDs (env, true)
                                 val gi = L.foldGeneral (syn, readName env)
                                 val attrs = readLinkAttrsInline ()
                               in readIdLoop ((idVal, [{sourceGi = gi, resultGi = NONE,
                                                        linkAttrs = attrs, postLinkSet = NONE}]) :: acc)
                               end)
                        in idLinksRev := readIdLoop (!idLinksRev)
                        end
                    | "ATTLIST" =>
                        let
                          val beforeMap = !(#attlists env)
                          val () = parseAttlistDecl env
                          val afterMap = !(#attlists env)
                          val () =
                            StringMap.appi (fn (k, v) =>
                              if not (StringMap.member (beforeMap, k)) orelse
                                 length v <> length (Option.getOpt (StringMap.find (beforeMap, k), [])) then
                                attlistsRev := (k, v) :: !attlistsRev
                              else ()) afterMap
                        in ()
                        end
                    | "ENTITY" => parseEntityDecl env
                    | _ =>
                        let
                          fun skipToMdc () =
                            (skipDs (env, true);
                             if isEof env orelse consumeMatch (env, #mdc syn) then ()
                             else (ignore (bumpChar env); skipToMdc ()))
                        in skipToMdc ()
                        end);
                   loop ()
                 end
             else dtdErr (env, SgmlPos.Link, "LPD-SYNTAX", "unexpected token in LINKTYPE subset"))
        in loop ()
        end

      val () = skipDs (env, true)
      val () =
        if consumeMatch (env, #dso syn) then
          (parseLpdDecls ();
           skipDs (env, true);
           if consumeMatch (env, #dsc syn) then ()
           else dtdErr (env, SgmlPos.Link, "LPD-DSC", "expected ']' closing LINKTYPE subset"))
        else ()
      val () =
        case extOpt of
          SOME {publicId, systemId} =>
            (case SgmlInput.fetchExternal (#cfg env, {
                    kind = SgmlConfig.LpdEntity,
                    name = SOME lname,
                    publicId = publicId,
                    systemId = systemId,
                    baseUri = currentBaseUri env
                  }) of
               SOME (txt, _, sysOpt) =>
                 (pushEntityFrame (env, "LPD:" ^ lname, txt, sysOpt);
                  parseLpdDecls ())
             | NONE => ())
        | NONE => ()
      val () = skipDs (env, true)
      val () =
        if consumeMatch (env, #mdc syn) then ()
        else dtdErr (env, SgmlPos.Link, "LPD-MDC", "expected '>' closing LINKTYPE declaration")

      val ldecl : M.linktype_decl = {
        name = lname,
        kind = kind,
        linkSets = List.rev (!linkSetsRev),
        idLinks = List.rev (!idLinksRev),
        attlists = List.rev (!attlistsRev)
      }
    in
      #linktypes env := StringMap.insert (!(#linktypes env), lname, ldecl);
      ldecl
    end

  fun makeEnvWithCounters (cfg : SgmlConfig.config, decl : SgmlDecl.decl, src : string,
                           baseUri : string option, expansions : int ref, expandedBytes : int ref) : parse_env =
    let
      val syn = L.compileSyntax (SgmlDecl.syntaxOf decl)
      val preInc =
        List.foldl (fn (nm, mp) =>
          let val k = L.foldEntity (syn, nm)
          in StringMap.insert (mp, k, {
               name = k, isParameter = true, isDefault = false,
               value = M.InternalEntity {kind = M.GeneralText, text = "INCLUDE"}
             })
          end) StringMap.empty (SgmlConfig.includeEntitiesOf cfg)
      (* Seed TC2 syntax predefined ENTITIES (e.g. amp, lt, gt, quot, apos in xml.dcl). *)
      val preGen =
        List.foldl (fn ((nm, code), mp) =>
          let
            val k = L.foldEntity (syn, nm)
            val txt = if Utf8.isScalar code then Utf8.encode code else ""
          in StringMap.insert (mp, k, {
               name = k, isParameter = false, isDefault = false,
               value = M.InternalEntity {kind = M.CDataEntity, text = txt}
             })
          end) StringMap.empty (#syntaxEntities (SgmlDecl.syntaxOf decl))
    in
      {
        cfg = cfg,
        decl = decl,
        syn = syn,
        frames = ref [{name = Option.getOpt (SgmlConfig.sourceNameOf cfg, "<dtd>"),
                       src = src, idx = 0, baseUri = baseUri}],
        expansions = expansions,
        expandedBytes = expandedBytes,
        elements = ref StringMap.empty,
        models = ref StringMap.empty,
        dataTags = ref StringMap.empty,
        rankStems = ref StringMap.empty,
        attlists = ref StringMap.empty,
        allAttlist = ref [],
        implicitAttlist = ref [],
        generalEntities = ref preGen,
        parameterEntities = ref preInc,
        defaultEntity = ref NONE,
        notations = ref StringMap.empty,
        notationAttrs = ref StringMap.empty,
        shortrefMaps = ref StringMap.empty,
        useMaps = ref StringMap.empty,
        linktypes = ref StringMap.empty,
        capElem = ref 0,
        capEnt = ref 0,
        capEntCh = ref 0,
        capAtt = ref 0,
        capAttCh = ref 0,
        capGrp = ref 0,
        capNot = ref 0,
        capMap = ref 0,
        capLk = ref 0,
        entityInventory = ref []
      }
    end

  fun makeEnv (cfg : SgmlConfig.config, decl : SgmlDecl.decl, src : string, baseUri : string option) : parse_env =
    makeEnvWithCounters (cfg, decl, src, baseUri, ref 0, ref 0)

  fun finalizeDtd (env : parse_env, doctypeOpt : string option) : M.dtd_data =
    let
      (* Attach any `<!ATTLIST #NOTATION name ...>` declarations onto their notations. *)
      val mergedNotations =
        StringMap.mapi (fn (nm, n : M.notation_decl) =>
          case StringMap.find (!(#notationAttrs env), nm) of
            NONE => n
          | SOME extra => {
              name = #name n, publicId = #publicId n, systemId = #systemId n,
              dataAttrDecls = mergeAttlists (#dataAttrDecls n, extra)
            }) (!(#notations env))
      val elemPts = !(#capElem env) * 32
      val entPts = !(#capEnt env) * 32
      val entChPts = !(#capEntCh env)
      val attPts = !(#capAtt env) * 32
      val attChPts = !(#capAttCh env)
      val grpPts = !(#capGrp env) * 32
      val notPts = !(#capNot env) * 32
      val mapPts = !(#capMap env) * 32
      val lkPts = !(#capLk env) * 32
      val totalPts = elemPts + entPts + entChPts + attPts + attChPts + grpPts + notPts + mapPts + lkPts
      val caps = [
        ("TOTALCAP", totalPts), ("ELEMCAP", elemPts), ("ENTCAP", entPts),
        ("ENTCHCAP", entChPts), ("ATTCAP", attPts), ("ATTCHCAP", attChPts),
        ("GRPCAP", grpPts), ("NOTCAP", notPts), ("MAPCAP", mapPts),
        ("LKSETCAP", lkPts)
      ]
      val () =
        if SgmlConfig.checkCapacityOf (#cfg env) then
          (case SgmlDecl.capacityOf (#decl env) of
             SgmlDecl.CapacityTable lims =>
               List.app (fn (k, v) =>
                 case List.find (fn (lk, _) => lk = k) lims of
                   SOME (_, lim) =>
                     if v > lim then
                       dtdErr (env, SgmlPos.Limit, "CAPACITY",
                               "SGML capacity " ^ k ^ " (" ^ Int.toString v ^
                               ") exceeds declared limit " ^ Int.toString lim)
                     else ()
                 | NONE => ()) caps
           | _ => ())
        else ()
    in
      {
        doctypeName = doctypeOpt,
        elements = !(#elements env),
        models = !(#models env),
        dataTags = !(#dataTags env),
        rankStems = !(#rankStems env),
        attlists = !(#attlists env),
        allAttlist = !(#allAttlist env),
        implicitAttlist = !(#implicitAttlist env),
        generalEntities = !(#generalEntities env),
        parameterEntities = !(#parameterEntities env),
        defaultEntity = !(#defaultEntity env),
        notations = mergedNotations,
        shortrefMaps = !(#shortrefMaps env),
        useMaps = !(#useMaps env),
        linktypes = !(#linktypes env),
        capacityTotals = caps
      }
    end

  fun parseStandaloneDtd (cfg : SgmlConfig.config, decl : SgmlDecl.decl, src : string) : M.dtd_data =
    let
      val () =
        case #maxInputBytes (SgmlConfig.limitsOf cfg) of
          SOME lim =>
            if String.size src > lim then
              raise SgmlInput.mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
                "SGML DTD input exceeded maxInputBytes limit",
                SgmlConfig.sourceNameOf cfg,
                {byteOffset = IntInf.fromInt (String.size src), bitOffset = 0, line = 0, column = 0}, [])
            else ()
        | NONE => ()
      val env = makeEnv (cfg, decl, src, SgmlConfig.baseUriOf cfg)
      val () = parseDeclarations (env, false, false)
    in
      finalizeDtd (env, NONE)
    end
end
