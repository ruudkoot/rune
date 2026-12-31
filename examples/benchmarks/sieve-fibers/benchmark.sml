(* The chain of filters of shared/concurrent-sieve.sml, a fiber for each and a
   channel between neighbours. A filter is made for the first number that
   reaches the end of the chain, which is a prime; it tells the prime and lets
   through what the prime does not divide. *)
structure Benchmark =
struct
  structure Channel = Fibers.Channel
  structure Mailbox = Fibers.Mailbox

  val name = "sieve-fibers"
  fun run args =
    let
      val (wanted, grain, _) = Concurrent.arguments name args
      val primes : int Mailbox.mailbox = Mailbox.new ()
      (* the program ends with its last prime, wherever the numbers above it are *)
      fun generate (out, n) = (Channel.send (out, Sieve.batch (n, grain)); generate (out, n + Int.max (1, grain)))
      fun filter inp () =
        case Channel.receive inp of
          [] => filter inp ()
        | p :: rest =>
            let
              val out = Channel.new ()
              fun on [] = ()
                | on numbers = Channel.send (out, numbers)
              fun go () = (on (Sieve.pass (p, Channel.receive inp)); go ())
            in
              Mailbox.send (primes, p);
              ignore (Fiber.spawn (filter out));
              on (Sieve.pass (p, rest));
              go ()
            end
      fun collect (0, last, sum) = (last, sum)
        | collect (k, _, sum) = let val p = Mailbox.receive primes in collect (k - 1, p, sum + p) end
      val first = Channel.new ()
      val _ = Fiber.spawn (filter first)
      val _ = Fiber.spawn (fn () => generate (first, 2))
      val (last, sum) = collect (wanted, 0, 0)
    in Sieve.result (wanted, last, sum) end
end
