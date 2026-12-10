(* file: lib/sqlite/sqlite_backup_sig.sml *)
(* Stepped online SQLite 3 database backup API (`sqlite3_backup_*` equivalent),
   copying pages atomically while tolerating concurrent writes to the source.

   Area: Databases *)
signature SQLITE_BACKUP =
sig
  (* An active page-by-page online backup session. *)
  type backup

  (* Progress returned by a single `step` call. *)
  datatype step_status =
      More of {remaining : int, pageCount : int}
    | Done of {pageCount : int}

  (* `init {dest, src}` starts an online backup from source pager `src` into
     destination pager `dest`. *)
  val init : {dest : SqlitePager.pager, src : SqlitePager.pager} -> backup

  (* `step (b, nPages)` copies up to `nPages` pages (or all remaining pages
     when `nPages < 0`), automatically restarting if `src` is modified concurrently. *)
  val step : backup * int -> step_status

  (* `remaining b` is the number of pages still left to copy in `b`. *)
  val remaining : backup -> int

  (* `pageCount b` is the total source page count observed by `b`. *)
  val pageCount : backup -> int

  (* `finish b` commits the completed backup (or rolls back if incomplete) and
     releases all locks held by `b`. *)
  val finish : backup -> unit
end
