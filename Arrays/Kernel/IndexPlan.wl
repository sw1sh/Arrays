Package["Wolfram`Arrays`"]

PackageScope[indexOperationAnalysis]
PackageScope[indexAdmitEffects]
PackageScope[indexTargetedAxes]
PackageScope[indexExecutionPlan]
PackageScope[indexPlanQ]
PackageScope[$indexCheckedPlan]


(* === the middle of the compiler ===

   Two values are built here.  The OPERATION ANALYSIS says what a descriptor
   does to each of its axes; the EXECUTION PLAN says how.  They are separated
   because the analysis is purely structural - it reads the normalized
   descriptor and never a size - so a parsed pattern can report its effects with
   no operand in sight, while the plan needs the solved sizes for every
   dimension it writes down.

   Nothing in this file matches a normalized term in a definition left-hand
   side.  indexAxis and indexProduct belong to IndexNotation.wl, and a term
   reaches this file already flattened by indexFlatTerms, so an axis id is read
   out by part rather than by pattern.

   The message templates live in IndexOperators.wl beside the symbols that own
   them; a refusal here throws through indexFail and is turned into a message at
   the public boundary. *)


(* The diagnostic payload of a refusal about one axis: its id, and the held
   surface fragment it was captured from.  The path is wrapped in Key because a
   path is itself a List, and a bare List key reads as several keys. *)

indexAxisSource[normalized_Association, id_Integer] :=
    With[{path = Lookup[Lookup[normalized["Axes"], id, <||>], "Source", None]},
        <|"Axis" -> id, "Source" -> Lookup[normalized["SourceMap"], Key[path], None]|>
    ]

indexAxisNames[normalized_Association, ids_List] := Map[Function[id, indexAxisLabel[normalized, id]], ids]


(* === frames === *)

(* A FRAME is the axis content of a shape after the two structural erasures the
   lift performs on the way in: a CircleTimes composite is flattened to its
   factors, because the split reshape gives each factor its own dimension, and a
   unit axis is dropped, because the same reshape squeezes it.  Nothing else is
   erased - a literal of size two or more keeps its slot and is summed like any
   other axis the output does not carry.

   An input frame is NOT duplicate-free: an axis repeated within one operand
   occurs there more than once, and the plan reads it off that operand's
   diagonal, as a trace in its self-contraction step or through the slot groups
   of its contraction.  An output frame repeats an axis only where
   "IndexMultiplicity" -> True admitted it at normalization, as a tensor power.

   The path of every surviving occurrence is kept, an input's beside its frame
   position and an output's beside its axis, because "Targets" is keyed by path:
   an occurrence is what a target sits on, and a target may sit on a composite,
   in which case it stands for every factor under it. *)

indexFrames[normalized_Association] :=
    Module[{axes = normalized["Axes"], shapes = normalized["Inputs"], frames, positions = {}, units = {}, outFrame = {}, outPositions = {}},
        frames = Table[
            Module[{frame = {}},
                Do[
                    With[{id = leaf[[1, 1]], path = Join[{"Inputs", k}, leaf[[2]]]},
                        If[ axes[id]["Kind"] === "Unit",
                            AppendTo[units, <|"Effect" -> "UnitAxis", "Axis" -> id, "Side" -> "Inputs", "Source" -> path|>],
                            AppendTo[frame, id];
                            AppendTo[positions, path -> {k, Length[frame]}]
                        ]
                    ],
                    {leaf, indexFlatTerms[shapes[[k]]]}
                ];
                frame
            ],
            {k, Length[shapes]}
        ];
        Do[
            With[{id = leaf[[1, 1]], path = Join[{"Outputs", 1}, leaf[[2]]]},
                If[ axes[id]["Kind"] === "Unit",
                    AppendTo[units, <|"Effect" -> "UnitAxis", "Axis" -> id, "Side" -> "Outputs", "Source" -> path|>],
                    AppendTo[outFrame, id];
                    AppendTo[outPositions, path -> id]
                ]
            ],
            {leaf, indexFlatTerms[First[normalized["Outputs"]]]}
        ];
        <|
            "InputFrames" -> frames, "OutputFrame" -> outFrame,
            "Positions" -> positions, "OutputPositions" -> outPositions, "Units" -> units
        |>
    ]


(* === effect classification === *)

(* One axis, one effect, and the occurrence policy is checked in the same place
   that assigns it, so an effect that exists is admissible and the analysis
   carries no list of violations.

   Exactly two occurrences in one operand and none elsewhere, dropped, is the
   trace, which the plan takes on the operand before anything else touches it.
   Every other repeat within one operand is read through the contraction's slot
   groups: kept on the output it is a carried axis read off the operand's
   diagonal over the repeated slots - "ii->i" as einsum reads it, rather than
   EinsteinSummation's row sums - and dropped it is a contracted axis summed
   over that diagonal together with every other slot carrying it.  The one
   repeat declined is a diagonal the output repeats as well, "ii->ii", which
   would read as both a diagonal and a tensor power and names neither.

   A "Contracted" axis with ONE occurrence is not a separate effect: an axis the
   output drops is summed over every slot that carries it, and one slot is the
   degenerate case of that, not a different operation.

   Targetedness is not inferable from the two sides: an axis the output keeps is
   carried whether or not it is marked, and marking it says that it belongs to
   the block a function is fed rather than to the frame the blocks sit in.  So a
   targeted axis on the output is a "TargetBlock", the one effect that reads the
   targets, and which entrance admits it is the entrance's policy and not the
   analysis's. *)

indexClassifyAxis[normalized_Association, id_Integer, inputs_List, outputs_List, targetedQ_] :=
    Module[{repeat = If[inputs === {}, 0, Max[Counts[inputs[[All, 1]]]]]},
        Which[
            repeat >= 2 && Length[outputs] > 1,
                indexFail[ArrayIndexPlan, "diagonal",
                    {indexAxisLabel[normalized, id]}, indexAxisSource[normalized, id]],
            targetedQ && outputs =!= {},
                <|"Effect" -> "TargetBlock", "Axis" -> id, "Inputs" -> inputs, "Outputs" -> outputs|>,
            inputs === {},
                <|"Effect" -> "Broadcast", "Axis" -> id, "Outputs" -> outputs|>,
            repeat === 2 && Length[inputs] === 2 && outputs === {},
                <|"Effect" -> "SelfContracted", "Axis" -> id, "Inputs" -> inputs|>,
            outputs =!= {},
                <|"Effect" -> "Carried", "Axis" -> id, "Inputs" -> inputs, "Outputs" -> outputs|>,
            True,
                <|"Effect" -> "Contracted", "Axis" -> id, "Inputs" -> inputs|>
        ]
    ]


(* === targeting === *)

(* A target is recorded per path, and a path may name a composite, so an
   occurrence counts as targeted when SOME target path is a prefix of it.  A
   target that is a prefix of no occurrence on either side - one on an axis the
   frame dropped - is a target on nothing and is refused by name. *)

(* The axes under a target path, read from the descriptor's own terms rather
   than from the surviving occurrences: a target that survives nowhere still
   sits somewhere, and its refusal names the axes it sits on. *)
indexTargetPathAxes[normalized_Association, paths_List] :=
    Module[{leaves},
        leaves = Join[
            Catenate @ Table[
                Map[Function[leaf, {Join[{"Inputs", k}, leaf[[2]]], leaf[[1, 1]]}],
                    indexFlatTerms[normalized["Inputs"][[k]]]],
                {k, Length[normalized["Inputs"]]}
            ],
            Map[Function[leaf, {Join[{"Outputs", 1}, leaf[[2]]], leaf[[1, 1]]}],
                indexFlatTerms[First[normalized["Outputs"]]]]
        ];
        DeleteDuplicates @ Catenate @ Map[
            Function[t, Map[Last, Select[leaves, Function[leaf, indexPathPrefixQ[t, First[leaf]]]]]],
            paths
        ]
    ]

(* The input occurrences a target marks and the output axes one marks, kept
   apart: what a target on the output side means is the entrance's to say.  With
   "Targeting" -> False the wrappers are ignored and both are empty. *)
indexTargetMarks[normalized_Association, positions_List, outPositions_List, targeting_] :=
    Module[{targets = Keys[normalized["Targets"]], marked, stray},
        If[targeting === False, Return[{{}, {}}, Module]];
        marked = Function[places, Values @ Select[places,
            Function[place, AnyTrue[targets, Function[t, indexPathPrefixQ[t, First[place]]]]]]];
        stray = Select[targets,
            Function[t, NoneTrue[Join[positions, outPositions], Function[place, indexPathPrefixQ[t, First[place]]]]]];
        If[ stray =!= {},
            indexFail[ArrayIndexPlan, "targetplace",
                {indexAxisNames[normalized, indexTargetPathAxes[normalized, stray]]},
                <|"Targets" -> stray|>
            ]
        ];
        {marked[positions], DeleteDuplicates[marked[outPositions]]}
    ]

(* The axes the output drops, which is what a target on an operand marks for
   every entrance: a contraction sums them, a reduction reduces them and an
   application feeds them to its function. *)
indexDroppedAxes[effects_List] :=
    Map[Function[record, record["Axis"]], Cases[effects, KeyValuePattern["Effect" -> "Contracted" | "SelfContracted"]]]

indexBlockAxes[effects_List] :=
    Map[Function[record, record["Axis"]], Cases[effects, KeyValuePattern["Effect" -> "TargetBlock"]]]

indexRefuseTargets[normalized_Association, marked_List, dropped_List] :=
    indexFail[ArrayIndexPlan, "target",
        {indexAxisNames[normalized, marked], indexAxisNames[normalized, dropped]},
        <|"Targets" -> Keys[normalized["Targets"]]|>
    ]


(* === the analysis === *)

indexOperationAnalysis[normalized_Association, targeting_] :=
    Module[{parts, frames, outFrame, units, unitRecords, inputOccurrences, outputOccurrences,
            places, targetedOutputs, targetedInputs, targeted, dropped, effects},
        If[ ! MatchQ[targeting, True | Automatic | False],
            indexFail[ArrayIndexPlan, "option", {targeting, "Targeting"}, <|"Option" -> "Targeting"|>]
        ];
        parts = indexFrames[normalized];
        frames = parts["InputFrames"];
        outFrame = parts["OutputFrame"];
        units = parts["Units"];
        {places, targetedOutputs} = indexTargetMarks[normalized, parts["Positions"], parts["OutputPositions"], targeting];
        (* A target marks the AXIS it sits on and not the occurrence: one
           bracket on one operand marks an axis that occurs on two, so
           everything below compares axes. *)
        targetedInputs = DeleteDuplicates[Map[Function[place, Extract[frames, place]], places]];
        targeted = Union[targetedInputs, targetedOutputs];
        (* An occurrence is a {operand, framePosition} pair, and the whole
           classification reads these two tables.  Grouping by axis keeps the
           occurrences of one axis in operand-then-position order, which is the
           order the contraction groups and the trace pairs are read in. *)
        inputOccurrences = GroupBy[
            Catenate @ Table[{frames[[k, p]], {k, p}}, {k, Length[frames]}, {p, Length[frames[[k]]]}],
            First -> Last
        ];
        outputOccurrences = GroupBy[Table[{outFrame[[q]], {1, q}}, {q, Length[outFrame]}], First -> Last];
        unitRecords = GroupBy[units, Function[unit, unit["Axis"]], First];
        (* Axis ids are allocated in first-occurrence order, so walking the axis
           table in key order gives the effect records in that order too, and
           every id in the table occurs somewhere by construction. *)
        effects = Table[
            If[ KeyExistsQ[unitRecords, id],
                unitRecords[id],
                indexClassifyAxis[
                    normalized, id, Lookup[inputOccurrences, id, {}], Lookup[outputOccurrences, id, {}],
                    MemberQ[targeted, id]
                ]
            ],
            {id, Keys[normalized["Axes"]]}
        ];
        (* With Automatic the check runs only once the descriptor has spelled a
           target on an operand, which is what lets an untargeted einsum
           descriptor contract by repeated name.  With True it always runs, so a
           dropped axis with no target is a refusal. *)
        dropped = indexDroppedAxes[effects];
        If[ (targeting === True || targetedInputs =!= {}) && ! SubsetQ[targetedInputs, dropped],
            indexRefuseTargets[normalized, targetedInputs, dropped]
        ];
        <|
            "Normalized" -> normalized,
            "InputFrames" -> frames,
            "OutputFrame" -> outFrame,
            "Effects" -> effects,
            "Targeting" -> targeting,
            "TargetedOccurrences" -> places,
            "TargetedOutputs" -> targetedOutputs
        |>
    ]


(* === entrance policy === *)

(* The entry symbol is compared rather than matched, because the public heads
   are declared in IndexOperators.wl and a left-hand side here would freeze
   against whichever file loaded first.

   Four entrances, four admissions over one analysis.  An application is the one
   that feeds blocks to a function, so it is the one that admits a target on an
   axis the output keeps, and a target on the output side with it; to the others
   such a target marks nothing they do and is refused.  A contraction then
   admits every effect left, a rearrangement every one that moves an axis and
   none that sums one, a reduction one operand of whichever effects, and an
   application every one but an axis the output drops that no target hands to
   its function, which nothing says how to remove.

   A target is all a contraction ever refuses, so one that marks none is
   admitted before anything is collected: this runs on every call, a prepared
   plan's included. *)

indexAdmitEffects[analysis_Association, sym_Symbol] /;
        sym === ArrayIndexContract && analysis["TargetedOccurrences"] === {} && analysis["TargetedOutputs"] === {} :=
    analysis

indexAdmitEffects[analysis_Association, sym_Symbol] :=
    Module[{normalized = analysis["Normalized"], effects = analysis["Effects"], dropped, blocks, operands},
        dropped = indexDroppedAxes[effects];
        blocks = indexBlockAxes[effects];
        operands = Length[analysis["InputFrames"]];
        If[ sym === ArrayIndexApply,
            With[{loose = Complement[dropped, indexTargetedAxes[analysis]]},
                If[ loose =!= {},
                    indexFail[ArrayIndexApply, "effect",
                        {indexAxisLabel[normalized, First[loose]]}, indexAxisSource[normalized, First[loose]]]
                ]
            ];
            Return[analysis, Module]
        ];
        If[ analysis["TargetedOutputs"] =!= {},
            indexFail[ArrayIndexPlan, "targetplace",
                {indexAxisNames[normalized, analysis["TargetedOutputs"]]}, <|"Targets" -> Keys[normalized["Targets"]]|>]
        ];
        If[ blocks =!= {},
            indexRefuseTargets[normalized, indexTargetedAxes[analysis], dropped]
        ];
        If[ sym =!= ArrayIndexContract && operands > 1,
            indexFail[sym, "arity", {operands, Length[normalized["Outputs"]]}, <||>]
        ];
        If[ sym === ArrayIndexTransform && dropped =!= {},
            indexFail[ArrayIndexTransform, "effect",
                {indexAxisLabel[normalized, First[dropped]]}, indexAxisSource[normalized, First[dropped]]]
        ];
        (* A descriptor that writes no output and marks no axis leaves a
           reduction with nothing named to reduce, which is a descriptor missing
           its brackets rather than a reduction over no axis. *)
        If[ sym === ArrayIndexReduce && dropped === {} && ! normalized["OutputSpecified"],
            indexFail[ArrayIndexReduce, "axes", {indexAxisNames[normalized, Keys[normalized["Axes"]]]}, <||>]
        ];
        analysis
    ]

(* Every axis a target marks, on whichever side it was written. *)
indexTargetedAxes[analysis_Association] :=
    DeleteDuplicates @ Join[
        Map[Function[place, Extract[analysis["InputFrames"], place]], analysis["TargetedOccurrences"]],
        analysis["TargetedOutputs"]
    ]


(* === the plan === *)

(* ArrayTranspose and Transpose take the SCATTER permutation: input level i
   goes to output level perm[[i]].  The planner always knows the GATHER instead
   - which input position supplies each output position - and Ordering turns one
   into the other.  current and wanted are the same set, duplicate-free. *)

indexGatherPermutation[current_List, wanted_List] :=
    Ordering[Flatten[Map[Function[id, FirstPosition[current, id]], wanted]]]

(* The extent an operand has on each entry of its frame: an atomic term stands
   for the operand's own dimension at its position, a factor of a composite for
   the size its axis was solved to, and a unit axis is no entry at all.  These
   are the solved sizes, except where "DimensionMismatch" -> "Pad" let an
   operand be shorter than its axes. *)

indexActualFrameDims[normalized_Association, k_Integer, shape_List, sizes_Association] :=
    Map[
        Function[leaf, If[Length[leaf[[2]]] === 1, shape[[First[leaf[[2]]]]], sizes[leaf[[1, 1]]]]],
        Select[
            indexFlatTerms[normalized["Inputs"][[k]]],
            Function[leaf, normalized["Axes"][leaf[[1, 1]]]["Kind"] =!= "Unit"]
        ]
    ]

(* Every step carries "Step", "Inputs", "Output", "Frame" and "Dimensions"; its
   own fields sit between the register it writes and the shape of what it
   writes, so a step reads as verb, operands, result, argument, shape. *)

indexEmit[step_String, inputs_List, output_Integer, own_Association, frame_List, dims_List] :=
    Join[<|"Step" -> step, "Inputs" -> inputs, "Output" -> output|>, own, <|"Frame" -> frame, "Dimensions" -> dims|>]


(* A register brought to a frame that names each of its axes once, in the order
   wanted: an axis repeated within the operand is first read off the diagonal
   over its slots, which is a contraction of the operand alone with one delta
   per repeated axis, and the rest is one transpose.  Gives the steps and the
   next free register with what was added, and the register to read. *)

indexArrange[steps_List, next_Integer, reg_Integer, frame_List, dims_List, wanted_List] :=
    Module[{
            repeated = Keys[Select[Counts[frame], # > 1 &]], extent = AssociationThread[frame, dims],
            out = steps, free = next, from = reg, current = frame, deltas = {}, groups = {}, base = 0, offset
        },
        If[ repeated =!= {},
            offset = Total[Lookup[Counts[frame], repeated]] + Length[repeated];
            Do[
                With[{slots = Flatten[Position[frame, id]]},
                    AppendTo[deltas, ConstantArray[extent[id], Length[slots] + 1]];
                    groups = Join[groups, Table[{base + i, offset + slots[[i]]}, {i, Length[slots]}]];
                    base = base + Length[slots] + 1
                ],
                {id, repeated}
            ];
            current = Join[repeated, Select[frame, Function[id, ! MemberQ[repeated, id]]]];
            AppendTo[out, indexEmit["Contract", {from}, free, <|"Groups" -> groups, "Deltas" -> deltas|>, current, Lookup[extent, current]]];
            from = free++
        ];
        If[ current =!= wanted,
            AppendTo[out, indexEmit["Transpose", {from}, free, <|"Permutation" -> indexGatherPermutation[current, wanted]|>, wanted, Lookup[extent, wanted]]];
            from = free++
        ];
        {out, free, from}
    ]


(* The core of a CONTRACTION.

   A "Scale" makes a mean of a sum: the operands are contracted together with
   the reciprocal of the number of entries summed, a scalar factor of the node
   like any rank-0 operand, so a mean runs on every tier a sum does and stays
   exact over exact entries.  Something was summed for it to scale, so the last
   step is the contraction it joins. *)

indexContractCore[operation_Association, steps0_List, next0_Integer, regs0_List, frames0_List, dims0_List, outFrame_List, effects_List, sizes_Association] :=
    Module[{
            steps = steps0, next = next0, regs = regs0, frames = frames0, dims = dims0, n = Length[frames0],
            traces, scalars, tensors, slotFrame, slotDims, batch, deltas = {}, deltaGroups = {},
            fullFrame, fullDims, groups, dropped, result, resultFrame, resultDims, summed
        },
        (* Self-contraction.  A trace - two occurrences in one operand, none
           elsewhere, dropped - is taken before anything else touches the
           operand.  Every other repeat stays in its frame for the contraction,
           whose slot groups and deltas read it off the operand's diagonal. *)
        traces = GroupBy[
            Cases[effects, KeyValuePattern["Effect" -> "SelfContracted"]],
            Function[effect, effect["Inputs"][[1, 1]]],
            Function[group, Sort[Map[Function[effect, Sort[effect["Inputs"][[All, 2]]]], group]]]
        ];
        Do[
            With[{pairs = Lookup[traces, k, {}]},
                If[ pairs =!= {},
                    dropped = List /@ Sort[Catenate[pairs]];
                    frames[[k]] = Delete[frames[[k]], dropped];
                    dims[[k]] = Delete[dims[[k]], dropped];
                    AppendTo[steps, indexEmit["Contract", {regs[[k]]}, next, <|"Groups" -> pairs|>, frames[[k]], dims[[k]]]];
                    regs[[k]] = next++
                ]
            ],
            {k, n}
        ];

        (* The contraction.  The tensors are numbered by concatenating their
           frames, and every axis the output does not carry becomes one ascending
           group of the slots that carry it: one slot is a sum, two an ordinary
           contraction, three or more the hyperedge a pairwise contractor cannot
           express, or a diagonal of one operand summed with the slots of others.
           An axis the output carries and two or more slots supply - a batch
           index across operands, a kept diagonal within one - gets a delta of
           one slot more than it has occurrences: each occurrence is grouped with
           a slot of the delta, and the last slot is free and carries the axis on.
           The deltas come FIRST in the node, so the batch axes lead the result,
           which is where a batch product keeps them and where the delta route
           computes them, and the result needs no transpose to reach the common
           layout.  A rank-0 operand joins the node too, contributing no slot, so
           a scale and a contraction are one step; a set of scalars alone has
           nothing to contract and is multiplied. *)
        scalars = Select[Range[n], Function[k, frames[[k]] === {}]];
        tensors = Select[Range[n], Function[k, frames[[k]] =!= {}]];
        slotFrame = Catenate[frames[[tensors]]];
        slotDims = Catenate[dims[[tensors]]];
        batch = DeleteDuplicates[Select[outFrame, Function[id, Count[slotFrame, id] >= 2]]];
        With[{offset = Total[Map[Function[id, Count[slotFrame, id] + 1], batch]]},
            fullFrame = {};
            fullDims = {};
            Do[
                With[{occurrences = Flatten[Position[slotFrame, id]], base = Length[fullFrame]},
                    AppendTo[deltas, ConstantArray[sizes[id], Length[occurrences] + 1]];
                    deltaGroups = Join[deltaGroups, Table[{base + i, offset + occurrences[[i]]}, {i, Length[occurrences]}]];
                    fullFrame = Join[fullFrame, ConstantArray[id, Length[occurrences] + 1]];
                    fullDims = Join[fullDims, ConstantArray[sizes[id], Length[occurrences] + 1]]
                ],
                {id, batch}
            ];
            fullFrame = Join[fullFrame, slotFrame];
            fullDims = Join[fullDims, slotDims];
            groups = Join[
                deltaGroups,
                Map[
                    Function[id, offset + Flatten[Position[slotFrame, id]]],
                    DeleteDuplicates[Select[slotFrame, Function[id, ! MemberQ[outFrame, id]]]]
                ]
            ]
        ];
        dropped = List /@ Sort[Catenate[groups]];
        resultFrame = Delete[fullFrame, dropped];
        resultDims = Delete[fullDims, dropped];
        Which[
            tensors === {} && Length[scalars] === 1,
                result = regs[[First[scalars]]],
            tensors === {},
                AppendTo[steps, indexEmit["Multiply", regs[[scalars]], next, <||>, resultFrame, resultDims]];
                result = next++,
            Length[tensors] === 1 && groups === {} && scalars === {},
                result = regs[[First[tensors]]],
            True,
                AppendTo[steps, indexEmit["Contract", regs[[Join[tensors, scalars]]], next,
                    If[deltas === {}, <|"Groups" -> groups|>, <|"Groups" -> groups, "Deltas" -> deltas|>], resultFrame, resultDims]];
                result = next++
        ];
        If[ TrueQ[operation["Mean"]],
            summed = Times @@ Lookup[sizes, indexDroppedAxes[effects]];
            If[summed =!= 1, steps = Append[Most[steps], Append[Last[steps], "Scale" -> 1 / summed]]]
        ];
        {steps, next, result, resultFrame, resultDims}
    ]


(* The core of a REDUCTION: the kept axes in the order the output reads them,
   then the reduced ones in the order the operand carries them, so that the
   entries of one block are consecutive and in the operand's own order, and one
   step that gives each block one value. *)

indexReduceCore[operation_Association, steps_List, next_Integer, reg_Integer, frame_List, dims_List, outFrame_List] :=
    Module[{kept, reduced, extent = AssociationThread[frame, dims], out, free, from},
        kept = Select[DeleteDuplicates[outFrame], Function[id, MemberQ[frame, id]]];
        reduced = Select[DeleteDuplicates[frame], Function[id, ! MemberQ[outFrame, id]]];
        {out, free, from} = indexArrange[steps, next, reg, frame, dims, Join[kept, reduced]];
        AppendTo[out, indexEmit["Reduce", {from}, free, <|"Reducer" -> operation["Function"], "Kept" -> Length[kept]|>, kept, Lookup[extent, kept]]];
        {out, free + 1, free, kept, Lookup[extent, kept]}
    ]


(* The core of an APPLICATION.  The axes no target marks are the frame the
   blocks sit in, and the output orders them; the targeted axes are the blocks.
   Each operand is brought to its own frame axes, in that order, followed by its
   own block axes, in the order its shape writes them, and the step says which
   frame axes each operand has: one that lacks some is read again for each of
   their entries and never copied out to the full frame.  What the function
   gives back is a block of the targeted axes the output keeps, in the order the
   output writes them.

   A named block function keeps the block it is given, so what it gives back is
   in the operand's order and the output's own order is left to the last
   transpose. *)

indexApplyCore[operation_Association, steps_List, next_Integer, regs_List, frames_List, dims_List, outFrame_List, targeted_List, sizes_Association] :=
    Module[{present = DeleteDuplicates[Catenate[frames]], batch, block, fed, layouts, out = steps, free = next, from, sources = {}},
        batch = Select[DeleteDuplicates[outFrame], Function[id, MemberQ[present, id] && ! MemberQ[targeted, id]]];
        block = Select[DeleteDuplicates[outFrame], Function[id, MemberQ[targeted, id]]];
        fed = Map[Function[frame, Select[DeleteDuplicates[frame], Function[id, MemberQ[targeted, id]]]], frames];
        If[ StringQ[operation["Function"]],
            If[ Length[fed] =!= 1 || First[fed] === {} || Sort[First[fed]] =!= Sort[block],
                indexFail[ArrayIndexApply, "named", {operation["Function"]}, <|"Function" -> operation["Function"]|>]
            ];
            block = First[fed]
        ];
        layouts = Table[
            With[{own = Select[batch, Function[id, MemberQ[frames[[k]], id]]]},
                {out, free, from} = indexArrange[out, free, regs[[k]], frames[[k]], dims[[k]], Join[own, fed[[k]]]];
                AppendTo[sources, from];
                <|"Frame" -> Flatten[Map[Function[id, FirstPosition[batch, id]], own]], "Block" -> Lookup[sizes, fed[[k]]]|>
            ],
            {k, Length[frames]}
        ];
        AppendTo[out, indexEmit["Apply", sources, free,
            <|
                "Function" -> operation["Function"], "Layouts" -> layouts,
                "Batch" -> Lookup[sizes, batch], "Block" -> Lookup[sizes, block]
            |>,
            Join[batch, block], Lookup[sizes, Join[batch, block]]]];
        {out, free + 1, free, Join[batch, block], Lookup[sizes, Join[batch, block]]}
    ]


(* The plan is a single-assignment register file: registers 1 to n hold the
   operands as given, each step writes one fresh register, and every register is
   read at most once, a tensor power's copies apart - so the whole plan renders
   to one nested expression whose only open positions are the operand slots,
   which is the Function that "Expression" hands back.

   The passes are the alignment core: split each operand into its axes, padding
   it where it is shorter than they are, trace it, contract the operands against
   each other, raise the result to a tensor power where the output repeats an
   axis, and lower it back onto the output shape.  A step is emitted only when it
   is not the identity, which is why a pure permutation comes out as a single
   ArrayTranspose and a pure split as a single ReshapeArray.

   The first and the last passes are every entrance's, and the one between them
   is the operation, which each entrance names: a contraction of the operands, a
   reduction of one operand by a function, or an application of a function to
   blocks of them.

   No operand is ever lifted into a common frame.  An axis two slots carry and
   the output keeps - a batch index across operands, or a diagonal within one -
   is a diagonal, which a contraction group alone cannot spell, and it is
   spelled with a DELTA in the contraction:
   one slot tied to each slot that carries the axis, and one slot left free to
   carry it to the output.  ArrayContract contracts a delta by identifying the
   slots it ties, so the batch index costs what the result costs, where lifting
   the operands into a common frame and multiplying them elementwise builds
   their outer product first; and the same node is what stays inert over a
   symbolic operand and what a lazy operand's rebuild contracts. *)

indexExecutionPlan[analysis_Association, solved_Association, operation_Association : <|"Operation" -> "Contract"|>] :=
    Module[{
            sizes = solved["AxisSizes"], inputShapes = solved["InputShapes"], effects = analysis["Effects"],
            outFrame = analysis["OutputFrame"], outDims = First[solved["OutputShapes"]],
            frames, dims, actual, regs, steps = {}, next, n, fullFrame, fullDims,
            dropped, result, resultFrame, resultDims, spread, factors,
            idSpan, sizeOf, counts, copies, base, powerGroups
        },
        frames = analysis["InputFrames"];
        n = Length[frames];
        regs = Range[n];
        next = n + 1;
        dims = Table[Lookup[sizes, frames[[k]]], {k, n}];
        actual = Table[indexActualFrameDims[analysis["Normalized"], k, inputShapes[[k]], sizes], {k, n}];

        (* A tensor power copies the axes it repeats, and a copy is numbered
           past every axis id, so that a frame stays a list of integers and the
           size of an entry is the size of the axis it copies. *)
        idSpan = Max[Prepend[Keys[sizes], 0]] + 1;
        sizeOf = Function[frame, Lookup[sizes, Mod[frame, idSpan]]];

        (* 1.  Split and squeeze.  One reshape does both: splitting a composite
               and dropping a unit axis each preserve the element count, and
               ReshapeArray preserves element order, so the leftmost factor of a
               composite lands on the outermost axis.  An operand shorter than
               its axes, which "DimensionMismatch" -> "Pad" admits, is then padded
               to them: an extent of 1 repeated, any other extent padded at the
               end with 1s, which is IndexedMultiply's rule. *)
        Do[
            If[ actual[[k]] =!= inputShapes[[k]],
                AppendTo[steps, indexEmit["Reshape", {regs[[k]]}, next, <||>, frames[[k]], actual[[k]]]];
                regs[[k]] = next++
            ];
            If[ actual[[k]] =!= dims[[k]],
                AppendTo[steps, indexEmit["Pad", {regs[[k]]}, next,
                    <|
                        "Padding" -> MapThread[{0, #1 - #2} &, {dims[[k]], actual[[k]]}],
                        "Repeat" -> MapThread[#2 === 1 && #1 > 1 &, {dims[[k]], actual[[k]]}]
                    |>,
                    frames[[k]], dims[[k]]]];
                regs[[k]] = next++
            ],
            {k, n}
        ];

        (* 2.  The operation. *)
        {steps, next, result, resultFrame, resultDims} = Switch[operation["Operation"],
            "Reduce", indexReduceCore[operation, steps, next, First[regs], First[frames], First[dims], outFrame],
            "Apply", indexApplyCore[operation, steps, next, regs, frames, dims, outFrame, indexTargetedAxes[analysis], sizes],
            _, indexContractCore[operation, steps, next, regs, frames, dims, outFrame, effects, sizes]
        ];

        (* 3.  Repeat the axes the output carries and no operand supplies.  This
               is genuine work: Wolfram arithmetic does not broadcast a size-1
               dimension, so the step cannot be elided. *)
        spread = DeleteDuplicates[Select[outFrame, Function[id, ! MemberQ[resultFrame, id]]]];
        If[ spread =!= {},
            factors = Lookup[sizes, spread];
            resultFrame = Join[resultFrame, spread];
            resultDims = Join[resultDims, factors];
            AppendTo[steps, indexEmit["Broadcast", {result}, next, <|"Sizes" -> factors, "Axes" -> spread|>, resultFrame, resultDims]];
            result = next++
        ];

        (* 4.  The tensor power.  An output that names an axis more than once,
               which "IndexMultiplicity" -> True admits, is read as a tensor power
               of the result so far, which carries each output axis once: as many
               copies as the most-repeated axis has occurrences, the r-th
               occurrence of an axis read off the r-th copy, and an axis's slots
               in the copies past its own count summed together in one group, as
               EinsteinSummation reads it.  The copies are the one register read
               more than once, so the rendered plan writes the result so far once
               per copy. *)
        If[ ! DuplicateFreeQ[outFrame],
            counts = Counts[outFrame];
            copies = Max[counts];
            base = resultFrame;
            powerGroups = DeleteCases[
                Table[Table[(r - 1) Length[base] + p, {r, counts[base[[p]]] + 1, copies}], {p, Length[base]}],
                {}
            ];
            fullFrame = Catenate[Table[base + (r - 1) idSpan, {r, copies}]];
            fullDims = Catenate[ConstantArray[resultDims, copies]];
            dropped = List /@ Sort[Catenate[powerGroups]];
            resultFrame = Delete[fullFrame, dropped];
            resultDims = Delete[fullDims, dropped];
            AppendTo[steps, indexEmit["Contract", ConstantArray[result, copies], next, <|"Groups" -> powerGroups|>, resultFrame, resultDims]];
            result = next++;
            outFrame = MapIndexed[
                Function[{id, position}, id + (Count[Take[outFrame, First[position]], id] - 1) idSpan],
                outFrame
            ]
        ];

        (* 5.  Permute into the output order. *)
        If[ resultFrame =!= outFrame,
            AppendTo[steps, indexEmit["Transpose", {result}, next, <|"Permutation" -> indexGatherPermutation[resultFrame, outFrame]|>, outFrame, sizeOf[outFrame]]];
            result = next++;
            resultFrame = outFrame;
            resultDims = sizeOf[outFrame]
        ];

        (* 6.  Merge the output composites and insert the output unit axes.  The
               dimensions come from the solver, which multiplied each composite
               out while it was checking the operands. *)
        If[ resultDims =!= outDims,
            AppendTo[steps, indexEmit["Reshape", {result}, next, <||>, outFrame, outDims]];
            result = next++
        ];

        <|
            "Analysis" -> analysis,
            "Solved" -> solved,
            "Steps" -> steps,
            "Registers" -> next - 1,
            "Result" -> result,
            "InputDimensions" -> inputShapes,
            "OutputDimensions" -> outDims,
            "AxisSizes" -> sizes
        |>
    ]


(* === validity === *)

(* Total predicates, in the paclet's own idiom: a first clause that answers for
   a well-formed value and a catch-all that answers False, so the caller never
   has to guard the call. *)

indexDimensionsQ[dims_] := ListQ[dims] && AllTrue[dims, indexExtentQ]

indexPermutationQ[perm_] := MatchQ[perm, {___Integer}] && Sort[perm] === Range[Length[perm]]

(* A contraction group is ascending and duplicate-free, and no slot is in two
   groups: the slots of a group are levels of one tensor product, and a level
   contracted twice is not a level at all. *)
indexGroupsQ[groups_List] :=
    AllTrue[groups, Function[group, MatchQ[group, {__Integer}] && AllTrue[group, Positive] && OrderedQ[group] && DuplicateFreeQ[group]]] &&
        DuplicateFreeQ[Catenate[groups]]

indexGroupsQ[_] := False

(* A batch delta ties every slot it has, all of one extent: one slot for each
   occurrence of the batch axis, two or more, and the free one. *)
indexDeltasQ[deltas_List] :=
    AllTrue[deltas, Function[delta, MatchQ[delta, {_, _, __}] && indexDimensionsQ[delta] && SameQ @@ delta]]

indexDeltasQ[_] := False

indexStepQ[step_Association] :=
    And[
        MemberQ[{"Reshape", "Pad", "Transpose", "Broadcast", "Multiply", "Contract"}, Lookup[step, "Step"]],
        MatchQ[Lookup[step, "Inputs"], {___Integer}],
        IntegerQ[Lookup[step, "Output"]],
        MatchQ[Lookup[step, "Frame"], {___Integer}],
        indexDimensionsQ[Lookup[step, "Dimensions"]],
        Switch[step["Step"],
            "Transpose", indexPermutationQ[Lookup[step, "Permutation"]],
            "Contract", indexGroupsQ[Lookup[step, "Groups"]] && indexDeltasQ[Lookup[step, "Deltas", {}]],
            "Broadcast", indexDimensionsQ[Lookup[step, "Sizes"]] && MatchQ[Lookup[step, "Axes"], {__Integer}],
            "Pad",
                MatchQ[Lookup[step, "Padding"], {{0, _Integer ? NonNegative} ...}] &&
                    MatchQ[Lookup[step, "Repeat"], {(True | False) ...}] &&
                    Length[step["Padding"]] === Length[step["Frame"]] === Length[step["Repeat"]],
            _, True
        ]
    ]

indexStepQ[_] := False

(* The steps and the stage they were built from are both checked, because a plan
   object is a value a caller can hold and hand back: the steps say what runs and
   the solved descriptor says what they run on, and a plan carrying one without
   the other is declined here rather than half-executed.

   The check reads every step and the whole solved stage, and a call that runs a
   prepared plan meets the plan at every stage it passes - the option check, the
   binding check, the analysis and the plan lookup each match it - so the
   entrance checks it once and binds it as $indexCheckedPlan for the rest of the
   call, and the plan it bound passes at once.  The comparison is SameQ on the
   one expression the call was handed, which answers without walking it. *)

$indexCheckedPlan = None;

indexPlanQ[plan_Association] /; plan === $indexCheckedPlan := True

indexPlanQ[plan_Association] :=
    With[{steps = Lookup[plan, "Steps"]},
        And[
            ContainsAll[Keys[plan],
                {"Analysis", "Solved", "Steps", "Registers", "Result", "InputDimensions", "OutputDimensions", "AxisSizes"}],
            indexSolvedQ[Lookup[plan, "Solved"]],
            ListQ[steps],
            AllTrue[steps, indexStepQ],
            DuplicateFreeQ[Map[Function[step, step["Output"]], steps]],
            AllTrue[steps, Function[step, AllTrue[step["Inputs"], Function[register, register < step["Output"]]]]],
            IntegerQ[Lookup[plan, "Registers"]],
            IntegerQ[Lookup[plan, "Result"]],
            ListQ[Lookup[plan, "InputDimensions"]],
            indexDimensionsQ[Lookup[plan, "OutputDimensions"]],
            AssociationQ[Lookup[plan, "AxisSizes"]]
        ]
    ]

indexPlanQ[_] := False
