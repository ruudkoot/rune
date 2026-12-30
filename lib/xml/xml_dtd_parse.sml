(* Internal DTD parser and external subset resolver for lib/xml
   (docs/plans/lib/xml.md, M6). Private to lib/xml via library.build exports. *)
structure XmlDtdParse =
struct
  type doctype_result = {
    name : string,
    publicId : string option,
    systemId : string option,
    dtd : XmlDtdCore.dtd_data,
    dtdPIs : {target : string, data : string} list
  }

  (* Resolve a relative systemId against baseUri using lib/uri when possible. *)
  fun resolveSystemId (baseOpt : string option, sysId : string) : string =
    case baseOpt of
      NONE => sysId
    | SOME baseStr =>
        (let
           val b = Uri.parse (Uri.Rfc3987, baseStr)
           val r = Uri.parse (Uri.Rfc3987, sysId)
         in
           if Uri.hasScheme b then Uri.toString (Uri.resolve {base = b, reference = r})
           else sysId
         end
         handle Uri.InvalidUri _ => sysId)

  (* Character reference decoder shared by DTD and document parser.
     Takes digits after "&#" or "&#x" (already bounded by ';'). *)
  fun decodeCharRef (ver : XmlName.version, raw : string, isHex : bool,
                     source : string option, pos : XmlPos.pos, stack : string list) : int * string =
    let
      val n = size raw
      fun fail code msg =
        raise XmlInput.mkError (XmlPos.WellFormedness, code, msg, source, pos, stack)
      val () = if n = 0 then fail "WFC-CHARREF" "empty character reference" else ()

      fun parseDec (i, acc) =
        if i >= n then acc
        else
          let val c = String.sub (raw, i)
          in
            if c >= #"0" andalso c <= #"9" then
              let val d = Char.ord c - 0x30
              in
                if acc > 0x10FFFF then parseDec (i + 1, 0x110000)
                else parseDec (i + 1, acc * 10 + d)
              end
            else fail "WFC-CHARREF" "invalid digit in decimal character reference"
          end

      fun parseHex (i, acc) =
        if i >= n then acc
        else
          case Ascii.hexVal (String.sub (raw, i)) of
            SOME d =>
              if acc > 0x10FFFF then parseHex (i + 1, 0x110000)
              else parseHex (i + 1, acc * 16 + d)
          | NONE => fail "WFC-CHARREF" "invalid hex digit in character reference"

      val cp = if isHex then parseHex (0, 0) else parseDec (0, 0)
    in
      if not (XmlName.isChar (ver, cp)) then
        fail "WFC-CHARREF"
          ("character reference U+" ^ Int.fmt StringCvt.HEX cp ^ " is not a legal XML Char")
      else
        (cp, Utf8.encode cp)
    end

  (* Check XML 1.1 section 2.13 full normalization when enabled:
     must be NFC and must not begin with a composing character (ccc <> 0). *)
  fun checkFullNormalization (enabled : bool, ver : XmlName.version, s : string,
                              source : string option, pos : XmlPos.pos, stack : string list) : unit =
    if not enabled orelse ver <> XmlName.V1_1 orelse size s = 0 then ()
    else
      let
        val startsComposing =
          case Utf8.decode (s, 0) of
            NONE => false
          | SOME (cp, _) => Normalize.combiningClass cp <> 0
      in
        if startsComposing then
          raise XmlInput.mkError (XmlPos.Normalization, "NORM-COMPOSING-START",
            "XML 1.1 construct begins with a combining character (not fully normalized)",
            source, pos, stack)
        else if not (Normalize.isNFC s) then
          raise XmlInput.mkError (XmlPos.Normalization, "NORM-NOT-NFC",
            "XML 1.1 construct is not in Unicode Normalization Form C (NFC)",
            source, pos, stack)
        else ()
      end

  (* Validate XML [13] PubidChar *)
  fun isPubidChar c =
    let val b = Char.ord c
    in
      b = 0x20 orelse b = 0x0D orelse b = 0x0A
      orelse (b >= 0x30 andalso b <= 0x39)
      orelse (b >= 0x41 andalso b <= 0x5A)
      orelse (b >= 0x61 andalso b <= 0x7A)
      orelse c = #"-" orelse c = #"'" orelse c = #"(" orelse c = #")"
      orelse c = #"+" orelse c = #"," orelse c = #"." orelse c = #"/"
      orelse c = #":" orelse c = #"=" orelse c = #"?" orelse c = #";"
      orelse c = #"!" orelse c = #"*" orelse c = #"#" orelse c = #"@"
      orelse c = #"$" orelse c = #"_" orelse c = #"%"
    end

  (* Normalize whitespace for non-CDATA attribute types per XML section 3.3.3:
     trim leading/trailing #x20 and collapse runs of #x20 to a single #x20. *)
  fun collapseSpaces (s : string) : string =
    let
      val n = size s
      fun skipSp i = if i < n andalso String.sub (s, i) = #" " then skipSp (i + 1) else i
      fun trimEnd i = if i > 0 andalso String.sub (s, i - 1) = #" " then trimEnd (i - 1) else i
      val a = skipSp 0
      val b = trimEnd n
    in
      if a >= b then ""
      else
        let
          fun collapse (i, segStart, inSp, acc) =
            if i >= b then
              let val acc' = if i > segStart then String.substring (s, segStart, i - segStart) :: acc else acc
              in String.concat (List.rev acc') end
            else if String.sub (s, i) = #" " then
              if inSp then
                collapse (i + 1, i + 1, true, acc)
              else
                let val acc' = if i + 1 > segStart then String.substring (s, segStart, (i + 1) - segStart) :: acc else acc
                in collapse (i + 1, i + 1, true, acc') end
            else
              collapse (i + 1, segStart, false, acc)
        in
          collapse (a, a, false, [])
        end
    end

  fun checkPubidLiteral (s, source, pos, stack) =
    let
      val n = size s
      fun loop i =
        if i >= n then ()
        else if isPubidChar (String.sub (s, i)) then loop (i + 1)
        else
          raise XmlInput.mkError (XmlPos.WellFormedness, "WFC-PUBID",
            "illegal character in PubidLiteral", source, pos, stack)
      val () = loop 0
      val mapped =
        String.map (fn c => if c = #"\t" orelse c = #"\r" orelse c = #"\n" then #" " else c) s
    in
      collapseSpaces mapped
    end

  fun splitSpaces (s : string) : string list =
    String.tokens (fn c => c = #" ") s

  fun predefinedEntity (cfg : XmlConfig.config, name : string) : string option =
    case name of
      "lt" => SOME "<"
    | "gt" => SOME ">"
    | "amp" => SOME "&"
    | "apos" => SOME "'"
    | "quot" => SOME "\""
    | _ =>
        let
          fun find [] = NONE
            | find ((k, v) :: rest) = if k = name then SOME v else find rest
        in
          find (XmlConfig.predefinedEntitiesOf cfg)
        end

  (* Expand and normalize an attribute value per XML section 3.3.3.
     Used both for ATTLIST default values and for start-tag attributes.
     Returns (normalizedValue, changedByNonCdata, usedExternalEntity). *)
  fun normalizeAttrValue {cfg : XmlConfig.config, ver : XmlName.version, dtd : XmlDtdCore.dtd_data,
                          raw : string, attrType : XmlDtdCore.attr_type, standalone : bool option,
                          source : string option, pos : XmlPos.pos, stack : string list,
                          expCount : int ref, expBytes : int ref}
      : string * bool * bool =
    let
      val limits = XmlConfig.limitsOf cfg
      val checkNorm = XmlConfig.checkNormalizationOf cfg
      val nRaw = size raw
      fun isCleanCData i =
        if i >= nRaw then true
        else
          let val c = String.sub (raw, i)
          in
            if c = #"<" orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"&" then false
            else isCleanCData (i + 1)
          end
    in
      if attrType = XmlDtdCore.CData andalso not checkNorm andalso isCleanCData 0 then
        (raw, false, false)
      else
    let
      val usedExt = ref false

      fun fail cat code msg = raise XmlInput.mkError (cat, code, msg, source, pos, stack)

      fun checkExpandedBytes addedBytes =
        case #maxExpandedBytes limits of
          SOME lim =>
            if addedBytes > lim - !expBytes then
              fail XmlPos.Limit "LIMIT-EXPANDED-BYTES" "expanded entity byte limit exceeded"
            else expBytes := !expBytes + addedBytes
        | NONE => expBytes := !expBytes + addedBytes

      fun checkLimits (depth, addedBytes) =
        let
          val () =
            case #maxEntityDepth limits of
              SOME lim => if depth > lim then fail XmlPos.Limit "LIMIT-ENTITY-DEPTH" "entity nesting depth exceeded" else ()
            | NONE => ()
          val newCount = !expCount + 1
          val () = expCount := newCount
          val () =
            case #maxEntityExpansions limits of
              SOME lim => if newCount > lim then fail XmlPos.Limit "LIMIT-ENTITY-EXPANSIONS" "entity expansion count exceeded" else ()
            | NONE => ()
          val () = checkExpandedBytes addedBytes
        in () end

      fun expand (s, depth, active) =
        let
          val n = size s
          fun loop (i, segStart, acc) =
            if i >= n then
              let val acc' = if i > segStart then String.substring (s, segStart, i - segStart) :: acc else acc
              in String.concat (List.rev acc') end
            else
              let val c = String.sub (s, i)
              in
                if c = #"<" then
                  fail XmlPos.WellFormedness "WFC-NO-LT-IN-ATTVALUE" "'<' is forbidden in attribute values"
                else if c = #"\t" orelse c = #"\n" orelse c = #"\r" then
                  let
                    val acc1 = if i > segStart then String.substring (s, segStart, i - segStart) :: acc else acc
                  in
                    loop (i + 1, i + 1, " " :: acc1)
                  end
                else if c = #"&" then
                  let
                    val acc1 = if i > segStart then String.substring (s, segStart, i - segStart) :: acc else acc
                    fun findSemi j =
                      if j >= n then fail XmlPos.WellFormedness "WFC-REF" "unterminated reference in attribute value"
                      else if String.sub (s, j) = #";" then j
                      else findSemi (j + 1)
                    val semi = findSemi (i + 1)
                    val body = String.substring (s, i + 1, semi - (i + 1))
                  in
                    if size body > 0 andalso String.sub (body, 0) = #"#" then
                      (* Character reference: bypass whitespace normalization! *)
                      let
                        val (isHex, digits) =
                          if size body >= 2 andalso String.sub (body, 1) = #"x" then
                            (true, String.extract (body, 2, NONE))
                          else
                            (false, String.extract (body, 1, NONE))
                        val (_, utf8) = decodeCharRef (ver, digits, isHex, source, pos, stack)
                      in
                        loop (semi + 1, semi + 1, utf8 :: acc1)
                      end
                    else
                      let
                        val () =
                          if not (XmlName.isName body) then
                            fail XmlPos.WellFormedness "WFC-REF" ("invalid entity name '" ^ body ^ "'")
                          else if XmlConfig.namespacesOf cfg andalso not (XmlName.isNCName body) then
                            fail XmlPos.Namespace "NSC-ENTITY-NAME" ("entity name '" ^ body ^ "' must be an NCName")
                          else ()
                        val () =
                          if List.exists (fn a => a = body) active then
                            fail XmlPos.WellFormedness "WFC-NO-RECURSION" ("recursive entity reference '&" ^ body ^ ";'")
                          else ()
                      in
                        case XmlDtdCore.findGeneralEntity (dtd, body) of
                          SOME (XmlDtdCore.InternalEntity {value, external}) =>
                            let
                              val () = if external then usedExt := true else ()
                              val () =
                                if external andalso standalone = SOME true then
                                  fail XmlPos.WellFormedness "WFC-ENTITY-DECLARED"
                                    ("standalone document references externally declared entity '&" ^ body ^ ";'")
                                else ()
                              val () = checkLimits (depth + 1, size value)
                              val expanded = expand (value, depth + 1, body :: active)
                            in
                              loop (semi + 1, semi + 1, expanded :: acc1)
                            end
                        | SOME (XmlDtdCore.ExternalEntity _) =>
                            fail XmlPos.WellFormedness "WFC-NO-EXT-ENTITY-IN-ATTVALUE"
                              ("external entity '&" ^ body ^ ";' is forbidden in attribute values")
                        | SOME (XmlDtdCore.UnparsedEntity _) =>
                            fail XmlPos.WellFormedness "WFC-PARSED-ENTITY"
                              ("unparsed entity '&" ^ body ^ ";' cannot be referenced in attribute values")
                        | NONE =>
                            (case predefinedEntity (cfg, body) of
                               SOME v =>
                                 let
                                   (* Guard against amplification from opt-in predefinedEntities *)
                                   val () =
                                     if size v > size body + 2 then checkExpandedBytes (size v)
                                     else ()
                                 in
                                   (* Predefined entity values (<, >, &, ', ") are literal replacement text *)
                                   loop (semi + 1, semi + 1, v :: acc1)
                                 end
                             | NONE =>
                                 (* In attributes, undeclared entity is WFC unless external subset unread & non-validating & not standalone *)
                                 if XmlConfig.validationOf cfg = XmlConfig.Validating
                                    orelse standalone = SOME true
                                    orelse XmlDtdCore.allProcessedOf dtd
                                 then
                                   fail XmlPos.WellFormedness "WFC-ENTITY-DECLARED"
                                     ("undeclared entity '&" ^ body ^ ";' in attribute value")
                                 else
                                   (* Non-validating processor with unread external DTD skips unknown entity ref *)
                                   loop (semi + 1, semi + 1, acc1))
                      end
                  end
                else
                  loop (i + 1, segStart, acc)
              end
        in
          loop (0, 0, [])
        end

      val cdataNorm = expand (raw, 0, [])
      val (finalVal, nonCdataChanged) =
        case attrType of
          XmlDtdCore.CData => (cdataNorm, false)
        | _ =>
            let val collapsed = collapseSpaces cdataNorm
            in (collapsed, collapsed <> cdataNorm) end
      val () = checkFullNormalization (checkNorm, ver, finalVal, source, pos, stack)
    in
      (finalVal, nonCdataChanged, !usedExt)
    end
    end

  (* Validate an already-normalized attribute value against its declared DTD attr_type.
     `checkRefs = false` validates syntactic constraints only (XML 1.0 E9/E06 for unused
     ATTLIST defaults); `checkRefs = true` also checks unparsed ENTITY references. *)
  fun validateAttrValueSyntax {dtd : XmlDtdCore.dtd_data, attrType : XmlDtdCore.attr_type,
                               value : string, namespaces : bool, checkRefs : bool,
                               source : string option, pos : XmlPos.pos, stack : string list} : unit =
    let
      fun fail code msg = raise XmlInput.mkError (XmlPos.Validity, code, msg, source, pos, stack)
      fun checkNameTok s =
        XmlName.isName s andalso (not namespaces orelse XmlName.isNCName s)
    in
      case attrType of
        XmlDtdCore.CData => ()
      | XmlDtdCore.Id =>
          if not (checkNameTok value) then
            fail "VC-ID" ("ID attribute value '" ^ value ^ "' is not a valid Name")
          else ()
      | XmlDtdCore.IdRef =>
          if not (checkNameTok value) then
            fail "VC-IDREF" ("IDREF attribute value '" ^ value ^ "' is not a valid Name")
          else ()
      | XmlDtdCore.IdRefs =>
          let val toks = splitSpaces value
          in
            if null toks orelse not (List.all checkNameTok toks) then
              fail "VC-IDREFS" ("IDREFS attribute value '" ^ value ^ "' must be one or more Names")
            else ()
          end
      | XmlDtdCore.Entity =>
          if not (checkNameTok value) then
            fail "VC-ENTITY-NAME" ("ENTITY attribute value '" ^ value ^ "' is not a valid Name")
          else if checkRefs then
            (case XmlDtdCore.findUnparsedEntity (dtd, value) of
               SOME _ => ()
             | NONE => fail "VC-ENTITY-NAME" ("ENTITY attribute value '" ^ value ^ "' is not a declared unparsed entity"))
          else ()
      | XmlDtdCore.Entities =>
          let val toks = splitSpaces value
          in
            if null toks orelse not (List.all (fn t => checkNameTok t andalso (not checkRefs orelse isSome (XmlDtdCore.findUnparsedEntity (dtd, t)))) toks) then
              fail "VC-ENTITY-NAME" ("ENTITIES attribute value '" ^ value ^ "' must reference declared unparsed entities")
            else ()
          end
      | XmlDtdCore.Nmtoken =>
          if not (XmlName.isNmtoken value) then
            fail "VC-NAME-TOKEN" ("NMTOKEN attribute value '" ^ value ^ "' is not a valid Nmtoken")
          else ()
      | XmlDtdCore.Nmtokens =>
          let val toks = splitSpaces value
          in
            if null toks orelse not (List.all XmlName.isNmtoken toks) then
              fail "VC-NAME-TOKEN" ("NMTOKENS attribute value '" ^ value ^ "' must be one or more Nmtokens")
            else ()
          end
      | XmlDtdCore.NotationAttr allowed =>
          if not (List.exists (fn a => a = value) allowed) then
            fail "VC-NOTATION-ATTR" ("NOTATION attribute value '" ^ value ^ "' is not in declared list")
          else ()
      | XmlDtdCore.Enumeration allowed =>
          if not (List.exists (fn a => a = value) allowed) then
            fail "VC-ENUMERATION" ("attribute value '" ^ value ^ "' is not in enumeration")
          else ()
    end

  (* Resolve an external DTD subset or external parameter entity via cfg.resolver. *)
  fun resolveExternal {cfg : XmlConfig.config, docVer : XmlName.version,
                       publicId : string option, systemId : string, baseUri : string option,
                       source : string option, pos : XmlPos.pos, stack : string list}
      : ({text : string, baseUri : string option} option * (string * string) vector option) =
    let
      val resolvedSys = resolveSystemId (baseUri, systemId)
    in
      case XmlConfig.resolverOf cfg of
        XmlConfig.Deny => (NONE, NONE)
      | XmlConfig.W3cCatalog =>
          (case Entities.resolveCatalog {publicId = publicId, systemId = systemId} of
             SOME eset => (NONE, SOME (Entities.setEntries eset))
           | NONE =>
               (case Entities.resolveCatalog {publicId = publicId, systemId = resolvedSys} of
                  SOME eset => (NONE, SOME (Entities.setEntries eset))
                | NONE => (NONE, NONE)))
      | XmlConfig.Custom f =>
          (case f {publicId = publicId, systemId = resolvedSys, baseUri = baseUri} of
             NONE => (NONE, NONE)
           | SOME inp =>
               let
                 val maxIn = Option.map IntInf.fromInt (#maxInputBytes (XmlConfig.limitsOf cfg))
                 val (bytes, encOpt, subSys) =
                   case inp of
                     XmlConfig.Bytes {bytes, encoding, systemId = s} => (bytes, encoding, s)
                     | XmlConfig.Stream {stream, close, encoding, systemId = s} =>
                         (XmlInput.readAllBinStream (stream, close, maxIn, s, stack),
                          encoding, s)
                 val nextBase =
                   case subSys of
                     SOME s => SOME s
                   | NONE => SOME resolvedSys
                 val (_, text) =
                   XmlInput.decodeExternalBytes {
                     bytes = bytes,
                     transportEnc = encOpt,
                     vmode = XmlConfig.versionModeOf cfg,
                     docVer = docVer,
                     maxInputBytes = maxIn,
                     source = nextBase,
                     stack = stack
                   }
               in
                 (SOME {text = text, baseUri = nextBase}, NONE)
               end)
    end

  (* Parse a complete <!DOCTYPE ...> declaration (including internal subset and
     any resolved external subset). `raw` begins immediately after "<!DOCTYPE". *)
  fun parseDoctype {cfg : XmlConfig.config, docVer : XmlName.version, standalone : bool option,
                    raw : string, baseUri : string option,
                    source : string option, pos : XmlPos.pos,
                    expCount : int ref, expBytes : int ref} : doctype_result =
    let
      val validating = XmlConfig.validationOf cfg = XmlConfig.Validating
      val namespaces = XmlConfig.namespacesOf cfg
      val limits = XmlConfig.limitsOf cfg
      val checkNorm = XmlConfig.checkNormalizationOf cfg

      (* Mutable parser state over a stack of input frames (bottom frame is the
         internal or external subset; pushed frames are expanded parameter entities). *)
      type frame = {
        id : int,
        name : string option, (* PE name for recursion check *)
        text : string,
        idx : int ref,
        isExternal : bool,
        baseUri : string option
      }

      val nextFrameId = ref 1
      val frames = ref ([] : frame list)
      val dtdRef = ref XmlDtdCore.emptyData
      val dtdPIsRev = ref ([] : {target : string, data : string} list)
      val stopUsingDecls = ref false
      val idAttrsPerElem = ref (XmlMap.empty : string XmlMap.map)
      val notationAttrsPerElem = ref (XmlMap.empty : string XmlMap.map)
      val emptyElems = ref (XmlMap.empty : bool XmlMap.map)
      val notationRefsToCheck = ref ([] : string list)
      val defaultAttrChecks = ref ([] : (string * XmlDtdCore.attr_def) list)

      fun entityStack () =
        List.mapPartial #name (!frames)

      fun fail cat code msg =
        raise XmlInput.mkError (cat, code, msg, source, pos, entityStack ())

      fun peDepth () =
        List.length (List.filter (fn f => isSome (#name f)) (!frames))

      fun inExternal () =
        case !frames of
          [] => false
        | f :: _ => #isExternal f

      fun curBase () =
        case !frames of
          [] => baseUri
        | f :: _ => #baseUri f

      fun pushFrame ({name, text, idx, isExternal, baseUri = b} : {name : string option, text : string, idx : int ref, isExternal : bool, baseUri : string option}) =
        let val fid = !nextFrameId
        in
          nextFrameId := fid + 1;
          frames := {id = fid, name = name, text = text, idx = idx, isExternal = isExternal, baseUri = b} :: !frames
        end

      fun popEmpty () =
        case !frames of
          [] => ()
        | f :: rest =>
            if !(#idx f) >= size (#text f) then
              (frames := rest; popEmpty ())
            else ()

      fun curFrameId () =
        (popEmpty ();
         case !frames of
           [] => 0
         | f :: _ => #id f)

      fun curIsPeFrame () =
        (popEmpty ();
         case !frames of
           [] => false
         | f :: _ => isSome (#name f))

      fun checkDeclEnd (startFrameId : int, startedInPe : bool, what : string) =
        let
          val endFrameId = curFrameId ()
        in
          if endFrameId <> startFrameId then
            if startedInPe then
              (* WFC: PE Between Declarations (XML 1.0 section 2.8 [28a]):
                 markup starting inside a PE expanded between declarations must end in the same PE. *)
              fail XmlPos.WellFormedness "WFC-PE-BETWEEN-DECLS"
                ("improper parameter entity nesting across " ^ what)
            else if validating then
              fail XmlPos.Validity "VC-PE-DECL-NESTING"
                ("improper parameter entity nesting across " ^ what)
            else ()
          else ()
        end

      fun peekChar () : char option =
        (popEmpty ();
         case !frames of
           [] => NONE
         | f :: _ => SOME (String.sub (#text f, !(#idx f))))

      fun peekStr (k : int) : string =
        (popEmpty ();
         case !frames of
           [] => ""
         | f :: _ =>
             let
               val i = !(#idx f)
               val n = size (#text f)
               val avail = Int.min (k, n - i)
             in
               String.substring (#text f, i, avail)
             end)

      fun getChar () : char option =
        (popEmpty ();
         case !frames of
           [] => NONE
         | f :: _ =>
             let val i = !(#idx f)
             in #idx f := i + 1; SOME (String.sub (#text f, i)) end)

      fun expectChar (expected : char) =
        case getChar () of
          SOME c =>
            if c = expected then ()
            else fail XmlPos.WellFormedness "WFC-DTD"
              ("expected '" ^ Char.toString expected ^ "' in DTD")
        | NONE =>
            fail XmlPos.WellFormedness "WFC-DTD"
              ("unexpected end of DTD while expecting '" ^ Char.toString expected ^ "'")

      fun isSpace c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

      fun checkPeLimits (addedBytes) =
        let
          val depth = peDepth () + 1
          val () =
            case #maxEntityDepth limits of
              SOME lim => if depth > lim then fail XmlPos.Limit "LIMIT-ENTITY-DEPTH" "parameter entity nesting depth exceeded" else ()
            | NONE => ()
          val nc = !expCount + 1
          val () = expCount := nc
          val () =
            case #maxEntityExpansions limits of
              SOME lim => if nc > lim then fail XmlPos.Limit "LIMIT-ENTITY-EXPANSIONS" "entity expansion count exceeded" else ()
            | NONE => ()
          val () =
            case #maxExpandedBytes limits of
              SOME lim =>
                if addedBytes > lim - !expBytes then
                  fail XmlPos.Limit "LIMIT-EXPANDED-BYTES" "expanded entity byte limit exceeded"
                else expBytes := !expBytes + addedBytes
            | NONE => expBytes := !expBytes + addedBytes
        in () end

      fun checkTokLen (len : int) =
        case #maxTokenBytes limits of
          SOME lim =>
            if len > lim then
              fail XmlPos.Limit "LIMIT-TOKEN-BYTES" "DTD literal exceeded maxTokenBytes limit"
            else ()
        | NONE => ()

      fun checkDtdDepth (depth : int) =
        case #maxElementDepth limits of
          SOME lim =>
            if depth > lim then
              fail XmlPos.Limit "LIMIT-DTD-DEPTH" "DTD nesting depth exceeded limit"
            else ()
        | NONE => ()

      fun checkDtdQName (what : string, nm : string) =
        if namespaces andalso not (isSome (XmlName.splitQName nm)) then
          fail XmlPos.Namespace "NSC-QNAME" (what ^ " '" ^ nm ^ "' is not a valid QName")
        else ()

      fun readUtf8Char () : (int * string) option =
        (popEmpty ();
         case !frames of
           [] => NONE
         | f :: _ =>
             let val i = !(#idx f)
             in
               case Utf8.decode (#text f, i) of
                 NONE => fail XmlPos.Encoding "ENC-UTF8" "invalid UTF-8 in DTD"
               | SOME (cp, len) =>
                   (#idx f := i + len; SOME (cp, String.substring (#text f, i, len)))
             end)

      fun peekUtf8Char () : int option =
        (popEmpty ();
         case !frames of
           [] => NONE
         | f :: _ =>
             case Utf8.decode (#text f, !(#idx f)) of
               NONE => NONE
             | SOME (cp, _) => SOME cp)

      fun readName () : string =
        case peekUtf8Char () of
          NONE => fail XmlPos.WellFormedness "WFC-NAME" "expected XML Name in DTD"
        | SOME cp =>
            if not (XmlName.isNameStartChar cp) then
              fail XmlPos.WellFormedness "WFC-NAME" "expected XML NameStartChar in DTD"
            else
              let
                fun loop acc =
                  case peekUtf8Char () of
                    SOME c =>
                      if XmlName.isNameChar c then
                        (case readUtf8Char () of
                           SOME (_, s) => loop (s :: acc)
                         | NONE => String.concat (List.rev acc))
                      else String.concat (List.rev acc)
                  | NONE => String.concat (List.rev acc)
                val name = loop []
                val () = checkFullNormalization (checkNorm, docVer, name, source, pos, entityStack ())
              in
                name
              end

      fun readNmtoken () : string =
        let
          fun loop acc =
            case peekUtf8Char () of
              SOME c =>
                if XmlName.isNameChar c then
                  (case readUtf8Char () of
                     SOME (_, s) => loop (s :: acc)
                   | NONE => String.concat (List.rev acc))
                else String.concat (List.rev acc)
            | NONE => String.concat (List.rev acc)
          val tok = loop []
        in
          if size tok = 0 then fail XmlPos.WellFormedness "WFC-NMTOKEN" "expected Nmtoken in DTD"
          else (checkFullNormalization (checkNorm, docVer, tok, source, pos, entityStack ()); tok)
        end

      (* Expand a parameter entity reference `%name;` (leading '%' already consumed).
         `padSpaces` is true outside EntityValue (XML section 4.4.8) and false inside EntityValue. *)
      fun expandPeRef (padSpaces : bool, inMarkupDecl : bool) : unit =
        let
          val () =
            if inMarkupDecl andalso not (inExternal ()) then
              fail XmlPos.WellFormedness "WFC-PE-IN-INTERNAL-SUBSET"
                "parameter entity references are forbidden inside internal subset markup declarations"
            else ()
          val peName = readName ()
          val () =
            if namespaces andalso not (XmlName.isNCName peName) then
              fail XmlPos.Namespace "NSC-ENTITY-NAME"
                ("parameter entity name '" ^ peName ^ "' must be an NCName")
            else ()
          val () = expectChar #";"
          val () =
            if List.exists (fn f => #name f = SOME peName) (!frames) then
              fail XmlPos.WellFormedness "WFC-NO-RECURSION"
                ("recursive parameter entity reference '%" ^ peName ^ ";'")
            else ()
        in
          case XmlDtdCore.findParamEntity (!dtdRef, peName) of
            SOME (XmlDtdCore.InternalEntity {value, external}) =>
              let
                val () =
                  if external andalso standalone = SOME true andalso validating then
                    fail XmlPos.Validity "VC-STANDALONE"
                      ("standalone document uses externally declared parameter entity '%" ^ peName ^ ";'")
                  else ()
                val expanded = if padSpaces then " " ^ value ^ " " else value
                val () = checkPeLimits (size expanded)
              in
                pushFrame {name = SOME peName, text = expanded, idx = ref 0,
                           isExternal = true, baseUri = curBase ()}
              end
          | SOME (XmlDtdCore.ExternalEntity {publicId, systemId, baseUri = entBase, ...}) =>
              (case resolveExternal {cfg = cfg, docVer = docVer, publicId = publicId,
                                     systemId = systemId, baseUri = entBase,
                                     source = source, pos = pos, stack = peName :: entityStack ()} of
                 (SOME {text, baseUri = nextBase}, _) =>
                   let
                     val expanded = if padSpaces then " " ^ text ^ " " else text
                     val () = checkPeLimits (size expanded)
                   in
                     pushFrame {name = SOME peName, text = expanded, idx = ref 0,
                                isExternal = true, baseUri = nextBase}
                   end
               | (_, SOME catalogEnts) =>
                   (* W3cCatalog matched this parameter entity! Register its entities directly. *)
                   let
                     val () =
                       Vector.app
                         (fn (ename, eval) =>
                           dtdRef := XmlDtdCore.addGeneralEntity
                             (!dtdRef, ename, XmlDtdCore.InternalEntity {value = eval, external = true}))
                         catalogEnts
                   in
                     if padSpaces then
                       pushFrame {name = SOME peName, text = " ", idx = ref 0,
                                  isExternal = true, baseUri = curBase ()}
                     else ()
                   end
               | (NONE, NONE) =>
                   if validating then
                     fail XmlPos.ExternalEntity "EXT-PE-UNRESOLVED"
                       ("external parameter entity '%" ^ peName ^ ";' could not be resolved")
                   else
                     (dtdRef := XmlDtdCore.setAllProcessed (!dtdRef, false);
                      stopUsingDecls := true))
          | SOME (XmlDtdCore.UnparsedEntity _) =>
              fail XmlPos.WellFormedness "WFC-PARSED-ENTITY" "unparsed entity cannot be used as PE"
          | NONE =>
              if validating then
                fail XmlPos.Validity "VC-ENTITY-DECLARED"
                  ("undeclared parameter entity '%" ^ peName ^ ";'")
              else if standalone = SOME true orelse XmlDtdCore.allProcessedOf (!dtdRef) andalso not (inExternal ()) andalso not (#hasExternalSubset (!dtdRef)) then
                (* Undeclared PE in standalone doc with no external subset *)
                if standalone = SOME true then
                  fail XmlPos.WellFormedness "WFC-ENTITY-DECLARED"
                    ("undeclared parameter entity '%" ^ peName ^ ";'")
                else
                  (dtdRef := XmlDtdCore.setAllProcessed (!dtdRef, false);
                   stopUsingDecls := true)
              else
                (dtdRef := XmlDtdCore.setAllProcessed (!dtdRef, false);
                 stopUsingDecls := true)
        end

      (* Check if next characters begin a parameter entity reference `%Name;`
         (as opposed to `%` followed by S in `<!ENTITY % Name ...>`). *)
      fun isPeRefAhead () : bool =
        let val p2 = peekStr 2
        in
          size p2 >= 2 andalso String.sub (p2, 0) = #"%" andalso not (isSpace (String.sub (p2, 1)))
        end

      (* Skip S (and inside external markup declarations, expand %pe; too). *)
      fun skipS (expandPe : bool) : bool =
        let
          fun loop had =
            case peekChar () of
              SOME c =>
                if isSpace c then (ignore (getChar ()); loop true)
                else if expandPe andalso inExternal () andalso isPeRefAhead () then
                  (ignore (getChar ()); expandPeRef (true, true); loop true)
                else had
            | NONE => had
        in
          loop false
        end

      fun requireS (expandPe : bool) : unit =
        if skipS expandPe then ()
        else fail XmlPos.WellFormedness "WFC-DTD-SPACE" "expected whitespace in DTD declaration"

      (* Peek next token char inside an external markup declaration, expanding %pe; if allowed *)
      fun expandPeHere () : unit =
        if isPeRefAhead () then
          if inExternal () then (ignore (getChar ()); expandPeRef (true, true); expandPeHere ())
          else fail XmlPos.WellFormedness "WFC-PE-IN-INTERNAL-SUBSET"
            "parameter entity reference forbidden inside internal subset declaration"
        else ()

      fun skipSDecl () = (ignore (skipS true); expandPeHere ())

      fun readQuotedLiteral (isPubid : bool) : string =
        let
          val () = expandPeHere ()
          val startFId = curFrameId ()
          val q =
            case getChar () of
              SOME #"\"" => #"\""
            | SOME #"'" => #"'"
            | _ => fail XmlPos.WellFormedness "WFC-LITERAL" "expected quoted literal in DTD"
          fun loop (acc, len) =
            let val fid = curFrameId ()
            in
              if fid <> startFId then
                fail XmlPos.WellFormedness "WFC-LITERAL" "unterminated literal in DTD"
              else
                case getChar () of
                  NONE => fail XmlPos.WellFormedness "WFC-LITERAL" "unterminated literal in DTD"
                | SOME c =>
                    if c = q then String.implode (List.rev acc)
                    else (checkTokLen (len + 1); loop (c :: acc, len + 1))
            end
          val lit = loop ([], 0)
        in
          if isPubid then checkPubidLiteral (lit, source, pos, entityStack ()) else lit
        end

      (* Read [9] EntityValue: expands char refs & (in external subset) %pe;
         and syntax-checks &ge; without expanding &ge;. *)
      fun readEntityValue () : string =
        let
          val () = expandPeHere ()
          val startFId = curFrameId ()
          val q =
            case getChar () of
              SOME #"\"" => #"\""
            | SOME #"'" => #"'"
            | _ => fail XmlPos.WellFormedness "WFC-ENTITY-VALUE" "expected quote for EntityValue"
          fun flushChars (chunksRev, charsRev) =
            if null charsRev then chunksRev
            else String.implode (List.rev charsRev) :: chunksRev
          fun loop (chunksRev, charsRev, totalLen) =
            let val fid = curFrameId ()
            in
              if fid < startFId then
                fail XmlPos.WellFormedness "WFC-ENTITY-VALUE" "unterminated EntityValue"
              else
                case getChar () of
                  NONE => fail XmlPos.WellFormedness "WFC-ENTITY-VALUE" "unterminated EntityValue"
                | SOME c =>
                    if c = q andalso fid = startFId then
                      String.concat (List.rev (flushChars (chunksRev, charsRev)))
                    else if c = #"%" then
                      (* PE ref inside EntityValue: forbidden in internal subset! *)
                      (expandPeRef (false, true);
                       loop (flushChars (chunksRev, charsRev), [], totalLen))
                    else if c = #"&" then
                      let val chunks1 = flushChars (chunksRev, charsRev)
                      in
                        case peekChar () of
                          SOME #"#" =>
                            let
                              val _ = getChar ()
                              val isHex =
                                case peekChar () of
                                  SOME #"x" => (ignore (getChar ()); true)
                                | _ => false
                              fun readDigits (ds, dlen) =
                                case getChar () of
                                  NONE => fail XmlPos.WellFormedness "WFC-CHARREF" "unterminated character reference in EntityValue"
                                | SOME #";" => String.implode (List.rev ds)
                                | SOME d => (checkTokLen (dlen + 1); readDigits (d :: ds, dlen + 1))
                              val dig = readDigits ([], 0)
                              val (_, utf8) = decodeCharRef (docVer, dig, isHex, source, pos, entityStack ())
                              val nextLen = totalLen + size utf8
                              val () = checkTokLen nextLen
                            in
                              loop (utf8 :: chunks1, [], nextLen)
                            end
                        | _ =>
                            let
                              val ename = readName ()
                              val () =
                                if namespaces andalso not (XmlName.isNCName ename) then
                                  fail XmlPos.Namespace "NSC-ENTITY-NAME"
                                    ("entity reference name '" ^ ename ^ "' must be an NCName")
                                else ()
                              val () = expectChar #";"
                              val refStr = "&" ^ ename ^ ";"
                              val nextLen = totalLen + size refStr
                              val () = checkTokLen nextLen
                            in
                              loop (refStr :: chunks1, [], nextLen)
                            end
                      end
                    else
                      (checkTokLen (totalLen + 1);
                       loop (chunksRev, c :: charsRev, totalLen + 1))
            end
        in
          loop ([], [], 0)
        end

      (* Read raw quoted AttValue inside ATTLIST (keeping raw text for normalizeAttrValue). *)
      fun readRawAttValue () : string =
        let
          val () = expandPeHere ()
          val startFId = curFrameId ()
          val q =
            case getChar () of
              SOME #"\"" => #"\""
            | SOME #"'" => #"'"
            | _ => fail XmlPos.WellFormedness "WFC-ATTVALUE" "expected quote for attribute default value"
          fun loop (acc, len) =
            let val fid = curFrameId ()
            in
              if fid < startFId then
                fail XmlPos.WellFormedness "WFC-ATTVALUE" "unterminated attribute default value"
              else
                case getChar () of
                  NONE => fail XmlPos.WellFormedness "WFC-ATTVALUE" "unterminated attribute default value"
                | SOME c =>
                    if c = q andalso fid = startFId then
                      String.implode (List.rev acc)
                    else if c = #"<" then
                      fail XmlPos.WellFormedness "WFC-NO-LT-IN-ATTVALUE" "'<' is forbidden in attribute default value"
                    else
                      (checkTokLen (len + 1); loop (c :: acc, len + 1))
            end
        in
          loop ([], 0)
        end

      fun readKeyword () : string =
        (expandPeHere (); readName ())

      fun parseExternalId (allowPublicOnly : bool) : (string option * string option) option =
        let
          val () = expandPeHere ()
          val p6 = peekStr 6
        in
          if p6 = "SYSTEM" then
            let
              val kw = readName ()
              val () =
                if kw <> "SYSTEM" then
                  fail XmlPos.WellFormedness "WFC-DTD" ("expected 'SYSTEM', got '" ^ kw ^ "'")
                else ()
              val () = requireS true
              val sys = readQuotedLiteral false
            in
              SOME (NONE, SOME sys)
            end
          else if p6 = "PUBLIC" then
            let
              val kw = readName ()
              val () =
                if kw <> "PUBLIC" then
                  fail XmlPos.WellFormedness "WFC-DTD" ("expected 'PUBLIC', got '" ^ kw ^ "'")
                else ()
              val () = requireS true
              val pub = readQuotedLiteral true
              val hadSp = skipS true
            in
              if allowPublicOnly then
                case peekChar () of
                  SOME #"\"" =>
                    let val () = if not hadSp then fail XmlPos.WellFormedness "WFC-DTD" "missing space before SystemLiteral" else ()
                    in SOME (SOME pub, SOME (readQuotedLiteral false)) end
                | SOME #"'" =>
                    let val () = if not hadSp then fail XmlPos.WellFormedness "WFC-DTD" "missing space before SystemLiteral" else ()
                    in SOME (SOME pub, SOME (readQuotedLiteral false)) end
                | _ => SOME (SOME pub, NONE)
              else
                let
                  val () = if not hadSp then fail XmlPos.WellFormedness "WFC-DTD" "PUBLIC ExternalID requires whitespace before SystemLiteral" else ()
                  val sys = readQuotedLiteral false
                in
                  SOME (SOME pub, SOME sys)
                end
            end
          else NONE
        end

      fun parseComment (startFId : int, startedInPe : bool) =
        (* Leading "<!--" already consumed. *)
        let
          fun loop () =
            case getChar () of
              NONE => fail XmlPos.WellFormedness "WFC-COMMENT" "unterminated comment in DTD"
            | SOME #"-" =>
                (case peekChar () of
                   SOME #"-" =>
                     (ignore (getChar ());
                      case peekChar () of
                        SOME #">" => (checkDeclEnd (startFId, startedInPe, "comment"); ignore (getChar ()))
                      | _ => fail XmlPos.WellFormedness "WFC-COMMENT" "'--' is forbidden inside XML comments")
                 | _ => loop ())
            | SOME _ => loop ()
        in
          loop ()
        end

      fun parsePI (startFId : int, startedInPe : bool, recordPi : bool) =
        (* Leading "<?" already consumed. *)
        let
          val target = readName ()
          val () =
            if Ascii.eqIgnoreCase (target, "xml") then
              fail XmlPos.WellFormedness "WFC-PI-TARGET" "PI target 'xml' is reserved"
            else if namespaces andalso not (XmlName.isNCName target) then
              fail XmlPos.Namespace "NSC-PI-TARGET" ("PI target '" ^ target ^ "' must be an NCName")
            else ()
          val data =
            case peekChar () of
              SOME #"?" =>
                (ignore (getChar ());
                 checkDeclEnd (startFId, startedInPe, "PI");
                 expectChar #">";
                 "")
            | SOME c =>
                if isSpace c then
                  let
                    val _ = getChar ()
                    fun skipLead () =
                      case peekChar () of
                        SOME ch => if isSpace ch then (ignore (getChar ()); skipLead ()) else ()
                      | NONE => ()
                    val () = skipLead ()
                    fun loop acc =
                      case getChar () of
                        NONE => fail XmlPos.WellFormedness "WFC-PI" "unterminated PI in DTD"
                      | SOME #"?" =>
                          (case peekChar () of
                             SOME #">" =>
                               (checkDeclEnd (startFId, startedInPe, "PI");
                                ignore (getChar ());
                                String.implode (List.rev acc))
                           | _ => loop (#"?" :: acc))
                      | SOME ch => loop (ch :: acc)
                  in
                    loop []
                  end
                else
                  fail XmlPos.WellFormedness "WFC-PI" "expected whitespace or '?>' after PI target"
            | NONE => fail XmlPos.WellFormedness "WFC-PI" "unterminated PI in DTD"
        in
          if recordPi then dtdPIsRev := {target = target, data = data} :: !dtdPIsRev else ()
        end

      fun applyQuantifier cp =
        case peekChar () of
          SOME #"?" => (ignore (getChar ()); XmlDtdCore.OptCp cp)
        | SOME #"*" => (ignore (getChar ()); XmlDtdCore.StarCp cp)
        | SOME #"+" => (ignore (getChar ()); XmlDtdCore.PlusCp cp)
        | _ => cp

      fun parseChildrenGroup (openFId : int, depth : int) : XmlDtdCore.content_particle =
        (* '(' already consumed. *)
        let
          val () = checkDtdDepth depth
          fun parseCp () =
            let val () = skipSDecl ()
            in
              case peekChar () of
                SOME #"(" =>
                  let
                    val fid = curFrameId ()
                    val _ = getChar ()
                    val g = parseChildrenGroup (fid, depth + 1)
                  in
                    applyQuantifier g
                  end
              | _ =>
                  let
                    val nm = readName ()
                    val () = checkDtdQName ("content-model element name", nm)
                  in applyQuantifier (XmlDtdCore.NameCp nm) end
            end

          val first = parseCp ()
          fun loop (sepOpt, accRev) =
            let val () = skipSDecl ()
            in
              case peekChar () of
                SOME #")" =>
                  let
                    val closeFId = curFrameId ()
                    val _ = getChar ()
                    val () =
                      if validating andalso closeFId <> openFId then
                        fail XmlPos.Validity "VC-PE-GROUP-NESTING"
                          "improper parameter entity nesting across content-model group"
                      else ()
                    val items = List.rev accRev
                  in
                    case sepOpt of
                      NONE => XmlDtdCore.SeqCp items
                    | SOME #"," => XmlDtdCore.SeqCp items
                    | SOME #"|" => XmlDtdCore.ChoiceCp items
                    | _ => XmlDtdCore.SeqCp items
                  end
              | SOME #"," =>
                  (case sepOpt of
                     SOME #"|" => fail XmlPos.WellFormedness "WFC-CONTENT-MODEL" "cannot mix ',' and '|' in content model group"
                   | _ => (ignore (getChar ()); loop (SOME #",", parseCp () :: accRev)))
              | SOME #"|" =>
                  (case sepOpt of
                     SOME #"," => fail XmlPos.WellFormedness "WFC-CONTENT-MODEL" "cannot mix ',' and '|' in content model group"
                   | _ => (ignore (getChar ()); loop (SOME #"|", parseCp () :: accRev)))
              | _ => fail XmlPos.WellFormedness "WFC-CONTENT-MODEL" "expected ',', '|', or ')' in content model"
            end
        in
          loop (NONE, [first])
        end

      fun parseElementDecl (declFId : int, startedInPe : bool) =
        let
          val () = requireS true
          val elemName = readName ()
          val () = checkDtdQName ("ELEMENT declaration name", elemName)
          val () = requireS true
          val () = expandPeHere ()
          val spec =
            case peekChar () of
              SOME #"(" =>
                let
                  val gFId = curFrameId ()
                  val _ = getChar ()
                  val () = skipSDecl ()
                in
                  if peekStr 7 = "#PCDATA" then
                    let
                      val _ = List.tabulate (7, fn _ => getChar ())
                      fun readMixed (seen, namesRev) =
                        let val () = skipSDecl ()
                        in
                          case peekChar () of
                            SOME #"|" =>
                              let
                                val _ = getChar ()
                                val () = skipSDecl ()
                                val nm = readName ()
                                val () = checkDtdQName ("Mixed content-model element name", nm)
                                val () =
                                  if validating andalso isSome (XmlMap.find (seen, nm)) then
                                    fail XmlPos.Validity "VC-NO-DUPLICATE-TYPES"
                                      ("duplicate element type '" ^ nm ^ "' in Mixed content model")
                                  else ()
                              in
                                readMixed (XmlMap.insert (seen, nm, ()), nm :: namesRev)
                              end
                          | SOME #")" =>
                              let
                                val closeFId = curFrameId ()
                                val _ = getChar ()
                                val () =
                                  if validating andalso closeFId <> gFId then
                                    fail XmlPos.Validity "VC-PE-GROUP-NESTING"
                                      "improper parameter entity nesting across Mixed content model"
                                  else ()
                                val names = List.rev namesRev
                              in
                                case peekChar () of
                                  SOME #"*" => (ignore (getChar ()); XmlDtdCore.MixedSpec names)
                                | _ =>
                                    if null names then XmlDtdCore.MixedSpec []
                                    else fail XmlPos.WellFormedness "WFC-MIXED"
                                      "Mixed content model with element names must end with ')*'"
                              end
                          | _ => fail XmlPos.WellFormedness "WFC-MIXED" "expected '|' or ')' in Mixed content model"
                        end
                    in
                      readMixed (XmlMap.empty, [])
                    end
                  else
                    let
                      val grp = parseChildrenGroup (gFId, 1)
                      val cp = applyQuantifier grp
                    in
                      XmlDtdCore.ChildrenSpec cp
                    end
                end
            | _ =>
                let val kw = readKeyword ()
                in
                  if kw = "EMPTY" then XmlDtdCore.EmptySpec
                  else if kw = "ANY" then XmlDtdCore.AnySpec
                  else fail XmlPos.WellFormedness "WFC-ELEMENT" ("invalid content spec '" ^ kw ^ "'")
                end
          val () = skipSDecl ()
          val () = checkDeclEnd (declFId, startedInPe, "ELEMENT declaration")
          val () = expectChar #">"
          val () =
            if validating andalso isSome (XmlDtdCore.findElement (!dtdRef, elemName)) then
              fail XmlPos.Validity "VC-UNIQUE-ELEM-DECL"
                ("duplicate ELEMENT declaration for '" ^ elemName ^ "'")
            else ()
          val dfaOpt =
            case spec of
              XmlDtdCore.ChildrenSpec cp =>
                (case XmlDtdCore.compileContentModel (#maxDtdStates limits, cp) of
                   XmlDtdCore.DfaOk dfa => SOME dfa
                 | XmlDtdCore.DfaTooLarge n =>
                     fail XmlPos.Limit "LIMIT-DTD-STATES"
                       ("DTD content model has " ^ Int.toString n ^ " states, exceeding limit")
                 | XmlDtdCore.DfaAmbiguous sym =>
                     if validating then
                       fail XmlPos.Validity "VC-CONTENT-AMBIGUOUS"
                         ("non-deterministic (ambiguous) content model on element '" ^ sym ^ "'")
                     else NONE)
            | _ => NONE
          val () =
            if spec = XmlDtdCore.EmptySpec then
              emptyElems := XmlMap.insert (!emptyElems, elemName, true)
            else ()
          val decl : XmlDtdCore.elem_decl = {
            spec = spec,
            dfa = dfaOpt,
            external = inExternal ()
          }
        in
          dtdRef := XmlDtdCore.addElement (!dtdRef, elemName, decl)
        end

      fun parseAttlistDecl (declFId : int, startedInPe : bool) =
        let
          val () = requireS true
          val elemName = readName ()
          val () = checkDtdQName ("ATTLIST element name", elemName)

          fun parseAttDefs () =
            let
              val hadSp = skipS true
              val () = expandPeHere ()
            in
              case peekChar () of
                SOME #">" =>
                  (checkDeclEnd (declFId, startedInPe, "ATTLIST declaration");
                   ignore (getChar ()))
              | NONE => fail XmlPos.WellFormedness "WFC-ATTLIST" "unterminated ATTLIST declaration"
              | _ =>
                  let
                    val () =
                      if not hadSp then
                        fail XmlPos.WellFormedness "WFC-ATTLIST" "missing whitespace before attribute name in ATTLIST"
                      else ()
                    val attrName = readName ()
                    val () = checkDtdQName ("ATTLIST attribute name", attrName)
                    val () = requireS true
                    val () = expandPeHere ()
                    val attrType =
                      case peekChar () of
                        SOME #"(" =>
                          let
                            val _ = getChar ()
                            fun readEnum (seen, acc) =
                              let
                                val () = skipSDecl ()
                                val tok = readNmtoken ()
                                val () =
                                  if validating andalso isSome (XmlMap.find (seen, tok)) then
                                    fail XmlPos.Validity "VC-NO-DUPLICATE-TOKENS"
                                      ("duplicate token '" ^ tok ^ "' in enumeration")
                                  else ()
                                val seen' = XmlMap.insert (seen, tok, ())
                                val () = skipSDecl ()
                              in
                                case peekChar () of
                                  SOME #"|" => (ignore (getChar ()); readEnum (seen', tok :: acc))
                                | SOME #")" => (ignore (getChar ()); XmlDtdCore.Enumeration (List.rev (tok :: acc)))
                                | _ => fail XmlPos.WellFormedness "WFC-ATTLIST" "expected '|' or ')' in enumeration"
                              end
                          in
                            readEnum (XmlMap.empty, [])
                          end
                      | _ =>
                          let val kw = readKeyword ()
                          in
                            if kw = "CDATA" then XmlDtdCore.CData
                            else if kw = "ID" then XmlDtdCore.Id
                            else if kw = "IDREF" then XmlDtdCore.IdRef
                            else if kw = "IDREFS" then XmlDtdCore.IdRefs
                            else if kw = "ENTITY" then XmlDtdCore.Entity
                            else if kw = "ENTITIES" then XmlDtdCore.Entities
                            else if kw = "NMTOKEN" then XmlDtdCore.Nmtoken
                            else if kw = "NMTOKENS" then XmlDtdCore.Nmtokens
                            else if kw = "NOTATION" then
                              let
                                val () = requireS true
                                val () = expandPeHere ()
                                val () = expectChar #"("
                                fun readNots (seen, acc) =
                                  let
                                    val () = skipSDecl ()
                                    val nm = readName ()
                                    val () =
                                      if validating andalso isSome (XmlMap.find (seen, nm)) then
                                        fail XmlPos.Validity "VC-NO-DUPLICATE-TOKENS"
                                          ("duplicate notation '" ^ nm ^ "' in NOTATION attribute")
                                      else ()
                                    val () = notationRefsToCheck := nm :: !notationRefsToCheck
                                    val seen' = XmlMap.insert (seen, nm, ())
                                    val () = skipSDecl ()
                                  in
                                    case peekChar () of
                                      SOME #"|" => (ignore (getChar ()); readNots (seen', nm :: acc))
                                    | SOME #")" => (ignore (getChar ()); XmlDtdCore.NotationAttr (List.rev (nm :: acc)))
                                    | _ => fail XmlPos.WellFormedness "WFC-ATTLIST" "expected '|' or ')' in NOTATION list"
                                  end
                              in
                                readNots (XmlMap.empty, [])
                              end
                            else fail XmlPos.WellFormedness "WFC-ATTLIST" ("unknown attribute type '" ^ kw ^ "'")
                          end

                    val () = requireS true
                    val () = expandPeHere ()
                    val defaultDecl =
                      case peekChar () of
                        SOME #"#" =>
                          let
                            val _ = getChar ()
                            val kw = readName ()
                          in
                            if kw = "REQUIRED" then XmlDtdCore.Required
                            else if kw = "IMPLIED" then XmlDtdCore.Implied
                            else if kw = "FIXED" then
                              let
                                val () = requireS true
                                val rawDef = readRawAttValue ()
                                val (normDef, _, _) =
                                  normalizeAttrValue {
                                    cfg = cfg, ver = docVer, dtd = !dtdRef,
                                    raw = rawDef, attrType = attrType, standalone = standalone,
                                    source = source, pos = pos, stack = entityStack (),
                                    expCount = expCount, expBytes = expBytes
                                  }
                              in
                                XmlDtdCore.Fixed normDef
                              end
                            else fail XmlPos.WellFormedness "WFC-ATTLIST" ("unknown default decl '#" ^ kw ^ "'")
                          end
                      | _ =>
                          let
                            val rawDef = readRawAttValue ()
                            val (normDef, _, _) =
                              normalizeAttrValue {
                                cfg = cfg, ver = docVer, dtd = !dtdRef,
                                raw = rawDef, attrType = attrType, standalone = standalone,
                                source = source, pos = pos, stack = entityStack (),
                                expCount = expCount, expBytes = expBytes
                              }
                          in
                            XmlDtdCore.Default normDef
                          end

                    (* Validity constraints on ATTLIST declarations *)
                    val alreadyDeclared = isSome (XmlDtdCore.findAttr (!dtdRef, elemName, attrName))
                    val () =
                      if validating then
                        case attrType of
                          XmlDtdCore.Id =>
                            let
                              val () =
                                case defaultDecl of
                                  XmlDtdCore.Required => ()
                                | XmlDtdCore.Implied => ()
                                | _ => fail XmlPos.Validity "VC-ID-DEFAULT"
                                    ("ID attribute '" ^ attrName ^ "' must be #IMPLIED or #REQUIRED")
                              val () =
                                if alreadyDeclared then ()
                                else
                                  case XmlMap.find (!idAttrsPerElem, elemName) of
                                    SOME prev =>
                                      if prev <> attrName then
                                        fail XmlPos.Validity "VC-ONE-ID-PER-ELEM"
                                          ("element '" ^ elemName ^ "' declares more than one ID attribute")
                                      else ()
                                  | NONE => idAttrsPerElem := XmlMap.insert (!idAttrsPerElem, elemName, attrName)
                            in () end
                        | XmlDtdCore.NotationAttr _ =>
                            if alreadyDeclared then ()
                            else
                              (case XmlMap.find (!notationAttrsPerElem, elemName) of
                                 SOME prev =>
                                   if prev <> attrName then
                                     fail XmlPos.Validity "VC-ONE-NOTATION-PER-ELEM"
                                       ("element '" ^ elemName ^ "' declares more than one NOTATION attribute")
                                   else ()
                               | NONE => notationAttrsPerElem := XmlMap.insert (!notationAttrsPerElem, elemName, attrName))
                        | _ => ()
                      else ()

                    val def : XmlDtdCore.attr_def = {
                      name = attrName,
                      attrType = attrType,
                      defaultDecl = defaultDecl,
                      external = inExternal ()
                    }
                    val () =
                      if validating then
                        case defaultDecl of
                          XmlDtdCore.Default _ => defaultAttrChecks := (elemName, def) :: !defaultAttrChecks
                        | XmlDtdCore.Fixed _ => defaultAttrChecks := (elemName, def) :: !defaultAttrChecks
                        | _ => ()
                      else ()
                    val () =
                      if not (!stopUsingDecls) then
                        dtdRef := XmlDtdCore.addAttrDef (!dtdRef, elemName, def)
                      else ()
                  in
                    parseAttDefs ()
                  end
            end
        in
          parseAttDefs ()
        end

      fun parseEntityDecl (declFId : int, startedInPe : bool) =
        let
          val () = requireS true
          val () = expandPeHere ()
          val isPe =
            case peekChar () of
              SOME #"%" =>
                let
                  val _ = getChar ()
                  (* Note: % followed by S is a PE declaration! *)
                  val () = requireS true
                in true end
            | _ => false
          val entName = readName ()
          val () =
            if namespaces andalso not (XmlName.isNCName entName) then
              fail XmlPos.Namespace "NSC-ENTITY-NAME"
                ("entity name '" ^ entName ^ "' must be an NCName")
            else ()
          val () = requireS true
          val () = expandPeHere ()
          val decl =
            case peekChar () of
              SOME #"\"" => XmlDtdCore.InternalEntity {value = readEntityValue (), external = inExternal ()}
            | SOME #"'" => XmlDtdCore.InternalEntity {value = readEntityValue (), external = inExternal ()}
            | _ =>
                (case parseExternalId false of
                   SOME (pubOpt, SOME sys) =>
                     let
                       val hadSp = skipS true
                       val () = expandPeHere ()
                     in
                       if not isPe andalso peekStr 5 = "NDATA" then
                         let
                           val () = if not hadSp then fail XmlPos.WellFormedness "WFC-ENTITY" "missing space before NDATA" else ()
                           val kw = readName ()
                           val () =
                             if kw <> "NDATA" then
                               fail XmlPos.WellFormedness "WFC-ENTITY" ("expected 'NDATA', got '" ^ kw ^ "'")
                             else ()
                           val () = requireS true
                           val notName = readName ()
                           val () =
                             if namespaces andalso not (XmlName.isNCName notName) then
                               fail XmlPos.Namespace "NSC-NOTATION-NAME"
                                 ("notation name '" ^ notName ^ "' must be an NCName")
                             else ()
                           val () = notationRefsToCheck := notName :: !notationRefsToCheck
                         in
                           XmlDtdCore.UnparsedEntity {
                             name = entName,
                             publicId = pubOpt,
                             systemId = sys,
                             notationName = notName,
                             baseUri = curBase ()
                           }
                         end
                       else
                         XmlDtdCore.ExternalEntity {
                           publicId = pubOpt,
                           systemId = sys,
                           baseUri = curBase (),
                           external = inExternal ()
                         }
                     end
                 | _ => fail XmlPos.WellFormedness "WFC-ENTITY" "expected EntityValue or ExternalID in ENTITY declaration")
          val () = skipSDecl ()
          val () = checkDeclEnd (declFId, startedInPe, "ENTITY declaration")
          val () = expectChar #">"
        in
          if !stopUsingDecls then ()
          else if isPe then
            dtdRef := XmlDtdCore.addParamEntity (!dtdRef, entName, decl)
          else
            dtdRef := XmlDtdCore.addGeneralEntity (!dtdRef, entName, decl)
        end

      fun parseNotationDecl (declFId : int, startedInPe : bool) =
        let
          val () = requireS true
          val notName = readName ()
          val () =
            if namespaces andalso not (XmlName.isNCName notName) then
              fail XmlPos.Namespace "NSC-NOTATION-NAME"
                ("notation name '" ^ notName ^ "' must be an NCName")
            else ()
          val () = requireS true
          val (pubOpt, sysOpt) =
            case parseExternalId true of
              SOME pair => pair
            | NONE => fail XmlPos.WellFormedness "WFC-NOTATION" "expected ExternalID or PublicID in NOTATION declaration"
          val () = skipSDecl ()
          val () = checkDeclEnd (declFId, startedInPe, "NOTATION declaration")
          val () = expectChar #">"
          val () =
            if validating andalso isSome (XmlDtdCore.findNotation (!dtdRef, notName)) then
              fail XmlPos.Validity "VC-UNIQUE-NOTATION"
                ("duplicate NOTATION declaration for '" ^ notName ^ "'")
            else ()
          val info : XmlDtdCore.notation_info = {
            name = notName,
            publicId = pubOpt,
            systemId = sysOpt,
            baseUri = curBase ()
          }
        in
          dtdRef := XmlDtdCore.addNotation (!dtdRef, info)
        end

      fun skipIgnoreSection () =
        let
          fun loop depth =
            case getChar () of
              NONE => fail XmlPos.WellFormedness "WFC-COND-SECT" "unterminated IGNORE conditional section"
            | SOME #"<" =>
                if peekStr 2 = "![" then
                  (ignore (getChar ()); ignore (getChar ()); loop (depth + 1))
                else loop depth
            | SOME #"]" =>
                if peekStr 2 = "]>" then
                  (ignore (getChar ()); ignore (getChar ());
                   if depth = 0 then () else loop (depth - 1))
                else loop depth
            | SOME _ => loop depth
        in
          loop 0
        end

      (* Parse declarations inside internal subset (`stopAtBracket = true`),
         external subset (`stopAtBracket = false, stopAtCondEnd = false`),
         or an INCLUDE conditional section (`stopAtCondEnd = true`). *)
      fun parseSubset (stopAtBracket : bool, stopAtCondEnd : bool, condDepth : int) =
        let
          val () = checkDtdDepth condDepth
          fun loop () =
            let val _ = skipS false
            in
              case peekChar () of
                NONE =>
                  if stopAtBracket then
                    fail XmlPos.WellFormedness "WFC-DTD" "unterminated internal DTD subset"
                  else if stopAtCondEnd then
                    fail XmlPos.WellFormedness "WFC-COND-SECT" "unterminated INCLUDE conditional section"
                  else ()
              | SOME #"]" =>
                  if stopAtBracket then (ignore (getChar ()); ())
                  else if stopAtCondEnd andalso peekStr 3 = "]]>" then
                    (ignore (getChar ()); ignore (getChar ()); ignore (getChar ()); ())
                  else fail XmlPos.WellFormedness "WFC-DTD" "unexpected ']' in DTD"
              | SOME #"%" =>
                  (ignore (getChar ());
                   dtdRef := XmlDtdCore.setSawParamEntityRef (!dtdRef, true);
                   expandPeRef (true, false);
                   loop ())
              | SOME #"<" =>
                  let
                    val dFId = curFrameId ()
                    val inPe = curIsPeFrame ()
                    val _ = getChar ()
                  in
                    case getChar () of
                      SOME #"?" => (parsePI (dFId, inPe, stopAtBracket); loop ())
                    | SOME #"!" =>
                        (case peekChar () of
                           SOME #"-" =>
                             (ignore (getChar ()); expectChar #"-"; parseComment (dFId, inPe); loop ())
                         | SOME #"[" =>
                             if not (inExternal ()) then
                               fail XmlPos.WellFormedness "WFC-COND-SECT"
                                 "conditional sections are forbidden in the internal DTD subset"
                             else
                               let
                                 val _ = getChar ()
                                 val () = skipSDecl ()
                                 val kw = readKeyword ()
                                 val () = skipSDecl ()
                                 val openBrFId = curFrameId ()
                                 val () = expectChar #"["
                                 val () =
                                   if validating andalso openBrFId <> dFId then
                                     fail XmlPos.Validity "VC-PE-COND-NESTING"
                                       "improper parameter entity nesting across conditional section '['"
                                   else ()
                               in
                                 if kw = "INCLUDE" then (parseSubset (false, true, condDepth + 1); loop ())
                                 else if kw = "IGNORE" then (skipIgnoreSection (); loop ())
                                 else fail XmlPos.WellFormedness "WFC-COND-SECT"
                                   ("expected INCLUDE or IGNORE, got '" ^ kw ^ "'")
                               end
                         | _ =>
                             let val kw = readName ()
                             in
                               if kw = "ELEMENT" then (parseElementDecl (dFId, inPe); loop ())
                               else if kw = "ATTLIST" then (parseAttlistDecl (dFId, inPe); loop ())
                               else if kw = "ENTITY" then (parseEntityDecl (dFId, inPe); loop ())
                               else if kw = "NOTATION" then (parseNotationDecl (dFId, inPe); loop ())
                               else fail XmlPos.WellFormedness "WFC-DTD" ("unknown DTD declaration '<!" ^ kw ^ "'")
                             end)
                    | _ => fail XmlPos.WellFormedness "WFC-DTD" "unexpected markup in DTD"
                  end
              | SOME c =>
                  fail XmlPos.WellFormedness "WFC-DTD"
                    ("unexpected character '" ^ Char.toString c ^ "' in DTD")
            end
        in
          loop ()
        end

      (* ---- Drive DOCTYPE header, internal subset, and external subset ---- *)
      val () = pushFrame {name = NONE, text = raw, idx = ref 0, isExternal = false, baseUri = baseUri}
      val () = requireS false
      val rootName = readName ()
      val () = checkDtdQName ("DOCTYPE root name", rootName)
      val hadSp = skipS false
      val (pubOpt, sysOpt) =
        case parseExternalId false of
          SOME (p, SOME s) =>
            let
              val () = if not hadSp then fail XmlPos.WellFormedness "WFC-DOCTYPE" "missing space before ExternalID in DOCTYPE" else ()
              val () = dtdRef := XmlDtdCore.setHasExternalSubset (!dtdRef, true)
            in (p, SOME s) end
        | _ => (NONE, NONE)
      val _ = skipS false
      val () =
        case peekChar () of
          SOME #"[" =>
            (ignore (getChar ());
             parseSubset (true, false, 0);
             ignore (skipS false))
        | _ => ()
      val () = expectChar #">"
      val () =
        (popEmpty ();
         case !frames of
           [] => ()
         | _ => fail XmlPos.WellFormedness "WFC-DOCTYPE" "trailing characters after DOCTYPE declaration")

      (* Now process external DTD subset if present (internal subset takes precedence!). *)
      val () =
        case sysOpt of
          NONE => ()
        | SOME sys =>
            (case resolveExternal {cfg = cfg, docVer = docVer, publicId = pubOpt,
                                   systemId = sys, baseUri = baseUri,
                                   source = source, pos = pos, stack = []} of
               (SOME {text, baseUri = extBase}, _) =>
                 (pushFrame {name = NONE, text = text, idx = ref 0, isExternal = true, baseUri = extBase};
                  parseSubset (false, false, 0))
             | (_, SOME catalogEnts) =>
                 Vector.app
                   (fn (ename, eval) =>
                     dtdRef := XmlDtdCore.addGeneralEntity
                       (!dtdRef, ename, XmlDtdCore.InternalEntity {value = eval, external = true}))
                   catalogEnts
             | (NONE, NONE) =>
                 if validating then
                   fail XmlPos.ExternalEntity "EXT-DTD-UNRESOLVED"
                     ("external DTD subset '" ^ sys ^ "' could not be resolved")
                 else
                   dtdRef := XmlDtdCore.setAllProcessed (!dtdRef, false))

      (* Post-DTD validity checks *)
      val () =
        if validating then
          let
            val d = !dtdRef
            val () =
              List.app
                (fn nm =>
                  case XmlDtdCore.findNotation (d, nm) of
                    SOME _ => ()
                  | NONE => fail XmlPos.Validity "VC-NOTATION-DECLARED"
                      ("referenced notation '" ^ nm ^ "' is not declared"))
                (!notationRefsToCheck)
            val () =
              XmlMap.foldli
                (fn (elemName, _, ()) =>
                  case XmlMap.find (!emptyElems, elemName) of
                    SOME true =>
                      fail XmlPos.Validity "VC-NO-NOTATION-ON-EMPTY"
                        ("EMPTY element '" ^ elemName ^ "' cannot have a NOTATION attribute")
                  | _ => ())
                () (!notationAttrsPerElem)
            val () =
              List.app
                (fn (_, def : XmlDtdCore.attr_def) =>
                  let
                    val v =
                      case #defaultDecl def of
                        XmlDtdCore.Default s => s
                      | XmlDtdCore.Fixed s => s
                      | _ => ""
                  in
                    validateAttrValueSyntax {
                      dtd = d, attrType = #attrType def, value = v,
                      namespaces = namespaces, checkRefs = false,
                      source = source, pos = pos, stack = []
                    }
                  end)
                (!defaultAttrChecks)
          in () end
        else ()
    in
      {name = rootName, publicId = pubOpt, systemId = sysOpt, dtd = !dtdRef, dtdPIs = List.rev (!dtdPIsRev)}
    end
end
