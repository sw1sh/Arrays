(* Tests for the two index operations that call a function: ArrayIndexReduce,
   one value for each block of the axes the output drops, and ArrayIndexApply, a
   function of the blocks its descriptor targets.

   The expected values are written out or computed by an independent Wolfram
   Language expression, so a test compares two routes to one answer.  Entries
   are exact wherever the operation is, and the reductions with an inexact form
   are compared at machine precision. *)

$r = {{1, 5, 3}, {7, 2, 6}}
$rn = N[$r]
$c = Array[100 #1 + 10 #2 + #3 &, {2, 3, 4}]
$pair = {{1, 9}, {8, 4}}
$grid = SparseArray[{{1, 1} -> -5, {2, 3} -> 7}, {2, 3}]
$meters = QuantityArray[$r, "Meters"]
$symR = ArraySymbol["R", {2, 3}]
$near = Function[{x, y}, Max[Abs[Flatten[{x - y}]]] < 10^-12]


BeginTestSection["indexblocks - named reductions"]

(* Every name against the definition it abbreviates, over an axis the bracket
   marks and the output therefore drops. *)
VerificationTest[
    KeyValueMap[
        Function[{name, definition}, name -> (ArrayIndexReduce[name, "b [s]", $r] === Map[definition, $r])],
        <|
            "sum" -> Total, "mean" -> Mean, "max" -> Max, "min" -> Min, "prod" -> Apply[Times],
            "var" -> (Mean[(# - Mean[#])^2] &), "std" -> (Sqrt[Mean[(# - Mean[#])^2]] &),
            "count_nonzero" -> (Count[#, Except[0]] &),
            "any" -> (AnyTrue[#, # != 0 &] &), "all" -> (AllTrue[#, # != 0 &] &)
        |>
    ],
    Map[# -> True &, {"sum", "mean", "max", "min", "prod", "var", "std", "count_nonzero", "any", "all"}],
    TestID -> "indexblocks-named-reductions-over-exact-entries"
]

VerificationTest[
    KeyValueMap[
        Function[{name, definition}, $near[ArrayIndexReduce[name, "b [s]", $rn], Map[definition, $rn]]],
        <|
            "sum" -> Total, "mean" -> Mean, "max" -> Max, "min" -> Min, "prod" -> Apply[Times],
            "var" -> (Mean[(# - Mean[#])^2] &), "std" -> (Sqrt[Mean[(# - Mean[#])^2]] &),
            "logsumexp" -> (Log[Total[Exp[#]]] &)
        |>
    ],
    ConstantArray[True, 8],
    TestID -> "indexblocks-named-reductions-over-machine-entries"
]

(* The largest entry is taken out of the exponential, so entries whose own
   exponentials overflow or vanish have a finite answer, and a row whose
   largest entry is infinite is that infinity. *)
VerificationTest[
    {
        $near[ArrayIndexReduce["logsumexp", "[a]", {1000., 1000.}], 1000 + Log[2.]],
        $near[ArrayIndexReduce["logsumexp", "[a]", {-1000., -1000.}], -1000 + Log[2.]],
        ArrayIndexReduce["logsumexp", "a [b]", {{-Infinity, -Infinity}, {-Infinity, 0}, {Infinity, 0}}],
        ArrayIndexReduce["logsumexp", "[a]", {0, 1, 2}]
    },
    {True, True, {-Infinity, 0, Infinity}, 2 + Log[1 + E^-2 + E^-1]},
    TestID -> "indexblocks-logsumexp-does-not-overflow"
]

(* The variance is the population's, so one entry has none, and a distance is
   an absolute value, so complex entries have a real variance. *)
VerificationTest[
    {
        ArrayIndexReduce["var", "a [b]", {{5}, {7}}],
        ArrayIndexReduce["var", "[a]", {1 + I, 2, 3 I}],
        ArrayIndexReduce["var", "[a]", Developer`ToPackedArray[{1. + I, 2. + 0. I, 3. I}]]
    },
    {{0, 0}, 20/9, 20./9},
    SameTest -> (MatchQ[#1[[;; 2]], #2[[;; 2]]] && Head[#1[[3]]] === Real && $near[#1[[3]], #2[[3]]] &),
    TestID -> "indexblocks-variance-is-the-populations-and-real"
]

(* A product of machine integers past machine size stays exact. *)
VerificationTest[
    {
        ArrayIndexReduce["prod", "[a]", ConstantArray[10, 30]],
        ArrayIndexReduce["prod", "a [b]", {{1/2, 2/3, 3/4}, {x, y, x}}]
    },
    {10^30, {1/4, x^2 y}},
    TestID -> "indexblocks-product-stays-exact"
]

(* An entry is true when it is True or a nonzero number, and one that is
   neither stays undecided in the answer rather than being decided. *)
VerificationTest[
    {
        ArrayIndexReduce["any", "a [b]", {{True, False}, {False, False}}],
        ArrayIndexReduce["all", "a [b]", {{True, True}, {True, False}}],
        ArrayIndexReduce["count_nonzero", "a [b]", {{True, False}, {True, True}}],
        ArrayIndexReduce["all", "a [b]", {{1, u}, {0, u}}]
    },
    {{True, False}, {True, False}, {1, 2}, {u != 0, False}},
    TestID -> "indexblocks-truth-of-booleans-and-symbols"
]

EndTestSection[]


BeginTestSection["indexblocks - what a reduction reads"]

(* A function gets the LIST of a block's entries, the reduced axes varying in
   the order the input shape writes them, so one function reduces any number of
   axes at once. *)
VerificationTest[
    ArrayIndexReduce[g, "a [b] c [d]", Array[e, {1, 2, 2, 2}]],
    {{
        g[{e[1, 1, 1, 1], e[1, 1, 1, 2], e[1, 2, 1, 1], e[1, 2, 1, 2]}],
        g[{e[1, 1, 2, 1], e[1, 1, 2, 2], e[1, 2, 2, 1], e[1, 2, 2, 2]}]
    }},
    TestID -> "indexblocks-a-reducer-gets-the-entries-in-order"
]

(* Brackets and an output name the same reduction, in either dialect. *)
VerificationTest[
    {
        ArrayIndexReduce[Max, "b [s]", $r],
        ArrayIndexReduce[Max, "b s -> b", $r],
        ArrayIndexReduce[Max, "b [s] -> b", $r],
        ArrayIndexReduce[Max, "bs->b", $r],
        ArrayIndexReduce[Max, {{b_, #s}}, $r],
        ArrayIndexReduce[Max, {{b_, s_}} :> {{b}}, $r]
    },
    ConstantArray[{5, 7}, 6],
    TestID -> "indexblocks-brackets-and-an-output-name-one-reduction"
]

(* The rest of the descriptor is a rearrangement: composites split and merge,
   the output orders its axes, an axis only the output has is repeated, and an
   axis repeated within the operand is read off the diagonal. *)
VerificationTest[
    {
        ArrayIndexReduce["max", "a (b c) -> a b", ArrayReshape[Range[12], {2, 6}], {"b" -> 3}],
        ArrayIndexReduce["max", "a [(b c)]", ArrayReshape[Range[12], {2, 6}], {"b" -> 3}],
        ArrayIndexReduce["max", "a [b] c -> c a", $c] === Transpose[Map[Max, Transpose[$c, {1, 3, 2}], {2}]],
        ArrayIndexReduce["max", "a b [c] -> (a b)", $c] === Flatten[Map[Max, $c, {2}]],
        ArrayIndexReduce["max", "a [b] -> a h", $r, {"h" -> 2}],
        ArrayIndexReduce["max", "i i ->", $pair],
        ArrayIndexReduce["mean", "i i ->", $pair],
        ArrayIndexReduce["max", "i i j -> i", Array[100 #1 + 10 #2 + #3 &, {2, 2, 3}]]
    },
    {{{2, 4, 6}, {8, 10, 12}}, {6, 12}, True, True, {{5, 5}, {7, 7}}, 4, 5/2, {113, 223}},
    TestID -> "indexblocks-a-reduction-rearranges-what-it-keeps"
]

(* A composite whose factor alone is targeted keeps the factors that are left. *)
VerificationTest[
    ArrayIndexReduce["sum", {{a_, CircleTimes["b", #c]}}, ArrayReshape[Range[12], {2, 6}], {"b" -> 3}],
    {{3, 7, 11}, {15, 19, 23}},
    TestID -> "indexblocks-a-targeted-factor-leaves-its-composite"
]

(* An output that keeps every axis reduces blocks of one entry, and a rank-0
   operand is one block of one entry. *)
VerificationTest[
    {
        ArrayIndexReduce[g, "a b -> a b", {{1, 2}}],
        ArrayIndexReduce["var", "a b -> a b", {{1, 2}}],
        ArrayIndexReduce["max", {{}} :> {{}}, 5]
    },
    {{{g[{1}], g[{2}]}}, {{0, 0}}, 5},
    TestID -> "indexblocks-a-block-of-one-entry"
]

(* A prepared object saves the parse and the solve, and the operand may be given
   in a list as it is to a contraction. *)
VerificationTest[
    {
        ArrayIndexReduce["max", ArrayIndexPlan["b [s] -> b", {{2, 3}}], $r],
        ArrayIndexReduce["max", ArrayIndexPattern["b [s] -> b"], $r],
        ArrayIndexReduce["max", ArrayIndexPattern["b [s]", "DefaultOutput" -> "Untargeted"], $r],
        ArrayIndexReduce["max", "b [s]", {$r}]
    },
    ConstantArray[{5, 7}, 4],
    TestID -> "indexblocks-reduction-by-a-prepared-object"
]

(* Over entries only a function understands the function is what runs, whatever
   name it shares: Mean of dates is a date. *)
VerificationTest[
    ArrayIndexReduce[Mean, "[d]", {DateObject[{2026, 1, 1}], DateObject[{2026, 1, 3}]}],
    DateObject[{2026, 1, 2}],
    SameTest -> (DateList[#1] === DateList[#2] &),
    TestID -> "indexblocks-a-function-reads-entries-of-its-own-kind"
]

EndTestSection[]


BeginTestSection["indexblocks - reductions across tiers and containers"]

(* "sum" and "mean" are contractions, so they keep the tier: a symbol gives the
   inert node, with the scale of a mean a factor of it, and substituting gives
   the explicit answer.  Total and Mean are the same reductions. *)
VerificationTest[
    With[{sum = ArrayIndexReduce["sum", "a [b]", $symR], mean = ArrayIndexReduce["mean", "a [b]", $symR]},
        {
            sum,
            mean,
            Map[ArrayDimensions, {sum, mean}],
            Map[ArrayMaterialize[# /. $symR -> $r] &, {sum, mean}],
            ArrayIndexReduce[Total, "a [b]", $symR] === sum,
            ArrayIndexReduce[Mean, "a [b]", $symR] === mean
        }
    ],
    {
        Inactive[TensorContract][Inactive[TensorProduct][ArraySymbol["R", {2, 3}]], {{2}}],
        Inactive[TensorContract][Inactive[TensorProduct][ArraySymbol["R", {2, 3}], 1/3], {{2}}],
        {{2}, {2}},
        {{9, 15}, {3, 5}},
        True,
        True
    },
    TestID -> "indexblocks-sum-and-mean-keep-a-symbol-inert"
]

VerificationTest[
    ArrayDimensions[ArrayIndexReduce["mean", "a [b]", ArraySymbol["A", {extN, extK}]]],
    {extN},
    TestID -> "indexblocks-mean-over-a-symbolic-extent"
]

(* A lazy container stays lazy under a sum.  Any other reduction materializes
   it, and the expressions it gives substitute to the reduction's value at the
   point, which reducing an interpolation's grid would not. *)
VerificationTest[
    {
        ArrayIndexReduce["sum", "a [b]", Function[t, {{Cos[t], Sin[t]}, {1, t}}]],
        ArrayReplaceAll[ArrayIndexReduce["max", "a [b]", Function[t, {{Cos[t], Sin[t]}, {1, t}}]], t -> 0],
        ArrayIndexReduce["max", "a [b]", Piecewise[{{{{1, 2}, {3, 4}}, z < 0}}, {{5, 6}, {7, 8}}]] /. z -> 1
    },
    {Function[t, {Cos[t] + Sin[t], 1 + t}], {1, 1}, {6, 8}},
    TestID -> "indexblocks-lazy-operands"
]

(* A SparseArray is reduced with its background counted, a sum staying sparse
   and everything else coming back dense. *)
VerificationTest[
    {
        With[{s = ArrayIndexReduce["sum", "a [b]", $grid]}, {Head[s], Normal[s]}],
        Map[ArrayIndexReduce[#, "a [b]", $grid] &, {"max", "min", "prod", "count_nonzero", "any", "all", "var"}],
        ArrayIndexReduce[Length, "a [b]", $grid]
    },
    {
        {SparseArray, {-5, 7}},
        {{0, 7}, {-5, 0}, {0, 0}, {1, 1}, {True, True}, {False, False}, {50/9, 98/9}},
        {3, 3}
    },
    TestID -> "indexblocks-sparse-operands-count-their-background"
]

(* A list of sparse rows, or of arrays with units, gives a function the entries
   and not the rows. *)
VerificationTest[
    With[{rows = {SparseArray[{2, 0, 3}], SparseArray[{0, 1, 0}]}, lengths = {QuantityArray[{2, 1}, "Meters"], QuantityArray[{3, 4}, "Meters"]}},
        {
            ArrayIndexReduce[First @* Sort, "i [j]", rows],
            ArrayIndexReduce[Last @* Sort, "[i] j", rows],
            ArrayIndexApply[Reverse @* Sort, "i [j]", rows],
            ArrayIndexApply[Order, "i j, i j", {rows, {{1, 1, 1}, {1, 1, 1}}}],
            ArrayIndexReduce[First @* Sort, "i j [k]", {rows, {{4, 5, 6}, {7, 8, 9}}}],
            Normal[ArrayIndexReduce[Last @* Sort, "i [j]", lengths]]
        }
    ],
    {
        {0, 0},
        {2, 1, 3},
        {{3, 2, 0}, {1, 0, 0}},
        {{-1, 1, -1}, {1, 0, 1}},
        {{0, 0}, {4, 7}},
        {Quantity[2, "Meters"], Quantity[4, "Meters"]}
    },
    TestID -> "indexblocks-operands-with-atoms-for-rows"
]

VerificationTest[
    {
        Map[Developer`PackedArrayQ[ArrayIndexReduce[#, "a [b]", Developer`ToPackedArray[$rn]]] &, {"sum", "mean", "max", "var", "prod"}],
        ArrayIndexReduce["max", "a [b]", NumericArray[$r, "Integer32"]],
        ArrayIndexReduce["max", "a [b]", ArrayObject[$r]]
    },
    {ConstantArray[True, 5], {5, 7}, {5, 7}},
    TestID -> "indexblocks-packed-and-wrapped-operands"
]

(* A unit goes back raised to the power the reduction scales by, and a function
   the catalog does not know is given the quantities. *)
VerificationTest[
    {
        ArrayIndexReduce["mean", "a [b]", $meters],
        ArrayIndexReduce["max", "a [b]", $meters],
        ArrayIndexReduce["var", "a [b]", $meters],
        ArrayIndexReduce["prod", "[a]", QuantityArray[{2, 3}, "Meters"]],
        ArrayIndexReduce["any", "a [b]", $meters],
        ArrayIndexReduce[Median, "a [b]", $meters]
    },
    {
        QuantityArray[{3, 5}, "Meters"],
        QuantityArray[{5, 7}, "Meters"],
        QuantityArray[{8/3, 14/3}, "Meters"^2],
        Quantity[6, "Meters"^2],
        {True, True},
        QuantityArray[{3, 6}, "Meters"]
    },
    TestID -> "indexblocks-reductions-carry-their-units"
]

(* The mean of 10 and 20 degrees Celsius is 15 degrees Celsius, whether it is
   the whole result or a row of it. *)
VerificationTest[
    With[{row = QuantityArray[{10, 20}, "DegreesCelsius"], rows = QuantityArray[{{10, 20}, {0, 4}}, "DegreesCelsius"]},
        Map[{ArrayIndexReduce[#, "[s]", row], ArrayIndexReduce[#, "b [s]", rows]} &, {"mean", "max", "min", "std", "var", Mean}]
    ],
    {
        {Quantity[15, "DegreesCelsius"], QuantityArray[{15, 2}, "DegreesCelsius"]},
        {Quantity[20, "DegreesCelsius"], QuantityArray[{20, 4}, "DegreesCelsius"]},
        {Quantity[10, "DegreesCelsius"], QuantityArray[{10, 0}, "DegreesCelsius"]},
        {Quantity[5, "DegreesCelsius"], QuantityArray[{5, 2}, "DegreesCelsius"]},
        {Quantity[25, "DegreesCelsius"^2], QuantityArray[{25, 4}, "DegreesCelsius"^2]},
        {Quantity[15, "DegreesCelsius"], QuantityArray[{15, 2}, "DegreesCelsius"]}
    },
    TestID -> "indexblocks-an-offset-unit-is-reduced-in-its-own-scale"
]

EndTestSection[]


BeginTestSection["indexblocks - elementwise applications"]

(* With no target a block is an entry, and an operand that lacks an axis is
   read again along it. *)
VerificationTest[
    {
        ArrayIndexApply[Plus, "b d, d -> b d", {$r, {10, 20, 30}}],
        ArrayIndexApply[Times, "b d, b -> b d", {$r, {10, 20}}],
        ArrayIndexApply[Subtract, "b d, d -> d b", {$r, {1, 1, 1}}],
        ArrayIndexApply[g, "a, b -> a b", {{1, 2}, {3, 4}}],
        ArrayIndexApply[Power, {{i_, j_}, {}} :> {{i, j}}, {$r, 2}]
    },
    {
        {{11, 25, 33}, {17, 22, 36}},
        {{10, 50, 30}, {140, 40, 120}},
        Transpose[$r - 1],
        {{g[1, 3], g[1, 4]}, {g[2, 3], g[2, 4]}},
        $r^2
    },
    TestID -> "indexblocks-elementwise-broadcasts-by-name"
]

(* With no output written the axes of every operand are kept, in the order they
   first occur, and one operand keeps its shape. *)
VerificationTest[
    {
        ArrayIndexApply[Plus, "b d, d", {$r, {10, 20, 30}}],
        ArrayIndexApply[Plus, "d, b d", {{10, 20, 30}, $r}],
        ArrayIndexApply[#^2 &, "(a b)", Range[4], {"a" -> 2}]
    },
    {{{11, 25, 33}, {17, 22, 36}}, {{11, 17}, {25, 22}, {33, 36}}, {1, 4, 9, 16}},
    TestID -> "indexblocks-elementwise-default-output"
]

(* Operands sharing some axes and not others, against the entries written out. *)
VerificationTest[
    ArrayIndexApply[g, "a b, b c, a -> c a b", {Array[u, {2, 3}], Array[v, {3, 2}], Array[w, 2]}],
    Table[g[u[i, j], v[j, k], w[i]], {k, 2}, {i, 2}, {j, 3}],
    TestID -> "indexblocks-elementwise-over-partial-frames"
]

(* A Listable function is applied to the aligned arrays at once, a symbol by its
   attribute and a pure function by its declaration, and gives what calling it
   entry by entry does. *)
VerificationTest[
    {
        ArrayIndexApply[Function[{x, y}, x + 2 y, Listable], "b d, d", {$r, {1, 1, 1}}],
        ArrayIndexApply[Function[{x, y}, x + 2 y], "b d, d", {$r, {1, 1, 1}}],
        Developer`PackedArrayQ[ArrayIndexApply[Plus, "b d, d", Map[Developer`ToPackedArray, {$rn, {1., 1., 1.}}]]]
    },
    {$r + 2, $r + 2, True},
    TestID -> "indexblocks-listable-functions-thread"
]

EndTestSection[]


BeginTestSection["indexblocks - blocks"]

(* A targeted axis belongs to the block, whose levels are the targeted axes in
   the order each operand writes them. *)
VerificationTest[
    {
        ArrayIndexApply[g, "b [s] -> b", $r],
        ArrayIndexApply[g, "[s] b -> b", $r],
        ArrayIndexApply[g, "b [s] [d] -> b", Array[e, {2, 1, 2}]],
        ArrayIndexApply[g, "a [m], b [m] -> b a", {{{1, 2}, {3, 4}}, {{5, 6}, {7, 8}}}]
    },
    {
        {g[{1, 5, 3}], g[{7, 2, 6}]},
        {g[{1, 7}], g[{5, 2}], g[{3, 6}]},
        {g[{{e[1, 1, 1], e[1, 1, 2]}}], g[{{e[2, 1, 1], e[2, 1, 2]}}]},
        {{g[{1, 2}, {5, 6}], g[{3, 4}, {5, 6}]}, {g[{1, 2}, {7, 8}], g[{3, 4}, {7, 8}]}}
    },
    TestID -> "indexblocks-a-function-gets-one-block-per-operand"
]

(* A block that comes back is laid out along the frame: with the shape kept, in
   an order the output changes, with an axis the function adds, whose size a
   binding gives, and with one it removes. *)
VerificationTest[
    {
        ArrayIndexApply[Reverse, "b [d]", $r],
        ArrayIndexApply[Reverse, "b [d] -> d b", $r],
        ArrayIndexApply[{Min[#], Max[#]} &, "b [d] -> b [k]", $r, {"k" -> 2}],
        ArrayIndexApply[Norm, "b [d] -> b", {{3, 4}, {6, 8}}],
        ArrayIndexApply[Transpose, "[a] [b] -> [b] [a]", $r]
    },
    {Map[Reverse, $r], Transpose[Map[Reverse, $r]], {{1, 5}, {2, 7}}, {5, 10}, Transpose[$r]},
    TestID -> "indexblocks-blocks-come-back-on-the-frame"
]

(* A target on one occurrence marks the axis, wherever else it is written. *)
VerificationTest[
    {
        ArrayIndexApply[Reverse, "b [d] -> b d", $r],
        ArrayIndexApply[Reverse, "b d -> b [d]", $r],
        ArrayIndexApply[Reverse, {{b_, #d}} :> {{b, "d"}}, $r],
        ArrayIndexApply[Reverse, {{CircleTimes["h", #c]}}, Range[6], {"h" -> 2}]
    },
    {Map[Reverse, $r], Map[Reverse, $r], Map[Reverse, $r], {3, 2, 1, 6, 5, 4}},
    TestID -> "indexblocks-a-target-marks-the-axis"
]

(* One operand with every frame axis and one with none: the second is read once
   per entry of the frame and never copied out to it. *)
VerificationTest[
    {
        ArrayIndexApply[Dot, "b [n] [m], b [m] [k] -> b [n] [k]", {$c, Transpose[$c, {1, 3, 2}]}],
        ArrayIndexApply[Dot, "b [n] [m], [m] [k] -> b [n] [k]", {$c, Transpose[First[$c]]}]
    },
    {MapThread[Dot, {$c, Transpose[$c, {1, 3, 2}]}], Map[# . Transpose[First[$c]] &, $c]},
    TestID -> "indexblocks-blocks-of-two-operands"
]

(* The named block function normalizes each block, jointly over every axis it
   targets, and does not overflow. *)
VerificationTest[
    {
        $near[ArrayIndexApply["softmax", "b [d]", $rn], Map[Exp[#] / Total[Exp[#]] &, $rn]],
        $near[ArrayIndexApply["softmax", "b [h] [w] -> b w h", N[$c] / 100], Map[Transpose[Exp[#] / Total[Exp[#], 2]] &, N[$c] / 100]],
        ArrayIndexApply["softmax", "[d]", {1000., 1000.}]
    },
    {True, True, {0.5, 0.5}},
    TestID -> "indexblocks-softmax"
]

VerificationTest[
    {
        ArrayIndexApply[Reverse, ArrayIndexPattern["b [d] -> b d"], $r],
        ArrayIndexApply[Reverse, ArrayIndexPlan["b [d] -> b d", {{2, 3}}], $r],
        ArrayIndexApply[Reverse, "b [d]", {$r}]
    },
    ConstantArray[Map[Reverse, $r], 3],
    TestID -> "indexblocks-application-by-a-prepared-object"
]

EndTestSection[]


BeginTestSection["indexblocks - applications across tiers and containers"]

(* Two elementwise applications keep every tier: Times is the contraction that
   ties the shared axes, and a function of one operand is mapped by ArrayMap. *)
VerificationTest[
    {
        ArrayIndexApply[Times, "i j, j -> i j", {$symR, {1, 2, 3}}] === ArrayIndexContract["i j, j -> i j", {$symR, {1, 2, 3}}],
        ArrayIndexApply[Exp, "i j", $symR],
        ArrayIndexApply[#^2 &, "i j", SparseArray[{{1, 1} -> 3}, {2, 2}]]
    },
    {True, Exp[ArraySymbol["R", {2, 3}]], SparseArray[{{1, 1} -> 9}, {2, 2}]},
    TestID -> "indexblocks-elementwise-applications-that-keep-the-tier"
]

VerificationTest[
    {
        ArrayReplaceAll[ArrayIndexApply[Plus, "a, a", {Function[t, {Cos[t], 1}], {1, 2}}], t -> 0],
        ArrayIndexApply[Total, "b [s] -> b", $grid],
        ArrayIndexApply[Plus, "a b, b", {NumericArray[$r, "Integer32"], {1, 1, 1}}]
    },
    {{2, 3}, {-5, 7}, $r + 1},
    TestID -> "indexblocks-applications-over-other-containers"
]

(* A function is given the quantities, and quantities of one unit come back as
   the QuantityArray they were given as. *)
VerificationTest[
    {
        ArrayIndexApply[Reverse, "a [b]", $meters],
        ArrayIndexApply[Plus, "b d, d", {$meters, QuantityArray[{1, 1, 1}, "Meters"]}]
    },
    {QuantityArray[Map[Reverse, $r], "Meters"], QuantityArray[$r + 1, "Meters"]},
    TestID -> "indexblocks-applications-carry-quantities"
]

EndTestSection[]


BeginTestSection["indexblocks - the einx verbs as calls"]

(* A verb is a parameter and not a name, so the einx surface is these two
   symbols with an ordinary function, and each line is one of its verbs. *)
VerificationTest[
    {
        "flip" -> ArrayIndexApply[Reverse, "b [d]", $r],
        "roll" -> ArrayIndexApply[RotateRight[#, 1] &, "b [d]", $r],
        "sub" -> ArrayIndexApply[Subtract, "b d, d", {$r, {1, 1, 1}}],
        "div" -> ArrayIndexApply[Divide, "b d, b", {$r, {1, 2}}],
        "equal" -> ArrayIndexApply[Equal, "b d, d", {$r, {1, 2, 6}}],
        "less" -> ArrayIndexApply[Less, "b d, d", {$r, {2, 2, 6}}],
        "where" -> ArrayIndexApply[If, "b d, b d, d -> b d", {{{True, False, True}, {False, True, False}}, $r, {10, 20, 30}}]
    },
    {
        "flip" -> {{3, 5, 1}, {6, 2, 7}},
        "roll" -> {{3, 1, 5}, {6, 7, 2}},
        "sub" -> {{0, 4, 2}, {6, 1, 5}},
        "div" -> {{1, 5, 3}, {7/2, 1, 3}},
        "equal" -> {{True, False, False}, {False, True, True}},
        "less" -> {{True, False, True}, {False, False, False}},
        "where" -> {{1, 20, 3}, {10, 2, 30}}
    },
    TestID -> "indexblocks-einx-verbs"
]

VerificationTest[
    With[{
            layerNorm = Function[x, With[{m = Mean[Flatten[x]]}, (x - m) / Sqrt[Mean[Flatten[(x - m)^2]]]]],
            rmsNorm = Function[x, x / Sqrt[Mean[Flatten[x^2]]]]
        },
        {
            ArrayIndexApply[layerNorm, "b [d]", {{1, 3}, {2, 6}}],
            ArrayIndexApply[rmsNorm, "b [d]", {{1, 7}, {4, 4}}]
        }
    ],
    {{{-1, 1}, {-1, 1}}, {{1/5, 7/5}, {1, 1}}},
    TestID -> "indexblocks-einx-normalizations"
]

EndTestSection[]


BeginTestSection["indexblocks - refusals"]

VerificationTest[
    Head[ArrayIndexReduce["median", "b [s]", $r]],
    ArrayIndexReduce,
    {ArrayIndexReduce::reducer},
    TestID -> "indexblocks-an-unknown-reduction"
]

(* A descriptor with neither an output nor a target names nothing to reduce. *)
VerificationTest[
    Head[ArrayIndexReduce["sum", "b s", $r]],
    ArrayIndexReduce,
    {ArrayIndexReduce::axes},
    TestID -> "indexblocks-nothing-named-to-reduce"
]

VerificationTest[
    Head[ArrayIndexReduce[Sort, "b [s]", $r]],
    ArrayIndexReduce,
    {HoldForm[Message[MessageName[ArrayIndexReduce, "shape"], Sort, {3}]]},
    TestID -> "indexblocks-a-reduction-gives-one-value"
]

VerificationTest[
    {Head[ArrayIndexReduce["max", "a [b]", $symR]], Head[ArrayIndexApply[Plus, "a b, b", {$symR, {1, 2, 3}}]]},
    {ArrayIndexReduce, ArrayIndexApply},
    {ArrayIndexReduce::tier, ArrayIndexApply::tier},
    TestID -> "indexblocks-a-symbolic-operand-has-no-elements"
]

VerificationTest[
    {
        Head[ArrayIndexReduce["sum", "a [b], [b] c -> a c", {$r, Transpose[$r]}]],
        Head[ArrayIndexReduce["sum", "b [s] -> b s", $r]]
    },
    {ArrayIndexReduce, ArrayIndexReduce},
    {ArrayIndexReduce::arity, ArrayIndexPlan::target},
    TestID -> "indexblocks-a-reduction-takes-one-operand-and-keeps-no-target"
]

(* An axis the output drops belongs to a block or to nothing: an application
   sums no axis on its own. *)
VerificationTest[
    Head[ArrayIndexApply[Total, "b s -> b", $r]],
    ArrayIndexApply,
    {HoldForm[Message[MessageName[ArrayIndexApply, "effect"], "s"]]},
    TestID -> "indexblocks-an-untargeted-axis-is-not-dropped"
]

VerificationTest[
    {Head[ArrayIndexApply[Total, "b [s]", $r]], Head[ArrayIndexApply[Rest, "b [s]", $r]]},
    {ArrayIndexApply, ArrayIndexApply},
    {
        HoldForm[Message[MessageName[ArrayIndexApply, "shape"], Total, {}, {3}]],
        HoldForm[Message[MessageName[ArrayIndexApply, "shape"], Rest, {2}, {3}]]
    },
    TestID -> "indexblocks-a-block-of-another-shape"
]

VerificationTest[
    {
        Head[ArrayIndexApply["relu", "b s", $r]],
        Head[ArrayIndexApply["softmax", "b s", $r]],
        Head[ArrayIndexApply["softmax", "b [s] -> b", $r]]
    },
    {ArrayIndexApply, ArrayIndexApply, ArrayIndexApply},
    {ArrayIndexApply::function, ArrayIndexApply::named, ArrayIndexApply::named},
    TestID -> "indexblocks-named-block-functions"
]

(* An axis the function adds has no operand to take its size from. *)
VerificationTest[
    Head[ArrayIndexApply[{Min[#], Max[#]} &, "b [d] -> b [k]", $r]],
    ArrayIndexApply,
    {ArrayIndexPlan::unresolved},
    TestID -> "indexblocks-an-added-axis-needs-a-size"
]

(* A block is an application's alone: to a contraction and a rearrangement a
   target on an axis the output keeps, or on the output itself, marks nothing. *)
VerificationTest[
    {
        Head[ArrayIndexContract["b [s] -> b s", {$r}]],
        Head[ArrayIndexTransform["i j -> i [j]", $r]]
    },
    {ArrayIndexContract, ArrayIndexTransform},
    {ArrayIndexPlan::target, ArrayIndexPlan::targetplace},
    TestID -> "indexblocks-a-block-is-an-applications-alone"
]

VerificationTest[
    {
        Head[ArrayIndexReduce["sum", "b [s]", $r, "Combiner" -> {Times, Plus}]],
        Head[ArrayIndexApply[Plus, "b s", $r, "Inactive" -> True]]
    },
    {ArrayIndexReduce, ArrayIndexApply},
    {ArrayIndexReduce::optionname, ArrayIndexApply::optionname},
    TestID -> "indexblocks-options-are-declared"
]

EndTestSection[]


BeginTestSection["indexblocks - random descriptors"]

(* Descriptors written at random - repeated axes, composites, unit axes, targets
   and axes only the output names - against the definition.  The entries of an
   operand say where they sit, and every entry of the expected array is the
   function of the entries its position names, read with Part. *)

$axes = {"a", "b", "c", "d"}

(* One shape as text, some neighbours grouped into a composite and a unit axis
   put in now and then, with the dimensions the text stands for. *)
randomShape[axes_, targets_, sizes_] := Module[{groups = {}, rest = axes, count},
    While[rest =!= {},
        count = If[Length[rest] > 1 && RandomReal[] < 0.25 && SameQ @@ Map[MemberQ[targets, #] &, Take[rest, 2]], 2, 1];
        AppendTo[groups, Take[rest, count]];
        rest = Drop[rest, count]
    ];
    If[RandomReal[] < 0.25, groups = Insert[groups, {"1"}, RandomInteger[{1, Length[groups] + 1}]]];
    {
        StringRiffle[
            Map[
                Function[group, With[{term = If[Length[group] === 1, First[group], "(" <> StringRiffle[group] <> ")"]},
                    If[MemberQ[targets, First[group]], "[" <> term <> "]", term]
                ]],
                groups
            ]
        ],
        Map[Function[group, Times @@ Lookup[sizes, group, 1]], groups]
    }
]

randomSubset[list_, probability_] := RandomSample[Select[list, RandomReal[] < probability &]]

(* A body evaluated over every value of some axes, and one entry of an operand. *)
overAxes[{}, _, body_] := body[<||>]
overAxes[axes_, sizes_, body_] := Array[body[AssociationThread[axes, {##}]] &, Lookup[sizes, axes]]

entryAt[array_, {}, _] := array
entryAt[array_, axes_, at_] := array[[Sequence @@ Lookup[at, axes]]]

inShape[value_, {}] := value
inShape[value_List, dims_] := ArrayReshape[value, dims]
inShape[value_, dims_] := Nest[List, value, Length[dims]]

randomReduction[] := Module[{sizes, axes, kept, output, reduced, array, input, target},
    sizes = AssociationMap[RandomInteger[{1, 3}] &, Append[$axes, "e"]];
    axes = RandomChoice[$axes, RandomInteger[{1, 4}]];
    kept = randomSubset[Union[axes], 0.55];
    output = RandomSample[Join[kept, randomSubset[{"e"}, 0.2]]];
    reduced = Select[DeleteDuplicates[axes], ! MemberQ[kept, #] &];
    array = Array[x, Lookup[sizes, axes]];
    input = randomShape[axes, RandomChoice[{{}, reduced}], sizes];
    target = randomShape[output, {}, sizes];
    {First[input] <> " -> " <> First[target]} -> SameQ[
        ArrayIndexReduce[f, First[input] <> " -> " <> First[target], inShape[array, Last[input]], Normal[KeyTake[sizes, Join[axes, output]]]],
        inShape[
            overAxes[output, sizes, Function[at, f[Flatten[{overAxes[reduced, sizes, Function[in, entryAt[array, axes, Join[at, in]]]]}]]]],
            Last[target]
        ]
    ]
]

(* The function names the place of each entry of the block it gives back, so a
   block laid out in any other order is a different array. *)
randomApplication[] := Module[{sizes, axes, targets, grown, blocks, output, arrays, shapes, target, dims, function, block, place},
    sizes = AssociationMap[RandomInteger[{1, 3}] &, Append[$axes, "e"]];
    axes = Table[RandomChoice[$axes, RandomInteger[{0, 3}]], RandomInteger[{1, 3}]] /. {{} ..} -> {{"a"}};
    targets = randomSubset[Union @@ axes, 0.4];
    grown = randomSubset[{"e"}, 0.25];
    blocks = Join[randomSubset[targets, 0.6], randomSubset[grown, 0.5]];
    output = RandomSample[Union[Complement[Union @@ axes, targets], blocks, grown]];
    arrays = MapIndexed[Function[{own, k}, If[own === {}, x[First[k]], Array[x[First[k], ##] &, Lookup[sizes, own]]]], axes];
    shapes = Map[randomShape[#, targets, sizes] &, axes];
    target = randomShape[output, blocks, sizes];
    blocks = Select[output, MemberQ[blocks, #] &];
    dims = Lookup[sizes, blocks];
    function = If[blocks === {}, f[1, {##}] &, ArrayReshape[Table[f[i, {##}], {i, Times @@ dims}], dims] &];
    block = Function[{k, at}, overAxes[Select[DeleteDuplicates[axes[[k]]], MemberQ[targets, #] &], sizes, Function[in, entryAt[arrays[[k]], axes[[k]], Join[at, in]]]]];
    place = Function[at, Fold[#1 Last[#2] + First[#2] - 1 &, 0, Transpose[{Lookup[at, blocks], dims}]] + 1];
    With[{descriptor = StringRiffle[Map[First, shapes], ", "] <> " -> " <> First[target]},
        {descriptor} -> SameQ[
            ArrayIndexApply[function, descriptor, MapThread[inShape, {arrays, Map[Last, shapes]}], Normal[KeyTake[sizes, Join[Union @@ axes, output]]]],
            inShape[overAxes[output, sizes, Function[at, f[place[at], Table[block[k, at], {k, Length[axes]}]]]], Last[target]]
        ]
    ]
]

VerificationTest[
    BlockRandom[Select[Table[randomReduction[], 150], MatchQ[_ -> Except[True]]], RandomSeeding -> 1],
    {},
    TestID -> "indexblocks-random-reductions-match-the-definition"
]

VerificationTest[
    BlockRandom[Select[Table[randomApplication[], 150], MatchQ[_ -> Except[True]]], RandomSeeding -> 1],
    {},
    TestID -> "indexblocks-random-applications-match-the-definition"
]

EndTestSection[]
