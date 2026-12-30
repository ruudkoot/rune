(* libraries: test/unit test/property *)
(* QuickCheck property tests for lib/collections:
   OrdMap vs sorted association list, OrdSet set-algebra laws, HashTable vs
   IntMap model, InternTable bijection, DynArray/CharBuf/Queue models,
   ListSort/ArraySort/VectorSort stability & permutation, BinarySearch
   partition invariants, and Graph SCC reachability & topological invariants. *)
structure CollectionsProps =
struct
  val smallKey = Gen.intRange (~25, 25)
  val smallVal = Gen.intRange (~50, 50)
  val kvList = Gen.list (Gen.pair (smallKey, smallVal))
  val intList = Gen.list smallKey

  fun showIntList xs = "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"
  fun showKvList kvs =
    "[" ^ String.concatWith ", " (List.map (fn (k, v) => "(" ^ Int.toString k ^ "," ^ Int.toString v ^ ")") kvs) ^ "]"

  (* Reference sorted association list model for OrdMap. *)
  fun modelInsert ([], k, v) = [(k, v)]
    | modelInsert ((k', v') :: rest, k, v) =
        (case Int.compare (k, k') of
           LESS => (k, v) :: (k', v') :: rest
         | EQUAL => (k, v) :: rest
         | GREATER => (k', v') :: modelInsert (rest, k, v))

  fun modelFromList kvs = List.foldl (fn ((k, v), m) => modelInsert (m, k, v)) [] kvs

  fun modelRemove ([], _) = []
    | modelRemove ((k', v') :: rest, k) =
        if k = k' then rest else (k', v') :: modelRemove (rest, k)

  fun modelFind ([], _) = NONE
    | modelFind ((k', v') :: rest, k) = if k = k' then SOME v' else modelFind (rest, k)

  fun propOrdMapModel () =
    Prop.forAllGen (Gen.triple (kvList, kvList, Gen.pair (smallKey, smallKey)),
                    fn (a, b, (lo, hi)) => showKvList a ^ " | " ^ showKvList b ^ " | [" ^ Int.toString lo ^ "," ^ Int.toString hi ^ ")")
      (fn (kvs1, kvs2, (lo, hi)) =>
        let
          val m1 = IntMap.fromList kvs1
          val m2 = IntMap.fromList kvs2
          val ref1 = modelFromList kvs1
          val ref2 = modelFromList kvs2
          val refDel = List.foldl (fn ((k, _), acc) => modelRemove (acc, k)) ref1 kvs2
          val mDel = List.foldl (fn ((k, _), acc) => IntMap.remove (acc, k)) m1 kvs2
          val refRange = List.filter (fn (k, _) => k >= lo andalso k < hi) ref1
          val mRange = List.rev (IntMap.foldRange (fn (k, v, acc) => (k, v) :: acc) [] (lo, hi) m1)
          val uMap = IntMap.unionWith (fn (a, b) => a + b) (m1, m2)
          val iMap = IntMap.interWith (fn (a, b) => a - b) (m1, m2)
          val dMap = IntMap.diff (m1, m2)
          val allKeys = ListSort.sortUnique Int.compare (List.map #1 kvs1 @ List.map #1 kvs2)
          val opsOk =
            List.all (fn k =>
              let
                val o1 = modelFind (ref1, k)
                val o2 = modelFind (ref2, k)
                val wantU =
                  case (o1, o2) of
                    (SOME a, SOME b) => SOME (a + b)
                  | (SOME a, NONE) => SOME a
                  | (NONE, SOME b) => SOME b
                  | (NONE, NONE) => NONE
                val wantI =
                  case (o1, o2) of
                    (SOME a, SOME b) => SOME (a - b)
                  | _ => NONE
                val wantD =
                  case (o1, o2) of
                    (SOME a, NONE) => SOME a
                  | _ => NONE
              in
                IntMap.find (m1, k) = o1
                andalso IntMap.find (uMap, k) = wantU
                andalso IntMap.find (iMap, k) = wantI
                andalso IntMap.find (dMap, k) = wantD
              end) allKeys
          val fnRef = List.find (fn (k, _) => not (k < lo)) ref1
          val lwRef = List.find (fn (k, _) => k < lo) (List.rev ref1)
        in
          Prop.holds
            (IntMap.toList m1 = ref1
             andalso IntMap.size m1 = List.length ref1
             andalso IntMap.toList mDel = refDel
             andalso IntMap.size mDel = List.length refDel
             andalso IntMap.size uMap = List.length (IntMap.toList uMap)
             andalso IntMap.size iMap = List.length (IntMap.toList iMap)
             andalso IntMap.size dMap = List.length (IntMap.toList dMap)
             andalso mRange = refRange
             andalso IntMap.firstNot (fn k => k < lo) m1 = Option.map #1 fnRef
             andalso IntMap.lastWhere (fn k => k < lo) m1 = Option.map #1 lwRef
             andalso opsOk)
        end)

  fun propOrdSetAlgebra () =
    Prop.forAllGen (Gen.triple (intList, intList, intList),
                    fn (a, b, c) => showIntList a ^ " | " ^ showIntList b ^ " | " ^ showIntList c)
      (fn (xs, ys, zs) =>
        let
          val a = IntSet.fromList xs
          val b = IntSet.fromList ys
          val c = IntSet.fromList zs
          val uAB = IntSet.union (a, b)
          val uBA = IntSet.union (b, a)
          val iAB = IntSet.intersection (a, b)
          val iBA = IntSet.intersection (b, a)
          val dAB = IntSet.difference (a, b)
          val distL = IntSet.intersection (a, IntSet.union (b, c))
          val distR = IntSet.union (IntSet.intersection (a, b), IntSet.intersection (a, c))
          val listA = IntSet.toList a
        in
          Prop.holds
            (IntSet.toList uAB = IntSet.toList uBA
             andalso IntSet.toList iAB = IntSet.toList iBA
             andalso IntSet.toList distL = IntSet.toList distR
             andalso IntSet.toList (IntSet.union (iAB, dAB)) = listA
             andalso IntSet.isEmpty (IntSet.intersection (iAB, dAB))
             andalso IntSet.isSubset (a, b) = IntSet.isEmpty dAB
             andalso IntSet.isSubset (a, uAB)
             andalso IntSet.isSubset (iAB, a)
             andalso IntSet.disjoint (a, b) = IntSet.isEmpty iAB
             andalso IntSet.equal (a, b) = (IntSet.isSubset (a, b) andalso IntSet.isSubset (b, a))
             andalso IntSet.compare (a, b) = List.collate Int.compare (listA, IntSet.toList b)
             andalso IntSet.size a = List.length listA
             andalso IntSet.size uAB = List.length (IntSet.toList uAB)
             andalso IntSet.size iAB = List.length (IntSet.toList iAB)
             andalso IntSet.size dAB = List.length (IntSet.toList dAB)
             andalso ListSort.isSorted Int.compare listA)
        end)

  datatype tbl_op = TIns of int * int | TRem of int | TUpd of int * int | TClr

  val tblOpGen =
    Gen.oneOf
      [Gen.map2 TIns (smallKey, smallVal),
       Gen.map TRem smallKey,
       Gen.map2 TUpd (smallKey, smallVal),
       Gen.return TClr]

  fun propHashTableModel () =
    Prop.forAllGen (Gen.list tblOpGen, fn ops => "ops=" ^ Int.toString (List.length ops))
      (fn ops =>
        let
          val t = IntTable.new 4
          fun step (op1, model) =
            case op1 of
              TIns (k, v) => (IntTable.insert (t, k, v); IntMap.insert (model, k, v))
            | TRem k =>
                let
                  val got = IntTable.remove (t, k)
                  val want = IntMap.find (model, k)
                in
                  if got = want then IntMap.remove (model, k)
                  else raise Fail "remove mismatch"
                end
            | TUpd (k, d) =>
                (IntTable.update (t, k, fn NONE => d | SOME x => x + d);
                 IntMap.insertWith (fn (x, y) => x + y) (model, k, d))
            | TClr => (IntTable.clear t; IntMap.empty)
          fun run ([], model) =
                IntTable.size t = IntMap.size model
                andalso IntTable.isEmpty t = IntMap.isEmpty model
                andalso List.all (fn (k, v) => IntTable.find (t, k) = SOME v) (IntMap.toList model)
            | run (op1 :: rest, model) =
                let
                  val m' = step (op1, model)
                in
                  IntTable.size t = IntMap.size m' andalso run (rest, m')
                end
        in
          Prop.holds (run (ops, IntMap.empty))
        end)

  val shortStrGen =
    Gen.map String.implode (Gen.listOf (Gen.intRange (0, 6)) (Gen.map Char.chr (Gen.intRange (97, 102))))

  fun propInternBijection () =
    Prop.forAllGen (Gen.list shortStrGen, fn xs => "n=" ^ Int.toString (List.length xs))
      (fn xs =>
        let
          val t = StringIntern.new 4
          val ids = List.map (fn s => StringIntern.intern (t, s)) xs
          val distinct = ListSort.sortUnique String.compare xs
          val vec = StringIntern.toVector t
          val t2 = StringIntern.fromVector vec
          val roundTrip =
            List.all (fn (s, id) =>
              StringIntern.get (t, id) = s
              andalso StringIntern.find (t, s) = SOME id
              andalso StringIntern.find (t2, s) = SOME id)
              (ListPair.zip (xs, ids))
        in
          Prop.holds
            (StringIntern.size t = List.length distinct
             andalso Vector.length vec = StringIntern.size t
             andalso roundTrip)
        end)

  fun propQueueModel () =
    Prop.forAllGen (Gen.list (Gen.option smallKey), fn ops => "ops=" ^ Int.toString (List.length ops))
      (fn ops =>
        let
          fun go ([], q, model) =
                Queue.toList q = model
                andalso Queue.length q = List.length model
                andalso Queue.size q = List.length model
                andalso Queue.isEmpty q = null model
            | go (SOME x :: rest, q, model) =
                let
                  val q' = Queue.enqueue (q, x)
                  val m' = model @ [x]
                in
                  Queue.peek q' = (case m' of [] => NONE | h :: _ => SOME h)
                  andalso Queue.length q' = List.length m'
                  andalso go (rest, q', m')
                end
            | go (NONE :: rest, q, model) =
                (case (Queue.dequeue q, model) of
                   (NONE, []) => go (rest, q, [])
                 | (SOME (x, q'), y :: ys) => x = y andalso go (rest, q', ys)
                 | _ => false)
        in
          Prop.holds (go (ops, Queue.empty, []))
        end)

  fun propSortsAndBinarySearch () =
    Prop.forAllGen (Gen.pair (intList, smallKey),
                    fn (xs, key) => showIntList xs ^ " | key=" ^ Int.toString key)
      (fn (xs, key) =>
        let
          fun cmpFst ((a, _), (b, _)) = Int.compare (a, b)
          val tagged = List.map (fn (i, x) => (x, i))
                         (ListPair.zip (List.tabulate (List.length xs, fn i => i), xs))
          val lSorted = ListSort.sort cmpFst tagged
          val lUniq = ListSort.sortUnique cmpFst tagged
          val arrStable = Array.fromList tagged
          val () = ArraySort.sort cmpFst arrStable
          val arrInPlace = Array.fromList xs
          val () = ArraySort.sortInPlace Int.compare arrInPlace
          val vTagged = Vector.fromList tagged
          val vSorted = VectorSort.sort cmpFst vTagged
          val vUniq = VectorSort.sortUnique cmpFst vTagged

          (* Stability: for adjacent equal keys, original index strictly increases *)
          fun isStable [] = true
            | isStable [_] = true
            | isStable ((k1, i1) :: (rest as (k2, i2) :: _)) =
                (k1 < k2 orelse (k1 = k2 andalso i1 < i2)) andalso isStable rest

          (* Multiset check via IntMap counts *)
          fun counts list =
            List.foldl (fn (x, m) => IntMap.insertWith (op +) (m, x, 1)) IntMap.empty list

          val sortedInts = List.map #1 lSorted
          val sv = Vector.fromList sortedInts
          val sa = Array.fromList sortedInts
          val n = Vector.length sv
          val lb = BinarySearch.lowerBound Int.compare (sv, key)
          val ub = BinarySearch.upperBound Int.compare (sv, key)
          val fnd = BinarySearch.find Int.compare (sv, key)
          val bsOk =
            lb >= 0 andalso lb <= ub andalso ub <= n
            andalso lb = BinarySearch.lowerBoundArray Int.compare (sa, key)
            andalso ub = BinarySearch.upperBoundArray Int.compare (sa, key)
            andalso List.all (fn i => Vector.sub (sv, i) < key) (List.tabulate (lb, fn i => i))
            andalso List.all (fn j => Vector.sub (sv, lb + j) = key) (List.tabulate (ub - lb, fn j => j))
            andalso List.all (fn j => Vector.sub (sv, ub + j) > key) (List.tabulate (n - ub, fn j => j))
            andalso (case fnd of
                       NONE => lb = ub
                     | SOME i => i >= lb andalso i < ub andalso Vector.sub (sv, i) = key)
            andalso (case BinarySearch.findArray Int.compare (sa, key) of
                       NONE => lb = ub
                     | SOME i => i >= lb andalso i < ub andalso Array.sub (sa, i) = key)
        in
          Prop.holds
            (isStable lSorted
             andalso IntMap.toList (counts sortedInts) = IntMap.toList (counts xs)
             andalso Array.foldr (op ::) [] arrStable = lSorted
             andalso Array.foldr (op ::) [] arrInPlace = sortedInts
             andalso Vector.foldr (op ::) [] vSorted = lSorted
             andalso Vector.foldr (op ::) [] vUniq = lUniq
             andalso ListSort.isSorted Int.compare (List.map #1 lUniq)
             andalso bsOk)
        end)

  val graphGen =
    Gen.bind (Gen.intRange (0, 14)) (fn n =>
      if n = 0 then Gen.return (0, [])
      else
        let
          val edgeGen = Gen.pair (Gen.intRange (0, n - 1), Gen.intRange (0, n - 1))
        in
          Gen.map (fn es => (n, es)) (Gen.listOf (Gen.intRange (0, n * 2)) edgeGen)
        end)

  fun propGraphInvariants () =
    Prop.forAllGen (graphGen, fn (n, es) => "n=" ^ Int.toString n ^ ", m=" ^ Int.toString (List.length es))
      (fn (n, edges) =>
        let
          val adjArr = Array.array (n, [])
          val () = List.app (fn (u, v) => Array.update (adjArr, u, v :: Array.sub (adjArr, u))) edges
          fun neighbors u = Array.sub (adjArr, u)

          (* Reachability matrix by simple BFS from each node *)
          fun canReach (src, dst) =
            let
              val vis = Array.array (n, false)
              fun bfs [] = false
                | bfs (u :: rest) =
                    if u = dst then true
                    else if Array.sub (vis, u) then bfs rest
                    else (Array.update (vis, u, true); bfs (neighbors u @ rest))
            in
              bfs [src]
            end

          val (numComp, compOf) = DigraphOrder.sccInt (n, neighbors)
          val sccOk =
            List.all (fn u =>
              let
                val cu = Array.sub (compOf, u)
              in
                cu >= 0 andalso cu < numComp
                andalso List.all (fn v =>
                  (cu = Array.sub (compOf, v)) = (canReach (u, v) andalso canReach (v, u)))
                  (List.tabulate (n, fn i => i))
                andalso List.all (fn w =>
                  let val cw = Array.sub (compOf, w)
                  in cu = cw orelse cu > cw end)
                  (neighbors u)
              end) (List.tabulate (n, fn i => i))

          (* Permutation invariance of sccs *)
          val nodesAsc = List.tabulate (n, fn i => i)
          val nodesDesc = List.rev nodesAsc
          val sccsPermOk =
            DigraphOrder.sccs Int.compare (nodesAsc, neighbors)
            = DigraphOrder.sccs Int.compare (nodesDesc, fn u => List.rev (neighbors u))

          (* topoSortInt: valid TopoOrder or valid simple directed TopoCycle *)
          val topoOk =
            case DigraphOrder.topoSortInt (n, neighbors) of
              DigraphOrder.TopoOrder ord =>
                let
                  val pos = Array.array (n, ~1)
                  fun fill ([], _) = ()
                    | fill (u :: rest, i) = (Array.update (pos, u, i); fill (rest, i + 1))
                  val () = fill (ord, 0)
                in
                  List.length ord = n
                  andalso List.all (fn u => Array.sub (pos, u) >= 0) nodesAsc
                  andalso List.all (fn (u, v) => Array.sub (pos, u) < Array.sub (pos, v)) edges
                end
            | DigraphOrder.TopoCycle cyc =>
                let
                  val k = List.length cyc
                  val vCyc = Vector.fromList cyc
                  val distinct = List.length (ListSort.sortUnique Int.compare cyc) = k
                  fun hasEdge (u, v) = List.exists (fn w => w = v) (neighbors u)
                  val edgesExist =
                    k >= 1
                    andalso List.all (fn i =>
                      hasEdge (Vector.sub (vCyc, i), Vector.sub (vCyc, (i + 1) mod k)))
                      (List.tabulate (k, fn i => i))
                in
                  distinct andalso edgesExist
                end
        in
          Prop.holds (sccOk andalso sccsPermOk andalso topoOk)
        end)

  fun propPriorityQueueHeapsort () =
    Prop.forAllGen
      (Gen.listOf (Gen.intRange (0, 60)) (Gen.intRange (~50, 50)),
       fn xs => "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]")
      (fn xs =>
        let
          val pq = PriorityQueue.new Int.compare
          val () = List.app (fn x => PriorityQueue.push (pq, x)) xs
          val expected = ListSort.sort Int.compare xs
          val szOk = PriorityQueue.size pq = List.length xs
          val got = PriorityQueue.toSortedList pq
          val drainedOk = PriorityQueue.isEmpty pq andalso PriorityQueue.size pq = 0
        in
          Prop.holds (szOk andalso got = expected andalso drainedOk)
        end)

  structure IntLru =
    LruCacheFn (struct type hash_key = int val hash = Hash.int fun same (a, b) = a = b end)

  datatype lru_op =
      LIns of int * int * int
    | LFind of int
    | LPeek of int
    | LRem of int
    | LClr

  val lruKeyGen = Gen.intRange (0, 7)

  val lruOpGen =
    Gen.oneOf
      [Gen.map LIns (Gen.triple (lruKeyGen, smallVal, Gen.intRange (0, 14))),
       Gen.map LFind lruKeyGen,
       Gen.map LPeek lruKeyGen,
       Gen.map LRem lruKeyGen,
       Gen.return LClr]

  fun propLruCache () =
    Prop.forAllGen
      (Gen.triple (Gen.intRange (1, 6), Gen.option (Gen.intRange (1, 10)), Gen.list lruOpGen),
       fn (me, mw, ops) =>
         "maxEntries=" ^ Int.toString me
         ^ ", maxWeight=" ^ (case mw of NONE => "NONE" | SOME w => Int.toString w)
         ^ ", ops=" ^ Int.toString (List.length ops))
      (fn (maxEntries, maxWeight, ops) =>
        let
          val c = IntLru.new {maxEntries = maxEntries, maxWeight = maxWeight}
          fun modelWeight m = List.foldl (fn ((_, _, w), acc) => acc + w) 0 m
          fun modelFind ([], _) = NONE
            | modelFind ((k', v', _) :: rest, k) = if k = k' then SOME v' else modelFind (rest, k)
          fun modelExtract ([], _, _) = NONE
            | modelExtract ((e as (k', _, _)) :: rest, k, acc) =
                if k = k' then SOME (e, List.rev acc @ rest)
                else modelExtract (rest, k, e :: acc)
          fun dropLast [] = []
            | dropLast [_] = []
            | dropLast (x :: xs) = x :: dropLast xs
          fun evictModel (m, w) =
            let
              val need =
                List.length m >= maxEntries
                orelse (case maxWeight of
                          SOME mw => modelWeight m + w > mw
                        | NONE => false)
            in
              if need andalso not (null m) then evictModel (dropLast m, w)
              else m
            end
          fun checkState m =
            IntLru.size c = List.length m
            andalso IntLru.isEmpty c = null m
            andalso IntLru.totalWeight c = modelWeight m
            andalso List.all (fn k => IntLru.peek (c, k) = modelFind (m, k))
                      (List.tabulate (8, fn i => i))
          fun run ([], m) = checkState m
            | run (op1 :: rest, m) =
                (case op1 of
                   LIns (k, v, w) =>
                     let
                       val () = IntLru.insertWeighted (c, k, v, w)
                       val m1 =
                         case modelExtract (m, k, []) of
                           NONE => m
                         | SOME (_, m') => m'
                       val over =
                         case maxWeight of
                           SOME mw => w > mw
                         | NONE => false
                       val m2 = if over then m1 else (k, v, w) :: evictModel (m1, w)
                     in
                       checkState m2 andalso run (rest, m2)
                     end
                 | LFind k =>
                     let
                       val got = IntLru.find (c, k)
                     in
                       case modelExtract (m, k, []) of
                         NONE => got = NONE andalso checkState m andalso run (rest, m)
                       | SOME (e as (_, v, _), m') =>
                           got = SOME v andalso checkState (e :: m') andalso run (rest, e :: m')
                     end
                 | LPeek k =>
                     IntLru.peek (c, k) = modelFind (m, k)
                     andalso checkState m
                     andalso run (rest, m)
                 | LRem k =>
                     let
                       val got = IntLru.remove (c, k)
                     in
                       case modelExtract (m, k, []) of
                         NONE => got = NONE andalso checkState m andalso run (rest, m)
                       | SOME ((_, v, _), m') =>
                           got = SOME v andalso checkState m' andalso run (rest, m')
                     end
                 | LClr =>
                     (IntLru.clear c; checkState [] andalso run (rest, [])))
        in
          Prop.holds (run (ops, []))
        end)

  val globPatChars = Vector.fromList [#"*", #"?", #"[", #"]", #"!", #"^", #"-", #"a", #"b", #"c", #"A", #"Z"]
  val globTxtChars = Vector.fromList [#"a", #"b", #"c", #"A", #"B", #"Z", #"[", #"]", #"-", #"!"]

  val globPatGen =
    Gen.map String.implode (Gen.listOf (Gen.intRange (0, 8)) (Gen.elements globPatChars))
  val globTxtGen =
    Gen.map String.implode (Gen.listOf (Gen.intRange (0, 8)) (Gen.elements globTxtChars))

  datatype oracle_tok =
      OChar of char
    | OOne
    | ORun
    | OClass of bool * (char * char) list

  fun oracleGlob (pat : string, txt : string, ci : bool) : bool =
    let
      val n = String.size pat
      fun parseCls i =
        let
          fun go (k, acc) =
            if k >= n then NONE
            else if String.sub (pat, k) = #"]" andalso k > i then SOME (List.rev acc, k + 1)
            else if k + 2 < n andalso String.sub (pat, k + 1) = #"-" andalso String.sub (pat, k + 2) <> #"]" then
              go (k + 3, (String.sub (pat, k), String.sub (pat, k + 2)) :: acc)
            else
              go (k + 1, (String.sub (pat, k), String.sub (pat, k)) :: acc)
        in
          go (i, [])
        end
      fun lex (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          case String.sub (pat, i) of
            #"*" => lex (i + 1, ORun :: acc)
          | #"?" => lex (i + 1, OOne :: acc)
          | #"[" =>
              let
                val neg =
                  i + 1 < n andalso (String.sub (pat, i + 1) = #"!" orelse String.sub (pat, i + 1) = #"^")
              in
                case parseCls (if neg then i + 2 else i + 1) of
                  SOME (rs, k) => lex (k, OClass (neg, rs) :: acc)
                | NONE => lex (i + 1, OChar #"[" :: acc)
              end
          | c => lex (i + 1, OChar c :: acc)
      val toks = lex (0, [])
      val np = Vector.length toks
      val m = String.size txt
      fun lower c = if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c
      fun flip c =
        if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32)
        else if c >= #"a" andalso c <= #"z" then Char.chr (Char.ord c - 32)
        else c
      fun tokHit (OChar c, x) = if ci then lower c = lower x else c = x
        | tokHit (OOne, _) = true
        | tokHit (OClass (neg, rs), x) =
            let
              val x' = flip x
              fun inR (a, b) =
                if ci then (a <= x andalso x <= b) orelse (a <= x' andalso x' <= b)
                else a <= x andalso x <= b
            in
              neg <> List.exists inR rs
            end
        | tokHit (ORun, _) = false
      val cols = m + 1
      val dp = Array.array ((np + 1) * cols, false)
      val () = Array.update (dp, np * cols + m, true)
      fun fillI i =
        if i < 0 then ()
        else
          let
            val tok = Vector.sub (toks, i)
            fun fillJ j =
              if j < 0 then ()
              else
                let
                  val v =
                    case tok of
                      ORun =>
                        Array.sub (dp, (i + 1) * cols + j)
                        orelse (j < m andalso Array.sub (dp, i * cols + (j + 1)))
                    | _ =>
                        j < m
                        andalso tokHit (tok, String.sub (txt, j))
                        andalso Array.sub (dp, (i + 1) * cols + (j + 1))
                in
                  Array.update (dp, i * cols + j, v);
                  fillJ (j - 1)
                end
          in
            fillJ m;
            fillI (i - 1)
          end
      val () = fillI (np - 1)
    in
      Array.sub (dp, 0)
    end

  fun propGlobOracle () =
    Prop.forAllGen (Gen.pair (globPatGen, globTxtGen), fn (p, t) => "pat=" ^ p ^ " | txt=" ^ t)
      (fn (pat, txt) =>
        let
          val wantCs = oracleGlob (pat, txt, false)
          val wantCi = oracleGlob (pat, txt, true)
        in
          Prop.holds
            (Glob.matches (pat, txt) = wantCs
             andalso Glob.matchesUtf8 (pat, txt) = wantCs
             andalso Glob.matchesCompiledUtf8 (Glob.compileUtf8 pat, txt) = wantCs
             andalso Glob.matchesCaseInsensitive (pat, txt) = wantCi)
        end)

  fun propRankAndPerm () =
    Prop.forAllGen (Gen.listOf (Gen.intRange (0, 30)) (Gen.intRange (~8, 8)), showIntList)
      (fn xs =>
        let
          val v = Vector.fromList xs
          val n = Vector.length v
          val p = Rank.orderBy Int.compare v
          val q = Rank.invertPerm p
          val sorted = Rank.applyPerm (p, v)
          val a = Array.fromList xs
          val () = Rank.applyPermInPlace (p, a)
          val inPlaceSorted = Array.foldr (op ::) [] a
          val rAvg = Rank.rankBy Rank.Average Int.compare v
          val rMin = Rank.rankBy Rank.Min Int.compare v
          val rMax = Rank.rankBy Rank.Max Int.compare v
          val rDen = Rank.rankBy Rank.Dense Int.compare v
          val rOrd = Rank.rankBy Rank.Ordinal Int.compare v
          val rVec = Vector.tabulate (n, fn i => Real.fromInt (Vector.sub (v, i)))
          val pReal = Rank.orderReal rVec
          val rRealAvg = Rank.rankReal Rank.Average rVec
          fun stableOk k =
            if k + 1 >= n then true
            else
              let
                val i1 = Vector.sub (p, k)
                val i2 = Vector.sub (p, k + 1)
                val x1 = Vector.sub (v, i1)
                val x2 = Vector.sub (v, i2)
              in
                (x1 < x2 orelse (x1 = x2 andalso i1 < i2)) andalso stableOk (k + 1)
              end
          fun ranksOk i =
            if i >= n then true
            else
              let
                val avgI = Vector.sub (rAvg, i)
                val minI = Vector.sub (rMin, i)
                val maxI = Vector.sub (rMax, i)
                val denI = Vector.sub (rDen, i)
                val ordI = Vector.sub (rOrd, i)
              in
                minI >= 1.0 andalso maxI <= Real.fromInt n
                andalso minI <= avgI andalso avgI <= maxI
                andalso minI <= ordI andalso ordI <= maxI
                andalso denI >= 1.0 andalso denI <= minI
                andalso Real.== (avgI, 0.5 * (minI + maxI))
                andalso Real.== (ordI, Real.fromInt (Vector.sub (q, i) + 1))
                andalso Real.== (avgI, Vector.sub (rRealAvg, i))
                andalso ranksOk (i + 1)
              end
          val expectedSum = 0.5 * Real.fromInt n * Real.fromInt (n + 1)
          val distinct = Vector.length (VectorSort.sortUnique Int.compare v)
          val () = Rank.applyPermInPlace (q, a)
        in
          Prop.holds
            (Rank.isValidPerm p
             andalso Rank.isValidPerm q
             andalso Vector.foldr (op ::) [] (Rank.invertPerm q) = Vector.foldr (op ::) [] p
             andalso Vector.foldr (op ::) [] pReal = Vector.foldr (op ::) [] p
             andalso VectorSort.isSorted Int.compare sorted
             andalso Vector.foldr (op ::) [] sorted = Vector.foldr (op ::) [] (VectorSort.sort Int.compare v)
             andalso inPlaceSorted = Vector.foldr (op ::) [] sorted
             andalso Vector.foldr (op ::) [] (Rank.applyPerm (q, sorted)) = xs
             andalso Array.foldr (op ::) [] a = xs
             andalso stableOk 0
             andalso ranksOk 0
             andalso Real.== (Vector.foldl (op +) 0.0 rAvg, expectedSum)
             andalso Real.== (Vector.foldl (op +) 0.0 rOrd, expectedSum)
             andalso Real.== (Vector.foldl Real.max 0.0 rDen, Real.fromInt distinct))
        end)

  val tests =
    Test.describe "collections/props"
      [Test.property "ord-map-model" propOrdMapModel,
       Test.property "ord-set-algebra" propOrdSetAlgebra,
       Test.property "hash-table-model" propHashTableModel,
       Test.property "intern-bijection" propInternBijection,
       Test.property "queue-model" propQueueModel,
       Test.property "sorts-and-binary-search" propSortsAndBinarySearch,
       Test.property "graph-invariants" propGraphInvariants,
       Test.property "priority-queue-heapsort" propPriorityQueueHeapsort,
       Test.property "lru-cache-model" propLruCache,
       Test.property "glob-dp-oracle" propGlobOracle,
       Test.property "rank-and-perm" propRankAndPerm]
end

structure CollectionsPropsMain =
  Main (struct val name = "collections/props" val tests = CollectionsProps.tests end)
val () = CollectionsPropsMain.main ()
