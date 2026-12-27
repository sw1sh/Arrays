Package["Wolfram`Arrays`"]

PackageScope[indexPlanExpression]
PackageScope[indexExecutePlan]
PackageScope[indexExecuteReduction]
PackageScope[indexExecuteApplication]
PackageScope[indexReadElements]
PackageScope[indexNativeOperands]
PackageScope[indexContainerData]


(* === the lowered expression ===

   An execution plan is a single-assignment register file whose registers are
   each read at most once, so the plan is a tree and renders to ONE nested
   expression: every step's expression is substituted straight into the step
   that reads it, and operand k is left standing as Slot[k].  The finished body
   is wrapped in a Function of those slots, which is the head that says what the
   body already is, and which makes the rendered plan directly applicable: the
   application plan["Expression"][a1, a2, ...] is the very one indexExecutePlan
   makes, so the trace a caller inspects is what runs.

   The expression is assembled HELD, part by part, and that is not a formatting
   nicety.  ArrayContract and ArrayTranspose each have a generic clause that
   matches any first argument, so an unheld ArrayTranspose[Slot[1], perm] would
   evaluate to a Transpose of a Slot at the moment it was built, and the plan
   would render - and execute - something other than the step it stands for.
   Function is HoldAll, so the wrapper put on at the end protects what it wraps
   exactly as the Holds below it did.  Building from held parts is also what lets
   a plan render with no operands at all, which is what makes "Expression" a
   property of ArrayIndexPlan rather than of a call.

   A pattern name is substituted into a held right-hand side, which is what lets
   these helpers place an already computed value inside a Hold without
   evaluating what is held beside it. *)

indexHeldValue[x_] := Hold[x]

indexHoldApply[h_, parts : {__Hold}] := Replace[Join @@ parts, Hold[args___] :> Hold[h[args]]]

indexSlotExpression[k_Integer] := Hold[Slot[k]]

indexOnesExpression[n_Integer] := Hold[ConstantArray[1, n]]


(* === one step, one primitive ===

   Every step lowers to a primitive this paclet already has and already
   dispatches on the tier of its operands; there is no array algorithm here, and
   no tier is decided here either.  ReshapeArray, ArrayTranspose and
   ArrayContract each keep a symbolic operand inert and a lazy one lazy where its
   head can rebuild, so a plan whose steps are only those runs on every tier the
   same way, and its result is whatever tier its operands join to.

   A contraction is ArrayContract over an inactive TensorProduct, which is that
   symbol's spelling for an operand SET, and the step therefore names the
   operation rather than the way it is executed.  What ArrayContract does with
   the node is what the index layer needs of it: the operands are contracted
   against each other and the outer product is never built, so a SparseArray set
   gives a SparseArray, packed operands stay packed, exact operands stay exact,
   a structured atom keeps its structure and a QuantityArray carries the product
   of the units.  A List is one array to that symbol as it is to every other one
   here, so an operand set of plain nested Lists is contracted as the set it is.

   A group of one slot sums that slot, a group of two is an ordinary
   contraction, and a group of three or more is the generalized trace a
   hyperedge lowers to.  ArrayContract takes all three, so a hyperedge needs no
   pairwise decomposition and the plan carries groups rather than pairs.  An
   empty group list needs no spelling of its own: the operands share no
   contracted axis, and a contraction with nothing to sum is their outer
   product, which is the array the step stands for.

   A batch index is a delta among the operands, before them in the node, and it
   is written INACTIVE: the evaluator unpacks every packed array beside an
   active SymbolicDeltaProductArray, at about the cost of reading the array, and
   ArrayContract takes the inactive delta as the one it activates to. *)

indexDeltaExpression[dims_List, inactive_] := With[{d = dims, groups = {Range[Length[dims]]}},
    If[inactive, Hold[SymbolicDeltaProductArray[d, groups]], Hold[Inactive[SymbolicDeltaProductArray][d, groups]]]
]

(* A scalar lowered onto output unit axes has no array to reshape, and is
   repeated once along each of them instead.  An empty frame beside a shape that
   is not empty says so: a frame has one entry for every dimension the register
   being read has. *)
indexStepExpression[KeyValuePattern[{"Step" -> "Reshape", "Frame" -> {}, "Dimensions" -> dims : {__}}], {in_Hold}, inactive_] :=
    indexSpreadExpression[in, dims, inactive]

indexStepExpression[step : KeyValuePattern["Step" -> "Reshape"], {in_Hold}, inactive_] :=
    indexHoldApply[If[inactive, Inactive[ArrayReshape], ReshapeArray], {in, indexHeldValue[step["Dimensions"]]}]

(* A pad brings an operand shorter than its axes, which "DimensionMismatch" ->
   "Pad" admits, up to them by IndexedMultiply's rule: an extent of 1 is
   repeated, which is PadArray with "Fixed", and any other extent is padded at
   the end with 1s.  It is data made ready rather than a contraction, so it is
   PadArray in either rendering: an explicit operand is padded where the step
   stands, and a symbolic one takes the unevaluated PadArray that ArrayDimensions
   reads. *)
indexStepExpression[step : KeyValuePattern["Step" -> "Pad"], {in_Hold}, _] :=
    Module[{held = in, repeat, ones},
        repeat = MapThread[If[#2, #1, {0, 0}] &, {step["Padding"], step["Repeat"]}];
        ones = MapThread[If[#2, {0, 0}, #1] &, {step["Padding"], step["Repeat"]}];
        If[ AnyTrue[repeat, # =!= {0, 0} &],
            held = indexHoldApply[PadArray, {held, indexHeldValue[repeat], indexHeldValue["Fixed"]}]
        ];
        If[ AnyTrue[ones, # =!= {0, 0} &],
            held = indexHoldApply[PadArray, {held, indexHeldValue[ones], indexHeldValue[1]}]
        ];
        held
    ]

indexStepExpression[step : KeyValuePattern["Step" -> "Transpose"], {in_Hold}, inactive_] :=
    indexHoldApply[If[inactive, Inactive[Transpose], ArrayTranspose], {in, indexHeldValue[step["Permutation"]]}]

(* Broadcasting repeats an axis the output carries and no operand supplies, and
   it is genuine work rather than bookkeeping that could be elided: Wolfram
   arithmetic does not broadcast a length-1 dimension.  It is the tensor product
   of the register with vectors of ones, which is ArrayContract of their node
   with no group to sum - the same primitive as every contraction, so a symbolic
   register gives the inert product and a lazy one is rebuilt through its head.
   The ones vectors are left unevaluated inside the held expression, so the
   rendered plan names the extent it broadcasts to.

   The ones are integers, and the kernel's product of a packed Real or Complex
   operand with an integer vector comes back unpacked, so the product is passed
   through the plain form of Developer`ToPackedArray - the one form that never
   coerces a value, and that returns a SparseArray, an exact result, an inert
   node and a lazy container exactly as the product made it.

   A rank-0 register is spread the same way, a factor of the product with no
   slot of its own: ConstantArray would make a list of an inert scalar, which is
   an explicit array of expressions and no longer the tree ArrayMaterialize
   computes. *)
indexSpreadExpression[in_Hold, sizes_List, inactive_] :=
    With[{node = indexHoldApply[Inactive[TensorProduct], Join[{in}, Map[indexOnesExpression, sizes]]]},
        If[ inactive,
            node,
            indexHoldApply[Developer`ToPackedArray, {indexHoldApply[ArrayContract, {node, indexHeldValue[{}]}]}]
        ]
    ]

indexStepExpression[step : KeyValuePattern["Step" -> "Broadcast"], {in_Hold}, inactive_] :=
    indexSpreadExpression[in, step["Sizes"], inactive]

(* A multiply takes the operands of a descriptor that are all scalars, which
   have nothing to contract and no frame to align.  Inactive it is the tensor
   product of them, the product the shape functions and ArrayMaterialize read. *)
indexStepExpression[KeyValuePattern["Step" -> "Multiply"], ins : {__Hold}, inactive_] :=
    indexHoldApply[If[inactive, Inactive[TensorProduct], Times], ins]

(* A "Scale" is a rank-0 operand the plan itself supplies, and takes the place
   one has: a factor of the node after the operands. *)
indexStepExpression[step : KeyValuePattern["Step" -> "Contract"], ins : {__Hold}, inactive_] :=
    indexHoldApply[
        If[inactive, Inactive[ArrayContract], ArrayContract],
        {
            indexHoldApply[
                Inactive[TensorProduct],
                Join[
                    Map[indexDeltaExpression[#, inactive] &, Lookup[step, "Deltas", {}]],
                    ins,
                    Map[indexHeldValue, Lookup[{step}, "Scale", Nothing]]
                ]
            ],
            indexHeldValue[step["Groups"]]
        }
    ]

(* A reduction and an application call a function on the blocks of explicit
   arrays, which is arithmetic over elements and not a structural primitive, so
   each is one call of the kernel that does it (IndexBlocks.wl). *)
indexStepExpression[step : KeyValuePattern["Step" -> "Reduce"], {in_Hold}, _] :=
    indexHoldApply[indexReduceBlocks, {indexHeldValue[step["Reducer"]], in, indexHeldValue[step["Kept"]]}]

indexStepExpression[step : KeyValuePattern["Step" -> "Apply"], ins : {__Hold}, _] :=
    indexHoldApply[
        indexApplyBlocks,
        Join[Map[indexHeldValue, Lookup[step, {"Function", "Batch", "Layouts", "Block"}]], ins]
    ]

(* Inactive, a contraction is written as plainly as the tree allows, for a
   reader rather than for an evaluator: with no group it is the product itself,
   an outer product or a tensor power, and a lone operand under a contraction
   needs no product around it.  A scalar operand is a factor of the product,
   written first so the product reads as a scaling, which moves no slot, since a
   scalar has none. *)
indexStepExpression[step : KeyValuePattern["Step" -> "Contract"], ins : {__Hold}, True, ranks_List] :=
    Module[{deltas = Map[indexDeltaExpression[#, True] &, Lookup[step, "Deltas", {}]], factors},
        factors = Join[Pick[ins, ranks, 0], deltas, Pick[ins, Positive /@ ranks]];
        Which[
            step["Groups"] === {} && Length[factors] === 1, First[factors],
            step["Groups"] === {}, indexHoldApply[Inactive[TensorProduct], factors],
            Length[factors] === 1, indexHoldApply[Inactive[ArrayContract], {First[factors], indexHeldValue[step["Groups"]]}],
            True, indexHoldApply[Inactive[ArrayContract], {indexHoldApply[Inactive[TensorProduct], factors], indexHeldValue[step["Groups"]]}]
        ]
    ]

(* The plan of a container of another package differs in one point.  A package
   whose tensors have no rank 0 holds a scalar as one element of rank 1, so a
   register the plan counts no level for may come with one, and every slot after
   it would be off by one.  A step that reads a register of rank 0 is therefore
   the contraction of its factors with their planned ranks beside them, and the
   levels a scalar brought are summed with the rest: ArrayContract in every case,
   a product of scalars and a broadcast being contractions with no group. *)
indexStepExpression[step_, ins : {__Hold}, "Outside", ranks_List] /; MemberQ[ranks, 0] := With[
    {factors = indexStepFactors[step, ins, ranks]},
    indexHoldApply[indexScalarContract, Join[Map[indexHeldValue, {factors[[All, 2]], Lookup[step, "Groups", {}]}], factors[[All, 1]]]]
]

indexStepExpression[step_, ins_, inactive_, _List] := indexStepExpression[step, ins, TrueQ[inactive]]

(* the factors of the node a step stands for, each with its planned rank *)
indexStepFactors[step_, ins_, ranks_] := Join[
    Map[{indexDeltaExpression[#, False], Length[#]} &, Lookup[step, "Deltas", {}]],
    Transpose[{ins, ranks}],
    Map[{indexOnesExpression[#], 1} &, Switch[step["Step"], "Reshape", step["Dimensions"], "Broadcast", step["Sizes"], _, {}]],
    Map[{indexHeldValue[#], 0} &, Lookup[{step}, "Scale", Nothing]]
]

indexScalarContract[ranks_List, groups_List, factors__] := Module[{actual, levels, offsets, slots},
    actual = MapThread[If[#2 === 0 && outsideContainerQ[#1], ArrayRank[#1], #2] &, {{factors}, ranks}];
    offsets = Most[Prepend[Accumulate[actual], 0]];
    levels = MapThread[#1 + Range[#2] &, {offsets, actual}];
    slots = Catenate[Pick[levels, Positive /@ ranks]];
    Developer`ToPackedArray @ ArrayContract[
        Inactive[TensorProduct][factors],
        Join[List /@ Catenate[Pick[levels, ranks, 0]], Map[slots[[#]] &, groups]]
    ]
]


(* Registers 1 .. n hold the operands as given and each step writes one fresh
   register, so the walk is a single forward pass: a step's expression is looked
   up by register and never rebuilt.  The finished body leaves its Hold for a
   Function in one step at the end, a head that holds its argument as firmly, so
   nothing below was ever exposed.  A plan with no steps gives Function[Slot[1]],
   which applies to the operand itself - the descriptor that asks for nothing
   copies nothing.

   The INACTIVE rendering is the same plan with every step that computes held
   inactive, in the heads of the structural vocabulary this paclet classifies
   and shapes: Inactive[ArrayContract] over an Inactive[TensorProduct] of the
   operands, a batch index's delta among them as the SymbolicDeltaProductArray
   whose dimensions the product reads, Inactive[Transpose] and
   Inactive[ArrayReshape], and a broadcast as the Inactive[TensorProduct] with
   vectors of ones.  Applied to the
   operands it gives a tree whose ArrayDimensions is the result's at every node,
   and which ArrayMaterialize computes - the deferred contraction a tensor
   network carries.  The rank of every register is read alongside, off the
   operand dimensions and each step's own, since the inactive contraction writes
   its scalar operands apart from the rest. *)

indexPlanExpression[plan_Association, mode_ : False] := Module[{registers = <||>, ranks = <||>},
    Do[
        registers[k] = indexSlotExpression[k];
        ranks[k] = Length[plan["InputDimensions"][[k]]],
        {k, Length[plan["InputDimensions"]]}
    ];
    Do[
        registers[step["Output"]] = indexStepExpression[
            step, Lookup[registers, step["Inputs"]], mode, Lookup[ranks, step["Inputs"]]
        ];
        ranks[step["Output"]] = Length[step["Dimensions"]],
        {step, plan["Steps"]}
    ];
    Replace[registers[plan["Result"]], Hold[body_] :> Function[body]]
]


(* === execution ===

   TensorProduct has no evaluation on the heads that are not ArrayQ, so a
   NumericArray, a Dataset or a Tabular handed straight to a contraction node is
   not contracted at all: Activate turns the inactive product into a Times of
   the wrappers and the answer is lost with no message.  The operands that need
   materializing are exactly the explicit ones that are not ArrayQ, which is the
   nativelyContractibleQ rule ArrayContract applies to the operands of a node it
   is given.  It is applied here as well, one pass earlier, because an operand
   reaches EVERY step and not only the contraction: a broadcast, a merge and a
   reshape are handed it as it stands, and a wrapper is no more an array to them
   than it is to TensorProduct.  A SparseArray and a packed List are ArrayQ and
   reach the steps with their container intact, which is the whole reason
   execution goes through these primitives.

   A TabularColumn is ArrayQ and passes that rule, and it is materialized all
   the same.  It is rank 1 by construction, so a broadcast, a split or any other
   step that raises the rank has no TabularColumn to hand back, while a merge
   that keeps the rank does - and the container a caller got would then depend
   on which steps the descriptor happened to emit.  opaqueWrapperQ is this
   paclet's own name for a wrapper with no native structural support, and it
   holds for every admitted wrapper except QuantityArray, whose unit the
   executor lifts below and whose container is therefore rebuildable at any
   rank.

   A lazy or a symbolic operand is passed on as it is, since the steps keep it
   lazy or inert.  A DEFERRED TREE - a structural tree whose leaves are all
   explicit, which a tensor-network contraction hands back unactivated - is
   materialized: it has a value and merely defers computing it, and its tier
   reads Lazy with no head to rebuild through, so a step would otherwise expand
   it per scalar.  An inactive result keeps such a tree as a leaf instead, the
   tree it builds being deferred too.

   A container of another package that computes for itself is passed on as it is
   as well: every step is a function the package can define for it, and one it
   does not define runs on the materialized array from that step on.  A
   GPUArray, which has no array of rank 3, could not go through a plan so.  Any
   other container of another package is its elements from the start. *)

indexNativeOperand[a_ ? outsideNativeQ, _] := a

indexNativeOperand[a_ ? outsideContainerQ, inactive_] := indexNativeOperand[indexContainerData[a], inactive]

indexNativeOperand[a_ ? opaqueWrapperQ, _] := ArrayMaterialize[a]

indexNativeOperand[a_ ? deferredTreeQ, inactive_] := If[TrueQ[inactive], a, ArrayMaterialize[a]]

indexNativeOperand[a_, _] := If[! ArrayExplicitQ[a] || ArrayQ[a], a, ArrayMaterialize[a]]

(* The elements of a container of another package, or the end of the call that
   needs them: the message is the one of the failure, given once. *)
indexContainerData[a_] := With[{data = Quiet[containerData[a], ArrayMaterialize::nodata]},
    If[MissingQ[data], indexFail[ArrayMaterialize, "nodata", {a}, <|"Operand" -> a|>], data]
]

(* === units are carried, not computed ===

   A QuantityArray is the one wrapper container that reaches a step, and the
   primitives disagree about it.  TensorContract keeps it and Times keeps it
   against another QuantityArray, but TensorProduct has no evaluation on the
   head at all and Times has none against a plain array, so a broadcast or a
   merge dropped the unit into the elements: a matrix product came back a
   QuantityArray and the batch form of the same descriptor came back a list of
   Quantity, and the container a caller got depended on which steps were
   emitted rather than on what was handed in.

   Repairing that per step would be one wrapper rule per primitive.  The
   descriptor-wide fact is stronger and needs one: with the sum-of-products
   combiner the plan is MULTILINEAR in its operands - a reshape, a transpose and
   a broadcast against ones are linear, a merge multiplies registers holding
   disjoint operands, and a contraction sums products - and registers 1..n are
   read once each, so the result scales by each operand's unit exactly once and
   no step depends on the units at all.  The unit is therefore lifted off the
   operands, the steps run on the magnitudes, which are the packed data the
   wrapper stores and cheaper to compute with than the Quantity elements the
   dropped wrapper produced, and the product of the units goes back on the
   result.  The plan expression is unchanged and still what runs; what it runs
   on is the magnitudes.  unitsOff and unitsOn (Structural.wl) are the lift, which
   a contraction over a shared index makes as well.

   A result that is not computed is the exception: a tree, whether it was asked
   for or a symbolic operand made it one, and a lazy container.  Its values come
   later and from ArrayContract, which carries a unit through itself, so the
   steps take the operands as they are.  A unit on the outside of such a result
   would leave a product of a unit and a tree or a Function, which is no array
   container and which nothing materializes. *)

(* The arity and dimension refusals name ArrayIndexPlan rather than the
   executing symbol, because the mismatch is between the operands and the
   descriptor's input shapes and that is where the fix belongs.

   The dimensions are checked as well as the count, and that check is what makes
   a PREPARED plan safe to hand around.  A plan's steps carry the extents they
   were solved for - a reshape names its dimensions, a broadcast names its sizes
   - so executing one against operands of other dimensions does not fail, it
   quietly lowers to a different array.  A plan built by an executor is solved
   against the very operands it is about to run on and passes this trivially;
   one built by ArrayIndexPlan and reused is exactly where the check earns
   itself. *)

indexNativeOperands[plan_Association, arrays_List, inactive_ : False] := Module[{operands},
    If[ Length[arrays] =!= Length[plan["InputDimensions"]],
        indexFail[
            ArrayIndexPlan,
            "operands",
            {Length[arrays], Length[plan["InputDimensions"]]},
            <|"Operands" -> Length[arrays], "InputShapes" -> Length[plan["InputDimensions"]]|>
        ]
    ];
    operands = Map[indexNativeOperand[#, inactive] &, unwrapArrayObjects[arrays]];
    Do[
        With[{dims = indexOperandDimensions[operands[[k]]], planned = plan["InputDimensions"][[k]]},
            If[ dims =!= planned,
                indexFail[
                    ArrayIndexPlan,
                    "dimensions",
                    {k, dims, planned},
                    <|"Operand" -> k, "Dimensions" -> dims, "PlanDimensions" -> planned|>
                ]
            ]
        ],
        {k, Length[operands]}
    ];
    operands
]

indexExecutePlan[plan_Association, arrays_List, inactive_ : False] := Module[
    {operands = indexNativeOperands[plan, arrays, inactive], magnitudes, units, result},
    If[ TrueQ[inactive], Return[indexPlanExpression[plan, True] @@ operands, Module]];
    {magnitudes, units} = unitsOff[operands];
    If[ units =!= {} && AnyTrue[operands, ArraySymbolicQ[#] || ArrayLazyQ[#] &], {magnitudes, units} = {operands, {}}];
    (* The operands are handed to the plan's own Function, which is the value
       the "Expression" property renders and this is the application it names.  A
       Function does not rescan what it substitutes, so an operand that itself
       carries a Slot is left alone; it also takes any number of arguments
       silently, which is why the count check above stands in front rather than
       here - too few operands would leave a slot standing in the result. *)
    result = indexPlanExpression[plan, If[AnyTrue[magnitudes, outsideContainerQ], "Outside", False]] @@ magnitudes;
    unitsOn[result, units, 1, Length[plan["OutputDimensions"]]]
]


(* === the operations that read elements ===

   A function of a block needs the block's elements, so its operands are made
   explicit first.  A lazy container materializes to an array of scalar
   expressions in its parameters, over which the function is evaluated as it is
   over any other expression, and the result substitutes to the value the
   function has at a point - where mapping it over an interpolation's grid would
   interpolate between values of the function instead.  A symbolic container has
   no elements to give, and is refused by the symbol that was called.

   The elements of an unapplied Function are unapplied, and the operation is made
   inside it (lazyCall).  execute is the operation on a list of operands, call what
   makes a pure function of the operands in a Hold that writes it as the caller
   did, and numbers what algebraicNumbers says of the function that is called. *)

indexReadElements[execute_, call_, numbers_, plan_Association, operands_List] := With[
    {bound = Flatten[Position[operands, _ ? lazyBoundQ, {1}, Heads -> False]]},
    If[ bound === {},
        execute[operands],
        lazyCall[
            execute[ReplacePart[operands, Thread[bound -> {##}]]] &,
            call[slottedOperands[operands, bound]],
            numbers,
            operands[[bound]],
            plan["OutputDimensions"]
        ]
    ]
]

indexExplicitOperands[sym_Symbol, f_, operands_List] := MapIndexed[
    Function[{operand, position},
        If[ ! ArrayContainerQ[operand] || ArrayExplicitQ[operand] && ! outsideContainerQ[operand],
            operand,
            With[{explicit = If[outsideContainerQ[operand], indexContainerData[operand], ArrayMaterialize[operand]]},
                If[ ArrayExplicitQ[explicit] && ! outsideContainerQ[explicit],
                    explicit,
                    indexFail[sym, "tier", {First[position], f}, <|"Operand" -> First[position]|>]
                ]
            ]
        ]
    ],
    operands
]

(* The units of a block are carried where the function is known to carry them
   and read where it is not.  A named reduction scales by a power of its
   entries' unit, so it runs on the magnitudes; any other function is given the
   quantities themselves, since dropping a unit it was never asked about would
   be an answer to another question, and quantities of one unit that come back
   come back as the QuantityArray they were given as. *)

indexElementOperands[operands_List] := Replace[operands, q_QuantityArray :> Normal[q], {1}]

indexQuantityResult[result_List] := With[{entries = Flatten[result]},
    If[ entries =!= {} && AllTrue[entries, QuantityQ] && SameQ @@ Map[QuantityUnit, entries],
        QuantityArray[QuantityMagnitude[result], QuantityUnit[First[entries]]],
        result
    ]
]

indexQuantityResult[result_] := result

indexOnQuantities[plan_Association, operands_List] := With[{result = indexPlanExpression[plan] @@ indexElementOperands[operands]},
    If[MemberQ[operands, _QuantityArray], indexQuantityResult[result], result]
]

indexExecuteReduction[plan_Association, operands_List, reducer_, count_] := Module[{explicit, magnitudes, units, degree},
    explicit = indexExplicitOperands[ArrayIndexReduce, reducer, operands];
    degree = indexReducerDegree[reducer, count];
    If[degree === None, Return[indexOnQuantities[plan, explicit], Module]];
    {magnitudes, units} = unitsOff[explicit];
    unitsOn[indexPlanExpression[plan] @@ magnitudes, units, degree]
]

indexExecuteApplication[plan_Association, operands_List, f_] :=
    indexOnQuantities[plan, indexExplicitOperands[ArrayIndexApply, f, operands]]
