(* W3C RDF 1.1 Semantics (RDF, RDFS, D-Entailment) and OWL 2 RL/RDF fixpoint
   reasoner (docs/plans/lib/rdf.md, M8).

   Implements: RDF_REASON *)
structure RdfReason :> RDF_REASON =
struct
  structure T = RdfTerm
  structure G = RdfGraph
  structure V = RdfVocab

  datatype regime = Simple | Rdf | Rdfs | DEntailment | Owl2Rl

  type config = {
    regime : regime,
    limits : RdfLimits.limits
  }

  type result = {
    graph : G.graph,
    consistent : bool,
    inconsistencies : string list,
    iterations : int
  }

  val tType        = T.Iri V.rdfType
  val tProp        = T.Iri V.rdfProperty
  val tSubClass    = T.Iri V.rdfsSubClassOf
  val tSubProp     = T.Iri V.rdfsSubPropertyOf
  val tDomain      = T.Iri V.rdfsDomain
  val tRange       = T.Iri V.rdfsRange
  val tClass       = T.Iri V.rdfsClass
  val tResource    = T.Iri V.rdfsResource
  val tLiteral     = T.Iri V.rdfsLiteral
  val tDatatype    = T.Iri V.rdfsDatatype
  val tCmp         = T.Iri V.rdfsContainerMembershipProperty
  val tMember      = T.Iri V.rdfsMember
  val tSameAs      = T.Iri V.owlSameAs
  val tDiffFrom    = T.Iri V.owlDifferentFrom
  val tNothing     = T.Iri V.owlNothing
  val tEqClass     = T.Iri V.owlEquivalentClass
  val tEqProp      = T.Iri V.owlEquivalentProperty
  val tDisjoint    = T.Iri V.owlDisjointWith
  val tInverseOf   = T.Iri V.owlInverseOf
  val tTransProp   = T.Iri V.owlTransitiveProperty
  val tSymProp     = T.Iri V.owlSymmetricProperty
  val tAsymProp    = T.Iri V.owlAsymmetricProperty
  val tFuncProp    = T.Iri V.owlFunctionalProperty
  val tInvFuncProp = T.Iri V.owlInverseFunctionalProperty
  val tIrrefProp   = T.Iri V.owlIrreflexiveProperty
  val tPropChain   = T.Iri V.owlPropertyChainAxiom
  val tPropDisj    = T.Iri V.owlPropertyDisjointWith
  val tInterOf     = T.Iri V.owlIntersectionOf
  val tUnionOf     = T.Iri V.owlUnionOf
  val tOnProp      = T.Iri V.owlOnProperty
  val tSomeVal     = T.Iri V.owlSomeValuesFrom
  val tAllVal      = T.Iri V.owlAllValuesFrom
  val tHasVal      = T.Iri V.owlHasValue
  val tMaxCard     = T.Iri V.owlMaxCardinality
  val tHasKey      = T.Iri V.owlHasKey

  fun isRdfMemberProp (T.Iri u) =
        let val pfx = V.nsRdf ^ "_"
        in String.isPrefix pfx u andalso String.size u > String.size pfx
           andalso CharVector.all Ascii.isDigit (String.extract (u, String.size pfx, NONE)) end
    | isRdfMemberProp _ = false

  fun checkIllTypedLiterals (g : G.graph) : string list =
    List.mapPartial (fn {obj, ...} =>
      case obj of
        T.Literal lit =>
          if T.isWellTypedLiteral lit then NONE
          else SOME ("ill-typed literal \"" ^ #lex lit ^ "\"^^<" ^ #datatypeIri lit ^ ">")
      | _ => NONE) (G.triples g)

  fun stepOnce (reg : regime, g : G.graph) : T.triple list * string list =
    let
      val newRev = ref ([] : T.triple list)
      val incRev = ref ([] : string list)
      fun emit (tr : T.triple) =
        if not (G.contains (g, tr)) andalso T.isWellFormedTriple {profile = T.Rdf1_2, generalized = false} tr then
          newRev := tr :: !newRev
        else ()
      fun bad msg = incRev := msg :: !incRev

      val allTs = G.triples g

      (* ---- RDF rules ---- *)
      val () =
        if reg = Simple then ()
        else
          List.app (fn {p, ...} =>
            (emit {s = p, p = tType, obj = tProp};
             if isRdfMemberProp p then emit {s = p, p = tType, obj = tCmp} else ())) allTs

      (* ---- RDFS rules (rdfs2..rdfs13) ---- *)
      val () =
        if reg = Simple orelse reg = Rdf then ()
        else
          let
            (* rdfs2 (domain) & rdfs3 (range) *)
            val () = List.app (fn {s = prop, obj = dom, ...} =>
              List.app (fn {s = x, ...} => emit {s = x, p = tType, obj = dom}) (G.match g {s = NONE, p = SOME prop, obj = NONE}))
              (G.match g {s = NONE, p = SOME tDomain, obj = NONE})
            val () = List.app (fn {s = prop, obj = rng, ...} =>
              List.app (fn {obj = y, ...} => if not (T.isLiteral y) then emit {s = y, p = tType, obj = rng} else ())
                (G.match g {s = NONE, p = SOME prop, obj = NONE}))
              (G.match g {s = NONE, p = SOME tRange, obj = NONE})

            (* rdfs5 (subPropertyOf trans), rdfs6 (refl), rdfs7 (transfer) *)
            val subProps = G.match g {s = NONE, p = SOME tSubProp, obj = NONE}
            val () = List.app (fn {s = p1, obj = p2, ...} =>
              (List.app (fn {obj = p3, ...} => emit {s = p1, p = tSubProp, obj = p3}) (G.match g {s = SOME p2, p = SOME tSubProp, obj = NONE});
               List.app (fn {s = x, obj = y, ...} => emit {s = x, p = p2, obj = y}) (G.match g {s = NONE, p = SOME p1, obj = NONE}))) subProps
            val () = List.app (fn {s = p, ...} => emit {s = p, p = tSubProp, obj = p}) (G.match g {s = NONE, p = SOME tType, obj = SOME tProp})

            (* rdfs8, rdfs9 (subClassOf transfer), rdfs10 (refl), rdfs11 (trans) *)
            val subClasses = G.match g {s = NONE, p = SOME tSubClass, obj = NONE}
            val () = List.app (fn {s = c1, obj = c2, ...} =>
              (List.app (fn {obj = c3, ...} => emit {s = c1, p = tSubClass, obj = c3}) (G.match g {s = SOME c2, p = SOME tSubClass, obj = NONE});
               List.app (fn {s = x, ...} => emit {s = x, p = tType, obj = c2}) (G.match g {s = NONE, p = SOME tType, obj = SOME c1}))) subClasses
            val () = List.app (fn {s = c, ...} =>
              (emit {s = c, p = tSubClass, obj = c};
               emit {s = c, p = tSubClass, obj = tResource})) (G.match g {s = NONE, p = SOME tType, obj = SOME tClass})

            (* rdfs12 & rdfs13 *)
            val () = List.app (fn {s = p, ...} => emit {s = p, p = tSubProp, obj = tMember}) (G.match g {s = NONE, p = SOME tType, obj = SOME tCmp})
            val () = List.app (fn {s = d, ...} => emit {s = d, p = tSubClass, obj = tLiteral}) (G.match g {s = NONE, p = SOME tType, obj = SOME tDatatype})
          in () end

      (* ---- OWL 2 RL / RDF Rules (OWL 2 Profiles section 4.3) ---- *)
      val () =
        if reg <> Owl2Rl then ()
        else
          let
            (* Equality: eq-sym, eq-trans, eq-rep-s/o, eq-diff1 *)
            val sames = G.match g {s = NONE, p = SOME tSameAs, obj = NONE}
            val () = List.app (fn {s = x, obj = y, ...} =>
              (emit {s = y, p = tSameAs, obj = x};
               List.app (fn {obj = z, ...} => emit {s = x, p = tSameAs, obj = z}) (G.match g {s = SOME y, p = SOME tSameAs, obj = NONE});
               if G.contains (g, {s = x, p = tDiffFrom, obj = y}) then bad "owl:sameAs and owl:differentFrom contradiction" else ();
               List.app (fn {p, obj, ...} => emit {s = y, p = p, obj = obj}) (G.match g {s = SOME x, p = NONE, obj = NONE});
               List.app (fn {s, p, ...} => emit {s = s, p = p, obj = y}) (G.match g {s = NONE, p = NONE, obj = SOME x}))) sames

            (* prp-symp: owl:SymmetricProperty *)
            val () = List.app (fn {s = p, ...} =>
              List.app (fn {s = x, obj = y, ...} => emit {s = y, p = p, obj = x}) (G.match g {s = NONE, p = SOME p, obj = NONE}))
              (G.match g {s = NONE, p = SOME tType, obj = SOME tSymProp})

            (* prp-asyp: owl:AsymmetricProperty *)
            val () = List.app (fn {s = p, ...} =>
              List.app (fn {s = x, obj = y, ...} =>
                if G.contains (g, {s = y, p = p, obj = x}) then bad "owl:AsymmetricProperty violation" else ())
                (G.match g {s = NONE, p = SOME p, obj = NONE}))
              (G.match g {s = NONE, p = SOME tType, obj = SOME tAsymProp})

            (* prp-irp: owl:IrreflexiveProperty *)
            val () = List.app (fn {s = p, ...} =>
              List.app (fn {s = x, obj = y, ...} =>
                if T.sameTerm (x, y) then bad "owl:IrreflexiveProperty violation" else ())
                (G.match g {s = NONE, p = SOME p, obj = NONE}))
              (G.match g {s = NONE, p = SOME tType, obj = SOME tIrrefProp})

            (* prp-trp: owl:TransitiveProperty *)
            val () = List.app (fn {s = p, ...} =>
              List.app (fn {s = x, obj = y, ...} =>
                List.app (fn {obj = z, ...} => emit {s = x, p = p, obj = z}) (G.match g {s = SOME y, p = SOME p, obj = NONE}))
                (G.match g {s = NONE, p = SOME p, obj = NONE}))
              (G.match g {s = NONE, p = SOME tType, obj = SOME tTransProp})

            (* prp-fp: owl:FunctionalProperty *)
            val () = List.app (fn {s = p, ...} =>
              List.app (fn {s = x, obj = y1, ...} =>
                List.app (fn {obj = y2, ...} =>
                  if not (T.sameTerm (y1, y2)) then
                    if T.isLiteral y1 andalso T.isLiteral y2 then
                      (case (y1, y2) of
                         (T.Literal l1, T.Literal l2) => if not (T.literalValueEqual (l1, l2)) then bad "owl:FunctionalProperty distinct literal values" else ()
                       | _ => ())
                    else emit {s = y1, p = tSameAs, obj = y2}
                  else ()) (G.match g {s = SOME x, p = SOME p, obj = NONE}))
                (G.match g {s = NONE, p = SOME p, obj = NONE}))
              (G.match g {s = NONE, p = SOME tType, obj = SOME tFuncProp})

            (* prp-ifp: owl:InverseFunctionalProperty *)
            val () = List.app (fn {s = p, ...} =>
              List.app (fn {s = x1, obj = y, ...} =>
                List.app (fn {s = x2, ...} =>
                  if not (T.sameTerm (x1, x2)) then emit {s = x1, p = tSameAs, obj = x2} else ())
                  (G.match g {s = NONE, p = SOME p, obj = SOME y}))
                (G.match g {s = NONE, p = SOME p, obj = NONE}))
              (G.match g {s = NONE, p = SOME tType, obj = SOME tInvFuncProp})

            (* prp-inv1/2: owl:inverseOf *)
            val () = List.app (fn {s = p1, obj = p2, ...} =>
              (List.app (fn {s = x, obj = y, ...} => emit {s = y, p = p2, obj = x}) (G.match g {s = NONE, p = SOME p1, obj = NONE});
               List.app (fn {s = x, obj = y, ...} => emit {s = y, p = p1, obj = x}) (G.match g {s = NONE, p = SOME p2, obj = NONE})))
              (G.match g {s = NONE, p = SOME tInverseOf, obj = NONE})

            (* prp-eqp1/2: owl:equivalentProperty *)
            val () = List.app (fn {s = p1, obj = p2, ...} =>
              (emit {s = p1, p = tSubProp, obj = p2}; emit {s = p2, p = tSubProp, obj = p1}))
              (G.match g {s = NONE, p = SOME tEqProp, obj = NONE})

            (* prp-pdw: owl:propertyDisjointWith *)
            val () = List.app (fn {s = p1, obj = p2, ...} =>
              List.app (fn {s = x, obj = y, ...} =>
                if G.contains (g, {s = x, p = p2, obj = y}) then bad "owl:propertyDisjointWith violation" else ())
                (G.match g {s = NONE, p = SOME p1, obj = NONE}))
              (G.match g {s = NONE, p = SOME tPropDisj, obj = NONE})

            (* prp-spo2: owl:propertyChainAxiom *)
            val () = List.app (fn {s = p, obj = listHead, ...} =>
              case G.readList (g, listHead) of
                SOME (p1 :: restPs) =>
                  let
                    fun walkChain (curNodes : T.term list, []) = curNodes
                      | walkChain (curNodes, pk :: ps) =
                          let val nexts = List.concat (List.map (fn u => G.objectsOf (g, u, pk)) curNodes)
                          in walkChain (nexts, ps) end
                  in
                    List.app (fn {s = u0, obj = u1, ...} =>
                      List.app (fn uEnd => emit {s = u0, p = p, obj = uEnd}) (walkChain ([u1], restPs)))
                      (G.match g {s = NONE, p = SOME p1, obj = NONE})
                  end
              | _ => ()) (G.match g {s = NONE, p = SOME tPropChain, obj = NONE})

            (* cax-eqc1/2: owl:equivalentClass *)
            val () = List.app (fn {s = c1, obj = c2, ...} =>
              (emit {s = c1, p = tSubClass, obj = c2}; emit {s = c2, p = tSubClass, obj = c1}))
              (G.match g {s = NONE, p = SOME tEqClass, obj = NONE})

            (* cax-dw: owl:disjointWith & cls-nothing2 *)
            val () = List.app (fn {s = c1, obj = c2, ...} =>
              List.app (fn {s = x, ...} =>
                if G.contains (g, {s = x, p = tType, obj = c2}) then bad "owl:disjointWith violation" else ())
                (G.match g {s = NONE, p = SOME tType, obj = SOME c1}))
              (G.match g {s = NONE, p = SOME tDisjoint, obj = NONE})
            val () =
              if not (null (G.match g {s = NONE, p = SOME tType, obj = SOME tNothing})) then
                bad "instance of owl:Nothing"
              else ()

            (* cls-int1/2: owl:intersectionOf *)
            val () = List.app (fn {s = c, obj = listHead, ...} =>
              case G.readList (g, listHead) of
                SOME cs =>
                  (List.app (fn {s = x, ...} =>
                     List.app (fn ci => emit {s = x, p = tType, obj = ci}) cs) (G.match g {s = NONE, p = SOME tType, obj = SOME c});
                   case cs of
                     c0 :: restCs =>
                       List.app (fn {s = x, ...} =>
                         if List.all (fn ci => G.contains (g, {s = x, p = tType, obj = ci})) restCs then
                           emit {s = x, p = tType, obj = c}
                         else ()) (G.match g {s = NONE, p = SOME tType, obj = SOME c0})
                   | [] => ())
              | NONE => ()) (G.match g {s = NONE, p = SOME tInterOf, obj = NONE})

            (* cls-uni: owl:unionOf *)
            val () = List.app (fn {s = c, obj = listHead, ...} =>
              case G.readList (g, listHead) of
                SOME cs => List.app (fn ci => emit {s = ci, p = tSubClass, obj = c}) cs
              | NONE => ()) (G.match g {s = NONE, p = SOME tUnionOf, obj = NONE})

            (* cls-svf1/2, cls-avf, cls-hv1/2, cls-maxc1/2 *)
            val () = List.app (fn {s = r, obj = p, ...} =>
              let
                val () = List.app (fn {obj = y, ...} =>
                  List.app (fn {s = u, obj = v, ...} =>
                    if G.contains (g, {s = v, p = tType, obj = y}) then emit {s = u, p = tType, obj = r} else ())
                    (G.match g {s = NONE, p = SOME p, obj = NONE})) (G.match g {s = SOME r, p = SOME tSomeVal, obj = NONE})
                val () = List.app (fn {obj = y, ...} =>
                  List.app (fn {s = u, ...} =>
                    List.app (fn {obj = v, ...} => emit {s = v, p = tType, obj = y}) (G.match g {s = SOME u, p = SOME p, obj = NONE}))
                    (G.match g {s = NONE, p = SOME tType, obj = SOME r})) (G.match g {s = SOME r, p = SOME tAllVal, obj = NONE})
                val () = List.app (fn {obj = v, ...} =>
                  (List.app (fn {s = u, ...} => emit {s = u, p = p, obj = v}) (G.match g {s = NONE, p = SOME tType, obj = SOME r});
                   List.app (fn {s = u, ...} => emit {s = u, p = tType, obj = r}) (G.match g {s = NONE, p = SOME p, obj = SOME v})))
                  (G.match g {s = SOME r, p = SOME tHasVal, obj = NONE})
                val () = List.app (fn {obj = card, ...} =>
                  case card of
                    T.Literal {lex = "0", ...} =>
                      List.app (fn {s = u, ...} =>
                        if not (null (G.match g {s = SOME u, p = SOME p, obj = NONE})) then bad "owl:maxCardinality 0 violation" else ())
                        (G.match g {s = NONE, p = SOME tType, obj = SOME r})
                  | T.Literal {lex = "1", ...} =>
                      List.app (fn {s = u, ...} =>
                        let val vs = G.objectsOf (g, u, p)
                        in List.app (fn v1 => List.app (fn v2 =>
                             if not (T.sameTerm (v1, v2)) then emit {s = v1, p = tSameAs, obj = v2} else ()) vs) vs end)
                        (G.match g {s = NONE, p = SOME tType, obj = SOME r})
                  | _ => ()) (G.match g {s = SOME r, p = SOME tMaxCard, obj = NONE})
              in () end) (G.match g {s = NONE, p = SOME tOnProp, obj = NONE})

            (* prp-key: owl:hasKey *)
            val () = List.app (fn {s = c, obj = listHead, ...} =>
              case G.readList (g, listHead) of
                SOME (ks as (_ :: _)) =>
                  let val insts = List.map #s (G.match g {s = NONE, p = SOME tType, obj = SOME c})
                  in
                    List.app (fn x =>
                      List.app (fn y =>
                        if not (T.sameTerm (x, y)) andalso
                           List.all (fn kp =>
                             List.exists (fn vx => List.exists (fn vy => T.sameTerm (vx, vy)) (G.objectsOf (g, y, kp)))
                               (G.objectsOf (g, x, kp))) ks then
                          emit {s = x, p = tSameAs, obj = y}
                        else ()) insts) insts
                  end
              | _ => ()) (G.match g {s = NONE, p = SOME tHasKey, obj = NONE})
          in () end
    in (!newRev, !incRev) end

  fun materialize ({regime, limits} : config) (g0 : G.graph) : result =
    let
      val maxIter = #maxReasonIterations limits
      val maxInf = #maxInferredTriples limits
      val initSize = G.size g0
      val litIncs =
        if regime = DEntailment orelse regime = Owl2Rl then checkIllTypedLiterals g0
        else []

      fun loop (iter, curG, incs) =
        if iter >= maxIter then
          RdfError.fail (RdfError.LimitExceeded, "RDF-RSN-ITER", "reasoner exceeded maxReasonIterations")
        else
          let
            val (added, stepIncs) = stepOnce (regime, curG)
            val allIncs = stepIncs @ incs
          in
            if null added then
              {graph = curG, consistent = null allIncs, inconsistencies = allIncs, iterations = iter + 1}
            else
              let val nextG = G.addAll (added, curG)
              in
                if G.size nextG - initSize > maxInf then
                  RdfError.fail (RdfError.LimitExceeded, "RDF-RSN-MAXT", "reasoner exceeded maxInferredTriples")
                else if G.size nextG = G.size curG then
                  {graph = nextG, consistent = null allIncs, inconsistencies = allIncs, iterations = iter + 1}
                else loop (iter + 1, nextG, allIncs)
              end
          end
    in
      if regime = Simple then
        {graph = g0, consistent = true, inconsistencies = [], iterations = 0}
      else loop (0, g0, litIncs)
    end

  fun isConsistent cfg g = #consistent (materialize cfg g)

  (* Subgraph homomorphism check with blank-node existential instantiation *)
  fun entails cfg {premise : G.graph, conclusion : G.graph} : bool =
    let
      val mat = materialize cfg premise
    in
      if not (#consistent mat) then true (* Ex falso quodlibet per W3C RDF Semantics *)
      else
        let
          val gP = #graph mat
          val cTriples = G.triples conclusion
          val (groundTs, bnodeTs) =
            List.partition (fn {s, p, obj} => not (T.isBlank s) andalso not (T.isBlank p) andalso not (T.isBlank obj)) cTriples
          val groundOk = List.all (fn t => G.contains (gP, t)) groundTs
          fun subst (env : (string * T.term) list) (t : T.term) =
            case t of
              T.Blank id => (case List.find (fn (k, _) => k = id) env of SOME (_, v) => SOME v | NONE => NONE)
            | x => SOME x
          fun matchList (_, []) = true
            | matchList (env, {s, p, obj} :: rest) =
                let
                  val cands = G.match gP {s = subst env s, p = subst env p, obj = subst env obj}
                  fun tryBind (pat, v, e) =
                    case pat of
                      T.Blank id =>
                        (case List.find (fn (k, _) => k = id) e of
                           SOME (_, bound) => if T.sameTerm (bound, v) then SOME e else NONE
                         | NONE => SOME ((id, v) :: e))
                    | _ => if T.sameTerm (pat, v) then SOME e else NONE
                in
                  List.exists (fn cand =>
                    case tryBind (s, #s cand, env) of
                      NONE => false
                    | SOME e1 =>
                        (case tryBind (p, #p cand, e1) of
                           NONE => false
                         | SOME e2 =>
                             (case tryBind (obj, #obj cand, e2) of
                                NONE => false
                              | SOME e3 => matchList (e3, rest)))) cands
                end
        in
          groundOk andalso matchList ([], bnodeTs)
        end
    end
end
