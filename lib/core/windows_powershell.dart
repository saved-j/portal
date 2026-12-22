import 'dart:convert';
import 'dart:typed_data';

/// Keeps script syntax out of the Windows command line. PowerShell expects
/// -EncodedCommand to contain Base64 of UTF-16LE, without a byte-order mark.
List<String> windowsPowerShellArguments(String script) {
  final bytes = ByteData(script.length * 2);
  for (var i = 0; i < script.length; i++) {
    bytes.setUint16(i * 2, script.codeUnitAt(i), Endian.little);
  }
  return [
    '-NoProfile',
    '-NonInteractive',
    '-EncodedCommand',
    base64Encode(bytes.buffer.asUint8List()),
  ];
}
