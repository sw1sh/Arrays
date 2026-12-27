---
Template: Symbol
Name: ArrayIndexApply
Context: Wolfram`Arrays`
Paclet: Wolfram/Arrays
URI: Wolfram/Arrays/ref/ArrayIndexApply
Keywords: [index notation, elementwise, broadcasting, einx, vmap, block, softmax, target axis]
SeeAlso: [ArrayIndexReduce, ArrayIndexContract, ArrayIndexTransform, ArrayIndexPattern, ArrayIndexPlan, ArrayMap, MapThread]
RelatedGuides: [Arrays]
RelatedTutorials: [IndexNotation]
---

## Usage

<code>[ArrayIndexApply]()[*f*, *desc*, {*a*_1, *a*_2, ...}]</code> applies *f* to blocks of the array containers *a*_i, a block spanning the axes the index descriptor *desc* targets and every other axis naming where the block sits.

<code>[ArrayIndexApply]()[*f*, *desc*, *array*]</code> applies *f* to blocks of a single container.

<code>[ArrayIndexApply]()[*f*, *desc*, *arrays*, *bindings*]</code> takes axis sizes out of band from a list of rules.

<code>[ArrayIndexApply]()[*f*, *plan*, *arrays*]</code> reuses the axes and the sizes of a prepared [ArrayIndexPlan]().

## Details & Options

- A target marks an axis of the blocks: `[s]` in a string and `#s` in a list of shapes. The axes no target marks are the frame the blocks sit in, and *f* is called once for each position of the frame with one block from each operand.
- The block of an operand is an array whose levels are its targeted axes, in the order its shape writes them. A targeted composite gives a level for each of its factors. An operand with no targeted axis gives its entry.
- What *f* gives back is an array whose levels are the targeted axes the output keeps, in the order the output writes them. A targeted axis the output drops is one *f* removes, and a targeted axis only the output names is one *f* adds, its size given by a binding or an inline [Annotation]().
- A target marks the axis and not the occurrence, so one bracket is enough wherever else the axis is written.
- An operand that lacks an axis of the frame gives the same block at each of its positions, which is broadcasting by name.
- With no targeted axis *f* is applied elementwise, to one entry from each operand. A function that is [Listable]() is applied to the aligned arrays at once, which gives the same entries.
- With no output shape given the result has the shape of the operand, and for several operands it has the axes of all of them in the order they first occur.
- `"softmax"` in place of *f* gives the exponentials of the entries of each block divided by their sum, the largest entry taken out first so that none overflows. It takes one operand with at least one targeted axis, and an output that keeps every targeted axis.
- Apart from the blocks the descriptor is read as [ArrayIndexTransform]() reads it: a composite splits or merges, the output orders its axes, an axis only the output names is repeated, and an axis repeated within an input shape is read off the diagonal.
- A function reads elements. An unapplied [Function]() gives a [Function]() of the result, and one that inspects its blocks is called when the parameters have values; several of them share the parameters that have the same name. Any other lazy container is materialized first, and a symbolic one is declined. Two applications keep every tier: [Times]() with no targeted axis is a contraction, as [ArrayIndexContract]() writes it, and a function of one operand with no targeted axis is mapped by [ArrayMap]().
- A [SparseArray]() gives dense blocks. A function applied elementwise keeps it where [ArrayMap]() or the arithmetic of a [Listable]() function does.
- A function of a [QuantityArray]() is given the [Quantity]() entries, and entries of one unit that come back come back as a [QuantityArray]().
- The options are:

| Option | Settings |
|---|---|
| `"DefaultOutput"` | `"Identity"` (default), `"Contracted"` or `"Untargeted"` |
| `"Targeting"` | `Automatic` (default), `True`, `False` |

- With `"Targeting" -> False` target wrappers are ignored, and the application is elementwise. `"DefaultOutput"` and `"Targeting"` are read where a descriptor is compiled, as a *bindings* list is, so a prepared [ArrayIndexPattern]() or [ArrayIndexPlan]() carries what its own construction resolved and is declined all three. See [ArrayIndexPlan]().

## Basic Examples

<!-- #| annotation: 26.12.26: Design review - the function is the parameter, so a flip, a roll, a normalization and a broadcast sum are this one symbol with Reverse, RotateRight, an ordinary function and Plus. What a target means is the axis it marks and not the side it is on, which is what lets a block lose an axis, keep it or gain one with a single rule: the levels of what the function gives back are the targeted axes of the output. -->

Reverse each row, the bracket marking the axis the function is given:

```wl
ArrayIndexApply[Reverse, "b [s]", {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {{3, 5, 1}, {6, 2, 7}} -->

---

Add a vector to every row of a matrix, the operand that lacks `b` read again for each row:

```wl
ArrayIndexApply[Plus, "b d, d -> b d", {{{1, 5, 3}, {7, 2, 6}}, {10, 20, 30}}]
```

<!-- => {{11, 25, 33}, {17, 22, 36}} -->

---

Normalize each row to a probability distribution:

```wl
ArrayIndexApply["softmax", "b [s]", {{0., 0.}, {1000., 1000.}}]
```

<!-- => {{0.5, 0.5}, {0.5, 0.5}} -->

---

Multiply a batch of matrices by one matrix, each function call given two matrices:

```wl
ArrayIndexApply[Dot, "b [n] [m], [m] [k] -> b [n] [k]", {{{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}, {{0, 1}, {1, 0}}}]
```

<!-- => {{{2, 1}, {4, 3}}, {{6, 5}, {8, 7}}} -->

## Scope

### Elementwise functions

A function of two entries, called for each pair the output names:

```wl
ArrayIndexApply[f, "a, b -> a b", {{1, 2}, {3, 4}}]
```

<!-- => {{f[1, 3], f[1, 4]}, {f[2, 3], f[2, 4]}} -->

---

With no output shape given the result has the axes of both operands:

```wl
ArrayIndexApply[Subtract, "b d, d", {{{1, 5, 3}, {7, 2, 6}}, {1, 1, 1}}]
```

<!-- => {{0, 4, 2}, {6, 1, 5}} -->

---

Three operands, the first choosing between the other two:

```wl
ArrayIndexApply[If, "b d, b d, d -> b d", {{{True, False}, {False, True}}, {{1, 2}, {3, 4}}, {10, 20}}]
```

<!-- => {{1, 20}, {10, 4}} -->

---

A rank-0 operand is written as an empty shape:

```wl
ArrayIndexApply[Power, {{i_}, {}} :> {{i}}, {{1, 2, 3}, 2}]
```

<!-- => {1, 4, 9} -->

### Blocks

The block is an array over the targeted axes, in the order the shape writes them:

```wl
ArrayIndexApply[f, "b [s] [d] -> b", {{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}]
```

<!-- => {f[{{1, 2}, {3, 4}}], f[{{5, 6}, {7, 8}}]} -->

---

A block may lie along any axis:

```wl
ArrayIndexApply[f, "[s] b -> b", {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {f[{1, 7}], f[{5, 2}], f[{3, 6}]} -->

---

A function that removes the axis is given it and leaves it out of the output:

```wl
ArrayIndexApply[Norm, "b [d] -> b", {{3, 4}, {6, 8}}]
```

<!-- => {5, 10} -->

---

A function that adds an axis targets it in the output, with its size in a binding:

```wl
ArrayIndexApply[{Min[#], Max[#]} &, "b [d] -> b [k]", {{1, 5, 3}, {7, 2, 6}}, {"k" -> 2}]
```

<!-- => {{1, 5}, {2, 7}} -->

---

Two operands with different frames give a call for each pair of blocks:

```wl
ArrayIndexApply[Dot, "a [m], b [m] -> a b", {{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}]
```

<!-- => {{17, 23}, {39, 53}} -->

---

The output orders the frame and the block:

```wl
ArrayIndexApply[Reverse, "b [s] -> s b", {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {{3, 6}, {5, 2}, {1, 7}} -->

---

One factor of a composite is a block of its own, here reversed within each half of a vector:

```wl
ArrayIndexApply[Reverse, {{CircleTimes["h", #c]}}, Range[6], {"h" -> 2}]
```

<!-- => {3, 2, 1, 6, 5, 4} -->

### Containers

An elementwise function keeps a [SparseArray](), its background mapped with its entries:

```wl
squared = ArrayIndexApply[#^2 &, "i j", SparseArray[{{1, 1} -> 3}, {2, 2}]]
```

<!-- => a SparseArray summary box: rank 2, dimensions {2, 2}, 1 stored element -->

The stored element is squared:

```wl
Normal[squared]
```

<!-- => {{9, 0}, {0, 0}} -->

---

Quantities of one unit come back as a [QuantityArray]():

```wl
flipped = ArrayIndexApply[Reverse, "a [b]", QuantityArray[{{1, 2}, {3, 4}}, "Meters"]]
```

<!-- => a QuantityArray summary box: dimensions {2, 2}, unit meters -->

The magnitudes underneath are the reversed ones:

```wl
QuantityMagnitude[flipped]
```

<!-- => {{2, 1}, {4, 3}} -->

### Symbolic and lazy operands

A product of symbolic operands is the inert contraction that ties their shared axis:

```wl
ArrayIndexApply[Times, "i j, j -> i j", {MatrixSymbol["A", {2, 3}], {1, 2, 3}}]
```

<!-- => Transpose[Inactive[TensorContract][Inactive[TensorProduct][SymbolicDeltaProductArray[{3, 3, 3}, {{1, 2, 3}}], MatrixSymbol["A", {2, 3}], {1, 2, 3}], {{1, 5}, {2, 6}}], {2, 1}] -->

---

A function of one symbolic operand is applied to the container:

```wl
ArrayIndexApply[Exp, "i j", MatrixSymbol["A", {2, 3}]]
```

<!-- => E^MatrixSymbol["A", {2, 3}] -->

---

Beside an unapplied [Function]() the result is a function of its parameter:

```wl
ArrayIndexApply[Plus, "a, a", {Function[t, {Cos[t], 1}], {1, 2}}]
```

<!-- => Function[t, {1 + Cos[t], 3}] -->

---

A function that inspects its blocks is held until the parameter has a value:

```wl
sorted = ArrayIndexApply[Sort, "a [b]", Function[t, {{3, t}, {t, 1}}]]
```

<!-- => Function[t, ArrayIndexApply[Sort, "a [b]", {{3, t}, {t, 1}}]] -->

Applying the result sorts the values:

```wl
sorted[2]
```

<!-- => {{2, 3}, {1, 2}} -->

---

A function of the blocks of any other lazy container is evaluated on its materialized entries, which take a value at a point:

```wl
ArrayIndexApply[Total, "a [b] -> a", Piecewise[{{{{1, 2}, {3, 4}}, z < 0}}, {{5, 6}, {7, 8}}]] /. z -> 1
```

<!-- => {11, 15} -->

### The compile-once path

A prepared [ArrayIndexPlan]() stands in the descriptor position and saves the parse and the solve:

```wl
ArrayIndexApply[Reverse, ArrayIndexPlan["b [s] -> b s", {{2, 3}}], {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {{3, 5, 1}, {6, 2, 7}} -->

## Applications

Shift every row one place to the right:

```wl
ArrayIndexApply[RotateRight, "b [s]", {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {{3, 1, 5}, {6, 7, 2}} -->

---

Center and scale every row to mean 0 and variance 1:

```wl
ArrayIndexApply[(# - Mean[#])/Sqrt[Mean[(# - Mean[#])^2]] &, "b [s]", {{1, 3}, {2, 6}}]
```

<!-- => {{-1, 1}, {-1, 1}} -->

---

The distances between two sets of points, a call for each pair:

```wl
ArrayIndexApply[EuclideanDistance, "p [x], q [x] -> p q", {{{0, 0}, {3, 4}}, {{0, 0}, {0, 4}, {3, 0}}}]
```

<!-- => {{0, 4, 3}, {5, 3, 4}} -->

## Properties and Relations

With no targeted axis and no broadcasting an application is [MapThread]() over the axes:

```wl
ArrayIndexApply[f, "a b, a b", {{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}]
```

<!-- => {{f[1, 5], f[2, 6]}, {f[3, 7], f[4, 8]}} -->

---

[MapThread]() addresses them by level:

```wl
MapThread[f, {{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}, 2]
```

<!-- => {{f[1, 5], f[2, 6]}, {f[3, 7], f[4, 8]}} -->

---

[ArrayIndexReduce]() gives its function the flat list of a block's entries:

```wl
ArrayIndexReduce[f, "b [s] [d]", {{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}]
```

<!-- => {f[{1, 2, 3, 4}], f[{5, 6, 7, 8}]} -->

---

An application gives it the block with its own levels:

```wl
ArrayIndexApply[f, "b [s] [d] -> b", {{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}]
```

<!-- => {f[{{1, 2}, {3, 4}}], f[{{5, 6}, {7, 8}}]} -->

## Possible Issues

An axis the output drops that no target marks is declined, since nothing says how it is removed:

```wl
ArrayIndexApply[Total, "b s -> b", {{1, 2}, {3, 4}}]
```

<!-- => ArrayIndexApply::effect message naming the axis s, then ArrayIndexApply[Total, "b s -> b", {{1, 2}, {3, 4}}] unevaluated -->

---

A block that comes back with other dimensions than the output names is declined:

```wl
ArrayIndexApply[Rest, "b [s]", {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => ArrayIndexApply::shape message, then ArrayIndexApply[Rest, "b [s]", {{1, 5, 3}, {7, 2, 6}}] unevaluated -->

---

An axis the function adds is on no operand, so it needs a size:

```wl
ArrayIndexApply[{Min[#], Max[#]} &, "b [d] -> b [k]", {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => ArrayIndexPlan::unresolved message, then ArrayIndexApply[{Min[#1], Max[#1]} & , "b [d] -> b [k]", {{1, 5, 3}, {7, 2, 6}}] unevaluated -->

---

A symbolic container has no elements for a function of several operands other than [Times]():

```wl
ArrayIndexApply[Plus, "a b, b", {MatrixSymbol["A", {2, 3}], {1, 2, 3}}]
```

<!-- => ArrayIndexApply::tier message, then ArrayIndexApply[Plus, "a b, b", {MatrixSymbol["A", {2, 3}], {1, 2, 3}}] unevaluated -->

---

A targeted composite gives the function a level for each factor, so a function that acts on the first level alone, such as [Reverse](), leaves the second as it is:

```wl
ArrayIndexApply[Reverse, "[(h c)]", Range[6], {"h" -> 2}]
```

<!-- => {4, 5, 6, 1, 2, 3} -->
