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
val kRoleId = V9Rel.key "id" ["id"] #id _ordHash
val roleSpec = V9Rel.makeSpec {
  name = SOME "roles",
  policy = V9Rel.EagerHash,
  keys = [V9Rel.anyKey kRoleId],
  rowEqual = NONE,
  columns = [V9Rel.Col.int ("id", #id), V9Rel.Col.string ("title", #title)],
  fds = []
}
val roles = V9Rel.fromList roleSpec [{id = 1, title = "Staff"}]
val bad = V9Rel.union (emps, roles)
val () = print (Int.toString (V9Rel.size bad) ^ "\n")
