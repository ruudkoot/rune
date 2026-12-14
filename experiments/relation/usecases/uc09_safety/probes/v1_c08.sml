type fn_row = {id : int, cb : int -> int}
val kBad : (fn_row, int -> int) V1Rel.key =
  V1Rel.uniqueKey {name = "cb", get = #cb, ordHash = OrdHash.int}
