structure TestUnit =
struct
  val () = T.check ("Unit.it/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", fn () => true)
  val () = List.app (fn n => T.check ("Unit.openIt/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" ^ n, fn () => true)) ["x"]
end
