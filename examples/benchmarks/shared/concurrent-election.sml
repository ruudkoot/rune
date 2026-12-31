(* An election in a ring of FIBERS members, SIZE times (Chang and Roberts,
   1979): what does not depend on how the members are run. Each sends its number
   to the next, a number goes on from a member with a smaller one, and the
   greatest, which comes home, goes round once more as the winner. How far a
   number goes, and so what each member receives, is the same on every schedule;
   the order is not, so what a member makes of its messages is a sum. *)
structure Election =
struct
  datatype message = Number of int | Winner of int

  (* what a member did: the messages it received and their sum *)
  type part = {messages : int, sum : int}
  val none : part = {messages = 0, sum = 0}
  fun plus (a : part, b : part) : part =
    {messages = #messages a + #messages b, sum = (#sum a + #sum b) mod Concurrent.modulus}

  (* the greatest ring whose numbers are worked out in 31 bits *)
  fun members (name, fibers) =
    if fibers < 1 orelse fibers > 30000 then raise Fail (name ^ " wants 1 to 30000 members") else fibers

  (* the numbers of the members in an election, each other than all others, and
     others in each election *)
  fun number (fibers, election) =
    let
      fun gcd (a, 0) = a | gcd (a, b) = gcd (b, a mod b)
      fun prime k = if gcd (k, fibers) = 1 then k else prime (k + 1)
      val step = prime (fibers div 2 + 1 + election)
    in fn me => me * (step mod fibers) mod fibers + 1 end

  (* GRAIN steps of work for a message with the number n at the member `me` *)
  fun work (me, grain, n) =
    let fun go (0, s) = Concurrent.high (s, 0w4) | go (k, s) = go (k - 1, Concurrent.next s)
    in go (grain, Word32.fromInt (me * 1021 + n)) end

  (* What a member with the number `mine` does with a message: the message for
     the next, if there is one, and its part with this message in it. *)
  fun receive (me, grain, mine, message, part) =
    let fun done n = plus (part, {messages = 1, sum = work (me, grain, n)})
    in
      case message of
        Number n => (if n > mine then SOME (Number n) else if n = mine then SOME (Winner n) else NONE, done n)
      | Winner n => (if n = mine then NONE else SOME (Winner n), done n)
    end

  fun result (fibers, size, {messages, sum} : part) =
    "election: " ^ Int.toString fibers ^ " fibers, " ^ Int.toString size ^ " elections, " ^ Int.toString messages
    ^ " messages, sum " ^ Int.toString sum
end
