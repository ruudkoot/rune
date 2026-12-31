(* The C tests of operations that wait and of the timers beneath them
   (docs/runtime.md, Operations that wait): tests/runtime/io_test.c and
   timer_test.c, built of the runtime's files they stand on, with no VM. A
   build is run on each backend it has, in a directory of the test's own,
   where it makes its files; its FAIL lines fail it. *)
structure IoTests =
struct
  open Sh
  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  fun run (name, program, args) =
    Test.needs [program]
      (Test.it name {program = fromRoot program, args = fromRoot program :: args, env = NONE, dir = NONE, stdin = NONE,
                     timeout = Time.fromSeconds 600, cap = 0, cpus = 2, memory = 200, pools = [], exclusive = false, after = [],
                     judge = failLines} : Run.command Test.tree)

  fun tree () =
    tagged ["component:runtime"] (Test.describe "io"
      [tagged ["check", "test-low-level"] (Test.describe ""
         [run ("timers", "build/timer_test", []),
          (* the first backend the system gives, and what each has to do
             without the calls that came late to Linux *)
          run ("first", "build/io_test", []),
          (* a machine that has no ring says so and is done *)
          run ("uring", "build/io_test", ["--backend", "uring"]),
          run ("uring-old", "build/io_test", ["--backend", "uring", "--old"]),
          (* 4 at once, on what Linux 6.1 has *)
          run ("uring-small", "build/io_test-small", ["--backend", "uring"]),
          run ("uring-small-old", "build/io_test-small", ["--backend", "uring", "--old"]),
          run ("epoll", "build/io_test", ["--backend", "epoll"]),
          run ("epoll-old", "build/io_test", ["--backend", "epoll", "--old"]),
          run ("place", "build/io_test", ["--backend", "place"]),
          run ("alone", "build/io_test-alone", [])]),
       tagged ["vm", "nightly", "test-register-asan"] (Test.requires ["cc"] (Test.describe "asan"
         [run ("uring", "build/io_test-asan", ["--backend", "uring"]),
          run ("epoll", "build/io_test-asan", ["--backend", "epoll"]),
          run ("epoll-old", "build/io_test-asan", ["--backend", "epoll", "--old"]),
          (* what a ring and a completion port ask of io.c (tests/runtime/io_late.c) *)
          run ("late", "build/io_test-asan", ["--backend", "late"]),
          run ("place", "build/io_test-asan", ["--backend", "place"])])),
       tagged ["vm", "nightly", "portability", "test-portability"] (Test.describe "portability"
         [run ("32", "build/io_test-32", []),
          Test.requires ["qemu"] (run ("ppc64", "build/io_test-ppc64", [])),
          Test.requires ["qemu"] (run ("aarch64", "build/io_test-aarch64", []))]),
       tagged ["vm", "nightly", "windows", "test-windows", "component:windows"] (Test.requires ["windows"] (Test.describe "windows"
         [run ("port", "build/io_test.exe", ["--backend", "port"]), run ("place", "build/io_test.exe", ["--backend", "place"]),
          run ("32", "build/io_test32.exe", [])]))])

  (* under the thread sanitizer (Concurrency.tsan holds these), which has to
     be told that the child of a fork begins threads *)
  fun tsan () =
    Test.describe "io" (List.map (fn (name, args) =>
      Test.needs ["build/io_test-tsan"]
        (Test.it name {program = "/bin/sh",
                       args = ["sh", "-c", LangChecks.tsanOptions ^ "TSAN_OPTIONS=\"$TSAN_OPTIONS die_after_fork=0\"; "
                                           ^ "exec \"$RUNE_TEST_ROOT\"/build/io_test-tsan " ^ args],
                       env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 1200, cap = 0, cpus = 2, memory = 600,
                       pools = [], exclusive = false, after = [], judge = LangChecks.tsanJudge failLines} : Run.command Test.tree))
      [("uring", "--backend uring"), ("epoll", "--backend epoll"), ("late", "--backend late"), ("place", "--backend place")])
end
