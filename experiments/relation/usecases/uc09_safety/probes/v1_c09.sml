type emp = {id : int, name : string, dept : int, salary : real}
val kId : (emp, int) V1Rel.key =
  V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}
val empSpec : emp V1Rel.spec =
  V1Rel.spec {
    name = SOME "emps",
    policy = V1Rel.EagerHash,
    keys = [V1Rel.anyKey kId],
    rowEqual = SOME (fn (a, b) =>
      #id a = #id b andalso #name a = #name b
      andalso #dept a = #dept b andalso Real.== (#salary a, #salary b)),
    columns = [
      V1Rel.Col.int ("id", #id),
      V1Rel.Col.string ("name", #name),
      V1Rel.Col.int ("dept", #dept),
      V1Rel.Col.real ("salary", #salary)
    ],
    fds = [(["id"], ["name", "dept", "salary"])]
  }
val emps : emp V1Rel.rel =
  V1Rel.fromList empSpec [
    {id = 1, name = "Ada", dept = 10, salary = 120.0},
    {id = 2, name = "Bob", dept = 10, salary = 90.0}
  ]
type dept_only = {dept : int}
val kDept : (dept_only, int) V1Rel.key =
  V1Rel.uniqueKey {name = "dept", get = #dept, ordHash = OrdHash.int}
val deptOnlySpec = V1Rel.spec {
  name = SOME "dept_only",
  policy = V1Rel.EagerHash,
  keys = [V1Rel.anyKey kDept],
  rowEqual = SOME (fn (a, b) => #dept a = #dept b),
  columns = [V1Rel.Col.int ("dept", #dept)],
  fds = []
}
val bad = V1Rel.project {spec = deptOnlySpec, map = fn r => {dept = #dept r}} emps
val () = print ("projected size=" ^ Int.toString (V1Rel.size bad) ^ "\n")
