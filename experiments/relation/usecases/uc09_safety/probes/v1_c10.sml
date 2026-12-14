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
type proj = {id : int, name : string}
val kProj : (proj, int) V1Rel.key =
  V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}
val pSpec = V1Rel.simpleSpec {policy = V1Rel.EagerHash, primary = V1Rel.anyKey kProj, rowEqual = NONE}
val p = V1Rel.project {spec = pSpec, map = fn r => {id = #id r, name = #name r}} emps
val bad = V1Rel.select (fn r => #salary r > 100.0) p
val () = print (Int.toString (V1Rel.size bad) ^ "\n")
