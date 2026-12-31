(* The program of the test vm-files/foreign: foreign memory read into a heap
   that has no room for its bytes *)
val n = 40000000
val () =
  let
    val buffer = ForeignMemory.allocate n
    val read = Int.toString (size (ForeignMemory.read (buffer, 0, n))) handle RuneForeign.Error _ => "RuneForeign.Error"
  in ForeignMemory.release buffer; print (read ^ "\n") end
