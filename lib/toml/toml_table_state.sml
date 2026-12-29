(* Five-origin Table Provenance State Machine for TOML 1.1.0 & 1.0.0 (M2).

   Enforces all TOML table/array-of-tables/dotted-key/inline-table redefinition
   and immutability rules (including TOML 1.1.0 #859):
     - RootScope          : root table (scope 0)
     - ExplicitHeader s   : opened by [table] or [[aot]] element
     - ImplicitSuper      : auto-vivified prefix of [a.b.c] or [[a.b.c]]
     - DottedInScope s    : created by intermediate dotted key inside scope s
     - InlineFrozen       : inline table {...} or subtable inside {...} once closed
     - ArrayOfTables      : created by [[...]], appendable by [[...]]
     - StaticArray        : value array [...], immutable to [[...]] headers *)

structure TomlTableState =
struct
  datatype origin =
      RootScope
    | ExplicitHeader of int
    | ImplicitSuper
    | DottedInScope of int
    | InlineFrozen

  datatype 'val_t node =
      Scalar of 'val_t
    | StaticArray of 'val_t node list
    | ArrayOfTables of 'val_t table_cell list ref
    | TableNode of 'val_t table_cell

  withtype 'val_t table_cell = {
    origin : origin ref,
    depth : int,
    entries : (string * 'val_t node) list ref,
    index : 'val_t node StringMap.map ref
  }

  type 'val_t builder = {
    root : 'val_t table_cell,
    curTable : 'val_t table_cell ref,
    curScope : int ref,
    nextScope : int ref,
    keyCount : int ref,
    tableCount : int ref,
    limits : TomlConfig.limits
  }

  fun err (sp, cat, code, msg) =
    raise TomlPos.TomlError {
      category = cat,
      code = code,
      message = msg,
      span = sp,
      context = NONE
    }

  fun newTable (orig : origin, depth : int) : 'a table_cell =
    {origin = ref orig, depth = depth, entries = ref [], index = ref StringMap.empty}

  fun checkDepth (b : 'a builder, sp : TomlPos.span, d : int) : unit =
    case #maxDepth (#limits b) of
      SOME m =>
        if d > m then err (sp, TomlPos.Limit, "L007", "nesting depth exceeds maxDepth limit")
        else ()
    | NONE => ()

  fun currentDepth (b : 'a builder) : int = #depth (!(#curTable b))

  fun checkTableLimit (b : 'a builder, sp : TomlPos.span) : unit =
    let
      val c = !(#tableCount b) + 1
      val () = #tableCount b := c
    in
      case #maxTables (#limits b) of
        SOME m =>
          if c > m then err (sp, TomlPos.Limit, "L005", "table count exceeds maxTables limit")
          else ()
      | NONE => ()
    end

  fun checkKeyLimit (b : 'a builder, sp : TomlPos.span) : unit =
    let
      val c = !(#keyCount b) + 1
      val () = #keyCount b := c
    in
      case #maxKeys (#limits b) of
        SOME m =>
          if c > m then err (sp, TomlPos.Limit, "L006", "key count exceeds maxKeys limit")
          else ()
      | NONE => ()
    end

  fun freshScope (b : 'a builder) : int =
    let
      val s = !(#nextScope b)
    in
      #nextScope b := s + 1;
      s
    end

  fun create (lim : TomlConfig.limits) : 'a builder =
    let
      val r = newTable (RootScope, 0)
    in
      {
        root = r,
        curTable = ref r,
        curScope = ref 0,
        nextScope = ref 1,
        keyCount = ref 0,
        tableCount = ref 1,
        limits = lim
      }
    end

  fun insertCell (tbl : 'a table_cell, k : string, nd : 'a node) : unit =
    (#entries tbl := (k, nd) :: !(#entries tbl);
     #index tbl := StringMap.insert (!(#index tbl), k, nd))

  fun lookupCell (tbl : 'a table_cell, k : string) : 'a node option =
    StringMap.find (!(#index tbl), k)

  (* Navigates prefix segments of [p1.p2...pk] or [[p1.p2...pk]] from root. *)
  fun navigateHeaderPrefix (b : 'a builder, sp : TomlPos.span, tbl : 'a table_cell, segs : string list) : 'a table_cell =
    case segs of
      [] => tbl
    | k :: rest =>
        (case lookupCell (tbl, k) of
           NONE =>
             let
               val nextDepth = #depth tbl + 1
               val () = checkDepth (b, sp, nextDepth)
               val () = checkKeyLimit (b, sp)
               val () = checkTableLimit (b, sp)
               val sub = newTable (ImplicitSuper, nextDepth)
             in
               insertCell (tbl, k, TableNode sub);
               navigateHeaderPrefix (b, sp, sub, rest)
             end
         | SOME (TableNode sub) =>
             (case !(#origin sub) of
                InlineFrozen =>
                  err (sp, TomlPos.ImmutableInlineTable, "T001", "cannot define subtable inside inline table: " ^ k)
              | _ => navigateHeaderPrefix (b, sp, sub, rest))
         | SOME (ArrayOfTables elemsRef) =>
             (case !elemsRef of
                latest :: _ => navigateHeaderPrefix (b, sp, latest, rest)
              | [] => err (sp, TomlPos.TableRedefinition, "T002", "empty array of tables"))
         | SOME _ =>
             err (sp, TomlPos.TableRedefinition, "T003", "cannot use non-table key as table header prefix: " ^ k))

  fun openTableHeader (b : 'a builder, sp : TomlPos.span, keys : string list) : unit =
    let
      fun splitLast [] = err (sp, TomlPos.Syntax, "T004", "empty table header")
        | splitLast [x] = ([], x)
        | splitLast (x :: xs) =
            let val (p, l) = splitLast xs in (x :: p, l) end
      val (prefix, last) = splitLast keys
      val parent = navigateHeaderPrefix (b, sp, #root b, prefix)
      val sc = freshScope b
    in
      case lookupCell (parent, last) of
        NONE =>
          let
            val nextDepth = #depth parent + 1
            val () = checkDepth (b, sp, nextDepth)
            val () = checkKeyLimit (b, sp)
            val () = checkTableLimit (b, sp)
            val sub = newTable (ExplicitHeader sc, nextDepth)
          in
            insertCell (parent, last, TableNode sub);
            #curTable b := sub;
            #curScope b := sc
          end
      | SOME (TableNode sub) =>
          (case !(#origin sub) of
             ImplicitSuper =>
               (#origin sub := ExplicitHeader sc;
                #curTable b := sub;
                #curScope b := sc)
           | InlineFrozen =>
               err (sp, TomlPos.ImmutableInlineTable, "T005", "cannot reopen inline table with header: " ^ last)
           | _ =>
               err (sp, TomlPos.TableRedefinition, "T006", "table already defined: " ^ last))
      | SOME _ =>
          err (sp, TomlPos.TableRedefinition, "T007", "cannot redefine key as table: " ^ last)
    end

  fun openArrayTableHeader (b : 'a builder, sp : TomlPos.span, keys : string list) : unit =
    let
      fun splitLast [] = err (sp, TomlPos.Syntax, "T004", "empty array-of-tables header")
        | splitLast [x] = ([], x)
        | splitLast (x :: xs) =
            let val (p, l) = splitLast xs in (x :: p, l) end
      val (prefix, last) = splitLast keys
      val parent = navigateHeaderPrefix (b, sp, #root b, prefix)
      val sc = freshScope b
    in
      case lookupCell (parent, last) of
        NONE =>
          let
            val nextDepth = #depth parent + 1
            val () = checkDepth (b, sp, nextDepth)
            val () = checkKeyLimit (b, sp)
            val () = checkTableLimit (b, sp)
            val elem = newTable (ExplicitHeader sc, nextDepth)
          in
            insertCell (parent, last, ArrayOfTables (ref [elem]));
            #curTable b := elem;
            #curScope b := sc
          end
      | SOME (ArrayOfTables elemsRef) =>
          let
            val nextDepth = #depth parent + 1
            val () = checkDepth (b, sp, nextDepth)
            val () = checkTableLimit (b, sp)
            val elem = newTable (ExplicitHeader sc, nextDepth)
          in
            elemsRef := elem :: !elemsRef;
            #curTable b := elem;
            #curScope b := sc
          end
      | SOME (TableNode sub) =>
          (case !(#origin sub) of
             InlineFrozen =>
               err (sp, TomlPos.ImmutableInlineTable, "T008", "cannot redefine inline table as array of tables: " ^ last)
           | _ =>
               err (sp, TomlPos.TableRedefinition, "T009", "cannot redefine table as array of tables: " ^ last))
      | SOME (StaticArray _) =>
          err (sp, TomlPos.TableRedefinition, "T010", "cannot append to static inline array with [[header]]: " ^ last)
      | SOME (Scalar _) =>
          err (sp, TomlPos.TableRedefinition, "T011", "cannot redefine scalar as array of tables: " ^ last)
    end

  (* Navigates dotted-key prefix segments within a given target table and scope. *)
  fun navigateDottedPrefix (b : 'a builder, sp : TomlPos.span, tbl : 'a table_cell, scopeId : int, segs : string list) : 'a table_cell =
    case segs of
      [] => tbl
    | k :: rest =>
        (case lookupCell (tbl, k) of
           NONE =>
             let
               val nextDepth = #depth tbl + 1
               val () = checkDepth (b, sp, nextDepth)
               val () = checkKeyLimit (b, sp)
               val () = checkTableLimit (b, sp)
               val sub = newTable (DottedInScope scopeId, nextDepth)
             in
               insertCell (tbl, k, TableNode sub);
               navigateDottedPrefix (b, sp, sub, scopeId, rest)
             end
         | SOME (TableNode sub) =>
             (case !(#origin sub) of
                DottedInScope s =>
                  if s = scopeId then navigateDottedPrefix (b, sp, sub, scopeId, rest)
                  else err (sp, TomlPos.TableRedefinition, "T012", "cannot extend dotted table from another scope: " ^ k)
              | ImplicitSuper =>
                  (#origin sub := DottedInScope scopeId;
                   navigateDottedPrefix (b, sp, sub, scopeId, rest))
              | InlineFrozen =>
                  err (sp, TomlPos.ImmutableInlineTable, "T013", "cannot mutate inline table via dotted key: " ^ k)
              | ExplicitHeader _ =>
                  err (sp, TomlPos.TableRedefinition, "T014", "cannot extend explicitly defined table via dotted key: " ^ k)
              | RootScope =>
                  err (sp, TomlPos.TableRedefinition, "T014", "cannot redefine root table"))
         | SOME _ =>
             err (sp, TomlPos.TableRedefinition, "T015", "cannot traverse non-table via dotted key: " ^ k))

  fun bindInTable (b : 'a builder, sp : TomlPos.span, tbl : 'a table_cell, scopeId : int, keys : string list, nd : 'a node) : unit =
    let
      fun splitLast [] = err (sp, TomlPos.Syntax, "T016", "empty key")
        | splitLast [x] = ([], x)
        | splitLast (x :: xs) =
            let val (p, l) = splitLast xs in (x :: p, l) end
      val (prefix, last) = splitLast keys
      val target = navigateDottedPrefix (b, sp, tbl, scopeId, prefix)
    in
      case lookupCell (target, last) of
        SOME _ => err (sp, TomlPos.DuplicateKey, "T017", "duplicate key: " ^ last)
      | NONE =>
          (checkKeyLimit (b, sp);
           insertCell (target, last, nd))
    end

  fun bindCurrent (b : 'a builder, sp : TomlPos.span, keys : string list, nd : 'a node) : unit =
    bindInTable (b, sp, !(#curTable b), !(#curScope b), keys, nd)

  fun freezeInline (tbl : 'a table_cell) : unit =
    let
      fun freezeNode nd =
        case nd of
          TableNode sub => freezeInline sub
        | _ => ()
    in
      #origin tbl := InlineFrozen;
      List.app (fn (_, nd) => freezeNode nd) (!(#entries tbl))
    end

  fun newInlineTable (b : 'a builder, sp : TomlPos.span, depth : int) : ('a table_cell * int) =
    let
      val () = checkDepth (b, sp, depth)
      val () = checkTableLimit (b, sp)
      val sc = freshScope b
      val tbl = newTable (DottedInScope sc, depth)
    in
      (tbl, sc)
    end

  fun project (mkArray : 'b list -> 'b, mkTable : (string * 'b) list -> 'b, fromScalar : 'a -> 'b) (nd : 'a node) : 'b =
    case nd of
      Scalar v => fromScalar v
    | StaticArray xs => mkArray (List.map (project (mkArray, mkTable, fromScalar)) xs)
    | ArrayOfTables elemsRef =>
        mkArray (List.map (fn tc => projectTable (mkArray, mkTable, fromScalar) tc) (List.rev (!elemsRef)))
    | TableNode tc => projectTable (mkArray, mkTable, fromScalar) tc
  and projectTable (mkArray, mkTable, fromScalar) (tc : 'a table_cell) : 'b =
    mkTable (List.map (fn (k, v) => (k, project (mkArray, mkTable, fromScalar) v)) (List.rev (!(#entries tc))))
end
