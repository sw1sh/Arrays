Package["Wolfram`Arrays`"]

PackageExport[ArrayExplicitValues]
PackageExport[ArrayExplicitPositions]
PackageExport[ArrayExplicitLength]
PackageExport[ArrayMaterialize]
PackageExport[ArrayComputable]
PackageExport[ArrayPack]

(* Shared with Structural.wl, which finishes a residual tensor product the way
   the materialization route below does. *)
PackageScope[deferredActivate]
PackageScope[deferredOperand]

(* The elements of a container of another package. *)
PackageScope[containerData]


ArrayExplicitValues::usage = "ArrayExplicitValues[a] gives the explicitly stored values of a SparseArray, or the nonzero values of any other explicit array container via an on-demand SparseArray wrap; lazy and symbolic containers give Missing[\"NotExplicit\"]."

ArrayExplicitPositions::usage = "ArrayExplicitPositions[a] gives the positions of the explicitly stored values of a SparseArray, or the nonzero positions of any other explicit array container via an on-demand SparseArray wrap; lazy and symbolic containers give Missing[\"NotExplicit\"]."

ArrayExplicitLength::usage = "ArrayExplicitLength[a] gives the number of explicitly stored values of a SparseArray, or of nonzero values of any other explicit array container via an on-demand SparseArray wrap; lazy and symbolic containers give Missing[\"NotExplicit\"]."

ArrayMaterialize::usage = "ArrayMaterialize[a] gives an explicit array of scalar expressions for any array container: Normal for explicit containers, with wrapper-specific routes: QuantityMagnitude for a QuantityArray, per-column Normal for a named Tabular, Normal of the \"Values\" column for an EventSeries, and an immediate packed snapshot of the elements for a DataStructure store, whose handles otherwise alias each other; a container of another package gives what the package defines, or its Normal where that is what the package defines; a lazy container expands per scalar where its head has a per-scalar form (reinterpolation for an InterpolatingFunction, run by run across a grid that repeats an abscissa where the solution jumps and joined left-continuously as the interpolant joins them, per-position branch threading for a Piecewise, an array of scalar Functions for a Function) and through Indexed where it has none, as for a ParametricFunction; a deferred structural tree, whose leaves are all explicit, is activated, its contractions first, and is left unevaluated where a contraction in it does not fit its operands; the leafless symbolic containers give the input itself."

ArrayMaterialize::nodata = "`1` satisfies ArrayExplicitQ and has no array to give: a container defined outside Wolfram/Arrays needs a definition of ArrayMaterialize or of Normal for its head that gives the elements as an array."

ArrayComputable::usage = "ArrayComputable[a] gives a form of an array container that the kernel computes with directly: a container whose arithmetic is native (ArrayComputeNativeQ) is returned unchanged, and any other explicit container is materialized, since Dot, Norm, KroneckerProduct and Eigensystem do not traverse a storage-only container. Lazy and symbolic containers are returned unchanged, because there is no computable form of one short of binding its parameters."

ArrayPack::usage = "ArrayPack[a] gives a best-effort packed array conversion of an explicit array container, trying the plain, Real and Complex forms of Developer`ToPackedArray in turn; the coercing forms are accepted only when every value survives at machine precision, and any input that cannot be packed faithfully, including lazy and symbolic containers, is returned unchanged."


(* On-demand SparseArray wrap for dense explicit containers; SparseArray cannot
   ingest a NumericArray or an array with a zero dimension directly. *)

toSparseArray[a_SparseArray] := a

toSparseArray[a_NumericArray] := SparseArray[Normal[a]]

(* Wrapper containers wrap their materialized data: SparseArray cannot ingest
   the wrapper heads directly, and for QuantityArray a direct SparseArray
   would take the slow Normal route through Quantity elements. *)
toSparseArray[a_ ? wrapperExplicitQ] := SparseArray[ArrayMaterialize[a]]

toSparseArray[a_] := SparseArray[a]


(* The Missing clauses ask the TIER, not the registry.  A deferred structural
   tree is lazy with no registered head, and its elements are as unstored as
   those of any registered lazy container, so it answers here rather than
   falling through every clause to an unevaluated call.  ArrayLazyQ is the
   registry probe on a registered head and never evaluates a Function leaf of
   a tree, so the tier test is no more expensive than the registry test. *)

ArrayExplicitValues[a_SparseArray] := a["ExplicitValues"]

ArrayExplicitValues[a_ ? outsideContainerQ] := With[{data = containerData[a]}, ArrayExplicitValues[data] /; arrayDataQ[data]]

ArrayExplicitValues[a_ ? arrayDataQ] := If[ZeroArrayQ[a], {}, toSparseArray[a]["ExplicitValues"]]

ArrayExplicitValues[a_ ? ArrayLazyQ] := Missing["NotExplicit"]

ArrayExplicitValues[a_ ? ArraySymbolicQ] := Missing["NotExplicit"]


ArrayExplicitPositions[a_SparseArray] := a["ExplicitPositions"]

ArrayExplicitPositions[a_ ? outsideContainerQ] := With[{data = containerData[a]}, ArrayExplicitPositions[data] /; arrayDataQ[data]]

ArrayExplicitPositions[a_ ? arrayDataQ] := If[ZeroArrayQ[a], {}, toSparseArray[a]["ExplicitPositions"]]

ArrayExplicitPositions[a_ ? ArrayLazyQ] := Missing["NotExplicit"]

ArrayExplicitPositions[a_ ? ArraySymbolicQ] := Missing["NotExplicit"]


ArrayExplicitLength[a_SparseArray] := a["ExplicitLength"]

ArrayExplicitLength[a_ ? outsideContainerQ] := With[{data = containerData[a]}, ArrayExplicitLength[data] /; arrayDataQ[data]]

ArrayExplicitLength[a_ ? arrayDataQ] := If[ZeroArrayQ[a], 0, toSparseArray[a]["ExplicitLength"]]

ArrayExplicitLength[a_ ? ArrayLazyQ] := Missing["NotExplicit"]

ArrayExplicitLength[a_ ? ArraySymbolicQ] := Missing["NotExplicit"]


(* Wrapper materialization routes.  TabularColumn, Dataset and ByteArray ride
   the generic Normal clause below; the heads here need dedicated paths. *)

(* QuantityMagnitude hands back the internal packed magnitudes essentially for
   free; Normal would instead build an unpacked array of Quantity expressions,
   orders of magnitude slower.  Units are container metadata, recoverable for
   a rebuild from a["UnitBlock"]. *)
ArrayMaterialize[a_QuantityArray] := QuantityMagnitude[a]

(* Normal on a named Tabular yields a list of row Associations; the cheap
   route is per-column Normal (packed vectors) recombined by Transpose.  An
   anonymous all-numeric Tabular already Normals to a packed matrix. *)
ArrayMaterialize[a_Tabular ? TabularQ] := With[{keys = ColumnKeys[a]},
    If[ keys === None,
        Normal[a],
        Transpose[Map[Normal[a[[All, #]]] &, keys]]
    ]
]

(* The raw "Values" property returns a TabularColumn-backed view, not a plain
   list; Normal converts it to a packed array.  The time index is separate
   metadata, recoverable for a rebuild from a["Times"]. *)
ArrayMaterialize[a_EventSeries] := Normal[a["Values"]]

(* DataStructure handles have reference semantics (copies alias the same
   store), so materialization snapshots the elements immediately at the
   module boundary: the packed copy is immune to later mutation of the
   source handle. *)
ArrayMaterialize[ds_DataStructure ? wrapperExplicitQ] := Developer`ToPackedArray[ds["Elements"]]

(* Normal on a GPUArray copies the device buffer back to the kernel, which is
   the materialization and the point at which fp32 device precision becomes
   visible in ordinary machine reals. *)
ArrayMaterialize[a_GPUArray] := Normal[a]

ArrayMaterialize[a_ ? arrayDataQ] := Normal[a]

(* A container of another package comes this far where the package gives it no
   ArrayMaterialize, and its Normal is taken.  Where that gives nothing either,
   the call is left as it is: handing the container back would send every
   operation that goes through the materialized data round again. *)
ArrayMaterialize[a_ ? outsideContainerQ] := With[{data = Normal[a]},
    ArrayMaterialize[data] /; arrayDataQ[data] || (Message[ArrayMaterialize::nodata, a]; False)
]

(* The elements of a container of another package, for the operations it does not
   define: an array of this paclet or of the kernel, on which the operation is done
   by the rules it has for that array.  They may come in any container.  A
   SparseArray or a NumericArray is kept, and a container of another package is
   asked in its turn.  A definition that gives no array, or that hands its
   container back, has no elements to give: that is reported here, once, and the
   operation that asked is left as it is.  A container of rank 0 has one element,
   and gives it. *)
containerData[a_ ? outsideContainerQ] := With[
    {
        data = Quiet[
            NestWhile[Replace[ArrayMaterialize[#], handle_ArrayObject ? ArrayObjectQ :> handle["Data"]] &, a, outsideContainerQ[#2] && #1 =!= #2 &, 2, 8],
            ArrayMaterialize::nodata
        ]
    },
    If[ arrayDataQ[data] || ArrayRank[a] === 0 && elementQ[data],
        data,
        Message[ArrayMaterialize::nodata, a];
        Missing["NoData"]
    ]
]

containerData[a_] := ArrayMaterialize[a]

elementQ[_List | _ArrayMaterialize] := False

elementQ[x_] := ! ArrayContainerQ[x] && ! FailureQ[x] && ! MissingQ[x]

(* A lazy container expands through its registered materialization handler: a
   per-scalar form where the head has one (reinterpolation for an
   InterpolatingFunction, threading through the branches of a Piecewise, an
   array of scalar Functions for a Function), and an Indexed expansion where it
   does not. *)
ArrayMaterialize[a_ ? lazyContainerQ] := lazyMaterialize[a]

(* A deferred tree is a structural tree whose leaves are all explicit, so its
   shape and its values are both fully determined and its materialization is one
   Activate.  Returning the tree unchanged would make ArrayMaterialize the only
   tier that hands back something ArrayExplicitQ rejects, and would leave every
   materialize-then-operate fallback - ArrayNumericQ, ArrayAllZeroQ, the wrapper
   clauses of Vector.wl and Structural.wl - with nothing to fall back to.  The
   leafless symbolic containers keep the identity behaviour below: they have no
   values to compute.

   Any ArrayObject handle among the leaves is unwrapped first.  A handle passes
   deferredLeafQ - ArrayExplicitQ forwards through it - and the node reads its
   shape through the same forwarding, but Activate would hand the handle itself
   to TensorProduct, Dot or Transpose, none of which know it, and the tree came
   back an unevaluated expression instead of its array.

   Only the NODE heads are activated.  A bare Activate fires every Inactive in
   the expression, the leaves' own included: a leaf carrying
   Inactive[Integrate][x, x] came back as x^2/2, which evaluates the contents
   rather than materializing the tree.  $inactiveNodeHeads is the vocabulary
   from Classification.wl restricted to the heads a clause admits INACTIVELY.

   The CONTRACTIONS are activated first, and that is the whole reason this is
   two passes rather than one.  A contraction over a tensor product is the shape
   a tensor-network contraction leaves behind, and TensorContract handles an
   INACTIVE TensorProduct operand directly - it contracts the operands against
   each other and never builds the product.  Activate the product first and the
   full outer product is built, only to be summed away immediately: on two rank-3
   operands of dimension 14 that is 125MB and 23ms against 1MB and 0.6ms, a
   factor of 119 in memory that grows with the rank of the tree.  A single
   restricted pass does not help, because it is the ORDER and not the vocabulary
   that decides this - it measures the same 125MB as a bare Activate.

   This is what TensorNetworks does in ActivateTensors, and for this reason.

   Between the two passes the SCALE-OUT below repairs what the contraction pass
   leaves behind: a contraction that consumes every slot of one operand turns
   that operand into a rank-0 factor of the residual product, and
   TensorProduct[x, 0] is 0 whatever the rank of x, so the free operands'
   dimensions would be thrown away and a zero ARRAY would come back as the
   scalar 0.  Scaling is what a rank-0 factor of a tensor product means, and
   Times threads over an array, so the repair is to take the scalars out and
   multiply them back in. *)
ArrayMaterialize[a_ ? deferredTreeQ] := With[{value = deferredValue[unwrapArrayObjects[a]]},
    value /; value =!= Missing["NotContracted"]
]

deferredValue[tree_] := Catch[
    deferredActivate[If[foreignTreeQ[tree], foreignTreeValue[tree], deferredContractions[tree]]],
    contractionValue
]

(* A contraction that comes back as a contraction is one that was declined, and the
   whole tree is left with it: activated, it would have the product under it built to
   be declined once more. *)
contractionValue[HoldPattern[IgnoringInactive[(ArrayContract | TensorContract)[_, _]]]] := Throw[Missing["NotContracted"], contractionValue]

contractionValue[value_] := value

(* A leaf that is explicit and not ArrayQ - a NumericArray, a GPUArray, a table, a
   container of another package - is an array to this paclet and not to the
   kernel: TensorContract, Dot and TensorProduct leave it standing, and the tree
   came back unevaluated.  Such a tree is computed by the operations here, from
   the leaves up.  A contraction is ArrayContract of its operands as they are, so
   a container that contracts for itself does, one contraction after another,
   and its values are read out once, where another operation or the end of the
   tree needs them.  Every other node has its operands materialized and is
   activated with the rest.

   A transpose that merges levels and a reshape to the dimensions {0} make a tree
   such a one over any leaves.  Of a SparseArray they are what Transpose and
   ArrayReshape take down the kernel over, and ArrayTranspose and ReshapeArray
   do not leave them to the kernel. *)

foreignTreeQ[_List | _SparseArray] := False

foreignTreeQ[a_] := With[{operands = structuralNodeOperands[a]},
    If[ ListQ[operands],
        fatalNodeQ[a] || AnyTrue[operands, foreignTreeQ],
        ArrayExplicitQ[a] && ! ArrayQ[a] && ! deltaOperandQ[a]
    ]
]

fatalNodeQ[HoldPattern[IgnoringInactive[Transpose[_, perm : {___Integer}]]]] := ! DuplicateFreeQ[perm]

fatalNodeQ[HoldPattern[IgnoringInactive[ArrayReshape[_, {0}, ___]]]] := True

fatalNodeQ[_] := False

foreignTreeValue[node : HoldPattern[IgnoringInactive[(ArrayContract | TensorContract)[t_, c_]]]] /; structuralNodeQ[node] :=
    contractedOnHost[foreignContraction[t, c], ArrayRank[node]]

foreignTreeValue[HoldPattern[IgnoringInactive[Transpose[t_, perm_]]]] := ArrayTranspose[deferredActivate[foreignTreeValue[t]], perm]

foreignTreeValue[HoldPattern[IgnoringInactive[ArrayReshape[t_, dims_, pad___]]]] := ReshapeArray[deferredActivate[foreignTreeValue[t]], dims, pad]

foreignTreeValue[node_ ? structuralNodeQ] := Head[node] @@ Map[foreignTreeValue, List @@ node]

foreignTreeValue[a_ ? outsideContainerQ] := Replace[containerData[a], {_Missing :> a, data_ :> foreignTreeValue[data]}]

foreignTreeValue[a_] := If[foreignTreeQ[a], ArrayMaterialize[a], a]

foreignContraction[Inactive[TensorProduct][args__], c_] := contractionValue[ArrayContract[Inactive[TensorProduct] @@ Map[foreignOperand, {args}], c]]

foreignContraction[t_, c_] := contractionValue[ArrayContract[foreignOperand[t], c]]

foreignOperand[node : HoldPattern[IgnoringInactive[(ArrayContract | TensorContract)[t_, c_]]]] /; structuralNodeQ[node] && ArrayRank[node] > 0 :=
    foreignContraction[t, c]

foreignOperand[node_ ? structuralNodeQ] := deferredActivate[foreignTreeValue[node]]

foreignOperand[a_] := a

(* A deferred tree as an operand of a contraction: computed, and left in the
   container that contracts for itself where the tree ends in a contraction. *)
deferredOperand[a_] := With[{tree = unwrapArrayObjects[a]},
    If[foreignTreeQ[tree], Catch[foreignOperand[tree], contractionValue], deferredValue[tree]]
]

(* The first pass: the contractions of the tree, from the leaves up, so that a
   node has its operands computed and nodeContraction (Structural.wl) sees which
   contraction takes them.  The walk goes through every node of the
   classification's vocabulary, active or inactive - an index plan leaves the
   contraction under an active Transpose - and through nothing else, for the
   scale-out's reason below: a leaf is data, and traversing a packed array element
   by element would be both slow and destructive. *)

deferredContractions[Inactive[TensorContract][t_, c_]] := contractionValue[nodeContraction[contractionOperand[deferredContractions[t]], c]]

deferredContractions[Inactive[ArrayContract][t_, c_]] := contractionValue[ArrayContract[contractionOperand[deferredContractions[t]], c]]

deferredContractions[HoldPattern[Transpose[t_, perm___]]] := transposeNode[Transpose, deferredContractions[t], perm]

deferredContractions[node_] /; ListQ[structuralNodeOperands[node]] :=
    Head[node] @@ Map[deferredContractions, List @@ node]

deferredContractions[leaf_] := leaf

(* The operands of a contraction are arrays before it is asked for.  TensorContract
   does not look into a node that is to give one, and a contraction left standing
   over a Transpose would be activated together with the product under it. *)
contractionOperand[Inactive[TensorProduct][operands___]] := Inactive[TensorProduct] @@ Map[contractionOperand, {operands}]

contractionOperand[node_ ? deferredScaleNodeQ] := deferredActivate[node]

contractionOperand[a_] := a

(* The second pass and the repair between them, factored out because
   ArrayContract reaches a residual product of its own: it calls TensorContract
   on an inactive tensor product directly rather than activating an inactive
   contraction, and the scale-out and the node activation it needs afterwards
   are these.  Shared rather than restated, so the two routes cannot drift. *)
deferredActivate[expr_] := Activate[deferredScaleOut[expr], $inactiveNodeHeads]

(* A product of scalars alone - the inactive result of an index contraction
   whose operands all have rank 0, or what a full contraction of symbols comes to
   once they have values - has no array to defer, and it multiplies out. *)
ArrayMaterialize[Inactive[TensorProduct | Times][xs___]] /; AllTrue[{xs}, ! ArrayContainerQ[#] && ArrayRank[#] === 0 &] := Times[xs]

ArrayMaterialize[a_ ? ArraySymbolicQ] := a


(* The walk descends through the NODE heads only, and for the reason
   $inactiveNodeHeads exists at all: an Inactive expression a LEAF carries as
   data is not a node of the tree, and rebuilding one would traverse whatever it
   holds.  Rebuilding a leaf is not merely pointless, it is destructive - a
   traversal of a packed array or a SparseArray hands back an ordinary nested
   list - so the leaf clause returns the leaf itself.  Only the inactive deltas a list
   may hold are made active, for the kernel does not survive meeting them (activeDeltas
   in Structural.wl).

   An ACTIVE node is a node as well, and the product under it has the same
   scalars to take out: an index plan leaves a product under a Transpose, and
   TensorContract leaves one under a TensorTranspose where the free slots of a
   contraction are not in the order of its components.

   Arguments are scaled before the node above them, so a nested product is
   already repaired when the product containing it is examined.  Scalars multiply
   by Times, since TensorProduct does not know the rank of a symbolic one.  A node
   that mixes no ranks has nothing to take out, so the rewrite costs a shape
   lookup per factor and changes nothing else.  Where it does fire, activating
   the remaining product is the very work the outer pass would have done. *)

deferredScaleNodeQ[_List | _SparseArray] := False

deferredScaleNodeQ[Inactive[h_][___]] := MatchQ[h, $inactiveNodeHeads]

deferredScaleNodeQ[node_] := structuralNodeQ[node] || MatchQ[node, HoldPattern[TensorTranspose[_, _]]]

(* ReshapeArray takes the reshapes of a SparseArray that ArrayReshape does not. *)
deferredScaleOut[HoldPattern[IgnoringInactive[ArrayReshape[t_, dims_, pad___]]]] := With[{operand = deferredActivate[t]},
    If[MatchQ[operand, _SparseArray], ReshapeArray, Inactive[ArrayReshape]][operand, dims, pad]
]

deferredScaleOut[HoldPattern[(h : Transpose | TensorTranspose | Inactive[Transpose])[t_, perm___]]] := transposeNode[h, deferredScaleOut[t], perm]

deferredScaleOut[node_ ? deferredScaleNodeQ] :=
    With[{scaled = Head[node] @@ Map[deferredScaleOut, List @@ node]},
        If[MatchQ[scaled, Inactive[TensorProduct][__]], deferredScaleProduct[scaled], scaled]
    ]

(* A delta that no contraction has taken is its array. *)
deferredScaleOut[d_ ? deltaOperandQ] := ArrayMaterialize[activeDelta[d]]

deferredScaleOut[leaf_] := If[Developer`PackedArrayQ[leaf] || NumberQ[leaf], leaf, activeDeltas[leaf]]

(* A transpose over its operand.  Of one element it is the operand, which is not left
   to the kernel (oneElementQ in Shape.wl). *)
transposeNode[h_, t_, perm___] := With[{dims = ArrayDimensions[t]},
    If[oneElementDimensionsQ[dims] && permutationQ[First[{perm}, {2, 1}], Length[dims]], t, h[t, perm]]
]

deferredScaleProduct[Inactive[TensorProduct][args__]] :=
    With[
        {
            scalars = Select[{args}, ArrayDimensions[#] === {} &],
            rest = Select[{args}, ArrayDimensions[#] =!= {} &]
        },
        Which[
            scalars === {}, Inactive[TensorProduct] @@ deferredProductOperands[{args}],
            rest === {}, Times @@ scalars,
            True, Activate[Times @@ scalars, $inactiveNodeHeads] * Activate[Inactive[TensorProduct] @@ deferredProductOperands[rest], $inactiveNodeHeads]
        ]
    ]

(* TensorProduct threads a List over the operands after it, so a SparseArray
   behind one comes back as a List of SparseArrays, where the other order gives
   one SparseArray.  A zero of the sparse operand is a zero of every product it
   is in whichever comes first, so the dense operands go in sparse as well. *)
deferredProductOperands[args_List] :=
    If[ AnyTrue[args, MatchQ[#, _SparseArray] &],
        Replace[args, a_List :> SparseArray[a], {1}],
        args
    ]


(* The least conversion that makes native arithmetic work.  A container that
   already computes is returned untouched, which is the whole point: an
   unconditional ArrayMaterialize would densify a SparseArray and unpack a
   packed array at the moment a caller only wanted to be able to call Dot.
   Everything else materializes, lazy containers included, since a lazy
   container's per-scalar expansion is an ordinary array of expressions in its
   parameters and does compute.  The leafless symbolic containers need no
   clause of their own: ArrayMaterialize returns those unchanged already. *)

ArrayComputable[a_ ? ArrayComputeNativeQ] := a

ArrayComputable[a_ ? outsideContainerQ] := Replace[containerData[a], {_Missing :> a, data_ :> ArrayComputable[data]}]

ArrayComputable[a_ ? ArrayContainerQ] := ArrayMaterialize[a]

ArrayComputable[a_] := a


(* Best-effort packing: the plain form first, then the Real and Complex coercing
   forms, which pack the mixed Integer/Real and Integer/Complex lists that
   Normal of a numeric SparseArray can produce.  A coerced packing is accepted
   only when every value survives at machine precision (SetPrecision round-trip),
   so exact values such as 1/3 or 2^200 + 1 are never silently destroyed. *)

faithfulPackQ[packed_, a_] := Developer`PackedArrayQ[packed] && SetPrecision[packed, Infinity] == a

(* Rungs are tried in order and evaluation stops at the first faithful packing;
   collecting the candidates in a list would pack the array once per rung before
   testing any of them. *)

packRungs[a_, {}] := a

packRungs[a_, {type_, rest___}] := With[{packed = Developer`ToPackedArray[a, type]},
    If[faithfulPackQ[packed, a], packed, packRungs[a, {rest}]]
]

packList[a_List] := With[{packed = Developer`ToPackedArray[a]},
    If[ Developer`PackedArrayQ[packed],
        packed,
        packRungs[a, {Real, Complex}]
    ]
]

ArrayPack[a_List] := packList[a]

ArrayPack[a_ ? outsideContainerQ] := With[{packed = ArrayPack[containerData[a]]}, If[Developer`PackedArrayQ[packed], packed, a]]

(* Non-List explicit containers pack their materialized data, which routes
   wrapper heads through their dedicated ArrayMaterialize paths (magnitudes
   for QuantityArray, per-column Normal for named Tabular, ...). *)
ArrayPack[a_] := If[ ArrayExplicitQ[a],
    With[{packed = packList[ArrayMaterialize[a]]},
        If[Developer`PackedArrayQ[packed], packed, a]
    ],

    a
]
