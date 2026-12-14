val kBad = V7Rel.key "cb" ["cb"] #cb _ordHash
val s = V7Rel.makeSpec {
  name = SOME "bad",
  policy = V7Rel.EagerHash,
  keys = [V7Rel.anyKey kBad],
  rowEqual = NONE,
  columns = [],
  fds = []
}
val r = V7Rel.fromList s [{id = 1, cb = fn (x : int) => x + 1}]
val () = print (Int.toString (V7Rel.size r) ^ "\n")
