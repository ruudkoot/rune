val kEmpId = V7Rel.key "id" ["id"] #id _ordHash
val empSpec = V7Rel.makeSpec {
  name = SOME "emps",
  policy = V7Rel.EagerHash,
  keys = [V7Rel.anyKey kEmpId],
  rowEqual = NONE,
  columns = [
    V7Rel.Col.int ("id", #id),
    V7Rel.Col.string ("name", #name),
    V7Rel.Col.int ("dept", #dept),
    V7Rel.Col.real ("salary", #salary)
  ],
  fds = [(["id"], ["name", "dept", "salary"])]
}
val emps = V7Rel.fromList empSpec [
  {id = 1, name = "Ada", dept = 10, salary = 120.0},
  {id = 2, name = "Bob", dept = 10, salary = 90.0}
]
val kDeptCode = V7Rel.key "deptCode" ["deptCode"] #deptCode _ordHash
val deptSpec = V7Rel.makeSpec {
  name = SOME "depts",
  policy = V7Rel.EagerHash,
  keys = [V7Rel.anyKey kDeptCode],
  rowEqual = NONE,
  columns = [V7Rel.Col.string ("deptCode", #deptCode), V7Rel.Col.string ("dname", #dname)],
  fds = []
}
val depts = V7Rel.fromList deptSpec [{deptCode = "10", dname = "Eng"}]
val jSpec = V7Rel.makeSpec {
  name = SOME "j",
  policy = V7Rel.EagerHash,
  keys = [V7Rel.anyKey (V7Rel.key "id" ["id"] #id _ordHash)],
  rowEqual = NONE,
  columns = [],
  fds = []
}
val bad = V7Rel.equijoinOn {
  leftKey = #dept,
  rightKey = #deptCode,
  dict = _ordHash,
  eqPairs = [("dept", "deptCode")],
  spec = jSpec,
  merge = fn (a, b) => a ++ (b \ {deptCode})
} (emps, depts)
val () = print (Int.toString (V7Rel.size bad) ^ "\n")
