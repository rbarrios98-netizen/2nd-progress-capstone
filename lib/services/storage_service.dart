import 'dart:typed_data';
import 'package:firebase_storage/firebase_storage.dart';

class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;

  /// Upload bytes to the given path and return the download URL.
  Future<String> uploadBytes(Uint8List data, String path) async {
    final ref = _storage.ref().child(path);
    final task = await ref.putData(data);
    final url = await task.ref.getDownloadURL();
    return url;
  }

  /// Delete a file at path.
  Future<void> delete(String path) async {
    await _storage.ref().child(path).delete();
  }
}
