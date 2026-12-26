(* The types of places, from what comes to them.

   A node is the type of a place: a variable, the result of a function, a field.
   An edge from one to another says that what is in the first comes to the second. A
   place gets the head of a type from what comes to it, with places of its own for the
   parts, and where nothing comes to it, from where it goes; two different heads
   make it `any`. So a type that is given to a place is true of
   everything in it, however the types around it are, and only a use of a value at
   `any` -- a call or a match -- is believed.

   A function that comes to `any` can be called with anything from there, so what
   it takes is `any`; what is in a type's parameters can go both ways.

   A type from a declaration is fixed: what comes to it and does not fit is cast. *)
structure PeregrineFlow :>
sig
  type node

  (* What is at the head of a type: a declared type, a type variable, a function
     or a lazy value. *)
  datatype head = Con of string | Var of int | Arrow | Lazy

  (* A graph of places. *)
  type graph
  val graph : unit -> graph
  (* A place of which nothing is known. *)
  val place : graph -> node
  (* A place that something is made in, of the head and the parts. *)
  val made : graph * head * node list -> node
  (* What a use wants, of the head and the parts: a value of `any` that comes to
     it is believed to be one, of parts that are `any`. *)
  val wanted : graph * head * node list -> node
  (* The type `t` of a declaration, with `ns` for its parameters, the last for
     `TBound 0`. *)
  val declared : graph -> Box.ty * node list -> node
  (* What is in the first comes to the second. *)
  val flow : graph -> node * node -> unit
  (* The type of a place, once every edge is there. *)
  val typeOf : graph -> node -> Box.ty
end =
struct
  datatype head = Con of string | Var of int | Arrow | Lazy

  (* `Any` stays what it is. *)
  datatype shape = Open | Is of head * node list | Any

  (* How a place takes to what does not fit: a free one becomes `any`, a fixed one
     stays, and what a use wants is `any` in its parts. *)
  and kind = Free | Fixed | Wanted

  (* `boxes` is whether `Box` comes to it, which is of every type. *)
  and node =
    Node of
      {id : int, kind : kind, depth : int, shape : shape ref, boxes : bool ref,
       from : node IntMap.map ref, to : node IntMap.map ref, ty : (Box.ty * int) option ref}

  (* `work` is the edges to look at, and `later` those from places that nothing has
     come to yet. *)
  type graph = {next : int ref, work : (node * node) list ref, later : (node * node) list ref, any : node}

  (* What a place may get from others: a type no deeper than this, which has `any`
     below, where the result of a function counts for one, since functions of many
     values are common, and another part for more. *)
  val deepest = 40
  fun deeper (h, i) = if h = Arrow andalso i = 1 then 1 else 8

  (* A type of more parts than this is `any`. *)
  val largest = 1000

  fun new (next, kind, depth, shape, boxes) =
    (next := !next + 1;
     Node {id = !next, kind = kind, depth = depth, shape = ref shape, boxes = ref boxes,
           from = ref IntMap.empty, to = ref IntMap.empty, ty = ref NONE})

  fun graph () : graph =
    let val next = ref 0 in {next = next, work = ref [], later = ref [], any = new (next, Fixed, 0, Any, false)} end

  fun place ({next, ...} : graph) = new (next, Free, 0, Open, false)
  fun made ({next, ...} : graph, h, ns) = new (next, Free, 0, Is (h, ns), false)
  fun wanted ({next, ...} : graph, h, ns) = new (next, Wanted, 0, Is (h, ns), false)

  fun declared (g as {next, any, ...} : graph) (t, ns) =
    let
      fun fixed shape = new (next, Fixed, 0, shape, false)
      fun go t =
        case Box.spine t of
          (Box.TBound i, []) => List.nth (ns, List.length ns - 1 - i)
        | (Box.TVar v, []) => fixed (Is (Var v, []))
        | (Box.TCon c, ts) => fixed (Is (Con c, map go ts))
        | (Box.TArrow (a, b), []) => fixed (Is (Arrow, [go a, go b]))
        | (Box.TBox, []) => new (next, Fixed, 0, Open, true)
        | _ => any
    in go t
    end

  fun flow ({work, ...} : graph) edge = work := edge :: !work

  fun solve (g as {next, work, later, any} : graph) =
    let
      fun again (n as Node {from, to, ...}) =
        (IntMap.app (fn m => flow g (m, n)) (!from); IntMap.app (fn m => flow g (n, m)) (!to))

      fun become (n as Node {shape, ...}, s) = (shape := s; again n)

      (* The place `n`, of which nothing is known, gets the head `h`. *)
      fun copy (n as Node {depth, ...}, h, ns) =
        let
          fun parts (_, []) = []
            | parts (i, _ :: ns) =
                new (next, Free, depth + deeper (h, i), Open, false) :: parts (i + 1, ns)
        in
          become (n, if depth > deepest then Any else Is (h, parts (0, ns)))
        end

      fun both (m, n) = (flow g (m, n); flow g (n, m))

      (* `n` comes to `any`. *)
      fun escape (Node {shape, ...}) =
        case !shape of
          Is (Arrow, [a, b]) => (flow g (any, a); flow g (b, any))
        | Is (_, ns) => List.app (fn n => both (n, any)) ns
        | _ => ()

      (* What is of another type comes to `n`. *)
      fun loosen (n as Node {kind, shape, ...}) =
        case (kind, !shape) of
          (Free, _) => become (n, Any)
        | (Fixed, _) => ()
        | (Wanted, Is (Arrow, [a, b])) => (flow g (a, any); flow g (any, b))
        | (Wanted, Is (_, ns)) => List.app (fn n => both (n, any)) ns
        | (Wanted, _) => ()

      fun relate (m as Node {kind = k, shape = s, boxes = b, ...}, n as Node {kind = k', shape = s', boxes = b', ...}) =
        (if !b andalso not (!b') andalso k' = Free then (b' := true; again n) else ();
         case (!s, !s') of
           (_, Any) => escape m
         | (Any, _) => loosen n
         | (Open, Open) => ()
         | (Open, Is (h, ns)) =>
             (* one that is not free is of the type of Box *)
             if k = Free then later := (m, n) :: !later else if k' = Wanted then loosen n else ()
         | (Is (h, ns), Open) => if k' = Free then copy (n, h, ns) else escape m
         | (Is (Arrow, [a, r]), Is (Arrow, [a', r'])) => (flow g (a', a); flow g (r, r'))
         | (Is (h, ns), Is (h', ns')) =>
             if h = h' then ListPair.app both (ns, ns') else (escape m; loosen n))

      fun step () =
        case !work of
          [] =>
            (case !later of
               [] => ()
             | (m as Node {shape = s, ...}, Node {shape = s', ...}) :: rest =>
                 (later := rest;
                  (case (!s, !s') of (Open, Is (h, ns)) => copy (m, h, ns) | _ => ());
                  step ()))
        | (m as Node {id = i, to, ...}, n as Node {id = j, from, ...}) :: rest =>
            (work := rest;
             (* nothing is kept of `any`, which does not change *)
             if i = 1 orelse IntMap.member (!to, j) then ()
             else (to := IntMap.insert (!to, j, n); if j = 1 then () else from := IntMap.insert (!from, i, m));
             if i = j then () else relate (m, n);
             step ())
    in
      step ()
    end

  fun typeOf g n =
    let
      fun sum ns = List.foldl (fn ((_, k), n) => n + k) 1 ns
      fun go (Node {shape, boxes, ty, ...}) =
        case !ty of
          SOME known => known
        | NONE =>
            let
              val found =
                case !shape of
                  Any => (Box.TAny, 1)
                | Open => (if !boxes then Box.TBox else Box.TAny, 1)
                | Is (h, ns) =>
                    let
                      val parts = map go ns
                      val ts = map #1 parts
                      val size = sum parts
                    in
                      if size > largest then (Box.TAny, 1)
                      else
                        (case (h, ts) of
                           (Con c, _) => Box.apply (Box.TCon c, ts)
                         | (Var v, _) => Box.TVar v
                         | (Arrow, [a, b]) => Box.TArrow (a, b)
                         | (Arrow, _) => Box.TAny
                         | (Lazy, _) => Box.TLazy (hd ts), size)
                    end
            in ty := SOME found; found
            end
    in
      solve g; #1 (go n)
    end
end
