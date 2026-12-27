---
Template: Symbol
Name: PadArray
Context: Wolfram`Arrays`
Paclet: Wolfram/Arrays
URI: Wolfram/Arrays/ref/PadArray
Keywords: [padding, array container, sparse array, numeric array]
SeeAlso: [ReshapeArray, ArrayVector, ArrayTranspose, ArrayDimensions, ArrayMaterialize, ArrayContainerQ]
RelatedGuides: [Arrays]
---

## Usage

<code>[PadArray]()[*a*, *spec*]</code> pads the array container *a* with zeros according to *spec*.

<code>[PadArray]()[*a*, *spec*, *padding*]</code> pads with the given *padding*.

## Details & Options

- *spec* uses the [ArrayPad]() forms: an integer *n* pads with *n* elements on every side at every level, and <code>{{$m_1$, $n_1$}, ...}</code> pads level $k$ with $m_k$ elements on the left and $n_k$ on the right.
- Explicit containers pad through [ArrayPad](), preserving the container where [ArrayPad]() does: a [SparseArray]() stays sparse, with the zero and explicit-padding forms alike.
- *padding* is an element or one of the rules of [ArrayPad](), such as `"Fixed"` or `"Periodic"`.
- A [NumericArray]() stays a [NumericArray]() of the same element type. Where that type cannot hold *padding*, the result has a type that can, and is a list if no type can.
- Wrapper containers, [QuantityArray]() included, pad their materialized data, losing the wrapper.
- A lazy container pads the arrays it stands for and stays lazy: the body of a [Function](), the branch values of a [Piecewise](), the value grid of an [InterpolatingFunction](). A lazy head with no such rebuild, such as a [ParametricFunction](), materializes first.
- [PadArray]() of a deferred array such as <code>[Inactive]()[[Transpose]()][...]</code> is itself a deferred array, which [ArrayMaterialize]() computes.
- Symbolic containers, and lists of them, are not padded; [PadArray]() stays unevaluated on them.

## Basic Examples

<!-- #| annotation: 26.07.26: Design review - Named PadArray because the natural name ArrayPad is a System symbol and paclet exports must not shadow built-in names, so the word order is reversed. Wrapper containers pad materialized data: ArrayPad on a QuantityArray would degrade to a mixed list of Quantity elements and plain padding, so every wrapper, QuantityArray included, pads its materialized data and drops the wrapper instead. -->

Pad a matrix with a border of zeros:

```wl
PadArray[{{1}}, 1]
```

<!-- => {{0, 0, 0}, {0, 1, 0}, {0, 0, 0}} -->

---

A [SparseArray]() stays sparse:

```wl
padded = PadArray[SparseArray[{{0, 1}, {2, 0}}], 1]
```

<!-- => a SparseArray summary box: rank 2, dimensions {4, 4}, 2 stored elements -->

The zero border surrounds the original elements:

```wl
Normal[padded]
```

<!-- => {{0, 0, 0, 0}, {0, 0, 1, 0}, {0, 2, 0, 0}, {0, 0, 0, 0}} -->

## Scope

Pad asymmetrically per level:

```wl
PadArray[{1, 2}, {{2, 0}}]
```

<!-- => {0, 0, 1, 2} -->

---

Pad with an explicit padding element:

```wl
PadArray[{1, 2}, {{1, 1}}, x]
```

<!-- => {x, 1, 2, x} -->

---

A [SparseArray]() stays sparse with an explicit padding value too:

```wl
Normal[PadArray[SparseArray[{{0, 1}, {2, 0}}], 1, 5]]
```

<!-- => {{5, 5, 5, 5}, {5, 0, 1, 5}, {5, 2, 0, 5}, {5, 5, 5, 5}} -->

---

A [NumericArray]() keeps its element type:

```wl
PadArray[NumericArray[{1, 2}, "Integer8"], {{0, 2}}]
```

<!-- => NumericArray summary box: Integer8, dimensions {4}; Normal gives {1, 2, 0, 0} -->

---

A [Function]() whose value is an array pads the array in its body:

```wl
PadArray[Function[t, {t, t^2}], 1]
```

<!-- => Function[t, {0, t, t^2, 0}] -->

## Possible Issues

A [QuantityArray]() pads its materialized magnitudes, so the units are dropped from the result:

```wl
PadArray[QuantityArray[{1., 2.}, "Meters"], {{0, 1}}]
```

<!-- => {1., 2., 0} -->

---

A padding outside the range of the element type of a [NumericArray]() changes the type:

```wl
PadArray[NumericArray[{100, 1}, "Integer8"], 1, 200]
```

<!-- => NumericArray summary box: UnsignedInteger8, dimensions {4}; Normal gives {200, 100, 1, 200} -->

---

Symbolic containers are not padded, so [PadArray]() stays unevaluated on them:

```wl
PadArray[MatrixSymbol["M", {2, 3}], 1]
```

<!-- => PadArray[MatrixSymbol["M", {2, 3}], 1] (unevaluated) -->
