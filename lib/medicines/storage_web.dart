import 'package:web/web.dart' as web;

class MedicineStorage {
  static const _key = 'mediconnect.medicines';

  Future<String?> read() async => web.window.localStorage.getItem(_key);

  Future<void> write(String contents) async {
    web.window.localStorage.setItem(_key, contents);
  }
}
