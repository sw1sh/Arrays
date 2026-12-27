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

(* TensorContract refuses a group that is not a pair with a message over an operand
   that is still to be given, so the node waits inactive, as it does over a set. *)
VerificationTest[
    With[{m = MatrixSymbol["M", {2, 3}], reshaped = Inactive[ArrayReshape][{1, 2, 3, 4}, {2, 2}]},
        {
            ArrayContract[m, {{1}}],
            ArrayDimensions[ArrayContract[m, {{1}}]],
            ArrayDimensions[ArrayContract[ArraySymbol["T", {2, 2, 2}], {{1, 2, 3}}]],
            ArrayMaterialize[ArrayReplaceAll[ArrayContract[m, {{1}}], m -> {{1, 2, 3}, {4, 5, 6}}]],
            ArrayMaterialize[ArrayContract[reshaped, {{1}}]],
            ArrayMaterialize[SimplifyArray[Inactive[TensorContract][reshaped, {{2}}]]],
            ArrayMaterialize[Inactive[ArrayContract][Inactive[Transpose][reshaped, {2, 1}], {{1}}]],
            ArrayMaterialize[ArrayIndexContract["(i j) -> j", {{1, 2, 3, 4}}, {"i" -> 2}, "Inactive" -> True]]
        }
    ],
    {Inactive[TensorContract][MatrixSymbol["M", {2, 3}], {{1}}], {3}, {}, {5, 7, 9}, {4, 6}, {3, 7}, {3, 7}, {4, 6}},
    TestID -> "structural-contract-one-operand-still-to-be-given"
]

(* Levels of different dimensions do not contract together.  Over a product
   TensorContract answers all the same, with the trace of the square that fits or
   with a Dot that does not evaluate. *)
$wide = {{1, 2, 3}, {4, 5, 6}}

(* every message of the expression, where General::stop would hold back all but three *)
SetAttributes[everyMessage, HoldFirst]
everyMessage[expr_] := WithCleanup[Off[General::stop], expr, On[General::stop]]

VerificationTest[
    everyMessage @ With[{sparse = SparseArray[$wide], square = {{1, 2}, {3, 4}}, node = Inactive[TensorProduct]},
        Map[
            Apply[ArrayContract[#1, #2] === Inactive[TensorContract][#1, #2] &],
            {
                {node[$wide, {1, 2}], {{2, 3}}},
                {node[$wide, square], {{1, 2}}},
                {node[$wide, square], {{1, 2}, {3}}},
                {node[$wide, square, {1, 2, 3}], {{1, 3, 5}}},
                {node[sparse, square], {{1, 2}}},
                {node[sparse, SparseArray[square]], {{2, 3}}},
                {node[NumericArray[$wide, "Integer8"], square], {{2, 3}}},
                {node[QuantityArray[$wide, "Meters"], square], {{2, 3}}},
                {node[SymbolicDeltaProductArray[{3, 3}, {{1, 2}}], square], {{2, 3}}},
                {node[MatrixSymbol["M", {2, 3}], square], {{2, 3}}},
                {$wide, {{1, 2}}},
                {sparse, {{1, 2}}},
                {MatrixSymbol["M", {2, 3}], {{1, 2}}},
                {Function[u, {{u, 1, 2}, {3, 4, u}}], {{1, 2}}}
            }
        ]
    ],
    ConstantArray[True, 14],
    ConstantArray[ArrayContract::dims, 14],
    TestID -> "structural-contract-levels-of-different-dimensions"
]

(* What is not known is not compared: a symbolic extent, the levels of a symbol
   without dimensions and those after it, the levels of an array with no elements. *)
VerificationTest[
    With[{node = Inactive[TensorProduct]},
        {
            ArrayContract[node[MatrixSymbol["M", {n, n}], VectorSymbol["v", n]], {{2, 3}}],
            ArrayContract[node[ArraySymbol["T"], $wide], {{1, 2}}],
            ArrayContract[node[node[ArraySymbol["T"], {1, 2}], $wide], {{1, 3}}],
            ArrayContract[node[{}, $wide], {{1, 2}}]
        }
    ],
    With[{node = Inactive[TensorProduct]},
        {
            TensorContract[node[MatrixSymbol["M", {n, n}], VectorSymbol["v", n]], {{2, 3}}],
            TensorContract[node[ArraySymbol["T"], $wide], {{1, 2}}],
            TensorContract[node[ArraySymbol["T"], {1, 2}, $wide], {{1, 3}}],
            {}
        }
    ],
    TestID -> "structural-contract-unknown-dimensions-are-not-compared"
]

(* A list of symbolic arrays has the levels of its elements too, as ArrayDimensions
   counts them, so the contraction waits for their values.  TensorContract reads the
   slots so and contracts without those levels: it answers for other levels than the
   ones named, and past the last one of the list it takes down the kernel. *)
$rows = {VectorSymbol["u", 2], VectorSymbol["v", 2]};

$rowValues = {VectorSymbol["u", 2] -> {5, 6}, VectorSymbol["v", 2] -> {7, 8}};

VerificationTest[
    With[{square = {{1, 2}, {3, 4}}, node = Inactive[TensorProduct]},
        Map[
            Apply[
                Function[{operands, c},
                    With[{waiting = ArrayContract[operands, c], tree = Inactive[TensorContract][operands, c], values = ArrayContract[operands /. $rowValues, c]},
                        {
                            waiting === tree, Head[ArrayMaterialize[tree]] === ArrayMaterialize,
                            ArrayDimensions[waiting] === ArrayDimensions[values] || ! ArrayQ[values],
                            ArrayMaterialize[waiting /. $rowValues] === values
                        }
                    ]
                ]
            ],
            {
                {node[$rows, {1, 1}], {{2, 3}}}, {node[$rows, {1, 1}], {{1, 3}}}, {node[$rows, {1, 1}], {{1, 2}}},
                {node[{1, 1}, $rows], {{1, 3}}}, {node[$rows, square], {{2, 3}}}, {node[$rows, square], {{1, 4}, {2, 3}}},
                {node[$rows, $rows], {{1, 3}, {2, 4}}}, {node[SparseArray[square], $rows], {{2, 3}}}, {node[$rows, 3], {{1, 2}}},
                {node[{{1, 2}, VectorSymbol["u", 2]}, square], {{2, 3}}}, {node[$rows, square], {{1}}}, {node[$rows, SymbolicIdentityArray[{2}]], {{2, 3}}}
            }
        ]
    ],
    ConstantArray[True, {12, 4}],
    TestID -> "structural-contract-list-of-symbolic-arrays"
]

(* The levels of a delta and of a node among the elements of a list are not counted,
   and a slot there is one that the operands do not have. *)
VerificationTest[
    everyMessage @ With[{node = Inactive[TensorProduct], ones = SymbolicOnesArray[{2}], swapped = Inactive[Transpose][{{1, 2}, {3, 4}}]},
        Join[
            Map[MatchQ[ArrayContract[node[#, {1, 1}], {{2, 3}}], Inactive[TensorContract][_, {{2, 3}}]] &, {{ones, ones}, {swapped, swapped}, $rows /. $rowValues}],
            Map[MatchQ[ArrayContract[node[#, {1, 1}], {{1, 9}}], Inactive[TensorContract][_, {{1, 9}}]] &, {{ones, ones}, $rows}],
            {MatchQ[ArrayMaterialize[Inactive[TensorContract][node[{ones, ones}, {1, 1}], {{1, 3}}]], HoldPattern[ArrayMaterialize[_]]]}
        ]
    ],
    {True, True, False, True, True, True},
    {TensorContract::lvrank, TensorContract::lvrank, TensorContract::lvrank, TensorContract::lvrank, TensorContract::lvrank},
    TestID -> "structural-contract-slots-past-a-list-of-arrays"
]

(* No inactive delta is left to the kernel within a list either. *)
VerificationTest[
    With[{node = Inactive[TensorProduct], contract = Inactive[TensorContract], one = SymbolicIdentityArray[{2}], off = Inactive[SymbolicIdentityArray][{2}]},
        Map[
            Function[compute, compute[{off, off}] === compute[{one, one}] && FreeQ[compute[{off, off}], Inactive[SymbolicIdentityArray]]],
            {
                ArrayContract[node[#, {1, 1}], {{1, 2}}] &, ArrayContract[node[#, {1, 1}], {}] &, ArrayContract[node[SparseArray[#], {1, 1}], {{1, 2}}] &,
                ArrayMaterialize[node[#, {1, 1}]] &, ArrayMaterialize[contract[node[#, {1, 1}], {{1, 2}}]] &
            }
        ]
    ],
    ConstantArray[True, 5],
    TestID -> "structural-inactive-deltas-in-a-list"
]

(* The elements of a list of symbolic arrays are in its elements. *)
VerificationTest[
    {
        ArrayPart[$rows, {2}],
        ArrayPart[$rows, {All, 1}],
        ArrayPart[$rows, {2, 1}] === ArrayPart[VectorSymbol["v", 2], {1}],
        ArrayPart[{{1, 2}, VectorSymbol["u", 2]}, {1 ;; 2, 2}],
        ArrayPart[{MatrixSymbol["m", {2, 3}], MatrixSymbol["n", {2, 3}]}, {All, 2, 3}],
        ArrayMap[f, $rows],
        ArrayMap[f, $rows, {2}],
        ArrayMap[f, $rows, {1}],
        ArrayMap[f, {{1, 2}, VectorSymbol["u", 2]}],
        ArrayMap[f, {{VectorSymbol["u", 2], 1}, {1, 1}}],
        ArrayMap[f, {{VectorSymbol["u", 2], 1}, {1, 1}}, {1}]
    },
    With[{u = VectorSymbol["u", 2], v = VectorSymbol["v", 2]},
        {
            v, {ArraySymbol["u"[1], {}], ArraySymbol["v"[1], {}]}, True, {2, ArraySymbol["u"[2], {}]},
            {ArrayPart[MatrixSymbol["m", {2, 3}], {2, 3}], ArrayPart[MatrixSymbol["n", {2, 3}], {2, 3}]},
            {f[u], f[v]}, {f[u], f[v]}, {f[u], f[v]}, {{f[1], f[2]}, f[u]}, {{f[u], f[1]}, {f[1], f[1]}}, {f[{u, 1}], f[{1, 1}]}
        }
    ],
    TestID -> "structural-part-and-map-of-a-list-of-symbolic-arrays"
]

(* A tree is left as it is with a contraction in it that is declined, after one
   message and without the product under the contraction being built. *)
VerificationTest[
    everyMessage @ With[{square = {{1, 2}, {3, 4}}, node = Inactive[TensorProduct], contract = Inactive[TensorContract]},
        With[{
            tree = contract[node[$wide, square], {{2, 3}}],
            trees = {
                contract[node[$wide, square], {{2, 3}}],
                contract[node[SparseArray[$wide], square], {{1, 2}}],
                contract[node[NumericArray[$wide, "Integer8"], square], {{2, 3}}],
                Inactive[ArrayContract][node[$wide, square], {{2, 3}}],
                Inactive[Transpose][contract[node[contract[node[$wide, square], {{2, 3}}], square], {{2, 3}}], {2, 1}]
            }
        },
            {
                Map[ArrayMaterialize[#] === Unevaluated[ArrayMaterialize[#]] &, trees],
                ArrayMap[f, tree] === Unevaluated[ArrayMap[f, tree]],
                ArrayContract[node[tree, square], {{2, 3}}] === contract[node[tree, square], {{2, 3}}]
            }
        ]
    ],
    {ConstantArray[True, 5], True, True},
    ConstantArray[ArrayContract::dims, 7],
    TestID -> "structural-contract-declined-in-a-tree"
]

VerificationTest[
    With[{a = N[Array[Plus, {30, 30}]]},
        MaxMemoryUsed[ArrayMaterialize[Inactive[TensorContract][Inactive[TensorProduct][a, a], {{1, 7}}]]] < 2 10^6
    ],
    True,
    {TensorContract::lvrank},
    TestID -> "structural-contract-declined-in-a-tree-builds-no-product"
]

(* An operand that is a transpose, a reshape or a contraction is computed before the
   contraction over it, which contracts arrays and never builds their product. *)
VerificationTest[
    With[{a = N[Array[Plus, {30, 30}]], b = N[Array[Times, {30, 30}]], node = Inactive[TensorProduct], contract = Inactive[TensorContract]},
        Map[
            Function[case,
                Module[{value, memory},
                    memory = MaxMemoryUsed[value = ArrayMaterialize[contract[node[First[case], b], {{2, 3}}]]];
                    {memory < 2 10^6, Max[Abs[Normal[value] - Last[case]]] < 10^-6}
                ]
            ],
            {
                {Inactive[Transpose][a, {2, 1}], Transpose[a] . b},
                {Inactive[ArrayReshape][Flatten[a], {30, 30}], a . b},
                {Inactive[Transpose][SparseArray[a], {2, 1}], Transpose[a] . b},
                {Inactive[Transpose][contract[node[a, b], {{2, 3}}], {2, 1}], Transpose[a . b] . b},
                {Inactive[Dot][a, b], a . b . b}
            }
        ]
    ],
    ConstantArray[{True, True}, 5],
    TestID -> "structural-contract-tree-operands-computed-first"
]

(* TensorContract does not know that a symbolic scalar has no slots.  Beside arrays
   it is a factor of what they contract to, and a node that stands keeps it. *)
VerificationTest[
    With[{square = {{1, 2}, {3, 4}}, m = MatrixSymbol["M", {2, 2}], node = Inactive[TensorProduct], contract = Inactive[TensorContract]},
        {
            Map[Normal @* ArrayMaterialize, {
                contract[node[x, square, square], {{2, 3}}],
                contract[node[SparseArray[square], x, square], {{2, 3}}],
                contract[node[x, y, square], {{1, 2}}],
                contract[node[x, square, square, {1, 2}], {{2, 5}}],
                contract[node[contract[node[{{x, 1}, {2, x}}, {1, 2}], {{1, 2}}], square], {{1, 2}}],
                SimplifyArray[contract[node[x, square, square], {{2, 3}}]]
            }],
            SimplifyArray[contract[node[x, m, square], {{2, 3}}]],
            ArrayMaterialize[ArrayReplaceAll[SimplifyArray[contract[node[x, m, square], {{2, 3}}]], m -> square]]
        }
    ],
    With[{square = {{1, 2}, {3, 4}}},
        {
            {x square . square, x square . square, 5 x y, x TensorProduct[square . {1, 2}, square], 2 x {1, 2} . square, x square . square},
            TensorContract[Inactive[TensorProduct][x, MatrixSymbol["M", {2, 2}], square], {{2, 3}}],
            x square . square
        }
    ],
    TestID -> "structural-contract-scalar-factors-in-a-tree"
]

VerificationTest[
    With[{node = Inactive[TensorProduct][x, {{1, 2}, {3, 4}}, $wide], contract = Inactive[TensorContract]},
        SimplifyArray[contract[node, {{2, 5}}]] === contract[node, {{2, 5}}]
    ],
    True,
    {TensorContract::lvrank},
    TestID -> "structural-contract-declined-keeps-its-factor"
]

VerificationTest[
    With[{contraction = ArrayContract[Inactive[TensorProduct][VectorSymbol["u", 2], VectorSymbol["w", 2]], {{1, 2}}]},
        {MatchQ[contraction, TensorContract[Inactive[TensorProduct][__], _]], ArrayDimensions[contraction]}
    ],
    {True, {}},
    TestID -> "structural-contract-operand-set-tensor-product"
]

(* The contractions that TensorContract does not take.  Over an inactive product it
   takes down the kernel tracing a SparseArray that stores nothing on the diagonal,
   as LeviCivitaTensor[3], and does not come back tracing a SymmetrizedArray. *)
$levi = LeviCivitaTensor[3]
$leviSymmetrized = LeviCivitaTensor[3, SymmetrizedArray]
$square = {{1, 2, 3}, {4, 5, 6}, {7, 8, 9}}
$fourLevels = SparseArray[{{1, 2, 3, 1} -> 5, {2, 1, 1, 2} -> 7, {3, 2, 2, 3} -> 1, {1, 3, 1, 2} -> 4}, {3, 3, 3, 3}]

VerificationTest[
    Map[
        Function[case, With[{product = Inactive[TensorProduct] @@ First[case], pairs = Last[case]},
            With[{dense = ArrayContract[Map[Normal, product], pairs]},
                Map[Normal[#] === dense &, {
                    ArrayContract[product, pairs],
                    ArrayMaterialize[Inactive[TensorContract][product, pairs]],
                    ArrayMaterialize[SimplifyArray[Inactive[TensorContract][product, pairs]]]
                } /. HoldPattern[ArrayMaterialize[x_]] :> x]
            ]
        ]],
        {
            {{$levi, {1, 2, 3}}, {{2, 3}}},
            {{$levi, {1, 2, 3}}, {{1, 3}}},
            {{{1, 2, 3}, $levi}, {{3, 4}}},
            {{$levi, $square}, {{2, 3}, {1, 4}}},
            {{$levi, $levi}, {{2, 3}, {5, 6}, {1, 4}}},
            {{2, $levi, $square}, {{1, 2}, {3, 4}}},
            {{$levi, {1, 2, 3}}, {{3, 2}, {4}, {1}}},
            {{$fourLevels, {1, 2, 3}}, {{2, 3}}},
            {{$fourLevels, {1, 2, 3}}, {{2, 3}, {1, 4}}},
            {{{1, 2, 3}, $fourLevels, $square}, {{1, 2}, {4, 5}, {3, 6}}},
            {{$leviSymmetrized, {1, 2, 3}}, {{2, 3}}},
            {{$square, $leviSymmetrized}, {{4, 5}, {2, 3}}},
            {{$leviSymmetrized, $levi}, {{1, 3}, {5, 6}}}
        }
    ],
    ConstantArray[True, {13, 3}],
    TestID -> "structural-contract-group-within-an-operand"
]

VerificationTest[
    With[{node = ArrayContract[Inactive[TensorProduct][$levi, MatrixSymbol["M", {3, 3}]], {{2, 3}}]},
        {
            Map[Head, {
                ArrayContract[Inactive[TensorProduct][$levi, {1, 2, 3}], {{2, 3}}],
                ArrayContract[Inactive[TensorProduct][$leviSymmetrized, {1, 2, 3}], {{2, 3}}]
            }],
            Head[node],
            ArrayDimensions[node],
            Normal[ArrayMaterialize[ArrayReplaceAll[node, MatrixSymbol["M", {3, 3}] -> $square]]],
            Head[ArrayContract[Inactive[TensorProduct][$levi, MatrixSymbol["M", {3, 3}]], {{3, 4}}]]
        }
    ],
    {{SparseArray, SymmetrizedArray}, Inactive[TensorContract], {3, 3, 3}, ConstantArray[0, {3, 3, 3}], TensorContract},
    TestID -> "structural-contract-group-within-an-operand-containers"
]

(* Of one structured array TensorContract takes pairs alone: a one-slot sum over a
   SymmetricMatrix it answers with the trace, and two of them take down the kernel. *)
$structuredMatrices = {
    SymmetricMatrix[{{1, 2, 3}, {2, 4, 5}, {3, 5, 6}}],
    HermitianMatrix[{{1, 2 I, 3}, {-2 I, 4, 5}, {3, 5, 6}}],
    UpperTriangularMatrix[{{1, 2, 3}, {0, 4, 5}, {0, 0, 6}}],
    LowerTriangularMatrix[{{1, 0, 0}, {2, 4, 0}, {3, 5, 6}}],
    DiagonalMatrix[{1, 2, 3}, TargetStructure -> "Structured"],
    BlockDiagonalMatrix[{{{1, 2}, {3, 4}}, {{5}}}],
    PermutationMatrix[{2, 3, 1}],
    CauchyMatrix[{1, 2, 3}, {4, 5, 6}],
    SymmetrizedArray[{{1, 1} -> 1, {1, 2} -> 2, {2, 3} -> 5}, {3, 3}, Symmetric[{1, 2}]],
    SymmetrizedArray[{{1, 2} -> 2, {2, 3} -> 5}, {3, 3}, Antisymmetric[{1, 2}]]
}

VerificationTest[
    Map[
        Function[a, With[{list = Normal[a]},
            Normal[{
                ArrayContract[a, {{1}}],
                ArrayContract[a, {{2}}],
                ArrayContract[a, {{1}, {2}}],
                ArrayContract[a, {{1, 2}}],
                ArrayContract[Inactive[TensorProduct][a], {{1}}],
                ArrayContract[Inactive[TensorProduct][a, {1, 2, 3}], {{2}, {3}}],
                ArrayMaterialize[Inactive[TensorContract][a, {{1}}]],
                ArrayMaterialize[Inactive[TensorContract][Inactive[Transpose][a, {2, 1}], {{1}}]],
                SimplifyArray[Inactive[TensorContract][a, {{1}}]],
                ArrayIndexContract["i j -> j", {a}],
                ArrayIndexContract["i j -> ", {a}],
                ArrayMaterialize[ArrayIndexContract["i j -> i", {a}, "Inactive" -> True]],
                ArrayIndexReduce["sum", "i j -> j", a],
                ArrayIndexReduce["mean", "i j -> i", a]
            }] === {
                Total[list], Total[list, {2}], Total[list, 2], Tr[list],
                Total[list], 6 Total[list, {2}],
                Total[list], Total[list, {2}],
                Total[list],
                Total[list], Total[list, 2],
                Total[list, {2}],
                Total[list], Total[list, {2}] / 3
            }
        ]],
        $structuredMatrices
    ],
    ConstantArray[True, 10],
    TestID -> "structural-contract-sums-over-structured-matrices"
]

(* The kernel exits asking an expression that holds an inactive delta for its
   dimensions, so none is left where it would. *)
VerificationTest[
    With[{delta = Inactive[SymbolicDeltaProductArray][{3, 3}, {{1, 2}}], ones = Inactive[SymbolicOnesArray][{3}], v = {1, 2, 3}},
        With[{turned = Inactive[Transpose][delta, {2, 1}]},
            Map[Normal, {
                ArrayMaterialize[Inactive[TensorProduct][v, delta]],
                ArrayMaterialize[Inactive[TensorProduct][v, Inactive[Identity][SymbolicDeltaProductArray[{3, 3}, {{1, 2}}]]] /. Inactive[Identity][x_] :> x],
                ArrayMaterialize[Inactive[TensorProduct][v, ones]],
                ArrayMaterialize[Inactive[TensorProduct][NumericArray[v, "Integer8"], delta]],
                ArrayContract[Inactive[TensorProduct][v, turned], {{1, 2}}],
                ArrayMaterialize[Inactive[TensorContract][Inactive[TensorProduct][v, turned], {{1, 2}}]],
                ArrayMaterialize[Inactive[TensorContract][Inactive[TensorProduct][v, Inactive[TensorProduct][$square, delta]], {{1, 2}, {3, 4}}]],
                SimplifyArray[Inactive[TensorContract][delta, {{1, 2}}]],
                SimplifyArray[Inactive[TensorContract][Inactive[TensorProduct][v, delta], {{1, 2}}]],
                ArrayMaterialize[ArrayReplaceAll[ArrayContract[Inactive[TensorProduct][turned, MatrixSymbol["M", {3, 3}]], {{2, 3}}], MatrixSymbol["M", {3, 3}] -> $square]]
            }]
        ]
    ],
    With[{v = {1, 2, 3}, unit = IdentityMatrix[3]},
        {
            TensorProduct[v, unit], TensorProduct[v, unit], TensorProduct[v, {1, 1, 1}], TensorProduct[v, unit],
            v, v, v . $square, 3, v, $square
        }
    ],
    TestID -> "structural-inactive-delta-in-a-tree"
]

(* Part of a SymmetrizedArray answers a Span or a list of positions for another
   level, or by a list of SymmetrizedArrays, and Transpose does not survive its
   diagonal. *)
VerificationTest[
    With[{a = SymmetrizedArray[{{1, 2} -> 2, {1, 3} -> 7, {2, 3} -> 5}, {3, 3}, Antisymmetric[{1, 2}]], b = SymmetrizedArray[{{1, 1, 2} -> 3, {2, 3, 3} -> 5}, {3, 3, 3}, Symmetric[{2, 3}]]},
        {
            Map[Normal[ArrayPart[a, #]] === Part[Normal[a], Sequence @@ #] &,
                {{1 ;; All, 2}, {2 ;; 3, 1 ;; 2}, {{3, 1}, All}, {All, {2, 1}}, {{1, 1}, 3}, {-1, 2 ;; 3}, {{}, 1}, {2, {}}, {2}, {All, 1}, {3, 1}}],
            Map[Normal[ArrayPart[b, #]] === Part[Normal[b], Sequence @@ #] &,
                {{1 ;; All, 2}, {All, {1, 3}}, {All, All, {2, 1}}, {2, 1 ;; 2, {3, 3}}, {{2, 1}, 3, 1 ;; All}, {1, {}, 1}, {1}, {All, 3, All}}],
            Map[Head, {ArrayPart[a, {2}], ArrayPart[b, {1}], ArrayPart[b, {All, 3, All}]}],
            Map[ArrayPart[#, {{}, 1}] &, Append[Most[Most[$structuredMatrices]], QuantityArray[$square, "Meters"]]],
            Normal[ArrayTranspose[SymmetrizedArray[{{1, 1} -> 4, {1, 2} -> 2}, {3, 3}, Symmetric[{1, 2}]], {1, 1}]],
            Normal[ArrayTranspose[a, {1, 1}]],
            Normal[ArrayTranspose[b, {1, 2, 2}]]
        }
    ],
    {
        ConstantArray[True, 11], ConstantArray[True, 8],
        {SymmetrizedArray, SymmetrizedArray, SymmetrizedArray},
        ConstantArray[{}, 9],
        {4, 0, 0}, {0, 0, 0}, {{0, 0, 0}, {0, 0, 5}, {0, 0, 0}}
    },
    TestID -> "structural-part-and-diagonal-of-a-symmetrizedarray"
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
            {True, UpperTriangularMatrix[m], UpperTriangularMatrix[m]}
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

(* So does a substitution into an explicit array with atoms for rows and into a
   symbolic one with an atom for a factor.  A rule that matches an atom as a whole
   is taken before its entries are looked at. *)
VerificationTest[
    {
        ArrayReplaceAll[{SparseArray[{atomC, 0}], SparseArray[{0, 1}]}, atomC -> 5],
        ArrayReplaceAll[{QuantityArray[{atomC, 1}, "Meters"], QuantityArray[{0, 1}, "Meters"]}, atomC -> 5],
        ArrayReplaceAll[{SparseArray[{1, 0}], {1, 2}}, 1 -> 7],
        ArrayReplaceAll[{SparseArray[{atomC, 0}], {atomC, 2}}, {a_SparseArray :> Normal[a], atomC -> 5}],
        ArrayReplaceAll[Inactive[TensorProduct][SparseArray[{{atomC, 0}, {0, 1}}], MatrixSymbol["M", {2, 2}]], atomC -> 5]
    },
    {
        {SparseArray[{5, 0}], SparseArray[{0, 1}]},
        {QuantityArray[{5, 1}, "Meters"], QuantityArray[{0, 1}, "Meters"]},
        {SparseArray[{7, 0}], {7, 2}},
        {{atomC, 0}, {5, 2}},
        Inactive[TensorProduct][SparseArray[{{5, 0}, {0, 1}}], MatrixSymbol["M", {2, 2}]]
    },
    TestID -> "Replace-reaches-into-the-atoms-of-an-array"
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

(* Nothing moves in an array of one element, so a permutation of its levels is the
   array and a contraction its element, in whichever form it is asked for. *)
VerificationTest[
    With[{a = Developer`ToPackedArray[{{{2.5}}}], b = Developer`ToPackedArray[{{{{7}}}}], node = Inactive[TensorProduct]},
        {
            Map[ArrayTranspose[a, #] &, {{2, 3, 1}, {3, 2, 1}, {2, 1}, 1 <-> 3, Cycles[{{1, 2, 3}}], 1, -1}],
            Map[ArrayTranspose[b, #] &, {{4, 3, 2, 1}, {1, 1, 2, 2}, {1, 1, 1, 1}, {1, 2, 1, 3}}],
            Map[Normal[ArrayTranspose[#, {2, 3, 1}]] &, {{{{1/3}}}, {{{x}}}, SparseArray[{{{4}}}]}],
            With[{transposed = ArrayTranspose[NumericArray[{{{5}}}, "Integer16"], {3, 1, 2}]}, {NumericArrayType[transposed], Normal[transposed]}],
            Map[ArrayContract[a, #] &, {{{1, 2}}, {{3, 1}}, {{2}}, {{2, 3, 1}}, {{1}, {3, 2}}, {{3}, {1}, {2}}}],
            ArrayContract[NumericArray[b, "Integer64"], {{4, 1}, {3}}],
            Map[ArrayMaterialize, {
                Inactive[Transpose][a, {2, 3, 1}],
                Inactive[Transpose][node[a, {{2.}}], {5, 4, 3, 2, 1}],
                Inactive[TensorContract][Inactive[Transpose][b, {2, 3, 4, 1}], {{4, 2}}],
                Inactive[Transpose][Inactive[TensorContract][node[b, {{3}}], {{2, 5}}], {2, 1}]
            }],
            {ArrayIndexTransform["a b c -> c a b", a], ArrayIndexContract["a b c, c -> b a", {a, {2.}}], ArrayIndexReduce["max", "a b c -> c b", a]}
        }
    ],
    {
        ConstantArray[{{{2.5}}}, 7],
        {{{{{7}}}}, {{7}}, {7}, {{{7}}}},
        {{{{1/3}}}, {{{x}}}, {{{4}}}},
        {"Integer16", {{{5}}}},
        {{2.5}, {2.5}, {{2.5}}, 2.5, 2.5, 2.5},
        {7},
        {{{{2.5}}}, {{{{{5.}}}}}, {{7}}, {{{{21}}}}},
        {{{{2.5}}}, {{5.}}, {{2.5}}}
    },
    TestID -> "structural-arrays-of-one-element"
]

(* None of them is asked of the kernel, which can end over a packed one in three
   levels or more: Transpose and TensorTranspose do, and TensorContract does where it
   transposes one.  It may where a group lies within an operand of one element, where
   the groups over longer levels leave one element for another group to contract, and
   where three operands or more come to one element. *)
VerificationTest[
    Module[{
            asked = {}, one, ended, a = Developer`ToPackedArray[{{{2.5}}}], row = Developer`ToPackedArray[{{1., 2., 3.}}], first = Developer`ToPackedArray[{{1., 0., 0.}}],
            slab, tall, node = Inactive[TensorProduct], answers
        },
        slab = ArrayReshape[IdentityMatrix[3] + 0., {3, 1, 3}];
        tall = Developer`ToPackedArray[{{{{1.}}, {{2.}}, {{3.}}}}];
        one[x_] := (Developer`PackedArrayQ[x] || NumericArrayQ[x]) && ended[Dimensions[x]];
        ended[dims_] := Length[dims] > 2 && Times @@ dims === 1;
        Internal`InheritedBlock[{Transpose, TensorTranspose, TensorContract},
            Unprotect[Transpose, TensorTranspose, TensorContract];
            Scan[Function[f, f[x_, ___] /; one[x] && (AppendTo[asked, f]; False) := Null], {Transpose, TensorTranspose, TensorContract}];
            TensorContract[x : _List | _QuantityArray, c_] /; Length[c] > 1 && ended[Delete[Dimensions[x], Position[Dimensions[x], 3]]] && (AppendTo[asked, c]; False) := Null;
            TensorContract[node[xs__], c_] /; With[{dims = Map[Dimensions, {xs}]},
                (Length[dims] > 2 && ended[Delete[Join @@ dims, Map[List, Flatten[c]]]] || one[First[{xs}]] && AnyTrue[c, Max[#] < 4 &]) && (AppendTo[asked, node]; False)
            ] := Null;
            answers = {
                ArrayTranspose[a, {2, 3, 1}],
                ArrayTranspose[NumericArray[a, "Real64"], {2, 3, 1}],
                QuantityMagnitude[ArrayTranspose[QuantityArray[a, "Meters"], {2, 3, 1}]],
                ArrayReplaceAll[ArrayTranspose[ArraySymbol["structOne", {1, 1, 1}], {2, 3, 1}], ArraySymbol["structOne", {1, 1, 1}] -> a],
                ArrayReplaceAll[ArrayTranspose[Piecewise[{{a, structOneTime < 1}}, 2 a], {2, 3, 1}], structOneTime -> 0],
                ArrayContract[a, {{3, 1}}],
                ArrayContract[tall, {{4, 1}, {2}}],
                ArrayMaterialize[Inactive[TensorContract][NumericArray[tall, "Real64"], {{4, 1}, {2}}]],
                ArrayMaterialize[Inactive[Transpose][a, {2, 3, 1}]],
                ArrayMaterialize[Inactive[Transpose][Inactive[TensorContract][node[a, {{{{2.}}}}], {{1, 4}}], {3, 5, 1, 2, 4}]],
                ArrayIndexTransform["a b c -> c a b", a],
                ArrayIndexContract["a b c, c d -> d b a", {a, {{2.}}}],
                ArrayContract[node[a, {{1.}, {2.}, {3.}}], {{3, 1}, {4}}],
                ArrayContract[node[row, first, slab], {{2, 5}, {7, 4}}],
                Normal[ArrayContract[node[row, first, SparseArray[slab]], {{2, 5}, {7, 4}}]],
                ArrayMaterialize[Inactive[TensorContract][node[row, SparseArray[first], slab], {{2, 5}, {7, 4}}]],
                QuantityMagnitude[ArrayMaterialize[Inactive[TensorContract][node[QuantityArray[row, "Meters"], first, slab], {{2, 5}, {7, 4}}]]]
            }
        ];
        {answers, asked}
    ],
    {
        {
            {{{2.5}}}, NumericArray[{{{2.5}}}, "Real64"], {{{2.5}}}, {{{2.5}}}, {{{2.5}}},
            {2.5}, {6.}, {6.}, {{{2.5}}}, {{{{{5.}}}}},
            {{{2.5}}}, {{{5.}}}, {{15.}}, {{{1.}}}, {{{1.}}}, {{{1.}}}, {{{1.}}}
        },
        {}
    },
    TestID -> "structural-arrays-of-one-element-stay-out-of-the-kernel"
]

(* The tree of a set with units comes to what ArrayContract makes of it, a
   QuantityArray also where one of the others is a SparseArray. *)
VerificationTest[
    With[{set = Inactive[TensorProduct][QuantityArray[{1., 2.}, "Meters"], QuantityArray[{{1., 0.}, {3., 4.}}, "Seconds"], SparseArray[{{0., 5.}, {7., 0.}}]]},
        With[{tree = ArrayMaterialize[Inactive[TensorContract][set, {{1, 2}}]]},
            {Head[tree], tree === ArrayContract[set, {{1, 2}}], QuantityUnit[First[Flatten[tree]]], Normal[QuantityMagnitude[tree]]}
        ]
    ],
    {QuantityArray, True, "Meters" "Seconds", {{{0., 35.}, {49., 0.}}, {{0., 40.}, {56., 0.}}}},
    TestID -> "structural-tree-of-a-set-with-units"
]

(* The levels of dimension 1 make no difference to the container of a contracted set:
   dense where a list is summed with a SparseArray, sparse where the two only stand
   beside each other. *)
VerificationTest[
    With[{
            sparse = SparseArray[{{0, 2}, {3, 0}}], deep = SparseArray[{{{{0, 2}, {3, 0}}}}], cube = {{{5}}}, column = {{1}, {2}}, node = Inactive[TensorProduct],
            whole = Function[{arrays, c}, TensorContract[Developer`FromPackedArray[TensorProduct @@ Map[Normal, arrays]], c]]
        },
        Map[
            Apply[Function[{arrays, c}, With[{r = ArrayContract[node @@ arrays, c]}, {Head[r], Normal[r] === whole[arrays, c]}]]],
            {
                {{cube, sparse}, {{3}}},
                {{cube, sparse, column}, {{2, 1}}},
                {{column, cube, deep}, {{1, 8}}},
                {{cube, deep}, {{1, 4}, {2, 5}}},
                {{column, cube, deep}, {{1, 9}, {3, 2}}},
                {{column, {{{1, 2}}}, cube}, {{1, 5}, {7}}},
                {{cube, cube}, {{1, 4}, {2, 5}, {3, 6}}},
                {{sparse, sparse, cube}, {{2, 3}, {6}}}
            }
        ]
    ],
    {
        {SparseArray, True}, {SparseArray, True}, {List, True}, {List, True},
        {List, True}, {List, True}, {Integer, True}, {SparseArray, True}
    },
    TestID -> "structural-contract-levels-of-dimension-1"
]

EndTestSection[]
