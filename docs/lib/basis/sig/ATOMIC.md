# signature ATOMIC

[The Standard ML Basis Library](../README.md) &rsaquo; Concurrency &rsaquo; **ATOMIC**

|  |  |
| --- | --- |
| Status | extension |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | 34 checks of 15 entries |
| Source | [lib/basis/atomic\_sig.sml](../../../../lib/basis/atomic_sig.sml) |

## Synopsis

```sml
signature ATOMIC
structure Atomic :> ATOMIC  (* extension *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Atomic`](../str/Atomic.md) | Cells whose every operation is one step, by the VM's primitives for them (docs/bytecode.md, Cells that fibers share): a cell is laid out as a `ref` and an array of them as an array, so that what the collector does with those it does with these, and what makes and measures those makes and measures these. The operations are primitives of their own, which the compiler keeps in their place (docs/ir.md, What fibers share). A ticket is the word a cell held. | [lib/basis/atomic.sml](../../../../lib/basis/atomic.sml) |

Cells whose every operation is one step, for a value that several fibers
read and write.

A read of a `ref` and a write that follows it are two steps: a fiber that
reads a counter, adds to it and writes it back loses what another fiber
added in between. An operation of this structure is one step, which no
operation of another fiber falls inside, and the operations on all these
cells, the elements of an [`Array`](#str-array) included, happen in one order that every
fiber agrees on. Of a `ref` and of an array that two fibers use at once a
program knows less: a read gives a value that some fiber wrote there, and
nothing is said of the order in which writes to two cells are seen.

These cells give the others an order. Whatever a fiber wrote before it
stored in one, to a `ref` or an array too, is seen by a fiber that has
read from the cell what was stored: a lock made of one guards the `ref`s
that it is held for, and a cell set to `true` when a result is ready lets
whoever reads `true` read the result.

An update of any other kind reads the cell for a [`ticket`](#val-ticket), works out the
new value of the ticket's, and stores it where the cell still holds what
the ticket is for, or begins again:

```sml
fun update (c, f) =
  let val k = ticket c
  in if compareAndSet (c, k, f (value k)) then () else update (c, f)
  end
```

A program that runs one fiber may use these cells too: to it they are
`ref` cells of another type.

> **Deviation** `ATOMIC/not-in-the-specification`. The specification says
> nothing of programs that do several things at once. This signature is
> Rune's alone, and a program that uses it is not a portable one.

## Interface

<pre>
signature ATOMIC =
sig
  type 'a <a href="#type-t">t</a>
  val <a href="#val-new">new</a> : 'a -&gt; 'a t
  val <a href="#val-get">get</a> : 'a t -&gt; 'a
  val <a href="#val-set">set</a> : 'a t * 'a -&gt; unit
  val <a href="#val-exchange">exchange</a> : 'a t * 'a -&gt; 'a
  type 'a <a href="#type-ticket">ticket</a>
  val <a href="#val-ticket">ticket</a> : 'a t -&gt; 'a ticket
  val <a href="#val-value">value</a> : 'a ticket -&gt; 'a
  val <a href="#val-compareandset">compareAndSet</a> : 'a t * 'a ticket * 'a -&gt; bool
  val <a href="#val-fetchadd">fetchAdd</a> : int t * int -&gt; int
  structure <a href="#str-array">Array</a> :
  sig
    type 'a <a href="#type-array.array">array</a>
    val <a href="#val-array.array">array</a> : int * 'a -&gt; 'a array
    val <a href="#val-array.length">length</a> : 'a array -&gt; int
    val <a href="#val-array.get">get</a> : 'a array * int -&gt; 'a
    val <a href="#val-array.set">set</a> : 'a array * int * 'a -&gt; unit
    val <a href="#val-array.exchange">exchange</a> : 'a array * int * 'a -&gt; 'a
    val <a href="#val-array.ticket">ticket</a> : 'a array * int -&gt; 'a ticket
    val <a href="#val-array.compareandset">compareAndSet</a> : 'a array * int * 'a ticket * 'a -&gt; bool
  end
end
</pre>

### <a name="type-t"></a>`t`

```sml
type 'a t
```

A cell that holds one value.

It is not a `ref`: [`!`](../sig/GENERAL.md#val-op-bang) and [`:=`](../sig/GENERAL.md#val-op-colon-eq) do not apply to it, so that no use of
it goes around the operations below, and it has no equality.

### <a name="val-new"></a>`new`

```sml
val new : 'a -> 'a t
```

`new x` is a new cell that holds `x`.

<details><summary>Tests (1)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*`

</details>

### <a name="val-get"></a>`get`

```sml
val get : 'a t -> 'a
```

`get c` is what `c` holds.

**Example** `get (new 1) = 1`

<details><summary>Tests (1)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*`

</details>

### <a name="val-set"></a>`set`

```sml
val set : 'a t * 'a -> unit
```

`set (c, x)` makes `c` hold `x`.

**Example** `let val c = new 1 in set (c, 2); get c end = 2`

<details><summary>Tests (1)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*`

</details>

### <a name="val-exchange"></a>`exchange`

```sml
val exchange : 'a t * 'a -> 'a
```

`exchange (c, x)` makes `c` hold `x`, and is what it held before.

**Example** `let val c = new 1 val old = exchange (c, 2) in (old, get c) end = (1, 2)`

<details><summary>Tests (2)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*` &middot; `young-in-old`

</details>

### <a name="type-ticket"></a>`ticket`

```sml
type 'a ticket
```

A ticket for what a cell held when it was read, by which
[`compareAndSet`](#val-compareandset) knows whether the cell holds it still.

The value itself does not say so. Two equal values may be one or two,
and which they are is no question a program can ask of a [`real`](../sig/REAL.md#val-fromint), a
tuple or a function ([`RUNTIME.same`](../sig/RUNTIME.md#val-same)): a real read from a cell and
compared with what the cell holds may be found another each time.

### <a name="val-ticket"></a>`ticket`

```sml
val ticket : 'a t -> 'a ticket
```

`ticket c` reads `c`, as [`get`](#val-get) does, and is a ticket for what it
held.

<details><summary>Tests (1)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*`

</details>

### <a name="val-value"></a>`value`

```sml
val value : 'a ticket -> 'a
```

`value k` is the value that `k` is a ticket for.

**Example** `value (ticket (new 1)) = 1`

<details><summary>Tests (1)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*`

</details>

### <a name="val-compareandset"></a>`compareAndSet`

```sml
val compareAndSet : 'a t * 'a ticket * 'a -> bool
```

`compareAndSet (c, k, x)` makes `c` hold `x` and is `true` where `c`
holds what `k` is a ticket for; else it changes nothing and is `false`.

It never fails without cause: where nothing was stored in `c` since
`ticket c` made `k`, it is `true`. The other way round a cell that was
changed, and changed back to the same value, may hold what `k` is a
ticket for again, so `true` does not say that nothing was stored.

**Example** `let val c = new 0.1 val k = ticket c in (compareAndSet (c, k, value k + 1.0), compareAndSet (c, k, 0.0)) end = (true, false)`

<details><summary>Tests (7)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*` &middot; `the-first-time-int` &middot; `the-first-time-real` &middot; `the-first-time-tuple` &middot; `the-value-of-the-updates` &middot; `changed-and-changed-back` &middot; `after-much-allocation`

</details>

### <a name="val-fetchadd"></a>`fetchAdd`

```sml
val fetchAdd : int t * int -> int
```

`fetchAdd (c, n)` adds `n` to the integer that `c` holds, and is what
`c` held before.

**Raises** [`Overflow`](../sig/GENERAL.md#exn-overflow) when the sum is no `int`; `c` then holds what it
did.

**Example** `let val c = new 5 val old = fetchAdd (c, ~2) in (old, get c) end = (5, 3)`

<details><summary>Tests (5)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `the-old-and-the-new` &middot; `nothing` &middot; `to-the-largest` &middot; `Overflow-*` (raises Overflow) &middot; `unchanged-by-Overflow-*`

</details>

### <a name="str-array"></a>`Array`

Arrays each of whose elements is such a cell, in the space of an
array.

#### <a name="type-array.array"></a>`array`

```sml
type 'a array
```

An array of cells. It is not an [`ARRAY.array`](../sig/ARRAY.md#val-array), and has no
equality.

#### <a name="val-array.array"></a>`array`

```sml
val array : int * 'a -> 'a array
```

`array (n, x)` is a new array of `n` cells that each hold `x`.

**Raises** [`Size`](../sig/GENERAL.md#exn-size) when `n` is negative or more than [`ARRAY.maxLen`](../sig/ARRAY.md#val-maxlen).

<details><summary>Tests (3)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*` &middot; `Size-negative` (raises Size) &middot; `Size-above-maxLen` (raises Size)

</details>

#### <a name="val-array.length"></a>`length`

```sml
val length : 'a array -> int
```

`length a` is the number of cells of `a`.

**Example** `length (array (3, ())) = 3`

<details><summary>Tests (1)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `of-some`

</details>

#### <a name="val-array.get"></a>`get`

```sml
val get : 'a array * int -> 'a
```

`get (a, i)` is what cell `i` of `a` holds; the first is cell 0.

**Raises** [`Subscript`](../sig/GENERAL.md#exn-subscript) when `a` has no cell `i`.

**Example** `get (array (3, #"x"), 2) = #"x"`

<details><summary>Tests (3)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*` &middot; `Subscript-*` (raises Subscript) &middot; `unchanged-by-Subscript`

</details>

#### <a name="val-array.set"></a>`set`

```sml
val set : 'a array * int * 'a -> unit
```

`set (a, i, x)` makes cell `i` of `a` hold `x`.

**Raises** [`Subscript`](../sig/GENERAL.md#exn-subscript) when `a` has no cell `i`.

<details><summary>Tests (2)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*` &middot; `Subscript-*` (raises Subscript)

</details>

#### <a name="val-array.exchange"></a>`exchange`

```sml
val exchange : 'a array * int * 'a -> 'a
```

`exchange (a, i, x)` makes cell `i` of `a` hold `x`, and is what it
held before.

**Raises** [`Subscript`](../sig/GENERAL.md#exn-subscript) when `a` has no cell `i`.

<details><summary>Tests (2)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*` &middot; `Subscript-*` (raises Subscript)

</details>

#### <a name="val-array.ticket"></a>`ticket`

```sml
val ticket : 'a array * int -> 'a ticket
```

`ticket (a, i)` reads cell `i` of `a`, and is a ticket for what it
held.

**Raises** [`Subscript`](../sig/GENERAL.md#exn-subscript) when `a` has no cell `i`.

<details><summary>Tests (2)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*` &middot; `Subscript-*` (raises Subscript)

</details>

#### <a name="val-array.compareandset"></a>`compareAndSet`

```sml
val compareAndSet : 'a array * int * 'a ticket * 'a -> bool
```

`compareAndSet (a, i, k, x)` makes cell `i` of `a` hold `x` and is
`true` where it holds what `k` is a ticket for; else it changes
nothing and is `false`.

**Raises** [`Subscript`](../sig/GENERAL.md#exn-subscript) when `a` has no cell `i`.

<details><summary>Tests (2)</summary>

For `Atomic`, in [tests/basis/atomic.sml](../../../../tests/basis/atomic.sml): `*` &middot; `Subscript-*` (raises Subscript)

</details>

## See also

[`ARRAY`](../sig/ARRAY.md), [`RUNTIME.maskInterrupt`](../sig/RUNTIME.md#val-maskinterrupt)

---

<sub>Generated by runedoc from lib/basis/atomic\_sig.sml; do not edit.</sub>
