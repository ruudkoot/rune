(* Pure functional Huet zipper over IniDoc.doc (docs/plans/lib/ini.md, M8). *)

(* Implements: INI_CURSOR *)
structure IniCursor :> INI_CURSOR =
struct
  datatype focus =
      FocusDoc
    | FocusSection of Ini.section_key
    | FocusEntry of {
        section : Ini.section_key,
        key : string,
        occurrence : int,
        value : string option
      }

  (* Entry snapshot in document order inside a logical section *)
  type entry_ref = {
    key : string,
    occurrence : int,
    value : string option
  }

  (* Pure Huet zipper breadcrumbs storing left/right siblings for O(1) movement *)
  datatype loc =
      AtDoc
    | AtSection of {
        leftSecsRev : Ini.section_key list,
        curSec : Ini.section_key,
        rightSecs : Ini.section_key list
      }
    | AtEntry of {
        leftSecsRev : Ini.section_key list,
        curSec : Ini.section_key,
        rightSecs : Ini.section_key list,
        leftEntsRev : entry_ref list,
        curEnt : entry_ref,
        rightEnts : entry_ref list
      }

  type cursor = {
    doc : IniDoc.doc,
    loc : loc
  }

  fun err (code, msg) =
    raise IniPos.IniError {
      category = IniPos.Patch,
      code = code,
      message = msg,
      span = IniPos.emptySpan,
      context = NONE
    }

  fun sameSec (d : IniDoc.doc, a : Ini.section_key, b : Ini.section_key) : bool =
    let
      val cfg = IniDoc.configOf d
      fun norm s =
        case s of
          Ini.Root => Ini.Root
        | Ini.Section {name, subsection} =>
            Ini.Section {
              name = IniInput.normalizeCase (IniConfig.sectionCaseOf cfg, name),
              subsection = Option.map (fn sub => IniInput.normalizeCase (IniConfig.subsectionCaseOf cfg, sub)) subsection
            }
    in
      norm a = norm b
    end

  fun sameKey (d : IniDoc.doc, a : string, b : string) : bool =
    let val cfg = IniDoc.configOf d
    in IniInput.normalizeCase (IniConfig.keyCaseOf cfg, a) = IniInput.normalizeCase (IniConfig.keyCaseOf cfg, b) end

  fun sectionEntries (d : IniDoc.doc, s : Ini.section_key) : entry_ref list =
    let
      val cfg = IniDoc.configOf d
      val es = Ini.entries (IniDoc.toDocument d, s)
      val counts = ref ([] : (string * int) list)
      fun nextOcc k =
        let
          val nk = IniInput.normalizeCase (IniConfig.keyCaseOf cfg, k)
          fun bump [] = ([(nk, 1)], 0)
            | bump ((k0, n0) :: rest) =
                if k0 = nk then ((k0, n0 + 1) :: rest, n0)
                else
                  let val (r1, occ) = bump rest
                  in ((k0, n0) :: r1, occ) end
          val (c1, occ) = bump (!counts)
        in
          counts := c1; occ
        end
    in
      List.map (fn e => {key = #key e, occurrence = nextOcc (#key e), value = #value e}) es
    end

  fun fromDoc (d : IniDoc.doc) : cursor = {doc = d, loc = AtDoc}

  fun currentFocus (c : cursor) : focus =
    case #loc c of
      AtDoc => FocusDoc
    | AtSection {curSec, ...} => FocusSection curSec
    | AtEntry {curSec, curEnt, ...} =>
        FocusEntry {
          section = curSec,
          key = #key curEnt,
          occurrence = #occurrence curEnt,
          value = #value curEnt
        }

  fun currentSection (c : cursor) =
    case #loc c of
      AtDoc => NONE
    | AtSection {curSec, ...} => SOME curSec
    | AtEntry {curSec, ...} => SOME curSec

  fun currentKey (c : cursor) =
    case #loc c of
      AtEntry {curEnt, ...} => SOME (#key curEnt)
    | _ => NONE

  fun currentValue (c : cursor) =
    case #loc c of
      AtEntry {curEnt, ...} => #value curEnt
    | _ => NONE

  fun path (c : cursor) : IniPath.path =
    case #loc c of
      AtDoc => IniPath.root
    | AtSection {curSec, ...} => IniPath.section curSec
    | AtEntry {curSec, curEnt, ...} =>
        IniPath.index (curSec, #key curEnt, #occurrence curEnt)

  fun parent (c : cursor) : cursor option =
    case #loc c of
      AtDoc => NONE
    | AtSection _ => SOME {doc = #doc c, loc = AtDoc}
    | AtEntry {leftSecsRev, curSec, rightSecs, ...} =>
        SOME {doc = #doc c, loc = AtSection {leftSecsRev = leftSecsRev, curSec = curSec, rightSecs = rightSecs}}

  fun root (c : cursor) : cursor = {doc = #doc c, loc = AtDoc}

  fun downSection (c : cursor, target : Ini.section_key) : cursor option =
    case #loc c of
      AtDoc =>
        let
          val secs = IniDoc.sections (#doc c)
          fun scan ([], _) = NONE
            | scan (s :: rest, leftRev) =
                if sameSec (#doc c, s, target) then
                  SOME {doc = #doc c, loc = AtSection {leftSecsRev = leftRev, curSec = s, rightSecs = rest}}
                else scan (rest, s :: leftRev)
        in
          scan (secs, [])
        end
    | _ => NONE

  fun downKeyAt (c : cursor, targetKey : string, targetOcc : int) : cursor option =
    case #loc c of
      AtSection {leftSecsRev, curSec, rightSecs} =>
        let
          val es = sectionEntries (#doc c, curSec)
          fun scan ([], _) = NONE
            | scan (e :: rest, leftRev) =
                if sameKey (#doc c, #key e, targetKey) andalso #occurrence e = targetOcc then
                  SOME {
                    doc = #doc c,
                    loc = AtEntry {
                      leftSecsRev = leftSecsRev, curSec = curSec, rightSecs = rightSecs,
                      leftEntsRev = leftRev, curEnt = e, rightEnts = rest
                    }
                  }
                else scan (rest, e :: leftRev)
        in
          scan (es, [])
        end
    | _ => NONE

  fun downKey (c : cursor, targetKey : string) : cursor option =
    downKeyAt (c, targetKey, 0)

  fun firstChild (c : cursor) : cursor option =
    case #loc c of
      AtDoc =>
        (case IniDoc.sections (#doc c) of
           [] => NONE
         | s :: rest => SOME {doc = #doc c, loc = AtSection {leftSecsRev = [], curSec = s, rightSecs = rest}})
    | AtSection {leftSecsRev, curSec, rightSecs} =>
        (case sectionEntries (#doc c, curSec) of
           [] => NONE
         | e :: rest =>
             SOME {
               doc = #doc c,
               loc = AtEntry {
                 leftSecsRev = leftSecsRev, curSec = curSec, rightSecs = rightSecs,
                 leftEntsRev = [], curEnt = e, rightEnts = rest
               }
             })
    | AtEntry _ => NONE

  fun lastChild (c : cursor) : cursor option =
    case #loc c of
      AtDoc =>
        (case List.rev (IniDoc.sections (#doc c)) of
           [] => NONE
         | s :: leftRev => SOME {doc = #doc c, loc = AtSection {leftSecsRev = leftRev, curSec = s, rightSecs = []}})
    | AtSection {leftSecsRev, curSec, rightSecs} =>
        (case List.rev (sectionEntries (#doc c, curSec)) of
           [] => NONE
         | e :: leftRev =>
             SOME {
               doc = #doc c,
               loc = AtEntry {
                 leftSecsRev = leftSecsRev, curSec = curSec, rightSecs = rightSecs,
                 leftEntsRev = leftRev, curEnt = e, rightEnts = []
               }
             })
    | AtEntry _ => NONE

  fun nextSibling (c : cursor) : cursor option =
    case #loc c of
      AtDoc => NONE
    | AtSection {leftSecsRev, curSec, rightSecs} =>
        (case rightSecs of
           [] => NONE
         | nx :: rest =>
             SOME {doc = #doc c, loc = AtSection {leftSecsRev = curSec :: leftSecsRev, curSec = nx, rightSecs = rest}})
    | AtEntry {leftSecsRev, curSec, rightSecs, leftEntsRev, curEnt, rightEnts} =>
        (case rightEnts of
           [] => NONE
         | nx :: rest =>
             SOME {
               doc = #doc c,
               loc = AtEntry {
                 leftSecsRev = leftSecsRev, curSec = curSec, rightSecs = rightSecs,
                 leftEntsRev = curEnt :: leftEntsRev, curEnt = nx, rightEnts = rest
               }
             })

  fun prevSibling (c : cursor) : cursor option =
    case #loc c of
      AtDoc => NONE
    | AtSection {leftSecsRev, curSec, rightSecs} =>
        (case leftSecsRev of
           [] => NONE
         | pr :: rest =>
             SOME {doc = #doc c, loc = AtSection {leftSecsRev = rest, curSec = pr, rightSecs = curSec :: rightSecs}})
    | AtEntry {leftSecsRev, curSec, rightSecs, leftEntsRev, curEnt, rightEnts} =>
        (case leftEntsRev of
           [] => NONE
         | pr :: rest =>
             SOME {
               doc = #doc c,
               loc = AtEntry {
                 leftSecsRev = leftSecsRev, curSec = curSec, rightSecs = rightSecs,
                 leftEntsRev = rest, curEnt = pr, rightEnts = curEnt :: rightEnts
               }
             })

  fun children (c : cursor) : cursor list =
    let
      fun collect (NONE, acc) = List.rev acc
        | collect (SOME cur, acc) = collect (nextSibling cur, cur :: acc)
    in
      collect (firstChild c, [])
    end

  fun refocusAfterEdit (d1 : IniDoc.doc, loc0 : loc) : cursor =
    case loc0 of
      AtDoc => {doc = d1, loc = AtDoc}
    | AtSection {curSec, ...} =>
        (case downSection ({doc = d1, loc = AtDoc}, curSec) of
           SOME c1 => c1
         | NONE => {doc = d1, loc = AtDoc})
    | AtEntry {curSec, curEnt, ...} =>
        (case downSection ({doc = d1, loc = AtDoc}, curSec) of
           NONE => {doc = d1, loc = AtDoc}
         | SOME sc =>
             (case downKeyAt (sc, #key curEnt, #occurrence curEnt) of
                SOME ec => ec
              | NONE => sc))

  fun replaceValue (v : string) (c : cursor) : cursor =
    case #loc c of
      AtEntry {curSec, curEnt, ...} =>
        let
          val p = IniPath.index (curSec, #key curEnt, #occurrence curEnt)
          val d1 = IniDoc.setAt (#doc c, p, v)
        in
          refocusAfterEdit (d1, #loc c)
        end
    | _ => err ("CU01", "replaceValue requires cursor focused on an entry")

  fun modifyValue (f : string -> string) (c : cursor) : cursor =
    case #loc c of
      AtEntry {curEnt, ...} =>
        (case #value curEnt of
           SOME v => replaceValue (f v) c
         | NONE => err ("CU02", "cannot modifyValue on a valueless entry"))
    | _ => err ("CU01", "modifyValue requires cursor focused on an entry")

  fun delete (c : cursor) : cursor option =
    case #loc c of
      AtDoc => NONE
    | AtSection {curSec, ...} =>
        let val d1 = IniDoc.deleteSection (#doc c, curSec)
        in SOME {doc = d1, loc = AtDoc} end
    | AtEntry {curSec, curEnt, ...} =>
        let
          val p = IniPath.index (curSec, #key curEnt, #occurrence curEnt)
          val d1 = IniDoc.delete (#doc c, p)
        in
          case downSection ({doc = d1, loc = AtDoc}, curSec) of
            SOME sc => SOME sc
          | NONE => SOME {doc = d1, loc = AtDoc}
        end

  fun insertAfterEntry (k : string, v : string) (c : cursor) : cursor =
    case #loc c of
      AtEntry {curSec, curEnt, ...} =>
        let
          val d1 = IniDoc.insertAfter (#doc c, curSec, #key curEnt, k, v)
        in
          refocusAfterEdit (d1, #loc c)
        end
    | _ => err ("CU03", "insertAfterEntry requires cursor focused on an entry")

  fun insertBeforeEntry (k : string, v : string) (c : cursor) : cursor =
    case #loc c of
      AtEntry {curSec, curEnt, ...} =>
        let
          val d1 = IniDoc.insertBefore (#doc c, curSec, #key curEnt, k, v)
        in
          refocusAfterEdit (d1, #loc c)
        end
    | _ => err ("CU03", "insertBeforeEntry requires cursor focused on an entry")

  fun commentOut (c : cursor) : cursor =
    case #loc c of
      AtEntry {curSec, curEnt, ...} =>
        let
          val d1 = IniDoc.commentOutKey (#doc c, curSec, #key curEnt)
        in
          case downSection ({doc = d1, loc = AtDoc}, curSec) of
            SOME sc => sc
          | NONE => {doc = d1, loc = AtDoc}
        end
    | _ => err ("CU04", "commentOut requires cursor focused on an entry")

  fun setHeaderComment (opt : string option) (c : cursor) : cursor =
    let val d1 = IniDoc.setHeaderComment (#doc c, path c, opt)
    in refocusAfterEdit (d1, #loc c) end

  fun setInlineComment (opt : string option) (c : cursor) : cursor =
    let val d1 = IniDoc.setInlineComment (#doc c, path c, opt)
    in refocusAfterEdit (d1, #loc c) end

  fun toDoc (c : cursor) : IniDoc.doc = #doc c
end
