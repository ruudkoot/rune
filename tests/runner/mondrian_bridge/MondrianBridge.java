import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStreamReader;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.DriverManager;
import java.util.ArrayList;
import java.util.List;
import java.util.Properties;

/**
 * On-demand Java bridge executing MDX queries against live Mondrian / olap4j
 * over a SQLite star-schema database (`jdbc:sqlite:`), emitting deterministic
 * TSV or JSON axes, member unique names (MUNs), and cell values for
 * differential verification in `bin/rune-external cubeconf` (`cube/mondrian-live-mdx`).
 *
 * Uses standard `java.sql.*` + reflection over `org.olap4j.*` and
 * `mondrian.olap4j.MondrianOlap4jDriver` so this file compiles cleanly with
 * `/usr/bin/javac` both standalone and against provisioned Mondrian JARs.
 */
public final class MondrianBridge {
    private MondrianBridge() {}

    private static String readUtf8(String path) throws IOException {
        File f = new File(path);
        StringBuilder sb = new StringBuilder();
        try (BufferedReader br = new BufferedReader(
                new InputStreamReader(new FileInputStream(f), StandardCharsets.UTF_8))) {
            char[] buf = new char[4096];
            int n;
            while ((n = br.read(buf)) >= 0) {
                sb.append(buf, 0, n);
            }
        }
        return sb.toString();
    }

    private static String escapeTsv(String s) {
        if (s == null) return "";
        StringBuilder sb = new StringBuilder(s.length());
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c == '\\') sb.append("\\\\");
            else if (c == '\t') sb.append("\\t");
            else if (c == '\n') sb.append("\\n");
            else if (c == '\r') sb.append("\\r");
            else sb.append(c);
        }
        return sb.toString();
    }

    private static String escapeJson(String s) {
        if (s == null) return "null";
        StringBuilder sb = new StringBuilder(s.length() + 4);
        sb.append('"');
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            switch (c) {
                case '"': sb.append("\\\""); break;
                case '\\': sb.append("\\\\"); break;
                case '\b': sb.append("\\b"); break;
                case '\f': sb.append("\\f"); break;
                case '\n': sb.append("\\n"); break;
                case '\r': sb.append("\\r"); break;
                case '\t': sb.append("\\t"); break;
                default:
                    if (c < 0x20) {
                        sb.append(String.format("\\u%04x", (int) c));
                    } else {
                        sb.append(c);
                    }
            }
        }
        sb.append('"');
        return sb.toString();
    }

    private static Object invokeNoArg(Object target, String name) throws Exception {
        Method m = target.getClass().getMethod(name);
        return m.invoke(target);
    }

    private static void emitTsv(Object cellSet) throws Exception {
        @SuppressWarnings("unchecked")
        List<Object> axes = (List<Object>) invokeNoArg(cellSet, "getAxes");
        int[] dims = new int[axes.size()];

        for (int axIdx = 0; axIdx < axes.size(); axIdx++) {
            Object axis = axes.get(axIdx);
            @SuppressWarnings("unchecked")
            List<Object> positions = (List<Object>) invokeNoArg(axis, "getPositions");
            dims[axIdx] = positions.size();
            for (int posIdx = 0; posIdx < positions.size(); posIdx++) {
                Object pos = positions.get(posIdx);
                @SuppressWarnings("unchecked")
                List<Object> members = (List<Object>) invokeNoArg(pos, "getMembers");
                StringBuilder muns = new StringBuilder();
                for (int j = 0; j < members.size(); j++) {
                    if (j > 0) muns.append('|');
                    Object mem = members.get(j);
                    String uname = String.valueOf(invokeNoArg(mem, "getUniqueName"));
                    muns.append(escapeTsv(uname));
                }
                System.out.println("AXIS\t" + axIdx + "\t" + posIdx + "\t" + muns);
            }
        }

        Method getCellList = cellSet.getClass().getMethod("getCell", List.class);
        int totalCells = 1;
        for (int d : dims) totalCells *= d;
        if (axes.isEmpty()) totalCells = 1;

        for (int ord = 0; ord < totalCells; ord++) {
            List<Integer> coords = new ArrayList<>(dims.length);
            int rem = ord;
            for (int d : dims) {
                int c = d == 0 ? 0 : (rem % d);
                if (d > 0) rem /= d;
                coords.add(c);
            }
            Object cell = getCellList.invoke(cellSet, coords);
            boolean isNull = Boolean.TRUE.equals(invokeNoArg(cell, "isNull"));
            boolean isError = Boolean.TRUE.equals(invokeNoArg(cell, "isError"));
            Object rawVal = invokeNoArg(cell, "getValue");
            String fmtVal = String.valueOf(invokeNoArg(cell, "getFormattedValue"));

            StringBuilder coordStr = new StringBuilder();
            for (int i = 0; i < coords.size(); i++) {
                if (i > 0) coordStr.append(',');
                coordStr.append(coords.get(i));
            }
            System.out.println(
                "CELL\t" + ord
                + "\t" + coordStr
                + "\t" + isNull
                + "\t" + isError
                + "\t" + escapeTsv(rawVal == null ? "" : String.valueOf(rawVal))
                + "\t" + escapeTsv(fmtVal));
        }
    }

    private static void emitJson(Object cellSet) throws Exception {
        @SuppressWarnings("unchecked")
        List<Object> axes = (List<Object>) invokeNoArg(cellSet, "getAxes");
        int[] dims = new int[axes.size()];

        StringBuilder sb = new StringBuilder();
        sb.append("{\"axes\":[");
        for (int axIdx = 0; axIdx < axes.size(); axIdx++) {
            if (axIdx > 0) sb.append(',');
            Object axis = axes.get(axIdx);
            @SuppressWarnings("unchecked")
            List<Object> positions = (List<Object>) invokeNoArg(axis, "getPositions");
            dims[axIdx] = positions.size();
            sb.append("{\"axis\":").append(axIdx).append(",\"positions\":[");
            for (int posIdx = 0; posIdx < positions.size(); posIdx++) {
                if (posIdx > 0) sb.append(',');
                Object pos = positions.get(posIdx);
                @SuppressWarnings("unchecked")
                List<Object> members = (List<Object>) invokeNoArg(pos, "getMembers");
                sb.append('[');
                for (int j = 0; j < members.size(); j++) {
                    if (j > 0) sb.append(',');
                    Object mem = members.get(j);
                    String uname = String.valueOf(invokeNoArg(mem, "getUniqueName"));
                    sb.append(escapeJson(uname));
                }
                sb.append(']');
            }
            sb.append("]}");
        }
        sb.append("],\"cells\":[");

        Method getCellList = cellSet.getClass().getMethod("getCell", List.class);
        int totalCells = 1;
        for (int d : dims) totalCells *= d;
        if (axes.isEmpty()) totalCells = 1;

        for (int ord = 0; ord < totalCells; ord++) {
            if (ord > 0) sb.append(',');
            List<Integer> coords = new ArrayList<>(dims.length);
            int rem = ord;
            for (int d : dims) {
                int c = d == 0 ? 0 : (rem % d);
                if (d > 0) rem /= d;
                coords.add(c);
            }
            Object cell = getCellList.invoke(cellSet, coords);
            boolean isNull = Boolean.TRUE.equals(invokeNoArg(cell, "isNull"));
            boolean isError = Boolean.TRUE.equals(invokeNoArg(cell, "isError"));
            Object rawVal = invokeNoArg(cell, "getValue");
            String fmtVal = String.valueOf(invokeNoArg(cell, "getFormattedValue"));
            sb.append("{\"ordinal\":").append(ord)
              .append(",\"isNull\":").append(isNull)
              .append(",\"isError\":").append(isError)
              .append(",\"value\":").append(rawVal == null ? "null" : escapeJson(String.valueOf(rawVal)))
              .append(",\"formatted\":").append(escapeJson(fmtVal))
              .append('}');
        }
        sb.append("]}");
        System.out.println(sb);
    }

    private static void usage() {
        System.err.println(
            "Usage: MondrianBridge --schema <schema.xml> --db <db.sqlite> (--mdx <query.mdx> | --query <mdx>) [--format tsv|json] | --self-test");
    }

    public static void main(String[] args) throws Exception {
        String schemaPath = null;
        String dbPath = null;
        String mdxPath = null;
        String queryInline = null;
        String format = "tsv";
        boolean selfTest = false;

        for (int i = 0; i < args.length; i++) {
            String a = args[i];
            if ("--schema".equals(a) && i + 1 < args.length) {
                schemaPath = args[++i];
            } else if ("--db".equals(a) && i + 1 < args.length) {
                dbPath = args[++i];
            } else if ("--mdx".equals(a) && i + 1 < args.length) {
                mdxPath = args[++i];
            } else if ("--query".equals(a) && i + 1 < args.length) {
                queryInline = args[++i];
            } else if ("--format".equals(a) && i + 1 < args.length) {
                format = args[++i].toLowerCase();
            } else if ("--self-test".equals(a)) {
                selfTest = true;
            } else if ("--help".equals(a) || "-h".equals(a)) {
                usage();
                return;
            } else {
                System.err.println("Unknown or incomplete argument: " + a);
                usage();
                System.exit(2);
            }
        }

        if (selfTest) {
            String tsvSample = escapeTsv("a\tb\nc\\d");
            String jsonSample = escapeJson("a\"b\\c\n");
            if (!"a\\tb\\nc\\\\d".equals(tsvSample) || !"\"a\\\"b\\\\c\\n\"".equals(jsonSample)) {
                System.err.println("Self-test escaping failure");
                System.exit(1);
            }
            System.out.println("SELF_TEST_OK");
            return;
        }

        if (schemaPath == null || dbPath == null || (mdxPath == null && queryInline == null)) {
            usage();
            System.exit(2);
        }

        String mdx = queryInline != null ? queryInline : readUtf8(mdxPath);
        String schemaUri = new File(schemaPath).getAbsoluteFile().toURI().toString();
        String dbAbs = new File(dbPath).getAbsolutePath();

        Class.forName("org.sqlite.JDBC");
        Class.forName("mondrian.olap4j.MondrianOlap4jDriver");
        Class<?> olapConnClass = Class.forName("org.olap4j.OlapConnection");

        String jdbcUrl = "jdbc:mondrian:Jdbc=jdbc:sqlite:" + dbAbs
                + ";Catalog=" + schemaUri
                + ";JdbcDrivers=org.sqlite.JDBC";

        Properties props = new Properties();
        props.setProperty("Jdbc", "jdbc:sqlite:" + dbAbs);
        props.setProperty("Catalog", schemaUri);
        props.setProperty("JdbcDrivers", "org.sqlite.JDBC");

        try (Connection conn = DriverManager.getConnection(jdbcUrl, props)) {
            Object olapConn = conn.unwrap(olapConnClass);
            Object stmt = invokeNoArg(olapConn, "createStatement");
            try {
                Method exec = stmt.getClass().getMethod("executeOlapQuery", String.class);
                Object cellSet = exec.invoke(stmt, mdx);
                if ("json".equals(format)) {
                    emitJson(cellSet);
                } else {
                    emitTsv(cellSet);
                }
            } catch (InvocationTargetException ite) {
                Throwable cause = ite.getCause() != null ? ite.getCause() : ite;
                System.err.println("Mondrian MDX error: " + cause.getMessage());
                cause.printStackTrace(System.err);
                System.exit(1);
            } finally {
                try {
                    Method closeStmt = stmt.getClass().getMethod("close");
                    closeStmt.invoke(stmt);
                } catch (Exception ignored) {
                }
            }
        }
    }
}
