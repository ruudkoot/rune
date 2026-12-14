(* Counting Automata content-model compiler, extended <xs:all>, <xs:openContent>,
   Element Declarations Consistent (EDC), and XSD 1.1 weakened UPA checker.

   Bounded occurrence indicators (`minOccurs`, `maxOccurs`) are represented with
   explicit counter registers rather than state unfolding, so `maxOccurs="100000"`
   compiles in O(particles) space and validates in O(1) per element. *)
structure XsdAutomaton =
struct
  structure M = XsdModel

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

  fun elemMatchesOverlap (m1 : M.elem_decl list, m2 : M.elem_decl list) : bool =
    List.exists (fn d1 => List.exists (fn d2 => M.qnameEq (#name d1, #name d2)) m2) m1

  fun positionsConflict (xsd1_0 : bool, isGlobalDefined : XmlName.qname -> bool,
                         p1 : M.ca_pos_kind, p2 : M.ca_pos_kind) : string option =
    case (p1, p2) of
      (M.PosElem e1, M.PosElem e2) =>
        if elemMatchesOverlap (#matches e1, #matches e2) then
          SOME ("ambiguous element particles " ^ M.formatQName (#name (#decl e1)) ^
                " and " ^ M.formatQName (#name (#decl e2)))
        else NONE
    | (M.PosWild w1, M.PosWild w2) =>
        if M.wildcardsOverlap (w1, w2) then
          SOME "ambiguous overlapping wildcard particles"
        else NONE
    | (M.PosElem e, M.PosWild w) =>
        if xsd1_0 andalso
           List.exists (fn d => M.wildcardMatches isGlobalDefined w (#name d)) (#matches e)
        then
          SOME ("XSD 1.0 UPA violation between element " ^ M.formatQName (#name (#decl e)) ^
                " and wildcard")
        else NONE
    | (M.PosWild w, M.PosElem e) =>
        if xsd1_0 andalso
           List.exists (fn d => M.wildcardMatches isGlobalDefined w (#name d)) (#matches e)
        then
          SOME ("XSD 1.0 UPA violation between wildcard and element " ^
                M.formatQName (#name (#decl e)))
        else NONE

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

      fun walk (M.Particle {term, max, ...}) =
        if max = M.Bounded 0 then ()
        else
          case term of
            M.PEmpty => ()
          | M.PWildcard _ => ()
          | M.PElement d =>
              (recordElem d;
               List.app recordElem (expandSubst d))
          | M.PSequence ps => List.app walk ps
          | M.PChoice ps => List.app walk ps
          | M.PAll ps => List.app walk ps
    in
      walk rootP;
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
      fun checkPairs [] = ()
        | checkPairs (e1 :: rest) =
            (List.app (fn e2 =>
              if #target e1 = #target e2 then ()
              else if guardsCompatible (#guards e1 @ #guards e2) then
                case positionsConflict (xsd1_0, isGlobalDefined,
                       Vector.sub (positions, #target e1),
                       Vector.sub (positions, #target e2)) of
                  SOME reason =>
                    M.schemaFail ("cos-nonambig",
                      "Unique Particle Attribution violation in " ^ M.formatQName typeName ^
                      ": " ^ reason,
                      NONE)
                | NONE => ()
              else ()) rest;
             checkPairs rest)
    in
      checkPairs edges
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
            (* Check UPA across every pair of items in <xs:all>. *)
            fun checkAllUpa [] = ()
              | checkAllUpa (it1 :: rest) =
                  (List.app (fn it2 =>
                    case positionsConflict (xsd1_0, isGlobalDefined, #posKind it1, #posKind it2) of
                      SOME reason =>
                        M.schemaFail ("cos-nonambig",
                          "Unique Particle Attribution violation in <xs:all> of " ^
                          M.formatQName typeName ^ ": " ^ reason,
                          NONE)
                    | NONE => ()) rest;
                   checkAllUpa rest)
            val () = checkAllUpa itemsList
          in
            M.CMAll {
              allMin = allMin,
              items = Vector.fromList itemsList,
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
              rawEdgesRev := (src, e) :: !rawEdgesRev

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
                  if min = 1 andalso max = M.Bounded 1 then g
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
            val edgesVec = Vector.tabulate (nPos, fn i => List.rev (Array.sub (edgeBuckets, i)))
            val startEdges =
              List.map (fn (q, enterU) => {target = q, guards = [], updates = enterU}) (#first rootG)
            val finalBuckets = Array.array (nPos, [] : M.counter_guard list list)
            val () =
              List.app (fn (p, exitG, _) =>
                Array.update (finalBuckets, p, exitG :: Array.sub (finalBuckets, p)))
                (#last rootG)
            val finalVec = Vector.tabulate (nPos, fn i => List.rev (Array.sub (finalBuckets, i)))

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

  datatype cm_state =
      EmptyState of {inSuffix : bool}
    | RegularState of {configs : (int * int vector) list, inSuffix : bool}
    | AllState of {counts : int vector, totalExplicit : int, inSuffix : bool}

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
    | M.CMAll a =>
        let val zeros = Vector.tabulate (Vector.length (#items a), fn _ => 0)
        in AllState {counts = zeros, totalExplicit = 0, inSuffix = false} end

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

  fun sameIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun loop i =
        if i >= n then true
        else if Vector.sub (a, i) <> Vector.sub (b, i) then false
        else loop (i + 1)
    in
      n = Vector.length b andalso loop 0
    end

  fun dedupConfigs (cfgs : (int * int vector) list) : (int * int vector) list =
    let
      fun exists ((p, v), xs) =
        List.exists (fn (p', v') => p = p' andalso sameIntVec (v, v')) xs
      fun loop ([], acc) = List.rev acc
        | loop (x :: rest, acc) =
            if exists (x, acc) then loop (rest, acc)
            else loop (rest, x :: acc)
    in
      loop (cfgs, [])
    end

  fun isAcceptingRegular (ca : M.regular_ca, configs : (int * int vector) list) : bool =
    List.exists (fn (pos, cvec) =>
      if pos < 0 then #startNullable ca
      else
        List.exists (fn exitG => guardsHold (exitG, cvec))
          (Vector.sub (#finalGuards ca, pos))) configs

  fun isAcceptingAll (a : M.all_ca, counts : int vector, totalExplicit : int) : bool =
    (#allMin a = 0 andalso totalExplicit = 0) orelse
    let
      val items = #items a
      val n = Vector.length items
      fun loop i =
        if i >= n then true
        else if Vector.sub (counts, i) < #min (Vector.sub (items, i)) then false
        else loop (i + 1)
    in
      loop 0
    end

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
          let
            val positions = #positions ca
            val caps = #counterCaps ca
            val elemHits = ref ([] : (M.elem_decl * (int * int vector)) list)
            val wildHits = ref ([] : (M.wildcard * (int * int vector)) list)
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
                             in elemHits := (d, (#target e, nc)) :: !elemHits end
                         | NONE => ())
                    | M.PosWild w =>
                        if M.wildcardMatches isGlobalDefined w q then
                          let val nc = applyUpdates (caps, #updates e, cvec)
                          in wildHits := (w, (#target e, nc)) :: !wildHits end
                        else ()
              in
                List.app tryEdge outEdges
              end
            val () = List.app processConfig configs
            fun checkLimit xs =
              case maxStates of
                NONE => true
              | SOME lim => List.length xs <= lim
          in
            case !elemHits of
              (d, _) :: _ =>
                let val nextCfgs = dedupConfigs (List.map #2 (List.rev (!elemHits)))
                in
                  if checkLimit nextCfgs then
                    StepElem (d, RegularState {configs = nextCfgs, inSuffix = false})
                  else
                    StepError "Counting Automaton exceeded maxCounterStates limit"
                end
            | [] =>
                (case !wildHits of
                   (w, _) :: _ =>
                     let val nextCfgs = dedupConfigs (List.map #2 (List.rev (!wildHits)))
                     in
                       if checkLimit nextCfgs then
                         StepWildcard (w, RegularState {configs = nextCfgs, inSuffix = false})
                       else
                         StepError "Counting Automaton exceeded maxCounterStates limit"
                     end
                 | [] =>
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
              | M.Bounded m => Vector.sub (counts, i) < m
            fun incAt (i : int) : int vector =
              let
                val it = Vector.sub (items, i)
                val cur = Vector.sub (counts, i)
                val next =
                  case #max it of
                    M.Bounded _ => cur + 1
                  | M.Unbounded => if cur < #min it then cur + 1 else cur
              in
                Vector.tabulate (n, fn j => if j = i then next else Vector.sub (counts, j))
              end
            fun findElem i =
              if i >= n then NONE
              else
                let val it = Vector.sub (items, i)
                in
                  case #posKind it of
                    M.PosElem {matches, ...} =>
                      (case posMatchElem (matches, q) of
                         SOME d =>
                           if hasRoom (i, #max it) then SOME (i, d)
                           else findElem (i + 1)
                       | NONE => findElem (i + 1))
                  | M.PosWild _ => findElem (i + 1)
                end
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
            case findElem 0 of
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
