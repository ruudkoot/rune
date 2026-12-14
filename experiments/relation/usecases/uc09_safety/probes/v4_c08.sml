type fn_row = {id : int, cb : int -> int}
val badKey : fn_row SchemaKey.key_spec =
  SchemaKey.make {name = "cb", get = #cb, ord = OrdHash.int}
