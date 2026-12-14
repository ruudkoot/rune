(* Comprehensive test suite for V6 --experimental-relations compiler extension,
 * RelRt pure-Basis runtime, and V6Parity canonical bridge.
 *)
structure AbsTag :>
sig
  type t
  val mk : int -> t
  val toInt : t -> int
  val cmp : t * t -> order
  val hash : t -> word
end =
struct
  datatype t = Tag of int
  fun mk n = Tag n
  fun toInt (Tag n) = n
  fun cmp (Tag a, Tag b) = Int.compare (a, b)
  fun hash (Tag a) = RelRt.hashTag a
end

order type AbsTag.t = AbsTag.cmp and AbsTag.hash

signature EMP_SIG =
sig
  val emps : {id : int, name : string, dept : int, sal : int} relation key (id)
end

structure EmpImpl =
struct
  val emps =
    relation [
      {id = 1, name = "Ada", dept = 10, sal = 120},
      {id = 2, name = "Bob", dept = 10, sal = 90},
      {id = 3, name = "Cy",  dept = 20, sal = 150}
    ] key (id) fd (id -> dept; name -> id)
end

(* Signature enrichment with FD entailment: (id -> dept, name -> id) entails key (id) *)
structure EmpChecked : EMP_SIG = EmpImpl

functor DeptReport (E : EMP_SIG) =
struct
  val high = select E.emps (sal >= 100)
  val projected = project high {id, name}
end

structure Report = DeptReport (EmpChecked)

structure V6Tests =
struct
  val failures = ref 0
  val total = ref 0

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

  datatype color = Red | Green | Blue
  datatype 'a tree = Leaf | Node of 'a tree * 'a * 'a tree

  fun testCoreSyntaxAndDarwenFds () =
    let
      val emptyR : {id : int, name : string} relation key (id) =
        relation [] key (id)

      val emps =
        relation [
          {id = 1, name = "Ada", dept = 10, bonus = 10},
          {id = 2, name = "Bob", dept = 10, bonus = 20},
          {id = 3, name = "Cy",  dept = 20, bonus = 15},
          {id = 4, name = "Dan", dept = 20, bonus = 20}
        ] key (id) fd (name -> id)

      val depts =
        relation [
          {dept = 10, dname = "Eng"},
          {dept = 30, dname = "Ops"}
        ] key (dept)

      (* select with ConstEq + AttrEq + arbitrary predicate *)
      val s1 = select emps (dept = 10 andalso bonus = dept)
      val s2 = select emps (bonus >= 15)

      (* project drops 'id' but FD (name -> id) means 'name' is still a valid candidate key! *)
      val pNames = project emps {name, dept}
      val pKeyed = project emps {id, name} key (id)

      (* extend referencing input cols & previously computed extended cols *)
      val ext = extend emps {tag = dept * 10, twice = tag + bonus}

      (* rename *)
      val ren = rename depts {dept = deptId, dname = deptName}

      (* set operations *)
      val eA = project (select emps (dept = 10)) {id, name}
      val eB = project (select emps (bonus = 20)) {id, name}
      val u = eA union eB
      val d = eA difference eB
      val i = eA intersect eB

      (* joins *)
      val nat = naturalJoin emps depts
      val eqj = equijoin emps ren on (dept = deptId)
      val thj = thetaJoin emps ren on (id < 3 andalso dept = deptId)
      val semi = semijoin emps depts
      val anti = antijoin emps depts
      val lj = leftJoin emps depts
      val rj = rightJoin emps depts
      val fj = fullJoin emps depts

      val prodL = relation [{a = 1}, {a = 2}] key (a)
      val prodR = relation [{b = "x"}, {b = "y"}] key (b)
      val pr = product prodL prodR

      (* divide *)
      val taken =
        relation [
          {student = "Ada", course = "CS1"},
          {student = "Ada", course = "CS2"},
          {student = "Bob", course = "CS1"}
        ] key (student, course)
      val req =
        relation [
          {course = "CS1"},
          {course = "CS2"}
        ] key (course)
      val grads = divide taken by req

      (* groupby with all aggregate kinds *)
      val grp =
        groupby emps by (dept) {
          cnt = count,
          uniqBonus = countDistinct bonus,
          sumBonus = sum bonus,
          avgBonus = avg bonus,
          minBonus = min bonus,
          maxBonus = max bonus,
          nRows = List.length rows
        }

      (* 0-field empty record project / divide + short-circuit select guard *)
      val emptyProj = project (relation [{a = 1}, {a = 2}]) {}
      val divUnitYes = divide req by req
      val divUnitNo = divide (relation [{course = "CS1"}] key (course)) by req
      val boomCount = ref 0
      fun boom () = (boomCount := !boomCount + 1; 1)
      val scGuard = select emps (false andalso id = boom ())
      val scEmpty = select (relation [] : {id : int} relation key (id)) (id = boom ())
    in
      check "emptyProj" (RelRt.size emptyProj = 1);
      check "divUnitYes" (RelRt.size divUnitYes = 1);
      check "divUnitNo" (RelRt.size divUnitNo = 0);
      check "select short-circuit" (RelRt.size scGuard = 0 andalso RelRt.size scEmpty = 0 andalso !boomCount = 0);
      check "empty relation" (RelRt.size emptyR = 0 andalso RelRt.isEmpty emptyR);
      check "select ConstEq+AttrEq" (RelRt.size s1 = 1 andalso #id (hd (RelRt.toRows s1)) = 1);
      check "select range" (RelRt.size s2 = 3);
      check "project FD-preserved key" (RelRt.size pNames = 4);
      check "project explicit key" (RelRt.size pKeyed = 4);
      check "extend chain" (List.exists (fn r => #id r = 2 andalso #twice r = 120) (RelRt.toRows ext));
      check "rename" (RelRt.size ren = 2 andalso List.exists (fn r => #deptName r = "Eng") (RelRt.toRows ren));
      check "union size" (RelRt.size u = 3);
      check "difference size" (RelRt.size d = 1);
      check "intersect size" (RelRt.size i = 1);
      check "naturalJoin" (RelRt.size nat = 2);
      check "equijoin" (RelRt.size eqj = 2);
      check "thetaJoin" (RelRt.size thj = 2);
      check "semijoin" (RelRt.size semi = 2);
      check "antijoin" (RelRt.size anti = 2);
      check "leftJoin" (RelRt.size lj = 4 andalso List.exists (fn r => #id r = 3 andalso not (Option.isSome (#dname r))) (RelRt.toRows lj));
      check "rightJoin" (RelRt.size rj = 3 andalso List.exists (fn r => not (Option.isSome (#id r)) andalso #dept r = 30) (RelRt.toRows rj));
      check "fullJoin" (RelRt.size fj = 5);
      check "product" (RelRt.size pr = 4);
      check "divide" (RelRt.size grads = 1 andalso #student (hd (RelRt.toRows grads)) = "Ada");
      check "groupby count/sum/avg/min/max/custom"
        (RelRt.size grp = 2 andalso
         List.exists (fn r =>
           #dept r = 10 andalso #cnt r = 2 andalso #uniqBonus r = 2 andalso
           #sumBonus r = 30 andalso Real.== (#avgBonus r, 15.0) andalso
           #minBonus r = 10 andalso #maxBonus r = 20 andalso #nRows r = 2)
           (RelRt.toRows grp));
      check "functor report" (RelRt.size Report.projected = 2)
    end

  fun testRichTypesAndOrder () =
    let
      (* Non-comparable function payload column preserved across ops *)
      val fns =
        relation [
          {id = 1, f = (fn x => x + 10)},
          {id = 2, f = (fn x => x * 2)}
        ] key (id)
      val fns2 = extend (select fns (id >= 1)) {res = f 5}
      val fnsProj = project fns {id}

      (* Custom algebraic & recursive datatypes as relation keys *)
      val trees =
        relation [
          {c = Red, t = Node (Leaf, 1, Node (Leaf, 2, Leaf)), lbl = "r1"},
          {c = Green, t = Leaf, lbl = "g0"}
        ] key (c, t)
      val trees2 = select trees (c = Red)

      (* Nested relations as attribute values *)
      val sub1 = relation [{x = 1}, {x = 2}] key (x)
      val sub2 = relation [{x = 1}] key (x)
      val nested =
        relation [
          {k = 1, r = sub1},
          {k = 2, r = sub2}
        ] key (r)

      (* Abstract type with 'order type' declaration *)
      val absRel =
        relation [
          {t = AbsTag.mk 10, v = "ten"},
          {t = AbsTag.mk 20, v = "twenty"},
          {t = AbsTag.mk 10, v = "ten"}
        ] key (t)

      (* Real IEEE totalOrder: -0.0 equals +0.0, NaN canonical equality *)
      val nan = 0.0 / 0.0
      val reals =
        relation [
          {r = ~0.0, tag = "zero"},
          {r = 0.0,  tag = "zero"},
          {r = nan,  tag = "nan"},
          {r = nan,  tag = "nan"}
        ] key (r)
    in
      check "fn payload extend"
        (List.exists (fn r => #id r = 1 andalso #res r = 15) (RelRt.toRows fns2)
         andalso RelRt.size fnsProj = 2);
      check "datatype/recursive tree key" (RelRt.size trees2 = 1 andalso #lbl (hd (RelRt.toRows trees2)) = "r1");
      check "nested relation key" (RelRt.size nested = 2);
      check "order type dedup" (RelRt.size absRel = 2);
      check "real IEEE totalOrder dedup" (RelRt.size reals = 2)
    end

  fun testRuntimeD6OrderingWindowAsofAndParity () =
    let
      val base =
        relation [
          {id = 3, grp = "b", score = 30.0},
          {id = 1, grp = "a", score = 10.0},
          {id = 2, grp = "a", score = 20.0},
          {id = 4, grp = "b", score = 40.0}
        ] key (id)

      (* D6 conflict & upsert / insertWith *)
      val () = raises "RelRt.fromRows conflicting key"
        (fn RelRt.KeyConflict _ => true | _ => false)
        (fn () =>
          RelRt.fromRows (RelRt.specOf base)
            [{id = 1, grp = "a", score = 10.0},
             {id = 1, grp = "a", score = 99.0}])

      val () = raises "RelRt.insert conflicting key"
        (fn RelRt.KeyConflict _ => true | _ => false)
        (fn () => RelRt.insert {id = 1, grp = "a", score = 999.0} base)

      val idemp = RelRt.insert {id = 1, grp = "a", score = 10.0} base
      val up = RelRt.upsert {id = 1, grp = "a", score = 15.0} base
      val comb =
        RelRt.insertWith
          (fn (oldR, newR) => {id = #id oldR, grp = #grp oldR, score = #score oldR + #score newR})
          {id = 1, grp = "a", score = 5.0}
          base

      (* NaNKey strict dict check *)
      val () = raises "RelRt.realDictStrict NaNKey"
        (fn RelRt.NaNKey => true | _ => false)
        (fn () => #compare RelRt.realDictStrict (0.0 / 0.0, 1.0))

      (* lookup / rangeLookup / delete *)
      val found1 = RelRt.lookup RelRt.intDict #id 2 base
      val r23 = RelRt.rangeLookup RelRt.intDict #id (SOME 2) (SOME 3) base
      val del = RelRt.delete (fn r => #grp r = "b") base

      (* selectIndexed *)
      val idxSel =
        RelRt.selectIndexed
          [RelRt.ConstEq ("grp", fn r => #hash RelRt.stringDict (#grp r), #hash RelRt.stringDict "a", fn r => #grp r = "a")]
          (fn r => #grp r = "a")
          base

      (* orderBy, head, tail, take, drop, slice, window, rolling *)
      val ord = RelRt.orderBy [fn (a, b) => Int.compare (#id a, #id b)] base
      val top2 = RelRt.take 2 ord
      val sl = RelRt.slice (1, 2) ord
      val win = RelRt.window (1, 1) (fn (bef, cur, aft) =>
        (#id cur, List.length bef, List.length aft)) ord
      val roll = RelRt.rolling 2 (fn xs =>
        List.foldl (fn (r, s) => s + #score r) 0.0 xs) ord

      (* asofJoin *)
      val quotes =
        RelRt.orderBy [fn (a, b) => Int.compare (#ts a, #ts b)]
          (relation [
            {sym = "A", ts = 10, px = 100},
            {sym = "A", ts = 20, px = 105}
          ] key (sym, ts))
      val trades =
        RelRt.orderBy [fn (a, b) => Int.compare (#ts a, #ts b)]
          (relation [
            {sym = "A", ts = 5, qty = 1},
            {sym = "A", ts = 15, qty = 2},
            {sym = "A", ts = 25, qty = 3}
          ] key (sym, ts))
      val asofOut =
        RelRt.asofJoin RelRt.stringDict Int.compare
          (RelRt.specOf
            (relation [] : {sym : string, ts : int, qty : int, px : int option} relation key (sym, ts)))
          #sym #ts #sym #ts
          (fn (tr, qOpt) => {sym = #sym tr, ts = #ts tr, qty = #qty tr, px = Option.map #px qOpt})
          (trades, quotes)

      (* Parity bridge + formatTable *)
      val canonActual =
        V6Parity.toCanonical {
          workload = "V6_BASE",
          columns = [("id", "int"), ("grp", "string"), ("score", "real")],
          rowToCells = fn r => [V6Parity.intCell (#id r), V6Parity.stringCell (#grp r), V6Parity.realCell (#score r)]
        } base
      val canonExpected : ParityHarness.table = {
        variant = "EXPECTED",
        workload = "V6_BASE",
        ordered = false,
        columns = [("id", "int"), ("grp", "string"), ("score", "real")],
        rows = [
          [ParityHarness.CInt (IntInf.fromInt 1), ParityHarness.CStr "a", ParityHarness.CReal 10.0],
          [ParityHarness.CInt (IntInf.fromInt 2), ParityHarness.CStr "a", ParityHarness.CReal 20.0],
          [ParityHarness.CInt (IntInf.fromInt 3), ParityHarness.CStr "b", ParityHarness.CReal 30.0],
          [ParityHarness.CInt (IntInf.fromInt 4), ParityHarness.CStr "b", ParityHarness.CReal 40.0]
        ]
      }
      val () = ParityHarness.assertParity ParityHarness.defaultTol [canonExpected, canonActual]
      val tblStr = RelRt.formatTable base
    in
      check "insert idempotent" (RelRt.size idemp = 4);
      check "upsert updated" (List.exists (fn r => #id r = 1 andalso Real.== (#score r, 15.0)) (RelRt.toRows up));
      check "insertWith combined" (List.exists (fn r => #id r = 1 andalso Real.== (#score r, 15.0)) (RelRt.toRows comb));
      check "lookup" (List.length found1 = 1 andalso #id (hd found1) = 2);
      check "rangeLookup" (List.length r23 = 2);
      check "delete" (RelRt.size del = 2);
      check "selectIndexed" (RelRt.size idxSel = 2);
      check "orderBy head" (Option.map #id (RelRt.head ord) = SOME 1);
      check "take 2" (List.map #id (RelRt.orderedToList top2) = [1, 2]);
      check "slice (1,2)" (List.map #id (RelRt.orderedToList sl) = [2, 3]);
      check "window" (win = [(1, 0, 1), (2, 1, 1), (3, 1, 1), (4, 1, 0)]);
      check "rolling" (List.length roll = 4 andalso Real.== (hd roll, 10.0) andalso Real.== (List.nth (roll, 1), 30.0));
      check "asofJoin"
        (List.map (fn r => (#ts r, #px r)) (RelRt.orderedToList asofOut)
         = [(5, NONE), (15, SOME 100), (25, SOME 105)]);
      check "formatTable non-empty" (String.size tblStr > 10)
    end

  val () = (
    testCoreSyntaxAndDarwenFds ();
    testRichTypesAndOrder ();
    testRuntimeD6OrderingWindowAsofAndParity ();
    print ("V6Tests: " ^ Int.toString (!total - !failures) ^ "/" ^ Int.toString (!total) ^ " passed\n");
    if !failures > 0 then OS.Process.exit OS.Process.failure else ()
  )
end
