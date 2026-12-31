# structure OS.FileSys

[The Standard ML Basis Library](../README.md) &rsaquo; The operating system &rsaquo; [Structures](../structures.md) &rsaquo; **OS.FileSys**

|  |  |
| --- | --- |
| Signature | [`OS_FILE_SYS`](../sig/OS_FILE_SYS.md) |
| Status | required |
| Members | 26 |
| Tests | 188 checks |
| Source | [lib/basis/os.sml](../../../../lib/basis/os.sml) |

## Synopsis

```sml
structure OS.FileSys : OS_FILE_SYS
```

OS.FileSys: directories and the files in them: reading a directory, the
attributes of a file, and changing them.

## Members

What each means is on [`OS_FILE_SYS`](../sig/OS_FILE_SYS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`access_mode`](../sig/OS_FILE_SYS.md#type-access_mode) | `A_READ` &#124; `A_WRITE` &#124; `A_EXEC` |
| type | [`dirstream`](../sig/OS_FILE_SYS.md#type-dirstream) | `RuneFileSys.dirstream` |
| type | [`file_id`](../sig/OS_FILE_SYS.md#type-file_id) | *a type of its own* |
| val | [`access`](../sig/OS_FILE_SYS.md#val-access) | `string * RuneFileSys.access_mode list -> bool` |
| val | [`chDir`](../sig/OS_FILE_SYS.md#val-chdir) | `string -> unit` |
| val | [`closeDir`](../sig/OS_FILE_SYS.md#val-closedir) | `RuneFileSys.dirstream -> unit` |
| val | [`compare`](../sig/OS_FILE_SYS.md#val-compare) | `file_id * file_id -> order` |
| val | [`fileId`](../sig/OS_FILE_SYS.md#val-fileid) | `string -> file_id` |
| val | [`fileSize`](../sig/OS_FILE_SYS.md#val-filesize) | `string -> Position.int` |
| val | [`fullPath`](../sig/OS_FILE_SYS.md#val-fullpath) | `string -> string` |
| val | [`getDir`](../sig/OS_FILE_SYS.md#val-getdir) | `unit -> string` |
| val | [`hash`](../sig/OS_FILE_SYS.md#val-hash) | `file_id -> word` |
| val | [`isDir`](../sig/OS_FILE_SYS.md#val-isdir) | `string -> bool` |
| val | [`isLink`](../sig/OS_FILE_SYS.md#val-islink) | `string -> bool` |
| val | [`mkDir`](../sig/OS_FILE_SYS.md#val-mkdir) | `string -> unit` |
| val | [`modTime`](../sig/OS_FILE_SYS.md#val-modtime) | `string -> Time.time` |
| val | [`openDir`](../sig/OS_FILE_SYS.md#val-opendir) | `string -> RuneFileSys.dirstream` |
| val | [`readDir`](../sig/OS_FILE_SYS.md#val-readdir) | `RuneFileSys.dirstream -> string option` |
| val | [`readLink`](../sig/OS_FILE_SYS.md#val-readlink) | `string -> string` |
| val | [`realPath`](../sig/OS_FILE_SYS.md#val-realpath) | `string -> string` |
| val | [`remove`](../sig/OS_FILE_SYS.md#val-remove) | `string -> unit` |
| val | [`rename`](../sig/OS_FILE_SYS.md#val-rename) | `{new : string, old : string} -> unit` |
| val | [`rewindDir`](../sig/OS_FILE_SYS.md#val-rewinddir) | `RuneFileSys.dirstream -> unit` |
| val | [`rmDir`](../sig/OS_FILE_SYS.md#val-rmdir) | `string -> unit` |
| val | [`setTime`](../sig/OS_FILE_SYS.md#val-settime) | `string * Time.time option -> unit` |
| val | [`tmpName`](../sig/OS_FILE_SYS.md#val-tmpname) | `unit -> string` |

## Notes

### 

> **Implementation** `OS.FileSys/errors-are-SysErr`. Every failure raises
> [`OS.SysErr`](../sig/OS.md#exn-syserr) carrying the reason the system gave; no operation here has an
> exception of its own.

> **Implementation** `OS.FileSys/no-name-has-a-NUL`. The system's names end at
> a NUL, so that no file has one in its name. A path that has one raises
> [`OS.SysErr`](../sig/OS.md#exn-syserr) with `inval`, and nothing is done; so does every other name
> that a program gives the system: a file to open, a command and its
> arguments, an environment, the address of a socket.

### access

> **Implementation** `OS.FileSys.access/depends-on-the-process`. Whether a
> file counts as executable is the system's affair, and a privileged
> process may read and write whatever the permission bits say, so the
> suite's checks of the bits hold only for an ordinary process.

### hash

> **Implementation** `OS.FileSys.hash/device-and-inode`. It is the device
> number times 65599 plus the inode number, in wrapping word arithmetic.
> "Well distributed modulo 2^n" is checked only as far as a test can: the
> same file hashes the same, and sixteen new files do not all have one
> hash. The lowest bit of this hash is the parity of the device added to
> the inode, so a filesystem that allocates one parity leaves it unchanged.

### mkDir

> **Implementation** `OS.FileSys.mkDir/mode`. The directory gets every
> permission that the mask of the process leaves, as [`Posix.FileSys.mkdir`](../sig/POSIX_FILE_SYS.md#val-mkdir)
> with the mode 0777 would give it.

### modTime

> **Implementation** `OS.FileSys.modTime/whole-seconds`. The VM passes on
> the whole seconds of the time that the file system keeps, so the time
> has no fraction.

> **Reading** `OS.FileSys.modTime/below-zero`. The time of a file from before
> 1970 is less than [`Time.zeroTime`](../sig/TIME.md#val-zerotime).

### readDir

> **Reading** `OS.FileSys.readDir/empty-stays-empty`. Once the stream is
> spent it stays spent: [`readDir`](../sig/OS_FILE_SYS.md#val-readdir) keeps giving `NONE` however often it is
> called, until [`rewindDir`](../sig/OS_FILE_SYS.md#val-rewinddir).

### setTime

> **Implementation** `OS.FileSys.setTime/what-a-check-can-assume`. The range
> of a [`Time.time`](../sig/TIME.md#type-time) is the implementation's, so the suite builds the times
> it sets inside the checks; and because the file system may keep whole
> seconds only, "now" is checked with a second of slack either way.

<details><summary>Other implementations (1)</summary>

- **Poly/ML** &mdash; another reading of the specification: modTime raises Time for a file from before 1970 (OS.FileSys.modTime/below-zero)

</details>

---

<sub>Generated by runedoc from lib/basis/os.sml; do not edit.</sub>
