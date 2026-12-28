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

  structure TermKey =
  struct
    type ord_key = T.term
    val compare = T.compareTerm
  end

  structure TermSet = OrdSetFn (TermKey)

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
  val tMaxQCard    = T.Iri V.owlMaxQualifiedCardinality
  val tOnClass     = T.Iri V.owlOnClass
  val tHasKey      = T.Iri V.owlHasKey
  val tAllDiff     = T.Iri V.owlAllDifferent
  val tDistMembers = T.Iri V.owlDistinctMembers
  val tAllDisjCls  = T.Iri V.owlAllDisjointClasses
  val tMembers     = T.Iri V.owlMembers

  fun isRdfMemberProp (T.Iri u) =
        let val pfx = V.nsRdf ^ "_"
        in
          if String.isPrefix pfx u andalso String.size u > String.size pfx then
            let val rest = String.extract (u, String.size pfx, NONE)
            in String.sub (rest, 0) <> #"0" andalso CharVector.all Ascii.isDigit rest end
          else false
        end
    | isRdfMemberProp _ = false

  fun cardInt (t : T.term) : int option =
    case t of
      T.Literal lit =>
        (case T.literalToAtomic lit of
           SOME {value = XdmAtomic.AInteger k, ...} =>
             if k = IntInf.fromInt 0 then SOME 0
             else if k = IntInf.fromInt 1 then SOME 1
             else NONE
         | _ => NONE)
    | _ => NONE

  fun termsValueEqual (t1 : T.term, t2 : T.term) : bool =
    if T.sameTerm (t1, t2) then true
    else
      case (t1, t2) of
        (T.Literal l1, T.Literal l2) => T.literalValueEqual (l1, l2)
      | _ => false

  fun checkIllTypedLiterals (g : G.graph) : string list =
    List.mapPartial (fn {obj, ...} =>
      case obj of
        T.Literal lit =>
          if T.isWellTypedLiteral lit then NONE
          else SOME ("ill-typed literal \"" ^ #lex lit ^ "\"^^<" ^ #datatypeIri lit ^ ">")
      | _ => NONE) (G.triples g)

  fun stepOnce (reg : regime, g : G.graph, remainingBudget : int, workBudget : int) : G.graph * string list =
    let
      val newG = ref G.empty
      val addedCount = ref 0
      val workCount = ref 0
      val incSet = ref StringSet.empty
      val incRev = ref ([] : string list)
      fun tickWork () =
        let val w = !workCount + 1
        in
          workCount := w;
          if w > workBudget then
            RdfError.fail (RdfError.LimitExceeded, "RDF-RSN-WORK", "reasoner exceeded work budget")
          else ()
        end
      fun emit (tr : T.triple) =
        (tickWork ();
         if not (G.contains (g, tr))
            andalso not (G.contains (!newG, tr))
            andalso T.isWellFormedTriple {profile = T.Rdf1_2, generalized = false} tr then
           let val c = !addedCount + 1
           in
             addedCount := c;
             if c > remainingBudget then
               RdfError.fail (RdfError.LimitExceeded, "RDF-RSN-MAXT", "reasoner exceeded maxInferredTriples")
             else newG := G.add (tr, !newG)
           end
         else ())
      fun bad msg =
        if StringSet.member (!incSet, msg) then ()
        else (incSet := StringSet.add (!incSet, msg); incRev := msg :: !incRev)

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
            (* Equality: eq-sym, eq-trans, eq-rep-s/p/o, eq-diff1 *)
            val sames = G.match g {s = NONE, p = SOME tSameAs, obj = NONE}
            val () = List.app (fn {s = x, obj = y, ...} =>
              (emit {s = y, p = tSameAs, obj = x};
               List.app (fn {obj = z, ...} => emit {s = x, p = tSameAs, obj = z}) (G.match g {s = SOME y, p = SOME tSameAs, obj = NONE});
               if G.contains (g, {s = x, p = tDiffFrom, obj = y}) then bad "owl:sameAs and owl:differentFrom contradiction" else ();
               List.app (fn {p, obj, ...} => emit {s = y, p = p, obj = obj}) (G.match g {s = SOME x, p = NONE, obj = NONE});
               (case y of
                  T.Iri _ => List.app (fn {s, obj, ...} => emit {s = s, p = y, obj = obj}) (G.match g {s = NONE, p = SOME x, obj = NONE})
                | _ => ());
               List.app (fn {s, p, ...} => emit {s = s, p = p, obj = y}) (G.match g {s = NONE, p = NONE, obj = SOME x}))) sames

            (* eq-diff2/3: owl:AllDifferent *)
            val () = List.app (fn {s = ad, ...} =>
              let
                val memberLists = G.objectsOf (g, ad, tMembers) @ G.objectsOf (g, ad, tDistMembers)
              in
                List.app (fn lh =>
                  case G.readList (g, lh) of
                    SOME ms =>
                      let
                        fun checkPairs [] = ()
                          | checkPairs (x :: xs) =
                              (List.app (fn y =>
                                 if T.sameTerm (x, y) orelse G.contains (g, {s = x, p = tSameAs, obj = y}) then
                                   bad "owl:AllDifferent violation"
                                 else ()) xs;
                               checkPairs xs)
                      in checkPairs ms end
                  | NONE => ()) memberLists
              end) (G.match g {s = NONE, p = SOME tType, obj = SOME tAllDiff})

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

            (* prp-spo2: owl:propertyChainAxiom (deduplicated per hop to avoid exponential blowup) *)
            val () = List.app (fn {s = p, obj = listHead, ...} =>
              case G.readList (g, listHead) of
                SOME (p1 :: restPs) =>
                  let
                    fun walkChain (curSet : TermSet.set, []) = TermSet.toList curSet
                      | walkChain (curSet, pk :: ps) =
                          let
                            val nextSet =
                              TermSet.foldl (fn (u, acc) =>
                                (tickWork ();
                                 List.foldl (fn (v, s) => TermSet.add (s, v)) acc (G.objectsOf (g, u, pk))))
                                TermSet.empty curSet
                          in walkChain (nextSet, ps) end
                  in
                    List.app (fn {s = u0, obj = u1, ...} =>
                      List.app (fn uEnd => emit {s = u0, p = p, obj = uEnd}) (walkChain (TermSet.singleton u1, restPs)))
                      (G.match g {s = NONE, p = SOME p1, obj = NONE})
                  end
              | _ => ()) (G.match g {s = NONE, p = SOME tPropChain, obj = NONE})

            (* cax-eqc1/2: owl:equivalentClass *)
            val () = List.app (fn {s = c1, obj = c2, ...} =>
              (emit {s = c1, p = tSubClass, obj = c2}; emit {s = c2, p = tSubClass, obj = c1}))
              (G.match g {s = NONE, p = SOME tEqClass, obj = NONE})

            (* cax-dw: owl:disjointWith, cax-adc: owl:AllDisjointClasses & cls-nothing2 *)
            val () = List.app (fn {s = c1, obj = c2, ...} =>
              List.app (fn {s = x, ...} =>
                if G.contains (g, {s = x, p = tType, obj = c2}) then bad "owl:disjointWith violation" else ())
                (G.match g {s = NONE, p = SOME tType, obj = SOME c1}))
              (G.match g {s = NONE, p = SOME tDisjoint, obj = NONE})
            val () = List.app (fn {s = adc, ...} =>
              List.app (fn lh =>
                case G.readList (g, lh) of
                  SOME cs =>
                    let
                      fun checkPairs [] = ()
                        | checkPairs (c1 :: rest) =
                            (List.app (fn c2 =>
                               List.app (fn {s = x, ...} =>
                                 if G.contains (g, {s = x, p = tType, obj = c2}) then bad "owl:AllDisjointClasses violation" else ())
                                 (G.match g {s = NONE, p = SOME tType, obj = SOME c1})) rest;
                             checkPairs rest)
                    in checkPairs cs end
                | NONE => ()) (G.objectsOf (g, adc, tMembers)))
              (G.match g {s = NONE, p = SOME tType, obj = SOME tAllDisjCls})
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
                  case cardInt card of
                    SOME 0 =>
                      List.app (fn {s = u, ...} =>
                        if not (null (G.match g {s = SOME u, p = SOME p, obj = NONE})) then bad "owl:maxCardinality 0 violation" else ())
                        (G.match g {s = NONE, p = SOME tType, obj = SOME r})
                  | SOME 1 =>
                      List.app (fn {s = u, ...} =>
                        let val vs = G.objectsOf (g, u, p)
                        in List.app (fn v1 => List.app (fn v2 =>
                             if not (T.sameTerm (v1, v2)) then
                               if T.isLiteral v1 andalso T.isLiteral v2 then
                                 (case (v1, v2) of
                                    (T.Literal l1, T.Literal l2) => if not (T.literalValueEqual (l1, l2)) then bad "owl:maxCardinality 1 distinct literal values" else ()
                                  | _ => ())
                               else emit {s = v1, p = tSameAs, obj = v2}
                             else ()) vs) vs end)
                        (G.match g {s = NONE, p = SOME tType, obj = SOME r})
                  | _ => ()) (G.match g {s = SOME r, p = SOME tMaxCard, obj = NONE})
                val () = List.app (fn {obj = card, ...} =>
                  List.app (fn {obj = cls, ...} =>
                    let
                      fun matchesOnClass v =
                        T.sameTerm (cls, T.Iri V.owlThing) orelse G.contains (g, {s = v, p = tType, obj = cls})
                    in
                      case cardInt card of
                        SOME 0 =>
                          List.app (fn {s = u, ...} =>
                            if List.exists matchesOnClass (G.objectsOf (g, u, p)) then bad "owl:maxQualifiedCardinality 0 violation" else ())
                            (G.match g {s = NONE, p = SOME tType, obj = SOME r})
                      | SOME 1 =>
                          List.app (fn {s = u, ...} =>
                            let val vs = List.filter matchesOnClass (G.objectsOf (g, u, p))
                            in List.app (fn v1 => List.app (fn v2 =>
                                 if not (T.sameTerm (v1, v2)) then emit {s = v1, p = tSameAs, obj = v2} else ()) vs) vs end)
                            (G.match g {s = NONE, p = SOME tType, obj = SOME r})
                      | _ => ()
                    end) (G.match g {s = SOME r, p = SOME tOnClass, obj = NONE}))
                  (G.match g {s = SOME r, p = SOME tMaxQCard, obj = NONE})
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
                             List.exists (fn vx => List.exists (fn vy => termsValueEqual (vx, vy)) (G.objectsOf (g, y, kp)))
                               (G.objectsOf (g, x, kp))) ks then
                          emit {s = x, p = tSameAs, obj = y}
                        else ()) insts) insts
                  end
              | _ => ()) (G.match g {s = NONE, p = SOME tHasKey, obj = NONE})
          in () end
    in (!newG, List.rev (!incRev)) end

  fun dedupStrings (xs : string list) : string list =
    let
      fun lp ([], _, acc) = List.rev acc
        | lp (x :: rest, seen, acc) =
            if StringSet.member (seen, x) then lp (rest, seen, acc)
            else lp (rest, StringSet.add (seen, x), x :: acc)
    in lp (xs, StringSet.empty, []) end

  fun materialize ({regime, limits} : config) (g0 : G.graph) : result =
    let
      val maxIter = #maxReasonIterations limits
      val maxInf = #maxInferredTriples limits
      val workBudget = Int.max (#maxSparqlSteps limits, maxInf)
      val initSize = G.size g0
      val litIncs =
        if regime = DEntailment orelse regime = Owl2Rl then checkIllTypedLiterals g0
        else []

      fun loop (iter, curG, incs) =
        if iter >= maxIter then
          RdfError.fail (RdfError.LimitExceeded, "RDF-RSN-ITER", "reasoner exceeded maxReasonIterations")
        else
          let
            val rem = maxInf - (G.size curG - initSize)
            val (addedG, stepIncs) = stepOnce (regime, curG, rem, workBudget)
            val allIncs = dedupStrings (stepIncs @ incs)
          in
            if G.isEmpty addedG then
              {graph = curG, consistent = null allIncs, inconsistencies = allIncs, iterations = iter + 1}
            else
              let val nextG = G.union (curG, addedG)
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
      else loop (0, g0, dedupStrings litIncs)
    end

  fun isConsistent cfg g = #consistent (materialize cfg g)

  fun termHasBlank (t : T.term) : bool =
    case t of
      T.Blank _ => true
    | T.TripleTerm (s, p, obj) => termHasBlank s orelse termHasBlank p orelse termHasBlank obj
    | _ => false

  (* Subgraph homomorphism check with blank-node existential instantiation & step cap *)
  fun entails (cfg as {regime, limits}) {premise : G.graph, conclusion : G.graph} : bool =
    let
      val mat = materialize cfg premise
      val useValEq = (regime = DEntailment orelse regime = Owl2Rl)
      val maxSteps = Int.max (#maxCanonWork limits, #maxSparqlSteps limits)
      val steps = ref 0
      fun tick () =
        let val s = !steps + 1
        in
          steps := s;
          if s > maxSteps then
            RdfError.fail (RdfError.LimitExceeded, "RDF-RSN-ENTAIL", "entailment homomorphism search step budget exceeded")
          else ()
        end
    in
      if not (#consistent mat) then true (* Ex falso quodlibet per W3C RDF Semantics *)
      else
        let
          val gP = #graph mat
          fun eqT (a, b) = if useValEq then termsValueEqual (a, b) else T.sameTerm (a, b)
          fun containsTriple (t as {s, p, obj} : T.triple) : bool =
            if G.contains (gP, t) then true
            else if not useValEq then false
            else List.exists (fn {obj = po, ...} => termsValueEqual (obj, po)) (G.match gP {s = SOME s, p = SOME p, obj = NONE})

          val cTriples = G.triples conclusion
          val (groundTs, bnodeTs) =
            List.partition (fn {s, p, obj} => not (termHasBlank s) andalso not (termHasBlank p) andalso not (termHasBlank obj)) cTriples
          val groundOk = List.all containsTriple groundTs
          fun subst (env : (string * T.term) list) (t : T.term) : T.term option =
            case t of
              T.Blank id => (case List.find (fn (k, _) => k = id) env of SOME (_, v) => SOME v | NONE => NONE)
            | T.TripleTerm (s, p, obj) =>
                (case (subst env s, subst env p, subst env obj) of
                   (SOME sv, SOME pv, SOME ov) => SOME (T.TripleTerm (sv, pv, ov))
                 | _ => NONE)
            | x => if useValEq andalso T.isLiteral x then NONE else SOME x
          fun tryBind (pat, v, e) =
            case pat of
              T.Blank id =>
                (case List.find (fn (k, _) => k = id) e of
                   SOME (_, bound) => if eqT (bound, v) then SOME e else NONE
                 | NONE => SOME ((id, v) :: e))
            | T.TripleTerm (ps, pp, po) =>
                (case v of
                   T.TripleTerm (vs, vp, vo) =>
                     (case tryBind (ps, vs, e) of
                        NONE => NONE
                      | SOME e1 => (case tryBind (pp, vp, e1) of NONE => NONE | SOME e2 => tryBind (po, vo, e2)))
                 | _ => NONE)
            | _ => if eqT (pat, v) then SOME e else NONE
          fun matchList (_, []) = true
            | matchList (env, {s, p, obj} :: rest) =
                let
                  val () = tick ()
                  val cands = G.match gP {s = subst env s, p = subst env p, obj = subst env obj}
                in
                  List.exists (fn cand =>
                    (tick ();
                     case tryBind (s, #s cand, env) of
                       NONE => false
                     | SOME e1 =>
                         (case tryBind (p, #p cand, e1) of
                            NONE => false
                          | SOME e2 =>
                              (case tryBind (obj, #obj cand, e2) of
                                 NONE => false
                               | SOME e3 => matchList (e3, rest))))) cands
                end
        in
          groundOk andalso matchList ([], bnodeTs)
        end
    end
end
