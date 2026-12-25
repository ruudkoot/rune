# Recorded machines

What the reader of the machine (`runtime/topology.h`; docs/runtime.md, *The
machine*) is held to: 191 recordings in 2.3 MB, each a machine's files as
`bin/rune-topology --from FILE` reads them, with what has to come out of
them. `bin/rune-test run topology` runs them (`tests/runner/topology.sml`).

| Folder | Recordings | Made from |
|---|---|---|
| `sysfs` | 58 | the systems recorded for hwloc's tests: `tests/hwloc/linux` and `tests/hwloc/x86+linux` of its repository, and those of its release 2.15.0 that are not the same there |
| `xmls` | 60 | the machines of the hwloc project's collection of XML files, <https://gitlab.inria.fr/hwloc/hwloc-xmls>, as files that say the same |
| `cpuid` | 31 | the XML of `tests/hwloc/x86`, likewise |
| `xml` | 23 | the XML of `tests/hwloc/xml`, likewise |
| `cgroups` | 8 | `tests/hwloc/linux/allowed`: control groups with paths of thousands of characters, groups without files of their own, cpusets |
| `quota` | 10 | nothing: written for the quota by hand |
| `hand` | 1 | nothing: written by hand, for the classes of processors that are not alike |

A recording is a text file. A line `PATH<TAB>TEXT` is a file of the machine
and the whole of what is in it, with `\n`, `\t` and `\\` for a newline, a tab
and a backslash. `{0-3,8}` in a path stands for each of the numbers, and a
path that ends in `*` is a directory and the numbers that follow that name in
it. `affinity` is the affinity mask of the process. A file with no line is not
there. Of the systems that were recorded only the files the reader asks for
are kept.

The lines before those are what is expected:

* `#= LINE`: a line that `rune-topology --sets` prints of the recording;
* `#hwloc WHO...`: here begins what hwloc makes of the same files, in the
  readings named (`differences.txt` says what each is);
* `#: KIND SETS`: a line of that reading;
* `#` and a space: a remark.

The levels were worked out by another program than the one that is tested,
the study's before this reader (docs/plans/concurrent-runtime, E3).
`differences.txt` lists where the reader and hwloc differ and why.

To add a machine, run `rune-topology --record` on it, or with `--root DIR` on
a copy of its `/sys`, `/proc/self/cgroup` and `/proc/self/mounts` beneath DIR,
and put before what it prints the lines that are right for the machine.

hwloc is at commit f40043b0493469efda5163653cb147571087d30f and its collection
of XML files at 046d7619ed030c6290fcee2cf006a00fe6d6eb98. hwloc's licence is
`HWLOC-LICENSE`, and the recordings made from its tests are under it. The
collection has no licence file of its own; it is the same project's, and `xmls`
is taken to be under hwloc's licence too.
