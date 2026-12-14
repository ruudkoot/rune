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
val bad = V9Rel.extend {
  newAttr = "salary",
  deps = ["salary"],
  spec = empSpec,
  f = fn r => {r with salary = #salary r * 1.1}
} emps
val () = print (Int.toString (V9Rel.size bad) ^ "\n")
