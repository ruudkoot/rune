(* A text of N bytes, N a power of two, copied through its terminator: check.sml
   holds the instructions that a byte costs. *)
val n=valOf(Int.fromString(hd(CommandLine.arguments())))
fun grown text=if size text<n then grown(text ^ text) else text
val text=grown "a" ^ "\000"
val buffer=ForeignMemory.fromBytes(text ^ "beyond")
val ()=if ForeignMemory.terminated{buffer=buffer,unitBytes=1}=text then () else raise Fail "text"
val ()=ForeignMemory.release buffer
