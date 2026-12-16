(* W3C RDF Dataset Canonicalization 1.0 (RDFC-1.0 / URDNA2015, W3C REC 2024)
   and exact graph/dataset isomorphism (docs/plans/lib/rdf.md, M3).

   Implements: RDF_CANON *)
structure RdfCanon :> RDF_CANON =
struct
  structure T = RdfTerm
  structure G = RdfGraph

  datatype hash_alg = Sha256 | Sha384

  type config = {
    hashAlg : hash_alg,
    limits : RdfLimits.limits
  }

  type result = {
    nquads : string,
    mapping : (string * string) list,
    dataset : G.dataset
  }

  val defaultConfig : config = {
    hashAlg = Sha256,
    limits = RdfLimits.defaults
  }

  structure StrMap = OrdMapFn (struct type ord_key = string val compare = String.compare end)

  fun hashHex (alg : hash_alg) (s : string) : string =
    case alg of
      Sha256 => Hex.fromBytes (Sha256.digest s)
    | Sha384 => Hex.fromBytes (Sha384.digest s)

  fun hexDigit n = String.sub ("0123456789ABCDEF", n)

  fun u4Escape (cp : int) : string =
    let
      val d3 = (cp div 4096) mod 16
      val d2 = (cp div 256) mod 16
      val d1 = (cp div 16) mod 16
      val d0 = cp mod 16
    in
      String.implode [#"\\", #"u", hexDigit d3, hexDigit d2, hexDigit d1, hexDigit d0]
    end

  (* Canonical N-Quads string escaping per W3C RDF 1.1 N-Quads / RDFC-1.0 *)
  fun escapeString (s : string) : string =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val c = String.sub (s, i)
            val b = Char.ord c
          in
            if b = 0x08 then lp (i + 1, "\\b" :: acc)
            else if b = 0x09 then lp (i + 1, "\\t" :: acc)
            else if b = 0x0A then lp (i + 1, "\\n" :: acc)
            else if b = 0x0C then lp (i + 1, "\\f" :: acc)
            else if b = 0x0D then lp (i + 1, "\\r" :: acc)
            else if b = 0x22 then lp (i + 1, "\\\"" :: acc)
            else if b = 0x5C then lp (i + 1, "\\\\" :: acc)
            else if b < 0x20 orelse b = 0x7F then lp (i + 1, u4Escape b :: acc)
            else lp (i + 1, String.str c :: acc)
          end
    in lp (0, []) end

  fun escapeIri (s : string) : string =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val c = String.sub (s, i)
            val b = Char.ord c
          in
            if b <= 0x20 orelse c = #"<" orelse c = #">" orelse c = #"\""
               orelse c = #"{" orelse c = #"}" orelse c = #"|" orelse c = #"^"
               orelse c = #"`" orelse c = #"\\" then
              lp (i + 1, u4Escape b :: acc)
            else lp (i + 1, String.str c :: acc)
          end
    in lp (0, []) end

  fun formatCanonicalTerm (t : T.term) : string =
    case t of
      T.Iri u => "<" ^ escapeIri u ^ ">"
    | T.Blank id => "_:" ^ id
    | T.Literal {lex, datatypeIri, lang, dir} =>
        let
          val q = "\"" ^ escapeString lex ^ "\""
        in
          case (lang, dir) of
            (SOME tg, SOME d) => q ^ "@" ^ Bcp47.toLower tg ^ "--" ^ T.directionToString d
          | (SOME tg, NONE) => q ^ "@" ^ Bcp47.toLower tg
          | _ =>
              if datatypeIri = RdfVocab.xsdString then q
              else q ^ "^^<" ^ escapeIri datatypeIri ^ ">"
        end
    | T.TripleTerm (s, p, obj) =>
        "<<( " ^ formatCanonicalTerm s ^ " " ^ formatCanonicalTerm p ^ " " ^ formatCanonicalTerm obj ^ " )>>"

  fun formatCanonicalQuad ({s, p, obj, g} : T.quad) : string =
    let
      val base = formatCanonicalTerm s ^ " " ^ formatCanonicalTerm p ^ " " ^ formatCanonicalTerm obj
    in
      case g of
        T.DefaultGraph => base ^ " .\n"
      | T.NamedGraph gt => base ^ " " ^ formatCanonicalTerm gt ^ " .\n"
    end

  (* Collect all blank node IDs inside a term (including RDF 1.2 triple terms) *)
  fun blanksInTerm (t : T.term, acc : string list) : string list =
    case t of
      T.Blank id => id :: acc
    | T.TripleTerm (s, p, obj) => blanksInTerm (obj, blanksInTerm (p, blanksInTerm (s, acc)))
    | _ => acc

  fun blanksInQuad ({s, p, obj, g} : T.quad) : string list =
    let
      val a0 = blanksInTerm (obj, blanksInTerm (p, blanksInTerm (s, [])))
      val a1 = case g of T.DefaultGraph => a0 | T.NamedGraph gt => blanksInTerm (gt, a0)
      fun dedup ([], out) = List.rev out
        | dedup (x :: xs, out) = if List.exists (fn y => y = x) out then dedup (xs, out) else dedup (xs, x :: out)
    in dedup (a1, []) end

  fun substTerm (f : string -> string) (t : T.term) : T.term =
    case t of
      T.Blank id => T.Blank (f id)
    | T.TripleTerm (s, p, obj) => T.TripleTerm (substTerm f s, substTerm f p, substTerm f obj)
    | x => x

  fun substQuad (f : string -> string) ({s, p, obj, g} : T.quad) : T.quad = {
    s = substTerm f s,
    p = substTerm f p,
    obj = substTerm f obj,
    g = case g of T.DefaultGraph => T.DefaultGraph | T.NamedGraph gt => T.NamedGraph (substTerm f gt)
  }

  (* Immutable RDFC-1.0 Identifier Issuer *)
  type issuer = {
    prefix : string,
    counter : int,
    issued : string StrMap.map,
    orderRev : string list
  }

  fun newIssuer pfx : issuer = {prefix = pfx, counter = 0, issued = StrMap.empty, orderRev = []}

  fun issuerFind (iss : issuer, id : string) : string option = StrMap.find (#issued iss, id)

  fun issueId (iss : issuer, id : string) : string * issuer =
    case StrMap.find (#issued iss, id) of
      SOME cid => (cid, iss)
    | NONE =>
        let
          val cid = #prefix iss ^ Int.toString (#counter iss)
          val iss' : issuer = {
            prefix = #prefix iss,
            counter = #counter iss + 1,
            issued = StrMap.insert (#issued iss, id, cid),
            orderRev = id :: #orderRev iss
          }
        in (cid, iss') end

  fun issuerOrder (iss : issuer) : string list = List.rev (#orderRev iss)

  (* UTF-8 code-point order matches unsigned byte order for valid UTF-8! *)
  fun cmpCodePoint (a : string, b : string) : order = String.compare (a, b)

  fun dedupSorted [] = []
    | dedupSorted [x] = [x]
    | dedupSorted (x :: (rest as y :: _)) = if x = y then dedupSorted rest else x :: dedupSorted rest

  (* Generate all permutations of a list, budgeted by work counter *)
  fun permutations (tick : unit -> unit) (xs : 'a list) : 'a list list =
    case xs of
      [] => [[]]
    | [x] => [[x]]
    | _ =>
        let
          fun pick ([], _) = []
            | pick (y :: ys, prev) =
                let
                  val () = tick ()
                  val rest = List.revAppend (prev, ys)
                  val subs = permutations tick rest
                in List.map (fn p => y :: p) subs @ pick (ys, y :: prev) end
        in pick (xs, []) end

  fun canonicalizeDataset ({hashAlg, limits} : config) (ds : G.dataset) : result =
    let
      val allQuads = G.quads ds
      val work = ref 0
      val maxWork = #maxCanonWork limits
      fun tick () =
        let val w = !work + 1
        in
          work := w;
          if w > maxWork then
            RdfError.fail (RdfError.LimitExceeded, "RDF-CANON-LIMIT",
              "RDFC-1.0 canonicalization work budget (" ^ Int.toString maxWork ^ ") exceeded")
          else ()
        end

      val H = hashHex hashAlg

      (* Step 4.4.2: Map each blank node to all quads referencing it *)
      val bToQ : T.quad list StrMap.map =
        List.foldl (fn (q, m) =>
          List.foldl (fn (bid, acc) =>
            let val cur = Option.getOpt (StrMap.find (acc, bid), [])
            in StrMap.insert (acc, bid, q :: cur) end) m (blanksInQuad q)) StrMap.empty allQuads

      val allBlankIds = StrMap.listKeys bToQ
      val () =
        if length allBlankIds > #maxBlankNodes limits then
          RdfError.fail (RdfError.LimitExceeded, "RDF-CANON-BNODES", "blank node limit exceeded")
        else ()

      (* Step 4.6: Hash First-Degree Quads *)
      fun hashFirstDegree (refId : string) : string =
        let
          val () = tick ()
          val qs = Option.getOpt (StrMap.find (bToQ, refId), [])
          val nqs = List.map (fn q =>
            formatCanonicalQuad (substQuad (fn id => if id = refId then "a" else "z") q)) qs
          val sorted = ListSort.sort cmpCodePoint nqs
        in H (String.concat sorted) end

      val firstHashes : string StrMap.map =
        List.foldl (fn (bid, m) => StrMap.insert (m, bid, hashFirstDegree bid)) StrMap.empty allBlankIds

      (* Group blank nodes by first-degree hash *)
      val hashGroups : string list StrMap.map =
        StrMap.foldli (fn (bid, h, m) =>
          let val cur = Option.getOpt (StrMap.find (m, h), [])
          in StrMap.insert (m, h, bid :: cur) end) StrMap.empty firstHashes

      (* Step 4.4.4: Issue canonical IDs for unique first-degree hashes in sorted hash order *)
      val (canonIss0, nonUniqueGroupsRev) =
        StrMap.foldli (fn (_, bids, (iss, nonU)) =>
          case bids of
            [single] => (#2 (issueId (iss, single)), nonU)
          | many => (iss, ListSort.sort cmpCodePoint many :: nonU)) (newIssuer "c14n", []) hashGroups

      val nonUniqueGroups = List.rev nonUniqueGroupsRev

      (* Step 4.7: Hash Related Blank Node *)
      fun hashRelated (canonIss : issuer, tempIss : issuer, related : string, q : T.quad, pos : string) : string =
        let
          val () = tick ()
          val idStr =
            case issuerFind (canonIss, related) of
              SOME c => "_:" ^ c
            | NONE =>
                (case issuerFind (tempIss, related) of
                   SOME c => "_:" ^ c
                 | NONE => Option.getOpt (StrMap.find (firstHashes, related), ""))
          val inp =
            if pos = "g" then pos ^ idStr
            else pos ^ formatCanonicalTerm (#p q) ^ idStr
        in H inp end

      (* Step 4.8: Hash N-Degree Quads *)
      fun hashNDegree (canonIss : issuer, ident : string, iss0 : issuer) : string * issuer =
        let
          val () = tick ()
          val qs = Option.getOpt (StrMap.find (bToQ, ident), [])
          (* Build map from related-hash -> related blank node list *)
          fun addRel (pos : string, t : T.term, q : T.quad, m : string list StrMap.map) =
            let
              val bids = blanksInTerm (t, [])
            in
              List.foldl (fn (b, acc) =>
                if b = ident then acc
                else
                  let
                    val rh = hashRelated (canonIss, iss0, b, q, pos)
                    val cur = Option.getOpt (StrMap.find (acc, rh), [])
                  in
                    if List.exists (fn x => x = b) cur then acc
                    else StrMap.insert (acc, rh, b :: cur)
                  end) m bids
            end
          val hashToRelated =
            List.foldl (fn (q, m) =>
              let
                val m1 = addRel ("s", #s q, q, m)
                val m2 = addRel ("o", #obj q, q, m1)
                val m3 = case #g q of T.DefaultGraph => m2 | T.NamedGraph gt => addRel ("g", gt, q, m2)
              in m3 end) StrMap.empty qs

          val sortedRelGroups = StrMap.listItemsi hashToRelated

          fun processGroups ([], issCur, dataAcc) =
                (H (String.concat (List.rev dataAcc)), issCur)
            | processGroups ((rh, relList) :: restGroups, issCur, dataAcc) =
                let
                  val data1 = rh :: dataAcc
                  val perms = permutations tick (ListSort.sort cmpCodePoint relList)
                  fun evalPerm (perm : string list, bestOpt : (string * issuer) option) =
                    let
                      val issCopy = ref issCur
                      val pathAcc = ref ([] : string list)
                      val recursionList = ref ([] : string list)
                      val pruned = ref false

                      val () = List.app (fn related =>
                        if !pruned then ()
                        else
                          let
                            val label =
                              case issuerFind (canonIss, related) of
                                SOME cid => "_:" ^ cid
                              | NONE =>
                                  (case issuerFind (!issCopy, related) of
                                     SOME cid => "_:" ^ cid
                                   | NONE =>
                                       let val (cid, nextIss) = issueId (!issCopy, related)
                                       in
                                         issCopy := nextIss;
                                         recursionList := related :: !recursionList;
                                         "_:" ^ cid
                                       end)
                            val () = pathAcc := label :: !pathAcc
                            val curPath = String.concat (List.rev (!pathAcc))
                          in
                            case bestOpt of
                              SOME (bestP, _) =>
                                if String.size bestP > 0 andalso cmpCodePoint (curPath, bestP) = GREATER then
                                  pruned := true
                                else ()
                            | NONE => ()
                          end) perm

                      val () = List.app (fn related =>
                        if !pruned then ()
                        else
                          let
                            val (subH, subIss) = hashNDegree (canonIss, related, !issCopy)
                            val (cid, nextIss) = issueId (subIss, related)
                            val () = issCopy := nextIss
                            val () = pathAcc := ("_:" ^ cid ^ "<" ^ subH ^ ">") :: !pathAcc
                            val curPath = String.concat (List.rev (!pathAcc))
                          in
                            case bestOpt of
                              SOME (bestP, _) =>
                                if String.size bestP > 0 andalso cmpCodePoint (curPath, bestP) = GREATER then
                                  pruned := true
                                else ()
                            | NONE => ()
                          end) (List.rev (!recursionList))
                    in
                      if !pruned then bestOpt
                      else
                        let val fullPath = String.concat (List.rev (!pathAcc))
                        in
                          case bestOpt of
                            NONE => SOME (fullPath, !issCopy)
                          | SOME (bestP, _) =>
                              if cmpCodePoint (fullPath, bestP) = LESS then SOME (fullPath, !issCopy)
                              else bestOpt
                        end
                    end

                  val chosen = List.foldl evalPerm NONE perms
                in
                  case chosen of
                    NONE => processGroups (restGroups, issCur, data1)
                  | SOME (chosenPath, chosenIss) =>
                      processGroups (restGroups, chosenIss, chosenPath :: data1)
                end
        in
          processGroups (sortedRelGroups, iss0, [])
        end

      (* Step 4.4.5: Resolve each non-unique group via hashNDegree *)
      val finalIss =
        List.foldl (fn (group, issCur) =>
          let
            val results =
              List.map (fn bid =>
                let val (h, pathIss) = hashNDegree (issCur, bid, newIssuer "b")
                in (h, bid, pathIss) end) group
            val sorted = ListSort.sort (fn ((h1, b1, _), (h2, b2, _)) =>
              case cmpCodePoint (h1, h2) of EQUAL => cmpCodePoint (b1, b2) | ord => ord) results
          in
            List.foldl (fn ((_, _, pathIss), issAcc) =>
              List.foldl (fn (b, acc) => #2 (issueId (acc, b))) issAcc (issuerOrder pathIss))
              issCur sorted
          end) canonIss0 nonUniqueGroups

      (* Step 4.4.6: Replace blank nodes and emit sorted canonical N-Quads *)
      fun lookupFinal id = Option.getOpt (issuerFind (finalIss, id), id)
      val canonQuads = List.map (substQuad lookupFinal) allQuads
      val canonLines = dedupSorted (ListSort.sort cmpCodePoint (List.map formatCanonicalQuad canonQuads))
      val canonDs = G.fromQuads canonQuads
      val mapping = StrMap.listItemsi (#issued finalIss)
    in
      {nquads = String.concat canonLines, mapping = mapping, dataset = canonDs}
    end

  fun canonicalNQuads ds = #nquads (canonicalizeDataset defaultConfig ds)

  fun canonicalGraph cfg g = canonicalizeDataset cfg (G.fromGraph g)

  fun datasetHash (cfg as {hashAlg, ...}) ds =
    hashHex hashAlg (#nquads (canonicalizeDataset cfg ds))

  fun datasetIsomorphic (d1 : G.dataset, d2 : G.dataset) : bool =
    if G.quadCount d1 <> G.quadCount d2 then false
    else if length (G.namedGraphNames d1) <> length (G.namedGraphNames d2) then false
    else canonicalNQuads d1 = canonicalNQuads d2

  fun graphIsomorphic (g1 : G.graph, g2 : G.graph) : bool =
    if G.size g1 <> G.size g2 then false
    else if length (G.blankNodes g1) <> length (G.blankNodes g2) then false
    else datasetIsomorphic (G.fromGraph g1, G.fromGraph g2)
end
