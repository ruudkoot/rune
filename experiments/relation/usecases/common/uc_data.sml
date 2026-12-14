(* Deterministic seeded datasets, domain types, UC5 PlotCalendar renderer,
   and UC12b on-disk SQLite builder shared across V1..V9 (M9A). *)
structure UcData =
struct
  (* ---- Helpers ---- *)

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun round2 (x : real) : real =
    Real.fromInt (Real.round (x * 100.0)) / 100.0

  fun round4 (x : real) : real =
    Real.fromInt (Real.round (x * 10000.0)) / 10000.0

  fun ensureDir (path : string) : unit =
    if path = "" orelse path = "." orelse path = "/" then ()
    else
      let
        val exists = OS.FileSys.isDir path handle OS.SysErr _ => false
      in
        if exists then ()
        else
          let
            val parent = OS.Path.dir path
          in
            if parent <> "" andalso parent <> path then ensureDir parent else ();
            (OS.FileSys.mkDir path handle OS.SysErr _ => ())
          end
      end

  fun ensureParentDir (filePath : string) : unit =
    let
      val dir = OS.Path.dir filePath
    in
      if dir <> "" andalso dir <> "." then ensureDir dir else ()
    end

  fun splitMixNext (x : Word64.word) : Word64.word * Word64.word =
    let
      val st = Word64.+ (x, 0wx9E3779B97F4A7C15)
      val z1 = Word64.* (Word64.xorb (st, Word64.>> (st, 0w30)), 0wxBF58476D1CE4E5B9)
      val z2 = Word64.* (Word64.xorb (z1, Word64.>> (z1, 0w27)), 0wx94D049BB133111EB)
      val z3 = Word64.xorb (z2, Word64.>> (z2, 0w31))
    in
      (z3, st)
    end

  (* ================================================================ *)
  (* UC1: Classic Relational Algebra & Division (HR / Projects)       *)
  (* ================================================================ *)

  type uc1_dept = {deptId : int, deptName : string, budget : real}
  type uc1_emp = {empId : int, empName : string, deptId : int, salary : real, active : bool}
  type uc1_project = {projId : int, projName : string, deptId : int, priority : int}
  type uc1_assign = {empId : int, projId : int, hours : int}
  type uc1_proj_key = {projId : int}
  type uc1_skill = {empId : int, tag : string}

  val uc1Depts : uc1_dept list = [
    {deptId = 10, deptName = "Engineering", budget = 1500000.0},
    {deptId = 20, deptName = "Research",    budget = 900000.0},
    {deptId = 30, deptName = "Sales",       budget = 700000.0},
    {deptId = 40, deptName = "Operations",  budget = 500000.0}
  ]

  val uc1Emps : uc1_emp list = [
    {empId = 1,  empName = "Alice", deptId = 10, salary = 145000.0, active = true},
    {empId = 2,  empName = "Bob",   deptId = 10, salary = 112000.0, active = true},
    {empId = 3,  empName = "Carol", deptId = 10, salary = 152000.0, active = true},
    {empId = 4,  empName = "Dave",  deptId = 20, salary = 128000.0, active = true},
    {empId = 5,  empName = "Eve",   deptId = 10, salary = 134000.0, active = true},
    {empId = 6,  empName = "Frank", deptId = 20, salary = 98000.0,  active = false},
    {empId = 7,  empName = "Grace", deptId = 30, salary = 105000.0, active = true},
    {empId = 8,  empName = "Heidi", deptId = 30, salary = 88000.0,  active = true},
    {empId = 9,  empName = "Ivan",  deptId = 10, salary = 95000.0,  active = false},
    {empId = 10, empName = "Judy",  deptId = 20, salary = 139000.0, active = true},
    {empId = 11, empName = "Karl",  deptId = 40, salary = 84000.0,  active = true},
    {empId = 12, empName = "Liam",  deptId = 40, salary = 121000.0, active = true}
  ]

  val uc1Projects : uc1_project list = [
    {projId = 101, projName = "CoreCompiler", deptId = 10, priority = 1},
    {projId = 102, projName = "RuntimeJIT",   deptId = 10, priority = 1},
    {projId = 103, projName = "StorageEng",   deptId = 10, priority = 2},
    {projId = 201, projName = "TypeTheory",   deptId = 20, priority = 1},
    {projId = 202, projName = "QueryOpt",     deptId = 20, priority = 2},
    {projId = 301, projName = "Enterprise",   deptId = 30, priority = 2}
  ]

  (* Alice (1) and Carol (3) work on ALL Engineering projects (101, 102, 103).
     Eve (5) works on 101, 102, and 201 (not 103).
     Karl (11) and Liam (12) have no project assignments. *)
  val uc1Assignments : uc1_assign list = [
    {empId = 1,  projId = 101, hours = 20},
    {empId = 1,  projId = 102, hours = 15},
    {empId = 1,  projId = 103, hours = 10},
    {empId = 2,  projId = 101, hours = 30},
    {empId = 3,  projId = 101, hours = 12},
    {empId = 3,  projId = 102, hours = 18},
    {empId = 3,  projId = 103, hours = 14},
    {empId = 3,  projId = 202, hours = 6},
    {empId = 4,  projId = 201, hours = 25},
    {empId = 4,  projId = 202, hours = 15},
    {empId = 5,  projId = 101, hours = 16},
    {empId = 5,  projId = 102, hours = 16},
    {empId = 5,  projId = 201, hours = 8},
    {empId = 6,  projId = 202, hours = 20},
    {empId = 7,  projId = 301, hours = 35},
    {empId = 8,  projId = 301, hours = 22},
    {empId = 9,  projId = 103, hours = 10},
    {empId = 10, projId = 201, hours = 28}
  ]

  val uc1EngProjects : uc1_proj_key list = [
    {projId = 101}, {projId = 102}, {projId = 103}
  ]

  val uc1SkillTeamA : uc1_skill list = [
    {empId = 1, tag = "systems"},
    {empId = 2, tag = "systems"},
    {empId = 3, tag = "systems"},
    {empId = 4, tag = "ml"}
  ]

  val uc1SkillTeamB : uc1_skill list = [
    {empId = 3, tag = "systems"},
    {empId = 4, tag = "ml"},
    {empId = 5, tag = "systems"},
    {empId = 10, tag = "ml"}
  ]

  (* ================================================================ *)
  (* UC2: TPC-H Analytical Subset (Q1, Q3, Q5, Q9, Q21)               *)
  (* ================================================================ *)

  type tpch_region = {r_regionkey : int, r_name : string}
  type tpch_nation = {n_nationkey : int, n_name : string, n_regionkey : int}
  type tpch_supplier = {s_suppkey : int, s_name : string, s_nationkey : int, s_acctbal : real}
  type tpch_customer = {c_custkey : int, c_name : string, c_nationkey : int, c_mktsegment : string, c_acctbal : real}
  type tpch_part = {p_partkey : int, p_name : string, p_type : string, p_size : int, p_retailprice : real}
  type tpch_partsupp = {ps_partkey : int, ps_suppkey : int, ps_availqty : int, ps_supplycost : real}
  type tpch_order = {
    o_orderkey : int,
    o_custkey : int,
    o_orderstatus : string,
    o_totalprice : real,
    o_orderdate : CivilDate.t,
    o_shippriority : int
  }
  type tpch_lineitem = {
    l_orderkey : int,
    l_partkey : int,
    l_suppkey : int,
    l_linenumber : int,
    l_quantity : real,
    l_extendedprice : real,
    l_discount : real,
    l_tax : real,
    l_returnflag : string,
    l_linestatus : string,
    l_shipdate : CivilDate.t,
    l_commitdate : CivilDate.t,
    l_receiptdate : CivilDate.t
  }

  type tpch_data = {
    regions : tpch_region list,
    nations : tpch_nation list,
    suppliers : tpch_supplier list,
    customers : tpch_customer list,
    parts : tpch_part list,
    partsupps : tpch_partsupp list,
    orders : tpch_order list,
    lineitems : tpch_lineitem list
  }

  val tpchParams = {
    q1MaxShipDate = ymd (1998, 9, 2),
    q3Segment = "BUILDING",
    q3Date = ymd (1995, 3, 15),
    q5Region = "ASIA",
    q5StartDate = ymd (1994, 1, 1),
    q5EndDate = ymd (1995, 1, 1),
    q9PartSubstr = "green",
    q21Nation = "SAUDI ARABIA"
  }

  val tpchRegions : tpch_region list = [
    {r_regionkey = 0, r_name = "AFRICA"},
    {r_regionkey = 1, r_name = "AMERICA"},
    {r_regionkey = 2, r_name = "ASIA"},
    {r_regionkey = 3, r_name = "EUROPE"},
    {r_regionkey = 4, r_name = "MIDDLE EAST"}
  ]

  val tpchNations : tpch_nation list = [
    {n_nationkey = 0,  n_name = "ALGERIA",        n_regionkey = 0},
    {n_nationkey = 1,  n_name = "ARGENTINA",      n_regionkey = 1},
    {n_nationkey = 2,  n_name = "BRAZIL",         n_regionkey = 1},
    {n_nationkey = 3,  n_name = "CANADA",         n_regionkey = 1},
    {n_nationkey = 4,  n_name = "EGYPT",          n_regionkey = 4},
    {n_nationkey = 5,  n_name = "ETHIOPIA",       n_regionkey = 0},
    {n_nationkey = 6,  n_name = "FRANCE",         n_regionkey = 3},
    {n_nationkey = 7,  n_name = "GERMANY",        n_regionkey = 3},
    {n_nationkey = 8,  n_name = "INDIA",          n_regionkey = 2},
    {n_nationkey = 9,  n_name = "INDONESIA",      n_regionkey = 2},
    {n_nationkey = 10, n_name = "IRAN",           n_regionkey = 4},
    {n_nationkey = 11, n_name = "IRAQ",           n_regionkey = 4},
    {n_nationkey = 12, n_name = "JAPAN",          n_regionkey = 2},
    {n_nationkey = 13, n_name = "JORDAN",         n_regionkey = 4},
    {n_nationkey = 14, n_name = "KENYA",          n_regionkey = 0},
    {n_nationkey = 15, n_name = "MOROCCO",        n_regionkey = 0},
    {n_nationkey = 16, n_name = "MOZAMBIQUE",     n_regionkey = 0},
    {n_nationkey = 17, n_name = "PERU",           n_regionkey = 1},
    {n_nationkey = 18, n_name = "CHINA",          n_regionkey = 2},
    {n_nationkey = 19, n_name = "ROMANIA",        n_regionkey = 3},
    {n_nationkey = 20, n_name = "SAUDI ARABIA",   n_regionkey = 4},
    {n_nationkey = 21, n_name = "VIETNAM",        n_regionkey = 2},
    {n_nationkey = 22, n_name = "RUSSIA",         n_regionkey = 3},
    {n_nationkey = 23, n_name = "UNITED KINGDOM", n_regionkey = 3},
    {n_nationkey = 24, n_name = "UNITED STATES",  n_regionkey = 1}
  ]

  fun genTpch (scale : int) : tpch_data =
    let
      val sc = Int.max (1, scale)
      val nSuppliers = 40 * sc
      val nCustomers = 150 * sc
      val nParts = 100 * sc
      val nOrders = 600 * sc
      val segments = Vector.fromList ["BUILDING", "AUTOMOBILE", "MACHINERY", "HOUSEHOLD", "FURNITURE"]
      val colors = Vector.fromList ["green", "blue", "red", "silver", "ivory", "coral"]
      val types = Vector.fromList ["STANDARD ANODIZED TIN", "SMALL BURNISHED STEEL", "LARGE POLISHED BRASS"]
      val g0 = Random.fromSeed 0wx5450434800000001
      val (gSup, g1) = Random.split g0
      val (gCust, g2) = Random.split g1
      val (gPart, g3) = Random.split g2
      val (gPs, g4) = Random.split g3
      val (gOrd, _) = Random.split g4

      fun pad4 n =
        let val s = Int.toString n
        in if String.size s = 1 then "000" ^ s
           else if String.size s = 2 then "00" ^ s
           else if String.size s = 3 then "0" ^ s
           else s
        end

      fun buildSuppliers (i, g, acc) =
        if i > nSuppliers then List.rev acc
        else
          let
            val (nat, g') =
              if i <= 6 then (20, g) (* Guarantee SAUDI ARABIA suppliers for Q21 *)
              else Random.int (0, 24) g
            val (balR, g'') = Random.real g'
            val bal = round2 (~500.0 + balR * 10500.0)
            val s = {
              s_suppkey = i,
              s_name = "Supplier#" ^ pad4 i,
              s_nationkey = nat,
              s_acctbal = bal
            }
          in
            buildSuppliers (i + 1, g'', s :: acc)
          end

      fun buildCustomers (i, g, acc) =
        if i > nCustomers then List.rev acc
        else
          let
            val (nat, g') = Random.int (0, 24) g
            val (segIdx, g'') = Random.int (0, 4) g'
            val (balR, g''') = Random.real g''
            val c = {
              c_custkey = i,
              c_name = "Customer#" ^ pad4 i,
              c_nationkey = nat,
              c_mktsegment = Vector.sub (segments, segIdx),
              c_acctbal = round2 (~200.0 + balR * 9800.0)
            }
          in
            buildCustomers (i + 1, g''', c :: acc)
          end

      fun buildParts (i, g, acc) =
        if i > nParts then List.rev acc
        else
          let
            val (colIdx, g') = Random.int (0, 5) g
            val (tyIdx, g'') = Random.int (0, 2) g'
            val (sz, g''') = Random.int (1, 50) g''
            val price = round2 (900.0 + Real.fromInt i * 1.5)
            val p = {
              p_partkey = i,
              p_name = "almond " ^ Vector.sub (colors, colIdx) ^ " part-" ^ Int.toString i,
              p_type = Vector.sub (types, tyIdx),
              p_size = sz,
              p_retailprice = price
            }
          in
            buildParts (i + 1, g''', p :: acc)
          end

      fun buildPartSupps (p, g, acc) =
        if p > nParts then List.rev acc
        else
          let
            fun addForOffset (k, gCur, curAcc) =
              if k >= 4 then (gCur, curAcc)
              else
                let
                  val sKey = ((p + k * 7 - 1) mod nSuppliers) + 1
                  val (qty, g') = Random.int (10, 9999) gCur
                  val (costR, g'') = Random.real g'
                  val ps = {
                    ps_partkey = p,
                    ps_suppkey = sKey,
                    ps_availqty = qty,
                    ps_supplycost = round2 (10.0 + costR * 490.0)
                  }
                in
                  addForOffset (k + 1, g'', ps :: curAcc)
                end
            val (gNext, acc') = addForOffset (0, g, acc)
          in
            buildPartSupps (p + 1, gNext, acc')
          end

      val psVec = Vector.fromList (buildPartSupps (1, gPs, []))
      val suppliers = buildSuppliers (1, gSup, [])
      val supVec = Vector.fromList suppliers
      val customers = buildCustomers (1, gCust, [])
      val custVec = Vector.fromList customers
      val parts = buildParts (1, gPart, [])

      val baseDate = ymd (1992, 1, 1)
      val q1Cutoff = ymd (1995, 6, 17)
      val lateCutoff = ymd (1998, 9, 2)

      fun buildOrdersAndLines (oIdx, g, oAcc, lAcc) =
        if oIdx > nOrders then (List.rev oAcc, List.rev lAcc)
        else
          let
            val (cIdx0, g1) = Random.int (0, nCustomers - 1) g
            val cust = Vector.sub (custVec, cIdx0)
            val (dayOff, g2) = Random.int (0, 2350) g1
            val oDate = CivilDate.addDays (baseDate, dayOff)
            val (prio, g3) = Random.int (0, 2) g2
            val (nLines, g4) = Random.int (2, 4) g3
            val oStatus =
              if oIdx mod 3 = 0 then "F"
              else if oIdx mod 3 = 1 then "O"
              else "P"
            fun mkLines (ln, gL, totalAmt, linesCur) =
              if ln > nLines then (gL, totalAmt, linesCur)
              else
                let
                  val (pIdx0, ga) = Random.int (0, nParts - 1) gL
                  val psIdx = pIdx0 * 4 + ((ln + oIdx) mod 4)
                  val ps = Vector.sub (psVec, psIdx)
                  (* Ensure some Saudi suppliers on F orders for Q21 *)
                  val sKey =
                    if oStatus = "F" andalso ln = 1 andalso oIdx mod 9 = 0 then
                      ((oIdx div 9) mod 6) + 1
                    else
                      #ps_suppkey ps
                  val pKey = #ps_partkey ps
                  val (qtyI, gb) = Random.int (1, 50) ga
                  val qty = Real.fromInt qtyI
                  val ext = round2 (qty * (900.0 + Real.fromInt pKey * 1.5))
                  val (discI, gc) = Random.int (0, 10) gb
                  val disc = Real.fromInt discI / 100.0
                  val (taxI, gd) = Random.int (0, 8) gc
                  val tax = Real.fromInt taxI / 100.0
                  val (shipLag, ge) = Random.int (1, 120) gd
                  val (commitLag, gf) = Random.int (30, 90) ge
                  val shipDate = CivilDate.addDays (oDate, shipLag)
                  val commitDate = CivilDate.addDays (oDate, commitLag)
                  (* For Q21 deterministically make ln=1 late and ln>1 on-time on F orders *)
                  val (recLag, gg) =
                    if oStatus = "F" andalso ln = 1 andalso oIdx mod 9 = 0 then
                      (commitLag + 12, gf)
                    else if oStatus = "F" andalso oIdx mod 9 = 0 then
                      (Int.max (shipLag + 1, commitLag - 2), gf)
                    else
                      let val (rl, gx) = Random.int (1, 30) gf
                      in (shipLag + rl, gx) end
                  val recDate = CivilDate.addDays (oDate, recLag)
                  val retFlag =
                    if CivilDate.compare (shipDate, q1Cutoff) <> GREATER then
                      (if (oIdx + ln) mod 2 = 0 then "R" else "A")
                    else "N"
                  val lineStat =
                    if CivilDate.compare (shipDate, lateCutoff) <> GREATER then "F" else "O"
                  val line = {
                    l_orderkey = oIdx,
                    l_partkey = pKey,
                    l_suppkey = sKey,
                    l_linenumber = ln,
                    l_quantity = qty,
                    l_extendedprice = ext,
                    l_discount = disc,
                    l_tax = tax,
                    l_returnflag = retFlag,
                    l_linestatus = lineStat,
                    l_shipdate = shipDate,
                    l_commitdate = commitDate,
                    l_receiptdate = recDate
                  }
                  val charge = ext * (1.0 - disc) * (1.0 + tax)
                in
                  mkLines (ln + 1, gg, totalAmt + charge, line :: linesCur)
                end
            val (gNext, totalAmt, linesRev) = mkLines (1, g4, 0.0, [])
            (* Also ensure Q5 ASIA matching nation pairs appear regularly *)
            val _ = supVec
            val ord = {
              o_orderkey = oIdx,
              o_custkey = #c_custkey cust,
              o_orderstatus = oStatus,
              o_totalprice = round2 totalAmt,
              o_orderdate = oDate,
              o_shippriority = prio
            }
          in
            buildOrdersAndLines (oIdx + 1, gNext, ord :: oAcc, linesRev @ lAcc)
          end

      val (orders, lineitems) = buildOrdersAndLines (1, gOrd, [], [])
    in
      {
        regions = tpchRegions,
        nations = tpchNations,
        suppliers = suppliers,
        customers = customers,
        parts = parts,
        partsupps = Vector.foldr (op ::) [] psVec,
        orders = orders,
        lineitems = lineitems
      }
    end

  val tpchDefault : tpch_data = genTpch 1

  (* ================================================================ *)
  (* UC3: OLTP Keyed Lookups, Range Scans & Persistent Snapshots      *)
  (* ================================================================ *)

  type oltp_account = {
    accountId : int,
    branch : string,
    tier : int,
    balance : real,
    status : string
  }

  datatype oltp_op =
      OInsert of oltp_account
    | OUpsert of oltp_account
    | ODelete of int

  val uc3Branches = Vector.fromList ["NYC", "LON", "TYO", "SFO", "FRA"]

  val uc3InitialAccounts : oltp_account list =
    let
      fun mk i =
        let
          val (w, _) = splitMixNext (Word64.fromInt (i * 7919 + 17))
          val br = Vector.sub (uc3Branches, i mod 5)
          val tier = (i mod 4) + 1
          val bal = round2 (100.0 + Real.fromInt (Word64.toInt (Word64.mod (w, 0w500000))) / 100.0)
          val st = if i mod 11 = 0 then "HOLD" else "OPEN"
        in
          {accountId = i, branch = br, tier = tier, balance = bal, status = st}
        end
    in
      List.tabulate (2000, fn idx => mk (idx + 1))
    end

  val uc3ProbeKeys : int list =
    List.tabulate (50, fn i => (i * 39 + 1) mod 2000 + 1)
    @ [2001, 2050, 2100, 9999, 10000]

  val uc3RangeBounds : {lo : int, hi : int} = {lo = 500, hi = 575}

  val uc3SecondaryBranch : string = "NYC"

  val uc3IdempotentRow : oltp_account = List.nth (uc3InitialAccounts, 9)

  val uc3ConflictRow : oltp_account = {
    accountId = 10,
    branch = "NYC",
    tier = 1,
    balance = ~999.99,
    status = "FROZEN"
  }

  val uc3Batch : oltp_op list =
    let
      val inserts = List.tabulate (20, fn i =>
        OInsert {
          accountId = 2001 + i,
          branch = Vector.sub (uc3Branches, i mod 5),
          tier = (i mod 4) + 1,
          balance = round2 (500.0 + Real.fromInt i * 25.5),
          status = "OPEN"
        })
      val upserts = List.tabulate (15, fn i =>
        OUpsert {
          accountId = 500 + i * 3,
          branch = "NYC",
          tier = 4,
          balance = round2 (9000.0 + Real.fromInt i * 10.25),
          status = "VIP"
        })
      val deletes = List.tabulate (10, fn i => ODelete (545 + i * 2))
    in
      inserts @ upserts @ deletes
    end

  (* ================================================================ *)
  (* UC4: Pandas Messy ETL, Reshaping & Missing Data                  *)
  (* ================================================================ *)

  val uc4DirtyCsv : string =
    String.concatWith "\r\n" [
      "id,region,product,amount,note",
      "1,East,Laptop,1200.50,\"Standard order\"",
      "2,North,Phone,NA,\"Missing \"\"amount\"\" token\"",
      "3,\"East\",Laptop,1200.50,\"Standard order\"",
      "4,South,Tablet,NULL,\"Pending\"",
      "5,West,Laptop,NaN,\"Corrupt float\"",
      "6,East,Phone,650.00,",
      "7,North,Phone,720.00,\"Rush\nship\"",
      "8,South,Tablet,410.00,\"Ok\"",
      "9,West,Laptop,1350.00,\"VIP\"",
      "10,North,Tablet,,\"Blank amount\"",
      "11,East,Tablet,430.00,\"Ok\"",
      "12,South,Phone,680.00,\"Ok\"",
      "13,West,Phone,NULL,\"Drop if null\"",
      "14,East,Laptop,1250.00,\"Second batch\""
    ]

  type uc4_pivot_row = {region : string, product : string, sales : real}

  val uc4StaticPivotRows : uc4_pivot_row list = [
    {region = "East",  product = "Laptop", sales = 2450.50},
    {region = "East",  product = "Phone",  sales = 650.00},
    {region = "East",  product = "Tablet", sales = 430.00},
    {region = "North", product = "Laptop", sales = 980.00},
    {region = "North", product = "Phone",  sales = 720.00},
    {region = "North", product = "Tablet", sales = 510.00},
    {region = "South", product = "Laptop", sales = 1100.00},
    {region = "South", product = "Phone",  sales = 680.00},
    {region = "South", product = "Tablet", sales = 410.00},
    {region = "West",  product = "Laptop", sales = 1350.00},
    {region = "West",  product = "Phone",  sales = 590.00},
    {region = "West",  product = "Tablet", sales = 470.00}
  ]

  type uc4_dyn_pivot_row = {date : string, ticker : string, close : real}

  val uc4DynamicPivotRows : uc4_dyn_pivot_row list = [
    {date = "2025-01-02", ticker = "AAPL", close = 243.85},
    {date = "2025-01-02", ticker = "MSFT", close = 418.58},
    {date = "2025-01-02", ticker = "NVDA", close = 138.31},
    {date = "2025-01-03", ticker = "AAPL", close = 243.36},
    {date = "2025-01-03", ticker = "MSFT", close = 423.35},
    {date = "2025-01-03", ticker = "NVDA", close = 144.47},
    {date = "2025-01-06", ticker = "AAPL", close = 245.00},
    {date = "2025-01-06", ticker = "MSFT", close = 427.85},
    {date = "2025-01-06", ticker = "TSLA", close = 411.05}
  ]

  type uc4_nested_row = {itemId : int, title : string, tags : string list}

  val uc4NestedTagRows : uc4_nested_row list = [
    {itemId = 1, title = "Compiler",  tags = ["ml", "ir", "jit"]},
    {itemId = 2, title = "Database",  tags = ["sql", "storage"]},
    {itemId = 3, title = "EmptyTags", tags = []},
    {itemId = 4, title = "Plotting",  tags = ["svg", "png", "calendar"]}
  ]

  (* ================================================================ *)
  (* UC5: Financial & Calendar Time Series (NYSE + PlotCalendar)      *)
  (* ================================================================ *)

  type uc5_quote = {quoteId : int, symbol : string, tsMs : int, bidPx : real, askPx : real}
  type uc5_trade = {tradeId : int, symbol : string, tsMs : int, tradePx : real, qty : int}
  type uc5_tick_bar = {symbol : string, date : CivilDate.t, seq : int, price : real, volume : real}

  val uc5Symbols : string list = ["AAPL", "MSFT"]
  val uc5AsofToleranceMs : int = 5

  val uc5BusinessDays : CivilDate.t list =
    BusinessCalendar.businessDaysInRange {
      calendar = BusinessCalendar.usNyse,
      range = DateRange.closed (ymd (2025, 1, 2), ymd (2025, 3, 31)),
      maxDays = 100
    }

  val uc5Quotes : uc5_quote list =
    let
      fun mkSym (sym, basePx, seedOff) =
        List.tabulate (60, fn i =>
          let
            val ts = if i < 5 then i * 20 else 100 + (i - 5) * 4
            val wave = Math.sin (0.3 * Real.fromInt (i + seedOff))
            val bid = round2 (basePx + 0.05 * Real.fromInt i + 0.4 * wave)
          in
            {
              quoteId = seedOff * 100 + i + 1,
              symbol = sym,
              tsMs = ts,
              bidPx = bid,
              askPx = round2 (bid + 0.04)
            }
          end)
    in
      mkSym ("AAPL", 240.0, 1) @ mkSym ("MSFT", 415.0, 2)
    end

  val uc5Trades : uc5_trade list =
    let
      fun mkSym (sym, basePx, seedOff) =
        List.tabulate (30, fn i =>
          let
            (* First 3 trades fall > 5ms after ts=0/20/40 quotes or before any quote to test tolerance *)
            val ts =
              if i = 0 then 500 (* well beyond 5ms of quotes up to 316ms *)
              else if i = 1 then 12 (* 12ms after quote at 0ms -> > 5ms tolerance -> NULL *)
              else 102 + (i - 2) * 7
            val px = round2 (basePx + 0.06 * Real.fromInt i + 0.25 * Math.cos (0.4 * Real.fromInt i))
          in
            {
              tradeId = seedOff * 100 + i + 1,
              symbol = sym,
              tsMs = ts,
              tradePx = px,
              qty = 100 + (i mod 5) * 50
            }
          end)
    in
      mkSym ("AAPL", 240.02, 1) @ mkSym ("MSFT", 415.03, 2)
    end

  val uc5IntradayBars : uc5_tick_bar list =
    let
      val nDays = List.length uc5BusinessDays
      fun buildFor (sym, basePx, seedW) =
        let
          fun loopDays ([], _, _, acc) = List.rev acc
            | loopDays (d :: ds, di, g, acc) =
                let
                  val drift = 0.28 * Real.fromInt di + 3.2 * Math.sin (0.18 * Real.fromInt di)
                  fun mkIntraday (seq, gCur, curAcc) =
                    if seq > 4 then (gCur, curAcc)
                    else
                      let
                        val (u, g') = Random.real gCur
                        val (vR, g'') = Random.int (1000, 9500) g'
                        val shock = (u - 0.5) * 2.4
                        val px = round2 (basePx + drift + shock)
                        val row = {
                          symbol = sym,
                          date = d,
                          seq = seq,
                          price = px,
                          volume = Real.fromInt vR
                        }
                      in
                        mkIntraday (seq + 1, g'', row :: curAcc)
                      end
                  val (gNext, acc') = mkIntraday (1, g, acc)
                in
                  loopDays (ds, di + 1, gNext, acc')
                end
        in
          loopDays (uc5BusinessDays, 0, Random.fromSeed seedW, [])
        end
    in
      let val _ = nDays
      in buildFor ("AAPL", 240.0, 0wx50500001) @ buildFor ("MSFT", 415.0, 0wx50500002) end
    end

  fun writeBinaryFile (path : string, bytes : Word8Vector.vector) : unit =
    let
      val out = BinIO.openOut path
    in
      (BinIO.output (out, bytes);
       BinIO.closeOut out)
      handle e => (BinIO.closeOut out handle _ => (); raise e)
    end

  fun renderUc5Chart (outPath : string)
                     ({dates, closes, sma20, vol20} : {
                        dates : CivilDate.t list,
                        closes : real list,
                        sma20 : real list,
                        vol20 : real list
                      }) : string =
    let
      val nDates = List.length dates
      val () =
        if nDates = 0 then raise Fail "UcData.renderUc5Chart: empty dates list"
        else if List.length closes <> nDates then
          raise Fail "UcData.renderUc5Chart: closes length <> dates length"
        else ()
      fun alignSeries (xs : real list) : real CalendarSeries.timed vector =
        let
          val m = List.length xs
          val ds =
            if m = nDates then dates
            else if m < nDates then List.drop (dates, nDates - m)
            else raise Fail "UcData.renderUc5Chart: series longer than dates"
          val pairs = ListPair.zip (ds, xs)
          val finite = List.filter (fn (_, v) => Real.isFinite v) pairs
        in
          Vector.fromList (List.map (fn (d, v) => {date = d, value = v}) finite)
        end
      val closeVec = alignSeries closes
      val smaVec = alignSeries sma20
      val volVec = alignSeries vol20
      val dFirst = List.hd dates
      val dLast = List.nth (dates, nDates - 1)
      val ax = PlotCalendar.businessDayAxis {
        calendar = BusinessCalendar.usNyse,
        locale = CalendarFormat.enUsLocale,
        first = dFirst,
        last = dLast,
        targetTicks = 6
      }
      val closeLayer =
        Plot.withLabel "Close"
          (Plot.withColor (Color.fromRgb8 (28, 92, 180))
            (Plot.withLineWidth 1.7 (PlotCalendar.businessSeries2d ax closeVec)))
      val smaLayer =
        Plot.withLabel "SMA-20"
          (Plot.withColor (Color.fromRgb8 (215, 95, 20))
            (Plot.withDash [5.0, 3.0]
              (Plot.withLineWidth 1.5 (PlotCalendar.businessSeries2d ax smaVec))))
      val priceLayers =
        if Vector.length smaVec > 0 then [closeLayer, smaLayer] else [closeLayer]
      val pricePanel =
        PlotCalendar.applyBusinessDayXAxis ax
          (Plot.withSizePt (520.0, 230.0)
            (Plot.withTitle "UC5 NYSE Business-Day Close & 20-Day SMA"
              (Plot.withYLabel "Price ($)"
                (Plot.withLegend Plot.LegendTopLeft (Plot.plot2d priceLayers)))))
      val volPanel =
        PlotCalendar.applyBusinessDayXAxis ax
          (Plot.withSizePt (520.0, 150.0)
            (Plot.withTitle "20-Day Rolling Volatility"
              (Plot.withYLabel "Std Dev ($)"
                (Plot.plot2d [
                  Plot.withLabel "Vol-20"
                    (Plot.withColor (Color.fromRgb8 (175, 45, 55))
                      (Plot.withLineWidth 1.4 (PlotCalendar.businessSeries2d ax volVec)))
                ]))))
      val fig =
        if Vector.length volVec > 0 then
          Plot.col 10.0 [Plot.single pricePanel, Plot.single volPanel]
        else
          Plot.single pricePanel
      val book = FontBook.default ()
      val () = ensureParentDir outPath
      val isPng =
        String.size outPath >= 4 andalso
        String.substring (outPath, String.size outPath - 4, 4) = ".png"
    in
      if isPng then
        let
          val img = Plot.toImage (book, {dpi = 120.0}) fig
          val pngBytes = Png.encode img
        in
          writeBinaryFile (outPath, pngBytes);
          outPath
        end
      else
        let
          val scene = Plot.toDraw book fig
          val svgDoc = SvgDraw.fromDraw scene
        in
          Svg.writeFile Svg.defaultWriteConfig (outPath, svgDoc);
          outPath
        end
    end

  (* ================================================================ *)
  (* UC6: Cyclic Multi-Way Graph Patterns & Datalog Fixpoint          *)
  (* ================================================================ *)

  type uc6_edge = {src : int, dst : int}
  type uc6_bom_edge = {parent : int, child : int, qty : int}

  (* Skewed undirected-symmetric + self-loop graph:
     - Hub 0 connected bidirectionally to 1..20 (star)
     - Chain 1..15 connected bidirectionally (creates hub triangles 0-i-(i+1))
     - 4-clique on {10, 11, 12, 13}
     - 4-clique on {20, 21, 22, 23}
     - Extra diamond 30 -> {31, 32} -> 33 and undirected diamond on {30..33}
     - Self-loops (0, 0), (10, 10) *)
  val uc6GraphEdges : uc6_edge list =
    let
      fun bidir (u, v) = [{src = u, dst = v}, {src = v, dst = u}]
      val star = List.concat (List.tabulate (20, fn i => bidir (0, i + 1)))
      val chain = List.concat (List.tabulate (14, fn i => bidir (i + 1, i + 2)))
      fun clique4 (a, b, c, d) =
        bidir (a, b) @ bidir (a, c) @ bidir (a, d)
        @ bidir (b, c) @ bidir (b, d) @ bidir (c, d)
      val c1 = clique4 (10, 11, 12, 13)
      val c2 = clique4 (20, 21, 22, 23)
      val diam = [
        {src = 30, dst = 31}, {src = 30, dst = 32},
        {src = 31, dst = 33}, {src = 32, dst = 33},
        {src = 40, dst = 41}, {src = 40, dst = 42},
        {src = 41, dst = 43}, {src = 42, dst = 43},
        {src = 0, dst = 0}, {src = 10, dst = 10}
      ]
      val raw = star @ chain @ c1 @ c2 @ diam
      (* Deduplicate deterministically *)
      fun cmpE (a : uc6_edge, b : uc6_edge) =
        case Int.compare (#src a, #src b) of
          EQUAL => Int.compare (#dst a, #dst b)
        | ord => ord
      val sorted = ListSort.sort cmpE raw
      fun dedup ([], acc) = List.rev acc
        | dedup ([x], acc) = List.rev (x :: acc)
        | dedup (x :: (y :: rest), acc) =
            if #src x = #src y andalso #dst x = #dst y then dedup (y :: rest, acc)
            else dedup (y :: rest, x :: acc)
    in
      dedup (sorted, [])
    end

  val uc6BomEdges : uc6_bom_edge list = [
    {parent = 1, child = 2, qty = 2},
    {parent = 1, child = 3, qty = 1},
    {parent = 2, child = 4, qty = 4},
    {parent = 2, child = 5, qty = 2},
    {parent = 3, child = 5, qty = 3},
    {parent = 3, child = 6, qty = 1},
    {parent = 4, child = 7, qty = 5},
    {parent = 5, child = 7, qty = 2},
    {parent = 5, child = 8, qty = 6},
    {parent = 6, child = 8, qty = 4},
    {parent = 7, child = 9, qty = 1},
    {parent = 8, child = 9, qty = 2},
    {parent = 9, child = 10, qty = 3},
    {parent = 10, child = 11, qty = 1},
    {parent = 10, child = 12, qty = 2}
  ]

  (* ================================================================ *)
  (* UC7: Streaming IVM (10,000 base orders + 50 x 20 delta batches)   *)
  (* ================================================================ *)

  type uc7_customer = {custId : int, segment : string, region : string, active : bool}
  type uc7_order = {orderId : int, custId : int, amount : real, priority : int}
  type uc7_delta = {sign : int, order : uc7_order} (* sign = 1 insert, ~1 delete *)
  type uc7_batch = {batchId : int, orderDeltas : uc7_delta list}

  val uc7Segments = Vector.fromList ["ENT", "SMB", "GOV", "EDU"]
  val uc7Regions = Vector.fromList ["AMER", "EMEA", "APAC"]

  val uc7Customers : uc7_customer list =
    List.tabulate (500, fn idx =>
      let
        val cid = idx + 1
      in
        {
          custId = cid,
          segment = Vector.sub (uc7Segments, idx mod 4),
          region = Vector.sub (uc7Regions, idx mod 3),
          active = (idx mod 5 <> 0)
        }
      end)

  val uc7Orders : uc7_order list =
    List.tabulate (10000, fn idx =>
      let
        val oid = idx + 1
        val (w, _) = splitMixNext (Word64.fromInt (oid * 2654435761))
        val cid = (Word64.toInt (Word64.mod (w, 0w500))) + 1
        val amt = round2 (25.0 + Real.fromInt (Word64.toInt (Word64.mod (Word64.>> (w, 0w12), 0w20000))) / 100.0)
        val prio = Word64.toInt (Word64.mod (Word64.>> (w, 0w28), 0w4)) + 1
      in
        {orderId = oid, custId = cid, amount = amt, priority = prio}
      end)

  val uc7Batches : uc7_batch list =
    let
      val ordVec = Vector.fromList uc7Orders
      fun mkBatch b =
        let
          (* Each batch has 10 fresh inserts and 10 deletes of distinct existing orders *)
          val ins = List.tabulate (10, fn k =>
            let
              val oid = 10001 + (b - 1) * 10 + k
              val (w, _) = splitMixNext (Word64.fromInt (oid * 97 + b))
              val cid = (Word64.toInt (Word64.mod (w, 0w500))) + 1
              val amt = round2 (40.0 + Real.fromInt (Word64.toInt (Word64.mod (Word64.>> (w, 0w8), 0w15000))) / 100.0)
              val prio = ((b + k) mod 4) + 1
            in
              {sign = 1, order = {orderId = oid, custId = cid, amount = amt, priority = prio}}
            end)
          val dels = List.tabulate (10, fn k =>
            let
              val delIdx = (b - 1) * 10 + k
              val existing = Vector.sub (ordVec, delIdx)
            in
              {sign = ~1, order = existing}
            end)
        in
          {batchId = b, orderDeltas = ins @ dels}
        end
    in
      List.tabulate (50, fn i => mkBatch (i + 1))
    end

  (* ================================================================ *)
  (* UC8: Arbitrary SML '97 Domain Columns                            *)
  (* ================================================================ *)

  datatype credit_rating = AAA | AA | A | BBB | Junk

  fun creditRatingRank (r : credit_rating) : int =
    case r of
      AAA => 0
    | AA => 1
    | A => 2
    | BBB => 3
    | Junk => 4

  fun creditRatingToString (r : credit_rating) : string =
    case r of
      AAA => "AAA"
    | AA => "AA"
    | A => "A"
    | BBB => "BBB"
    | Junk => "Junk"

  val creditRatingOrdHash : credit_rating OrdHash.t = {
    compare = fn (a, b) => Int.compare (creditRatingRank a, creditRatingRank b),
    hash = fn r => Word.fromInt (creditRatingRank r + 17),
    show = creditRatingToString
  }

  val (uc8Sig, uc8SortVal, uc8SymLow, uc8SymMed, uc8SymHigh, uc8SymCap, uc8SymPair) =
    let
      val (s0, valSort) = Signature.addSort (Signature.empty, "Val")
      val (s1, low) = Signature.addSymbol (s0, {
        name = "low", argSorts = [], resultSort = valSort, props = [], syntax = NONE
      })
      val (s2, med) = Signature.addSymbol (s1, {
        name = "med", argSorts = [], resultSort = valSort, props = [], syntax = NONE
      })
      val (s3, high) = Signature.addSymbol (s2, {
        name = "high", argSorts = [], resultSort = valSort, props = [], syntax = NONE
      })
      val (s4, cap) = Signature.addSymbol (s3, {
        name = "cap", argSorts = [valSort], resultSort = valSort, props = [], syntax = NONE
      })
      val (s5, pairSym) = Signature.addSymbol (s4, {
        name = "pair", argSorts = [valSort, valSort], resultSort = valSort, props = [], syntax = NONE
      })
    in
      (s5, valSort, low, med, high, cap, pairSym)
    end

  fun showTerm (tm : Term.t) : string =
    case tm of
      Term.Var {name, index, ...} =>
        if index = 0 then name else name ^ "_" ^ Int.toString index
    | Term.App (sym, args) =>
        let
          val nm = #name (Signature.symbolInfo (uc8Sig, sym))
        in
          case args of
            [] => nm
          | _ => nm ^ "(" ^ String.concatWith "," (List.map showTerm args) ^ ")"
        end

  fun hashTerm (tm : Term.t) : word =
    case tm of
      Term.Var {name, index, ...} =>
        Word.xorb (0w101, Word.+ (#hash OrdHash.string name, Word.fromInt index * 0w31))
    | Term.App (sym, args) =>
        let
          val nm = #name (Signature.symbolInfo (uc8Sig, sym))
          val h0 = Word.xorb (0w211, #hash OrdHash.string nm)
        in
          List.foldl (fn (a, acc) => Word.+ (acc * 0w131, hashTerm a)) h0 args
        end

  val termOrdHash : Term.t OrdHash.t = {
    compare = Term.compare,
    hash = hashTerm,
    show = showTerm
  }

  fun showRealBall (b : RealBall.t) : string =
    RealBall.toString {digits = 6, mode = RealBall.FmtBall} b

  fun showRealInf (x : RealInf.t) : string =
    RealInf.toStringAt (8, x)

  type uc8_instrument = {
    instId : int,
    rating : credit_rating,
    weight : Rational.t,
    spreadInf : RealInf.t,
    spreadBall : RealBall.t,
    maturity : CivilDate.t,
    ruleTerm : Term.t
  }

  type uc8_rating_meta = {
    rating : credit_rating,
    maxRiskWeight : Rational.t,
    investmentGrade : bool
  }

  val uc8RatingMeta : uc8_rating_meta list = [
    {rating = AAA,  maxRiskWeight = Rational.make (IntInf.fromInt 1, IntInf.fromInt 5),  investmentGrade = true},
    {rating = AA,   maxRiskWeight = Rational.make (IntInf.fromInt 1, IntInf.fromInt 4),  investmentGrade = true},
    {rating = A,    maxRiskWeight = Rational.make (IntInf.fromInt 1, IntInf.fromInt 2),  investmentGrade = true},
    {rating = BBB,  maxRiskWeight = Rational.make (IntInf.fromInt 3, IntInf.fromInt 4),  investmentGrade = true},
    {rating = Junk, maxRiskWeight = Rational.make (IntInf.fromInt 1, IntInf.fromInt 1),  investmentGrade = false}
  ]

  val uc8Instruments : uc8_instrument list =
    let
      val ratings = Vector.fromList [AAA, AA, A, BBB, Junk]
      val baseDate = ymd (2026, 6, 15)
      val xVar = Term.Var (Term.mkVar ("x", uc8SortVal))
      val cLow = Term.mkConst uc8SymLow
      val cMed = Term.mkConst uc8SymMed
      val cHigh = Term.mkConst uc8SymHigh
      val terms = Vector.fromList [
        Term.App (uc8SymCap, [cLow]),
        Term.App (uc8SymCap, [cMed]),
        Term.App (uc8SymPair, [cLow, cMed]),
        Term.App (uc8SymPair, [cMed, cHigh]),
        Term.App (uc8SymPair, [xVar, cHigh])
      ]
    in
      List.tabulate (15, fn i =>
        let
          val id = i + 1
          val rat = Vector.sub (ratings, i mod 5)
          val w = Rational.make (IntInf.fromInt (i + 1), IntInf.fromInt 20)
          val infV = RealInf.+ (RealInf.fromRational w, RealInf./ (RealInf.pi, RealInf.fromInt 1000))
          val ballV = RealInf.approxBall 53 infV
          val mat = CivilDate.addDays (baseDate, i * 90)
          val tm = Vector.sub (terms, i mod 5)
        in
          {
            instId = id,
            rating = rat,
            weight = w,
            spreadInf = infV,
            spreadBall = ballV,
            maturity = mat,
            ruleTerm = tm
          }
        end)
    end

  (* ================================================================ *)
  (* UC10: FD Preservation & BCNF/3NF Pipeline                        *)
  (* ================================================================ *)

  type uc10_row = {
    zip : string,
    city : string,
    state : string,
    dept : string,
    empId : int,
    salary : real,
    course : string,
    room : string,
    slot : string
  }

  val uc10Attrs : string list = [
    "zip", "city", "state", "dept", "empId", "salary", "course", "room", "slot"
  ]

  val uc10TargetFds : FdSet.t =
    FdSet.fromList [
      {lhs = FdSet.setFromList ["zip"], rhs = FdSet.setFromList ["city", "state"]},
      {lhs = FdSet.setFromList ["dept", "empId"], rhs = FdSet.setFromList ["salary"]},
      {lhs = FdSet.setFromList ["course", "room"], rhs = FdSet.setFromList ["slot"]}
    ]

  val uc10ValidRows : uc10_row list = [
    {zip = "10001", city = "NewYork", state = "NY", dept = "Eng", empId = 1, salary = 140000.0, course = "CS101", room = "R1", slot = "Mon9"},
    {zip = "10001", city = "NewYork", state = "NY", dept = "Eng", empId = 2, salary = 120000.0, course = "CS101", room = "R2", slot = "Tue10"},
    {zip = "94107", city = "SanFran", state = "CA", dept = "Eng", empId = 1, salary = 140000.0, course = "CS102", room = "R1", slot = "Wed11"},
    {zip = "94107", city = "SanFran", state = "CA", dept = "Res", empId = 1, salary = 150000.0, course = "CS101", room = "R1", slot = "Mon9"},
    {zip = "02139", city = "Cambridge", state = "MA", dept = "Res", empId = 3, salary = 135000.0, course = "CS201", room = "R3", slot = "Thu14"},
    {zip = "02139", city = "Cambridge", state = "MA", dept = "Sales", empId = 4, salary = 105000.0, course = "CS201", room = "R3", slot = "Thu14"},
    {zip = "98101", city = "Seattle", state = "WA", dept = "Eng", empId = 5, salary = 130000.0, course = "CS102", room = "R2", slot = "Fri9"},
    {zip = "98101", city = "Seattle", state = "WA", dept = "Ops", empId = 6, salary = 95000.0,  course = "CS301", room = "R4", slot = "Mon15"}
  ]

  val uc10ViolatingRows : uc10_row list =
    uc10ValidRows @ [
      {zip = "10001", city = "Boston", state = "MA", dept = "Eng", empId = 7, salary = 110000.0, course = "CS101", room = "R1", slot = "Mon9"}
    ]

  fun uc10GetAttr (r : uc10_row, a : string) : string =
    case a of
      "zip" => #zip r
    | "city" => #city r
    | "state" => #state r
    | "dept" => #dept r
    | "empId" => Int.toString (#empId r)
    | "salary" => Real.toString (#salary r)
    | "course" => #course r
    | "room" => #room r
    | "slot" => #slot r
    | _ => ""

  (* ================================================================ *)
  (* UC12: SQLite Round-Trip (UC12a) & 100k Pushdown DB (UC12b)       *)
  (* ================================================================ *)

  type uc12a_row = {id : int, bucket : int, code : string, valReal : real}

  fun uc12aDataset (n : int) : uc12a_row list =
    let
      val codes = Vector.fromList ["ALPHA", "BETA", "GAMMA", "DELTA", "EPSILON"]
      fun mk i =
        let
          val id = i + 1
          val b = i mod 20
          val c = Vector.sub (codes, i mod 5)
          val v = round2 (10.0 + Real.fromInt ((i * 37) mod 1000) * 0.25)
        in
          {id = id, bucket = b, code = c, valReal = v}
        end
    in
      List.tabulate (n, mk)
    end

  fun buildUc12bDb (dbPath : string) : {dbPath : string, nFacts : int, nDims : int} =
    let
      val nDims = 500
      val nFacts = 100000
      val cats = Vector.fromList ["Hardware", "Software", "Services", "Cloud"]
      val tags = Vector.fromList ["A", "B", "C", "D"]
      fun regionName k =
        let val n = k + 1
        in if n < 10 then "REG-0" ^ Int.toString n else "REG-" ^ Int.toString n end
      val () = ensureParentDir dbPath
      val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())
      val () = Sqlite.withDb dbPath (fn db =>
        Sqlite.withTransaction db SqliteSql.TxImmediate (fn db' =>
          let
            val () = Sqlite.exec (db',
              "CREATE TABLE dims (dim_id INTEGER PRIMARY KEY, region TEXT NOT NULL, dim_cat TEXT NOT NULL, weight REAL NOT NULL)")
            val () = Sqlite.exec (db',
              "CREATE TABLE facts (fact_id INTEGER PRIMARY KEY, dim_id INTEGER NOT NULL, amount REAL NOT NULL, qty INTEGER NOT NULL, tag TEXT NOT NULL)")
            val () = Sqlite.withStmt (db', "INSERT INTO dims VALUES (?, ?, ?, ?)") (fn st =>
              let
                fun insD i =
                  if i > nDims then ()
                  else
                    let
                      val reg = regionName ((i - 1) mod 15)
                      val cat = Vector.sub (cats, (i - 1) mod 4)
                      val w = round2 (0.5 + Real.fromInt ((i * 13) mod 50) * 0.1)
                    in
                      Sqlite.reset st;
                      Sqlite.clearBindings st;
                      Sqlite.bindInt (st, 1, i);
                      Sqlite.bindText (st, 2, reg);
                      Sqlite.bindText (st, 3, cat);
                      Sqlite.bindReal (st, 4, w);
                      ignore (Sqlite.step st);
                      insD (i + 1)
                    end
              in
                insD 1
              end)
            val () = Sqlite.withStmt (db', "INSERT INTO facts VALUES (?, ?, ?, ?, ?)") (fn st =>
              let
                fun insF (i, rng) =
                  if i > nFacts then ()
                  else
                    let
                      val (w1, rng1) = splitMixNext rng
                      val dimId = Word64.toInt (Word64.mod (w1, Word64.fromInt nDims)) + 1
                      val amt = round2 (10.0 + Real.fromInt (Word64.toInt (Word64.mod (Word64.>> (w1, 0w10), 0w19000))) / 100.0)
                      val qty = Word64.toInt (Word64.mod (Word64.>> (w1, 0w26), 0w10)) + 1
                      val tag = Vector.sub (tags, Word64.toInt (Word64.mod (Word64.>> (w1, 0w30), 0w4)))
                    in
                      Sqlite.reset st;
                      Sqlite.clearBindings st;
                      Sqlite.bindInt (st, 1, i);
                      Sqlite.bindInt (st, 2, dimId);
                      Sqlite.bindReal (st, 3, amt);
                      Sqlite.bindInt (st, 4, qty);
                      Sqlite.bindText (st, 5, tag);
                      ignore (Sqlite.step st);
                      insF (i + 1, rng1)
                    end
              in
                insF (1, 0wx12B00001)
              end)
            val () = Sqlite.exec (db', "CREATE INDEX idx_facts_dim_id ON facts(dim_id)")
            val () = Sqlite.exec (db', "CREATE INDEX idx_dims_cat ON dims(dim_cat)")
          in
            ()
          end))
    in
      {dbPath = dbPath, nFacts = nFacts, nDims = nDims}
    end
end
