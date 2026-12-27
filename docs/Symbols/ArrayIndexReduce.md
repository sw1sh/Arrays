---
Template: Symbol
Name: ArrayIndexReduce
Context: Wolfram`Arrays`
Paclet: Wolfram/Arrays
URI: Wolfram/Arrays/ref/ArrayIndexReduce
Keywords: [index notation, reduction, einx, mean, maximum, variance, logsumexp, target axis]
SeeAlso: [ArrayIndexApply, ArrayIndexContract, ArrayIndexTransform, ArrayIndexPattern, ArrayIndexPlan, ArrayMap, ArrayReduce]
RelatedGuides: [Arrays]
RelatedTutorials: [IndexNotation]
---

## Usage

<code>[ArrayIndexReduce]()[*f*, *desc*, *array*]</code> reduces the axes of *array* that the index descriptor *desc* drops, giving the value of *f* on each block of entries they span.

<code>[ArrayIndexReduce]()["*name*", *desc*, *array*]</code> uses the named reduction *name*.

<code>[ArrayIndexReduce]()[*f*, *desc*, *array*, *bindings*]</code> takes axis sizes out of band from a list of rules.

<code>[ArrayIndexReduce]()[*f*, *plan*, *array*]</code> reuses the axes and the sizes of a prepared [ArrayIndexPlan]().

## Details & Options

- The axes the output keeps index the result, and the axes it drops span one block of entries for each of its positions. *f* is applied to the list of a block's entries, as it is by [ArrayReduce](), the reduced axes varying in the order the input shape writes them, so one function reduces any number of axes at once.
- *desc* is a descriptor in the einx identifier dialect (`"b [s] d"`), in the classic einsum dialect (`"bsd->bd"`), or in the Wolfram list-of-shapes dialect (`{{b_, #s, d_}}`), and an [ArrayIndexPattern]() or an [ArrayIndexPlan]() may stand in its place.
- A target marks a reduced axis: `[s]` in a string and `#s` in a list of shapes. With no output shape given the output is the input shape without its targeted axes, so `"b [s] d"` and `"b s d -> b d"` name the same reduction. A target on a composite marks all of its factors, and a target on one factor leaves the others in place.
- The named reductions are:

| Name | Value for a block |
|---|---|
| `"sum"` | the sum of the entries |
| `"mean"` | the mean of the entries |
| `"max"`, `"min"` | the largest and the smallest entry |
| `"prod"` | the product of the entries |
| `"var"`, `"std"` | the population variance and its square root, the divisor being the number of entries |
| `"count_nonzero"` | the number of entries that are [True]() or a nonzero number |
| `"any"`, `"all"` | [True]() when some entry, or every entry, is [True]() or a nonzero number |
| `"logsumexp"` | the logarithm of the sum of the exponentials of the entries |

- `"logsumexp"` takes the largest entry out of the exponentials before summing them, so entries whose own exponentials overflow have a finite value.
- Apart from the reduction the descriptor is read as [ArrayIndexTransform]() reads it: a composite splits or merges, the output orders the axes it keeps, an axis only the output names is repeated, and an axis repeated within the input shape is read off the diagonal.
- `"sum"` and `"mean"` are contractions and keep the tier of their operand: a symbolic container gives an inert contraction that [ArrayMaterialize]() computes once its symbols have values, and a lazy container stays lazy where its head can rebuild. [Total]() and [Mean]() given as functions are the same two reductions.
- Every other reduction reads the entries. An unapplied [Function]() gives a [Function]() of the result, and a reduction that inspects its entries is made when the parameters have values. Any other lazy container is materialized first, and the reduction is given expressions; a symbolic container has no entries, and is declined.
- A [SparseArray]() is reduced with its background counted. `"sum"` and `"mean"` give a [SparseArray]() and every other reduction a dense array.
- A [QuantityArray]() is reduced by name on its magnitudes, and its unit goes back raised to the power the reduction scales by: `"var"` squares it, `"prod"` raises it to the size of the block, and `"count_nonzero"`, `"any"` and `"all"` drop it. Any other function is given the [Quantity]() entries themselves.
- The options are:

| Option | Settings |
|---|---|
| `"DefaultOutput"` | `"Untargeted"` (default), `"Contracted"` or `"Identity"` |
| `"Targeting"` | `Automatic` (default), `True`, `False` |

- With `"Targeting" -> Automatic` a descriptor that targets an axis targets every axis it reduces; with `True` every reduced axis carries a target; with `False` target wrappers are ignored, and the output alone says what is reduced.
- `"DefaultOutput"` and `"Targeting"` are read where a descriptor is compiled, as a *bindings* list is, so a prepared [ArrayIndexPattern]() or [ArrayIndexPlan]() carries what its own construction resolved and is declined all three. See [ArrayIndexPlan]().

## Basic Examples

<!-- #| annotation: 26.12.26: Design review - the operation is a parameter and not a name, so a reduction is one symbol taking any function of a list, and a string is kept only for the reductions whose straightforward form is not the one to run. The function is given a flat list rather than the block as an array, which is what makes Total, Max and Median reduce two axes as they reduce one; ArrayIndexApply is the operation whose function sees the block's own shape. -->

Reduce each row of a matrix to its largest entry, the bracket marking the axis that goes:

```wl
ArrayIndexReduce["max", "b [s]", {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {5, 7} -->

---

An output shape without the axis names the same reduction:

```wl
ArrayIndexReduce["max", "b s -> b", {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {5, 7} -->

---

Any function of a list is a reduction, here the range of each column:

```wl
ArrayIndexReduce[Max[#] - Min[#] &, "[b] s", {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {6, 3, 3} -->

---

Two targeted axes are reduced together:

```wl
ArrayIndexReduce["mean", "a [b] [c]", {{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}]
```

<!-- => {5/2, 13/2} -->

## Scope

### Named reductions

The population variance, whose divisor is the number of entries:

```wl
ArrayIndexReduce["var", "b [s]", {{1, 2, 3, 4}, {5, 5, 5, 5}}]
```

<!-- => {5/4, 0} -->

---

The logarithm of a sum of exponentials that would each overflow:

```wl
ArrayIndexReduce["logsumexp", "[a]", {1000., 1000.}]
```

<!-- => 1000.6931471805599 -->

---

Over exact entries it stays exact:

```wl
ArrayIndexReduce["logsumexp", "[a]", {0, 1, 2}]
```

<!-- => 2 + Log[1 + E^(-2) + E^(-1)] -->

---

The number of nonzero entries in each row:

```wl
ArrayIndexReduce["count_nonzero", "a [b]", {{0, 3, 0}, {1, 2, 0}}]
```

<!-- => {1, 2} -->

---

Whether each row has a true entry:

```wl
ArrayIndexReduce["any", "a [b]", {{True, False}, {False, False}}]
```

<!-- => {True, False} -->

### What a function is given

A function gets the list of a block's entries, the reduced axes varying in the order the input shape writes them:

```wl
ArrayIndexReduce[f, "a [b] c [d]", Array[Subscript[x, ##] &, {1, 2, 1, 2}]]
```

<!-- => {{f[{Subscript[x, 1, 1, 1, 1], Subscript[x, 1, 1, 1, 2], Subscript[x, 1, 2, 1, 1], Subscript[x, 1, 2, 1, 2]}]}} -->

---

An output that keeps every axis reduces blocks of one entry:

```wl
ArrayIndexReduce[f, "a b -> a b", {{1, 2}}]
```

<!-- => {{f[{1}], f[{2}]}} -->

### Descriptors

The list-of-shapes dialect marks the reduced axis with a [Slot]() carrying its name:

```wl
ArrayIndexReduce["max", {{b_, #s}}, {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {5, 7} -->

---

A composite on the input side is split first, and one of its factors is reduced:

```wl
ArrayIndexReduce["max", "a (b c) -> a b", {{1, 2, 3, 4}, {5, 6, 7, 8}}, {"b" -> 2}]
```

<!-- => {{2, 4}, {6, 8}} -->

---

The output orders the axes it keeps:

```wl
ArrayIndexReduce["sum", "a [b] c -> c a", {{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}]
```

<!-- => {{4, 12}, {6, 14}} -->

---

An axis repeated within the input shape is reduced over the diagonal:

```wl
ArrayIndexReduce["max", "i i ->", {{1, 9}, {8, 4}}]
```

<!-- => 4 -->

### Containers

A [SparseArray]() is reduced with its background counted, so a row whose stored entries are negative has the largest entry `0`:

```wl
ArrayIndexReduce["max", "a [b]", SparseArray[{{1, 1} -> -5, {2, 3} -> 7}, {2, 3}]]
```

<!-- => {0, 7} -->

---

A named reduction of a [QuantityArray]() carries the unit, squared by a variance:

```wl
ArrayIndexReduce["var", "[a]", QuantityArray[{1, 3}, "Meters"]]
```

<!-- => Quantity[1, "Meters"^2] -->

---

The mean of temperatures is a temperature on the same scale:

```wl
ArrayIndexReduce["mean", "[t]", QuantityArray[{10, 20}, "DegreesCelsius"]]
```

<!-- => Quantity[15, "DegreesCelsius"] -->

---

A function is given the quantities:

```wl
ArrayIndexReduce[f, "[a]", QuantityArray[{1, 3}, "Meters"]]
```

<!-- => f[{Quantity[1, "Meters"], Quantity[3, "Meters"]}] -->

### Symbolic and lazy operands

The mean of a symbolic matrix along an axis is an inert contraction, the reciprocal of the size a factor of it:

```wl
tree = ArrayIndexReduce["mean", "a [b]", MatrixSymbol["A", {2, 3}]]
```

<!-- => Inactive[TensorContract][Inactive[TensorProduct][MatrixSymbol["A", {2, 3}], 1/3], {{2}}] -->

Given a value for the symbol, [ArrayMaterialize]() computes it:

```wl
ArrayMaterialize[tree /. MatrixSymbol["A", {2, 3}] -> {{1, 2, 3}, {4, 5, 6}}]
```

<!-- => {2, 5} -->

---

A sum over a lazy container stays lazy:

```wl
ArrayIndexReduce["sum", "a [b]", Function[t, {{Cos[t], Sin[t]}, {1, t}}]]
```

<!-- => Function[t, {Cos[t] + Sin[t], 1 + t}] -->

---

The largest entry of each row is a function of the parameter too:

```wl
ArrayIndexReduce["max", "a [b]", Function[t, {{Cos[t], Sin[t]}, {1, t}}]]
```

<!-- => Function[t, {Max[Cos[t], Sin[t]], Max[1, t]}] -->

---

A reduction that inspects its entries is held until the parameter has a value:

```wl
least = ArrayIndexReduce[First @* Sort, "a [b]", Function[t, {{Cos[t], Sin[t]}, {1, t}}]]
```

<!-- => Function[t, ArrayIndexReduce[First @* Sort, "a [b]", {{Cos[t], Sin[t]}, {1, t}}]] -->

Applying the result reduces the values:

```wl
least[0]
```

<!-- => {0, 0} -->

---

Such a reduction materializes any other lazy container, and the entries of the result take a value at a point:

```wl
ArrayIndexReduce["max", "a [b]", Piecewise[{{{{1, 2}, {3, 4}}, z < 0}}, {{5, 6}, {7, 8}}]] /. z -> 1
```

<!-- => {6, 8} -->

### The compile-once path

A prepared [ArrayIndexPlan]() stands in the descriptor position and saves the parse and the solve:

```wl
plan = ArrayIndexPlan["b [s] -> b", {{2, 3}}];
ArrayIndexReduce["max", plan, {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {5, 7} -->

---

The same plan serves another function:

```wl
ArrayIndexReduce[Median, plan, {{1, 5, 3}, {7, 2, 6}}]
```

<!-- => {3, 6} -->

## Properties and Relations

`"sum"` is a contraction with one occurrence of each dropped axis:

```wl
ArrayIndexReduce["sum", "a [b]", {{1, 2}, {3, 4}}]
```

<!-- => {3, 7} -->

---

[ArrayIndexContract]() writes it with the axis absent from the output:

```wl
ArrayIndexContract["a b -> a", {{{1, 2}, {3, 4}}}]
```

<!-- => {3, 7} -->

---

[ArrayReduce]() addresses the reduced dimension by its position:

```wl
ArrayReduce[Max, {{1, 5, 3}, {7, 2, 6}}, 2]
```

<!-- => {5, 7} -->

---

[Variance]() is the sample variance, whose divisor is one less than the number of entries:

```wl
ArrayIndexReduce[Variance, "b [s]", {{1, 2, 3, 4}, {5, 5, 5, 5}}]
```

<!-- => {5/3, 0} -->

## Possible Issues

A descriptor with neither a target nor an output names nothing to reduce:

```wl
ArrayIndexReduce["sum", "b s", {{1, 2}, {3, 4}}]
```

<!-- => ArrayIndexReduce::axes message, then ArrayIndexReduce["sum", "b s", {{1, 2}, {3, 4}}] unevaluated -->

---

A function that gives back a list for a block has not reduced it, and is declined; [ArrayIndexApply]() is the operation whose blocks come back as arrays:

```wl
ArrayIndexReduce[Sort, "b [s]", {{3, 1}, {2, 4}}]
```

<!-- => ArrayIndexReduce::shape message, then ArrayIndexReduce[Sort, "b [s]", {{3, 1}, {2, 4}}] unevaluated -->

---

A symbolic container has no entries for a reduction other than a sum or a mean:

```wl
ArrayIndexReduce["max", "a [b]", MatrixSymbol["A", {2, 3}]]
```

<!-- => ArrayIndexReduce::tier message, then ArrayIndexReduce["max", "a [b]", MatrixSymbol["A", {2, 3}]] unevaluated -->

---

A name outside the list is declined with the names there are:

```wl
ArrayIndexReduce["median", "b [s]", {{1, 2}, {3, 4}}]
```

<!-- => ArrayIndexReduce::reducer message, then ArrayIndexReduce["median", "b [s]", {{1, 2}, {3, 4}}] unevaluated -->

---

A target on an axis the output keeps marks a block, which only [ArrayIndexApply]() takes:

```wl
ArrayIndexReduce["sum", "b [s] -> b s", {{1, 2}, {3, 4}}]
```

<!-- => ArrayIndexPlan::target message, then ArrayIndexReduce["sum", "b [s] -> b s", {{1, 2}, {3, 4}}] unevaluated -->
