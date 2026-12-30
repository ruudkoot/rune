(* Compacted canonical de Bruijn sequence assembly graph builder over BioSeq
   and lib/graph: k-mer abundance filtering, maximal non-branching unitig
   compaction, dead-end tip & simple bubble popping, Graph.t export, and
   direct BioGfa.graph and BioFasta.record contig emission. *)

(* Implements: BIO_GRAPH_DEBRUIJN *)
structure BioGraphDebruijn :> BIO_GRAPH_DEBRUIJN =
struct
  (* ---- Types ---- *)

  type build_config = {
    k : int,
    minKmerCount : int,
    pruneTipsLen : int option,
    popBubbles : bool,
    limits : BioLimits.limits
  }

  type unitig = {
    id : int,
    seq : BioSeq.seq,
    meanDepth : real
  }

  type link_rec = {
    fromId : int,
    fromOrient : BioGfa.orient,
    toId : int,
    toOrient : BioGfa.orient
  }

  type dbg = {
    k : int,
    unitigs : unitig vector,
    kmerCounts : int vector,
    links : link_rec list
  }

  (* ---- Ordered Word64 Map & Set for Deterministic K-mer Indexing ---- *)

  structure W64Key =
  struct
    type ord_key = Word64.word
    val compare = Word64.compare
  end

  structure W64Map = OrdMapFn (W64Key)
  structure W64Set = OrdSetFn (W64Key)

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
    | GraphError.GraphError {code, message} =>
        let
          val bioKind =
            case code of
              GraphError.LimitExceeded => BioError.LimitExceeded
            | GraphError.BudgetExceeded => BioError.LimitExceeded
            | GraphError.InvalidArgument => BioError.InvalidArgument
            | _ => BioError.Format
        in
          failBio (bioKind, "GRAPH_" ^ GraphError.codeToString code, message)
        end
    | Overflow => failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in de Bruijn graph")
    | Subscript => failBio (BioError.Format, "SUBSCRIPT", "index out of bounds in de Bruijn graph")
    | Size => failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation size exceeded in de Bruijn graph")
    | _ => raise exn

  (* ---- 2-Bit K-mer Bitwise Helpers ---- *)

  fun kmerMask (k : int) : Word64.word =
    if k >= 32 then 0wxFFFFFFFFFFFFFFFF : Word64.word
    else Word64.- (Word64.<< (0w1 : Word64.word, Word.fromInt (2 * k)), 0w1 : Word64.word)

  fun rcKmer (k : int, w : Word64.word) : Word64.word =
    let
      fun loop (i : int, cur : Word64.word, acc : Word64.word) : Word64.word =
        if i >= k then acc
        else
          let
            val b = Word64.andb (cur, 0w3 : Word64.word)
            val cb = Word64.- (0w3 : Word64.word, b)
          in
            loop (i + 1, Word64.>> (cur, 0w2), Word64.orb (Word64.<< (acc, 0w2), cb))
          end
    in
      loop (0, w, 0w0 : Word64.word)
    end

  fun canonOf (k : int, w : Word64.word) : Word64.word =
    let val rc = rcKmer (k, w) in
      if Word64.< (rc, w) then rc else w
    end

  fun baseChar (b : int) : char =
    case b of
      0 => #"A"
    | 1 => #"C"
    | 2 => #"G"
    | _ => #"T"

  fun decodeKmerPrefix (k : int, w : Word64.word, cb : CharBuf.t) : unit =
    let
      fun go i =
        if i < 0 then ()
        else
          let
            val b = Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt (2 * i)), 0w3 : Word64.word))
          in
            CharBuf.pushChar (cb, baseChar b);
            go (i - 1)
          end
    in
      go (k - 1)
    end

  fun lastBaseChar (w : Word64.word) : char =
    baseChar (Word64.toInt (Word64.andb (w, 0w3 : Word64.word)))

  fun outNeighbors (k : int, maskK : Word64.word, kmap : int W64Map.map,
                    w : Word64.word) : Word64.word list =
    let
      val shifted = Word64.andb (Word64.<< (w, 0w2), maskK)
      fun check (b : int, acc : Word64.word list) =
        if b < 0 then acc
        else
          let
            val cand = Word64.orb (shifted, Word64.fromInt b)
            val c = canonOf (k, cand)
          in
            if W64Map.member (kmap, c) then check (b - 1, cand :: acc)
            else check (b - 1, acc)
          end
    in
      check (3, [])
    end

  fun inNeighbors (k : int, kmap : int W64Map.map, w : Word64.word) : Word64.word list =
    let
      val prefixShift = Word.fromInt (2 * (k - 1))
      val shifted = Word64.>> (w, 0w2)
      fun check (b : int, acc : Word64.word list) =
        if b < 0 then acc
        else
          let
            val cand = Word64.orb (Word64.<< (Word64.fromInt b, prefixShift), shifted)
            val c = canonOf (k, cand)
          in
            if W64Map.member (kmap, c) then check (b - 1, cand :: acc)
            else check (b - 1, acc)
          end
    in
      check (3, [])
    end

  (* ---- Unitig Compaction ---- *)

  type compacted_unitig = {
    seqStr : string,
    kmers : Word64.word list,
    firstDir : Word64.word,
    lastDir : Word64.word,
    totalCount : int,
    meanDepth : real,
    isCircular : bool
  }

  fun compactKmers (k : int, kmap : int W64Map.map) : compacted_unitig list =
    let
      val maskK = kmerMask k
      val visited = ref W64Set.empty

      fun canExtendForward (w : Word64.word) : Word64.word option =
        case outNeighbors (k, maskK, kmap, w) of
          [nxt] =>
            if canonOf (k, nxt) = canonOf (k, w) then NONE
            else
              (case inNeighbors (k, kmap, nxt) of
                 [_] => SOME nxt
               | _ => NONE)
        | _ => NONE

      fun canExtendBackward (w : Word64.word) : Word64.word option =
        case inNeighbors (k, kmap, w) of
          [prv] =>
            if canonOf (k, prv) = canonOf (k, w) then NONE
            else
              (case outNeighbors (k, maskK, kmap, prv) of
                 [_] => SOME prv
               | _ => NONE)
        | _ => NONE

      fun emitUnitig (dirKmers : Word64.word list, isCirc : bool) : compacted_unitig =
        let
          val fwdSeqBuf = CharBuf.new (List.length dirKmers + k)
          val () =
            case dirKmers of
              [] => ()
            | first :: rest =>
                (decodeKmerPrefix (k, first, fwdSeqBuf);
                 List.app (fn w => CharBuf.pushChar (fwdSeqBuf, lastBaseChar w)) rest)
          val fwdStr = CharBuf.toString fwdSeqBuf
          val fwdSeq = BioSeq.fromString BioSeq.Dna fwdStr
          val revStr = BioSeq.toString (BioSeq.reverseComplement fwdSeq)
          val useFwd = (String.compare (fwdStr, revStr) <> GREATER)
          val finalStr = if useFwd then fwdStr else revStr
          val orderedDir =
            if useFwd then dirKmers
            else List.rev (List.map (fn w => rcKmer (k, w)) dirKmers)
          val firstDir = List.hd orderedDir
          val lastDir = List.last orderedDir
          val canonKmers = List.map (fn w => canonOf (k, w)) orderedDir
          val totalCnt = List.foldl (fn (c, acc) =>
            acc + (case W64Map.find (kmap, c) of SOME cnt => cnt | NONE => 0)) 0 canonKmers
          val nKm = List.length canonKmers
          val depth = if nKm = 0 then 0.0 else Real.fromInt totalCnt / Real.fromInt nKm
        in
          List.app (fn c => visited := W64Set.add (!visited, c)) canonKmers;
          {
            seqStr = finalStr,
            kmers = canonKmers,
            firstDir = firstDir,
            lastDir = lastDir,
            totalCount = totalCnt,
            meanDepth = depth,
            isCircular = isCirc
          }
        end

      val unitigsRev = ref ([] : compacted_unitig list)

      fun walkLinear (startW : Word64.word) : unit =
        let
          fun go (cur : Word64.word, seenPath : W64Set.set, acc : Word64.word list)
              : Word64.word list * bool =
            case canExtendForward cur of
              NONE => (List.rev acc, false)
            | SOME nxt =>
                let val cn = canonOf (k, nxt) in
                  if nxt = startW then (List.rev acc, true)
                  else if W64Set.member (seenPath, cn) then (List.rev acc, false)
                  else go (nxt, W64Set.add (seenPath, cn), nxt :: acc)
                end
          val startCanon = canonOf (k, startW)
          val (path, isCirc) = go (startW, W64Set.singleton startCanon, [startW])
        in
          unitigsRev := emitUnitig (path, isCirc) :: !unitigsRev
        end

      (* Pass 1: Non-circular maximal paths starting from any k-mer that cannot extend backward *)
      val allCanonKeys = W64Map.keys kmap
      val () = List.app (fn c =>
        let
          val fwd = c
          val rev = rcKmer (k, c)
        in
          if not (W64Set.member (!visited, c)) andalso
             not (Option.isSome (canExtendBackward fwd)) then
            walkLinear fwd
          else ();
          if not (W64Set.member (!visited, c)) andalso
             not (Option.isSome (canExtendBackward rev)) then
            walkLinear rev
          else ()
        end) allCanonKeys

      (* Pass 2: Isolated simple cycles where every k-mer has inDeg = 1 and outDeg = 1 *)
      val () = List.app (fn c =>
        if W64Set.member (!visited, c) then ()
        else walkLinear c) allCanonKeys
    in
      ListSort.sort (fn (a, b) => String.compare (#seqStr a, #seqStr b)) (!unitigsRev)
    end

  (* ---- Link Graph Construction Over Compacted Unitigs ---- *)

  fun flipOrient (BioGfa.Fwd) = BioGfa.Rev
    | flipOrient (BioGfa.Rev) = BioGfa.Fwd

  fun buildLinks (k : int, kmap : int W64Map.map, utgs : compacted_unitig vector)
      : link_rec list =
    let
      val maskKm1 = kmerMask (k - 1)
      val prefixOf = fn (w : Word64.word) => Word64.>> (w, 0w2)
      val suffixOf = fn (w : Word64.word) => Word64.andb (w, maskKm1)
      val maskK = kmerMask k

      val byPrefix = ref (W64Map.empty : (int * BioGfa.orient * Word64.word) list W64Map.map)
      fun addEntry (firstDir : Word64.word, uid : int, ornt : BioGfa.orient) : unit =
        let
          val p = prefixOf firstDir
          val cur = case W64Map.find (!byPrefix, p) of SOME xs => xs | NONE => []
        in
          byPrefix := W64Map.insert (!byPrefix, p, (uid, ornt, firstDir) :: cur)
        end
      val () = Vector.appi (fn (i, u : compacted_unitig) =>
        (addEntry (#firstDir u, i, BioGfa.Fwd);
         addEntry (rcKmer (k, #lastDir u), i, BioGfa.Rev))) utgs

      val linksRev = ref ([] : link_rec list)
      fun emitLinksFrom (uid : int, ornt : BioGfa.orient, lastDir : Word64.word) : unit =
        let
          val suf = suffixOf lastDir
          val validNexts = outNeighbors (k, maskK, kmap, lastDir)
          fun isValidNext (firstDir : Word64.word) : bool =
            List.exists (fn w => w = firstDir) validNexts
          val cands =
            case W64Map.find (!byPrefix, suf) of
              SOME xs => xs
            | NONE => []
        in
          List.app (fn (vid, vornt, vFirstDir) =>
            if isValidNext vFirstDir then
              linksRev := {
                fromId = uid,
                fromOrient = ornt,
                toId = vid,
                toOrient = vornt
              } :: !linksRev
            else ()) cands
        end
      val () = Vector.appi (fn (i, u : compacted_unitig) =>
        (emitLinksFrom (i, BioGfa.Fwd, #lastDir u);
         emitLinksFrom (i, BioGfa.Rev, rcKmer (k, #firstDir u)))) utgs

      fun orientInt BioGfa.Fwd = 0
        | orientInt BioGfa.Rev = 1

      fun cmpLink (a : link_rec, b : link_rec) : order =
        case Int.compare (#fromId a, #fromId b) of
          EQUAL =>
            (case Int.compare (orientInt (#fromOrient a), orientInt (#fromOrient b)) of
               EQUAL =>
                 (case Int.compare (#toId a, #toId b) of
                    EQUAL => Int.compare (orientInt (#toOrient a), orientInt (#toOrient b))
                  | ord => ord)
             | ord => ord)
        | ord => ord
    in
      ListSort.sort cmpLink (!linksRev)
    end

  (* ---- Graph Cleaning: Tip Pruning & Bubble Popping ---- *)

  fun pruneTipKmers (k : int, maxTipLen : int, kmap : int W64Map.map) : int W64Map.map =
    let
      fun step (curMap : int W64Map.map) : int W64Map.map =
        let
          val utgs = Vector.fromList (compactKmers (k, curMap))
          val n = Vector.length utgs
          val links = buildLinks (k, curMap, utgs)
          val nVerts = 2 * n
          val outDeg = Array.array (nVerts, 0)
          val inDeg = Array.array (nVerts, 0)
          val outAdj = Array.array (nVerts, [] : int list)
          val inAdj = Array.array (nVerts, [] : int list)
          fun vid (id, BioGfa.Fwd) = 2 * id
            | vid (id, BioGfa.Rev) = 2 * id + 1
          val () = List.app (fn l =>
            let
              val u = vid (#fromId l, #fromOrient l)
              val v = vid (#toId l, #toOrient l)
            in
              Array.update (outDeg, u, Array.sub (outDeg, u) + 1);
              Array.update (inDeg, v, Array.sub (inDeg, v) + 1);
              Array.update (outAdj, u, v :: Array.sub (outAdj, u));
              Array.update (inAdj, v, u :: Array.sub (inAdj, v))
            end) links

          val toDrop = ref ([] : (int * real * int * int) list)
          val () = Vector.appi (fn (i, u : compacted_unitig) =>
            let val uLen = String.size (#seqStr u) in
              if uLen < maxTipLen then
                let
                  val vf = 2 * i
                  val vr = 2 * i + 1
                  (* Every 5' incoming dead-end tip on one strand is a 3' outgoing dead-end
                     tip on the reverse-complement strand, so checking both out-directions
                     covers both 3' and 5' tips with accurate out-degree tracking at juncV. *)
                  val isDeadOutF =
                    Array.sub (outDeg, vf) = 0 andalso Array.sub (inDeg, vf) = 1 andalso
                    List.all (fn p => Array.sub (outDeg, p) >= 2) (Array.sub (inAdj, vf))
                  val isDeadOutR =
                    Array.sub (outDeg, vr) = 0 andalso Array.sub (inDeg, vr) = 1 andalso
                    List.all (fn p => Array.sub (outDeg, p) >= 2) (Array.sub (inAdj, vr))
                in
                  if isDeadOutF then
                    toDrop := (uLen, #meanDepth u, i, List.hd (Array.sub (inAdj, vf))) :: !toDrop
                  else if isDeadOutR then
                    toDrop := (uLen, #meanDepth u, i, List.hd (Array.sub (inAdj, vr))) :: !toDrop
                  else ()
                end
              else ()
            end) utgs

          val sortedDrops =
            ListSort.sort (fn ((l1, d1, i1, _), (l2, d2, i2, _)) =>
              case Int.compare (l1, l2) of
                EQUAL =>
                  (case Real.compare (d1, d2) of
                     EQUAL => Int.compare (i1, i2)
                   | ord => ord)
              | ord => ord) (!toDrop)
          val dropped = Array.array (n, false)
          val remainingBranchCount = Array.tabulate (nVerts, fn v => Array.sub (outDeg, v))
          val removedAny = ref false
          val nextMapRef = ref curMap
          val () = List.app (fn (_, _, uid, juncV) =>
            if Array.sub (dropped, uid) orelse Array.sub (dropped, juncV div 2) then ()
            else
              let
                val juncOut = Array.sub (outDeg, juncV)
                val remOut = Array.sub (remainingBranchCount, juncV)
              in
                if juncOut >= 2 andalso remOut >= 2 then
                  (Array.update (dropped, uid, true);
                   Array.update (remainingBranchCount, juncV, remOut - 1);
                   removedAny := true;
                   List.app (fn km =>
                     nextMapRef := W64Map.remove (!nextMapRef, km)) (#kmers (Vector.sub (utgs, uid))))
                else ()
              end) sortedDrops
        in
          if !removedAny then step (!nextMapRef) else curMap
        end
    in
      step kmap
    end

  fun popBubbleKmers (k : int, kmap : int W64Map.map) : int W64Map.map =
    let
      fun step (curMap : int W64Map.map) : int W64Map.map =
        let
          val utgs = Vector.fromList (compactKmers (k, curMap))
          val n = Vector.length utgs
          val links = buildLinks (k, curMap, utgs)
          val nVerts = 2 * n
          val outAdj = Array.array (nVerts, [] : int list)
          val inAdj = Array.array (nVerts, [] : int list)
          fun vid (id, BioGfa.Fwd) = 2 * id
            | vid (id, BioGfa.Rev) = 2 * id + 1
          val () = List.app (fn l =>
            let
              val u = vid (#fromId l, #fromOrient l)
              val v = vid (#toId l, #toOrient l)
            in
              Array.update (outAdj, u, v :: Array.sub (outAdj, u));
              Array.update (inAdj, v, u :: Array.sub (inAdj, v))
            end) links

          val maxLenDiff = Int.max (2, k div 2)
          val dropSet = ref IntSet.empty

          fun checkSource (sV : int) : unit =
            let val outs = Array.sub (outAdj, sV) in
              if List.length outs < 2 then ()
              else
                let
                  (* Group simple 1-hop interior vertices b (inDeg=1, outDeg=1) by their unique sink t *)
                  val branches =
                    List.mapPartial (fn bV =>
                      let
                        val bSeg = bV div 2
                        val bIns = Array.sub (inAdj, bV)
                        val bOuts = Array.sub (outAdj, bV)
                      in
                        if bSeg = sV div 2 then NONE
                        else
                          case (bIns, bOuts) of
                            ([_], [tV]) =>
                              if tV div 2 = bSeg orelse tV div 2 = sV div 2 then NONE
                              else SOME (tV, bSeg)
                          | _ => NONE
                      end) outs
                  fun groupBySink ([], acc) = acc
                    | groupBySink ((tV, bSeg) :: rest, acc) =
                        let
                          val prev = case IntMap.find (acc, tV) of SOME xs => xs | NONE => []
                        in
                          groupBySink (rest, IntMap.insert (acc, tV, bSeg :: prev))
                        end
                  val grouped = groupBySink (branches, IntMap.empty)
                in
                  IntMap.app (fn bSegs =>
                    if List.length bSegs >= 2 then
                      let
                        (* Deduplicate segment IDs in case both strands appeared *)
                        val uniqSegs = IntSet.toList (IntSet.fromList bSegs)
                      in
                        if List.length uniqSegs >= 2 then
                          let
                            fun cmpBranch (a : int, b : int) : order =
                              let
                                val ua = Vector.sub (utgs, a)
                                val ub = Vector.sub (utgs, b)
                              in
                                case Real.compare (#meanDepth ub, #meanDepth ua) of
                                  EQUAL =>
                                    (case Int.compare (#totalCount ub, #totalCount ua) of
                                       EQUAL => Int.compare (a, b)
                                     | ord => ord)
                                | ord => ord
                              end
                            val sorted = ListSort.sort cmpBranch uniqSegs
                            val bestSeg = List.hd sorted
                            val bestLen = String.size (#seqStr (Vector.sub (utgs, bestSeg)))
                            val losers = List.tl sorted
                          in
                            List.app (fn lSeg =>
                              let val lLen = String.size (#seqStr (Vector.sub (utgs, lSeg))) in
                                if Int.abs (lLen - bestLen) <= maxLenDiff then
                                  dropSet := IntSet.add (!dropSet, lSeg)
                                else ()
                              end) losers
                          end
                        else ()
                      end
                    else ()) grouped
                end
            end

          fun scanV v =
            if v >= nVerts then () else (checkSource v; scanV (v + 1))
          val () = scanV 0
        in
          if IntSet.isEmpty (!dropSet) then curMap
          else
            let
              val nextMap = IntSet.foldl (fn (uid, m) =>
                List.foldl (fn (km, acc) => W64Map.remove (acc, km)) m (#kmers (Vector.sub (utgs, uid))))
                curMap (!dropSet)
            in
              if W64Map.size nextMap < W64Map.size curMap then step nextMap else curMap
            end
        end
    in
      step kmap
    end

  (* ---- Public API ---- *)

  fun defaultConfig (k : int) : build_config = {
    k = k,
    minKmerCount = 2,
    pruneTipsLen = SOME (2 * k),
    popBubbles = true,
    limits = BioLimits.defaultLimits
  }

  fun build (cfg : build_config) (seqs : BioSeq.seq list) : dbg =
    let
      val k = #k cfg
      val () = BioLimits.validate (#limits cfg)
      val () =
        if k < 3 orelse k > 31 orelse (k mod 2 = 0) then
          failBio (BioError.InvalidArgument, "INVALID_DBG_K",
                   "de Bruijn graph requires odd k in 3..31, got " ^ Int.toString k)
        else ()
      val () =
        if #minKmerCount cfg < 1 then
          failBio (BioError.InvalidArgument, "INVALID_MIN_KMER_COUNT",
                   "minKmerCount must be >= 1, got " ^ Int.toString (#minKmerCount cfg))
        else ()
      val () =
        case #pruneTipsLen cfg of
          SOME l =>
            if l < 0 then
              failBio (BioError.InvalidArgument, "INVALID_PRUNE_TIPS_LEN",
                       "pruneTipsLen must be non-negative, got " ^ Int.toString l)
            else ()
        | NONE => ()

      val maxSeqOpt = #maxSequenceBytes (#limits cfg)
      val totalSeqBytes = ref (IntInf.fromInt 0)
      val rawCounts = ref (W64Map.empty : int W64Map.map)
      val () = List.app (fn sq =>
        let
          val slen = IntInf.fromInt (BioSeq.length sq)
          val () = totalSeqBytes := IntInf.+ (!totalSeqBytes, slen)
          val () =
            case maxSeqOpt of
              NONE => ()
            | SOME cap =>
                if IntInf.> (slen, cap) orelse IntInf.> (!totalSeqBytes, cap) then
                  failBio (BioError.LimitExceeded, "SEQUENCE_LIMIT_EXCEEDED",
                           "input sequences exceed maxSequenceBytes")
                else ()
          val hits = BioSeq.kmers {k = k, canonical = true} sq
        in
          Vector.app (fn hit =>
            rawCounts := W64Map.insertWith op+ (!rawCounts, #code hit, 1)) hits
        end) seqs

      val minCnt = #minKmerCount cfg
      val filtered0 = W64Map.filter (fn cnt => cnt >= minCnt) (!rawCounts)
      val filtered1 =
        case #pruneTipsLen cfg of
          SOME tipLen => if tipLen > 0 then pruneTipKmers (k, tipLen, filtered0) else filtered0
        | NONE => filtered0
      val filtered2 =
        if #popBubbles cfg then popBubbleKmers (k, filtered1) else filtered1
      val filtered3 =
        case #pruneTipsLen cfg of
          SOME tipLen => if tipLen > 0 then pruneTipKmers (k, tipLen, filtered2) else filtered2
        | NONE => filtered2

      val compacted = compactKmers (k, filtered3)
      val utgsVec = Vector.fromList compacted
      val links = buildLinks (k, filtered3, utgsVec)
      val publicUnitigs = Vector.mapi (fn (i, cu : compacted_unitig) =>
        {
          id = i,
          seq = BioSeq.fromString BioSeq.Dna (#seqStr cu),
          meanDepth = #meanDepth cu
        }) utgsVec
      val kmerCounts = Vector.map (fn (cu : compacted_unitig) => #totalCount cu) utgsVec
    in
      {
        k = k,
        unitigs = publicUnitigs,
        kmerCounts = kmerCounts,
        links = links
      }
    end
    handle exn => wrapExn exn

  fun kOf (g : dbg) : int = #k g

  fun unitigs (g : dbg) : unitig vector = #unitigs g

  fun toGraph (g : dbg) : (unitig, {overlapLen : int}) Graph.t =
    let
      val ovLen = #k g - 1
      val nodes = Vector.foldr op:: [] (#unitigs g)
      val seenPairs = ref StringSet.empty
      val edgesRev = ref ([] : (int * int * {overlapLen : int}) list)
      val () = List.app (fn (l : link_rec) =>
        let val key = Int.toString (#fromId l) ^ ":" ^ Int.toString (#toId l) in
          if StringSet.member (!seenPairs, key) then ()
          else
            (seenPairs := StringSet.add (!seenPairs, key);
             edgesRev := (#fromId l, #toId l, {overlapLen = ovLen}) :: !edgesRev)
        end) (#links g)
    in
      Graph.fromEdges GraphCsr.Directed {nodes = nodes, edges = List.rev (!edgesRev)}
    end
    handle exn => wrapExn exn

  fun toGfa (g : dbg) : BioGfa.graph =
    let
      val k = #k g
      val ovCigar = [BioSam.Match (k - 1)]
      fun segName (id : int) : string = "utg" ^ Int.toString id
      val segments = Vector.mapi (fn (i, u : unitig) =>
        let
          val len64 = Int64.fromInt (BioSeq.length (#seq u))
          val kc64 = Int64.fromInt (Vector.sub (#kmerCounts g, i))
        in
          {
            name = segName (#id u),
            length = SOME len64,
            seq = SOME (#seq u),
            tags = [("KC", BioSam.AuxInt kc64)]
          }
        end) (#unitigs g)

      fun orientChar BioGfa.Fwd = #"+"
        | orientChar BioGfa.Rev = #"-"
      fun fwdScore (o1, o2) =
        (case o1 of BioGfa.Fwd => 1 | BioGfa.Rev => 0) +
        (case o2 of BioGfa.Fwd => 1 | BioGfa.Rev => 0)
      fun orientCmp (BioGfa.Fwd, BioGfa.Fwd) = EQUAL
        | orientCmp (BioGfa.Fwd, BioGfa.Rev) = LESS
        | orientCmp (BioGfa.Rev, BioGfa.Fwd) = GREATER
        | orientCmp (BioGfa.Rev, BioGfa.Rev) = EQUAL
      fun canonical (l : link_rec) : link_rec =
        let
          val f1 = #fromId l
          val o1 = #fromOrient l
          val t1 = #toId l
          val o2 = #toOrient l
          val f1' = t1
          val o1' = flipOrient o2
          val t1' = f1
          val o2' = flipOrient o1
          val sc1 = fwdScore (o1, o2)
          val sc2 = fwdScore (o1', o2')
          val useFwd =
            if sc1 > sc2 then true
            else if sc2 > sc1 then false
            else
              case Int.compare (f1, f1') of
                LESS => true
              | GREATER => false
              | EQUAL =>
                  (case orientCmp (o1, o1') of
                     LESS => true
                   | GREATER => false
                   | EQUAL =>
                       (case Int.compare (t1, t1') of
                          LESS => true
                        | GREATER => false
                        | EQUAL => orientCmp (o2, o2') <> GREATER))
        in
          if useFwd then l
          else {fromId = f1', fromOrient = o1', toId = t1', toOrient = o2'}
        end

      val seen = ref StringSet.empty
      val gfaLinksRev = ref ([] : BioGfa.link list)
      val () = List.app (fn rawL =>
        let
          val l = canonical rawL
          val key =
            Int.toString (#fromId l) ^ String.str (orientChar (#fromOrient l)) ^ ":" ^
            Int.toString (#toId l) ^ String.str (orientChar (#toOrient l))
        in
          if StringSet.member (!seen, key) then ()
          else
            (seen := StringSet.add (!seen, key);
             gfaLinksRev := {
               fromSeg = segName (#fromId l),
               fromOrient = #fromOrient l,
               toSeg = segName (#toId l),
               toOrient = #toOrient l,
               overlap = ovCigar,
               tags = []
             } :: !gfaLinksRev)
        end) (#links g)

      val graph : BioGfa.graph = {
        version = BioGfa.Gfa1_0,
        headerTags = [],
        segments = segments,
        links = Vector.fromList (List.rev (!gfaLinksRev)),
        containments = Vector.fromList [],
        paths = Vector.fromList [],
        walks = Vector.fromList [],
        edges2 = Vector.fromList [],
        gaps2 = Vector.fromList [],
        comments = []
      }
      val () = BioGfa.validate graph
    in
      graph
    end
    handle exn => wrapExn exn

  fun toFasta (g : dbg) : BioFasta.record list =
    let
      val utgs = #unitigs g
      val n = Vector.length utgs
      fun fmtDepth (r : real) : string =
        String.translate (fn #"~" => "-" | c => String.str c)
                         (Real.fmt (StringCvt.FIX (SOME 2)) r)
      fun buildList (i : int, acc : BioFasta.record list) =
        if i < 0 then acc
        else
          let
            val u = Vector.sub (utgs, i)
            val kc = Vector.sub (#kmerCounts g, i)
            val len = BioSeq.length (#seq u)
            val desc =
              "LN:i:" ^ Int.toString len ^
              " KC:i:" ^ Int.toString kc ^
              " depth=" ^ fmtDepth (#meanDepth u)
            val recItem : BioFasta.record = {
              id = "utg" ^ Int.toString (#id u),
              description = SOME desc,
              seq = #seq u
            }
          in
            buildList (i - 1, recItem :: acc)
          end
    in
      buildList (n - 1, [])
    end
end
