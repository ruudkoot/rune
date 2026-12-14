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
val kDeptId = V7Rel.key "id" ["id"] #id _ordHash
val deptSpec = V7Rel.makeSpec {
  name = SOME "depts",
  policy = V7Rel.EagerHash,
  keys = [V7Rel.anyKey kDeptId],
  rowEqual = NONE,
  columns = [V7Rel.Col.int ("id", #id), V7Rel.Col.string ("dname", #dname)],
  fds = []
}
val depts = V7Rel.fromList deptSpec [{id = 10, dname = "Eng"}]
val () =
  let
    val kOut = V7Rel.key "dname" ["dname"] #dname _ordHash
    val prodSpec = V7Rel.makeSpec {
      name = SOME "prod",
      policy = V7Rel.EagerHash,
      keys = [V7Rel.anyKey kOut],
      rowEqual = NONE,
      columns = [],
      fds = []
    }
    val bad = V7Rel.product prodSpec (fn (a, b) => a ++ b) (emps, depts)
  in
    print (Int.toString (V7Rel.size bad) ^ "\n")
  end
