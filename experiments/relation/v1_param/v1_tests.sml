(* Comprehensive Unit and QuickCheck Property Tests for M2 V1 Parametric
   Record Relations (V1Index, V1Rel, V1Window). *)
structure V1Tests =
struct
  fun containsSubstr (needle : string, haystack : string) : bool =
    let
      val nn = String.size needle
      val hn = String.size haystack
      fun matchAt i j =
        if j >= nn then true
        else if String.sub (haystack, i + j) = String.sub (needle, j) then
          matchAt i (j + 1)
        else false
      fun go i =
        if i + nn > hn then false
        else if matchAt i 0 then true
        else go (i + 1)
    in
      if nn = 0 then true else go 0
    end

  fun approxEq (tol : real) (a : real, b : real) : bool =
    Real.abs (a - b) <= tol

  type emp = {
    id : int,
    name : string,
    dept : string,
    salary : real
  }

  val empIdKey : (emp, int) V1Rel.key =
    V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}

  val empNameKey : (emp, string) V1Rel.key =
    V1Rel.secondaryKey {name = "name", unique = true, get = #name, ordHash = OrdHash.string}

  val empDeptKey : (emp, string) V1Rel.key =
    V1Rel.secondaryKey {name = "dept", unique = false, get = #dept, ordHash = OrdHash.string}

  val empSalaryKey : (emp, real) V1Rel.key =
    V1Rel.realKey {name = "salary", unique = false, get = #salary, rejectNaN = false}

  fun empEq (a : emp, b : emp) : bool =
    #id a = #id b andalso #name a = #name b andalso #dept a = #dept b
    andalso #compare OrdHash.realTotal (#salary a, #salary b) = EQUAL

  fun empSpec (policy : V1Rel.index_policy) : emp V1Rel.spec =
    V1Rel.spec {
      name = SOME "employees",
      policy = policy,
      keys = [V1Rel.anyKey empIdKey, V1Rel.anyKey empNameKey,
              V1Rel.anyKey empDeptKey, V1Rel.anyKey empSalaryKey],
      rowEqual = SOME empEq,
      columns = [
        V1Rel.Col.int ("id", #id),
        V1Rel.Col.string ("name", #name),
        V1Rel.Col.string ("dept", #dept),
        V1Rel.Col.real ("salary", #salary)
      ],
      fds = [(["id"], ["name", "dept", "salary"]), (["name"], ["id"])]
    }

  type dept_info = {
    dept : string,
    region : string,
    budget : real
  }

  val deptKey : (dept_info, string) V1Rel.key =
    V1Rel.uniqueKey {name = "dept", get = #dept, ordHash = OrdHash.string}

  fun deptEq (a : dept_info, b : dept_info) : bool =
    #dept a = #dept b andalso #region a = #region b
    andalso #compare OrdHash.realTotal (#budget a, #budget b) = EQUAL

  fun deptSpec (policy : V1Rel.index_policy) : dept_info V1Rel.spec =
    V1Rel.spec {
      name = SOME "departments",
      policy = policy,
      keys = [V1Rel.anyKey deptKey],
      rowEqual = SOME deptEq,
      columns = [
        V1Rel.Col.string ("dept", #dept),
        V1Rel.Col.string ("region", #region),
        V1Rel.Col.real ("budget", #budget)
      ],
      fds = [(["dept"], ["region", "budget"])]
    }

  val sampleEmps : emp list = [
    {id = 1, name = "Ada", dept = "eng", salary = 150.0},
    {id = 2, name = "Grace", dept = "eng", salary = 165.0},
    {id = 3, name = "Alan", dept = "research", salary = 140.0},
    {id = 4, name = "Barbara", dept = "ops", salary = 120.0},
    {id = 5, name = "Edsger", dept = "research", salary = 155.0}
  ]

  val sampleDepts : dept_info list = [
    {dept = "eng", region = "US", budget = 500.0},
    {dept = "research", region = "EU", budget = 400.0},
    {dept = "sales", region = "APAC", budget = 300.0}
  ]

  (* ---- 1. Index Policy Equivalence, LazyMemo & Persistence ---- *)

  val indexTests =
    Test.describe "IndexPolicies" [
      Test.ways [("EagerAvl", V1Rel.EagerAvl),
                 ("EagerHash", V1Rel.EagerHash),
                 ("LazyMemo", V1Rel.LazyMemo)]
        (Test.it "point lookup, secondary lookup, rangeLookup, delete, snapshot" (fn policy => fn () =>
          let
            val r0 = V1Rel.fromList (empSpec policy) sampleEmps
            val r1 = V1Rel.upsert {id = 4, name = "Barbara", dept = "eng", salary = 135.0} r0
            val r2 = V1Rel.delete empIdKey 3 r1
            val engRows0 = ListSort.sort (fn (a, b) => Int.compare (#id a, #id b))
              (V1Rel.lookupAll empDeptKey "eng" r0)
            val engRows1 = ListSort.sort (fn (a, b) => Int.compare (#id a, #id b))
              (V1Rel.lookupAll empDeptKey "eng" r1)
            val rangeIds = V1Rel.rangeLookup empIdKey (2, 4) r0
            val rangeSal = V1Rel.rangeLookup empSalaryKey (140.0, 160.0) r0
            val singletonRange = V1Rel.rangeLookup empIdKey (3, 3) r0
            val emptyRange = V1Rel.rangeLookup empIdKey (4, 2) r0
          in
            Expect.eq Int.toString ("r0 size", 5, fn () => V1Rel.size r0);
            Expect.eq Int.toString ("r1 size", 5, fn () => V1Rel.size r1);
            Expect.eq Int.toString ("r2 size", 4, fn () => V1Rel.size r2);
            Expect.that ("r0 unchanged after r1/r2",
              Option.isSome (V1Rel.lookup empIdKey 3 r0) andalso not (Option.isSome (V1Rel.lookup empIdKey 3 r2)));
            Expect.eq Int.toString ("lookup unique sec", 2,
              fn () => #id (Option.valOf (V1Rel.lookup empNameKey "Grace" r0)));
            Expect.eq (fn xs => String.concatWith "," (List.map Int.toString xs))
              ("r0 eng ids", [1, 2], fn () => List.map #id engRows0);
            Expect.eq (fn xs => String.concatWith "," (List.map Int.toString xs))
              ("r1 eng ids after upsert", [1, 2, 4], fn () => List.map #id engRows1);
            Expect.eq (fn xs => String.concatWith "," (List.map Int.toString xs))
              ("range id [2,4]", [2, 3, 4], fn () => List.map #id rangeIds);
            Expect.eq Int.toString ("range salary [140,160] count", 3, fn () => List.length rangeSal);
            Expect.eq (fn xs => String.concatWith "," (List.map Int.toString xs))
              ("singleton range [3,3]", [3], fn () => List.map #id singletonRange);
            Expect.eq Int.toString ("empty range [4,2]", 0, fn () => List.length emptyRange);
            Expect.that ("member & memberKey",
              V1Rel.member (hd sampleEmps) r0 andalso V1Rel.memberKey empIdKey 5 r0
              andalso not (V1Rel.memberKey empIdKey 99 r0))
          end)),

      Test.it "LazyMemo caches secondary index across repeated probes and snapshots" (fn () =>
        let
          val rel = V1Rel.fromList (empSpec V1Rel.LazyMemo) sampleEmps
          val b0 = V1Rel.memoBuilds rel
          val _ = V1Rel.lookupAll empDeptKey "eng" rel
          val b1 = V1Rel.memoBuilds rel
          val _ = List.tabulate (25, fn _ => V1Rel.lookupAll empDeptKey "research" rel)
          val b2 = V1Rel.memoBuilds rel
          val _ = V1Rel.rangeLookup empIdKey (1, 3) rel
          val b3 = V1Rel.memoBuilds rel
          val _ = List.tabulate (10, fn _ => V1Rel.rangeLookup empIdKey (2, 4) rel)
          val b4 = V1Rel.memoBuilds rel
          val rel2 = V1Rel.insert {id = 6, name = "Donald", dept = "eng", salary = 170.0} rel
        in
          Expect.eq Int.toString ("initial memo builds", 0, fn () => b0);
          Expect.eq Int.toString ("builds after 1st secondary lookup", 1, fn () => b1);
          Expect.eq Int.toString ("builds cached after 25 lookups", 1, fn () => b2);
          Expect.eq Int.toString ("builds after 1st primary rangeLookup", 2, fn () => b3);
          Expect.eq Int.toString ("builds cached after 10 rangeLookups", 2, fn () => b4);
          Expect.eq Int.toString ("mutated snapshot starts clean memo cache", 0, fn () => V1Rel.memoBuilds rel2);
          Expect.eq Int.toString ("new snapshot has 3 eng rows", 3,
            fn () => List.length (V1Rel.lookupAll empDeptKey "eng" rel2));
          Expect.eq Int.toString ("original snapshot still has 2 eng rows", 2,
            fn () => List.length (V1Rel.lookupAll empDeptKey "eng" rel))
        end),

      Test.it "withPolicy converts cleanly across EagerAvl, EagerHash, LazyMemo" (fn () =>
        let
          val rAvl = V1Rel.fromList (empSpec V1Rel.EagerAvl) sampleEmps
          val rHash = V1Rel.withPolicy V1Rel.EagerHash rAvl
          val rLazy = V1Rel.withPolicy V1Rel.LazyMemo rHash
          val c1 = V1Rel.toCanonical {workload = "p"} rAvl
          val c2 = V1Rel.toCanonical {workload = "p"} rHash
          val c3 = V1Rel.toCanonical {workload = "p"} rLazy
        in
          ParityHarness.assertParity ParityHarness.defaultTol [c1, c2, c3]
        end)
    ]

  (* ---- 2. D6 Conflict Policy, NaNKey, and Non-Eqtype Payloads ---- *)

  datatype credit_rating = AAA | AA | A | BBB | Junk

  fun ratingEq (AAA, AAA) = true
    | ratingEq (AA, AA) = true
    | ratingEq (A, A) = true
    | ratingEq (BBB, BBB) = true
    | ratingEq (Junk, Junk) = true
    | ratingEq _ = false

  type non_eq_row = {
    id : int,
    score : RealInf.t,
    rating : credit_rating,
    fnPay : int -> int
  }

  val d6AndTypesTests =
    Test.describe "D6AndArbitraryTypes" [
      Test.it "idempotent no-op, KeyConflict on primary & unique secondary, insertWith" (fn () =>
        let
          val r0 = V1Rel.fromList (empSpec V1Rel.EagerAvl) sampleEmps
          val rSame = V1Rel.insert (hd sampleEmps) r0
          val rMerged = V1Rel.insertWith (fn (old, new) =>
            {id = #id old, name = #name old, dept = #dept old, salary = #salary old + #salary new})
            {id = 1, name = "Ada", dept = "eng", salary = 25.0} r0
        in
          Expect.eq Int.toString ("idempotent no-op size", 5, fn () => V1Rel.size rSame);
          Expect.raises ("primary KeyConflict",
            fn V1Rel.KeyConflict _ => true | _ => false,
            fn () => V1Rel.insert {id = 1, name = "Ada", dept = "eng", salary = 999.0} r0);
          Expect.raises ("unique secondary KeyConflict",
            fn V1Rel.KeyConflict _ => true | _ => false,
            fn () => V1Rel.insert {id = 99, name = "Ada", dept = "sales", salary = 100.0} r0);
          Expect.that ("insertWith merges payload",
            approxEq 1.0E~12 (#salary (Option.valOf (V1Rel.lookup empIdKey 1 rMerged)), 175.0))
        end),

      Test.it "NaNKey on strict real key vs OrdHash.realTotal totalOrder" (fn () =>
        let
          type pt = {k : real, v : int}
          val strictK : (pt, real) V1Rel.key =
            V1Rel.realKey {name = "k", unique = true, get = #k, rejectNaN = true}
          val totalK : (pt, real) V1Rel.key =
            V1Rel.realKey {name = "k", unique = true, get = #k, rejectNaN = false}
          fun ptEq (a : pt, b : pt) =
            #compare OrdHash.realTotal (#k a, #k b) = EQUAL andalso #v a = #v b
          val strictSpec = V1Rel.simpleSpec {
            policy = V1Rel.EagerAvl,
            primary = V1Rel.anyKey strictK,
            rowEqual = SOME ptEq
          }
          val totalSpec = V1Rel.simpleSpec {
            policy = V1Rel.EagerHash,
            primary = V1Rel.anyKey totalK,
            rowEqual = SOME ptEq
          }
          val nanVal = 0.0 / 0.0
          val nanVal2 = PackRealBig.fromBytes
            (Word8Vector.fromList [0wxFF, 0wxF8, 0w0, 0w0, 0w0, 0w0, 0w0, 0wx77])
          val rTot = V1Rel.fromList totalSpec [
            {k = ~0.0, v = 10},
            {k = 0.0, v = 10},
            {k = nanVal, v = 20},
            {k = nanVal2, v = 20},
            {k = ~1.0 / 0.0, v = 1}
          ]
        in
          Expect.raises ("singleton NaN raises NaNKey",
            fn V1Rel.NaNKey => true | _ => false,
            fn () => V1Rel.singleton strictSpec {k = nanVal, v = 1});
          Expect.raises ("lookup NaN raises NaNKey",
            fn V1Rel.NaNKey => true | _ => false,
            fn () => V1Rel.lookup strictK nanVal (V1Rel.singleton strictSpec {k = 1.0, v = 1}));
          Expect.eq Int.toString ("totalOrder deduplicates -0.0/+0.0 and NaNs", 3,
            fn () => V1Rel.size rTot);
          Expect.eq Int.toString ("lookup +0.0 finds -0.0 entry", 10,
            fn () => #v (Option.valOf (V1Rel.lookup totalK 0.0 rTot)));
          Expect.eq Int.toString ("lookup nan2 finds nan1 entry", 20,
            fn () => #v (Option.valOf (V1Rel.lookup totalK nanVal2 rTot)))
        end),

      Test.it "non-eqtype payloads (RealInf.t, custom ADTs, functions)" (fn () =>
        let
          val k : (non_eq_row, int) V1Rel.key =
            V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}
          val s = V1Rel.spec {
            name = SOME "non_eq",
            policy = V1Rel.LazyMemo,
            keys = [V1Rel.anyKey k],
            rowEqual = NONE,
            columns = [
              V1Rel.Col.int ("id", #id),
              V1Rel.Col.custom {name = "score", ty = "realinf",
                show = fn r => SOME (RealInf.toStringAt (10, #score r))}
            ],
            fds = []
          }
          val r = V1Rel.fromList s [
            {id = 1, score = RealInf.fromInt 10, rating = AAA, fnPay = fn x => x + 1},
            {id = 2, score = RealInf.pi, rating = BBB, fnPay = fn x => x * 2}
          ]
          val row2 = Option.valOf (V1Rel.lookup k 2 r)
        in
          Expect.eq Int.toString ("size", 2, fn () => V1Rel.size r);
          Expect.eq Int.toString ("function payload callable", 14, fn () => #fnPay row2 7);
          Expect.that ("rating stored", ratingEq (#rating row2, BBB));
          Expect.raises ("rowEqual = NONE raises KeyConflict on collision",
            fn V1Rel.KeyConflict _ => true | _ => false,
            fn () => V1Rel.insert {id = 1, score = RealInf.fromInt 10, rating = AAA, fnPay = fn x => x} r)
        end)
    ]

  (* ---- 3. Full Relational Algebra & Aggregates ---- *)

  val raTests =
    Test.describe "RelationalAlgebra" [
      Test.it "select, project (dedup), rename, extend, union, difference, intersect" (fn () =>
        let
          val rA = V1Rel.fromList (empSpec V1Rel.EagerAvl) (List.take (sampleEmps, 3))
          val rB = V1Rel.fromList (empSpec V1Rel.EagerAvl) (List.drop (sampleEmps, 2))
          val rU = V1Rel.union (rA, rB)
          val rI = V1Rel.intersect (rA, rB)
          val rD = V1Rel.difference (rA, rB)
          type dept_only = {dept : string}
          val dKey : (dept_only, string) V1Rel.key =
            V1Rel.uniqueKey {name = "dept", get = #dept, ordHash = OrdHash.string}
          val dSpec = V1Rel.simpleSpec {
            policy = V1Rel.EagerHash,
            primary = V1Rel.anyKey dKey,
            rowEqual = SOME (fn (a, b) => #dept a = #dept b)
          }
          val deptsProj = V1Rel.project {spec = dSpec, map = fn e => {dept = #dept e}} rU
          val high = V1Rel.select (fn e => #salary e >= 150.0) rU
        in
          Expect.eq Int.toString ("union size", 5, fn () => V1Rel.size rU);
          Expect.eq Int.toString ("intersect size", 1, fn () => V1Rel.size rI);
          Expect.eq Int.toString ("difference size", 2, fn () => V1Rel.size rD);
          Expect.eq Int.toString ("project deduplicates to 3 depts", 3, fn () => V1Rel.size deptsProj);
          Expect.eq Int.toString ("select >= 150 size", 3, fn () => V1Rel.size high)
        end),

      Test.it "equijoin, naturalJoin, thetaJoin, semijoin, antijoin, outer joins" (fn () =>
        let
          val emps = V1Rel.fromList (empSpec V1Rel.LazyMemo) sampleEmps
          val depts = V1Rel.fromList (deptSpec V1Rel.EagerHash) sampleDepts
          type joined = {id : int, region : string}
          val jKey : (joined, int) V1Rel.key =
            V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}
          val jSpec = V1Rel.simpleSpec {
            policy = V1Rel.EagerAvl,
            primary = V1Rel.anyKey jKey,
            rowEqual = SOME (fn (a, b) => #id a = #id b andalso #region a = #region b)
          }
          val inner = V1Rel.equijoin {
            leftKey = empDeptKey,
            rightKey = deptKey,
            spec = jSpec,
            combine = fn (e, d) => {id = #id e, region = #region d}
          } (emps, depts)
          val semi = V1Rel.semijoin {leftKey = empDeptKey, rightKey = deptKey} (emps, depts)
          val anti = V1Rel.antijoin {leftKey = empDeptKey, rightKey = deptKey} (emps, depts)
          type opt_joined = {k : string, id : int option, region : string option}
          val ojKey : (opt_joined, string) V1Rel.key =
            V1Rel.uniqueKey {name = "k", get = #k, ordHash = OrdHash.string}
          val ojSpec = V1Rel.simpleSpec {
            policy = V1Rel.EagerAvl,
            primary = V1Rel.anyKey ojKey,
            rowEqual = SOME (fn (a, b) => #k a = #k b)
          }
          val lj = V1Rel.leftJoin {
            leftKey = empDeptKey,
            rightKey = deptKey,
            spec = ojSpec,
            combine = fn (e, od) => {k = Int.toString (#id e), id = SOME (#id e), region = Option.map #region od}
          } (emps, depts)
          val rj = V1Rel.rightJoin {
            leftKey = empDeptKey,
            rightKey = deptKey,
            spec = ojSpec,
            combine = fn (oe, d) => {
              k = (case oe of SOME e => Int.toString (#id e) | NONE => "none_" ^ #dept d),
              id = Option.map #id oe,
              region = SOME (#region d)
            }
          } (emps, depts)
          val fj = V1Rel.fullJoin {
            leftKey = empDeptKey,
            rightKey = deptKey,
            spec = ojSpec,
            combine = fn (oe, od) => {
              k = (case (oe, od) of (SOME e, _) => Int.toString (#id e)
                                   | (NONE, SOME d) => "none_" ^ #dept d
                                   | (NONE, NONE) => "impossible"),
              id = Option.map #id oe,
              region = Option.map #region od
            }
          } (emps, depts)
        in
          Expect.eq Int.toString ("equijoin size (drops ops)", 4, fn () => V1Rel.size inner);
          Expect.eq Int.toString ("semijoin size", 4, fn () => V1Rel.size semi);
          Expect.eq Int.toString ("antijoin size (Barbara in ops)", 1, fn () => V1Rel.size anti);
          Expect.eq Int.toString ("leftJoin size", 5, fn () => V1Rel.size lj);
          Expect.eq Int.toString ("rightJoin size (4 matched + sales)", 5, fn () => V1Rel.size rj);
          Expect.eq Int.toString ("fullJoin size (4 matched + ops + sales)", 6, fn () => V1Rel.size fj)
        end),

      Test.it "exact relational divide (HR/Projects + empty divisor)" (fn () =>
        let
          type work = {emp : string, proj : string}
          type proj = {proj : string}
          type qrow = {emp : string}
          val wKey : (work, string * string) V1Rel.key =
            V1Rel.uniqueKey {name = "ep", get = fn w => (#emp w, #proj w),
              ordHash = OrdHash.pair (OrdHash.string, OrdHash.string)}
          val wEmpKey : (work, string) V1Rel.key =
            V1Rel.secondaryKey {name = "emp", unique = false, get = #emp, ordHash = OrdHash.string}
          val wProjKey : (work, string) V1Rel.key =
            V1Rel.secondaryKey {name = "proj", unique = false, get = #proj, ordHash = OrdHash.string}
          val pKey : (proj, string) V1Rel.key =
            V1Rel.uniqueKey {name = "proj", get = #proj, ordHash = OrdHash.string}
          val qKey : (qrow, string) V1Rel.key =
            V1Rel.uniqueKey {name = "emp", get = #emp, ordHash = OrdHash.string}
          val wSpec = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey wKey,
            rowEqual = SOME (fn (a, b) => #emp a = #emp b andalso #proj a = #proj b)}
          val pSpec = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey pKey,
            rowEqual = SOME (fn (a, b) => #proj a = #proj b)}
          val qSpec = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey qKey,
            rowEqual = SOME (fn (a, b) => #emp a = #emp b)}
          val works = V1Rel.fromList wSpec [
            {emp = "Ada", proj = "P1"}, {emp = "Ada", proj = "P2"},
            {emp = "Grace", proj = "P1"}, {emp = "Grace", proj = "P2"}, {emp = "Grace", proj = "P3"},
            {emp = "Alan", proj = "P1"}
          ]
          val requiredProjs = V1Rel.fromList pSpec [{proj = "P1"}, {proj = "P2"}]
          val res = V1Rel.divide {
            divisorKey = pKey,
            dividendDivisorKey = wProjKey,
            quotientKey = wEmpKey,
            quotientOrdHash = OrdHash.string,
            spec = qSpec,
            makeRow = fn e => {emp = e}
          } (works, requiredProjs)
          val emptyRes = V1Rel.divide {
            divisorKey = pKey,
            dividendDivisorKey = wProjKey,
            quotientKey = wEmpKey,
            quotientOrdHash = OrdHash.string,
            spec = qSpec,
            makeRow = fn e => {emp = e}
          } (works, V1Rel.empty pSpec)
        in
          Expect.eq (fn xs => String.concatWith "," (List.map #emp xs))
            ("divide result", [{emp = "Ada"}, {emp = "Grace"}], fn () => V1Rel.toSortedList res);
          Expect.eq Int.toString ("divide by empty gives all 3 employees", 3, fn () => V1Rel.size emptyRes)
        end),

      Test.it "groupBy and all Agg combinators" (fn () =>
        let
          val emps = V1Rel.fromList (empSpec V1Rel.EagerAvl) sampleEmps
          type g_row = {
            dept : string,
            n : int,
            sumId : int,
            sumSal : real,
            meanSal : real,
            minSal : real option,
            maxSal : real option,
            stdSal : real,
            varSal : real,
            medSal : real,
            q75Sal : real,
            names : string list,
            theDept : string,
            custom : real
          }
          val gk : (g_row, string) V1Rel.key =
            V1Rel.uniqueKey {name = "dept", get = #dept, ordHash = OrdHash.string}
          val gs = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey gk,
            rowEqual = SOME (fn (a, b) => #dept a = #dept b)}
          val grouped = V1Rel.groupByKey {
            key = empDeptKey,
            spec = gs,
            build = fn (d, rs) => {
              dept = d,
              n = V1Rel.Agg.run V1Rel.Agg.count rs,
              sumId = V1Rel.Agg.run (V1Rel.Agg.sumInt #id) rs,
              sumSal = V1Rel.Agg.run (V1Rel.Agg.sumReal #salary) rs,
              meanSal = V1Rel.Agg.run (V1Rel.Agg.mean #salary) rs,
              minSal = V1Rel.Agg.run (V1Rel.Agg.minReal #salary) rs,
              maxSal = V1Rel.Agg.run (V1Rel.Agg.maxReal #salary) rs,
              stdSal = V1Rel.Agg.run (V1Rel.Agg.std #salary) rs,
              varSal = V1Rel.Agg.run (V1Rel.Agg.var #salary) rs,
              medSal = V1Rel.Agg.run (V1Rel.Agg.median #salary) rs,
              q75Sal = V1Rel.Agg.run (V1Rel.Agg.quantile Stats.R7 0.75 #salary) rs,
              names = V1Rel.Agg.run (V1Rel.Agg.collect #name) rs,
              theDept = V1Rel.Agg.run (V1Rel.Agg.the (#dept, fn (a, b) => a = b)) rs,
              custom = V1Rel.Agg.run (V1Rel.Agg.fold 0.0 (fn (r, acc) => acc + #salary r * 2.0) (fn x => x)) rs
            }
          } emps
          val eng = Option.valOf (V1Rel.lookup gk "eng" grouped)
          val ops = Option.valOf (V1Rel.lookup gk "ops" grouped)
        in
          Expect.eq Int.toString ("eng count", 2, fn () => #n eng);
          Expect.that ("eng mean", approxEq 1.0E~12 (#meanSal eng, 157.5));
          Expect.that ("eng med", approxEq 1.0E~12 (#medSal eng, 157.5));
          Expect.that ("eng custom fold", approxEq 1.0E~12 (#custom eng, 630.0));
          Expect.that ("ops std n=1 is 0", approxEq 1.0E~12 (#stdSal ops, 0.0));
          Expect.eq String.toString ("theDept", "eng", fn () => #theDept eng)
        end)
    ]

  (* ---- 4. DataFrame Convenience & I/O ---- *)

  val dfAndIoTests =
    Test.describe "DataFrameAndIO" [
      Test.it "describe, sample, pivot, melt, explode, hstack, dropDuplicates, fill/dropMissing" (fn () =>
        let
          val emps = V1Rel.fromList (empSpec V1Rel.EagerAvl) sampleEmps
          val desc = V1Rel.describe emps
          val salDesc = Option.valOf (V1Rel.lookup (V1Rel.uniqueKey {
            name = "column", get = #column, ordHash = OrdHash.string
          }) "salary" desc)
          val s1 = V1Rel.sample {n = 3, seed = 0w42, replace = false} emps
          val s2 = V1Rel.sample {n = 3, seed = 0w42, replace = false} (V1Rel.withPolicy V1Rel.EagerHash emps)
          val dedup = V1Rel.dropDuplicates {by = empDeptKey, keep = V1Rel.KeepFirst} emps

          (* Pivot & Melt *)
          type obs = {dt : string, ticker : string, px : real}
          val ok : (obs, string * string) V1Rel.key =
            V1Rel.uniqueKey {name = "dt_tk", get = fn r => (#dt r, #ticker r),
              ordHash = OrdHash.pair (OrdHash.string, OrdHash.string)}
          val otk : (obs, string) V1Rel.key =
            V1Rel.secondaryKey {name = "dt", unique = false, get = #dt, ordHash = OrdHash.string}
          val os = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey ok,
            rowEqual = SOME (fn (a, b) => #dt a = #dt b andalso #ticker a = #ticker b)}
          val obsRel = V1Rel.fromList os [
            {dt = "2024-01-02", ticker = "AAPL", px = 185.0},
            {dt = "2024-01-02", ticker = "MSFT", px = 370.0},
            {dt = "2024-01-03", ticker = "AAPL", px = 186.5}
          ]
          type wide = {dt : string, aapl : real option, msft : real option}
          val wk : (wide, string) V1Rel.key =
            V1Rel.uniqueKey {name = "dt", get = #dt, ordHash = OrdHash.string}
          val ws = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey wk,
            rowEqual = SOME (fn (a, b) => #dt a = #dt b)}
          val pivoted = V1Rel.pivot {
            rowKey = otk,
            colKey = #ticker,
            colOrdHash = OrdHash.string,
            agg = V1Rel.Agg.run (V1Rel.Agg.mean #px),
            spec = ws,
            build = fn (dt, getCol) => {dt = dt, aapl = getCol "AAPL", msft = getCol "MSFT"}
          } obsRel
          val melted = V1Rel.melt {
            spec = os,
            unpivot = fn w =>
              (case #aapl w of SOME x => [{dt = #dt w, ticker = "AAPL", px = x}] | NONE => [])
              @ (case #msft w of SOME x => [{dt = #dt w, ticker = "MSFT", px = x}] | NONE => [])
          } pivoted

          (* Explode *)
          type bag = {id : int, tags : string list}
          type flat_tag = {id : int, tag : string}
          val bk : (bag, int) V1Rel.key = V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}
          val fk : (flat_tag, int * string) V1Rel.key =
            V1Rel.uniqueKey {name = "it", get = fn r => (#id r, #tag r),
              ordHash = OrdHash.pair (OrdHash.int, OrdHash.string)}
          val bags = V1Rel.fromList (V1Rel.simpleSpec {
            policy = V1Rel.EagerHash, primary = V1Rel.anyKey bk, rowEqual = SOME (fn (a, b) => #id a = #id b)
          }) [{id = 1, tags = ["sml", "fp"]}, {id = 2, tags = ["db"]}]
          val exploded = V1Rel.explode {
            items = #tags,
            spec = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey fk,
              rowEqual = SOME (fn (a, b) => #id a = #id b andalso #tag a = #tag b)},
            makeRow = fn (b, t) => {id = #id b, tag = t}
          } bags

          (* Missing values *)
          type mrow = {id : int, valOpt : real option}
          val mk : (mrow, int) V1Rel.key = V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}
          val ms = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey mk,
            rowEqual = SOME (fn (a, b) =>
              #id a = #id b andalso OrdHash.equal (OrdHash.option OrdHash.realTotal) (#valOpt a, #valOpt b))}
          val mrel = V1Rel.fromList ms [
            {id = 1, valOpt = SOME 10.0},
            {id = 2, valOpt = NONE},
            {id = 3, valOpt = SOME 20.0}
          ]
          val dropped = V1Rel.dropMissing (Option.isSome o #valOpt) mrel
          val filled = V1Rel.fillMissing (fn r =>
            case #valOpt r of SOME _ => r | NONE => {id = #id r, valOpt = SOME 0.0}) mrel
        in
          Expect.eq Int.toString ("describe salary count", 5, fn () => #count salDesc);
          Expect.that ("describe salary mean", approxEq 1.0E~12 (Option.valOf (#mean salDesc), 146.0));
          Expect.that ("sample deterministic across policies",
            List.map #id (V1Rel.toSortedList s1) = List.map #id (V1Rel.toSortedList s2));
          Expect.eq Int.toString ("dropDuplicates by dept", 3, fn () => V1Rel.size dedup);
          Expect.eq Int.toString ("pivot rows", 2, fn () => V1Rel.size pivoted);
          Expect.eq Int.toString ("melt round-trip rows", 3, fn () => V1Rel.size melted);
          Expect.eq Int.toString ("explode rows", 3, fn () => V1Rel.size exploded);
          Expect.eq Int.toString ("dropMissing rows", 2, fn () => V1Rel.size dropped);
          Expect.that ("fillMissing id=2 -> 0.0",
            approxEq 1.0E~12 (Option.valOf (#valOpt (Option.valOf (V1Rel.lookup mk 2 filled))), 0.0))
        end),

      Test.it "CSV, JSON, SQLite round-trips, TableFmt, RelReplPrinter" (fn () =>
        let
          val emps = V1Rel.fromList (empSpec V1Rel.EagerAvl) sampleEmps
          val csvStr = V1Rel.toCsv Csv.defaultConfig emps
          val fromCsvRel = V1Rel.fromCsv {
            config = Csv.defaultConfig,
            spec = empSpec V1Rel.EagerHash,
            parseRow = fn (_, [idS, nm, dp, salS]) => {
              id = Option.valOf (Int.fromString idS),
              name = nm,
              dept = dp,
              salary = Option.valOf (Real.fromString salS)
            }
            | _ => raise Fail "bad csv row"
          } csvStr

          val jsonStr = V1Rel.toJsonString emps
          val fromJsonRel = V1Rel.fromJsonString {
            spec = empSpec V1Rel.LazyMemo,
            parseRow = fn [jId, Json.String nm, Json.String dp, Json.Number salS] => {
              id = IntInf.toInt (Option.valOf (Json.toIntInf jId)),
              name = nm,
              dept = dp,
              salary = Option.valOf (Real.fromString salS)
            }
            | _ => raise Fail "bad json row"
          } jsonStr

          val sqlRel = Sqlite.withMemory (fn db =>
            let
              val () = V1Rel.toSqliteAuto db {table = "emps", dropIfExists = true} emps
              val cnt = SqliteBridge.newCounter ()
              val loaded = V1Rel.fromSqlite {
                db = db,
                sql = "SELECT id, name, dept, salary FROM emps WHERE salary >= ?",
                params = [SqliteValue.Real 150.0],
                spec = empSpec V1Rel.EagerAvl,
                parseRow = fn row => {
                  id = Sqlite.colInt (row, 0),
                  name = Sqlite.colText (row, 1),
                  dept = Sqlite.colText (row, 2),
                  salary = Sqlite.colReal (row, 3)
                },
                counter = SOME cnt
              }
            in
              Expect.eq Int.toString ("sqlite counter rows", 3, fn () => SqliteBridge.fetchedRows cnt);
              loaded
            end)

          val formatted = V1Rel.format TableFmt.asciiConfig emps
          val replDoc = RelReplPrinter.formatTable TableFmt.defaultConfig (V1Rel.toTableFmtInput emps)
          val buf = ref []
          val () = Compiler.prettyPrint (fn s => buf := s :: !buf, 120) replDoc
          val () = V1Rel.installPrinters ()
          val () = V1Window.installPrinters ()
        in
          ParityHarness.assertParity ParityHarness.defaultTol [
            V1Rel.toCanonical {workload = "io"} emps,
            V1Rel.toCanonical {workload = "io"} fromCsvRel,
            V1Rel.toCanonical {workload = "io"} fromJsonRel
          ];
          Expect.eq Int.toString ("sqlite filtered size", 3, fn () => V1Rel.size sqlRel);
          Expect.that ("TableFmt contains title", containsSubstr ("employees", formatted));
          Expect.that ("RelReplPrinter non-empty", String.size (String.concat (List.rev (!buf))) > 20)
        end)
    ]

  (* ---- 5. Tier 2 V1Window: orderBy, partitionBy, window, rolling, asofJoin ---- *)

  val windowTests =
    Test.describe "Tier2WindowAndAsof" [
      Test.it "orderBy, head/tail/slice, rank, denseRank, lag/lead, cumsum/cumprod/cummin/cummax" (fn () =>
        let
          type tick = {id : int, grp : string, ts : int, px : real}
          val tk : (tick, int) V1Rel.key = V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}
          val tsSpec = V1Rel.spec {
            name = SOME "ticks",
            policy = V1Rel.EagerAvl,
            keys = [V1Rel.anyKey tk],
            rowEqual = SOME (fn (a, b) => #id a = #id b),
            columns = [
              V1Rel.Col.int ("id", #id),
              V1Rel.Col.string ("grp", #grp),
              V1Rel.Col.int ("ts", #ts),
              V1Rel.Col.real ("px", #px)
            ],
            fds = []
          }
          val rel = V1Rel.fromList tsSpec [
            {id = 1, grp = "A", ts = 10, px = 10.0},
            {id = 2, grp = "A", ts = 20, px = 10.0},
            {id = 3, grp = "A", ts = 30, px = 15.0},
            {id = 4, grp = "A", ts = 40, px = 12.0}
          ]
          val ord = V1Window.orderBy (fn (a, b) => Int.compare (#ts a, #ts b)) rel
          val h2 = V1Window.head 2 ord
          val t2 = V1Window.tail 2 ord
          val s12 = V1Window.slice (1, 2) ord
          val rn = V1Window.evalWindow V1Window.rowNumber ord
          val rk = V1Window.evalWindow (V1Window.rank (fn (a, b) => Real.compare (#px a, #px b))) ord
          val drk = V1Window.evalWindow (V1Window.denseRank (fn (a, b) => Real.compare (#px a, #px b))) ord
          val lg = V1Window.evalWindow (V1Window.lag (1, #px)) ord
          val ld = V1Window.evalWindow (V1Window.lead (1, #px)) ord
          val cs = V1Window.evalWindow (V1Window.cumsum #px) ord
          val cp = V1Window.evalWindow (V1Window.cumprod #px) ord
          val cmin = V1Window.evalWindow (V1Window.cummin #px) ord
          val cmax = V1Window.evalWindow (V1Window.cummax #px) ord
          val rMean = V1Window.evalWindow (V1Window.rollingCountMean {window = 2, minPeriods = 2, get = #px}) ord
          val rRangeSum = V1Window.evalWindow (V1Window.rollingRangeSum {
            time = #ts,
            inWindow = fn (tOld, tCurr) => tCurr - tOld <= 15,
            minPeriods = 1,
            get = #px
          }) ord
          val optRealEq = OrdHash.equal (OrdHash.option OrdHash.realTotal)
        in
          Expect.eq (fn xs => String.concatWith "," (List.map Int.toString xs))
            ("head 2", [1, 2], fn () => List.map #id (V1Window.toOrderedList h2));
          Expect.eq (fn xs => String.concatWith "," (List.map Int.toString xs))
            ("tail 2", [3, 4], fn () => List.map #id (V1Window.toOrderedList t2));
          Expect.eq (fn xs => String.concatWith "," (List.map Int.toString xs))
            ("slice (1,2)", [2, 3], fn () => List.map #id (V1Window.toOrderedList s12));
          Expect.eq (fn xs => String.concatWith "," (List.map Int.toString xs))
            ("rowNumber", [1, 2, 3, 4], fn () => Vector.foldr (op ::) [] rn);
          Expect.that ("rank [10,10,15,12] -> [1,1,3,4]",
            Vector.foldr (op ::) [] rk = [1, 1, 3, 4]);
          Expect.that ("denseRank [10,10,15,12] -> [1,1,2,3]",
            Vector.foldr (op ::) [] drk = [1, 1, 2, 3]);
          Expect.that ("lag 1",
            optRealEq (Vector.sub (lg, 0), NONE) andalso approxEq 1.0E~12 (Option.valOf (Vector.sub (lg, 2)), 10.0));
          Expect.that ("lead 1",
            optRealEq (Vector.sub (ld, 3), NONE) andalso approxEq 1.0E~12 (Option.valOf (Vector.sub (ld, 2)), 12.0));
          Expect.that ("cumsum last = 47.0", approxEq 1.0E~12 (Vector.sub (cs, 3), 47.0));
          Expect.that ("cumprod last = 18000.0", approxEq 1.0E~12 (Vector.sub (cp, 3), 18000.0));
          Expect.that ("cummin last = 10.0", approxEq 1.0E~12 (Vector.sub (cmin, 3), 10.0));
          Expect.that ("cummax last = 15.0", approxEq 1.0E~12 (Vector.sub (cmax, 3), 15.0));
          Expect.that ("rollingCountMean(2, min=2)",
            optRealEq (Vector.sub (rMean, 0), NONE) andalso approxEq 1.0E~12 (Option.valOf (Vector.sub (rMean, 2)), 12.5));
          Expect.that ("rollingRangeSum(15) at idx 2 = 25.0",
            approxEq 1.0E~12 (Option.valOf (Vector.sub (rRangeSum, 2)), 25.0))
        end),

      Test.it "partitionBy + windowOver + asofJoin (Backward/Forward/Nearest with tolerance)" (fn () =>
        let
          type trade = {sym : string, ts : int, qty : int}
          type quote = {sym : string, ts : int, bid : real}
          val trades = V1Window.fromOrderedList {name = SOME "trades", columns = [], fds = []} [
            {sym = "AAPL", ts = 100, qty = 10},
            {sym = "AAPL", ts = 104, qty = 20},
            {sym = "AAPL", ts = 120, qty = 30},
            {sym = "MSFT", ts = 105, qty = 50}
          ]
          val quotes = V1Window.fromOrderedList {name = SOME "quotes", columns = [], fds = []} [
            {sym = "AAPL", ts = 98, bid = 180.0},
            {sym = "AAPL", ts = 105, bid = 181.0},
            {sym = "MSFT", ts = 100, bid = 370.0}
          ]
          val joinedBack = V1Window.asofJoin {
            direction = V1Window.Backward,
            byLeft = #sym,
            byRight = #sym,
            byOrdHash = OrdHash.string,
            timeLeft = #ts,
            timeRight = #ts,
            cmpTime = Int.compare,
            distance = fn (a, b) => Real.fromInt (Int.abs (a - b)),
            tolerance = SOME 5.0,
            columns = [],
            combine = fn (t : trade, oq : quote option) => (#ts t, Option.map #bid oq)
          } (trades, quotes)
          val joinedNear = V1Window.asofJoin {
            direction = V1Window.Nearest,
            byLeft = #sym,
            byRight = #sym,
            byOrdHash = OrdHash.string,
            timeLeft = #ts,
            timeRight = #ts,
            cmpTime = Int.compare,
            distance = fn (a, b) => Real.fromInt (Int.abs (a - b)),
            tolerance = SOME 5.0,
            columns = [],
            combine = fn (t : trade, oq : quote option) => (#ts t, Option.map #bid oq)
          } (trades, quotes)
          val joinedFwd = V1Window.asofJoin {
            direction = V1Window.Forward,
            byLeft = #sym,
            byRight = #sym,
            byOrdHash = OrdHash.string,
            timeLeft = #ts,
            timeRight = #ts,
            cmpTime = Int.compare,
            distance = fn (a, b) => Real.fromInt (Int.abs (a - b)),
            tolerance = SOME 5.0,
            columns = [],
            combine = fn (t : trade, oq : quote option) => (#ts t, Option.map #bid oq)
          } (trades, quotes)
          val resBack = V1Window.toOrderedList joinedBack
          val resFwd = V1Window.toOrderedList joinedFwd
          val resNear = V1Window.toOrderedList joinedNear
          val partOver = V1Window.windowOver {
            partition = (#sym, OrdHash.string),
            winOp = V1Window.cumsumInt #qty,
            columns = [],
            combine = fn (t, c) => (#sym t, c)
          } trades
          val optRealEq = OrdHash.equal (OrdHash.option OrdHash.realTotal)
        in
          (* Backward tol=5: 100->98 (diff 2), 104->NONE (diff 6 > 5), 120->NONE (diff 15 > 5), MSFT 105->100 (diff 5) *)
          Expect.that ("asof Backward",
            optRealEq (#2 (List.nth (resBack, 0)), SOME 180.0)
            andalso optRealEq (#2 (List.nth (resBack, 1)), NONE)
            andalso optRealEq (#2 (List.nth (resBack, 2)), NONE)
            andalso optRealEq (#2 (List.nth (resBack, 3)), SOME 370.0));
          (* Forward tol=5: 100->105 (diff 5 -> 181.0), 104->105 (diff 1 -> 181.0), 120->NONE, MSFT 105->NONE *)
          Expect.that ("asof Forward",
            optRealEq (#2 (List.nth (resFwd, 0)), SOME 181.0)
            andalso optRealEq (#2 (List.nth (resFwd, 1)), SOME 181.0)
            andalso optRealEq (#2 (List.nth (resFwd, 2)), NONE)
            andalso optRealEq (#2 (List.nth (resFwd, 3)), NONE));
          (* Nearest tol=5: 104->105 (diff 1 <= 5 -> 181.0) *)
          Expect.that ("asof Nearest",
            optRealEq (#2 (List.nth (resNear, 1)), SOME 181.0));
          Expect.that ("windowOver partitioned cumsum",
            V1Window.toOrderedList partOver = [("AAPL", 10), ("AAPL", 30), ("AAPL", 60), ("MSFT", 50)])
        end)
    ]

  (* ---- 6. QuickCheck Algebraic Laws ---- *)

  type kv = {k : int, v : int}
  val kvKey : (kv, int) V1Rel.key = V1Rel.uniqueKey {name = "k", get = #k, ordHash = OrdHash.int}
  fun kvEq (a : kv, b : kv) = #k a = #k b andalso #v a = #v b
  fun kvSpec (p : V1Rel.index_policy) : kv V1Rel.spec =
    V1Rel.simpleSpec {policy = p, primary = V1Rel.anyKey kvKey, rowEqual = SOME kvEq}

  fun mkCompatibleRel (p : V1Rel.index_policy) (xs : int list) : kv V1Rel.rel =
    V1Rel.fromList (kvSpec p) (List.map (fn k => {k = k, v = k * 10 + 1}) xs)

  fun sameKvRel (a : kv V1Rel.rel, b : kv V1Rel.rel) : bool =
    let
      val la = V1Rel.toSortedList a
      val lb = V1Rel.toSortedList b
    in
      List.length la = List.length lb
      andalso ListPair.all kvEq (la, lb)
    end

  val smallIntListArb : int list Arb.arb =
    Arb.list (Arb.intRange (0, 20))

  val propertyTests =
    Test.describe "QuickCheckLaws" [
      Test.property "set union commutativity, associativity, idempotence" (fn () =>
        Prop.forAll (Arb.triple (smallIntListArb, smallIntListArb, smallIntListArb)) (fn (xs, ys, zs) =>
          let
            val r1 = mkCompatibleRel V1Rel.EagerAvl xs
            val r2 = mkCompatibleRel V1Rel.EagerAvl ys
            val r3 = mkCompatibleRel V1Rel.EagerAvl zs
            val comm = sameKvRel (V1Rel.union (r1, r2), V1Rel.union (r2, r1))
            val assoc = sameKvRel (V1Rel.union (V1Rel.union (r1, r2), r3),
                                   V1Rel.union (r1, V1Rel.union (r2, r3)))
            val idem = sameKvRel (V1Rel.union (r1, r1), r1)
          in
            Prop.holds (comm andalso assoc andalso idem)
          end)),

      Test.property "difference and intersect algebraic identities" (fn () =>
        Prop.forAll (Arb.pair (smallIntListArb, smallIntListArb)) (fn (xs, ys) =>
          let
            val r1 = mkCompatibleRel V1Rel.EagerHash xs
            val r2 = mkCompatibleRel V1Rel.EagerHash ys
            val emp = V1Rel.empty (kvSpec V1Rel.EagerHash)
            val selfDiff = V1Rel.isEmpty (V1Rel.difference (r1, r1))
            val empDiff = sameKvRel (V1Rel.difference (r1, emp), r1)
            val interComm = sameKvRel (V1Rel.intersect (r1, r2), V1Rel.intersect (r2, r1))
            val unionDiff = sameKvRel (V1Rel.difference (V1Rel.union (r1, r2), r2),
                                       V1Rel.difference (r1, r2))
          in
            Prop.holds (selfDiff andalso empDiff andalso interComm andalso unionDiff)
          end)),

      Test.property "selection commutativity and join pushdown" (fn () =>
        Prop.forAll (Arb.pair (smallIntListArb, smallIntListArb)) (fn (xs, ys) =>
          let
            val r1 = mkCompatibleRel V1Rel.LazyMemo xs
            val r2 = mkCompatibleRel V1Rel.LazyMemo ys
            fun p1 (r : kv) = #k r mod 2 = 0
            fun p2 (r : kv) = #k r >= 5
            val sComm = sameKvRel (V1Rel.select p1 (V1Rel.select p2 r1),
                                   V1Rel.select p2 (V1Rel.select p1 r1))
            val lhs = V1Rel.select p1 (V1Rel.equijoin {
              leftKey = kvKey, rightKey = kvKey,
              spec = kvSpec V1Rel.LazyMemo,
              combine = fn (a, _) => a
            } (r1, r2))
            val rhs = V1Rel.equijoin {
              leftKey = kvKey, rightKey = kvKey,
              spec = kvSpec V1Rel.LazyMemo,
              combine = fn (a, _) => a
            } (V1Rel.select p1 r1, r2)
          in
            Prop.holds (sComm andalso sameKvRel (lhs, rhs))
          end)),

      Test.property "division bound: (R div S) x S <= R" (fn () =>
        Prop.forAll (Arb.pair (Arb.list (Arb.pair (Arb.intRange (0, 5), Arb.intRange (0, 4))),
                               Arb.list (Arb.intRange (0, 4)))) (fn (rPairs, sList) =>
          let
            type rp = {q : int, d : int}
            type sp = {d : int}
            type qp = {q : int}
            val rpKey : (rp, int * int) V1Rel.key =
              V1Rel.uniqueKey {name = "qd", get = fn x => (#q x, #d x),
                ordHash = OrdHash.pair (OrdHash.int, OrdHash.int)}
            val rqKey : (rp, int) V1Rel.key =
              V1Rel.secondaryKey {name = "q", unique = false, get = #q, ordHash = OrdHash.int}
            val rdKey : (rp, int) V1Rel.key =
              V1Rel.secondaryKey {name = "d", unique = false, get = #d, ordHash = OrdHash.int}
            val spKey : (sp, int) V1Rel.key =
              V1Rel.uniqueKey {name = "d", get = #d, ordHash = OrdHash.int}
            val qpKey : (qp, int) V1Rel.key =
              V1Rel.uniqueKey {name = "q", get = #q, ordHash = OrdHash.int}
            val rpSpec = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey rpKey,
              rowEqual = SOME (fn (a, b) => #q a = #q b andalso #d a = #d b)}
            val spSpec = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey spKey,
              rowEqual = SOME (fn (a, b) => #d a = #d b)}
            val qpSpec = V1Rel.simpleSpec {policy = V1Rel.EagerAvl, primary = V1Rel.anyKey qpKey,
              rowEqual = SOME (fn (a, b) => #q a = #q b)}
            val rRel = V1Rel.fromList rpSpec (List.map (fn (q, d) => {q = q, d = d}) rPairs)
            val sRel = V1Rel.fromList spSpec (List.map (fn d => {d = d}) sList)
            val qRel = V1Rel.divide {
              divisorKey = spKey,
              dividendDivisorKey = rdKey,
              quotientKey = rqKey,
              quotientOrdHash = OrdHash.int,
              spec = qpSpec,
              makeRow = fn q => {q = q}
            } (rRel, sRel)
            val prod = V1Rel.product {
              spec = rpSpec,
              combine = fn (q, s) => {q = #q q, d = #d s}
            } (qRel, sRel)
          in
            Prop.holds (V1Rel.isEmpty (V1Rel.difference (prod, rRel)))
          end)),

      Test.property "EagerAvl == EagerHash == LazyMemo under randomized mutations" (fn () =>
        Prop.forAll (Arb.list (Arb.triple (Arb.intRange (0, 2), Arb.intRange (0, 25), Arb.intRange (0, 100))))
          (fn ops =>
            let
              fun applyOps (pol : V1Rel.index_policy) : kv V1Rel.rel =
                List.foldl (fn ((kind, k, v), rel) =>
                  case kind of
                    0 => V1Rel.upsert {k = k, v = v} rel
                  | 1 => V1Rel.insertWith (fn (a, b) => {k = #k a, v = #v a + #v b}) {k = k, v = v} rel
                  | _ => V1Rel.delete kvKey k rel)
                  (V1Rel.empty (kvSpec pol)) ops
              val rAvl = applyOps V1Rel.EagerAvl
              val rHash = applyOps V1Rel.EagerHash
              val rLazy = applyOps V1Rel.LazyMemo
              val rangeA = V1Rel.rangeLookup kvKey (5, 18) rAvl
              val rangeH = V1Rel.rangeLookup kvKey (5, 18) rHash
              val rangeL = V1Rel.rangeLookup kvKey (5, 18) rLazy
            in
              Prop.holds (sameKvRel (rAvl, rHash) andalso sameKvRel (rAvl, rLazy)
                          andalso ListPair.all kvEq (rangeA, rangeH)
                          andalso ListPair.all kvEq (rangeA, rangeL))
            end))
    ]

  val allTests =
    Test.describe "M2_V1Param" [
      indexTests,
      d6AndTypesTests,
      raTests,
      dfAndIoTests,
      windowTests,
      propertyTests
    ]
end

val () = Suite.main V1Tests.allTests
