---
Template: TechNote
Name: ExtendingContainers
Title: Array Containers from Other Packages
Context: Wolfram`Arrays`
Paclet: Wolfram/Arrays
URI: Wolfram/Arrays/tutorial/ExtendingContainers
Keywords: [array container, custom array type, container of another package, upvalue, tensor library, einsum, contraction, low-rank matrix]
RelatedGuides: [Arrays]
RelatedTutorials: [ArrayContainers, IndexNotation, GPUBackedArrays]
---

A package can have an array type of its own: a matrix kept in factors, a tensor on a device, a handle into a library. Three definitions make the expressions of such a type array containers, and the functions of the Arrays paclet then accept them. An operation that the package also defines is done by the type itself, and its result can stay of that type. Any other operation is done on the elements. The definitions are upvalues of the head of the type, so they are part of the package that has the type. This note makes a container of a matrix kept in two factors, gives it a transpose and a matrix product of its own, and then does the same for arrays that a library holds.

<!-- #| annotation: 26.12.26: Design review - The extension point is the paclet's own functions, given upvalues by the package that owns the type, rather than a registry in Arrays: a registry would need loading before the type, and an upvalue needs neither package loaded first. The factored matrix comes first because its results show whether the type or its elements were used; the library follows because one definition covers every contraction where the library has an einsum of its own. -->

## Three Definitions

A matrix of low rank is the product `u . Transpose[v]` of two smaller ones, kept here as `lowRank[u, v]`. [ArrayExplicitQ]() says which of these expressions are arrays:

```wl
lowRank /: ArrayExplicitQ[lowRank[u_ ? MatrixQ, v_ ? MatrixQ]] := Last[Dimensions[u]] === Last[Dimensions[v]];
```

[ArrayDimensions]() reads the dimensions from the factors, without multiplying them:

```wl
lowRank /: ArrayDimensions[lowRank[u_, v_]] := {Length[u], Length[v]};
```

[ArrayMaterialize]() gives the elements, in a list or any other container:

```wl
lowRank /: ArrayMaterialize[lowRank[u_, v_]] := u . Transpose[v];
```

This is a matrix of rank 1 with two rows and three columns:

```wl
a = lowRank[{{1}, {2}}, {{1}, {0}, {3}}]
```

<!-- => lowRank[{{1}, {2}}, {{1}, {0}, {3}}] -->

It is a container of the explicit tier:

```wl
ArrayTier[a]
```

<!-- => "Explicit" -->

An operation that the type does not define is done on the elements, as for the second row:

```wl
ArrayPart[a, {2}]
```

<!-- => {2, 0, 6} -->

The product with another matrix is then a list as well:

```wl
m = {{1, 2}, {3, 4}, {5, 6}};
ArrayIndexContract["i j, j k -> i k", {a, m}]
```

<!-- => {{16, 20}, {32, 40}} -->

The elements are used in the container that [ArrayMaterialize]() gives. From a [SparseArray]() the transpose is sparse too, and from a [NumericArray]() it has the same element type.

## Operations of the Type

A definition for an operation is used in place of the elements. Transposing the product of two factors swaps them:

```wl
lowRank /: ArrayTranspose[lowRank[u_, v_], {2, 1}] := lowRank[v, u];
ArrayTranspose[a, {2, 1}]
```

<!-- => lowRank[{{1}, {0}, {3}}, {{1}, {2}}] -->

A definition for the list of all levels covers the other forms of a permutation, which are turned into that list if no definition matches them:

```wl
ArrayTranspose[a, 1 <-> 2]
```

<!-- => lowRank[{{1}, {0}, {3}}, {{1}, {2}}] -->

An index function first reads the elements of a container, unless [ArrayComputeNativeQ]() gives `True` for it. The type is then asked for each operation:

```wl
lowRank /: ArrayComputeNativeQ[_lowRank] := True;
ArrayIndexTransform["i j -> j i", a]
```

<!-- => lowRank[{{1}, {0}, {3}}, {{1}, {2}}] -->

A type can define any of the functions that take an array. The index functions use four of them, and [PadArray]() where the option `"DimensionMismatch" -> "Pad"` makes an array longer:

| call | made for |
|---|---|
| <code>[ArrayTranspose]()[*a*, {$n_1$, $n_2$, ...}]</code> | axes in another order |
| <code>[ReshapeArray]()[*a*, {$d_1$, $d_2$, ...}]</code> | axes that are split or merged |
| <code>[ArrayMap]()[*f*, *a*, {*r*}]</code> | a function applied to every element of an array with *r* levels |
| <code>[ArrayContractNative]()[*indices*, $a_1$, $a_2$, ...]</code> | products, and sums over axes |

A definition can hold for some calls only. Where its pattern does not match or its condition fails, the operation is done on the elements. [ArrayElementType]() is worth defining for a type whose elements have one machine type, by the name that a [NumericArray]() has for it, such as `"Real32"`: [ArrayNumericQ](), [ArrayNumberQ]() and [ArrayElementDomain]() then answer without reading the elements.

## Contractions

A contraction multiplies arrays and sums over some of their indices. [ArrayContract]() and the index functions ask a type for it with [ArrayContractNative](), if [ArrayComputeNativeQ]() gives `True` for the type. The first argument lists the indices of the levels of every array and those of the result. For a product of two matrices it is `{{1, 2}, {2, 3}} -> {1, 3}`, where the index 2 is summed because the result does not have it.

A matrix on the right of the product changes only the second factor, and one on the left only the first:

```wl
lowRank /: ArrayContractNative[{{1, 2}, {2, 3}} -> {1, 3}, lowRank[u_, v_], b_ ? MatrixQ] := lowRank[u, Transpose[b] . v];
lowRank /: ArrayContractNative[{{1, 2}, {2, 3}} -> {1, 3}, b_ ? MatrixQ, lowRank[u_, v_]] := lowRank[b . u, v];
```

The same product now stays in factors:

```wl
product = ArrayIndexContract["i j, j k -> i k", {a, m}]
```

<!-- => lowRank[{{1}, {2}}, {{16}, {20}}] -->

Its trace is a contraction of one array, whose two levels have the same index:

```wl
lowRank /: ArrayContractNative[{{1, 1}} -> {}, lowRank[u_, v_]] := Total[u v, 2];
ArrayContract[product, {{1, 2}}]
```

<!-- => 56 -->

A contraction that is not defined is computed from the elements, as the sum of the squares is here:

```wl
ArrayIndexContract["i j, i j ->", {a, a}]
```

<!-- => 50 -->

All the arrays of a contraction come in one call. The product of three matrices is a call with three arrays, which `lowRank` does not define:

```wl
ArrayIndexContract["i j, j k, k l -> i l", {a, m, {{0, 1}, {1, 0}}}]
```

<!-- => {{20, 16}, {40, 32}} -->

The page of [ArrayContractNative]() lists the indices of the common contractions and says what a definition can rely on.

## Together with Other Containers

The unit of a [QuantityArray]() is taken off before the type is asked, and the result is materialized to carry it:

```wl
ArrayIndexContract["i j, j k -> i k", {a, QuantityArray[m, "Meters"]}]
```

<!-- => a QuantityArray summary box: dimensions {2, 2}, unit meters -->

With a function of a parameter the result is a function of that parameter:

```wl
ArrayIndexContract["i j, j -> i", {a, Function[t, {1, t, t^2}]}]
```

<!-- => Function[t, {1 + 3*t^2, 2 + 6*t^2}] -->

With a symbolic matrix nothing is computed, and the contraction holds the two factors:

```wl
ArrayContract[Inactive[TensorProduct][a, MatrixSymbol["M", {3, 2}]], {{2, 3}}]
```

<!-- => Inactive[TensorContract][Inactive[TensorProduct][lowRank[{{1}, {2}}, {{1}, {0}, {3}}], MatrixSymbol["M", {3, 2}]], {{2, 3}}] -->

## Arrays Held by a Library

A library can hold an array and give a handle to it. Here a table stands in for the library: `store` puts an array into it and gives the handle `tensor[id]`, and `einsum` contracts the arrays of some handles, like the function of that name in many tensor libraries:

```wl
held = <||>;
store[array_] := With[{id = Length[held] + 1}, held[id] = array; tensor[id]];
einsum[spec_String, tensors__tensor] := store[ArrayIndexContract[spec, Map[held[First[#]] &, {tensors}]]];
```

The three definitions ask the library:

```wl
tensor /: ArrayExplicitQ[tensor[id_]] := KeyExistsQ[held, id];
tensor /: ArrayDimensions[tensor[id_]] := Dimensions[held[id]];
tensor /: ArrayMaterialize[tensor[id_]] := held[id];
```

A letter for every index turns the first argument of [ArrayContractNative]() into the string that `einsum` takes:

```wl
letters[indices_] := StringJoin[FromLetterNumber[indices]];
spec[ins_ -> out_] := StringRiffle[Map[letters, ins], ","] <> "->" <> letters[out];
spec[{{1, 2}, {2, 3}} -> {1, 3}]
```

<!-- => "ab,bc->ac" -->

One definition then covers all the contractions of tensors:

```wl
tensor /: ArrayComputeNativeQ[_tensor] := True;
tensor /: ArrayContractNative[indices_, tensors__tensor] := einsum[spec[indices], tensors];
```

The library computes the product of two matrices and holds the result:

```wl
x = store[{{1, 2}, {3, 4}}];
y = store[{{0, 1}, {1, 0}}];
xy = ArrayIndexContract["i j, j k -> i k", {x, y}]
```

<!-- => tensor[3] -->

The elements are read when they are asked for:

```wl
ArrayMaterialize[xy]
```

<!-- => {{2, 1}, {4, 3}} -->

A list is not a tensor, so the definition does not match and the product is computed from the elements:

```wl
ArrayIndexContract["i j, j k -> i k", {x, {{0, 1}, {1, 0}}}]
```

<!-- => {{2, 1}, {4, 3}} -->

## Definitions in a Package

The definitions can name the functions with their context. The package then does not load the Arrays paclet, and the two can be loaded in either order:

```wl
lowRank /: Wolfram`Arrays`ArrayConjugate[lowRank[u_, v_]] := lowRank[Conjugate[u], Conjugate[v]];
```

The definition is used once both are loaded:

```wl
ArrayConjugate[lowRank[{{I}}, {{1}, {I}}]]
```

<!-- => lowRank[{{-I}}, {{1}, {-I}}] -->
