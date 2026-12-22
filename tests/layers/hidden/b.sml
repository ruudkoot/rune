structure B =
struct
  structure X = A
  datatype d = D of A.c | E
  fun show (D c) = A.name c | show E = "e"
  val all = E :: A.each D
end
