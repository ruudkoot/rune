(* libraries: test/unit graph collections random tensor sparse *)
(* M22 scale benchmark suite for lib/graph:
   CSR build, BFS, SCC, k-core, PageRank, Louvain, Leiden, and Kadabra sampled
   betweenness on 10^5 - 10^6 edge RMAT, Barabasi-Albert, and Erdos-Renyi graphs.

   Default invocation (no --bench argument) runs fast (< 2s) unit smoke checks
   under Test.describe "graph/bench" + Main so `make test-lib` stays fast.
   Passing `--bench` runs full -O2 scale workloads suitable for `bin/runevm --count`. *)
structure GraphBench =
struct
  val check = Expect.that

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun printMdHeader () : unit = (
    print "Graph M22 Scale Benchmark Suite\n\n";
    print ("| " ^ padR (38, "Workload") ^ " | " ^ padR (20, "Scale (V / E)") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (16, "Throughput") ^ " | "
           ^ "Details |\n");
    print ("|" ^ CharVector.tabulate (40, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (22, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (17, fn _ => #"-") ^ ":"
           ^ "|---------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (38, workload) ^ " | " ^ padR (20, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (16, throughput) ^ " | "
           ^ details ^ " |\n")

  fun scaleStr (g : GraphCsr.t) : string =
    Int.toString (GraphCsr.nodeCount g) ^ " / " ^ Int.toString (GraphCsr.edgeCount g)

  fun buildCsrViaBuilder (n : int, m : int) : GraphCsr.t =
    let
      val b = GraphBuilder.new GraphCsr.Directed
      fun addNs i = if i >= n then () else (ignore (GraphBuilder.addNode (b, ())); addNs (i + 1))
      val () = addNs 0
      fun addEs (e, st) =
        if e >= m then ()
        else
          let
            val st1 = Word32.+ (Word32.* (st, 0wx0019660D), 0wx3C6EF35F)
            val st2 = Word32.+ (Word32.* (st1, 0wx0019660D), 0wx3C6EF35F)
            val u = Word32.toInt (Word32.mod (Word32.>> (st1, 0w8), Word32.fromInt n))
            val v = Word32.toInt (Word32.mod (Word32.>> (st2, 0w8), Word32.fromInt n))
            val _ = GraphBuilder.addEdge (b, {src = u, dst = v, data = 1.0})
          in
            addEs (e + 1, st2)
          end
      val () = addEs (0, 0w13579)
    in
      GraphBuilder.freezeCsr (b, fn w => w)
    end

  (* ---- Fast smoke unit tests (< 2s) ---- *)

  fun testSmoke () : unit =
    let
      val (rmat, r1) = GraphGen.kroneckerRmat {
        direction = GraphCsr.Directed, log2Nodes = 9, edgeCount = 2000,
        a = 0.45, b = 0.2, c = 0.2, d = 0.15, scramble = true
      } (Random.fromSeed 0w11)
      val (ba, r2) = GraphGen.barabasiAlbert {
        direction = GraphCsr.Undirected, n = 400, m = 3
      } r1
      val (er, _) = GraphGen.erdosRenyiGnp {
        direction = GraphCsr.Undirected, n = 400, p = 0.02, selfLoops = false
      } r2
      val built = buildCsrViaBuilder (200, 800)

      val rv = GraphCsr.fullView rmat
      val bv = GraphCsr.fullView ba
      val ev = GraphCsr.fullView er

      val bfs = GraphPath.bfsSssp (rv, 0)
      val scc = GraphTraverse.sccTarjan rv
      val kc = GraphCommunity.kCore bv
      val pr = GraphCentrality.pageRank {
        damping = 0.85, tol = 1.0e~7, maxIter = 40, teleport = NONE, weighted = false
      } rv
      val lv = GraphCommunity.louvain {
        resolution = 1.0, maxLevels = 8, maxIter = 20, seed = 0w1, weighted = false
      } bv
      val ld = GraphCommunity.leiden {
        resolution = 1.0, theta = 0.01, maxLevels = 8, maxIter = 20, seed = 0w1, weighted = false
      } ev
      val kd = GraphCentrality.betweennessKadabra {
        epsilon = 0.05, delta = 0.05, seed = 0w3,
        normalized = true, weighted = false, maxSamples = SOME 64
      } bv
    in
      check ("CSR builder builds 200V/800E graph",
        GraphCsr.nodeCount built = 200 andalso GraphCsr.edgeCount built = 800);
      check ("RMAT BFS & SCC complete cleanly",
        Vector.length (#dist bfs) = 512 andalso #count scc >= 1);
      check ("BA kCore & Louvain complete cleanly",
        #maxCore kc >= 1 andalso #count lv >= 1);
      check ("ER Leiden & Kadabra complete cleanly",
        #count ld >= 1 andalso #samples kd = 64)
    end

  val tests =
    Test.describe "graph/bench"
      [Test.it "scale-smoke" testSmoke]

  (* ---- Full -O2 scale benchmarks (--bench) ---- *)

  fun benchScale100k () : real =
    let
      val (bCsr, bMs) = timeMs (fn () => buildCsrViaBuilder (20000, 100000))
      val ((rmat100k, rng1), rmatMs) = timeMs (fn () =>
        GraphGen.kroneckerRmat {
          direction = GraphCsr.Directed, log2Nodes = 14, edgeCount = 100000,
          a = 0.45, b = 0.2, c = 0.2, d = 0.15, scramble = true
        } (Random.fromSeed 0w42))
      val ((ba100k, rng2), baMs) = timeMs (fn () =>
        GraphGen.barabasiAlbert {
          direction = GraphCsr.Undirected, n = 25000, m = 4
        } rng1)
      val ((er100k, _), erMs) = timeMs (fn () =>
        GraphGen.erdosRenyiGnp {
          direction = GraphCsr.Undirected, n = 25000, p = 8.0 / 25000.0, selfLoops = false
        } rng2)

      val rv = GraphCsr.fullView rmat100k
      val bv = GraphCsr.fullView ba100k
      val ev = GraphCsr.fullView er100k

      val (bfsCnt, bfsMs) = timeMs (fn () =>
        let
          val c = ref 0
          val () = GraphTraverse.bfsVisit (rv, [0], {
            discoverVertex = fn _ => c := !c + 1,
            examineEdge = fn _ => (),
            treeEdge = fn _ => (),
            nonTreeEdge = fn _ => (),
            finishVertex = fn _ => ()
          })
        in !c end)

      val (scc, sccMs) = timeMs (fn () => GraphTraverse.sccTarjan rv)
      val (kc, kcMs) = timeMs (fn () => GraphCommunity.kCore bv)
      val (pr, prMs) = timeMs (fn () =>
        GraphCentrality.pageRank {
          damping = 0.85, tol = 1.0e~6, maxIter = 35, teleport = NONE, weighted = false
        } rv)
      val (lv, lvMs) = timeMs (fn () =>
        GraphCommunity.louvain {
          resolution = 1.0, maxLevels = 6, maxIter = 12, seed = 0w7, weighted = false
        } bv)
      val (ld, ldMs) = timeMs (fn () =>
        GraphCommunity.leiden {
          resolution = 1.0, theta = 0.01, maxLevels = 6, maxIter = 12, seed = 0w7, weighted = false
        } bv)
      val (kd, kdMs) = timeMs (fn () =>
        GraphCentrality.betweennessKadabra {
          epsilon = 0.05, delta = 0.05, seed = 0w9,
          normalized = true, weighted = false, maxSamples = SOME 256
        } ev)
      val eRmat = Real.fromInt (GraphCsr.edgeCount rmat100k)
      val eBa = Real.fromInt (GraphCsr.edgeCount ba100k)
      val eEr = Real.fromInt (GraphCsr.edgeCount er100k)
    in
      printMdRow ("GraphBuilder.freezeCsr (100k)", scaleStr bCsr, bMs,
                  fmt 0 (ratePerSec (Real.fromInt (GraphCsr.edgeCount bCsr), bMs)) ^ " E/s",
                  "builder -> CSR");
      printMdRow ("GraphGen.kroneckerRmat (100k)", scaleStr rmat100k, rmatMs,
                  fmt 0 (ratePerSec (eRmat, rmatMs)) ^ " E/s",
                  "14-bit R-MAT");
      printMdRow ("GraphGen.barabasiAlbert (100k)", scaleStr ba100k, baMs,
                  fmt 0 (ratePerSec (eBa, baMs)) ^ " E/s",
                  "m=4 preferential attach");
      printMdRow ("GraphGen.erdosRenyiGnp (100k)", scaleStr er100k, erMs,
                  fmt 0 (ratePerSec (eEr, erMs)) ^ " E/s",
                  "Batagelj-Brandes skip");
      printMdRow ("GraphTraverse.bfsVisit (100k)", scaleStr rmat100k, bfsMs,
                  fmt 0 (ratePerSec (eRmat, bfsMs)) ^ " E/s",
                  "visited=" ^ Int.toString bfsCnt);
      printMdRow ("GraphTraverse.sccTarjan (100k)", scaleStr rmat100k, sccMs,
                  fmt 0 (ratePerSec (eRmat, sccMs)) ^ " E/s",
                  "sccs=" ^ Int.toString (#count scc));
      printMdRow ("GraphCommunity.kCore (100k)", scaleStr ba100k, kcMs,
                  fmt 0 (ratePerSec (eBa, kcMs)) ^ " E/s",
                  "maxCore=" ^ Int.toString (#maxCore kc));
      printMdRow ("GraphCentrality.pageRank (100k)", scaleStr rmat100k, prMs,
                  fmt 0 (ratePerSec (eRmat, prMs)) ^ " E/s",
                  Int.toString (#iterations pr) ^ " iters, conv=" ^ Bool.toString (#converged pr));
      printMdRow ("GraphCommunity.louvain (100k)", scaleStr ba100k, lvMs,
                  fmt 0 (ratePerSec (eBa, lvMs)) ^ " E/s",
                  "Q=" ^ fmt 3 (#modularity lv) ^ ", k=" ^ Int.toString (#count lv));
      printMdRow ("GraphCommunity.leiden (100k)", scaleStr ba100k, ldMs,
                  fmt 0 (ratePerSec (eBa, ldMs)) ^ " E/s",
                  "Q=" ^ fmt 3 (#modularity ld) ^ ", k=" ^ Int.toString (#count ld));
      printMdRow ("GraphCentrality.betweennessKadabra", scaleStr er100k, kdMs,
                  fmt 0 (ratePerSec (Real.fromInt (#samples kd), kdMs)) ^ " samp/s",
                  Int.toString (#samples kd) ^ " pairs sampled");
      bMs + rmatMs + baMs + erMs + bfsMs + sccMs + kcMs + prMs + lvMs + ldMs + kdMs
    end

  fun benchScale1M () : real =
    let
      val ((rmat1M, rng1), rmatMs) = timeMs (fn () =>
        GraphGen.kroneckerRmat {
          direction = GraphCsr.Directed, log2Nodes = 16, edgeCount = 1000000,
          a = 0.45, b = 0.2, c = 0.2, d = 0.15, scramble = true
        } (Random.fromSeed 0w99))
      val rv = GraphCsr.fullView rmat1M
      val eRmat = Real.fromInt (GraphCsr.edgeCount rmat1M)

      val (bfsCnt, bfsMs) = timeMs (fn () =>
        let
          val c = ref 0
          val () = GraphTraverse.bfsVisit (rv, [0], {
            discoverVertex = fn _ => c := !c + 1,
            examineEdge = fn _ => (),
            treeEdge = fn _ => (),
            nonTreeEdge = fn _ => (),
            finishVertex = fn _ => ()
          })
        in !c end)
      val (scc, sccMs) = timeMs (fn () => GraphTraverse.sccTarjan rv)
      val (kc, kcMs) = timeMs (fn () => GraphCommunity.kCore rv)
      val (pr, prMs) = timeMs (fn () =>
        GraphCentrality.pageRank {
          damping = 0.85, tol = 1.0e~6, maxIter = 25, teleport = NONE, weighted = false
        } rv)

      val ((ba400k, _), baMs) = timeMs (fn () =>
        GraphGen.barabasiAlbert {
          direction = GraphCsr.Undirected, n = 100000, m = 4
        } rng1)
      val bv = GraphCsr.fullView ba400k
      val eBa = Real.fromInt (GraphCsr.edgeCount ba400k)
      val (kcBa, kcBaMs) = timeMs (fn () => GraphCommunity.kCore bv)
    in
      printMdRow ("GraphGen.kroneckerRmat (1M)", scaleStr rmat1M, rmatMs,
                  fmt 0 (ratePerSec (eRmat, rmatMs)) ^ " E/s",
                  "16-bit R-MAT");
      printMdRow ("GraphTraverse.bfsVisit (1M)", scaleStr rmat1M, bfsMs,
                  fmt 0 (ratePerSec (eRmat, bfsMs)) ^ " E/s",
                  "visited=" ^ Int.toString bfsCnt);
      printMdRow ("GraphTraverse.sccTarjan (1M)", scaleStr rmat1M, sccMs,
                  fmt 0 (ratePerSec (eRmat, sccMs)) ^ " E/s",
                  "sccs=" ^ Int.toString (#count scc));
      printMdRow ("GraphCommunity.kCore (1M RMAT)", scaleStr rmat1M, kcMs,
                  fmt 0 (ratePerSec (eRmat, kcMs)) ^ " E/s",
                  "maxCore=" ^ Int.toString (#maxCore kc));
      printMdRow ("GraphCentrality.pageRank (1M)", scaleStr rmat1M, prMs,
                  fmt 0 (ratePerSec (eRmat, prMs)) ^ " E/s",
                  Int.toString (#iterations pr) ^ " iters, conv=" ^ Bool.toString (#converged pr));
      printMdRow ("GraphGen.barabasiAlbert (400k)", scaleStr ba400k, baMs,
                  fmt 0 (ratePerSec (eBa, baMs)) ^ " E/s",
                  "100k nodes, m=4");
      printMdRow ("GraphCommunity.kCore (400k BA)", scaleStr ba400k, kcBaMs,
                  fmt 0 (ratePerSec (eBa, kcBaMs)) ^ " E/s",
                  "maxCore=" ^ Int.toString (#maxCore kcBa));
      rmatMs + bfsMs + sccMs + kcMs + prMs + baMs + kcBaMs
    end

  fun runBench (args : string list) : unit =
    let
      fun has s = List.exists (fn a => a = s) args
      val only100k = has "100k"
      val only1m = has "1m"
      val do100k = not only1m orelse only100k
      val do1m = not only100k orelse only1m
      val () = printMdHeader ()
      val t1 = if do100k then benchScale100k () else 0.0
      val t2 = if do1m then benchScale1M () else 0.0
    in
      printMdRow ("TOTAL", "100k - 1M edges", t1 + t2, "-", "linear CSR scaling")
    end
end

structure GraphBenchMain =
  Main (struct val name = "graph/bench" val tests = GraphBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then GraphBench.runBench args
    else GraphBenchMain.main ()
  end
