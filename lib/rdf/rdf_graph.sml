(* Indexed immutable RDF Graphs (SPO/POS/OSP) and RDF Datasets
   (docs/plans/lib/rdf.md, M2).

   Implements: RDF_GRAPH *)
structure RdfGraph :> RDF_GRAPH =
struct
  structure T = RdfTerm

  structure TermKey =
  struct
    type ord_key = T.term
    val compare = T.compareTerm
  end

  structure TripleKey =
  struct
    type ord_key = T.triple
    val compare = T.compareTriple
  end

  structure TermMap = OrdMapFn (TermKey)
  structure TermSet = OrdSetFn (TermKey)
  structure TripleSet = OrdSetFn (TripleKey)
  structure StrSet = StringSet

  (* SPO, POS, and OSP nested indexes give O(log N + K) pattern lookups *)
  type graph = {
    all : TripleSet.set,
    spo : TripleSet.set TermMap.map,
    pos : TripleSet.set TermMap.map,
    osp : TripleSet.set TermMap.map
  }

  type dataset = {
    def : graph,
    named : graph TermMap.map
  }

  type quad_sink = T.quad -> unit

  val empty : graph = {
    all = TripleSet.empty,
    spo = TermMap.empty,
    pos = TermMap.empty,
    osp = TermMap.empty
  }

  fun idxInsert (k : T.term, t : T.triple, m : TripleSet.set TermMap.map) : TripleSet.set TermMap.map =
    let val cur = Option.getOpt (TermMap.find (m, k), TripleSet.empty)
    in TermMap.insert (m, k, TripleSet.add (cur, t)) end

  fun idxRemove (k : T.term, t : T.triple, m : TripleSet.set TermMap.map) : TripleSet.set TermMap.map =
    case TermMap.find (m, k) of
      NONE => m
    | SOME cur =>
        let val cur' = TripleSet.remove (cur, t) handle _ => cur
        in if TripleSet.isEmpty cur' then TermMap.remove (m, k) else TermMap.insert (m, k, cur') end

  fun add (t : T.triple, g : graph) : graph =
    if TripleSet.member (#all g, t) then g
    else {
      all = TripleSet.add (#all g, t),
      spo = idxInsert (#s t, t, #spo g),
      pos = idxInsert (#p t, t, #pos g),
      osp = idxInsert (#obj t, t, #osp g)
    }

  fun addAll (ts : T.triple list, g : graph) : graph =
    List.foldl add g ts

  fun fromTriples ts = addAll (ts, empty)

  fun remove (t : T.triple, g : graph) : graph =
    if not (TripleSet.member (#all g, t)) then g
    else {
      all = TripleSet.remove (#all g, t),
      spo = idxRemove (#s t, t, #spo g),
      pos = idxRemove (#p t, t, #pos g),
      osp = idxRemove (#obj t, t, #osp g)
    }

  fun contains (g : graph, t : T.triple) = TripleSet.member (#all g, t)
  fun size (g : graph) = TripleSet.size (#all g)
  fun isEmpty (g : graph) = TripleSet.isEmpty (#all g)
  fun triples (g : graph) = TripleSet.toList (#all g)

  fun match (g : graph) {s : T.term option, p : T.term option, obj : T.term option} : T.triple list =
    case (s, p, obj) of
      (SOME sv, SOME pv, SOME ov) =>
        let val t = {s = sv, p = pv, obj = ov}
        in if contains (g, t) then [t] else [] end
    | (NONE, NONE, NONE) => triples g
    | _ =>
        let
          (* Choose smallest candidate bucket across available S/P/O indexes *)
          val candS = Option.map (fn sv => Option.getOpt (TermMap.find (#spo g, sv), TripleSet.empty)) s
          val candP = Option.map (fn pv => Option.getOpt (TermMap.find (#pos g, pv), TripleSet.empty)) p
          val candO = Option.map (fn ov => Option.getOpt (TermMap.find (#osp g, ov), TripleSet.empty)) obj
          val buckets = List.mapPartial (fn x => x) [candS, candP, candO]
          val best =
            case buckets of
              [] => #all g
            | b :: bs => List.foldl (fn (x, m) => if TripleSet.size x < TripleSet.size m then x else m) b bs
          fun ok (t : T.triple) =
            (case s of NONE => true | SOME sv => T.sameTerm (#s t, sv))
            andalso (case p of NONE => true | SOME pv => T.sameTerm (#p t, pv))
            andalso (case obj of NONE => true | SOME ov => T.sameTerm (#obj t, ov))
        in
          List.filter ok (TripleSet.toList best)
        end

  fun subjects (g : graph) = TermMap.keys (#spo g)
  fun predicates (g : graph) = TermMap.keys (#pos g)
  fun objects (g : graph) = TermMap.keys (#osp g)

  fun objectsOf (g : graph, s : T.term, p : T.term) : T.term list =
    List.map #obj (match g {s = SOME s, p = SOME p, obj = NONE})

  fun objectOf (g : graph, s : T.term, p : T.term) : T.term option =
    case objectsOf (g, s, p) of
      x :: _ => SOME x
    | [] => NONE

  fun collectBlanksInTerm (t : T.term, acc : StrSet.set) : StrSet.set =
    case t of
      T.Blank id => StrSet.add (acc, id)
    | T.TripleTerm (s, p, obj) => collectBlanksInTerm (obj, collectBlanksInTerm (p, collectBlanksInTerm (s, acc)))
    | _ => acc

  fun blankNodeSet (g : graph) : StrSet.set =
    TripleSet.foldl (fn ({s, p, obj}, acc) =>
      collectBlanksInTerm (obj, collectBlanksInTerm (p, collectBlanksInTerm (s, acc)))) StrSet.empty (#all g)

  fun blankNodes (g : graph) : string list = StrSet.toList (blankNodeSet g)

  fun union (g1 : graph, g2 : graph) : graph =
    if size g1 < size g2 then addAll (triples g1, g2)
    else addAll (triples g2, g1)

  fun inter (g1 : graph, g2 : graph) : graph =
    fromTriples (List.filter (fn t => contains (g2, t)) (triples g1))

  fun diff (g1 : graph, g2 : graph) : graph =
    fromTriples (List.filter (fn t => not (contains (g2, t))) (triples g1))

  fun renameBlanksInTerm (ren : string -> string) (t : T.term) : T.term =
    case t of
      T.Blank id => T.Blank (ren id)
    | T.TripleTerm (s, p, obj) => T.TripleTerm (renameBlanksInTerm ren s, renameBlanksInTerm ren p, renameBlanksInTerm ren obj)
    | x => x

  fun makeDisjointRenamer (used : StrSet.set, incoming : StrSet.set) : string -> string =
    let
      val ctr = ref 0
      val assigned = ref (StrSet.union (used, incoming))
      val mapRef = ref (StringMap.empty : string StringMap.map)
      fun fresh base =
        let
          val cand = base ^ "_m" ^ Int.toString (!ctr)
          val () = ctr := !ctr + 1
        in
          if StrSet.member (!assigned, cand) then fresh base
          else (assigned := StrSet.add (!assigned, cand); cand)
        end
      val () = StrSet.app (fn id =>
        if StrSet.member (used, id) then mapRef := StringMap.insert (!mapRef, id, fresh id) else ()) incoming
      val renMap = !mapRef
    in
      fn id => Option.getOpt (StringMap.find (renMap, id), id)
    end

  fun merge (g1 : graph, g2 : graph) : graph =
    let
      val b1 = blankNodeSet g1
      val b2 = blankNodeSet g2
      val ren = makeDisjointRenamer (b1, b2)
      val ts2 = List.map (fn {s, p, obj} => {s = renameBlanksInTerm ren s, p = renameBlanksInTerm ren p, obj = renameBlanksInTerm ren obj}) (triples g2)
    in addAll (ts2, g1) end

  fun skolemize cfg (g : graph) : graph =
    let val f = T.skolemizeTerm cfg
    in fromTriples (List.map (fn {s, p, obj} => {s = f s, p = f p, obj = f obj}) (triples g)) end

  fun deskolemize cfg (g : graph) : graph =
    let val f = T.deskolemizeTerm cfg
    in fromTriples (List.map (fn {s, p, obj} => {s = f s, p = f p, obj = f obj}) (triples g)) end

  (* ---- RDF Collections & Containers ---- *)

  fun readList (g : graph, head : T.term) : T.term list option =
    let
      val nilTerm = T.Iri RdfVocab.rdfNil
      val firstPred = T.Iri RdfVocab.rdfFirst
      val restPred = T.Iri RdfVocab.rdfRest
      fun walk (cur, visited, acc) =
        if T.sameTerm (cur, nilTerm) then SOME (List.rev acc)
        else if TermSet.member (visited, cur) then NONE
        else
          case (objectsOf (g, cur, firstPred), objectsOf (g, cur, restPred)) of
            ([hdItem], [nextNode]) => walk (nextNode, TermSet.add (visited, cur), hdItem :: acc)
          | _ => NONE
    in walk (head, TermSet.empty, []) end

  fun buildList {freshBlank : unit -> string} (items : T.term list) : T.term * T.triple list =
    let
      val firstP = T.Iri RdfVocab.rdfFirst
      val restP = T.Iri RdfVocab.rdfRest
      fun lp ([], head, acc) = (head, acc)
        | lp (x :: xs, head, acc) =
            let
              val node = T.Blank (freshBlank ())
              val t1 = {s = node, p = firstP, obj = x}
              val t2 = {s = node, p = restP, obj = head}
            in lp (xs, node, t1 :: t2 :: acc) end
    in lp (List.rev items, T.Iri RdfVocab.rdfNil, []) end

  fun readContainer (g : graph, node : T.term) : T.term list =
    let
      val pfx = RdfVocab.nsRdf ^ "_"
      val pn = String.size pfx
      val pairs =
        List.mapPartial (fn {p, obj, ...} =>
          case p of
            T.Iri u =>
              if String.isPrefix pfx u then
                let val rest = String.extract (u, pn, NONE)
                in
                  if String.size rest > 0
                     andalso String.sub (rest, 0) <> #"0"
                     andalso CharVector.all Ascii.isDigit rest then
                    (case IntInf.fromString rest of
                       SOME k => if IntInf.>= (k, IntInf.fromInt 1) then SOME (k, obj) else NONE
                     | NONE => NONE)
                  else NONE
                end
              else NONE
          | _ => NONE) (match g {s = SOME node, p = NONE, obj = NONE})
      val sorted = ListSort.sort (fn ((a, _), (b, _)) => IntInf.compare (a, b)) pairs
    in List.map #2 sorted end

  (* ---- Datasets ---- *)

  val emptyDataset : dataset = {def = empty, named = TermMap.empty}

  fun fromGraph g : dataset = {def = g, named = TermMap.empty}

  fun defaultGraph (ds : dataset) = #def ds
  fun namedGraph (ds : dataset, nm : T.term) = TermMap.find (#named ds, nm)
  fun namedGraphNames (ds : dataset) = TermMap.keys (#named ds)

  fun withDefaultGraph (g, ds : dataset) : dataset = {def = g, named = #named ds}

  fun withNamedGraph (nm, g, ds : dataset) : dataset =
    {def = #def ds, named = TermMap.insert (#named ds, nm, g)}

  fun removeNamedGraph (nm, ds : dataset) : dataset =
    {def = #def ds, named = TermMap.remove (#named ds, nm)}

  fun addQuad ({s, p, obj, g} : T.quad, ds : dataset) : dataset =
    let val t = {s = s, p = p, obj = obj}
    in
      case g of
        T.DefaultGraph => {def = add (t, #def ds), named = #named ds}
      | T.NamedGraph nm =>
          let val cur = Option.getOpt (TermMap.find (#named ds, nm), empty)
          in {def = #def ds, named = TermMap.insert (#named ds, nm, add (t, cur))} end
    end

  fun addQuads (qs, ds) = List.foldl addQuad ds qs
  fun fromQuads qs = addQuads (qs, emptyDataset)

  fun removeQuad ({s, p, obj, g} : T.quad, ds : dataset) : dataset =
    let val t = {s = s, p = p, obj = obj}
    in
      case g of
        T.DefaultGraph => {def = remove (t, #def ds), named = #named ds}
      | T.NamedGraph nm =>
          (case TermMap.find (#named ds, nm) of
             NONE => ds
           | SOME cur =>
               let val cur' = remove (t, cur)
               in
                 if isEmpty cur' then {def = #def ds, named = TermMap.remove (#named ds, nm)}
                 else {def = #def ds, named = TermMap.insert (#named ds, nm, cur')}
               end)
    end

  fun containsQuad (ds : dataset, {s, p, obj, g} : T.quad) : bool =
    let val t = {s = s, p = p, obj = obj}
    in
      case g of
        T.DefaultGraph => contains (#def ds, t)
      | T.NamedGraph nm =>
          (case TermMap.find (#named ds, nm) of
             NONE => false
           | SOME gr => contains (gr, t))
    end

  fun quadCount (ds : dataset) : int =
    TermMap.foldl (fn (gr, n) => n + size gr) (size (#def ds)) (#named ds)

  fun quads (ds : dataset) : T.quad list =
    let
      val defQs = List.map (fn {s, p, obj} => {s = s, p = p, obj = obj, g = T.DefaultGraph}) (triples (#def ds))
      val namedQs = List.concat (List.map (fn (nm, gr) =>
        List.map (fn {s, p, obj} => {s = s, p = p, obj = obj, g = T.NamedGraph nm}) (triples gr)) (TermMap.toList (#named ds)))
    in defQs @ namedQs end

  fun matchQuads (ds : dataset) {s, p, obj, g} : T.quad list =
    case g of
      SOME T.DefaultGraph =>
        List.map (fn {s, p, obj} => {s = s, p = p, obj = obj, g = T.DefaultGraph}) (match (#def ds) {s = s, p = p, obj = obj})
    | SOME (T.NamedGraph nm) =>
        (case TermMap.find (#named ds, nm) of
           NONE => []
         | SOME gr => List.map (fn {s, p, obj} => {s = s, p = p, obj = obj, g = T.NamedGraph nm}) (match gr {s = s, p = p, obj = obj}))
    | NONE =>
        let
          val defQs = List.map (fn {s, p, obj} => {s = s, p = p, obj = obj, g = T.DefaultGraph}) (match (#def ds) {s = s, p = p, obj = obj})
          val namedQs = List.concat (List.map (fn (nm, gr) =>
            List.map (fn {s, p, obj} => {s = s, p = p, obj = obj, g = T.NamedGraph nm}) (match gr {s = s, p = p, obj = obj})) (TermMap.toList (#named ds)))
        in defQs @ namedQs end

  fun unionGraph (ds : dataset) : graph =
    TermMap.foldl (fn (gr, acc) => union (acc, gr)) (#def ds) (#named ds)

  fun datasetBlankNodeSet (ds : dataset) : StrSet.set =
    let
      val s0 = blankNodeSet (#def ds)
    in
      TermMap.foldli (fn (nm, gr, acc) =>
        StrSet.union (collectBlanksInTerm (nm, acc), blankNodeSet gr)) s0 (#named ds)
    end

  fun mergeDatasets (d1 : dataset, d2 : dataset) : dataset =
    let
      val b1 = datasetBlankNodeSet d1
      val b2 = datasetBlankNodeSet d2
      val ren = makeDisjointRenamer (b1, b2)
      val qs2 = List.map (fn {s, p, obj, g} => {
        s = renameBlanksInTerm ren s,
        p = renameBlanksInTerm ren p,
        obj = renameBlanksInTerm ren obj,
        g = case g of T.DefaultGraph => T.DefaultGraph | T.NamedGraph nm => T.NamedGraph (renameBlanksInTerm ren nm)
      }) (quads d2)
    in addQuads (qs2, d1) end
end
