Package["Wolfram`Arrays`"]

PackageScope[$indexReducers]
PackageScope[$indexBlockFunctions]
PackageScope[indexReducerName]
PackageScope[indexReducerDegree]
PackageScope[indexFunctionNumbers]
PackageScope[indexReduceBlocks]
PackageScope[indexApplyBlocks]


(* === functions over the blocks of explicit arrays ===

   A reduction and an application both feed a function one block at a time, and
   the plan has already brought every operand to a layout where the blocks are
   consecutive: the frame axes lead and the block axes follow.  What is left is
   arithmetic over explicit elements, and it is here rather than in the plan's
   steps because it is the one part of the index layer that no structural
   primitive expresses: a function of a block has no meaning over a container
   that has no elements.  The operands reach this file explicit, a lazy one
   materialized and a symbolic one refused where the operation was entered. *)


(* === the reducer catalog ===

   A reducer is a function of the list of a block's entries, and any function
   can be one.  The names are for the reductions whose straightforward form is
   not the one to run: logsumexp overflows unless the largest entry is taken out
   of the exponential first, a variance loses its digits unless the mean is
   subtracted before squaring, and a product, a count and an extremum over many
   short blocks are each one array operation instead of a call per block.

   "sum" and "mean" are not computed here at all: they are contractions, which
   every tier carries, and ArrayIndexReduce lowers them as such.

   A named reducer also says what it does to a unit: its value scales as a power
   of the entries' unit, so a QuantityArray is reduced on its magnitudes and the
   unit goes back raised to that power.  "logsumexp" exponentiates its entries
   and has no power to give, so it reads the quantities themselves, as a
   function the catalog does not know has to. *)

$indexReducers = {"all", "any", "count_nonzero", "logsumexp", "max", "mean", "min", "prod", "std", "sum", "var"}

$indexBlockFunctions = {"softmax"}

indexReducerDegree["sum" | "mean" | "max" | "min" | "std", _] := 1

indexReducerDegree["var", _] := 2

indexReducerDegree["prod", count_] := count

indexReducerDegree["any" | "all" | "count_nonzero", _] := 0

indexReducerDegree[_, _] := None

(* What algebraicNumbers says of a function over blocks.  A named reduction that
   scales with its entries is arithmetic of them, and is made of expressions as it
   is of numbers.  Any other name reads the values, whether one of them is zero or
   infinite. *)
indexFunctionNumbers[name_String] := If[TrueQ[indexReducerDegree[name, 1] > 0], {}, Missing["NotAlgebraic"]]

indexFunctionNumbers[f_] := algebraicNumbers[Unevaluated[f]]

(* The four functions that ARE a named reduction.  Over an unpacked list of
   entries a function is called as it was given, since its entries may be of a
   kind only it understands - Mean of dates is a date - and over everything
   else, where the entries are numbers or there are none to look at, the name
   and the function agree and the name knows more routes. *)
indexReducerName[f : Total | Mean | Max | Min, operand_] /; ! ListQ[operand] || Developer`PackedArrayQ[operand] :=
    Replace[f, {Total -> "sum", Mean -> "mean", Max -> "max", Min -> "min"}]

indexReducerName[f_, _] := f


(* Every catalog reduction works on a MATRIX of entries, one row per block, and
   gives one value per row. *)

indexRowReduce["sum", rows_] := Total[rows, {2}]

indexRowReduce["max", rows_] := Map[Max, rows]

indexRowReduce["min", rows_] := Map[Min, rows]

(* A product by halves: the right half of every row is multiplied into the left
   until one column stands, so a row of n entries costs n multiplications in
   log n whole-array steps, exact entries stay exact and their partial products
   stay balanced. *)
indexRowReduce["prod", rows_] := Module[{left = rows, n, half},
    While[ (n = Last[Dimensions[left]]) > 1,
        half = Quotient[n, 2];
        left = With[{product = left[[All, ;; half]] * left[[All, half + 1 ;; 2 half]]},
            If[OddQ[n], Join[product, left[[All, {n}]], 2], product]
        ]
    ];
    left[[All, 1]]
]

(* The population variance, the mean of the squared distances from the mean: the
   divisor is the number of entries, so one entry has variance 0.  A distance is
   an absolute value, so complex entries have a real variance. *)
indexRowReduce["var", rows_] := With[{n = Last[Dimensions[rows]]},
    Total[indexAbsSquare[rows - Total[rows, {2}] / n], {2}] / n
]

indexRowReduce["std", rows_] := Sqrt[indexRowReduce["var", rows]]

(* An entry counts as true when it is True or a number other than zero, and an
   entry that is neither stays undecided in the answer. *)
indexRowReduce["count_nonzero", rows_] := If[ indexNumericRowsQ[rows],
    Total[Unitize[rows], {2}],
    Total[Replace[rows, {True -> 1, False -> 0, x_ :> Unitize[x]}, {2}], {2}]
]

indexRowReduce["any", rows_] := If[ indexNumericRowsQ[rows],
    Positive[Normal[Total[Unitize[rows], {2}]]],
    Map[Apply[Or], Map[indexTruth, rows, {2}]]
]

indexRowReduce["all", rows_] := If[ indexNumericRowsQ[rows],
    NonNegative[Normal[Total[Unitize[rows], {2}]] - Last[Dimensions[rows]]],
    Map[Apply[And], Map[indexTruth, rows, {2}]]
]

(* Log of the sum of the exponentials, the largest entry of each row taken out
   first, so the largest exponential is 1 and none overflows.  A row whose
   largest entry is infinite is that infinity, which subtracting it from itself
   would lose. *)
indexRowReduce["logsumexp", rows_] := With[{top = Map[Max, rows]},
    If[ FreeQ[top, _DirectedInfinity],
        top + Log[Total[Exp[rows - top], {2}]],
        MapThread[
            If[MatchQ[#1, _DirectedInfinity], #1, #1 + Log[Total[Exp[#2 - #1]]]] &,
            {top, rows}
        ]
    ]
]

(* The same shift, then each row divided by its sum: the shift cancels, and the
   row sums to one. *)
indexRowMap["softmax", rows_] := With[{weights = Exp[rows - Map[Max, rows]]},
    weights / Total[weights, {2}]
]


indexNumericRowsQ[rows_SparseArray] := NumericQ[rows["ImplicitValue"]] && VectorQ[rows["ExplicitValues"], NumericQ]

indexNumericRowsQ[rows_] := Developer`PackedArrayQ[rows]

indexTruth[value : True | False] := value

indexTruth[value_] := value != 0

indexAbsSquare[x_] := Which[
    Developer`PackedArrayQ[x] && ! Developer`PackedArrayQ[x, Complex], x^2,
    ArrayQ[x, _, NumericQ], Re[x]^2 + Im[x]^2,
    True, x Conjugate[x]
]


(* === one value per block === *)

(* A SparseArray keeps its rows sparse for the reductions that read a background
   as cheaply as an entry.  The rest are given each row dense, one row at a
   time, so what is held dense is one block and never the array. *)
$indexSparseReducers = {"count_nonzero", "any", "all", "max", "min"};

indexReduceRows[name_String, rows_SparseArray] := If[ MemberQ[$indexSparseReducers, name] && indexNumericRowsQ[rows],
    indexRowReduce[name, rows],
    Map[Function[row, First[indexRowReduce[name, {Normal[row]}]]], rows]
]

indexReduceRows[name_String, rows_] := indexRowReduce[name, rows]

indexReduceRows[f_, rows_SparseArray] := Map[Function[row, f[Normal[row]]], rows]

indexReduceRows[f_, rows_] := Map[f, rows]


(* A list may have array atoms for its rows, whose entries are inside them. *)
indexDense[x_List] := If[Developer`PackedArrayQ[x] || indexListRowsQ[x, Dimensions[x]], x, Normal[x]]

indexDense[x_SparseArray] := x

indexDense[x_ ? outsideContainerQ] := indexDense[indexContainerData[x]]

indexDense[x_] := If[ArrayContainerQ[x], ArrayMaterialize[x], x]

indexListRowsQ[x_, dims_] := Length[dims] < 2 || Count[x, _List, {Length[dims] - 1}] === Times @@ Most[dims]

(* One value per block is a list of them holding no array: a function that gives
   back a list for a block has not reduced it, and the output names no axis to
   put the list on. *)
indexScalarsQ[values_] := VectorQ[values] && ! ArrayContainerQ[First[values]]


(* The kept axes of the operand lead, so a row per block is a reshape.  With no
   axis kept there is one block, and its value is the result. *)
indexReduceBlocks[reducer_, operand_, kept_Integer] := Module[{x = indexDense[operand], dims, frame, rows, values},
    dims = indexOperandDimensions[x];
    frame = Take[dims, kept];
    rows = If[dims === {}, {{x}}, ReshapeArray[x, {Times @@ frame, Times @@ Drop[dims, kept]}]];
    values = indexReduceRows[reducer, rows];
    If[ ! indexScalarsQ[values],
        indexFail[ArrayIndexReduce, "shape", {reducer, indexOperandDimensions[First[values]]}, <|"Reducer" -> reducer|>]
    ];
    values = Developer`ToPackedArray[Normal[values]];
    If[kept === 0, First[values], ArrayReshape[values, frame]]
]


(* === a function over blocks of several operands ===

   The blocks sit in a frame of batch axes, and the function is called once per
   frame entry with one block from each operand.  An operand holds a block for
   each entry of ITS OWN frame axes, so what it needs is not a copy per entry of
   the whole frame but the row its block is in: that map is a vector of
   integers, however large the blocks are, and an operand with every frame axis
   needs no map at all. *)

indexFrameRows[batch_List, own_List] := With[{all = Range[Length[batch]]},
    Which[
        own === all, All,
        own === {}, 1,
        True, With[{missing = Complement[all, own]},
            Flatten[permutedLevels[
                ConstantArray[ArrayReshape[Range[Times @@ batch[[own]]], batch[[own]]], batch[[missing]]],
                Join[missing, own]
            ]]
        ]
    ]
]

indexBlockRows[x_, frame_List, block_List] := If[ frame === {} && block === {},
    {x},
    ReshapeArray[x, Prepend[block, Times @@ frame]]
]

(* The function is applied to the aligned arrays at once when it threads over
   lists by its own declaration, which is what elementwise means to it.  An
   entry-by-entry call gives the same values and costs a thousandfold on a
   million entries. *)
indexListableQ[f_Symbol] := MemberQ[Attributes[f], Listable]

indexListableQ[f_Function] := Length[f] === 3 && MemberQ[Flatten[{Last[f]}], Listable]

indexListableQ[_] := False


indexEntries[rows_, All] := rows

indexEntries[rows_, 1] := First[rows]

indexEntries[rows_, picks_] := rows[[picks]]

(* With no block axis anywhere a block is an entry.  Every frame axis is some
   operand's, so an operand read at one entry throughout threads as a scalar
   beside a list. *)
indexApplyEntries[f_, rows_List, picks_List, n_Integer] := With[{entries = MapThread[indexEntries, {rows, picks}]},
    If[ indexListableQ[f],
        f @@ entries,
        MapThread[f, MapThread[If[#2 === 1, ConstantArray[#1, n], Normal[#1]] &, {entries, picks}]]
    ]
]

indexBlockAt[rows_, pick_, i_Integer] := Normal[rows[[Which[pick === All, i, pick === 1, 1, True, pick[[i]]]]]]

indexApplyEach[f_, {rows_}, {All}, _] := If[MatchQ[rows, _SparseArray], Map[Function[block, f[Normal[block]]], rows], Map[f, rows]]

indexApplyEach[f_, rows_List, picks_List, n_Integer] := If[ AllTrue[picks, SameQ[#, All] &] && AllTrue[rows, ListQ],
    MapThread[f, rows],
    Table[f @@ MapThread[indexBlockAt[#1, #2, i] &, {rows, picks}], {i, n}]
]


(* What the function gave for each entry is stacked and read as one array, so
   the blocks have to be of one shape and of the shape the output names: a block
   of any other shape is refused by the dimensions it has. *)
indexStackedBlocks[f_, values_, n_Integer, block_List] := Module[{stacked = values, wrong},
    If[ block === {},
        If[indexScalarsQ[stacked], Return[stacked, Module]];
        wrong = SelectFirst[Normal[stacked], ArrayContainerQ],
        If[ ! Developer`PackedArrayQ[stacked],
            stacked = Map[Function[value, If[ArrayContainerQ[value], Normal[indexDense[value]], value]], Normal[stacked]]
        ];
        If[Dimensions[stacked] === Prepend[block, n], Return[stacked, Module]];
        wrong = SelectFirst[stacked, Function[value, indexOperandDimensions[value] =!= block], First[stacked]]
    ];
    indexFail[ArrayIndexApply, "shape", {f, indexOperandDimensions[wrong], block}, <|"Function" -> f|>]
]


indexApplyBlocks[f_, batch_List, layouts_List, block_List, operands__] := Module[{rows, picks, n = Times @@ batch, values},
    rows = MapThread[
        Function[{operand, layout}, indexBlockRows[indexDense[operand], batch[[layout["Frame"]]], layout["Block"]]],
        {{operands}, layouts}
    ];
    picks = Map[Function[layout, indexFrameRows[batch, layout["Frame"]]], layouts];
    values = Which[
        StringQ[f], indexNamedBlocks[f, rows, block],
        AllTrue[layouts, #["Block"] === {} &], indexApplyEntries[f, rows, picks, n],
        True, indexApplyEach[f, rows, picks, n]
    ];
    values = Developer`ToPackedArray[indexStackedBlocks[f, values, n, block]];
    If[batch === {}, First[values], ArrayReshape[values, Join[batch, block]]]
]

(* A named block function reads the one operand's blocks as rows and gives a row
   back for each, which is the block it was given. *)
indexNamedBlocks[name_String, {blocks_}, block_List] := With[{n = First[Dimensions[blocks]], size = Times @@ block},
    ArrayReshape[
        If[ MatchQ[blocks, _SparseArray],
            Map[Function[row, First[indexRowMap[name, {Normal[row]}]]], ArrayReshape[blocks, {n, size}]],
            indexRowMap[name, ArrayReshape[blocks, {n, size}]]
        ],
        Prepend[block, n]
    ]
]
