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
val pSpec = V9Rel.makeSpec {
  name = SOME "p",
  policy = V9Rel.EagerHash,
  keys = [V9Rel.anyKey (V9Rel.key "id" ["id"] #id _ordHash)],
  rowEqual = NONE,
  columns = [V9Rel.Col.int ("id", #id), V9Rel.Col.string ("name", #name)],
  fds = []
}
val p = V9Rel.project {
  keep = ["id", "name"],
  spec = SOME pSpec,
  proj = fn r => r \ {dept, salary}
} emps
val bad = V9Rel.select (fn r => #salary r > 100.0) p
val () = print (Int.toString (V9Rel.size bad) ^ "\n")
