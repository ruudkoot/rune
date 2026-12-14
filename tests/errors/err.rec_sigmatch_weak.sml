structure S : sig
  val f : 'a -> int
end = struct
  fun f r = #x r
end
