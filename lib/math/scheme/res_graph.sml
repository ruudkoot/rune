(* Embedded desingularization of plane curve singularities, dual resolution
   graphs, intersection matrices, and Eisenbud-Neumann splice diagrams
   (Magma V2.30 Chapter H125).

   Combines iterated two-chart quadratic point blowups over `AlgClosure` with
   `NewtonPoly` Puiseux branch analysis, Castelnuovo (-1)-curve contraction,
   Hirzebruch-Jung toric Newton polygon resolution, and Eisenbud-Neumann
   splice diagrams with complementary sub-determinant edge weights.

   Implements: RES_GRAPH where type 'a curve = 'a AlgCurve.curve *)

structure ResGraph :> RES_GRAPH where type 'a curve = 'a AlgCurve.curve =
struct
  structure E = MathError
  structure R = Rational
  structure AC = AlgClosure
  structure MP = MPoly
  structure NP = NewtonPoly
  structure PS = PuiseuxSeries
  structure IM = IntMat

  (* ---- Types ---- *)

  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  (* Algebraic plane curve handle unified with `AlgCurve.curve`. *)
  type 'a curve = 'a AlgCurve.curve

  type res_vertex = {
    id : int,
    selfIntersection : int,
    multiplicity : int,
    canonicalMult : int,
    strictBranches : int,
    blowupLevel : int
  }

  type res_edge = {
    src : int,
    dst : int,
    weight : int
  }

  type res_graph = {
    verts : res_vertex vector,
    edgeList : res_edge list
  }

  type splice_vertex = {
    id : int,
    isNode : bool,
    isArrowhead : bool,
    multiplicity : int
  }

  type splice_edge = {
    src : int,
    dst : int,
    nearWeight : int,
    farWeight : int
  }

  type splice_diagram = {
    verts : splice_vertex vector,
    edgeList : splice_edge list
  }

  type 'k puiseux_summary = {
    branches : 'k NP.puiseux_branch list,
    deltaInvariant : int,
    milnorNumber : int,
    branchIntersectionMat : IM.t
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  (* ---- Small Integer & Budget Helpers ---- *)

  fun validateBudget (bdg : budget, oper : string) : unit =
    if #maxAmbientDim bdg < 0 orelse #maxDegree bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxBlowupSteps bdg < 0 orelse #maxTwistRange bdg < 0
       orelse #maxPoints bdg < 0 orelse #maxPrecisionBits bdg < 0
       orelse #maxQuadratureNodes bdg < 0 orelse #maxFanCones bdg < 0
    then
      E.raiseError (E.Domain, oper, "scheme budget contains a negative field")
    else ()

  fun gcdInt (a : int, b : int) : int =
    let
      fun go (x, y) = if y = 0 then x else go (y, x mod y)
    in
      go (Int.abs a, Int.abs b)
    end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = z0 then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun extGcdInf (a0 : IntInf.int, b0 : IntInf.int) : IntInf.int * IntInf.int * IntInf.int =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = z0 then (r0, s0, t0)
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)), t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val (g, s, t) = go (a0, b0, z1, z0, z0, z1)
    in
      if IntInf.< (g, z0) then (IntInf.~ g, IntInf.~ s, IntInf.~ t) else (g, s, t)
    end

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], bs) = bs
        | merge (as0, []) = as0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun msort [] = []
        | msort [a] = [a]
        | msort ys =
            let val (l, r) = split ys in merge (msort l, msort r) end
    in
      msort xs
    end

  fun normEdge (e : res_edge) : res_edge =
    if #src e <= #dst e then e
    else {src = #dst e, dst = #src e, weight = #weight e}

  fun cmpResEdge (e1 : res_edge, e2 : res_edge) : order =
    case Int.compare (#src e1, #src e2) of
      EQUAL => Int.compare (#dst e1, #dst e2)
    | ord => ord

  (* ---- Graph Construction, Validation & Basic Accessors ---- *)

  fun fromGraphData {vertices = vs0 : res_vertex list, edges = es0 : res_edge list} : res_graph =
    let
      val oper = "ResGraph.fromGraphData"
      val sortedVs = sortBy (fn (a, b) => Int.compare (#id a, #id b)) vs0
      val n = List.length sortedVs
      fun checkVerts ([], _) = ()
        | checkVerts (v :: rest, idx) =
            if #id v <> idx then
              E.raiseError (E.Domain, oper, "vertex ids must be 0..n-1 without gaps or duplicates")
            else if #selfIntersection v >= 0 then
              E.raiseError (E.Domain, oper, "self-intersection must be strictly negative")
            else if #multiplicity v < 1 then
              E.raiseError (E.Domain, oper, "vertex multiplicity must be >= 1")
            else if #strictBranches v < 0 then
              E.raiseError (E.Domain, oper, "strictBranches must be >= 0")
            else
              checkVerts (rest, idx + 1)
      val () = checkVerts (sortedVs, 0)
      val normEs =
        List.map (fn e =>
          if #src e < 0 orelse #src e >= n orelse #dst e < 0 orelse #dst e >= n then
            E.raiseError (E.Domain, oper, "edge endpoint out of range")
          else if #src e = #dst e then
            E.raiseError (E.Domain, oper, "self-loop edges are not allowed")
          else if #weight e < 1 then
            E.raiseError (E.Domain, oper, "edge weight must be >= 1")
          else
            normEdge e) es0
      val sortedEs = sortBy cmpResEdge normEs
      fun checkNoDups [] = ()
        | checkNoDups [_] = ()
        | checkNoDups (e1 :: e2 :: rest) =
            if #src e1 = #src e2 andalso #dst e1 = #dst e2 then
              E.raiseError (E.Domain, oper, "duplicate edge in resolution graph")
            else
              checkNoDups (e2 :: rest)
      val () = checkNoDups sortedEs
    in
      {verts = Vector.fromList sortedVs, edgeList = sortedEs}
    end

  fun vertices (g : res_graph) : res_vertex list =
    Vector.foldr (op ::) [] (#verts g)

  fun edges (g : res_graph) : res_edge list = #edgeList g

  fun numVertices (g : res_graph) : int = Vector.length (#verts g)

  fun selfIntersections (g : res_graph) : int vector =
    Vector.map #selfIntersection (#verts g)

  fun multiplicities (g : res_graph) : int vector =
    Vector.map #multiplicity (#verts g)

  fun canonicalMultiplicities (g : res_graph) : int vector =
    Vector.map #canonicalMult (#verts g)

  fun intersectionMatrix (g : res_graph) : IM.t =
    let
      val n = numVertices g
      val rows = Array.tabulate (n, fn i =>
        Array.tabulate (n, fn j =>
          if i = j then IntInf.fromInt (#selfIntersection (Vector.sub (#verts g, i)))
          else z0))
      val () =
        List.app (fn e =>
          let
            val w = IntInf.fromInt (#weight e)
            val u = #src e
            val v = #dst e
          in
            Array.update (Array.sub (rows, u), v, w);
            Array.update (Array.sub (rows, v), u, w)
          end) (#edgeList g)
    in
      IM.fromRows (Vector.tabulate (n, fn i => Array.vector (Array.sub (rows, i))))
    end

  fun cartanDeterminant (g : res_graph) : IntInf.int =
    if numVertices g = 0 then z1
    else IM.det (IM.neg (intersectionMatrix g))

  fun numBranches (g : res_graph) : int =
    Vector.foldl (fn (v, acc) => acc + #strictBranches v) 0 (#verts g)

  (* Build adjacency list: adj[u] = list of (v, weight) *)
  fun buildAdj (g : res_graph) : (int * int) list vector =
    let
      val n = numVertices g
      val arr = Array.array (n, [])
      val () =
        List.app (fn e =>
          let
            val u = #src e
            val v = #dst e
            val w = #weight e
          in
            Array.update (arr, u, (v, w) :: Array.sub (arr, u));
            Array.update (arr, v, (u, w) :: Array.sub (arr, v))
          end) (#edgeList g)
    in
      Array.vector arr
    end

  fun isTree (n : int, es : res_edge list) : bool =
    if n = 0 then null es
    else if List.length es <> n - 1 then false
    else
      let
        val adj = Array.array (n, [])
        val () =
          List.app (fn e =>
            (Array.update (adj, #src e, #dst e :: Array.sub (adj, #src e));
             Array.update (adj, #dst e, #src e :: Array.sub (adj, #dst e)))) es
        val vis = Array.array (n, false)
        fun dfs u =
          if Array.sub (vis, u) then 0
          else
            (Array.update (vis, u, true);
             List.foldl (fn (w, acc) => acc + dfs w) 1 (Array.sub (adj, u)))
      in
        dfs 0 = n
      end

  fun isNegativeDefinite (g : res_graph) : bool =
    let
      val n = numVertices g
    in
      if n = 0 then true
      else
        let
          val negM = IM.neg (intersectionMatrix g)
          (* Sylvester's criterion on -M: all leading principal minors > 0 *)
          fun checkK k =
            if k > n then true
            else
              let
                val subM = IM.tabulate (k, k, fn (i, j) => IM.sub (negM, i, j))
              in
                if IntInf.> (IM.det subM, z0) then checkK (k + 1) else false
              end
        in
          checkK 1
        end
    end

  fun isNormalCrossings (g : res_graph) : bool =
    isTree (numVertices g, #edgeList g)
    andalso List.all (fn e => #weight e = 1) (#edgeList g)
    andalso Vector.foldl (fn (v, acc) => acc andalso #selfIntersection v <= ~1) true (#verts g)

  (* A'Campo's exact formula for reduced plane curve resolution graphs:
     1 - mu = sum_i m_i * (2 - valency_total(E_i))
     where valency_total(E_i) = (sum_{e incident to i} weight(e)) + strictBranches(i).
     Equivalently 2 * delta = r - sum_i m_i * (2 - valency_total(E_i)). *)
  fun deltaInvariant (g : res_graph) : int =
    let
      val n = numVertices g
      val r = numBranches g
    in
      if n = 0 orelse r = 0 then 0
      else
        let
          val adj = buildAdj g
          fun valency i =
            let
              val excDeg = List.foldl (fn ((_, w), acc) => acc + w) 0 (Vector.sub (adj, i))
            in
              excDeg + #strictBranches (Vector.sub (#verts g, i))
            end
          fun sumTerm (i, acc) =
            if i >= n then acc
            else
              let
                val m = #multiplicity (Vector.sub (#verts g, i))
                val v = valency i
              in
                sumTerm (i + 1, acc + m * (2 - v))
              end
          val twoDelta = r - sumTerm (0, 0)
        in
          if twoDelta <= 0 then 0 else twoDelta div 2
        end
    end

  fun milnorNumber (g : res_graph) : int =
    let
      val r = numBranches g
    in
      if r = 0 then 0
      else 2 * deltaInvariant g - r + 1
    end

  (* ---- Minimality & Castelnuovo (-1)-Curve Contraction ---- *)

  fun findContractibleVertex (g : res_graph) : int option =
    let
      val n = numVertices g
      val adj = buildAdj g
      fun canContract i =
        let
          val v = Vector.sub (#verts g, i)
          val nbrs = Vector.sub (adj, i)
          val numNbrs = List.length nbrs
          val allWeightOne = List.all (fn (_, w) => w = 1) nbrs
          val s = #strictBranches v
          val nbrsNotAdj =
            case nbrs of
              [(u1, _), (u2, _)] =>
                not (List.exists (fn (w, _) => w = u2) (Vector.sub (adj, u1)))
            | _ => true
          val nbrsSafeSelf =
            List.all (fn (u, _) => #selfIntersection (Vector.sub (#verts g, u)) <= ~2) nbrs
        in
          #selfIntersection v = ~1
          andalso allWeightOne
          andalso s <= 1
          andalso numNbrs >= 1
          andalso numNbrs + s <= 2
          andalso nbrsNotAdj
          andalso nbrsSafeSelf
        end
      fun scan i =
        if i >= n then NONE
        else if canContract i then SOME i
        else scan (i + 1)
    in
      scan 0
    end

  fun isMinimal (g : res_graph) : bool =
    case findContractibleVertex g of
      NONE => true
    | SOME _ => false

  fun contractOnce (g : res_graph, target : int) : res_graph =
    let
      val n = numVertices g
      val adj = buildAdj g
      val vTarget = Vector.sub (#verts g, target)
      val nbrs = List.map #1 (Vector.sub (adj, target))
      val sTarget = #strictBranches vTarget
      fun remapId i = if i < target then i else i - 1
      fun isNbr i = List.exists (fn u => u = i) nbrs
      val newVerts =
        let
          fun build (i, acc) =
            if i >= n then List.rev acc
            else if i = target then build (i + 1, acc)
            else
              let
                val v = Vector.sub (#verts g, i)
                val newSelf = if isNbr i then #selfIntersection v + 1 else #selfIntersection v
                val newStrict =
                  if sTarget > 0 andalso isNbr i then #strictBranches v + sTarget
                  else #strictBranches v
                val v' = {
                  id = remapId i,
                  selfIntersection = newSelf,
                  multiplicity = #multiplicity v,
                  canonicalMult = #canonicalMult v,
                  strictBranches = newStrict,
                  blowupLevel = #blowupLevel v
                }
              in
                build (i + 1, v' :: acc)
              end
        in
          build (0, [])
        end
      val keptEdges =
        List.mapPartial (fn e =>
          if #src e = target orelse #dst e = target then NONE
          else SOME (normEdge {src = remapId (#src e), dst = remapId (#dst e), weight = #weight e}))
          (#edgeList g)
      val addedEdges =
        case nbrs of
          [u1, u2] => [normEdge {src = remapId u1, dst = remapId u2, weight = 1}]
        | _ => []
    in
      fromGraphData {vertices = newVerts, edges = addedEdges @ keptEdges}
    end

  fun makeMinimal (g : res_graph) : res_graph =
    case findContractibleVertex g of
      NONE => g
    | SOME idx => makeMinimal (contractOnce (g, idx))

  (* ---- Combinatorial Blowup & Graph Operations ---- *)

  fun maxBlowupLevel (g : res_graph) : int =
    Vector.foldl (fn (v, acc) => Int.max (acc, #blowupLevel v)) 0 (#verts g)

  fun blowupVertex (g : res_graph, vId : int) : res_graph =
    let
      val n = numVertices g
    in
      if vId < 0 orelse vId >= n then
        E.raiseError (E.Domain, "ResGraph.blowupVertex", "vertex id out of range")
      else
        let
          val vOld = Vector.sub (#verts g, vId)
          val updated =
            Vector.foldri (fn (i, v, acc) =>
              if i = vId then
                {id = #id v,
                 selfIntersection = #selfIntersection v - 1,
                 multiplicity = #multiplicity v,
                 canonicalMult = #canonicalMult v,
                 strictBranches = #strictBranches v,
                 blowupLevel = #blowupLevel v} :: acc
              else v :: acc) [] (#verts g)
          val newV = {
            id = n,
            selfIntersection = ~1,
            multiplicity = #multiplicity vOld,
            canonicalMult = #canonicalMult vOld + 1,
            strictBranches = 0,
            blowupLevel = maxBlowupLevel g + 1
          }
          val newE = {src = vId, dst = n, weight = 1}
        in
          fromGraphData {vertices = updated @ [newV], edges = newE :: #edgeList g}
        end
    end

  fun blowupEdge (g : res_graph, srcId : int, dstId : int) : res_graph =
    let
      val n = numVertices g
      val (u, v) = if srcId <= dstId then (srcId, dstId) else (dstId, srcId)
      fun findAndRemove ([], _) = NONE
        | findAndRemove (e :: rest, acc) =
            if #src e = u andalso #dst e = v then SOME (e, List.revAppend (acc, rest))
            else findAndRemove (rest, e :: acc)
    in
      if u < 0 orelse v >= n orelse u = v then
        E.raiseError (E.Domain, "ResGraph.blowupEdge", "edge endpoints out of range")
      else
        case findAndRemove (#edgeList g, []) of
          NONE => E.raiseError (E.Domain, "ResGraph.blowupEdge", "specified edge does not exist")
        | SOME (eOld, remEdges) =>
            let
              val vu = Vector.sub (#verts g, u)
              val vv = Vector.sub (#verts g, v)
              val updated =
                Vector.foldri (fn (i, vr, acc) =>
                  if i = u orelse i = v then
                    {id = #id vr,
                     selfIntersection = #selfIntersection vr - 1,
                     multiplicity = #multiplicity vr,
                     canonicalMult = #canonicalMult vr,
                     strictBranches = #strictBranches vr,
                     blowupLevel = #blowupLevel vr} :: acc
                  else vr :: acc) [] (#verts g)
              val newV = {
                id = n,
                selfIntersection = ~1,
                multiplicity = #multiplicity vu + #multiplicity vv,
                canonicalMult = #canonicalMult vu + #canonicalMult vv + 1,
                strictBranches = 0,
                blowupLevel = maxBlowupLevel g + 1
              }
              val w = #weight eOld
              val newEs = [{src = u, dst = n, weight = w}, {src = v, dst = n, weight = w}] @ remEdges
            in
              fromGraphData {vertices = updated @ [newV], edges = newEs}
            end
    end

  fun connectGraphs (g1 : res_graph, g2 : res_graph, v1 : int, v2 : int) : res_graph =
    let
      val n1 = numVertices g1
      val n2 = numVertices g2
    in
      if v1 < 0 orelse v1 >= n1 orelse v2 < 0 orelse v2 >= n2 then
        E.raiseError (E.Domain, "ResGraph.connectGraphs", "vertex index out of range")
      else
        let
          val vs1 = vertices g1
          val vs2 =
            List.map (fn v =>
              {id = #id v + n1,
               selfIntersection = #selfIntersection v,
               multiplicity = #multiplicity v,
               canonicalMult = #canonicalMult v,
               strictBranches = #strictBranches v,
               blowupLevel = #blowupLevel v}) (vertices g2)
          val es2 =
            List.map (fn e =>
              {src = #src e + n1, dst = #dst e + n1, weight = #weight e}) (#edgeList g2)
          val bridge = {src = v1, dst = n1 + v2, weight = 1}
        in
          fromGraphData {vertices = vs1 @ vs2, edges = bridge :: (#edgeList g1 @ es2)}
        end
    end

  fun equalVertex (a : res_vertex, b : res_vertex) : bool =
    #id a = #id b
    andalso #selfIntersection a = #selfIntersection b
    andalso #multiplicity a = #multiplicity b
    andalso #canonicalMult a = #canonicalMult b
    andalso #strictBranches a = #strictBranches b
    andalso #blowupLevel a = #blowupLevel b

  fun equalEdge (a : res_edge, b : res_edge) : bool =
    #src a = #src b andalso #dst a = #dst b andalso #weight a = #weight b

  fun equal (g1 : res_graph, g2 : res_graph) : bool =
    numVertices g1 = numVertices g2
    andalso List.length (#edgeList g1) = List.length (#edgeList g2)
    andalso ListPair.all equalVertex (vertices g1, vertices g2)
    andalso ListPair.all equalEdge (#edgeList g1, #edgeList g2)

  fun intToAscii (n : int) : string =
    if n < 0 then "-" ^ Int.toString (Int.~ n) else Int.toString n

  fun toString (g : res_graph) : string =
    let
      val vStrs =
        List.map (fn v =>
          "E" ^ Int.toString (#id v)
          ^ "(s2=" ^ intToAscii (#selfIntersection v)
          ^ ",m=" ^ Int.toString (#multiplicity v)
          ^ ",k=" ^ Int.toString (#canonicalMult v)
          ^ ",br=" ^ Int.toString (#strictBranches v) ^ ")") (vertices g)
      val eStrs =
        List.map (fn e =>
          "E" ^ Int.toString (#src e) ^ "--" ^ Int.toString (#weight e)
          ^ "--E" ^ Int.toString (#dst e)) (#edgeList g)
    in
      "ResGraph[V={" ^ String.concatWith ", " vStrs
      ^ "}, E={" ^ String.concatWith ", " eStrs
      ^ "}, delta=" ^ Int.toString (deltaInvariant g)
      ^ ", mu=" ^ Int.toString (milnorNumber g) ^ "]"
    end

  (* ---- Bivariate Polynomial Arithmetic Over AlgClosure (for Iterated Blowups) ---- *)

  (* Sparse list of ((ix, iy), coeff) sorted strictly by (ix, iy). *)
  type 'a bpoly = ((int * int) * 'a AC.elt) list

  fun cmpPair ((x1 : int, y1 : int), (x2 : int, y2 : int)) : order =
    case Int.compare (x1, x2) of
      EQUAL => Int.compare (y1, y2)
    | ord => ord

  fun normalizeBPoly (ac0 : 'a AC.closure, terms : 'a bpoly) : 'a AC.closure * 'a bpoly =
    let
      val sorted = sortBy (fn ((p1, _), (p2, _)) => cmpPair (p1, p2)) terms
      fun combine ([], ac, acc) = (ac, List.rev acc)
        | combine ([(p, c)], ac, acc) =
            let val (ac1, z) = AC.isZero (ac, c) in
              if z then (ac1, List.rev acc) else (ac1, List.rev ((p, c) :: acc))
            end
        | combine ((p1, c1) :: (p2, c2) :: rest, ac, acc) =
            if p1 = p2 then
              combine ((p1, AC.add (ac, c1, c2)) :: rest, ac, acc)
            else
              let val (ac1, z) = AC.isZero (ac, c1) in
                if z then combine ((p2, c2) :: rest, ac1, acc)
                else combine ((p2, c2) :: rest, ac1, (p1, c1) :: acc)
              end
    in
      combine (sorted, ac0, [])
    end

  fun bpolyMult (f : 'a bpoly) : int =
    case f of
      [] => ~1
    | ((x0, y0), _) :: rest =>
        List.foldl (fn (((ix, iy), _), m) => Int.min (m, ix + iy)) (x0 + y0) rest

  fun bpolyCoeff (ac : 'a AC.closure, f : 'a bpoly, tx : int, ty : int) : 'a AC.elt =
    let
      fun find [] = AC.zero ac
        | find (((ix, iy), c) :: rest) =
            if ix = tx andalso iy = ty then c else find rest
    in
      find f
    end

  (* Chart 1: x = u, y = u * v, divided by u^m. *)
  fun blowupChart1 (ac : 'a AC.closure, f : 'a bpoly, m : int) : 'a AC.closure * 'a bpoly =
    let
      val mapped = List.map (fn (((ix, iy), c)) => ((ix + iy - m, iy), c)) f
    in
      normalizeBPoly (ac, mapped)
    end

  (* Chart 2: x = u * v, y = v, divided by v^m. *)
  fun blowupChart2 (ac : 'a AC.closure, f : 'a bpoly, m : int) : 'a AC.closure * 'a bpoly =
    let
      val mapped = List.map (fn (((ix, iy), c)) => ((ix, ix + iy - m), c)) f
    in
      normalizeBPoly (ac, mapped)
    end

  (* Binomial coefficients table up to deg. *)
  fun binomTable (maxD : int) : IntInf.int vector vector =
    let
      val arr = Array.array (maxD + 1, Vector.fromList [])
      fun fill n =
        if n > maxD then ()
        else
          let
            val row = Vector.tabulate (n + 1, fn k =>
              if k = 0 orelse k = n then z1
              else
                let val prev = Array.sub (arr, n - 1) in
                  IntInf.+ (Vector.sub (prev, k - 1), Vector.sub (prev, k))
                end)
          in
            Array.update (arr, n, row);
            fill (n + 1)
          end
      val () = fill 0
    in
      Array.vector arr
    end

  (* Shift v -> v + r in f(u, v) over AlgClosure. *)
  fun shiftY (ac0 : 'a AC.closure, f : 'a bpoly, r : 'a AC.elt) : 'a AC.closure * 'a bpoly =
    let
      val (ac1, rIsZero) = AC.isZero (ac0, r)
    in
      if rIsZero then (ac1, f)
      else
        let
          val maxY = List.foldl (fn (((_, iy), _), m) => Int.max (m, iy)) 0 f
          val binoms = binomTable maxY
          val baseR = #ring (AC.baseField ac1)
          val rPows =
            let
              val arr = Array.array (maxY + 1, AC.one ac1)
              fun fill k =
                if k > maxY then ()
                else (Array.update (arr, k, AC.mul (ac1, Array.sub (arr, k - 1), r)); fill (k + 1))
              val () = if maxY >= 1 then fill 1 else ()
            in
              Array.vector arr
            end
          fun expandTerm (((ix, iy), c), acc) =
            let
              val bRow = Vector.sub (binoms, iy)
              fun loop (k, a) =
                if k > iy then a
                else
                  let
                    val bk = AC.fromBase (ac1, #fromInt baseR (Vector.sub (bRow, k)))
                    val pk = Vector.sub (rPows, iy - k)
                    val coeff = AC.mul (ac1, c, AC.mul (ac1, bk, pk))
                  in
                    loop (k + 1, ((ix, k), coeff) :: a)
                  end
            in
              loop (0, acc)
            end
          val rawTerms = List.foldl expandTerm [] f
        in
          normalizeBPoly (ac1, rawTerms)
        end
    end

  (* Extract univariate polynomial h(v) = f(0, v) as ascending vector over AlgClosure. *)
  fun restrictUZero (ac : 'a AC.closure, f : 'a bpoly) : 'a AC.elt vector =
    let
      val uZero = List.filter (fn (((ix, _), _)) => ix = 0) f
    in
      case uZero of
        [] => Vector.fromList []
      | _ =>
          let
            val maxY = List.foldl (fn (((_, iy), _), m) => Int.max (m, iy)) 0 uZero
            val arr = Array.array (maxY + 1, AC.zero ac)
            val () = List.app (fn (((_, iy), c)) => Array.update (arr, iy, c)) uZero
          in
            Array.vector arr
          end
    end

  (* Trim trailing zeros of univariate polynomial vector over AlgClosure. *)
  fun trimUniAc (ac0 : 'a AC.closure, v : 'a AC.elt vector) : 'a AC.closure * 'a AC.elt vector =
    let
      fun findTop (ac, i) =
        if i < 0 then (ac, ~1)
        else
          let val (ac1, z) = AC.isZero (ac, Vector.sub (v, i)) in
            if z then findTop (ac1, i - 1) else (ac1, i)
          end
      val (ac1, top) = findTop (ac0, Vector.length v - 1)
    in
      if top < 0 then (ac1, Vector.fromList [])
      else if top = Vector.length v - 1 then (ac1, v)
      else (ac1, Vector.tabulate (top + 1, fn i => Vector.sub (v, i)))
    end

  fun derivUniAc (ac : 'a AC.closure, p : 'a AC.elt vector) : 'a AC.closure * 'a AC.elt vector =
    let
      val n = Vector.length p
      val baseR = #ring (AC.baseField ac)
    in
      if n <= 1 then (ac, Vector.fromList [])
      else
        let
          val dp = Vector.tabulate (n - 1, fn i =>
            let val k = AC.fromBase (ac, #fromInt baseR (IntInf.fromInt (i + 1))) in
              AC.mul (ac, k, Vector.sub (p, i + 1))
            end)
        in
          trimUniAc (ac, dp)
        end
    end

  (* Polynomial division over AlgClosure; returns NONE if a modulus split occurs during inv. *)
  fun divRemUniAc (ac0 : 'a AC.closure, a0 : 'a AC.elt vector, b0 : 'a AC.elt vector)
        : ('a AC.closure * 'a AC.elt vector * 'a AC.elt vector) option =
    let
      val (ac1, a) = trimUniAc (ac0, a0)
      val (ac2, b) = trimUniAc (ac1, b0)
      val degA = Vector.length a - 1
      val degB = Vector.length b - 1
    in
      if degB < 0 then NONE
      else if degA < degB then SOME (ac2, Vector.fromList [], a)
      else
        case AC.inv (ac2, Vector.sub (b, degB)) of
          AC.Split _ => NONE
        | AC.Resolved (ac3, invLead) =>
            let
              val rem = Array.tabulate (degA + 1, fn i => Vector.sub (a, i))
              val quot = Array.array (degA - degB + 1, AC.zero ac3)
              fun step (ac, k) =
                if k < degB then
                  let
                    val (acQ, qv) = trimUniAc (ac, Array.vector quot)
                    val (acR, rv) = trimUniAc (acQ, Array.vector rem)
                  in
                    SOME (acR, qv, rv)
                  end
                else
                  let
                    val ck = Array.sub (rem, k)
                    val (ac', z) = AC.isZero (ac, ck)
                  in
                    if z then step (ac', k - 1)
                    else
                      let
                        val qk = AC.mul (ac', ck, invLead)
                        val shift = k - degB
                        val () = Array.update (quot, shift, qk)
                        fun subLoop j =
                          if j > degB then ()
                          else
                            let
                              val term = AC.mul (ac', qk, Vector.sub (b, j))
                              val idx = shift + j
                            in
                              Array.update (rem, idx, AC.sub (ac', Array.sub (rem, idx), term));
                              subLoop (j + 1)
                            end
                      in
                        subLoop 0;
                        step (ac', k - 1)
                      end
                  end
            in
              step (ac3, degA)
            end
    end

  fun gcdUniAc (ac0 : 'a AC.closure, a0 : 'a AC.elt vector, b0 : 'a AC.elt vector)
        : ('a AC.closure * 'a AC.elt vector) option =
    let
      fun loop (ac, a, b) =
        let val (ac1, bClean) = trimUniAc (ac, b) in
          if Vector.length bClean = 0 then SOME (ac1, a)
          else
            case divRemUniAc (ac1, a, bClean) of
              NONE => NONE
            | SOME (ac2, _, r) => loop (ac2, bClean, r)
        end
      val (ac1, a1) = trimUniAc (ac0, a0)
      val (ac2, b1) = trimUniAc (ac1, b0)
    in
      loop (ac2, a1, b1)
    end

  (* Analyze roots of h(v) = f(0, v) on E_new = {u = 0}:
     Returns (ac', simpleOffYExcCount, specialRoots : 'a AC.elt list)
     where specialRoots are ALL roots that are either multiple OR equal to 0 when yExc = SOME _. *)
  fun analyzeTangentRoots (ac0 : 'a AC.closure, h0 : 'a AC.elt vector, hasYExc : bool)
        : 'a AC.closure * int * 'a AC.elt list =
    let
      val (ac1, h) = trimUniAc (ac0, h0)
      val deg = Vector.length h - 1
    in
      if deg <= 0 then (ac1, 0, [])
      else
        let
          val (ac2, dh) = derivUniAc (ac1, h)
        in
          case gcdUniAc (ac2, h, dh) of
            SOME (ac3, g) =>
              let
                val degG = Vector.length g - 1
              in
                if degG = 0 then
                  (* h is completely square-free: all deg roots are simple! *)
                  let
                    val (ac4, zeroIsRoot) = AC.isZero (ac3, Vector.sub (h, 0))
                  in
                    if hasYExc andalso zeroIsRoot then
                      (ac4, deg - 1, [AC.zero ac4])
                    else
                      (ac4, deg, [])
                  end
                else
                  (* Split into simple factor q1 and multiple factor g *)
                  case divRemUniAc (ac3, h, g) of
                    SOME (ac4, radH, _) =>
                      (case gcdUniAc (ac4, radH, g) of
                         SOME (ac5, multRad) =>
                           (case divRemUniAc (ac5, radH, multRad) of
                              SOME (ac6, simplePart, _) =>
                                let
                                  val degSimple = Vector.length simplePart - 1
                                  val (ac7, simpleZero) =
                                    if degSimple > 0 then AC.isZero (ac6, Vector.sub (simplePart, 0))
                                    else (ac6, false)
                                  val (simpleCount, extraZero) =
                                    if hasYExc andalso simpleZero then (degSimple - 1, [AC.zero ac7])
                                    else (degSimple, [])
                                  val (ac8, multRoots) = AC.roots (ac7, multRad)
                                  val mList = List.map #1 multRoots
                                in
                                  (ac8, simpleCount, extraZero @ mList)
                                end
                            | NONE =>
                                let val (ac6, allR) = AC.roots (ac5, h) in
                                  (ac6, 0, List.map #1 allR)
                                end)
                       | NONE =>
                           let val (ac5, allR) = AC.roots (ac4, h) in
                             (ac5, 0, List.map #1 allR)
                           end)
                  | NONE =>
                      let val (ac4, allR) = AC.roots (ac3, h) in
                        (ac4, 0, List.map #1 allR)
                      end
              end
          | NONE =>
              let val (ac3, allR) = AC.roots (ac2, h) in
                (ac3, 0, List.map #1 allR)
              end
        end
    end

  (* ---- Embedded Desingularization via Iterated Point Blowups ---- *)

  type 'a work_item = {
    fRed : 'a bpoly,
    fOrigOpt : 'a bpoly option,
    xExc : int option,
    yExc : int option,
    level : int
  }

  type build_state = {
    verts : res_vertex list,   (* reversed: head is highest id *)
    edges : res_edge list,
    steps : int
  }

  fun getBuildVert (st : build_state, idx : int) : res_vertex =
    let
      fun find [] = E.raiseError (E.Domain, "ResGraph.getBuildVert", "missing vertex")
        | find (v :: rest) = if #id v = idx then v else find rest
    in
      find (#verts st)
    end

  fun updateBuildVert (st : build_state, idx : int, upd : res_vertex -> res_vertex) : build_state =
    {verts = List.map (fn v => if #id v = idx then upd v else v) (#verts st),
     edges = #edges st,
     steps = #steps st}

  fun removeBuildEdge (es : res_edge list, a : int, b : int) : res_edge list =
    let val (u, v) = if a <= b then (a, b) else (b, a) in
      List.filter (fn e => not (#src e = u andalso #dst e = v)) es
    end

  fun addStrictBranch (st : build_state, vId : int, deltaBranches : int) : build_state =
    if deltaBranches <= 0 then st
    else
      updateBuildVert (st, vId, fn v =>
        {id = #id v,
         selfIntersection = #selfIntersection v,
         multiplicity = #multiplicity v,
         canonicalMult = #canonicalMult v,
         strictBranches = #strictBranches v + deltaBranches,
         blowupLevel = #blowupLevel v})

  fun introduceExceptional (st0 : build_state, xExc : int option, yExc : int option,
                            mPoint : int, level : int) : build_state * int =
    let
      val newId = List.length (#verts st0)
      fun decSelf (st, id) =
        updateBuildVert (st, id, fn v =>
          {id = #id v,
           selfIntersection = #selfIntersection v - 1,
           multiplicity = #multiplicity v,
           canonicalMult = #canonicalMult v,
           strictBranches = #strictBranches v,
           blowupLevel = #blowupLevel v})
      val (st1, mNew, kNew, newEdges) =
        case (xExc, yExc) of
          (NONE, NONE) => (st0, mPoint, 1, #edges st0)
        | (SOME a, NONE) =>
            let
              val va = getBuildVert (st0, a)
              val s1 = decSelf (st0, a)
            in
              (s1, #multiplicity va + mPoint, #canonicalMult va + 1,
               normEdge {src = a, dst = newId, weight = 1} :: #edges s1)
            end
        | (NONE, SOME b) =>
            let
              val vb = getBuildVert (st0, b)
              val s1 = decSelf (st0, b)
            in
              (s1, #multiplicity vb + mPoint, #canonicalMult vb + 1,
               normEdge {src = b, dst = newId, weight = 1} :: #edges s1)
            end
        | (SOME a, SOME b) =>
            let
              val va = getBuildVert (st0, a)
              val vb = getBuildVert (st0, b)
              val s1 = decSelf (decSelf (st0, a), b)
              val rem = removeBuildEdge (#edges s1, a, b)
            in
              (s1,
               #multiplicity va + #multiplicity vb + mPoint,
               #canonicalMult va + #canonicalMult vb + 1,
               normEdge {src = a, dst = newId, weight = 1}
               :: normEdge {src = b, dst = newId, weight = 1}
               :: rem)
            end
      val vNew = {
        id = newId,
        selfIntersection = ~1,
        multiplicity = mNew,
        canonicalMult = kNew,
        strictBranches = 0,
        blowupLevel = level + 1
      }
      val stOut = {
        verts = vNew :: #verts st1,
        edges = newEdges,
        steps = #steps st1 + 1
      }
    in
      (stOut, newId)
    end

  fun checkBivarPoly (oper : string, poly : 'a MP.mpoly, xVar : int, yVar : int) : unit =
    let
      val n = Vector.length (#vars (MP.spec poly))
      val () =
        if xVar < 0 orelse xVar >= n orelse yVar < 0 orelse yVar >= n then
          E.raiseError (E.Domain, oper, "xVar or yVar out of range")
        else if xVar = yVar then
          E.raiseError (E.Domain, oper, "xVar and yVar must be distinct")
        else if MP.isZero poly then
          E.raiseError (E.Domain, oper, "defining polynomial must be nonzero")
        else ()
    in
      List.app (fn (_, m) =>
        let
          fun chk i =
            if i >= n then ()
            else if i <> xVar andalso i <> yVar andalso Vector.sub (m, i) > 0 then
              E.raiseError (E.Domain, oper, "polynomial depends on variables other than xVar and yVar")
            else chk (i + 1)
        in
          chk 0
        end) (MP.toTerms poly)
    end

  fun mpolyToBPoly (ac0 : 'a AC.closure, poly : 'a MP.mpoly, xVar : int, yVar : int)
        : 'a AC.closure * 'a bpoly =
    let
      val terms =
        List.map (fn (c, m) =>
          ((Vector.sub (m, xVar), Vector.sub (m, yVar)), AC.fromBase (ac0, c)))
          (MP.toTerms poly)
    in
      normalizeBPoly (ac0, terms)
    end

  fun fromBivariateAtOrigin (bdg : budget)
        (ac0 : 'a AC.closure, {poly : 'a MP.mpoly, xVar : int, yVar : int})
        : ('a AC.closure * res_graph, 'a GroebnerCtx.poly list) E.decision =
    let
      val oper = "ResGraph.fromBivariateAtOrigin"
      val () = validateBudget (bdg, oper)
      val () = checkBivarPoly (oper, poly, xVar, yVar)
      val baseF = AC.baseField ac0
      val baseR = #ring baseF
      val () =
        if #characteristic baseR <> z0 then
          E.raiseError (E.Unsupported, oper, "characteristic 0 required for embedded desingularization")
        else ()
      val totDeg = MP.totalDegree poly
      val () =
        if totDeg > #maxDegree bdg then
          E.raiseError (E.Budget, oper, "polynomial degree exceeds maxDegree budget")
        else ()
      (* Check poly(0, 0) = 0 *)
      val nVars = Vector.length (#vars (MP.spec poly))
      val zeroVec = Vector.tabulate (nVars, fn _ => #zero baseR)
      val valAtOrigin = MP.eval baseR (poly, zeroVec)
      val () =
        if not (#isZero baseR valAtOrigin) then
          E.raiseError (E.Domain, oper, "curve does not pass through the origin (0, 0)")
        else ()
      (* Compute reduced (square-free) part over base field *)
      val dfx = MP.deriv baseR (poly, xVar)
      val dfy = MP.deriv baseR (poly, yVar)
      val g1 = MP.gcdField baseF (poly, dfy)
      val g2 = MP.gcdField baseF (g1, dfx)
      val (polyRed, origOpt) =
        if MP.totalDegree g2 > 0 then
          case MP.exactDivField baseF (poly, g2) of
            SOME pr => (pr, SOME poly)
          | NONE => (poly, NONE)
        else (poly, NONE)
      val (ac1, bpRed) = mpolyToBPoly (ac0, polyRed, xVar, yVar)
      val (ac2, bpOrigOpt) =
        case origOpt of
          NONE => (ac1, NONE)
        | SOME po =>
            let val (acTmp, bpo) = mpolyToBPoly (ac1, po, xVar, yVar) in
              (acTmp, SOME bpo)
            end
      val initItem : 'a work_item = {
        fRed = bpRed,
        fOrigOpt = bpOrigOpt,
        xExc = NONE,
        yExc = NONE,
        level = 0
      }
      val initState : build_state = {verts = [], edges = [], steps = 0}
      val maxSteps = #maxBlowupSteps bdg

      fun loop (ac : 'a AC.closure, st : build_state, work : 'a work_item list)
            : ('a AC.closure * res_graph, 'a GroebnerCtx.poly list) E.decision =
        case work of
          [] =>
            let
              val g = fromGraphData {vertices = List.rev (#verts st), edges = #edges st}
            in
              E.Decided (ac, g)
            end
        | item :: rest =>
            let
              val fRed = #fRed item
              val mRed = bpolyMult fRed
              val mOrig =
                case #fOrigOpt item of
                  NONE => mRed
                | SOME fo => bpolyMult fo
              val xExc = #xExc item
              val yExc = #yExc item
              val level = #level item
              (* Check if already resolved (smooth & simple normal crossings) *)
              val (acChk, resolvedExcOpt) =
                if mRed <> 1 then (ac, NONE)
                else
                  case (xExc, yExc) of
                    (SOME eId, NONE) =>
                      let
                        val c01 = bpolyCoeff (ac, fRed, 0, 1)
                        val (ac', z) = AC.isZero (ac, c01)
                      in
                        if not z then (ac', SOME eId) else (ac', NONE)
                      end
                  | (NONE, SOME eId) =>
                      let
                        val c10 = bpolyCoeff (ac, fRed, 1, 0)
                        val (ac', z) = AC.isZero (ac, c10)
                      in
                        if not z then (ac', SOME eId) else (ac', NONE)
                      end
                  | _ => (ac, NONE)
            in
              case resolvedExcOpt of
                SOME eId =>
                  loop (acChk, addStrictBranch (st, eId, mOrig), rest)
              | NONE =>
                  if #steps st >= maxSteps then
                    E.Undetermined {
                      reason = "blowup step limit exceeded (" ^ Int.toString maxSteps ^ ")",
                      partial = []
                    }
                  else
                    let
                      val (st1, eNew) = introduceExceptional (st, xExc, yExc, mOrig, level)
                      (* Chart 1: x = u, y = u*v *)
                      val (acC1, f1Red) = blowupChart1 (acChk, fRed, mRed)
                      val (acC1b, f1OrigOpt) =
                        case #fOrigOpt item of
                          NONE => (acC1, NONE)
                        | SOME fo =>
                            let val (acT, f1o) = blowupChart1 (acC1, fo, mOrig) in
                              (acT, SOME f1o)
                            end
                      val h1 = restrictUZero (acC1b, f1Red)
                      val hasYExc = Option.isSome yExc
                      val (acR, simpleCount, specialRoots) =
                        analyzeTangentRoots (acC1b, h1, hasYExc)
                      (* Simple roots when origOpt is NONE each contribute 1 strict branch.
                         If origOpt is SOME _, check their exact multiplicity via shifting. *)
                      val (st2, acAfterSimple, extraSimpleItems) =
                        case #fOrigOpt item of
                          NONE => (addStrictBranch (st1, eNew, simpleCount), acR, [])
                        | SOME _ =>
                            if simpleCount = 0 then (st1, acR, [])
                            else
                              let
                                val (acAll, allRoots) = AC.roots (acR, h1)
                                (* Only keep roots not already in specialRoots *)
                                fun filterNew (acCur, [], acc) = (acCur, List.rev acc)
                                  | filterNew (acCur, (r, _) :: rs, acc) =
                                      let
                                        fun inList (acL, []) = (acL, false)
                                          | inList (acL, s :: ss) =
                                              let val (acL', eq) = AC.equal (acL, r, s) in
                                                if eq then (acL', true) else inList (acL', ss)
                                              end
                                        val (acCur', found) = inList (acCur, specialRoots)
                                      in
                                        if found then filterNew (acCur', rs, acc)
                                        else filterNew (acCur', rs, r :: acc)
                                      end
                                val (acFilt, newRs) = filterNew (acAll, allRoots, [])
                                fun mkItem (r, (acM, accItems)) =
                                  let
                                    val (acM1, f1s) = shiftY (acM, f1Red, r)
                                    val (acM2, f1os) =
                                      case f1OrigOpt of
                                        NONE => (acM1, NONE)
                                      | SOME fo1 =>
                                          let val (acT, fs) = shiftY (acM1, fo1, r) in (acT, SOME fs) end
                                    val (acM3, rZero) = AC.isZero (acM2, r)
                                    val itm = {
                                      fRed = f1s,
                                      fOrigOpt = f1os,
                                      xExc = SOME eNew,
                                      yExc = if rZero then yExc else NONE,
                                      level = level + 1
                                    }
                                  in
                                    (acM3, itm :: accItems)
                                  end
                                val (acDone, items) = List.foldl mkItem (acFilt, []) newRs
                              in
                                (st1, acDone, List.rev items)
                              end
                      fun buildChart1Items (acM, [], acc) = (acM, List.rev acc)
                        | buildChart1Items (acM, r :: rs, acc) =
                            let
                              val (acM1, rZero) = AC.isZero (acM, r)
                              val (acM2, f1s) = shiftY (acM1, f1Red, r)
                              val (acM3, f1os) =
                                case f1OrigOpt of
                                  NONE => (acM2, NONE)
                                | SOME fo1 =>
                                    let val (acT, fs) = shiftY (acM2, fo1, r) in (acT, SOME fs) end
                              val itm = {
                                fRed = f1s,
                                fOrigOpt = f1os,
                                xExc = SOME eNew,
                                yExc = if rZero then yExc else NONE,
                                level = level + 1
                              }
                            in
                              buildChart1Items (acM3, rs, itm :: acc)
                            end
                      val (acAfterC1, c1Items) = buildChart1Items (acAfterSimple, specialRoots, [])
                      (* Chart 2: x = u*v, y = v, checked only at (u, v) = (0, 0) *)
                      val (acC2, f2Red) = blowupChart2 (acAfterC1, fRed, mRed)
                      val c2Const = bpolyCoeff (acC2, f2Red, 0, 0)
                      val (acC2b, c2PassesOrigin) = AC.isZero (acC2, c2Const)
                      val (acNext, c2Items) =
                        if not c2PassesOrigin then (acC2b, [])
                        else
                          let
                            val (acC2c, f2OrigOpt) =
                              case #fOrigOpt item of
                                NONE => (acC2b, NONE)
                              | SOME fo =>
                                  let val (acT, f2o) = blowupChart2 (acC2b, fo, mOrig) in
                                    (acT, SOME f2o)
                                  end
                            val itm2 = {
                              fRed = f2Red,
                              fOrigOpt = f2OrigOpt,
                              xExc = xExc,
                              yExc = SOME eNew,
                              level = level + 1
                            }
                          in
                            (acC2c, [itm2])
                          end
                    in
                      loop (acNext, st2, extraSimpleItems @ c1Items @ c2Items @ rest)
                    end
            end
    in
      loop (ac2, initState, [initItem])
    end

  (* ---- Resolution From Affine or Projective Plane Curve at Any Point ---- *)

  fun isHomogeneousPoly (p : 'a MP.mpoly) : bool =
    case MP.toTerms p of
      [] => true
    | (_, m0) :: rest =>
        let
          fun mdeg m = Vector.foldl (op +) 0 m
          val d0 = mdeg m0
        in
          List.all (fn (_, m) => mdeg m = d0) rest
        end

  fun fromCurveAtPoint (bdg : budget)
        (ac0 : 'a AC.closure, crv : 'a curve, pt : 'a vector)
        : ('a AC.closure * res_graph, 'a GroebnerCtx.poly list) E.decision =
    let
      val oper = "ResGraph.fromCurveAtPoint"
      val () = validateBudget (bdg, oper)
      val () =
        if not (AlgCurve.isPlaneCurve crv) then
          E.raiseError (E.Domain, oper, "curve must be a plane curve in a 2-dimensional ambient space")
        else ()
      val c =
        case AlgCurve.definingPolyOpt crv of
          SOME f => f
        | NONE =>
            E.raiseError (E.Domain, oper, "plane curve does not have a single defining polynomial")
      val baseF = AC.baseField ac0
      val baseR = #ring baseF
      val sp = MP.spec c
      val nVars = Vector.length (#vars sp)
      val ptLen = Vector.length pt
      val () =
        if MP.isZero c then
          E.raiseError (E.Domain, oper, "curve defining polynomial must be nonzero")
        else if nVars <> 2 andalso nVars <> 3 then
          E.raiseError (E.Domain, oper, "curve must be an affine (2 vars) or projective (3 vars) plane curve")
        else if ptLen <> nVars then
          E.raiseError (E.Domain, oper, "point coordinate dimension does not match ambient space")
        else ()
      val vPt = MP.eval baseR (c, pt)
      val () =
        if not (#isZero baseR vPt) then
          E.raiseError (E.Domain, oper, "point does not lie on the curve")
        else ()
    in
      if nVars = 2 then
        (* Affine plane curve f(x, y) = 0 at (x0, y0): shift x -> x + x0, y -> y + y0 *)
        let
          val x0 = Vector.sub (pt, 0)
          val y0 = Vector.sub (pt, 1)
          val xPoly = MP.add baseR (MP.var baseR (sp, 0), MP.const baseR (sp, x0))
          val yPoly = MP.add baseR (MP.var baseR (sp, 1), MP.const baseR (sp, y0))
          val shifted = MP.substVec baseR (c, Vector.fromList [0, 1], Vector.fromList [xPoly, yPoly])
        in
          fromBivariateAtOrigin bdg (ac0, {poly = shifted, xVar = 0, yVar = 1})
        end
      else
        (* Projective plane curve F(X, Y, Z) = 0 at [X0 : Y0 : Z0] *)
        let
          val () =
            if not (isHomogeneousPoly c) then
              E.raiseError (E.Domain, oper, "3-variable plane curve must be homogeneous")
            else ()
          val p0 = Vector.sub (pt, 0)
          val p1 = Vector.sub (pt, 1)
          val p2 = Vector.sub (pt, 2)
          val (patchIdx, iA, iB) =
            if not (#isZero baseR p2) then (2, 0, 1)
            else if not (#isZero baseR p1) then (1, 0, 2)
            else if not (#isZero baseR p0) then (0, 1, 2)
            else E.raiseError (E.Domain, oper, "projective point cannot be [0 : 0 : 0]")
          val denom = Vector.sub (pt, patchIdx)
          val a0 = #divF baseF (Vector.sub (pt, iA), denom)
          val b0 = #divF baseF (Vector.sub (pt, iB), denom)
          val affSpec : MP.ring_spec = {vars = Vector.fromList ["x", "y"]}
          val affTerms =
            List.map (fn (coeff, m) =>
              (coeff, Vector.fromList [Vector.sub (m, iA), Vector.sub (m, iB)])) (MP.toTerms c)
          val affPoly = MP.fromTerms baseR (affSpec, affTerms)
          val xShift = MP.add baseR (MP.var baseR (affSpec, 0), MP.const baseR (affSpec, a0))
          val yShift = MP.add baseR (MP.var baseR (affSpec, 1), MP.const baseR (affSpec, b0))
          val shifted =
            MP.substVec baseR (affPoly, Vector.fromList [0, 1], Vector.fromList [xShift, yShift])
        in
          fromBivariateAtOrigin bdg (ac0, {poly = shifted, xVar = 0, yVar = 1})
        end
    end

  (* ---- Toric Resolution Graph of a Newton Polygon (Hirzebruch-Jung) ---- *)

  (* Minimal smooth toric subdivision between primitive rays u = (u1, u2) and
     v = (v1, v2) with det(u, v) = u1*v2 - u2*v1 >= 1 (returns strictly interior rays). *)
  fun regularSubdivideCone (maxCones : int) (u0 : IntInf.int * IntInf.int, v : IntInf.int * IntInf.int)
        : (IntInf.int * IntInf.int) list =
    let
      fun det2 ((a1, a2), (b1, b2)) = IntInf.- (IntInf.* (a1, b2), IntInf.* (a2, b1))
      fun step (u as (u1, u2), steps, acc) =
        let
          val d = det2 (u, v)
        in
          if IntInf.<= (d, z1) then List.rev acc
          else if steps >= maxCones then
            E.raiseError (E.Budget, "ResGraph.fromNewtonPolygon", "toric subdivision exceeded maxFanCones")
          else
            (* Find unique a in 1..d-1 such that d | (a*u1 + v1) and d | (a*u2 + v2).
               Since gcd(u1, u2) = 1: find (p, q) with p*u1 + q*u2 = 1.
               Then a = -(p*v1 + q*v2) mod d! *)
            let
              val (_, p, q) = extGcdInf (u1, u2)
              val rhs = IntInf.~ (IntInf.+ (IntInf.* (p, #1 v), IntInf.* (q, #2 v)))
              val aMod = IntInf.mod (rhs, d)
              val a = if IntInf.<= (aMod, z0) then IntInf.+ (aMod, d) else aMod
              val w1 = IntInf.quot (IntInf.+ (IntInf.* (a, u1), #1 v), d)
              val w2 = IntInf.quot (IntInf.+ (IntInf.* (a, u2), #2 v), d)
              val w = (w1, w2)
            in
              step (w, steps + 1, w :: acc)
            end
        end
    in
      step (u0, 0, [])
    end

  fun fromNewtonPolygon (bdg : budget) (np : NP.polygon) : res_graph =
    let
      val oper = "ResGraph.fromNewtonPolygon"
      val () = validateBudget (bdg, oper)
      val allPts = NP.allPoints np
      val () =
        if null allPts then
          E.raiseError (E.Domain, oper, "Newton polygon has no points")
        else ()
      val lFaces = NP.lowerFaces np
      val faceNormals = List.map #normal lFaces
      val maxCones = Int.max (16, #maxFanCones bdg)
      val baseRays =
        if null faceNormals then [(z1, z0), (z1, z1), (z0, z1)]
        else [(z1, z0)] @ faceNormals @ [(z0, z1)]
      fun subdivideAll ([], acc) = List.rev acc
        | subdivideAll ([r], acc) = List.rev (r :: acc)
        | subdivideAll (r1 :: r2 :: rest, acc) =
            let
              val mid = regularSubdivideCone maxCones (r1, r2)
              val acc' = List.foldl (op ::) (r1 :: acc) mid
            in
              subdivideAll (r2 :: rest, acc')
            end
      val fullRays = Vector.fromList (subdivideAll (baseRays, []))
      val total = Vector.length fullRays
      (* Interior rays are indices 1 .. total - 2 *)
      val nInt = total - 2
      (* Support function m(r) = min_{(x, y) in np} (r1*x + r2*y), rounded to int *)
      fun supportVal (a : IntInf.int, b : IntInf.int) : int =
        let
          val aR = R.fromIntInf a
          val bR = R.fromIntInf b
          fun evalPt (x, y) = R.+ (R.* (aR, x), R.* (bR, y))
          val minR =
            List.foldl (fn (pt, best) => R.min (best, evalPt pt)) (evalPt (hd allPts)) (tl allPts)
        in
          if R.isInt minR then IntInf.toInt (R.num minR)
          else IntInf.toInt (IntInf.quot (R.num minR, R.den minR))
        end
      val mults = Vector.tabulate (nInt, fn i => supportVal (Vector.sub (fullRays, i + 1)))
      (* Self-intersection -c_i from r_{i-1} + r_{i+1} = c_i * r_i *)
      val selfInts = Vector.tabulate (nInt, fn i =>
        let
          val (xPrev, yPrev) = Vector.sub (fullRays, i)
          val (xCur, yCur) = Vector.sub (fullRays, i + 1)
          val (xNext, yNext) = Vector.sub (fullRays, i + 2)
          val sx = IntInf.+ (xPrev, xNext)
          val sy = IntInf.+ (yPrev, yNext)
          val c =
            if xCur <> z0 then IntInf.toInt (IntInf.quot (sx, xCur))
            else IntInf.toInt (IntInf.quot (sy, yCur))
        in
          Int.~ c
        end)
      val canonicals = Vector.tabulate (nInt, fn i =>
        let val (a, b) = Vector.sub (fullRays, i + 1) in
          IntInf.toInt (IntInf.- (IntInf.+ (a, b), z1))
        end)
      (* Strict branches s = -M * m *)
      val stricts = Vector.tabulate (nInt, fn i =>
        let
          val ci = Int.~ (Vector.sub (selfInts, i))
          val mi = Vector.sub (mults, i)
          val leftM = if i > 0 then Vector.sub (mults, i - 1) else 0
          val rightM = if i + 1 < nInt then Vector.sub (mults, i + 1) else 0
        in
          Int.max (0, ci * mi - leftM - rightM)
        end)
      val verts =
        List.tabulate (nInt, fn i =>
          {id = i,
           selfIntersection = Vector.sub (selfInts, i),
           multiplicity = Int.max (1, Vector.sub (mults, i)),
           canonicalMult = Vector.sub (canonicals, i),
           strictBranches = Vector.sub (stricts, i),
           blowupLevel = i + 1})
      val es =
        if nInt <= 1 then []
        else List.tabulate (nInt - 1, fn i => {src = i, dst = i + 1, weight = 1})
    in
      fromGraphData {vertices = verts, edges = es}
    end

  (* ---- Puiseux Branch Analysis ---- *)

  fun makeAcRingCtx (ac : 'k AC.closure) : 'k AC.elt RingCtx.ring_ctx =
    let
      val baseR = #ring (AC.baseField ac)
    in
      {
        name = "Kbar",
        isCommutative = true,
        characteristic = #characteristic baseR,
        zero = AC.zero ac,
        one = AC.one ac,
        isZero = fn a => #2 (AC.isZero (ac, a)),
        equal = fn (a, b) => #2 (AC.equal (ac, a, b)),
        compare = fn (a, b) => String.compare (AC.toString (ac, a), AC.toString (ac, b)),
        toString = fn a => AC.toString (ac, a),
        add = fn (a, b) => AC.add (ac, a, b),
        sub = fn (a, b) => AC.sub (ac, a, b),
        neg = fn a => AC.neg (ac, a),
        mul = fn (a, b) => AC.mul (ac, a, b),
        fromInt = fn k => AC.fromBase (ac, #fromInt baseR k),
        invOpt = fn a =>
          if #2 (AC.isZero (ac, a)) then NONE
          else
            case AC.inv (ac, a) of
              AC.Resolved (_, v) => SOME v
            | AC.Split ((_, v) :: _) => SOME v
            | AC.Split [] => NONE
      }
    end

  (* Exact 2*delta(B) of a single irreducible Puiseux branch from its ramification e
     and characteristic exponents beta_k / e:
     2*delta(B) = sum_{k=1}^g (beta_k - 1) * (e_{k-1} - e_k), where e_0 = e, e_k = gcd(e_{k-1}, beta_k). *)
  fun twoDeltaSingleBranch (b : 'k NP.puiseux_branch) : int =
    let
      val e0 = #ramification b
      fun scan ([], _, acc) = acc
        | scan (q :: qs, curE, acc) =
            let
              val num = IntInf.toInt (R.num q)
              val den = IntInf.toInt (R.den q)
              val beta = num * (e0 div den)
              val nextE = gcdInt (curE, beta)
            in
              scan (qs, nextE, acc + (beta - 1) * (curE - nextE))
            end
    in
      if e0 <= 1 then 0 else scan (#characteristicExps b, e0, 0)
    end

  (* Generate all e Galois conjugates y(w * x^{1/e}) of a Puiseux branch over AlgClosure. *)
  fun branchConjugates (ac0 : 'k AC.closure, b : 'k NP.puiseux_branch)
        : 'k AC.closure * 'k AC.elt PS.pser list =
    let
      val e = #ramification b
    in
      if e <= 1 then (ac0, [#series b])
      else
        let
          val cyc = Vector.tabulate (e + 1, fn i =>
            if i = 0 then AC.neg (ac0, AC.one ac0)
            else if i = e then AC.one ac0
            else AC.zero ac0)
          val (ac1, wRoots) = AC.roots (ac0, cyc)
          val acR = makeAcRingCtx ac1
          val terms = PS.toTerms acR (#series b)
          val absP = PS.absPrec (#series b)
          fun powAc (w, m) =
            let
              val mm = ((m mod e) + e) mod e
              fun go (k, acc) = if k <= 0 then acc else go (k - 1, AC.mul (ac1, acc, w))
            in
              go (mm, AC.one ac1)
            end
          val conjs =
            List.map (fn (w, _) =>
              PS.fromTerms acR {
                terms = List.map (fn (c, q) =>
                  let
                    val num = IntInf.toInt (R.num q)
                    val den = IntInf.toInt (R.den q)
                    val m = num * (e div den)
                  in
                    (AC.mul (ac1, c, powAc (w, m)), q)
                  end) terms,
                prec = absP
              }) wRoots
        in
          (ac1, conjs)
        end
    end

  fun puiseuxAnalysis (bdg : budget)
        (ac0 : 'a AC.closure, {poly : 'a MP.mpoly, xVar : int, yVar : int, precTerms : int})
        : ('a AC.closure * 'a puiseux_summary, 'a GroebnerCtx.poly list) E.decision =
    let
      val oper = "ResGraph.puiseuxAnalysis"
      val () = validateBudget (bdg, oper)
      val () = checkBivarPoly (oper, poly, xVar, yVar)
      val () =
        if precTerms < 1 then
          E.raiseError (E.Domain, oper, "precTerms must be >= 1")
        else ()
      val baseF = AC.baseField ac0
      val baseR = #ring baseF
      val () =
        if #characteristic baseR <> z0 then
          E.raiseError (E.Unsupported, oper, "Puiseux analysis requires characteristic 0")
        else ()
      val () =
        if MP.totalDegree poly > #maxDegree bdg then
          E.raiseError (E.Budget, oper, "polynomial degree exceeds maxDegree budget")
        else ()
      (* Separate out vertical x = 0 factor if present *)
      val allTerms = MP.toTerms poly
      val minXExp =
        List.foldl (fn ((_, m), mn) => Int.min (mn, Vector.sub (m, xVar)))
          (Vector.sub (#2 (hd allTerms), xVar)) (tl allTerms)
      val polyNoX =
        if minXExp <= 0 then poly
        else
          let
            val nV = Vector.length (#vars (MP.spec poly))
            val shiftedTerms =
              List.map (fn (c, m) =>
                (c, Vector.tabulate (nV, fn i =>
                  if i = xVar then Vector.sub (m, i) - minXExp else Vector.sub (m, i)))) allTerms
          in
            MP.fromTerms baseR (MP.spec poly, shiftedTerms)
          end
      val degY = MP.degreeIn (polyNoX, yVar)
      val workTerms = Int.max (precTerms, Int.max (8, 2 * Int.max (1, degY) + 4))
      val (ac1, places) =
        if degY <= 0 then (ac0, [])
        else
          NP.puiseuxPlaces (ac0, {
            poly = polyNoX,
            xVar = xVar,
            yVar = yVar,
            precTerms = workTerms,
            onlyOrigin = true
          })
      val nPlaces = List.length places
      val placesVec = Vector.fromList places
      (* Compute all conjugates of each place *)
      fun collectConjs (i, acCur, acc) =
        if i >= nPlaces then (acCur, Vector.fromList (List.rev acc))
        else
          let val (acN, cs) = branchConjugates (acCur, Vector.sub (placesVec, i)) in
            collectConjs (i + 1, acN, cs :: acc)
          end
      val (ac2, conjVec) = collectConjs (0, ac1, [])
      val acR = makeAcRingCtx ac2

      fun pairIntersection (i : int, j : int) : IntInf.int =
        if i = j then z0
        else
          let
            val cs1 = Vector.sub (conjVec, i)
            val cs2 = Vector.sub (conjVec, j)
            val sumRat =
              List.foldl (fn (s1, acc1) =>
                List.foldl (fn (s2, acc2) =>
                  let
                    val diff = PS.sub acR (s1, s2)
                    val v = if PS.isZero diff then PS.absPrec diff else PS.valuation diff
                  in
                    R.+ (acc2, v)
                  end) acc1 cs2) R.zero cs1
          in
            if R.isInt sumRat then R.num sumRat
            else IntInf.quot (R.num sumRat, R.den sumRat)
          end

      val interMat =
        if nPlaces = 0 then IM.zero (0, 0)
        else IM.tabulate (nPlaces, nPlaces, fn (i, j) => pairIntersection (i, j))

      val selfDelta =
        Vector.foldl (fn (b, acc) => acc + (twoDeltaSingleBranch b div 2)) 0 placesVec
      val crossDelta =
        let
          fun loopI (i, acc) =
            if i >= nPlaces then acc
            else
              let
                fun loopJ (j, a) =
                  if j >= nPlaces then a
                  else loopJ (j + 1, a + IntInf.toInt (IM.sub (interMat, i, j)))
              in
                loopI (i + 1, loopJ (i + 1, acc))
              end
        in
          loopI (0, 0)
        end
      val hasVertBranch = minXExp > 0
      val vertCrossDelta =
        if not hasVertBranch then 0
        else Vector.foldl (fn (b, acc) => acc + #ramification b) 0 placesVec
      val totalBranches = nPlaces + (if hasVertBranch then 1 else 0)
      val deltaTot = selfDelta + crossDelta + vertCrossDelta
      val milnorTot = if totalBranches = 0 then 0 else 2 * deltaTot - totalBranches + 1
    in
      E.Decided (ac2, {
        branches = places,
        deltaInvariant = deltaTot,
        milnorNumber = milnorTot,
        branchIntersectionMat = interMat
      })
    end

  (* ---- Eisenbud-Neumann Splice Diagrams ---- *)

  (* Compute det(-M|_subset) for a subset of vertices of res_graph (1 for empty subset). *)
  fun subCartanDet (negM : IM.t, subset : int list) : int =
    let
      val k = List.length subset
    in
      if k = 0 then 1
      else
        let
          val sv = Vector.fromList subset
          val subM = IM.tabulate (k, k, fn (i, j) => IM.sub (negM, Vector.sub (sv, i), Vector.sub (sv, j)))
        in
          IntInf.toInt (IM.det subM)
        end
    end

  (* Collect all exceptional vertices in the component of G \ {blocked} containing start. *)
  fun componentVertices (adj : (int * int) list vector, start : int, blocked : int) : int list =
    let
      val n = Vector.length adj
      val vis = Array.array (n, false)
      val () = Array.update (vis, blocked, true)
      fun dfs (u, acc) =
        if Array.sub (vis, u) then acc
        else
          (Array.update (vis, u, true);
           List.foldl (fn ((w, _), a) => dfs (w, a)) (u :: acc) (Vector.sub (adj, u)))
    in
      dfs (start, [])
    end

  (* Follow a degree-2 bamboo chain in the augmented tree from `prev` into `cur`
     until hitting a vertex whose augmented valency <> 2 (a node, leaf, or arrowhead).
     Returns (endAugId, firstExcStepFromEndTowardPrev). *)
  fun walkBamboo (augAdj : int list vector, prev : int, cur : int) : int * int =
    let
      val nbrs = Vector.sub (augAdj, cur)
    in
      if List.length nbrs <> 2 then (cur, prev)
      else
        let
          val next =
            case nbrs of
              [a, b] => if a = prev then b else a
            | _ => prev
        in
          walkBamboo (augAdj, cur, next)
        end
    end

  fun spliceDiagram (g : res_graph) : splice_diagram =
    let
      val oper = "ResGraph.spliceDiagram"
      val nExc = numVertices g
      val () =
        if nExc = 0 then
          E.raiseError (E.Domain, oper, "empty resolution graph has no splice diagram")
        else if not (isTree (nExc, #edgeList g)) then
          E.raiseError (E.Domain, oper, "resolution graph must be a connected tree")
        else if not (isNegativeDefinite g) then
          E.raiseError (E.Domain, oper, "resolution graph intersection matrix must be negative-definite")
        else ()
      val excAdj = buildAdj g
      val negM = IM.neg (intersectionMatrix g)

      (* Build augmented tree: 0..nExc-1 are exceptional vertices,
         nExc..nAug-1 are arrowhead vertices (one per strict branch). *)
      val arrowOwners =
        let
          fun collect (i, acc) =
            if i >= nExc then List.rev acc
            else
              let
                val s = #strictBranches (Vector.sub (#verts g, i))
                fun rep (k, a) = if k <= 0 then a else rep (k - 1, i :: a)
              in
                collect (i + 1, rep (s, acc))
              end
        in
          Vector.fromList (collect (0, []))
        end
      val nArrows = Vector.length arrowOwners
      val nAug = nExc + nArrows
      val augAdjArr = Array.array (nAug, [])
      val () =
        List.app (fn e =>
          (Array.update (augAdjArr, #src e, #dst e :: Array.sub (augAdjArr, #src e));
           Array.update (augAdjArr, #dst e, #src e :: Array.sub (augAdjArr, #dst e)))) (#edgeList g)
      val () =
        Vector.appi (fn (k, owner) =>
          let val aId = nExc + k in
            Array.update (augAdjArr, owner, aId :: Array.sub (augAdjArr, owner));
            Array.update (augAdjArr, aId, [owner])
          end) arrowOwners
      val augAdj = Array.vector augAdjArr

      (* Vertices kept in splice diagram: all augmented vertices with valency <> 2.
         Edge case: if ALL vertices have valency 0 (single isolated vertex, 0 arrows),
         keep vertex 0. *)
      val keptAugIds =
        let
          fun gather (i, acc) =
            if i >= nAug then List.rev acc
            else if List.length (Vector.sub (augAdj, i)) <> 2 then gather (i + 1, i :: acc)
            else gather (i + 1, acc)
          val ks = gather (0, [])
        in
          if null ks then [0] else ks
        end
      val nSplice = List.length keptAugIds
      val augToSplice = Array.array (nAug, ~1)
      val () =
        let
          fun assign ([], _) = ()
            | assign (aid :: rest, sid) =
                (Array.update (augToSplice, aid, sid); assign (rest, sid + 1))
        in
          assign (keptAugIds, 0)
        end
      val spliceToAug = Vector.fromList keptAugIds
      val spliceVerts =
        Vector.tabulate (nSplice, fn sid =>
          let
            val aid = Vector.sub (spliceToAug, sid)
            val isArr = aid >= nExc
            val deg = List.length (Vector.sub (augAdj, aid))
          in
            {id = sid,
             isNode = (not isArr) andalso deg >= 3,
             isArrowhead = isArr,
             multiplicity = 1}
          end)

      (* Weight adjacent to splice vertex sidU in direction of step augStep from augU *)
      fun weightAt (sidU : int, augU : int, augStep : int) : int =
        let
          val vU = Vector.sub (spliceVerts, sidU)
        in
          if not (#isNode vU) then 1
          else if augStep >= nExc then 1
          else
            let val comp = componentVertices (excAdj, augStep, augU) in
              subCartanDet (negM, comp)
            end
        end

      (* Collect unique undirected splice edges *)
      fun collectEdges (sidU : int, acc : splice_edge list) : splice_edge list =
        if sidU >= nSplice then List.rev acc
        else
          let
            val augU = Vector.sub (spliceToAug, sidU)
            val nbrs = Vector.sub (augAdj, augU)
            fun onNbr (stepFromU, a) =
              let
                val (augV, stepFromV) = walkBamboo (augAdj, augU, stepFromU)
                val sidV = Array.sub (augToSplice, augV)
              in
                if sidU < sidV then
                  let
                    val nw = weightAt (sidU, augU, stepFromU)
                    val fw = weightAt (sidV, augV, stepFromV)
                  in
                    {src = sidU, dst = sidV, nearWeight = nw, farWeight = fw} :: a
                  end
                else a
              end
          in
            collectEdges (sidU + 1, List.foldl onNbr acc nbrs)
          end
      val sEdges = collectEdges (0, [])
    in
      {verts = spliceVerts, edgeList = sEdges}
    end

  fun spliceFromBivariate (bdg : budget)
        (ac0 : 'a AC.closure, args : {poly : 'a MP.mpoly, xVar : int, yVar : int})
        : ('a AC.closure * splice_diagram, 'a GroebnerCtx.poly list) E.decision =
    case fromBivariateAtOrigin bdg (ac0, args) of
      E.Undetermined u => E.Undetermined u
    | E.Decided (ac1, g) => E.Decided (ac1, spliceDiagram (makeMinimal g))

  fun spliceVertices (s : splice_diagram) : splice_vertex list =
    Vector.foldr (op ::) [] (#verts s)

  fun spliceEdges (s : splice_diagram) : splice_edge list = #edgeList s

  fun buildSpliceAdj (s : splice_diagram) : (int * int * int) list vector =
    let
      val n = Vector.length (#verts s)
      val arr = Array.array (n, [])
      val () =
        List.app (fn e =>
          let
            val u = #src e
            val v = #dst e
            val nw = #nearWeight e
            val fw = #farWeight e
          in
            Array.update (arr, u, (v, nw, fw) :: Array.sub (arr, u));
            Array.update (arr, v, (u, fw, nw) :: Array.sub (arr, v))
          end) (#edgeList s)
    in
      Array.vector arr
    end

  fun edgeDeterminant (s : splice_diagram, u : int, v : int) : IntInf.int =
    let
      val oper = "ResGraph.edgeDeterminant"
      val n = Vector.length (#verts s)
      val () =
        if u < 0 orelse u >= n orelse v < 0 orelse v >= n then
          E.raiseError (E.Domain, oper, "splice vertex id out of range")
        else ()
      val adj = buildSpliceAdj s
      fun findEdge [] = NONE
        | findEdge ((w, wNear, wFar) :: rest) =
            if w = v then SOME (wNear, wFar) else findEdge rest
    in
      case findEdge (Vector.sub (adj, u)) of
        NONE => E.raiseError (E.Domain, oper, "specified edge does not exist in splice diagram")
      | SOME (wUV, wVU) =>
          let
            fun otherProd (node : int, skip : int) : IntInf.int =
              List.foldl (fn ((nbr, wNear, _), acc) =>
                if nbr = skip then acc else IntInf.* (acc, IntInf.fromInt wNear))
                z1 (Vector.sub (adj, node))
            val pu = otherProd (u, v)
            val pv = otherProd (v, u)
          in
            IntInf.- (IntInf.* (IntInf.fromInt wUV, IntInf.fromInt wVU), IntInf.* (pu, pv))
          end
    end

  fun isRegularSplice (s : splice_diagram) : bool =
    List.all (fn e =>
      let
        val vu = Vector.sub (#verts s, #src e)
        val vv = Vector.sub (#verts s, #dst e)
      in
        if #isNode vu andalso #isNode vv then
          IntInf.> (edgeDeterminant (s, #src e, #dst e), z0)
        else true
      end) (#edgeList s)

  fun linkingNumber (s : splice_diagram, v1 : int, v2 : int) : IntInf.int =
    let
      val oper = "ResGraph.linkingNumber"
      val n = Vector.length (#verts s)
      val () =
        if v1 < 0 orelse v1 >= n orelse v2 < 0 orelse v2 >= n then
          E.raiseError (E.Domain, oper, "splice vertex id out of range")
        else ()
    in
      if v1 = v2 then z0
      else
        let
          val adj = buildSpliceAdj s
          (* Find unique tree path from v1 to v2 *)
          fun findPath (cur : int, parent : int) : int list option =
            if cur = v2 then SOME [cur]
            else
              let
                fun tryNbrs [] = NONE
                  | tryNbrs ((w, _, _) :: rest) =
                      if w = parent then tryNbrs rest
                      else
                        case findPath (w, cur) of
                          SOME p => SOME (cur :: p)
                        | NONE => tryNbrs rest
              in
                tryNbrs (Vector.sub (adj, cur))
              end
          val path =
            case findPath (v1, ~1) of
              SOME p => p
            | NONE => E.raiseError (E.Domain, oper, "splice diagram is disconnected")
          (* Multiply weights adjacent to every vertex on path on edges NOT on path *)
          fun walkPath ([], _, acc) = acc
            | walkPath (u :: rest, prevOpt, acc) =
                let
                  val nextOpt = case rest of next :: _ => SOME next | [] => NONE
                  val prodAtU =
                    List.foldl (fn ((nbr, wNear, _), p) =>
                      if prevOpt = SOME nbr orelse nextOpt = SOME nbr then p
                      else IntInf.* (p, IntInf.fromInt wNear)) z1 (Vector.sub (adj, u))
                in
                  walkPath (rest, SOME u, IntInf.* (acc, prodAtU))
                end
        in
          walkPath (path, NONE, z1)
        end
    end

  fun spliceToString (s : splice_diagram) : string =
    let
      val vStrs =
        List.map (fn v =>
          (if #isArrowhead v then "A" else if #isNode v then "N" else "L")
          ^ Int.toString (#id v)) (spliceVertices s)
      val eStrs =
        List.map (fn e =>
          Int.toString (#src e) ^ "-(" ^ Int.toString (#nearWeight e) ^ ","
          ^ Int.toString (#farWeight e) ^ ")-" ^ Int.toString (#dst e)) (#edgeList s)
    in
      "SpliceDiagram[V={" ^ String.concatWith ", " vStrs
      ^ "}, E={" ^ String.concatWith ", " eStrs ^ "}]"
    end
end
