val kBad = V9Rel.key "cb" ["cb"] #cb _ordHash
val s = V9Rel.makeSpec {
  name = SOME "bad",
  policy = V9Rel.EagerHash,
  keys = [V9Rel.anyKey kBad],
  rowEqual = NONE,
  columns = [],
  fds = []
}
val r = V9Rel.fromList s [{id = 1, cb = fn (x : int) => x + 1}]
val () = print (Int.toString (V9Rel.size r) ^ "\n")
