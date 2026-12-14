type emp = {id : int, name : string, dept : int, salary : real}
val empCodec : emp V5.codec = {
  columns = [("id", "int"), ("name", "string"), ("dept", "int"), ("salary", "real")],
  encode = fn r => [
    V5.CInt (IntInf.fromInt (#id r)),
    V5.CStr (#name r),
    V5.CInt (IntInf.fromInt (#dept r)),
    V5.CReal (#salary r)
  ],
  decode = fn [V5.CInt i, V5.CStr n, V5.CInt d, V5.CReal s] =>
        {id = IntInf.toInt i, name = n, dept = IntInf.toInt d, salary = s}
    | _ => raise Fail "bad emp"
}
val emps = V5.fromList {codec = empCodec, keys = [["id"]], nanPolicy = V5.TotalOrder} [
  {id = 1, name = "Ada", dept = 10, salary = 120.0},
  {id = 2, name = "Bob", dept = 10, salary = 90.0}
]
type role_rec = {id : int, title : string}
val roleCodec : role_rec V5.codec = {
  columns = [("id", "int"), ("title", "string")],
  encode = fn r => [V5.CInt (IntInf.fromInt (#id r)), V5.CStr (#title r)],
  decode = fn [V5.CInt i, V5.CStr t] => {id = IntInf.toInt i, title = t}
    | _ => raise Fail "bad role"
}
val roles = V5.fromList {codec = roleCodec, keys = [["id"]], nanPolicy = V5.TotalOrder} [
  {id = 1, title = "Staff"}
]
val bad = V5.union (emps, roles)
val () = print (Int.toString (V5.size bad) ^ "\n")
