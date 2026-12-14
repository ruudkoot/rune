val kEmpId = V9Rel.key "id" ["id"] #id _ordHash
val empSpec = V9Rel.makeSpec {
  name = SOME "emps",
  policy = V9Rel.EagerHash,
  keys = [V9Rel.anyKey kEmpId],
  rowEqual = NONE,
  columns = [
    V9Rel.Col.int ("id", #id),
    V9Rel.Col.string ("name", #name),
    V9Rel.Col.int ("dept", #dept),
    V9Rel.Col.real ("salary", #salary)
  ],
  fds = [(["id"], ["name", "dept", "salary"])]
}
val emps = V9Rel.fromList empSpec [
  {id = 1, name = "Ada", dept = 10, salary = 120.0},
  {id = 2, name = "Bob", dept = 10, salary = 90.0}
]
val kDeptCode = V9Rel.key "deptCode" ["deptCode"] #deptCode _ordHash
val deptSpec = V9Rel.makeSpec {
  name = SOME "depts",
  policy = V9Rel.EagerHash,
  keys = [V9Rel.anyKey kDeptCode],
  rowEqual = NONE,
  columns = [V9Rel.Col.string ("deptCode", #deptCode), V9Rel.Col.string ("dname", #dname)],
  fds = []
}
val depts = V9Rel.fromList deptSpec [{deptCode = "10", dname = "Eng"}]
val jSpec = V9Rel.makeSpec {
  name = SOME "j",
  policy = V9Rel.EagerHash,
  keys = [V9Rel.anyKey (V9Rel.key "id" ["id"] #id _ordHash)],
  rowEqual = NONE,
  columns = [],
  fds = []
}
val bad = V9Rel.equijoinOn {
  leftKey = #dept,
  rightKey = #deptCode,
  dict = _ordHash,
  eqPairs = [("dept", "deptCode")],
  spec = jSpec,
  merge = fn (a, b) => a ++ (b \ {deptCode})
} (emps, depts)
val () = print (Int.toString (V9Rel.size bad) ^ "\n")
