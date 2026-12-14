(* Comprehensive Verification Suite for V9 Hybrid Relations over
   --experimental-records (M12B):
   - V7-compatible RA, --experimental-records (#lab, with, where, \, ++, _ordHash, order type)
   - O(N)/O(N log N) bulk ingest/dedup scaling (10k & 100k rows)
   - Binary-search asofJoin (10k x 20k) & AVL/binary-search rangeLookup (10k x 1k)
   - Persistent HAMT/AVL OLTP ops (10k init + 5k insert/upsert/deleteByKey + snapshots)
   - V9Wcoj CSR/LFTJ cyclic triangle join (skewed hub+cycle) & hetero var_ty
   - V9Ivm DBSP Z-set delta maintenance (stepJoin + groupCountSumRealDelta)
   - V9Plan SQLite filter+join+groupby+limit pushdown (uc12b_pushdown <= 10/100k,
     uc12b_hybrid < 25k/100k) and 100k SQLite under --heap-limit 16777216 *)

fun v9TestDateHash (d : CivilDate.t) : word = #hash OrdHash.civilDate d
order type CivilDate.t = CivilDate.compare and v9TestDateHash

structure V9PolyHelpers =
struct
  fun getId r = #id r
  fun addBonusTag (r, tag) = {r with bonusTag = tag}
  fun bumpSal (r, delta) = {r where sal = #sal r + delta}
  fun dropAux r = r \ {aux}
  fun mergeRows (a, b) = a ++ b
  fun hashAndShow x =
    let val d = _ordHash
    in (#hash d x, #show d x) end
end

structure V9Tests =
struct
  infix 0 |>
  fun x |> f = f x

  val total = ref 0
  val failures = ref 0

  fun check (name : string) (ok : bool) : unit =
    (total := !total + 1;
     if ok then ()
     else (failures := !failures + 1; print ("FAIL: " ^ name ^ "\n")))

  fun raises (name : string) (pred : exn -> bool) (f : unit -> 'a) : unit =
    (total := !total + 1;
     (ignore (f ()); failures := !failures + 1; print ("FAIL (no exn): " ^ name ^ "\n"))
     handle e =>
       if pred e then ()
       else (failures := !failures + 1;
             print ("FAIL (wrong exn " ^ exnMessage e ^ "): " ^ name ^ "\n")))

  datatype dept_tag = Eng | Ops | Sales

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~6

  fun nowMs () : real =
    Real.fromLargeInt (Time.toMilliseconds (Time.now ()))

  (* ---- 1. Core RA, --experimental-records, FDs & D6 Policies ---- *)

  fun testCoreRAAndRecordExt () =
    let
      val kEmpId = V9Rel.key "id" ["id"] #id _ordHash
      val kEmpName = V9Rel.key "name" ["name"] #name _ordHash
      val empSpec = V9Rel.makeSpec {
        name = SOME "emps",
        policy = V9Rel.EagerHash,
        keys = [V9Rel.anyKey kEmpId, V9Rel.anyKey kEmpName],
        rowEqual = NONE,
        columns = [
          V9Rel.Col.int ("id", #id),
          V9Rel.Col.string ("name", #name),
          V9Rel.Col.int ("dept", #dept),
          V9Rel.Col.int ("sal", #sal)
        ],
        fds = [(["id"], ["name", "dept", "sal"]), (["name"], ["id"])]
      }
      val emps = V9Rel.fromList empSpec [
        {id = 1, name = "Ada", dept = 10, sal = 120},
        {id = 2, name = "Bob", dept = 10, sal = 90},
        {id = 3, name = "Cy",  dept = 20, sal = 150},
        {id = 4, name = "Dan", dept = 20, sal = 110}
      ]

      val kDept = V9Rel.key "dept" ["dept"] #dept _ordHash
      val deptSpec = V9Rel.makeSpec {
        name = SOME "depts",
        policy = V9Rel.EagerAvl,
        keys = [V9Rel.anyKey kDept],
        rowEqual = NONE,
        columns = [
          V9Rel.Col.int ("dept", #dept),
          V9Rel.Col.string ("dname", #dname)
        ],
        fds = []
      }
      val depts = V9Rel.fromList deptSpec [
        {dept = 10, dname = "Engineering"},
        {dept = 30, dname = "Operations"}
      ]

      val e0 = V9Rel.empty deptSpec
      val s1 = V9Rel.singleton deptSpec {dept = 99, dname = "Research"}
      val eng = V9Rel.selectWithFds [FdSet.ConstEq "dept"] (fn r => #dept r = 10) emps
      val high = V9Rel.select (fn r => #sal r >= 110) emps

      val kProjName = V9Rel.key "name" ["name"] #name _ordHash
      val projSpec = V9Rel.makeSpec {
        name = SOME "names",
        policy = V9Rel.LazyMemo,
        keys = [V9Rel.anyKey kProjName],
        rowEqual = NONE,
        columns = [V9Rel.Col.string ("name", #name), V9Rel.Col.int ("dept", #dept)],
        fds = []
      }
      val pNames = V9Rel.project {
        keep = ["name", "dept"],
        spec = SOME projSpec,
        proj = fn r => {name = #name r, dept = #dept r}
      } emps

      val noKeySpec = V9Rel.makeSpec {
        name = SOME "bad",
        policy = V9Rel.EagerHash,
        keys = [],
        rowEqual = NONE,
        columns = [V9Rel.Col.int ("dept", #dept)],
        fds = []
      }

      val kExtId = V9Rel.key "id" ["id"] #id _ordHash
      val extSpec = V9Rel.makeSpec {
        name = SOME "emps_ext",
        policy = V9Rel.EagerHash,
        keys = [V9Rel.anyKey kExtId],
        rowEqual = NONE,
        columns = [
          V9Rel.Col.int ("id", #id),
          V9Rel.Col.string ("name", #name),
          V9Rel.Col.int ("dept", #dept),
          V9Rel.Col.int ("sal", #sal),
          V9Rel.Col.int ("bonus", #bonus)
        ],
        fds = []
      }
      val extended = V9Rel.extend {
        newAttr = "bonus",
        deps = ["sal"],
        spec = extSpec,
        f = fn r => {r with bonus = #sal r div 10}
      } emps

      val raised = V9Rel.update (fn r => V9PolyHelpers.bumpSal (r, 15)) emps

      val kDeptId = V9Rel.key "deptId" ["deptId"] #deptId _ordHash
      val renSpec = V9Rel.makeSpec {
        name = SOME "depts_ren",
        policy = V9Rel.EagerHash,
        keys = [V9Rel.anyKey kDeptId],
        rowEqual = NONE,
        columns = [
          V9Rel.Col.int ("deptId", #deptId),
          V9Rel.Col.string ("deptName", #deptName)
        ],
        fds = []
      }
      val deptsRen = V9Rel.rename {
        mapping = [("dept", "deptId"), ("dname", "deptName")],
        spec = renSpec,
        f = fn r => {deptId = #dept r, deptName = #dname r}
      } depts

      val kJoinId = V9Rel.key "id" ["id"] #id _ordHash
      val joinSpec = V9Rel.makeSpec {
        name = SOME "emp_dept",
        policy = V9Rel.EagerHash,
        keys = [V9Rel.anyKey kJoinId],
        rowEqual = NONE,
        columns = [
          V9Rel.Col.int ("id", #id),
          V9Rel.Col.string ("name", #name),
          V9Rel.Col.int ("dept", #dept),
          V9Rel.Col.int ("sal", #sal),
          V9Rel.Col.string ("deptName", #deptName)
        ],
        fds = []
      }
      val eqJoined = V9Rel.equijoinOn {
        leftKey = #dept,
        rightKey = #deptId,
        dict = _ordHash,
        eqPairs = [("dept", "deptId")],
        spec = joinSpec,
        merge = fn (l, r) => l ++ (r \ {deptId})
      } (emps, deptsRen)

      val semi = V9Rel.semijoin #dept #dept _ordHash (emps, depts)
      val anti = V9Rel.antijoin #dept #dept _ordHash (emps, depts)

      val kOptId = V9Rel.key "key" ["id", "dept"] (fn r => (#id r, #dept r)) _ordHash
      val outerSpec = V9Rel.makeSpec {
        name = SOME "outer",
        policy = V9Rel.EagerHash,
        keys = [V9Rel.anyKey kOptId],
        rowEqual = NONE,
        columns = [
          V9Rel.Col.intOpt ("id", #id),
          V9Rel.Col.stringOpt ("name", #name),
          V9Rel.Col.intOpt ("dept", #dept),
          V9Rel.Col.stringOpt ("dname", #dname)
        ],
        fds = []
      }
      val lj = V9Rel.leftJoin {
        leftKey = #dept, rightKey = #dept, dict = _ordHash, spec = outerSpec,
        onMatch = fn (l, r) => {id = SOME (#id l), name = SOME (#name l), dept = SOME (#dept l), dname = SOME (#dname r)},
        onLeftOnly = fn l => {id = SOME (#id l), name = SOME (#name l), dept = SOME (#dept l), dname = NONE}
      } (emps, depts)
      val rj = V9Rel.rightJoin {
        leftKey = #dept, rightKey = #dept, dict = _ordHash, spec = outerSpec,
        onMatch = fn (l, r) => {id = SOME (#id l), name = SOME (#name l), dept = SOME (#dept r), dname = SOME (#dname r)},
        onRightOnly = fn r => {id = NONE, name = NONE, dept = SOME (#dept r), dname = SOME (#dname r)}
      } (emps, depts)
      val fj = V9Rel.fullJoin {
        leftKey = #dept, rightKey = #dept, dict = _ordHash, spec = outerSpec,
        onMatch = fn (l, r) => {id = SOME (#id l), name = SOME (#name l), dept = SOME (#dept l), dname = SOME (#dname r)},
        onLeftOnly = fn l => {id = SOME (#id l), name = SOME (#name l), dept = SOME (#dept l), dname = NONE},
        onRightOnly = fn r => {id = NONE, name = NONE, dept = SOME (#dept r), dname = SOME (#dname r)}
      } (emps, depts)

      val u1 = V9Rel.union (eng, high)
      val d1 = V9Rel.difference (emps, eng)
      val i1 = V9Rel.intersect (eng, high)

      (* divide *)
      val kSC = V9Rel.key "sc" ["student", "course"] (fn r => (#student r, #course r)) _ordHash
      val takenSpec = V9Rel.makeSpec {
        name = SOME "taken", policy = V9Rel.EagerHash, keys = [V9Rel.anyKey kSC], rowEqual = NONE,
        columns = [V9Rel.Col.string ("student", #student), V9Rel.Col.string ("course", #course)], fds = []
      }
      val kC = V9Rel.key "course" ["course"] #course _ordHash
      val reqSpec = V9Rel.makeSpec {
        name = SOME "req", policy = V9Rel.EagerHash, keys = [V9Rel.anyKey kC], rowEqual = NONE,
        columns = [V9Rel.Col.string ("course", #course)], fds = []
      }
      val kStu = V9Rel.key "student" ["student"] #student _ordHash
      val stuSpec = V9Rel.makeSpec {
        name = SOME "grads", policy = V9Rel.EagerHash, keys = [V9Rel.anyKey kStu], rowEqual = NONE,
        columns = [V9Rel.Col.string ("student", #student)], fds = []
      }
      val taken = V9Rel.fromList takenSpec [
        {student = "Ada", course = "CS1"},
        {student = "Ada", course = "CS2"},
        {student = "Bob", course = "CS1"}
      ]
      val req = V9Rel.fromList reqSpec [{course = "CS1"}, {course = "CS2"}]
      val grads = V9Rel.divide {
        groupKey = #student, groupDict = _ordHash,
        matchKey = #course, divKey = #course, matchDict = _ordHash,
        spec = stuSpec, mkRow = fn r => {student = #student r}
      } (taken, req)

      (* groupBy *)
      val kGrpDept = V9Rel.key "dept" ["dept"] #dept _ordHash
      val grpSpec = V9Rel.makeSpec {
        name = SOME "dept_stats", policy = V9Rel.EagerHash, keys = [V9Rel.anyKey kGrpDept], rowEqual = NONE,
        columns = [
          V9Rel.Col.int ("dept", #dept),
          V9Rel.Col.int ("cnt", #cnt),
          V9Rel.Col.int ("uniqSal", #uniqSal),
          V9Rel.Col.int ("sumSal", #sumSal),
          V9Rel.Col.real ("meanSal", #meanSal),
          V9Rel.Col.int ("minSal", #minSal),
          V9Rel.Col.int ("maxSal", #maxSal)
        ],
        fds = []
      }
      val grp = V9Rel.groupBy {
        by = #dept, byAttrs = ["dept"],
        aggAttrs = ["cnt", "uniqSal", "sumSal", "meanSal", "minSal", "maxSal"],
        dict = _ordHash, spec = grpSpec,
        build = fn (d, rs) => {
          dept = d,
          cnt = V9Rel.Agg.run V9Rel.Agg.count rs,
          uniqSal = V9Rel.Agg.run (V9Rel.Agg.countDistinct #sal _ordHash) rs,
          sumSal = V9Rel.Agg.run (V9Rel.Agg.sumInt #sal) rs,
          meanSal = V9Rel.Agg.run (V9Rel.Agg.mean (Real.fromInt o #sal)) rs,
          minSal = V9Rel.Agg.run (V9Rel.Agg.minBy #sal _ordHash) rs,
          maxSal = V9Rel.Agg.run (V9Rel.Agg.maxBy #sal _ordHash) rs
        }
      } emps

      fun getAttr (r : {id : int, name : string, dept : int, sal : int}, a : string) : string =
        case a of
          "id" => Int.toString (#id r)
        | "name" => #name r
        | "dept" => Int.toString (#dept r)
        | "sal" => Int.toString (#sal r)
        | _ => ""
    in
      check "empty & singleton" (V9Rel.isEmpty e0 andalso V9Rel.size s1 = 1);
      check "select eng/high" (V9Rel.size eng = 2 andalso V9Rel.size high = 3);
      check "project size" (V9Rel.size pNames = 4);
      raises "project drops all candidate keys"
        (fn V9Rel.InvalidKeySpec _ => true | _ => false)
        (fn () => V9Rel.project {keep = ["dept"], spec = SOME noKeySpec, proj = fn r => {dept = #dept r}} emps);
      check "extend bonus" (List.exists (fn r => #id r = 1 andalso #bonus r = 12) (V9Rel.toList extended));
      check "update bumpSal" (List.exists (fn r => #id r = 2 andalso #sal r = 105) (V9Rel.toList raised));
      check "equijoinOn ++ \\" (V9Rel.size eqJoined = 2);
      check "semijoin/antijoin" (V9Rel.size semi = 2 andalso V9Rel.size anti = 2);
      check "left/right/full join" (V9Rel.size lj = 4 andalso V9Rel.size rj = 3 andalso V9Rel.size fj = 5);
      check "union/difference/intersect" (V9Rel.size u1 = 4 andalso V9Rel.size d1 = 2 andalso V9Rel.size i1 = 1);
      check "divide" (V9Rel.size grads = 1 andalso #student (hd (V9Rel.toList grads)) = "Ada");
      check "groupBy stats"
        (V9Rel.size grp = 2 andalso
         List.exists (fn r =>
           #dept r = 10 andalso #cnt r = 2 andalso #uniqSal r = 2 andalso
           #sumSal r = 210 andalso approx (#meanSal r, 105.0) andalso
           #minSal r = 90 andalso #maxSal r = 120) (V9Rel.toList grp));
      check "verifyFds holds" (not (Option.isSome (V9Rel.verifyFds getAttr emps)));
      check "poly helpers & order type"
        (V9PolyHelpers.getId {id = 7, x = "a"} = 7 andalso
         #bonusTag (V9PolyHelpers.addBonusTag ({a = 1}, "hi")) = "hi" andalso
         #x (V9PolyHelpers.dropAux {x = 5, aux = 9}) = 5 andalso
         #b (V9PolyHelpers.mergeRows ({a = 1}, {b = 2})) = 2 andalso
         #2 (V9PolyHelpers.hashAndShow (Eng, [1, 2])) = "(Eng, [1, 2])" andalso
         #compare _ordHash (CivilDate.fromYmd {year = 2026, month = 1, day = 1},
                             CivilDate.fromYmd {year = 2026, month = 1, day = 2}) = LESS)
    end

  fun testD6AndBridges () =
    let
      val kId = V9Rel.key "id" ["id"] #id _ordHash
      val kTag = V9Rel.secondaryKey "tag" ["tag"] #tag _ordHash
      val sp = V9Rel.makeSpec {
        name = SOME "items",
        policy = V9Rel.LazyMemo,
        keys = [V9Rel.anyKey kId],
        rowEqual = SOME (fn (a, b) => #id a = #id b andalso #tag a = #tag b andalso approx (#score a, #score b)),
        columns = [
          V9Rel.Col.int ("id", #id),
          V9Rel.Col.string ("tag", #tag),
          V9Rel.Col.real ("score", #score)
        ],
        fds = []
      }
      val r0 = V9Rel.fromList sp [
        {id = 1, tag = "a", score = 10.0},
        {id = 2, tag = "a", score = 20.0},
        {id = 3, tag = "b", score = 30.0}
      ]
      val idemp = V9Rel.insert {id = 1, tag = "a", score = 10.0} r0
      val up = V9Rel.upsert {id = 1, tag = "a", score = 99.0} r0
      val comb = V9Rel.insertWith (fn (oR, nR) => {oR where score = #score oR + #score nR})
                   {id = 2, tag = "a", score = 5.0} r0
      val del = V9Rel.deleteByKey kId 3 r0
      val hit1 = V9Rel.lookup kId 2 r0
      val hitTag = V9Rel.lookup kTag "a" r0
      val mb1 = V9Rel.memoBuilds r0
      val hitTagB = V9Rel.lookup kTag "b" r0
      val mb2 = V9Rel.memoBuilds r0
      val rng = V9Rel.rangeLookup kId (SOME 2) (SOME 3) r0
      val mb3 = V9Rel.memoBuilds r0

      val nan = 0.0 / 0.0
      val kStrictReal = V9Rel.key "x" ["x"] #x V9Rel.strictRealDict
      val strictRealSpec = V9Rel.makeSpec {
        name = SOME "strict_real", policy = V9Rel.EagerAvl,
        keys = [V9Rel.anyKey kStrictReal], rowEqual = NONE,
        columns = [V9Rel.Col.real ("x", #x)], fds = []
      }

      (* CSV, JSON, SQLite, TableFmt, ParityHarness *)
      val csvTxt = V9Rel.toCsv Csv.defaultConfig r0
      val fromCsvRel = V9Rel.fromCsv {
        config = Csv.defaultConfig, spec = sp,
        parseRow = fn (_, [sid, stag, sscore]) =>
          {id = valOf (Int.fromString sid), tag = stag, score = valOf (Real.fromString sscore)}
          | _ => raise Fail "bad csv"
      } csvTxt
      val jsonTxt = V9Rel.toJsonString r0
      val fromJsonRel = V9Rel.fromJsonString {
        spec = sp,
        parseRow = fn [Json.Number sid, Json.String stag, Json.Number sscore] =>
          {id = valOf (Int.fromString sid), tag = stag, score = valOf (Real.fromString sscore)}
          | _ => raise Fail "bad json"
      } jsonTxt

      val ord = V9Rel.orderBy #id _ordHash r0
      val rollM = V9Rel.rollingMean {window = 2, minPeriods = 1, get = #score} ord
      val rollS = V9Rel.rollingStd {window = 2, minPeriods = 2, get = #score} ord

      val fmt = V9Rel.format TableFmt.asciiConfig r0
      val canon = V9Rel.toCanonical {workload = "V9_ITEMS"} r0
      val () = V9Rel.installPrinters ()
    in
      check "D6 idempotent insert" (V9Rel.size idemp = 3);
      raises "D6 KeyConflict"
        (fn V9Rel.KeyConflict _ => true | _ => false)
        (fn () => V9Rel.insert {id = 1, tag = "a", score = 99.0} r0);
      check "D6 upsert" (List.exists (fn r => #id r = 1 andalso approx (#score r, 99.0)) (V9Rel.toList up));
      check "D6 insertWith" (List.exists (fn r => #id r = 2 andalso approx (#score r, 25.0)) (V9Rel.toList comb));
      check "D6 deleteByKey" (V9Rel.size del = 2 andalso List.null (V9Rel.lookup kId 3 del));
      check "primary lookup" (List.length hit1 = 1 andalso #id (hd hit1) = 2);
      check "lazy memo secondary lookup"
        (List.length hitTag = 2 andalso List.length hitTagB = 1 andalso mb1 = 1 andalso mb2 = 1 andalso mb3 = 2);
      check "rangeLookup" (List.map #id rng = [2, 3]);
      raises "NaNKey on strictRealSpec"
        (fn V9Rel.NaNKey => true | _ => false)
        (fn () => V9Rel.singleton strictRealSpec {x = nan});
      check "CSV & JSON roundtrip" (V9Rel.size fromCsvRel = 3 andalso V9Rel.size fromJsonRel = 3);
      check "rollingMean & rollingStd"
        (List.length rollM = 3 andalso approx (valOf (List.nth (rollM, 1)), 15.0) andalso
         not (Option.isSome (List.nth (rollS, 0))) andalso Option.isSome (List.nth (rollS, 1)));
      check "TableFmt & Canonical" (String.size fmt > 20 andalso List.length (#rows canon) = 3)
    end

  (* ---- 2. Bulk Ingest & Dedup Scaling (10k & 100k rows, no O(N^2) cliff) ---- *)

  fun testBulkIngestAndDedupScaling () =
    let
      val kId = V9Rel.key "id" ["id"] #id _ordHash
      val spHash = V9Rel.makeSpec {
        name = SOME "bulk_hash", policy = V9Rel.LazyMemo,
        keys = [V9Rel.anyKey kId],
        rowEqual = SOME (fn (a, b) => #id a = #id b andalso #grp a = #grp b),
        columns = [], fds = []
      }
      val spAvl = V9Rel.makeSpec {
        name = SOME "bulk_avl", policy = V9Rel.EagerAvl,
        keys = [V9Rel.anyKey kId],
        rowEqual = SOME (fn (a, b) => #id a = #id b andalso #grp a = #grp b),
        columns = [], fds = []
      }

      (* 10,000 rows with 2,500 exact duplicates -> 10,000 unique *)
      val n10k = 10000
      val rows10k = List.tabulate (n10k, fn i => {id = i, grp = i mod 50, v = Real.fromInt i * 0.5})
      val dupRows10k = rows10k @ List.tabulate (2500, fn i => {id = i * 4, grp = (i * 4) mod 50, v = Real.fromInt (i * 4) * 0.5})
      val t0 = nowMs ()
      val r10k = V9Rel.fromList spHash dupRows10k
      val r10kAvl = V9Rel.fromList spAvl rows10k
      val dt10k = nowMs () - t0

      (* 100,000 rows bulk ingest + select + equijoin + groupBy *)
      val n100k = 100000
      val rows100k = List.tabulate (n100k, fn i => {id = i, grp = i mod 100, v = Real.fromInt (i mod 1000)})
      val t1 = nowMs ()
      val r100k = V9Rel.fromList spHash rows100k
      val dt100k = nowMs () - t1

      val filt = V9Rel.select (fn r => #grp r < 20) r100k
      val kGrp = V9Rel.key "grp" ["grp"] #grp _ordHash
      val gSpec = V9Rel.makeSpec {
        name = SOME "grp100k", policy = V9Rel.EagerHash,
        keys = [V9Rel.anyKey kGrp], rowEqual = NONE, columns = [], fds = []
      }
      val grped = V9Rel.groupBy {
        by = #grp, byAttrs = ["grp"], aggAttrs = ["cnt", "tot"],
        dict = _ordHash, spec = gSpec,
        build = fn (g, rs) => {grp = g, cnt = V9Rel.Agg.run V9Rel.Agg.count rs, tot = V9Rel.Agg.run (V9Rel.Agg.sumReal #v) rs}
      } filt
      val uRel = V9Rel.union (r10k, V9Rel.fromList spHash (List.tabulate (5000, fn i => {id = 10000 + i, grp = i mod 50, v = 1.0})))
      val () = print ("PERF V9 bulk 10k+dedup+avl=" ^ Real.toString dt10k ^ "ms, 100k fromList=" ^ Real.toString dt100k ^ "ms\n")
    in
      check "10k dedup size" (V9Rel.size r10k = 10000 andalso V9Rel.size r10kAvl = 10000);
      check "100k bulk ingest size" (V9Rel.size r100k = 100000);
      check "100k bulk ingest fast (< 2000ms)" (dt100k < 2000.0);
      check "100k select+groupBy" (V9Rel.size filt = 20000 andalso V9Rel.size grped = 20);
      check "10k+5k union O(N)" (V9Rel.size uRel = 15000)
    end

  (* ---- 3. Binary-Search asofJoin & AVL/Sorted-Vec rangeLookup ---- *)

  fun testAsofAndRangeLookup () =
    let
      (* 10k rows rangeLookup across EagerAvl, EagerHash, LazyMemo *)
      val nRange = 10000
      val kId = V9Rel.key "id" ["id"] #id _ordHash
      val kScore = V9Rel.secondaryKey "score" ["score"] #score _ordHash
      fun mkSp pol = V9Rel.makeSpec {
        name = SOME "rng", policy = pol,
        keys = [V9Rel.anyKey kId, V9Rel.anyKey kScore],
        rowEqual = NONE, columns = [], fds = []
      }
      val rows = List.tabulate (nRange, fn i => {id = i, score = (i * 7) mod 10000})
      val rAvl = V9Rel.fromList (mkSp V9Rel.EagerAvl) rows
      val rHash = V9Rel.fromList (mkSp V9Rel.EagerHash) rows
      val rLazy = V9Rel.fromList (mkSp V9Rel.LazyMemo) rows

      val qs = List.tabulate (1000, fn q => let val lo = (q * 13) mod 9900 in (lo, lo + 50) end)
      val tAvl0 = nowMs ()
      val sumAvl = List.foldl (fn ((lo, hi), a) => a + List.length (V9Rel.rangeLookup kScore (SOME lo) (SOME hi) rAvl)) 0 qs
      val dtAvl = nowMs () - tAvl0
      val sumHash = List.foldl (fn ((lo, hi), a) => a + List.length (V9Rel.rangeLookup kScore (SOME lo) (SOME hi) rHash)) 0 qs
      val tLazy0 = nowMs ()
      val sumLazy = List.foldl (fn ((lo, hi), a) => a + List.length (V9Rel.rangeLookup kScore (SOME lo) (SOME hi) rLazy)) 0 qs
      val dtLazy = nowMs () - tLazy0
      val () = print ("PERF V9 rangeLookup 10k x 1k: EagerAvl=" ^ Real.toString dtAvl ^ "ms, LazyMemo=" ^ Real.toString dtLazy ^ "ms\n")

      (* 10k trades x 20k quotes binary-search asofJoin *)
      val nT = 10000
      val nQ = 20000
      val tk = V9Rel.key "tid" ["tid"] #tid _ordHash
      val qk = V9Rel.key "qid" ["qid"] #qid _ordHash
      val ok = V9Rel.key "tid" ["tid"] #tid _ordHash
      val tSp = V9Rel.makeSpec {name = NONE, policy = V9Rel.LazyMemo, keys = [V9Rel.anyKey tk], rowEqual = NONE, columns = [], fds = []}
      val qSp = V9Rel.makeSpec {name = NONE, policy = V9Rel.LazyMemo, keys = [V9Rel.anyKey qk], rowEqual = NONE, columns = [], fds = []}
      val oSp = V9Rel.makeSpec {name = NONE, policy = V9Rel.LazyMemo, keys = [V9Rel.anyKey ok], rowEqual = NONE, columns = [], fds = []}
      val tOrd = V9Rel.orderBy #ts _ordHash (V9Rel.fromList tSp
        (List.tabulate (nT, fn i => {tid = i, sym = i mod 20, ts = Real.fromInt (i * 2 + 1)})))
      val qOrd = V9Rel.orderBy #ts _ordHash (V9Rel.fromList qSp
        (List.tabulate (nQ, fn i => {qid = i, sym = i mod 20, ts = Real.fromInt i, bid = 100.0 + Real.fromInt (i mod 50)})))

      val tAsof0 = nowMs ()
      val asofB = V9Rel.asofJoin {
        direction = V9Rel.Backward,
        byLeft = #sym, byRight = #sym, groupDict = _ordHash,
        timeLeft = #ts, timeRight = #ts,
        tolerance = SOME 15.0,
        spec = oSp,
        merge = fn (tr, qOpt) => {tid = #tid tr, sym = #sym tr, ts = #ts tr, bid = Option.map #bid qOpt}
      } (tOrd, qOrd)
      val dtAsof = nowMs () - tAsof0
      val asofF = V9Rel.asofJoin {
        direction = V9Rel.Forward,
        byLeft = #sym, byRight = #sym, groupDict = _ordHash,
        timeLeft = #ts, timeRight = #ts,
        tolerance = SOME 25.0,
        spec = oSp,
        merge = fn (tr, qOpt) => {tid = #tid tr, sym = #sym tr, ts = #ts tr, bid = Option.map #bid qOpt}
      } (tOrd, qOrd)
      val asofN = V9Rel.asofJoin {
        direction = V9Rel.Nearest,
        byLeft = #sym, byRight = #sym, groupDict = _ordHash,
        timeLeft = #ts, timeRight = #ts,
        tolerance = SOME 25.0,
        spec = oSp,
        merge = fn (tr, qOpt) => {tid = #tid tr, sym = #sym tr, ts = #ts tr, bid = Option.map #bid qOpt}
      } (tOrd, qOrd)
      val () = print ("PERF V9 asofJoin 10k x 20k=" ^ Real.toString dtAsof ^ "ms\n")
    in
      check "rangeLookup parity across Avl/Hash/Lazy" (sumAvl = 51000 andalso sumHash = sumAvl andalso sumLazy = sumAvl);
      check "rangeLookup LazyMemo builds once" (V9Rel.memoBuilds rLazy = 1);
      check "asofJoin 10k x 20k Backward/Forward/Nearest"
        (V9Rel.orderedLength asofB = nT andalso V9Rel.orderedLength asofF = nT andalso V9Rel.orderedLength asofN = nT)
    end

  (* ---- 4. Persistent HAMT & AVL OLTP Ops (B11) ---- *)

  fun testOltpPersistentOps () =
    let
      val nInit = 10000
      val nOps = 5000
      val kId = V9Rel.key "id" ["id"] #id _ordHash
      fun runFor pol =
        let
          val sp = V9Rel.makeSpec {
            name = SOME "oltp", policy = pol,
            keys = [V9Rel.anyKey kId], rowEqual = NONE, columns = [], fds = []
          }
          val rel0 = V9Rel.fromList sp (List.tabulate (nInit, fn i => {id = i + 1, bal = 100.0 + Real.fromInt i}))
          val t0 = nowMs ()
          fun step (i, (rel, snaps)) =
            if i >= nOps then (rel, snaps)
            else
              let
                val opKind = i mod 5
                val rel' =
                  if opKind = 0 then
                    V9Rel.insert {id = nInit + (i div 5) + 1, bal = Real.fromInt i} rel
                  else if opKind = 1 then
                    V9Rel.deleteByKey kId ((i mod nInit) + 1) rel
                  else
                    V9Rel.upsert {id = ((i * 7) mod nInit) + 1, bal = Real.fromInt i * 1.5} rel
                val snaps' = if i mod 500 = 0 then (V9Rel.size rel, rel) :: snaps else snaps
              in
                step (i + 1, (rel', snaps'))
              end
          val (relF, snaps) = step (0, (rel0, []))
          val dt = nowMs () - t0
          val snapsOk = List.all (fn (sz, r) => V9Rel.size r = sz) snaps
        in
          (dt, V9Rel.size relF, snapsOk, V9Rel.size rel0)
        end
      val (dtHash, szHash, okHash, origHash) = runFor V9Rel.EagerHash
      val (dtAvl, szAvl, okAvl, origAvl) = runFor V9Rel.EagerAvl
      val () = print ("PERF V9 OLTP 10k+5k ops: HashOverlay=" ^ Real.toString dtHash ^ "ms, Avl=" ^ Real.toString dtAvl ^ "ms\n")
    in
      check "OLTP HashOverlay snapshots & size" (okHash andalso origHash = nInit andalso szHash = szAvl);
      check "OLTP Avl snapshots & size" (okAvl andalso origAvl = nInit)
    end

  (* ---- 5. V9Wcoj Cyclic Triangle Join & Datalog ---- *)

  fun testWcojAndDatalog () =
    let
      (* Skewed hub+cycle graph: 0 <-> 1..K plus chain 1..K (597 triangles for K=800) *)
      val kHub = 800
      val hubOut = List.tabulate (kHub, fn i => {src = 0, dst = i + 1})
      val hubIn = List.tabulate (kHub, fn i => {src = i + 1, dst = 0})
      val chain = List.tabulate (kHub - 1, fn i => {src = i + 1, dst = i + 2})
      val ek = V9Rel.key "e" ["src", "dst"] (fn r : {src : int, dst : int} => (#src r, #dst r)) _ordHash
      val eSp = V9Rel.makeSpec {name = SOME "edges", policy = V9Rel.EagerHash, keys = [V9Rel.anyKey ek], rowEqual = NONE, columns = [], fds = []}
      val edgesRel = V9Rel.fromList eSp (hubOut @ hubIn @ chain)

      val triK = V9Rel.key "tri" ["x", "y", "z"] (fn r : {x : int, y : int, z : int} => (#x r, #y r, #z r)) _ordHash
      val triSp = V9Rel.makeSpec {name = SOME "tris", policy = V9Rel.EagerHash, keys = [V9Rel.anyKey triK], rowEqual = NONE, columns = [], fds = []}
      val t0 = nowMs ()
      val trisRel = V9Wcoj.triangles {
        src = #src, dst = #dst, dict = _ordHash, spec = triSp,
        build = fn (x, y, z) => {x = x, y = y, z = z}
      } edgesRel
      val dtWcoj = nowMs () - t0
      val () = print ("PERF V9Wcoj skewed hub K=800 triangles=" ^ Real.toString dtWcoj ^ "ms (count=" ^ Int.toString (V9Rel.size trisRel) ^ ")\n")

      (* Parity check against binary join on small dense graph *)
      val smallEdges = [
        {src = 1, dst = 2}, {src = 2, dst = 3}, {src = 3, dst = 1},
        {src = 2, dst = 1}, {src = 1, dst = 3}, {src = 3, dst = 2},
        {src = 1, dst = 4}, {src = 4, dst = 2}
      ]
      val smallRel = V9Rel.fromList eSp smallEdges
      val smallTrisWcoj = V9Wcoj.triangles {
        src = #src, dst = #dst, dict = _ordHash, spec = triSp,
        build = fn (x, y, z) => {x = x, y = y, z = z}
      } smallRel
      val p2k = V9Rel.key "p2" ["x", "y", "z"] (fn r : {x : int, y : int, z : int} => (#x r, #y r, #z r)) _ordHash
      val p2Sp = V9Rel.makeSpec {name = NONE, policy = V9Rel.EagerHash, keys = [V9Rel.anyKey p2k], rowEqual = NONE, columns = [], fds = []}
      val twoPaths = V9Rel.equijoinOn {
        leftKey = #dst, rightKey = #src, dict = _ordHash,
        eqPairs = [("dst", "src")], spec = p2Sp,
        merge = fn (e1, e2) => {x = #src e1, y = #dst e1, z = #dst e2}
      } (smallRel, smallRel)
      val smallTrisBin = V9Rel.semijoin (fn r => (#z r, #x r)) (fn e => (#src e, #dst e)) _ordHash (twoPaths, smallRel)

      (* Heterogeneous var_ty 3-way join *)
      val tInt : int V9Wcoj.var_ty = V9Wcoj.mkVarTy _ordHash
      val tStr : string V9Wcoj.var_ty = V9Wcoj.mkVarTy _ordHash
      val rAB = V9Rel.fromList (V9Rel.makeSpec {
        name = NONE, policy = V9Rel.EagerHash,
        keys = [V9Rel.anyKey (V9Rel.key "ab" ["a", "b"] (fn r : {a : int, b : string} => (#a r, #b r)) _ordHash)],
        rowEqual = NONE, columns = [], fds = []
      }) [{a = 1, b = "x"}, {a = 2, b = "y"}, {a = 1, b = "z"}]
      val rBC = V9Rel.fromList (V9Rel.makeSpec {
        name = NONE, policy = V9Rel.EagerHash,
        keys = [V9Rel.anyKey (V9Rel.key "bc" ["b", "c"] (fn r : {b : string, c : int} => (#b r, #c r)) _ordHash)],
        rowEqual = NONE, columns = [], fds = []
      }) [{b = "x", c = 10}, {b = "z", c = 20}]
      val rCA = V9Rel.fromList (V9Rel.makeSpec {
        name = NONE, policy = V9Rel.EagerHash,
        keys = [V9Rel.anyKey (V9Rel.key "ca" ["c", "a"] (fn r : {c : int, a : int} => (#c r, #a r)) _ordHash)],
        rowEqual = NONE, columns = [], fds = []
      }) [{c = 10, a = 1}, {c = 20, a = 2}]
      val trAB = V9Wcoj.adaptRel2 (tInt, tStr) ("a", "b") (fn r => (#a r, #b r)) rAB
      val trBC = V9Wcoj.adaptRel2 (tStr, tInt) ("b", "c") (fn r => (#b r, #c r)) rBC
      val trCA = V9Wcoj.adaptRel2 (tInt, tInt) ("c", "a") (fn r => (#c r, #a r)) rCA
      val heteroOut = V9Wcoj.unadapt3 (tInt, tStr, tInt) (V9Wcoj.wcoj {
        vars = ["a", "b", "c"],
        atoms = [V9Wcoj.atom (trAB, ["a", "b"]), V9Wcoj.atom (trBC, ["b", "c"]), V9Wcoj.atom (trCA, ["c", "a"])]
      })

      val tc = V9Wcoj.reach _ordHash [(1, 2), (2, 3), (3, 4)]
    in
      (* Each undirected triangle (0, i, i+1) yields 3 cyclic rotations in directed graph with 0<->i and i->i+1 *)
      check "WCOJ skewed hub K=800 triangles" (V9Rel.size trisRel = 799 * 3);
      check "WCOJ parity with binary join"
        (V9Rel.size smallTrisWcoj = V9Rel.size smallTrisBin andalso V9Rel.size smallTrisWcoj > 0);
      check "WCOJ hetero var_ty" (heteroOut = [(1, "x", 10)]);
      check "WCOJ semi-naive reach" (List.length tc = 6)
    end

  (* ---- 6. V9Ivm DBSP Z-set Delta Maintenance (B10) ---- *)

  fun testIvmDbsp () =
    let
      val nOrd = 2000
      val nCust = 200
      val custsList = List.tabulate (nCust, fn i => {cid = i + 1, seg = (i mod 5) + 1, active = i mod 4 <> 0})
      val ordsList = List.tabulate (nOrd, fn i => {oid = i + 1, cid = (i mod nCust) + 1, amt = 10.0 + Real.fromInt (i mod 50)})
      val custsZ = V9Ivm.filter #active (V9Ivm.fromList _ordHash custsList)
      val emptyCusts = V9Ivm.empty (V9Ivm.dictOf custsZ)
      val ordsZ0 = V9Ivm.fromList _ordHash ordsList

      val (jSt0, jOut0) = V9Ivm.initJoin {
        leftKey = #cid, rightKey = #cid, keyDict = _ordHash,
        combine = fn (o', c) => {oid = #oid o', seg = #seg c, amt = #amt o'},
        outDict = _ordHash
      } (ordsZ0, custsZ)
      val (gSt0, gOut0) = V9Ivm.initGroupCountSumReal {
        key = #seg, keyDict = _ordHash, value = #amt,
        combine = fn (s, cnt, tot) => {seg = s, cnt = cnt, tot = tot},
        outDict = _ordHash
      } jOut0

      fun batchAt b =
        let
          val dels = List.tabulate (10, fn k =>
            let val idx = (b * 10 + k) mod nOrd
            in ({oid = idx + 1, cid = (idx mod nCust) + 1, amt = 10.0 + Real.fromInt (idx mod 50)}, ~1) end)
          val ins = List.tabulate (10, fn k =>
            let val oid = nOrd + b * 10 + k + 1
            in ({oid = oid, cid = (oid mod nCust) + 1, amt = 25.0 + Real.fromInt k}, 1) end)
        in
          V9Ivm.fromWeightedList _ordHash (dels @ ins)
        end

      fun runBatches (b, curOrds, jSt, gSt, curView, okAcc) =
        if b >= 25 then (curView, okAcc)
        else
          let
            val dOrd = batchAt b
            val curOrds' = V9Ivm.add (curOrds, dOrd)
            val (jSt', dJ) = V9Ivm.stepJoin (jSt, dOrd, emptyCusts)
            val (gSt', dG) = V9Ivm.groupCountSumRealDelta (gSt, dJ)
            val curView' = V9Ivm.add (curView, dG)

            (* Batch oracle *)
            val batchJ = V9Ivm.equijoin {
              leftKey = #cid, rightKey = #cid, keyDict = _ordHash,
              combine = fn (o', c) => {oid = #oid o', seg = #seg c, amt = #amt o'},
              outDict = _ordHash
            } (curOrds', custsZ)
            val batchG = V9Ivm.groupCountSumReal {
              key = #seg, keyDict = _ordHash, value = #amt,
              combine = fn (s, cnt, tot) => {seg = s, cnt = cnt, tot = tot},
              outDict = _ordHash
            } batchJ
            val same =
              V9Ivm.supportSize curView' = V9Ivm.supportSize batchG andalso
              ListPair.all (fn (a : {seg : int, cnt : int, tot : real}, b : {seg : int, cnt : int, tot : real}) =>
                #seg a = #seg b andalso #cnt a = #cnt b andalso approx (#tot a, #tot b))
                (V9Ivm.support curView', V9Ivm.support batchG)
          in
            runBatches (b + 1, curOrds', jSt', gSt', curView', okAcc andalso same)
          end
      val (finalView, allMatch) = runBatches (0, ordsZ0, jSt0, gSt0, gOut0, true)

      (* groupSum intermediate count=0, sum<>0 edge case + distinctDelta *)
      val gs0 = V9Ivm.fromWeightedList _ordHash [({k = "a", v = 10}, 1), ({k = "a", v = 30}, ~1)]
      val (gsSt0, gsOut0) = V9Ivm.initGroupSum {
        key = #k, keyDict = _ordHash, value = #v,
        combine = fn (k, s) => {k = k, s = s}, outDict = _ordHash
      } gs0
      val (gsSt1, dGs1) = V9Ivm.groupSumDelta (gsSt0, V9Ivm.singleton _ordHash ({k = "a", v = 50}, 1))
      val gsOut1 = V9Ivm.add (gsOut0, dGs1)
      val _ = gsSt1
    in
      check "DBSP stepJoin + groupCountSumRealDelta matches batch across 25 batches"
        (allMatch andalso V9Ivm.supportSize finalView = 5);
      check "DBSP groupSum zero-count nonzero-sum edge case"
        (V9Ivm.support gsOut1 = [{k = "a", s = 30}])
    end

  (* ---- 7. V9Plan Projection Pruning, SQLite Pushdown (100k) & Bounded Heap ---- *)

  fun testPlanAnd100kSqlite () =
    let
      (* Projection pruning on Scan *)
      val readLog : string list ref = ref []
      val scanP = V9Plan.scanColumns {
        id = "wide",
        cols = [
          V9Plan.fromScalars ("id", V9Expr.TInt, [V9Expr.SInt 1, V9Expr.SInt 2]),
          V9Plan.fromScalars ("sal", V9Expr.TReal, [V9Expr.SReal 100.0, V9Expr.SReal 200.0]),
          V9Plan.fromScalars ("dead1", V9Expr.TStr, [V9Expr.SStr "x", V9Expr.SStr "y"]),
          V9Plan.fromScalars ("dead2", V9Expr.TInt, [V9Expr.SInt 9, V9Expr.SInt 8])
        ],
        onReadCol = SOME (fn nm => readLog := nm :: !readLog)
      }
      val prunedP =
        V9Plan.pipe (scanP,
          V9Plan.filter (V9Expr.E.gt (V9Expr.E.col "sal", V9Expr.E.real 120.0)))
        |> (fn p => V9Plan.selectCols ["id"] p)
      val prunedRes = V9Plan.toList (fn rv => {id = V9Plan.rowInt (rv, "id")}) prunedP
      val explainTxt = V9Plan.explainString prunedP

      (* 100k SQLite DB: uc12b_pushdown + uc12b_hybrid + scale100k round-trip *)
      val dbPath = "/tmp/rune_v9_100k_test.sqlite"
      val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())
      val nDims = 500
      val nFacts = 100000
      val () = Sqlite.withDb dbPath (fn db =>
        Sqlite.withTransaction db SqliteSql.TxImmediate (fn db' =>
          let
            val () = Sqlite.exec (db',
              "CREATE TABLE dims (dim_id INTEGER PRIMARY KEY, region TEXT NOT NULL, dim_cat TEXT NOT NULL, weight REAL NOT NULL)")
            val () = Sqlite.exec (db',
              "CREATE TABLE facts (fact_id INTEGER PRIMARY KEY, dim_id INTEGER NOT NULL, amount REAL NOT NULL, qty INTEGER NOT NULL, tag TEXT NOT NULL)")
            val cats = Vector.fromList ["Hardware", "Software", "Services", "Cloud"]
            val tags = Vector.fromList ["A", "B", "C", "D"]
            val () = Sqlite.withStmt (db', "INSERT INTO dims VALUES (?, ?, ?, ?)") (fn st =>
              let
                fun insD i =
                  if i > nDims then ()
                  else
                    (Sqlite.reset st;
                     Sqlite.clearBindings st;
                     Sqlite.bindInt (st, 1, i);
                     Sqlite.bindText (st, 2, "REG-" ^ Int.toString ((i mod 15) + 1));
                     Sqlite.bindText (st, 3, Vector.sub (cats, i mod 4));
                     Sqlite.bindReal (st, 4, 1.0 + Real.fromInt (i mod 5) * 0.5);
                     ignore (Sqlite.step st);
                     insD (i + 1))
              in insD 1 end)
            val () = Sqlite.withStmt (db', "INSERT INTO facts VALUES (?, ?, ?, ?, ?)") (fn st =>
              let
                fun insF i =
                  if i > nFacts then ()
                  else
                    let val k = i div 2
                    in
                      Sqlite.reset st;
                      Sqlite.clearBindings st;
                      Sqlite.bindInt (st, 1, i);
                      Sqlite.bindInt (st, 2, (k mod nDims) + 1);
                      Sqlite.bindReal (st, 3, 10.0 + Real.fromInt (i mod 190));
                      Sqlite.bindInt (st, 4, (i mod 10) + 1);
                      Sqlite.bindText (st, 5, Vector.sub (tags, i mod 4));
                      ignore (Sqlite.step st);
                      insF (i + 1)
                    end
              in insF 1 end)
          in () end))

      val kReg = V9Rel.key "region" ["region"] #region _ordHash
      val outSpec = V9Rel.makeSpec {
        name = SOME "uc12b_out", policy = V9Rel.EagerHash, keys = [V9Rel.anyKey kReg],
        rowEqual = NONE,
        columns = [
          V9Rel.Col.string ("region", #region),
          V9Rel.Col.int ("n_facts", #n_facts),
          V9Rel.Col.real ("total_amt", #total_amt)
        ],
        fds = []
      }

      val pushCnt = SqliteBridge.newCounter ()
      val hybCnt = SqliteBridge.newCounter ()
      val scaleCnt = SqliteBridge.newCounter ()

      val (pushRel, hybOrd, oracleOrd, scaleRel) = Sqlite.withDb dbPath (fn db =>
        let
          val factsSch = [
            ("fact_id", V9Expr.TInt), ("dim_id", V9Expr.TInt),
            ("amount", V9Expr.TReal), ("qty", V9Expr.TInt), ("tag", V9Expr.TStr)
          ]
          val dimsSch = [
            ("dim_id", V9Expr.TInt), ("region", V9Expr.TStr),
            ("dim_cat", V9Expr.TStr), ("weight", V9Expr.TReal)
          ]

          val pushPlan =
            V9Plan.scanSqlite {db = db, table = "facts", schema = factsSch, tracker = SOME pushCnt}
            |> V9Plan.join {
                 right = V9Plan.scanSqlite {db = db, table = "dims", schema = dimsSch, tracker = SOME pushCnt},
                 leftOn = ["dim_id"], rightOn = ["dim_id"], how = V9Plan.Inner, suffix = "_r"
               }
            |> V9Plan.filter (V9Expr.E.andE (
                 V9Expr.E.eq (V9Expr.E.col "dim_cat", V9Expr.E.str "Hardware"),
                 V9Expr.E.gt (V9Expr.E.col "amount", V9Expr.E.real 50.0)))
            |> V9Plan.groupBy ["region"] [
                 V9Expr.A.count "n_facts",
                 V9Expr.A.sum ("total_amt", V9Expr.E.mul (V9Expr.E.col "amount", V9Expr.E.col "weight"))
               ]
            |> V9Plan.sort [("total_amt", V9Plan.Desc), ("region", V9Plan.Asc)]
            |> V9Plan.limit 10

          val tagOrMod3 =
            V9Expr.E.udf {
              name = "tag_or_round_mod3",
              retTy = V9Expr.TBool,
              fnVal = fn [V9Expr.SStr t, V9Expr.SReal amt] =>
                           V9Expr.SBool (t = "A" orelse Real.round amt mod 3 = 0)
                       | _ => V9Expr.SBool false
            } [V9Expr.E.col "tag", V9Expr.E.col "amount"]

          val hybPlan =
            V9Plan.scanSqlite {db = db, table = "facts", schema = factsSch, tracker = SOME hybCnt}
            |> V9Plan.join {
                 right = V9Plan.scanSqlite {db = db, table = "dims", schema = dimsSch, tracker = SOME hybCnt},
                 leftOn = ["dim_id"], rightOn = ["dim_id"], how = V9Plan.Inner, suffix = "_r"
               }
            |> V9Plan.filter (V9Expr.E.andE (
                 V9Expr.E.andE (
                   V9Expr.E.eq (V9Expr.E.col "dim_cat", V9Expr.E.str "Hardware"),
                   V9Expr.E.gt (V9Expr.E.col "amount", V9Expr.E.real 50.0)),
                 tagOrMod3))
            |> V9Plan.groupBy ["region"] [
                 V9Expr.A.count "n_facts",
                 V9Expr.A.sum ("total_amt", V9Expr.E.mul (V9Expr.E.col "amount", V9Expr.E.col "weight"))
               ]
            |> V9Plan.sort [("total_amt", V9Plan.Desc), ("region", V9Plan.Asc)]
            |> V9Plan.limit 10

          (* Direct SQL oracle for hybrid query *)
          val oracleRows =
            Sqlite.query (db,
              "SELECT d.region, COUNT(*) AS n_facts, SUM(f.amount * d.weight) AS total_amt "
              ^ "FROM facts f INNER JOIN dims d ON f.dim_id = d.dim_id "
              ^ "WHERE d.dim_cat = 'Hardware' AND f.amount > 50.0 "
              ^ "AND (f.tag = 'A' OR (CAST(ROUND(f.amount) AS INTEGER) % 3) = 0) "
              ^ "GROUP BY d.region ORDER BY total_amt DESC, d.region ASC LIMIT 10", [])
          val oracleOrd0 = V9Rel.orderedFromList outSpec (List.map (fn r => {
            region = Sqlite.colText (r, 0),
            n_facts = Sqlite.colInt (r, 1),
            total_amt = Sqlite.colReal (r, 2)
          }) oracleRows)

          (* scale100k SQLite pipeline: fact_id mod 2 = 0 JOIN dim_id mod 4 = 0 -> groupBy tag *)
          val scalePlan =
            V9Plan.scanSqlite {db = db, table = "facts", schema = factsSch, tracker = SOME scaleCnt}
            |> V9Plan.filter (V9Expr.E.eq (V9Expr.E.modulo (V9Expr.E.col "fact_id", V9Expr.E.int 2), V9Expr.E.int 0))
            |> V9Plan.join {
                 right = V9Plan.scanSqlite {db = db, table = "dims", schema = dimsSch, tracker = NONE}
                         |> V9Plan.filter (V9Expr.E.eq (V9Expr.E.col "dim_cat", V9Expr.E.str "Hardware")),
                 leftOn = ["dim_id"], rightOn = ["dim_id"], how = V9Plan.Inner, suffix = "_r"
               }
            |> V9Plan.groupBy ["region"] [
                 V9Expr.A.count "n_facts",
                 V9Expr.A.sum ("total_amt", V9Expr.E.mul (V9Expr.E.col "amount", V9Expr.E.col "weight"))
               ]

          fun decodeOut rv = {
            region = V9Plan.rowStr (rv, "region"),
            n_facts = V9Plan.rowInt (rv, "n_facts"),
            total_amt = V9Plan.rowReal (rv, "total_amt")
          }
          val pRel = V9Plan.toRel {spec = outSpec, decode = decodeOut} pushPlan
          val hOrd = V9Plan.toOrdered {spec = outSpec, decode = decodeOut} hybPlan
          val sRel = V9Plan.toRel {spec = outSpec, decode = decodeOut} scalePlan
        in
          (pRel, hOrd, oracleOrd0, sRel)
        end)
      handle e => ((OS.FileSys.remove dbPath handle OS.SysErr _ => ()); raise e)

      val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())
      val pushFetched = SqliteBridge.fetchedRows pushCnt
      val hybFetched = SqliteBridge.fetchedRows hybCnt
      val scaleFetched = SqliteBridge.fetchedRows scaleCnt
      val hybMatch =
        V9Rel.orderedLength hybOrd = V9Rel.orderedLength oracleOrd andalso
        ListPair.all (fn (a, b) =>
          #region a = #region b andalso #n_facts a = #n_facts b andalso approx (#total_amt a, #total_amt b))
          (V9Rel.orderedToList hybOrd, V9Rel.orderedToList oracleOrd)
      val scaleTot = List.foldl (fn (r, s) => s + #n_facts r) 0 (V9Rel.toList scaleRel)
      val () = print ("TELEMETRY uc12b_pushdown=" ^ Int.toString pushFetched
                      ^ "/100500, uc12b_hybrid=" ^ Int.toString hybFetched
                      ^ "/100500, scale100k_fetched=" ^ Int.toString scaleFetched
                      ^ " (matched=" ^ Int.toString scaleTot ^ ")\n")
    in
      check "V9Plan projection pruning skips dead columns"
        (prunedRes = [{id = 2}] andalso
         not (List.exists (fn s => s = "dead1" orelse s = "dead2") (!readLog)) andalso
         String.isSubstring "Optimized Physical Plan" explainTxt);
      check "V9Plan uc12b_pushdown fetches <= 10 / 100500 rows"
        (pushFetched <= 10 andalso V9Rel.size pushRel = 10);
      check "V9Plan uc12b_hybrid pushes SQL JOIN+WHERE (< 25k/100k) and matches SQL oracle"
        (hybFetched > 0 andalso hybFetched < 25000 andalso hybMatch);
      check "V9Plan scale100k SQLite pushdown groups & count exact"
        (scaleFetched <= 20 andalso scaleTot = 12500)
    end

  (* ---- 9. Gate 2 Regression Tests ---- *)

  fun testGate2Regressions () =
    let
      (* Bug 1: AggStd, AggVar, AggNUnique, AggMin/Max skipping SNull, and empty global GroupBy *)
      val grpCol = V9Plan.fromScalars ("g", V9Expr.TInt, [
        V9Expr.SInt 1, V9Expr.SInt 1, V9Expr.SInt 1, V9Expr.SInt 1, V9Expr.SInt 1,
        V9Expr.SInt 2,
        V9Expr.SInt 3, V9Expr.SInt 3
      ])
      val valCol = V9Plan.fromScalars ("x", V9Expr.TInt, [
        V9Expr.SNull, V9Expr.SInt 2, V9Expr.SInt 4, V9Expr.SNull, V9Expr.SInt 4,
        V9Expr.SInt 10,
        V9Expr.SNull, V9Expr.SNull
      ])
      val gPlan =
        V9Plan.scanColumns {id = "g1", cols = [grpCol, valCol], onReadCol = NONE}
        |> V9Plan.groupBy ["g"] [
             V9Expr.A.count "cnt",
             V9Expr.A.min ("mn", V9Expr.E.col "x"),
             V9Expr.A.max ("mx", V9Expr.E.col "x"),
             V9Expr.A.var ("vr", V9Expr.E.col "x"),
             V9Expr.A.std ("sd", V9Expr.E.col "x"),
             V9Expr.A.nUnique ("nu", V9Expr.E.col "x")
           ]
        |> V9Plan.sort [("g", V9Plan.Asc)]
      val gRows = V9Plan.toList (fn rv => {
        g = V9Plan.rowInt (rv, "g"),
        cnt = V9Plan.rowInt (rv, "cnt"),
        mn = V9Plan.rowIntOpt (rv, "mn"),
        mx = V9Plan.rowIntOpt (rv, "mx"),
        vr = V9Plan.rowRealOpt (rv, "vr"),
        sd = V9Plan.rowRealOpt (rv, "sd"),
        nu = V9Plan.rowInt (rv, "nu")
      }) gPlan

      (* Empty global GroupBy: keys = [], nrows = 0 -> 1 row *)
      val emptySrc = V9Plan.scanColumns {
        id = "empty_tbl",
        cols = [V9Plan.fromScalars ("x", V9Expr.TInt, [])],
        onReadCol = NONE
      }
      val emptyGlobalPlan =
        emptySrc
        |> V9Plan.groupBy [] [
             V9Expr.A.count "cnt",
             V9Expr.A.sum ("sm", V9Expr.E.col "x"),
             V9Expr.A.mean ("mn_avg", V9Expr.E.col "x"),
             V9Expr.A.min ("mn", V9Expr.E.col "x"),
             V9Expr.A.max ("mx", V9Expr.E.col "x"),
             V9Expr.A.var ("vr", V9Expr.E.col "x"),
             V9Expr.A.std ("sd", V9Expr.E.col "x"),
             V9Expr.A.nUnique ("nu", V9Expr.E.col "x")
           ]
      val emptyGlobalRows = V9Plan.toList (fn rv => {
        cnt = V9Plan.rowInt (rv, "cnt"),
        sm = V9Plan.rowRealOpt (rv, "sm"),
        avg = V9Plan.rowRealOpt (rv, "mn_avg"),
        mn = V9Plan.rowIntOpt (rv, "mn"),
        mx = V9Plan.rowIntOpt (rv, "mx"),
        vr = V9Plan.rowRealOpt (rv, "vr"),
        sd = V9Plan.rowRealOpt (rv, "sd"),
        nu = V9Plan.rowInt (rv, "nu")
      }) emptyGlobalPlan

      (* Bug 2: LEFT JOIN SQLite pushdown puts right WHERE predicates into ON, keeping unmatched left rows *)
      val ldbPath = "/tmp/rune_v9_leftjoin_test.sqlite"
      val () = (OS.FileSys.remove ldbPath handle OS.SysErr _ => ())
      val (leftRows, leftExplain) =
        Sqlite.withDb ldbPath (fn db =>
          let
            val () = Sqlite.exec (db, "CREATE TABLE l_tbl (id INTEGER PRIMARY KEY, lval INTEGER);")
            val () = Sqlite.exec (db, "CREATE TABLE r_tbl (id INTEGER PRIMARY KEY, rval INTEGER, flag INTEGER);")
            val () = Sqlite.exec (db, "INSERT INTO l_tbl VALUES (1, 100), (2, 200), (3, 300);")
            val () = Sqlite.exec (db, "INSERT INTO r_tbl VALUES (1, 10, 1), (2, 20, 0);")
            val lSch = [("id", V9Expr.TInt), ("lval", V9Expr.TInt)]
            val rSch = [("id", V9Expr.TInt), ("rval", V9Expr.TInt), ("flag", V9Expr.TInt)]
            val lPlan =
              V9Plan.scanSqlite {db = db, table = "l_tbl", schema = lSch, tracker = NONE}
              |> V9Plan.join {
                   right = V9Plan.scanSqlite {db = db, table = "r_tbl", schema = rSch, tracker = NONE}
                           |> V9Plan.filter (V9Expr.E.eq (V9Expr.E.col "flag", V9Expr.E.int 1)),
                   leftOn = ["id"], rightOn = ["id"], how = V9Plan.Left, suffix = "_r"
                 }
              |> V9Plan.sort [("id", V9Plan.Asc)]
            val ex = V9Plan.explainString lPlan
            val res = V9Plan.toList (fn rv => (
              V9Plan.rowInt (rv, "id"),
              V9Plan.rowInt (rv, "lval"),
              V9Plan.rowIntOpt (rv, "rval")
            )) lPlan
          in
            (res, ex)
          end)
        handle e => ((OS.FileSys.remove ldbPath handle OS.SysErr _ => ()); raise e)
      val () = (OS.FileSys.remove ldbPath handle OS.SysErr _ => ())

      (* Bug 3: prune keeps Join suffix renaming synchronized with downstream GroupBy/Filter/Project *)
      val jReadL : string list ref = ref []
      val jLeft = V9Plan.scanColumns {
        id = "jl",
        cols = [
          V9Plan.fromScalars ("id", V9Expr.TInt, [V9Expr.SInt 1, V9Expr.SInt 2]),
          V9Plan.fromScalars ("shared", V9Expr.TInt, [V9Expr.SInt 100, V9Expr.SInt 200]),
          V9Plan.fromScalars ("dead_l", V9Expr.TInt, [V9Expr.SInt 9, V9Expr.SInt 9])
        ],
        onReadCol = SOME (fn c => jReadL := c :: !jReadL)
      }
      val jRight = V9Plan.scanColumns {
        id = "jr",
        cols = [
          V9Plan.fromScalars ("id", V9Expr.TInt, [V9Expr.SInt 1, V9Expr.SInt 2]),
          V9Plan.fromScalars ("shared", V9Expr.TInt, [V9Expr.SInt 11, V9Expr.SInt 22])
        ],
        onReadCol = NONE
      }
      val pruneJoinPlan =
        jLeft
        |> V9Plan.join {right = jRight, leftOn = ["id"], rightOn = ["id"], how = V9Plan.Inner, suffix = "_r"}
        |> V9Plan.filter (V9Expr.E.gt (V9Expr.E.col "shared_r", V9Expr.E.int 15))
        |> V9Plan.groupBy ["id"] [V9Expr.A.sum ("sum_sr", V9Expr.E.col "shared_r")]
      val pruneJoinRes = V9Plan.toList (fn rv => (V9Plan.rowInt (rv, "id"), V9Plan.rowReal (rv, "sum_sr"))) pruneJoinPlan

      (* Bug 4: In-memory Join skips NULL = NULL and coalesces shared key on Right join *)
      val njL = V9Plan.scanColumns {
        id = "njl",
        cols = [
          V9Plan.fromScalars ("id", V9Expr.TInt, [V9Expr.SNull, V9Expr.SInt 1]),
          V9Plan.fromScalars ("lv", V9Expr.TInt, [V9Expr.SInt 10, V9Expr.SInt 20])
        ],
        onReadCol = NONE
      }
      val njR = V9Plan.scanColumns {
        id = "njr",
        cols = [
          V9Plan.fromScalars ("id", V9Expr.TInt, [V9Expr.SNull, V9Expr.SInt 1, V9Expr.SInt 2]),
          V9Plan.fromScalars ("rv", V9Expr.TInt, [V9Expr.SInt 99, V9Expr.SInt 200, V9Expr.SInt 300])
        ],
        onReadCol = NONE
      }
      val innerNullRows =
        V9Plan.toList (fn rv => (V9Plan.rowIntOpt (rv, "id"), V9Plan.rowInt (rv, "lv"), V9Plan.rowInt (rv, "rv")))
          (njL |> V9Plan.join {right = njR, leftOn = ["id"], rightOn = ["id"], how = V9Plan.Inner, suffix = "_r"})
      val rightJoinRows =
        V9Plan.toList (fn rv => (V9Plan.rowIntOpt (rv, "id"), V9Plan.rowIntOpt (rv, "lv"), V9Plan.rowInt (rv, "rv")))
          (njL |> V9Plan.join {right = njR, leftOn = ["id"], rightOn = ["id"], how = V9Plan.Right, suffix = "_r"})
      val fullJoinRows =
        V9Plan.toList (fn rv => (
          V9Plan.rowIntOpt (rv, "id"), V9Plan.rowIntOpt (rv, "lv"),
          V9Plan.rowIntOpt (rv, "id_r"), V9Plan.rowIntOpt (rv, "rv")
        )) (njL |> V9Plan.join {right = njR, leftOn = ["id"], rightOn = ["id"], how = V9Plan.Full, suffix = "_r"})

      (* Bug 5: V9Wcoj 0-var first atom does not raise Subscript *)
      val rZeroNonEmpty = V9Wcoj.fromRows [] [Vector.fromList []]
      val rZeroEmpty = V9Wcoj.fromRows [] []
      val rXY = V9Wcoj.fromRows [("x", _ordHash), ("y", _ordHash)] [
        Vector.fromList [1, 2],
        Vector.fromList [3, 4]
      ]
      val wcojZeroNonEmpty = V9Wcoj.wcojRows {
        vars = ["x", "y"],
        atoms = [V9Wcoj.atom (rZeroNonEmpty, []), V9Wcoj.atom (rXY, ["x", "y"])]
      }
      val wcojZeroEmpty = V9Wcoj.wcojRows {
        vars = ["x", "y"],
        atoms = [V9Wcoj.atom (rZeroEmpty, []), V9Wcoj.atom (rXY, ["x", "y"])]
      }
    in
      check "Gate2 Bug1 AggStd/AggVar/AggNUnique & Min/Max SNull"
        (List.length gRows = 3 andalso
         let
           val r1 = List.nth (gRows, 0)
           val r2 = List.nth (gRows, 1)
           val r3 = List.nth (gRows, 2)
         in
           #g r1 = 1 andalso #cnt r1 = 5 andalso #mn r1 = SOME 2 andalso #mx r1 = SOME 4 andalso
           #nu r1 = 2 andalso approx (valOf (#vr r1), 4.0 / 3.0) andalso approx (valOf (#sd r1), Math.sqrt (4.0 / 3.0)) andalso
           #g r2 = 2 andalso #nu r2 = 1 andalso not (Option.isSome (#vr r2)) andalso not (Option.isSome (#sd r2)) andalso
           #g r3 = 3 andalso #nu r3 = 0 andalso not (Option.isSome (#mn r3)) andalso not (Option.isSome (#mx r3))
         end);
      check "Gate2 Bug1 empty global GroupBy returns 1 row"
        (List.length emptyGlobalRows = 1 andalso
         let val e0 = hd emptyGlobalRows
         in
           #cnt e0 = 0 andalso #nu e0 = 0 andalso
           not (Option.isSome (#sm e0)) andalso not (Option.isSome (#avg e0)) andalso
           not (Option.isSome (#mn e0)) andalso not (Option.isSome (#mx e0)) andalso
           not (Option.isSome (#vr e0)) andalso not (Option.isSome (#sd e0))
         end);
      check "Gate2 Bug2 LEFT JOIN SQLite pushdown puts right WHERE into ON"
        (leftRows = [(1, 100, SOME 10), (2, 200, NONE), (3, 300, NONE)] andalso
         String.isSubstring "LEFT JOIN" leftExplain);
      check "Gate2 Bug3 prune keeps Join _r suffix synchronized"
        (List.length pruneJoinRes = 1 andalso
         #1 (hd pruneJoinRes) = 2 andalso approx (#2 (hd pruneJoinRes), 22.0) andalso
         not (List.exists (fn s => s = "shared" orelse s = "dead_l") (!jReadL)));
      check "Gate2 Bug4 Join NULL<>NULL & Right shared-key coalescing"
        (innerNullRows = [(SOME 1, 20, 200)] andalso
         List.length rightJoinRows = 3 andalso
         List.exists (fn (id, lv, rv) => not (Option.isSome id) andalso not (Option.isSome lv) andalso rv = 99) rightJoinRows andalso
         List.exists (fn (id, lv, rv) => id = SOME 2 andalso not (Option.isSome lv) andalso rv = 300) rightJoinRows andalso
         List.length fullJoinRows = 4);
      check "Gate2 Bug5 V9Wcoj 0-var first atom"
        (List.map (fn v => (Vector.sub (v, 0), Vector.sub (v, 1))) wcojZeroNonEmpty = [(1, 2), (3, 4)] andalso
         List.null wcojZeroEmpty)
    end

  val () = (
    testCoreRAAndRecordExt ();
    testD6AndBridges ();
    testBulkIngestAndDedupScaling ();
    testAsofAndRangeLookup ();
    testOltpPersistentOps ();
    testWcojAndDatalog ();
    testIvmDbsp ();
    testPlanAnd100kSqlite ();
    testGate2Regressions ();
    print ("V9Tests: " ^ Int.toString (!total - !failures) ^ "/" ^ Int.toString (!total) ^ " passed\n");
    if !failures > 0 then OS.Process.exit OS.Process.failure else ()
  )
end
