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
val bad = V7Rel.project {
  keep = ["dept"],
  spec = NONE,
  proj = fn r => r \ {id, name, salary}
} emps
val () = print (Int.toString (V7Rel.size bad) ^ "\n")
