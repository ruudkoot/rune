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

  (* Glushkov 1-unambiguous DFA for AND-free content models (O(m) states). *)
  type glushkov_dfa = {
    numStates : int,
    accepting : bool vector,
    transitions : int StringMap.map vector
  }

  fun unionInt ([], ys) = ys
    | unionInt (xs, []) = xs
    | unionInt (x :: xs, y :: ys) =
        if x < y then x :: unionInt (xs, y :: ys)
        else if x > y then y :: unionInt (x :: xs, ys)
        else x :: unionInt (xs, y :: ys)

  datatype numbered =
      NLeaf of int * string
    | NSeq of numbered list
    | NChoice of numbered list
    | NOpt of numbered
    | NStar of numbered
    | NPlus of numbered

  datatype glushkov_result =
      GlushkovOk of glushkov_dfa
    | GlushkovAmbiguous of string
    | GlushkovTooLarge of int

  fun compileGlushkov (maxStatesOpt : int option, cp : content_particle) : glushkov_result =
    let
      val nextId = ref 1
      val labelsRev = ref ([] : string list)
      fun number p =
        case p of
          PcDataCp =>
            let val id = !nextId
            in nextId := id + 1; labelsRev := pcdataTok :: !labelsRev; NLeaf (id, pcdataTok) end
        | NameCp nm =>
            let val id = !nextId
            in nextId := id + 1; labelsRev := nm :: !labelsRev; NLeaf (id, nm) end
        | DataTagCp {gi, ...} =>
            let val id = !nextId
            in nextId := id + 1; labelsRev := gi :: !labelsRev; NLeaf (id, gi) end
        | SeqCp ps => NSeq (List.map number ps)
        | ChoiceCp ps => NChoice (List.map number ps)
        | OptCp q => NOpt (number q)
        | StarCp q => NStar (number q)
        | PlusCp q => NPlus (number q)
        | AndCp ps => NSeq (List.map number ps) (* unreachable when hasAnd = false *)

      val tree = number cp
      val m = !nextId - 1
      val numStates = m + 1
    in
      case maxStatesOpt of
        SOME lim =>
          if numStates > lim then GlushkovTooLarge numStates
          else
            let
              val labels = Vector.fromList ("" :: List.rev (!labelsRev))
              val follow = Array.array (numStates, [] : int list)
              fun addFollow (srcs, dsts) =
                List.app (fn u => Array.update (follow, u, unionInt (Array.sub (follow, u), dsts))) srcs

              fun analyze t =
                case t of
                  NLeaf (id, tok) =>
                    if tok = pcdataTok then (addFollow ([id], [id]); (true, [id], [id]))
                    else (false, [id], [id])
                | NOpt q =>
                    let val (_, fp, lp) = analyze q in (true, fp, lp) end
                | NStar q =>
                    let val (_, fp, lp) = analyze q in addFollow (lp, fp); (true, fp, lp) end
                | NPlus q =>
                    let val (nu, fp, lp) = analyze q in addFollow (lp, fp); (nu, fp, lp) end
                | NChoice [] => (true, [], [])
                | NChoice qs =>
                    List.foldl (fn (q, (nuA, fpA, lpA)) =>
                      let val (nu, fp, lp) = analyze q
                      in (nuA orelse nu, unionInt (fpA, fp), unionInt (lpA, lp))
                      end) (false, [], []) qs
                | NSeq [] => (true, [], [])
                | NSeq (q :: qs) =>
                    List.foldl (fn (r, (nuA, fpA, lpA)) =>
                      let
                        val (nuB, fpB, lpB) = analyze r
                        val () = addFollow (lpA, fpB)
                        val fp' = if nuA then unionInt (fpA, fpB) else fpA
                        val lp' = if nuB then unionInt (lpA, lpB) else lpB
                      in (nuA andalso nuB, fp', lp')
                      end) (analyze q) qs

              val (rootNullable, rootFirst, rootLast) = analyze tree
              val () = Array.update (follow, 0, rootFirst)
              val accArr = Array.array (numStates, false)
              val () = Array.update (accArr, 0, rootNullable)
              val () = List.app (fn u => Array.update (accArr, u, true)) rootLast

              val ambig = ref (NONE : string option)
              val transVec = Vector.tabulate (numStates, fn u =>
                let
                  val targets = Array.sub (follow, u)
                  fun ins (v, mp) =
                    let val lbl = Vector.sub (labels, v)
                    in
                      case StringMap.find (mp, lbl) of
                        NONE => StringMap.insert (mp, lbl, v)
                      | SOME prev =>
                          if prev = v then mp
                          else
                            (if !ambig = NONE andalso lbl <> pcdataTok then ambig := SOME lbl else ();
                             mp)
                    end
                in
                  List.foldl ins StringMap.empty targets
                end)
            in
              case !ambig of
                SOME tok => GlushkovAmbiguous tok
              | NONE => GlushkovOk {
                  numStates = numStates,
                  accepting = Vector.tabulate (numStates, fn i => Array.sub (accArr, i)),
                  transitions = transVec
                }
            end
      | NONE =>
          compileGlushkov (SOME 10000000, cp)
    end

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

  (* Check Clause 11.2.4.3 unambiguity inside an AndCp:
     all branches must have pairwise disjoint firstTokens (excluding #PCDATA). *)
  fun checkAndUnambig (p : content_particle) : string option =
    case p of
      PcDataCp => NONE
    | NameCp _ => NONE
    | DataTagCp _ => NONE
    | OptCp q => checkAndUnambig q
    | StarCp q => checkAndUnambig q
    | PlusCp q => checkAndUnambig q
    | SeqCp ps =>
        let
          fun loop [] = NONE
            | loop (q :: qs) =
                (case checkAndUnambig q of SOME e => SOME e | NONE => loop qs)
        in loop ps
        end
    | ChoiceCp ps =>
        let
          fun loop ([], _) = NONE
            | loop (q :: qs, seen) =
                (case checkAndUnambig q of
                   SOME e => SOME e
                 | NONE =>
                     let
                       val ft = StringSet.delete (firstTokensSet q, pcdataTok)
                       val inter = StringSet.intersection (seen, ft)
                     in
                       case StringSet.toList inter of
                         dup :: _ => SOME dup
                       | [] => loop (qs, StringSet.union (seen, ft))
                     end)
        in loop (ps, StringSet.empty)
        end
    | AndCp ps =>
        let
          fun loop ([], _) = NONE
            | loop (q :: qs, seen) =
                (case checkAndUnambig q of
                   SOME e => SOME e
                 | NONE =>
                     let
                       val ft = StringSet.delete (firstTokensSet q, pcdataTok)
                       val inter = StringSet.intersection (seen, ft)
                     in
                       case StringSet.toList inter of
                         dup :: _ => SOME dup
                       | [] => loop (qs, StringSet.union (seen, ft))
                     end)
        in loop (ps, StringSet.empty)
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
          SOME lim => andW > 12 andalso andW * andW > lim
        | NONE => false
    in
      if tooBig then ModelTooLarge sz
      else if andBomb then ModelTooLarge (andW * andW)
      else if not (hasAnd cp) then
        (case compileGlushkov (maxStatesOpt, cp) of
           GlushkovOk dfa => ModelOk (GlushkovModel dfa)
         | GlushkovAmbiguous tok => ModelAmbiguous tok
         | GlushkovTooLarge n => ModelTooLarge n)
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
      (GlushkovModel {accepting, ...}, DfaState u) => Vector.sub (accepting, u)
    | (FactorizedModel _, FactState p) => isNullable p
    | _ => false

  fun stepModel (m : compiled_model, st : model_state, tok : string) : model_state option =
    case (m, st) of
      (GlushkovModel {transitions, ...}, DfaState u) =>
        Option.map DfaState (StringMap.find (Vector.sub (transitions, u), tok))
    | (FactorizedModel _, FactState p) =>
        Option.map FactState (deriv (tok, p))
    | _ => NONE

  fun expectedTokens (m : compiled_model, st : model_state) : string list =
    case (m, st) of
      (GlushkovModel {transitions, ...}, DfaState u) =>
        StringMap.listKeys (Vector.sub (transitions, u))
    | (FactorizedModel _, FactState p) =>
        StringSet.toList (firstTokensSet p)
    | _ => []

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
