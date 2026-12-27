---
Template: Symbol
Name: ReshapeArray
Context: Wolfram`Arrays`
Paclet: Wolfram/Arrays
URI: Wolfram/Arrays/ref/ReshapeArray
Keywords: [reshape, dimensions, array container, lazy array, padding]
SeeAlso: [PadArray, ArrayVector, ArrayTranspose, ArrayDimensions, ArrayMaterialize, ArrayPack, ArrayContainerQ]
RelatedGuides: [Arrays]
---

## Usage

<code>[ReshapeArray]()[*a*, *dims*]</code> reshapes the array container *a* to the given dimensions.

<code>[ReshapeArray]()[*a*, *dims*, *pad*]</code> pads with *pad* when the reshape needs more elements.

## Details & Options

- *dims* must be a list of non-negative integers.
- Explicit containers reshape through [ArrayReshape]() with its semantics: elements are taken in row-major order, excess elements are dropped, and missing elements are filled with 0 or with *pad*.
- *pad* is an element or one of the rules of [ArrayReshape](), such as `"Fixed"` or `"Periodic"`.
- The container is preserved wherever [ArrayReshape]() preserves it: a [SparseArray]() stays sparse and keeps its background, a packed array stays packed, and a [QuantityArray]() keeps its wrapper.
- A [NumericArray]() stays a [NumericArray]() of the same element type, also where elements are filled in. Where that type cannot hold *pad*, the result has a type that can, and is a list if no type can.
- The remaining wrapper containers ([Tabular](), [Dataset](), [EventSeries](), ...) reshape their materialized data, losing the wrapper.
- A lazy container reshapes the value array at every grid point and reinterpolates, staying lazy: an array-valued [InterpolatingFunction]() applied to a symbolic parameter gives another application, and the bare function gives another unapplied [InterpolatingFunction]().
- Symbolic containers, and lists of them, are not reshaped; [ReshapeArray]() stays unevaluated on them.

## Basic Examples

<!-- #| annotation: 26.07.26: Design review - Named ReshapeArray with the word order reversed: the natural name ArrayReshape is a System symbol, and paclet exports must not shadow built-in names. Same convention as PadArray vs ArrayPad. -->

Reshape a sparse matrix to a vector; the container is preserved:

```wl
reshaped = ReshapeArray[SparseArray[{{0, 1}, {2, 0}}], {4}]
```

<!-- => a SparseArray summary box: rank 1, dimensions {4}, 2 stored elements -->

The elements are taken in row-major order:

```wl
Normal[reshaped]
```

<!-- => {0, 1, 2, 0} -->

---

A third argument pads when the reshape needs more elements:

```wl
ReshapeArray[{1, 2, 3, 4}, {2, 3}, 0]
```

<!-- => {{1, 2, 3}, {4, 0, 0}} -->

## Scope

### Explicit containers

A packed vector reshapes to a matrix that is itself packed:

```wl
ReshapeArray[Developer`ToPackedArray[N @ {1, 2, 3, 4}], {2, 2}]
```

<!-- => {{1., 2.}, {3., 4.}} (packed Real array) -->

---

A [NumericArray]() keeps its container:

```wl
ReshapeArray[NumericArray[{{1., 0.}, {0., 2.}}], {4}]
```

<!-- => NumericArray summary box: Real64, dimensions {4} -->

Its element type stays where the reshape fills elements in:

```wl
ReshapeArray[NumericArray[{1, 2, 3}, "Integer8"], {2, 2}]
```

<!-- => NumericArray summary box: Integer8, dimensions {2, 2}; Normal gives {{1, 2}, {3, 0}} -->

---

Excess elements are dropped:

```wl
ReshapeArray[Range[6], {2, 2}]
```

<!-- => {{1, 2}, {3, 4}} -->

---

The padding element can be symbolic:

```wl
ReshapeArray[{1, 2}, {4}, x]
```

<!-- => {1, 2, x, x} -->

---

The padding can be a rule that takes elements from the array:

```wl
ReshapeArray[{1, 2, 3}, {5}, "Periodic"]
```

<!-- => {1, 2, 3, 1, 2} -->

### Wrapper containers

A [QuantityArray]() reshapes natively and keeps its wrapper:

```wl
ReshapeArray[QuantityArray[{{1., 2.}, {3., 4.}}, "Meters"], {4}]
```

<!-- => a QuantityArray summary box: dimensions {4}, unit meters -->

---

A [Tabular]() reshapes its materialized data:

```wl
ReshapeArray[Tabular[{{1., 2.}, {3., 4.}}], {4}]
```

<!-- => {1., 2., 3., 4.} -->

### Lazy containers

An array-valued [InterpolatingFunction]() applied to a symbolic parameter reshapes its value grid, giving another interpolating function applied to the parameter:

```wl
if = NDSolveValue[{m'[t] == {{0, 1}, {-1, 0}} . m[t], m[0] == {{1., 0.}, {0., 1.}}}, m, {t, 0, 1}];
reshaped = ReshapeArray[if[tau], {4}]
```

<!-- => InterpolatingFunction[{{0., 1.}}, ...][tau], now vector-valued of length 4 -->

The reshaped container is still lazy:

```wl
ArrayLazyQ[reshaped]
```

<!-- => True -->

Substituting the parameter reads the reshaped grid:

```wl
reshaped /. tau -> 0.5
```

<!-- => {0.8775811345067782, 0.4794247017603684, -0.4794247017603684, 0.8775811345067782} -->

Reshaping the evaluated array gives those values back to interpolation accuracy:

```wl
Flatten[if[0.5]]
```

<!-- => {0.8775824340095101, 0.4794254478921167, -0.4794254478921167, 0.8775824340095101} -->

---

The bare function reshapes its value grid the same way, giving another unapplied [InterpolatingFunction]():

```wl
ReshapeArray[if, {4}]
```

<!-- => InterpolatingFunction[{{0., 1.}}, "<>"] summary box, output a vector of length 4 -->

The reshaped function is a lazy container with the new shape:

```wl
ArrayDimensions[ReshapeArray[if, {4}]]
```

<!-- => {4} -->

## Possible Issues

Symbolic containers are not reshaped, so [ReshapeArray]() stays unevaluated on them:

```wl
ReshapeArray[MatrixSymbol["M", {2, 3}], {6}]
```

<!-- => ReshapeArray[MatrixSymbol["M", {2, 3}], {6}] (unevaluated) -->
