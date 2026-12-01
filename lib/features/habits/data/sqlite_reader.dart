import 'dart:convert';
import 'dart:typed_data';

/// Reads the tables of an SQLite 3 file, and nothing more: enough for a backup
/// another app made, without shipping a database engine for it.
class SqliteReader {
  final Uint8List _bytes;
  final ByteData _data;
  final int _pageSize;
  final int _usable;

  /// The schema version the app that wrote the file gave it.
  final int userVersion;

  SqliteReader._(
    this._bytes,
    this._data,
    this._pageSize,
    this._usable,
    this.userVersion,
  );

  /// Throws a [FormatException] when [bytes] are not an SQLite file.
  factory SqliteReader(Uint8List bytes) {
    const magic = 'SQLite format 3';
    if (bytes.length < 100 ||
        ascii.decode(bytes.sublist(0, 15), allowInvalid: true) != magic) {
      throw const FormatException('Not an SQLite file');
    }
    final data = ByteData.sublistView(bytes);
    final stored = data.getUint16(16);
    final pageSize = stored == 1 ? 65536 : stored;
    if (pageSize < 512 || pageSize & (pageSize - 1) != 0) {
      throw const FormatException('Bad page size');
    }
    if (data.getUint32(56) != 1) {
      throw const FormatException('Not UTF-8');
    }
    return SqliteReader._(
      bytes,
      data,
      pageSize,
      pageSize - bytes[20],
      data.getUint32(60),
    );
  }

  /// The rows of [table] as column name -> value, or null when there is no
  /// such table. A column added after a row was written is absent from it.
  List<Map<String, Object?>>? rows(String table) {
    for (final r in _walk(1)) {
      if (r.values.length < 5 || r.values[0] != 'table') continue;
      final name = r.values[1];
      if (name is! String || name.toLowerCase() != table.toLowerCase()) {
        continue;
      }
      final columns = _columns(r.values[4]! as String);
      return [
        for (final row in _walk(r.values[3]! as int))
          {
            for (var i = 0; i < row.values.length && i < columns.length; i++)
              // The integer primary key is the row's own number, and is
              // stored as null.
              columns[i].name: columns[i].isKey && row.values[i] == null
                  ? row.id
                  : row.values[i],
          },
      ];
    }
    return null;
  }

  static List<({String name, bool isKey})> _columns(String sql) {
    final body = sql.substring(sql.indexOf('(') + 1, sql.lastIndexOf(')'));
    final parts = <String>[];
    var depth = 0;
    var start = 0;
    String? quote;
    for (var i = 0; i < body.length; i++) {
      final c = body[i];
      if (quote != null) {
        if (c == quote) quote = null;
      } else if (c == '"' || c == "'" || c == '`') {
        quote = c;
      } else if (c == '(') {
        depth++;
      } else if (c == ')') {
        depth--;
      } else if (c == ',' && depth == 0) {
        parts.add(body.substring(start, i));
        start = i + 1;
      }
    }
    parts.add(body.substring(start));
    return [
      for (final part in parts)
        if (part.trim().split(RegExp(r'\s+')) case [final first, ...])
          if (!const {
            'primary',
            'unique',
            'check',
            'foreign',
            'constraint',
          }.contains(first.toLowerCase()))
            (
              name: first.replaceAll(RegExp('["`\\[\\]]'), '').toLowerCase(),
              isKey: RegExp(
                r'\binteger\s+primary\s+key',
                caseSensitive: false,
              ).hasMatch(part),
            ),
    ];
  }

  Iterable<({int id, List<Object?> values})> _walk(int root) sync* {
    final seen = <int>{};
    final stack = [root];
    while (stack.isNotEmpty) {
      final page = stack.removeLast();
      if (!seen.add(page)) throw const FormatException('Looping pages');
      final base = (page - 1) * _pageSize;
      if (page < 1 || base + _pageSize > _bytes.length) {
        throw const FormatException('Page outside the file');
      }
      final header = page == 1 ? base + 100 : base;
      final kind = _bytes[header];
      final cells = _data.getUint16(header + 3);
      final pointers = header + (kind == 5 ? 12 : 8);
      if (kind == 5) {
        stack.add(_data.getUint32(header + 8));
        for (var i = cells - 1; i >= 0; i--) {
          stack.add(_data.getUint32(base + _data.getUint16(pointers + 2 * i)));
        }
      } else if (kind == 13) {
        for (var i = 0; i < cells; i++) {
          yield _cell(base + _data.getUint16(pointers + 2 * i));
        }
      } else {
        throw const FormatException('Not a table page');
      }
    }
  }

  (int, int) _varint(Uint8List from, int at) {
    var value = 0;
    for (var i = 0; i < 8; i++) {
      final b = from[at + i];
      value = (value << 7) | (b & 0x7f);
      if (b < 0x80) return (value, at + i + 1);
    }
    return ((value << 8) | from[at + 8], at + 9);
  }

  ({int id, List<Object?> values}) _cell(int at) {
    final (size, afterSize) = _varint(_bytes, at);
    final (id, start) = _varint(_bytes, afterSize);
    if (size < 0 || size > _bytes.length) {
      throw const FormatException('Bad cell');
    }
    final maxLocal = _usable - 35;
    var local = size;
    if (size > maxLocal) {
      final min = (_usable - 12) * 32 ~/ 255 - 23;
      local = min + (size - min) % (_usable - 4);
      if (local > maxLocal) local = min;
    }
    final payload = BytesBuilder()
      ..add(Uint8List.sublistView(_bytes, start, start + local));
    var next = size > local ? _data.getUint32(start + local) : 0;
    while (next != 0 && payload.length < size) {
      final base = (next - 1) * _pageSize;
      if (base < 0 || base + _pageSize > _bytes.length) {
        throw const FormatException('Page outside the file');
      }
      final take = (size - payload.length).clamp(0, _usable - 4);
      payload.add(Uint8List.sublistView(_bytes, base + 4, base + 4 + take));
      next = _data.getUint32(base);
    }
    return (id: id, values: _record(payload.takeBytes()));
  }

  List<Object?> _record(Uint8List p) {
    final data = ByteData.sublistView(p);
    final (headerSize, first) = _varint(p, 0);
    var at = first;
    var body = headerSize;
    final values = <Object?>[];
    while (at < headerSize) {
      final (type, next) = _varint(p, at);
      at = next;
      int integer(int bytes) {
        var v = p[body] >= 0x80 ? -1 : 0;
        for (var i = 0; i < bytes; i++) {
          v = (v << 8) | p[body + i];
        }
        body += bytes;
        return v;
      }

      switch (type) {
        case 0:
          values.add(null);
        case 1 || 2 || 3 || 4:
          values.add(integer(type));
        case 5:
          values.add(integer(6));
        case 6:
          values.add(integer(8));
        case 7:
          values.add(data.getFloat64(body));
          body += 8;
        case 8:
          values.add(0);
        case 9:
          values.add(1);
        case _ when type >= 12:
          final length = (type - 12) ~/ 2;
          final bytes = Uint8List.sublistView(p, body, body + length);
          values.add(
            type.isOdd ? utf8.decode(bytes, allowMalformed: true) : bytes,
          );
          body += length;
        default:
          throw const FormatException('Bad value');
      }
    }
    return values;
  }
}
