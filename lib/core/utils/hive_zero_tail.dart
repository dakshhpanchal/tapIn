import 'dart:io';
import 'dart:typed_data';

/// When the phone loses power just after a save, the file can come back with
/// its new length but only empty bytes in the new part. Hive then refuses the
/// whole box, although every record before that point is fine.
///
/// Cuts such empty bytes off the end of [file] and returns whether it did.
/// Nothing else is ever removed: a file whose records don't line up right up
/// to the empty part is left as it is.
Future<bool> dropZeroTail(File file) async {
  if (!await file.exists()) return false;
  final bytes = await file.readAsBytes();
  final data = ByteData.sublistView(bytes);
  var end = 0;
  // Each record starts with its own length, the four length bytes included.
  while (end + 4 <= bytes.length) {
    final length = data.getUint32(end, Endian.little);
    if (length < 8 || end + length > bytes.length) break;
    end += length;
  }
  if (end == bytes.length) return false;
  for (var i = end; i < bytes.length; i++) {
    if (bytes[i] != 0) return false;
  }
  final raf = await file.open(mode: FileMode.append);
  try {
    await raf.truncate(end);
    await raf.flush();
  } finally {
    await raf.close();
  }
  return true;
}
