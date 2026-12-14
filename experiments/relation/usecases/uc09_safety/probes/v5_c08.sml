val opTy : (int -> int) V5.custom_ty = V5.mkOpaqueTy "fn" (fn _ => "<fn>")
val bad = V5.fromRows {
  columns = [("id", "int"), ("cb", "fn")],
  keys = [["cb"]],
  nanPolicy = V5.TotalOrder
} [
  [V5.CInt (IntInf.fromInt 1), #wrap opTy (fn x => x + 1)],
  [V5.CInt (IntInf.fromInt 2), #wrap opTy (fn x => x + 2)]
]
val () = print ("rows=" ^ Int.toString (V5.size bad) ^ "\n")
