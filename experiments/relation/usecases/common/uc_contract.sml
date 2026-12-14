(* Canonical workload table naming, expected schemas/ordering contracts,
   runAll bundle types, and cross-variant parity verification helpers (M9A). *)
structure UcContract =
struct
  (* ---- Canonical workload table identifiers ---- *)

  val uc01Ra = "uc01_ra"
  val uc01Semijoin = "uc01_semijoin"
  val uc01Antijoin = "uc01_antijoin"
  val uc01SetOps = "uc01_setops"
  val uc01Divide = "uc01_divide"

  val uc02Q1 = "uc02_q1"
  val uc02Q3 = "uc02_q3"
  val uc02Q5 = "uc02_q5"
  val uc02Q9 = "uc02_q9"
  val uc02Q21 = "uc02_q21"

  val uc03Oltp = "uc03_oltp"
  val uc03Snapshot = "uc03_snapshot"

  val uc04Etl = "uc04_etl"
  val uc04Describe = "uc04_describe"
  val uc04Pivot = "uc04_pivot"
  val uc04Melt = "uc04_melt"
  val uc04Explode = "uc04_explode"

  val uc05Asof = "uc05_asof"
  val uc05Ohlcv = "uc05_ohlcv"
  val uc05Window = "uc05_window"

  val uc06Triangles = "uc06_triangles"
  val uc06Cliques4 = "uc06_4cliques"
  val uc06Diamonds = "uc06_diamonds"
  val uc06Reach = "uc06_reach"

  val uc07Ivm = "uc07_ivm"
  val uc07History = "uc07_history"

  val uc08Domains = "uc08_domains"

  val uc10Fd = "uc10_fd"
  val uc10Bcnf = "uc10_bcnf"

  val uc12aRoundtrip = "uc12a_roundtrip"
  val uc12bPushdown = "uc12b_pushdown"
  val uc12bHybrid = "uc12b_hybrid"

  type table_spec = {
    name : string,
    ordered : bool,
    columns : (string * string) list
  }

  type run_result = {
    variant : string,
    tables : (string * ParityHarness.table) list
  }

  type pushdown_telemetry = {
    variant : string,
    workload : string,
    totalDbRows : int,
    fetchedRows : int,
    pushedDown : bool,
    notes : string
  }

  type variant_report = {
    result : run_result,
    skipped : (string * string) list,
    pushdowns : pushdown_telemetry list
  }

  exception ContractViolation of string

  (* ---- Canonical table specifications ---- *)

  val allSpecs : table_spec list = [
    (* UC1: Classic Relational Algebra & Division (HR / Projects) *)
    {name = uc01Ra, ordered = false,
     columns = [("empId", "int"), ("empName", "string"), ("deptName", "string"), ("totalComp", "real")]},
    {name = uc01Semijoin, ordered = false,
     columns = [("empId", "int"), ("empName", "string")]},
    {name = uc01Antijoin, ordered = false,
     columns = [("empId", "int"), ("empName", "string")]},
    {name = uc01SetOps, ordered = false,
     columns = [("empId", "int"), ("tag", "string")]},
    {name = uc01Divide, ordered = false,
     columns = [("empId", "int"), ("empName", "string")]},

    (* UC2: TPC-H Analytical Subset (Q1, Q3, Q5, Q9, Q21) *)
    {name = uc02Q1, ordered = true,
     columns = [
       ("l_returnflag", "string"), ("l_linestatus", "string"),
       ("sum_qty", "real"), ("sum_base_price", "real"),
       ("sum_disc_price", "real"), ("sum_charge", "real"),
       ("avg_qty", "real"), ("avg_price", "real"),
       ("avg_disc", "real"), ("count_order", "int")
     ]},
    {name = uc02Q3, ordered = true,
     columns = [("l_orderkey", "int"), ("revenue", "real"), ("o_orderdate", "date"), ("o_shippriority", "int")]},
    {name = uc02Q5, ordered = true,
     columns = [("n_name", "string"), ("revenue", "real")]},
    {name = uc02Q9, ordered = true,
     columns = [("nation", "string"), ("o_year", "int"), ("sum_profit", "real")]},
    {name = uc02Q21, ordered = true,
     columns = [("s_name", "string"), ("numwait", "int")]},

    (* UC3: OLTP Keyed Lookups, Range Scans & Snapshots *)
    {name = uc03Oltp, ordered = true,
     columns = [("accountId", "int"), ("branch", "string"), ("tier", "int"), ("balance", "real"), ("status", "string")]},
    {name = uc03Snapshot, ordered = false,
     columns = [("metric", "string"), ("intVal", "int"), ("realVal", "real")]},

    (* UC4: Pandas Messy ETL, Reshaping & Missing Data *)
    {name = uc04Etl, ordered = false,
     columns = [("id", "int"), ("region", "string"), ("product", "string"), ("amount", "real"), ("note", "string")]},
    {name = uc04Describe, ordered = false,
     columns = [("metric", "string"), ("count", "int"), ("mean", "real"), ("std", "real"), ("min", "real"), ("median", "real"), ("max", "real")]},
    {name = uc04Pivot, ordered = false,
     columns = [("region", "string"), ("Laptop", "real"), ("Phone", "real"), ("Tablet", "real")]},
    {name = uc04Melt, ordered = false,
     columns = [("region", "string"), ("product", "string"), ("sales", "real")]},
    {name = uc04Explode, ordered = false,
     columns = [("itemId", "int"), ("tag", "string")]},

    (* UC5: Financial & Calendar Time Series (20-day rolling windows from day index >= 19) *)
    {name = uc05Asof, ordered = true,
     columns = [("tradeId", "int"), ("symbol", "string"), ("tsMs", "int"), ("tradePx", "real"), ("bidPx", "real")]},
    {name = uc05Ohlcv, ordered = true,
     columns = [("symbol", "string"), ("date", "date"), ("open", "real"), ("high", "real"), ("low", "real"), ("close", "real"), ("volume", "real")]},
    {name = uc05Window, ordered = true,
     columns = [
       ("symbol", "string"), ("date", "date"), ("close", "real"),
       ("prevClose", "real"), ("ret", "real"),
       ("sma20", "real"), ("vol20", "real"),
       ("drawdown", "real"), ("rank", "int")
     ]},

    (* UC6: Cyclic Multi-Way Graph Patterns & Datalog *)
    {name = uc06Triangles, ordered = false,
     columns = [("x", "int"), ("y", "int"), ("z", "int")]},
    {name = uc06Cliques4, ordered = false,
     columns = [("a", "int"), ("b", "int"), ("c", "int"), ("d", "int")]},
    {name = uc06Diamonds, ordered = false,
     columns = [("a", "int"), ("b", "int"), ("c", "int"), ("d", "int")]},
    {name = uc06Reach, ordered = false,
     columns = [("src", "int"), ("dst", "int")]},

    (* UC7: Streaming IVM *)
    {name = uc07Ivm, ordered = false,
     columns = [("segment", "string"), ("orderCount", "int"), ("totalAmount", "real")]},
    {name = uc07History, ordered = true,
     columns = [("batchId", "int"), ("rowCount", "int"), ("totalSum", "real")]},

    (* UC8: Arbitrary SML '97 Domain Columns *)
    {name = uc08Domains, ordered = true,
     columns = [
       ("instId", "int"), ("rating", "string"), ("weight", "string"),
       ("spreadBall", "real"), ("maturity", "date"),
       ("termStr", "string"), ("investmentGrade", "bool")
     ]},

    (* UC10: FD Preservation & BCNF/3NF Pipeline *)
    {name = uc10Fd, ordered = false,
     columns = [("checkName", "string"), ("passed", "bool"), ("detail", "string")]},
    {name = uc10Bcnf, ordered = false,
     columns = [
       ("zip", "string"), ("city", "string"), ("state", "string"),
       ("dept", "string"), ("empId", "int"), ("salary", "real")
     ]},

    (* UC12a & UC12b: SQLite Round-Trip & Pushdown *)
    {name = uc12aRoundtrip, ordered = false,
     columns = [("bucket", "int"), ("rowCount", "int"), ("totalVal", "real")]},
    {name = uc12bPushdown, ordered = true,
     columns = [("region", "string"), ("n_facts", "int"), ("total_amt", "real")]},
    {name = uc12bHybrid, ordered = true,
     columns = [("region", "string"), ("n_facts", "int"), ("total_amt", "real")]}
  ]

  val allTableNames : string list = List.map #name allSpecs

  fun findSpec (name : string) : table_spec option =
    List.find (fn s => #name s = name) allSpecs

  fun requireSpec (name : string) : table_spec =
    case findSpec name of
      SOME s => s
    | NONE => raise ContractViolation ("unknown canonical table name: " ^ name)

  fun makeTable {variant : string, workload : string, rows : ParityHarness.cell list list}
                : ParityHarness.table =
    let
      val sp = requireSpec workload
      val raw : ParityHarness.table = {
        variant = variant,
        workload = workload,
        ordered = #ordered sp,
        columns = #columns sp,
        rows = rows
      }
    in
      ParityHarness.canonicalize raw
    end

  fun checkCellType (expectedTy : string, c : ParityHarness.cell) : bool =
    case c of
      ParityHarness.CNull => true
    | ParityHarness.CInt _ => expectedTy = "int" orelse expectedTy = "int64"
    | ParityHarness.CReal _ => expectedTy = "real"
    | ParityHarness.CBool _ => expectedTy = "bool"
    | ParityHarness.CStr _ => expectedTy = "string"
    | ParityHarness.CDate _ => expectedTy = "date"

  fun validateTable (sp : table_spec, tbl : ParityHarness.table) : unit =
    let
      val expCols = #columns sp
      val gotCols = #columns tbl
      val expNames = List.map #1 expCols
      val gotNames = List.map #1 gotCols
      val expTypes = List.map #2 expCols
      fun checkRow (ri, row) =
        if List.length row <> List.length expTypes then
          raise ContractViolation
            ("[" ^ #variant tbl ^ "/" ^ #name sp ^ "] row " ^ Int.toString ri
             ^ " arity " ^ Int.toString (List.length row)
             ^ " <> expected " ^ Int.toString (List.length expTypes))
        else
          let
            fun go (_, [], []) = ()
              | go (ci, ty :: tys, c :: cs) =
                  if checkCellType (ty, c) then go (ci + 1, tys, cs)
                  else
                    raise ContractViolation
                      ("[" ^ #variant tbl ^ "/" ^ #name sp ^ "] row " ^ Int.toString ri
                       ^ " col " ^ Int.toString ci ^ " (" ^ List.nth (expNames, ci)
                       ^ ") expected type " ^ ty ^ ", got " ^ ParityHarness.showCell c)
              | go _ = ()
          in
            go (0, expTypes, row)
          end
      fun checkRows (_, []) = ()
        | checkRows (ri, r :: rs) = (checkRow (ri, r); checkRows (ri + 1, rs))
    in
      if #workload tbl <> #name sp then
        raise ContractViolation
          ("workload name mismatch: expected " ^ #name sp ^ ", got " ^ #workload tbl)
      else if #ordered tbl <> #ordered sp then
        raise ContractViolation
          ("[" ^ #variant tbl ^ "/" ^ #name sp ^ "] ordered flag mismatch: expected "
           ^ Bool.toString (#ordered sp) ^ ", got " ^ Bool.toString (#ordered tbl))
      else if gotNames <> expNames then
        raise ContractViolation
          ("[" ^ #variant tbl ^ "/" ^ #name sp ^ "] column names mismatch: expected ["
           ^ String.concatWith ", " expNames ^ "], got ["
           ^ String.concatWith ", " gotNames ^ "]")
      else
        checkRows (0, #rows tbl)
    end

  fun validateBundle {allowSkipped : string list} ({variant, tables} : run_result) : unit =
    let
      fun isAllowedSkip name = List.exists (fn s => s = name) allowSkipped
      fun findTable name = List.find (fn (k, _) => k = name) tables
      fun checkDuplicate (seen, []) = ()
        | checkDuplicate (seen, (k, tbl) :: rest) =
            if List.exists (fn s => s = k) seen then
              raise ContractViolation ("[" ^ variant ^ "] duplicate table key: " ^ k)
            else
              let
                val sp = requireSpec k
              in
                if #variant tbl <> variant then
                  raise ContractViolation
                    ("[" ^ variant ^ "/" ^ k ^ "] table variant field \""
                     ^ #variant tbl ^ "\" <> bundle variant \"" ^ variant ^ "\"")
                else ();
                validateTable (sp, tbl);
                checkDuplicate (k :: seen, rest)
              end
      val () = checkDuplicate ([], tables)
    in
      List.app (fn sp =>
        case findTable (#name sp) of
          SOME _ => ()
        | NONE =>
            if isAllowedSkip (#name sp) then ()
            else raise ContractViolation ("[" ^ variant ^ "] missing required table: " ^ #name sp))
        allSpecs
    end

  fun assertPairParity (tol : ParityHarness.tol) (a : run_result, b : run_result)
                       : {checked : int, skipped : string list} =
    let
      fun lookup name tables =
        case List.find (fn (k, _) => k = name) tables of
          SOME (_, tbl) => SOME tbl
        | NONE => NONE
      fun step (sp : table_spec, (cnt, sk)) =
        let
          val name = #name sp
        in
          case (lookup name (#tables a), lookup name (#tables b)) of
            (SOME ta, SOME tb) =>
              (validateTable (sp, ta);
               validateTable (sp, tb);
               ParityHarness.assertParity tol [ta, tb];
               (cnt + 1, sk))
          | _ => (cnt, name :: sk)
        end
      val (cnt, sk) = List.foldl step (0, []) allSpecs
    in
      {checked = cnt, skipped = List.rev sk}
    end

  fun assertAllParity (tol : ParityHarness.tol) (bundles : run_result list)
                      : {checkedTables : string list} =
    let
      fun collectFor (name : string) : ParityHarness.table list =
        List.mapPartial (fn b =>
          case List.find (fn (k, _) => k = name) (#tables b) of
            SOME (_, tbl) => SOME tbl
          | NONE => NONE) bundles
      fun checkSpec (sp : table_spec, acc) =
        let
          val name = #name sp
          val tbls = collectFor name
        in
          case tbls of
            [] => acc
          | _ =>
              (List.app (fn tbl => validateTable (sp, tbl)) tbls;
               ParityHarness.assertParity tol tbls;
               name :: acc)
        end
      val checked = List.foldl checkSpec [] allSpecs
    in
      {checkedTables = List.rev checked}
    end
end
