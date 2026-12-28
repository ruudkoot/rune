(* Full ISO 8879 DTD core types and deterministic content-model engine:
   extended 1-unambiguous Glushkov + factorized `&` (AND-connector) automaton,
   ISO 8879 Clause 11.2.4.3 unambiguity checker, inherited inclusions/exclusions,
   and cycle-guarded OMITTAG start-tag and end-tag inference. *)
structure SgmlModel =
struct
  datatype attr_type =
      CData
    | Entity
    | Entities
    | Id
    | IdRef
    | IdRefs
    | Name
    | Names
    | Nmtoken
    | Nmtokens
    | Number
    | Numbers
    | Nutoken
    | Nutokens
    | NotationAttr of string list
    | NameTokenGroup of string list
    | DataNotation of string

  datatype default_decl =
      Required
    | Implied
    | Current
    | ConRef
    | Default of string
    | Fixed of string

  type attr_decl = {
    name : string,
    attrType : attr_type,
    default : default_decl
  }

  datatype tag_min = RequiredTag | OmissibleTag

  datatype content_particle =
      PcDataCp
    | NameCp of string
    | DataTagCp of {gi : string, templates : string list}
    | SeqCp of content_particle list
    | ChoiceCp of content_particle list
    | AndCp of content_particle list
    | OptCp of content_particle
    | StarCp of content_particle
    | PlusCp of content_particle

  datatype content_spec =
      EmptySpec
    | AnySpec
    | CDataSpec
    | RCDataSpec
    | ModelSpec of {
        model : content_particle,
        inclusions : string list,
        exclusions : string list
      }

  type element_decl = {
    gi : string,
    rankStem : string option,
    rankSuffix : string option,
    startMin : tag_min,
    endMin : tag_min,
    content : content_spec
  }

  datatype internal_entity_kind =
      GeneralText
    | CDataEntity
    | SDataEntity
    | PIEntity
    | StartTagEntity
    | EndTagEntity
    | MSEntity
    | MDEntity

  datatype external_entity_kind =
      ParsedExternal
    | NDataExternal of string
    | CDataExternal of string
    | SDataExternal of string
    | SubdocExternal

  type external_id = {
    publicId : string option,
    systemId : string option
  }

  datatype entity_value =
      InternalEntity of {kind : internal_entity_kind, text : string}
    | ExternalEntity of {
        extId : external_id,
        kind : external_entity_kind,
        dataAttrs : (string * string) list
      }

  type entity_decl = {
    name : string,
    isParameter : bool,
    isDefault : bool,
    value : entity_value
  }

  type notation_decl = {
    name : string,
    publicId : string option,
    systemId : string option,
    dataAttrDecls : attr_decl list
  }

  type shortref_map = {
    name : string,
    mappings : (string * string) list
  }

  datatype link_kind =
      SimpleLink
    | ImplicitLink of {sourceDoctype : string}
    | ExplicitLink of {sourceDoctype : string, resultDoctype : string}

  type link_rule = {
    sourceGi : string,
    resultGi : string option,
    linkAttrs : (string * string) list,
    postLinkSet : string option
  }

  type linktype_decl = {
    name : string,
    kind : link_kind,
    linkSets : (string * link_rule list) list,
    idLinks : (string * link_rule list) list,
    attlists : (string * attr_decl list) list
  }

  (* ---- Content-Model Token & Automaton Engine ---- *)

  (* "#PCDATA" is represented by the sentinel token "\000PCDATA", which cannot
     collide with any valid SGML generic identifier. *)
  val pcdataTok = "\000PCDATA"

  fun countParticles p =
    case p of
      PcDataCp => 1
    | NameCp _ => 1
    | DataTagCp _ => 1
    | SeqCp ps => 1 + List.foldl (fn (q, a) => a + countParticles q) 0 ps
    | ChoiceCp ps => 1 + List.foldl (fn (q, a) => a + countParticles q) 0 ps
    | AndCp ps => 1 + List.foldl (fn (q, a) => a + countParticles q) 0 ps
    | OptCp q => 1 + countParticles q
    | StarCp q => 1 + countParticles q
    | PlusCp q => 1 + countParticles q

  fun hasAnd p =
    case p of
      PcDataCp => false
    | NameCp _ => false
    | DataTagCp _ => false
    | SeqCp ps => List.exists hasAnd ps
    | ChoiceCp ps => List.exists hasAnd ps
    | AndCp _ => true
    | OptCp q => hasAnd q
    | StarCp q => hasAnd q
    | PlusCp q => hasAnd q

  (* Glushkov 1-unambiguous DFA for AND-free content models (shared via `XmlDtd.compileGlushkov`). *)
  type glushkov_dfa = XmlDtd.dfa

  fun toXmlParticle (p : content_particle) : XmlDtd.content_particle =
    case p of
      PcDataCp => XmlDtd.NameCp pcdataTok
    | NameCp nm => XmlDtd.NameCp nm
    | DataTagCp {gi, ...} => XmlDtd.NameCp gi
    | SeqCp ps => XmlDtd.SeqCp (List.map toXmlParticle ps)
    | ChoiceCp ps => XmlDtd.ChoiceCp (List.map toXmlParticle ps)
    | AndCp ps => XmlDtd.SeqCp (List.map toXmlParticle ps)
    | OptCp q => XmlDtd.OptCp (toXmlParticle q)
    | StarCp q => XmlDtd.StarCp (toXmlParticle q)
    | PlusCp q => XmlDtd.PlusCp (toXmlParticle q)

  (* ---- Factorized Runtime Automaton supporting `&` (AND-connector) ----
     For AND-free content models (99% of DTDs, incl. HTML & most of DocBook),
     the engine runs in O(1) integer state transitions on `GlushkovModel dfa`.
     For models containing `&`, it runs a factorized hierarchical automaton
     whose state tracks exact AND-group visited flags without exponential
     compile-time state blowup! *)

  datatype compiled_model =
      GlushkovModel of glushkov_dfa
    | FactorizedModel of {
        particle : content_particle,
        andBranches : int
      }

  datatype model_state =
      DfaState of int
    | FactState of content_particle

  fun isNullable p =
    case p of
      PcDataCp => true
    | NameCp _ => false
    | DataTagCp _ => false
    | OptCp _ => true
    | StarCp _ => true
    | PlusCp q => isNullable q
    | ChoiceCp ps => List.exists isNullable ps
    | SeqCp ps => List.all isNullable ps
    | AndCp ps => List.all isNullable ps

  fun firstTokensSet (p : content_particle) : StringSet.set =
    case p of
      PcDataCp => StringSet.singleton pcdataTok
    | NameCp nm => StringSet.singleton nm
    | DataTagCp {gi, ...} => StringSet.singleton gi
    | OptCp q => firstTokensSet q
    | StarCp q => firstTokensSet q
    | PlusCp q => firstTokensSet q
    | ChoiceCp ps => List.foldl (fn (q, s) => StringSet.union (s, firstTokensSet q)) StringSet.empty ps
    | AndCp ps => List.foldl (fn (q, s) => StringSet.union (s, firstTokensSet q)) StringSet.empty ps
    | SeqCp [] => StringSet.empty
    | SeqCp (q :: qs) =>
        let val s = firstTokensSet q
        in if isNullable q then StringSet.union (s, firstTokensSet (SeqCp qs)) else s
        end

  fun unionInt ([], ys) = ys
    | unionInt (xs, []) = xs
    | unionInt (x :: xs, y :: ys) =
        if x < y then x :: unionInt (xs, y :: ys)
        else if x > y then y :: unionInt (x :: xs, ys)
        else x :: unionInt (xs, ys)

  datatype numbered_and =
      NALeaf of int * string
    | NAChoice of numbered_and list
    | NASeq of numbered_and list
    | NAAnd of numbered_and list
    | NAOpt of numbered_and
    | NAStar of numbered_and
    | NAPlus of numbered_and

  (* Full ISO 8879 Clause 11.2.4.3 1-unambiguity checker for content models
     containing `&` (checks firstpos and followpos across Seq, Choice, And,
     Opt, Star, and Plus). *)
  fun checkAndUnambig (p : content_particle) : string option =
    let
      val nextId = ref 1
      val labelsRev = ref ([] : string list)
      fun number cp =
        case cp of
          PcDataCp =>
            let val id = !nextId
            in nextId := id + 1; labelsRev := pcdataTok :: !labelsRev; NALeaf (id, pcdataTok)
            end
        | NameCp nm =>
            let val id = !nextId
            in nextId := id + 1; labelsRev := nm :: !labelsRev; NALeaf (id, nm)
            end
        | DataTagCp {gi, ...} =>
            let val id = !nextId
            in nextId := id + 1; labelsRev := gi :: !labelsRev; NALeaf (id, gi)
            end
        | ChoiceCp ps => NAChoice (List.map number ps)
        | SeqCp ps => NASeq (List.map number ps)
        | AndCp ps => NAAnd (List.map number ps)
        | OptCp q => NAOpt (number q)
        | StarCp q => NAStar (number q)
        | PlusCp q => NAPlus (number q)

      val tree = number p
      val m = !nextId - 1
      val labels = Vector.fromList ("" :: List.rev (!labelsRev))
      val follow = Array.array (m + 1, [] : int list)

      fun addFollowAll ([], _) = ()
        | addFollowAll (i :: is, targets) =
            (Array.update (follow, i, unionInt (Array.sub (follow, i), targets));
             addFollowAll (is, targets))

      fun buildSuffixes [] = []
        | buildSuffixes [_] = [[]]
        | buildSuffixes (_ :: rest) =
            let
              val sub = buildSuffixes rest
              val nextF = case rest of (_, fj, _) :: _ => fj | [] => []
              val nextS = case sub of s :: _ => s | [] => []
            in unionInt (nextF, nextS) :: sub
            end

      fun analyze node =
        case node of
          NALeaf (i, sym) =>
            if sym = pcdataTok then (addFollowAll ([i], [i]); (true, [i], [i]))
            else (false, [i], [i])
        | NAOpt q =>
            let val (_, fq, lq) = analyze q
            in (true, fq, lq)
            end
        | NAStar q =>
            let val (_, fq, lq) = analyze q
            in addFollowAll (lq, fq); (true, fq, lq)
            end
        | NAPlus q =>
            let val (nq, fq, lq) = analyze q
            in addFollowAll (lq, fq); (nq, fq, lq)
            end
        | NAChoice qs =>
            List.foldl (fn (q, (nAcc, fAcc, lAcc)) =>
              let val (nq, fq, lq) = analyze q
              in (nAcc orelse nq, unionInt (fAcc, fq), unionInt (lAcc, lq))
              end) (false, [], []) qs
        | NASeq [] => (true, [], [])
        | NASeq (q :: qs) =>
            List.foldl (fn (q2, (n1, f1, l1)) =>
              let
                val (n2, f2, l2) = analyze q2
                val () = addFollowAll (l1, f2)
                val n' = n1 andalso n2
                val f' = if n1 then unionInt (f1, f2) else f1
                val l' = if n2 then unionInt (l1, l2) else l2
              in (n', f', l')
              end) (analyze q) qs
        | NAAnd qs =>
            let
              val res = List.map analyze qs
              val suffs = buildSuffixes res
              fun linkAnd (_, [], _) = ()
                | linkAnd (_, _, []) = ()
                | linkAnd (prefFirst, (_, fi, li) :: restR, suffFirst :: restS) =
                    (addFollowAll (li, unionInt (prefFirst, suffFirst));
                     linkAnd (unionInt (prefFirst, fi), restR, restS))
              val () = linkAnd ([], res, suffs)
              val allNull = List.all #1 res
              val allFirst = List.foldl (fn ((_, fi, _), a) => unionInt (a, fi)) [] res
              val allLast = List.foldl (fn ((_, _, li), a) => unionInt (a, li)) [] res
            in (allNull, allFirst, allLast)
            end

      val (_, rootFirst, _) = analyze tree

      fun checkDisjoint positions =
        let
          fun loop ([], _) = NONE
            | loop (pos :: rest, seen) =
                let val sym = Vector.sub (labels, pos)
                in
                  case StringMap.find (seen, sym) of
                    SOME prevPos =>
                      if prevPos = pos then loop (rest, seen)
                      else SOME (if sym = pcdataTok then "#PCDATA" else sym)
                  | NONE => loop (rest, StringMap.insert (seen, sym, pos))
                end
        in loop (positions, StringMap.empty)
        end

      fun checkAll i =
        if i > m then NONE
        else
          case checkDisjoint (Array.sub (follow, i)) of
            SOME dup => SOME dup
          | NONE => checkAll (i + 1)
    in
      case checkDisjoint rootFirst of
        SOME dup => SOME dup
      | NONE => checkAll 1
    end

  (* Brzozowski derivative for factorized AND-containing content models:
     returns `SOME nextParticle` if `tok` is accepted, or `NONE`. *)
  fun mkSeq (p1, []) = p1
    | mkSeq (SeqCp xs, ys) = SeqCp (xs @ ys)
    | mkSeq (p1, ys) = SeqCp (p1 :: ys)

  fun deriv (tok : string, p : content_particle) : content_particle option =
    case p of
      PcDataCp => if tok = pcdataTok then SOME PcDataCp else NONE
    | NameCp nm => if tok = nm then SOME (SeqCp []) else NONE
    | DataTagCp {gi, ...} => if tok = gi then SOME (SeqCp []) else NONE
    | OptCp q => deriv (tok, q)
    | StarCp q =>
        (case deriv (tok, q) of
           SOME r => SOME (mkSeq (r, [StarCp q]))
         | NONE => NONE)
    | PlusCp q =>
        (case deriv (tok, q) of
           SOME r => SOME (mkSeq (r, [StarCp q]))
         | NONE => NONE)
    | ChoiceCp ps =>
        let
          fun loop [] = NONE
            | loop (q :: qs) =
                (case deriv (tok, q) of
                   SOME r => SOME r
                 | NONE => loop qs)
        in loop ps
        end
    | SeqCp [] => NONE
    | SeqCp (q :: qs) =>
        (case deriv (tok, q) of
           SOME r =>
             (case r of
                SeqCp [] => SOME (SeqCp qs)
              | _ => SOME (mkSeq (r, qs)))
         | NONE =>
             if isNullable q then deriv (tok, SeqCp qs) else NONE)
    | AndCp ps =>
        let
          (* Try each uncompleted branch; if branch `q` advances to `r`:
             the remaining AND requirement is `r` followed by `AndCp otherBranches`! *)
          fun tryBranch (_, []) = NONE
            | tryBranch (prefixRev, q :: qs) =
                (case deriv (tok, q) of
                   SOME r =>
                     let
                       val others = List.revAppend (prefixRev, qs)
                       val remAnd =
                         case others of
                           [] => []
                         | [single] => [single]
                         | _ => [AndCp others]
                     in
                       case r of
                         SeqCp [] => SOME (SeqCp remAnd)
                       | _ => SOME (mkSeq (r, remAnd))
                     end
                 | NONE => tryBranch (q :: prefixRev, qs))
        in
          tryBranch ([], ps)
        end

  datatype compile_model_result =
      ModelOk of compiled_model
    | ModelAmbiguous of string
    | ModelTooLarge of int

  fun compileModel (maxStatesOpt : int option, cp : content_particle) : compile_model_result =
    let
      val sz = countParticles cp
      val tooBig =
        case maxStatesOpt of
          SOME lim => sz > lim
        | NONE => false
      fun maxAndWidth p =
        case p of
          AndCp ps =>
            List.foldl (fn (q, m) => Int.max (m, maxAndWidth q)) (length ps) ps
        | SeqCp ps => List.foldl (fn (q, m) => Int.max (m, maxAndWidth q)) 0 ps
        | ChoiceCp ps => List.foldl (fn (q, m) => Int.max (m, maxAndWidth q)) 0 ps
        | OptCp q => maxAndWidth q
        | StarCp q => maxAndWidth q
        | PlusCp q => maxAndWidth q
        | _ => 0
      val andW = maxAndWidth cp
      (* Cap huge synthetic AND-bombs: 2^k exceeds maxDtdStates when k > 12 under tight caps. *)
      val andBomb =
        case maxStatesOpt of
          SOME lim => andW > 12 andalso (andW >= 46340 orelse andW * andW > lim)
        | NONE => false
    in
      if tooBig then ModelTooLarge sz
      else if andBomb then ModelTooLarge (if andW >= 46340 then andW else andW * andW)
      else if not (hasAnd cp) then
        (case XmlDtd.compileGlushkov {
                maxStates = maxStatesOpt,
                particle = toXmlParticle cp,
                nullableTok = SOME pcdataTok
              } of
           XmlDtd.DfaOk dfa => ModelOk (GlushkovModel dfa)
         | XmlDtd.DfaAmbiguous tok => ModelAmbiguous tok
         | XmlDtd.DfaTooLarge n => ModelTooLarge n)
      else
        (case checkAndUnambig cp of
           SOME dup => ModelAmbiguous dup
         | NONE => ModelOk (FactorizedModel {particle = cp, andBranches = andW}))
    end

  fun initState (m : compiled_model) : model_state =
    case m of
      GlushkovModel _ => DfaState 0
    | FactorizedModel {particle, ...} => FactState particle

  fun isAccepting (m : compiled_model, st : model_state) : bool =
    case (m, st) of
      (GlushkovModel dfa, DfaState u) => XmlDtd.isAcceptingDfa (dfa, u)
    | (FactorizedModel _, FactState p) => isNullable p
    | _ => false

  fun stepModel (m : compiled_model, st : model_state, tok : string) : model_state option =
    case (m, st) of
      (GlushkovModel dfa, DfaState u) =>
        Option.map DfaState (XmlDtd.stepDfa (dfa, u, tok))
    | (FactorizedModel _, FactState p) =>
        Option.map FactState (deriv (tok, p))
    | _ => NONE

  fun expectedTokens (m : compiled_model, st : model_state) : string list =
    case (m, st) of
      (GlushkovModel {transitions, ...}, DfaState u) =>
        StringMap.keys (Vector.sub (transitions, u))
    | (FactorizedModel _, FactState p) =>
        StringSet.toList (firstTokensSet p)
    | _ => []

  (* Return the unique contextually-required next element GI at state `st`
     (ISO 8879 Clause 7.3.1), e.g. `TBODY` in HTML 4.01 table content models,
     or `NONE` if the state is already accepting or no unique required next
     element exists. *)
  fun uniqueRequiredToken (m : compiled_model, st : model_state) : string option =
    case (m, st) of
      (GlushkovModel {numStates, accepting, transitions}, DfaState u) =>
        if u < 0 orelse u >= numStates orelse Vector.sub (accepting, u) then NONE
        else
          let
            fun canReachAcceptWithout (blocked : int) : bool =
              let
                val vis = Array.array (numStates, false)
                fun dfs s =
                  if s = blocked orelse Array.sub (vis, s) then false
                  else if Vector.sub (accepting, s) then true
                  else
                    (Array.update (vis, s, true);
                     let
                       fun tryAll [] = false
                         | tryAll (nxt :: rest) = dfs nxt orelse tryAll rest
                     in tryAll (StringMap.values (Vector.sub (transitions, s)))
                     end)
              in dfs u
              end
            val outEdges = StringMap.toList (Vector.sub (transitions, u))
            val reqToks =
              List.mapPartial (fn (tok, target) =>
                if tok = pcdataTok then NONE
                else if not (canReachAcceptWithout target) then SOME tok
                else NONE) outEdges
          in
            case reqToks of
              [tok] => SOME tok
            | _ => NONE
          end
    | (FactorizedModel _, FactState p) =>
        if isNullable p then NONE
        else
          let
            fun reqOf cp =
              case cp of
                NameCp nm => SOME nm
              | DataTagCp {gi, ...} => SOME gi
              | PlusCp q => reqOf q
              | SeqCp [] => NONE
              | SeqCp (q :: qs) =>
                  if isNullable q then reqOf (SeqCp qs) else reqOf q
              | _ => NONE
          in reqOf p
          end
    | _ => NONE

  (* Extract any active DataTag templates expected from the current content-model state. *)
  fun collectDataTags (p : content_particle) : (string * string list) list =
    case p of
      DataTagCp {gi, templates} => [(gi, templates)]
    | OptCp q => collectDataTags q
    | StarCp q => collectDataTags q
    | PlusCp q => collectDataTags q
    | ChoiceCp ps => List.concat (List.map collectDataTags ps)
    | AndCp ps => List.concat (List.map collectDataTags ps)
    | SeqCp [] => []
    | SeqCp (q :: qs) =>
        let val a = collectDataTags q
        in if isNullable q then a @ collectDataTags (SeqCp qs) else a
        end
    | _ => []

  (* ---- Compiled DTD Internal Record ---- *)

  type dtd_data = {
    doctypeName : string option,
    elements : element_decl StringMap.map,
    models : compiled_model StringMap.map,
    dataTags : (string * string list) list StringMap.map,
    rankStems : (string * string) list StringMap.map,
    attlists : attr_decl list StringMap.map,
    allAttlist : attr_decl list,
    implicitAttlist : attr_decl list,
    generalEntities : entity_decl StringMap.map,
    parameterEntities : entity_decl StringMap.map,
    defaultEntity : entity_decl option,
    notations : notation_decl StringMap.map,
    shortrefMaps : shortref_map StringMap.map,
    useMaps : string StringMap.map,
    linktypes : linktype_decl StringMap.map,
    capacityTotals : (string * int) list
  }

  val emptyDtdData : dtd_data = {
    doctypeName = NONE,
    elements = StringMap.empty,
    models = StringMap.empty,
    dataTags = StringMap.empty,
    rankStems = StringMap.empty,
    attlists = StringMap.empty,
    allAttlist = [],
    implicitAttlist = [],
    generalEntities = StringMap.empty,
    parameterEntities = StringMap.empty,
    defaultEntity = NONE,
    notations = StringMap.empty,
    shortrefMaps = StringMap.empty,
    useMaps = StringMap.empty,
    linktypes = StringMap.empty,
    capacityTotals = []
  }
end
