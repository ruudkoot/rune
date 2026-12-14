type emp = {id : int, name : string, dept : int, salary : real}
val empOrd : emp OrdHash.t =
  OrdHash.contramap
    (fn r => (#id r, (#name r, (#dept r, #salary r))),
     fn r => Int.toString (#id r))
    (OrdHash.pair (OrdHash.int,
      OrdHash.pair (OrdHash.string,
        OrdHash.pair (OrdHash.int, OrdHash.realTotal))))

structure EmpSchema : SCHEMA =
struct
  type row = emp
  type key_spec = emp SchemaKey.key_spec
  val tableName = "emps"
  val rowOrd = empOrd
  val columns = [("id", "int"), ("name", "string"), ("dept", "int"), ("salary", "real")]
  val keys = [SchemaKey.make {name = "id", get = #id, ord = OrdHash.int}]
  fun toCells r = [
    ParityHarness.CInt (IntInf.fromInt (#id r)),
    ParityHarness.CStr (#name r),
    ParityHarness.CInt (IntInf.fromInt (#dept r)),
    ParityHarness.CReal (#salary r)
  ]
  fun fromCells [ParityHarness.CInt i, ParityHarness.CStr n, ParityHarness.CInt d, ParityHarness.CReal s] =
        SOME {id = IntInf.toInt i, name = n, dept = IntInf.toInt d, salary = s}
    | fromCells _ = NONE
end

structure EmpTable = SchemaTableFn (structure Schema = EmpSchema)
val emps = EmpTable.fromList [
  {id = 1, name = "Ada", dept = 10, salary = 120.0},
  {id = 2, name = "Bob", dept = 10, salary = 90.0}
]
type proj = {id : int, name : string}
val projOrd : proj OrdHash.t =
  OrdHash.contramap (fn r => (#id r, #name r), #name)
    (OrdHash.pair (OrdHash.int, OrdHash.string))
val p = EmpTable.project projOrd (fn r => {id = #id r, name = #name r}) emps
val bad = BoolRel.select (fn r => #salary r > 100.0) p
val () = print (Int.toString (BoolRel.supportSize bad) ^ "\n")
