datatype leaf = d of int | v
fun pair (one : leaf, two : int) =
  let
    val both = (two, one)
  in
    both
  end
