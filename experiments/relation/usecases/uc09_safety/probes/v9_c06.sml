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
val kDeptId = V9Rel.key "id" ["id"] #id _ordHash
val deptSpec = V9Rel.makeSpec {
  name = SOME "depts",
  policy = V9Rel.EagerHash,
  keys = [V9Rel.anyKey kDeptId],
  rowEqual = NONE,
  columns = [V9Rel.Col.int ("id", #id), V9Rel.Col.string ("dname", #dname)],
  fds = []
}
val depts = V9Rel.fromList deptSpec [{id = 10, dname = "Eng"}]
val () =
  let
    val kOut = V9Rel.key "dname" ["dname"] #dname _ordHash
    val prodSpec = V9Rel.makeSpec {
      name = SOME "prod",
      policy = V9Rel.EagerHash,
      keys = [V9Rel.anyKey kOut],
      rowEqual = NONE,
      columns = [],
      fds = []
    }
    val bad = V9Rel.product prodSpec (fn (a, b) => a ++ b) (emps, depts)
  in
    print (Int.toString (V9Rel.size bad) ^ "\n")
  end
