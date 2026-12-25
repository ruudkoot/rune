(* Fork and join: the solutions of SIZE queens, a task for each placement in a
   row while more than GRAIN rows are left to fill. Tasks share the board so
   far, an immutable list that a parent made and all its children read. *)
structure Program =
struct
  fun run (fibers, grain, size) =
    let
      val () = Task.limit fibers
      fun safe (column, board) =
        let
          fun go (d, []) = true
            | go (d, q :: r) = q <> column andalso q <> column + d andalso q <> column - d andalso go (d + 1, r)
        in go (1, board) end
      fun count (row, board) =
        if row = size then 1
        else
          let
            fun columns (c, n) =
              if c >= size then n
              else columns (c + 1, if safe (c, board) then n + count (row + 1, c :: board) else n)
          in columns (0, 0) end
      fun tasks (row, board) =
        if size - row <= grain then count (row, board)
        else
          let
            fun forks (c, ts) =
              if c >= size then ts
              else if safe (c, board) then forks (c + 1, Task.fork (fn () => tasks (row + 1, c :: board)) :: ts)
              else forks (c + 1, ts)
          in List.foldl (fn (t, n) => n + Task.join t) 0 (forks (0, [])) end
    in "nqueens " ^ Int.toString size ^ " = " ^ Int.toString (tasks (0, [])) end
end
