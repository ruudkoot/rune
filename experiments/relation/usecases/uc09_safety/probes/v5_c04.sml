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
val depts = V5.fromRows {
  columns = [("deptCode", "string"), ("dname", "string")],
  keys = [["deptCode"]],
  nanPolicy = V5.TotalOrder
} [[V5.CStr "10", V5.CStr "Eng"]]
val bad = V5.equijoinRows {leftCols = ["dept"], rightCols = ["deptCode"]} (emps, depts)
val () = print ("rows=" ^ Int.toString (V5.size bad) ^ "\n")
