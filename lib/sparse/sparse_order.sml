(* Fill-reducing matrix orderings (AMD, COLAMD, RCM, multilevel Nested
   Dissection), Dulmage-Mendelsohn BTF decomposition, MC64/Ruiz equilibration,
   and Davis symbolic elimination-tree analysis (`etree`, `postorder`,
   `colCounts`, `rowCounts`, `reach`, `symbolicCholesky`, `symbolicQr`).

   Implements: SPARSE_ORDER *)
structure SparseOrder :> SPARSE_ORDER =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure M = SparseMat
  structure DS = DynSparse

  datatype ordering =
      Natural
    | Rcm
    | Amd
    | Colamd
    | NestedDissection
    | UserPerm of int vector

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  (* ---- Permutation & Sorting Utilities ---- *)

  fun isValidPerm (n : int, perm : int vector) : bool =
    if n < 0 orelse Vector.length perm <> n then false
    else
      let
        val seen = Array.array (n, false)
        fun loop i =
          if i >= n then true
          else
            let
              val v = Vector.sub (perm, i)
            in
              if v < 0 orelse v >= n orelse Array.sub (seen, v) then false
              else (Array.update (seen, v, true); loop (i + 1))
            end
      in
        loop 0
      end

  fun invertPerm (perm : int vector) : int vector =
    let
      val n = Vector.length perm
      val inv = Array.array (n, ~1)
      fun loop i =
        if i >= n then ()
        else
          let
            val v = Vector.sub (perm, i)
          in
            if v < 0 orelse v >= n then
              E.fail (E.IndexOutOfBounds,
                ("invertPerm: index " ^ Int.toString v ^ " out of bounds [0, " ^ Int.toString n ^ ")"))
            else if Array.sub (inv, v) <> ~1 then
              E.fail (E.InvalidOption,
                ("invertPerm: duplicate index " ^ Int.toString v ^ " in permutation"))
            else
              (Array.update (inv, v, i); loop (i + 1))
          end
      val () = loop 0
    in
      Array.vector inv
    end

  fun validateOrderPerm (n : int, perm : int vector, label : string) : unit =
    if Vector.length perm <> n then
      E.fail (E.DimensionMismatch,
        (label ^ ": expected length " ^ Int.toString n ^ ", got " ^ Int.toString (Vector.length perm)))
    else
      let
        val seen = Array.array (n, false)
        fun loop i =
          if i >= n then ()
          else
            let
              val v = Vector.sub (perm, i)
            in
              if v < 0 orelse v >= n then
                E.fail (E.IndexOutOfBounds,
                  (label ^ ": index " ^ Int.toString v ^ " out of bounds [0, " ^ Int.toString n ^ ")"))
              else if Array.sub (seen, v) then
                E.fail (E.InvalidOption,
                  (label ^ ": duplicate index " ^ Int.toString v))
              else
                (Array.update (seen, v, true); loop (i + 1))
            end
      in
        loop 0
      end

  fun validateParent (n : int, parent : int vector, label : string) : unit =
    if Vector.length parent <> n then
      E.fail (E.DimensionMismatch,
        (label ^ ": parent length " ^ Int.toString (Vector.length parent) ^ " <> " ^ Int.toString n))
    else
      let
        fun loop i =
          if i >= n then ()
          else
            let
              val p = Vector.sub (parent, i)
            in
              if p < ~1 orelse p >= n then
                E.fail (E.IndexOutOfBounds,
                  (label ^ ": parent[" ^ Int.toString i ^ "] = " ^ Int.toString p ^ " out of bounds"))
              else if p = i then
                E.fail (E.InvalidOption,
                  (label ^ ": self-loop in parent at " ^ Int.toString i))
              else
                loop (i + 1)
            end
      in
        loop 0
      end

  fun sortByKeyAsc (arr : (int * int) array, lo : int, hi : int) : unit =
    if hi - lo <= 1 then ()
    else
      ArraySort.sortSlice
        (fn ((a1, b1), (a2, b2)) =>
           case Int.compare (a1, a2) of
             EQUAL => Int.compare (b1, b2)
           | ord => ord)
        (arr, lo, hi - lo)

  fun sortIntsAsc (arr : int array, lo : int, hi : int) : unit =
    if hi - lo <= 1 then ()
    else ArraySort.sortSlice Int.compare (arr, lo, hi - lo)

  (* Build sorted unique undirected graph of A + A^T (no diagonal self-loops). *)
  fun symmetrizeGraph (a : 'a M.t) : int * int vector * int vector =
    let
      val nrows = M.rows a
      val ncols = M.cols a
      val () =
        if nrows <> ncols then
          E.fail (E.NotSquare,
            ("expected square matrix, got " ^ Int.toString nrows ^ " x " ^ Int.toString ncols))
        else ()
      val n = nrows
    in
      if n = 0 then (0, Vector.fromList [0], Vector.fromList [])
      else
        let
          val csr = M.toCsr a
          val csc = M.toCsc csr
          val rp = M.rowPtr csr
          val ci = M.colIdx csr
          val cp = M.colPtr csc
          val ri = M.rowIdx csc
          val xadj = Array.array (n + 1, 0)
          fun countRow (i, kr, re, kc, ce, acc) =
            if kr >= re andalso kc >= ce then acc
            else if kr < re andalso (kc >= ce orelse Vector.sub (ci, kr) < Vector.sub (ri, kc)) then
              let val c = Vector.sub (ci, kr)
              in countRow (i, kr + 1, re, kc, ce, if c = i then acc else acc + 1) end
            else if kc < ce andalso (kr >= re orelse Vector.sub (ri, kc) < Vector.sub (ci, kr)) then
              let val r = Vector.sub (ri, kc)
              in countRow (i, kr, re, kc + 1, ce, if r = i then acc else acc + 1) end
            else
              let val c = Vector.sub (ci, kr)
              in countRow (i, kr + 1, re, kc + 1, ce, if c = i then acc else acc + 1) end
          fun pass1 (i, total) =
            if i >= n then Array.update (xadj, n, total)
            else
              let
                val () = Array.update (xadj, i, total)
                val cnt = countRow (i, Vector.sub (rp, i), Vector.sub (rp, i + 1),
                                    Vector.sub (cp, i), Vector.sub (cp, i + 1), 0)
              in
                pass1 (i + 1, total + cnt)
              end
          val () = pass1 (0, 0)
          val m2 = Array.sub (xadj, n)
          val adj = Array.array (m2, 0)
          fun fillRow (i, kr, re, kc, ce, dst) =
            if kr >= re andalso kc >= ce then dst
            else if kr < re andalso (kc >= ce orelse Vector.sub (ci, kr) < Vector.sub (ri, kc)) then
              let val c = Vector.sub (ci, kr)
              in
                if c = i then fillRow (i, kr + 1, re, kc, ce, dst)
                else (Array.update (adj, dst, c); fillRow (i, kr + 1, re, kc, ce, dst + 1))
              end
            else if kc < ce andalso (kr >= re orelse Vector.sub (ri, kc) < Vector.sub (ci, kr)) then
              let val r = Vector.sub (ri, kc)
              in
                if r = i then fillRow (i, kr, re, kc + 1, ce, dst)
                else (Array.update (adj, dst, r); fillRow (i, kr, re, kc + 1, ce, dst + 1))
              end
            else
              let val c = Vector.sub (ci, kr)
              in
                if c = i then fillRow (i, kr + 1, re, kc + 1, ce, dst)
                else (Array.update (adj, dst, c); fillRow (i, kr + 1, re, kc + 1, ce, dst + 1))
              end
          fun pass2 i =
            if i >= n then ()
            else
              let
                val _ = fillRow (i, Vector.sub (rp, i), Vector.sub (rp, i + 1),
                                 Vector.sub (cp, i), Vector.sub (cp, i + 1),
                                 Array.sub (xadj, i))
              in
                pass2 (i + 1)
              end
          val () = pass2 0
        in
          (n, Array.vector xadj, Array.vector adj)
        end
    end

  (* Build sorted unique CSR pattern of A + A^T (including self-loops if present). *)
  fun symmetrizeCsrPattern (n : int, rp : int vector, ci : int vector,
                            cp : int vector, ri : int vector) : int vector * int vector =
    if n = 0 then (Vector.fromList [0], Vector.fromList [])
    else
      let
        val outRp = Array.array (n + 1, 0)
        fun countRow (kr, re, kc, ce, acc) =
          if kr >= re andalso kc >= ce then acc
          else if kr < re andalso (kc >= ce orelse Vector.sub (ci, kr) < Vector.sub (ri, kc)) then
            countRow (kr + 1, re, kc, ce, acc + 1)
          else if kc < ce andalso (kr >= re orelse Vector.sub (ri, kc) < Vector.sub (ci, kr)) then
            countRow (kr, re, kc + 1, ce, acc + 1)
          else
            countRow (kr + 1, re, kc + 1, ce, acc + 1)
        fun pass1 (i, total) =
          if i >= n then Array.update (outRp, n, total)
          else
            let
              val () = Array.update (outRp, i, total)
              val cnt = countRow (Vector.sub (rp, i), Vector.sub (rp, i + 1),
                                  Vector.sub (cp, i), Vector.sub (cp, i + 1), 0)
            in
              pass1 (i + 1, total + cnt)
            end
        val () = pass1 (0, 0)
        val nnz = Array.sub (outRp, n)
        val outCi = Array.array (nnz, 0)
        fun fillRow (kr, re, kc, ce, dst) =
          if kr >= re andalso kc >= ce then dst
          else if kr < re andalso (kc >= ce orelse Vector.sub (ci, kr) < Vector.sub (ri, kc)) then
            (Array.update (outCi, dst, Vector.sub (ci, kr));
             fillRow (kr + 1, re, kc, ce, dst + 1))
          else if kc < ce andalso (kr >= re orelse Vector.sub (ri, kc) < Vector.sub (ci, kr)) then
            (Array.update (outCi, dst, Vector.sub (ri, kc));
             fillRow (kr, re, kc + 1, ce, dst + 1))
          else
            (Array.update (outCi, dst, Vector.sub (ci, kr));
             fillRow (kr + 1, re, kc + 1, ce, dst + 1))
        fun pass2 i =
          if i >= n then ()
          else
            let
              val _ = fillRow (Vector.sub (rp, i), Vector.sub (rp, i + 1),
                               Vector.sub (cp, i), Vector.sub (cp, i + 1),
                               Array.sub (outRp, i))
            in
              pass2 (i + 1)
            end
        val () = pass2 0
      in
        (Array.vector outRp, Array.vector outCi)
      end

  (* Build sorted pattern of A^T A (upper/full symmetric pattern) for rectangular QR orderings. *)
  fun ataPattern (m : int, n : int, rp : int vector, ci : int vector,
                  cp : int vector, ri : int vector) : int vector * int vector =
    if n = 0 then (Vector.fromList [0], Vector.fromList [])
    else
      let
        val maxEdgesInf = IntInf.* (IntInf.fromInt 2, IntInf.fromInt (#maxFactorNnz L.default))
        val xadj = Array.array (n + 1, 0)
        val mark = Array.array (n, ~1)
        val touched = Array.array (n, 0)
        fun countCol (j, totalInf) =
          if j >= n then
            if IntInf.> (totalInf, maxEdgesInf) orelse IntInf.> (totalInf, maxIntInf) then
              E.fail (E.FillLimitExceeded,
                ("symbolicQr: A^T A adjacency size " ^ IntInf.toString totalInf
                 ^ " exceeds fill limit"))
            else Array.update (xadj, n, IntInf.toInt totalInf)
          else
            let
              val () =
                if IntInf.> (totalInf, maxEdgesInf) orelse IntInf.> (totalInf, maxIntInf) then
                  E.fail (E.FillLimitExceeded,
                    ("symbolicQr: A^T A adjacency size " ^ IntInf.toString totalInf
                     ^ " exceeds fill limit"))
                else Array.update (xadj, j, IntInf.toInt totalInf)
              val cs = Vector.sub (cp, j)
              val ce = Vector.sub (cp, j + 1)
              fun scanRows (p, cnt) =
                if p >= ce then cnt
                else
                  let
                    val r = Vector.sub (ri, p)
                    val rs = Vector.sub (rp, r)
                    val re = Vector.sub (rp, r + 1)
                    fun scanCols (q, c) =
                      if q >= re then c
                      else
                        let val j2 = Vector.sub (ci, q)
                        in
                          if j2 <> j andalso Array.sub (mark, j2) <> j then
                            (Array.update (mark, j2, j); scanCols (q + 1, c + 1))
                          else scanCols (q + 1, c)
                        end
                  in
                    scanRows (p + 1, scanCols (rs, cnt))
                  end
              val cnt = scanRows (cs, 0)
            in
              countCol (j + 1, IntInf.+ (totalInf, IntInf.fromInt cnt))
            end
        val () = countCol (0, IntInf.fromInt 0)
        val totalEdges = Array.sub (xadj, n)
        val adj = Array.array (totalEdges, 0)
        val () = Array.modify (fn _ => ~1) mark
        fun fillCol j =
          if j >= n then ()
          else
            let
              val cs = Vector.sub (cp, j)
              val ce = Vector.sub (cp, j + 1)
              fun scanRows (p, cnt) =
                if p >= ce then cnt
                else
                  let
                    val r = Vector.sub (ri, p)
                    val rs = Vector.sub (rp, r)
                    val re = Vector.sub (rp, r + 1)
                    fun scanCols (q, c) =
                      if q >= re then c
                      else
                        let val j2 = Vector.sub (ci, q)
                        in
                          if j2 <> j andalso Array.sub (mark, j2) <> j then
                            (Array.update (mark, j2, j);
                             Array.update (touched, c, j2);
                             scanCols (q + 1, c + 1))
                          else scanCols (q + 1, c)
                        end
                  in
                    scanRows (p + 1, scanCols (rs, cnt))
                  end
              val cnt = scanRows (cs, 0)
              val () = sortIntsAsc (touched, 0, cnt)
              val base = Array.sub (xadj, j)
              fun copyOut k =
                if k >= cnt then ()
                else (Array.update (adj, base + k, Array.sub (touched, k)); copyOut (k + 1))
              val () = copyOut 0
            in
              fillCol (j + 1)
            end
        val () = fillCol 0
      in
        (Array.vector xadj, Array.vector adj)
      end

  (* ---- Bandwidth & Profile ---- *)

  fun bandwidth (a : 'a M.t) : {lower : int, upper : int, maxBw : int} =
    let
      val csr = M.toCsr a
      val nrows = M.rows csr
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      fun loopR (r, lo, hi) =
        if r >= nrows then (lo, hi)
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
          in
            if s >= e then loopR (r + 1, lo, hi)
            else
              let
                val cMin = Vector.sub (ci, s)
                val cMax = Vector.sub (ci, e - 1)
                val lo' = if r > cMin then Int.max (lo, r - cMin) else lo
                val hi' = if cMax > r then Int.max (hi, cMax - r) else hi
              in
                loopR (r + 1, lo', hi')
              end
          end
      val (lower, upper) = loopR (0, 0, 0)
    in
      {lower = lower, upper = upper, maxBw = Int.max (lower, upper)}
    end

  fun profile (a : 'a M.t) : IntInf.int =
    let
      val csr = M.toCsr a
      val csc = M.toCsc csr
      val nrows = M.rows csr
      val ncols = M.cols csr
      val nMin = Int.min (nrows, ncols)
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      val cp = M.colPtr csc
      val ri = M.rowIdx csc
      fun loopI (i, acc) =
        if i >= nMin then acc
        else
          let
            val rs = Vector.sub (rp, i)
            val re = Vector.sub (rp, i + 1)
            val cs = Vector.sub (cp, i)
            val ce = Vector.sub (cp, i + 1)
            val minCol = if rs < re then Vector.sub (ci, rs) else i
            val minRow = if cs < ce then Vector.sub (ri, cs) else i
            val f = Int.min (i, Int.min (minCol, minRow))
          in
            loopI (i + 1, IntInf.+ (acc, IntInf.fromInt (i - f)))
          end
    in
      loopI (0, IntInf.fromInt 0)
    end

  (* ---- Elimination Trees, Postorder, Counts & Reach ---- *)

  fun etreeCscAux (ata : bool) (m : int, n : int, cp : int vector, ri : int vector) : int vector =
    let
      val parent = Array.array (n, ~1)
      val ancestor = Array.array (n, ~1)
      val prev = if ata then Array.array (m, ~1) else Array.fromList []
      fun linkToK (i, k) =
        if i = ~1 orelse i = k then ()
        else
          let
            val inext = Array.sub (ancestor, i)
          in
            Array.update (ancestor, i, k);
            if inext = ~1 then Array.update (parent, i, k) else ();
            linkToK (inext, k)
          end
      fun loopK k =
        if k >= n then ()
        else
          let
            val s = Vector.sub (cp, k)
            val e = Vector.sub (cp, k + 1)
            fun loopP p =
              if p >= e then ()
              else
                let
                  val r = Vector.sub (ri, p)
                in
                  if ata then
                    let
                      val ip = Array.sub (prev, r)
                    in
                      if ip <> ~1 then linkToK (ip, k) else ();
                      Array.update (prev, r, k)
                    end
                  else
                    if r < k then linkToK (r, k) else ();
                  loopP (p + 1)
                end
          in
            loopP s;
            loopK (k + 1)
          end
      val () = loopK 0
    in
      Array.vector parent
    end

  fun etree {ata : bool} (a : 'a M.t) : int vector =
    let
      val nrows = M.rows a
      val ncols = M.cols a
      val () =
        if not ata andalso nrows <> ncols then
          E.fail (E.NotSquare,
            ("etree: symmetric etree requires square matrix, got "
             ^ Int.toString nrows ^ " x " ^ Int.toString ncols))
        else ()
      val csc = M.toCsc a
    in
      etreeCscAux ata (nrows, ncols, M.colPtr csc, M.rowIdx csc)
    end

  fun ataEtree (a : 'a M.t) : int vector =
    etree {ata = true} a

  fun postorder (parent : int vector) : int vector =
    let
      val n = Vector.length parent
      val () = validateParent (n, parent, "postorder")
    in
      if n = 0 then Vector.fromList []
      else
        let
          val head = Array.array (n, ~1)
          val next = Array.array (n, ~1)
          fun buildChildren j =
            if j < 0 then ()
            else
              let
                val p = Vector.sub (parent, j)
              in
                if p <> ~1 then
                  (Array.update (next, j, Array.sub (head, p));
                   Array.update (head, p, j))
                else ();
                buildChildren (j - 1)
              end
          val () = buildChildren (n - 1)
          val post = Array.array (n, 0)
          val stack = Array.array (n, 0)
          val kRef = ref 0
          fun tdfs root =
            let
              val () = Array.update (stack, 0, root)
              fun loop sp =
                if sp <= 0 then ()
                else
                  let
                    val u = Array.sub (stack, sp - 1)
                    val c = Array.sub (head, u)
                  in
                    if c = ~1 then
                      let
                        val k = !kRef
                      in
                        if k >= n then
                          E.fail (E.InvalidOption, "postorder: cycle detected in parent")
                        else
                          (Array.update (post, k, u);
                           kRef := k + 1;
                           loop (sp - 1))
                      end
                    else
                      (Array.update (head, u, Array.sub (next, c));
                       if sp >= n then
                         E.fail (E.InvalidOption, "postorder: cycle detected in parent")
                       else
                         (Array.update (stack, sp, c);
                          loop (sp + 1)))
                  end
            in
              loop 1
            end
          fun scanRoots j =
            if j >= n then ()
            else
              (if Vector.sub (parent, j) = ~1 then tdfs j else ();
               scanRoots (j + 1))
          val () = scanRoots 0
          val () =
            if !kRef <> n then
              E.fail (E.InvalidOption, "postorder: parent forest contains a cycle")
            else ()
        in
          Array.vector post
        end
    end

  fun colCountsAux (ata : bool) (m : int, n : int, rp : int vector, ci : int vector,
                                 parent : int vector, post : int vector) : int vector =
    if n = 0 then Vector.fromList []
    else
      let
        val invPost = invertPerm post
        val first = Array.array (n, ~1)
        val nChildren = Array.array (n, 0)
        fun countCh i =
          if i >= n then ()
          else
            let val p = Vector.sub (parent, i)
            in if p <> ~1 then Array.update (nChildren, p, Array.sub (nChildren, p) + 1) else ();
               countCh (i + 1)
            end
        val () = countCh 0
        val delta = Array.array (n, 0)
        fun computeFirst k =
          if k >= n then ()
          else
            let
              val j = Vector.sub (post, k)
              val isLeaf = Array.sub (first, j) = ~1
              val () = Array.update (delta, j, (if isLeaf then 1 else 0) - Array.sub (nChildren, j))
              fun walkUp r =
                if r = ~1 orelse Array.sub (first, r) <> ~1 then ()
                else (Array.update (first, r, k); walkUp (Vector.sub (parent, r)))
            in
              walkUp j;
              computeFirst (k + 1)
            end
        val () = computeFirst 0
        val ancestor = Array.tabulate (n, fn i => i)
        val maxfirst = Array.array (n, ~1)
        val prevleaf = Array.array (n, ~1)
        fun findRoot u =
          let
            val p = Array.sub (ancestor, u)
          in
            if p = u then u
            else
              let
                fun getRoot x =
                  let val px = Array.sub (ancestor, x)
                  in if px = x then x else getRoot px end
                val root = getRoot p
                fun compress x =
                  let val px = Array.sub (ancestor, x)
                  in if px = root then () else (Array.update (ancestor, x, root); compress px) end
              in
                compress u;
                root
              end
          end
        fun processLeaf (i, j) =
          if i <= j orelse Array.sub (first, j) <= Array.sub (maxfirst, i) then ()
          else
            let
              val () = Array.update (maxfirst, i, Array.sub (first, j))
              val jprev = Array.sub (prevleaf, i)
              val () = Array.update (prevleaf, i, j)
            in
              Array.update (delta, j, Array.sub (delta, j) + 1);
              if jprev <> ~1 then
                let val q = findRoot jprev
                in Array.update (delta, q, Array.sub (delta, q) - 1) end
              else ()
            end
        val head = if ata then Array.array (n, ~1) else Array.fromList []
        val next = if ata then Array.array (m, ~1) else Array.fromList []
        val () =
          if ata then
            let
              fun linkRows r =
                if r < 0 then ()
                else
                  let
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                  in
                    if s < e then
                      let
                        fun minPost (p, kmin) =
                          if p >= e then kmin
                          else
                            let val kp = Vector.sub (invPost, Vector.sub (ci, p))
                            in minPost (p + 1, Int.min (kmin, kp)) end
                        val kmin = minPost (s + 1, Vector.sub (invPost, Vector.sub (ci, s)))
                      in
                        Array.update (next, r, Array.sub (head, kmin));
                        Array.update (head, kmin, r)
                      end
                    else ();
                    linkRows (r - 1)
                  end
            in
              linkRows (m - 1)
            end
          else ()
        fun step k =
          if k >= n then ()
          else
            let
              val j = Vector.sub (post, k)
              val () =
                if ata then
                  let
                    fun walkRows r =
                      if r = ~1 then ()
                      else
                        let
                          val s = Vector.sub (rp, r)
                          val e = Vector.sub (rp, r + 1)
                          fun walkCols p =
                            if p >= e then ()
                            else (processLeaf (Vector.sub (ci, p), j); walkCols (p + 1))
                        in
                          walkCols s;
                          walkRows (Array.sub (next, r))
                        end
                  in
                    walkRows (Array.sub (head, k))
                  end
                else
                  let
                    val s = Vector.sub (rp, j)
                    val e = Vector.sub (rp, j + 1)
                    fun walkCols p =
                      if p >= e then ()
                      else (processLeaf (Vector.sub (ci, p), j); walkCols (p + 1))
                  in
                    walkCols s
                  end
              val p = Vector.sub (parent, j)
            in
              if p <> ~1 then Array.update (ancestor, j, p) else ();
              step (k + 1)
            end
        val () = step 0
        val cc = Array.tabulate (n, fn j => Array.sub (delta, j))
        fun propagate k =
          if k >= n then ()
          else
            let
              val j = Vector.sub (post, k)
              val p = Vector.sub (parent, j)
            in
              if p <> ~1 then
                Array.update (cc, p, Array.sub (cc, p) + Array.sub (cc, j))
              else ();
              propagate (k + 1)
            end
        val () = propagate 0
      in
        Array.vector cc
      end

  fun validatePostorder (n : int, parent : int vector, post : int vector, label : string) : unit =
    let
      val invPost = invertPerm post
      fun chk j =
        if j >= n then ()
        else
          let val p = Vector.sub (parent, j)
          in
            if p <> ~1 andalso Vector.sub (invPost, j) >= Vector.sub (invPost, p) then
              E.fail (E.InvalidOption,
                (label ^ ": parent/post does not form an acyclic postorder at " ^ Int.toString j))
            else chk (j + 1)
          end
    in
      chk 0
    end

  fun colCounts {ata : bool} (a : 'a M.t, parent : int vector, post : int vector) : int vector =
    let
      val nrows = M.rows a
      val ncols = M.cols a
      val () =
        if not ata andalso nrows <> ncols then
          E.fail (E.NotSquare,
            ("colCounts: symmetric counts require square matrix, got "
             ^ Int.toString nrows ^ " x " ^ Int.toString ncols))
        else ()
      val () = validateParent (ncols, parent, "colCounts")
      val () = validateOrderPerm (ncols, post, "colCounts post")
      val () = validatePostorder (ncols, parent, post, "colCounts")
      val csr = M.toCsr a
    in
      colCountsAux ata (nrows, ncols, M.rowPtr csr, M.colIdx csr, parent, post)
    end

  fun rowCounts (a : 'a M.t, parent : int vector, post : int vector) : int vector =
    let
      val nrows = M.rows a
      val ncols = M.cols a
      val () =
        if nrows <> ncols then
          E.fail (E.NotSquare,
            ("rowCounts: requires square matrix, got "
             ^ Int.toString nrows ^ " x " ^ Int.toString ncols))
        else ()
      val n = nrows
      val () = validateParent (n, parent, "rowCounts")
      val () = validateOrderPerm (n, post, "rowCounts post")
      val () = validatePostorder (n, parent, post, "rowCounts")
    in
      if n = 0 then Vector.fromList []
      else
        let
          val csr = M.toCsr a
          val rp = M.rowPtr csr
          val ci = M.colIdx csr
          val depth = Array.array (n, 0)
          fun computeDepth k =
            if k < 0 then ()
            else
              let
                val u = Vector.sub (post, k)
                val p = Vector.sub (parent, u)
              in
                if p <> ~1 then Array.update (depth, u, Array.sub (depth, p) + 1) else ();
                computeDepth (k - 1)
              end
          val () = computeDepth (n - 1)
          val first = Array.array (n, ~1)
          fun computeFirst k =
            if k >= n then ()
            else
              let
                val j = Vector.sub (post, k)
                fun walkUp r =
                  if r = ~1 orelse Array.sub (first, r) <> ~1 then ()
                  else (Array.update (first, r, k); walkUp (Vector.sub (parent, r)))
              in
                walkUp j;
                computeFirst (k + 1)
              end
          val () = computeFirst 0
          val ancestor = Array.tabulate (n, fn i => i)
          val maxfirst = Array.array (n, ~1)
          val prevleaf = Array.array (n, ~1)
          val rc = Array.array (n, 1)
          fun findRoot u =
            let
              val p = Array.sub (ancestor, u)
            in
              if p = u then u
              else
                let
                  fun getRoot x =
                    let val px = Array.sub (ancestor, x)
                    in if px = x then x else getRoot px end
                  val root = getRoot p
                  fun compress x =
                    let val px = Array.sub (ancestor, x)
                    in if px = root then () else (Array.update (ancestor, x, root); compress px) end
                in
                  compress u;
                  root
                end
            end
          fun step k =
            if k >= n then ()
            else
              let
                val j = Vector.sub (post, k)
                val s = Vector.sub (rp, j)
                val e = Vector.sub (rp, j + 1)
                fun walkCols p =
                  if p >= e then ()
                  else
                    let
                      val i = Vector.sub (ci, p)
                    in
                      if i > j andalso Array.sub (first, j) > Array.sub (maxfirst, i) then
                        let
                          val () = Array.update (maxfirst, i, Array.sub (first, j))
                          val jprev = Array.sub (prevleaf, i)
                          val () = Array.update (prevleaf, i, j)
                          val top = if jprev = ~1 then i else findRoot jprev
                        in
                          Array.update (rc, i, Array.sub (rc, i) + Array.sub (depth, j) - Array.sub (depth, top))
                        end
                      else ();
                      walkCols (p + 1)
                    end
                val () = walkCols s
                val p = Vector.sub (parent, j)
              in
                if p <> ~1 then Array.update (ancestor, j, p) else ();
                step (k + 1)
              end
          val () = step 0
        in
          Array.vector rc
        end
    end

  fun reach {lower : 'a M.t, rhsCols : int vector, pinv : int vector option} : int vector =
    let
      val csc = M.toCsc lower
      val m = M.rows csc
      val n = M.cols csc
      val cp = M.colPtr csc
      val ri = M.rowIdx csc
      val () =
        case pinv of
          NONE => ()
        | SOME p =>
            if Vector.length p <> m then
              E.fail (E.DimensionMismatch,
                ("reach: pinv length " ^ Int.toString (Vector.length p)
                 ^ " <> rows " ^ Int.toString m))
            else
              let
                fun chk i =
                  if i >= m then ()
                  else
                    let val pv = Vector.sub (p, i)
                    in
                      if pv < ~1 orelse pv >= n then
                        E.fail (E.IndexOutOfBounds,
                          ("reach: pinv[" ^ Int.toString i ^ "] = " ^ Int.toString pv ^ " out of bounds"))
                      else chk (i + 1)
                    end
              in
                chk 0
              end
      val nr = Vector.length rhsCols
      fun chkRhs i =
        if i >= nr then ()
        else
          let val r = Vector.sub (rhsCols, i)
          in
            if r < 0 orelse r >= m then
              E.fail (E.IndexOutOfBounds,
                ("reach: rhs index " ^ Int.toString r ^ " out of range [0, " ^ Int.toString m ^ ")"))
            else chkRhs (i + 1)
          end
      val () = chkRhs 0
      val marked = Array.array (m, false)
      val stkNode = Array.array (m, 0)
      val stkPos = Array.array (m, 0)
      val stkEnd = Array.array (m, 0)
      val postRev = ref ([] : int list)
      fun dfsIterative start =
        let
          fun colBounds u =
            let
              val col =
                case pinv of
                  NONE => u
                | SOME p => Vector.sub (p, u)
            in
              if col < 0 orelse col >= n then (0, 0)
              else (Vector.sub (cp, col), Vector.sub (cp, col + 1))
            end
          val (s0, e0) = colBounds start
          val () = Array.update (marked, start, true)
          val () = Array.update (stkNode, 0, start)
          val () = Array.update (stkPos, 0, s0)
          val () = Array.update (stkEnd, 0, e0)
          fun loop sp =
            if sp <= 0 then ()
            else
              let
                val top = sp - 1
                val u = Array.sub (stkNode, top)
                val p = Array.sub (stkPos, top)
                val e = Array.sub (stkEnd, top)
              in
                if p >= e then
                  (postRev := u :: !postRev;
                   loop top)
                else
                  let
                    val () = Array.update (stkPos, top, p + 1)
                    val v = Vector.sub (ri, p)
                  in
                    if Array.sub (marked, v) then loop sp
                    else
                      let
                        val (sv, ev) = colBounds v
                      in
                        Array.update (marked, v, true);
                        Array.update (stkNode, sp, v);
                        Array.update (stkPos, sp, sv);
                        Array.update (stkEnd, sp, ev);
                        loop (sp + 1)
                      end
                  end
              end
        in
          loop 1
        end
      fun loopRhs i =
        if i >= nr then ()
        else
          let val r = Vector.sub (rhsCols, i)
          in
            if not (Array.sub (marked, r)) then dfsIterative r else ();
            loopRhs (i + 1)
          end
      val () = loopRhs 0
    in
      Vector.fromList (!postRev)
    end

  (* ---- Amestoy-Davis-Duff Quotient Graph AMD ---- *)

  fun amdGraph (n : int, xadj : int vector, adjncy : int vector) : int vector =
    if n = 0 then Vector.fromList []
    else if n = 1 then Vector.fromList [0]
    else
      let
        val denseThresh =
          if n <= 16 then n
          else Int.max (16, Real.floor (10.0 * Math.sqrt (Real.fromInt n)))
        val isDense = Array.tabulate (n, fn i =>
          (Vector.sub (xadj, i + 1) - Vector.sub (xadj, i)) > denseThresh)
        val denseNodesRev = ref ([] : int list)
        fun collectDense i =
          if i >= n then ()
          else (if Array.sub (isDense, i) then denseNodesRev := i :: !denseNodesRev else ();
                collectDense (i + 1))
        val () = collectDense 0
        val denseNodes = List.rev (!denseNodesRev)
        val nDense = List.length denseNodes
        val nNonDense = n - nDense
      in
        if nNonDense = 0 then Vector.tabulate (n, fn i => i)
        else
          let
            val emptyArr = Array.fromList []
            val varBuf = Array.array (n, emptyArr)
            val varLen = Array.array (n, 0)
            val elemBuf = Array.array (n, emptyArr)
            val elemLen = Array.array (n, 0)
            fun pushBuf (bufs, lens, u, x) =
              let
                val l = Array.sub (lens, u)
                val a = Array.sub (bufs, u)
                val cap = Array.length a
                val a' =
                  if l < cap then a
                  else
                    let
                      val newCap = if cap = 0 then 4 else cap * 2
                      val na = Array.array (newCap, 0)
                      fun cp k = if k >= l then () else (Array.update (na, k, Array.sub (a, k)); cp (k + 1))
                    in
                      cp 0;
                      Array.update (bufs, u, na);
                      na
                    end
              in
                Array.update (a', l, x);
                Array.update (lens, u, l + 1)
              end
            fun freeNode u =
              (Array.update (varBuf, u, emptyArr);
               Array.update (varLen, u, 0);
               Array.update (elemBuf, u, emptyArr);
               Array.update (elemLen, u, 0))
            val isAliveVar = Array.array (n, false)
            val isActiveElem = Array.array (n, false)
            val nv = Array.array (n, 0)
            val deg = Array.array (n, 0)
            val pe = Array.array (n, ~1)
            fun initNode i =
              if i >= n then ()
              else if Array.sub (isDense, i) then initNode (i + 1)
              else
                let
                  val s = Vector.sub (xadj, i)
                  val e = Vector.sub (xadj, i + 1)
                  fun cnt (p, c) =
                    if p >= e then c
                    else cnt (p + 1, if Array.sub (isDense, Vector.sub (adjncy, p)) then c else c + 1)
                  val d = cnt (s, 0)
                  val va = Array.array (Int.max (4, d), 0)
                  fun fill (p, k) =
                    if p >= e then ()
                    else
                      let val v = Vector.sub (adjncy, p)
                      in if Array.sub (isDense, v) then fill (p + 1, k)
                         else (Array.update (va, k, v); fill (p + 1, k + 1))
                      end
                in
                  fill (s, 0);
                  Array.update (varBuf, i, va);
                  Array.update (varLen, i, d);
                  Array.update (isAliveVar, i, true);
                  Array.update (nv, i, 1);
                  Array.update (deg, i, d);
                  initNode (i + 1)
                end
            val () = initNode 0

            (* Degree bucket doubly-linked list *)
            val head = Array.array (n + 1, ~1)
            val bNext = Array.array (n, ~1)
            val bPrev = Array.array (n, ~1)
            val inBucket = Array.array (n, false)
            val mindeg = ref n
            fun bucketInsert (u, d0) =
              let
                val d = Int.max (0, Int.min (n, d0))
                val h = Array.sub (head, d)
              in
                Array.update (bPrev, u, ~1);
                Array.update (bNext, u, h);
                if h <> ~1 then Array.update (bPrev, h, u) else ();
                Array.update (head, d, u);
                Array.update (inBucket, u, true);
                if d < !mindeg then mindeg := d else ()
              end
            fun bucketRemove u =
              if not (Array.sub (inBucket, u)) then ()
              else
                let
                  val pr = Array.sub (bPrev, u)
                  val nx = Array.sub (bNext, u)
                  val d = Int.max (0, Int.min (n, Array.sub (deg, u)))
                in
                  if pr <> ~1 then Array.update (bNext, pr, nx)
                  else Array.update (head, d, nx);
                  if nx <> ~1 then Array.update (bPrev, nx, pr) else ();
                  Array.update (bPrev, u, ~1);
                  Array.update (bNext, u, ~1);
                  Array.update (inBucket, u, false)
                end
            fun insertInitial i =
              if i < 0 then ()
              else
                (if Array.sub (isAliveVar, i) then bucketInsert (i, Array.sub (deg, i)) else ();
                 insertInitial (i - 1))
            val () = insertInitial (n - 1)

            val markArr = Array.array (n, 0)
            val markTag = ref 1
            val elemMark = Array.array (n, 0)
            val elemTag = ref 1
            val elemExt = Array.array (n, 0)
            val hashHead = Array.array (n, ~1)
            val hashNext = Array.array (n, ~1)
            val nel = ref 0

            fun elimLoop () =
              if !nel >= nNonDense then ()
              else
                let
                  fun findMin () =
                    if !mindeg > n then ~1
                    else if Array.sub (head, !mindeg) <> ~1 then Array.sub (head, !mindeg)
                    else (mindeg := !mindeg + 1; findMin ())
                  val p = findMin ()
                in
                  if p = ~1 then ()
                  else
                    let
                      val () = bucketRemove p
                      val mt = !markTag + 1
                      val () = markTag := mt
                      val () = Array.update (markArr, p, mt)
                      val lpRef = ref ([] : int list)
                      val degpRef = ref 0
                      val pVars = Array.sub (varBuf, p)
                      val pVarLen = Array.sub (varLen, p)
                      fun scanPVars k =
                        if k >= pVarLen then ()
                        else
                          let val j = Array.sub (pVars, k)
                          in
                            if Array.sub (isAliveVar, j) andalso Array.sub (markArr, j) <> mt then
                              (Array.update (markArr, j, mt);
                               lpRef := j :: !lpRef;
                               degpRef := !degpRef + Array.sub (nv, j))
                            else ();
                            scanPVars (k + 1)
                          end
                      val () = scanPVars 0
                      val pElems = Array.sub (elemBuf, p)
                      val pElemLen = Array.sub (elemLen, p)
                      fun scanPElems k =
                        if k >= pElemLen then ()
                        else
                          let val e = Array.sub (pElems, k)
                          in
                            if Array.sub (isActiveElem, e) then
                              let
                                val eVars = Array.sub (varBuf, e)
                                val eLen = Array.sub (varLen, e)
                                fun scanEVars idx =
                                  if idx >= eLen then ()
                                  else
                                    let val j = Array.sub (eVars, idx)
                                    in
                                      if Array.sub (isAliveVar, j) andalso Array.sub (markArr, j) <> mt then
                                        (Array.update (markArr, j, mt);
                                         lpRef := j :: !lpRef;
                                         degpRef := !degpRef + Array.sub (nv, j))
                                      else ();
                                      scanEVars (idx + 1)
                                    end
                              in
                                scanEVars 0;
                                Array.update (isActiveElem, e, false);
                                Array.update (pe, e, p);
                                freeNode e
                              end
                            else ();
                            scanPElems (k + 1)
                          end
                      val () = scanPElems 0
                      val lp = List.rev (!lpRef)
                      val degp = !degpRef
                      val () = Array.update (isAliveVar, p, false)
                      val () = Array.update (isActiveElem, p, true)
                      val () = nel := !nel + Array.sub (nv, p)
                      val lpArr = Array.fromList lp
                      val lpLen = Array.length lpArr
                      val () = Array.update (varBuf, p, lpArr)
                      val () = Array.update (varLen, p, lpLen)
                      val () = Array.update (elemBuf, p, emptyArr)
                      val () = Array.update (elemLen, p, 0)
                      val () = Array.update (deg, p, degp)
                    in
                      if null lp then elimLoop ()
                      else
                        let
                          (* External element degrees & aggressive element absorption *)
                          val et = !elemTag + 1
                          val () = elemTag := et
                          val touchedElems = ref ([] : int list)
                          fun markLpElems [] = ()
                            | markLpElems (j :: rest) =
                                let
                                  val nvJ = Array.sub (nv, j)
                                  val eBuf = Array.sub (elemBuf, j)
                                  val eLen = Array.sub (elemLen, j)
                                  fun stepE k =
                                    if k >= eLen then ()
                                    else
                                      let val e = Array.sub (eBuf, k)
                                      in
                                        if Array.sub (isActiveElem, e) then
                                          if Array.sub (elemMark, e) <> et then
                                            (Array.update (elemMark, e, et);
                                             Array.update (elemExt, e, Array.sub (deg, e) - nvJ);
                                             touchedElems := e :: !touchedElems)
                                          else
                                            Array.update (elemExt, e, Array.sub (elemExt, e) - nvJ)
                                        else ();
                                        stepE (k + 1)
                                      end
                                in
                                  stepE 0;
                                  markLpElems rest
                                end
                          val () = markLpElems lp
                          fun absorbElems [] = ()
                            | absorbElems (e :: rest) =
                                (if Array.sub (elemExt, e) <= 0 then
                                   (Array.update (isActiveElem, e, false);
                                    Array.update (pe, e, p);
                                    freeNode e)
                                 else ();
                                 absorbElems rest)
                          val () = absorbElems (!touchedElems)

                          (* Clean element/variable lists and compute approximate external degree *)
                          val hashes = Array.array (lpLen, 0)
                          val lpVec = Vector.fromList lp
                          val remAlive = nNonDense - !nel
                          fun cleanAndDeg idx =
                            if idx >= lpLen then ()
                            else
                              let
                                val j = Vector.sub (lpVec, idx)
                                val () = bucketRemove j
                                val eBuf = Array.sub (elemBuf, j)
                                val eLen = Array.sub (elemLen, j)
                                fun cleanE (k, dst, eSum, h) =
                                  if k >= eLen then (dst, eSum, h)
                                  else
                                    let val e = Array.sub (eBuf, k)
                                    in
                                      if Array.sub (isActiveElem, e) then
                                        let
                                          val ee = Array.sub (elemExt, e)
                                          val eSum' = if eSum >= nNonDense then nNonDense else Int.min (nNonDense, eSum + ee)
                                          val h' = (h + e) mod n
                                        in
                                          Array.update (eBuf, dst, e);
                                          cleanE (k + 1, dst + 1, eSum', h')
                                        end
                                      else
                                        cleanE (k + 1, dst, eSum, h)
                                    end
                                val (newELen, eSum, hE) = cleanE (0, 0, 0, 0)
                                val () = Array.update (elemLen, j, newELen)
                                val () = pushBuf (elemBuf, elemLen, j, p)
                                val hE' = (hE + p) mod n
                                val vBuf = Array.sub (varBuf, j)
                                val vLen = Array.sub (varLen, j)
                                fun cleanV (k, dst, vDeg, h) =
                                  if k >= vLen then (dst, vDeg, h)
                                  else
                                    let val v = Array.sub (vBuf, k)
                                    in
                                      if Array.sub (isAliveVar, v) andalso Array.sub (markArr, v) <> mt then
                                        let
                                          val nvV = Array.sub (nv, v)
                                          val vDeg' = if vDeg >= nNonDense then nNonDense else Int.min (nNonDense, vDeg + nvV)
                                          val h' = (h + v) mod n
                                        in
                                          Array.update (vBuf, dst, v);
                                          cleanV (k + 1, dst + 1, vDeg', h')
                                        end
                                      else
                                        cleanV (k + 1, dst, vDeg, h)
                                    end
                                val (newVLen, vDeg, hV) = cleanV (0, 0, 0, 0)
                                val () = Array.update (varLen, j, newVLen)
                                val nvJ = Array.sub (nv, j)
                                val maxExt = Int.max (0, remAlive - nvJ)
                                val dRaw = Int.min (maxExt, (degp - nvJ) + Int.min (maxExt, vDeg + eSum))
                                val dOld = Int.min (maxExt, Array.sub (deg, j) + (degp - nvJ))
                                val dBound = Int.min (maxExt, Int.min (dOld, dRaw))
                                val dFinal = Int.max (0, Int.min (nNonDense - 1, dBound))
                                val h = (hE' + hV) mod n
                              in
                                Array.update (deg, j, dFinal);
                                Array.update (hashes, idx, h);
                                cleanAndDeg (idx + 1)
                              end
                          val () = cleanAndDeg 0

                          (* Supervariable detection via hash buckets *)
                          val usedBuckets = ref ([] : int list)
                          fun fillHash idx =
                            if idx >= lpLen then ()
                            else
                              let
                                val j = Vector.sub (lpVec, idx)
                                val h = Array.sub (hashes, idx)
                                val cur = Array.sub (hashHead, h)
                              in
                                if cur = ~1 then usedBuckets := h :: !usedBuckets else ();
                                Array.update (hashNext, j, cur);
                                Array.update (hashHead, h, j);
                                fillHash (idx + 1)
                              end
                          val () = fillHash 0

                          fun detectSuper [] = ()
                            | detectSuper (h :: restH) =
                                let
                                  fun walkBucket j1 =
                                    if j1 = ~1 then ()
                                    else if not (Array.sub (isAliveVar, j1)) then
                                      walkBucket (Array.sub (hashNext, j1))
                                    else
                                      let
                                        val j1ELen = Array.sub (elemLen, j1)
                                        val j1VLen = Array.sub (varLen, j1)
                                        val j1EBuf = Array.sub (elemBuf, j1)
                                        val j1VBuf = Array.sub (varBuf, j1)
                                        val et2 = !elemTag + 1
                                        val mt2 = !markTag + 1
                                        val () = (elemTag := et2; markTag := mt2)
                                        fun stampE k =
                                          if k >= j1ELen then ()
                                          else (Array.update (elemMark, Array.sub (j1EBuf, k), et2); stampE (k + 1))
                                        fun stampV k =
                                          if k >= j1VLen then ()
                                          else (Array.update (markArr, Array.sub (j1VBuf, k), mt2); stampV (k + 1))
                                        val () = (stampE 0; stampV 0)
                                        fun checkSame j2 =
                                          if Array.sub (elemLen, j2) <> j1ELen
                                             orelse Array.sub (varLen, j2) <> j1VLen then false
                                          else
                                            let
                                              val e2 = Array.sub (elemBuf, j2)
                                              val v2 = Array.sub (varBuf, j2)
                                              fun okE k =
                                                if k >= j1ELen then true
                                                else Array.sub (elemMark, Array.sub (e2, k)) = et2 andalso okE (k + 1)
                                              fun okV k =
                                                if k >= j1VLen then true
                                                else Array.sub (markArr, Array.sub (v2, k)) = mt2 andalso okV (k + 1)
                                            in
                                              okE 0 andalso okV 0
                                            end
                                        fun mergePeers j2 =
                                          if j2 = ~1 then ()
                                          else
                                            let val nx = Array.sub (hashNext, j2)
                                            in
                                              if Array.sub (isAliveVar, j2) andalso checkSame j2 then
                                                let val w2 = Array.sub (nv, j2)
                                                in
                                                  Array.update (nv, j1, Array.sub (nv, j1) + w2);
                                                  Array.update (nv, j2, 0);
                                                  Array.update (isAliveVar, j2, false);
                                                  Array.update (pe, j2, j1);
                                                  Array.update (deg, j1, Int.max (0, Array.sub (deg, j1) - w2));
                                                  freeNode j2
                                                end
                                              else ();
                                              mergePeers nx
                                            end
                                      in
                                        mergePeers (Array.sub (hashNext, j1));
                                        walkBucket (Array.sub (hashNext, j1))
                                      end
                                in
                                  walkBucket (Array.sub (hashHead, h));
                                  Array.update (hashHead, h, ~1);
                                  detectSuper restH
                                end
                          val () = detectSuper (!usedBuckets)

                          fun reinsert idx =
                            if idx >= lpLen then ()
                            else
                              let val j = Vector.sub (lpVec, idx)
                              in
                                if Array.sub (isAliveVar, j) then
                                  bucketInsert (j, Array.sub (deg, j))
                                else ();
                                reinsert (idx + 1)
                              end
                          val () = reinsert 0
                        in
                          elimLoop ()
                        end
                    end
                end
            val () = elimLoop ()

            (* Postorder assembly forest pe (excluding dense nodes), placing absorbed vars right before supernode rep *)
            val chHead = Array.array (n, ~1)
            val chNext = Array.array (n, ~1)
            val isAbsVar = Array.tabulate (n, fn i => not (Array.sub (isDense, i)) andalso Array.sub (nv, i) = 0)
            (* Insert absorbed supervariables first (so elements come first when pushed onto stack, or after?
               Wait: pushing absorbed vars onto head LAST makes them pop FIRST? No: we want absorbed vars visited AFTER child elements, right before parent!
               So in chHead linked list (popped LIFO), push absorbed vars FIRST (at tail of list) and child elements SECOND (at head of list),
               or push all in reverse: push absorbed vars n-1..0, then push child elements n-1..0! *)
            fun addChildren (wantAbs, i) =
              if i < 0 then ()
              else
                (if not (Array.sub (isDense, i)) andalso Array.sub (isAbsVar, i) = wantAbs then
                   let val p = Array.sub (pe, i)
                   in
                     if p <> ~1 then
                       (Array.update (chNext, i, Array.sub (chHead, p));
                        Array.update (chHead, p, i))
                     else ()
                   end
                 else ();
                 addChildren (wantAbs, i - 1))
            val () = addChildren (true, n - 1)
            val () = addChildren (false, n - 1)

            val outPerm = Array.array (n, 0)
            val stk = Array.array (n, 0)
            val outPos = ref 0
            fun walkForest root =
              let
                val () = Array.update (stk, 0, root)
                fun loop sp =
                  if sp <= 0 then ()
                  else
                    let
                      val u = Array.sub (stk, sp - 1)
                      val c = Array.sub (chHead, u)
                    in
                      if c = ~1 then
                        (Array.update (outPerm, !outPos, u);
                         outPos := !outPos + 1;
                         loop (sp - 1))
                      else
                        (Array.update (chHead, u, Array.sub (chNext, c));
                         Array.update (stk, sp, c);
                         loop (sp + 1))
                    end
              in
                loop 1
              end
            fun scanRoots i =
              if i >= n then ()
              else
                (if not (Array.sub (isDense, i)) andalso Array.sub (pe, i) = ~1 then walkForest i else ();
                 scanRoots (i + 1))
            val () = scanRoots 0
            fun appendDense [] = ()
              | appendDense (d :: rest) =
                  (Array.update (outPerm, !outPos, d);
                   outPos := !outPos + 1;
                   appendDense rest)
            val () = appendDense denseNodes
          in
            Array.vector outPerm
          end
      end

  fun amdOrder (a : 'a M.t) : int vector =
    let
      val (n, xadj, adjncy) = symmetrizeGraph a
    in
      amdGraph (n, xadj, adjncy)
    end

  (* ---- Davis-Gilbert-Larimore-Ng COLAMD ---- *)

  fun colamdOrder (a : 'a M.t) : int vector =
    let
      val m = M.rows a
      val n = M.cols a
    in
      if n = 0 then Vector.fromList []
      else if n = 1 then Vector.fromList [0]
      else if m = 0 then Vector.tabulate (n, fn i => i)
      else
        let
          val csr = M.toCsr a
          val csc = M.toCsc csr
          val rp = M.rowPtr csr
          val ci = M.colIdx csr
          val cp = M.colPtr csc
          val ri = M.rowIdx csc
          val denseRowThresh =
            if m <= 16 then m
            else Int.max (16, Real.floor (10.0 * Math.sqrt (Real.fromInt n)))
          val denseColThresh =
            if n <= 16 then n
            else Int.max (16, Real.floor (10.0 * Math.sqrt (Real.fromInt (Int.min (m, n)))))

          val emptyArr = Array.fromList []
          val colRows = Array.array (n, emptyArr)
          val colLen = Array.array (n, 0)
          val aliveCol = Array.array (n, false)
          val colWeight = Array.array (n, 1)
          val memNext = Array.array (n, ~1)
          val memTail = Array.tabulate (n, fn j => j)

          val rowCols = Array.array (m, emptyArr)
          val rowLen = Array.array (m, 0)
          val rowWeight = Array.array (m, 0)
          val aliveRow = Array.array (m, false)

          val outPerm = Array.array (n, 0)
          val outPos = ref 0
          val denseColsRev = ref ([] : int list)

          fun classifyCols j =
            if j >= n then ()
            else
              let val cDeg = Vector.sub (cp, j + 1) - Vector.sub (cp, j)
              in
                if cDeg = 0 then
                  (Array.update (outPerm, !outPos, j);
                   outPos := !outPos + 1)
                else if cDeg > denseColThresh then
                  denseColsRev := j :: !denseColsRev
                else
                  Array.update (aliveCol, j, true);
                classifyCols (j + 1)
              end
          val () = classifyCols 0
          val denseCols = List.rev (!denseColsRev)

          fun initRows r =
            if r >= m then ()
            else
              let
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                val rDeg = e - s
              in
                if rDeg = 0 orelse rDeg > denseRowThresh then ()
                else
                  let
                    fun cnt (p, c) =
                      if p >= e then c
                      else cnt (p + 1, if Array.sub (aliveCol, Vector.sub (ci, p)) then c + 1 else c)
                    val len = cnt (s, 0)
                  in
                    if len > 0 then
                      let
                        val arr = Array.array (len, 0)
                        fun fill (p, dst) =
                          if p >= e then ()
                          else
                            let val c = Vector.sub (ci, p)
                            in
                              if Array.sub (aliveCol, c) then
                                (Array.update (arr, dst, c); fill (p + 1, dst + 1))
                              else fill (p + 1, dst)
                            end
                      in
                        fill (s, 0);
                        Array.update (rowCols, r, arr);
                        Array.update (rowLen, r, len);
                        Array.update (rowWeight, r, len);
                        Array.update (aliveRow, r, true)
                      end
                    else ()
                  end;
                initRows (r + 1)
              end
          val () = initRows 0

          fun initColLists j =
            if j >= n then ()
            else if not (Array.sub (aliveCol, j)) then initColLists (j + 1)
            else
              let
                val s = Vector.sub (cp, j)
                val e = Vector.sub (cp, j + 1)
                fun cnt (p, c) =
                  if p >= e then c
                  else cnt (p + 1, if Array.sub (aliveRow, Vector.sub (ri, p)) then c + 1 else c)
                val len = cnt (s, 0)
              in
                if len = 0 then
                  (Array.update (aliveCol, j, false);
                   Array.update (outPerm, !outPos, j);
                   outPos := !outPos + 1)
                else
                  let
                    val arr = Array.array (Int.max (4, len), 0)
                    fun fill (p, dst) =
                      if p >= e then ()
                      else
                        let val r = Vector.sub (ri, p)
                        in
                          if Array.sub (aliveRow, r) then
                            (Array.update (arr, dst, r); fill (p + 1, dst + 1))
                          else fill (p + 1, dst)
                        end
                  in
                    fill (s, 0);
                    Array.update (colRows, j, arr);
                    Array.update (colLen, j, len)
                  end;
                initColLists (j + 1)
              end
          val () = initColLists 0

          fun pushColRow (u, r) =
            let
              val l = Array.sub (colLen, u)
              val a = Array.sub (colRows, u)
              val cap = Array.length a
              val a' =
                if l < cap then a
                else
                  let
                    val newCap = if cap = 0 then 4 else cap * 2
                    val na = Array.array (newCap, 0)
                    fun cp k = if k >= l then () else (Array.update (na, k, Array.sub (a, k)); cp (k + 1))
                  in
                    cp 0;
                    Array.update (colRows, u, na);
                    na
                  end
            in
              Array.update (a', l, r);
              Array.update (colLen, u, l + 1)
            end

          val nRemaining = ref 0
          fun countAlive j =
            if j >= n then ()
            else (if Array.sub (aliveCol, j) then nRemaining := !nRemaining + 1 else ();
                  countAlive (j + 1))
          val () = countAlive 0

          val score = Array.array (n, 0)
          val head = Array.array (n + 1, ~1)
          val bNext = Array.array (n, ~1)
          val bPrev = Array.array (n, ~1)
          val inBucket = Array.array (n, false)
          val minScore = ref n

          fun bucketInsert (j, sc0) =
            let
              val sc = Int.max (0, Int.min (n, sc0))
              val h = Array.sub (head, sc)
            in
              Array.update (bPrev, j, ~1);
              Array.update (bNext, j, h);
              if h <> ~1 then Array.update (bPrev, h, j) else ();
              Array.update (head, sc, j);
              Array.update (inBucket, j, true);
              if sc < !minScore then minScore := sc else ()
            end

          fun bucketRemove j =
            if not (Array.sub (inBucket, j)) then ()
            else
              let
                val pr = Array.sub (bPrev, j)
                val nx = Array.sub (bNext, j)
                val sc = Int.max (0, Int.min (n, Array.sub (score, j)))
              in
                if pr <> ~1 then Array.update (bNext, pr, nx)
                else Array.update (head, sc, nx);
                if nx <> ~1 then Array.update (bPrev, nx, pr) else ();
                Array.update (bPrev, j, ~1);
                Array.update (bNext, j, ~1);
                Array.update (inBucket, j, false)
              end

          fun initScores j =
            if j < 0 then ()
            else
              (if Array.sub (aliveCol, j) then
                 let
                   val cBuf = Array.sub (colRows, j)
                   val cLen = Array.sub (colLen, j)
                   fun sumDeg (k, acc) =
                     if k >= cLen then acc
                     else
                       let
                         val r = Array.sub (cBuf, k)
                         val add = Int.max (0, Array.sub (rowWeight, r) - 1)
                         val nxt = if acc >= n then n else Int.min (n, acc + add)
                       in
                         sumDeg (k + 1, nxt)
                       end
                   val sc = Int.min (!nRemaining - 1, sumDeg (0, 0))
                 in
                   Array.update (score, j, sc);
                   bucketInsert (j, sc)
                 end
               else ();
               initScores (j - 1))
          val () = initScores (n - 1)

          val colMark = Array.array (n, 0)
          val colTag = ref 1
          val rowMark = Array.array (m, 0)
          val rowTag = ref 1
          val rowExt = Array.array (m, 0)
          val hashHead = Array.array (n, ~1)
          val hashNext = Array.array (n, ~1)

          fun emitCol j =
            let
              fun emitChain u =
                if u = ~1 then ()
                else
                  let val nx = Array.sub (memNext, u)
                  in
                    Array.update (outPerm, !outPos, u);
                    outPos := !outPos + 1;
                    Array.update (memNext, u, ~1);
                    emitChain nx
                  end
            in
              emitChain j
            end

          fun elimLoop () =
            if !nRemaining <= 0 then ()
            else
              let
                fun findMin () =
                  if !minScore > n then ~1
                  else if Array.sub (head, !minScore) <> ~1 then Array.sub (head, !minScore)
                  else (minScore := !minScore + 1; findMin ())
                val p = findMin ()
              in
                if p = ~1 then ()
                else
                  let
                    val () = bucketRemove p
                    val () = Array.update (aliveCol, p, false)
                    val () = nRemaining := !nRemaining - Array.sub (colWeight, p)
                    val () = emitCol p
                    val ct = !colTag + 1
                    val () = colTag := ct
                    val () = Array.update (colMark, p, ct)
                    val pRows = Array.sub (colRows, p)
                    val pRowLen = Array.sub (colLen, p)
                    val pivColsRef = ref ([] : int list)
                    val pivWRef = ref 0
                    val firstRowRef = ref ~1
                    fun scanPRows k =
                      if k >= pRowLen then ()
                      else
                        let val r = Array.sub (pRows, k)
                        in
                          if Array.sub (aliveRow, r) then
                            let
                              val rCols = Array.sub (rowCols, r)
                              val rLen = Array.sub (rowLen, r)
                              fun scanRC idx =
                                if idx >= rLen then ()
                                else
                                  let val c = Array.sub (rCols, idx)
                                  in
                                    if Array.sub (aliveCol, c) andalso Array.sub (colMark, c) <> ct then
                                      (Array.update (colMark, c, ct);
                                       pivColsRef := c :: !pivColsRef;
                                       pivWRef := !pivWRef + Array.sub (colWeight, c))
                                    else ();
                                    scanRC (idx + 1)
                                  end
                            in
                              scanRC 0;
                              if !firstRowRef = ~1 then firstRowRef := r else ();
                              Array.update (aliveRow, r, false);
                              Array.update (rowCols, r, emptyArr);
                              Array.update (rowLen, r, 0)
                            end
                          else ();
                          scanPRows (k + 1)
                        end
                    val () = scanPRows 0
                    val () = (Array.update (colRows, p, emptyArr); Array.update (colLen, p, 0))
                    val pivCols = List.rev (!pivColsRef)
                    val pivW = !pivWRef
                    val newR = !firstRowRef
                  in
                    if null pivCols orelse newR = ~1 then elimLoop ()
                    else
                      let
                        val pivArr = Array.fromList pivCols
                        val pivLen = Array.length pivArr
                        val () = Array.update (rowCols, newR, pivArr)
                        val () = Array.update (rowLen, newR, pivLen)
                        val () = Array.update (rowWeight, newR, pivW)
                        val () = Array.update (aliveRow, newR, true)

                        (* Row absorption: compute |row[r] \ pivCols| *)
                        val rt = !rowTag + 1
                        val () = rowTag := rt
                        val touchedRows = ref ([] : int list)
                        fun markPivRows idx =
                          if idx >= pivLen then ()
                          else
                            let
                              val c = Array.sub (pivArr, idx)
                              val cw = Array.sub (colWeight, c)
                              val cRows = Array.sub (colRows, c)
                              val cLen = Array.sub (colLen, c)
                              fun stepR k =
                                if k >= cLen then ()
                                else
                                  let val r = Array.sub (cRows, k)
                                  in
                                    if Array.sub (aliveRow, r) andalso r <> newR then
                                      if Array.sub (rowMark, r) <> rt then
                                        (Array.update (rowMark, r, rt);
                                         Array.update (rowExt, r, Array.sub (rowWeight, r) - cw);
                                         touchedRows := r :: !touchedRows)
                                      else
                                        Array.update (rowExt, r, Array.sub (rowExt, r) - cw)
                                    else ();
                                    stepR (k + 1)
                                  end
                            in
                              stepR 0;
                              markPivRows (idx + 1)
                            end
                        val () = markPivRows 0
                        fun absorbRows [] = ()
                          | absorbRows (r :: rest) =
                              (if Array.sub (rowExt, r) <= 0 then
                                 (Array.update (aliveRow, r, false);
                                  Array.update (rowCols, r, emptyArr);
                                  Array.update (rowLen, r, 0))
                               else ();
                               absorbRows rest)
                        val () = absorbRows (!touchedRows)

                        (* Update column row-lists, scores, and compute hashes for supercolumns *)
                        val hashes = Array.array (pivLen, 0)
                        fun updateCols idx =
                          if idx >= pivLen then ()
                          else
                            let
                              val c = Array.sub (pivArr, idx)
                              val () = bucketRemove c
                              val cRows = Array.sub (colRows, c)
                              val cLen = Array.sub (colLen, c)
                              fun cleanR (k, dst, extSum, h) =
                                if k >= cLen then (dst, extSum, h)
                                else
                                  let val r = Array.sub (cRows, k)
                                  in
                                    if Array.sub (aliveRow, r) andalso r <> newR then
                                      let
                                        val re = Array.sub (rowExt, r)
                                        val extSum' = if extSum >= n then n else Int.min (n, extSum + re)
                                        val h' = (h + r) mod n
                                      in
                                        Array.update (cRows, dst, r);
                                        cleanR (k + 1, dst + 1, extSum', h')
                                      end
                                    else
                                      cleanR (k + 1, dst, extSum, h)
                                  end
                              val (newCLen, extSum, h0) = cleanR (0, 0, 0, 0)
                              val () = Array.update (colLen, c, newCLen)
                              val () = pushColRow (c, newR)
                              val cw = Array.sub (colWeight, c)
                              val maxSc = Int.max (0, !nRemaining - cw)
                              val sc = Int.max (0, Int.min (maxSc, (pivW - cw) + extSum))
                            in
                              Array.update (score, c, sc);
                              Array.update (hashes, idx, (h0 + newR) mod n);
                              updateCols (idx + 1)
                            end
                        val () = updateCols 0

                        (* Supercolumn detection *)
                        val usedBuckets = ref ([] : int list)
                        fun fillHash idx =
                          if idx >= pivLen then ()
                          else
                            let
                              val c = Array.sub (pivArr, idx)
                              val h = Array.sub (hashes, idx)
                              val cur = Array.sub (hashHead, h)
                            in
                              if cur = ~1 then usedBuckets := h :: !usedBuckets else ();
                              Array.update (hashNext, c, cur);
                              Array.update (hashHead, h, c);
                              fillHash (idx + 1)
                            end
                        val () = fillHash 0

                        fun detectSuper [] = ()
                          | detectSuper (h :: restH) =
                              let
                                fun walkBucket c1 =
                                  if c1 = ~1 then ()
                                  else if not (Array.sub (aliveCol, c1)) then
                                    walkBucket (Array.sub (hashNext, c1))
                                  else
                                    let
                                      val c1Len = Array.sub (colLen, c1)
                                      val c1Buf = Array.sub (colRows, c1)
                                      val rt2 = !rowTag + 1
                                      val () = rowTag := rt2
                                      fun stamp k =
                                        if k >= c1Len then ()
                                        else (Array.update (rowMark, Array.sub (c1Buf, k), rt2); stamp (k + 1))
                                      val () = stamp 0
                                      fun sameRows c2 =
                                        if Array.sub (colLen, c2) <> c1Len then false
                                        else
                                          let
                                            val c2Buf = Array.sub (colRows, c2)
                                            fun chk k =
                                              if k >= c1Len then true
                                              else Array.sub (rowMark, Array.sub (c2Buf, k)) = rt2 andalso chk (k + 1)
                                          in
                                            chk 0
                                          end
                                      fun mergePeers c2 =
                                        if c2 = ~1 then ()
                                        else
                                          let val nx = Array.sub (hashNext, c2)
                                          in
                                            if Array.sub (aliveCol, c2) andalso sameRows c2 then
                                              let val w2 = Array.sub (colWeight, c2)
                                              in
                                                Array.update (colWeight, c1, Array.sub (colWeight, c1) + w2);
                                                Array.update (memNext, Array.sub (memTail, c1), c2);
                                                Array.update (memTail, c1, Array.sub (memTail, c2));
                                                Array.update (colWeight, c2, 0);
                                                Array.update (aliveCol, c2, false);
                                                Array.update (colRows, c2, emptyArr);
                                                Array.update (colLen, c2, 0);
                                                Array.update (score, c1, Int.max (0, Array.sub (score, c1) - w2))
                                              end
                                            else ();
                                            mergePeers nx
                                          end
                                    in
                                      mergePeers (Array.sub (hashNext, c1));
                                      walkBucket (Array.sub (hashNext, c1))
                                    end
                              in
                                walkBucket (Array.sub (hashHead, h));
                                Array.update (hashHead, h, ~1);
                                detectSuper restH
                              end
                        val () = detectSuper (!usedBuckets)

                        fun reinsert idx =
                          if idx >= pivLen then ()
                          else
                            let val c = Array.sub (pivArr, idx)
                            in
                              if Array.sub (aliveCol, c) then
                                bucketInsert (c, Array.sub (score, c))
                              else ();
                              reinsert (idx + 1)
                            end
                        val () = reinsert 0
                      in
                        elimLoop ()
                      end
                  end
              end
          val () = elimLoop ()

          fun appendDense [] = ()
            | appendDense (d :: rest) =
                (Array.update (outPerm, !outPos, d);
                 outPos := !outPos + 1;
                 appendDense rest)
          val () = appendDense denseCols
        in
          Array.vector outPerm
        end
    end

  (* ---- Reverse Cuthill-McKee (George-Liu Pseudo-Peripheral) ---- *)

  fun rcmOrder (a : 'a M.t) : int vector =
    let
      val (n, xadj, adjncy) = symmetrizeGraph a
    in
      if n = 0 then Vector.fromList []
      else if n = 1 then Vector.fromList [0]
      else
        let
          val deg = Vector.tabulate (n, fn i => Vector.sub (xadj, i + 1) - Vector.sub (xadj, i))
          val visited = Array.array (n, false)
          val bfsMark = Array.array (n, 0)
          val bfsTag = ref 1
          val qArr = Array.array (n, 0)
          val nbrBuf = Array.array (n, (0, 0))
          val outPerm = Array.array (n, 0)
          val outPos = ref 0

          fun levelStats start =
            let
              val tag = !bfsTag + 1
              val () = bfsTag := tag
              val () = Array.update (bfsMark, start, tag)
              val () = Array.update (qArr, 0, start)
              fun bfsLevel (lvlStart, lvlEnd, height) =
                let
                  fun expand (i, nextEnd) =
                    if i >= lvlEnd then nextEnd
                    else
                      let
                        val u = Array.sub (qArr, i)
                        val s = Vector.sub (xadj, u)
                        val e = Vector.sub (xadj, u + 1)
                        fun scanNbr (p, dst) =
                          if p >= e then dst
                          else
                            let val v = Vector.sub (adjncy, p)
                            in
                              if Array.sub (bfsMark, v) <> tag then
                                (Array.update (bfsMark, v, tag);
                                 Array.update (qArr, dst, v);
                                 scanNbr (p + 1, dst + 1))
                              else scanNbr (p + 1, dst)
                            end
                      in
                        expand (i + 1, scanNbr (s, nextEnd))
                      end
                  val nextEnd = expand (lvlStart, lvlEnd)
                in
                  if nextEnd = lvlEnd then
                    let
                      fun bestLast (i, bestU, bestD) =
                        if i >= lvlEnd then bestU
                        else
                          let
                            val u = Array.sub (qArr, i)
                            val du = Vector.sub (deg, u)
                          in
                            if du < bestD orelse (du = bestD andalso u < bestU) then
                              bestLast (i + 1, u, du)
                            else
                              bestLast (i + 1, bestU, bestD)
                          end
                      val firstU = Array.sub (qArr, lvlStart)
                    in
                      (height, bestLast (lvlStart + 1, firstU, Vector.sub (deg, firstU)))
                    end
                  else
                    bfsLevel (lvlEnd, nextEnd, height + 1)
                end
            in
              bfsLevel (0, 1, 0)
            end

          fun findPseudoPeripheral seed =
            let
              val (h0, cand0) = levelStats seed
              fun refine (cur, curH, cand) =
                let val (h1, nextCand) = levelStats cand
                in
                  if h1 > curH then refine (cand, h1, nextCand)
                  else cur
                end
            in
              refine (seed, h0, cand0)
            end

          fun bfsComponent root =
            let
              val () = Array.update (visited, root, true)
              val () = Array.update (qArr, 0, root)
              fun loop (head, tail) =
                if head >= tail then tail
                else
                  let
                    val u = Array.sub (qArr, head)
                    val s = Vector.sub (xadj, u)
                    val e = Vector.sub (xadj, u + 1)
                    fun gather (p, cnt) =
                      if p >= e then cnt
                      else
                        let val v = Vector.sub (adjncy, p)
                        in
                          if not (Array.sub (visited, v)) then
                            (Array.update (visited, v, true);
                             Array.update (nbrBuf, cnt, (Vector.sub (deg, v), v));
                             gather (p + 1, cnt + 1))
                          else gather (p + 1, cnt)
                        end
                    val cnt = gather (s, 0)
                    val () = sortByKeyAsc (nbrBuf, 0, cnt)
                    fun pushNbr k =
                      if k >= cnt then ()
                      else (Array.update (qArr, tail + k, #2 (Array.sub (nbrBuf, k))); pushNbr (k + 1))
                    val () = pushNbr 0
                  in
                    loop (head + 1, tail + cnt)
                  end
              val compLen = loop (0, 1)
              val base = !outPos
              fun emitRev k =
                if k >= compLen then ()
                else
                  (Array.update (outPerm, base + k, Array.sub (qArr, compLen - 1 - k));
                   emitRev (k + 1))
              val () = emitRev 0
            in
              outPos := base + compLen
            end

          fun scanSeeds seed =
            if seed >= n then ()
            else
              (if not (Array.sub (visited, seed)) then
                 if Vector.sub (deg, seed) = 0 then
                   (Array.update (visited, seed, true);
                    Array.update (outPerm, !outPos, seed);
                    outPos := !outPos + 1)
                 else
                   let val r = findPseudoPeripheral seed
                   in bfsComponent r end
               else ();
               scanSeeds (seed + 1))
          val () = scanSeeds 0
        in
          Array.vector outPerm
        end
    end

  (* ---- Hopcroft-Karp Bipartite Matching (Iterative) ---- *)

  fun hopcroftKarp (m : int, n : int, rp : int vector, ci : int vector)
      : int vector * int vector * int =
    if m = 0 orelse n = 0 then
      (Vector.tabulate (m, fn _ => ~1), Vector.tabulate (n, fn _ => ~1), 0)
    else
      let
        val matchR = Array.array (m, ~1)
        val matchC = Array.array (n, ~1)
        val matched = ref 0

        (* Greedy initial pass *)
        fun greedy r =
          if r >= m then ()
          else
            let
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              fun findFree p =
                if p >= e then ()
                else
                  let val c = Vector.sub (ci, p)
                  in
                    if Array.sub (matchC, c) = ~1 then
                      (Array.update (matchR, r, c);
                       Array.update (matchC, c, r);
                       matched := !matched + 1)
                    else findFree (p + 1)
                  end
            in
              findFree s;
              greedy (r + 1)
            end
        val () = greedy 0

        val dist = Array.array (m, ~1)
        val queue = Array.array (m, 0)
        val stkR = Array.array (m + 1, 0)
        val stkP = Array.array (m + 1, 0)
        val stkPrevC = Array.array (m + 1, ~1)

        fun bfs () : int =
          let
            val inf = m + 1
            val distNil = ref inf
            val qTail = ref 0
            fun initQ r =
              if r >= m then ()
              else
                (if Array.sub (matchR, r) = ~1 then
                   (Array.update (dist, r, 0);
                    Array.update (queue, !qTail, r);
                    qTail := !qTail + 1)
                 else Array.update (dist, r, inf);
                 initQ (r + 1))
            val () = initQ 0
            fun step qHead =
              if qHead >= !qTail then !distNil
              else
                let
                  val r = Array.sub (queue, qHead)
                  val dr = Array.sub (dist, r)
                in
                  if dr >= !distNil then step (qHead + 1)
                  else
                    let
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      fun scan p =
                        if p >= e then ()
                        else
                          let
                            val c = Vector.sub (ci, p)
                            val r2 = Array.sub (matchC, c)
                          in
                            if r2 = ~1 then
                              (if dr + 1 < !distNil then distNil := dr + 1 else ())
                            else if Array.sub (dist, r2) = inf then
                              (Array.update (dist, r2, dr + 1);
                               Array.update (queue, !qTail, r2);
                               qTail := !qTail + 1)
                            else ();
                            scan (p + 1)
                          end
                    in
                      scan s;
                      step (qHead + 1)
                    end
                end
          in
            step 0
          end

        fun dfsIterative (startR : int, distNil : int, inf : int) : bool =
          let
            val () = Array.update (stkR, 0, startR)
            val () = Array.update (stkP, 0, Vector.sub (rp, startR))
            val () = Array.update (stkPrevC, 0, ~1)
            fun unwindAug (sp, c) =
              if sp < 0 then ()
              else
                let
                  val r = Array.sub (stkR, sp)
                  val nextC = Array.sub (stkPrevC, sp)
                in
                  Array.update (matchR, r, c);
                  Array.update (matchC, c, r);
                  Array.update (dist, r, inf);
                  unwindAug (sp - 1, nextC)
                end
            fun loop sp =
              if sp <= 0 then false
              else
                let
                  val top = sp - 1
                  val r = Array.sub (stkR, top)
                  val p = Array.sub (stkP, top)
                  val e = Vector.sub (rp, r + 1)
                in
                  if p >= e then
                    (Array.update (dist, r, inf);
                     loop top)
                  else
                    let
                      val () = Array.update (stkP, top, p + 1)
                      val c = Vector.sub (ci, p)
                      val r2 = Array.sub (matchC, c)
                    in
                      if r2 = ~1 then
                        (if Array.sub (dist, r) + 1 = distNil then
                           (unwindAug (top, c);
                            Array.update (dist, r, inf);
                            true)
                         else loop sp)
                      else if Array.sub (dist, r2) = Array.sub (dist, r) + 1 then
                        (Array.update (stkR, sp, r2);
                         Array.update (stkP, sp, Vector.sub (rp, r2));
                         Array.update (stkPrevC, sp, c);
                         loop (sp + 1))
                      else loop sp
                    end
                end
          in
            loop 1
          end

        fun phase () =
          let
            val inf = m + 1
            val distNil = bfs ()
          in
            if distNil = inf then ()
            else
              let
                fun tryRows r =
                  if r >= m then ()
                  else
                    (if Array.sub (matchR, r) = ~1 then
                       if dfsIterative (r, distNil, inf) then
                         matched := !matched + 1
                       else ()
                     else ();
                     tryRows (r + 1))
              in
                tryRows 0;
                phase ()
              end
          end
        val () = phase ()
      in
        (Array.vector matchR, Array.vector matchC, !matched)
      end

  (* ---- Tarjan SCC (Iterative) ---- *)

  fun tarjanScc (k : int, adjHead : int vector, adjTo : int vector) : int list list =
    if k = 0 then []
    else
      let
        val indexArr = Array.array (k, ~1)
        val lowlink = Array.array (k, 0)
        val onStack = Array.array (k, false)
        val tStack = Array.array (k, 0)
        val tTop = ref 0
        val curIdx = ref 0
        val dfsNode = Array.array (k, 0)
        val dfsEdge = Array.array (k, 0)
        val sccs = ref ([] : int list list)

        fun runStart s =
          let
            val idx0 = !curIdx
            val () = curIdx := idx0 + 1
            val () = Array.update (indexArr, s, idx0)
            val () = Array.update (lowlink, s, idx0)
            val () = Array.update (onStack, s, true)
            val () = Array.update (tStack, !tTop, s)
            val () = tTop := !tTop + 1
            val () = Array.update (dfsNode, 0, s)
            val () = Array.update (dfsEdge, 0, Vector.sub (adjHead, s))
            fun loop sp =
              if sp <= 0 then ()
              else
                let
                  val top = sp - 1
                  val u = Array.sub (dfsNode, top)
                  val eIdx = Array.sub (dfsEdge, top)
                  val eEnd = Vector.sub (adjHead, u + 1)
                in
                  if eIdx >= eEnd then
                    let
                      val () =
                        if Array.sub (lowlink, u) = Array.sub (indexArr, u) then
                          let
                            fun popComp acc =
                              let
                                val () = tTop := !tTop - 1
                                val w = Array.sub (tStack, !tTop)
                                val () = Array.update (onStack, w, false)
                                val acc' = w :: acc
                              in
                                if w = u then acc' else popComp acc'
                              end
                          in
                            sccs := popComp [] :: !sccs
                          end
                        else ()
                      val () =
                        if top > 0 then
                          let val parent = Array.sub (dfsNode, top - 1)
                          in
                            Array.update (lowlink, parent,
                              Int.min (Array.sub (lowlink, parent), Array.sub (lowlink, u)))
                          end
                        else ()
                    in
                      loop top
                    end
                  else
                    let
                      val () = Array.update (dfsEdge, top, eIdx + 1)
                      val v = Vector.sub (adjTo, eIdx)
                    in
                      if Array.sub (indexArr, v) = ~1 then
                        let
                          val iv = !curIdx
                        in
                          curIdx := iv + 1;
                          Array.update (indexArr, v, iv);
                          Array.update (lowlink, v, iv);
                          Array.update (onStack, v, true);
                          Array.update (tStack, !tTop, v);
                          tTop := !tTop + 1;
                          Array.update (dfsNode, sp, v);
                          Array.update (dfsEdge, sp, Vector.sub (adjHead, v));
                          loop (sp + 1)
                        end
                      else if Array.sub (onStack, v) then
                        (Array.update (lowlink, u,
                           Int.min (Array.sub (lowlink, u), Array.sub (indexArr, v)));
                         loop sp)
                      else
                        loop sp
                    end
                end
          in
            loop 1
          end

        fun scan i =
          if i >= k then ()
          else (if Array.sub (indexArr, i) = ~1 then runStart i else (); scan (i + 1))
        val () = scan 0
      in
        !sccs
      end

  (* ---- Dulmage-Mendelsohn BTF Decomposition ---- *)

  fun dmperm (a : 'a M.t) : {
    rowPerm : int vector,
    colPerm : int vector,
    rowBlocks : int vector,
    colBlocks : int vector,
    coarseRow : int vector,
    coarseCol : int vector,
    structuralRank : int
  } =
    let
      val csr = M.toCsr a
      val csc = M.toCsc csr
      val m = M.rows csr
      val n = M.cols csr
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      val cp = M.colPtr csc
      val ri = M.rowIdx csc
    in
      if m = 0 andalso n = 0 then
        {
          rowPerm = Vector.fromList [],
          colPerm = Vector.fromList [],
          rowBlocks = Vector.fromList [0],
          colBlocks = Vector.fromList [0],
          coarseRow = Vector.fromList [0, 0, 0, 0],
          coarseCol = Vector.fromList [0, 0, 0, 0],
          structuralRank = 0
        }
      else if m = 0 then
        {
          rowPerm = Vector.fromList [],
          colPerm = Vector.tabulate (n, fn i => i),
          rowBlocks = Vector.fromList [0, 0],
          colBlocks = Vector.fromList [0, n],
          coarseRow = Vector.fromList [0, 0, 0, 0],
          coarseCol = Vector.fromList [0, n, n, n],
          structuralRank = 0
        }
      else if n = 0 then
        {
          rowPerm = Vector.tabulate (m, fn i => i),
          colPerm = Vector.fromList [],
          rowBlocks = Vector.fromList [0, m],
          colBlocks = Vector.fromList [0, 0],
          coarseRow = Vector.fromList [0, 0, 0, m],
          coarseCol = Vector.fromList [0, 0, 0, 0],
          structuralRank = 0
        }
      else
        let
          val (matchR, matchC, sprank) = hopcroftKarp (m, n, rp, ci)
          val rowMark = Array.array (m, 0) (* 1 = C1, 2 = C3, 0 = C2 *)
          val colMark = Array.array (n, 0) (* 1 = C1, 2 = C3, 0 = C2 *)

          (* BFS 1 from unmatched cols -> C_1 (underdetermined top-left block) *)
          val qC = Array.array (n, 0)
          val qCTail = ref 0
          fun seedC1 j =
            if j >= n then ()
            else
              (if Vector.sub (matchC, j) = ~1 then
                 (Array.update (colMark, j, 1);
                  Array.update (qC, !qCTail, j);
                  qCTail := !qCTail + 1)
               else ();
               seedC1 (j + 1))
          val () = seedC1 0
          fun bfsC1 qHead =
            if qHead >= !qCTail then ()
            else
              let
                val c = Array.sub (qC, qHead)
                val s = Vector.sub (cp, c)
                val e = Vector.sub (cp, c + 1)
                fun step p =
                  if p >= e then ()
                  else
                    let val r = Vector.sub (ri, p)
                    in
                      if Array.sub (rowMark, r) = 0 then
                        (Array.update (rowMark, r, 1);
                         let val c2 = Vector.sub (matchR, r)
                         in
                           if c2 <> ~1 andalso Array.sub (colMark, c2) = 0 then
                             (Array.update (colMark, c2, 1);
                              Array.update (qC, !qCTail, c2);
                              qCTail := !qCTail + 1)
                           else ()
                         end)
                      else ();
                      step (p + 1)
                    end
              in
                step s;
                bfsC1 (qHead + 1)
              end
          val () = bfsC1 0

          (* BFS 2 from unmatched rows -> C_3 (overdetermined bottom-right block) *)
          val qR = Array.array (m, 0)
          val qRTail = ref 0
          fun seedC3 i =
            if i >= m then ()
            else
              (if Vector.sub (matchR, i) = ~1 then
                 (Array.update (rowMark, i, 2);
                  Array.update (qR, !qRTail, i);
                  qRTail := !qRTail + 1)
               else ();
               seedC3 (i + 1))
          val () = seedC3 0
          fun bfsC3 qHead =
            if qHead >= !qRTail then ()
            else
              let
                val r = Array.sub (qR, qHead)
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                fun step p =
                  if p >= e then ()
                  else
                    let val c = Vector.sub (ci, p)
                    in
                      if Array.sub (colMark, c) = 0 then
                        (Array.update (colMark, c, 2);
                         let val r2 = Vector.sub (matchC, c)
                         in
                           if r2 <> ~1 andalso Array.sub (rowMark, r2) = 0 then
                             (Array.update (rowMark, r2, 2);
                              Array.update (qR, !qRTail, r2);
                              qRTail := !qRTail + 1)
                           else ()
                         end)
                      else ();
                      step (p + 1)
                    end
              in
                step s;
                bfsC3 (qHead + 1)
              end
          val () = bfsC3 0

          (* Partition rows/cols into C1, C2, C3 *)
          val r1Rev = ref ([] : int list)
          val c1UnmatchedRev = ref ([] : int list)
          val c1MatchedRev = ref ([] : int list)
          val r2Rev = ref ([] : int list)
          val r3MatchedRev = ref ([] : int list)
          val c3Rev = ref ([] : int list)
          val r3UnmatchedRev = ref ([] : int list)

          fun collectR i =
            if i >= m then ()
            else
              (case Array.sub (rowMark, i) of
                 1 => r1Rev := i :: !r1Rev
               | 0 => r2Rev := i :: !r2Rev
               | _ =>
                   if Vector.sub (matchR, i) <> ~1 then r3MatchedRev := i :: !r3MatchedRev
                   else r3UnmatchedRev := i :: !r3UnmatchedRev;
               collectR (i + 1))
          val () = collectR 0

          fun collectC j =
            if j >= n then ()
            else
              (case Array.sub (colMark, j) of
                 1 =>
                   if Vector.sub (matchC, j) = ~1 then c1UnmatchedRev := j :: !c1UnmatchedRev
                   else c1MatchedRev := j :: !c1MatchedRev
               | 0 => ()
               | _ => c3Rev := j :: !c3Rev;
               collectC (j + 1))
          val () = collectC 0

          val r1List = List.rev (!r1Rev)
          val c1List = List.rev (!c1UnmatchedRev) @ List.rev (!c1MatchedRev)
          val r2Arr = Array.fromList (List.rev (!r2Rev))
          val k2 = Array.length r2Arr
          val r3List = List.rev (!r3MatchedRev) @ List.rev (!r3UnmatchedRev)
          val c3List = List.rev (!c3Rev)

          val r1Len = List.length r1List
          val c1Len = List.length c1List
          val r3Len = List.length r3List
          val c3Len = List.length c3List

          (* Fine BTF via Tarjan SCC on C_2 *)
          val sccList =
            if k2 = 0 then []
            else
              let
                val colToNode = Array.array (n, ~1)
                fun mapC2 idx =
                  if idx >= k2 then ()
                  else
                    let
                      val r = Array.sub (r2Arr, idx)
                      val c = Vector.sub (matchR, r)
                    in
                      Array.update (colToNode, c, idx);
                      mapC2 (idx + 1)
                    end
                val () = mapC2 0
                val gHead = Array.array (k2 + 1, 0)
                fun cntEdges (idx, acc) =
                  if idx >= k2 then Array.update (gHead, k2, acc)
                  else
                    let
                      val () = Array.update (gHead, idx, acc)
                      val r = Array.sub (r2Arr, idx)
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      fun step (p, c) =
                        if p >= e then c
                        else
                          let val dst = Array.sub (colToNode, Vector.sub (ci, p))
                          in
                            if dst <> ~1 andalso dst <> idx then step (p + 1, c + 1)
                            else step (p + 1, c)
                          end
                    in
                      cntEdges (idx + 1, step (s, acc))
                    end
                val () = cntEdges (0, 0)
                val gTo = Array.array (Array.sub (gHead, k2), 0)
                fun fillEdges idx =
                  if idx >= k2 then ()
                  else
                    let
                      val r = Array.sub (r2Arr, idx)
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      fun step (p, dstPos) =
                        if p >= e then ()
                        else
                          let val dst = Array.sub (colToNode, Vector.sub (ci, p))
                          in
                            if dst <> ~1 andalso dst <> idx then
                              (Array.update (gTo, dstPos, dst); step (p + 1, dstPos + 1))
                            else step (p + 1, dstPos)
                          end
                    in
                      step (s, Array.sub (gHead, idx));
                      fillEdges (idx + 1)
                    end
                val () = fillEdges 0
              in
                tarjanScc (k2, Array.vector gHead, Array.vector gTo)
              end

          (* Assemble rowPerm, colPerm, rowBlocks, colBlocks *)
          val rpList = ref r1List
          val cpList = ref c1List
          val rbRev = ref [0]
          val cbRev = ref [0]
          val () =
            if r1Len > 0 orelse c1Len > 0 then
              (rbRev := r1Len :: !rbRev;
               cbRev := c1Len :: !cbRev)
            else ()
          val r2RowsRev = ref ([] : int list)
          val c2ColsRev = ref ([] : int list)
          fun addSccs ([], rAcc, cAcc) = ()
            | addSccs (comp :: rest, rAcc, cAcc) =
                let
                  val sz = List.length comp
                  fun addNodes [] = ()
                    | addNodes (u :: us) =
                        let
                          val r = Array.sub (r2Arr, u)
                          val c = Vector.sub (matchR, r)
                        in
                          r2RowsRev := r :: !r2RowsRev;
                          c2ColsRev := c :: !c2ColsRev;
                          addNodes us
                        end
                  val () = addNodes comp
                  val rAcc' = rAcc + sz
                  val cAcc' = cAcc + sz
                in
                  rbRev := rAcc' :: !rbRev;
                  cbRev := cAcc' :: !cbRev;
                  addSccs (rest, rAcc', cAcc')
                end
          val () = addSccs (sccList, r1Len, c1Len)
          val r2List = List.rev (!r2RowsRev)
          val c2List = List.rev (!c2ColsRev)
          val () =
            if r3Len > 0 orelse c3Len > 0 then
              (rbRev := (r1Len + k2 + r3Len) :: !rbRev;
               cbRev := (c1Len + k2 + c3Len) :: !cbRev)
            else ()
          val rowPerm = Vector.fromList (!rpList @ r2List @ r3List)
          val colPerm = Vector.fromList (!cpList @ c2List @ c3List)
        in
          {
            rowPerm = rowPerm,
            colPerm = colPerm,
            rowBlocks = Vector.fromList (List.rev (!rbRev)),
            colBlocks = Vector.fromList (List.rev (!cbRev)),
            coarseRow = Vector.fromList [0, r1Len, r1Len + k2, m],
            coarseCol = Vector.fromList [0, c1Len, c1Len + k2, n],
            structuralRank = sprank
          }
        end
    end

  (* ---- Multilevel Nested Dissection (HEM + Koenig Vertex Separator + FM) ---- *)

  fun inducedSubgraph (verts : int vector, xadj : int vector, adjncy : int vector)
      : int * int vector * int vector =
    let
      val k = Vector.length verts
      val gMap = Array.array (Vector.length xadj - 1, ~1)
      fun mark i =
        if i >= k then ()
        else (Array.update (gMap, Vector.sub (verts, i), i); mark (i + 1))
      val () = mark 0
      val subX = Array.array (k + 1, 0)
      fun pass1 (i, acc) =
        if i >= k then Array.update (subX, k, acc)
        else
          let
            val () = Array.update (subX, i, acc)
            val u = Vector.sub (verts, i)
            val s = Vector.sub (xadj, u)
            val e = Vector.sub (xadj, u + 1)
            fun cnt (p, c) =
              if p >= e then c
              else
                let val lv = Array.sub (gMap, Vector.sub (adjncy, p))
                in cnt (p + 1, if lv <> ~1 andalso lv <> i then c + 1 else c) end
          in
            pass1 (i + 1, cnt (s, acc))
          end
      val () = pass1 (0, 0)
      val subAdj = Array.array (Array.sub (subX, k), 0)
      fun pass2 i =
        if i >= k then ()
        else
          let
            val u = Vector.sub (verts, i)
            val s = Vector.sub (xadj, u)
            val e = Vector.sub (xadj, u + 1)
            fun fill (p, dst) =
              if p >= e then ()
              else
                let val lv = Array.sub (gMap, Vector.sub (adjncy, p))
                in
                  if lv <> ~1 andalso lv <> i then
                    (Array.update (subAdj, dst, lv); fill (p + 1, dst + 1))
                  else fill (p + 1, dst)
                end
          in
            fill (s, Array.sub (subX, i));
            pass2 (i + 1)
          end
      val () = pass2 0
    in
      (k, Array.vector subX, Array.vector subAdj)
    end

  type wgraph = {
    nv : int,
    vw : int vector,
    xadj : int vector,
    adjncy : int vector,
    ew : int vector
  }

  (* Heavy-Edge Matching coarsening *)
  fun coarsenHem (g : wgraph, seed0 : Word64.word) : wgraph * int vector =
    let
      val n = #nv g
      val vw = #vw g
      val xadj = #xadj g
      val adjncy = #adjncy g
      val ew = #ew g
      val order = Array.tabulate (n, fn i => i)
      (* Deterministic Fisher-Yates shuffle via Random *)
      fun shuffle (i, rng) =
        if i <= 0 then ()
        else
          let
            val (j, rng') = Random.int (0, i) rng
            val tmp = Array.sub (order, i)
          in
            Array.update (order, i, Array.sub (order, j));
            Array.update (order, j, tmp);
            shuffle (i - 1, rng')
          end
      val () = shuffle (n - 1, Random.fromSeed seed0)

      val cmap = Array.array (n, ~1)
      val partner = Array.array (n, ~1)
      val cCount = ref 0
      fun matchStep k =
        if k >= n then ()
        else
          let
            val u = Array.sub (order, k)
          in
            if Array.sub (cmap, u) <> ~1 then matchStep (k + 1)
            else
              let
                val s = Vector.sub (xadj, u)
                val e = Vector.sub (xadj, u + 1)
                fun bestNbr (p, bestV, bestW) =
                  if p >= e then bestV
                  else
                    let
                      val v = Vector.sub (adjncy, p)
                      val w = Vector.sub (ew, p)
                    in
                      if Array.sub (cmap, v) = ~1 andalso v <> u andalso w > bestW then
                        bestNbr (p + 1, v, w)
                      else
                        bestNbr (p + 1, bestV, bestW)
                    end
                val bv = bestNbr (s, ~1, ~1)
                val cid = !cCount
              in
                cCount := cid + 1;
                Array.update (cmap, u, cid);
                if bv <> ~1 then
                  (Array.update (cmap, bv, cid);
                   Array.update (partner, u, bv);
                   Array.update (partner, bv, u))
                else
                  Array.update (partner, u, ~1);
                matchStep (k + 1)
              end
          end
      val () = matchStep 0
      val cn = !cCount
      val cRep1 = Array.array (cn, ~1)
      val cRep2 = Array.array (cn, ~1)
      val cVw = Array.array (cn, 0)
      fun fillReps u =
        if u >= n then ()
        else
          let val c = Array.sub (cmap, u)
          in
            if Array.sub (cRep1, c) = ~1 then Array.update (cRep1, c, u)
            else Array.update (cRep2, c, u);
            Array.update (cVw, c, Array.sub (cVw, c) + Vector.sub (vw, u));
            fillReps (u + 1)
          end
      val () = fillReps 0

      val cxadj = Array.array (cn + 1, 0)
      val cMark = Array.array (cn, ~1)
      val cSlot = Array.array (cn, 0)
      val tmpIdx = Array.array (cn, 0)
      val tmpW = Array.array (cn, 0)

      fun countC (c, acc) =
        if c >= cn then Array.update (cxadj, cn, acc)
        else
          let
            val () = Array.update (cxadj, c, acc)
            val u1 = Array.sub (cRep1, c)
            val u2 = Array.sub (cRep2, c)
            fun scanU (u, cnt) =
              if u = ~1 then cnt
              else
                let
                  val s = Vector.sub (xadj, u)
                  val e = Vector.sub (xadj, u + 1)
                  fun step (p, cur) =
                    if p >= e then cur
                    else
                      let val vc = Array.sub (cmap, Vector.sub (adjncy, p))
                      in
                        if vc <> c andalso Array.sub (cMark, vc) <> c then
                          (Array.update (cMark, vc, c); step (p + 1, cur + 1))
                        else step (p + 1, cur)
                      end
                in
                  scanU (~1, step (s, cnt))
                end
            val cnt1 = scanU (u1, 0)
            val cnt2 = if u2 <> ~1 then scanU (u2, cnt1) else cnt1
          in
            countC (c + 1, acc + cnt2)
          end
      val () = countC (0, 0)

      val m2 = Array.sub (cxadj, cn)
      val cadj = Array.array (m2, 0)
      val cew = Array.array (m2, 0)
      val () = Array.modify (fn _ => ~1) cMark

      fun fillC c =
        if c >= cn then ()
        else
          let
            val u1 = Array.sub (cRep1, c)
            val u2 = Array.sub (cRep2, c)
            fun scanU (u, cnt) =
              if u = ~1 then cnt
              else
                let
                  val s = Vector.sub (xadj, u)
                  val e = Vector.sub (xadj, u + 1)
                  fun step (p, cur) =
                    if p >= e then cur
                    else
                      let
                        val vc = Array.sub (cmap, Vector.sub (adjncy, p))
                        val w = Vector.sub (ew, p)
                      in
                        if vc = c then step (p + 1, cur)
                        else if Array.sub (cMark, vc) <> c then
                          (Array.update (cMark, vc, c);
                           Array.update (cSlot, vc, cur);
                           Array.update (tmpIdx, cur, vc);
                           Array.update (tmpW, cur, w);
                           step (p + 1, cur + 1))
                        else
                          let val sl = Array.sub (cSlot, vc)
                          in Array.update (tmpW, sl, Array.sub (tmpW, sl) + w);
                             step (p + 1, cur)
                          end
                      end
                in
                  scanU (~1, step (s, cnt))
                end
            val cnt1 = scanU (u1, 0)
            val cnt = if u2 <> ~1 then scanU (u2, cnt1) else cnt1
            val base = Array.sub (cxadj, c)
            fun copyOut k =
              if k >= cnt then ()
              else
                (Array.update (cadj, base + k, Array.sub (tmpIdx, k));
                 Array.update (cew, base + k, Array.sub (tmpW, k));
                 copyOut (k + 1))
          in
            copyOut 0;
            fillC (c + 1)
          end
      val () = fillC 0
    in
      ({nv = cn, vw = Array.vector cVw, xadj = Array.vector cxadj,
        adjncy = Array.vector cadj, ew = Array.vector cew},
       Array.vector cmap)
    end

  (* Convert edge bisection (inA[u]) to minimum vertex separator via Koenig cover on boundary (EA, EB) *)
  fun konigSeparator (g : wgraph, inA : bool array) : int array * int * int * int =
    let
      val n = #nv g
      val vw = #vw g
      val xadj = #xadj g
      val adjncy = #adjncy g
      (* Side encoding: 0 = A, 1 = B, 2 = S *)
      val side = Array.tabulate (n, fn u => if Array.sub (inA, u) then 0 else 1)
      val eaListRev = ref ([] : int list)
      val ebListRev = ref ([] : int list)
      val eaLen = ref 0
      val ebLen = ref 0
      val eaMap = Array.array (n, ~1)
      val ebMap = Array.array (n, ~1)
      fun findBoundary u =
        if u >= n then ()
        else
          let
            val s = Vector.sub (xadj, u)
            val e = Vector.sub (xadj, u + 1)
            val su = Array.sub (side, u)
            fun hasOther p =
              if p >= e then false
              else Array.sub (side, Vector.sub (adjncy, p)) <> su orelse hasOther (p + 1)
          in
            if hasOther s then
              if su = 0 then
                (Array.update (eaMap, u, !eaLen);
                 eaLen := !eaLen + 1;
                 eaListRev := u :: !eaListRev)
              else
                (Array.update (ebMap, u, !ebLen);
                 ebLen := !ebLen + 1;
                 ebListRev := u :: !ebListRev)
            else ();
            findBoundary (u + 1)
          end
      val () = findBoundary 0
      val eaVec = Vector.fromList (List.rev (!eaListRev))
      val ebVec = Vector.fromList (List.rev (!ebListRev))
      val na = Vector.length eaVec
      val nb = Vector.length ebVec
      val () =
        if na > 0 andalso nb > 0 then
          let
            (* Build bipartite graph (EA, EB) and run Hopcroft-Karp *)
            val bpRp = Array.array (na + 1, 0)
            fun cntBp (i, acc) =
              if i >= na then Array.update (bpRp, na, acc)
              else
                let
                  val () = Array.update (bpRp, i, acc)
                  val u = Vector.sub (eaVec, i)
                  val s = Vector.sub (xadj, u)
                  val e = Vector.sub (xadj, u + 1)
                  fun step (p, c) =
                    if p >= e then c
                    else step (p + 1, if Array.sub (ebMap, Vector.sub (adjncy, p)) <> ~1 then c + 1 else c)
                in
                  cntBp (i + 1, step (s, acc))
                end
            val () = cntBp (0, 0)
            val bpCi = Array.array (Array.sub (bpRp, na), 0)
            fun fillBp i =
              if i >= na then ()
              else
                let
                  val u = Vector.sub (eaVec, i)
                  val s = Vector.sub (xadj, u)
                  val e = Vector.sub (xadj, u + 1)
                  fun step (p, dst) =
                    if p >= e then ()
                    else
                      let val bIdx = Array.sub (ebMap, Vector.sub (adjncy, p))
                      in
                        if bIdx <> ~1 then (Array.update (bpCi, dst, bIdx); step (p + 1, dst + 1))
                        else step (p + 1, dst)
                      end
                in
                  step (s, Array.sub (bpRp, i));
                  fillBp (i + 1)
                end
            val () = fillBp 0
            val bpRpV = Array.vector bpRp
            val bpCiV = Array.vector bpCi
            val (matchA, matchB, _) = hopcroftKarp (na, nb, bpRpV, bpCiV)
            (* Alternating-path BFS from unmatched vertices in EA *)
            val visA = Array.array (na, false)
            val visB = Array.array (nb, false)
            val qA = Array.array (na, 0)
            val qTail = ref 0
            fun seed i =
              if i >= na then ()
              else
                (if Vector.sub (matchA, i) = ~1 then
                   (Array.update (visA, i, true);
                    Array.update (qA, !qTail, i);
                    qTail := !qTail + 1)
                 else ();
                 seed (i + 1))
            val () = seed 0
            fun altBfs qHead =
              if qHead >= !qTail then ()
              else
                let
                  val i = Array.sub (qA, qHead)
                  val s = Vector.sub (bpRpV, i)
                  val e = Vector.sub (bpRpV, i + 1)
                  fun step p =
                    if p >= e then ()
                    else
                      let val j = Vector.sub (bpCiV, p)
                      in
                        if not (Array.sub (visB, j)) then
                          (Array.update (visB, j, true);
                           let val i2 = Vector.sub (matchB, j)
                           in
                             if i2 <> ~1 andalso not (Array.sub (visA, i2)) then
                               (Array.update (visA, i2, true);
                                Array.update (qA, !qTail, i2);
                                qTail := !qTail + 1)
                             else ()
                           end)
                        else ();
                        step (p + 1)
                      end
                in
                  step s;
                  altBfs (qHead + 1)
                end
            val () = altBfs 0
            (* Minimum vertex cover S = (EA \ visA) U visB *)
            fun markSA i =
              if i >= na then ()
              else
                (if not (Array.sub (visA, i)) then
                   Array.update (side, Vector.sub (eaVec, i), 2)
                 else ();
                 markSA (i + 1))
            fun markSB j =
              if j >= nb then ()
              else
                (if Array.sub (visB, j) then
                   Array.update (side, Vector.sub (ebVec, j), 2)
                 else ();
                 markSB (j + 1))
            val () = (markSA 0; markSB 0)
          in () end
        else ()

      val wA = ref 0
      val wB = ref 0
      val wS = ref 0
      fun tally u =
        if u >= n then ()
        else
          let val w = Vector.sub (vw, u)
          in
            case Array.sub (side, u) of
              0 => wA := !wA + w
            | 1 => wB := !wB + w
            | _ => wS := !wS + w;
            tally (u + 1)
          end
      val () = tally 0
    in
      (side, !wA, !wB, !wS)
    end

  (* Fiduccia-Mattheyses vertex-separator refinement *)
  fun refineFm (g : wgraph, side : int array, wARef : int ref, wBRef : int ref, wSRef : int ref) : unit =
    let
      val n = #nv g
      val vw = #vw g
      val xadj = #xadj g
      val adjncy = #adjncy g
      val totalW = !wARef + !wBRef + !wSRef
      val maxSideW = (totalW * 60) div 100 + 1

      (* First prune redundant separator vertices with no neighbors in A or no neighbors in B *)
      fun pruneRedundant () =
        let
          val changed = ref false
          fun loop u =
            if u >= n then ()
            else
              (if Array.sub (side, u) = 2 then
                 let
                   val s = Vector.sub (xadj, u)
                   val e = Vector.sub (xadj, u + 1)
                   fun scan (p, hasA, hasB) =
                     if p >= e then (hasA, hasB)
                     else
                       case Array.sub (side, Vector.sub (adjncy, p)) of
                         0 => scan (p + 1, true, hasB)
                       | 1 => scan (p + 1, hasA, true)
                       | _ => scan (p + 1, hasA, hasB)
                   val (hasA, hasB) = scan (s, false, false)
                   val wu = Vector.sub (vw, u)
                 in
                   if not hasA andalso !wBRef + wu <= maxSideW then
                     (Array.update (side, u, 1); wSRef := !wSRef - wu; wBRef := !wBRef + wu; changed := true)
                   else if not hasB andalso !wARef + wu <= maxSideW then
                     (Array.update (side, u, 0); wSRef := !wSRef - wu; wARef := !wARef + wu; changed := true)
                   else ()
                 end
               else ();
               loop (u + 1))
        in
          loop 0;
          if !changed then pruneRedundant () else ()
        end

      val locked = Array.array (n, false)
      val adjA = Array.array (n, 0)
      val adjB = Array.array (n, 0)

      fun initAdjCounts () =
        let
          fun loop u =
            if u >= n then ()
            else
              let
                val s = Vector.sub (xadj, u)
                val e = Vector.sub (xadj, u + 1)
                fun sum (p, sa, sb) =
                  if p >= e then (sa, sb)
                  else
                    let
                      val v = Vector.sub (adjncy, p)
                      val wv = Vector.sub (vw, v)
                    in
                      case Array.sub (side, v) of
                        0 => sum (p + 1, sa + wv, sb)
                      | 1 => sum (p + 1, sa, sb + wv)
                      | _ => sum (p + 1, sa, sb)
                    end
                val (sa, sb) = sum (s, 0, 0)
              in
                Array.update (adjA, u, sa);
                Array.update (adjB, u, sb);
                loop (u + 1)
              end
        in
          loop 0
        end

      (* Expandable max-heap for candidate FM moves: (gain, u, toSide) *)
      val initHeapCap = 2 * n + 16
      val hGainRef = ref (Array.array (initHeapCap, 0))
      val hURef = ref (Array.array (initHeapCap, 0))
      val hToRef = ref (Array.array (initHeapCap, 0))
      val hSize = ref 0

      fun hSwap (i, j) =
        let
          val hGain = !hGainRef
          val hU = !hURef
          val hTo = !hToRef
          val g = Array.sub (hGain, i)
          val u = Array.sub (hU, i)
          val t = Array.sub (hTo, i)
        in
          Array.update (hGain, i, Array.sub (hGain, j));
          Array.update (hU, i, Array.sub (hU, j));
          Array.update (hTo, i, Array.sub (hTo, j));
          Array.update (hGain, j, g);
          Array.update (hU, j, u);
          Array.update (hTo, j, t)
        end

      fun ensureHeapCap need =
        let
          val oldG = !hGainRef
          val cap = Array.length oldG
        in
          if need <= cap then ()
          else
            let
              val newCap = Int.max (need, 2 * cap)
              val sz = !hSize
              val oldU = !hURef
              val oldT = !hToRef
              val nG = Array.array (newCap, 0)
              val nU = Array.array (newCap, 0)
              val nT = Array.array (newCap, 0)
              fun cp k =
                if k >= sz then ()
                else
                  (Array.update (nG, k, Array.sub (oldG, k));
                   Array.update (nU, k, Array.sub (oldU, k));
                   Array.update (nT, k, Array.sub (oldT, k));
                   cp (k + 1))
            in
              cp 0;
              hGainRef := nG;
              hURef := nU;
              hToRef := nT
            end
        end

      fun hPush (gain, u, toSide) =
        let
          val sz = !hSize
          val () = ensureHeapCap (sz + 1)
          val hGain = !hGainRef
          val hU = !hURef
          val hTo = !hToRef
          fun siftUp i =
            if i = 0 then ()
            else
              let val p = (i - 1) div 2
              in
                if Array.sub (hGain, i) > Array.sub (hGain, p) then
                  (hSwap (i, p); siftUp p)
                else ()
              end
        in
          Array.update (hGain, sz, gain);
          Array.update (hU, sz, u);
          Array.update (hTo, sz, toSide);
          hSize := sz + 1;
          siftUp sz
        end

      fun hPop () =
        let
          val hGain = !hGainRef
          val hU = !hURef
          val hTo = !hToRef
          val sz = !hSize - 1
          val res = (Array.sub (hGain, 0), Array.sub (hU, 0), Array.sub (hTo, 0))
          fun siftDown i =
            let
              val l = 2 * i + 1
              val r = l + 1
            in
              if l >= sz then ()
              else
                let
                  val best =
                    if r < sz andalso Array.sub (hGain, r) > Array.sub (hGain, l) then r else l
                in
                  if Array.sub (hGain, best) > Array.sub (hGain, i) then
                    (hSwap (i, best); siftDown best)
                  else ()
                end
            end
        in
          hSize := sz;
          if sz > 0 then (hSwap (0, sz); siftDown 0) else ();
          res
        end

      fun pushMovesFor u =
        if Array.sub (side, u) = 2 andalso not (Array.sub (locked, u)) then
          let val wu = Vector.sub (vw, u)
          in
            hPush (wu - Array.sub (adjB, u), u, 0);
            hPush (wu - Array.sub (adjA, u), u, 1)
          end
        else ()

      val logV = Array.array (n * 2 + 16, 0)
      val logOldSide = Array.array (n * 2 + 16, 0)
      val logLen = ref 0

      fun setSideTracked (v, newS) =
        let
          val oldS = Array.sub (side, v)
        in
          if oldS = newS then ()
          else
            let
              val wv = Vector.sub (vw, v)
              val lIdx = !logLen
            in
              if lIdx < Array.length logV then
                (Array.update (logV, lIdx, v);
                 Array.update (logOldSide, lIdx, oldS);
                 logLen := lIdx + 1)
              else ();
              Array.update (side, v, newS);
              (case oldS of
                 0 => wARef := !wARef - wv
               | 1 => wBRef := !wBRef - wv
               | _ => wSRef := !wSRef - wv);
              (case newS of
                 0 => wARef := !wARef + wv
               | 1 => wBRef := !wBRef + wv
               | _ => wSRef := !wSRef + wv);
              (* Update neighbor adjA/adjB counts *)
              let
                val s = Vector.sub (xadj, v)
                val e = Vector.sub (xadj, v + 1)
                fun updNbr p =
                  if p >= e then ()
                  else
                    let val w = Vector.sub (adjncy, p)
                    in
                      (case oldS of
                         0 => Array.update (adjA, w, Array.sub (adjA, w) - wv)
                       | 1 => Array.update (adjB, w, Array.sub (adjB, w) - wv)
                       | _ => ());
                      (case newS of
                         0 => Array.update (adjA, w, Array.sub (adjA, w) + wv)
                       | 1 => Array.update (adjB, w, Array.sub (adjB, w) + wv)
                       | _ => ());
                      updNbr (p + 1)
                    end
              in
                updNbr s
              end
            end
        end

      fun runPass () : bool =
        let
          val () = Array.modify (fn _ => false) locked
          val () = initAdjCounts ()
          val () = hSize := 0
          val () = logLen := 0
          fun seedMoves u = if u >= n then () else (pushMovesFor u; seedMoves (u + 1))
          val () = seedMoves 0
          val initWS = !wSRef
          val initImbal = Int.abs (!wARef - !wBRef)
          val bestWS = ref initWS
          val bestImbal = ref initImbal
          val bestLogLen = ref 0
          val movesMade = ref 0
          val maxMoves = Int.min (n, 2 * (!wSRef + 1))

          fun step () =
            if !hSize = 0 orelse !movesMade >= maxMoves then ()
            else
              let
                val (gVal, u, toSide) = hPop ()
              in
                if Array.sub (locked, u) orelse Array.sub (side, u) <> 2 then step ()
                else
                  let
                    val wu = Vector.sub (vw, u)
                    val curGain = wu - (if toSide = 0 then Array.sub (adjB, u) else Array.sub (adjA, u))
                  in
                    if gVal <> curGain then
                      (hPush (curGain, u, toSide); step ())
                    else
                      let
                        val oppSide = if toSide = 0 then 1 else 0
                        val targetW = if toSide = 0 then !wARef else !wBRef
                        val oppLoss = if toSide = 0 then Array.sub (adjB, u) else Array.sub (adjA, u)
                        val oppW = if toSide = 0 then !wBRef else !wARef
                        val okTarget = targetW + wu <= maxSideW
                        val okOpp = oppW - oppLoss > 0
                      in
                        if not okTarget orelse not okOpp then step ()
                        else if curGain < 0 andalso !movesMade > 8 then ()
                        else
                          let
                            val () = Array.update (locked, u, true)
                            val () = setSideTracked (u, toSide)
                            val s = Vector.sub (xadj, u)
                            val e = Vector.sub (xadj, u + 1)
                            fun pushOpp p =
                              if p >= e then ()
                              else
                                let val v = Vector.sub (adjncy, p)
                                in
                                  if Array.sub (side, v) = oppSide then
                                    (setSideTracked (v, 2);
                                     Array.update (locked, v, true))
                                  else ();
                                  pushOpp (p + 1)
                                end
                            val () = pushOpp s
                            fun refreshNbrs p =
                              if p >= e then ()
                              else (pushMovesFor (Vector.sub (adjncy, p)); refreshNbrs (p + 1))
                            val () = refreshNbrs s
                            val () = movesMade := !movesMade + 1
                            val imb = Int.abs (!wARef - !wBRef)
                          in
                            if !wSRef < !bestWS orelse (!wSRef = !bestWS andalso imb < !bestImbal) then
                              (bestWS := !wSRef; bestImbal := imb; bestLogLen := !logLen)
                            else ();
                            step ()
                          end
                      end
                  end
              end
          val () = step ()

          (* Roll back suffix after bestLogLen *)
          fun rollback idx =
            if idx < !bestLogLen then ()
            else
              let
                val v = Array.sub (logV, idx)
                val oldS = Array.sub (logOldSide, idx)
                val curS = Array.sub (side, v)
                val wv = Vector.sub (vw, v)
              in
                Array.update (side, v, oldS);
                (case curS of 0 => wARef := !wARef - wv | 1 => wBRef := !wBRef - wv | _ => wSRef := !wSRef - wv);
                (case oldS of 0 => wARef := !wARef + wv | 1 => wBRef := !wBRef + wv | _ => wSRef := !wSRef + wv);
                rollback (idx - 1)
              end
          val () = rollback (!logLen - 1)
        in
          !bestWS < initWS orelse (!bestWS = initWS andalso !bestImbal < initImbal)
        end

      fun loopPasses p =
        if p >= 4 then ()
        else if runPass () then loopPasses (p + 1)
        else ()
    in
      pruneRedundant ();
      loopPasses 0;
      pruneRedundant ()
    end

  fun bisectCoarsest (g : wgraph) : int array * int * int * int =
    let
      val n = #nv g
      val vw = #vw g
      val xadj = #xadj g
      val adjncy = #adjncy g
      val totalW = Vector.foldl op+ 0 vw
      val targetW = totalW div 2
      val deg = Vector.tabulate (n, fn i => Vector.sub (xadj, i + 1) - Vector.sub (xadj, i))

      (* Pick deterministic seed candidates: node 0, min-deg node, two BFS extremes *)
      fun minDegNode () =
        let
          fun loop (i, bu, bd) =
            if i >= n then bu
            else
              let val d = Vector.sub (deg, i)
              in if d < bd then loop (i + 1, i, d) else loop (i + 1, bu, bd) end
        in
          loop (1, 0, Vector.sub (deg, 0))
        end

      fun bfsFarthest start =
        let
          val vis = Array.array (n, false)
          val q = Array.array (n, 0)
          val () = Array.update (vis, start, true)
          val () = Array.update (q, 0, start)
          fun loop (h, t) =
            if h >= t then Array.sub (q, t - 1)
            else
              let
                val u = Array.sub (q, h)
                val s = Vector.sub (xadj, u)
                val e = Vector.sub (xadj, u + 1)
                fun step (p, nt) =
                  if p >= e then nt
                  else
                    let val v = Vector.sub (adjncy, p)
                    in
                      if not (Array.sub (vis, v)) then
                        (Array.update (vis, v, true); Array.update (q, nt, v); step (p + 1, nt + 1))
                      else step (p + 1, nt)
                    end
              in
                loop (h + 1, step (s, t))
              end
        in
          loop (0, 1)
        end

      val s0 = minDegNode ()
      val s1 = bfsFarthest s0
      val s2 = bfsFarthest s1
      val seeds = [s0, s1, s2, 0]

      fun growFrom seed =
        let
          val inA = Array.array (n, false)
          val vis = Array.array (n, false)
          val q = Array.array (n, 0)
          val () = Array.update (vis, seed, true)
          val () = Array.update (q, 0, seed)
          fun loop (h, t, wA) =
            if h >= t orelse wA >= targetW then ()
            else
              let
                val u = Array.sub (q, h)
                val wu = Vector.sub (vw, u)
              in
                if wA > 0 andalso wA + wu > (totalW * 60) div 100 then
                  loop (h + 1, t, wA)
                else
                  let
                    val () = Array.update (inA, u, true)
                    val wA' = wA + wu
                    val s = Vector.sub (xadj, u)
                    val e = Vector.sub (xadj, u + 1)
                    fun step (p, nt) =
                      if p >= e then nt
                      else
                        let val v = Vector.sub (adjncy, p)
                        in
                          if not (Array.sub (vis, v)) then
                            (Array.update (vis, v, true);
                             Array.update (q, nt, v);
                             step (p + 1, nt + 1))
                          else step (p + 1, nt)
                        end
                  in
                    loop (h + 1, step (s, t), wA')
                  end
              end
          val () = loop (0, 1, 0)
          val (side, wA, wB, wS) = konigSeparator (g, inA)
        in
          (side, wA, wB, wS)
        end

      fun pickBest ([], best) = best
        | pickBest (sd :: rest, best as (_, bA, bB, bS)) =
            let
              val cand as (_, cA, cB, cS) = growFrom sd
              val cOk = cA > 0 andalso cB > 0
              val bOk = bA > 0 andalso bB > 0
              val better =
                if cOk andalso not bOk then true
                else if not cOk andalso bOk then false
                else cS < bS orelse (cS = bS andalso Int.abs (cA - cB) < Int.abs (bA - bB))
            in
              pickBest (rest, if better then cand else best)
            end
    in
      pickBest (tl seeds, growFrom (hd seeds))
    end

  fun ndComponent (depth : int, n : int, xadj : int vector, adjncy : int vector) : int vector =
    if n <= 64 orelse depth >= 30 then amdGraph (n, xadj, adjncy)
    else
      let
        val g0 : wgraph = {
          nv = n,
          vw = Vector.tabulate (n, fn _ => 1),
          xadj = xadj,
          adjncy = adjncy,
          ew = Vector.tabulate (Vector.length adjncy, fn _ => 1)
        }
        fun buildLevels (curG : wgraph, level, acc) =
          if #nv curG <= 64 orelse level >= 20 then (curG, acc)
          else
            let
              val seed = Random.hash (Word64.fromInt (level + 1))
              val (nextG, cmap) = coarsenHem (curG, seed)
            in
              if #nv nextG >= (#nv curG * 90) div 100 then (curG, acc)
              else buildLevels (nextG, level + 1, (curG, cmap) :: acc)
            end
        val (coarsest, levels) = buildLevels (g0, 0, [])
        val (side0, wA0, wB0, wS0) = bisectCoarsest coarsest
        val wARef = ref wA0
        val wBRef = ref wB0
        val wSRef = ref wS0
        val () = refineFm (coarsest, side0, wARef, wBRef, wSRef)

        fun uncoarsen (cSide, []) = cSide
          | uncoarsen (cSide, (fineG, cmap) :: rest) =
              let
                val fnv = #nv fineG
                val fvw = #vw fineG
                val fSide = Array.tabulate (fnv, fn u => Array.sub (cSide, Vector.sub (cmap, u)))
                val fa = ref 0
                val fb = ref 0
                val fs = ref 0
                fun tally u =
                  if u >= fnv then ()
                  else
                    let val w = Vector.sub (fvw, u)
                    in
                      (case Array.sub (fSide, u) of 0 => fa := !fa + w | 1 => fb := !fb + w | _ => fs := !fs + w);
                      tally (u + 1)
                    end
                val () = tally 0
                val () = refineFm (fineG, fSide, fa, fb, fs)
              in
                uncoarsen (fSide, rest)
              end

        val finalSide = uncoarsen (side0, levels)
        val aRev = ref ([] : int list)
        val bRev = ref ([] : int list)
        val sRev = ref ([] : int list)
        fun splitVerts u =
          if u >= n then ()
          else
            (case Array.sub (finalSide, u) of
               0 => aRev := u :: !aRev
             | 1 => bRev := u :: !bRev
             | _ => sRev := u :: !sRev;
             splitVerts (u + 1))
        val () = splitVerts 0
        val aVerts = Vector.fromList (List.rev (!aRev))
        val bVerts = Vector.fromList (List.rev (!bRev))
        val sVerts = Vector.fromList (List.rev (!sRev))
      in
        if Vector.length aVerts = 0 orelse Vector.length bVerts = 0 then
          amdGraph (n, xadj, adjncy)
        else
          let
            val (na, xa, aa) = inducedSubgraph (aVerts, xadj, adjncy)
            val ordA = ndGraph (depth + 1, na, xa, aa)
            val globA = Vector.map (fn i => Vector.sub (aVerts, i)) ordA
            val (nb, xb, ab) = inducedSubgraph (bVerts, xadj, adjncy)
            val ordB = ndGraph (depth + 1, nb, xb, ab)
            val globB = Vector.map (fn i => Vector.sub (bVerts, i)) ordB
            val (ns, xs, sa) = inducedSubgraph (sVerts, xadj, adjncy)
            val ordS = amdGraph (ns, xs, sa)
            val globS = Vector.map (fn i => Vector.sub (sVerts, i)) ordS
          in
            Vector.concat [globA, globB, globS]
          end
      end

  and ndGraph (depth : int, n : int, xadj : int vector, adjncy : int vector) : int vector =
    if n <= 64 orelse depth >= 30 then amdGraph (n, xadj, adjncy)
    else
      let
        val vis = Array.array (n, false)
        val q = Array.array (n, 0)
        val compsRev = ref ([] : int vector list)
        fun bfsComp seed =
          let
            val () = Array.update (vis, seed, true)
            val () = Array.update (q, 0, seed)
            fun loop (h, t) =
              if h >= t then t
              else
                let
                  val u = Array.sub (q, h)
                  val s = Vector.sub (xadj, u)
                  val e = Vector.sub (xadj, u + 1)
                  fun step (p, nt) =
                    if p >= e then nt
                    else
                      let val v = Vector.sub (adjncy, p)
                      in
                        if not (Array.sub (vis, v)) then
                          (Array.update (vis, v, true); Array.update (q, nt, v); step (p + 1, nt + 1))
                        else step (p + 1, nt)
                      end
                in
                  loop (h + 1, step (s, t))
                end
            val compLen = loop (0, 1)
          in
            if compLen = n then Vector.tabulate (n, fn i => i)
            else
              let val arr = Array.tabulate (compLen, fn i => Array.sub (q, i))
              in sortIntsAsc (arr, 0, compLen); Array.vector arr end
          end
        fun scan i =
          if i >= n then ()
          else
            (if not (Array.sub (vis, i)) then
               let val cVerts = bfsComp i
               in
                 if Vector.length cVerts = 1 then
                   compsRev := cVerts :: !compsRev
                 else if Vector.length cVerts = n then
                   compsRev := [ndComponent (depth, n, xadj, adjncy)]
                 else
                   let
                     val (nc, xc, ac) = inducedSubgraph (cVerts, xadj, adjncy)
                     val ordC = ndComponent (depth, nc, xc, ac)
                   in
                     compsRev := Vector.map (fn k => Vector.sub (cVerts, k)) ordC :: !compsRev
                   end
               end
             else ();
             scan (i + 1))
        val () = scan 0
      in
        Vector.concat (List.rev (!compsRev))
      end

  fun ndOrder (a : 'a M.t) : int vector =
    let
      val (n, xadj, adjncy) = symmetrizeGraph a
    in
      ndGraph (0, n, xadj, adjncy)
    end

  (* ---- Unified Ordering & Symbolic Cholesky / QR ---- *)

  fun computeOrder (ord : ordering) (a : 'a M.t) : int vector =
    case ord of
      Natural => Vector.tabulate (M.cols a, fn i => i)
    | Rcm => rcmOrder a
    | Amd => amdOrder a
    | Colamd => colamdOrder a
    | NestedDissection => ndOrder a
    | UserPerm p =>
        let val () = validateOrderPerm (M.cols a, p, "UserPerm")
        in p end

  fun permutePattern (n : int, rp : int vector, ci : int vector, perm : int vector, invPerm : int vector)
      : int vector * int vector =
    let
      val nnz = Vector.length ci
      val newRp = Array.array (n + 1, 0)
      fun countRows (i, acc) =
        if i >= n then Array.update (newRp, n, acc)
        else
          let
            val () = Array.update (newRp, i, acc)
            val r = Vector.sub (perm, i)
            val len = Vector.sub (rp, r + 1) - Vector.sub (rp, r)
          in
            countRows (i + 1, acc + len)
          end
      val () = countRows (0, 0)
      val newCi = Array.array (nnz, 0)
      fun fillRows i =
        if i >= n then ()
        else
          let
            val r = Vector.sub (perm, i)
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            val dstStart = Array.sub (newRp, i)
            val dstEnd = Array.sub (newRp, i + 1)
            fun cp (p, dst) =
              if p >= e then ()
              else (Array.update (newCi, dst, Vector.sub (invPerm, Vector.sub (ci, p))); cp (p + 1, dst + 1))
          in
            cp (s, dstStart);
            sortIntsAsc (newCi, dstStart, dstEnd);
            fillRows (i + 1)
          end
      val () = fillRows 0
    in
      (Array.vector newRp, Array.vector newCi)
    end

  fun permuteColsPattern (m : int, n : int, rp : int vector, ci : int vector,
                          colPerm : int vector) : int vector * int vector =
    let
      val invQ = invertPerm colPerm
      val nnz = Vector.length ci
      val newCi = Array.array (nnz, 0)
      fun fillRows r =
        if r >= m then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun cp p =
              if p >= e then ()
              else (Array.update (newCi, p, Vector.sub (invQ, Vector.sub (ci, p))); cp (p + 1))
          in
            cp s;
            sortIntsAsc (newCi, s, e);
            fillRows (r + 1)
          end
      val () = fillRows 0
    in
      (rp, Array.vector newCi)
    end

  fun csrToCscPattern (m : int, n : int, rp : int vector, ci : int vector) : int vector * int vector =
    let
      val nnz = Vector.length ci
      val counts = Array.array (n, 0)
      fun count k =
        if k >= nnz then ()
        else (let val c = Vector.sub (ci, k)
              in Array.update (counts, c, Array.sub (counts, c) + 1) end;
              count (k + 1))
      val () = count 0
      val cp = Array.array (n + 1, 0)
      fun prefix (c, acc) =
        if c >= n then Array.update (cp, n, acc)
        else (Array.update (cp, c, acc); prefix (c + 1, acc + Array.sub (counts, c)))
      val () = prefix (0, 0)
      val next = Array.tabulate (n, fn c => Array.sub (cp, c))
      val ri = Array.array (nnz, 0)
      fun fill r =
        if r >= m then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun step p =
              if p >= e then ()
              else
                let
                  val c = Vector.sub (ci, p)
                  val dst = Array.sub (next, c)
                in
                  Array.update (ri, dst, r);
                  Array.update (next, c, dst + 1);
                  step (p + 1)
                end
          in
            step s;
            fill (r + 1)
          end
      val () = fill 0
    in
      (Array.vector cp, Array.vector ri)
    end

  fun checkFactorNnzInf (label : string, sum : IntInf.int) : int =
    let
      val maxF = IntInf.fromInt (#maxFactorNnz L.default)
    in
      if IntInf.> (sum, maxF) orelse IntInf.> (sum, maxIntInf) then
        E.fail (E.FillLimitExceeded,
          (label ^ ": estimated factor nnz " ^ IntInf.toString sum
           ^ " exceeds maxFactorNnz " ^ IntInf.toString maxF))
      else
        IntInf.toInt sum
    end

  fun symbolicCholesky (ord : ordering) (a : 'a M.t) : {
    perm : int vector,
    invPerm : int vector,
    parent : int vector,
    post : int vector,
    colCounts : int vector,
    nnzL : int
  } =
    let
      val nrows = M.rows a
      val ncols = M.cols a
      val () =
        if nrows <> ncols then
          E.fail (E.NotSquare,
            ("symbolicCholesky: requires square matrix, got "
             ^ Int.toString nrows ^ " x " ^ Int.toString ncols))
        else ()
      val n = nrows
      val perm = computeOrder ord a
      val invPerm = invertPerm perm
      val csr = M.toCsr a
      val csc = M.toCsc csr
      val (symRp, symCi) = symmetrizeCsrPattern (n, M.rowPtr csr, M.colIdx csr, M.colPtr csc, M.rowIdx csc)
      val (papRp, papCi) = permutePattern (n, symRp, symCi, perm, invPerm)
      val (papCp, papRi) = csrToCscPattern (n, n, papRp, papCi)
      val parent = etreeCscAux false (n, n, papCp, papRi)
      val post = postorder parent
      val cc = colCountsAux false (n, n, papRp, papCi, parent, post)
      val nnzInf = Vector.foldl (fn (c, acc) => IntInf.+ (acc, IntInf.fromInt c)) (IntInf.fromInt 0) cc
      val nnzL = checkFactorNnzInf ("symbolicCholesky", nnzInf)
    in
      {
        perm = perm,
        invPerm = invPerm,
        parent = parent,
        post = post,
        colCounts = cc,
        nnzL = nnzL
      }
    end

  fun symbolicQr (ord : ordering) (a : 'a M.t) : {
    colPerm : int vector,
    parent : int vector,
    post : int vector,
    colCounts : int vector,
    leftmost : int vector,
    nnzR : int,
    nnzV : int
  } =
    let
      val m = M.rows a
      val n = M.cols a
      val csr = M.toCsr a
      val csc = M.toCsc csr
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      val cp = M.colPtr csc
      val ri = M.rowIdx csc
      val colPerm =
        if m = n then computeOrder ord a
        else
          case ord of
            Natural => Vector.tabulate (n, fn i => i)
          | Colamd => colamdOrder a
          | UserPerm p => (validateOrderPerm (n, p, "UserPerm"); p)
          | Amd =>
              let val (ax, aa) = ataPattern (m, n, rp, ci, cp, ri)
              in amdGraph (n, ax, aa) end
          | Rcm =>
              let
                val (ax, aa) = ataPattern (m, n, rp, ci, cp, ri)
                val symBool = M.fromCsr D.bool
                  {rows = n, cols = n, rowPtr = ax, colIdx = aa,
                   values = Vector.tabulate (Vector.length aa, fn _ => true)}
              in
                rcmOrder symBool
              end
          | NestedDissection =>
              let val (ax, aa) = ataPattern (m, n, rp, ci, cp, ri)
              in ndGraph (0, n, ax, aa) end

      val (aqRp, aqCi) = permuteColsPattern (m, n, rp, ci, colPerm)
      val (aqCp, aqRi) = csrToCscPattern (m, n, aqRp, aqCi)
      val parent = etreeCscAux true (m, n, aqCp, aqRi)
      val post = postorder parent
      val cc = colCountsAux true (m, n, aqRp, aqCi, parent, post)
      val nnzRInf = Vector.foldl (fn (c, acc) => IntInf.+ (acc, IntInf.fromInt c)) (IntInf.fromInt 0) cc
      val nnzR = checkFactorNnzInf ("symbolicQr (R)", nnzRInf)

      val leftmost = Array.array (m, ~1)
      val nque = Array.array (n, 0)
      fun scanLeft r =
        if r >= m then ()
        else
          let
            val s = Vector.sub (aqRp, r)
            val e = Vector.sub (aqRp, r + 1)
          in
            if s < e then
              let val lm = Vector.sub (aqCi, s)
              in
                Array.update (leftmost, r, lm);
                Array.update (nque, lm, Array.sub (nque, lm) + 1)
              end
            else ();
            scanLeft (r + 1)
          end
      val () = scanLeft 0

      fun countV (k, acc) =
        if k >= n then acc
        else
          let
            val nq = Array.sub (nque, k)
            val lenK = if nq = 0 then 1 else nq
            val p = Vector.sub (parent, k)
            val () =
              if nq > 0 andalso p <> ~1 then
                Array.update (nque, p, Array.sub (nque, p) + (nq - 1))
              else ()
          in
            countV (k + 1, IntInf.+ (acc, IntInf.fromInt lenK))
          end
      val nnzVInf = countV (0, IntInf.fromInt 0)
      val nnzV = checkFactorNnzInf ("symbolicQr (V)", nnzVInf)
    in
      {
        colPerm = colPerm,
        parent = parent,
        post = post,
        colCounts = cc,
        leftmost = Array.vector leftmost,
        nnzR = nnzR,
        nnzV = nnzV
      }
    end

  (* ---- Shared Finite Check, Magnitude Extraction & Scale Application ---- *)

  fun extractMagnitudesAndCheck (a : 'a M.t) : 'a M.t * RealVector.vector =
    let
      val csr = M.toCsr a
      val dt = M.dtype csr
      val id = D.id dt
      val nnz = M.nnz csr
      val () =
        if not (D.isFloat id orelse D.isComplex id) then
          E.fail (E.InvalidDtype,
            ("equilibration requires floating-point or complex dtype, got " ^ D.name dt))
        else ()
      fun checkFinRv rv =
        let
          val len = RealVector.length rv
          fun loop i =
            if i >= len then ()
            else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
            else E.fail (E.NonFiniteInput, "non-finite value (NaN or Inf) in matrix")
        in
          loop 0
        end
    in
      if nnz = 0 then (csr, RealVector.fromList [])
      else
        case DS.pack csr of
          DS.F64 mf =>
            let
              val rv = M.valuesReal mf
              val () = checkFinRv rv
              val mags = RealVector.map Real.abs rv
            in
              (csr, mags)
            end
        | DS.C128 _ =>
            let
              val vt = T.fromVector dt ([nnz], M.values csr)
              val fin = T.all {axes = NONE, keepdims = false} (T.isFinite vt)
              val () =
                if T.item fin then ()
                else E.fail (E.NonFiniteInput, "non-finite value (NaN or Inf) in matrix")
              val tc = DT.unpackExn D.c128 (DT.pack vt)
              val mags = T.toRealVector (T.absC128 tc)
            in
              (csr, mags)
            end
        | DS.C64 _ =>
            let
              val vt = T.fromVector dt ([nnz], M.values csr)
              val fin = T.all {axes = NONE, keepdims = false} (T.isFinite vt)
              val () =
                if T.item fin then ()
                else E.fail (E.NonFiniteInput, "non-finite value (NaN or Inf) in matrix")
              val tc = DT.unpackExn D.c64 (DT.pack vt)
              val mags = T.toRealVector (T.cast D.f64 (T.absC64 tc))
            in
              (csr, mags)
            end
        | _ =>
            let
              val vt = T.fromVector dt ([nnz], M.values csr)
              val fin = T.all {axes = NONE, keepdims = false} (T.isFinite vt)
              val () =
                if T.item fin then ()
                else E.fail (E.NonFiniteInput, "non-finite value (NaN or Inf) in matrix")
              val mags = T.toRealVector (T.cast D.f64 (T.abs vt))
            in
              (csr, mags)
            end
    end

  fun castScaleToDtype (dt : 'a D.dtype) (s : Tensor.f64) : 'a T.t =
    case D.id dt of
      D.F64 => DT.unpackExn dt (DT.F64 s)
    | D.C128 =>
        let
          val z = T.zeros D.f64 (T.shape s)
          val c = T.makeComplex128 (s, z)
        in
          DT.unpackExn dt (DT.C128 c)
        end
    | D.C64 =>
        let
          val sr = T.cast D.f32 s
          val zr = T.zeros D.f32 (T.shape s)
          val c = T.makeComplex64 (sr, zr)
        in
          DT.unpackExn dt (DT.C64 c)
        end
    | _ => T.cast dt s

  fun applyScaling (csr : 'a M.t, dr : RealArray.array, dc : RealArray.array)
      : Tensor.f64 * Tensor.f64 * 'a M.t =
    let
      val dt = M.dtype csr
      val rowScale = T.fromRealVector ([M.rows csr], RealArray.vector dr)
      val colScale = T.fromRealVector ([M.cols csr], RealArray.vector dc)
      val rsTyped = castScaleToDtype dt rowScale
      val csTyped = castScaleToDtype dt colScale
      val scaled = M.scaleCols (M.scaleRows (csr, rsTyped), csTyped)
    in
      (rowScale, colScale, scaled)
    end

  (* Overflow/underflow-safe product of 3 non-negative finite reals. *)
  fun safeProd3 (a : real, b : real, c : real) : real =
    if Real.== (a, 0.0) orelse Real.== (b, 0.0) orelse Real.== (c, 0.0) then 0.0
    else
      let val ab = a * b
      in
        if Real.isFinite ab andalso ab > 0.0 then ab * c
        else
          let val ac = a * c
          in
            if Real.isFinite ac andalso ac > 0.0 then ac * b
            else a * (b * c)
          end
      end

  fun scaleBoundsForDtype (dt : 'a D.dtype) : real * real * real =
    case D.id dt of
      D.F32 => (1.0e~35, 1.0e35, 80.0)
    | D.C64 => (1.0e~35, 1.0e35, 80.0)
    | D.F16 => (1.0e~4, 1.0e4, 9.0)
    | D.BF16 => (1.0e~35, 1.0e35, 80.0)
    | _ => (1.0e~250, 1.0e250, 500.0)

  (* ---- Ruiz Iterative L-inf Equilibration ---- *)

  fun equilibrateRuiz {maxSweeps : int, tol : real, symmetric : bool} (a : 'a M.t) : {
    rowScale : Tensor.f64,
    colScale : Tensor.f64,
    scaled : 'a M.t
  } =
    let
      val () =
        if maxSweeps < 0 then
          E.fail (E.InvalidOption, ("equilibrateRuiz: maxSweeps must be >= 0, got " ^ Int.toString maxSweeps))
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          E.fail (E.InvalidOption, ("equilibrateRuiz: tol must be finite and >= 0, got " ^ Real.toString tol))
        else ()
      val nrows = M.rows a
      val ncols = M.cols a
      val () =
        if symmetric andalso nrows <> ncols then
          E.fail (E.NotSquare,
            ("equilibrateRuiz: symmetric = true requires square matrix, got "
             ^ Int.toString nrows ^ " x " ^ Int.toString ncols))
        else ()
      val (csr, mags) = extractMagnitudesAndCheck a
      val (minScale, maxScale, _) = scaleBoundsForDtype (M.dtype csr)
      fun clampScale s = Real.max (minScale, Real.min (maxScale, s))
      val dr = RealArray.array (nrows, 1.0)
      val dc = RealArray.array (ncols, 1.0)
    in
      if nrows = 0 orelse ncols = 0 orelse M.nnz csr = 0 orelse maxSweeps = 0 then
        let val (rowScale, colScale, scaled) = applyScaling (csr, dr, dc)
        in {rowScale = rowScale, colScale = colScale, scaled = scaled} end
      else
        let
          val rp = M.rowPtr csr
          val ci = M.colIdx csr
          val rMax = RealArray.array (nrows, 0.0)
          val cMax = RealArray.array (ncols, 0.0)
          fun sweep iter =
            if iter >= maxSweeps then ()
            else
              let
                fun zeroArr (arr, len, i) =
                  if i >= len then () else (RealArray.update (arr, i, 0.0); zeroArr (arr, len, i + 1))
                val () = zeroArr (rMax, nrows, 0)
                val () = zeroArr (cMax, ncols, 0)
                fun scanR r =
                  if r >= nrows then ()
                  else
                    let
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      val dri = RealArray.sub (dr, r)
                      fun scanK (k, rm) =
                        if k >= e then rm
                        else
                          let
                            val c = Vector.sub (ci, k)
                            val v = safeProd3 (dri, RealVector.sub (mags, k), RealArray.sub (dc, c))
                            val cm = RealArray.sub (cMax, c)
                          in
                            if v > cm then RealArray.update (cMax, c, v) else ();
                            scanK (k + 1, if v > rm then v else rm)
                          end
                      val rm = scanK (s, 0.0)
                    in
                      RealArray.update (rMax, r, rm);
                      scanR (r + 1)
                    end
                val () = scanR 0
                fun checkConv (arr, len, i) =
                  if i >= len then true
                  else
                    let val v = RealArray.sub (arr, i)
                    in
                      (Real.== (v, 0.0) orelse Real.abs (1.0 - v) <= tol)
                      andalso checkConv (arr, len, i + 1)
                    end
                val converged =
                  checkConv (rMax, nrows, 0) andalso checkConv (cMax, ncols, 0)
              in
                if converged then ()
                else
                  let
                    val () =
                      if symmetric then
                        let
                          fun updSym i =
                            if i >= nrows then ()
                            else
                              let val m = Real.max (RealArray.sub (rMax, i), RealArray.sub (cMax, i))
                              in
                                if m > 0.0 andalso Real.isFinite m then
                                  let
                                    val s = 1.0 / Math.sqrt m
                                    val next = clampScale (RealArray.sub (dr, i) * s)
                                  in
                                    RealArray.update (dr, i, next);
                                    RealArray.update (dc, i, next)
                                  end
                                else ();
                                updSym (i + 1)
                              end
                        in
                          updSym 0
                        end
                      else
                        let
                          fun updR i =
                            if i >= nrows then ()
                            else
                              let val rm = RealArray.sub (rMax, i)
                              in
                                if rm > 0.0 andalso Real.isFinite rm then
                                  RealArray.update (dr, i, clampScale (RealArray.sub (dr, i) / Math.sqrt rm))
                                else ();
                                updR (i + 1)
                              end
                          fun updC j =
                            if j >= ncols then ()
                            else
                              let val cm = RealArray.sub (cMax, j)
                              in
                                if cm > 0.0 andalso Real.isFinite cm then
                                  RealArray.update (dc, j, clampScale (RealArray.sub (dc, j) / Math.sqrt cm))
                                else ();
                                updC (j + 1)
                              end
                        in
                          updR 0;
                          updC 0
                        end
                  in
                    sweep (iter + 1)
                  end
              end
          val () = sweep 0
          val (rowScale, colScale, scaled) = applyScaling (csr, dr, dc)
        in
          {rowScale = rowScale, colScale = colScale, scaled = scaled}
        end
    end

  (* ---- Duff-Koster MC64 Max-Product Bipartite Matching & Dual Scaling ---- *)

  fun equilibrateMc64 (a : 'a M.t) : {
    rowScale : Tensor.f64,
    colScale : Tensor.f64,
    colPerm : int vector,
    matched : int,
    scaled : 'a M.t
  } =
    let
      val (csr, mags) = extractMagnitudesAndCheck a
      val m = M.rows csr
      val n = M.cols csr
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      val dr = RealArray.array (m, 1.0)
      val dc = RealArray.array (n, 1.0)
    in
      if m = 0 orelse n = 0 orelse M.nnz csr = 0 then
        let
          val (rowScale, colScale, scaled) = applyScaling (csr, dr, dc)
        in
          {
            rowScale = rowScale,
            colScale = colScale,
            colPerm = Vector.tabulate (n, fn i => i),
            matched = 0,
            scaled = scaled
          }
        end
      else
        let
          val cMax = RealArray.array (n, 0.0)
          val posCount = ref 0
          val nnz = Vector.length ci
          fun scanMax k =
            if k >= nnz then ()
            else
              let
                val v = RealVector.sub (mags, k)
                val c = Vector.sub (ci, k)
              in
                if v > 0.0 then
                  (posCount := !posCount + 1;
                   if v > RealArray.sub (cMax, c) then RealArray.update (cMax, c, v) else ())
                else ();
                scanMax (k + 1)
              end
          val () = scanMax 0
          val posNnz = !posCount
        in
          if posNnz = 0 then
            let val (rowScale, colScale, scaled) = applyScaling (csr, dr, dc)
            in
              {
                rowScale = rowScale,
                colScale = colScale,
                colPerm = Vector.tabulate (n, fn i => i),
                matched = 0,
                scaled = scaled
              }
            end
          else
            let
              val logCMax = RealArray.tabulate (n, fn j =>
                let val cm = RealArray.sub (cMax, j)
                in if cm > 0.0 then Math.ln cm else 0.0 end)
              val rpPos = Array.array (m + 1, 0)
              val ciPos = Array.array (posNnz, 0)
              val costPos = RealArray.array (posNnz, 0.0)
              fun buildPos (r, dst) =
                if r >= m then Array.update (rpPos, m, dst)
                else
                  let
                    val () = Array.update (rpPos, r, dst)
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun step (k, d) =
                      if k >= e then d
                      else
                        let val v = RealVector.sub (mags, k)
                        in
                          if v > 0.0 then
                            let
                              val c = Vector.sub (ci, k)
                              val cost = Real.max (0.0, RealArray.sub (logCMax, c) - Math.ln v)
                            in
                              Array.update (ciPos, d, c);
                              RealArray.update (costPos, d, cost);
                              step (k + 1, d + 1)
                            end
                          else step (k + 1, d)
                        end
                  in
                    buildPos (r + 1, step (s, dst))
                  end
              val () = buildPos (0, 0)

              val u = RealArray.array (m, 0.0)
              val v = RealArray.array (n, 0.0)
              val perm = Array.array (m, ~1)
              val invPerm = Array.array (n, ~1)
              val mCost = RealArray.array (m, 0.0)
              val matchedRef = ref 0

              (* Greedy zero-cost matching initialization *)
              fun greedy r =
                if r >= m then ()
                else
                  let
                    val s = Array.sub (rpPos, r)
                    val e = Array.sub (rpPos, r + 1)
                    fun findZero k =
                      if k >= e then ()
                      else
                        let
                          val c = Array.sub (ciPos, k)
                          val cost = RealArray.sub (costPos, k)
                        in
                          if Real.== (cost, 0.0) andalso Array.sub (invPerm, c) = ~1 then
                            (Array.update (perm, r, c);
                             Array.update (invPerm, c, r);
                             RealArray.update (mCost, r, cost);
                             matchedRef := !matchedRef + 1)
                          else findZero (k + 1)
                        end
                  in
                    findZero s;
                    greedy (r + 1)
                  end
              val () = greedy 0

              (* Dijkstra min-heap: (dist, col) *)
              val heapCap = posNnz + n + 8
              val hDist = RealArray.array (heapCap, 0.0)
              val hCol = Array.array (heapCap, 0)
              val hSize = ref 0
              fun hSwap (i, j) =
                let
                  val d = RealArray.sub (hDist, i)
                  val c = Array.sub (hCol, i)
                in
                  RealArray.update (hDist, i, RealArray.sub (hDist, j));
                  Array.update (hCol, i, Array.sub (hCol, j));
                  RealArray.update (hDist, j, d);
                  Array.update (hCol, j, c)
                end
              fun hPush (d, c) =
                let val sz = !hSize
                in
                  if sz >= heapCap then ()
                  else
                    let
                      fun siftUp i =
                        if i = 0 then ()
                        else
                          let val p = (i - 1) div 2
                          in
                            if RealArray.sub (hDist, i) < RealArray.sub (hDist, p) then
                              (hSwap (i, p); siftUp p)
                            else ()
                          end
                    in
                      RealArray.update (hDist, sz, d);
                      Array.update (hCol, sz, c);
                      hSize := sz + 1;
                      siftUp sz
                    end
                end
              fun hPop () =
                let
                  val sz = !hSize - 1
                  val res = (RealArray.sub (hDist, 0), Array.sub (hCol, 0))
                  fun siftDown i =
                    let
                      val l = 2 * i + 1
                      val r = l + 1
                    in
                      if l >= sz then ()
                      else
                        let
                          val best =
                            if r < sz andalso RealArray.sub (hDist, r) < RealArray.sub (hDist, l) then r else l
                        in
                          if RealArray.sub (hDist, best) < RealArray.sub (hDist, i) then
                            (hSwap (i, best); siftDown best)
                          else ()
                        end
                    end
                in
                  hSize := sz;
                  if sz > 0 then (hSwap (0, sz); siftDown 0) else ();
                  res
                end

              val dArr = RealArray.array (n, Real.posInf)
              val prRow = Array.array (n, ~1)
              val prEdgeCost = RealArray.array (n, 0.0)
              val settled = Array.array (n, false)

              fun augmentFrom iRoot =
                let
                  val lsp = ref Real.posInf
                  val jEnd = ref ~1
                  val touchedD = ref ([] : int list)
                  val settledList = ref ([] : int list)
                  val () = hSize := 0

                  fun relaxRow (i, distI) =
                    let
                      val s = Array.sub (rpPos, i)
                      val e = Array.sub (rpPos, i + 1)
                      val ui = RealArray.sub (u, i)
                      fun step k =
                        if k >= e then ()
                        else
                          let
                            val j = Array.sub (ciPos, k)
                          in
                            if Array.sub (settled, j) then step (k + 1)
                            else
                              let
                                val cost = RealArray.sub (costPos, k)
                                val rc = Real.max (0.0, cost - ui - RealArray.sub (v, j))
                                val cand = distI + rc
                              in
                                if cand < !lsp andalso cand < RealArray.sub (dArr, j) then
                                  (if Real.== (RealArray.sub (dArr, j), Real.posInf) then
                                     touchedD := j :: !touchedD
                                   else ();
                                   RealArray.update (dArr, j, cand);
                                   Array.update (prRow, j, i);
                                   RealArray.update (prEdgeCost, j, cost);
                                   if Array.sub (invPerm, j) = ~1 then
                                     (lsp := cand; jEnd := j)
                                   else
                                     hPush (cand, j))
                                else ();
                                step (k + 1)
                              end
                          end
                    in
                      step s
                    end

                  val () = relaxRow (iRoot, 0.0)

                  fun dijkstraLoop () =
                    if !hSize = 0 then ()
                    else
                      let val (dj, j) = hPop ()
                      in
                        if dj >= !lsp then ()
                        else if Array.sub (settled, j) then dijkstraLoop ()
                        else
                          let
                            val () = Array.update (settled, j, true)
                            val () = settledList := j :: !settledList
                            val iNext = Array.sub (invPerm, j)
                          in
                            if iNext <> ~1 then relaxRow (iNext, dj) else ();
                            dijkstraLoop ()
                          end
                      end
                  val () = dijkstraLoop ()

                  val () =
                    if !jEnd <> ~1 then
                      let
                        val lspVal = !lsp
                        val touchedRows = ref [iRoot]
                        fun recordSettledRows [] = ()
                          | recordSettledRows (j :: js) =
                              (if RealArray.sub (dArr, j) < lspVal then
                                 let val rOld = Array.sub (invPerm, j)
                                 in
                                   if rOld <> ~1 then touchedRows := rOld :: !touchedRows else ();
                                   RealArray.update (v, j,
                                     RealArray.sub (v, j) + (RealArray.sub (dArr, j) - lspVal))
                                 end
                               else ();
                               recordSettledRows js)
                        val () = recordSettledRows (!settledList)

                        fun aug j =
                          let
                            val i = Array.sub (prRow, j)
                            val prevJ = Array.sub (perm, i)
                          in
                            Array.update (perm, i, j);
                            Array.update (invPerm, j, i);
                            RealArray.update (mCost, i, RealArray.sub (prEdgeCost, j));
                            if i = iRoot then () else aug prevJ
                          end
                        val () = aug (!jEnd)
                        val () = matchedRef := !matchedRef + 1

                        fun updU [] = ()
                          | updU (i :: is) =
                              let val j = Array.sub (perm, i)
                              in
                                if j <> ~1 then
                                  RealArray.update (u, i, RealArray.sub (mCost, i) - RealArray.sub (v, j))
                                else ();
                                updU is
                              end
                        val () = updU (!touchedRows)
                      in () end
                    else ()

                  fun resetD [] = ()
                    | resetD (j :: js) =
                        (RealArray.update (dArr, j, Real.posInf);
                         Array.update (prRow, j, ~1);
                         Array.update (settled, j, false);
                         resetD js)
                in
                  resetD (!touchedD)
                end

              fun loopRoots r =
                if r >= m then ()
                else
                  (if Array.sub (perm, r) = ~1 andalso Array.sub (rpPos, r) < Array.sub (rpPos, r + 1) then
                     augmentFrom r
                   else ();
                   loopRoots (r + 1))
              val () = loopRoots 0

              val (_, _, maxExp) = scaleBoundsForDtype (M.dtype csr)
              fun clampExp e =
                let val ec = Real.max (~maxExp, Real.min (maxExp, e))
                in Math.exp ec end

              fun setDr i =
                if i >= m then ()
                else
                  (RealArray.update (dr, i, clampExp (RealArray.sub (u, i)));
                   setDr (i + 1))
              val () = setDr 0

              fun setDc j =
                if j >= n then ()
                else
                  let val cm = RealArray.sub (cMax, j)
                  in
                    if cm > 0.0 then
                      RealArray.update (dc, j, clampExp (RealArray.sub (v, j) - RealArray.sub (logCMax, j)))
                    else
                      RealArray.update (dc, j, 1.0);
                    setDc (j + 1)
                  end
              val () = setDc 0

              val colPermArr = Array.array (n, ~1)
              val usedCol = Array.array (n, false)
              val limitMN = Int.min (m, n)
              fun fillMatchedCols i =
                if i >= limitMN then ()
                else
                  let val c = Array.sub (perm, i)
                  in
                    if c <> ~1 then
                      (Array.update (colPermArr, i, c);
                       Array.update (usedCol, c, true))
                    else ();
                    fillMatchedCols (i + 1)
                  end
              val () = fillMatchedCols 0
              fun fillRestCols (i, nxt) =
                if i >= n then ()
                else if Array.sub (colPermArr, i) <> ~1 then fillRestCols (i + 1, nxt)
                else
                  let
                    fun findUnused c =
                      if not (Array.sub (usedCol, c)) then c else findUnused (c + 1)
                    val c = findUnused nxt
                  in
                    Array.update (colPermArr, i, c);
                    Array.update (usedCol, c, true);
                    fillRestCols (i + 1, c + 1)
                  end
              val () = fillRestCols (0, 0)

              val (rowScale, colScale, scaled) = applyScaling (csr, dr, dc)
            in
              {
                rowScale = rowScale,
                colScale = colScale,
                colPerm = Array.vector colPermArr,
                matched = !matchedRef,
                scaled = scaled
              }
            end
        end
    end
end
