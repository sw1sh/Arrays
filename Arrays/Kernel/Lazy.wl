Package["Wolfram`Arrays`"]

PackageExport[ArrayDeclareShape]

(* === the lazy-head registry ===

   The lazy tier is head-driven: a lazy container is an inert expression whose
   head chain terminates in one registered symbol, and everything the rest of
   the paclet needs to know about that head lives in ONE registration here -
   recognition, shape, materialization, substitution and the lazy-preserving
   structural rebuild.  Admitting a head later is one RegisterLazyHead call in
   this file, not an edit in Classification.wl, Shape.wl, Accessors.wl,
   Structural.wl and Vector.wl; those five files dispatch only through the
   generic entry points below and never name a lazy head.

   The registry is deliberately PackageScope, not exported: a head admitted
   from outside would have to be trusted to keep the whole per-head contract
   (an inert form that Part, Map and Dimensions must never be allowed to reach,
   a shape probe that does not materialize, a substitution that is exactly one
   whole-array evaluation), and there is no way to check that from a
   registration.  The one piece of the protocol a CALLER does have to supply -
   the shape of a Function whose body defeats both probes - is exported, as
   ArrayDeclareShape.

   Nothing here is spliced into a definition left-hand side, so this file has no
   load-order dependency on any other: the registry is read at call time, never
   at definition time. *)

PackageScope[RegisterLazyHead]
PackageScope[lazyContainerQ]
PackageScope[lazyHeadRegisteredQ]
PackageScope[lazyDimensions]
PackageScope[lazyMaterialize]
PackageScope[lazySubstitute]
PackageScope[lazyRebuild]
PackageScope[lazyRebuildableQ]
PackageScope[lazyStructuralOp]
PackageScope[lazyBoundQ]
PackageScope[lazyCall]
PackageScope[slottedOperands]
PackageScope[algebraicNumbers]
PackageScope[lazyDeclarableQ]
PackageScope[scopedReplaceAll]
PackageScope[arrayAtomQ]
PackageScope[heldValue]

(* The explicit-to-lazy tier lift that ArrayCoerce in Types.wl performs.  It
   lives here, beside the head it constructs, so that the no-other-file-names-a-
   lazy-head rule above still holds. *)
PackageScope[lazyConstant]


ArrayDeclareShape::usage = "ArrayDeclareShape[f, dims] declares dims as the shape of the lazy container f, for the case where shape discovery has no probe or gets it wrong: it is the third step of the Function shape protocol and is consulted BEFORE the formal-symbol probe and the numeric probe, so it both corrects a probed shape and keeps the probes - which evaluate the body of f - from running at all.\nArrayDeclareShape[f] gives the declared shape of f, or Missing[\"NotDeclared\"].\nArrayDeclareShape[f, None] removes the declaration and the memoized probe result, so the shape of f is probed afresh.\nArrayDeclareShape[All, None] removes every declaration and every memoized probe result.\nOnly a lazy head that consults caller declarations accepts one; today that is an unapplied Function."

ArrayDeclareShape::baddims = "`1` is not a list of positive integers or None."

ArrayDeclareShape::undeclarable = "`1` does not consult a caller-declared shape; only a lazy head that registers one does, today an unapplied Function of a supported form."


(* === registration and dispatch === *)

(* Handler keys, all optional except the first two:

     "ContainerQ"  expr -> True if expr is a lazy container of this head
     "Dimensions"  expr -> the shape of expr, or {}
     "Materialize" expr -> an explicit array of scalar expressions
                           (default: an Indexed expansion, see below)
     "Substitute"  {expr, rules} -> the substituted expression
                           (default: ReplaceAll, one whole-array evaluation)
     "Rebuild"     {g, expr} -> a lazy container for g applied to the array,
                           or a Missing when this head has no sound rebuild
                           for that g; an ABSENT key declares that the head has
                           no lazy-preserving rebuild at all, and the
                           structural ops then materialize.
     "Call"        {compute, op, numbers, operands, dims} -> the result of an
                           operation that calls a function of the caller on the
                           elements of the operands (see lazyCall); a head with
                           a "BoundForm" has it.
     "BoundForm"   True if the inert form of this head BINDS its parameters, so
                           that a plain ReplaceAll on any expression CARRYING one
                           would rewrite the binder instead of substituting
                           through it; every substitution in the paclet then
                           routes such a subexpression through "Substitute", at
                           container level and inside explicit containers alike
                           (see scopedReplaceAll).
     "DeclarableQ" expr -> True if this head consults a caller-declared shape;
                           an ABSENT key declines every ArrayDeclareShape
                           declaration for the head, so a declaration that
                           could never be read is refused with a message
                           instead of being recorded as a silent no-op. *)

$lazyRegistry = <||>

RegisterLazyHead[head_Symbol, handlers_Association] := ($lazyRegistry[head] = handlers;)

(* Head resolution walks Head-wards to the Symbol that every expression's head
   chain terminates in, which is what makes the same registration serve every
   arity of a curried head: InterpolatingFunction[data][t] -> ...[data] ->
   InterpolatingFunction, and ParametricFunction[data][a][t] takes one step
   more.  An unregistered head answers False after one or two Head calls, so
   putting a registry probe in front of the generic ArrayDimensions clause
   costs a Head walk on a plain List, not a scan of its elements. *)

lazyHeadSymbol[h_Symbol] := h

lazyHeadSymbol[expr_] := lazyHeadSymbol[Head[expr]]


lazyHandler[expr_, key_] := Lookup[Lookup[$lazyRegistry, lazyHeadSymbol[expr], <||>], key, Missing["NotRegistered"]]


(* What a handler makes of its arguments, or what the default does where the head
   registers none.  The arguments are passed on as they are: a With around a large
   container would go through all of it for variables to rename. *)

lazyAnswer[_Missing, default_, arguments__] := default[arguments]

lazyAnswer[handler_, _, arguments__] := handler[arguments]


lazyContainerQ[expr_] := TrueQ[lazyAnswer[lazyHandler[expr, "ContainerQ"], False &, expr]]

(* Whether the head is a registered one at all, asked without calling a
   handler: a "ContainerQ" handler may evaluate the expression, an unapplied
   Function's body among them, and a recognizer that must not run user code
   asks this instead. *)
lazyHeadRegisteredQ[expr_] := KeyExistsQ[$lazyRegistry, lazyHeadSymbol[expr]]


lazyDimensions[expr_] := Replace[lazyAnswer[lazyHandler[expr, "Dimensions"], {} &, expr], Except[{___Integer}] :> {}]


(* The default materialization indexes the whole lazy expression per position.
   It is the honest answer for a head with no per-scalar form: every element is
   a scalar expression that substitutes to the right value, at the cost of one
   whole-array evaluation per element instead of one for the array.  A head that
   CAN expand per scalar (InterpolatingFunction reinterpolates, Piecewise and
   Function thread through their branches and bodies) registers "Materialize"
   and never reaches this. *)

indexedMaterialize[expr_] := With[{dims = lazyDimensions[expr]},
    MapIndexed[Indexed[expr, #2] &, ConstantArray[0, dims], {Length[dims]}]
]


lazyMaterialize[expr_] := lazyAnswer[lazyHandler[expr, "Materialize"], indexedMaterialize, expr]


(* The default substitution is scope-safe, not a plain ReplaceAll: a lazy
   container can CARRY a bound-parameter form - the branch values of a Piecewise
   built from the per-scalar expansion of a Function are arrays of unapplied
   scalar Functions - and rewriting one instead of applying it produces
   Function[0.5, ...], with no route back to a value.  A container with no bound
   form anywhere in it takes the plain path unchanged, on the FreeQ fast path of
   scopedReplaceAll.  A head whose own inert form binds its parameters registers
   "Substitute" and never reaches this, so the scan never re-enters here at top
   level. *)

lazySubstitute[expr_, rules_] := lazyAnswer[lazyHandler[expr, "Substitute"], scopedReplaceAll, expr, rules]


lazyRebuildableQ[expr_] := ! MissingQ[lazyHandler[expr, "Rebuild"]]


lazyRebuild[g_, expr_] := lazyAnswer[lazyHandler[expr, "Rebuild"], Missing["NoRebuild"] &, g, expr]


lazyDeclarableQ[expr_] := With[{handler = lazyHandler[expr, "DeclarableQ"]},
    ! MissingQ[handler] && TrueQ[handler[expr]]
]


(* The shared shape of every structural op on a lazy container: rebuild and stay
   lazy where the head has a sound rebuild, materialize and apply g where it has
   none.  Laziness is never dropped silently - a head without a rebuild says so
   by omitting the key, and the op documents that it materializes.

   g computes the operation on an explicit array, and op is the operation as a
   caller writes it.  They differ where a kernel function serves the values of a
   rebuild, which are lists, at a fraction of the cost.  A head that binds its
   parameters is given op: it may have to hold the operation, and it has to see
   the symbols of the other operands. *)

lazyStructuralOp[g_, expr_] := lazyStructuralOp[g, g, expr]

lazyStructuralOp[g_, op_, expr_] := Replace[
    lazyRebuild[If[TrueQ[lazyHandler[expr, "BoundForm"]], op, g], expr],
    _Missing :> g[ArrayMaterialize[expr]]
]


(* A map, a reduction and an application call a function of the caller on the
   elements.  The elements of a head that binds its parameters are unapplied, and
   the function would answer for them as they stand: a count finds no number among
   them, and a sort orders them as expressions.  Such a head makes the operation
   inside its binder instead, where the elements have values.

   operands are the containers of such a head among the operands of the operation.
   compute gives the result for their values and op is the operation as a caller
   writes it, both functions of as many arguments.  numbers is algebraicNumbers of
   the function that is called, and dims the dimensions of the result, or Automatic
   where they are not known. *)

lazyBoundQ[expr_] := TrueQ[lazyHandler[expr, "BoundForm"]] && lazyContainerQ[expr]

lazyCall[compute_, op_, numbers_, operands_List, dims_] :=
    lazyHandler[First[operands], "Call"][compute, op, numbers, operands, dims]


(* === scope-safe substitution ===

   A rule specification can arrive as a bare rule, a list of rules, a Dispatch
   table or an Association, and the bound-versus-free analysis of a Function's
   parameters has to see through all four: an unrecognized wrapper counts as zero
   bound parameters and sends a rule keyed on a parameter down the rewriting
   branch, which is the one thing this head exists to avoid.  Normalization is
   one level deep by design - a Dispatch nested inside the right-hand side of a
   rule is data, not a rule specification.

   Plain ReplaceAll is not scope-safe on an expression that CARRIES an unapplied
   Function, and the per-scalar expansion of a Function container is exactly an
   array of such forms: a rule keyed on the parameter would rewrite the parameter
   SPECIFICATION - Function[0.37, Cos[0.37]], which the kernel rejects with
   Function::flpar - instead of applying the closure, and there would be no route
   back to a value.  Substitution therefore scans with the bound-parameter rule
   FIRST at every subexpression, so a Function node is substituted through the
   registry and the scan does not descend into what that returns, while
   everything else takes the caller's rules unchanged.

   An array atom in the expression, a sparse row of a list or a sparse factor of
   an inactive product, is opaque to ReplaceAll.  Its entries take the rules where
   none of them matches the atom as a whole.  The common case, an array with no
   bound-parameter form and no atom anywhere in it, stays on the plain ReplaceAll
   path. *)

normalizeRule[d_Dispatch] := Normal[d]

normalizeRule[a_Association] := Normal[a]

normalizeRule[rules_] := rules

normalizeRules[rules_] := Flatten[{normalizeRule[rules]}]


(* The heads to watch for come from the registry, not from this definition: a
   head declares its inert form to be a binder with "BoundForm" and its
   substitution with "Substitute", and gets both the container-level and the
   carried-scalar treatment from that one registration. *)

boundFormPattern[] := Alternatives @@ Map[Blank, Keys[Select[$lazyRegistry, TrueQ[Lookup[#, "BoundForm", False]] &]]]

scopedReplaceAll[expr_, rules_] := ReplaceAll[expr, scopedRules[
    rules,
    boundFormPattern[],
    FreeQ[expr, boundFormPattern[]],
    arrayAtoms[heldLeaves[Hold[Evaluate[expr]]]]
]]

scopedRules[rules_, _, True, {}] := rules

scopedRules[rules_, bound_, _, atoms_] := Join[
    {b : bound :> lazySubstitute[b, rules]},
    normalizeRules[rules],
    Map[# -> atomReplaceAll[#, rules] &, atoms]
]


(* === array atoms ===

   A SparseArray, a QuantityArray and a structured matrix are ATOMS: ReplaceAll
   finds nothing inside one, and neither does the application of a Function, so an
   array that is one, or has one for a row, would come back with its symbols in
   it, whatever is put in their place.  Two things follow.

   A substitution goes through the atom's own entries (scopedReplaceAll).  A
   SparseArray stays one and a QuantityArray keeps its unit; any other structured
   atom gives its Normal form, as it does where it is the container itself.

   A value written into the body of a Function is written with the CALL that builds
   an atom in the place of the atom (heldValue), which is an ordinary expression
   until the Function is applied.  An atom that is numeric throughout, the
   background of a SparseArray included, has nothing to substitute and goes in as
   it is. *)

arrayAtomQ[a_] := AtomQ[a] && ArrayQ[a]

numericAtomQ[a_QuantityArray] := numericAtomQ[QuantityMagnitude[a]]

numericAtomQ[a_] := ArrayQ[a, _, NumericQ]

atomReplaceAll[a_QuantityArray, rules_] := QuantityArray[scopedReplaceAll[QuantityMagnitude[a], rules], a["UnitBlock"]]

atomReplaceAll[a_, rules_] := ArrayReplaceAll[a, rules]


(* The distinct leaves of an expression in a Hold, its heads among them.

   A packed array has numbers only, and one in a large expression is taken out
   before its elements are reached.  The way down is level by level, so that a
   packed array is met before it is entered, and ends with the first level that is
   itself wide.  An InterpolatingFunction is a head, which the levels leave out.
   One whose values are packed has numbers only as well. *)

heldLeaves[held_Hold] := DeleteDuplicates[Rest[Level[If[LeafCount[held] < 2000, held, dataOut[held]], {-1}, Hold, Heads -> True]]]

dataOut[held_] := With[{rest = packedOut[held, 1]},
    If[ FreeQ[rest, _InterpolatingFunction],
        rest,
        rest /. {
            InterpolatingFunction[_, _, _, {_, _, _ ? Developer`PackedArrayQ}, _] -> 0,
            f_InterpolatingFunction :> RuleCondition[packedOut[f, 1]]
        }
    ]
]

packedOut[expr_, level_] := With[{rest = Replace[expr, a_List /; Developer`PackedArrayQ[Unevaluated[a]] :> 0, {level}]},
    If[0 < Length[Level[rest, {level}, Hold]] < 1000, packedOut[rest, level + 1], rest]
]

arrayAtoms[leaves_Hold] := Select[Cases[leaves, Except[_Symbol | _Integer | _Real | _Rational | _Complex | _String]], arrayAtomQ]


(* A value in a Hold with its array atoms written out, and the same for an
   expression that is in a Hold already. *)

heldValue[expr_] := heldWritten[Hold[Evaluate[expr]]]

heldWritten[held_Hold] := heldWritten[held, symbolicAtoms[heldLeaves[held]]]

heldWritten[held_, {}] := held

heldWritten[held_, atoms_] := held /. Map[# -> written[heldAtom[#]] &, atoms] //. written[Hold[call_]] :> call

symbolicAtoms[leaves_Hold] := Select[arrayAtoms[leaves], ! numericAtomQ[#] &]


heldAtom[a_SparseArray] := With[
    {
        dims = Dimensions[a],
        background = a["Background"],
        structure = {a["RowPointers"], a["ColumnIndices"]},
        values = a["NonzeroValues"]
    },
    Hold[SparseArray[Automatic, dims, background, {1, structure, values}]]
]

heldAtom[a_QuantityArray] := With[{unit = a["UnitBlock"]},
    Replace[heldValue[QuantityMagnitude[a]], Hold[magnitudes_] :> Hold[QuantityArray[magnitudes, unit]]]
]

heldAtom[a_] := heldValue[Normal[a]]


(* The operands of an operation in a Hold, a slot in the place of those at the
   given positions: what a pure function of these is written with. *)
slottedOperands[operands_List, positions_List] :=
    Join @@ Map[heldValue, ReplacePart[operands, MapIndexed[#1 -> Slot @@ #2 &, positions]]]


(* === caller-declared shapes ===

   Two per-expression tables, both keyed on the container itself: what the caller
   declared, and what a head's shape probe discovered.  A declaration is
   consulted BEFORE a probe (see functionShape), which makes it an override
   rather than only a fallback - a probe can guess a shape that is merely stale
   or, for a branchy body, simply wrong, and the caller needs a way to say so.
   Declaring a shape also means the probe never runs, which is the only way to
   ask a Function for its shape without evaluating its body.

   A declaration is refused for an expression whose head does not consult one:
   recorded silently it would read as a success and change nothing.  The probe
   memo is invalidated with the declaration, so ArrayDeclareShape[f, None]
   re-probes and ArrayDeclareShape[All, None] resets the whole tier - without
   which a wrong probe would be frozen in for the session and the memo would
   only ever grow. *)

$declaredShapes = <||>

$probedShapes = <||>

declaredShape[expr_] := Replace[Lookup[$declaredShapes, Key[expr], {}], Except[{__Integer}] :> {}]

forgetProbedShape[expr_] := ($probedShapes = KeyDrop[$probedShapes, Key[expr]];)

ArrayDeclareShape[All, None] := ($declaredShapes = <||>; $probedShapes = <||>; None)

ArrayDeclareShape[expr_ ? lazyDeclarableQ, dims : {__Integer ? Positive}] := (
    $declaredShapes[expr] = dims;
    forgetProbedShape[expr];
    dims
)

ArrayDeclareShape[expr_ ? lazyDeclarableQ, None] := (
    $declaredShapes = KeyDrop[$declaredShapes, Key[expr]];
    forgetProbedShape[expr];
    None
)

ArrayDeclareShape[expr_] := Lookup[$declaredShapes, Key[expr], Missing["NotDeclared"]]

ArrayDeclareShape[_, dims_] /; ! MatchQ[dims, {__Integer ? Positive} | None] && (Message[ArrayDeclareShape::baddims, dims]; False) := Null

ArrayDeclareShape[expr_, dims_] /; MatchQ[dims, {__Integer ? Positive} | None] && ! lazyDeclarableQ[expr] &&
    (Message[ArrayDeclareShape::undeclarable, expr]; False) := Null


(* === InterpolatingFunction: the reference implementation ===

   Shape is free from the object's own "OutputDimensions" property, on the bare
   form and the applied form alike; a scalar-valued interpolant answers {} and
   is not a container in either form.  The applied form ifn[t] is inert on any
   non-numeric argument (the trigger is NumericQ, so Pi and 1/2 do NOT stay
   lazy - a documented contract, not a bug), and one substitution is one packed
   whole-array evaluation.  The BARE form ifn is inert with nothing to
   evaluate, so no argument condition applies; like an unapplied Function, it
   is a container whose elements are unapplied scalar forms of itself.  A
   derivative ifn' is itself an InterpolatingFunction in 15.0, so the bare and
   the applied derivative are both admitted with no separate recognition
   pattern, and Derivative[__][ifn][t] never survives as an inert form.

   The bare form is admitted exactly where the per-component reconstruction
   below can expand it: a single input coordinate, whose grid the component
   interpolants are rebuilt over.  A MULTIVARIATE bare object is not a
   container - the reconstruction reads a single-coordinate grid, and the
   Indexed default is no path for an unapplied form, since an Indexed of a bare
   function never substitutes to a value.  The multivariate APPLIED form is
   admitted on exactly that ground: its Indexed elements substitute to values
   the moment the arguments do. *)

interpolatingBareQ[f_InterpolatingFunction] := MatchQ[f["OutputDimensions"], {__Integer ? Positive}] && Length[f["Domain"]] === 1

interpolatingBareQ[_] := False


interpolatingContainerQ[(f_InterpolatingFunction)[args__]] := f["OutputDimensions"] =!= {} && ! AllTrue[{args}, NumericQ]

interpolatingContainerQ[f_InterpolatingFunction] := interpolatingBareQ[f]

interpolatingContainerQ[_] := False


interpolatingDimensions[(f_InterpolatingFunction)[__]] := Replace[f["OutputDimensions"], Except[_List] :> {}]

interpolatingDimensions[f_InterpolatingFunction] := Replace[f["OutputDimensions"], Except[_List] :> {}]

interpolatingDimensions[_] := {}


(* === interpolating a value grid ===

   NDSolve repeats an abscissa where the solution it represents is
   discontinuous - an event that resets the state, or a restart at a
   discontinuity of the equations: one run of the grid ends at t, the next run
   starts at the same t, and the two carry different values.  The interpolant is
   left-continuous there, taking the left run's value at t itself and the right
   run's above it.  Interpolation refuses a repeated abscissa outright, so the
   grid is interpolated run by run and the runs are joined as the interpolant
   joins them, by a Piecewise selecting the run whose interval holds the
   argument; Piecewise holds its branches, so only the selected run is
   evaluated, and only inside its own interval.  Keeping one value per abscissa
   instead would be wrong on one side of every jump - at the edge of a pulse the
   first value at the repeated time is the state before the pulse's last step and
   the second the state after it.  A repeat carrying the same value on both sides
   is no discontinuity and is dropped first, so a grid with no jump interpolates
   to a single InterpolatingFunction, exactly as one with no repeat does. *)

interpolatingOrder[f_InterpolatingFunction] := Replace[f["InterpolationOrder"], {{k_Integer} :> k, k_Integer :> k, _ :> 3}]


(* A run of a single point - a repeat at the very start of the grid, or the
   middle of a threefold repeat - is that value and nothing else; a short run
   interpolates at the highest order its points support. *)

interpolatingRun[{{_, value_}}, _] := Function[value]

interpolatingRun[run_List, order_Integer] := Interpolation[run, InterpolationOrder -> Min[order, Length[run] - 1]]


(* The joining Function is assembled with Apply, not by injecting the branches
   into a Function written out: an injection renames a bound variable that also
   occurs free in what it injects, which would leave the branches reading a
   parameter the Function no longer binds. *)

interpolatingGrid[pairs_List, order_Integer] := Module[{runs, interpolants, branches},
    runs = If[ DuplicateFreeQ[pairs[[All, 1]]],
        {pairs},
        Split[DeleteDuplicates[pairs], First[#1] =!= First[#2] &]
    ];
    interpolants = interpolatingRun[#, order] & /@ runs;
    If[ Length[interpolants] === 1,
        First[interpolants],
        branches = MapThread[{#1[\[FormalT]], \[FormalT] <= #2} &, {Most[interpolants], Most[runs][[All, -1, 1, 1]]}];
        Function @@ {\[FormalT], Piecewise[branches, Last[interpolants][\[FormalT]]]}
    ]
]


(* Per-scalar expansion of a single-parameter array-valued InterpolatingFunction
   application, ported from the QuantumFramework ExpandInterpolatingFunction:
   every component is interpolated over the grid on its own. *)

interpolatingMaterialize[(f_InterpolatingFunction)[parameter_]] := Map[
    interpolatingGrid[Thread[{f["Grid"], #}], interpolatingOrder[f]][parameter] &,
    Transpose[f["ValuesOnGrid"], InversePermutation[Cycles[{Range[Length[f["OutputDimensions"]] + 1]}]]],
    {-2}
]

(* The bare form expands to the component interpolants themselves, UNAPPLIED:
   the same grid transpose and reinterpolation as above, minus the parameter
   application, so every element is a scalar-valued interpolant over the same
   grid.  Reinterpolation from the value grid reproduces an NDSolve-produced
   interpolant, whose Hermite derivative data the grid does not carry, to
   interpolation accuracy between the grid points and exactly at them. *)

interpolatingMaterialize[f_InterpolatingFunction ? interpolatingBareQ] := Map[
    interpolatingGrid[Thread[{f["Grid"], #}], interpolatingOrder[f]] &,
    Transpose[f["ValuesOnGrid"], InversePermutation[Cycles[{Range[Length[f["OutputDimensions"]] + 1]}]]],
    {-2}
]

interpolatingMaterialize[expr_] := indexedMaterialize[expr]


(* The lazy-preserving rebuild transforms the value array at every grid point
   and reinterpolates.  It declines - and the caller then leaves its operation
   unevaluated rather than guessing - when g takes the grid values out of the
   numeric domain, because an Interpolation over non-numeric values is not an
   InterpolatingFunction at all.  It declines as well where the transformed
   grid still jumps: a rebuild hands back an InterpolatingFunction, and no
   single one spans a discontinuity, so a structural operation materializes
   through the run-by-run expansion above instead. *)

interpolatingRebuild[g_, (f_InterpolatingFunction)[parameter_]] := Module[{values = Quiet[Map[g, f["ValuesOnGrid"]]], rebuilt},
    If[ ArrayQ[values, _, NumericQ],
        rebuilt = interpolatingGrid[Thread[{f["Grid"], values}], interpolatingOrder[f]];
        If[Head[rebuilt] === InterpolatingFunction, rebuilt[parameter], Missing["NotRebuildable"]],
        Missing["NotRebuildable"]
    ]
]

(* The bare rebuild is the same grid remap with no application at the end: the
   container is unapplied, so what the rebuild hands back is too. *)

interpolatingRebuild[g_, f_InterpolatingFunction ? interpolatingBareQ] := Module[{values = Quiet[Map[g, f["ValuesOnGrid"]]], rebuilt},
    If[ ArrayQ[values, _, NumericQ],
        rebuilt = interpolatingGrid[Thread[{f["Grid"], values}], interpolatingOrder[f]];
        If[Head[rebuilt] === InterpolatingFunction, rebuilt, Missing["NotRebuildable"]],
        Missing["NotRebuildable"]
    ]
]

interpolatingRebuild[_, _] := Missing["NotRebuildable"]


(* Substitution never enters the object.  An InterpolatingFunction is not an
   atom: its grid and its value data are ordinary parts, so a plain ReplaceAll
   descends into them, and a rule keyed on a number the grid happens to contain
   rewrites a coordinate or a value and hands back an object that still passes
   ArrayLazyQ and interpolates wrongly, with no message.  The bare form binds
   its parameter positionally and carries no free symbol, so rules have nothing
   to reach and it is returned as it stands.  The applied form substitutes in
   its argument positions only, where its free symbols live; applying the
   object to the substituted arguments is then what turns a numeric
   substitution into the one whole-array evaluation the tier promises, and
   leaves a symbolic one inert. *)

interpolatingSubstitute[f_InterpolatingFunction, _] := f

interpolatingSubstitute[(f_InterpolatingFunction)[args__], rules_] := f @@ scopedReplaceAll[{args}, rules]

interpolatingSubstitute[expr_, rules_] := scopedReplaceAll[expr, rules]


RegisterLazyHead[InterpolatingFunction, <|
    "ContainerQ" -> interpolatingContainerQ,
    "Dimensions" -> interpolatingDimensions,
    "Materialize" -> interpolatingMaterialize,
    "Substitute" -> interpolatingSubstitute,
    "Rebuild" -> interpolatingRebuild
|>]


(* === ParametricFunction ===

   Three arities exist - the bare object pf, the partially applied pf[params],
   and the fully applied pf[params][t] - and only the LAST is an array
   container.  The criterion is the one the whole paclet is written against: a
   shape that is introspectable without materializing AND a materialization
   path.  Substituting every parameter of pf[params][t] is one whole-array
   solve and interpolation evaluation returning a packed array, and its Indexed
   expansion is sound on the same ground - every element substitutes to a value
   once the arguments do.  The other two arities fail the materialization half
   on their own terms.  A ParametricFunction carries equations, not a value
   grid: the grid transpose and reinterpolation that expand a bare
   InterpolatingFunction restructure data the object already holds, and pf and
   pf[params] hold no such data - their components exist only on the far side
   of a solve, and an expansion that must run the solver to produce its first
   element is the evaluation the inert form defers, not a materialization of
   it.  The Indexed default is no path for them either: an Indexed of an
   unapplied form never substitutes to a value.  ArrayObject's Kind is derived
   from the head chain, so all three arities report "ParametricFunction"; only
   the applied one is admitted, and the other two are declined by
   ArrayContainerQ with the usual message.

   The object has no shape property (Dimensions[pf] reports internal expression
   parts), so the shape comes from ONE probe solve at a random parameter point
   and is cached per object: the kernel caches parameter solves internally, but
   caching here keeps ArrayDimensions from entering the solver at all after the
   first call.  Only a successful probe is cached, so a probe that fails because
   the random point was outside the parameter domain is not frozen in. *)

parametricParameterCount[pf_ParametricFunction] := parametricParameterCount[pf] =
    Replace[Quiet[pf["Parameters"]], {l_List :> Length[l], _ :> 0}]


parametricProbe[pf_ParametricFunction] := With[{n = parametricParameterCount[pf]},
    If[ n < 1,
        {},
        Replace[
            Quiet[Check[pf @@ RandomReal[{0, 1}, n], $Failed]],
            {
                (f_InterpolatingFunction) :> Replace[f["OutputDimensions"], Except[{__Integer}] :> {}],
                _ :> {}
            }
        ]
    ]
]


parametricShape[pf_ParametricFunction] := With[{dims = parametricProbe[pf]},
    If[dims === {}, {}, parametricShape[pf] = dims]
]


parametricContainerQ[(pf_ParametricFunction)[params__][arg_]] :=
    Length[{params}] === parametricParameterCount[pf] &&
        parametricShape[pf] =!= {} &&
        ! AllTrue[{params, arg}, NumericQ]

parametricContainerQ[_] := False


parametricDimensions[(pf_ParametricFunction)[__][_]] := parametricShape[pf]

parametricDimensions[_] := {}


(* No "Rebuild": a ParametricFunction carries no value grid to remap and no
   body to compose, and wrapping the inert form in Transpose would produce an
   expression whose head is Transpose - not a lazy container at all.  The
   structural ops therefore materialize, which for this head is the Indexed
   expansion: correct under substitution, one whole-array evaluation per element
   instead of one for the array. *)

RegisterLazyHead[ParametricFunction, <|
    "ContainerQ" -> parametricContainerQ,
    "Dimensions" -> parametricDimensions
|>]


(* === unapplied Function ===

   A Function is NOT inert under application - f[t] expands immediately - so the
   container is the UNAPPLIED Function and its parameter is a bound variable,
   not a free symbol.  That makes substitution the one place this head differs
   from every other: a rule keyed on a bound parameter is an APPLICATION (one
   closure call, one whole array, repacked), a rule keyed on SOME of several
   parameters curries, and the remaining rules rewrite the free symbols of the
   body and keep the container lazy.  A plain ReplaceAll would instead rewrite
   the parameter specification itself and produce Function[0.5, ...], which the
   kernel rejects with Function::flpar.

   AN OPERATION COMMUTES WITH THE APPLICATION.  What op gives of f is a Function
   r with r[x] equal to op of f[x], whatever the body of f holds and whatever
   values its symbols have when r is made.  Function is HoldAll, so a body may
   hold what has to wait for the argument - a test for a number, a random draw, a
   counter, a symbol whose value changes - and an operation that evaluated it at
   a symbol would write the answer for a symbol into r.  Two routes keep the
   promise, as Derivative of a Function does.

   A body that is ALGEBRA (algebraicNumbers) is computed with.  Arithmetic gives
   at a symbol the expression whose value at a number is its value there, so op
   runs on the elements and r is a closed form.

   Any other body stays as it is written, and r holds the operation on it:
   Function[t, ArrayContract[Inactive[TensorProduct][a, body], c]].  The body runs
   once for an application, as it does in f.

   Either way a parameter that another operand of op or a function in it mentions
   is renamed first, as the kernel renames it, t to t$.

   Shape discovery has no property, so it is the three-step protocol: a caller
   declaration through ArrayDeclareShape, which is consulted first and is
   therefore both the correction for a wrong probe and the way to avoid probing
   at all; a formal-symbol probe, which settles every dimension-transparent
   body; and a numeric probe at a random interior point, which settles the If
   bodies the formal probe leaves as an unevaluated If.  When all three fail the
   value is NOT a container - no shape is guessed.  ArrayQ and a positive-shape
   test guard both probes, because Dimensions on an unevaluated If body reports
   the argument count and an empty probe value has a zero dimension.

   RECOGNITION EVALUATES THE BODY.  Both probes apply f, so asking a predicate
   whether a Function is a container runs the function once - at formal symbols,
   and if that leaves no array, at a random point in {0, 1}.  A successful probe
   is memoized, and a declared shape short-circuits both probes, but a Function
   with side effects or an expensive body should be declared, not probed.  An
   operation needs no run of its own: the shape of a result that holds it follows
   from the shape of f, and is recorded with the result, as declared where that one
   was.

   Supported forms are the named ones, Function[x, body] and
   Function[{x, ...}, body], and the slot form, Function[body] or
   Function[Null, body].  A slot form has no addressable parameter, so rules only
   reach its body, and an operation normalizes it to a formal-variable named form
   (which is strictly more substitutable than what it replaces).  A
   three-argument Function carries attributes that a rebuild could not preserve
   and is declined. *)

$formalVariables = {\[FormalT], \[FormalU], \[FormalV], \[FormalW], \[FormalX], \[FormalY], \[FormalZ]}

functionSlotFormQ[f_Function] := Length[f] === 1 || Extract[f, 1, Hold] === Hold[Null]

functionBody[f_Function] := Extract[f, {Min[Length[f], 2]}, Hold]

(* The slots of a pure function inside the body are its own. *)
functionArity[f_Function] := If[
    functionSlotFormQ[f],
    Max[1, Cases[functionBody[f] /. Verbatim[Function][_] | Verbatim[Function][Null, __] :> Null, Verbatim[Slot][n_Integer] :> n, Infinity]],
    Length[functionParameters[f]]
]

(* The parameters, each in a Hold: a symbol with a value is a parameter like any
   other. *)
functionParameters[f_Function] := If[
    functionSlotFormQ[f],
    {},
    Replace[Extract[f, 1, Hold], {Hold[{s___}] :> Map[Hold, Unevaluated[{s}]], Hold[s_] :> {Hold[s]}}]
]

functionSupportedQ[f_Function] := Length[f] <= 2 && FreeQ[f, _SlotSequence] &&
    (functionSlotFormQ[f] || MatchQ[Extract[f, 1, Hold], Hold[_Symbol] | Hold[{__Symbol}]]) &&
    functionArity[f] <= Length[$formalVariables]

functionSupportedQ[_] := False


(* f with the array atoms of its body written out, so that an argument reaches
   into them. *)
functionWritten[f_Function] := functionOfWritten[f, symbolicAtoms[heldLeaves[functionBody[f]]]]

functionOfWritten[f_, {}] := f

functionOfWritten[f_, atoms_] := Function @@ Join[If[Length[f] === 1, Hold[], Extract[f, 1, Hold]], heldWritten[functionBody[f], atoms]]

(* The body for some arguments, all in a Hold.  They are put in by applying the
   Function itself, so a binder inside the body keeps its variables as it does
   when f is applied. *)

functionAt[f_Function, arguments_Hold] :=
    (Function @@ Join[If[functionSlotFormQ[f], Hold[Null], Extract[f, 1, Hold]], Hold @@ {functionBody[f], HoldAll}]) @@ arguments


(* === names ===

   A parameter is a Hold of its symbol throughout, and so is a name for it. *)

unusedNameQ[Hold[s_], taken_Hold] := FreeQ[taken, HoldPattern[s]]

(* The parameter of a Function inside taken is that Function's own, and shadows
   one of the same name around it. *)
freeNameQ[name : Hold[s_], taken_Hold] := unusedNameQ[name, taken] ||
    unusedNameQ[name, taken /. Verbatim[Function][p_, __] /; ! FreeQ[Hold[p], HoldPattern[s]] :> 0]

nextName[Hold[s_]] := ToExpression[Context[s] <> SymbolName[Unevaluated[s]] <> "$", InputForm, Hold]

(* f with no parameter that an expression in a Hold mentions.  One that it does
   mention is followed by a $ until the body does not mention it either.  A slot
   form takes the first formal variables that are free. *)

functionBeside[f_Function, mentions_Hold] := functionBesideWritten[f, heldWritten[mentions]]

functionBesideWritten[f_, taken_] := f /; ! functionSlotFormQ[f] && AllTrue[functionParameters[f], freeNameQ[#, taken] &]

functionBesideWritten[f_, taken_] := functionRenamed[functionWritten[f], taken]

functionRenamed[f_Function, taken_Hold] := Module[{used = Join[taken, functionBody[f]], names},
    names = Map[
        Function[name, With[{free = If[ If[functionSlotFormQ[f], unusedNameQ[name, used], freeNameQ[name, taken]],
                name,
                NestWhile[nextName, nextName[name], ! unusedNameQ[#, used] &]
            ]},
            used = Join[used, free];
            free
        ]],
        If[ functionSlotFormQ[f],
            With[{formal = Map[Hold, $formalVariables]}, Take[Join[Select[formal, unusedNameQ[#, used] &], formal], functionArity[f]]],
            functionParameters[f]
        ]
    ];
    functionOver[f, names, functionAt[f, Join @@ names]]
]

(* A Function of the names, which stay a bare symbol where f has one. *)
functionOver[f_Function, names_List, body_Hold] := Function @@ Join[
    If[! functionSlotFormQ[f] && MatchQ[Extract[f, 1, Hold], Hold[_Symbol]], First[names], parameterList[names]],
    body
]

parameterList[names_List] := Replace[Join @@ names, Hold[s___] :> Hold[{s}]]

functionWith[f_Function, value_] := Function @@ Join[Extract[f, 1, Hold], heldValue[value]]


(* === which bodies are algebra ===

   An expression is algebra when nothing in it tells a symbol from the value the
   symbol will take.  The numeric functions of the kernel are, which their
   attribute says, except Max and Min, which read a list; so are the arrays and
   the conditions made of them, and the functions that rewrite an expression as
   an equal one.  A symbol without definitions is inert.  Everything else is not:
   Length, NumericQ, RandomReal, ++, a function the user defined, a protected
   symbol that is not known here, a symbol that loads its definitions on use, a
   symbol that holds an array.

   A symbol that holds a number is a scalar with a name.  The body mentions the
   symbol and not the number, so the result does too: it is computed with as a
   symbol without a value. *)

$algebraicSymbols = Hold[
    List, Rule, Automatic, SparseArray, QuantityArray, Quantity, Table, InterpolatingFunction, Developer`PackedArrayForm,
    I, Infinity, DirectedInfinity, ComplexInfinity, Indeterminate, HeavisideTheta, DiracDelta,
    If, Which, Piecewise, Boole, And, Or, Not, True, False,
    Equal, Unequal, Less, LessEqual, Greater, GreaterEqual, Inequality,
    Element, Reals, Integers, Rationals, Complexes, Assumptions,
    Identity, N, Simplify, FullSimplify, Refine, Expand, ExpandAll, Factor, Collect, Together, Apart, Cancel, FunctionExpand,
    TrigExpand, TrigReduce, TrigFactor, TrigToExp, ExpToTrig, ComplexExpand, PowerExpand
]

knownSymbolQ[held : Hold[s_]] := ! FreeQ[$algebraicSymbols, HoldPattern[s]] ||
    MemberQ[Attributes[s], NumericFunction | Constant] && FreeQ[Hold[Max, Min], HoldPattern[s]] ||
    formalSymbolQ[held]

formalSymbolQ[Hold[s_]] := StringStartsQ[ToString[Unevaluated[s], InputForm, CharacterEncoding -> "ASCII"], "\\[Formal"]

(* a symbol that belongs to the user *)
ownSymbolQ[Hold[s_]] := FreeQ[Attributes[s], Protected | Locked | Stub]

algebraicKind[held : Hold[s_]] := Which[
    ! ownSymbolQ[held], If[knownSymbolQ[held], "Inert", "Opaque"],
    DownValues[s] =!= {} || SubValues[s] =!= {} || UpValues[s] =!= {}, "Opaque",
    OwnValues[s] === {}, "Inert",
    MatchQ[OwnValues[s], {Verbatim[RuleDelayed][_, value_] /; NumericQ[Unevaluated[value]]}], "Number",
    True, "Opaque"
]

(* The symbols of an expression in a Hold.  Symbol["Simplify"] counts as the
   function it names. *)
heldSymbols[held_Hold] := namedSymbols[held, leafSymbols[held, heldLeaves[held]]]

namedSymbols[held_, symbols_] := symbols /; ! MemberQ[symbols, Hold[Symbol]]

namedSymbols[held_, _] := With[{unnamed = held /. HoldPattern[Symbol[name_String /; knownNameQ[name]]] :> 0}, leafSymbols[unnamed, heldLeaves[unnamed]]]

leafSymbols[held_, leaves_] := Cases[writtenLeaves[held, leaves, symbolicAtoms[leaves]], s_Symbol :> Hold[s]]

writtenLeaves[_, leaves_, {}] := leaves

writtenLeaves[held_, _, atoms_] := heldLeaves[heldWritten[held, atoms]]

knownNameQ[name_] := MatchQ[Quiet[ToExpression[name, InputForm, Hold]], held : Hold[_Symbol] /; ! ownSymbolQ[held] && knownSymbolQ[held]]

(* The symbols of an expression that hold a number, and a Missing for one that is
   not algebra.  The parameters of a Function are not asked, unless one is a
   symbol with a meaning of its own, as E is. *)

algebraicNumbers[f_Function] := If[ functionSupportedQ[f] && AllTrue[functionParameters[f], ownSymbolQ[#] || formalSymbolQ[#] &],
    numbersAmong[Complement[heldSymbols[functionBody[f]], functionParameters[f], {Hold[Slot]}]],
    Missing["NotAlgebraic"]
]

algebraicNumbers[expr_] := numbersAmong[heldSymbols[Hold[expr]]]

numbersAmong[symbols_List] := numbersAmong[symbols, Map[algebraicKind, symbols]]

numbersAmong[symbols_, kinds_] := If[MemberQ[kinds, "Opaque"], Missing["NotAlgebraic"], Pick[symbols, kinds, "Number"]]

(* What use makes of f and of the value of its algebraic body at its own
   parameters.  They and the symbols that hold a number have no value in the
   Block, and what comes out of it is a Function, which is HoldAll, or an array
   of them.  A body that complains at a symbol is no algebra, whatever it is made
   of. *)

functionCompute[_, _, numbers_Missing] := numbers

functionCompute[use_, f_Function, numbers_List] := computedIn[use, f, Join @@ Union[functionParameters[f], numbers], functionBody[f]]

computedIn[use_, f_, Hold[symbols__], Hold[body_]] := Block[{symbols}, usedValue[use, f, Quiet[Check[body, $Failed]]]]

usedValue[_, _, $Failed] := Missing["NotAlgebraic"]

usedValue[use_, f_, value_] := use[f, value]

(* An operation needs an array of the shape of f.  An If of arrays is not one:
   its Dimensions are the number of its arguments, and the operation would thread
   over these. *)
shapedValueQ[value_, dims_] := ArrayQ[value] && Dimensions[value] === dims


(* Probes are thunks so that the numeric one is never run when the formal one
   has already settled the shape.

   A probe settles the shape only when its value is an array of a POSITIVE
   shape, the same shape a caller is allowed to declare.  ArrayQ[{}] is True and
   Dimensions[{}] is {0}, so a body that degenerates to an empty list at the
   probe point - Table[1., {t}] at t = 0.63 runs zero iterations - would
   otherwise be admitted as a rank-1 container of length 0, a wrong shape that
   propagates into ArrayRank, into the ConstantArray of the Indexed expansion and
   into Table::iterb messages at the caller. *)

probeShapeQ[dims_] := MatchQ[dims, {__Integer ? Positive}]

firstArrayShape[{}] := {}

firstArrayShape[{probe_, rest___}] := With[{value = probe[]},
    If[ArrayQ[value] && probeShapeQ[Dimensions[value]], Dimensions[value], firstArrayShape[{rest}]]
]

functionProbeShape[f_Function] := If[
    functionSupportedQ[f],
    firstArrayShape[{
        Function[Quiet[Check[f @@ Take[$formalVariables, functionArity[f]], $Failed]]],
        Function[Quiet[Check[f @@ RandomReal[{0, 1}, functionArity[f]], $Failed]]]
    }],
    {}
]

functionProbeShape[_] := {}


(* Only a successful probe is memoized, so a Function whose shape becomes
   discoverable later is not frozen out, and the memo is a table rather than a
   definition so that ArrayDeclareShape can drop one entry or all of them.

   A caller declaration is consulted FIRST.  A probed shape is a guess: it is
   memoized for a Function whose body closes over outer state that can change
   under it, and the numeric probe reads one branch of a branchy body.  The
   declaration is therefore an override - the correction a caller can actually
   make - and, since the probes evaluate the body of f, declaring the shape is
   also the way to keep them from running. *)

probedFunctionShape[f_Function] := If[
    KeyExistsQ[$probedShapes, f],
    Lookup[$probedShapes, Key[f], {}],
    With[{dims = functionProbeShape[f]}, If[probeShapeQ[dims], $probedShapes[f] = dims, {}]]
]

functionShape[f_Function] := Replace[declaredShape[f], {} :> probedFunctionShape[f]]

functionShape[_] := {}

(* A Function made from f, with the shape that follows from the shape of f: it is
   a declaration where that one is, so that nothing is run for it later either. *)
functionShaped[made_, f_Function, dims_] := (
    If[probeShapeQ[dims], If[declaredShape[f] === {}, $probedShapes[made] = dims, $declaredShapes[made] = dims]];
    made
)


functionContainerQ[f_Function] := functionSupportedQ[f] && functionShape[f] =!= {}

functionContainerQ[_] := False


functionDimensions[f_Function] := functionShape[f]

functionDimensions[_] := {}


(* Materialization gives an array of scalar Functions of the same parameters:
   the container is unapplied, so its elements are unapplied too.

   The elements of an algebraic body are the ones it has at a symbol.  Any other
   body is not evaluated for them.  Where it is written out as a list of the
   container's shape its elements are in place, and each goes into its Function
   as it is written.  Otherwise it is indexed, one Indexed per position, which is
   again a scalar Function of the same parameters and collapses to the right
   value the moment the parameter is bound. *)

functionMaterialize[f_Function] := functionElements[functionBeside[f, Hold[]], functionShape[f]]

functionElements[f_, dims_] := Replace[
    functionCompute[computedElements[dims], f, algebraicNumbers[f]],
    _Missing :> With[{element = functionElement[f, dims]}, MapIndexed[element[#2] &, ConstantArray[0, dims], {Length[dims]}]]
]

(* The atoms are looked for once, in all the elements together. *)
computedElements[dims_][f_, value_] := If[shapedValueQ[value, dims],
    scalarFunctions[Extract[f, 1, Hold], value, Length[dims], symbolicAtoms[heldLeaves[Hold[Evaluate[value]]]]],
    Missing["NotAlgebraic"]
]

scalarFunctions[parameters_, value_, rank_, atoms_] := Map[Function @@ Join[parameters, heldWritten[Hold[Evaluate[#]], atoms]] &, value, {rank}]

functionMaterialize[expr_] := indexedMaterialize[expr]

functionElement[f_Function, dims_List] := With[{body = heldWritten[functionBody[f]]},
    With[{writtenQ = writtenShape[body] === dims},
        Function[position, Function @@ Join[
            Extract[f, 1, Hold],
            If[writtenQ, Extract[body, Prepend[position, 1], Hold], Replace[body, Hold[b_] :> Hold[Indexed[b, position]]]]
        ]]
    ]
]

writtenShape[Hold[list_List]] := If[ArrayQ[Unevaluated[list]], Dimensions[Unevaluated[list]], {}]

writtenShape[_] := {}


(* Composition is the sound analogue of the InterpolatingFunction grid remap:
   there is no grid to transform, so op runs on the elements of an algebraic body
   and the result is closed over the same parameters.

   Any other body has op written around it.  The shape of the result is the one
   op gives an array of zeros of the shape of f; where it gives none, op is no
   operation on f, and is declined for the caller to hear why. *)

functionRebuild[op_, f_Function] := functionRebuilt[op, f, functionBeside[f, Hold[op]], functionShape[f]]

functionRebuild[_, _] := Missing["NotRebuildable"]

functionRebuilt[op_, f_, own_, dims_] := Replace[
    functionCompute[computedOperation[op, dims], own, algebraicNumbers[own]],
    _Missing :> With[{shape = shapeOfZeros[op, {dims}]},
        If[shape === {}, Missing["NotRebuildable"], functionShaped[functionHeld[op, own, functionBody[own]], f, shape]]
    ]
]

computedOperation[op_, dims_][f_, value_] := If[shapedValueQ[value, dims], operationResult[f, Quiet[op[value]]], Missing["NotAlgebraic"]]

operationResult[f_, value_] := If[ArrayQ[value], functionWith[f, value], Missing["NotRebuildable"]]

shapeOfZeros[op_, shapes_List] := With[{result = Quiet[op @@ Map[ConstantArray[0, #] &, shapes]]},
    If[ArrayExplicitQ[result], ArrayDimensions[result], {}]
]

(* op written around bodies, in a Function of the parameters of f.  A pure
   function puts its arguments in without evaluating them or going into the
   functions beside them. *)
functionHeld[op_, f_, bodies_Hold] := Function @@ Join[Extract[f, 1, Hold], operationOn[op, heldWritten[bodies]]]

operationOn[Verbatim[Function][call_], bodies_Hold] := Replace[Map[Unevaluated, bodies], Hold[arguments__] :> Function[Hold[call]][arguments]]

operationOn[op_, Hold[bodies__]] := Hold[op[bodies]]


(* An operation that calls a function of the caller calls it at symbols where
   that function is algebra as the bodies are.  Otherwise it is called on what the
   bodies give.

   Several Functions take their arguments by name, as they do from a rule: the
   result is a Function of the parameters of all of them, and one that two of them
   have is one parameter.

   What the function gives of an element may be an array, so where the caller does
   not know the shape of the result it is probed as any Function is.  A shape that
   was declared keeps the body from running for a question, and there an array of
   zeros answers instead. *)

functionCall[compute_, op_, numbers_, fs_List, dims_] :=
    functionCalled[compute, op, numbers, fs, dims, functionBeside[functionJoined[fs], Hold[op]], Map[functionShape, fs]]

functionCalled[compute_, op_, numbers_, fs_, dims_, own_, shapes_] := Replace[
    functionCompute[computedCall[compute, shapes], own, bothNumbers[numbers, algebraicNumbers[own]]],
    _Missing :> With[{f = SelectFirst[fs, declaredShape[#] =!= {} &, First[fs]]}, functionShaped[
        functionHeld[op, own, functionBodies[own, Length[fs]]],
        f,
        Which[ListQ[dims], dims, declaredShape[f] === {}, {}, True, shapeOfZeros[compute, shapes]]
    ]]
]

computedCall[compute_, {dims_}][f_, value_] := If[shapedValueQ[value, dims], functionWith[f, Quiet[compute[value]]], Missing["NotAlgebraic"]]

computedCall[compute_, shapes_][f_, values_] := If[
    Length[values] === Length[shapes] && And @@ MapThread[shapedValueQ, {values, shapes}],
    functionWith[f, Quiet[compute @@ values]],
    Missing["NotAlgebraic"]
]

(* one Function of the parameters of several, whose body is the list of theirs *)
functionJoined[{f_}] := f

functionJoined[fs_List] := With[{named = Map[functionBeside[#, Hold[]] &, fs]},
    With[{names = DeleteDuplicates[Join @@ Map[functionParameters, named]]},
        Function @@ Join[
            If[Length[names] === 1, First[names], parameterList[names]],
            Replace[Join @@ Map[functionBody, named], Hold[bodies__] :> Hold[{bodies}]]
        ]
    ]
]

functionBodies[f_, 1] := functionBody[f]

functionBodies[f_, _] := Replace[functionBody[f], Hold[{bodies__}] :> Hold[bodies]]

bothNumbers[a_List, b_List] := Union[a, b]

bothNumbers[_, _] := Missing["NotAlgebraic"]


(* === substitution ===

   A rule names a parameter by its symbol, which the evaluation of the rule has
   replaced by the value where it has one, or by the HoldPattern of it. *)

parameterRuleQ[rule_, Hold[s_]] := MatchQ[rule, _Rule | _RuleDelayed] && (First[rule] === s || First[rule] === HoldPattern[s])

parameterValue[rules_List, parameter_Hold] :=
    Replace[SelectFirst[rules, parameterRuleQ[#, parameter] &], (Rule | RuleDelayed)[_, value_] :> {value}]

functionSubstitute[f_Function, rules_] := functionSubstituted[f, functionWritten[f],
    Map[parameterValue[normalizeRules[rules], #] &, functionParameters[f]],
    freeRules[normalizeRules[rules], functionParameters[f]]
]

functionSubstitute[expr_, rules_] := ReplaceAll[expr, rules]

freeRules[rules_List, parameters_List] := DeleteCases[rules, rule_ /; AnyTrue[parameters, parameterRuleQ[rule, #] &]]

(* No parameter is bound: the rules rewrite the held body, and a parameter that
   one of them brings in gives way to it. *)
functionSubstituted[f_, written_, {___Missing}, free_] := functionShaped[
    ReplaceAll[If[functionSlotFormQ[f], written, functionBeside[written, broughtBy[free]]], free],
    f,
    declaredShape[f]
]

(* Every parameter is bound: one closure call for the whole array.  A List a
   Function gives is unpacked, so it is repacked here, and an array of any other
   head is the value as it stands; the remaining free rules apply to the explicit
   result. *)
functionSubstituted[_, written_, values : {__List}, free_] :=
    Replace[If[free === {}, #, scopedReplaceAll[#, free]] &[written @@ Catenate[values]], value_List :> ArrayPack[value]]

(* SOME parameters are bound: the container curries rather than applies.  The
   bound arguments go into the body and the result is a Function of the
   parameters that are still free, so a caller sweeping one parameter at a time
   gets a smaller container back instead of - as a free-rules-only branch would
   give - the original container with the binding silently dropped. *)
functionSubstituted[f_, written_, values_, free_] := functionShaped[
    functionCurry[functionBeside[written, Join[Hold[Evaluate[DeleteCases[values, _Missing]]], broughtBy[free]]], values, free],
    f,
    declaredShape[f]
]

(* what the rules put in the place of what they match *)
broughtBy[rules_List] := Join @@ Prepend[Map[Extract[#, 2, Hold] &, Cases[rules, _Rule | _RuleDelayed]], Hold[]]

functionCurry[f_Function, values_List, free_List] := curriedValue[Function @@ Join[
    parameterList[Pick[functionParameters[f], Map[MissingQ, values]]],
    functionAt[f, Join @@ MapThread[If[MissingQ[#1], #2, Hold @@ #1] &, {values, functionParameters[f]}]] /. free
]]

curriedValue[f_Function] := Replace[functionCompute[functionWith, f, algebraicNumbers[f]], _Missing :> f]


RegisterLazyHead[Function, <|
    "ContainerQ" -> functionContainerQ,
    "Dimensions" -> functionDimensions,
    "Materialize" -> functionMaterialize,
    "Substitute" -> functionSubstitute,
    "Rebuild" -> functionRebuild,
    "Call" -> functionCall,
    "BoundForm" -> True,
    "DeclarableQ" -> functionSupportedQ
|>]


(* The lift of an explicit array to the lazy tier: the constant Function of a
   formal parameter, which is a lazy container of the same shape and whose
   substitution, materialization and rebuild are the ones registered above.  The
   parameter is the first formal variable the array does not already mention, so
   an array that carries formal symbols of its own is not captured.  Apply is
   what puts an evaluated array inside a HoldAll wrapper, exactly as
   functionWith does.

   The body must satisfy ArrayQ, which is the shape protocol above, so a
   container that does not - a NumericArray, a structured atom, a wrapper - is
   materialized on the way in.  That is a move WITHIN the explicit tier, not the
   downward tier move coercion refuses, and it carries the same cost as any
   other ArrayMaterialize of an explicit container. *)

lazyConstant[a_ ? outsideContainerQ] := Replace[containerData[a], data : Except[_Missing] :> lazyConstant[data]]

lazyConstant[a_] := lazyConstantOf[If[ArrayQ[a], a, ArrayMaterialize[a]]]

lazyConstantOf[a_] := With[{body = heldValue[a]},
    Function @@ Join[Extract[functionBeside[Function[Slot[1]], body], {1, 1}, Hold], body]
]


(* === array-valued Piecewise ===

   KERNEL CONTRADICTS THE SURVEY: Dimensions does NOT thread through the
   branches of an unevaluated array-valued Piecewise in 15.0.  It reports the
   argument count - {2} for every Piecewise, since the kernel normalizes a
   one-argument Piecewise to Piecewise[pairs, default] - exactly the
   expression-tree reading that the container layer exists to intercept.  The
   shape is still free without materializing, but it comes from the branch
   values themselves: every branch value and the default must be an array, and
   all of them must have the same dimensions.

   Requiring the default to be an array too is deliberate.  Piecewise supplies a
   scalar 0 default when the caller gives only branches, and admitting that form
   would make a substitution that falls through every condition return the
   scalar 0 instead of an array - a container whose materialization is not an
   array of the declared shape.

   A Piecewise survives evaluation exactly when at least one condition is
   undecidable, so no separate non-numeric-argument test is needed: an
   all-decidable Piecewise has already collapsed to its branch value.  The
   implementation does not require the conditions to mention exactly one
   variable; recognition, shape and the rebuild are all variable-count
   independent, and a multi-variable Piecewise behaves identically. *)

(* HoldPattern is load-time hygiene, not decoration: an assignment evaluates the
   arguments of its left-hand side, and a bare Piecewise[pairs : {{_, _} ..},
   default_] there is an argument-checked Piecewise call that emits
   Piecewise::pairs for the PATTERN while the paclet loads. *)

piecewiseValues[HoldPattern[Piecewise[pairs : {{_, _} ..}, default_]]] := Append[pairs[[All, 1]], default]

piecewiseValues[_] := {}


piecewiseShape[expr_Piecewise] := With[{values = piecewiseValues[expr]},
    If[ values =!= {} && AllTrue[values, ArrayQ] && SameQ @@ Map[Dimensions, values],
        Dimensions[First[values]],
        {}
    ]
]

piecewiseShape[_] := {}


piecewiseContainerQ[expr_Piecewise] := piecewiseShape[expr] =!= {}

piecewiseContainerQ[_] := False


piecewiseDimensions[expr_Piecewise] := piecewiseShape[expr]

piecewiseDimensions[_] := {}


(* Per-scalar expansion threads the branch structure through every position: the
   result is an array of scalar Piecewise expressions, each with the same
   conditions.  The default array supplies the traversal shape. *)

piecewiseMaterialize[expr : HoldPattern[Piecewise[pairs_, default_]]] := With[{dims = piecewiseShape[expr]},
    MapIndexed[
        Function[{value, position},
            Piecewise[MapAt[Extract[#, position] &, pairs, {All, 1}], Extract[default, position]]
        ],
        default,
        {Length[dims]}
    ]
]

piecewiseMaterialize[expr_] := indexedMaterialize[expr]


(* Transforming every branch value and the default keeps the conditions, hence
   the laziness, intact. *)

piecewiseRebuild[g_, HoldPattern[Piecewise[pairs_, default_]]] := With[{
        rebuilt = Quiet[Piecewise[MapAt[g, pairs, {All, 1}], g[default]]]
    },
    If[piecewiseShape[rebuilt] =!= {}, rebuilt, Missing["NotRebuildable"]]
]

piecewiseRebuild[_, _] := Missing["NotRebuildable"]


RegisterLazyHead[Piecewise, <|
    "ContainerQ" -> piecewiseContainerQ,
    "Dimensions" -> piecewiseDimensions,
    "Materialize" -> piecewiseMaterialize,
    "Rebuild" -> piecewiseRebuild
|>]


(* === source NetGraph and NetChain ===

   A net meets the criterion the whole paclet is written against: the shape is
   introspectable without evaluating anything - NetExtract[net, "Output"] reads
   the output port off the net's own type signature - and the materialization is
   one call, net[].  The SOURCE distinction is the admission gate: a net with
   open input ports is a function of those inputs and has no array value at all,
   so it is declined, exactly as the bare ParametricFunction is.  A rank-0
   output port reports a type name rather than a dimension list and is declined
   too, for the same reason a rank-0 anything is not a container.

   A NetArrayLayer is admitted on exactly the same terms: it takes no input,
   its output port carries its shape, and it evaluates with layer[].

   The rebuild wires the operation into the net as a FunctionLayer rather than
   lowering it to a specific layer head, so one clause covers every structural
   op the net framework can compile and declines the rest.  An operation
   FunctionLayer cannot compile, or one whose wired net stops reporting a
   shape, gives Missing and the caller materializes instead. *)

netOutputDimensions[net_] := Replace[
    Quiet[Check[NetExtract[net, "Output"], $Failed]],
    {d_Integer :> {d}, d : {___Integer} :> d, _ :> {}}
]

netSourceQ[net_] := Quiet[Check[Length[Information[net, "InputPorts"]] === 0, False]]

$netHeads = _NetGraph | _NetChain | _NetArrayLayer

netContainerQ[net : $netHeads] := netSourceQ[net] && MatchQ[netOutputDimensions[net], {__Integer ? Positive}]

netContainerQ[_] := False


netDimensions[net : $netHeads] := netOutputDimensions[net]

netDimensions[_] := {}


netMaterialize[net : $netHeads] := net[]

netMaterialize[expr_] := indexedMaterialize[expr]


(* The operation becomes a layer and the net becomes its source, so the result
   is a net of the same kind rather than an array.  FunctionLayer decides what
   is expressible: it refuses to compile Conjugate, for instance, and the
   refusal surfaces here as Missing rather than as a broken net.  It knows the
   functions of the kernel, which reshape and pad the dense arrays of a net as
   ReshapeArray and PadArray do. *)

netRebuild[g_, net : $netHeads] := Module[{layer, wired},
    layer = Quiet @ Check[FunctionLayer[g /. {ReshapeArray -> ArrayReshape, PadArray -> ArrayPad}], $Failed];
    If[layer === $Failed, Return[Missing["NotRebuildable"]]];
    wired = Quiet @ Check[
        NetGraph[<|"source" -> net, "operation" -> layer|>, {"source" -> "operation" -> NetPort["Output"]}],
        $Failed
    ];
    If[netContainerQ[wired], wired, Missing["NotRebuildable"]]
]

netRebuild[_, _] := Missing["NotRebuildable"]


$netHandlers = <|
    "ContainerQ" -> netContainerQ,
    "Dimensions" -> netDimensions,
    "Materialize" -> netMaterialize,
    "Rebuild" -> netRebuild
|>

RegisterLazyHead[NetGraph, $netHandlers]

RegisterLazyHead[NetChain, $netHandlers]

RegisterLazyHead[NetArrayLayer, $netHandlers]
