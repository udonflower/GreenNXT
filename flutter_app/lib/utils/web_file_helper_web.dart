import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

class PickedUserFile {
  final String name;
  final Uint8List bytes;
  const PickedUserFile({required this.name, required this.bytes});
}

Future<PickedUserFile?> pickUserDataFile() async {
  final completer = Completer<PickedUserFile?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.xlsx,.csv';

  input.addEventListener(
    'change',
    (web.Event _) {
      final files = input.files;
      if (files == null || files.length == 0) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final file = files.item(0);
      if (file == null) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final reader = web.FileReader();
      reader.addEventListener(
        'loadend',
        (web.Event _) {
          final result = reader.result;
          if (result == null) {
            if (!completer.isCompleted) completer.complete(null);
            return;
          }
          final buf = (result as JSArrayBuffer).toDart;
          if (!completer.isCompleted) {
            completer.complete(
              PickedUserFile(name: file.name, bytes: buf.asUint8List()),
            );
          }
        }.toJS,
      );
      reader.readAsArrayBuffer(file);
    }.toJS,
  );

  input.click();
  return completer.future;
}

void downloadTemplateUrl(String url, String filename) {
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename;
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
}
