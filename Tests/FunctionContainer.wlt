(* An unapplied Function is a container whose elements wait for an argument.  What
   an operation gives of one is a Function that gives, at an argument, what the
   operation gives of the value there: the body is not evaluated in place of the
   argument, and no value and no name goes in or out of it on the way.

   The Functions are globals, since a scoping construct renames the parameters of
   the Functions inside it. *)

$matrix = {{1, 2}, {3, 4}}

(* The first body is algebra.  Each of the others holds something that answers
   differently for a symbol than for the argument. *)
$bodies = {
    Function[fcT, {{1, fcT}, {fcT^2, Cos[fcT]}}],
    Function[fcT, If[NumericQ[fcT], {{1, fcT}, {fcT^2, 3}}, {{0, 0}, {0, 0}}]],
    Function[fcT, {{1, Boole[NumberQ[fcT]]}, {Length[Range[2 fcT]], fcT}}],
    Function[fcT, With[{m = {{fcT, 1}, {2, fcT}}}, If[Order[fcT, 5] === 1, m, m . m]]],
    Function[fcT, SparseArray[{{fcT, 0}, {0, Boole[EvenQ[fcT]]}}]],
    Function[fcT, QuantityArray[{{fcT, 1}, {2, Boole[EvenQ[fcT]]}}, "Meters"]],
    {{#, Boole[EvenQ[#]]}, {2, #^2}} &,
    Function[Null, {{#, Boole[EvenQ[#]]}, {2, #^2}}]
}

(* The same two kinds with array atoms for the rows. *)
$sparseRows = {
    Function[fcT, {SparseArray[{fcT, 0}], SparseArray[{0, fcT}]}],
    Function[fcT, {SparseArray[{fcT, 0}], SparseArray[{0, Boole[EvenQ[fcT]]}]}]
}

Scan[ArrayDeclareShape[#, {2, 2}] &, Join[$bodies, $sparseRows]]

$operations = <|
    "transpose" -> (ArrayTranspose[#, {2, 1}] &),
    "diagonal" -> (ArrayTranspose[#, {1, 1}] &),
    "conjugate" -> ArrayConjugate,
    "vector" -> ArrayVector,
    "reshape" -> (ReshapeArray[#, {4, 1}] &),
    "pad" -> (PadArray[#, 1] &),
    "map" -> Function[a, ArrayMap[#^2 &, a]],
    "map a test" -> (ArrayMap[NumberQ, #] &),
    "map over rows" -> (ArrayMap[Total, #, {1}] &),
    "map an order over rows" -> (ArrayMap[Sort, #, {1}] &),
    "trace" -> (ArrayContract[#, {{1, 2}}] &),
    "contract" -> (ArrayContract[Inactive[TensorProduct][$matrix, #], {{2, 3}}] &),
    "contract with a SparseArray" -> (ArrayContract[Inactive[TensorProduct][#, SparseArray[$matrix]], {{2, 3}}] &),
    "index contract" -> (ArrayIndexContract["i j, j k -> k i", {#, $matrix}] &),
    "index transform" -> (ArrayIndexTransform["i j -> (j i)", #] &),
    "sum" -> (ArrayIndexReduce["sum", "i [j]", #] &),
    "largest" -> (ArrayIndexReduce["max", "i [j]", #] &),
    "largest of all" -> (ArrayIndexReduce["max", "[i] [j]", #] &),
    "count" -> (ArrayIndexReduce["count_nonzero", "i [j]", #] &),
    "reduce" -> (ArrayIndexReduce[First @* Sort, "i [j]", #] &),
    "reduce all" -> (ArrayIndexReduce[First @* Sort, "[i] [j]", #] &),
    "apply" -> (ArrayIndexApply[Reverse @* Sort, "i [j]", #] &),
    "apply to two" -> (ArrayIndexApply[Order, "i j, i j", {#, $matrix}] &)
|>

(* The positions of the bodies for which the two ways differ.  A contraction that
   leaves no array gives a scalar of unapplied elements, which a rule applies. *)
differing[bodies_][operation_] := Flatten[Position[
    Map[
        Function[f, With[{result = operation[f]},
            Normal[If[MatchQ[result, _Function], result[2], ArrayReplaceAll[result, {fcT -> 2, \[FormalT] -> 2}]]] === Normal[operation[f[2]]]
        ]],
        bodies
    ],
    Except[True],
    {1},
    Heads -> False
]]

BeginTestSection["function container - operations and the application"]

VerificationTest[
    Map[differing[$bodies], $operations],
    Map[{} &, $operations],
    TestID -> "function-operations-commute-with-the-application"
]

(* A list of sparse vectors is no array to contract by itself, and mapping at
   level 1 gives a function the vectors, which Sort does not take. *)
VerificationTest[
    With[{operations = KeyDrop[$operations, {"trace", "map an order over rows"}]}, Select[Map[differing[$sparseRows], operations], # =!= {} &]],
    <||>,
    TestID -> "function-operations-over-array-atoms"
]

(* The symbol of a parameter may hold a value.  It is a name in the Function and
   nothing else. *)
VerificationTest[
    Block[{fcT = 5}, Map[differing[$bodies], $operations]],
    Map[{} &, $operations],
    TestID -> "function-operations-with-a-value-for-the-parameter"
]

(* Algebra is computed, and any other body stays as it is written with the
   operation around it. *)
VerificationTest[
    {
        ArrayIndexContract["i j, j -> i", {{{1, 2, 3}, {2, 4, 6}}, Function[fcT, {1, fcT, fcT^2}]}],
        Block[{fcT = 5}, ArrayIndexContract["i j, j -> i", {{{1, 2, 3}, {2, 4, 6}}, Function[fcT, {1, fcT, fcT^2}]}]],
        ArrayIndexContract["i j, j -> i", {{{1, 2, 3}, {2, 4, 6}}, Function[fcT, If[NumericQ[fcT], {1, fcT, fcT^2}, {0, 0, 0}]]}],
        ArrayTranspose[Function[fcT, If[NumericQ[fcT], {{1, fcT}}, {{0, 0}}]], {2, 1}]
    },
    {
        Function[fcT, {1 + 2 fcT + 3 fcT^2, 2 + 4 fcT + 6 fcT^2}],
        Function[fcT, {1 + 2 fcT + 3 fcT^2, 2 + 4 fcT + 6 fcT^2}],
        Function[fcT, ArrayContract[Inactive[TensorProduct][{{1, 2, 3}, {2, 4, 6}}, If[NumericQ[fcT], {1, fcT, fcT^2}, {0, 0, 0}]], {{2, 3}}]],
        Function[fcT, Transpose[If[NumericQ[fcT], {{1, fcT}}, {{0, 0}}], {2, 1}]]
    },
    TestID -> "function-operations-closed-and-held"
]

(* A body runs when the result is applied, and once.  An operation needs only the
   shape, which is declared here and carries over to every result. *)
VerificationTest[
    (
        $counted = Function[fcT, $runs++; {{3, fcT}, {fcT, 1}}];
        ArrayDeclareShape[$counted, {2, 2}];
        $runs = 0;
        $chained = ArrayVector[ArrayMap[Sort, ArrayTranspose[ArrayContract[Inactive[TensorProduct][$matrix, $counted], {{2, 3}}], {2, 1}], {1}]];
        {ArrayDimensions[$chained], ArrayDimensions[ArrayMap[{#, 1} &, $counted]], $runs, $chained[2], $runs}
    ),
    {{4}, {2, 2, 2}, 0, {7, 17, 4, 10}, 1},
    TestID -> "function-body-runs-once-per-application"
]

VerificationTest[
    (
        $random = Function[fcT, RandomReal[fcT, {2, 2}]];
        With[{transposed = ArrayTranspose[$random, {2, 1}]},
            {
                transposed[1] === transposed[1],
                BlockRandom[SeedRandom[3]; transposed[1]] === Transpose[BlockRandom[SeedRandom[3]; $random[1]]]
            }
        ]
    ),
    {False, True},
    TestID -> "function-body-draws-for-each-application"
]

EndTestSection[]


BeginTestSection["function container - names"]

(* A symbol of another operand, of a mapped function or of a rule is another one
   than a parameter of the same name, which is renamed beside it. *)
VerificationTest[
    {
        ArrayIndexContract["i j, j -> i", {{{fcT, 2, 3}, {2, 4, 6}}, Function[fcT, {1, fcT, fcT^2}]}][2],
        ArrayMap[# + fcT &, Function[fcT, {1, fcT}]][2],
        ArrayMap[If[NumericQ[#], fcT, #] &, Function[fcT, {1, fcT}]][2],
        ArrayReplaceAll[Function[fcT, {fcA, fcT}], fcA -> fcT][2],
        ArrayReplaceAll[Function[{fcT, fcS}, {fcS, fcT}], fcS -> fcT][2]
    },
    {{16 + fcT, 34}, {1 + fcT, 2 + fcT}, {fcT, fcT}, {fcT, 2}, {fcT, 2}},
    TestID -> "function-parameter-renamed-beside-a-free-symbol"
]

(* The same where the symbol is inside an array atom. *)
VerificationTest[
    Map[Normal, {
        ArrayIndexContract["i j, j -> i", {{SparseArray[{fcT, 0}], SparseArray[{0, 1}]}, Function[fcT, {fcT, 1}]}][2],
        ArrayMap[Evaluate[# . SparseArray[{fcT, 1}]] &, Function[fcT, {{fcT, 1}, {1, 1}}], {1}][2],
        ArrayReplaceAll[Function[fcT, {{fcT, 1}, fcA}], fcA -> SparseArray[{fcT, 0}]][2],
        ArrayReplaceAll[Function[{fcT, fcS}, {{fcT, 1}, fcS}], fcS -> SparseArray[{fcT, 0}]][2]
    }],
    {{2 fcT, 1}, {1 + 2 fcT, 1 + fcT}, {{2, 1}, {fcT, 0}}, {{2, 1}, {fcT, 0}}},
    TestID -> "function-parameter-renamed-beside-a-symbol-in-an-atom"
]

(* An array atom that is in the body already takes its argument from a rule and
   from what an operation gives. *)
VerificationTest[
    Table[
        Map[Normal, {ArrayReplaceAll[f, fcT -> 2], ArrayConjugate[f][2], Map[#[2] &, ArrayMaterialize[f], {2}]}],
        {f, {
            Function[fcT, Evaluate[SparseArray[{{fcT, 0}, {1, fcT}}]]],
            Function[fcT, Evaluate[LowerTriangularMatrix[{{fcT, 0}, {1, fcT}}]]],
            Function[fcT, Evaluate[{SparseArray[{fcT, 0}], SparseArray[{1, fcT}]}]]
        }}
    ],
    ConstantArray[{{2, 0}, {1, 2}}, {3, 3}],
    TestID -> "function-body-that-holds-an-atom"
]

(* The parameter of a mapped function is that function's own, and the result
   keeps the name that a rule is written with. *)
VerificationTest[
    {
        ArrayMap[Function[fcT, fcT^2], Function[fcT, {1, fcT}]],
        ArrayReplaceAll[ArrayMap[Function[fcT, NumericQ[fcT]], Function[fcT, {fcA, fcT}]], fcT -> 2]
    },
    {Function[fcT, {1, fcT^2}], {False, True}},
    TestID -> "function-parameter-beside-a-bound-symbol"
]

(* A symbol that holds a number stays in the result by its name, and the result
   follows its value as any Function does. *)
VerificationTest[
    Block[{fcW = 7},
        $scaled = ArrayMap[fcW # &, Function[fcT, {fcT, fcW}]];
        {$scaled === Function[fcT, {fcT fcW, fcW^2}], $scaled[2], Block[{fcW = 1}, $scaled[2]]}
    ],
    {True, {14, 49}, {2, 1}},
    TestID -> "function-number-kept-by-name"
]

(* A parameter that is a list, and one whose symbol has a meaning of its own. *)
VerificationTest[
    {
        ArrayConjugate[Function[fcV, {Max[fcV], 1}]][{3, 9}],
        ArrayConjugate[Function[E, {Log[E], E}]][2]
    },
    {{9, 1}, {Log[2], 2}},
    TestID -> "function-parameter-that-is-no-plain-symbol"
]

(* Some of the parameters bound: the test of the body waits for the last one. *)
VerificationTest[
    With[{curried = ArrayReplaceAll[Function[{fcS, fcT}, If[NumericQ[fcS + fcT], {fcS, fcT}, {0, 0}]], fcS -> 2]},
        {curried, curried[3], Map[#[3] &, ArrayMaterialize[curried]]}
    ],
    {Function[{fcT}, If[NumericQ[2 + fcT], {2, fcT}, {0, 0}]], {2, 3}, {2, 3}},
    TestID -> "function-partial-binding-holds-the-body"
]

EndTestSection[]


BeginTestSection["function container - functions of the caller"]

(* A function is called on what the body gives and not on unapplied elements,
   among which it would find no number and no order. *)
VerificationTest[
    {
        ArrayMap[Count[#, x_ /; x > 1] &, Function[fcT, {{3, fcT}, {fcT, 1}}], {1}],
        ArrayIndexReduce[First @* Sort, "i [j]", Function[fcT, {{3, fcT}, {fcT, 1}}]],
        ArrayIndexReduce["max", "i [j]", Function[fcT, {{3, fcT}, {fcT, 1}}]],
        ArrayIndexApply[ArrayPad[#, {0, 1}] &, "i [j] -> i [k]", Function[fcT, {{3, fcT}, {fcT, 1}}], {"k" -> 3}]
    },
    {
        Function[fcT, ArrayMap[Count[#, x_ /; x > 1] &, {{3, fcT}, {fcT, 1}}, {1}]],
        Function[fcT, ArrayIndexReduce[First @* Sort, "i [j]", {{3, fcT}, {fcT, 1}}]],
        Function[fcT, {Max[3, fcT], Max[1, fcT]}],
        Function[fcT, ArrayIndexApply[ArrayPad[#, {0, 1}] &, "i [j] -> i [k]", {{3, fcT}, {fcT, 1}}, {"k" -> 3}]]
    },
    TestID -> "function-calls-held-in-the-body"
]

(* An algebraic function gives a closed form, also where it is called by its name,
   and it reads the assumptions made about the parameter. *)
VerificationTest[
    {
        ArrayMap[Symbol["Simplify"][#] &, Function[fcT, {Abs[fcT], Cos[fcT]^2 + Sin[fcT]^2}]],
        Assuming[fcT > 0, ArrayMap[Simplify, Function[fcT, {Abs[fcT], Cos[fcT]^2 + Sin[fcT]^2}]]]
    },
    {Function[fcT, {Abs[fcT], 1}], Function[fcT, {fcT, 1}]},
    TestID -> "function-algebraic-calls-computed"
]

(* Several Functions of one application take their arguments by name. *)
VerificationTest[
    {
        ArrayIndexApply[Plus, "i, i", {Function[fcT, {fcT, 1}], Function[fcT, {1, fcT}]}],
        ArrayIndexApply[Plus, "i, i", {Function[fcT, {fcT, 1}], Function[fcS, {1, fcS}]}],
        ArrayIndexApply[Boole[TrueQ[#1 > #2]] &, "i, i, i", {Function[fcT, {fcT, 1}], {1, 1}, Function[fcT, {1, fcT}]}],
        ArrayIndexApply[Boole[TrueQ[#1 > #3]] &, "i, i, i", {Function[fcT, {fcT, 1}], {1, 1}, Function[fcT, {1, fcT}]}][2]
    },
    {
        Function[fcT, {1 + fcT, 1 + fcT}],
        Function[{fcT, fcS}, {1 + fcT, 1 + fcS}],
        Function[fcT, ArrayIndexApply[Boole[TrueQ[#1 > #2]] &, "i, i, i", {{fcT, 1}, {1, 1}, {1, fcT}}]],
        {1, 0}
    },
    TestID -> "function-several-in-one-application"
]

(* A prepared plan is held as the caller gave it, and a call that is declined for
   any value is declined at once. *)
VerificationTest[
    {
        ArrayIndexReduce[First @* Sort, ArrayIndexPlan["i j -> i", {{2, 2}}], Function[fcT, {{3, fcT}, {fcT, 1}}]][2],
        MatchQ[ArrayIndexReduce[{1, 2} &, "[i]", Function[fcT, {fcT, 1}]], _ArrayIndexReduce]
    },
    {{2, 1}, True},
    {ArrayIndexReduce::shape},
    TestID -> "function-calls-with-a-plan-and-declined"
]

EndTestSection[]
