(* Comprehensive Test Suite for V7 Pure-Library Relations over --experimental-records (M8).
   Exercises every V7Rel operation, --experimental-records syntax & polymorphism
   ({r with ...}, {r where ...}, r \ {l}, r1 ++ r2, first-class #lab, _ordHash),
   D6 policies, Darwen FDs, Tier-2 ordered/window/asofJoin, DataFrame ops,
   CSV/JSON/SQLite bridges, TableFmt/RelReplPrinter, and ParityHarness. *)

structure V7PolyHelpers =
struct
  (* Polymorphic functions over open extensible records & _ordHash *)
  fun getId r = #id r
  fun addBonusTag (r, tag) = {r with bonusTag = tag}
  fun bumpSal (r, delta) = {r where sal = #sal r + delta}
  fun dropAux r = r \ {aux}
  fun mergeRows (a, b) = a ++ b
  fun hashAndShow x =
    let val d = _ordHash
    in (#hash d x, #show d x) end
end

structure V7Tests =
struct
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
    Real.abs (a - b) <= 1.0E~9

  fun testCoreRAAndRecordExt () =
    let
      val kEmpId = V7Rel.key "id" ["id"] #id _ordHash
      val kEmpName = V7Rel.key "name" ["name"] #name _ordHash
      val empSpec = V7Rel.makeSpec {
        name = SOME "emps",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kEmpId, V7Rel.anyKey kEmpName],
        rowEqual = NONE,
        columns = [
          V7Rel.Col.int ("id", #id),
          V7Rel.Col.string ("name", #name),
          V7Rel.Col.int ("dept", #dept),
          V7Rel.Col.int ("sal", #sal)
        ],
        fds = [(["id"], ["name", "dept", "sal"]), (["name"], ["id"])]
      }
      val emps = V7Rel.fromList empSpec [
        {id = 1, name = "Ada", dept = 10, sal = 120},
        {id = 2, name = "Bob", dept = 10, sal = 90},
        {id = 3, name = "Cy",  dept = 20, sal = 150},
        {id = 4, name = "Dan", dept = 20, sal = 110}
      ]

      val kDept = V7Rel.key "dept" ["dept"] #dept _ordHash
      val deptSpec = V7Rel.makeSpec {
        name = SOME "depts",
        policy = V7Rel.EagerAvl,
        keys = [V7Rel.anyKey kDept],
        rowEqual = NONE,
        columns = [
          V7Rel.Col.int ("dept", #dept),
          V7Rel.Col.string ("dname", #dname)
        ],
        fds = []
      }
      val depts = V7Rel.fromList deptSpec [
        {dept = 10, dname = "Engineering"},
        {dept = 30, dname = "Operations"}
      ]

      (* empty & singleton *)
      val e0 = V7Rel.empty deptSpec
      val s1 = V7Rel.singleton deptSpec {dept = 99, dname = "Research"}

      (* select & selectWithFds *)
      val eng = V7Rel.selectWithFds [FdSet.ConstEq "dept"] (fn r => #dept r = 10) emps
      val high = V7Rel.select (fn r => #sal r >= 110) emps

      (* project (preserves candidate key "name" via FD name -> id) *)
      val kProjName = V7Rel.key "name" ["name"] #name _ordHash
      val projSpec = V7Rel.makeSpec {
        name = SOME "names",
        policy = V7Rel.LazyMemo,
        keys = [V7Rel.anyKey kProjName],
        rowEqual = NONE,
        columns = [V7Rel.Col.string ("name", #name), V7Rel.Col.int ("dept", #dept)],
        fds = []
      }
      val pNames = V7Rel.project {
        keep = ["name", "dept"],
        spec = SOME projSpec,
        proj = fn r => {name = #name r, dept = #dept r}
      } emps

      (* project dropping all candidate keys must raise InvalidKeySpec *)
      val noKeySpec = V7Rel.makeSpec {
        name = SOME "bad",
        policy = V7Rel.EagerHash,
        keys = [],
        rowEqual = NONE,
        columns = [V7Rel.Col.int ("dept", #dept)],
        fds = []
      }

      (* extend via {r with ...} *)
      val kExtId = V7Rel.key "id" ["id"] #id _ordHash
      val extSpec = V7Rel.makeSpec {
        name = SOME "emps_ext",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kExtId],
        rowEqual = NONE,
        columns = [
          V7Rel.Col.int ("id", #id),
          V7Rel.Col.string ("name", #name),
          V7Rel.Col.int ("dept", #dept),
          V7Rel.Col.int ("sal", #sal),
          V7Rel.Col.int ("bonus", #bonus)
        ],
        fds = []
      }
      val extended = V7Rel.extend {
        newAttr = "bonus",
        deps = ["sal"],
        spec = extSpec,
        f = fn r => {r with bonus = #sal r div 10}
      } emps

      (* update via {r where ...} *)
      val raised = V7Rel.update (fn r => V7PolyHelpers.bumpSal (r, 15)) emps

      (* rename via (r \ {dept}) with new label *)
      val kDeptId = V7Rel.key "deptId" ["deptId"] #deptId _ordHash
      val renSpec = V7Rel.makeSpec {
        name = SOME "depts_ren",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kDeptId],
        rowEqual = NONE,
        columns = [
          V7Rel.Col.int ("deptId", #deptId),
          V7Rel.Col.string ("deptName", #deptName)
        ],
        fds = []
      }
      val deptsRen = V7Rel.rename {
        mapping = [("dept", "deptId"), ("dname", "deptName")],
        spec = renSpec,
        f = fn r => {deptId = #dept r, deptName = #dname r}
      } depts

      (* equijoinOn using r1 ++ (r2 \ {deptId}) *)
      val kJoinId = V7Rel.key "id" ["id"] #id _ordHash
      val joinSpec = V7Rel.makeSpec {
        name = SOME "emp_dept",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kJoinId],
        rowEqual = NONE,
        columns = [
          V7Rel.Col.int ("id", #id),
          V7Rel.Col.string ("name", #name),
          V7Rel.Col.int ("dept", #dept),
          V7Rel.Col.int ("sal", #sal),
          V7Rel.Col.string ("deptName", #deptName)
        ],
        fds = []
      }
      val eqJoined = V7Rel.equijoinOn {
        leftKey = #dept,
        rightKey = #deptId,
        dict = _ordHash,
        eqPairs = [("dept", "deptId")],
        spec = joinSpec,
        merge = fn (l, r) => l ++ (r \ {deptId})
      } (emps, deptsRen)

      (* naturalJoin, thetaJoin, semijoin, antijoin *)
      val kNatJoinId = V7Rel.key "id" ["id"] #id _ordHash
      val natJoinSpec = V7Rel.makeSpec {
        name = SOME "nat",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kNatJoinId],
        rowEqual = NONE,
        columns = [
          V7Rel.Col.int ("id", #id),
          V7Rel.Col.string ("name", #name),
          V7Rel.Col.int ("dept", #dept),
          V7Rel.Col.int ("sal", #sal),
          V7Rel.Col.string ("dname", #dname)
        ],
        fds = []
      }
      val natJoined = V7Rel.naturalJoin {
        leftKey = #dept,
        rightKey = #dept,
        dict = _ordHash,
        commonAttrs = ["dept"],
        spec = natJoinSpec,
        merge = fn (l, r) => l ++ (r \ {dept})
      } (emps, depts)

      val thetaJoined = V7Rel.thetaJoin (fn (l, r) => #dept l = #deptId r andalso #sal l >= 100) joinSpec
                          (fn (l, r) => l ++ (r \ {deptId})) (emps, deptsRen)
      val semi = V7Rel.semijoin #dept #dept _ordHash (emps, depts)
      val anti = V7Rel.antijoin #dept #dept _ordHash (emps, depts)

      (* leftJoin, rightJoin, fullJoin *)
      val kOptId = V7Rel.key "key" ["id", "dept"] (fn r => (#id r, #dept r)) _ordHash
      val outerSpec = V7Rel.makeSpec {
        name = SOME "outer",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kOptId],
        rowEqual = NONE,
        columns = [
          V7Rel.Col.intOpt ("id", #id),
          V7Rel.Col.stringOpt ("name", #name),
          V7Rel.Col.intOpt ("dept", #dept),
          V7Rel.Col.stringOpt ("dname", #dname)
        ],
        fds = []
      }
      val lj = V7Rel.leftJoin {
        leftKey = #dept,
        rightKey = #dept,
        dict = _ordHash,
        spec = outerSpec,
        onMatch = fn (l, r) => {id = SOME (#id l), name = SOME (#name l), dept = SOME (#dept l), dname = SOME (#dname r)},
        onLeftOnly = fn l => {id = SOME (#id l), name = SOME (#name l), dept = SOME (#dept l), dname = NONE}
      } (emps, depts)
      val rj = V7Rel.rightJoin {
        leftKey = #dept,
        rightKey = #dept,
        dict = _ordHash,
        spec = outerSpec,
        onMatch = fn (l, r) => {id = SOME (#id l), name = SOME (#name l), dept = SOME (#dept r), dname = SOME (#dname r)},
        onRightOnly = fn r => {id = NONE, name = NONE, dept = SOME (#dept r), dname = SOME (#dname r)}
      } (emps, depts)
      val fj = V7Rel.fullJoin {
        leftKey = #dept,
        rightKey = #dept,
        dict = _ordHash,
        spec = outerSpec,
        onMatch = fn (l, r) => {id = SOME (#id l), name = SOME (#name l), dept = SOME (#dept l), dname = SOME (#dname r)},
        onLeftOnly = fn l => {id = SOME (#id l), name = SOME (#name l), dept = SOME (#dept l), dname = NONE},
        onRightOnly = fn r => {id = NONE, name = NONE, dept = SOME (#dept r), dname = SOME (#dname r)}
      } (emps, depts)

      (* union, difference, intersect, product *)
      val u1 = V7Rel.union (eng, high)
      val d1 = V7Rel.difference (emps, eng)
      val i1 = V7Rel.intersect (eng, high)
      val kProd = V7Rel.key "id_dept" ["id", "d"] (fn r => (#id r, #d r)) _ordHash
      val prodSpec = V7Rel.makeSpec {
        name = SOME "prod",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kProd],
        rowEqual = NONE,
        columns = [V7Rel.Col.int ("id", #id), V7Rel.Col.int ("d", #d)],
        fds = []
      }
      val pr = V7Rel.product prodSpec (fn (e, dp) => {id = #id e, d = #dept dp}) (eng, depts)

      (* divide *)
      val kSC = V7Rel.key "sc" ["student", "course"] (fn r => (#student r, #course r)) _ordHash
      val takenSpec = V7Rel.makeSpec {
        name = SOME "taken",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kSC],
        rowEqual = NONE,
        columns = [V7Rel.Col.string ("student", #student), V7Rel.Col.string ("course", #course)],
        fds = []
      }
      val kC = V7Rel.key "course" ["course"] #course _ordHash
      val reqSpec = V7Rel.makeSpec {
        name = SOME "req",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kC],
        rowEqual = NONE,
        columns = [V7Rel.Col.string ("course", #course)],
        fds = []
      }
      val kStu = V7Rel.key "student" ["student"] #student _ordHash
      val stuSpec = V7Rel.makeSpec {
        name = SOME "grads",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kStu],
        rowEqual = NONE,
        columns = [V7Rel.Col.string ("student", #student)],
        fds = []
      }
      val taken = V7Rel.fromList takenSpec [
        {student = "Ada", course = "CS1"},
        {student = "Ada", course = "CS2"},
        {student = "Bob", course = "CS1"}
      ]
      val req = V7Rel.fromList reqSpec [{course = "CS1"}, {course = "CS2"}]
      val grads = V7Rel.divide {
        groupKey = #student,
        groupDict = _ordHash,
        matchKey = #course,
        divKey = #course,
        matchDict = _ordHash,
        spec = stuSpec,
        mkRow = fn r => {student = #student r}
      } (taken, req)

      (* groupBy + all Agg builders *)
      val kGrpDept = V7Rel.key "dept" ["dept"] #dept _ordHash
      val grpSpec = V7Rel.makeSpec {
        name = SOME "dept_stats",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kGrpDept],
        rowEqual = NONE,
        columns = [
          V7Rel.Col.int ("dept", #dept),
          V7Rel.Col.int ("cnt", #cnt),
          V7Rel.Col.int ("uniqSal", #uniqSal),
          V7Rel.Col.int ("sumSal", #sumSal),
          V7Rel.Col.real ("meanSal", #meanSal),
          V7Rel.Col.int ("minSal", #minSal),
          V7Rel.Col.int ("maxSal", #maxSal)
        ],
        fds = []
      }
      val grp = V7Rel.groupBy {
        by = #dept,
        byAttrs = ["dept"],
        aggAttrs = ["cnt", "uniqSal", "sumSal", "meanSal", "minSal", "maxSal"],
        dict = _ordHash,
        spec = grpSpec,
        build = fn (d, rs) => {
          dept = d,
          cnt = V7Rel.Agg.run V7Rel.Agg.count rs,
          uniqSal = V7Rel.Agg.run (V7Rel.Agg.countDistinct #sal _ordHash) rs,
          sumSal = V7Rel.Agg.run (V7Rel.Agg.sumInt #sal) rs,
          meanSal = V7Rel.Agg.run (V7Rel.Agg.mean (Real.fromInt o #sal)) rs,
          minSal = V7Rel.Agg.run (V7Rel.Agg.minBy #sal _ordHash) rs,
          maxSal = V7Rel.Agg.run (V7Rel.Agg.maxBy #sal _ordHash) rs
        }
      } emps

      (* verify FDs empirically *)
      fun getAttr (r : {id : int, name : string, dept : int, sal : int}, a : string) : string =
        case a of
          "id" => Int.toString (#id r)
        | "name" => #name r
        | "dept" => Int.toString (#dept r)
        | "sal" => Int.toString (#sal r)
        | _ => ""
    in
      check "empty" (V7Rel.isEmpty e0 andalso V7Rel.size e0 = 0);
      check "singleton" (V7Rel.size s1 = 1);
      check "select eng" (V7Rel.size eng = 2);
      check "select high" (V7Rel.size high = 3);
      check "project size" (V7Rel.size pNames = 4);
      raises "project invalid key drops all candidate keys"
        (fn V7Rel.InvalidKeySpec _ => true | _ => false)
        (fn () => V7Rel.project {keep = ["dept"], spec = SOME noKeySpec, proj = fn r => {dept = #dept r}} emps);
      check "extend bonus" (List.exists (fn r => #id r = 1 andalso #bonus r = 12) (V7Rel.toList extended));
      check "update bumpSal" (List.exists (fn r => #id r = 2 andalso #sal r = 105) (V7Rel.toList raised));
      check "equijoinOn r1 ++ (r2 \\ {deptId})" (V7Rel.size eqJoined = 2);
      check "naturalJoin" (V7Rel.size natJoined = 2);
      check "thetaJoin" (V7Rel.size thetaJoined = 1);
      check "semijoin" (V7Rel.size semi = 2);
      check "antijoin" (V7Rel.size anti = 2);
      check "leftJoin" (V7Rel.size lj = 4 andalso List.exists (fn r => #id r = SOME 3 andalso #dname r = NONE) (V7Rel.toList lj));
      check "rightJoin" (V7Rel.size rj = 3 andalso List.exists (fn r => #id r = NONE andalso #dept r = SOME 30) (V7Rel.toList rj));
      check "fullJoin" (V7Rel.size fj = 5);
      check "union" (V7Rel.size u1 = 4);
      check "difference" (V7Rel.size d1 = 2);
      check "intersect" (V7Rel.size i1 = 1);
      check "product" (V7Rel.size pr = 4);
      check "divide" (V7Rel.size grads = 1 andalso #student (hd (V7Rel.toList grads)) = "Ada");
      check "groupBy stats"
        (V7Rel.size grp = 2 andalso
         List.exists (fn r =>
           #dept r = 10 andalso #cnt r = 2 andalso #uniqSal r = 2 andalso
           #sumSal r = 210 andalso approx (#meanSal r, 105.0) andalso
           #minSal r = 90 andalso #maxSal r = 120) (V7Rel.toList grp));
      check "verifyFds holds" (not (Option.isSome (V7Rel.verifyFds getAttr emps)));
      check "poly helpers"
        (V7PolyHelpers.getId {id = 7, x = "a"} = 7 andalso
         #bonusTag (V7PolyHelpers.addBonusTag ({a = 1}, "hi")) = "hi" andalso
         #x (V7PolyHelpers.dropAux {x = 5, aux = 9}) = 5 andalso
         #b (V7PolyHelpers.mergeRows ({a = 1}, {b = 2})) = 2 andalso
         #2 (V7PolyHelpers.hashAndShow (Eng, [1, 2])) = "(Eng, [1, 2])")
    end

  fun testD6PoliciesIndexesAndRealTotalOrder () =
    let
      val kId = V7Rel.key "id" ["id"] #id _ordHash
      val kTag = V7Rel.key "tag" ["tag"] #tag _ordHash
      val sp = V7Rel.makeSpec {
        name = SOME "items",
        policy = V7Rel.LazyMemo,
        keys = [V7Rel.anyKey kId],
        rowEqual = SOME (fn (a, b) => #id a = #id b andalso #tag a = #tag b andalso approx (#score a, #score b)),
        columns = [
          V7Rel.Col.int ("id", #id),
          V7Rel.Col.string ("tag", #tag),
          V7Rel.Col.real ("score", #score)
        ],
        fds = []
      }
      val r0 = V7Rel.fromList sp [
        {id = 1, tag = "a", score = 10.0},
        {id = 2, tag = "a", score = 20.0},
        {id = 3, tag = "b", score = 30.0}
      ]
      val idemp = V7Rel.insert {id = 1, tag = "a", score = 10.0} r0
      val up = V7Rel.upsert {id = 1, tag = "a", score = 99.0} r0
      val comb = V7Rel.insertWith (fn (oR, nR) => {oR where score = #score oR + #score nR})
                   {id = 2, tag = "a", score = 5.0} r0
      val del = V7Rel.delete (fn r => #tag r = "b") r0

      (* Primary & lazy memoized secondary lookup + rangeLookup *)
      val hit1 = V7Rel.lookup kId 2 r0
      val hitTag = V7Rel.lookup kTag "a" r0
      val rng = V7Rel.rangeLookup kId (SOME 2) (SOME 3) r0

      (* _ordHash for real uses IEEE totalOrder: ~0.0 = 0.0, 1.0 < NaN, NaN = NaN *)
      val rDict : real V7Rel.dict = _ordHash
      val nan = 0.0 / 0.0
      val () = raises "strictRealDict NaNKey"
        (fn V7Rel.NaNKey => true | _ => false)
        (fn () => #compare V7Rel.strictRealDict (nan, 1.0))

      val kStrictReal = V7Rel.key "x" ["x"] #x V7Rel.strictRealDict
      val strictRealSpec = V7Rel.makeSpec {
        name = SOME "strict_real",
        policy = V7Rel.EagerAvl,
        keys = [V7Rel.anyKey kStrictReal],
        rowEqual = NONE,
        columns = [V7Rel.Col.real ("x", #x)],
        fds = []
      }
    in
      check "D6 idempotent insert" (V7Rel.size idemp = 3);
      raises "D6 key conflict differing payload"
        (fn V7Rel.KeyConflict _ => true | _ => false)
        (fn () => V7Rel.insert {id = 1, tag = "a", score = 99.0} r0);
      check "D6 upsert" (List.exists (fn r => #id r = 1 andalso approx (#score r, 99.0)) (V7Rel.toList up));
      check "D6 insertWith" (List.exists (fn r => #id r = 2 andalso approx (#score r, 25.0)) (V7Rel.toList comb));
      check "delete" (V7Rel.size del = 2);
      check "primary lookup" (List.length hit1 = 1 andalso #id (hd hit1) = 2);
      check "secondary lazy lookup" (List.length hitTag = 2);
      check "rangeLookup" (List.map #id rng = [2, 3]);
      check "_ordHash real signed zero" (#compare rDict (~0.0, 0.0) = EQUAL andalso #hash rDict ~0.0 = #hash rDict 0.0);
      check "_ordHash real NaN totalOrder" (#compare rDict (1.0, nan) = LESS andalso #compare rDict (nan, nan) = EQUAL);
      raises "D6 NaNKey on insert into strictRealSpec"
        (fn V7Rel.NaNKey => true | _ => false)
        (fn () => V7Rel.singleton strictRealSpec {x = nan})
    end

  fun testDataFrameWindowAsofAndIO () =
    let
      val kId = V7Rel.key "id" ["id"] #id _ordHash
      val sp = V7Rel.makeSpec {
        name = SOME "metrics",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kId],
        rowEqual = NONE,
        columns = [
          V7Rel.Col.int ("id", #id),
          V7Rel.Col.string ("grp", #grp),
          V7Rel.Col.real ("val0", #val0)
        ],
        fds = []
      }
      val base = V7Rel.fromList sp [
        {id = 1, grp = "x", val0 = 10.0},
        {id = 2, grp = "x", val0 = 20.0},
        {id = 3, grp = "y", val0 = 30.0},
        {id = 4, grp = "y", val0 = 40.0}
      ]

      (* describe & sample & dropDuplicates *)
      val desc = V7Rel.describe base
      val samp = V7Rel.sample {n = 2, seed = 0w42} base
      val dedup = V7Rel.dropDuplicates #grp _ordHash V7Rel.KeepFirst base

      (* melt *)
      val kMelt = V7Rel.key "key" ["id", "col"] (fn r => (#id r, #col r)) _ordHash
      val meltSpec = V7Rel.makeSpec {
        name = SOME "melted",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kMelt],
        rowEqual = NONE,
        columns = [V7Rel.Col.int ("id", #id), V7Rel.Col.string ("col", #col), V7Rel.Col.real ("v", #v)],
        fds = []
      }
      val melted = V7Rel.melt {
        spec = meltSpec,
        cols = [("v1", #val0), ("v2", fn r => #val0 r * 2.0)],
        build = fn (r, c, v) => {id = #id r, col = c, v = v}
      } base

      (* pivot *)
      val kPiv = V7Rel.key "grp" ["grp"] #grp _ordHash
      val pivSpec = V7Rel.makeSpec {
        name = SOME "pivoted",
        policy = V7Rel.EagerHash,
        keys = [V7Rel.anyKey kPiv],
        rowEqual = NONE,
        columns = [V7Rel.Col.string ("grp", #grp), V7Rel.Col.real ("a", #a), V7Rel.Col.real ("b", #b)],
        fds = []
      }
      val pivSrcK = V7Rel.key "k" ["grp", "k"] (fn r => (#grp r, #k r)) _ordHash
      val pivSrc = V7Rel.fromList (V7Rel.makeSpec {
        name = SOME "psrc", policy = V7Rel.EagerHash, keys = [V7Rel.anyKey pivSrcK], rowEqual = NONE,
        columns = [V7Rel.Col.string ("grp", #grp), V7Rel.Col.string ("k", #k), V7Rel.Col.real ("x", #x)], fds = []
      }) [{grp = "g1", k = "a", x = 2.0}, {grp = "g1", k = "b", x = 5.0}]
      val pivoted = V7Rel.pivot {
        rowKey = #grp,
        rowDict = _ordHash,
        colSelector = #k,
        colValues = (op=, ["a", "b"]),
        agg = V7Rel.Agg.sumReal #x,
        spec = pivSpec,
        build = fn (g, [va, vb]) => {grp = g, a = va, b = vb}
                 | (g, _) => {grp = g, a = 0.0, b = 0.0}
      } pivSrc

      (* explode *)
      val kExp = V7Rel.key "key" ["id", "item"] (fn r => (#id r, #item r)) _ordHash
      val expSpec = V7Rel.makeSpec {
        name = SOME "exploded", policy = V7Rel.EagerHash, keys = [V7Rel.anyKey kExp], rowEqual = NONE,
        columns = [V7Rel.Col.int ("id", #id), V7Rel.Col.string ("item", #item)], fds = []
      }
      val exploded = V7Rel.explode {
        spec = expSpec,
        items = fn r => if #id r = 1 then ["p", "q"] else ["r"],
        build = fn (r, it) => {id = #id r, item = it}
      } (V7Rel.select (fn r => #id r <= 2) base)

      (* Tier 2 ordered, window, rolling, rank, cum*, asofJoin *)
      val ord = V7Rel.orderBy #id _ordHash base
      val ordDesc = V7Rel.orderByDesc #id _ordHash base
      val win = V7Rel.window (1, 1) (fn (b, c, a) => (#id c, List.length b, List.length a)) ord
      val roll = V7Rel.rolling 2 (fn xs => List.foldl (fn (r, s) => s + #val0 r) 0.0 xs) ord
      val rn = V7Rel.rowNumber ord
      val rnk = V7Rel.rank #grp _ordHash ord
      val drnk = V7Rel.denseRank #grp _ordHash ord
      val lg = V7Rel.lag 1 #id ord
      val ld = V7Rel.lead 1 #id ord
      val cs = V7Rel.cumsum #val0 ord

      fun mkSymTs () = V7Rel.key "sym_ts" ["sym", "ts"] (fn r => (#sym r, #ts r)) _ordHash
      val qSpec = V7Rel.makeSpec {
        name = SOME "quotes", policy = V7Rel.EagerHash, keys = [V7Rel.anyKey (mkSymTs ())], rowEqual = NONE,
        columns = [V7Rel.Col.string ("sym", #sym), V7Rel.Col.int ("ts", #ts), V7Rel.Col.int ("px", #px)], fds = []
      }
      val tSpec = V7Rel.makeSpec {
        name = SOME "trades", policy = V7Rel.EagerHash, keys = [V7Rel.anyKey (mkSymTs ())], rowEqual = NONE,
        columns = [V7Rel.Col.string ("sym", #sym), V7Rel.Col.int ("ts", #ts), V7Rel.Col.int ("qty", #qty)], fds = []
      }
      val jSpec = V7Rel.makeSpec {
        name = SOME "asof", policy = V7Rel.EagerHash, keys = [V7Rel.anyKey (mkSymTs ())], rowEqual = NONE,
        columns = [V7Rel.Col.string ("sym", #sym), V7Rel.Col.int ("ts", #ts), V7Rel.Col.int ("qty", #qty), V7Rel.Col.intOpt ("px", #px)], fds = []
      }
      val quotes = V7Rel.orderBy #ts _ordHash (V7Rel.fromList qSpec [{sym = "A", ts = 10, px = 100}, {sym = "A", ts = 20, px = 105}])
      val trades = V7Rel.orderBy #ts _ordHash (V7Rel.fromList tSpec [{sym = "A", ts = 5, qty = 1}, {sym = "A", ts = 15, qty = 2}, {sym = "A", ts = 25, qty = 3}])
      val asof = V7Rel.asofJoin {
        direction = V7Rel.Backward,
        byLeft = #sym,
        byRight = #sym,
        groupDict = _ordHash,
        timeLeft = Real.fromInt o #ts,
        timeRight = Real.fromInt o #ts,
        tolerance = NONE,
        spec = jSpec,
        merge = fn (tr, qOpt) => {sym = #sym tr, ts = #ts tr, qty = #qty tr, px = Option.map #px qOpt}
      } (trades, quotes)

      (* CSV, JSON, SQLite bridges, TableFmt & ParityHarness *)
      val csvTxt = V7Rel.toCsv Csv.defaultConfig base
      val fromCsvRel = V7Rel.fromCsv {
        config = Csv.defaultConfig,
        spec = sp,
        parseRow = fn (_, [sid, sg, sv]) =>
          {id = valOf (Int.fromString sid), grp = sg, val0 = valOf (Real.fromString sv)}
          | _ => raise Fail "bad csv row"
      } csvTxt
      val jsonTxt = V7Rel.toJsonString base
      val fromJsonRel = V7Rel.fromJsonString {
        spec = sp,
        parseRow = fn [Json.Number sid, Json.String sg, Json.Number sv] =>
          {id = valOf (Int.fromString sid), grp = sg, val0 = valOf (Real.fromString sv)}
          | _ => raise Fail "bad json row"
      } jsonTxt

      val db = Sqlite.openDb ":memory:"
      val () = V7Rel.toSqliteAuto db {table = "metrics", dropIfExists = true} base
      val cnt = SqliteBridge.newCounter ()
      val fromSqlRel = V7Rel.fromSqlite {
        db = db,
        sql = "SELECT id, grp, val0 FROM metrics ORDER BY id",
        params = [],
        spec = sp,
        parseRow = fn row =>
          {id = Int64.toInt (Sqlite.colInt64 (row, 0)),
           grp = Sqlite.colText (row, 1),
           val0 = Sqlite.colReal (row, 2)},
        counter = SOME cnt
      }
      val () = Sqlite.close db

      val fmt = V7Rel.format TableFmt.asciiConfig base
      val canonActual = V7Rel.toCanonical {workload = "V7_METRICS"} base
      val canonExpected : ParityHarness.table = {
        variant = "EXPECTED",
        workload = "V7_METRICS",
        ordered = false,
        columns = [("id", "int"), ("grp", "string"), ("val0", "real")],
        rows = [
          [ParityHarness.CInt (IntInf.fromInt 1), ParityHarness.CStr "x", ParityHarness.CReal 10.0],
          [ParityHarness.CInt (IntInf.fromInt 2), ParityHarness.CStr "x", ParityHarness.CReal 20.0],
          [ParityHarness.CInt (IntInf.fromInt 3), ParityHarness.CStr "y", ParityHarness.CReal 30.0],
          [ParityHarness.CInt (IntInf.fromInt 4), ParityHarness.CStr "y", ParityHarness.CReal 40.0]
        ]
      }
      val () = ParityHarness.assertParity ParityHarness.defaultTol [canonExpected, canonActual]
      val () = V7Rel.installPrinters ()
    in
      check "describe count" (List.length desc = 2);
      check "sample size" (V7Rel.size samp = 2);
      check "dropDuplicates" (V7Rel.size dedup = 2);
      check "melt size" (V7Rel.size melted = 8);
      check "pivot size" (V7Rel.size pivoted = 1 andalso approx (#b (hd (V7Rel.toList pivoted)), 5.0));
      check "explode size" (V7Rel.size exploded = 3);
      check "orderByDesc head" (#id (hd (V7Rel.orderedToList (V7Rel.head 1 ordDesc))) = 4);
      check "window" (win = [(1, 0, 1), (2, 1, 1), (3, 1, 1), (4, 1, 0)]);
      check "rolling" (List.length roll = 4 andalso approx (hd roll, 10.0) andalso approx (List.nth (roll, 1), 30.0));
      check "rowNumber/rank/denseRank" (rn = [1, 2, 3, 4] andalso rnk = [1, 1, 3, 3] andalso drnk = [1, 1, 2, 2]);
      check "lag/lead" (lg = [NONE, SOME 1, SOME 2, SOME 3] andalso ld = [SOME 2, SOME 3, SOME 4, NONE]);
      check "cumsum" (approx (List.nth (cs, 3), 100.0));
      check "asofJoin" (List.map (fn r => (#ts r, #px r)) (V7Rel.orderedToList asof) = [(5, NONE), (15, SOME 100), (25, SOME 105)]);
      check "Csv roundtrip" (V7Rel.size fromCsvRel = 4);
      check "Json roundtrip" (V7Rel.size fromJsonRel = 4);
      check "Sqlite roundtrip & counter" (V7Rel.size fromSqlRel = 4 andalso SqliteBridge.fetchedRows cnt = 4);
      check "TableFmt non-empty" (String.size fmt > 20)
    end

  val () = (
    testCoreRAAndRecordExt ();
    testD6PoliciesIndexesAndRealTotalOrder ();
    testDataFrameWindowAsofAndIO ();
    print ("V7Tests: " ^ Int.toString (!total - !failures) ^ "/" ^ Int.toString (!total) ^ " passed\n");
    if !failures > 0 then OS.Process.exit OS.Process.failure else ()
  )
end
