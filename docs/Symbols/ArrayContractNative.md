---
Template: Symbol
Name: ArrayContractNative
Context: Wolfram`Arrays`
Paclet: Wolfram/Arrays
URI: Wolfram/Arrays/ref/ArrayContractNative
Keywords: [contraction, custom container, container of another package, upvalue, einsum, tensor library]
SeeAlso: [ArrayContract, ArrayIndexContract, ArrayComputeNativeQ, ArrayExplicitQ, ArrayMaterialize, ArrayElementType]
RelatedGuides: [Arrays]
RelatedTutorials: [ExtendingContainers]
---

## Usage

<code>[ArrayContractNative]()[{$ind_1$, $ind_2$, ...} -> *out*, $a_1$, $a_2$, ...]</code> is the contraction of $a_1$, $a_2$, ... that a container of another package computes itself.

## Details & Options

- [ArrayContractNative]() has no rules of its own. A package that has an array type defines it for that type, as an upvalue of the head of the type.
- [ArrayContract](), [ArrayIndexContract]() and the other index functions that multiply arrays or sum over their levels evaluate it where one of the arrays is a container of another package for which [ArrayComputeNativeQ]() gives `True`.
- Each <code>$ind_k$</code> has one index for every level of $a_k$, and is `{}` for a number. The arrays are multiplied, and every index that *out* does not have is summed. *out* has one index for every level of the result.
- The indices are positive integers numbered in the order in which they first appear, so contractions of one kind are always the same call:

| contraction | first argument |
|---|---|
| product of two matrices | `{{1, 2}, {2, 3}} -> {1, 3}` |
| product of a matrix and a vector | `{{1, 2}, {2}} -> {1}` |
| products of two batches of matrices | `{{1, 2, 3}, {1, 3, 4}} -> {1, 2, 4}` |
| elementwise product of two matrices | `{{1, 2}, {1, 2}} -> {1, 2}` |
| outer product of two vectors | `{{1}, {2}} -> {1, 2}` |
| trace of a matrix | `{{1, 1}} -> {}` |
| sums of the rows of a matrix | `{{1, 2}} -> {1}` |
| product of a number and two matrices | `{{}, {1, 2}, {2, 3}} -> {1, 3}` |

- An index that occurs twice in one <code>$ind_k$</code> takes the diagonal of that array. An index occurs in *out* at most once, and at least one array has it.
- Levels with the same index have the same dimension, and no dimension is 0.
- One call has all the arrays of a contraction. The order in which they are multiplied is left to the definition.
- The other arrays are given as they are, in any explicit container. A contraction can add an array to those it was called with: a list of ones for an axis repeated in the result, a list of zeros and ones for a diagonal in the result, a number for a factor.
- A definition declines a call by leaving it unevaluated, as a pattern that does not match or a condition that fails does. The container is then materialized with [ArrayMaterialize](), and the contraction is computed from its elements.
- The result is an array in any container, with the dimensions given by *out*. If *out* is `{}`, it is a number, or an array of the type with the dimensions `{1}`. A result with other dimensions, `$Failed` and a [Failure]() object give a message, and the contraction is computed from the elements.
- The unit of a [QuantityArray]() is taken off before the call and put on the result, which is then materialized.
- Together with a lazy container the arrays are materialized, and the result is lazy. Together with a symbolic container nothing is computed, and the result is an inactive [TensorContract]() of the arrays as they are.

## Basic Examples

<!-- #| annotation: 26.12.26: Design review - The operands are arguments of the call because the evaluator looks for an upvalue on a direct argument only: inside Inactive[TensorProduct][...] the head of a container is never consulted. The call states a contraction and not the node it came from: a delta is an identity between indices and a group of slots is one index, so that every node is a sum of products, which is the form einsum takes in tensor libraries. Numbering the indices by first appearance makes a definition for one kind of contraction a literal pattern. The set is not split into pairs, since the best order depends on the library that computes it. -->

A diagonal matrix kept as the list of its diagonal is made an array container by three definitions:

```wl
diagonal /: ArrayExplicitQ[diagonal[d_ ? VectorQ]] := True;
diagonal /: ArrayDimensions[diagonal[d_]] := {Length[d], Length[d]};
diagonal /: ArrayMaterialize[diagonal[d_]] := DiagonalMatrix[d];
```

The matrix product of two such matrices multiplies their diagonals:

```wl
diagonal /: ArrayComputeNativeQ[_diagonal] := True;
diagonal /: ArrayContractNative[{{1, 2}, {2, 3}} -> {1, 3}, diagonal[d_], diagonal[e_]] := diagonal[d e];
```

[ArrayIndexContract]() uses the definition, and the product is a diagonal matrix of the same type:

```wl
ArrayIndexContract["i j, j k -> i k", {diagonal[{1, 2}], diagonal[{3, 4}]}]
```

<!-- => diagonal[{3, 8}] -->

[ArrayContract]() uses it too:

```wl
ArrayContract[Inactive[TensorProduct][diagonal[{1, 2}], diagonal[{3, 4}]], {{2, 3}}]
```

<!-- => diagonal[{3, 8}] -->

## Scope

A trace is a contraction of one array that has an index twice:

```wl
diagonal /: ArrayContractNative[{{1, 1}} -> {}, diagonal[d_]] := Total[d];
ArrayContract[diagonal[{1, 2}], {{1, 2}}]
```

<!-- => 3 -->

---

The other arrays come as they are, so a sparse matrix whose rows are scaled stays sparse:

```wl
diagonal /: ArrayContractNative[{{1, 2}, {2, 3}} -> {1, 3}, diagonal[d_], b_SparseArray] := d b;
ArrayIndexContract["i j, j k -> i k", {diagonal[{1, 2}], SparseArray[{{0, 1}, {1, 0}}]}]
```

<!-- => a SparseArray summary box: rank 2, dimensions {2, 2}, 2 stored elements -->

---

A product of several matrices is one call, here defined for any number of diagonal ones:

```wl
diagonal /: ArrayContractNative[indices_ -> {1, n_}, d__diagonal] := diagonal[Times @@ Map[First, {d}]] /; indices === Partition[Range[n], 2, 1];
ArrayIndexContract["i j, j k, k l -> i l", {diagonal[{1, 2}], diagonal[{3, 4}], diagonal[{5, 6}]}]
```

<!-- => diagonal[{15, 48}] -->

## Properties and Relations

A contraction that no definition covers is computed from the elements, here the elementwise product with a list:

```wl
ArrayIndexContract["i j, i j -> i j", {diagonal[{1, 2}], {{1, 2}, {3, 4}}}]
```

<!-- => {{1, 0}, {0, 8}} -->

## Possible Issues

A result that does not have the dimensions of the contraction is not used. The sums of the rows are a vector, and this definition gives a matrix:

```wl
diagonal /: ArrayContractNative[{{1, 2}} -> {1}, diagonal[d_]] := diagonal[d];
ArrayContract[diagonal[{1, 2}], {{2}}]
```

<!-- => ArrayContractNative::dims message, then {1, 2} -->

---

[ArrayContractNative]() stays unevaluated for arrays that no package defines it for:

```wl
ArrayContractNative[{{1, 2}, {2, 3}} -> {1, 3}, {{1, 2}, {3, 4}}, {{0, 1}, {1, 0}}]
```

<!-- => ArrayContractNative[{{1, 2}, {2, 3}} -> {1, 3}, {{1, 2}, {3, 4}}, {{0, 1}, {1, 0}}] -->
