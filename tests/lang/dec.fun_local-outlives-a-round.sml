(* A local function that captures a variable which a later round of simplify
   takes out of the program: f captures p, which is h1 once the test before it
   is known. f is small enough to be put at a call while it calls p, and too
   large once h1 is in p's place; its call, by g, is known a round later
   still. The f of the first round was put there, which names p: the compiler
   stopped at -O2. *)
datatype 'a opt = N | S of 'a

fun repro (n : int, b : bool) : int =
  let
    fun h1 (x : int) : int =
      let
        val a1 = x + n
        val a2 = a1 + x
        val a3 = a2 + n
        val a4 = a3 + x
        val a5 = a4 + n
        val a6 = a5 + x
        val a7 = a6 + n
        val a8 = a7 + x
        val a9 = a8 + n
        val a10 = a9 + x
      in a10 end
    fun h2 (x : int) : int = x + 100
    val p = if true then h1 else h2
    fun f (y : int) : int =
      let
        val r = p y
        val c1 = r + y
        val c2 = c1 + n
        val c3 = c2 + y
        val c4 = c3 + n
        val c5 = c4 + y
        val c6 = c5 + n
        val c7 = c6 + y
        val c8 = c7 + n
        val c9 = c8 + y
      in c9 end
    val cond = if true then true else false
    val o1 = if cond then S f else N
    val o2 = if (if b then true else true) then o1 else S f
  in
    case o2 of
      S g => g n
    | N => 0
  end

(* each step adds n once more: 1 + 10 + 9 times n *)
val () = print (Int.toString (repro (3, true)) ^ "\n")
val () = print (Int.toString (repro (4, false)) ^ "\n")
