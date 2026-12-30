(* W3C SHACL Core (W3C REC 2017) Validator (docs/plans/lib/rdf.md, M9).

   Implements: RDF_SHACL *)
structure RdfShacl :> RDF_SHACL =
struct
  structure T = RdfTerm
  structure G = RdfGraph
  structure V = RdfVocab

  datatype severity = Violation | Warning | Info

  type validation_result = {
    focusNode : T.term,
    resultPath : T.term option,
    value : T.term option,
    sourceShape : T.term,
    sourceConstraintComponent : string,
    severity : severity,
    message : string
  }

  type validation_report = {
    conforms : bool,
    results : validation_result list
  }

  structure TermKey =
  struct
    type ord_key = T.term
    val compare = T.compareTerm
  end

  structure TermSet = OrdSetFn (TermKey)

  fun sh s = T.Iri (V.sh s)
  val tType = T.Iri V.rdfType
  val tSubClass = T.Iri V.rdfsSubClassOf
  val tRdfsClass = T.Iri V.rdfsClass

  fun severityToIri Violation = V.sh "Violation"
    | severityToIri Warning   = V.sh "Warning"
    | severityToIri Info      = V.sh "Info"

  fun dedupTerms (ts : T.term list) : T.term list =
    let
      fun lp ([], _, acc) = List.rev acc
        | lp (x :: xs, seen, acc) =
            if TermSet.member (seen, x) then lp (xs, seen, acc)
            else lp (xs, TermSet.add (seen, x), x :: acc)
    in lp (ts, TermSet.empty, []) end

  (* Transitive subclass check in data graph *)
  fun isSubClassOf (data : G.graph, c : T.term, target : T.term) : bool =
    let
      fun dfs ([], _) = false
        | dfs (cur :: rest, vis) =
            if T.sameTerm (cur, target) then true
            else if TermSet.member (vis, cur) then dfs (rest, vis)
            else dfs (G.objectsOf (data, cur, tSubClass) @ rest, TermSet.add (vis, cur))
    in dfs ([c], TermSet.empty) end

  fun isInstanceOf (data : G.graph, node : T.term, cls : T.term) : bool =
    List.exists (fn c => isSubClassOf (data, c, cls)) (G.objectsOf (data, node, tType))

  fun allInstancesOf (data : G.graph, cls : T.term) : T.term list =
    dedupTerms (List.mapPartial (fn {s, obj, ...} =>
      if isSubClassOf (data, obj, cls) then SOME s else NONE) (G.match data {s = NONE, p = SOME tType, obj = NONE}))

  (* Cycle-safe, step-budgeted SHACL Property Path evaluator with full compound sh:inversePath support *)
  fun evalPath (maxDepth : int, tick : unit -> unit, shapes : G.graph, data : G.graph, focus : T.term, pathNode : T.term) : T.term list =
    let
      fun go (depth : int, revDir : bool, seenPaths : TermSet.set, curFocus : T.term, pNode : T.term) : T.term list =
        let val () = tick ()
        in
          if depth > maxDepth then
            RdfError.fail (RdfError.LimitExceeded, "RDF-SHACL-PATHDEPTH", "SHACL property path nesting depth exceeded")
          else
            case pNode of
              T.Iri _ =>
                if revDir then
                  dedupTerms (List.map #s (G.match data {s = NONE, p = SOME pNode, obj = SOME curFocus}))
                else
                  dedupTerms (G.objectsOf (data, curFocus, pNode))
            | T.Blank _ =>
                if TermSet.member (seenPaths, pNode) then
                  RdfError.fail (RdfError.ShaclError, "RDF-SHACL-PATHCYCLE", "cyclic SHACL property path")
                else
                  let val sp' = TermSet.add (seenPaths, pNode)
                  in
                    case G.objectOf (shapes, pNode, sh "inversePath") of
                      SOME p => go (depth + 1, not revDir, sp', curFocus, p)
                    | NONE =>
                        (case G.objectOf (shapes, pNode, sh "alternativePath") of
                           SOME altHead =>
                             (case G.readList (shapes, altHead) of
                                SOME alts => dedupTerms (List.concat (List.map (fn p => go (depth + 1, revDir, sp', curFocus, p)) alts))
                              | NONE => [])
                         | NONE =>
                             (case G.objectOf (shapes, pNode, sh "zeroOrMorePath") of
                                SOME p =>
                                  let
                                    fun bfs ([], [], vis, outRev) = (ignore vis; List.rev outRev)
                                      | bfs ([], back, vis, outRev) = bfs (List.rev back, [], vis, outRev)
                                      | bfs (u :: front, back, vis, outRev) =
                                          let
                                            val () = tick ()
                                            val nexts = go (depth + 1, revDir, sp', u, p)
                                            val (back', vis', outRev') =
                                              List.foldl (fn (v, (bk, vs, orv)) =>
                                                if TermSet.member (vs, v) then (bk, vs, orv)
                                                else (v :: bk, TermSet.add (vs, v), v :: orv)) (back, vis, outRev) nexts
                                          in bfs (front, back', vis', outRev') end
                                  in bfs ([curFocus], [], TermSet.singleton curFocus, [curFocus]) end
                              | NONE =>
                                  (case G.objectOf (shapes, pNode, sh "oneOrMorePath") of
                                     SOME p =>
                                       let
                                         val firsts = dedupTerms (go (depth + 1, revDir, sp', curFocus, p))
                                         val vis0 = List.foldl (fn (v, s) => TermSet.add (s, v)) TermSet.empty firsts
                                         fun bfs ([], [], vis, outRev) = (ignore vis; List.rev outRev)
                                           | bfs ([], back, vis, outRev) = bfs (List.rev back, [], vis, outRev)
                                           | bfs (u :: front, back, vis, outRev) =
                                               let
                                                 val () = tick ()
                                                 val nexts = go (depth + 1, revDir, sp', u, p)
                                                 val (back', vis', outRev') =
                                                   List.foldl (fn (v, (bk, vs, orv)) =>
                                                     if TermSet.member (vs, v) then (bk, vs, orv)
                                                     else (v :: bk, TermSet.add (vs, v), v :: orv)) (back, vis, outRev) nexts
                                               in bfs (front, back', vis', outRev') end
                                       in bfs (firsts, [], vis0, List.rev firsts) end
                                   | NONE =>
                                       (case G.objectOf (shapes, pNode, sh "zeroOrOnePath") of
                                          SOME p => dedupTerms (curFocus :: go (depth + 1, revDir, sp', curFocus, p))
                                        | NONE =>
                                            (* Sequence path: RDF list of path elements (reversed under inversePath) *)
                                            (case G.readList (shapes, pNode) of
                                               SOME seq =>
                                                 let
                                                   val steps = if revDir then List.rev seq else seq
                                                   fun step (nodes, []) = dedupTerms nodes
                                                     | step (nodes, p :: ps) =
                                                         step (dedupTerms (List.concat (List.map (fn u => go (depth + 1, revDir, sp', u, p)) nodes)), ps)
                                                 in step ([curFocus], steps) end
                                             | NONE => [])))))
                  end
            | _ => []
        end
    in go (0, false, TermSet.empty, focus, pathNode) end

  (* Exact value comparison via XdmAtomic (never compares ill-typed literals lexically) *)
  fun compareValues (t1 : T.term, t2 : T.term) : order option =
    case (t1, t2) of
      (T.Literal l1, T.Literal l2) =>
        (case (T.literalToAtomic l1, T.literalToAtomic l2) of
           (SOME a1, SOME a2) =>
             (case XdmAtomic.compareNumericExact (a1, a2) of
                SOME ord => SOME ord
              | NONE =>
                  (case (#value a1, #value a2) of
                     (XdmAtomic.ADateTime d1, XdmAtomic.ADateTime d2) => XdmAtomic.compareDates (d1, d2, NONE)
                   | (XdmAtomic.ADate d1, XdmAtomic.ADate d2) => XdmAtomic.compareDates (d1, d2, NONE)
                   | (XdmAtomic.ATime d1, XdmAtomic.ATime d2) => XdmAtomic.compareDates (d1, d2, NONE)
                   | (XdmAtomic.AString s1, XdmAtomic.AString s2) => SOME (String.compare (s1, s2))
                   | (XdmAtomic.ABool b1, XdmAtomic.ABool b2) =>
                       SOME (if b1 = b2 then EQUAL else if b1 then GREATER else LESS)
                   | _ => NONE))
         | _ => NONE)
    | _ => NONE

  fun utf8Length (s : string) : int =
    let
      val n = String.size s
      fun lp (i, k) =
        if i >= n then k
        else case Utf8.decode (s, i) of SOME (_, sz) => lp (i + sz, k + 1) | NONE => lp (i + 1, k + 1)
    in lp (0, 0) end

  fun termIntInf (t : T.term) : IntInf.int option =
    case t of
      T.Literal {lex, ...} =>
        let val s = Ascii.trim lex
            val norm =
              if String.size s > 0 andalso String.sub (s, 0) = #"-" then "~" ^ String.extract (s, 1, NONE)
              else if String.size s > 0 andalso String.sub (s, 0) = #"+" then String.extract (s, 1, NONE)
              else s
        in IntInf.fromString norm end
    | _ => NONE

  fun isTrueBoolTerm (t : T.term) : bool =
    case t of
      T.Literal {lex, datatypeIri, ...} => datatypeIri = V.xsdBoolean andalso (lex = "true" orelse lex = "1")
    | _ => false

  fun validate {shapes : G.graph, data : G.graph, limits : RdfLimits.limits} : validation_report =
    let
      val maxDepth = #maxShaclDepth limits
      val maxSteps = #maxSparqlSteps limits
      val steps = ref 0
      fun tick () =
        let val s = !steps + 1
        in
          steps := s;
          if s > maxSteps then
            RdfError.fail (RdfError.LimitExceeded, "RDF-SHACL-STEPS", "SHACL validation step budget exceeded")
          else ()
        end
      val resultsRev = ref ([] : validation_result list)

      fun shapeSeverity (shapeNode : T.term) : severity =
        case G.objectOf (shapes, shapeNode, sh "severity") of
          SOME (T.Iri u) =>
            if u = V.sh "Warning" then Warning
            else if u = V.sh "Info" then Info
            else Violation
        | _ => Violation

      fun shapeMsg (shapeNode : T.term, defaultMsg : string) : string =
        case G.objectOf (shapes, shapeNode, sh "message") of
          SOME (T.Literal {lex, ...}) => lex
        | _ => defaultMsg

      fun isDeactivated (shapeNode : T.term) : bool =
        case G.objectOf (shapes, shapeNode, sh "deactivated") of
          SOME t => isTrueBoolTerm t
        | _ => false

      fun checkShapeConforms (depth : int, seen : (T.term * T.term) list, shapeNode : T.term, node : T.term) : bool =
        let
          val localAcc = ref ([] : validation_result list)
          val () = validateShapeInto (depth, seen, NONE, shapeNode, node, localAcc)
        in null (!localAcc) end

      and validateShapeInto (depth : int, seen : (T.term * T.term) list, parentShapeOpt : T.term option, shapeNode : T.term, focusNode : T.term, outRef : validation_result list ref) : unit =
        let val () = tick ()
        in
          if depth > maxDepth then
            RdfError.fail (RdfError.LimitExceeded, "RDF-SHACL-DEPTH", "SHACL shape recursion depth exceeded")
          else if isDeactivated shapeNode then ()
          else if List.exists (fn (f, s) => T.sameTerm (f, focusNode) andalso T.sameTerm (s, shapeNode)) seen then ()
          else
            let
              val seen' = (focusNode, shapeNode) :: seen
              val pathOpt = G.objectOf (shapes, shapeNode, sh "path")
              val valueNodes =
                case pathOpt of
                  SOME p => evalPath (maxDepth, tick, shapes, data, focusNode, p)
                | NONE => [focusNode]
            val sev = shapeSeverity shapeNode
            fun failC (comp : string, vOpt : T.term option, msg : string) =
              outRef := {
                focusNode = focusNode, resultPath = pathOpt, value = vOpt,
                sourceShape = shapeNode, sourceConstraintComponent = V.sh comp,
                severity = sev, message = shapeMsg (shapeNode, msg)
              } :: !outRef

            (* 1. sh:class *)
            val () = List.app (fn cls =>
              List.app (fn v =>
                if T.isLiteral v orelse not (isInstanceOf (data, v, cls)) then
                  failC ("ClassConstraintComponent", SOME v, "value does not have required sh:class")
                else ()) valueNodes) (G.objectsOf (shapes, shapeNode, sh "class"))

            (* 2. sh:datatypeIri *)
            val () = List.app (fn dtTerm =>
              case dtTerm of
                T.Iri dt =>
                  List.app (fn v =>
                    case v of
                      T.Literal lit =>
                        if #datatypeIri lit <> dt orelse not (T.isWellTypedLiteral lit) then
                          failC ("DatatypeConstraintComponent", SOME v, "literal fails sh:datatypeIri " ^ dt)
                        else ()
                    | _ => failC ("DatatypeConstraintComponent", SOME v, "non-literal fails sh:datatypeIri " ^ dt)) valueNodes
              | _ => ()) (G.objectsOf (shapes, shapeNode, sh "datatype"))

            (* 3. sh:nodeKind *)
            val () = List.app (fn nk =>
              case nk of
                T.Iri k =>
                  List.app (fn v =>
                    let
                      val ok =
                        if k = V.sh "BlankNode" then T.isBlank v
                        else if k = V.sh "IRI" then T.isIri v
                        else if k = V.sh "Literal" then T.isLiteral v
                        else if k = V.sh "BlankNodeOrIRI" then T.isBlank v orelse T.isIri v
                        else if k = V.sh "BlankNodeOrLiteral" then T.isBlank v orelse T.isLiteral v
                        else if k = V.sh "IRIOrLiteral" then T.isIri v orelse T.isLiteral v
                        else true
                    in if not ok then failC ("NodeKindConstraintComponent", SOME v, "value fails sh:nodeKind") else () end) valueNodes
              | _ => ()) (G.objectsOf (shapes, shapeNode, sh "nodeKind"))

            (* 4 & 5. sh:minCount / sh:maxCount *)
            val valCountInf = IntInf.fromInt (length valueNodes)
            val () = List.app (fn mc =>
              case termIntInf mc of
                SOME n => if IntInf.< (valCountInf, n) then failC ("MinCountConstraintComponent", NONE, "fewer than " ^ IntInf.toString n ^ " values") else ()
              | NONE => ()) (G.objectsOf (shapes, shapeNode, sh "minCount"))
            val () = List.app (fn mc =>
              case termIntInf mc of
                SOME n => if IntInf.> (valCountInf, n) then failC ("MaxCountConstraintComponent", NONE, "more than " ^ IntInf.toString n ^ " values") else ()
              | NONE => ()) (G.objectsOf (shapes, shapeNode, sh "maxCount"))

            (* 6-9. Value ranges: minExclusive, minInclusive, maxExclusive, maxInclusive *)
            fun checkRange (propName, compName, okFn) =
              List.app (fn bound =>
                List.app (fn v =>
                  case compareValues (v, bound) of
                    SOME ord => if okFn ord then () else failC (compName, SOME v, "value fails " ^ propName)
                  | NONE => failC (compName, SOME v, "incomparable value for " ^ propName)) valueNodes)
                (G.objectsOf (shapes, shapeNode, sh propName))
            val () = checkRange ("minExclusive", "MinExclusiveConstraintComponent", fn ord => ord = GREATER)
            val () = checkRange ("minInclusive", "MinInclusiveConstraintComponent", fn ord => ord = GREATER orelse ord = EQUAL)
            val () = checkRange ("maxExclusive", "MaxExclusiveConstraintComponent", fn ord => ord = LESS)
            val () = checkRange ("maxInclusive", "MaxInclusiveConstraintComponent", fn ord => ord = LESS orelse ord = EQUAL)

            (* 10 & 11. sh:minLength / sh:maxLength *)
            val () = List.app (fn ml =>
              case termIntInf ml of
                SOME n => List.app (fn v =>
                  if T.isBlank v orelse IntInf.< (IntInf.fromInt (utf8Length (T.lexicalForm v)), n) then
                    failC ("MinLengthConstraintComponent", SOME v, "value shorter than sh:minLength")
                  else ()) valueNodes
              | NONE => ()) (G.objectsOf (shapes, shapeNode, sh "minLength"))
            val () = List.app (fn ml =>
              case termIntInf ml of
                SOME n => List.app (fn v =>
                  if T.isBlank v orelse IntInf.> (IntInf.fromInt (utf8Length (T.lexicalForm v)), n) then
                    failC ("MaxLengthConstraintComponent", SOME v, "value longer than sh:maxLength")
                  else ()) valueNodes
              | NONE => ()) (G.objectsOf (shapes, shapeNode, sh "maxLength"))

            (* 12. sh:pattern (+ sh:flags) *)
            val flagsStr = case G.objectOf (shapes, shapeNode, sh "flags") of SOME (T.Literal {lex, ...}) => lex | _ => ""
            fun mkFlags s : Regex.flags = {
              dotAll = CharVector.exists (fn c => c = #"s") s,
              multiLine = CharVector.exists (fn c => c = #"m") s,
              caseInsensitive = CharVector.exists (fn c => c = #"i") s,
              ignoreWhitespace = CharVector.exists (fn c => c = #"x") s,
              literal = CharVector.exists (fn c => c = #"q") s
            }
            val () = List.app (fn patTerm =>
              case patTerm of
                T.Literal {lex = pat, ...} =>
                  let
                    val rxOpt = SOME (Regex.compile {dialect = Regex.XPath3_1, flags = mkFlags flagsStr, maxSteps = SOME 100000} pat) handle Regex.RegexError _ => NONE
                  in
                    case rxOpt of
                      NONE => ()
                    | SOME rx =>
                        List.app (fn v =>
                          if T.isBlank v then
                            failC ("PatternConstraintComponent", SOME v, "blank node does not match sh:pattern")
                          else
                            let
                              val matched =
                                Regex.isMatch (rx, T.lexicalForm v)
                                handle Regex.RegexError {code, message, ...} =>
                                  if code = "PCRE-STEPS" orelse String.isSubstring "step" (Ascii.toLower message) then
                                    RdfError.fail (RdfError.LimitExceeded, "RDF-SHACL-REGEX", message)
                                  else false
                            in
                              if not matched then failC ("PatternConstraintComponent", SOME v, "value does not match sh:pattern") else ()
                            end) valueNodes
                  end
              | _ => ()) (G.objectsOf (shapes, shapeNode, sh "pattern"))

            (* 13. sh:languageIn *)
            val () = List.app (fn listHead =>
              case G.readList (shapes, listHead) of
                SOME rangeTerms =>
                  let val ranges = List.mapPartial (fn T.Literal {lex, ...} => SOME lex | _ => NONE) rangeTerms
                  in
                    List.app (fn v =>
                      case v of
                        T.Literal {lang = SOME lg, ...} =>
                          if List.exists (fn r => Bcp47.matchBasic {tag = lg, range = r}) ranges then ()
                          else failC ("LanguageInConstraintComponent", SOME v, "language tag not in sh:languageIn")
                      | _ => failC ("LanguageInConstraintComponent", SOME v, "non-language-tagged value fails sh:languageIn")) valueNodes
                  end
              | NONE => ()) (G.objectsOf (shapes, shapeNode, sh "languageIn"))

            (* 14. sh:uniqueLang (one result per duplicated non-empty language tag) *)
            val () =
              case G.objectOf (shapes, shapeNode, sh "uniqueLang") of
                SOME ul =>
                  if isTrueBoolTerm ul then
                    let
                      val langs = List.mapPartial (fn T.Literal {lang = SOME lg, ...} => SOME (Bcp47.toLower lg) | _ => NONE) valueNodes
                      fun findDups ([], _, _) = ()
                        | findDups (x :: xs, seenL, reported) =
                            if StringSet.member (seenL, x) then
                              if StringSet.member (reported, x) then findDups (xs, seenL, reported)
                              else (failC ("UniqueLangConstraintComponent", NONE, "duplicate language tag @" ^ x);
                                    findDups (xs, seenL, StringSet.add (reported, x)))
                            else findDups (xs, StringSet.add (seenL, x), reported)
                    in findDups (langs, StringSet.empty, StringSet.empty) end
                  else ()
              | _ => ()

            (* 15-18. Property pair constraints: sh:equals, sh:disjoint, sh:lessThan, sh:lessThanOrEquals *)
            val () = List.app (fn p2 =>
              let val otherVals = G.objectsOf (data, focusNode, p2)
              in
                List.app (fn v => if not (List.exists (fn o2 => T.sameTerm (v, o2)) otherVals) then failC ("EqualsConstraintComponent", SOME v, "missing in sh:equals property") else ()) valueNodes;
                List.app (fn o2 => if not (List.exists (fn v => T.sameTerm (v, o2)) valueNodes) then failC ("EqualsConstraintComponent", SOME o2, "extra in sh:equals property") else ()) otherVals
              end) (G.objectsOf (shapes, shapeNode, sh "equals"))
            val () = List.app (fn p2 =>
              let val otherVals = G.objectsOf (data, focusNode, p2)
              in
                List.app (fn v => if List.exists (fn o2 => T.sameTerm (v, o2)) otherVals then failC ("DisjointConstraintComponent", SOME v, "value violates sh:disjoint") else ()) valueNodes
              end) (G.objectsOf (shapes, shapeNode, sh "disjoint"))
            val () = List.app (fn p2 =>
              let val otherVals = G.objectsOf (data, focusNode, p2)
              in
                List.app (fn v => List.app (fn o2 =>
                  case compareValues (v, o2) of SOME LESS => () | _ => failC ("LessThanConstraintComponent", SOME v, "value violates sh:lessThan")) otherVals) valueNodes
              end) (G.objectsOf (shapes, shapeNode, sh "lessThan"))
            val () = List.app (fn p2 =>
              let val otherVals = G.objectsOf (data, focusNode, p2)
              in
                List.app (fn v => List.app (fn o2 =>
                  case compareValues (v, o2) of SOME LESS => () | SOME EQUAL => () | _ => failC ("LessThanOrEqualsConstraintComponent", SOME v, "value violates sh:lessThanOrEquals")) otherVals) valueNodes
              end) (G.objectsOf (shapes, shapeNode, sh "lessThanOrEquals"))

            (* 19-22. Logical constraints: sh:not, sh:and, sh:or, sh:xone *)
            val () = List.app (fn subS =>
              List.app (fn v =>
                if checkShapeConforms (depth + 1, seen', subS, v) then
                  failC ("NotConstraintComponent", SOME v, "value conforms to sh:not shape")
                else ()) valueNodes) (G.objectsOf (shapes, shapeNode, sh "not"))
            val () = List.app (fn listHead =>
              case G.readList (shapes, listHead) of
                SOME subShapes =>
                  List.app (fn v =>
                    if not (List.all (fn s => checkShapeConforms (depth + 1, seen', s, v)) subShapes) then
                      failC ("AndConstraintComponent", SOME v, "value fails sh:and")
                    else ()) valueNodes
              | NONE => ()) (G.objectsOf (shapes, shapeNode, sh "and"))
            val () = List.app (fn listHead =>
              case G.readList (shapes, listHead) of
                SOME subShapes =>
                  List.app (fn v =>
                    if not (List.exists (fn s => checkShapeConforms (depth + 1, seen', s, v)) subShapes) then
                      failC ("OrConstraintComponent", SOME v, "value fails sh:or")
                    else ()) valueNodes
              | NONE => ()) (G.objectsOf (shapes, shapeNode, sh "or"))
            val () = List.app (fn listHead =>
              case G.readList (shapes, listHead) of
                SOME subShapes =>
                  List.app (fn v =>
                    let val cnt = length (List.filter (fn s => checkShapeConforms (depth + 1, seen', s, v)) subShapes)
                    in if cnt <> 1 then failC ("XoneConstraintComponent", SOME v, "value must conform to exactly one sh:xone shape") else () end) valueNodes
              | NONE => ()) (G.objectsOf (shapes, shapeNode, sh "xone"))

            (* 23-24. Shape-based: sh:node & sh:property *)
            val () = List.app (fn subS =>
              List.app (fn v =>
                if not (checkShapeConforms (depth + 1, seen', subS, v)) then
                  failC ("NodeConstraintComponent", SOME v, "value fails sh:node shape")
                else ()) valueNodes) (G.objectsOf (shapes, shapeNode, sh "node"))
            val () = List.app (fn propS =>
              List.app (fn v => validateShapeInto (depth + 1, seen', SOME shapeNode, propS, v, outRef)) valueNodes)
              (G.objectsOf (shapes, shapeNode, sh "property"))

            (* 25-27. Qualified value shapes (+ sh:qualifiedValueShapesDisjoint) *)
            val isDisjointQ =
              case G.objectOf (shapes, shapeNode, sh "qualifiedValueShapesDisjoint") of
                SOME t => isTrueBoolTerm t
              | NONE => false
            val siblingQShapes =
              if not isDisjointQ then []
              else
                let
                  val parents =
                    case parentShapeOpt of
                      SOME p => [p]
                    | NONE => List.map #s (G.match shapes {s = NONE, p = SOME (sh "property"), obj = SOME shapeNode})
                  val sibProps = List.concat (List.map (fn p => G.objectsOf (shapes, p, sh "property")) parents)
                  val otherSibs = List.filter (fn s => not (T.sameTerm (s, shapeNode))) sibProps
                in dedupTerms (List.concat (List.map (fn s => G.objectsOf (shapes, s, sh "qualifiedValueShape")) otherSibs)) end
            val () = List.app (fn qShape =>
              let
                val otherQs = List.filter (fn qs => not (T.sameTerm (qs, qShape))) siblingQShapes
                val matching =
                  List.filter (fn v =>
                    checkShapeConforms (depth + 1, seen', qShape, v)
                    andalso not (List.exists (fn oq => checkShapeConforms (depth + 1, seen', oq, v)) otherQs)) valueNodes
                val cntInf = IntInf.fromInt (length matching)
              in
                (case Option.mapPartial termIntInf (G.objectOf (shapes, shapeNode, sh "qualifiedMinCount")) of
                   SOME mn => if IntInf.< (cntInf, mn) then failC ("QualifiedMinCountConstraintComponent", NONE, "fewer qualified values than sh:qualifiedMinCount") else ()
                 | NONE => ());
                (case Option.mapPartial termIntInf (G.objectOf (shapes, shapeNode, sh "qualifiedMaxCount")) of
                   SOME mx => if IntInf.> (cntInf, mx) then failC ("QualifiedMaxCountConstraintComponent", NONE, "more qualified values than sh:qualifiedMaxCount") else ()
                 | NONE => ())
              end) (G.objectsOf (shapes, shapeNode, sh "qualifiedValueShape"))

            (* 28. sh:closed + sh:ignoredProperties *)
            val () =
              case G.objectOf (shapes, shapeNode, sh "closed") of
                SOME clTerm =>
                  if isTrueBoolTerm clTerm then
                    let
                      val allowedFromProps =
                        List.mapPartial (fn ps =>
                          case G.objectOf (shapes, ps, sh "path") of
                            SOME (p as T.Iri _) => SOME p
                          | _ => NONE) (G.objectsOf (shapes, shapeNode, sh "property"))
                      val ignored =
                        List.concat (List.mapPartial (fn h => G.readList (shapes, h)) (G.objectsOf (shapes, shapeNode, sh "ignoredProperties")))
                      val allowed = allowedFromProps @ ignored
                    in
                      List.app (fn v =>
                        List.app (fn {p, obj, ...} =>
                          if List.exists (fn a => T.sameTerm (a, p)) allowed then ()
                          else outRef := {
                            focusNode = v, resultPath = SOME p, value = SOME obj,
                            sourceShape = shapeNode, sourceConstraintComponent = V.sh "ClosedConstraintComponent",
                            severity = sev, message = shapeMsg (shapeNode, "unexpected predicate on sh:closed shape")
                          } :: !outRef) (G.match data {s = SOME v, p = NONE, obj = NONE})) valueNodes
                    end
                  else ()
              | _ => ()

            (* 29. sh:hasValue *)
            val () = List.app (fn hv =>
              if not (List.exists (fn v => T.sameTerm (v, hv)) valueNodes) then
                failC ("HasValueConstraintComponent", NONE, "missing required sh:hasValue")
              else ()) (G.objectsOf (shapes, shapeNode, sh "hasValue"))

            (* 30. sh:in *)
            val () = List.app (fn listHead =>
              case G.readList (shapes, listHead) of
                SOME allowed =>
                  List.app (fn v =>
                    if not (List.exists (fn a => T.sameTerm (a, v)) allowed) then
                      failC ("InConstraintComponent", SOME v, "value not in sh:in list")
                    else ()) valueNodes
              | NONE => ()) (G.objectsOf (shapes, shapeNode, sh "in"))
          in () end
        end

      (* Discover all shapes with targets *)
      val shapeCandidates = dedupTerms (
        List.map #s (G.match shapes {s = NONE, p = SOME tType, obj = SOME (sh "NodeShape")})
        @ List.map #s (G.match shapes {s = NONE, p = SOME tType, obj = SOME (sh "PropertyShape")})
        @ List.map #s (G.match shapes {s = NONE, p = SOME (sh "targetNode"), obj = NONE})
        @ List.map #s (G.match shapes {s = NONE, p = SOME (sh "targetClass"), obj = NONE})
        @ List.map #s (G.match shapes {s = NONE, p = SOME (sh "targetSubjectsOf"), obj = NONE})
        @ List.map #s (G.match shapes {s = NONE, p = SOME (sh "targetObjectsOf"), obj = NONE})
      )

      val () = List.app (fn shapeNode =>
        if isDeactivated shapeNode then ()
        else
          let
            val tNodes = G.objectsOf (shapes, shapeNode, sh "targetNode")
            val tClasses =
              G.objectsOf (shapes, shapeNode, sh "targetClass")
              @ (if G.contains (shapes, {s = shapeNode, p = tType, obj = tRdfsClass}) then [shapeNode] else [])
            val fromClasses = List.concat (List.map (fn c => allInstancesOf (data, c)) tClasses)
            val fromSubjOf = List.concat (List.map (fn p => List.map #s (G.match data {s = NONE, p = SOME p, obj = NONE})) (G.objectsOf (shapes, shapeNode, sh "targetSubjectsOf")))
            val fromObjOf = List.concat (List.map (fn p => List.map #obj (G.match data {s = NONE, p = SOME p, obj = NONE})) (G.objectsOf (shapes, shapeNode, sh "targetObjectsOf")))
            val targets = dedupTerms (tNodes @ fromClasses @ fromSubjOf @ fromObjOf)
          in
            List.app (fn fnNode => validateShapeInto (0, [], NONE, shapeNode, fnNode, resultsRev)) targets
          end) shapeCandidates

      val results = List.rev (!resultsRev)
    in {conforms = null results, results = results} end

  fun conforms args = #conforms (validate args)

  fun reportToGraph ({conforms, results} : validation_report) : G.graph =
    let
      val repNode = T.Blank "report"
      val baseTs = [
        {s = repNode, p = tType, obj = sh "ValidationReport"},
        {s = repNode, p = sh "conforms", obj = T.boolLit conforms}
      ]
      fun mkRes (idx, r : validation_result) =
        let
          val rn = T.Blank ("result" ^ Int.toString idx)
        in
          [
            {s = repNode, p = sh "result", obj = rn},
            {s = rn, p = tType, obj = sh "ValidationResult"},
            {s = rn, p = sh "focusNode", obj = #focusNode r},
            {s = rn, p = sh "sourceShape", obj = #sourceShape r},
            {s = rn, p = sh "sourceConstraintComponent", obj = T.Iri (#sourceConstraintComponent r)},
            {s = rn, p = sh "resultSeverity", obj = T.Iri (severityToIri (#severity r))},
            {s = rn, p = sh "resultMessage", obj = T.stringLit (#message r)}
          ]
          @ (case #resultPath r of SOME p => [{s = rn, p = sh "resultPath", obj = p}] | NONE => [])
          @ (case #value r of SOME v => [{s = rn, p = sh "value", obj = v}] | NONE => [])
        end
      fun buildRes (_, [], acc) = List.concat (List.rev acc)
        | buildRes (idx, r :: rs, acc) = buildRes (idx + 1, rs, mkRes (idx, r) :: acc)
      val resTs = buildRes (1, results, [])
    in G.fromTriples (baseTs @ resTs) end
end
