Package["Wolfram`Arrays`"]

PackageExport[ArrayTranspose]
PackageExport[ArrayContract]
PackageExport[ArrayContractNative]
PackageExport[ArrayPart]
PackageExport[SimplifyArray]
PackageExport[ArrayName]
PackageExport[ArrayMap]
PackageExport[ArrayReplaceAll]
PackageExport[ArrayConjugate]

PackageScope[deltaOperandQ]
PackageScope[activeDelta]
PackageScope[activeDeltas]
PackageScope[unitsOff]
PackageScope[unitsOn]
PackageScope[contractedOnHost]
PackageScope[nodeContraction]

ArrayTranspose::usage = "ArrayTranspose[a, perm] transposes an array container by the given permutation, in any form Transpose takes (a list of the levels, m <-> n, Cycles, or a number of places to rotate the levels by), composing permutations of nested Transpose forms, and keeping symbolic containers in unevaluated form; a lazy container stays lazy where its head supplies a lazy-preserving rebuild (the value grid of an InterpolatingFunction, the branch values of a Piecewise, the body of a Function) and materializes through ArrayMaterialize where it does not, as for a ParametricFunction."

ArrayContract::usage = "ArrayContract[a, pairs] contracts the given index pairs of an array container, keeping symbolic containers in unevaluated TensorContract form; a lazy container contracts through its head's lazy-preserving rebuild and stays lazy, unless the contraction leaves no array at all. The pairs are slot groups: a group of two slots is an ordinary contraction, a group of one slot sums that slot, and a group of three or more is a generalized trace over the slots it names; every slot names a level the operands have and names it once, the levels of a group have the same dimension, and a specification that does not fit the operands is left as an unevaluated TensorContract node without the tensor product being built. A List argument is ONE array, whose own levels the pairs number, so ArrayContract[{{1, 2}, {3, 4}}, {{1, 2}}] is a trace, matching its SparseArray form; the equivalence holds for a List whose elements are not themselves array containers.\nArrayContract[Inactive[TensorProduct][a1, a2, ...], pairs] contracts an operand SET, the pairs numbering the levels of the operands concatenated. The operands are contracted against each other and the tensor product is never built, which is what keeps the containers: an all-SparseArray set gives a SparseArray, packed operands give a packed array, exact operands stay exact, and a QuantityArray set gives a QuantityArray carrying the product of the units. A contraction over a SparseArray with a non-zero background, and one over two structured atoms such as SymmetrizedArray, is dense, that being what contracting the operands pairwise gives; a node of ONE operand has no product to keep that operand out of and contracts it bare, so a single structured operand contracted in pairs keeps its structure. A SymbolicDeltaProductArray, a SymbolicIdentityArray and a SymbolicOnesArray, bare or in a node whose other operands are explicit arrays and scalars, are contracted by identifying the indices they tie together and are never expanded: deltas alone give a delta, values that land on a diagonal of the output give a SparseArray, and otherwise the result is the contraction of the remaining operands, an index a delta ties across two of them while keeping a leg of its own being multiplied block by block rather than through their tensor product; a delta whose groups tie levels of different dimensions contracts through its dense form. A delta given inactive, as Inactive[SymbolicDeltaProductArray][...], is the delta it activates to, and leaves the packed arrays beside it packed where the evaluator unpacks them beside an active one. The container of a delta contraction is the one the kernel's arithmetic gives: a set mixing sparse and dense operands gives a SparseArray where nothing is summed between them and a dense array where something is, and a QuantityArray with a unit per column contracts as the array of its elements. A delta beside a lazy operand is kept for the lazy rebuild rather than expanded, and beside a symbolic one stays in the inert node. The result is a container of the tier ArrayUnify joins the operands to: explicit operands contract through the tensor product, a bare scalar among them being multiplied in after the contraction, which keeps a packed result packed, an operand set carrying a symbolic container gives a symbolic node, written with Inactive[TensorContract] where it holds a delta, a list of symbolic containers, a group that is not a pair, or a group within a sparse or structured operand, since the active TensorContract contracts by its own rule once the symbols have values and ArrayMaterialize is what contracts such a node, and one carrying exactly one lazy container and no symbolic one is contracted against the value grid, branch values or body of that operand and stays lazy where its head supplies a lazy-preserving rebuild. An operand set carrying SEVERAL lazy containers, and a contraction that leaves no array at all, have no lazy form between them: every lazy operand is expanded per scalar and the contraction is explicit, giving an array - or, for a full contraction, a scalar - of expressions that substitute to the contracted values. A NumericArray, a ByteArray, a Dataset, a Tabular and an ArrayObject handle among the operands are materialized first, TensorContract having no evaluation on those heads. A list that holds an array container and is not a list of plain Lists is an operand set given in place of a node, and is declined with a message naming the tensor-product spelling, since a List already means one array; a declined call is not an array container, so it has no tier and no dimensions, no accessor answers for it, and Normal of it is the call itself, its operands unconverted."

ArrayContractNative::usage = "ArrayContractNative[{ind1, ind2, ...} -> out, a1, a2, ...] is the contraction that a container defined outside Wolfram/Arrays performs itself. It has no definitions of its own: a package gives it an UpValue on the head of its container, and ArrayContract, with every index function that contracts, asks it whenever an operand is such a container and satisfies ArrayComputeNativeQ. ind_k lists the indices of the levels of a_k, {} for a scalar, and out the indices of the result; the operands are multiplied and every index that is not in out is summed. The indices are positive integers numbered in the order they first appear, so a matrix product is {{1, 2}, {2, 3}} -> {1, 3}. An index repeated within one operand is its diagonal; every index of out is carried by an operand and occurs in out once. A definition declines by leaving the call unevaluated, and the container is then materialized and contracted as an ordinary array."

ArrayPart::usage = "ArrayPart[a, {i1, i2, ...}] gives the part of an array container at the given indices, each a position, All, a Span or a list of positions, which address the levels as they do in Part: a position drops its level, and any other index keeps it. A symbolic container is sliced structurally, by its name; a lazy container is expanded per scalar first, since Part on an inert lazy form reaches the expression tree rather than the array; a deferred structural tree, whose leaves are all explicit, is activated first for the same reason, and a structural tree that carries a symbolic container is left unevaluated rather than sliced wrongly."

SimplifyArray::usage = "SimplifyArray[a] removes trivial structural wrappers such as empty contractions, singleton tensor products and identity transposes from a symbolic array expression."

ArrayName::usage = "ArrayName[a] gives the name of a symbolic array container: the first argument of VectorSymbol, MatrixSymbol or ArraySymbol, an atomic symbol itself, and None otherwise."

ArrayMap::usage = "ArrayMap[f, a] maps f over the deepest elements of an explicit array container, preserving SparseArray structure and repacking packed arrays where the result packs without coercion.\nArrayMap[f, a, level] maps at the given level, densifying a SparseArray when level is not its element level {-1} or {rank}. At element level a lazy container rebuilds and stays lazy where its head supplies a lazy-preserving rebuild; a head with no rebuild, such as a ParametricFunction, and a lazy container mapped off element level materialize through ArrayMaterialize, since a map that crosses index levels commutes with no rebuild of a grid or of branches. An unapplied Function gives a Function at every level, computed where f and the body are algebra and holding the map otherwise, so that f is called on values. An InterpolatingFunction whose remapped value grid stops being numeric leaves ArrayMap unevaluated. A deferred structural tree, whose leaves are all explicit, is activated and f is mapped over its elements; a leafless symbolic container applies f to the whole container at element level; otherwise ArrayMap is left unevaluated."

ArrayReplaceAll::usage = "ArrayReplaceAll[a, rules] applies rules to an array container: for a lazy container the whole expression is substituted at once, so substituting all parameters evaluates the array-valued function a single time, and a SparseArray or a QuantityArray that is its value keeps its head; a Function is the exception in form only, since its parameters are bound rather than free - a rule keyed on every parameter applies the Function, again a single whole-array evaluation, a rule keyed on only some of them curries and gives a Function of the parameters that are still free, and the remaining rules rewrite the free symbols of its body; the same bound-parameter treatment reaches an unapplied Function carried INSIDE an explicit container, such as the per-scalar expansion of a Function container or one element of it, which a plain ReplaceAll would rewrite into Function[0.5, ...]; for a SparseArray the rules map over the explicit values; for a NumericArray they go through the elements, held again in the same element type where it can hold them; a structured atom such as SymmetrizedArray or a wrapper container materializes first, since ReplaceAll does not penetrate such atoms; any other container uses ReplaceAll."

ArrayConjugate::usage = "ArrayConjugate[a] conjugates an array container, preserving SparseArray, packed and NumericArray containers, keeping a lazy container lazy where its head supplies a lazy-preserving rebuild and materializing it where it does not, and keeping symbolic containers in unevaluated form."


ArrayContractNative::dims = "the definition of ArrayContractNative for `1` gave a result with dimensions `2` where the contraction has dimensions `3`; the result is discarded and the materialized operands are contracted."

ArrayContractNative::failed = "the definition of ArrayContractNative for `1` gave `2`; the materialized operands are contracted."

ArrayContract::dims = "levels `1` have different dimensions `2` and do not contract together."

ArrayContract::operands = "`1` is a list of array containers: a List argument is one array, whose own levels the pairs number, and a set of operands to contract against each other is spelled Inactive[TensorProduct][a1, a2, ...], over whose concatenated levels the pairs run."


(* The lazy-preserving structural rebuild is per head and lives in the registry
   of Lazy.wl: lazyStructuralOp rebuilds where the head supplies one and
   materializes where it does not.  Flatten, reshape and transpose in Vector.wl
   go through the same entry point. *)


ArrayName[t_Symbol ? AtomQ] := t

(* The symbolic array heads are spelled out rather than spliced from the
   symbolicArrayHead alias in Classification.wl: an assignment evaluates its
   left-hand side, so an alias there would silently freeze into a pattern that
   can never match if this file ever loaded first. *)
ArrayName[(VectorSymbol | MatrixSymbol | ArraySymbol)[s_, ___]] := s

ArrayName[___] := None


(* setDimensions lives in Shape.wl: re-registering an atomic symbol is a shape
   operation on its $Assumptions entry. *)

(* === parts ===

   An index acts on the first level that no index before it has settled, as in
   Part: a position drops its level, and All, a Span or a list of positions keeps
   it and hands the next index the level after.  An array takes all its indices
   in one call of Part, which is what counts the levels. *)

keptIndexQ[i_] := MatchQ[i, All | _Span | _List]

ArrayPart[a_, {}] := a

(* Past the levels of a list the part is one of its elements. *)
ArrayPart[a_List, is : {__}] := With[{own = Take[is, ArrayDepth[a]], inner = Drop[is, ArrayDepth[a]]},
    Map[ArrayPart[#, inner] &, Part[a, ##] & @@ own, {Count[own, _ ? keptIndexQ]}]
] /; Length[is] > ArrayDepth[a] && Length[is] <= ArrayRank[a]

ArrayPart[a : _List | _SparseArray, is : {__}] := Part[a, ##] & @@ is

(* Part on an inert lazy form reaches the expression TREE, not the array:
   ifn[t][[1]] gives t, a Piecewise indexes its own branch list, and an
   unapplied Function hands back its parameter symbol.  A lazy container is
   therefore expanded per scalar first, and the part is taken of that explicit
   array of scalar lazy expressions.

   Part on a structural tree reaches the expression TREE for the same reason:
   the first part of Inactive[TensorContract][inner, c] is inner, and the first
   part of Inactive[TensorProduct][a, b] is a, which even has the right SHAPE -
   so the wrong value is silent.  A DEFERRED tree therefore materializes first,
   exactly as a lazy container does.  A tree that carries a symbolic container
   has no materialization and no structural slice rule here, so no clause takes
   it and ArrayPart is left unevaluated rather than handing back an operand of
   the node. *)
ArrayPart[a_ ? ArrayLazyQ, is : {__}] := With[{data = ArrayMaterialize[a]},
    ArrayPart[data, is] /; arrayDataQ[data]
]

(* An explicit container answers Part as the array it is, with these exceptions,
   whose part is the one of their materialized data.  A row of a Tabular is a
   TabularRow, an element of an EventSeries is a time beside a value, a
   DataStructure takes one position and nothing else, and Part on a member of the
   SymbolicIdentityArray family reaches the arguments of its expression, which are
   a specification and no elements.  Of a SymmetrizedArray Part takes a position
   and All: a Span or a list is answered for another level, or by a list of
   SymmetrizedArrays.  No positions at all are declined over any structured array. *)

partOnDataQ[_Tabular, is_] := ! keptIndexQ[First[is]] && AllTrue[Rest[is], keptIndexQ]

partOnDataQ[_EventSeries, is_] := ! AllTrue[is, keptIndexQ]

partOnDataQ[_DataStructure, is_] := ! MatchQ[is, {_Integer}]

partOnDataQ[_SymbolicIdentityArray | _SymbolicDeltaProductArray | _SymbolicZerosArray | _SymbolicOnesArray, _] := True

partOnDataQ[_SymmetrizedArray, is_] := ! AllTrue[is, IntegerQ[#] || # === All &]

partOnDataQ[a_, is_] := MemberQ[is, {}] && structuredArrayQ[a]

ArrayPart[a_ ? outsideContainerQ, is : {__}] := With[{data = containerData[a]}, ArrayPart[data, is] /; arrayDataQ[data]]

ArrayPart[a_ ? arrayDataQ, is : {__}] := With[{data = If[partOnDataQ[a, is], ArrayMaterialize[a], a]}, Part[data, ##] & @@ is]

(* A symbolic array is sliced by its name.  The name takes one application for
   each index that is not All, with an empty one before it for every level kept
   in front, so the name of a slice reads as the slice does: "T"[][2] is the
   second position of the second level of T.  A position drops a dimension, and a
   Span or a list of positions leaves the number it selects.

   The dimensions are settled for every index before anything is built, because a
   symbol registered in $Assumptions is sliced by registering its dimensions
   again: a specification with an index too many, a position that is not there or
   a Span whose length does not follow from the dimensions leaves the call and
   the registration as they are. *)

ArrayPart[a_ ? ArraySymbolicQ, is : {__}] := With[{slices = symbolicSlices[ArrayDimensions[a], is]},
    symbolicPart[a, slices] /; ListQ[slices] && (! AtomQ[a] || AllTrue[Catenate[slices[[All, 3]]], IntegerQ])
] /; ! structuralNodeQ[a]

(* one {index, number of levels kept before it, dimensions after it} for each
   index that is not All *)
symbolicSlices[dims_List, is_List] := Module[{after = dims, kept = 0, slices = {}, extent},
    Do[
        If[ kept >= Length[after], Return[Missing["NoSuchPart"], Module]];
        extent = partExtent[after[[kept + 1]], i];
        If[ MissingQ[extent], Return[extent, Module]];
        after = If[extent === None, Delete[after, kept + 1], ReplacePart[after, kept + 1 -> extent]];
        If[ i =!= All, AppendTo[slices, {i, kept, after}]];
        If[ extent =!= None, kept++],
        {i, is}
    ];
    slices
]

symbolicSlices[___] := Missing["NoSuchPart"]

(* the dimension an index leaves of a level, None where it drops the level *)
partExtent[n_, All] := n

partExtent[n_Integer, i : _Integer | _Span | _List] := Replace[
    Quiet[Part[Range[n], i]],
    {_Integer -> None, positions_List :> Length[positions], _ -> Missing["NoSuchPart"]}
]

partExtent[_, positions_List] := Length[positions]

partExtent[_, Span[i_Integer ? Positive, j_Integer ? Positive, step___Integer ? Positive]] /; i <= j + 1 :=
    Length[Range[i, j, step]]

partExtent[_, _Span] := Missing["NoSuchPart"]

partExtent[_, _] := None

symbolicPart[a_, {}] := a

symbolicPart[_, {___, {_, _, dims_}}] /; MemberQ[dims, 0] := ConstantArray[0, dims]

symbolicPart[s_Symbol, {___, {_, _, dims_}}] := setDimensions[s, dims]

symbolicPart[a_, slices_] := Fold[symbolicSlice, a, slices]

symbolicSlice[HoldPattern[VectorSymbol[s_, _, dom___]], {i_, kept_, dims_}] := symbolicArray[Nest[#[] &, s, kept][i], dims, dom]

symbolicSlice[(MatrixSymbol | ArraySymbol)[s_, _, dom_ : Reals, ___], {i_, kept_, dims_}] :=
    symbolicArray[Nest[#[] &, s, kept][i], dims, dom]

symbolicArray[name_, dims_, dom___] := Switch[Length[dims], 1, VectorSymbol, 2, MatrixSymbol, _, ArraySymbol][name, dims, dom]


(* === transposition ===

   A permutation has four spellings (permutationLevels in Shape.wl), and two
   kinds of container are asked with one of them, the list of all the levels,
   whichever the call has.  Transpose leaves a NumericArray standing beside
   Cycles, and a package that transposes its own container should have one form
   to define.  A permutation that moves nothing is not asked for. *)
ArrayTranspose[t : _NumericArray | _ ? outsideContainerQ, perm_] := With[{levels = permutationLevels[perm, ArrayRank[t]], identity = Range[ArrayRank[t]]},
    Which[ZeroArrayQ[t], {}, levels === identity, t, True, ArrayTranspose[t, levels]] /; levels =!= perm || levels === identity
]

(* m <-> n as the Cycles it stands for, which is the form a symbolic container
   keeps.  A level exchanged with itself is not a cycle, and moves nothing. *)
permutationCycles[m_ <-> m_] := Cycles[{}]

permutationCycles[m_ <-> n_] := Cycles[{{m, n}}]

permutationCycles[perm_] := perm

ArrayTranspose[t_ ? outsideContainerQ, perm_] := With[{data = containerData[t]}, ArrayTranspose[data, perm] /; arrayDataQ[data]]

(* QuantityArray transposes natively and keeps its wrapper on the generic
   clause; the remaining wrappers have no native Transpose and materialize. *)
ArrayTranspose[t_ ? opaqueWrapperQ, perm_] := ArrayTranspose[ArrayMaterialize[t], perm]

(* A permutation list that repeats a level takes the diagonal over the levels it
   merges.  Transpose takes down the kernel doing that to a SparseArray when no
   entry it stores lies on the diagonal - Transpose[SparseArray[{{1, 2} -> 3.,
   {2, 1} -> 4.}], {1, 1}], and a SparseArray whose background fills the
   diagonal alike - so the diagonal of a SparseArray is read off its stored
   entries instead: an entry survives where its indices agree across every
   group of merged levels and lands at the index the group shares, and the
   background stays the background.  The levels past the end of a short
   permutation follow the permuted ones in order, as Transpose places them.  A
   permutation merging levels of unequal length is left to Transpose, which
   declines it with Transpose::diagnl and does not reach the diagonal. *)
sparseDiagonalQ[s_SparseArray, perm_] := MatchQ[perm, {__Integer}] && ! DuplicateFreeQ[perm] &&
    Length[perm] <= ArrayDepth[s] && Union[perm] === Range[Max[perm]] &&
    AllTrue[Values[PositionIndex[sparseDiagonalTarget[s, perm]]], SameQ @@ Dimensions[s][[#]] &]

sparseDiagonalTarget[s_SparseArray, perm_List] := Join[perm, Max[perm] + Range[ArrayDepth[s] - Length[perm]]]

sparseDiagonal[s_SparseArray, perm_List] := Module[{target, first, positions, keep},
    target = sparseDiagonalTarget[s, perm];
    first = Lookup[First /@ PositionIndex[target], Range[Max[target]]];
    positions = s["NonzeroPositions"];
    keep = If[ positions === {},
        {},
        Pick[Range[Length[positions]], Unitize[Total[Abs[positions - positions[[All, first[[target]]]]], {2}]], 0]
    ];
    SparseArray[
        If[keep === {}, {}, positions[[keep, first]] -> s["NonzeroValues"][[keep]]],
        Dimensions[s][[first]],
        s["Background"]
    ]
]

ArrayTranspose[s_SparseArray, perm_List] /; sparseDiagonalQ[s, perm] :=
    If[ZeroArrayQ[s], {}, SimplifyArray[sparseDiagonal[s, perm]]]

(* Nor does Transpose survive the diagonal of a SymmetrizedArray. *)
ArrayTranspose[a_SymmetrizedArray, perm : {__Integer}] := ArrayTranspose[SparseArray[a], perm] /; ! DuplicateFreeQ[perm]

(* Transpose leaves a QuantityArray standing where the permutation merges levels.
   The diagonal is taken of its magnitudes, and of its elements where the levels
   have units of their own. *)
ArrayTranspose[q_QuantityArray, perm : {__Integer}] := With[{unit = operandUnit[q]},
    With[{diagonal = ArrayTranspose[If[ListQ[unit], Normal[q], QuantityMagnitude[q]], perm]},
        If[ArrayQ[diagonal], If[ListQ[unit], QuantityArray[diagonal], QuantityArray[diagonal, unit]], Transpose[q, perm]]
    ]
] /; ! DuplicateFreeQ[perm]

(* Nested transposes are one: a level goes where the second permutation takes
   the place the first one puts it at. *)
ArrayTranspose[(Verbatim[Transpose] | Inactive[Transpose])[t_, perm1_ : {2, 1}], perm2_] := With[{product = composedPermutation[perm1, perm2, t]},
    ArrayTranspose[t, product] /; ListQ[product]
]

(* Lists and Cycles multiply as permutations of whatever levels there are.  A
   rotation and a diagonal turn on how many that is, so beside one of them the
   product is formed level by level, and an array whose shape is not known keeps
   its transposes nested. *)
composedPermutation[perm1_, perm2_, t_] := Module[{inner = permutationCycles[perm1], outer = permutationCycles[perm2], rank},
    If[ AllTrue[{inner, outer}, PermutationListQ[#] || PermutationCyclesQ[#] &],
        Return[PermutationList[PermutationProduct[inner, outer]], Module]
    ];
    rank = ArrayRank[t];
    inner = permutationLevels[inner, rank];
    If[ rank === 0 || ! levelsQ[inner, rank], Return[None, Module]];
    outer = permutationLevels[outer, Max[inner]];
    If[levelsQ[outer, Max[inner]], outer[[inner]], None]
]

levelsQ[levels_, rank_] := ListQ[levels] && Length[levels] === rank && Union[levels] === Range[Max[levels]]

(* The value of a lazy container is transposed by the list of its levels, the one
   spelling a net layer takes besides, and by Transpose, which such a layer is
   built from.  A diagonal is left to ArrayTranspose, for the value may be a
   SparseArray. *)
ArrayTranspose[a_ ? lazyContainerQ, perm_] := With[{levels = permutationLevels[perm, ArrayRank[a]]},
    Which[
        levels === Range[ArrayRank[a]] || oneElementDimensionsQ[ArrayDimensions[a]] && permutationQ[levels, ArrayRank[a]], a,
        MatchQ[levels, {__Integer}] && ! DuplicateFreeQ[levels], lazyStructuralOp[ArrayTranspose[#, levels] &, a],
        True, lazyStructuralOp[Transpose[#, levels] &, a]
    ]
]

(* An array of one element, whose transposes are not left to the kernel. *)
ArrayTranspose[t_ ? oneElementQ, perm_] := With[{rank = Length[Dimensions[t]]},
    With[{levels = permutationLevels[perm, rank]}, oneElement[t, Max[levels]] /; levelsQ[levels, rank]]
]

(* Every other array.  A rule with a condition is tried in the order of the
   definitions, so this one is the last.  A symbolic array of one element is returned
   as it is too, for the kernel would transpose its value. *)
ArrayTranspose[t_, perm_] := With[{dims = ArrayDimensions[t]},
    Which[
        MemberQ[dims, 0], {},
        ! ListQ[t] && oneElementDimensionsQ[dims] && permutationQ[perm, Length[dims]], t,
        True, SimplifyArray @ Transpose[t, permutationCycles[perm]]
    ]
] /; ! outsideContainerQ[t]


(* === the mixing point ===

   An operand SET is spelled Inactive[TensorProduct][a1, a2, ...] and a List is
   ONE array: the pairs of a node number the levels of its operands
   concatenated, while the pairs of a List number that one array's own levels,
   so a plain nested-List matrix contracts exactly as its SparseArray form does.
   One spelling used to carry both readings, told apart by whether every element
   of the list was itself a List, which read an operand set of plain nested
   Lists as a single array and answered a different question - silently, and in
   a container that looked right.  A node head has one reading, and the list of
   containers is declined below rather than answered.

   The node is also the one place in the paclet where containers of DIFFERENT
   kinds meet, so it dispatches on the tier join of its operands (arrayTierJoin
   in Types.wl) rather than on whichever operand's form happens to survive
   TensorContract.  Two of the three joins contract through the node as it
   stands: with every operand explicit the contraction computes through it, and
   with at least one symbolic operand the whole node is a symbolic container,
   lazy operands included.

   A LAZY join is the case the node cannot express - an Inactive[TensorProduct]
   carrying a lazy operand and no symbolic one is not a container at all, since
   admitting one would make classification evaluate a lazy leaf - so it is
   lowered to a UNARY operation on the lazy operand and goes through the head's
   lazy-preserving rebuild, exactly as ArrayTranspose and ArrayConjugate do: the
   explicit operands are contracted against the value grid of an
   InterpolatingFunction, the branch values of a Piecewise or the body of a
   Function, and the result stays lazy.  That lowering needs exactly ONE lazy
   operand; with several, and with a contraction that leaves no array at all,
   every lazy operand is expanded per scalar and the contraction is explicit -
   the materialize-then-operate fallback every structural op has, taken over the
   whole operand set at once rather than one operand at a time. *)

lazyOperandPosition[arrays_List] := SelectFirst[Range[Length[arrays]], lazyContainerQ[arrays[[#]]] &]

lazyOperandCount[arrays_List] := Count[arrays, _ ? lazyContainerQ]

(* Each contracted level is dropped from the tensor product, so the rank of the
   result is arithmetic on the operand ranks and needs no probe of the node. *)
contractedRank[arrays_List, c_] := Total[Map[ArrayRank, arrays]] - Length[Flatten[c]]

(* Every lazy operand replaced by its per-scalar expansion, which is an explicit
   array of scalar expressions that substitute to the right values. *)
expandedOperands[arrays_List] := Replace[arrays, a_ ? lazyContainerQ :> ArrayMaterialize[a], {1}]

(* === contracting a delta product without building it ===

   A SymbolicDeltaProductArray is 1 where the indices of each of its groups agree
   and 0 elsewhere, an index in no group being unconstrained; a
   SymbolicIdentityArray is the delta product pairing each index with its
   counterpart in the second half, and a SymbolicOnesArray the delta product
   with no groups at all.  None of them is ArrayQ, so the clause below would hand
   one to ArrayMaterialize and contract the full dense array: 2^k entries for a
   k-way delta over two-valued indices, of which two are nonzero, which is the
   shape a tensor network's binarized hyperedge takes.

   A delta is contracted by identifying indices instead.  The slots each delta
   group ties together and the slots each contraction group ties together are
   merged into classes, each class becomes one index, and only the operands that
   are not deltas are contracted, over those indices.  A class no such operand
   carries is a factor of its dimension where it is summed and an axis of ones
   where it is free; an operand carrying two slots of one class contributes its
   diagonal; and a class reaching several output positions puts the contracted
   values on the diagonal of those positions.  The result is a delta where every
   class is carried by deltas alone, a SparseArray where a diagonal carries
   values, and otherwise exactly what the remaining operands contract to - so no
   delta is ever expanded.  Anything outside that case - a class whose slots
   disagree in dimension, a delta whose groups name a slot it does not have or
   name one twice, an operand that is neither a List or SparseArray array nor a
   scalar, an operand with a dimension of 0 - is left to the clauses below,
   unchanged.

   It is the FIRST clause of contractJoin, ahead of the empty-operand
   short-circuit, and reads no dimension of an operand before packing it.  A
   node holding a delta has had every packed array in it unpacked by the
   evaluator (see deltaPartnerArray), and each clause reading the dimensions of
   an unpacked operand walks it, which on a state of 2^19 entries costs more
   than the contraction does.

   A delta may also be given INACTIVE, as Inactive[SymbolicDeltaProductArray]
   and the like, and is then the delta it activates to.  That spelling exists for
   the unpacking: the evaluator unpacks a packed array beside an active delta
   but not beside an inactive one, so a node that writes its deltas inactive
   reaches the contraction with its operands still packed, and the index layer's
   plans write theirs that way.  Where the delta route declines, the deltas are
   activated before any other clause sees them.

   A node with no delta takes the route too where a contraction group has three
   or more slots, which is a hyperedge that is summed.  TensorContract reduces a
   product by pairs and leaves such a group standing, and activating the product
   to contract it builds every entry of it: n^3 of them for the sum over i of
   u[i] v[i] w[i].  Read as a class the index is a batch index of the first two
   operands contracted and is summed against the last, which costs n.  One
   operand has no product to build, and its groups are left to TensorContract
   whatever their length. *)

$deltaHead = SymbolicDeltaProductArray | Inactive[SymbolicDeltaProductArray];

$identityHead = SymbolicIdentityArray | Inactive[SymbolicIdentityArray];

$onesHead = SymbolicOnesArray | Inactive[SymbolicOnesArray];

(* A delta's dimensions are extents: positive integers, or symbolic extents
   such as the d of SymbolicDeltaProductArray[{d, d, d}, {{1, 2, 3}}], which a
   symbolic set holds inert in its node.  The delta route itself computes over
   integer dimensions only. *)

deltaSlotGroups[($deltaHead)[dims : {__ ? arrayExtentQ}, groups : {{__Integer} ...}]] /;
        SubsetQ[Range[Length[dims]], Flatten[groups]] && DuplicateFreeQ[Flatten[groups]] :=
    groups

deltaSlotGroups[($identityHead)[dims : {__ ? arrayExtentQ}]] := Table[{i, Length[dims] + i}, {i, Length[dims]}]

deltaSlotGroups[($onesHead)[{__ ? arrayExtentQ}]] := {}

deltaSlotGroups[_] := Missing["NotADelta"]

deltaOperandQ[a_] := ListQ[deltaSlotGroups[a]]

deltaDimensions[($deltaHead)[dims_, _]] := dims

deltaDimensions[($identityHead)[dims_]] := Join[dims, dims]

deltaDimensions[($onesHead)[dims_]] := dims

inactiveDeltaQ[a_] := MatchQ[a, Inactive[SymbolicDeltaProductArray | SymbolicIdentityArray | SymbolicOnesArray][___]]

activeDelta[Inactive[h_][args___]] := h[args]

activeDelta[d_] := d

(* A delta may stand inside an operand too, under a transpose for one.  The
   functions of the kernel that ask an expression for its dimensions,
   TensorDimensions, TensorProduct and TensorContract, take down the kernel over
   an inactive one wherever in a node or a list it is, so none is left to them. *)
deltaWithinQ[_List | _SparseArray] := False

deltaWithinQ[a_] := deltaOperandQ[a] || AnyTrue[Replace[structuralNodeOperands[a], None -> {}], deltaWithinQ]

inactiveDeltaWithinQ[a_SparseArray] := inactiveDeltaWithinQ[a["ExplicitValues"]]

inactiveDeltaWithinQ[a_List] := ! Developer`PackedArrayQ[a] && ! FreeQ[a, Inactive] && AnyTrue[a, inactiveDeltaWithinQ]

inactiveDeltaWithinQ[a_] := inactiveDeltaQ[a] || AnyTrue[Replace[structuralNodeOperands[a], None -> {}], inactiveDeltaWithinQ]

activeDeltas[a_ ? inactiveDeltaQ] := activeDelta[a]

activeDeltas[a_] := If[inactiveDeltaWithinQ[a], Replace[a, {s_SparseArray :> ArrayMap[activeDeltas, s], h_[args___] :> h @@ Map[activeDeltas, {args}]}], a]

deltaPartnerQ[a : (_List | _SparseArray | _SymmetrizedArray)] := ArrayQ[a]

deltaPartnerQ[a_] := ! ArrayContainerQ[a] && ArrayRank[a] === 0

(* A SparseArray whose background is not zero is not sparse in anything the
   steps below read, its nonzero positions above all, so it goes in dense.  A
   List goes in packed: an expression holding a SymbolicDeltaProductArray, a
   SymbolicIdentityArray, a SymbolicOnesArray or a SymbolicZerosArray unpacks
   every packed array beside it when it evaluates, the node a delta arrives in
   among them, and packing it again costs a small part of what the steps below
   lose on an unpacked operand.  A SymmetrizedArray goes in as the SparseArray of
   its elements, since the steps below read stored entries and its symmetry has
   no counterpart in a contraction against other operands.  Any other array with
   a structure of its own, a SymmetricMatrix or a PermutationMatrix, goes in as
   its elements too, sparse where at least half of them are zeros.  A
   QuantityArray is not a partner: a set that is contracted has had its units
   lifted before it reaches here. *)
deltaPartnerArray[a_SparseArray] /; ! TrueQ[PossibleZeroQ[a["Background"]]] := Developer`ToPackedArray[Normal[a]]

deltaPartnerArray[a_SparseArray] := a

deltaPartnerArray[a_List] := Developer`ToPackedArray[a]

deltaPartnerArray[a_SymmetrizedArray] := SparseArray[a]

deltaPartnerArray[a_QuantityArray] := a

deltaPartnerArray[a_ ? ArrayQ] := With[{elements = SparseArray[a]},
    If[2 Length[elements["NonzeroValues"]] <= Times @@ Dimensions[a], elements, Developer`ToPackedArray[Normal[a]]]
]

deltaPartnerArray[a_] := a

(* Dimensions counts the arguments of any head, and answers {2} for the scalars
   Sqrt[2] and x + y, so a factor is told from an array before it is asked. *)
deltaPartnerDimensions[a_] := If[ArrayQ[a], Dimensions[a], {}]

(* The delta the deltas alone leave: the identity where the groups pair each
   index of the first half with its counterpart in the second, the all-ones array
   where there are no groups, and the delta product otherwise. *)
deltaArray[dims_List, groups_List] := With[{n = Quotient[Length[dims], 2]},
    Which[
        groups === {}, SymbolicOnesArray[dims],
        EvenQ[Length[dims]] && Take[dims, n] === Take[dims, -n] && Sort[groups] === Table[{i, n + i}, {i, n}],
            SymbolicIdentityArray[Take[dims, n]],
        True, SymbolicDeltaProductArray[dims, groups]
    ]
]

(* The levels of a, named by vars, laid out in the given order. *)
classAlign[a_, vars_List, order_List] := With[{perm = Lookup[First /@ PositionIndex[order], vars]},
    If[perm === Range[Length[perm]], a, permutedLevels[a, perm]]
]

(* An operand carrying two slots of one class contributes the diagonal over
   them, its levels folded onto the given targets: by Transpose for a List, and
   for a SparseArray by sparseDiagonal, which reads it off the stored entries
   where Transpose can take down the kernel. *)
classDiagonal[a_, target_List] /; DuplicateFreeQ[target] := a

classDiagonal[a_SparseArray, target_List] := sparseDiagonal[a, target]

classDiagonal[a_, target_List] := If[oneElementQ[a], oneElement[a, Max[target]], Transpose[a, target]]

(* The levels of an operand whose class nothing else needs are summed out
   before anything is paired, against a vector of ones, a sparse one where the
   operand is sparse so that the sum stays sparse. *)
classSumOut[{a_, vars_List}, keep_List, dimOf_] := Module[{stay, drop, m, summed},
    drop = Select[vars, ! MemberQ[keep, #] &];
    If[ drop === {}, Return[{a, vars}, Module]];
    stay = Select[vars, MemberQ[keep, #] &];
    m = Times @@ Lookup[dimOf, drop];
    summed = ArrayReshape[classAlign[a, vars, Join[stay, drop]], {Times @@ Lookup[dimOf, stay], m}] .
        If[MatchQ[a, _SparseArray], SparseArray[ConstantArray[1, m]], ConstantArray[1, m]];
    {If[stay === {}, First[summed], ArrayReshape[summed, Lookup[dimOf, stay]]], stay}
]

(* The operands that remain are contracted a pair at a time, the pair with the
   smallest result first.  A class the two share is SUMMED where nothing else
   needs it and is a BATCH index where the output or a third operand does, which
   is what a delta tying a slot of one operand to a slot of another and keeping
   a leg of its own leaves behind.  Read as the diagonal of the tensor product of
   the two, a batch index costs the product of their sizes; the pair is laid out
   instead as [batch, own, summed] against [batch, summed, own] and multiplied
   block by block, which costs what the result costs.  Where either operand is
   sparse the blocks are multiplied in one product with the block-diagonal
   SparseArray of the first operand, which keeps a sparse operand sparse.  Dense
   blocks are multiplied by a Dot each, unless a block is so small that the call
   would cost more than the arithmetic, or there is no summed index at all - an
   elementwise product, a scaling - and then a summed index at a time across
   every block at once.  MapThread and not Table runs the Dots: a Table of 250
   steps or more is compiled, and the operands sit in its body as constants. *)
classBlockDiagonal[x_] := Module[{s = SparseArray[x], nb, nx, ns, positions},
    {nb, nx, ns} = Dimensions[s];
    positions = s["NonzeroPositions"];
    If[ positions === {},
        SparseArray[{}, {nb nx, nb ns}],
        SparseArray[
            Transpose[{(positions[[All, 1]] - 1) nx + positions[[All, 2]], (positions[[All, 1]] - 1) ns + positions[[All, 3]]}] ->
                s["NonzeroValues"],
            {nb nx, nb ns}
        ]
    ]
]

classBatchedDot[x_, y_] := Module[{nb, nx, ns, ny},
    {nb, nx, ns} = Dimensions[x];
    ny = Last[Dimensions[y]];
    Which[
        nb === 1,
            ArrayReshape[First[x] . First[y], {1, nx, ny}],
        MatchQ[x, _SparseArray] || MatchQ[y, _SparseArray],
            ArrayReshape[classBlockDiagonal[x] . ArrayReshape[y, {nb ns, ny}], {nb, nx, ny}],
        ns === 1 || nx ns ny <= 128,
            Total[Table[x[[All, All, j]] Transpose[ConstantArray[y[[All, j, All]], nx], {2, 1, 3}], {j, ns}]],
        True,
            Developer`ToPackedArray[MapThread[Dot, {x, y}]]
    ]
]

classPairContract[{x_, vx_List}, {y_, vy_List}, keep_List, dimOf_] := Module[
    {shared, batch, summed, xown, yown, size, product, vars},
    shared = Select[vx, MemberQ[vy, #] &];
    batch = Select[shared, MemberQ[keep, #] &];
    summed = Select[shared, ! MemberQ[keep, #] &];
    xown = Select[vx, ! MemberQ[vy, #] &];
    yown = Select[vy, ! MemberQ[vx, #] &];
    size = Times @@ Lookup[dimOf, #] &;
    vars = Join[batch, xown, yown];
    (* Nothing summed and every class of one operand shared - an elementwise
       product, a scaling of rows or columns - is one Times: it threads the
       operand whose classes are all batch classes over the leading levels of the
       other, and keeps a packed operand packed and a sparse one sparse. *)
    If[ summed === {} && (xown === {} || yown === {}),
        Return[{classAlign[x, vx, Join[batch, xown]] * classAlign[y, vy, Join[batch, yown]], vars}, Module]
    ];
    product = classBatchedDot[
        ArrayReshape[classAlign[x, vx, Join[batch, xown, summed]], {size[batch], size[xown], size[summed]}],
        ArrayReshape[classAlign[y, vy, Join[batch, summed, yown]], {size[batch], size[summed], size[yown]}]
    ];
    {If[vars === {}, product[[1, 1, 1]], ArrayReshape[product, Lookup[dimOf, vars]]], vars}
]

(* The pair whose result is smallest among those sharing a class, a class being
   summed in it when no third operand and no output position needs it; with no
   class shared anywhere, the two smallest operands. *)
classPickPair[work_List, out_List, dimOf_] := Module[{counts, best = Missing[], bestSize = Infinity},
    counts = Counts[Catenate[work[[All, 2]]]];
    Do[
        With[{vi = work[[i, 2]], vj = work[[j, 2]]},
            If[ IntersectingQ[vi, vj],
                With[{size = Times @@ Lookup[dimOf,
                        Select[Union[vi, vj], MemberQ[out, #] || counts[#] > 2 || ! (MemberQ[vi, #] && MemberQ[vj, #]) &]]},
                    If[size < bestSize, bestSize = size; best = {i, j}]
                ]
            ]
        ],
        {i, Length[work] - 1}, {j, i + 1, Length[work]}
    ];
    If[MissingQ[best], Sort[Take[Ordering[Times @@ Lookup[dimOf, #] & /@ work[[All, 2]]], 2]], best]
]

(* Every class each remaining operand carries is either an output class or one
   another operand carries, which the summing-out establishes and every pair
   contraction keeps, so the operand left at the end carries the output classes
   and nothing else. *)
classContract[ops_List, out_List, dimOf_] := Module[{work, factor = 1, pair, rest, merged},
    work = Table[classSumOut[ops[[k]], Join[out, Catenate[Delete[ops, k][[All, 2]]]], dimOf], {k, Length[ops]}];
    factor = Times @@ Cases[work, {a_, {}} :> a];
    work = DeleteCases[work, {_, {}}];
    While[ Length[work] > 1,
        pair = classPickPair[work, out, dimOf];
        rest = Delete[work, List /@ pair];
        merged = classPairContract[work[[pair[[1]]]], work[[pair[[2]]]], Join[out, Catenate[rest[[All, 2]]]], dimOf];
        If[ merged[[2]] === {},
            factor = factor merged[[1]]; work = rest,
            work = Append[rest, merged]
        ]
    ];
    If[ work === {},
        factor,
        If[factor === 1, Identity, factor # &] @ classAlign[work[[1, 1]], work[[1, 2]], out]
    ]
]

(* The values over the output classes, put on the diagonal of the output
   positions each class reaches. *)
deltaEmbed[values_, slotOf_List, dims_List] := With[{s = SparseArray[values]},
    If[ s["NonzeroPositions"] === {},
        SparseArray[{}, dims],
        SparseArray[s["NonzeroPositions"][[All, slotOf]] -> s["NonzeroValues"], dims]
    ]
]

(* === units ===

   A contraction sums products of entries, so a unit multiplies out of it: the
   operands are contracted as their magnitudes, the packed data a QuantityArray
   stores, and the product of the units goes back on the result.

   The units multiply as expressions beside the magnitudes as they stand, which
   is the product the kernel forms for two QuantityArrays.  A product of
   QUANTITIES converts a unit into another it meets - an hour times a kilometer
   per second is 3600 kilometers - and measures a degree Celsius from absolute
   zero, and the magnitudes have been through neither.  Units that cancel leave
   no unit.  A mixed unit, feet and inches, counts its magnitudes in the first of
   its units, so that is the one that multiplies.  There is no rank-0
   QuantityArray: a number takes its unit as the entry of an array of one, and an
   expression, whose value may carry a unit of its own once it has one, inside a
   Quantity.

   A QuantityArray may carry a unit PER COLUMN, and then there is no single unit
   to lift: one such operand disables the lift for the whole set, and every
   QuantityArray goes in as the array of its elements, each carrying its own
   unit.  The elements and not the wrapper, because a contraction sums: a product
   of different units summed with a zero of another is no quantity, and the array
   of elements is what the contraction can take without adding across units it
   never pairs. *)

operandUnit[a_QuantityArray] := a["UnitBlock"]

operandUnit[_] := None

unitsOff[operands_List] := With[{units = Map[operandUnit, operands]},
    If[ MemberQ[units, _List],
        {Replace[operands, q_QuantityArray :> Normal[q], {1}], {}},
        {MapThread[If[#2 === None, #1, QuantityMagnitude[#1]] &, {operands, units}], DeleteCases[units, None]}
    ]
]

unitProduct[{unit_}, 1] := unit

unitProduct[units_List, degree_] := (Times @@ Replace[units, MixedUnit[{first_, ___}] :> first, {1}]) ^ degree

unitsOn[result_, {}, ___] := result

unitsOn[result_, units_List, degree_ : 1, rank_ : Automatic] := With[{unit = unitProduct[units, degree]},
    If[unit === 1, result, withUnit[contractedOnHost[result, rank], unit]]
]

withUnit[a_QuantityArray, unit_] := Quantity[1, unit] a

withUnit[a_, unit_] := Which[
    NumericQ[a], First[QuantityArray[{a}, unit]],
    ArrayDimensions[a] === {}, Quantity[a, unit],
    True, QuantityArray[a, unit]
]

classRouteQ[arrays_List, c_] :=
    AnyTrue[arrays, deltaOperandQ] || Length[arrays] > 1 && MatchQ[c, {___, {_, _, __}, ___}]

deltaContract[arrays_List, c_] /; ! classRouteQ[arrays, c] := Missing["NotApplicable"]

(* What a contraction does with its indices depends on the operands' shapes,
   which slots the deltas tie and the slot groups, and on nothing in the
   operands' entries: the classes, the class each output position reads, the
   classes each operand carries and the diagonal it contributes over them, the
   classes summed with no operand to carry them.  That analysis is most of the
   cost of a small contraction, and a contraction repeated over operands of the
   same shapes - a step of a tensor network, a prepared index plan - repeats it
   exactly, so it is kept per shape, in a cache that is emptied when it fills
   rather than allowed to grow. *)

$deltaStructureCache = <||>;

deltaStructure[key : {deltaQ_, operandDims_, deltaGroups_, c_}] := Lookup[
    $deltaStructureCache,
    Key[key],
    With[{structure = deltaStructureOf[deltaQ, operandDims, deltaGroups, c]},
        If[Length[$deltaStructureCache] >= 512, $deltaStructureCache = <||>];
        $deltaStructureCache[key] = structure
    ]
]

deltaStructureOf[deltaQ_List, operandDims_List, deltaGroups_List, c_] := Module[
    {ranks, offsets, dims, edges, classes, classOf, dimOf, free, outClasses, slotOf, groups, partnerSlots, covered},
    ranks = Length /@ operandDims;
    dims = Catenate[operandDims];
    If[ ! (MatchQ[c, {{__Integer ? Positive} ...}] && DuplicateFreeQ[Flatten[c]] && Max[Flatten[c], 0] <= Length[dims]) ||
            MemberQ[dims, 0],
        Return[Missing["NotApplicable"], Module]
    ];
    offsets = Most[Prepend[Accumulate[ranks], 0]];
    edges = Join[
        Catenate @ MapThread[
            Function[{offset, slotGroups}, Catenate[Partition[offset + #, 2, 1] & /@ slotGroups]],
            {Pick[offsets, deltaQ], deltaGroups}
        ],
        Catenate[Partition[#, 2, 1] & /@ c]
    ];
    classes = ConnectedComponents[Graph[Range[Length[dims]], UndirectedEdge @@@ edges]];
    If[ ! AllTrue[classes, SameQ @@ dims[[#]] &], Return[Missing["DimensionMismatch"], Module]];
    classOf = ConstantArray[0, Length[dims]];
    Do[classOf[[classes[[k]]]] = k, {k, Length[classes]}];
    dimOf = AssociationThread[Range[Length[classes]], dims[[classes[[All, 1]]]]];
    free = Complement[Range[Length[dims]], Flatten[c]];
    outClasses = DeleteDuplicates[classOf[[free]]];
    slotOf = Replace[classOf[[free]], Thread[outClasses -> Range[Length[outClasses]]], {1}];
    groups = Select[Values[PositionIndex[slotOf]], Length[#] > 1 &];
    (* per operand that is not a delta: its rank, the classes it carries once
       each, and the levels its diagonal over them folds onto *)
    partnerSlots = Map[
        Function[k,
            With[{slotClasses = classOf[[offsets[[k]] + Range[ranks[[k]]]]]},
                With[{distinct = DeleteDuplicates[slotClasses]},
                    {ranks[[k]], distinct, Replace[slotClasses, Thread[distinct -> Range[Length[distinct]]], {1}]}
                ]
            ]
        ],
        Flatten[Position[deltaQ, False, {1}]]
    ];
    covered = Union @@ Prepend[Cases[partnerSlots, {r_, distinct_, _} /; r > 0 :> distinct], {}];
    <|
        "DimOf" -> dimOf, "OutClasses" -> outClasses, "SlotOf" -> slotOf, "Groups" -> groups,
        "FreeDims" -> dims[[free]], "PartnerSlots" -> partnerSlots, "Covered" -> covered,
        "OnesClasses" -> Select[Range[Length[classes]], MemberQ[outClasses, #] && ! MemberQ[covered, #] &],
        "SummedFactor" -> Times @@ Lookup[dimOf, Select[Range[Length[classes]], ! MemberQ[covered, #] && ! MemberQ[outClasses, #] &]]
    |>
]

deltaContract[arrays_List, c_] := Module[
    {deltaQ, partners, operandDims, structure, dimOf, outClasses, covered, factor = 1, ops = {}, values},
    deltaQ = deltaOperandQ /@ arrays;
    (* the operands that are not deltas, packed, in a list that holds no delta
       and so keeps them packed *)
    partners = deltaPartnerArray /@ Pick[arrays, deltaQ, False];
    If[ ! AllTrue[partners, deltaPartnerQ], Return[Missing["NotApplicable"], Module]];
    operandDims = ReplacePart[
        ConstantArray[{}, Length[arrays]],
        Join[
            Thread[Flatten[Position[deltaQ, True, {1}]] -> Map[deltaDimensions, Pick[arrays, deltaQ]]],
            Thread[Flatten[Position[deltaQ, False, {1}]] -> Map[deltaPartnerDimensions, partners]]
        ]
    ];
    (* the classes are counted, compared and built over integer dimensions; a
       delta over a symbolic extent is left to the node that holds it inert *)
    If[ ! AllTrue[Catenate[operandDims], IntegerQ], Return[Missing["NotApplicable"], Module]];
    structure = deltaStructure[{deltaQ, operandDims, Map[deltaSlotGroups, Pick[arrays, deltaQ]], c}];
    If[ MissingQ[structure], Return[structure, Module]];
    dimOf = structure["DimOf"];
    outClasses = structure["OutClasses"];
    covered = structure["Covered"];

    (* every operand that is not a delta, its levels renamed to their classes *)
    MapThread[
        Function[{p, slots},
            If[ First[slots] === 0,
                factor = factor p,
                AppendTo[ops, {classDiagonal[p, slots[[3]]], slots[[2]]}]
            ]
        ],
        {partners, structure["PartnerSlots"]}
    ];
    partners = ops[[All, 1]];
    If[ ops =!= {}, ops = Join[ops, Map[{ConstantArray[1, dimOf[#]], {#}} &, structure["OnesClasses"]]]];
    factor = factor structure["SummedFactor"];

    If[ ops === {} && factor === 1 && structure["FreeDims"] =!= {},
        Return[deltaArray[structure["FreeDims"], structure["Groups"]], Module]
    ];
    values = Which[
        ops =!= {}, classContract[ops, outClasses, dimOf],
        outClasses === {}, 1,
        True, ConstantArray[1, Lookup[dimOf, outClasses]]
    ];
    If[ factor =!= 1, values = factor values];
    (* The container is the one the kernel's own arithmetic gives: an
       all-SparseArray set contracts to a SparseArray and an all-dense one to a
       dense array, and a mixed set follows Times where nothing is summed - a
       zero of the sparse operand is a zero of every product it is in - and Dot
       where something is. *)
    values = With[{sparse = MatchQ[#, _SparseArray] & /@ partners},
        Which[
            partners === {}, values,
            ListQ[values] && (And @@ sparse || Or @@ sparse && SubsetQ[outClasses, covered]), SparseArray[values],
            MatchQ[values, _SparseArray] && ! (And @@ sparse || Or @@ sparse && SubsetQ[outClasses, covered]), Normal[values],
            True, values
        ]
    ];
    If[structure["Groups"] === {}, values, deltaEmbed[values, structure["SlotOf"], structure["FreeDims"]]]
]


(* === the batch pair ===

   A tensor network contracts two operands at a step, and a step that keeps a
   label both operands carry - a batch index, which a diagonal-reduced circuit
   is full of - reaches here as a node of two dense operands and one delta per
   kept label: each delta ties one slot of either operand and carries the label
   on from its free slot, and every other group pairs one slot of each operand.
   That shape is one batched product.  Each operand is permuted to [batch, own,
   summed] and [batch, summed, other], reshaped to three levels, multiplied
   block by block and reshaped back.  The delta route below reads every delta
   and builds its classes on every call to arrive at that same layout, which
   for a node of a dozen binary batch labels costs more than the arithmetic;
   here the layout is worked out once per shape and kept, and a call costs a
   key, a lookup and the arithmetic.

   The kernel follows the blocks.  With nothing summed each block is an outer
   product, which a broadcast Times makes with no Dot per block, the operands
   expanded first when there are many short blocks; blocks of at most
   $batchBroadcastSize entries are one broadcast multiply summed over the
   shared level; larger blocks are one Dot each.  Every step is the operands'
   own arithmetic, so a packed pair stays packed and an exact one exact.  A
   SparseArray, a scalar factor, a delta of any other form and a group of any
   other shape take the delta route, whose container rule governs there. *)

$batchPairCache = <||>;

$batchBroadcastSize = 16;

batchDeltaQ[(Inactive[SymbolicDeltaProductArray] | SymbolicDeltaProductArray)[{n_Integer, n_Integer, n_Integer}, {{1, 2, 3}}]] :=
    Positive[n]

batchDeltaQ[_] := False

(* The shape of an operand as the layout reads it: a delta is itself, a dense
   array its dimensions, and anything else stops the route. *)
batchShape[d_ ? batchDeltaQ] := d

batchShape[a_List] := If[Developer`PackedArrayQ[a] || ArrayQ[a], Dimensions[a], None]

batchShape[_] := None

batchPairContract[arrays_List, c_] := Module[{shapes, layout},
    If[ Length[arrays] < 3 || ! AnyTrue[arrays, batchDeltaQ], Return[None, Module]];
    shapes = Map[batchShape, arrays];
    If[ MemberQ[shapes, None], Return[None, Module]];
    layout = Lookup[
        $batchPairCache,
        Key[{shapes, c}],
        With[{computed = batchPairLayout[shapes, c]},
            If[Length[$batchPairCache] >= 512, $batchPairCache = <||>];
            $batchPairCache[{shapes, c}] = computed
        ]
    ];
    If[layout === None, None, batchPairApply[layout, arrays]]
]

(* Slots are numbered across the node as ArrayContract numbers them, and the
   layout is None unless every group has the batch pair's shape: a delta's two
   tied slots on the two operands, one on each, and every other group one slot
   of each operand, with every extent matching and none of them zero.  The
   result's levels are the free slots in node order, which with the deltas
   first is [batch, own, other] already; any other order is one transpose. *)
batchPairLayout[shapes_List, c_] := Module[
    {partners, deltas, ranks, offsets, total, owner, local, dimOf, ties, summedPairs, a, b,
        batchA, batchB, batchDims, ownA, otherB, summedA, summedB, free, kernelIndex, final,
        orderA, orderB, nb, na, ns, nf, kernel},
    If[ ! MatchQ[c, {{__Integer ? Positive} ...}] || ! DuplicateFreeQ[Flatten[c]], Return[None, Module]];
    partners = Flatten[Position[shapes, _List, {1}, Heads -> False]];
    deltas = Complement[Range[Length[shapes]], partners];
    If[ Length[partners] =!= 2, Return[None, Module]];
    {a, b} = partners;
    ranks = Map[If[ListQ[#], Length[#], 3] &, shapes];
    offsets = Most[Prepend[Accumulate[ranks], 0]];
    total = Total[ranks];
    If[ Max[Flatten[c], 0] > total, Return[None, Module]];
    owner = Catenate[MapIndexed[ConstantArray[First[#2], #1] &, ranks]];
    local = Catenate[Map[Range, ranks]];
    dimOf = Catenate[Map[If[ListQ[#], #, First[#]] &, shapes]];
    If[ MemberQ[dimOf, 0], Return[None, Module]];
    (* each delta's ties, keyed by delta, and the pairs that sum *)
    ties = AssociationMap[{} &, deltas];
    summedPairs = {};
    Do[
        Which[
            Length[g] =!= 2, Return[None, Module],
            MemberQ[deltas, owner[[g[[1]]]]] && MemberQ[partners, owner[[g[[2]]]]],
                ties[owner[[g[[1]]]]] = Append[ties[owner[[g[[1]]]]], g],
            MemberQ[deltas, owner[[g[[2]]]]] && MemberQ[partners, owner[[g[[1]]]]],
                ties[owner[[g[[2]]]]] = Append[ties[owner[[g[[2]]]]], Reverse[g]],
            Sort[owner[[g]]] === Sort[{a, b}],
                AppendTo[summedPairs, If[owner[[g[[1]]]] === a, g, Reverse[g]]],
            True, Return[None, Module]
        ],
        {g, c}
    ];
    (* a delta ties one slot of each operand and keeps one free *)
    If[ ! AllTrue[deltas, Function[k, Length[ties[k]] === 2 && Sort[owner[[ties[k][[All, 2]]]]] === Sort[{a, b}]]],
        Return[None, Module]
    ];
    batchA = Map[Function[k, local[[SelectFirst[ties[k][[All, 2]], owner[[#]] === a &]]]], deltas];
    batchB = Map[Function[k, local[[SelectFirst[ties[k][[All, 2]], owner[[#]] === b &]]]], deltas];
    batchDims = Map[Function[k, dimOf[[offsets[[k]] + 1]]], deltas];
    summedA = local[[summedPairs[[All, 1]]]];
    summedB = local[[summedPairs[[All, 2]]]];
    If[ dimOf[[offsets[[a]] + batchA]] =!= batchDims || dimOf[[offsets[[b]] + batchB]] =!= batchDims ||
            dimOf[[offsets[[a]] + summedA]] =!= dimOf[[offsets[[b]] + summedB]],
        Return[None, Module]
    ];
    ownA = Complement[Range[ranks[[a]]], batchA, summedA];
    otherB = Complement[Range[ranks[[b]]], batchB, summedB];
    (* the result's levels are the free slots in node order *)
    free = Complement[Range[total], Flatten[c]];
    kernelIndex = Map[
        Function[slot, With[{k = owner[[slot]]},
            Which[
                MemberQ[deltas, k], FirstPosition[deltas, k][[1]],
                k === a, Length[deltas] + FirstPosition[ownA, local[[slot]]][[1]],
                True, Length[deltas] + Length[ownA] + FirstPosition[otherB, local[[slot]]][[1]]
            ]
        ]],
        free
    ];
    If[ Sort[kernelIndex] =!= Range[Length[deltas] + Length[ownA] + Length[otherB]], Return[None, Module]];
    final = If[kernelIndex === Range[Length[kernelIndex]], None, Ordering[kernelIndex]];
    orderA = Join[batchA, ownA, summedA];
    orderB = Join[batchB, summedB, otherB];
    {nb, na, ns, nf} = Map[Times @@ # &, {batchDims, dimOf[[offsets[[a]] + ownA]], dimOf[[offsets[[a]] + summedA]], dimOf[[offsets[[b]] + otherB]]}];
    kernel = Which[ns === 1, batchOuter, na ns nf <= $batchBroadcastSize, batchBroadcast, True, batchDot];
    (* a list rather than an association: a call reads every field, and
       destructuring it once is the cheaper read at the sizes this route is for *)
    {
        a, b,
        If[orderA === Range[ranks[[a]]], None, Ordering[orderA]],
        If[orderB === Range[ranks[[b]]], None, Ordering[orderB]],
        If[kernel === batchOuter, {nb, na}, {nb, na, ns}],
        If[kernel === batchOuter, {nb, nf}, {nb, ns, nf}],
        kernel, na, nf,
        Join[batchDims, dimOf[[offsets[[a]] + ownA]], dimOf[[offsets[[b]] + otherB]]],
        final
    }
]

(* ArrayReshape copies packed data even when the shape already agrees. *)
batchReshape[t_, shape_] := If[Dimensions[t] === shape, t, ArrayReshape[t, shape]]

batchPairApply[{a_, b_, permA_, permB_, shapeA_, shapeB_, kernel_, na_, nf_, dims_, final_}, arrays_List] :=
    Module[{x = arrays[[a]], y = arrays[[b]], product},
        If[permA =!= None, x = permutedLevels[x, permA]];
        If[permB =!= None, y = permutedLevels[y, permB]];
        product = batchReshape[kernel[batchReshape[x, shapeA], batchReshape[y, shapeB], na, nf], dims];
        If[final === None, product, permutedLevels[product, final]]
    ]

batchDot[x_, y_, _, _] := Developer`ToPackedArray[MapThread[Dot, {x, y}]]

(* Row-wise outer products of x {nb, na} and y {nb, nf}.  A side with one entry
   per block scales the other's rows; past 4096 blocks of at most 16 entries the
   operands are expanded to the full shape first, one Times over the lot being
   cheaper than threading a short row over each block. *)
batchOuter[x_, y_, na_, nf_] := Which[
    na nf <= 16 && Length[x] >= 4096,
        Which[
            na === 1 && nf === 1, Flatten[x] * Flatten[y],
            na === 1, Transpose[ConstantArray[Flatten[x], nf]] * y,
            nf === 1, x * Transpose[ConstantArray[Flatten[y], na]],
            True, Transpose[ConstantArray[x, nf], {3, 1, 2}] * Transpose[ConstantArray[y, na], {2, 1, 3}]
        ],
    na === 1, Flatten[x] * y,
    nf === 1, x * Flatten[y],
    True, x * Transpose[ConstantArray[y, na], {2, 1, 3}]
]

(* x {nb, na, ns} and y {nb, ns, nf} broadcast to {nb, na, ns, nf} and summed
   over ns, which beats a Dot per block up to blocks of $batchBroadcastSize
   entries. *)
batchBroadcast[x_, y_, na_, nf_] := Total[
    Transpose[ConstantArray[x, nf], {4, 1, 2, 3}] * Transpose[ConstantArray[y, na], {2, 1, 3, 4}],
    {3}
]

(* Units are lifted off a set that is computed: every operand has its entries,
   every slot names a level once, and the levels of a group agree.  TensorContract
   has rules of its own for a QuantityArray, and they do not reach every set - a
   trace within one operand beside another that carries a unit comes back an
   expression in a removed symbol.  A lazy operand is contracted by its rebuild,
   which comes back here with its values in its place, and a set that stays inert
   keeps its units on its operands.  One operand with a unit per column has
   nothing to be paired with and keeps its wrapper. *)

contractComputesQ[arrays_, c_] := operandTierJoin[arrays] === "Explicit" && contractSlotsQ[arrays, c] &&
    With[{dims = Catenate[Map[ArrayDimensions, arrays]]},
        VectorQ[dims, IntegerQ] && AllTrue[c, SameQ @@ dims[[#]] &]
    ]

contractJoin[arrays_, c_] := With[{lifted = unitsOff[arrays]},
    unitsOn[contractJoin[First[lifted], c], Last[lifted], 1, contractedRank[arrays, c]]
] /; MemberQ[arrays, _QuantityArray] && (Length[arrays] > 1 || ! ListQ[operandUnit[First[arrays]]]) && contractComputesQ[arrays, c]

contractJoin[arrays_, c_] := With[{r = batchPairContract[arrays, c]}, r /; r =!= None]

contractJoin[arrays_, c_] := With[{r = deltaContract[arrays, c]}, r /; ! MissingQ[r]]

(* === the contraction of a container of another package ===

   An operand of a node is a part of an argument of ArrayContract, where no
   definition attached to its head is found, so a container that computes for
   itself is asked through ArrayContractNative, which has the operands as its
   arguments and no rule of its own.  It is asked for the contraction and not for
   the node: a delta is an identity between indices and a group of slots is one
   index, and the classes deltaStructure merges them into are the indices of a
   sum of products, the form a library of tensors takes a contraction in.

   The remaining cases are put into that one form.  An index of the result that
   no operand carries, and a factor counting an index that was summed with none
   to carry it, are operands more: a vector of ones and a number.  An index the
   result carries at several levels is kept at the first of them and tied to the
   others by an array of zeros and ones, no larger than the result it is a
   diagonal of.  The indices are numbered as they appear, so that a contraction
   of one kind is always the same call.

   A definition declines by leaving the call as it is, which is what a rule whose
   condition fails does.  A result that is a failure, or that has not the
   dimensions of the contraction, is reported and not taken.  A package whose tensors
   have no rank 0 gives a full contraction as its container of one element, and
   that is taken as it stands: read out here, the number would be cut off from
   the computation that made it. *)

nativeContraction[arrays_List, c_] := Module[{deltaQ, dims, structure, result, call},
    deltaQ = Map[deltaOperandQ, arrays];
    dims = MapThread[If[#2, deltaDimensions[#1], ArrayDimensions[#1]] &, {arrays, deltaQ}];
    If[ ! AllTrue[Catenate[dims], IntegerQ], Return[Missing["NotApplicable"], Module]];
    structure = deltaStructure[{deltaQ, dims, Map[deltaSlotGroups, Pick[arrays, deltaQ]], c}];
    If[ MissingQ[structure], Return[structure, Module]];
    call = nativeCall[structure, Pick[arrays, deltaQ, False]];
    result = ArrayContractNative @@ call;
    Which[
        Head[result] === ArrayContractNative, Missing["Declined"],
        FailureQ[result], Message[ArrayContractNative::failed, First[call], result]; Missing["Failed"],
        nativeResultQ[result, structure["FreeDims"]], result,
        True, Message[ArrayContractNative::dims, First[call], ArrayDimensions[result], structure["FreeDims"]]; Missing["Dimensions"]
    ]
]

nativeResultQ[result_, dims_] := With[{given = ArrayDimensions[result]},
    given === dims || dims === {} && given === {1} && outsideContainerQ[result]
]

nativeCall[structure_, operands_List] := Module[{indices, out, carried, dimOf, next, extra = {}, order},
    dimOf = structure["DimOf"];
    indices = Map[#[[2, #[[3]]]] &, structure["PartnerSlots"]];
    out = structure["OutClasses"][[structure["SlotOf"]]];
    carried = structure["Covered"];
    next = Length[dimOf];
    Do[
        With[{class = out[[First[levels]]], others = next + Range[Length[levels] - 1]},
            next = next + Length[others];
            out[[Rest[levels]]] = others;
            AppendTo[extra, {Prepend[others, class], nativeDiagonal[dimOf[class], Length[levels]]}];
            carried = Append[carried, class]
        ],
        {levels, structure["Groups"]}
    ];
    extra = Join[
        extra,
        Map[{{#}, ConstantArray[1, dimOf[#]]} &, Complement[structure["OnesClasses"], carried]],
        If[structure["SummedFactor"] === 1, {}, {{{}, structure["SummedFactor"]}}]
    ];
    indices = Join[indices, extra[[All, 1]]];
    order = First /@ PositionIndex[DeleteDuplicates[Catenate[indices]]];
    Join[{Map[Lookup[order, #] &, indices] -> Lookup[order, out]}, operands, extra[[All, 2]]]
]

nativeDiagonal[n_, rank_] := Normal[SparseArray[Table[ConstantArray[i, rank] -> 1, {i, n}], ConstantArray[n, rank]]]

(* The value of a contraction as an array the kernel computes with.  A package
   gives it in any container.  Its own container of one element is read out as the
   scalar it stands for where the contraction leaves no index. *)
contractedOnHost[a : _List | _SparseArray, _] := a

contractedOnHost[a_ArrayObject ? ArrayObjectQ, rank_] := contractedOnHost[a["Data"], rank]

contractedOnHost[a_ ? outsideContainerQ, rank_] := Replace[containerData[a], {
    _Missing :> a,
    data_ ? arrayDataQ :> If[rank === 0, First[Flatten[Normal[data]]], ArrayComputable[data]]
}]

contractedOnHost[a_, _] := If[ArrayExplicitQ[a], ArrayComputable[a], a]

(* The set is contracted by its container where every operand has its elements.  A
   deferred tree beside it is computed first, having them only once it is.  A set
   with a lazy operand is contracted by the rebuild of that operand, over arrays,
   and one with a symbolic operand is not contracted at all: the node holds the
   container as a leaf, uncopied, and inactive, since TensorContract would
   decline it with a message once the symbols have values, where
   ArrayMaterialize contracts it.  A container that has no elements to give
   leaves an inert node too.  One container with nothing to contract is itself. *)

outsideContract[arrays_List, c_] := Module[{operands, result},
    If[AnyTrue[arrays, ZeroArrayQ], Return[{}, Module]];
    If[ c === {} && Length[arrays] === 1, Return[First[arrays], Module]];
    If[ operandTierJoin[arrays] === "Symbolic",
        operands = Replace[arrays, a_ /; ! outsideContainerQ[a] && ! nativeOperandQ[a, True] :> ArrayMaterialize[a], {1}];
        Return[If[c === {}, Inactive[TensorProduct] @@ operands, Inactive[TensorContract][Inactive[TensorProduct] @@ operands, c]], Module]
    ];
    operands = Replace[arrays, a_ ? deferredTreeQ :> deferredOperand[a], {1}];
    result = Which[
        MemberQ[operands, Missing["NotContracted"]], standingContraction[arrays, c],
        operandTierJoin[operands] === "Explicit" && AnyTrue[operands, outsideNativeQ], nativeContraction[operands, c],
        True, Missing["NotApplicable"]
    ];
    If[ ! MissingQ[result], Return[result, Module]];
    operands = Replace[operands, a_ ? outsideContainerQ :> containerData[a], {1}];
    If[MemberQ[operands, Missing["NoData"]], standingContraction[arrays, c], contractJoin[operands, c]]
]

(* the contraction as a node, which nothing evaluates *)
standingContraction[{a_}, c_] := Inactive[TensorContract][a, c]

standingContraction[arrays_List, c_] := Inactive[TensorContract][Inactive[TensorProduct] @@ arrays, c]

(* The set may hold a container in an ArrayObject handle, which is taken off
   first. *)
contractJoin[arrays_, c_] := With[{operands = Replace[arrays, o_ArrayObject ? ArrayObjectQ :> o["Data"], {1}]},
    outsideContract[operands, c] /; AnyTrue[operands, outsideContainerQ]
] /; ! MatchQ[arrays, {(_List | _SparseArray) ...}]

contractJoin[arrays_, c_] := contractJoin[Map[activeDeltas, arrays], c] /; AnyTrue[arrays, inactiveDeltaWithinQ]

(* === the nodes that TensorContract does not take ===

   TensorContract over an INACTIVE product contracts the operands against each
   other and never builds the product, so it is given every node it can take.
   Six kinds are left, which ArrayContract takes.

   A DELTA it reads as a scalar factor of the product.

   A LIST OF ARRAYS, symbolic or still to be computed, it reads with the levels of
   the elements and contracts without them.  It answers for other levels than the
   ones named, and for a level past those of the list it takes down the kernel.

   A group that is not a pair, a one-slot sum or a hyperedge, it declines.

   A group WITHIN a sparse or a structured operand, it takes of the array alone
   and not beside another: of a SparseArray of three or more levels it takes down
   the kernel where no entry the array stores lies on the diagonal, as none of
   LeviCivitaTensor[3] does, and of a SymmetrizedArray it does not come back for
   any levels but the symmetric ones.

   Three operands or more that contract to ONE ELEMENT in three levels or more, and an
   operand of one element with a group of its own, it may not survive transposing
   (oneElementQ in Shape.wl).

   A set with a QUANTITYARRAY it takes by rules that leave some products as lists of
   Quantity or of SparseArray, and that transpose what comes to one element.

   Of ONE structured array it takes pairs alone.  A one-slot sum over a
   SymmetricMatrix it answers with the trace, and two of them take down the
   kernel, so any other group is contracted over the elements. *)

ownContractionQ[arrays_List, c_] := ! MatchQ[c, {{_, _} ...}] || ! packedOperandsQ[arrays] && (
    AnyTrue[arrays, deltaWithinQ] || innerGroupQ[arrays, c] || AnyTrue[arrays, kernelLevelsQ] || oneElementSlots[arrays, c] =!= {} ||
        Length[arrays] > 1 && MemberQ[arrays, _QuantityArray]
)

(* Packed arrays hold numbers, and without three levels of dimension 1 between them
   nothing comes to one element in three levels: TensorContract takes any pairs. *)
packedOperandsQ[arrays_List] := AllTrue[arrays, Developer`PackedArrayQ] && Count[Map[Dimensions, arrays], 1, {2}] < 3

(* whether the kernel counts more levels in a list than the list has.  It does not
   survive the question where the list holds an inactive delta. *)
kernelLevelsQ[a_List] := ! Developer`PackedArrayQ[a] && ! ArrayQ[a, _, NumberQ] && (! FreeQ[a, Inactive] || Quiet[TensorRank[a]] =!= ArrayDepth[a])

kernelLevelsQ[_] := False

(* The last free slot of every array of one element, in three levels or more, that the
   groups tie three operands or more into.  Two operands leave their levels in order. *)
oneElementSlots[arrays_List, c_] := {} /; c === {} || Length[arrays] < 3

oneElementSlots[arrays_List, c_] := With[{dims = Map[levelDimensions, arrays]},
    If[ ! MatchQ[dims, {__List}] || Count[dims, 1, {2}] < 3 || ! slotsWithinQ[c, Total[Map[Length, dims]]],
        {},
        With[{all = Catenate[dims], owner = Catenate[MapIndexed[ConstantArray[First[#2], Length[#1]] &, dims]]},
            With[{free = Complement[Range[Length[all]], Flatten[c]]},
                Catenate @ Map[
                    Function[tied, With[{own = Select[free, MemberQ[tied, owner[[#]]] &]},
                        If[Length[tied] > 2 && oneElementDimensionsQ[all[[own]]], {Last[own]}, {}]
                    ]],
                    If[Count[all[[free]], 1] < 3, {}, tiedOperands[Length[arrays], Map[owner[[#]] &, c]]]
                ]
            ]
        ]
    ]
]

(* the operands that groups tie together, as lists of their numbers *)
tiedOperands[n_, ties_] := Fold[
    Function[{sets, tie}, With[{met = Select[sets, IntersectingQ[#, tie] &]}, Append[DeleteElements[sets, met], Union @@ met]]],
    Map[List, Range[n]],
    ties
]

innerOperandQ[a_] := If[ListQ[a], oneElementQ[a], ArrayQ[a]]

innerGroupQ[arrays_List, c_] := AnyTrue[arrays, innerOperandQ] && AnyTrue[innerGroups[arrays, c], Last[#] =!= {} &]

(* for every operand the slots before it and the groups that lie within it, none
   where it is an array that needs no such care *)
innerGroups[arrays_List, c_] := With[{ends = Accumulate[Prepend[Map[Length @* levelDimensions, arrays], 0]]},
    MapThread[
        Function[{a, from, to}, {from,
            If[innerOperandQ[a], Select[c, (Length[#] > 1 || oneElementQ[a]) && from < Min[#] && Max[#] <= to &], {}]
        }],
        {arrays, Most[ends], Rest[ends]}
    ]
]

(* ArrayDimensions, without its questions about a List that holds containers *)
levelDimensions[a : _List | _SparseArray] := Dimensions[a]

levelDimensions[a_] := ArrayDimensions[a]

(* A contraction node with its operands computed.  A product among the operands of
   a product is its operands. *)
nodeContraction[product : Inactive[TensorProduct][___], c_] := With[{operands = productOperands[product]},
    If[AnyTrue[operands, bareScalarQ], scaledContraction, productContraction][operands, c]
]

(* TensorContract does not know that a symbolic scalar has no slots.  Beside arrays
   it is a factor of what they contract to; beside symbols it stays in the node. *)
scaledContraction[operands_, c_] := With[{scalars = Select[operands, bareScalarQ], arrays = Select[operands, ! bareScalarQ[#] &]},
    If[ operandTierJoin[arrays] =!= "Explicit",
        productContraction[operands, c],
        Replace[productContraction[arrays, c], {
            HoldPattern[IgnoringInactive[(ArrayContract | TensorContract)[_, _]]] :> standingContraction[operands, c],
            contraction_ :> Inactive[TensorProduct] @@ Join[scalars, productOperands[contraction]]
        }]
    ]
]

productContraction[operands_, c_] :=
    If[ownContractionQ[operands, c] || unequalLevels[operands, c] =!= None, ArrayContract, TensorContract][Inactive[TensorProduct] @@ operands, c]

nodeContraction[t_, c_] := If[inactiveDeltaWithinQ[t], ArrayContract, arrayContraction][t, c]

(* A group over levels of dimension 1 takes these levels from an array and nothing else.
   Where there are three such levels or more it is not left to the kernel, in whose hands
   the array may come down to one element on the way (oneElementQ in Shape.wl). *)
arrayContraction[a : _List | _NumericArray | _QuantityArray, c_] := With[{gone = Catenate[Select[c, MatchQ[Dimensions[a][[#]], {1 ..}] &]]},
    With[{left = Delete[Dimensions[a], Map[List, gone]], groups = groupsWithout[c, gone], data = If[NumericArrayQ[a], Normal[a], a]},
        Which[
            left === {}, First[Flatten[data]],
            groups === {}, ArrayReshape[data, left],
            True, arrayContraction[ArrayReshape[data, left], groups]
        ]
    ] /; gone =!= {}
] /; Count[Dimensions[a], 1] > 2 && contractSlotsQ[{a}, c]

(* the groups that keep clear of some slots, counted without these *)
groupsWithout[c_, gone_] := Map[# - Count[gone, slot_ /; slot < #] &, Select[c, ! IntersectingQ[#, gone] &], {2}]

(* TensorContract takes a group that is not a pair of a List or a SparseArray alone:
   a structured array gives its elements, and over one that is still to come the
   contraction waits for it inactive. *)
arrayContraction[a_, c_] := Which[
    MatchQ[c, {{_, _} ...}], TensorContract[a, c],
    structuredArrayQ[a], TensorContract[deltaPartnerArray[a], c],
    ! ArrayQ[a] && TrueQ[contractSlotsQ[{a}, c]], Inactive[TensorContract][a, c],
    True, TensorContract[a, c]
]

(* an array of the kernel with a structure of its own, neither a List nor a
   SparseArray *)
structuredArrayQ[_List | _SparseArray] := False

structuredArrayQ[a_] := ArrayQ[a] && ! deltaOperandQ[a]

productOperands[Inactive[TensorProduct][args___]] := Catenate[Map[productOperands, {args}]]

productOperands[a_] := {a}

(* An operand with a dimension of 0 empties the whole contraction whatever the
   other operands are.  The short-circuit is taken HERE and not on the generic
   single-array clause at the foot of this section, which a node does not reach:
   guarded on the explicit branch alone, a node mixing a zero-dimension operand
   with a symbolic one comes back an inert TensorContract where every other tier
   gives {}. *)

contractJoin[arrays_, c_] := {} /; AnyTrue[arrays, ZeroArrayQ]

(* Arrays of the kernel are explicit, contract as they are and hold no scalar among
   them, so none of the clauses below has anything to do for a set of them. *)

contractJoin[arrays_, c_] := arraysContract[arrays, c] /; MatchQ[arrays, {(_List | _SparseArray) ..}] && AllTrue[arrays, ArrayQ]

(* A WRAPPER operand contracts its materialized data, which is what the
   single-operand clause at the foot of this section already does and for the
   same reason: TensorContract does not evaluate on a wrapper head.  Handing the
   wrapper straight to the tensor product damages more than the operand itself -
   the whole contraction comes back an inert node which satisfies
   ArrayContainerQ but which ArrayMaterialize cannot resolve either, so an
   all-explicit operand set produces something with no values.

   It has to run BEFORE the lazy clauses below, not after: with a lazy operand
   in the set the rebuild is handed an inner contraction that is not an array,
   declines, and the fallback expands the lazy operand per scalar - so a wrapper
   left wrapped here silently defeats the lazy lowering those clauses document,
   and a node carrying a NumericArray beside a lazy operand dropped out of the
   lazy tier where the same node carrying a SparseArray stayed in it.

   The operands that need it are exactly the explicit ones that are not ArrayQ.
   That is the property TensorContract itself turns on, checked head by head: a
   List, a SparseArray, a QuantityArray and a SymmetrizedArray all contract
   natively, and a NumericArray, a ByteArray, a Dataset and a Tabular do not.
   wrapperExplicitQ is the wrong test here - it does not hold for a NumericArray,
   which is the head that started this - and ArrayComputeNativeQ is wrong the
   other way, since it does not hold for a SymmetrizedArray, whose structure the
   clause at the foot of this section deliberately keeps on the native path.  An
   ArrayObject handle nested in a node is reached by the same test and by no
   UpValue, so it contracts the array it materializes to.

   A DEFERRED TREE operand takes the route too, and must: it is not ArrayQ, so
   TensorContract leaves the outer node inert, and its tier is Lazy with no
   registered head, so the several-lazy clause below matches on the tier, finds
   no lazy container to expand and re-emits the very call it was given - which,
   with the node as the entry point, is itself.  Materializing it here settles
   both, one pass before any tier clause runs.

   A DELTA is materialized here only in a set that has no lazy or symbolic
   operand and no other operand left to materialize, where the delta route has
   already declined it.  Beside a NumericArray it is kept while that operand is
   materialized, which is what the delta route declined the set for.  Beside a
   lazy operand it is kept, because the rebuild below hands the delta route the
   explicit set it was waiting for, the lazy operand's value grid in its place;
   beside a symbolic one it is kept because the whole set stays inert in its
   node.  Expanding it in any of these would build the dense array the delta
   route exists to avoid. *)

nativelyContractibleQ[a_] := ArrayQ[a] || (! ArrayExplicitQ[a] && ! deferredTreeQ[a])

nativeOperandQ[a_, keepDeltas_] := nativelyContractibleQ[a] || (TrueQ[keepDeltas] && deltaOperandQ[a])

deltaKeepingQ[arrays_List] := AnyTrue[arrays, deltaOperandQ] && AnyTrue[arrays, lazyContainerQ[#] || ArraySymbolicQ[#] &]

(* The set is contracted again only when materializing changed it: an operand
   that ArrayMaterialize hands back as it was - a delta over a symbolic extent in
   a set with nothing symbolic to hold it, say - would otherwise send the call
   round this clause for ever, and it goes on to the clauses below instead. *)

nativeOperands[arrays_List, keep_] := Replace[arrays, a_ /; ! nativeOperandQ[a, keep] :> ArrayMaterialize[a], {1}]

nativeOperands[arrays_List] := With[{native = nativeOperands[arrays, True]},
    If[native =!= arrays || deltaKeepingQ[arrays], native, nativeOperands[arrays, False]]
]

contractJoin[arrays_, c_] := With[{native = nativeOperands[arrays]},
    If[MemberQ[native, HoldPattern[ArrayMaterialize[_]]], standingContraction[arrays, c], contractJoin[native, c]] /; native =!= arrays
]

(* The tier is read over the CONTAINER operands only.  A node may carry a bare
   scalar factor - a scale is an operand of rank 0 - and arrayTierJoin answers
   Missing["NotAContainer"] for any set holding one, which would steer a node
   mixing a scalar with a lazy operand past both lazy clauses into the explicit
   branch, where TensorContract contracts the inert lazy form as an expression
   tree.  indexOperandTier in IndexExecute.wl reads a tier the same way and for
   the same reason. *)

operandTierJoin[arrays_List] := With[{containers = Select[arrays, ArrayContainerQ]},
    If[containers === {}, "Explicit", arrayTierJoin[containers]]
]

(* EXACTLY ONE lazy operand is the case the rebuild can express: the explicit
   operands are contracted against the value grid of an InterpolatingFunction,
   the branch values of a Piecewise or the body of a Function, and the result
   stays lazy.  The inner call is then an all-explicit contraction, so nothing
   recurses back into this clause.

   The result is NOT lifted back to the joined tier when the head has no rebuild
   and lazyStructuralOp materialized: the only lift available is the constant
   Function of Types.wl, whose parameter is a formal one that no operand
   mentions, so the container it builds is lazy in a VESTIGIAL parameter -
   binding the operand's own parameters then hands back a Function rather than
   the contracted array, and the head decides which of the two a caller gets.
   The materialized result is returned as it stands, which is the same
   collapse-to-explicit that ArrayTranspose and ArrayMap already report for a
   head with no rebuild, and the tier lattice allows: a result may be MORE
   specific than the join. *)

tierContract["Lazy", arrays_, c_] := With[{k = lazyOperandPosition[arrays]},
    lazyStructuralOp[
        contractJoin[ReplacePart[arrays, k -> #], c] &,
        Replace[slottedOperands[arrays, {k}], Hold[operands__] :> (ArrayContract[Inactive[TensorProduct][operands], c] &)],
        arrays[[k]]
    ]
] /; lazyOperandCount[arrays] === 1 && contractedRank[arrays, c] > 0

(* TWO OR MORE lazy operands have no single rebuild between them, and recursing
   through the rebuilds one operand at a time is a SILENT WRONG ANSWER rather
   than a fallback: the inner call returns a lazy container, every rebuild
   requires an array and declines it, and lazyStructuralOp then contracts the
   inert per-scalar expansion of the outer operand - closures, Indexed forms,
   nested Piecewise - arithmetically, producing a container of the right tier
   and shape whose values are not the contraction of anything.  Every lazy
   operand is expanded per scalar instead, and the ONE contraction that follows
   is over explicit arrays of scalar expressions, which substitute correctly
   (ArrayReplaceAll routes a carried bound form through the registry).  That
   contraction re-enters through the node, on a set whose tier has dropped to
   Explicit, so the recursion is one step deep.

   A contraction that leaves NO array - a full contraction to a scalar - takes
   the same route, for the mirror-image reason: there is no lazy container it
   could be, since every rebuild requires an array.  Left to the explicit branch
   it would be an inactive node carrying a lazy operand, which satisfies no
   classification predicate and which ArrayMaterialize cannot resolve either;
   the per-scalar expansion at least gives a scalar expression that substitutes
   to the right value. *)

tierContract["Lazy", arrays_, c_] := ArrayContract[Inactive[TensorProduct] @@ expandedOperands[arrays], c]

(* A symbolic operand makes the whole node a symbolic container, and the node it
   already is IS the answer: TensorContract leaves a node carrying a symbol
   inert, and SimplifyArray takes off the wrappers that an empty pair list or a
   one-operand node leaves behind.

   A node that TensorContract does not take is written with the inactive
   contraction instead.  The active one is inert only while a symbol stands in
   it: give the symbols values and it contracts at once, by its own rule.  Held
   inactive, the node waits for ArrayMaterialize, which contracts it here. *)

tierContract["Symbolic", arrays_, c_] := Inactive[TensorContract][Inactive[TensorProduct] @@ arrays, c] /; c =!= {} && ownContractionQ[arrays, c]

tierContract["Symbolic", arrays_, c_] := SimplifyArray[TensorContract[Inactive[TensorProduct] @@ arrays, c]]

contractJoin[arrays_, c_] := With[{tier = operandTierJoin[arrays]}, tierContract[tier, arrays, c] /; MatchQ[tier, "Lazy" | "Symbolic"]]

(* A BARE SCALAR among explicit operands is a factor, and it is multiplied in
   after the rest is contracted rather than carried into the product: it has no
   slot, so the contraction of the rest is the same specification, and the
   product of a packed array with a number stays packed where the activated
   tensor product of the two comes back unpacked.  A lazy or symbolic set has
   kept its scalars in the node above, where they are part of what stays inert. *)

bareScalarQ[_List | _SparseArray] := False

bareScalarQ[a_] := NumberQ[a] || (! ArrayContainerQ[a] && ArrayRank[a] === 0)

contractJoin[arrays_, c_] := With[{scalars = Select[arrays, bareScalarQ]},
    (Times @@ scalars) contractJoin[Select[arrays, ! bareScalarQ[#] &], c] /;
        scalars =!= {} && Length[scalars] < Length[arrays] && contractSlotsQ[arrays, c]
]

contractJoin[arrays_, c_] := arraysContract[arrays, c]

(* A ONE-OPERAND node has no product to keep out of, which is the whole reason
   the wrapper is worth carrying, so the operand is contracted bare.  Wrapping
   it costs on both counts the wrapper exists to save.  TensorContract takes an
   inactive product down a generic path where a bare operand takes the
   primitive's own, a thousandfold on a million packed reals - and that is the
   shape every sum and every trace the index layer lowers takes.  On a
   structured atom the wrapped form does more than cost: the generic path drives
   the atom's symmetry through a permutation that is not one and the kernel does
   not come back, for every index pair but the symmetric one, where the bare
   contraction carries the symmetry through and answers.

   The tier clauses come before it, because the one-operand case of a LAZY set is
   the rebuild and not this: a single lazy operand handed straight to
   TensorContract is contracted as an expression tree. *)

arraysContract[{a_}, c_] := deferredActivate[arrayContraction[a, c]]

(* A specification TensorContract cannot act on leaves the contraction standing
   over the node, and the product must not be built to discover that a second
   time: activating it materializes every element of the outer product - 40^4
   elements for a pair of 40x40 operands - to arrive back at the same inert
   contraction.  The slots are therefore read off the SPECIFICATION and not off
   what TensorContract returned, because a standing node also means a hyperedge
   over operands the delta route declines, which has no pairwise reduction and for
   which activating the product IS the contraction.

   What makes a specification actionable is what TensorContract's own lvrank and
   lvreps messages report: every slot names a level the operands have, and names
   it once. *)

contractSlotsQ[arrays_, c_] := slotsWithinQ[c, Total[Map[Length @* levelDimensions, arrays]]]

slotsWithinQ[c_, rank_] := MatchQ[c, {{__Integer ? Positive} ...}] && DuplicateFreeQ[Flatten[c]] && Max[Flatten[c], 0] <= rank

arraysContract[arrays_, c_] := If[ AnyTrue[arrays, kernelLevelsQ],
    slotsMessage[arrays, c];
    standingContraction[arrays, c],
    TensorContract[Inactive[TensorProduct] @@ arrays, c]
] /; ! contractSlotsQ[arrays, c]

(* What TensorContract says of such slots, asked of arrays of one element with the
   levels of the operands. *)
slotsMessage[arrays_, c_] := TensorContract[Inactive[TensorProduct] @@ Map[ConstantArray[0, ConstantArray[1, ArrayRank[#]]] &, arrays], c]

(* The groups that lie within a sparse or a structured operand, or within one of one
   element, are contracted on it first, and the slots after them move up. *)

arraysContract[arrays_, c_] := With[{inner = innerGroups[arrays, c]},
    With[{gone = Flatten[Map[Last, inner]]},
        contractJoin[
            MapThread[
                Function[{a, offset, groups}, If[groups === {}, a, contractJoin[{a}, groups - offset]]],
                {arrays, Map[First, inner], Map[Last, inner]}
            ],
            groupsWithout[c, gone]
        ] /; gone =!= {}
    ]
] /; AnyTrue[arrays, innerOperandQ]

(* Operands that groups tie together come out of TensorContract as one array with its
   levels put in order.  One of the free levels of an array of one element is given its
   slice twice, so that there are two elements to order, and the first of the two is
   taken from what comes out.  Nothing else about the contraction changes, the
   containers included. *)

arraysContract[arrays_, c_] := With[{slots = oneElementSlots[arrays, c]},
    With[{ends = Accumulate[Prepend[Map[Length @* levelDimensions, arrays], 0]]},
        levelParts[
            arraysContract[
                MapThread[Function[{a, from, to}, levelParts[a, Select[slots, from < # <= to &] - from, {1, 1}]], {arrays, Most[ends], Rest[ends]}],
                c
            ],
            Flatten[Position[Complement[Range[Last[ends]], Flatten[c]], Alternatives @@ slots]],
            {1}
        ]
    ] /; slots =!= {}
]

levelParts[a_, {}, _] := a

levelParts[a_, levels_, part_] := ArrayPart[a, ReplacePart[ConstantArray[All, ArrayRank[a]], Map[List, levels] -> part]]

(* The explicit contraction, and the reason the node is the spelling.
   TensorContract has an evaluation rule for an INACTIVE TensorProduct operand:
   it contracts the operands against each other and never builds the product.
   On two rank-3 operands of dimension 14 that is 1MB against 125MB, and on a
   pair of 600x600 SparseArrays it is the difference between a millisecond and
   an outer product of a thousand gigabytes.  The CONTAINERS come from the same
   fact - each pairwise contraction is the operands' own arithmetic, so
   SparseArray against SparseArray gives a SparseArray, packed against packed
   stays packed, exact stays exact, and a QuantityArray carries the product of
   the units - where building the product first flattens all of it.

   What TensorContract hands back is the RESIDUAL product, one factor per
   connected component of the contraction graph, and deferredActivate
   (Accessors.wl) finishes it: a contraction that consumes every slot of one
   operand leaves that operand a rank-0 factor, and TensorProduct[x, 0] is 0
   whatever the rank of x, so the scalars are taken out and multiplied back in
   before the product is activated.  That is the same repair-and-activate pass
   ArrayMaterialize applies to a deferred tree, shared rather than restated so
   that a contraction asked for here and one asked for through the tree cannot
   drift apart.

   Reaching it the other way, through ArrayMaterialize of an inactive
   TensorContract over the node, would not do: that clause is gated on
   deferredTreeQ, which asks every leaf for ArrayExplicitQ, so a node carrying a
   bare scalar factor comes back unevaluated instead of contracted, and the tree
   would be walked twice over. *)

arraysContract[arrays_, c_] := deferredActivate[TensorContract[Inactive[TensorProduct] @@ arrays, c]]

(* Levels are contracted together where they have one dimension.  TensorContract asks
   that of a single array.  Over a product it answers all the same, with the trace of
   the square that fits in an operand or with a Dot that does not evaluate, so it is
   asked here, before an operand is read.  The levels of a symbol given without
   dimensions are not known, and neither is where the slots after it point; an array
   with no elements has lost the dimensions after the first 0. *)

unequalLevels[arrays_List, c_] := If[equalPairsQ[Catenate[Map[levelDimensions, arrays]], c], None, unequalGroup[arrays, c]]

(* the common case at the cost of one comparison: pairs, of equal dimensions *)
equalPairsQ[dims_, c : {{_Integer, _Integer} ..}] := Min[c] > 0 && Max[c] <= Length[dims] && dims[[c[[All, 1]]]] === dims[[c[[All, 2]]]]

equalPairsQ[_, c_] := c === {}

unequalGroup[arrays_, c : {{__Integer ? Positive} ...}] := With[{dims = Catenate[Map[ArrayDimensions, arrays]]},
    With[{group = SelectFirst[c, Length[#] > 1 && Max[#] <= Length[dims] && ! SameQ @@ Select[dims[[#]], IntegerQ] &]},
        If[MissingQ[group] || MemberQ[dims, 0] || ! AllTrue[arrays, knownShapeQ], None, {group, dims[[group]]}]
    ]
]

unequalGroup[_, _] := None

knownShapeQ[a_] := With[{operands = structuralNodeOperands[a]},
    If[ListQ[operands], AllTrue[operands, knownShapeQ], ! ArraySymbolicQ[a] || ArrayDimensions[a] =!= {}]
]

SetAttributes[contractEqual, HoldRest]

contractEqual[arrays_, c_, contraction_] := With[{waits = c =!= {} && Length[arrays] > 1 && AnyTrue[arrays, innerLevelsQ]},
    With[{unequal = If[waits, unequalGroup, unequalLevels][arrays, c]},
        Which[
            unequal =!= None,
                Message[ArrayContract::dims, Sequence @@ unequal];
                standingContraction[arrays, c],
            waits,
                If[! slotsWithinQ[c, Total[Map[ArrayRank, arrays]]], slotsMessage[arrays, c]];
                standingContraction[arrays, c],
            True,
                contraction
        ]
    ]
]

ArrayContract[Inactive[TensorProduct][arrays__], c_] := contractEqual[{arrays}, c, contractJoin[{arrays}, c]]

(* A packed array is one array and nothing else. *)
ArrayContract[a_ ? Developer`PackedArrayQ, c_] := contractEqual[{a}, c, arrayContraction[a, c]] /; FreeQ[Dimensions[a], 0]

ArrayContract[a_QuantityArray, c_] := contractEqual[{a}, c, contractJoin[{a}, c]] /; contractComputesQ[{a}, c]

ArrayContract[a_ ? outsideContainerQ, c_] := contractEqual[{a}, c, contractJoin[{a}, c]]

(* A single lazy container is the one-operand case of the same rule: its tier
   join is its own tier, and TensorContract on an inert lazy form reaches the
   expression TREE rather than the array, so it goes through the rebuild too - or,
   for a full contraction to a scalar, through the per-scalar expansion, which is
   the same route the mixed rank-0 case takes and for the same reason: an inert
   lazy form handed to TensorContract is contracted as an expression tree. *)
ArrayContract[a_ ? lazyContainerQ, c_] := contractEqual[{a}, c, contractJoin[{a}, c]]

(* A bare delta contracts by identifying indices, as it does as an operand of a
   node, and so never reaches the materializing clause below. *)
ArrayContract[d_ ? deltaOperandQ, c_] := With[{r = deltaContract[{d}, c]}, r /; ! MissingQ[r]]

ArrayContract[a_ ? inactiveDeltaWithinQ, c_] := ArrayContract[activeDeltas[a], c]

(* TensorContract does not evaluate on the heads that are not ArrayQ, so they
   contract their materialized data instead of returning an inert wrapper.  This
   is the single-operand form of the rule the node applies to its operands
   above, and it is guarded the same way: wrapperExplicitQ alone missed a
   NumericArray, which contracted to an inert TensorContract that
   ArrayMaterialize could not resolve either, while its sibling operations
   (ArrayConjugate, ArrayMap, PadArray) all handle that head.  An operand that
   materializes to itself - a delta over a symbolic extent has no data to give -
   goes on to the clause below rather than round this one again. *)
ArrayContract[a_ ? ArrayExplicitQ, c_] /; ! ArrayQ[a] := With[{data = ArrayMaterialize[a]},
    ArrayContract[data, c] /; data =!= a
]

(* THE SINGLE ARRAY, and the refusal of the list that is not one.

   TensorContract preserves SymmetrizedArray structure natively (the contraction
   of a structured atom stays a SymmetrizedArray), so structured arrays
   deliberately stay on this native path.

   One operand set, one spelling: a List of containers is a set given where a
   List already means one array, and it is DECLINED here rather than answered.
   The single-array reading of such a list is a silent wrong answer, not a
   refusal: a list of two SparseArrays is ArrayQ, and reading it as one rank-3
   array gives a clean rank-1 SparseArray holding the values of a question
   nobody asked.

   The refusal is this clause's own business and not a clause of its own, so
   operandSetQ (Classification.wl) is evaluated ONCE per call: a separate
   refusing clause has to decline for the call to come back as written, and a
   declining clause leaves this one to ask the same question over again.  The
   two orderings agree: a List reaches here whatever operandSetQ says of it,
   since ArrayExplicitQ of a List IS ArrayQ, so the wrapper clause above cannot
   take one, and lazyContainerQ walks Head-wards to List and declines.

   The declined call comes back as written, which is the paclet's refusal
   protocol, and the same predicate keeps it from being read as an array: the
   node table in Classification.wl and the contraction shape in Shape.wl both
   ask it, so a refusal is not a container, has no tier and no shape, and no
   accessor re-derives the reading that was withheld. *)

ArrayContract[array_, c_] := With[{set = operandSetQ[array]},
    If[set, Message[ArrayContract::operands, array]];
    If[ZeroArrayQ[array], {}, contractEqual[{array}, c, SimplifyArray[arrayContraction[array, c]]]] /; ! set
]

(* Normal is the one converter that rewrites a declined call THROUGH the
   refusal: it densifies every operand to a plain List at every level, and the
   densified call is the legitimate single-array spelling, which answers - the
   withheld reading re-derived without a message.  The declined call therefore
   answers Normal itself: it is not an array, so it has no normal form, and it
   comes back as written with its operands still the containers they were.  The
   other converters need no such rule - N maps into a SparseArray without
   unwrapping it, so the operand list still names a set and still declines.
   HoldPattern is the same load-time hygiene as everywhere else in the paclet:
   an assignment evaluates the arguments of its left-hand side, and a bare
   declined call there is an argument-checked call on patterns. *)
ArrayContract /: Normal[declined : HoldPattern[ArrayContract[_ ? operandSetQ, _]], ___] := declined


SimplifyArray[a_] := Replace[a, {
    HoldPattern[IgnoringInactive[ArrayContract[t_, {}]]] :> SimplifyArray[t],
    (* A SINGLETON inactive product is its operand: Inactive carries no
       attributes, so this pattern means one operand there and the wrapper comes
       off.  Mapping instead would descend into the operand, which for a
       container means rebuilding it from its parts - a SparseArray comes back a
       list of sparse rows.  The ACTIVE spelling is the opposite case and needs
       the map: TensorProduct is Flat, so TensorProduct[t_] binds t to the whole
       product and the map is the recursion through its operands. *)
    HoldPattern[Inactive[TensorProduct][t_]] :> SimplifyArray[t],
    HoldPattern[TensorProduct[t_]] :> SimplifyArray /@ t,
    HoldPattern[IgnoringInactive[Transpose[t_, {} | Cycles[{}]]]] :> SimplifyArray[t],
    HoldPattern[IgnoringInactive[TensorContract[t_, c_]]] :> nodeContraction[SimplifyArray[t], c]
}]


(* ArrayMap preserves SparseArray structure when mapping at the element level
   ({-1} or {rank}) and densifies otherwise; packed arrays repack best-effort;
   NumericArray and structured arrays convert through Normal; lazy and symbolic
   containers are left unevaluated. *)

elementLevelQ[level_, rank_] := MatchQ[level, {-1} | {rank}]

(* A level is counted over the levels of the array.  Its elements may be
   expressions, whose own levels Map would count and go down into: {-1} is the
   level of the elements, a negative level counts back from it, and no level is
   deeper.  {1, 0} is a range that holds no level. *)
containerLevels[All, rank_] := {0, rank}

containerLevels[{level_ ? levelBoundQ}, rank_] := With[{at = levelFromTop[level, rank]}, If[0 <= at <= rank, {at}, {1, 0}]]

containerLevels[{from_ ? levelBoundQ, to_ ? levelBoundQ}, rank_] := With[{last = Min[levelFromTop[to, rank], rank]},
    If[last < 0, {1, 0}, {Max[levelFromTop[from, rank], 0], last}]
]

containerLevels[level_ ? levelBoundQ, rank_] := containerLevels[{1, level}, rank]

containerLevels[level_, _] := level

levelBoundQ[n_] := IntegerQ[n] || n === Infinity

levelFromTop[level_, rank_] := If[level < 0, rank + 1 + level, level]

ArrayMap[f_, a_SparseArray, level_ : {-1}] := If[ elementLevelQ[level, ArrayRank[a]],
    SparseArray[Thread[a["ExplicitPositions"] -> Map[f, a["ExplicitValues"]]], Dimensions[a], f[a["ImplicitValue"]]],
    Map[f, Normal[a], containerLevels[level, ArrayRank[a]]]
]

(* Repacking after a map uses only the plain, non-coercing form of
   Developer`ToPackedArray, so exact results such as {1/2, 1, 3/2} keep value
   parity with Map instead of being coerced to machine reals.  The elements of a
   packed array are numbers, with no levels inside.  A list that is no array, as
   one of rows of different lengths, has the levels Map counts, and one whose elements
   are arrays has its elements in them. *)
ArrayMap[f_, a_List, level_ : {-1}] := Which[
    Developer`PackedArrayQ[a], Developer`ToPackedArray[Map[f, a, level]],
    innerLevelsQ[a] && elementLevelQ[level, ArrayRank[a]], Map[ArrayMap[f, #] &, a, {ArrayDepth[a]}],
    ArrayQ[a], Map[f, a, containerLevels[level, ArrayDepth[a]]],
    True, Map[f, a, level]
]

(* Wrapper containers map over their materialized data, which for
   QuantityArray means the magnitudes (QuantityMagnitude route, never
   Normal), densifying like the NumericArray precedent below. *)
ArrayMap[f_, a_ ? wrapperExplicitQ, level_ : {-1}] := Map[f, ArrayMaterialize[a], containerLevels[level, ArrayRank[a]]]

ArrayMap[f_, a_ ? outsideContainerQ, level_ : {-1}] := With[{data = containerData[a]}, ArrayMap[f, data, level] /; arrayDataQ[data]]

ArrayMap[f_, a_ ? arrayDataQ, level_ : {-1}] := Map[f, Normal[a], containerLevels[level, ArrayRank[a]]]

(* A lazy container maps at element level through its head's lazy-preserving
   rebuild and stays lazy: the value grid of an InterpolatingFunction is
   remapped and reinterpolated, and the branch values of a Piecewise are mapped in
   place.  A head with no
   rebuild at all (ParametricFunction) materializes through ArrayMaterialize and
   maps the explicit array, at any level.  A rebuild that DECLINES - an
   InterpolatingFunction whose remapped grid values stop being numeric is no
   longer an InterpolatingFunction - leaves ArrayMap unevaluated rather than
   silently materializing a container the caller asked to keep lazy. *)

(* Off element level there is nothing to keep lazy - a map that crosses index
   levels does not commute with the rebuild of a grid or of branches - so a lazy
   container materializes there, whether or not its head has a rebuild.  Making
   that depend on the presence of a Rebuild key would decide the same call two
   different ways for two heads on the same tier.

   A head that binds its parameters composes with any map, at any level, and has
   only unapplied elements to give f (lazyCall). *)

lazyMapResult[f_, a_, level_] := With[{rank = ArrayRank[a]},
    Which[
        lazyBoundQ[a], With[{op = If[elementLevelQ[level, rank], ArrayMap[f, #] &, ArrayMap[f, #, level] &]},
            lazyCall[op, op, algebraicNumbers[Unevaluated[f]], {a}, Automatic]
        ],
        lazyRebuildableQ[a] && elementLevelQ[level, rank], lazyRebuild[Map[f, #, {rank}] &, a],
        True, Map[f, ArrayMaterialize[a], containerLevels[level, rank]]
    ]
]

ArrayMap[f_, a_ ? lazyContainerQ, level_ : {-1}] := Module[{result},
    result /; ! MissingQ[result = lazyMapResult[f, a, level]]
]

(* A deferred tree DOES have addressable elements, they are only not computed
   yet, so a map over it is a map over those elements and not an application of
   f to the node.  Applying f to the node would rewrite the contraction
   SPECIFICATION along with the data - N turns the index pair {{2, 3}} into
   {{2., 3.}} and TensorContract then rejects it - and mapping f over the LEAVES
   instead would apply it once per leaf, which nothing but the identity
   survives. *)
ArrayMap[f_, a_ ? deferredTreeQ, level_ : {-1}] := With[{data = ArrayMaterialize[a]},
    Map[f, data, containerLevels[level, ArrayRank[a]]] /; ! MatchQ[data, HoldPattern[ArrayMaterialize[_]]]
]

(* The leafless symbolic containers have no addressable elements, so an
   element-level map applies f to the whole container: Simplify, ComplexExpand
   and friends distribute over the symbolic tree instead of going silently
   inert. *)
ArrayMap[f_, a_ ? ArraySymbolicQ, level_ : {-1}] := f[a] /; elementLevelQ[level, ArrayRank[a]]


(* ArrayReplaceAll on a lazy container substitutes the WHOLE expression at once:
   substituting all parameters evaluates the array-valued function a single time,
   yielding an explicit (typically packed) array.  The registry decides how, so
   that a Function - whose parameter is BOUND, and which a plain ReplaceAll
   would rewrite into Function[0.5, ...] - is applied instead of rewritten,
   still exactly one whole-array evaluation. *)

ArrayReplaceAll[a_ ? lazyContainerQ, rules_] := lazySubstitute[a, rules]

ArrayReplaceAll[a_SparseArray, rules_] := SparseArray[
    Thread[a["ExplicitPositions"] -> scopedReplaceAll[a["ExplicitValues"], rules]],
    Dimensions[a],
    scopedReplaceAll[a["ImplicitValue"], rules]
]

(* Rules do not reach inside a NumericArray.  What they give is held in one
   again, of the same element type where that can hold it. *)
ArrayReplaceAll[a_NumericArray, rules_] := numericArrayLike[a, scopedReplaceAll[Normal[a], rules]]

(* Wrapper containers substitute on the materialized data: rules cannot reach
   inside the wrapper atoms. *)
ArrayReplaceAll[a_ ? wrapperExplicitQ, rules_] := scopedReplaceAll[ArrayMaterialize[a], rules]

ArrayReplaceAll[a_ ? outsideContainerQ, rules_] := With[{data = containerData[a]}, ArrayReplaceAll[data, rules] /; arrayDataQ[data]]

(* Structured atoms are substitution-opaque for the same reason: sa /. rules
   returns a SymmetrizedArray or a DiagonalMatrix whose elements are untouched, a
   silent no-op.  Substitution therefore goes Normal -> ReplaceAll, densifying. *)
ArrayReplaceAll[a_ ? arrayAtomQ, rules_] := scopedReplaceAll[Normal[a], rules]

(* Every explicit path goes through scopedReplaceAll rather than ReplaceAll: an
   explicit array can CARRY bound-parameter forms - the per-scalar expansion of a
   Function container is an array of unapplied scalar Functions, and so is a
   single element taken out of one by ArrayPart - and a plain ReplaceAll would
   rewrite their parameter specifications instead of applying them.  An array
   with no Function anywhere in it takes the plain path unchanged. *)
ArrayReplaceAll[a_, rules_] := scopedReplaceAll[a, rules] /; ! outsideContainerQ[a]


(* Conjugate does not take a NumericArray, and an array of real numbers is its
   own conjugate. *)
ArrayConjugate[a_NumericArray] := If[ StringStartsQ[NumericArrayType[a], "Complex"],
    numericArrayLike[a, Conjugate[Normal[a]]],
    a
]

(* QuantityArray conjugates natively and keeps its wrapper on the generic
   explicit clause; the storage wrappers materialize first. *)
ArrayConjugate[a_ ? opaqueWrapperQ] := Conjugate[ArrayMaterialize[a]]

ArrayConjugate[a_ ? outsideContainerQ] := With[{data = containerData[a]}, ArrayConjugate[data] /; arrayDataQ[data]]

ArrayConjugate[a_ ? arrayDataQ] := Conjugate[a]

(* Conjugation goes through the same rebuild-or-materialize route as the
   structural ops, so a rebuildable head keeps its laziness instead of being
   flattened into an array of inert Conjugate[Function[...]] elements.
   Conjugating an InterpolatingFunction grid and reinterpolating is exact AT THE
   GRID POINTS, since interpolation is a real-coefficient combination of the grid
   values; between them the rebuild reinterpolates from the values alone, so an
   NDSolve-produced interpolant, whose Hermite derivative data the value grid
   does not carry, is reproduced only to interpolation accuracy. *)
ArrayConjugate[a_ ? lazyContainerQ] := lazyStructuralOp[Conjugate, ArrayConjugate, a]

(* A deferred tree fell through every clause once it left the symbolic tier:
   its head is not registered and ArraySymbolicQ no longer holds, so the call
   came back unevaluated and read downstream as one amplitude.  Conjugate is
   not an admitted structural node, so the honest route is materialization. *)
ArrayConjugate[a_ ? deferredTreeQ] := Conjugate[ArrayMaterialize[a]]

ArrayConjugate[a_ ? ArraySymbolicQ] := Conjugate[a]
