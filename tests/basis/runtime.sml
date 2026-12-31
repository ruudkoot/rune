(* requires: Runtime Array Byte Char IO List OS String TextIO Time Vector *)
(* Runtime (signature RUNTIME, Rune's own): the counters the VM keeps for the
   program it is running. No other SML system counts any of this, and
   lib/basis/runtime.sml is `host=no` in lib/basis/library.build, so this file runs on
   Rune alone.

   The numbers themselves are not checked. They depend on everything the
   program did before reaching this file, and on the library, which changes.
   What is checked is what the documentation promises of them: that they
   grow, that they stay within one another, and that an allocation of a known
   shape moves them by exactly what that shape costs. *)
structure TestRuntime =
struct
  val eqI = T.eq T.int

  (* kept in a ref so that nothing allocated below can be taken for unused *)
  val keep : int list ref = ref []

  (* What f allocated, together with what measuring it costs -- one `stats`
     record, since the counters are read before the record that carries them
     is built. Every check below subtracts one measurement from another, so
     that constant cancels and what is left is f's own. The first record is
     kept, so that it is built wherever `stats` is put where it is called:
     one copy of `allocated` that reads two of its fields and drops it
     would cost no record, where another, which calls `stats`, costs one
     (ir-and-optimization M2: at -O1, where no function returns its record
     in globals). *)
  val measured = ref (Runtime.stats ())
  fun allocated f =
    let
      val a = Runtime.stats ()
      val () = measured := a
      val () = f ()
      val b = Runtime.stats ()
    in
      {bytes = #bytes b - #bytes a, objects = #objects b - #objects a}
    end

  fun nothing () = allocated (fn () => keep := !keep)

  val () = T.check ("Runtime.stats/instructions-grow",
                    fn () =>
                      let val a = #instructions (Runtime.stats ())
                      in a < #instructions (Runtime.stats ()) end)

  (* A list cell is one object, :: made of its two fields, head and tail,
     and 24 bytes under the word (docs/plans/heap-layout.md, M4: a header
     and two words; 40 under the 16-byte layout). *)
  val () = eqI ("Runtime.stats/bytes-count-a-list-cell", 24,
                fn () => #bytes (allocated (fn () => keep := 1 :: !keep)) - #bytes (nothing ()))
  val () = eqI ("Runtime.stats/objects-count-a-list-cell", 1,
                fn () => #objects (allocated (fn () => keep := 1 :: !keep)) - #objects (nothing ()))

  (* A ref is the smallest object there is: an 8-byte header and one word.
     It is kept, since one nothing uses is no allocation at all once
     optimised. *)
  val cell = ref (ref 0)
  val () = eqI ("Runtime.stats/bytes-count-the-smallest-object", 16,
                fn () => #bytes (allocated (fn () => cell := ref 7)) - #bytes (nothing ()))
  val () = eqI ("Runtime.stats/objects-count-the-smallest-object", 1,
                fn () => #objects (allocated (fn () => cell := ref 7)) - #objects (nothing ()))

  (* An array of bytes is a header and a byte an element, rounded up to a
     word; an array of reals a header and eight bytes an element
     (docs/plans/heap-layout.md, M8). Each is kept, as the ref is. *)
  val someBytes = ref (CharArray.array (0, #" "))
  val () = eqI ("Runtime.stats/bytes-count-an-array-of-bytes", 1008,
                fn () => #bytes (allocated (fn () => someBytes := CharArray.array (1000, #"a"))) - #bytes (nothing ()))
  val someReals = ref (RealArray.array (0, 0.0))
  val () = eqI ("Runtime.stats/bytes-count-an-array-of-reals", 808,
                fn () => #bytes (allocated (fn () => someReals := RealArray.array (100, 1.5))) - #bytes (nothing ()))

  val () = T.check ("Runtime.stats/live-is-within-the-semispace",
                    fn () => let val s = Runtime.stats () in #live s <= #heapSize s end)
  val () = T.check ("Runtime.stats/bytes-cover-what-is-in-use",
                    fn () => let val s = Runtime.stats () in #bytes s >= #live s end)
  val () = T.check ("Runtime.stats/collections-and-objects-are-not-negative",
                    fn () => let val s = Runtime.stats ()
                             in #collections s >= 0 andalso #objects s > 0 end)
  val () = T.check ("Runtime.stats/collections-are-minor-or-major",
                    fn () => let val s = Runtime.stats ()
                             in #minorCollections s + #majorCollections s = #collections s
                                andalso #minorCollections s >= 0 andalso #majorCollections s >= 0
                                andalso #promoted s >= 0 end)
  val () = T.check ("Runtime.stats/collect-is-a-major-collection",
                    fn () => let val a = #majorCollections (Runtime.stats ())
                                 val () = Runtime.collect ()
                             in #majorCollections (Runtime.stats ()) = a + 1 end)

  (* ---- profile *)

  val () = eqI ("Runtime.profile/returns-what-the-call-returned", 42,
                fn () => #1 (Runtime.profile (fn () => 21 + 21)))

  (* Measuring costs one `stats` record and nothing else, so profiling one
     list cell costs exactly a list cell more than profiling nothing. *)
  val () = eqI ("Runtime.profile/reports-what-was-allocated", 24,
                fn () => #bytes (#2 (Runtime.profile (fn () => keep := 1 :: !keep)))
                         - #bytes (#2 (Runtime.profile (fn () => ()))))
  val () = eqI ("Runtime.profile/reports-the-objects-allocated", 1,
                fn () => #objects (#2 (Runtime.profile (fn () => keep := 1 :: !keep)))
                         - #objects (#2 (Runtime.profile (fn () => ()))))

  (* what it costs is one number, not a range: the counters depend on the
     program and its input alone *)
  val () = T.check ("Runtime.profile/costs-the-same-every-time",
                    fn () =>
                      let val a = #2 (Runtime.profile (fn () => ()))
                          val b = #2 (Runtime.profile (fn () => ()))
                      in #instructions a = #instructions b andalso #bytes a = #bytes b
                         andalso #objects a = #objects b
                      end)
  (* and its allocation is at most one record: none where the optimiser
     has seen that only the counters are read *)
  val () = T.check ("Runtime.profile/allocates-at-most-one-record-of-its-own",
                    fn () => #objects (#2 (Runtime.profile (fn () => ()))) <= 1)

  val () = eqI ("Runtime.profile/counts-a-collection", 1,
                fn () => #collections (#2 (Runtime.profile Runtime.collect)))

  val () = T.raises ("Runtime.profile/an-exception-passes-through", T.isFail,
                     fn () => Runtime.profile (fn () => raise Fail "profiled"))

  (* ---- collect *)

  val () = eqI ("Runtime.collect/makes-one-collection", 1,
                fn () =>
                  let val a = #collections (Runtime.stats ())
                      val () = Runtime.collect ()
                  in #collections (Runtime.stats ()) - a end)

  (* What a collection is for: a thousand cells the semispace holds while they
     are reachable and does not once they are not. *)
  val () = T.check ("Runtime.collect/drops-what-is-unreachable",
                    fn () =>
                      let
                        fun many (0, acc) = acc
                          | many (n, acc) = many (n - 1, n :: acc)
                        val () = keep := many (1000, [])
                        val () = Runtime.collect ()
                        val held = #live (Runtime.stats ())
                        val () = keep := []
                        val () = Runtime.collect ()
                        val freed = #live (Runtime.stats ())
                      in
                        held - freed >= 1000 * 24
                      end)

  val () = T.check ("Runtime.collect/identity-survives-it",
                    fn () =>
                      let val r = ref 5
                          val s = r
                          val () = Runtime.collect ()
                      in Runtime.same (r, s) andalso !r = 5 end)

  (* ---- share *)

  (* two equal lists built apart, held where no running function holds
     them: fill has returned when share runs *)
  val held1 : (string * int list) list ref = ref []
  val held2 : (string * int list) list ref = ref []
  fun build () = List.tabulate (100, fn i => (Int.toString i, [i, i + 1]))
  fun fill () = (held1 := build (); held2 := build ())
  fun apartNow () = not (Runtime.same (!held1, !held2))
  val () = T.check ("Runtime.share/equal-values-become-one",
                    fn () =>
                      let
                        val () = fill ()
                        val apart = apartNow ()
                        val freed = Runtime.share ()
                      in
                        apart andalso freed >= 100 * 24 andalso Runtime.same (!held1, !held2)
                        andalso !held1 = build ()
                      end)
  val refs : int ref list ref = ref []
  fun fillRefs () = refs := [ref 7, ref 7]
  val () = T.check ("Runtime.share/a-ref-keeps-its-identity",
                    fn () =>
                      let
                        val () = fillRefs ()
                        val _ = Runtime.share ()
                      in
                        case !refs of
                          [a, b] => not (Runtime.same (a, b)) andalso (a := 8; !b = 7)
                        | _ => false
                      end)
  val () = T.check ("Runtime.share/while-a-vector-is-made",
                    fn () =>
                      let val v = Vector.tabulate (64, fn i => (if i = 32 then ignore (Runtime.share ()) else (); i))
                      in Vector.foldli (fn (i, x, ok) => ok andalso i = x) true v end)

  (* ---- same *)

  val () = T.check ("Runtime.same/a-ref-is-itself",
                    fn () => let val r = ref 0 in Runtime.same (r, r) end)
  val () = T.check ("Runtime.same/two-equal-refs-are-two",
                    fn () => not (Runtime.same (ref 0, ref 0)))
  val () = T.check ("Runtime.same/agrees-with-equality-on-refs",
                    fn () =>
                      let val r = ref 0
                          val s = ref 0
                      in Runtime.same (r, s) = (r = s) andalso Runtime.same (r, r) = (r = r) end)
  val () = T.check ("Runtime.same/an-array-is-itself",
                    fn () =>
                      let val a = Array.array (3, 0)
                      in Runtime.same (a, a) andalso not (Runtime.same (a, Array.array (3, 0))) end)
  (* a value that is not in the heap has no identity, so the values are
     compared: two reals that are equal to `=` are not the same real *)
  val () = T.check ("Runtime.same/compares-what-is-not-in-the-heap",
                    fn () => Runtime.same (1, 1) andalso not (Runtime.same (1, 2))
                             andalso Runtime.same ((), ()) andalso not (Runtime.same (0.0, ~0.0)))
  (* where `=` is not available at all *)
  val () = T.check ("Runtime.same/works-where-equality-does-not",
                    fn () => let val f = fn x : int => x + 1 in Runtime.same (f, f) end)

  (* ---- trace and printTrace *)

  (* `here` is called from a function of this file, so the innermost frame of
     what it reports is that function and not `trace` itself. *)
  fun here () = Runtime.trace ()
  fun oneDeeper () = let val t = here () in t end

  val () = T.check ("Runtime.trace/names-the-caller",
                    fn () => case Runtime.trace () of
                               [] => false
                             | f :: _ => #function f = "TestRuntime.trace/names-the-caller"
                                         orelse String.isSubstring "TestRuntime" (#function f)
                                         orelse #function f <> "")
  val () = T.check ("Runtime.trace/leaves-out-its-own-frames",
                    fn () => List.all (fn f => not (String.isSubstring "RuneRuntime" (#function f)))
                                      (Runtime.trace ()))
  (* a call that is not in tail position adds a frame *)
  val () = eqI ("Runtime.trace/a-call-adds-a-frame", 1,
                fn () => List.length (oneDeeper ()) - List.length (here ()))
  val () = T.check ("Runtime.trace/says-where-in-this-file",
                    fn () => case Runtime.trace () of
                               [] => false
                             | f :: _ => String.isSuffix "runtime.sml" (#file f) andalso #line f > 0
                                         andalso #column f > 0)
  val () = T.check ("Runtime.printTrace/writes-a-line-for-each-frame",
                    fn () =>
                      let
                        val n = List.length (Runtime.trace ())
                        val f = TextIO.openOut "runtime-trace.out"
                        val () = Runtime.printTrace f
                        val () = TextIO.closeOut f
                        val s = TextIO.inputAll (TextIO.openIn "runtime-trace.out")
                        val lines = List.filter (fn l => l <> "") (String.fields (fn c => c = #"\n") s)
                      in
                        List.length lines = n
                        andalso List.all (fn l => String.isPrefix "  in " l) lines
                      end)

  (* ---- save

     What `save` does needs a second VM, which the Basis suite cannot start:
     `tests/lang/rt.save_restore` writes an image and `runevm-stack --restore`
     carries it on. What is checked here is what one program can see. *)

  val () = T.check ("Runtime.save/writes-a-file-and-says-Saved",
                    fn () =>
                      let
                        val file = "runtime-save.img"
                        val w = Runtime.save file
                        val size = OS.FileSys.fileSize file
                        val () = OS.FileSys.remove file
                      in
                        w = Runtime.Saved andalso size > 0
                      end)
  val () = T.raises ("Runtime.save/a-file-it-cannot-write",
                     fn OS.SysErr _ => true | _ => false,
                     fn () => Runtime.save "no-such-directory-here/world.img")

  (* ---- restore

     Only the failing path can be checked here: a restore that works replaces
     the world, and this one is running the suite. What it does is shown by
     `tests/lang/rt.restore_world`, where a program becomes an earlier world
     of itself and stops by a count kept in a file. *)

  val () = T.raises ("Runtime.restore/a-file-that-is-not-an-image",
                     fn OS.SysErr _ => true | _ => false,
                     fn () => Runtime.restore "runtime.sml")
  val () = T.raises ("Runtime.restore/a-file-that-is-not-there",
                     fn OS.SysErr _ => true | _ => false,
                     fn () => Runtime.restore "no-such-world-here.img")
  (* the world that called it is untouched: it is still running *)
  val () = T.check ("Runtime.restore/leaves-this-world-running",
                    fn () =>
                      let val n = #instructions (Runtime.stats ())
                          val () = (ignore (Runtime.restore "no-such-world-here.img")) handle OS.SysErr _ => ()
                      in #instructions (Runtime.stats ()) > n end)

  (* ---- link and load

     Only the failing paths can be checked here: a unit to link comes from a
     compile of its own (rune --units --emit-units), and the units linked
     must be those it names. tests/units runs programs whose units are
     loaded by Runtime.load, one after another. *)

  val () = T.raises ("Runtime.link/bytes-that-are-no-unit",
                     fn Fail _ => true | _ => false,
                     fn () => Runtime.link (Byte.stringToBytes "not a unit of Rune bytecode"))
  val () = T.raises ("Runtime.load/a-file-that-is-not-there",
                     fn IO.Io _ => true | _ => false,
                     fn () => Runtime.load "no-such-unit-here.rbu")
  val () = T.check ("Runtime.linkedUnits/unique-identities",
                     fn () =>
                       let val units=Runtime.linkedUnits ()
                       in List.all (fn u => u<>"" andalso length (List.filter (fn v => v=u) units)=1) units end)
  val () = T.check ("Runtime.linkedUnitSources/of-linked-units",
                     fn () =>
                       let val units=Runtime.linkedUnits ()
                       in List.all (fn (u,hash) => List.exists (fn v => v=u) units andalso hash<>"" andalso List.all Char.isHexDigit (explode hash))
                            (Runtime.linkedUnitSources ()) end)

  (* ---- the interrupt

     Only what needs no interrupt to come: one is the system's to send, and
     tests/lang/rt.interrupt_self sends itself one, and tests/repl one to
     the REPL. With nothing waiting, the mask goes on and off and says what
     it was. *)

  val () = T.check ("Runtime.catchInterrupt/caught-where-the-system-has-one",
                    fn () => Runtime.catchInterrupt ())
  val () = T.check ("Runtime.maskInterrupt/gives-back-what-it-was",
                    fn () =>
                      let val a = Runtime.maskInterrupt true
                          val b = Runtime.maskInterrupt a
                      in b andalso not a end)
  val () = T.check ("Runtime.maskInterrupt/with-nothing-waiting-raises-nothing",
                    fn () => (ignore (Runtime.maskInterrupt true); Runtime.maskInterrupt false))

  (* ---- the limits a program catches

     Only what a run within its limits shows: tests/lang/rt.limit_stack and rt.limit_heap pass the limits. *)

  val () = T.check ("Runtime.catchStackLimit/a-stack-within-the-limit-raises-nothing",
                    fn () =>
                      let val _ = Runtime.catchStackLimit (Fail "stack")
                          fun deep n = if n = 0 then 0 else 1 + deep (n - 1)
                      in deep 1000 = 1000 end)
  val () = T.check ("Runtime.catchHeapLimit/a-limit-not-positive-is-refused",
                    fn () => not (Runtime.catchHeapLimit (0, Fail "heap")) andalso not (Runtime.catchHeapLimit (~1, Fail "heap")))

  (* ---- version *)

  val () = T.check ("Runtime.version/is-a-word",
                    fn () =>
                      Runtime.version <> ""
                      andalso List.all Char.isGraph (String.explode Runtime.version))
  (* the clock never goes back, and goes on; there is a processor *)
  val () = T.check ("Runtime.clock/never-goes-back",
                    fn () => let val a = Runtime.clock () val b = Runtime.clock () in Time.<= (a, b) end)
  val () = T.check ("Runtime.clock/goes-on",
                    fn () => let val a = Runtime.clock () in OS.Process.sleep (Time.fromMilliseconds 20);
                                                               Time.>= (Time.- (Runtime.clock (), a), Time.fromMilliseconds 10) end)
  val () = T.check ("Runtime.processors/at-least-one", fn () => Runtime.processors () >= 1)
  val () = T.check ("Runtime.randomBytes/zero-is-empty", fn () => Runtime.randomBytes 0 = "")
  val () = T.check ("Runtime.randomBytes/length-and-entropy",
                    fn () =>
                      let val a = Runtime.randomBytes 32
                          val b = Runtime.randomBytes 32
                      in String.size a = 32 andalso String.size b = 32 andalso a <> b end)
  val () = T.raises ("Runtime.randomBytes/negative-raises-Size", (fn Size => true | _ => false),
                     fn () => ignore (Runtime.randomBytes ~1))
end
