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

val s1 = select emps (dept = 10 andalso bonus = dept)
val p1 = project emps {name, dept}
val ext = extend emps {tag = dept * 10, twice = tag + bonus}
val ren = rename depts {dept = deptId, dname = deptName}

val eA = project (select emps (dept = 10)) {id, name}
val eB = project (select emps (bonus = 20)) {id, name}
val u = eA union eB
val d = eA difference eB
val i = eA intersect eB

val nat = naturalJoin emps depts
val eqj = equijoin emps ren on (dept = deptId)
val thj = thetaJoin emps ren on (id < 3 andalso dept = deptId)
val semi = semijoin emps depts
val anti = antijoin emps depts
val lj = leftJoin emps depts
val rj = rightJoin emps depts
val fj = fullJoin emps depts

val pr = product (relation [{a = 1}, {a = 2}] key (a)) (relation [{b = "x"}] key (b))

val taken =
  relation [
    {st = "Ada", c = "CS1"},
    {st = "Ada", c = "CS2"},
    {st = "Bob", c = "CS1"}
  ] key (st, c)
val req = relation [{c = "CS1"}, {c = "CS2"}] key (c)
val grads = divide taken by req

val grp =
  groupby emps by (dept) {
    cnt = count,
    uniq = countDistinct bonus,
    tot = sum bonus,
    avgB = avg bonus,
    mn = min bonus,
    mx = max bonus,
    n = List.length rows
  }

val emptyProj = project (relation [{a = 1}, {a = 2}]) {}
val divUnitYes = divide req by req
val divUnitNo = divide (relation [{c = "CS1"}] key (c)) by req

val boomed = ref false
fun boom () = (boomed := true; 1)
val scFalse = select emps (false andalso id = boom ())
val scEmpty = select (relation [] : {id : int} relation key (id)) (id = boom ())

val () = (
  print ("s1=" ^ Int.toString (RelRt.size s1) ^ "\n");
  print ("p1=" ^ Int.toString (RelRt.size p1) ^ "\n");
  print ("ext=" ^ Bool.toString (List.exists (fn r => #id r = 2 andalso #twice r = 120) (RelRt.toRows ext)) ^ "\n");
  print ("udi=" ^ Int.toString (RelRt.size u) ^ "," ^ Int.toString (RelRt.size d) ^ "," ^ Int.toString (RelRt.size i) ^ "\n");
  print ("joins=" ^ Int.toString (RelRt.size nat) ^ "," ^ Int.toString (RelRt.size eqj) ^ "," ^ Int.toString (RelRt.size thj) ^ "\n");
  print ("sa=" ^ Int.toString (RelRt.size semi) ^ "," ^ Int.toString (RelRt.size anti) ^ "\n");
  print ("lrf=" ^ Int.toString (RelRt.size lj) ^ "," ^ Int.toString (RelRt.size rj) ^ "," ^ Int.toString (RelRt.size fj) ^ "\n");
  print ("pr=" ^ Int.toString (RelRt.size pr) ^ "\n");
  print ("div=" ^ #st (hd (RelRt.toRows grads)) ^ "\n");
  print ("grp=" ^ Int.toString (RelRt.size grp) ^ "\n");
  print ("emptyRec=" ^ Int.toString (RelRt.size emptyProj) ^ "," ^ Int.toString (RelRt.size divUnitYes) ^ "," ^ Int.toString (RelRt.size divUnitNo) ^ "\n");
  print ("sc=" ^ Int.toString (RelRt.size scFalse) ^ "," ^ Int.toString (RelRt.size scEmpty) ^ "," ^ Bool.toString (!boomed) ^ "\n")
)
