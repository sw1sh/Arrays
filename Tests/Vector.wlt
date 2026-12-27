(* Tests for Wolfram/Arrays shape-changing operations: ArrayVector (flatten),
   ReshapeArray, PadArray.
   Run via Tests/RunTests.wls or TestReport. *)

Needs["Wolfram`Arrays`"]

(* === fixtures === *)

$sparse = SparseArray[{{0, 1}, {2, 0}}]
$packed = Developer`ToPackedArray[N[{{1, 2}, {3, 4}}]]
$numeric = NumericArray[{{1., 0.}, {0., 2.}}]

$if = NDSolveValue[{v'[t] == {{0, 1}, {-1, 0}} . v[t], v[0] == {1., 0.}}, v, {t, 0, 1}]

(* A matrix-valued single-coordinate interpolant, built by Interpolation rather
   than NDSolve so its grid values are exact under reinterpolation. *)
$m22If = Interpolation[Table[{t, {{Cos[t], Sin[t]}, {2 t, t^2}}}, {t, 0., 1., .1}]]

$pf = ParametricNDSolveValue[{v'[t] == {{0, pa}, {-pa, 0}} . v[t], v[0] == {1., 0.}}, v, {t, 0, 1}, {pa}]
$pfLazy = $pf[aa][tt]
$pfM = ParametricNDSolveValue[{m'[t] == {{0, pa}, {-pa, 0}} . m[t], m[0] == {{1., 0.}, {0., 1.}}}, m, {t, 0, 1}, {pa}]
$pfLazyM = $pfM[aa][tt]
$fn = Function[fnT, {{Cos[fnT], -Sin[fnT]}, {Sin[fnT], Cos[fnT]}}]
$pw = Piecewise[{{{{1., 2.}, {3., 4.}}, zz < 0}}, {{5., 6.}, {7., 8.}}]


BeginTestSection["flatten-reshape-pad"]

(* Rank 12 is the last rank where equal dimensions still take the CSR fast path. *)
VerificationTest[
    With[{sa12 = SparseArray[{ConstantArray[1, 12] -> 2., ConstantArray[2, 12] -> 3.}, ConstantArray[2, 12]]},
        {Head[ArrayVector[sa12]], ArrayVector[sa12] == Flatten[sa12]}
    ],
    {SparseArray, True},
    TestID -> "flatten-sparse-rank12-csr-fast-path"
]

VerificationTest[
    With[{sa13 = SparseArray[{{1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 3} -> 5.}, {2, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3}]},
        ArrayVector[sa13] == Flatten[sa13]
    ],
    True,
    TestID -> "flatten-sparse-rank13-unequal-dimensions-parity"
]

VerificationTest[
    {Head[ArrayVector[$sparse]], ArrayVector[$sparse] == {0, 1, 2, 0}},
    {SparseArray, True},
    TestID -> "flatten-sparse-low-rank"
]

VerificationTest[
    {ArrayVector[3.5], ArrayVector[Pi]},
    {3.5, Pi},
    TestID -> "flatten-scalar-passthrough"
]

VerificationTest[
    {ArrayVector[{{1, 2}, {3, 4}}], Developer`PackedArrayQ[ArrayVector[$packed]]},
    {{1, 2, 3, 4}, True},
    TestID -> "flatten-lists"
]

VerificationTest[
    {Head[ArrayVector[$numeric]], Normal[ArrayVector[$numeric]]},
    {NumericArray, {1., 0., 0., 2.}},
    TestID -> "flatten-numericarray"
]

VerificationTest[
    With[{reshaped = ReshapeArray[$sparse, {4}]},
        {Head[reshaped], Normal[reshaped]}
    ],
    {SparseArray, {0, 1, 2, 0}},
    TestID -> "reshape-sparse"
]

VerificationTest[
    ReshapeArray[{1, 2, 3, 4}, {2, 3}, 0],
    {{1, 2, 3}, {4, 0, 0}},
    TestID -> "reshape-list-with-padding"
]

(* ArrayReshape of a SparseArray to {0} takes down the kernel, as a call and
   inside a deferred tree. *)
VerificationTest[
    {
        ReshapeArray[$sparse, {0}],
        ReshapeArray[$sparse, {0}, 7],
        ArrayMaterialize[Inactive[ArrayReshape][$sparse, {0}]],
        ArrayMaterialize[ReshapeArray[Inactive[Transpose][$sparse, {2, 1}], {0}]],
        ArrayDimensions[ReshapeArray[$sparse, {2, 0}]]
    },
    {{}, {}, {}, {}, {2, 0}},
    TestID -> "reshape-sparse-to-no-elements"
]

(* ArrayReshape gives an array of two or more levels in which it stores nothing the
   background 0, whatever the background was. *)
VerificationTest[
    With[{a = SparseArray[{}, {4}, -1], stored = SparseArray[{{3, 1} -> 9}, {3, 2}, -1]},
        {
            Map[{Head[#], Normal[#]} &, {
                ReshapeArray[a, {2, 2}],
                ReshapeArray[a, {4}],
                ReshapeArray[stored, {2, 2}],
                ReshapeArray[stored, {2, 3}],
                ReshapeArray[SparseArray[{}, {4}], {2, 2}],
                ArrayMaterialize[Inactive[ArrayReshape][Inactive[Transpose][SparseArray[{}, {2, 2}, -1], {2, 1}], {4, 1}]],
                ArrayIndexTransform["(a b) -> a b", a, {"a" -> 2}]
            }],
            Normal[ReshapeArray[a, {3, 2}, 7]],
            Normal[ReshapeArray[SparseArray[{}, {2, 2}, -1], {3, 2}]],
            ArrayIndexReduce["min", "a -> ", a],
            Normal[ArrayReplaceAll[ReshapeArray[Function[u, SparseArray[{}, {4}, -1]], {2, 2}], u -> 0]]
        }
    ],
    {
        {
            {SparseArray, {{-1, -1}, {-1, -1}}},
            {SparseArray, {-1, -1, -1, -1}},
            {SparseArray, {{-1, -1}, {-1, -1}}},
            {SparseArray, {{-1, -1, -1}, {-1, 9, -1}}},
            {SparseArray, {{0, 0}, {0, 0}}},
            {SparseArray, {{-1}, {-1}, {-1}, {-1}}},
            {SparseArray, {{-1, -1}, {-1, -1}}}
        },
        {{-1, -1}, {-1, -1}, {7, 7}},
        {{-1, -1}, {-1, -1}, {0, 0}},
        -1,
        {{-1, -1}, {-1, -1}}
    },
    TestID -> "reshape-sparse-keeps-the-background"
]

(* A list of symbolic arrays has more elements than the list itself, so its shape is
   changed when they are known. *)
VerificationTest[
    With[{rows = {VectorSymbol["u", 2], VectorSymbol["v", 2]}, values = {VectorSymbol["u", 2] -> {5, 6}, VectorSymbol["v", 2] -> {7, 8}}},
        Map[
            With[{waiting = #[rows]}, {MatchQ[waiting, (ReshapeArray | PadArray | ArrayVector)[rows, ___]], waiting /. values}] &,
            {ReshapeArray[#, {4}] &, ReshapeArray[#, {3, 2}, 1] &, PadArray[#, 1] &, PadArray[#, 1, 9] &, ArrayVector}
        ]
    ],
    {
        {True, {5, 6, 7, 8}}, {True, {{5, 6}, {7, 8}, {1, 1}}}, {True, {{0, 0, 0, 0}, {0, 5, 6, 0}, {0, 7, 8, 0}, {0, 0, 0, 0}}},
        {True, {{9, 9, 9, 9}, {9, 5, 6, 9}, {9, 7, 8, 9}, {9, 9, 9, 9}}}, {True, {5, 6, 7, 8}}
    },
    TestID -> "reshape-a-list-of-symbolic-arrays"
]

(* A reshape among the operands of a product is an array of its dimensions there,
   and no scalar to take out of the product. *)
VerificationTest[
    With[{sparse = SparseArray[{2 -> 5}, {4}], shifted = SparseArray[{}, {4}, -1], list = {1, 2, 3, 4}, v = {1, 2}},
        With[{product = Inactive[TensorProduct][v, Inactive[ArrayReshape][#, {2, 2}]] &},
            Map[Normal, {
                Map[ArrayMaterialize[product[#]] &, {sparse, shifted, list}],
                Map[ArrayMaterialize[Inactive[TensorContract][product[#], {{1, 2}}]] &, {sparse, shifted, list}],
                Map[ArrayMaterialize[Inactive[TensorProduct][3, Inactive[ArrayReshape][#, {2, 2}]]] &, {sparse, shifted, list}],
                ArrayMaterialize[Inactive[ArrayReshape][Inactive[TensorProduct][v, Inactive[ArrayReshape][shifted, {2, 2}]], {8}]],
                ArrayMaterialize[ArrayReplaceAll[product[ArraySymbol["a", {4}]], ArraySymbol["a", {4}] -> sparse]],
                Map[
                    ArrayMaterialize[ArrayIndexContract[First[#], {Last[#]}, {"d" -> 2}, "Inactive" -> True]] &,
                    {"a c 1 -> (c d)" -> {{{-3}, {-1}}, {{1}, {-3}}}, "1 c -> c d" -> {{5, 7}}, "1 c -> c d" -> SparseArray[{{5, 7}}]}
                ]
            }, {0, 2}]
        ]
    ],
    With[{matrices = {{{0, 5}, {0, 0}}, {{-1, -1}, {-1, -1}}, {{1, 2}, {3, 4}}}, v = {1, 2}},
        {
            Map[TensorProduct[v, #] &, matrices],
            Map[v . # &, matrices],
            3 matrices,
            Flatten[TensorProduct[v, matrices[[2]]]],
            TensorProduct[v, matrices[[1]]],
            {{-2, -2, -4, -4}, {{5, 5}, {7, 7}}, {{5, 5}, {7, 7}}}
        }
    ],
    TestID -> "reshape-among-the-operands-of-a-product"
]

(* The value of a lazy container is reshaped and padded as the array it is. *)
VerificationTest[
    {
        ReshapeArray[Function[u, SparseArray[{1 -> u}, {4}]], {0}],
        ArrayDimensions[PadArray[Function[u, SparseArray[{1 -> u}, {4}]], 1, "ReflectedNegation"]]
    },
    {Function[u, {}], {6}},
    TestID -> "reshape-and-pad-the-value-of-a-lazy-container"
]

(* A string names a rule for the padding.  Any other padding of a QuantityArray
   is a quantity, or a number in its units. *)
VerificationTest[
    {
        Map[ReshapeArray[QuantityArray[{1, 2, 3}, "Meters"], {5}, #] === QuantityArray[ArrayReshape[{1, 2, 3}, {5}, #], "Meters"] &, {"Periodic", "Fixed", "Reflected", "Reversed"}],
        Normal[ReshapeArray[QuantityArray[{{1, 2}, {3, 4}}, {"Meters", "Seconds"}], {3, 2}, "Periodic"]],
        Normal[ReshapeArray[QuantityArray[{1, 2, 3}, "Meters"], {4}, Quantity[4, "Meters"]]]
    },
    {
        {True, True, True, True},
        {{Quantity[1, "Meters"], Quantity[2, "Seconds"]}, {Quantity[3, "Meters"], Quantity[4, "Seconds"]}, {Quantity[1, "Meters"], Quantity[2, "Seconds"]}},
        Quantity[{1, 2, 3, 4}, "Meters"] // Thread
    },
    TestID -> "reshape-quantities-by-a-rule"
]

(* ArrayPad and an ArrayReshape that needs more elements do not take a
   NumericArray, and NumericArray picks a type of its own for a list. *)
VerificationTest[
    Map[
        type |-> With[{a = NumericArray[{{1, 2}, {3, 4}}, type]},
            Map[NumericArrayType, {PadArray[a, 1], PadArray[a, 1, "Fixed"], PadArray[a, {{-1, 0}, {0, 0}}], ReshapeArray[a, {3, 3}, 7], ReshapeArray[a, {3}], ReshapeArray[a, {4}]}]
        ],
        {"Integer8", "UnsignedInteger8", "Integer64", "Real32", "Real64", "ComplexReal32"}
    ],
    Map[ConstantArray[#, 6] &, {"Integer8", "UnsignedInteger8", "Integer64", "Real32", "Real64", "ComplexReal32"}],
    TestID -> "reshape-and-pad-keep-the-type-of-a-numericarray"
]

VerificationTest[
    With[{a = NumericArray[{{1, 2}, {3, 4}}, "Integer8"]},
        Map[Normal, {PadArray[a, {{0, 1}, {1, 0}}, 5], PadArray[a, {{0, 1}, {0, 0}}, "Fixed"], ReshapeArray[a, {2, 3}, 7], ReshapeArray[a, {3}]}]
    ],
    {{{5, 1, 2}, {5, 3, 4}, {5, 5, 5}}, {{1, 2}, {3, 4}, {3, 4}}, {{1, 2, 3}, {4, 7, 7}}, {1, 2, 3}},
    TestID -> "reshape-and-pad-numericarray-values"
]

(* A padding the type cannot hold: another type, or a list where no type can. *)
VerificationTest[
    With[{a = NumericArray[{100, 1}, "Integer8"]},
        {
            Map[{NumericArrayType[#], Normal[#]} &, {PadArray[a, 1, 200], PadArray[a, 1, 0.5], ReshapeArray[a, {3}, 200]}],
            {PadArray[a, 1, x], ReshapeArray[a, {3}, x]}
        }
    ],
    {
        {{"UnsignedInteger8", {200, 100, 1, 200}}, {"Real64", {0.5, 100., 1., 0.5}}, {"UnsignedInteger8", {100, 1, 200}}},
        {{x, 100, 1, x}, {100, 1, x}}
    },
    TestID -> "reshape-and-pad-numericarray-outside-its-type"
]

VerificationTest[
    PadArray[{{1}}, 1],
    {{0, 0, 0}, {0, 1, 0}, {0, 0, 0}},
    TestID -> "pad-list"
]

VerificationTest[
    Head[PadArray[$sparse, 1]],
    SparseArray,
    TestID -> "pad-sparse-stays-sparse"
]

(* ArrayPad of a SparseArray by this rule takes down the kernel. *)
VerificationTest[
    Map[
        a |-> With[{padded = PadArray[SparseArray[a], 1, "ReflectedNegation"]}, {Head[padded], Normal[padded] === ArrayPad[a, 1, "ReflectedNegation"]}],
        {{1, 0, 3, 4}, {{1, 0, 3}, {4, 5, 0}}}
    ],
    {{SparseArray, True}, {SparseArray, True}},
    TestID -> "pad-sparse-by-reflected-negation"
]

EndTestSection[]


BeginTestSection["flatten-reshape - admitted lazy heads"]

(* A Function composes and a Piecewise transforms its branch values, so both
   flatten and reshape without leaving the lazy tier. *)
VerificationTest[
    With[{flat = ArrayVector[$fn]},
        {ArrayLazyQ[flat], ArrayDimensions[flat], ArrayReplaceAll[flat, fnT -> 0.5] == Flatten[ArrayReplaceAll[$fn, fnT -> 0.5]]}
    ],
    {True, {4}, True},
    TestID -> "Lazy-Function-flatten-stays-lazy"
]

VerificationTest[
    With[{flat = ArrayVector[$pw]},
        {ArrayLazyQ[flat], ArrayDimensions[flat], ArrayReplaceAll[flat, zz -> -1]}
    ],
    {True, {4}, {1., 2., 3., 4.}},
    TestID -> "Lazy-Piecewise-flatten-stays-lazy"
]

VerificationTest[
    With[{reshaped = ReshapeArray[$fn, {4}]},
        {ArrayLazyQ[reshaped], ArrayReplaceAll[reshaped, fnT -> 0.5] == Flatten[ArrayReplaceAll[$fn, fnT -> 0.5]]}
    ],
    {True, True},
    TestID -> "Lazy-Function-reshape-stays-lazy"
]

VerificationTest[
    With[{reshaped = ReshapeArray[$pw, {2, 3}, 0.]},
        {ArrayLazyQ[reshaped], ArrayReplaceAll[reshaped, zz -> -1]}
    ],
    {True, {{1., 2., 3.}, {4., 0., 0.}}},
    TestID -> "Lazy-Piecewise-reshape-with-padding-stays-lazy"
]

(* A ParametricFunction declares no rebuild, so flatten materializes and says so
   by no longer being lazy; the values still substitute identically. *)
VerificationTest[
    With[{flat = ArrayVector[$pfLazyM]},
        {
            ArrayLazyQ[flat],
            ArrayDimensions[flat],
            (flat /. {aa -> 1., tt -> 0.5}) == Flatten[ArrayReplaceAll[$pfLazyM, {aa -> 1., tt -> 0.5}]]
        }
    ],
    {False, {4}, True},
    TestID -> "Lazy-ParametricFunction-flatten-materializes"
]

(* A rank-1 lazy container of any head passes straight through: flattening it
   could only turn a lazy container into a materialized one for no gain. *)
VerificationTest[
    ArrayVector[$pfLazy] === $pfLazy,
    True,
    TestID -> "Lazy-rank1-flatten-passthrough"
]

(* The BARE InterpolatingFunction reshapes and flattens per grid value through
   its rebuild and stays an unapplied InterpolatingFunction; a rank-1 bare
   object is already a vector, so flattening it is the identity. *)
VerificationTest[
    With[{reshaped = ReshapeArray[$m22If, {4}]},
        {
            Head[reshaped],
            ArrayLazyQ[reshaped],
            ArrayDimensions[reshaped],
            TrueQ[Max[Abs[reshaped[0.3] - Flatten[$m22If[0.3]]]] < 1*^-4]
        }
    ],
    {InterpolatingFunction, True, {4}, True},
    TestID -> "Lazy-bare-InterpolatingFunction-reshape-stays-lazy"
]

VerificationTest[
    {ArrayVector[$if] === $if, ArrayLazyQ[ArrayVector[$m22If]], ArrayDimensions[ArrayVector[$m22If]]},
    {True, True, {4}},
    TestID -> "Lazy-bare-InterpolatingFunction-flatten"
]


(* Flattening a deferred structural tree is a reshape to rank 1, and
   Inactive[ArrayReshape] is an admitted structural node, so the flatten is one
   more node on the tree and the value is still not computed. Before this the
   whole symbolic tier matched no clause and ArrayVector came back unevaluated
   - and an unevaluated ArrayVector carrying an entire deferred contraction
   reads downstream as a single element rather than as the array it stands
   for. *)

$deferred = Inactive[TensorProduct][SparseArray[{1., 2.}], SparseArray[{3., 4.}]]

VerificationTest[
    {ArrayLazyQ[$deferred], ArraySymbolicQ[$deferred], ArrayDimensions[$deferred]},
    {True, False, {2, 2}},
    TestID -> "Deferred-tree-is-a-lazy-container"
]

(* The flatten must NOT compute the tree: the result is still a deferred
   container, and only ArrayMaterialize turns it into numbers. *)
VerificationTest[
    With[{flat = ArrayVector[$deferred]},
        {ArrayLazyQ[flat], ArrayExplicitQ[flat], ArrayDimensions[flat], Normal @ ArrayMaterialize[flat]}
    ],
    {True, False, {4}, {3., 4., 6., 8.}},
    TestID -> "Deferred-tree-flatten-stays-deferred"
]

VerificationTest[
    With[{r = ReshapeArray[$deferred, {4}]},
        {ArrayLazyQ[r], ArrayExplicitQ[r], ArrayDimensions[r], Normal @ ArrayMaterialize[r]}
    ],
    {True, False, {4}, {3., 4., 6., 8.}},
    TestID -> "Deferred-tree-reshape-stays-deferred"
]

(* A deferred flatten is itself a tree, so further shape-only operations keep
   composing onto it without computing anything. *)
VerificationTest[
    With[{t = ArrayTranspose[ReshapeArray[$deferred, {4, 1}], Cycles[{{1, 2}}]]},
        {ArrayLazyQ[t], ArrayDimensions[t], Normal @ ArrayMaterialize[t]}
    ],
    {True, {1, 4}, {{3., 4., 6., 8.}}},
    TestID -> "Deferred-shape-only-operations-compose"
]

(* PadArray had clauses for the explicit tier only, so a lazy container matched
   no definition and the call came back unevaluated - "not a container" rather
   than the padded array. It pads the way it reshapes: through the head's
   lazy-preserving rebuild where it has one, materializing where it does not. *)

VerificationTest[
    With[{p = PadArray[$pw, 1]},
        {ArrayLazyQ[p], ArrayDimensions[p],
            ArrayReplaceAll[p, zz -> -1] == ArrayPad[ArrayReplaceAll[$pw, zz -> -1], 1]}
    ],
    {True, {4, 4}, True},
    TestID -> "Lazy-Piecewise-pad-stays-lazy"
]

(* A Function binds its parameter, so the substitution goes through
   ArrayReplaceAll: a plain ReplaceAll would rewrite the binder itself. *)
VerificationTest[
    With[{p = PadArray[$fn, 1, 9.]},
        {ArrayLazyQ[p], ArrayDimensions[p],
            ArrayReplaceAll[p, fnT -> 0.3] == ArrayPad[ArrayReplaceAll[$fn, fnT -> 0.3], 1, 9.]}
    ],
    {True, {4, 4}, True},
    TestID -> "Lazy-Function-pad-with-padding-stays-lazy"
]

(* A ParametricFunction declares no rebuild, so padding materializes and says
   so by no longer being lazy; the values still agree. *)
VerificationTest[
    With[{p = PadArray[$pfLazyM, 1]},
        {ArrayLazyQ[p], ArrayDimensions[p],
            ArrayReplaceAll[p, {aa -> 1., tt -> 0.5}] == ArrayPad[ArrayReplaceAll[$pfLazyM, {aa -> 1., tt -> 0.5}], 1]}
    ],
    {False, {4, 4}, True},
    TestID -> "Lazy-ParametricFunction-pad-materializes"
]

(* A leafless symbolic array has no elements to restructure, so declining is
   the honest answer and the operation stays unevaluated as before. *)
VerificationTest[
    {Head @ ArrayVector[MatrixSymbol["M", {2, 3}]], Head @ ReshapeArray[MatrixSymbol["M", {2, 3}], {6}]},
    {ArrayVector, ReshapeArray},
    TestID -> "Leafless-symbolic-array-declines-to-restructure"
]

(* The rank-1 passthrough is promised for a container of any tier. *)
VerificationTest[
    ArrayVector[VectorSymbol["v", 3]] === VectorSymbol["v", 3],
    True,
    TestID -> "Symbolic-rank1-flatten-passthrough"
]

EndTestSection[]


(* Flattening a scalar is the identity whether or not the scalar is a number.
   A fully contracted tensor network leaves one, symbolic the moment the network
   carries a parameter, and the NumericQ-only clause left that as an inert
   ArrayVector[expr] which downstream stored as an amplitude. *)
VerificationTest[
    {
        ArrayVector[0.5],
        ArrayVector[Cos[vecT] - I Sin[vecT]],
        ArrayVector[E ^ (-I vecT / 2)],
        ArrayVector[vecSym]
    },
    {0.5, Cos[vecT] - I Sin[vecT], E ^ (-I vecT / 2), vecSym},
    TestID -> "Scalar-passthrough-is-not-limited-to-numbers"
]

(* Containers and ragged lists are not scalars and keep their own routes. *)
VerificationTest[
    {
        Normal @ ArrayVector[SparseArray[{{1., 2.}, {3., 4.}}]],
        Head @ ArrayVector[MatrixSymbol["vecM", {2, 2}]],
        Head @ ArrayVector[{{1, 2}, {3}}]
    },
    {{1., 2., 3., 4.}, ArrayVector, ArrayVector},
    TestID -> "Scalar-passthrough-does-not-swallow-containers-or-ragged-lists"
]
