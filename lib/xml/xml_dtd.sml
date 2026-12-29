(* Internal DTD structures and Brueggemann-Klein 1-unambiguous Glushkov DFA
   compiler for lib/xml (docs/plans/lib/xml.md, M6). *)
structure XmlDtdCore =
struct
  datatype attr_type =
      CData
    | Id
    | IdRef
    | IdRefs
    | Entity
    | Entities
    | Nmtoken
    | Nmtokens
    | NotationAttr of string list
    | Enumeration of string list

  datatype default_decl =
      Required
    | Implied
    | Default of string
    | Fixed of string

  datatype content_particle =
      NameCp of string
    | ChoiceCp of content_particle list
    | SeqCp of content_particle list
    | OptCp of content_particle
    | StarCp of content_particle
    | PlusCp of content_particle

  datatype content_spec =
      EmptySpec
    | AnySpec
    | MixedSpec of string list
    | ChildrenSpec of content_particle

  type notation_info = {
    name : string,
    publicId : string option,
    systemId : string option,
    baseUri : string option
  }

  type unparsed_entity_info = {
    name : string,
    publicId : string option,
    systemId : string,
    notationName : string,
    baseUri : string option
  }

  (* Deterministic Glushkov automaton for a 1-unambiguous content model.
     State 0 is the start state; states 1..m correspond to numbered leaf
     positions of the content particle. *)
  type dfa = {
    numStates : int,
    accepting : bool vector,
    transitions : int XmlMap.map vector
  }

  datatype compile_result =
      DfaOk of dfa
    | DfaAmbiguous of string
    | DfaTooLarge of int

  (* Sorted deduplicated int list operations for firstpos / lastpos / followpos. *)
  fun unionInt ([], ys) = ys
    | unionInt (xs, []) = xs
    | unionInt (x :: xs, y :: ys) =
        if x < y then x :: unionInt (xs, y :: ys)
        else if x > y then y :: unionInt (x :: xs, ys)
        else x :: unionInt (xs, ys)

  datatype numbered =
      NLeaf of int * string
    | NChoice of numbered list
    | NSeq of numbered list
    | NOpt of numbered
    | NStar of numbered
    | NPlus of numbered

  fun compileContentModelWith {maxStates : int option, particle : content_particle, nullableTok : string option} : compile_result =
    let
      exception TooLarge of int
      val nextId = ref 1
      val labelsRev = ref ([] : string list)

      fun number p =
        case p of
          NameCp name =>
            let
              val id = !nextId
              val () =
                case maxStates of
                  SOME lim => if id + 1 > lim then raise TooLarge (id + 1) else ()
                | NONE => ()
            in nextId := id + 1; labelsRev := name :: !labelsRev; NLeaf (id, name) end
        | ChoiceCp ps => NChoice (List.map number ps)
        | SeqCp ps => NSeq (List.map number ps)
        | OptCp q => NOpt (number q)
        | StarCp q => NStar (number q)
        | PlusCp q => NPlus (number q)

      datatype number_res = NumOk of numbered | NumTooLarge of int
      val numRes = (NumOk (number particle)) handle TooLarge n => NumTooLarge n
      val m = !nextId - 1
      val numStates = m + 1
    in
      case numRes of
        NumTooLarge n => DfaTooLarge n
      | NumOk tree =>
      if (case maxStates of SOME lim => numStates > lim | NONE => false) then DfaTooLarge numStates
      else
        let
          val labels = Vector.fromList ("" :: List.rev (!labelsRev))
          val follow = Array.array (numStates, [] : int list)

          fun isNullableTok sym =
            case nullableTok of
              SOME t => sym = t
            | NONE => false

          fun addFollow (i, targets) =
            Array.update (follow, i, unionInt (Array.sub (follow, i), targets))

          fun addFollowAll ([], _) = ()
            | addFollowAll (i :: is, targets) = (addFollow (i, targets); addFollowAll (is, targets))

          fun analyze node =
            case node of
              NLeaf (i, sym) =>
                if isNullableTok sym then (addFollow (i, [i]); (true, [i], [i]))
                else (false, [i], [i])
            | NOpt q =>
                let val (_, fq, lq) = analyze q
                in (true, fq, lq) end
            | NStar q =>
                let val (_, fq, lq) = analyze q
                in addFollowAll (lq, fq); (true, fq, lq) end
            | NPlus q =>
                let val (nq, fq, lq) = analyze q
                in addFollowAll (lq, fq); (nq, fq, lq) end
            | NChoice qs =>
                List.foldl
                  (fn (q, (nAcc, fAcc, lAcc)) =>
                    let val (nq, fq, lq) = analyze q
                    in (nAcc orelse nq, unionInt (fAcc, fq), unionInt (lAcc, lq)) end)
                  (false, [], []) qs
            | NSeq [] => (true, [], [])
            | NSeq (q :: qs) =>
                List.foldl
                  (fn (q2, (n1, f1, l1)) =>
                    let
                      val (n2, f2, l2) = analyze q2
                      val () = addFollowAll (l1, f2)
                      val n' = n1 andalso n2
                      val f' = if n1 then unionInt (f1, f2) else f1
                      val l' = if n2 then unionInt (l1, l2) else l2
                    in
                      (n', f', l')
                    end)
                  (analyze q) qs

          val (rootNullable, rootFirst, rootLast) = analyze tree

          val acceptArr = Array.array (numStates, false)
          val () = if rootNullable then Array.update (acceptArr, 0, true) else ()
          val () = List.app (fn i => Array.update (acceptArr, i, true)) rootLast

          val transArr = Array.array (numStates, XmlMap.empty : int XmlMap.map)
          val ambigRef = ref (NONE : string option)

          fun fillState (s, positions) =
            let
              fun step ([], acc) = acc
                | step (p :: ps, acc) =
                    case !ambigRef of
                      SOME _ => acc
                    | NONE =>
                        let val sym = Vector.sub (labels, p)
                        in
                          case XmlMap.find (acc, sym) of
                            SOME p' =>
                              if p' = p orelse isNullableTok sym then step (ps, acc)
                              else (ambigRef := SOME sym; acc)
                          | NONE => step (ps, XmlMap.insert (acc, sym, p))
                        end
            in
              Array.update (transArr, s, step (positions, XmlMap.empty))
            end

          val () = fillState (0, rootFirst)
          fun fillRest i =
            if i >= numStates then ()
            else
              case !ambigRef of
                SOME _ => ()
              | NONE => (fillState (i, Array.sub (follow, i)); fillRest (i + 1))
          val () = fillRest 1
        in
          case !ambigRef of
            SOME sym => DfaAmbiguous sym
          | NONE =>
              DfaOk {
                numStates = numStates,
                accepting = Array.vector acceptArr,
                transitions = Array.vector transArr
              }
        end
    end

  fun compileContentModel (maxStatesOpt : int option, cp : content_particle) : compile_result =
    compileContentModelWith {maxStates = maxStatesOpt, particle = cp, nullableTok = NONE}

  fun stepDfa ({numStates, transitions, ...} : dfa, state : int, elemName : string) : int option =
    if state < 0 orelse state >= numStates then NONE
    else XmlMap.find (Vector.sub (transitions, state), elemName)

  fun isAccepting ({numStates, accepting, ...} : dfa, state : int) : bool =
    if state < 0 orelse state >= numStates then false
    else Vector.sub (accepting, state)

  type elem_decl = {
    spec : content_spec,
    dfa : dfa option,
    external : bool
  }

  type attr_def = {
    name : string,
    attrType : attr_type,
    defaultDecl : default_decl,
    external : bool
  }

  datatype entity_decl =
      InternalEntity of {
        value : string,
        external : bool
      }
    | ExternalEntity of {
        publicId : string option,
        systemId : string,
        baseUri : string option,
        external : bool
      }
    | UnparsedEntity of unparsed_entity_info

  type dtd_data = {
    elements : elem_decl XmlMap.map,
    attlists : attr_def XmlMap.map XmlMap.map,
    generalEntities : entity_decl XmlMap.map,
    paramEntities : entity_decl XmlMap.map,
    notations : notation_info XmlMap.map,
    unparsedEntities : unparsed_entity_info XmlMap.map,
    allDeclarationsProcessed : bool,
    hasExternalSubset : bool,
    sawParamEntityRef : bool
  }

  val emptyData : dtd_data = {
    elements = XmlMap.empty,
    attlists = XmlMap.empty,
    generalEntities = XmlMap.empty,
    paramEntities = XmlMap.empty,
    notations = XmlMap.empty,
    unparsedEntities = XmlMap.empty,
    allDeclarationsProcessed = true,
    hasExternalSubset = false,
    sawParamEntityRef = false
  }

  fun notationsOf (d : dtd_data) : notation_info list =
    List.map #2 (XmlMap.toList (#notations d))

  fun unparsedEntitiesOf (d : dtd_data) : unparsed_entity_info list =
    List.map #2 (XmlMap.toList (#unparsedEntities d))

  fun allProcessedOf (d : dtd_data) : bool =
    #allDeclarationsProcessed d

  fun findElement (d : dtd_data, name : string) : elem_decl option =
    XmlMap.find (#elements d, name)

  fun findAttlist (d : dtd_data, elemName : string) : attr_def XmlMap.map =
    case XmlMap.find (#attlists d, elemName) of
      SOME m => m
    | NONE => XmlMap.empty

  fun findAttr (d : dtd_data, elemName : string, attrName : string) : attr_def option =
    case XmlMap.find (#attlists d, elemName) of
      SOME m => XmlMap.find (m, attrName)
    | NONE => NONE

  fun findGeneralEntity (d : dtd_data, name : string) : entity_decl option =
    XmlMap.find (#generalEntities d, name)

  fun findParamEntity (d : dtd_data, name : string) : entity_decl option =
    XmlMap.find (#paramEntities d, name)

  fun findNotation (d : dtd_data, name : string) : notation_info option =
    XmlMap.find (#notations d, name)

  fun findUnparsedEntity (d : dtd_data, name : string) : unparsed_entity_info option =
    XmlMap.find (#unparsedEntities d, name)

  fun addElement (d : dtd_data, name : string, decl : elem_decl) : dtd_data =
    {elements = XmlMap.insertIfAbsent (#elements d, name, decl),
     attlists = #attlists d,
     generalEntities = #generalEntities d,
     paramEntities = #paramEntities d,
     notations = #notations d,
     unparsedEntities = #unparsedEntities d,
     allDeclarationsProcessed = #allDeclarationsProcessed d,
     hasExternalSubset = #hasExternalSubset d,
     sawParamEntityRef = #sawParamEntityRef d}

  fun addAttrDef (d : dtd_data, elemName : string, def : attr_def) : dtd_data =
    let
      val existing = findAttlist (d, elemName)
      val updated = XmlMap.insertIfAbsent (existing, #name def, def)
    in
      {elements = #elements d,
       attlists = XmlMap.insert (#attlists d, elemName, updated),
       generalEntities = #generalEntities d,
       paramEntities = #paramEntities d,
       notations = #notations d,
       unparsedEntities = #unparsedEntities d,
       allDeclarationsProcessed = #allDeclarationsProcessed d,
       hasExternalSubset = #hasExternalSubset d,
       sawParamEntityRef = #sawParamEntityRef d}
    end

  fun addGeneralEntity (d : dtd_data, name : string, decl : entity_decl) : dtd_data =
    let
      val ge = XmlMap.insertIfAbsent (#generalEntities d, name, decl)
      val ue =
        case XmlMap.find (#generalEntities d, name) of
          SOME _ => #unparsedEntities d
        | NONE =>
            (case decl of
               UnparsedEntity info => XmlMap.insertIfAbsent (#unparsedEntities d, name, info)
             | _ => #unparsedEntities d)
    in
      {elements = #elements d,
       attlists = #attlists d,
       generalEntities = ge,
       paramEntities = #paramEntities d,
       notations = #notations d,
       unparsedEntities = ue,
       allDeclarationsProcessed = #allDeclarationsProcessed d,
       hasExternalSubset = #hasExternalSubset d,
       sawParamEntityRef = #sawParamEntityRef d}
    end

  fun addParamEntity (d : dtd_data, name : string, decl : entity_decl) : dtd_data =
    {elements = #elements d,
     attlists = #attlists d,
     generalEntities = #generalEntities d,
     paramEntities = XmlMap.insertIfAbsent (#paramEntities d, name, decl),
     notations = #notations d,
     unparsedEntities = #unparsedEntities d,
     allDeclarationsProcessed = #allDeclarationsProcessed d,
     hasExternalSubset = #hasExternalSubset d,
     sawParamEntityRef = #sawParamEntityRef d}

  fun addNotation (d : dtd_data, info : notation_info) : dtd_data =
    {elements = #elements d,
     attlists = #attlists d,
     generalEntities = #generalEntities d,
     paramEntities = #paramEntities d,
     notations = XmlMap.insertIfAbsent (#notations d, #name info, info),
     unparsedEntities = #unparsedEntities d,
     allDeclarationsProcessed = #allDeclarationsProcessed d,
     hasExternalSubset = #hasExternalSubset d,
     sawParamEntityRef = #sawParamEntityRef d}

  fun setAllProcessed (d : dtd_data, b : bool) : dtd_data =
    {elements = #elements d,
     attlists = #attlists d,
     generalEntities = #generalEntities d,
     paramEntities = #paramEntities d,
     notations = #notations d,
     unparsedEntities = #unparsedEntities d,
     allDeclarationsProcessed = b,
     hasExternalSubset = #hasExternalSubset d,
     sawParamEntityRef = #sawParamEntityRef d}

  fun setHasExternalSubset (d : dtd_data, b : bool) : dtd_data =
    {elements = #elements d,
     attlists = #attlists d,
     generalEntities = #generalEntities d,
     paramEntities = #paramEntities d,
     notations = #notations d,
     unparsedEntities = #unparsedEntities d,
     allDeclarationsProcessed = #allDeclarationsProcessed d,
     hasExternalSubset = b,
     sawParamEntityRef = #sawParamEntityRef d}

  fun setSawParamEntityRef (d : dtd_data, b : bool) : dtd_data =
    {elements = #elements d,
     attlists = #attlists d,
     generalEntities = #generalEntities d,
     paramEntities = #paramEntities d,
     notations = #notations d,
     unparsedEntities = #unparsedEntities d,
     allDeclarationsProcessed = #allDeclarationsProcessed d,
     hasExternalSubset = #hasExternalSubset d,
     sawParamEntityRef = b}
end

(* Unexported opaque wrapper allowing XmlStream to construct XmlDtd.dtd while
   keeping XmlDtd.dtd abstract to external callers of lib/xml. *)
structure XmlDtdRep :>
sig
  type dtd
  val wrap : XmlDtdCore.dtd_data -> dtd
  val unwrap : dtd -> XmlDtdCore.dtd_data
end =
struct
  type dtd = XmlDtdCore.dtd_data
  fun wrap d = d
  fun unwrap d = d
end

(* Implements: XML_DTD *)
structure XmlDtd : XML_DTD =
struct
  datatype attr_type = datatype XmlDtdCore.attr_type
  datatype default_decl = datatype XmlDtdCore.default_decl
  datatype content_particle = datatype XmlDtdCore.content_particle
  datatype content_spec = datatype XmlDtdCore.content_spec
  type notation_info = XmlDtdCore.notation_info
  type unparsed_entity_info = XmlDtdCore.unparsed_entity_info
  type dtd = XmlDtdRep.dtd

  type dfa = XmlDtdCore.dfa
  datatype compile_result = datatype XmlDtdCore.compile_result

  val empty = XmlDtdRep.wrap XmlDtdCore.emptyData
  fun notations d = XmlDtdCore.notationsOf (XmlDtdRep.unwrap d)
  fun unparsedEntities d = XmlDtdCore.unparsedEntitiesOf (XmlDtdRep.unwrap d)
  fun allDeclarationsProcessed d = XmlDtdCore.allProcessedOf (XmlDtdRep.unwrap d)

  val compileGlushkov = XmlDtdCore.compileContentModelWith
  val stepDfa = XmlDtdCore.stepDfa
  val isAcceptingDfa = XmlDtdCore.isAccepting
end
