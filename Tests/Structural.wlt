(* Tests for Wolfram/Arrays structural operations: ArrayTranspose, ArrayContract,
   ArrayPart, SimplifyArray, ArrayName, ArrayMap, ArrayReplaceAll, ArrayConjugate,
   ArrayAllZeroQ, plus the container-preservation contract they all share.
   Run via Tests/RunTests.wls or TestReport. *)

Needs["Wolfram`Arrays`"]

(* === fixtures === *)

$sparse = SparseArray[{{0, 1}, {2, 0}}]
$dense = Normal[$sparse]
$packed = Developer`ToPackedArray[N[{{1, 2}, {3, 4}}]]
$packedComplex = Developer`ToPackedArray[{1. + 2. I, 3. - 1. I}]
$numeric = NumericArray[{{1., 0.}, {0., 2.}}]

$if = NDSolveValue[{v'[t] == {{0, 1}, {-1, 0}} . v[t], v[0] == {1., 0.}}, v, {t, 0, 1}]
$lazy = $if[tau]

(* A matrix-valued single-coordinate interpolant, built by Interpolation rather
   than NDSolve so its grid values are exact under reinterpolation. *)
$m22If = Interpolation[Table[{t, {{Cos[t], Sin[t]}, {2 t, t^2}}}, {t, 0., 1., .1}]]

$pf = ParametricNDSolveValue[{v'[t] == {{0, pa}, {-pa, 0}} . v[t], v[0] == {1., 0.}}, v, {t, 0, 1}, {pa}]
$pfLazy = $pf[aa][tt]
$pfM = ParametricNDSolveValue[{m'[t] == {{0, pa}, {-pa, 0}} . m[t], m[0] == {{1., 0.}, {0., 1.}}}, m, {t, 0, 1}, {pa}]
$pfLazyM = $pfM[aa][tt]
$fn = Function[fnT, {{Cos[fnT], -Sin[fnT]}, {Sin[fnT], Cos[fnT]}}]
$pw = Piecewise[{{{{1., 2.}, {3., 4.}}, zz < 0}}, {{5., 6.}, {7., 8.}}]

$vec = VectorSymbol["v", 3]
$mat = MatrixSymbol["M", {2, 3}]
$arr = ArraySymbol["T", {2, 3, 4}]
$matC = MatrixSymbol["C", {2, 2}, Complexes]

(* Set fresh so this file does not depend on assumption state from any other
   .wlt: the runner loads every file into one kernel session and the ArrayPart
   test below rewrites the global $Assumptions entry for symB in place. *)
$Assumptions = {Element[symA, Matrices[{2, 2}]], Element[symB, Matrices[{2, 2}]]}


BeginTestSection["structural"]

VerificationTest[
    {Head[ArrayTranspose[$sparse, {2, 1}]], ArrayTranspose[$sparse, {2, 1}] == Transpose[$dense]},
    {SparseArray, True},
    TestID -> "structural-transpose-sparse"
]

VerificationTest[
    ArrayTranspose[$dense, 1 <-> 2],
    Transpose[$dense],
    TestID -> "structural-transpose-twowayrule-explicit"
]

VerificationTest[
    With[{composed = ArrayTranspose[Transpose[$arr, {2, 3, 1}], {2, 3, 1}]},
        {
            MatchQ[composed, Verbatim[Transpose][ArraySymbol["T", {2, 3, 4}], _]],
            ArrayDimensions[composed] === Dimensions[Transpose[Transpose[ConstantArray[0, {2, 3, 4}], {2, 3, 1}], {2, 3, 1}]]
        }
    ],
    {True, True},
    TestID -> "structural-transpose-permutation-composition"
]

(* Composing a permutation with itself gives the identity list {1, 2}, which the
   precedent semantics keep as an explicit trivial Transpose wrapper. *)
VerificationTest[
    With[{composed = ArrayTranspose[Transpose[$mat, {2, 1}], {2, 1}]},
        {composed === Transpose[$mat, {1, 2}], ArrayDimensions[composed]}
    ],
    {True, {2, 3}},
    TestID -> "structural-transpose-composition-identity"
]

(* A permutation that repeats a level takes a diagonal.  Transpose takes down
   the kernel doing that to a SparseArray when no stored entry lies on the
   diagonal - the first three cases, the third a short permutation - and when
   the background fills it, the fifth, so ArrayTranspose reads the diagonal off
   the stored entries.  Every value is the dense Transpose's, the background
   stays the background, and merging levels of unequal length is still
   declined by Transpose itself. *)
VerificationTest[
    With[{
        offDiagonal = SparseArray[{{1, 2} -> 3., {2, 1} -> 4.}, {2, 2}],
        rank3 = SparseArray[{{1, 2, 1} -> 3., {2, 1, 2} -> 4.}, {2, 2, 2}],
        onDiagonal = SparseArray[{{1, 1} -> 2., {1, 2} -> 3.}, {2, 2}],
        background = SparseArray[{{1, 2} -> 3.}, {2, 2}, 1.]
    },
        Append[
            Map[
                {Head[ArrayTranspose[#[[1]], #[[2]]]], Normal[ArrayTranspose[#[[1]], #[[2]]]] === Transpose[Normal[#[[1]]], #[[2]]]} &,
                {{offDiagonal, {1, 1}}, {rank3, {1, 1, 2}}, {rank3, {1, 1}}, {rank3, {1, 2, 1}}, {background, {1, 1}}, {onDiagonal, {1, 1}}}
            ],
            Head[Quiet[ArrayTranspose[SparseArray[{{1, 2} -> 3}, {2, 3}], {1, 1}]]]
        ]
    ],
    Append[ConstantArray[{SparseArray, True}, 6], Transpose],
    TestID -> "structural-transpose-sparse-diagonal-is-read-off-the-stored-entries"
]

(* An explicit matrix contracts to what TensorContract gives it.  A List
   argument is ONE array and numbers its own levels, so the plain nested-List
   form of this matrix traces identically - pinned in Regressions.wlt. *)
VerificationTest[
    ArrayContract[SparseArray[{{1, 2}, {3, 4}}], {{1, 2}}],
    TensorContract[{{1, 2}, {3, 4}}, {{1, 2}}],
    TestID -> "structural-contract-explicit-matches-tensorcontract"
]

VerificationTest[
    With[{contraction = ArrayContract[ArraySymbol["S", {2, 3, 2}], {{1, 3}}]},
        {MatchQ[contraction, _TensorContract], ArrayDimensions[contraction]}
    ],
    {True, {3}},
    TestID -> "structural-contract-symbolic-inactive"
]

VerificationTest[
    With[{contraction = ArrayContract[Inactive[TensorProduct][VectorSymbol["u", 2], VectorSymbol["w", 2]], {{1, 2}}]},
        {MatchQ[contraction, TensorContract[Inactive[TensorProduct][__], _]], ArrayDimensions[contraction]}
    ],
    {True, {}},
    TestID -> "structural-contract-operand-set-tensor-product"
]

VerificationTest[
    ArrayPart[{{1, 2}, {3, 4}}, {1, 2}],
    2,
    TestID -> "structural-part-explicit"
]

VerificationTest[
    ArrayPart[{{1, 2}, {3, 4}}, {All, 2}],
    {2, 4},
    TestID -> "structural-part-explicit-all"
]

VerificationTest[
    ArrayPart[$mat, {1}],
    VectorSymbol["M"[1], {3}, Reals],
    TestID -> "structural-part-matrixsymbol-row"
]

VerificationTest[
    ArrayPart[$mat, {All, 2}],
    VectorSymbol["M"[][2], {2}, Reals],
    TestID -> "structural-part-matrixsymbol-column"
]

VerificationTest[
    ArrayPart[$vec, {2}],
    ArraySymbol["v"[2], {}],
    TestID -> "structural-part-vectorsymbol-element"
]

VerificationTest[
    ArrayPart[$arr, {1}],
    MatrixSymbol["T"[1], {3, 4}, Reals],
    TestID -> "structural-part-arraysymbol-slice"
]

VerificationTest[
    {ArrayPart[symB, {1}], ArrayDimensions[symB]},
    {symB, {2}},
    TestID -> "structural-part-assumption-symbol-reregisters"
]

(* Transpose spells a permutation as the list of the levels, which may stop short,
   as m <-> n, as Cycles and as a number of places to rotate by, and a list that
   repeats a level takes a diagonal.  Every container that has elements answers
   each of them as Transpose does on a list, in a container and not as a node. *)
$block = ArrayReshape[N[Range[27]], {3, 3, 3}]
$blockPermutations = {
    {2, 1, 3}, {3, 1, 2}, {2, 1}, {1}, {}, 1 <-> 2, 1 <-> 3, 1 <-> 1, 0, 1, 2, -1, 7, Cycles[{{1, 2}}], Cycles[{{1, 2, 3}}], Cycles[{}],
    {1, 1}, {1, 1, 1}, {1, 2, 1}, {2, 2, 1}, {1, 1, 2}
}

VerificationTest[
    Map[
        Function[container, Select[$blockPermutations, With[{transposed = ArrayTranspose[container, #]},
            ! ArrayExplicitQ[transposed] || ArrayMaterialize[transposed] =!= Transpose[$block, #]
        ] &]],
        {
            $block,
            SparseArray[$block],
            NumericArray[$block, "Real64"],
            QuantityArray[$block, "Meters"],
            Dataset[$block],
            ArrayObject[NumericArray[$block, "Real64"]]
        }
    ],
    ConstantArray[{}, 6],
    TestID -> "structural-transpose-every-spelling"
]

VerificationTest[
    {
        Select[$blockPermutations, ArrayMaterialize[ArrayTranspose[Inactive[ArrayReshape][Flatten[$block], {3, 3, 3}], #]] =!= Transpose[$block, #] &],
        Select[$blockPermutations, With[{transposed = ArrayTranspose[Function[u, Evaluate[u $block]], #]},
            ! ArrayLazyQ[transposed] || transposed[1.] =!= Transpose[$block, #]
        ] &],
        ArrayTranspose[Function[u, SparseArray[{{1, 2} -> u, {2, 1} -> 4.}, {2, 2}]], {1, 1}][3.] // Normal
    },
    {{}, {}, {0, 0}},
    TestID -> "structural-transpose-every-spelling-of-a-tree-and-a-function"
]

(* A transpose of a transpose is one, whichever way each is spelled. *)
VerificationTest[
    With[{symbol = ArraySymbol["T", {3, 3, 3}]},
        Select[
            Tuples[$blockPermutations, 2],
            Quiet[Function[{inner, outer}, With[{expected = Transpose[Transpose[$block, inner], outer], nested = ArrayTranspose[Transpose[symbol, inner], outer]},
                ArrayQ[expected] && (ArrayDimensions[nested] =!= Dimensions[expected] || ArrayMaterialize[nested /. symbol -> $block] =!= expected)
            ]] @@ #] &
        ]
    ],
    {},
    TestID -> "structural-transpose-of-a-transpose"
]

VerificationTest[
    {
        ArrayTranspose[Transpose[$mat], 1 <-> 2],
        ArrayTranspose[ArrayTranspose[$arr, {2, 1}], 1 <-> 3],
        ArrayTranspose[Transpose[unknown, {2, 1}], 1 <-> 2],
        ArrayTranspose[Transpose[unknown, 1], 1]
    },
    {$mat, Transpose[$arr, {2, 3, 1}], unknown, Transpose[Transpose[unknown, 1], 1]},
    TestID -> "structural-transpose-of-a-symbolic-transpose"
]

VerificationTest[
    {
        ArrayTranspose[QuantityArray[{{1., 2.}, {3., 4.}}, "Meters"], {1, 1}],
        ArrayTranspose[QuantityArray[{{1., 2.}, {3., 4.}}, {"Meters", "Seconds"}], {1, 1}]
    },
    {QuantityArray[{1., 4.}, "Meters"], QuantityArray[{1., 4.}, {"Meters", "Seconds"}]},
    TestID -> "structural-transpose-diagonal-of-quantities"
]

(* The diagonal of a SparseArray that stores nothing on it is what Transpose takes
   down the kernel over, in a deferred tree as well as at the call. *)
VerificationTest[
    With[{offDiagonal = SparseArray[{{1, 2} -> 3., {2, 1} -> 4.}, {2, 2}]},
        {
            ArrayDimensions[Inactive[Transpose][offDiagonal, {1, 1}]],
            Normal[ArrayMaterialize[Inactive[Transpose][offDiagonal, {1, 1}]]],
            ArrayMaterialize[Inactive[Dot][Inactive[Transpose][offDiagonal, {1, 1}], {1., 1.}]]
        }
    ],
    {{2}, {0, 0}, 0},
    SameTest -> (Most[#1] === Most[#2] && Last[#1] == Last[#2] &),
    TestID -> "structural-transpose-deferred-sparse-diagonal"
]

(* An index acts on the first level that no index before it has settled, for every
   kind of index and in every container that has elements: a position after an
   All, a Span or a list of positions addresses the level after the kept one. *)
$cube = ArrayReshape[N[Range[64]], {4, 4, 4}]
$cubeParts = With[{indices = {2, -1, All, 2 ;; 3, ;; ;; 2, {1, 3}}},
    Join[Tuples[indices, 1], Tuples[indices, 2], Tuples[indices, 3]]
]

VerificationTest[
    Map[
        Function[container, Select[$cubeParts, With[{part = ArrayPart[container, #]},
            If[ArrayContainerQ[part], ArrayMaterialize[part], part] =!= Part[$cube, Sequence @@ #]
        ] &]],
        {
            $cube,
            SparseArray[$cube],
            NumericArray[$cube, "Real64"],
            Dataset[$cube],
            ArrayObject[$cube],
            Inactive[ArrayReshape][Flatten[$cube], {4, 4, 4}]
        }
    ],
    ConstantArray[{}, 6],
    TestID -> "structural-part-every-index-at-its-level"
]

VerificationTest[
    With[{quantities = QuantityArray[$cube, "Meters"], function = Function[u, Evaluate[u $cube]]},
        {
            Select[$cubeParts, ArrayPart[quantities, #] =!= Part[quantities, Sequence @@ #] &],
            Select[Take[$cubeParts, 42], ArrayReplaceAll[ArrayPart[function, #], u -> 1.] =!= Part[$cube, Sequence @@ #] &]
        }
    ],
    {{}, {}},
    TestID -> "structural-part-every-index-of-quantities-and-a-function"
]

(* Part answers for the expression and not for the array where it gives a row of a
   table, an event, or the argument of a symbolic array. *)
VerificationTest[
    {
        ArrayPart[Tabular[{{1., 2.}, {3., 4.}}], {2}],
        ArrayPart[Tabular[{{1., 2.}, {3., 4.}}], {2, {2, 1}}],
        ArrayPart[EventSeries[{5., 6., 7.}, {{0, 1, 2}}], {2}],
        ArrayPart[CreateDataStructure["DynamicArray", {5., 6., 7.}], {2 ;; 3}],
        ArrayPart[SymbolicIdentityArray[{3}], {2}],
        ArrayPart[SymbolicDeltaProductArray[{2, 2, 2}, {{1, 2, 3}}], {2, All, 2}],
        ArrayPart[SymbolicOnesArray[{2, 3}], {1}]
    },
    {{3., 4.}, {4., 3.}, 6., {6., 7.}, {0, 1, 0}, {0, 1}, {1, 1, 1}},
    TestID -> "structural-part-of-the-array-and-not-of-the-expression"
]

(* The name of a symbolic slice says which slice it is: read back over the values,
   one application at a time with an empty one for each level kept before it, it
   gives the part, and the slice has the dimensions of the part. *)
VerificationTest[
    Module[{read, kept, head},
        read["T"] = $cube;
        read[name_] := (
            {kept, head} = {0, Head[name]};
            While[head =!= "T" && Length[head] === 0, {kept, head} = {kept + 1, Head[head]}];
            Part[read[head], ##] & @@ Append[ConstantArray[All, kept], First[name]]
        );
        Select[$cubeParts, Function[is, With[{slice = ArrayPart[ArraySymbol["T", {4, 4, 4}], is], part = Part[$cube, Sequence @@ is]},
            read[ArrayName[slice]] =!= part || ArrayDimensions[slice] =!= Dimensions[part]
        ]]]
    ],
    {},
    TestID -> "structural-part-symbolic-every-index-at-its-level"
]

VerificationTest[
    {
        ArrayPart[$arr, {All, 2}],
        ArrayPart[$arr, {All, 2, 3}],
        ArrayPart[$mat, {1 ;; 2, 3}],
        ArrayPart[$mat, {{2, 1}}],
        ArrayPart[MatrixSymbol["N", {n, m}], {All, 2}],
        ArrayPart[VectorSymbol["w", n], {2}],
        ArrayPart[VectorSymbol["w", n], {2 ;; 5}],
        ArrayPart[$mat, {All, 2 ;; 1}]
    },
    {
        MatrixSymbol["T"[][2], {2, 4}, Reals],
        VectorSymbol["T"[][2][][3], {2}, Reals],
        VectorSymbol["M"[1 ;; 2][][3], {2}, Reals],
        MatrixSymbol["M"[{2, 1}], {2, 3}, Reals],
        VectorSymbol["N"[][2], {n}, Reals],
        ArraySymbol["w"[2], {}],
        VectorSymbol["w"[2 ;; 5], {4}],
        {{}, {}}
    },
    TestID -> "structural-part-symbolic-forms"
]

(* A specification that names no part leaves the call as it is, and a symbol
   registered in $Assumptions with the dimensions it had. *)
VerificationTest[
    {
        Map[Head[ArrayPart[$mat, #]] &, {{3}, {1, 4}, {1, 2, 1}, {5 ;; 6}, {{1, 7}}}],
        Head[ArrayPart[MatrixSymbol["N", {n, m}], {2 ;;}]],
        Head[ArrayPart[symA, {1, 5}]],
        ArrayDimensions[symA]
    },
    {ConstantArray[ArrayPart, 5], ArrayPart, ArrayPart, {2, 2}},
    TestID -> "structural-part-symbolic-that-is-not-there"
]

VerificationTest[
    SimplifyArray[Inactive[Transpose][$mat, {}]],
    $mat,
    TestID -> "structural-simplify-trivial-transpose"
]

VerificationTest[
    SimplifyArray[Inactive[TensorProduct][$mat]],
    $mat,
    TestID -> "structural-simplify-singleton-tensorproduct"
]

(* A singleton inactive product is its OPERAND, and the operand is handed back
   whole.  Mapping over it instead descends into a container and rebuilds it
   from its parts, which for a SparseArray is a list of sparse rows. *)
VerificationTest[
    With[{simplified = SimplifyArray[Inactive[TensorProduct][$sparse]]},
        {Head[simplified], simplified === $sparse}
    ],
    {SparseArray, True},
    TestID -> "structural-simplify-singleton-tensorproduct-keeps-the-container"
]

(* The ACTIVE spelling is the opposite case: TensorProduct is Flat, so the
   pattern binds the whole product and the map is the recursion through its
   operands. *)
VerificationTest[
    SimplifyArray[TensorProduct[Inactive[Transpose][$mat, {}], VectorSymbol["uS", 2]]],
    TensorProduct[$mat, VectorSymbol["uS", 2]],
    TestID -> "structural-simplify-active-tensorproduct-recurses-through-operands"
]

VerificationTest[
    {ArrayName[$mat], ArrayName[VectorSymbol[nameV, 3]], ArrayName[symA], ArrayName[{1, 2}]},
    {"M", nameV, symA, None},
    TestID -> "structural-name"
]

VerificationTest[
    With[{mapped = ArrayMap[#^2 &, $sparse]},
        {Head[mapped], Normal[mapped]}
    ],
    {SparseArray, {{0, 1}, {4, 0}}},
    TestID -> "structural-map-sparse-element-level"
]

VerificationTest[
    With[{mapped = ArrayMap[#^2 &, $sparse, {2}]},
        {Head[mapped], Normal[mapped]}
    ],
    {SparseArray, {{0, 1}, {4, 0}}},
    TestID -> "structural-map-sparse-rank-level"
]

VerificationTest[
    ArrayMap[Total, $sparse, {1}],
    {1, 2},
    TestID -> "structural-map-sparse-densifies-off-element-level"
]

VerificationTest[
    ArrayMap[# + 1 &, {{1, 2}, {3, 4}}],
    {{2, 3}, {4, 5}},
    TestID -> "structural-map-plain-list"
]

VerificationTest[
    ArrayMap[# * 2 &, $numeric],
    {{2., 0.}, {0., 4.}},
    TestID -> "structural-map-numericarray-densifies"
]

(* The levels are those of the array.  An entry is mapped whole, whatever levels
   the expression has inside. *)
VerificationTest[
    With[{entries = {{x^2, y + z}, {1, 2 w}}},
        {
            ArrayMap[f, First[entries]],
            Map[ArrayMap[f, #] === {{f[x^2], f[y + z]}, {f[1], f[2 w]}} &, {entries, Dataset[entries], Inactive[Transpose][Transpose[entries], {2, 1}]}],
            Normal[ArrayMap[f, SparseArray[entries]]],
            Map[ArrayMap[f, entries, #] &, {{-2}, -1, 1, {3}, {-3}, {0, 1}}]
        }
    ],
    With[{rows = {f[{x^2, y + z}], f[{1, 2 w}]}},
        {
            {f[x^2], f[y + z]},
            {True, True, True},
            {{f[x^2], f[y + z]}, {f[1], f[2 w]}},
            {rows, {f[{f[x^2], f[y + z]}], f[{f[1], f[2 w]}]}, rows, {{x^2, y + z}, {1, 2 w}}, f[{{x^2, y + z}, {1, 2 w}}], f[rows]}
        }
    ],
    TestID -> "structural-map-counts-the-levels-of-the-array"
]

(* Rows of different lengths make no array, and Map counts the levels. *)
VerificationTest[
    {ArrayMap[f, {{1, 2}, {3}}], ArrayMap[f, {{1, 2}, {3}}, {1}], ArrayMap[f, {1, {2, 3}}]},
    {{{f[1], f[2]}, {f[3]}}, {f[{1, 2}], f[{3}]}, {f[1], {f[2], f[3]}}},
    TestID -> "structural-map-of-a-ragged-list"
]

(* A non-numeric-valued f leaves a lazy container unevaluated; a symbolic
   container applies f to the whole container at element level. *)
VerificationTest[
    {Head[ArrayMap[f0, $lazy]], ArrayMap[f0, $mat], Head[ArrayMap[f0, $mat, {1}]]},
    {ArrayMap, f0[$mat], ArrayMap},
    TestID -> "structural-map-lazy-symbolic"
]

VerificationTest[
    With[{substituted = ArrayReplaceAll[$lazy, tau -> 0.5]},
        {
            Developer`PackedArrayQ[substituted] || VectorQ[substituted, NumberQ],
            substituted == $if[0.5]
        }
    ],
    {True, True},
    TestID -> "structural-replaceall-lazy-one-shot-evaluation"
]

VerificationTest[
    With[{substituted = ArrayReplaceAll[SparseArray[{1 -> x1}, 3], x1 -> 2]},
        {Head[substituted], Normal[substituted]}
    ],
    {SparseArray, {2, 0, 0}},
    TestID -> "structural-replaceall-sparse-explicit-values"
]

(* The rules reach the elements of a NumericArray, which keeps its type where it
   can hold what they give.  Without numbers it is a list. *)
VerificationTest[
    With[{a = NumericArray[{{1, 2}, {3, 4}}, "Integer8"]},
        {
            Map[{NumericArrayType[#], Normal[#]} &, {ArrayReplaceAll[a, 3 -> 5], ArrayReplaceAll[a, 9 -> 5], ArrayReplaceAll[NumericArray[{1., 2.}, "Real32"], 2. -> 0.5]}],
            Normal[ArrayReplaceAll[a, 3 -> 1000]],
            ArrayReplaceAll[a, 3 -> x]
        }
    ],
    {
        {{"Integer8", {{1, 2}, {5, 4}}}, {"Integer8", {{1, 2}, {3, 4}}}, {"Real32", {1., 0.5}}},
        {{1, 2}, {1000, 4}},
        {{1, 2}, {x, 4}}
    },
    TestID -> "structural-replaceall-numericarray"
]

VerificationTest[
    ArrayReplaceAll[$mat, "M" -> "M2"],
    MatrixSymbol["M2", {2, 3}],
    TestID -> "structural-replaceall-symbolic"
]

VerificationTest[
    With[{conjugated = ArrayConjugate[SparseArray[{1 -> I, 2 -> 2}, 3]]},
        {Head[conjugated], Normal[conjugated]}
    ],
    {SparseArray, {-I, 2, 0}},
    TestID -> "structural-conjugate-sparse"
]

VerificationTest[
    {Developer`PackedArrayQ[ArrayConjugate[$packedComplex]], ArrayConjugate[$packedComplex] == Conjugate[{1. + 2. I, 3. - 1. I}]},
    {True, True},
    TestID -> "structural-conjugate-packed"
]

VerificationTest[
    {Head[ArrayConjugate[$numeric]], Normal[ArrayConjugate[$numeric]] == Normal[$numeric]},
    {NumericArray, True},
    TestID -> "structural-conjugate-numericarray"
]

VerificationTest[
    With[{conjugates = Map[ArrayConjugate, {NumericArray[{1, 2}, "Integer8"], NumericArray[{1., 2.}, "Real32"], NumericArray[{1. + 2. I, 3.}, "ComplexReal32"]}]},
        {Map[NumericArrayType, conjugates], Map[Normal, conjugates]}
    ],
    {{"Integer8", "Real32", "ComplexReal32"}, {{1, 2}, {1., 2.}, {1. - 2. I, 3. + 0. I}}},
    TestID -> "structural-conjugate-keeps-the-type-of-a-numericarray"
]

VerificationTest[
    MatchQ[ArrayConjugate[$matC], _Conjugate],
    True,
    TestID -> "structural-conjugate-symbolic-inactive"
]

VerificationTest[
    TrueQ[Max[Abs[(ArrayConjugate[$lazy] /. tau -> 0.5) - Conjugate[$if[0.5]]]] < 1*^-4],
    True,
    TestID -> "structural-conjugate-lazy-materializes"
]

VerificationTest[
    {
        ArrayAllZeroQ[SparseArray[{}, {2, 2}]],
        ArrayAllZeroQ[{{0, 0}, {0, 0}}],
        ArrayAllZeroQ[{{0, 1}}],
        ArrayAllZeroQ[SparseArray[{1 -> x1}, 3]],
        ArrayAllZeroQ[$lazy],
        ArrayAllZeroQ[$mat]
    },
    {True, True, False, False, False, False},
    TestID -> "structural-allzeroq"
]

EndTestSection[]


BeginTestSection["structural - the operand set"]

(* An operand SET is spelled Inactive[TensorProduct][a1, a2, ...] and its pairs
   number the levels of the operands CONCATENATED, so a two-operand node at
   {{2, 3}} is the matrix product.  A List argument is one array and numbers its
   own levels, which is why the set needs a head of its own.  Every value below
   is the operands' own arithmetic - Dot, TensorContract, a hand sum - never the
   contraction being tested. *)

$opA = SparseArray[{{1, 2}, {3, 4}}]
$opB = SparseArray[{{5, 6}, {7, 8}}]

(* The operands are contracted against each other and the tensor product is
   never built, which is what keeps the container: sparse against sparse is the
   SparseArray that SparseArray arithmetic gives. *)
VerificationTest[
    With[{contraction = ArrayContract[Inactive[TensorProduct][$opA, $opB], {{2, 3}}]},
        {Head[contraction], Normal[contraction], Normal[contraction] === Normal[$opA] . Normal[$opB]}
    ],
    {SparseArray, {{19, 22}, {43, 50}}, True},
    TestID -> "operandset-sparse-pair-contracts-to-a-sparsearray"
]

(* Packed operands give a packed result and exact ones stay exact, both for the
   same reason: each pairwise contraction is arithmetic on the operands. *)
VerificationTest[
    With[{
        packed = ArrayContract[
            Inactive[TensorProduct][Developer`ToPackedArray[{{1., 2.}, {3., 4.}}], Developer`ToPackedArray[{{5., 6.}, {7., 8.}}]],
            {{2, 3}}
        ],
        exact = ArrayContract[Inactive[TensorProduct][{{1/2, 1/3}, {1/4, 1/5}}, {{1/6, 1/7}, {1/8, 1/9}}], {{2, 3}}]
    },
        {Developer`PackedArrayQ[packed, Real], packed, exact}
    ],
    {True, {{19., 22.}, {43., 50.}}, {{1/8, 41/378}, {1/15, 73/1260}}},
    TestID -> "operandset-packed-stays-packed-and-exact-stays-exact"
]

(* A QuantityArray set gives a QuantityArray carrying the PRODUCT of the units,
   which is the unit the contracted magnitudes are in. *)
VerificationTest[
    ArrayContract[
        Inactive[TensorProduct][
            QuantityArray[{{1., 2.}, {3., 4.}}, "Meters"],
            QuantityArray[{{5., 6.}, {7., 8.}}, "Seconds"]
        ],
        {{2, 3}}
    ],
    QuantityArray[{{19., 22.}, {43., 50.}}, "Meters" "Seconds"],
    TestID -> "operandset-quantityarray-pair-carries-the-product-of-the-units"
]

(* A single structured operand keeps its structure, and on EVERY index pair, not
   only the symmetric one.  A one-operand node has no product to keep its
   operand out of, so the operand is contracted bare and reaches the same native
   path the bare container does; wrapped in a product instead, the kernel drives
   the atom's symmetry through a permutation that is not one and does not come
   back, for five of these six pairs. *)
VerificationTest[
    With[{s = SymmetrizedArray[{{1, 1, 2, 2} -> 3., {1, 2, 1, 2} -> 5.}, {2, 2, 2, 2}, Symmetric[{1, 2}]]},
        Map[
            {
                Head[ArrayContract[Inactive[TensorProduct][s], {#}]],
                Normal[ArrayContract[Inactive[TensorProduct][s], {#}]] === TensorContract[Normal[s], {#}],
                ArrayContract[Inactive[TensorProduct][s], {#}] === ArrayContract[s, {#}]
            } &,
            {{1, 2}, {3, 4}, {1, 3}, {2, 4}, {1, 4}, {2, 3}}
        ]
    ],
    ConstantArray[{SymmetrizedArray, True, True}, 6],
    TestID -> "operandset-single-structured-operand-keeps-its-structure"
]

(* The one-operand node and the bare container are the SAME call on every tier,
   the wrapper having nothing to do on one operand: a SparseArray keeps its
   head, a packed array stays packed, and a symbolic operand gives the same
   inactive node either way. *)
VerificationTest[
    {
        ArrayContract[Inactive[TensorProduct][$opA], {{2}}] === ArrayContract[$opA, {{2}}],
        ArrayContract[Inactive[TensorProduct][$opA], {{1, 2}}] === ArrayContract[$opA, {{1, 2}}],
        Developer`PackedArrayQ[ArrayContract[Inactive[TensorProduct][Developer`ToPackedArray[{{1., 2.}, {3., 4.}}]], {{2}}]],
        ArrayContract[Inactive[TensorProduct][MatrixSymbol["Ms1", {2, 2}]], {{1, 2}}] ===
            ArrayContract[MatrixSymbol["Ms1", {2, 2}], {{1, 2}}]
    },
    {True, True, True, True},
    TestID -> "operandset-one-operand-node-is-the-bare-contraction"
]

(* A specification TensorContract cannot act on comes back as the inert node it
   already is, and the product is NOT built to discover that: activating it
   would materialize every element of the outer product to arrive at the same
   answer.  The ByteCount is the check - a built product of two 40x40 operands
   is 40^4 machine reals. *)
VerificationTest[
    With[{d = ConstantArray[1., {40, 40}]},
        Map[
            Quiet[ByteCount[ArrayContract[Inactive[TensorProduct][d, d], #]]] < 10^6 &,
            {{{2, 9}}, {{1, 2}, {2, 3}}}
        ]
    ],
    {True, True},
    TestID -> "operandset-unactionable-specification-never-builds-the-product"
]

(* The two dense LIMITS of contracting the operands pairwise, stated rather than
   promised away: two structured atoms give the dense array their own product
   gives, and a SparseArray with a non-zero background is dense before it is
   contracted at all.  Buying either back would mean building the tensor
   product, which is the cost the node exists to avoid. *)
VerificationTest[
    With[{
        s = SymmetrizedArray[{{1, 1} -> 1., {1, 2} -> 2.}, {3, 3}, Symmetric[{1, 2}]],
        bg = SparseArray[{{1, 1} -> 2.}, {2, 2}, 1.]
    },
        {
            Head[ArrayContract[Inactive[TensorProduct][s, s], {{2, 3}}]],
            ArrayContract[Inactive[TensorProduct][s, s], {{2, 3}}] === Normal[s] . Normal[s],
            Head[ArrayContract[Inactive[TensorProduct][bg, $opA], {{2, 3}}]],
            ArrayContract[Inactive[TensorProduct][bg, $opA], {{2, 3}}] === Normal[bg] . Normal[$opA]
        }
    ],
    {List, True, List, True},
    TestID -> "operandset-dense-limits-of-the-pairwise-route"
]

(* Three operands and two groups chain, the rank being arithmetic on the operand
   ranks rather than anything read off a product that is never built. *)
VerificationTest[
    With[{contraction = ArrayContract[Inactive[TensorProduct][$opA, $opB, $opA], {{2, 3}, {4, 5}}]},
        {Head[contraction], Normal[contraction], Normal[contraction] === Normal[$opA] . Normal[$opB] . Normal[$opA]}
    ],
    {SparseArray, {{85, 126}, {193, 286}}, True},
    TestID -> "operandset-three-operands-chain-through-two-groups"
]

(* The three shapes a group list can take besides a plain product: consuming
   every slot leaves a scalar, a group INSIDE one operand traces it and scales
   the rest, and an empty group list contracts nothing and is the outer product
   the pairs would otherwise index. *)
VerificationTest[
    With[{node = Inactive[TensorProduct][$opA, $opB]},
        {
            ArrayContract[node, {{1, 3}, {2, 4}}],
            Normal[ArrayContract[node, {{1, 2}}]],
            ArrayDimensions[ArrayContract[node, {}]],
            Normal[ArrayContract[node, {}]] === Outer[Times, Normal[$opA], Normal[$opB]]
        }
    ],
    {70, {{25, 30}, {35, 40}}, {2, 2, 2, 2}, True},
    TestID -> "operandset-full-contraction-trace-and-empty-group-list"
]

(* An operand that TensorContract has no evaluation on is materialized one pass
   before any of this: a nested node is such an operand, and left standing it
   would be read as a lazy operand with no lazy container to expand, re-emitting
   the very call it was given. *)
VerificationTest[
    With[{contraction = ArrayContract[
        Inactive[TensorProduct][TensorContract[Inactive[TensorProduct][$opA, $opA], {{2, 3}}], $opA],
        {{2, 3}}
    ]},
        {Head[contraction], Normal[contraction] === Normal[$opA] . Normal[$opA] . Normal[$opA]}
    ],
    {SparseArray, True},
    TestID -> "operandset-nested-node-operand-is-materialized-first"
]

(* An operand with a dimension of 0 empties the contraction whatever the other
   operands are, and on every tier: the short-circuit is taken over the operands
   themselves, not over whichever form the contraction would otherwise leave. *)
VerificationTest[
    {
        ArrayContract[Inactive[TensorProduct][{}, VectorSymbol["u", 2]], {{1, 2}}],
        ArrayContract[Inactive[TensorProduct][{}, Function[zdT, {zdT, 2 zdT}]], {{1, 2}}]
    },
    {{}, {}},
    TestID -> "operandset-zero-dimension-operand-empties-every-tier"
]

(* THE REFUSAL.  A List that names an operand set is DECLINED rather than
   answered, the single-array reading of such a list being a silent wrong
   answer rather than a refusal: a list of two SparseArrays is ArrayQ, and
   reading it as one rank-3 array gives a clean rank-1 container holding the
   answer to a question nobody asked.  A list holds
   a set when at least one element is a container and not every element is a
   plain List - a nested-List matrix is all Lists and stays one array, while a
   container beside a bare scalar or a string names a set as plainly as two
   containers do, and answering those leaks TensorContract's own rectangularity
   messages for a symbol the caller never typed. *)
VerificationTest[
    {
        MatchQ[ArrayContract[{$opA, $opB}, {{2, 3}}], _ArrayContract],
        MatchQ[ArrayContract[{Normal[$opA], $opB}, {{2, 3}}], _ArrayContract]
    },
    {True, True},
    {ArrayContract::operands, ArrayContract::operands},
    TestID -> "operandset-list-of-containers-declines-with-its-message"
]

(* A container beside a non-container is the mistake a rank-0 operand invites,
   and it names a set as plainly.  Answered as one array it reaches
   TensorContract's rectangularity messages instead of this one. *)
VerificationTest[
    {
        MatchQ[ArrayContract[{2, $opA}, {{1, 2}}], _ArrayContract],
        MatchQ[ArrayContract[{$opA, "x"}, {{1, 2}}], _ArrayContract]
    },
    {True, True},
    {ArrayContract::operands, ArrayContract::operands},
    TestID -> "operandset-container-beside-a-non-container-declines-too"
]

VerificationTest[
    MatchQ[ArrayContract[{$opA}, {{1, 2}}], _ArrayContract],
    True,
    {ArrayContract::operands},
    TestID -> "operandset-one-element-list-declines-too"
]

(* A DECLINED CALL IS NOT AN ARRAY.  The refusal leaves the call as written,
   which is this paclet's refusal protocol, and the classification table and the
   contraction shape both ask the same operand-set predicate, so nothing reads
   the untouched expression as a container: it has no tier, no dimensions and no
   materialization, and the reading that was withheld cannot be re-derived
   through an accessor. *)
VerificationTest[
    With[{declined = Quiet[ArrayContract[{$opA, $opB}, {{2, 3}}]]},
        {
            ArrayContainerQ[declined],
            ArrayTier[declined],
            ArrayDimensions[declined],
            MatchQ[ArrayMaterialize[declined], _ArrayMaterialize],
            MatchQ[ArrayMap[fD, declined], _ArrayMap]
        }
    ],
    {False, Missing["NotAContainer"], {}, True, True},
    TestID -> "operandset-declined-call-is-not-a-container"
]

(* Normal densifies every operand of a declined call to a plain List, and the
   densified call is the legitimate single-array spelling, which answers - so
   left to Normal's own recursion the withheld reading would be re-derived
   without a message.  The declined call answers Normal itself instead, its
   operands still the containers they were. *)
VerificationTest[
    MatchQ[
        Normal[Quiet[ArrayContract[{$opA, $opB}, {{2, 3}}]]],
        HoldPattern[ArrayContract[{_SparseArray, _SparseArray}, {{2, 3}}]]
    ],
    True,
    TestID -> "operandset-normal-of-a-declined-call-does-not-rederive-the-reading"
]

(* The single-array reading is untouched where a List really is one array, and
   the two spellings of that array agree, which is what the refusal protects. *)
VerificationTest[
    {
        ArrayContract[{{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}, {{2, 3}}],
        Normal[ArrayContract[SparseArray[{{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}], {{2, 3}}]]
    },
    {{5, 13}, {5, 13}},
    TestID -> "operandset-a-list-of-plain-lists-is-still-one-array"
]

EndTestSection[]


(* === Delta operands ===

   A SymbolicDeltaProductArray, a SymbolicIdentityArray and a SymbolicOnesArray
   are contracted by identifying the indices they tie together, and are never
   expanded.  Every value below is checked against the operands' own arithmetic
   on their dense forms - Normal, TensorProduct, Dot - never against the
   contraction being tested. *)

BeginTestSection["structural - delta operands"]

(* A k-way delta on two-valued indices has two nonzero entries out of 2^k, and
   contracting one of its indices with a vector leaves the (k-1)-way delta
   scaled by that vector: two entries, where the dense contraction writes
   2^(k-1).  The ByteCount is the check - 2^23 machine reals is 64MB. *)
VerificationTest[
    With[{r = ArrayContract[
            Inactive[TensorProduct][SymbolicDeltaProductArray[ConstantArray[2, 24], {Range[24]}], {0.3, 0.7}],
            {{1, 25}}
        ]},
        {
            Head[r],
            Dimensions[r],
            r["NonzeroPositions"] === {ConstantArray[1, 23], ConstantArray[2, 23]},
            r["NonzeroValues"],
            ByteCount[r] < 10^4
        }
    ],
    {SparseArray, ConstantArray[2, 23], True, {0.3, 0.7}, True},
    TestID -> "delta-k-way-delta-against-a-vector-stays-two-entries"
]

(* Deltas alone contract to a delta: two identities compose to the identity,
   two three-way deltas sharing an index join into a four-way one, a full trace
   is a number, and a partial trace is the remaining identity scaled by the
   dimension traced out, a SparseArray since nothing scales a delta in place. *)
VerificationTest[
    {
        ArrayContract[Inactive[TensorProduct][SymbolicIdentityArray[{2, 3}], SymbolicIdentityArray[{2, 3}]], {{3, 5}, {4, 6}}],
        ArrayContract[
            Inactive[TensorProduct][SymbolicDeltaProductArray[{2, 2, 2}, {{1, 2, 3}}], SymbolicDeltaProductArray[{2, 2, 2}, {{1, 2, 3}}]],
            {{3, 4}}
        ],
        ArrayContract[SymbolicIdentityArray[{2, 3}], {{1, 3}, {2, 4}}],
        With[{r = ArrayContract[SymbolicIdentityArray[{2, 3}], {{1, 3}}]}, {Head[r], Normal[r] === 2 IdentityMatrix[3]}]
    },
    {
        SymbolicIdentityArray[{2, 3}],
        SymbolicDeltaProductArray[{2, 2, 2, 2}, {{1, 2, 3, 4}}],
        6,
        {SparseArray, True}
    },
    TestID -> "delta-deltas-alone-contract-to-a-delta"
]

(* A slot in no group is unconstrained, and a SymbolicOnesArray is the delta
   with no groups at all: summing an index no operand carries is a factor of
   its dimension, and an output index no operand carries is an axis of ones. *)
VerificationTest[
    {
        ArrayContract[SymbolicDeltaProductArray[{2, 2, 2}, {{1, 3}}], {{1, 3}}],
        ArrayContract[Inactive[TensorProduct][SymbolicOnesArray[{3}], {1, 2, 3}], {{1, 2}}],
        ArrayContract[Inactive[TensorProduct][SymbolicOnesArray[{2, 3}], {1, 2, 3}], {{2, 3}}]
    },
    {
        TensorContract[Normal[SymbolicDeltaProductArray[{2, 2, 2}, {{1, 3}}]], {{1, 3}}],
        Normal[SymbolicOnesArray[{3}]] . {1, 2, 3},
        Normal[SymbolicOnesArray[{2, 3}]] . {1, 2, 3}
    },
    TestID -> "delta-unconstrained-slots-and-ones-are-factors-and-axes-of-ones"
]

(* The identity against a matrix is the matrix, and a packed one comes back
   packed: the node the identity arrives in has unpacked it, the evaluator
   unpacking every packed array beside a symbolic delta, and the contraction
   packs it again. *)
VerificationTest[
    With[{m = Developer`ToPackedArray[{{1., 2.}, {3., 4.}}]},
        With[{r = ArrayContract[Inactive[TensorProduct][SymbolicIdentityArray[{2}], m], {{2, 3}}]},
            {r, Developer`PackedArrayQ[r]}
        ]
    ],
    {{{1., 2.}, {3., 4.}}, True},
    TestID -> "delta-identity-against-a-matrix-is-the-matrix-packed"
]

(* A delta tying a slot of one operand to a slot of another while keeping a leg
   of its own makes that index a BATCH index of the pair: x[b, q, r] against
   y[b, r, s] is a matrix product per b, with the delta's leg last.  The pair is
   multiplied block by block rather than through its tensor product, and the
   shapes cover each way the blocks are multiplied - a single block, many blocks
   of a few entries, a few large blocks, and sparse operands, which stay sparse. *)
VerificationTest[
    BlockRandom[
        SeedRandom[7];
        Map[
            Function[shape,
                With[{x = RandomReal[1, shape[[{1, 2, 3}]]], y = RandomReal[1, shape[[{1, 3, 4}]]],
                        d = SymbolicDeltaProductArray[ConstantArray[shape[[1]], 3], {{1, 2, 3}}]},
                    With[{want = Transpose[MapThread[Dot, {x, y}], {3, 1, 2}]},
                        {
                            Max[Abs[ArrayContract[Inactive[TensorProduct][x, y, d], {{1, 7}, {4, 8}, {3, 5}}] - want]] < 10^-12,
                            With[{r = ArrayContract[
                                    Inactive[TensorProduct][SparseArray[Round[x]], SparseArray[Round[y]], d],
                                    {{1, 7}, {4, 8}, {3, 5}}
                                ]},
                                {Head[r], Normal[r] === Transpose[MapThread[Dot, {Round[x], Round[y]}], {3, 1, 2}]}
                            ]
                        }
                    ]
                ]
            ],
            {{1, 3, 2, 4}, {300, 1, 2, 2}, {300, 3, 2, 3}, {3, 16, 4, 70}}
        ]
    ],
    ConstantArray[{True, {SparseArray, True}}, 4],
    TestID -> "delta-a-shared-kept-index-is-a-batch-index-of-the-pair"
]

(* One delta tying an index of three operands is a hyperedge: summed when the
   delta has no leg of its own, kept as the leg when it has one. *)
VerificationTest[
    With[{x = {{1, -2, 3, 0}, {2, 1, -1, 4}, {0, 3, 2, -2}}, y = {{1, 0, 2, -1, 3}, {-2, 1, 0, 2, 1}, {3, -1, 1, 0, 2}}, z = {2, -1, 3}},
        {
            ArrayContract[
                Inactive[TensorProduct][x, y, z, SymbolicDeltaProductArray[{3, 3, 3}, {{1, 2, 3}}]],
                {{1, 6}, {3, 7}, {5, 8}}
            ] === Sum[z[[b]] TensorProduct[x[[b]], y[[b]]], {b, 3}],
            ArrayContract[
                Inactive[TensorProduct][x, y, z, SymbolicDeltaProductArray[{3, 3, 3, 3}, {{1, 2, 3, 4}}]],
                {{1, 6}, {3, 7}, {5, 8}}
            ] === Transpose[Table[z[[b]] TensorProduct[x[[b]], y[[b]]], {b, 3}], {3, 1, 2}]
        }
    ],
    {True, True},
    TestID -> "delta-a-hyperedge-across-three-operands-is-summed-or-kept"
]

(* A summed hyperedge needs no delta to be contracted by its index: a group of
   three or more slots over several operands gives the contraction of the
   product without the product being built, whose entries number 10^12 for the
   first of these. *)
VerificationTest[
    Block[{u, v, w, a, b},
        BlockRandom[
            {u, v, w} = RandomReal[1, {3, 10^4}]; {a, b} = RandomReal[1, {2, 300, 40}],
            RandomSeeding -> 5
        ];
        MemoryConstrained[
            {
                Abs[ArrayContract[Inactive[TensorProduct][u, v, w], {{1, 2, 3}}] - Total[u v w]] < 10^-8,
                Max[Abs[ArrayContract[Inactive[TensorProduct][Take[w, 300], a, b], {{1, 2, 4}}] - Transpose[a] . (Take[w, 300] b)]] < 10^-9,
                Abs[ArrayContract[Inactive[TensorProduct][a, a, b], {{1, 3, 5}, {2, 4, 6}}] - Total[a^2 b, 2]] < 10^-8,
                Head[ArrayContract[Inactive[TensorProduct] @@ Map[SparseArray, {Take[w, 300], a, b}], {{1, 2, 4}}]]
            },
            5 10^7
        ]
    ],
    {True, True, True, SparseArray},
    TestID -> "contract-a-summed-hyperedge-builds-no-product"
]

(* A unit multiplies out of the sum, so quantities take the same route as their
   magnitudes: a QuantityArray comes back, in the product of the units, and the
   outer product is not built for them either. *)
VerificationTest[
    With[{lengths = QuantityArray[{1, 2, 3}, "Meters"], times = QuantityArray[{{1, 2}, {3, 4}, {5, 6}}, "Seconds"]},
        {
            ArrayContract[Inactive[TensorProduct][lengths, times, {{1, 0, 2}, {0, 1, 1}, {3, 0, 0}}], {{1, 2, 4}}],
            ArrayContract[Inactive[TensorProduct][lengths, {1, 1, 1}, {2, 0, 1}], {{1, 2, 3}}],
            ArrayContract[Inactive[TensorProduct][SymbolicDeltaProductArray[{3, 3, 3}, {{1, 2, 3}}], lengths, {4, 5, 6}], {{1, 4}, {2, 5}}],
            ArrayContract[Inactive[TensorProduct][QuantityArray[{{1, 2}, {3, 4}}, {"Meters", "Seconds"}], QuantityArray[{1, 1}, "Meters"], {1, 2}], {{1, 3, 4}}]
        }
    ],
    {
        QuantityArray[{{46, 6, 8}, {56, 8, 12}}, "Meters" "Seconds"],
        Quantity[5, "Meters"],
        QuantityArray[{4, 10, 18}, "Meters"],
        {Quantity[7, "Meters"^2], Quantity[10, "Meters" "Seconds"]}
    },
    TestID -> "contract-a-summed-hyperedge-carries-units"
]

VerificationTest[
    Module[{u, v, w},
        BlockRandom[{u, v, w} = RandomReal[1, {3, 10^4}], RandomSeeding -> 5];
        MemoryConstrained[
            Abs[QuantityMagnitude[ArrayContract[Inactive[TensorProduct][QuantityArray[u, "Meters"], v, w], {{1, 2, 3}}]] - Total[u v w]] < 10^-8,
            5 10^7
        ]
    ],
    True,
    TestID -> "contract-a-summed-hyperedge-of-quantities-builds-no-product"
]

(* Units multiply out of every contraction that is computed.  TensorContract has
   rules of its own for a QuantityArray, and a trace within one operand beside
   another that carries a unit is beyond them. *)
VerificationTest[
    With[{lengths = QuantityArray[{{1, 2}, {3, 4}}, "Meters"], times = QuantityArray[{{{1, 0}, {2, 1}}, {{0, 1}, {1, 1}}}, "Seconds"]},
        {
            ArrayContract[Inactive[TensorProduct][lengths, times], {{3, 5}}],
            ArrayContract[Inactive[TensorProduct][lengths, {1, 2}], {}],
            ArrayContract[lengths, {{1, 2}}],
            ArrayContract[QuantityArray[{{10, 20}, {0, 4}}, "DegreesCelsius"], {{1, 2}}]
        }
    ],
    {
        QuantityArray[{{{2, 3}, {4, 6}}, {{6, 9}, {8, 12}}}, "Meters" "Seconds"],
        QuantityArray[{{{1, 2}, {2, 4}}, {{3, 6}, {4, 8}}}, "Meters"],
        Quantity[5, "Meters"],
        Quantity[14, "DegreesCelsius"]
    },
    TestID -> "contract-units-multiply-out-of-every-contraction"
]

(* An array with a structure of its own is contracted over a shared index as its
   elements, and so is a NumericArray: the outer product here has 80^4 entries. *)
VerificationTest[
    Module[{r, v, w, n = 80},
        BlockRandom[r = RandomReal[1, {n, n}]; {v, w} = RandomReal[1, {2, n}], RandomSeeding -> 3];
        MemoryConstrained[
            Map[
                Function[a,
                    {
                        Max[Abs[Normal[ArrayContract[Inactive[TensorProduct][a, v, w], {{1, 3, 4}}]] - (v w) . Normal[a]]] < 10^-9,
                        Max[Abs[Normal[ArrayContract[Inactive[TensorProduct][SymbolicDeltaProductArray[{n, n, n}, {{1, 2, 3}}], a, v], {{1, 4}, {2, 6}}]] - v Normal[a]]] < 10^-9
                    }
                ],
                {
                    SymmetricMatrix[r + Transpose[r]],
                    LowerTriangularMatrix[LowerTriangularize[r]],
                    DiagonalMatrix[v, TargetStructure -> "Structured"],
                    PermutationMatrix[Cycles[{{1, 5, 3}}], n],
                    NumericArray[r, "Real64"]
                }
            ],
            2 10^7
        ]
    ],
    ConstantArray[True, {5, 2}],
    TestID -> "contract-a-structured-matrix-over-a-shared-index"
]

(* A component of the contraction that is exactly zero is an array of zeros:
   beside a component of rank 0 TensorProduct gives a bare 0 for it, and the
   scalars are taken out first, under a transposition of the free levels too. *)
VerificationTest[
    With[{m = {{1, 2}, {3, 4}, {5, 6}, {7, 8}}},
        {
            ArrayContract[Inactive[TensorProduct][{1, 2}, {0, 0, 0}, m, {1, 1}], {{1, 4}, {5}}],
            ArrayContract[Inactive[TensorProduct][{1, 2}, {1, 2, 3}, m, {1, -1}], {{1, 4}, {5}}],
            Normal[ArrayContract[Inactive[TensorProduct] @@ Map[SparseArray, {{0, 0}, {1, 2, 3}, m, {1, 1}}], {{1, 4}, {5}}]]
        }
    ],
    ConstantArray[0, {3, 3, 4}],
    TestID -> "contract-a-zero-component-keeps-the-shape"
]

(* A scalar factor may be any expression: Dimensions counts the arguments of
   Sqrt[2] and of x + y, and neither is a vector of two entries. *)
VerificationTest[
    Map[
        Function[scalar,
            Expand[ArrayContract[
                Inactive[TensorProduct][{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}, scalar, SymbolicDeltaProductArray[{2, 2, 2}, {{1, 2, 3}}]],
                {{1, 5}, {3, 6}, {2, 4}}
            ]] === Expand[scalar {17, 53}]
        ],
        {2, Sqrt[2], x + y, Cos[t], 1 / x}
    ],
    {True, True, True, True, True},
    TestID -> "delta-a-compound-scalar-is-a-factor"
]

(* The outer product of a dense operand and a sparse one is one SparseArray
   whichever comes first. *)
VerificationTest[
    With[{dense = {1, 2}, sparse = SparseArray[{0, 3, 0}]},
        Map[
            Function[node, With[{product = ArrayContract[node, {}]}, {Head[product], Normal[product]}]],
            {Inactive[TensorProduct][dense, sparse], Inactive[TensorProduct][sparse, dense], Inactive[TensorProduct][3, dense, sparse]}
        ]
    ],
    {
        {SparseArray, {{0, 3, 0}, {0, 6, 0}}},
        {SparseArray, {{0, 0}, {3, 6}, {0, 0}}},
        {SparseArray, {{0, 9, 0}, {0, 18, 0}}}
    },
    TestID -> "contract-a-dense-by-sparse-outer-product-is-sparse"
]

(* An operand two of whose slots fall in one class contributes its diagonal.
   On a SparseArray that diagonal is read off the nonzero positions: Transpose
   with a repeated level takes down the kernel when the array has nonzero
   entries and none of them lies on the diagonal, as here. *)
VerificationTest[
    ArrayContract[
        Inactive[TensorProduct][SparseArray[{{1, 2} -> 3., {2, 1} -> 4.}, {2, 2}], SymbolicIdentityArray[{2}]],
        {{1, 3}, {2, 4}}
    ] == Tr[Normal[SparseArray[{{1, 2} -> 3., {2, 1} -> 4.}, {2, 2}]]],
    True,
    TestID -> "delta-a-sparse-diagonal-with-nothing-on-it-is-read-safely"
]

(* Scalars are factors, exact values stay exact and a symbolic factor is
   carried. *)
VerificationTest[
    ArrayContract[Inactive[TensorProduct][g, SymbolicIdentityArray[{2}], {1/2, 1/3}], {{2, 3}}],
    {g / 2, g / 3},
    TestID -> "delta-scalar-factors-and-exact-values-are-carried"
]

(* A delta whose groups tie levels of different dimensions is outside the
   identification - no single index runs over both - and contracts through its
   dense form. *)
VerificationTest[
    ArrayContract[Inactive[TensorProduct][SymbolicDeltaProductArray[{2, 3}, {{1, 2}}], {1, 2, 3}], {{2, 3}}],
    Normal[SymbolicDeltaProductArray[{2, 3}, {{1, 2}}]] . {1, 2, 3},
    TestID -> "delta-groups-across-dimensions-contract-the-dense-form"
]

(* Random operand sets - one or two deltas of every kind beside dense, sparse
   and scalar operands - against random slot groups, each compared with the
   contraction of the dense forms. *)
VerificationTest[
    BlockRandom[
        SeedRandom[20261006];
        Module[{reference, randomDelta, randomPartner, randomGroups, cases},
            reference[arrays_, c_] := Module[{tensors, full, free, target},
                tensors = Normal /@ Select[arrays, ArrayDepth[Normal[#]] > 0 &];
                full = If[Length[tensors] === 1, First[tensors], TensorProduct @@ tensors];
                free = Complement[Range[ArrayDepth[full]], Flatten[c]];
                target = ConstantArray[0, ArrayDepth[full]];
                target[[free]] = Range[Length[free]];
                MapIndexed[(target[[#1]] = Length[free] + First[#2]) &, c];
                (Times @@ Select[arrays, ArrayDepth[Normal[#]] === 0 &]) *
                    If[c === {}, Transpose[full, target], Total[Transpose[full, target], {Length[free] + 1, Length[free] + Length[c]}]]
            ];
            randomDelta[] := With[{r = RandomInteger[{1, 4}], d = RandomChoice[{2, 3}]},
                RandomChoice[{
                    SymbolicDeltaProductArray[ConstantArray[d, r],
                        Select[TakeList[RandomSample[Range[r]], RandomChoice[IntegerPartitions[r]]], Length[#] > 1 &]],
                    SymbolicIdentityArray[RandomChoice[{2, 3}, RandomInteger[{1, 2}]]],
                    SymbolicOnesArray[RandomChoice[{2, 3}, RandomInteger[{1, 2}]]]
                }]
            ];
            randomPartner[] := With[{dims = RandomChoice[{2, 3}, RandomInteger[{1, 3}]]},
                RandomChoice[{
                    RandomInteger[{-3, 3}, dims],
                    SparseArray[RandomInteger[{-3, 3}, dims] RandomInteger[{0, 1}, dims]],
                    RandomInteger[{1, 4}]
                }]
            ];
            randomGroups[arrays_] := Module[{dims = Join @@ (Dimensions[Normal[#]] & /@ arrays), slots, groups = {}},
                slots = RandomSample[Range[Length[dims]]];
                While[slots =!= {} && RandomReal[] < 0.75,
                    With[{g = Take[slots, UpTo[RandomChoice[{1, 2, 2, 2, 3}]]]},
                        slots = Drop[slots, Length[g]];
                        If[SameQ @@ dims[[g]], AppendTo[groups, g]]
                    ]
                ];
                groups
            ];
            cases = Select[
                Table[RandomSample[Join[Table[randomDelta[], RandomInteger[{1, 2}]], Table[randomPartner[], RandomInteger[{0, 3}]]]], 400],
                Total[ArrayDepth[Normal[#]] & /@ #] <= 9 &
            ];
            Count[
                cases,
                arrays_ /; With[{c = randomGroups[arrays]},
                    Normal[ArrayContract[Inactive[TensorProduct] @@ arrays, c]] =!= reference[arrays, c]
                ]
            ]
        ]
    ],
    0,
    TestID -> "delta-random-operand-sets-match-the-dense-contraction"
]

(* A delta may be given inactive, and is then the delta it activates to.  The
   evaluator unpacks a packed array beside an active SymbolicDeltaProductArray
   and not beside an inactive one, so the operands reach the contraction packed
   and the result comes back packed. *)
VerificationTest[
    BlockRandom[
        SeedRandom[5];
        With[{x = RandomReal[1, {8, 3, 2}], y = RandomReal[1, {8, 2, 4}],
                active = SymbolicDeltaProductArray[{8, 8, 8}, {{1, 2, 3}}],
                inactive = Inactive[SymbolicDeltaProductArray][{8, 8, 8}, {{1, 2, 3}}]},
            {
                Developer`PackedArrayQ[First[Inactive[TensorProduct][x, active]]],
                Developer`PackedArrayQ[First[Inactive[TensorProduct][x, inactive]]],
                ArrayContract[Inactive[TensorProduct][x, y, inactive], {{1, 7}, {4, 8}, {3, 5}}] ==
                    ArrayContract[Inactive[TensorProduct][x, y, active], {{1, 7}, {4, 8}, {3, 5}}],
                Developer`PackedArrayQ[ArrayContract[Inactive[TensorProduct][x, y, inactive], {{1, 7}, {4, 8}, {3, 5}}]],
                ArrayContract[Inactive[SymbolicIdentityArray][{2, 3}], {{1, 3}, {2, 4}}]
            }
        ]
    ],
    {False, True, True, True, 6},
    TestID -> "delta-an-inactive-delta-keeps-its-neighbours-packed"
]

(* Beside a symbolic operand a delta stays in the node, which is written with
   the inactive contraction: the active TensorContract contracts by its own rule
   the moment the symbols are given values, and reads a delta as a scalar.
   ArrayMaterialize contracts the node, delta and all, once they have them. *)
VerificationTest[
    With[{tree = ArrayContract[
            Inactive[TensorProduct][ArraySymbol["A", {2, 2}], {{5, 6}, {7, 8}}, SymbolicDeltaProductArray[{2, 2, 2}, {{1, 2, 3}}]],
            {{1, 5}, {3, 6}}
        ]},
        {
            Head[tree],
            ArraySymbolicQ[tree],
            ArrayDimensions[tree],
            ArrayMaterialize[tree /. ArraySymbol["A", {2, 2}] -> {{1, 2}, {3, 4}}] ===
                Table[{{1, 2}, {3, 4}}[[b, i]] {{5, 6}, {7, 8}}[[b, k]], {i, 2}, {k, 2}, {b, 2}]
        }
    ],
    {Inactive[TensorContract], True, {2, 2, 2}, True},
    TestID -> "delta-beside-a-symbolic-operand-stays-inert-and-materializes"
]

(* Beside a lazy operand a delta is kept, not expanded: the rebuild hands the
   delta route the operand's own value in its place, and the result stays lazy. *)
VerificationTest[
    With[{x = N[ArrayReshape[Range[12], {2, 3, 2}]], y = N[ArrayReshape[Range[16], {2, 2, 4}]]},
        With[{result = ArrayContract[
                Inactive[TensorProduct][Function[t, t x], y, Inactive[SymbolicDeltaProductArray][{2, 2, 2}, {{1, 2, 3}}]],
                {{1, 7}, {4, 8}, {3, 5}}
            ]},
            {ArrayLazyQ[result], ArrayDimensions[result], result[2.] == 2 Transpose[MapThread[Dot, {x, y}], {3, 1, 2}]}
        ]
    ],
    {True, {3, 4, 2}, True},
    TestID -> "delta-beside-a-lazy-operand-stays-lazy"
]

(* The container of a delta contraction is the kernel's own: a mixed sparse and
   dense set follows Times where nothing is summed and Dot where something is.
   A unit per column goes in as the elements, each carrying its own unit. *)
VerificationTest[
    With[{s = SparseArray[{{1., 0.}, {0., 2.}}], d = Inactive[SymbolicDeltaProductArray][{2, 2, 2}, {{1, 2, 3}}]},
        {
            Head[ArrayContract[Inactive[TensorProduct][s, {3., 4.}, d], {{1, 4}, {3, 5}}]],
            Head[ArrayContract[Inactive[TensorProduct][s, {{3., 4.}, {5., 6.}}, d], {{1, 5}, {3, 6}, {2, 4}}]],
            ArrayContract[
                Inactive[TensorProduct][QuantityArray[{{1, 2}, {3, 4}}, {"Meters", "Seconds"}], {{1, 2}, {3, 4}}, d, d],
                {{1, 5}, {3, 6}, {2, 8}, {4, 9}}
            ]
        }
    ],
    {
        SparseArray,
        List,
        {{Quantity[1, "Meters"], Quantity[4, "Seconds"]}, {Quantity[9, "Meters"], Quantity[16, "Seconds"]}}
    },
    TestID -> "delta-container-follows-the-kernels-arithmetic"
]

(* A bare scalar among explicit operands is multiplied in after the contraction,
   which keeps a packed result packed; and a product over an array with a scalar
   factor, the node a scale over a symbolic operand leaves, materializes once
   the symbol is given a value. *)
VerificationTest[
    {
        Developer`PackedArrayQ[ArrayContract[Inactive[TensorProduct][Developer`ToPackedArray[{{1., 2.}, {3., 4.}}], 2.], {}]],
        ArrayContract[Inactive[TensorProduct][3, {{1, 2}, {3, 4}}, {1, 1}], {{2, 3}}],
        ArrayMaterialize[ArrayContract[Inactive[TensorProduct][ArraySymbol["A", {2, 2}], 3], {}] /. ArraySymbol["A", {2, 2}] -> {{1, 2}, {3, 4}}]
    },
    {True, {9, 21}, {{3, 6}, {9, 12}}},
    TestID -> "operandset-scalar-factors-are-multiplied-in"
]

EndTestSection[]


BeginTestSection["structural - container preservation"]

VerificationTest[
    Head /@ {ArrayTranspose[$sparse, {2, 1}], ArrayConjugate[$sparse], ArrayMap[# + 1 &, $sparse], ArrayReplaceAll[$sparse, {}]},
    {SparseArray, SparseArray, SparseArray, SparseArray},
    TestID -> "preservation-sparse-in-sparse-out"
]

VerificationTest[
    Developer`PackedArrayQ /@ {ArrayTranspose[$packed, {2, 1}], ArrayConjugate[$packed], ArrayMap[# + 1. &, $packed]},
    {True, True, True},
    TestID -> "preservation-packed-in-packed-out"
]

VerificationTest[
    Head /@ {ArrayTranspose[$numeric, {2, 1}], ArrayConjugate[$numeric]},
    {NumericArray, NumericArray},
    TestID -> "preservation-numericarray-transpose-conjugate"
]

(* Every structured matrix is as opaque to a rule as a SymmetrizedArray. *)
VerificationTest[
    Map[
        ArrayReplaceAll[#, atomT -> 3] &,
        {
            SymmetricMatrix[{{atomT, 1}, {1, atomT}}],
            LowerTriangularMatrix[{{atomT, 0}, {1, atomT}}],
            DiagonalMatrix[{atomT, 2}, TargetStructure -> "Structured"]
        }
    ],
    {{{3, 1}, {1, 3}}, {{3, 0}, {1, 3}}, {{3, 0}, {0, 2}}},
    TestID -> "structural-replaceall-reaches-into-a-structured-matrix"
]

(* SymmetrizedArray substitution opacity: ArrayReplaceAll must actually reach the
   stored rule values, not bounce off the wrapper. *)
VerificationTest[
    Block[{aa},
        With[{sa = SymmetrizedArray[{{1, 2} -> aa}, {2, 2}, Antisymmetric[{1, 2}]]},
            ArrayReplaceAll[sa, aa -> 5]
        ]
    ],
    {{0, 5}, {-5, 0}},
    TestID -> "Wrapper-SymmetrizedArray-replaceall-substitutes"
]

EndTestSection[]


BeginTestSection["structural - deferred structural trees"]

(* Non-square operands again: on square ones a wrongly sliced Part still has the
   right SHAPE and the wrong value goes unnoticed downstream. *)

$dm23 = ArrayReshape[Range[6], {2, 3}]
$dm34 = ArrayReshape[Range[12], {3, 4}]

$deferredTrees = {
    Inactive[TensorProduct][$dm23, $dm34],
    Inactive[TensorContract][Inactive[TensorProduct][$dm23, $dm34], {{2, 3}}],
    Inactive[ArrayDot][$dm23, $dm34, {{2, 1}}],
    Inactive[Transpose][$dm23, {2, 1}]
}

(* Part on a deferred tree must address the ARRAY, not the expression tree.  For
   Inactive[TensorProduct] the tree reading even has the right shape - the first
   factor - so this compares values against Part of the activated node. *)
VerificationTest[
    Map[ArrayPart[#, {1}] === Part[Activate[#], 1] &, $deferredTrees],
    ConstantArray[True, Length[$deferredTrees]],
    TestID -> "structural-part-deferred-tree-matches-activate"
]

VerificationTest[
    Map[ArrayPart[#, {2, 1}] === Part[Activate[#], 2, 1] &, $deferredTrees],
    ConstantArray[True, Length[$deferredTrees]],
    TestID -> "structural-part-deferred-tree-multi-index"
]

(* A tree carrying a symbolic container has no materialization and no structural
   slice rule, so ArrayPart declines it instead of handing back an operand of
   the node, which for a tensor product would be a rank-2 answer where rank 3 is
   required. *)
VerificationTest[
    With[{symbolicTree = Inactive[TensorProduct][MatrixSymbol["A", {2, 3}], MatrixSymbol["B", {3, 4}]]},
        {
            ArraySymbolicQ[symbolicTree],
            Head[ArrayPart[symbolicTree, {1}]],
            ArrayPart[$mat, {1}]
        }
    ],
    {True, ArrayPart, VectorSymbol["M"[1], 3, Reals]},
    TestID -> "structural-part-symbolic-tree-declines"
]

(* An element-level map over a deferred tree maps the ELEMENTS.  Applying f to
   the node - the leafless-symbolic rule - would rewrite the contraction
   specification too: N turns {{2, 3}} into {{2., 3.}} and TensorContract then
   rejects it, and #*2& gives a scalar multiple of the node rather than an
   array of mapped values. *)
VerificationTest[
    Map[ArrayMap[N, #] === N[Activate[#]] &, $deferredTrees],
    ConstantArray[True, Length[$deferredTrees]],
    TestID -> "structural-map-deferred-tree-matches-activate"
]

VerificationTest[
    With[{tree = Inactive[TensorContract][Inactive[TensorProduct][$dm23, $dm34], {{2, 3}}]},
        {ArrayMap[# * 2 &, tree], ArrayDimensions[ArrayMap[# * 2 &, tree]]}
    ],
    {2 * Activate[Inactive[TensorContract][Inactive[TensorProduct][$dm23, $dm34], {{2, 3}}]], {2, 4}},
    TestID -> "structural-map-deferred-tree-is-an-array"
]

(* The leafless symbolic tree keeps the whole-container rule, which is what lets
   Simplify and friends distribute over it. *)
VerificationTest[
    ArrayMap[Simplify, $mat],
    Simplify[$mat],
    TestID -> "structural-map-symbolic-container-unchanged"
]

EndTestSection[]


BeginTestSection["structural - admitted lazy heads"]

(* ONE-EVALUATION PROOF.  A delayed rule counts entries into the lazy
   expression: the whole-array container is entered once per parameter, and the
   result is an explicit container.  The contrast test below counts the same
   rules against the per-scalar expansion of the same containers, where the
   count is once per parameter PER ELEMENT. *)
VerificationTest[
    Module[{entries},
        Map[
            Function[container,
                entries = 0;
                {
                    ArrayExplicitQ[
                        ArrayReplaceAll[
                            container,
                            {tau :> (entries++; 0.5), aa :> (entries++; 1.), tt :> (entries++; 0.5), zz :> (entries++; -1), fnT :> (entries++; 0.5)}
                        ]
                    ],
                    entries
                }
            ],
            {$lazy, $pfLazy, $pw, $fn}
        ]
    ],
    {{True, 1}, {True, 2}, {True, 1}, {True, 1}},
    TestID -> "Lazy-replaceall-one-evaluation-per-parameter"
]

VerificationTest[
    Module[{entries},
        Map[
            Function[container,
                entries = 0;
                ArrayMaterialize[container] /. {tau :> (entries++; 0.5), aa :> (entries++; 1.), tt :> (entries++; 0.5), zz :> (entries++; -1)};
                entries
            ],
            {$lazy, $pfLazy, $pw}
        ]
    ],
    {2, 4, 4},
    TestID -> "Lazy-materialized-form-evaluates-per-element"
]

(* Function is the one admitted head that can carry a counter inside itself, so
   the whole-array claim is checked directly on head entries and not only on
   substitution sites.  The shape probe enters the closure once and is cached,
   so the count after the probe is entirely due to the substitution. *)
(* The counter and the container are globals on purpose: Module renames a
   Function parameter that shares a scope with its locals, and the rule below is
   keyed on that parameter by name. *)
VerificationTest[
    (
        $closureCalls = 0;
        $closure = Function[cT, ($closureCalls++; {{Cos[cT], -Sin[cT]}, {Sin[cT], Cos[cT]}})];
        $closureShape = ArrayDimensions[$closure];
        $closureCalls = 0;
        $closureApplied = ArrayReplaceAll[$closure, cT -> 0.5];
        {
            $closureShape,
            $closureCalls,
            Developer`PackedArrayQ[$closureApplied],
            $closureApplied == {{Cos[0.5], -Sin[0.5]}, {Sin[0.5], Cos[0.5]}}
        }
    ),
    {{2, 2}, 1, True, True},
    TestID -> "Lazy-Function-substitution-is-one-closure-call"
]

(* A rule keyed on a bound parameter APPLIES the Function; a plain ReplaceAll
   would rewrite the parameter specification into Function[0.5, ...].  Rules on
   free symbols of the body keep the container lazy. *)
VerificationTest[
    With[{substituted = ArrayReplaceAll[Function[gT, {Cos[gT + gPhase], Sin[gT]}], gPhase -> 0]},
        {ArrayLazyQ[substituted], ArrayReplaceAll[substituted, gT -> 0.5] == {Cos[0.5], Sin[0.5]}}
    ],
    {True, True},
    TestID -> "Lazy-Function-free-symbol-substitution-stays-lazy"
]

(* Lazy-preserving structural ops: a Function composes, a Piecewise transforms
   its branch values in place, and both stay lazy. *)
VerificationTest[
    With[{transposed = ArrayTranspose[$fn, {2, 1}]},
        {ArrayLazyQ[transposed], ArrayReplaceAll[transposed, fnT -> 0.5] == Transpose[ArrayReplaceAll[$fn, fnT -> 0.5]]}
    ],
    {True, True},
    TestID -> "Lazy-Function-transpose-stays-lazy"
]

VerificationTest[
    With[{transposed = ArrayTranspose[$pw, {2, 1}]},
        {ArrayLazyQ[transposed], ArrayReplaceAll[transposed, zz -> -1]}
    ],
    {True, {{1., 3.}, {2., 4.}}},
    TestID -> "Lazy-Piecewise-transpose-stays-lazy"
]

(* A SparseArray, a QuantityArray and a structured matrix are atoms, and the
   application of a Function finds nothing inside an atom.  A rebuilt body is
   therefore the call that makes the array, and the parameter reaches it. *)
VerificationTest[
    Map[
        Function[f,
            With[{transposed = ArrayTranspose[f, {2, 1}]},
                {ArrayLazyQ[transposed], transposed[3], ArrayReplaceAll[transposed, atomT -> 3]}
            ]
        ],
        {
            Function[atomT, SparseArray[{{atomT, 0}, {3 atomT, atomT + 1}}]],
            Function[atomT, QuantityArray[{{atomT, 0}, {3 atomT, atomT + 1}}, "Seconds"]],
            Function[atomT, LowerTriangularMatrix[{{atomT, 0}, {3 atomT, atomT + 1}}]]
        }
    ],
    With[{m = {{3, 9}, {0, 4}}},
        {
            {True, SparseArray[m], SparseArray[m]},
            {True, QuantityArray[m, "Seconds"], QuantityArray[m, "Seconds"]},
            {True, m, m}
        }
    ],
    TestID -> "Lazy-Function-parameter-reaches-into-an-atom"
]

(* Every way a lazy container is substituted into does the same: all of the
   parameters, some of them, a free symbol beside them, and the branch of a
   Piecewise.  The array keeps its head and its unit. *)
VerificationTest[
    {
        ArrayReplaceAll[Function[{atomT, atomU}, SparseArray[{atomT, 0, atomU}]], atomT -> 3][4],
        ArrayReplaceAll[Function[atomT, SparseArray[{atomT, 0, atomC}]], {atomT -> 3, atomC -> 5}],
        ArrayReplaceAll[Function[atomT, QuantityArray[{atomT, atomC}, "Meters"]], {atomT -> 3, atomC -> 5}],
        ArrayReplaceAll[Piecewise[{{SparseArray[{atomT, 0, 1}], atomT > 0}}, SparseArray[{0, 0, 0}]], atomT -> 3],
        ArrayReplaceAll[Piecewise[{{QuantityArray[{atomT, 1}, "Meters"], atomT > 0}}, QuantityArray[{0, 0}, "Meters"]], atomT -> 3]
    },
    {
        SparseArray[{3, 0, 4}],
        SparseArray[{3, 0, 5}],
        QuantityArray[{3, 5}, "Meters"],
        SparseArray[{3, 0, 1}],
        QuantityArray[{3, 1}, "Meters"]
    },
    TestID -> "Lazy-substitution-reaches-into-an-atom"
]

(* An explicit atom lifted to the lazy tier takes a parameter it does not
   mention, and its own formal symbols are left alone. *)
VerificationTest[
    With[{lifted = First[ArrayUnify[{SparseArray[{\[FormalT], 0}], Function[atomT, {atomT, 1}]}]["Arrays"]]},
        {ArrayLazyQ[lifted], lifted[5]}
    ],
    {True, SparseArray[{\[FormalT], 0}]},
    TestID -> "Lazy-lift-of-an-atom-captures-nothing"
]

(* A ParametricFunction has no value grid to remap and no body to compose, so
   its registry entry declares no rebuild and the op materializes through
   ArrayMaterialize.  The result is no longer lazy, and it still substitutes to
   the same array. *)
VerificationTest[
    With[{transposed = ArrayTranspose[$pfLazyM, {2, 1}]},
        {
            ArrayLazyQ[transposed],
            MatchQ[transposed, {{_Indexed, _Indexed}, {_Indexed, _Indexed}}],
            (transposed /. {aa -> 1., tt -> 0.5}) == Transpose[ArrayReplaceAll[$pfLazyM, {aa -> 1., tt -> 0.5}]]
        }
    ],
    {False, True, True},
    TestID -> "Lazy-ParametricFunction-transpose-materializes"
]

VerificationTest[
    With[{mapped = ArrayMap[# + 1 &, $pw]},
        {ArrayLazyQ[mapped], ArrayReplaceAll[mapped, zz -> -1]}
    ],
    {True, {{2., 3.}, {4., 5.}}},
    TestID -> "Lazy-Piecewise-map-stays-lazy"
]

VerificationTest[
    With[{mapped = ArrayMap[Abs, $fn]},
        {ArrayLazyQ[mapped], ArrayReplaceAll[mapped, fnT -> 0.5] == Map[Abs, ArrayReplaceAll[$fn, fnT -> 0.5], {2}]}
    ],
    {True, True},
    TestID -> "Lazy-Function-map-stays-lazy"
]

VerificationTest[
    With[{mapped = ArrayMap[Abs, $pfLazy]},
        {ArrayLazyQ[mapped], (mapped /. {aa -> 1., tt -> 0.5}) == Abs[ArrayReplaceAll[$pfLazy, {aa -> 1., tt -> 0.5}]]}
    ],
    {False, True},
    TestID -> "Lazy-ParametricFunction-map-materializes"
]

(* Part on an inert lazy form reaches the expression TREE: ifn[t][[1]] gives t,
   a Piecewise indexes its own branch list, and an unapplied Function hands back
   its parameter.  ArrayPart intercepts all three by expanding per scalar. *)
VerificationTest[
    {
        $if[tau][[1]],
        ArrayPart[$pw, {1, 2}],
        ArrayPart[$fn, {2, 1}],
        (ArrayPart[$pfLazy, {1}] /. {aa -> 1., tt -> 0.5}) == First[ArrayReplaceAll[$pfLazy, {aa -> 1., tt -> 0.5}]]
    },
    {tau, Piecewise[{{2., zz < 0}}, 6.], Function[fnT, Sin[fnT]], True},
    TestID -> "Lazy-part-intercepts-expression-tree"
]

(* Conjugation takes the same rebuild-or-materialize route: it cannot simply
   materialize, because Conjugate of an unapplied Function is inert and no later
   substitution can fix it. *)
VerificationTest[
    With[{conjugated = ArrayConjugate[$fn]},
        {ArrayLazyQ[conjugated], ArrayReplaceAll[conjugated, fnT -> 0.5] == Conjugate[ArrayReplaceAll[$fn, fnT -> 0.5]]}
    ],
    {True, True},
    TestID -> "Lazy-Function-conjugate-stays-lazy"
]

(* The BARE InterpolatingFunction goes through the same value-grid rebuilds as
   its applied form, minus the application at the end: every structural op
   below hands back an unapplied InterpolatingFunction whose value at a probe
   point is the op applied to the original's value there. *)
VerificationTest[
    With[{transposed = ArrayTranspose[$m22If, {2, 1}]},
        {Head[transposed], ArrayLazyQ[transposed], TrueQ[Max[Abs[transposed[0.3] - Transpose[$m22If[0.3]]]] < 1*^-4]}
    ],
    {InterpolatingFunction, True, True},
    TestID -> "Lazy-bare-InterpolatingFunction-transpose-stays-lazy"
]

(* Part expands per scalar first, so the part of the bare container is the
   first component's OWN interpolation, unapplied. *)
VerificationTest[
    With[{first = ArrayPart[$if, {1}]},
        {Head[first], TrueQ[Abs[first[0.3] - $if[0.3][[1]]] < 1*^-4]}
    ],
    {InterpolatingFunction, True},
    TestID -> "Lazy-bare-InterpolatingFunction-part-is-unapplied-component"
]

VerificationTest[
    With[{conjugated = ArrayConjugate[$if]},
        {Head[conjugated], ArrayLazyQ[conjugated], TrueQ[Max[Abs[conjugated[0.5] - Conjugate[$if[0.5]]]] < 1*^-4]}
    ],
    {InterpolatingFunction, True, True},
    TestID -> "Lazy-bare-InterpolatingFunction-conjugate-stays-lazy"
]

(* The rebuild remaps the grid values where the map keeps them numeric, and
   declines - leaving ArrayMap unevaluated - where it does not, exactly as the
   applied form does. *)
VerificationTest[
    With[{mapped = ArrayMap[2 # &, $if]},
        {
            Head[mapped],
            ArrayLazyQ[mapped],
            TrueQ[Max[Abs[mapped[0.5] - 2 $if[0.5]]] < 1*^-4],
            MatchQ[ArrayMap[mapSym[#] &, $if], _ArrayMap]
        }
    ],
    {InterpolatingFunction, True, True, True},
    TestID -> "Lazy-bare-InterpolatingFunction-map-rebuilds-where-numeric"
]

(* Substitution never enters the InterpolatingFunction object.  The bare
   form binds its parameter positionally and carries no free symbol, so every
   rule leaves it identical - including a rule keyed on a value the grid
   contains, and one keyed on the grid origin 0., either of which a plain
   ReplaceAll would rewrite into an object that still classifies as a container
   and interpolates wrongly. *)
VerificationTest[
    With[{gridValue = $if["ValuesOnGrid"][[3, 2]]},
        {
            ArrayReplaceAll[$if, {notPresent -> 5}] === $if,
            ArrayReplaceAll[$if, tau -> 0.3] === $if,
            ArrayReplaceAll[$if, gridValue -> 999.] === $if,
            ArrayReplaceAll[$if, 0. -> 1.] === $if
        }
    ],
    {True, True, True, True},
    TestID -> "Lazy-bare-InterpolatingFunction-substitution-leaves-grid-intact"
]

(* The applied form substitutes in its argument positions only: a numeric
   substitution of the parameter is one whole-array evaluation, a symbolic one
   stays inert, and a rule keyed on grid data reaches nothing. *)
VerificationTest[
    With[{gridValue = $if["ValuesOnGrid"][[3, 2]]},
        {
            ArrayReplaceAll[$if[tau], tau -> 0.3] == $if[0.3],
            ArrayReplaceAll[$if[tau], tau -> sigma] === $if[sigma],
            ArrayReplaceAll[$if[tau], gridValue -> 999.] === $if[tau],
            ArrayReplaceAll[$if[tau], 0. -> 1.] === $if[tau]
        }
    ],
    {True, True, True, True},
    TestID -> "Lazy-applied-InterpolatingFunction-substitution-stays-out-of-the-object"
]

(* No single InterpolatingFunction spans a jump in the grid, so the rebuild
   declines and the transpose materializes through the run-by-run expansion,
   with the solution's values on both sides of the reset. *)
VerificationTest[
    With[{jumpIf = NDSolveValue[{jm'[jT] == {{1., 0.}, {0., 2.}}, jm[0] == {{0., 0.}, {0., 0.}},
            WhenEvent[jT == 1, jm[jT] -> {{0., 0.}, {0., 0.}}]}, jm, {jT, 0, 2}]},
        With[{transposed = ArrayTranspose[jumpIf[tau], {2, 1}]},
            {
                Head[transposed],
                Max[Abs[(transposed /. tau -> 0.5) - Transpose[jumpIf[0.5]]]] < 1*^-12,
                Max[Abs[(transposed /. tau -> 1.) - Transpose[jumpIf[1.]]]] < 1*^-12,
                Max[Abs[(transposed /. tau -> 1.5) - Transpose[jumpIf[1.5]]]] < 1*^-12
            }
        ]
    ],
    {List, True, True, True},
    TestID -> "Lazy-InterpolatingFunction-transpose-across-a-jump-materializes"
]

(* An inactive Symbolic*Array reads its dimensions off its arguments: the
   kernel's TensorDimensions does not come back on one, and the index plans
   write their deltas inactive. *)
VerificationTest[
    {
        ArrayDimensions[Inactive[SymbolicDeltaProductArray][{3, 3, 3}, {{1, 2, 3}}]],
        ArrayDimensions[Inactive[SymbolicDeltaProductArray][{structD, structD}, {{1, 2}}]],
        ArrayDimensions[Inactive[SymbolicIdentityArray][{2, 3}]],
        ArrayDimensions[Inactive[SymbolicOnesArray][{4}]]
    },
    {{3, 3, 3}, {structD, structD}, {2, 3, 2, 3}, {4}},
    TestID -> "structural-inactive-delta-dimensions"
]

(* A delta over a symbolic extent beside a symbolic operand is held in the
   inactive contraction like any other delta, active or written inactive, and
   one with nothing symbolic beside it, which has no data to materialize, is
   left standing rather than materialized over and over. *)
VerificationTest[
    With[{t = ArraySymbol["T", {structD, structD}]},
        {
            ArrayContract[Inactive[TensorProduct][Inactive[SymbolicDeltaProductArray][{structD, structD, structD}, {{1, 2, 3}}], t], {{1, 4}, {2, 5}}],
            ArrayDimensions[ArrayContract[Inactive[TensorProduct][SymbolicDeltaProductArray[{structD, structD, structD}, {{1, 2, 3}}], t], {{1, 4}, {2, 5}}]],
            ArrayContract[SymbolicDeltaProductArray[{structD, structD}, {{1, 2}}], {{1, 2}}]
        }
    ],
    {
        Inactive[TensorContract][
            Inactive[TensorProduct][SymbolicDeltaProductArray[{structD, structD, structD}, {{1, 2, 3}}], ArraySymbol["T", {structD, structD}]],
            {{1, 4}, {2, 5}}
        ],
        {structD},
        TensorContract[SymbolicDeltaProductArray[{structD, structD}, {{1, 2}}], {{1, 2}}]
    },
    TestID -> "structural-symbolic-extent-delta-stays-inert"
]

(* A batch pair handed to ArrayContract with its delta after the operands comes
   out in the node's free-slot order, [own, other, batch] here, which the
   batched product reaches by one transpose. *)
VerificationTest[
    With[{a = ArrayReshape[Range[12], {2, 3, 2}], b = ArrayReshape[Range[16], {2, 2, 4}]},
        ArrayContract[
            Inactive[TensorProduct][a, b, Inactive[SymbolicDeltaProductArray][{2, 2, 2}, {{1, 2, 3}}]],
            {{1, 7}, {3, 4}, {5, 8}}
        ] === Table[Sum[a[[k, x, s]] b[[s, k, f]], {s, 2}], {x, 3}, {f, 4}, {k, 2}]
    ],
    True,
    TestID -> "structural-batch-pair-in-any-slot-order"
]

EndTestSection[]
