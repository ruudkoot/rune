signature A =
sig
  datatype c = X | Y
  val each : (c -> 'a) -> 'a list
  val name : c -> string
end
structure A :> A =
struct
  datatype c = X | Y
  fun name X = "x" | name Y = "y"
  fun each f = [f X, f Y]
end
