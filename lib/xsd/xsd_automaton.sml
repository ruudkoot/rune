(* Counting Automata content-model compiler, extended <xs:all>, <xs:openContent>,
   Element Declarations Consistent (EDC), and XSD 1.1 weakened UPA checker.

   Bounded occurrence indicators (`minOccurs`, `maxOccurs`) are represented with
   explicit counter registers rather than state unfolding, so `maxOccurs="100000"`
   compiles in O(particles) space and validates in O(1) per element. *)
structure XsdAutomaton =
struct
  structure M = XsdModel

  val maxParticleDepth = 256
  val maxEdgesPerModel = 250000

  (* ---- Counter guard satisfiability (for compile-time UPA) ---- *)

  fun guardsCompatible (gs : M.counter_guard list) : bool =
    let
      (* Collect (lower, upperOpt) bounds per counter id. While inside a counted
         region, every active counter satisfies c >= 1. *)
      fun insertBound (c : int, g : M.counter_guard, acc : (int * int * int option) list)
          : (int * int * int option) list =
        case acc of
          [] =>
            (case g of
               M.Gte (_, k) => [(c, Int.max (1, k), NONE)]
             | M.Lt (_, m) => [(c, 1, SOME m)])
        | (c', lo, hiOpt) :: rest =>
            if c = c' then
              (case g of
                 M.Gte (_, k) => (c', Int.max (lo, k), hiOpt) :: rest
               | M.Lt (_, m) =>
                   let val hi' = case hiOpt of NONE => SOME m | SOME h => SOME (Int.min (h, m))
                   in (c', lo, hi') :: rest end)
            else (c', lo, hiOpt) :: insertBound (c, g, rest)
      val bounds =
        List.foldl (fn (g, acc) =>
          case g of
            M.Gte (c, _) => insertBound (c, g, acc)
          | M.Lt (c, _) => insertBound (c, g, acc)) [] gs
    in
      List.all (fn (_, lo, hiOpt) =>
        case hiOpt of
          NONE => true
        | SOME hi => lo < hi) bounds
    end

  (* ---- Particle overlap & EDC checks ---- *)

  fun posMatchElem (matches : M.elem_decl list, q : XmlName.qname) : M.elem_decl option =
    List.find (fn d => M.qnameEq (#name d, q)) matches

  fun guardCmp (M.Gte (c1, k1), M.Gte (c2, k2)) : order =
        (case Int.compare (c1, c2) of EQUAL => Int.compare (k1, k2) | ord => ord)
    | guardCmp (M.Gte _, M.Lt _) = LESS
    | guardCmp (M.Lt _, M.Gte _) = GREATER
    | guardCmp (M.Lt (c1, m1), M.Lt (c2, m2)) =
        (case Int.compare (c1, c2) of EQUAL => Int.compare (m1, m2) | ord => ord)

  fun updateCmp (M.SetOne c1, M.SetOne c2) : order = Int.compare (c1, c2)
    | updateCmp (M.SetOne _, _) = LESS
    | updateCmp (_, M.SetOne _) = GREATER
    | updateCmp (M.Inc c1, M.Inc c2) = Int.compare (c1, c2)
    | updateCmp (M.Inc _, _) = LESS
    | updateCmp (_, M.Inc _) = GREATER
    | updateCmp (M.Reset c1, M.Reset c2) = Int.compare (c1, c2)

  fun listCmp (cmp : 'a * 'a -> order) ([], []) : order = EQUAL
    | listCmp _ ([], _ :: _) = LESS
    | listCmp _ (_ :: _, []) = GREATER
    | listCmp cmp (x :: xs, y :: ys) =
        (case cmp (x, y) of EQUAL => listCmp cmp (xs, ys) | ord => ord)

  fun edgeCmp (e1 : M.ca_edge, e2 : M.ca_edge) : order =
    case Int.compare (#target e1, #target e2) of
      EQUAL =>
        (case listCmp guardCmp (#guards e1, #guards e2) of
           EQUAL => listCmp updateCmp (#updates e1, #updates e2)
         | ord => ord)
    | ord => ord

  fun checkEdcAndCollectSiblings
      (typeName : XmlName.qname,
       expandSubst : M.elem_decl -> M.elem_decl list,
       rootP : M.particle) : XmlName.qname list =
    let
      val seenTypes = ref (M.qEmpty : XmlName.qname M.qmap)
      val siblingsRev = ref ([] : XmlName.qname list)

      fun recordElem (d : M.elem_decl) =
        let val q = #name d
        in
          (case M.qFind (!seenTypes, q) of
             NONE =>
               (seenTypes := M.qInsert (!seenTypes, q, #typeName d);
                siblingsRev := q :: !siblingsRev)
           | SOME prevTy =>
               if M.qnameEq (prevTy, #typeName d) then ()
               else
                 M.schemaFail ("cos-element-consistent",
                   "Complex type " ^ M.formatQName typeName ^
                   " declares element " ^ M.formatQName q ^
                   " with inconsistent types " ^ M.formatQName prevTy ^
                   " and " ^ M.formatQName (#typeName d),
                   NONE))
        end

      fun walk (depth : int, M.Particle {term, max, ...}) =
        if depth > maxParticleDepth then
          M.schemaFail ("cos-content-model-limit",
            "Content model nesting depth exceeded in " ^ M.formatQName typeName, NONE)
        else if max = M.Bounded 0 then ()
        else
          case term of
            M.PEmpty => ()
          | M.PWildcard _ => ()
          | M.PElement d =>
              (recordElem d;
               List.app recordElem (expandSubst d))
          | M.PSequence ps => List.app (fn p => walk (depth + 1, p)) ps
          | M.PChoice ps => List.app (fn p => walk (depth + 1, p)) ps
          | M.PAll ps => List.app (fn p => walk (depth + 1, p)) ps
    in
      walk (0, rootP);
      List.rev (!siblingsRev)
    end

  fun attachSiblingsWc (sibs : XmlName.qname list, w : M.wildcard) : M.wildcard =
    {
      ns = #ns w,
      disallowedNames = #disallowedNames w,
      disallowDefined = #disallowDefined w,
      disallowDefinedSibling = #disallowDefinedSibling w,
      processContents = #processContents w,
      definedSiblings = sibs
    }

  fun attachSiblingsOc (sibs : XmlName.qname list, oc : M.open_content_mode) : M.open_content_mode =
    case oc of
      M.OCNone => M.OCNone
    | M.OCInterleave w => M.OCInterleave (attachSiblingsWc (sibs, w))
    | M.OCSuffix w => M.OCSuffix (attachSiblingsWc (sibs, w))

  fun attachSiblingsParticle (sibs : XmlName.qname list, M.Particle {term, min, max}) : M.particle =
    let
      val term' =
        case term of
          M.PEmpty => M.PEmpty
        | M.PElement d => M.PElement d
        | M.PWildcard w => M.PWildcard (attachSiblingsWc (sibs, w))
        | M.PSequence ps => M.PSequence (List.map (fn p => attachSiblingsParticle (sibs, p)) ps)
        | M.PChoice ps => M.PChoice (List.map (fn p => attachSiblingsParticle (sibs, p)) ps)
        | M.PAll ps => M.PAll (List.map (fn p => attachSiblingsParticle (sibs, p)) ps)
    in
      M.Particle {term = term', min = min, max = max}
    end

  (* ---- Counting Glushkov Automaton compilation ---- *)

  fun checkEdgeListUpa (xsd1_0 : bool,
                        isGlobalDefined : XmlName.qname -> bool,
                        typeName : XmlName.qname,
                        positions : M.ca_pos_kind vector,
                        edges : M.ca_edge list) : unit =
    let
      val elemBucketsRef = ref (M.qEmpty : M.ca_edge list M.qmap)
      val wildEdgesRef = ref ([] : (M.ca_edge * M.wildcard) list)
      val elemEdgesRef = ref ([] : (M.ca_edge * M.elem_decl * M.elem_decl list) list)

      fun indexEdge (e : M.ca_edge) =
        case Vector.sub (positions, #target e) of
          M.PosElem {decl, matches} =>
            (elemEdgesRef := (e, decl, matches) :: !elemEdgesRef;
             List.app (fn d =>
               let
                 val q = #name d
                 val prev = Option.getOpt (M.qFind (!elemBucketsRef, q), [])
               in
                 elemBucketsRef := M.qInsert (!elemBucketsRef, q, e :: prev)
               end) matches)
        | M.PosWild w =>
            wildEdgesRef := (e, w) :: !wildEdgesRef

      val () = List.app indexEdge edges

      fun checkElemBucket (q : XmlName.qname, es : M.ca_edge list, ()) =
        let
          fun checkPairs [] = ()
            | checkPairs (e1 :: rest) =
                (List.app (fn e2 =>
                  if #target e1 <> #target e2 andalso
                     guardsCompatible (#guards e1 @ #guards e2)
                  then
                    M.schemaFail ("cos-nonambig",
                      "Unique Particle Attribution violation in " ^ M.formatQName typeName ^
                      ": ambiguous element particles matching " ^ M.formatQName q,
                      NONE)
                  else ()) rest;
                 checkPairs rest)
        in
          case es of
            [] => ()
          | [_] => ()
          | _ => checkPairs es
        end

      val () = M.qFold checkElemBucket () (!elemBucketsRef)

      fun checkWildPairs [] = ()
        | checkWildPairs ((e1, w1) :: rest) =
            (List.app (fn (e2, w2) =>
              if #target e1 <> #target e2 andalso
                 guardsCompatible (#guards e1 @ #guards e2) andalso
                 M.wildcardsOverlap (w1, w2)
              then
                M.schemaFail ("cos-nonambig",
                  "Unique Particle Attribution violation in " ^ M.formatQName typeName ^
                  ": ambiguous overlapping wildcard particles",
                  NONE)
              else ()) rest;
             checkWildPairs rest)

      val wildEdges = !wildEdgesRef
      val () = checkWildPairs wildEdges
    in
      if xsd1_0 andalso not (null wildEdges) then
        let val elemEdges = !elemEdgesRef
        in
          List.app (fn (we, w) =>
            List.app (fn (ee, decl, matches) =>
              if guardsCompatible (#guards we @ #guards ee) andalso
                 List.exists (fn d => M.wildcardMatches isGlobalDefined w (#name d)) matches
              then
                M.schemaFail ("cos-nonambig",
                  "Unique Particle Attribution violation in " ^ M.formatQName typeName ^
                  ": XSD 1.0 UPA violation between element " ^ M.formatQName (#name decl) ^
                  " and wildcard",
                  NONE)
              else ()) elemEdges) wildEdges
        end
      else ()
    end

  fun unwrapSingle (p as M.Particle {term, min, max}) : M.particle =
    if min = 1 andalso max = M.Bounded 1 then
      case term of
        M.PSequence [sub] => unwrapSingle sub
      | M.PChoice [sub] => unwrapSingle sub
      | _ => p
    else p

  fun compileContentModel
      {xsd1_0 : bool,
       isGlobalDefined : XmlName.qname -> bool,
       expandSubst : M.elem_decl -> M.elem_decl list,
       typeName : XmlName.qname,
       particle : M.particle,
       openContent : M.open_content_mode} : M.compiled_cm =
    let
      val sibs = checkEdcAndCollectSiblings (typeName, expandSubst, particle)
      val oc = attachSiblingsOc (sibs, openContent)
      val p0 = unwrapSingle (attachSiblingsParticle (sibs, particle))
    in
      case p0 of
        M.Particle {term = M.PEmpty, ...} => M.CMEmpty oc
      | M.Particle {max = M.Bounded 0, ...} => M.CMEmpty oc
      | M.Particle {term = M.PAll children, min = allMin, max = allMax} =>
          let
            val () =
              if (allMin <> 0 andalso allMin <> 1) orelse allMax <> M.Bounded 1 then
                M.schemaFail ("cos-all-limited",
                  "<xs:all> in " ^ M.formatQName typeName ^ " must have minOccurs 0 or 1 and maxOccurs 1",
                  NONE)
              else ()
            fun buildAllItem (M.Particle {term = t, min = mn, max = mx}) : M.all_item option =
              if mx = M.Bounded 0 then NONE
              else
                let
                  val () =
                    if xsd1_0 then
                      (case mx of
                         M.Bounded 1 => ()
                       | _ =>
                           M.schemaFail ("cos-all-limited",
                             "XSD 1.0 forbids maxOccurs > 1 inside <xs:all> in " ^ M.formatQName typeName,
                             NONE))
                    else ()
                in
                  case t of
                    M.PElement d =>
                      SOME {posKind = M.PosElem {decl = d, matches = expandSubst d}, min = mn, max = mx}
                  | M.PWildcard w =>
                      if xsd1_0 then
                        M.schemaFail ("cos-all-limited",
                          "XSD 1.0 forbids <xs:any> wildcard inside <xs:all> in " ^ M.formatQName typeName,
                          NONE)
                      else SOME {posKind = M.PosWild w, min = mn, max = mx}
                  | _ =>
                      M.schemaFail ("cos-all-limited",
                        "<xs:all> in " ^ M.formatQName typeName ^ " may only contain <xs:element> or <xs:any>",
                        NONE)
                end
            val itemsList = List.mapPartial buildAllItem children
            val itemsVec = Vector.fromList itemsList
            (* Check UPA across <xs:all> items in O(M log M) and build elemIndex. *)
            val elemIndexRef = ref (M.qEmpty : (int * M.elem_decl) M.qmap)
            val wildItemsRev = ref ([] : M.wildcard list)
            val elemItemsRev = ref ([] : (M.elem_decl * M.elem_decl list) list)
            val () =
              Vector.appi (fn (idx, it) =>
                case #posKind it of
                  M.PosElem {decl, matches} =>
                    (elemItemsRev := (decl, matches) :: !elemItemsRev;
                     List.app (fn d =>
                       let val q = #name d
                       in
                         case M.qFind (!elemIndexRef, q) of
                           SOME (prevIdx, _) =>
                             if prevIdx <> idx then
                               M.schemaFail ("cos-nonambig",
                                 "Unique Particle Attribution violation in <xs:all> of " ^
                                 M.formatQName typeName ^ ": ambiguous element " ^ M.formatQName q,
                                 NONE)
                             else ()
                         | NONE =>
                             elemIndexRef := M.qInsert (!elemIndexRef, q, (idx, d))
                       end) matches)
                | M.PosWild w =>
                    wildItemsRev := w :: !wildItemsRev) itemsVec
            fun checkAllWildPairs [] = ()
              | checkAllWildPairs (w1 :: rest) =
                  (List.app (fn w2 =>
                    if M.wildcardsOverlap (w1, w2) then
                      M.schemaFail ("cos-nonambig",
                        "Unique Particle Attribution violation in <xs:all> of " ^
                        M.formatQName typeName ^ ": ambiguous overlapping wildcard particles",
                        NONE)
                    else ()) rest;
                   checkAllWildPairs rest)
            val wildItems = List.rev (!wildItemsRev)
            val () = checkAllWildPairs wildItems
            val () =
              if xsd1_0 andalso not (null wildItems) then
                List.app (fn w =>
                  List.app (fn (decl, matches) =>
                    if List.exists (fn d => M.wildcardMatches isGlobalDefined w (#name d)) matches then
                      M.schemaFail ("cos-nonambig",
                        "Unique Particle Attribution violation in <xs:all> of " ^
                        M.formatQName typeName ^ ": XSD 1.0 UPA violation between element " ^
                        M.formatQName (#name decl) ^ " and wildcard",
                        NONE)
                    else ()) (!elemItemsRev)) wildItems
              else ()
          in
            M.CMAll {
              allMin = allMin,
              items = itemsVec,
              elemIndex = !elemIndexRef,
              openContent = oc
            }
          end
      | _ =>
          let
            val posRev = ref ([] : M.ca_pos_kind list)
            val numPos = ref 0
            val capsRev = ref ([] : int list)
            val numCounters = ref 0
            val rawEdgesRev = ref ([] : (int * M.ca_edge) list)
            val edgeCount = ref 0

            fun allocPos (pk : M.ca_pos_kind) : int =
              let val id = !numPos
              in
                numPos := id + 1;
                posRev := pk :: !posRev;
                id
              end

            fun allocCounter (cap : int) : int =
              let val id = !numCounters
              in
                numCounters := id + 1;
                capsRev := cap :: !capsRev;
                id
              end

            fun addEdge (src : int, e : M.ca_edge) : unit =
              let val n = !edgeCount
              in
                if n >= maxEdgesPerModel then
                  M.schemaFail ("cos-content-model-limit",
                    "Content model edge limit (" ^ Int.toString maxEdgesPerModel ^
                    ") exceeded in " ^ M.formatQName typeName, NONE)
                else
                  (edgeCount := n + 1;
                   rawEdgesRev := (src, e) :: !rawEdgesRev)
              end

            type glushkov = {
              nullable : bool,
              first : (int * M.counter_update list) list,
              last : (int * M.counter_guard list * M.counter_update list) list
            }

            fun compileTerm (t : M.particle_term) : glushkov =
              case t of
                M.PEmpty => {nullable = true, first = [], last = []}
              | M.PElement d =>
                  let val p = allocPos (M.PosElem {decl = d, matches = expandSubst d})
                  in {nullable = false, first = [(p, [])], last = [(p, [], [])]} end
              | M.PWildcard w =>
                  let val p = allocPos (M.PosWild w)
                  in {nullable = false, first = [(p, [])], last = [(p, [], [])]} end
              | M.PChoice ps =>
                  let
                    val gs = List.map compileParticle ps
                  in
                    {
                      nullable = List.exists #nullable gs,
                      first = List.concat (List.map #first gs),
                      last = List.concat (List.map #last gs)
                    }
                  end
              | M.PSequence ps =>
                  let
                    val gs = List.map compileParticle ps
                    val gv = Vector.fromList gs
                    val n = Vector.length gv
                    (* Connect every i < j where i+1 .. j-1 are all nullable. *)
                    fun connectFrom i =
                      if i >= n then ()
                      else
                        let
                          val gi = Vector.sub (gv, i)
                          fun connectTo j =
                            if j >= n then ()
                            else
                              let
                                val gj = Vector.sub (gv, j)
                                val () =
                                  List.app (fn (p, exitG, exitU) =>
                                    List.app (fn (q, enterU) =>
                                      addEdge (p, {target = q, guards = exitG, updates = exitU @ enterU}))
                                      (#first gj))
                                    (#last gi)
                              in
                                if #nullable gj then connectTo (j + 1) else ()
                              end
                        in
                          connectTo (i + 1);
                          connectFrom (i + 1)
                        end
                    val () = connectFrom 0
                    fun collectFirst (j, acc) =
                      if j >= n then List.concat (List.rev acc)
                      else
                        let val gj = Vector.sub (gv, j)
                        in
                          if #nullable gj then collectFirst (j + 1, #first gj :: acc)
                          else List.concat (List.rev (#first gj :: acc))
                        end
                    fun collectLast (i, acc) =
                      if i < 0 then List.concat acc
                      else
                        let val gi = Vector.sub (gv, i)
                        in
                          if #nullable gi then collectLast (i - 1, #last gi :: acc)
                          else List.concat (#last gi :: acc)
                        end
                  in
                    {
                      nullable = List.all #nullable gs,
                      first = collectFirst (0, []),
                      last = collectLast (n - 1, [])
                    }
                  end
              | M.PAll _ =>
                  M.schemaFail ("cos-all-limited",
                    "<xs:all> cannot be nested inside sequence or choice in " ^
                    M.formatQName typeName,
                    NONE)

            and compileParticle (M.Particle {term, min, max}) : glushkov =
              if max = M.Bounded 0 then
                {nullable = true, first = [], last = []}
              else
                let val g = compileTerm term
                in
                  if null (#first g) then
                    {nullable = (min = 0) orelse #nullable g, first = [], last = []}
                  else if min = 1 andalso max = M.Bounded 1 then g
                  else if min = 0 andalso max = M.Bounded 1 then
                    {nullable = true, first = #first g, last = #last g}
                  else if max = M.Unbounded andalso (min <= 1 orelse #nullable g) then
                    let
                      val () =
                        List.app (fn (p, exitG, exitU) =>
                          List.app (fn (q, enterU) =>
                            addEdge (p, {target = q, guards = exitG, updates = exitU @ enterU}))
                            (#first g))
                          (#last g)
                    in
                      {
                        nullable = (min = 0) orelse #nullable g,
                        first = #first g,
                        last = #last g
                      }
                    end
                  else
                    (* General counted particle: allocate one counter register c! *)
                    let
                      val effMin = if #nullable g then 0 else min
                      val satCap =
                        case max of
                          M.Bounded m => m
                        | M.Unbounded => effMin
                      val c = allocCounter satCap
                      val loopGuard =
                        case max of
                          M.Unbounded => []
                        | M.Bounded m => [M.Lt (c, m)]
                      val () =
                        List.app (fn (p, exitG, exitU) =>
                          List.app (fn (q, enterU) =>
                            addEdge (p, {
                              target = q,
                              guards = exitG @ loopGuard,
                              updates = exitU @ (M.Inc c :: enterU)
                            }))
                            (#first g))
                          (#last g)
                      val exitGuard = if effMin > 1 then [M.Gte (c, effMin)] else []
                      val first' =
                        List.map (fn (q, enterU) => (q, M.SetOne c :: enterU)) (#first g)
                      val last' =
                        List.map (fn (p, exitG, exitU) =>
                          (p, exitG @ exitGuard, exitU @ [M.Reset c])) (#last g)
                    in
                      {
                        nullable = (effMin = 0),
                        first = first',
                        last = last'
                      }
                    end
                end

            val rootG = compileParticle p0
            val nPos = !numPos
            val positions = Vector.fromList (List.rev (!posRev))
            val counterCaps = Vector.fromList (List.rev (!capsRev))
            val edgeBuckets = Array.array (nPos, [] : M.ca_edge list)
            val () =
              List.app (fn (src, e) =>
                Array.update (edgeBuckets, src, e :: Array.sub (edgeBuckets, src)))
                (List.rev (!rawEdgesRev))
            val edgesVec =
              Vector.tabulate (nPos, fn i =>
                ListSort.sortUnique edgeCmp (List.rev (Array.sub (edgeBuckets, i))))
            val startEdges =
              ListSort.sortUnique edgeCmp
                (List.map (fn (q, enterU) => {target = q, guards = [], updates = enterU}) (#first rootG))
            val finalBuckets = Array.array (nPos, [] : M.counter_guard list list)
            val () =
              List.app (fn (p, exitG, _) =>
                Array.update (finalBuckets, p, exitG :: Array.sub (finalBuckets, p)))
                (#last rootG)
            val finalVec =
              Vector.tabulate (nPos, fn i =>
                ListSort.sortUnique (listCmp guardCmp) (List.rev (Array.sub (finalBuckets, i))))

            (* Compile-time weakened UPA verification. *)
            val () = checkEdgeListUpa (xsd1_0, isGlobalDefined, typeName, positions, startEdges)
            val () =
              Vector.appi (fn (_, es) =>
                checkEdgeListUpa (xsd1_0, isGlobalDefined, typeName, positions, es))
                edgesVec
          in
            M.CMRegular {
              positions = positions,
              numCounters = !numCounters,
              counterCaps = counterCaps,
              startNullable = #nullable rootG,
              startEdges = startEdges,
              edges = edgesVec,
              finalGuards = finalVec,
              openContent = oc
            }
          end
    end

  (* ---- Runtime Counting Automaton execution ---- *)

  fun compareIntVec (a : int vector, b : int vector) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
      val nMin = Int.min (na, nb)
      fun loop i =
        if i >= nMin then Int.compare (na, nb)
        else
          case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  structure CfgSet = OrdSetFn (struct
    type ord_key = int * int vector
    fun compare ((p1, v1), (p2, v2)) =
      case Int.compare (p1, p2) of
        EQUAL => compareIntVec (v1, v2)
      | ord => ord
  end)

  datatype cm_state =
      EmptyState of {inSuffix : bool}
    | RegularState of {configs : (int * int vector) list, inSuffix : bool}
    | AllState of {counts : int IntMap.map, totalExplicit : int, inSuffix : bool}

  datatype step_outcome =
      StepElem of M.elem_decl * cm_state
    | StepWildcard of M.wildcard * cm_state
    | StepError of string

  fun start (cm : M.compiled_cm) : cm_state =
    case cm of
      M.CMEmpty _ => EmptyState {inSuffix = false}
    | M.CMRegular ca =>
        let val zeros = Vector.tabulate (#numCounters ca, fn _ => 0)
        in RegularState {configs = [(~1, zeros)], inSuffix = false} end
    | M.CMAll _ =>
        AllState {counts = IntMap.empty, totalExplicit = 0, inSuffix = false}

  fun guardsHold (gs : M.counter_guard list, cvec : int vector) : bool =
    List.all (fn g =>
      case g of
        M.Gte (c, k) => Vector.sub (cvec, c) >= k
      | M.Lt (c, m) => Vector.sub (cvec, c) < m) gs

  fun applyUpdates (caps : int vector, us : M.counter_update list, cvec : int vector) : int vector =
    if null us then cvec
    else
      let
        val arr = Array.tabulate (Vector.length cvec, fn i => Vector.sub (cvec, i))
        fun runOne u =
          case u of
            M.SetOne c => Array.update (arr, c, 1)
          | M.Reset c => Array.update (arr, c, 0)
          | M.Inc c =>
              let
                val cur = Array.sub (arr, c)
                val cap = Vector.sub (caps, c)
              in
                Array.update (arr, c, if cur < cap then cur + 1 else cap)
              end
        val () = List.app runOne us
      in
        Vector.tabulate (Array.length arr, fn i => Array.sub (arr, i))
      end

  fun isAcceptingRegular (ca : M.regular_ca, configs : (int * int vector) list) : bool =
    List.exists (fn (pos, cvec) =>
      if pos < 0 then #startNullable ca
      else
        List.exists (fn exitG => guardsHold (exitG, cvec))
          (Vector.sub (#finalGuards ca, pos))) configs

  fun countAt (counts : int IntMap.map, i : int) : int =
    Option.getOpt (IntMap.find (counts, i), 0)

  fun isAcceptingAll (a : M.all_ca, counts : int IntMap.map, totalExplicit : int) : bool =
    (#allMin a = 0 andalso totalExplicit = 0) orelse
    let
      val items = #items a
      val n = Vector.length items
      fun loop i =
        if i >= n then true
        else if countAt (counts, i) < #min (Vector.sub (items, i)) then false
        else loop (i + 1)
    in
      loop 0
    end

  exception StateLimitHit

  fun step (maxStates : int option,
            isGlobalDefined : XmlName.qname -> bool,
            cm : M.compiled_cm,
            state : cm_state,
            q : XmlName.qname) : step_outcome =
    case (cm, state) of
      (M.CMEmpty oc, EmptyState _) =>
        (case oc of
           M.OCNone =>
             StepError ("Unexpected element " ^ M.formatQName q ^ " in empty content model")
         | M.OCInterleave w =>
             if M.wildcardMatches isGlobalDefined w q then
               StepWildcard (w, EmptyState {inSuffix = false})
             else StepError ("Element " ^ M.formatQName q ^ " does not match openContent wildcard")
         | M.OCSuffix w =>
             if M.wildcardMatches isGlobalDefined w q then
               StepWildcard (w, EmptyState {inSuffix = true})
             else StepError ("Element " ^ M.formatQName q ^ " does not match openContent wildcard"))
    | (M.CMRegular ca, RegularState {configs, inSuffix}) =>
        if inSuffix then
          (case #openContent ca of
             M.OCSuffix w =>
               if M.wildcardMatches isGlobalDefined w q then
                 StepWildcard (w, RegularState {configs = [], inSuffix = true})
               else StepError ("Element " ^ M.formatQName q ^ " does not match openContent suffix wildcard")
           | _ => StepError ("Unexpected element " ^ M.formatQName q))
        else
          (let
             val positions = #positions ca
             val caps = #counterCaps ca
             val elemDeclRef = ref (NONE : M.elem_decl option)
             val elemCfgsRef = ref CfgSet.empty
             val wildRef = ref (NONE : M.wildcard option)
             val wildCfgsRef = ref CfgSet.empty

             fun addChecked (setRef : CfgSet.set ref, cfg : int * int vector) : unit =
               let val next = CfgSet.add (!setRef, cfg)
               in
                 setRef := next;
                 case maxStates of
                   NONE => ()
                 | SOME lim =>
                     if CfgSet.size next > lim then raise StateLimitHit else ()
               end

             fun processConfig (pos, cvec) =
               let
                 val outEdges =
                   if pos < 0 then #startEdges ca
                   else Vector.sub (#edges ca, pos)
                 fun tryEdge (e : M.ca_edge) =
                   if not (guardsHold (#guards e, cvec)) then ()
                   else
                     case Vector.sub (positions, #target e) of
                       M.PosElem {matches, ...} =>
                         (case posMatchElem (matches, q) of
                            SOME d =>
                              let val nc = applyUpdates (caps, #updates e, cvec)
                              in
                                (if not (isSome (!elemDeclRef)) then elemDeclRef := SOME d else ());
                                addChecked (elemCfgsRef, (#target e, nc))
                              end
                          | NONE => ())
                     | M.PosWild w =>
                         if isSome (!elemDeclRef) then ()
                         else if M.wildcardMatches isGlobalDefined w q then
                           let val nc = applyUpdates (caps, #updates e, cvec)
                           in
                             (if not (isSome (!wildRef)) then wildRef := SOME w else ());
                             addChecked (wildCfgsRef, (#target e, nc))
                           end
                         else ()
               in
                 List.app tryEdge outEdges
               end
             val () = List.app processConfig configs
           in
             case !elemDeclRef of
               SOME d =>
                 StepElem (d, RegularState {configs = CfgSet.toList (!elemCfgsRef), inSuffix = false})
             | NONE =>
                 (case !wildRef of
                    SOME w =>
                      StepWildcard (w, RegularState {configs = CfgSet.toList (!wildCfgsRef), inSuffix = false})
                  | NONE =>
                      (case #openContent ca of
                         M.OCInterleave w =>
                           if M.wildcardMatches isGlobalDefined w q then
                             StepWildcard (w, RegularState {configs = configs, inSuffix = false})
                           else StepError ("Unexpected element " ^ M.formatQName q)
                       | M.OCSuffix w =>
                           if isAcceptingRegular (ca, configs) andalso
                              M.wildcardMatches isGlobalDefined w q
                           then
                             StepWildcard (w, RegularState {configs = [], inSuffix = true})
                           else StepError ("Unexpected element " ^ M.formatQName q)
                       | M.OCNone =>
                           StepError ("Unexpected element " ^ M.formatQName q)))
           end
           handle StateLimitHit =>
             StepError "Counting Automaton exceeded maxCounterStates limit")
    | (M.CMAll a, AllState {counts, totalExplicit, inSuffix}) =>
        if inSuffix then
          (case #openContent a of
             M.OCSuffix w =>
               if M.wildcardMatches isGlobalDefined w q then
                 StepWildcard (w, AllState {counts = counts, totalExplicit = totalExplicit, inSuffix = true})
               else StepError ("Element " ^ M.formatQName q ^ " does not match openContent suffix wildcard")
           | _ => StepError ("Unexpected element " ^ M.formatQName q))
        else
          let
            val items = #items a
            val n = Vector.length items
            fun hasRoom (i : int, mx : M.max_occurs) : bool =
              case mx of
                M.Unbounded => true
              | M.Bounded m => countAt (counts, i) < m
            fun incAt (i : int) : int IntMap.map =
              let
                val it = Vector.sub (items, i)
                val cur = countAt (counts, i)
                val next =
                  case #max it of
                    M.Bounded _ => cur + 1
                  | M.Unbounded => if cur < #min it then cur + 1 else cur
              in
                IntMap.insert (counts, i, next)
              end
            val elemMatchOpt =
              case M.qFind (#elemIndex a, q) of
                SOME (i, d) =>
                  if hasRoom (i, #max (Vector.sub (items, i))) then SOME (i, d)
                  else NONE
              | NONE => NONE
            fun findWild i =
              if i >= n then NONE
              else
                let val it = Vector.sub (items, i)
                in
                  case #posKind it of
                    M.PosWild w =>
                      if hasRoom (i, #max it) andalso M.wildcardMatches isGlobalDefined w q then
                        SOME (i, w)
                      else findWild (i + 1)
                  | M.PosElem _ => findWild (i + 1)
                end
          in
            case elemMatchOpt of
              SOME (i, d) =>
                StepElem (d, AllState {
                  counts = incAt i,
                  totalExplicit = totalExplicit + 1,
                  inSuffix = false
                })
            | NONE =>
                (case findWild 0 of
                   SOME (i, w) =>
                     StepWildcard (w, AllState {
                       counts = incAt i,
                       totalExplicit = totalExplicit + 1,
                       inSuffix = false
                     })
                 | NONE =>
                     (case #openContent a of
                        M.OCInterleave w =>
                          if M.wildcardMatches isGlobalDefined w q then
                            StepWildcard (w, AllState {
                              counts = counts, totalExplicit = totalExplicit, inSuffix = false
                            })
                          else StepError ("Unexpected element " ^ M.formatQName q ^ " in <xs:all>")
                      | M.OCSuffix w =>
                          if isAcceptingAll (a, counts, totalExplicit) andalso
                             M.wildcardMatches isGlobalDefined w q
                          then
                            StepWildcard (w, AllState {
                              counts = counts, totalExplicit = totalExplicit, inSuffix = true
                            })
                          else StepError ("Unexpected element " ^ M.formatQName q ^ " in <xs:all>")
                      | M.OCNone =>
                          StepError ("Unexpected element " ^ M.formatQName q ^ " in <xs:all>")))
          end
    | _ => StepError ("Internal content model state mismatch on " ^ M.formatQName q)

  fun finish (cm : M.compiled_cm, state : cm_state) : bool =
    case (cm, state) of
      (M.CMEmpty _, _) => true
    | (M.CMRegular ca, RegularState {configs, inSuffix}) =>
        inSuffix orelse isAcceptingRegular (ca, configs)
    | (M.CMAll a, AllState {counts, totalExplicit, inSuffix}) =>
        inSuffix orelse isAcceptingAll (a, counts, totalExplicit)
    | _ => false
end
