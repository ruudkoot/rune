signature BAD =
sig
  val r : {id : int, name : string} relation key (name)
end

structure Impl =
struct
  val r = relation [{id = 1, name = "Ada"}] key (id)
end

structure S : BAD = Impl
