---
Template: Symbol
Name: ArrayPart
Context: Wolfram`Arrays`
Paclet: Wolfram/Arrays
URI: Wolfram/Arrays/ref/ArrayPart
Keywords: [part, slicing, indexing, span, symbolic array, array container]
SeeAlso: [ArrayTranspose, ArrayContract, ArrayDimensions, ArrayName, ArrayMaterialize, ArraySymbolicQ, ArrayContainerQ, ArrayLazyQ]
RelatedGuides: [Arrays]
---

## Usage

<code>[ArrayPart]()[*a*, {$i_1$, $i_2$, ...}]</code> gives the part of the array container *a* at the given indices.

## Details & Options

- An index $i_k$ is a position, [All](), a [Span]() or a list of positions, and the indices address the levels as they do in [Part](): a position drops its level, and any other index keeps it.
- Explicit containers take parts through [Part](), so a [SparseArray]() slice stays a [SparseArray]() and a [QuantityArray]() slice keeps its wrapper.
- The part is the one of the array a container stands for. A row of a [Tabular]() is the list of its values, and an element of an [EventSeries]() is its value, where [Part]() gives a [TabularRow]() and the time beside the value.
- Symbolic containers are sliced structurally, with each index applied to the container's name: a [MatrixSymbol]() row becomes a [VectorSymbol]() with the indexed name, a [VectorSymbol]() element becomes a rank-0 [ArraySymbol](), and an [ArraySymbol]() slice drops the indexed level, becoming a [MatrixSymbol]() when rank 2 remains.
- Each level kept before an index is recorded on the name as an empty application, so a column of <code>[MatrixSymbol]()["M", {2, 3}]</code> is <code>[VectorSymbol]()["M"[][2], {2}]</code>.
- A [Span]() or a list of positions leaves the number of positions it selects as the dimension of its level. Over a symbolic dimension the length of a [Span]() is known only where both its ends are positive integers.
- In a list of symbolic containers the indices past the levels of the list are taken by its elements.
- A specification that names no part of a symbolic container, with an index too many or a position past the end, leaves the call unevaluated.
- For an atomic symbol registered in `$Assumptions` as an element of [Matrices]() or [Arrays](), the symbol itself is returned and its `$Assumptions` entry is re-registered in place with the sliced dimensions.
- A lazy container is sliced per scalar: a row of an unapplied [Function]() is an array of scalar [Function]() expressions, a row of an array-valued [Piecewise]() an array of scalar [Piecewise]() expressions, and a component of an array-valued [InterpolatingFunction]() application that component's own interpolation applied to the parameter; a component of the bare interpolating function is that interpolation unapplied.
- A slice that leaves rank 0 is a scalar expression of the container's parameters rather than a container.
- An empty index list gives *a* itself.

## Basic Examples

Take an element of an explicit array:

```wl
ArrayPart[{{1, 2}, {3, 4}}, {1, 2}]
```

<!-- => 2 -->

---

[All]() keeps a level, here extracting a column:

```wl
ArrayPart[{{1, 2}, {3, 4}}, {All, 2}]
```

<!-- => {2, 4} -->

---

A [Span]() and a list of positions keep their levels too:

```wl
ArrayPart[{{1, 2, 3}, {4, 5, 6}, {7, 8, 9}}, {2 ;; 3, {1, 3}}]
```

<!-- => {{4, 6}, {7, 9}} -->

---

A row of a symbolic matrix is a vector symbol with the indexed name:

```wl
ArrayPart[MatrixSymbol["M", {2, 3}], {1}]
```

<!-- => VectorSymbol["M"[1], 3, Reals] -->

## Scope

### Explicit containers

A [SparseArray]() slice stays sparse:

```wl
row = ArrayPart[SparseArray[{{0, 1}, {2, 0}}], {1}]
```

<!-- => a SparseArray summary box: rank 1, dimensions {2}, 1 stored element -->

Its elements are those of the first row:

```wl
Normal[row]
```

<!-- => {0, 1} -->

---

A [QuantityArray]() slice keeps its wrapper and units:

```wl
ArrayPart[QuantityArray[{{1., 2.}, {3., 4.}}, "Meters"], {1}]
```

<!-- => QuantityArray of {1., 2.} meters -->

---

A row of a [Tabular]() is the list of its values:

```wl
ArrayPart[Tabular[{{1., 2.}, {3., 4.}}], {2}]
```

<!-- => {3., 4.} -->

### Symbolic containers

A column of a symbolic matrix records the kept level as an empty application on the name:

```wl
ArrayPart[MatrixSymbol["M", {2, 3}], {All, 2}]
```

<!-- => VectorSymbol["M"[][2], 2, Reals] -->

---

An element of a symbolic vector is a rank-0 array symbol:

```wl
ArrayPart[VectorSymbol["v", 3], {2}]
```

<!-- => ArraySymbol["v"[2], {}] -->

---

A slice of a rank-3 array symbol is a matrix symbol:

```wl
ArrayPart[ArraySymbol["T", {2, 3, 4}], {1}]
```

<!-- => MatrixSymbol["T"[1], {3, 4}, Reals] -->

---

Successive indices chain on the name:

```wl
ArrayPart[MatrixSymbol["M", {2, 3}], {1, 2}]
```

<!-- => ArraySymbol["M"[1][2], {}, Reals] -->

---

The level kept in front stays in front of every later index:

```wl
ArrayPart[ArraySymbol["T", {2, 3, 4}], {All, 2, 3}]
```

<!-- => VectorSymbol["T"[][2][][3], 2, Reals] -->

---

A [Span]() keeps its level, with the number of positions it selects as the dimension:

```wl
ArrayPart[MatrixSymbol["M", {5, 3}], {2 ;; 4}]
```

<!-- => MatrixSymbol["M"[2 ;; 4], {3, 3}, Reals] -->

---

A dimension may be symbolic:

```wl
ArrayPart[MatrixSymbol["M", {n, m}], {All, 2}]
```

<!-- => VectorSymbol["M"[][2], n, Reals] -->

---

An assumption-registered symbol is returned as itself, with its registered dimensions sliced in place:

```wl
$Assumptions = {Element[symA, Matrices[{2, 2}]]};
ArrayPart[symA, {1}]
```

<!-- => symA -->

The `$Assumptions` entry now registers the sliced shape:

```wl
ArrayDimensions[symA]
```

<!-- => {2} -->

### Lazy containers

A row of an unapplied [Function]() is an array of scalar [Function]() expressions of the same parameter:

```wl
ArrayPart[Function[th, {{Cos[th], -Sin[th]}, {Sin[th], Cos[th]}}], {1}]
```

<!-- => {Function[th, Cos[th]], Function[th, -Sin[th]]} -->

---

A fully indexed slice of an array-valued [Piecewise]() is one scalar [Piecewise]() carrying the same condition:

```wl
ArrayPart[Piecewise[{{{{1., 2.}, {3., 4.}}, zz < 0}}, {{5., 6.}, {7., 8.}}], {1, 2}]
```

<!-- => Piecewise[{{2., zz < 0}}, 6.] -->

---

A component of an array-valued [InterpolatingFunction]() application is that component's own interpolation applied to the parameter:

```wl
if = NDSolveValue[{v'[t] == {{0, 1}, {-1, 0}} . v[t], v[0] == {1., 0.}}, v, {t, 0, 1}];
element = ArrayPart[if[tau], {1}]
```

<!-- => InterpolatingFunction[{{0., 1.}}, <>][tau], the first component -->

Substituting the parameter evaluates that component alone:

```wl
element /. tau -> 0.5
```

<!-- => 0.8775811345067771 -->

The corresponding component of the evaluated array agrees to interpolation accuracy:

```wl
if[0.5][[1]]
```

<!-- => 0.8775824340095093 -->

A component of the bare function is that component's interpolation unapplied:

```wl
bareComponent = ArrayPart[if, {1}]
```

<!-- => InterpolatingFunction[{{0., 1.}}, <>], the first component unapplied -->

Applying it evaluates that component alone:

```wl
bareComponent[0.5]
```

<!-- => 0.8775811345067771 -->

## Properties and Relations

An empty index list gives the container itself:

```wl
ArrayPart[{{1, 2}, {3, 4}}, {}]
```

<!-- => {{1, 2}, {3, 4}} -->

## Possible Issues

The length of a [Span]() that runs to the end of a symbolic dimension is not known, and the call is left unevaluated:

```wl
ArrayPart[MatrixSymbol["M", {n, m}], {2 ;;}]
```

<!-- => the call unchanged: ArrayPart[MatrixSymbol["M", {n, m}], {2 ;; All}] -->

---

Plain [Part]() indexes the inert expression of a lazy container rather than the array it stands for, giving its argument:

```wl
Part[if[tau], 1]
```

<!-- => tau -->

---

Slicing an assumption-registered symbol mutates `$Assumptions`: the symbol's registered dimensions change globally, affecting every later use of the symbol:

```wl
$Assumptions = {Element[symB, Matrices[{2, 2}]]};
ArrayPart[symB, {1}];
$Assumptions
```

<!-- => {Element[symB, Vectors[2, Complexes]]} -->
