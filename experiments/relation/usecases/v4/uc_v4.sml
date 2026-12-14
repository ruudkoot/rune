(* UC1..UC8, UC10, UC12a, UC12b workload implementations for V4
   (Functorized Static-Schema + Semiring K-Relations & DBSP Z-sets). *)
structure UcV4 =
struct
  val variantTag = "V4"

  (* ---- Shared OrdHash & cell helpers ---- *)

  fun cInt (n : int) : ParityHarness.cell = ParityHarness.CInt (IntInf.fromInt n)
  fun cReal (x : real) : ParityHarness.cell = ParityHarness.CReal x
  fun cStr (s : string) : ParityHarness.cell = ParityHarness.CStr s
  fun cBool (b : bool) : ParityHarness.cell = ParityHarness.CBool b
  fun cDate (d : CivilDate.t) : ParityHarness.cell = ParityHarness.CDate (CivilDate.toRataDie d)

  fun optRealToCell (NONE) : ParityHarness.cell = ParityHarness.CNull
    | optRealToCell (SOME x) = ParityHarness.CReal x

  val int2Ord : (int * int) OrdHash.t = OrdHash.pair (OrdHash.int, OrdHash.int)
  val int3Ord : (int * int * int) OrdHash.t = OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.int)
  val int4Ord : (int * int * int * int) OrdHash.t =
    OrdHash.contramap
      (fn (a, b, c, d) => ((a, b), (c, d)),
       fn (a, b, c, d) =>
         "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ","
         ^ Int.toString c ^ "," ^ Int.toString d ^ ")")
      (OrdHash.pair (OrdHash.pair (OrdHash.int, OrdHash.int), OrdHash.pair (OrdHash.int, OrdHash.int)))
  val str2Ord : (string * string) OrdHash.t = OrdHash.pair (OrdHash.string, OrdHash.string)
  val strIntOrd : (string * int) OrdHash.t = OrdHash.pair (OrdHash.string, OrdHash.int)
  val strRealOrd : (string * real) OrdHash.t = OrdHash.pair (OrdHash.string, OrdHash.realTotal)
  val strDateOrd : (string * CivilDate.t) OrdHash.t = OrdHash.pair (OrdHash.string, OrdHash.civilDate)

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

  fun mkTable (workload : string) (rows : ParityHarness.cell list list) : ParityHarness.table =
    UcContract.makeTable {
      variant = variantTag,
      workload = workload,
      rows = rows
    }

  (* ================================================================ *)
  (* UC1: Classic Relational Algebra & Division (HR / Projects)       *)
  (* ================================================================ *)

  val uc1DeptOrd : UcData.uc1_dept OrdHash.t =
    OrdHash.contramap
      (fn r => (#deptId r, (#deptName r, #budget r)),
       fn r => #deptName r ^ "(" ^ Int.toString (#deptId r) ^ ")")
      (OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.string, OrdHash.realTotal)))

  val uc1EmpOrd : UcData.uc1_emp OrdHash.t =
    OrdHash.contramap
      (fn r => (#empId r, #empName r, (#deptId r, (#salary r, #active r))),
       fn r => #empName r ^ "(" ^ Int.toString (#empId r) ^ ")")
      (OrdHash.triple (OrdHash.int, OrdHash.string,
        OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.realTotal, OrdHash.bool))))

  val uc1AssignOrd : UcData.uc1_assign OrdHash.t =
    OrdHash.contramap
      (fn r => (#empId r, #projId r, #hours r),
       fn r => "(" ^ Int.toString (#empId r) ^ "," ^ Int.toString (#projId r) ^ ")")
      int3Ord

  val uc1SkillOrd : UcData.uc1_skill OrdHash.t =
    OrdHash.contramap
      (fn r => (#empId r, #tag r),
       fn r => "(" ^ Int.toString (#empId r) ^ "," ^ #tag r ^ ")")
      (OrdHash.pair (OrdHash.int, OrdHash.string))

  structure Uc1DeptSchema : SCHEMA =
  struct
    type row = UcData.uc1_dept
    type key_spec = row SchemaKey.key_spec
    val tableName = "uc1_depts"
    val rowOrd = uc1DeptOrd
    val columns = [("deptId", "int"), ("deptName", "string"), ("budget", "real")]
    val keys = [SchemaKey.make {name = "deptId", get = #deptId, ord = OrdHash.int}]
    fun toCells r = [cInt (#deptId r), cStr (#deptName r), cReal (#budget r)]
    fun fromCells _ = NONE
  end
  structure Uc1DeptTable = SchemaTableFn (structure Schema = Uc1DeptSchema)

  structure Uc1EmpSchema : SCHEMA =
  struct
    type row = UcData.uc1_emp
    type key_spec = row SchemaKey.key_spec
    val tableName = "uc1_emps"
    val rowOrd = uc1EmpOrd
    val columns = [("empId", "int"), ("empName", "string"), ("deptId", "int"),
                   ("salary", "real"), ("active", "bool")]
    val keys = [SchemaKey.make {name = "empId", get = #empId, ord = OrdHash.int}]
    fun toCells r = [cInt (#empId r), cStr (#empName r), cInt (#deptId r),
                     cReal (#salary r), cBool (#active r)]
    fun fromCells _ = NONE
  end
  structure Uc1EmpTable = SchemaTableFn (structure Schema = Uc1EmpSchema)

  structure Uc1AssignSchema : SCHEMA =
  struct
    type row = UcData.uc1_assign
    type key_spec = row SchemaKey.key_spec
    val tableName = "uc1_assigns"
    val rowOrd = uc1AssignOrd
    val columns = [("empId", "int"), ("projId", "int"), ("hours", "int")]
    val keys = [SchemaKey.make {name = "emp_proj", get = fn r => (#empId r, #projId r), ord = int2Ord}]
    fun toCells r = [cInt (#empId r), cInt (#projId r), cInt (#hours r)]
    fun fromCells _ = NONE
  end
  structure Uc1AssignTable = SchemaTableFn (structure Schema = Uc1AssignSchema)

  structure Uc1SkillSchema : SCHEMA =
  struct
    type row = UcData.uc1_skill
    type key_spec = row SchemaKey.key_spec
    val tableName = "uc1_skills"
    val rowOrd = uc1SkillOrd
    val columns = [("empId", "int"), ("tag", "string")]
    val keys = [SchemaKey.make {name = "emp_tag", get = fn r => (#empId r, #tag r),
                                ord = OrdHash.pair (OrdHash.int, OrdHash.string)}]
    fun toCells r = [cInt (#empId r), cStr (#tag r)]
    fun fromCells _ = NONE
  end
  structure Uc1SkillTable = SchemaTableFn (structure Schema = Uc1SkillSchema)

  fun runUc1 () : ParityHarness.table list =
    let
      val depts = Uc1DeptTable.fromList UcData.uc1Depts
      val emps = Uc1EmpTable.fromList UcData.uc1Emps
      val assigns = Uc1AssignTable.fromList UcData.uc1Assignments
      val engProjs = BoolRel.fromList OrdHash.int (List.map #projId UcData.uc1EngProjects)
      val teamA = Uc1SkillTable.fromList UcData.uc1SkillTeamA
      val teamB = Uc1SkillTable.fromList UcData.uc1SkillTeamB

      val raOutOrd =
        OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.string, OrdHash.pair (OrdHash.string, OrdHash.realTotal)))
      val activeEmps = Uc1EmpTable.select #active emps
      val raRel =
        Uc1EmpTable.naturalJoin {
          leftKey = #deptId,
          rightKey = #deptId,
          keyOrd = OrdHash.int,
          combine = fn (e, d) =>
            (#empId e, (#empName e, (#deptName d, #salary e + 0.01 * #budget d))),
          outOrd = raOutOrd
        } (activeEmps, Uc1DeptTable.toBoolRel depts)
      val tRa =
        mkTable UcContract.uc01Ra
          (List.map (fn (eid, (enm, (dnm, tc))) => [cInt eid, cStr enm, cStr dnm, cReal tc])
            (BoolRel.support raRel))

      val idNameOrd = OrdHash.pair (OrdHash.int, OrdHash.string)
      val semiRel =
        Uc1EmpTable.project idNameOrd (fn e => (#empId e, #empName e))
          (Uc1EmpTable.semijoin {
             leftKey = #empId,
             rightKey = #empId,
             keyOrd = OrdHash.int
           } (emps, Uc1AssignTable.toBoolRel assigns))
      val tSemi =
        mkTable UcContract.uc01Semijoin
          (List.map (fn (eid, nm) => [cInt eid, cStr nm]) (BoolRel.support semiRel))

      val antiRel =
        Uc1EmpTable.project idNameOrd (fn e => (#empId e, #empName e))
          (Uc1EmpTable.antijoin {
             leftKey = #empId,
             rightKey = #empId,
             keyOrd = OrdHash.int
           } (emps, Uc1AssignTable.toBoolRel assigns))
      val tAnti =
        mkTable UcContract.uc01Antijoin
          (List.map (fn (eid, nm) => [cInt eid, cStr nm]) (BoolRel.support antiRel))

      val symDiff =
        Uc1SkillTable.difference
          (Uc1SkillTable.union (teamA, teamB),
           Uc1SkillTable.intersect (teamA, teamB))
      val tSetOps =
        mkTable UcContract.uc01SetOps
          (List.map (fn r => [cInt (#empId r), cStr (#tag r)]) (Uc1SkillTable.toList symDiff))

      val assignProjRel = Uc1AssignTable.project int2Ord (fn a => (#empId a, #projId a)) assigns
      val divIds =
        BoolRel.divide {
          projA = #1,
          projB = #2,
          keyAOrd = OrdHash.int,
          keyBOrd = OrdHash.int
        } (assignProjRel, engProjs)
      val divEmps =
        Uc1EmpTable.equijoin {
          leftKey = #empId,
          rightKey = fn id => id,
          keyOrd = OrdHash.int,
          combine = fn (e, _) => (#empId e, #empName e),
          outOrd = idNameOrd
        } (emps, divIds)
      val tDiv =
        mkTable UcContract.uc01Divide
          (List.map (fn (eid, nm) => [cInt eid, cStr nm]) (BoolRel.support divEmps))
    in
      [tRa, tSemi, tAnti, tSetOps, tDiv]
    end

  (* ================================================================ *)
  (* UC2: TPC-H Analytical Subset (Q1, Q3, Q5, Q9, Q21)               *)
  (* ================================================================ *)

  val tpchRegionOrd : UcData.tpch_region OrdHash.t =
    OrdHash.contramap
      (fn r => (#r_regionkey r, #r_name r),
       fn r => Int.toString (#r_regionkey r))
      (OrdHash.pair (OrdHash.int, OrdHash.string))

  val tpchNationOrd : UcData.tpch_nation OrdHash.t =
    OrdHash.contramap
      (fn r => (#n_nationkey r, #n_name r, #n_regionkey r),
       fn r => Int.toString (#n_nationkey r))
      (OrdHash.triple (OrdHash.int, OrdHash.string, OrdHash.int))

  val tpchSupplierOrd : UcData.tpch_supplier OrdHash.t =
    OrdHash.contramap
      (fn r => (#s_suppkey r, #s_name r, #s_nationkey r),
       fn r => Int.toString (#s_suppkey r))
      (OrdHash.triple (OrdHash.int, OrdHash.string, OrdHash.int))

  val tpchCustomerOrd : UcData.tpch_customer OrdHash.t =
    OrdHash.contramap
      (fn r => (#c_custkey r, #c_nationkey r, #c_mktsegment r),
       fn r => Int.toString (#c_custkey r))
      (OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.string))

  val tpchPartOrd : UcData.tpch_part OrdHash.t =
    OrdHash.contramap
      (fn r => (#p_partkey r, #p_name r),
       fn r => Int.toString (#p_partkey r))
      (OrdHash.pair (OrdHash.int, OrdHash.string))

  val tpchPartSuppOrd : UcData.tpch_partsupp OrdHash.t =
    OrdHash.contramap
      (fn r => (#ps_partkey r, #ps_suppkey r, #ps_supplycost r),
       fn r => Int.toString (#ps_partkey r) ^ ":" ^ Int.toString (#ps_suppkey r))
      (OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.realTotal))

  val tpchOrderOrd : UcData.tpch_order OrdHash.t =
    OrdHash.contramap
      (fn r => (#o_orderkey r, #o_custkey r, (#o_orderstatus r, (#o_orderdate r, #o_shippriority r))),
       fn r => Int.toString (#o_orderkey r))
      (OrdHash.triple (OrdHash.int, OrdHash.int,
        OrdHash.pair (OrdHash.string, OrdHash.pair (OrdHash.civilDate, OrdHash.int))))

  val tpchLineitemOrd : UcData.tpch_lineitem OrdHash.t =
    OrdHash.contramap
      (fn r => (#l_orderkey r, #l_linenumber r),
       fn r => Int.toString (#l_orderkey r) ^ "#" ^ Int.toString (#l_linenumber r))
      int2Ord

  fun runUc2 () : ParityHarness.table list =
    let
      val d = UcData.tpchDefault
      val p = UcData.tpchParams
      val regions = BoolRel.fromList tpchRegionOrd (#regions d)
      val nations = BoolRel.fromList tpchNationOrd (#nations d)
      val suppliers = BoolRel.fromList tpchSupplierOrd (#suppliers d)
      val customers = BoolRel.fromList tpchCustomerOrd (#customers d)
      val parts = BoolRel.fromList tpchPartOrd (#parts d)
      val partsupps = BoolRel.fromList tpchPartSuppOrd (#partsupps d)
      val orders = BoolRel.fromList tpchOrderOrd (#orders d)
      val lineitems = BoolRel.fromList tpchLineitemOrd (#lineitems d)

      (* Q1 *)
      val q1Filtered =
        BoolRel.select (fn l =>
          CivilDate.compare (#l_shipdate l, #q1MaxShipDate p) <> GREATER) lineitems
      val q1OutOrd =
        OrdHash.contramap
          (fn r => (#flag r, #status r),
           fn r => #flag r ^ ":" ^ #status r)
          str2Ord
      val q1Grouped =
        BoolRel.groupBy {
          key = fn l => (#l_returnflag l, #l_linestatus l),
          keyOrd = str2Ord,
          agg = fn ((rf, ls), items) =>
            let
              val discPrice = fn (l : UcData.tpch_lineitem) =>
                #l_extendedprice l * (1.0 - #l_discount l)
              val charge = fn (l : UcData.tpch_lineitem) =>
                #l_extendedprice l * (1.0 - #l_discount l) * (1.0 + #l_tax l)
            in
              {
                flag = rf,
                status = ls,
                sumQty = V4Agg.sumReal #l_quantity items,
                sumBase = V4Agg.sumReal #l_extendedprice items,
                sumDisc = V4Agg.sumReal discPrice items,
                sumCharge = V4Agg.sumReal charge items,
                avgQty = V4Agg.mean #l_quantity items,
                avgPrice = V4Agg.mean #l_extendedprice items,
                avgDisc = V4Agg.mean #l_discount items,
                cnt = V4Agg.count items
              }
            end,
          outOrd = q1OutOrd
        } q1Filtered
      val q1Sorted =
        V4Window.orderBy (fn (a, b) =>
          OrdHash.chain [
            fn (x, y) => String.compare (#flag x, #flag y),
            fn (x, y) => String.compare (#status x, #status y)
          ] (a, b)) (BoolRel.support q1Grouped)
      val tQ1 =
        mkTable UcContract.uc02Q1
          (List.map (fn r => [
            cStr (#flag r), cStr (#status r),
            cReal (#sumQty r), cReal (#sumBase r),
            cReal (#sumDisc r), cReal (#sumCharge r),
            cReal (#avgQty r), cReal (#avgPrice r),
            cReal (#avgDisc r), cInt (#cnt r)
          ]) q1Sorted)

      (* Q3 *)
      val q3Cust = BoolRel.select (fn c => #c_mktsegment c = #q3Segment p) customers
      val q3Ord =
        BoolRel.select (fn o1 =>
          CivilDate.compare (#o_orderdate o1, #q3Date p) = LESS) orders
      val q3Line =
        BoolRel.select (fn l =>
          CivilDate.compare (#l_shipdate l, #q3Date p) = GREATER) lineitems
      val q3CoOrd =
        OrdHash.contramap (fn r => #o_orderkey r, Int.toString o #o_orderkey) OrdHash.int
      val q3Co =
        BoolRel.equijoin {
          leftKey = #c_custkey,
          rightKey = #o_custkey,
          keyOrd = OrdHash.int,
          combine = fn (_, o1) => o1,
          outOrd = q3CoOrd
        } (q3Cust, q3Ord)
      val q3JoinOrd =
        OrdHash.contramap
          (fn r => (#orderkey r, #linenum r),
           fn r => Int.toString (#orderkey r) ^ "#" ^ Int.toString (#linenum r))
          int2Ord
      val q3Joined =
        BoolRel.equijoin {
          leftKey = #o_orderkey,
          rightKey = #l_orderkey,
          keyOrd = OrdHash.int,
          combine = fn (o1, l) => {
            orderkey = #l_orderkey l,
            linenum = #l_linenumber l,
            orderdate = #o_orderdate o1,
            prio = #o_shippriority o1,
            rev = #l_extendedprice l * (1.0 - #l_discount l)
          },
          outOrd = q3JoinOrd
        } (q3Co, q3Line)
      val q3KeyOrd = OrdHash.triple (OrdHash.int, OrdHash.civilDate, OrdHash.int)
      val q3OutOrd =
        OrdHash.contramap
          (fn r => (#orderkey r, #orderdate r, #prio r),
           fn r => Int.toString (#orderkey r))
          q3KeyOrd
      val q3Grouped =
        BoolRel.groupBy {
          key = fn r => (#orderkey r, #orderdate r, #prio r),
          keyOrd = q3KeyOrd,
          agg = fn ((ok, od, pr), items) => {
            orderkey = ok,
            revenue = V4Agg.sumReal #rev items,
            orderdate = od,
            prio = pr
          },
          outOrd = q3OutOrd
        } q3Joined
      val q3Sorted =
        V4Window.head 10
          (V4Window.orderBy (fn (a, b) =>
            OrdHash.chain [
              fn (x, y) => #compare OrdHash.realTotal (#revenue y, #revenue x),
              fn (x, y) => CivilDate.compare (#orderdate x, #orderdate y),
              fn (x, y) => Int.compare (#orderkey x, #orderkey y)
            ] (a, b)) (BoolRel.support q3Grouped))
      val tQ3 =
        mkTable UcContract.uc02Q3
          (List.map (fn r => [
            cInt (#orderkey r), cReal (#revenue r), cDate (#orderdate r), cInt (#prio r)
          ]) q3Sorted)

      (* Q5 *)
      val q5Reg = BoolRel.select (fn r => #r_name r = #q5Region p) regions
      val q5Ord =
        BoolRel.select (fn o1 =>
          CivilDate.compare (#o_orderdate o1, #q5StartDate p) <> LESS andalso
          CivilDate.compare (#o_orderdate o1, #q5EndDate p) = LESS) orders
      val q5Nat =
        BoolRel.equijoin {
          leftKey = #r_regionkey,
          rightKey = #n_regionkey,
          keyOrd = OrdHash.int,
          combine = fn (_, n) => n,
          outOrd = tpchNationOrd
        } (q5Reg, nations)
      val q5NatCustOrd =
        OrdHash.contramap (fn (c, _) => #c_custkey c, Int.toString o #c_custkey o #1) OrdHash.int
      val q5NatCust =
        BoolRel.equijoin {
          leftKey = #n_nationkey,
          rightKey = #c_nationkey,
          keyOrd = OrdHash.int,
          combine = fn (n, c) => (c, n),
          outOrd = q5NatCustOrd
        } (q5Nat, customers)
      val q5NatOrdOrd =
        OrdHash.contramap (fn (o1, _) => #o_orderkey o1, Int.toString o #o_orderkey o #1) OrdHash.int
      val q5NatOrd =
        BoolRel.equijoin {
          leftKey = fn (c, _) => #c_custkey c,
          rightKey = #o_custkey,
          keyOrd = OrdHash.int,
          combine = fn ((_, n), o1) => (o1, n),
          outOrd = q5NatOrdOrd
        } (q5NatCust, q5Ord)
      val q5LineOrd =
        OrdHash.contramap
          (fn (l, _) => (#l_orderkey l, #l_linenumber l),
           fn (l, _) => Int.toString (#l_orderkey l) ^ "#" ^ Int.toString (#l_linenumber l))
          int2Ord
      val q5Line =
        BoolRel.equijoin {
          leftKey = fn (o1, _) => #o_orderkey o1,
          rightKey = #l_orderkey,
          keyOrd = OrdHash.int,
          combine = fn ((_, n), l) => (l, n),
          outOrd = q5LineOrd
        } (q5NatOrd, lineitems)
      val q5FullOrd =
        OrdHash.contramap
          (fn r => (#orderkey r, #linenum r),
           fn r => Int.toString (#orderkey r) ^ "#" ^ Int.toString (#linenum r))
          int2Ord
      val q5Full =
        BoolRel.equijoin {
          leftKey = fn (l, n) => (#l_suppkey l, #n_nationkey n),
          rightKey = fn s => (#s_suppkey s, #s_nationkey s),
          keyOrd = int2Ord,
          combine = fn ((l, n), _) => {
            orderkey = #l_orderkey l,
            linenum = #l_linenumber l,
            nation = #n_name n,
            rev = #l_extendedprice l * (1.0 - #l_discount l)
          },
          outOrd = q5FullOrd
        } (q5Line, suppliers)
      val q5Grouped =
        BoolRel.groupBy {
          key = #nation,
          keyOrd = OrdHash.string,
          agg = fn (natName, items) => (natName, V4Agg.sumReal #rev items),
          outOrd = strRealOrd
        } q5Full
      val q5Sorted =
        V4Window.orderBy (fn ((n1, r1), (n2, r2)) =>
          case #compare OrdHash.realTotal (r2, r1) of
            EQUAL => String.compare (n1, n2)
          | ord => ord) (BoolRel.support q5Grouped)
      val tQ5 =
        mkTable UcContract.uc02Q5
          (List.map (fn (n, rev) => [cStr n, cReal rev]) q5Sorted)

      (* Q9 *)
      val q9Part =
        BoolRel.select (fn pt => containsSubstr (#q9PartSubstr p, #p_name pt)) parts
      val q9PartPsOrd =
        OrdHash.contramap
          (fn ps => (#ps_partkey ps, #ps_suppkey ps),
           fn ps => Int.toString (#ps_partkey ps) ^ ":" ^ Int.toString (#ps_suppkey ps))
          int2Ord
      val q9PartPs =
        BoolRel.equijoin {
          leftKey = #p_partkey,
          rightKey = #ps_partkey,
          keyOrd = OrdHash.int,
          combine = fn (_, ps) => ps,
          outOrd = q9PartPsOrd
        } (q9Part, partsupps)
      val q9SupNatOrd =
        OrdHash.contramap (fn (s, _) => #s_suppkey s, Int.toString o #s_suppkey o #1) OrdHash.int
      val q9SupNat =
        BoolRel.equijoin {
          leftKey = #s_nationkey,
          rightKey = #n_nationkey,
          keyOrd = OrdHash.int,
          combine = fn (s, n) => (s, #n_name n),
          outOrd = q9SupNatOrd
        } (suppliers, nations)
      val q9PsSupOrd =
        OrdHash.contramap
          (fn (ps, _) => (#ps_partkey ps, #ps_suppkey ps),
           fn (ps, _) => Int.toString (#ps_partkey ps) ^ ":" ^ Int.toString (#ps_suppkey ps))
          int2Ord
      val q9PsSup =
        BoolRel.equijoin {
          leftKey = #ps_suppkey,
          rightKey = fn (s, _) => #s_suppkey s,
          keyOrd = OrdHash.int,
          combine = fn (ps, (_, nName)) => (ps, nName),
          outOrd = q9PsSupOrd
        } (q9PartPs, q9SupNat)
      val q9LineOrd =
        OrdHash.contramap
          (fn (l, _, _) => (#l_orderkey l, #l_linenumber l),
           fn (l, _, _) => Int.toString (#l_orderkey l) ^ "#" ^ Int.toString (#l_linenumber l))
          int2Ord
      val q9WithLine =
        BoolRel.equijoin {
          leftKey = fn (ps, _) => (#ps_partkey ps, #ps_suppkey ps),
          rightKey = fn l => (#l_partkey l, #l_suppkey l),
          keyOrd = int2Ord,
          combine = fn ((ps, nName), l) => (l, ps, nName),
          outOrd = q9LineOrd
        } (q9PsSup, lineitems)
      val q9RowOrd =
        OrdHash.contramap
          (fn r => (#orderkey r, #linenum r),
           fn r => Int.toString (#orderkey r) ^ "#" ^ Int.toString (#linenum r))
          int2Ord
      val q9WithOrder =
        BoolRel.equijoin {
          leftKey = fn (l, _, _) => #l_orderkey l,
          rightKey = #o_orderkey,
          keyOrd = OrdHash.int,
          combine = fn ((l, ps, nName), o1) => {
            orderkey = #l_orderkey l,
            linenum = #l_linenumber l,
            nation = nName,
            oYear = #year (CivilDate.toYmd (#o_orderdate o1)),
            amount = #l_extendedprice l * (1.0 - #l_discount l) - #ps_supplycost ps * #l_quantity l
          },
          outOrd = q9RowOrd
        } (q9WithLine, orders)
      val q9OutOrd =
        OrdHash.contramap (fn (nat, yr, _) => (nat, yr), fn (nat, yr, _) => nat ^ ":" ^ Int.toString yr) strIntOrd
      val q9Grouped =
        BoolRel.groupBy {
          key = fn r => (#nation r, #oYear r),
          keyOrd = strIntOrd,
          agg = fn ((nat, yr), items) => (nat, yr, V4Agg.sumReal #amount items),
          outOrd = q9OutOrd
        } q9WithOrder
      val q9Sorted =
        V4Window.orderBy (fn ((n1, y1, _), (n2, y2, _)) =>
          case String.compare (n1, n2) of
            EQUAL => Int.compare (y2, y1)
          | ord => ord) (BoolRel.support q9Grouped)
      val tQ9 =
        mkTable UcContract.uc02Q9
          (List.map (fn (nat, yr, prof) => [cStr nat, cInt yr, cReal prof]) q9Sorted)

      (* Q21 *)
      val q21Nat = BoolRel.select (fn n => #n_name n = #q21Nation p) nations
      val q21Sup =
        BoolRel.equijoin {
          leftKey = #n_nationkey,
          rightKey = #s_nationkey,
          keyOrd = OrdHash.int,
          combine = fn (_, s) => s,
          outOrd = tpchSupplierOrd
        } (q21Nat, suppliers)
      val q21OrdF = BoolRel.select (fn o1 => #o_orderstatus o1 = "F") orders
      val q21LateLines =
        BoolRel.select (fn l =>
          CivilDate.compare (#l_receiptdate l, #l_commitdate l) = GREATER) lineitems
      val q21CandOrd =
        OrdHash.contramap
          (fn r => (#orderkey r, #linenum r),
           fn r => Int.toString (#orderkey r) ^ "#" ^ Int.toString (#linenum r))
          int2Ord
      val q21SupLine =
        BoolRel.equijoin {
          leftKey = #s_suppkey,
          rightKey = #l_suppkey,
          keyOrd = OrdHash.int,
          combine = fn (s, l) => {
            orderkey = #l_orderkey l,
            linenum = #l_linenumber l,
            suppkey = #s_suppkey s,
            sName = #s_name s
          },
          outOrd = q21CandOrd
        } (q21Sup, q21LateLines)
      val q21Cands =
        BoolRel.semijoin {
          leftKey = #orderkey,
          rightKey = #o_orderkey,
          keyOrd = OrdHash.int
        } (q21SupLine, q21OrdF)
      val q21PairOrd =
        OrdHash.contramap
          (fn (c, l2) => (#orderkey c, #linenum c, #l_linenumber l2),
           fn (c, l2) => Int.toString (#orderkey c) ^ "#" ^ Int.toString (#linenum c)
                         ^ "/" ^ Int.toString (#l_linenumber l2))
          int3Ord
      val q21L2Pairs =
        BoolRel.select (fn (c, l2) => #l_suppkey l2 <> #suppkey c)
          (BoolRel.equijoin {
             leftKey = #orderkey,
             rightKey = #l_orderkey,
             keyOrd = OrdHash.int,
             combine = fn (c, l2) => (c, l2),
             outOrd = q21PairOrd
           } (q21Cands, lineitems))
      val q21WithL2 =
        BoolRel.semijoin {
          leftKey = fn c => (#orderkey c, #linenum c),
          rightKey = fn (c, _) => (#orderkey c, #linenum c),
          keyOrd = int2Ord
        } (q21Cands, q21L2Pairs)
      val q21L3Pairs =
        BoolRel.select (fn (c, l3) => #l_suppkey l3 <> #suppkey c)
          (BoolRel.equijoin {
             leftKey = #orderkey,
             rightKey = #l_orderkey,
             keyOrd = OrdHash.int,
             combine = fn (c, l3) => (c, l3),
             outOrd = q21PairOrd
           } (q21WithL2, q21LateLines))
      val q21Final =
        BoolRel.antijoin {
          leftKey = fn c => (#orderkey c, #linenum c),
          rightKey = fn (c, _) => (#orderkey c, #linenum c),
          keyOrd = int2Ord
        } (q21WithL2, q21L3Pairs)
      val q21Grouped =
        BoolRel.groupBy {
          key = #sName,
          keyOrd = OrdHash.string,
          agg = fn (sn, items) => (sn, V4Agg.count items),
          outOrd = strIntOrd
        } q21Final
      val q21Sorted =
        V4Window.head 100
          (V4Window.orderBy (fn ((s1, n1), (s2, n2)) =>
            case Int.compare (n2, n1) of
              EQUAL => String.compare (s1, s2)
            | ord => ord) (BoolRel.support q21Grouped))
      val tQ21 =
        mkTable UcContract.uc02Q21
          (List.map (fn (sn, nw) => [cStr sn, cInt nw]) q21Sorted)
    in
      [tQ1, tQ3, tQ5, tQ9, tQ21]
    end

  (* ================================================================ *)
  (* UC3: OLTP Keyed Lookups, Range Scans & Persistent Snapshots      *)
  (* ================================================================ *)

  val uc3AccOrd : UcData.oltp_account OrdHash.t =
    OrdHash.contramap
      (fn r => (#accountId r, (#branch r, (#tier r, (#balance r, #status r)))),
       fn r => "acct#" ^ Int.toString (#accountId r))
      (OrdHash.pair (OrdHash.int,
        OrdHash.pair (OrdHash.string,
          OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.realTotal, OrdHash.string)))))

  structure Uc3AccSchema : SCHEMA =
  struct
    type row = UcData.oltp_account
    type key_spec = row SchemaKey.key_spec
    val tableName = UcContract.uc03Oltp
    val rowOrd = uc3AccOrd
    val columns = [("accountId", "int"), ("branch", "string"), ("tier", "int"),
                   ("balance", "real"), ("status", "string")]
    val keys = [SchemaKey.make {name = "accountId", get = #accountId, ord = OrdHash.int}]
    fun toCells r = [cInt (#accountId r), cStr (#branch r), cInt (#tier r),
                     cReal (#balance r), cStr (#status r)]
    fun fromCells _ = NONE
  end
  structure Uc3AccTable = SchemaTableFn (structure Schema = Uc3AccSchema)

  fun runUc3 () : ParityHarness.table list =
    let
      val r0 = Uc3AccTable.fromList UcData.uc3InitialAccounts
      fun applyOp (op1, tbl) =
        case op1 of
          UcData.OInsert acc => Uc3AccTable.insert (acc, tbl)
        | UcData.OUpsert acc => Uc3AccTable.upsert (acc, tbl)
        | UcData.ODelete acctId =>
            case Uc3AccTable.lookupKey "accountId"
                   (fn r => Int.compare (#accountId r, acctId)) tbl of
              SOME existing => Uc3AccTable.delete (existing, tbl)
            | NONE => tbl
      val r1 = List.foldl applyOp r0 UcData.uc3Batch

      val lo = #lo UcData.uc3RangeBounds
      val hi = #hi UcData.uc3RangeBounds
      val rangeRows =
        Uc3AccTable.rangeLookup "accountId"
          (fn r => Int.compare (#accountId r, lo),
           fn r => Int.compare (#accountId r, hi)) r1
      val nycRows =
        List.filter (fn r => #branch r = UcData.uc3SecondaryBranch) rangeRows
      val tOltp =
        Uc3AccTable.orderedToCanonical UcContract.uc03Oltp (Uc3AccTable.orderedFromList nycRows)

      fun sumBal tbl =
        List.foldl (fn (r, acc) => acc + #balance r) 0.0 (Uc3AccTable.toList tbl)

      val foundProbes =
        List.foldl (fn (k, acc) =>
          case Uc3AccTable.lookupKey "accountId" (fn r => Int.compare (#accountId r, k)) r0 of
            SOME _ => acc + 1
          | NONE => acc) 0 UcData.uc3ProbeKeys

      val conflictRaised =
        (ignore (Uc3AccTable.insert (UcData.uc3ConflictRow, r0)); false)
        handle Uc3AccTable.KeyConflict _ => true

      val idempOk =
        let
          val rIdem = Uc3AccTable.insert (UcData.uc3IdempotentRow, r0)
        in
          Uc3AccTable.size rIdem = Uc3AccTable.size r0
        end

      val tSnap =
        mkTable UcContract.uc03Snapshot [
          [cStr "before_batch_count", cInt (Uc3AccTable.size r0), cReal (sumBal r0)],
          [cStr "after_batch_count", cInt (Uc3AccTable.size r1), cReal (sumBal r1)],
          [cStr "probe_found_count", cInt foundProbes, cReal 0.0],
          [cStr "conflict_caught", cInt (if conflictRaised andalso idempOk then 1 else 0), cReal 0.0]
        ]
    in
      [tOltp, tSnap]
    end

  (* ================================================================ *)
  (* UC4: Pandas Messy ETL, Reshaping & Missing Data                  *)
  (* ================================================================ *)

  type uc4_raw_row = {
    id : int,
    region : string,
    product : string,
    amount : real option,
    note : string option
  }

  val uc4RawOrd : uc4_raw_row OrdHash.t =
    OrdHash.contramap
      (fn r => (#id r, (#region r, #product r), (#amount r, #note r)),
       fn r => Int.toString (#id r))
      (OrdHash.triple (OrdHash.int, str2Ord,
        OrdHash.pair (OrdHash.option OrdHash.realTotal, OrdHash.option OrdHash.string)))

  structure Uc4RawSchema : SCHEMA =
  struct
    type row = uc4_raw_row
    type key_spec = row SchemaKey.key_spec
    val tableName = "uc4_raw"
    val rowOrd = uc4RawOrd
    val columns = [("id", "int"), ("region", "string"), ("product", "string"),
                   ("amount", "real"), ("note", "string")]
    val keys = [SchemaKey.make {name = "id", get = #id, ord = OrdHash.int}]
    fun toCells r = [
      cInt (#id r),
      cStr (#region r),
      cStr (#product r),
      optRealToCell (#amount r),
      case #note r of NONE => ParityHarness.CNull | SOME s => cStr s
    ]
    fun fromCells _ = NONE
  end
  structure Uc4RawTable = SchemaTableFn (structure Schema = Uc4RawSchema)

  type uc4_clean_row = {
    id : int,
    region : string,
    product : string,
    amount : real,
    note : string
  }

  val uc4CleanOrd : uc4_clean_row OrdHash.t =
    OrdHash.contramap
      (fn r => (#id r, (#region r, #product r), (#amount r, #note r)),
       fn r => Int.toString (#id r))
      (OrdHash.triple (OrdHash.int, str2Ord, OrdHash.pair (OrdHash.realTotal, OrdHash.string)))

  structure Uc4CleanSchema : SCHEMA =
  struct
    type row = uc4_clean_row
    type key_spec = row SchemaKey.key_spec
    val tableName = UcContract.uc04Etl
    val rowOrd = uc4CleanOrd
    val columns = [("id", "int"), ("region", "string"), ("product", "string"),
                   ("amount", "real"), ("note", "string")]
    val keys = [SchemaKey.make {name = "id", get = #id, ord = OrdHash.int}]
    fun toCells r = [cInt (#id r), cStr (#region r), cStr (#product r),
                     cReal (#amount r), cStr (#note r)]
    fun fromCells _ = NONE
  end
  structure Uc4CleanTable = SchemaTableFn (structure Schema = Uc4CleanSchema)

  val uc4PivotSrcOrd : UcData.uc4_pivot_row OrdHash.t =
    OrdHash.contramap
      (fn r => (#region r, #product r, #sales r),
       fn r => #region r ^ ":" ^ #product r)
      (OrdHash.triple (OrdHash.string, OrdHash.string, OrdHash.realTotal))

  structure Uc4PivotSrcSchema : SCHEMA =
  struct
    type row = UcData.uc4_pivot_row
    type key_spec = row SchemaKey.key_spec
    val tableName = "uc4_pivot_src"
    val rowOrd = uc4PivotSrcOrd
    val columns = [("region", "string"), ("product", "string"), ("sales", "real")]
    val keys = [SchemaKey.make {name = "reg_prod", get = fn r => (#region r, #product r), ord = str2Ord}]
    fun toCells r = [cStr (#region r), cStr (#product r), cReal (#sales r)]
    fun fromCells _ = NONE
  end
  structure Uc4PivotSrcTable = SchemaTableFn (structure Schema = Uc4PivotSrcSchema)

  type uc4_wide_row = {region : string, laptop : real, phone : real, tablet : real}

  val uc4WideOrd : uc4_wide_row OrdHash.t =
    OrdHash.contramap
      (fn r => (#region r, (#laptop r, #phone r, #tablet r)),
       fn r => #region r)
      (OrdHash.pair (OrdHash.string,
        OrdHash.triple (OrdHash.realTotal, OrdHash.realTotal, OrdHash.realTotal)))

  structure Uc4WideSchema : SCHEMA =
  struct
    type row = uc4_wide_row
    type key_spec = row SchemaKey.key_spec
    val tableName = UcContract.uc04Pivot
    val rowOrd = uc4WideOrd
    val columns = [("region", "string"), ("Laptop", "real"), ("Phone", "real"), ("Tablet", "real")]
    val keys = [SchemaKey.make {name = "region", get = #region, ord = OrdHash.string}]
    fun toCells r = [cStr (#region r), cReal (#laptop r), cReal (#phone r), cReal (#tablet r)]
    fun fromCells _ = NONE
  end
  structure Uc4WideTable = SchemaTableFn (structure Schema = Uc4WideSchema)

  val uc4NestedOrd : UcData.uc4_nested_row OrdHash.t =
    OrdHash.contramap
      (fn r => (#itemId r, #title r, #tags r),
       fn r => Int.toString (#itemId r))
      (OrdHash.triple (OrdHash.int, OrdHash.string, OrdHash.list OrdHash.string))

  structure Uc4NestedSchema : SCHEMA =
  struct
    type row = UcData.uc4_nested_row
    type key_spec = row SchemaKey.key_spec
    val tableName = "uc4_nested"
    val rowOrd = uc4NestedOrd
    val columns = [("itemId", "int"), ("title", "string"), ("tags", "string")]
    val keys = [SchemaKey.make {name = "itemId", get = #itemId, ord = OrdHash.int}]
    fun toCells r = [cInt (#itemId r), cStr (#title r), cStr (String.concatWith "," (#tags r))]
    fun fromCells _ = NONE
  end
  structure Uc4NestedTable = SchemaTableFn (structure Schema = Uc4NestedSchema)

  fun runUc4 () : ParityHarness.table list =
    let
      val missingToks = #missingTokens Csv.defaultConfig
      fun isMissing s = List.exists (fn t => t = s) missingToks
      val parsed = Csv.parseString Csv.defaultConfig UcData.uc4DirtyCsv
      fun parseRawRow cols =
        case cols of
          [idS, regS, prodS, amtS, noteS] =>
            let
              val id = valOf (Int.fromString idS)
              val amtOpt =
                if isMissing amtS then NONE
                else
                  case Real.fromString amtS of
                    SOME x => if Real.isFinite x then SOME x else NONE
                  | NONE => NONE
              val noteOpt = if isMissing noteS then NONE else SOME noteS
            in
              {id = id, region = regS, product = prodS, amount = amtOpt, note = noteOpt}
            end
        | _ => raise Fail "UcV4.uc04_etl: unexpected CSV column count"

      val rawTbl = Uc4RawTable.fromList (List.map parseRawRow (#rows parsed))
      val filteredTbl =
        Uc4RawTable.select (fn r => #note r <> SOME "Drop if null") rawTbl
      val dedupKeyOrd =
        OrdHash.pair (str2Ord,
          OrdHash.pair (OrdHash.option OrdHash.realTotal, OrdHash.option OrdHash.string))
      val orderedById =
        Uc4RawTable.orderBy (fn (a, b) => Int.compare (#id a, #id b)) filteredTbl
      val dedupRows =
        Uc4RawTable.orderedToList
          (Uc4RawTable.dropDuplicates
            (dedupKeyOrd, fn r => ((#region r, #product r), (#amount r, #note r)))
            orderedById)

      val finiteRel =
        BoolRel.fromList uc4RawOrd (List.filter (fn r => Option.isSome (#amount r)) dedupRows)
      val prodMeansRel =
        BoolRel.groupBy {
          key = #product,
          keyOrd = OrdHash.string,
          agg = fn (prod, items) =>
            (prod, V4Agg.mean (fn r => valOf (#amount r)) items),
          outOrd = strRealOrd
        } finiteRel
      val prodMeanMap =
        List.foldl (fn ((prod, m), acc) => V4PMap.insert String.compare (acc, prod, m))
          V4PMap.empty (BoolRel.support prodMeansRel)

      val cleanRows =
        List.map (fn r =>
          let
            val amt =
              case #amount r of
                SOME x => x
              | NONE =>
                  case V4PMap.find String.compare (prodMeanMap, #product r) of
                    SOME m => m
                  | NONE => 0.0
            val nt = Option.getOpt (#note r, "N/A")
          in
            {id = #id r, region = #region r, product = #product r, amount = amt, note = nt}
          end) dedupRows
      val cleanTbl = Uc4CleanTable.fromList cleanRows
      val tEtl = Uc4CleanTable.toCanonical UcContract.uc04Etl cleanTbl

      val rawDesc = Uc4RawTable.describe rawTbl
      val cleanDesc = Uc4CleanTable.describe cleanTbl
      fun findDesc colName xs =
        case List.find (fn d => #column d = colName) xs of
          SOME d => d
        | NONE => raise Fail ("UcV4.uc04_describe: missing column " ^ colName)
      val dRaw = findDesc "amount" rawDesc
      val dClean = findDesc "amount" cleanDesc
      fun descRow (metric, d) = [
        cStr metric, cInt (#count d), cReal (#mean d), cReal (#sd d),
        cReal (#min d), cReal (#median d), cReal (#max d)
      ]
      val tDesc =
        mkTable UcContract.uc04Describe [
          descRow ("amount_raw", dRaw),
          descRow ("amount_clean", dClean)
        ]

      val pivotSrcTbl = Uc4PivotSrcTable.fromList UcData.uc4StaticPivotRows
      val pivotedRel =
        Uc4PivotSrcTable.pivotStatic {
          index = #region,
          indexOrd = OrdHash.string,
          colKey = #product,
          value = #sales,
          build = fn (reg, lookup) =>
            let
              fun sumCol k = List.foldl (op +) 0.0 (lookup k)
            in
              {region = reg, laptop = sumCol "Laptop", phone = sumCol "Phone", tablet = sumCol "Tablet"}
            end,
          outOrd = uc4WideOrd
        } pivotSrcTbl
      val wideTbl = Uc4WideTable.fromBoolRel pivotedRel
      val tPivot = Uc4WideTable.toCanonical UcContract.uc04Pivot wideTbl

      val meltedRel =
        Uc4WideTable.melt {
          unpivot = fn r => [("Laptop", #laptop r), ("Phone", #phone r), ("Tablet", #tablet r)],
          combine = fn (r, prod, sales) => {region = #region r, product = prod, sales = sales},
          outOrd = uc4PivotSrcOrd
        } wideTbl
      val tMelt =
        mkTable UcContract.uc04Melt
          (List.map (fn r => [cStr (#region r), cStr (#product r), cReal (#sales r)])
            (BoolRel.support meltedRel))

      val nestedTbl = Uc4NestedTable.fromList UcData.uc4NestedTagRows
      val explodedRel =
        Uc4NestedTable.explode {
          extract = #tags,
          combine = fn (r, tg) => (#itemId r, tg),
          outOrd = OrdHash.pair (OrdHash.int, OrdHash.string)
        } nestedTbl
      val tExplode =
        mkTable UcContract.uc04Explode
          (List.map (fn (iid, tg) => [cInt iid, cStr tg]) (BoolRel.support explodedRel))
    in
      [tEtl, tDesc, tPivot, tMelt, tExplode]
    end

  (* ================================================================ *)
  (* UC5: Financial & Calendar Time Series                            *)
  (* ================================================================ *)

  val uc5TradeOrd : UcData.uc5_trade OrdHash.t =
    OrdHash.contramap
      (fn r => (#tradeId r, #symbol r, #tsMs r),
       fn r => Int.toString (#tradeId r))
      (OrdHash.triple (OrdHash.int, OrdHash.string, OrdHash.int))

  structure Uc5TradeSchema : SCHEMA =
  struct
    type row = UcData.uc5_trade
    type key_spec = row SchemaKey.key_spec
    val tableName = "uc5_trades"
    val rowOrd = uc5TradeOrd
    val columns = [("tradeId", "int"), ("symbol", "string"), ("tsMs", "int"),
                   ("tradePx", "real"), ("qty", "int")]
    val keys = [SchemaKey.make {name = "tradeId", get = #tradeId, ord = OrdHash.int}]
    fun toCells r = [cInt (#tradeId r), cStr (#symbol r), cInt (#tsMs r),
                     cReal (#tradePx r), cInt (#qty r)]
    fun fromCells _ = NONE
  end
  structure Uc5TradeTable = SchemaTableFn (structure Schema = Uc5TradeSchema)

  val uc5TickOrd : UcData.uc5_tick_bar OrdHash.t =
    OrdHash.contramap
      (fn r => (#symbol r, #date r, #seq r),
       fn r => #symbol r ^ ":" ^ Int.toString (#seq r))
      (OrdHash.triple (OrdHash.string, OrdHash.civilDate, OrdHash.int))

  type uc5_ohlcv_row = {
    symbol : string,
    date : CivilDate.t,
    openPx : real,
    high : real,
    low : real,
    close : real,
    volume : real
  }

  val uc5OhlcvOrd : uc5_ohlcv_row OrdHash.t =
    OrdHash.contramap
      (fn r => (#symbol r, #date r),
       fn r => #symbol r ^ "@" ^ #show OrdHash.civilDate (#date r))
      strDateOrd

  structure Uc5OhlcvSchema : SCHEMA =
  struct
    type row = uc5_ohlcv_row
    type key_spec = row SchemaKey.key_spec
    val tableName = UcContract.uc05Ohlcv
    val rowOrd = uc5OhlcvOrd
    val columns = [("symbol", "string"), ("date", "date"), ("open", "real"),
                   ("high", "real"), ("low", "real"), ("close", "real"), ("volume", "real")]
    val keys = [SchemaKey.make {name = "sym_date", get = fn r => (#symbol r, #date r), ord = strDateOrd}]
    fun toCells r = [cStr (#symbol r), cDate (#date r), cReal (#openPx r),
                     cReal (#high r), cReal (#low r), cReal (#close r), cReal (#volume r)]
    fun fromCells _ = NONE
  end
  structure Uc5OhlcvTable = SchemaTableFn (structure Schema = Uc5OhlcvSchema)

  fun runUc5 () : ParityHarness.table list =
    let
      val tradesTbl = Uc5TradeTable.fromList UcData.uc5Trades
      val tradesOrd =
        Uc5TradeTable.orderBy (fn (a, b) =>
          OrdHash.chain [
            fn (x, y) => String.compare (#symbol x, #symbol y),
            fn (x, y) => Int.compare (#tsMs x, #tsMs y),
            fn (x, y) => Int.compare (#tradeId x, #tradeId y)
          ] (a, b)) tradesTbl
      val asofRaw =
        Uc5TradeTable.asofJoin {
          leftPart = #symbol,
          rightPart = #symbol,
          partOrd = OrdHash.string,
          leftTime = fn t => Real.fromInt (#tsMs t),
          rightTime = fn q => Real.fromInt (#tsMs q),
          direction = Uc5TradeTable.AsofBackward,
          tolerance = SOME (Real.fromInt UcData.uc5AsofToleranceMs),
          combine = fn (t, qOpt) => {
            tradeId = #tradeId t,
            symbol = #symbol t,
            tsMs = #tsMs t,
            tradePx = #tradePx t,
            bidPx = Option.map #bidPx qOpt
          }
        } (tradesOrd, UcData.uc5Quotes)
      val asofSorted =
        V4Window.orderBy (fn (a, b) =>
          case String.compare (#symbol a, #symbol b) of
            EQUAL => Int.compare (#tradeId a, #tradeId b)
          | ord => ord) asofRaw
      val tAsof =
        mkTable UcContract.uc05Asof
          (List.map (fn r => [
            cInt (#tradeId r), cStr (#symbol r), cInt (#tsMs r),
            cReal (#tradePx r), optRealToCell (#bidPx r)
          ]) asofSorted)

      val barsRel = BoolRel.fromList uc5TickOrd UcData.uc5IntradayBars
      val ohlcvRel =
        BoolRel.groupBy {
          key = fn b => (#symbol b, #date b),
          keyOrd = strDateOrd,
          agg = fn ((sym, dt), items) =>
            let
              val sorted =
                ListSort.sort (fn ((a, _), (b, _)) => Int.compare (#seq a, #seq b)) items
              val openPx = #price (#1 (List.hd sorted))
              val closePx = #price (#1 (List.last sorted))
              val highPx = valOf (V4Agg.maxBy #price (#compare OrdHash.realTotal) sorted)
              val lowPx = valOf (V4Agg.minBy #price (#compare OrdHash.realTotal) sorted)
              val vol = V4Agg.sumReal #volume sorted
            in
              {symbol = sym, date = dt, openPx = openPx, high = highPx,
               low = lowPx, close = closePx, volume = vol}
            end,
          outOrd = uc5OhlcvOrd
        } barsRel
      val ohlcvTbl = Uc5OhlcvTable.fromBoolRel ohlcvRel
      val ohlcvOrd =
        Uc5OhlcvTable.orderBy (fn (a, b) =>
          case String.compare (#symbol a, #symbol b) of
            EQUAL => CivilDate.compare (#date a, #date b)
          | ord => ord) ohlcvTbl
      val tOhlcv = Uc5OhlcvTable.orderedToCanonical UcContract.uc05Ohlcv ohlcvOrd

      val rowNums = Uc5OhlcvTable.rowNumber {partitionBy = #symbol, partOrd = OrdHash.string} ohlcvOrd
      val prevCloses = Uc5OhlcvTable.lag {partitionBy = #symbol, partOrd = OrdHash.string, offset = 1, get = #close} ohlcvOrd
      val sma20List = Uc5OhlcvTable.rollingCount {
        partitionBy = #symbol,
        partOrd = OrdHash.string,
        window = 20,
        minPeriods = 20,
        agg = Uc5OhlcvTable.RollMean,
        get = #close
      } ohlcvOrd
      val vol20List = Uc5OhlcvTable.rollingCount {
        partitionBy = #symbol,
        partOrd = OrdHash.string,
        window = 20,
        minPeriods = 20,
        agg = Uc5OhlcvTable.RollStd,
        get = #close
      } ohlcvOrd
      val cumMaxList = Uc5OhlcvTable.cummax {partitionBy = #symbol, partOrd = OrdHash.string, get = #close} ohlcvOrd

      (* V4Window.rank requires partition rows pre-sorted in rank order (close DESC). *)
      val ohlcvRankOrd =
        Uc5OhlcvTable.orderBy (fn (a, b) =>
          case String.compare (#symbol a, #symbol b) of
            EQUAL => #compare OrdHash.realTotal (#close b, #close a)
          | ord => ord) ohlcvTbl
      val ranksRaw =
        Uc5OhlcvTable.rank {
          partitionBy = #symbol,
          partOrd = OrdHash.string,
          orderBy = fn (a, b) => #compare OrdHash.realTotal (#close b, #close a)
        } ohlcvRankOrd
      val rankMap =
        List.foldl (fn ((r, rk), acc) =>
          V4PMap.insert (#compare strDateOrd)
            (acc, (#symbol r, #date r), rk))
          V4PMap.empty ranksRaw

      val ohlcvRows = Uc5OhlcvTable.orderedToList ohlcvOrd
      fun zipWin ([], [], [], [], [], acc) = List.rev acc
        | zipWin ((_, rn) :: rns, (_, pc) :: pcs, (_, s20) :: s20s,
                  (_, v20) :: v20s, (r, cm) :: cms, acc) =
            let
              val rk =
                case V4PMap.find (#compare strDateOrd) (rankMap, (#symbol r, #date r)) of
                  SOME k => k
                | NONE => 0
              val entry = {
                row = r,
                rn = rn,
                prevClose = pc,
                sma20 = s20,
                vol20 = v20,
                cumMax = cm,
                rank = rk
              }
            in
              zipWin (rns, pcs, s20s, v20s, cms, entry :: acc)
            end
        | zipWin _ = raise Fail "UcV4.uc05_window: window length mismatch"

      val winEntries = zipWin (rowNums, prevCloses, sma20List, vol20List, cumMaxList, [])
      val _ = ohlcvRows

      (* Render AAPL chart via UcData.renderUc5Chart *)
      val aaplEntries = List.filter (fn e => #symbol (#row e) = "AAPL") winEntries
      val _ =
        UcData.renderUc5Chart "experiments/relation/usecases/out/uc5_v4.svg" {
          dates = List.map (fn e => #date (#row e)) aaplEntries,
          closes = List.map (fn e => #close (#row e)) aaplEntries,
          sma20 = List.map (fn e => Option.getOpt (#sma20 e, 0.0 / 0.0)) aaplEntries,
          vol20 = List.map (fn e => Option.getOpt (#vol20 e, 0.0 / 0.0)) aaplEntries
        }

      val fullWinEntries = List.filter (fn e => #rn e >= 20) winEntries
      val tWindow =
        mkTable UcContract.uc05Window
          (List.map (fn e =>
            let
              val r = #row e
              val cl = #close r
              val pc = valOf (#prevClose e)
              val ret = (cl - pc) / pc
              val dd = (cl - #cumMax e) / #cumMax e
            in
              [
                cStr (#symbol r),
                cDate (#date r),
                cReal cl,
                cReal pc,
                cReal ret,
                cReal (valOf (#sma20 e)),
                cReal (valOf (#vol20 e)),
                cReal dd,
                cInt (#rank e)
              ]
            end) fullWinEntries)
    in
      [tAsof, tOhlcv, tWindow]
    end

  (* ================================================================ *)
  (* UC6: Cyclic Multi-Way Graph Patterns & Datalog                   *)
  (* ================================================================ *)

  fun runUc6 () : ParityHarness.table list =
    let
      val edges =
        BoolRel.fromList int2Ord
          (List.map (fn e => (#src e, #dst e)) UcData.uc6GraphEdges)
      val eLt = BoolRel.select (fn (u, v) => u < v) edges
      val eGt = BoolRel.select (fn (u, v) => u > v) edges

      (* Triangles: E(x,y) /\ E(y,z) /\ E(z,x), x < y < z *)
      val triCand =
        BoolRel.equijoin {
          leftKey = #2,
          rightKey = #1,
          keyOrd = OrdHash.int,
          combine = fn ((x, y), (_, z)) => (x, y, z),
          outOrd = int3Ord
        } (eLt, eLt)
      val tris =
        BoolRel.semijoin {
          leftKey = fn (x, _, z) => (z, x),
          rightKey = fn e => e,
          keyOrd = int2Ord
        } (triCand, eGt)
      val tTris =
        mkTable UcContract.uc06Triangles
          (List.map (fn (x, y, z) => [cInt x, cInt y, cInt z]) (BoolRel.support tris))

      (* 4-cliques: a < b < c < d, all 6 directed pairs (u, v) with u < v in E *)
      val abcCliq =
        BoolRel.semijoin {
          leftKey = fn (a, _, c) => (a, c),
          rightKey = fn e => e,
          keyOrd = int2Ord
        } (triCand, eLt)
      val abcdCand =
        BoolRel.equijoin {
          leftKey = fn (_, _, c) => c,
          rightKey = #1,
          keyOrd = OrdHash.int,
          combine = fn ((a, b, c), (_, d)) => (a, b, c, d),
          outOrd = int4Ord
        } (abcCliq, eLt)
      val abcdWithAd =
        BoolRel.semijoin {
          leftKey = fn (a, _, _, d) => (a, d),
          rightKey = fn e => e,
          keyOrd = int2Ord
        } (abcdCand, eLt)
      val cliques4 =
        BoolRel.semijoin {
          leftKey = fn (_, b, _, d) => (b, d),
          rightKey = fn e => e,
          keyOrd = int2Ord
        } (abcdWithAd, eLt)
      val tCliques4 =
        mkTable UcContract.uc06Cliques4
          (List.map (fn (a, b, c, d) => [cInt a, cInt b, cInt c, cInt d])
            (BoolRel.support cliques4))

      (* Diamonds: E(a,b) /\ E(a,c) /\ E(b,d) /\ E(c,d), b < c, distinct {a,d},{a,b},{a,c},{b,d},{c,d} *)
      val eNoSelf = BoolRel.select (fn (u, v) => u <> v) edges
      val abc =
        BoolRel.select (fn (a, b, c) => b < c)
          (BoolRel.equijoin {
             leftKey = #1,
             rightKey = #1,
             keyOrd = OrdHash.int,
             combine = fn ((a, b), (_, c)) => (a, b, c),
             outOrd = int3Ord
           } (eNoSelf, eNoSelf))
      val abd =
        BoolRel.select (fn (a, _, _, d) => a <> d)
          (BoolRel.equijoin {
             leftKey = fn (_, b, _) => b,
             rightKey = #1,
             keyOrd = OrdHash.int,
             combine = fn ((a, b, c), (_, d)) => (a, b, c, d),
             outOrd = int4Ord
           } (abc, eNoSelf))
      val diamonds =
        BoolRel.semijoin {
          leftKey = fn (_, _, c, d) => (c, d),
          rightKey = fn e => e,
          keyOrd = int2Ord
        } (abd, eNoSelf)
      val tDiamonds =
        mkTable UcContract.uc06Diamonds
          (List.map (fn (a, b, c, d) => [cInt a, cInt b, cInt c, cInt d])
            (BoolRel.support diamonds))

      (* BOM transitive closure via semi-naive fixpoint *)
      val bomEdges =
        BoolRel.fromList int2Ord
          (List.map (fn e => (#parent e, #child e)) UcData.uc6BomEdges)
      fun fixpoint (reach, delta) =
        if BoolRel.isEmpty delta then reach
        else
          let
            val step =
              BoolRel.equijoin {
                leftKey = #2,
                rightKey = #1,
                keyOrd = OrdHash.int,
                combine = fn ((src, _), (_, dst)) => (src, dst),
                outOrd = int2Ord
              } (delta, bomEdges)
            val delta' = BoolRel.differenceSupport (step, reach)
          in
            fixpoint (BoolRel.union (reach, delta'), delta')
          end
      val reachAll = fixpoint (bomEdges, bomEdges)
      val tReach =
        mkTable UcContract.uc06Reach
          (List.map (fn (s, d) => [cInt s, cInt d]) (BoolRel.support reachAll))
    in
      [tTris, tCliques4, tDiamonds, tReach]
    end

  (* ================================================================ *)
  (* UC7: Streaming Incremental View Maintenance (DBSP ZRel)          *)
  (* ================================================================ *)

  val uc7CustOrd : UcData.uc7_customer OrdHash.t =
    OrdHash.contramap
      (fn c => (#custId c, #segment c, #active c),
       fn c => "c#" ^ Int.toString (#custId c))
      (OrdHash.triple (OrdHash.int, OrdHash.string, OrdHash.bool))

  val uc7OrderOrd : UcData.uc7_order OrdHash.t =
    OrdHash.contramap
      (fn o1 => (#orderId o1, #custId o1, (#amount o1, #priority o1)),
       fn o1 => "o#" ^ Int.toString (#orderId o1))
      (OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.pair (OrdHash.realTotal, OrdHash.int)))

  type uc7_view_row = {orderId : int, segment : string, amount : real}

  val uc7ViewOrd : uc7_view_row OrdHash.t =
    OrdHash.contramap
      (fn r => (#orderId r, #segment r, #amount r),
       fn r => "v#" ^ Int.toString (#orderId r))
      (OrdHash.triple (OrdHash.int, OrdHash.string, OrdHash.realTotal))

  fun runUc7 () : ParityHarness.table list =
    let
      val custRel =
        ZRel.select (fn c => #active c) (ZRel.fromList uc7CustOrd UcData.uc7Customers)
      val emptyCustDelta = ZRel.empty uc7CustOrd
      val ordRel0 =
        ZRel.select (fn o1 => #priority o1 <= 2) (ZRel.fromList uc7OrderOrd UcData.uc7Orders)

      val joinSpec = {
        leftKey = #custId : UcData.uc7_order -> int,
        rightKey = #custId : UcData.uc7_customer -> int,
        keyOrd = OrdHash.int,
        combine = fn (o1 : UcData.uc7_order, c : UcData.uc7_customer) =>
          {orderId = #orderId o1, segment = #segment c, amount = #amount o1},
        outOrd = uc7ViewOrd
      }
      val (joinSt0, view0) = ZRel.initJoin joinSpec (ordRel0, custRel)

      val cntSpec = {
        key = #segment : uc7_view_row -> string,
        keyOrd = OrdHash.string,
        value = fn (_ : uc7_view_row) => 1,
        combine = fn (seg, c) => (seg, c),
        outOrd = strIntOrd
      }
      val amtSpec = {
        key = #segment : uc7_view_row -> string,
        keyOrd = OrdHash.string,
        value = #amount : uc7_view_row -> real,
        combine = fn (seg, s) => (seg, s),
        outOrd = strRealOrd
      }
      val (cntSt0, cntRel0) = ZRel.initGroupSum cntSpec view0
      val (amtSt0, amtRel0) = ZRel.initGroupSumReal amtSpec view0

      fun snapshotTotals (cntRel, amtRel) =
        let
          val rowCnt = ZRel.foldl (fn ((_, c), w, acc) => acc + w * c) 0 cntRel
          val totSum = ZRel.foldl (fn ((_, s), w, acc) => acc + Real.fromInt w * s) 0.0 amtRel
        in
          (rowCnt, totSum)
        end

      val (rc0, ts0) = snapshotTotals (cntRel0, amtRel0)
      val hist0 = [[cInt 0, cInt rc0, cReal ts0]]

      fun stepAll ([], _, _, _, cntRel, amtRel, histRev) =
            (cntRel, amtRel, List.rev histRev)
        | stepAll (batch :: rest, joinSt, cntSt, amtSt, cntRel, amtRel, histRev) =
            let
              val dOrdRaw =
                ZRel.fromWeightedList uc7OrderOrd
                  (List.map (fn d => (#order d, #sign d)) (#orderDeltas batch))
              val dOrd = ZRel.selectDelta (fn o1 => #priority o1 <= 2) dOrdRaw
              val (joinSt', dView) = ZRel.stepJoin (joinSt, dOrd, emptyCustDelta)
              val (cntSt', dCnt) = ZRel.groupSumDelta (cntSt, dView)
              val (amtSt', dAmt) = ZRel.groupSumRealDelta (amtSt, dView)
              val cntRel' = ZRel.add (cntRel, dCnt)
              val amtRel' = ZRel.add (amtRel, dAmt)
              val (rc, ts) = snapshotTotals (cntRel', amtRel')
              val row = [cInt (#batchId batch), cInt rc, cReal ts]
            in
              stepAll (rest, joinSt', cntSt', amtSt', cntRel', amtRel', row :: histRev)
            end

      val (finalCntRel, finalAmtRel, histRows) =
        stepAll (UcData.uc7Batches, joinSt0, cntSt0, amtSt0, cntRel0, amtRel0, List.rev hist0)

      val amtMap =
        ZRel.foldl (fn ((seg, amt), w, acc) =>
          if w > 0 then V4PMap.insert String.compare (acc, seg, amt) else acc)
          V4PMap.empty finalAmtRel

      val ivmRows =
        ZRel.foldl (fn ((seg, cnt), w, acc) =>
          if w > 0 then
            let
              val amt =
                case V4PMap.find String.compare (amtMap, seg) of
                  SOME a => a
                | NONE => 0.0
            in
              [cStr seg, cInt cnt, cReal amt] :: acc
            end
          else acc) [] finalCntRel

      val tIvm = mkTable UcContract.uc07Ivm ivmRows
      val tHistory = mkTable UcContract.uc07History histRows
    in
      [tIvm, tHistory]
    end

  (* ================================================================ *)
  (* UC8: Arbitrary SML '97 Domain Columns                            *)
  (* ================================================================ *)

  val uc8InstOrd : UcData.uc8_instrument OrdHash.t =
    OrdHash.contramap
      (fn r => (#instId r, #rating r, (#weight r, (#maturity r, #ruleTerm r))),
       fn r => Int.toString (#instId r))
      (OrdHash.triple (OrdHash.int, UcData.creditRatingOrdHash,
        OrdHash.pair (OrdHash.rational, OrdHash.pair (OrdHash.civilDate, UcData.termOrdHash))))

  val uc8MetaOrd : UcData.uc8_rating_meta OrdHash.t =
    OrdHash.contramap
      (fn m => (#rating m, #maxRiskWeight m, #investmentGrade m),
       fn m => UcData.creditRatingToString (#rating m))
      (OrdHash.triple (UcData.creditRatingOrdHash, OrdHash.rational, OrdHash.bool))

  type uc8_out_row = {
    instId : int,
    rating : UcData.credit_rating,
    weight : Rational.t,
    spreadBall : RealBall.t,
    maturity : CivilDate.t,
    ruleTerm : Term.t,
    investmentGrade : bool
  }

  val uc8OutOrd : uc8_out_row OrdHash.t =
    OrdHash.contramap
      (fn r => (#instId r, #rating r, (#weight r, (#maturity r, (#ruleTerm r, #investmentGrade r)))),
       fn r => Int.toString (#instId r))
      (OrdHash.triple (OrdHash.int, UcData.creditRatingOrdHash,
        OrdHash.pair (OrdHash.rational,
          OrdHash.pair (OrdHash.civilDate, OrdHash.pair (UcData.termOrdHash, OrdHash.bool)))))

  structure Uc8InstSchema : SCHEMA =
  struct
    type row = UcData.uc8_instrument
    type key_spec = row SchemaKey.key_spec
    val tableName = "uc8_instruments"
    val rowOrd = uc8InstOrd
    val columns = [("instId", "int"), ("rating", "string"), ("weight", "string"),
                   ("spreadBall", "real"), ("maturity", "date"), ("termStr", "string")]
    val keys = [SchemaKey.make {name = "instId", get = #instId, ord = OrdHash.int}]
    fun toCells r = [
      cInt (#instId r),
      cStr (UcData.creditRatingToString (#rating r)),
      cStr (Rational.toString (#weight r)),
      cReal (RealBall.toReal (#spreadBall r)),
      cDate (#maturity r),
      cStr (UcData.showTerm (#ruleTerm r))
    ]
    fun fromCells _ = NONE
  end
  structure Uc8InstTable = SchemaTableFn (structure Schema = Uc8InstSchema)

  structure Uc8OutSchema : SCHEMA =
  struct
    type row = uc8_out_row
    type key_spec = row SchemaKey.key_spec
    val tableName = UcContract.uc08Domains
    val rowOrd = uc8OutOrd
    val columns = [
      ("instId", "int"), ("rating", "string"), ("weight", "string"),
      ("spreadBall", "real"), ("maturity", "date"),
      ("termStr", "string"), ("investmentGrade", "bool")
    ]
    val keys = [SchemaKey.make {name = "instId", get = #instId, ord = OrdHash.int}]
    fun toCells r = [
      cInt (#instId r),
      cStr (UcData.creditRatingToString (#rating r)),
      cStr (Rational.toString (#weight r)),
      cReal (RealBall.toReal (#spreadBall r)),
      cDate (#maturity r),
      cStr (UcData.showTerm (#ruleTerm r)),
      cBool (#investmentGrade r)
    ]
    fun fromCells _ = NONE
  end
  structure Uc8OutTable = SchemaTableFn (structure Schema = Uc8OutSchema)

  fun runUc8 () : ParityHarness.table list =
    let
      val instTbl = Uc8InstTable.fromList UcData.uc8Instruments
      val metaRel = BoolRel.fromList uc8MetaOrd UcData.uc8RatingMeta
      val threshold = Rational.make (IntInf.fromInt 1, IntInf.fromInt 5)
      val filteredInst =
        Uc8InstTable.select (fn i => Rational.> (#weight i, threshold)) instTbl
      val joined =
        Uc8InstTable.equijoin {
          leftKey = #rating,
          rightKey = #rating,
          keyOrd = UcData.creditRatingOrdHash,
          combine = fn (inst, meta) => {
            instId = #instId inst,
            rating = #rating inst,
            weight = #weight inst,
            spreadBall = #spreadBall inst,
            maturity = #maturity inst,
            ruleTerm = #ruleTerm inst,
            investmentGrade = #investmentGrade meta
          },
          outOrd = uc8OutOrd
        } (filteredInst, metaRel)
      val outTbl = Uc8OutTable.fromBoolRel joined
      val outOrd = Uc8OutTable.orderBy (fn (a, b) => Int.compare (#instId a, #instId b)) outTbl
    in
      [Uc8OutTable.orderedToCanonical UcContract.uc08Domains outOrd]
    end

  (* ================================================================ *)
  (* UC10: FD Preservation & BCNF/3NF Pipeline                        *)
  (* ================================================================ *)

  val uc10BcnfOrd : (string * string * string * string * int * real) OrdHash.t =
    OrdHash.contramap
      (fn (z, ci, st, dp, eid, sal) => ((z, ci, st), (dp, eid, sal)),
       fn (z, ci, st, dp, eid, _) => z ^ ":" ^ ci ^ ":" ^ st ^ ":" ^ dp ^ "#" ^ Int.toString eid)
      (OrdHash.pair
        (OrdHash.triple (OrdHash.string, OrdHash.string, OrdHash.string),
         OrdHash.triple (OrdHash.string, OrdHash.int, OrdHash.realTotal)))

  fun runUc10 () : ParityHarness.table list =
    let
      val univ = FdSet.setFromList UcData.uc10Attrs
      val zipClos = FdSet.closure (UcData.uc10TargetFds, FdSet.setFromList ["zip"])
      val c1 = FdSet.setEqual (zipClos, FdSet.setFromList ["zip", "city", "state"])

      val keepProj = FdSet.setFromList ["zip", "city", "dept", "empId", "salary", "course", "room", "slot"]
      val projFds = FdSet.propagateProject {universe = univ, keep = keepProj, fds = UcData.uc10TargetFds}
      val candKeys = FdSet.candidateKeys {universe = keepProj, fds = projFds, maxKeys = 16}
      val expKey = FdSet.setFromList ["zip", "dept", "empId", "course", "room"]
      val c2 = List.length candKeys = 1 andalso FdSet.setEqual (List.hd candKeys, expKey)

      val c3 = not (FdSet.isBcnf {universe = univ, fds = UcData.uc10TargetFds})

      val zipUniv = FdSet.setFromList ["zip", "city", "state"]
      val zipFds = FdSet.propagateProject {universe = univ, keep = zipUniv, fds = UcData.uc10TargetFds}
      val c4 = FdSet.isBcnf {universe = zipUniv, fds = zipFds}

      val validCe = FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr} UcData.uc10ValidRows
      val c5 = not (Option.isSome validCe)

      val violCe = FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr} UcData.uc10ViolatingRows
      val c6 = Option.isSome violCe

      val tFd =
        mkTable UcContract.uc10Fd [
          [cStr "closure_zip", cBool c1, cStr "zip+={city,state,zip}"],
          [cStr "project_key_synth", cBool c2, cStr "key={course,dept,empId,room,zip}"],
          [cStr "bcnf_full_false", cBool c3, cStr "full_is_not_bcnf"],
          [cStr "bcnf_zip_true", cBool c4, cStr "zip_decomp_is_bcnf"],
          [cStr "verify_valid_none", cBool c5, cStr "valid_rows_ok"],
          [cStr "verify_violating_some", cBool c6, cStr "violation_detected"]
        ]

      val validRel =
        BoolRel.fromList uc10BcnfOrd
          (List.map (fn r => (#zip r, #city r, #state r, #dept r, #empId r, #salary r))
            UcData.uc10ValidRows)
      val tBcnf =
        mkTable UcContract.uc10Bcnf
          (List.map (fn (z, ci, st, dp, eid, sal) =>
            [cStr z, cStr ci, cStr st, cStr dp, cInt eid, cReal sal])
            (BoolRel.support validRel))
    in
      [tFd, tBcnf]
    end

  (* ================================================================ *)
  (* UC12a & UC12b: SQLite Round-Trip & Database-Backed Pushdown      *)
  (* ================================================================ *)

  structure Uc12aSchema : SCHEMA =
  struct
    type row = UcData.uc12a_row
    type key_spec = row SchemaKey.key_spec
    val tableName = "uc12a_rows"
    val rowOrd =
      OrdHash.contramap
        (fn r => (#id r, (#bucket r, (#code r, #valReal r))),
         fn r => Int.toString (#id r))
        (OrdHash.pair (OrdHash.int,
          OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.string, OrdHash.realTotal))))
    val columns = [("id", "int"), ("bucket", "int"), ("code", "string"), ("valReal", "real")]
    val keys = [SchemaKey.make {name = "id", get = #id, ord = OrdHash.int}]
    fun toCells r = [cInt (#id r), cInt (#bucket r), cStr (#code r), cReal (#valReal r)]
    fun fromCells [ParityHarness.CInt id, ParityHarness.CInt b,
                   ParityHarness.CStr c, ParityHarness.CReal v] =
          SOME {id = IntInf.toInt id, bucket = IntInf.toInt b, code = c, valReal = v}
      | fromCells _ = NONE
  end
  structure Uc12aTable = SchemaTableFn (structure Schema = Uc12aSchema)

  type uc12b_dim = {dim_id : int, region : string, dim_cat : string, weight : real}
  type uc12b_fact = {fact_id : int, dim_id : int, amount : real, qty : int, tag : string}

  val uc12bDimOrd : uc12b_dim OrdHash.t =
    OrdHash.contramap
      (fn d => (#dim_id d, (#region d, (#dim_cat d, #weight d))),
       fn d => Int.toString (#dim_id d))
      (OrdHash.pair (OrdHash.int,
        OrdHash.pair (OrdHash.string, OrdHash.pair (OrdHash.string, OrdHash.realTotal))))

  structure Uc12bDimSchema : SCHEMA =
  struct
    type row = uc12b_dim
    type key_spec = row SchemaKey.key_spec
    val tableName = "dims"
    val rowOrd = uc12bDimOrd
    val columns = [("dim_id", "int"), ("region", "string"), ("dim_cat", "string"), ("weight", "real")]
    val keys = [SchemaKey.make {name = "dim_id", get = #dim_id, ord = OrdHash.int}]
    fun toCells d = [cInt (#dim_id d), cStr (#region d), cStr (#dim_cat d), cReal (#weight d)]
    fun fromCells [ParityHarness.CInt did, ParityHarness.CStr reg,
                   ParityHarness.CStr cat, ParityHarness.CReal w] =
          SOME {dim_id = IntInf.toInt did, region = reg, dim_cat = cat, weight = w}
      | fromCells _ = NONE
  end
  structure Uc12bDimTable = SchemaTableFn (structure Schema = Uc12bDimSchema)

  val uc12bFactOrd : uc12b_fact OrdHash.t =
    OrdHash.contramap
      (fn f => (#fact_id f, (#dim_id f, (#amount f, (#qty f, #tag f)))),
       fn f => Int.toString (#fact_id f))
      (OrdHash.pair (OrdHash.int,
        OrdHash.pair (OrdHash.int,
          OrdHash.pair (OrdHash.realTotal, OrdHash.pair (OrdHash.int, OrdHash.string)))))

  structure Uc12bFactSchema : SCHEMA =
  struct
    type row = uc12b_fact
    type key_spec = row SchemaKey.key_spec
    val tableName = "facts"
    val rowOrd = uc12bFactOrd
    val columns = [("fact_id", "int"), ("dim_id", "int"), ("amount", "real"),
                   ("qty", "int"), ("tag", "string")]
    val keys = [SchemaKey.make {name = "fact_id", get = #fact_id, ord = OrdHash.int}]
    fun toCells f = [cInt (#fact_id f), cInt (#dim_id f), cReal (#amount f),
                     cInt (#qty f), cStr (#tag f)]
    fun fromCells [ParityHarness.CInt fid, ParityHarness.CInt did,
                   ParityHarness.CReal amt, ParityHarness.CInt qty, ParityHarness.CStr tag] =
          SOME {fact_id = IntInf.toInt fid, dim_id = IntInf.toInt did,
                amount = amt, qty = IntInf.toInt qty, tag = tag}
      | fromCells _ = NONE
  end
  structure Uc12bFactTable = SchemaTableFn (structure Schema = Uc12bFactSchema)

  fun runUc12 () : ParityHarness.table list * UcContract.pushdown_telemetry list =
    let
      (* UC12a *)
      val src12a = Uc12aTable.fromList (UcData.uc12aDataset 20000)
      val loaded12a =
        Sqlite.withMemory (fn db =>
          (Uc12aTable.writeSqlite db {table = "uc12a_rows", dropIfExists = true} src12a;
           Uc12aTable.loadSqlite db "uc12a_rows"))
      val even12a = Uc12aTable.select (fn r => #id r mod 2 = 0) loaded12a
      val grp12a =
        Uc12aTable.groupBy {
          key = #bucket,
          keyOrd = OrdHash.int,
          agg = fn (b, items) => (b, V4Agg.count items, V4Agg.sumReal #valReal items),
          outOrd = OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.realTotal)
        } even12a
      val t12a =
        mkTable UcContract.uc12aRoundtrip
          (List.map (fn (b, cnt, tot) => [cInt b, cInt cnt, cReal tot]) (BoolRel.support grp12a))

      (* UC12b *)
      val dbPath = "/tmp/rune_uc12b_v4.sqlite"
      val info = UcData.buildUc12bDb dbPath
      val totalDbRows = #nFacts info + #nDims info

      val joined12bOrd =
        OrdHash.contramap
          (fn (fid, _, _) => fid, fn (fid, _, _) => Int.toString fid)
          OrdHash.int
      val out12bOrd =
        OrdHash.contramap
          (fn (reg, _, _) => reg, fn (reg, _, _) => reg)
          OrdHash.string

      fun evalUc12b (workload, extraFactPred : uc12b_fact -> bool, noteSuffix : string) =
        let
          val counter = SqliteBridge.newCounter ()
          val (dimsTbl, factsTbl) =
            Sqlite.withDb dbPath (fn db =>
              (Uc12bDimTable.loadSqliteCounted counter db "dims",
               Uc12bFactTable.loadSqliteCounted counter db "facts"))
          val fetched = SqliteBridge.fetchedRows counter
          val dimsHw = Uc12bDimTable.select (fn d => #dim_cat d = "Hardware") dimsTbl
          val factsFilt =
            Uc12bFactTable.select (fn f => #amount f > 50.0 andalso extraFactPred f) factsTbl
          val joined =
            Uc12bFactTable.equijoin {
              leftKey = #dim_id,
              rightKey = #dim_id,
              keyOrd = OrdHash.int,
              combine = fn (f, d) => (#fact_id f, #region d, #amount f * #weight d),
              outOrd = joined12bOrd
            } (factsFilt, Uc12bDimTable.toBoolRel dimsHw)
          val grouped =
            BoolRel.groupBy {
              key = fn (_, reg, _) => reg,
              keyOrd = OrdHash.string,
              agg = fn (reg, items) => (reg, V4Agg.count items, V4Agg.sumReal #3 items),
              outOrd = out12bOrd
            } joined
          val sorted =
            V4Window.head 10
              (V4Window.orderBy (fn ((r1, _, t1), (r2, _, t2)) =>
                case #compare OrdHash.realTotal (t2, t1) of
                  EQUAL => String.compare (r1, r2)
                | ord => ord) (BoolRel.support grouped))
          val tbl =
            mkTable workload
              (List.map (fn (reg, cnt, tot) => [cStr reg, cInt cnt, cReal tot]) sorted)
          val tel : UcContract.pushdown_telemetry = {
            variant = variantTag,
            workload = workload,
            totalDbRows = totalDbRows,
            fetchedRows = fetched,
            pushedDown = false,
            notes = "eager V4 SchemaTableFn.loadSqliteCounted materializes "
                    ^ Int.toString fetched ^ " rows before SML execution" ^ noteSuffix
          }
        in
          (tbl, tel)
        end

      val (t12bPush, telPush) =
        evalUc12b (UcContract.uc12bPushdown, fn _ => true, "")
      val (t12bHyb, telHyb) =
        evalUc12b (UcContract.uc12bHybrid,
          fn f => #tag f = "A" orelse Real.round (#amount f) mod 3 = 0,
          " (with local SML UDF)")
      val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())
    in
      ([t12a, t12bPush, t12bHyb], [telPush, telHyb])
    end

  fun report () : UcContract.variant_report =
    let
      val ts1 = runUc1 ()
      val ts2 = runUc2 ()
      val ts3 = runUc3 ()
      val ts4 = runUc4 ()
      val ts5 = runUc5 ()
      val ts6 = runUc6 ()
      val ts7 = runUc7 ()
      val ts8 = runUc8 ()
      val ts10 = runUc10 ()
      val (ts12, tels12) = runUc12 ()
      val allTables = ts1 @ ts2 @ ts3 @ ts4 @ ts5 @ ts6 @ ts7 @ ts8 @ ts10 @ ts12
    in
      {
        result = {
          variant = variantTag,
          tables = List.map (fn t => (#workload t, t)) allTables
        },
        skipped = [],
        pushdowns = tels12
      }
    end

  fun run () : ParityHarness.table list =
    List.map #2 (#tables (#result (report ())))
end
