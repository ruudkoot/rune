#!/usr/bin/env python3
"""Independent Python 3 Differential Oracle (sqlite3 + numpy + scipy) for M10.

Computes independent reference tables for UC1, UC2 (Q1, Q3, Q5, Q9, Q21),
UC4 (etl, describe, pivot, melt, explode), UC5 (asof, ohlcv, window),
UC6 (triangles, 4-cliques, diamonds, recursive reach), UC12a, and UC12b
(pushdown, hybrid) and verifies ALL 9 v{1..9}_parity.json bundles within
strict tolerances (rel_tol = 1e-9, abs_tol = 1e-12).
"""

import csv
import io
import json
import math
import os
import sqlite3
import sys
from pathlib import Path

import numpy as np
import scipy
import scipy.stats


REL_TOL = 1e-9
ABS_TOL = 1e-12

REPO_ROOT = Path(__file__).resolve().parents[3]
ORACLE_INPUTS = REPO_ROOT / "experiments/relation/verify/out/oracle_inputs.json"
UC12B_DB = Path("/tmp/rune_verify_uc12b.sqlite")
PARITY_DIR = REPO_ROOT / "experiments/relation/usecases/out"
OUT_DIR = REPO_ROOT / "experiments/relation/verify/out"

VARIANTS = ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8", "v9"]


def is_date_obj(x):
    return isinstance(x, dict) and "date" in x


def is_special_obj(x):
    return isinstance(x, dict) and "special" in x


def cell_sort_key(c):
    """Matches ParityHarness.compareCell tag order:
    CNull=0, CBool=1, CInt=2, CReal=3, CDate=4, CStr=5."""
    if c is None:
        return (0, 0)
    if isinstance(c, bool):
        return (1, 1 if c else 0)
    if isinstance(c, int):
        return (2, float(c))
    if isinstance(c, float):
        if math.isnan(c):
            return (3, (1, 0.0))
        return (3, (0, 0.0 if c == 0.0 else c))
    if is_date_obj(c):
        return (4, c["date"])
    if isinstance(c, str):
        return (5, c)
    raise TypeError(f"Unsupported cell type: {type(c)} ({c!r})")


def canonicalize_rows(rows, ordered):
    if ordered:
        return list(rows)
    return sorted(rows, key=lambda r: [cell_sort_key(c) for c in r])


def cells_equal(a, b, col_type):
    if a is None and b is None:
        return True
    if a is None or b is None:
        return False
    if col_type == "bool":
        return isinstance(a, bool) and isinstance(b, bool) and a == b
    if col_type in ("int", "int64"):
        if isinstance(a, bool) or isinstance(b, bool):
            return False
        return int(a) == int(b)
    if col_type == "real":
        fa = float(a["special"]) if is_special_obj(a) else float(a)
        fb = float(b["special"]) if is_special_obj(b) else float(b)
        if math.isnan(fa) and math.isnan(fb):
            return True
        if math.isnan(fa) or math.isnan(fb):
            return False
        if not math.isfinite(fa) or not math.isfinite(fb):
            return fa == fb
        diff = abs(fa - fb)
        scale = max(abs(fa), abs(fb))
        return diff <= max(ABS_TOL, REL_TOL * scale)
    if col_type == "date":
        da = a["date"] if is_date_obj(a) else str(a)
        db = b["date"] if is_date_obj(b) else str(b)
        return da == db
    if col_type == "string":
        return str(a) == str(b)
    return a == b


def compare_tables(oracle_tbl, variant_tbl):
    exp_cols = oracle_tbl["columns"]
    got_cols = variant_tbl["columns"]
    exp_names = [n for n, _ in exp_cols]
    got_names = [n for n, _ in got_cols]
    if exp_names != got_names:
        return False, f"column names mismatch: expected {exp_names}, got {got_names}", 0.0, None

    meta_note = None
    if exp_cols != got_cols:
        meta_note = f"column type metadata differs: expected {exp_cols}, got {got_cols}"

    if oracle_tbl["ordered"] != variant_tbl["ordered"]:
        return False, f"ordered flag mismatch: expected {oracle_tbl['ordered']}, got {variant_tbl['ordered']}", 0.0, meta_note

    ordered = oracle_tbl["ordered"]
    exp_rows = canonicalize_rows(oracle_tbl["rows"], ordered)
    got_rows = canonicalize_rows(variant_tbl["rows"], ordered)

    if len(exp_rows) != len(got_rows):
        return False, f"row count mismatch: expected {len(exp_rows)}, got {len(got_rows)}", 0.0, meta_note

    max_rel_err = 0.0
    col_types = [t for _, t in exp_cols]
    for ri, (er, gr) in enumerate(zip(exp_rows, got_rows)):
        if len(er) != len(gr):
            return False, f"row {ri} arity mismatch", max_rel_err, meta_note
        for ci, (ec, gc, ct) in enumerate(zip(er, gr, col_types)):
            if not cells_equal(ec, gc, ct):
                return (
                    False,
                    f"row {ri} col {ci} ({exp_cols[ci][0]}): oracle={ec!r} vs variant={gc!r}",
                    max_rel_err,
                    meta_note,
                )
            if ct == "real" and ec is not None and gc is not None:
                fa = float(ec)
                fb = float(gc)
                if math.isfinite(fa) and math.isfinite(fb):
                    scale = max(abs(fa), abs(fb), 1.0)
                    max_rel_err = max(max_rel_err, abs(fa - fb) / scale)
    return True, None, max_rel_err, meta_note


def make_oracle_table(workload, ordered, columns, rows):
    return {
        "workload": workload,
        "ordered": ordered,
        "columns": columns,
        "rows": canonicalize_rows(rows, ordered),
    }


def compute_uc1_sqlite(uc1):
    con = sqlite3.connect(":memory:")
    cur = con.cursor()
    cur.execute("CREATE TABLE depts (deptId INTEGER PRIMARY KEY, deptName TEXT, budget REAL)")
    cur.execute("CREATE TABLE emps (empId INTEGER PRIMARY KEY, empName TEXT, deptId INTEGER, salary REAL, active INTEGER)")
    cur.execute("CREATE TABLE assignments (empId INTEGER, projId INTEGER, hours INTEGER)")
    cur.execute("CREATE TABLE engProjects (projId INTEGER PRIMARY KEY)")
    cur.execute("CREATE TABLE teamA (empId INTEGER, tag TEXT)")
    cur.execute("CREATE TABLE teamB (empId INTEGER, tag TEXT)")

    cur.executemany("INSERT INTO depts VALUES (?, ?, ?)",
                    [(d["deptId"], d["deptName"], d["budget"]) for d in uc1["depts"]])
    cur.executemany("INSERT INTO emps VALUES (?, ?, ?, ?, ?)",
                    [(e["empId"], e["empName"], e["deptId"], e["salary"], 1 if e["active"] else 0)
                     for e in uc1["emps"]])
    cur.executemany("INSERT INTO assignments VALUES (?, ?, ?)",
                    [(a["empId"], a["projId"], a["hours"]) for a in uc1["assignments"]])
    cur.executemany("INSERT INTO engProjects VALUES (?)",
                    [(p["projId"],) for p in uc1["engProjects"]])
    cur.executemany("INSERT INTO teamA VALUES (?, ?)",
                    [(s["empId"], s["tag"]) for s in uc1["skillTeamA"]])
    cur.executemany("INSERT INTO teamB VALUES (?, ?)",
                    [(s["empId"], s["tag"]) for s in uc1["skillTeamB"]])

    ra_rows = cur.execute("""
        SELECT e.empId, e.empName, d.deptName, e.salary + 0.01 * d.budget AS totalComp
        FROM emps e JOIN depts d ON e.deptId = d.deptId
        WHERE e.active = 1
    """).fetchall()

    semi_rows = cur.execute("""
        SELECT e.empId, e.empName FROM emps e
        WHERE EXISTS (SELECT 1 FROM assignments a WHERE a.empId = e.empId)
    """).fetchall()

    anti_rows = cur.execute("""
        SELECT e.empId, e.empName FROM emps e
        WHERE NOT EXISTS (SELECT 1 FROM assignments a WHERE a.empId = e.empId)
    """).fetchall()

    setops_rows = cur.execute("""
        SELECT empId, tag FROM (
            SELECT empId, tag FROM teamA
            UNION
            SELECT empId, tag FROM teamB
        )
        EXCEPT
        SELECT empId, tag FROM (
            SELECT empId, tag FROM teamA
            INTERSECT
            SELECT empId, tag FROM teamB
        )
    """).fetchall()

    div_rows = cur.execute("""
        SELECT e.empId, e.empName
        FROM emps e
        WHERE e.empId IN (
            SELECT a.empId
            FROM assignments a
            JOIN engProjects p ON a.projId = p.projId
            GROUP BY a.empId
            HAVING COUNT(DISTINCT a.projId) = (SELECT COUNT(*) FROM engProjects)
        )
    """).fetchall()

    con.close()
    return {
        "uc01_ra": make_oracle_table("uc01_ra", False,
            [["empId", "int"], ["empName", "string"], ["deptName", "string"], ["totalComp", "real"]],
            [list(r) for r in ra_rows]),
        "uc01_semijoin": make_oracle_table("uc01_semijoin", False,
            [["empId", "int"], ["empName", "string"]],
            [list(r) for r in semi_rows]),
        "uc01_antijoin": make_oracle_table("uc01_antijoin", False,
            [["empId", "int"], ["empName", "string"]],
            [list(r) for r in anti_rows]),
        "uc01_setops": make_oracle_table("uc01_setops", False,
            [["empId", "int"], ["tag", "string"]],
            [list(r) for r in setops_rows]),
        "uc01_divide": make_oracle_table("uc01_divide", False,
            [["empId", "int"], ["empName", "string"]],
            [list(r) for r in div_rows]),
    }


def compute_uc2_sqlite(uc2):
    con = sqlite3.connect(":memory:")
    cur = con.cursor()
    cur.execute("CREATE TABLE region (r_regionkey INTEGER PRIMARY KEY, r_name TEXT)")
    cur.execute("CREATE TABLE nation (n_nationkey INTEGER PRIMARY KEY, n_name TEXT, n_regionkey INTEGER)")
    cur.execute("CREATE TABLE supplier (s_suppkey INTEGER PRIMARY KEY, s_name TEXT, s_nationkey INTEGER, s_acctbal REAL)")
    cur.execute("CREATE TABLE customer (c_custkey INTEGER PRIMARY KEY, c_name TEXT, c_nationkey INTEGER, c_mktsegment TEXT, c_acctbal REAL)")
    cur.execute("CREATE TABLE part (p_partkey INTEGER PRIMARY KEY, p_name TEXT, p_type TEXT, p_size INTEGER, p_retailprice REAL)")
    cur.execute("CREATE TABLE partsupp (ps_partkey INTEGER, ps_suppkey INTEGER, ps_availqty INTEGER, ps_supplycost REAL, PRIMARY KEY (ps_partkey, ps_suppkey))")
    cur.execute("CREATE TABLE orders (o_orderkey INTEGER PRIMARY KEY, o_custkey INTEGER, o_orderstatus TEXT, o_totalprice REAL, o_orderdate TEXT, o_shippriority INTEGER)")
    cur.execute("""CREATE TABLE lineitem (
        l_orderkey INTEGER, l_partkey INTEGER, l_suppkey INTEGER, l_linenumber INTEGER,
        l_quantity REAL, l_extendedprice REAL, l_discount REAL, l_tax REAL,
        l_returnflag TEXT, l_linestatus TEXT, l_shipdate TEXT, l_commitdate TEXT, l_receiptdate TEXT
    )""")

    cur.executemany("INSERT INTO region VALUES (?, ?)",
                    [(r["r_regionkey"], r["r_name"]) for r in uc2["regions"]])
    cur.executemany("INSERT INTO nation VALUES (?, ?, ?)",
                    [(n["n_nationkey"], n["n_name"], n["n_regionkey"]) for n in uc2["nations"]])
    cur.executemany("INSERT INTO supplier VALUES (?, ?, ?, ?)",
                    [(s["s_suppkey"], s["s_name"], s["s_nationkey"], s["s_acctbal"]) for s in uc2["suppliers"]])
    cur.executemany("INSERT INTO customer VALUES (?, ?, ?, ?, ?)",
                    [(c["c_custkey"], c["c_name"], c["c_nationkey"], c["c_mktsegment"], c["c_acctbal"]) for c in uc2["customers"]])
    cur.executemany("INSERT INTO part VALUES (?, ?, ?, ?, ?)",
                    [(pt["p_partkey"], pt["p_name"], pt["p_type"], pt["p_size"], pt["p_retailprice"]) for pt in uc2["parts"]])
    cur.executemany("INSERT INTO partsupp VALUES (?, ?, ?, ?)",
                    [(ps["ps_partkey"], ps["ps_suppkey"], ps["ps_availqty"], ps["ps_supplycost"]) for ps in uc2["partsupps"]])
    cur.executemany("INSERT INTO orders VALUES (?, ?, ?, ?, ?, ?)",
                    [(o["o_orderkey"], o["o_custkey"], o["o_orderstatus"], o["o_totalprice"], o["o_orderdate"], o["o_shippriority"]) for o in uc2["orders"]])
    cur.executemany("INSERT INTO lineitem VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    [(l["l_orderkey"], l["l_partkey"], l["l_suppkey"], l["l_linenumber"],
                      l["l_quantity"], l["l_extendedprice"], l["l_discount"], l["l_tax"],
                      l["l_returnflag"], l["l_linestatus"], l["l_shipdate"], l["l_commitdate"], l["l_receiptdate"])
                     for l in uc2["lineitems"]])
    cur.execute("CREATE INDEX idx_li_orderkey ON lineitem(l_orderkey)")
    cur.execute("CREATE INDEX idx_li_suppkey ON lineitem(l_suppkey)")

    prm = uc2["params"]

    q1_rows = cur.execute("""
        SELECT
            l_returnflag,
            l_linestatus,
            SUM(l_quantity),
            SUM(l_extendedprice),
            SUM(l_extendedprice * (1.0 - l_discount)),
            SUM(l_extendedprice * (1.0 - l_discount) * (1.0 + l_tax)),
            AVG(l_quantity),
            AVG(l_extendedprice),
            AVG(l_discount),
            COUNT(*)
        FROM lineitem
        WHERE l_shipdate <= ?
        GROUP BY l_returnflag, l_linestatus
        ORDER BY l_returnflag ASC, l_linestatus ASC
    """, (prm["q1MaxShipDate"],)).fetchall()

    q3_rows = cur.execute("""
        SELECT
            l.l_orderkey,
            SUM(l.l_extendedprice * (1.0 - l.l_discount)) AS revenue,
            o.o_orderdate,
            o.o_shippriority
        FROM customer c
        JOIN orders o ON c.c_custkey = o.o_custkey
        JOIN lineitem l ON o.o_orderkey = l.l_orderkey
        WHERE c.c_mktsegment = ?
          AND o.o_orderdate < ?
          AND l.l_shipdate > ?
        GROUP BY l.l_orderkey, o.o_orderdate, o.o_shippriority
        ORDER BY revenue DESC, o.o_orderdate ASC, l.l_orderkey ASC
        LIMIT 10
    """, (prm["q3Segment"], prm["q3Date"], prm["q3Date"])).fetchall()

    q5_rows = cur.execute("""
        SELECT
            n.n_name,
            SUM(l.l_extendedprice * (1.0 - l.l_discount)) AS revenue
        FROM region r
        JOIN nation n ON r.r_regionkey = n.n_regionkey
        JOIN customer c ON n.n_nationkey = c.c_nationkey
        JOIN orders o ON c.c_custkey = o.o_custkey
        JOIN lineitem l ON o.o_orderkey = l.l_orderkey
        JOIN supplier s ON l.l_suppkey = s.s_suppkey AND s.s_nationkey = n.n_nationkey
        WHERE r.r_name = ?
          AND o.o_orderdate >= ?
          AND o.o_orderdate < ?
        GROUP BY n.n_name
        ORDER BY revenue DESC, n.n_name ASC
    """, (prm["q5Region"], prm["q5StartDate"], prm["q5EndDate"])).fetchall()

    q9_rows = cur.execute("""
        SELECT
            n.n_name AS nation,
            CAST(substr(o.o_orderdate, 1, 4) AS INTEGER) AS o_year,
            SUM(l.l_extendedprice * (1.0 - l.l_discount) - ps.ps_supplycost * l.l_quantity) AS sum_profit
        FROM part p
        JOIN partsupp ps ON p.p_partkey = ps.ps_partkey
        JOIN supplier s ON ps.ps_suppkey = s.s_suppkey
        JOIN nation n ON s.s_nationkey = n.n_nationkey
        JOIN lineitem l ON l.l_partkey = p.p_partkey AND l.l_suppkey = s.s_suppkey
        JOIN orders o ON o.o_orderkey = l.l_orderkey
        WHERE p.p_name LIKE ?
        GROUP BY n.n_name, CAST(substr(o.o_orderdate, 1, 4) AS INTEGER)
        ORDER BY nation ASC, o_year DESC
    """, (f"%{prm['q9PartSubstr']}%",)).fetchall()

    q21_rows = cur.execute("""
        SELECT
            s.s_name,
            COUNT(*) AS numwait
        FROM supplier s
        JOIN nation n ON s.s_nationkey = n.n_nationkey
        JOIN lineitem l1 ON s.s_suppkey = l1.l_suppkey
        JOIN orders o ON o.o_orderkey = l1.l_orderkey
        WHERE n.n_name = ?
          AND o.o_orderstatus = 'F'
          AND l1.l_receiptdate > l1.l_commitdate
          AND EXISTS (
              SELECT 1 FROM lineitem l2
              WHERE l2.l_orderkey = l1.l_orderkey AND l2.l_suppkey <> l1.l_suppkey
          )
          AND NOT EXISTS (
              SELECT 1 FROM lineitem l3
              WHERE l3.l_orderkey = l1.l_orderkey AND l3.l_suppkey <> l1.l_suppkey
                AND l3.l_receiptdate > l3.l_commitdate
          )
        GROUP BY s.s_name
        ORDER BY numwait DESC, s.s_name ASC
        LIMIT 100
    """, (prm["q21Nation"],)).fetchall()

    con.close()
    return {
        "uc02_q1": make_oracle_table("uc02_q1", True, [
            ["l_returnflag", "string"], ["l_linestatus", "string"],
            ["sum_qty", "real"], ["sum_base_price", "real"],
            ["sum_disc_price", "real"], ["sum_charge", "real"],
            ["avg_qty", "real"], ["avg_price", "real"],
            ["avg_disc", "real"], ["count_order", "int"]
        ], [list(r) for r in q1_rows]),
        "uc02_q3": make_oracle_table("uc02_q3", True, [
            ["l_orderkey", "int"], ["revenue", "real"],
            ["o_orderdate", "date"], ["o_shippriority", "int"]
        ], [[r[0], r[1], {"date": r[2]}, r[3]] for r in q3_rows]),
        "uc02_q5": make_oracle_table("uc02_q5", True, [
            ["n_name", "string"], ["revenue", "real"]
        ], [list(r) for r in q5_rows]),
        "uc02_q9": make_oracle_table("uc02_q9", True, [
            ["nation", "string"], ["o_year", "int"], ["sum_profit", "real"]
        ], [list(r) for r in q9_rows]),
        "uc02_q21": make_oracle_table("uc02_q21", True, [
            ["s_name", "string"], ["numwait", "int"]
        ], [list(r) for r in q21_rows]),
    }


def compute_uc4_numpy_scipy(uc4):
    missing_tokens = {"", "NA", "NULL", "NaN"}
    reader = csv.reader(io.StringIO(uc4["dirtyCsv"]))
    header = next(reader)
    assert header == ["id", "region", "product", "amount", "note"]

    raw_rows = []
    raw_amounts = []
    for row in reader:
        rid = int(row[0])
        reg = row[1]
        prod = row[2]
        amt_s = row[3]
        note_s = row[4]
        if amt_s in missing_tokens:
            amt = None
        else:
            v = float(amt_s)
            amt = v if math.isfinite(v) else None
        if amt is not None:
            raw_amounts.append(amt)
        note = None if note_s in missing_tokens else note_s
        raw_rows.append({"id": rid, "region": reg, "product": prod, "amount": amt, "note": note})

    # Drop note == "Drop if null"
    filtered = [r for r in raw_rows if r["note"] != "Drop if null"]

    # Deduplicate on (region, product, amount, note) keeping lowest id
    filtered.sort(key=lambda r: r["id"])
    seen_keys = set()
    deduped = []
    for r in filtered:
        key = (r["region"], r["product"], r["amount"], r["note"])
        if key not in seen_keys:
            seen_keys.add(key)
            deduped.append(dict(r))

    # Fill missing note with "N/A"
    for r in deduped:
        if r["note"] is None:
            r["note"] = "N/A"

    # Fill missing amount with product group mean via NumPy
    by_prod = {}
    for r in deduped:
        if r["amount"] is not None:
            by_prod.setdefault(r["product"], []).append(r["amount"])
    prod_means = {p: float(np.mean(np.array(vals, dtype=np.float64))) for p, vals in by_prod.items()}
    for r in deduped:
        if r["amount"] is None:
            r["amount"] = prod_means[r["product"]]

    etl_rows = [[r["id"], r["region"], r["product"], r["amount"], r["note"]] for r in deduped]

    # Describe via NumPy & SciPy cross-check
    clean_amounts = [r["amount"] for r in deduped]

    def describe_vec(name, xs):
        arr = np.array(xs, dtype=np.float64)
        sc = scipy.stats.describe(arr, ddof=1)
        mean_np = float(np.mean(arr))
        std_np = float(np.std(arr, ddof=1))
        min_np = float(np.min(arr))
        med_np = float(np.median(arr))
        max_np = float(np.max(arr))
        assert abs(mean_np - float(sc.mean)) < 1e-12
        assert abs(std_np - math.sqrt(float(sc.variance))) < 1e-12
        return [name, int(arr.size), mean_np, std_np, min_np, med_np, max_np]

    desc_rows = [
        describe_vec("amount_raw", raw_amounts),
        describe_vec("amount_clean", clean_amounts),
    ]

    # Pivot & Melt
    piv = {}
    for r in uc4["staticPivotRows"]:
        piv.setdefault(r["region"], {})[r["product"]] = r["sales"]
    pivot_rows = [[reg, cols["Laptop"], cols["Phone"], cols["Tablet"]] for reg, cols in piv.items()]
    melt_rows = []
    for reg, lap, ph, tab in pivot_rows:
        melt_rows.append([reg, "Laptop", lap])
        melt_rows.append([reg, "Phone", ph])
        melt_rows.append([reg, "Tablet", tab])

    # Explode
    explode_rows = []
    for r in uc4["nestedTagRows"]:
        for tg in r["tags"]:
            explode_rows.append([r["itemId"], tg])

    return {
        "uc04_etl": make_oracle_table("uc04_etl", False, [
            ["id", "int"], ["region", "string"], ["product", "string"], ["amount", "real"], ["note", "string"]
        ], etl_rows),
        "uc04_describe": make_oracle_table("uc04_describe", False, [
            ["metric", "string"], ["count", "int"], ["mean", "real"], ["std", "real"],
            ["min", "real"], ["median", "real"], ["max", "real"]
        ], desc_rows),
        "uc04_pivot": make_oracle_table("uc04_pivot", False, [
            ["region", "string"], ["Laptop", "real"], ["Phone", "real"], ["Tablet", "real"]
        ], pivot_rows),
        "uc04_melt": make_oracle_table("uc04_melt", False, [
            ["region", "string"], ["product", "string"], ["sales", "real"]
        ], melt_rows),
        "uc04_explode": make_oracle_table("uc04_explode", False, [
            ["itemId", "int"], ["tag", "string"]
        ], explode_rows),
    }


def compute_uc5_numpy_scipy(uc5):
    tol = uc5["asofToleranceMs"]
    quotes_by_sym = {}
    for q in uc5["quotes"]:
        quotes_by_sym.setdefault(q["symbol"], []).append(q)
    for sym in quotes_by_sym:
        quotes_by_sym[sym].sort(key=lambda q: q["tsMs"])

    trades_sorted = sorted(uc5["trades"], key=lambda t: (t["symbol"], t["tradeId"]))
    asof_rows = []
    for tr in trades_sorted:
        qs = quotes_by_sym.get(tr["symbol"], [])
        best = None
        for q in qs:
            if q["tsMs"] <= tr["tsMs"]:
                best = q
            else:
                break
        if best is not None and (tr["tsMs"] - best["tsMs"]) <= tol:
            bid = best["bidPx"]
        else:
            bid = None
        asof_rows.append([tr["tradeId"], tr["symbol"], tr["tsMs"], tr["tradePx"], bid])

    # OHLCV via SQLite grouping + Python first/last by seq
    bars_by_key = {}
    for b in uc5["intradayBars"]:
        bars_by_key.setdefault((b["symbol"], b["date"]), []).append(b)

    ohlcv_rows = []
    ohlcv_by_sym = {}
    for (sym, dt) in sorted(bars_by_key.keys()):
        grp = sorted(bars_by_key[(sym, dt)], key=lambda b: b["seq"])
        prices = np.array([b["price"] for b in grp], dtype=np.float64)
        vols = np.array([b["volume"] for b in grp], dtype=np.float64)
        o_px = float(prices[0])
        h_px = float(np.max(prices))
        l_px = float(np.min(prices))
        c_px = float(prices[-1])
        v_sum = float(np.sum(vols))
        ohlcv_rows.append([sym, {"date": dt}, o_px, h_px, l_px, c_px, v_sum])
        ohlcv_by_sym.setdefault(sym, []).append((dt, c_px))

    # Window functions via NumPy + SciPy
    win_rows = []
    for sym in sorted(ohlcv_by_sym.keys()):
        series = sorted(ohlcv_by_sym[sym], key=lambda x: x[0])
        dates = [x[0] for x in series]
        closes = np.array([x[1] for x in series], dtype=np.float64)
        cummax = np.maximum.accumulate(closes)
        # Competition rank (1-based, DESC): scipy.stats.rankdata(-closes, method='min')
        ranks = scipy.stats.rankdata(-closes, method="min").astype(int)
        for i in range(19, len(series)):
            c = float(closes[i])
            prev = float(closes[i - 1])
            ret = (c - prev) / prev
            win = closes[i - 19 : i + 1]
            sma20 = float(np.mean(win))
            vol20 = float(np.std(win, ddof=1))
            dd = (c - float(cummax[i])) / float(cummax[i])
            win_rows.append([sym, {"date": dates[i]}, c, prev, ret, sma20, vol20, dd, int(ranks[i])])

    return {
        "uc05_asof": make_oracle_table("uc05_asof", True, [
            ["tradeId", "int"], ["symbol", "string"], ["tsMs", "int"], ["tradePx", "real"], ["bidPx", "real"]
        ], asof_rows),
        "uc05_ohlcv": make_oracle_table("uc05_ohlcv", True, [
            ["symbol", "string"], ["date", "date"], ["open", "real"], ["high", "real"],
            ["low", "real"], ["close", "real"], ["volume", "real"]
        ], ohlcv_rows),
        "uc05_window": make_oracle_table("uc05_window", True, [
            ["symbol", "string"], ["date", "date"], ["close", "real"],
            ["prevClose", "real"], ["ret", "real"], ["sma20", "real"],
            ["vol20", "real"], ["drawdown", "real"], ["rank", "int"]
        ], win_rows),
    }


def compute_uc6_sqlite(uc6):
    con = sqlite3.connect(":memory:")
    cur = con.cursor()
    cur.execute("CREATE TABLE edge (src INTEGER NOT NULL, dst INTEGER NOT NULL, PRIMARY KEY (src, dst))")
    cur.execute("CREATE TABLE bom (parent INTEGER NOT NULL, child INTEGER NOT NULL, qty INTEGER NOT NULL)")
    cur.executemany("INSERT INTO edge VALUES (?, ?)",
                    [(e["src"], e["dst"]) for e in uc6["graphEdges"]])
    cur.executemany("INSERT INTO bom VALUES (?, ?, ?)",
                    [(b["parent"], b["child"], b["qty"]) for b in uc6["bomEdges"]])

    tri_rows = cur.execute("""
        SELECT DISTINCT e1.src AS x, e1.dst AS y, e2.dst AS z
        FROM edge e1
        JOIN edge e2 ON e1.dst = e2.src
        JOIN edge e3 ON e2.dst = e3.src AND e3.dst = e1.src
        WHERE e1.src < e1.dst AND e1.dst < e2.dst
    """).fetchall()

    c4_rows = cur.execute("""
        SELECT DISTINCT e1.src AS a, e1.dst AS b, e2.dst AS c, e3.dst AS d
        FROM edge e1
        JOIN edge e2 ON e1.dst = e2.src
        JOIN edge e3 ON e2.dst = e3.src
        JOIN edge e4 ON e1.src = e4.src AND e4.dst = e2.dst
        JOIN edge e5 ON e1.src = e5.src AND e5.dst = e3.dst
        JOIN edge e6 ON e1.dst = e6.src AND e6.dst = e3.dst
        WHERE e1.src < e1.dst AND e1.dst < e2.dst AND e2.dst < e3.dst
    """).fetchall()

    diam_rows = cur.execute("""
        SELECT DISTINCT e1.src AS a, e1.dst AS b, e2.dst AS c, e3.dst AS d
        FROM edge e1
        JOIN edge e2 ON e1.src = e2.src
        JOIN edge e3 ON e1.dst = e3.src
        JOIN edge e4 ON e2.dst = e4.src AND e3.dst = e4.dst
        WHERE e1.dst < e2.dst
          AND e1.src <> e3.dst
          AND e1.src <> e1.dst
          AND e1.src <> e2.dst
          AND e1.dst <> e3.dst
          AND e2.dst <> e3.dst
    """).fetchall()

    reach_rows = cur.execute("""
        WITH RECURSIVE reach(src, dst) AS (
            SELECT parent, child FROM bom
            UNION
            SELECT r.src, b.child FROM reach r JOIN bom b ON r.dst = b.parent
        )
        SELECT src, dst FROM reach
    """).fetchall()

    con.close()
    return {
        "uc06_triangles": make_oracle_table("uc06_triangles", False,
            [["x", "int"], ["y", "int"], ["z", "int"]], [list(r) for r in tri_rows]),
        "uc06_4cliques": make_oracle_table("uc06_4cliques", False,
            [["a", "int"], ["b", "int"], ["c", "int"], ["d", "int"]], [list(r) for r in c4_rows]),
        "uc06_diamonds": make_oracle_table("uc06_diamonds", False,
            [["a", "int"], ["b", "int"], ["c", "int"], ["d", "int"]], [list(r) for r in diam_rows]),
        "uc06_reach": make_oracle_table("uc06_reach", False,
            [["src", "int"], ["dst", "int"]], [list(r) for r in reach_rows]),
    }


def compute_uc12a_sqlite(uc12a):
    con = sqlite3.connect(":memory:")
    cur = con.cursor()
    cur.execute("CREATE TABLE uc12a (id INTEGER PRIMARY KEY, bucket INTEGER, code TEXT, valReal REAL)")
    cur.executemany("INSERT INTO uc12a VALUES (?, ?, ?, ?)",
                    [(r["id"], r["bucket"], r["code"], r["valReal"]) for r in uc12a["dataset20k"]])
    rows = cur.execute("""
        SELECT bucket, COUNT(*) AS rowCount, SUM(valReal) AS totalVal
        FROM uc12a
        WHERE (id % 2) = 0
        GROUP BY bucket
    """).fetchall()
    con.close()
    return {
        "uc12a_roundtrip": make_oracle_table("uc12a_roundtrip", False,
            [["bucket", "int"], ["rowCount", "int"], ["totalVal", "real"]],
            [list(r) for r in rows]),
    }


def compute_uc12b_sqlite(db_path):
    con = sqlite3.connect(str(db_path))
    cur = con.cursor()

    push_rows = cur.execute("""
        SELECT d.region, COUNT(*) AS n_facts, SUM(f.amount * d.weight) AS total_amt
        FROM facts f
        JOIN dims d ON f.dim_id = d.dim_id
        WHERE d.dim_cat = 'Hardware' AND f.amount > 50.0
        GROUP BY d.region
        ORDER BY total_amt DESC, d.region ASC
        LIMIT 10
    """).fetchall()

    # Hybrid: SQLite join/filter + Python UDF (tag == "A" or round(amount) % 3 == 0)
    raw_joined = cur.execute("""
        SELECT d.region, f.amount, d.weight, f.tag
        FROM facts f
        JOIN dims d ON f.dim_id = d.dim_id
        WHERE d.dim_cat = 'Hardware' AND f.amount > 50.0
    """).fetchall()
    con.close()

    by_reg = {}
    for region, amount, weight, tag in raw_joined:
        if tag == "A" or (round(amount) % 3 == 0):
            cnt, tot = by_reg.get(region, (0, 0.0))
            by_reg[region] = (cnt + 1, tot + amount * weight)
    hyb_sorted = sorted(by_reg.items(), key=lambda kv: (-kv[1][1], kv[0]))[:10]
    hyb_rows = [[reg, cnt, tot] for reg, (cnt, tot) in hyb_sorted]

    return {
        "uc12b_pushdown": make_oracle_table("uc12b_pushdown", True,
            [["region", "string"], ["n_facts", "int"], ["total_amt", "real"]],
            [list(r) for r in push_rows]),
        "uc12b_hybrid": make_oracle_table("uc12b_hybrid", True,
            [["region", "string"], ["n_facts", "int"], ["total_amt", "real"]],
            hyb_rows),
    }


def main():
    if not ORACLE_INPUTS.exists():
        print(f"ERROR: missing {ORACLE_INPUTS}; run diff_export.sml first", file=sys.stderr)
        sys.exit(2)
    if not UC12B_DB.exists():
        print(f"ERROR: missing {UC12B_DB}; run diff_export.sml first", file=sys.stderr)
        sys.exit(2)

    inputs = json.loads(ORACLE_INPUTS.read_text(encoding="utf-8"))

    oracle_tables = {}
    oracle_tables.update(compute_uc1_sqlite(inputs["uc1"]))
    oracle_tables.update(compute_uc2_sqlite(inputs["uc2"]))
    oracle_tables.update(compute_uc4_numpy_scipy(inputs["uc4"]))
    oracle_tables.update(compute_uc5_numpy_scipy(inputs["uc5"]))
    oracle_tables.update(compute_uc6_sqlite(inputs["uc6"]))
    oracle_tables.update(compute_uc12a_sqlite(inputs["uc12a"]))
    oracle_tables.update(compute_uc12b_sqlite(UC12B_DB))

    results = []
    passed_count = 0
    failed_count = 0
    variant_summaries = {}

    for v in VARIANTS:
        pfile = PARITY_DIR / f"{v}_parity.json"
        if not pfile.exists():
            failed_count += len(oracle_tables)
            variant_summaries[v] = {"passed": 0, "failed": len(oracle_tables), "error": f"missing {pfile}"}
            continue
        vdata = json.loads(pfile.read_text(encoding="utf-8"))
        vtables = {t["workload"]: t for t in vdata["tables"]}
        v_pass = 0
        v_fail = 0
        v_max_err = 0.0
        v_notes = []
        for wname, otbl in oracle_tables.items():
            if wname not in vtables:
                ok, err, merr, mnote = False, f"missing workload {wname} in {v}_parity.json", 0.0, None
            else:
                ok, err, merr, mnote = compare_tables(otbl, vtables[wname])
            v_max_err = max(v_max_err, merr)
            if mnote:
                v_notes.append(f"{wname}: {mnote}")
            if ok:
                passed_count += 1
                v_pass += 1
            else:
                failed_count += 1
                v_fail += 1
            results.append({
                "variant": v.upper(),
                "workload": wname,
                "passed": ok,
                "nrows": len(otbl["rows"]),
                "maxRelErr": merr,
                "error": err,
                "metaNote": mnote,
            })
        variant_summaries[v.upper()] = {
            "passed": v_pass,
            "failed": v_fail,
            "total": len(oracle_tables),
            "maxRelErr": v_max_err,
            "skippedInParity": vdata.get("skipped") or [],
            "metaNotes": v_notes,
        }

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    report = {
        "versions": {
            "python": sys.version.split()[0],
            "sqlite3": sqlite3.sqlite_version,
            "numpy": np.__version__,
            "scipy": scipy.__version__,
        },
        "tolerances": {"relTol": REL_TOL, "absTol": ABS_TOL},
        "oracleWorkloads": list(oracle_tables.keys()),
        "totalComparisons": passed_count + failed_count,
        "passed": passed_count,
        "failed": failed_count,
        "variants": variant_summaries,
        "details": results,
    }
    (OUT_DIR / "diff_oracle_report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

    md = [
        "# Differential Oracle Verification Report (`M10`)",
        "",
        f"- **Python:** `{report['versions']['python']}`",
        f"- **sqlite3:** `{report['versions']['sqlite3']}`",
        f"- **numpy:** `{report['versions']['numpy']}`",
        f"- **scipy:** `{report['versions']['scipy']}`",
        f"- **Tolerances:** `relTol = {REL_TOL}`, `absTol = {ABS_TOL}`",
        f"- **Oracle Workloads Verified:** `{len(oracle_tables)}` (`{', '.join(oracle_tables.keys())}`)",
        f"- **Total Comparisons:** `{passed_count}/{passed_count + failed_count}` passed (`{failed_count}` failed)",
        "",
        "## Per-Variant Summary (`V1`–`V9`)",
        "",
        "| Variant | Passed | Total | Max Rel Error | Notes |",
        "|---|---:|---:|---:|---|",
    ]
    for v in VARIANTS:
        vu = v.upper()
        s = variant_summaries[vu]
        sk = s.get("skippedInParity", [])
        notes = []
        if sk:
            notes.append("; ".join(f"skipped `{x['workload']}` ({x['reason']})" for x in sk))
        if s.get("metaNotes"):
            notes.extend(s["metaNotes"])
        note = "; ".join(notes) if notes else "all parity workloads"
        md.append(f"| `{vu}` | {s['passed']} | {s['total']} | {s['maxRelErr']:.3e} | {note} |")

    failures = [r for r in results if not r["passed"]]
    meta_notes = [r for r in results if r.get("metaNote")]
    if meta_notes:
        md.extend(["", "## Schema Metadata Notes", ""])
        for r in meta_notes:
            md.append(f"- `{r['variant']}/{r['workload']}`: {r['metaNote']} (row data matches oracle 100%)")
    if failures:
        md.extend(["", "## Failures", ""])
        for f in failures:
            md.append(f"- `{f['variant']}/{f['workload']}`: {f['error']}")
    else:
        md.extend(["", "## Failures", "", f"None — 100% agreement across all {len(VARIANTS)} variants and all {len(oracle_tables)} oracle workloads."])

    (OUT_DIR / "diff_oracle_report.md").write_text("\n".join(md) + "\n", encoding="utf-8")

    print(
        f"Differential Oracle ({report['versions']['sqlite3']} / numpy {report['versions']['numpy']} / "
        f"scipy {report['versions']['scipy']}): {passed_count}/{passed_count + failed_count} passed, "
        f"{failed_count} failed"
    )
    for f in failures:
        print(f"  FAIL {f['variant']}/{f['workload']}: {f['error']}", file=sys.stderr)
    sys.exit(0 if failed_count == 0 else 1)


if __name__ == "__main__":
    main()
