(* Tests for containers another package defines: what a container needs, what it
   may define for itself, and what Wolfram/Arrays does where it defines nothing.
   Run via Tests/RunTests.wls or TestReport. *)

Needs["Wolfram`Arrays`"]

(* === the containers of another package ===

   Each is a handle.  Its values are in a table the package keeps and its one
   argument is a number that is no element, so an operation that reaches the
   arguments of the expression gives something no array holds.  Every use of the
   table is recorded, and a test can therefore say how often an operand was
   copied to a list.

   boxArray defines what a container has to and nothing else.  gridArray defines
   everything a container can do for itself, a contraction as the sum over its
   indices that the definition of ArrayContractNative states.  cellArray is
   gridArray in a package whose arrays have no rank 0, where one number is an
   array of one element. *)

$outsideValues = <||>;
$outsideLog = {};
$outsideCalls = {};

outsideArray[h_, a_] := With[{id = Length[$outsideValues] + 1}, $outsideValues[id] = a; h[id]]

outsideValues[_[id_]] := $outsideValues[id]

outsideResult[what_, h_, a_] := (AppendTo[$outsideLog, what]; outsideArray[h, a])

(* a scalar as each of the two packages holds it *)
outsideScalar[gridArray, a_] := a

outsideScalar[cellArray, a_] := outsideArray[cellArray, {a}]

indexSum[ins_ -> out_, arrays_] := Module[{extents, summed, term, sum},
    extents = Association[MapThread[If[#1 === {}, {}, Thread[#1 -> Dimensions[#2]]] &, {ins, arrays}]];
    summed = Complement[Union[Flatten[ins]], out];
    term[at_] := Times @@ MapThread[If[#1 === {}, #2, Extract[#2, Lookup[at, #1]]] &, {ins, arrays}];
    sum = Function[free, Total[Map[term[AssociationThread[Join[out, summed] -> Join[free, #]]] &, Tuples[Range /@ Lookup[extents, summed]]]]];
    If[out === {}, sum[{}], Array[sum[{##}] &, Lookup[extents, out]]]
]

plainValue[a : (_boxArray | _gridArray | _cellArray)] := outsideValues[a]

(* the elements in a list, whichever container they are given in *)
plainValue[a_] := If[ArrayContainerQ[a], Replace[ArrayMaterialize[a], data : Except[_List] :> plainValue[data]], a]

defineContainer[h_] := (
    h /: ArrayExplicitQ[h[id_]] := KeyExistsQ[$outsideValues, id];
    h /: ArrayDimensions[h[id_]] := Dimensions[$outsideValues[id]];
    h /: ArrayMaterialize[a : h[_]] := (AppendTo[$outsideLog, "read"]; outsideValues[a])
)

defineNative[h_] := (
    h /: ArrayComputeNativeQ[h[_]] := True;
    h /: ArrayElementType[h[_]] := "Real64";
    h /: ArrayTranspose[a : h[_], perm_List] := outsideResult["transpose", h, Transpose[outsideValues[a], perm]];
    h /: ReshapeArray[a : h[_], {}] := (AppendTo[$outsideLog, "reshape"]; outsideScalar[h, First[Flatten[outsideValues[a]]]]);
    h /: ReshapeArray[a : h[_], dims : {__Integer}] := outsideResult["reshape", h, ArrayReshape[outsideValues[a], dims]];
    h /: ArrayMap[f_, a : h[_], level_ : {-1}] := outsideResult["map", h, Map[f, outsideValues[a], level]] /; MatchQ[level, {-1} | {ArrayRank[a]}];
    h /: ArrayContractNative[indices_, before___, a : h[_], after___] := (
        AppendTo[$outsideLog, "contract"];
        AppendTo[$outsideCalls, indices];
        With[{sum = indexSum[indices, plainValue /@ {before, a, after}]}, If[Last[indices] === {}, outsideScalar[h, sum], outsideArray[h, sum]]]
    ) /; AllTrue[{before, after}, NumericQ[#] || ArrayNumericQ[#] &]
)

Scan[defineContainer, {boxArray, gridArray, cellArray}]
Scan[defineNative, {gridArray, cellArray}]

(* the value of a call, what it did with the table, and the contractions the
   package was asked for *)
SetAttributes[{recorded, asked}, HoldAll]

recorded[call_] := Block[{$outsideLog = {}}, With[{result = call}, {plainValue[result], Head[result], $outsideLog}]]

asked[call_] := Block[{$outsideCalls = {}}, call; $outsideCalls]

$m = {{1., 2., 3.}, {4., 5., 6.}}
$n = {{1., 0., 2., -1.}, {0., 3., 1., 1.}, {2., 2., 0., 1.}}
$s = {{1., 2.}, {3., 4.}}
$v = {1., 2., 3.}
$t = ArrayReshape[N[Range[24]], {2, 3, 4}]

{$boxM, $boxN, $boxS, $boxV, $boxT} = Map[outsideArray[boxArray, #] &, {$m, $n, $s, $v, $t}]
{$gridM, $gridN, $gridS, $gridV, $gridT} = Map[outsideArray[gridArray, #] &, {$m, $n, $s, $v, $t}]
{$cellM, $cellN, $cellS, $cellV, $cellT} = Map[outsideArray[cellArray, #] &, {$m, $n, $s, $v, $t}]


BeginTestSection["outside containers"]

(* === the definitions a container needs === *)

VerificationTest[
    {
        Through[{ArrayContainerQ, ArrayExplicitQ, ArrayLazyQ, ArraySymbolicQ, ArrayTier, ArrayDimensions, ArrayRank, ZeroArrayQ}[$boxT]],
        Through[{ArrayContainerQ, ArrayExplicitQ}[boxArray["unknown"]]]
    },
    {{True, True, False, False, "Explicit", {2, 3, 4}, 3, False}, {False, False}},
    TestID -> "outside-container-is-explicit"
]

(* Every operation the package leaves undefined is run on the materialized array,
   read once, and none answers with the argument of the expression. *)
$operations = <|
    "ArrayPart" -> (ArrayPart[#, {1}] &),
    "ArrayPart of a column" -> (ArrayPart[#, {All, 2, 3}] &),
    "ArrayVector" -> ArrayVector,
    "ReshapeArray" -> (ReshapeArray[#, {4, 6}] &),
    "ReshapeArray with a value" -> (ReshapeArray[#, {5, 5}, 7.] &),
    "ReshapeArray to no elements" -> (ReshapeArray[#, {0}] &),
    "ArrayTranspose" -> (ArrayTranspose[#, {2, 3, 1}] &),
    "ArrayTranspose by a rule" -> (ArrayTranspose[#, 1 <-> 3] &),
    "PadArray" -> (PadArray[#, 1] &),
    "PadArray with a value" -> (PadArray[#, {{0, 1}, {0, 0}, {1, 0}}, 7.] &),
    "ArrayConjugate" -> ArrayConjugate,
    "ArrayMap" -> (ArrayMap[f, #] &),
    "ArrayMap at a level" -> (ArrayMap[Total, #, {1}] &),
    "ArrayReplaceAll" -> (ArrayReplaceAll[#, 2. -> x] &),
    "ArrayExplicitValues" -> ArrayExplicitValues,
    "ArrayExplicitPositions" -> ArrayExplicitPositions,
    "ArrayExplicitLength" -> ArrayExplicitLength,
    "ArrayAllZeroQ" -> ArrayAllZeroQ,
    "ArrayNumericQ" -> ArrayNumericQ,
    "ArrayNumberQ" -> ArrayNumberQ,
    "ArrayElementDomain" -> ArrayElementDomain,
    "ArrayPack" -> ArrayPack,
    "ArrayComputable" -> ArrayComputable,
    "ArrayContract" -> (ArrayContract[#, {{2}}] &),
    "ArrayContract with units" -> (ArrayContract[Inactive[TensorProduct][#, QuantityArray[$v, "Meters"]], {{2, 4}}] &),
    "ArrayContract of a function" -> (ArrayReplaceAll[ArrayContract[Inactive[TensorProduct][#, Function[u, {1, u, u^2}]], {{2, 4}}], u -> 2.] &),
    "ArrayMaterialize of a contraction" -> (ArrayMaterialize[Inactive[TensorContract][Inactive[TensorProduct][#, $v], {{2, 4}}]] &),
    "ArrayMaterialize of a transpose" -> (ArrayMaterialize[Inactive[Transpose][#, {3, 1, 2}]] &),
    "ArrayMaterialize of a product" -> (ArrayMaterialize[Inactive[TensorProduct][#, $v]] &),
    "ArrayIndexTransform" -> (ArrayIndexTransform["i j k -> k (i j)", #] &),
    "ArrayIndexContract" -> (ArrayIndexContract["i j k, j -> k i", {#, $v}] &),
    "ArrayIndexReduce" -> (ArrayIndexReduce["max", "i j k -> j", #] &),
    "ArrayIndexApply" -> (ArrayIndexApply["softmax", "i j [k]", #] &)
|>

VerificationTest[
    Map[Function[f, With[{given = recorded[f[$boxT]]}, First[given] === plainValue[f[$t]] && Last[given] === {"read"}]], $operations],
    Map[True &, $operations],
    TestID -> "outside-undefined-operations-run-on-the-materialized-array"
]

(* The elements come in any container: in one the kernel stores, in one of another
   package, or in a handle.  An operation is done on them by the rules it has for
   that container, so a SparseArray stays one and a NumericArray keeps its type. *)
givenArray /: ArrayExplicitQ[givenArray[_, _]] := True
givenArray /: ArrayDimensions[givenArray[_, a_]] := Dimensions[a]
givenArray /: ArrayMaterialize[givenArray[form_, a_]] := form[a]

$forms = <|
    "SparseArray" -> SparseArray,
    "NumericArray" -> NumericArray,
    "of another package" -> (outsideArray[boxArray, #] &),
    "handle" -> ArrayObject,
    "handle to one of another package" -> (ArrayObject[givenArray[NumericArray, #]] &)
|>

$z = ReplacePart[$t, {{1, 1, 3} -> 0., {1, 2, 4} -> 0., {2, 3, 1} -> 0.}]

sameElementsQ[a_, b_] := With[{x = plainValue[a], y = plainValue[b]},
    x === y || Dimensions[x] === Dimensions[y] && TrueQ[Max[Abs[Flatten[{x - y}]]] < 10.^-12]
]

VerificationTest[
    Select[
        Catenate[Outer[
            Function[{name, form}, {name, form} -> sameElementsQ[$operations[name][givenArray[$forms[form], $z]], $operations[name][$z]]],
            Keys[$operations],
            Keys[$forms]
        ]],
        MatchQ[_ -> Except[True]]
    ],
    {},
    TestID -> "outside-elements-in-any-container"
]

VerificationTest[
    {
        Map[Head, {
            ArrayTranspose[givenArray[SparseArray, $m], {2, 1}],
            PadArray[givenArray[SparseArray, $m], 1],
            ArrayContract[Inactive[TensorProduct][givenArray[SparseArray, $m], SparseArray[$n]], {{2, 3}}]
        }],
        Map[NumericArrayType, {
            ArrayTranspose[givenArray[NumericArray[#, "Real32"] &, $m], {2, 1}],
            ReshapeArray[givenArray[NumericArray[#, "Real32"] &, $m], {3, 3}, 0],
            PadArray[givenArray[NumericArray[#, "Real32"] &, $m], 1],
            PadArray[givenArray[ArrayObject[NumericArray[#, "Real32"]] &, $m], 1]
        }]
    },
    {{SparseArray, SparseArray, SparseArray}, {"Real32", "Real32", "Real32", "Real32"}},
    TestID -> "outside-elements-keep-their-container"
]

(* A contraction of nothing is the container, neither read nor asked. *)
VerificationTest[
    {
        recorded[ArrayContract[$boxM, {}] === $boxM],
        recorded[ArrayContract[Inactive[TensorProduct][$gridM], {}] === $gridM],
        asked[ArrayContract[$gridM, {}]]
    },
    {{True, Symbol, {}}, {True, Symbol, {}}, {}},
    TestID -> "outside-empty-contraction-is-the-container"
]

VerificationTest[
    {
        recorded[ArrayContract[Inactive[TensorProduct][$boxM, $boxN], {{2, 3}}]],
        recorded[ArrayIndexContract["i j, j k -> i k", {$boxM, $n}]]
    },
    {{$m . $n, List, {"read", "read"}}, {$m . $n, List, {"read"}}},
    TestID -> "outside-contraction-without-a-native-one"
]

(* Normal serves in place of ArrayMaterialize, and what it gives may be a
   container too.  With neither there is no array to operate on, and the call
   says which definition is missing. *)
normalArray /: ArrayExplicitQ[normalArray[_]] := True
normalArray /: ArrayDimensions[normalArray[a_]] := Dimensions[a]
normalArray /: Normal[normalArray[a_]] := SparseArray[a]

VerificationTest[
    {ArrayMaterialize[normalArray[$m]], ArrayPart[normalArray[$m], {2}], ArrayContract[Inactive[TensorProduct][normalArray[$m], $n], {{2, 3}}]},
    {$m, $m[[2]], $m . $n},
    TestID -> "outside-normal-is-the-materialization"
]

emptyArray /: ArrayExplicitQ[emptyArray[_]] := True
emptyArray /: ArrayDimensions[emptyArray[_]] := {2, 2}

VerificationTest[
    {ArrayMaterialize[emptyArray[1]], ArrayPart[emptyArray[1], {1}]},
    {HoldPattern[ArrayMaterialize[emptyArray[1]]], HoldPattern[ArrayPart[emptyArray[1], {1}]]},
    {ArrayMaterialize::nodata, ArrayMaterialize::nodata},
    SameTest -> (MatchQ[#1, #2] &),
    TestID -> "outside-without-data-says-what-is-missing"
]

(* A definition that gives the container back, one that fails and two that give
   each other have no elements to give either.  The call is left as it is, with
   one message, and no operation is done on what the definition gave. *)
Scan[
    Function[h,
        h /: ArrayExplicitQ[h[_]] := True;
        h /: ArrayDimensions[h[_]] := {2, 2}
    ],
    {sameArray, failedArray, thereArray, backArray, deepArray}
]
sameArray /: ArrayMaterialize[a_sameArray] := a
failedArray /: ArrayMaterialize[_failedArray] := $Failed
thereArray /: ArrayMaterialize[thereArray[a_]] := backArray[a]
backArray /: ArrayMaterialize[backArray[a_]] := thereArray[a]
deepArray /: ArrayMaterialize[deepArray[n_]] := deepArray[n + 1]

leftAsItIsQ[h_, args___] := With[{result = Quiet[h[args]]}, Head[result] === h && List @@ result === {args}]

VerificationTest[
    Table[
        With[{a = h[1]},
            {
                AllTrue[
                    {
                        {ArrayPart, a, {1}}, {ArrayTranspose, a, {2, 1}}, {ReshapeArray, a, {4}}, {ReshapeArray, a, {5}, 0}, {PadArray, a, 1}, {PadArray, a, 1, 0},
                        {ArrayMap, f, a}, {ArrayMap, f, a, {1}}, {ArrayConjugate, a}, {ArrayReplaceAll, a, 1 -> 2},
                        {ArrayExplicitValues, a}, {ArrayExplicitPositions, a}, {ArrayExplicitLength, a}, {ArrayCoerce, a, "Lazy"},
                        {ArrayIndexTransform, "i j -> j i", a}, {ArrayIndexContract, "i j, j k -> i k", {a, $s}}, {ArrayIndexReduce, "max", "i j -> i", a}
                    },
                    Apply[leftAsItIsQ]
                ],
                Quiet[{ArrayPack[a], ArrayComputable[a], ArrayNumericQ[a], ArrayNumberQ[a], ArrayAllZeroQ[a], ArrayElementDomain[a]}] ===
                    {a, a, False, False, False, Missing["NotApplicable"]},
                Quiet[ArrayContract[Inactive[TensorProduct][a, $s], {{2, 3}}]] === Inactive[TensorContract][Inactive[TensorProduct][a, $s], {{2, 3}}]
            }
        ],
        {h, {emptyArray, sameArray, failedArray, thereArray, deepArray}}
    ],
    ConstantArray[True, {5, 3}],
    TestID -> "outside-without-elements-the-call-is-left"
]

VerificationTest[
    {ArrayMap[f, sameArray[1]], ArrayIndexTransform["i j -> j i", failedArray[1]]},
    {HoldPattern[ArrayMap[f, sameArray[1]]], HoldPattern[ArrayIndexTransform["i j -> j i", failedArray[1]]]},
    {ArrayMaterialize::nodata, ArrayMaterialize::nodata},
    SameTest -> (MatchQ[#1, #2] &),
    TestID -> "outside-without-elements-one-message"
]

(* A declared element type is read without the elements, and coerced from. *)
VerificationTest[
    {
        recorded[Through[{ArrayElementDomain, ArrayElementType, ArrayNumericQ, ArrayNumberQ}[$gridM]]],
        recorded[ArrayCoerce[$gridM, "ComplexReal64"]],
        First[recorded[ArrayCoerce[$boxM, "ComplexReal64"]]],
        ArrayUnify[{$gridM, NumericArray[{1, 2}, "Integer32"]}]["ElementType"]
    },
    {
        {{Reals, "Real64", True, True}, List, {}},
        {$m + 0. I, NumericArray, {"read"}},
        $m + 0. I,
        "Real64"
    },
    TestID -> "outside-element-type"
]


(* === the operations a container defines === *)

VerificationTest[
    {
        recorded[ArrayTranspose[$gridT, {2, 3, 1}]],
        recorded[ArrayTranspose[$gridT, 1 <-> 3]],
        recorded[ArrayTranspose[$gridT, Cycles[{{1, 2}}]]],
        recorded[ReshapeArray[$gridT, {4, 6}]],
        recorded[ArrayVector[$gridT]],
        recorded[ArrayVector[$gridV]],
        recorded[ArrayMap[Sqrt, $gridM]],
        recorded[ArrayMap[Total, $gridM, {1}]]
    },
    {
        {Transpose[$t, {2, 3, 1}], gridArray, {"transpose"}},
        {Transpose[$t, {3, 2, 1}], gridArray, {"transpose"}},
        {Transpose[$t], gridArray, {"transpose"}},
        {ArrayReshape[$t, {4, 6}], gridArray, {"reshape"}},
        {Flatten[$t], gridArray, {"reshape"}},
        {$v, gridArray, {}},
        {Sqrt[$m], gridArray, {"map"}},
        {Total /@ $m, List, {"read"}}
    },
    TestID -> "outside-defined-operations-are-the-container's"
]


(* The package is asked for a transpose with the list of all the levels, however
   the call spells it, and not at all for one that moves nothing. *)
listArray /: ArrayExplicitQ[listArray[_]] := True
listArray /: ArrayDimensions[listArray[a_]] := Dimensions[a]
listArray /: ArrayMaterialize[listArray[a_]] := a
listArray /: ArrayTranspose[listArray[a_], perm : {_, _, _}] := (Sow[perm]; listArray[Transpose[a, perm]])

VerificationTest[
    Map[
        Reap[ArrayTranspose[listArray[$t], #]] &,
        {{2, 1}, 1 <-> 3, 1, Cycles[{{1, 2, 3}}], {}, 2 <-> 2, {1, 2, 3}}
    ],
    {
        {listArray[Transpose[$t, {2, 1, 3}]], {{{2, 1, 3}}}},
        {listArray[Transpose[$t, {3, 2, 1}]], {{{3, 2, 1}}}},
        {listArray[Transpose[$t, {2, 3, 1}]], {{{2, 3, 1}}}},
        {listArray[Transpose[$t, {2, 3, 1}]], {{{2, 3, 1}}}},
        {listArray[$t], {}},
        {listArray[$t], {}},
        {listArray[$t], {{{1, 2, 3}}}}
    },
    TestID -> "outside-transpose-is-asked-by-the-list-of-levels"
]


(* === ArrayContractNative === *)

VerificationTest[
    {DownValues[ArrayContractNative], UpValues[ArrayContractNative], ArrayContractNative[{{1, 2}, {2, 3}} -> {1, 3}, $m, $n]},
    {{}, {}, HoldPattern[ArrayContractNative[{{1, 2}, {2, 3}} -> {1, 3}, _List, _List]]},
    SameTest -> (Most[#1] === Most[#2] && MatchQ[Last[#1], Last[#2]] &),
    TestID -> "outside-contractnative-has-no-rule-of-its-own"
]

(* The indices of each kind of contraction, numbered as they first appear.  The
   deltas of a node are gone from the call: an index they tie is one index, a
   repeated axis is an operand of ones, and a diagonal that stays on the output an
   operand of zeros and ones. *)
VerificationTest[
    Map[
        Function[node, asked[ArrayContract @@ node]],
        <|
            "matrix product" -> {Inactive[TensorProduct][$gridM, $gridN], {{2, 3}}},
            "outer product" -> {Inactive[TensorProduct][$gridV, $gridS], {}},
            "trace" -> {$gridS, {{1, 2}}},
            "sum over a level" -> {$gridT, {{2}}},
            "scaled" -> {Inactive[TensorProduct][1/2, $gridM, $gridN], {{2, 3}}},
            "batched product" -> {
                Inactive[TensorProduct][Inactive[SymbolicDeltaProductArray][{2, 2, 2}, {{1, 2, 3}}], $gridM, $gridS],
                {{1, 4}, {2, 6}}
            },
            "sum over three operands" -> {Inactive[TensorProduct][$gridV, $gridV, $gridV], {{1, 2, 3}}},
            "repeated axis" -> {Inactive[TensorProduct][SymbolicOnesArray[{2}], $gridV], {}},
            "diagonal of the output" -> {Inactive[TensorProduct][SymbolicDeltaProductArray[{3, 3, 3}, {{1, 2, 3}}], $gridV], {{3, 4}}},
            "summed axis no operand has" -> {Inactive[TensorProduct][SymbolicOnesArray[{4}], $gridV], {{1}}}
        |>
    ],
    <|
        "matrix product" -> {{{1, 2}, {2, 3}} -> {1, 3}},
        "outer product" -> {{{1}, {2, 3}} -> {1, 2, 3}},
        "trace" -> {{{1, 1}} -> {}},
        "sum over a level" -> {{{1, 2, 3}} -> {1, 3}},
        "scaled" -> {{{}, {1, 2}, {2, 3}} -> {1, 3}},
        "batched product" -> {{{1, 2}, {1, 3}} -> {1, 2, 3}},
        "sum over three operands" -> {{{1}, {1}, {1}} -> {}},
        "repeated axis" -> {{{1}, {2}} -> {2, 1}},
        "diagonal of the output" -> {{{1}, {1, 2}} -> {1, 2}},
        "summed axis no operand has" -> {{{1}, {}} -> {1}}
    |>,
    TestID -> "outside-contraction-is-asked-by-its-indices"
]

VerificationTest[
    {
        recorded[ArrayContract[Inactive[TensorProduct][$gridM, $gridN], {{2, 3}}]],
        recorded[ArrayContract[$gridS, {{1, 2}}]],
        recorded[ArrayContract[Inactive[TensorProduct][Inactive[SymbolicDeltaProductArray][{2, 2, 2}, {{1, 2, 3}}], $gridM, $gridS], {{1, 4}, {2, 6}}]],
        recorded[ArrayContract[Inactive[TensorProduct][SymbolicDeltaProductArray[{3, 3, 3}, {{1, 2, 3}}], $gridV], {{3, 4}}]]
    },
    {
        {$m . $n, gridArray, {"contract"}},
        {Tr[$s], Real, {"contract"}},
        {Table[$m[[i, j]] $s[[i, k]], {i, 2}, {j, 3}, {k, 2}], gridArray, {"contract"}},
        {DiagonalMatrix[$v], gridArray, {"contract"}}
    },
    TestID -> "outside-contraction-copies-nothing"
]

(* The other operands of the set arrive as they were given. *)
VerificationTest[
    Map[
        Function[other, recorded[ArrayContract[Inactive[TensorProduct][$gridM, other], {{2, 3}}]]],
        {$n, SparseArray[$n], NumericArray[$n, "Real64"], Dataset[$n], ArrayObject[$n]}
    ],
    ConstantArray[{$m . $n, gridArray, {"contract"}}, 5],
    TestID -> "outside-contraction-beside-other-containers"
]

VerificationTest[
    {
        recorded[ArrayContract[Inactive[TensorProduct][ArrayObject[$gridM], $n], {{2, 3}}]],
        recorded[ArrayContract[Inactive[TensorProduct][$gridS, Inactive[TensorContract][Inactive[TensorProduct][$gridM, $gridN], {{2, 3}}]], {{2, 3}}]]
    },
    {{$m . $n, gridArray, {"contract"}}, {$s . $m . $n, gridArray, {"contract", "contract"}}},
    TestID -> "outside-contraction-reaches-into-a-handle-and-a-tree"
]

(* gridArray takes numeric operands only, so a symbolic factor makes it decline:
   nothing is said, and the contraction of the materialized arrays is given. *)
VerificationTest[
    recorded[ArrayContract[Inactive[TensorProduct][z, $gridM, $n], {{2, 3}}]],
    {z ($m . $n), List, {"read"}},
    TestID -> "outside-contraction-declined"
]

shortArray /: ArrayExplicitQ[shortArray[_]] := True
shortArray /: ArrayDimensions[shortArray[a_, ___]] := Dimensions[a]
shortArray /: ArrayMaterialize[shortArray[a_, ___]] := a
shortArray /: ArrayComputeNativeQ[shortArray[_]] := True
shortArray /: ArrayContractNative[_ -> {}, ___, shortArray[_], ___] := $Failed
shortArray /: ArrayContractNative[_, ___, shortArray[_], ___] := shortArray[{1., 2.}]

VerificationTest[
    ArrayContract[Inactive[TensorProduct][shortArray[$m], $n], {{2, 3}}],
    $m . $n,
    {ArrayContractNative::dims},
    TestID -> "outside-contraction-of-other-dimensions-is-not-taken"
]

VerificationTest[
    ArrayContract[shortArray[$s], {{1, 2}}],
    Tr[$s],
    {ArrayContractNative::failed},
    TestID -> "outside-contraction-that-fails-is-not-taken"
]

(* A malformed contraction and one over an empty level are answered as they are
   for lists, and the package is not asked. *)
VerificationTest[
    Quiet[Map[
        Function[c, With[{contraction = ArrayContract[Inactive[TensorProduct][#1, #2], #3] &},
            {asked[contraction[$gridM, Sequence @@ c]], contraction[$gridM, Sequence @@ c] === contraction[$m, Sequence @@ c]}
        ]],
        {{$n, {{2, 9}}}, {ConstantArray[0., {3, 0}], {{2, 3}}}}
    ]],
    ConstantArray[{{}, True}, 2],
    TestID -> "outside-malformed-contraction-is-not-asked"
]

(* Levels of different dimensions do not contract together, and the container is
   left in the node as it is, neither asked nor read. *)
VerificationTest[
    With[{node = Inactive[TensorProduct][$gridM, $n], contraction = Inactive[TensorContract]},
        Block[{$outsideLog = {}, $outsideCalls = {}},
            {
                ArrayContract[node, {{1, 3}}] === contraction[node, {{1, 3}}],
                ArrayMaterialize[contraction[node, {{1, 3}}]] === Unevaluated[ArrayMaterialize[contraction[node, {{1, 3}}]]],
                $outsideLog,
                $outsideCalls
            }
        ]
    ],
    {True, True, {}, {}},
    {ArrayContract::dims, ArrayContract::dims},
    TestID -> "outside-contraction-of-levels-of-different-dimensions"
]


(* === units, lazy and symbolic partners === *)

VerificationTest[
    {
        recorded[ArrayContract[Inactive[TensorProduct][$gridM, QuantityArray[$n, "Meters"]], {{2, 3}}]],
        recorded[ArrayContract[Inactive[TensorProduct][QuantityArray[$v, 1/"Meters"], $gridV, QuantityArray[$v, "Meters"]], {{1, 2, 3}}]],
        recorded[ArrayContract[Inactive[TensorProduct][$cellV, QuantityArray[$v, "Meters"]], {{1, 2}}]],
        recorded[ArrayIndexContract["i j, j k -> i k", {$gridM, QuantityArray[$n, "Meters"]}]]
    },
    {
        {QuantityMagnitude[QuantityArray[$m . $n, "Meters"]], QuantityArray, {"contract", "read"}},
        {Total[$v^3], Real, {"contract"}},
        {Quantity[$v . $v, "Meters"], Quantity, {"contract", "read"}},
        {$m . $n, QuantityArray, {"contract", "read"}}
    },
    TestID -> "outside-units-go-on-the-materialized-result"
]

(* A definition may give its result in any container, and the rest of the call goes
   on from there: a unit is put on it, and a tree and an index function read it. *)
formedArray /: ArrayExplicitQ[formedArray[_, _]] := True
formedArray /: ArrayDimensions[formedArray[_, a_]] := Dimensions[a]
formedArray /: ArrayMaterialize[formedArray[_, a_]] := a
formedArray /: ArrayComputeNativeQ[_formedArray] := True
formedArray /: ArrayTranspose[formedArray[form_, a_], {2, 1}] := form[Transpose[a]]
formedArray /: ArrayContractNative[{{1, 2}, {2, 3}} -> {1, 3}, formedArray[form_, a_], b_ ? MatrixQ] := form[a . b]

VerificationTest[
    Table[
        With[{a = formedArray[form, $m]}, {node = Inactive[TensorContract][Inactive[TensorProduct][a, $n], {{2, 3}}]},
            Map[plainValue, {
                ArrayContract[Inactive[TensorProduct][a, $n], {{2, 3}}],
                QuantityMagnitude[ArrayContract[Inactive[TensorProduct][a, QuantityArray[$n, "Meters"]], {{2, 3}}]],
                ArrayMaterialize[Inactive[Transpose][node, {2, 1}]],
                ArrayMaterialize[Inactive[TensorProduct][node, {1., 2.}]],
                ArrayIndexContract["i j, j k -> k i", {a, $n}],
                ArrayIndexTransform["i j -> (j i)", a]
            }]
        ],
        {form, Prepend[Values[$forms], Identity]}
    ],
    ConstantArray[{$m . $n, $m . $n, Transpose[$m . $n], TensorProduct[$m . $n, {1., 2.}], Transpose[$m . $n], Flatten[Transpose[$m]]}, 6],
    TestID -> "outside-results-in-any-container"
]

VerificationTest[
    With[{contraction = ArrayContract[Inactive[TensorProduct][$gridM, Function[u, {u, 1, u^2}]], {{2, 3}}]},
        {ArrayTier[contraction], contraction[2.]}
    ],
    {"Lazy", $m . {2., 1, 4.}},
    TestID -> "outside-beside-a-lazy-operand"
]

(* Beside a symbolic operand nothing is computed: the container is a leaf of the
   node, uncopied, and contracts when the symbol has a value. *)
VerificationTest[
    Block[{$outsideLog = {}},
        With[{node = ArrayContract[Inactive[TensorProduct][$gridM, MatrixSymbol["K", {3, 4}]], {{2, 3}}]},
            {
                ! FreeQ[node, $gridM], ArrayTier[node], ArrayDimensions[node], $outsideLog,
                ArrayMaterialize[node /. _MatrixSymbol -> $n], $outsideLog
            }
        ]
    ],
    {True, "Symbolic", {2, 4}, {}, $m . $n, {"contract", "read"}},
    TestID -> "outside-beside-a-symbolic-operand"
]


(* === index notation === *)

VerificationTest[
    Map[
        recorded[ReleaseHold[#]] &,
        <|
            "contract" -> Hold[ArrayIndexContract["i j, j k -> i k", {$gridM, $n}]],
            "batch" -> Hold[ArrayIndexContract["b i j, b k -> b k i j", {$gridT, $gridS}]],
            "diagonal" -> Hold[ArrayIndexContract["i i -> i", {$gridS}]],
            "rearrange" -> Hold[ArrayIndexTransform["i j k -> k (i j)", $gridT]],
            "repeat" -> Hold[ArrayIndexTransform["i -> i r", $gridV, {"r" -> 2}]],
            "sum" -> Hold[ArrayIndexReduce["sum", "i j k -> k", $gridT]],
            "mean" -> Hold[ArrayIndexReduce["mean", "i j -> j", $gridM]],
            "product" -> Hold[ArrayIndexApply[Times, "i j, j -> i j", {$gridM, $gridV}]],
            "function" -> Hold[ArrayIndexApply[Sqrt, "i j -> j i", $gridM]],
            "maximum" -> Hold[ArrayIndexReduce["max", "i j -> i", $gridM]]
        |>
    ],
    <|
        "contract" -> {$m . $n, gridArray, {"contract"}},
        "batch" -> {Table[$t[[b, i, j]] $s[[b, k]], {b, 2}, {k, 2}, {i, 3}, {j, 4}], gridArray, {"contract", "transpose"}},
        "diagonal" -> {{1., 4.}, gridArray, {"contract"}},
        "rearrange" -> {ArrayReshape[Transpose[$t, {2, 3, 1}], {4, 6}], gridArray, {"transpose", "reshape"}},
        "repeat" -> {Transpose[{$v, $v}], gridArray, {"contract"}},
        "sum" -> {Total[$t, 2], gridArray, {"contract"}},
        "mean" -> {Mean[$m], gridArray, {"contract"}},
        "product" -> {Map[# $v &, $m], gridArray, {"contract", "transpose"}},
        "function" -> {Sqrt[Transpose[$m]], gridArray, {"transpose", "map"}},
        "maximum" -> {Max /@ $m, List, {"read"}}
    |>,
    TestID -> "outside-index-functions-keep-the-container"
]

(* An inactive result keeps the containers as leaves, and materializing it reads
   the result and not the operands. *)
VerificationTest[
    Block[{$outsideLog = {}},
        With[{tree = ArrayIndexContract["i j, j k, k l -> i l", {$gridS, $gridM, $gridN}, "Inactive" -> True]},
            {! FreeQ[tree, $gridM], ArrayDimensions[tree], $outsideLog, ArrayMaterialize[tree], $outsideLog}
        ]
    ],
    {True, {2, 4}, {}, $s . $m . $n, {"contract", "read"}},
    SameTest -> (Most[#1] === Most[#2] && Last[#1] === Last[#2] &),
    TestID -> "outside-inactive-contraction-reads-the-result"
]

VerificationTest[
    {
        recorded[ArrayMaterialize[Inactive[TensorContract][Inactive[TensorProduct][
            Inactive[TensorContract][Inactive[TensorProduct][$gridS, $gridM], {{2, 3}}], $gridN], {{2, 3}}]]],
        recorded[ArrayMaterialize[Inactive[Transpose][Inactive[TensorContract][Inactive[TensorProduct][$gridM, $gridN], {{2, 3}}], {2, 1}]]],
        recorded[ArrayMaterialize[Inactive[Dot][$gridM, $gridN]]],
        recorded[ArrayMaterialize[Inactive[TensorContract][Inactive[TensorProduct][$cellV, $cellV], {{1, 2}}]]]
    },
    {
        {$s . $m . $n, List, {"contract", "contract", "read"}},
        {Transpose[$m . $n], List, {"contract", "read"}},
        {$m . $n, List, {"read", "read"}},
        {$v . $v, Real, {"contract", "read"}}
    },
    TestID -> "outside-deferred-tree-contracts-in-the-container"
]


(* === arrays without a rank 0 ===

   cellArray gives a full contraction as an array of one element.  It is taken as
   it stands, and a step of an index plan that reads it reads the number. *)

VerificationTest[
    {
        recorded[ArrayContract[$cellS, {{1, 2}}]],
        recorded[ArrayIndexContract["i, i ->", {$cellV, $cellV}]],
        recorded[ArrayIndexContract["1, i -> i", {outsideArray[cellArray, {5.}], $cellV}]],
        recorded[ArrayIndexContract["1, i j, j k -> i k", {outsideArray[cellArray, {5.}], $cellM, $n}]],
        recorded[ArrayIndexContract["1 1, 1 ->", {outsideArray[cellArray, {{5.}}], outsideArray[cellArray, {2.}]}]],
        recorded[ArrayIndexContract["i i -> r", {$cellS}, {"r" -> 2}]],
        recorded[ArrayIndexReduce["sum", "i j -> 1 1", $cellM]],
        recorded[ArrayIndexReduce["mean", "i j ->", $cellM]]
    },
    {
        {{5.}, cellArray, {"contract"}},
        {{14.}, cellArray, {"contract"}},
        {5. $v, cellArray, {"reshape", "contract"}},
        {5. $m . $n, cellArray, {"reshape", "contract"}},
        {{10.}, cellArray, {"reshape", "reshape", "contract"}},
        {{5., 5.}, cellArray, {"contract", "contract"}},
        {{{21.}}, cellArray, {"contract", "contract"}},
        {{3.5}, cellArray, {"contract"}}
    },
    TestID -> "outside-a-number-as-an-array-of-one-element"
]


(* === random contractions against the same ones over lists === *)

randomEntries[dims_] := ArrayReshape[RandomInteger[{-3, 3}, Times @@ dims], dims]

randomOperand[] := With[{dims = RandomChoice[{1, 2, 3}, RandomInteger[{1, 3}]], k = RandomInteger[{2, 4}]},
    Switch[RandomInteger[{1, 10}],
        1, {1/3, 1/3, {}},
        2, With[{delta = Inactive[SymbolicDeltaProductArray][ConstantArray[2, k], {Range[RandomInteger[{2, k}]]}]}, {delta, delta, ConstantArray[2, k]}],
        3, With[{ones = SymbolicOnesArray[dims]}, {ones, ones, dims}],
        4, With[{a = randomEntries[dims]}, {a, SparseArray[a], dims}],
        5, With[{a = randomEntries[dims]}, {a, outsideArray[boxArray, a], dims}],
        6, With[{a = randomEntries[dims]}, {a, givenArray[RandomChoice[Values[$forms]], a], dims}],
        _, With[{a = randomEntries[dims]}, {a, outsideArray[RandomChoice[{gridArray, cellArray}], a], dims}]
    ]
]

randomGroups[dims_] := Module[{free = RandomSample[Range[Length[dims]]], groups = {}},
    Do[
        If[free =!= {}, AppendTo[groups, Take[Select[free, dims[[#]] === dims[[First[free]]] &], UpTo[RandomInteger[{1, 3}]]]]];
        free = Complement[free, Catenate[groups]],
        {RandomInteger[{0, 3}]}
    ];
    groups
]

(* the value of a contraction of a given rank, whatever holds it *)
contractedValue[a_, rank_] := With[{value = plainValue[a]}, If[rank === 0 && ListQ[value], First[value], value]]

randomContraction[] := With[{operands = Table[randomOperand[], RandomInteger[{1, 4}]]},
    With[{groups = randomGroups[Catenate[operands[[All, 3]]]]},
        With[{rank = Length[Catenate[operands[[All, 3]]]] - Length[Catenate[groups]]},
            {operands[[All, 2]], groups} -> SameQ[
                contractedValue[ArrayContract[Inactive[TensorProduct] @@ operands[[All, 2]], groups], rank],
                contractedValue[ArrayContract[Inactive[TensorProduct] @@ operands[[All, 1]], groups], rank]
            ]
        ]
    ]
]

VerificationTest[
    BlockRandom[Select[Table[randomContraction[], 250], MatchQ[_ -> Except[True]]], RandomSeeding -> 1],
    {},
    TestID -> "outside-random-contractions-match-the-lists"
]

$randomSizes = <|"a" -> 2, "b" -> 3, "c" -> 2, "d" -> 1|>

randomIndexCall[] := Module[{term, shape, extent, inputs, output, descriptor, arrays, outside, bindings, call, rank},
    term[] := RandomChoice[{5, 1, 1} -> {{RandomChoice[Keys[$randomSizes]]}, RandomSample[Keys[$randomSizes], 2], {}}];
    shape[terms_] := StringRiffle[Map[Switch[Length[#], 0, "1", 1, First[#], _, "(" <> StringRiffle[#, " "] <> ")"] &, terms], " "];
    extent[axes_] := Times @@ Lookup[$randomSizes, axes];
    inputs = Table[term[], RandomInteger[{1, 3}], RandomInteger[{0, 3}]];
    output = Fold[If[IntersectingQ[Catenate[#1], #2], #1, Append[#1, #2]] &, {}, Table[term[], RandomInteger[{0, 3}]]];
    descriptor = StringRiffle[shape /@ inputs, ", "] <> " -> " <> shape[output];
    bindings = Normal[KeyTake[$randomSizes, Union[Catenate[Catenate[inputs]], Catenate[output]]]];
    arrays = Map[If[# === {}, RandomInteger[{-3, 3}], randomEntries[extent /@ #]] &, inputs];
    outside = Map[
        If[ListQ[#], RandomChoice[{outsideArray[RandomChoice[{gridArray, cellArray, boxArray}], #] &, givenArray[RandomChoice[Values[$forms]], #] &}][#], #] &,
        arrays
    ];
    call = RandomChoice[{
        ArrayIndexContract[descriptor, #, bindings] &,
        ArrayMaterialize[ArrayIndexContract[descriptor, #, bindings, "Inactive" -> True]] &,
        ArrayIndexReduce["mean", descriptor, First[#], bindings] &
    }];
    rank = Length[output];
    descriptor -> With[{given = Quiet[call[outside]], expected = Quiet[call[arrays]]},
        If[ MatchQ[expected, _ArrayIndexContract | _ArrayIndexReduce | _ArrayMaterialize],
            Head[given] === Head[expected],
            contractedValue[given, rank] === contractedValue[expected, rank]
        ]
    ]
]

VerificationTest[
    BlockRandom[Select[Table[randomIndexCall[], 250], MatchQ[_ -> Except[True]]], RandomSeeding -> 1],
    {},
    TestID -> "outside-random-index-calls-match-the-lists"
]

EndTestSection[]
