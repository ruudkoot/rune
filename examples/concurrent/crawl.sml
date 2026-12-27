(* A crawler over a site that is made up: a mailbox of pages to fetch, eight
   fibers that fetch them, each page once, and a time by which it is to be over.

   A page takes a millisecond or two to come, and names others. Who fetches one
   sleeps meanwhile, so eight pages take no longer than one. *)
val pages = 200
fun links page = List.filter (fn p => p < pages) [2 * page + 1, 2 * page + 2, page * page mod pages]
fun fetch page = (OS.Process.sleep (Time.fromMilliseconds (Int.toLarge (1 + page mod 2))); links page)

fun crawl deadline =
  let
    val wanted = Mailbox.new () and seen = Atomic.new [0] and left = Atomic.new 1 and fetched = Atomic.new 0
    val over = Promise.new ()
    (* whether nobody came for the page before *)
    fun first page =
      let val known = Atomic.ticket seen
      in
        not (List.exists (fn p => p = page) (Atomic.value known))
        andalso (Atomic.compareAndSet (seen, known, page :: Atomic.value known) orelse first page)
      end
    fun ask page = if first page then (ignore (Atomic.fetchAdd (left, 1)); Mailbox.send (wanted, page)) else ()
    fun work () =
      (List.app ask (fetch (Mailbox.receive wanted));
       ignore (Atomic.fetchAdd (fetched, 1));
       if Atomic.fetchAdd (left, ~1) = 1 then Promise.fulfil (over, ()) else ();
       work ())
  in
    Mailbox.send (wanted, 0);
    Scope.runUntil (deadline, fn s =>
      (List.app (fn _ => Scope.fork (s, work)) (List.tabulate (8, fn i => i));
       Promise.await over;
       (* they wait for pages that will not come *)
       Scope.cancel s;
       Atomic.get fetched))
  end

fun soon ms = Time.+ (Runtime.clock (), Time.fromMilliseconds ms)
val () = print ("pages: " ^ Int.toString (crawl (soon 60000)) ^ "\n")
val () = print ("in no time: " ^ ((Int.toString (crawl (soon 0))) handle Scope.Deadline => "not over") ^ "\n")
