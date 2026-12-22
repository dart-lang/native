// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../config.dart';
import 'json.dart';
import 'parse_relations_map.dart';
import 'parse_symbols_map.dart';
import 'parsed_symbolgraph.dart';

export 'parse_declarations.dart';
export 'parsed_symbolgraph.dart';
export 'utils.dart';

ParsedSymbolgraph parseSymbolgraph(InputConfig source, Json symbolgraphJson) =>
    ParsedSymbolgraph(
      symbols: parseSymbolsMap(source, symbolgraphJson),
      relations: parseRelationsMap(source, symbolgraphJson),
    );

String? parseModuleName(Json symbolgraphJson) =>
    symbolgraphJson['module']['name'].get();
