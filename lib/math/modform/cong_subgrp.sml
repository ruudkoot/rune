(* Congruence and finite-index subgroups of PSL_2(Z) via Kulkarni Farey
   symbols: Gamma_0(N), Gamma_1(N), Gamma(N), exact index, cusps and cusp
   widths, elliptic points, genus, independent side-pairing generators,
   fundamental domains, and Schreier-Farey word decomposition.

   Implements: CONG_SUBGRP *)

structure CongSubgrp :> CONG_SUBGRP =
struct
  (* ---- Basic integer, rational, and SL_2(Z) helpers ---- *)

  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i3 : IntInf.int = IntInf.fromInt 3
  val im1 : IntInf.int = IntInf.fromInt (~1)

  val maxIndexBudget : int = 20000

  type mat = Qfb.sl2

  datatype edge_label =
      Even
    | Odd
    | Free of int

  type farey_symbol = {
    cusps : Rational.t option vector,
    labels : edge_label vector,
    generators : mat vector
  }

  datatype domain_vertex =
      VertexCusp of Rational.t option
    | VertexElliptic of {
        re : Rational.t,
        imFactor : Rational.t,
        rad : int
      }

  type cusp_info = {
    cusp : Rational.t option,
    width : int
  }

  type word = (int * int) list

  val matId : mat = {u00 = i1, u01 = i0, u10 = i0, u11 = i1}
  val matS : mat = {u00 = i0, u01 = im1, u10 = i1, u11 = i0}
  val matR : mat = {u00 = i0, u01 = im1, u10 = i1, u11 = im1}
  val matRInv : mat = {u00 = im1, u01 = i1, u10 = im1, u11 = i0}
  val matT : mat = {u00 = i1, u01 = i1, u10 = i0, u11 = i1}
  val matTInv : mat = {u00 = i1, u01 = im1, u10 = i0, u11 = i1}

  fun matMul (a : mat, b : mat) : mat =
    {
      u00 = IntInf.+ (IntInf.* (#u00 a, #u00 b), IntInf.* (#u01 a, #u10 b)),
      u01 = IntInf.+ (IntInf.* (#u00 a, #u01 b), IntInf.* (#u01 a, #u11 b)),
      u10 = IntInf.+ (IntInf.* (#u10 a, #u00 b), IntInf.* (#u11 a, #u10 b)),
      u11 = IntInf.+ (IntInf.* (#u10 a, #u01 b), IntInf.* (#u11 a, #u11 b))
    }

  fun matInv (a : mat) : mat =
    {u00 = #u11 a, u01 = IntInf.~ (#u01 a), u10 = IntInf.~ (#u10 a), u11 = #u00 a}

  fun matNeg (a : mat) : mat =
    {u00 = IntInf.~ (#u00 a), u01 = IntInf.~ (#u01 a), u10 = IntInf.~ (#u10 a), u11 = IntInf.~ (#u11 a)}

  fun matDet (a : mat) : IntInf.int =
    IntInf.- (IntInf.* (#u00 a, #u11 a), IntInf.* (#u01 a, #u10 a))

  fun matCanon (a : mat) : mat =
    if IntInf.< (#u10 a, i0) orelse (#u10 a = i0 andalso IntInf.< (#u00 a, i0)) then
      matNeg a
    else a

  fun pslEq (a : mat, b : mat) : bool =
    (#u00 a = #u00 b andalso #u01 a = #u01 b andalso #u10 a = #u10 b andalso #u11 a = #u11 b)
    orelse
    (#u00 a = IntInf.~ (#u00 b) andalso #u01 a = IntInf.~ (#u01 b)
     andalso #u10 a = IntInf.~ (#u10 b) andalso #u11 a = IntInf.~ (#u11 b))

  fun isPslId (a : mat) : bool = pslEq (a, matId)

  fun matPow (a : mat, e : int) : mat =
    let
      val (base, n) = if e < 0 then (matInv a, ~e) else (a, e)
      fun go (b, k, acc) =
        if k = 0 then acc
        else
          let val acc' = if k mod 2 = 1 then matMul (acc, b) else acc
          in go (matMul (b, b), k div 2, acc') end
    in
      go (base, n, matId)
    end

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.mod (a, m)
    in if IntInf.< (r, i0) then IntInf.+ (r, m) else r end

  fun pairToCusp (p : IntInf.int, q : IntInf.int) : Rational.t option =
    if q = i0 then NONE
    else SOME (Rational.make (p, q))

  fun cuspToPair (cOpt : Rational.t option) : IntInf.int * IntInf.int =
    case cOpt of
      NONE => (i1, i0)
    | SOME r =>
        if Rational.isZero r then (i0, i1)
        else (Rational.num r, Rational.den r)

  fun actCusp (g : mat, cOpt : Rational.t option) : Rational.t option =
    let
      val (p, q) = cuspToPair cOpt
      val p' = IntInf.+ (IntInf.* (#u00 g, p), IntInf.* (#u01 g, q))
      val q' = IntInf.+ (IntInf.* (#u10 g, p), IntInf.* (#u11 g, q))
    in
      if q' = i0 then NONE else SOME (Rational.make (p', q'))
    end

  fun cuspCompare (c1 : Rational.t option, c2 : Rational.t option) : order =
    case (c1, c2) of
      (NONE, NONE) => EQUAL
    | (NONE, SOME _) => LESS
    | (SOME _, NONE) => GREATER
    | (SOME r1, SOME r2) => Rational.compare (r1, r2)

  (* ---- Internal subgroup representation ---- *)

  (* Automaton transition: (nextCosetIdx, signedGen1Based) where 0 = id,
     +k = gen[k-1], -k = gen[k-1]^{-1}. *)
  type trans = int * int

  type t_rec = {
    nameStr : string,
    wohlfahrtLevel : int,
    idx : int,
    farey : farey_symbol,
    indepGens : mat vector,
    genOrders : int vector, (* 0 = infinite, 2 = even, 3 = odd *)
    cosets : mat vector,
    sTrans : trans vector,
    rTrans : trans vector,
    rInvTrans : trans vector,
    tTrans : (int * int list) vector, (* single T = R^{-1} S step *)
    cuspList : cusp_info list,
    cosetCuspId : int vector,         (* coset idx -> index in cuspList *)
    cosetCycleLen : int vector,       (* coset idx -> cusp width of its T-orbit *)
    cosetCycleWord : word vector,     (* coset idx -> word for T^{width} from this coset *)
    nu2Count : int,
    nu3Count : int,
    ell2Reps : domain_vertex list,
    ell3Reps : domain_vertex list,
    genusVal : int,
    domainVerts : domain_vertex list
  }

  type t = t_rec

  (* ---- Word normalization and compression ---- *)

  fun normalizeRawWord (genOrders : int vector, raw : int list) : word =
    let
      (* Fold raw signed 1-based generators into compressed reversed list of (idx0, exp) *)
      fun reduceExp (idx0 : int, e : int) : int =
        let val ord = Vector.sub (genOrders, idx0) in
          if ord = 2 then
            let val r = e mod 2 in if r = 0 then 0 else 1 end
          else if ord = 3 then
            let val r = ((e mod 3) + 3) mod 3 in
              if r = 0 then 0 else if r = 1 then 1 else ~1
            end
          else e
        end
      fun push ((idx0, e), []) =
            let val e' = reduceExp (idx0, e) in
              if e' = 0 then [] else [(idx0, e')]
            end
        | push ((idx0, e), (hIdx, hE) :: rest) =
            if idx0 = hIdx then
              let val e' = reduceExp (idx0, hE + e) in
                if e' = 0 then rest else (idx0, e') :: rest
              end
            else
              let val e' = reduceExp (idx0, e) in
                if e' = 0 then (hIdx, hE) :: rest
                else (idx0, e') :: (hIdx, hE) :: rest
              end
      val revCompressed =
        List.foldl (fn (sg, acc) =>
          if sg = 0 then acc
          else if sg > 0 then push ((sg - 1, 1), acc)
          else push ((~sg - 1, ~1), acc)) [] raw
    in
      List.rev revCompressed
    end

  fun appendWords (genOrders : int vector, w1 : word, w2 : word) : word =
    let
      fun reduceExp (idx0 : int, e : int) : int =
        let val ord = Vector.sub (genOrders, idx0) in
          if ord = 2 then
            let val r = e mod 2 in if r = 0 then 0 else 1 end
          else if ord = 3 then
            let val r = ((e mod 3) + 3) mod 3 in
              if r = 0 then 0 else if r = 1 then 1 else ~1
            end
          else e
        end
      fun push ((idx0, e), []) =
            let val e' = reduceExp (idx0, e) in
              if e' = 0 then [] else [(idx0, e')]
            end
        | push ((idx0, e), (hIdx, hE) :: rest) =
            if idx0 = hIdx then
              let val e' = reduceExp (idx0, hE + e) in
                if e' = 0 then rest else (idx0, e') :: rest
              end
            else
              let val e' = reduceExp (idx0, e) in
                if e' = 0 then (hIdx, hE) :: rest
                else (idx0, e') :: (hIdx, hE) :: rest
              end
      val rev1 = List.rev w1
      val revAll = List.foldl push rev1 w2
    in
      List.rev revAll
    end

  fun invertWord (genOrders : int vector, w : word) : word =
    let
      val revNeg = List.map (fn (idx0, e) => (idx0, ~e)) (List.rev w)
    in
      appendWords (genOrders, [], revNeg)
    end

  fun powWord (genOrders : int vector, w : word, k : int) : word =
    if k = 0 orelse List.null w then []
    else
      let
        val (base, n) = if k < 0 then (invertWord (genOrders, w), ~k) else (w, k)
        fun go (b, m, acc) =
          if m = 0 then acc
          else
            let val acc' = if m mod 2 = 1 then appendWords (genOrders, acc, b) else acc
            in go (appendWords (genOrders, b, b), m div 2, acc') end
      in
        go (base, n, [])
      end

  (* ---- Exact elliptic fixed-point vertices for Farey edges ---- *)

  (* Order-2 elliptic fixed point M_e(i) for edge (p1/q1 -> p2/q2) with M_e = [p2, p1; q2, q1]. *)
  fun evenFixedPoint (p1 : IntInf.int, q1 : IntInf.int, p2 : IntInf.int, q2 : IntInf.int) : domain_vertex =
    let
      val d = IntInf.+ (IntInf.* (q1, q1), IntInf.* (q2, q2))
      val numRe = IntInf.+ (IntInf.* (p1, q1), IntInf.* (p2, q2))
    in
      VertexElliptic {
        re = Rational.make (numRe, d),
        imFactor = Rational.make (i1, d),
        rad = 1
      }
    end

  (* Order-3 elliptic fixed point M_e((1 + i*sqrt(3))/2) for edge (p1/q1 -> p2/q2). *)
  fun oddFixedPoint (p1 : IntInf.int, q1 : IntInf.int, p2 : IntInf.int, q2 : IntInf.int) : domain_vertex =
    let
      val d = IntInf.+ (IntInf.* (q1, q1), IntInf.+ (IntInf.* (q1, q2), IntInf.* (q2, q2)))
      val numRe = IntInf.+ (IntInf.* (i2, IntInf.* (p1, q1)),
                    IntInf.+ (IntInf.* (p1, q2),
                      IntInf.+ (IntInf.* (p2, q1), IntInf.* (i2, IntInf.* (p2, q2)))))
    in
      VertexElliptic {
        re = Rational.make (numRe, IntInf.* (i2, d)),
        imFactor = Rational.make (i1, IntInf.* (i2, d)),
        rad = 3
      }
    end

  (* ---- Assembly of full subgroup record from closed Farey edges + coset automaton ---- *)

  type closed_edge = {
    p1 : IntInf.int,
    q1 : IntInf.int,
    p2 : IntInf.int,
    q2 : IntInf.int,
    mat : mat,
    label : edge_label,
    gen : mat
  }

  fun cmpClosedEdge (e1 : closed_edge, e2 : closed_edge) : order =
    if #q1 e1 = i0 andalso #q1 e2 = i0 then EQUAL
    else if #q1 e1 = i0 then LESS
    else if #q1 e2 = i0 then GREATER
    else if #q2 e1 = i0 andalso #q2 e2 = i0 then EQUAL
    else if #q2 e1 = i0 then GREATER
    else if #q2 e2 = i0 then LESS
    else IntInf.compare (IntInf.* (#p1 e1, #q1 e2), IntInf.* (#p1 e2, #q1 e1))

  fun sortList (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], ys) = ys
        | merge (xs0, []) = xs0
        | merge (x :: xs0, y :: ys0) =
            case cmp (x, y) of
              GREATER => y :: merge (x :: xs0, ys0)
            | _ => x :: merge (xs0, y :: ys0)
      fun go [] = []
        | go [a] = [a]
        | go ys = let val (l, r) = split ys in merge (go l, go r) end
    in
      go xs
    end

  fun buildSubgroupRecord (
        nameStr : string,
        cosets : mat vector,
        sLinks : (int * int * int) list,
        rLinks : (int * int * int) list,
        closedEdgesRaw : closed_edge list,
        indepGens : mat vector,
        genOrders : int vector
      ) : t =
    let
      val idx = Vector.length cosets
      val sArr = Array.array (idx, (~1, 0))
      val () = List.app (fn (u, v, sg) => Array.update (sArr, u, (v, sg))) sLinks
      val sTrans = Array.vector sArr
      val rArr = Array.array (idx, (~1, 0))
      val rInvArr = Array.array (idx, (~1, 0))
      val () = List.app (fn (u, v, sg) =>
        (Array.update (rArr, u, (v, sg));
         Array.update (rInvArr, v, (u, ~sg)))) rLinks
      val rTrans = Array.vector rArr
      val rInvTrans = Array.vector rInvArr

      (* Single T = R^{-1} S step from each coset *)
      val tTrans = Vector.tabulate (idx, fn u =>
        let
          val (v1, sg1) = Vector.sub (rInvTrans, u)
          val (v2, sg2) = Vector.sub (sTrans, v1)
          val raw = (if sg1 = 0 then [] else [sg1]) @ (if sg2 = 0 then [] else [sg2])
        in
          (v2, raw)
        end)

      (* Partition cosets into T-orbits = exact inequivalent cusps and cusp widths *)
      val visited = Array.array (idx, false)
      val cuspIdArr = Array.array (idx, ~1)
      val cycleLenArr = Array.array (idx, 0)
      val cycleWordArr = Array.array (idx, ([] : word))

      fun collectCusps (startIdx : int, nextCid : int, acc : cusp_info list) : cusp_info list =
        if startIdx >= idx then List.rev acc
        else if Array.sub (visited, startIdx) then collectCusps (startIdx + 1, nextCid, acc)
        else
          let
            fun traceCycle (cur : int, nodes : int list, rawWordRev : int list)
                  : int list * int list =
              let
                val (nxt, stepRaw) = Vector.sub (tTrans, cur)
                val nodes' = cur :: nodes
                val raw' = List.revAppend (stepRaw, rawWordRev)
              in
                if nxt = startIdx then (List.rev nodes', List.rev raw')
                else traceCycle (nxt, nodes', raw')
              end
            val (cycleNodes, _) = traceCycle (startIdx, [], [])
            val width = List.length cycleNodes
            (* Choose canonical cusp rep in this cycle: prefer NONE (oo), else smallest |den| then |num| *)
            fun cuspKey (cOpt : Rational.t option) : IntInf.int * IntInf.int * IntInf.int =
              case cOpt of
                NONE => (i0, i0, i0)
              | SOME r =>
                  let
                    val d = Rational.den r
                    val nAbs = IntInf.abs (Rational.num r)
                    val sgn = if IntInf.< (Rational.num r, i0) then i1 else i0
                  in
                    (d, nAbs, sgn)
                  end
            fun cmpKey ((d1, n1, s1), (d2, n2, s2)) =
              case IntInf.compare (d1, d2) of
                EQUAL =>
                  (case IntInf.compare (n1, n2) of
                     EQUAL => IntInf.compare (s1, s2)
                   | ord => ord)
              | ord => ord
            val repCusp =
              let
                fun best ([], curBest) = curBest
                  | best (u :: us, curBest) =
                      let val c = actCusp (Vector.sub (cosets, u), NONE) in
                        if cmpKey (cuspKey c, cuspKey curBest) = LESS then best (us, c)
                        else best (us, curBest)
                      end
              in
                case cycleNodes of
                  [] => NONE
                | u0 :: us => best (us, actCusp (Vector.sub (cosets, u0), NONE))
              end
            (* For every node u in this cycle, compute the exact cycle word starting at u *)
            val () = List.app (fn u =>
              let
                fun walkFrom (cur, stepsLeft, accRawRev) =
                  if stepsLeft <= 0 then List.rev accRawRev
                  else
                    let val (nxt, stepRaw) = Vector.sub (tTrans, cur) in
                      walkFrom (nxt, stepsLeft - 1, List.revAppend (stepRaw, accRawRev))
                    end
                val cycW = normalizeRawWord (genOrders, walkFrom (u, width, []))
              in
                Array.update (visited, u, true);
                Array.update (cuspIdArr, u, nextCid);
                Array.update (cycleLenArr, u, width);
                Array.update (cycleWordArr, u, cycW)
              end) cycleNodes
          in
            collectCusps (startIdx + 1, nextCid + 1, {cusp = repCusp, width = width} :: acc)
          end

      val cuspList = collectCusps (0, 0, [])
      val numC = List.length cuspList

      (* Wohlfahrt level = lcm of all cusp widths *)
      val wohlfahrtLevel =
        IntInf.toInt (List.foldl (fn ({width, ...}, acc) =>
          FactorInt.lcm (acc, IntInf.fromInt width)) i1 cuspList)

      (* Sort closed edges and renumber Free labels consecutively 1, 2, ... *)
      val sortedEdges = sortList cmpClosedEdge closedEdgesRaw
      fun renumberFree (edges : closed_edge list) : closed_edge list =
        let
          fun lookupMap ([], _) = NONE
            | lookupMap ((k, v) :: rest, target) = if k = target then SOME v else lookupMap (rest, target)
          fun go ([], _, _, acc) = List.rev acc
            | go (e :: rest, nextL, mapL, acc) =
                case #label e of
                  Free oldL =>
                    (case lookupMap (mapL, oldL) of
                       SOME newL =>
                         go (rest, nextL, mapL,
                             {p1 = #p1 e, q1 = #q1 e, p2 = #p2 e, q2 = #q2 e,
                              mat = #mat e, label = Free newL, gen = #gen e} :: acc)
                     | NONE =>
                         go (rest, nextL + 1, (oldL, nextL) :: mapL,
                             {p1 = #p1 e, q1 = #q1 e, p2 = #p2 e, q2 = #q2 e,
                              mat = #mat e, label = Free nextL, gen = #gen e} :: acc))
                | _ => go (rest, nextL, mapL, e :: acc)
        in
          go (edges, 1, [], [])
        end
      val canonEdges = renumberFree sortedEdges
      val numE = List.length canonEdges
      val cuspsVec =
        Vector.fromList (NONE :: List.map (fn e => pairToCusp (#p2 e, #q2 e)) canonEdges)
      val labelsVec = Vector.fromList (List.map #label canonEdges)
      val edgeGensVec = Vector.fromList (List.map #gen canonEdges)
      val farey : farey_symbol = {cusps = cuspsVec, labels = labelsVec, generators = edgeGensVec}

      val (ell2Rev, ell3Rev) =
        List.foldl (fn (e, (e2s, e3s)) =>
          case #label e of
            Even => (evenFixedPoint (#p1 e, #q1 e, #p2 e, #q2 e) :: e2s, e3s)
          | Odd => (e2s, oddFixedPoint (#p1 e, #q1 e, #p2 e, #q2 e) :: e3s)
          | Free _ => (e2s, e3s)) ([], []) canonEdges
      val ell2Reps = List.rev ell2Rev
      val ell3Reps = List.rev ell3Rev
      val nu2 = List.length ell2Reps
      val nu3 = List.length ell3Reps

      (* Exact genus formula: g = 1 + idx/12 - nu2/4 - nu3/3 - numCusps/2 *)
      val genusNum = 12 + idx - 3 * nu2 - 4 * nu3 - 6 * numC
      val genusVal =
        if genusNum mod 12 <> 0 orelse genusNum < 0 then
          MathError.raiseError (MathError.Domain, "CongSubgrp",
            "Farey symbol violates Riemann-Hurwitz genus integrality")
        else genusNum div 12

      (* Build certified cyclic boundary vertices of the fundamental domain *)
      val domainVerts =
        let
          fun build ([], _, acc) = List.rev acc
            | build (e :: rest, idxE, acc) =
                let
                  val withEll =
                    case #label e of
                      Even => evenFixedPoint (#p1 e, #q1 e, #p2 e, #q2 e) :: acc
                    | Odd => oddFixedPoint (#p1 e, #q1 e, #p2 e, #q2 e) :: acc
                    | Free _ => acc
                  val withEnd =
                    if idxE + 1 = numE then withEll
                    else VertexCusp (pairToCusp (#p2 e, #q2 e)) :: withEll
                in
                  build (rest, idxE + 1, withEnd)
                end
        in
          build (canonEdges, 0, [VertexCusp NONE])
        end
    in
      {
        nameStr = nameStr,
        wohlfahrtLevel = wohlfahrtLevel,
        idx = idx,
        farey = farey,
        indepGens = indepGens,
        genOrders = genOrders,
        cosets = cosets,
        sTrans = sTrans,
        rTrans = rTrans,
        rInvTrans = rInvTrans,
        tTrans = tTrans,
        cuspList = cuspList,
        cosetCuspId = Array.vector cuspIdArr,
        cosetCycleLen = Array.vector cycleLenArr,
        cosetCycleWord = Array.vector cycleWordArr,
        nu2Count = nu2,
        nu3Count = nu3,
        ell2Reps = ell2Reps,
        ell3Reps = ell3Reps,
        genusVal = genusVal,
        domainVerts = domainVerts
      }
    end

  (* ---- General Kulkarni Farey Symbol Builder from Membership Predicate ---- *)

  type open_edge = {
    id : int,
    p1 : IntInf.int,
    q1 : IntInf.int,
    p2 : IntInf.int,
    q2 : IntInf.int,
    mat : mat,
    inCoset : int
  }

  type build_state = {
    nextEdgeId : int,
    numCosets : int,
    cosetsRev : mat list,
    sLinks : (int * int * int) list,
    rLinks : (int * int * int) list,
    openEdges : open_edge list,
    closedEdges : closed_edge list,
    gensRev : mat list,
    ordersRev : int list,
    nextFree : int
  }

  fun buildFromPredicate (nameStr : string, inG : mat -> bool) : t =
    let
      val () =
        if not (inG matId) then
          MathError.raiseError (MathError.Domain, "CongSubgrp.fromPredicate",
            "predicate must contain the identity matrix")
        else ()

      fun mkEdgeMat (p1, q1, p2, q2) : mat = {u00 = p2, u01 = p1, u10 = q2, u11 = q1}

      (* Try closing a single newly-created open edge against state's openEdges *)
      fun insertAndTryClose (st : build_state, e : open_edge) : build_state =
        let
          val me = #mat e
          val meInv = matInv me
          val gEven = matMul (me, matMul (matS, meInv))
        in
          if inG gEven then
            let
              val gCanon = matCanon gEven
              val genIdx1 = List.length (#gensRev st) + 1
              val ce : closed_edge = {
                p1 = #p1 e, q1 = #q1 e, p2 = #p2 e, q2 = #q2 e,
                mat = me, label = Even, gen = gCanon
              }
            in
              {
                nextEdgeId = #nextEdgeId st,
                numCosets = #numCosets st,
                cosetsRev = #cosetsRev st,
                sLinks = (#inCoset e, #inCoset e, genIdx1) :: #sLinks st,
                rLinks = #rLinks st,
                openEdges = #openEdges st,
                closedEdges = ce :: #closedEdges st,
                gensRev = gCanon :: #gensRev st,
                ordersRev = 2 :: #ordersRev st,
                nextFree = #nextFree st
              }
            end
          else
            let
              fun findPartner ([], _) = NONE
                | findPartner (e' :: rest, beforeRev) =
                    let val gPair = matMul (#mat e', matMul (matS, meInv)) in
                      if inG gPair then SOME (e', gPair, List.revAppend (beforeRev, rest))
                      else findPartner (rest, e' :: beforeRev)
                    end
            in
              case findPartner (#openEdges st, []) of
                SOME (e', gPair, remainingOpen) =>
                  let
                    val gCanon = matCanon gPair
                    val gCanonInv = matInv gCanon
                    val genIdx1 = List.length (#gensRev st) + 1
                    val lbl = Free (#nextFree st)
                    val ce1 : closed_edge = {
                      p1 = #p1 e, q1 = #q1 e, p2 = #p2 e, q2 = #q2 e,
                      mat = me, label = lbl, gen = gCanon
                    }
                    val ce2 : closed_edge = {
                      p1 = #p1 e', q1 = #q1 e', p2 = #p2 e', q2 = #q2 e',
                      mat = #mat e', label = lbl, gen = gCanonInv
                    }
                  in
                    {
                      nextEdgeId = #nextEdgeId st,
                      numCosets = #numCosets st,
                      cosetsRev = #cosetsRev st,
                      sLinks = (#inCoset e, #inCoset e', ~genIdx1) ::
                               (#inCoset e', #inCoset e, genIdx1) :: #sLinks st,
                      rLinks = #rLinks st,
                      openEdges = remainingOpen,
                      closedEdges = ce1 :: ce2 :: #closedEdges st,
                      gensRev = gCanon :: #gensRev st,
                      ordersRev = 0 :: #ordersRev st,
                      nextFree = #nextFree st + 1
                    }
                  end
              | NONE =>
                  let val gOdd = matMul (me, matMul (matR, meInv)) in
                    if inG gOdd then
                      let
                        val nc = #numCosets st
                        val () =
                          if nc + 1 > maxIndexBudget then
                            MathError.raiseError (MathError.Budget, "CongSubgrp.fromPredicate",
                              "subgroup index exceeds budget")
                          else ()
                        val gCanon = matCanon gOdd
                        val genIdx1 = List.length (#gensRev st) + 1
                        val ce : closed_edge = {
                          p1 = #p1 e, q1 = #q1 e, p2 = #p2 e, q2 = #q2 e,
                          mat = me, label = Odd, gen = gCanon
                        }
                      in
                        {
                          nextEdgeId = #nextEdgeId st,
                          numCosets = nc + 1,
                          cosetsRev = me :: #cosetsRev st,
                          sLinks = (#inCoset e, nc, 0) :: (nc, #inCoset e, 0) :: #sLinks st,
                          rLinks = (nc, nc, genIdx1) :: #rLinks st,
                          openEdges = #openEdges st,
                          closedEdges = ce :: #closedEdges st,
                          gensRev = gCanon :: #gensRev st,
                          ordersRev = 3 :: #ordersRev st,
                          nextFree = #nextFree st
                        }
                      end
                    else
                      {
                        nextEdgeId = #nextEdgeId st,
                        numCosets = #numCosets st,
                        cosetsRev = #cosetsRev st,
                        sLinks = #sLinks st,
                        rLinks = #rLinks st,
                        openEdges = e :: #openEdges st,
                        closedEdges = #closedEdges st,
                        gensRev = #gensRev st,
                        ordersRev = #ordersRev st,
                        nextFree = #nextFree st
                      }
                  end
            end
        end

      (* Choose the next open edge to subdivide: minimal q1 + q2, preferring q2 = 0 (extend right) *)
      fun pickBestEdge (opens : open_edge list) : open_edge * open_edge list =
        let
          fun better (a : open_edge, b : open_edge) : bool =
            let
              val sa = IntInf.+ (#q1 a, #q2 a)
              val sb = IntInf.+ (#q1 b, #q2 b)
            in
              if IntInf.< (sa, sb) then true
              else if IntInf.> (sa, sb) then false
              else if #q2 a = i0 andalso #q2 b <> i0 then true
              else if #q2 a <> i0 andalso #q2 b = i0 then false
              else #id a < #id b
            end
          fun findBest (best, []) = best
            | findBest (best, x :: xs) =
                findBest (if better (x, best) then x else best, xs)
        in
          case opens of
            [] => MathError.raiseError (MathError.Domain, "CongSubgrp", "empty open edge list")
          | first :: rest =>
              let
                val chosen = findBest (first, rest)
                val others = List.filter (fn e => #id e <> #id chosen) opens
              in
                (chosen, others)
              end
        end

      (* Seed initial state *)
      val initState : build_state =
        if inG matR then
          let
            val gR = matCanon matR
            val ce0 : closed_edge = {
              p1 = i0, q1 = i1, p2 = i1, q2 = i0,
              mat = matId, label = Odd, gen = gR
            }
            val st0 : build_state = {
              nextEdgeId = 2,
              numCosets = 1,
              cosetsRev = [matId],
              sLinks = [],
              rLinks = [(0, 0, 1)],
              openEdges = [],
              closedEdges = [ce0],
              gensRev = [gR],
              ordersRev = [3],
              nextFree = 1
            }
            val eLeft : open_edge = {
              id = 1, p1 = im1, q1 = i0, p2 = i0, q2 = i1,
              mat = matS, inCoset = 0
            }
          in
            insertAndTryClose (st0, eLeft)
          end
        else
          let
            val st0 : build_state = {
              nextEdgeId = 4,
              numCosets = 3,
              cosetsRev = [matRInv, matR, matId],
              sLinks = [],
              rLinks = [(0, 1, 0), (1, 2, 0), (2, 0, 0)],
              openEdges = [],
              closedEdges = [],
              gensRev = [],
              ordersRev = [],
              nextFree = 1
            }
            val e1 : open_edge = {
              id = 1, p1 = im1, q1 = i0, p2 = i0, q2 = i1,
              mat = matS, inCoset = 0
            }
            val e3 : open_edge = {
              id = 3, p1 = i1, q1 = i1, p2 = i1, q2 = i0,
              mat = matT, inCoset = 2
            }
            val e2 : open_edge = {
              id = 2, p1 = i0, q1 = i1, p2 = i1, q2 = i1,
              mat = {u00 = i1, u01 = i0, u10 = i1, u11 = i1}, inCoset = 1
            }
            val st1 = insertAndTryClose (st0, e1)
            val st2 = insertAndTryClose (st1, e3)
          in
            insertAndTryClose (st2, e2)
          end

      fun loop (st : build_state) : build_state =
        if List.null (#openEdges st) then st
        else
          let
            val (best, restOpen) = pickBestEdge (#openEdges st)
            val nc = #numCosets st
            val () =
              if nc + 3 > maxIndexBudget then
                MathError.raiseError (MathError.Budget, "CongSubgrp.fromPredicate",
                  "subgroup index exceeds budget")
              else ()
            val me = #mat best
            val ca = nc
            val cb = nc + 1
            val cc = nc + 2
            val cA = me
            val cB = matMul (me, matR)
            val cC = matMul (me, matRInv)
            val pm = IntInf.+ (#p1 best, #p2 best)
            val qm = IntInf.+ (#q1 best, #q2 best)
            val nid = #nextEdgeId st
            val eL : open_edge = {
              id = nid,
              p1 = #p1 best, q1 = #q1 best, p2 = pm, q2 = qm,
              mat = mkEdgeMat (#p1 best, #q1 best, pm, qm),
              inCoset = cb
            }
            val eR : open_edge = {
              id = nid + 1,
              p1 = pm, q1 = qm, p2 = #p2 best, q2 = #q2 best,
              mat = mkEdgeMat (pm, qm, #p2 best, #q2 best),
              inCoset = cc
            }
            val stSub : build_state = {
              nextEdgeId = nid + 2,
              numCosets = nc + 3,
              cosetsRev = cC :: cB :: cA :: #cosetsRev st,
              sLinks = (#inCoset best, ca, 0) :: (ca, #inCoset best, 0) :: #sLinks st,
              rLinks = (ca, cb, 0) :: (cb, cc, 0) :: (cc, ca, 0) :: #rLinks st,
              openEdges = restOpen,
              closedEdges = #closedEdges st,
              gensRev = #gensRev st,
              ordersRev = #ordersRev st,
              nextFree = #nextFree st
            }
            val stAfterL = insertAndTryClose (stSub, eL)
            val stAfterR = insertAndTryClose (stAfterL, eR)
          in
            loop stAfterR
          end

      val finalSt = loop initState
      val cosets = Vector.fromList (List.rev (#cosetsRev finalSt))
      val indepGens = Vector.fromList (List.rev (#gensRev finalSt))
      val genOrders = Vector.fromList (List.rev (#ordersRev finalSt))
    in
      buildSubgroupRecord (nameStr, cosets, #sLinks finalSt, #rLinks finalSt,
        #closedEdges finalSt, indepGens, genOrders)
    end

  (* ---- Reconstructing a subgroup directly from a Kulkarni Farey Symbol ---- *)

  fun fromFareySymbol {cusps : Rational.t option vector, labels : edge_label vector} : t =
    let
      val nCusps = Vector.length cusps
      val nLabels = Vector.length labels
      val () =
        if nCusps < 3 orelse nLabels <> nCusps - 1 then
          MathError.raiseError (MathError.Domain, "CongSubgrp.fromFareySymbol",
            "cusps must have length >= 3 and labels must have length len(cusps) - 1")
        else if Option.isSome (Vector.sub (cusps, 0)) orelse Option.isSome (Vector.sub (cusps, nCusps - 1)) then
          MathError.raiseError (MathError.Domain, "CongSubgrp.fromFareySymbol",
            "cusps must begin and end with NONE (infinity)")
        else ()
      val pairs : (IntInf.int * IntInf.int) vector = Vector.tabulate (nCusps, fn i =>
        if i = 0 then (im1, i0)
        else if i = nCusps - 1 then (i1, i0)
        else
          case Vector.sub (cusps, i) of
            NONE => MathError.raiseError (MathError.Domain, "CongSubgrp.fromFareySymbol",
              "interior cusps must be finite rationals")
          | SOME r => (Rational.num r, Rational.den r))
      (* Verify consecutive unimodularity p_{i+1}*q_i - p_i*q_{i+1} = 1 *)
      val () =
        let
          fun check i =
            if i >= nLabels then ()
            else
              let
                val (p1, q1) = Vector.sub (pairs, i)
                val (p2, q2) = Vector.sub (pairs, i + 1)
                val det = IntInf.- (IntInf.* (p2, q1), IntInf.* (p1, q2))
              in
                if det <> i1 then
                  MathError.raiseError (MathError.Domain, "CongSubgrp.fromFareySymbol",
                    "consecutive Farey cusps are not unimodular")
                else check (i + 1)
              end
        in
          check 0
        end
      (* Verify Free labels appear in exact pairs *)
      val pairOfEdge = Array.array (nLabels, ~1)
      val () =
        let
          fun collectFree i acc =
            if i >= nLabels then acc
            else
              case Vector.sub (labels, i) of
                Free k => collectFree (i + 1) ((k, i) :: acc)
              | _ => collectFree (i + 1) acc
          val frees = collectFree 0 []
          fun matchAll [] = ()
            | matchAll ((k, i) :: rest) =
                let
                  val matches = List.filter (fn (k', _) => k' = k) rest
                  val others = List.filter (fn (k', _) => k' <> k) rest
                in
                  case matches of
                    [(_, j)] =>
                      (Array.update (pairOfEdge, i, j);
                       Array.update (pairOfEdge, j, i);
                       matchAll others)
                  | _ =>
                      MathError.raiseError (MathError.Domain, "CongSubgrp.fromFareySymbol",
                        "each Free label must occur exactly twice")
                end
        in
          matchAll frees
        end

      (* Triangulate polygon by clipping Farey ears recursively!
         Each boundary segment is (p1, q1, p2, q2, edgeIdxOpt) where SOME i = original Farey edge i,
         NONE = newly created internal chord (carrying the coset id on the already-peeled side). *)
      datatype chord_src = OrigEdge of int | InternalSide of int

      type seg = {
        p1 : IntInf.int, q1 : IntInf.int,
        p2 : IntInf.int, q2 : IntInf.int,
        src : chord_src
      }

      fun mkEdgeMat (p1, q1, p2, q2) : mat = {u00 = p2, u01 = p1, u10 = q2, u11 = q1}

      (* Attach boundary closing links for an original Farey edge whose interior coset is `inCoset` *)
      val edgeInCoset = Array.array (nLabels, ~1)

      fun triangulate (
            segs : seg list,
            numCosets : int,
            cosetsRev : mat list,
            sLinks : (int * int * int) list,
            rLinks : (int * int * int) list
          ) : int * mat list * (int * int * int) list * (int * int * int) list =
        case segs of
          [s0, s1] =>
            (* Base case: two segments (-oo -> x0) and (x0 -> +oo) where x0 is an integer! *)
            let
              (* s0 = (-1/0 -> x0/1), s1 = (x0/1 -> 1/0) *)
              fun isOrigOdd s =
                case #src s of
                  OrigEdge ei => Vector.sub (labels, ei) = Odd
                | InternalSide _ => false
            in
              case (#src s0, #src s1) of
                (InternalSide c0, InternalSide c1) =>
                  (numCosets, cosetsRev, (c0, c1, 0) :: (c1, c0, 0) :: sLinks, rLinks)
              | (InternalSide c0, OrigEdge ei) =>
                  (Array.update (edgeInCoset, ei, c0);
                   (numCosets, cosetsRev, sLinks, rLinks))
              | (OrigEdge ei, InternalSide c1) =>
                  (Array.update (edgeInCoset, ei, c1);
                   (numCosets, cosetsRev, sLinks, rLinks))
              | (OrigEdge e0, OrigEdge e1) =>
                  (* Pure 2-edge symbol [-oo, x0, +oo]: at least one must be Odd! *)
                  let
                    val m0 = mkEdgeMat (#p1 s0, #q1 s0, #p2 s0, #q2 s0)
                    val m1 = mkEdgeMat (#p1 s1, #q1 s1, #p2 s1, #q2 s1)
                  in
                    if isOrigOdd s1 then
                      (* Start with 1 coset at m1 (which is T^{x0}) *)
                      let val c0 = numCosets in
                        Array.update (edgeInCoset, e0, c0);
                        (* e1 itself is Odd with coset c0 directly; mark edgeInCoset[e1] = ~2 to indicate root Odd *)
                        Array.update (edgeInCoset, e1, ~2);
                        (numCosets + 1, m1 :: cosetsRev, sLinks, rLinks)
                      end
                    else if isOrigOdd s0 then
                      let val c0 = numCosets in
                        Array.update (edgeInCoset, e1, c0);
                        Array.update (edgeInCoset, e0, ~2);
                        (numCosets + 1, m0 :: cosetsRev, sLinks, rLinks)
                      end
                    else
                      MathError.raiseError (MathError.Domain, "CongSubgrp.fromFareySymbol",
                        "degenerate 2-edge Farey symbol has zero hyperbolic area")
                  end
            end
        | _ =>
            (* Find ear: two consecutive segments (a -> b) and (b -> c) where
               c*a has det(c, a) = p_c*q_a - p_a*q_c = 1!
               By Kulkarni's lemma, the interior vertex of maximum denominator > 1 is always an ear;
               if all interior denominators are 1, the last two segments (x_{m-1}->x_m, x_m->+oo) form an ear! *)
            let
              fun isEar (sa : seg, sb : seg) : bool =
                IntInf.- (IntInf.* (#p2 sb, #q1 sa), IntInf.* (#p1 sa, #q2 sb)) = i1
              fun findEarIdx ([], _, bestIdx, _) = bestIdx
                | findEarIdx ([_], _, bestIdx, _) = bestIdx
                | findEarIdx (sa :: (rest as sb :: _), pos, bestIdx, bestQ) =
                    if isEar (sa, sb) andalso (bestIdx < 0 orelse IntInf.> (#q2 sa, bestQ)) then
                      findEarIdx (rest, pos + 1, pos, #q2 sa)
                    else findEarIdx (rest, pos + 1, bestIdx, bestQ)
              val earPos = findEarIdx (segs, 0, ~1, im1)
              val () =
                if earPos < 0 then
                  MathError.raiseError (MathError.Domain, "CongSubgrp.fromFareySymbol",
                    "failed to triangulate Farey polygon")
                else ()
              fun splitAt (0, sa :: sb :: rest, acc) = (List.rev acc, sa, sb, rest)
                | splitAt (k, x :: xs, acc) = splitAt (k - 1, xs, x :: acc)
                | splitAt _ = MathError.raiseError (MathError.Domain, "CongSubgrp.fromFareySymbol", "internal split")
              val (prefix, sa, sb, suffix) = splitAt (earPos, segs, [])
              (* The new chord replaces (sa, sb) by (p1(sa)/q1(sa) -> p2(sb)/q2(sb)) with matrix mChord.
                 The triangle below mChord has 3 cosets:
                   ca = mChord (faces the chord interior!),
                   cb = mChord * R (faces sa!),
                   cc = mChord * R^2 (faces sb!)! *)
              val mChord = mkEdgeMat (#p1 sa, #q1 sa, #p2 sb, #q2 sb)
              val ca = numCosets
              val cb = numCosets + 1
              val cc = numCosets + 2
              val cA = mChord
              val cB = matMul (mChord, matR)
              val cC = matMul (mChord, matRInv)
              val sLinks1 =
                case #src sa of
                  OrigEdge ei => (Array.update (edgeInCoset, ei, cb); sLinks)
                | InternalSide cExt => (cb, cExt, 0) :: (cExt, cb, 0) :: sLinks
              val sLinks2 =
                case #src sb of
                  OrigEdge ei => (Array.update (edgeInCoset, ei, cc); sLinks1)
                | InternalSide cExt => (cc, cExt, 0) :: (cExt, cc, 0) :: sLinks1
              val rLinks' = (ca, cb, 0) :: (cb, cc, 0) :: (cc, ca, 0) :: rLinks
              val chordSeg : seg = {
                p1 = #p1 sa, q1 = #q1 sa, p2 = #p2 sb, q2 = #q2 sb,
                src = InternalSide ca
              }
            in
              triangulate (prefix @ (chordSeg :: suffix), ncCheck (numCosets + 3),
                cC :: cB :: cA :: cosetsRev, sLinks2, rLinks')
            end
      and ncCheck n =
        if n > maxIndexBudget then
          MathError.raiseError (MathError.Budget, "CongSubgrp.fromFareySymbol", "index exceeds budget")
        else n

      val initSegs = List.tabulate (nLabels, fn i =>
        let
          val (p1, q1) = Vector.sub (pairs, i)
          val (p2, q2) = Vector.sub (pairs, i + 1)
        in
          {p1 = p1, q1 = q1, p2 = p2, q2 = q2, src = OrigEdge i}
        end)

      val (nc0, cosetsRev0, sLinks0, rLinks0) = triangulate (initSegs, 0, [], [], [])

      (* Now process every original Farey edge's side-pairing label *)
      val edgeGenIdx = Array.array (nLabels, 0)
      fun processEdges (i, nc, cRev, sL, rL, closedAcc, gRev, oRev) =
        if i >= nLabels then (nc, cRev, sL, rL, closedAcc, gRev, oRev)
        else
          let
            val (p1, q1) = Vector.sub (pairs, i)
            val (p2, q2) = Vector.sub (pairs, i + 1)
            val mi = mkEdgeMat (p1, q1, p2, q2)
            val miInv = matInv mi
            val lbl = Vector.sub (labels, i)
            val inC = Array.sub (edgeInCoset, i)
          in
            case lbl of
              Even =>
                let
                  val g = matCanon (matMul (mi, matMul (matS, miInv)))
                  val k = List.length gRev + 1
                  val ce : closed_edge = {p1 = p1, q1 = q1, p2 = p2, q2 = q2, mat = mi, label = Even, gen = g}
                in
                  Array.update (edgeGenIdx, i, k);
                  processEdges (i + 1, nc, cRev, (inC, inC, k) :: sL, rL, ce :: closedAcc, g :: gRev, 2 :: oRev)
                end
            | Odd =>
                let
                  val g = matCanon (matMul (mi, matMul (matR, miInv)))
                  val k = List.length gRev + 1
                  val ce : closed_edge = {p1 = p1, q1 = q1, p2 = p2, q2 = q2, mat = mi, label = Odd, gen = g}
                in
                  Array.update (edgeGenIdx, i, k);
                  if inC = ~2 then
                    (* Root Odd coset is coset 0 *)
                    processEdges (i + 1, nc, cRev, sL, (0, 0, k) :: rL, ce :: closedAcc, g :: gRev, 3 :: oRev)
                  else
                    let val newC = nc in
                      processEdges (i + 1, ncCheck (nc + 1), mi :: cRev,
                        (inC, newC, 0) :: (newC, inC, 0) :: sL,
                        (newC, newC, k) :: rL, ce :: closedAcc, g :: gRev, 3 :: oRev)
                    end
                end
            | Free _ =>
                let
                  val j = Array.sub (pairOfEdge, i)
                in
                  if i < j then
                    let
                      val (pj1, qj1) = Vector.sub (pairs, j)
                      val (pj2, qj2) = Vector.sub (pairs, j + 1)
                      val mj = mkEdgeMat (pj1, qj1, pj2, qj2)
                      val gRaw = matMul (mj, matMul (matS, miInv))
                      val () =
                        if isPslId gRaw then
                          MathError.raiseError (MathError.Domain, "CongSubgrp.fromFareySymbol",
                            "Free pairing yields trivial identity matrix")
                        else ()
                      val g = matCanon gRaw
                      val k = List.length gRev + 1
                      val inCj = Array.sub (edgeInCoset, j)
                      val ce : closed_edge = {p1 = p1, q1 = q1, p2 = p2, q2 = q2, mat = mi, label = lbl, gen = g}
                    in
                      Array.update (edgeGenIdx, i, k);
                      Array.update (edgeGenIdx, j, ~k);
                      processEdges (i + 1, nc, cRev,
                        (inC, inCj, ~k) :: (inCj, inC, k) :: sL,
                        rL, ce :: closedAcc, g :: gRev, 0 :: oRev)
                    end
                  else
                    let
                      val (pj1, qj1) = Vector.sub (pairs, j)
                      val (pj2, qj2) = Vector.sub (pairs, j + 1)
                      val mj = mkEdgeMat (pj1, qj1, pj2, qj2)
                      val gPartner = matCanon (matMul (mi, matMul (matS, matInv mj)))
                      val ce : closed_edge = {p1 = p1, q1 = q1, p2 = p2, q2 = q2, mat = mi, label = lbl, gen = matInv gPartner}
                    in
                      processEdges (i + 1, nc, cRev, sL, rL, ce :: closedAcc, gRev, oRev)
                    end
                end
          end

      val (_, cosetsRev1, sLinks1, rLinks1, closed1, gensRev1, ordersRev1) =
        processEdges (0, nc0, cosetsRev0, sLinks0, rLinks0, [], [], [])
      (* Ensure coset 0 is the identity coset by conjugating coset reps by C_0^{-1} if needed!
         Note: cosetsRev1 reversed has C_0 at index 0; since every subgroup coset C_k transforms
         under right multiplication, left-multiplying all C_k by C_0^{-1} and conjugating generators
         by C_0^{-1} preserves the group ONLY if C_0 in G; wait: in triangulation, we want the coset
         containing I to be coset 0! Let's find which coset k has C_k = +/- I (or simply swap coset 0
         with the coset of I? Wait: does I always appear among cosets?
         For Farey polygon covering some coset C_base, C_0 is inside the polygon, so the subgroup
         is actually the stabilizer of the coset of I; let's check if I is in cosetsRev1!
         In fact, we can build the subgroup via buildFromPredicate? NO: a Farey symbol explicitly
         defines the subgroup generated by its side-pairing matrices! And our coset automaton with
         base coset = the coset of I (or conjugated by m_0 = C_0, wait: the side-pairing matrices g_k
         already lie in the subgroup G! Let's check which coset contains I, or shift coset labels so
         base coset has C_base * C_base^{-1} = I -- wait: if I is NOT one of the C_k (e.g. Farey symbol
         shifted by T^5), we just walk C_0^{-1} from coset 0 to find the coset of I? Wait: if we multiply
         C_0 on the right by C_0^{-1}, we land at the coset of I! Let's handle that cleanly below!) *)
      val cosetsRaw = Vector.fromList (List.rev cosetsRev1)
      val indepGens = Vector.fromList (List.rev gensRev1)
      val genOrders = Vector.fromList (List.rev ordersRev1)
      val idx = Vector.length cosetsRaw
      (* Locate coset of I by walking C_0^{-1} from coset 0 using temporary transition tables! *)
      val sArrTmp = Array.array (idx, (~1, 0))
      val () = List.app (fn (u, v, sg) => Array.update (sArrTmp, u, (v, sg))) sLinks1
      val rArrTmp = Array.array (idx, (~1, 0))
      val rInvArrTmp = Array.array (idx, (~1, 0))
      val () = List.app (fn (u, v, sg) =>
        (Array.update (rArrTmp, u, (v, sg));
         Array.update (rInvArrTmp, v, (u, ~sg)))) rLinks1
      fun walkLetterTmp (u : int, ch : int) : int * int =
        if ch = 0 then Array.sub (sArrTmp, u)
        else if ch = 1 then Array.sub (rArrTmp, u)
        else Array.sub (rInvArrTmp, u)
      (* Decompose any SL_2(Z) matrix m into S (0), R (1), R^{-1} (2) *)
      fun sl2ToSR (m0 : mat) : int list =
        let
          fun go (m : mat, acc : int list) : int list =
            let
              val m' = if IntInf.< (#u10 m, i0) then matNeg m else m
              val a = #u00 m'
              val b = #u01 m'
              val c = #u10 m'
            in
              if c = i0 then
                let
                  val k = if a = im1 then IntInf.~ b else b
                  val kInt = IntInf.toInt k
                  (* T = R^{-1} S = [2, 0]; T^{-1} = S R = [0, 1] *)
                  fun repT (0, aL) = aL
                    | repT (n, aL) =
                        if n > 0 then repT (n - 1, 0 :: 2 :: aL)
                        else repT (n + 1, 1 :: 0 :: aL)
                in
                  List.rev (repT (kInt, acc))
                end
              else
                let
                  val q = IntInf.div (a, c)
                  val qInt = IntInf.toInt q
                  (* m' = T^q * S * mNext where mNext = S^{-1} * T^{-q} * m' *)
                  val tNegQ : mat = {u00 = i1, u01 = IntInf.~ q, u10 = i0, u11 = i1}
                  val mNext = matMul (matInv matS, matMul (tNegQ, m'))
                  fun repT (0, aL) = aL
                    | repT (n, aL) =
                        if n > 0 then repT (n - 1, 0 :: 2 :: aL)
                        else repT (n + 1, 1 :: 0 :: aL)
                  val acc' = 0 :: repT (qInt, acc)
                in
                  go (mNext, acc')
                end
            end
        in
          go (m0, [])
        end
      val c0InvLetters = sl2ToSR (matInv (Vector.sub (cosetsRaw, 0)))
      val (idCosetIdx, idWordRev) =
        List.foldl (fn (ch, (u, wRev)) =>
          let val (v, sg) = walkLetterTmp (u, ch) in
            (v, if sg = 0 then wRev else sg :: wRev)
          end) (0, []) c0InvLetters
      (* Now C_0 * C_0^{-1} = I = eval(idWord) * C_{idCosetIdx}, so
         C_{idCosetIdx} = eval(idWord)^{-1} in G! Thus idCosetIdx IS the identity coset G*I!
         Swap coset 0 and idCosetIdx so index 0 is ALWAYS the identity coset G*I! *)
      val swap = fn u =>
        if u = 0 then idCosetIdx else if u = idCosetIdx then 0 else u
      val cosetsFixed =
        if idCosetIdx = 0 then cosetsRaw
        else
          Vector.tabulate (idx, fn i =>
            if i = 0 then matId else Vector.sub (cosetsRaw, swap i))
      val sLinksFixed =
        if idCosetIdx = 0 then sLinks1
        else List.map (fn (u, v, sg) => (swap u, swap v, sg)) sLinks1
      val rLinksFixed =
        if idCosetIdx = 0 then rLinks1
        else List.map (fn (u, v, sg) => (swap u, swap v, sg)) rLinks1
      (* Wait: replacing C_{idCosetIdx} = h^{-1} by I multiplies C_{idCosetIdx} on the left by h!
         So any transition entering idCosetIdx (u -> idCosetIdx with factor f: C_u * x = f * C_{id} = f * h^{-1} * I)
         must multiply f by h^{-1}, and leaving idCosetIdx must multiply by h!
         When C_0 = I (99.9% of cases, including all Farey symbols containing 0 and 1), idWord = [] so h = I!
         If idWord is non-empty, rebuild cleanly using the exact membership predicate generated by the automaton! *)
      val baseRec =
        buildSubgroupRecord ("FareySubgroup", cosetsFixed, sLinksFixed, rLinksFixed,
          closed1, indepGens, genOrders)
    in
      if List.null idWordRev then baseRec
      else
        let
          (* Exact membership in the subgroup generated by side-pairings:
             walking m from idCosetIdx lands back at idCosetIdx! *)
          fun walkOnly (m : mat) : bool =
            if matDet m <> i1 then false
            else
              let
                val endU = List.foldl (fn (ch, u) => #1 (walkLetterTmp (u, ch))) idCosetIdx (sl2ToSR m)
              in
                endU = idCosetIdx
              end
        in
          buildFromPredicate ("FareySubgroup", walkOnly)
        end
    end

  (* ---- Standard congruence subgroup constructors ---- *)

  fun psl2z () : t =
    buildFromPredicate ("PSL_2(Z)", fn m => matDet m = i1)

  fun gamma0 (n : int) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "CongSubgrp.gamma0", "level must be >= 1")
    else if n = 1 then psl2z ()
    else
      let val nInf = IntInf.fromInt n in
        buildFromPredicate ("Gamma_0(" ^ Int.toString n ^ ")", fn m =>
          matDet m = i1 andalso IntInf.mod (#u10 m, nInf) = i0)
      end

  fun gamma1 (n : int) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "CongSubgrp.gamma1", "level must be >= 1")
    else if n = 1 then psl2z ()
    else
      let val nInf = IntInf.fromInt n in
        buildFromPredicate ("Gamma_1(" ^ Int.toString n ^ ")", fn m =>
          if matDet m <> i1 orelse IntInf.mod (#u10 m, nInf) <> i0 then false
          else
            let
              val a = modPos (#u00 m, nInf)
              val d = modPos (#u11 m, nInf)
              val nm1 = IntInf.- (nInf, i1)
            in
              (a = i1 andalso d = i1) orelse (a = nm1 andalso d = nm1)
            end)
      end

  fun gamma (n : int) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "CongSubgrp.gamma", "level must be >= 1")
    else if n = 1 then psl2z ()
    else
      let val nInf = IntInf.fromInt n in
        buildFromPredicate ("Gamma(" ^ Int.toString n ^ ")", fn m =>
          if matDet m <> i1 orelse IntInf.mod (#u10 m, nInf) <> i0 orelse IntInf.mod (#u01 m, nInf) <> i0 then
            false
          else
            let
              val a = modPos (#u00 m, nInf)
              val d = modPos (#u11 m, nInf)
              val nm1 = IntInf.- (nInf, i1)
            in
              (a = i1 andalso d = i1) orelse (a = nm1 andalso d = nm1)
            end)
      end

  fun fromPredicate {name : string, level : int, member : mat -> bool} : t =
    if level < 1 then
      MathError.raiseError (MathError.Domain, "CongSubgrp.fromPredicate", "level must be >= 1")
    else
      buildFromPredicate (name, fn m => matDet m = i1 andalso (member m orelse member (matNeg m)))

  (* ---- Fast Schreier-Farey Automaton Walker (with O(1) T^q compression!) ---- *)

  (* Walk arbitrary SL_2(Z) matrix m from coset 0, returning (endCoset, compressedWord)
     such that m = evalWord(g, compressedWord) * coset[endCoset] (mod +/- I). *)
  fun walkMatrix (g : t, m0 : mat) : int * word =
    let
      val orders = #genOrders g
      val sTrans = #sTrans g
      val tTrans = #tTrans g
      val cycLen = #cosetCycleLen g
      val cycWord = #cosetCycleWord g

      fun stepS (u : int, wAcc : word) : int * word =
        let val (v, sg) = Vector.sub (sTrans, u) in
          if sg = 0 then (v, wAcc)
          else
            let val stepW = if sg > 0 then [(sg - 1, 1)] else [(~sg - 1, ~1)] in
              (v, appendWords (orders, wAcc, stepW))
            end
        end

      fun stepSingleT (u : int, wAcc : word) : int * word =
        let val (v, raw) = Vector.sub (tTrans, u) in
          (v, appendWords (orders, wAcc, normalizeRawWord (orders, raw)))
        end

      (* Walk T^q for arbitrary signed IntInf q in O(width + log|q|) *)
      fun stepTPow (u : int, q : IntInf.int, wAcc : word) : int * word =
        if q = i0 then (u, wAcc)
        else
          let
            val width = Vector.sub (cycLen, u)
            val wInf = IntInf.fromInt width
            val fullCycles = IntInf.div (q, wInf)
            val rem = IntInf.toInt (IntInf.- (q, IntInf.* (fullCycles, wInf)))
            val cycW = Vector.sub (cycWord, u)
            val fullInt =
              IntInf.toInt fullCycles
              handle Overflow =>
                MathError.raiseError (MathError.Budget, "CongSubgrp.wordDecomposition",
                  "translation exponent exceeds machine integer range")
            val wAfterCycles =
              if fullInt = 0 then wAcc
              else appendWords (orders, wAcc, powWord (orders, cycW, fullInt))
            fun doRem (0, cur, w) = (cur, w)
              | doRem (r, cur, w) =
                  let val (nxt, w') = stepSingleT (cur, w) in
                    doRem (r - 1, nxt, w')
                  end
          in
            doRem (rem, u, wAfterCycles)
          end

      (* Euclidean decomposition: m = T^{q_1} * S * T^{q_2} * S * ... * T^{q_k} (mod +/- I) *)
      fun euclidSteps (m : mat, acc : (IntInf.int * bool) list) : (IntInf.int * bool) list =
        let
          val m' = if IntInf.< (#u10 m, i0) then matNeg m else m
          val a = #u00 m'
          val b = #u01 m'
          val c = #u10 m'
        in
          if c = i0 then
            let val k = if a = im1 then IntInf.~ b else b in
              List.rev ((k, false) :: acc)
            end
          else
            let
              val q = IntInf.div (a, c)
              val tNegQ : mat = {u00 = i1, u01 = IntInf.~ q, u10 = i0, u11 = i1}
              val mNext = matMul (matInv matS, matMul (tNegQ, m'))
            in
              euclidSteps (mNext, (q, true) :: acc)
            end
        end

      val steps = euclidSteps (m0, [])
    in
      List.foldl (fn ((q, hasS), (u, w)) =>
        let val (u1, w1) = stepTPow (u, q, w) in
          if hasS then stepS (u1, w1) else (u1, w1)
        end) (0, []) steps
    end

  fun member (g : t, m : mat) : bool =
    if matDet m <> i1 then false
    else #1 (walkMatrix (g, m)) = 0

  fun wordDecomposition (g : t, m : mat) : word =
    if matDet m <> i1 then
      MathError.raiseError (MathError.Domain, "CongSubgrp.wordDecomposition", "matrix is not in SL_2(Z)")
    else
      let val (endU, w) = walkMatrix (g, m) in
        if endU <> 0 then
          MathError.raiseError (MathError.Domain, "CongSubgrp.wordDecomposition",
            "matrix does not belong to subgroup")
        else w
      end

  fun evalWord (g : t, w : word) : mat =
    let
      val gens = #indepGens g
      val nG = Vector.length gens
    in
      List.foldl (fn ((idx0, e), acc) =>
        if idx0 < 0 orelse idx0 >= nG then
          MathError.raiseError (MathError.Domain, "CongSubgrp.evalWord", "generator index out of range")
        else matMul (acc, matPow (Vector.sub (gens, idx0), e))) matId w
    end

  fun intersect (g1 : t, g2 : t) : t =
    buildFromPredicate (#nameStr g1 ^ " cap " ^ #nameStr g2, fn m =>
      member (g1, m) andalso member (g2, m))

  (* ---- Accessors, cusps, and subgroup comparisons ---- *)

  fun name (g : t) : string = #nameStr g
  fun level (g : t) : int = #wohlfahrtLevel g
  fun index (g : t) : int = #idx g
  fun cusps (g : t) : cusp_info list = #cuspList g
  fun numCusps (g : t) : int = List.length (#cuspList g)
  fun ellipticPoints (g : t) : {nu2 : int, nu3 : int} = {nu2 = #nu2Count g, nu3 = #nu3Count g}
  fun ellipticReps (g : t) : {order2 : domain_vertex list, order3 : domain_vertex list} =
    {order2 = #ell2Reps g, order3 = #ell3Reps g}
  fun genus (g : t) : int = #genusVal g
  fun fareySymbol (g : t) : farey_symbol = #farey g
  fun generators (g : t) : mat list = Vector.foldr op:: [] (#indepGens g)
  fun fundamentalDomain (g : t) : domain_vertex list = #domainVerts g
  fun cosetReps (g : t) : mat vector = #cosets g

  (* Build m in SL_2(Z) with m(oo) = c *)
  fun sl2ForCusp (cOpt : Rational.t option) : mat =
    case cOpt of
      NONE => matId
    | SOME r =>
        let
          val p = Rational.num r
          val q = Rational.den r
          val {g, u, v} = FactorInt.gcdExt (p, q)
          val _ =
            if g <> i1 then
              MathError.raiseError (MathError.Domain, "CongSubgrp.sl2ForCusp", "non-coprime fraction")
            else ()
        in
          (* p*u + q*v = 1 => det([p, -v; q, u]) = p*u + q*v = 1 *)
          {u00 = p, u01 = IntInf.~ v, u10 = q, u11 = u}
        end

  fun cuspWidth (g : t, cOpt : Rational.t option) : int =
    let
      val m = sl2ForCusp cOpt
      val (u, _) = walkMatrix (g, m)
    in
      Vector.sub (#cosetCycleLen g, u)
    end

  fun cuspEquivalent (g : t, c1 : Rational.t option, c2 : Rational.t option) : mat option =
    let
      val m1 = sl2ForCusp c1
      val m2 = sl2ForCusp c2
      val (u1, w1) = walkMatrix (g, m1) (* m1 = g1 * C_{u1} *)
      val (u2, w2) = walkMatrix (g, m2) (* m2 = g2 * C_{u2} *)
    in
      if Vector.sub (#cosetCuspId g, u1) <> Vector.sub (#cosetCuspId g, u2) then NONE
      else
        let
          (* Walk T from u1 until reaching u2: C_{u1} * T^k = h * C_{u2} *)
          val orders = #genOrders g
          val tTrans = #tTrans g
          fun findT (cur, accW) =
            if cur = u2 then accW
            else
              let val (nxt, raw) = Vector.sub (tTrans, cur) in
                findT (nxt, appendWords (orders, accW, normalizeRawWord (orders, raw)))
              end
          val wH = findT (u1, [])
          val g1 = evalWord (g, w1)
          val g2 = evalWord (g, w2)
          val h = evalWord (g, wH)
          (* m1 * T^k * m2^{-1} = g1 * C_{u1} * T^k * C_{u2}^{-1} * g2^{-1} = g1 * h * g2^{-1} maps c2 -> c1!
             So its inverse g2 * h^{-1} * g1^{-1} in G maps c1 -> c2! *)
          val mapMat = matCanon (matMul (g2, matMul (matInv h, matInv g1)))
        in
          SOME mapMat
        end
    end

  fun isSubgroup (g1 : t, g2 : t) : bool =
    List.all (fn gen => member (g2, gen)) (generators g1)

  fun equal (g1 : t, g2 : t) : bool =
    index g1 = index g2 andalso isSubgroup (g1, g2)
end
