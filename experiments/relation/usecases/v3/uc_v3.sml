(* UC1..UC8, UC10, UC12a, UC12b workloads for V3 (Closed-Universe Columnar
   Ordered-Bag DataFrame + Lazy Optimizer).
   UC8 ("uc08_domains") is explicitly recorded in skipped because V3's
   closed column universe cannot hold custom ADTs / Rational / RealBall / Term. *)
structure UcV3 =
struct
  infix 6 +~ -~
  infix 7 *~ /~
  infix 4 >~ <~ >=~ <=~ =~ <>~
  infixr 3 &&~
  infixr 2 ||~
  infix 0 |>

  structure E = V3.E
  structure A = V3.A

  val op +~ = E.add
  val op -~ = E.sub
  val op *~ = E.mul
  val op /~ = E.divide
  val op >~ = E.gt
  val op <~ = E.lt
  val op >=~ = E.ge
  val op <=~ = E.le
  val op =~ = E.eq
  val op <>~ = E.neq
  val op &&~ = E.andE
  val op ||~ = E.orE
  val !~ = E.notE
  val op |> = V3.pipe

  val variantName : string = "V3"
  val uc5SvgPath : string = "experiments/relation/usecases/out/uc5_v3.svg"
  val uc12bDbPath : string = "/tmp/rune_uc12b_v3.sqlite"

  exception KeyConflict of string

  fun toCanon (workload : string) (df : V3.df) : ParityHarness.table =
    let
      val sp = UcContract.requireSpec workload
      val raw = V3.toCanonical {workload = workload, ordered = #ordered sp} df
      val () = UcContract.validateTable (sp, raw)
      val tbl = UcContract.makeTable {
        variant = variantName,
        workload = workload,
        rows = #rows raw
      }
    in
      UcContract.validateTable (sp, tbl);
      tbl
    end

  fun singleCellInt (df : V3.df, col : string) : int =
    case V3.cell (df, 0, col) of
      V3Col.SInt n => n
    | V3Col.SInt64 n => Int64.toInt n
    | _ => raise Fail ("UcV3: expected int in " ^ col)

  fun singleCellReal (df : V3.df, col : string) : real =
    case V3.cell (df, 0, col) of
      V3Col.SReal r => r
    | V3Col.SInt n => Real.fromInt n
    | V3Col.SInt64 n => Real.fromLargeInt (Int64.toLarge n)
    | _ => raise Fail ("UcV3: expected real in " ^ col)

  (* ================================================================ *)
  (* UC1: Classic Relational Algebra & Division                       *)
  (* ================================================================ *)

  fun runUc1 () : (string * ParityHarness.table) list =
    let
      val deptsDf = V3.fromColumns [
        V3Col.fromIntVec ("deptId", Vector.fromList (List.map #deptId UcData.uc1Depts)),
        V3Col.fromStrVec ("deptName", Vector.fromList (List.map #deptName UcData.uc1Depts)),
        V3Col.fromRealVec ("budget", RealVector.fromList (List.map #budget UcData.uc1Depts))
      ]
      val empsDf = V3.fromColumns [
        V3Col.fromIntVec ("empId", Vector.fromList (List.map #empId UcData.uc1Emps)),
        V3Col.fromStrVec ("empName", Vector.fromList (List.map #empName UcData.uc1Emps)),
        V3Col.fromIntVec ("deptId", Vector.fromList (List.map #deptId UcData.uc1Emps)),
        V3Col.fromRealVec ("salary", RealVector.fromList (List.map #salary UcData.uc1Emps)),
        V3Col.fromBoolVec ("active", Vector.fromList (List.map #active UcData.uc1Emps))
      ]
      val assignDf = V3.fromColumns [
        V3Col.fromIntVec ("empId", Vector.fromList (List.map #empId UcData.uc1Assignments)),
        V3Col.fromIntVec ("projId", Vector.fromList (List.map #projId UcData.uc1Assignments)),
        V3Col.fromIntVec ("hours", Vector.fromList (List.map #hours UcData.uc1Assignments))
      ]
      val engProjDf = V3.fromColumns [
        V3Col.fromIntVec ("projId", Vector.fromList (List.map #projId UcData.uc1EngProjects))
      ]
      val skillADf = V3.fromColumns [
        V3Col.fromIntVec ("empId", Vector.fromList (List.map #empId UcData.uc1SkillTeamA)),
        V3Col.fromStrVec ("tag", Vector.fromList (List.map #tag UcData.uc1SkillTeamA))
      ]
      val skillBDf = V3.fromColumns [
        V3Col.fromIntVec ("empId", Vector.fromList (List.map #empId UcData.uc1SkillTeamB)),
        V3Col.fromStrVec ("tag", Vector.fromList (List.map #tag UcData.uc1SkillTeamB))
      ]

      val raDf =
        V3.lazy empsDf
        |> V3.filter (E.col "active" =~ E.bool true)
        |> V3.join {right = V3.lazy deptsDf, on = ["deptId"], how = V3.Inner}
        |> V3.withColumn ("totalComp", E.col "salary" +~ (E.real 0.01 *~ E.col "budget"))
        |> V3.select ["empId", "empName", "deptName", "totalComp"]
        |> V3.collect

      val semiDf =
        V3.lazy empsDf
        |> V3.join {right = V3.lazy assignDf, on = ["empId"], how = V3.Semi}
        |> V3.select ["empId", "empName"]
        |> V3.collect

      val antiDf =
        V3.lazy empsDf
        |> V3.join {right = V3.lazy assignDf, on = ["empId"], how = V3.Anti}
        |> V3.select ["empId", "empName"]
        |> V3.collect

      val unionSkills = V3.union (V3.lazy skillBDf) (V3.lazy skillADf)
      val interSkills =
        V3.lazy skillADf
        |> V3.join {right = V3.lazy skillBDf, on = ["empId", "tag"], how = V3.Semi}
        |> V3.distinct NONE
      val setOpsDf =
        unionSkills
        |> V3.join {right = interSkills, on = ["empId", "tag"], how = V3.Anti}
        |> V3.collect

      val empProj =
        V3.lazy assignDf
        |> V3.select ["empId", "projId"]
        |> V3.distinct NONE
      val allEmpIds =
        empProj
        |> V3.select ["empId"]
        |> V3.distinct NONE
      val allPairs =
        allEmpIds
        |> V3.joinOn {right = V3.lazy engProjDf, leftOn = [], rightOn = [], how = V3.Cross, suffix = "_r"}
      val missingPairs =
        allPairs
        |> V3.join {right = empProj, on = ["empId", "projId"], how = V3.Anti}
      val divideDf =
        allEmpIds
        |> V3.join {right = missingPairs, on = ["empId"], how = V3.Anti}
        |> V3.join {right = V3.lazy empsDf, on = ["empId"], how = V3.Inner}
        |> V3.select ["empId", "empName"]
        |> V3.collect
    in
      [
        (UcContract.uc01Ra, toCanon UcContract.uc01Ra raDf),
        (UcContract.uc01Semijoin, toCanon UcContract.uc01Semijoin semiDf),
        (UcContract.uc01Antijoin, toCanon UcContract.uc01Antijoin antiDf),
        (UcContract.uc01SetOps, toCanon UcContract.uc01SetOps setOpsDf),
        (UcContract.uc01Divide, toCanon UcContract.uc01Divide divideDf)
      ]
    end

  (* ================================================================ *)
  (* UC2: TPC-H Analytical Subset (Q1, Q3, Q5, Q9, Q21)               *)
  (* ================================================================ *)

  fun runUc2 () : (string * ParityHarness.table) list =
    let
      val d = UcData.tpchDefault
      val p = UcData.tpchParams

      val regionsDf = V3.fromColumns [
        V3Col.fromIntVec ("r_regionkey", Vector.fromList (List.map #r_regionkey (#regions d))),
        V3Col.fromStrVec ("r_name", Vector.fromList (List.map #r_name (#regions d)))
      ]
      val nationsDf = V3.fromColumns [
        V3Col.fromIntVec ("n_nationkey", Vector.fromList (List.map #n_nationkey (#nations d))),
        V3Col.fromStrVec ("n_name", Vector.fromList (List.map #n_name (#nations d))),
        V3Col.fromIntVec ("n_regionkey", Vector.fromList (List.map #n_regionkey (#nations d)))
      ]
      val suppliersDf = V3.fromColumns [
        V3Col.fromIntVec ("s_suppkey", Vector.fromList (List.map #s_suppkey (#suppliers d))),
        V3Col.fromStrVec ("s_name", Vector.fromList (List.map #s_name (#suppliers d))),
        V3Col.fromIntVec ("s_nationkey", Vector.fromList (List.map #s_nationkey (#suppliers d))),
        V3Col.fromRealVec ("s_acctbal", RealVector.fromList (List.map #s_acctbal (#suppliers d)))
      ]
      val customersDf = V3.fromColumns [
        V3Col.fromIntVec ("c_custkey", Vector.fromList (List.map #c_custkey (#customers d))),
        V3Col.fromStrVec ("c_name", Vector.fromList (List.map #c_name (#customers d))),
        V3Col.fromIntVec ("c_nationkey", Vector.fromList (List.map #c_nationkey (#customers d))),
        V3Col.fromStrVec ("c_mktsegment", Vector.fromList (List.map #c_mktsegment (#customers d))),
        V3Col.fromRealVec ("c_acctbal", RealVector.fromList (List.map #c_acctbal (#customers d)))
      ]
      val partsDf = V3.fromColumns [
        V3Col.fromIntVec ("p_partkey", Vector.fromList (List.map #p_partkey (#parts d))),
        V3Col.fromStrVec ("p_name", Vector.fromList (List.map #p_name (#parts d))),
        V3Col.fromStrVec ("p_type", Vector.fromList (List.map #p_type (#parts d))),
        V3Col.fromIntVec ("p_size", Vector.fromList (List.map #p_size (#parts d))),
        V3Col.fromRealVec ("p_retailprice", RealVector.fromList (List.map #p_retailprice (#parts d)))
      ]
      val partsuppsDf = V3.fromColumns [
        V3Col.fromIntVec ("ps_partkey", Vector.fromList (List.map #ps_partkey (#partsupps d))),
        V3Col.fromIntVec ("ps_suppkey", Vector.fromList (List.map #ps_suppkey (#partsupps d))),
        V3Col.fromIntVec ("ps_availqty", Vector.fromList (List.map #ps_availqty (#partsupps d))),
        V3Col.fromRealVec ("ps_supplycost", RealVector.fromList (List.map #ps_supplycost (#partsupps d)))
      ]
      val ordersDf = V3.fromColumns [
        V3Col.fromIntVec ("o_orderkey", Vector.fromList (List.map #o_orderkey (#orders d))),
        V3Col.fromIntVec ("o_custkey", Vector.fromList (List.map #o_custkey (#orders d))),
        V3Col.fromStrVec ("o_orderstatus", Vector.fromList (List.map #o_orderstatus (#orders d))),
        V3Col.fromRealVec ("o_totalprice", RealVector.fromList (List.map #o_totalprice (#orders d))),
        V3Col.fromDateVec ("o_orderdate", Vector.fromList (List.map (CivilDate.toRataDie o #o_orderdate) (#orders d))),
        V3Col.fromIntVec ("o_shippriority", Vector.fromList (List.map #o_shippriority (#orders d)))
      ]
      val lineitemsDf = V3.fromColumns [
        V3Col.fromIntVec ("l_orderkey", Vector.fromList (List.map #l_orderkey (#lineitems d))),
        V3Col.fromIntVec ("l_partkey", Vector.fromList (List.map #l_partkey (#lineitems d))),
        V3Col.fromIntVec ("l_suppkey", Vector.fromList (List.map #l_suppkey (#lineitems d))),
        V3Col.fromIntVec ("l_linenumber", Vector.fromList (List.map #l_linenumber (#lineitems d))),
        V3Col.fromRealVec ("l_quantity", RealVector.fromList (List.map #l_quantity (#lineitems d))),
        V3Col.fromRealVec ("l_extendedprice", RealVector.fromList (List.map #l_extendedprice (#lineitems d))),
        V3Col.fromRealVec ("l_discount", RealVector.fromList (List.map #l_discount (#lineitems d))),
        V3Col.fromRealVec ("l_tax", RealVector.fromList (List.map #l_tax (#lineitems d))),
        V3Col.fromStrVec ("l_returnflag", Vector.fromList (List.map #l_returnflag (#lineitems d))),
        V3Col.fromStrVec ("l_linestatus", Vector.fromList (List.map #l_linestatus (#lineitems d))),
        V3Col.fromDateVec ("l_shipdate", Vector.fromList (List.map (CivilDate.toRataDie o #l_shipdate) (#lineitems d))),
        V3Col.fromDateVec ("l_commitdate", Vector.fromList (List.map (CivilDate.toRataDie o #l_commitdate) (#lineitems d))),
        V3Col.fromDateVec ("l_receiptdate", Vector.fromList (List.map (CivilDate.toRataDie o #l_receiptdate) (#lineitems d)))
      ]

      val discPrice = E.col "l_extendedprice" *~ (E.real 1.0 -~ E.col "l_discount")
      val charge = discPrice *~ (E.real 1.0 +~ E.col "l_tax")

      val q1Df =
        V3.lazy lineitemsDf
        |> V3.filter (E.col "l_shipdate" <=~ E.date (#q1MaxShipDate p))
        |> V3.groupBy ["l_returnflag", "l_linestatus"] [
             A.sum ("sum_qty", E.col "l_quantity"),
             A.sum ("sum_base_price", E.col "l_extendedprice"),
             A.sum ("sum_disc_price", discPrice),
             A.sum ("sum_charge", charge),
             A.mean ("avg_qty", E.col "l_quantity"),
             A.mean ("avg_price", E.col "l_extendedprice"),
             A.mean ("avg_disc", E.col "l_discount"),
             A.count "count_order"
           ]
        |> V3.sort [("l_returnflag", V3.Asc), ("l_linestatus", V3.Asc)]
        |> V3.collect

      val q3Df =
        (V3.lazy customersDf |> V3.filter (E.col "c_mktsegment" =~ E.str (#q3Segment p)))
        |> V3.joinOn {
             right = V3.lazy ordersDf |> V3.filter (E.col "o_orderdate" <~ E.date (#q3Date p)),
             leftOn = ["c_custkey"],
             rightOn = ["o_custkey"],
             how = V3.Inner,
             suffix = "_o"
           }
        |> V3.joinOn {
             right = V3.lazy lineitemsDf |> V3.filter (E.col "l_shipdate" >~ E.date (#q3Date p)),
             leftOn = ["o_orderkey"],
             rightOn = ["l_orderkey"],
             how = V3.Inner,
             suffix = "_l"
           }
        |> V3.groupBy ["l_orderkey", "o_orderdate", "o_shippriority"] [
             A.sum ("revenue", discPrice)
           ]
        |> V3.select ["l_orderkey", "revenue", "o_orderdate", "o_shippriority"]
        |> V3.sort [("revenue", V3.Desc), ("o_orderdate", V3.Asc), ("l_orderkey", V3.Asc)]
        |> V3.limit 10
        |> V3.collect

      val q5Df =
        (V3.lazy regionsDf |> V3.filter (E.col "r_name" =~ E.str (#q5Region p)))
        |> V3.joinOn {
             right = V3.lazy nationsDf,
             leftOn = ["r_regionkey"],
             rightOn = ["n_regionkey"],
             how = V3.Inner,
             suffix = "_n"
           }
        |> V3.joinOn {
             right = V3.lazy customersDf,
             leftOn = ["n_nationkey"],
             rightOn = ["c_nationkey"],
             how = V3.Inner,
             suffix = "_c"
           }
        |> V3.joinOn {
             right = V3.lazy ordersDf |> V3.filter (
               (E.col "o_orderdate" >=~ E.date (#q5StartDate p)) &&~
               (E.col "o_orderdate" <~ E.date (#q5EndDate p))),
             leftOn = ["c_custkey"],
             rightOn = ["o_custkey"],
             how = V3.Inner,
             suffix = "_o"
           }
        |> V3.joinOn {
             right = V3.lazy lineitemsDf,
             leftOn = ["o_orderkey"],
             rightOn = ["l_orderkey"],
             how = V3.Inner,
             suffix = "_l"
           }
        |> V3.joinOn {
             right = V3.lazy suppliersDf,
             leftOn = ["l_suppkey", "n_nationkey"],
             rightOn = ["s_suppkey", "s_nationkey"],
             how = V3.Inner,
             suffix = "_s"
           }
        |> V3.groupBy ["n_name"] [A.sum ("revenue", discPrice)]
        |> V3.sort [("revenue", V3.Desc), ("n_name", V3.Asc)]
        |> V3.collect

      val q9Df =
        (V3.lazy partsDf |> V3.filter (E.strContains (E.col "p_name", E.str (#q9PartSubstr p))))
        |> V3.joinOn {
             right = V3.lazy partsuppsDf,
             leftOn = ["p_partkey"],
             rightOn = ["ps_partkey"],
             how = V3.Inner,
             suffix = "_ps"
           }
        |> V3.joinOn {
             right = V3.lazy suppliersDf,
             leftOn = ["ps_suppkey"],
             rightOn = ["s_suppkey"],
             how = V3.Inner,
             suffix = "_s"
           }
        |> V3.joinOn {
             right = V3.lazy nationsDf,
             leftOn = ["s_nationkey"],
             rightOn = ["n_nationkey"],
             how = V3.Inner,
             suffix = "_n"
           }
        |> V3.joinOn {
             right = V3.lazy lineitemsDf,
             leftOn = ["p_partkey", "s_suppkey"],
             rightOn = ["l_partkey", "l_suppkey"],
             how = V3.Inner,
             suffix = "_l"
           }
        |> V3.joinOn {
             right = V3.lazy ordersDf,
             leftOn = ["l_orderkey"],
             rightOn = ["o_orderkey"],
             how = V3.Inner,
             suffix = "_o"
           }
        |> V3.withColumns [
             ("nation", E.col "n_name"),
             ("o_year", E.year (E.col "o_orderdate")),
             ("amount", discPrice -~ (E.col "ps_supplycost" *~ E.col "l_quantity"))
           ]
        |> V3.groupBy ["nation", "o_year"] [A.sum ("sum_profit", E.col "amount")]
        |> V3.sort [("nation", V3.Asc), ("o_year", V3.Desc)]
        |> V3.collect

      val lateLines =
        V3.lazy lineitemsDf
        |> V3.filter (E.col "l_receiptdate" >~ E.col "l_commitdate")
      val cand =
        (V3.lazy nationsDf |> V3.filter (E.col "n_name" =~ E.str (#q21Nation p)))
        |> V3.joinOn {
             right = V3.lazy suppliersDf,
             leftOn = ["n_nationkey"],
             rightOn = ["s_nationkey"],
             how = V3.Inner,
             suffix = "_s"
           }
        |> V3.joinOn {
             right = lateLines,
             leftOn = ["s_suppkey"],
             rightOn = ["l_suppkey"],
             how = V3.Inner,
             suffix = "_l1"
           }
        |> V3.joinOn {
             right = V3.lazy ordersDf |> V3.filter (E.col "o_orderstatus" =~ E.str "F"),
             leftOn = ["l_orderkey"],
             rightOn = ["o_orderkey"],
             how = V3.Inner,
             suffix = "_o"
           }
        |> V3.select ["s_name", "l_orderkey", "l_linenumber", "l_suppkey"]
      val allLineSupp =
        V3.lazy lineitemsDf
        |> V3.select ["l_orderkey", "l_suppkey"]
        |> V3.distinct NONE
      val lateLineSupp =
        lateLines
        |> V3.select ["l_orderkey", "l_suppkey"]
        |> V3.distinct NONE
      val hasOtherSupp =
        cand
        |> V3.select ["l_orderkey", "l_linenumber", "l_suppkey"]
        |> V3.joinOn {
             right = allLineSupp,
             leftOn = ["l_orderkey"],
             rightOn = ["l_orderkey"],
             how = V3.Inner,
             suffix = "_l2"
           }
        |> V3.filter (E.col "l_suppkey_l2" <>~ E.col "l_suppkey")
        |> V3.select ["l_orderkey", "l_linenumber"]
        |> V3.distinct NONE
      val hasOtherLateSupp =
        cand
        |> V3.select ["l_orderkey", "l_linenumber", "l_suppkey"]
        |> V3.joinOn {
             right = lateLineSupp,
             leftOn = ["l_orderkey"],
             rightOn = ["l_orderkey"],
             how = V3.Inner,
             suffix = "_l3"
           }
        |> V3.filter (E.col "l_suppkey_l3" <>~ E.col "l_suppkey")
        |> V3.select ["l_orderkey", "l_linenumber"]
        |> V3.distinct NONE
      val q21Df =
        cand
        |> V3.join {right = hasOtherSupp, on = ["l_orderkey", "l_linenumber"], how = V3.Semi}
        |> V3.join {right = hasOtherLateSupp, on = ["l_orderkey", "l_linenumber"], how = V3.Anti}
        |> V3.groupBy ["s_name"] [A.count "numwait"]
        |> V3.sort [("numwait", V3.Desc), ("s_name", V3.Asc)]
        |> V3.limit 100
        |> V3.collect
    in
      [
        (UcContract.uc02Q1, toCanon UcContract.uc02Q1 q1Df),
        (UcContract.uc02Q3, toCanon UcContract.uc02Q3 q3Df),
        (UcContract.uc02Q5, toCanon UcContract.uc02Q5 q5Df),
        (UcContract.uc02Q9, toCanon UcContract.uc02Q9 q9Df),
        (UcContract.uc02Q21, toCanon UcContract.uc02Q21 q21Df)
      ]
    end

  (* ================================================================ *)
  (* UC3: OLTP Keyed Lookups, Range Scans & Persistent Snapshots      *)
  (* ================================================================ *)

  fun runUc3 () : (string * ParityHarness.table) list =
    let
      fun accountsToDf (rows : UcData.oltp_account list) : V3.df =
        V3.fromColumns [
          V3Col.fromIntVec ("accountId", Vector.fromList (List.map #accountId rows)),
          V3Col.fromStrVec ("branch", Vector.fromList (List.map #branch rows)),
          V3Col.fromIntVec ("tier", Vector.fromList (List.map #tier rows)),
          V3Col.fromRealVec ("balance", RealVector.fromList (List.map #balance rows)),
          V3Col.fromStrVec ("status", Vector.fromList (List.map #status rows))
        ]

      fun rowMatchesExisting (row : UcData.oltp_account, existing : V3.df) : bool =
        V3Exec.scalarEq false (V3.cell (existing, 0, "accountId"), V3Col.SInt (#accountId row)) andalso
        V3Exec.scalarEq false (V3.cell (existing, 0, "branch"), V3Col.SStr (#branch row)) andalso
        V3Exec.scalarEq false (V3.cell (existing, 0, "tier"), V3Col.SInt (#tier row)) andalso
        V3Exec.scalarEq false (V3.cell (existing, 0, "balance"), V3Col.SReal (#balance row)) andalso
        V3Exec.scalarEq false (V3.cell (existing, 0, "status"), V3Col.SStr (#status row))

      fun v3Insert (row : UcData.oltp_account, df : V3.df) : V3.df =
        let
          val existing =
            V3.lazy df
            |> V3.filter (E.col "accountId" =~ E.int (#accountId row))
            |> V3.collect
        in
          if V3.nrows existing = 0 then
            V3.lazy df
            |> V3.unionAll (V3.lazy (accountsToDf [row]))
            |> V3.collect
          else if rowMatchesExisting (row, existing) then
            df
          else
            raise KeyConflict ("accountId " ^ Int.toString (#accountId row) ^ " conflict")
        end

      fun v3Upsert (row : UcData.oltp_account, df : V3.df) : V3.df =
        V3.lazy df
        |> V3.filter (E.col "accountId" <>~ E.int (#accountId row))
        |> V3.unionAll (V3.lazy (accountsToDf [row]))
        |> V3.collect

      fun v3Delete (id : int, df : V3.df) : V3.df =
        V3.lazy df
        |> V3.filter (E.col "accountId" <>~ E.int id)
        |> V3.collect

      val r0 = accountsToDf UcData.uc3InitialAccounts
      val r1 = List.foldl (fn (op0, acc) =>
        case op0 of
          UcData.OInsert row => v3Insert (row, acc)
        | UcData.OUpsert row => v3Upsert (row, acc)
        | UcData.ODelete id => v3Delete (id, acc)) r0 UcData.uc3Batch

      val oltpDf =
        V3.lazy r1
        |> V3.filter (
             E.between (E.col "accountId",
                        E.int (#lo UcData.uc3RangeBounds),
                        E.int (#hi UcData.uc3RangeBounds)) &&~
             (E.col "branch" =~ E.str UcData.uc3SecondaryBranch))
        |> V3.sort [("accountId", V3.Asc)]
        |> V3.collect

      fun sumBalance (df : V3.df) : real =
        let
          val agg =
            V3.lazy df
            |> V3.groupBy [] [A.sum ("s", E.col "balance")]
            |> V3.collect
        in
          singleCellReal (agg, "s")
        end

      val probesDf = V3.fromColumns [
        V3Col.fromIntVec ("accountId", Vector.fromList UcData.uc3ProbeKeys)
      ]
      val probeFoundCount =
        V3.lazy probesDf
        |> V3.join {right = V3.lazy r0, on = ["accountId"], how = V3.Semi}
        |> V3.collect
        |> V3.nrows

      val idempOk =
        let val rIdemp = v3Insert (UcData.uc3IdempotentRow, r0)
        in V3.nrows rIdemp = V3.nrows r0
        end
        handle KeyConflict _ => false

      val conflictRaised =
        (ignore (v3Insert (UcData.uc3ConflictRow, r0)); false)
        handle KeyConflict _ => true

      val snapshotDf = V3.fromColumns [
        V3Col.fromStrVec ("metric", Vector.fromList [
          "before_batch_count", "after_batch_count", "probe_found_count", "conflict_caught"
        ]),
        V3Col.fromIntVec ("intVal", Vector.fromList [
          V3.nrows r0,
          V3.nrows r1,
          probeFoundCount,
          if conflictRaised andalso idempOk then 1 else 0
        ]),
        V3Col.fromRealVec ("realVal", RealVector.fromList [
          sumBalance r0,
          sumBalance r1,
          0.0,
          0.0
        ])
      ]
    in
      [
        (UcContract.uc03Oltp, toCanon UcContract.uc03Oltp oltpDf),
        (UcContract.uc03Snapshot, toCanon UcContract.uc03Snapshot snapshotDf)
      ]
    end

  (* ================================================================ *)
  (* UC4: Pandas Messy ETL, Reshaping & Missing Data                  *)
  (* ================================================================ *)

  fun runUc4 () : (string * ParityHarness.table) list =
    let
      val rawCsvDf = V3.fromCsvString Csv.defaultConfig UcData.uc4DirtyCsv

      val dedupDf =
        V3.lazy rawCsvDf
        |> V3.filter (E.notE (E.eqMissing (E.col "note", E.str "Drop if null")))
        |> V3.sort [("id", V3.Asc)]
        |> V3.dropDuplicates {
             subset = SOME ["region", "product", "amount", "note"],
             keepFirst = true
           }
        |> V3.collect

      val etlDf =
        dedupDf
        |> V3.fillMissing (V3.FillConst (V3Expr.LStr "N/A")) ["note"]
        |> V3.fillMissing (V3.FillGroupMean ["product"]) ["amount"]

      val descRaw =
        V3.lazy rawCsvDf
        |> V3.project [("amount_raw", E.col "amount")]
        |> V3.collect
        |> V3.describe
      val descClean =
        V3.lazy etlDf
        |> V3.project [("amount_clean", E.col "amount")]
        |> V3.collect
        |> V3.describe
      val describeDf =
        V3.lazy descRaw
        |> V3.unionAll (V3.lazy descClean)
        |> V3.project [
             ("metric", E.col "column"),
             ("count", E.col "count"),
             ("mean", E.col "mean"),
             ("std", E.col "std"),
             ("min", E.col "min"),
             ("median", E.col "median"),
             ("max", E.col "max")
           ]
        |> V3.collect

      val pivotSrcDf = V3.fromColumns [
        V3Col.fromStrVec ("region", Vector.fromList (List.map #region UcData.uc4StaticPivotRows)),
        V3Col.fromStrVec ("product", Vector.fromList (List.map #product UcData.uc4StaticPivotRows)),
        V3Col.fromRealVec ("sales", RealVector.fromList (List.map #sales UcData.uc4StaticPivotRows))
      ]
      val pivotDf =
        V3.lazy pivotSrcDf
        |> V3.pivot {index = ["region"], columns = "product", values = "sales", agg = "sum"}
        |> V3.collect
      val meltDf =
        V3.lazy pivotDf
        |> V3.melt {
             idVars = ["region"],
             valueVars = SOME ["Laptop", "Phone", "Tablet"],
             varName = "product",
             valueName = "sales"
           }
        |> V3.collect

      val nestedDf = V3.fromColumns [
        V3Col.fromIntVec ("itemId", Vector.fromList (List.map #itemId UcData.uc4NestedTagRows)),
        V3Col.fromStrVec ("title", Vector.fromList (List.map #title UcData.uc4NestedTagRows)),
        V3Col.fromListOpts ("tags", List.map (fn r =>
          SOME (V3Col.StrVec (Vector.fromList (#tags r)))) UcData.uc4NestedTagRows)
      ]
      val explodeDf =
        V3.lazy nestedDf
        |> V3.explode "tags"
        |> V3.filter (E.isNotNull (E.col "tags"))
        |> V3.project [("itemId", E.col "itemId"), ("tag", E.col "tags")]
        |> V3.collect
    in
      [
        (UcContract.uc04Etl, toCanon UcContract.uc04Etl etlDf),
        (UcContract.uc04Describe, toCanon UcContract.uc04Describe describeDf),
        (UcContract.uc04Pivot, toCanon UcContract.uc04Pivot pivotDf),
        (UcContract.uc04Melt, toCanon UcContract.uc04Melt meltDf),
        (UcContract.uc04Explode, toCanon UcContract.uc04Explode explodeDf)
      ]
    end

  (* ================================================================ *)
  (* UC5: Financial & Calendar Time Series                            *)
  (* ================================================================ *)

  fun runUc5 () : (string * ParityHarness.table) list =
    let
      val quotesDf = V3.fromColumns [
        V3Col.fromIntVec ("quoteId", Vector.fromList (List.map #quoteId UcData.uc5Quotes)),
        V3Col.fromStrVec ("symbol", Vector.fromList (List.map #symbol UcData.uc5Quotes)),
        V3Col.fromIntVec ("tsMs", Vector.fromList (List.map #tsMs UcData.uc5Quotes)),
        V3Col.fromRealVec ("bidPx", RealVector.fromList (List.map #bidPx UcData.uc5Quotes)),
        V3Col.fromRealVec ("askPx", RealVector.fromList (List.map #askPx UcData.uc5Quotes))
      ]
      val tradesDf = V3.fromColumns [
        V3Col.fromIntVec ("tradeId", Vector.fromList (List.map #tradeId UcData.uc5Trades)),
        V3Col.fromStrVec ("symbol", Vector.fromList (List.map #symbol UcData.uc5Trades)),
        V3Col.fromIntVec ("tsMs", Vector.fromList (List.map #tsMs UcData.uc5Trades)),
        V3Col.fromRealVec ("tradePx", RealVector.fromList (List.map #tradePx UcData.uc5Trades)),
        V3Col.fromIntVec ("qty", Vector.fromList (List.map #qty UcData.uc5Trades))
      ]
      val barsDf = V3.fromColumns [
        V3Col.fromStrVec ("symbol", Vector.fromList (List.map #symbol UcData.uc5IntradayBars)),
        V3Col.fromDateVec ("date", Vector.fromList (List.map (CivilDate.toRataDie o #date) UcData.uc5IntradayBars)),
        V3Col.fromIntVec ("seq", Vector.fromList (List.map #seq UcData.uc5IntradayBars)),
        V3Col.fromRealVec ("price", RealVector.fromList (List.map #price UcData.uc5IntradayBars)),
        V3Col.fromRealVec ("volume", RealVector.fromList (List.map #volume UcData.uc5IntradayBars))
      ]

      val asofDf =
        V3.lazy tradesDf
        |> V3.asofJoin {
             right = V3.lazy quotesDf,
             by = ["symbol"],
             leftOn = "tsMs",
             rightOn = "tsMs",
             direction = V3.Backward,
             tolerance = SOME (V3Expr.LInt UcData.uc5AsofToleranceMs),
             suffix = "_q"
           }
        |> V3.select ["tradeId", "symbol", "tsMs", "tradePx", "bidPx"]
        |> V3.sort [("symbol", V3.Asc), ("tradeId", V3.Asc)]
        |> V3.collect

      val ohlcvDf =
        V3.lazy barsDf
        |> V3.sort [("symbol", V3.Asc), ("date", V3.Asc), ("seq", V3.Asc)]
        |> V3.groupBy ["symbol", "date"] [
             A.first ("open", E.col "price"),
             A.max ("high", E.col "price"),
             A.min ("low", E.col "price"),
             A.last ("close", E.col "price"),
             A.sum ("volume", E.col "volume")
           ]
        |> V3.sort [("symbol", V3.Asc), ("date", V3.Asc)]
        |> V3.collect

      val winAllDf =
        V3.lazy ohlcvDf
        |> V3.window {
             partitionBy = ["symbol"],
             orderBy = [("date", V3.Asc)],
             specs = [
               {outName = "rn", winOp = V3.WinRowNumber},
               {outName = "prevClose", winOp = V3.WinLag {col = "close", offset = 1, default = NONE}},
               {outName = "sma20", winOp = V3.WinRollingMean {col = "close", window = 20, minPeriods = 20}},
               {outName = "vol20", winOp = V3.WinRollingStd {col = "close", window = 20, minPeriods = 20}},
               {outName = "cumMaxClose", winOp = V3.WinCumMax "close"}
             ]
           }
        |> V3.window {
             partitionBy = ["symbol"],
             orderBy = [("close", V3.Desc)],
             specs = [{outName = "rank", winOp = V3.WinRank}]
           }
        |> V3.withColumns [
             ("ret", (E.col "close" -~ E.col "prevClose") /~ E.col "prevClose"),
             ("drawdown", (E.col "close" -~ E.col "cumMaxClose") /~ E.col "cumMaxClose")
           ]
        |> V3.sort [("symbol", V3.Asc), ("date", V3.Asc)]
        |> V3.collect

      val aaplAll =
        V3.lazy winAllDf
        |> V3.filter (E.col "symbol" =~ E.str "AAPL")
        |> V3.sort [("date", V3.Asc)]
        |> V3.collect
      val aaplWin =
        V3.lazy aaplAll
        |> V3.filter (E.col "rn" >=~ E.int 20)
        |> V3.sort [("date", V3.Asc)]
        |> V3.collect

      val aaplDates = List.tabulate (V3.nrows aaplAll, fn i =>
        case V3.cell (aaplAll, i, "date") of
          V3Col.SDate rd => CivilDate.fromRataDie rd
        | _ => raise Fail "UcV3: expected date in aaplAll")
      val aaplCloses = List.tabulate (V3.nrows aaplAll, fn i =>
        singleCellReal (V3.slice (i, 1) aaplAll, "close"))
      val aaplSma20 = List.tabulate (V3.nrows aaplWin, fn i =>
        singleCellReal (V3.slice (i, 1) aaplWin, "sma20"))
      val aaplVol20 = List.tabulate (V3.nrows aaplWin, fn i =>
        singleCellReal (V3.slice (i, 1) aaplWin, "vol20"))

      val _ = UcData.renderUc5Chart uc5SvgPath {
        dates = aaplDates,
        closes = aaplCloses,
        sma20 = aaplSma20,
        vol20 = aaplVol20
      }

      val windowDf =
        V3.lazy winAllDf
        |> V3.filter (E.col "rn" >=~ E.int 20)
        |> V3.select ["symbol", "date", "close", "prevClose", "ret", "sma20", "vol20", "drawdown", "rank"]
        |> V3.sort [("symbol", V3.Asc), ("date", V3.Asc)]
        |> V3.collect
    in
      [
        (UcContract.uc05Asof, toCanon UcContract.uc05Asof asofDf),
        (UcContract.uc05Ohlcv, toCanon UcContract.uc05Ohlcv ohlcvDf),
        (UcContract.uc05Window, toCanon UcContract.uc05Window windowDf)
      ]
    end

  (* ================================================================ *)
  (* UC6: Cyclic Multi-Way Graph Patterns & Datalog                   *)
  (* ================================================================ *)

  fun runUc6 () : (string * ParityHarness.table) list =
    let
      val edgesDf = V3.fromColumns [
        V3Col.fromIntVec ("src", Vector.fromList (List.map #src UcData.uc6GraphEdges)),
        V3Col.fromIntVec ("dst", Vector.fromList (List.map #dst UcData.uc6GraphEdges))
      ]
      val bomDf = V3.fromColumns [
        V3Col.fromIntVec ("parent", Vector.fromList (List.map #parent UcData.uc6BomEdges)),
        V3Col.fromIntVec ("child", Vector.fromList (List.map #child UcData.uc6BomEdges))
      ]

      val upEdges =
        V3.lazy edgesDf
        |> V3.filter (E.col "src" <~ E.col "dst")
        |> V3.distinct NONE
        |> V3.collect

      val eXY = V3.lazy upEdges |> V3.project [("x", E.col "src"), ("y", E.col "dst")]
      val eYZ = V3.lazy upEdges |> V3.project [("y", E.col "src"), ("z", E.col "dst")]
      val eZX = V3.lazy edgesDf |> V3.project [("z", E.col "src"), ("x", E.col "dst")]
      val trianglesDf =
        eXY
        |> V3.join {right = eYZ, on = ["y"], how = V3.Inner}
        |> V3.join {right = eZX, on = ["z", "x"], how = V3.Semi}
        |> V3.distinct NONE
        |> V3.collect

      val eAB = V3.lazy upEdges |> V3.project [("a", E.col "src"), ("b", E.col "dst")]
      val eAC = V3.lazy upEdges |> V3.project [("a", E.col "src"), ("c", E.col "dst")]
      val eAD = V3.lazy upEdges |> V3.project [("a", E.col "src"), ("d", E.col "dst")]
      val eBC = V3.lazy upEdges |> V3.project [("b", E.col "src"), ("c", E.col "dst")]
      val eBD = V3.lazy upEdges |> V3.project [("b", E.col "src"), ("d", E.col "dst")]
      val eCD = V3.lazy upEdges |> V3.project [("c", E.col "src"), ("d", E.col "dst")]
      val cliques4Df =
        eAB
        |> V3.join {right = eAC, on = ["a"], how = V3.Inner}
        |> V3.filter (E.col "b" <~ E.col "c")
        |> V3.join {right = eBC, on = ["b", "c"], how = V3.Semi}
        |> V3.join {right = eAD, on = ["a"], how = V3.Inner}
        |> V3.filter (E.col "c" <~ E.col "d")
        |> V3.join {right = eBD, on = ["b", "d"], how = V3.Semi}
        |> V3.join {right = eCD, on = ["c", "d"], how = V3.Semi}
        |> V3.distinct NONE
        |> V3.collect

      val noSelf =
        V3.lazy edgesDf
        |> V3.filter (E.col "src" <>~ E.col "dst")
        |> V3.distinct NONE
        |> V3.collect
      val dAB = V3.lazy noSelf |> V3.project [("a", E.col "src"), ("b", E.col "dst")]
      val dAC = V3.lazy noSelf |> V3.project [("a", E.col "src"), ("c", E.col "dst")]
      val dBD = V3.lazy noSelf |> V3.project [("b", E.col "src"), ("d", E.col "dst")]
      val dCD = V3.lazy noSelf |> V3.project [("c", E.col "src"), ("d", E.col "dst")]
      val diamondsDf =
        dAB
        |> V3.join {right = dAC, on = ["a"], how = V3.Inner}
        |> V3.filter (E.col "b" <~ E.col "c")
        |> V3.join {right = dBD, on = ["b"], how = V3.Inner}
        |> V3.filter (E.col "a" <>~ E.col "d")
        |> V3.join {right = dCD, on = ["c", "d"], how = V3.Semi}
        |> V3.distinct NONE
        |> V3.collect

      val bomBase =
        V3.lazy bomDf
        |> V3.project [("src", E.col "parent"), ("dst", E.col "child")]
        |> V3.distinct NONE
        |> V3.collect
      val bomStepR =
        V3.lazy bomBase
        |> V3.project [("mid", E.col "src"), ("dst", E.col "dst")]
      fun reachFixpoint (reach : V3.df, delta : V3.df) : V3.df =
        let
          val nextDelta =
            V3.lazy delta
            |> V3.project [("src", E.col "src"), ("mid", E.col "dst")]
            |> V3.join {right = bomStepR, on = ["mid"], how = V3.Inner}
            |> V3.select ["src", "dst"]
            |> V3.distinct NONE
            |> V3.join {right = V3.lazy reach, on = ["src", "dst"], how = V3.Anti}
            |> V3.collect
        in
          if V3.nrows nextDelta = 0 then reach
          else reachFixpoint (V3.unionDf nextDelta reach, nextDelta)
        end
      val reachDf = reachFixpoint (bomBase, bomBase)
    in
      [
        (UcContract.uc06Triangles, toCanon UcContract.uc06Triangles trianglesDf),
        (UcContract.uc06Cliques4, toCanon UcContract.uc06Cliques4 cliques4Df),
        (UcContract.uc06Diamonds, toCanon UcContract.uc06Diamonds diamondsDf),
        (UcContract.uc06Reach, toCanon UcContract.uc06Reach reachDf)
      ]
    end

  (* ================================================================ *)
  (* UC7: Streaming Incremental View Maintenance                      *)
  (* ================================================================ *)

  fun runUc7 () : (string * ParityHarness.table) list =
    let
      fun ordersToDf (rows : UcData.uc7_order list) : V3.df =
        V3.fromColumns [
          V3Col.fromIntVec ("orderId", Vector.fromList (List.map #orderId rows)),
          V3Col.fromIntVec ("custId", Vector.fromList (List.map #custId rows)),
          V3Col.fromRealVec ("amount", RealVector.fromList (List.map #amount rows)),
          V3Col.fromIntVec ("priority", Vector.fromList (List.map #priority rows))
        ]

      val custDf = V3.fromColumns [
        V3Col.fromIntVec ("custId", Vector.fromList (List.map #custId UcData.uc7Customers)),
        V3Col.fromStrVec ("segment", Vector.fromList (List.map #segment UcData.uc7Customers)),
        V3Col.fromBoolVec ("active", Vector.fromList (List.map #active UcData.uc7Customers))
      ]
      val activeCusts =
        V3.lazy custDf
        |> V3.filter (E.col "active" =~ E.bool true)
        |> V3.select ["custId", "segment"]
        |> V3.collect

      val baseOrdersDf = ordersToDf UcData.uc7Orders
      val view0 =
        V3.lazy baseOrdersDf
        |> V3.filter (E.col "priority" <=~ E.int 2)
        |> V3.join {right = V3.lazy activeCusts, on = ["custId"], how = V3.Inner}
        |> V3.select ["orderId", "custId", "segment", "amount"]
        |> V3.collect

      fun summarizeView (batchId : int, v : V3.df) : int * int * real =
        let
          val g =
            V3.lazy v
            |> V3.groupBy [] [
                 A.count "rowCount",
                 A.sum ("totalSum", E.col "amount")
               ]
            |> V3.collect
        in
          (batchId, singleCellInt (g, "rowCount"), singleCellReal (g, "totalSum"))
        end

      fun stepBatch (b : UcData.uc7_batch, (curView, histAcc)) =
        let
          val insOrders =
            List.mapPartial (fn d => if #sign d = 1 then SOME (#order d) else NONE) (#orderDeltas b)
          val delIds =
            List.mapPartial (fn d => if #sign d = ~1 then SOME (#orderId (#order d)) else NONE) (#orderDeltas b)
          val insDf = ordersToDf insOrders
          val delDf = V3.fromColumns [V3Col.fromIntVec ("orderId", Vector.fromList delIds)]
          val insView =
            V3.lazy insDf
            |> V3.filter (E.col "priority" <=~ E.int 2)
            |> V3.join {right = V3.lazy activeCusts, on = ["custId"], how = V3.Inner}
            |> V3.select ["orderId", "custId", "segment", "amount"]
          val nextView =
            (V3.lazy curView
             |> V3.join {right = V3.lazy delDf, on = ["orderId"], how = V3.Anti})
            |> V3.unionAll insView
            |> V3.collect
          val h = summarizeView (#batchId b, nextView)
        in
          (nextView, h :: histAcc)
        end

      val h0 = summarizeView (0, view0)
      val (finalView, histRev) = List.foldl stepBatch (view0, [h0]) UcData.uc7Batches
      val histRows = List.rev histRev

      val ivmDf =
        V3.lazy finalView
        |> V3.groupBy ["segment"] [
             A.count "orderCount",
             A.sum ("totalAmount", E.col "amount")
           ]
        |> V3.collect

      val historyDf = V3.fromColumns [
        V3Col.fromIntVec ("batchId", Vector.fromList (List.map #1 histRows)),
        V3Col.fromIntVec ("rowCount", Vector.fromList (List.map #2 histRows)),
        V3Col.fromRealVec ("totalSum", RealVector.fromList (List.map #3 histRows))
      ]
    in
      [
        (UcContract.uc07Ivm, toCanon UcContract.uc07Ivm ivmDf),
        (UcContract.uc07History, toCanon UcContract.uc07History historyDf)
      ]
    end

  (* ================================================================ *)
  (* UC10: FD Preservation & BCNF/3NF Pipeline                        *)
  (* ================================================================ *)

  fun runUc10 () : (string * ParityHarness.table) list =
    let
      fun rowsToDf (rows : UcData.uc10_row list) : V3.df =
        V3.fromColumns [
          V3Col.fromStrVec ("zip", Vector.fromList (List.map #zip rows)),
          V3Col.fromStrVec ("city", Vector.fromList (List.map #city rows)),
          V3Col.fromStrVec ("state", Vector.fromList (List.map #state rows)),
          V3Col.fromStrVec ("dept", Vector.fromList (List.map #dept rows)),
          V3Col.fromIntVec ("empId", Vector.fromList (List.map #empId rows)),
          V3Col.fromRealVec ("salary", RealVector.fromList (List.map #salary rows)),
          V3Col.fromStrVec ("course", Vector.fromList (List.map #course rows)),
          V3Col.fromStrVec ("room", Vector.fromList (List.map #room rows)),
          V3Col.fromStrVec ("slot", Vector.fromList (List.map #slot rows))
        ]

      val validDf = rowsToDf UcData.uc10ValidRows
      val violDf = rowsToDf UcData.uc10ViolatingRows

      fun verifyDf (df : V3.df) =
        let
          val rowIdxs = List.tabulate (V3.nrows df, fn i => i)
          fun getCell (ri, attr) =
            case V3Col.formatCell (V3.column (df, attr), ri) of
              SOME s => s
            | NONE => ""
        in
          FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = getCell} rowIdxs
        end

      val fullUniv = FdSet.setFromList UcData.uc10Attrs
      val zipClos = FdSet.closure (UcData.uc10TargetFds, FdSet.setFromList ["zip"])
      val check1 = FdSet.setEqual (zipClos, FdSet.setFromList ["zip", "city", "state"])

      val projAttrs = FdSet.setFromList ["zip", "city", "dept", "empId", "salary", "course", "room", "slot"]
      val projFds = FdSet.propagateProject {
        universe = fullUniv,
        keep = projAttrs,
        fds = UcData.uc10TargetFds
      }
      val candKeys = FdSet.candidateKeys {universe = projAttrs, fds = projFds, maxKeys = 16}
      val expectedKey = FdSet.setFromList ["zip", "dept", "empId", "course", "room"]
      val check2 = List.exists (fn k => FdSet.setEqual (k, expectedKey)) candKeys

      val check3 = not (FdSet.isBcnf {universe = fullUniv, fds = UcData.uc10TargetFds})

      val zipAttrs = FdSet.setFromList ["zip", "city", "state"]
      val zipFds = FdSet.propagateProject {
        universe = fullUniv,
        keep = zipAttrs,
        fds = UcData.uc10TargetFds
      }
      val check4 = FdSet.isBcnf {universe = zipAttrs, fds = zipFds}

      val check5 = not (Option.isSome (verifyDf validDf))
      val check6 = Option.isSome (verifyDf violDf)

      val fdDf = V3.fromColumns [
        V3Col.fromStrVec ("checkName", Vector.fromList [
          "closure_zip",
          "project_key_synth",
          "bcnf_full_false",
          "bcnf_zip_true",
          "verify_valid_none",
          "verify_violating_some"
        ]),
        V3Col.fromBoolVec ("passed", Vector.fromList [
          check1, check2, check3, check4, check5, check6
        ]),
        V3Col.fromStrVec ("detail", Vector.fromList [
          "closure=[" ^ String.concatWith "," (FdSet.setToList zipClos) ^ "]",
          "key=[" ^ String.concatWith "," (FdSet.setToList expectedKey) ^ "]",
          "full_bcnf=false",
          "zip_bcnf=true",
          "valid_violations=0",
          "violating_detected=true"
        ])
      ]

      val bcnfDf =
        V3.lazy validDf
        |> V3.select ["zip", "city", "state", "dept", "empId", "salary"]
        |> V3.distinct NONE
        |> V3.collect
    in
      [
        (UcContract.uc10Fd, toCanon UcContract.uc10Fd fdDf),
        (UcContract.uc10Bcnf, toCanon UcContract.uc10Bcnf bcnfDf)
      ]
    end

  (* ================================================================ *)
  (* UC12a & UC12b: SQLite Round-Trip & 100k Pushdown DB              *)
  (* ================================================================ *)

  fun runUc12 () : (string * ParityHarness.table) list * UcContract.pushdown_telemetry list =
    let
      (* UC12a *)
      val ds20k = UcData.uc12aDataset 20000
      val src12a = V3.fromColumns [
        V3Col.fromIntVec ("id", Vector.fromList (List.map #id ds20k)),
        V3Col.fromIntVec ("bucket", Vector.fromList (List.map #bucket ds20k)),
        V3Col.fromStrVec ("code", Vector.fromList (List.map #code ds20k)),
        V3Col.fromRealVec ("valReal", RealVector.fromList (List.map #valReal ds20k))
      ]
      val loaded12a = Sqlite.withMemory (fn db =>
        (V3.toSqliteTable {db = db, table = "uc12a", dropIfExists = true} src12a;
         V3.fromSqliteQuery {db = db, sql = "SELECT * FROM uc12a", params = [], tracker = NONE}))
      val uc12aDf =
        V3.lazy loaded12a
        |> V3.filter (E.modulo (E.col "id", E.int 2) =~ E.int 0)
        |> V3.groupBy ["bucket"] [
             A.count "rowCount",
             A.sum ("totalVal", E.col "valReal")
           ]
        |> V3.collect

      (* UC12b *)
      val dbInfo = UcData.buildUc12bDb uc12bDbPath
      val pushCounter = SqliteBridge.newCounter ()
      val hybridCounter = SqliteBridge.newCounter ()

      val (pushDf, hybridDf, pushExplain, hybridExplain) = Sqlite.withDb uc12bDbPath (fn db =>
        let
          val pushPlan =
            V3.fromSqliteTable {db = db, table = "facts", tracker = SOME pushCounter}
            |> V3.join {
                 right = V3.fromSqliteTable {db = db, table = "dims", tracker = SOME pushCounter},
                 on = ["dim_id"],
                 how = V3.Inner
               }
            |> V3.filter ((E.col "dim_cat" =~ E.str "Hardware") &&~ (E.col "amount" >~ E.real 50.0))
            |> V3.groupBy ["region"] [
                 A.count "n_facts",
                 A.sum ("total_amt", E.col "amount" *~ E.col "weight")
               ]
            |> V3.sort [("total_amt", V3.Desc)]
            |> V3.limit 10

          val tagOrRoundMod3 =
            E.udf {
              name = "tag_or_round_mod3",
              retTy = V3Col.TBool,
              fnVal = fn [V3Col.SStr tag, V3Col.SReal amt] =>
                           V3Col.SBool (tag = "A" orelse (Real.round amt) mod 3 = 0)
                       | _ => V3Col.SBool false
            } [E.col "tag", E.col "amount"]

          val hybridPlan =
            V3.fromSqliteTable {db = db, table = "facts", tracker = SOME hybridCounter}
            |> V3.join {
                 right = V3.fromSqliteTable {db = db, table = "dims", tracker = SOME hybridCounter},
                 on = ["dim_id"],
                 how = V3.Inner
               }
            |> V3.filter (
                 ((E.col "dim_cat" =~ E.str "Hardware") &&~ (E.col "amount" >~ E.real 50.0)) &&~
                 tagOrRoundMod3)
            |> V3.groupBy ["region"] [
                 A.count "n_facts",
                 A.sum ("total_amt", E.col "amount" *~ E.col "weight")
               ]
            |> V3.sort [("total_amt", V3.Desc)]
            |> V3.limit 10

          val pDf = V3.collect pushPlan
          val hDf = V3.collect hybridPlan
          val pExp = V3Plan.toString (V3.optimize pushPlan)
          val hExp = V3Plan.toString (V3.optimize hybridPlan)
        in
          (pDf, hDf, pExp, hExp)
        end)

      val pushFetched = SqliteBridge.fetchedRows pushCounter
      val hybridFetched = SqliteBridge.fetchedRows hybridCounter

      val pushTelem : UcContract.pushdown_telemetry = {
        variant = variantName,
        workload = UcContract.uc12bPushdown,
        totalDbRows = #nFacts dbInfo,
        fetchedRows = pushFetched,
        pushedDown = pushFetched <= 10,
        notes = "SqliteScan full SQL pushdown (WHERE/JOIN/GROUP BY/ORDER BY/LIMIT): " ^ pushExplain
      }
      val hybridTelem : UcContract.pushdown_telemetry = {
        variant = variantName,
        workload = UcContract.uc12bHybrid,
        totalDbRows = #nFacts dbInfo,
        fetchedRows = hybridFetched,
        pushedDown = hybridFetched < #nFacts dbInfo,
        notes = "SqliteScan partial SQL pushdown (WHERE pushed, local SML UDF residual): " ^ hybridExplain
      }
    in
      (
        [
          (UcContract.uc12aRoundtrip, toCanon UcContract.uc12aRoundtrip uc12aDf),
          (UcContract.uc12bPushdown, toCanon UcContract.uc12bPushdown pushDf),
          (UcContract.uc12bHybrid, toCanon UcContract.uc12bHybrid hybridDf)
        ],
        [pushTelem, hybridTelem]
      )
    end

  fun report () : UcContract.variant_report =
    let
      val t1 = runUc1 ()
      val t2 = runUc2 ()
      val t3 = runUc3 ()
      val t4 = runUc4 ()
      val t5 = runUc5 ()
      val t6 = runUc6 ()
      val t7 = runUc7 ()
      val t10 = runUc10 ()
      val (t12, pushdowns) = runUc12 ()
      val tables = t1 @ t2 @ t3 @ t4 @ t5 @ t6 @ t7 @ t10 @ t12
      val skipped = [
        (UcContract.uc08Domains,
         "closed column universe excludes custom ADTs / RealBall / Rational / Term")
      ]
    in
      {
        result = {variant = variantName, tables = tables},
        skipped = skipped,
        pushdowns = pushdowns
      }
    end

  fun run () : ParityHarness.table list =
    List.map #2 (#tables (#result (report ())))
end
