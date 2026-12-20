(* libraries: test/unit test/property random graphio graph collections io *)
(* Property-based QuickCheck round-trip laws for `lib/graphio`. *)
structure GraphIoPropsTests =
struct
  val check = Expect.that

  fun drawUndirectedSimple (g : Random.gen) : (unit, unit) Graph.t * Random.gen =
    let
      val (n, g) = Random.int (0, 18) g
      val nodes = List.tabulate (n, fn _ => ())
      fun mkEdges (i, j, g, acc) =
        if i >= n then (List.rev acc, g)
        else if j >= n then mkEdges (i + 1, i + 2, g, acc)
        else
          let val (coin, g) = Random.int (0, 2) g
          in
            mkEdges (i, j + 1, g, if coin = 0 then (i, j, ()) :: acc else acc)
          end
      val (edges, g) = mkEdges (0, 1, g, [])
    in
      (Graph.fromEdges GraphCsr.Undirected {nodes = nodes, edges = edges}, g)
    end

  fun drawUndirectedMulti (g : Random.gen) : (unit, unit) Graph.t * Random.gen =
    let
      val (n, g) = Random.int (1, 16) g
      val (m, g) = Random.int (0, 30) g
      val nodes = List.tabulate (n, fn _ => ())
      fun mkEdges (0, g, acc) = (acc, g)
        | mkEdges (k, g, acc) =
            let
              val (u, g) = Random.int (0, n - 1) g
              val (v, g) = Random.int (0, n - 1) g
            in
              mkEdges (k - 1, g, (u, v, ()) :: acc)
            end
      val (edges, g) = mkEdges (m, g, [])
    in
      (Graph.fromEdges GraphCsr.Undirected {nodes = nodes, edges = edges}, g)
    end

  fun drawDirected (g : Random.gen) : (unit, unit) Graph.t * Random.gen =
    let
      val (n, g) = Random.int (0, 14) g
      val nodes = List.tabulate (n, fn _ => ())
      fun mkEdges (i, j, g, acc) =
        if i >= n then (List.rev acc, g)
        else if j >= n then mkEdges (i + 1, 0, g, acc)
        else
          let val (coin, g) = Random.int (0, 3) g
          in
            mkEdges (i, j + 1, g, if coin = 0 then (i, j, ()) :: acc else acc)
          end
      val (edges, g) = mkEdges (0, 0, g, [])
    in
      (Graph.fromEdges GraphCsr.Directed {nodes = nodes, edges = edges}, g)
    end

  fun canonicalUndirEdges (gr : ('n, 'e) Graph.t) : (int * int) list =
    let
      val xs =
        Graph.foldEdges (fn (_, info, acc) =>
          let
            val u = #src info
            val v = #dst info
          in
            (if u <= v then (u, v) else (v, u)) :: acc
          end) [] gr
    in
      ListSort.sort (fn ((a1, b1), (a2, b2)) =>
        case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord) xs
    end

  fun canonicalDirEdges (gr : ('n, 'e) Graph.t) : (int * int) list =
    let
      val xs =
        Graph.foldEdges (fn (_, info, acc) => (#src info, #dst info) :: acc) [] gr
    in
      ListSort.sort (fn ((a1, b1), (a2, b2)) =>
        case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord) xs
    end

  fun drawGmlDoc (g : Random.gen) : Gml.document * Random.gen =
    let
      val (n, g) = Random.int (1, 10) g
      val (m, g) = Random.int (0, 15) g
      val (dir, g) = Random.int (0, 1) g
      val atoms = Vector.fromList ["a", "b\"", "c\\d", "x&y", "line\n2", "hello &amp; world"]
      fun drawLbl g0 =
        let val (idx, g1) = Random.int (0, Vector.length atoms - 1) g0
        in (Vector.sub (atoms, idx), g1) end
      fun mkNodes (i, g0, acc) =
        if i >= n then (List.rev acc, g0)
        else
          let val (lbl, g1) = drawLbl g0
          in mkNodes (i + 1, g1, ("node", Gml.GmlList [("id", Gml.GmlInt (IntInf.fromInt i)), ("label", Gml.GmlString lbl)]) :: acc) end
      val (ns, g) = mkNodes (0, g, [])
      fun mkEdges (k, g0, acc) =
        if k <= 0 then (List.rev acc, g0)
        else
          let
            val (u, g1) = Random.int (0, n - 1) g0
            val (v, g2) = Random.int (0, n - 1) g1
            val (lbl, g3) = drawLbl g2
          in
            mkEdges (k - 1, g3,
              ("edge", Gml.GmlList [("source", Gml.GmlInt (IntInf.fromInt u)),
                                    ("target", Gml.GmlInt (IntInf.fromInt v)),
                                    ("label", Gml.GmlString lbl)]) :: acc)
          end
      val (es, g) = mkEdges (m, g, [])
    in
      ([("graph", Gml.GmlList (("directed", Gml.GmlInt (IntInf.fromInt dir)) :: ns @ es))], g)
    end

  fun gmlValEq (Gml.GmlInt a, Gml.GmlInt b) = a = b
    | gmlValEq (Gml.GmlReal a, Gml.GmlReal b) = Real.== (a, b)
    | gmlValEq (Gml.GmlString a, Gml.GmlString b) = a = b
    | gmlValEq (Gml.GmlList xs, Gml.GmlList ys) = gmlDocEq (xs, ys)
    | gmlValEq _ = false
  and gmlDocEq ([], []) = true
    | gmlDocEq ((k1, v1) :: r1, (k2, v2) :: r2) =
        k1 = k2 andalso gmlValEq (v1, v2) andalso gmlDocEq (r1, r2)
    | gmlDocEq _ = false

  fun testProps () =
    let
      val rng = ref (Random.fromSeed (Word64.fromInt 123456789))
      fun nextG6 i =
        if i >= 60 then true
        else
          let
            val (gr, r1) = drawUndirectedSimple (!rng)
            val () = rng := r1
            val dec = Graph6.decodeGraph6 (Graph6.encodeGraph6 gr)
          in
            Graph.nodeCount dec = Graph.nodeCount gr
            andalso canonicalUndirEdges dec = canonicalUndirEdges gr
            andalso nextG6 (i + 1)
          end

      fun nextS6 i =
        if i >= 60 then true
        else
          let
            val (gr, r1) = drawUndirectedMulti (!rng)
            val () = rng := r1
            val dec = Graph6.decodeSparse6 (Graph6.encodeSparse6 gr)
          in
            Graph.nodeCount dec = Graph.nodeCount gr
            andalso canonicalUndirEdges dec = canonicalUndirEdges gr
            andalso nextS6 (i + 1)
          end

      fun nextD6 i =
        if i >= 60 then true
        else
          let
            val (gr, r1) = drawDirected (!rng)
            val () = rng := r1
            val dec = Graph6.decodeDigraph6 (Graph6.encodeDigraph6 gr)
          in
            Graph.nodeCount dec = Graph.nodeCount gr
            andalso canonicalDirEdges dec = canonicalDirEdges gr
            andalso nextD6 (i + 1)
          end

      fun nextGml i =
        if i >= 40 then true
        else
          let
            val (doc, r1) = drawGmlDoc (!rng)
            val () = rng := r1
            val dec = Gml.decode (Gml.encodePretty 72 doc)
          in
            gmlDocEq (dec, doc) andalso nextGml (i + 1)
          end
    in
      check ("Graph6 roundtrip property (60 random graphs)", nextG6 0);
      check ("Sparse6 roundtrip property (60 random multigraphs w/ self-loops)", nextS6 0);
      check ("Digraph6 roundtrip property (60 random digraphs)", nextD6 0);
      check ("GML encodePretty -> decode AST roundtrip (40 random graphs)", nextGml 0)
    end

  val tests =
    Test.describe "graphio/props"
      [Test.it "roundtrip-laws" testProps]
end

structure GraphIoPropsTestsMain =
  Main (struct val name = "graphio/props" val tests = GraphIoPropsTests.tests end)
val () = GraphIoPropsTestsMain.main ()
