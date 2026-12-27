Package["Wolfram`Arrays`"]

PackageExport[ArrayContainerQ]
PackageExport[ArrayExplicitQ]
PackageExport[ArrayLazyQ]
PackageExport[ArraySymbolicQ]
PackageExport[ArrayComputeNativeQ]

(* Wrapper-container predicates gate the materialize-first clauses in every
   other kernel file, so they cannot stay file-private. *)
PackageScope[wrapperExplicitQ]
PackageScope[opaqueWrapperQ]

(* A container another package defines, and one that keeps its form through a
   contraction and the steps of an index operation. *)
PackageScope[outsideContainerQ]
PackageScope[outsideNativeQ]
PackageScope[arrayDataQ]

(* Symbolic-tier vocabulary.  These are spliced into a definition left-hand side
   only below, after the assignment that binds them; an alias spliced into a
   left-hand side in ANOTHER file would have to be bound before that file loads,
   which is a load-order dependency nothing enforces.  The alternatives are
   therefore spelled out at every cross-file left-hand side
   (ArrayName in Structural.wl, setDimensions in Shape.wl), exactly as
   assumptionDimensions spells out (Vectors | Matrices | Arrays) in Shape.wl. *)
PackageScope[symbolicArrayHead]
PackageScope[arrayDomainHead]

(* Structural-tree vocabulary, read at call time by Shape.wl, Structural.wl and
   Accessors.wl; nothing here is spliced into a left-hand side either. *)
PackageScope[structuralNodeOperands]
PackageScope[structuralNodeQ]
PackageScope[deferredTreeQ]
PackageScope[$inactiveNodeHeads]

(* Read by ArrayContract in Structural.wl, by the node table below and by the
   contraction shape in Shape.wl, so it cannot stay file-private either. *)
PackageScope[operandSetQ]


ArrayContainerQ::usage = "ArrayContainerQ[a] gives True if a is a supported array container of any tier: explicit, lazy parametric, or symbolic."

ArrayExplicitQ::usage = "ArrayExplicitQ[a] gives True if a is an explicit array container: SparseArray, packed or plain List array, NumericArray, GPUArray, a structured array such as SymmetrizedArray, or a shape-introspectable wrapper container: QuantityArray, TabularColumn, Tabular, Dataset, ByteArray, EventSeries, or a DataStructure array store (\"DynamicArray\" or \"FixedArray\"). A package makes an array type of its own an explicit container by giving its head definitions of ArrayExplicitQ, ArrayDimensions and ArrayMaterialize."

ArrayLazyQ::usage = "ArrayLazyQ[a] gives True if a is a lazy parametric array container: an inert array-valued expression whose head is registered in the lazy tier. The registered heads are an array-valued InterpolatingFunction (the bare object when it interpolates over a single input coordinate, whose elements are its unapplied component interpolants - a scalar-valued or a multivariate bare object is not a container - and any applied form with at least one non-numeric argument), a fully applied array-valued ParametricFunction pf[params][t] with at least one non-numeric argument, an unapplied array-valued Function whose shape an ArrayDeclareShape declaration, a formal-symbol probe or a numeric probe settles, an array-valued Piecewise whose branch values and default are arrays of one shape, and a source NetGraph or NetChain - one with no open input ports, whose output port reports a positive integer dimension list and whose value is net[]. A structural tree whose leaves are all explicit containers, the deferred form a tensor-network contraction returns unactivated, is lazy as well: it has no registered head, but it has a value and merely defers computing it. Exact numeric arguments such as Pi or 1/2 evaluate an applied form, so only non-numeric arguments stay lazy. Recognizing an unapplied Function EVALUATES it: with no declared shape its body is run at formal symbols and, failing that, at a random point in {0, 1}, so a Function with side effects or an expensive body should be given a shape with ArrayDeclareShape, which is consulted first and skips both probes."

ArraySymbolicQ::usage = "ArraySymbolicQ[a] gives True if a is a symbolic array container: VectorSymbol, MatrixSymbol, ArraySymbol, an atomic symbol registered in $Assumptions as an element of Vectors, Matrices or Arrays, or a structural tree whose nodes are Inactive[D], Transpose, Inactive[TensorProduct], Plus, TensorContract, ArrayContract, Dot, ArrayDot or ArrayReshape and which carries a symbolic container at any depth. A tree over explicit containers alone, the deferred form a tensor-network contraction returns unactivated, has a value and merely defers computing it, so it is a lazy container rather than a symbolic one. Recognizing a structural tree never probes the lazy tier, so it cannot evaluate a Function leaf."

ArrayComputeNativeQ::usage = "ArrayComputeNativeQ[a] gives True if an explicit array container computes natively without materializing: SparseArray, packed or plain List arrays, QuantityArray, TabularColumn and GPUArray, whose arithmetic and Dot run on the device; storage-only containers (NumericArray, structured arrays such as SymmetrizedArray, Tabular, Dataset, ByteArray, EventSeries, DataStructure stores) give False, as do lazy and symbolic containers. A container of another package gives False unless the package defines it to be True: the index functions then keep the container as it is, and a contraction is asked for with ArrayContractNative."


(* Explicit tier: SparseArray, packed and plain List arrays, and structured
   arrays (SymmetrizedArray etc.) all satisfy ArrayQ without materializing;
   NumericArray does not satisfy ArrayQ and gets its own clause.

   Wrapper containers are admitted under the shape-based criterion: the shape
   is introspectable without materializing AND a materialization path exists.
   Compute-nativeness is a per-head capability flag (ArrayComputeNativeQ),
   not an admission gate.  Note that ArrayQ is False for Tabular, Dataset,
   ByteArray, EventSeries and DataStructure, so they need head-based clauses.

   Association stays rejected: Dimensions and Normal report the entry
   multiset (the entry count and a list of rules), not the represented
   vector, so it has neither a faithful shape nor a faithful materialization;
   convert explicitly, e.g. SparseArray with caller-supplied dimensions. *)

wrapperExplicitQ[_QuantityArray | _TabularColumn | _Dataset | _EventSeries] := True

(* The Symbolic*Array family satisfies the wrapper criterion exactly: the shape
   reads off the head's arguments and Normal materializes, but none of
   ArrayReshape, ArrayPad or Transpose evaluates on one, so every structural
   operation has to go through the materialized data - which is what being a
   wrapper here means.  See the ArrayExplicitQ clause below for why they are an
   explicit container rather than a symbolic one. *)
wrapperExplicitQ[_SymbolicIdentityArray | _SymbolicDeltaProductArray | _SymbolicZerosArray | _SymbolicOnesArray] := True

wrapperExplicitQ[a_Tabular] := TabularQ[a]

wrapperExplicitQ[a_ByteArray] := ByteArrayQ[a]

(* DataStructure array stores are rank-1 only; recognition is by store type.
   The handles have reference semantics (copies alias the same store), so
   every ingest path snapshots immediately: see ArrayMaterialize. *)
wrapperExplicitQ[ds_DataStructure] := DataStructureQ[ds] && MatchQ[ds, DataStructure["DynamicArray" | "FixedArray", ___]]

(* === containers of other packages ===

   A package makes an array expression of its own a container by giving the
   functions here definitions attached to its head: UpValues for ArrayExplicitQ,
   ArrayDimensions and ArrayMaterialize, or Normal, are what it needs.  Nothing
   in this paclet names such a head.  An UpValue is tried before any definition
   here, so each further operation the package defines is its own, and one it
   does not define, or whose condition fails, arrives at the clauses of this
   paclet.

   What those clauses have to know is that the expression is opaque.  Part,
   Flatten, Transpose and TensorContract act on the arguments of an expression
   they do not know, which are a handle and no elements, and what comes back can
   look like an answer: the first part of tensor[7] is 7.  An operation on an
   outside container is therefore the same operation on its elements, which
   containerData reads, and is left as it is where there are none.

   The heads spelled out are the ones this paclet answers for itself.  Any other
   expression is outside when it is explicit and not an array the kernel stores:
   those are atoms for which ArrayQ holds, and a package that gives ArrayQ on
   its own head has not made TensorContract able to read it. *)

outsideContainerQ[
    _List | _SparseArray | _NumericArray | _GPUArray | _ArrayObject | _QuantityArray | _TabularColumn | _Tabular |
        _Dataset | _ByteArray | _EventSeries | _DataStructure |
        _SymbolicIdentityArray | _SymbolicDeltaProductArray | _SymbolicZerosArray | _SymbolicOnesArray
] := False

outsideContainerQ[a_] := TrueQ[ArrayExplicitQ[a]] && ! arrayAtomQ[a]

outsideNativeQ[a_] := outsideContainerQ[a] && TrueQ[ArrayComputeNativeQ[a]]

(* An explicit array of this paclet or of the kernel, which every operation has
   its own rules for: no container of another package, and no handle to one. *)
arrayDataQ[a : _List | _SparseArray | _NumericArray] := ArrayExplicitQ[a]

arrayDataQ[_ArrayObject] := False

arrayDataQ[a_] := ArrayExplicitQ[a] && ! outsideContainerQ[a]

wrapperExplicitQ[___] := False


(* Wrappers without native structural support: every admitted wrapper except
   QuantityArray, whose Transpose, Conjugate, Flatten and ArrayReshape all
   preserve the wrapper natively. *)

opaqueWrapperQ[_QuantityArray] := False

opaqueWrapperQ[a_] := wrapperExplicitQ[a]


ArrayExplicitQ[_NumericArray] := True

(* The Symbolic*Array family - SymbolicIdentityArray, SymbolicDeltaProductArray,
   SymbolicZerosArray, SymbolicOnesArray - are symbolic REPRESENTATIONS of arrays
   whose values are fully determined: an identity, a Kronecker delta product, all
   zeros, all ones.  Both halves of the shape-based admission criterion hold -
   the shape is introspectable without materializing and Normal materializes -
   so they are explicit-tier containers.  "Symbolic" in their names is about how
   they are STORED, not about unknown elements, so they do not belong to the
   symbolic tier: a VectorSymbol stands for values that do not exist yet, and
   these stand for values that do.

   They are ArrayQ False and StructuredArrayQ False, so like NumericArray they
   need a head clause; and being ArrayQ False they take the materialize-first
   route in ArrayContract, which is correct, since TensorContract does not
   evaluate on them either. *)

ArrayExplicitQ[_SymbolicIdentityArray | _SymbolicDeltaProductArray | _SymbolicZerosArray | _SymbolicOnesArray] := True

(* GPUArray is recognized through GPUArrayQ rather than by head: a malformed
   call stays inert with head GPUArray and is not a container.  The head test
   comes first so that GPUArrayQ, which initializes the GPU on its first real
   call, is never reached by an ordinary array. *)
ArrayExplicitQ[a_GPUArray] := GPUArrayQ[a]

ArrayExplicitQ[a : _QuantityArray | _TabularColumn | _Tabular | _Dataset | _ByteArray | _EventSeries | _DataStructure] := wrapperExplicitQ[a]

ArrayExplicitQ[a_] := ArrayQ[a]

ArrayExplicitQ[___] := False


(* Compute-native capability flag: True only for heads verified to run
   elementwise arithmetic and Dot natively without materializing.
   Storage-only containers (NumericArray, structured-array atoms, Tabular,
   Dataset, ByteArray, EventSeries, DataStructure stores) give False even
   though they are explicit-tier containers.  EventSeries does thread
   elementwise scalar arithmetic natively (ev + 1 stays an EventSeries), but
   it has no native Dot, so it stays False here. *)

ArrayComputeNativeQ[_SparseArray] := True

ArrayComputeNativeQ[a_List] := ArrayQ[a]

ArrayComputeNativeQ[_QuantityArray] := True

ArrayComputeNativeQ[_TabularColumn] := True

(* A GPUArray runs elementwise arithmetic and Dot on the device and hands back
   a GPUArray, so it computes natively; what it does not preserve is precision,
   which ArrayElementType reports and the reference page documents. *)
ArrayComputeNativeQ[a_GPUArray] := GPUArrayQ[a]

ArrayComputeNativeQ[___] := False


(* Lazy tier: an inert array-valued expression whose head chain terminates in a
   symbol registered in the lazy-head registry of Lazy.wl.  Admitting a head is
   one RegisterLazyHead call there and nothing here: this clause, the shape
   clause in Shape.wl, the materialization clause in Accessors.wl and the
   structural clauses in Structural.wl and Vector.wl all dispatch through the
   registry and none of them names a lazy head.

   The registry probe is cheap on everything it declines: lazyContainerQ walks
   Head-wards to a Symbol (one step for a List or a SparseArray) and answers
   False without looking at any element. *)

(* A DEFERRED structural tree belongs to this tier, not the symbolic one.  What
   separates the two is whether the container can produce values: every leaf of
   a deferred tree is an explicit container, so the tree is a computation that
   has not been run, and Activate runs it - which is exactly what lazy means
   here.  A symbolic container has no values to produce at all, only a shape and
   a domain.  Classifying a tensor-network contraction as symbolic put a
   computable array in the tier reserved for ones that are not.

   lazyContainerQ, not this, is what the per-head rebuild machinery dispatches
   on: a deferred tree has no registered head and no rebuild, so the structural
   operations reach it through their own deferredTreeQ clauses.  The two are
   deliberately different predicates - this one is the TIER, that one is the
   REGISTRY. *)

ArrayLazyQ[a_] := lazyContainerQ[a] || deferredTreeQ[a]

ArrayLazyQ[___] := False


(* Symbolic tier: VectorSymbol | MatrixSymbol | ArraySymbol, atomic symbols registered
   in $Assumptions, and structural trees over symbolic or explicit containers. *)

symbolicArrayHead = VectorSymbol | MatrixSymbol | ArraySymbol

arrayDomainHead = Vectors | Matrices | Arrays

ArraySymbolicQ[symbolicArrayHead[__]] := True

(* assumptionDimensions lives in Shape.wl next to the other $Assumptions probes. *)
ArraySymbolicQ[s_Symbol] := ! MissingQ[assumptionDimensions[s]]


(* === structural trees ===

   A structural tree is a shape-known, evaluation-deferred operation over array
   containers: ArrayDimensions in Shape.wl computes its shape by recursing
   through the node without evaluating it, and Activate is its materialization.
   An operand set admits one under either of two tests:

     - at least one operand is symbolic, the original symbolic-tree rule, which
       keeps a tree that mixes a symbolic container with a scalar admitted, and
       which is also what carries the recursion through a NESTED node, since a
       node whose own operands qualify is itself symbolic; or
     - every operand is an EXPLICIT container, the deferred-tree rule, which is
       what admits the contraction expression that a tensor-network contraction
       returns unactivated, whose leaves are ordinary numeric tensors and whose
       nodes are pure structure.

   The deferred-tree test stops at the explicit tier deliberately.  ArrayLazyQ
   on an unapplied Function EVALUATES its body (see the ArrayLazyQ usage), so
   probing the lazy tier here would make mere classification of an arbitrary
   Inactive, Plus or Transpose expression run user code at any depth of the
   tree - a predicate asked whether something is a container has no business
   doing that.  A lazy leaf is not shut out: a tree that also carries a symbolic
   container is still admitted by the first test, exactly as before.

   TIER DECISION: deferred trees join the SYMBOLIC tier rather than getting one
   of their own.  The tier is not "carries no values", it is "has a shape and no
   addressable elements", and on that reading a deferred tree is already a
   symbolic container with its leaves filled in: ArrayExplicitValues,
   ArrayNumericQ, ArrayAllZeroQ and an off-element-level ArrayMap all have to
   answer for it exactly as they answer for a VectorSymbol tree, and the tier
   claimed inactive trees (Inactive[TensorProduct], Inactive[D], inactive
   TensorContract) before any of them could have a numeric leaf.  Nothing in the
   deferred case needs a per-head registration the way the lazy tier does, since
   the node vocabulary is a closed set of System operations, so the lazy registry
   would buy nothing.  This is therefore a widening of ArraySymbolicQ.

   Recognition is structural and names no paclet: the heads are the System
   operations that a pairwise contraction lowers to, matched through
   IgnoringInactive so that the active and inactive spellings behave
   identically.  HoldPattern is load-time hygiene, as everywhere else in the
   paclet: an assignment evaluates the arguments of its left-hand side, and a
   bare ArrayDot[x_, y_, _] there is an argument-checked call on patterns.

   ONE TABLE OF NODE HEADS, read by every tier.  structuralNodeOperands names
   the admitted heads and picks out their TENSOR operands - only those, since
   the third argument of ArrayDot is a contraction specification and a pair list
   such as {{3, 1}, {2, 2}} would pass ArrayContainerQ as a matrix.  The shape
   recursion of Shape.wl answers for exactly these heads and Tests/Shape.wlt
   walks the table asserting, on NON-SQUARE operands, that ArrayDimensions of
   every admitted node agrees with Dimensions of its Activate.  A head added
   here without a matching ArrayDimensions clause is the classification-versus-
   shape disagreement that assertion exists to catch. *)

(* ONE reading of a List, shared by the three places that need it.  A List is
   one array, whose own levels a contraction numbers; a list of operands to
   contract against each other is spelled Inactive[TensorProduct][a1, a2, ...],
   and ArrayContract declines a List given in its place.  A declined call comes
   back as written, per the paclet's refusal protocol, so this predicate is what
   keeps that untouched expression from being read as a node: the contraction
   clause below and the contraction shape in Shape.wl both ask it, and a refused
   call is therefore not a container and has no shape rather than answering as
   the single array it was refused as.

   The marks of a set are that at least one element is a container and that not
   every element is a plain List.  The second is what protects the single-array
   reading: a nested-List matrix is all Lists and is one array.  The first
   admits the mistakes a bare-scalar operand invites - {2, sa} and {sa, "x"}
   name a set as plainly as {sa, sb} does, and left to the single-array reading
   they leak TensorContract's own rectangularity messages, named for a symbol
   the caller never typed.

   A PACKED array answers in constant time and answers first, which is what
   makes the predicate free on the arguments it costs anything on: packing
   admits machine numbers and packed sub-arrays only, so a packed array holds no
   container and is always one array.  Everything else short-circuits - AllTrue
   stops at the first non-List, AnyTrue at the first container - and only a long
   unpacked list of scalars is scanned to the end. *)

operandSetQ[arrays_List] := ! Developer`PackedArrayQ[arrays] &&
    ! AllTrue[arrays, ListQ] && AnyTrue[arrays, ArrayContainerQ]

operandSetQ[_] := False

structuralNodeOperands[Inactive[D][t_, __]] := {t}

structuralNodeOperands[(Verbatim[Transpose] | Inactive[Transpose])[t_, ___]] := {t}

structuralNodeOperands[Inactive[TensorProduct][ts__]] := {ts}

structuralNodeOperands[Verbatim[Plus][ts__]] := {ts}

structuralNodeOperands[HoldPattern[IgnoringInactive[(ArrayContract | TensorContract)[t_, _]]]] := {t} /;
    ! operandSetQ[t]

structuralNodeOperands[HoldPattern[IgnoringInactive[Dot[ts__]]]] := {ts}

structuralNodeOperands[HoldPattern[IgnoringInactive[ArrayDot[x_, y_, _]]]] := {x, y}

structuralNodeOperands[HoldPattern[IgnoringInactive[ArrayReshape[t_, _, ___]]]] := {t}

(* This paclet's own shape-only operations, in the form they take when they
   cannot run.  ArrayVector, ReshapeArray and PadArray leave an unevaluated
   call when their operand is symbolic - there is nothing to restructure until
   the operand has elements - and that call is a perfectly good array: it names
   an operand and a shape change, so its shape follows from the operand's.

   These differ from the Inactive nodes above in WHEN they defer.  An Inactive
   node wraps an explicit operand and waits for Activate; one of these fires
   the moment its operand becomes explicit, so it is only ever seen wrapping a
   symbolic one.  That is why the Tests/Shape.wlt walk over $structuralNodes
   cannot cover them - Activate does not compute them - and they are checked
   there against the shape their evaluated counterpart has instead. *)

structuralNodeOperands[HoldPattern[ArrayVector[t_]]] := {t}

structuralNodeOperands[HoldPattern[ReshapeArray[t_, _, ___]]] := {t}

structuralNodeOperands[HoldPattern[PadArray[t_, _, ___]]] := {t}

structuralNodeOperands[___] := None

(* The heads that can appear INACTIVE as a node, for the one caller that has to
   ACTIVATE a tree rather than classify it.

   ArrayMaterialize must activate the NODES and nothing else.  A bare Activate
   fires every Inactive in the expression, including any the LEAVES hold as
   data: a leaf carrying Inactive[Integrate][x, x] came back as x^2/2, which is
   not a materialization of the tree but an evaluation of its contents.  Passing
   this as Activate's second argument confines it to this vocabulary, the way
   TensorNetworks confines its own with Activate[expr, TensorContract].

   This is a SUBSET of the heads admitted above, and deliberately so - a head
   belongs here only if a clause admits it in its INACTIVE spelling, since a
   head that is only ever admitted active cannot be a node in inactive form and
   listing it could only reach a leaf's data.  Plus is admitted as
   Verbatim[Plus] alone, and ArrayVector, ReshapeArray and PadArray only as
   unevaluated calls, so none of the four appears here: with Plus listed, a leaf
   holding Inactive[Plus][1, 2] was summed to 3. *)

$inactiveNodeHeads =
    D | Transpose | TensorProduct | ArrayContract | TensorContract |
    Dot | ArrayDot | ArrayReshape


structuralNodeQ[a_] := ListQ[structuralNodeOperands[a]]


(* A structural tree is SYMBOLIC when it carries a symbolic container, and only
   then.  A tree whose leaves are all explicit has values it has merely not
   computed, so it is deferred and belongs to the lazy tier (see ArrayLazyQ).
   Were it to answer True here as well, a tensor-network contraction and a tree
   over a VectorSymbol would be indistinguishable - same tier, same predicates,
   although one produces an array on demand and the other never can. *)

structuralOperandsQ[operands_List] := AnyTrue[operands, ArraySymbolicQ]

ArraySymbolicQ[a_] := With[{operands = structuralNodeOperands[a]},
    ListQ[operands] && structuralOperandsQ[operands]
]

ArraySymbolicQ[___] := False


(* A DEFERRED tree is a structural tree with no symbolic leaf anywhere: every
   leaf is an explicit container, so the tree has a VALUE and merely defers
   computing it, and Activate is that computation.  That is the whole difference
   from the leafless symbolic containers sharing the tier - a VectorSymbol tree
   has no value at all - and it is what the value-producing operations dispatch
   on: ArrayMaterialize activates such a tree (Accessors.wl), and ArrayPart and
   an element-level ArrayMap go through that materialization rather than
   reaching the expression TREE or rewriting a contraction specification
   (Structural.wl). *)

deferredTreeQ[a_] := With[{operands = structuralNodeOperands[a]},
    ListQ[operands] && If[ MatchQ[a, Inactive[TensorProduct][___]],
        AnyTrue[operands, deferredLeafQ] && AllTrue[operands, deferredLeafQ[#] || scalarFactorQ[#] &],
        AllTrue[operands, deferredLeafQ]
    ]
]

deferredLeafQ[a_] := ArrayExplicitQ[a] || deferredTreeQ[a]

(* A tensor product may also carry a SCALAR factor - a number or any expression
   that is not an array - beside its array operands, which is how ArrayContract
   keeps a scale in a node over a symbolic operand.  Once the symbol is given a
   value the product has one too: a scalar factor scales it, which is what the
   scale-out of Accessors.wl computes.  A product of scalars alone is a scalar
   and no array, so a deferred product needs an array leaf.  The test asks the
   lazy registry only whether the head is registered: asking a lazy leaf whether
   it is a container may evaluate it, and recognition runs no user code. *)
scalarFactorQ[a_] := ! ListQ[a] && ! lazyHeadRegisteredQ[a] && ! ArrayExplicitQ[a] && ! ArraySymbolicQ[a]


ArrayContainerQ[a_] := ArrayExplicitQ[a] || ArrayLazyQ[a] || ArraySymbolicQ[a]

ArrayContainerQ[___] := False
