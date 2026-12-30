(* Internal shared XML traversal, attribute lookup, strict XML parsing,
   and XSD real formatting/parsing helpers for `CubeSchemaCodec` and `CubeXmla`. *)
structure CubeXmlUtil =
struct
  fun elLocalName (e : Xml.element) : string = #localName (#name e)
  fun elLocalLower (e : Xml.element) : string = CubeUtil.lowerAscii (elLocalName e)

  fun childElements (e : Xml.element) : Xml.element list =
    List.mapPartial
      (fn Xml.Element child => SOME child
        | _ => NONE)
      (#children e)

  fun childElementsNamed (e : Xml.element, nameLower : string) : Xml.element list =
    List.filter (fn c => elLocalLower c = nameLower) (childElements e)

  fun firstChildNamed (e : Xml.element, nameLower : string) : Xml.element option =
    List.find (fn c => elLocalLower c = nameLower) (childElements e)

  fun elementText (e : Xml.element) : string =
    let
      val parts =
        List.mapPartial
          (fn Xml.Text s => SOME s
            | _ => NONE)
          (#children e)
    in
      String.concat parts
    end

  fun findAttr (e : Xml.element, attrName : string) : string option =
    let
      val attrs = #attributes e
      val exact = List.find (fn a => #localName (#name a) = attrName) attrs
    in
      case exact of
        SOME a => SOME (#value a)
      | NONE =>
          let val low = CubeUtil.lowerAscii attrName
          in
            case List.find (fn a => CubeUtil.lowerAscii (#localName (#name a)) = low) attrs of
              SOME a => SOME (#value a)
            | NONE => NONE
          end
    end

  fun findAttrUri (e : Xml.element, uri : string, attrName : string) : string option =
    let val low = CubeUtil.lowerAscii attrName
    in
      case List.find (fn a =>
             #uri (#name a) = SOME uri
             andalso CubeUtil.lowerAscii (#localName (#name a)) = low) (#attributes e) of
        SOME a => SOME (#value a)
      | NONE => NONE
    end

  fun rejectUnexpandedEntities (mkErr : string -> exn) (e : Xml.element) : unit =
    let
      fun loop [] = ()
        | loop (cur :: rest) =
            let
              fun pushChildren ([], st) = st
                | pushChildren (Xml.UnexpandedEntity nm :: _, _) =
                    raise (mkErr ("Unexpanded XML entity '&" ^ nm ^ ";' is not permitted"))
                | pushChildren (Xml.Element ch :: cs, st) = pushChildren (cs, ch :: st)
                | pushChildren (_ :: cs, st) = pushChildren (cs, st)
            in
              loop (pushChildren (#children cur, rest))
            end
    in
      loop [e]
    end

  fun parseXmlWithLimits (mkErr : string -> exn) (limits : CubeVal.limits) (label : string) (xml : string) : Xml.document =
    let
      val maxBytes = #maxSchemaBytes limits
      val maxDepth = #maxXmlDepth limits
      val () =
        if maxBytes < 0 then
          raise (mkErr (label ^ " limit maxSchemaBytes must be non-negative"))
        else if maxDepth < 0 then
          raise (mkErr (label ^ " limit maxXmlDepth must be non-negative"))
        else if String.size xml > maxBytes then
          raise (mkErr (label ^ " payload (" ^ Int.toString (String.size xml) ^
                        " bytes) exceeds maxSchemaBytes (" ^ Int.toString maxBytes ^ ")"))
        else ()
      val xlimits : XmlConfig.limits = {
        maxInputBytes = SOME maxBytes,
        maxElementDepth = SOME maxDepth,
        maxEntityDepth = #maxEntityDepth XmlConfig.defaultLimits,
        maxEntityExpansions = #maxEntityExpansions XmlConfig.defaultLimits,
        maxExpandedBytes = SOME maxBytes,
        maxAttributes = #maxAttributes XmlConfig.defaultLimits,
        maxTokenBytes = SOME maxBytes,
        maxDtdStates = #maxDtdStates XmlConfig.defaultLimits
      }
      val cfg = XmlConfig.withLimits xlimits (XmlConfig.withResolver XmlConfig.Deny XmlConfig.default)
      val doc =
        Xml.parseWith cfg xml
        handle XmlPos.XmlError e => raise (mkErr (XmlPos.formatError e))
      val () = rejectUnexpandedEntities mkErr (#root doc)
    in
      doc
    end

  fun formatRealXml (r : real) : string =
    if Real.isNan r then "NaN"
    else if not (Real.isFinite r) then
      if Real.signBit r then "-INF" else "INF"
    else if Real.== (r, 0.0) then "0"
    else CubeUtil.tildeToMinus (Real.toString r)

  fun parseRealXml (s : string) : real option =
    let val t = CubeUtil.trimAscii s
    in
      case CubeUtil.lowerAscii t of
        "nan" => SOME (0.0 / 0.0)
      | "inf" => SOME (1.0 / 0.0)
      | "+inf" => SOME (1.0 / 0.0)
      | "-inf" => SOME (~1.0 / 0.0)
      | _ => CubeUtil.parseStrictReal false t
    end
end
