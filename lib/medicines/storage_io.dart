import 'dart:io';

import 'package:path_provider/path_provider.dart';

class MedicineStorage {
  MedicineStorage({File? file}) : _file = file;

  File? _file;

  Future<File> _storage() async {
    if (_file case final file?) return file;
    final directory = await getApplicationSupportDirectory();
    return _file = File('${directory.path}/medicines.json');
  }

  Future<String?> read() async {
    final file = await _storage();
    return await file.exists() ? await file.readAsString() : null;
  }

  Future<void> write(String contents) async {
    final file = await _storage();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(contents, flush: true);
    await temporary.rename(file.path);
  }
}
