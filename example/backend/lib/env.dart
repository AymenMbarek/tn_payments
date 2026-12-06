import 'dart:io';

/// Reads `KEY=VALUE` lines from [path] (if it exists), then lets the real
/// environment override them. Lines starting with `#` are comments; values
/// may be wrapped in single or double quotes.
///
/// The `.env` file is git-ignored: keep your keys there, never in code.
Map<String, String> loadEnv([String path = '.env']) {
  final values = <String, String>{};
  final file = File(path);
  if (file.existsSync()) {
    for (final raw in file.readAsLinesSync()) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final index = line.indexOf('=');
      if (index <= 0) continue;
      var value = line.substring(index + 1).trim();
      if (value.length >= 2 &&
          ((value.startsWith('"') && value.endsWith('"')) ||
              (value.startsWith("'") && value.endsWith("'")))) {
        value = value.substring(1, value.length - 1);
      }
      values[line.substring(0, index).trim()] = value;
    }
  }
  return {...values, ...Platform.environment};
}
