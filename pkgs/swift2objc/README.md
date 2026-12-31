# Swift2ObjC

An experimental tool for generating bindings that allow interop between ObjC and
Swift code.

## Architecture

`Swift2ObjCGenerator.generate`
([generate_wrapper.dart](lib/src/generate_wrapper.dart)) runs a 5-stage pipeline
from Swift inputs to generated `@objc` wrapper source:

```
List<InputConfig> (+ built-ins)
  -> [1. Extraction & Merging] -> ParsedSymbolgraph
  -> [2. Parsing]              -> Untransformed Swift AST (List<Declaration>)
  -> [3. AST Visitor Passes]   -> Normalized Swift AST + binding metadata
  -> [4. Wrapper Lowering]     -> @objc Wrapper AST (List<Declaration>)
  -> [5. Code Generation]      -> Swift wrapper source (String)
```

### 1. Symbolgraph Extraction & Merging

Entrypoint: [generate_wrapper.dart](lib/src/generate_wrapper.dart),
[parser.dart](lib/src/parser/parser.dart) (`parseSymbolgraph`).

- **In -> Out**: `List<InputConfig>` (plus built-in inputs) ->
  `ParsedSymbolgraph`.
- Extracts (or loads) symbolgraph JSON, indexes symbols and relations, and
  merges them into a single `ParsedSymbolgraph`.
- **Belongs here**: input configuration handling, symbolgraph tool invocation,
  and raw JSON symbol/relation indexing.
- **Invariants**:
  - Does not parse symbolgraph records into AST declarations.

### 2. Parsing

Entrypoint: [parse_declarations.dart](lib/src/parser/parse_declarations.dart)
([lib/src/parser/](lib/src/parser/)).

- **In -> Out**: `ParsedSymbolgraph` -> untransformed Swift AST (top-level
  `List<Declaration>` with members and nested types attached).
- Converts raw symbolgraph records into typed Swift AST declarations, resolving
  cyclic type references.
- **Belongs here**: parsing Swift declaration kinds, types, modifiers, and
  symbolgraph fields into AST nodes.
- **Invariants**:
  - `ParsedSymbolgraph` and raw JSON are discarded after this stage.
  - Does not apply inclusion filtering, run dependency analysis, or synthesize
    implicit declarations.
  - Wrapper metadata and executable bodies remain unset.

### 3. AST Visitor Passes

Entrypoint: `transform()` in
[transformer.dart](lib/src/transformer/transformer.dart), running `Visitation`
passes defined in [lib/src/transformer/](lib/src/transformer/) via `visit()` in
[visitor.dart](lib/src/ast/visitor.dart).

- **In -> Out**: untransformed Swift AST -> normalized Swift AST + inclusion and
  dependency metadata (full bindings vs stubs).
- Runs `Visitation` passes over the Swift AST for in-place normalization,
  filtering, and dependency analysis (for example, synthesizing implicit
  declarations, applying filters, and computing transitive dependencies/stubs).
- **Belongs here**: new `Visitation` passes that normalize, filter, prune, or
  analyze the Swift AST in place.
- **Invariants**:
  - Operates on the Swift AST in place (may add, remove, or rewrite Swift
    declarations), but does not construct `@objc` wrapper declarations or
    executable bodies.
  - Passes that add, remove, or rewrite declarations must run before inclusion
    and dependency analysis.
  - Never depends on symbolgraph JSON.

### 4. Wrapper Lowering

Entrypoint: standalone lowering functions in
[lib/src/transformer/](lib/src/transformer/) invoked by `transform()` in
[transformer.dart](lib/src/transformer/transformer.dart).

- **In -> Out**: normalized Swift AST + metadata -> `@objc` wrapper AST
  (`List<Declaration>`).
- Runs standalone lowering functions (not visitors) to construct new `@objc`
  wrapper declarations, lower Swift constructs and types, break wrapper cycles,
  and populate executable bodies.
- **Belongs here**: lowering Swift declarations, members, and types into
  `@objc` wrappers, wrapper naming/uniquing, and synthesizing method, property,
  and initializer bodies.
- **Invariants**:
  - Treats the input Swift AST as read-only: constructs new `@objc` wrapper AST
    nodes rather than mutating input declarations in place (normalization and
    filtering belong in Stage 3).
  - Memoizes cyclic wrapper type declarations before lowering their members so
    cyclic references resolve to the same wrapper.
  - Every top-level output declaration is strictly a `ClassDeclaration` or
    `ExtensionDeclaration` ready for formatting.
  - Does not depend on symbolgraph JSON.

### 5. Code Generation

Entrypoint: [generator.dart](lib/src/generator/generator.dart)
([lib/src/generator/](lib/src/generator/)).

- **In -> Out**: `@objc` wrapper AST -> Swift wrapper source (`String`).
- Formats the wrapper AST into the final Swift source string.
- **Belongs here**: Swift syntax formatting for wrapper AST nodes.
- **Invariants**:
  - Pure string formatter: performs no AST mutation, type resolution, or body
    synthesis.
  - Strictly accepts only `ClassDeclaration` and `ExtensionDeclaration`.
