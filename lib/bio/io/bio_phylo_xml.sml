(* Demand-loaded PhyloXML 1.10 codec over lib/xml, translating bidirectionally
   between Xml.document and BioPhylo.tree while preserving taxonomy, confidence
   values, evolutionary events, and branch colors. *)

(* Implements: BIO_PHYLO_XML *)
structure BioPhyloXml :> BIO_PHYLO_XML =
struct
  (* ---- Types ---- *)

  type confidence = {
    kind : string,
    value : real
  }

  type taxonomy = {
    id : string option,
    code : string option,
    scientificName : string option,
    commonName : string option,
    rank : string option
  }

  type events = {
    duplications : int option,
    speciations : int option,
    losses : int option,
    eventType : string option
  }

  type phylo_record = {
    name : string option,
    description : string option,
    tree : BioPhylo.tree,
    taxonomies : (int * taxonomy) list,
    confidences : (int * confidence list) list,
    events : (int * events) list,
    branchColors : (int * {r : int, g : int, b : int}) list
  }

  (* ---- Error Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | XmlPos.XmlError err =>
        let
          val kind =
            case #category err of
              XmlPos.Limit => BioError.LimitExceeded
            | _ => BioError.Format
        in
          failBio (kind, "XML_" ^ #code err, XmlPos.formatError err)
        end
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded in BioPhyloXml")
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "index out of bounds in BioPhyloXml")
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation size exceeded in BioPhyloXml")
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in BioPhyloXml")
    | _ =>
        failBio (BioError.Format, "PHYLOXML_ERROR", exnMessage exn)

  (* ---- Numeric / XML Helpers ---- *)

  val phyloXmlNs : string = "http://www.phyloxml.org"

  fun parseRealExact (s : string) : real option =
    let
      val t = Ascii.trim s
      val n = String.size t
      fun scanDigits i =
        if i < n andalso Ascii.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
    in
      if n = 0 then NONE
      else
        let
          val (neg, i0) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val i1 = scanDigits i0
          val hasIntDigits = i1 > i0
          val (hasDot, i2, hasFracDigits, i3) =
            if i1 < n andalso String.sub (t, i1) = #"." then
              let val j = scanDigits (i1 + 1) in
                (true, i1 + 1, j > i1 + 1, j)
              end
            else
              (false, i1, false, i1)
        in
          if not hasIntDigits andalso not hasFracDigits then NONE
          else
            let
              val (expOk, expNeg, expStart, expEnd) =
                if i3 < n andalso (String.sub (t, i3) = #"e" orelse String.sub (t, i3) = #"E") then
                  let
                    val (eneg, e0) =
                      if i3 + 1 < n andalso String.sub (t, i3 + 1) = #"-" then (true, i3 + 2)
                      else if i3 + 1 < n andalso String.sub (t, i3 + 1) = #"+" then (false, i3 + 2)
                      else (false, i3 + 1)
                    val e1 = scanDigits e0
                  in
                    (e1 > e0, eneg, e0, e1)
                  end
                else
                  (true, false, i3, i3)
            in
              if not expOk orelse expEnd <> n then NONE
              else
                let
                  val cb = CharBuf.new (n + 4)
                  val () = if neg then CharBuf.pushChar (cb, #"~") else ()
                  val () =
                    if hasIntDigits then
                      CharBuf.pushSubstring (cb, Substring.substring (t, i0, i1 - i0))
                    else
                      CharBuf.pushChar (cb, #"0")
                  val () =
                    if hasDot then
                      (CharBuf.pushChar (cb, #".");
                       if hasFracDigits then
                         CharBuf.pushSubstring (cb, Substring.substring (t, i2, i3 - i2))
                       else
                         CharBuf.pushChar (cb, #"0"))
                    else ()
                  val () =
                    if expEnd > expStart then
                      (CharBuf.pushChar (cb, #"e");
                       if expNeg then CharBuf.pushChar (cb, #"~") else ();
                       CharBuf.pushSubstring (cb, Substring.substring (t, expStart, expEnd - expStart)))
                    else ()
                in
                  case Real.fromString (CharBuf.toString cb) of
                    SOME v => if Real.isFinite v then SOME v else NONE
                  | NONE => NONE
                end
            end
        end
    end

  fun parseIntExact (s : string) : int option =
    let
      val t = Ascii.trim s
      val len = String.size t
    in
      if len = 0 then NONE
      else
        let
          val (neg, start) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun allDigits i =
            if i >= len then true
            else Ascii.isDigit (String.sub (t, i)) andalso allDigits (i + 1)
        in
          if start >= len orelse not (allDigits start) then NONE
          else
            let
              val mag = String.extract (t, start, NONE)
              val norm = if neg then "~" ^ mag else mag
            in
              (Int.fromString norm) handle Overflow => NONE
            end
        end
    end

  fun tildeToMinus (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun formatInt (n : int) : string = tildeToMinus (Int.toString n)

  fun formatReal (r : real) : string =
    if not (Real.isFinite r) then
      failBio (BioError.InvalidArgument, "NON_FINITE_REAL",
               "PhyloXML real value must be finite")
    else if Real.== (r, 0.0) then "0.0"
    else tildeToMinus (Real.toString r)

  fun isPhyloNs (el : Xml.element) : bool =
    case #uri (#name el) of
      NONE => true
    | SOME u => u = phyloXmlNs

  fun localNameOf (el : Xml.element) : string = #localName (#name el)

  fun childrenNamed (el : Xml.element, lname : string) : Xml.element list =
    List.filter (fn ch => isPhyloNs ch andalso localNameOf ch = lname) (Xml.childElements el)

  fun firstChildNamed (el : Xml.element, lname : string) : Xml.element option =
    case childrenNamed (el, lname) of
      x :: _ => SOME x
    | [] => NONE

  fun childTextOpt (el : Xml.element, lname : string) : string option =
    case firstChildNamed (el, lname) of
      NONE => NONE
    | SOME ch =>
        let val t = Ascii.trim (Xml.textContent ch)
        in if t = "" then NONE else SOME t end

  fun qname (lname : string) : XmlName.qname =
    {uri = SOME phyloXmlNs, localName = lname, prefix = NONE}

  fun mkAttr (lname : string, v : string) : Xml.attribute =
    {
      name = {uri = NONE, localName = lname, prefix = NONE},
      value = v,
      attrType = XmlDtd.CData,
      specified = true
    }

  fun mkElem (lname : string, attrs : Xml.attribute list, children : Xml.node list) : Xml.element =
    {
      name = qname lname,
      namespaces = [],
      attributes = attrs,
      children = children
    }

  fun mkTextElem (lname : string, attrs : Xml.attribute list, txt : string) : Xml.element =
    mkElem (lname, attrs, if txt = "" then [] else [Xml.Text txt])

  (* ---- Parsing from Xml.document ---- *)

  fun checkDepth (lim : BioLimits.limits, d : int) : unit =
    case #maxTreeDepth lim of
      NONE => ()
    | SOME maxD =>
        if d > maxD then
          failBio (BioError.LimitExceeded, "MAX_TREE_DEPTH",
                   "PhyloXML clade depth " ^ Int.toString d ^ " exceeds maxTreeDepth " ^ Int.toString maxD)
        else ()

  fun parseTaxonomy (el : Xml.element) : taxonomy =
    {
      id = childTextOpt (el, "id"),
      code = childTextOpt (el, "code"),
      scientificName = childTextOpt (el, "scientific_name"),
      commonName = childTextOpt (el, "common_name"),
      rank = childTextOpt (el, "rank")
    }

  fun parseEvents (el : Xml.element) : events =
    let
      fun optInt lname =
        case childTextOpt (el, lname) of
          NONE => NONE
        | SOME s =>
            case parseIntExact s of
              SOME v =>
                if v < 0 then
                  failBio (BioError.Format, "INVALID_EVENT_COUNT",
                           "negative integer in <" ^ lname ^ ">: '" ^ s ^ "'")
                else SOME v
            | NONE => failBio (BioError.Format, "INVALID_EVENT_COUNT",
                               "invalid integer in <" ^ lname ^ ">: '" ^ s ^ "'")
    in
      {
        duplications = optInt "duplications",
        speciations = optInt "speciations",
        losses = optInt "losses",
        eventType = childTextOpt (el, "type")
      }
    end

  fun parseColor (el : Xml.element) : {r : int, g : int, b : int} =
    let
      fun parseComp lname =
        case childTextOpt (el, lname) of
          NONE => 0
        | SOME s =>
            case parseIntExact s of
              SOME v =>
                if v < 0 orelse v > 255 then
                  failBio (BioError.Format, "INVALID_COLOR",
                           "RGB component out of 0..255 in <" ^ lname ^ ">")
                else v
            | NONE =>
                failBio (BioError.Format, "INVALID_COLOR",
                         "invalid integer in <" ^ lname ^ ">: '" ^ s ^ "'")
    in
      {r = parseComp "red", g = parseComp "green", b = parseComp "blue"}
    end

  fun parsePhylogeny (lim : BioLimits.limits, phyEl : Xml.element) : phylo_record =
    let
      val phyName = childTextOpt (phyEl, "name")
      val phyDesc = childTextOpt (phyEl, "description")
      val isRooted =
        case Xml.attrVal (phyEl, "rooted") of
          NONE => true
        | SOME v =>
            let val vl = Ascii.toLower (Ascii.trim v)
            in
              if vl = "false" orelse vl = "0" then false
              else if vl = "true" orelse vl = "1" then true
              else failBio (BioError.Format, "INVALID_ROOTED_ATTR",
                            "invalid rooted attribute '" ^ v ^ "' on <phylogeny>")
            end
      val rootClade =
        case firstChildNamed (phyEl, "clade") of
          SOME c => c
        | NONE => failBio (BioError.Format, "MISSING_CLADE", "<phylogeny> missing root <clade>")

      val nextId = ref 0
      val taxAcc : (int * taxonomy) list ref = ref []
      val confAcc : (int * confidence list) list ref = ref []
      val evAcc : (int * events) list ref = ref []
      val colAcc : (int * {r : int, g : int, b : int}) list ref = ref []

      datatype frame =
          Visit of Xml.element * int
        | Build of {
            id : int,
            name : string option,
            branchLength : real option,
            support : real option,
            nChildren : int
          }

      val work = ref [Visit (rootClade, 1)]
      val res : BioPhylo.node list ref = ref []

      fun popN (0, acc, xs) = (acc, xs)
        | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
        | popN (_, _, []) = raise Subscript
    in
      while not (List.null (!work)) do
        (case !work of
           Visit (clEl, depth) :: rest =>
             let
               val () = checkDepth (lim, depth)
               val nid = !nextId
               val () = nextId := nid + 1
               val cname = childTextOpt (clEl, "name")
               val blenStrOpt =
                 case childTextOpt (clEl, "branch_length") of
                   SOME s => SOME s
                 | NONE => Xml.attrVal (clEl, "branch_length")
               val blenOpt =
                 case blenStrOpt of
                   NONE => NONE
                 | SOME s =>
                     case parseRealExact s of
                       SOME r => SOME r
                     | NONE => failBio (BioError.Format, "INVALID_BRANCH_LENGTH",
                                        "invalid branch_length '" ^ s ^ "'")
               val confList =
                 List.map (fn cel =>
                   let
                     val kind = Option.getOpt (Xml.attrVal (cel, "type"), "unknown")
                     val txt = Ascii.trim (Xml.textContent cel)
                     val v =
                       case parseRealExact txt of
                         SOME r => r
                       | NONE => failBio (BioError.Format, "INVALID_CONFIDENCE",
                                          "invalid <confidence> value '" ^ txt ^ "'")
                   in
                     {kind = kind, value = v}
                   end) (childrenNamed (clEl, "confidence"))
               val () =
                 if not (List.null confList) then
                   confAcc := (nid, confList) :: (!confAcc)
                 else ()
               val supOpt =
                 case confList of
                   {value, ...} :: _ => SOME value
                 | [] => NONE
               val () =
                 case firstChildNamed (clEl, "taxonomy") of
                   SOME tel => taxAcc := (nid, parseTaxonomy tel) :: (!taxAcc)
                 | NONE => ()
               val () =
                 case firstChildNamed (clEl, "events") of
                   SOME eel => evAcc := (nid, parseEvents eel) :: (!evAcc)
                 | NONE => ()
               val () =
                 case firstChildNamed (clEl, "color") of
                   SOME colEl => colAcc := (nid, parseColor colEl) :: (!colAcc)
                 | NONE => ()
               val subClades = childrenNamed (clEl, "clade")
               val f = Build {
                 id = nid,
                 name = cname,
                 branchLength = blenOpt,
                 support = supOpt,
                 nChildren = List.length subClades
               }
             in
               work := List.foldr (fn (sc, acc) => Visit (sc, depth + 1) :: acc) (f :: rest) subClades
             end
         | Build {id, name, branchLength, support, nChildren} :: rest =>
             let
               val (kids, rem) = popN (nChildren, [], !res)
               val nd = BioPhylo.Node {
                 id = id,
                 name = name,
                 branchLength = branchLength,
                 support = support,
                 meta = [],
                 children = kids
               }
             in
               work := rest;
               res := nd :: rem
             end
         | [] => ());

      case !res of
        [rootNode] =>
          {
            name = phyName,
            description = phyDesc,
            tree = {name = phyName, rooted = isRooted, root = rootNode},
            taxonomies = List.rev (!taxAcc),
            confidences = List.rev (!confAcc),
            events = List.rev (!evAcc),
            branchColors = List.rev (!colAcc)
          }
      | _ => failBio (BioError.Format, "INVALID_CLADE", "failed to assemble PhyloXML clade tree")
    end

  fun fromXml (lim : BioLimits.limits) (doc : Xml.document) : phylo_record list =
    (BioLimits.validate lim;
     let
       val rootEl = #root doc
     in
       if not (isPhyloNs rootEl) orelse localNameOf rootEl <> "phyloxml" then
         failBio (BioError.Format, "INVALID_PHYLOXML_ROOT",
                  "expected <phyloxml> root element in PhyloXML namespace, got <" ^ localNameOf rootEl ^ ">")
       else
         let
           val phys = childrenNamed (rootEl, "phylogeny")
         in
           List.map (fn p => parsePhylogeny (lim, p)) phys
         end
     end)
    handle exn => wrapExn exn

  fun parse (lim : BioLimits.limits) (xmlText : string) : phylo_record list =
    (BioLimits.validate lim;
     case #maxRecordBytes lim of
       NONE => ()
     | SOME maxB =>
         if IntInf.> (IntInf.fromInt (String.size xmlText), maxB) then
           failBio (BioError.LimitExceeded, "MAX_RECORD_BYTES",
                    "PhyloXML input exceeds maxRecordBytes")
         else ();
     let
       val defXmlLim = XmlConfig.defaultLimits
       val maxElemDepth =
         case #maxTreeDepth lim of
           SOME d =>
             (case Int.maxInt of
                SOME maxI => SOME (if d > maxI - 8 then maxI else d + 8)
              | NONE => SOME (d + 8))
         | NONE => #maxElementDepth defXmlLim
       val maxInBytes =
         case #maxRecordBytes lim of
           SOME b => (SOME (IntInf.toInt b) handle Overflow => #maxInputBytes defXmlLim)
         | NONE => #maxInputBytes defXmlLim
       val xmlLim : XmlConfig.limits = {
         maxInputBytes = maxInBytes,
         maxElementDepth = maxElemDepth,
         maxEntityDepth = #maxEntityDepth defXmlLim,
         maxEntityExpansions = #maxEntityExpansions defXmlLim,
         maxExpandedBytes = #maxExpandedBytes defXmlLim,
         maxAttributes = #maxAttributes defXmlLim,
         maxTokenBytes = #maxTokenBytes defXmlLim,
         maxDtdStates = #maxDtdStates defXmlLim
       }
       val cfg = XmlConfig.withLimits xmlLim XmlConfig.default
       val doc = Xml.parseWith cfg xmlText
     in
       fromXml lim doc
     end)
    handle exn => wrapExn exn

  (* ---- Serialization to Xml.document ---- *)

  fun serializeRecord (recItem : phylo_record) : Xml.element =
    let
      val taxMap = List.foldl (fn ((nid, t), m) => IntMap.insert (m, nid, t)) IntMap.empty (#taxonomies recItem)
      val confMap = List.foldl (fn ((nid, cs), m) => IntMap.insert (m, nid, cs)) IntMap.empty (#confidences recItem)
      val evMap = List.foldl (fn ((nid, e), m) => IntMap.insert (m, nid, e)) IntMap.empty (#events recItem)
      val colMap = List.foldl (fn ((nid, c), m) => IntMap.insert (m, nid, c)) IntMap.empty (#branchColors recItem)

      datatype sframe =
          SVisit of BioPhylo.node
        | SBuild of {
            id : int,
            name : string option,
            branchLength : real option,
            support : real option,
            nChildren : int
          }

      val work = ref [SVisit (#root (#tree recItem))]
      val res : Xml.element list ref = ref []

      fun popN (0, acc, xs) = (acc, xs)
        | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
        | popN (_, _, []) = raise Subscript

      fun optTextNodes (lname : string, NONE) = []
        | optTextNodes (lname, SOME s) = [Xml.Element (mkTextElem (lname, [], s))]

      fun optIntNodes (lname : string, NONE) = []
        | optIntNodes (lname, SOME v) =
            if v < 0 then
              failBio (BioError.InvalidArgument, "INVALID_EVENT_COUNT",
                       "PhyloXML <" ^ lname ^ "> must be non-negative")
            else
              [Xml.Element (mkTextElem (lname, [], formatInt v))]
    in
      while not (List.null (!work)) do
        (case !work of
           SVisit (BioPhylo.Node {id, name, branchLength, support, children, ...}) :: rest =>
             let
               val f = SBuild {
                 id = id,
                 name = name,
                 branchLength = branchLength,
                 support = support,
                 nChildren = List.length children
               }
             in
               work := List.foldr (fn (c, acc) => SVisit c :: acc) (f :: rest) children
             end
         | SBuild {id, name, branchLength, support, nChildren} :: rest =>
             let
               val (kidElems, rem) = popN (nChildren, [], !res)
               val nameNode = optTextNodes ("name", name)
               val blNode =
                 case branchLength of
                   NONE => []
                 | SOME b => [Xml.Element (mkTextElem ("branch_length", [], formatReal b))]
               val confNodes =
                 case IntMap.find (confMap, id) of
                   SOME cs =>
                     List.map (fn c : confidence =>
                       Xml.Element (mkTextElem ("confidence", [mkAttr ("type", #kind c)], formatReal (#value c)))) cs
                 | NONE =>
                     (case support of
                        SOME sv => [Xml.Element (mkTextElem ("confidence", [mkAttr ("type", "unknown")], formatReal sv))]
                      | NONE => [])
               val taxNodes =
                 case IntMap.find (taxMap, id) of
                   NONE => []
                 | SOME (t : taxonomy) =>
                     let
                       val ch =
                         optTextNodes ("id", #id t) @
                         optTextNodes ("code", #code t) @
                         optTextNodes ("scientific_name", #scientificName t) @
                         optTextNodes ("common_name", #commonName t) @
                         optTextNodes ("rank", #rank t)
                     in
                       [Xml.Element (mkElem ("taxonomy", [], ch))]
                     end
               val evNodes =
                 case IntMap.find (evMap, id) of
                   NONE => []
                 | SOME (e : events) =>
                     let
                       val ch =
                         optIntNodes ("duplications", #duplications e) @
                         optIntNodes ("speciations", #speciations e) @
                         optIntNodes ("losses", #losses e) @
                         optTextNodes ("type", #eventType e)
                     in
                       [Xml.Element (mkElem ("events", [], ch))]
                     end
               val colNodes =
                 case IntMap.find (colMap, id) of
                   NONE => []
                 | SOME {r, g, b} =>
                     if r < 0 orelse r > 255 orelse g < 0 orelse g > 255 orelse b < 0 orelse b > 255 then
                       failBio (BioError.InvalidArgument, "INVALID_COLOR",
                                "PhyloXML RGB components must be in 0..255")
                     else
                       [Xml.Element (mkElem ("color", [], [
                         Xml.Element (mkTextElem ("red", [], formatInt r)),
                         Xml.Element (mkTextElem ("green", [], formatInt g)),
                         Xml.Element (mkTextElem ("blue", [], formatInt b))
                       ]))]
               val kidNodes = List.map Xml.Element kidElems
               val allChildren = nameNode @ blNode @ confNodes @ taxNodes @ evNodes @ colNodes @ kidNodes
               val cladeEl = mkElem ("clade", [], allChildren)
             in
               work := rest;
               res := cladeEl :: rem
             end
         | [] => ());

      let
        val rootClade = hd (!res)
        val phyName =
          case #name recItem of
            SOME nm => SOME nm
          | NONE => #name (#tree recItem)
        val phyChildren =
          optTextNodes ("name", phyName) @
          optTextNodes ("description", #description recItem) @
          [Xml.Element rootClade]
        val rootedStr = if #rooted (#tree recItem) then "true" else "false"
      in
        mkElem ("phylogeny", [mkAttr ("rooted", rootedStr)], phyChildren)
      end
    end

  fun toXml (recs : phylo_record list) : Xml.document =
    let
      val phyNodes = List.map (fn r => Xml.Element (serializeRecord r)) recs
      val rootEl : Xml.element = {
        name = qname "phyloxml",
        namespaces = [{prefix = NONE, uri = phyloXmlNs}],
        attributes = [],
        children = phyNodes
      }
    in
      {
        version = XmlName.V1_0,
        encoding = SOME "UTF-8",
        standalone = NONE,
        baseUri = NONE,
        prolog = [],
        doctype = NONE,
        root = rootEl,
        epilog = []
      }
    end
    handle exn => wrapExn exn

  fun format (recs : phylo_record list) : string =
    let
      val doc = toXml recs
      val pcfg : Xml.pretty_config = {
        indent = 2,
        writeXmlDecl = true,
        emptyElementSyntax = true,
        trimIgnorableWhitespace = true
      }
    in
      Xml.prettyWith pcfg 100 doc
    end
    handle exn => wrapExn exn

  fun fromTree (t : BioPhylo.tree) : phylo_record =
    {
      name = #name t,
      description = NONE,
      tree = t,
      taxonomies = [],
      confidences = [],
      events = [],
      branchColors = []
    }
end
