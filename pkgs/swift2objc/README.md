# Swift2ObjC

An experimental tool for generating bindings that allow interop between ObjC and
Swift code.

## Architecture

`Swift2ObjCGenerator.generate`
([generate_wrapper.dart](lib/src/generate_wrapper.dart)) runs a 4-stage pipeline
from Swift inputs to generated `@objc` wrapper source:

```
InputConfig
  -> [1. Extraction & Merging] -> ParsedSymbolgraph
  -> [2. Parsing]              -> Untransformed Swift AST (List<Declaration>)
  -> [3. Transformation]       -> @objc Wrapper AST (List<Declaration>)
  -> [4. Code Generation]      -> Swift wrapper source (String)
```

### 1. Symbolgraph Extraction & Merging

Entrypoint: [generate_wrapper.dart](lib/src/generate_wrapper.dart),
[parser.dart](lib/src/parser/parser.dart) (`parseSymbolgraph`).

- **In -> Out**: `InputConfig` -> `ParsedSymbolgraph`.
- Extracts (or loads) symbolgraph JSON, indexes symbols and `memberOf`
  relations, and merges graphs in deterministic precedence order: built-ins,
  then user inputs, then `Foundation` last.
- **Invariants**:
  - No AST nodes are parsed during this stage.

### 2. Parsing

Entrypoint: [parse_declarations.dart](lib/src/parser/parse_declarations.dart).

- **In -> Out**: `ParsedSymbolgraph` -> untransformed Swift AST
  (`List<Declaration>`).
- Converts raw symbolgraph records into typed Swift AST declarations. Parsing
  is demand-driven and memoized on `ParsedSymbol.declarations`: when parsing a
  compound declaration, the empty declaration is registered on
  `symbol.declarations` before recursively parsing its members and their
  referenced types, so cyclic type references resolve to the already-registered
  declaration immediately instead of re-parsing it.
- **Invariants**:
  - `ParsedSymbolgraph` and raw JSON are discarded after this stage.
  - Inclusion filtering is not applied (`isIncluded` stays at defaults: `false`
    for top-level declarations, `true` for members).
  - Implicit declarations (such as struct memberwise initializers), wrapper
    metadata, and executable method/property/initializer bodies remain unset.

### 3. Transformation

Entrypoint: [transformer.dart](lib/src/transformer/transformer.dart).

- **In -> Out**: untransformed Swift AST -> `@objc` wrapper AST
  (`List<Declaration>`).
- Resolves everything Stage 2 leaves unset: applies inclusion filters, prunes
  excluded members, resolves transitive dependencies (turning transitively
  referenced but non-included types into memberless stubs), synthesizes
  implicit declarations (such as struct memberwise initializers), lowers Swift
  constructs into `@objc` wrappers, and generates all method, property, and
  initializer body statements.
- **Invariants**:
  - Breaks type and wrapper cycles before recursing into members.
  - Never mutates or depends on symbolgraph JSON.
  - Every top-level output declaration is strictly a `ClassDeclaration` or
    `ExtensionDeclaration` ready for formatting.

### 4. Code Generation

Entrypoint: [generator.dart](lib/src/generator/generator.dart).

- **In -> Out**: `@objc` wrapper AST -> Swift wrapper source (`String`).
- Formats the wrapper AST into the final Swift source string.
- **Invariants**:
  - Pure string formatter: performs no AST mutation, type resolution, or body
    synthesis.
  - Strictly accepts only `ClassDeclaration` and `ExtensionDeclaration`.
