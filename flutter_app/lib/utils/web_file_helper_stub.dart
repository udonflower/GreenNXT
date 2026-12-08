import 'dart:typed_data';

class PickedUserFile {
  final String name;
  final Uint8List bytes;
  const PickedUserFile({required this.name, required this.bytes});
}

Future<PickedUserFile?> pickUserDataFile() async => null;

void downloadTemplateUrl(String url, String filename) {}
