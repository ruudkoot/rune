# UC9: 10-Case Negative Compile-Time Safety Matrix (`V1`-`V9`)

Each cell shows whether the deliberate bug is caught at **compile time** (`CT`, score `1`),
raises a **runtime exception** (`RE`, score `0`), or executes **silently uncaught** (`SILENT`, score `0`).

| Case | Description | V1 | V2 | V3 | V4 | V5 | V6 | V7 | V8 | V9 |
|---|---|---|---|---|---|---|---|---|---|---|
| C1 | Misspelled column in select | CT (1) | RE (0) | RE (0) | CT (1) | CT (1) | CT (1) | CT (1) | RE (0) | CT (1) |
| C2 | Misspelled column in project | CT (1) | RE (0) | RE (0) | CT (1) | RE (0) | CT (1) | CT (1) | RE (0) | CT (1) |
| C3 | Type mismatch int vs real in predicate | CT (1) | CT (1) | SILENT (0) | CT (1) | CT (1) | CT (1) | CT (1) | CT (1) | CT (1) |
| C4 | Incompatible equijoin column types | CT (1) | RE (0) | SILENT (0) | CT (1) | SILENT (0) | CT (1) | CT (1) | RE (0) | CT (1) |
| C5 | Duplicate column in extend | CT (1) | RE (0) | SILENT (0) | CT (1) | RE (0) | CT (1) | CT (1) | SILENT (0) | CT (1) |
| C6 | Duplicate label in product | CT (1) | RE (0) | SILENT (0) | CT (1) | RE (0) | CT (1) | CT (1) | SILENT (0) | CT (1) |
| C7 | Incompatible schemas in union | CT (1) | RE (0) | SILENT (0) | CT (1) | CT (1) | CT (1) | CT (1) | RE (0) | CT (1) |
| C8 | Non-comparable payload used as key | CT (1) | CT (1) | CT (1) | CT (1) | RE (0) | CT (1) | CT (1) | CT (1) | CT (1) |
| C9 | project dropping key without implied FD | SILENT (0) | SILENT (0) | SILENT (0) | SILENT (0) | SILENT (0) | CT (1) | RE (0) | SILENT (0) | RE (0) |
| C10 | Accessing projected-away column downstream | CT (1) | RE (0) | RE (0) | CT (1) | RE (0) | CT (1) | CT (1) | RE (0) | CT (1) |
| **Score** | **Compile-time catches (/10)** | **9/10** | **2/10** | **1/10** | **9/10** | **3/10** | **10/10** | **9/10** | **2/10** | **9/10** |

## Per-Variant Breakdown

| Variant | Compile-Time (`1`) | Runtime Exception (`0`) | Uncaught Silent (`0`) |
|---|---|---|---|
| V1 Parametric Records | 9/10 | 0 | 1 |
| V2 Typed-Column Witnesses | 2/10 | 7 | 1 |
| V3 Columnar Ordered-Bag | 1/10 | 3 | 6 |
| V4 Functor Schema + K-Rel | 9/10 | 0 | 1 |
| V5 WCOJ / Leapfrog Triejoin | 3/10 | 5 | 2 |
| V6 --experimental-relations | 10/10 | 0 | 0 |
| V7 --experimental-records | 9/10 | 1 | 0 |
| V8 Pure SML '97 Hybrid | 2/10 | 5 | 3 |
| V9 --experimental-records Hybrid | 9/10 | 1 | 0 |

## Exact Compiler / Runtime Diagnostic Excerpts

### V1 Parametric Records (9/10)

| Case | Caught At | Diagnostic |
|---|---|---|
| C1 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v1_c01.sml:25:51: error: function argument: type mismatch between {salry : real, ...} V1Rel.rel and {dept : int, id : int, name : string, salary : real} V1Rel.rel (record has no field 'sal...` |
| C2 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v1_c02.sml:29:84: error: function argument: type mismatch between {id : int, nmae : string, ...} V1Rel.rel and {dept : int, id : int, name : string, salary : real} V1Rel.rel (record has no...` |
| C3 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v1_c03.sml:25:50: error: function argument: type mismatch between {salary : int, ...} V1Rel.rel and {dept : int, id : int, name : string, salary : real} V1Rel.rel (type constructor mismatc...` |
| C4 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v1_c04.sml:35:26: error: function argument: type mismatch between {combine : {dept : int, id : int, name : string, salary : real} * {deptCode : string, dname : string} -> {dname : string, ...` |
| C5 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v1_c05.sml:27:17: error: duplicate record label 'salary' \| experiments/relation/usecases/uc09_safety/probes/v1_c05.sml:29:42: error: unbound variable or constructor: bad` |
| C6 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v1_c06.sml:32:26: error: duplicate record label 'id' \| experiments/relation/usecases/uc09_safety/probes/v1_c06.sml:34:42: error: unbound variable or constructor: bad` |
| C7 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v1_c07.sml:30:23: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} V1Rel.rel * {dept : int, id : int, name : string, salary : real} V1Re...` |
| C8 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v1_c08.sml:2:5: error: val binding: type mismatch between {get : {cb : int -> int, id : int} -> int -> int, id : int, name : string, ordHash : {compare : (int -> int) * (int -> int) -> ord...` |
| C9 | `uncaught_silent` | `projected size=1` |
| C10 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v1_c10.sml:30:52: error: function argument: type mismatch between {salary : real, ...} V1Rel.rel and {id : int, name : string} V1Rel.rel (record has no field 'salary') \| experiments/relati...` |

### V2 Typed-Column Witnesses (2/10)

| Case | Caught At | Diagnostic |
|---|---|---|
| C1 | `runtime_exception` | `runevm: uncaught exception ColumnNotFound "column 'salry' not found" \| in V2.findColIdx at ./experiments/relation/v2_colwitness/v2_rel.sml:137:41 \| in V2.lookupCol at ./experiments/relation/v2_colwitness/v2_rel.sml:140:34` |
| C2 | `runtime_exception` | `runevm: uncaught exception ColumnNotFound "column 'nmae' not found" \| in V2.findColIdx at ./experiments/relation/v2_colwitness/v2_rel.sml:137:41 \| in V2.lookupCol at ./experiments/relation/v2_colwitness/v2_rel.sml:140:34` |
| C3 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v2_c03.sml:15:33: error: function argument: type mismatch between real V2.Expr.expr * real V2.Expr.expr and real V2.Expr.expr * int V2.Expr.expr (type constructor mismatch: real vs int) \| ...` |
| C4 | `runtime_exception` | `runevm: uncaught exception TypeMismatch "equijoin key type mismatch on (dept, deptCode)" \| in fn at ./experiments/relation/v2_colwitness/v2_rel.sml:1311:37 \| in app at /home/ruud/.gemini/antigravity/worktrees/rune/relation_design_roadmap...` |
| C5 | `runtime_exception` | `runevm: uncaught exception SchemaError "extend: column 'salary' already exists" \| in V2.extend at ./experiments/relation/v2_colwitness/v2_rel.sml:1132:34 \| in <toplevel> at experiments/relation/usecases/uc09_safety/probes/v2_c05.sml:15:65` |
| C6 | `runtime_exception` | `runevm: uncaught exception SchemaError "product: overlapping column 'id'" \| in fn at ./experiments/relation/v2_colwitness/v2_rel.sml:1280:68 \| in Vector.go at /home/ruud/.gemini/antigravity/worktrees/rune/relation_design_roadmap/bin/../l...` |
| C7 | `runtime_exception` | `runevm: uncaught exception ColumnNotFound "column 'name' not found" \| in V2.findColIdx at ./experiments/relation/v2_colwitness/v2_rel.sml:137:41 \| in V2.lookupCol at ./experiments/relation/v2_colwitness/v2_rel.sml:140:34` |
| C8 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v2_c08.sml:2:48: error: function argument: type mismatch between int list and (int -> int) list (type mismatch) \| experiments/relation/usecases/uc09_safety/probes/v2_c08.sml:3:39: error: u...` |
| C9 | `uncaught_silent` | `projected size=1` |
| C10 | `runtime_exception` | `runevm: uncaught exception ColumnNotFound "column 'salary' not found" \| in V2.findColIdx at ./experiments/relation/v2_colwitness/v2_rel.sml:137:41 \| in V2.lookupCol at ./experiments/relation/v2_colwitness/v2_rel.sml:140:34` |

### V3 Columnar Ordered-Bag (1/10)

| Case | Caught At | Diagnostic |
|---|---|---|
| C1 | `runtime_exception` | `runevm: uncaught exception ExecError "missing column: salry" \| in V3Exec.findCol at ./experiments/relation/v3_columnar/v3_exec.sml:25:32 \| in V3Exec.eval at ./experiments/relation/v3_columnar/v3_exec.sml:500:38` |
| C2 | `runtime_exception` | `runevm: uncaught exception ExecError "missing column: nmae" \| in V3Exec.findCol at ./experiments/relation/v3_columnar/v3_exec.sml:25:32 \| in fn at ./experiments/relation/v3_columnar/v3_exec.sml:1067:25` |
| C3 | `uncaught_silent` | `rows=1` |
| C4 | `uncaught_silent` | `rows=0` |
| C5 | `uncaught_silent` | `cols=4` |
| C6 | `uncaught_silent` | `cols=id,name,dept,salary,id,dname` |
| C7 | `uncaught_silent` | `rows=3` |
| C8 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v3_c08.sml:1:28: error: function argument: type mismatch between string * int vector and string * (int -> int) vector (type mismatch) \| experiments/relation/usecases/uc09_safety/probes/v3_...` |
| C9 | `uncaught_silent` | `rows=2` |
| C10 | `runtime_exception` | `runevm: uncaught exception ExecError "missing column: salary" \| in V3Exec.findCol at ./experiments/relation/v3_columnar/v3_exec.sml:25:32 \| in V3Exec.eval at ./experiments/relation/v3_columnar/v3_exec.sml:500:38` |

### V4 Functor Schema + K-Rel (9/10)

| Case | Caught At | Diagnostic |
|---|---|---|
| C1 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v4_c01.sml:34:28: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} -> bool and {salry : real, ...} -> bool (record has no field 'salry')...` |
| C2 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v4_c02.sml:36:4: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} -> {id : int, nmae : string, ...} and {id : int, nmae : 'a, ...} -> {i...` |
| C3 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v4_c03.sml:34:28: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} -> bool and {salary : int, ...} -> bool (type constructor mismatch: i...` |
| C4 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v4_c04.sml:48:3: error: function argument: type mismatch between EmpTable.t * {deptCode : int, dname : string, ...} BoolRel.rel and EmpTable.t * {deptCode : string, dname : string} BoolRel...` |
| C5 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v4_c05.sml:35:12: error: duplicate record label 'salary' \| experiments/relation/usecases/uc09_safety/probes/v4_c05.sml:37:51: error: unbound variable or constructor: bad` |
| C6 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v4_c06.sml:40:17: error: duplicate record label 'id' \| experiments/relation/usecases/uc09_safety/probes/v4_c06.sml:42:51: error: unbound variable or constructor: bad` |
| C7 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v4_c07.sml:51:26: error: function argument: type mismatch between EmpTable.t * EmpTable.t and EmpTable.t * RoleTable.t (type constructor mismatch: EmpTable.t vs RoleTable.t) \| experiments/...` |
| C8 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v4_c08.sml:2:5: error: val binding: type mismatch between {compare : {cb : int -> int, id : int} * {cb : int -> int, id : int} -> order, hasNaN : {cb : int -> int, id : int} -> bool, name ...` |
| C9 | `uncaught_silent` | `projected size=1` |
| C10 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v4_c10.sml:39:54: error: function argument: type mismatch between {salary : real, ...} BoolRel.rel and {id : int, name : string} BoolRel.rel (record has no field 'salary') \| experiments/re...` |

### V5 WCOJ / Leapfrog Triejoin (3/10)

| Case | Caught At | Diagnostic |
|---|---|---|
| C1 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v5_c01.sml:18:48: error: function argument: type mismatch between {salry : real, ...} V5.rel and {dept : int, id : int, name : string, salary : real} V5.rel (record has no field 'salry') \|...` |
| C2 | `runtime_exception` | `runevm: uncaught exception SchemaError "unknown column: nmae" \| in V5.go at ./experiments/relation/v5_wcoj/v5_rel.sml:268:43 \| in map at /home/ruud/.gemini/antigravity/worktrees/rune/relation_design_roadmap/bin/../lib/basis/pervasive.sml...` |
| C3 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v5_c03.sml:18:47: error: function argument: type mismatch between {salary : int, ...} V5.rel and {dept : int, id : int, name : string, salary : real} V5.rel (type constructor mismatch: int...` |
| C4 | `uncaught_silent` | `rows=0` |
| C5 | `runtime_exception` | `runevm: uncaught exception SchemaError "extendCol: duplicate column salary" \| in V5.extendCol at ./experiments/relation/v5_wcoj/v5_rel.sml:704:30 \| in <toplevel> at experiments/relation/usecases/uc09_safety/probes/v5_c05.sml:18:45` |
| C6 | `runtime_exception` | `runevm: uncaught exception SchemaError "duplicate column name: id" \| in V5.go at ./experiments/relation/v5_wcoj/v5_rel.sml:260:34 \| in V5.checkAndBuildTrie at ./experiments/relation/v5_wcoj/v5_rel.sml:336:16` |
| C7 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v5_c07.sml:28:20: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} V5.rel * {dept : int, id : int, name : string, salary : real} V5.rel ...` |
| C8 | `runtime_exception` | `runevm: uncaught exception KeyConflict "key collision with differing payload" \| in V5.scan at ./experiments/relation/v5_wcoj/v5_rel.sml:375:36 \| in app at /home/ruud/.gemini/antigravity/worktrees/rune/relation_design_roadmap/bin/../lib/b...` |
| C9 | `uncaught_silent` | `projected size=1` |
| C10 | `runtime_exception` | `runevm: uncaught exception SchemaError "unknown column: salary" \| in V5.go at ./experiments/relation/v5_wcoj/v5_rel.sml:268:43 \| in V5.rangeLookup at ./experiments/relation/v5_wcoj/v5_rel.sml:477:29` |

### V6 --experimental-relations (10/10)

| Case | Caught At | Diagnostic |
|---|---|---|
| C1 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v6_c01.sml:5:24: error: unbound variable or constructor: salry \| experiments/relation/usecases/uc09_safety/probes/v6_c01.sml:6:42: error: unbound variable or constructor: bad` |
| C2 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v6_c02.sml:5:29: error: project: unknown attribute 'nmae' \| experiments/relation/usecases/uc09_safety/probes/v6_c02.sml:6:42: error: unbound variable or constructor: bad` |
| C3 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v6_c03.sml:5:24: error: function argument: type mismatch between real * real and real * int (type constructor mismatch: int vs real) \| experiments/relation/usecases/uc09_safety/probes/v6_c...` |
| C4 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v6_c04.sml:6:11: error: equijoin on dept = deptCode: type mismatch between int and string (type constructor mismatch: int vs string) \| experiments/relation/usecases/uc09_safety/probes/v6_c...` |
| C5 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v6_c05.sml:5:24: error: extend: attribute 'salary' already exists in relation \| experiments/relation/usecases/uc09_safety/probes/v6_c05.sml:6:42: error: unbound variable or constructor: bad` |
| C6 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v6_c06.sml:6:11: error: product: duplicate attribute 'id' (use rename) \| experiments/relation/usecases/uc09_safety/probes/v6_c06.sml:7:42: error: unbound variable or constructor: bad` |
| C7 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v6_c07.sml:6:11: error: union: schema mismatch between 'dept' and 'id' \| experiments/relation/usecases/uc09_safety/probes/v6_c07.sml:7:42: error: unbound variable or constructor: bad` |
| C8 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v6_c08.sml:1:11: error: non-comparable key attribute 'cb': function type int -> int cannot be a relation key` |
| C9 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v6_c09.sml:5:11: error: project drops all candidate keys of relation; specify an explicit key (...) or keep a key \| experiments/relation/usecases/uc09_safety/probes/v6_c09.sml:6:42: error:...` |
| C10 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v6_c10.sml:6:21: error: unbound variable or constructor: salary \| experiments/relation/usecases/uc09_safety/probes/v6_c10.sml:7:42: error: unbound variable or constructor: bad` |

### V7 --experimental-records (9/10)

| Case | Caught At | Diagnostic |
|---|---|---|
| C1 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v7_c01.sml:19:51: error: function argument: type mismatch between 'a # {salry : real} V7Rel.rel and {dept : int, id : int, name : string, salary : real} V7Rel.rel (record has no field 'sal...` |
| C2 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v7_c02.sml:31:3: error: function argument: type mismatch between 'b # {id : int, nmae : 'a} V7Rel.rel and {dept : int, id : int, name : string, salary : real} V7Rel.rel (record has no fiel...` |
| C3 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v7_c03.sml:19:50: error: function argument: type mismatch between 'a # {salary : int} V7Rel.rel and {dept : int, id : int, name : string, salary : real} V7Rel.rel (type constructor mismatc...` |
| C4 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v7_c04.sml:44:3: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} V7Rel.rel * 'a # {deptCode : int} V7Rel.rel and {dept : int, id : int,...` |
| C5 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v7_c05.sml:23:16: error: record extension: type mismatch between 'a # {\ {salary}} and 'b # {salary : real} (conflicting constraints on record label 'salary') \| experiments/relation/usecas...` |
| C6 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v7_c06.sml:40:60: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} V7Rel.rel * 'a # {\ {dept, id, name, salary}} V7Rel.rel and {dept : i...` |
| C7 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v7_c07.sml:29:23: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} V7Rel.rel * {dept : int, id : int, name : string, salary : real} V7Re...` |
| C8 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v7_c08.sml:10:26: error: function argument: type mismatch between 'b # {cb : 'a} list and {cb : int -> int, id : int} list (function types do not support _ordHash) \| experiments/relation/u...` |
| C9 | `runtime_exception` | `runevm: uncaught exception InvalidKeySpec "V7Rel.project drops all candidate keys" \| in V7Rel.project at ./experiments/relation/v7_recext/v7_rel.sml:627:44 \| in <toplevel> at experiments/relation/usecases/uc09_safety/probes/v7_c09.sml:20:10` |
| C10 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v7_c10.sml:32:52: error: function argument: type mismatch between 'a # {salary : real} V7Rel.rel and {id : int, name : string} V7Rel.rel (record has no field 'salary') \| experiments/relati...` |

### V8 Pure SML '97 Hybrid (2/10)

| Case | Caught At | Diagnostic |
|---|---|---|
| C1 | `runtime_exception` | `runevm: uncaught exception ColumnNotFound "column 'salry' not found" \| in V8Exec.findCol at experiments/relation/v8_hybrid/v8_exec.sml:51:43 \| in V8Expr.evalMaskFast at experiments/relation/v8_hybrid/v8_expr.sml:636:22` |
| C2 | `runtime_exception` | `runevm: uncaught exception ColumnNotFound "column 'nmae' not found" \| in V8Exec.findCol at experiments/relation/v8_hybrid/v8_exec.sml:51:43 \| in V8Expr.evalRealFast at experiments/relation/v8_hybrid/v8_expr.sml:680:22` |
| C3 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v8_c03.sml:11:33: error: function argument: type mismatch between {ast : V8Expr.ast, box : real -> exn, compile : (string -> {kind : V8Col.col_kind, len : int, name : string, prismId : int...` |
| C4 | `runtime_exception` | `runevm: uncaught exception TypeMismatch "join key type mismatch on ('dept', 'deptCode')" \| in fn at experiments/relation/v8_hybrid/v8_col.sml:2061:82 \| in ListPair.appEq at /home/ruud/.gemini/antigravity/worktrees/rune/relation_design_ro...` |
| C5 | `uncaught_silent` | `cols=4` |
| C6 | `uncaught_silent` | `cols=id,name,dept,salary,id_r,dname` |
| C7 | `runtime_exception` | `runevm: uncaught exception ExecError "union column count mismatch" \| in V8Exec.exec at experiments/relation/v8_hybrid/v8_exec.sml:587:51 \| in V8Rel.ensureFrame at experiments/relation/v8_hybrid/v8_rel.sml:255:19` |
| C8 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v8_c08.sml:3:24: error: function argument: type mismatch between int list and (int -> int) list (type mismatch) \| experiments/relation/usecases/uc09_safety/probes/v8_c08.sml:5:40: error: u...` |
| C9 | `uncaught_silent` | `projected size=2` |
| C10 | `runtime_exception` | `runevm: uncaught exception ColumnNotFound "column 'salary' not found" \| in V8Exec.findCol at experiments/relation/v8_hybrid/v8_exec.sml:51:43 \| in V8Expr.evalMaskFast at experiments/relation/v8_hybrid/v8_expr.sml:636:22` |

### V9 --experimental-records Hybrid (9/10)

| Case | Caught At | Diagnostic |
|---|---|---|
| C1 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v9_c01.sml:19:51: error: function argument: type mismatch between 'a # {salry : real} V9Rel.rel and {dept : int, id : int, name : string, salary : real} V9Rel.rel (record has no field 'sal...` |
| C2 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v9_c02.sml:31:3: error: function argument: type mismatch between 'b # {id : int, nmae : 'a} V9Rel.rel and {dept : int, id : int, name : string, salary : real} V9Rel.rel (record has no fiel...` |
| C3 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v9_c03.sml:19:50: error: function argument: type mismatch between 'a # {salary : int} V9Rel.rel and {dept : int, id : int, name : string, salary : real} V9Rel.rel (type constructor mismatc...` |
| C4 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v9_c04.sml:44:3: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} V9Rel.rel * 'a # {deptCode : int} V9Rel.rel and {dept : int, id : int,...` |
| C5 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v9_c05.sml:23:16: error: record extension: type mismatch between 'a # {\ {salary}} and 'b # {salary : real} (conflicting constraints on record label 'salary') \| experiments/relation/usecas...` |
| C6 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v9_c06.sml:40:60: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} V9Rel.rel * 'a # {\ {dept, id, name, salary}} V9Rel.rel and {dept : i...` |
| C7 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v9_c07.sml:29:23: error: function argument: type mismatch between {dept : int, id : int, name : string, salary : real} V9Rel.rel * {dept : int, id : int, name : string, salary : real} V9Re...` |
| C8 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v9_c08.sml:10:26: error: function argument: type mismatch between 'b # {cb : 'a} list and {cb : int -> int, id : int} list (function types do not support _ordHash) \| experiments/relation/u...` |
| C9 | `runtime_exception` | `runevm: uncaught exception InvalidKeySpec "V9Rel.project drops all candidate keys" \| in V9Rel.project at experiments/relation/v9_hybrid/v9_rel.sml:384:44 \| in <toplevel> at experiments/relation/usecases/uc09_safety/probes/v9_c09.sml:20:10` |
| C10 | `compile_time` | `experiments/relation/usecases/uc09_safety/probes/v9_c10.sml:32:52: error: function argument: type mismatch between 'a # {salary : real} V9Rel.rel and {id : int, name : string} V9Rel.rel (record has no field 'salary') \| experiments/relati...` |
