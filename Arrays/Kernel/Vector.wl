Package["Wolfram`Arrays`"]

PackageExport[ArrayVector]
PackageExport[ReshapeArray]
PackageExport[PadArray]

(* Shared with ArrayConjugate in Structural.wl. *)
PackageScope[numericArrayLike]

ArrayVector::usage ="ArrayVector[a] flattens an explicit array container to a vector, using a raw CSR construction for a SparseArray of rank above 11; a lazy container stays lazy where its head supplies a lazy-preserving rebuild and materializes through ArrayMaterialize where it does not, as for a ParametricFunction; a deferred structural tree stays deferred, gaining an Inactive[ArrayReshape] node rather than being computed; a leafless symbolic array such as a MatrixSymbol has no elements to restructure and is left unevaluated; a rank-1 container of any tier passes through unchanged, as does a scalar - anything with no array structure, whether or not it is a number, since flattening one is the identity."

ReshapeArray::usage = "ReshapeArray[a, dims] reshapes an explicit array container to the given dimensions, preserving the container where ArrayReshape does; a lazy container stays lazy where its head supplies a lazy-preserving rebuild and materializes through ArrayMaterialize where it does not, as for a ParametricFunction; a deferred structural tree stays deferred, gaining an Inactive[ArrayReshape] node rather than being computed; a leafless symbolic array is left unevaluated.\nReshapeArray[a, dims, pad] pads with pad when the reshape needs more elements. A NumericArray keeps its element type wherever that type holds the padding."

PadArray::usage = "PadArray[a, spec] pads an explicit array container with zeros according to spec, preserving the container where ArrayPad does; a NumericArray stays one, of the same element type wherever that type holds the padding; a lazy container stays lazy where its head supplies a lazy-preserving rebuild and materializes through ArrayMaterialize where it does not, as for a ParametricFunction.\nPadArray[a, spec, padding] pads with the given padding."


(* === flatten to vector === *)

(* ArrayVector subsumes the QuantumFramework SparseArrayFlatten helper: raw CSR
   construction for a SparseArray of rank above 11 (Flatten degrades there),
   scalar passthrough, generic Flatten for the explicit tier. The name follows
   the Array* scheme without colliding with System`ArrayFlatten. *)

ArrayVector[sa_SparseArray] := With[{dims = sa["Dimensions"]},
    With[{
        (* if all dimensions are equal don't fold *)
        cs = If[Equal @@ dims, dims ^ Range[Length[dims] - 1, 0, -1], Reverse @ FoldList[Times, 1, dims[[-1 ;; 2 ;; -1]]]],
        ps = Catenate @ MapThread[ConstantArray, {Range[0, dims[[1]] - 1], Differences @ sa["RowPointers"]}]
    },
        SparseArray[
            Automatic,
            {Times @@ dims},
            sa["ImplicitValue"],
            {
                1,
                {
                    {0, sa["ExplicitLength"]},
                    List /@ (1 + First[cs] * ps + Total[Thread[Rest[cs] #] & /@ (sa["ColumnIndices"] - 1), {2}])
                },
                sa["ExplicitValues"]
            }
        ]
    ] /; Length[dims] > 11
]

(* Flattening a SCALAR is the identity, and whether the scalar happens to be a
   number is beside the point.  A fully contracted tensor network leaves one,
   and it is symbolic the moment the network carries a parameter: the NumericQ
   test covered only half of that case, so a parametrised circuit contracted to
   a scalar came back as an inert ArrayVector[expr] and was stored downstream as
   an amplitude.

   A scalar here is something with no array structure at all - not a List, and
   not a container of any tier.  A ragged list is neither, and stays
   unevaluated as it did: it has a flatten, just not one this paclet promises. *)

scalarQ[x_] := ! ListQ[x] && ! ArrayContainerQ[x]

ArrayVector[x_ ? scalarQ] := x

(* Flattening is a reshape, so a container of another package that reshapes
   itself is flattened by that, and any other through its materialized data. *)
ArrayVector[a_ ? outsideContainerQ] := With[{dims = ArrayDimensions[a]},
    If[Length[dims] <= 1, a, ReshapeArray[a, {Times @@ dims}]]
]

(* QuantityArray flattens natively and keeps its wrapper on the generic
   clause; the remaining wrappers flatten their materialized data. *)
ArrayVector[a_ ? opaqueWrapperQ] := Flatten[ArrayMaterialize[a]]

ArrayVector[a_ ? arrayDataQ] := Flatten[a] /; ! innerLevelsQ[a]

(* A rank-1 lazy container is already a vector, so it passes through before any
   rebuild is attempted: flattening it could only turn a lazy container into a
   materialized one for no gain. *)
ArrayVector[a_ ? lazyContainerQ] := If[ArrayRank[a] == 1, a, lazyStructuralOp[Flatten, ArrayVector, a]]

(* Flattening a deferred structural tree is a reshape to rank 1, and
   Inactive[ArrayReshape] is itself an admitted structural node
   (Classification.wl), so the flatten is one more node on the tree rather than
   a reason to compute it.  ArrayTranspose already works this way - its generic
   clause leaves Transpose unevaluated on a symbolic operand - and this brings
   the shape-only operations into line.

   Materializing here instead would defeat the tier: the whole point of a
   deferred tree is that its value is not computed until something actually
   needs the numbers.

   A leafless symbolic array is left alone: a MatrixSymbol has no elements to
   restructure, so declining is the honest answer and the call stays
   unevaluated, as it always did. *)
ArrayVector[a_ ? deferredTreeQ] := If[ArrayRank[a] == 1, a,
    Inactive[ArrayReshape][a, {Times @@ ArrayDimensions[a]}]
]

(* The rank-1 passthrough is promised for a container of any tier, so it holds
   for a symbolic one too: a VectorSymbol is already a vector. *)
ArrayVector[a_ ? ArraySymbolicQ] /; ArrayRank[a] == 1 := a


(* === reshape and pad (non-colliding System equivalents) === *)

(* ArrayPad, Conjugate and an ArrayReshape that needs more elements do not take a
   NumericArray, so its values go through them as a list and are held again as a
   NumericArray of the same type.  NumericArray declines values its type cannot
   hold rather than changing them: a padding outside the range of the type gives
   an array of the type NumericArray picks, and one that is no number the list. *)
numericArrayLike[a_NumericArray, data_] := With[{same = Quiet[NumericArray[data, NumericArrayType[a]]]},
    If[ NumericArrayQ[same],
        same,
        With[{wider = Quiet[NumericArray[data]]}, If[NumericArrayQ[wider], wider, data]]
    ]
]

ReshapeArray[a_NumericArray, dims : {___Integer ? NonNegative}, pad : Repeated[_, {0, 1}]] :=
    If[ dims =!= {} && Times @@ dims === Times @@ Dimensions[a],
        ArrayReshape[a, dims],
        numericArrayLike[a, ArrayReshape[Normal[a], dims, pad]]
    ]

(* ArrayReshape of a SparseArray to the dimensions {0} takes down the kernel, and
   a result of two or more levels that stores nothing has the background 0
   whatever the background was. *)
ReshapeArray[_SparseArray, {0}, Repeated[_, {0, 1}]] := {}

ReshapeArray[a_SparseArray, dims : {___Integer ? NonNegative}, pad : Repeated[_, {0, 1}]] := With[
    {reshaped = ArrayReshape[a, dims, pad], background = a["Background"]},
    Which[
        ! MatchQ[reshaped, _SparseArray] || TrueQ[background == 0] || reshaped["Background"] === background, reshaped,
        Times @@ dims <= Times @@ Dimensions[a], SparseArray[{}, dims, background],
        True, SparseArray[ArrayReshape[Normal[a], dims, pad], Automatic, background]
    ]
]

(* ArrayReshape reads the padding of a QuantityArray as a quantity, the name of a
   rule for the padding included. *)
ReshapeArray[a_QuantityArray, dims : {___Integer ? NonNegative}, rule_String] := With[{units = unitsOff[{a}]},
    If[ Last[units] === {},
        QuantityArray[ArrayReshape[Normal[a], dims, rule]],
        unitsOn[ArrayReshape[First[First[units]], dims, rule], Last[units]]
    ]
]

ReshapeArray[a_ ? outsideContainerQ, dims : {___Integer ? NonNegative}, pad : Repeated[_, {0, 1}]] :=
    With[{data = containerData[a]}, ReshapeArray[data, dims, pad] /; arrayDataQ[data]]

(* QuantityArray reshapes natively via ArrayReshape and keeps its wrapper on
   the generic clauses; the remaining wrappers reshape materialized data. *)
ReshapeArray[a_ ? opaqueWrapperQ, dims : {___Integer ? NonNegative}] := ArrayReshape[ArrayMaterialize[a], dims]

ReshapeArray[a_ ? opaqueWrapperQ, dims : {___Integer ? NonNegative}, pad_] := ArrayReshape[ArrayMaterialize[a], dims, pad]

ReshapeArray[a_ ? arrayDataQ, dims : {___Integer ? NonNegative}] := ArrayReshape[a, dims] /; ! innerLevelsQ[a]

ReshapeArray[a_ ? arrayDataQ, dims : {___Integer ? NonNegative}, pad_] := ArrayReshape[a, dims, pad] /; ! innerLevelsQ[a]

ReshapeArray[a_ ? lazyContainerQ, dims : {___Integer ? NonNegative}] :=
    lazyStructuralOp[ReshapeArray[#, dims] &, a]

ReshapeArray[a_ ? lazyContainerQ, dims : {___Integer ? NonNegative}, pad_] :=
    lazyStructuralOp[ReshapeArray[#, dims, pad] &, a]

ReshapeArray[a_ ? deferredTreeQ, dims : {___Integer ? NonNegative}] :=
    Inactive[ArrayReshape][a, dims]

ReshapeArray[a_ ? deferredTreeQ, dims : {___Integer ? NonNegative}, pad_] :=
    Inactive[ArrayReshape][a, dims, pad]


PadArray[a_NumericArray, spec_, padding : Repeated[_, {0, 1}]] := numericArrayLike[a, ArrayPad[Normal[a], spec, padding]]

(* The kernel exits on ArrayPad of a SparseArray by this rule. *)
PadArray[a_SparseArray, spec_, "ReflectedNegation"] :=
    Replace[ArrayPad[Normal[a], spec, "ReflectedNegation"], padded_List :> SparseArray[padded]]

PadArray[a_ ? outsideContainerQ, spec_, padding : Repeated[_, {0, 1}]] :=
    With[{data = containerData[a]}, PadArray[data, spec, padding] /; arrayDataQ[data]]

(* ArrayPad on a QuantityArray degrades to a mixed List of Quantity elements
   and plain padding, so every wrapper (QuantityArray included) pads its
   materialized data. *)
PadArray[a_ ? wrapperExplicitQ, spec_] := ArrayPad[ArrayMaterialize[a], spec]

PadArray[a_ ? wrapperExplicitQ, spec_, padding_] := ArrayPad[ArrayMaterialize[a], spec, padding]

PadArray[a_ ? arrayDataQ, spec_] := ArrayPad[a, spec] /; ! innerLevelsQ[a]

PadArray[a_ ? arrayDataQ, spec_, padding_] := ArrayPad[a, spec, padding] /; ! innerLevelsQ[a]

(* A lazy container pads the way it reshapes: through the head's
   lazy-preserving rebuild where it has one, and through ArrayMaterialize where
   it does not.  Without these clauses the lazy tier matched no definition at
   all and PadArray came back unevaluated, which reads downstream as "not a
   container" rather than as the padded array. *)

PadArray[a_ ? lazyContainerQ, spec_] := lazyStructuralOp[PadArray[#, spec] &, a]

PadArray[a_ ? lazyContainerQ, spec_, padding_] := lazyStructuralOp[PadArray[#, spec, padding] &, a]
